using System.Text;
using System.Text.RegularExpressions;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Turbo Pascal 3's overlays in pas (Applets/Pascal/Docs/Pas.md, Overlays): "overlay procedure" and
/// "overlay function" go in files beside the program (name.001 ...), loaded when they are called.
/// </summary>
public class PasOverlayTests
{
    private const string Folder = "usr/src/pas/";
    private readonly ITestOutputHelper log;

    public PasOverlayTests(ITestOutputHelper log) { this.log = log; }

    public static IEnumerable<object[]> Programs() =>
        Directory.GetFiles(TestPaths.Repo("tests/TestData/Pascal"), "*.pas").Where(f => Regex.IsMatch(File.ReadAllText(f), "(?im)^(overlay )?(procedure|function)"))
            .Select(f => new object[] { Path.GetFileNameWithoutExtension(f) }).OrderBy(o => (string)o[0], StringComparer.Ordinal);

    private static string Source(string name) => File.ReadAllText(TestPaths.Repo($"tests/TestData/Pascal/{name}.pas")).Replace("\r", "");

    /// <summary>Compiles name.pas in /usr/src/pas; returns what pas and asm printed.</summary>
    private string Compile(BiosMachine m, string name, string options = "")
    {
        m.Command("cd /usr/src/pas");
        string text = (m.Command($"pas {options}{name}", 8_000_000_000) + m.FollowChain()).Replace("\r", "");
        log.WriteLine(text);
        return text;
    }

    private static string Run(BiosMachine m, string name)
    {
        m.Mark();
        m.Type(name + "\r");
        m.WaitFor("\n", 50_000_000);
        return BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
    }

    private static List<string> Files(BiosMachine m, string name) =>
        m.Disk.AllFiles().Select(f => f.Path).Where(p => Regex.IsMatch(p, $"^/{Folder}{name}(\\.\\d+)?$")).Select(p => p[(Folder.Length + 1)..]).OrderBy(p => p, StringComparer.Ordinal).ToList();

    /// <summary>
    /// Each test program with every routine of the program itself an overlay prints what it prints
    /// without overlays, and the board's asm makes the IDE's bytes of it and its overlays.
    /// </summary>
    [Theory]
    [MemberData(nameof(Programs))]
    public void TheSameAsWithoutOverlays(string name)
    {
        string plain = Regex.Replace(Source(name), "(?i)overlay ", "");
        string marked = Regex.Replace(plain, @"(?im)^(procedure|function)(\s+\w+[^;(]*(\([^)]*\))?[^;]*;)(\s*forward)?", h => h.Groups[4].Success ? h.Value : "overlay " + h.Value);
        var m = PasTests.Board((Folder + "a.pas", plain), (Folder + "b.pas", marked));
        Compile(m, "a");
        Compile(m, "b", "-k ");
        string expected = Run(m, "a");
        Assert.NotEqual("", expected);
        Assert.Equal(expected, Run(m, "b"));
        if (marked != plain) Assert.True(Files(m, "b").Count > 1);

        string asm = Encoding.ASCII.GetString(m.Disk.Read(Folder + "b.asm"));
        string path = Path.Combine(Path.GetTempPath(), "PasOverlayTests", "b.asm");
        var ide = Assembler.Assemble(path, new AssemblerOptions { AsTheBoard = true, ReadFile = p => p == path ? asm : Runtime(p), ListFolder = _ => null });
        Assert.True(ide.Success, string.Join("\n", ide.Messages));
        Assert.Equal(ide.Image, m.Disk.Read(Folder + "b"));
        for (int i = 0; i < ide.Overlays.Count; i++)
            if (ide.Overlays[i].Size > 0) Assert.Equal(ide.Overlays[i].Image, m.Disk.Read($"{Folder}b.{i + 1:D3}"));
        m.Disk.Check();
    }

    /// <summary>A unit pas's .asm uses (/usr/include/c/czp ...), from the repository: as asm on the board, by its path's last two parts.</summary>
    private static string? Runtime(string path)
    {
        string? repo = Path.GetFileName(Path.GetDirectoryName(path))?.ToLowerInvariant() switch
        {
            "c" => "Applets/C/Runtime", "pas" => "Applets/Pascal/Runtime", "system" => "Applets/System", "interface" => "Interface", _ => null,
        };
        if (repo == null) return null;
        string? file = Directory.GetFiles(TestPaths.Repo(repo)).FirstOrDefault(f => string.Equals(Path.GetFileName(f), Path.GetFileName(path), StringComparison.OrdinalIgnoreCase));
        return file == null ? null : File.ReadAllText(file);
    }

    /// <summary>
    /// Groups, calls between a group's overlays, recursion, functions and a nested routine. Nothing
    /// calls the last one: it has no file. A second compile with fewer overlays leaves no old file.
    /// </summary>
    [Fact]
    public void GroupsAndCalls()
    {
        var m = PasTests.Board((Folder + "o.pas", Source("overlays")));
        Compile(m, "o");
        Assert.Equal(new[] { "o", "o.001", "o.002", "o.003", "o.004" }, Files(m, "o"));
        string output = Run(m, "o");
        log.WriteLine(output);
        Assert.StartsWith("one 3\n  one.inner 3\nhelper 2\ntwo 2\none 1\n  one.inner 1\nhelper 0\ntwo 0\ntwo back 0\nhelper back 0\none back 1\ntwo back 2\nhelper back 2\none back 3\n5040\none 0\n", output);
        Assert.EndsWith("121\none 0\n  one.inner 0\none back 0\ntwo 0\ntwo back 0\none 0\n  one.inner 0\none back 0\ntwo 0\ntwo back 0\none 0\n  one.inner 0\none back 0\ntwo 0\ntwo back 0\ntotal 56\n", output);

        var first = m;
        m = PasTests.Board(d => { foreach (string f in Files(first, "o")) d.Write(Folder + f, first.Disk.Read(Folder + f), f == "o"); },
            (Folder + "o.pas", "program o;\noverlay procedure p;\nbegin writeln('p') end;\nbegin p end.\n"));
        Compile(m, "o");
        Assert.Equal(new[] { "o", "o.001" }, Files(m, "o"));
        Assert.Equal("p\n", Run(m, "o"));
        m.Disk.Check();
    }

    private const string Goto = "program g;\nlabel 9;\nvar n : integer;\noverlay procedure b(k : integer);\nbegin writeln('b', k); if k = 2 then goto 9 end;\n"
        + "overlay procedure a(k : integer);\nbegin writeln('a', k); b(k); writeln('a after b') end;\nbegin\n  n := 1;\n9: n := n + 1;\n  if n < 5 then a(n);\n  writeln('done ', n)\nend.\n";

    /// <summary>A goto out of two overlays to the program; the program run from /bin; an overlay that is missing.</summary>
    [Fact]
    public void GotoBinAndAMissingOverlay()
    {
        var m = PasTests.Board((Folder + "g.pas", Goto));
        Compile(m, "g");
        const string Output = "a2\nb2\na3\nb3\na after b\ndone 3\n";
        Assert.Equal(Output, Run(m, "g"));

        var bin = PasTests.Board(d => { foreach (string f in Files(m, "g")) d.Write("bin/" + f, m.Disk.Read(Folder + f), f == "g"); });
        Assert.Equal(Output, bin.Command("g").Replace("\r", ""));

        var missing = PasTests.Board(d => d.Write(Folder + "g", m.Disk.Read(Folder + "g"), true));
        missing.Command("cd /usr/src/pas");
        Assert.Equal("overlay not found: g.002\n", missing.Command("g").Replace("\r", ""));
        Assert.Equal(2, missing.Sbc.PeekRam(0x0642));
    }

    /// <summary>What pas refuses: a forward overlay, more than 61, more than 15 groups. One in a routine is an ordinary one.</summary>
    [Fact]
    public void Limits()
    {
        static string Many(int count, bool groups) => "program t;\n" + string.Concat(Enumerable.Range(1, count).Select(i => (groups ? $"const c{i} = 1;\n" : "") + $"overlay procedure p{i};\nbegin write({i}, ' ') end;\n"))
            + "begin\n" + string.Concat(Enumerable.Range(1, count).Select(i => $"  p{i};\n")) + "  writeln\nend.\n";
        var m = PasTests.Board((Folder + "f.pas", "program f;\noverlay procedure p; forward;\nbegin end.\n"),
            (Folder + "t61.pas", Many(61, false)), (Folder + "t62.pas", Many(62, false)), (Folder + "g15.pas", Many(15, true)), (Folder + "g16.pas", Many(16, true)),
            (Folder + "n.pas", "program n;\nprocedure a;\n  overlay procedure b;\n  begin writeln('b') end;\nbegin b end;\nbegin a end.\n"));
        Assert.Contains("line 2: not taken yet", Compile(m, "f"));
        Assert.Contains("too many", Compile(m, "t62"));
        Assert.Contains("too many", Compile(m, "g16"));
        foreach (var (name, count) in new[] { ("t61", 61), ("g15", 15) })
        {
            Compile(m, name);
            Assert.Equal(string.Join(" ", Enumerable.Range(1, count)) + " \n", Run(m, name));
        }
        Compile(m, "n");
        Assert.Equal(new[] { "n" }, Files(m, "n"));
        Assert.Equal("b\n", Run(m, "n"));
        m.Disk.Check();
    }
}

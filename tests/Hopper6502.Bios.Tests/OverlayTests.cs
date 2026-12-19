using Hopper6502.Asm;
using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Overlays (Docs/Asm.md, Overlays; Applets/System/Overlay.asm): tests/TestData/Overlays has a
/// program that exports its symbols (demo.asm) and two overlays assembled at its
/// DemoSym.Overlays (ov1.asm, ov2.asm). asm builds all three on the board, in one pass and in
/// big mode, the program runs and calls into both overlays, which call each other and the
/// program back; and the IDE's assembler makes the same bytes and the same symbols.
/// </summary>
public class OverlayTests
{
    private readonly ITestOutputHelper log;

    public OverlayTests(ITestOutputHelper log) { this.log = log; }

    private const string Folder = "h/tests/TestData/Overlays";

    private static BiosMachine Board(bool big = false)
    {
        var m = new BiosMachine(boot: false);
        var asmA = Builds.Applet("Asm/asm.asm");
        byte[] img = (byte[])asmA.Image.Clone();
        if (big) img[asmA.Symbols["Asm.startMode"] - asmA.Origin] = 3;
        m.Disk.Write("bin/asm", img, true);
        foreach (string f in new[] { "h", "h/Applets", "h/Applets/System", "h/Interface", "h/tests", "h/tests/TestData", Folder })
            m.Disk.MakeFolder(f);
        foreach (var (repo, card) in new[] { ("Applets/System", "h/Applets/System"), ("Interface", "h/Interface") })
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repo), "*.asm"))
            {
                string name = Path.GetFileName(file);
                if (name.Length > 15) name = Path.GetFileNameWithoutExtension(file);
                if (name.Length > 15) continue;
                m.Disk.Write(card + "/" + name, File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
            }
        }
        foreach (string name in new[] { "demo.asm", "ov1.asm", "ov2.asm" })
            m.Disk.Write(Folder + "/" + name, File.ReadAllBytes(TestPaths.Repo("tests/TestData/Overlays/" + name)).Where(b => b != (byte)'\r').ToArray(), false);
        m.Boot();
        return m;
    }

    private static Dictionary<string, string> Symbols(string unit) =>
        unit.Split('\n').Select(l => l.Trim()).Where(l => l.StartsWith("const uint ", StringComparison.Ordinal))
            .Select(l => l["const uint ".Length..].TrimEnd(';').Split(" = "))
            .ToDictionary(p => p[0], p => p[1]);

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void BuiltAndRunOnTheBoard(bool big)
    {
        var m = Board(big);
        m.Command("cd /" + Folder);
        foreach (string line in new[] { "asm demo.asm", "asm ov1.asm demo.001", "asm ov2.asm demo.002" })
        {
            string text = m.Command(line, 4_000_000_000).Replace("\r", "");
            log.WriteLine($"$ {line}\n{text}");
            Assert.DoesNotContain("error", text);
        }
        var files = m.Disk.AllFiles().Where(f => f.Path.StartsWith("/" + Folder + "/demo", StringComparison.Ordinal)).ToList();
        foreach (var f in files) log.WriteLine($"{f.Path} {f.Length}");
        string output = m.Command("demo", 200_000_000).Replace("\r", "");
        log.WriteLine(output);
        Assert.Equal("start 1x2zbcker2ybck\n", output);

        // the IDE's assembler: the same program, symbols and overlays
        string dir = TestPaths.Repo("tests/TestData/Overlays");
        var demo = Assembler.Assemble(Path.Combine(dir, "demo.asm"), new AssemblerOptions { AsTheBoard = true });
        Assert.True(demo.Success, string.Join("\n", demo.Messages));
        Assert.Equal(demo.Image, m.Disk.Read(Folder + "/demo"));
        string boardSym = Encoding.ASCII.GetString(m.Disk.Read(Folder + "/demo.sym"));
        log.WriteLine(boardSym);
        Assert.Equal(Symbols(demo.SymbolUnit!), Symbols(boardSym));
        string symPath = Path.Combine(dir, "demo.sym");
        foreach (var (source, image) in new[] { ("ov1.asm", "demo.001"), ("ov2.asm", "demo.002") })
        {
            var ov = Assembler.Assemble(Path.Combine(dir, source), new AssemblerOptions
            {
                AsTheBoard = true,
                ReadFile = p => p == symPath ? demo.SymbolUnit : File.Exists(p) ? File.ReadAllText(p) : null,
                ListFolder = d => !Directory.Exists(d) ? null
                    : Directory.GetFileSystemEntries(d).Concat(Path.GetFullPath(d) == Path.GetFullPath(dir) ? new[] { symPath } : Array.Empty<string>()),
            });
            Assert.True(ov.Success, string.Join("\n", ov.Messages));
            Assert.True(ov.IsAt);
            Assert.DoesNotContain(ov.Methods, s => s.Name == "Print.Char");   // demo's, called there
            Assert.Equal(ov.Image, m.Disk.Read(Folder + "/" + image));
        }
        m.Disk.Check();
    }
}

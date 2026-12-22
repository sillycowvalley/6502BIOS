using Hopper6502.Asm;
using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Overlay blocks (Docs/Assembler.md, Overlays): tests/TestData/Overlays/demo.asm is a program with four
/// overlays in two groups. asm builds the program and its overlays on the board in one pass and in
/// big mode; it runs; and the IDE's assembler makes the same bytes.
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
        Builds.Install(m.Disk, "asm", "Asm/asm.asm", img);
        foreach (string f in new[] { "h", "h/Applets", "h/Applets/System", "h/Applets/Pascal", "h/Applets/Pascal/Runtime", "h/Interface", "h/tests", "h/tests/TestData", Folder })
            m.Disk.MakeFolder(f);
        foreach (var (repo, card) in new[] { ("Applets/System", "h/Applets/System"), ("Interface", "h/Interface"), ("Applets/Pascal/Runtime", "h/Applets/Pascal/Runtime") })
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repo), "*.asm"))
            {
                string name = Path.GetFileName(file);
                if (name.Length > 15) name = Path.GetFileNameWithoutExtension(file);
                if (name.Length > 15) continue;
                m.Disk.Write(card + "/" + name, File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
            }
        }
        m.Disk.Write(Folder + "/demo.asm", File.ReadAllBytes(TestPaths.Repo("tests/TestData/Overlays/demo.asm")).Where(b => b != (byte)'\r').ToArray(), false);
        m.Boot();
        return m;
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void BuiltAndRunOnTheBoard(bool big)
    {
        var m = Board(big);
        m.Command("cd /" + Folder);
        string text = m.Command("asm demo.asm", 4_000_000_000).Replace("\r", "");
        log.WriteLine(text);
        var files = m.Disk.AllFiles().Where(f => f.Path.StartsWith("/" + Folder + "/demo", StringComparison.Ordinal))
            .Select(f => Path.GetFileName(f.Path)).OrderBy(f => f, StringComparer.Ordinal);
        Assert.Equal(new[] { "demo", "demo.001", "demo.002", "demo.003", "demo.asm" }, files);
        string output = m.Command("demo", 200_000_000).Replace("\r", "");
        Assert.Equal("start [one number two one] number two <[one number two one]> number two \n", output);

        var demo = Assembler.Assemble(TestPaths.Repo("tests/TestData/Overlays/demo.asm"), new AssemblerOptions { AsTheBoard = true });
        Assert.True(demo.Success, string.Join("\n", demo.Messages));
        Assert.Equal(demo.Image, m.Disk.Read(Folder + "/demo"));
        for (int i = 0; i < 3; i++) Assert.Equal(demo.Overlays[i].Image, m.Disk.Read($"{Folder}/demo.00{i + 1}"));
        Assert.Equal(0, demo.Overlays[3].Size);
        Assert.Equal(demo.Overlays[0].Origin, demo.Overlays[1].Origin);
        Assert.Equal(Math.Max(demo.Overlays[0].End, demo.Overlays[1].End), demo.Overlays[2].Origin);
        m.Disk.Check();
    }

    /// <summary>The IDE's own optimised build, in /bin as Install /bin puts it on the card.</summary>
    [Fact]
    public void TheIdesBuildRuns()
    {
        var demo = Assembler.Assemble(TestPaths.Repo("tests/TestData/Overlays/demo.asm"), new AssemblerOptions());
        Assert.True(demo.Success, string.Join("\n", demo.Messages));
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/demo", demo.Image, true);
        m.Disk.Write("other", demo.Image, true);                                 // its overlays are not beside it
        for (int i = 0; i < 3; i++) m.Disk.Write($"bin/demo.00{i + 1}", demo.Overlays[i].Image, false);
        m.Boot();
        Assert.Equal("start [one number two one] number two <[one number two one]> number two \n", m.Command("demo", 200_000_000).Replace("\r", ""));
        Assert.Contains("overlay not found: /other.001", m.Command("/other", 200_000_000));
    }

    /// <summary>asm is in overlays itself (Docs/Asm.md, Memory): without them it says which is missing.</summary>
    [Fact]
    public void AsmWithoutItsOverlays()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        m.Disk.Write("p.asm", Encoding.ASCII.GetBytes("program P\n{\n    Hopper() { }\n}\n"), false);
        m.Boot();
        Assert.Equal("overlay not found: /bin/asm.001\n", m.Command("asm p.asm", 400_000_000).Replace("\r", ""));
        Assert.Equal(2, m.Sbc.PeekRam(0x0642));
    }

    [Theory]
    [InlineData("overlay 64;", "a number from 0 to 63")]
    [InlineData("overlay x;", "a number from 0 to 63")]
    [InlineData("overlay 1", "';'")]
    public void AWrongOverlayIsAnError(string line, string message)
    {
        string path = Path.Combine(Path.GetTempPath(), "OverlayTests", "Main.asm");
        var result = Assembler.Assemble(path, new AssemblerOptions { ReadFile = p => p == path ? "program P\n{\n    " + line + "\n    Hopper() { }\n}\n" : null });
        Assert.Contains(result.Messages, e => e.Line is 3 or 4 && e.Text.Contains(message));
    }
}

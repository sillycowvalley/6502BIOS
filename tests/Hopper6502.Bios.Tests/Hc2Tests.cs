using System.Text;
using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// hc2 and hc3, the second and third passes of the board's Hopper compiler (Applets/Hopper/Compiler,
/// Docs/Hopper.md section 4), on the emulated board after hc: the hasm source hc3 writes, line for
/// line the IDE's compiler's (its comments aside), and the program hasm makes of it, byte for byte
/// the IDE's.
/// </summary>
public class Hc2Tests
{
    private readonly ITestOutputHelper log;

    public Hc2Tests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Board(params (string Path, string Text)[] files)
    {
        var m = HcTests.Board(files);
        return m;
    }

    /// <summary>HcTests' card with hc2, hc3 and hasm in /bin too.</summary>
    private static BiosMachine Card(params (string Path, string Text)[] files)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hc", Builds.Applet("Hopper/Compiler/hc.asm").Image, true);
        m.Disk.Write("bin/hc2", Builds.Applet("Hopper/Compiler/hc2.asm").Image, true);
        m.Disk.Write("bin/hc3", Builds.Applet("Hopper/Compiler/hc3.asm").Image, true);
        m.Disk.Write("bin/hasm", Builds.Applet("Hopper/VM/hasm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/hopper", "usr/include/hopper/source", "usr/include/hopper/source/system", "usr/src", "usr/src/hopper" })
            m.Disk.MakeFolder(folder);
        foreach (var (repo, disk) in new[] { ("Applets/Hopper/Source/System", "usr/include/hopper/source/system"), ("Applets/Hopper/Samples", "usr/src/hopper"), ("Benchmarks", "usr/src/hopper") })
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repo), "*.hs"))
                m.Disk.Write(disk + "/" + Path.GetFileName(file).ToLowerInvariant(), File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray(), false);
        foreach (var (path, text) in files)
            m.Disk.Write(path, Encoding.ASCII.GetBytes(text.Replace("\r", "")), false);
        m.Boot();
        return m;
    }

    private string Run(BiosMachine m, string line, long maxCycles = 4_000_000_000)
    {
        long start = m.Cycles;
        string text = m.Command(line, maxCycles).Replace("\r", "");
        log.WriteLine($"$ {line}\n{text}({m.Cycles - start:N0} cycles)");
        return text;
    }

    /// <summary>The IDE's hasm source without its comments and blank lines.</summary>
    internal static List<string> Lines(string hasm) =>
        hasm.Replace("\r", "").Split('\n')
            .Select(l => { int c = l.IndexOf(';'); return (c >= 0 && !InString(l, c) ? l[..c] : l).TrimEnd(); })
            .Where(l => l.Length > 0).ToList();

    private static bool InString(string line, int at) => line[..at].Count(ch => ch == '"') % 2 == 1;

    [Theory]
    [InlineData("Applets/Hopper/Samples/Hello.hs")]
    [InlineData("Applets/Hopper/Samples/Files.hs")]
    [InlineData("Applets/Hopper/Samples/Records.hs")]
    [InlineData("Applets/Hopper/Samples/Delegates.hs")]
    [InlineData("Benchmarks/Fibo.hs")]
    [InlineData("Benchmarks/Sieve.hs")]
    [InlineData("Benchmarks/NRL.hs")]
    [InlineData("Benchmarks/Crunch.hs")]
    [InlineData("Benchmarks/Mandelbrot.hs")]
    [InlineData("Benchmarks/FMandelbrot.hs")]
    public void Hc2WritesTheIdesInstructions(string program)
    {
        string name = Path.GetFileNameWithoutExtension(program).ToLowerInvariant();
        var ide = HopperCompiler.Compile(TestPaths.Repo(program), new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(ide.Success, string.Join("\n", ide.Messages));
        var m = Card();
        m.Command("cd /usr/src/hopper");
        Assert.Equal($"Wrote {name}.hsy\n", Run(m, "hc " + name));
        string said = Run(m, "hc2 " + name);
        var files = m.Disk.AllFiles().Select(f => f.Path).ToList();
        Assert.True(files.Contains($"/usr/src/hopper/{name}.hsa"), said + "\n" + string.Join("\n", files.Where(f => f.Contains("hopper/" + name))));
        string hsa = Encoding.ASCII.GetString(m.Disk.Read($"usr/src/hopper/{name}.hsa"));
        log.WriteLine(hsa);
        Assert.Equal(Lines(ide.Hasm), Lines(hsa));
        // hc3 and hasm ran after it (chained): the passes' files let go; the program, the IDE's bytes
        Assert.DoesNotContain($"/usr/src/hopper/{name}.hsy", files);
        Assert.DoesNotContain($"/usr/src/hopper/{name}.hst", files);
        Assert.Equal(ide.Program!.ToBytes(), m.Disk.Read($"usr/src/hopper/{name}"));
    }
}

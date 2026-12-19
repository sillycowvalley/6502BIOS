namespace Hopper6502.Bios.Tests;

/// <summary>
/// Pascal-P4 on the board (Applets/Pascal/Docs/P4.md): pas builds its interpreter pint, which
/// runs P4's sample programs as P-code (tests/TestData/P4, made by Applets/Pascal/P4/pcom.pas) and gives the
/// output P4's own pint gives; prun runs them as binary code files (P4Code) and gives the same.
/// </summary>
public class P4Tests
{
    private readonly Xunit.Abstractions.ITestOutputHelper log;

    public P4Tests(Xunit.Abstractions.ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void PintRunsTheSamples()
    {
        var files = Directory.GetFiles(TestPaths.Repo("Applets/Pascal/P4"))
            .Where(f => Path.GetFileName(f) is var n && n.StartsWith('p') && n != "pcom.pas")
            .Select(f => ("usr/src/pas/" + Path.GetFileName(f), File.ReadAllText(f).Replace("\r", ""))).ToList();
        string[] samples = { "hello", "qsort", "roman" };
        foreach (var n in samples)
            files.Add(("usr/src/pas/" + n + ".pas", File.ReadAllText(TestPaths.TestData("P4/" + n + ".pas")).Replace("\r", "")));
        foreach (var n in samples)
            files.Add(("usr/src/pas/" + n + ".p4", File.ReadAllText(TestPaths.TestData("P4/" + n + ".p4")).Replace("\r", "")));
        var m = PasTests.Board(d =>
        {
            d.Write("bin/cp", Builds.Applet("Commands/cp.asm").Image, true);
            d.Write("usr/src/pas/pcom.bin", P4Code.Assemble(File.ReadAllText(TestPaths.TestData("P4/pcom.p4")), PrunStore), false);
            foreach (var n in samples)
                d.Write("usr/src/pas/" + n + ".bin", P4Code.Assemble(File.ReadAllText(TestPaths.TestData("P4/" + n + ".p4")), PrunStore), false);
        }, files.ToArray());
        m.Command("cd /usr/src/pas");
        foreach (var program in new[] { "pint", "prun" })
        {
            long start = m.Cycles;
            string built = m.Command("pas " + program, 40_000_000_000).Replace("\r", "");
            m.FollowChain();
            Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/" + program), built);
            log.WriteLine($"pas {program} and asm: {m.Cycles - start:N0} cycles, {m.Disk.Read("usr/src/pas/" + program).Length:N0} bytes\n{built}");
        }
        foreach (var n in samples)
        {
            string expected = File.ReadAllText(TestPaths.TestData("P4/" + n + ".out")).Replace("\r", "");
            m.Command("cp " + n + ".p4 prd");
            long start = m.Cycles;
            Assert.Equal(expected, m.Command("pint", 20_000_000_000).Replace("\r", ""));
            log.WriteLine($"pint {n}: {m.Cycles - start:N0} cycles");
            start = m.Cycles;
            Assert.Equal(expected, m.Command("prun " + n + ".bin", 20_000_000_000).Replace("\r", ""));
            log.WriteLine($"prun {n}: {m.Cycles - start:N0} cycles");
        }
        // pcom on the board: its code file compiles each sample to the P-code pcom gives on a PC
        // (but for the spaces between fields), which pint then runs
        static string Fields(string p) => System.Text.RegularExpressions.Regex.Replace(p.Replace("\r", ""), " +", " ");
        foreach (var n in samples)
        {
            long start = m.Cycles;
            string listing = m.Command("prun pcom.bin " + n + ".pas " + n + ".pc", 20_000_000_000).Replace("\r", "");
            log.WriteLine($"pcom {n}: {m.Cycles - start:N0} cycles\n{listing}");
            Assert.Equal(Fields(File.ReadAllText(TestPaths.TestData("P4/" + n + ".p4"))),
                Fields(System.Text.Encoding.ASCII.GetString(m.Disk.Read("usr/src/pas/" + n + ".pc"))));
            m.Command("cp " + n + ".pc prd");
            Assert.Equal(File.ReadAllText(TestPaths.TestData("P4/" + n + ".out")).Replace("\r", ""), m.Command("pint", 20_000_000_000).Replace("\r", ""));
        }
    }

    /// <summary>The store prun is built for (its storemax + 1): its code files are made for it.</summary>
    private const int PrunStore = 10240;
}

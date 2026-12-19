namespace Hopper6502.Bios.Tests;

/// <summary>
/// Pascal-P4 on the board (Applets/Pascal/Docs/P4.md): pas builds its interpreter pint, which
/// runs P4's sample programs as P-code (tests/TestData/P4, made by Applets/Pascal/P4/pcom.pas) and gives the
/// output P4's own pint gives.
/// </summary>
public class P4Tests
{
    private readonly Xunit.Abstractions.ITestOutputHelper log;

    public P4Tests(Xunit.Abstractions.ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void PintRunsTheSamples()
    {
        var files = Directory.GetFiles(TestPaths.Repo("Applets/Pascal/P4"), "pint*")
            .Select(f => ("usr/src/pas/" + Path.GetFileName(f), File.ReadAllText(f).Replace("\r", ""))).ToList();
        string[] samples = { "hello", "qsort", "roman" };
        foreach (var n in samples)
            files.Add(("usr/src/pas/" + n + ".p4", File.ReadAllText(TestPaths.TestData("P4/" + n + ".p4")).Replace("\r", "")));
        var m = PasTests.Board(d => d.Write("bin/cp", Builds.Applet("Commands/cp.asm").Image, true), files.ToArray());
        m.Command("cd /usr/src/pas");
        long start = m.Cycles;
        string built = m.Command("pas pint", 40_000_000_000).Replace("\r", "");
        m.FollowChain();
        log.WriteLine($"pas and asm: {m.Cycles - start:N0} cycles\n{built}");
        Assert.True(m.Disk.AllFiles().Any(f => f.Path == "/usr/src/pas/pint"), built);
        foreach (var n in samples)
        {
            m.Command("cp " + n + ".p4 prd");
            start = m.Cycles;
            string output = m.Command("pint", 20_000_000_000).Replace("\r", "");
            log.WriteLine($"{n}: {m.Cycles - start:N0} cycles");
            Assert.Equal(File.ReadAllText(TestPaths.TestData("P4/" + n + ".out")).Replace("\r", ""), output);
        }
    }
}

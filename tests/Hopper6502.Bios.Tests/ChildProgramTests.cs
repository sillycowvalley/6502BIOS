using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Research prototype (Docs/Research/ChildPrograms.md): running a child program and getting
/// control back with the chain queue. time (Applets/Commands/time.asm) queues the command and
/// then "time -r start"; cc chains asm ahead of time's resume line.
/// </summary>
public class ChildProgramTests
{
    private readonly ITestOutputHelper log;

    public ChildProgramTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Card()
    {
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"));
        return m;
    }

    private static BiosMachine Put(BiosMachine m)
    {
        return m;
    }

    /// <summary>Types the line, waits for that many prompts; returns the text and the cycles from Enter to the last prompt.</summary>
    private (string Text, long Cycles) Session(BiosMachine m, string line, int prompts)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = "";
        for (int i = 0; i < prompts; i++) text += m.WaitFor("$ ", 20_000_000_000);
        long cycles = m.LastMatchCycle - start;
        int length = m.Output.Length;
        m.Run(30_000_000);
        Assert.Equal(length, m.Output.Length);                  // nothing more is coming
        text = text.Replace("\r", "");
        log.WriteLine($"{line}: {cycles:N0} cycles ({cycles / 14_000.0:F1} ms at 14 MHz)");
        log.WriteLine(text);
        return (text, cycles);
    }

    private static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/time", Builds.Applet("Commands/time.asm").Image, true);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write("bin/asm", Builds.Applet("Asm/asm.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c", "c" })
            m.Disk.MakeFolder(folder);
        void Lower(string repoFolder, string diskFolder)
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(repoFolder), "*.asm"))
            {
                string name = Path.GetFileName(file).ToLowerInvariant();
                if (name.Length > 15) name = name[..^4];
                if (name.Length > 15) continue;
                m.Disk.Write(diskFolder + "/" + name, File.ReadAllBytes(file), false);
            }
        }
        Lower("Applets/System", "usr/include/system");
        Lower("Interface", "usr/include/interface");
        Lower("Applets/C/Runtime", "usr/include/c");
        m.Disk.Write("c/hello.c", File.ReadAllBytes(TestPaths.Repo("Applets/C/Samples/hello.c")), false);
        m.Boot();
        m.Command("cd /c");
        return m;
    }

    [Fact]
    public void TimeRunsTheCommandThenPrintsTheTime()
    {
        var m = Machine();
        var (plain, plainCycles) = Session(m, "pwd", 1);
        var (text, cycles) = Session(m, "time pwd", 3);
        Assert.Matches(@"^/c \$ pwd\n/c\n/c \$ time -r [0-9A-F]{8}\nreal 0\.\d\d\n/c \$ $", text);
        log.WriteLine($"time's round trip: {cycles - plainCycles:N0} cycles more than pwd alone");
    }

    [Fact]
    public void TimeAroundCcWhichChainsAsm()
    {
        var m = Machine();
        var (plain, plainCycles) = Session(m, "cc hello", 2);
        var (text, cycles) = Session(m, "time cc hello", 4);
        int asm = text.IndexOf("asm hello.asm\n"), resume = text.IndexOf("time -r ");
        Assert.True(asm > 0 && resume > asm, "asm runs before time's resume line");
        Assert.Matches(@"real \d+\.\d\d\n/c \$ $", text);
        Assert.Contains("hello: ", text);
        log.WriteLine($"time's round trip: {cycles - plainCycles:N0} cycles more than cc hello alone");
    }

    [Fact]
    public void TimeAlone()
    {
        var m = Machine();
        var (text, _) = Session(m, "time", 1);
        Assert.Contains("usage: time command", text);
    }

    /// <summary>
    /// Approach B's card I/O: save the parent's pages from 0x0B00 and load them back (swap N).
    /// The figure is the cost above "swap 0" (which loads the applet and saves an empty file).
    /// </summary>
    [Fact]
    public void SwapCost()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/swap", Builds.Applet("SysCallTest/Swap.asm").Image, true);
        m.Boot();
        long baseline = Session(m, "swap 0", 1).Cycles;
        foreach (int pages in new[] { 8, 32, 64, 128, 212 })
        {
            var (text, cycles) = Session(m, "swap " + pages, 1);
            Assert.DoesNotContain("error", text);
            Assert.DoesNotContain("not found", text);
            long net = cycles - baseline;
            log.WriteLine($"B: save + load {pages * 256,6} bytes: {net:N0} cycles = {net / 14_000.0:F1} ms at 14 MHz ({(double)net / (pages * 256):F1} cycles a byte)");
        }
        Assert.DoesNotContain(".swap", m.Disk.ToString());
    }
}

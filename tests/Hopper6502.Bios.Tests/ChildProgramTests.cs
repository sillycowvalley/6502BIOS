using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// A program that runs another and carries on afterwards, through the chain queue (Docs/Shell.md,
/// "Chained commands"): time (Applets/Commands/time.asm) queues the command and then its own
/// "time -r start" line; cc -r (through cc2 -r) and asm -r compile, assemble and run.
/// </summary>
public class ChildProgramTests
{
    private readonly ITestOutputHelper log;

    public ChildProgramTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>cc, asm, chain and the commands (time among them) in /bin, hello.c and bad.asm (which does not assemble) in /c, the current folder.</summary>
    private static BiosMachine Machine() =>
        CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), null, disk =>
        {
            disk.Write("bin/chain", Builds.Applet("SysCallTest/Chain.asm").Image, true);
            foreach (string name in BiosMachine.CommandNames) disk.Write("bin/" + name, Builds.Applet($"Commands/{name}.asm").Image, true);
        }, ("c/bad.asm", "program Bad\n{\n    Hopper()\n    {\n        LDA\n    }\n}\n"));

    /// <summary>Types the line, waits for that many prompts and checks nothing more comes. Returns the text and the cycles from Enter to the last prompt.</summary>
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

    [Fact]
    public void TimeRunsTheCommandThenPrintsTheTime()
    {
        var m = Machine();
        long plain = Session(m, "pwd", 1).Cycles;
        var (text, cycles) = Session(m, "time pwd", 3);
        Assert.Matches(@"^/c \$ pwd\n/c\n/c \$ time -r [0-9A-F]{8}\nreal 0\.\d\d\n/c \$ $", text);
        log.WriteLine($"time's round trip: {cycles - plain:N0} cycles more than pwd alone");
    }

    [Fact]
    public void TimeAroundCcWhichChainsAsm()
    {
        var m = Machine();
        long plain = Session(m, "cc hello", 3).Cycles;
        var (text, cycles) = Session(m, "time cc hello", 5);
        int cc = text.IndexOf("/c $ cc hello\n"), cc2 = text.IndexOf("/c $ cc2 hello.c\n"), asm = text.IndexOf("/c $ asm hello.asm\n"), resume = text.IndexOf("/c $ time -r ");
        Assert.True(cc >= 0 && cc2 > cc && asm > cc2 && resume > asm, "cc, then the cc2 and asm it chains, then time's own line");
        Assert.Contains("hello: ", text);
        Assert.Matches(@"real 0\.\d\d\n/c \$ $", text);
        log.WriteLine($"time's round trip: {cycles - plain:N0} cycles more than cc hello alone");
    }

    [Fact]
    public void TimeWithoutACommandSaysHowToUseIt()
    {
        var m = Machine();
        Assert.Equal("usage: time command [args ...]\n/c $ ", Session(m, "time", 1).Text);
    }

    [Fact]
    public void TimeStillPrintsWhenTheCommandFails()
    {
        var m = Machine();
        var (text, _) = Session(m, "time nosuch", 3);
        Assert.Matches(@"^/c \$ nosuch\nfile not found\n/c \$ time -r [0-9A-F]{8}\nreal 0\.\d\d\n/c \$ $", text);
    }

    [Fact]
    public void CtrlCDropsTheCommandsLinesAndTimes()
    {
        var m = Machine();
        m.Mark();
        m.Type("time chain -w mkdir broken\r");
        m.WaitFor("$ chain -w mkdir broken\n", 400_000_000);    // time's first line: chain runs ...
        m.Run(40_000_000);                                      // ... queues "mkdir broken" and waits
        m.Type("\x03");
        Assert.Equal("/c $ ", m.WaitFor("$ ", 100_000_000));
        int length = m.Output.Length;
        m.Run(40_000_000);
        log.WriteLine(m.Output);
        Assert.Equal(length, m.Output.Length);                  // neither mkdir nor time -r
        Assert.DoesNotContain("real ", m.Output);
        Assert.DoesNotContain("broken", m.Command("ls"));
    }

    [Fact]
    public void CcDashRCompilesAssemblesAndRuns()
    {
        var m = Machine();
        var (text, _) = Session(m, "cc -r hello", 4);
        Assert.Contains("/c $ cc2 -r hello.c\n", text);
        Assert.Contains("/c $ asm -r hello.asm\n", text);
        Assert.Contains("hello: ", text);
        Assert.EndsWith("/c $ hello\nHello World!\n/c $ ", text);
    }

    [Fact]
    public void AsmDashRDoesNotRunAProgramThatFailedToAssemble()
    {
        var m = Machine();
        m.Command("cp /bin/pwd bad");                           // an old program of that name
        var (text, _) = Session(m, "asm -r bad.asm", 1);
        Assert.DoesNotContain("$ bad", text);
        Assert.Matches(@"\d: .+\n/c \$ $", text);               // asm's error, then the prompt
    }

    [Fact]
    public void TimeAroundCompileAndRun()
    {
        var m = Machine();
        var (text, _) = Session(m, "time cc -r hello", 6);
        Assert.Matches(@"/c \$ hello\nHello World!\n/c \$ time -r [0-9A-F]{8}\nreal \d+\.\d\d\n/c \$ $", text);
    }
}

using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// A program that runs another and carries on afterwards, through the chain queue (Docs/Shell.md,
/// "Chained commands"): time (Applets/Commands/time.asm) queues the command and then its own
/// "time -r start" line (and "!time -o", which a break keeps, for the user LED); cc -r (through cc2 -r) and asm -r compile, assemble and run. Their lines
/// are quiet ("@..."): only the programs' own output shows. A failure is left in the exit status
/// (Address.ExitStatus, 0x0642): 0x02 (Failed) for cc, cc2, asm and time.
/// </summary>
public class ChildProgramTests
{
    private readonly ITestOutputHelper log;

    public ChildProgramTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>cc, asm, chain and the commands (time among them) in /bin, hello.c and bad.asm (which does not assemble) in /c, the current folder.</summary>
    private const ushort ExitStatus = 0x0642;
    private const byte Failed = 0x02;

    /// <summary>The user LED (PA0) is lit: an output, driven high.</summary>
    private static bool LedOn(BiosMachine m) => (m.Sbc.Via.A.Direction & m.Sbc.Via.A.Pins & 0x01) != 0;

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
        var (text, cycles) = Session(m, "time pwd", 1);
        Assert.Matches(@"^/c\nreal 0\.\d\d\n/c \$ $", text);
        Assert.Equal(0, m.Sbc.PeekRam(ExitStatus));
        log.WriteLine($"time's round trip: {cycles - plain:N0} cycles more than pwd alone");
    }

    [Fact]
    public void TimeAroundCcWhichChainsAsm()
    {
        var m = Machine();
        long plain = Session(m, "cc hello", 1).Cycles;
        var (text, cycles) = Session(m, "time cc hello", 1);
        Assert.Matches(@"^Compiling hello\.c\nWrote hello\.asm\nhello: \d+ bytes\nreal 0\.\d\d\n/c \$ $", text);   // cc, cc2, asm, then time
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
        var (text, _) = Session(m, "time nosuch", 1);
        Assert.Matches(@"^file not found\nreal 0\.\d\d\n/c \$ $", text);
        Assert.Equal(Failed, m.Sbc.PeekRam(ExitStatus));       // time fails with its command
    }

    [Fact]
    public void CtrlCDropsTheCommandsLinesAndTimes()
    {
        var m = Machine();
        m.Mark();
        m.Type("time chain -w mkdir broken\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(400_000_000);                                     // time, then its first line: chain queues "mkdir broken" and waits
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
    public void TheUserLedIsOnWhileTheCommandRuns()
    {
        var m = Machine();
        Assert.False(LedOn(m));
        m.Type("time chain -w pwd\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(400_000_000);                                     // chain waits for Ctrl+C
        Assert.True(LedOn(m));
        m.Type("\x03");
        m.WaitFor("$ ", 100_000_000);
        m.Run(40_000_000);
        Assert.False(LedOn(m));                                 // off after a break ("!time -o")
        Assert.DoesNotContain("real ", m.Output);

        Session(m, "time pwd", 1);
        Assert.False(LedOn(m));                                 // off after a normal run
        Assert.Equal(0, m.Sbc.PeekRam(ExitStatus));
        Session(m, "time nosuch", 1);
        Assert.False(LedOn(m));                                 // and after a failure
        Assert.Equal(Failed, m.Sbc.PeekRam(ExitStatus));
    }

    [Fact]
    public void CcDashRCompilesAssemblesAndRuns()
    {
        var m = Machine();
        var (text, _) = Session(m, "cc -r hello", 1);
        Assert.Matches(@"^Compiling hello\.c\nWrote hello\.asm\nhello: \d+ bytes\nHello World!\n/c \$ $", text);
        Assert.Equal(0, m.Sbc.PeekRam(ExitStatus));
    }

    [Fact]
    public void AsmDashRDoesNotRunAProgramThatFailedToAssemble()
    {
        var m = Machine();
        m.Command("cp /bin/pwd bad");                           // an old program of that name
        var (text, _) = Session(m, "asm -r bad.asm", 1);
        Assert.DoesNotContain("$ bad", text);
        Assert.Matches(@"\d: .+\n/c \$ $", text);               // asm's error, then the prompt
        Assert.Equal(Failed, m.Sbc.PeekRam(ExitStatus));
    }

    [Fact]
    public void CcFailsWhenTheSourceIsMissing()
    {
        var m = Machine();
        var (text, _) = Session(m, "cc -r nosuch", 1);
        Assert.DoesNotContain("Wrote", text);
        Assert.Equal(0x10, m.Sbc.PeekRam(ExitStatus));         // the BIOS's FileNotFound, kept (the shell prints it)
        Session(m, "pwd", 1);
        Assert.Equal(0, m.Sbc.PeekRam(ExitStatus));             // the next line's own status
    }

    [Fact]
    public void TimeAroundCompileAndRun()
    {
        var m = Machine();
        var (text, _) = Session(m, "time cc -r hello", 1);
        Assert.Matches(@"^Compiling hello\.c\nWrote hello\.asm\nhello: \d+ bytes\nHello World!\nreal \d+\.\d\d\n/c \$ $", text);
    }
}

using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Chain call: a program leaves a command line that the shell runs when it returns, shown
/// after the prompt as if typed (or not shown, a quiet line: "@..."). Driven by
/// Applets/SysCallTest/Chain.asm ("chain [-w | -l | -q] words"), which first chains "replaced"
/// and then replaces it with its words. The exit status (Address.ExitStatus) is read by
/// Applets/SysCallTest/Status.asm ("status [-f]").
/// </summary>
public class ChainTests
{
    private readonly ITestOutputHelper log;

    public ChainTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/chain", Builds.Applet("SysCallTest/Chain.asm").Image, true);
        m.Disk.Write("bin/status", Builds.Applet("SysCallTest/Status.asm").Image, true);
        m.Boot();
        return m;
    }

    /// <summary>Types a line and returns everything up to the shell's next prompt that waits for the keyboard.</summary>
    private string Session(BiosMachine m, string line, int prompts)
    {
        m.Mark();
        m.Type(line + "\r");
        string text = "";
        for (int i = 0; i < prompts; i++) text += m.WaitFor("$ ", 400_000_000);
        int length = m.Output.Length;
        m.Run(20_000_000);
        Assert.Equal(length, m.Output.Length);                  // nothing more is coming
        log.WriteLine(text);
        return text;
    }

    [Fact]
    public void TheChainedLineRunsWhenTheProgramReturns()
    {
        var m = Machine();
        string text = Session(m, "chain mkdir docs", 2);
        Assert.Equal("chain mkdir docs\n/ $ mkdir docs\n/ $ ", text);       // "replaced" was replaced
        Assert.Equal(0, m.Sbc.Peek(0x29));                      // ChainAt: read to its end
        Assert.Contains("docs", m.Command("ls"));
        Assert.EndsWith("/ $ ", m.Output);
    }

    [Fact]
    public void AQuietLineRunsWithoutPromptOrEcho()
    {
        var m = Machine();
        string text = Session(m, "chain -q mkdir docs", 1);
        Assert.Equal("chain -q mkdir docs\n/ $ ", text);       // mkdir ran, unseen
        Assert.Equal(0, m.Sbc.Peek(0x00) & 0x10);              // Flag.Quiet is off again
        Assert.Contains("docs", m.Command("ls"));
        Assert.Equal("chain -q status\nstatus 00\n/ $ ", Session(m, "chain -q status", 1));   // its own output shows
    }

    [Fact]
    public void ALoudLineAfterAQuietOneIsShown()
    {
        var m = Machine();
        string text = Session(m, "chain chain -q chain mkdir deep", 3);
        Assert.Equal("chain chain -q chain mkdir deep\n/ $ chain -q chain mkdir deep\n/ $ mkdir deep\n/ $ ", text);
        Assert.Contains("deep", m.Command("ls"));
    }

    [Fact]
    public void TheExitStatusIsTheErrorTheLineBeforeLeft()
    {
        var m = Machine();
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));                 // 0 at reset
        Assert.Equal("status\nstatus 00\n/ $ ", Session(m, "status", 1));
        Assert.Equal("nosuch\nfile not found\n/ $ ", Session(m, "nosuch", 1));
        Assert.Equal(0x10, m.Sbc.PeekRam(0x0642));              // FileNotFound
        Assert.Equal("status\nstatus 10\n/ $ ", Session(m, "status", 1));
        Assert.Equal("status -f\nstatus 00\n/ $ ", Session(m, "status -f", 1));   // Failed: no message
        Assert.Equal(0x02, m.Sbc.PeekRam(0x0642));
        Assert.Equal("chain -q status\nstatus 00\n/ $ ", Session(m, "chain -q status", 1));    // chain succeeded
        Assert.Equal("status\nstatus 00\n/ $ ", Session(m, "status", 1));       // the quiet status succeeded
        Assert.Equal("cd nowhere\nfile not found\n/ $ ", Session(m, "cd nowhere", 1));
        Assert.Equal("status\nstatus 10\n/ $ ", Session(m, "status", 1));       // a built-in's error too
    }

    [Fact]
    public void AChainedProgramCanChainAgain()
    {
        var m = Machine();
        string text = Session(m, "chain chain mkdir deep", 3);
        Assert.Equal("chain chain mkdir deep\n/ $ chain mkdir deep\n/ $ mkdir deep\n/ $ ", text);
        Assert.Contains("deep", m.Command("ls"));
    }

    [Fact]
    public void AnEmptyLineCancelsThePendingOne()
    {
        var m = Machine();
        string before = m.Output;
        Assert.Equal("chain\n/ $ ", Session(m, "chain", 1));
        Assert.EndsWith("chain\n/ $ ", m.Output);                // nothing ran after it
        Assert.Equal(before.Length + "chain\n/ $ ".Length, m.Output.Length);
    }

    [Fact]
    public void CtrlCDropsTheChainedLine()
    {
        var m = Machine();
        m.Mark();
        m.Type("chain -w mkdir broken\r");
        m.WaitFor("\n");
        m.Run(20_000_000);                                      // chained, now waiting for the break
        m.Type("\x03");
        Assert.Equal("/ $ ", m.WaitFor("$ ", 100_000_000));
        int length = m.Output.Length;
        m.Run(40_000_000);
        Assert.Equal(length, m.Output.Length);                  // no chained line
        Assert.DoesNotContain("broken", m.Command("ls"));
    }

    /// <summary>A line that starts with '!' is kept by a break and runs, quietly: a program's way back.</summary>
    [Fact]
    public void CtrlCKeepsALineThatStartsWithBang()
    {
        var m = Machine();
        m.Mark();
        m.Type("chain -k mkdir kept\r");
        m.WaitFor("\n");
        m.Run(20_000_000);                                      // chained, now waiting for the break
        m.Type("\x03");
        Assert.Equal("/ $ ", m.WaitFor("$ ", 100_000_000));      // no prompt or echo for it
        Assert.Contains("kept", m.Command("ls"));               // but it ran
    }

    [Fact]
    public void ALineThatIsTooLongIsRefusedAndDropsThePendingOne()
    {
        var m = Machine();
        Assert.Equal(0, m.Sbc.Peek(0x29));                      // ChainAt: nothing pending after reset
        Assert.Equal("chain -l mkdir short\nfilename too long\n/ $ ", Session(m, "chain -l mkdir short", 1));
        Assert.DoesNotContain("short", m.Command("ls"));
    }
}

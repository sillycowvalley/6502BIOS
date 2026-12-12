using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Chain call: a program leaves a command line that the shell runs when it returns, shown
/// after the prompt as if typed. Driven by Applets/SysCallTest/Chain.asm ("chain [-w] words"),
/// which first chains "replaced" and then replaces it with its words.
/// </summary>
public class ChainTests
{
    private readonly ITestOutputHelper log;

    public ChainTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/chain", Builds.Applet("SysCallTest/Chain.asm").Image, true);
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

    [Fact]
    public void ALineThatIsTooLongIsRefusedAndDropsThePendingOne()
    {
        var m = Machine();
        Assert.Equal(0, m.Sbc.Peek(0x29));                      // ChainAt: nothing pending after reset
        Assert.Equal("chain -l mkdir short\nfilename too long\n/ $ ", Session(m, "chain -l mkdir short", 1));
        Assert.DoesNotContain("short", m.Command("ls"));
    }
}

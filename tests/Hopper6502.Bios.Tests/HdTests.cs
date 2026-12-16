using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// hd, the Hopper debugger (Applets/Hopper/VM/hd.asm, Debugger.asm; Docs/Man/man1/hd.1), on the
/// emulated board: a program built with hc -g stops at its first line, then steps over, into and
/// out, shows where it is, its globals and frame, lists its source, stops at a breakpoint and runs
/// to its end.
/// </summary>
public class HdTests
{
    private readonly ITestOutputHelper log;
    public HdTests(ITestOutputHelper log) { this.log = log; }

    private const string Steps = """
        program Steps
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"
            int count;
            int Twice(int v)
            {
                return v + v;
            }
            Hopper()
            {
                count = 1;
                int a = Twice(3);
                count = count + a;
                IO.WriteLn(count.ToString());
            }
        }
        """;

    /// <summary>A line typed at hd's prompt: what it printed up to the next prompt (or the shell's).</summary>
    private string Say(BiosMachine m, string line, string until = "hd> ")
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 400_000_000);
        string text = m.WaitFor(until, 400_000_000).Replace("\r", "");
        log.WriteLine($"hd> {line}\n{text}");
        return text;
    }

    [Fact]
    public void StepsOverIntoAndOutWithBreakpoints()
    {
        var m = Hc2Tests.Card(disk => disk.Write("bin/hd", Builds.Applet("Hopper/VM/hd.asm").Image, true),
            ("usr/src/hopper/steps.hs", Steps.Replace("\r", "") + "\n"));
        m.Command("cd /usr/src/hopper");
        m.Command("hc -g steps", 4_000_000_000);
        string start = Say(m, "hd steps");
        Assert.Contains("/usr/src/hopper/steps.hs(12):         count = 1;", start);
        Assert.Contains("steps.hs(13):         int a = Twice(3);", Say(m, "n"));
        Assert.Contains("steps.hs(8):         return v + v;", Say(m, "s"));
        string where = Say(m, "w");
        Assert.Contains("steps.hs(8)\n/usr/src/hopper/steps.hs(13)\n", where);
        Assert.Contains("steps.hs(14):         count = count + a;", Say(m, "o"));
        Assert.Contains("G0=0x0001", Say(m, "g"));
        Assert.Contains("L0=0x0006", Say(m, "f"));          // a = 6
        string listing = Say(m, "l");
        Assert.Contains(">14         count = count + a;", listing);
        Assert.Contains(" 13         int a = Twice(3);", listing);
        Assert.Contains("steps.hs(15)", Say(m, "b 15"));
        Assert.Contains("no code on line 2", Say(m, "b 2"));
        Assert.Contains("steps.hs(15):         IO.WriteLn(count.ToString());", Say(m, "c"));
        string end = Say(m, "c", "$ ");
        Assert.Contains("7\n", end);
    }
}

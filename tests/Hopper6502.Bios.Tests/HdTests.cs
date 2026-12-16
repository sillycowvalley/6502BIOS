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
        Assert.Contains("Steps.count=1\n", Say(m, "g"));
        Assert.StartsWith("a=6\nhd> ", Say(m, "f"));
        string listing = Say(m, "l");
        Assert.Contains(">14         count = count + a;", listing);
        Assert.Contains(" 13         int a = Twice(3);", listing);
        Assert.Contains("steps.hs(15)", Say(m, "b 15"));
        Assert.Contains("no code on line 2", Say(m, "b 2"));
        Assert.Contains("steps.hs(15):         IO.WriteLn(count.ToString());", Say(m, "c"));
        string end = Say(m, "c", "$ ");
        Assert.Contains("7\n", end);
    }

    private const string Kinds = """
        program Kinds
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"
            bool flag;
            long big;
            string text;
            float ratio;
            int[3] slots;
            Show(int n, ref uint u)
            {
                char c = 'x';
                byte b = 200;
                u = u + 1;
            }
            Hopper()
            {
                flag = true;
                big = -70000;
                text = "hello";
                ratio = 1.5;
                uint u = 40000;
                Show(-5, ref u);
                IO.WriteLn(u.ToString());
            }
        }
        """;

    /// <summary>g and f by name: each kind as its value (an object or a ref as its word).</summary>
    [Fact]
    public void ShowsVariablesByName()
    {
        var m = Hc2Tests.Card(disk => disk.Write("bin/hd", Builds.Applet("Hopper/VM/hd.asm").Image, true),
            ("usr/src/hopper/kinds.hs", Kinds.Replace("\r", "") + "\n"));
        m.Command("cd /usr/src/hopper");
        string built = m.Command("hc -g kinds", 4_000_000_000) + m.FollowChain(4_000_000_000);
        Assert.Contains("kinds Created", built);
        Say(m, "hd kinds");
        Say(m, "b 23");                                      // Show(-5, ref u);
        Say(m, "c");
        Assert.Contains("u=40000\n", Say(m, "f"));
        string globals = Say(m, "g");
        Assert.Contains("Kinds.flag=true\n", globals);
        Assert.Contains("Kinds.big=-70000\n", globals);
        Assert.Contains("Kinds.text=\"hello\"\n", globals);
        Assert.Contains("Kinds.ratio=1.500000\n", globals);
        Assert.Matches(@"Kinds\.slots=0x[0-9A-F]{4} \n", globals);
        Say(m, "s");                                         // into Show: char c = 'x';
        Say(m, "n");
        Say(m, "n");                                         // u = u + 1;
        string frame = Say(m, "f");
        Assert.Contains("c='x'\n", frame);
        Assert.Contains("b=200\n", frame);
        Assert.Contains("n=-5\n", frame);
        Assert.Matches(@"u=0x[0-9A-F]{4} \n", frame);        // a ref: the address
        Assert.Contains("40001\n", Say(m, "c", "$ "));
    }
}

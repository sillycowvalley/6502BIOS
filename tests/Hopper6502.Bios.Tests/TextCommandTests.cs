using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The /bin commands that read text files, as Ken's: more, head and tail (no standard input on
/// this board, so a file is always named).
/// </summary>
public class TextCommandTests
{
    private readonly ITestOutputHelper log;

    public TextCommandTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false).WithCommands();
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    private string Run(BoardConsole m, string line)
    {
        string text = m.Command(line, 400_000_000);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    private static string Lines(int from, int to) => string.Concat(Enumerable.Range(from, to - from + 1).Select(i => $"line {i}\n"));

    private static byte[] Ascii(string text) => Encoding.ASCII.GetBytes(text);

    [Fact]
    public void HeadPrintsTheFirstLines()
    {
        var m = Machine(d =>
        {
            d.Write("long", Ascii(Lines(1, 600)), false);       // more than one 256-byte buffer
            d.Write("short", Ascii("a\nb\nc"), false);           // no newline at the end
        });
        Assert.Equal(Lines(1, 10), Run(m, "head long"));
        Assert.Equal(Lines(1, 3), Run(m, "head -n 3 long"));
        Assert.Equal(Lines(1, 2), Run(m, "head -2 long"));
        Assert.Equal(Lines(1, 300), Run(m, "head -n 300 long"));
        Assert.Equal("a\nb\n", Run(m, "head short"));                  // and "c" before the prompt, on its line
        Assert.Equal("", Run(m, "head -n 0 long"));
        Assert.Equal("==> short <==\na\n\n==> long <==\n" + Lines(1, 1), Run(m, "head -1 short long"));
        Assert.Equal("nothing: file not found\n==> long <==\nline 1\n", Run(m, "head -1 nothing long"));
        Assert.Equal("x: not a number\n", Run(m, "head -n x long"));
        Assert.Equal("filename expected\n", Run(m, "head"));
    }

    [Fact]
    public void TailPrintsTheLastLines()
    {
        var m = Machine(d =>
        {
            d.Write("long", Ascii(Lines(1, 600)), false);
            d.Write("short", Ascii("a\nb\nc"), false);
            d.Write("empty", Array.Empty<byte>(), false);
        });
        Assert.Equal(Lines(591, 600), Run(m, "tail long"));
        Assert.Equal(Lines(598, 600), Run(m, "tail -n 3 long"));
        Assert.Equal(Lines(301, 600), Run(m, "tail -300 long"));
        Assert.Equal("b\n", Run(m, "tail -2 short"));                   // and "c", before the prompt
        Assert.Equal("a\nb\n", Run(m, "tail short"));
        Assert.Equal("", Run(m, "tail empty"));
        Assert.Equal("", Run(m, "tail -n 0 long"));
        Assert.Equal("==> short <==\nc\n==> long <==\n" + Lines(600, 600), Run(m, "tail -1 short long"));
        Assert.Equal("nothing: file not found\n", Run(m, "tail nothing"));
    }

    [Fact]
    public void MoreShowsAScreenAtATime()
    {
        var m = Machine(d =>
        {
            d.Write("f", Ascii(Lines(1, 50)), false);
            d.Write("small", Ascii("one\ntwo\n"), false);
            d.Write("wide", Ascii(new string('w', 200) + "\n" + Lines(1, 30)), false);
        });
        Assert.Equal("one\ntwo\n", Run(m, "more small"));      // under a screen: no wait

        m.Mark();
        m.Type("more f\r");
        m.WaitFor("\n");
        Assert.Equal(Lines(1, 23) + "--More--", m.WaitFor("--More--"));
        m.Type(" ");                                            // the next screen
        Assert.Equal("\r        \r" + Lines(24, 46) + "--More--", m.WaitFor("--More--"));
        m.Type("\r");                                           // one more line
        Assert.Equal("\r        \r" + Lines(47, 47) + "--More--", m.WaitFor("--More--"));
        m.Type("q");
        Assert.StartsWith("\r        \r/ $ ", m.WaitFor("$ "));

        m.Mark();
        m.Type("more wide\r");
        m.WaitFor("\n");
        Assert.Equal(new string('w', 200) + "\n" + Lines(1, 20) + "--More--", m.WaitFor("--More--"));   // 200 characters take 3 lines
        m.Type("\x03");                                         // Ctrl-C stops too
        m.WaitFor("$ ");

        m.Mark();
        m.Type("more small small\r");
        m.WaitFor("\n");
        Assert.Equal("==> small <==\none\ntwo\n\n==> small <==\none\ntwo\n", BoardConsole.BeforePrompt(m.WaitFor("$ ")));
        Assert.Equal("filename expected\n", Run(m, "more"));
    }
}

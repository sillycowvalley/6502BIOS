using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The /bin commands that read text files, as Ken's: more, head, tail, wc, grep and cmp (no standard input on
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

    /// <summary>The last command line's exit status (Address.ExitStatus): 0, or 0x02 Failed.</summary>
    private static byte Status(BiosMachine m) => m.Sbc.PeekRam(0x0642);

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
            d.Write("exact", Ascii(Lines(1, 23)), false);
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
        Assert.Equal("::::::::::::::\nsmall\n::::::::::::::\none\ntwo\n::::::::::::::\nsmall\n::::::::::::::\none\ntwo\n", BoardConsole.BeforePrompt(m.WaitFor("$ ")));
        Assert.Equal(Lines(1, 23), Run(m, "more exact"));       // exactly a screen: no --More--

        m.Mark();
        m.Type("more f\r");
        m.WaitFor("\n");
        m.WaitFor("--More--");
        m.Type("x");                                            // any other key: the next screen
        Assert.Equal("\r        \r" + Lines(24, 46) + "--More--", m.WaitFor("--More--"));
        m.Type("Q");
        Assert.StartsWith("\r        \r/ $ ", m.WaitFor("$ "));
        Assert.Equal("filename expected\n", Run(m, "more"));
    }

    [Fact]
    public void WcCountsLinesWordsAndBytes()
    {
        string text = "the quick  brown\tfox\njumps over\n\nthe lazy dog";
        var m = Machine(d =>
        {
            d.Write("a", Ascii(text), false);
            d.Write("long", Ascii(Lines(1, 2000)), false);   // 18,893 bytes
            d.Write("empty", Array.Empty<byte>(), false);
        });
        Assert.Equal("      3       9      45 a\n", Run(m, "wc a"));
        Assert.Equal("   2000    4000   18893 long\n", Run(m, "wc long"));
        Assert.Equal("      0       0       0 empty\n", Run(m, "wc empty"));
        Assert.Equal(
            "      3       9      45 a\n" +
            "nothing: file not found\n" +
            "   2000    4000   18893 long\n" +
            "   2003    4009   18938 total\n", Run(m, "wc a nothing long"));
        Assert.Equal("filename expected\n", Run(m, "wc"));
    }

    [Fact]
    public void GrepPrintsTheLinesThatHoldTheText()
    {
        var m = Machine(d =>
        {
            d.Write("a", Ascii("apple pie\nbanana\npineapple\ncherry\napple"), false);
            d.Write("b", Ascii(Lines(1, 300)), false);
        });
        Assert.Equal("apple pie\npineapple\napple\n", Run(m, "grep apple a"));   // a last line without a line end too
        Assert.Equal("banana\ncherry\n", Run(m, "grep -v apple a"));
        Assert.Equal("3\n", Run(m, "grep -c apple a"));
        Assert.Equal("2:banana\n4:cherry\n", Run(m, "grep -vn apple a"));
        Assert.Equal("1:apple pie\n3:pineapple\n5:apple\n", Run(m, "grep -n apple a"));
        Assert.Equal("nothing: file not found\nb:line 299\n", Run(m, "grep 299 a nothing b"));
        Assert.Equal("13\n", Run(m, "grep -c 25 b"));                // 25, 125, 225, 250-259
        Assert.Equal("a:0\nb:300\n", Run(m, "grep -c line a b"));
        Assert.Equal(0, Status(m));                                   // a line selected
        Assert.Equal("", Run(m, "grep Apple a"));                     // case matters
        Assert.Equal(2, Status(m));                                   // Failed: none
        Assert.Equal("", Run(m, "grep -q apple a b"));                // -q: only the status
        Assert.Equal(0, Status(m));
        Assert.Equal("", Run(m, "grep -q Apple a b"));
        Assert.Equal(2, Status(m));
        Assert.Equal("apple pie\npineapple\napple\n", Run(m, "grep -i APPLE a"));   // -i: it does not
        Assert.Equal("1:apple pie\n", Run(m, "grep -in PIE a"));
        Assert.Equal("a\n", Run(m, "grep -l apple a b"));            // -l: the files' names
        Assert.Equal("a\nb\n", Run(m, "grep -l e a b"));
        Assert.Equal("nothing: file not found\n", Run(m, "grep x nothing"));
        Assert.Equal(2, Status(m));
        Assert.Equal("filename expected\n", Run(m, "grep apple"));
    }

    [Fact]
    public void CmpFindsTheFirstDifference()
    {
        byte[] big = Enumerable.Range(0, 3000).Select(i => (byte)(i % 7 == 6 ? '\n' : 'a' + i % 7)).ToArray();
        byte[] changed = (byte[])big.Clone();
        changed[2500] = (byte)'z';
        var m = Machine(d =>
        {
            d.Write("x", big, false);
            d.Write("y", big, false);
            d.Write("z", changed, false);
            d.Write("short", big[..100], false);
            d.Write("w", Ascii("abcdefghije\nk"), false);
            d.Write("v", Ascii("abcdefghij\ngk"), false);
        });
        Assert.Equal("", Run(m, "cmp x y"));
        Assert.Equal(0, Status(m));
        Assert.Equal("x z differ: char 2501, line 358\n", Run(m, "cmp x z"));
        Assert.Equal(2, Status(m));                                   // Failed: they differ
        Assert.Equal("", Run(m, "cmp -s x z"));                       // -s: only the status
        Assert.Equal(2, Status(m));
        Assert.Equal("", Run(m, "cmp -s x y"));
        Assert.Equal(0, Status(m));
        Assert.Equal("", Run(m, "cmp -s short x"));
        Assert.Equal(2, Status(m));
        Assert.Equal("", Run(m, "cmp -sl x z"));
        Assert.Equal(2, Status(m));
        Assert.Equal("EOF on short\n", Run(m, "cmp short x"));
        Assert.Equal(" 2501 142 172\n", Run(m, "cmp -l x z"));      // 'b' and 'z' in octal
        Assert.Equal("   11 145  12\n   12  12 147\n", Run(m, "cmp -l w v"));
        Assert.Equal("EOF on short\n", Run(m, "cmp -l short x"));
        Assert.Equal("EOF on short\n", Run(m, "cmp x short"));
        Assert.Equal("nothing: file not found\n", Run(m, "cmp nothing x"));
        Assert.Equal(2, Status(m));
        Assert.Equal("nothing: file not found\n", Run(m, "cmp x nothing"));
        Assert.Equal("filename expected\n", Run(m, "cmp x"));
    }
}

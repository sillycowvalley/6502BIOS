using System.Text;
using System.Text.RegularExpressions;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// man (Applets/Commands/man.asm): finds a page in /usr/man and formats its -man macros for
/// the console, paging with --More--.
/// </summary>
public class ManTests
{
    private readonly ITestOutputHelper log;

    public ManTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The repository's pages (Docs/Man/manN/name.N), as the board's paths.</summary>
    public static IEnumerable<(string Path, byte[] Data)> Pages()
    {
        string root = TestPaths.Repo(Path.Combine("Docs", "Man"));
        foreach (string folder in Directory.GetDirectories(root, "man*").OrderBy(f => f, StringComparer.Ordinal))
        {
            foreach (string file in Directory.GetFiles(folder).OrderBy(f => f, StringComparer.Ordinal))
            {
                byte[] data = File.ReadAllBytes(file).Where(b => b != '\r').ToArray();
                yield return ($"usr/man/{Path.GetFileName(folder)}/{Path.GetFileName(file)}", data);
            }
        }
    }

    private static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        var disk = m.Disk;
        disk.Write("bin/man", Builds.Applet("Commands/man.asm").Image, true);
        disk.MakeFolder("usr");
        disk.MakeFolder("usr/man");
        foreach (var folder in Pages().Select(p => p.Path[..p.Path.LastIndexOf('/')]).Distinct()) disk.MakeFolder(folder);
        foreach (var (path, data) in Pages()) disk.Write(path, data, false);
        m.Boot();
        return m;
    }

    /// <summary>The console's text without its SGR escapes.</summary>
    public static string Plain(string text) => Regex.Replace(text, "\x1B\\[[0-9;]*[mK]", "");

    [Fact]
    public void ManIsSmall()
    {
        int size = Builds.Applet("Commands/man.asm").Image.Length;
        log.WriteLine($"man: {size} bytes");
        Assert.True(size < 2048, $"man is {size} bytes");
    }

    [Fact]
    public void ManFormatsAPage()
    {
        var m = Machine();
        m.Mark();
        m.Type("man man\r" + new string(' ', 8));
        m.WaitFor("\n");
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 2_000_000_000));
        log.WriteLine(Plain(text));
        string plain = Plain(text);
        Assert.StartsWith("MAN(1)", plain);
        Assert.Contains("NAME\n     man - print sections of this manual\n", plain);
        Assert.Contains("--More--", plain);
        Assert.Contains("\x1B[0;1mman \x1B[0mfinds", text);             // a name in bold
        Assert.Contains("\x1B[0;4msection\x1B[0m", text);              // an argument underlined
        Assert.All(plain.Split('\n'), l => Assert.True(Regex.Replace(l, ".*\r", "").Length <= 78, l));
    }

    /// <summary>Runs off a page given as text (as /usr/man/man1/x.1), every screen shown; returns the plain text.</summary>
    private string Format(string page)
    {
        var m = new BiosMachine(boot: false).WithCommands();
        var disk = m.Disk;
        disk.Write("bin/man", Builds.Applet("Commands/man.asm").Image, true);
        disk.MakeFolder("usr");
        disk.MakeFolder("usr/man");
        disk.MakeFolder("usr/man/man1");
        disk.Write("usr/man/man1/x.1", Encoding.ASCII.GetBytes(page), false);
        m.Boot();
        m.Mark();
        m.Type("man x\r" + new string(' ', 20));
        m.WaitFor("\n");
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 2_000_000_000));
        log.WriteLine(text.Replace("\x1B", "^"));
        return Plain(text);
    }

    [Fact]
    public void MacrosFormat()
    {
        string page = ".TH X 1\n.SH NAME\nx \\- y\n.SH OPTIONS\n.TP 4\n.B \\-a\nall\n.TP\n.B \\-longer\nbody\n" +
            ".PP\n.BR sh (1),\n.IR x y\nz\\fBb\\fPc \"q\"\n.sp\n.nf\na  b\n.fi\n.RS 3\nin\n.RE\nout\n.IP * 2\nitem\n" +
            ".SS Sub\n.I\nunder line\n.\\\" a comment\n" + string.Join(" ", Enumerable.Repeat("word", 20)) + "\n";
        string expected =
            "X(1)" + new string(' ', 70) + "X(1)\n" +
            "\n" +
            "NAME\n" +
            "     x - y\n" +
            "\n" +
            "OPTIONS\n" +
            "\n" +
            "     -a  all\n" +
            "\n" +
            "     -longer\n" +
            "         body\n" +                                   // the prevailing indent, 4
            "\n" +
            "     sh(1), xy zbc \"q\"\n" +
            "\n" +
            "     a  b\n" +
            "        in\n" +
            "     out\n" +
            "\n" +
            "     * item\n" +
            "\n" +
            "   Sub\n" +
            "     under line " + string.Join(" ", Enumerable.Repeat("word", 12)) + "\n" +
            "     " + string.Join(" ", Enumerable.Repeat("word", 8)) + "\n";
        Assert.Equal(expected, Format(page));
    }

    /// <summary>Types "man name" and a space at each --More--; returns what it printed before the prompt.</summary>
    private static string RunOff(BiosMachine m, string name)
    {
        int start = m.Output.Length;
        m.Type($"man {name}\r");
        int answered = 0;
        while (true)
        {
            m.Run(200_000);
            string seen = m.Output[start..];
            int mores = Regex.Matches(seen, "--More--").Count;
            if (mores > answered) { m.Type(" "); answered = mores; }
            else if (seen.EndsWith("$ ", StringComparison.Ordinal) && seen.Contains('\n'))
            {
                // the prompt, or a page's own "$ " (pas.1's example) caught mid-line: done once nothing more comes
                int length = m.Output.Length;
                m.Run(2_000_000);
                if (m.Output.Length == length) break;
            }
            Assert.True(m.Cycles < 100_000_000_000, "man did not finish");
        }
        string text = m.Output[start..];
        text = text[(text.IndexOf('\n') + 1)..];                       // after the echo
        return BoardConsole.BeforePrompt(text);
    }

    /// <summary>Every page runs off on the board: its header first, no line over 78 columns, no text lost.</summary>
    [Fact]
    public void EveryPageFormats()
    {
        var m = Machine();
        foreach (var (path, data) in Pages())
        {
            string name = Path.GetFileNameWithoutExtension(path);
            string plain = Plain(RunOff(m, name));
            plain = Regex.Replace(plain, "--More--\r", "");
            Assert.StartsWith(name.ToUpperInvariant() + "(1)", plain);
            Assert.All(plain.Split('\n'), l => Assert.True(l.Length <= 78, $"{name}: {l}"));
            Assert.Contains("NAME\n     " + name + " ", plain);
            if (name != "man") Assert.DoesNotContain("\\", plain);         // no escape left unread (man.1 shows them)
        }
    }

    [Fact]
    public void ManSaysWhenThereIsNoPage()
    {
        var m = Machine();
        Assert.Equal("No manual entry for nothing.\n", m.Command("man nothing", 400_000_000));
        Assert.Equal("filename expected\n", m.Command("man", 400_000_000));
    }

    [Fact]
    public void QuitStopsAtMore()
    {
        var m = Machine();
        m.Mark();
        m.Type("man man\rq");
        m.WaitFor("\n");
        string plain = Plain(BoardConsole.BeforePrompt(m.WaitFor("$ ", 2_000_000_000)));
        Assert.Equal(29, plain.Split('\n').Length);                  // 28 lines, then --More-- erased
        Assert.DoesNotContain("DIAGNOSTICS", plain);
    }
}

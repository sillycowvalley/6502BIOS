using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// gibl, Gordon Henderson's GIBL release 4 ported to the BIOS (Applets/GIBL), on the emulated v2 board,
/// driven through its console: lines typed end with a carriage return, the board's lines end with a
/// line feed, and the shell's prompt is "/ $ ". His programs (Applets/GIBL/Samples) run unchanged.
/// </summary>
public class GiblTests
{
    internal const double Hz = HopperSbcV2.FastClockHz;
    private readonly ITestOutputHelper log;

    public GiblTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The board with /bin/gibl and the samples (Applets/GIBL/Samples) in the root folder.</summary>
    internal static BiosMachine Machine()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/gibl", Builds.Applet("GIBL/gibl.asm").Image, true);
        foreach (string path in Directory.GetFiles(TestPaths.Repo("Applets/GIBL/Samples"), "*.bas").OrderBy(p => p, StringComparer.Ordinal))
            m.Disk.Write(Path.GetFileName(path), File.ReadAllBytes(path), false);
        m.Boot();
        return m;
    }

    /// <summary>
    /// Types each step's text, then runs until its trigger has appeared. Returns everything
    /// the board sent from the first step on.
    /// </summary>
    private string Session(BiosMachine m, params (string Send, string Until)[] steps)
    {
        m.Mark();
        var all = new StringBuilder();
        foreach (var (send, until) in steps)
        {
            m.Type(send);
            all.Append(m.WaitFor(until, 2_000_000_000));
        }
        string text = all.ToString();
        log.WriteLine(text);
        return text;
    }

    /// <summary>
    /// Runs "gibl NAME" (with what INPUT will read typed ahead) and returns its output, without the
    /// command line, and its cycles from the Enter to the shell's prompt, loading included.
    /// </summary>
    internal static (string Text, long Cycles) RunFile(BiosMachine m, string name, string input = "")
    {
        m.Mark();
        m.Type("gibl " + name + "\r" + input);
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = m.WaitFor("/ $ ", 20_000_000_000);
        long cycles = m.LastMatchCycle - start;
        return (BoardConsole.BeforePrompt(text), cycles);
    }

    [Fact]
    public void LinesAreStoredListedAndRun()
    {
        // His LIST shows the number in five columns, a space and the line as typed after the
        // number (so "20 PRINT" lists with two spaces). After a command the > prompt comes after a
        // blank line (ilStart: newLine). Ctrl-D on an empty line goes back to the shell.
        var m = Machine();
        string text = Session(m,
            ("gibl\r", "\n>"),
            ("20 PRINT \"TWO\"\r", ">"),
            ("10PRINT \"ONE\";\r", ">"),
            ("30 PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\r", ">"),
            ("LIST\r", "\n>"),
            ("RUN\r", "\n>"),
            ("20\r", ">"),
            ("LIST\r", "\n>"),
            ("\x04", "$ "));
        Assert.Equal(
            "gibl\n" +
            "GIBL: [v04]\n" +
            "\n" +
            ">20 PRINT \"TWO\"\n" +
            ">10PRINT \"ONE\";\n" +
            ">30 PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\n" +
            ">LIST\n" +
            "   10 PRINT \"ONE\";\n" +
            "   20  PRINT \"TWO\"\n" +
            "   30  PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\n" +
            "\n" +
            ">RUN\n" +
            "ONETWO\n" +
            "42 -2 1 00FF 255\n" +
            "\n" +
            ">20\n" +
            ">LIST\n" +
            "   10 PRINT \"ONE\";\n" +
            "   30  PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\n" +
            "\n" +
            ">/ $ ", text);
    }

    [Fact]
    public void ErrorsAreHisMessages()
    {
        // At the prompt "<name> ERROR"; in a program " AT <line>" follows. Ctrl-C stops a running
        // program: BRK, without ERROR. FOR is for programs only (STMT).
        var m = Machine();
        string text = Session(m,
            ("gibl\r", "\n>"),
            ("PRINT 1/0\r", "\n>"),
            ("PRINT (1\r", "\n>"),
            ("FOR I=1 TO 2\r", "\n>"),
            ("10 A=1\r", ">"),
            ("20 GOTO 99\r", ">"),
            ("RUN\r", "\n>"),
            ("20 RETURN\r", ">"),
            ("RUN\r", "\n>"),
            ("20 A=32767+1\r", ">"),
            ("RUN\r", "\n>"),
            ("20 GOTO 20\r", ">"),
            ("RUN\r", "RUN\n"));
        Assert.Equal(
            "gibl\n" +
            "GIBL: [v04]\n" +
            "\n" +
            ">PRINT 1/0\n" +
            "\n" +
            "DIV0 ERROR\n" +
            ">PRINT (1\n" +
            "\n" +
            "SNTX ERROR\n" +
            ">FOR I=1 TO 2\n" +
            "\n" +
            "STMT ERROR\n" +
            ">10 A=1\n" +
            ">20 GOTO 99\n" +
            ">RUN\n" +
            "\n" +
            "NOGO ERROR AT 20\n" +
            ">20 RETURN\n" +
            ">RUN\n" +
            "\n" +
            "RTRN ERROR AT 20\n" +
            ">20 A=32767+1\n" +
            ">RUN\n" +
            "\n" +
            "VALU ERROR AT 20\n" +
            ">20 GOTO 20\n" +
            ">RUN\n", text);
        m.Run(5_000_000);
        m.Mark();
        m.Type("\x03");
        string stopped = m.WaitFor(">", 50_000_000);
        log.WriteLine(stopped);
        Assert.Equal("\nBRK AT 20\n>", stopped);
    }

    [Fact]
    public void SaveLoadChainAndDir()
    {
        // SV writes the program as text, each line its number and the line as stored; LD types a
        // file in (no echo), CH types it in and then RUN. ".bas" is added to a name with no dot.
        // DIR lists the folder. A file that is not there: FILE ERROR; no name: SNTX.
        var m = Machine();
        string text = Session(m,
            ("gibl\r", "\n>"),
            ("10 PRINT \"HI\"\r", ">"),
            ("300PRINT 300\r", ">"),
            ("SV prog\r", "\n>"),
            ("NEW\r", "\n>"),
            ("LIST\r", "\n>"),
            ("LD prog\r", "\n>"),
            ("LIST\r", "\n>"),
            ("NEW\r", "\n>"),
            ("CH prog.bas\r", "\n>"),
            ("LD nosuch\r", "\n>"),
            ("SV\r", "\n>"),
            ("DIR\r", "\n>"),
            ("\x04", "$ "));
        Assert.Equal(
            "gibl\n" +
            "GIBL: [v04]\n" +
            "\n" +
            ">10 PRINT \"HI\"\n" +
            ">300PRINT 300\n" +
            ">SV prog\n" +
            "\n" +
            ">NEW\n" +
            "\n" +
            ">LIST\n" +
            "\n" +
            ">LD prog\n" +
            "\n" +
            ">LIST\n" +
            "   10  PRINT \"HI\"\n" +
            "  300 PRINT 300\n" +
            "\n" +
            ">NEW\n" +
            "\n" +
            ">CH prog.bas\n" +
            "\n" +
            "HI\n" +
            "300\n" +
            "\n" +
            ">LD nosuch\n" +
            "\n" +
            "FILE ERROR\n" +
            ">SV\n" +
            "\n" +
            "SNTX ERROR\n" +
            ">DIR\n" +
            "bin/\n" +
            "Mandelbrot.bas\n" +
            "byte.bas\n" +
            "nrl.bas\n" +
            "prime.bas\n" +
            "sieve.bas\n" +
            "prog.bas\n" +
            "\n" +
            ">/ $ ", text);
        Assert.Equal("10 PRINT \"HI\"\n300PRINT 300\n", Encoding.ASCII.GetString(m.Disk.Read("prog.bas")));
    }

    [Fact]
    public void HisQuirksAreKept()
    {
        // As in his code, and so in every GIBL here: AND keeps the left side's high byte; OLD (and
        // LD) set the first line's high byte to 0 (NEW sets it to 0xFF), so line 300 comes back as
        // 44; at the prompt a colon ends the line (stmtNext goes back to the prompt when not
        // running); LIST leaves @, the print width, at 4.
        var m = Machine();
        string text = Session(m,
            ("gibl\r", "\n>"),
            ("PRINT 256 AND 0, \" \", 3 AND 5, \" \", 256 OR 1, \" \", 6 EOR 3\r", "\n>"),
            ("300 PRINT 1\r", ">"),
            ("NEW\r", "\n>"),
            ("OLD\r", "\n>"),
            ("LIST\r", "\n>"),
            ("PRINT 7:PRINT 8\r", "\n>"));
        Assert.Equal(
            "gibl\n" +
            "GIBL: [v04]\n" +
            "\n" +
            ">PRINT 256 AND 0, \" \", 3 AND 5, \" \", 256 OR 1, \" \", 6 EOR 3\n" +
            "256 1 257 5\n" +
            "\n" +
            ">300 PRINT 1\n" +
            ">NEW\n" +
            "\n" +
            ">OLD\n" +
            "\n" +
            ">LIST\n" +
            "   44  PRINT 1\n" +
            "\n" +
            ">PRINT 7:PRINT 8\n" +
            "    7\n" +
            "\n" +
            ">", text);
    }

    [Fact]
    public void TheTimerCountsHundredths()
    {
        // !160 = 0 starts it; !160 reads the BIOS's milliseconds / 10 since then
        var m = Machine();
        string text = Session(m,
            ("gibl\r", "\n>"),
            ("10 !160=0:A=?36:B=?37\r", ">"),
            ("20 FOR I=1 TO 3000:NEXT I\r", ">"),
            ("30 T=!160:C=?36:D=?37\r", ">"),
            ("40 PRINT T, \" \", (D*256+C-B*256-A)/10\r", ">"),
            ("RUN\r", "\n>"));
        string[] numbers = text.Split('\n')[^3].Split(' ');
        int t = int.Parse(numbers[0]), ms10 = int.Parse(numbers[1]);
        Assert.InRange(t, 30, 60);
        Assert.InRange(t - ms10, -1, 1);
    }

    [Fact]
    public void Sieve()
    {
        // sieve.bas: the primes below 78 * 29 as a screen of dots and stars
        var m = Machine();
        var (text, cycles) = RunFile(m, "sieve");                   // ".bas" is added
        log.WriteLine(text);
        log.WriteLine($"sieve.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        // the program's own sieve: flags 0 to L, primes from 2 to its integer square root (Heron's
        // method, 47), each striking out 2F, 3F, ... while below L (L itself is never struck out)
        const int limit = 78 * 29 - 1;
        var flags = Enumerable.Repeat(true, limit + 1).ToArray();
        flags[0] = flags[1] = false;
        for (int f = 2; f <= 47; f++)
        {
            if (!flags[f]) continue;
            int j = f + f;
            do { flags[j] = false; j += f; } while (j < limit);
        }
        var expected = new StringBuilder("\n\n\fUpper limit is: 47\nFinding...\n");
        for (int i = 0; i <= limit; i++)
        {
            expected.Append(flags[i] ? '*' : '.');
            if (i % 78 == 77) expected.Append('\n');
        }
        expected.Append('\n');
        Assert.Equal(expected.ToString(), text);
    }

    [Fact]
    public void Nrl()
    {
        // nrl.bas: ten dots, 10000 and its time (here !160 / 10 seconds, as the file prints it)
        var m = Machine();
        var (text, cycles) = RunFile(m, "nrl.bas");
        log.WriteLine(text);
        log.WriteLine($"nrl.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        Assert.Matches("^\n\nS\n\\.\\.\\.\\.\\.\\.\\.\\.\\.\\.10000\nE\nTime: [0-9]+\\.[0-9] seconds\n\n$", text);
    }

    [Fact]
    public void Prime()
    {
        // prime.bas: INPUT the upper limit (typed ahead), then the primes in fields of 5, ten a line
        var m = Machine();
        var (text, cycles) = RunFile(m, "prime.bas", "100\r");
        log.WriteLine(text);
        log.WriteLine($"prime.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        Assert.Equal(
            "\n\n\fFind Prime numbers..\n" +
            "Upper limit ?100\n" +
            "    1    2    3    5    7   11   13   17   19   23\n" +
            "   29   31   37   41   43   47   53   59   61   67\n" +
            "   71   73   79   83   89   97\n" +
            "Found 26 primes.\n" +
            "\n", text);
    }
}

/// <summary>
/// Gordon's Mandelbrot.bas on gibl: the reference row for the GIBLs in Benchmarks/README.md (its
/// own class, so that it runs beside the others). Fails if it gets more than 10% slower.
/// </summary>
public class GiblMandelbrotTests
{
    public const long Recorded = 1_275_732_287;
    private readonly ITestOutputHelper log;

    public GiblMandelbrotTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void Mandelbrot()
    {
        var m = GiblTests.Machine();
        var (text, cycles) = GiblTests.RunFile(m, "Mandelbrot.bas");
        log.WriteLine(text);
        log.WriteLine($"Mandelbrot.bas: {cycles:N0} cycles, {cycles / GiblTests.Hz:F3} s at 14.7456 MHz");
        string head = "\n\n\fMandelbrot - Gordon's TinyBasic - Integers\nStart\n";
        Assert.StartsWith(head + RegularBenchmarkTests.MandelbrotPicture() + "Finished\nTime: ", text);
        Assert.Matches("Time: [0-9]+\\.[0-9] seconds\n\n$", text);
        Assert.True(cycles <= Recorded * 11 / 10, $"Mandelbrot.bas: {cycles} cycles, recorded {Recorded}");
    }
}

/// <summary>
/// byte.bas, the BYTE sieve in GIBL: 6.1 billion cycles, about ten minutes of emulation, so it runs
/// only when HOPPER6502_SLOW_TESTS is set. The Hopper repository's copy uses Tigger BASIC's @(F,I)
/// arrays, which GIBL release 4 does not have; Applets/GIBL/Samples/byte.bas reads ?(F+I) instead.
/// </summary>
public class GiblByteTests
{
    private readonly ITestOutputHelper log;

    public GiblByteTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>A test that runs only when HOPPER6502_SLOW_TESTS is set.</summary>
    public sealed class SlowFactAttribute : FactAttribute
    {
        public SlowFactAttribute()
        {
            if (Environment.GetEnvironmentVariable("HOPPER6502_SLOW_TESTS") == null)
                Skip = "Set HOPPER6502_SLOW_TESTS to run the tests that take minutes";
        }
    }

    [SlowFact]
    public void ByteSieve()
    {
        var m = GiblTests.Machine();
        var (text, cycles) = GiblTests.RunFile(m, "byte.bas");
        log.WriteLine(text);
        log.WriteLine($"byte.bas: {cycles:N0} cycles, {cycles / GiblTests.Hz:F3} s at 14.7456 MHz");
        Assert.StartsWith("\n\n\f1983 BYTE Magazine Sieve Benchmark (in GIBL)\n10 iterations\n..........1899Primes\nTime: ", text);
    }
}

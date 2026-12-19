using System.Text;
using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// GIBL in Hopper (Applets/Hopper/Samples/GIBL/gibl.hs), run by the Hopper VM as "hvm gibl" on the
/// emulated v2 board: the native port's sessions (GiblTests), with the same output, and Gordon's
/// programs unchanged. The native port is the reference; where the two differ is in
/// Applets/Hopper/Samples/GIBL/README.md (TOP and PAGE, ! and ? outside its memory).
/// </summary>
public class HopperGiblTests
{
    internal const double Hz = HopperSbcV2.FastClockHz;
    private readonly ITestOutputHelper log;

    public HopperGiblTests(ITestOutputHelper log) { this.log = log; }

    private static byte[]? program;

    /// <summary>The board with /bin/hvm, gibl (the compiled sample) and Gordon's programs in the root folder.</summary>
    internal static BiosMachine Machine()
    {
        if (program == null)
        {
            var result = HopperCompiler.Compile(TestPaths.Repo("Applets/Hopper/Samples/GIBL/gibl.hs"),
                new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
            Assert.True(result.Success, string.Join("\n", result.Messages));
            program = result.Program!.ToBytes();
        }
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("gibl", program, (byte)0x20);
        foreach (string path in Directory.GetFiles(TestPaths.Repo("Applets/GIBL/Samples"), "*.bas").OrderBy(p => p, StringComparer.Ordinal))
            m.Disk.Write(Path.GetFileName(path), File.ReadAllBytes(path), false);
        m.Boot();
        return m;
    }

    /// <summary>Types each step's text, then runs until its trigger has appeared; everything the board sent.</summary>
    private string Session(BiosMachine m, params (string Send, string Until)[] steps)
    {
        m.Mark();
        var all = new StringBuilder();
        foreach (var (send, until) in steps)
        {
            m.Type(send);
            all.Append(m.WaitFor(until, 4_000_000_000));
        }
        string text = all.ToString();
        log.WriteLine(text);
        return text;
    }

    /// <summary>"hvm gibl NAME" (with what INPUT reads typed ahead): its output and its cycles from the Enter to the prompt.</summary>
    internal static (string Text, long Cycles) RunFile(BiosMachine m, string name, string input = "")
    {
        m.Mark();
        m.Type("hvm gibl " + name + "\r" + input);
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = m.WaitFor("/ $ ", 200_000_000_000);
        return (BoardConsole.BeforePrompt(text), m.LastMatchCycle - start);
    }

    [Fact]
    public void LinesAreStoredListedAndRun()
    {
        var m = Machine();
        string text = Session(m,
            ("hvm gibl\r", "\n>"),
            ("20 PRINT \"TWO\"\r", ">"),
            ("10PRINT \"ONE\";\r", ">"),
            ("30 PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\r", ">"),
            ("LIST\r", "\n>"),
            ("RUN\r", "\n>"),
            ("20\r", ">"),
            ("LIST\r", "\n>"),
            ("\x04", "$ "));
        Assert.Equal(
            "hvm gibl\n" +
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
        var m = Machine();
        string text = Session(m,
            ("hvm gibl\r", "\n>"),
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
            "hvm gibl\n" +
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
        m.Run(20_000_000);
        m.Mark();
        m.Type("\x03");
        string stopped = m.WaitFor(">", 200_000_000);
        log.WriteLine(stopped);
        Assert.Equal("\nBRK AT 20\n>", stopped);
    }

    [Fact]
    public void SaveLoadChainAndDir()
    {
        var m = Machine();
        string text = Session(m,
            ("hvm gibl\r", "\n>"),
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
            "hvm gibl\n" +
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
            "gibl\n" +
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
        var m = Machine();
        string text = Session(m,
            ("hvm gibl\r", "\n>"),
            ("PRINT 256 AND 0, \" \", 3 AND 5, \" \", 256 OR 1, \" \", 6 EOR 3\r", "\n>"),
            ("300 PRINT 1\r", ">"),
            ("NEW\r", "\n>"),
            ("OLD\r", "\n>"),
            ("LIST\r", "\n>"),
            ("PRINT 7:PRINT 8\r", "\n>"));
        Assert.Equal(
            "hvm gibl\n" +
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

    /// <summary>The port's line editor: lower case folded, Backspace and Delete, escape sequences left out (GiblSessions.CaseSteps).</summary>
    [Fact]
    public void LowerCaseAndKeysAreTaken()
    {
        var m = Machine();
        string text = Session(m, GiblSessions.CaseSteps("hvm gibl"));
        Assert.Equal(GiblSessions.CaseText("hvm gibl"), text);
        Assert.StartsWith("10 A=TOP : $A=\"Hopper\"\n", Encoding.ASCII.GetString(m.Disk.Read("Case.bas")));
    }

    /// <summary>
    /// The same lines on the native port and here give the same output (but for TOP and PAGE): the
    /// arithmetic and its overflow, the compares, NOT, hex, RND's sequence, the print width @.
    /// </summary>
    [Fact]
    public void TheSameAsTheNativePort()
    {
        string[] lines =
        {
            "PRINT NOT 0, \" \", NOT 5, \" \", NOT 256",
            "PRINT 200*200, \" \", 300*300, \" \", -7/2, \" \", 7%-3, \" \", -7%3",
            "PRINT 30000<-30000, \" \", 1<2, \" \", 2<1, \" \", 3=3, \" \", 3<>3, \" \", 3>=4, \" \", 3<=3",
            "PRINT &ff, \" \", &1G, \" \", ~-1",
            "PRINT 32767+1",
            "@=3:PRINT 5",
            "PRINT -32768, \" \", 0-32767-1",
            "PRINT RND, \" \", RND",
            "A=5:PRINT A",
            "PRINT AB",
            "PRINT 1,",
            "10 @=6:PRINT 5,-5:$TOP=\"AB\":PRINT $TOP:PRINT ?TOP, ?(TOP+2):X=TOP+10:$X=$TOP:PRINT $X",
            "RUN",
        };
        string Drive(BiosMachine m, string command)
        {
            var all = new StringBuilder();
            m.Mark();
            m.Type(command + "\r");
            all.Append(m.WaitFor("\n>", 500_000_000));
            foreach (var line in lines)
            {
                m.Type(line + "\r");
                all.Append(m.WaitFor(">", 4_000_000_000));
                if (line == "RUN") continue;
                m.Type("CLEAR\r");                  // the stacks emptied after an error, as RUN would
                m.WaitFor(">", 500_000_000);
            }
            return all.ToString();
        }
        string native = Drive(GiblTests.AsmMachine(), "gibl");
        string here = Drive(Machine(), "hvm gibl");
        log.WriteLine(here);
        Assert.Equal(native, "gibl" + here["hvm gibl".Length..]);
    }

    [Fact]
    public void TheTimerCountsHundredths()
    {
        // !160 = 0 starts it; !160 reads the BIOS's milliseconds / 10 since then
        var m = Machine();
        Session(m,
            ("hvm gibl\r", "\n>"),
            ("10 !160=0\r", ">"),
            ("20 FOR I=1 TO 300:NEXT I\r", ">"),
            ("30 PRINT !160\r", ">"));
        m.Mark();
        m.Type("RUN\r");
        m.WaitFor("RUN\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = m.WaitFor("\n>", 4_000_000_000);
        long hundredths = (m.LastMatchCycle - start) * 100 / (long)Hz;
        int t = int.Parse(text.Split('\n')[0].Trim());
        log.WriteLine($"!160 {t}, {hundredths} hundredths run");
        Assert.InRange(t, 10, (int)hundredths + 1);
    }

    [Fact]
    public void Sieve()
    {
        var m = Machine();
        var (text, cycles) = RunFile(m, "sieve");
        log.WriteLine(text);
        log.WriteLine($"sieve.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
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
        var m = Machine();
        var (text, cycles) = RunFile(m, "nrl.bas");
        log.WriteLine(text);
        log.WriteLine($"nrl.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        Assert.Matches("^\n\nS\n\\.\\.\\.\\.\\.\\.\\.\\.\\.\\.10000\nE\nTime: [0-9]+\\.[0-9] seconds\n\n$", text);
    }

    [Fact]
    public void Prime()
    {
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

/// <summary>A fact that is skipped unless HOPPER6502_GIBL_LONG is set: the GIBL in Hopper's long runs.</summary>
public sealed class GiblLongFactAttribute : FactAttribute
{
    public GiblLongFactAttribute()
    {
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("HOPPER6502_GIBL_LONG")))
            Skip = "Set HOPPER6502_GIBL_LONG to run Mandelbrot.bas and byte.bas on GIBL in Hopper (an hour of emulation)";
    }
}

/// <summary>
/// Gordon's Mandelbrot.bas and byte.bas on GIBL in Hopper, byte for byte as the native port prints
/// them (opt-in: HOPPER6502_GIBL_LONG). Mandelbrot's cycles are the "GIBL in Hopper (hvm)" row
/// of Benchmarks/README.md.
/// </summary>
public class HopperGiblLongTests
{
    public const long Recorded = 23_027_985_849;
    private readonly ITestOutputHelper log;

    public HopperGiblLongTests(ITestOutputHelper log) { this.log = log; }

    [GiblLongFact]
    public void Mandelbrot()
    {
        var m = HopperGiblTests.Machine();
        var (text, cycles) = HopperGiblTests.RunFile(m, "Mandelbrot.bas");
        log.WriteLine(text);
        log.WriteLine($"Mandelbrot.bas: {cycles:N0} cycles, {cycles / HopperGiblTests.Hz:F3} s at 14.7456 MHz");
        string head = "\n\n\fMandelbrot - Gordon's TinyBasic - Integers\nStart\n";
        Assert.StartsWith(head + RegularBenchmarkTests.MandelbrotPicture() + "Finished\nTime: ", text);
        // !160 is centiseconds in 16 bits: past 655.36 s it wraps, as on his GIBL, and Q%10 can be
        // negative (VDU 41, ')', for -7)
        Assert.Matches("Time: -?[0-9]+\\.. seconds\n\n$", text);
        Assert.True(cycles <= Recorded * 11 / 10, $"Mandelbrot.bas: {cycles} cycles, recorded {Recorded}");
    }

    [GiblLongFact]
    public void ByteSieve()
    {
        var m = HopperGiblTests.Machine();
        var (text, cycles) = HopperGiblTests.RunFile(m, "byte.bas");
        log.WriteLine(text);
        log.WriteLine($"byte.bas: {cycles:N0} cycles, {cycles / HopperGiblTests.Hz:F3} s at 14.7456 MHz");
        Assert.StartsWith("\n\n\f1983 BYTE Magazine Sieve Benchmark (in GIBL)\n10 iterations\n..........1899Primes\nTime: ", text);
    }
}

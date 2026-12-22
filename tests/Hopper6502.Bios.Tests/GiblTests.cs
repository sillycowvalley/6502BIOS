using System.Text;
using System.Text.RegularExpressions;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Gordon Henderson's GIBL release 4 on the emulated v2 board, driven through its console: lines typed
/// end with a carriage return, the board's lines end with a line feed, and the shell's prompt is
/// "/ $ ". His programs (Applets/GIBL/Samples) run unchanged. Every GIBL here runs these sessions
/// and must print the same: gibl (gibl.asm, GiblTests) and giblv (giblv.vma under vm, GiblVasmTests).
/// </summary>
public abstract class GiblSessions
{
    internal const double Hz = HopperSbcV2.FastClockHz;
    protected readonly ITestOutputHelper log;

    protected GiblSessions(ITestOutputHelper log) { this.log = log; }

    /// <summary>The command that starts this GIBL.</summary>
    protected abstract string Command { get; }

    /// <summary>The board with this GIBL in /bin and the samples in the root folder.</summary>
    protected abstract BiosMachine NewMachine();

    /// <summary>Whether ? and ! reach the board's memory (giblp's reach its own array).</summary>
    protected virtual bool ReachesBoardMemory => true;



    /// <summary>A board, not booted, with the commands and the samples (Applets/GIBL/Samples) in the root folder.</summary>
    internal static BiosMachine SampleCard()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        foreach (string path in Directory.GetFiles(TestPaths.Repo("Applets/GIBL/Samples"), "*.bas").OrderBy(p => p, StringComparer.Ordinal))
            m.Disk.Write(Path.GetFileName(path), File.ReadAllBytes(path), false);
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
    /// Runs "COMMAND NAME" (with what INPUT will read typed ahead) and returns its output, without
    /// the command line, and its cycles from the Enter to the shell's prompt, loading included.
    /// </summary>
    internal static (string Text, long Cycles) RunFile(BiosMachine m, string command, string name, string input = "")
    {
        m.Mark();
        m.Type(command + " " + name + "\r" + input);
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = m.WaitFor("/ $ ", 40_000_000_000);
        long cycles = m.LastMatchCycle - start;
        return (BoardConsole.BeforePrompt(text), cycles);
    }

    [Fact]
    public void LinesAreStoredListedAndRun()
    {
        // His LIST shows the number in five columns, a space and the line as typed after the
        // number (so "20 PRINT" lists with two spaces). After a command the > prompt comes after a
        // blank line (ilStart: newLine). Ctrl-D on an empty line goes back to the shell.
        var m = NewMachine();
        string text = Session(m,
            (Command + "\r", "\n>"),
            ("20 PRINT \"TWO\"\r", ">"),
            ("10PRINT \"ONE\";\r", ">"),
            ("30 PRINT 6*7, \" \", -5/2, \" \", 7%3, \" \", ~255, \" \", &FF\r", ">"),
            ("LIST\r", "\n>"),
            ("RUN\r", "\n>"),
            ("20\r", ">"),
            ("LIST\r", "\n>"),
            ("\x04", "$ "));
        Assert.Equal(
            Command + "\n" +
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
        var m = NewMachine();
        string text = Session(m,
            (Command + "\r", "\n>"),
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
            Command + "\n" +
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
        var m = NewMachine();
        string text = Session(m,
            (Command + "\r", "\n>"),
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
            Command + "\n" +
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
            "bin/\nMandelbrot.bas\nbyte.bas\nnrl.bas\nprime.bas\nsieve.bas\nprog.bas\n" +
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
        var m = NewMachine();
        string text = Session(m,
            (Command + "\r", "\n>"),
            ("PRINT 256 AND 0, \" \", 3 AND 5, \" \", 256 OR 1, \" \", 6 EOR 3\r", "\n>"),
            ("300 PRINT 1\r", ">"),
            ("NEW\r", "\n>"),
            ("OLD\r", "\n>"),
            ("LIST\r", "\n>"),
            ("PRINT 7:PRINT 8\r", "\n>"));
        Assert.Equal(
            Command + "\n" +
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
    public void LowerCaseAndKeysAreTaken()
    {
        var m = NewMachine();
        string text = Session(m, CaseSteps(Command));
        Assert.Equal(CaseText(Command), text);
        Assert.StartsWith("10 A=TOP : $A=\"Hopper\"\n", Encoding.ASCII.GetString(m.Disk.Read("Case.bas")));
    }

    /// <summary>
    /// The port's line editor, the same in every GIBL: a line typed at the prompt (or typed in by LD)
    /// is taken in upper case, but for text in quotes and the file name after LD, SV or CH, which keep
    /// their case; Backspace and Delete take back a character; an escape sequence (an arrow key, the
    /// Delete key) is left out.
    /// </summary>
    internal static (string Send, string Until)[] CaseSteps(string command) => new[]
    {
        (command + "\r", "\n>"),
        ("10 a=top : $a=\"Hopper\"\r", ">"),
        ("20 print $a, \" \", a-top, \" \", \"mixed Case\"\r", ">"),
        ("run\r", "\n>"),
        ("sv Case\r", "\n>"),
        ("new\r", "\n>"),
        ("ld Case\r", "\n>"),
        ("list\r", "\n>"),
        ("print 1+2\b3\r", "\n>"),
        ("print 1+2\u007F4\r", "\n>"),
        ("print\u001B[D\u001B[3~\u001BOA 6\r", "\n>"),
    };

    internal static string CaseText(string command) =>
        command + "\n" +
        "GIBL: [v04]\n" +
        "\n" +
        ">10 a=top : $a=\"Hopper\"\n" +
        ">20 print $a, \" \", a-top, \" \", \"mixed Case\"\n" +
        ">run\n" +
        "Hopper 0 mixed Case\n" +
        "\n" +
        ">sv Case\n" +
        "\n" +
        ">new\n" +
        "\n" +
        ">ld Case\n" +
        "\n" +
        ">list\n" +
        "   10  A=TOP : $A=\"Hopper\"\n" +
        "   20  PRINT $A, \" \", A-TOP, \" \", \"mixed Case\"\n" +
        "\n" +
        ">print 1+2\b \b3\n" +
        "    4\n" +
        "\n" +
        ">print 1+2\b \b4\n" +
        "    5\n" +
        "\n" +
        ">print 6\n" +
        "    6\n" +
        "\n" +
        ">";

    [Fact]
    public void TheTimerCountsHundredths()
    {
        // !160 = 0 starts it; !160 reads the BIOS's milliseconds / 10 since then
        var m = NewMachine();
        string text = Session(m,
            (Command + "\r", "\n>"),
            ("10 !160=0:A=?36:B=?37\r", ">"),
            ("20 FOR I=1 TO 3000:NEXT I\r", ">"),
            ("30 T=!160:C=?36:D=?37\r", ">"),
            ("40 PRINT T, \" \", (D*256+C-B*256-A)/10\r", ">"),
            ("RUN\r", "\n>"));
        string[] numbers = text.Split('\n')[^3].Split(' ');
        int t = int.Parse(numbers[0]), ms10 = int.Parse(numbers[1]);
        Assert.InRange(t, 20, 2000);
        if (ReachesBoardMemory) Assert.InRange(t - ms10, -1, 1);       // the BIOS's TICK, read with ?
    }

    [Fact]
    public void Sieve()
    {
        // sieve.bas: the primes below 78 * 29 as a screen of dots and stars
        var m = NewMachine();
        var (text, cycles) = RunFile(m, Command, "sieve");                   // ".bas" is added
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
        // nrl.bas: ten dots, 10000 and its time (!160 / 10 "seconds", as the file prints it)
        var m = NewMachine();
        var (text, cycles) = RunFile(m, Command, "nrl.bas");
        log.WriteLine(text);
        log.WriteLine($"nrl.bas: {cycles:N0} cycles, {cycles / Hz:F3} s at 14.7456 MHz");
        Assert.Matches("^\n\nS\n\\.\\.\\.\\.\\.\\.\\.\\.\\.\\.10000\nE\nTime: [0-9]+\\.[0-9] seconds\n\n$", text);
    }

    [Fact]
    public void Prime()
    {
        // prime.bas: INPUT the upper limit (typed ahead), then the primes in fields of 5, ten a line
        var m = NewMachine();
        var (text, cycles) = RunFile(m, Command, "prime.bas", "100\r");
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

/// <summary>gibl: gibl.asm, his ca65 source in Hopper Assembly, as a BIOS applet in /bin.</summary>
public class GiblTests : GiblSessions
{
    public GiblTests(ITestOutputHelper log) : base(log) { }

    protected override string Command => "gibl";

    protected override BiosMachine NewMachine() => AsmMachine();

    /// <summary>The board with /bin/gibl and the samples.</summary>
    internal static BiosMachine AsmMachine()
    {
        var m = SampleCard();
        m.Disk.Write("bin/gibl", Builds.Applet("GIBL/gibl.asm").Image, true);
        m.Boot();
        return m;
    }
}

/// <summary>
/// giblv: giblv.vma, the IL in VM assembly, built on the board by vasm (once per test run) and run by
/// vm from /bin. CALL is STMT ERROR here: vm cannot run machine code.
/// </summary>
public class GiblVasmTests : GiblSessions
{
    public GiblVasmTests(ITestOutputHelper log) : base(log) { }

    protected override string Command => "giblv";

    protected override BiosMachine NewMachine() => VasmMachine();

    private static readonly Lazy<byte[]> program = new(() =>
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/vasm", Builds.Applet("VM/vasm.asm").Image, true);
        m.Disk.Write("giblv.vma", File.ReadAllBytes(TestPaths.Repo("Applets/GIBL/giblv.vma")), false);
        m.Boot();
        string text = m.Command("vasm giblv", 8_000_000_000);
        if (!text.Contains("giblv Created")) throw new InvalidOperationException("vasm giblv:\n" + text);
        return m.Disk.Read("giblv");
    });

    /// <summary>The board with /bin/vm, /bin/giblv (a VM program) and the samples.</summary>
    internal static BiosMachine VasmMachine()
    {
        var m = SampleCard();
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/giblv", program.Value, (byte)0x20);
        m.Boot();
        return m;
    }

    [Fact]
    public void CallIsAnError()
    {
        var m = NewMachine();
        m.Mark();
        m.Type("giblv\rCALL 0\r\x04");
        string text = m.WaitFor("$ ", 200_000_000);
        log.WriteLine(text);
        Assert.Equal("giblv\nGIBL: [v04]\n\n>CALL 0\n\nSTMT ERROR\n>/ $ ", text);
    }
}

/// <summary>
/// giblc: giblc.c, the IL in C, built on the board by cc, cc2 and asm (once per test run) and run from
/// /bin.
/// </summary>
public class GiblCTests : GiblSessions
{
    public GiblCTests(ITestOutputHelper log) : base(log) { }

    protected override string Command => "giblc";


    protected override BiosMachine NewMachine() => CMachine();

    /// <summary>What cc, cc2 and asm printed, and the program they made.</summary>
    internal static readonly Lazy<(string Text, byte[] Program)> Build = new(() =>
    {
        var m = CcTests.Card(TestPaths.Repo("Applets/GIBL/giblc.c"));
        m.Mark();
        m.Type("cc giblc\r");
        m.WaitFor("\n", 50_000_000);
        string text = m.WaitFor("/c $ ", 20_000_000_000);
        while (!text.Contains("giblc: ") && !text.Contains("rror") && !text.Contains("out of memory"))
            text += m.WaitFor("$ ", 20_000_000_000);        // cc2, then asm, chained
        text = text.Replace("\r", "");
        if (!text.Contains("giblc: ")) throw new InvalidOperationException("cc giblc:\n" + text);
        return (text, m.Disk.Read("c/giblc"));
    });

    /// <summary>The board with /bin/giblc and the samples.</summary>
    internal static BiosMachine CMachine()
    {
        var m = SampleCard();
        m.Disk.Write("bin/giblc", Build.Value.Program, true);
        m.Boot();
        return m;
    }

    [Fact]
    public void CcAndAsmBuildIt()
    {
        log.WriteLine(Build.Value.Text);
        Assert.Contains("Wrote giblc.asm", Build.Value.Text);
    }

    [Fact]
    public void CallRunsMachineCode()
    {
        // an RTS (0x60) poked at TOP, then CALLed: back to the prompt, and the next line runs
        var m = NewMachine();
        m.Mark();
        m.Type("giblc\r?(TOP)=96\rCALL TOP\rPRINT 7\r\x04");      // 0x60: RTS at TOP
        string text = m.WaitFor("$ ", 200_000_000);
        log.WriteLine(text);
        Assert.Equal("giblc\nGIBL: [v04]\n\n>?(TOP)=96\n\n>CALL TOP\n\n>PRINT 7\n7\n\n>/ $ ", text);
    }
}

/// <summary>
/// giblp: giblp.pas (with giblp1.inc to giblp5.inc), the IL in Pascal, built on the board by pas and
/// asm (once per test run) and run from /bin. CALL is STMT ERROR here: Pascal cannot run machine code.
/// </summary>
public class GiblPascalTests : GiblSessions
{
    public GiblPascalTests(ITestOutputHelper log) : base(log) { }

    protected override string Command => "giblp";

    protected override bool ReachesBoardMemory => false;

    protected override BiosMachine NewMachine() => PascalMachine();

    /// <summary>What pas and asm printed, and the program they made.</summary>
    internal static readonly Lazy<(string Text, byte[] Program)> Build = new(() =>
    {
        var (text, m) = Compile(source => source);
        return (text, m.Disk.Read("usr/src/pas/giblp"));
    });

    /// <summary>Compiles giblp, each source file first changed by <paramref name="edit"/>.</summary>
    private static (string Text, BiosMachine Machine) Compile(Func<string, string> edit)
    {
        var files = Directory.GetFiles(TestPaths.Repo("Applets/GIBL"), "giblp*")
            .Select(p => ("usr/src/pas/" + Path.GetFileName(p), edit(File.ReadAllText(p)))).ToArray();
        var m = PasTests.Board(files);
        m.Command("cd /usr/src/pas");
        m.Mark();
        m.Type("pas giblp\r");
        m.WaitFor("\n", 50_000_000);
        string text = m.WaitFor("$ ", 20_000_000_000);
        while (!text.Contains("giblp: ") && !text.Contains("rror") && !text.Contains("out of memory"))
            text += m.WaitFor("$ ", 20_000_000_000);        // asm, chained
        text = text.Replace("\r", "");
        if (!text.Contains("giblp: ")) throw new InvalidOperationException("pas giblp:\n" + text);
        return (text, m);
    }

    /// <summary>
    /// The routines that only run between programs, as overlays: the largest program asm builds with
    /// overlays. It is smaller by them, and a session that loads each kind is the same.
    /// </summary>
    [Fact]
    public void WithOverlays()
    {
        const string routines = "doLd|doSv|doDir|getName|loadText|listProg|editor|insertNew|deleteLine|" +
            "newProg|oldProg|getPage|getTop|progStart|seedRnd|doCh|feedLine";
        var (text, m) = Compile(source => Regex.Replace(source,
            $@"^(procedure|function)(\s+(?:{routines})\b)(?![^;\r\n]*;\s*forward)", "overlay $1$2",
            RegexOptions.IgnoreCase | RegexOptions.Multiline));
        log.WriteLine(text);
        int size = m.Disk.Read("usr/src/pas/giblp").Length;
        Assert.Equal(17, Enumerable.Range(1, 17).Count(i => m.Disk.Read($"usr/src/pas/giblp.{i:000}").Length > 0));
        Assert.True(size < Build.Value.Program.Length - 3000, $"{size} bytes, {Build.Value.Program.Length} without overlays");

        string overlaid = Session(m, "/usr/src/pas/giblp");
        log.WriteLine(overlaid);
        Assert.Matches("HI +42", overlaid);
        Assert.Equal(Session(PascalMachine(), "giblp"), overlaid);
    }

    private static string Session(BiosMachine m, string command)
    {
        m.Command("cd /usr/src/pas");
        m.Type(command + "\r");
        m.WaitFor(">", 200_000_000);
        m.Mark();
        m.Type("10 LET A=42\r20 PRINT \"HI \",A\r15 REM\r15\rLIST\rRUN\rNEW\rLIST\r\x04");
        return m.WaitFor("$ ", 2_000_000_000);
    }

    /// <summary>The board with /bin/giblp and the samples.</summary>
    internal static BiosMachine PascalMachine()
    {
        var m = SampleCard();
        m.Disk.Write("bin/giblp", Build.Value.Program, true);
        m.Boot();
        return m;
    }

    [Fact]
    public void PasAndAsmBuildIt()
    {
        log.WriteLine(Build.Value.Text);
        Assert.Contains("Wrote giblp.asm", Build.Value.Text);
    }

    [Fact]
    public void CallIsAnError()
    {
        var m = NewMachine();
        m.Mark();
        m.Type("giblp\rCALL 0\r\x04");
        string text = m.WaitFor("$ ", 200_000_000);
        log.WriteLine(text);
        Assert.Equal("giblp\nGIBL: [v04]\n\n>CALL 0\n\nSTMT ERROR\n>/ $ ", text);
    }
}

/// <summary>
/// Gordon's Mandelbrot.bas, the reference for the GIBLs in Benchmarks/README.md, each in its own
/// class so that they run beside the others. Each fails if it gets more than 10% slower.
/// </summary>
public static class GiblMandelbrot
{
    /// <summary>Runs it; a run of more than 327 seconds overruns the 16-bit timer, so its "Time:" is not checked.</summary>
    public static void Check(ITestOutputHelper log, BiosMachine m, string command, long recorded)
    {
        var (text, cycles) = GiblSessions.RunFile(m, command, "Mandelbrot.bas");
        log.WriteLine(text);
        log.WriteLine($"{command} Mandelbrot.bas: {cycles:N0} cycles, {cycles / GiblSessions.Hz:F3} s at 14.7456 MHz");
        string head = "\n\n\fMandelbrot - Gordon's TinyBasic - Integers\nStart\n";
        Assert.StartsWith(head + RegularBenchmarkTests.MandelbrotPicture() + "Finished\nTime: ", text);
        if (cycles < 327 * GiblSessions.Hz) Assert.Matches("Time: [0-9]+\\.[0-9] seconds\n\n$", text);
        Assert.True(cycles <= recorded * 11 / 10, $"{command} Mandelbrot.bas: {cycles} cycles, recorded {recorded}");
    }
}

/// <summary>Mandelbrot.bas on gibl (gibl.asm): the reference row.</summary>
public class GiblMandelbrotTests
{
    public const long Recorded = 1_275_753_636;
    private readonly ITestOutputHelper log;

    public GiblMandelbrotTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void Mandelbrot() => GiblMandelbrot.Check(log, GiblTests.AsmMachine(), "gibl", Recorded);
}

/// <summary>Mandelbrot.bas on giblv (VM): 17.3 billion cycles (seven minutes of emulation), so it runs only with HOPPER6502_GIBL_LONG.</summary>
public class GiblVasmMandelbrotTests
{
    public const long Recorded = 17_253_039_958;
    private readonly ITestOutputHelper log;

    public GiblVasmMandelbrotTests(ITestOutputHelper log) { this.log = log; }

    [GiblLongFact]
    public void Mandelbrot() => GiblMandelbrot.Check(log, GiblVasmTests.VasmMachine(), "giblv", Recorded);
}

/// <summary>Mandelbrot.bas on giblc (C): 6.7 billion cycles (three minutes of emulation), so it runs only with HOPPER6502_GIBL_LONG.</summary>
public class GiblCMandelbrotTests
{
    public const long Recorded = 6_685_589_354;
    private readonly ITestOutputHelper log;

    public GiblCMandelbrotTests(ITestOutputHelper log) { this.log = log; }

    [GiblLongFact]
    public void Mandelbrot() => GiblMandelbrot.Check(log, GiblCTests.CMachine(), "giblc", Recorded);
}

/// <summary>Mandelbrot.bas on giblp (Pascal): 9.9 billion cycles (five minutes of emulation), so it runs only with HOPPER6502_GIBL_LONG.</summary>
public class GiblPascalMandelbrotTests
{
    public const long Recorded = 9_943_156_171;
    private readonly ITestOutputHelper log;

    public GiblPascalMandelbrotTests(ITestOutputHelper log) { this.log = log; }

    [GiblLongFact]
    public void Mandelbrot() => GiblMandelbrot.Check(log, GiblPascalTests.PascalMachine(), "giblp", Recorded);
}

/// <summary>
/// byte.bas, the BYTE sieve in GIBL: 6.1 billion cycles on gibl (about two and a half minutes of
/// emulation in a Release build), in its own class so that it runs beside the others. The Hopper
/// repository's copy uses Tigger BASIC's @(F,I) arrays, which GIBL release 4 does not have;
/// Applets/GIBL/Samples/byte.bas reads ?(F+I) instead. Its 16-bit timer runs over: "Time:" is
/// not checked.
/// </summary>
public class GiblByteTests
{
    private readonly ITestOutputHelper log;

    public GiblByteTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void ByteSieve()
    {
        var m = GiblTests.AsmMachine();
        var (text, cycles) = GiblSessions.RunFile(m, "gibl", "byte.bas");
        log.WriteLine(text);
        log.WriteLine($"byte.bas: {cycles:N0} cycles, {cycles / GiblSessions.Hz:F3} s at 14.7456 MHz");
        Assert.StartsWith("\n\n\f1983 BYTE Magazine Sieve Benchmark (in GIBL)\n10 iterations\n..........1899Primes\nTime: ", text);
    }
}

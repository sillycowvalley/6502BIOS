using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// int, Integer BASIC (Applets/Int), on the emulated v2 board, driven through its console.
/// The sessions follow Ken's int_ sessions in TTLSim (Ida/Samples/int_*.r16proj), with this
/// board's console: lines end with a line feed, and the shell's prompt is "/ $ ".
/// What this int does as Ken's does is in the sessions both repositories share (IntSharedTests);
/// here is what is this board's own: the shell, files, Ctrl+C, memory, limits, pins, LIST's blanks.
/// </summary>
public abstract class IntTests
{
    private readonly ITestOutputHelper log;
    private readonly string program;

    protected IntTests(ITestOutputHelper log, string program)
    {
        this.log = log;
        this.program = program;
    }

    protected BiosMachine Machine(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/int", Builds.Applet(program).Image, true);
        setup?.Invoke(m.Disk);
        m.Boot();
        return m;
    }

    /// <summary>
    /// Types each step's text, then runs until its trigger has appeared. Returns everything
    /// the board sent from the first step on.
    /// </summary>
    protected string Session(BiosMachine m, params (string Send, string Until)[] steps)
    {
        m.Mark();
        var all = new StringBuilder();
        foreach (var (send, until) in steps)
        {
            m.Type(send);
            all.Append(m.WaitFor(until, 400_000_000));
        }
        string text = all.ToString();
        log.WriteLine(text);
        return text;
    }

    [Fact]
    public void LinesAreKeptInOrderAndRunOffTheEndIsNoEnd()
    {
        // int_i0a: three lines typed out of order list in order, right-aligned in five
        // columns; RUN over REM and END prints nothing; replacing line 30 removes the END, so
        // RUN walks off the last line: *** NO END ERR. SYSTEM and Ctrl+D both leave.
        var m = Machine();
        string text = Session(m,
            ("int\r", "int\n>"),
            ("30 END\r", "30 END\n>"),
            ("10 REM ONE\r", "10 REM ONE\n>"),
            ("20 REM TWO\r", "20 REM TWO\n>"),
            ("LIST\r", "   30 END \n>"),
            ("RUN\r", "RUN\n>"),
            ("30 REM THREE\r", "30 REM THREE\n>"),
            ("RUN\r", "ERR\n\a>"),
            ("SYSTEM\r", "$ "),
            ("int\r", "int\n>"),
            ("\x04", "$ "));
        Assert.Equal(
            "int\n" +
            ">30 END\n" +
            ">10 REM ONE\n" +
            ">20 REM TWO\n" +
            ">LIST\n" +
            "   10 REM ONE\n" +
            "   20 REM TWO\n" +
            "   30 END \n" +
            ">RUN\n" +
            ">30 REM THREE\n" +
            ">RUN\n" +
            "*** NO END ERR\n" +
            "\a>SYSTEM\n" +
            "/ $ int\n" +
            ">/ $ ", text);
    }

    [Fact]
    public void SaveLoadAndTheCommandLine()
    {
        // int_i0b: SAVE PROG writes the text file prog.int, NEW empties the program, LOAD
        // brings it back, cat shows the text, and "int prog.int" loads and runs it (no END:
        // the error is the evidence it ran). LOAD of a missing file is *** NO FILE ERR.
        var m = Machine();
        string text = Session(m,
            ("int\r", "int\n>"),
            ("10 REM ONE\r", "10 REM ONE\n>"),
            ("20 REM TWO\r", "20 REM TWO\n>"),
            ("SAVE PROG\r", "SAVE PROG\n>"),
            ("NEW\r", "NEW\n>"),
            ("LIST\r", "LIST\n>"),
            ("LOAD PROG\r", "LOAD PROG\n>"),
            ("LIST\r", "   20 REM TWO\n>"),
            ("LOAD NOSUCH\r", "ERR\n\a>"),
            ("\x04", "$ "),
            ("cat prog.int\r", "$ "),
            ("int prog.int\r", "$ "));
        Assert.Equal(
            "int\n" +
            ">10 REM ONE\n" +
            ">20 REM TWO\n" +
            ">SAVE PROG\n" +
            ">NEW\n" +
            ">LIST\n" +
            ">LOAD PROG\n" +
            ">LIST\n" +
            "   10 REM ONE\n" +
            "   20 REM TWO\n" +
            ">LOAD NOSUCH\n" +
            "*** NO FILE ERR\n" +
            "\a>/ $ cat prog.int\n" +
            "   10 REM ONE\n" +
            "   20 REM TWO\n" +
            "/ $ int prog.int\n" +
            "*** NO END ERR\n" +
            "\a/ $ ", text);
        Assert.Equal("   10 REM ONE\n   20 REM TWO\n", Encoding.ASCII.GetString(m.Disk.Read("prog.int")));
    }

    [Fact]
    public void LinesAreCheckedWhenTheyAreTyped()
    {
        // Integer BASIC refuses a wrong line when it is typed, so it never reaches the program.
        // Keywords are found in either case and listed in upper case; REM and END are prefixes
        // ("REMARK" is REM ARK); a line number alone deletes the line; a line number above
        // 32767 is *** >32767 ERR.
        var m = Machine();
        string text = Session(m,
            ("int\r", "int\n>"),
            ("10 FOO\r", "ERR\n\a>"),
            ("20 rem lower case\r", "CASE\n>"),
            ("30 REMARK\r", "REMARK\n>"),
            ("40 END: REM AFTER: COLONS\r", "COLONS\n>"),
            ("50 PRINT \"OPEN\r", "ERR\n\a>"),
            ("32768 END\r", "ERR\n\a>"),
            ("LIST\r", "COLONS\n>"),
            ("30\r", "30\n>"),
            ("LIST\r", "COLONS\n>"),
            ("list\r", "COLONS\n>"),
            ("SYSTEM\r", "$ "));
        Assert.Equal(
            "int\n" +
            ">10 FOO\n" +
            "*** SYNTAX ERR\n" +
            "\a>20 REM LOWER CASE\n" +
            ">30 REMARK\n" +
            ">40 END: REM AFTER: COLONS\n" +
            ">50 PRINT \"OPEN\n" +
            "*** SYNTAX ERR\n" +
            "\a>32768 END\n" +
            "*** >32767 ERR\n" +
            "\a>LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   30 REM ARK\n" +
            "   40 END : REM AFTER: COLONS\n" +
            ">30\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END : REM AFTER: COLONS\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END : REM AFTER: COLONS\n" +
            ">SYSTEM\n" +
            "/ $ ", text);
    }

    [Fact]
    public void CtrlCStopsARunningProgram()
    {
        // A program that runs itself again for ever (10 RUN) stops at Ctrl+C with STOPPED AT
        // and its line. Backspace takes back a typed character, and Ctrl+C abandons a line.
        var m = Machine();
        string text = Session(m,
            ("int\r", "int\n>"),
            ("10 RUX\bN\r", "N\n>"),
            ("LIST\r", "   10 RUN \n>"),
            ("JUNK\x03", "JUNK\n>"),
            ("RUN\r", "RUN\n"));
        m.Run(2_000_000);
        text += Session(m,
            ("\x03", "STOPPED AT 10\n>"),
            ("SYSTEM\r", "$ "));
        Assert.Equal(
            "int\n" +
            ">10 RUX\b \bN\n" +
            ">LIST\n" +
            "   10 RUN \n" +
            ">JUNK\n" +
            ">RUN\n" +
            "\n" +
            "STOPPED AT 10\n" +
            ">SYSTEM\n" +
            "/ $ ", text);
    }

    [Fact]
    public void FileNamesAreLowerCase()
    {
        // What is typed shows in upper case, as on the Apple II, so a name typed in BASIC is
        // kept in lower case, the board's names: SAVE PROG writes prog.int, LOAD SIEVE reads
        // sieve.int. A name may be in quotes. A name with a '.' gets no ".int".
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("10 REM FIRST\r", "FIRST\n>"),
            ("SAVE PROG\r", "PROG\n>"),
            ("NEW\r", "NEW\n>"),
            ("20 REM SECOND\r", "SECOND\n>"),
            ("SAVE \"Two.Bas\"\r", "BAS\"\n>"),
            ("LOAD \"PROG\"\r", "PROG\"\n>"));
        string text = Session(m,
            ("LIST\r", "LIST\n"),
            ("SYSTEM\r", "$ "));
        Assert.Equal("LIST\n   10 REM FIRST\n>SYSTEM\n/ $ ", text);
        Assert.Equal("   10 REM FIRST\n", Encoding.ASCII.GetString(m.Disk.Read("prog.int")));
        Assert.Equal("   20 REM SECOND\n", Encoding.ASCII.GetString(m.Disk.Read("two.bas")));
    }

    [Fact]
    public void LoadSaysWhereItStopped()
    {
        // A line of the file that is not BASIC, or has no number: LOAD says which was the last number it read. A file that is
        // not there has none.
        var m = Machine(d =>
        {
            d.Write("bad.int", Encoding.ASCII.GetBytes("10 PRINT 1\n20 PRINT (2\n30 END\n"), false);
            d.Write("text.int", Encoding.ASCII.GetBytes("10 PRINT 1\nHELLO THERE\n"), false);
            d.Write("long.int", Encoding.ASCII.GetBytes("10 PRINT 1\n20 REM " + new string('X', 200) + "\n"), false);
        });
        Assert.Equal("*** SYNTAX ERR\n\aSTOPPED AT 20\n", m.Command("int bad"));
        Assert.Equal("*** SYNTAX ERR\n\aSTOPPED AT 10\n", m.Command("int text"));
        Assert.Equal("*** TOO LONG ERR\n\aSTOPPED AT 10\n", m.Command("int long"));
        Assert.Equal("*** NO FILE ERR\n", m.Command("int missing"));
    }

    [Fact]
    public void LoadSaysThatTheDiskCannotBeRead()
    {
        // The BIOS gives no more of the file then, as at its end: the program must not pass for the whole one.
        string lines = string.Concat(Enumerable.Range(1, 200).Select(n => $"{n * 10} PRINT \"LINE {n}\"\n"));
        var m = Machine(d => d.Write("big.int", Encoding.ASCII.GetBytes(lines), false));
        Session(m, ("int\r", "int\n>"));
        m.Type("LOAD BIG\r");
        int read = m.Sbc.Card.SectorsRead;
        while (m.Sbc.Card.SectorsRead < read + 4) m.Run(1000);
        m.Sbc.Card.FailNext = 0x40;
        Assert.Matches(@"\*\*\* DISK ERR\n\aSTOPPED AT \d+\n>$", m.WaitFor("\n>"));
    }

    [Fact]
    public void AnyFileCanBeLoaded()
    {
        // Letters with accents, and bytes that would be tokens: only their low seven bits count, as from the keyboard.
        var m = Machine(d =>
        {
            d.Write("odd.int", new byte[] { (byte)'1', (byte)'0', (byte)' ', 0xC6, (byte)'\n' }, false);
            d.Write("high.int", Encoding.ASCII.GetBytes("10 PRINT 7\n20 END\n").Select(b => (byte)(b < ' ' ? b : b | 0x80)).ToArray(), false);
        });
        Assert.Equal("*** SYNTAX ERR\n\aSTOPPED AT 10\n", m.Command("int odd"));
        Assert.Equal("7\n", m.Command("int high"));
    }

    [Fact]
    public void IsSmallerThanTheOriginal()
    {
        // The Apple II's Integer BASIC is 5,157 bytes and works in 480 of its own; int works in 512
        // (Applets/Int/Docs/Int.md, Beside the original).
        var image = Builds.Applet(program);
        log.WriteLine($"{program}: {image.Size} bytes");
        Assert.True(image.Size < 5157, $"{program} is {image.Size} bytes");
    }

    /// <summary>
    /// Ken's way of writing a session: the console as it should read. What follows a prompt
    /// ('>', "\a>", or TRACE's "#line >") is typed, and so is what follows a '«' (an INPUT
    /// reply: "?«42" is the '?', then 42 typed). Starts int, and before each typing runs until
    /// the console reads exactly as expected up to there; at the end it must read the whole
    /// of it and a last prompt. The first difference fails the test.
    /// </summary>
    private void Transcript(string expected, Action<CfDisk>? setup = null)
    {
        var m = Machine(setup);
        m.Type("int\r");
        m.WaitFor("int\n");
        int start = m.Output.Length;
        var soFar = new StringBuilder();
        string[] lines = expected.Split('\n');
        for (int n = 0; n < lines.Length; n++)
        {
            string line = lines[n];
            int at = line.IndexOf('«');
            if (at < 0)
            {
                if (line.StartsWith('>')) at = 1;
                else if (line.StartsWith("\a>", StringComparison.Ordinal)) at = 2;
                else if (line.StartsWith('#') && line.Contains(" >", StringComparison.Ordinal) && !line.Contains("*** ", StringComparison.Ordinal))
                    at = line.LastIndexOf(" >", StringComparison.Ordinal) + 2;
            }
            if (at < 0)
            {
                soFar.Append(line);
                if (n < lines.Length - 1) soFar.Append('\n');
                continue;
            }
            string prefix = line[..at];
            string typed = line.IndexOf('«') == at ? line[(at + 1)..] : line[at..];
            soFar.Append(prefix);
            ReadsAs(m, start, soFar.ToString());
            m.Type(typed + "\r");
            soFar.Append(typed).Append('\n');
        }
        ReadsAs(m, start, soFar.ToString() + ">");
        log.WriteLine(m.Output[start..]);
    }

    /// <summary>Runs until the console from <paramref name="start"/> reads <paramref name="target"/>; fails at the first difference.</summary>
    private static void ReadsAs(BiosMachine m, int start, string target)
    {
        long end = m.Cycles + 300_000_000;
        while (true)
        {
            string text = m.Output[start..];
            if (text == target) return;
            if (!target.StartsWith(text, StringComparison.Ordinal) || m.Cycles > end)
                Assert.Equal(target, text);
            m.Run(20_000);
        }
    }

    [Fact]
    public void FunctionsAbsSgnRnd()
    {
        // From int_fn: ABS(, SGN( and RND( (the parenthesis is part of the keyword, so ABS
        // alone is a name); RND(0) is >32767.
        Transcript(
            ">20 PRINT ABS(-5);\" \";ABS(7);\" \";ABS(0);\" \";ABS(-32767)\n" +
            ">30 PRINT SGN(-3);\" \";SGN(0);\" \";SGN(9);\" \";2*ABS(SGN(-4)*3)^2\n" +
            ">110 END\n" +
            ">LIST\n" +
            "   20 PRINT ABS(-5);\" \"; ABS(7);\" \"; ABS(0);\" \"; ABS(-32767)\n" +
            "   30 PRINT SGN(-3);\" \"; SGN(0);\" \"; SGN(9);\" \";2* ABS( SGN(-4)*3)^2\n" +
            "  110 END \n" +
            ">RUN\n" +
            "5 7 0 32767\n" +
            "-1 0 1 18\n" +
            ">CLR\n" +
            ">PRINT RND(0)\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT ABS(\"A\")\n" +
            "*** SYNTAX ERR\n" +
            "\a>PRINT SGN(1\n" +
            "*** SYNTAX ERR\n" +
            "\a>ABS = -3: PRINT ABS;\" \";ABS(ABS)\n" +
            "-3 3\n" +
            ">PRINT RND(1);RND(-1)\n" +
            "00\n");
    }

    [Fact]
    public void AProgramGetsOtherRandomNumbersEachTime()
    {
        // The Apple II's came from how long it had waited for a key.
        var m = Machine();
        Session(m, ("int\r", "int\n>"), ("10 FOR I=1 TO 4: PRINT RND(32767);\" \";: NEXT I: END\r", "\n>"));
        var seen = Enumerable.Range(0, 5).Select(_ => Session(m, ("RUN\r", "RUN\n"), ("", ">"))).ToList();
        Assert.Equal(5, seen.Distinct().Count());
    }

    [Fact]
    public void LongLines()
    {
        // A typed line may have 179 characters. The 180th only rings the bell, and the line is *** TOO LONG ERR.
        string blanks = new(' ', 167);
        Transcript(
            ">10 PRINT 12" + blanks + "\n" +
            ">20 END\n" +
            ">RUN\n" +
            "12\n");
        var m = Machine();
        m.Type("int\r");
        m.WaitFor("int\n>");
        int start = m.Output.Length;
        m.Type("10 PRINT 12" + blanks + "  \r");
        m.WaitFor("ERR\n\a>");
        Assert.EndsWith("*** TOO LONG ERR\n\a>", m.Output[start..]);
    }

    [Fact]
    public void TheTokenizerRules()
    {
        // From int_tok: a digit continues a name; MOD may stand in a name, so it separates two numbers
        // with no blanks; REM eats one blank; PRINT is a whole word, so PRINTX is a name; LET
        // is a prefix, so LETB is LET B.
        Transcript(
            ">10 A1=1\n" +
            ">20 IF A1<=2 THEN 40\n" +
            ">30 PRINT 1MOD2\n" +
            ">40 REM  TWO SPACES\n" +
            ">50 PRINTX=3\n" +
            ">60 LETB=4\n" +
            ">70 END\n" +
            ">LIST\n" +
            "   10 A1=1\n" +
            "   20 IF A1<=2 THEN 40\n" +
            "   30 PRINT 1 MOD 2\n" +
            "   40 REM  TWO SPACES\n" +
            "   50 PRINTX=3\n" +
            "   60 LET B=4\n" +
            "   70 END \n" +
            ">RUN\n" +
            ">PRINT A1;PRINTX;B\n" +
            "134\n" +
            ">PRINT ORANGE\n" +
            "0\n" +
            ">ANDY = 1\n" +
            ">PRINT 40000\n" +
            "*** >32767 ERR\n" +
            "\a");
    }


    [Fact]
    public void CtrlCAndCon()
    {
        // int_i2c: Ctrl+C stops a run with STOPPED AT and the line; CON carries on from there.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("10 PRINT 1\r", "1\n>"),
            ("20 J = 1\r", "1\n>"),
            ("30 J = J+1\r", "+1\n>"),
            ("40 IF J<=3000 THEN 30\r", "30\n>"),
            ("50 PRINT 2\r", "2\n>"),
            ("60 END\r", "END\n>"),
            ("RUN\r", "RUN\n1\n"));
        m.Run(200_000);
        string text = Session(m,
            ("\x03", "\n>"),
            ("CON\r", "CON\n2\n>"),
            ("SYSTEM\r", "$ "));
        Assert.Matches(@"^\nSTOPPED AT (30|40)\n>CON\n2\n>SYSTEM\n/ \$ $", text);
    }

    [Fact]
    public void CtrlCInALineTypedAtThePrompt()
    {
        // int_imm_break: a loop typed with no line number just stops. The typed line is gone then, so
        // CON has nothing to go on with.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("PRINT \"GO\": FOR I = 1 TO 3000: J = I: NEXT I: PRINT \"DONE \";I\r", "GO\n"));
        m.Run(200_000);
        string text = Session(m,
            ("\x03", "\n>"),
            ("10 END\r", "END\n>"),
            ("CON\r", "CON\n>"),
            ("SYSTEM\r", "$ "));
        Assert.Equal("\n>10 END\n>CON\n>SYSTEM\n/ $ ", text);
    }

    [Theory]
    [InlineData("sieve.int", 337_724_559)]
    [InlineData("fibo.int", 8_720_619)]
    [InlineData("mandelbrot.int", 125_268_785)]
    [InlineData("nrl.int", 14_081_120)]
    [InlineData("crunch.int", 139_269_575)]
    public void Benchmarks(string file, long recorded)
    {
        // The regular benchmarks in Integer BASIC (Applets/Int/Samples), run from the shell as
        // "int file": their output, and no more than 10% slower than the cycles in
        // Benchmarks/README.md, which are int.asm's (int6502.asm is up to 6% slower).
        var m = Machine(d => d.Write(file, File.ReadAllBytes(TestPaths.Repo("Applets/Int/Samples/" + file)), false));
        long start = m.Cycles;
        string text = m.Command("int " + file, 40_000_000_000);
        long cycles = m.Cycles - start;
        log.WriteLine($"{file}: {cycles:N0} cycles, {cycles / (double)HopperSbcV2.FastClockHz:F2} s at 14.7456 MHz");
        log.WriteLine(text);
        switch (file)
        {
            case "sieve.int":
                Assert.Equal("10 ITERATIONS\n\n1899 PRIMES\n", text);
                break;
            case "fibo.int":
                Assert.Equal("FIBO (16) = 987\n", text);
                break;
            case "mandelbrot.int":
                Assert.Equal(RegularBenchmarkTests.MandelbrotPicture(), text);
                break;
            case "nrl.int":
                Assert.Equal("..........500500\n", text);
                break;
            default:
                Assert.StartsWith("STARTING:\n1 2 3 5 7 11 13 ", text);
                Assert.EndsWith(" 983 991 997 \nFINISHED.\n", text);
                Assert.Equal(168 + 1, text.Split(' ', StringSplitOptions.RemoveEmptyEntries).Length - 1);
                break;
        }
        Assert.True(cycles <= recorded * 11 / 10, $"{file}: {cycles:N0} cycles, recorded {recorded:N0}");
    }

    [Fact]
    public void ParenthesesInParentheses()
    {
        string Nested(string open, int deep) => $">PRINT {string.Concat(Enumerable.Repeat(open, deep))}1{new string(')', deep)}\n";
        Transcript(
            Nested("(", 16) +
            "1\n" +
            Nested("1+2*(", 9) +
            "1023\n" +
            Nested("(", 40) +
            "*** TOO LONG ERR\n" +
            "\a>PRINT 1\n" +
            "1\n");
    }

    [Fact]
    public void RoomFor127Variables()
    {
        // A name keeps its place until NEW: with 127 of them a line with another is not taken.
        string lines = string.Concat(Enumerable.Range(0, 16).Select(i =>
            $">{i + 1} {string.Join(": ", Enumerable.Range(0, i == 15 ? 7 : 8).Select(k => $"{(char)('A' + i)}{k} = {k}"))}\n"));
        Transcript(
            lines +
            ">20 PRINT P6\n" +
            ">30 PRINT Q\n" +
            "*** MEM FULL ERR\n" +
            "\a>40 END\n" +
            ">RUN\n" +
            "6\n" +
            ">NEW\n" +
            ">Q = 5: PRINT Q\n" +
            "5\n");
    }

    [Fact]
    public void AStringTooLongForMemoryIsGone()
    {
        // DIM again of the last string, with no room: it is not DIMmed then, and what is put in it goes into no other variable.
        Transcript(
            ">HIMEM: 9728\n" +
            ">LOMEM: 8448\n" +
            ">B=11: C=22: D=33\n" +
            ">DIM P(520): DIM A$(10): X=44: Y=55\n" +
            ">A$=\"HI\"\n" +
            ">DIM A$(255)\n" +
            "*** MEM FULL ERR\n" +
            "\a>A$=\"HELLO\"\n" +
            "*** STR OVFL ERR\n" +
            "\a>PRINT B;C;D;X;Y;P(520)\n" +
            "11223344550\n");
    }

    [Fact]
    public void AppleAddressesDoNoHarm()
    {
        // Programs of 1977 POKEd the text window and their own machine code into zero page, which is the BIOS's here, and called the
        // Apple's monitor, which is where the BIOS is.
        Transcript(
            ">10 POKE 32,0: POKE 33,40: POKE 34,20: POKE 35,24: POKE 50,63: POKE 0,173: POKE 6,1: POKE 7,2\n" +
            ">20 CALL 0: CALL 2: CALL -384: CALL -380: CALL -868: CALL -1059\n" +
            ">30 PRINT \"STILL HERE\": END\n" +
            ">RUN\n" +
            "STILL HERE\n" +
            ">POKE 240,PEEK(240)\n");
    }

    [Fact]
    public void MemFull()
    {
        // int_o36: a variable that does not fit stops the run with MEM FULL.
        Transcript(
            ">10 DIM A(10)\n" +
            ">20 PRINT 1\n" +
            ">30 DIM B(32000)\n" +
            ">40 DIM C(32000)\n" +
            ">50 PRINT 2\n" +
            ">60 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** MEM FULL ERR\n" +
            "\aSTOPPED AT 30\n");
    }

    [Fact]
    public void HimemAndLomem()
    {
        // int_i6b and int_o23: HIMEM: forgets the variables, and is MEM FULL while there is a program; LOMEM:
        // forgets the variables and keeps the program. Outside the workspace int claimed, or
        // where the program and the variables would cross, it is MEM FULL. (Ken's addresses
        // are his machine's; these are this board's, read from int's zero page.)
        var probe = Machine();
        probe.Type("int\r");
        probe.WaitFor("int\n>");
        byte[] zp = probe.Board.PeekMemory(0x60, 8);
        int low = zp[0] | zp[1] << 8, high = zp[6] | zp[7] << 8;
        static int Signed(int address) => address >= 0x8000 ? address - 0x10000 : address;
        string newHigh = Signed(high - 4096).ToString(), newLow = (low + 4096).ToString();
        Transcript(
            ">10 A = 5\n" +
            ">20 PRINT A\n" +
            ">30 END\n" +
            ">RUN\n" +
            "5\n" +
            ">A = 9\n" +
            ">HIMEM: " + newHigh + "\n" +
            "*** MEM FULL ERR\n" +
            "\a>PRINT A\n" +
            "9\n" +
            ">NEW\n" +
            ">HIMEM: " + newHigh + "\n" +
            ">10 PRINT 3\n" +
            ">20 END\n" +
            ">RUN\n" +
            "3\n" +
            ">B = 7\n" +
            ">LOMEM: " + newLow + "\n" +
            ">PRINT B\n" +
            "0\n" +
            ">LIST\n" +
            "   10 PRINT 3\n" +
            "   20 END \n" +
            ">C = 4\n" +
            ">HIMEM: 0\n" +
            "*** MEM FULL ERR\n" +
            "\a>HIMEM: -1\n" +
            "*** MEM FULL ERR\n" +
            "\a>LOMEM: 0\n" +
            "*** MEM FULL ERR\n" +
            "\a>LOMEM: " + Signed(high - 4096) + "\n" +
            "*** MEM FULL ERR\n" +
            "\a>PRINT C\n" +
            "4\n" +
            ">RUN\n" +
            "3\n");
    }

    [Fact]
    public void PeekPokeAndCall()
    {
        // This board is a 65C02, so PEEK, POKE and CALL are real: zero page 0x2B is the top of
        // RAM's page (0xE0); a few bytes of machine code POKEd into 0x0700 (the shell's line,
        // free while a program runs) store 42 at 0x0710 and return.
        Transcript(
            ">PRINT PEEK(43)\n" +
            "224\n" +
            ">POKE 1792, 77: PRINT PEEK(1792)\n" +
            "77\n" +
            ">POKE 1792, 256\n" +
            "*** >255 ERR\n" +
            "\a>10 POKE 1792, 169: POKE 1793, 42: POKE 1794, 141: POKE 1795, 16: POKE 1796, 7: POKE 1797, 96\n" +
            ">20 CALL 1792: PRINT PEEK(1808)\n" +
            ">30 END\n" +
            ">LIST\n" +
            "   10 POKE 1792,169: POKE 1793,42: POKE 1794,141: POKE 1795,16: POKE 1796,7: POKE 1797,96\n" +
            "   20 CALL 1792: PRINT PEEK(1808)\n" +
            "   30 END \n" +
            ">RUN\n" +
            "42\n");
    }

    [Fact]
    public void PinsAndPinMode()
    {
        // From int_pins: PINMODE mask, outputs and PINS mask, bits drive the VIA's pins (0-7
        // port A, 8-15 port B); PINS(n) reads one. Pin 0 is the user LED.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("PINMODE 1, 1: PINS 1, 1: PRINT PINS(0)\r", "1\n>"));
        Assert.True((m.Sbc.Via.A.Pins & 1) != 0, "the LED on");
        string text = Session(m,
            ("PINS 1, 0: PRINT PINS(0)\r", "0\n>"),
            ("PRINT PINS(16)\r", "ERR\n\a>"),
            ("PINS 1\r", "ERR\n\a>"),
            ("PINS \"A\", 0\r", "ERR\n\a>"),
            ("PINS 32768, 0\r", "ERR\n\a>"));
        Assert.Equal(
            "PINS 1, 0: PRINT PINS(0)\n0\n>" +
            "PRINT PINS(16)\n*** RANGE ERR\n\a>" +
            "PINS 1\n*** SYNTAX ERR\n\a>" +
            "PINS \"A\", 0\n*** SYNTAX ERR\n\a>" +
            "PINS 32768, 0\n*** >32767 ERR\n\a>", text);
        Assert.True((m.Sbc.Via.A.Pins & 1) == 0, "the LED off");
    }

    [Fact]
    public void Sleep()
    {
        // From int_sleep: SLEEP n waits n hundredths of a second (Ken's addition); below 0 is
        // RANGE, a string SYNTAX.
        var m = Machine();
        Session(m, ("int\r", "int\n>"));
        long start = m.Cycles;
        Session(m, ("SLEEP 50: PRINT \"A\"\r", "A\n>"));
        long cycles = m.LastMatchCycle - start;
        Assert.InRange(cycles, 14_000_000 / 2, 14_000_000 * 6 / 10);
        start = m.Cycles;                                   // Ctrl+C ends it within a tenth of it
        Session(m, ("SLEEP 1000\r", "\n"));
        m.Run(20_000_000);
        Session(m, ("\u0003", ">\n>"));               // the line ends, and the next takes the Ctrl+C
        Assert.InRange(m.Cycles - start, 20_000_000, 45_000_000);
        string text = Session(m,
            ("SLEEP -1\r", "ERR\n\a>"),
            ("SLEEP \"A\"\r", "ERR\n\a>"));
        Assert.Equal("SLEEP -1\n*** RANGE ERR\n\a>SLEEP \"A\"\n*** SYNTAX ERR\n\a>", text);
    }
}

/// <summary>int, for the 65C02.</summary>
public sealed class IntFor65C02Tests(ITestOutputHelper log) : IntTests(log, "Int/int.asm")
{
    [Fact]
    public void TheApplesKeyboard()
    {
        // PEEK(-16384) is above 127 when a key has been pressed: its code, a capital's, + 128, until POKE -16368,0.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("10 POKE -16368,0: PRINT \"KEY\"\r", "\n>"),
            ("20 K=PEEK(-16384): IF K<128 THEN 20\r", "\n>"),
            ("30 PRINT K-128;\" \";PEEK(-16384)=K: POKE -16368,0: PRINT PEEK(-16384)>127\r", "\n>"),
            ("40 GOTO 20\r", "\n>"),
            ("RUN\r", "KEY\n"));
        m.Run(2_000_000);
        Assert.Equal("65 1\n0\n", Session(m, ("A", "\n0\n")));
        Assert.Equal("90 1\n0\n", Session(m, ("z", "\n0\n")));
        Assert.Equal("49 1\n0\n", Session(m, ("1", "\n0\n")));
        Assert.Contains("STOPPED AT ", Session(m, ("\u0003", ">")));
    }

    [Fact]
    public void ClearScreen()
    {
        var m = Machine();
        Assert.Equal("CALL -936: PRINT 1\n\u001bc1\n>", Session(m, ("int\r", "int\n>"), ("CALL -936: PRINT 1\r", "\n>"))[5..]);
    }
}

/// <summary>int6502: the same source, with the 6502's instructions alone.</summary>
public sealed class IntFor6502Tests(ITestOutputHelper log) : IntTests(log, "Int/int6502.asm");

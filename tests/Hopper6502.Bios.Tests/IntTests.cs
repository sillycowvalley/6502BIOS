using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// int, Integer BASIC (Applets/Int), on the emulated v2 board, driven through its console.
/// The sessions follow Ken's int_ sessions in TTLSim (Ida/Samples/int_*.r16proj), with this
/// board's console: lines end with a line feed, and the shell's prompt is "/ $ ".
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
    public void Expressions()
    {
        // int_i1: the precedence machine. 16-bit numbers from -32767 to 32767; * / MOD take the
        // sign afterwards (-7/2 is -3, 7 MOD -2 is -1); division by 0 is >32767; a relational is
        // 1 or 0; ^ is left-associative and unary - and NOT bind tighter than it.
        Transcript(
            ">PRINT 1+1\n" +
            "2\n" +
            ">PRINT 32767\n" +
            "32767\n" +
            ">PRINT -32767\n" +
            "-32767\n" +
            ">PRINT 32767+1\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT 6*7\n" +
            "42\n" +
            ">PRINT -6*7\n" +
            "-42\n" +
            ">PRINT 7/2\n" +
            "3\n" +
            ">PRINT -7/2\n" +
            "-3\n" +
            ">PRINT 7 MOD 2\n" +
            "1\n" +
            ">PRINT -7 MOD 2\n" +
            "-1\n" +
            ">PRINT 7 MOD -2\n" +
            "-1\n" +
            ">PRINT 1/0\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT 2^10\n" +
            "1024\n" +
            ">PRINT 2^0\n" +
            "1\n" +
            ">PRINT 2^-1\n" +
            "0\n" +
            ">PRINT 2^15\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT 1=1\n" +
            "1\n" +
            ">PRINT 1#2\n" +
            "1\n" +
            ">PRINT 32767>-32767\n" +
            "1\n" +
            ">PRINT NOT 0\n" +
            "1\n" +
            ">PRINT 1 AND 0\n" +
            "0\n" +
            ">PRINT 0 OR 99\n" +
            "1\n" +
            ">PRINT (10>9)+1\n" +
            "2\n" +
            ">PRINT ((((1))))\n" +
            "1\n" +
            ">PRINT -2^2\n" +
            "4\n" +
            ">PRINT 2^3^2\n" +
            "64\n" +
            ">PRINT NOT 1=2\n" +
            "0\n");
    }

    [Fact]
    public void ErrorsInTheMiddleOfAnExpression()
    {
        // int_i1err: >32767 raised by a reduction an arriving operator forces, then the
        // evaluator is whole again. (Ken's first board loops with FOR; here it runs once.)
        Transcript(
            ">10 I = 1\n" +
            ">20 Y = (0 - 32767) - I + 1\n" +
            ">30 PRINT Y\n" +
            ">50 END\n" +
            ">RUN\n" +
            "-32767\n" +
            ">NEW\n" +
            ">100 PRINT 1\n" +
            ">110 PRINT 32767 + 1 + 1\n" +
            ">120 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 110\n" +
            ">NEW\n" +
            ">200 PRINT 1\n" +
            ">210 PRINT 2 * 20000 - 1\n" +
            ">220 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 210\n" +
            ">NEW\n" +
            ">300 PRINT 1\n" +
            ">310 PRINT 1 / 0 + 1\n" +
            ">320 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 310\n" +
            ">NEW\n" +
            ">400 PRINT 1\n" +
            ">410 PRINT (2 + 3) * 4 - 1\n" +
            ">420 END\n" +
            ">RUN\n" +
            "1\n" +
            "19\n");
    }

    [Fact]
    public void VariablesAndAssignment()
    {
        // int_i2b: the first program that computes anything. A variable is made on its first
        // mention, worth 0; LET is optional; LIST shows an assignment with no blanks.
        Transcript(
            ">A = 6\n" +
            ">PRINT A\n" +
            "6\n" +
            ">PRINT Z\n" +
            "0\n" +
            ">LET B = 7\n" +
            ">PRINT A*B\n" +
            "42\n" +
            ">10 A = 3\n" +
            ">20 B = 4\n" +
            ">30 PRINT A*A+B*B\n" +
            ">40 END\n" +
            ">LIST\n" +
            "   10 A=3\n" +
            "   20 B=4\n" +
            "   30 PRINT A*A+B*B\n" +
            "   40 END \n" +
            ">RUN\n" +
            "25\n" +
            ">PRINT A\n" +
            "3\n");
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
    public void TabAndVtab()
    {
        // Both move the terminal's cursor, back too, over what is there. VTAB keeps the column, which ',' goes on from.
        Transcript(
            ">PRINT 12;:TAB 40:PRINT 3,4\n" +
            "12\u001b[40G3        4\n" +
            ">PRINT 12;:VTAB 3:PRINT 3,4:VTAB 24: PRINT\n" +
            "12\u001b[3d3     4\n" +
            "\u001b[24d\n" +
            ">TAB 255: PRINT\n" +
            "\u001b[255G\n" +
            ">TAB 0\n" +
            "*** RANGE ERR\n" +
            "\a>TAB 256\n" +
            "*** >255 ERR\n" +
            "\a>VTAB 0\n" +
            "*** RANGE ERR\n" +
            "\a>VTAB 25\n" +
            "*** RANGE ERR\n" +
            "\a>VTAB -1\n" +
            "*** >255 ERR\n" +
            "\a>10 VTAB 2+1:PRINT \"X\"\n" +
            ">15 TEXT\n" +
            ">LIST\n" +
            "   10 VTAB 2+1: PRINT \"X\"\n" +
            "   15 TEXT \n" +
            ">20 END\n" +
            ">RUN\n" +
            "\u001b[3dX\n");
    }

    [Fact]
    public void AWordMayBeAName()
    {
        // As on the Apple II, whose own demonstration program of 1977 has a variable DEL: a word of
        // BASIC's is a name where a statement or a number is wanted and that word cannot be; and
        // AND, MOD, OR, STEP and THEN may start a name, though they end one anywhere else.
        Transcript(
            ">10 DEL=1: MODE=2:ORANGE=3:LIST=4\n" +
            ">20 FOR I=0 TO DEL: PRINT I;: NEXT I: PRINT\n" +
            ">30 IF MODE=2 THEN PRINT MODE;ORANGE;LIST;-MODE;ABS(ORANGE)\n" +
            ">40 PRINT 7 MOD MODE, NOT DEL, LEN(\"AB\")*THEN\n" +
            ">50 END\n" +
            ">RUN\n" +
            "01\n" +
            "234-23\n" +
            "1       0       0\n" +
            ">SCORE=5\n" +
            "*** SYNTAX ERR\n" +
            "\a>LIST 10,20\n" +
            "   10 DEL=1:MODE=2:ORANGE=3:LIST=4\n" +
            "   20 FOR I=0 TO DEL: PRINT I;: NEXT I: PRINT \n");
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
    public void PrintListAndClr()
    {
        // PRINT's ';' joins, ',' tabs to the next column of 8, either at the end keeps the
        // line going; strings print as typed (in upper case). LIST n and LIST n,m; CLR forgets
        // the variables (int_i6c).
        Transcript(
            ">10 PRINT \"A\",\"BB\";\"C\",1\n" +
            ">20 PRINT \"NO END\";\n" +
            ">30 PRINT \" HERE\",\n" +
            ">40 PRINT\n" +
            ">50 END\n" +
            ">RUN\n" +
            "A       BBC     1\n" +
            "NO END HERE     \n" +
            ">LIST 20\n" +
            "   20 PRINT \"NO END\";\n" +
            ">LIST 30,50\n" +
            "   30 PRINT \" HERE\",\n" +
            "   40 PRINT \n" +
            "   50 END \n" +
            ">A = 5\n" +
            ">PRINT A\n" +
            "5\n" +
            ">CLR\n" +
            ">PRINT A\n" +
            "0\n");
    }

    [Fact]
    public void IfAndGoto()
    {
        // int_i2b2: IF ... THEN line, IF ... THEN statement, GOTO; a missing line is BAD BRANCH and the variables stay.
        Transcript(
            ">10 I = 1\n" +
            ">20 PRINT I\n" +
            ">30 I = I+1\n" +
            ">40 IF I<=3 THEN 20\n" +
            ">50 IF I=4 THEN PRINT 99\n" +
            ">60 GOTO 999\n" +
            ">LIST\n" +
            "   10 I=1\n" +
            "   20 PRINT I\n" +
            "   30 I=I+1\n" +
            "   40 IF I<=3 THEN 20\n" +
            "   50 IF I=4 THEN PRINT 99\n" +
            "   60 GOTO 999\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "3\n" +
            "99\n" +
            "*** BAD BRANCH ERR\n" +
            "\aSTOPPED AT 60\n" +
            ">PRINT I\n" +
            "4\n");
    }

    [Fact]
    public void TraceAndImmediateGoto()
    {
        // int_i2b3: TRACE shows "#line " where the run comes to a line; GOTO at the prompt runs from there.
        Transcript(
            ">10 I = 1\n" +
            ">20 I = I+1\n" +
            ">30 IF I<=3 THEN 20\n" +
            ">40 PRINT I\n" +
            ">50 END\n" +
            ">TRACE\n" +
            ">RUN\n" +
            "#10 #20 #30 #20 #30 #20 #30 #40 4\n" +
            "#50 >NOTRACE\n" +
            ">RUN\n" +
            "4\n" +
            ">GOTO 40\n" +
            "4\n");
    }

    [Fact]
    public void ForNext()
    {
        // int_i3a: FOR, TO, STEP, NEXT; a FOR entered again and again is 16 FORS; a NEXT with no FOR is BAD NEXT.
        Transcript(
            ">10 FOR I = 1 TO 3\n" +
            ">20 FOR J = 1 TO 2\n" +
            ">30 PRINT I*10+J\n" +
            ">40 NEXT J\n" +
            ">50 NEXT I\n" +
            ">60 END\n" +
            ">RUN\n" +
            "11\n" +
            "12\n" +
            "21\n" +
            "22\n" +
            "31\n" +
            "32\n" +
            ">NEW\n" +
            ">10 FOR K = 5 TO 1 STEP -2\n" +
            ">20 PRINT K\n" +
            ">30 NEXT K\n" +
            ">40 END\n" +
            ">RUN\n" +
            "5\n" +
            "3\n" +
            "1\n" +
            ">NEW\n" +
            ">1 FOR A=1 TO 1:FOR B=1 TO 1:FOR C=1 TO 1:FOR D=1 TO 1:FOR E=1 TO 1:FOR F=1 TO 1:FOR G=1 TO 1:FOR H=1 TO 1\n" +
            ">2 FOR I=1 TO 1:FOR J=1 TO 1:FOR K=1 TO 1:FOR L=1 TO 1:FOR M=1 TO 1:FOR N=1 TO 1:FOR O=1 TO 1:FOR P=1 TO 1\n" +
            ">3 PRINT \"SIXTEEN\"\n" +
            ">4 FOR Q=1 TO 1\n" +
            ">5 END\n" +
            ">RUN\n" +
            "SIXTEEN\n" +
            "*** 16 FORS ERR\n" +
            "\aSTOPPED AT 4\n" +
            ">NEW\n" +
            ">10 N = 0\n" +                        // a loop left by GOTO is not one of the 16: FOR starts it again
            ">20 FOR I = 1 TO 5: FOR J = 1 TO 5: N = N + 1\n" +
            ">30 IF N < 40 THEN 20\n" +
            ">40 PRINT N\n" +
            ">50 END\n" +
            ">RUN\n" +
            "40\n" +
            ">NEW\n" +
            ">10 FOR I = 1 TO 2: FOR J = 1 TO 2: PRINT I;J;\" \";: NEXT J, I: PRINT\n" +
            ">20 END\n" +
            ">RUN\n" +
            "11 12 21 22 \n" +
            ">NEW\n" +
            ">10 NEXT Z\n" +
            ">20 END\n" +
            ">RUN\n" +
            "*** BAD NEXT ERR\n" +
            "\aSTOPPED AT 10\n");
    }

    [Fact]
    public void GosubReturnPop()
    {
        // int_i3b: GOSUB, RETURN, POP; RETURN with no GOSUB is BAD RETURN; 16 GOSUBS deep is an error.
        Transcript(
            ">10 GOSUB 100\n" +
            ">20 GOSUB 100\n" +
            ">30 GOTO 200\n" +
            ">100 PRINT 7\n" +
            ">110 RETURN\n" +
            ">200 END\n" +
            ">RUN\n" +
            "7\n" +
            "7\n" +
            ">NEW\n" +
            ">10 GOSUB 100\n" +
            ">20 PRINT 8\n" +
            ">30 END\n" +
            ">100 POP\n" +
            ">110 GOTO 20\n" +
            ">RUN\n" +
            "8\n" +
            ">NEW\n" +
            ">10 RETURN\n" +
            ">20 END\n" +
            ">RUN\n" +
            "*** BAD RETURN ERR\n" +
            "\aSTOPPED AT 10\n" +
            ">NEW\n" +
            ">10 GOSUB 10\n" +
            ">RUN\n" +
            "*** 16 GOSUBS ERR\n" +
            "\aSTOPPED AT 10\n");
    }

    [Fact]
    public void StatementsTypedAtThePrompt()
    {
        // From int_imm: IF, FOR, NEXT, GOSUB, RETURN, POP and END typed with no line number run as a line of the program does; a FOR typed earlier is forgotten by the next line.
        Transcript(
            ">10 PRINT \"IN\"\n" +
            ">20 RETURN\n" +
            ">30 PRINT \"THIRTY\": END\n" +
            ">40 X = 7: END\n" +
            ">FOR I = 1 TO 3: PRINT I;: NEXT I: PRINT\n" +
            "123\n" +
            ">GOSUB 10: PRINT \"BACK\"\n" +
            "IN\n" +
            "BACK\n" +
            ">IF 1 THEN PRINT \"YES\"\n" +
            "YES\n" +
            ">IF 0 THEN PRINT \"NO\": PRINT \"AFTER\"\n" +
            "AFTER\n" +
            ">IF 1 THEN 30\n" +
            "THIRTY\n" +
            ">PRINT 1: END: PRINT 2\n" +
            "1\n" +
            ">RETURN\n" +
            "*** BAD RETURN ERR\n" +
            "\a>POP\n" +
            "*** BAD RETURN ERR\n" +
            "\a>NEXT J\n" +
            "*** BAD NEXT ERR\n" +
            "\a>FOR K = 1 TO 2\n" +
            ">NEXT K\n" +
            "*** BAD NEXT ERR\n" +
            "\a>TRACE\n" +
            ">FOR I = 1 TO 2: NEXT I: GOSUB 10: PRINT I\n" +
            "#10 IN\n" +
            "#20 3\n" +
            ">NOTRACE\n");
    }

    [Fact]
    public void ColonsBetweenStatements()
    {
        // int_o25: ":" between statements, a failed IF skipping only the statement after THEN, TRACE never after a colon, SAVE and LOAD keeping the colons.
        Transcript(
            ">10 A = 1: B = 2: PRINT A + B\n" +
            ">20 IF 0 THEN PRINT \"NO\": PRINT \"YES\"\n" +
            ">30 IF 1 THEN PRINT \"T\": PRINT \"U\"\n" +
            ">40 FOR I = 1 TO 3: PRINT I;: NEXT I: PRINT\n" +
            ">50 FOR J = 1 TO 3: GOSUB 100: NEXT J: PRINT \"BACK\"\n" +
            ">60 PRINT \"A:B\": REM X:Y\n" +
            ">70 C = 58: PRINT C::\n" +
            ">80 IF C = 58 THEN 90: PRINT \"SKIPPED\"\n" +
            ">90 GOTO 95: PRINT \"NOT\"\n" +
            ">95 END\n" +
            ">100 PRINT \"SUB\";: RETURN\n" +
            ">LIST\n" +
            "   10 A=1:B=2: PRINT A+B\n" +
            "   20 IF 0 THEN PRINT \"NO\": PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\": PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3: PRINT I;: NEXT I: PRINT \n" +
            "   50 FOR J=1 TO 3: GOSUB 100: NEXT J: PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\": REM X:Y\n" +
            "   70 C=58: PRINT C::\n" +
            "   80 IF C=58 THEN 90: PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95: PRINT \"NOT\"\n" +
            "   95 END \n" +
            "  100 PRINT \"SUB\";: RETURN \n" +
            ">RUN\n" +
            "3\n" +
            "YES\n" +
            "T\n" +
            "U\n" +
            "123\n" +
            "SUBSUBSUBBACK\n" +
            "A:B\n" +
            "58\n" +
            ">TRACE\n" +
            ">RUN\n" +
            "#10 3\n" +
            "#20 YES\n" +
            "#30 T\n" +
            "U\n" +
            "#40 1#40 2#40 3\n" +
            "#50 #100 SUB#50 #50 #100 SUB#50 #50 #100 SUB#50 BACK\n" +
            "#60 A:B\n" +
            "#70 58\n" +
            "#80 #90 #95 >NOTRACE\n" +
            ">10 PRINT \"ONE\"\n" +
            ">100 PRINT \"Z\";: RETURN: REM END\n" +
            ">LIST\n" +
            "   10 PRINT \"ONE\"\n" +
            "   20 IF 0 THEN PRINT \"NO\": PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\": PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3: PRINT I;: NEXT I: PRINT \n" +
            "   50 FOR J=1 TO 3: GOSUB 100: NEXT J: PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\": REM X:Y\n" +
            "   70 C=58: PRINT C::\n" +
            "   80 IF C=58 THEN 90: PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95: PRINT \"NOT\"\n" +
            "   95 END \n" +
            "  100 PRINT \"Z\";: RETURN : REM END\n" +
            ">PRINT 1: PRINT 2\n" +
            "1\n" +
            "2\n" +
            ">X = 5: PRINT X * 2\n" +
            "10\n" +
            ">PRINT 1 / 0: PRINT 3\n" +
            "*** >32767 ERR\n" +
            "\a>SAVE O25\n" +
            ">NEW\n" +
            ">LOAD O25\n" +
            ">LIST\n" +
            "   10 PRINT \"ONE\"\n" +
            "   20 IF 0 THEN PRINT \"NO\": PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\": PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3: PRINT I;: NEXT I: PRINT \n" +
            "   50 FOR J=1 TO 3: GOSUB 100: NEXT J: PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\": REM X:Y\n" +
            "   70 C=58: PRINT C::\n" +
            "   80 IF C=58 THEN 90: PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95: PRINT \"NOT\"\n" +
            "   95 END \n" +
            "  100 PRINT \"Z\";: RETURN : REM END\n");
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
    public void AnErrorIsReportedOnceHoweverTheRunStarted()
    {
        // int_goto_err: RUN, GOTO at the prompt and TRACE all report an error the run stops on
        // once; GOTO and RUN to a missing line are BAD BRANCH. RUN 210 forgets I, so its NEXT
        // has no loop.
        Transcript(
            ">10 PRINT 32767+1\n" +
            ">RUN\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 10\n" +
            ">GOTO 10\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 10\n" +
            ">NEW\n" +
            ">100 PRINT 1\n" +
            ">110 PRINT 32767+1\n" +
            ">120 PRINT 2\n" +
            ">130 END\n" +
            ">GOTO 100\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 110\n" +
            ">GOTO 130\n" +
            ">GOTO 999\n" +
            "*** BAD BRANCH ERR\n" +
            "\a>RUN 999\n" +
            "*** BAD BRANCH ERR\n" +
            "\a>NEW\n" +
            ">200 FOR I = 1 TO 3\n" +
            ">210 PRINT 32766+I\n" +
            ">220 NEXT I\n" +
            ">230 END\n" +
            ">GOTO 200\n" +
            "32767\n" +
            "*** >32767 ERR\n" +
            "\aSTOPPED AT 210\n" +
            ">TRACE\n" +
            ">GOTO 210\n" +
            "#210 *** >32767 ERR\n" +
            "\aSTOPPED AT 210\n" +
            ">NOTRACE\n" +
            ">RUN 210\n" +
            "32766\n" +
            "*** BAD NEXT ERR\n" +
            "\aSTOPPED AT 220\n");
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

    [Fact]
    public void RunFromALine()
    {
        // int_i6c: RUN line clears the variables and starts there.
        Transcript(
            ">10 PRINT 1\n" +
            ">20 PRINT 2\n" +
            ">30 END\n" +
            ">RUN 20\n" +
            "2\n" +
            ">A = 5\n" +
            ">RUN 30\n" +
            ">PRINT A\n" +
            "0\n" +
            ">RUN\n" +
            "1\n" +
            "2\n");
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
    public void Arrays()
    {
        // int_i4: DIM and one-dimensional arrays, A and A( being two variables; an index outside 1 to the size, or an array not DIMmed, is RANGE; DIM of a name made already is DIM.
        Transcript(
            ">10 PRINT 1\n" +
            ">20 DIM A(5)\n" +
            ">30 PRINT 2\n" +
            ">40 A(1) = 3\n" +
            ">50 PRINT 3\n" +
            ">60 PRINT A(1)\n" +
            ">70 PRINT 4\n" +
            ">80 A = 7\n" +
            ">90 PRINT A\n" +
            ">100 PRINT 5\n" +
            ">110 PRINT A(1)\n" +
            ">120 PRINT 6\n" +
            ">130 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "3\n" +
            "3\n" +
            "4\n" +
            "7\n" +
            "5\n" +
            "3\n" +
            "6\n" +
            ">NEW\n" +
            ">200 DIM A(3)\n" +
            ">210 PRINT A(4)\n" +
            ">220 END\n" +
            ">RUN\n" +
            "*** RANGE ERR\n" +
            "\aSTOPPED AT 210\n" +
            ">NEW\n" +
            ">300 DIM C(3)\n" +
            ">310 PRINT C(0)\n" +
            ">320 END\n" +
            ">RUN\n" +
            "0\n" +
            ">NEW\n" +
            ">400 PRINT B(1)\n" +
            ">410 END\n" +
            ">RUN\n" +
            "*** RANGE ERR\n" +
            "\aSTOPPED AT 400\n" +
            ">NEW\n" +
            ">500 DIM D(3)\n" +
            ">505 DIM E(1)\n" +
            ">510 DIM D(4)\n" +
            ">520 END\n" +
            ">RUN\n" +
            "*** DIM ERR\n" +
            "\aSTOPPED AT 510\n");
    }

    [Fact]
    public void Strings()
    {
        // int_i5a: strings: DIM A$(n), assignment, A$(i) and A$(i,j), A$(1) = "J" ending the string there, = and #, LEN( and ASC(.
        Transcript(
            ">10 PRINT 1\n" +
            ">20 DIM A$(10)\n" +
            ">30 PRINT 2\n" +
            ">31 PRINT LEN(A$)\n" +
            ">32 PRINT 21\n" +
            ">33 IF \"A\" = \"A\" THEN PRINT 22\n" +
            ">34 PRINT 23\n" +
            ">35 B = LEN(\"XY\")\n" +
            ">36 PRINT B\n" +
            ">37 PRINT 24\n" +
            ">38 PRINT \"Z\"\n" +
            ">39 PRINT 25\n" +
            ">40 A$ = \"HELLO\"\n" +
            ">50 PRINT 3\n" +
            ">60 PRINT A$\n" +
            ">70 PRINT 4\n" +
            ">80 PRINT LEN(A$)\n" +
            ">90 PRINT 5\n" +
            ">100 PRINT ASC(A$)\n" +
            ">110 PRINT 6\n" +
            ">120 PRINT A$(2)\n" +
            ">130 PRINT 7\n" +
            ">140 PRINT A$(2,3)\n" +
            ">150 PRINT 8\n" +
            ">160 A$(1) = \"J\"\n" +
            ">170 PRINT 9\n" +
            ">180 PRINT A$\n" +
            ">190 PRINT 10\n" +
            ">200 IF A$ = \"JELLO\" THEN PRINT 11\n" +
            ">210 PRINT 12\n" +
            ">220 IF A$ # \"X\" THEN PRINT 13\n" +
            ">230 PRINT 14\n" +
            ">240 PRINT 15;16\n" +
            ">250 PRINT 17,18\n" +
            ">260 PRINT \"A\";\"B\"\n" +
            ">270 PRINT 19;\n" +
            ">280 PRINT 20\n" +
            ">290 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "0\n" +
            "21\n" +
            "22\n" +
            "23\n" +
            "2\n" +
            "24\n" +
            "Z\n" +
            "25\n" +
            "3\n" +
            "HELLO\n" +
            "4\n" +
            "5\n" +
            "5\n" +
            "200\n" +
            "6\n" +
            "ELLO\n" +
            "7\n" +
            "EL\n" +
            "8\n" +
            "9\n" +
            "J\n" +
            "10\n" +
            "12\n" +
            "13\n" +
            "14\n" +
            "1516\n" +
            "17      18\n" +
            "AB\n" +
            "1920\n");
    }

    [Fact]
    public void StringErrors()
    {
        // int_i5aerr: STR OVFL past the room, STRING for a bad index, >255 and STRING for DIM A$(256) and DIM A$(0).
        Transcript(
            ">10 PRINT 1\n" +
            ">20 DIM B$(2)\n" +
            ">30 PRINT 2\n" +
            ">40 B$ = \"ABC\"\n" +
            ">50 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "*** STR OVFL ERR\n" +
            "\aSTOPPED AT 40\n" +
            ">NEW\n" +
            ">100 PRINT 1\n" +
            ">110 DIM C$(5)\n" +
            ">120 C$ = \"ABC\"\n" +
            ">130 PRINT 2\n" +
            ">140 PRINT C$(0)\n" +
            ">150 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "*** STRING ERR\n" +
            "\aSTOPPED AT 140\n" +
            ">NEW\n" +
            ">200 PRINT 1\n" +
            ">210 DIM D$(256)\n" +
            ">220 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >255 ERR\n" +
            "\aSTOPPED AT 210\n" +
            ">NEW\n" +
            ">300 PRINT 1\n" +
            ">310 DIM E$(0)\n" +
            ">320 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** STRING ERR\n" +
            "\aSTOPPED AT 310\n" +
            ">NEW\n" +
            ">400 PRINT 1\n" +
            ">410 DIM F$(5)\n" +
            ">420 F$ = \"ABCDE\"\n" +
            ">430 PRINT 2\n" +
            ">440 PRINT F$(3,2)\n" +
            ">450 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "\n" +
            ">NEW\n" +
            ">500 PRINT 1\n" +
            ">510 DIM G$(5)\n" +
            ">520 G$ = \"AB\"\n" +
            ">530 PRINT 2\n" +
            ">540 PRINT G$(4)\n" +
            ">550 END\n" +
            ">RUN\n" +
            "1\n" +
            "2\n" +
            "*** STRING ERR\n" +
            "\aSTOPPED AT 540\n");
    }

    [Fact]
    public void Input()
    {
        // int_i5b: INPUT: "?" and a reply; a prompt goes before the "?"; a string takes a line with no "?"; a reply that is not a number is SYNTAX, and RETYPE LINE.
        Transcript(
            ">10 PRINT 1\n" +
            ">20 INPUT A\n" +
            ">30 PRINT A\n" +
            ">40 PRINT 2\n" +
            ">50 DIM B$(10)\n" +
            ">60 INPUT \"NAME\", B$\n" +
            ">70 PRINT B$\n" +
            ">80 PRINT 3\n" +
            ">90 INPUT C\n" +
            ">100 PRINT C\n" +
            ">110 END\n" +
            ">RUN\n" +
            "1\n" +
            "?«42\n" +
            "42\n" +
            "2\n" +
            "NAME«SAM\n" +
            "SAM\n" +
            "3\n" +
            "?«XY\n" +
            "*** SYNTAX ERR\n" +
            "\aRETYPE LINE\n" +
            "?«7\n" +
            "7\n");
    }

    [Fact]
    public void TabAndDsp()
    {
        // int_i5bt: TAB n moves to column n; DSP reports each change to a variable while the program runs, until NODSP.
        Transcript(
            ">10 PRINT 1\n" +
            ">20 TAB 9\n" +
            ">30 PRINT 2\n" +
            ">40 DSP A\n" +
            ">50 A = 1\n" +
            ">60 A = 2\n" +
            ">70 NODSP A\n" +
            ">80 A = 3\n" +
            ">90 PRINT A\n" +
            ">100 END\n" +
            ">RUN\n" +
            "1\n" +
            "\u001b[9G2\n" +
            "#50 A=1\n" +
            "#60 A=2\n" +
            "3\n");
    }

    [Fact]
    public void DspOfManyAndOfWhatForAndInputSet()
    {
        // As many as there are variables; what FOR and INPUT set, but not what NEXT adds (Ken's rule), and not
        // an array of the name.
        Transcript(
            ">10 DSP A: DSP B: DSP C: DSP D: DSP E: DSP F\n" +
            ">20 A = 1: B = 1: C = 1: D = 1: E = 1: F = 1\n" +
            ">30 FOR A = 1 TO 2: NEXT A\n" +
            ">40 INPUT B\n" +
            ">50 DIM C(2): C(1) = 5\n" +
            ">60 END\n" +
            ">RUN\n" +
            "#20 A=1\n" +
            "#20 B=1\n" +
            "#20 C=1\n" +
            "#20 D=1\n" +
            "#20 E=1\n" +
            "#20 F=1\n" +
            "#30 A=1\n" +
            "?«5\n" +
            "#40 B=5\n");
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
    public void InputIntoArrays()
    {
        // int_input: INPUT into an array element (its index worked out first), several replies on a line, a prompt, a string after a number.
        Transcript(
            ">10 DIM A(5): DIM B$(5)\n" +
            ">20 INPUT A(1)\n" +
            ">30 INPUT \"TWO, THREE\", A(2), A(3)\n" +
            ">40 I = 4: INPUT A(I), A(I + 1)\n" +
            ">50 FOR I = 1 TO 5: PRINT A(I);\" \";: NEXT I: PRINT\n" +
            ">60 INPUT A(ABS(-6))\n" +
            ">70 END\n" +
            ">LIST\n" +
            "   10 DIM A(5): DIM B$(5)\n" +
            "   20 INPUT A(1)\n" +
            "   30 INPUT \"TWO, THREE\",A(2),A(3)\n" +
            "   40 I=4: INPUT A(I),A(I+1)\n" +
            "   50 FOR I=1 TO 5: PRINT A(I);\" \";: NEXT I: PRINT \n" +
            "   60 INPUT A( ABS(-6))\n" +
            "   70 END \n" +
            ">RUN\n" +
            "?«X\n" +
            "*** SYNTAX ERR\n" +
            "\aRETYPE LINE\n" +
            "?«11\n" +
            "TWO, THREE?«22,33\n" +
            "?«44\n" +
            "?«55\n" +
            "11 22 33 44 55 \n" +
            "*** RANGE ERR\n" +
            "\aSTOPPED AT 60\n" +
            ">INPUT B(1)\n" +
            "*** RANGE ERR\n" +
            "\a>DIM C(3): INPUT \"C2\", C(2): PRINT C(2) * 2\n" +
            "C2?«21\n" +
            "42\n" +
            ">INPUT X, B$\n" +
            "?«7\n" +
            "«HI\n" +
            ">PRINT X;B$\n" +
            "7HI\n" +
            ">INPUT \"ONE\", X, \"TWO\", Y: PRINT X * Y\n" +
            "ONE?«6\n" +
            "TWO?«7\n" +
            "42\n" +
            ">TAB 5: PRINT \"X\"\n" +
            "\u001b[5GX\n" +
            ">REM ANYTHING\n");
    }

    [Fact]
    public void DimAgain()
    {
        // int_o22: the last array or string made may be DIMmed again, larger or smaller: it is empty then; any other is DIM.
        Transcript(
            ">5 I = 0\n" +
            ">10 DIM A(5)\n" +
            ">20 GOSUB 200\n" +
            ">30 PRINT A(5)\n" +
            ">40 DIM A(7)\n" +
            ">50 PRINT A(5)\n" +
            ">60 PRINT A(7)\n" +
            ">70 DIM B$(10)\n" +
            ">80 B$ = \"HELLO\"\n" +
            ">90 DIM B$(3)\n" +
            ">100 PRINT B$\n" +
            ">110 DIM A(3)\n" +
            ">120 END\n" +
            ">200 FOR I = 1 TO 5\n" +
            ">210 A(I) = I\n" +
            ">220 NEXT I\n" +
            ">230 RETURN\n" +
            ">RUN\n" +
            "5\n" +
            "0\n" +
            "0\n" +
            "\n" +
            "*** DIM ERR\n" +
            "\aSTOPPED AT 110\n" +
            ">NEW\n" +
            ">5 I = 1\n" +
            ">10 DIM A(6)\n" +
            ">20 GOSUB 100\n" +
            ">30 DIM A(3)\n" +
            ">40 GOSUB 100\n" +
            ">50 END\n" +
            ">100 FOR I = 1 TO 5\n" +
            ">110 A(I) = I\n" +
            ">120 NEXT I\n" +
            ">130 RETURN\n" +
            ">RUN\n" +
            "*** RANGE ERR\n" +
            "\aSTOPPED AT 110\n" +
            ">NEW\n" +
            ">10 DIM A(2)\n" +
            ">20 A(2) = 7: N = 1\n" +                // N is not in its way
            ">30 DIM A(3): PRINT A(2);A(3)\n" +
            ">40 END\n" +
            ">RUN\n" +
            "00\n");
    }

    [Fact]
    public void SeveralRepliesOnALine()
    {
        // int_o24: one INPUT line may hold several numeric replies separated by commas; what is left over is dropped; blanks do not count, not even in a number; a number past 32767 says so.
        Transcript(
            ">10 INPUT A, B, C\n" +
            ">20 PRINT A + B + C\n" +
            ">30 INPUT D, E\n" +
            ">40 PRINT D\n" +
            ">50 PRINT E\n" +
            ">60 INPUT F\n" +
            ">70 PRINT F\n" +
            ">80 END\n" +
            ">RUN\n" +
            "?«1, 2\n" +
            "?«3\n" +
            "6\n" +
            "?«4,5,6\n" +
            "4\n" +
            "5\n" +
            "?«7X\n" +
            "*** SYNTAX ERR\n" +
            "\aRETYPE LINE\n" +
            "?«32768\n" +
            "*** >32767 ERR\n" +
            "\aRETYPE LINE\n" +
            "?« - 9 8\n" +
            "-98\n");
    }

    [Fact]
    public void AWrongReplyIsAskedForAgainAlone()
    {
        // The numbers that were given on the lines before stay, and so does the prompt.
        Transcript(
            ">10 INPUT \"TWO \",A,B: PRINT A;\" \";B: END\n" +
            ">RUN\n" +
            "TWO ?«1\n" +
            "?«X\n" +
            "*** SYNTAX ERR\n" +
            "\aRETYPE LINE\n" +
            "?«2\n" +
            "1 2\n" +
            ">RUN\n" +
            "TWO ?«- \n" +
            "*** SYNTAX ERR\n" +
            "\aRETYPE LINE\n" +
            "?«5,6\n" +
            "5 6\n");
    }

    [Fact]
    public void TypedWithoutBlanks()
    {
        // As people typed listings in: the words end where they end. Some names are not to be had so.
        Transcript(
            ">10 FORI=1TO3:PRINT I;:NEXTI\n" +
            ">20 DIM A$(5):INPUTA$:IFA$=\"Y\"THEN40\n" +
            ">30 PRINT \"NO\"\n" +
            ">40 PRINT \"YES\":END\n" +
            ">LIST\n" +
            "   10 FOR I=1 TO 3: PRINT I;: NEXT I\n" +
            "   20 DIM A$(5): INPUT A$: IF A$=\"Y\" THEN 40\n" +
            "   30 PRINT \"NO\"\n" +
            "   40 PRINT \"YES\": END \n" +
            ">RUN\n" +
            "123«Y\n" +
            "YES\n" +
            ">FORCE=1\n" +
            "*** SYNTAX ERR\n" +
            "\a>NOTE=1:TABLE=2:DELAY=3:PRINTER=4:CONE=5:PRINT NOTE+TABLE+DELAY+PRINTER+CONE\n" +
            "15\n");
    }

    [Fact]
    public void AStringWithoutDimHoldsACharacter()
    {
        Transcript(
            ">10 PRINT \"AGAIN\";: INPUT Y$: IF Y$=\"Y\" THEN 10\n" +
            ">20 PRINT LEN(Y$): END\n" +
            ">RUN\n" +
            "AGAIN«Y\n" +
            "AGAIN«N\n" +
            "1\n" +
            ">RUN\n" +
            "AGAIN«NO\n" +
            "*** STR OVFL ERR\n" +
            "\aSTOPPED AT 10\n");
    }

    [Fact]
    public void AStringUpToItsCharacterNoughtIsEmpty()
    {
        // The usual way to take the last character away, down to nothing.
        Transcript(
            ">10 DIM A$(9): A$=\"ABC\"\n" +
            ">20 PRINT LEN(A$);A$: IF LEN(A$)=0 THEN END\n" +
            ">30 A$=A$(1,LEN(A$)-1): GOTO 20\n" +
            ">RUN\n" +
            "3ABC\n" +
            "2AB\n" +
            "1A\n" +
            "0\n" +
            ">DIM B$(9): B$=\"HELLO\": B$(2,3)=\"XX\"\n" +
            "*** SYNTAX ERR\n" +
            "\a>PRINT B$;B$(3,2);B$(4,2)\n" +
            "HELLO*** STRING ERR\n\a");
    }

    [Fact]
    public void ARemarkMayStartWithAnEqualsSign()
    {
        Transcript(
            ">10 REM=== TITLE\n" +
            ">20 REM=A\n" +
            ">30 PRINT 1: END\n" +
            ">LIST\n" +
            "   10 REM === TITLE\n" +
            "   20 REM =A\n" +
            "   30 PRINT 1: END \n" +
            ">RUN\n" +
            "1\n");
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
    public void AnErrorInAutosStepLeavesItOff()
    {
        Transcript(
            ">10 PRINT 1\n" +
            ">AUTO 10,1/0\n" +
            "*** >32767 ERR\n" +
            "\a>LIST\n" +
            "   10 PRINT 1\n");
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
    public void FunctionsAbsSgnRndInFull()
    {
        // int_fn in full: ABS(, SGN(, RND( with arrays and loops.
        Transcript(
            ">10 DIM A(50)\n" +
            ">20 PRINT ABS(-5);\" \";ABS(7);\" \";ABS(0);\" \";ABS(-32767)\n" +
            ">30 PRINT SGN(-3);\" \";SGN(0);\" \";SGN(9);\" \";2*ABS(SGN(-4)*3)^2\n" +
            ">40 FOR I = 1 TO 99: R = RND(10): IF R < 0 OR R > 9 THEN PRINT \"NO\": NEXT I\n" +
            ">50 FOR I = 1 TO 600: K = RND(6) + 1: A(K) = A(K) + 1: NEXT I\n" +
            ">60 FOR I = 1 TO 6: PRINT A(I) > 60 AND A(I) < 145;\" \";: NEXT I: PRINT\n" +
            ">70 L = 0: H = -5: FOR I = 1 TO 200: R = RND(-3): IF R < L THEN L = R: IF R > H THEN H = R: NEXT I\n" +
            ">80 PRINT L;\" \";H\n" +
            ">90 A(ABS(-2)) = 77: A(LEN(\"ABC\")) = A(ABS(-2)) + 1: PRINT A(2);\" \";A(3)\n" +
            ">100 PRINT RND(1)\n" +
            ">110 END\n" +
            ">LIST\n" +
            "   10 DIM A(50)\n" +
            "   20 PRINT ABS(-5);\" \"; ABS(7);\" \"; ABS(0);\" \"; ABS(-32767)\n" +
            "   30 PRINT SGN(-3);\" \"; SGN(0);\" \"; SGN(9);\" \";2* ABS( SGN(-4)*3)^2\n" +
            "   40 FOR I=1 TO 99:R= RND(10): IF R<0 OR R>9 THEN PRINT \"NO\": NEXT I\n" +
            "   50 FOR I=1 TO 600:K= RND(6)+1:A(K)=A(K)+1: NEXT I\n" +
            "   60 FOR I=1 TO 6: PRINT A(I)>60 AND A(I)<145;\" \";: NEXT I: PRINT \n" +
            "   70 L=0:H=-5: FOR I=1 TO 200:R= RND(-3): IF R<L THEN L=R: IF R>H THEN H=R: NEXT I\n" +
            "   80 PRINT L;\" \";H\n" +
            "   90 A( ABS(-2))=77:A( LEN(\"ABC\"))=A( ABS(-2))+1: PRINT A(2);\" \";A(3)\n" +
            "  100 PRINT RND(1)\n" +
            "  110 END \n" +
            ">RUN\n" +
            "5 7 0 32767\n" +
            "-1 0 1 18\n" +
            "1 1 1 1 1 1 \n" +
            "-2 0\n" +
            "77 78\n" +
            "0\n" +
            ">105 PRINT \"AGAIN\"\n" +
            ">RUN\n" +
            "5 7 0 32767\n" +
            "-1 0 1 18\n" +
            "1 1 1 1 1 1 \n" +
            "-2 0\n" +
            "77 78\n" +
            "0\n" +
            "AGAIN\n" +
            ">CLR\n" +
            ">PRINT RND(0)\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT ABS(\"A\")\n" +
            "*** SYNTAX ERR\n" +
            "\a>PRINT SGN(1\n" +
            "*** SYNTAX ERR\n" +
            "\a>ABS = -3: PRINT ABS;\" \";ABS(ABS)\n" +
            "-3 3\n" +
            ">DIM Z(50): Z(41) = 9: Z(40) = 8: PRINT Z(41);\" \";Z(40)\n" +
            "9 8\n");
    }


    [Fact]
    public void AutoManAndDel()
    {
        // int_i6a: AUTO numbers the lines typed (the prompt is the number), MAN ends it, DEL
        // deletes a line or a range.
        Transcript(
            ">AUTO 100\n" +
            "100 «PRINT 1\n" +
            "110 «PRINT 2\n" +
            "120 «MAN\n" +
            ">AUTO 200, 5\n" +
            "200 «PRINT 3\n" +
            "205 «MAN\n" +
            ">LIST\n" +
            "  100 PRINT 1\n" +
            "  110 PRINT 2\n" +
            "  200 PRINT 3\n" +
            ">DEL 110\n" +
            ">LIST\n" +
            "  100 PRINT 1\n" +
            "  200 PRINT 3\n" +
            ">DEL 200, 205\n" +
            ">LIST\n" +
            "  100 PRINT 1\n");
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
        Session(m, ("\u0003", ">"));
        Assert.InRange(m.Cycles - start, 20_000_000, 45_000_000);
        string text = Session(m,
            ("SLEEP -1\r", "ERR\n\a>"),
            ("SLEEP \"A\"\r", "ERR\n\a>"));
        Assert.Equal("SLEEP -1\n*** RANGE ERR\n\a>SLEEP \"A\"\n*** SYNTAX ERR\n\a>", text);
    }

    [Fact]
    public void LinesFoundOnceAreFoundAgainWhenTheyMove()
    {
        // int keeps where the lines GOTO went to are, and must forget it when lines move: a line edited
        // in place, lines put in front of a GOTO's target. CLR, and a DIM that resizes an array.
        Transcript(
            ">10 A = 1: B = 2\n" +
            ">20 GOTO 40\n" +
            ">30 PRINT \"NO\"\n" +
            ">40 PRINT A;B\n" +
            ">50 END\n" +
            ">RUN\n" +
            "12\n" +
            ">10 B = 5\n" +
            ">RUN\n" +
            "05\n" +
            ">15 C = 3: D = 4\n" +
            ">16 PRINT C;D\n" +
            ">RUN\n" +
            "34\n" +
            "05\n" +
            ">GOTO 40\n" +
            "05\n" +
            ">CLR\n" +
            ">GOTO 40\n" +
            "00\n" +
            ">NEW\n" +
            ">10 I = 0: DIM A(5)\n" +
            ">20 FOR I = 1 TO 5: A(I) = I: NEXT I\n" +
            ">30 DIM A(10)\n" +
            ">40 A(8) = 8: PRINT A(5);A(8)\n" +
            ">50 END\n" +
            ">RUN\n" +
            "08\n");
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

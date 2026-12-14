using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// int, Integer BASIC (Applets/Int), on the emulated v2 board, driven through its console.
/// The sessions follow Ken's int_ sessions in TTLSim (Ida/Samples/int_*.r16proj), with this
/// board's console: lines end with a line feed, and the shell's prompt is "/ $ ".
/// </summary>
public class IntTests
{
    private readonly ITestOutputHelper log;

    public IntTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine(Action<CfDisk>? setup = null)
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/int", Builds.Applet("Int/int.asm").Image, true);
        setup?.Invoke(m.Disk);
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
            ("LIST\r", "   30 END\n>"),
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
            "   30 END\n" +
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
            "   40 END:REM AFTER: COLONS\n" +
            ">30\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END:REM AFTER: COLONS\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END:REM AFTER: COLONS\n" +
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
            ("LIST\r", "   10 RUN\n>"),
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
            "   10 RUN\n" +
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
    public void LoadShowsTheLineItCannotTake()
    {
        // A file line that is not BASIC: LOAD shows it, as it is in the file, above the error.
        var m = Machine(d => d.Write("bad.int", Encoding.ASCII.GetBytes("10 PRINT 1\n20 PRINT (2\n30 END\n"), false));
        Assert.Equal("20 PRINT (2\n*** SYNTAX ERR\n", m.Command("int bad"));
    }

    [Fact]
    public void FitsItsBudget()
    {
        // The plan (Applets/Int/Docs/Int.md): the whole language in at most 12K.
        var image = Builds.Applet("Int/int.asm");
        log.WriteLine($"int: {image.Size} bytes");
        Assert.True(image.Size <= 12288, $"int is {image.Size} bytes");
    }

    /// <summary>
    /// Ken's way of writing a session: the console as it should read, every line after a
    /// prompt ('>', or "\a>" after an error) being typed. Starts int, types each of those lines
    /// and waits for the next prompt, then checks the console matches (with the last prompt).
    /// </summary>
    private void Transcript(string expected, Action<CfDisk>? setup = null)
    {
        var m = Machine(setup);
        m.Type("int\r");
        m.WaitFor("int\n");
        m.Mark();
        int start = m.Output.Length;
        WaitForPrompt(m, start);
        foreach (string line in expected.Split('\n'))
        {
            string? typed = line.StartsWith('>') ? line[1..] : line.StartsWith("\a>", StringComparison.Ordinal) ? line[2..]
                : line.StartsWith('#') && line.Contains(" >", StringComparison.Ordinal) && !line.Contains("*** ", StringComparison.Ordinal) ? line[(line.LastIndexOf(" >", StringComparison.Ordinal) + 2)..] : null;
            if (typed == null) continue;
            int before = m.Output.Length;
            m.Type(typed + "\r");
            WaitForPrompt(m, before + 1);
        }
        string actual = m.Output[start..];
        log.WriteLine(actual);
        Assert.Equal(expected + ">", actual);
    }

    /// <summary>Runs until the board prints a prompt at the start of a line and waits there.</summary>
    private static void WaitForPrompt(BiosMachine m, int from)
    {
        long end = m.Cycles + 2_000_000_000;
        while (m.Cycles < end)
        {
            m.Run(50_000);
            string text = m.Output;
            if (text.Length > from && text.EndsWith('>'))
            {
                int length = text.Length;
                m.Run(200_000);
                if (m.Output.Length == length) return;
            }
        }
        throw new TimeoutException("no prompt:\n" + m.Output[Math.Max(0, from - 200)..]);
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
            "*** >32767 ERR\n" +
            "\a>NEW\n" +
            ">100 PRINT 1\n" +
            ">110 PRINT 32767 + 1 + 1\n" +
            ">120 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\a>NEW\n" +
            ">200 PRINT 1\n" +
            ">210 PRINT 2 * 20000 - 1\n" +
            ">220 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\a>NEW\n" +
            ">300 PRINT 1\n" +
            ">310 PRINT 1 / 0 + 1\n" +
            ">320 END\n" +
            ">RUN\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\a>NEW\n" +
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
            "   40 END\n" +
            ">RUN\n" +
            "25\n" +
            ">PRINT A\n" +
            "3\n");
    }

    [Fact]
    public void FunctionsAbsSgnRnd()
    {
        // From int_fn: ABS(, SGN( and RND( (the parenthesis is part of the keyword, so ABS
        // alone is a name); RND's numbers start again at CLR; RND(0) is >32767.
        Transcript(
            ">PRINT RND(10)\n" +
            "3\n" +
            ">20 PRINT ABS(-5);\" \";ABS(7);\" \";ABS(0);\" \";ABS(-32767)\n" +
            ">30 PRINT SGN(-3);\" \";SGN(0);\" \";SGN(9);\" \";2*ABS(SGN(-4)*3)^2\n" +
            ">110 END\n" +
            ">LIST\n" +
            "   20 PRINT ABS(-5);\" \"; ABS(7);\" \"; ABS(0);\" \"; ABS(-32767)\n" +
            "   30 PRINT SGN(-3);\" \"; SGN(0);\" \"; SGN(9);\" \";2* ABS( SGN(-4)*3)^2\n" +
            "  110 END\n" +
            ">RUN\n" +
            "5 7 0 32767\n" +
            "-1 0 1 18\n" +
            ">CLR\n" +
            ">PRINT RND(10)\n" +
            "3\n" +
            ">PRINT RND(0)\n" +
            "*** >32767 ERR\n" +
            "\a>PRINT ABS(\"A\")\n" +
            "*** SYNTAX ERR\n" +
            "\a>PRINT SGN(1\n" +
            "*** SYNTAX ERR\n" +
            "\a>ABS = -3: PRINT ABS;\" \";ABS(ABS)\n" +
            "-3 3\n" +
            ">PRINT RND(-3);RND(-3);RND(-3);RND(1)\n" +
            "-2-1-20\n");
    }

    [Fact]
    public void TheTokenizerRules()
    {
        // From int_tok: a digit continues a name; MOD is buried, so it separates two numbers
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
            "   70 END\n" +
            ">RUN\n" +
            ">PRINT A1;PRINTX;B\n" +
            "134\n" +
            ">PRINT ORANGE\n" +
            "*** SYNTAX ERR\n" +
            "\a>ANDY = 1\n" +
            "*** SYNTAX ERR\n" +
            "\a>PRINT 40000\n" +
            "*** >32767 ERR\n\a");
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
            "   40 PRINT\n" +
            "   50 END\n" +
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
            "\a>PRINT I\n" +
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
            ">10 FOR I = 1 TO 1\n" +
            ">20 GOTO 10\n" +
            ">RUN\n" +
            "*** 16 FORS ERR\n" +
            "\a>NEW\n" +
            ">10 NEXT Z\n" +
            ">20 END\n" +
            ">RUN\n" +
            "*** BAD NEXT ERR\n\a");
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
            "\a>NEW\n" +
            ">10 GOSUB 10\n" +
            ">RUN\n" +
            "*** 16 GOSUBS ERR\n\a");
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
            "   10 A=1:B=2:PRINT A+B\n" +
            "   20 IF 0 THEN PRINT \"NO\":PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\":PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3:PRINT I;:NEXT I:PRINT\n" +
            "   50 FOR J=1 TO 3:GOSUB 100:NEXT J:PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\":REM X:Y\n" +
            "   70 C=58:PRINT C::\n" +
            "   80 IF C=58 THEN 90:PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95:PRINT \"NOT\"\n" +
            "   95 END\n" +
            "  100 PRINT \"SUB\";:RETURN\n" +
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
            "   20 IF 0 THEN PRINT \"NO\":PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\":PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3:PRINT I;:NEXT I:PRINT\n" +
            "   50 FOR J=1 TO 3:GOSUB 100:NEXT J:PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\":REM X:Y\n" +
            "   70 C=58:PRINT C::\n" +
            "   80 IF C=58 THEN 90:PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95:PRINT \"NOT\"\n" +
            "   95 END\n" +
            "  100 PRINT \"Z\";:RETURN:REM END\n" +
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
            "   20 IF 0 THEN PRINT \"NO\":PRINT \"YES\"\n" +
            "   30 IF 1 THEN PRINT \"T\":PRINT \"U\"\n" +
            "   40 FOR I=1 TO 3:PRINT I;:NEXT I:PRINT\n" +
            "   50 FOR J=1 TO 3:GOSUB 100:NEXT J:PRINT \"BACK\"\n" +
            "   60 PRINT \"A:B\":REM X:Y\n" +
            "   70 C=58:PRINT C::\n" +
            "   80 IF C=58 THEN 90:PRINT \"SKIPPED\"\n" +
            "   90 GOTO 95:PRINT \"NOT\"\n" +
            "   95 END\n" +
            "  100 PRINT \"Z\";:RETURN:REM END\n");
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
            "\a>GOTO 10\n" +
            "*** >32767 ERR\n" +
            "\a>NEW\n" +
            ">100 PRINT 1\n" +
            ">110 PRINT 32767+1\n" +
            ">120 PRINT 2\n" +
            ">130 END\n" +
            ">GOTO 100\n" +
            "1\n" +
            "*** >32767 ERR\n" +
            "\a>GOTO 130\n" +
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
            "\a>TRACE\n" +
            ">GOTO 210\n" +
            "#210 *** >32767 ERR\n" +
            "\a>NOTRACE\n" +
            ">RUN 210\n" +
            "32766\n" +
            "*** BAD NEXT ERR\n" +
            "\a");
    }

    [Fact]
    public void CtrlCInALineTypedAtThePrompt()
    {
        // int_imm_break: a loop typed with no line number stops with STOPPED; a program line
        // typed after it does not lose it, and CON finishes the loop.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("PRINT \"GO\": FOR I = 1 TO 3000: J = I: NEXT I: PRINT \"DONE \";I\r", "GO\n"));
        m.Run(200_000);
        string text = Session(m,
            ("\x03", "STOPPED\n>"),
            ("10 END\r", "END\n>"),
            ("CON\r", "CON\nDONE 3001\n>"),
            ("SYSTEM\r", "$ "));
        Assert.Equal("\nSTOPPED\n>10 END\n>CON\nDONE 3001\n>SYSTEM\n/ $ ", text);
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
    [InlineData("nrl.int", "..........500500\n", 65_044_381)]
    [InlineData("crunch.int", null, 529_636_782)]
    public void BenchmarksThatNeedNoArrays(string file, string? expected, long recorded)
    {
        // The regular benchmarks in Integer BASIC (Applets/Int/Samples) that need nothing past
        // stage 3, run from the shell as "int file": their output, and no more than 10% slower
        // than the cycles in Benchmarks/README.md.
        var m = Machine(d => d.Write(file, File.ReadAllBytes(TestPaths.Repo("Applets/Int/Samples/" + file)), false));
        long start = m.Cycles;
        string text = m.Command("int " + file, 4_000_000_000);
        log.WriteLine($"{file}: {m.Cycles - start:N0} cycles, {(m.Cycles - start) / 14e6:F2} s at 14 MHz");
        log.WriteLine(text);
        if (expected != null) Assert.Equal(expected, text);
        else
        {
            Assert.StartsWith("STARTING:\n1 2 3 5 7 11 13 ", text);
            Assert.EndsWith(" 983 991 997 \nFINISHED.\n", text);
            Assert.Equal(168 + 1, text.Split(' ', StringSplitOptions.RemoveEmptyEntries).Length - 1);
        }
        Assert.True(m.Cycles - start <= recorded * 11 / 10, $"{file}: {m.Cycles - start:N0} cycles, recorded {recorded:N0}");
    }
}

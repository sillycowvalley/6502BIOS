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
        // int_i0b: SAVE PROG writes the text file PROG.INT, NEW empties the program, LOAD
        // brings it back, cat shows the text, and "int PROG.INT" loads and runs it (no END:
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
            ("cat PROG.INT\r", "$ "),
            ("int PROG.INT\r", "$ "));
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
            "\a>/ $ cat PROG.INT\n" +
            "   10 REM ONE\n" +
            "   20 REM TWO\n" +
            "/ $ int PROG.INT\n" +
            "*** NO END ERR\n" +
            "\a/ $ ", text);
        Assert.Equal("   10 REM ONE\n   20 REM TWO\n", Encoding.ASCII.GetString(m.Disk.Read("PROG.INT")));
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
    public void FileNamesKeepTheirCase()
    {
        // The language is folded to upper case, a path is not: SAVE prog writes prog.INT,
        // and a name with a '.' is used as it is. LOAD replaces the program.
        var m = Machine();
        Session(m,
            ("int\r", "int\n>"),
            ("10 REM FIRST\r", "FIRST\n>"),
            ("SAVE prog\r", "PROG\n>"),
            ("NEW\r", "NEW\n>"),
            ("20 REM SECOND\r", "SECOND\n>"),
            ("SAVE two.bas\r", "BAS\n>"),
            ("LOAD prog\r", "PROG\n>"));
        string text = Session(m,
            ("LIST\r", "LIST\n"),
            ("SYSTEM\r", "$ "));
        Assert.Equal("LIST\n   10 REM FIRST\n>SYSTEM\n/ $ ", text);
        Assert.Equal("   10 REM FIRST\n", Encoding.ASCII.GetString(m.Disk.Read("prog.INT")));
        Assert.Equal("   20 REM SECOND\n", Encoding.ASCII.GetString(m.Disk.Read("two.bas")));
    }

    [Fact]
    public void FitsItsBudget()
    {
        // The plan (Applets/Int/Docs/Int.md): the whole language in at most 8K.
        var image = Builds.Applet("Int/int.asm");
        log.WriteLine($"int: {image.Size} bytes");
        Assert.True(image.Size <= 8192, $"int is {image.Size} bytes");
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
            string typed = line.StartsWith('>') ? line[1..] : line.StartsWith("\a>", StringComparison.Ordinal) ? line[2..] : null!;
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
            if (text.Length > from && (text.EndsWith("\n>", StringComparison.Ordinal) || text.EndsWith("\n\a>", StringComparison.Ordinal) || text == ">" || text.EndsWith("int\n>", StringComparison.Ordinal)))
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
            ">30 PRINT 1MOD2\n" +
            ">40 REM  TWO SPACES\n" +
            ">50 PRINTX=3\n" +
            ">60 LETB=4\n" +
            ">70 END\n" +
            ">LIST\n" +
            "   10 A1=1\n" +
            "   30 PRINT 1 MOD 2\n" +
            "   40 REM  TWO SPACES\n" +
            "   50 PRINTX=3\n" +
            "   60 LET B=4\n" +
            "   70 END\n" +
            ">RUN\n" +
            "1\n" +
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
}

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
            ("50 LIST X\r", "ERR\n\a>"),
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
            ">50 LIST X\n" +
            "*** SYNTAX ERR\n" +
            "\a>32768 END\n" +
            "*** >32767 ERR\n" +
            "\a>LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   30 REM ARK\n" +
            "   40 END: REM AFTER: COLONS\n" +
            ">30\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END: REM AFTER: COLONS\n" +
            ">LIST\n" +
            "   20 REM LOWER CASE\n" +
            "   40 END: REM AFTER: COLONS\n" +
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
}

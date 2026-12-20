using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// turbo (Applets/Turbo/turbo.asm, Docs/Man/man1/turbo.1) on the emulated board, read through the IDE
/// console's VT100 model (80x30): its menu, E to edit and come back, C to compile with its report,
/// R to run, and a compile error that opens edit on its line. turbo comes back from edit, cc and
/// the program through the chain queue, keeping its state in /.turbo.
/// </summary>
public class TurboTests
{
    private readonly ITestOutputHelper log;

    public TurboTests(ITestOutputHelper log) { this.log = log; }

    private const string Loop = "void main() {\n    int i;\n    int j;\n    i = 0;\n    while (i < 4000) {\n        j = 0;\n        while (j < 1000) { j = j + 1; }\n        i = i + 1;\n    }\n    printf(\"done\\n\");\n}\n";

    private const string Bad = "void main() {\n    int x;\n    x = ;\n}\n";

    private const string Forever = "void main() {\n    printf(\"go\\n\");\n    while (1) { }\n}\n";

    /// <summary>cc, cc2, asm, edit and turbo in /bin; hello.c and bad.c (an error on line 3) in /c, the current folder.</summary>
    private static BiosMachine Machine() =>
        CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), null, disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("bin/turbo", Builds.Applet("Turbo/turbo.asm").Image, true);
        }, ("c/bad.c", Bad), ("c/loop.c", Loop), ("c/forever.c", Forever));

    private static bool Exists(BiosMachine m, string path) => m.Disk.AllFiles().Any(f => f.Path == path);

    /// <summary>The console as the IDE shows it: everything the board has printed, on 80x30.</summary>
    private static TerminalModel Screen(BiosMachine m)
    {
        var t = new TerminalModel(80, 30);
        t.Feed(m.Output);
        return t;
    }

    private string Show(BiosMachine m)
    {
        var t = Screen(m);
        var text = new StringBuilder();
        for (int row = 0; row < t.Rows; row++) text.AppendLine($"{row,2}|{t.RowText(row)}");
        log.WriteLine(text.ToString());
        return text.ToString();
    }

    /// <summary>Types keys, then runs until the text appears and the board has been quiet a while.</summary>
    private static void Keys(BiosMachine m, string keys, string until, long maxCycles = 20_000_000_000)
    {
        m.Mark();
        m.Type(keys);
        m.WaitFor(until, maxCycles);
        Settle(m);
    }

    /// <summary>Runs until nothing more is printed for a while (turbo waits for a key).</summary>
    private static void Settle(BiosMachine m)
    {
        int length = -1;
        while (length != m.Output.Length)
        {
            length = m.Output.Length;
            m.Run(20_000_000);
        }
    }

    /// <summary>turbo started on a file: the sign-on, then any key brings up the menu.</summary>
    private BiosMachine Started(string file = "hello.c")
    {
        var m = Machine();
        Keys(m, $"turbo {file}\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        return m;
    }

    /// <summary>The menu's rows, as Ken's turbo has them (without compiler Options).</summary>
    private static void AssertMenu(TerminalModel t, string work, string main)
    {
        Assert.Equal("Active directory: /c", t.RowText(0));
        Assert.Equal($"Work file: {work}".TrimEnd(), t.RowText(2));
        Assert.Equal($"Main file: {main}".TrimEnd(), t.RowText(3));
        Assert.Equal("Edit      Compile   Run", t.RowText(5));
        Assert.Equal("Dir       Quit", t.RowText(7));
        Assert.Matches(@"^Text: \d+ bytes$", t.RowText(9));
        Assert.Matches(@"^Free: \d+ bytes$", t.RowText(10));
        Assert.StartsWith(">", t.RowText(12));
    }

    [Fact]
    public void SignOnThenTheMenuThenQuit()
    {
        var m = Machine();
        Keys(m, "turbo hello.c\r", "Console 80x30");
        var t = Screen(m);
        Assert.Equal(new string('-', 40), t.RowText(0));
        Assert.Equal("Hopper 6502 C                Version 1.0", t.RowText(1));
        Assert.Equal("after Turbo Pascal 3.01", t.RowText(4).Substring(17));
        Assert.Equal("Console 80x30", t.RowText(7));
        Keys(m, " ", "Free: ");
        t = Screen(m);
        Show(m);
        AssertMenu(t, "hello.c", "hello.c");
        Assert.Equal("Text: 46 bytes", t.RowText(9));
        foreach (int row in new[] { 0, 2, 3, 5, 7 })     // A, W, M; Edit and Dir
        {
            Assert.True(t.RowCells(row)[0].Bold && t.RowCells(row)[0].Foreground == 3, $"row {row}: the hot key is bold yellow");
            Assert.False(t.RowCells(row)[1].Bold, $"row {row}: the rest of the word is not");
        }
        Assert.True(t.RowCells(2)[11].Bold, "the work file's name is highlighted");

        Keys(m, "Q", "$ ");
        t = Screen(m);
        Assert.Equal("> Q", t.RowText(12));
        Assert.Equal("/c $", t.RowText(13));
        Assert.True(Exists(m, "/.turbo"), "the state is kept for next time");
    }

    [Fact]
    public void TurboAloneTakesUpWhereItLeftOff()
    {
        var m = Started();
        Keys(m, "Q", "$ ");
        Keys(m, "turbo\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        AssertMenu(Screen(m), "hello.c", "hello.c");
    }

    [Fact]
    public void OtherKeysAreNotCommands()
    {
        var m = Started();
        Keys(m, "Z", "Not a command.");
        var t = Screen(m);
        Assert.Equal("> Z", t.RowText(12));
        Assert.Equal("Not a command.", t.RowText(14));
        Keys(m, "d", "Directory of ");             // either case
        t = Screen(m);
        Show(m);
        Assert.Equal("Directory of /c", t.RowText(14));
        Assert.Contains("hello.c", t.RowText(15));
        Assert.Contains("bad.c", t.RowText(15));
    }

    [Fact]
    public void WorkAndMainFiles()
    {
        var m = Started();
        Keys(m, "W", "Work file: ");
        Keys(m, "bad.c\r", "Free: ");
        Keys(m, "M", "Main file: ");
        Keys(m, "\r", "Free: ");                   // an empty answer clears it
        AssertMenu(Screen(m), "bad.c", "");
        Keys(m, "M", "Main file: ");
        Keys(m, "x\x1B", "Free: ");                // Escape changes nothing
        AssertMenu(Screen(m), "bad.c", "");
    }

    [Fact]
    public void ActiveDirectory()
    {
        var m = Started();
        Keys(m, "A", "Active directory: ");
        Keys(m, "/nosuch\r", "No such directory.");
        Assert.Equal("Active directory: /c", Screen(m).RowText(0));    // unchanged
        Keys(m, "A", "Active directory: ");
        Keys(m, "\r", "Free: ");                         // an empty answer changes nothing
        Assert.Equal("Active directory: /c", Screen(m).RowText(0));
        Keys(m, "A", "Active directory: ");
        Keys(m, "..\r", "Free: ");                       // relative to the present one
        Assert.Equal("Active directory: /", Screen(m).RowText(0));
        Keys(m, "Q", "$ ");
        Assert.Equal("/ $", Screen(m).RowText(13));      // the shell is there too
    }

    [Fact]
    public void EditAndComeBack()
    {
        var m = Started();
        Keys(m, "E", "File loaded.");
        Assert.Equal("void main() {", Screen(m).RowText(0));
        Keys(m, "//", "/");                        // types at the top
        Keys(m, "\x0B" + "D", "Free: ");          // Ctrl+K D: saves and exits
        var t = Screen(m);
        Show(m);
        AssertMenu(t, "hello.c", "hello.c");
        Assert.Equal("Text: 48 bytes", t.RowText(9));
        Assert.StartsWith("//void main()", Encoding.ASCII.GetString(m.Disk.Read("c/hello.c")));
    }

    /// <summary>E opens every file in edit, a Hopper Assembly file (.asm) as a .c.</summary>
    [Fact]
    public void EditsAnAsmFileInEdit()
    {
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), null, disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("bin/turbo", Builds.Applet("Turbo/turbo.asm").Image, true);
        }, ("c/u.asm", "unit U\n{\n}\n"));
        Keys(m, "turbo hello.c\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "W", "Work file: ");
        Keys(m, "u.asm\r", "Free: ");
        Keys(m, "E", "File loaded.");
        Assert.Equal("unit U", Screen(m).RowText(0));
        Keys(m, "\x0B" + "Q", "Free: ");
        AssertMenu(Screen(m), "u.asm", "hello.c");
    }

    /// <summary>A line wider than the screen does not wrap: the lines under it stay on their own rows,
    /// so the cursor sits on the line it edits, and the view scrolls sideways to follow the cursor
    /// along the long line (blink.c's code under a first line of 110 characters: the samples
    /// themselves fit the console).</summary>
    [Fact]
    public void ALongLineScrollsSidewaysAndDoesNotPushTheLinesBelowDown()
    {
        string code = File.ReadAllText(TestPaths.Repo("Applets/C/Samples/blink.c")).Replace("\r", "");
        string blink = "// Blink the LED on pin 0: one second on, one second off, as VM/Samples/Blink.vma and Benchmarks/Blink.asm do.\n"
            + "// Any key, Ctrl+C or the NMI button stops it.\n" + code[code.IndexOf("const ", StringComparison.Ordinal)..];
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), null, disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("bin/turbo", Builds.Applet("Turbo/turbo.asm").Image, true);
        }, ("c/blink.c", blink));
        var lines = blink.Split('\n');
        Assert.True(lines[0].Length > 80);

        Keys(m, "turbo blink.c\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "E", "File loaded.");
        AssertView(m, lines, 0, 0, 0);
        Keys(m, "\x1B[B\x1B[B\x1B[B", Shown);          // down three lines
        AssertView(m, lines, 0, 3, 0);

        Keys(m, "\x1B[A\x1B[A\x1B[A\x1B[F", Shown);   // up to the long line, End
        int left = lines[0].Length - 59;
        AssertView(m, lines, left, 0, 59);
        Keys(m, "\x1B[B", Shown);                         // down: the cursor keeps to the shorter line
        AssertView(m, lines, 0, 1, lines[1].Length);
        Keys(m, "\x1B[A\x1B[H", Shown);                  // back up, Home
        AssertView(m, lines, 0, 0, 0);

        Keys(m, "\x0BQ", "Free: ");
        Keys(m, "Q", "$ ");
        Keys(m, "edit blink.c\r", "File loaded.");      // the same straight from the shell
        AssertView(m, lines, 0, 0, 0);
    }

    private const string Shown = "\x1B[?25h";     // edit shows the cursor again after each key

    /// <summary>The text rows show each line from column <paramref name="left"/>, cut at the screen's
    /// width, and the terminal's cursor is at (row, col).</summary>
    private void AssertView(BiosMachine m, string[] lines, int left, int row, int col)
    {
        var t = Screen(m);
        Show(m);
        for (int r = 0; r < lines.Length - 1; r++)
        {
            string shown = lines[r].Length > left ? lines[r][left..] : "";
            if (shown.Length > 80) shown = shown[..80];
            Assert.Equal(shown.TrimEnd(), t.RowText(r));
        }
        Assert.Equal((row, col), (t.CursorRow, t.CursorCol));
    }

    /// <summary>With no work file, E edits the main file; the work file stays unset. With neither, E says so.</summary>
    [Fact]
    public void EditsTheMainFileWhenNoWorkFileIsSet()
    {
        var m = Started();
        Keys(m, "W", "Work file: ");
        Keys(m, "\r", "Free: ");                        // clears the work file
        AssertMenu(Screen(m), "", "hello.c");
        Keys(m, "E", "File loaded.");
        Assert.Equal("void main() {", Screen(m).RowText(0));
        Keys(m, "\x0BQ", "Free: ");
        AssertMenu(Screen(m), "", "hello.c");           // still no work file

        Keys(m, "M", "Main file: ");
        Keys(m, "\r", "Free: ");
        Keys(m, "E", "No work file.");
        Assert.Equal("No work file.", Screen(m).RowText(14));
    }

    [Fact]
    public void CompileShowsTheReport()
    {
        var m = Started();
        Keys(m, "C", "Code:  ");
        var t = Screen(m);
        Show(m);
        AssertMenu(t, "hello.c", "hello.c");
        Assert.Equal("> C", t.RowText(12));
        Assert.Equal("Compiling --> hello", t.RowText(14));
        int length = m.Disk.Read("c/hello").Length;
        Assert.Equal($"Code:  {length} bytes (0B00-{0x0B00 + length - 1:X4})", t.RowText(17));
        Assert.False(Exists(m, "/.turbo.err"), "turbo removes the error file");
    }

    /// <summary>A compile that fails without an error line says so, with the exit status the shell left.</summary>
    [Fact]
    public void AFailureWithoutAnErrorLineShowsTheExitStatus()
    {
        var m = PascalMachine();                         // no cc in /bin: the shell cannot run it
        Keys(m, "turbo bad.c\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "C", "Compilation failed.");
        var t = Screen(m);
        Show(m);
        Assert.Matches(@"^Compilation failed\. Exit status 0x[0-9A-F]{2}$", t.RowText(14));
        Assert.DoesNotContain("Exit status 0x00", t.RowText(14));
    }

    /// <summary>Ctrl+C while the program runs comes back to turbo: its line back starts with '!', which a break keeps.</summary>
    [Fact]
    public void CtrlCInTheProgramComesBackToTurbo()
    {
        var m = Started("loop.c");
        Keys(m, "C", "Code:  ");
        m.Mark();
        m.Type("R");
        m.Run(30_000_000);                              // the program is running
        Assert.DoesNotContain("done", m.Output.Substring(m.Output.LastIndexOf("Code:  ")));
        m.Type("\x03");
        m.WaitFor("-- press a key --", 4_000_000_000);  // turbo, not the shell
        Settle(m);
        Assert.DoesNotContain("$ ", Screen(m).ScreenText());
        Keys(m, " ", "Free: ");
        AssertMenu(Screen(m), "loop.c", "loop.c");
    }

    /// <summary>Ctrl+C stops a program in an endless loop (cbreak, its break handler) and turbo comes back.</summary>
    [Fact]
    public void CtrlCStopsAnEndlessProgramAndComesBackToTurbo()
    {
        var m = Started("forever.c");
        Keys(m, "C", "Code:  ");
        m.Mark();
        m.Type("R");
        m.WaitFor("go", 100_000_000);
        m.Run(30_000_000);                              // the program is running
        m.Type("\x03");
        m.WaitFor("-- press a key --", 200_000_000);    // at once: turbo, not the shell
        Settle(m);
        Assert.DoesNotContain("$ ", Screen(m).ScreenText());
        Keys(m, " ", "Free: ");
        AssertMenu(Screen(m), "forever.c", "forever.c");
    }

    [Fact]
    public void RunCompilesFirstThenRuns()
    {
        var m = Started();
        Keys(m, "R", "-- press a key --");
        var t = Screen(m);
        Show(m);
        Assert.Contains("Hello World!", t.ScreenText());
        Assert.DoesNotContain("$ hello", t.ScreenText());          // quiet: the program's own output only
        Assert.Contains("Compiling hello.c", m.Output);       // cc's own line (the chained lines are quiet)
        Keys(m, " ", "Free: ");
        AssertMenu(Screen(m), "hello.c", "hello.c");

        int before = m.Output.Length;
        Keys(m, "R", "-- press a key --");          // built: runs without compiling
        Assert.Contains("Hello World!", Screen(m).ScreenText());
        Assert.DoesNotContain("Compiling hello.c", m.Output.Substring(before));
    }

    [Fact]
    public void ACompileErrorOpensEditOnItsLine()
    {
        var m = Started("bad.c");
        Keys(m, "C", "Press <ESC>");
        var t = Screen(m);
        Show(m);
        Assert.Equal("bad.c(3): Error: 0x09 Press <ESC>", t.RowText(14));
        Assert.Equal(1, t.RowCells(14)[0].Foreground);  // red
        Assert.False(Exists(m, "/c/bad"));

        Keys(m, "\x1B", "File loaded.");
        t = Screen(m);
        Show(m);
        Assert.Equal("    x = ;", t.RowText(2));
        Assert.Equal(2, t.CursorRow);                   // on line 3
        Keys(m, "\x0BQ", "Free: ");                    // back without saving
        t = Screen(m);
        AssertMenu(t, "bad.c", "bad.c");
        Assert.Equal("bad.c(3): Error: 0x09", t.RowText(14));   // until a command paints over it
    }

    // ---- Pascal: pas for a .pas source ----

    private const string BadPascal = "program Bad;\nbegin\n  WriteLn(1);\n  Foo := 2\nend.\n";

    private const string LoopPascal = "program Loop;\nvar i, j : integer;\nbegin\n  for i := 1 to 4000 do\n  begin\n    j := 0;\n    while j < 1000 do j := j + 1\n  end;\n  WriteLn('done')\nend.\n";

    /// <summary>Hopper is built in the IDE: turbo takes a .hs no more than any other file it does not compile.</summary>
    [Fact]
    public void AHopperSourceIsNotTurbos()
    {
        var m = Machine();
        m.Disk.Write("c/hi.hs", Encoding.ASCII.GetBytes("program Hi\n{\n    Hopper() { }\n}\n"), false);
        Keys(m, "turbo hi.hs\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "C", "file.");
        Show(m);
        Assert.Contains("Not a .c or .pas file.", Screen(m).ScreenText());
    }

    /// <summary>pas, asm, edit and turbo in /bin (no cc), the Pascal samples, bad.pas (an error on line 4) and bad.c in /usr/src/pas, the current folder.</summary>
    private static BiosMachine PascalMachine()
    {
        var m = PasTests.Board(disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("bin/turbo", Builds.Applet("Turbo/turbo.asm").Image, true);
        }, ("usr/src/pas/bad.pas", BadPascal), ("usr/src/pas/bad.c", Bad), ("usr/src/pas/loop.pas", LoopPascal));
        m.Command("cd /usr/src/pas");
        return m;
    }

    [Fact]
    public void PascalSignsOnAsPascalCompilesAndRuns()
    {
        var m = PascalMachine();
        Keys(m, "turbo fibo.pas\r", "Console 80x30");
        Assert.Equal("Hopper 6502 Pascal           Version 1.0", Screen(m).RowText(1));
        Keys(m, " ", "Free: ");
        var t = Screen(m);
        Assert.Equal("Active directory: /usr/src/pas", t.RowText(0));
        Assert.Equal("Work file: fibo.pas", t.RowText(2));

        Keys(m, "C", "Code:  ");
        t = Screen(m);
        Show(m);
        Assert.Equal("Compiling --> fibo", t.RowText(14));
        int length = m.Disk.Read("usr/src/pas/fibo").Length;
        Assert.Equal($"Code:  {length} bytes (0B00-{0x0B00 + length - 1:X4})", t.RowText(17));

        Keys(m, "R", "-- press a key --");          // built: runs it
        t = Screen(m);
        Show(m);
        Assert.Contains("Fibo (16) = 987", t.ScreenText());
    }

    [Fact]
    public void APascalErrorOpensEditOnItsLine()
    {
        var m = PascalMachine();
        Keys(m, "turbo bad.pas\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "R", "Press <ESC>");                // R compiles first; the error stops it
        var t = Screen(m);
        Show(m);
        Assert.Equal("bad.pas(4): unknown name: FOO Press <ESC>", t.RowText(14));
        Assert.Equal(1, t.RowCells(14)[0].Foreground);  // red
        Assert.False(Exists(m, "/usr/src/pas/bad"));

        Keys(m, "\x1B", "File loaded.");
        t = Screen(m);
        Assert.Equal("  Foo := 2", t.RowText(3));
        Assert.Equal(3, t.CursorRow);                   // on line 4
        Keys(m, "\x0BQ", "Free: ");
        Assert.Equal("bad.pas(4): unknown name: FOO", Screen(m).RowText(14));
    }

    /// <summary>
    /// A file ending in ^Z (0x1A, CP/M's and Turbo Pascal's end-of-file mark): pas stops there,
    /// and edit takes it as the end of the text, so nothing shows under the last line. The error
    /// on sieve's last line puts that line on the row where "VAR" was drawn first, which an
    /// undrawn ^Z once left as a stray "V"; help on and off again left a "C" there the same way.
    /// </summary>
    [Fact]
    public void ACtrlZAtTheEndShowsNothingInEdit()
    {
        string sieve = System.IO.File.ReadAllText(TestPaths.Repo("Applets/Pascal/Samples/SIEVE.PAS")).Replace("\r", "")
            .Replace("WRITELN(count", "RITELN(count") + "\x1A";
        var m = PasTests.Board(disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("bin/turbo", Builds.Applet("Turbo/turbo.asm").Image, true);
        }, ("usr/src/pas/eof.pas", sieve));
        m.Command("cd /usr/src/pas");
        Keys(m, "turbo eof.pas\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "C", "Press <ESC>");
        Assert.Equal("eof.pas(39): unknown name: RITELN Press <ESC>", Screen(m).RowText(14));
        Keys(m, "\x1B", "File loaded.");
        var t = Screen(m);
        Show(m);
        Assert.Equal("RITELN(count,' primes')", t.RowText(14));
        Assert.Equal("END.", t.RowText(15));
        Assert.Equal("", t.RowText(16));                // no stray "V"
        Assert.EndsWith("Ln:39/41  Ch:1", t.RowText(29)); // as for the file without its ^Z
        string before = t.ScreenText();
        m.Type("\x1F");                                 // help (Ctrl+?) on, then off again
        Settle(m);
        Assert.NotEqual(before, Screen(m).ScreenText());
        m.Type("\x1B");
        Settle(m);
        t = Screen(m);
        Show(m);
        Assert.Equal(before, t.ScreenText());           // nothing left behind (once a stray "C")
        Assert.Equal("", t.RowText(16));
        Keys(m, "\x0BQ", "Free: ");
    }

    /// <summary>
    /// edit sends no byte of the text to the terminal as a control or with bit 7 set: a tab is a
    /// space (one cell, as a column is a byte), any other control byte, DEL or a byte over 0x7F
    /// is a '?', so none can leave what was drawn there before.
    /// </summary>
    [Fact]
    public void EditDrawsControlBytesAsCells()
    {
        var m = PasTests.Board(disk =>
        {
            disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
            disk.Write("usr/src/pas/ctl.txt", new byte[] { (byte)'a', 0x09, (byte)'b', 0x01, (byte)'c', 0x7F, (byte)'d', 0xC1, (byte)'e', 0x0A, (byte)'f', 0x0A }, false);
        });
        Keys(m, "edit /usr/src/pas/ctl.txt\r", "File loaded.");
        var t = Screen(m);
        Show(m);
        Assert.Equal("a b?c?d?e", t.RowText(0));
        Assert.Equal("f", t.RowText(1));
        string sent = m.Output.Substring(m.Output.LastIndexOf("a b", StringComparison.Ordinal), 9);
        Assert.Equal("a b?c?d?e", sent);                // drawn, not sent raw
        Keys(m, "\x0BQ", "$ ");
    }

    /// <summary>Ctrl+C in a Pascal program comes back to turbo, as in a C one.</summary>
    [Fact]
    public void CtrlCInAPascalProgramComesBackToTurbo()
    {
        var m = PascalMachine();
        Keys(m, "turbo loop.pas\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "C", "Code:  ");
        m.Mark();
        m.Type("R");
        m.Run(30_000_000);                              // the program is running
        Assert.DoesNotContain("done", m.Output.Substring(m.Output.LastIndexOf("Code:  ")));
        m.Type("\x03");
        m.WaitFor("-- press a key --", 4_000_000_000);  // turbo, not the shell
        Settle(m);
        Assert.DoesNotContain("$ ", Screen(m).ScreenText());
        Keys(m, " ", "Free: ");
        Assert.Equal("Work file: loop.pas", Screen(m).RowText(2));
    }

    [Fact]
    public void OtherExtensionsAreNotCompiled()
    {
        var m = PascalMachine();
        Keys(m, "turbo crunch.asm\r", "Console 80x30");
        Keys(m, " ", "Free: ");
        Keys(m, "C", "Not a .c or .pas file.");
        Assert.Equal("Not a .c or .pas file.", Screen(m).RowText(14));
    }
}

using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Input;

namespace Hopper6502.IdeTests;

public class TerminalModelTests
{
    [Fact]
    public void PrintsAndLineFeedReturnsTheCarriage()
    {
        var t = new TerminalModel();
        t.Feed("HOPPER BIOS\nMEMORY\n> ");
        Assert.Equal("HOPPER BIOS", t.RowText(0));
        Assert.Equal("MEMORY", t.RowText(1));
        Assert.Equal(">", t.RowText(2));
        Assert.Equal((2, 2), (t.CursorRow, t.CursorCol));
    }

    /// <summary>An APC string (ESC _ ... ESC \), hvmd's frame for the debugger, shows nothing, as on a VT100.</summary>
    [Fact]
    public void AnApcStringShowsNothing()
    {
        var t = new TerminalModel();
        t.Feed("9\n\x1B_stop 000E\x1B\\done\n\x1B_end\x1B\\/ $ ");
        Assert.Equal("9", t.RowText(0));
        Assert.Equal("done", t.RowText(1));
        Assert.Equal("/ $", t.RowText(2));
    }

    [Fact]
    public void KnowsWhenTheBiosWaitsAtItsPrompt()
    {
        var t = new TerminalModel();
        t.Feed("system ready\n/ $ ");
        Assert.True(t.AtPrompt());
        t.Feed("ls");                       // a command half typed
        Assert.False(t.AtPrompt());
        t.Feed("\b \b\b \b");             // rubbed out again, as the BIOS echoes backspace
        Assert.True(t.AtPrompt());
        t.Feed("EDIT\nLn:1 > ");           // a program's own output, ending in "> "
        Assert.False(t.AtPrompt());
    }

    [Fact]
    public void CarriageReturnAndBackspace()
    {
        var t = new TerminalModel();
        t.Feed("ABCD\rX\b\bZ");
        Assert.Equal("ZBCD", t.RowText(0));
    }

    [Fact]
    public void WrapsAtTheEdgeAndScrollsAtTheBottom()
    {
        var t = new TerminalModel(10, 3);
        t.Feed("0123456789AB");
        Assert.Equal("0123456789", t.RowText(0));
        Assert.Equal("AB", t.RowText(1));
        t.Feed("\nline3\nline4");
        Assert.Equal("AB", t.RowText(0));
        Assert.Equal("line3", t.RowText(1));
        Assert.Equal("line4", t.RowText(2));
    }

    [Fact]
    public void TheEightyFirstCharacterWaitsToWrap()
    {
        var t = new TerminalModel(10, 3);
        t.Feed("0123456789");
        Assert.Equal(0, t.CursorRow);
        t.Feed("\r");
        Assert.Equal((0, 0), (t.CursorRow, t.CursorCol));
    }

    [Fact]
    public void CursorPositioning()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[5;10HX");
        Assert.Equal('X', t[4, 9].Char);
        t.Feed("\x1B[H");
        Assert.Equal((0, 0), (t.CursorRow, t.CursorCol));
        t.Feed("\x1B[3B\x1B[4C\x1B[A\x1B[2D");
        Assert.Equal((2, 2), (t.CursorRow, t.CursorCol));
        t.Feed("\x1B[99;99H");
        Assert.Equal((29, 79), (t.CursorRow, t.CursorCol));
        t.Feed("\x1B[12G\x1B[7d");
        Assert.Equal((6, 11), (t.CursorRow, t.CursorCol));
    }

    [Fact]
    public void Erasing()
    {
        var t = new TerminalModel(10, 3);
        t.Feed("AAAAAAAAAA\nBBBBBBBBBB\nCCCCCCCCCC");
        t.Feed("\x1B[2;5H\x1B[K");
        Assert.Equal("BBBB", t.RowText(1));
        t.Feed("\x1B[1K");
        Assert.Equal("", t.RowText(1));
        t.Feed("\x1B[1;3H\x1B[J");
        Assert.Equal("AA", t.RowText(0));
        Assert.Equal("", t.RowText(2));
        t.Feed("XYZ\x1B[2J");
        Assert.Equal("", t.ScreenText());
    }

    [Fact]
    public void BiosClearScreen()
    {
        var t = new TerminalModel();
        t.Feed("junk\njunk\x1B[H\x1B[JHOPPER BIOS");
        Assert.Equal("HOPPER BIOS", t.ScreenText());
    }

    [Fact]
    public void ColoursBoldAndInverse()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[0;32;40mG\x1B[1;31mR\x1B[7mI\x1B[27;22mN\x1B[0mD\x1B[94;103mB");
        Assert.Equal((2, 0), (t[0, 0].Foreground, t[0, 0].Background));
        Assert.True(t[0, 1].Bold);
        Assert.Equal(1, t[0, 1].Foreground);
        Assert.True(t[0, 2].Inverse);
        Assert.Equal((0, 1), t[0, 2].Colours);
        Assert.False(t[0, 3].Inverse);
        Assert.False(t[0, 3].Bold);
        Assert.Equal((TerminalModel.DefaultForeground, TerminalModel.DefaultBackground), (t[0, 4].Foreground, t[0, 4].Background));
        Assert.Equal((12, 11), (t[0, 5].Foreground, t[0, 5].Background));
    }

    [Fact]
    public void CursorVisibilitySaveAndRestore()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[?25l");
        Assert.False(t.CursorVisible);
        t.Feed("\x1B[?25h");
        Assert.True(t.CursorVisible);
        t.Feed("\x1B[3;4H\x1B[s\x1B[10;10H\x1B[u");
        Assert.Equal((2, 3), (t.CursorRow, t.CursorCol));
        t.Feed("\x1B[5;5H\x1B" + "7\x1B[1;1H\x1B" + "8");
        Assert.Equal((4, 4), (t.CursorRow, t.CursorCol));
    }

    [Fact]
    public void AnswersTheCursorPositionReport()
    {
        var t = new TerminalModel();
        string? reply = null;
        t.Reply += r => reply = r;
        t.Feed("\x1B[999;999H\x1B[6n");
        Assert.Equal("\x1B[30;80R", reply);
    }

    [Fact]
    public void ControlsAndUnknownSequencesDrawNothing()
    {
        var t = new TerminalModel();
        t.Feed("A\x11\x13\x07\x1B[5zB\x1B(B");
        Assert.Equal("ABB", t.RowText(0)); // ESC ( is not handled: the B after it prints
    }

    [Fact]
    public void VersionGoesUpWithEachChange()
    {
        var t = new TerminalModel();
        long v = t.Version;
        t.Feed("x");
        Assert.True(t.Version > v);
    }

    [Fact]
    public void KeysAndPaste()
    {
        Assert.Equal("\x1B[A", TerminalModel.KeySequence(TerminalKey.Up));
        Assert.Equal("\x1B[3~", TerminalModel.KeySequence(TerminalKey.Delete));
        Assert.Equal("\x1B[11~", TerminalModel.KeySequence(TerminalKey.F1));
        Assert.Equal("\r", TerminalModel.KeySequence(TerminalKey.Enter));
        Assert.Equal((byte)0x03, TerminalModel.ControlByte('c'));
        Assert.Null(TerminalModel.ControlByte('1'));
        Assert.Equal((byte)0x1F, TerminalModel.ControlPunctuation('/'));   // Ctrl+/ = Ctrl+?: EDIT's help
        Assert.Equal((byte)0x1B, TerminalModel.ControlPunctuation('['));
        Assert.Equal((byte)0x1C, TerminalModel.ControlPunctuation('\\'));
        Assert.Equal((byte)0x1D, TerminalModel.ControlPunctuation(']'));
        Assert.Equal((byte)0x1E, TerminalModel.ControlPunctuation('6'));
        Assert.Equal((byte)0x00, TerminalModel.ControlPunctuation('2'));
        Assert.Null(TerminalModel.ControlPunctuation('a'));
        Assert.Equal("DIR\rMEM\r\tX"u8.ToArray(), TerminalModel.PasteBytes("DIR\r\nMEM\n\tX\u00e9"));
    }

    [Fact]
    public void SelectionText()
    {
        var t = new TerminalModel(10, 3);
        t.Feed("ABCDEFGHIJ\nKLMNO");
        Assert.Equal("HIJ" + Environment.NewLine + "KL", t.Text(0, 7, 1, 1));
        Assert.Equal("HIJ" + Environment.NewLine + "KL", t.Text(1, 1, 0, 7));
    }
}

public class TerminalScrollbackTests
{
    [Fact]
    public void LinesScrolledOffTheTopAreKept()
    {
        var t = new TerminalModel(10, 3);
        t.Feed("one\ntwo\nthree\nfour\nfive");
        Assert.Equal(new[] { "one", "two" }, t.Scrollback.Select(TerminalModel.TextOf));
        Assert.Equal("three", t.RowText(0));
        t.Clear();
        Assert.Empty(t.Scrollback);
    }

    [Fact]
    public void ScrollbackIsLimited()
    {
        var t = new TerminalModel(10, 3);
        for (int i = 0; i < TerminalModel.ScrollbackLimit + 50; i++) t.Feed($"{i}\n");
        Assert.Equal(TerminalModel.ScrollbackLimit, t.Scrollback.Count);
        Assert.Equal("48", TerminalModel.TextOf(t.Scrollback[0]));
    }

    [Avalonia.Headless.XUnit.AvaloniaFact]
    public void TheViewScrollsBackAndCopiesWhatItShows()
    {
        var view = new TerminalView { Model = new TerminalModel(10, 3) };
        view.Model.Feed("one\ntwo\nthree\nfour\nfive");
        view.ScrollOffset = 2;
        Assert.Equal(string.Join(Environment.NewLine, "one", "two", "three"), view.SelectedText);
        view.ScrollOffset = 99;
        Assert.Equal(2, view.ScrollOffset);
        view.ScrollOffset = 0;
        Assert.Equal(string.Join(Environment.NewLine, "three", "four", "five"), view.SelectedText);
    }

    [Avalonia.Headless.XUnit.AvaloniaFact]
    public void ARightClickCopiesAndClearsTheSelectionOrPastesWhenThereIsNone()
    {
        var view = new TerminalView { Model = new TerminalModel(10, 3) };
        view.Model.Feed("hello");
        var window = new Window { Content = view, Width = 800, Height = 500 };
        window.Show();
        var asked = new List<string>();
        view.CopyRequested += () => asked.Add("copy " + view.SelectedText);
        view.PasteRequested += () => asked.Add("paste");
        Point Cell(int col) => new(4 + (col + 0.5) * view.CellWidth, 4 + 0.5 * view.CellHeight);

        window.MouseDown(Cell(1), MouseButton.Left);
        window.MouseMove(Cell(3), RawInputModifiers.LeftMouseButton);
        window.MouseUp(Cell(3), MouseButton.Left);
        Assert.True(view.HasSelection);

        window.MouseDown(Cell(2), MouseButton.Right);
        window.MouseUp(Cell(2), MouseButton.Right);
        Assert.Equal(new[] { "copy ell" }, asked);
        Assert.False(view.HasSelection);

        window.MouseDown(Cell(2), MouseButton.Right);
        window.MouseUp(Cell(2), MouseButton.Right);
        Assert.Equal(new[] { "copy ell", "paste" }, asked);
    }

    private static TerminalModel Lines(params string[] rows)
    {
        var t = new TerminalModel(10, 4);
        t.Feed(string.Join("\r\n", rows));
        return t;
    }

    [Fact]
    public void InsertLinesPushesRowsDownAndHomesTheLine()
    {
        var t = Lines("A", "B", "C", "D");
        t.Feed("\x1B[2;3H\x1B[41m\x1B[2L");
        Assert.Equal("A\n\n\nB", t.ScreenText());
        Assert.Equal((1, 0), (t.CursorRow, t.CursorCol));
        Assert.Equal(TerminalModel.DefaultBackground, t[1, 0].Background);
        t.Feed("\x1B[9L");                    // more than are left: everything from the cursor is blanked
        Assert.Equal("A", t.ScreenText());
    }

    [Fact]
    public void DeleteLinesPullsRowsUpAndBlanksTheBottom()
    {
        var t = Lines("A", "B", "C", "D");
        t.Feed("\x1B[2;5H\x1B[M");
        Assert.Equal("A\nC\nD", t.ScreenText());
        Assert.Equal((1, 0), (t.CursorRow, t.CursorCol));
        Assert.Equal(' ', t[3, 0].Char);
        t.Feed("\x1B[1;1H\x1B[2M");
        Assert.Equal("D", t.ScreenText());
    }

    [Fact]
    public void InsertAndDeleteCharactersShiftTheRestOfTheRow()
    {
        var t = Lines("0123456789");
        t.Feed("\x1B[1;3H\x1B[44m\x1B[2@");
        Assert.Equal("01  234567", t.RowText(0));
        Assert.Equal((0, 2), (t.CursorRow, t.CursorCol));
        Assert.Equal(TerminalModel.DefaultBackground, t[0, 2].Background);
        t.Feed("\x1B[3P");
        Assert.Equal("0134567", t.RowText(0));
        Assert.Equal((0, 2), (t.CursorRow, t.CursorCol));
        Assert.Equal(TerminalModel.DefaultBackground, t[0, 9].Background);
        t.Feed("\x1B[P");
        Assert.Equal("014567", t.RowText(0));
    }

    [Fact]
    public void ExtendedColoursAreConsumedWhole()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[48;5;7mA");               // 7 is the colour, not inverse
        Assert.False(t[0, 0].Inverse);
        Assert.Equal(7, t[0, 0].Background);
        t.Feed("\x1B[0;38;5;12mB");
        Assert.Equal(12, t[0, 1].Foreground);
        t.Feed("\x1B[0;48;5;200;4mC");         // out of range: no effect, but the 4 still underlines
        Assert.Equal(TerminalModel.DefaultBackground, t[0, 2].Background);
        Assert.True(t[0, 2].Underline);
        t.Feed("\x1B[0;38;2;1;7;4;1mD");       // true colour: r;g;b consumed, then bold
        Assert.Equal(TerminalModel.DefaultForeground, t[0, 3].Foreground);
        Assert.False(t[0, 3].Inverse);
        Assert.False(t[0, 3].Underline);
        Assert.True(t[0, 3].Bold);
    }

    [Fact]
    public void MouseIsReportedOnlyWhenTheProgramAsks()
    {
        var t = new TerminalModel();
        Assert.Null(t.MouseReport(0, 3, 4));
        t.Feed("\x1B[?1000h\x1B[?1006h");
        Assert.Equal(TerminalModel.MouseMode.Clicks, t.Mouse);
        Assert.Equal("\x1B[<0;5;4M", t.MouseReport(0, 3, 4));
        Assert.Equal("\x1B[<0;5;4m", t.MouseReport(0, 3, 4, release: true));
        Assert.Equal("\x1B[<64;1;1M", t.MouseReport(64, 0, 0));
        Assert.Null(t.MouseReport(65, 0, 0, release: true));
        Assert.Null(t.MouseReport(0, 5, 6, motion: true));    // drags only with 1002
        t.Feed("\x1B[?1002h");
        Assert.Equal("\x1B[<32;7;6M", t.MouseReport(0, 5, 6, motion: true));
        t.Feed("\x1B[?1006l");                               // xterm's original encoding
        Assert.Equal("\x1B[M !!", t.MouseReport(0, 0, 0));
        Assert.Equal("\x1B[M#!!", t.MouseReport(0, 0, 0, release: true));
        t.Feed("\x1B[?1002;1006l");
        Assert.Equal(TerminalModel.MouseMode.Off, t.Mouse);
        Assert.False(t.SgrMouse);
        Assert.Null(t.MouseReport(0, 0, 0));
        t.Feed("\x1B[?1000h");
        t.Clear();                                             // a new session: no mouse
        Assert.Equal(TerminalModel.MouseMode.Off, t.Mouse);
    }
}

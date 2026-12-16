using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Input;
using Avalonia.Media;

namespace Hopper6502.IdeTests;

/// <summary>
/// The Reggie terminal's protocol (TTLSim's `Reggie16_Console.md` §4.5, version 7): the DA answer,
/// the modes, Hopper's colours, pairs and glyphs in the model, and the encoders' bytes, held to
/// the values TTLSim's TerminalKeysTests hold Reggie Terminal to.
/// </summary>
public class ReggieTerminalTests
{
    private static TerminalModel Extended()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[?82h");
        return t;
    }

    [Fact]
    public void AnswersDaAsTheReggieTerminal()
    {
        var t = new TerminalModel();
        var replies = new List<string>();
        t.Reply += replies.Add;
        t.Feed("\x1B[c\x1B[0c\x1B[?1c");
        Assert.Equal(new[] { "\x1B[?1;2;82;7c", "\x1B[?1;2;82;7c" }, replies);
    }

    [Fact]
    public void ModesTurnOnAndOffAsSection45Says()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[?84h\x1B[?85h");
        Assert.False(t.SendsReleases);              // only with the extensions on
        t.Feed("\x1B[?82h");
        Assert.True(t.Extended);
        Assert.False(t.KeyUps);                     // turning the extensions on turns releases and moves off
        t.Feed("\x1B[?84h\x1B[?85h\x1B[?83h");
        Assert.True(t.SendsReleases && t.SendsMoves && t.BreakForInterrupt);
        t.Feed("\x1B[?82l");
        Assert.False(t.Extended || t.KeyUps || t.Moves);
        Assert.True(t.BreakForInterrupt);           // apart from mode 82
        t.Feed("\u001Bc");                            // RIS
        Assert.False(t.BreakForInterrupt);
    }

    [Fact]
    public void TheBiosBannerTurnsEveryModeOff()
    {
        var t = Extended();
        t.Feed("\x1B[?83h\x1B[?84h");
        t.Feed("\r\nsystem ready 1.7\n");
        Assert.False(t.Extended || t.BreakForInterrupt || t.KeyUps);
    }

    [Fact]
    public void HoppersColoursGoOnTheCellsWrittenAfter()
    {
        var t = Extended();
        t.Feed("\x1B[=4095;6mA\x1B[=3840mB\x1B[0mC");
        Assert.Equal(TerminalCell.RgbSet | 0xFFF, t[0, 0].ForeRgb);
        Assert.Equal(TerminalCell.RgbSet | 0x006, t[0, 0].BackRgb);
        Assert.Equal(TerminalCell.RgbSet | 0xF00, t[0, 1].ForeRgb);
        Assert.Equal(TerminalCell.RgbSet | 0x006, t[0, 1].BackRgb);   // the short form keeps the background
        Assert.Equal(0, t[0, 2].ForeRgb);                              // SGR 0: the terminal's own colours
        Assert.Equal(0x70FF70, TerminalColours.FromHopper(0x7F7));
        Assert.Equal(0xFF0000, TerminalColours.Of(t[0, 1], Phosphor.Green).Fore);
    }

    [Fact]
    public void ColoursAndPairsNeedTheExtensions()
    {
        var t = new TerminalModel();
        t.Feed("\x1B[=4095;6mA\x80");
        Assert.Equal(0, t[0, 0].ForeRgb);
        Assert.Equal('\x80', t[0, 1].Char);          // with them off the byte is what it was
    }

    [Fact]
    public void PairsAreKeptAndSelectedByCsiOrOneByte()
    {
        var t = Extended();
        t.Feed("\x1B[=15;3840;5mA\x1B[0mB\x1B[=5}C\x1B[0m\u0085D\u00A0E");
        Assert.Equal(TerminalCell.RgbSet | 0xF00, t[0, 0].BackRgb);
        Assert.Equal(0, t[0, 1].BackRgb);
        Assert.Equal(TerminalCell.RgbSet | 0xF00, t[0, 2].BackRgb);
        Assert.Equal('D', t[0, 3].Char);             // 0x85 selected pair 5 and drew nothing
        Assert.Equal(TerminalCell.RgbSet | 0x00F, t[0, 3].ForeRgb);
        Assert.Equal('E', t[0, 4].Char);             // 0xA0, a pair never given, leaves the colours
        Assert.Equal(TerminalCell.RgbSet | 0x00F, t[0, 4].ForeRgb);
        t.Feed("\x1B[?82l\x1B[?82h\x1B[0m\u0085F");    // turning the extensions again forgets the pairs
        Assert.Equal(0, t[0, 5].ForeRgb);
    }

    [Fact]
    public void GlyphsAreGivenForSixteenRowsAndForgottenWithTheExtensions()
    {
        var t = Extended();
        string rows = string.Join(";", Enumerable.Range(0, 16).Select(i => i * 16));
        t.Feed($"\x1B[=200;{rows}g\x1B[=201;1;2;3g");
        Assert.Equal(240, t.GlyphOf(200)![15]);
        Assert.Null(t.GlyphOf(201));                 // other than sixteen rows gives nothing
        t.Feed("\x1B[?82l");
        Assert.False(t.GlyphsGiven);
    }

    [Fact]
    public void KeysGoAsHoppersValues()
    {
        Assert.Equal("\x1B[=57347k", ReggieKeys.HopperSequence(TerminalKey.F5, TerminalModifiers.None));
        Assert.Equal("\x1B[=57859k", ReggieKeys.HopperSequence(TerminalKey.F5, TerminalModifiers.Control));
        Assert.Equal("\x1B[=27k", ReggieKeys.HopperSequence(TerminalKey.Escape, TerminalModifiers.None));
        Assert.Equal("\x1B[=13k", ReggieKeys.HopperSequence(TerminalKey.Enter, TerminalModifiers.None));
        Assert.Null(ReggieKeys.HopperSequence(TerminalKey.A, TerminalModifiers.Shift));        // typed as itself
        Assert.Equal($"\x1B[={0xE01C | 0x0200}k", ReggieKeys.HopperSequence(TerminalKey.A, TerminalModifiers.Control));
        Assert.True(ReggieKeys.SendsTyped('a', TerminalModifiers.Shift));
        Assert.False(ReggieKeys.SendsTyped('a', TerminalModifiers.Alt));
    }

    [Fact]
    public void Vt100KeysKeepTheirSequencesWithControlForWords()
    {
        Assert.Equal("\x1B[1;5C", ReggieKeys.Vt100(TerminalKey.Right, true));
        Assert.Equal("\x1B[D", ReggieKeys.Vt100(TerminalKey.Left, false));
        Assert.Equal("\x7F", ReggieKeys.Vt100(TerminalKey.Backspace, true));
        Assert.Equal("\b", ReggieKeys.Vt100(TerminalKey.Backspace, false));
    }

    [Fact]
    public void ReleasesCarryTheKeyAloneAndGoOnlyWhenAsked()
    {
        Assert.Equal("\x1B[=57460u", ReggieKeys.Release(TerminalKey.Right));
        Assert.Equal("\x1B[=97u", ReggieKeys.Release(TerminalKey.A));
        var t = Extended();
        var keys = new HeldKeys();
        keys.Press(TerminalKey.A);
        Assert.Null(keys.Release(TerminalKey.A, t));          // not asked
        t.Feed("\x1B[?84h");
        keys.Press(TerminalKey.Left);
        keys.Press(TerminalKey.Left);                         // a repeat is one press
        keys.Press(TerminalKey.Space);
        Assert.Equal("\x1B[=57451u\x1B[=32u", keys.ReleaseAll(t));
        Assert.Null(keys.ReleaseAll(t));
    }

    [Fact]
    public void TheMouseGoesAsHoppersPointerKeys()
    {
        Assert.Equal("\x1B[=57599;3;4;0;1;128p", ReggieKeys.Pointer(false, TerminalModifiers.None, 3, 4, false, true));
        Assert.Equal($"\x1B[={0xE0FD | 0x0400};0;0;1;0;128p", ReggieKeys.Pointer(true, TerminalModifiers.Shift, 0, 0, true, true));
        Assert.Equal("\x1B[=57598;1;2;0;0;129p", ReggieKeys.Wheel(1, TerminalModifiers.None, 1, 2));
        Assert.Null(ReggieKeys.Wheel(0, TerminalModifiers.None, 1, 2));
        var clicks = new ClickTracker();
        Assert.False(clicks.Press(5, 5, 1000));
        Assert.True(clicks.Press(5, 5, 1400));
        Assert.False(clicks.Press(5, 5, 1500));               // a third press starts again
    }

    [Fact]
    public void MovesArePacedAtOneEachFiftyMilliseconds()
    {
        var t = Extended();
        var moves = new PointerMoves();
        Assert.Null(moves.Moved(t, TerminalModifiers.None, 1, 1, 0));   // not asked
        t.Feed("\x1B[?85h");
        Assert.Equal("\x1B[=57596;1;1;0;0;128p", moves.Moved(t, TerminalModifiers.None, 1, 1, 0));
        Assert.Null(moves.Moved(t, TerminalModifiers.None, 2, 1, 10));  // held
        Assert.Null(moves.Moved(t, TerminalModifiers.None, 3, 1, 20));  // the newest replaces it
        Assert.Equal(30, moves.Wait(20));
        Assert.Null(moves.Due(t, 40));
        Assert.Equal("\x1B[=57596;3;1;0;0;128p", moves.Due(t, 50));
        Assert.Null(moves.Moved(t, TerminalModifiers.None, 3, 1, 200)); // the same cell sends nothing
    }

    [Avalonia.Headless.XUnit.AvaloniaFact]
    public void TheViewSendsHoppersKeysOnlyWithTheExtensionsOn()
    {
        var view = new TerminalView();
        var window = new Window { Content = view, Width = 800, Height = 500 };
        window.Show();
        view.Focus();
        var sent = new List<string>();
        view.Send += bytes => sent.Add(new string(bytes.Select(b => (char)b).ToArray()));

        window.KeyPress(Key.F5, RawInputModifiers.None, PhysicalKey.F5, null);
        window.KeyPress(Key.Left, RawInputModifiers.Control, PhysicalKey.ArrowLeft, null);
        view.Model.Feed("\x1B[?82h\x1B[?84h");
        window.KeyPress(Key.F5, RawInputModifiers.Control, PhysicalKey.F5, null);
        window.KeyPress(Key.Escape, RawInputModifiers.None, PhysicalKey.Escape, null);
        window.KeyRelease(Key.Escape, RawInputModifiers.None, PhysicalKey.Escape, null);
        Assert.Equal(new[] { "\x1B[15~", "\x1B[1;5D", "\x1B[=57859k", "\x1B[=27k", "\x1B[=27u" }, sent);

        sent.Clear();
        window.MouseDown(new Point(4 + 8.5 * CellWidth(view), 4 + 0.5 * CellHeight(view)), MouseButton.Left);
        window.MouseUp(new Point(4 + 8.5 * CellWidth(view), 4 + 0.5 * CellHeight(view)), MouseButton.Left);
        Assert.Equal(new[] { "\x1B[=57599;8;0;0;0;128p", "\x1B[=57599;8;0;1;0;128p" }, sent);
    }

    [Avalonia.Headless.XUnit.AvaloniaFact]
    public void CtrlCIsABreakWhenAsked()
    {
        var view = new TerminalView();
        var window = new Window { Content = view };
        window.Show();
        view.Focus();
        var sent = new List<byte>();
        int breaks = 0;
        view.Send += bytes => sent.AddRange(bytes);
        window.KeyPress(Key.C, RawInputModifiers.Control, PhysicalKey.C, null);
        view.BreakRequested += () => breaks++;
        view.Model.Feed("\x1B[?83h");
        window.KeyPress(Key.C, RawInputModifiers.Control, PhysicalKey.C, null);
        Assert.Equal(new byte[] { 0x03 }, sent);
        Assert.Equal(1, breaks);
    }

    [Fact]
    public void PasteGoesAsHoppersKeysWithTheExtensionsOn()
    {
        Assert.Equal("a\rb\t", Text(TerminalModel.PasteBytes("a\r\nb\t")));
        Assert.Equal("a\x1B[=13kb\x1B[=57357k", Text(TerminalModel.PasteBytes("a\nb\t", true)));
    }

    [Fact]
    public void TheCardFontIsBuiltInAndTheRasterDrawsItsDots()
    {
        var font = VideoFont.Card;
        Assert.Equal(16, font.Glyph(0x41).Length);
        Assert.All(font.Glyph(0), row => Assert.Equal(0, row));          // 0x00 is blank
        var t = new TerminalModel(2, 1);
        t.Feed("A");
        var pixels = new uint[16 * 16];
        ScreenRaster.Draw(t.RowCells, 1, 2, t.GlyphOf, font, pixels, Phosphor.Amber, (0, 1));
        uint amber = 0xFF000000u | 0xFFB000, ground = 0xFF000000u | TerminalColours.Background;
        for (int y = 0; y < 16; y++)
            for (int x = 0; x < 8; x++)
                Assert.Equal((font.Glyph(0x41)[y] & (0x80 >> x)) != 0 ? amber : ground, pixels[y * 16 + x]);
        Assert.Equal(0xFF000000u | (TerminalColours.Background ^ 0xFFFFFF), pixels[8]);   // the bar cursor, the ground inverted
        Assert.Equal(ground, pixels[10]);                                                  // two dots wide
    }

    private static string Text(byte[] bytes) => new(bytes.Select(b => (char)b).ToArray());

    private static double CellWidth(TerminalView view) => view.CellWidth;
    private static double CellHeight(TerminalView view) => view.CellHeight;
}

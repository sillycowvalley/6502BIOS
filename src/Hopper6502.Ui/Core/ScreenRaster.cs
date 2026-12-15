namespace Hopper6502;

/// <summary>The console's own foreground, for text that names no colour of its own.</summary>
public enum Phosphor
{
    /// <summary>A P1 phosphor's green, #33FF33.</summary>
    Green,

    /// <summary>A P3 phosphor's amber, #FFB000.</summary>
    Amber,

    /// <summary>A light grey, #DEDEDE.</summary>
    White,
}

/// <summary>
/// A console cell's colours as 0xRRGGBB (ported from TTLSim's `Reggie16.Core/ScreenColours.cs`):
/// the 16 SGR colours, the phosphor for the terminal's own text (white, SGR 37, and its bold),
/// Hopper's 0xRGB for cells the Reggie extensions coloured, inverse applied last.
/// </summary>
public static class TerminalColours
{
    /// <summary>The screen's background.</summary>
    public const int Background = 0x0C0C0C;

    // ANSI order: black, red, green, yellow, blue, magenta, cyan, white, then bright; 7 and 15 are the phosphor's
    private static readonly int[] Palette =
    {
        Background, 0xC50F1F, 0x33FF33, 0xC19C00, 0x0037DA, 0x881798, 0x3A96DD, -1,
        0x767676, 0xE74856, 0xAAFFAA, 0xF9F1A5, 0x3B78FF, 0xB4009E, 0x61D6D6, -2,
    };

    /// <summary>A phosphor's colour, and its bright (bold) form.</summary>
    public static (int Normal, int Bright) Of(Phosphor phosphor) => phosphor switch
    {
        Phosphor.Amber => (0xFFB000, 0xFFD070),
        Phosphor.White => (0xDEDEDE, 0xFFFFFF),
        _ => (0x33FF33, 0xAAFFAA),
    };

    /// <summary>SGR colour index 0-15, the phosphor's for 7 and 15.</summary>
    public static int Indexed(int index, Phosphor phosphor) => Palette[index & 15] switch
    {
        -1 => Of(phosphor).Normal,
        -2 => Of(phosphor).Bright,
        int rgb => rgb,
    };

    /// <summary>
    /// Hopper's 0xRGB as its runtime shows it: a channel c is c &lt;&lt; 4 when 7 or less,
    /// (c &lt;&lt; 4) | 0x0F above, so 0x7F7 is (112, 255, 112).
    /// </summary>
    public static int FromHopper(int rgb)
    {
        static int Channel(int c) => c <= 7 ? c << 4 : (c << 4) | 0x0F;
        return (Channel((rgb >> 8) & 0xF) << 16) | (Channel((rgb >> 4) & 0xF) << 8) | Channel(rgb & 0xF);
    }

    /// <summary>A cell's foreground and background, bold brightening the first eight, inverse applied.</summary>
    public static (int Fore, int Back) Of(TerminalCell cell, Phosphor phosphor)
    {
        int fi = cell.Foreground & 15;
        if (cell.Bold && fi < 8) fi += 8;
        int fore = (cell.ForeRgb & TerminalCell.RgbSet) != 0 ? FromHopper(cell.ForeRgb) : Indexed(fi, phosphor);
        int back = (cell.BackRgb & TerminalCell.RgbSet) != 0 ? FromHopper(cell.BackRgb) : Indexed(cell.Background, phosphor);
        return cell.Inverse ? (back, fore) : (fore, back);
    }
}

/// <summary>
/// The console as the Reggie video card shows a screen (ported from TTLSim's
/// `Reggie16.Core/ScreenRaster.cs`): each cell 8 x 16 dots of <see cref="VideoFont"/>'s glyph for
/// its byte, or the one a program gave (<see cref="TerminalModel.GlyphOf"/>), into a bitmap a dot a
/// pixel, which the view scales by whole pixels. Bold widens each row a dot to the right, underline
/// sets the bottom row. The cursor is Hopper's: a bar <see cref="CursorDots"/> wide and the cell's
/// height at its left edge, the cell's ground inverted; past the last column at the last cell's
/// right edge. It blinks every <see cref="BlinkMilliseconds"/>, the card's.
/// </summary>
public static class ScreenRaster
{
    public const int CellWidth = 8, CellHeight = VideoFont.Rows, CursorDots = 2, BlinkMilliseconds = 538;

    /// <summary>
    /// Draws the rows <paramref name="rowOf"/> gives (each <paramref name="columns"/> cells) into
    /// <paramref name="pixels"/>, 0xAARRGGBB (Bgra8888 in memory), <c>columns * 8</c> a row; and the
    /// cursor at (<paramref name="cursorRow"/>, <paramref name="cursorCol"/>) when it is not null.
    /// </summary>
    public static void Draw(Func<int, TerminalCell[]> rowOf, int rows, int columns, Func<int, byte[]?> given, VideoFont font,
        Span<uint> pixels, Phosphor phosphor, (int Row, int Col)? cursor)
    {
        int width = columns * CellWidth;
        for (int r = 0; r < rows; r++)
        {
            var line = rowOf(r);
            for (int c = 0; c < columns && c < line.Length; c++)
            {
                var cell = line[c];
                int code = cell.Char & 0xFF;
                if (cell.Char > 0xFF) code = '?';
                var (fore, back) = TerminalColours.Of(cell, phosphor);
                byte[] glyph = given(code) ?? font.Glyph(code);
                uint f = 0xFF000000u | (uint)fore, b = 0xFF000000u | (uint)back;
                int at = r * CellHeight * width + c * CellWidth;
                for (int y = 0; y < CellHeight; y++, at += width)
                {
                    int dots = glyph[y];
                    if (cell.Bold) dots |= dots >> 1;
                    if (cell.Underline && y == CellHeight - 1) dots = 0xFF;
                    for (int x = 0; x < CellWidth; x++) pixels[at + x] = (dots & (0x80 >> x)) != 0 ? f : b;
                }
            }
        }
        if (cursor is not (int row, int col) || row < 0 || row >= rows) return;
        bool past = col >= columns;
        if (past) col = columns - 1;
        int left = past ? CellWidth - CursorDots : 0;
        var under = rowOf(row)[col];
        uint colour = 0xFF000000u | (uint)(TerminalColours.Of(under, phosphor).Back ^ 0xFFFFFF);
        int start = row * CellHeight * width + col * CellWidth + left;
        for (int y = 0; y < CellHeight; y++, start += width)
            for (int x = 0; x < CursorDots; x++) pixels[start + x] = colour;
    }
}

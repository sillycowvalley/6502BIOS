namespace Hopper6502.Emu;

/// <summary>
/// The Reggie-16 video card (TTLSim, <c>Video_Card.md</c>) in one of the v3 board's slots: an 80 x 30
/// colour text display on VGA's 640 x 480, with 32K words of text memory and a 4,096-byte font behind
/// four registers. The behaviour is that of Ida's model of the card (TTLSim).
///
/// - VADDR, write only: bits 14-0 the address, bit 15 aiming VDATA's writes at the font.
/// - VDATA: a write stores the word at VADDR (in the font, its low byte), a read answers the text word
///   there; either moves VADDR on. The font cannot be read.
/// - VCTRL, write only: bit 0 turns the display on, at once; bit 14 the page and bits 13-8 the text row
///   at the top, taken at the next vertical blank.
/// - VCURS, write only: bit 15 shows the cursor, bits 12-8 its screen row, bits 6-0 its column plus one.
///   A write starts its blink again.
///
/// A page is 64 rows of 128 cells, a cell two words: the character's low four bits above the
/// foreground's 0xRGB, then its high four above the background's. The card's time is its own 25 MHz dot
/// clock: 800 dots a line, 525 lines a frame, the vertical blank from line 480; the blink is 32 frames on
/// and 32 off. At power-on the text, the font, the page and the cursor are noise and the display is off.
/// </summary>
public sealed class VideoCard : ISlotCard
{
    /// <summary>The word that sets the address.</summary>
    public const ushort AddressWord = 0x3FE0;

    /// <summary>The word that reads and writes the text memory, and writes the font.</summary>
    public const ushort DataWord = 0x3FE1;

    /// <summary>The word that sets the page, the top row and the display's enable.</summary>
    public const ushort ControlWord = 0x3FE2;

    /// <summary>The word that places the cursor.</summary>
    public const ushort CursorWord = 0x3FE3;

    /// <summary>The card's contract: every access comes at least this long after the last.</summary>
    public const int SpacingNs = 840;

    /// <summary>The screen, in cells.</summary>
    public const int Columns = 80, Rows = 30;

    /// <summary>The screen, in dots.</summary>
    public const int Width = 640, Height = 480;

    /// <summary>The text memory's words and the font's bytes.</summary>
    public const int TextWords = 32_768, FontBytes = 4_096;

    /// <summary>The dot clock.</summary>
    public const long DotHz = 25_000_000;

    private const long DotsPerFrame = 800 * 525, BlankDot = 800 * 480;

    private readonly HopperBoard board;
    private readonly long spacing;
    private readonly ushort[] text = new ushort[TextWords];
    private readonly byte[] font = new byte[FontBytes];
    private readonly long origin;
    private int address;
    private bool aimedAtFont;
    private bool enabled;
    private int display;                // the page and top row shown, as VCTRL's bits 14-8
    private int holding;                // and those the next blank takes
    private long holdingAt;
    private bool holdingPending;
    private int cursor;
    private long blinkFrom;
    private long lastAccess;
    private bool accessed;

    /// <summary>A card just powered on.</summary>
    public VideoCard(HopperBoard board)
    {
        this.board = board;
        spacing = (SpacingNs * board.ClockHz + 999_999_999) / 1_000_000_000;
        origin = board.Cycles;
        var noise = new Random(HopperBoard.DefaultRamSeed);
        for (int i = 0; i < TextWords; i++) text[i] = (ushort)noise.Next(0x10000);
        noise.NextBytes(font);
        display = noise.Next(0x80);
        cursor = noise.Next(0x10000);
    }

    /// <summary>The text memory: two pages of 64 rows of 128 cells, two words a cell.</summary>
    public IReadOnlyList<ushort> Text => text;

    /// <summary>The font: 256 glyphs of 16 rows, bit 7 the leftmost dot.</summary>
    public IReadOnlyList<byte> Font => font;

    /// <summary>False: the screen is black.</summary>
    public bool Enabled => enabled;

    /// <summary>The page shown now, 0 or 1.</summary>
    public int Page => Shown() >> 6;

    /// <summary>The text row at the top of the screen now.</summary>
    public int Top => Shown() & 0x3F;

    /// <summary>The cursor: whether it is shown, its screen row and its column.</summary>
    public (bool Shown, int Row, int Column) Cursor => ((cursor & 0x8000) != 0, cursor >> 8 & 0x1F, (cursor & 0x7F) - 1);

    /// <summary>Accesses made sooner than <see cref="SpacingNs"/> after the last.</summary>
    public int Crowded { get; private set; }

    /// <summary>Every access to the card.</summary>
    public long Accesses { get; private set; }

    /// <inheritdoc/>
    public bool Answers(ushort word) => (word & 0xFFF8) == AddressWord;     // A2 is not decoded

    /// <summary>VDATA's word; 0 for the others, which cannot be read: the slots' data lines are pulled down.</summary>
    public ushort Read(ushort word)
    {
        if ((word & 3) != 1) return 0;
        Space();
        ushort value = text[address];
        address = address + 1 & TextWords - 1;
        return value;
    }

    /// <inheritdoc/>
    public void Write(ushort word, ushort value)
    {
        Space();
        switch (word & 3)
        {
            case 0:
                address = value & TextWords - 1;
                aimedAtFont = (value & 0x8000) != 0;
                break;
            case 1:
                if (aimedAtFont) font[address & FontBytes - 1] = (byte)value;
                else text[address] = value;
                address = address + 1 & TextWords - 1;
                break;
            case 2:
                display = Shown();
                holding = value >> 8 & 0x7F;
                holdingAt = board.Cycles;
                holdingPending = true;
                enabled = (value & 1) != 0;
                break;
            default:
                cursor = value;
                blinkFrom = Dot(board.Cycles);
                break;
        }
    }

    /// <summary>RST turns the display off and aims VDATA at the text; the memories and the cursor stay.</summary>
    public void Reset()
    {
        enabled = false;
        aimedAtFont = false;
        accessed = false;
    }

    /// <summary>The first word of a screen cell, as the screen is now.</summary>
    public int CellAddress(int row, int column)
    {
        int shown = Shown();
        return (shown >> 6) * 16_384 + (row + shown & 63) * 256 + column * 2;
    }

    /// <summary>A screen cell: its character, and its colours as 0xRGB.</summary>
    public (byte Character, int Foreground, int Background) Cell(int row, int column)
    {
        int at = CellAddress(row, column);
        return ((byte)(text[at] >> 12 | text[at + 1] >> 12 << 4), text[at] & 0xFFF, text[at + 1] & 0xFFF);
    }

    /// <summary>A screen row's characters, one a code, without the spaces at its end; empty with the display off.</summary>
    public string RowText(int row)
    {
        if (!enabled) return "";
        var line = new char[Columns];
        for (int c = 0; c < Columns; c++) line[c] = Cell(row, c).Character is 0 ? ' ' : (char)Cell(row, c).Character;
        return new string(line).TrimEnd();
    }

    /// <summary>What the picture depends on: it is the same picture while this is equal.</summary>
    public (long Accesses, int Shown, bool Bar) State => (Accesses, Shown(), BarLit);

    private bool BarLit => (cursor & 0x8000) != 0 && ((Dot(board.Cycles) / DotsPerFrame - blinkFrom / DotsPerFrame) & 0x20) == 0;

    /// <summary>
    /// The screen as the monitor shows it now: 640 x 480 dots, 0xFFRRGGBB each. The cursor's bar inverts
    /// its cell's first two dots.
    /// </summary>
    public void Render(Span<int> dots)
    {
        if (!enabled)
        {
            dots[..(Width * Height)].Fill(unchecked((int)0xFF000000));
            return;
        }
        var (_, barRow, barColumn) = Cursor;
        if (!BarLit) barRow = -1;
        for (int row = 0; row < Rows; row++)
        {
            for (int column = 0; column < Columns; column++)
            {
                var (character, foreground, background) = Cell(row, column);
                int on = Colour(foreground), off = Colour(background);
                int bar = row == barRow && column == barColumn ? 0xC0 : 0;
                for (int y = 0; y < 16; y++)
                {
                    int bits = font[character * 16 + y] ^ bar;
                    int at = (row * 16 + y) * Width + column * 8;
                    for (int x = 0; x < 8; x++) dots[at + x] = (bits & 0x80 >> x) != 0 ? on : off;
                }
            }
        }
    }

    private static int Colour(int rgb) =>
        unchecked((int)0xFF000000) | (rgb >> 8 & 0xF) * 17 << 16 | (rgb >> 4 & 0xF) * 17 << 8 | (rgb & 0xF) * 17;

    private void Space()
    {
        if (accessed && board.Cycles - lastAccess < spacing) Crowded++;
        accessed = true;
        lastAccess = board.Cycles;
        Accesses++;
    }

    // The dots gone by at a cycle count: whole seconds first, so the product stays small.
    private long Dot(long cycles)
    {
        long since = cycles - origin, hz = board.ClockHz;
        return since / hz * DotHz + since % hz * DotHz / hz;
    }

    // The page and top row shown: VCTRL's last, once a vertical blank has begun since it was written.
    private int Shown()
    {
        if (!holdingPending) return display;
        long written = Dot(holdingAt);
        long blank = written / DotsPerFrame * DotsPerFrame + BlankDot;
        if (blank <= written) blank += DotsPerFrame;
        return Dot(board.Cycles) >= blank ? holding : display;
    }
}

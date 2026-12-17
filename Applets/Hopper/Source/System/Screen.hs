unit Screen
{
    // The terminal as a grid of 80 columns by 24 rows (Reggie-16's Hopper_Library.md s.3.23), on
    // the serial console in VT100 (ANSI) sequences: a cursor from (0, 0), and each character in a
    // foreground and a background colour, Hopper's 0xRGB (Colour), shown as the nearest of the
    // eight ANSI colours (bright when any part is past half); 0x1000 is the terminal's own. A
    // colour's sequence goes out only when it changes. Glyphs (the Reggie terminal's own
    // character shapes) are not on a serial terminal: Glyphs answers false, and a program draws
    // with plain characters instead. Suspend and Resume (the Reggie terminal's batching) do
    // nothing: the console shows each character as it comes.
    uses "/Source/System/IO"
    uses "/Source/System/Colour"

    byte cursorX;
    byte cursorY;
    uint foreColour = 0x1000;
    uint backColour = 0x1000;
    uint shownFore  = 0x1000;     // the colours the terminal has now
    uint shownBack  = 0x1000;
    bool showCursor = true;

    byte CursorX { get { return cursorX; } }
    byte CursorY { get { return cursorY; } }
    byte Columns { get { return 80; } }
    byte Rows { get { return 24; } }
    uint ForeColour { get { return foreColour; } set { foreColour = value; } }
    uint BackColour { get { return backColour; } set { backColour = value; } }

    // The cursor shown (true) or hidden
    bool ShowCursor
    {
        get { return showCursor; }
        set
        {
            showCursor = value;
            escape();
            IO.Write(value ? "?25h" : "?25l");
        }
    }

    // The Reggie terminal's pointer and video card: not on a serial terminal
    bool ShowPointer { get { return false; } set { } }
    bool Card { get { return false; } set { } }

    Suspend() { }
    Resume(bool isInteractive) { }

    // The Reggie terminal's own character shapes: not on a serial terminal
    bool Glyphs(byte first, byte[] rows) { return false; }
    Attributes(string codes) { }

    escape()
    {
        IO.Write(char(27));
        IO.Write('[');
    }

    // ESC [ n m: the nearest ANSI colour, 30 + n for a foreground, 40 + n for a background
    // (90 + n and 100 + n bright); 39 and 49 the terminal's own
    colour(uint rgb, uint base)
    {
        escape();
        if (rgb >= 0x1000)
        {
            IO.Write((base + 9).ToString());
        }
        else
        {
            uint r = (rgb >> 8) & 0x0F;
            uint g = (rgb >> 4) & 0x0F;
            uint b = rgb & 0x0F;
            uint n = 0;
            if (r >= 4) { n = n | 1; }
            if (g >= 4) { n = n | 2; }
            if (b >= 4) { n = n | 4; }
            if ((r >= 0x0C) || (g >= 0x0C) || (b >= 0x0C)) { base = base + 60; }
            IO.Write((base + n).ToString());
        }
        IO.Write('m');
    }

    colours(uint fore, uint back)
    {
        fore = fore & 0x1FFF;     // Invert and Selected (flags) are shown as the colour alone
        back = back & 0x1FFF;
        if (fore != shownFore)
        {
            colour(fore, 30);
            shownFore = fore;
        }
        if (back != shownBack)
        {
            colour(back, 40);
            shownBack = back;
        }
    }

    // ESC [ 0 m ESC [ 2 J ESC [ H: the terminal's colours, cleared, the cursor home
    Clear()
    {
        escape();
        IO.Write("0m");
        shownFore = 0x1000;
        shownBack = 0x1000;
        colours(foreColour, backColour);
        escape();
        IO.Write("2J");
        escape();
        IO.Write('H');
        cursorX = 0;
        cursorY = 0;
    }

    // ESC [ row ; col H, from 1
    SetCursor(uint col, uint row)
    {
        if (col >= 80) { col = 79; }
        if (row >= 24) { row = 23; }
        escape();
        IO.Write((row + 1).ToString());
        IO.Write(';');
        IO.Write((col + 1).ToString());
        IO.Write('H');
        cursorX = byte(col);
        cursorY = byte(row);
    }

    // One character at a cell; the cursor stays where it was
    DrawChar(uint col, uint row, char c, uint foreColour, uint backColour)
    {
        byte x = cursorX;
        byte y = cursorY;
        SetCursor(col, row);
        Print(c, foreColour, backColour);
        SetCursor(x, y);
    }

    advance()
    {
        cursorX++;
        if (cursorX >= 80)
        {
            cursorX = 0;
            if (cursorY < 23) { cursorY++; }
        }
    }

    Print(char c, uint foreColour, uint backColour)
    {
        colours(foreColour, backColour);
        IO.Write(c);
        advance();
    }

    Print(string s, uint foreColour, uint backColour)
    {
        colours(foreColour, backColour);
        IO.Write(s);
        uint n = s.Length;
        for (uint i = 0; i < n; i++) { advance(); }
    }

    // length characters of s from start
    Print(string s, uint start, uint length, uint foreColour, uint backColour)
    {
        uint n = s.Length;
        if (start >= n) { return; }
        if (start + length > n) { length = n - start; }
        Print(s.Substring(start, length), foreColour, backColour);
    }

    // The value right aligned in width columns
    Print(uint value, uint width, uint foreColour, uint backColour)
    {
        string text = value.ToString();
        while (text.Length < width) { text = " " + text; }
        Print(text, foreColour, backColour);
    }

    // n rows from row down (row through last), new blank rows coming in at last; and the
    // other way. The scrolling region set, the rows deleted or inserted, the region the whole
    // screen again.
    DeleteRows(uint row, uint n, uint last)
    {
        byte x = cursorX;
        byte y = cursorY;
        region(row, last);
        escape();
        IO.Write(n.ToString());
        IO.Write('M');
        region(0, 23);
        SetCursor(x, y);
    }

    InsertRows(uint row, uint n, uint last)
    {
        byte x = cursorX;
        byte y = cursorY;
        region(row, last);
        escape();
        IO.Write(n.ToString());
        IO.Write('L');
        region(0, 23);
        SetCursor(x, y);
    }

    region(uint top, uint bottom)
    {
        escape();
        IO.Write((top + 1).ToString());
        IO.Write(';');
        IO.Write((bottom + 1).ToString());
        IO.Write('r');
        SetCursor(0, top);
    }

    PrintLn()
    {
        IO.WriteLn();
        cursorX = 0;
        if (cursorY < 23) { cursorY++; }
    }

    PrintLn(char c, uint foreColour, uint backColour)
    {
        Print(c, foreColour, backColour);
        PrintLn();
    }

    PrintLn(string s, uint foreColour, uint backColour)
    {
        Print(s, foreColour, backColour);
        PrintLn();
    }

    Print(char c)
    {
        Print(c, foreColour, backColour);
    }

    Print(string s)
    {
        Print(s, foreColour, backColour);
    }

    PrintLn(char c)
    {
        Print(c, foreColour, backColour);
        PrintLn();
    }

    PrintLn(string s)
    {
        Print(s, foreColour, backColour);
        PrintLn();
    }
}

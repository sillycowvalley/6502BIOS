unit Screen
{
    // The terminal as a grid of 80 columns by 24 rows (Reggie-16's Hopper_Library.md s.3.23), on
    // the serial console in VT100 (ANSI) sequences: a cursor from (0, 0), and each character in a
    // foreground and a background colour, Hopper's 0xRGB (Colour), shown as the nearest of the
    // eight ANSI colours (bright when any part is past half); 0x1000 is the terminal's own. A
    // colour's sequence goes out only when it changes. Glyphs (the Reggie terminal's own
    // character shapes) are not on a serial terminal: Glyphs answers false, and a program draws
    // with plain characters instead. Suspend and Resume (the Reggie terminal's batching) do
    // nothing: the console shows each character as it comes. The terminal's cursor is moved only
    // when the next character does not go where it already is.
    uses "/Source/System/IO"
    uses "/Source/System/Colour"

    byte cursorX;          // where Print writes next
    byte cursorY;
    byte termX;            // where the terminal's cursor is (0xFF: not known)
    byte termY;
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

    // n, 0 to 999, in decimal (no string made)
    number(uint n)
    {
        if (n >= 100)
        {
            IO.Write(char(48 + n / 100));
            n = n % 100;
            IO.Write(char(48 + n / 10));
        }
        else if (n >= 10)
        {
            IO.Write(char(48 + n / 10));
        }
        IO.Write(char(48 + n % 10));
    }

    // ESC [ n m: the nearest ANSI colour, 30 + n for a foreground, 40 + n for a background
    // (90 + n and 100 + n bright); 39 and 49 the terminal's own
    colour(uint rgb, uint base)
    {
        escape();
        if (rgb >= 0x1000)
        {
            number(base + 9);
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
            number(base + n);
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
        termX = 0;
        termY = 0;
    }

    // Where Print writes next (the terminal's cursor goes there when something is written)
    SetCursor(uint col, uint row)
    {
        if (col >= 80) { col = 79; }
        if (row >= 24) { row = 23; }
        cursorX = byte(col);
        cursorY = byte(row);
    }

    // ESC [ row ; col H, from 1: the terminal's cursor to the cell, unless it is there
    moveTo(byte col, byte row)
    {
        if ((col == termX) && (row == termY)) { return; }
        escape();
        number(row + 1);
        IO.Write(';');
        number(col + 1);
        IO.Write('H');
        termX = col;
        termY = row;
    }

    // the terminal's cursor after a character (it stays on the last column)
    stepTerminal()
    {
        if (termX < 79) { termX++; } else { termX = 0xFF; }
    }

    // One character at a cell; Print's place stays where it was
    DrawChar(uint col, uint row, char c, uint foreColour, uint backColour)
    {
        if ((col >= 80) || (row >= 24)) { return; }
        moveTo(byte(col), byte(row));
        colours(foreColour, backColour);
        IO.Write(c);
        stepTerminal();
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
        moveTo(cursorX, cursorY);
        colours(foreColour, backColour);
        IO.Write(c);
        stepTerminal();
        advance();
    }

    Print(string s, uint foreColour, uint backColour)
    {
        uint n = s.Length;
        for (uint i = 0; i < n; i++) { Print(s[i], foreColour, backColour); }
    }

    // length characters of s from start
    Print(string s, uint start, uint length, uint foreColour, uint backColour)
    {
        uint n = s.Length;
        if (start >= n) { return; }
        if (start + length > n) { length = n - start; }
        for (uint i = start; i < start + length; i++) { Print(s[i], foreColour, backColour); }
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
        region(row, last);
        escape();
        IO.Write(n.ToString());
        IO.Write('M');
        region(0, 23);
    }

    InsertRows(uint row, uint n, uint last)
    {
        region(row, last);
        escape();
        IO.Write(n.ToString());
        IO.Write('L');
        region(0, 23);
    }

    // the scrolling region rows top to bottom, the terminal's cursor at its top
    region(uint top, uint bottom)
    {
        escape();
        IO.Write((top + 1).ToString());
        IO.Write(';');
        IO.Write((bottom + 1).ToString());
        IO.Write('r');
        termX = 0xFF;
        moveTo(0, byte(top));
    }

    PrintLn()
    {
        moveTo(cursorX, cursorY);
        IO.WriteLn();
        cursorX = 0;
        if (cursorY < 23) { cursorY++; }
        termX = cursorX;
        termY = cursorY;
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

unit Look
{
    uses "/Source/System/Screen"
    uses "/Source/System/Colour"
    uses "Shapes"

    // tetris's screen (tetris.hs), the C's cell for cell
    // (stage_g_user\tetris.c): the well in the middle, 10 squares wide
    // and 20 deep, each square two columns, so it is about square on a
    // terminal whose characters are twice as tall as wide; the keys in a
    // box on the left, the next piece and the counters in two on the
    // right, and the title above, a letter in each piece's colour. Its
    // one state is whether the terminal took the tile's glyphs: the game
    // says what to draw, and this draws it, every call inside the game's
    // batch of the screen (Screen.Suspend), which sends only the cells
    // that changed.
    //
    // **A tile is embossed** (Screen.Glyphs): two glyphs of its own, codes
    // 0xC0 and 0xC1, its left half and its right, lit along the top two
    // dot rows and the left two dot columns, drawn in the tile's light
    // edge on its colour, the C's `tilerows`. One pair a tile, so it costs
    // the wire what a solid block did. Under hd, which takes no glyphs,
    // a tile is the solid block of its colour.

    const uint BOARDX = 30;          // the well's first column and row
    const uint BOARDY = 5;
    const uint LEFTX = 4;            // the keys' box
    const uint RIGHTX = 56;          // the next piece's and the score's

    const uint WELL = 0x000;         // the well's black
    const uint DOT = 0x333;          // its faint dot
    const uint FRAME = 0x3AE;        // the walls and the boxes, light blue
    const uint LABEL = 0xFFF;
    const uint TEXT = 0xDDD;
    const uint VALUE = 0xFFF;
    const uint KEY = 0x0EF;
    const uint OVER = 0xC00;         // GAME OVER's red
    const uint PAUSE = 0x00E;        // PAUSED's blue

    const string TITLE = "TETRIS";

    // The tile, its left half at 0xC0 and its right at 0xC1, bit 7 the
    // leftmost: the top two dot rows and the left two dot columns lit.
    const byte[] TILEROWS =
    {
        0xFF, 0xFF, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0,
        0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    };
    // Ten tiles along a row, a pair of glyphs each.
    const string TILES = { 0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1,
                           0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1, 0xC0, 0xC1 };

    bool glyphs;                     // the terminal took the tile's glyphs
    const string DOTS = " . . . . . . . . . .";       // a row of the well, empty
    const string BLANK = "                    ";      // and solid

    // The tile's glyphs given to the terminal, before anything is drawn.
    Glyphs()
    {
        glyphs = Screen.Glyphs(0xC0, TILEROWS);
    }

    // n tiles of piece p from (col, row) along the row, n at most 10.
    tiles(uint col, uint row, uint n, int p)
    {
        Screen.SetCursor(col, row);
        uint bg = Shapes.Tile(p);
        if (glyphs)
        {
            Screen.Print(TILES, 0, n * 2, Shapes.Light(p), bg);
        }
        else
        {
            Screen.Print(BLANK, 0, n * 2, bg, bg);
        }
    }

    // Two characters at (col, row).
    two(uint col, uint row, char a, char b, uint fg, uint bg)
    {
        Screen.DrawChar(col, row, a, fg, bg);
        Screen.DrawChar(col + 1, row, b, fg, bg);
    }

    text(uint col, uint row, string s, uint fg)
    {
        Screen.SetCursor(col, row);
        Screen.Print(s, fg, WELL);
    }

    // n of the well's squares from (col, row) along the row, each
    // showing v: 0 the well's dot, 1 to 7 the tile of the piece of that
    // index plus one. **A run is one
    // Print**, which the VM writes into its copy of the screen with one
    // look at the pair's field, where a DrawChar a character would look at
    // it for each.
    Squares(int col, int row, uint n, byte v)
    {
        if (v == 0)
        {
            Screen.SetCursor(BOARDX + uint(col + col), BOARDY + uint(row));
            Screen.Print(DOTS, 0, n * 2, DOT, WELL);
            return;
        }
        tiles(BOARDX + uint(col + col), BOARDY + uint(row), n, int(v) - 1);
    }

    // A full row lit white before it goes.
    Flash(int row)
    {
        Screen.SetCursor(BOARDX, BOARDY + uint(row));
        Screen.Print(BLANK, Colour.LightestGray, Colour.LightestGray);
    }

    // A box of the panels: its border light blue, its label set into the
    // top edge, its inside cleared to the well's black.
    box(uint col, uint row, uint w, uint h, string label)
    {
        uint r;
        uint c;
        for (r = 0; r < h; r++)
        {
            for (c = 0; c < w; c++)
            {
                char ch = ' ';
                if ((r == 0) || (r == h - 1))
                {
                    ch = ((c == 0) || (c == w - 1)) ? '+' : '-';
                }
                else if ((c == 0) || (c == w - 1))
                {
                    ch = '|';
                }
                Screen.DrawChar(col + c, row + r, ch, FRAME, WELL);
            }
        }
        text(col + 2, row, " " + label + " ", LABEL);
    }

    // One line of the keys' box: the key in cyan, what it does in grey.
    keyline(uint row, string key, string does)
    {
        text(LEFTX + 2, row, key, KEY);
        text(LEFTX + 9, row, does, TEXT);
    }

    // Whether the sound is on, beside m: 0 no card, 1 on, 2 off.
    SoundLine(uint state)
    {
        switch (state)
        {
            case 0: { keyline(BOARDY + 7, "m", "no sound "); }
            case 1: { keyline(BOARDY + 7, "m", "sound on "); }
            default: { keyline(BOARDY + 7, "m", "sound off"); }
        }
    }

    // What never changes: the title, the well's walls and floor, the
    // boxes and the keys.
    Furniture(uint sound)
    {
        uint i;
        for (i = 0; i < 6; i++)
        {
            uint fg = Shapes.Tile(int(i));
            Screen.DrawChar(34 + i * 2, 1, TITLE[i], fg, WELL);
            if (i < 5)
            {
                Screen.DrawChar(35 + i * 2, 1, ' ', fg, WELL);
            }
        }
        for (i = 0; i < 20; i++)
        {
            two(BOARDX - 2, BOARDY + i, ' ', ' ', FRAME, FRAME);
            two(BOARDX + 20, BOARDY + i, ' ', ' ', FRAME, FRAME);
        }
        for (i = 0; i < 12; i++)
        {
            two(BOARDX - 2 + i * 2, BOARDY + 20, ' ', ' ', FRAME, FRAME);
        }
        box(LEFTX, BOARDY, 20, 10, "KEYS");
        keyline(BOARDY + 1, "<- ->", "move");
        keyline(BOARDY + 2, "Space", "rotate");
        keyline(BOARDY + 3, "Up", "rotate");
        keyline(BOARDY + 4, "Down", "soft drop");
        keyline(BOARDY + 5, "Enter", "hard drop");
        keyline(BOARDY + 6, "p", "pause");
        SoundLine(sound);
        keyline(BOARDY + 8, "q", "quit");
        box(RIGHTX, BOARDY, 18, 6, "NEXT");
        box(RIGHTX, BOARDY + 7, 18, 5, "SCORE");
        text(RIGHTX + 2, BOARDY + 8, "Score", TEXT);
        text(RIGHTX + 2, BOARDY + 9, "Lines", TEXT);
        text(RIGHTX + 2, BOARDY + 10, "Level", TEXT);
    }

    // A counter, right-aligned to its box's inside edge in seven columns:
    // n, then the two zeros a score kept in hundreds is shown with.
    value(uint row, int n, bool hundreds)
    {
        Screen.SetCursor(RIGHTX + 9, row);
        if (hundreds && (n != 0))
        {
            Screen.Print(uint(n), 5, VALUE, WELL);
            Screen.Print("00", VALUE, WELL);
        }
        else
        {
            Screen.Print(uint(n), 7, VALUE, WELL);
        }
    }

    // The counters and the next piece.
    Panel(int score, int lines, int level, int next)
    {
        value(BOARDY + 8, score, true);
        value(BOARDY + 9, lines, false);
        value(BOARDY + 10, level, false);
        uint mask = Shapes.Mask(next, 0);
        uint bit = 1;
        uint r;
        uint c;
        for (r = 0; r < 4; r++)
        {
            for (c = 0; c < 4; c++)
            {
                if ((mask & bit) != 0)
                {
                    tiles(RIGHTX + 5 + c * 2, BOARDY + 1 + r, 1, next);
                }
                else
                {
                    two(RIGHTX + 5 + c * 2, BOARDY + 1 + r, ' ', ' ', VALUE, WELL);
                }
                bit = bit << 1;
            }
        }
    }

    // A banner across the well's middle row: PAUSED, or GAME OVER.
    Banner(bool over)
    {
        if (over)
        {
            Screen.SetCursor(BOARDX + 5, BOARDY + 9);
            Screen.Print(" GAME OVER ", 0xFFF, OVER);
        }
        else
        {
            Screen.SetCursor(BOARDX + 6, BOARDY + 9);
            Screen.Print(" PAUSED ", 0xFFF, PAUSE);
        }
    }
}

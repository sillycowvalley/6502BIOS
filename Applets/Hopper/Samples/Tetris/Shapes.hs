unit Shapes
{
    // tetris's pieces and their colours (tetris.hs, which says what the
    // game is), the C's tables (stage_g_user\tetris.c) as they are: a
    // unit of data with no state, so the game's unit stays small.
    //
    // **A piece is a word a rotation**: bit (r * 4 + c) set when the
    // piece fills row r, column c of its 4x4 box; seven pieces, I O T S
    // Z J L, the order of every table indexed by a piece, four rotations
    // each. Hopper's constant arrays hold bytes, so each word is two of
    // them, the high first, as are the colours, Hopper's 0xRGB: the
    // tiles each at full strength (I cyan, O yellow, T purple, S green,
    // Z red, J blue, L orange), and each tile's light edge half way to
    // white.
    //
    // **And a piece is its four cells**, the same bits as rows and
    // columns of the box, in the bits' order: CELLR and CELLC, four of
    // each for piece p in rotation r from (p * 4 + r) * 4. The game's
    // tests and drawings walk the four cells, where a walk of the word
    // would test sixteen bits; the word is the next piece's picture.

    const byte[] CELLR =
    {
        1, 1, 1, 1, 0, 1, 2, 3, 1, 1, 1, 1, 0, 1, 2, 3,
        1, 1, 2, 2, 1, 1, 2, 2, 1, 1, 2, 2, 1, 1, 2, 2,
        1, 1, 1, 2, 0, 1, 1, 2, 1, 2, 2, 2, 0, 1, 1, 2,
        1, 1, 2, 2, 0, 1, 1, 2, 1, 1, 2, 2, 0, 1, 1, 2,
        1, 1, 2, 2, 0, 1, 1, 2, 1, 1, 2, 2, 0, 1, 1, 2,
        1, 1, 1, 2, 0, 1, 2, 2, 0, 1, 1, 1, 0, 0, 1, 2,
        1, 1, 1, 2, 0, 0, 1, 2, 0, 1, 1, 1, 0, 1, 2, 2
    };

    const byte[] CELLC =
    {
        0, 1, 2, 3, 2, 2, 2, 2, 0, 1, 2, 3, 2, 2, 2, 2,
        1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2,
        0, 1, 2, 1, 1, 1, 2, 1, 1, 0, 1, 2, 1, 0, 1, 1,
        1, 2, 0, 1, 1, 1, 2, 2, 1, 2, 0, 1, 1, 1, 2, 2,
        0, 1, 1, 2, 2, 1, 2, 1, 0, 1, 1, 2, 2, 1, 2, 1,
        0, 1, 2, 2, 1, 1, 0, 1, 0, 0, 1, 2, 1, 2, 1, 1,
        0, 1, 2, 0, 0, 1, 1, 1, 2, 0, 1, 2, 1, 1, 1, 2
    };

    const byte[] MASKS =
    {
        0x00, 0xF0, 0x44, 0x44, 0x00, 0xF0, 0x44, 0x44,
        0x06, 0x60, 0x06, 0x60, 0x06, 0x60, 0x06, 0x60,
        0x02, 0x70, 0x02, 0x62, 0x07, 0x20, 0x02, 0x32,
        0x03, 0x60, 0x04, 0x62, 0x03, 0x60, 0x04, 0x62,
        0x06, 0x30, 0x02, 0x64, 0x06, 0x30, 0x02, 0x64,
        0x04, 0x70, 0x03, 0x22, 0x00, 0x71, 0x02, 0x26,
        0x01, 0x70, 0x02, 0x23, 0x00, 0x74, 0x06, 0x22
    };

    const byte[] COLOURS =
    {
        0x00, 0xEF, 0x0E, 0xE0, 0x0A, 0x0E, 0x00, 0xE0, 0x0E, 0x00, 0x00, 0x0E, 0x0F, 0x90
    };

    const byte[] LIGHTS =
    {
        0x07, 0xFF, 0x0F, 0xF7, 0x0D, 0x7F, 0x07, 0xF7, 0x0F, 0x77, 0x07, 0x7F, 0x0F, 0xC7
    };

    // The cells piece p fills in rotation r.
    uint Mask(int p, int r)
    {
        uint i = uint(p * 8 + r * 2);
        return (uint(MASKS[i]) << 8) | uint(MASKS[i + 1]);
    }

    // Piece p's tile colour.
    uint Tile(int p)
    {
        uint i = uint(p * 2);
        return (uint(COLOURS[i]) << 8) | uint(COLOURS[i + 1]);
    }

    // Piece p's tile's light edge, its colour half way to white.
    uint Light(int p)
    {
        uint i = uint(p * 2);
        return (uint(LIGHTS[i]) << 8) | uint(LIGHTS[i + 1]);
    }

    // ---- the pieces against the well ----------------------------------------
    //
    // The well is the game's: 10 wide and 20 deep, a row's stride 16, a
    // square 0 when empty and otherwise the piece's index plus one. These
    // read it, and never write it: an array a method is given is copied
    // when the method writes it (Hopper_Language.md s.8).

    // Whether the piece, in this rotation, with its box here, sits legally;
    // above the ceiling is legal, as a piece spawns part off the top.
    bool Fits(byte[] board, int piece, int rot, int col, int row)
    {
        uint i = uint((piece * 4 + rot) * 4);
        uint last = i + 4;
        while (i < last)
        {
            int bc = col + int(CELLC[i]);
            int br = row + int(CELLR[i]);
            if ((bc < 0) || (bc >= 10) || (br >= 20))
            {
                return false;
            }
            if ((br >= 0) && (board[uint(br * 16 + bc)] != 0))
            {
                return false;
            }
            i++;
        }
        return true;
    }

    // Whether row r is full.
    bool Full(byte[] board, int r)
    {
        int c;
        for (c = 0; c < 10; c++)
        {
            if (board[uint(r * 16 + c)] == 0)
            {
                return false;
            }
        }
        return true;
    }
}

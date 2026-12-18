unit Pilot
{
    uses "Shapes"

    // tetris's demo player (tetris.hs, -d), the C's (stage_g_user\tetris.c)
    // choice for choice: for each rotation and column the piece can drop
    // to, the board it would leave, scored: rows filled up, the columns'
    // heights, the holes under them and the steps between them down, in
    // the C's proportions. The best placement is where the game steers
    // the piece. **The search is spread over twenty-five frames**: the
    // columns and rows taken in a frame of their own after the lock's
    // (Aim), then two columns a frame (Step), a rotation's twelve in six.

    int aimrot;
    int aimcol;
    int aimbest;
    int aimtry;                      // the rotation the next Step tries, 4 when done
    int aimnext;                     // and the column it starts at
    int[10] basetop;
    int[10] baseholes;
    int[20] rowfill;                 // each row's squares taken
    int[4] rowcells;                 // quick: the piece's cells in each of its rows
    int[4] colcells;                 // and in each of its columns (on the board),
    int[4] coltop;                   // with the top one

    // The rotation and the column the search found best so far.
    int Rot
    {
        get
        {
            return aimrot;
        }
    }

    int Col
    {
        get
        {
            return aimcol;
        }
        set
        {
            aimcol = value;
        }
    }

    // Whether the search has columns left to try.
    bool Searching
    {
        get
        {
            return aimtry < 4;
        }
    }

    // A column's top row, 20 when empty, and the holes under it.
    int column(byte[] board, int c, ref int holes)
    {
        int top = 20;
        int n = 0;
        int r;
        for (r = 0; r < 20; r++)
        {
            if (board[uint(r * 16 + c)] != 0)
            {
                if (top == 20)
                {
                    top = r;
                }
            }
            else if (top < 20)
            {
                n++;
            }
        }
        holes = n;
        return top;
    }

    // The board with the piece placed at (col, row), scored: rows filled
    // up, the columns' heights, the holes and the steps between down.
    int judge(byte[] board, int col, int row)
    {
        int sum = 0;
        int holes = 0;
        int bump = 0;
        int last = -1;
        int full = 0;
        int r;
        int c;
        for (r = row; r < row + 4; r++)
        {
            if ((r >= 0) && (r < 20) && Shapes.Full(board, r))
            {
                full++;
            }
        }
        for (c = 0; c < 10; c++)
        {
            int top;
            int h = 0;
            if ((c >= col) && (c < col + 4))
            {
                top = column(board, c, ref h);
                holes = holes + h;
            }
            else
            {
                top = basetop[c];
                holes = holes + baseholes[c];
            }
            h = 20 - top;
            sum = sum + h;
            if (last >= 0)
            {
                bump = bump + ((h > last) ? h - last : last - h);
            }
            last = h;
        }
        return full * 76 - sum * 51 - holes * 36 - bump * 18;
    }

    // **The search without the board** (Step): above a column's top
    // every square is empty, so a piece above the tops of its columns
    // falls to the row where its first cell meets one, and the board it
    // leaves is the columns' tops and holes and the rows' counts, taken
    // once a piece (Aim), with its four cells added: each column of a
    // piece is one run of squares, so it lays the column's top on them
    // and the squares between it and the old top that it does not fill
    // become holes, and a row is full when its count and the piece's
    // cells in it make ten. The answers are judge's on the board, so the
    // demo places every piece as the C's does; only a piece that has
    // fallen below a column's top is judged on the board itself.

    // The row the piece, in rot at col, lands on from above the tops of
    // its columns: less than the row it is on when it is below one.
    int landing(int piece, int rot, int col)
    {
        uint i = uint((piece * 4 + rot) * 4);
        uint last = i + 4;
        int row = 20;
        while (i < last)
        {
            int r = basetop[uint(col + int(Shapes.CELLC[i]))] - 1 - int(Shapes.CELLR[i]);
            if (r < row)
            {
                row = r;
            }
            i++;
        }
        return row;
    }

    // judge's score of the board the piece leaves at (col, row), from the
    // columns and rows Aim took.
    int quick(int piece, int rot, int col, int row)
    {
        uint base = uint((piece * 4 + rot) * 4);
        uint i;
        for (i = 0; i < 4; i++)
        {
            rowcells[i] = 0;
            colcells[i] = 0;
            coltop[i] = 20;
        }
        // the four cells taken once: each row's and each column's count, each column's top
        for (i = base; i < base + 4; i++)
        {
            uint dr = Shapes.CELLR[i];
            uint dc = Shapes.CELLC[i];
            rowcells[dr] = rowcells[dr] + 1;
            int r = row + int(dr);
            if (r >= 0)
            {
                colcells[dc] = colcells[dc] + 1;
                if (r < coltop[dc])
                {
                    coltop[dc] = r;
                }
            }
        }
        int full = 0;
        int d;
        for (d = 0; d < 4; d++)
        {
            int r = row + d;
            int k = rowcells[uint(d)];
            if ((r >= 0) && (r < 20) && (k > 0) && (rowfill[uint(r)] + k == 10))
            {
                full++;
            }
        }
        int sum = 0;
        int holes = 0;
        int bump = 0;
        int last = -1;
        int c;
        for (c = 0; c < 10; c++)
        {
            int top = basetop[c];
            int h = baseholes[c];
            if ((c >= col) && (c < col + 4))
            {
                uint x = uint(c - col);
                int k = colcells[x];
                if (k > 0)
                {
                    h = h + top - coltop[x] - k;
                    top = coltop[x];
                }
            }
            holes = holes + h;
            int height = 20 - top;
            sum = sum + height;
            if (last >= 0)
            {
                bump = bump + ((height > last) ? height - last : last - height);
            }
            last = height;
        }
        return full * 76 - sum * 51 - holes * 36 - bump * 18;
    }

    // A new piece: the columns taken, the search begun.
    Aim(byte[] board, int rot, int col)
    {
        // one pass down the board: each column's top and the holes under it, each row's count
        uint c;
        for (c = 0; c < 10; c++)
        {
            basetop[c] = 20;
            baseholes[c] = 0;
        }
        uint r;
        uint at = 0;
        for (r = 0; r < 20; r++)
        {
            int n = 0;
            for (c = 0; c < 10; c++)
            {
                if (board[at + c] != 0)
                {
                    n++;
                    if (basetop[c] == 20)
                    {
                        basetop[c] = int(r);
                    }
                }
                else if (basetop[c] < 20)
                {
                    baseholes[c] = baseholes[c] + 1;
                }
            }
            rowfill[r] = n;
            at = at + 16;
        }
        aimbest = -32767;
        aimrot = rot;
        aimcol = col;
        aimtry = 0;
        aimnext = -2;
    }

    // Two columns of the search a frame, a rotation's twelve in six.
    Step(byte[] given, int piece, int from)
    {
        // (ported: a value parameter cannot be changed, so the piece is written into a local copy,
        // which the first write makes, Hopper_Language.md s.4.7 and s.8)
        byte[] board = given;
        int rot = aimtry;
        int end = aimnext + 2;
        if (end >= 10)
        {
            end = 10;
            aimtry++;
        }
        int col = aimnext;
        aimnext = (end >= 10) ? -2 : end;
        while (col < end)
        {
            if (Shapes.Fits(board, piece, rot, col, from))
            {
                int v;
                int row = landing(piece, rot, col);
                if (row >= from)
                {
                    v = quick(piece, rot, col, row);
                }
                else
                {
                    // Below a column's top already, under an overhang: the
                    // C's own walk, the piece dropped and the board looked at.
                    row = from;
                    while (Shapes.Fits(board, piece, rot, col, row + 1))
                    {
                        row++;
                    }
                    // The piece written into this Step's own copy of the
                    // board, which the writes make (Hopper_Language.md s.8).
                    uint i = uint((piece * 4 + rot) * 4);
                    uint last = i + 4;
                    while (i < last)
                    {
                        int br = row + int(Shapes.CELLR[i]);
                        if (br >= 0)
                        {
                            board[uint(br * 16 + col + int(Shapes.CELLC[i]))] = byte(piece + 1);
                        }
                        i++;
                    }
                    v = judge(board, col, row);
                    i = i - 4;
                    while (i < last)
                    {
                        int br = row + int(Shapes.CELLR[i]);
                        if (br >= 0)
                        {
                            board[uint(br * 16 + col + int(Shapes.CELLC[i]))] = 0;
                        }
                        i++;
                    }
                }
                if (v > aimbest)
                {
                    aimbest = v;
                    aimrot = rot;
                    aimcol = col;
                }
            }
            col++;
        }
    }
}

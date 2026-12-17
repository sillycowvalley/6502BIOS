unit Game
{
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Screen"
    uses "/Source/System/Keyboard"
    uses "/Source/System/Sound"
    uses "/Source/System/Time"
    uses "Shapes"
    uses "Look"
    uses "Noise"
    uses "Args"
    uses "Pilot"

    // tetris itself (tetris.hs, which says what it is): the well, the
    // pieces, the keys, the frames and the demo's player, the C's
    // (stage_g_user\tetris.c) decision for decision, a unit of its own so
    // the program's file stays small.

    // ---- the well --------------------------------------------------------

    // 10 wide, 20 deep, a row's stride 16: a cell 0 when empty, otherwise
    // the piece's index plus one.
    byte[320] board;

    // The falling piece: which, its rotation, and where its 4x4 box sits;
    // the column and row may be negative.
    int curpiece;
    int currot;
    int curcol;
    int currow;
    int nextpiece;

    int score;                       // in hundreds
    int lines;
    int level;
    int startlevel;
    bool gameover;
    bool quitting;
    bool paused;                     // p: standing, the banner up, the tune stilled
    bool pausing;                    // p typed: the banner goes up on the next frame

    // What the screen shows the falling piece as, so the next frame knows
    // what to rub out.
    int shownpiece;
    int shownrot;
    int showncol;
    int shownrow;
    bool shownvalid;

    int dirtytop = 20;               // the settled rows to draw again,
    int dirtybot = -1;               // dirtytop to dirtybot; none while top > bot
    bool paneldirty;                 // a counter or the next piece moved

    bool sndon = true;               // m turns it off and on
    uint randstate;                  // Lib\rand.c's word

    int flashing;                    // frames the full rows stay lit
    int spawns;                      // pieces spawned: the demo aims afresh
    uint frames;
    long due;                        // when the next frame is due, in ms
    Key waiting;                     // a key read and not yet taken

    bool demo;

    // **Held keys move on the game's own clock**, as the C's do: the
    // Reggie terminal sends a key's release once asked
    // (Keyboard.Releases), so Left or Right moves the piece at once and,
    // held 8 frames, a column every 2 after, and Down drops it a row at
    // once and every 2 frames while it is down, whatever the keyboard's
    // repeat. Under hd, which sends none, every press is a step.
    const int SHIFTWAIT = 8;
    const int SHIFTRATE = 2;
    const int DROPRATE = 2;
    bool ups;                        // releases come
    bool heldl;                      // Left, Right and Down down
    bool heldr;
    bool heldd;
    int shiftd;                      // the way held keys move the piece
    int shiftn;                      // frames before it next moves
    int dropn;                       // and before Down drops it again

    const byte SEEN = 255;           // a square of seen not known
    byte[320] seen;                  // what the well shows (put)
    int runrow;                      // the run of squares put is gathering
    int runcol;
    uint runlength;
    byte runcell;

    // ---- the pieces' order: Lib\rand.c's generator ---------------------

    // x = x * 25173 + 13849, modulo 2^16, a value 0 to n - 1 from its
    // high byte: the C's own, so a seed deals the same pieces in both.
    int randn(int n)
    {
        long x = long(randstate) * 25173 + 13849;
        randstate = uint(x & 0xFFFF);
        return int((randstate >> 8) & 0xFF) % n;
    }

    // ---- the board -------------------------------------------------------

    // The piece's cells put into the board as v, those on it.
    place(int piece, int rot, int col, int row, byte v)
    {
        uint i = uint((piece * 4 + rot) * 4);
        uint last = i + 4;
        while (i < last)
        {
            int bc = col + int(Shapes.CELLC[i]);
            int br = row + int(Shapes.CELLR[i]);
            if ((br >= 0) && (br < 20) && (bc >= 0) && (bc < 10))
            {
                board[uint(br * 16 + bc)] = v;
            }
            i++;
        }
    }

    // Every full row out, the rest falling into their places: how many went.
    int clearlines()
    {
        int n = 0;
        int write = 19;
        int read;
        int c;
        for (read = 19; read >= 0; read--)
        {
            if (Shapes.Full(board, read))
            {
                n++;
            }
            else
            {
                if (write != read)
                {
                    for (c = 0; c < 10; c++)
                    {
                        board[uint(write * 16 + c)] = board[uint(read * 16 + c)];
                    }
                }
                write--;
            }
        }
        while (write >= 0)
        {
            for (c = 0; c < 10; c++)
            {
                board[uint(write * 16 + c)] = 0;
            }
            write--;
        }
        return n;
    }

    // 100, 300, 500 or 800 for one to four rows, times the level plus
    // one, kept in hundreds; the level rises from the one the game began
    // at, to 9. True when it rose.
    bool award(int n)
    {
        int base = 0;
        switch (n)
        {
            case 1: { base = 1; }
            case 2: { base = 3; }
            case 3: { base = 5; }
            case 4: { base = 8; }
        }
        score = score + base * (level + 1);
        lines = lines + n;
        int was = level;
        int want = lines / 10;
        if (want < startlevel)
        {
            want = startlevel;
        }
        if (want > 9)
        {
            want = 9;
        }
        level = want;
        paneldirty = true;
        return level != was;
    }

    // Gravity's period in ticks: half a second a row at level 0, a
    // twentieth at 9.
    int droprate()
    {
        return 50 - level * 5;
    }

    // ---- the sounds, while they are on --------------------------------------

    sndmove()
    {
        if (sndon)
        {
            Noise.Move();
        }
    }

    sndrotate()
    {
        if (sndon)
        {
            Noise.Rotate();
        }
    }

    tune()
    {
        if (sndon && !gameover && !paused && !pausing)
        {
            Noise.Tune();
        }
    }

    uint soundstate()
    {
        if (!Sound.IsAvailable)
        {
            return 0;
        }
        return sndon ? 1 : 2;
    }

    // ---- drawing -----------------------------------------------------------

    dirty(int top, int bot)
    {
        if (top < dirtytop)
        {
            dirtytop = top;
        }
        if (bot > dirtybot)
        {
            dirtybot = bot;
        }
    }

    // **What the well shows**, a square a byte with the board's stride:
    // 0 its dot, 1 to 7 a piece's tile (the index plus one), and SEEN
    // not known, after the flash or a banner
    // drew over it. Every square the C's drawing names goes through put,
    // which draws only a square that changes, in runs along a row: the C
    // draws a piece again every frame at no byte, the screen layer
    // comparing, but here each run drawn is a call of the VM's, so a
    // square that would not change is not drawn at all.
    put(int col, int row, byte v)
    {
        uint at = uint(row * 16 + col);
        if (seen[at] == v)
        {
            flush();
            return;
        }
        seen[at] = v;
        if ((runlength > 0) && (row == runrow) && (col == runcol + int(runlength)) && (v == runcell))
        {
            runlength++;
            return;
        }
        flush();
        runrow = row;
        runcol = col;
        runlength = 1;
        runcell = v;
    }

    flush()
    {
        if (runlength > 0)
        {
            Look.Squares(runcol, runrow, runlength, runcell);
            runlength = 0;
        }
    }

    // Row r's squares no longer what seen says.
    forget(int r)
    {
        int c;
        for (c = 0; c < 10; c++)
        {
            seen[uint(r * 16 + c)] = SEEN;
        }
    }

    // The cells of a piece at one place: as v, or rubbed out, drawn as the
    // settled board holds them, which is right because the falling piece
    // is never in the board.
    show(int piece, int rot, int col, int row, byte v, bool rubout)
    {
        uint i = uint((piece * 4 + rot) * 4);
        uint last = i + 4;
        while (i < last)
        {
            int bc = col + int(Shapes.CELLC[i]);
            int br = row + int(Shapes.CELLR[i]);
            if ((br >= 0) && (br < 20) && (bc >= 0) && (bc < 10))
            {
                put(bc, br, rubout ? board[uint(br * 16 + bc)] : v);
            }
            i++;
        }
        flush();
    }

    paint(int piece, int rot, int col, int row, byte v)
    {
        show(piece, rot, col, row, v, false);
    }

    erase(int piece, int rot, int col, int row)
    {
        show(piece, rot, col, row, 0, true);
    }

    // One frame's drawing: where the piece was rubbed out when it moved,
    // where it is drawn, the settled rows and the panel only when they
    // changed.
    repaint()
    {
        if (dirtytop <= dirtybot)
        {
            int r;
            int c;
            for (r = dirtytop; r <= dirtybot; r++)
            {
                for (c = 0; c < 10; c++)
                {
                    put(c, r, board[uint(r * 16 + c)]);
                }
                flush();
            }
            dirtytop = 20;
            dirtybot = -1;
            shownvalid = false;
        }
        else if (shownvalid && ((shownpiece != curpiece) || (shownrot != currot)
                                || (showncol != curcol) || (shownrow != currow)))
        {
            erase(shownpiece, shownrot, showncol, shownrow);
            shownvalid = false;
        }
        // Unmoved, with nothing drawn over it, the piece is what the well
        // shows: the C draws it again at no byte, and here put would find
        // every square as it is, so it is let be.
        if (!gameover && !shownvalid)
        {
            paint(curpiece, currot, curcol, currow, byte(curpiece + 1));
            shownpiece = curpiece;
            shownrot = currot;
            showncol = curcol;
            shownrow = currow;
            shownvalid = true;
        }
        if (paneldirty)
        {
            Look.Panel(score, lines, level, nextpiece);
            paneldirty = false;
        }
    }

    // The full rows lit white for a moment before they go: true when
    // there are any.
    bool flash()
    {
        bool any = false;
        int r;
        for (r = 0; r < 20; r++)
        {
            if (Shapes.Full(board, r))
            {
                Look.Flash(r);
                forget(r);
                any = true;
            }
        }
        return any;
    }

    // ---- the pieces --------------------------------------------------------

    // The next piece comes in and another is dealt; one with no room is
    // the end of the game.
    spawn()
    {
        spawns++;
        curpiece = nextpiece;
        nextpiece = randn(7);
        paneldirty = true;
        currot = 0;
        curcol = 3;
        currow = -1;
        if (!Shapes.Fits(board, curpiece, currot, curcol, currow))
        {
            gameover = true;
        }
    }

    bool trymove(int dcol, int drow)
    {
        if (Shapes.Fits(board, curpiece, currot, curcol + dcol, currow + drow))
        {
            curcol = curcol + dcol;
            currow = currow + drow;
            return true;
        }
        return false;
    }

    // A quarter clockwise, nudged a column off a wall or a piece if it must.
    bool tryrotate()
    {
        int rot = (currot == 3) ? 0 : currot + 1;
        if (Shapes.Fits(board, curpiece, rot, curcol, currow))
        {
            currot = rot;
            return true;
        }
        if (Shapes.Fits(board, curpiece, rot, curcol + 1, currow))
        {
            currot = rot;
            curcol++;
            return true;
        }
        if (Shapes.Fits(board, curpiece, rot, curcol - 1, currow))
        {
            currot = rot;
            curcol--;
            return true;
        }
        return false;
    }

    // After a lock: the full rows out and scored, a sound for what
    // happened, and the next piece.
    settle()
    {
        int low = 19;
        while ((low >= 0) && !Shapes.Full(board, low))
        {
            low--;
        }
        if (low >= 0)
        {
            int top = 0;
            bool any = false;
            while (!any && (top < low))
            {
                int c;
                for (c = 0; c < 10; c++)
                {
                    if (board[uint(top * 16 + c)] != 0)
                    {
                        any = true;
                    }
                }
                if (!any)
                {
                    top++;
                }
            }
            dirty(top, low);
        }
        int n = clearlines();
        if (n > 0)
        {
            if (award(n))
            {
                if (sndon)
                {
                    Noise.Level();
                }
            }
            else if (sndon)
            {
                Noise.Clear(n);
            }
        }
        else if (sndon)
        {
            Noise.Lock();
        }
        spawn();
        if (gameover && sndon)
        {
            Noise.Over();
        }
    }

    // A row down; at the bottom the piece locks, its full rows lit for six
    // frames before they go, any other lock settling at once.
    fall()
    {
        if (trymove(0, 1))
        {
            return;
        }
        place(curpiece, currot, curcol, currow, byte(curpiece + 1));
        paint(curpiece, currot, curcol, currow, byte(curpiece + 1));
        if (flash())
        {
            flashing = 6;
            return;
        }
        settle();
    }

    harddrop()
    {
        while (trymove(0, 1))
        {
        }
        fall();
    }

    pausegame()
    {
        Look.Banner(false);
        forget(9);
        paused = true;
        Noise.Hush();                // the tune stands too, and comes back after
    }

    // ---- the demo's player ---------------------------------------------------

    // A step towards the aim every fourth frame, the rotation first and
    // then the column; there, the piece falls a row a frame.
    steer()
    {
        if (currot != Pilot.Rot)
        {
            if (((frames & 3) == 0) && tryrotate())
            {
                sndrotate();
            }
            return;
        }
        if (curcol != Pilot.Col)
        {
            if ((frames & 3) == 0)
            {
                if (trymove((Pilot.Col < curcol) ? -1 : 1, 0))
                {
                    sndmove();
                }
                else
                {
                    Pilot.Col = curcol;
                }
            }
            return;
        }
        fall();
    }

    // ---- the keys ------------------------------------------------------------

    // The next key as it comes, a press or a release, or NoKey: the one
    // read and kept first.
    Key take()
    {
        if (waiting != Key.NoKey)
        {
            Key k = waiting;
            waiting = Key.NoKey;
            return k;
        }
        if (Keyboard.IsAvailable)
        {
            return Keyboard.ReadKey();
        }
        return Key.NoKey;
    }

    // A release (Keyboard.Releases): the key noted up, and while the other
    // way is still down, that way moves again from the start of its wait.
    released(Key k)
    {
        Key up = k & Key.Mask;
        if (up == Key.Left)
        {
            heldl = false;
        }
        else if (up == Key.Right)
        {
            heldr = false;
        }
        else if (up == Key.Down)
        {
            heldd = false;
        }
        if (((up == Key.Left) || (up == Key.Right)) && (shiftd != 0))
        {
            shiftd = 0;
            if (heldr)
            {
                shiftd = 1;
            }
            if (heldl)
            {
                shiftd = shiftd - 1;
            }
            shiftn = SHIFTWAIT;
        }
    }

    // The next key pressed, or NoKey: a release on the way is noted and
    // never a key, so letting go of p does not end the pause it began.
    Key nextkey()
    {
        loop
        {
            Key k = take();
            if ((k & Key.Release) == Key.NoKey)
            {
                return k;
            }
            released(k);
        }
    }

    // Whether a key pressed is waiting, the releases ahead of it noted.
    bool keywaits()
    {
        loop
        {
            Key k = take();
            if (k == Key.NoKey)
            {
                return false;
            }
            if ((k & Key.Release) == Key.NoKey)
            {
                waiting = k;
                return true;
            }
            released(k);
        }
    }

    bool isquit(Key k)
    {
        return (k == Key.q) || (k == Key.Q) || (k == Key.Escape);
    }

    // The keymap, in one place: Space rotates, the biggest key for the
    // commonest act, and Up with it; Enter drops.
    act(Key k)
    {
        if (demo)
        {
            if (isquit(k))
            {
                quitting = true;
            }
            return;
        }
        if (k == Key.Left)
        {
            if (ups && heldl)
            {
                return;              // the keyboard's repeat: the hold moves it
            }
            heldl = ups;
            shiftd = -1;
            shiftn = SHIFTWAIT;
            if (trymove(-1, 0))
            {
                sndmove();
            }
        }
        else if (k == Key.Right)
        {
            if (ups && heldr)
            {
                return;
            }
            heldr = ups;
            shiftd = 1;
            shiftn = SHIFTWAIT;
            if (trymove(1, 0))
            {
                sndmove();
            }
        }
        else if ((k == Key.Space) || (k == Key.Up))
        {
            if (tryrotate())
            {
                sndrotate();
            }
        }
        else if (k == Key.Down)
        {
            if (ups && heldd)
            {
                return;
            }
            heldd = ups;
            dropn = DROPRATE;
            fall();
        }
        else if (k == Key.Enter)
        {
            harddrop();
        }
        else if ((k == Key.p) || (k == Key.P))
        {
            pausing = true;
        }
        else if ((k == Key.m) || (k == Key.M))
        {
            sndon = !sndon;
            if (sndon)
            {
                sndmove();
            }
            else
            {
                Noise.Hush();
            }
            Look.SoundLine(soundstate());
        }
        else if (isquit(k))
        {
            quitting = true;
        }
    }

    // Once a frame, the keys held: Left or Right moves the piece a column
    // once it has waited, and Down drops it a row.
    holding()
    {
        if ((shiftd != 0) && (heldl || heldr))
        {
            if (shiftn > 1)
            {
                shiftn--;
            }
            else
            {
                shiftn = SHIFTRATE;
                if (trymove(shiftd, 0))
                {
                    sndmove();
                }
            }
        }
        if (heldd)
        {
            if (dropn > 1)
            {
                dropn--;
            }
            else
            {
                dropn = DROPRATE;
                fall();
            }
        }
    }

    // ---- the frames ----------------------------------------------------------

    // A frame of two ticks, 20 ms: the wait for its tick, the sound's
    // frames due, then the batch of the screen sent and another opened.
    // A frame more than ten ticks late starts the count again, put a tick
    // later when it must be to stay on the sound's beat.
    frame()
    {
        long now = Time.Millis;
        if (due > now)
        {
            Time.Delay(uint(due - now));
            now = Time.Millis;
        }
        bool late = now > due + 100;
        if (late)
        {
            due = now;               // more than ten ticks late: the count starts again
        }
        due = due + 20;
        Noise.Run(now);
        if (late && (((due - Noise.Due) % 20) != 0))
        {
            due = due + 10;          // on the sound's beat, a tick later
        }
        Screen.Resume(false);
        frames++;
        Screen.Suspend();
    }

    // Standing, nothing moves: what waits sent, the sound's last word
    // written, and a read waits for the key, which is kept.
    standby()
    {
        Screen.Resume(false);
        Noise.Frame();
        waiting = Keyboard.ReadKey();
        Screen.Suspend();
    }

    // Gravity counts ticks, two a frame, to the level's period; a frame's
    // keys are acted on in order, and wait while full rows flash, while
    // the game stands paused, and once it is over.
    play()
    {
        int ticks = 0;
        int aimed = -1;
        tune();
        dirty(0, 19);
        repaint();
        while (!gameover && !quitting)
        {
            if (paused && !keywaits())
            {
                standby();
            }
            frame();
            tune();
            if (demo && (frames >= 3000))
            {
                break;
            }
            if (flashing > 0)
            {
                flashing--;
                if ((flashing == 0) || keywaits())
                {
                    flashing = 0;
                    settle();
                    repaint();
                }
                continue;
            }
            if (pausing)
            {
                pausing = false;
                pausegame();
                continue;
            }
            if (paused)
            {
                if (nextkey() != Key.NoKey)
                {
                    paused = false;
                    dirty(0, 19);
                    repaint();
                }
                continue;
            }
            Key k = nextkey();
            while ((k != Key.NoKey) && (flashing == 0) && !pausing && !quitting)
            {
                act(k);
                k = ((flashing == 0) && !pausing) ? nextkey() : Key.NoKey;
            }
            if (ups && (flashing == 0) && !pausing && !gameover)
            {
                holding();
            }
            if (demo && (flashing == 0) && !gameover)
            {
                if (aimed != spawns)
                {
                    Pilot.Aim(board, currot, curcol);    // a frame of its own: the lock's
                    aimed = spawns;
                }
                else if (Pilot.Searching)
                {
                    Pilot.Step(board, curpiece, currow);
                }
                else
                {
                    steer();
                }
            }
            ticks = ticks + 2;
            if ((ticks >= droprate()) && (flashing == 0) && !pausing && !gameover)
            {
                ticks = 0;
                fall();
            }
            repaint();
        }
        if (gameover)
        {
            // The board, and a frame after it its banner, until a key; the
            // demo's for three seconds. The frames go on while the end
            // still sounds; then a read waits for the key.
            frame();
            Look.Banner(true);
            forget(9);
            uint n = 0;
            while (!quitting && (nextkey() == Key.NoKey))
            {
                if (demo && (n >= 150))
                {
                    break;
                }
                if (demo || (n < 2) || Noise.Busy)
                {
                    frame();
                    n++;
                    continue;
                }
                standby();
            }
        }
    }

    // ---- the end ---------------------------------------------------------

    string points(int hundreds)
    {
        if (hundreds == 0)
        {
            return "0";
        }
        return hundreds.ToString() + "00";
    }

    // The game, from its arguments to its last line.
    Run()
    {
        int seed = 1;
        if (!Args.Read(ref seed, ref startlevel, ref demo))
        {
            IO.WriteLn("usage: tetris [-d] [-s seed] [-l level]");
            Diagnostics.SetError(2);
            return;
        }
        randstate = uint(seed);
        level = startlevel;
        paneldirty = true;
        uint i;
        for (i = 0; i < 320; i++)
        {
            seen[i] = SEEN;
        }
        waiting = Key.NoKey;
        if (!demo)
        {
            Keyboard.Releases = true;
            ups = Keyboard.Releases;
        }
        Look.Glyphs();
        Screen.ShowCursor = false;
        Screen.Clear();
        Screen.Suspend();
        Look.Furniture(soundstate());
        Screen.Resume(false);
        nextpiece = randn(7);
        spawn();
        due = Time.Millis + 20;
        Screen.Suspend();
        play();
        Screen.Resume(false);
        Screen.Clear();
        Screen.ShowCursor = true;
        IO.WriteLn("score " + points(score) + " lines " + lines.ToString());
    }
}

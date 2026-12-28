unit Show
{
    // What a tune is doing, on the screen while it plays: a spectrum of its notes, a level, a note and a
    // frequency for each voice, the noise and the envelope, a keyboard and the time. All of it is read from
    // the chip's registers as the file leaves them (Tune.Regs), as Ken's jukebox does; nothing here is heard.
    //
    // The spectrum is a column a semitone, C1 to D#7, 12 rows of 8 steps. A voice raises its note's
    // column to its level, and the two either side to five eighths and a quarter of it; noise raises the
    // top columns by random heights. A column falls 6 steps an update, and the line at its peak waits 8
    // updates before it falls 3 a time. Only what has changed is drawn.
    //
    // Tune.Pump is called between the parts of an update, so the music keeps its time.

    uses "../System/Definitions"
    uses "../System/Long"
    uses "Cells"
    uses "Glyphs"
    uses "Tune"

    // Zero page: 0xB0 to 0xDF. Three bytes are one for each voice.
    const byte level   = 0xB0;          // 0-15 now, 0 when neither its tone nor its noise is on
    const byte note    = 0xB3;          // 0 (C1) to 75 (D#7)
    const byte tone    = 0xB6;          // not 0: on
    const byte noise   = 0xB9;
    const byte meter   = 0xBC;          // the level shown, 0-255, falling
    const byte meterAt = 0xBF;          // and as it is on the screen
    const byte periodL = 0xC2;          // what its line shows
    const byte periodH = 0xC5;
    const byte mix     = 0xC8;          // bit 0 tone, 1 noise, 2 envelope, 3 heard
    const byte marked  = 0xCB;          // the column its letter is under, 0xFF none
    const byte ch      = 0xCE;          // the voice
    const byte col     = 0xCF;
    const byte low     = 0xD0;          // scratch
    const byte top     = 0xD1;
    const byte part    = 0xD2;
    const byte more    = 0xD3;
    const byte seed    = 0xD4;          // 2 bytes
    const byte noiseAt = 0xD6;          // the noise's period and the envelope as they are on the screen
    const byte shapeAt = 0xD7;          // 3 bytes
    const byte keyAt   = 0xDA;          // the key each voice lights, 0xFF none, as it is on the screen
    const byte key     = 0xDD;          // and now

    // Memory: 80 bytes a table, one for each column
    const uint height  = 0x7000;        // 0-96
    const uint peak    = 0x7050;
    const uint hold    = 0x70A0;        // updates before the peak falls
    const uint heightAt = 0x7100;       // as they are on the screen
    const uint peakAt  = 0x7150;
    const uint target  = 0x71A0;
    const uint lit     = 0x7200;        // the voice, 1-3, lighting each of the keyboard's 60 keys
    const uint Digits  = 0x7240;        // 8 bytes: Decimal's and Minutes'
    const uint secondsAt = 0x7248;      // 2
    const uint pausedAt = 0x724A;
    const uint filled  = 0x724B;

    // The rows
    const byte titleRow = 2;
    const byte boxTop   = 3;
    const byte foot     = 15;           // the spectrum's lowest
    const byte marks    = 16;
    const byte boxFoot  = 17;
    const byte voices   = 19;
    const byte envRow   = 23;
    const byte keysRow  = 25;
    const byte keysLeft = 5;
    const byte Time     = 28;
    const byte Help     = 29;
    const byte Line     = 10;           // the progress line's first column
    const byte meterLeft = 3;

    // The tone periods between the notes at the chip's 2 MHz: above the first is C1, below the last D#7.
    const byte[] edgesL =
    {
        0x81, 0xB1, 0xEC, 0x33, 0x83, 0xDE, 0x42, 0xAE, 0x23, 0xA0, 0x24, 0xAF, 0x41, 0xD9, 0x76, 0x19,
        0xC2, 0x6F, 0x21, 0xD7, 0x92, 0x50, 0x12, 0xD8, 0xA0, 0x6C, 0x3B, 0x0D, 0xE1, 0xB7, 0x90, 0x6C,
        0x49, 0x28, 0x09, 0xEC, 0xD0, 0xB6, 0x9E, 0x86, 0x70, 0x5C, 0x48, 0x36, 0x24, 0x14, 0x05, 0xF6,
        0xE8, 0xDB, 0xCF, 0xC3, 0xB8, 0xAE, 0xA4, 0x9B, 0x92, 0x8A, 0x82, 0x7B, 0x74, 0x6E, 0x67, 0x62,
        0x5C, 0x57, 0x52, 0x4D, 0x49, 0x45, 0x41, 0x3D, 0x3A, 0x37, 0x34,
    };
    const byte[] edgesH =
    {
        0x0E, 0x0D, 0x0C, 0x0C, 0x0B, 0x0A, 0x0A, 0x09, 0x09, 0x08, 0x08, 0x07, 0x07, 0x06, 0x06, 0x06,
        0x05, 0x05, 0x05, 0x04, 0x04, 0x04, 0x04, 0x03, 0x03, 0x03, 0x03, 0x03, 0x02, 0x02, 0x02, 0x02,
        0x02, 0x02, 0x02, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    };
    const byte[] levelRows = { 0, 6, 13, 19, 26, 32, 38, 45, 51, 58, 64, 70, 77, 83, 90, 96 };
    const string names     = "C C#D D#E F F#G G#A A#B ";
    const byte[] whites    = { 0, 2, 4, 5, 7, 9, 11 };
    const byte[] powersL   = { 100000 % 256, 10000 % 256, 1000 % 256, 100, 10 };
    const byte[] powersM   = { 100000 / 256 % 256, 10000 / 256, 1000 / 256, 0, 0 };
    const byte[] powersH   = { 1, 0, 0, 0, 0 };

    // An envelope's picture, four characters, and where each of the 16 shapes has its own
    const byte[] pictures =
    {
        Glyphs.Down, Glyphs.Low, Glyphs.Low, Glyphs.Low,        Glyphs.Up, Glyphs.Low, Glyphs.Low, Glyphs.Low,
        Glyphs.Down, Glyphs.Down, Glyphs.Down, Glyphs.Down,     Glyphs.Down, Glyphs.Low, Glyphs.Low, Glyphs.Low,
        Glyphs.Down, Glyphs.Up, Glyphs.Down, Glyphs.Up,         Glyphs.Down, Glyphs.High, Glyphs.High, Glyphs.High,
        Glyphs.Up, Glyphs.Up, Glyphs.Up, Glyphs.Up,             Glyphs.Up, Glyphs.High, Glyphs.High, Glyphs.High,
        Glyphs.Up, Glyphs.Down, Glyphs.Up, Glyphs.Down,         Glyphs.Up, Glyphs.Low, Glyphs.Low, Glyphs.Low,
    };
    const byte[] pictureOf = { 0, 0, 0, 0, 4, 4, 4, 4, 8, 12, 16, 20, 24, 28, 32, 36 };

    const string board     = "HOPPER 6502 JUKEBOX";
    const string chip      = "YM2149F  2 MHz  3 voices";
    const string back      = " Back ";
    const string quit      = " Quit ";
    const string noiseText = "noise";
    const string envelope  = "envelope";
    const string period    = "period";
    const string toneOn    = "TONE";
    const string noiseOn   = "NOISE";
    const string envOn     = "ENV";
    const string hertz     = " Hz";
    const string silent    = "---              ";
    const string helpBack  = "p or space pause   Esc back";
    const string helpQuit  = "p or space pause   Esc quit";
    const string machine   = "Hopper 6502";
    const string paused    = "PAUSED";
    const string going     = "      ";

    // ---- what stands while a tune plays ----

    // The screen before the first update. A = 0: Escape leaves jukebox, else it goes back to the list.
    Start()
    {
        PHA
        LDX #0
        loop                            // every table, from height to target
        {
            STZ height, X
            STZ heightAt, X
            INX
            if (Z) { break; }
        }
        LDX #(keyAt - meter - 1)        // and the zero page as on the screen: nothing
        loop
        {
            STZ meter, X
            DEX
            if (MI) { break; }
        }
        LDX #(key + 2 - noiseAt)
        LDA #0xFE                       // but these, which nothing is
        loop
        {
            STA noiseAt, X
            DEX
            if (MI) { break; }
        }
        LDX #2
        loop
        {
            STA periodH, X
            DEX
            if (MI) { break; }
        }
        LDA #0xFF
        STA marked
        STA marked+1
        STA marked+2
        STA secondsAt+1
        STA pausedAt
        LDA #0x5A
        STA seed
        STA seed+1
        Cells.Clear();
        PLA
        PHA
        Header();
        LDA # titleRow
        STA Cells.Row
        LDA #1
        STA Cells.Column
        LDX # Cells.Gold
        Cells.Ink();
        LDA # Glyphs.Note
        Cells.Put();
        INC Cells.Column
        LDA #(Tune.Title % 256)
        LDY #(Tune.Title / 256)
        LDX # Cells.Plain
        Cells.Text();
        LDA # boxTop
        LDX # boxFoot
        Frame();
        LDX # Cells.Label               // C1 to C7
        Cells.Ink();
        LDA # boxFoot
        STA Cells.Row
        LDA #2
        LDX #'1'
        loop
        {
            STA Cells.Column
            LDA #'C'
            Cells.Put();
            TXA
            Cells.Put();
            LDA Cells.Column
            CLC
            ADC #10
            INX
            CPX #'8'
            if (Z) { break; }
        }
        STZ ch
        loop
        {
            row();
            LDA #1
            STA Cells.Column
            letter();
            LDA # meterLeft
            STA Cells.Column
            LDX # Cells.Track
            Cells.Ink();
            LDA #(Glyphs.Meter + 7)
            LDY #32
            Cells.Repeat();
            INC ch
            LDA ch
            CMP #3
            if (Z) { break; }
        }
        LDA # envRow
        STA Cells.Row
        LDA #3
        STA Cells.Column
        LDA #(noiseText % 256)
        LDY #(noiseText / 256)
        LDX # Cells.Label
        Cells.Text();
        LDA #16
        STA Cells.Column
        LDA #(envelope % 256)
        LDY #(envelope / 256)
        LDX # Cells.Label
        Cells.Text();
        LDA #31
        STA Cells.Column
        LDA #(period % 256)
        LDY #(period / 256)
        LDX # Cells.Label
        Cells.Text();
        LDA # Time
        STA Cells.Row
        LDA #(Line + Tune.Marks + 2)
        STA Cells.Column
        LDA Tune.Length
        LDX Tune.Length+1
        Minutes();
        LDX # Cells.Plain
        number();
        INC Cells.Row
        LDA #3
        STA Cells.Column
        LDX # Cells.Dim
        PLA
        if (NZ)
        {
            LDA #(helpBack % 256)
            LDY #(helpBack / 256)
        }
        else
        {
            LDA #(helpQuit % 256)
            LDY #(helpQuit / 256)
        }
        Cells.Text();
        LDA #66
        STA Cells.Column
        LDA #(machine % 256)
        LDY #(machine / 256)
        LDX # Cells.Dim
        JMP Cells.Text
    }

    // The top line. A = 0: its button says Quit, else Back.
    Header()
    {
        PHA
        STZ Cells.Row
        STZ Cells.Column
        LDX # Cells.Header
        Cells.Ink();
        LDY #80
        Cells.Spaces();
        STZ Cells.Column
        LDX # Cells.BackB
        Cells.Ink();
        LDA #' '
        Cells.Put();
        LDA # Glyphs.Back
        Cells.Put();
        LDX # Cells.BackB
        PLA
        if (NZ)
        {
            LDA #(back % 256)
            LDY #(back / 256)
        }
        else
        {
            LDA #(quit % 256)
            LDY #(quit / 256)
        }
        Cells.Text();
        LDA #10
        notes();
        INC Cells.Column
        LDA #(board % 256)
        LDY #(board / 256)
        LDX # Cells.HeaderT
        Cells.Text();
        LDA #32
        notes();
        LDA #54
        STA Cells.Column
        LDA #(chip % 256)
        LDY #(chip / 256)
        LDX # Cells.HeaderD
        JMP Cells.Text
    }

    notes()
    {
        STA Cells.Column
        LDX # Cells.HeaderN
        Cells.Ink();
        LDA # Glyphs.Notes
        JMP Cells.Put
    }

    // A box from row A to row X, columns 1 to 78.
    Frame()
    {
        STA Cells.Row
        STX low
        LDX # Cells.Box
        Cells.Ink();
        LDA # Glyphs.TopL
        LDX # Glyphs.TopR
        edge();
        loop
        {
            INC Cells.Row
            LDA #1
            STA Cells.Column
            LDA Cells.Row
            CMP low
            if (Z) { break; }
            LDA # Glyphs.Side
            Cells.Put();
            LDA #78
            STA Cells.Column
            LDA # Glyphs.Side
            Cells.Put();
        }
        LDA # Glyphs.FootL
        LDX # Glyphs.FootR
        JMP edge
    }

    // A row of the box from its left corner A to its right one X.
    edge()
    {
        LDY #1
        STY Cells.Column
        Cells.Put();
        LDA # Glyphs.Across
        LDY #76
        Cells.Repeat();
        TXA
        JMP Cells.Put
    }

    // ---- an update ----

    Update()
    {
        read();
        spectrum();
        STZ ch
        loop
        {
            Tune.Pump();
            row();
            levelMeter();
            words();
            INC ch
            LDA ch
            CMP #3
            if (Z) { break; }
        }
        noiseAndEnvelope();
        Tune.Pump();
        keyboard();
        JMP Tune.Pump
    }

    // The voices now, from the registers.
    read()
    {
        STZ more                           // not 0: the envelope's level is in part
        LDX #0
        loop
        {
            STX ch
            LDA Tune.Regs+7
            EOR #0xFF
            CPX #1
            if (Z) { LSR }
            CPX #2
            if (Z) { LSR  LSR }
            TAY
            AND #1
            STA tone, X
            TYA
            AND #8
            STA noise, X
            ORA tone, X
            if (Z) { STZ level, X }     // neither: a steady output, which is silence
            else
            {
                LDA Tune.Regs+8, X
                AND #0x10
                if (NZ)
                {
                    LDA more
                    if (Z) { INC more  envelopeLevel();  STA part  LDX ch }
                    LDA part
                }
                else { LDA Tune.Regs+8, X }
                AND #0x0F
                STA level, X
            }
            noteOf();
            LDX ch
            STA note, X
            INX
            CPX #3
            if (Z) { return; }
        }
    }

    // Out: A = the note of voice X's tone, by halving; low = its period's low byte and top its high.
    noteOf()
    {
        TXA
        ASL
        TAX
        LDA Tune.Regs, X
        STA low
        LDA Tune.Regs+1, X
        AND #0x0F
        STA top
        LDX #0                          // the least it can be
        LDA #75
        STA col                         // the most
        loop
        {
            CPX col
            if (C) { TXA return; }
            TXA
            CLC
            ADC col
            LSR
            TAY
            LDA edgesL, Y
            CMP low
            LDA edgesH, Y
            SBC top
            if (NC) { STY col }         // longer than the edge: this note or below
            else { INY  TYA  TAX }
        }
    }

    // Out: A = the envelope's level, 0-15: its shape run from the last write to register 13 at 2 MHz /
    // (256 x its period) a ramp of 32 steps, 2,500 / its period steps in a hundredth of a second. One faster than
    // that shows as its mean.
    envelopeLevel()
    {
        LDA Tune.Regs+13
        AND #0x0F
        CMP #4
        if (NC) { LDA #9 }
        CMP #8
        if (NC) { LDA #15 }
        STA low
        LSR
        if (NC)                         // it goes on: 8, 10, 12, 14
        {
            LDA Tune.Regs+12
            if (Z)
            {
                LDA Tune.Regs+11
                CMP #79
                if (NC) { LDA #8 return; }
            }
        }
        SEC
        LDA Tune.Time
        SBC Tune.Struck
        STA ZP.NEXT0
        LDA Tune.Time+1
        SBC Tune.Struck+1
        STA ZP.NEXT1
        LDA Tune.Time+2
        SBC Tune.Struck+2
        STA ZP.NEXT2
        STZ ZP.NEXT3
        LDA #(2500 % 256)
        STA ZP.TOP0
        LDA #(2500 / 256)
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Mul();
        LDA Tune.Regs+11
        STA ZP.TOP0
        LDA Tune.Regs+12
        STA ZP.TOP1
        ORA ZP.TOP0
        if (Z) { INC ZP.TOP0 }
        Long.Div();
        LDA low
        LSR
        if (C)                          // it goes once: 9, 11, 13, 15
        {
            LDA ZP.NEXT0
            AND #0xE0
            ORA ZP.NEXT1
            ORA ZP.NEXT2
            ORA ZP.NEXT3
            if (NZ)
            {
                LDA low
                CMP #11
                if (NZ) { CMP #13 }
                if (Z) { LDA #15 return; }
                LDA #0
                return;
            }
            LDA low
            CMP #13                     // 13 and 15 go up
        }
        else
        {
            LDY #0
            LDA ZP.NEXT0
            AND #0x20                   // the second ramp of two
            if (NZ) { INY }
            LDA low
            switch (A)
            {
                case 8:  { LDY #0 }
                case 12: { LDY #1 }
                case 14: { TYA  EOR #1  TAY }
            }
            CPY #1                      // C: it goes up
        }
        LDA ZP.NEXT0
        if (NC) { EOR #0x1F }
        AND #0x1F
        LSR
    }

    // ---- the spectrum ----

    spectrum()
    {
        LDX #75
        loop
        {
            STZ target, X
            DEX
            if (MI) { break; }
        }
        LDX #2
        loop
        {
            STX ch
            LDY level, X
            LDA levelRows, Y
            if (NZ)
            {
                STA low
                LDA tone, X
                if (NZ)
                {
                    LDA low
                    LSR
                    STA top
                    LSR
                    STA part               // a quarter
                    LSR
                    CLC
                    ADC top
                    STA top               // five eighths
                    LDY note, X
                    LDA low
                    raise();
                    DEY
                    LDA top
                    raise();
                    DEY
                    LDA part
                    raise();
                    INY
                    INY
                    INY
                    LDA top
                    raise();
                    INY
                    LDA part
                    raise();
                }
                LDA noise, X
                if (NZ)
                {
                    LDY level, X
                    LDA levelRows, Y
                    STA part
                    LSR
                    STA low               // up to half of it off
                    LDA Tune.Regs+6
                    AND #0x1F
                    LSR
                    EOR #0xFF
                    SEC
                    ADC #60             // 60 - the period / 2
                    TAY
                    loop
                    {
                        random();
                        AND low
                        EOR #0xFF
                        SEC
                        ADC part
                        raise();
                        INY
                        CPY #76
                        if (Z) { break; }
                    }
                }
            }
            LDX ch
            DEX
            if (MI) { break; }
        }
        STZ col
        loop
        {
            LDX col
            LDA height, X
            SEC
            SBC #6
            if (NC) { LDA #0 }
            CMP target, X
            if (NC) { LDA target, X }
            STA height, X
            CMP peak, X
            if (C)
            {
                STA peak, X
                LDA #8
                STA hold, X
            }
            else
            {
                LDY hold, X
                if (NZ) { DEC hold, X }
                else
                {
                    LDA peak, X
                    SEC
                    SBC #3
                    if (NC) { LDA #0 }
                    CMP height, X
                    if (NC) { LDA height, X }
                    STA peak, X
                }
            }
            column();
            INC col
            LDA col
            CMP #76
            if (Z) { return; }
            AND #15
            if (Z) { Tune.Pump(); }
        }
    }

    // target of column Y is A at least. Preserves X and Y.
    raise()
    {
        CPY #76
        if (C) { return; }              // off either end
        CMP target, Y
        if (NC) { return; }
        STA target, Y
    }

    // Out: A = a random byte (a 16-bit xorshift: 7, 9, 8). Preserves X and Y.
    random()
    {
        LDA seed+1
        LSR
        LDA seed
        ROR
        EOR seed+1
        STA seed+1
        ROR
        EOR seed
        STA seed
        EOR seed+1
        STA seed+1
    }

    // Column col, X too: from its old top to its new one, and its peaks, where they have changed.
    column()
    {
        LDA height, X
        CMP heightAt, X
        if (Z)
        {
            LDA peak, X
            CMP peakAt, X
            if (Z) { return; }
        }
        LDA height, X                   // low and top = the lower and higher of the tops, as rows from 1
        rows();
        STA low
        LDA heightAt, X
        rows();
        STA top
        CMP low
        if (NC)
        {
            LDY low
            STA low
            STY top
        }
        LDA low
        if (Z) { INC low }
        LDY low
        loop
        {
            CPY top
            if (NZ) { if (C) { break; } }
            cell();
            INY
        }
        LDX col
        LDA peak, X
        rows();
        alone();
        LDA peakAt, X
        rows();
        alone();
        LDA height, X
        STA heightAt, X
        LDA peak, X
        STA peakAt, X
    }

    // The row, from 1, that a height of A comes to; 0 none.
    rows()
    {
        CLC
        ADC #7
        LSR
        LSR
        LSR
    }

    // Row A of the column drawn, unless it is 0 or in the rows drawn. Out: X = col.
    alone()
    {
        TAY
        if (NZ)
        {
            CPY low
            if (NC) { cell(); }
            else
            {
                CPY top
                if (NZ) { if (C) { cell(); } }
            }
        }
        LDX col
    }

    // Row Y (from 1 at the foot) of column col. Preserves Y.
    cell()
    {
        TYA
        EOR #0xFF
        SEC
        ADC #(foot + 1)
        STA Cells.Row
        LDX col
        INX
        INX
        STX Cells.Column
        DEX
        DEX
        TYA
        DEC A
        STA part                           // the row from 0: its colour
        LDA height, X
        LSR
        LSR
        LSR
        CMP part
        if (NZ)
        {
            if (C)
            {
                LDA #(Glyphs.Bar + 7)
                JMP green
            }
        }
        else
        {
            LDA height, X
            AND #7
            if (NZ)
            {
                CLC
                ADC #(Glyphs.Bar - 1)
                JMP green
            }
        }
        LDA peak, X
        if (NZ)
        {
            DEC A
            STA more
            LSR
            LSR
            LSR
            CMP part
            if (Z)
            {
                LDX # Cells.White
                Cells.Ink();
                LDA more
                AND #7
                ORA # Glyphs.Peak
                JMP Cells.Put
            }
        }
        LDA #' '
        JMP green
    }

    // Character A in row part's colour.
    green()
    {
        PHA
        LDX part
        Cells.Ink();
        PLA
        JMP Cells.Put
    }

    // ---- the voices ----

    // Cells.Row = voice ch's.
    row()
    {
        LDA ch
        CLC
        ADC # voices
        STA Cells.Row
    }

    // Voice ch's letter in its colour.
    letter()
    {
        LDA ch
        PHA
        CLC
        ADC # Cells.VoiceA
        TAX
        Cells.Ink();
        PLA
        CLC
        ADC #'A'
        JMP Cells.Put
    }

    // Voice ch's level falls 16 an update; its cells between the old and the new drawn.
    levelMeter()
    {
        LDX ch
        LDA level, X
        STA low
        ASL
        ASL
        ASL
        ASL
        ORA low                           // x 17
        STA low
        LDA meter, X
        SEC
        SBC #16
        if (NC) { LDA #0 }
        CMP low
        if (NC) { LDA low }
        STA meter, X
        STA part
        CMP meterAt, X
        if (Z) { return; }
        LDY meterAt, X
        STA meterAt, X
        STY top                           // low and top: the lower and the higher
        STA low
        CMP top
        if (C)
        {
            STY low
            STA top
        }
        DEC top
        LSR top
        LSR top
        LSR top
        LDA low
        LSR
        LSR
        LSR
        STA low
        LSR part                           // cell part >> 3 is lit part & 7 dots wide
        ROR more
        LSR part
        ROR more
        LSR part
        ROR more
        loop
        {
            LDA low
            CLC
            ADC # meterLeft
            STA Cells.Column
            LDX # Cells.Track
            LDY #(Glyphs.Meter + 7)
            LDA low
            CMP part
            if (Z)
            {
                LDA more
                LSR
                LSR
                LSR
                LSR
                LSR
                if (NZ)
                {
                    PHA
                    colour();
                    PLA
                    CMP #7
                    if (Z)              // 255 is all of the last
                    {
                        LDY low
                        CPY #31
                        if (Z) { LDA #8 }
                    }
                    CLC
                    ADC #(Glyphs.Meter - 1)
                    TAY
                }
            }
            else { if (NC) { colour(); } }
            Cells.Ink();
            TYA
            Cells.Put();
            LDA low
            CMP top
            if (C) { return; }
            INC low
        }
    }

    // X = the colour of the meters' cell low: low x 3 / 8. Preserves Y.
    colour()
    {
        LDA low
        ASL
        ADC low                           // C is clear
        LSR
        LSR
        LSR
        TAX
    }

    // Voice ch's note, frequency and what is on, when they have changed, and its letter under the spectrum. The note
    // is dim while the voice is silent, so a staccato line does not flicker.
    words()
    {
        LDX ch
        LDA tone, X
        STA part                           // bit 0
        LDA noise, X
        if (NZ) { LDA #2  TSB part }
        LDA Tune.Regs+8, X
        AND #0x10
        LSR
        LSR
        TSB part
        LDA level, X
        if (NZ) { LDA #8  TSB part }
        TXA
        ASL
        TAY
        LDA Tune.Regs, Y
        STA low
        LDA Tune.Regs+1, Y
        AND #0x0F
        STA top
        CMP periodH, X
        if (Z)
        {
            LDA low
            CMP periodL, X
            if (Z)
            {
                LDA part
                CMP mix, X
                if (Z) { JMP under }
            }
        }
        LDA low
        STA periodL, X
        LDA top
        STA periodH, X
        LDA part
        STA mix, X
        LDA #37
        STA Cells.Column
        LDA low                           // a period of 0 or 1 no tune plays
        LSR
        ORA top
        if (NZ) { LDA part  AND #1 }
        if (Z)
        {
            LDA #(silent % 256)
            LDY #(silent / 256)
            LDX # Cells.Dim
            Cells.Text();
        }
        else
        {
            LDA # Cells.Dim
            LDX part
            CPX #8
            if (C)
            {
                LDA ch
                ADC #(Cells.VoiceA - 1) // C is set
            }
            TAX
            Cells.Ink();
            noteName();
            LDX # Cells.Dim
            LDA part
            CMP #8
            if (C) { LDX # Cells.Plain }
            frequency();
        }
        LDA #54
        STA Cells.Column
        LDA #1
        colourIf();
        LDA #(toneOn % 256)
        LDY #(toneOn / 256)
        Cells.Text();
        INC Cells.Column
        LDA #2
        colourIf();
        LDA #(noiseOn % 256)
        LDY #(noiseOn / 256)
        Cells.Text();
        INC Cells.Column
        LDA #4
        colourIf();
        LDA #(envOn % 256)
        LDY #(envOn / 256)
        Cells.Text();
        LDX ch
        LDY #0xFF                       // where its letter goes now
        LDA part
        AND #9
        CMP #9
        if (Z)
        {
            LDY note, X
            CPY #76
            if (C) { LDY #0xFF }
        }
        TYA
        CMP marked, X
        if (NZ)
        {
            LDY marked, X
            STA marked, X
            CPY #0xFF
            if (NZ)
            {
                INY
                INY
                STY Cells.Column
                LDA # marks
                STA Cells.Row
                LDX # Cells.Plain
                Cells.Ink();
                LDA #' '
                Cells.Put();
            }
        }
        JMP under
    }

    // Voice ch's letter under its note.
    under()
    {
        LDX ch
        LDA marked, X
        if (MI) { return; }
        INC A
        INC A
        STA Cells.Column
        LDA # marks
        STA Cells.Row
        JMP letter
    }

    // X = the voice's colour if bit A of part is set, else dim.
    colourIf()
    {
        LDX # Cells.Dim
        AND part
        if (Z) { return; }
        LDA ch
        CLC
        ADC # Cells.VoiceA
        TAX
    }

    // Voice ch's note, 4 columns: "C#4 ".
    noteName()
    {
        LDX ch
        LDA note, X
        LDX #'1'
        loop
        {
            CMP #12
            if (NC) { break; }
            SBC #12
            INX
        }
        ASL
        TAY
        LDA names, Y
        Cells.Put();
        LDA names+1, Y
        CMP #' '
        if (Z)
        {
            TXA
            Cells.Put();
            LDA #' '
            JMP Cells.Put
        }
        Cells.Put();
        TXA
        JMP Cells.Put
    }

    // 125000 / the period (top, low), to a tenth, in colours X.
    frequency()
    {
        PHX
        LDA #41
        STA Cells.Column
        LDA low
        STA ZP.TOP0
        LDA top
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDA #(1250000 % 256)
        STA ZP.NEXT0
        LDA #(1250000 / 256 % 256)
        STA ZP.NEXT1
        LDA #(1250000 / 65536)
        STA ZP.NEXT2
        STZ ZP.NEXT3
        Long.Div();
        Decimal();
        PLX
        Cells.Ink();
        LDA #' '
        Cells.Put();
        LDX #0
        loop
        {
            LDA Digits, X
            Cells.Put();
            INX
            CPX #5
            if (Z) { break; }
        }
        LDA #'.'
        Cells.Put();
        LDA Digits+5
        Cells.Put();
        LDY #0
        loop
        {
            LDA hertz, Y
            if (Z) { return; }
            Cells.Put();
            INY
        }
    }

    // NEXT's low 3 bytes, below a million, as 6 digits and a 0 in Digits, spaces before the first.
    Decimal()
    {
        LDX #0
        LDY #' '                        // what a 0 is, until there has been a digit
        STY Digits+7
        loop
        {
            LDA #'0'
            STA Digits, X
            loop
            {
                LDA ZP.NEXT0
                CMP powersL, X
                LDA ZP.NEXT1
                SBC powersM, X
                LDA ZP.NEXT2
                SBC powersH, X
                if (NC) { break; }
                LDA ZP.NEXT0
                SBC powersL, X          // C is set
                STA ZP.NEXT0
                LDA ZP.NEXT1
                SBC powersM, X
                STA ZP.NEXT1
                LDA ZP.NEXT2
                SBC powersH, X
                STA ZP.NEXT2
                INC Digits, X
                LDY #'0'
            }
            LDA Digits, X
            CMP #'0'
            if (Z) { TYA  STA Digits, X }
            INX
            CPX #5
            if (Z) { break; }
        }
        LDA ZP.NEXT0
        ORA #'0'
        STA Digits, X
        STZ Digits+6
    }

    // The digits from Y on, in colours X.
    From()
    {
        TYA
        CLC
        ADC #(Digits % 256)
        LDY #(Digits / 256)
        JMP Cells.Text
    }

    // X:A seconds as m:ss in Digits, the minutes to 99.
    Minutes()
    {
        STA ZP.NEXT0
        STX ZP.NEXT1
        LDY #0
        loop
        {
            LDA ZP.NEXT0
            CMP #60
            LDA ZP.NEXT1
            SBC #0
            if (NC) { break; }
            CPY #99
            if (Z) { break; }
            LDA ZP.NEXT0
            SEC
            SBC #60
            STA ZP.NEXT0
            if (NC) { DEC ZP.NEXT1 }
            INY
        }
        TYA
        LDX #0
        CMP #10
        if (C) { two(); }
        else
        {
            ORA #'0'
            STA Digits
            INX
        }
        LDA #':'
        STA Digits, X
        INX
        LDA ZP.NEXT0
        two();
        STZ Digits, X
    }

    // A, below 100, as two digits at X, and X on.
    two()
    {
        LDY #'0'
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INY
        }
        ORA #'0'
        PHA
        TYA
        STA Digits, X
        PLA
        STA Digits+1, X
        INX
        INX
    }

    // Digits in colours X.
    number()
    {
        LDA #(Digits % 256)
        LDY #(Digits / 256)
        JMP Cells.Text
    }

    // ---- the noise and the envelope ----

    noiseAndEnvelope()
    {
        LDA # envRow
        STA Cells.Row
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        LDA Tune.Regs+6
        AND #0x1F
        CMP noiseAt
        if (NZ)
        {
            STA noiseAt
            STA ZP.NEXT0
            Decimal();
            LDA #9
            STA Cells.Column
            LDX # Cells.Plain
            LDY #4
            From();
        }
        LDX #2
        loop
        {
            LDA Tune.Regs+11, X
            CMP shapeAt, X
            if (NZ) { break; }
            DEX
            if (MI) { return; }
        }
        LDX #2
        loop
        {
            LDA Tune.Regs+11, X
            STA shapeAt, X
            DEX
            if (MI) { break; }
        }
        LDA #25
        STA Cells.Column
        LDX # Cells.Envelope
        Cells.Ink();
        LDA Tune.Regs+13
        AND #0x0F
        TAX
        LDY pictureOf, X
        LDX #4
        loop
        {
            LDA pictures, Y
            Cells.Put();
            INY
            DEX
            if (Z) { break; }
        }
        LDA Tune.Regs+11
        STA ZP.NEXT0
        LDA Tune.Regs+12
        STA ZP.NEXT1
        STZ ZP.NEXT2
        Decimal();
        LDA #38
        STA Cells.Column
        LDX # Cells.Plain
        LDY #1
        JMP From
    }

    // ---- the keyboard ----

    // 35 white keys two columns wide, C2 to B6, each lit in the colour of the voice that sounds it. A black key is on the
    // right of the white one before it and the left of the one after. Drawn when a key changes.
    keyboard()
    {
        LDX #2
        STZ more
        loop
        {
            LDY #0xFF
            LDA tone, X
            if (NZ)
            {
                LDA level, X
                if (NZ)
                {
                    LDA note, X
                    SEC
                    SBC #12
                    CMP #60
                    if (NC) { TAY }
                }
            }
            TYA
            STA key, X
            CMP keyAt, X
            if (NZ) { INC more }
            DEX
            if (MI) { break; }
        }
        LDA more
        if (Z) { return; }
        LDX #59
        loop
        {
            STZ lit, X
            DEX
            if (MI) { break; }
        }
        LDX #2                          // voice A last, over the others
        loop
        {
            LDA key, X
            STA keyAt, X
            if (PL)
            {
                TAY
                TXA
                INC A
                STA lit, Y
            }
            DEX
            if (MI) { break; }
        }
        LDA # keysLeft
        STA Cells.Column
        STZ low                           // the octave's first key
        STZ top                           // which white one of its 7
        loop
        {
            LDA # keysRow
            STA Cells.Row
            LDX top
            LDA whites, X
            CLC
            ADC low
            TAY                         // the key
            LDA lit, Y
            STA part
            LDX top
            if (NZ) { CPX #3 }
            if (Z)
            {
                LDA part
                keyInk();
                LDA # Glyphs.KeyGap
            }
            else
            {
                LDA lit - 1, Y
                blackInk();
                LDA # Glyphs.KeyL
            }
            Cells.Put();
            LDX top
            CPX #2
            if (NZ) { CPX #6 }
            if (Z)
            {
                LDA part
                keyInk();
                LDA #' '
            }
            else
            {
                LDA lit + 1, Y
                blackInk();
                LDA # Glyphs.KeyR
            }
            Cells.Put();
            DEC Cells.Column
            DEC Cells.Column
            INC Cells.Row
            LDA part
            keyInk();
            LDA # Glyphs.KeyGap
            Cells.Put();
            LDA #' '
            Cells.Put();
            INC top
            LDA top
            CMP #7
            if (Z)
            {
                Tune.Pump();
                STZ top
                LDA low
                CLC
                ADC #12
                STA low
                CMP #60
                if (Z) { return; }
            }
        }
    }

    // The colours of white key part beside black key A.
    blackInk()
    {
        ASL
        ASL
        ORA part
        JMP keyInk
    }

    keyInk()
    {
        CLC
        ADC # Cells.Keyboard
        TAX
        JMP Cells.Ink
    }

    // ---- the time ----

    // The progress line is drawn at the next Progress, whatever it shows.
    Stale()
    {
        LDA #0xFF
        STA secondsAt+1
    }

    // The time and the progress line, when they have changed.
    Progress()
    {
        LDA Tune.Paused
        CMP pausedAt
        if (NZ)
        {
            STA pausedAt
            LDA # Time
            STA Cells.Row
            LDA #1
            STA Cells.Column
            LDX # Cells.Button
            Cells.Ink();
            LDA #' '
            Cells.Put();
            LDX # Cells.ButtonP
            LDY # Glyphs.Pause
            LDA Tune.Paused
            if (NZ)
            {
                LDX # Cells.ButtonGo
                LDY # Glyphs.Play
            }
            Cells.Ink();
            TYA
            Cells.Put();
            LDX # Cells.Button
            Cells.Ink();
            LDA #' '
            Cells.Put();
            INC Cells.Row
            LDA #36
            STA Cells.Column
            LDX # Cells.Yellow
            LDA Tune.Paused
            if (NZ)
            {
                LDA #(paused % 256)
                LDY #(paused / 256)
            }
            else
            {
                LDA #(going % 256)
                LDY #(going / 256)
            }
            Cells.Text();
        }
        LDA Tune.Seconds+1
        CMP secondsAt+1
        if (Z)
        {
            LDA Tune.Seconds
            CMP secondsAt
            if (Z) { return; }
        }
        LDA Tune.Seconds
        STA secondsAt
        LDX Tune.Seconds+1
        STX secondsAt+1
        Minutes();
        LDA # Time
        STA Cells.Row
        LDA #5
        STA Cells.Column
        LDX # Cells.Plain
        number();
        LDA Tune.Seconds                // filled = 60 x seconds / the length
        CMP Tune.Length
        LDA Tune.Seconds+1
        SBC Tune.Length+1
        LDA # Tune.Marks
        if (NC)
        {
            STA ZP.TOP0
            STZ ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
            LDA Tune.Seconds
            STA ZP.NEXT0
            LDA Tune.Seconds+1
            STA ZP.NEXT1
            STZ ZP.NEXT2
            STZ ZP.NEXT3
            Long.Mul();
            LDA Tune.Length
            STA ZP.TOP0
            LDA Tune.Length+1
            STA ZP.TOP1
            Long.Div();
            LDA ZP.NEXT0
        }
        STA filled
        LDA # Line
        STA Cells.Column
        LDX # Cells.Played
        Cells.Ink();
        LDY #0
        loop
        {
            LDA # Glyphs.Thick
            CPY filled
            if (Z) { LDA # Glyphs.Head }
            else
            {
                if (C)
                {
                    LDX # Cells.Label
                    Cells.Ink();
                    LDA # Glyphs.Thin
                }
            }
            Cells.Put();
            INY
            CPY # Tune.Marks
            if (Z) { return; }
        }
    }
}

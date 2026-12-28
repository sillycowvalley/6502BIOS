unit Cells
{
    // Character cells on page 1 of the v3 board's video card, for jukebox: each with its own two
    // colours, and the mouse's pointer over one of them. The console's text stays on page 0.
    //
    // The card wants 0.84 us between accesses, 13 cycles at 14.7456 MHz: storing a word's two halves
    // takes that, and slow() waits for it before a read.

    uses "../System/Definitions"
    uses "../Screen/Card"
    uses "Glyphs"

    // Zero page, after Mouse's: 0x64 to 0x74
    const byte Column = 0x64;           // where the next character goes
    const byte Row    = 0x65;
    const byte Edge   = 0x66;           // Text stops at this column
    const byte foreH  = 0x67;           // its colours
    const byte foreL  = 0x68;
    const byte backH  = 0x69;
    const byte backL  = 0x6A;
    const byte glyph  = 0x6B;
    const byte PointX = 0x6C;           // the pointer's cell; the column 0xFF: none is shown
    const byte PointY = 0x6D;
    const byte under  = 0x6E;           // 5 bytes: what is under it: the colours, as above, and the character
    const byte string = 0x73;           // 2 bytes

    // The colours' numbers
    const byte Green     = 0;           // 0-11: the analyser's rows, foot to head
    const byte White     = 12;
    const byte Track     = 13;
    const byte Box       = 14;
    const byte Label     = 15;
    const byte Plain     = 16;
    const byte Dim       = 17;
    const byte Header    = 18;
    const byte HeaderT   = 19;
    const byte HeaderD   = 20;
    const byte Gold      = 21;
    const byte VoiceA    = 22;          // and B and C
    const byte Envelope  = 25;
    const byte Played    = 26;
    const byte Yellow    = 28;
    const byte Keyboard  = 29;          // 29-44: 4 x the black key's voice + the white's
    const byte HeaderN   = 45;
    const byte Chosen    = 46;
    const byte ChosenN   = 47;
    const byte Button    = 49;
    const byte ButtonGo  = 50;
    const byte ButtonP   = 51;
    const byte BackB     = 52;

    const byte[] foresH =
    {
        0x00, 0x02, 0x05, 0x08, 0x0B, 0x0E, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x02, 0x03, 0x09,
        0x0F, 0x05, 0x00, 0x0F, 0x08, 0x0F, 0x0F, 0x04, 0x0F, 0x0C, 0x04, 0x04, 0x0F, 0x02, 0x02, 0x02,
        0x02, 0x0F, 0x0F, 0x0F, 0x0F, 0x04, 0x04, 0x04, 0x04, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F,
        0x00, 0x0F, 0x04, 0x0F, 0x0F,
    };
    const byte[] foresL =
    {
        0xF4, 0xF2, 0xF0, 0xF0, 0xF0, 0xF0, 0xE0, 0xB0, 0x80, 0x50, 0x20, 0x00, 0xFF, 0x23, 0x58, 0x9A,
        0xFF, 0x55, 0x17, 0xFF, 0xAE, 0xC4, 0x4A, 0xCF, 0xC2, 0x8F, 0xCF, 0xF6, 0xC2, 0x22, 0x22, 0x22,
        0x22, 0x4A, 0x4A, 0x4A, 0x4A, 0xCF, 0xCF, 0xCF, 0xCF, 0xC2, 0xC2, 0xC2, 0xC2, 0xC4, 0xFF, 0xC4,
        0x00, 0xFF, 0xF6, 0xC2, 0xFF,
    };
    const byte[] backsH =
    {
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0D, 0x0F, 0x04,
        0x0F, 0x0D, 0x0F, 0x04, 0x0F, 0x0D, 0x0F, 0x04, 0x0F, 0x0D, 0x0F, 0x04, 0x0F, 0x00, 0x02, 0x02,
        0x0C, 0x03, 0x03, 0x03, 0x02,
    };
    const byte[] backsL =
    {
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x17, 0x17, 0x17, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xDD, 0x4A, 0xCF,
        0xC2, 0xDD, 0x4A, 0xCF, 0xC2, 0xDD, 0x4A, 0xCF, 0xC2, 0xDD, 0x4A, 0xCF, 0xC2, 0x17, 0x36, 0x36,
        0xCC, 0x46, 0x46, 0x46, 0x4A,
    };

    // Page 1 blank and shown, with no cursor and no pointer.
    Open()
    {
        LDA #80
        STA Edge
        Clear();
        LDA #0
        STA Card.High                   // the console's next character shows its cursor again
        STA Card.Cursor
        LDA #0x40
        STA Card.High
        LDA #1
        STA Card.Control
    }

    // The console's page again.
    Close()
    {
        LDA Card.Top
        STA Card.High
        LDA #1
        STA Card.Control
    }

    Clear()
    {
        LDA #0xFF
        STA PointX
        LDX # Plain
        Ink();
        STZ Row
        loop
        {
            STZ Column
            LDY #80
            Spaces();
            INC Row
            LDA Row
            CMP #30
            if (Z) { return; }
        }
    }

    // X = the number of the colours of what follows. Preserves X and Y.
    Ink()
    {
        LDA foresH, X
        STA foreH
        LDA foresL, X
        STA foreL
        LDA backsH, X
        STA backH
        LDA backsL, X
        STA backL
    }

    // The text at Y:A from Column on, in colours X, to its 0 or the column Edge.
    Text()
    {
        STA string
        STY string+1
        Ink();
        LDY #0
        loop
        {
            LDA [string], Y
            if (Z) { return; }
            LDX Column
            CPX Edge
            if (C) { return; }
            Put();
            INY
        }
    }

    // Y spaces.
    Spaces()
    {
        LDA #' '
        JMP Repeat
    }

    // Y of character A.
    Repeat()
    {
        loop
        {
            Put();
            DEY
            if (Z) { return; }
        }
    }

    // Character A at Column and Row, in the colours of Ink, and Column on by one. Preserves A, X and Y.
    Put()
    {
        PHA
        STA glyph
        LDA Column
        CMP PointX
        if (Z)
        {
            LDA Row
            CMP PointY
            if (Z)
            {
                PHX
                LDX #4
                loop
                {
                    LDA foreH, X        // the colours and glyph
                    STA under, X
                    DEX
                    if (MI) { break; }
                }
                PLX
                inverse();
                INC Column
                PLA
                return;
            }
        }
        LDA Row
        ORA #0x40
        STA Card.High
        LDA Column
        ASL
        STA Card.Address
        LDA glyph
        ASL
        ASL
        ASL
        ASL
        ORA foreH
        STA Card.High
        LDA foreL
        STA Card.Data
        LDA glyph
        AND #0xF0
        ORA backH
        STA Card.High
        LDA backL
        STA Card.Data
        INC Column
        PLA
    }

    // The pointer to column X, row Y.
    Point()
    {
        CPX PointX
        if (Z)
        {
            CPY PointY
            if (Z) { return; }
        }
        LDA PointX
        if (PL)                         // what is under it, put back
        {
            seek();
            LDA under+4
            ASL
            ASL
            ASL
            ASL
            ORA under
            STA Card.High
            LDA under+1
            STA Card.Data
            LDA under+4
            AND #0xF0
            ORA under+2
            STA Card.High
            LDA under+3
            STA Card.Data
        }
        STX PointX
        STY PointY
        seek();
        slow();
        LDA Card.Data
        STA under+1
        LDA Card.High
        PHA
        AND #0x0F
        STA under
        PLA
        LSR
        LSR
        LSR
        LSR
        STA under+4
        slow();
        LDA Card.Data
        STA under+3
        LDA Card.High
        PHA
        AND #0x0F
        STA under+2
        PLA
        AND #0xF0
        TSB under+4
        JMP inverse
    }

    // The next access is to the pointer's cell. Preserves X and Y.
    seek()
    {
        LDA PointY
        ORA #0x40
        STA Card.High
        LDA PointX
        ASL
        STA Card.Address
    }

    // The pointer's cell: what is under it, its colours changed over. Preserves X and Y.
    inverse()
    {
        seek();
        LDA under+4
        ASL
        ASL
        ASL
        ASL
        ORA under+2
        STA Card.High
        LDA under+3
        STA Card.Data
        LDA under+4
        AND #0xF0
        ORA under
        STA Card.High
        LDA under+1
        STA Card.Data
    }

    // More than the card's 13 cycles.
    slow() noopt
    {
        NOP
        NOP
    }

    // Count characters from First on take the 16 rows each at Y:A.
    Font()
    {
        STA string
        STY string+1
        LDA # Glyphs.First
        STA glyph
        loop
        {
            LDA glyph
            LSR
            LSR
            LSR
            LSR
            ORA #0x80                   // the font
            STA Card.High
            LDA glyph
            ASL
            ASL
            ASL
            ASL
            STA Card.Address
            LDY #0
            loop
            {
                LDA [string], Y
                STA Card.Data
                INY
                CPY #16
                if (Z) { break; }
            }
            TYA
            CLC
            ADC string
            STA string
            if (C) { INC string+1 }
            INC glyph
            LDA glyph
            CMP #(Glyphs.First + Glyphs.Count)
            if (Z) { return; }
        }
    }
}

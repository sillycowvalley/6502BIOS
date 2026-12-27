program Paint
{
    // paint file: draws pictures with the mouse on the v3 board's video card.
    //
    // A picture is 80 x 56 squares in 16 colours, each one of the card's 4,096. A character cell shows two
    // squares, one above the other: the font's upper half block, its foreground the upper square's colour and
    // its background the lower's. The two rows of text below hold the colours and the tools.
    //
    // Everything is drawn on the card's page 1. The console's text stays on page 0 and is there again at the end.
    //
    // A picture file: "PIC1", the 16 colours, two bytes each (red, then green and blue), and the squares
    // row by row, two a byte, the left one in the high half: 2,276 bytes.

    #define CPU_65C02
    #define SMALLCODE

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../Screen/Card"
    uses "../Screen/Mouse"

    const string usage   = "usage: paint file\n";
    const string noCards = "paint: no video card with a mouse and keyboard card\n";
    const string notOne  = "paint: not a picture\n";

    const byte across = 80;             // the picture, in squares
    const byte down   = 56;
    const byte bars   = 28;             // the first row of the text below it

    // Memory above the program. A row of squares is the first 80 bytes of a page, and 128 further on is the row
    // Undo puts back.
    const uint texts    = 0x5C00;       // the two text rows, 80 cells each: characters
    const uint fores    = 0x5D00;       // their colours
    const uint backs    = 0x5E00;
    const uint high     = 0x5F00;       // the colours' red
    const uint low      = 0x5F20;       // their green and blue
    const uint name     = 0x5F40;       // the file's: 64 bytes
    const uint squares  = 0x6000;       // 56 pages
    const uint work     = 0xA000;       // 35 pages: fill's list, and the file
    const uint fileSize = 4 + 32 + 40 * 56;

    // Colours: the picture's 16, then the bars' own
    const byte ink    = 16;
    const byte bar    = 17;
    const byte lit    = 18;             // under the tool in use
    const byte letter = 19;             // the key of a tool
    const byte[] coloursH = { 0xF, 0x0, 0x8, 0xD, 0xF, 0xF, 0x0, 0x8, 0x0, 0x0, 0x7, 0x8, 0xF, 0x8, 0xF, 0xC, 0x0, 0xB, 0xF, 0xC };
    const byte[] coloursL = { 0xFF, 0x00, 0x88, 0x00, 0x80, 0xE0, 0x90, 0xE4, 0xCD, 0x3C, 0xBF, 0x0C, 0x8B, 0x40, 0xCA, 0xCC, 0x00, 0xBB, 0xFF, 0x00 };

    // The tools, 7 columns each, and the keys that choose them
    enum Tool
    {
        Pen = 0, Line = 1, Box = 2, Oval = 3, Fill = 4, Solid = 5, Undo = 6, Clear = 7, Save = 8, Quit = 9,
    }
    const string labels = " Pen    Line   Box    Oval   Fill   Solid  Undo   Clear  Save   Quit  ";
    const string keys   = "plbofducsq";
    const byte[] keyAt  = { 1, 8, 15, 22, 29, 40, 43, 50, 57, 64 };     // where labels has them
    const string magic  = "PIC1";

    const string saved    = "Saved    ";
    const string notSaved = "Not saved";
    const string ask      = "Save? y/n";

    const byte toolColumns = 70;
    const byte mixer       = 70;        // R, G and B, 3 columns each

    // Zero page, after Mouse's
    const byte pointerX = 0x64;         // the square the pointer is on, as it is drawn
    const byte pointerY = 0x65;
    const byte tool     = 0x66;
    const byte solid    = 0x67;         // bit 7: boxes and ovals are filled
    const byte left     = 0x68;         // the buttons' colours
    const byte right    = 0x69;
    const byte colour   = 0x6A;         // the one drawing
    const byte held     = 0x6B;         // the buttons, as they were
    const byte active   = 0x6C;         // the button drawing, 0 none
    const byte quiet    = 0x6D;         // bit 7: plot draws in memory only
    const byte changed  = 0x6E;         // not 0: not saved
    const byte asking   = 0x6F;         // not 0: Save? is asked
    const byte done     = 0x70;
    const byte stale    = 0x74;         // not 0: a colour has changed, to show

    const byte column   = 0x71;         // cell's: which one
    const byte row      = 0x72;
    const byte page     = 0xAB;         // 2 bytes, the low one 0
    const byte foreH    = 0x75;
    const byte foreL    = 0x76;
    const byte backH    = 0x77;
    const byte backL    = 0x78;
    const byte glyph    = 0x79;

    const byte px       = 0x7A;         // plot's: which square
    const byte py       = 0x7B;
    const byte startX   = 0x7C;         // where the button went down
    const byte startY   = 0x7D;
    const byte endX     = 0x7E;         // and the end of what is drawn so far
    const byte endY     = 0x7F;
    const byte x0       = 0x80;         // a shape's corners
    const byte y0       = 0x81;
    const byte x1       = 0x82;
    const byte y1       = 0x83;
    const byte width    = 0x84;         // and its size, less 1
    const byte height   = 0x85;
    const byte stepX    = 0x86;
    const byte stepY    = 0x87;
    const byte error    = 0x88;
    const byte count    = 0x89;
    const byte target   = 0x8A;         // the colour fill replaces
    const byte listed   = 0x8B;         // 2 bytes: the end of fill's list
    const byte from     = 0x8D;         // 2 bytes
    const byte to       = 0x8F;         // 2 bytes
    const byte flag     = 0x91;

    // Oval's numbers, 3 bytes each, signed
    const byte numbers  = 0x92;
    const byte dx       = numbers;
    const byte dy       = numbers + 3;
    const byte err      = numbers + 6;
    const byte twice    = numbers + 9;
    const byte aa       = numbers + 12;
    const byte bb       = numbers + 15;
    const byte fresh    = numbers + 18; // bit 7: its rows y0 and y1 are not drawn yet

    // band's
    const byte next     = 0xA5;         // 2 bytes: the new end
    const byte least    = 0xA7;         // 2 bytes: the rectangle's corners
    const byte most     = 0xA9;         // 2 bytes

    Hopper()
    {
        Args.Count();
        CMP #2
        if (NZ)
        {
            LDA #(usage % 256)
            LDX #(usage / 256)
            JMP fail
        }
        LDA ZP.FLAGS
        AND #(Card.ScreenBit + Card.InputBit)
        CMP #(Card.ScreenBit + Card.InputBit)
        if (NZ)
        {
            LDA #(noCards % 256)
            LDX #(noCards / 256)
            JMP fail
        }
        new();
        load();
        if (NC) { return; }
        begin();
        loop
        {
            Mouse.Next();
            if (C) { report(); continue; }
            LDA stale
            if (NZ) { STZ stale  writeBars();  drawAll();  continue; }
            LDA active
            if (NZ) { band(); continue; }
            Serial.IsBreak();
            if (C) { LDA # Tool.Quit  command(); }
            else
            {
                Serial.IsAvailable();
                if (C) { Serial.WaitForChar();  key(); }
            }
            LDA done
            if (NZ) { break; }
        }
        Mouse.Stop();
        LDA Card.Top                    // the console's page again
        STA Card.High
        LDA #1
        STA Card.Control
        STZ ZP.LastError
    }

    // Prints the message at X:A; the command has failed.
    fail()
    {
        STA ZP.STRL
        STX ZP.STRH
        Print.String();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
    }

    // An empty picture in the first colours, and every variable.
    new()
    {
        LDX #(numbers - pointerX)
        loop
        {
            STZ pointerX, X
            DEX
            if (MI) { break; }
        }
        STZ page
        INC left                        // black on white
        LDX #19
        loop
        {
            LDA coloursH, X
            STA high, X
            LDA coloursL, X
            STA low, X
            DEX
            if (MI) { break; }
        }
        LDA #0
        paper();
        JMP keep
    }

    // The whole picture in colour A.
    paper()
    {
        STA colour
        LDX #(squares / 256)
        loop
        {
            STX page+1
            LDA colour
            LDY #(across - 1)
            loop
            {
                STA [page], Y
                DEY
                if (MI) { break; }
            }
            INX
            CPX #(squares / 256 + down)
            if (Z) { break; }
        }
    }

    // Keeps the picture for Undo.
    keep()
    {
        LDX #(squares / 256)
        LDA #128
        STA to
        loop
        {
            STX page+1
            STX to+1
            LDY #(across - 1)
            loop
            {
                LDA [page], Y
                STA [to], Y
                DEY
                if (MI) { break; }
            }
            INX
            CPX #(squares / 256 + down)
            if (Z) { break; }
        }
    }

    // The picture and the one Undo keeps change places.
    swap()
    {
        LDX #(squares / 256)
        LDA #128
        STA to
        loop
        {
            STX page+1
            STX to+1
            LDY #(across - 1)
            loop
            {
                LDA [page], Y
                PHA
                LDA [to], Y
                STA [page], Y
                PLA
                STA [to], Y
                DEY
                if (MI) { break; }
            }
            INX
            CPX #(squares / 256 + down)
            if (Z) { break; }
        }
    }

    // Page 1 drawn, then shown, with the mouse in the middle.
    begin()
    {
        Mouse.Start();
        LDA Mouse.Column
        STA pointerX
        LDA Mouse.Row
        STA pointerY
        writeBars();
        drawAll();
        LDA #0
        STA Card.High                   // no cursor: the console's next character shows it again
        STA Card.Cursor
        LDA #0x40
        STA Card.High
        LDA #1
        STA Card.Control
    }

    // ---- the screen ----

    drawAll()
    {
        LDX #0
        JMP rows
    }

    drawBars()
    {
        writeBars();
        LDX # bars
        JMP rows
    }

    // The rows from X to the last.
    rows()
    {
        STX row
        loop
        {
            STZ column
            loop
            {
                cell();
                INC column
                LDA column
                CMP # across
                if (Z) { break; }
            }
            INC row
            LDA row
            CMP #30
            if (Z) { break; }
        }
    }

    // The cell at column, row, with the pointer if it is there.
    cell()
    {
        LDY column
        LDA row
        CMP # bars
        if (NC)
        {
            ASL
            ADC #(squares / 256)        // C is clear
            STA page+1
            LDA [page], Y
            TAX
            INC page+1
            LDA [page], Y
            TAY
            LDA #0xDF                   // the upper half
        }
        else
        {
            if (NZ) { TYA  CLC  ADC # across  TAY }
            LDX fores, Y
            LDA backs, Y
            PHA
            LDA texts, Y
            PLY
        }
        STA glyph
        LDA high, X
        STA foreH
        LDA low, X
        STA foreL
        LDA high, Y
        STA backH
        LDA low, Y
        STA backL
        LDA column
        CMP pointerX
        if (Z)
        {
            LDA pointerY
            LSR
            CMP row
            if (Z) { point(); }
        }
        LDA row
        ORA #0x40
        STA Card.High
        LDA column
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
    }

    // The pointer on the cell: the square's colour turned to one far from it, or both colours of a text cell. C is pointerY's
    // bit 0.
    point()
    {
        LDX #0
        LDA pointerY
        LSR
        if (C) { LDX #2 }
        turn();
        LDA row
        CMP # bars
        if (NC) { return; }
        TXA
        EOR #2
        TAX
        JMP turn
    }

    turn()
    {
        LDA foreH, X
        EOR #0x08
        STA foreH, X
        LDA foreL, X
        EOR #0x88
        STA foreL, X
    }

    // The pointer to where the mouse is.
    movePointer()
    {
        LDA pointerX
        STA column
        LDA pointerY
        LSR
        STA row
        LDA Mouse.Column
        STA pointerX
        LDA Mouse.Row
        STA pointerY
        cell();
        JMP pointerCell
    }

    pointerCell()
    {
        LDA pointerX
        STA column
        LDA pointerY
        LSR
        STA row
        JMP cell
    }

    // The two text rows, written in memory.
    writeBars()
    {
        LDX #159
        loop
        {
            LDA #' '
            STA texts, X
            LDA # ink
            STA fores, X
            LDA # bar
            STA backs, X
            CPX #64
            if (NC)                     // the colours, 4 columns each
            {
                TXA
                LSR
                LSR
                STA backs, X
            }
            DEX
            CPX #0xFF
            if (Z) { break; }
        }
        LDA left
        STA backs + 65
        STA backs + 66
        LDA right
        STA backs + 67
        STA backs + 68
        LDX left
        LDA #'R'
        STA texts + mixer
        LDA high, X
        digit();
        STA texts + mixer + 1
        LDA #'G'
        STA texts + mixer + 3
        LDA low, X
        LSR
        LSR
        LSR
        LSR
        digit();
        STA texts + mixer + 4
        LDA #'B'
        STA texts + mixer + 6
        LDA low, X
        AND #0x0F
        digit();
        STA texts + mixer + 7

        LDX #(toolColumns - 1)
        loop
        {
            LDA labels, X
            STA texts + 80, X
            DEX
            if (MI) { break; }
        }
        LDY #9
        loop
        {
            LDX keyAt, Y
            LDA # letter
            STA fores + 80, X
            DEY
            if (MI) { break; }
        }
        LDA tool
        light();
        BIT solid
        if (MI) { LDA # Tool.Solid  light(); }
        LDA asking
        if (NZ)
        {
            LDA #(ask % 256)
            LDX #(ask / 256)
            JMP message
        }
    }

    // A = 0 to 15: its hexadecimal digit. Preserves X.
    digit()
    {
        CMP #10
        if (C) { ADC #6 }               // C is set: 7
        ADC #'0'
    }

    // Tool A shown as in use.
    light()
    {
        STA count
        ASL
        ASL
        ASL
        SEC
        SBC count
        TAX
        LDY #6
        LDA # lit
        loop
        {
            STA backs + 80, X
            INX
            DEY
            if (Z) { break; }
        }
    }

    // The 9 characters at X:A, in the bar's last columns.
    message()
    {
        STA from
        STX from+1
        LDY #8
        loop
        {
            LDA [from], Y
            STA texts + 80 + 71, Y
            DEY
            if (MI) { break; }
        }
    }

    // ---- the mouse and the keys ----

    // A report of the mouse's: the pointer moved, and what its buttons and wheel ask.
    report()
    {
        LDA Mouse.Column
        EOR pointerX
        STA flag
        LDA Mouse.Row
        EOR pointerY
        ORA flag
        if (NZ) { movePointer(); }
        LDA active
        if (NZ)
        {
            LDA tool
            if (Z)                      // the pen follows every report
            {
                LDA endX
                STA startX
                LDA endY
                STA startY
                LDA pointerX
                STA endX
                LDA pointerY
                STA endY
                line();
            }
            LDA Mouse.Buttons
            STA held
            AND active
            if (NZ) { return; }
            LDA tool
            if (NZ) { band(); }
            STZ active
            return;
        }
        LDA held
        EOR #0xFF
        AND Mouse.Buttons
        AND #3
        LDX Mouse.Buttons
        STX held
        TAX
        if (NZ) { press(); }
        LDA Mouse.Wheel
        if (NZ) { JMP wheel }
    }

    // X = the button that went down: bit 0 the left, bit 1 the right.
    press()
    {
        LDA pointerY
        CMP # down
        if (C)
        {
            CMP #(down + 2)
            if (C)
            {
                LDA pointerX
                LDX #0
                loop
                {
                    CMP #7
                    if (NC) { break; }
                    SBC #7
                    INX
                }
                TXA
                CMP #10
                if (C) { return; }
                JMP command
            }
            JMP pick
        }
        LDY left
        CPX #1
        if (NZ) { LDY right }
        STY colour
        STX active
        LDA asking
        if (Z) { LDA texts + 80 + 71  CMP #' ' }
        if (NZ) { STZ asking  drawBars(); }
        keep();
        INC changed
        if (Z) { INC changed }
        LDA pointerX
        STA startX
        STA endX
        LDA pointerY
        STA startY
        STA endY
        LDA tool
        CMP # Tool.Fill
        if (Z) { STZ active  JMP fill }
        JMP shape
    }

    // Button X on the row of colours: a colour for that button, or a turn of the mixer, up or down.
    pick()
    {
        LDA pointerX
        CMP #64
        if (NC)
        {
            LSR
            LSR
            CPX #1
            if (Z) { STA left } else { STA right }
            JMP drawBars
        }
        CMP # mixer
        if (NC) { return; }
        CPX #1
        if (Z) { LDX #0 } else { LDX #0xFF }
        JMP mix
    }

    // The wheel: over the mixer it turns that number, elsewhere it goes through the left button's colour.
    wheel()
    {
        LDX #0
        CMP #0
        if (MI) { DEX }
        LDA pointerY
        CMP # down
        if (C)
        {
            CMP #(down + 2)
            if (NC)
            {
                LDA pointerX
                CMP # mixer
                if (C) { JMP mix }
            }
        }
        LDA left
        CPX #0
        if (Z) { INC A } else { DEC A }
        AND #0x0F
        STA left
        JMP drawBars
    }

    // The number of the mixer the pointer is on up (X = 0) or down (X = 0xFF) by one, for the left button's colour.
    mix()
    {
        STX flag
        LDY left
        LDA pointerX
        CMP #(mixer + 3)
        if (NC)
        {
            LDA high, Y
            one();
            STA high, Y
        }
        else
        {
            CMP #(mixer + 6)
            if (NC)
            {
                LDA low, Y
                PHA
                LSR
                LSR
                LSR
                LSR
                one();
                ASL
                ASL
                ASL
                ASL
                STA count
                PLA
                AND #0x0F
            }
            else
            {
                LDA low, Y
                PHA
                AND #0x0F
                one();
                STA count
                PLA
                AND #0xF0
            }
            ORA count
            STA low, Y
        }
        LDA #1
        STA changed
        STA stale                       // shown when no more of the mouse's reports wait
    }

    // A = 0 to 15, up or down by one as flag says, not past the ends. Preserves Y.
    one()
    {
        BIT flag
        if (MI)
        {
            CMP #0
            if (NZ) { DEC A }
            return;
        }
        CMP #15
        if (NC) { INC A }
    }

    // A = a key.
    key()
    {
        LDX asking
        if (NZ)
        {
            CMP #'y'
            if (Z)
            {
                LDA # Tool.Save
                command();
                LDA changed
                if (Z) { INC done }
                return;
            }
            CMP #'n'
            if (Z) { INC done  return; }
        }
        CMP #0x03                       // Ctrl-C, when it came just after the loop looked
        if (Z) { LDA #'q' }
        LDX #9
        loop
        {
            CMP keys, X
            if (Z) { TXA  JMP command }
            DEX
            if (MI) { return; }
        }
    }

    // Tool A chosen, or done if it is not one that draws.
    command()
    {
        LDX asking
        STZ asking
        switch (A)
        {
            case Tool.Solid: { LDA #0x80  EOR solid  STA solid }
            case Tool.Undo:
            {
                swap();
                LDA #1
                STA changed
                drawAll();
            }
            case Tool.Clear:
            {
                keep();
                LDA right
                paper();
                LDA #1
                STA changed
                drawAll();
            }
            case Tool.Save: { JMP save }
            case Tool.Quit:
            {
                LDA changed             // asked once, then it is no
                if (Z) { INC done  return; }
                TXA
                if (NZ) { INC done  return; }
                INC asking
            }
            default: { STA tool }
        }
        JMP drawBars
    }

    // ---- drawing ----

    // The shape being drawn, from where the button went down to where the pointer is now. It is made in memory, in
    // place of the one before, and then shown, so it does not flicker.
    band()
    {
        LDA tool
        if (Z) { return; }              // the pen
        LDA pointerX
        STA next
        LDA pointerY
        CMP # down
        if (C) { LDA #(down - 1) }
        STA next+1
        CMP endY
        if (Z)
        {
            LDA next
            CMP endX
            if (Z) { return; }
        }
        LDX #1                          // the least rectangle round both
        loop
        {
            LDA startX, X
            STA least, X
            STA most, X
            LDA endX, X
            include();
            LDA next, X
            STA endX, X
            include();
            DEX
            if (MI) { break; }
        }
        LDA #128
        STA to
        LDX least+1
        loop                            // the picture without a shape
        {
            TXA
            CLC
            ADC #(squares / 256)
            STA page+1
            STA to+1
            LDY least
            loop
            {
                LDA [to], Y
                STA [page], Y
                CPY most
                if (Z) { break; }
                INY
            }
            CPX most+1
            if (Z) { break; }
            INX
        }
        LDA #0x80
        STA quiet
        shape();
        STZ quiet
        LDA least+1
        LSR
        STA row
        LSR most+1
        loop
        {
            LDA least
            STA column
            loop
            {
                cell();
                LDA column
                CMP most
                if (Z) { break; }
                INC column
            }
            LDA row
            CMP most+1
            if (Z) { break; }
            INC row
        }
    }

    // least and most of axis X take in A.
    include()
    {
        CMP least, X
        if (NC) { STA least, X }
        CMP most, X
        if (C) { STA most, X }
    }

    // What the tool draws from start to end.
    shape()
    {
        LDA tool
        CMP # Tool.Box
        if (NC) { JMP line }
        LDX #1                          // the corners: x0, y0 the least
        loop
        {
            LDA startX, X
            LDY endX, X
            CMP endX, X
            if (C) { LDY startX, X  LDA endX, X }
            STA x0, X
            STY x1, X
            TYA
            SEC
            SBC x0, X
            STA width, X
            DEX
            if (MI) { break; }
        }
        LDA tool
        CMP # Tool.Box
        if (NZ) { JMP oval }
        LDA y0
        STA py
        loop
        {
            LDA py
            CMP y0
            if (NZ) { CMP y1 }
            if (Z) { span(); } else { ends(); }
            LDA py
            CMP y1
            if (Z) { return; }
            INC py
        }
    }

    // On row py: the squares x0 and x1, and with solid those between.
    ends()
    {
        BIT solid
        if (MI) { JMP span }
        LDA x1
        STA px
        plot();
        LDA x0
        STA px
        JMP plot
    }

    span()
    {
        LDA x0
        STA px
        loop
        {
            plot();
            LDA px
            CMP x1
            if (C) { return; }
            INC px
        }
    }

    // The square px, py in colour. Off the picture nothing happens.
    plot()
    {
        LDA px
        CMP # across
        if (C) { return; }
        STA column
        TAY
        LDA py
        CMP # down
        if (C) { return; }
        TAX
        ADC #(squares / 256)            // C is clear
        STA page+1
        LDA colour
        STA [page], Y
        BIT quiet
        if (MI) { return; }
        TXA
        LSR
        STA row
        JMP cell
    }

    // From start to end.
    line()
    {
        LDX #1
        loop
        {
            LDA startX, X
            STA px, X
            LDY #1
            LDA endX, X
            SEC
            SBC startX, X
            if (NC) { EOR #0xFF  INC A  LDY #0xFF }
            STA width, X
            STY stepX, X
            DEX
            if (MI) { break; }
        }
        LDX #0                          // X = the longer way
        LDA width
        CMP height
        if (NC) { LDX #1 }
        LDA width, X
        STA count
        LSR
        STA error
        STX flag
        loop
        {
            plot();
            LDA count
            if (Z) { return; }
            DEC count
            LDX flag
            advance();
            TXA
            EOR #1
            TAX
            LDA error
            SEC
            SBC width, X
            STA error
            if (C) { continue; }
            advance();
            LDX flag
            CLC
            ADC width, X
            STA error
        }
    }

    // Preserves A and X.
    advance()
    {
        PHA
        CLC
        LDA px, X
        ADC stepX, X
        STA px, X
        PLA
    }

    // The oval that fits the corners. Alois Zingl's (The Beauty of Bresenham's Algorithm): err is how far
    // the curve is off, and dx and dy what a step across and down add to it.
    oval()
    {
        LDX # numbers
        loop
        {
            STZ 0, X
            INX
            CPX #(numbers + 18)
            if (Z) { break; }
        }
        LDA width
        STA dx
        LDA height
        STA dy
        LDX # aa                        // width squared, from dx
        LDY # dx
        LDA width
        times();
        LDX # bb
        LDY # dy
        LDA height
        times();
        STZ dx
        STZ dy

        LDA height                      // from the middle out: two rows, or one with an odd number of them
        LSR
        STA count
        LDA y0
        CLC
        ADC count
        STA y1
        STA y0
        LDX # err
        LDY # aa
        LDA height
        AND #1
        if (NZ)
        {
            INC y0
            add();                      // err = aa
            LDX # dy
            add();                      // dy = (1 + 1) x aa
        }
        LDX # dy
        add();
        LDX # dx                        // dx = (1 - width) x bb
        LDY # bb
        add();
        LDA width
        STA count
        loop
        {
            LDA count
            if (Z) { break; }
            DEC count
            subtract();
        }
        LDX # dx
        four();
        LDX # dy
        four();
        LDX # aa
        four();
        double();
        LDX # bb
        four();
        double();
        LDX # err
        LDY # dx
        add();
        LDY # dy
        add();
        LDA #0x80
        STA fresh
        loop
        {
            LDA solid                   // filled, a row's first pair is its widest
            EOR #0x80
            ORA fresh
            if (MI) { pair(); }
            STZ fresh
            errTwice();
            LDX # twice
            LDY # dx
            less();
            STA flag                    // bit 7: twice < dx
            LDX # dy
            LDY # twice
            less();
            if (PL)
            {
                INC y0
                DEC y1
                LDA #0x80
                STA fresh
                LDX # dy
                LDY # aa
                add();
                LDX # err
                LDY # dy
                add();
            }
            LDA flag
            if (MI)
            {
                errTwice();
                LDX # dy
                LDY # twice
                less();
            }
            else { LDA #0x80 }
            if (MI)
            {
                INC x0
                DEC x1
                LDX # dx
                LDY # bb
                add();
                LDX # err
                LDY # dx
                add();
            }
            LDA x1
            SEC
            SBC x0
            if (MI) { break; }
        }
        DEC x0                          // the tips of a tall thin one
        INC x1
        loop
        {
            LDA y0
            SEC
            SBC y1
            CMP height
            if (NZ) { if (C) { return; } }
            pair();
            INC y0
            DEC y1
        }
    }

    // Rows y0 and y1 of an oval.
    pair()
    {
        LDA y0
        STA py
        ends();
        LDA y1
        STA py
        JMP ends
    }

    // The number at X += the one at Y. Preserves X and Y.
    add()
    {
        CLC
        LDA 0, X
        ADC 0x0000, Y
        STA 0, X
        LDA 1, X
        ADC 0x0001, Y
        STA 1, X
        LDA 2, X
        ADC 0x0002, Y
        STA 2, X
    }

    subtract()
    {
        SEC
        LDA 0, X
        SBC 0x0000, Y
        STA 0, X
        LDA 1, X
        SBC 0x0001, Y
        STA 1, X
        LDA 2, X
        SBC 0x0002, Y
        STA 2, X
    }

    // Out: MI if the number at X is less than the one at Y; A has it in bit 7. They are never 8 million apart.
    less()
    {
        SEC
        LDA 0, X
        SBC 0x0000, Y
        LDA 1, X
        SBC 0x0001, Y
        LDA 2, X
        SBC 0x0002, Y
    }

    // The number at X += A times the one at Y.
    times()
    {
        STA count
        loop
        {
            LDA count
            if (Z) { return; }
            DEC count
            add();
        }
    }

    four()
    {
        double();
        JMP double
    }

    double()
    {
        ASL 0, X
        ROL 1, X
        ROL 2, X
    }

    errTwice()
    {
        LDX #2
        loop
        {
            LDA err, X
            STA twice, X
            DEX
            if (MI) { break; }
        }
        LDX # twice
        JMP double
    }

    // Every square of the same colour joined to the pointer's: each is drawn once and listed, and those round it are
    // looked at when it comes off the list. work holds all 4,480 of them.
    fill()
    {
        STZ listed
        LDA #(work / 256)
        STA listed+1
        LDA pointerX
        STA px
        LDA pointerY
        STA py
        CLC
        ADC #(squares / 256)
        STA page+1
        LDY px
        LDA [page], Y
        STA target
        CMP colour
        if (Z) { return; }
        spread();
        loop
        {
            LDA listed
            if (Z)
            {
                LDA listed+1
                CMP #(work / 256)
                if (Z) { return; }
                DEC listed+1
            }
            DEC listed
            DEC listed
            LDY #1
            LDA [listed], Y
            STA py
            LDA [listed]
            STA px
            INC px
            spread();
            DEC px
            DEC px
            spread();
            INC px
            INC py
            spread();
            DEC py
            DEC py
            spread();
        }
    }

    // The square px, py drawn and listed, if it is on the picture and has the target colour.
    spread()
    {
        LDY px
        CPY # across
        if (C) { return; }
        LDA py
        CMP # down
        if (C) { return; }
        ADC #(squares / 256)
        STA page+1
        LDA [page], Y
        CMP target
        if (NZ) { return; }
        plot();
        LDA px
        STA [listed]
        LDY #1
        LDA py
        STA [listed], Y
        INC listed
        INC listed
        if (Z) { INC listed+1 }
    }

    // ---- the file ----

    // The file named, if there is one. C clear: it cannot be a picture's, and why is told.
    load()
    {
        LDA #1
        Args.GetArg();
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA name, Y
            if (Z) { break; }
            INY
        }
        named();
        LDA #(work % 256)
        STA ZP.IDXL
        LDA #(work / 256)
        STA ZP.IDXH
        LDA #((fileSize + 1) % 256)
        STA ZP.ACCL
        LDA #((fileSize + 1) / 256)
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC)
        {
            LDA ZP.LastError
            CMP #0x10                   // file not found: a new picture
            if (Z) { STZ ZP.LastError  return; }
            CMP #0x20                   // out of memory: a longer file
            if (Z) { bad(); }
            CLC
            return;
        }
        LDA ZP.ACCL
        CMP #(fileSize % 256)
        if (Z) { LDA ZP.ACCH  CMP #(fileSize / 256) }
        if (NZ) { JMP bad }
        LDX #3
        loop
        {
            LDA work, X
            CMP magic, X
            if (NZ) { JMP bad }
            DEX
            if (MI) { break; }
        }
        LDX #0
        LDY #0
        loop
        {
            LDA work + 4, X
            AND #0x0F
            STA high, Y
            LDA work + 5, X
            STA low, Y
            INX
            INX
            INY
            CPY #16
            if (Z) { break; }
        }
        first();
        loop
        {
            LDA [from]
            LSR
            LSR
            LSR
            LSR
            STA [page], Y
            INY
            LDA [from]
            AND #0x0F
            STA [page], Y
            following();
            if (C) { break; }
        }
        keep();
        SEC
    }

    bad()
    {
        LDA #(notOne % 256)
        LDX #(notOne / 256)
        fail();
        CLC
    }

    named()
    {
        LDA #(name % 256)
        STA ZP.STRL
        LDA #(name / 256)
        STA ZP.STRH
    }

    // from to the file's squares, page and Y to the picture's.
    first()
    {
        LDA #(squares / 256)
        STA page+1
        LDY #0
        LDA #((work + 36) % 256)
        STA from
        LDA #((work + 36) / 256)
        STA from+1
    }

    // On to the next byte and two squares. C set after the last.
    following()
    {
        INC from
        if (Z) { INC from+1 }
        INY
        CPY # across
        if (NC) { return; }
        LDY #0
        INC page+1
        LDA page+1
        CMP #(squares / 256 + down)
    }

    save()
    {
        LDX #3
        loop
        {
            LDA magic, X
            STA work, X
            DEX
            if (MI) { break; }
        }
        LDX #0
        LDY #0
        loop
        {
            LDA high, Y
            STA work + 4, X
            LDA low, Y
            STA work + 5, X
            INX
            INX
            INY
            CPY #16
            if (Z) { break; }
        }
        first();
        loop
        {
            LDA [page], Y
            ASL
            ASL
            ASL
            ASL
            INY
            ORA [page], Y
            STA [from]
            following();
            if (C) { break; }
        }
        write();
        if (C)
        {
            STZ changed
            LDA #(saved % 256)
            LDX #(saved / 256)
        }
        else
        {
            LDA #(notSaved % 256)
            LDX #(notSaved / 256)
        }
        PHA
        PHX
        STZ ZP.LastError
        writeBars();
        PLX
        PLA
        message();
        LDX # bars
        JMP rows
    }

    // C set if the file is on the disk.
    write()
    {
        named();
        File.StartSave();
        if (NC) { return; }
        LDA #(work % 256)
        STA File.SectorSourceL
        LDA #(work / 256)
        STA File.SectorSourceH
        LDA #(fileSize % 256)
        STA File.TransferLengthL
        LDA #(fileSize / 256)
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { return; }
        LDA # File.Flags.Data
        JMP File.EndSave
    }
}

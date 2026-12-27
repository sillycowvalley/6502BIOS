program Driver
{
    // The screen's driver: it stays at the top of the memory, below the BIOS, where screen puts it
    // (screen.asm), and the BIOS hands it every character it sends the serial port. It draws them on
    // page 0 of the Reggie-16 video card, as Ken's console does (TTLSim's Video_Card.md), and knows the
    // control sequences the board's programs use.
    //
    // The card's text is 64 rows of 128 cells, so a scroll moves the top row on by one and clears the
    // row that comes in. A cell is two words: the character's low four bits above the foreground's
    // 0xRGB, then its high four above the background's.
    //
    // It is called from inside any program, so it keeps every register and uses no zero page. The card
    // wants 0.84 us between accesses, 13 cycles at 14.7456 MHz: storing a word's two halves takes that.

    #define CPU_65C02
    #define HOPPER_BIOS_APPLET
    #define SMALLCODE

    uses "Card"
    uses "Keys"

    const byte columns = 80;
    const byte rows    = 30;

    // The colours: SGR's eight, then the console's own green, 0x7F7, and that in bold. The high byte
    // is red, the low one green and blue.
    const byte own = 8;
    const byte[] coloursH = { 0x0, 0xA, 0x0, 0xA, 0x0, 0xA, 0x0, 0xA, 0x7, 0xA };
    const byte[] coloursL = { 0x00, 0x00, 0xA0, 0xA0, 0x0A, 0x0A, 0xAA, 0xAA, 0xF7, 0xFA };

    // The variables: screen sets them all, and Keys's after them, to 0.
    const uint row     = Card.Variables;        // the cursor's screen row
    const uint column  = Card.Variables + 1;    // its column; 80: the next character wraps
    const uint top     = Card.Top;              // the text row at the top of the screen
    const uint foreH   = Card.Variables + 3;    // the colours of the next character
    const uint foreL   = Card.Variables + 4;
    const uint backH   = Card.Variables + 5;
    const uint backL   = Card.Variables + 6;
    const uint colour  = Card.Variables + 7;    // the foreground's number, own without one
    const uint bold    = Card.Variables + 8;    // not 0: bold, shown as the brighter colour
    const uint inverse = Card.Variables + 9;    // bit 7: the colours change places
    const uint hidden  = Card.Variables + 10;   // bit 7: no cursor
    const uint savedR  = Card.Variables + 11;   // CSI s
    const uint savedC  = Card.Variables + 12;
    const uint state   = Card.Variables + 13;   // 0 text, 1 after ESC, 2 in a CSI sequence
    const uint marked  = Card.Variables + 14;   // its '?', or 0
    const uint count   = Card.Variables + 15;   // the parameter being read
    const uint values  = Card.Variables + 16;   // the parameters, 4 of them
    const uint char    = Card.Variables + 20;   // the character

    Hopper() noopt
    {
        JMP write                       // + 0: A = a character to show
        JMP start                       // + 3: the screen cleared and turned on
        JMP Keys.Poll                   // + 6: in an interrupt: C set, and A = a byte typed
    }

    start()
    {
        plain();
        clearAll();
        control();
        JMP cursor
    }

    // A = the character. Preserves A, X and Y.
    write()
    {
        PHA
        PHX
        PHY
        STA char
        LDX state
        if (Z)
        {
            CMP #0x20
            if (C) { draw(); } else { controls(); }
        }
        else
        {
            DEX
            if (Z) { escape(); } else { sequence(); }
        }
        cursor();
        PLY
        PLX
        PLA
    }

    // The card's cursor where the next character goes.
    cursor()
    {
        LDA row
        ORA #0x80
        EOR hidden
        STA Card.High
        LDA column
        CMP # columns
        if (NC) { INC A }               // the card's column is one more
        STA Card.Cursor
    }

    // The top row, and the display on.
    control()
    {
        LDA top
        STA Card.High
        LDA #1
        STA Card.Control
    }

    // The next access is to column X of the screen's row Y.
    seek()
    {
        TYA
        CLC
        ADC top
        AND #63
        STA Card.High
        TXA
        ASL
        STA Card.Address
    }

    draw()
    {
        LDA column
        CMP # columns
        if (C) { newLine(); }
        LDY row
        LDX column
        INC column
        seek();
        LDX #0                          // the foreground, then the background
        LDY #2
        BIT inverse
        if (MI)
        {
            LDX #2
            LDY #0
        }
        LDA char
        ASL
        ASL
        ASL
        ASL
        ORA foreH, X
        STA Card.High
        LDA foreL, X
        STA Card.Data
        LDA char
        AND #0xF0
        ORA foreH, Y
        STA Card.High
        LDA foreL, Y
        STA Card.Data
    }

    controls()
    {
        switch (A)
        {
            case 0x0A: { newLine(); }
            case 0x0D: { STZ column }
            case 0x1B: { INC state }
            case 0x08: { LDA #1  left(); }
            case 0x0C: { STZ row  STZ column  clearAll(); }
            case 0x09:
            {
                LDA column
                ORA #7
                right();
            }
        }
    }

    // The cursor to the start of the next line, the screen scrolled at its end.
    newLine()
    {
        STZ column
        LDY row
        CPY #(rows - 1)
        if (NC) { INC row return; }
        LDA top
        INC A
        AND #63
        STA top
        clearRow();
        JMP control
    }

    clearAll()
    {
        LDY #0
        JMP clearRows
    }

    // The rows from Y to the last cleared.
    clearRows()
    {
        loop
        {
            CPY # rows
            if (C) { return; }
            clearRow();
            INY
        }
    }

    // Row Y cleared. Preserves Y.
    clearRow()
    {
        LDX #0
        JMP clear
    }

    // Row Y cleared from column X. Preserves Y.
    clear()
    {
        seek();
        loop
        {
            CPX # columns
            if (C) { return; }
            blank();
            INX
        }
    }

    // A space, in the colours as they are without inverse.
    blank()
    {
        LDA foreH
        STA Card.High
        LDA foreL
        STA Card.Data
        LDA backH
        ORA #0x20
        STA Card.High
        LDA backL
        STA Card.Data
    }

    // After ESC: only '[' starts a sequence.
    escape()
    {
        STZ state
        CMP #'['
        if (NZ) { return; }
        LDA #2
        STA state
        LDX #5
        loop
        {
            STZ marked, X               // and count and values
            DEX
            if (MI) { break; }
        }
    }

    // A sequence's next character: a digit, a ';', a mark such as '?', or the letter that ends it.
    sequence()
    {
        LDX count
        CMP #'@'
        if (C) { JMP final }
        SEC
        SBC #'0'
        if (NC) { return; }
        CMP #10
        if (NC)
        {
            PHA
            LDA values, X
            ASL
            ASL
            ADC values, X
            ASL
            STA values, X
            PLA
            ADC values, X
            STA values, X
            return;
        }
        CMP #(';' - '0')
        if (Z)
        {
            CPX #3
            if (NC) { INC count }
            return;
        }
        STA marked
    }

    final()
    {
        STZ state
        LDY marked
        if (NZ)
        {
            LDX values
            CPX #25
            if (NZ) { return; }
            switch (A)
            {
                case 'h': { STZ hidden }
                case 'l': { LDA #0x80  STA hidden }
            }
            return;
        }
        LDY row
        switch (A)
        {
            case 'm': { graphics(); }
            case 'H':
            case 'f':
            {
                toRow();
                LDA values + 1
                toColumn();
            }
            case 'd': { toRow(); }
            case 'G': { LDA values  toColumn(); }
            case 'A':
            {
                step();
                SEC
                LDA row
                SBC char
                if (NC) { LDA #0 }
                STA row
            }
            case 'B':
            {
                step();
                CLC
                ADC row
                below();
            }
            case 'C':
            {
                step();
                CLC
                ADC column
                DEC A
                right();
            }
            case 'D': { step();  left(); }
            case 'J':
            {
                LDA values
                if (NZ) { clearAll(); }
                else
                {
                    LDX column
                    clear();
                    INY
                    clearRows();
                }
            }
            case 'K':
            {
                LDA values
                if (Z) { LDX column  clear(); }
                else { clearRow(); }
            }
            case 's':
            {
                STY savedR
                LDA column
                STA savedC
            }
            case 'u':
            {
                LDA savedR
                STA row
                LDA savedC
                STA column
            }
        }
    }

    // A = a move's length, and char: at least 1.
    step()
    {
        LDA values
        if (Z) { INC A }
        STA char
    }

    // The row to the first parameter.
    toRow()
    {
        LDA values
        if (NZ) { DEC A }
        JMP below
    }

    // The row to A, or the last.
    below()
    {
        CMP # rows
        if (C) { LDA #(rows - 1) }
        STA row
    }

    // The column to parameter A.
    toColumn()
    {
        if (NZ) { DEC A }
        CMP # columns
        if (C) { LDA #(columns - 1) }
        STA column
    }

    // The column to A + 1, or the last.
    right()
    {
        INC A
        CMP # columns
        if (C) { LDA #(columns - 1) }
        STA column
    }

    // The column A to the left, or the first.
    left()
    {
        STA char
        LDA column
        CMP # columns
        if (Z) { DEC A }
        SEC
        SBC char
        if (NC) { LDA #0 }
        STA column
    }

    // CSI m: each parameter in turn.
    graphics()
    {
        LDY #0
        loop
        {
            LDA values, Y
            graphic();
            CPY count
            if (Z) { return; }
            INY
        }
    }

    // Preserves Y.
    graphic()
    {
        if (Z) { JMP plain }
        CMP #1
        if (Z) { STA bold JMP paint }
        CMP #22
        if (Z) { STZ bold JMP paint }
        CMP #7
        if (Z) { LDA #0x80 STA inverse return; }
        CMP #27
        if (Z) { STZ inverse return; }
        SEC
        SBC #30
        if (NC) { return; }
        CMP #10
        if (NC)
        {
            CMP # own
            if (C) { LDA # own }
            STA colour
            JMP paint
        }
        SBC #10
        CMP #10
        if (C) { return; }
        CMP # own
        if (C) { LDA #0 }
        TAX
        LDA coloursH, X
        STA backH
        LDA coloursL, X
        STA backL
    }

    plain()
    {
        STZ backH
        STZ backL
        STZ bold
        STZ inverse
        LDA # own
        STA colour
        JMP paint
    }

    // The foreground from its number and bold: an 0xA becomes an 0xF.
    paint()
    {
        LDX colour
        LDA bold
        if (Z)
        {
            LDA coloursH, X
            STA foreH
            LDA coloursL, X
            STA foreL
            return;
        }
        CPX # own
        if (Z)
        {
            LDA coloursH + 1, X
            STA foreH
            LDA coloursL + 1, X
            STA foreL
            return;
        }
        LDA coloursH, X
        LSR
        ORA coloursH, X
        STA foreH
        LDA coloursL, X
        LSR
        ORA coloursL, X
        STA foreL
    }
}

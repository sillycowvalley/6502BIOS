unit Mouse
{
    // The mouse on the keyboard and mouse card, for a program: where it points on the video card's
    // 640 x 480 dots, its buttons and its wheel. The screen's driver (Keys.asm) reads the card in the
    // BIOS's interrupt; Start puts take in the driver's place there, which calls it and then keeps the
    // mouse's report, if one came, in a queue. Next takes them off, one at a time, so a program that is
    // busy for a while still sees every move and press, in order.
    //
    // Start only while bits 5 and 6 of ZP.FLAGS are set (Card.ScreenBit and Card.InputBit), and Stop
    // before the program ends.

    uses "../System/Definitions"
    uses "Card"
    uses "Keys"

    // Zero page: 0x59 to 0x63
    const byte head    = 0x59;          // where take puts the next report
    const byte tail    = 0x5A;          // the next that Next takes
    const byte place   = 0x5B;          // 4 bytes: the dots across, then down, low byte first
    const byte Buttons = 0x5F;          // bit 0 the left, 1 the right, 2 the middle
    const byte Wheel   = 0x60;          // its turn in the last report, signed: above 0 away from the user
    const byte Column  = 0x61;          // the 8 x 8 square of dots it is on: 0-79
    const byte Row     = 0x62;          // and 0-59
    const byte part    = 0x63;

    const uint queue   = 0xD900;        // 256 bytes: 64 reports of 4

    const byte[] middle = { 320 % 256, 320 / 256, 240 % 256, 240 / 256 };
    const byte[] limit  = { 640 % 256, 640 / 256, 480 % 256, 480 / 256 };

    // The mouse in the middle of the screen, and its reports queued from here on.
    Start()
    {
        STZ head
        STZ tail
        STZ Buttons
        LDX #3
        loop
        {
            LDA middle, X
            STA place, X
            DEX
            if (MI) { break; }
        }
        squares();
        LDA #1
        STA Keys.Ends                   // a report from before is not one
        LDX #(take % 256)
        LDA #(take / 256)
        JMP vector
    }

    // The driver alone again.
    Stop()
    {
        LDX #((Card.Driver + 6) % 256)
        LDA #((Card.Driver + 6) / 256)
        JMP vector
    }

    vector()
    {
        PHP
        SEI
        STX Address.InputVector
        STA Address.InputVector+1
        PLP
    }

    // Called by the BIOS in its interrupt. Out: as the driver answers: C set and A = a byte typed, or C
    // clear. Preserves Y.
    take()
    {
        JSR Card.Driver + 6             // Keys.Poll
        LDX Keys.Ends
        if (NZ) { return; }
        PHA
        PHP
        LDA #1
        STA Keys.Ends
        LDX head
        TXA
        CLC
        ADC #4
        CMP tail
        if (Z)                          // full: over the newest, so the last buttons are always there
        {
            TXA
            SBC #4                      // C is set
            TAX
        }
        else
        {
            STA head
        }
        LDA Keys.Report
        STA queue, X
        LDA Keys.Report+1
        STA queue+1, X
        LDA Keys.Report+2
        STA queue+2, X
        LDA Keys.Report+3
        STA queue+3, X
        PLP
        PLA
    }

    // Out: C set and the mouse's place, buttons and wheel as the next report leaves them; C clear when there
    // is none.
    Next()
    {
        LDX tail
        CPX head
        if (Z) { CLC return; }
        LDA queue, X
        STA Buttons
        LDA queue+3, X
        STA Wheel
        LDA queue+2, X
        PHA
        LDA queue+1, X
        LDX #0
        move();
        PLA
        LDX #2
        move();
        LDA tail
        CLC
        ADC #4
        STA tail
        squares();
        SEC
    }

    // A = a signed move, X = 0 for across, 2 for down. It stops at the screen's edges.
    move()
    {
        LDY #0
        CMP #0
        if (MI) { DEY }
        CLC
        ADC place, X
        STA place, X
        TYA
        ADC place+1, X
        STA place+1, X
        if (MI)
        {
            STZ place, X
            STZ place+1, X
            return;
        }
        LDA place, X
        CMP limit, X
        LDA place+1, X
        SBC limit+1, X
        if (NC) { return; }
        LDA limit+1, X
        STA place+1, X
        LDA limit, X
        DEC A
        STA place, X                    // 639 or 479
    }

    squares()
    {
        LDX #0
        square();
        STA Column
        LDX #2
        square();
        STA Row
    }

    // Out: A = the place / 8.
    square()
    {
        LDA place, X
        LSR
        LSR
        LSR
        STA part
        LDA place+1, X
        ASL
        ASL
        ASL
        ASL
        ASL
        ORA part
    }
}

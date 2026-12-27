unit Keys
{
    // The keyboard and mouse card for the screen's driver (Driver.asm): a USB keyboard's keys as the
    // bytes a terminal sends for them, and the mouse's reports, which Mouse.asm takes for a program.
    // Ken's driver (TTLSim's Input_Module.md) is the model, its US layout and its bytes.
    //
    // The card's module sends a frame when a key goes down or up or the mouse moves: 0x57 0xAB, then 1
    // and the keyboard's report (the modifiers, a 0, the keys down, up to six) or 2 and the mouse's
    // (the buttons, dx, dy, the wheel). There is no checksum: a lost byte drops the frame, and a 0x57
    // 0xAB inside one starts the next.
    //
    // Poll runs inside the BIOS's interrupt. It only reads the card, so that the byte the cards' writes
    // share is as the program it interrupted left it.

    uses "../../Interface/ZeroPage"

    const byte firstWait = 250;     // a held key repeats after 500 ms, in twos
    const byte nextWait  = 15;      // then every 30 ms

    // The keys from usage 0x1E: a character, 0 for none, or with bit 7 set what follows ESC [ : a
    // letter less 0x40, with bit 6 set, or a number, which a '~' ends.
    const byte[] plain =
    {
        '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 0x0D, 0x1B, 0x08, 0x09, ' ',
        '-', '=', '[', ']', '\\', '\\', ';', '\'', '`', ',', '.', '/',
        0,                                                                      // 0x39 Caps Lock
        0x8B, 0x8C, 0x8D, 0x8E, 0x8F, 0x91, 0x92, 0x93, 0x94, 0x95, 0x97, 0x98, // F1 to F12: 11 to 24
        0, 0, 0,
        0x82, 0xC8, 0x85, 0x83, 0xC6, 0x86,                                     // Insert, Home, Page Up, Delete, End, Page Down
        0xC3, 0xC4, 0xC2, 0xC1,                                                 // right, left, down, up
        0,                                                                      // 0x53 Num Lock
        '/', '*', '-', '+', 0x0D, '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '.', '\\'
    };
    const byte[] shifted =
    {
        '!', '@', '#', '$', '%', '^', '&', '*', '(', ')', 0x0D, 0x1B, 0x08, 0x09, ' ',
        '_', '+', '{', '}', '|', '|', ':', '"', '~', '<', '>', '?'
    };
    // The keypad's 1 to 9, 0 and '.' without Num Lock: the usages of End, down, Page Down ...
    const byte[] pad = { 0x4D, 0x51, 0x4E, 0x50, 0, 0x4F, 0x4A, 0x52, 0x4B, 0x49, 0x4C };

    // The variables, after the screen's: screen sets them to 0.
    const uint first   = Card.Variables + 21;
    const uint state   = first;             // the parser: 0 hunting 0x57, 1 0xAB, 2 the type, 3 and up in the report
    const uint Ends    = first + 1;         // the state its last byte makes: 11 the keyboard's, 7 the mouse's; 0 when the mouse's is whole
    const uint Report  = first + 2;         // the report: 8 bytes
    const uint last    = first + 10;        // the keys in the keyboard's last: 6 bytes
    const uint mods    = first + 16;        // its modifiers
    const uint caps    = first + 17;        // 0x20 while Caps Lock is on
    const uint num     = first + 18;        // not 0: Num Lock
    const uint repeats = first + 19;        // the key repeating, 0 none
    const uint wait    = first + 20;        // and the time to its next, in 2 ms
    const uint tick    = first + 21;
    const uint outAt   = first + 22;        // the bytes made and not yet taken: the next
    const uint outEnd  = first + 23;        // and their end
    const uint out     = first + 24;        // 10 bytes: two keys at their longest
    const uint small   = first + 34;        // a letter's 0x20
    const uint End     = first + 35;

    const byte room    = 10;

    // Out: C set and A = the next byte typed, C clear when there is no more. Preserves Y.
    Poll()
    {
        PHY
        repeat();
        loop
        {
            LDX outAt
            CPX outEnd
            if (NZ)
            {
                INC outAt
                LDA out, X
                PLY
                SEC
                return;
            }
            STZ outAt
            STZ outEnd
            LDA Card.KeyStatus
            LSR
            if (NC) { PLY return; }
            LSR
            if (C) { STZ state }        // a byte was lost
            LDA Card.Keyboard
            parse();
        }
    }

    // The key held, again when its time has come.
    repeat()
    {
        LDA ZP.TICK0
        LSR
        CMP tick
        if (Z) { return; }
        STA tick
        LDX repeats
        if (Z) { return; }
        DEC wait
        if (NZ) { return; }
        LDA # nextWait
        STA wait
        JMP key
    }

    // A = a byte from the card.
    parse()
    {
        LDX state
        CPX #3
        if (C)
        {
            if (NZ)
            {
                CMP #0xAB
                if (Z)
                {
                    LDY Report - 4, X
                    CPY #0x57
                    if (Z) { LDA #2 STA state return; }     // a header: the frame came short
                }
            }
            STA Report - 3, X
            INX
            STX state
            CPX Ends
            if (NZ) { return; }
            STZ state
            CPX #11
            if (Z) { JMP keyboard }
            STZ Ends                    // the mouse's is whole, for Mouse.asm
            return;
        }
        INC state
        CMP #0x57
        if (Z) { LDA #1 STA state return; }
        CPX #1
        if (Z)
        {
            CMP #0xAB
            if (Z) { return; }
        }
        CPX #2
        if (Z)
        {
            LDX #11
            CMP #1
            if (Z) { STX Ends return; }
            LDX #7
            CMP #2
            if (Z) { STX Ends return; }
        }
        STZ state
    }

    // A report of the keys down: each that was not in the last goes down. A report whose second byte is
    // not 0 is two run together, and one of 1s says that too many keys are down.
    keyboard()
    {
        LDA Report + 1
        if (NZ) { return; }
        LDX Report + 2
        DEX
        if (Z) { return; }
        LDA Report
        STA mods
        LDX repeats
        LDY #7
        loop                            // the key repeating is still down?
        {
            TXA
            CMP Report, Y
            if (Z) { break; }
            DEY
            CPY #1
            if (Z) { STZ repeats break; }
        }
        LDY #2
        loop
        {
            LDA Report, Y
            if (NZ)
            {
                LDX #5
                loop
                {
                    CMP last, X
                    if (Z) { break; }
                    DEX
                    if (MI) { down(); break; }
                }
            }
            INY
            CPY #8
            if (Z) { break; }
        }
        LDX #5
        loop
        {
            LDA Report + 2, X
            STA last, X
            DEX
            if (MI) { break; }
        }
    }

    // A = the usage of a key going down. Preserves Y.
    down()
    {
        CMP #0x39
        if (Z)
        {
            LDA #0x20
            EOR caps
            STA caps
            return;
        }
        CMP #0x53
        if (Z)
        {
            EOR num
            STA num
            return;
        }
        STA repeats
        LDX # firstWait
        STX wait
        TAX
        JMP key
    }

    // X = a key's usage: its bytes. Preserves Y.
    key()
    {
        CPX #0x65
        if (C) { return; }
        CPX #0x59
        if (C)
        {
            CPX #0x64
            if (NC)
            {
                LDA num
                if (Z)
                {
                    LDA pad - 0x59, X
                    if (Z) { return; }
                    TAX
                }
            }
        }
        CPX #0x1E
        if (NC)
        {
            LDA mods                    // a letter
            AND #0x11
            if (NZ)
            {
                TXA                     // with Control: 1 to 26
                SBC #2                  // C is clear
                JMP put
            }
            shift();
            EOR caps                    // 0x20 or 0: a capital
            EOR #0x20
            STA small
            TXA
            ADC #('A' - 4)              // C is clear
            ORA small
            JMP put
        }
        LDA mods
        AND #0x11
        if (NZ)
        {
            LDA #0x1F                   // Control and '/', or Backspace
            CPX #0x38
            if (Z) { JMP put }
            LDA #0x7F
            CPX #0x2A
            if (Z) { JMP put }
        }
        CPX #0x39
        if (NC)
        {
            shift();
            if (NZ)
            {
                LDA shifted - 0x1E, X
                JMP put
            }
        }
        LDA plain - 0x1E, X
        if (Z) { return; }
        if (PL) { JMP put }
        PHA
        LDA #0x1B
        put();
        LDA #'['
        put();
        PLA
        AND #0x7F
        CMP #0x40
        if (C) { JMP put }              // a letter
        CMP #10
        if (C)
        {
            LDX #'0'
            loop
            {
                SBC #10
                INX
                CMP #10
                if (NC) { break; }
            }
            PHA
            TXA
            put();
            PLA
        }
        ORA #'0'
        put();
        LDA #'~'
        JMP put
    }

    // Out: A = 0x20 with a Shift down, else 0, and Z of it. Preserves C and X.
    shift()
    {
        LDA mods
        AND #0x22
        if (NZ) { LDA #0x20 }
    }

    // A = a byte for the console; one with no room is dropped.
    put()
    {
        LDX outEnd
        CPX # room
        if (C) { return; }
        STA out, X
        INC outEnd
    }
}

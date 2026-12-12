unit OpTable
{
    friend Asm, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen;

    // The 65C02S's instructions: per mnemonic its name (4 bytes, 0 after a 3-letter name),
    // how many modes it has, then each mode (Mode) and its opcode. Made from the IDE's
    // Opcodes table (src/Hopper6502.Asm/Opcodes.cs).

    enum Mode
    {
        Implied = 0, Accumulator = 1, Immediate = 2, ZeroPage = 3, ZeroPageX = 4, ZeroPageY = 5,
        Absolute = 6, AbsoluteX = 7, AbsoluteY = 8, Indirect = 9, IndirectX = 10,
        ZeroPageIndirectX = 11, ZeroPageIndirectY = 12, ZeroPageIndirect = 13,
        Relative = 14, ZeroPageRelative = 15,
    }

    const byte[] table = {
'A', 'D', 'C', 0, 9, Mode.Immediate, 0x69, Mode.ZeroPage, 0x65, Mode.ZeroPageX, 0x75, Mode.Absolute, 0x6D, Mode.AbsoluteX, 0x7D, Mode.AbsoluteY, 0x79, Mode.ZeroPageIndirectX, 0x61, Mode.ZeroPageIndirectY, 0x71, Mode.ZeroPageIndirect, 0x72,
        'A', 'N', 'D', 0, 9, Mode.Immediate, 0x29, Mode.ZeroPage, 0x25, Mode.ZeroPageX, 0x35, Mode.Absolute, 0x2D, Mode.AbsoluteX, 0x3D, Mode.AbsoluteY, 0x39, Mode.ZeroPageIndirectX, 0x21, Mode.ZeroPageIndirectY, 0x31, Mode.ZeroPageIndirect, 0x32,
        'A', 'S', 'L', 0, 5, Mode.Accumulator, 0x0A, Mode.ZeroPage, 0x06, Mode.ZeroPageX, 0x16, Mode.Absolute, 0x0E, Mode.AbsoluteX, 0x1E,
        'B', 'B', 'R', '0', 1, Mode.ZeroPageRelative, 0x0F,
        'B', 'B', 'R', '1', 1, Mode.ZeroPageRelative, 0x1F,
        'B', 'B', 'R', '2', 1, Mode.ZeroPageRelative, 0x2F,
        'B', 'B', 'R', '3', 1, Mode.ZeroPageRelative, 0x3F,
        'B', 'B', 'R', '4', 1, Mode.ZeroPageRelative, 0x4F,
        'B', 'B', 'R', '5', 1, Mode.ZeroPageRelative, 0x5F,
        'B', 'B', 'R', '6', 1, Mode.ZeroPageRelative, 0x6F,
        'B', 'B', 'R', '7', 1, Mode.ZeroPageRelative, 0x7F,
        'B', 'B', 'S', '0', 1, Mode.ZeroPageRelative, 0x8F,
        'B', 'B', 'S', '1', 1, Mode.ZeroPageRelative, 0x9F,
        'B', 'B', 'S', '2', 1, Mode.ZeroPageRelative, 0xAF,
        'B', 'B', 'S', '3', 1, Mode.ZeroPageRelative, 0xBF,
        'B', 'B', 'S', '4', 1, Mode.ZeroPageRelative, 0xCF,
        'B', 'B', 'S', '5', 1, Mode.ZeroPageRelative, 0xDF,
        'B', 'B', 'S', '6', 1, Mode.ZeroPageRelative, 0xEF,
        'B', 'B', 'S', '7', 1, Mode.ZeroPageRelative, 0xFF,
        'B', 'C', 'C', 0, 1, Mode.Relative, 0x90,
        'B', 'C', 'S', 0, 1, Mode.Relative, 0xB0,
        'B', 'E', 'Q', 0, 1, Mode.Relative, 0xF0,
        'B', 'I', 'T', 0, 5, Mode.Immediate, 0x89, Mode.ZeroPage, 0x24, Mode.ZeroPageX, 0x34, Mode.Absolute, 0x2C, Mode.AbsoluteX, 0x3C,
        'B', 'M', 'I', 0, 1, Mode.Relative, 0x30,
        'B', 'N', 'E', 0, 1, Mode.Relative, 0xD0,
        'B', 'P', 'L', 0, 1, Mode.Relative, 0x10,
        'B', 'R', 'A', 0, 1, Mode.Relative, 0x80,
        'B', 'R', 'K', 0, 1, Mode.Implied, 0x00,
        'B', 'V', 'C', 0, 1, Mode.Relative, 0x50,
        'B', 'V', 'S', 0, 1, Mode.Relative, 0x70,
        'C', 'L', 'C', 0, 1, Mode.Implied, 0x18,
        'C', 'L', 'D', 0, 1, Mode.Implied, 0xD8,
        'C', 'L', 'I', 0, 1, Mode.Implied, 0x58,
        'C', 'L', 'V', 0, 1, Mode.Implied, 0xB8,
        'C', 'M', 'P', 0, 9, Mode.Immediate, 0xC9, Mode.ZeroPage, 0xC5, Mode.ZeroPageX, 0xD5, Mode.Absolute, 0xCD, Mode.AbsoluteX, 0xDD, Mode.AbsoluteY, 0xD9, Mode.ZeroPageIndirectX, 0xC1, Mode.ZeroPageIndirectY, 0xD1, Mode.ZeroPageIndirect, 0xD2,
        'C', 'P', 'X', 0, 3, Mode.Immediate, 0xE0, Mode.ZeroPage, 0xE4, Mode.Absolute, 0xEC,
        'C', 'P', 'Y', 0, 3, Mode.Immediate, 0xC0, Mode.ZeroPage, 0xC4, Mode.Absolute, 0xCC,
        'D', 'E', 'C', 0, 5, Mode.Accumulator, 0x3A, Mode.ZeroPage, 0xC6, Mode.ZeroPageX, 0xD6, Mode.Absolute, 0xCE, Mode.AbsoluteX, 0xDE,
        'D', 'E', 'X', 0, 1, Mode.Implied, 0xCA,
        'D', 'E', 'Y', 0, 1, Mode.Implied, 0x88,
        'E', 'O', 'R', 0, 9, Mode.Immediate, 0x49, Mode.ZeroPage, 0x45, Mode.ZeroPageX, 0x55, Mode.Absolute, 0x4D, Mode.AbsoluteX, 0x5D, Mode.AbsoluteY, 0x59, Mode.ZeroPageIndirectX, 0x41, Mode.ZeroPageIndirectY, 0x51, Mode.ZeroPageIndirect, 0x52,
        'I', 'N', 'C', 0, 5, Mode.Accumulator, 0x1A, Mode.ZeroPage, 0xE6, Mode.ZeroPageX, 0xF6, Mode.Absolute, 0xEE, Mode.AbsoluteX, 0xFE,
        'I', 'N', 'X', 0, 1, Mode.Implied, 0xE8,
        'I', 'N', 'Y', 0, 1, Mode.Implied, 0xC8,
        'J', 'M', 'P', 0, 3, Mode.Absolute, 0x4C, Mode.Indirect, 0x6C, Mode.IndirectX, 0x7C,
        'J', 'S', 'R', 0, 1, Mode.Absolute, 0x20,
        'L', 'D', 'A', 0, 9, Mode.Immediate, 0xA9, Mode.ZeroPage, 0xA5, Mode.ZeroPageX, 0xB5, Mode.Absolute, 0xAD, Mode.AbsoluteX, 0xBD, Mode.AbsoluteY, 0xB9, Mode.ZeroPageIndirectX, 0xA1, Mode.ZeroPageIndirectY, 0xB1, Mode.ZeroPageIndirect, 0xB2,
        'L', 'D', 'X', 0, 5, Mode.Immediate, 0xA2, Mode.ZeroPage, 0xA6, Mode.ZeroPageY, 0xB6, Mode.Absolute, 0xAE, Mode.AbsoluteY, 0xBE,
        'L', 'D', 'Y', 0, 5, Mode.Immediate, 0xA0, Mode.ZeroPage, 0xA4, Mode.ZeroPageX, 0xB4, Mode.Absolute, 0xAC, Mode.AbsoluteX, 0xBC,
        'L', 'S', 'R', 0, 5, Mode.Accumulator, 0x4A, Mode.ZeroPage, 0x46, Mode.ZeroPageX, 0x56, Mode.Absolute, 0x4E, Mode.AbsoluteX, 0x5E,
        'N', 'O', 'P', 0, 1, Mode.Implied, 0xEA,
        'O', 'R', 'A', 0, 9, Mode.Immediate, 0x09, Mode.ZeroPage, 0x05, Mode.ZeroPageX, 0x15, Mode.Absolute, 0x0D, Mode.AbsoluteX, 0x1D, Mode.AbsoluteY, 0x19, Mode.ZeroPageIndirectX, 0x01, Mode.ZeroPageIndirectY, 0x11, Mode.ZeroPageIndirect, 0x12,
        'P', 'H', 'A', 0, 1, Mode.Implied, 0x48,
        'P', 'H', 'P', 0, 1, Mode.Implied, 0x08,
        'P', 'H', 'X', 0, 1, Mode.Implied, 0xDA,
        'P', 'H', 'Y', 0, 1, Mode.Implied, 0x5A,
        'P', 'L', 'A', 0, 1, Mode.Implied, 0x68,
        'P', 'L', 'P', 0, 1, Mode.Implied, 0x28,
        'P', 'L', 'X', 0, 1, Mode.Implied, 0xFA,
        'P', 'L', 'Y', 0, 1, Mode.Implied, 0x7A,
        'R', 'M', 'B', '0', 1, Mode.ZeroPage, 0x07,
        'R', 'M', 'B', '1', 1, Mode.ZeroPage, 0x17,
        'R', 'M', 'B', '2', 1, Mode.ZeroPage, 0x27,
        'R', 'M', 'B', '3', 1, Mode.ZeroPage, 0x37,
        'R', 'M', 'B', '4', 1, Mode.ZeroPage, 0x47,
        'R', 'M', 'B', '5', 1, Mode.ZeroPage, 0x57,
        'R', 'M', 'B', '6', 1, Mode.ZeroPage, 0x67,
        'R', 'M', 'B', '7', 1, Mode.ZeroPage, 0x77,
        'R', 'O', 'L', 0, 5, Mode.Accumulator, 0x2A, Mode.ZeroPage, 0x26, Mode.ZeroPageX, 0x36, Mode.Absolute, 0x2E, Mode.AbsoluteX, 0x3E,
        'R', 'O', 'R', 0, 5, Mode.Accumulator, 0x6A, Mode.ZeroPage, 0x66, Mode.ZeroPageX, 0x76, Mode.Absolute, 0x6E, Mode.AbsoluteX, 0x7E,
        'R', 'T', 'I', 0, 1, Mode.Implied, 0x40,
        'R', 'T', 'S', 0, 1, Mode.Implied, 0x60,
        'S', 'B', 'C', 0, 9, Mode.Immediate, 0xE9, Mode.ZeroPage, 0xE5, Mode.ZeroPageX, 0xF5, Mode.Absolute, 0xED, Mode.AbsoluteX, 0xFD, Mode.AbsoluteY, 0xF9, Mode.ZeroPageIndirectX, 0xE1, Mode.ZeroPageIndirectY, 0xF1, Mode.ZeroPageIndirect, 0xF2,
        'S', 'E', 'C', 0, 1, Mode.Implied, 0x38,
        'S', 'E', 'D', 0, 1, Mode.Implied, 0xF8,
        'S', 'E', 'I', 0, 1, Mode.Implied, 0x78,
        'S', 'M', 'B', '0', 1, Mode.ZeroPage, 0x87,
        'S', 'M', 'B', '1', 1, Mode.ZeroPage, 0x97,
        'S', 'M', 'B', '2', 1, Mode.ZeroPage, 0xA7,
        'S', 'M', 'B', '3', 1, Mode.ZeroPage, 0xB7,
        'S', 'M', 'B', '4', 1, Mode.ZeroPage, 0xC7,
        'S', 'M', 'B', '5', 1, Mode.ZeroPage, 0xD7,
        'S', 'M', 'B', '6', 1, Mode.ZeroPage, 0xE7,
        'S', 'M', 'B', '7', 1, Mode.ZeroPage, 0xF7,
        'S', 'T', 'A', 0, 8, Mode.ZeroPage, 0x85, Mode.ZeroPageX, 0x95, Mode.Absolute, 0x8D, Mode.AbsoluteX, 0x9D, Mode.AbsoluteY, 0x99, Mode.ZeroPageIndirectX, 0x81, Mode.ZeroPageIndirectY, 0x91, Mode.ZeroPageIndirect, 0x92,
        'S', 'T', 'P', 0, 1, Mode.Implied, 0xDB,
        'S', 'T', 'X', 0, 3, Mode.ZeroPage, 0x86, Mode.ZeroPageY, 0x96, Mode.Absolute, 0x8E,
        'S', 'T', 'Y', 0, 3, Mode.ZeroPage, 0x84, Mode.ZeroPageX, 0x94, Mode.Absolute, 0x8C,
        'S', 'T', 'Z', 0, 4, Mode.ZeroPage, 0x64, Mode.ZeroPageX, 0x74, Mode.Absolute, 0x9C, Mode.AbsoluteX, 0x9E,
        'T', 'A', 'X', 0, 1, Mode.Implied, 0xAA,
        'T', 'A', 'Y', 0, 1, Mode.Implied, 0xA8,
        'T', 'R', 'B', 0, 2, Mode.ZeroPage, 0x14, Mode.Absolute, 0x1C,
        'T', 'S', 'B', 0, 2, Mode.ZeroPage, 0x04, Mode.Absolute, 0x0C,
        'T', 'S', 'X', 0, 1, Mode.Implied, 0xBA,
        'T', 'X', 'A', 0, 1, Mode.Implied, 0x8A,
        'T', 'X', 'S', 0, 1, Mode.Implied, 0x9A,
        'T', 'Y', 'A', 0, 1, Mode.Implied, 0x98,
        'W', 'A', 'I', 0, 1, Mode.Implied, 0xCB,
        0
    };

    // AZ.r = characters, AZ.len = how many. Out: C set and AZ.opRec = its record if they are a
    // mnemonic.
    Find()
    {
        LDA AZ.len
        CMP #3
        if (Z) { LDA #0 STA AZ.t0 }
        else
        {
            CMP #4
            if (NZ) { CLC return; }
            LDY #3
            LDA [AZ.r], Y
            STA AZ.t0
        }
        LDA #(table % 256)
        STA AZ.opRecL
        LDA #(table / 256)
        STA AZ.opRecH
        loop
        {
            LDA [AZ.opRec]
            if (Z) { CLC return; }
            LDY #0
            LDA [AZ.opRec], Y
            CMP [AZ.r], Y
            if (Z)
            {
                INY
                LDA [AZ.opRec], Y
                CMP [AZ.r], Y
                if (Z)
                {
                    INY
                    LDA [AZ.opRec], Y
                    CMP [AZ.r], Y
                    if (Z)
                    {
                        INY
                        LDA [AZ.opRec], Y
                        CMP AZ.t0
                        if (Z) { SEC return; }
                    }
                }
            }
            // the next record: 5 + 2 x modes
            LDY #4
            LDA [AZ.opRec], Y
            ASL A
            CLC
            ADC #5
            CLC
            ADC AZ.opRecL
            STA AZ.opRecL
            if (C) { INC AZ.opRecH }
        }
    }

    // AZ.opRec = a mnemonic's record, A = a mode. Out: C set and A = the opcode if it has the mode.
    // A record's modes are in increasing order, so the scan stops at the first larger one.
    Lookup()
    {
        STA AZ.t0
        LDY #4
        LDA [AZ.opRec], Y
        ASL A
        ADC #5                                // C clear: the count is small
        STA AZ.t1                             // Y past the last mode
        LDY #5
        loop
        {
            LDA [AZ.opRec], Y
            CMP AZ.t0
            if (Z)
            {
                INY
                LDA [AZ.opRec], Y
                SEC
                return;
            }
            if (C) { CLC return; }            // past it
            INY
            INY
            CPY AZ.t1
            if (Z) { CLC return; }
        }
    }

    // AZ.opRec, A = mode. Out: C set if the mnemonic has that mode.
    Has()
    {
        Lookup();
    }
}

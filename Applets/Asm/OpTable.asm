unit OpTable
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // The 65C02S's instructions, made from the IDE's Opcodes table (src/Hopper6502.Asm/Opcodes.cs),
    // in alphabetical order.
    // A record is a mnemonic's three letters, its list of modes (an offset in modeLists), then
    // an opcode for each mode in the list. The bit instructions are a record each: BBR, BBS,
    // RMB and SMB, whose opcodes for 0 add n x 16 for n (BBR5 is 0x5F).

    enum Mode
    {
        Implied = 0, Accumulator = 1, Immediate = 2, ZeroPage = 3, ZeroPageX = 4, ZeroPageY = 5,
        Absolute = 6, AbsoluteX = 7, AbsoluteY = 8, Indirect = 9, IndirectX = 10,
        ZeroPageIndirectX = 11, ZeroPageIndirectY = 12, ZeroPageIndirect = 13,
        Relative = 14, ZeroPageRelative = 15,
    }

    // The lists: how many modes, then the modes in increasing order. The bit instructions' come first.
    const byte[] modeLists = {
        1, Mode.ZeroPageRelative,
        1, Mode.ZeroPage,
        1, Mode.Implied,
        1, Mode.Relative,
        1, Mode.Absolute,
        9, Mode.Immediate, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute, Mode.AbsoluteX, Mode.AbsoluteY,
           Mode.ZeroPageIndirectX, Mode.ZeroPageIndirectY, Mode.ZeroPageIndirect,
        8, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute, Mode.AbsoluteX, Mode.AbsoluteY,
           Mode.ZeroPageIndirectX, Mode.ZeroPageIndirectY, Mode.ZeroPageIndirect,
        5, Mode.Accumulator, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute, Mode.AbsoluteX,
        5, Mode.Immediate, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute, Mode.AbsoluteX,
        5, Mode.Immediate, Mode.ZeroPage, Mode.ZeroPageY, Mode.Absolute, Mode.AbsoluteY,
        3, Mode.Immediate, Mode.ZeroPage, Mode.Absolute,
        3, Mode.Absolute, Mode.Indirect, Mode.IndirectX,
        3, Mode.ZeroPage, Mode.ZeroPageY, Mode.Absolute,
        3, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute,
        4, Mode.ZeroPage, Mode.ZeroPageX, Mode.Absolute, Mode.AbsoluteX,
        2, Mode.ZeroPage, Mode.Absolute,
    };

    const byte lBitBranch = 0;     // BBRn, BBSn
    const byte lBit       = 2;     // RMBn, SMBn
    const byte lImplied   = 4;
    const byte lRelative  = 6;
    const byte lJsr       = 8;
    const byte lAlu       = 10;    // ADC AND CMP EOR LDA ORA SBC
    const byte lSta       = 20;
    const byte lShift     = 29;    // ASL DEC INC LSR ROL ROR
    const byte lLdy       = 35;    // BIT LDY
    const byte lLdx       = 41;
    const byte lCpx       = 47;    // CPX CPY
    const byte lJmp       = 51;
    const byte lStx       = 55;
    const byte lSty       = 59;
    const byte lStz       = 63;
    const byte lTrb       = 68;    // TRB TSB

    const byte[] table = {
        'A', 'D', 'C', lAlu, 0x69, 0x65, 0x75, 0x6D, 0x7D, 0x79, 0x61, 0x71, 0x72,
        'A', 'N', 'D', lAlu, 0x29, 0x25, 0x35, 0x2D, 0x3D, 0x39, 0x21, 0x31, 0x32,
        'A', 'S', 'L', lShift, 0x0A, 0x06, 0x16, 0x0E, 0x1E,
        'B', 'B', 'R', lBitBranch, 0x0F,
        'B', 'B', 'S', lBitBranch, 0x8F,
        'B', 'C', 'C', lRelative, 0x90,
        'B', 'C', 'S', lRelative, 0xB0,
        'B', 'E', 'Q', lRelative, 0xF0,
        'B', 'I', 'T', lLdy, 0x89, 0x24, 0x34, 0x2C, 0x3C,
        'B', 'M', 'I', lRelative, 0x30,
        'B', 'N', 'E', lRelative, 0xD0,
        'B', 'P', 'L', lRelative, 0x10,
        'B', 'R', 'A', lRelative, 0x80,
        'B', 'R', 'K', lImplied, 0x00,
        'B', 'V', 'C', lRelative, 0x50,
        'B', 'V', 'S', lRelative, 0x70,
        'C', 'L', 'C', lImplied, 0x18,
        'C', 'L', 'D', lImplied, 0xD8,
        'C', 'L', 'I', lImplied, 0x58,
        'C', 'L', 'V', lImplied, 0xB8,
        'C', 'M', 'P', lAlu, 0xC9, 0xC5, 0xD5, 0xCD, 0xDD, 0xD9, 0xC1, 0xD1, 0xD2,
        'C', 'P', 'X', lCpx, 0xE0, 0xE4, 0xEC,
        'C', 'P', 'Y', lCpx, 0xC0, 0xC4, 0xCC,
        'D', 'E', 'C', lShift, 0x3A, 0xC6, 0xD6, 0xCE, 0xDE,
        'D', 'E', 'X', lImplied, 0xCA,
        'D', 'E', 'Y', lImplied, 0x88,
        'E', 'O', 'R', lAlu, 0x49, 0x45, 0x55, 0x4D, 0x5D, 0x59, 0x41, 0x51, 0x52,
        'I', 'N', 'C', lShift, 0x1A, 0xE6, 0xF6, 0xEE, 0xFE,
        'I', 'N', 'X', lImplied, 0xE8,
        'I', 'N', 'Y', lImplied, 0xC8,
        'J', 'M', 'P', lJmp, 0x4C, 0x6C, 0x7C,
        'J', 'S', 'R', lJsr, 0x20,
        'L', 'D', 'A', lAlu, 0xA9, 0xA5, 0xB5, 0xAD, 0xBD, 0xB9, 0xA1, 0xB1, 0xB2,
        'L', 'D', 'X', lLdx, 0xA2, 0xA6, 0xB6, 0xAE, 0xBE,
        'L', 'D', 'Y', lLdy, 0xA0, 0xA4, 0xB4, 0xAC, 0xBC,
        'L', 'S', 'R', lShift, 0x4A, 0x46, 0x56, 0x4E, 0x5E,
        'N', 'O', 'P', lImplied, 0xEA,
        'O', 'R', 'A', lAlu, 0x09, 0x05, 0x15, 0x0D, 0x1D, 0x19, 0x01, 0x11, 0x12,
        'P', 'H', 'A', lImplied, 0x48,
        'P', 'H', 'P', lImplied, 0x08,
        'P', 'H', 'X', lImplied, 0xDA,
        'P', 'H', 'Y', lImplied, 0x5A,
        'P', 'L', 'A', lImplied, 0x68,
        'P', 'L', 'P', lImplied, 0x28,
        'P', 'L', 'X', lImplied, 0xFA,
        'P', 'L', 'Y', lImplied, 0x7A,
        'R', 'M', 'B', lBit, 0x07,
        'R', 'O', 'L', lShift, 0x2A, 0x26, 0x36, 0x2E, 0x3E,
        'R', 'O', 'R', lShift, 0x6A, 0x66, 0x76, 0x6E, 0x7E,
        'R', 'T', 'I', lImplied, 0x40,
        'R', 'T', 'S', lImplied, 0x60,
        'S', 'B', 'C', lAlu, 0xE9, 0xE5, 0xF5, 0xED, 0xFD, 0xF9, 0xE1, 0xF1, 0xF2,
        'S', 'E', 'C', lImplied, 0x38,
        'S', 'E', 'D', lImplied, 0xF8,
        'S', 'E', 'I', lImplied, 0x78,
        'S', 'M', 'B', lBit, 0x87,
        'S', 'T', 'A', lSta, 0x85, 0x95, 0x8D, 0x9D, 0x99, 0x81, 0x91, 0x92,
        'S', 'T', 'P', lImplied, 0xDB,
        'S', 'T', 'X', lStx, 0x86, 0x96, 0x8E,
        'S', 'T', 'Y', lSty, 0x84, 0x94, 0x8C,
        'S', 'T', 'Z', lStz, 0x64, 0x74, 0x9C, 0x9E,
        'T', 'A', 'X', lImplied, 0xAA,
        'T', 'A', 'Y', lImplied, 0xA8,
        'T', 'R', 'B', lTrb, 0x14, 0x1C,
        'T', 'S', 'B', lTrb, 0x04, 0x0C,
        'T', 'S', 'X', lImplied, 0xBA,
        'T', 'X', 'A', lImplied, 0x8A,
        'T', 'X', 'S', lImplied, 0x9A,
        'T', 'Y', 'A', lImplied, 0x98,
        'W', 'A', 'I', lImplied, 0xCB,
        0xFF                                  // after every name (Find stops at a record past it)
    };

    // AZ.r = characters, AZ.len = how many. Out: C set, AZ.opRec = its record and A = its name
    // entry's flags (Names.IsMnemonic, and n x 16 for BBRn ... SMBn) if they are a mnemonic;
    // C clear and A = 0 if not.
    Find()
    {
        STZ AZ.t0                             // a bit instruction's flags (0: three letters)
        LDA AZ.len
        CMP #4
        if (Z)
        {
            LDY #3
            LDA [AZ.r], Y
            SEC
            SBC #'0'
            CMP #8
            if (C)
            {
none:
                LDA #0
                CLC
                return;
            }
            ASL A
            ASL A
            ASL A
            ASL A
            ORA # Names.IsMnemonic
            STA AZ.t0
        }
        else
        {
            CMP #3
            BNE none
        }
        LDA #(table % 256)
        STA AZ.opRecL
        LDA #(table / 256)
        STA AZ.opRecH
        loop
        {
            LDY #0
            loop
            {
                LDA [AZ.opRec], Y
                CMP [AZ.r], Y
                BEQ same
                BCS none                      // a record past the name (or the end): none after it
                break;
same:
                INY
                CPY #3
                if (Z)
                {
                    LDA [AZ.opRec], Y         // the list: a bit instruction's is below lImplied
                    CMP # lImplied
                    LDA AZ.t0
                    if (NC)
                    {
                        if (NZ) { SEC return; }
                    }
                    else
                    {
                        if (Z) { LDA # Names.IsMnemonic SEC return; }
                    }
                    break;
                }
            }
            // the next record: 4 + modes
            Modes();
            CLC
            ADC #4
            ADC AZ.opRecL
            STA AZ.opRecL
            if (C) { INC AZ.opRecH }
        }
    }

    // AZ.opRec = a mnemonic's record. Out: A = how many modes it has, X = its list in modeLists
    // (the first mode at modeLists+1, X).
    Modes()
    {
        LDY #3
        LDA [AZ.opRec], Y
        TAX
        LDA modeLists, X
    }

    // AZ.opRec = a mnemonic's record (AZ.opDig its n x 16), A = a mode. Out: C set and A = the
    // opcode if it has the mode. The modes are in increasing order, so the scan stops at the
    // first larger one.
    Lookup()
    {
        STA AZ.t0
        LDY #3                                // Modes(), here for speed
        LDA [AZ.opRec], Y
        TAX
        LDA modeLists, X
        STA AZ.t1
        LDY #4
        loop
        {
            LDA modeLists+1, X
            CMP AZ.t0
            if (Z)
            {
                LDA [AZ.opRec], Y
                CLC
                ADC AZ.opDig
                SEC
                return;
            }
            if (C) { CLC return; }            // past it
            INX
            INY
            DEC AZ.t1
            if (Z) { CLC return; }
        }
    }
}

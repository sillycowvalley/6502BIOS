unit OpTable
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt, Exports;

    // The 65C02S's instructions, made from the IDE's Opcodes table (src/Hopper6502.Asm/Opcodes.cs),
    // in alphabetical order.
    // A record is a mnemonic's three letters packed in 15 bits (A = 0 ... Z = 25, five bits
    // each, the first highest; high byte first, so the order is alphabetical), its list of modes
    // (an offset in modeLists), then an opcode for each mode in the list. The bit instructions are a record each: BBR, BBS,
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
        0x00, 0x62, lAlu, 0x69, 0x65, 0x75, 0x6D, 0x7D, 0x79, 0x61, 0x71, 0x72, // ADC
        0x01, 0xA3, lAlu, 0x29, 0x25, 0x35, 0x2D, 0x3D, 0x39, 0x21, 0x31, 0x32, // AND
        0x02, 0x4B, lShift, 0x0A, 0x06, 0x16, 0x0E, 0x1E,       // ASL
        0x04, 0x31, lBitBranch, 0x0F,                           // BBR
        0x04, 0x32, lBitBranch, 0x8F,                           // BBS
        0x04, 0x42, lRelative, 0x90,                            // BCC
        0x04, 0x52, lRelative, 0xB0,                            // BCS
        0x04, 0x90, lRelative, 0xF0,                            // BEQ
        0x05, 0x13, lLdy, 0x89, 0x24, 0x34, 0x2C, 0x3C,         // BIT
        0x05, 0x88, lRelative, 0x30,                            // BMI
        0x05, 0xA4, lRelative, 0xD0,                            // BNE
        0x05, 0xEB, lRelative, 0x10,                            // BPL
        0x06, 0x20, lRelative, 0x80,                            // BRA
        0x06, 0x2A, lImplied, 0x00,                             // BRK
        0x06, 0xA2, lRelative, 0x50,                            // BVC
        0x06, 0xB2, lRelative, 0x70,                            // BVS
        0x09, 0x62, lImplied, 0x18,                             // CLC
        0x09, 0x63, lImplied, 0xD8,                             // CLD
        0x09, 0x68, lImplied, 0x58,                             // CLI
        0x09, 0x75, lImplied, 0xB8,                             // CLV
        0x09, 0x8F, lAlu, 0xC9, 0xC5, 0xD5, 0xCD, 0xDD, 0xD9, 0xC1, 0xD1, 0xD2, // CMP
        0x09, 0xF7, lCpx, 0xE0, 0xE4, 0xEC,                     // CPX
        0x09, 0xF8, lCpx, 0xC0, 0xC4, 0xCC,                     // CPY
        0x0C, 0x82, lShift, 0x3A, 0xC6, 0xD6, 0xCE, 0xDE,       // DEC
        0x0C, 0x97, lImplied, 0xCA,                             // DEX
        0x0C, 0x98, lImplied, 0x88,                             // DEY
        0x11, 0xD1, lAlu, 0x49, 0x45, 0x55, 0x4D, 0x5D, 0x59, 0x41, 0x51, 0x52, // EOR
        0x21, 0xA2, lShift, 0x1A, 0xE6, 0xF6, 0xEE, 0xFE,       // INC
        0x21, 0xB7, lImplied, 0xE8,                             // INX
        0x21, 0xB8, lImplied, 0xC8,                             // INY
        0x25, 0x8F, lJmp, 0x4C, 0x6C, 0x7C,                     // JMP
        0x26, 0x51, lJsr, 0x20,                                 // JSR
        0x2C, 0x60, lAlu, 0xA9, 0xA5, 0xB5, 0xAD, 0xBD, 0xB9, 0xA1, 0xB1, 0xB2, // LDA
        0x2C, 0x77, lLdx, 0xA2, 0xA6, 0xB6, 0xAE, 0xBE,         // LDX
        0x2C, 0x78, lLdy, 0xA0, 0xA4, 0xB4, 0xAC, 0xBC,         // LDY
        0x2E, 0x51, lShift, 0x4A, 0x46, 0x56, 0x4E, 0x5E,       // LSR
        0x35, 0xCF, lImplied, 0xEA,                             // NOP
        0x3A, 0x20, lAlu, 0x09, 0x05, 0x15, 0x0D, 0x1D, 0x19, 0x01, 0x11, 0x12, // ORA
        0x3C, 0xE0, lImplied, 0x48,                             // PHA
        0x3C, 0xEF, lImplied, 0x08,                             // PHP
        0x3C, 0xF7, lImplied, 0xDA,                             // PHX
        0x3C, 0xF8, lImplied, 0x5A,                             // PHY
        0x3D, 0x60, lImplied, 0x68,                             // PLA
        0x3D, 0x6F, lImplied, 0x28,                             // PLP
        0x3D, 0x77, lImplied, 0xFA,                             // PLX
        0x3D, 0x78, lImplied, 0x7A,                             // PLY
        0x45, 0x81, lBit, 0x07,                                 // RMB
        0x45, 0xCB, lShift, 0x2A, 0x26, 0x36, 0x2E, 0x3E,       // ROL
        0x45, 0xD1, lShift, 0x6A, 0x66, 0x76, 0x6E, 0x7E,       // ROR
        0x46, 0x68, lImplied, 0x40,                             // RTI
        0x46, 0x72, lImplied, 0x60,                             // RTS
        0x48, 0x22, lAlu, 0xE9, 0xE5, 0xF5, 0xED, 0xFD, 0xF9, 0xE1, 0xF1, 0xF2, // SBC
        0x48, 0x82, lImplied, 0x38,                             // SEC
        0x48, 0x83, lImplied, 0xF8,                             // SED
        0x48, 0x88, lImplied, 0x78,                             // SEI
        0x49, 0x81, lBit, 0x87,                                 // SMB
        0x4A, 0x60, lSta, 0x85, 0x95, 0x8D, 0x9D, 0x99, 0x81, 0x91, 0x92, // STA
        0x4A, 0x6F, lImplied, 0xDB,                             // STP
        0x4A, 0x77, lStx, 0x86, 0x96, 0x8E,                     // STX
        0x4A, 0x78, lSty, 0x84, 0x94, 0x8C,                     // STY
        0x4A, 0x79, lStz, 0x64, 0x74, 0x9C, 0x9E,               // STZ
        0x4C, 0x17, lImplied, 0xAA,                             // TAX
        0x4C, 0x18, lImplied, 0xA8,                             // TAY
        0x4E, 0x21, lTrb, 0x14, 0x1C,                           // TRB
        0x4E, 0x41, lTrb, 0x04, 0x0C,                           // TSB
        0x4E, 0x57, lImplied, 0xBA,                             // TSX
        0x4E, 0xE0, lImplied, 0x8A,                             // TXA
        0x4E, 0xF2, lImplied, 0x9A,                             // TXS
        0x4F, 0x00, lImplied, 0x98,                             // TYA
        0x58, 0x08, lImplied, 0xCB,                             // WAI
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
        // the three letters packed as in the table: AZ.t1, AZ.t2 (high, low)
        STZ AZ.t1
        STZ AZ.t2
        LDY #0
        loop
        {
            LDX #5
            loop
            {
                ASL AZ.t2
                ROL AZ.t1
                DEX
                if (Z) { break; }
            }
            LDA [AZ.r], Y
            SEC
            SBC #'A'
            CMP #26
            BCS none                          // not a capital letter
            ORA AZ.t2
            STA AZ.t2
            INY
            CPY #3
            if (Z) { break; }
        }
        LDA #(table % 256)
        STA AZ.opRecL
        LDA #(table / 256)
        STA AZ.opRecH
        loop
        {
            LDA [AZ.opRec]
            CMP AZ.t1
            if (Z)
            {
                LDY #1
                LDA [AZ.opRec], Y
                CMP AZ.t2
                if (Z)
                {
                    INY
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
                    BRA none                  // (BBR without its digit, BBR5 is not BBR)
                }
            }
            BCS none                          // a record past the name (or the end): none after it
            // the next record: 3 + modes
            Modes();
            CLC
            ADC #3
            ADC AZ.opRecL
            STA AZ.opRecL
            if (C) { INC AZ.opRecH }
        }
    }

    // AZ.opRec = a mnemonic's record. Out: A = how many modes it has, X = its list in modeLists
    // (the first mode at modeLists+1, X).
    Modes()
    {
        LDY #2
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
        LDY #2                                // Modes(), here for speed
        LDA [AZ.opRec], Y
        TAX
        LDA modeLists, X
        STA AZ.t1
        LDY #3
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

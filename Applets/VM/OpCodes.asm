unit OpCodes
{
    // The Hopper VM's instructions: one even byte each, the operand after it (Applets/VM/Docs/VM.md).
    // The numbers are src/Hopper6502.Hopper/OpCode.cs's; OpCodeTests holds the two to each other.
    // The VM's handlers are the labels of Runtime.Execute() named as these members, gathered into
    // Runtime.opCodeJumps by the assembler.
    enum OpCode
    {
        HALT     = 0x00,
        PUSHI    = 0x02,
        PUSHIB   = 0x04,
        PUSHI0   = 0x06,
        PUSHI1   = 0x08,
        PUSHIM1  = 0x0A,
        PUSHA    = 0x0C,
        PUSHL    = 0x0E,
        STL      = 0x10,
        PUSHLL   = 0x12,
        STLL     = 0x14,
        INCL     = 0x16,
        INCLU    = 0x18,
        DECL     = 0x1A,
        DECLU    = 0x1C,
        PUSHG    = 0x1E,
        STG      = 0x20,
        PUSHGL   = 0x22,
        STGL     = 0x24,
        PUSHLR   = 0x26,
        STLR     = 0x28,
        PUSHGR   = 0x2A,
        STGR     = 0x2C,
        DROPR    = 0x2E,
        RELL     = 0x30,
        PUSHLA   = 0x32,
        PUSHRL   = 0x34,
        STRL     = 0x36,
        DROP     = 0x38,
        DROP2    = 0x3A,
        DUP      = 0x3C,
        SWAP     = 0x3E,
        ADD      = 0x40,
        SUB      = 0x42,
        MUL      = 0x44,
        DIV      = 0x46,
        MOD      = 0x48,
        NEG      = 0x4A,
        ADDU     = 0x4C,
        SUBU     = 0x4E,
        MULU     = 0x50,
        DIVU     = 0x52,
        MODU     = 0x54,
        AND      = 0x56,
        OR       = 0x58,
        XOR      = 0x5A,
        COM      = 0x5C,
        NOT      = 0x5E,
        SHL      = 0x60,
        SHR      = 0x62,
        ADDI     = 0x64,
        ADDUI    = 0x66,
        CHKB     = 0x68,
        CHK15    = 0x6A,
        EQ       = 0x6C,
        NE       = 0x6E,
        LT       = 0x70,
        LE       = 0x72,
        GT       = 0x74,
        GE       = 0x76,
        LTU      = 0x78,
        LEU      = 0x7A,
        GTU      = 0x7C,
        GEU      = 0x7E,
        JMP      = 0x80,
        JZ       = 0x82,
        JNZ      = 0x84,
        JMPB     = 0x86,
        JZB      = 0x88,
        JNZB     = 0x8A,
        CALL     = 0x8C,
        ENTER    = 0x8E,
        RET      = 0x90,
        RET1     = 0x92,
        RET2     = 0x94,
        ADDL     = 0x96,
        SUBL     = 0x98,
        MULL     = 0x9A,
        DIVL     = 0x9C,
        MODL     = 0x9E,
        NEGL     = 0xA0,
        EQL      = 0xA2,
        NEL      = 0xA4,
        LTL      = 0xA6,
        LEL      = 0xA8,
        GTL      = 0xAA,
        GEL      = 0xAC,
        WIDEN    = 0xAE,
        WIDENU   = 0xB0,
        NARROWI  = 0xB2,
        NARROWU  = 0xB4,
        SLEN     = 0xB6,
        SGET     = 0xB8,
        SCAT     = 0xBA,
        SCATC    = 0xBC,
        SEQ      = 0xBE,
        ANEW     = 0xC0,
        AGETL    = 0xC2,
        ASETL    = 0xC4,
        AGETG    = 0xC6,
        ASETG    = 0xC8,
        ACNT     = 0xCA,
        SYS      = 0xCC,
        BIOS     = 0xCE,
        PUSHZP   = 0xD0,
        STZP     = 0xD2,
        READB    = 0xD4,
        WRITEB   = 0xD6,
        READW    = 0xD8,
        WRITEW   = 0xDA,
        PUSHC    = 0xDC,
        JEQ      = 0xDE,
        JNE      = 0xE0,
        JLT      = 0xE2,
        JLE      = 0xE4,
        JGT      = 0xE6,
        JGE      = 0xE8,
        JLTU     = 0xEA,
        JLEU     = 0xEC,
        JGTU     = 0xEE,
        JGEU     = 0xF0,
        CNVB     = 0xF2,
    }

    // What follows an opcode (src/Hopper6502.Hopper/OpCode.cs's Operand)
    enum Arguments
    {
        None     = 0,
        Byte     = 1,   // a byte (0..255, or -128..-1)
        Relative = 2,   // a signed byte: a jump from the byte after it
        Word     = 3,   // a word
        Address  = 4,   // a word the VM relocates
    }

    // vasm's names: the opcode, its operand, the name's length, the name; 0xFF ends it
    const byte[] opCodes = {
        OpCode.HALT,     Arguments.None,     4, 'H','A','L','T',
        OpCode.PUSHI,    Arguments.Word,     5, 'P','U','S','H','I',
        OpCode.PUSHIB,   Arguments.Byte,     6, 'P','U','S','H','I','B',
        OpCode.PUSHI0,   Arguments.None,     6, 'P','U','S','H','I','0',
        OpCode.PUSHI1,   Arguments.None,     6, 'P','U','S','H','I','1',
        OpCode.PUSHIM1,  Arguments.None,     7, 'P','U','S','H','I','M','1',
        OpCode.PUSHA,    Arguments.Address,  5, 'P','U','S','H','A',
        OpCode.PUSHL,    Arguments.Byte,     5, 'P','U','S','H','L',
        OpCode.STL,      Arguments.Byte,     3, 'S','T','L',
        OpCode.PUSHLL,   Arguments.Byte,     6, 'P','U','S','H','L','L',
        OpCode.STLL,     Arguments.Byte,     4, 'S','T','L','L',
        OpCode.INCL,     Arguments.Byte,     4, 'I','N','C','L',
        OpCode.INCLU,    Arguments.Byte,     5, 'I','N','C','L','U',
        OpCode.DECL,     Arguments.Byte,     4, 'D','E','C','L',
        OpCode.DECLU,    Arguments.Byte,     5, 'D','E','C','L','U',
        OpCode.PUSHG,    Arguments.Address,  5, 'P','U','S','H','G',
        OpCode.STG,      Arguments.Address,  3, 'S','T','G',
        OpCode.PUSHGL,   Arguments.Address,  6, 'P','U','S','H','G','L',
        OpCode.STGL,     Arguments.Address,  4, 'S','T','G','L',
        OpCode.PUSHLR,   Arguments.Byte,     6, 'P','U','S','H','L','R',
        OpCode.STLR,     Arguments.Byte,     4, 'S','T','L','R',
        OpCode.PUSHGR,   Arguments.Address,  6, 'P','U','S','H','G','R',
        OpCode.STGR,     Arguments.Address,  4, 'S','T','G','R',
        OpCode.DROPR,    Arguments.None,     5, 'D','R','O','P','R',
        OpCode.RELL,     Arguments.Byte,     4, 'R','E','L','L',
        OpCode.PUSHLA,   Arguments.Byte,     6, 'P','U','S','H','L','A',
        OpCode.PUSHRL,   Arguments.Byte,     6, 'P','U','S','H','R','L',
        OpCode.STRL,     Arguments.Byte,     4, 'S','T','R','L',
        OpCode.DROP,     Arguments.None,     4, 'D','R','O','P',
        OpCode.DROP2,    Arguments.None,     5, 'D','R','O','P','2',
        OpCode.DUP,      Arguments.None,     3, 'D','U','P',
        OpCode.SWAP,     Arguments.None,     4, 'S','W','A','P',
        OpCode.ADD,      Arguments.None,     3, 'A','D','D',
        OpCode.SUB,      Arguments.None,     3, 'S','U','B',
        OpCode.MUL,      Arguments.None,     3, 'M','U','L',
        OpCode.DIV,      Arguments.None,     3, 'D','I','V',
        OpCode.MOD,      Arguments.None,     3, 'M','O','D',
        OpCode.NEG,      Arguments.None,     3, 'N','E','G',
        OpCode.ADDU,     Arguments.None,     4, 'A','D','D','U',
        OpCode.SUBU,     Arguments.None,     4, 'S','U','B','U',
        OpCode.MULU,     Arguments.None,     4, 'M','U','L','U',
        OpCode.DIVU,     Arguments.None,     4, 'D','I','V','U',
        OpCode.MODU,     Arguments.None,     4, 'M','O','D','U',
        OpCode.AND,      Arguments.None,     3, 'A','N','D',
        OpCode.OR,       Arguments.None,     2, 'O','R',
        OpCode.XOR,      Arguments.None,     3, 'X','O','R',
        OpCode.COM,      Arguments.None,     3, 'C','O','M',
        OpCode.NOT,      Arguments.None,     3, 'N','O','T',
        OpCode.SHL,      Arguments.None,     3, 'S','H','L',
        OpCode.SHR,      Arguments.None,     3, 'S','H','R',
        OpCode.ADDI,     Arguments.Byte,     4, 'A','D','D','I',
        OpCode.ADDUI,    Arguments.Byte,     5, 'A','D','D','U','I',
        OpCode.CHKB,     Arguments.None,     4, 'C','H','K','B',
        OpCode.CHK15,    Arguments.None,     5, 'C','H','K','1','5',
        OpCode.EQ,       Arguments.None,     2, 'E','Q',
        OpCode.NE,       Arguments.None,     2, 'N','E',
        OpCode.LT,       Arguments.None,     2, 'L','T',
        OpCode.LE,       Arguments.None,     2, 'L','E',
        OpCode.GT,       Arguments.None,     2, 'G','T',
        OpCode.GE,       Arguments.None,     2, 'G','E',
        OpCode.LTU,      Arguments.None,     3, 'L','T','U',
        OpCode.LEU,      Arguments.None,     3, 'L','E','U',
        OpCode.GTU,      Arguments.None,     3, 'G','T','U',
        OpCode.GEU,      Arguments.None,     3, 'G','E','U',
        OpCode.JMP,      Arguments.Address,  3, 'J','M','P',
        OpCode.JZ,       Arguments.Address,  2, 'J','Z',
        OpCode.JNZ,      Arguments.Address,  3, 'J','N','Z',
        OpCode.JMPB,     Arguments.Relative, 4, 'J','M','P','B',
        OpCode.JZB,      Arguments.Relative, 3, 'J','Z','B',
        OpCode.JNZB,     Arguments.Relative, 4, 'J','N','Z','B',
        OpCode.CALL,     Arguments.Address,  4, 'C','A','L','L',
        OpCode.ENTER,    Arguments.Byte,     5, 'E','N','T','E','R',
        OpCode.RET,      Arguments.Byte,     3, 'R','E','T',
        OpCode.RET1,     Arguments.Byte,     4, 'R','E','T','1',
        OpCode.RET2,     Arguments.Byte,     4, 'R','E','T','2',
        OpCode.ADDL,     Arguments.None,     4, 'A','D','D','L',
        OpCode.SUBL,     Arguments.None,     4, 'S','U','B','L',
        OpCode.MULL,     Arguments.None,     4, 'M','U','L','L',
        OpCode.DIVL,     Arguments.None,     4, 'D','I','V','L',
        OpCode.MODL,     Arguments.None,     4, 'M','O','D','L',
        OpCode.NEGL,     Arguments.None,     4, 'N','E','G','L',
        OpCode.EQL,      Arguments.None,     3, 'E','Q','L',
        OpCode.NEL,      Arguments.None,     3, 'N','E','L',
        OpCode.LTL,      Arguments.None,     3, 'L','T','L',
        OpCode.LEL,      Arguments.None,     3, 'L','E','L',
        OpCode.GTL,      Arguments.None,     3, 'G','T','L',
        OpCode.GEL,      Arguments.None,     3, 'G','E','L',
        OpCode.WIDEN,    Arguments.None,     5, 'W','I','D','E','N',
        OpCode.WIDENU,   Arguments.None,     6, 'W','I','D','E','N','U',
        OpCode.NARROWI,  Arguments.None,     7, 'N','A','R','R','O','W','I',
        OpCode.NARROWU,  Arguments.None,     7, 'N','A','R','R','O','W','U',
        OpCode.SLEN,     Arguments.None,     4, 'S','L','E','N',
        OpCode.SGET,     Arguments.None,     4, 'S','G','E','T',
        OpCode.SCAT,     Arguments.None,     4, 'S','C','A','T',
        OpCode.SCATC,    Arguments.None,     5, 'S','C','A','T','C',
        OpCode.SEQ,      Arguments.None,     3, 'S','E','Q',
        OpCode.ANEW,     Arguments.Byte,     4, 'A','N','E','W',
        OpCode.AGETL,    Arguments.Byte,     5, 'A','G','E','T','L',
        OpCode.ASETL,    Arguments.Byte,     5, 'A','S','E','T','L',
        OpCode.AGETG,    Arguments.Address,  5, 'A','G','E','T','G',
        OpCode.ASETG,    Arguments.Address,  5, 'A','S','E','T','G',
        OpCode.ACNT,     Arguments.None,     4, 'A','C','N','T',
        OpCode.SYS,      Arguments.Byte,     3, 'S','Y','S',
        OpCode.BIOS,     Arguments.Byte,     4, 'B','I','O','S',
        OpCode.PUSHZP,   Arguments.Byte,     6, 'P','U','S','H','Z','P',
        OpCode.STZP,     Arguments.Byte,     4, 'S','T','Z','P',
        OpCode.READB,    Arguments.None,     5, 'R','E','A','D','B',
        OpCode.WRITEB,   Arguments.None,     6, 'W','R','I','T','E','B',
        OpCode.READW,    Arguments.None,     5, 'R','E','A','D','W',
        OpCode.WRITEW,   Arguments.None,     6, 'W','R','I','T','E','W',
        OpCode.PUSHC,    Arguments.Address,  5, 'P','U','S','H','C',
        OpCode.JEQ,      Arguments.Relative, 3, 'J','E','Q',
        OpCode.JNE,      Arguments.Relative, 3, 'J','N','E',
        OpCode.JLT,      Arguments.Relative, 3, 'J','L','T',
        OpCode.JLE,      Arguments.Relative, 3, 'J','L','E',
        OpCode.JGT,      Arguments.Relative, 3, 'J','G','T',
        OpCode.JGE,      Arguments.Relative, 3, 'J','G','E',
        OpCode.JLTU,     Arguments.Relative, 4, 'J','L','T','U',
        OpCode.JLEU,     Arguments.Relative, 4, 'J','L','E','U',
        OpCode.JGTU,     Arguments.Relative, 4, 'J','G','T','U',
        OpCode.JGEU,     Arguments.Relative, 4, 'J','G','E','U',
        OpCode.CNVB,     Arguments.None,     4, 'C','N','V','B',
        0xFF
    };

    // Input: STR points to the name to find, A = its length
    // Output: C if found, NC if not; A = the opcode, Y = its Arguments
    // Uses ACC, IDX, IDY. An entry's name starts at offset 3, so with IDY = STR - 3 one index Y
    // walks both names.
    FindOpCode()
    {
        STA ZP.ACCL          // the length
        CLC
        ADC #3
        STA ZP.ACCH          // Y at the end of the name
        SEC
        LDA ZP.STRL
        SBC #3
        STA ZP.IDYL
        LDA ZP.STRH
        SBC #0
        STA ZP.IDYH
        LDA #(opCodes % 256)
        STA ZP.IDXL
        LDA #(opCodes / 256)
        STA ZP.IDXH
        loop
        {
            LDA [ZP.IDX]
            CMP #0xFF
            if (Z)
            {
                CLC          // not found
                break;
            }
            LDY #2
            LDA [ZP.IDX], Y  // the name's length
            CMP ZP.ACCL
            if (Z)
            {
                INY
                loop
                {
                    LDA [ZP.IDX], Y
                    CMP [ZP.IDY], Y
                    if (NZ) { break; }
                    INY
                    CPY ZP.ACCH
                    if (Z) { break; }
                }
                if (Z)
                {
                    LDY #1
                    LDA [ZP.IDX], Y  // its Arguments
                    TAY
                    LDA [ZP.IDX]     // the opcode
                    SEC
                    break;
                }
                LDY #2
                LDA [ZP.IDX], Y
            }
            SEC                  // the next entry: IDX += 3 + the name's length
            ADC #2
            ADC ZP.IDXL          // C is clear: the length is small
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
    }
}

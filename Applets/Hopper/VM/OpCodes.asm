unit OpCodes
{
    friend Pass, Output;           // the board's Hopper compiler writes these names (Compiler/Pass.asm, Output.asm)

    // The Hopper VM's instructions: one even byte each, the operand after it (Applets/Hopper/VM/Docs/HVM.md).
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
        JEQLI    = 0x96,
        JNELI    = 0x98,
        JLTLI    = 0x9A,
        JLELI    = 0x9C,
        JGTLI    = 0x9E,
        JGELI    = 0xA0,
        JLTULI   = 0xA2,
        JLEULI   = 0xA4,
        JGTULI   = 0xA6,
        JGEULI   = 0xA8,
        ADDLL    = 0xAA,
        ADDULL   = 0xAC,
        AGETGL   = 0xAE,
        ASETGL   = 0xB0,
        AGETLL   = 0xB2,
        ASETLL   = 0xB4,
        PUSHL2   = 0xCE,
        SUBI     = 0xD0,
        SUBUI    = 0xD2,
        PADDI    = 0xD4,
        PADDUI   = 0xD6,
        PSUBI    = 0xD8,
        PSUBUI   = 0xDA,
        MULLL    = 0xF4,
        DIVLL    = 0xF6,
        DIVIB    = 0xF8,
        INCJLELI = 0xFA,
        EXT      = 0xFE,
    }

    // The instructions behind EXT (0xFE): EXT, then one of these, then the operand
    enum ExtOpCode
    {
        ADDL     = 0x02,
        SUBL     = 0x04,
        MULL     = 0x06,
        DIVL     = 0x08,
        MODL     = 0x0A,
        NEGL     = 0x0C,
        EQL      = 0x0E,
        NEL      = 0x10,
        LTL      = 0x12,
        LEL      = 0x14,
        GTL      = 0x16,
        GEL      = 0x18,
        WIDEN    = 0x1A,
        WIDENU   = 0x1C,
        NARROWI  = 0x1E,
        NARROWU  = 0x20,
        BIOS     = 0x22,
        PUSHZP   = 0x24,
        STZP     = 0x26,
        READB    = 0x28,
        WRITEB   = 0x2A,
        READW    = 0x2C,
        WRITEW   = 0x2E,
        RNEW     = 0x30,
        RGET     = 0x32,
        RSETL    = 0x34,
        RSETG    = 0x36,
        LNEW     = 0x38,
        LGET     = 0x3A,
        LSET     = 0x3C,
        LAPP     = 0x3E,
        LINS     = 0x40,
        LREM     = 0x42,
        LCLR     = 0x44,
        CALLI    = 0x46,
        FADD     = 0x48,         // the float part's (hvmf): float, two values like a long
        FSUB     = 0x4A,
        FMUL     = 0x4C,
        FDIV     = 0x4E,
        FNEG     = 0x50,
        FEQ      = 0x52,
        FNE      = 0x54,
        FLT      = 0x56,
        FLE      = 0x58,
        FGT      = 0x5A,
        FGE      = 0x5C,
        FFROML   = 0x5E,
        FTOL     = 0x60,
        FADDL    = 0x62,         // fused: PUSHLL and FADD, FSUB, FMUL
        FSUBL    = 0x64,
        FMULL    = 0x66,
        ANDL     = 0x68,         // long: & | ^ ~ << >>
        ORL      = 0x6A,
        XORL     = 0x6C,
        COML     = 0x6E,
        SHLL     = 0x70,
        SHRL     = 0x72,
        SCMP     = 0x74,         // strings: -1, 0 or 1
        PUSHRLL  = 0x76,         // a ref to a long or float: its value; stored through
        STRLL    = 0x78,         // (the last hvm and hvmf have: Runtime copies the handlers up to it)
#ifdef DEBUGGER
        LINE     = 0x7A,         // a debug build's statement (hvmd only): the file's number * 2048 + the line
#endif
    }

    // What follows an opcode (src/Hopper6502.Hopper/OpCode.cs's Operand)
    enum Arguments
    {
        None     = 0,
        Byte     = 1,   // a byte (0..255, or -128..-1)
        Relative = 2,   // a signed byte: a jump from the byte after it
        Word     = 3,   // a word
        Address  = 4,   // a word the VM relocates
        ByteByte = 5,   // two bytes (two locals)
        AddressByte = 6,       // a relocated word, then a byte (a global and a local)
        ByteWordRelative = 7,  // a byte, a word, a signed byte (a local, a constant, a jump)
        Extended = 0x80,       // added to the operand's kind: the instruction is EXT and this
    }

    // Each Arguments' parts in order (up to three, 0 ends them): Byte, Relative, Word or Address
    const byte[] ArgumentParts = {
        0, 0, 0,                                                       // None
        Arguments.Byte, 0, 0,                                          // Byte
        Arguments.Relative, 0, 0,                                      // Relative
        Arguments.Word, 0, 0,                                          // Word
        Arguments.Address, 0, 0,                                       // Address
        Arguments.Byte, Arguments.Byte, 0,                             // ByteByte
        Arguments.Address, Arguments.Byte, 0,                          // AddressByte
        Arguments.Byte, Arguments.Word, Arguments.Relative, 0,         // ByteWordRelative (and its end)
    };

    // hasm's names: the opcode, its operand, the name's length, the name; 0xFF ends it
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
        ExtOpCode.ADDL,  Arguments.None | Arguments.Extended,     4, 'A','D','D','L',
        ExtOpCode.SUBL,  Arguments.None | Arguments.Extended,     4, 'S','U','B','L',
        ExtOpCode.MULL,  Arguments.None | Arguments.Extended,     4, 'M','U','L','L',
        ExtOpCode.DIVL,  Arguments.None | Arguments.Extended,     4, 'D','I','V','L',
        ExtOpCode.MODL,  Arguments.None | Arguments.Extended,     4, 'M','O','D','L',
        ExtOpCode.NEGL,  Arguments.None | Arguments.Extended,     4, 'N','E','G','L',
        ExtOpCode.EQL,   Arguments.None | Arguments.Extended,     3, 'E','Q','L',
        ExtOpCode.NEL,   Arguments.None | Arguments.Extended,     3, 'N','E','L',
        ExtOpCode.LTL,   Arguments.None | Arguments.Extended,     3, 'L','T','L',
        ExtOpCode.LEL,   Arguments.None | Arguments.Extended,     3, 'L','E','L',
        ExtOpCode.GTL,   Arguments.None | Arguments.Extended,     3, 'G','T','L',
        ExtOpCode.GEL,   Arguments.None | Arguments.Extended,     3, 'G','E','L',
        ExtOpCode.WIDEN, Arguments.None | Arguments.Extended,     5, 'W','I','D','E','N',
        ExtOpCode.WIDENU, Arguments.None | Arguments.Extended,     6, 'W','I','D','E','N','U',
        ExtOpCode.NARROWI, Arguments.None | Arguments.Extended,     7, 'N','A','R','R','O','W','I',
        ExtOpCode.NARROWU, Arguments.None | Arguments.Extended,     7, 'N','A','R','R','O','W','U',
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
        ExtOpCode.BIOS,  Arguments.Byte | Arguments.Extended,     4, 'B','I','O','S',
        ExtOpCode.PUSHZP, Arguments.Byte | Arguments.Extended,     6, 'P','U','S','H','Z','P',
        ExtOpCode.STZP,  Arguments.Byte | Arguments.Extended,     4, 'S','T','Z','P',
        ExtOpCode.READB, Arguments.None | Arguments.Extended,     5, 'R','E','A','D','B',
        ExtOpCode.WRITEB, Arguments.None | Arguments.Extended,     6, 'W','R','I','T','E','B',
        ExtOpCode.READW, Arguments.None | Arguments.Extended,     5, 'R','E','A','D','W',
        ExtOpCode.WRITEW, Arguments.None | Arguments.Extended,     6, 'W','R','I','T','E','W',
        ExtOpCode.RNEW,  Arguments.Address | Arguments.Extended,  4, 'R','N','E','W',
        ExtOpCode.RGET,  Arguments.Byte | Arguments.Extended,     4, 'R','G','E','T',
        ExtOpCode.RSETL, Arguments.ByteByte | Arguments.Extended, 5, 'R','S','E','T','L',
        ExtOpCode.RSETG, Arguments.AddressByte | Arguments.Extended, 5, 'R','S','E','T','G',
        ExtOpCode.LNEW,  Arguments.Byte | Arguments.Extended,     4, 'L','N','E','W',
        ExtOpCode.LGET,  Arguments.Byte | Arguments.Extended,     4, 'L','G','E','T',
        ExtOpCode.LSET,  Arguments.Byte | Arguments.Extended,     4, 'L','S','E','T',
        ExtOpCode.LAPP,  Arguments.Byte | Arguments.Extended,     4, 'L','A','P','P',
        ExtOpCode.LINS,  Arguments.Byte | Arguments.Extended,     4, 'L','I','N','S',
        ExtOpCode.LREM,  Arguments.Byte | Arguments.Extended,     4, 'L','R','E','M',
        ExtOpCode.LCLR,  Arguments.Byte | Arguments.Extended,     4, 'L','C','L','R',
        ExtOpCode.CALLI, Arguments.None | Arguments.Extended,     5, 'C','A','L','L','I',
        ExtOpCode.FADD,  Arguments.None | Arguments.Extended,     4, 'F','A','D','D',
        ExtOpCode.FSUB,  Arguments.None | Arguments.Extended,     4, 'F','S','U','B',
        ExtOpCode.FMUL,  Arguments.None | Arguments.Extended,     4, 'F','M','U','L',
        ExtOpCode.FDIV,  Arguments.None | Arguments.Extended,     4, 'F','D','I','V',
        ExtOpCode.FNEG,  Arguments.None | Arguments.Extended,     4, 'F','N','E','G',
        ExtOpCode.FEQ,   Arguments.None | Arguments.Extended,     3, 'F','E','Q',
        ExtOpCode.FNE,   Arguments.None | Arguments.Extended,     3, 'F','N','E',
        ExtOpCode.FLT,   Arguments.None | Arguments.Extended,     3, 'F','L','T',
        ExtOpCode.FLE,   Arguments.None | Arguments.Extended,     3, 'F','L','E',
        ExtOpCode.FGT,   Arguments.None | Arguments.Extended,     3, 'F','G','T',
        ExtOpCode.FGE,   Arguments.None | Arguments.Extended,     3, 'F','G','E',
        ExtOpCode.FFROML, Arguments.None | Arguments.Extended,    6, 'F','F','R','O','M','L',
        ExtOpCode.FTOL,  Arguments.None | Arguments.Extended,     4, 'F','T','O','L',
        ExtOpCode.FADDL, Arguments.Byte | Arguments.Extended,     5, 'F','A','D','D','L',
        ExtOpCode.FSUBL, Arguments.Byte | Arguments.Extended,     5, 'F','S','U','B','L',
        ExtOpCode.FMULL, Arguments.Byte | Arguments.Extended,     5, 'F','M','U','L','L',
        ExtOpCode.ANDL,  Arguments.None | Arguments.Extended,     4, 'A','N','D','L',
        ExtOpCode.ORL,   Arguments.None | Arguments.Extended,     3, 'O','R','L',
        ExtOpCode.XORL,  Arguments.None | Arguments.Extended,     4, 'X','O','R','L',
        ExtOpCode.COML,  Arguments.None | Arguments.Extended,     4, 'C','O','M','L',
        ExtOpCode.SHLL,  Arguments.None | Arguments.Extended,     4, 'S','H','L','L',
        ExtOpCode.SHRL,  Arguments.None | Arguments.Extended,     4, 'S','H','R','L',
        ExtOpCode.SCMP,  Arguments.None | Arguments.Extended,     4, 'S','C','M','P',
        ExtOpCode.PUSHRLL, Arguments.Byte | Arguments.Extended,   7, 'P','U','S','H','R','L','L',
        ExtOpCode.STRLL, Arguments.Byte | Arguments.Extended,     5, 'S','T','R','L','L',
#ifdef DEBUGGER
        ExtOpCode.LINE,  Arguments.Word | Arguments.Extended,     4, 'L','I','N','E',
#endif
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
        OpCode.JEQLI,   Arguments.ByteWordRelative, 5, 'J','E','Q','L','I',
        OpCode.JNELI,   Arguments.ByteWordRelative, 5, 'J','N','E','L','I',
        OpCode.JLTLI,   Arguments.ByteWordRelative, 5, 'J','L','T','L','I',
        OpCode.JLELI,   Arguments.ByteWordRelative, 5, 'J','L','E','L','I',
        OpCode.JGTLI,   Arguments.ByteWordRelative, 5, 'J','G','T','L','I',
        OpCode.JGELI,   Arguments.ByteWordRelative, 5, 'J','G','E','L','I',
        OpCode.JLTULI,  Arguments.ByteWordRelative, 6, 'J','L','T','U','L','I',
        OpCode.JLEULI,  Arguments.ByteWordRelative, 6, 'J','L','E','U','L','I',
        OpCode.JGTULI,  Arguments.ByteWordRelative, 6, 'J','G','T','U','L','I',
        OpCode.JGEULI,  Arguments.ByteWordRelative, 6, 'J','G','E','U','L','I',
        OpCode.ADDLL,   Arguments.ByteByte, 5, 'A','D','D','L','L',
        OpCode.ADDULL,  Arguments.ByteByte, 6, 'A','D','D','U','L','L',
        OpCode.AGETGL,  Arguments.AddressByte, 6, 'A','G','E','T','G','L',
        OpCode.ASETGL,  Arguments.AddressByte, 6, 'A','S','E','T','G','L',
        OpCode.AGETLL,  Arguments.ByteByte, 6, 'A','G','E','T','L','L',
        OpCode.ASETLL,  Arguments.ByteByte, 6, 'A','S','E','T','L','L',
        OpCode.PUSHL2,  Arguments.ByteByte, 6, 'P','U','S','H','L','2',
        OpCode.SUBI,    Arguments.Byte, 4, 'S','U','B','I',
        OpCode.SUBUI,   Arguments.Byte, 5, 'S','U','B','U','I',
        OpCode.PADDI,   Arguments.ByteByte, 5, 'P','A','D','D','I',
        OpCode.PADDUI,  Arguments.ByteByte, 6, 'P','A','D','D','U','I',
        OpCode.PSUBI,   Arguments.ByteByte, 5, 'P','S','U','B','I',
        OpCode.PSUBUI,  Arguments.ByteByte, 6, 'P','S','U','B','U','I',
        OpCode.MULLL,   Arguments.ByteByte, 5, 'M','U','L','L','L',
        OpCode.DIVLL,   Arguments.ByteByte, 5, 'D','I','V','L','L',
        OpCode.DIVIB,   Arguments.Byte, 5, 'D','I','V','I','B',
        OpCode.INCJLELI, Arguments.ByteWordRelative, 8, 'I','N','C','J','L','E','L','I',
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

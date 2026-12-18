namespace Hopper6502.Hopper;

/// <summary>What follows an opcode in the bytecode.</summary>
public enum Operand
{
    /// <summary>Nothing.</summary>
    None,
    /// <summary>One byte: a value 0-255, a frame offset, an element type, a service or BIOS call number.</summary>
    Byte,
    /// <summary>One signed byte: a jump from the byte after it.</summary>
    Relative,
    /// <summary>Two bytes, low first: a value.</summary>
    Word,
    /// <summary>Two bytes, low first: an address in the program, which the VM relocates as it loads it.</summary>
    Address,
    /// <summary>Two bytes: two locals' slots.</summary>
    ByteByte,
    /// <summary>An address (a global), then a byte (a local's slot).</summary>
    AddressByte,
    /// <summary>A byte (a local's slot), a word (a constant), a signed byte (a jump).</summary>
    ByteWordRelative,
    /// <summary>A byte (a value), an address (a global), a byte (a local's slot).</summary>
    ByteAddressByte,
    /// <summary>Two bytes (two locals' slots), a word (a constant), a signed byte (a jump).</summary>
    ByteByteWordRelative,
    /// <summary>A byte, then a word: BOX's type number and its exact type's id; PANDI's local and constant.</summary>
    ByteWord,
    /// <summary>An address (a global), a byte (a local's slot), a signed byte (a jump).</summary>
    AddressByteRelative,
    /// <summary>Three bytes (locals' slots), a word (a constant), a signed byte (a jump).</summary>
    ByteByteByteWordRelative,
    /// <summary>A byte (a local's slot), then a signed byte (a jump).</summary>
    ByteRelative,
    /// <summary>A byte (a local's slot), then an address (a method).</summary>
    ByteAddress,
    /// <summary>Three bytes: three locals' slots.</summary>
    ByteByteByte,
    /// <summary>Two addresses (globals).</summary>
    AddressAddress,
}

/// <summary>
/// The Hopper VM's instructions: one even byte each (the VM dispatches through a page of
/// addresses), then the operand. <c>Applets/Hopper/VM/OpCodes.asm</c> holds the same numbers for the VM
/// and the board's vasm; <c>OpCodeTests</c> holds the two to each other.
/// </summary>
public enum OpCode : ushort
{
    HALT = 0x00,
    PUSHI = 0x02, PUSHIB = 0x04, PUSHI0 = 0x06, PUSHI1 = 0x08, ADDLLJLELI = 0x0A, PUSHA = 0x0C,
    PUSHL = 0x0E, STL = 0x10, PUSHLL = 0x12, STLL = 0x14,
    INCL = 0x16, INCLU = 0x18, DECL = 0x1A, DECLU = 0x1C,
    PUSHG = 0x1E, STG = 0x20, PUSHGL = 0x22, STGL = 0x24,
    PUSHLR = 0x26, STLR = 0x28, PUSHGR = 0x2A, STGR = 0x2C, DROPR = 0x2E, RELL = 0x30,
    PUSHLA = 0x32, PUSHRL = 0x34, STRL = 0x36,
    STLJMPB = 0x38, ADDLW = 0x3A, FMULL = 0x3C, FADDL = 0x3E,
    ADD = 0x40, SUB = 0x42, MUL = 0x44, PUSHLCALL = 0x46, RET0 = 0x48, ADDSTL = 0x4A,
    ADDU = 0x4C, SUBU = 0x4E, MULU = 0x50, DIVU = 0x52, MODU = 0x54,
    AND = 0x56, OR = 0x58, STLPUSHL2 = 0x5A, RETL = 0x5C, NOT = 0x5E, SHL = 0x60, SHR = 0x62,
    ADDI = 0x64, ADDUI = 0x66, CHKB = 0x68, CHK15 = 0x6A,
    FSUBL = 0x6C, FGT = 0x6E,
    // typed: a byte array's (bool, byte, char) element by a local index, no test of the element's size
    AGETGLB = 0x70, ASETGLB = 0x72, ASETGLIB = 0x74,
    // a global int or uint ++ and -- (checked), its address the operand
    INCG = 0x76, INCGU = 0x78, DECG = 0x7C, DECGU = 0x84,
    // fused: a global array's element at a global index (PUSHG AGETG); a local and a constant (PUSHL PUSHI AND)
    AGETGG = 0xAC, PANDI = 0xB2,
    // fused: a quotient stored into a local (DIVLL STL, DIVIB STL)
    DIVLLSTL = 0xD8, DIVIBSTL = 0xEE,
    // fused: a local copied into a local (PUSHL STL); ADDLW and INCJLELI
    MOVL = 0x7A, ADDLWINCJLELI = 0x7E,
    // ASETGLIB and AGETGLBJZB without the bounds test: a for loop's index the compiler proved in range
    AGETGLBJZBU = 0xC0,
    JMP = 0x80, JZ = 0x82, JMPB = 0x86, JZB = 0x88, JNZB = 0x8A,
    CALL = 0x8C, ENTER = 0x8E, RET = 0x90, RET1 = 0x92, ASETGLIBU = 0x94,
    JEQLI = 0x96, JNELI = 0x98, JLTLI = 0x9A, JLELI = 0x9C, JGTLI = 0x9E, JGELI = 0xA0,
    JLTULI = 0xA2, JLEULI = 0xA4, JGTULI = 0xA6, JGEULI = 0xA8,
    ADDLL = 0xAA, AGETGL = 0xAE, ASETGL = 0xB0, ASETLL = 0xB4,
    SLEN = 0xB6, SGET = 0xB8, SCAT = 0xBA, SCATC = 0xBC, SEQ = 0xBE,
    AGETL = 0xC2, ASETL = 0xC4, AGETG = 0xC6, ASETG = 0xC8, ACNT = 0xCA,
    SYS = 0xCC, PUSHL2 = 0xCE, SUBI = 0xD0, SUBUI = 0xD2,
    PADDI = 0xD4, PADDUI = 0xD6, PSUBUI = 0xDA, PUSHC = 0xDC,
    JEQ = 0xDE, JNE = 0xE0, JLT = 0xE2, JLE = 0xE4, JGT = 0xE6, JGE = 0xE8,
    JLTU = 0xEA, JLEU = 0xEC, JGEU = 0xF0, CNVB = 0xF2,
    MULLL = 0xF4, DIVLL = 0xF6, DIVIB = 0xF8, INCJLELI = 0xFA, ASETGLI = 0xFC,
    EXT = 0xFE,

    // behind EXT: the opcode EXT, then the low byte of these, then the operand
    ADDL = 0x102, SUBL = 0x104, MULL = 0x106, DIVL = 0x108, MODL = 0x10A, NEGL = 0x10C,
    EQL = 0x10E, NEL = 0x110, LTL = 0x112, LEL = 0x114, GTL = 0x116, GEL = 0x118,
    WIDEN = 0x11A, WIDENU = 0x11C, NARROWI = 0x11E, NARROWU = 0x120,
    BIOS = 0x122, PUSHZP = 0x124, STZP = 0x126, READB = 0x128, WRITEB = 0x12A, READW = 0x12C, WRITEW = 0x12E,
    RNEW = 0x130, RGET = 0x132, RSETL = 0x134, RSETG = 0x136,
    LNEW = 0x138, LGET = 0x13A, LSET = 0x13C, LAPP = 0x13E, LINS = 0x140, LREM = 0x142, LCLR = 0x144, CALLI = 0x146,

    // the float part's (hvmf only): a float is two values like a long
    FADD = 0x148, FSUB = 0x14A, FMUL = 0x14C, FDIV = 0x14E, FNEG = 0x150,
    FEQ = 0x152, FNE = 0x154, FLT = 0x156, FLE = 0x158, FGE = 0x15C, FFROML = 0x15E, FTOL = 0x160,

    // long's & | ^ ~ << >>, and strings' ordering (-1, 0 or 1)
    ANDL = 0x168, ORL = 0x16A, XORL = 0x16C, COML = 0x16E, SHLL = 0x170, SHRL = 0x172, SCMP = 0x174,

    // a ref to a long or float (two slots): its value pushed, the top stored through it
    PUSHRLL = 0x176, STRLL = 0x178,

    // a debug build's (hvmd only): a statement starts, its operand the file's number times 2048 plus its line
    LINE = 0x17A,


    // UNCHECKED (#define UNCHECKED: the program's own units, not the library's): + - * and unary minus that wrap
    ADDW = 0x180, SUBW = 0x182, MULW = 0x184, NEGW = 0x186, WADDL = 0x188, WSUBL = 0x18A, WNEGL = 0x18C,

    // dictionaries: the operand is the values' kind (1 a word, 2 a long, 3 an object) | the keys' kind (1 a word, 3 a string) << 4
    DNEW = 0x18E, DGET = 0x190, DSET = 0x192, DHAS = 0x194, DREM = 0x196,

    // variants: a value boxed (its type number, Hopper_Language.md §3.9, and its exact type's id), unboxed (the id checked), its type number
    BOX = 0x198, UNBOX = 0x19A, TYPEV = 0x19C,

    // cold (the trace audit: none ran on the benchmarks or the samples), behind EXT so hot forms have primary slots:
    // the compares that give a bool, the stack's shuffles, -1, a new array
    EQ = 0x19E, NE = 0x1A0, LT = 0x1A2, LE = 0x1A4, GT = 0x1A6, GE = 0x1A8, LTU = 0x1AA, LEU = 0x1AC, GTU = 0x1AE, GEU = 0x1B0,
    SWAP = 0x1B2, DUP = 0x1B4, DROP2 = 0x1B6, PUSHIM1 = 0x1B8, ANEW = 0x1BA, RET2 = 0x1BC, COM = 0x1BE,
    // cold in the opcode audit over the benchmarks and the ordinary programs: fused and typed forms no
    // program ran, then the rarely run
    AGETGLBJZB = 0x1C0, AGETLL = 0x1C2, AGETLLB = 0x1C4, ASETLLB = 0x1C6, XOR = 0x1C8, NEG = 0x1CA, DIV = 0x1CC,
    ADDULL = 0x1CE, MOD = 0x1D0, JGTU = 0x1D2, JNZ = 0x1D4, DROP = 0x1D6, PSUBI = 0x1D8,
}

/// <summary>The services <c>SYS</c> calls, by number.</summary>
public enum Service : byte
{
    WriteChar = 0, WriteString = 1, WriteLn = 2, WriteInt = 3, WriteUInt = 4, WriteLong = 5,
    IntToString = 6, UIntToString = 7, LongToString = 8,
    ReadChar = 9, IsAvailable = 10, IsBreak = 11,
    Millis = 12, Seconds = 13, Delay = 14,
    PinMode = 15, PinRead = 16, PinWrite = 17,
    ArgCount = 18, ArgGet = 19, Die = 20, Chain = 21, MemAvailable = 22,
    FileExists = 23, FileDelete = 24, FileSize = 25, FileRename = 26, FileOpen = 27, FileCreate = 28,
    FileRead = 29, FileReadLine = 30, FileAppendByte = 31, FileAppendString = 32, FileFlush = 33, FileIsValid = 34,
    DirExists = 35, DirCreate = 36, DirCount = 37, DirName = 38, CurrentDirectory = 39,
    /// <summary>The float part's (hvmf only): a float and the digits after the point, its text.</summary>
    FloatToString = 40,
}

/// <summary>Element types of <c>ANEW</c>.</summary>
public enum ElementType : byte
{
    /// <summary>One byte an element: bool, byte, char.</summary>
    Byte = 1,
    /// <summary>Two bytes an element: int, uint, enums.</summary>
    Word = 2,
}

/// <summary>The faults the VM stops a program with (Reggie-16 Hopper's codes).</summary>
public enum Fault : byte
{
    ListIndex = 0x01, KeyNotFound = 0x03, ArrayIndex = 0x02, DivisionByZero = 0x04, StringIndex = 0x05,
    CallStackOverflow = 0x06, ValueStackOverflow = 0x07, Conversion = 0x08, VariantType = 0x09,
    NoService = 0x0A, Internal = 0x0B, OutOfMemory = 0x0C, Overflow = 0x0D, User = 0x0E, NoDelegate = 0x0F, Refused = 0x11,
}

/// <summary>Each opcode's operand.</summary>
public static class OpCodes
{
    public static Operand OperandOf(OpCode op) => op switch
    {
        OpCode.PUSHI or OpCode.LINE or OpCode.UNBOX => Operand.Word,
        OpCode.BOX or OpCode.PANDI => Operand.ByteWord,
        OpCode.AGETGG => Operand.AddressAddress,
        OpCode.PUSHA or OpCode.PUSHC or OpCode.PUSHG or OpCode.STG or OpCode.PUSHGL or OpCode.STGL or OpCode.PUSHGR
            or OpCode.STGR or OpCode.INCG or OpCode.INCGU or OpCode.DECG or OpCode.DECGU or OpCode.JMP or OpCode.JZ or OpCode.JNZ or OpCode.CALL or OpCode.AGETG
            or OpCode.ASETG or OpCode.RNEW => Operand.Address,
        OpCode.JMPB or OpCode.JZB or OpCode.JNZB or OpCode.JEQ or OpCode.JNE or OpCode.JLT or OpCode.JLE
            or OpCode.JGT or OpCode.JGE or OpCode.JLTU or OpCode.JLEU or OpCode.JGTU or OpCode.JGEU => Operand.Relative,
        OpCode.JEQLI or OpCode.JNELI or OpCode.JLTLI or OpCode.JLELI or OpCode.JGTLI or OpCode.JGELI
            or OpCode.JLTULI or OpCode.JLEULI or OpCode.JGTULI or OpCode.JGEULI or OpCode.INCJLELI => Operand.ByteWordRelative,
        OpCode.ADDLL or OpCode.ADDULL or OpCode.AGETLL or OpCode.ASETLL or OpCode.AGETLLB or OpCode.ASETLLB or OpCode.MOVL or OpCode.PUSHL2 or OpCode.RSETL or OpCode.RETL
            or OpCode.PADDI or OpCode.PADDUI or OpCode.PSUBI or OpCode.PSUBUI or OpCode.MULLL or OpCode.DIVLL or OpCode.ADDLW => Operand.ByteByte,
        OpCode.AGETGL or OpCode.ASETGL or OpCode.AGETGLB or OpCode.ASETGLB or OpCode.RSETG => Operand.AddressByte,
        OpCode.ASETGLI or OpCode.ASETGLIB or OpCode.ASETGLIBU => Operand.ByteAddressByte,
        OpCode.AGETGLBJZB or OpCode.AGETGLBJZBU => Operand.AddressByteRelative,
        OpCode.ADDLWINCJLELI => Operand.ByteByteByteWordRelative,
        OpCode.STLJMPB => Operand.ByteRelative,
        OpCode.PUSHLCALL => Operand.ByteAddress,
        OpCode.STLPUSHL2 or OpCode.DIVLLSTL => Operand.ByteByteByte,
        OpCode.DIVIBSTL => Operand.ByteByte,
        OpCode.ADDLLJLELI => Operand.ByteByteWordRelative,
        OpCode.PUSHIB or OpCode.DIVIB or OpCode.SUBI or OpCode.SUBUI or OpCode.PUSHL or OpCode.STL or OpCode.PUSHLL or OpCode.STLL or OpCode.INCL
            or OpCode.INCLU or OpCode.DECL or OpCode.DECLU or OpCode.PUSHLR or OpCode.STLR or OpCode.RELL
            or OpCode.PUSHLA or OpCode.PUSHRL or OpCode.STRL or OpCode.ADDI or OpCode.ADDUI or OpCode.ENTER
            or OpCode.RET or OpCode.RET1 or OpCode.RET2 or OpCode.RET0 or OpCode.ADDSTL or OpCode.ANEW or OpCode.AGETL or OpCode.ASETL
            or OpCode.SYS or OpCode.BIOS or OpCode.PUSHZP or OpCode.STZP or OpCode.RGET
            or OpCode.FADDL or OpCode.FSUBL or OpCode.FMULL or OpCode.PUSHRLL or OpCode.STRLL
            or OpCode.LNEW or OpCode.LGET or OpCode.LSET or OpCode.LAPP or OpCode.LINS or OpCode.LREM or OpCode.LCLR
            or OpCode.DNEW or OpCode.DGET or OpCode.DSET or OpCode.DHAS or OpCode.DREM => Operand.Byte,
        _ => Operand.None,
    };

    /// <summary>Whether the instruction is EXT and a second byte.</summary>
    public static bool IsExtended(OpCode op) => (ushort)op > 0xFF;

    /// <summary>The parts of an operand, in order.</summary>
    public static Operand[] PartsOf(Operand operand) => operand switch
    {
        Operand.None => Array.Empty<Operand>(),
        Operand.ByteByte => new[] { Operand.Byte, Operand.Byte },
        Operand.AddressByte => new[] { Operand.Address, Operand.Byte },
        Operand.ByteWordRelative => new[] { Operand.Byte, Operand.Word, Operand.Relative },
        Operand.ByteAddressByte => new[] { Operand.Byte, Operand.Address, Operand.Byte },
        Operand.ByteByteWordRelative => new[] { Operand.Byte, Operand.Byte, Operand.Word, Operand.Relative },
        Operand.ByteWord => new[] { Operand.Byte, Operand.Word },
        Operand.AddressByteRelative => new[] { Operand.Address, Operand.Byte, Operand.Relative },
        Operand.ByteByteByteWordRelative => new[] { Operand.Byte, Operand.Byte, Operand.Byte, Operand.Word, Operand.Relative },
        Operand.ByteRelative => new[] { Operand.Byte, Operand.Relative },
        Operand.ByteAddress => new[] { Operand.Byte, Operand.Address },
        Operand.ByteByteByte => new[] { Operand.Byte, Operand.Byte, Operand.Byte },
        Operand.AddressAddress => new[] { Operand.Address, Operand.Address },
        _ => new[] { operand },
    };

    /// <summary>The bytes an instruction takes, opcode (and EXT) included.</summary>
    public static int SizeOf(OpCode op) => (IsExtended(op) ? 2 : 1)
        + PartsOf(OperandOf(op)).Sum(p => p is Operand.Byte or Operand.Relative ? 1 : 2);

    public static bool TryParse(string name, out OpCode op) =>
        Enum.TryParse(name, ignoreCase: false, out op) && Enum.IsDefined(op) && name == op.ToString();
}

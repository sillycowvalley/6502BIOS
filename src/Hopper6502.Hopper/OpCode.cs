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
}

/// <summary>
/// The Hopper VM's instructions: one even byte each (the VM dispatches through a page of
/// addresses), then the operand. <c>Applets/VM/OpCodes.asm</c> holds the same numbers for the VM
/// and the board's vasm; <c>OpCodeTests</c> holds the two to each other.
/// </summary>
public enum OpCode : byte
{
    HALT = 0x00,
    PUSHI = 0x02, PUSHIB = 0x04, PUSHI0 = 0x06, PUSHI1 = 0x08, PUSHIM1 = 0x0A, PUSHA = 0x0C,
    PUSHL = 0x0E, STL = 0x10, PUSHLL = 0x12, STLL = 0x14,
    INCL = 0x16, INCLU = 0x18, DECL = 0x1A, DECLU = 0x1C,
    PUSHG = 0x1E, STG = 0x20, PUSHGL = 0x22, STGL = 0x24,
    PUSHLR = 0x26, STLR = 0x28, PUSHGR = 0x2A, STGR = 0x2C, DROPR = 0x2E, RELL = 0x30,
    PUSHLA = 0x32, PUSHRL = 0x34, STRL = 0x36,
    DROP = 0x38, DROP2 = 0x3A, DUP = 0x3C, SWAP = 0x3E,
    ADD = 0x40, SUB = 0x42, MUL = 0x44, DIV = 0x46, MOD = 0x48, NEG = 0x4A,
    ADDU = 0x4C, SUBU = 0x4E, MULU = 0x50, DIVU = 0x52, MODU = 0x54,
    AND = 0x56, OR = 0x58, XOR = 0x5A, COM = 0x5C, NOT = 0x5E, SHL = 0x60, SHR = 0x62,
    ADDI = 0x64, ADDUI = 0x66, CHKB = 0x68, CHK15 = 0x6A,
    EQ = 0x6C, NE = 0x6E, LT = 0x70, LE = 0x72, GT = 0x74, GE = 0x76,
    LTU = 0x78, LEU = 0x7A, GTU = 0x7C, GEU = 0x7E,
    JMP = 0x80, JZ = 0x82, JNZ = 0x84, JMPB = 0x86, JZB = 0x88, JNZB = 0x8A,
    CALL = 0x8C, ENTER = 0x8E, RET = 0x90, RET1 = 0x92, RET2 = 0x94,
    ADDL = 0x96, SUBL = 0x98, MULL = 0x9A, DIVL = 0x9C, MODL = 0x9E, NEGL = 0xA0,
    EQL = 0xA2, NEL = 0xA4, LTL = 0xA6, LEL = 0xA8, GTL = 0xAA, GEL = 0xAC,
    WIDEN = 0xAE, WIDENU = 0xB0, NARROWI = 0xB2, NARROWU = 0xB4,
    SLEN = 0xB6, SGET = 0xB8, SCAT = 0xBA, SCATC = 0xBC, SEQ = 0xBE,
    ANEW = 0xC0, AGETL = 0xC2, ASETL = 0xC4, AGETG = 0xC6, ASETG = 0xC8, ACNT = 0xCA,
    SYS = 0xCC, BIOS = 0xCE, PUSHZP = 0xD0, STZP = 0xD2,
    READB = 0xD4, WRITEB = 0xD6, READW = 0xD8, WRITEW = 0xDA, PUSHC = 0xDC,
    JEQ = 0xDE, JNE = 0xE0, JLT = 0xE2, JLE = 0xE4, JGT = 0xE6, JGE = 0xE8,
    JLTU = 0xEA, JLEU = 0xEC, JGTU = 0xEE, JGEU = 0xF0, CNVB = 0xF2,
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
    ListIndex = 0x01, ArrayIndex = 0x02, DivisionByZero = 0x04, StringIndex = 0x05,
    CallStackOverflow = 0x06, ValueStackOverflow = 0x07, Conversion = 0x08,
    NoService = 0x0A, Internal = 0x0B, OutOfMemory = 0x0C, Overflow = 0x0D, User = 0x0E,
}

/// <summary>Each opcode's operand.</summary>
public static class OpCodes
{
    public static Operand OperandOf(OpCode op) => op switch
    {
        OpCode.PUSHI => Operand.Word,
        OpCode.PUSHA or OpCode.PUSHC or OpCode.PUSHG or OpCode.STG or OpCode.PUSHGL or OpCode.STGL or OpCode.PUSHGR
            or OpCode.STGR or OpCode.JMP or OpCode.JZ or OpCode.JNZ or OpCode.CALL or OpCode.AGETG
            or OpCode.ASETG => Operand.Address,
        OpCode.JMPB or OpCode.JZB or OpCode.JNZB or OpCode.JEQ or OpCode.JNE or OpCode.JLT or OpCode.JLE
            or OpCode.JGT or OpCode.JGE or OpCode.JLTU or OpCode.JLEU or OpCode.JGTU or OpCode.JGEU => Operand.Relative,
        OpCode.PUSHIB or OpCode.PUSHL or OpCode.STL or OpCode.PUSHLL or OpCode.STLL or OpCode.INCL
            or OpCode.INCLU or OpCode.DECL or OpCode.DECLU or OpCode.PUSHLR or OpCode.STLR or OpCode.RELL
            or OpCode.PUSHLA or OpCode.PUSHRL or OpCode.STRL or OpCode.ADDI or OpCode.ADDUI or OpCode.ENTER
            or OpCode.RET or OpCode.RET1 or OpCode.RET2 or OpCode.ANEW or OpCode.AGETL or OpCode.ASETL
            or OpCode.SYS or OpCode.BIOS or OpCode.PUSHZP or OpCode.STZP => Operand.Byte,
        _ => Operand.None,
    };

    /// <summary>The bytes an instruction takes, opcode included.</summary>
    public static int SizeOf(OpCode op) => OperandOf(op) switch
    {
        Operand.None => 1,
        Operand.Byte or Operand.Relative => 2,
        _ => 3,
    };

    public static bool TryParse(string name, out OpCode op) =>
        Enum.TryParse(name, ignoreCase: false, out op) && Enum.IsDefined(op) && name == op.ToString();
}

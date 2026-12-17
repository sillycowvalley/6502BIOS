namespace Hopper6502.Asm;

/// <summary>6502 addressing modes.</summary>
public enum Mode
{
    /// <summary>No operand (<c>INX</c>).</summary>
    Implied,
    /// <summary>The accumulator (<c>ASL A</c>).</summary>
    Accumulator,
    /// <summary><c>#nn</c></summary>
    Immediate,
    /// <summary><c>zp</c></summary>
    ZeroPage,
    /// <summary><c>zp,X</c></summary>
    ZeroPageX,
    /// <summary><c>zp,Y</c></summary>
    ZeroPageY,
    /// <summary><c>abs</c></summary>
    Absolute,
    /// <summary><c>abs,X</c></summary>
    AbsoluteX,
    /// <summary><c>abs,Y</c></summary>
    AbsoluteY,
    /// <summary><c>JMP [abs]</c></summary>
    Indirect,
    /// <summary><c>JMP [abs,X]</c> (65C02)</summary>
    IndirectX,
    /// <summary><c>[zp,X]</c></summary>
    ZeroPageIndirectX,
    /// <summary><c>[zp],Y</c></summary>
    ZeroPageIndirectY,
    /// <summary><c>[zp]</c> (65C02)</summary>
    ZeroPageIndirect,
    /// <summary>Branch offset.</summary>
    Relative,
    /// <summary><c>BBRn zp, offset</c> (65C02S)</summary>
    ZeroPageRelative,
}

/// <summary>Which instruction set the program targets.</summary>
public enum CpuKind
{
    /// <summary>The original NMOS 6502.</summary>
    Nmos6502,
    /// <summary>A 65C02 without the Rockwell bit instructions.</summary>
    Cmos65C02,
    /// <summary>The WDC 65C02S (with RMB/SMB/BBR/BBS).</summary>
    Wdc65C02S,
}

/// <summary>The opcode table.</summary>
public static class Opcodes
{
    private static readonly Dictionary<(string, Mode), (byte opcode, CpuKind minimum)> table = new();
    private static readonly HashSet<string> mnemonics = new(StringComparer.Ordinal);

    static Opcodes()
    {
        // NMOS 6502
        Add("ADC", 0x69, 0x65, 0x75, -1, 0x6D, 0x7D, 0x79, 0x61, 0x71);
        Add("AND", 0x29, 0x25, 0x35, -1, 0x2D, 0x3D, 0x39, 0x21, 0x31);
        Add("CMP", 0xC9, 0xC5, 0xD5, -1, 0xCD, 0xDD, 0xD9, 0xC1, 0xD1);
        Add("EOR", 0x49, 0x45, 0x55, -1, 0x4D, 0x5D, 0x59, 0x41, 0x51);
        Add("LDA", 0xA9, 0xA5, 0xB5, -1, 0xAD, 0xBD, 0xB9, 0xA1, 0xB1);
        Add("ORA", 0x09, 0x05, 0x15, -1, 0x0D, 0x1D, 0x19, 0x01, 0x11);
        Add("SBC", 0xE9, 0xE5, 0xF5, -1, 0xED, 0xFD, 0xF9, 0xE1, 0xF1);
        Add("STA", -1, 0x85, 0x95, -1, 0x8D, 0x9D, 0x99, 0x81, 0x91);
        Add("LDX", 0xA2, 0xA6, -1, 0xB6, 0xAE, -1, 0xBE, -1, -1);
        Add("LDY", 0xA0, 0xA4, 0xB4, -1, 0xAC, 0xBC, -1, -1, -1);
        Add("STX", -1, 0x86, -1, 0x96, 0x8E, -1, -1, -1, -1);
        Add("STY", -1, 0x84, 0x94, -1, 0x8C, -1, -1, -1, -1);
        Add("CPX", 0xE0, 0xE4, -1, -1, 0xEC, -1, -1, -1, -1);
        Add("CPY", 0xC0, 0xC4, -1, -1, 0xCC, -1, -1, -1, -1);
        Add("BIT", -1, 0x24, -1, -1, 0x2C, -1, -1, -1, -1);
        Shift("ASL", 0x0A, 0x06, 0x16, 0x0E, 0x1E);
        Shift("LSR", 0x4A, 0x46, 0x56, 0x4E, 0x5E);
        Shift("ROL", 0x2A, 0x26, 0x36, 0x2E, 0x3E);
        Shift("ROR", 0x6A, 0x66, 0x76, 0x6E, 0x7E);
        Put("INC", Mode.ZeroPage, 0xE6); Put("INC", Mode.ZeroPageX, 0xF6); Put("INC", Mode.Absolute, 0xEE); Put("INC", Mode.AbsoluteX, 0xFE);
        Put("DEC", Mode.ZeroPage, 0xC6); Put("DEC", Mode.ZeroPageX, 0xD6); Put("DEC", Mode.Absolute, 0xCE); Put("DEC", Mode.AbsoluteX, 0xDE);
        Put("JMP", Mode.Absolute, 0x4C); Put("JMP", Mode.Indirect, 0x6C);
        Put("JSR", Mode.Absolute, 0x20);
        foreach (var (name, op) in new[] { ("BPL", 0x10), ("BMI", 0x30), ("BVC", 0x50), ("BVS", 0x70), ("BCC", 0x90), ("BCS", 0xB0), ("BNE", 0xD0), ("BEQ", 0xF0) })
            Put(name, Mode.Relative, (byte)op);
        foreach (var (name, op) in new[]
        {
            ("BRK", 0x00), ("CLC", 0x18), ("CLD", 0xD8), ("CLI", 0x58), ("CLV", 0xB8), ("DEX", 0xCA), ("DEY", 0x88),
            ("INX", 0xE8), ("INY", 0xC8), ("NOP", 0xEA), ("PHA", 0x48), ("PHP", 0x08), ("PLA", 0x68), ("PLP", 0x28),
            ("RTI", 0x40), ("RTS", 0x60), ("SEC", 0x38), ("SED", 0xF8), ("SEI", 0x78), ("TAX", 0xAA), ("TAY", 0xA8),
            ("TSX", 0xBA), ("TXA", 0x8A), ("TXS", 0x9A), ("TYA", 0x98),
        })
            Put(name, Mode.Implied, (byte)op);

        // 65C02 additions
        var c = CpuKind.Cmos65C02;
        foreach (var (name, op) in new[] { ("ADC", 0x72), ("AND", 0x32), ("CMP", 0xD2), ("EOR", 0x52), ("LDA", 0xB2), ("ORA", 0x12), ("SBC", 0xF2), ("STA", 0x92) })
            Put(name, Mode.ZeroPageIndirect, (byte)op, c);
        Put("BIT", Mode.Immediate, 0x89, c); Put("BIT", Mode.ZeroPageX, 0x34, c); Put("BIT", Mode.AbsoluteX, 0x3C, c);
        Put("INC", Mode.Accumulator, 0x1A, c); Put("DEC", Mode.Accumulator, 0x3A, c);
        Put("JMP", Mode.IndirectX, 0x7C, c);
        Put("BRA", Mode.Relative, 0x80, c);
        Put("STZ", Mode.ZeroPage, 0x64, c); Put("STZ", Mode.ZeroPageX, 0x74, c); Put("STZ", Mode.Absolute, 0x9C, c); Put("STZ", Mode.AbsoluteX, 0x9E, c);
        Put("TSB", Mode.ZeroPage, 0x04, c); Put("TSB", Mode.Absolute, 0x0C, c);
        Put("TRB", Mode.ZeroPage, 0x14, c); Put("TRB", Mode.Absolute, 0x1C, c);
        foreach (var (name, op) in new[] { ("PHX", 0xDA), ("PLX", 0xFA), ("PHY", 0x5A), ("PLY", 0x7A), ("WAI", 0xCB), ("STP", 0xDB) })
            Put(name, Mode.Implied, (byte)op, c);

        // WDC 65C02S / Rockwell bit instructions
        for (int bit = 0; bit < 8; bit++)
        {
            Put("RMB" + bit, Mode.ZeroPage, (byte)(0x07 + bit * 0x10), CpuKind.Wdc65C02S);
            Put("SMB" + bit, Mode.ZeroPage, (byte)(0x87 + bit * 0x10), CpuKind.Wdc65C02S);
            Put("BBR" + bit, Mode.ZeroPageRelative, (byte)(0x0F + bit * 0x10), CpuKind.Wdc65C02S);
            Put("BBS" + bit, Mode.ZeroPageRelative, (byte)(0x8F + bit * 0x10), CpuKind.Wdc65C02S);
        }
    }

    /// <summary>True if <paramref name="word"/> is an instruction on any CPU.</summary>
    public static bool IsMnemonic(string word) => mnemonics.Contains(word);

    /// <summary>True if <paramref name="mnemonic"/> exists on <paramref name="cpu"/>.</summary>
    public static bool IsMnemonic(string mnemonic, CpuKind cpu) =>
        table.Any(kv => kv.Key.Item1 == mnemonic && kv.Value.minimum <= cpu);

    /// <summary>Looks up an opcode.</summary>
    public static bool TryGet(string mnemonic, Mode mode, CpuKind cpu, out byte opcode)
    {
        if (table.TryGetValue((mnemonic, mode), out var entry) && entry.minimum <= cpu)
        {
            opcode = entry.opcode;
            return true;
        }
        opcode = 0;
        return false;
    }

    /// <summary>True if the instruction has the given mode on this CPU.</summary>
    public static bool Has(string mnemonic, Mode mode, CpuKind cpu) => TryGet(mnemonic, mode, cpu, out _);

    /// <summary>The length in bytes of an instruction in <paramref name="mode"/>.</summary>
    public static int Length(Mode mode) => mode switch
    {
        Mode.Implied or Mode.Accumulator => 1,
        Mode.Absolute or Mode.AbsoluteX or Mode.AbsoluteY or Mode.Indirect or Mode.IndirectX or Mode.ZeroPageRelative => 3,
        _ => 2,
    };

    /// <summary>The branch with the opposite condition (BEQ ↔ BNE, BBR3 ↔ BBS3 ...).</summary>
    public static string Invert(string branch) => branch switch
    {
        "BEQ" => "BNE", "BNE" => "BEQ",
        "BCC" => "BCS", "BCS" => "BCC",
        "BMI" => "BPL", "BPL" => "BMI",
        "BVC" => "BVS", "BVS" => "BVC",
        _ when branch.StartsWith("BBR") => "BBS" + branch[3],
        _ when branch.StartsWith("BBS") => "BBR" + branch[3],
        _ => throw new ArgumentException(branch),
    };

    /// <summary>The instruction an opcode is on <paramref name="cpu"/>, for the disassembler; false if none.</summary>
    public static bool TryDecode(byte opcode, CpuKind cpu, out string mnemonic, out Mode mode)
    {
        foreach (var ((name, m), entry) in table)
        {
            if (entry.opcode != opcode || entry.minimum > cpu) continue;
            mnemonic = name;
            mode = m;
            return true;
        }
        mnemonic = "";
        mode = Mode.Implied;
        return false;
    }

    /// <summary>All mnemonics, for syntax highlighting.</summary>
    public static IReadOnlyCollection<string> AllMnemonics => mnemonics;

    private static void Add(string name, int imm, int zp, int zpx, int zpy, int abs, int absx, int absy, int izx, int izy)
    {
        if (imm >= 0) Put(name, Mode.Immediate, (byte)imm);
        if (zp >= 0) Put(name, Mode.ZeroPage, (byte)zp);
        if (zpx >= 0) Put(name, Mode.ZeroPageX, (byte)zpx);
        if (zpy >= 0) Put(name, Mode.ZeroPageY, (byte)zpy);
        if (abs >= 0) Put(name, Mode.Absolute, (byte)abs);
        if (absx >= 0) Put(name, Mode.AbsoluteX, (byte)absx);
        if (absy >= 0) Put(name, Mode.AbsoluteY, (byte)absy);
        if (izx >= 0) Put(name, Mode.ZeroPageIndirectX, (byte)izx);
        if (izy >= 0) Put(name, Mode.ZeroPageIndirectY, (byte)izy);
    }

    private static void Shift(string name, byte acc, byte zp, byte zpx, byte abs, byte absx)
    {
        Put(name, Mode.Accumulator, acc);
        Put(name, Mode.ZeroPage, zp);
        Put(name, Mode.ZeroPageX, zpx);
        Put(name, Mode.Absolute, abs);
        Put(name, Mode.AbsoluteX, absx);
    }

    private static void Put(string name, Mode mode, byte opcode, CpuKind minimum = CpuKind.Nmos6502)
    {
        table[(name, mode)] = (opcode, minimum);
        mnemonics.Add(name);
    }
}

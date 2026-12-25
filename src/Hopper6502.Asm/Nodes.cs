namespace Hopper6502.Asm;

/// <summary>One level of copying: the method code was copied from, and the token of the call it replaced.</summary>
internal sealed record InlineStep(MethodInfo Method, Token Call);

/// <summary>One item of a method's code before layout.</summary>
internal abstract class Node
{
    /// <summary>The source token this code came from (for the line map).</summary>
    public required Token Source { get; init; }

    /// <summary>The unit whose names the node's expressions use.</summary>
    public required UnitInfo Unit { get; init; }

    /// <summary>Address once laid out.</summary>
    public int Address { get; set; }

    /// <summary>
    /// For code copied from other methods (inline methods, small methods, methods with one call):
    /// each method it was copied from and the call it replaced, outermost first. Null otherwise.
    /// </summary>
    public List<InlineStep>? Inlined { get; set; }

    /// <summary>The chain of a node copied from <paramref name="callee"/> in place of <paramref name="call"/>.</summary>
    public static List<InlineStep> Chain(Node call, MethodInfo callee, Node original)
    {
        var chain = new List<InlineStep>();
        if (call.Inlined != null) chain.AddRange(call.Inlined);
        chain.Add(new InlineStep(callee, call.Source));
        if (original.Inlined != null) chain.AddRange(original.Inlined);
        return chain;
    }

    /// <summary>Size in bytes for the current layout.</summary>
    public abstract int Size { get; }

    /// <summary>True if execution never continues to the next node.</summary>
    public virtual bool IsTerminator => false;
}

/// <summary>An instruction with a fixed addressing mode.</summary>
internal sealed class InstructionNode : Node
{
    public required string Mnemonic { get; init; }
    public required Mode Mode { get; set; }
    /// <summary>The operand (null for implied/accumulator).</summary>
    public Expr? Operand { get; init; }
    /// <summary>For relative mode with a numeric offset written in the source.</summary>
    public int RawOffset { get; init; }

    public override int Size => Opcodes.Length(Mode);

    public override bool IsTerminator =>
        Mnemonic is "RTS" or "RTI" or "STP" or "BRA" || (Mnemonic == "JMP");
}

/// <summary>A place other nodes jump to.</summary>
internal sealed class LabelNode : Node
{
    public required int Id { get; init; }
    /// <summary>The name of a label written in the source, else null.</summary>
    public string? Name { get; init; }
    public override int Size => 0;
}

/// <summary>What is known of the flags at a place, each a flag and its value.</summary>
[Flags]
internal enum FlagValues : byte
{
    None = 0,
    CarryClear = 1,
    CarrySet = 2,
    NotZero = 4,
    Zero = 8,
    Plus = 16,
    Minus = 32,
    OverflowClear = 64,
    OverflowSet = 128,
}

/// <summary>A conditional branch to a label (Bxx, or BBRn/BBSn on a zero page byte).</summary>
internal sealed class BranchNode : Node
{
    public required string Mnemonic { get; set; }
    public required int Target { get; set; }
    /// <summary>Where it went before it was sent by way of another jump (see <see cref="Optimiser.Relax"/>).</summary>
    public int? Goal { get; set; }
    /// <summary>The zero page address for BBRn/BBSn.</summary>
    public Expr? ZeroPage { get; init; }
    /// <summary>True once relaxed to an inverted short branch over a JMP.</summary>
    public bool Long { get; set; }

    /// <summary>For the 6502: the flags where it goes, when it is taken (<see cref="JumpNode.Always"/>).</summary>
    public FlagValues Known { get; set; }

    /// <summary>A label at the JMP of the long form, when other branches use it (see <see cref="Optimiser.Relax"/>).</summary>
    public int? JumpLabel { get; set; }

    public bool IsBitBranch => Mnemonic.StartsWith("BBR") || Mnemonic.StartsWith("BBS");

    /// <summary>The size of the short form (and the offset of the JMP in the long form).</summary>
    public int ShortSize => IsBitBranch ? 3 : 2;

    public override int Size => Long ? ShortSize + 3 : ShortSize;
}

/// <summary>An unconditional jump to a label (BRA where it reaches, else JMP).</summary>
internal sealed class JumpNode : Node
{
    public required int Target { get; set; }
    public bool Long { get; set; }

    /// <summary>Where it went before it was sent by way of another jump (see <see cref="Optimiser.Relax"/>).</summary>
    public int? Goal { get; set; }

    /// <summary>For the 6502, which has no BRA: the flags at the jump.</summary>
    public FlagValues Known { get; set; }

    /// <summary>
    /// The flag that makes the branch that stands for BRA: one of <see cref="Known"/>, so it is always taken. Only code
    /// that comes with the same flag may use that branch (<see cref="Serves"/>). None: a BRA, or on the 6502 a JMP.
    /// </summary>
    public FlagValues Always { get; set; }

    /// <summary>The flags that a BIT that skips an instruction leaves alone.</summary>
    public const FlagValues Carry = FlagValues.CarryClear | FlagValues.CarrySet;

    /// <summary>The flag to branch on of these: the carry first.</summary>
    public static FlagValues OneOf(FlagValues known) => Enum.GetValues<FlagValues>().FirstOrDefault(v => v != FlagValues.None && (known & v) != 0);

    /// <summary>Whether a jump or branch that comes here with these flags known goes on to the target.</summary>
    public bool Serves(FlagValues known) => Long || Always == FlagValues.None || (known & Always) != 0;

    /// <summary>The branch taken when a flag has a value.</summary>
    public static string Branch(FlagValues flag) => flag switch
    {
        FlagValues.CarryClear => "BCC",
        FlagValues.CarrySet => "BCS",
        FlagValues.NotZero => "BNE",
        FlagValues.Zero => "BEQ",
        FlagValues.Plus => "BPL",
        FlagValues.Minus => "BMI",
        FlagValues.OverflowClear => "BVC",
        FlagValues.OverflowSet => "BVS",
        _ => throw new ArgumentException(flag.ToString()),
    };

    /// <summary>The value of a flag that a branch is taken for; none for BBRn and BBSn.</summary>
    public static FlagValues Flag(string branch) =>
        Enum.GetValues<FlagValues>().FirstOrDefault(v => v != FlagValues.None && Branch(v) == branch);

    public override int Size => Long ? 3 : 2;
    public override bool IsTerminator => true;
}

/// <summary>A method call (JSR, or JMP when it is a tail call).</summary>
internal sealed class CallNode : Node
{
    public required MethodInfo Method { get; init; }
    public bool Tail { get; set; }
    public override int Size => 3;
    public override bool IsTerminator => Tail;
}

/// <summary>The end of a method: RTS, RTI or STP.</summary>
internal sealed class ReturnNode : Node
{
    public required string Mnemonic { get; init; }
    public override int Size => 1;
    public override bool IsTerminator => true;
}

/// <summary>Memory that is more than memory: the program's instructions may not read or write it less, or in another order.</summary>
internal static class Hardware
{
    /// <summary>The board's registers: 0xE0-0xFF, and the cards at 0xE000-0xE01F.</summary>
    public static bool Is(int address) => address is >= 0xE0 and < 0x100 or >= 0xE000 and < 0xE020;

    /// <summary>What the BIOS's interrupts look at or change, as well.</summary>
    public static bool IsShared(int address) => Is(address) || address is >= 0 and < 0x10 or >= 0x20 and < 0x59 or >= 0x200 and < 0x0B00;

    /// <summary>Whether an instruction may read the hardware: -1 is an address in the program.</summary>
    public static bool MayRead(Mode mode, int address) => mode switch
    {
        Mode.Implied or Mode.Accumulator or Mode.Immediate => false,
        Mode.ZeroPage or Mode.Absolute => Is(address),
        Mode.AbsoluteX or Mode.AbsoluteY => address is >= 0 and < 0x100 or > 0xDF00 and < 0xE020,
        _ => true,
    };
}

/// <summary>
/// The opcode of BIT alone (<c>SMALLCODE</c>): the instruction after it is its operand, so that instruction is skipped, at
/// the cost of the flags. BIT reads the address its operand gives (<see cref="Reads"/>), which must not be hardware.
/// </summary>
internal sealed class SkipNode : Node
{
    /// <summary>The size of the instruction it skips: 1 (BIT zp) or 2 (BIT abs).</summary>
    public required int Bytes { get; init; }

    public byte Opcode => Bytes == 1 ? (byte)0x24 : (byte)0x2C;

    public override int Size => 1;

    /// <summary>
    /// Whether BIT may read the address that an instruction makes as an operand: not the hardware, which is at 0xE0-0xFF, nor
    /// the cards at 0xE000-0xE01F.
    /// </summary>
    /// <param name="opcode">The instruction's opcode.</param>
    /// <param name="operand">Its operand, -1 for one not known yet, or null for none.</param>
    public static bool Reads(byte opcode, int? operand) => ReadsByte(opcode, operand is < -1 ? operand & 0xFF : operand);

    private static bool ReadsByte(byte opcode, int? operand) =>
        operand is null or -1 ? opcode is >= 0x20 and < 0xE0 : operand != 0 || opcode < 0xE0 ? operand != 0xE0 || opcode >= 0x20 : false;
}

/// <summary>
/// <c>JMP [table, X]</c> on the 6502, which has none: LDA table+1,X; PHA; LDA table,X; PHA; then RTS, or PHP; RTI. It changes
/// A, N and Z.
/// </summary>
internal sealed class TableJumpNode : Node
{
    public required Expr Operand { get; init; }

    /// <summary>The table holds each address less 1, as RTS wants it (<see cref="ConstInfo.LessOne"/>).</summary>
    public bool Returns { get; set; }

    public override int Size => Returns ? 9 : 10;

    public override bool IsTerminator => true;
}

/// <summary>
/// The dispatch of a <c>switch</c> jump table (65asm's form), entered with the index in X or Y
/// already checked: PHA; LDA lsb,r; STA 0x20; LDA msb,r; STA 0x21; PLA; JMP [0x0020]; then the
/// low bytes and the high bytes of each entry's method address.
/// </summary>
internal sealed class SwitchTableNode : Node
{
    /// <summary>The zero page pair the jump goes through (Hopper's SwitchJumpAddress).</summary>
    public const int JumpAddress = 0x20;

    /// <summary>The size of the dispatch code before the table.</summary>
    public const int CodeSize = 15;

    public required char Register { get; init; }

    /// <summary>The method for each index from 0.</summary>
    public required List<MethodInfo> Methods { get; init; }

    public override int Size => CodeSize + 2 * Methods.Count;
    public override bool IsTerminator => true;
}

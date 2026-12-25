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

/// <summary>A conditional branch to a label (Bxx, or BBRn/BBSn on a zero page byte).</summary>
internal sealed class BranchNode : Node
{
    public required string Mnemonic { get; set; }
    public required int Target { get; set; }
    /// <summary>The zero page address for BBRn/BBSn.</summary>
    public Expr? ZeroPage { get; init; }
    /// <summary>True once relaxed to an inverted short branch over a JMP.</summary>
    public bool Long { get; set; }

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

/// <summary>
/// The opcode of BIT abs alone (<c>SMALLCODE</c>): the two bytes of the instruction after it are its operand,
/// so that instruction is skipped, at the cost of the flags. It reads the address that operand gives: 0xnnA0,
/// 0xnnA2 or 0xnnA9 for LDY, LDX or LDA #0xnn, where no board has I/O.
/// </summary>
internal sealed class SkipNode : Node
{
    public const byte Opcode = 0x2C;
    public override int Size => 1;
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

using System.Numerics;

namespace Hopper6502.Asm;

/// <summary>
/// The last change to the instructions of a packed program (<see cref="Packer"/>): what a shorter one, or fewer, can do where a register or
/// flag that comes out different is not used after it. None is slower.
/// <list type="bullet">
/// <item>LDA zp; AND #bit; BEQ/BNE, and LDA or BIT zp; BPL/BMI: BBRn/BBSn zp (W65C02S).</item>
/// <item>LDA zp; ORA #bit; STA zp and LDA zp; AND #~bit; STA zp: SMBn/RMBn zp (W65C02S).</item>
/// <item>LDA zp; ADC #0; STA zp: BCC past; INC zp. With SBC #0: BCS past; DEC zp.</item>
/// <item>CMP/CPX/CPY #1 or #0xFF: DEC A/DEX/DEY or INC A/INX/INY, which leave N and Z as the compare does.</item>
/// <item>AND #1; BEQ/BNE: LSR A; BCC/BCS.</item>
/// <item>TXA; STA m and TYA; STA m: STX m, STY m.</item>
/// </list>
/// It comes after the sharing, which finds less where the same work is done in two ways.
/// </summary>
internal sealed class ShortForms
{
    private readonly CompileContext context;
    private readonly ProgramFlow flow;
    private readonly Func<int> newLabel;
    private readonly bool cmos;

    private ShortForms(CompileContext context, ProgramFlow flow, Func<int> newLabel)
    {
        this.context = context;
        this.flow = flow;
        this.newLabel = newLabel;
        cmos = !context.SpellFor6502;
    }

    /// <summary>Writes them all.</summary>
    /// <param name="context">The program.</param>
    /// <param name="chunks">Its code.</param>
    /// <param name="flow">What follows it: made of the code as it is.</param>
    /// <param name="newLabel">Gives a label's number.</param>
    public static void Write(CompileContext context, List<Chunk> chunks, ProgramFlow flow, Func<int> newLabel)
    {
        var forms = new ShortForms(context, flow, newLabel);
        int at = 0;
        foreach (var c in chunks)
        {
            var nodes = new List<Node>();
            for (int i = 0; i < c.Nodes.Count;)
            {
                var (count, by) = forms.At(at + i, at + c.Nodes.Count);
                if (count == 0) { nodes.Add(c.Nodes[i++]); continue; }
                nodes.AddRange(by);
                i += count;
            }
            at += c.Nodes.Count;
            c.Nodes.Clear();
            c.Nodes.AddRange(nodes);
        }
    }

    /// <summary>What the instructions at a place, before <paramref name="end"/>, become, and how many of them; or 0.</summary>
    private (int Count, Node[] By) At(int i, int end)
    {
        if (flow.Code[i] is not InstructionNode a) return (0, Array.Empty<Node>());
        var b = i + 1 < end ? flow.Code[i + 1] : null;
        var c = i + 2 < end ? flow.Code[i + 2] : null;
        bool Free(int at, Regs those) => (flow.LiveAfter(i + at) & those) == 0;
        InstructionNode Make(Node source, string mnemonic, Mode mode = Mode.Implied, Expr? operand = null) =>
            new() { Source = source.Source, Unit = source.Unit, Inlined = source.Inlined, Mnemonic = mnemonic, Mode = mode, Operand = operand };
        BranchNode Go(Node source, string mnemonic, int target, Expr? zeroPage = null) =>
            new() { Source = source.Source, Unit = source.Unit, Inlined = source.Inlined, Mnemonic = mnemonic, Target = target, ZeroPage = zeroPage };

        // a byte of the zero page that is not hardware: each of these may read it once more, or write it twice
        if (a.Mode == Mode.ZeroPage && flow.Operand(a) is >= 0 and int at && !Hardware.Is(at))
        {
            if (a.Mnemonic == "LDA" && b is InstructionNode { Mode: Mode.Immediate } with && flow.Operand(with) is >= 0 and int value)
            {
                if (c is InstructionNode { Mnemonic: "STA", Mode: Mode.ZeroPage } to && flow.Operand(to) == at)
                {
                    if (Free(2, Regs.A | Regs.NZ) && Has("SMB0"))
                    {
                        if (with.Mnemonic == "ORA" && Bit(value) is >= 0 and int set) return (3, new Node[] { Make(a, "SMB" + set, Mode.ZeroPage, a.Operand) });
                        if (with.Mnemonic == "AND" && Bit(value ^ 0xFF) is >= 0 and int clear) return (3, new Node[] { Make(a, "RMB" + clear, Mode.ZeroPage, a.Operand) });
                    }
                    if (value == 0 && with.Mnemonic is "ADC" or "SBC" && Free(2, Regs.A | Regs.Flags) && !flow.Decimal)
                    {
                        var past = new LabelNode { Source = to.Source, Unit = to.Unit, Id = newLabel() };
                        return (3, new Node[] { Go(with, with.Mnemonic == "ADC" ? "BCC" : "BCS", past.Id), Make(to, with.Mnemonic == "ADC" ? "INC" : "DEC", Mode.ZeroPage, a.Operand), past });
                    }
                }
                if (with.Mnemonic == "AND" && Bit(value) is >= 0 and int bit && c is BranchNode { Mnemonic: "BEQ" or "BNE" } test && Free(2, Regs.A | Regs.NZ) && Has("BBR0"))
                    return (3, new Node[] { Go(test, (test.Mnemonic == "BEQ" ? "BBR" : "BBS") + bit, test.Target, a.Operand) });
            }
            if (a.Mnemonic is "LDA" or "BIT" && b is BranchNode { Mnemonic: "BPL" or "BMI" } sign && Free(1, a.Mnemonic == "LDA" ? Regs.A | Regs.NZ : Regs.NZ | Regs.V) && Has("BBR0"))
                return (2, new Node[] { Go(sign, sign.Mnemonic == "BPL" ? "BBR7" : "BBS7", sign.Target, a.Operand) });
        }
        if (a.Mode == Mode.Immediate && a.Mnemonic is "CMP" or "CPX" or "CPY" && flow.Operand(a) is 1 or 0xFF && Free(0, Of(a.Mnemonic) | Regs.C))
        {
            string by = flow.Operand(a) == 1 ? "DE" : "IN";
            if (a.Mnemonic != "CMP") return (1, new Node[] { Make(a, by + a.Mnemonic[2]) });
            if (cmos) return (1, new Node[] { Make(a, by + "C", Mode.Accumulator) });
        }
        if (a.Mnemonic == "AND" && a.Mode == Mode.Immediate && flow.Operand(a) == 1 && b is BranchNode { Mnemonic: "BEQ" or "BNE" } odd && Free(1, Regs.A | Regs.NZ | Regs.C))
            return (2, new Node[] { Make(a, "LSR", Mode.Accumulator), Go(odd, odd.Mnemonic == "BEQ" ? "BCC" : "BCS", odd.Target) });
        if (a.Mnemonic is "TXA" or "TYA" && b is InstructionNode { Mnemonic: "STA", Mode: Mode.ZeroPage or Mode.Absolute } store && Free(1, Regs.A | Regs.NZ))
            return (2, new Node[] { Make(store, a.Mnemonic == "TXA" ? "STX" : "STY", store.Mode, store.Operand) });
        return (0, Array.Empty<Node>());
    }

    private static Regs Of(string compare) => compare switch { "CMP" => Regs.A, "CPX" => Regs.X, _ => Regs.Y };

    /// <summary>The number of the only bit set in a byte, or -1.</summary>
    private static int Bit(int value) => BitOperations.PopCount((uint)value & 0xFF) == 1 ? BitOperations.TrailingZeroCount(value & 0xFF) : -1;

    /// <summary>Whether the processor has one of the W65C02S's instructions.</summary>
    private bool Has(string mnemonic) => cmos && Opcodes.TryGet(mnemonic, mnemonic.StartsWith("BB") ? Mode.ZeroPageRelative : Mode.ZeroPage, context.Cpu, out _);
}

namespace Hopper6502.Asm;

/// <summary>
/// <c>CPU_6502</c>: writes the 65C02's own instructions as the 6502's (<see cref="Packer"/>). STZ needs a register that holds 0,
/// PHX goes through A, [zp] needs X or Y at 0: which register is free, or 0 already, is known from
/// <see cref="ProgramFlow"/>. Where none is, it is an error at that line, and the source must say how.
/// </summary>
internal sealed class Spelled
{
    private readonly CompileContext context;
    private readonly List<Chunk> chunks;
    private readonly Dictionary<MethodInfo, int> entries;
    private readonly int anyReturn;
    private readonly Surroundings around;
    private readonly HashSet<int> flags = new();

    private readonly Dictionary<Node, List<Node>> changes = new();

    /// <summary>The instructions that could not be written, and why.</summary>
    public List<AsmException> Errors { get; } = new();

    public Spelled(CompileContext context, List<Chunk> chunks, Dictionary<MethodInfo, int> entries, int anyReturn, Surroundings around)
    {
        this.context = context;
        this.chunks = chunks;
        this.entries = entries;
        this.anyReturn = anyReturn;
        this.around = around;
    }

    public void Write()
    {
        FindFlags();
        // what a register holds already, then what a free one can be given
        Known();
        Look(Free);
        Known();
    }

    private void Known()
    {
        do
        {
            counted = null;
            Look(Known);
            if (counted is not (Node was, InstructionNode now, int carry)) continue;
            // ADC changes the carry, which INC A does not: in a loop it may come round to the ADC itself
            var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
            flow.FindFacts();
            int i = flow.Code.IndexOf(now);
            if (flow.Before(i) is Facts f && f.C == carry) continue;
            refused.Add(was);
            foreach (var c in chunks) for (int k = 0; k < c.Nodes.Count; k++) if (c.Nodes[k] == now) c.Nodes[k] = was;
        }
        while (counted != null);
    }

    /// <summary>
    /// The INC A that became ADC in this pass, and the carry it counts on: what is known of the carry after it is not so any more, so
    /// there is one to a pass.
    /// </summary>
    private (Node Was, InstructionNode Now, int Carry)? counted;

    /// <summary>Those that cannot be, because of the carry they give themselves.</summary>
    private readonly HashSet<Node> refused = new();

    /// <summary>
    /// The bytes that are flags: only RMB7, SMB7, BBR7, BBS7 and STZ name them. Bit 7 is all that is looked at, so it may be set
    /// by a shift.
    /// </summary>
    private void FindFlags()
    {
        var others = new HashSet<int>();
        // a byte after the start of an array in the zero page may be in it; LDA 0, X (or 1 ...) uses X as the address: a number X or Y is given
        int arrays = 0x100;
        var given = new HashSet<int>();
        var small = new HashSet<int>();
        foreach (var n in chunks.SelectMany(c => c.Nodes).Concat(context.Used.Where(m => !entries.ContainsKey(m)).SelectMany(m => m.Code!)))
        {
            Expr? e = n switch { InstructionNode { Mode: not (Mode.Implied or Mode.Accumulator or Mode.Relative) } i => i.Operand, BranchNode b => b.ZeroPage, _ => null };
            if (e == null) continue;
            int at;
            try { at = (int)e.Evaluate(context.ResolverFor(n.Unit)); }
            catch (DeferredValueException) { continue; }
            if (at >= 0x100) continue;
            if (n is InstructionNode { Mode: Mode.Immediate } number)
            {
                if (number.Mnemonic is "LDX" or "LDY") given.Add(at & 0xFF);
                continue;
            }
            if (n is InstructionNode { Mnemonic: not "STZ", Mode: Mode.ZeroPageX or Mode.ZeroPageY or Mode.AbsoluteX or Mode.AbsoluteY })
            {
                if (at < 0x10) small.Add(at); else arrays = Math.Min(arrays, at);
                continue;
            }
            string word = n is BranchNode bit ? bit.Mnemonic : ((InstructionNode)n).Mnemonic;
            (word is "RMB7" or "SMB7" or "BBR7" or "BBS7" or "STZ" ? flags : others).Add(at);
        }
        flags.ExceptWith(others);
        flags.RemoveWhere(f => f >= arrays || small.Any(b => given.Contains(f - b)));
    }

    private bool Look(Func<int, Facts, Regs, ProgramFlow, List<Node>?> spell)
    {
        var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        flow.FindFacts();
        for (int i = 0; i < flow.Count; i++)
        {
            if (flow.Before(i) is not Facts f || Is6502(flow.Code[i])) continue;
            try
            {
                if (spell(i, f, flow.LiveAfter(i), flow) is List<Node> code) changes[flow.Code[i]] = code;
            }
            catch (AsmException e) { Errors.Add(e); }
        }
        foreach (var c in chunks)
        {
            var nodes = c.Nodes.ToList();
            c.Nodes.Clear();
            foreach (var n in nodes) c.Nodes.AddRange(changes.TryGetValue(n, out var to) ? to : new List<Node> { n });
        }
        bool changed = changes.Count > 0;
        changes.Clear();
        return changed;
    }

    private static bool Is6502(Node n) => n switch
    {
        InstructionNode i => Opcodes.Has(i.Mnemonic, i.Mode, CpuKind.Nmos6502),
        BranchNode b => !b.IsBitBranch,
        _ => true,
    };

    private static InstructionNode Make(Node at, string mnemonic, Mode mode = Mode.Implied, Expr? operand = null) =>
        new() { Source = at.Source, Unit = at.Unit, Inlined = at.Inlined, Mnemonic = mnemonic, Mode = mode, Operand = operand };

    private static InstructionNode Number(Node at, string mnemonic, int value) =>
        Make(at, mnemonic, Mode.Immediate, new NumberExpr { Start = at.Source, Value = value });

    /// <summary>What needs no register: one holds what is wanted.</summary>
    private List<Node>? Known(int index, Facts f, Regs live, ProgramFlow flow)
    {
        if (flow.Code[index] is not InstructionNode n) return null;
        switch (n.Mnemonic)
        {
            case "STZ":
                foreach (var (r, word) in new[] { (0, "STA"), (1, "STX"), (2, "STY") })
                    if (f.Value[r] == 0 && Opcodes.Has(word, n.Mode, CpuKind.Nmos6502)) return new() { Make(n, word, n.Mode, n.Operand) };
                return null;
            case "INC" or "DEC" when n.Mode == Mode.Accumulator && (live & (Regs.C | Regs.V)) == 0 && f.C >= 0 && counted == null && !flow.Decimal && !refused.Contains(n):
                var count = n.Mnemonic == "INC" ? Number(n, "ADC", 1 - f.C) : Number(n, "SBC", f.C);
                counted = (n, count, f.C);
                return new() { count };
        }
        if (n.Mode == Mode.ZeroPageIndirect)
        {
            if (f.Value[2] == 0) return new() { Make(n, n.Mnemonic, Mode.ZeroPageIndirectY, n.Operand) };
            if (f.Value[1] == 0) return new() { Make(n, n.Mnemonic, Mode.ZeroPageIndirectX, n.Operand) };
        }
        return null;
    }

    private List<Node>? Free(int index, Facts f, Regs live, ProgramFlow flow)
    {
        var node = flow.Code[index];
        bool Unused(Regs r) => (live & r) == 0;
        AsmException No(string what, Regs which)
        {
            var at = flow.UsedAt(index, which & live);
            return new(node.Source, $"the 6502 has no {(node is InstructionNode x ? x.Mnemonic : ((BranchNode)node).Mnemonic)} like this, and {what} is not free: it is used at {at?.File.Path.Split('/', '\\')[^1]} line {at?.Line}");
        }
        if (node is BranchNode b)
        {
            int bit = b.Mnemonic[3] - '0';
            bool set = b.Mnemonic[2] == 'S';
            BranchNode To(string word) => new() { Source = b.Source, Unit = b.Unit, Inlined = b.Inlined, Mnemonic = word, Target = b.Target };
            if (bit >= 6 && Unused(Regs.NZ | Regs.V))
                return new() { Make(b, "BIT", Mode.ZeroPage, b.ZeroPage), To(bit == 7 ? set ? "BMI" : "BPL" : set ? "BVS" : "BVC") };
            if (!Unused(Regs.A | Regs.NZ)) throw No("A", Regs.A | Regs.NZ);
            if (bit == 7) return new() { Make(b, "LDA", Mode.ZeroPage, b.ZeroPage), To(set ? "BMI" : "BPL") };
            if (bit == 0 && Unused(Regs.C)) return new() { Make(b, "LDA", Mode.ZeroPage, b.ZeroPage), Make(b, "LSR", Mode.Accumulator), To(set ? "BCS" : "BCC") };
            return new() { Make(b, "LDA", Mode.ZeroPage, b.ZeroPage), Number(b, "AND", 1 << bit), To(set ? "BNE" : "BEQ") };
        }
        var n = (InstructionNode)node;
        var (uses, sets) = ProgramFlow.Effect(n);
        switch (n.Mnemonic)
        {
            case "STZ":
                if (!Unused(Regs.NZ)) throw No("a flag", Regs.NZ);
                foreach (var (r, load, store) in new[] { (Regs.A, "LDA", "STA"), (Regs.X, "LDX", "STX"), (Regs.Y, "LDY", "STY") })
                    if (Unused(r) && (uses & r) == 0 && Opcodes.Has(store, n.Mode, CpuKind.Nmos6502)) return new() { Number(n, load, 0), Make(n, store, n.Mode, n.Operand) };
                throw No("a register", Regs.A);
            case "PHX" or "PHY":
                if (!Unused(Regs.A | Regs.NZ)) throw No("A", Regs.A | Regs.NZ);
                return new() { Make(n, n.Mnemonic == "PHX" ? "TXA" : "TYA"), Make(n, "PHA") };
            case "PLX" or "PLY":
                if (!Unused(Regs.A)) throw No("A", Regs.A | Regs.NZ);
                return new() { Make(n, "PLA"), Make(n, n.Mnemonic == "PLX" ? "TAX" : "TAY") };
            case "INC" or "DEC" when n.Mode == Mode.Accumulator:
                if (Unused(Regs.C | Regs.V) && !flow.Decimal)
                    return new() { Make(n, n.Mnemonic == "INC" ? "CLC" : "SEC"), Number(n, n.Mnemonic == "INC" ? "ADC" : "SBC", 1) };
                foreach (char r in "XY")
                    if (Unused(r == 'X' ? Regs.X : Regs.Y)) return new() { Make(n, "TA" + r), Make(n, (n.Mnemonic == "INC" ? "IN" : "DE") + r), Make(n, "T" + r + "A") };
                if (flow.Decimal) throw new AsmException(node.Source, $"the 6502 has no {n.Mnemonic} A, the program uses decimal mode, where ADC and SBC do not count so, and X and Y are not free");
                throw No("the carry", Regs.C | Regs.V);
        }
        if (n.Mnemonic.StartsWith("RMB") || n.Mnemonic.StartsWith("SMB"))
        {
            bool set = n.Mnemonic[0] == 'S';
            int bit = n.Mnemonic[3] - '0';
            if (bit == 7 && flags.Contains(flow.Operand(n)) && Unused(Regs.NZ | Regs.C))
                return set ? new() { Make(n, "SEC"), Make(n, "ROR", Mode.ZeroPage, n.Operand) } : new() { Make(n, "LSR", Mode.ZeroPage, n.Operand) };
            if (!Unused(Regs.A | Regs.NZ)) throw No("A", Regs.A | Regs.NZ);
            return new()
            {
                Number(n, "LDA", set ? 1 << bit : 0xFF ^ (1 << bit)), Make(n, set ? "ORA" : "AND", Mode.ZeroPage, n.Operand), Make(n, "STA", Mode.ZeroPage, n.Operand),
            };
        }
        if (n.Mode == Mode.ZeroPageIndirect)
        {
            // the load of 0 comes before the instruction, which sets N and Z itself, or needs them not
            if ((sets & Regs.NZ) == 0 && !Unused(Regs.NZ)) throw No("a flag", Regs.NZ);
            if (Unused(Regs.Y)) return new() { Number(n, "LDY", 0), Make(n, n.Mnemonic, Mode.ZeroPageIndirectY, n.Operand) };
            if (Unused(Regs.X)) return new() { Number(n, "LDX", 0), Make(n, n.Mnemonic, Mode.ZeroPageIndirectX, n.Operand) };
            throw No("X or Y", Regs.Y);
        }
        if (n is { Mnemonic: "JMP", Mode: Mode.IndirectX })
        {
            if (!Unused(Regs.A | Regs.NZ)) throw No("A", Regs.A | Regs.NZ);
            if (!flow.GoesOn(index)) throw new AsmException(n.Source, "the 6502 has no JMP like this: it takes A, which code that is not packed (noopt) or a table that changes may be given");
            return new() { new TableJumpNode { Source = n.Source, Unit = n.Unit, Inlined = n.Inlined, Operand = n.Operand! } };
        }
        throw new AsmException(n.Source, $"{n.Mnemonic} like this cannot be written for the 6502");
    }
}

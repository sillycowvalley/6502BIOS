namespace Hopper6502.Asm;

/// <summary>
/// Takes out of a program's code what <see cref="ProgramFlow"/> shows it does not need (<see cref="Packer"/>): a load of
/// what the register holds already, a CLC with the carry clear, a CMP #0 of a value just tested, a branch never
/// taken, an instruction whose result nothing uses. A load becomes a shorter instruction with the same result
/// where there is one (INX, TXA). Each change leaves every register and flag that is used later as it was.
/// </summary>
internal sealed class SpareCode
{
    private readonly CompileContext context;
    private readonly List<Chunk> chunks;
    private readonly Dictionary<MethodInfo, int> entries;
    private readonly int anyReturn;
    private readonly Surroundings around;
    private readonly Func<int> newLabel;
    private readonly bool cmos;

    private ProgramFlow flow = null!;

    /// <summary>The changes of one pass: a node's replacement, or null to drop it.</summary>
    private readonly Dictionary<Node, Node?> changes = new();

    public SpareCode(CompileContext context, List<Chunk> chunks, Dictionary<MethodInfo, int> entries, int anyReturn, Surroundings around, Func<int> newLabel)
    {
        this.context = context;
        this.chunks = chunks;
        this.entries = entries;
        this.anyReturn = anyReturn;
        this.around = around;
        this.newLabel = newLabel;
        cmos = !context.SpellFor6502;
    }

    /// <summary>Makes every change there is. Returns whether there were any.</summary>
    public bool Remove()
    {
        // Each kind of change is safe to make at several places at once, but not together with another
        // kind: one may count on a flag that another leaves different.
        var kinds = new Action<int, Facts, Regs>[] { Same, SameUntested, NoTest, Unused, Pairs };
        bool any = false, changed = true;
        looked = false;                         // (the program is not what it was the last time)
        while (changed)
        {
            changed = Unreached() | Thread();
            foreach (var kind in kinds)
            {
                Look();
                for (int i = 0; i < flow.Count; i++)
                {
                    if (flow.Before(i) is Facts f) kind(i, f, flow.LiveAfter(i));
                }
                changed |= Apply();
            }
            Look();
            foreach (int i in flow.NeedlessSaves()) changes[flow.Code[i]] = null;
            changed |= Apply();
            any |= changed;
        }
        return any;
    }

    /// <summary>Follows the program again, if it has changed since the last time.</summary>
    private void Look()
    {
        if (looked) return;
        flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        flow.FindFacts();
        looked = true;
    }

    private bool looked;

    private bool Apply()
    {
        if (changes.Count == 0) return false;
        looked = false;
        foreach (var c in chunks)
        {
            var nodes = c.Nodes.ToList();
            c.Nodes.Clear();
            foreach (var n in nodes)
            {
                if (!changes.TryGetValue(n, out var to)) c.Nodes.Add(n);
                else if (to != null) c.Nodes.Add(to);
            }
        }
        changes.Clear();
        return true;
    }


    private static InstructionNode Make(Node at, string mnemonic, Mode mode = Mode.Implied, Expr? operand = null) =>
        new() { Source = at.Source, Unit = at.Unit, Inlined = at.Inlined, Mnemonic = mnemonic, Mode = mode, Operand = operand };

    private static ReturnNode Return(Node at) => new() { Source = at.Source, Unit = at.Unit, Inlined = at.Inlined, Mnemonic = "RTS" };

    // ---- Changes that leave every register and flag as it was ------------------------------------------

    private void Same(int i, Facts f, Regs live)
    {
        if (flow.Code[i] is not InstructionNode n) return;
        switch (n.Mnemonic)
        {
            case "CLC" when f.C == 0:
            case "SEC" when f.C == 1:
            case "CLV" when f.V == 0:
                changes[n] = null;
                return;
            case "CMP" or "CPX" or "CPY" when n.Mode == Mode.Immediate && f.C == 1 && f.Tested[Register(n)] && flow.Operand(n) == 0:
                changes[n] = null;
                return;
            case "STA" or "STX" or "STY" when n.Mode == Mode.ZeroPage:
                if (f.Copies[Register(n)].Has(flow.Operand(n))) changes[n] = null;
                else if (cmos && f.Value[Register(n)] == 0) changes[n] = Make(n, "STZ", n.Mode, n.Operand);
                return;
            case "STA" when cmos && f.Value[0] == 0 && n.Mode is Mode.Absolute or Mode.AbsoluteX or Mode.ZeroPageX:
                changes[n] = Make(n, "STZ", n.Mode, n.Operand);
                return;
            case "STZ" when n.Mode == Mode.ZeroPage && f.Memory[flow.Operand(n)] == 0:
                changes[n] = null;
                return;
        }
        if (cmos && n.Mode == Mode.ZeroPageIndirectY && f.Value[2] == 0)
        {
            changes[n] = Make(n, n.Mnemonic, Mode.ZeroPageIndirect, n.Operand);
            return;
        }
        int r = Loads(n);
        if (r < 0) return;
        if (Held(n, f, r)) { if (f.Tested[r]) changes[n] = null; return; }
        if (n.Size < 2) return;
        for (int k = 0; k < 3; k++)
        {
            if (k == r || (r != 0 && k != 0) || !Held(n, f, k)) continue;
            changes[n] = Make(n, r == 0 ? k == 1 ? "TXA" : "TYA" : r == 1 ? "TAX" : "TAY");
            return;
        }
        if (n.Mode != Mode.Immediate || f.Value[r] < 0) return;
        int value = flow.Operand(n);
        if (value < 0) return;
        int step = (sbyte)(value - f.Value[r]);
        if (Math.Abs(step) != 1 || (r == 0 && !cmos)) return;
        string word = step > 0 ? "IN" : "DE";
        changes[n] = r == 0 ? Make(n, word + "C", Mode.Accumulator) : Make(n, word + (r == 1 ? "X" : "Y"));
    }

    /// <summary>The register a load or transfer writes, or -1 for another instruction.</summary>
    private static int Loads(InstructionNode n) => n.Mnemonic switch
    {
        "LDA" or "TXA" or "TYA" => 0,
        "LDX" or "TAX" => 1,
        "LDY" or "TAY" => 2,
        _ => -1,
    };

    private static int Register(InstructionNode n) => n.Mnemonic switch
    {
        "CMP" or "STA" => 0,
        "CPX" or "STX" => 1,
        _ => 2,
    };

    /// <summary>Whether register <paramref name="r"/> holds what a load or transfer loads.</summary>
    private bool Held(InstructionNode n, Facts f, int r) => n.Mode switch
    {
        Mode.Immediate => flow.Operand(n) is >= 0 and int v && f.Value[r] == (v & 0xFF),
        Mode.ZeroPage => f.Copies[r].Has(flow.Operand(n)),
        Mode.Implied => f.Equal(r, n.Mnemonic switch { "TXA" => 1, "TYA" => 2, _ => 0 }),
        _ => false,
    };

    // ---- Changes to flags that are not used ------------------------------------------------------------

    /// <summary>A load of what the register holds.</summary>
    private void SameUntested(int i, Facts f, Regs live)
    {
        if ((live & Regs.NZ) == 0 && flow.Code[i] is InstructionNode n && Loads(n) is >= 0 and int r && Held(n, f, r)) changes[n] = null;
    }

    /// <summary>A CMP #0 after an instruction that set N and Z for the same value.</summary>
    private void NoTest(int i, Facts f, Regs live)
    {
        if ((live & Regs.C) == 0 && flow.Code[i] is InstructionNode { Mode: Mode.Immediate, Mnemonic: "CMP" or "CPX" or "CPY" } n
            && f.Tested[Register(n)] && flow.Operand(n) == 0) changes[n] = null;
    }

    /// <summary>An instruction whose results are not used, and that does nothing else.</summary>
    private void Unused(int i, Facts f, Regs live)
    {
        if (flow.Code[i] is not InstructionNode n) return;
        if (n.Mnemonic is not ("LDA" or "LDX" or "LDY" or "TAX" or "TAY" or "TXA" or "TYA" or "TSX" or "INX" or "INY" or "DEX" or "DEY"
            or "CMP" or "CPX" or "CPY" or "BIT" or "CLC" or "SEC" or "CLV" or "ADC" or "SBC" or "AND" or "ORA" or "EOR" or "NOP") && n.Mode != Mode.Accumulator) return;
        var (_, sets) = ProgramFlow.Effect(n);
        if ((sets & live) != 0) return;
        // reading the hardware may do something
        if (n.Mode is Mode.Implied or Mode.Accumulator || !Hardware.MayRead(n.Mode, flow.Operand(n))) changes[n] = null;
    }

    /// <summary>Two instructions that one does the work of.</summary>
    private void Pairs(int i, Facts f, Regs live)
    {
        if (i + 1 >= flow.Count || flow.Code[i] is not InstructionNode a || changes.ContainsKey(a) || flow.Code[i + 1] is not InstructionNode b) return;
        live = flow.LiveAfter(i + 1);
        bool Free(Regs r) => (live & r) == 0;
        switch (a.Mnemonic, b.Mnemonic)
        {
            case ("CLC", "ADC") or ("SEC", "SBC") when b.Mode == Mode.Immediate && Free(Regs.V) && !flow.Decimal:
            {
                int n = flow.Operand(b);
                if (n < 0) return;
                bool add = a.Mnemonic == "CLC";
                if (n == 1 && cmos && Free(Regs.C)) { changes[a] = null; changes[b] = Make(b, add ? "INC" : "DEC", Mode.Accumulator); }
                else if (n > 0 && f.C == (add ? 1 : 0)) { changes[a] = null; changes[b] = Make(b, b.Mnemonic, b.Mode, new NumberExpr { Start = b.Operand!.Start, Value = n - 1 }); }
                return;
            }
            case ("TXA", "PHA") or ("TYA", "PHA") when cmos && Free(Regs.A | Regs.NZ):
                changes[a] = null;
                changes[b] = Make(b, a.Mnemonic == "TXA" ? "PHX" : "PHY");
                return;
            case ("PLA", "TAX") or ("PLA", "TAY") when cmos && Free(Regs.A):
                changes[a] = null;
                changes[b] = Make(b, b.Mnemonic == "TAX" ? "PLX" : "PLY");
                return;
        }
    }

    // ---- The ways through the code -------------------------------------------------------------------------

    /// <summary>Drops code that is never reached: after a call that does not come back, or a branch that is always taken, and where nothing goes.</summary>
    private bool Unreached()
    {
        Look();
        bool changed = false, stack = flow.ReadsTheStack();
        int at = 0;
        var result = new List<Chunk>();
        // where a node always goes instead of on to the next, or -1
        int Always(int i)
        {
            var n = flow.Code[i];
            if (n.IsTerminator || flow.Before(i) is not Facts f) return -1;
            if (n is BranchNode b) return ProgramFlow.Taken(f, b.Mnemonic) == 1 ? b.Target : -1;
            return n is CallNode call && entries.TryGetValue(call.Method, out int id) && flow.Before(i + 1) == null && !flow.Takes(i) && !stack ? id : -1;
        }
        // the chunks that start at no label, or at one nothing goes to: a branch that is there because of one before it that has gone
        var goes = chunks.SelectMany(c => c.Nodes).Select(n => n switch { BranchNode b => b.Target, JumpNode j => j.Target, _ => -1 }).Concat(entries.Values).ToHashSet();
        var lost = chunks.Where(c => c.Nodes.TakeWhile(n => n is LabelNode).All(n => !goes.Contains(((LabelNode)n).Id))).ToHashSet();
        // where code goes that stays although nothing comes there: that at the start of another chunk, and that after what is not made a jump
        var stays = flow.From(Enumerable.Range(0, flow.Count).Where(i => flow.Before(i) == null
            && (flow.Where[i].Index == 0 ? !lost.Contains(flow.Where[i].Chunk) : flow.Before(i - 1) != null && Always(i - 1) < 0)));
        foreach (var c in chunks)
        {
            var nodes = new List<Node>();
            bool dead = lost.Contains(c) && flow.Before(at) == null;
            void End()
            {
                if (nodes.Any(n => n is not LabelNode)) result.Add(new Chunk { Nodes = nodes });
                nodes = new List<Node>();
            }
            foreach (var n in c.Nodes)
            {
                int i = at++;
                var f = flow.Before(i);
                if (dead)
                {
                    if (f == null && !(n is LabelNode e && entries.ContainsValue(e.Id)) && !stays.Contains(i)) { changed = true; continue; }
                    dead = false;
                    End();
                }
                nodes.Add(n);
                if (n.IsTerminator || f == null) continue;
                int taken = n is BranchNode b ? ProgramFlow.Taken(f, b.Mnemonic) : -1;
                if (taken == 0) { nodes.RemoveAt(nodes.Count - 1); changed = true; continue; }
                int to = Always(i);
                if (to < 0) continue;
                nodes[^1] = to == anyReturn ? Return(n) : new JumpNode { Source = n.Source, Unit = n.Unit, Inlined = n.Inlined, Target = to };
                changed = dead = true;
            }
            End();
        }
        if (!changed) return false;
        looked = false;
        chunks.Clear();
        chunks.AddRange(result);
        return true;
    }

    /// <summary>
    /// A jump or branch to a branch whose way is known, when it comes from there, goes straight to where that leads.
    /// </summary>
    private bool Thread()
    {
        Look();
        var places = new Dictionary<int, (Chunk Chunk, int Index)>();
        foreach (var c in chunks) for (int i = 0; i < c.Nodes.Count; i++) if (c.Nodes[i] is LabelNode l) places[l.Id] = (c, i);
        var inserts = new List<(Chunk Chunk, Node Before, LabelNode Label)>();
        bool changed = false;
        int Follow(int label, Facts f)
        {
            int start = label;
            var seen = new HashSet<int>();
            while (places.TryGetValue(label, out var p))
            {
                if (!seen.Add(label)) return start;                 // round in circles
                int i = p.Index;
                while (p.Chunk.Nodes[i] is LabelNode) i++;
                if (p.Chunk.Nodes[i] is not BranchNode b) break;
                int taken = ProgramFlow.Taken(f, b.Mnemonic);
                if (taken < 0) break;
                if (taken == 1) { label = b.Target; continue; }
                var next = p.Chunk.Nodes[i + 1];
                if (next is LabelNode there) { label = there.Id; continue; }
                var known = inserts.FirstOrDefault(x => x.Before == next).Label;
                if (known == null)
                {
                    known = new LabelNode { Source = next.Source, Unit = next.Unit, Id = newLabel() };
                    inserts.Add((p.Chunk, next, known));
                    places[known.Id] = (p.Chunk, i + 1);
                }
                label = known.Id;
            }
            return label;
        }
        for (int i = 0; i < flow.Count; i++)
        {
            if (flow.Before(i) is not Facts f) continue;
            if (flow.Code[i] is JumpNode j)
            {
                int to = Follow(j.Target, f);
                if (to == j.Target) continue;
                j.Target = to;
                if (to == anyReturn) changes[j] = Return(j);
                changed = true;
            }
            else if (flow.Code[i] is BranchNode b)
            {
                var taken = f.Clone();
                if (!ProgramFlow.Assume(taken, b.Mnemonic, true)) continue;
                int to = Follow(b.Target, taken);
                if (to == b.Target) continue;
                b.Target = to;
                changed = true;
            }
        }
        foreach (var (chunk, next, label) in inserts) chunk.Nodes.Insert(chunk.Nodes.IndexOf(next), label);
        Apply();
        if (changed || inserts.Count > 0) looked = false;
        return changed;
    }
}

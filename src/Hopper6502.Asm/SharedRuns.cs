namespace Hopper6502.Asm;

/// <summary>
/// Makes a method of instructions that are the same in the middle of several places, and lets the places call it (<see cref="Packer"/>).
/// Best is a run that ends a method already: nothing is added. A call costs 12 cycles each time, so a <c>fast</c> method makes none.
/// <list type="bullet">
/// <item>A run may have branches and labels of its own, if nothing outside goes to those, and its branches go no further than its end.</item>
/// <item>One of its loads may be another in each place: that is made first, in a register that is free, and the method takes it from there.</item>
/// <item>A run that ends with a call may run on into the method it calls.</item>
/// </list>
/// </summary>
internal sealed class SharedRuns
{
    /// <summary>The most instructions a run has.</summary>
    private const int Longest = 24;

    private readonly Packer packer;
    private readonly List<Chunk> chunks;
    private readonly Dictionary<MethodInfo, int> entries;
    private readonly int anyReturn;
    private readonly Func<Node, MethodInfo?> fast;
    private readonly TightLoops loops;
    private readonly ProgramFlow flow;
    private readonly HashSet<Node> stackCalls = new();
    private readonly Dictionary<int, MethodInfo> starts;

    /// <summary>The registers and flags in use before and after each instruction; not of one that has been changed.</summary>
    private readonly Dictionary<Node, (Regs Before, Regs After)> live = new(ReferenceEqualityComparer.Instance);

    /// <summary>What a call may change, but for the methods made here.</summary>
    private readonly Dictionary<Node, Regs> changes = new(ReferenceEqualityComparer.Instance);

    /// <summary>
    /// Some instructions one after the other, from Nodes[Start], Count nodes with the labels between them. Ending: they are followed by RTS, or
    /// the last is a jump to a method. Hole: the index of the load that may differ, or -1, and the register it is made in.
    /// </summary>
    private sealed record Run(Chunk Chunk, int Start, int Count, bool Ending, int Hole, char Carrier);

    /// <summary>The runs that are the same.</summary>
    private sealed class Group
    {
        public readonly List<Run> Runs = new();
        public bool Changed = true;
        public List<Run> Apart = new();
        public int Gain;                                // but for the last call
        public int Into = -1;                           // the label of the method the last call goes to, if a new method would jump there
    }

    private readonly Dictionary<UInt128, Group> groups = new();
    private readonly Dictionary<Chunk, List<UInt128>> keysOf = new();
    private readonly Dictionary<string, int> numbers = new();
    private readonly Dictionary<Node, int> numberOf = new(ReferenceEqualityComparer.Instance);

    /// <summary>How many branches and jumps go to each label.</summary>
    private Dictionary<int, int> goes = new();

    /// <param name="packer">The packer, for what is the same.</param>
    /// <param name="chunks">The program.</param>
    /// <param name="entries">The label each method starts at.</param>
    /// <param name="anyReturn">The label that stands for any RTS.</param>
    /// <param name="flow">What follows it.</param>
    /// <param name="fast">The <c>fast</c> method that code is from, or null.</param>
    /// <param name="served">The methods that code which is not packed calls.</param>
    public SharedRuns(Packer packer, List<Chunk> chunks, Dictionary<MethodInfo, int> entries, int anyReturn, ProgramFlow flow, Func<Node, MethodInfo?> fast, IEnumerable<MethodInfo> served)
    {
        loops = new TightLoops(flow, entries.Values.Select(flow.Place), served.Where(entries.ContainsKey).Select(m => flow.Place(entries[m])).ToHashSet());
        this.packer = packer;
        this.chunks = chunks;
        this.entries = entries;
        this.anyReturn = anyReturn;
        this.fast = fast;
        this.flow = flow;
        starts = entries.ToDictionary(e => e.Value, e => e.Key);
        for (int i = 0; i < flow.Count; i++)
        {
            var n = flow.Code[i];
            live[n] = (flow.LiveBefore(i), flow.LiveAfter(i));
            if (n is not CallNode) continue;
            // a call that takes something from its caller's stack, or looks at it, must be made from there
            if (flow.Takes(i) || (flow.ReadsTheStack() && flow.Looks(i))) stackCalls.Add(n);
            changes[n] = flow.MayChange(i);
        }
    }

    public void Share()
    {
        goes = Goes();
        Index(chunks);
        while (true)
        {
            var taken = Taken();
            int best = 0;
            Group? chosen = null;
            foreach (var g in groups.Values)
            {
                if (g.Changed) Weigh(g);
                int gain = g.Gain + (g.Into >= 0 && !taken.Contains(g.Into) ? 3 : 0);
                if (g.Apart.Count > 1 && gain > best) { best = gain; chosen = g; }
            }
            if (chosen == null) return;
            var changed = Call(chosen.Apart);
            var before = goes;
            goes = Goes();
            // a label that fewer go to may now be a run's own
            foreach (var c in chunks) if (!changed.Contains(c) && c.Nodes.Any(n => n is LabelNode l && before.GetValueOrDefault(l.Id) != goes.GetValueOrDefault(l.Id))) changed.Add(c);
            foreach (var c in changed) Drop(c);
            Index(chunks.Where(changed.Contains).ToList());
        }
    }

    private Dictionary<int, int> Goes()
    {
        var count = new Dictionary<int, int>();
        foreach (var c in chunks)
        {
            foreach (var n in c.Nodes)
            {
                int to = n switch { BranchNode b => b.Target, JumpNode j => j.Target, _ => -1 };
                if (to >= 0) count[to] = count.GetValueOrDefault(to) + 1;
            }
        }
        return count;
    }

    /// <summary>The methods that some code already runs on into, or could: a jump to them then costs nothing for one.</summary>
    private HashSet<int> Taken()
    {
        var ends = chunks.Select(c => c.Nodes[^1]).OfType<JumpNode>().Select(j => j.Target).ToHashSet();
        var taken = new HashSet<int>();
        foreach (var c in chunks)
        {
            int k = 0;
            bool any = false;
            for (; c.Nodes[k] is LabelNode l; k++) any |= ends.Contains(l.Id);
            for (int i = 0; i < c.Nodes.Count; i++) if (c.Nodes[i] is LabelNode l && (any || i > k)) taken.Add(l.Id);
        }
        return taken;
    }

    // ---- The runs there are ----------------------------------------------------------------------

    private int Number(Node n)
    {
        if (numberOf.TryGetValue(n, out int number)) return number;
        string key = n is JumpNode j ? "JSR " + starts[j.Target].FullName : packer.Key(n);
        if (!numbers.TryGetValue(key, out number)) numbers[key] = number = numbers.Count + 1000;        // (less than that is what From notes beside them)
        if (n is not BranchNode) numberOf[n] = number;
        return number;
    }

    /// <summary>Finds the runs of some chunks. One that is there once only is not kept: no run made later is the same.</summary>
    private void Index(List<Chunk> those)
    {
        var once = new HashSet<UInt128>();
        var more = new HashSet<UInt128>();
        foreach (var c in those) Find(c, (key, _) => { if (!once.Add(key)) more.Add(key); });
        foreach (var c in those)
        {
            var keys = new List<UInt128>();
            Find(c, (key, run) =>
            {
                if (!groups.TryGetValue(key, out var g))
                {
                    if (!more.Contains(key)) return;
                    groups[key] = g = new Group();
                }
                g.Runs.Add(run());
                g.Changed = true;
                keys.Add(key);
            });
            keysOf[c] = keys;
        }
    }

    private void Drop(Chunk c)
    {
        if (!keysOf.Remove(c, out var keys)) return;
        foreach (var key in keys)
        {
            if (!groups.TryGetValue(key, out var g)) continue;
            g.Runs.RemoveAll(r => r.Chunk == c);
            g.Changed = true;
            if (g.Runs.Count == 0) groups.Remove(key);
        }
    }

    private void Find(Chunk c, Action<UInt128, Func<Run>> add)
    {
        for (int i = 0; i < c.Nodes.Count; i++)
        {
            if (c.Nodes[i] is LabelNode) continue;
            From(c, i, -1, ' ', add);
            foreach (var (hole, carrier) in Holes(c, i)) From(c, i, hole, carrier, add);
        }
    }

    /// <summary>The runs that start at Nodes[start].</summary>
    private void From(Chunk c, int start, int hole, char carrier, Action<UInt128, Func<Run>> add)
    {
        var nodes = c.Nodes;
        UInt128 hash = carrier;
        void Mix(int number) => hash = hash * 1_000_003 + (UInt128)number + (hash >> 97);
        int depth = 0, items = 0, bytes = 0, open = 0;
        var inside = new List<(int Label, int Item, int Depth)>();
        var ahead = new List<(int Label, int Item, int Depth)>();                 // the branches to what has not come yet
        for (int k = start; k < nodes.Count && items < Longest; k++)
        {
            var n = nodes[k];
            if (n is LabelNode l)
            {
                int others = goes.GetValueOrDefault(l.Id);
                if (starts.ContainsKey(l.Id)) return;
                if (others == 0) continue;
                Mix(1);
                foreach (var b in ahead)
                {
                    if (b.Label != l.Id) continue;
                    if (b.Depth != depth) return;
                    Mix(b.Item + 32);
                    others--;
                }
                ahead.RemoveAll(b => b.Label == l.Id);
                open += others;
                inside.Add((l.Id, items, depth));
                continue;
            }
            bool ending = false;
            switch (n)
            {
                case CallNode { Tail: false } when !stackCalls.Contains(n):
                    break;
                case JumpNode j when starts.ContainsKey(j.Target):
                    ending = true;
                    break;
                case BranchNode b:
                    int back = inside.FindIndex(x => x.Label == b.Target);
                    if (back < 0) { ahead.Add((b.Target, items, depth)); Mix(2); break; }
                    if (inside[back].Depth != depth) return;
                    open--;
                    Mix(64 + items - inside[back].Item);
                    break;
                case InstructionNode ins when !n.IsTerminator && ins.Mnemonic is not ("TSX" or "TXS" or "JSR"):
                    depth += ProgramFlow.Pushes(ins);
                    if (depth < 0) return;
                    break;
                default:
                    return;
            }
            if (k == hole) Mix(((InstructionNode)n).Mnemonic[2] + 256);
            else
            {
                Mix(Number(n));
                bytes += n is JumpNode ? 3 : n.Size;
            }
            items++;
            // what the branches ahead may go to: the end of the run
            int next = k + 1;
            while (next < nodes.Count && nodes[next] is LabelNode) next++;
            bool returns = !ending && next < nodes.Count && Packer.IsRts(nodes[next]);
            if (depth == 0 && open == 0 && k > start && k > hole && bytes > 3 && ahead.All(b => b.Depth == 0 && AtEnd(b.Label)))
            {
                var all = hash;
                Mix(3);
                foreach (var b in ahead) Mix(b.Item + 32);
                int count = k - start + 1;
                bool last = ending || returns;
                add(hash, () => new Run(c, start, count, last, hole < 0 ? -1 : hole - start, carrier));
                hash = all;
            }
            if (ending || returns) return;
            bool AtEnd(int label)
            {
                if (label == anyReturn) return ending || returns;
                for (int i = k + 1; i < next; i++) if (((LabelNode)nodes[i]).Id == label) return true;
                return false;
            }
        }
    }

    /// <summary>The loads after Nodes[start] that may be made before it, each with a register for that. (None with an index: that register may be another then.)</summary>
    private IEnumerable<(int Hole, char Carrier)> Holes(Chunk c, int start)
    {
        if (!live.TryGetValue(c.Nodes[start], out var first) || (first.Before & Regs.NZ) != 0) yield break;
        Regs used = first.Before;                       // what is in use at the start, or used or changed since
        for (int k = start; k < c.Nodes.Count && k < start + Longest; k++)
        {
            var n = c.Nodes[k];
            if (n is LabelNode l) { if (goes.ContainsKey(l.Id) || starts.ContainsKey(l.Id)) yield break; continue; }
            if (!live.TryGetValue(n, out var here)) yield break;
            if (n is CallNode)
            {
                if (stackCalls.Contains(n)) yield break;
                used |= changes.GetValueOrDefault(n, Regs.All);
                continue;
            }
            if (n is not InstructionNode { IsTerminator: false } ins) yield break;
            if (k > start && ins.Mnemonic is "LDA" or "LDX" or "LDY")
            {
                char register = ins.Mnemonic[2];
                foreach (char carrier in register == 'A' ? "XYA" : register == 'X' ? "AX" : "AY")
                {
                    if ((used & Of(carrier)) != 0 || ins.Mode is not (Mode.Immediate or Mode.ZeroPage or Mode.Absolute)) continue;
                    if (carrier == register && (here.After & Regs.NZ) != 0) continue;
                    if (ins.Mode != Mode.Immediate && !c.Nodes.Skip(start).Take(k - start).All(x => x is LabelNode || (x is InstructionNode y && !packer.Touch(ins, y)))) continue;
                    yield return (k, carrier);
                }
            }
            var (uses, sets) = ProgramFlow.Effect(ins);
            used |= uses | sets;
        }
    }

    private static Regs Of(char register) => register switch { 'A' => Regs.A, 'X' => Regs.X, _ => Regs.Y };

    // ---- What they are worth ------------------------------------------------------------------------

    private bool Fast(Run r) => r.Chunk.Nodes.Skip(r.Start).Take(r.Count).Any(n => fast(n) != null);

    private void Weigh(Group g)
    {
        g.Changed = false;
        g.Into = -1;
        g.Gain = 0;
        var apart = new List<Run>();
        foreach (var r in g.Runs.OrderByDescending(r => r.Ending))
            if (!apart.Any(a => a.Chunk == r.Chunk && a.Start < r.Start + r.Count && r.Start < a.Start + a.Count)) apart.Add(r);
        if (apart.Count > 1)
        {
            // one that ends a fast method may be where it stays
            var slow = apart.Where(r => !Fast(r)).ToList();
            if (slow.Count < apart.Count) apart = apart.Where(r => r.Ending && Fast(r)).Take(1).Concat(slow).ToList();
            // a jump takes no time to speak of
            apart = apart.Where(r => r.Ending || loops.Room(Node(r, 0))).ToList();
        }
        g.Apart = apart;
        if (apart.Count < 2) return;
        var one = apart[0];
        int bytes = 0;
        for (int i = 0; i < one.Count; i++) if (i != one.Hole) bytes += Node(one, i) is JumpNode ? 3 : Node(one, i).Size;
        int calls = apart.Count, more = one.Hole >= 0 && !(one.Carrier == Load(one).Mnemonic[2] || Stores(apart)) ? 1 : 0;
        if (one.Ending) { g.Gain = (calls - 1) * (bytes - 3) - more; return; }
        g.Gain = calls * (bytes - 3) - bytes - more - (Node(one, one.Count - 1) is CallNode ? 0 : 1);
        if (Node(one, one.Count - 1) is CallNode last && entries.TryGetValue(last.Method, out int into)) g.Into = into;
    }

    private static Node Node(Run r, int i) => r.Chunk.Nodes[r.Start + i];

    private static InstructionNode Load(Run r) => (InstructionNode)Node(r, r.Hole);

    /// <summary>Whether the load that differs is LDA, and the next instruction a STA that can be STX or STY, because A is not used after it.</summary>
    private bool Stores(List<Run> runs) => Load(runs[0]).Mnemonic == "LDA" && runs.All(r => r.Hole + 1 < r.Count && Node(r, r.Hole + 1) is InstructionNode { Mnemonic: "STA", Mode: Mode.ZeroPage or Mode.Absolute } s
        && live.TryGetValue(s, out var l) && (l.After & (Regs.A | Regs.NZ)) == 0);

    // ---- The method -----------------------------------------------------------------------------------

    /// <summary>Makes a method of the first run, and calls of the others. Returns the chunks that are not what they were.</summary>
    private HashSet<Chunk> Call(List<Run> runs)
    {
        var body = runs[0];
        var first = Node(body, 0);
        var method = new MethodInfo { FullName = "shared" + entries.Count, Name = "shared" + entries.Count, Unit = first.Unit, Token = first.Source, Tokens = new List<Token>() };
        entries[method] = packer.NewLabel();
        starts[entries[method]] = method;
        var label = new LabelNode { Source = first.Source, Unit = first.Unit, Id = entries[method] };
        var changed = runs.Select(r => r.Chunk).ToHashSet();
        // what is used after an instruction there is what any of the places uses
        for (int i = 0; i < body.Count; i++)
        {
            var n = Node(body, i);
            if (n is LabelNode) continue;
            (Regs Before, Regs After)? all = (Regs.None, Regs.None);
            foreach (var r in runs) all = all != null && live.TryGetValue(Real(r, body, i), out var l) ? (all.Value.Before | l.Before, all.Value.After | l.After) : null;
            if (all == null) live.Remove(n); else live[n] = all.Value;
            loops.Serves(n, runs.Select(r => Real(r, body, i)));
        }
        InstructionNode Early(Run r)
        {
            var load = Load(r);
            return new InstructionNode { Source = load.Source, Unit = load.Unit, Inlined = load.Inlined, Mnemonic = "LD" + r.Carrier, Mode = load.Mode, Operand = load.Operand };
        }
        var code = body.Chunk.Nodes.GetRange(body.Start, body.Count);
        var early = body.Hole < 0 ? null : Early(body);
        if (early != null) Take(code, body, runs);
        if (!body.Ending)
        {
            // a branch to the end of the run returns
            var own = code.OfType<LabelNode>().Select(l => l.Id).ToHashSet();
            foreach (var b in code.OfType<BranchNode>()) if (!own.Contains(b.Target)) b.Target = anyReturn;
            var last = code[^1];
            if (last is CallNode call && entries.TryGetValue(call.Method, out int id)) code[^1] = new JumpNode { Source = last.Source, Unit = last.Unit, Inlined = last.Inlined, Target = id };
            else code.Add(new ReturnNode { Source = last.Source, Unit = last.Unit, Mnemonic = "RTS" });
            var made = new Chunk { Nodes = code.Prepend(label).ToList() };
            chunks.Add(made);
            changed.Add(made);
        }
        foreach (var group in runs.GroupBy(r => r.Chunk))
        {
            foreach (var r in group.OrderByDescending(r => r.Start))
            {
                var nodes = r.Chunk.Nodes;
                var at = new List<Node>();
                if (r.Hole >= 0) at.Add(r == body ? early! : Early(r));
                if (r == body && body.Ending)
                {
                    at.Add(label);
                    at.AddRange(code);
                }
                else
                {
                    bool jump = Node(r, r.Count - 1) is JumpNode;
                    if (!jump && r.Ending)
                    {
                        // an RTS follows
                        nodes.RemoveRange(r.Start + r.Count, nodes.Count - r.Start - r.Count);
                        jump = true;
                    }
                    at.Add(jump ? new JumpNode { Source = first.Source, Unit = first.Unit, Target = label.Id } : new CallNode { Source = first.Source, Unit = first.Unit, Inlined = first.Inlined, Method = method });
                    loops.Serves(at[^1], new[] { Node(r, 0) });
                }
                nodes.RemoveRange(r.Start, r.Count);
                nodes.InsertRange(r.Start, at);
            }
        }
        return changed;
    }

    /// <summary>The instruction of a run that is the same as number <paramref name="i"/> of another: labels do not count.</summary>
    private static Node Real(Run r, Run other, int i)
    {
        int number = 0;
        for (int k = 0; k < i; k++) if (Node(other, k) is not LabelNode) number++;
        for (int k = 0; ; k++)
        {
            if (Node(r, k) is LabelNode) continue;
            if (number-- == 0) return Node(r, k);
        }
    }

    /// <summary>In the code of the method the load that differs becomes a transfer from the register it was made in, or nothing.</summary>
    private void Take(List<Node> code, Run body, List<Run> runs)
    {
        var load = Load(body);
        bool stores = Stores(runs);
        // what is known of the registers in use is no longer so up to there
        for (int i = 0; i <= body.Hole; i++) live.Remove(code[i]);
        InstructionNode Make(Node at, string mnemonic, Mode mode = Mode.Implied, Expr? operand = null) =>
            new() { Source = at.Source, Unit = at.Unit, Inlined = at.Inlined, Mnemonic = mnemonic, Mode = mode, Operand = operand };
        char register = load.Mnemonic[2];
        if (body.Carrier == register) { code.RemoveAt(body.Hole); return; }
        if (stores)
        {
            var store = (InstructionNode)code[body.Hole + 1];
            code[body.Hole + 1] = Make(store, "ST" + body.Carrier, store.Mode, store.Operand);
            code.RemoveAt(body.Hole);
            return;
        }
        code[body.Hole] = Make(load, register == 'A' ? "T" + body.Carrier + "A" : "TA" + register);
    }
}

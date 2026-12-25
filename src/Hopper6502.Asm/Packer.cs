namespace Hopper6502.Asm;

/// <summary>
/// <c>SMALLCODE</c>: makes a program's code small as one piece, in place of the limits each method has by itself.
/// <list type="bullet">
/// <item>The code is cut into chunks, each ending where execution cannot go on (a jump or RTS), which may
/// stand in any order. A method that ends by calling another, or two pieces of one method, need no
/// jump between them when the one is placed before the other.</item>
/// <item>Code that ends the same way in several places is kept once (<see cref="ShareTails"/>).</item>
/// <item>A branch to an RTS takes any RTS in reach, whichever method it is in.</item>
/// <item>LDX #a; JMP L and LDX #b; JMP L, one after the other, share the jump: the opcode of BIT abs between
/// them skips the second load (<see cref="SkipNode"/>).</item>
/// <item><see cref="ChunkLayout"/> looks for the order that gives the smallest program.</item>
/// </list>
/// The code does the same work with the same instructions, but a method is no longer in one place: what
/// the assembler reports as a method is the code from its start to the next method's.
/// </summary>
internal sealed class Packer
{
    /// <summary>How long to look for the best order. More finds little (100,000: some 8 bytes less of 5,100) and takes as much longer.</summary>
    private const int Tries = 60_000;

    private readonly CompileContext context;
    private readonly List<MethodInfo> methods;
    private readonly Dictionary<MethodInfo, int> entries = new();
    private readonly List<Chunk> chunks = new();
    private readonly Dictionary<Node, string> keys = new();

    private Packer(CompileContext context, List<MethodInfo> methods)
    {
        this.context = context;
        this.methods = methods;
    }

    /// <summary>
    /// Packs the program, and returns true; or false, with the methods as they were, if it cannot be: for an NMOS
    /// 6502 (no BRA), or with reserved areas or overlays. <c>noopt</c> methods, and those with named labels or
    /// jump tables, stay in one piece after the others.
    /// </summary>
    public static bool Pack(CompileContext context)
    {
        if (context.Cpu == CpuKind.Nmos6502 || context.Model.Reserved.Count > 0 || context.Model.LastOverlay > 0) return false;
        bool Movable(MethodInfo m) => !m.NoOptimise && !m.Code!.Any(n => n is SwitchTableNode or LabelNode { Name: not null }
            or InstructionNode { Mode: Mode.Relative or Mode.ZeroPageRelative });
        if (context.Used.Count == 0 || !Movable(context.Used[0])) return false;
        new Packer(context, context.Used.Where(Movable).ToList()).Run();
        return true;
    }

    private int NewLabel() => context.NextLabelId++;

    private void Run()
    {
        foreach (var m in methods) entries[m] = NewLabel();
        foreach (var m in methods) Cut(m);
        MergeReturns();
        ShareTails();
        var nodes = new ChunkLayout(chunks, anyReturn, FlagsUnused).Best(Tries);
        int rts = nodes.FindIndex(IsRts);
        if (rts < 0)
        {
            rts = nodes.Count;
            nodes.Add(new ReturnNode { Source = nodes[0].Source, Unit = nodes[0].Unit, Mnemonic = "RTS" });
        }
        nodes.Insert(rts, new LabelNode { Source = nodes[rts].Source, Unit = nodes[rts].Unit, Id = anyReturn });
        Optimiser.Relax(nodes, true, NewLabel, packed: true);
        GiveBack(nodes);
    }

    private static bool IsRts(Node n) => n is ReturnNode { Mnemonic: "RTS" };

    /// <summary>Cuts a method into chunks. A call that ends it, and a JMP to a method, are jumps.</summary>
    private void Cut(MethodInfo method)
    {
        var nodes = new List<Node> { new LabelNode { Source = method.Token, Unit = method.Unit, Id = entries[method] } };
        foreach (var n in method.Code!)
        {
            nodes.Add(AsJump(n) ?? n);
            if (!n.IsTerminator) continue;
            chunks.Add(new Chunk { Nodes = nodes });
            nodes = new List<Node>();
        }
        if (nodes.Count > 0) throw new InvalidOperationException($"{method.FullName} runs off its end");
    }

    private JumpNode? AsJump(Node n)
    {
        MethodInfo? to = n switch
        {
            CallNode { Tail: true } c => c.Method,
            InstructionNode { Mnemonic: "JMP", Mode: Mode.Absolute, Operand: NameExpr name } => context.ResolverFor(n.Unit).FindMethod(name.Start),
            _ => null,
        };
        return to != null && entries.TryGetValue(to, out int id) ? new JumpNode { Source = n.Source, Unit = n.Unit, Target = id, Inlined = n.Inlined } : null;
    }

    /// <summary>The label of an RTS, wherever one is: a branch to it takes any in reach.</summary>
    private int anyReturn;

    /// <summary>
    /// Makes every branch to an RTS one to <see cref="anyReturn"/>, and Bxx L; RTS into B!xx anyReturn;
    /// JMP L.
    /// </summary>
    private void MergeReturns()
    {
        anyReturn = NewLabel();
        var at = new HashSet<int> { anyReturn };
        foreach (var c in chunks)
        {
            if (!IsRts(c.Nodes[^1])) continue;
            for (int i = c.Nodes.Count - 2; i >= 0 && c.Nodes[i] is LabelNode l; i--) at.Add(l.Id);
        }
        foreach (var c in chunks)
        {
            foreach (var b in c.Nodes.OfType<BranchNode>()) if (at.Contains(b.Target)) b.Target = anyReturn;
            if (c.Nodes.Count < 2 || !IsRts(c.Nodes[^1]) || c.Nodes[^2] is not BranchNode last || last.Target == anyReturn) continue;
            var r = c.Nodes[^1];
            c.Nodes[^1] = new JumpNode { Source = r.Source, Unit = r.Unit, Target = last.Target, Inlined = r.Inlined };
            last.Mnemonic = Opcodes.Invert(last.Mnemonic);
            last.Target = anyReturn;
        }
        var starts = entries.Values.ToHashSet();
        chunks.RemoveAll(c => IsRts(c.Nodes[^1]) && c.Nodes.SkipLast(1).All(n => n is LabelNode l && !starts.Contains(l.Id)));
    }

    // ---- Code that ends the same way ------------------------------------------------------------

    /// <summary>The end of some code: before Nodes[End], a jump or return, or a label that is run into.</summary>
    private readonly record struct Tail(Chunk Chunk, int End);

    private void ShareTails()
    {
        while (true)
        {
            var place = Places();
            var tails = new Dictionary<string, List<Tail>>();
            void Add(string key, Tail t)
            {
                if (!tails.TryGetValue(key, out var list)) tails[key] = list = new List<Tail>();
                list.Add(t);
            }
            foreach (var c in chunks)
            {
                for (int i = 0; i < c.Nodes.Count; i++)
                {
                    if (i > 0 && c.Nodes[i] is LabelNode l && c.Nodes[i - 1] is not LabelNode) Add("J" + place[l.Id], new Tail(c, i));
                }
                var last = c.Nodes[^1];
                Add(last is JumpNode j ? "J" + place[j.Target] : "X" + Key(last), new Tail(c, c.Nodes.Count - 1));
            }
            int best = 0;
            Tail from = default, to = default;
            int length = 0;
            foreach (var list in tails.Values)
            {
                foreach (var a in list)
                {
                    if (a.Chunk.Nodes[a.End] is LabelNode) continue;            // only a chunk's end can go
                    foreach (var b in list)
                    {
                        if (a.Chunk == b.Chunk) continue;
                        int size = Common(a, b, place, out int count);
                        if (size == 0) continue;
                        int last = a.Chunk.Nodes[a.End].Size;
                        bool whole = Before(a.Chunk, a.End, count) == 0;
                        if (whole && a.Chunk == chunks[0]) continue;            // the program starts there
                        int gain = size + last - (whole ? 0 : 2);
                        if (gain > best) { best = gain; from = a; to = b; length = count; }
                    }
                }
            }
            if (length == 0) return;
            Share(from, to, length);
        }
    }

    /// <summary>One number for all the labels at each place.</summary>
    private Dictionary<int, int> Places()
    {
        var place = new Dictionary<int, int> { [anyReturn] = anyReturn };
        foreach (var c in chunks)
        {
            int at = -1;
            foreach (var n in c.Nodes)
            {
                if (n is LabelNode l) { if (at < 0) at = l.Id; place[l.Id] = at; }
                else at = -1;
            }
        }
        return place;
    }

    /// <summary>The bytes, and the instructions, that are the same before both ends.</summary>
    private int Common(Tail a, Tail b, Dictionary<int, int> place, out int count)
    {
        int size = 0;
        count = 0;
        int i = a.End - 1, k = b.End - 1;
        while (true)
        {
            while (i >= 0 && a.Chunk.Nodes[i] is LabelNode) i--;
            while (k >= 0 && b.Chunk.Nodes[k] is LabelNode) k--;
            if (i < 0 || k < 0) break;
            var x = a.Chunk.Nodes[i];
            var y = b.Chunk.Nodes[k];
            if (!Same(x, y, place)) break;
            size += x.Size;
            count++;
            i--;
            k--;
        }
        return size;
    }

    private bool Same(Node x, Node y, Dictionary<int, int> place)
    {
        if (x is BranchNode p) return y is BranchNode q && place[p.Target] == place[q.Target] && Key(p) == Key(q);
        return x.GetType() == y.GetType() && Key(x) == Key(y);
    }

    /// <summary>The index of the first of the <paramref name="count"/> instructions before <paramref name="end"/>, and of its labels.</summary>
    private static int Before(Chunk c, int end, int count)
    {
        int i = end;
        while (count > 0)
        {
            i--;
            if (c.Nodes[i] is not LabelNode) count--;
        }
        while (i > 0 && c.Nodes[i - 1] is LabelNode) i--;
        return i;
    }

    /// <summary>The end of <paramref name="from"/> goes: it jumps to the same instructions in <paramref name="to"/>.</summary>
    private void Share(Tail from, Tail to, int count)
    {
        int first = Before(from.Chunk, from.End, count);
        // the labels in it go to the same places in the other
        var moved = new List<(int Left, LabelNode Label)>();
        int left = count;
        for (int i = first; i < from.End; i++)
        {
            if (from.Chunk.Nodes[i] is LabelNode l) moved.Add((left, l));
            else left--;
        }
        var source = from.Chunk.Nodes[^1];
        var start = new LabelNode { Source = source.Source, Unit = source.Unit, Id = NewLabel() };
        moved.Add((count, start));
        for (int i = from.End; i < from.Chunk.Nodes.Count; i++)
            if (from.Chunk.Nodes[i] is LabelNode l) moved.Add((0, l));
        var other = to.Chunk.Nodes;
        var last = other[to.End];
        foreach (var (instructions, label) in moved)
        {
            int at = Before(to.Chunk, other.IndexOf(last), instructions);
            while (other[at] is LabelNode) at++;            // after a method's own: its code starts there
            other.Insert(at, label);
        }
        from.Chunk.Nodes.RemoveRange(first, from.Chunk.Nodes.Count - first);
        if (first == 0) { chunks.Remove(from.Chunk); return; }
        from.Chunk.Nodes.Add(new JumpNode { Source = source.Source, Unit = source.Unit, Target = start.Id, Inlined = source.Inlined });
    }

    private string Key(Node n)
    {
        if (keys.TryGetValue(n, out var key)) return key;
        return keys[n] = n switch
        {
            InstructionNode i => i.Mnemonic + (int)i.Mode + (i.Operand == null ? "" : Value(i.Operand, i.Unit)),
            BranchNode b => b.Mnemonic + (b.ZeroPage == null ? "" : Value(b.ZeroPage, b.Unit)),
            CallNode c => (c.Tail ? "JMP " : "JSR ") + c.Method.FullName,
            ReturnNode r => r.Mnemonic,
            _ => "",
        };
    }

    private string Value(Expr e, UnitInfo unit)
    {
        try { return e.Evaluate(context.ResolverFor(unit)).ToString(); }
        catch (DeferredValueException) { return unit.Name + ":" + Text(e); }
    }

    private string Text(Expr e) => e switch
    {
        NumberExpr n => n.Value.ToString(),
        NameExpr n => n.Start.Text,
        UnaryExpr u => u.Op + "(" + Text(u.Operand) + ")",
        BinaryExpr b => "(" + Text(b.Left) + b.Op + Text(b.Right) + ")",
        _ => "?" + others++,                    // like no other
    };

    private int others;

    /// <summary>
    /// True if the code at a label sets the flags N, Z and V before it looks at them, so that a BIT may stand
    /// before a jump to it. For V it looks no further than the first call or branch.
    /// </summary>
    private bool FlagsUnused(int label)
    {
        foreach (var c in chunks)
        {
            int at = c.Nodes.FindIndex(n => n is LabelNode l && l.Id == label);
            if (at < 0) continue;
            bool set = false;                   // N and Z are
            for (int i = at; i < c.Nodes.Count; i++)
            {
                switch (c.Nodes[i])
                {
                    case LabelNode: continue;
                    case InstructionNode { Mnemonic: "PHP" }: return false;
                    case InstructionNode { Mnemonic: "ADC" or "SBC" or "CLV" }: return true;
                    case InstructionNode { Mnemonic: "LDA" or "LDX" or "LDY" or "TXA" or "TYA" or "TAX" or "TAY" or "PLA" or "PLX" or "PLY" }: set = true; continue;
                    case InstructionNode: continue;
                    case BranchNode { Mnemonic: "BVC" or "BVS" }: return false;
                    default: return set;
                }
            }
        }
        return false;
    }

    // ---- The result ------------------------------------------------------------------------------

    /// <summary>The code back to the methods: to each what follows its start, up to the next one's.</summary>
    private void GiveBack(List<Node> nodes)
    {
        var starts = entries.ToDictionary(e => e.Value, e => e.Key);
        var packed = methods.ToHashSet();
        var rest = context.Used.Where(m => !packed.Contains(m)).ToList();
        var order = new List<MethodInfo>();
        foreach (var n in nodes)
        {
            if (n is LabelNode l && starts.TryGetValue(l.Id, out var m))
            {
                m.Code = new List<Node>();
                order.Add(m);
            }
            order[^1].Code!.Add(n);
        }
        context.Used.Clear();
        context.Used.AddRange(order);
        context.Used.AddRange(rest);
        foreach (var m in rest) Optimiser.Relax(m.Code!, true, m.NoOptimise ? null : NewLabel);
    }
}

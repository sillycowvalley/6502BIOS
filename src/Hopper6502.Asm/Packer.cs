namespace Hopper6502.Asm;

/// <summary>
/// <c>SMALLCODE</c>: optimisations on a program's code as one piece. A method that ends by calling another
/// is placed before it and runs on into it, calls that end a method become short jumps where they
/// reach, and code that ends the same way in several places is kept once.
/// The code is cut into chunks, each ending where execution cannot go on (RTS, a jump), which may
/// be placed in any order; the order is looked for that gives the smallest program.
/// </summary>
internal sealed class Packer
{
    /// <summary>Code that ends with a jump or a return, so what follows it does not matter.</summary>
    private sealed class Chunk
    {
        public required List<Node> Nodes { get; init; }
    }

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

    public static int Evals = int.TryParse(Environment.GetEnvironmentVariable("PACK_EVALS"), out int e) ? e : 20000;
    public static int MinGain = int.TryParse(Environment.GetEnvironmentVariable("PACK_MIN"), out int e) ? e : 1;
    public static Action<string>? Log;

    /// <summary>Packs the program's methods, if it can be: they stay as they are if not.</summary>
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
        Log?.Invoke($"methods {methods.Count}, chunks {chunks.Count}, size {Total()}");
        ShareTails();
        Log?.Invoke($"after sharing tails: chunks {chunks.Count}, size {Total()}");
        var order = new Layout(chunks).Best(Evals);
        var nodes = order.SelectMany(c => c).ToList();
        Optimiser.Relax(nodes, true, NewLabel, true);
        Log?.Invoke($"final {nodes.Sum(n => n.Size)}");
        GiveBack(nodes);
    }

    private int Total() => chunks.Sum(c => c.Nodes.Sum(n => n.Size));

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
            int best = MinGain - 1;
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
        var place = new Dictionary<int, int>();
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

    private static string Text(Expr e) => e switch
    {
        NumberExpr n => n.Value.ToString(),
        NameExpr n => n.Start.Text,
        UnaryExpr u => u.Op + "(" + Text(u.Operand) + ")",
        BinaryExpr b => "(" + Text(b.Left) + b.Op + Text(b.Right) + ")",
        _ => throw new InvalidOperationException(),
    };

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

    /// <summary>Looks for the order of the chunks that gives the smallest program.</summary>
    private sealed class Layout
    {
        private enum Kind { Jump, Branch }

        private sealed class Item
        {
            public Kind Kind;
            public int Before;          // the bytes since the item before it in the chunk
            public int Short;           // its size as it is written when it reaches
            public int Target;          // label
        }

        private readonly List<Chunk> chunks;
        private readonly Item[][] items;
        private readonly int[] tailBytes;
        private readonly (int Label, int Item, int Offset)[][] labels;
        private readonly int[] startOf;             // label -> the chunk it starts, or -1
        private readonly int[] endJump;             // chunk -> the label its last jump goes to, or -1
        private readonly int[] endBranch;           // chunk -> the label the branch just before that goes to, or -1
        private readonly int[] first;               // chunk -> its first item's number in all
        private readonly int count;
        private readonly int[] labelAddress;
        private readonly int[] itemAddress;
        private readonly bool[] isLong;
        private readonly int[] itemTarget;
        private readonly Kind[] itemKind;
        private readonly int[] itemShort;
        private readonly bool[] gone;
        private readonly int[][] sameTarget;
        private readonly Dictionary<int, int> number = new();
        private readonly int labelCount;
        private readonly int[] fixedTotal;

        public Layout(List<Chunk> chunks)
        {
            this.chunks = chunks;
            int n = chunks.Count;
            foreach (var c in chunks)
            {
                int at = -1;
                foreach (var node in c.Nodes)
                {
                    if (node is LabelNode l) { if (at < 0) at = labelCount++; number[l.Id] = at; }
                    else at = -1;
                }
            }
            items = new Item[n][];
            labels = new (int, int, int)[n][];
            tailBytes = new int[n];
            fixedTotal = new int[n];
            startOf = Enumerable.Repeat(-1, labelCount).ToArray();
            endJump = Enumerable.Repeat(-1, n).ToArray();
            endBranch = Enumerable.Repeat(-1, n).ToArray();
            first = new int[n];
            for (int c = 0; c < n; c++)
            {
                first[c] = count;
                var list = new List<Item>();
                var marks = new List<(int, int, int)>();
                int since = 0, known = -1;
                var nodes = chunks[c].Nodes;
                for (int i = 0; i < nodes.Count; i++)
                {
                    switch (nodes[i])
                    {
                        case LabelNode l:
                            int id = number[l.Id];
                            if (id != known) { marks.Add((id, list.Count, since)); known = id; }
                            if (list.Count == 0 && since == 0) startOf[id] = c;
                            break;
                        case JumpNode j:
                            list.Add(new Item { Kind = Kind.Jump, Before = since, Short = 2, Target = number[j.Target] });
                            since = 0;
                            endJump[c] = number[j.Target];
                            if (i > 0 && nodes[i - 1] is BranchNode b0) endBranch[c] = number[b0.Target];
                            break;
                        case BranchNode b:
                            list.Add(new Item { Kind = Kind.Branch, Before = since, Short = b.ShortSize, Target = number[b.Target] });
                            since = 0;
                            break;
                        default:
                            since += nodes[i].Size;
                            break;
                    }
                }
                tailBytes[c] = since;
                items[c] = list.ToArray();
                labels[c] = marks.ToArray();
                count += list.Count;
            }
            labelAddress = new int[labelCount];
            itemAddress = new int[count];
            isLong = new bool[count];
            gone = new bool[count];
            itemTarget = items.SelectMany(x => x).Select(x => x.Target).ToArray();
            itemKind = items.SelectMany(x => x).Select(x => x.Kind).ToArray();
            itemShort = items.SelectMany(x => x).Select(x => x.Short).ToArray();
            var by = Enumerable.Range(0, count).GroupBy(i => itemTarget[i]).ToDictionary(g => g.Key, g => g.ToArray());
            sameTarget = Enumerable.Range(0, labelCount).Select(l => by.TryGetValue(l, out var a) ? a : Array.Empty<int>()).ToArray();
        }

        private readonly Dictionary<int, int> swapped = new();

        public int Size(int[] order)
        {
            Array.Clear(isLong);
            Array.Clear(gone);
            swapped.Clear();
            for (int k = 0; k < order.Length; k++)
            {
                int c = order[k];
                if (endJump[c] < 0) continue;
                int next = k + 1 < order.Length ? order[k + 1] : -1;
                if (next < 0) continue;
                int lastItem = first[c] + items[c].Length - 1;
                if (startOf[endJump[c]] == next) gone[lastItem] = true;
                else if (endBranch[c] >= 0 && startOf[endBranch[c]] == next)
                {
                    gone[lastItem] = true;
                    swapped[lastItem - 1] = endJump[c];
                }
            }
            while (true)
            {
                int address = 0;
                foreach (int c in order)
                {
                    var list = items[c];
                    var marks = labels[c];
                    int m = 0;
                    int f = first[c];
                    for (int i = 0; i <= list.Length; i++)
                    {
                        while (m < marks.Length && marks[m].Item == i) { labelAddress[marks[m].Label] = address + marks[m].Offset; m++; }
                        if (i == list.Length) { address += tailBytes[c]; break; }
                        address += list[i].Before;
                        int g = f + i;
                        itemAddress[g] = address;
                        if (!gone[g]) address += itemKind[g] == Kind.Jump ? (isLong[g] ? 3 : 2) : itemShort[g] + (isLong[g] ? 3 : 0);
                    }
                }
                bool changed = false;
                for (int g = 0; g < count; g++)
                {
                    if (gone[g] || isLong[g]) continue;
                    int from = itemAddress[g] + itemShort[g];
                    int target = itemTarget[g];
                    if (swapped.Count > 0 && swapped.TryGetValue(g, out int other)) target = other;
                    int d = labelAddress[target] - from;
                    if (d is >= -128 and <= 127) continue;
                    bool via = false;
                    foreach (int h in sameTarget[target])
                    {
                        if (h == g || gone[h]) continue;
                        int at;
                        if (itemKind[h] == Kind.Jump) at = itemAddress[h];
                        else if (isLong[h]) at = itemAddress[h] + itemShort[h];
                        else continue;
                        if (itemKind[h] == Kind.Jump && !isLong[h] && itemKind[g] == Kind.Jump) continue; // not round in circles
                        int e = at - from;
                        if (e is >= -128 and <= 127) { via = true; break; }
                    }
                    if (via) continue;
                    isLong[g] = true;
                    changed = true;
                }
                if (!changed) return address;
            }
        }

        /// <summary>The best order found: the first chunk stays first (the program starts there).</summary>
        public List<List<Node>> Best(int tries)
        {
            var order = Start();
            int size = Size(order);
            Log?.Invoke($"first order: {size}");
            uint seed = 1;
            int Random(int n) { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return (int)(seed % (uint)n); }
            var next = new int[order.Length];
            for (int t = 0; t < tries && order.Length > 3; t++)
            {
                int length = 1 + (Random(3) == 0 ? Random(12) : Random(3));
                int from = 1 + Random(order.Length - 1);
                if (from + length > order.Length) length = order.Length - from;
                int to;
                if (Random(2) == 0) to = 1 + Random(order.Length - length);
                else
                {
                    // after a chunk that ends with a jump to it, or before the one it jumps to
                    int c = order[from + length - 1];
                    int want = endJump[c] < 0 ? -1 : startOf[Random(3) == 0 && endBranch[c] >= 0 ? endBranch[c] : endJump[c]];
                    if (want <= 0) continue;
                    int at = Array.IndexOf(order, want);
                    if (at >= from && at < from + length) continue;
                    to = at > from ? at - length : at;
                    if (to < 1) continue;
                }
                if (to == from) continue;
                // take [from, from + length) out, and put it in at to
                int w = 0;
                for (int i = 0, k = 0; k <= order.Length; k++)
                {
                    if (w == to) { Array.Copy(order, from, next, w, length); w += length; }
                    if (i == from) i += length;
                    if (i >= order.Length) break;
                    next[w++] = order[i++];
                }
                int s = Size(next);
                if (s <= size)
                {
                    if (s < size) Log?.Invoke($"  try {t}: {s}");
                    size = s;
                    (order, next) = (next, order);
                }
            }
            Size(order);
            return order.Select((c, k) => Final(c, k + 1 < order.Length ? order[k + 1] : -1)).ToList();
        }

        /// <summary>The chunks as they came, each followed by the one it jumps to if that is still free.</summary>
        private int[] Start()
        {
            var order = new List<int>();
            var used = new bool[chunks.Count];
            for (int c = 0; c < chunks.Count; c++)
            {
                int k = c;
                while (k >= 0 && !used[k])
                {
                    used[k] = true;
                    order.Add(k);
                    int next = endJump[k] < 0 ? -1 : startOf[endJump[k]];
                    if ((next < 0 || used[next] || next == 0) && endBranch[k] >= 0) next = startOf[endBranch[k]];
                    k = next == 0 ? -1 : next;
                }
            }
            return order.ToArray();
        }

        /// <summary>A chunk's code, without the jump at its end if <paramref name="next"/> is where it goes.</summary>
        private List<Node> Final(int c, int next)
        {
            var nodes = new List<Node>(chunks[c].Nodes);
            if (endJump[c] < 0 || next < 0) return nodes;
            if (startOf[endJump[c]] == next) nodes.RemoveAt(nodes.Count - 1);
            else if (endBranch[c] >= 0 && startOf[endBranch[c]] == next)
            {
                var b = (BranchNode)nodes[^2];
                b.Mnemonic = Opcodes.Invert(b.Mnemonic);
                b.Target = ((JumpNode)nodes[^1]).Target;
                nodes.RemoveAt(nodes.Count - 1);
            }
            return nodes;
        }
    }
}

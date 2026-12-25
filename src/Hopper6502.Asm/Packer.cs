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

    public static int Evals = int.TryParse(Environment.GetEnvironmentVariable("PACK_EVALS"), out int e) ? e : 30000;
    public static int MinGain = int.TryParse(Environment.GetEnvironmentVariable("PACK_MIN"), out int e) ? e : 1;
    public static Action<string>? Log;
    public static int Heat = int.TryParse(Environment.GetEnvironmentVariable("PACK_HEAT"), out int e) ? e : 0;
    public static int Skip = int.TryParse(Environment.GetEnvironmentVariable("PACK_SKIP"), out int e) ? e : 1000;
    public static int Temp = int.TryParse(Environment.GetEnvironmentVariable("PACK_T"), out int e) ? e : 0;
    public static int Temp2 = int.TryParse(Environment.GetEnvironmentVariable("PACK_T2"), out int e) ? e : 0;
    public static string Mix = Environment.GetEnvironmentVariable("PACK_MIX") ?? "0056777";
    public static bool Free = true;
    public static uint Seed = uint.TryParse(Environment.GetEnvironmentVariable("PACK_SEED"), out uint e) ? e : 1;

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
        MergeReturns();
        Log?.Invoke($"methods {methods.Count}, chunks {chunks.Count}, size {Total()}");
        ShareTails();
        Log?.Invoke($"after sharing tails: chunks {chunks.Count}, size {Total()}");
        if (Environment.GetEnvironmentVariable("PACK_REPEATS") != null) Repeats(); //TEMP
        var order = new Layout(chunks, anyReturn, FlagsUnused).Best(Evals);
        var nodes = order.SelectMany(c => c).ToList();
        int back = nodes.FindIndex(n => n is ReturnNode { Mnemonic: "RTS" });
        if (back < 0) { back = nodes.Count; nodes.Add(new ReturnNode { Source = nodes[0].Source, Unit = nodes[0].Unit, Mnemonic = "RTS" }); }
        nodes.Insert(back, new LabelNode { Source = nodes[back].Source, Unit = nodes[back].Unit, Id = anyReturn });
        Optimiser.Relax(nodes, true, NewLabel, true);
        Log?.Invoke($"final {nodes.Sum(n => n.Size)}: jumps {nodes.Count(n => n is JumpNode)}, long {nodes.Count(n => n is JumpNode { Long: true })}, branches {nodes.Count(n => n is BranchNode)}, long {nodes.Count(n => n is BranchNode { Long: true })}, returns {nodes.Count(n => n is ReturnNode)}");
        if (Environment.GetEnvironmentVariable("PACK_DUMP") is string dump) //TEMP
        {
            int ad = 0; var where = new Dictionary<int, int>(); foreach (var n in nodes) { if (n is LabelNode l) where[l.Id] = ad; if (n is BranchNode { Long: true, JumpLabel: int jl } b) where[jl] = ad + b.ShortSize; ad += n.Size; }
            var names = entries.ToDictionary(e => e.Value, e => e.Key.FullName);
            string At(int id) => $"{where[id]:X4}" + (nodes.OfType<LabelNode>().Where(l => where[l.Id] == where[id] && names.ContainsKey(l.Id)).Select(l => names[l.Id]).FirstOrDefault() is string nm ? " " + nm : "");
            var targets = nodes.Select(n => n is JumpNode j ? j.Target : n is BranchNode b ? b.Target : -1).ToHashSet();
            var o = new System.Text.StringBuilder(); ad = 0; string file = "";
            foreach (var n in nodes)
            {
                if (n is LabelNode l) { if (names.TryGetValue(l.Id, out var nm)) o.AppendLine($"---- {nm}"); else if (targets.Contains(l.Id) && !(o.ToString(Math.Max(0, o.Length - 8), Math.Min(8, o.Length)).Contains($"{ad:X4}:"))) o.AppendLine($"{ad:X4}:"); continue; }
                string f = n.Source.File.Path.Split('/')[^1].Replace(".asm", "") + ":" + n.Source.Line;
                string t = n switch { InstructionNode i => i.Mnemonic + (i.Operand == null ? "" : " " + (i.Mode == Mode.Immediate ? "#" : "") + Text(i.Operand).Replace("Basic.", "") + (i.Mode is Mode.Immediate or Mode.ZeroPage or Mode.Absolute ? "" : " " + i.Mode)), CallNode c => (c.Tail ? "JMP " : "JSR ") + c.Method.FullName, JumpNode j => (j.Long ? "JMP " : "BRA ") + At(j.Target), BranchNode b => b.Mnemonic + (b.Long ? "*" : "") + " " + (b.ZeroPage == null ? "" : Text(b.ZeroPage).Replace("Basic.", "") + ", ") + At(b.Target), ReturnNode r => r.Mnemonic, SkipNode => ".BIT", _ => "?" };
                o.AppendLine($"  {ad:X4} {t}" + (f != file ? "    ; " + f : "")); file = f;
                ad += n.Size;
            }
            File.WriteAllText(dump, o.ToString());
        }
        GiveBack(nodes);
    }

    private void Repeats() //TEMP
    {
        var seen = new Dictionary<string, List<(Chunk, int, string)>>();
        foreach (var c in chunks)
            for (int i = 0; i < c.Nodes.Count; i++)
            {
                string k = ""; int size = 0;
                for (int j = i; j < c.Nodes.Count && j < i + 12; j++)
                {
                    var n = c.Nodes[j];
                    if (n is not (InstructionNode or CallNode) || n.IsTerminator) break;
                    if (n is InstructionNode { Mnemonic: "PHA" or "PLA" or "PHX" or "PLX" or "PHY" or "PLY" or "TSX" or "TXS" or "PHP" or "PLP" }) break;
                    k += Text2(n) + "; "; size += n.Size;
                    if (!seen.TryGetValue(size + "|" + k, out var l)) seen[size + "|" + k] = l = new();
                    l.Add((c, i, c.Nodes[i].Source.File.Path.Split('/')[^1] + ":" + c.Nodes[i].Source.Line));
                }
            }
        foreach (var (k, l) in seen.Select(x => (x.Key, x.Value)).Select(x => (x, int.Parse(x.Key.Split('|')[0]))).Select(x => (x.x.Key, x.x.Value, Save: x.x.Value.Count * (x.Item2 - 3) - x.Item2 - 1)).Where(x => x.Save >= 1).OrderByDescending(x => x.Save).Take(60).Select(x => (x.Save + " " + x.Key, x.Value)))
            Console.WriteLine(k + "   " + string.Join(" ", l.Select(x => x.Item3)));
    }
    private string Text2(Node n) => n is InstructionNode i ? i.Mnemonic + (i.Operand == null ? "" : " " + (i.Mode == Mode.Immediate ? "#" : "") + Text(i.Operand).Replace("Basic.", "") + (i.Mode.ToString().Contains("Index") || i.Mode.ToString().EndsWith("X") || i.Mode.ToString().EndsWith("Y") ? "," + i.Mode : "")) : n is CallNode cn ? cn.Method.FullName + "()" : "?";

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
            if (c.Nodes[^1] is not ReturnNode { Mnemonic: "RTS" }) continue;
            for (int i = c.Nodes.Count - 2; i >= 0 && c.Nodes[i] is LabelNode l; i--) at.Add(l.Id);
        }
        foreach (var c in chunks)
        {
            foreach (var b in c.Nodes.OfType<BranchNode>()) if (at.Contains(b.Target)) b.Target = anyReturn;
            if (c.Nodes.Count < 2 || c.Nodes[^1] is not ReturnNode { Mnemonic: "RTS" } r || c.Nodes[^2] is not BranchNode last || last.Target == anyReturn) continue;
            c.Nodes[^1] = new JumpNode { Source = r.Source, Unit = r.Unit, Target = last.Target, Inlined = r.Inlined };
            last.Mnemonic = Opcodes.Invert(last.Mnemonic);
            last.Target = anyReturn;
        }
        var starts = entries.Values.ToHashSet();
        chunks.RemoveAll(c => c.Nodes[^1] is ReturnNode { Mnemonic: "RTS" } && c.Nodes.SkipLast(1).All(n => n is LabelNode l && !starts.Contains(l.Id)));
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

    /// <summary>
    /// True if the code at a label sets N and Z before it looks at them, so that a BIT may stand
    /// before a jump to it. (V is not kept across a jump by any code.)
    /// </summary>
    private bool FlagsUnused(int label)
    {
        foreach (var c in chunks)
        {
            int at = c.Nodes.FindIndex(n => n is LabelNode l && l.Id == label);
            if (at < 0) continue;
            for (int i = at; i < c.Nodes.Count; i++)
            {
                switch (c.Nodes[i])
                {
                    case LabelNode: continue;
                    case InstructionNode { Mnemonic: "LDA" or "LDX" or "LDY" or "TXA" or "TYA" or "TAX" or "TAY" or "PLA" or "PLX" or "PLY" }: return true;
                    case InstructionNode { Mnemonic: "PHA" or "PHX" or "PHY" or "STA" or "STX" or "STY" or "STZ" }: continue;
                    default: return false;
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
        private readonly bool[] settled;
        private readonly int[] itemSize;
        private readonly int[] target2;             // the items' targets, in this order
        private readonly int[] itemBefore;
        private readonly int[] firstMark, markLabel, markItem, markOffset;
        private readonly int[] stub;          // chunk -> for a load and a jump: what the two have to share with the next
        private readonly int[] stubs;
        private readonly int[] returns;             // the chunks that end with RTS
        private readonly int[] endAddress;

        public Layout(List<Chunk> chunks, int anyReturn, Func<int, bool> flagsUnused)
        {
            this.chunks = chunks;
            number[anyReturn] = labelCount++;       // (0)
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
            first = new int[n + 1];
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
            stub = new int[n];
            var kinds = new Dictionary<string, int>();
            endAddress = new int[n];
            for (int c = 0; c < n; c++)
            {
                var code = chunks[c].Nodes.Where(x => x is not LabelNode).ToList();
                if (code is [InstructionNode { Mode: Mode.Immediate, Mnemonic: "LDA" or "LDX" or "LDY" } load, JumpNode to] && flagsUnused(to.Target))
                {
                    string key = load.Mnemonic + number[to.Target];
                    if (!kinds.TryGetValue(key, out int kind)) kinds[key] = kind = kinds.Count + 1;
                    stub[c] = kind;
                }
            }
            returns = Enumerable.Range(0, n).Where(c => chunks[c].Nodes[^1] is ReturnNode { Mnemonic: "RTS" }).ToArray();
            stubs = Enumerable.Range(0, n).Where(c => stub[c] != 0).ToArray();
            settled = new bool[count];
            itemSize = new int[count];
            target2 = new int[count];
            itemBefore = items.SelectMany(x => x).Select(x => x.Before).ToArray();
            first[n] = count;
            var allMarks = labels.SelectMany((l, c) => l.Select(m => (m.Label, Item: first[c] + m.Item, m.Offset))).ToList();
            markLabel = allMarks.Select(m => m.Label).ToArray();
            markItem = allMarks.Select(m => m.Item).ToArray();
            markOffset = allMarks.Select(m => m.Offset).ToArray();
            firstMark = new int[n + 1];
            for (int c = 0; c < n; c++) firstMark[c + 1] = firstMark[c] + labels[c].Length;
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

        private void Gone(int item, int size)
        {
            gone[item] = settled[item] = true;
            itemSize[item] = size;
        }

        /// <summary>The size of the chunks in this order, or some size over <paramref name="limit"/> if it is over that.</summary>
        public int Size(int[] order, int limit = int.MaxValue)
        {
            Array.Clear(isLong);
            Array.Clear(gone);
            Array.Clear(settled);
            itemShort.CopyTo(itemSize, 0);
            itemTarget.CopyTo(target2, 0);
            for (int k = 0; k < order.Length; k++)
            {
                int c = order[k];
                if (endJump[c] < 0) continue;
                int next = k + 1 < order.Length ? order[k + 1] : -1;
                if (next < 0) continue;
                int lastItem = first[c] + items[c].Length - 1;
                if (startOf[endJump[c]] == next) Gone(lastItem, 0);
                else if (stub[c] != 0 && stub[c] == stub[next]) Gone(lastItem, 1);
                else if (endBranch[c] >= 0 && startOf[endBranch[c]] == next)
                {
                    Gone(lastItem, 0);
                    target2[lastItem - 1] = endJump[c];
                }
            }
            while (true)
            {
                int address = 0;
                foreach (int c in order)
                {
                    int m = firstMark[c], marksEnd = firstMark[c + 1];
                    int g = first[c], itemsEnd = first[c + 1];
                    for (; g < itemsEnd; g++)
                    {
                        while (m < marksEnd && markItem[m] == g) { labelAddress[markLabel[m]] = address + markOffset[m]; m++; }
                        address += itemBefore[g];
                        itemAddress[g] = address;
                        address += itemSize[g];
                    }
                    for (; m < marksEnd; m++) labelAddress[markLabel[m]] = address + markOffset[m];
                    address += tailBytes[c];
                    endAddress[c] = address;
                }
                int size = address;
                for (int g = 0; g < count; g++)
                {
                    if (settled[g]) continue;
                    int from = itemAddress[g] + itemShort[g];
                    int target = target2[g];
                    if (target != 0 && Reaches(from, labelAddress[target])) continue;
                    if (Another(g, target, from)) continue;
                    settled[g] = isLong[g] = true;
                    int more = itemKind[g] == Kind.Jump ? 1 : target == 0 ? 1 : 3;
                    itemSize[g] += more;
                    size += more;
                }
                if (size == address || size > limit) return size;
            }
        }

        private static bool Reaches(int from, int to) => (uint)(to - from + 128) < 256;

        /// <summary>True if something in reach goes to the same place: a jump, a long branch's, or for an RTS another one.</summary>
        private bool Another(int g, int target, int from)
        {
            foreach (int h in sameTarget[target])
            {
                if (h == g || gone[h]) continue;
                int at = itemAddress[h];
                if (itemKind[h] == Kind.Branch)
                {
                    if (!isLong[h]) continue;
                    at += itemShort[h];
                }
                else if (!isLong[h] && itemKind[g] == Kind.Jump && !Reaches(at + 2, labelAddress[target])) continue;    // not round in circles
                if (Reaches(from, at)) return true;
            }
            if (target == 0)
            {
                foreach (int c in returns) if (Reaches(from, endAddress[c] - 1)) return true;
            }
            return false;
        }

        /// <summary>The best order found: the first chunk stays first (the program starts there).</summary>
        public List<List<Node>> Best(int tries)
        {
            var order = Start();
            int size = Size(order);
            Log?.Invoke($"first order: {size}");
            uint seed = Seed;
            int Random(int n) { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return (int)(seed % (uint)n); }
            var next = new int[order.Length];
            var position = new int[order.Length];
            var chunkOf = new int[count];
            for (int c = 0; c < items.Length; c++) for (int i = 0; i < items[c].Length; i++) chunkOf[first[c] + i] = c;
            var labelChunk = new int[labelCount];
            for (int c = 0; c < labels.Length; c++) foreach (var (l, _, _) in labels[c]) labelChunk[l] = c;
            var costly = new List<int>();
            void Accepted()
            {
                for (int i = 0; i < order.Length; i++) position[order[i]] = i;
                costly.Clear();
                for (int g = 0; g < count; g++) if (isLong[g] && !gone[g]) costly.Add(g);
            }
            Accepted();
            var best = (int[])order.Clone(); int bestSize = size;
            var stat = new (int n, int better, int gain, int same)[8];
            for (int t = 0; t < tries && order.Length > 3; t++)
            {
                int from, end, to;      // [from, end) goes before to
                int kind = Mix[Random(Mix.Length)] - 48;
                if (kind < 5 && costly.Count > 0)
                {
                    // bring something that does not reach what it jumps to near it, or the other way round
                    int g = costly[Random(costly.Count)];
                    int a = position[chunkOf[g]], b = position[labelChunk[itemTarget[g]]];
                    if (Random(2) == 0) (a, b) = (b, a);
                    from = a;
                    end = a + 1;
                    if (Random(8) != 0)
                    {
                        while (from > 0 && Joined(order[from - 1], order[from]) == 1) from--;
                        while (end < order.Length && Joined(order[end - 1], order[end]) == 1) end++;
                    }
                    to = b + Random(17) - 8;
                    int step = Random(2) * 2 - 1;
                    while (to > 0 && to < order.Length && Joined(order[to - 1], order[to]) == 1) to += step;
                }
                else
                {
                    from = 1 + Random(order.Length - 1);
                    end = Math.Min(order.Length, from + 1 + (Random(3) == 0 ? Random(12) : Random(3)));
                    if (kind == 6 && stubs.Length > 1)
                    {
                        from = position[stubs[Random(stubs.Length)]];
                        end = from + 1;
                        to = position[stubs[Random(stubs.Length)]] + Random(2);
                    }
                    else if (kind == 5) to = 1 + Random(order.Length);
                    else
                    {
                        int c = order[end - 1];
                        int want = endJump[c] < 0 ? -1 : startOf[Random(3) == 0 && endBranch[c] >= 0 ? endBranch[c] : endJump[c]];
                        if (want < 0) continue;
                        to = position[want];
                    }
                }
                if (from < 1 || to < 1 || to > order.Length || (to >= from && to <= end)) continue;
                int At(int i) => i >= order.Length ? -1 : order[i];
                int parts = Joined(order[from - 1], order[from]) + Joined(order[end - 1], At(end)) + Joined(order[to - 1], At(to));
                int joins = Joined(order[from - 1], At(end)) + Joined(order[to - 1], order[from]) + Joined(order[end - 1], At(to));
                if (joins < parts && Random(Skip) != 0) continue;
                int length = end - from;
                if (to < from)
                {
                    Array.Copy(order, 0, next, 0, to);
                    Array.Copy(order, from, next, to, length);
                    Array.Copy(order, to, next, to + length, from - to);
                    Array.Copy(order, end, next, end, order.Length - end);
                }
                else
                {
                    Array.Copy(order, 0, next, 0, from);
                    Array.Copy(order, end, next, from, to - end);
                    Array.Copy(order, from, next, from + to - end, length);
                    Array.Copy(order, to, next, to, order.Length - to);
                }
                int allow = Temp > 0 && Random(Temp) == 0 ? 1 + (Temp2 > 0 ? Random(Temp2) : 0) : 0;
                if (t > tries * 7 / 8) allow = 0;
                int s = Size(next, size + allow);
                evaluated++;
                stat[kind].n++; if (s < size) { stat[kind].better++; stat[kind].gain += size - s; } else if (s == size) stat[kind].same++;
                if (s <= size + allow)
                {
                    size = s;
                    (order, next) = (next, order);
                    Accepted();
                    if (size < bestSize) { bestSize = size; order.CopyTo(best, 0); }
                }
            }
            order = best;
            foreach (var x in stat) Log?.Invoke($"kind {x}");
            Size(order); Log?.Invoke($"evaluated {evaluated}: {size}  long jumps {Enumerable.Range(0,count).Count(g=>isLong[g]&&!gone[g]&&itemKind[g]==Kind.Jump)} branches {Enumerable.Range(0,count).Count(g=>isLong[g]&&itemKind[g]==Kind.Branch)} jumps {Enumerable.Range(0,count).Count(g=>!gone[g]&&itemKind[g]==Kind.Jump)}");
            return order.Select((c, k) => Final(c, k + 1 < order.Length ? order[k + 1] : -1)).ToList();
        }
        private int evaluated;

        /// <summary>1 if chunk <paramref name="a"/> runs on into <paramref name="b"/> when it is just before it.</summary>
        private int Joined(int a, int b) =>
            b >= 0 && endJump[a] >= 0 && ((stub[a] != 0 && stub[a] == stub[b]) || startOf[endJump[a]] == b || (endBranch[a] >= 0 && startOf[endBranch[a]] == b)) ? 1 : 0;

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
            else if (stub[c] != 0 && stub[c] == stub[next])
            {
                var jump = nodes[^1];
                nodes[^1] = new SkipNode { Source = jump.Source, Unit = jump.Unit, Inlined = jump.Inlined };
            }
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

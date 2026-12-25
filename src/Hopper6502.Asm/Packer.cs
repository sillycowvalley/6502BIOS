namespace Hopper6502.Asm;

/// <summary>
/// <c>SMALLCODE</c>: makes a program's code small as one piece, in place of the limits each method has by itself.
/// <list type="bullet">
/// <item>The code is cut into chunks, each ending where execution cannot go on (a jump or RTS), which may
/// stand in any order. A method that ends by calling another, or two pieces of one method, need no
/// jump between them when the one is placed before the other.</item>
/// <item>Code that ends the same way in several places is kept once (<see cref="ShareTails"/>); so are the same instructions in another
/// order, where the order does not matter (<see cref="ShareMoved"/>), and what is the same in the middle, as a method
/// of its own (<see cref="ShareRuns"/>).</item>
/// <item>A branch to an RTS takes any RTS in reach, whichever method it is in.</item>
/// <item>LDX #a; JMP L and LDX #b; JMP L, one after the other, share the jump: the opcode of BIT abs between
/// them skips the second load (<see cref="SkipNode"/>).</item>
/// <item>An instruction whose work is not used, or has been done, goes (<see cref="SpareCode"/>).</item>
/// <item><see cref="ChunkLayout"/> looks for the order that gives the smallest program.</item>
/// </list>
/// With <c>CPU_6502</c> it also writes the 65C02's instructions as the 6502's (<see cref="Spelled"/>), and a jump as a branch where a
/// flag is known (<see cref="FindAlways"/>).
/// The code does the same work, but a method is no longer in one place: what
/// the assembler reports as a method is the code from its start to the next method's.
/// </summary>
internal sealed class Packer
{
    /// <summary>How long to look for the best order: a few seconds for 5K. A tenth of it finds a program some 15 bytes larger.</summary>
    private const int Tries = 600_000;

    private readonly CompileContext context;
    private readonly List<MethodInfo> methods;
    private readonly Dictionary<MethodInfo, int> entries = new();
    private readonly List<Chunk> chunks = new();
    private readonly Dictionary<Node, string> keys = new();

    private readonly List<MethodInfo> starts;

    private Packer(CompileContext context, List<MethodInfo> methods, List<MethodInfo> starts)
    {
        this.context = context;
        this.methods = methods;
        this.starts = starts;
    }

    /// <summary>
    /// Packs the program, and returns true; or false, with the methods as they were, if it cannot be: for an NMOS
    /// 6502 (no BRA), or with reserved areas or overlays. <c>noopt</c> methods, and those with named labels or
    /// jump tables, stay in one piece after the others; so do those that the program writes to.
    /// </summary>
    /// <param name="context">The program.</param>
    /// <param name="messages">Gets what is wrong.</param>
    /// <param name="starts">Where execution comes from outside: Hopper() first, then the interrupt handlers and what the program exports.</param>
    public static bool Pack(CompileContext context, List<AsmMessage> messages, List<MethodInfo> starts)
    {
        if (context.Cpu == CpuKind.Nmos6502 || context.Model.Reserved.Count > 0 || context.Model.LastOverlay > 0) return false;
        var changed = context.Used.SelectMany(m => m.Code!).OfType<InstructionNode>().Where(i => i.Operand != null && ProgramFlow.Writes(i.Mnemonic, i.Mode))
            .SelectMany(i => Methods(context, i.Operand!, i.Unit)).ToHashSet();
        bool Movable(MethodInfo m) => !m.NoOptimise && !changed.Contains(m) && !m.Code!.Any(n => n is SwitchTableNode or LabelNode { Name: not null }
            or InstructionNode { Mode: Mode.Relative or Mode.ZeroPageRelative });
        if (context.Used.Count == 0 || !Movable(context.Used[0])) return false;
        foreach (var e in new Packer(context, context.Used.Where(Movable).ToList(), starts).Run()) Assembler.Report(messages, e);
        return true;
    }

    /// <summary>The methods an expression names, in constants too.</summary>
    private static IEnumerable<MethodInfo> Methods(CompileContext context, Expr e, UnitInfo unit)
    {
        foreach (var name in ProgramFlow.Names(e))
        {
            switch (context.ResolverFor(unit).Lookup(name))
            {
                case MethodInfo m: yield return m; break;
                case ConstInfo { Value: Expr value } c: foreach (var m in Methods(context, value, c.Unit)) yield return m; break;
            }
        }
    }

    private int NewLabel() => context.NextLabelId++;

    /// <summary>Packs, and returns what is wrong.</summary>
    private List<AsmException> Run()
    {
        foreach (var m in methods) entries[m] = NewLabel();
        foreach (var m in methods) Cut(m);
        anyReturn = NewLabel();
        MergeReturns();
        var around = new Surroundings { Callers = Outside(), Written = Written(), Decimal = context.Used.SelectMany(m => m.Code!).Any(n => n is InstructionNode { Mnemonic: "SED" }) };
        if (context.SpellFor6502)
        {
            var spelled = new Spelled(context, chunks, entries, anyReturn, around);
            spelled.Write();
            if (spelled.Errors.Count > 0) return spelled.Errors;
            JumpByReturn();
        }
        SpareCode spare = new(context, chunks, entries, anyReturn, around, NewLabel);
        spare.Remove();                         // (before a push is shared with one that is needed)
        do
        {
            MergeReturns();
            ShareTails();
        }
        while (spare.Remove());
        while (ShareMoved(around)) ShareTails();
        ShareRuns(around);
        if (context.SpellFor6502) FindAlways(around);
        var nodes = new ChunkLayout(chunks, anyReturn, CanSkip(around), !context.SpellFor6502, FastJumps()).Best(Tries);
        int rts = nodes.FindIndex(IsRts);
        if (rts < 0)
        {
            rts = nodes.Count;
            nodes.Add(new ReturnNode { Source = nodes[0].Source, Unit = nodes[0].Unit, Mnemonic = "RTS" });
        }
        nodes.Insert(rts, new LabelNode { Source = nodes[rts].Source, Unit = nodes[rts].Unit, Id = anyReturn });
        Optimiser.Relax(nodes, !context.SpellFor6502, NewLabel, packed: true);
        if (CopyEnds(nodes)) Optimiser.Relax(nodes, !context.SpellFor6502, null, packed: true);
        if (OwnReturns(nodes)) Optimiser.Relax(nodes, !context.SpellFor6502, null, packed: true);
        GiveBack(nodes);
        return new List<AsmException>();
    }

    /// <summary>
    /// For the 6502, which has no BRA: the branch each jump can be, because a flag is known there. Only the carry, and the
    /// flag that the jump or branch itself uses, are noted: <see cref="CanSkip"/> sees to it that those are right.
    /// </summary>
    private void FindAlways(Surroundings around)
    {
        var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        flow.FindFacts();
        for (int i = 0; i < flow.Count; i++)
        {
            if (flow.Before(i) is not Facts f) continue;
            if (flow.Code[i] is JumpNode j)
            {
                j.Known = ProgramFlow.Flags(f);
                j.Always = JumpNode.OneOf(j.Known);
                j.Known &= JumpNode.Carry | j.Always;
            }
            else if (flow.Code[i] is BranchNode b)
            {
                var taken = f.Clone();
                if (ProgramFlow.Assume(taken, b.Mnemonic, true)) b.Known = ProgramFlow.Flags(taken) & (JumpNode.Carry | JumpNode.Flag(b.Mnemonic));
            }
        }
    }

    /// <summary>
    /// For the 6502: a JMP [table, X] pushes the address and goes there by RTS, if nothing but such jumps uses the table. RTS
    /// adds 1, so the table holds each address less 1.
    /// </summary>
    private void JumpByReturn()
    {
        IEnumerable<ConstInfo> Tables(Expr e, UnitInfo unit)
        {
            foreach (var name in ProgramFlow.Names(e))
            {
                if (context.ResolverFor(unit).Lookup(name) is not ConstInfo c) continue;
                if (c.IsData) yield return c;
                if (c.Value != null) foreach (var inner in Tables(c.Value, c.Unit)) yield return inner;
            }
        }
        var code = chunks.SelectMany(c => c.Nodes).Concat(context.Used.Where(m => !entries.ContainsKey(m)).SelectMany(m => m.Code!)).ToList();
        var others = code.OfType<InstructionNode>().Where(i => i.Operand != null).SelectMany(i => Tables(i.Operand!, i.Unit))
            .Concat(context.DataUsedList.Where(d => d.Elements != null).SelectMany(d => d.Elements!.SelectMany(e => Tables(e, d.Unit)))).ToHashSet();
        var jumps = code.OfType<TableJumpNode>().Select(j => (Jump: j, Tables: Tables(j.Operand, j.Unit).ToList())).ToList();
        // two jumps may use one table: both go the same way
        bool changed = true;
        while (changed)
        {
            changed = false;
            foreach (var (jump, tables) in jumps)
            {
                jump.Returns = tables.Count > 0 && tables.All(t => t.ElementSize == 2 && t.Elements != null && !others.Contains(t));
                if (!jump.Returns) foreach (var t in tables) changed |= others.Add(t);
            }
        }
        foreach (var (jump, tables) in jumps) if (jump.Returns) tables.ForEach(t => t.LessOne = true);
    }

    /// <summary>The tables a program may write to: something other than a load or a jump names one.</summary>
    private HashSet<ConstInfo> Written()
    {
        var found = new HashSet<ConstInfo>();
        void Name(Expr e, UnitInfo unit)
        {
            foreach (var name in ProgramFlow.Names(e))
            {
                if (context.ResolverFor(unit).Lookup(name) is not ConstInfo c) continue;
                if (c.IsData) found.Add(c);
                else if (c.Value != null) Name(c.Value, c.Unit);
            }
        }
        foreach (var n in context.Used.SelectMany(m => m.Code!))
            if (n is InstructionNode { Operand: Expr e } i && (i.Mode is Mode.Immediate || ProgramFlow.Writes(i.Mnemonic, i.Mode))) Name(e, n.Unit);
        foreach (var d in context.DataUsedList.Where(d => d.Elements != null)) foreach (var e in d.Elements!) Name(e, d.Unit);
        return found;
    }

    private static bool IsRts(Node n) => n is ReturnNode { Mnemonic: "RTS" };

    /// <summary>Cuts a method into chunks. A call that ends it, and a JMP to a method, are jumps.</summary>
    private void Cut(MethodInfo method)
    {
        var nodes = new List<Node> { new LabelNode { Source = method.Token, Unit = method.Unit, Id = entries[method] } };
        foreach (var n in method.Code!)
        {
            nodes.Add(AsJump(n) ?? AsCall(n) ?? n);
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

    /// <summary>JSR name, written as an instruction: the call it is.</summary>
    private CallNode? AsCall(Node n) =>
        n is InstructionNode { Mnemonic: "JSR", Mode: Mode.Absolute, Operand: NameExpr name } && context.ResolverFor(n.Unit).FindMethod(name.Start) is MethodInfo to && entries.ContainsKey(to)
            ? new CallNode { Source = n.Source, Unit = n.Unit, Method = to, Inlined = n.Inlined } : null;

    /// <summary>The label of an RTS, wherever one is: a branch to it takes any in reach.</summary>
    private int anyReturn;

    /// <summary>
    /// Makes every branch to an RTS one to <see cref="anyReturn"/>, and Bxx L; RTS into B!xx anyReturn;
    /// JMP L.
    /// </summary>
    private void MergeReturns()
    {
        var at = new HashSet<int> { anyReturn };
        bool more = true;
        while (more)
        {
            // a jump to one of them is one too
            more = false;
            foreach (var c in chunks)
            {
                if (!IsRts(c.Nodes[^1]) && !(c.Nodes[^1] is JumpNode go && at.Contains(go.Target))) continue;
                for (int i = c.Nodes.Count - 2; i >= 0 && c.Nodes[i] is LabelNode l; i--) more |= at.Add(l.Id);
            }
        }
        foreach (var c in chunks)
        {
            foreach (var b in c.Nodes.OfType<BranchNode>()) if (at.Contains(b.Target)) b.Target = anyReturn;
            if (c.Nodes[^1] is JumpNode j && at.Contains(j.Target)) c.Nodes[^1] = new ReturnNode { Source = j.Source, Unit = j.Unit, Mnemonic = "RTS", Inlined = j.Inlined };
            if (c.Nodes.Count < 2 || !IsRts(c.Nodes[^1]) || c.Nodes[^2] is not BranchNode last || last.Target == anyReturn) continue;
            var r = c.Nodes[^1];
            c.Nodes[^1] = new JumpNode { Source = r.Source, Unit = r.Unit, Target = last.Target, Inlined = r.Inlined };
            last.Mnemonic = Opcodes.Invert(last.Mnemonic);
            last.Target = anyReturn;
        }
        var starts = entries.Values.ToHashSet();
        chunks.RemoveAll(c => IsRts(c.Nodes[^1]) && c.Nodes.SkipLast(1).All(n => n is LabelNode l && !starts.Contains(l.Id)));
    }

    /// <summary>
    /// The methods that something other than the packed code may call: an interrupt handler or one the program exports; one whose address
    /// is used, other than by a JMP [table, X]; one that a method that is not packed calls.
    /// </summary>
    private HashSet<MethodInfo> Outside()
    {
        var found = starts.Skip(1).ToHashSet();
        var written = Written();
        if (context.Model.Exports) found.Add(starts[0]);
        var seen = new HashSet<ConstInfo>();
        void Name(Token name, UnitInfo unit, bool jump)
        {
            switch (context.ResolverFor(unit).Lookup(name))
            {
                case MethodInfo m: found.Add(m); break;
                case ConstInfo c when !(jump && c.IsData) && seen.Add(c):
                    if (c.Value != null) foreach (var n in ProgramFlow.Names(c.Value)) Name(n, c.Unit, false);
                    if (c.Elements != null) foreach (var e in c.Elements) foreach (var n in ProgramFlow.Names(e)) Name(n, c.Unit, false);
                    break;
            }
        }
        // a jump whose tables name packed methods and nothing else goes to those (ProgramFlow.Targets); any other goes anywhere
        bool Known(Expr operand, UnitInfo unit)
        {
            foreach (var name in ProgramFlow.Names(operand))
            {
                if (context.ResolverFor(unit).Lookup(name) is not ConstInfo { IsData: true } table) continue;
                if (table.Elements == null || written.Contains(table)) return false;
                var resolver = context.ResolverFor(table.Unit);
                if (table.Elements.Any(e => !(e is NameExpr m && resolver.Lookup(m.Start) is MethodInfo to && entries.ContainsKey(to)))) return false;
            }
            return true;
        }
        void Code(IEnumerable<Node> nodes, bool packed)
        {
            foreach (var n in nodes)
            {
                if (n is InstructionNode { Operand: Expr e } i)
                    foreach (var name in ProgramFlow.Names(e)) Name(name, i.Unit, packed && i is { Mnemonic: "JMP", Mode: Mode.IndirectX } && Known(e, i.Unit));
                if (n is TableJumpNode table) foreach (var name in ProgramFlow.Names(table.Operand)) Name(name, table.Unit, Known(table.Operand, table.Unit));
                if (!packed && n is CallNode c) found.Add(c.Method);
                if (!packed && n is SwitchTableNode t) found.UnionWith(t.Methods);
            }
        }
        foreach (var c in chunks) Code(c.Nodes, true);
        foreach (var m in context.Used.Where(m => !entries.ContainsKey(m))) Code(m.Code!, false);
        // tables of tables
        foreach (var d in context.DataUsedList.Where(d => d.Elements != null))
            foreach (var e in d.Elements!)
                foreach (var name in ProgramFlow.Names(e))
                    if (context.ResolverFor(d.Unit).Lookup(name) is ConstInfo { IsData: true }) Name(name, d.Unit, false);
        return found;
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

    // ---- Code that ends the same way in another order --------------------------------------------

    /// <summary>The instructions one after the other before a chunk's last node: they may be put in another order.</summary>
    private sealed class Block
    {
        public required Chunk Chunk;
        public List<InstructionNode> Code = new();
        public Regs Live;                               // after them
    }

    /// <summary>
    /// Finds two chunks that go the same way at the end, after instructions some of which are the same when others are moved
    /// before them, and that no other way of sharing found: moves them to the end of both. Returns whether it did.
    /// </summary>
    private bool ShareMoved(Surroundings around)
    {
        var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        var place = Places();
        var ends = new Dictionary<string, List<Block>>();
        int at = 0;
        foreach (var c in chunks)
        {
            at += c.Nodes.Count;
            var last = c.Nodes[^1];
            var block = new Block { Chunk = c };
            for (int i = c.Nodes.Count - 2; i >= 0 && c.Nodes[i] is InstructionNode n && Movable(n); i--) block.Code.Insert(0, n);
            if (block.Code.Count == 0) continue;
            block.Live = flow.LiveAfter(at - 2);
            string key = last is JumpNode j ? "J" + place[j.Target] : "X" + Key(last);
            if (!ends.TryGetValue(key, out var list)) ends[key] = list = new List<Block>();
            list.Add(block);
        }
        int best = 2;                                   // (it gains nothing to speak of for less)
        Block? from = null, to = null;
        List<(InstructionNode From, InstructionNode To)>? same = null;
        foreach (var list in ends.Values)
        {
            for (int i = 0; i < list.Count; i++)
            {
                for (int k = 0; k < i; k++)
                {
                    var match = Match(list[i], list[k]);
                    int gain = match.Sum(m => m.From.Size) + (list[i].Chunk.Nodes[^1] is JumpNode ? 2 : 1) - 2;
                    if (match.Count == 0 || gain < best) continue;
                    best = gain;
                    (from, to, same) = (list[i], list[k], match);
                }
            }
        }
        if (same == null) return false;
        same.Reverse();
        void Reorder(Block b, IEnumerable<InstructionNode> end)
        {
            var tail = end.ToHashSet<Node>();
            var last = b.Chunk.Nodes[^1];
            b.Chunk.Nodes.RemoveAll(n => tail.Contains(n) || n == last);
            b.Chunk.Nodes.AddRange(end);
            b.Chunk.Nodes.Add(last);
        }
        Reorder(from!, same.Select(m => m.From).ToList());
        Reorder(to!, same.Select(m => m.To).ToList());
        return true;
    }

    private static bool Movable(InstructionNode n) =>
        !n.IsTerminator && n.Mnemonic is not ("PHA" or "PHX" or "PHY" or "PHP" or "PLA" or "PLX" or "PLY" or "PLP" or "TSX" or "TXS" or "JSR" or "BRK" or "WAI" or "SEI" or "CLI" or "SED" or "CLD");

    /// <summary>The instructions both blocks can have last, the last first.</summary>
    private List<(InstructionNode From, InstructionNode To)> Match(Block a, Block b)
    {
        var match = new List<(InstructionNode, InstructionNode)>();
        var x = a.Code.ToList();
        var y = b.Code.ToList();
        Regs liveX = a.Live, liveY = b.Live;
        while (true)
        {
            (int I, int K) found = (-1, -1);
            for (int i = x.Count - 1; i >= 0 && i >= x.Count - 6 && found.I < 0; i--)
            {
                if (!Sinks(x, i, liveX)) continue;
                for (int k = y.Count - 1; k >= 0 && k >= y.Count - 6; k--)
                {
                    if (Key(x[i]) != Key(y[k]) || !Sinks(y, k, liveY)) continue;
                    found = (i, k);
                    break;
                }
            }
            if (found.I < 0) return match;
            match.Add((x[found.I], y[found.K]));
            var (u, s) = ProgramFlow.Effect(x[found.I]);
            liveX = u | (liveX & ~s);
            liveY = u | (liveY & ~s);
            x.RemoveAt(found.I);
            y.RemoveAt(found.K);
        }
    }

    /// <summary>Whether instruction <paramref name="at"/> can move past all those after it.</summary>
    private bool Sinks(List<InstructionNode> code, int at, Regs live)
    {
        var moved = code[at];
        var (u, s) = ProgramFlow.Effect(moved);
        for (int i = code.Count - 1; i > at; i--)
        {
            // live: what is used after code[i]
            var (u2, s2) = ProgramFlow.Effect(code[i]);
            if ((u2 & s) != 0 || (u & s2) != 0 || (s & s2 & live) != 0 || Touch(moved, code[i])) return false;
            live = u2 | (live & ~s2);
        }
        return true;
    }

    /// <summary>
    /// Whether two instructions may use the same memory, and one writes it; or both may be hardware, or something an interrupt handler uses too
    /// (in a program with its own, all memory).
    /// </summary>
    private bool Touch(InstructionNode a, InstructionNode b)
    {
        bool Uses(InstructionNode n) => n.Mode is not (Mode.Implied or Mode.Accumulator or Mode.Immediate);
        if (!Uses(a) || !Uses(b)) return false;
        if (!context.IsApplet) return true;
        int At(InstructionNode n)
        {
            try { return (int)n.Operand!.Evaluate(context.ResolverFor(n.Unit)); }
            catch (DeferredValueException) { return -1; }
        }
        bool One(InstructionNode n) => n.Mode is Mode.ZeroPage or Mode.Absolute;
        int x = At(a), y = At(b);
        bool Shared(InstructionNode n, int at) => One(n) ? Hardware.IsShared(at) : n.Mode is Mode.AbsoluteX or Mode.AbsoluteY ? at is >= 0 and < 0x0B00 or > 0xDF00 : true;
        if (Shared(a, x) && Shared(b, y)) return true;
        return (ProgramFlow.Writes(a.Mnemonic, a.Mode) || ProgramFlow.Writes(b.Mnemonic, b.Mode)) && (!One(a) || !One(b) || x < 0 || y < 0 || x == y);
    }

    // ---- Code that is the same in the middle ------------------------------------------------------

    /// <summary>The most instructions a run has.</summary>
    private const int LongestRun = 24;

    /// <summary>Some instructions one after the other, from Nodes[Start]. Ending: they are followed by RTS, or the last is a jump to a method.</summary>
    private readonly record struct CodeRun(Chunk Chunk, int Start, int Count, bool Ending);

    /// <summary>
    /// A run of instructions that is there more than once becomes a method, and the others call it. Best is one that ends
    /// a method already: nothing is added. It costs 12 cycles each time, so a <c>fast</c> method calls none.
    /// </summary>
    private void ShareRuns(Surroundings around)
    {
        // a call that takes something from its caller's stack, or looks at it, must be made from there
        var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        var stackCalls = new HashSet<Node>();
        for (int i = 0; i < flow.Count; i++) if (flow.Code[i] is CallNode && (flow.Takes(i) || (flow.ReadsTheStack() && flow.Looks(i)))) stackCalls.Add(flow.Code[i]);
        var fast = FastMethods();
        bool Fast(CodeRun r) => r.Chunk.Nodes.Skip(r.Start).Take(r.Count).Any(n => fast(n) != null);
        var numbers = new Dictionary<string, int>();
        int Number(string key) => numbers.TryGetValue(key, out int n) ? n : numbers[key] = numbers.Count + 1;
        var starts = entries.ToDictionary(e => e.Value, e => e.Key);
        while (true)
        {
            var runs = new Dictionary<UInt128, List<CodeRun>>();
            foreach (var c in chunks)
            {
                for (int i = 0; i < c.Nodes.Count; i++)
                {
                    UInt128 hash = 0;
                    int depth = 0;
                    for (int k = i; k < c.Nodes.Count && k - i < LongestRun; k++)
                    {
                        var n = c.Nodes[k];
                        bool ending = false;
                        string key;
                        if (n is CallNode { Tail: false } && !stackCalls.Contains(n)) key = Key(n);
                        else if (n is JumpNode j && starts.TryGetValue(j.Target, out var to)) { key = "JSR " + to.FullName; ending = true; }
                        else if (n is InstructionNode ins && !n.IsTerminator && ins.Mnemonic is not ("TSX" or "TXS" or "JSR"))
                        {
                            key = Key(n);
                            if (ins.Mnemonic is "PHA" or "PHX" or "PHY" or "PHP") depth++;
                            if (ins.Mnemonic is "PLA" or "PLX" or "PLY" or "PLP") depth--;
                            if (depth < 0) break;
                        }
                        else break;
                        hash = hash * 1_000_003 + (UInt128)Number(key) + (hash >> 97);
                        if (!ending && depth == 0 && IsRts(c.Nodes[k + 1])) ending = true;
                        if (depth != 0 || k == i) { if (ending) break; continue; }
                        if (!runs.TryGetValue(hash, out var list)) runs[hash] = list = new List<CodeRun>();
                        list.Add(new CodeRun(c, i, k - i + 1, ending));
                        if (n is JumpNode) break;
                    }
                }
            }
            int best = 0;
            List<CodeRun>? chosen = null;
            foreach (var list in runs.Values)
            {
                if (list.Count < 2) continue;
                var apart = Apart(list);
                if (apart.Count > 1)
                {
                    // one that ends a fast method may be where it stays
                    var slow = apart.Where(r => !Fast(r)).ToList();
                    if (slow.Count < apart.Count) apart = apart.Where(r => r.Ending && Fast(r)).Take(1).Concat(slow).ToList();
                }
                if (apart.Count < 2) continue;
                int size = Bytes(apart[0]);
                bool there = apart.Any(r => r.Ending);
                int gain = there ? (apart.Count - 1) * (size - 3) : apart.Count * (size - 3) - size - (Last(apart[0]) is CallNode ? 0 : 1);
                if (gain > best) { best = gain; chosen = apart; }
            }
            if (chosen == null) return;
            Call(chosen);
        }
    }

    private static Node Last(CodeRun r) => r.Chunk.Nodes[r.Start + r.Count - 1];

    private static int Bytes(CodeRun r) => r.Chunk.Nodes.Skip(r.Start).Take(r.Count).Sum(n => n is JumpNode ? 3 : n.Size);

    /// <summary>The runs that do not overlap: one that ends a method first.</summary>
    private static List<CodeRun> Apart(List<CodeRun> runs)
    {
        var apart = new List<CodeRun>();
        foreach (var r in runs.OrderByDescending(r => r.Ending))
            if (!apart.Any(a => a.Chunk == r.Chunk && a.Start < r.Start + r.Count && r.Start < a.Start + a.Count)) apart.Add(r);
        return apart;
    }

    private void Call(List<CodeRun> runs)
    {
        var body = runs[0];
        var first = body.Chunk.Nodes[body.Start];
        var method = new MethodInfo { FullName = "shared" + entries.Count, Name = "shared" + entries.Count, Unit = first.Unit, Token = first.Source, Tokens = new List<Token>() };
        entries[method] = NewLabel();
        var label = new LabelNode { Source = first.Source, Unit = first.Unit, Id = entries[method] };
        var changes = runs.Skip(body.Ending ? 1 : 0).ToList();
        if (!body.Ending)
        {
            var nodes = new List<Node> { label };
            nodes.AddRange(body.Chunk.Nodes.Skip(body.Start).Take(body.Count));
            var last = nodes[^1];
            if (last is CallNode call && entries.TryGetValue(call.Method, out int id))
                nodes[^1] = new JumpNode { Source = last.Source, Unit = last.Unit, Inlined = last.Inlined, Target = id };
            else nodes.Add(new ReturnNode { Source = last.Source, Unit = last.Unit, Mnemonic = "RTS" });
            chunks.Add(new Chunk { Nodes = nodes });
        }
        Node Jsr(Node at) => new CallNode { Source = at.Source, Unit = at.Unit, Inlined = at.Inlined, Method = method };
        foreach (var group in changes.GroupBy(r => r.Chunk))
        {
            foreach (var r in group.OrderByDescending(r => r.Start))
            {
                bool jump = r.Chunk.Nodes[r.Start + r.Count - 1] is JumpNode;
                r.Chunk.Nodes.RemoveRange(r.Start, r.Count);
                r.Chunk.Nodes.Insert(r.Start, jump ? new JumpNode { Source = first.Source, Unit = first.Unit, Target = label.Id } : Jsr(first));
            }
        }
        if (body.Ending) body.Chunk.Nodes.Insert(body.Chunk.Nodes.IndexOf(first), label);
    }

    private string Key(Node n)
    {
        if (n is BranchNode turned) return turned.Mnemonic + (turned.ZeroPage == null ? "" : Value(turned.ZeroPage, turned.Unit));       // (MergeReturns may turn it round)
        if (keys.TryGetValue(n, out var key)) return key;
        return keys[n] = n switch
        {
            InstructionNode i => i.Mnemonic + (int)i.Mode + (i.Operand == null ? "" : Value(i.Operand, i.Unit)),
            CallNode c => (c.Tail ? "JMP " : "JSR ") + c.Method.FullName,
            ReturnNode r => r.Mnemonic,
            TableJumpNode t => "TABLE " + Value(t.Operand, t.Unit),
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
    /// Whether the opcode of BIT may stand before an instruction in place of a jump to the label after it: it changes N, Z
    /// and V, so the code there must not use them.
    /// </summary>
    private Func<Node, int, bool> CanSkip(Surroundings around)
    {
        var flow = new ProgramFlow(context, chunks, entries, anyReturn, around);
        return (node, label) =>
        {
            if (node is not InstructionNode { Size: <= 2, IsTerminator: false } i || !Opcodes.TryGet(i.Mnemonic, i.Mode, context.Cpu, out byte opcode)) return false;
            if (!SkipNode.Reads(opcode, i.Operand == null ? null : flow.Operand(i))) return false;
            return label != anyReturn && (flow.LiveAt(label) & (Regs.NZ | Regs.V)) == 0;
        };
    }

    /// <summary>The <c>fast</c> method that code is from, or null.</summary>
    private Func<Node, MethodInfo?> FastMethods()
    {
        var fast = methods.Where(m => m.IsFast).ToLookup(m => m.Token.File);
        return n => fast[n.Source.File].FirstOrDefault(m => n.Source.Line >= m.Token.Line && n.Source.Line <= m.Tokens[m.BodyEnd].Line);
    }

    /// <summary>
    /// What each jump in a <c>fast</c> method costs: the way through it that comes first in the source is taken to be the one most used.
    /// </summary>
    private Func<Node, int> FastJumps()
    {
        var fast = FastMethods();
        var cost = new Dictionary<Node, int>();
        foreach (var group in chunks.Select(c => c.Nodes[^1]).OfType<JumpNode>().GroupBy(fast).Where(g => g.Key != null))
        {
            int left = group.Count();
            foreach (var j in group.OrderBy(j => j.Source.Line)) cost[j] = left--;
        }
        return n => cost.GetValueOrDefault(n);
    }

    /// <summary>
    /// A branch to an RTS and then a branch to L, on the other value of its flag (what <see cref="MergeReturns"/> made, where
    /// L did not come next): Bxx L; RTS is a byte less, and one branch less when it goes to L. Returns true if there was one.
    /// </summary>
    private static bool OwnReturns(List<Node> nodes)
    {
        var at = new Dictionary<int, int>();
        for (int i = 0; i < nodes.Count; i++) if (nodes[i] is LabelNode l) at[l.Id] = i;
        bool any = false;
        for (int i = 0; i + 1 < nodes.Count; i++)
        {
            if (nodes[i] is not BranchNode { Long: false } b || nodes[i + 1] is not JumpNode { Long: false } j) continue;
            if (!at.TryGetValue(b.Target, out int to)) continue;
            while (nodes[to] is LabelNode) to++;
            if (!IsRts(nodes[to])) continue;
            b.Mnemonic = Opcodes.Invert(b.Mnemonic);
            b.Target = j.Target;
            nodes[i + 1] = new ReturnNode { Source = j.Source, Unit = j.Unit, Mnemonic = "RTS", Inlined = j.Inlined };
            any = true;
        }
        return any;
    }

    /// <summary>A jump to so little code before an RTS that a copy of it is no larger becomes that copy, and saves its cycles.</summary>
    private static bool CopyEnds(List<Node> nodes)
    {
        var at = new Dictionary<int, int>();
        for (int i = 0; i < nodes.Count; i++) if (nodes[i] is LabelNode l) at[l.Id] = i;
        var copies = new Dictionary<JumpNode, List<Node>>();
        foreach (var j in nodes.OfType<JumpNode>())
        {
            if (!at.TryGetValue(j.Target, out int target)) continue;            // (the JMP of a long branch)
            var end = new List<Node>();
            int size = 0;
            for (int i = target; i < nodes.Count && size <= j.Size; i++)
            {
                if (nodes[i] is LabelNode) continue;
                size += nodes[i].Size;
                if (nodes[i] is ReturnNode { Mnemonic: "RTS" } r)
                {
                    end.Add(new ReturnNode { Source = r.Source, Unit = r.Unit, Inlined = r.Inlined, Mnemonic = r.Mnemonic });
                    if (size <= j.Size) copies[j] = end;
                    break;
                }
                if (nodes[i] is not InstructionNode { IsTerminator: false } n) break;
                end.Add(new InstructionNode { Source = n.Source, Unit = n.Unit, Inlined = n.Inlined, Mnemonic = n.Mnemonic, Mode = n.Mode, Operand = n.Operand });
            }
        }
        if (copies.Count == 0) return false;
        var was = nodes.ToList();
        nodes.Clear();
        foreach (var n in was)
        {
            if (n is JumpNode j && copies.TryGetValue(j, out var end)) nodes.AddRange(end);
            else nodes.Add(n);
        }
        return true;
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
        foreach (var m in rest) Optimiser.Relax(m.Code!, !context.SpellFor6502, m.NoOptimise ? null : NewLabel);
    }
}

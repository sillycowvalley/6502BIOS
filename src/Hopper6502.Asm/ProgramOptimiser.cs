namespace Hopper6502.Asm;

/// <summary>
/// Optimisations across methods, as Hopper's 65opt makes them: calls to very small methods are
/// replaced by the method's instructions, calls to a method that only jumps to another go
/// straight to the other, and methods nothing reaches any more are dropped.
/// </summary>
internal static class ProgramOptimiser
{
    /// <summary>The largest method (including its RTS) that is copied in place of its calls.</summary>
    public const int InlineLimit = 4;

    /// <summary>Instructions that make a method depend on its return address being on the stack.</summary>
    private static readonly HashSet<string> stackInstructions = new(StringComparer.Ordinal)
    {
        "PHA", "PLA", "PHP", "PLP", "PHX", "PLX", "PHY", "PLY", "TSX", "TXS", "RTI", "BRK",
    };

    public static void Optimise(CompileContext context, List<MethodInfo> entries)
    {
        var entrySet = entries.ToHashSet();
        SmallAndJumpOnly(context, entrySet);
        while (InlineSingleCalls(context, entrySet, () => context.NextLabelId++))
        {
            RemoveUnreached(context, entries);
            SmallAndJumpOnly(context, entrySet);
        }
        RemoveUnreached(context, entries);
    }

    private static void SmallAndJumpOnly(CompileContext context, HashSet<MethodInfo> entrySet)
    {
        for (int pass = 0; pass < 20; pass++)
        {
            var small = new Dictionary<MethodInfo, List<InstructionNode>>();
            var jumpOnly = new Dictionary<MethodInfo, MethodInfo>();
            foreach (var m in context.Used)
            {
                if (entrySet.Contains(m) || m.NoOptimise) continue;
                var body = SmallBody(m.Code!);
                if (body != null) small[m] = body;
                else if (JumpTarget(m.Code!) is MethodInfo target && target != m) jumpOnly[m] = target;
            }
            if (small.Count == 0 && jumpOnly.Count == 0) break;

            bool changed = false;
            foreach (var m in context.Used)
            {
                if (m.NoOptimise) continue;
                if (Rewrite(m, small, jumpOnly))
                {
                    Optimiser.Optimise(m.Code!);
                    changed = true;
                }
            }
            if (!changed) break;
        }
    }

    /// <summary>
    /// Copies a method that has exactly one call into its caller: no JSR and RTS, so it is both
    /// smaller and 12 cycles faster. Its RTS becomes a jump to the end of the copy and a tail call
    /// in it becomes a call and a jump. Not for methods whose address is used, that have labels
    /// written in the source, raw branch offsets, a switch jump table, or that look at the stack
    /// (TSX, TXS, RTI, BRK, or more pulls than pushes), or those that <paramref name="mayCopy"/> says, in its place.
    /// </summary>
    public static bool InlineSingleCalls(CompileContext context, HashSet<MethodInfo> entrySet, Func<int> newLabel, Func<MethodInfo, bool>? mayCopy = null)
    {
        var calls = new Dictionary<MethodInfo, int>();
        void Count(MethodInfo m, int n) => calls[m] = calls.GetValueOrDefault(m) + n;
        foreach (var m in context.Used)
        {
            foreach (var n in m.Code!)
            {
                if (n is CallNode c) Count(c.Method, 1);
                else if (n is SwitchTableNode t) foreach (var x in t.Methods) Count(x, 2); // never copied
            }
        }
        bool changed = false;
        foreach (var caller in context.Used)
        {
            if (caller.NoOptimise) continue;
            var code = caller.Code!;
            for (int i = 0; i < code.Count; i++)
            {
                if (code[i] is not CallNode call) continue;
                var callee = call.Method;
                if (callee.Code == null || callee == caller || !Together(callee, caller) || calls.GetValueOrDefault(callee) != 1 || entrySet.Contains(callee) || callee.NoOptimise
                    || context.AddressTaken.Contains(callee) || !(mayCopy?.Invoke(callee) ?? CanCopy(callee.Code!))) continue;
                var copy = Copy(callee.Code!, call, callee, newLabel);
                code.RemoveAt(i);
                code.InsertRange(i, copy);
                callee.Code = new List<Node>(); // its only call is gone: it is dropped as unreached
                calls[callee] = 0;
                changed = true;
                i += copy.Count - 1;
            }
            if (changed) Optimiser.Optimise(code);
        }
        return changed;
    }

    /// <summary>
    /// Whether a method may be copied into another: an overlay's code only into the same overlay (the program's
    /// into any), so that the program and the other overlays do not carry it.
    /// </summary>
    private static bool Together(MethodInfo callee, MethodInfo caller) => callee.Overlay == 0 || callee.Overlay == caller.Overlay;

    private static bool CanCopy(List<Node> code)
    {
        int pushes = 0, pulls = 0;
        foreach (var n in code)
        {
            switch (n)
            {
                case LabelNode { Name: not null }:
                case SwitchTableNode:
                    return false;
                case ReturnNode r when r.Mnemonic != "RTS":
                    return false;
                case InstructionNode ins:
                    if (ins.Mode is Mode.Relative or Mode.ZeroPageRelative) return false;
                    if (ins.Mnemonic is "TSX" or "TXS" or "RTI" or "BRK" or "STP" or "WAI") return false;
                    if (ins.Mnemonic is "PHA" or "PHP" or "PHX" or "PHY") pushes++;
                    if (ins.Mnemonic is "PLA" or "PLP" or "PLX" or "PLY") pulls++;
                    if (ins.IsTerminator) return false; // JMP abs or JMP [..] written in the source
                    break;
            }
        }
        return pulls <= pushes;
    }

    private static List<Node> Copy(List<Node> code, CallNode call, MethodInfo callee, Func<int> newLabel)
    {
        var ids = new Dictionary<int, int>();
        int Map(int id) => ids.TryGetValue(id, out int m) ? m : ids[id] = newLabel();
        int end = newLabel();
        var result = new List<Node>();
        foreach (var n in code)
        {
            switch (n)
            {
                case LabelNode l:
                    result.Add(new LabelNode { Source = l.Source, Unit = l.Unit, Id = Map(l.Id), Inlined = Node.Chain(call, callee, l) });
                    break;
                case JumpNode j:
                    result.Add(new JumpNode { Source = j.Source, Unit = j.Unit, Target = Map(j.Target), Long = j.Long, Inlined = Node.Chain(call, callee, j) });
                    break;
                case BranchNode b:
                    result.Add(new BranchNode { Source = b.Source, Unit = b.Unit, Mnemonic = b.Mnemonic, Target = Map(b.Target), ZeroPage = b.ZeroPage, Inlined = Node.Chain(call, callee, b) });
                    break;
                case ReturnNode r:
                    if (call.Tail) result.Add(new ReturnNode { Source = r.Source, Unit = r.Unit, Mnemonic = "RTS", Inlined = Node.Chain(call, callee, r) });
                    else result.Add(new JumpNode { Source = r.Source, Unit = r.Unit, Target = end, Inlined = Node.Chain(call, callee, r) });
                    break;
                case CallNode c:
                    result.Add(new CallNode { Source = c.Source, Unit = c.Unit, Method = c.Method, Tail = c.Tail && call.Tail, Inlined = Node.Chain(call, callee, c) });
                    if (c.Tail && !call.Tail) result.Add(new JumpNode { Source = c.Source, Unit = c.Unit, Target = end, Inlined = Node.Chain(call, callee, c) });
                    break;
                case InstructionNode ins:
                    result.Add(new InstructionNode { Source = ins.Source, Unit = ins.Unit, Mnemonic = ins.Mnemonic, Mode = ins.Mode, Operand = ins.Operand, Inlined = Node.Chain(call, callee, ins) });
                    break;
            }
        }
        result.Add(new LabelNode { Source = call.Source, Unit = call.Unit, Id = end });
        return result;
    }

    /// <summary>The instructions of a method small enough to copy (without its RTS), or null.</summary>
    private static List<InstructionNode>? SmallBody(List<Node> code)
    {
        var body = new List<InstructionNode>();
        int size = 0;
        for (int i = 0; i < code.Count; i++)
        {
            var n = code[i];
            if (n is LabelNode { Name: null }) continue;
            if (n is ReturnNode { Mnemonic: "RTS" } && i == code.Count - 1) return size + 1 <= InlineLimit ? body : null;
            if (n is not InstructionNode ins) return null;
            if (ins.Mode is Mode.Relative or Mode.ZeroPageRelative || ins.IsTerminator || stackInstructions.Contains(ins.Mnemonic)) return null;
            size += ins.Size;
            if (size + 1 > InlineLimit) return null;
            body.Add(ins);
        }
        return null;
    }

    /// <summary>The method a method does nothing but jump to, or null.</summary>
    private static MethodInfo? JumpTarget(List<Node> code)
    {
        var real = code.Where(n => n is not LabelNode { Name: null }).ToList();
        return real.Count == 1 && real[0] is CallNode { Tail: true } c ? c.Method : null;
    }

    private static MethodInfo Follow(MethodInfo m, Dictionary<MethodInfo, MethodInfo> jumpOnly)
    {
        for (int hops = 0; hops < 16 && jumpOnly.TryGetValue(m, out var next); hops++) m = next;
        return m;
    }

    private static bool Rewrite(MethodInfo method, Dictionary<MethodInfo, List<InstructionNode>> small, Dictionary<MethodInfo, MethodInfo> jumpOnly)
    {
        var code = method.Code!;
        bool changed = false;
        for (int i = 0; i < code.Count; i++)
        {
            if (code[i] is SwitchTableNode table)
            {
                for (int k = 0; k < table.Methods.Count; k++)
                {
                    var to = Follow(table.Methods[k], jumpOnly);
                    if (to != table.Methods[k]) { table.Methods[k] = to; changed = true; }
                }
                continue;
            }
            if (code[i] is not CallNode call) continue;
            var target = Follow(call.Method, jumpOnly);
            if (target == method) continue;
            if (small.TryGetValue(target, out var body) && Together(target, method) && (!call.Tail || body.Sum(b => b.Size) + 1 <= 3))
            {
                var copies = new List<Node>();
                foreach (var ins in body)
                {
                    copies.Add(new InstructionNode
                    {
                        Source = ins.Source, Unit = ins.Unit, Mnemonic = ins.Mnemonic, Mode = ins.Mode, Operand = ins.Operand,
                        Inlined = Node.Chain(call, target, ins),
                    });
                }
                if (call.Tail) copies.Add(new ReturnNode { Source = call.Source, Unit = call.Unit, Mnemonic = "RTS", Inlined = call.Inlined });
                code.RemoveAt(i);
                code.InsertRange(i, copies);
                i += copies.Count - 1;
                changed = true;
            }
            else if (target != call.Method)
            {
                code[i] = new CallNode { Source = call.Source, Unit = call.Unit, Method = target, Tail = call.Tail, Inlined = call.Inlined };
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>Keeps only methods reached from the entry points or whose address is used.</summary>
    public static void RemoveUnreached(CompileContext context, List<MethodInfo> entries)
    {
        var reached = new HashSet<MethodInfo>();
        var work = new Stack<MethodInfo>(entries.Concat(context.AddressTaken));
        while (work.Count > 0)
        {
            var m = work.Pop();
            if (!reached.Add(m) || m.Code == null) continue;
            foreach (var c in m.Code.OfType<CallNode>()) work.Push(c.Method);
            foreach (var t in m.Code.OfType<SwitchTableNode>()) foreach (var target in t.Methods) work.Push(target);
        }
        context.KeepOnly(reached);
    }
}

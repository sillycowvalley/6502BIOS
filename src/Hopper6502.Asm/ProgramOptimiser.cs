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
        RemoveUnreached(context, entries);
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
            if (small.TryGetValue(target, out var body) && (!call.Tail || body.Sum(b => b.Size) + 1 <= 3))
            {
                var copies = new List<Node>();
                foreach (var ins in body)
                {
                    copies.Add(new InstructionNode
                    {
                        Source = call.Source, Unit = ins.Unit, Mnemonic = ins.Mnemonic, Mode = ins.Mode, Operand = ins.Operand,
                    });
                }
                if (call.Tail) copies.Add(new ReturnNode { Source = call.Source, Unit = call.Unit, Mnemonic = "RTS" });
                code.RemoveAt(i);
                code.InsertRange(i, copies);
                i += copies.Count - 1;
                changed = true;
            }
            else if (target != call.Method)
            {
                code[i] = new CallNode { Source = call.Source, Unit = call.Unit, Method = target, Tail = call.Tail };
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>Keeps only methods reached from the entry points or whose address is used.</summary>
    private static void RemoveUnreached(CompileContext context, List<MethodInfo> entries)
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

namespace Hopper6502.Asm;

/// <summary>
/// The optimiser of the board's own assembler (Applets/Asm/Opt.asm), rule for rule: the rules of
/// <see cref="Optimiser.Optimise"/> (unreachable code, branch over jump, chains of jumps, jump
/// to the next line, jump to RTS, tail calls) on the list asm keeps of one method: its labels,
/// branches, jumps, calls and returns, and "other code" between them. Other code is never
/// removed, and code copied from an inline method is other code (asm may have it as a pre-built
/// image's bytes). Nothing crosses methods.
/// </summary>
internal static class BoardOptimiser
{
    private enum Kind { Code, Term, Label, UserLabel, Branch, Jump, Return, Call }

    private sealed class Item
    {
        public Kind Kind;
        public bool Deleted;
        public bool Tail;
        public string Mnemonic = "";
        public int Target;
        public Node? Node;
    }

    /// <summary>Optimises <paramref name="nodes"/> in place.</summary>
    public static void Optimise(List<Node> nodes)
    {
        // raw numeric branch offsets count bytes, so code that uses them is left exactly as written
        if (nodes.Any(n => n.Inlined == null && n is InstructionNode { Mode: Mode.Relative or Mode.ZeroPageRelative })) return;

        var items = new List<Item>();
        foreach (var n in nodes)
        {
            Kind kind = n switch
            {
                _ when n.Inlined != null => Kind.Code,
                LabelNode { Name: null } => Kind.Label,
                LabelNode => Kind.UserLabel,
                BranchNode => Kind.Branch,
                JumpNode => Kind.Jump,
                ReturnNode => Kind.Return,
                CallNode => Kind.Call,
                _ when n.IsTerminator => Kind.Term,
                _ => Kind.Code,
            };
            if (kind == Kind.Code && items.Count > 0 && items[^1].Kind == Kind.Code) continue;
            var item = new Item { Kind = kind, Node = kind == Kind.Code ? null : n };
            switch (n)
            {
                case LabelNode l: item.Target = l.Id; break;
                case BranchNode b: item.Mnemonic = b.Mnemonic; item.Target = b.Target; break;
                case JumpNode j: item.Target = j.Target; break;
            }
            items.Add(item);
        }

        bool changed = true;
        int passes = 0;
        while (changed && passes++ < 50)
        {
            changed = false;
            changed |= RemoveUnreachable(items);
            changed |= RemoveUnusedLabels(items);
            changed |= BranchOverJump(items);
            changed |= ThreadJumps(items);
            changed |= JumpToNext(items);
            changed |= JumpToReturn(items);
            changed |= TailCalls(items);
        }

        // the decisions, back on the nodes
        var byNode = items.Where(i => i.Node != null).ToDictionary(i => i.Node!);
        var result = new List<Node>();
        foreach (var n in nodes)
        {
            if (!byNode.TryGetValue(n, out var item)) { result.Add(n); continue; }
            if (item.Deleted) continue;
            switch (n)
            {
                case BranchNode b: b.Mnemonic = item.Mnemonic; b.Target = item.Target; result.Add(b); break;
                case JumpNode j when item.Kind == Kind.Return:
                    result.Add(new ReturnNode { Source = j.Source, Unit = j.Unit, Mnemonic = "RTS", Inlined = j.Inlined });
                    break;
                case JumpNode j: j.Target = item.Target; result.Add(j); break;
                case CallNode c: c.Tail = item.Tail; result.Add(c); break;
                default: result.Add(n); break;
            }
        }
        nodes.Clear();
        nodes.AddRange(result);
    }

    private static bool IsLabel(Item i) => i.Kind is Kind.Label or Kind.UserLabel;

    private static bool IsTerminator(Item i) =>
        i.Kind is Kind.Term or Kind.Jump or Kind.Return || (i.Kind == Kind.Call && i.Tail);

    /// <summary>The index of the first item after <paramref name="i"/> that is not deleted, or the count.</summary>
    private static int Next(List<Item> items, int i)
    {
        int k = i + 1;
        while (k < items.Count && items[k].Deleted) k++;
        return k;
    }

    /// <summary>
    /// After a jump, return or tail call, the branches, jumps, calls and returns up to the next
    /// label or other code go (asm keeps other code, and what follows it).
    /// </summary>
    private static bool RemoveUnreachable(List<Item> items)
    {
        bool changed = false;
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i].Deleted || !IsTerminator(items[i])) continue;
            for (int k = Next(items, i); k < items.Count; k = Next(items, k))
            {
                if (items[k].Kind is Kind.Label or Kind.UserLabel or Kind.Code or Kind.Term) break;
                items[k].Deleted = true;
                changed = true;
            }
        }
        return changed;
    }

    private static bool RemoveUnusedLabels(List<Item> items)
    {
        var used = new HashSet<int>();
        foreach (var i in items)
        {
            if (!i.Deleted && i.Kind is Kind.Branch or Kind.Jump) used.Add(i.Target);
        }
        bool changed = false;
        foreach (var i in items)
        {
            if (!i.Deleted && i.Kind == Kind.Label && !used.Contains(i.Target))
            {
                i.Deleted = true;
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>True if the label <paramref name="id"/> is among the labels starting at <paramref name="k"/>.</summary>
    private static bool FollowsLabel(List<Item> items, int k, int id)
    {
        for (; k < items.Count && IsLabel(items[k]); k = Next(items, k))
        {
            if (items[k].Target == id) return true;
        }
        return false;
    }

    /// <summary>Bxx L1; JMP L2; L1: → B!xx L2; L1:</summary>
    private static bool BranchOverJump(List<Item> items)
    {
        bool changed = false;
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i].Deleted || items[i].Kind != Kind.Branch) continue;
            int j = Next(items, i);
            if (j < items.Count && items[j].Kind == Kind.Jump && FollowsLabel(items, Next(items, j), items[i].Target))
            {
                items[i].Mnemonic = Opcodes.Invert(items[i].Mnemonic);
                items[i].Target = items[j].Target;
                items[j].Deleted = true;
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>The first item that is not a label at or after the label <paramref name="id"/>, or null.</summary>
    private static Item? CodeAt(List<Item> items, int id)
    {
        int k = items.FindIndex(i => !i.Deleted && i.Kind is Kind.Label or Kind.UserLabel && i.Target == id);
        if (k < 0) return null;
        while (k < items.Count && IsLabel(items[k])) k = Next(items, k);
        return k < items.Count ? items[k] : null;
    }

    private static bool ThreadJumps(List<Item> items)
    {
        bool changed = false;
        foreach (var item in items)
        {
            if (item.Deleted || item.Kind is not (Kind.Jump or Kind.Branch)) continue;
            int target = item.Target;
            int hops = 0;
            while (CodeAt(items, target) is { Kind: Kind.Jump } next && next != item && next.Target != target && hops++ < 16)
            {
                target = next.Target;
            }
            if (target != item.Target)
            {
                item.Target = target;
                changed = true;
            }
        }
        return changed;
    }

    private static bool JumpToNext(List<Item> items)
    {
        bool changed = false;
        for (int i = 0; i < items.Count; i++)
        {
            if (!items[i].Deleted && items[i].Kind == Kind.Jump && FollowsLabel(items, Next(items, i), items[i].Target))
            {
                items[i].Deleted = true;
                changed = true;
            }
        }
        return changed;
    }

    private static bool JumpToReturn(List<Item> items)
    {
        bool changed = false;
        foreach (var item in items)
        {
            if (!item.Deleted && item.Kind == Kind.Jump && CodeAt(items, item.Target) is { Kind: Kind.Return })
            {
                item.Kind = Kind.Return;
                changed = true;
            }
        }
        return changed;
    }

    private static bool TailCalls(List<Item> items)
    {
        bool changed = false;
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i].Deleted || items[i].Kind != Kind.Call || items[i].Tail) continue;
            int r = Next(items, i);
            if (r < items.Count && items[r].Kind == Kind.Return)
            {
                items[i].Tail = true;
                items[r].Deleted = true;
                changed = true;
            }
        }
        return changed;
    }
}

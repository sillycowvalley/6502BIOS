namespace Hopper6502.Asm;

/// <summary>
/// Peephole optimisations on one method's code, the same kinds Hopper's 65opt makes:
/// remove unreachable code, turn "branch over jump" into one inverted branch, jump straight
/// to the final target of a chain of jumps, replace a jump to RTS with RTS, and make a call
/// followed by RTS a tail call (JMP).
/// </summary>
internal static class Optimiser
{
    /// <summary>Optimises <paramref name="nodes"/> in place.</summary>
    public static void Optimise(List<Node> nodes)
    {
        // raw numeric branch offsets count bytes, so code that uses them is left exactly as written
        if (nodes.OfType<InstructionNode>().Any(n => n.Mode is Mode.Relative or Mode.ZeroPageRelative)) return;

        bool changed = true;
        int passes = 0;
        while (changed && passes++ < 50)
        {
            changed = false;
            changed |= RemoveUnreachable(nodes);
            changed |= RemoveUnusedLabels(nodes);
            changed |= BranchOverJump(nodes);
            changed |= ThreadJumps(nodes);
            changed |= JumpToNext(nodes);
            changed |= JumpToReturn(nodes);
            changed |= TailCalls(nodes);
        }
    }

    private static bool RemoveUnreachable(List<Node> nodes)
    {
        bool changed = false;
        for (int i = 0; i < nodes.Count - 1; i++)
        {
            if (!nodes[i].IsTerminator) continue;
            while (i + 1 < nodes.Count && nodes[i + 1] is not LabelNode)
            {
                nodes.RemoveAt(i + 1);
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>Removes labels nothing jumps to (labels written in the source stay: they are symbols).</summary>
    private static bool RemoveUnusedLabels(List<Node> nodes)
    {
        var used = new HashSet<int>();
        foreach (var n in nodes)
        {
            if (n is JumpNode j) used.Add(j.Target);
            else if (n is BranchNode b) used.Add(b.Target);
        }
        return nodes.RemoveAll(n => n is LabelNode { Name: null } l && !used.Contains(l.Id)) > 0;
    }

    /// <summary>Bxx L1; JMP L2; L1: → B!xx L2; L1:</summary>
    private static bool BranchOverJump(List<Node> nodes)
    {
        bool changed = false;
        for (int i = 0; i + 2 < nodes.Count; i++)
        {
            if (nodes[i] is BranchNode b && nodes[i + 1] is JumpNode j && FollowsLabel(nodes, i + 2, b.Target))
            {
                b.Mnemonic = Opcodes.Invert(b.Mnemonic);
                b.Target = j.Target;
                nodes.RemoveAt(i + 1);
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>True if the label <paramref name="id"/> is among the labels starting at <paramref name="index"/>.</summary>
    private static bool FollowsLabel(List<Node> nodes, int index, int id)
    {
        for (int k = index; k < nodes.Count && nodes[k] is LabelNode l; k++)
        {
            if (l.Id == id) return true;
        }
        return false;
    }

    private static int IndexOfLabel(List<Node> nodes, int id) =>
        nodes.FindIndex(n => n is LabelNode l && l.Id == id);

    /// <summary>The first node that is not a label at or after the label <paramref name="id"/>.</summary>
    private static Node? CodeAt(List<Node> nodes, int id)
    {
        int k = IndexOfLabel(nodes, id);
        if (k < 0) return null;
        while (k < nodes.Count && nodes[k] is LabelNode) k++;
        return k < nodes.Count ? nodes[k] : null;
    }

    private static bool ThreadJumps(List<Node> nodes)
    {
        bool changed = false;
        foreach (var node in nodes)
        {
            int target = node switch { JumpNode j => j.Target, BranchNode b => b.Target, _ => -1 };
            if (target < 0) continue;
            int hops = 0;
            while (CodeAt(nodes, target) is JumpNode next && next != node && next.Target != target && hops++ < 16)
            {
                target = next.Target;
            }
            if (node is JumpNode jn && jn.Target != target) { jn.Target = target; changed = true; }
            else if (node is BranchNode bn && bn.Target != target) { bn.Target = target; changed = true; }
        }
        return changed;
    }

    private static bool JumpToReturn(List<Node> nodes)
    {
        bool changed = false;
        for (int i = 0; i < nodes.Count; i++)
        {
            if (nodes[i] is JumpNode j && CodeAt(nodes, j.Target) is ReturnNode r)
            {
                nodes[i] = new ReturnNode { Source = j.Source, Unit = j.Unit, Mnemonic = r.Mnemonic };
                changed = true;
            }
        }
        return changed;
    }

    private static bool JumpToNext(List<Node> nodes)
    {
        bool changed = false;
        for (int i = 0; i + 1 < nodes.Count; i++)
        {
            if (nodes[i] is JumpNode j && FollowsLabel(nodes, i + 1, j.Target))
            {
                nodes.RemoveAt(i);
                i--;
                changed = true;
            }
        }
        return changed;
    }

    private static bool TailCalls(List<Node> nodes)
    {
        bool changed = false;
        for (int i = 0; i + 1 < nodes.Count; i++)
        {
            if (nodes[i] is CallNode { Tail: false } c && nodes[i + 1] is ReturnNode { Mnemonic: "RTS" })
            {
                c.Tail = true;
                nodes.RemoveAt(i + 1);
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>
    /// Chooses short or long forms for jumps and branches so every one reaches its target.
    /// Addresses are relative to the method start; distances do not depend on where the method lands.
    /// </summary>
    public static void Relax(List<Node> nodes, bool hasBra)
    {
        foreach (var n in nodes)
        {
            if (n is JumpNode j && !hasBra) j.Long = true;
        }
        bool changed = true;
        while (changed)
        {
            changed = false;
            int address = 0;
            var labels = new Dictionary<int, int>();
            foreach (var n in nodes)
            {
                n.Address = address;
                if (n is LabelNode l) labels[l.Id] = address;
                address += n.Size;
            }
            foreach (var n in nodes)
            {
                switch (n)
                {
                    case JumpNode { Long: false } j:
                        if (!Reaches(n.Address + 2, labels[j.Target])) { j.Long = true; changed = true; }
                        break;
                    case BranchNode { Long: false } b:
                        int length = b.IsBitBranch ? 3 : 2;
                        if (!Reaches(n.Address + length, labels[b.Target])) { b.Long = true; changed = true; }
                        break;
                }
            }
        }
    }

    private static bool Reaches(int from, int to) => to - from is >= -128 and <= 127;
}

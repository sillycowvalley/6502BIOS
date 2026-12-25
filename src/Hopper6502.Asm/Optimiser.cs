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
                nodes[i] = new ReturnNode { Source = j.Source, Unit = j.Unit, Mnemonic = r.Mnemonic, Inlined = j.Inlined };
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
    /// A jump or branch that does not reach first looks for code in reach that does the same
    /// (another jump to the same place, the JMP of a long branch, an RTS, the same tail call)
    /// and goes there instead, as 65opt's code keeps intermediate jumps; only then is it made long.
    /// <c>noopt</c> methods pass no <paramref name="newLabel"/> and get plain long forms.
    /// Addresses are relative to the method start; distances do not depend on where the method lands.
    /// </summary>
    /// <param name="packed">Whether code that ends with a jump is an exit to share too (<see cref="Packer"/>).</param>
    public static void Relax(List<Node> nodes, bool hasBra, Func<int>? newLabel, bool packed = false)
    {
        foreach (var n in nodes)
        {
            if (n is JumpNode { Always: FlagValues.None } j && !hasBra) j.Long = true;
        }
        do
        {
            RelaxOnce(nodes, newLabel, packed);
        }
        while (newLabel != null && ShareExit(nodes, newLabel, packed));
    }

    private static void RelaxOnce(List<Node> nodes, Func<int>? newLabel, bool packed)
    {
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
                if (n is BranchNode { Long: true, JumpLabel: int id } lb) labels[id] = lb.Address + lb.ShortSize;
            }
            var insertions = new Dictionary<Node, int>();
            foreach (var n in nodes)
            {
                int from, target;
                switch (n)
                {
                    case JumpNode { Long: false } j: from = n.Address + 2; target = j.Target; break;
                    case BranchNode { Long: false } b: from = n.Address + b.ShortSize; target = b.Target; break;
                    default: continue;
                }
                if (Reaches(from, labels[target])) continue;
                int? via = newLabel == null ? null : Trampoline(nodes, labels, target, from, n, insertions, newLabel, packed);
                if (via != null)
                {
                    if (n is JumpNode jn) { if (packed) jn.Goal ??= jn.Target; jn.Target = via.Value; }
                    else if (n is BranchNode bn) { if (packed) bn.Goal ??= bn.Target; bn.Target = via.Value; }
                }
                else if (n is JumpNode jl) jl.Long = true;
                else if (packed && n is BranchNode over && CodeAt(nodes, target) is ReturnNode r)
                {
                    int next = newLabel!();                 // Bxx RTS → B!xx L; RTS; L:
                    Turn(over);
                    over.Target = next;
                    nodes.InsertRange(nodes.IndexOf(n) + 1, new Node[]
                    {
                        new ReturnNode { Source = n.Source, Unit = n.Unit, Mnemonic = r.Mnemonic, Inlined = n.Inlined },
                        new LabelNode { Source = n.Source, Unit = n.Unit, Id = next },
                    });
                    changed = true;
                    break;
                }
                else if (packed && Near(nodes, labels, (BranchNode)n, from) is JumpNode near)
                {
                    near.Long = true;                       // one byte there, where a JMP here is three
                    near.Target = near.Goal ?? near.Target;
                }
                else ((BranchNode)n).Long = true;
                changed = true;
            }
            foreach (var (node, id) in insertions)
            {
                nodes.Insert(nodes.IndexOf(node), new LabelNode { Source = node.Source, Unit = node.Unit, Id = id });
            }
        }
    }

    /// <summary>
    /// Finds code in reach of <paramref name="from"/> that has the same effect as the code at
    /// <paramref name="target"/>, and returns a label for it, or null.
    /// </summary>
    private static int? Trampoline(List<Node> nodes, Dictionary<int, int> labels, int target, int from, Node self,
        Dictionary<Node, int> insertions, Func<int> newLabel, bool packed)
    {
        // packed: two labels at one place are one target; and a jump does not go by way of one that goes by way of another
        bool Same(int a, int b) => a == b || (packed && labels.TryGetValue(a, out int x) && labels.TryGetValue(b, out int y) && x == y);
        var effect = CodeAt(nodes, target);
        Node? best = null;
        int bestAddress = 0;
        foreach (var n in nodes)
        {
            if (n == self || n == effect) continue;
            int at;
            bool same = (effect, n) switch
            {
                (_, JumpNode j) when Same(j.Goal ?? j.Target, target) => (j.Goal == null || self is BranchNode) && j.Serves(Known(self)),
                (_, BranchNode { Long: true } b) when Same(b.Goal ?? b.Target, target) => true,
                (JumpNode e, JumpNode j) => Same(j.Goal ?? j.Target, e.Goal ?? e.Target) && (j.Goal == null || self is BranchNode) && j.Serves(Known(self)),
                (JumpNode e, BranchNode { Long: true } b) => Same(b.Goal ?? b.Target, e.Goal ?? e.Target),
                (ReturnNode e, ReturnNode r) => r.Mnemonic == e.Mnemonic,
                (CallNode { Tail: true } e, CallNode { Tail: true } c) => c.Method == e.Method,   // a call that returns here is not one
                _ => false,
            };
            if (!same) continue;
            at = n is BranchNode lb ? lb.Address + lb.ShortSize : n.Address;
            if (!Reaches(from, at)) continue;
            if (best == null || Math.Abs(at - from) < Math.Abs(bestAddress - from)) { best = n; bestAddress = at; }
        }
        if (best == null) return null;
        if (best is BranchNode branch)
        {
            branch.JumpLabel ??= newLabel();
            return branch.JumpLabel;
        }
        if (!insertions.TryGetValue(best, out int id))
        {
            id = newLabel();
            insertions[best] = id;
        }
        return id;
    }

    /// <summary>
    /// For the 6502: the nearest jump in reach to where a branch that does not reach goes, that would serve it as a JMP but is
    /// a branch on a flag that is not known here; or null.
    /// </summary>
    private static JumpNode? Near(List<Node> nodes, Dictionary<int, int> labels, BranchNode branch, int from)
    {
        int? Place(int id) => labels.TryGetValue(id, out int at) ? at : null;
        int? to = Place(branch.Goal ?? branch.Target);
        return to == null ? null : nodes.OfType<JumpNode>().Where(j => !j.Long && Place(j.Goal ?? j.Target) == to && Reaches(from, j.Address))
            .MinBy(j => Math.Abs(j.Address - from));
    }

    private static bool Reaches(int from, int to) => to - from is >= -128 and <= 127;

    /// <summary>Turns a branch round: what was known where it went is not so where it goes now, but for a carry it does not look at.</summary>
    private static void Turn(BranchNode b)
    {
        b.Known &= b.Mnemonic is "BCC" or "BCS" ? FlagValues.None : JumpNode.Carry;
        b.Mnemonic = Opcodes.Invert(b.Mnemonic);
    }

    /// <summary>The flags where a jump or branch goes.</summary>
    private static FlagValues Known(Node n) => n switch { JumpNode j => j.Known, BranchNode b => b.Known, _ => FlagValues.None };

    /// <summary>
    /// Bxx L; exit; L: → B!xx M, where M is an identical copy of the exit elsewhere in reach. An
    /// exit is RTS (or RTI), a tail call, or one instruction without a label reference (CLC, SEC,
    /// LDA #n ...) before either: error exits such as <c>if (NC) { CLC return; }</c> or
    /// <c>LDA # ErrorID.X; Error(); return;</c> repeated in a method keep one copy. Makes one
    /// change on the laid-out code; returns true if it did (the caller lays it out again).
    /// </summary>
    private static bool ShareExit(List<Node> nodes, Func<int> newLabel, bool packed)
    {
        // from the end, and to the last copy in reach: later exits go first, so the copies left
        // are the ones the others share
        for (int i = nodes.Count - 3; i >= 0; i--)
        {
            if (nodes[i] is not BranchNode { Long: false } b) continue;
            int s = i + 1;
            int length = ExitLength(nodes, s, packed);
            if (length == 0 || !FollowsLabel(nodes, s + length, b.Target)) continue;
            int removed = 0;
            for (int k = s; k < s + length; k++) removed += nodes[k].Size;
            int from = b.Address + b.ShortSize;
            for (int m = nodes.Count - length; m >= 0; m--)
            {
                if (m + length > s && m < s + length) continue;          // the exit itself
                if (ExitLength(nodes, m, packed) != length) continue;
                bool same = true;
                for (int k = 0; k < length && same; k++) same = Same(nodes[s + k], nodes[m + k]);
                if (!same) continue;
                int at = nodes[m].Address - (m > s ? removed : 0);
                if (!Reaches(from, at)) continue;
                int label;
                if (m > 0 && nodes[m - 1] is LabelNode existing) label = existing.Id;
                else
                {
                    label = newLabel();
                    nodes.Insert(m, new LabelNode { Source = nodes[m].Source, Unit = nodes[m].Unit, Id = label });
                    if (m < s) s++;
                }
                Turn(b);
                b.Target = label;
                nodes.RemoveRange(s, length);
                return true;
            }
        }
        return false;
    }

    /// <summary>The number of nodes of an exit starting at <paramref name="index"/>, or 0.</summary>
    private static int ExitLength(List<Node> nodes, int index, bool packed)
    {
        bool Final(Node n) => n is ReturnNode || n is CallNode { Tail: true } || (packed && n is JumpNode j && j.Serves(FlagValues.None));
        if (index >= nodes.Count) return 0;
        if (Final(nodes[index])) return 1;
        if (index + 1 < nodes.Count && nodes[index] is InstructionNode
            {
                Mode: Mode.Implied or Mode.Accumulator or Mode.Immediate, Mnemonic: not ("RTS" or "RTI" or "STP" or "BRA" or "JMP" or "PHA" or "PHX" or "PHY" or "PHP")
            } && Final(nodes[index + 1]))
        {
            return 2;
        }
        return 0;
    }

    private static bool Same(Node a, Node b) => (a, b) switch
    {
        (ReturnNode x, ReturnNode y) => x.Mnemonic == y.Mnemonic,
        (CallNode x, CallNode y) => x.Tail && y.Tail && x.Method == y.Method,
        (JumpNode x, JumpNode y) => x.Target == y.Target,
        (InstructionNode x, InstructionNode y) => x.Mnemonic == y.Mnemonic && x.Mode == y.Mode && x.Unit == y.Unit
            && (x.Operand == null ? y.Operand == null : y.Operand != null && SameExpr(x.Operand, y.Operand)),
        _ => false,
    };

    private static bool SameExpr(Expr a, Expr b) => (a, b) switch
    {
        (NumberExpr x, NumberExpr y) => x.Value == y.Value,
        (NameExpr x, NameExpr y) => x.Start.Text == y.Start.Text,
        (UnaryExpr x, UnaryExpr y) => x.Op == y.Op && SameExpr(x.Operand, y.Operand),
        (BinaryExpr x, BinaryExpr y) => x.Op == y.Op && SameExpr(x.Left, y.Left) && SameExpr(x.Right, y.Right),
        _ => false,
    };
}

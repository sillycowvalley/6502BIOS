using System.Text;

namespace Hopper6502.Hopper.Compiler;

/// <summary>How a jump decides: always, on the popped value, or on two popped values compared.</summary>
public enum JumpKind { Always, IfZero, IfNotZero, Compare, CompareLocal, IncrementCompareLocal, AddCompareLocal, ArrayIfZero, AddWideIncrementCompareLocal, StoreAlways, CompareLocals }

/// <summary>
/// One function's code as the compiler makes it: instructions, labels and jumps whose short or long
/// form is chosen once the code is complete (<see cref="Relax"/>), written out as vasm source.
/// </summary>
public sealed class Emitter
{
    private abstract record Item;

    private sealed record LabelItem(string Name) : Item;

    private sealed record OpItem(OpCode Op, string? Operand, SourcePlace? Place) : Item
    {
        /// <summary>A byte array's element at an index the compiler proved in range: the U forms may take it.</summary>
        public bool InRange { get; init; }
    }

    private sealed record JumpItem(JumpKind Kind, OpCode Compare, string Label, SourcePlace? Place) : Item
    {
        public bool Long { get; set; }

        /// <summary>A CompareLocal's (and an IncrementCompareLocal's) local slot and constant; a StoreAlways's local, stored into before the jump.</summary>
        public string Local { get; set; } = "";
        public int Constant { get; init; }

        /// <summary>An AddCompareLocal's other local, added to <see cref="Local"/> before the test.</summary>
        public string Addend { get; set; } = "";
    }

    /// <summary>A place where every object slot is let go: filled in by <see cref="Finish"/>.</summary>
    private sealed record ReleaseItem(SourcePlace? Place) : Item;

    private readonly List<Item> items = new();
    private int labels;

    public string Name { get; }

    /// <summary>Where in the source the next instructions come from, for the line map.</summary>
    public SourcePlace? Place { get; set; }

    public Emitter(string name) { Name = name; }

    /// <summary>
    /// A debug build's: the operand of the LINE that starts a source line (the file's number times
    /// 2048 plus the line), or null for no LINE instructions (a plain build).
    /// </summary>
    public Func<SourcePlace, int>? LineWord { get; set; }

    private int lastLine = -1;

    // a debug build: LINE before the first instruction of each source line the code moves to
    private void MarkLine()
    {
        if (LineWord == null || Place == null) return;
        int word = LineWord(Place);
        if (word == lastLine) return;
        lastLine = word;
        items.Add(new OpItem(OpCode.LINE, word.ToString(), Place));
    }

    public string NewLabel() => "L" + (++labels);

    /// <summary>Whether an instruction names this (a global's label among its operands, or an array's in a fused jump).</summary>
    public bool Mentions(string name) => items.Any(item => item switch
    {
        OpItem { Operand: { } operand } => operand.Split(' ').Contains(name),
        JumpItem j => j.Addend.Split(' ').Contains(name),
        _ => false,
    });

    public void Label(string name) => items.Add(new LabelItem(name));

    // set while OpInRange emits: the array instruction's index is proved in range
    private bool inRange;

    /// <summary>AGETGLB or ASETGLB at a local index the compiler proved in range: fused, they need no bounds test.</summary>
    public void OpInRange(OpCode op, string operand)
    {
        inRange = true;
        int count = items.Count;
        Op(op, operand);
        inRange = false;
        if (items.Count > count && items[^1] is OpItem { Op: OpCode.AGETGLB } get) items[^1] = get with { InRange = true };
    }

    public void Op(OpCode op, string? operand = null)
    {
        if ((OpCodes.OperandOf(op) == Operand.None) != (operand == null))
            throw new InvalidOperationException($"{op} and its operand");
        if (op != OpCode.ENTER) MarkLine();      // a method is entered at its first statement's line
        // two locals pushed one after the other: one instruction
        if (op == OpCode.PUSHL && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHL } previous)
        {
            items[^1] = previous with { Op = OpCode.PUSHL2, Operand = previous.Operand + " " + operand };
            return;
        }
        // a local copied into a local: one instruction
        if (op == OpCode.STL && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHL } source)
        {
            items[^1] = source with { Op = OpCode.MOVL, Operand = source.Operand + " " + operand };
            return;
        }
        // a local, then a byte added or taken away: one instruction
        if (op is OpCode.ADDI or OpCode.ADDUI or OpCode.SUBI or OpCode.SUBUI && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHL } local)
        {
            var fused = op switch
            {
                OpCode.ADDI => OpCode.PADDI,
                OpCode.ADDUI => OpCode.PADDUI,
                OpCode.SUBI => OpCode.PSUBI,
                _ => OpCode.PSUBUI,
            };
            items[^1] = local with { Op = fused, Operand = local.Operand + " " + operand };
            return;
        }
        // two locals, then multiplied or divided: one instruction
        if (op is OpCode.MUL or OpCode.DIV && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHL2 } two)
        {
            items[^1] = two with { Op = op == OpCode.MUL ? OpCode.MULLL : OpCode.DIVLL };
            return;
        }
        // a long local (a float), then added, taken away or multiplied by: one instruction
        if (op is OpCode.FADD or OpCode.FSUB or OpCode.FMUL && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHLL } f)
        {
            items[^1] = f with { Op = op == OpCode.FADD ? OpCode.FADDL : op == OpCode.FSUB ? OpCode.FSUBL : OpCode.FMULL };
            return;
        }
        // a byte, then divided by: one instruction
        if (op == OpCode.DIV && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHIB } divisor)
        {
            items[^1] = divisor with { Op = OpCode.DIVIB };
            return;
        }
        // a byte constant stored in a global array's element: one instruction (the sieve's flag[k] = false)
        if (op is OpCode.ASETGL or OpCode.ASETGLB && items.Count > 0 && items[^1] is OpItem { Op: OpCode.PUSHI0 or OpCode.PUSHI1 or OpCode.PUSHIB } value)
        {
            string v = value.Op == OpCode.PUSHI0 ? "0" : value.Op == OpCode.PUSHI1 ? "1" : value.Operand!;
            items[^1] = new OpItem(op == OpCode.ASETGLB ? (inRange ? OpCode.ASETGLIBU : OpCode.ASETGLIB) : OpCode.ASETGLI, v + " " + operand, value.Place);
            return;
        }
        // long local += int local: PUSHLL s, PUSHL j, WIDEN, ADDL, STLL s as one instruction
        if (op == OpCode.STLL && items.Count >= 4 && items[^4] is OpItem { Op: OpCode.PUSHLL } sum && sum.Operand == operand
            && items[^3] is OpItem { Op: OpCode.PUSHL } addend && items[^2] is OpItem { Op: OpCode.WIDEN } && items[^1] is OpItem { Op: OpCode.ADDL })
        {
            items.RemoveRange(items.Count - 4, 4);
            items.Add(new OpItem(OpCode.ADDLW, operand + " " + addend.Operand, sum.Place));
            return;
        }
        items.Add(new OpItem(op, operand, Place));
    }

    public void Op(OpCode op, int operand) => Op(op, operand.ToString());

    /// <summary>Jumps to the label: always, if the popped value is zero or not, or by a compare-and-jump.</summary>
    public void Jump(JumpKind kind, string label, OpCode compare = OpCode.HALT)
    {
        MarkLine();
        // a byte array's element tested and jumped on, never pushed (the sieve's scan): AGETGLBJZB
        if (kind == JumpKind.IfZero && items.Count > 0 && items[^1] is OpItem { Op: OpCode.AGETGLB } element)
        {
            items[^1] = new JumpItem(JumpKind.ArrayIfZero, element.InRange ? OpCode.AGETGLBJZBU : OpCode.AGETGLBJZB, label, element.Place) { Addend = element.Operand! };
            return;
        }
        items.Add(new JumpItem(kind, compare, label, Place));
    }

    /// <summary>Jumps when the local in <paramref name="slot"/> compares with the constant: a JxxLI (<paramref name="compare"/>).</summary>
    public void JumpLocal(OpCode compare, string slot, int constant, string label)
    {
        MarkLine();
        items.Add(new JumpItem(JumpKind.CompareLocal, compare, label, Place) { Local = slot, Constant = constant });
    }

    public void ReleaseAll() => items.Add(new ReleaseItem(Place));

    /// <summary>Where the next item goes (a for loop's entry jump, for <see cref="FuseLoopStep"/>).</summary>
    public int Count => items.Count;

    /// <summary>
    /// A for loop whose step is INCL x and whose test is JLELI x on the same local, with the jump
    /// at <paramref name="entry"/> into its test: the test goes first, turned round (JGTLI to
    /// <paramref name="end"/>), and the step and test at the bottom become one INCJLELI.
    /// </summary>
    public void FuseLoopStep(int entry, string test, string end)
    {
        if (items.Count < 3 || items[^1] is not JumpItem { Kind: JumpKind.CompareLocal, Compare: OpCode.JLELI } j
            || items[^2] is not LabelItem { Name: var at } || at != test
            || items[^3] is not OpItem { Op: OpCode.INCL } step || step.Operand != j.Local
            || items[entry] is not JumpItem { Kind: JumpKind.Always } go || go.Label != test)
            return;
        items[entry] = new JumpItem(JumpKind.CompareLocal, OpCode.JGTLI, end, go.Place) { Local = j.Local, Constant = j.Constant };
        items.RemoveRange(items.Count - 3, 3);
        items.Add(new JumpItem(JumpKind.IncrementCompareLocal, OpCode.JLELI, j.Label, step.Place) { Local = j.Local, Constant = j.Constant });
    }

    /// <summary>The compare-and-jump on a local that jumps when this one does not.</summary>
    /// <summary>A two-word compare-and-jump's inverse.</summary>
    private static OpCode WordInverse(OpCode jump) => jump switch
    {
        OpCode.JEQ => OpCode.JNE,
        OpCode.JNE => OpCode.JEQ,
        OpCode.JLT => OpCode.JGE,
        OpCode.JGE => OpCode.JLT,
        OpCode.JLE => OpCode.JGT,
        OpCode.JGT => OpCode.JLE,
        OpCode.JLTU => OpCode.JGEU,
        OpCode.JGEU => OpCode.JLTU,
        OpCode.JLEU => OpCode.JGTU,
        _ => OpCode.JLEU,
    };

    private static OpCode Inverse(OpCode jump) => jump switch
    {
        OpCode.JEQLI => OpCode.JNELI,
        OpCode.JNELI => OpCode.JEQLI,
        OpCode.JLTLI => OpCode.JGELI,
        OpCode.JGELI => OpCode.JLTLI,
        OpCode.JLELI => OpCode.JGTLI,
        OpCode.JGTLI => OpCode.JLELI,
        OpCode.JLTULI => OpCode.JGEULI,
        OpCode.JGEULI => OpCode.JLTULI,
        OpCode.JLEULI => OpCode.JGTULI,
        _ => OpCode.JLEULI,
    };

    /// <summary>
    /// Loop rotation (Reggie-16's h2): a while loop whose test is one compare-and-jump on a local,
    /// with the jump at <paramref name="entry"/> into its <paramref name="test"/> (and nothing else
    /// jumping there), gets the test turned round at the top, to <paramref name="end"/>, so the
    /// loop's body runs straight into its test at the bottom. A body ending in ADDLL on the tested
    /// local then makes one ADDLLJLELI with a JLELI test.
    /// </summary>
    public void RotateLoop(int entry, string test, string end)
    {
        if (items.Count < 2 || items[^1] is not JumpItem { Kind: JumpKind.CompareLocal } j
            || items[^2] is not LabelItem { Name: var at } || at != test
            || items[entry] is not JumpItem { Kind: JumpKind.Always } go || go.Label != test)
            return;
        for (int i = entry + 1; i < items.Count; i++)
            if (items[i] is JumpItem other && other.Label == test) return;     // a continue: the test keeps its label
        items[entry] = new JumpItem(JumpKind.CompareLocal, Inverse(j.Compare), end, go.Place) { Local = j.Local, Constant = j.Constant };
        items.RemoveAt(items.Count - 2);
        if (j.Compare == OpCode.JLELI && items.Count >= 2 && items[^2] is OpItem { Op: OpCode.ADDLL, Operand: { } add } step
            && add.Split(' ')[0] == j.Local)
        {
            items.RemoveRange(items.Count - 2, 2);
            items.Add(new JumpItem(JumpKind.AddCompareLocal, OpCode.JLELI, j.Label, step.Place) { Local = j.Local, Constant = j.Constant, Addend = add.Split(' ')[1] });
        }
    }

    /// <summary>
    /// After <see cref="Finish"/>, before <see cref="Relax"/>: code no path reaches (after a jump or a
    /// return, up to the next label) goes, and a jump to a label whose code is an unconditional jump
    /// goes straight to that jump's target (Reggie-16's h2).
    /// </summary>
    public void Optimise()
    {
        // a long sum's loop: ADDLW, then the loop's INCJLELI (only an unused label between them), as one
        var targets = items.OfType<JumpItem>().Select(j => j.Label).ToHashSet();
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i] is not OpItem { Op: OpCode.ADDLW } sum) continue;
            int k = i + 1;
            while (k < items.Count && items[k] is LabelItem label && !targets.Contains(label.Name)) k++;
            if (k < items.Count && items[k] is JumpItem { Kind: JumpKind.IncrementCompareLocal } step)
            {
                items[k] = new JumpItem(JumpKind.AddWideIncrementCompareLocal, OpCode.JLELI, step.Label, sum.Place)
                    { Local = step.Local, Constant = step.Constant, Addend = sum.Operand! };
                items.RemoveAt(i);
            }
        }

        for (int i = 0; i < items.Count; i++)
        {
            bool ends = items[i] is OpItem { Op: OpCode.RET or OpCode.RET1 or OpCode.RET2 or OpCode.RETL or OpCode.HALT } or JumpItem { Kind: JumpKind.Always };
            if (!ends) continue;
            int k = i + 1;
            while (k < items.Count && items[k] is not LabelItem) k++;
            items.RemoveRange(i + 1, k - i - 1);
        }
        var first = new Dictionary<string, Item?>();
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i] is not LabelItem l) continue;
            int k = i + 1;
            while (k < items.Count && items[k] is LabelItem) k++;
            first[l.Name] = k < items.Count ? items[k] : null;
        }
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i] is not JumpItem j) continue;
            for (int hops = 0; hops < 8 && first.GetValueOrDefault(j.Label) is JumpItem { Kind: JumpKind.Always } next && next != items[i]; hops++)
                items[i] = j = j with { Label = next.Label };
        }
        FuseNeighbours();
    }

    /// <summary>
    /// The fused forms the opcode audit found common in ordinary programs, made last from instructions
    /// next to each other (no label between): ADD STL (ADDSTL), STL PUSHL2 (STLPUSHL2), STL and an
    /// unconditional jump (STLJMPB, or STL and JMP out of reach), PUSHL CALL (PUSHLCALL), PUSHI0 RET1 (RET0).
    /// </summary>
    // the RET1 after the labels from k on, if that is what follows them
    private OpItem? ReturnAfterLabels(int k)
    {
        while (k < items.Count && items[k] is LabelItem) k++;
        return k < items.Count && items[k] is OpItem { Op: OpCode.RET1 } ret ? ret : null;
    }

    // JLTULL and JLEULL stand for PUSHL2 and these
    private static OpCode WordCompareOf(OpCode fused) => fused == OpCode.JLTULL ? OpCode.JLTU : OpCode.JLEU;

    private void FuseNeighbours()
    {
        for (int i = 0; i + 1 < items.Count; i++)
        {
            var next = items[i + 1];
            switch (items[i])
            {
                case OpItem { Op: OpCode.ADD } add when next is OpItem { Op: OpCode.STL } store:
                    items[i] = add with { Op = OpCode.ADDSTL, Operand = store.Operand };
                    items.RemoveAt(i + 1);
                    break;
                case OpItem { Op: OpCode.STL } store when next is OpItem { Op: OpCode.PUSHL2 } two:
                    items[i] = store with { Op = OpCode.STLPUSHL2, Operand = store.Operand + " " + two.Operand };
                    items.RemoveAt(i + 1);
                    break;
                case OpItem { Op: OpCode.STL } store when next is JumpItem { Kind: JumpKind.Always } go:
                    items[i] = new JumpItem(JumpKind.StoreAlways, OpCode.STLJMPB, go.Label, store.Place) { Local = store.Operand! };
                    items.RemoveAt(i + 1);
                    break;
                case OpItem { Op: OpCode.PUSHL } local when next is OpItem { Op: OpCode.CALL } call:
                    items[i] = local with { Op = OpCode.PUSHLCALL, Operand = local.Operand + " " + call.Operand };
                    items.RemoveAt(i + 1);
                    break;
                case OpItem { Op: OpCode.PUSHI0 } zero when next is OpItem { Op: OpCode.RET1 } ret:
                    items[i] = zero with { Op = OpCode.RET0, Operand = ret.Operand };
                    items.RemoveAt(i + 1);
                    break;
                // 0 or a local returned through a label others jump to with their value: the
                // fused return before the label, the RET1 kept after it for the jumps
                case OpItem { Op: OpCode.PUSHI0 or OpCode.PUSHL } value when next is LabelItem && ReturnAfterLabels(i + 1) is { } shared:
                    items[i] = value.Op == OpCode.PUSHI0
                        ? value with { Op = OpCode.RET0, Operand = shared.Operand }
                        : value with { Op = OpCode.RETL, Operand = value.Operand + " " + shared.Operand };
                    break;
                // two locals compared and jumped on, unsigned < and <=
                case OpItem { Op: OpCode.PUSHL2 } two when next is JumpItem { Kind: JumpKind.Compare, Compare: OpCode.JLTU or OpCode.JLEU } test:
                    items[i] = new JumpItem(JumpKind.CompareLocals, test.Compare == OpCode.JLTU ? OpCode.JLTULL : OpCode.JLEULL, test.Label, two.Place) { Local = two.Operand! };
                    items.RemoveAt(i + 1);
                    break;
            }
        }
    }

    /// <summary>Whether the last thing emitted ends the code's flow (a return, a jump).</summary>
    public bool EndsFlow =>
        items.Count > 0 && (items[^1] is OpItem { Op: OpCode.RET or OpCode.RET1 or OpCode.RET2 or OpCode.RETL or OpCode.HALT }
            or JumpItem { Kind: JumpKind.Always });

    /// <summary>
    /// Completes the function once its locals are known: puts the instructions that let go of the
    /// object slots where <see cref="ReleaseAll"/> stood, and makes each operand "@k" (an argument's
    /// slot, k past the locals) the slot's number.
    /// </summary>
    public void Finish(int locals, IReadOnlyList<string> objectSlots)
    {
        for (int i = items.Count - 1; i >= 0; i--)
        {
            if (items[i] is ReleaseItem r)
            {
                items.RemoveAt(i);
                items.InsertRange(i, objectSlots.Select(s => (Item)new OpItem(OpCode.RELL, s, r.Place)));
            }
        }
        string Slot(string operand)
        {
            if (!operand.StartsWith('@')) return operand;
            int slot = locals + int.Parse(operand[1..]);
            if (slot > 255) throw new HopperException(null, $"{Name}: more than 255 slots of locals and arguments");
            return slot.ToString();
        }
        for (int i = 0; i < items.Count; i++)
        {
            if (items[i] is OpItem { Operand: { } operand } o && operand.Contains('@'))
                items[i] = o with { Operand = string.Join(" ", operand.Split(' ').Select(Slot)) };
            else if (items[i] is JumpItem { Kind: JumpKind.CompareLocal or JumpKind.IncrementCompareLocal or JumpKind.AddCompareLocal } j)
            {
                j.Local = Slot(j.Local);
                if (j.Kind == JumpKind.AddCompareLocal) j.Addend = Slot(j.Addend);
            }
            else if (items[i] is JumpItem { Kind: JumpKind.ArrayIfZero } a)
                a.Addend = string.Join(" ", a.Addend.Split(' ').Select(Slot));
        }
        // a local returned: PUSHL x and RET1 n as one instruction (the frame's size is known now)
        for (int i = items.Count - 1; i > 0; i--)
        {
            if (items[i] is OpItem { Op: OpCode.RET1 } ret && items[i - 1] is OpItem { Op: OpCode.PUSHL } local)
            {
                items[i - 1] = local with { Op = OpCode.RETL, Operand = local.Operand + " " + ret.Operand };
                items.RemoveAt(i);
            }
        }
    }

    private static OpCode ShortOf(JumpItem j) => j.Kind switch
    {
        JumpKind.Always => OpCode.JMPB,
        JumpKind.IfZero => OpCode.JZB,
        JumpKind.IfNotZero => OpCode.JNZB,
        _ => j.Compare,
    };

    private static int SizeOf(Item item) => item switch
    {
        OpItem o => OpCodes.SizeOf(o.Op),
        JumpItem { Kind: JumpKind.CompareLocal, Long: false } j => OpCodes.SizeOf(j.Compare),
        JumpItem { Kind: JumpKind.CompareLocal } j => OpCodes.SizeOf(Inverse(j.Compare)) + 3,     // the inverse over a JMP
        JumpItem { Kind: JumpKind.IncrementCompareLocal, Long: false } => 5,
        JumpItem { Kind: JumpKind.IncrementCompareLocal } => 5 + 2 + 3,      // to a JMP beside it, a JMPB round it
        JumpItem { Kind: JumpKind.AddCompareLocal, Long: false } => 7,
        JumpItem { Kind: JumpKind.AddCompareLocal } => 7 + 2 + 3,
        JumpItem { Kind: JumpKind.AddWideIncrementCompareLocal, Long: false } => 7,
        JumpItem { Kind: JumpKind.AddWideIncrementCompareLocal } => 3 + 5 + 2 + 3,      // ADDLW, then INCJLELI's island
        JumpItem { Kind: JumpKind.ArrayIfZero, Long: false } j => OpCodes.SizeOf(j.Compare),
        JumpItem { Kind: JumpKind.ArrayIfZero } => OpCodes.SizeOf(OpCode.AGETGLB) + OpCodes.SizeOf(OpCode.JZ),
        JumpItem { Long: false } j => OpCodes.SizeOf(ShortOf(j)),
        JumpItem { Kind: JumpKind.Compare } j => OpCodes.SizeOf(WordInverse(j.Compare)) + 3,   // the inverse over a JMP
        JumpItem { Kind: JumpKind.IfNotZero } => OpCodes.SizeOf(OpCode.JNZ),
        JumpItem { Kind: JumpKind.StoreAlways } => OpCodes.SizeOf(OpCode.STL) + OpCodes.SizeOf(OpCode.JMP),
        JumpItem { Kind: JumpKind.CompareLocals } j => OpCodes.SizeOf(OpCode.PUSHL2) + OpCodes.SizeOf(WordInverse(WordCompareOf(j.Compare))) + 3,
        JumpItem => 3,
        _ => 0,
    };

    /// <summary>Chooses each jump's form: short where its target is in reach, long where not.</summary>
    public void Relax()
    {
        bool changed = true;
        while (changed)
        {
            changed = false;
            var at = new Dictionary<string, int>();
            int pc = 0;
            var places = new int[items.Count];
            for (int i = 0; i < items.Count; i++)
            {
                places[i] = pc;
                if (items[i] is LabelItem l) at[l.Name] = pc;
                pc += SizeOf(items[i]);
            }
            for (int i = 0; i < items.Count; i++)
            {
                if (items[i] is not JumpItem { Long: false } j) continue;
                int offset = at[j.Label] - (places[i] + SizeOf(j));
                if (offset is < -128 or > 127)
                {
                    j.Long = true;
                    changed = true;
                }
            }
        }
    }

    /// <summary>The function as vasm source; <paramref name="places"/> takes each line's source place.</summary>
    public void Write(StringBuilder sb, bool isMain, List<SourcePlace?> places)
    {
        sb.Append(isMain ? ".MAIN" : ".FUNC " + Name).Append('\n');
        places.Add(null);
        SourcePlace? line = null;
        int islands = 0;
        foreach (var item in items)
        {
            switch (item)
            {
                case LabelItem l:
                    sb.Append(l.Name).Append(":\n");
                    places.Add(null);
                    break;
                case OpItem o:
                    Instruction(o.Op.ToString(), o.Operand, o.Place);
                    break;
                case JumpItem { Kind: JumpKind.CompareLocal, Long: false } j:
                    Instruction(j.Compare.ToString(), $"{j.Local} {j.Constant} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.IncrementCompareLocal, Long: false } j:
                    Instruction("INCJLELI", $"{j.Local} {j.Constant} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.AddCompareLocal, Long: false } j:
                    Instruction("ADDLLJLELI", $"{j.Local} {j.Addend} {j.Constant} {j.Label}", j.Place);
                    break;
                // a fused jump out of reach keeps its fused form: a loop's step and test jump to a JMP
                // beside them (a JMPB round it when the loop ends); a compare's inverse jumps over a JMP
                case JumpItem { Kind: JumpKind.AddWideIncrementCompareLocal, Long: false } j:
                    Instruction("ADDLWINCJLELI", $"{j.Addend} {j.Local} {j.Constant} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.AddWideIncrementCompareLocal } j:
                    Instruction("ADDLW", j.Addend, j.Place);
                    Instruction("INCJLELI", $"{j.Local} {j.Constant} F{++islands}", j.Place);
                    Island(j, islands);
                    break;
                case JumpItem { Kind: JumpKind.CompareLocals, Long: false } j:
                    Instruction(j.Compare.ToString(), $"{j.Local} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.CompareLocals } j:
                    Instruction("PUSHL2", j.Local, j.Place);
                    Instruction(WordInverse(WordCompareOf(j.Compare)).ToString(), $"F{++islands}", j.Place);
                    Instruction("JMP", j.Label, j.Place);
                    Label($"F{islands}");
                    break;
                case JumpItem { Kind: JumpKind.StoreAlways, Long: false } j:
                    Instruction("STLJMPB", $"{j.Local} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.StoreAlways } j:
                    Instruction("STL", j.Local, j.Place);
                    Instruction("JMP", j.Label, j.Place);
                    break;
                case JumpItem { Kind: JumpKind.ArrayIfZero, Long: false } j:
                    Instruction(j.Compare.ToString(), $"{j.Addend} {j.Label}", j.Place);
                    break;
                case JumpItem { Kind: JumpKind.ArrayIfZero } j:
                    Instruction("AGETGLB", j.Addend, j.Place);
                    Instruction("JZ", j.Label, j.Place);
                    break;
                case JumpItem { Kind: JumpKind.AddCompareLocal } j:
                    Instruction("ADDLLJLELI", $"{j.Local} {j.Addend} {j.Constant} F{++islands}", j.Place);
                    Island(j, islands);
                    break;
                case JumpItem { Kind: JumpKind.IncrementCompareLocal } j:
                    Instruction("INCJLELI", $"{j.Local} {j.Constant} F{++islands}", j.Place);
                    Island(j, islands);
                    break;
                case JumpItem { Kind: JumpKind.CompareLocal } j:
                    Instruction(Inverse(j.Compare).ToString(), $"{j.Local} {j.Constant} F{++islands}", j.Place);
                    Instruction("JMP", j.Label, j.Place);
                    Label($"F{islands}");
                    break;
                case JumpItem j when !j.Long:
                    Instruction(ShortOf(j).ToString(), j.Label, j.Place);
                    break;
                case JumpItem j:
                    switch (j.Kind)
                    {
                        case JumpKind.Always: Instruction("JMP", j.Label, j.Place); break;
                        case JumpKind.IfZero: Instruction("JZ", j.Label, j.Place); break;
                        case JumpKind.IfNotZero: Instruction("JNZ", j.Label, j.Place); break;
                        default:
                            Instruction(WordInverse(j.Compare).ToString(), $"F{++islands}", j.Place);
                            Instruction("JMP", j.Label, j.Place);
                            Label($"F{islands}");
                            break;
                    }
                    break;
            }
        }

        void Island(JumpItem j, int n)
        {
            Instruction("JMPB", $"G{n}", j.Place);
            Label($"F{n}");
            Instruction("JMP", j.Label, j.Place);
            Label($"G{n}");
        }

        void Label(string name)
        {
            sb.Append(name).Append(":\n");
            places.Add(null);
        }

        void Instruction(string op, string? operand, SourcePlace? source)
        {
            sb.Append("    ").Append(op);
            if (operand != null) sb.Append(' ').Append(operand);
            if (source != null && source != line)
            {
                sb.Append("    ; ").Append(Path.GetFileName(source.File)).Append(' ').Append(source.Line);
                line = source;
            }
            sb.Append('\n');
            places.Add(source);
        }
    }
}

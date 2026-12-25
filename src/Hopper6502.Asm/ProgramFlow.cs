using System.Numerics;

namespace Hopper6502.Asm;

/// <summary>The registers and flags an instruction reads or writes.</summary>
[Flags]
internal enum Regs : byte
{
    None = 0,
    A = 1,
    X = 2,
    Y = 4,
    N = 8,
    Z = 16,
    C = 32,
    V = 64,
    NZ = N | Z,
    Flags = N | Z | C | V,
    All = A | X | Y | Flags,

    /// <summary>What code outside the program may be given: its arguments, in the registers and the carry.</summary>
    Arguments = A | X | Y | C,
}

/// <summary>What the rest of the program does with the packed code.</summary>
internal sealed class Surroundings
{
    /// <summary>
    /// The methods that something other than the packed code may call: the interrupt handlers and what a program exports; those whose address
    /// is used, other than by a JMP [table, X]; those that a method that is not packed calls.
    /// </summary>
    public required HashSet<MethodInfo> Callers { get; init; }

    /// <summary>The tables that the program may write to.</summary>
    public required HashSet<ConstInfo> Written { get; init; }

    /// <summary>There is a SED.</summary>
    public required bool Decimal { get; init; }
}

/// <summary>A set of zero page addresses.</summary>
internal struct ZeroPageSet
{
    private ulong w0, w1, w2, w3;

    public static readonly ZeroPageSet Everything = new() { w0 = ulong.MaxValue, w1 = ulong.MaxValue, w2 = ulong.MaxValue, w3 = ulong.MaxValue };

    /// <summary>What is an applet's own: the BIOS leaves it alone.</summary>
    public static readonly ZeroPageSet Applets = Range(0x59, 0xDF);
    public static readonly ZeroPageSet NotApplets = Everything - Applets;

    private static ZeroPageSet Range(int from, int to)
    {
        var set = new ZeroPageSet();
        for (int i = from; i <= to; i++) set.Add(i);
        return set;
    }

    /// <summary>One bit for each address of a quarter of the page.</summary>
    public readonly ulong Quarter(int number) => number switch { 0 => w0, 1 => w1, 2 => w2, _ => w3 };

    public readonly bool Has(int at) => (Quarter(at >> 6) >> (at & 63) & 1) != 0;

    public void Add(int at) => Add(at >> 6, 1UL << (at & 63));

    public void Add(int quarter, ulong bits)
    {
        switch (quarter) { case 0: w0 |= bits; break; case 1: w1 |= bits; break; case 2: w2 |= bits; break; default: w3 |= bits; break; }
    }

    public void Remove(int at)
    {
        ulong bit = 1UL << (at & 63);
        switch (at >> 6) { case 0: w0 &= ~bit; break; case 1: w1 &= ~bit; break; case 2: w2 &= ~bit; break; default: w3 &= ~bit; break; }
    }

    public readonly bool IsEmpty => (w0 | w1 | w2 | w3) == 0;

    public static ZeroPageSet operator &(in ZeroPageSet a, in ZeroPageSet b) => new() { w0 = a.w0 & b.w0, w1 = a.w1 & b.w1, w2 = a.w2 & b.w2, w3 = a.w3 & b.w3 };

    public static ZeroPageSet operator |(in ZeroPageSet a, in ZeroPageSet b) => new() { w0 = a.w0 | b.w0, w1 = a.w1 | b.w1, w2 = a.w2 | b.w2, w3 = a.w3 | b.w3 };

    public static ZeroPageSet operator -(in ZeroPageSet a, in ZeroPageSet b) => new() { w0 = a.w0 & ~b.w0, w1 = a.w1 & ~b.w1, w2 = a.w2 & ~b.w2, w3 = a.w3 & ~b.w3 };

    public readonly bool Same(in ZeroPageSet b) => w0 == b.w0 && w1 == b.w1 && w2 == b.w2 && w3 == b.w3;
}

/// <summary>
/// What is known at one place in the program, whatever way execution came there: the values of registers, flags
/// and zero page bytes, and which of them are equal.
/// </summary>
internal sealed class Facts
{
    /// <summary>Known values, or -1: of A, X and Y, and of the zero page.</summary>
    public readonly short[] Value = { -1, -1, -1 };
    public readonly short[] Memory = new short[256];

    /// <summary>The zero page bytes that hold what A, X and Y hold.</summary>
    public readonly ZeroPageSet[] Copies = new ZeroPageSet[3];

    /// <summary>A is X, A is Y, X is Y.</summary>
    public bool AisX, AisY, XisY;

    /// <summary>Known flags, 0 or 1, or -1.</summary>
    public int N = -1, Z = -1, C = -1, V = -1;

    /// <summary>N and Z are those of the value in A, X or Y, or in these zero page bytes.</summary>
    public readonly bool[] Tested = new bool[3];
    public ZeroPageSet TestedMemory;

    /// <summary>Z says if this register (0-2) is this value; -1: nothing is known so.</summary>
    public int Compared = -1, ComparedWith;

    public Facts() => Array.Fill(Memory, (short)-1);

    public Facts Clone()
    {
        var f = new Facts();
        f.Set(this);
        return f;
    }

    public void Set(Facts o)
    {
        o.Value.CopyTo(Value, 0);
        o.Memory.CopyTo(Memory, 0);
        o.Copies.CopyTo(Copies, 0);
        o.Tested.CopyTo(Tested, 0);
        (AisX, AisY, XisY, N, Z, C, V, TestedMemory, Compared, ComparedWith) = (o.AisX, o.AisY, o.XisY, o.N, o.Z, o.C, o.V, o.TestedMemory, o.Compared, o.ComparedWith);
    }

    public bool Equal(int a, int b) => a == b || (a + b) switch { 1 => AisX, 2 => AisY, _ => XisY };

    private void SetEqual(int a, int b, bool on)
    {
        switch (a + b) { case 1: AisX = on; break; case 2: AisY = on; break; default: XisY = on; break; }
    }

    /// <summary>Keeps only what <paramref name="o"/> knows too. Returns whether anything went.</summary>
    public bool Meet(Facts o)
    {
        bool changed = false;
        for (int r = 0; r < 3; r++)
        {
            if (Value[r] >= 0 && Value[r] != o.Value[r]) { Value[r] = -1; changed = true; }
            var both = Copies[r] & o.Copies[r];
            if (!both.Same(Copies[r])) { Copies[r] = both; changed = true; }
            if (Tested[r] && !o.Tested[r]) { Tested[r] = false; changed = true; }
        }
        // (many bytes at once: -1 is all ones)
        for (int i = 0; i < 256; i += Vector<short>.Count)
        {
            var mine = new Vector<short>(Memory, i);
            var both = mine | ~Vector.Equals(mine, new Vector<short>(o.Memory, i));
            if (both == mine) continue;
            both.CopyTo(Memory, i);
            changed = true;
        }
        if (AisX && !o.AisX) { AisX = false; changed = true; }
        if (AisY && !o.AisY) { AisY = false; changed = true; }
        if (XisY && !o.XisY) { XisY = false; changed = true; }
        if (N >= 0 && N != o.N) { N = -1; changed = true; }
        if (Z >= 0 && Z != o.Z) { Z = -1; changed = true; }
        if (C >= 0 && C != o.C) { C = -1; changed = true; }
        if (V >= 0 && V != o.V) { V = -1; changed = true; }
        var tested = TestedMemory & o.TestedMemory;
        if (!tested.Same(TestedMemory)) { TestedMemory = tested; changed = true; }
        if (Compared >= 0 && (Compared != o.Compared || ComparedWith != o.ComparedWith)) { Compared = -1; changed = true; }
        return changed;
    }

    /// <summary>Adds what <paramref name="o"/> knows: both are true.</summary>
    public void Join(Facts o)
    {
        for (int r = 0; r < 3; r++)
        {
            if (Value[r] < 0) Value[r] = o.Value[r];
            Copies[r] |= o.Copies[r];
            Tested[r] |= o.Tested[r];
        }
        for (int i = 0; i < 256; i += Vector<short>.Count)
        {
            var mine = new Vector<short>(Memory, i);
            Vector.ConditionalSelect(Vector.LessThan(mine, Vector<short>.Zero), new Vector<short>(o.Memory, i), mine).CopyTo(Memory, i);
        }
        AisX |= o.AisX;
        AisY |= o.AisY;
        XisY |= o.XisY;
        if (N < 0) N = o.N;
        if (Z < 0) Z = o.Z;
        if (C < 0) C = o.C;
        if (V < 0) V = o.V;
        TestedMemory |= o.TestedMemory;
        if (Compared < 0) (Compared, ComparedWith) = (o.Compared, o.ComparedWith);
    }

    // ---- Changes ---------------------------------------------------------------------------------

    public void Forget(int register)
    {
        Value[register] = -1;
        Copies[register] = default;
        for (int r = 0; r < 3; r++) if (r != register) SetEqual(r, register, false);
        Tested[register] = false;
        if (Compared == register) Compared = -1;
    }

    public void ForgetMemory(ZeroPageSet set)
    {
        if (set.IsEmpty) return;
        for (int q = 0; q < 4; q++)
        {
            ulong bits = set.Quarter(q);
            if (bits == ulong.MaxValue) { Array.Fill(Memory, (short)-1, q * 64, 64); continue; }
            for (; bits != 0; bits &= bits - 1) Memory[q * 64 + BitOperations.TrailingZeroCount(bits)] = -1;
        }
        for (int r = 0; r < 3; r++) Copies[r] -= set;
        TestedMemory -= set;
    }

    public void ForgetFlags(Regs flags)
    {
        if ((flags & Regs.N) != 0) N = -1;
        if ((flags & Regs.Z) != 0) { Z = -1; Compared = -1; }
        if ((flags & Regs.NZ) != 0) { Array.Clear(Tested); TestedMemory = default; }
        if ((flags & Regs.C) != 0) C = -1;
        if ((flags & Regs.V) != 0) V = -1;
    }

    /// <summary>N and Z are now a register's.</summary>
    public void Test(int register)
    {
        ForgetFlags(Regs.NZ);
        for (int r = 0; r < 3; r++) Tested[r] = Equal(r, register);
        TestedMemory = Copies[register];
        FlagsOf(Value[register]);
    }

    public void FlagsOf(int value)
    {
        if (value < 0) return;
        N = value >> 7;
        Z = value == 0 ? 1 : 0;
    }

    /// <summary>A register gets a value: a known one, or not (-1).</summary>
    public void Load(int register, int value)
    {
        Forget(register);
        Value[register] = (short)value;
        if (value < 0) return;
        for (int r = 0; r < 3; r++) if (r != register && Value[r] == value) SetEqual(r, register, true);
        // (few bytes are known to hold it, most often none: looked at many at once)
        var wanted = new Vector<short>((short)value);
        for (int i = 0; i < 256; i += Vector<short>.Count)
        {
            if (!Vector.EqualsAny(new Vector<short>(Memory, i), wanted)) continue;
            for (int k = i; k < i + Vector<short>.Count; k++) if (Memory[k] == value) Copies[register].Add(k);
        }
    }

    /// <summary>A register gets another's value.</summary>
    public void Copy(int to, int from)
    {
        if (Equal(to, from)) return;
        Forget(to);
        Value[to] = Value[from];
        Copies[to] = Copies[from];
        int third = 3 - to - from;
        SetEqual(to, from, true);
        SetEqual(to, third, Equal(from, third));
    }

    /// <summary>A register gets a zero page byte.</summary>
    public void LoadFrom(int register, int at)
    {
        if (Copies[register].Has(at)) return;
        for (int r = 0; r < 3; r++) if (r != register && Copies[r].Has(at)) { Copy(register, r); return; }
        Load(register, Memory[at]);
        Copies[register].Add(at);
    }

    /// <summary>A zero page byte gets a register's value, or a known one, or neither (-1).</summary>
    public void Store(int at, int register, int value)
    {
        if (register >= 0 && Copies[register].Has(at)) return;
        Memory[at] = register >= 0 ? Value[register] : (short)value;
        for (int r = 0; r < 3; r++)
        {
            if ((register >= 0 && Equal(r, register)) || (Memory[at] >= 0 && Value[r] == Memory[at])) Copies[r].Add(at);
            else Copies[r].Remove(at);
        }
        TestedMemory.Remove(at);
        if (register >= 0 && Tested[register]) TestedMemory.Add(at);
    }
}

/// <summary>
/// The flow of a whole program, cut into <see cref="Chunk"/>s, and what follows from it (<see cref="Packer"/>):
/// at each place, the registers and flags whose values are used later (<see cref="LiveAfter"/>), and what is known
/// of their values (<see cref="Before"/>). It follows every branch, jump, call and return, and a <c>JMP [table, X]</c>
/// to each method in the table. Of code it cannot see (the BIOS) it assumes that it may read the registers and
/// the carry, and change everything.
/// </summary>
internal sealed class ProgramFlow
{
    private readonly CompileContext context;
    private readonly Dictionary<MethodInfo, int> entries;
    private readonly int anyReturn;
    private readonly Surroundings around;

    /// <summary>The program's nodes, <see cref="Count"/> of them, and after them an RTS for each branch that goes to any.</summary>
    public readonly List<Node> Code = new();
    public readonly int Count;

    /// <summary>The chunk each node is in, and its index there.</summary>
    public readonly List<(Chunk Chunk, int Index)> Where = new();

    private readonly Dictionary<int, int> labels = new();
    private readonly Dictionary<int, int> ownReturn = new();        // branch -> the RTS it goes to
    private readonly int[][] after;             // node -> where execution goes on (for a call: after it)
    private readonly int[] calls;               // node -> the code it calls, or -1
    private readonly bool[] unknown;            // node -> it calls or jumps to code that is not here
    private readonly bool[] dispatches;         // node -> that is the BIOS
    private readonly bool[] indirect;           // node -> it goes to an address: to the BIOS, or a method whose address the program uses
    private readonly Regs[] uses, sets;         // sets: for certain
    private readonly Regs[] maySet;
    private readonly ZeroPageSet[] writes;
    private readonly Regs[] usedFirst;          // node -> what is read from there on before it is set, until the return
    private readonly Regs[] setAlways;          // node -> what is set on every way from there to the return
    private readonly bool[] escapes;            // node -> the way from there may take its caller's return address
    private readonly bool[] back;               // node -> a call that a TXS may come back from
    private readonly Regs[] wanted;             // node -> what the callers use after the return
    private readonly int[]?[] restores;         // node -> for a push: the pulls that give the register back to itself
    private readonly int[]?[] between;          // node -> for the same push: the code between it and them
    private readonly Facts?[] before;

    /// <param name="context">The program.</param>
    /// <param name="chunks">Its code.</param>
    /// <param name="entries">The label each method starts at.</param>
    /// <param name="anyReturn">The label that stands for any RTS.</param>
    /// <param name="around">What the rest of the program does with it.</param>
    public ProgramFlow(CompileContext context, List<Chunk> chunks, Dictionary<MethodInfo, int> entries, int anyReturn, Surroundings around)
    {
        this.context = context;
        this.entries = entries;
        this.anyReturn = anyReturn;
        this.around = around;
        foreach (var c in chunks)
        {
            for (int i = 0; i < c.Nodes.Count; i++)
            {
                if (c.Nodes[i] is LabelNode l) labels[l.Id] = Code.Count;
                Code.Add(c.Nodes[i]);
                Where.Add((c, i));
            }
        }
        Count = Code.Count;
        labels[anyReturn] = Count;
        for (int i = 0; i < Count; i++)
        {
            if (Code[i] is not BranchNode b || b.Target != anyReturn) continue;
            ownReturn[i] = Code.Count;
            Code.Add(new ReturnNode { Source = b.Source, Unit = b.Unit, Mnemonic = "RTS" });
        }
        int n = Code.Count;
        after = new int[n][];
        calls = new int[n];
        unknown = new bool[n];
        dispatches = new bool[n];
        indirect = new bool[n];
        uses = new Regs[n];
        sets = new Regs[n];
        maySet = new Regs[n];
        writes = new ZeroPageSet[n];
        usedFirst = new Regs[n];
        setAlways = new Regs[n];
        escapes = new bool[n];
        back = new bool[n];
        wanted = new Regs[n];
        restores = new int[n][];
        between = new int[n][];
        before = new Facts?[n];
        for (int i = 0; i < n; i++) Connect(i);
        FindEscapes();
        FindCalls();
        FindRestores();
        for (int i = 0; i < n; i++) if (restores[i] != null) uses[i] = Regs.None;
        // a value pulled for its flags alone (PLA; if (MI)) is used too: once more, till there is no more of it
        do FindUses();
        while (FindFlagPulls());
    }

    /// <summary>The pulls whose N or Z is looked at: what was pushed is used, whatever becomes of the register.</summary>
    private bool FindFlagPulls()
    {
        bool more = false;
        for (int i = 0; i < Count; i++)
        {
            if (restores[i] is not int[] pulls || uses[i] != Regs.None || (Pushed(i) & (Regs.A | Regs.X | Regs.Y)) == 0) continue;
            if (!pulls.Any(p => (LiveAfter(p) & Regs.NZ) != 0)) continue;
            uses[i] = Pushed(i);
            more = true;
        }
        return more;
    }

    /// <summary>Where a node goes next; a call, where it goes on after it.</summary>
    public IReadOnlyList<int> Next(int i) => after[i];

    /// <summary>The start of the method that a node calls, or -1.</summary>
    public int CallAt(int i) => calls[i];

    /// <summary>Whether a node calls the BIOS.</summary>
    public bool IsBiosCall(int i) => dispatches[i];

    /// <summary>Where a label is.</summary>
    public int Place(int label) => labels[label];

    // ---- The code -----------------------------------------------------------------------------------

    private void Connect(int i)
    {
        var node = Code[i];
        calls[i] = -1;
        after[i] = node.IsTerminator ? Array.Empty<int>() : new[] { i + 1 };
        switch (node)
        {
            case LabelNode:
                break;
            case JumpNode j when j.Always == FlagValues.None && IsDispatch(j.Target):
                after[i] = Array.Empty<int>();
                unknown[i] = dispatches[i] = true;
                break;
            case JumpNode j:
                after[i] = new[] { labels[j.Target] };
                if (j.Always != FlagValues.None) uses[i] = FlagOf(JumpNode.Branch(j.Always));
                break;
            case BranchNode b:
                after[i] = new[] { i + 1, ownReturn.TryGetValue(i, out int own) ? own : labels[b.Target] };
                uses[i] = FlagOf(b.Mnemonic);
                break;
            case CallNode c:
                if (!entries.TryGetValue(c.Method, out int id)) unknown[i] = true;
                else if (IsDispatch(id)) unknown[i] = dispatches[i] = true;
                else calls[i] = labels[id];
                break;
            case ReturnNode r:
                if (r.Mnemonic != "RTS") uses[i] = Regs.All;
                break;
            case InstructionNode { Mnemonic: "JMP", Mode: Mode.IndirectX } jump when Targets(jump.Operand!, jump.Unit) is List<int> to:
                uses[i] = Regs.X;
                after[i] = to.ToArray();
                break;
            case TableJumpNode table when Targets(table.Operand, table.Unit) is List<int> to:
                uses[i] = Regs.X;
                sets[i] = Regs.A | Regs.NZ;
                after[i] = to.ToArray();
                break;
            case InstructionNode { Mnemonic: "JMP" or "JSR" or "BRK" }:
                unknown[i] = true;
                dispatches[i] = IsDispatch(node);
                break;
            case InstructionNode ins:
                (uses[i], sets[i]) = Effect(ins);
                writes[i] = Writes(ins);
                break;
            default:
                unknown[i] = true;
                break;
        }
        if (unknown[i]) Leaves(i);
        else maySet[i] = sets[i] | (ToSpell(node) ? Regs.Y : Regs.None);
    }

    /// <summary>
    /// Node <paramref name="i"/> goes to code that is not here. The BIOS is given registers and the carry (FindCalls knows better); the
    /// program's own code may look at every flag, where it is not packed; and at what it looks at, if it is gone to by its address (FindUses).
    /// </summary>
    private void Leaves(int i)
    {
        unknown[i] = true;
        indirect[i] = Code[i] is ReturnNode or InstructionNode { Mnemonic: "JMP", Mode: Mode.Indirect or Mode.IndirectX };
        uses[i] = dispatches[i] || indirect[i] ? Regs.Arguments : Regs.All;
        sets[i] = Regs.None;
        writes[i] = ZeroPageSet.Everything;
        maySet[i] = Regs.All;
    }

    /// <summary>[zp], which <see cref="Spelled"/> has still to write for the 6502: with Y at 0, most often.</summary>
    private bool ToSpell(Node n) => context.SpellFor6502 && n is InstructionNode { Mode: Mode.ZeroPageIndirect };

    // ---- BIOS calls ----------------------------------------------------------------------------------

    /// <summary>The BIOS calls that take A, and those that take Y; X is the call's number (Interface/BIOSInterface.asm).</summary>
    public static readonly int[] CallsWithA = { 0x08, 0x12, 0x14, 0x1A, 0x24, 0x26, 0x4C, 0x4E, 0x50, 0x6E, 0x70, 0x72, 0x7A, 0x86 };
    public static readonly int[] CallsWithY = { 0x2C, 0x4C, 0x50 };
    /// <summary>Those that say in the carry how it went.</summary>
    public static readonly int[] CallsGivingC =
    {
        0x00, 0x02, 0x08, 0x0A, 0x0E, 0x10, 0x12, 0x14, 0x16, 0x18, 0x1E, 0x20, 0x40, 0x42, 0x44, 0x46, 0x48, 0x4A, 0x5C, 0x5E,
        0x70, 0x72, 0x78, 0x7A, 0x7C, 0x7E, 0x80, 0x82, 0x84, 0x86,
    };
    /// <summary>Those that keep A, and those that write to an address they are given.</summary>
    public static readonly int[] CallsKeepingA = { 0x1A, 0x24, 0x26 };
    public static readonly int[] CallsWriting = { 0x66, 0x70, 0x7A, 0x86 };
    private const int LastCall = 0x86;

    /// <summary>Whether there is a JMP [ZP.BIOSDISPATCH] at a label: going there is a BIOS call.</summary>
    private bool IsDispatch(int label)
    {
        int i = labels[label];
        while (Code[i] is LabelNode) i++;
        return IsDispatch(Code[i]);
    }

    private bool IsDispatch(Node n) => IsDispatch(context, n);

    /// <summary>Whether a node is JMP [ZP.BIOSDISPATCH].</summary>
    public static bool IsDispatch(CompileContext context, Node n) =>
        context.IsApplet && n is InstructionNode { Mnemonic: "JMP", Mode: Mode.Indirect } jump && Operand(context, jump) == Dispatch;

    private const int Dispatch = 0x22;

    /// <summary>
    /// What each BIOS call takes and changes, where every way to it loads X with the number of one. All of them keep Y, change X
    /// and set N and Z for A.
    /// </summary>
    private void FindCalls()
    {
        if (!dispatches.Contains(true)) return;
        var from = Ways();
        var called = new HashSet<int>(entries.Values.Select(id => labels[id])) { 0 };
        for (int i = 0; i < Code.Count; i++)
        {
            if (!dispatches[i]) continue;
            sets[i] = Regs.X | Regs.NZ;
            maySet[i] = Regs.All & ~Regs.Y;
            var seen = new HashSet<int>();
            var work = new Stack<int>();
            var numbers = new HashSet<int>();
            work.Push(i);
            bool known = true;
            while (known && work.Count > 0)
            {
                int at = work.Pop();
                if (!seen.Add(at)) continue;
                if (called.Contains(at)) known = false;
                foreach (int k in from[at])
                {
                    if (Code[k] is InstructionNode { Mnemonic: "LDX", Mode: Mode.Immediate } n && Operand(n) is >= 0 and <= LastCall and var call) numbers.Add(call);
                    else if (Code[k] is CallNode || (maySet[k] & Regs.X) != 0) known = false;
                    else work.Push(k);
                }
            }
            if (!known || numbers.Count == 0) continue;
            uses[i] = Regs.X | (numbers.Any(CallsWithA.Contains) ? Regs.A : Regs.None) | (numbers.Any(CallsWithY.Contains) ? Regs.Y : Regs.None);
            if (numbers.All(CallsKeepingA.Contains)) maySet[i] &= ~Regs.A;
            else if (!numbers.Any(CallsKeepingA.Contains)) sets[i] |= Regs.A;
            if (numbers.All(CallsGivingC.Contains)) sets[i] |= Regs.C;
            if (!numbers.Any(CallsWriting.Contains)) writes[i] = ZeroPageSet.NotApplets;
        }
    }

    /// <summary>The nodes execution comes from, for each node.</summary>
    private List<int>[] Ways()
    {
        var from = new List<int>[Code.Count];
        for (int i = 0; i < from.Length; i++) from[i] = new List<int>();
        for (int i = 0; i < from.Length; i++) foreach (int k in after[i]) from[k].Add(i);
        return from;
    }

    /// <summary>Whether it is known where node <paramref name="i"/> goes: not to code that is not here.</summary>
    public bool GoesOn(int i) => !unknown[i];

    /// <summary>All that execution may come to from some nodes, calls too.</summary>
    public HashSet<int> From(IEnumerable<int> nodes)
    {
        var seen = new HashSet<int>();
        var work = new Stack<int>(nodes);
        while (work.Count > 0)
        {
            int i = work.Pop();
            if (!seen.Add(i)) continue;
            foreach (int k in after[i]) work.Push(k);
            if (calls[i] >= 0) work.Push(calls[i]);
        }
        return seen;
    }

    private static Regs FlagOf(string branch) => branch switch
    {
        "BEQ" or "BNE" => Regs.Z,
        "BMI" or "BPL" => Regs.N,
        "BCC" or "BCS" => Regs.C,
        "BVC" or "BVS" => Regs.V,
        _ => Regs.None,                         // BBRn, BBSn
    };

    /// <summary>The methods a JMP [table, X] may go to, if its operand names tables of methods and nothing else.</summary>
    private List<int>? Targets(Expr operand, UnitInfo unit)
    {
        var to = new List<int>();
        bool known = true;
        var resolver = context.ResolverFor(unit);
        foreach (var name in Names(operand))
        {
            if (resolver.Lookup(name) is not ConstInfo { IsData: true } table) continue;
            if (table.Elements == null || around.Written.Contains(table)) { known = false; continue; }
            var inTable = context.ResolverFor(table.Unit);
            foreach (var e in table.Elements)
            {
                if (e is NameExpr m && inTable.Lookup(m.Start) is MethodInfo method && entries.TryGetValue(method, out int id)) to.Add(labels[id]);
                else known = false;
            }
        }
        return known && to.Count > 0 ? to.Distinct().ToList() : null;
    }

    /// <summary>The names in an expression.</summary>
    public static IEnumerable<Token> Names(Expr e) => e switch
    {
        NameExpr n => new[] { n.Start },
        UnaryExpr u => Names(u.Operand),
        BinaryExpr b => Names(b.Left).Concat(Names(b.Right)),
        _ => Array.Empty<Token>(),
    };

    /// <summary>What an instruction reads and writes.</summary>
    public static (Regs Uses, Regs Sets) Effect(InstructionNode i)
    {
        Regs index = i.Mode switch
        {
            Mode.ZeroPageX or Mode.AbsoluteX or Mode.IndirectX or Mode.ZeroPageIndirectX => Regs.X,
            Mode.ZeroPageY or Mode.AbsoluteY or Mode.ZeroPageIndirectY => Regs.Y,
            _ => Regs.None,
        };
        bool a = i.Mode == Mode.Accumulator;
        var (u, s) = i.Mnemonic switch
        {
            "LDA" => (Regs.None, Regs.A | Regs.NZ),
            "LDX" => (Regs.None, Regs.X | Regs.NZ),
            "LDY" => (Regs.None, Regs.Y | Regs.NZ),
            "STA" => (Regs.A, Regs.None),
            "STX" => (Regs.X, Regs.None),
            "STY" => (Regs.Y, Regs.None),
            "STZ" or "NOP" => (Regs.None, Regs.None),
            "ADC" or "SBC" => (Regs.A | Regs.C, Regs.A | Regs.Flags),
            "AND" or "ORA" or "EOR" => (Regs.A, Regs.A | Regs.NZ),
            "CMP" => (Regs.A, Regs.NZ | Regs.C),
            "CPX" => (Regs.X, Regs.NZ | Regs.C),
            "CPY" => (Regs.Y, Regs.NZ | Regs.C),
            "BIT" => (Regs.A, i.Mode == Mode.Immediate ? Regs.Z : Regs.NZ | Regs.V),
            "TSB" or "TRB" => (Regs.A, Regs.Z),
            "ASL" or "LSR" => a ? (Regs.A, Regs.A | Regs.NZ | Regs.C) : (Regs.None, Regs.NZ | Regs.C),
            "ROL" or "ROR" => a ? (Regs.A | Regs.C, Regs.A | Regs.NZ | Regs.C) : (Regs.C, Regs.NZ | Regs.C),
            "INC" or "DEC" => a ? (Regs.A, Regs.A | Regs.NZ) : (Regs.None, Regs.NZ),
            "INX" or "DEX" => (Regs.X, Regs.X | Regs.NZ),
            "INY" or "DEY" => (Regs.Y, Regs.Y | Regs.NZ),
            "TAX" => (Regs.A, Regs.X | Regs.NZ),
            "TAY" => (Regs.A, Regs.Y | Regs.NZ),
            "TXA" => (Regs.X, Regs.A | Regs.NZ),
            "TYA" => (Regs.Y, Regs.A | Regs.NZ),
            "TSX" => (Regs.None, Regs.X | Regs.NZ),
            "TXS" => (Regs.X, Regs.None),
            "PHA" => (Regs.A, Regs.None),               // (or not: FindRestores)
            "PHX" => (Regs.X, Regs.None),
            "PHY" => (Regs.Y, Regs.None),
            "PHP" => (Regs.Flags, Regs.None),
            "PLA" => (Regs.None, Regs.A | Regs.NZ),
            "PLX" => (Regs.None, Regs.X | Regs.NZ),
            "PLY" => (Regs.None, Regs.Y | Regs.NZ),
            "PLP" => (Regs.None, Regs.Flags),
            "CLC" or "SEC" => (Regs.None, Regs.C),
            "CLV" => (Regs.None, Regs.V),
            _ when i.Mnemonic.StartsWith("RMB") || i.Mnemonic.StartsWith("SMB") => (Regs.None, Regs.None),
            _ => (Regs.All, Regs.None),
        };
        return (u | index, s);
    }

    /// <summary>The value of an operand, or -1 if it is an address not known yet (never in the zero page).</summary>
    public int Operand(InstructionNode i) => Operand(context, i);

    private static int Operand(CompileContext context, InstructionNode i)
    {
        try { return (int)i.Operand!.Evaluate(context.ResolverFor(i.Unit)); }
        catch (DeferredValueException) { return -1; }
    }

    /// <summary>Whether an instruction writes to memory.</summary>
    public static bool Writes(string mnemonic, Mode mode) => mnemonic is "STA" or "STX" or "STY" or "STZ" or "TSB" or "TRB" || mnemonic.StartsWith("RMB") || mnemonic.StartsWith("SMB")
        || (mnemonic is "INC" or "DEC" or "ASL" or "LSR" or "ROL" or "ROR" && mode != Mode.Accumulator);

    private ZeroPageSet Writes(InstructionNode i)
    {
        var set = new ZeroPageSet();
        if (!Writes(i.Mnemonic, i.Mode)) return set;
        int at = Operand(i);
        switch (i.Mode)
        {
            case Mode.ZeroPage:
                set.Add(at & 0xFF);
                return set;
            case Mode.Absolute:
                if (at is >= 0 and < 0x100) set.Add(at);
                return set;
            case Mode.AbsoluteX or Mode.AbsoluteY:
                return at is < 0 or (>= 0x100 and <= 0xFF00) ? set : ZeroPageSet.Everything;
            default:
                return ZeroPageSet.Everything;
        }
    }

    // ---- Who uses what ---------------------------------------------------------------------------------

    /// <summary>
    /// Follows the stack through each method, from an empty one at its start.
    /// <list type="bullet">
    /// <item>A method that pulls more than it pushed takes its caller's return address, and does not return there. If it takes
    /// just what its caller has on the stack, it returns to the caller's caller, for the caller; if not, nothing is
    /// assumed about its return, or that of those that call it.</item>
    /// <item>A return with something pushed goes to that address: to code that is not here.</item>
    /// <item>A loop that pushes is taken to be matched by one that pulls, which comes after it; a loop that pulls with none before it
    /// takes what its caller has. One that ends at what it pulled (PLA, BEQ out) pulls one more, if there is one: what was pushed
    /// before them to mark the end.</item>
    /// <item>A loop that does both, by turns, keeps a stack of its own there, and is taken to end when it is empty, in a program
    /// that uses no method's address but in the tables of its jumps.</item>
    /// </list>
    /// </summary>
    private void FindEscapes()
    {
        const int Many = 16;
        int n = Code.Count;
        var loop = Loops();                     // node -> +1 or -1 in a loop that pushes or pulls more each time round, Both in one that does both, else 0
        int Step(int i) => loop[i] != 0 ? 0 : Pushes(i);
        // the depth on every way there, the least and the most; the same for those loops; whether something was pushed in the place of what it took
        var least = new int[n];
        var most = new int[n];
        var leastLoops = new int[n];
        var mostLoops = new int[n];
        var over = new bool[n];
        Array.Fill(least, int.MaxValue);
        Array.Fill(most, int.MinValue);
        Array.Fill(leastLoops, int.MaxValue);
        Array.Fill(mostLoops, int.MinValue);
        var work = new Stack<int>();
        void Reach(int i, int low, int high, int lowLoops, int highLoops, bool o)
        {
            low = Math.Clamp(low, -Many, Many);
            high = Math.Clamp(high, -Many, Many);
            lowLoops = Math.Clamp(lowLoops, -4, 4);
            highLoops = Math.Clamp(highLoops, -4, 4);
            if (low >= least[i] && high <= most[i] && lowLoops >= leastLoops[i] && highLoops <= mostLoops[i] && (over[i] || !o)) return;
            least[i] = Math.Min(least[i], low);
            most[i] = Math.Max(most[i], high);
            leastLoops[i] = Math.Min(leastLoops[i], lowLoops);
            mostLoops[i] = Math.Max(mostLoops[i], highLoops);
            over[i] |= o;
            work.Push(i);
        }
        Reach(0, 0, 0, 0, 0, false);
        foreach (int id in entries.Values) Reach(labels[id], 0, 0, 0, 0, false);
        while (work.Count > 0)
        {
            int i = work.Pop();
            if (StackReset(i)) continue;
            int step = Step(i);
            foreach (int k in after[i])
            {
                int round = loop[k] is 1 or -1 && loop[i] != loop[k] ? loop[k] : 0;
                int mark = loop[k] != -1 && EndsAtMark(i) ? 1 : 0;
                Reach(k, least[i] + step - (least[i] > 0 ? mark : 0), most[i] + step - (most[i] > 0 ? mark : 0), leastLoops[i] + round, mostLoops[i] + round,
                    over[i] || (step > 0 && least[i] < 0));
            }
        }
        // a way out of a loop that pulls, on a flag of what it just pulled
        bool EndsAtMark(int i)
        {
            if (loop[i] != -1 || Code[i] is not (BranchNode or JumpNode { Always: not FlagValues.None })) return false;
            do i--; while (i >= 0 && Code[i] is InstructionNode { Mnemonic: "STA" or "STX" or "STY" });
            return i >= 0 && loop[i] == -1 && Pushes(i) < 0;
        }
        // what each place pulls of what was there before
        low = new int[n];
        for (int i = 0; i < n; i++) if (loop[i] < 0 && leastLoops[i] < 0) low[i] = -Many;
        bool changed = true;
        while (changed)
        {
            changed = false;
            for (int i = n - 1; i >= 0; i--)
            {
                int l = 0;
                if (!StackReset(i)) foreach (int k in after[i]) l = Math.Min(l, low[k]);
                l = Math.Min(l + Step(i), Math.Min(Step(i), 0));
                if (least[i] is > 0 and < int.MaxValue && EndsAtMark(i)) l = Math.Min(l, -1);
                if (calls[i] >= 0) l = Math.Min(l, low[calls[i]] + 2);
                else if (TakesOutside(Code[i])) l = -Many;
                l = Math.Max(l, -Many);
                if (l >= low[i]) continue;
                low[i] = l;
                changed = true;
            }
        }
        // the returns with the wrong depth
        var depths = new HashSet<int>();
        for (int i = 0; i < n; i++)
        {
            if (least[i] == int.MaxValue) continue;
            if (after[i].Length > 0)
            {
                if (!TakesOutside(Code[i])) continue;
                escapes[i] = true;
                depths.Add(int.MinValue);
                continue;
            }
            if (Code[i].IsTerminator is false) continue;
            bool pushed = most[i] > 0 || mostLoops[i] > 0, taken2 = least[i] < 0 || leastLoops[i] < 0;
            if (pushed || over[i] || leastLoops[i] < 0)
            {
                dispatches[i] = false;
                Leaves(i);
            }
            if (!taken2 && !over[i] && !TakesOutside(Code[i])) continue;
            escapes[i] = true;
            depths.Add(unknown[i] && Code[i] is ReturnNode || TakesOutside(Code[i]) ? int.MinValue : least[i]);
            depths.Add(most[i]);
        }
        int taken = depths.Count == 1 && !depths.Contains(int.MinValue) ? depths.First() : 0;
        changed = true;
        while (changed)
        {
            changed = false;
            for (int i = n - 1; i >= 0; i--)
            {
                if (escapes[i] || StackReset(i)) continue;
                // a call pushes 2
                bool e = calls[i] >= 0 && escapes[calls[i]] && !(taken != 0 && least[i] == most[i] && least[i] + 2 + taken == 0);
                foreach (int k in after[i]) e |= escapes[k];
                if (!e) continue;
                escapes[i] = changed = true;
                if (calls[i] >= 0 && escapes[calls[i]]) taken = 0;      // (unless it only runs on into one that does)
            }
        }
        far = taken == 0;
        FindResets();
    }

    /// <summary>What an instruction puts on the stack: 1, -1 or 0 bytes.</summary>
    private int Pushes(int i) => Code[i] is InstructionNode n ? Pushes(n) : 0;

    /// <summary>What an instruction puts on the stack: 1, -1 or 0 bytes.</summary>
    public static int Pushes(InstructionNode n) => n.Mnemonic switch
    {
        "PHA" or "PHX" or "PHY" or "PHP" => 1,
        "PLA" or "PLX" or "PLY" or "PLP" => -1,
        _ => 0,
    };

    /// <summary>What each place may pull, from there to the return, of what was on the stack before it: 0, or -1 for a byte ...</summary>
    private int[] low = Array.Empty<int>();

    /// <summary>Whether a call takes something from its caller's stack: the return address at least.</summary>
    public bool Takes(int i) => calls[i] >= 0 ? low[calls[i]] < 0 : TakesOutside(Code[i]);

    /// <summary>Whether a call comes to a TSX.</summary>
    public bool Looks(int i)
    {
        if (looks == null)
        {
            looks = new bool[Code.Count];
            bool changed = true;
            while (changed)
            {
                changed = false;
                for (int k = Code.Count - 1; k >= 0; k--)
                {
                    if (looks[k] || !(Code[k] is InstructionNode { Mnemonic: "TSX" } || after[k].Any(to => looks[to]) || (calls[k] >= 0 && looks[calls[k]]) || (unknown[k] && !dispatches[k]))) continue;
                    looks[k] = changed = true;
                }
            }
        }
        return looks[i];
    }

    private bool[]? looks;

    /// <summary>
    /// The nodes of each loop that leaves more on the stack each time round (1), or less (-1), or that may do both (<see cref="Both"/>;
    /// it is taken to pull where a method's address may be on the stack).
    /// </summary>
    private int[] Loops()
    {
        int n = Code.Count;
        var result = new int[n];
        if (!Enumerable.Range(0, n).Any(i => Pushes(i) != 0)) return result;
        // the loops: the strongly connected parts (Tarjan's way, without recursion)
        var number = new int[n];
        var lowest = new int[n];
        var part = new int[n];
        var stack = new Stack<int>();
        var way = new Stack<(int Node, int Next)>();
        int count = 0, parts = 0;
        for (int start = 0; start < n; start++)
        {
            if (number[start] != 0) continue;
            way.Push((start, 0));
            while (way.Count > 0)
            {
                var (i, next) = way.Pop();
                if (next == 0) { number[i] = lowest[i] = ++count; stack.Push(i); }
                var to = StackReset(i) ? Array.Empty<int>() : after[i];
                if (next > 0) lowest[i] = Math.Min(lowest[i], lowest[to[next - 1]]);
                bool down = false;
                for (; next < to.Length; next++)
                {
                    int k = to[next];
                    if (number[k] == 0) { way.Push((i, next + 1)); way.Push((k, 0)); down = true; break; }
                    if (part[k] == 0) lowest[i] = Math.Min(lowest[i], number[k]);
                }
                if (down || lowest[i] != number[i]) continue;
                parts++;
                var nodes = new List<int>();
                int at;
                do { at = stack.Pop(); part[at] = parts; nodes.Add(at); } while (at != i);
                if (nodes.Count > 1 && nodes.Any(k => Pushes(k) != 0)) Sign(nodes, parts);
            }
        }
        return result;

        void Sign(List<int> nodes, int own)
        {
            int limit = 2 * nodes.Count(k => Pushes(k) != 0) + 1;
            var least = nodes.ToDictionary(k => k, _ => int.MaxValue);
            var most = nodes.ToDictionary(k => k, _ => int.MinValue);
            var work = new Stack<int>();
            least[nodes[0]] = most[nodes[0]] = 0;
            work.Push(nodes[0]);
            bool up = false, down = false;
            while (work.Count > 0)
            {
                int i = work.Pop();
                int a = least[i] + Pushes(i), b = most[i] + Pushes(i);
                if (b > limit) { up = true; b = limit; }
                if (a < -limit) { down = true; a = -limit; }
                if (!StackReset(i)) foreach (int k in after[i])
                {
                    if (part[k] != own || (least[k] <= a && most[k] >= b)) continue;
                    least[k] = Math.Min(least[k], a);
                    most[k] = Math.Max(most[k], b);
                    work.Push(k);
                }
            }
            int sign = up && down && around.Callers.Count == 0 ? Both : down ? -1 : up ? 1 : 0;
            foreach (int k in nodes) result[k] = sign;
        }
    }

    private const int Both = 2;

    // ---- Code that is not packed ---------------------------------------------------------------------

    /// <summary>Whether node goes to a method that is not packed, and that may take something from the stack of its caller.</summary>
    private bool TakesOutside(Node node) => node switch
    {
        CallNode c => !entries.ContainsKey(c.Method) && TakesOutside(c.Method, new HashSet<MethodInfo>()),
        InstructionNode { Mnemonic: "JSR" or "JMP", Mode: Mode.Absolute } i => Named(i) is MethodInfo m && !entries.ContainsKey(m) && TakesOutside(m, new HashSet<MethodInfo>()),
        _ => false,
    };

    private MethodInfo? Named(InstructionNode i) => i.Operand is NameExpr name && context.ResolverFor(i.Unit).Lookup(name.Start) is MethodInfo m ? m : null;

    private bool TakesOutside(MethodInfo method, HashSet<MethodInfo> seen)
    {
        if (method.Code == null || !seen.Add(method)) return false;
        int depth = 0;
        foreach (var n in method.Code)
        {
            MethodInfo? to = n is CallNode { Tail: true } c ? c.Method : null;
            if (n is InstructionNode i)
            {
                if (i.Mnemonic == "TXS") return true;
                if ((depth += Pushes(i)) < 0) return true;
                if (i is { Mnemonic: "JMP", Mode: Mode.Absolute }) to = Named(i);
            }
            if (to == null) continue;
            if (entries.TryGetValue(to, out int id) ? low[labels[id]] < 0 : TakesOutside(to, seen)) return true;
        }
        return false;
    }

    // ---- TXS -----------------------------------------------------------------------------------------

    /// <summary>A method that escapes may go further than its caller's caller.</summary>
    private bool far;

    /// <summary>Something goes on, after a TXS, with what was pushed before it.</summary>
    private bool pullsBefore;

    /// <summary>A TXS may be followed by a return that somebody waits for.</summary>
    private bool returnsBack;

    /// <summary>Whether what returns after a TXS returns to some code of the program's, which may look at any register.</summary>
    private bool resetReturns;

    /// <summary>TXS: from here on the return is not to the caller.</summary>
    private bool StackReset(int i) => Code[i] is InstructionNode { Mnemonic: "TXS" };

    /// <summary>
    /// LDX saved; TXS puts back the stack a TSX; STX saved found, so a return after it comes back from the call of the method that TSX is
    /// in, whatever was going on. After any other TXS but that of a number, a return may come back from any call.
    /// </summary>
    private void FindResets()
    {
        resetReturns = !context.IsApplet;
        int n = Code.Count;
        bool Moves(Node x) => x is InstructionNode w && OnStack(w) && Writes(w.Mnemonic, w.Mode);
        bool wild = Code.Any(Moves) || context.Used.Any(m => !entries.ContainsKey(m) && m.Code!.Any(x => Moves(x) || x is InstructionNode { Mnemonic: "TXS" }));
        var resets = Enumerable.Range(0, n).Where(i => StackReset(i) && !(i > 0 && Code[i - 1] is InstructionNode { Mnemonic: "LDX", Mode: Mode.Immediate })).ToList();
        if (resets.Any(i => !(i > 0 && Code[i - 1] is InstructionNode { Mnemonic: "LDX" }))) wild = pullsBefore = true;
        var least = new int[n];
        Array.Fill(least, int.MaxValue);
        var work = new Stack<int>();
        void Reach(int i, int depth)
        {
            depth = Math.Clamp(depth, -4, 40);
            if (depth >= least[i]) return;
            least[i] = depth;
            work.Push(i);
        }
        foreach (int i in resets) foreach (int k in after[i]) Reach(k, 0);
        while (work.Count > 0)
        {
            int i = work.Pop();
            int depth = least[i] + Pushes(i);
            if (StackReset(i)) continue;
            if (depth < 0) pullsBefore = true;
            // a call may take what was pushed since the TXS, its own return address first
            if (calls[i] >= 0 && low[calls[i]] < 0) { returnsBack = true; if (low[calls[i]] + 2 + depth < 0) wild = pullsBefore = true; }
            else if (Takes(i)) wild = pullsBefore = true;
            foreach (int k in after[i]) Reach(k, depth);
            if (after[i].Length > 0) continue;
            returnsBack = true;
            if (depth < 0) wild = true;
        }
        // code that is not packed may keep S too
        wild |= returnsBack && context.Used.Any(m => !entries.ContainsKey(m) && m.Code!.Any(x => x is InstructionNode { Mnemonic: "TSX" }));
        if (wild) { Array.Fill(back, true); returnsBack = resetReturns = true; return; }
        if (!returnsBack) return;
        // the methods with a TSX that is kept: TSX; STX saved, if nothing else stores there; or any that may be
        var saved = resets.Select(i => Code[i - 1]).Cast<InstructionNode>().Select(x => x.Mode is Mode.ZeroPage or Mode.Absolute ? Operand(x) : -1).ToHashSet();
        bool Stores(Node x) => x is InstructionNode { Mode: Mode.ZeroPage or Mode.Absolute } w && Writes(w.Mnemonic, w.Mode) && saved.Contains(Operand(w));
        bool plain = !saved.Contains(-1) && !context.Used.Any(m => !entries.ContainsKey(m) && m.Code!.Any(Stores));
        var stores = Enumerable.Range(0, n).Where(i => Stores(Code[i])).ToList();
        plain &= stores.All(i => i > 0 && Code[i] is InstructionNode { Mnemonic: "STX" } && Code[i - 1] is InstructionNode { Mnemonic: "TSX" });
        var kept = plain ? stores.Select(i => i - 1).ToList() : Enumerable.Range(0, n).Where(i => Code[i] is InstructionNode { Mnemonic: "TSX" } && Kept(i)).ToList();
        var inside = new bool[n];
        var from = Ways();
        foreach (int i in kept) work.Push(i);
        while (work.Count > 0)
        {
            int i = work.Pop();
            if (inside[i]) continue;
            inside[i] = true;
            foreach (int k in from[i]) work.Push(k);
        }
        for (int i = 0; i < n; i++) back[i] = calls[i] >= 0 && inside[calls[i]];
        resetReturns |= back.Contains(true) || around.Callers.Any(m => entries.TryGetValue(m, out int id) && inside[labels[id]]);
    }

    /// <summary>Whether the X that a TSX sets is ever used for more than CPX or an index.</summary>
    private bool Kept(int tsx)
    {
        // where X is set on every way to the return
        int n = Code.Count;
        if (setsX == null)
        {
            setsX = new bool[n];
            Array.Fill(setsX, true);
            bool changed = true;
            while (changed)
            {
                changed = false;
                for (int i = n - 1; i >= 0; i--)
                {
                    if (!setsX[i] || dispatches[i] || StackReset(i) || (sets[i] & Regs.X) != 0 || (calls[i] >= 0 && setsX[calls[i]]) || (after[i].Length > 0 && after[i].All(k => setsX[k]))) continue;
                    setsX[i] = false;
                    changed = true;
                }
            }
        }
        var seen = new HashSet<int>();
        var work = new Stack<int>(after[tsx]);
        bool returned = false;
        while (work.Count > 0)
        {
            int i = work.Pop();
            if (!seen.Add(i) || dispatches[i]) continue;                    // (the BIOS changes X)
            if (unknown[i]) return true;
            if (Code[i] is InstructionNode { Mnemonic: "STX" or "TXA" or "PHX" or "INX" or "DEX" or "TXS" }) return true;
            if ((sets[i] & Regs.X) != 0) continue;
            if (calls[i] >= 0) work.Push(calls[i]);
            if (calls[i] < 0 || !setsX[calls[i]]) foreach (int k in after[i]) work.Push(k);
            if (after[i].Length > 0 || returned) continue;
            returned = true;
            for (int c = 0; c < n; c++) if (calls[c] >= 0 && !setsX[calls[c]]) work.Push(c + 1);
        }
        return false;
    }

    private bool[]? setsX;

    /// <summary>Whether an instruction names a place on the stack.</summary>
    private bool OnStack(InstructionNode n) => n.Mode switch
    {
        Mode.Absolute => Operand(n) is >= 0x100 and < 0x200,
        Mode.AbsoluteX or Mode.AbsoluteY => Operand(n) is >= 0xE0 and < 0x200,       // (below that it is an array in the zero page)
        _ => false,
    };

    /// <summary>What a push saves, or none for another instruction.</summary>
    private Regs Pushed(int i) => Code[i] is InstructionNode n ? n.Mnemonic switch
    {
        "PHA" => Regs.A,
        "PHX" => Regs.X,
        "PHY" => Regs.Y,
        "PHP" => Regs.Flags,
        _ => Regs.None,
    } : Regs.None;

    /// <summary>
    /// Finds the pulls that give a pushed register back to itself, wherever the code goes in between: it is only used if it is
    /// used after them.
    /// </summary>
    private void FindRestores()
    {
        const int Deepest = 16;
        if (ReadsTheStack()) return;
        for (int i = 0; i < Code.Count; i++)
        {
            Regs saved = Pushed(i);
            if (saved == Regs.None) continue;
            string pull = saved switch { Regs.A => "PLA", Regs.X => "PLX", Regs.Y => "PLY", _ => "PLP" };
            var seen = new HashSet<(int, int)>();
            var work = new Stack<(int At, int Depth)>();
            var pulls = new HashSet<int>();
            work.Push((i + 1, 1));
            bool matched = true;
            while (matched && work.Count > 0)
            {
                var (at, depth) = work.Pop();
                if (!seen.Add((at, depth)) || StackReset(at)) continue;
                if (Pushed(at) != Regs.None) depth++;
                else if (Code[at] is InstructionNode { Mnemonic: "PLA" or "PLX" or "PLY" or "PLP" } n)
                {
                    if (depth == 1)
                    {
                        pulls.Add(at);
                        matched = n.Mnemonic == pull;
                        continue;
                    }
                    depth--;
                }
                if (after[at].Length == 0 || depth > Deepest || Takes(at) || (calls[at] >= 0 && escapes[calls[at]])) matched = false;
                foreach (int k in after[at]) work.Push((k, depth));
            }
            if (!matched || pulls.Count == 0) continue;
            restores[i] = pulls.ToArray();
            between[i] = seen.Select(x => x.Item1).Distinct().Where(k => !pulls.Contains(k)).ToArray();
        }
    }

    /// <summary>
    /// Whether the program uses the stack without a push or a pull: it looks at it where it lies (LDA 0x0101, X), or moves
    /// the pointer over part of it (INX, TXS).
    /// </summary>
    public bool ReadsTheStack() => readsTheStack ??= pullsBefore || Code.Any(n => n is InstructionNode i && OnStack(i))
        || context.Used.Any(m => !entries.ContainsKey(m) && m.Code!.Any(n => n is InstructionNode i && (OnStack(i) || i.Mnemonic == "TXS")));

    private bool? readsTheStack;

    /// <summary>
    /// The pushes and pulls that keep a register round code that does not change it, where nothing uses the pull's flags.
    /// </summary>
    public HashSet<int> NeedlessSaves()
    {
        const Regs Kept = Regs.A | Regs.X | Regs.Y;
        int n = Code.Count;
        // what is safe in its caller's hands: code that only runs between a push and its pull
        var from = Ways();
        var called = new HashSet<int>(entries.Values.Select(id => labels[id])) { 0 };
        var kept = new Regs[n];
        for (int i = 0; i < n; i++)
        {
            if (restores[i] == null) continue;
            var inside = between[i]!.ToHashSet();
            if (inside.Concat(restores[i]!).Any(k => called.Contains(k) || from[k].Any(j => j != i && !inside.Contains(j)))) continue;
            foreach (int k in inside.Concat(restores[i]!)) kept[k] |= Pushed(i);
        }
        // what a call of each place may change
        Regs Own(int i) => maySet[i] & ~kept[i];
        var changes = new Regs[n];
        bool more = true;
        while (more)
        {
            more = false;
            for (int i = n - 1; i >= 0; i--)
            {
                Regs c = Own(i) | (calls[i] >= 0 ? changes[calls[i]] & ~kept[i] : Regs.None);
                foreach (int k in after[i]) c |= changes[k];
                if (c == changes[i]) continue;
                changes[i] = c;
                more = true;
            }
        }
        var spare = new HashSet<int>();
        for (int i = 0; i < n; i++)
        {
            if (restores[i] == null || (Pushed(i) & Kept) == 0) continue;
            Regs r = Pushed(i);
            bool Changed(int k) => back[k] || ((maySet[k] | (calls[k] >= 0 ? changes[calls[k]] : Regs.None)) & r) != 0;
            if (between[i]!.Any(Changed) || restores[i]!.Any(p => (LiveAfter(p) & Regs.NZ) != 0)) continue;
            spare.Add(i);
        }
        // a pull goes with every push it belongs to, and a push with every pull
        while (true)
        {
            var stay = Enumerable.Range(0, n).Where(i => restores[i] != null && !spare.Contains(i)).SelectMany(i => restores[i]!).ToHashSet();
            for (int i = 0; i < n; i++) if (restores[i] == null && Pushed(i) != Regs.None) foreach (int p in Reached(i)) stay.Add(p);
            if (spare.RemoveWhere(i => restores[i]!.Any(stay.Contains)) == 0) break;
        }
        return spare.Concat(spare.SelectMany(i => restores[i]!)).ToHashSet();
    }

    /// <summary>The pulls that may take what node <paramref name="i"/> pushed, where that is not simply a register kept.</summary>
    private IEnumerable<int> Reached(int i)
    {
        var seen = new HashSet<(int, int)>();
        var work = new Stack<(int At, int Depth)>();
        work.Push((i + 1, 1));
        while (work.Count > 0)
        {
            var (at, depth) = work.Pop();
            if (!seen.Add((at, depth)) || StackReset(at) || depth > 16) continue;
            if (Pushed(at) != Regs.None) depth++;
            else if (Code[at] is InstructionNode { Mnemonic: "PLA" or "PLX" or "PLY" or "PLP" } && --depth == 0)
            {
                yield return at;
                continue;
            }
            foreach (int k in after[at]) work.Push((k, depth));
        }
    }

    /// <summary>Whether the decimal flag may be set: ADC and SBC then do not do what INC does, and #n - 1 with a carry is not #n.</summary>
    public bool Decimal => isDecimal ??= around.Decimal
        || Enumerable.Range(0, Code.Count).Any(i => Pushes(i) == 1 && Code[i] is InstructionNode { Mnemonic: not "PHP" } && Reached(i).Any(p => Code[p] is InstructionNode { Mnemonic: "PLP" }))
        || Enumerable.Range(1, Code.Count - 1).Any(i => Code[i] is ReturnNode { Mnemonic: "RTI" } && Pushes(i - 1) == 1 && Code[i - 1] is InstructionNode { Mnemonic: not "PHP" });

    private bool? isDecimal;

    private void FindUses()
    {
        int n = Code.Count;
        Array.Fill(setAlways, Regs.All);
        var addressed = around.Callers.Where(entries.ContainsKey).Select(m => labels[entries[m]]).ToArray();
        bool any = around.Callers.Any(m => !entries.ContainsKey(m));
        bool changed = true;
        while (changed)
        {
            changed = false;
            Regs there = any ? Regs.All : Regs.None;
            foreach (int k in addressed) there |= usedFirst[k];
            for (int i = n - 1; i >= 0; i--)
            {
                if (indirect[i] && !dispatches[i]) uses[i] |= there;
                Regs u = Regs.None, s = Regs.All;
                foreach (int k in after[i]) { u |= usedFirst[k]; s &= setAlways[k]; }
                if (StackReset(i))
                {
                    // what returns after it returns to code that may look at anything that is not set in between
                    if (resetReturns) foreach (int k in after[i]) u |= Regs.All & ~setAlways[k];
                    s = Regs.All;
                }
                else if (after[i].Length == 0) s = Regs.None;
                if (calls[i] >= 0)
                {
                    Regs always = escapes[calls[i]] || back[i] ? Regs.None : setAlways[calls[i]];
                    u = usedFirst[calls[i]] | (u & ~always);
                    s = escapes[calls[i]] ? Regs.None : s | always;
                }
                else
                {
                    u = uses[i] | (u & ~sets[i]);
                    s = escapes[i] && unknown[i] ? Regs.None : s | sets[i];
                }
                if (restores[i] is int[] pulls)
                {
                    // as if it were never changed between the push and the pull
                    Regs saved = Pushed(i), used = Regs.None, set = saved;
                    foreach (int p in pulls) { used |= usedFirst[p + 1]; set &= setAlways[p + 1]; }
                    u |= used & saved | uses[i];
                    s = (s & ~saved) | set;
                }
                if (u == usedFirst[i] && s == setAlways[i]) continue;
                usedFirst[i] = u;
                setAlways[i] = s;
                changed = true;
            }
        }
        // what is used after the return, from the calls to the returns
        var work = new Stack<int>();
        void Want(int i, Regs r)
        {
            if ((r & ~wanted[i]) == 0) return;
            wanted[i] |= r;
            work.Push(i);
        }
        if (!context.IsApplet) Want(0, Regs.All);       // (an applet hands nothing back in registers)
        foreach (var m in around.Callers) if (entries.TryGetValue(m, out int id)) Want(labels[id], Regs.All);
        for (int i = 0; i < n; i++)
        {
            if (StackReset(i) && resetReturns) foreach (int k in after[i]) Want(k, Regs.All);
            if (calls[i] >= 0) Want(calls[i], (escapes[calls[i]] && far ? Regs.All : Regs.None) | LiveBefore(i + 1));
        }
        while (work.Count > 0)
        {
            int i = work.Pop();
            if (!StackReset(i)) foreach (int k in after[i]) Want(k, wanted[i]);
            if (calls[i] >= 0 && escapes[calls[i]]) Want(calls[i], wanted[i]);
            if (i > 0 && calls[i - 1] >= 0) Want(calls[i - 1], LiveBefore(i));
        }
    }

    /// <summary>The registers and flags whose values just before node <paramref name="i"/> may be used.</summary>
    public Regs LiveBefore(int i) => usedFirst[i] | (wanted[i] & ~setAlways[i]);

    /// <summary>The registers and flags whose values just after node <paramref name="i"/> may be used.</summary>
    public Regs LiveAfter(int i)
    {
        Regs live = after[i].Length == 0 ? wanted[i] : Regs.None;
        foreach (int k in after[i]) live |= LiveBefore(k);
        return live;
    }

    /// <summary>The registers and flags used at a label or after it.</summary>
    public Regs LiveAt(int label) => LiveBefore(labels[label]);

    // ---- What is known -------------------------------------------------------------------------------

    /// <summary>
    /// The zero page bytes only the program's own instructions change: an applet's, and the parameters of BIOS calls.
    /// The rest has the hardware, and what the interrupt handler counts and sets.
    /// </summary>
    private bool Tracked(int at) => context.IsApplet && at is (>= 0x10 and <= 0x1F) or (>= 0x59 and <= 0xDF);

    /// <summary>What is known before node <paramref name="i"/>, or null if execution never comes there.</summary>
    public Facts? Before(int i) => before[i];

    private readonly Dictionary<int, List<int>> callers = new();    // return -> the calls it comes back to

    /// <summary>Where a register is used after node <paramref name="i"/>, for messages (after <see cref="FindFacts"/>), or null.</summary>
    public Token? UsedAt(int i, Regs r)
    {
        var seen = new HashSet<int>();
        var work = new Queue<int>(after[i].Length > 0 ? after[i] : callers.GetValueOrDefault(i)?.Select(c => c + 1) ?? Array.Empty<int>());
        while (work.Count > 0)
        {
            int k = work.Dequeue();
            if (!seen.Add(k)) continue;
            if ((uses[k] & r) != 0) return Code[k].Source;
            if ((sets[k] & r) != 0) continue;
            if (calls[k] >= 0)
            {
                work.Enqueue(calls[k]);
                if ((setAlways[calls[k]] & r) != 0) continue;
            }
            foreach (int to in after[k]) work.Enqueue(to);
            if (after[k].Length == 0) foreach (int c in callers.GetValueOrDefault(k) ?? new List<int>()) work.Enqueue(c + 1);
        }
        return null;
    }

    /// <summary>What a node may change, with all that it calls.</summary>
    public Regs MayChange(int i)
    {
        if (calls[i] < 0) return maySet[i];
        Regs may = Regs.None;
        foreach (int k in From(new[] { calls[i] })) may |= maySet[k];
        return may;
    }

    /// <summary>Works out <see cref="Before"/>.</summary>
    public void FindFacts()
    {
        int n = Code.Count;
        // what a call may change: from each place to the return
        var mayset = new Regs[n];
        var maywrite = new ZeroPageSet[n];
        bool changed = true;
        while (changed)
        {
            changed = false;
            for (int i = n - 1; i >= 0; i--)
            {
                Regs s = maySet[i];
                var w = writes[i];
                if (calls[i] >= 0) { s |= mayset[calls[i]]; w |= maywrite[calls[i]]; }
                if (!StackReset(i)) foreach (int k in after[i]) { s |= mayset[k]; w |= maywrite[k]; }
                if (s == mayset[i] && w.Same(maywrite[i])) continue;
                mayset[i] = s;
                maywrite[i] = w;
                changed = true;
            }
        }
        // the returns each place may come to
        var returns = Enumerable.Range(0, n).Where(i => Code[i] is ReturnNode || (unknown[i] && (after[i].Length == 0 || escapes[i]))).ToArray();
        var number = new Dictionary<int, int>();
        foreach (int r in returns) number[r] = number.Count;
        var comes = new BigInteger[n];
        changed = true;
        while (changed)
        {
            changed = false;
            for (int i = n - 1; i >= 0; i--)
            {
                BigInteger b = number.TryGetValue(i, out int k) ? BigInteger.One << k : BigInteger.Zero;
                if (!StackReset(i)) foreach (int to in after[i]) b |= comes[to];
                if (calls[i] >= 0 && escapes[calls[i]]) b |= comes[calls[i]];
                if (b == comes[i]) continue;
                comes[i] = b;
                changed = true;
            }
        }
        callers.Clear();
        var returnsOf = new Dictionary<int, int[]>();      // a method's code -> the returns it may come to
        for (int i = 0; i < n; i++)
        {
            if (calls[i] < 0) continue;
            if (!returnsOf.TryGetValue(calls[i], out var its)) returnsOf[calls[i]] = its = returns.Where(r => ((comes[calls[i]] >> number[r]) & 1) != 0).ToArray();
            foreach (int r in its)
            {
                if (!callers.TryGetValue(r, out var list)) callers[r] = list = new List<int>();
                list.Add(i);
            }
        }

        var work = new Queue<int>();
        var queued = new bool[n];
        void Again(int i)
        {
            if (queued[i]) return;
            queued[i] = true;
            work.Enqueue(i);
        }
        void Come(int i, Facts f)
        {
            if (before[i] == null) before[i] = f.Clone();
            else if (!before[i]!.Meet(f)) return;
            Again(i);
        }
        Come(0, new Facts());
        foreach (var m in around.Callers) if (entries.TryGetValue(m, out int id)) Come(labels[id], new Facts());
        Facts state = new(), taken = new(), atReturns = new(), left = new();         // (made once: this is done for every node, many times)
        while (work.Count > 0)
        {
            int i = work.Dequeue();
            queued[i] = false;
            state.Set(before[i]!);
            if (calls[i] >= 0)
            {
                Come(calls[i], state);
                Facts? known = null;                        // what is known at every return
                bool returned = false;
                foreach (int r in returnsOf[calls[i]])
                {
                    if (before[r] is not Facts then) continue;
                    returned = true;
                    if (unknown[r]) { left.Set(then); Leave(r, left); then = left; }
                    if (known == null) (known = atReturns).Set(then); else known.Meet(then);
                }
                if (escapes[calls[i]] || back[i]) { returned = true; known = new Facts(); }
                if (!returned) continue;                    // (when it does, this comes again)
                if (back[i]) Kill(state, Regs.All, ZeroPageSet.Everything); else Kill(state, mayset[calls[i]], maywrite[calls[i]]);
                state.Join(known!);
                Come(i + 1, state);
                continue;
            }
            if (callers.TryGetValue(i, out var sites)) foreach (int s in sites) if (before[s] != null) Again(s);
            if (after[i].Length == 0) continue;
            if (unknown[i]) Leave(i, state);
            else Step(state, Code[i]);
            if (Code[i] is BranchNode b)
            {
                taken.Set(state);
                if (Assume(taken, b.Mnemonic, true)) Come(after[i][1], taken);
                if (Assume(state, b.Mnemonic, false)) Come(i + 1, state);
                continue;
            }
            foreach (int k in after[i]) Come(k, state);
        }
    }

    /// <summary>What is still known after code that is not here.</summary>
    private void Leave(int i, Facts f)
    {
        Kill(f, maySet[i], writes[i]);
    }

    private static void Kill(Facts f, Regs r, ZeroPageSet memory)
    {
        if ((r & Regs.A) != 0) f.Forget(0);
        if ((r & Regs.X) != 0) f.Forget(1);
        if ((r & Regs.Y) != 0) f.Forget(2);
        f.ForgetFlags(r);
        f.ForgetMemory(memory);
    }

    /// <summary>1 if a branch is always taken, 0 if never, -1 if that is not known.</summary>
    public static int Taken(Facts f, string branch) => branch switch
    {
        "BEQ" => f.Z,
        "BNE" => f.Z < 0 ? -1 : 1 - f.Z,
        "BMI" => f.N,
        "BPL" => f.N < 0 ? -1 : 1 - f.N,
        "BCS" => f.C,
        "BCC" => f.C < 0 ? -1 : 1 - f.C,
        "BVS" => f.V,
        "BVC" => f.V < 0 ? -1 : 1 - f.V,
        _ => -1,
    };

    /// <summary>What is known of the flags.</summary>
    public static FlagValues Flags(Facts f) =>
        (f.C switch { 0 => FlagValues.CarryClear, 1 => FlagValues.CarrySet, _ => FlagValues.None }) | (f.Z switch { 0 => FlagValues.NotZero, 1 => FlagValues.Zero, _ => FlagValues.None })
        | (f.N switch { 0 => FlagValues.Plus, 1 => FlagValues.Minus, _ => FlagValues.None }) | (f.V switch { 0 => FlagValues.OverflowClear, 1 => FlagValues.OverflowSet, _ => FlagValues.None });

    /// <summary>Adds that a branch was taken, or was not. False if that cannot be.</summary>
    public static bool Assume(Facts f, string branch, bool taken)
    {
        int known = Taken(f, branch);
        if (known >= 0) return known == (taken ? 1 : 0);
        bool on = taken == (branch is "BEQ" or "BMI" or "BCS" or "BVS");
        switch (branch)
        {
            case "BEQ" or "BNE":
                f.Z = on ? 1 : 0;
                if (!on) break;
                if (f.Compared >= 0 || !f.TestedMemory.IsEmpty || f.Tested.Contains(true)) f.N = 0;    // (not after BIT)
                for (int r = 0; r < 3; r++) if (f.Tested[r]) SetValue(f, r, 0);
                for (int i = 0; i < 256; i++) if (f.TestedMemory.Has(i)) f.Memory[i] = 0;
                if (f.Compared >= 0) SetValue(f, f.Compared, f.ComparedWith);
                break;
            case "BMI" or "BPL":
                f.N = on ? 1 : 0;
                break;
            case "BCS" or "BCC":
                f.C = on ? 1 : 0;
                break;
            case "BVS" or "BVC":
                f.V = on ? 1 : 0;
                break;
        }
        return true;
    }

    /// <summary>A register turns out to hold a value: so do its copies.</summary>
    private static void SetValue(Facts f, int register, int value)
    {
        for (int r = 0; r < 3; r++) if (f.Equal(r, register)) f.Value[r] = (short)value;
        for (int i = 0; i < 256; i++) if (f.Copies[register].Has(i)) f.Memory[i] = (short)value;
    }

    private static int RegisterOf(string mnemonic) => mnemonic[^1] switch { 'A' => 0, 'X' => 1, _ => 2 };

    /// <summary>What is known after an instruction, from what was before it.</summary>
    private void Step(Facts f, Node node)
    {
        if (node is TableJumpNode) { f.Forget(0); f.ForgetFlags(Regs.NZ); }
        if (node is not InstructionNode i) return;
        if (ToSpell(i) && f.Value[2] != 0) f.Forget(2);
        int at = i.Mode is Mode.Implied or Mode.Accumulator ? -1 : Operand(i);
        int number = i.Mode == Mode.Immediate && at >= 0 ? at & 0xFF : -1;
        int zp = i.Mode is Mode.ZeroPage or Mode.Absolute && at is >= 0 and < 0x100 && Tracked(at) ? at : -1;
        switch (i.Mnemonic)
        {
            case "LDA" or "LDX" or "LDY":
            {
                int r = RegisterOf(i.Mnemonic);
                if (zp >= 0) f.LoadFrom(r, zp);
                else if (number < 0 || f.Value[r] != number) f.Load(r, number);
                f.Test(r);
                return;
            }
            case "STA" or "STX" or "STY":
                if (zp >= 0) f.Store(zp, RegisterOf(i.Mnemonic), -1);
                else f.ForgetMemory(Writes(i));
                return;
            case "STZ":
                if (zp >= 0) f.Store(zp, -1, 0);
                else f.ForgetMemory(Writes(i));
                return;
            case "TAX": f.Copy(1, 0); f.Test(1); return;
            case "TAY": f.Copy(2, 0); f.Test(2); return;
            case "TXA": f.Copy(0, 1); f.Test(0); return;
            case "TYA": f.Copy(0, 2); f.Test(0); return;
            case "INX" or "DEX" or "INY" or "DEY":
            {
                int r = RegisterOf(i.Mnemonic), v = f.Value[r];
                f.Load(r, v < 0 ? -1 : (v + (i.Mnemonic[0] == 'I' ? 1 : -1)) & 0xFF);
                f.Test(r);
                return;
            }
            case "INC" or "DEC" when i.Mode == Mode.Accumulator:
                f.Load(0, f.Value[0] < 0 ? -1 : (f.Value[0] + (i.Mnemonic == "INC" ? 1 : -1)) & 0xFF);
                f.Test(0);
                return;
            case "CLC": f.C = 0; return;
            case "SEC": f.C = 1; return;
            case "CMP" or "CPX" or "CPY":
            {
                int r = i.Mnemonic switch { "CMP" => 0, "CPX" => 1, _ => 2 };
                if (number == 0) { f.Test(r); f.C = 1; return; }
                f.ForgetFlags(Regs.NZ | Regs.C);
                int with = number >= 0 ? number : zp >= 0 ? f.Memory[zp] : -1;
                if (zp >= 0 && f.Copies[r].Has(zp)) { f.Z = 1; f.N = 0; f.C = 1; return; }
                if (with < 0) return;
                if (f.Value[r] >= 0)
                {
                    f.C = f.Value[r] >= with ? 1 : 0;
                    f.FlagsOf((f.Value[r] - with) & 0xFF);
                }
                else (f.Compared, f.ComparedWith) = (r, with);
                return;
            }
            case "BIT":
                f.ForgetFlags(Effect(i).Sets);
                return;
            case "AND" or "ORA":
            {
                f.Load(0, -1);
                f.Test(0);
                if (number < 0) return;
                if (i.Mnemonic == "AND" && number < 0x80) f.N = 0;
                if (i.Mnemonic == "ORA" && number != 0) f.Z = 0;
                if (i.Mnemonic == "ORA" && number >= 0x80) f.N = 1;
                return;
            }
        }
        var (_, sets) = Effect(i);
        if ((sets & Regs.A) != 0) f.Forget(0);
        if ((sets & Regs.X) != 0) f.Forget(1);
        if ((sets & Regs.Y) != 0) f.Forget(2);
        f.ForgetFlags(sets);
        f.ForgetMemory(Writes(i));
        if ((sets & Regs.NZ) == Regs.NZ)
        {
            if ((sets & (Regs.A | Regs.X | Regs.Y)) is var r and not Regs.None) f.Test(r == Regs.A ? 0 : r == Regs.X ? 1 : 2);
            else if (zp >= 0) f.TestedMemory.Add(zp);
        }
        if (i.Mnemonic is "ADC" or "SBC" && context.SpellFor6502 && Decimal) f.ForgetFlags(Regs.NZ);       // (they are not A's, on the 6502)
        if (i.Mnemonic == "LSR") f.N = 0;
        if (i.Mnemonic == "CLV") f.V = 0;
    }
}

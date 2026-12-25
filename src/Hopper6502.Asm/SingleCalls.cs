namespace Hopper6502.Asm;

/// <summary>
/// <c>SMALLCODE</c>: what is called from one place goes there, before the program is packed (<see cref="Packer"/>). <see cref="ProgramOptimiser"/> has
/// done so with the methods that pull no more often than they push. Here the stack is followed on each way through the method, so one that
/// pulls what it pushed before each of its returns goes too; and so does a call of the BIOS, LDX #n; JMP [dispatch], when all
/// of them share one JMP.
/// </summary>
internal static class SingleCalls
{
    /// <summary>Copies them, and drops the methods.</summary>
    /// <param name="context">The program.</param>
    /// <param name="starts">Where execution comes from outside.</param>
    /// <param name="movable">Whether a method will be packed.</param>
    public static void Copy(CompileContext context, List<MethodInfo> starts, Func<MethodInfo, bool> movable)
    {
        OneDispatch(context, movable);
        if (context.Model.Exports) return;                  // (its overlays call its methods: one that went would be in each of them)
        var entries = starts.ToHashSet();
        while (true)
        {
            var loose = Loose(context);
            if (!ProgramOptimiser.InlineSingleCalls(context, entries, () => context.NextLabelId++, m => movable(m) && !loose.Contains(m) && Pays(m))) return;
            ProgramOptimiser.RemoveUnreached(context, starts);
        }
    }

    /// <summary>All the JMP [ZP.BIOSDISPATCH] become jumps to one, which is a method: a byte less each, or three.</summary>
    private static void OneDispatch(CompileContext context, Func<MethodInfo, bool> movable)
    {
        var those = context.Used.Where(movable).Where(m => m.Code!.Any(n => ProgramFlow.IsDispatch(context, n))).ToList();
        if (those.Sum(m => m.Code!.Count(n => ProgramFlow.IsDispatch(context, n))) < 2) return;
        var first = (InstructionNode)those[0].Code!.First(n => ProgramFlow.IsDispatch(context, n));
        var bios = new MethodInfo { FullName = "callBIOS", Name = "callBIOS", Unit = first.Unit, Token = first.Source, Tokens = new List<Token>(), Code = new List<Node> { first } };
        foreach (var m in those)
        {
            for (int i = 0; i < m.Code!.Count; i++)
                if (ProgramFlow.IsDispatch(context, m.Code[i])) m.Code[i] = new CallNode { Source = m.Code[i].Source, Unit = m.Code[i].Unit, Inlined = m.Code[i].Inlined, Method = bios, Tail = true };
        }
        context.MethodUsed(bios);
    }

    /// <summary>Whether a method is no larger where it is called from: that saves JSR and one RTS, but each other RTS becomes a jump, and a JMP to another method a call and a jump.</summary>
    private static bool Pays(MethodInfo m)
    {
        int returns = m.Code!.Count(n => n is ReturnNode), tails = m.Code!.Count(n => n is CallNode { Tail: true });
        return returns > 0 ? 4 - (returns - 1) - 3 * tails > 0 : tails == 1;
    }

    /// <summary>
    /// The methods that must be called with JSR: they, or one they call, may take their return address from the stack or look at it, or
    /// it is not plain that they do not.
    /// </summary>
    private static HashSet<MethodInfo> Loose(CompileContext context)
    {
        var loose = context.Used.Where(m => !Level(context, m)).ToHashSet();
        // what one of them takes may be the address its caller goes back to
        var takes = loose.ToHashSet();
        bool more = true;
        while (more)
        {
            more = false;
            foreach (var m in context.Used) if (!takes.Contains(m) && m.Code!.Any(n => n is CallNode { Tail: true } c && takes.Contains(c.Method))) more = takes.Add(m);
        }
        foreach (var m in context.Used) if (m.Code!.Any(n => n is CallNode c && takes.Contains(c.Method))) loose.Add(m);
        return loose;
    }

    /// <summary>Whether a method has pulled all it pushed, and no more, wherever it returns.</summary>
    private static bool Level(CompileContext context, MethodInfo m)
    {
        var code = m.Code!;
        var labels = new Dictionary<int, int>();
        for (int i = 0; i < code.Count; i++) if (code[i] is LabelNode l) labels[l.Id] = i;
        var depth = new int[code.Count];
        Array.Fill(depth, -1);
        var work = new Stack<int>();
        bool Reach(int i, int d)
        {
            if (i >= code.Count || d < 0) return false;
            if (depth[i] >= 0) return depth[i] == d;
            depth[i] = d;
            work.Push(i);
            return true;
        }
        if (!Reach(0, 0)) return false;
        while (work.Count > 0)
        {
            int i = work.Pop();
            bool fine = code[i] switch
            {
                LabelNode => Reach(i + 1, depth[i]),
                JumpNode j => Reach(labels[j.Target], depth[i]),
                BranchNode b => Reach(labels[b.Target], depth[i]) && Reach(i + 1, depth[i]),
                CallNode { Tail: false } => Reach(i + 1, depth[i]),
                CallNode => depth[i] == 0,
                ReturnNode { Mnemonic: "RTS" } => depth[i] == 0,
                InstructionNode n when n.Mnemonic is "TSX" or "TXS" or "BRK" or "WAI" or "JSR" => false,
                InstructionNode { IsTerminator: true } n => ProgramFlow.IsDispatch(context, n) && depth[i] == 0,
                InstructionNode n => Reach(i + 1, depth[i] + ProgramFlow.Pushes(n)),
                _ => false,
            };
            if (!fine) return false;
        }
        return true;
    }
}

namespace Hopper6502.Asm;

/// <summary>
/// <c>SMALLCODE</c>: a string that is another one, or the end of it, or a part with a zero after it, is not placed again: its address is in the other
/// (<see cref="Packer"/>). Not a table: a program's owner may look for one in the image and write to it there (a clock, a limit).
/// </summary>
internal static class SharedData
{
    /// <summary>Notes for each string that is part of another where it is (<see cref="CompileContext.Inside"/>).</summary>
    public static void Find(CompileContext context)
    {
        var written = Written(context);
        var kept = new List<ConstInfo>();
        // the longest first: what is part of one that is part of another is part of that too
        foreach (var text in context.DataUsedList.Where(d => d.Type == "string" && d.StringBytes != null && !written.Contains(d)).OrderByDescending(d => d.DataSize))
        {
            var other = kept.Find(k => k.StringBytes!.AsSpan().IndexOf(text.StringBytes) >= 0);
            if (other == null) kept.Add(text);
            else context.Inside[text] = (other, other.StringBytes!.AsSpan().IndexOf(text.StringBytes));
        }
    }

    /// <summary>
    /// Whether a program is smaller with its strings and tables first, after a JMP past them: their addresses are then known before the code
    /// is packed, and two on the same page are given to a routine by the same LDY #high; JSR, which is kept once. If so, those that
    /// go to the same routine first are put one after the other.
    /// </summary>
    public static bool First(CompileContext context)
    {
        int places = 0;
        var to = new Dictionary<ConstInfo, string>();
        foreach (var m in context.Used)
        {
            var code = m.Code!;
            for (int i = 0; i < code.Count; i++)
            {
                if (code[i] is not InstructionNode { Mode: Mode.Immediate, Operand: Expr e }) continue;
                foreach (var name in ProgramFlow.Names(e))
                {
                    if (context.ResolverFor(code[i].Unit).Lookup(name) is not ConstInfo { IsData: true } data) continue;
                    places++;
                    if (context.Inside.TryGetValue(data, out var other)) data = other.Data;
                    to.TryAdd(data, code.Skip(i + 1).Take(12).TakeWhile(n => !n.IsTerminator || n is CallNode).OfType<CallNode>().FirstOrDefault()?.Method.FullName ?? "");
                }
            }
        }
        if (places < 10) return false;
        var together = to.Values.GroupBy(r => r).ToDictionary(g => g.Key, g => g.Count());
        var order = context.DataUsedList.OrderByDescending(d => to.TryGetValue(d, out var r) ? together[r] : 0).ThenBy(d => to.GetValueOrDefault(d), StringComparer.Ordinal).ToList();
        context.DataUsedList.Clear();
        context.DataUsedList.AddRange(order);
        return true;
    }

    /// <summary>What an instruction that writes names.</summary>
    private static HashSet<ConstInfo> Written(CompileContext context)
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
            if (n is InstructionNode { Operand: Expr e } i && ProgramFlow.Writes(i.Mnemonic, i.Mode)) Name(e, n.Unit);
        return found;
    }
}

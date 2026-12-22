namespace Hopper6502.Asm;

/// <summary>Places methods and data in memory, resolves addresses and writes the bytes.</summary>
internal static class Linker
{
    /// <summary>Where banked units are placed: the v3 banking window.</summary>
    public const int BankOrigin = 0xC000;

    /// <summary>One past the banking window.</summary>
    public const int BankEnd = 0xE000;

    public static void Link(CompileContext context, AssemblyResult result, Model model)
    {
        var defines = context.Defines;
        int origin;
        if (context.IsApplet) origin = context.Origin ?? Assembler.AppletOrigin;
        else if (defines.Contains("ROM_1K")) origin = 0xFC00;
        else if (defines.Contains("ROM_4K")) origin = 0xF000;
        else if (defines.Contains("ROM_8K")) origin = 0xE000;
        else if (defines.Contains("ROM_16K")) origin = 0xC000;
        else if (defines.Contains("ROM_48K")) origin = 0x4000;
        else origin = 0x8000;
        result.Origin = origin;

        int limit = context.IsApplet ? 0x10000 : 0xFFFA;
        int address = origin;
        int bankAddress = BankOrigin;
        bool anyBanked = false;
        foreach (var method in context.Used.Where(m => m.Overlay == 0))
        {
            int size = method.Code!.Sum(n => n.Size);
            bool banked = method.Unit.IsBanked;
            anyBanked |= banked;
            int at = banked ? bankAddress : address;
            at = SkipReserved(model, at, size);
            method.Address = at;
            method.Size = size;
            int a = at;
            foreach (var n in method.Code!)
            {
                n.Address = a;
                a += n.Size;
            }
            if (banked) bankAddress = at + size; else address = at + size;
        }

        // data may refer to other data (a table of string addresses): find it all first
        for (int i = 0; i < context.DataUsedList.Count; i++)
        {
            var data = context.DataUsedList[i];
            if (data.Elements == null) continue;
            var resolver = context.ResolverFor(data.Unit);
            foreach (var e in data.Elements)
            {
                try { e.Evaluate(resolver); }
                catch (DeferredValueException) { }
            }
        }
        foreach (var data in context.DataUsedList.Where(d => d.Overlay == 0))
        {
            bool banked = data.Unit.IsBanked;
            anyBanked |= banked;
            int at = SkipReserved(model, banked ? bankAddress : address, data.DataSize);
            context.DataAddresses[data] = at;
            if (banked) bankAddress = at + data.DataSize; else address = at + data.DataSize;
        }
        result.End = address;
        if (anyBanked)
        {
            if (context.IsApplet || origin < BankEnd)
                throw new AsmException(null, "banked units need a ROM program at 0xE000 or above (ROM_8K or smaller)");
            result.FixedOrigin = origin;
            result.Origin = BankOrigin;
            result.BankEnd = bankAddress;
            if (bankAddress > BankEnd)
                throw new AsmException(null, $"the banked units do not fit: they run from 0x{BankOrigin:X4} to 0x{bankAddress - 1:X4}, past 0x{BankEnd - 1:X4}");
            foreach (var method in context.Used.Where(m => !m.Unit.IsBanked))
            {
                foreach (var n in method.Code!)
                {
                    MethodInfo? callee = n switch
                    {
                        CallNode c => c.Method,
                        SwitchTableNode t => t.Methods.FirstOrDefault(m => m.Unit.IsBanked),
                        _ => null,
                    };
                    if (callee != null && callee.Unit.IsBanked)
                        throw new AsmException(n.Source,
                            $"'{method.FullName}' calls '{callee.FullName}', which is banked: code outside the bank reaches it only through a bank switch (a jump table)");
                }
            }
        }
        else
        {
            result.FixedOrigin = origin;
        }
        if (address > limit)
        {
            throw new AsmException(null,
                context.IsApplet
                    ? $"the program is too big: it ends at 0x{address:X4}"
                    : $"the program does not fit: code and data run from 0x{origin:X4} to 0x{address - 1:X4}, past the vectors at 0xFFFA (a larger ROM_xxK may help)");
        }

        PlaceOverlays(context, result, model);
        AssemblyResult Segment(int overlay) => overlay == 0 ? result : result.Overlays[overlay - 1];

        foreach (var method in context.Used)
        {
            var part = Segment(method.Overlay);
            var memory = part.Memory;
            var labels = new Dictionary<int, int>();
            foreach (var n in method.Code!)
            {
                if (n is BranchNode { Long: true, JumpLabel: int jumpLabel } lb) labels[jumpLabel] = lb.Address + lb.ShortSize;
                if (n is LabelNode l)
                {
                    labels[l.Id] = n.Address;
                    if (l.Name != null) part.Symbols[method.FullName + "." + l.Name] = n.Address;
                }
            }
            foreach (var n in method.Code!)
            {
                Encode(n, labels, memory, context);
                if (n.Size > 0)
                    part.Lines.Add(new LineInfo(n.Address, n.Size, n.Source.File.Path, n.Source.Line));
            }
            part.Methods.Add(new MethodSpan(method.FullName, method.Address, method.Size, method.Token.File.Path, method.Token.Line));
            part.Symbols[method.FullName] = method.Address;
        }
        // code copied from other methods: a span for each copy, and a symbol for a method that
        // only exists as copies (at its first copy), for the debugger
        var copies = new List<MethodSpan>();
        foreach (var method in context.Used.Where(m => m.Overlay == 0)) copies.AddRange(InlinedSpans(method));
        result.Methods.AddRange(copies);
        foreach (var span in copies.OrderBy(s => s.Address)) result.Symbols.TryAdd(span.Name, span.Address);


        foreach (var data in context.DataUsedList)
        {
            var part = Segment(data.Overlay);
            var memory = part.Memory;
            int at = context.DataAddresses[data];
            part.Symbols[data.FullName] = at;
            part.Data.Add(new DataSpan(data.FullName, at, data.DataSize, data.Token.File.Path, data.Token.Line));
            if (data.StringBytes != null)
            {
                Array.Copy(data.StringBytes, 0, memory, at, data.StringBytes.Length);
            }
            else if (data.LabelTableEnum != null)
            {
                FillLabelTable(data, at, memory, part);
            }
            else
            {
                var resolver = context.ResolverFor(data.Unit);
                for (int i = 0; i < data.Elements!.Count; i++)
                {
                    long v = Value(data.Elements[i], resolver);
                    if (data.ElementSize == 1)
                    {
                        if (v is < -128 or > 255) throw new AsmException(data.Elements[i].Start, $"value {v} in {data.FullName} is not a byte");
                        memory[at + i] = (byte)v;
                    }
                    else
                    {
                        memory[at + i * 2] = (byte)v;
                        memory[at + i * 2 + 1] = (byte)(v >> 8);
                    }
                }
            }
        }

        if (!context.IsApplet)
        {
            var memory = result.Memory;
            string program = model.Program!.Name;
            int Vector(string name) => model.Methods.TryGetValue(program + "." + name, out var m) ? m.Address : 0;
            int nmi = Vector("NMI"), reset = Vector("Hopper"), irq = Vector("IRQ");
            memory[0xFFFA] = (byte)nmi; memory[0xFFFB] = (byte)(nmi >> 8);
            memory[0xFFFC] = (byte)reset; memory[0xFFFD] = (byte)(reset >> 8);
            memory[0xFFFE] = (byte)irq; memory[0xFFFF] = (byte)(irq >> 8);
            result.HasVectors = true;
        }
        foreach (var part in result.Overlays.Prepend(result))
        {
            part.Methods.Sort((a, b) => a.Address.CompareTo(b.Address));
            part.Lines.Sort((a, b) => a.Address.CompareTo(b.Address));
        }

        // the values of simple constants, for debuggers (zero page names and the like);
        // a plain resolver, so nothing new is marked as used after layout
        foreach (var c in model.Constants.Values)
        {
            if (c.IsData || c.Value == null) continue;
            try
            {
                result.Constants[c.FullName] = c.Value.Evaluate(new NameResolver(model, c.Unit));
                result.ConstantTypes[c.FullName] = c.Type;
            }
            catch (Exception e) when (e is AsmException or DeferredValueException) { }
        }
    }

    /// <summary>
    /// Places the program's own overlays (<c>overlay N;</c>): each group's area is after the one before it,
    /// the first the heap's first block (its data, on the page after the program), and as big as its
    /// largest overlay. One that nothing calls is empty.
    /// </summary>
    private static void PlaceOverlays(CompileContext context, AssemblyResult result, Model model)
    {
        if (model.LastOverlay == 0) return;
        if (!context.IsApplet) throw new AsmException(null, "only a program for the BIOS (HOPPER_BIOS_APPLET) can have overlays");
        int area = (((result.End - 1) >> 8) + 1) * 256 + 2;
        int largest = area;
        for (int n = 1; n <= model.LastOverlay; n++)
        {
            if (model.OverlayGroups.Contains(n)) area = largest;
            int address = area;
            var part = new AssemblyResult { Origin = area, FixedOrigin = area, IsAt = true, IsApplet = true, Cpu = result.Cpu };
            part.Files.AddRange(result.Files);
            foreach (var (path, text) in result.Sources) part.Sources[path] = text;
            bool called = false;
            foreach (var method in context.Used.Where(m => m.Overlay == n))
            {
                called = true;
                method.Address = address;
                method.Size = method.Code!.Sum(c => c.Size);
                foreach (var node in method.Code!)
                {
                    node.Address = address;
                    address += node.Size;
                }
            }
            foreach (var data in context.DataUsedList.Where(d => d.Overlay == n))
            {
                context.DataAddresses[data] = address;
                address += data.DataSize;
            }
            if (address > BankEnd) throw new AsmException(null, $"the program is too big: overlay {n} ends at 0x{address:X4}");
            part.End = called ? address : area;
            largest = Math.Max(largest, address);
            result.Overlays.Add(part);
        }
    }

    /// <summary>The runs of a method's code that were copied from other methods, at every depth.</summary>
    private static IEnumerable<MethodSpan> InlinedSpans(MethodInfo method)
    {
        var code = method.Code!.Where(n => n.Size > 0).ToList();
        int depth = 0;
        bool any = true;
        while (any)
        {
            any = false;
            int i = 0;
            while (i < code.Count)
            {
                var chain = code[i].Inlined;
                if (chain == null || chain.Count <= depth) { i++; continue; }
                any = true;
                int start = i;
                int end = code[i].Address + code[i].Size;
                i++;
                while (i < code.Count && code[i].Address == end && SamePrefix(code[i].Inlined, chain, depth))
                {
                    end += code[i].Size;
                    i++;
                }
                var step = chain[depth];
                var callee = step.Method;
                string into = depth == 0 ? method.FullName : chain[depth - 1].Method.FullName;
                yield return new MethodSpan(callee.FullName, code[start].Address, end - code[start].Address,
                    callee.Token.File.Path, callee.Token.Line, into, step.Call.File.Path, step.Call.Line);
            }
            depth++;
        }
    }

    private static bool SamePrefix(List<InlineStep>? chain, List<InlineStep> other, int depth)
    {
        if (chain == null || chain.Count <= depth) return false;
        for (int k = 0; k <= depth; k++)
        {
            if (!chain[k].Equals(other[k])) return false;
        }
        return true;
    }

    private static int SkipReserved(Model model, int address, int size)
    {
        bool moved = true;
        while (moved)
        {
            moved = false;
            foreach (var (start, length) in model.Reserved)
            {
                if (address < start + length && address + size > start)
                {
                    address = start + length;
                    moved = true;
                }
            }
        }
        return address;
    }

    private static long Value(Expr e, NameResolver resolver)
    {
        try
        {
            return e.Evaluate(resolver);
        }
        catch (DeferredValueException)
        {
            throw new AsmException(e.Start, "address not known after layout");
        }
    }

    private static void FillLabelTable(ConstInfo data, int at, byte[] memory, AssemblyResult result)
    {
        var e = data.LabelTableEnum!;
        foreach (var (member, value) in e.Values)
        {
            int? target = null;
            foreach (var (symbol, address) in result.Symbols)
            {
                if (symbol.EndsWith("." + member, StringComparison.Ordinal) && symbol.Count(ch => ch == '.') >= 2)
                {
                    target = address;
                    break;
                }
            }
            if (target == null) continue;
            memory[at + value] = (byte)target.Value;
            memory[at + value + 1] = (byte)(target.Value >> 8);
        }
    }

    internal static void Encode(Node node, Dictionary<int, int> labels, byte[] memory, CompileContext context)
    {
        int a = node.Address;
        var cpu = context.Cpu;
        switch (node)
        {
            case LabelNode:
                return;
            case ReturnNode r:
                memory[a] = Op(r.Mnemonic, Mode.Implied, cpu, node);
                return;
            case SwitchTableNode t:
            {
                int lsb = a + SwitchTableNode.CodeSize, msb = lsb + t.Methods.Count;
                byte indexed = t.Register == 'X' ? (byte)0xBD : (byte)0xB9; // LDA abs,X / LDA abs,Y
                byte[] code =
                {
                    0x48, indexed, (byte)lsb, (byte)(lsb >> 8), 0x85, SwitchTableNode.JumpAddress,
                    indexed, (byte)msb, (byte)(msb >> 8), 0x85, SwitchTableNode.JumpAddress + 1,
                    0x68, 0x6C, SwitchTableNode.JumpAddress, 0x00,
                };
                code.CopyTo(memory, a);
                for (int i = 0; i < t.Methods.Count; i++)
                {
                    memory[lsb + i] = (byte)t.Methods[i].Address;
                    memory[msb + i] = (byte)(t.Methods[i].Address >> 8);
                }
                return;
            }
            case CallNode c:
                memory[a] = c.Tail ? (byte)0x4C : (byte)0x20;
                memory[a + 1] = (byte)c.Method.Address;
                memory[a + 2] = (byte)(c.Method.Address >> 8);
                return;
            case JumpNode j:
            {
                int target = labels[j.Target];
                if (j.Long)
                {
                    memory[a] = 0x4C;
                    memory[a + 1] = (byte)target;
                    memory[a + 2] = (byte)(target >> 8);
                }
                else
                {
                    memory[a] = 0x80;
                    memory[a + 1] = (byte)(target - (a + 2));
                }
                return;
            }
            case BranchNode b:
            {
                int target = labels[b.Target];
                var resolver = context.ResolverFor(node.Unit);
                if (b.IsBitBranch)
                {
                    byte zp = (byte)Value(b.ZeroPage!, resolver);
                    if (b.Long)
                    {
                        memory[a] = Op(Opcodes.Invert(b.Mnemonic), Mode.ZeroPageRelative, cpu, node);
                        memory[a + 1] = zp;
                        memory[a + 2] = 3;
                        memory[a + 3] = 0x4C;
                        memory[a + 4] = (byte)target;
                        memory[a + 5] = (byte)(target >> 8);
                    }
                    else
                    {
                        memory[a] = Op(b.Mnemonic, Mode.ZeroPageRelative, cpu, node);
                        memory[a + 1] = zp;
                        memory[a + 2] = (byte)(target - (a + 3));
                    }
                }
                else if (b.Long)
                {
                    memory[a] = Op(Opcodes.Invert(b.Mnemonic), Mode.Relative, cpu, node);
                    memory[a + 1] = 3;
                    memory[a + 2] = 0x4C;
                    memory[a + 3] = (byte)target;
                    memory[a + 4] = (byte)(target >> 8);
                }
                else
                {
                    memory[a] = Op(b.Mnemonic, Mode.Relative, cpu, node);
                    memory[a + 1] = (byte)(target - (a + 2));
                }
                return;
            }
            case InstructionNode i:
            {
                memory[a] = Op(i.Mnemonic, i.Mode, cpu, node);
                var resolver = context.ResolverFor(node.Unit);
                switch (i.Mode)
                {
                    case Mode.Implied:
                    case Mode.Accumulator:
                        return;
                    case Mode.Relative:
                        memory[a + 1] = (byte)i.RawOffset;
                        return;
                    case Mode.ZeroPageRelative:
                        memory[a + 1] = (byte)Value(i.Operand!, resolver);
                        memory[a + 2] = (byte)i.RawOffset;
                        return;
                }
                long v = Value(i.Operand!, resolver);
                if (Opcodes.Length(i.Mode) == 2)
                {
                    if (i.Mode != Mode.Immediate && v is < 0 or > 0xFF)
                        throw new AsmException(i.Operand!.Start, $"0x{v:X4} is not a zero page address");
                    memory[a + 1] = (byte)v;
                }
                else
                {
                    memory[a + 1] = (byte)v;
                    memory[a + 2] = (byte)(v >> 8);
                }
                return;
            }
        }
    }

    private static byte Op(string mnemonic, Mode mode, CpuKind cpu, Node at)
    {
        if (!Opcodes.TryGet(mnemonic, mode, cpu, out byte op))
            throw new AsmException(at.Source, $"{mnemonic} has no such addressing mode on the {MethodCompiler.CpuName(cpu)}");
        return op;
    }
}

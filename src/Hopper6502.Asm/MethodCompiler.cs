namespace Hopper6502.Asm;

/// <summary>Compiles one method's statements into <see cref="Node"/>s.</summary>
internal sealed class MethodCompiler
{
    private static readonly HashSet<string> keywords = new(StringComparer.Ordinal)
    {
        "if", "else", "loop", "switch", "case", "default", "return", "break", "continue",
    };

    private static readonly Dictionary<string, string> conditionBranch = new(StringComparer.Ordinal)
    {
        ["Z"] = "BEQ", ["NZ"] = "BNE", ["C"] = "BCS", ["NC"] = "BCC",
        ["MI"] = "BMI", ["PL"] = "BPL", ["V"] = "BVS", ["NV"] = "BVC",
    };

    private readonly CompileContext context;
    private readonly MethodInfo method;
    private readonly List<Node> nodes;
    private readonly TokenCursor cursor;
    private readonly NameResolver resolver;
    private readonly bool isInline;
    private readonly Dictionary<string, int> labelIds;
    private readonly HashSet<string> labelsDefined;
    private readonly Stack<(int continueLabel, int breakLabel)> loops = new();
    private int depth;

    private MethodCompiler(CompileContext context, MethodInfo method, List<Node> nodes, bool isInline,
        Dictionary<string, int> labelIds, HashSet<string> labelsDefined)
    {
        this.context = context;
        this.method = method;
        this.nodes = nodes;
        this.isInline = isInline;
        this.labelIds = labelIds;
        this.labelsDefined = labelsDefined;
        cursor = new TokenCursor(method.Tokens, method.BodyStart);
        resolver = context.ResolverFor(method.Unit);
    }

    /// <summary>Compiles a method and returns its code.</summary>
    public static List<Node> Compile(CompileContext context, MethodInfo method)
    {
        var nodes = new List<Node>();
        var labels = new Dictionary<string, int>(StringComparer.Ordinal);
        var defined = new HashSet<string>(StringComparer.Ordinal);
        var compiler = new MethodCompiler(context, method, nodes, false, labels, defined);
        compiler.CompileBody();
        return nodes;
    }

    /// <summary>An inline method's code as a call copies it in (no RTS; UnitImage).</summary>
    internal static List<Node> CompileInline(CompileContext context, MethodInfo method)
    {
        var nodes = new List<Node>();
        var compiler = new MethodCompiler(context, method, nodes, true,
            new Dictionary<string, int>(StringComparer.Ordinal), new HashSet<string>(StringComparer.Ordinal));
        compiler.Block();
        return nodes;
    }

    private void CompileBody()
    {
        bool isProgramMethod = method.Unit.IsProgram;
        if (isProgramMethod && method.Name == "Hopper" && !context.IsApplet) EmitResetCode();
        Block();
        Token end = cursor.Previous;
        nodes.Add(new ReturnNode { Source = end, Unit = method.Unit, Mnemonic = ReturnMnemonic() });
        foreach (var (name, _) in labelIds)
        {
            if (!labelsDefined.Contains(name)) throw new AsmException(method.Token, $"undefined label '{name}' in {method.FullName}");
        }
    }

    private string ReturnMnemonic()
    {
        if (method.Unit.IsProgram)
        {
            if (method.Name is "IRQ" or "NMI") return "RTI";
            if (method.Name == "Hopper") return context.IsApplet ? "RTS" : (context.Cpu == CpuKind.Nmos6502 || context.SpellFor6502 ? "BRK" : "STP");
        }
        return "RTS";
    }

    private void EmitResetCode()
    {
        Token at = method.Token;
        Emit("CLD", Mode.Implied, null, at);
        Emit("LDX", Mode.Immediate, Number(0xFF, at), at);
        Emit("TXS", Mode.Implied, null, at);
        if (context.Defines.Contains("HOPPER_BIOS"))
        {
            // the BIOS system call vector in zero page points at SysCalls.SystemCallDispatcher
            var dispatcher = new Token(TokenKind.Identifier, "SysCalls.SystemCallDispatcher", 0, at.File, at.Line, at.Column);
            if (!context.Model.Methods.ContainsKey(dispatcher.Text))
                throw new AsmException(at, "HOPPER_BIOS needs a method SysCalls.SystemCallDispatcher");
            Expr name = new NameExpr { Start = dispatcher };
            Emit("LDA", Mode.Immediate, new BinaryExpr { Start = dispatcher, Op = "&", Left = name, Right = Number(0xFF, at) }, at);
            Emit("STA", Mode.ZeroPage, Number(0x22, at), at);
            Emit("LDA", Mode.Immediate, new BinaryExpr { Start = dispatcher, Op = ">>", Left = name, Right = Number(8, at) }, at);
            Emit("STA", Mode.ZeroPage, Number(0x23, at), at);
            try { resolver.Resolve(dispatcher); } // marks the dispatcher as used
            catch (DeferredValueException) { }
        }
    }

    private static NumberExpr Number(long value, Token at) => new() { Start = at, Value = value };

    private void Emit(string mnemonic, Mode mode, Expr? operand, Token at) =>
        nodes.Add(new InstructionNode { Source = at, Unit = method.Unit, Mnemonic = mnemonic, Mode = mode, Operand = operand });

    private int NewLabel() => context.NextLabelId++;

    private void PlaceLabel(int id, Token at, string? name = null) =>
        nodes.Add(new LabelNode { Source = at, Unit = method.Unit, Id = id, Name = name });

    private void Block()
    {
        cursor.Expect("{");
        depth++;
        while (!cursor.Current.Is("}"))
        {
            if (cursor.Current.Kind == TokenKind.End) throw new AsmException(cursor.Current, "'}' expected");
            Statement();
        }
        depth--;
        cursor.Advance();
    }

    private void Statement()
    {
        Token t = cursor.Current;
        if (t.Is("{")) { Block(); return; }
        if (t.Is(";")) { cursor.Advance(); return; }
        if (t.Kind != TokenKind.Identifier) throw new AsmException(t, $"statement expected, found {t}");
        switch (t.Text)
        {
            case "if": If(); return;
            case "loop": Loop(); return;
            case "switch": Switch(); return;
            case "return": Return(); return;
            case "break": BreakOrContinue(true); return;
            case "continue": BreakOrContinue(false); return;
            case "else": throw new AsmException(t, "'else' without 'if'");
            case "case":
            case "default": throw new AsmException(t, $"'{t.Text}' outside a 'switch'");
        }
        if (cursor.Next.Is(":") && !t.Text.Contains('.'))
        {
            Label();
            return;
        }
        bool emptyCall = cursor.Next.Is("(") && cursor.Peek(2).Is(")");
        if (Opcodes.IsMnemonic(t.Text) && !emptyCall)
        {
            Instruction();
            return;
        }
        if (cursor.Next.Is("("))
        {
            Call();
            return;
        }
        throw new AsmException(t, $"instruction, statement or method call expected, found {t}");
    }

    private void Label()
    {
        Token name = cursor.Advance();
        cursor.Expect(":");
        if (isInline) throw new AsmException(name, "labels are not allowed in inline methods");
        if (!labelsDefined.Add(name.Text)) throw new AsmException(name, $"label '{name.Text}' defined twice");
        PlaceLabel(LabelId(name.Text), name, name.Text);
    }

    private int LabelId(string name)
    {
        if (!labelIds.TryGetValue(name, out int id))
        {
            id = NewLabel();
            labelIds[name] = id;
        }
        return id;
    }

    private void Call()
    {
        Token name = cursor.Advance();
        cursor.Expect("(");
        cursor.Expect(")");
        cursor.Expect(";");
        MethodInfo? target = resolver.FindMethod(name);
        if (target == null)
        {
            var methods = resolver.FindMethods(name.Text);
            if (methods.Count > 1)
                throw new AsmException(name, $"'{name.Text}' is ambiguous ({string.Join(", ", methods.Select(m => m.FullName + "()"))}): qualify it with its unit");
            object found;
            try { found = resolver.Lookup(name); }
            catch (AsmException) { throw new AsmException(name, $"unknown method '{name.Text}'"); }
            throw new AsmException(name, $"'{name.Text}' is not a method ({found})");
        }
        if (target.IsInline)
        {
            if (context.InlineStack.Contains(target)) throw new AsmException(name, $"inline method '{target.FullName}' calls itself");
            context.InlineStack.Add(target);
            context.Inlined?.Invoke(target);
            int first = nodes.Count;
            var callMarker = new LabelNode { Source = name, Unit = method.Unit, Id = -1 };
            try
            {
                var inner = new MethodCompiler(context, target, nodes, true,
                    new Dictionary<string, int>(StringComparer.Ordinal), new HashSet<string>(StringComparer.Ordinal));
                inner.loops.Clear();
                inner.Block();
                for (int k = first; k < nodes.Count; k++) nodes[k].Inlined = Node.Chain(callMarker, target, nodes[k]);
            }
            finally
            {
                context.InlineStack.Remove(target);
            }
            return;
        }
        context.MethodUsed(target);
        nodes.Add(new CallNode { Source = name, Unit = method.Unit, Method = target });
    }

    private void Return()
    {
        Token t = cursor.Advance();
        cursor.Expect(";");
        if (isInline) throw new AsmException(t, "'return' is not allowed in inline methods");
        nodes.Add(new ReturnNode { Source = t, Unit = method.Unit, Mnemonic = ReturnMnemonic() });
    }

    private void BreakOrContinue(bool isBreak)
    {
        Token t = cursor.Advance();
        cursor.Expect(";");
        if (loops.Count == 0) throw new AsmException(t, $"'{t.Text}' must be inside a 'loop'");
        var (cont, brk) = loops.Peek();
        nodes.Add(new JumpNode { Source = t, Unit = method.Unit, Target = isBreak ? brk : cont });
    }

    private void If()
    {
        Token ifToken = cursor.Advance();
        cursor.Expect("(");
        Token cond = cursor.Current;
        string skip;
        Expr? zeroPage = null;
        if (cond.Kind == TokenKind.Identifier && Opcodes.IsMnemonic(cond.Text) && Opcodes.Has(cond.Text, Mode.ZeroPageRelative, CpuKind.Wdc65C02S))
        {
            if (!Opcodes.Has(cond.Text, Mode.ZeroPageRelative, context.Cpu))
                throw new AsmException(cond, $"{cond.Text} needs the 65C02S (#define CPU_65C02S)");
            cursor.Advance();
            cursor.Expect(",");
            zeroPage = new ExpressionParser(cursor).Parse();
            CheckZeroPage(zeroPage);
            skip = Opcodes.Invert(cond.Text);
        }
        else if (cond.Kind == TokenKind.Identifier && conditionBranch.TryGetValue(cond.Text, out string? branch))
        {
            cursor.Advance();
            skip = Opcodes.Invert(branch);
        }
        else
        {
            throw new AsmException(cond, $"condition expected (Z, NZ, C, NC, MI, PL, V, NV or BBSn/BBRn, zp), found {cond}");
        }
        cursor.Expect(")");
        int next = NewLabel();
        nodes.Add(new BranchNode { Source = ifToken, Unit = method.Unit, Mnemonic = skip, Target = next, ZeroPage = zeroPage });
        Block();
        if (cursor.Current.IsWord("else"))
        {
            Token elseToken = cursor.Advance();
            int end = NewLabel();
            nodes.Add(new JumpNode { Source = elseToken, Unit = method.Unit, Target = end });
            PlaceLabel(next, elseToken);
            if (cursor.Current.IsWord("if")) If();
            else Block();
            PlaceLabel(end, cursor.Previous);
        }
        else
        {
            PlaceLabel(next, cursor.Previous);
        }
    }

    private void Loop()
    {
        Token t = cursor.Advance();
        int cont = NewLabel();
        int brk = NewLabel();
        PlaceLabel(cont, t);
        loops.Push((cont, brk));
        Block();
        loops.Pop();
        nodes.Add(new JumpNode { Source = cursor.Previous, Unit = method.Unit, Target = cont });
        PlaceLabel(brk, cursor.Previous);
    }

    private void Switch()
    {
        Token switchToken = cursor.Advance();
        cursor.Expect("(");
        Token register = cursor.ExpectIdentifier();
        string compare = register.Text switch
        {
            "A" => "CMP",
            "X" => "CPX",
            "Y" => "CPY",
            _ => throw new AsmException(register, "register A, X or Y expected"),
        };
        cursor.Expect(")");
        cursor.Expect("{");
        int start = nodes.Count;
        int end = NewLabel();
        var seen = new HashSet<long>();
        bool defaultSeen = false;
        // a jump table is possible while every case is one method call
        var tableCases = new Dictionary<long, MethodInfo>();
        MethodInfo? tableDefault = null;
        bool tableCandidate = compare != "CMP" && !context.Defines.Contains("SMALLCODE") && !isInline && ReturnMnemonic() == "RTS";
        while (!cursor.Current.Is("}"))
        {
            Token t = cursor.Current;
            if (defaultSeen) throw new AsmException(t, "'default' must be the last case");
            if (t.IsWord("case"))
            {
                var values = new List<(long value, Token at)>();
                while (cursor.Current.IsWord("case"))
                {
                    Token caseToken = cursor.Advance();
                    Expr e = new ExpressionParser(cursor).Parse();
                    cursor.Expect(":");
                    long v;
                    try { v = e.Evaluate(resolver); }
                    catch (DeferredValueException) { throw new AsmException(e.Start, "'case' needs a constant value"); }
                    if (v < 0 || v > 255) throw new AsmException(e.Start, $"'case' value {v} is not a byte");
                    if (!seen.Add(v)) throw new AsmException(e.Start, $"duplicate 'case' value 0x{v:X2}");
                    values.Add((v, caseToken));
                }
                int match = NewLabel();
                int next = NewLabel();
                foreach (var (value, at) in values)
                {
                    Emit(compare, Mode.Immediate, Number(value, at), at);
                    nodes.Add(new BranchNode { Source = at, Unit = method.Unit, Mnemonic = "BEQ", Target = match });
                }
                nodes.Add(new JumpNode { Source = t, Unit = method.Unit, Target = next });
                PlaceLabel(match, t);
                var single = CaseBlock();
                if (single == null) tableCandidate = false;
                else foreach (var (value, _) in values) tableCases[value] = single;
                nodes.Add(new JumpNode { Source = cursor.Previous, Unit = method.Unit, Target = end });
                PlaceLabel(next, cursor.Previous);
            }
            else if (t.IsWord("default"))
            {
                cursor.Advance();
                cursor.Expect(":");
                tableDefault = CaseBlock();
                defaultSeen = true;
            }
            else
            {
                throw new AsmException(t, $"'case' or 'default' expected, found {t}");
            }
        }
        cursor.Advance();
        PlaceLabel(end, switchToken);

        // 65asm's rule: X or Y, more than 8 cases that each call a method, a default that calls a
        // method, and nothing after the switch (the table's jump is the method's tail call)
        bool last = (cursor.Current.Is("}") && depth == 1) || cursor.Current.IsWord("return");
        if (tableCandidate && tableDefault != null && tableCases.Count > 8 && last)
            EmitJumpTable(start, switchToken, register.Text[0], compare, tableCases, tableDefault);
    }

    /// <summary>Compiles a case block; returns the method if the block is exactly one method call.</summary>
    private MethodInfo? CaseBlock()
    {
        int before = nodes.Count;
        Block();
        return nodes.Count == before + 1 && nodes[before] is CallNode { Tail: false } call ? call.Method : null;
    }

    private void EmitJumpTable(int start, Token at, char register, string compare, Dictionary<long, MethodInfo> cases, MethodInfo fallback)
    {
        nodes.RemoveRange(start, nodes.Count - start);
        int lastCase = (int)cases.Where(kv => kv.Value != fallback).Select(kv => kv.Key).DefaultIfEmpty(0).Max();
        var methods = new List<MethodInfo>();
        for (int i = 0; i <= lastCase; i++) methods.Add(cases.TryGetValue(i, out var m) ? m : fallback);
        int inTable = NewLabel();
        if (lastCase < 0xFF)
        {
            Emit(compare, Mode.Immediate, Number(lastCase + 1, at), at);
        }
        else
        {
            Emit(compare, Mode.Immediate, Number(0xFF, at), at);
            nodes.Add(new BranchNode { Source = at, Unit = method.Unit, Mnemonic = "BEQ", Target = inTable });
        }
        nodes.Add(new BranchNode { Source = at, Unit = method.Unit, Mnemonic = "BCC", Target = inTable });
        nodes.Add(new CallNode { Source = at, Unit = method.Unit, Method = fallback, Tail = true });
        PlaceLabel(inTable, at);
        nodes.Add(new SwitchTableNode { Source = at, Unit = method.Unit, Register = register, Methods = methods });
    }

    private void Instruction()
    {
        Token mn = cursor.Advance();
        string m = mn.Text;
        if (!Opcodes.IsMnemonic(m, context.Cpu))
            throw new AsmException(mn, $"{m} is not available on the {CpuName(context.Cpu)}");
        if (m == "BIT" && context.Defines.Contains("RELEASE") && cursor.Current.IsWord("ZP.EmulatorPCL"))
        {
            cursor.Advance();
            return;
        }
        var cpu = context.Cpu;
        bool hasImplied = Opcodes.Has(m, Mode.Implied, cpu);
        if (Opcodes.Has(m, Mode.Relative, cpu))
        {
            BranchOperand(mn, null);
            return;
        }
        if (Opcodes.Has(m, Mode.ZeroPageRelative, cpu))
        {
            Expr zp = new ExpressionParser(cursor).Parse();
            CheckZeroPage(zp);
            cursor.Expect(",");
            BranchOperand(mn, zp);
            return;
        }
        if (hasImplied)
        {
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = Mode.Implied });
            return;
        }
        if (Opcodes.Has(m, Mode.Accumulator, cpu) && cursor.Current.IsWord("A"))
        {
            cursor.Advance();
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = Mode.Accumulator });
            return;
        }
        if (cursor.Current.Is("#"))
        {
            cursor.Advance();
            if (!Opcodes.Has(m, Mode.Immediate, cpu)) throw new AsmException(mn, $"{m} has no immediate (#) mode");
            RejectSimpleParentheses();
            Expr value = new ExpressionParser(cursor).Parse();
            long? known = TryValue(value);
            if (known is < -128 or > 255) throw new AsmException(value.Start, $"immediate value {known} is not a byte");
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = Mode.Immediate, Operand = value });
            return;
        }
        if (cursor.Current.Is("["))
        {
            cursor.Advance();
            Expr address = new ExpressionParser(cursor).Parse();
            Mode mode;
            if (cursor.Accept("]"))
            {
                if (cursor.Accept(","))
                {
                    Token reg = cursor.ExpectIdentifier();
                    if (reg.Text != "Y") throw new AsmException(reg, "only [zp], Y is possible");
                    mode = Mode.ZeroPageIndirectY;
                }
                else
                {
                    mode = m == "JMP" ? Mode.Indirect : Mode.ZeroPageIndirect;
                }
            }
            else
            {
                cursor.Expect(",");
                Token reg = cursor.ExpectIdentifier();
                if (reg.Text != "X") throw new AsmException(reg, "only [zp, X] is possible");
                cursor.Expect("]");
                mode = m == "JMP" ? Mode.IndirectX : Mode.ZeroPageIndirectX;
            }
            if (!Opcodes.Has(m, mode, cpu)) throw new AsmException(mn, $"{m} has no {Describe(mode)} mode on the {CpuName(cpu)}");
            if (mode is Mode.ZeroPageIndirect or Mode.ZeroPageIndirectX or Mode.ZeroPageIndirectY) CheckZeroPage(address);
            else TryValue(address); // marks data and methods it names as used
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = mode, Operand = address });
            return;
        }
        if (OperandFollows())
        {
            Token first = cursor.Current;
            if (m == "JMP" && first.Kind == TokenKind.Identifier && !first.Text.Contains('.') && !IsKnownName(first))
            {
                cursor.Advance();
                nodes.Add(new JumpNode { Source = mn, Unit = method.Unit, Target = LabelId(first.Text), Long = true });
                return;
            }
            RejectSimpleParentheses();
            Expr address = new ExpressionParser(cursor).Parse();
            char index = ' ';
            if (cursor.Accept(","))
            {
                Token reg = cursor.ExpectIdentifier();
                if (reg.Text is not ("X" or "Y")) throw new AsmException(reg, "index register X or Y expected");
                index = reg.Text[0];
            }
            Mode zpMode = index switch { 'X' => Mode.ZeroPageX, 'Y' => Mode.ZeroPageY, _ => Mode.ZeroPage };
            Mode absMode = index switch { 'X' => Mode.AbsoluteX, 'Y' => Mode.AbsoluteY, _ => Mode.Absolute };
            long? known = TryValue(address);
            Mode chosen;
            if (known is >= 0 and <= 0xFF && Opcodes.Has(m, zpMode, cpu)) chosen = zpMode;
            else if (Opcodes.Has(m, absMode, cpu)) chosen = absMode;
            else if (Opcodes.Has(m, zpMode, cpu))
                throw new AsmException(address.Start, $"{m} {Describe(zpMode)} needs a zero page address (0x00-0xFF)");
            else throw new AsmException(mn, $"{m} has no {Describe(absMode)} mode on the {CpuName(cpu)}");
            if (known is < 0 or > 0xFFFF) throw new AsmException(address.Start, $"address {known} is out of range");
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = chosen, Operand = address });
            return;
        }
        if (Opcodes.Has(m, Mode.Accumulator, cpu))
        {
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = Mode.Accumulator });
            return;
        }
        throw new AsmException(mn, $"{m} needs an operand");
    }

    /// <summary>65asm rejects an operand that is one value in parentheses: it looks like 6502 indirection.</summary>
    private void RejectSimpleParentheses()
    {
        if (cursor.Current.Is("(") && cursor.Peek(2).Is(")"))
            throw new AsmException(cursor.Current, "simple (nn) considered dangerous, did you mean [..]?");
    }

    private void BranchOperand(Token mn, Expr? zeroPage)
    {
        string m = mn.Text;
        Token t = cursor.Current;
        if (t.Is("+") || t.Is("-") || t.Kind == TokenKind.Integer)
        {
            bool negative = false;
            if (t.Is("+") || t.Is("-"))
            {
                negative = t.Is("-");
                cursor.Advance();
            }
            Token number = cursor.Current;
            if (number.Kind != TokenKind.Integer) throw new AsmException(number, "branch offset (-128..127) or label expected");
            cursor.Advance();
            long offset = negative ? -number.Value : number.Value;
            if (offset is < -128 or > 127) throw new AsmException(number, "branch offset must be -128..127");
            Mode mode = zeroPage == null ? Mode.Relative : Mode.ZeroPageRelative;
            nodes.Add(new InstructionNode { Source = mn, Unit = method.Unit, Mnemonic = m, Mode = mode, Operand = zeroPage, RawOffset = (int)offset });
            return;
        }
        if (t.Kind == TokenKind.Identifier)
        {
            cursor.Advance();
            int target = LabelId(t.Text);
            if (isInline) throw new AsmException(t, "labels are not allowed in inline methods");
            if (m == "BRA") nodes.Add(new JumpNode { Source = mn, Unit = method.Unit, Target = target });
            else nodes.Add(new BranchNode { Source = mn, Unit = method.Unit, Mnemonic = m, Target = target, ZeroPage = zeroPage });
            return;
        }
        throw new AsmException(t, "branch offset or label expected");
    }

    private bool OperandFollows()
    {
        Token t = cursor.Current;
        if (t.Kind is TokenKind.Integer or TokenKind.Char) return true;
        if (t.Is("(") || t.Is("-") || t.Is("~")) return true;
        if (t.Kind != TokenKind.Identifier) return false;
        if (keywords.Contains(t.Text)) return false;
        if ((cursor.Next.Is("(") && cursor.Peek(2).Is(")")) || cursor.Next.Is(":")) return false;
        if (Opcodes.IsMnemonic(t.Text) && !IsKnownName(t)) return false;
        return true;
    }

    private bool IsKnownName(Token t)
    {
        return resolver.Exists(t.Text);
    }

    private long? TryValue(Expr e)
    {
        try
        {
            return e.Evaluate(resolver);
        }
        catch (DeferredValueException)
        {
            return null;
        }
    }

    private void CheckZeroPage(Expr e)
    {
        long? v = TryValue(e);
        if (v == null) throw new AsmException(e.Start, "a zero page address must be a constant");
        if (v is < 0 or > 0xFF) throw new AsmException(e.Start, $"0x{v:X4} is not a zero page address");
    }

    internal static string CpuName(CpuKind cpu) => cpu switch
    {
        CpuKind.Nmos6502 => "6502 (no CPU_65C02 or CPU_65C02S defined)",
        CpuKind.Cmos65C02 => "65C02 (CPU_65C02)",
        _ => "65C02S",
    };

    private static string Describe(Mode mode) => mode switch
    {
        Mode.ZeroPage => "zero page",
        Mode.ZeroPageX => "zp, X",
        Mode.ZeroPageY => "zp, Y",
        Mode.Absolute => "absolute",
        Mode.AbsoluteX => "abs, X",
        Mode.AbsoluteY => "abs, Y",
        Mode.ZeroPageIndirect => "[zp]",
        Mode.ZeroPageIndirectX => "[zp, X]",
        Mode.ZeroPageIndirectY => "[zp], Y",
        Mode.Indirect => "[abs]",
        Mode.IndirectX => "[abs, X]",
        _ => mode.ToString(),
    };
}

/// <summary>State shared while compiling all methods.</summary>
internal sealed class CompileContext
{
    public required Model Model { get; init; }
    /// <summary>The instructions the source may use; after <see cref="Packer.Pack"/> those the code does.</summary>
    public required CpuKind Cpu { get; set; }

    /// <summary><c>CPU_6502</c>: the 65C02's instructions in the source are written as the 6502's (<see cref="Spelled"/>).</summary>
    public bool SpellFor6502 { get; init; }

    public required HashSet<string> Defines { get; init; }
    public required bool IsApplet { get; init; }

    /// <summary>An applet's origin, when it is not <see cref="Assembler.AppletOrigin"/> (an embedded program).</summary>
    public int? Origin { get; init; }
    public int NextLabelId { get; set; }
    public List<MethodInfo> InlineStack { get; } = new();

    /// <summary>Methods to compile, in the order they were first used.</summary>
    public List<MethodInfo> Used { get; } = new();

    /// <summary>Data constants in the order they were first used.</summary>
    public List<ConstInfo> DataUsedList { get; } = new();

    private readonly HashSet<MethodInfo> usedSet = new();
    private readonly HashSet<ConstInfo> dataSet = new();

    /// <summary>Methods whose address is used other than by a call (data, operands): they must stay.</summary>
    public HashSet<MethodInfo> AddressTaken { get; } = new();

    /// <summary>Data addresses once laid out.</summary>
    public Dictionary<ConstInfo, int> DataAddresses { get; } = new();

    /// <summary>The strings that are part of another: that, and where in it (<see cref="SharedData"/>).</summary>
    public Dictionary<ConstInfo, (ConstInfo Data, int At)> Inside { get; } = new();

    /// <summary>The address after the strings and tables, when they are placed first, after a JMP to the program (<see cref="SharedData"/>).</summary>
    public int? DataEnd { get; set; }

    /// <summary>
    /// A program assembled `at` an exporting program's symbols (Docs/Assembler.md, overlays): the
    /// methods and data that program has, by <c>Unit_Name</c>, and their addresses. They are not
    /// assembled again: a use of one is its address there.
    /// </summary>
    public Dictionary<string, int> Resident { get; } = new(StringComparer.Ordinal);

    public void MethodUsed(MethodInfo m)
    {
        if (m.IsInline) return;
        if (!usedSet.Add(m)) return;
        if (Resident.TryGetValue(m.FullName.Replace('.', '_'), out int at)) { m.Address = at; return; }
        Used.Add(m);
    }

    /// <summary>Drops the methods not in <paramref name="keep"/> (keeping the order of the rest).</summary>
    public void KeepOnly(HashSet<MethodInfo> keep)
    {
        Used.RemoveAll(m => !keep.Contains(m));
        usedSet.RemoveWhere(m => !keep.Contains(m));
    }

    public void DataUsed(ConstInfo c)
    {
        if (!dataSet.Add(c)) return;
        if (Resident.TryGetValue(c.FullName.Replace('.', '_'), out int at)) { DataAddresses[c] = at; return; }
        DataUsedList.Add(c);
    }

    /// <summary>UnitImage: called with each constant or enum member whose value is taken (<see cref="NameResolver.ValueFrom"/>).</summary>
    public Action<object>? ValueFrom { get; set; }

    /// <summary>UnitImage: called with each inline method whose code is copied in.</summary>
    public Action<MethodInfo>? Inlined { get; set; }

    public NameResolver ResolverFor(UnitInfo unit) => new(Model, unit)
    {
        ValueFrom = ValueFrom,
        MethodUsed = m => { if (!m.IsInline) AddressTaken.Add(m); MethodUsed(m); },
        DataUsed = DataUsed,
        DataAddress = c => DataAddresses.TryGetValue(c, out int a) ? a : null,
    };
}

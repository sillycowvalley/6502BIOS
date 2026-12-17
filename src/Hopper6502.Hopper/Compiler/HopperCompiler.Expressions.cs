namespace Hopper6502.Hopper.Compiler;

// Expressions: their types (Infer), their constant values (Fold) and their code (Emit).
public sealed partial class HopperCompiler
{
    private sealed record Variable(string Name, HType Type, string Slot, bool IsRef, bool IsParam)
    {
        /// <summary>The debugger's: the lines it is live on, From up to (not with) To.</summary>
        public int From { get; init; }
        public int To { get; init; } = int.MaxValue;

        /// <summary>A pair (foreach over a dictionary): the hidden local holding the dictionary; <see cref="Slot"/> is the index's.</summary>
        public Variable? Collection { get; init; }
    }

    /// <summary>What a name or a member names.</summary>
    private abstract record Named;

    private sealed record VariableNamed(Variable Variable) : Named;

    private sealed record GlobalNamed(GlobalInfo Global) : Named;

    private sealed record PropertyNamed(MethodInfo Method, Expr? Receiver) : Named;

    /// <summary>A record's member, read from the record the receiver gives.</summary>
    private sealed record RecordMemberNamed(Expr Receiver, RecordMember Member) : Named;

    /// <summary>A string's Length (SLEN) or an array's Count (ACNT).</summary>
    private sealed record BuiltinNamed(OpCode Op, Expr Receiver) : Named;

    /// <summary>A dictionary's Count: its keys' list's.</summary>
    private sealed record DictionaryCountNamed(Expr Receiver) : Named;

    /// <summary>A pair's key or value: the dictionary's entry at the loop's index.</summary>
    private sealed record PairMemberNamed(Variable Pair, bool IsKey) : Named;

    private UnitInfo currentUnit = null!;

    // the method's hidden word local an object read through a ref parameter passes by
    private Variable? refTemporary;
    private List<Dictionary<string, Variable>> scopes = new();
    private Emitter e = null!;
    private readonly Dictionary<CallExpr, (MethodInfo Method, List<Argument> Args)> calls = new(ReferenceEqualityComparer.Instance);

    // ---- names ----

    private Variable? FindVariable(string name)
    {
        for (int i = scopes.Count - 1; i >= 0; i--)
            if (scopes[i].TryGetValue(name, out var v)) return v;
        return null;
    }

    private static bool IsPublic(string name) => char.IsUpper(name[0]);

    /// <summary>The members of that name: the current unit's, else every unit's public ones.</summary>
    private List<T> Find<T>(string name, Func<UnitInfo, Dictionary<string, T>> table, SourcePlace place)
    {
        if (table(currentUnit).TryGetValue(name, out var mine)) return new List<T> { mine };
        if (!IsPublic(name)) return new List<T>();
        var found = units.Where(u => u != currentUnit && table(u).ContainsKey(name)).ToList();
        if (found.Count > 1) throw Error(place, $"'{name}' is ambiguous: {string.Join(", ", found.Select(u => u.Name + "." + name))}");
        return found.Select(u => table(u)[name]).ToList();
    }

    private bool IsUnitName(string name) =>
        unitsByName.ContainsKey(name) && FindVariable(name) == null && !currentUnit.Globals.ContainsKey(name);

    // (the unit's own constant array comes before another unit's constant of that name)
    private ConstInfo? FindConst(string name, SourcePlace place) =>
        currentUnit.ConstArrays.ContainsKey(name) ? null : Find(name, u => u.Consts, place).FirstOrDefault();

    private List<MethodInfo> FindMethods(string name, SourcePlace place) =>
        Find(name, u => u.Methods, place).FirstOrDefault() ?? new List<MethodInfo>();

    private static bool Visible(UnitInfo owner, string name, UnitInfo from) => owner == from || IsPublic(name);

    private Named ResolveName(NameExpr n)
    {
        var v = FindVariable(n.Name);
        if (v != null) return new VariableNamed(v);
        if (currentUnit.Globals.TryGetValue(n.Name, out var g)) return new GlobalNamed(g);
        var property = FindMethods(n.Name, n.Place).FirstOrDefault(m => m.Decl.IsProperty && m.Params.Count == 0);
        if (property != null) return new PropertyNamed(property, null);
        var constant = Find(n.Name, u => u.ConstArrays, n.Place).FirstOrDefault();
        if (constant != null) return new GlobalNamed(constant);
        throw Error(n.Place, $"'{n.Name}' is not known here");
    }

    private Named ResolveMember(MemberExpr m)
    {
        if (m.Target is NameExpr u && IsUnitName(u.Name))
        {
            var unit = unitsByName[u.Name];
            if (unit.Globals.TryGetValue(m.Name, out var g))
            {
                if (unit != currentUnit) throw Error(m.Place, $"'{u.Name}.{m.Name}' is a global of another unit");
                return new GlobalNamed(g);
            }
            if (unit.ConstArrays.TryGetValue(m.Name, out var constant))
            {
                if (!Visible(unit, m.Name, currentUnit)) throw Error(m.Place, $"'{u.Name}.{m.Name}' is private");
                return new GlobalNamed(constant);
            }
            if (unit.Methods.TryGetValue(m.Name, out var list))
            {
                if (!Visible(unit, m.Name, currentUnit)) throw Error(m.Place, $"'{u.Name}.{m.Name}' is private");
                var property = list.FirstOrDefault(x => x.Decl.IsProperty && x.Params.Count == 0);
                if (property != null) return new PropertyNamed(property, null);
                throw Error(m.Place, $"'{u.Name}.{m.Name}' is a method: call it");
            }
            throw Error(m.Place, $"'{u.Name}' has no member '{m.Name}'");
        }
        var receiver = Infer(m.Target, null);
        if (receiver.Kind == TypeKind.Record)
        {
            var record = RecordOf(receiver);
            if (!MembersOf(record).TryGetValue(m.Name, out var member)) throw Error(m.Place, $"{receiver} has no member '{m.Name}'");
            return new RecordMemberNamed(m.Target, member);
        }
        if (receiver.Kind == TypeKind.String && m.Name == "Length") return new BuiltinNamed(OpCode.SLEN, m.Target);
        if (receiver.Kind is TypeKind.Array or TypeKind.List && m.Name == "Count") return new BuiltinNamed(OpCode.ACNT, m.Target);
        if (receiver.Kind == TypeKind.Dictionary && m.Name == "Count") return new DictionaryCountNamed(m.Target);
        if (receiver.Kind == TypeKind.Pair)
        {
            if (m.Name is not ("key" or "value")) throw Error(m.Place, $"a pair has 'key' and 'value', not '{m.Name}'");
            return new PairMemberNamed(((VariableNamed)ResolveName((NameExpr)m.Target)).Variable, m.Name == "key");
        }
        if (unitsByName.TryGetValue(receiver.UnitName, out var typeUnit) && typeUnit.Methods.TryGetValue(m.Name, out var members))
        {
            var property = members.FirstOrDefault(x => x.Decl.IsProperty && !x.Decl.IsSetter && x.Params.Count == 1 && x.Params[0].Type.SameAs(receiver));
            if (property != null && Visible(typeUnit, m.Name, currentUnit)) return new PropertyNamed(property, m.Target);
        }
        throw Error(m.Place, $"a {receiver} has no property '{m.Name}'");
    }

    /// <summary>The expression is a local or an argument (not a ref) holding one word: its variable.</summary>
    private Variable? PlainLocal(Expr x) =>
        x is NameExpr n && FindVariable(n.Name) is { IsRef: false } v && v.Type.Slots == 1 && !v.Type.IsObject ? v : null;

    /// <summary>The enum or flags type an expression names (<c>Type</c>, <c>Unit.Type</c>), or null.</summary>
    private EnumInfo? TypeNamedBy(Expr x) => x switch
    {
        NameExpr n when FindVariable(n.Name) == null && !currentUnit.Globals.ContainsKey(n.Name) && !unitsByName.ContainsKey(n.Name)
            => FindType(n.Name, currentUnit, n.Place) as EnumInfo,
        MemberExpr { Target: NameExpr u } m when IsUnitName(u.Name) && unitsByName[u.Name].Types.TryGetValue(m.Name, out var t) => t as EnumInfo,
        _ => null,
    };

    /// <summary>A cast written as a call: an enum or flags type applied to one value (§5.2).</summary>
    private EnumInfo? EnumCast(CallExpr c) =>
        c.Args.Count == 1 && !c.Args[0].IsRef && TypeNamedBy(c.Callee) is { } t
        && !(c.Callee is NameExpr n && FindMethods(n.Name, n.Place).Count > 0) ? t : null;

    /// <summary>The method a name denotes where a delegate of type <paramref name="expected"/> is wanted (§6.9), or null.</summary>
    private MethodInfo? MethodForDelegate(Expr x, HType? expected)
    {
        if (expected is not { Kind: TypeKind.Delegate }) return null;
        List<MethodInfo> candidates;
        switch (x)
        {
            case NameExpr n when FindVariable(n.Name) == null && !currentUnit.Globals.ContainsKey(n.Name):
                candidates = FindMethods(n.Name, n.Place);
                break;
            case MemberExpr { Target: NameExpr u } m when IsUnitName(u.Name)
                && unitsByName[u.Name].Methods.TryGetValue(m.Name, out var list) && Visible(unitsByName[u.Name], m.Name, currentUnit):
                candidates = list;
                break;
            default:
                return null;
        }
        var signature = SignatureOf(expected);
        var matches = candidates.Where(m => !m.Decl.IsProperty && m.Result.SameAs(signature.Result) && m.Params.Count == signature.Params!.Count
            && m.Params.Zip(signature.Params).All(z => z.First.IsRef == z.Second.IsRef && z.First.Type.SameAs(z.Second.Type))).ToList();
        if (matches.Count != 1) return null;
        if (matches[0].Decl.IsSystem) throw Error(x.Place, "a runtime service cannot become a delegate");
        return matches[0];
    }

    /// <summary>The delegate type of a callee that is a value (a variable, a member, an element), or null for a method.</summary>
    private HType? DelegateCallee(Expr callee)
    {
        bool isValue = callee switch
        {
            NameExpr n => FindVariable(n.Name) != null || currentUnit.Globals.ContainsKey(n.Name),
            MemberExpr { Target: NameExpr u } when IsUnitName(u.Name) => false,
            MemberExpr m => Infer(m.Target, null).Kind == TypeKind.Record,
            IndexExpr => true,
            _ => false,
        };
        if (!isValue) return null;
        var t = Infer(callee, null);
        return t.Kind == TypeKind.Delegate ? t : throw Error(callee.Place, $"a {t} cannot be called");
    }

    private void EmitDelegateCall(CallExpr c, HType delegateType)
    {
        var signature = SignatureOf(delegateType);
        if (c.Args.Count != signature.Params!.Count) throw Error(c.Place, $"{delegateType} takes {signature.Params.Count} arguments");
        for (int i = 0; i < c.Args.Count; i++)
        {
            var p = signature.Params[i];
            if (p.IsRef != c.Args[i].IsRef) throw Error(c.Args[i].Value.Place, $"argument {i + 1} of {delegateType} must{(p.IsRef ? "" : " not")} be ref");
            if (p.IsRef) EmitReference(c.Args[i].Value, p.Type);
            else EmitAs(c.Args[i].Value, p.Type, $"argument {i + 1} of {delegateType}");
        }
        Emit(c.Callee, null);
        e.Op(OpCode.CALLI);
    }

    // the exact types' ids a variant holds beside its type number: a value type's is its number; an
    // enum's, a flags', a delegate's, a record's, an array's, a list's or a dictionary's, one of its own
    private readonly Dictionary<string, int> boxIds = new(StringComparer.Ordinal);

    /// <summary>The exact type's id a variant holding <paramref name="t"/> carries, which unboxing checks.</summary>
    private int BoxId(HType t)
    {
        if (t.Kind is TypeKind.Enum or TypeKind.Flags or TypeKind.Delegate or TypeKind.Record or TypeKind.Array or TypeKind.List or TypeKind.Dictionary)
        {
            string key = t.Kind == TypeKind.Array ? t.Element + "[]" : t.ToString();
            if (!boxIds.TryGetValue(key, out int id)) boxIds[key] = id = 0x100 + boxIds.Count;
            return id;
        }
        if (t.Kind is TypeKind.Void or TypeKind.Pair or TypeKind.Variant) throw Error(e.Place, $"a {t} is not a variant's value");
        return t.Number;
    }

    /// <summary>The value on top (its type <paramref name="t"/>) boxed into a variant.</summary>
    private void EmitBox(HType t) => e.Op(OpCode.BOX, t.Number + " " + BoxId(t));

    /// <summary>The dictionary a member call is made on (<c>d.Contains(k)</c>), or null.</summary>
    private HType? DictionaryReceiver(MemberExpr m) =>
        m.Target is NameExpr u && IsUnitName(u.Name) ? null : Infer(m.Target, null) is { Kind: TypeKind.Dictionary } d ? d : null;

    /// <summary><c>d.Contains(k)</c> (a bool) or <c>d.Get(k)</c> (the value, as <c>d[k]</c>): its type, and its code when <paramref name="emit"/>.</summary>
    private HType DictionaryQuery(MemberExpr callee, List<Argument> args, HType dictionary, SourcePlace place, bool emit)
    {
        if (callee.Name is "Set" or "Remove" or "Clear") throw Error(place, $"'{callee.Name}' is a method: it has no value");
        if (callee.Name is not ("Contains" or "Get")) throw Error(callee.Place, $"a {dictionary} has no method '{callee.Name}'");
        if (args.Count != 1 || args[0].IsRef) throw Error(place, $"{callee.Name} takes 1 argument");
        if (emit)
        {
            Emit(callee.Target, null);
            EmitAs(args[0].Value, dictionary.Key!, "the key");
            e.Op(callee.Name == "Contains" ? OpCode.DHAS : OpCode.DGET, dictionary.DictionaryKinds);
        }
        return callee.Name == "Contains" ? HType.Bool : dictionary.Element!;
    }

    private static HType TypeOfNamed(Named n) => n switch
    {
        VariableNamed v => v.Variable.Type,
        GlobalNamed g => g.Global.Type,
        PropertyNamed p => p.Method.Result,
        RecordMemberNamed r => r.Member.Type,
        PairMemberNamed p => p.IsKey ? p.Pair.Type.Key! : p.Pair.Type.Element!,
        _ => HType.UInt,
    };

    // ---- calls ----

    private (MethodInfo Method, List<Argument> Args) ResolveCall(CallExpr c)
    {
        if (calls.TryGetValue(c, out var known)) return known;
        List<MethodInfo> candidates;
        var args = c.Args;
        string name;
        switch (c.Callee)
        {
            case NameExpr n:
                if (FindVariable(n.Name) != null) throw Error(n.Place, $"'{n.Name}' is a variable, not a method");
                name = n.Name;
                candidates = FindMethods(n.Name, n.Place);
                break;
            case MemberExpr { Target: NameExpr u } m when IsUnitName(u.Name):
            {
                var unit = unitsByName[u.Name];
                name = u.Name + "." + m.Name;
                if (unit.Methods.TryGetValue(m.Name, out var list) && !Visible(unit, m.Name, currentUnit))
                    throw Error(m.Place, $"'{name}' is private");
                candidates = list ?? new List<MethodInfo>();
                break;
            }
            case MemberExpr m:
            {
                var receiver = Infer(m.Target, null);
                name = receiver + "." + m.Name;
                candidates = unitsByName.TryGetValue(receiver.UnitName, out var unit) && unit.Methods.TryGetValue(m.Name, out var list)
                    && Visible(unit, m.Name, currentUnit) ? list : new List<MethodInfo>();
                args = new List<Argument> { new(m.Target, false) };
                args.AddRange(c.Args);
                break;
            }
            default:
                throw Error(c.Place, "only a method can be called");
        }
        candidates = candidates.Where(m => !m.Decl.IsProperty && m.Params.Count == args.Count
            && m.Params.Zip(args).All(z => z.First.IsRef == z.Second.IsRef)).ToList();
        if (candidates.Count == 0) throw Error(c.Place, $"no '{name}' takes these arguments");
        // a literal takes its parameter's type only when one method is a candidate (§6.1)
        bool single = candidates.Count == 1;
        HType ArgType(Expr a, ParamInfo p) => Infer(a, single ? p.Type : null);
        var exact = candidates.Where(m => m.Params.Zip(args).All(z => z.First.IsRef || ArgType(z.Second.Value, z.First).SameAs(z.First.Type))).ToList();
        var chosen = exact.Count > 0 ? exact
            : candidates.Where(m => m.Params.Zip(args).All(z => z.First.IsRef || HType.Widens(ArgType(z.Second.Value, z.First), z.First.Type))).ToList();
        if (chosen.Count == 0) throw Error(c.Place, $"no '{name}' takes ({string.Join(", ", args.Select(a => Infer(a.Value, null)))})");
        if (chosen.Count > 1) throw Error(c.Place, $"the call of '{name}' is ambiguous");
        var result = (chosen[0], args);
        calls[c] = result;
        return result;
    }

    private void EmitInvoke(MethodInfo method, List<Argument> args, SourcePlace place)
    {
        for (int i = 0; i < args.Count; i++)
        {
            var p = method.Params[i];
            var a = args[i];
            if (p.IsRef) EmitReference(a.Value, p.Type);
            else EmitAs(a.Value, p.Type, $"argument {i + 1} of {method.Decl.Name}");
        }
        EmitCall(method, place);
    }

    /// <summary>A property's set, beside its get (or null).</summary>
    private static MethodInfo? SetterOf(MethodInfo getter) =>
        getter.Unit.Methods[getter.Decl.Name].FirstOrDefault(m => m.Decl.IsSetter);

    /// <summary>The call of the method, its arguments pushed: its VM code for a system one, else CALL (and it is compiled).</summary>
    private void EmitCall(MethodInfo method, SourcePlace place)
    {
        if (method.Decl.IsSystem)
        {
            if (!Library.TryEmit(method.Key, e)) throw Error(place, $"{method.Key} has no VM service yet");
            return;
        }
        e.Op(OpCode.CALL, method.Label);
        if (!method.Queued)
        {
            method.Queued = true;
            toCompile.Enqueue(method);
        }
    }

    private void EmitReference(Expr x, HType type)
    {
        if (x is not NameExpr n) throw Error(x.Place, "a ref argument is a variable");
        var named = ResolveName(n);
        if (!TypeOfNamed(named).SameAs(type)) throw Error(x.Place, $"a ref argument must be a {type}");
        switch (named)
        {
            case VariableNamed { Variable: { IsRef: true } v }: e.Op(OpCode.PUSHL, v.Slot); break;
            case VariableNamed { Variable: var v }: e.Op(OpCode.PUSHLA, v.Slot); break;
            case GlobalNamed g: e.Op(OpCode.PUSHA, g.Global.Label); break;
            default: throw Error(x.Place, "a ref argument is a variable");
        }
    }

    // ---- constants ----

    private Folded ConstValue(ConstInfo c)
    {
        if (c.Value != null) return c.Value;
        if (c.Busy) throw Error(c.Decl.Place, $"the constant '{c.Decl.Name}' depends on itself");
        c.Busy = true;
        var savedUnit = currentUnit;
        var savedScopes = scopes;
        currentUnit = c.Unit;
        scopes = new List<Dictionary<string, Variable>>();
        try
        {
            var type = TypeOf(c.Decl.Type, c.Unit, allowSize: false);
            if (c.Decl.Value is ListLiteral list)
            {
                if (type.Kind != TypeKind.String) throw Error(c.Decl.Value.Place, "a list of values is a constant string's or a constant array's");
                return c.Value = new Folded(HType.String, 0, ListBytes(list), false);
            }
            var f = Fold(c.Decl.Value) ?? throw Error(c.Decl.Value.Place, "a constant's value must be a constant expression");
            if (type.Kind == TypeKind.Float && f.Type.IsNumeric) f = new Folded(HType.Float, FloatBits(f.Value), null, false);
            bool fits = type.IsNumeric ? f.Type.IsNumeric && type.Holds(f.Value) : f.Type.SameAs(type);
            if (!fits) throw Error(c.Decl.Value.Place, $"the value does not fit the constant's type ({type})");
            c.Value = f with { Type = type, IsLiteral = false };
            return c.Value;
        }
        finally
        {
            currentUnit = savedUnit;
            scopes = savedScopes;
            c.Busy = false;
        }
    }

    /// <summary>A list of constant values, each a byte (0-255; a char is its code), as a string of those bytes.</summary>
    private string ListBytes(ListLiteral list)
    {
        var sb = new System.Text.StringBuilder();
        foreach (var item in list.Items)
        {
            var f = Fold(item) ?? throw Error(item.Place, "a constant's value must be a constant expression");
            if (f.Text != null || f.Value is < 0 or > 255) throw Error(item.Place, "each value in the list is a byte (0 to 255)");
            sb.Append((char)f.Value);
        }
        return sb.ToString();
    }

    private static Folded Literal(long value, SourcePlace place)
    {
        if (value is < int.MinValue or > int.MaxValue) throw Error(place, "the constant does not fit a long");
        return new Folded(HType.OfLiteral(value), value, null, true);
    }

    private static Folded Bool(bool value) => new(HType.Bool, value ? 1 : 0, null, false);

    /// <summary>The expression's value when the compiler can work it out, or null.</summary>
    private Folded? Fold(Expr x)
    {
        switch (x)
        {
            case IntLiteral i: return Literal(i.Value, i.Place);
            case FloatLiteral fl: return new Folded(HType.Float, fl.Bits, null, true);
            case CharLiteral c: return new Folded(HType.Char, c.Value, null, false);
            case BoolLiteral b: return Bool(b.Value);
            case StringLiteral s: return new Folded(HType.String, 0, s.Value, false);
            case NameExpr n:
            {
                if (FindVariable(n.Name) != null || currentUnit.Globals.ContainsKey(n.Name)) return null;
                var c = FindConst(n.Name, n.Place);
                return c == null ? null : ConstValue(c);
            }
            case MemberExpr { Target: NameExpr u } m when IsUnitName(u.Name):
            {
                var unit = unitsByName[u.Name];
                if (!unit.Consts.TryGetValue(m.Name, out var c)) return null;
                if (!Visible(unit, m.Name, currentUnit)) throw Error(m.Place, $"'{u.Name}.{m.Name}' is private");
                return ConstValue(c);
            }
            case MemberExpr m when TypeNamedBy(m.Target) is { } e:
            {
                if (!MembersOf(e).TryGetValue(m.Name, out long value)) throw Error(m.Place, $"{e.Decl.Name} has no member '{m.Name}'");
                return new Folded(e.Type, value, null, false);
            }
            case CallExpr c when EnumCast(c) is { } e:
            {
                var f = Fold(c.Args[0].Value);
                if (f == null) return null;
                if (f.Type.SameAs(e.Type)) return f;
                CastCode(f.Type, e.Type, c.Place);
                if (f.Value is < 0 or > 65535) throw Error(c.Place, $"{f.Value} does not fit a {e.Type}");
                return new Folded(e.Type, f.Value, null, false);
            }
            case UnaryExpr { Op: "~" } u when Fold(u.Operand) is { Type.Kind: TypeKind.Flags } flags:
                return flags with { Value = ~flags.Value & 0xFFFF };
            case UnaryExpr u:
            {
                var f = Fold(u.Operand);
                if (f == null) return null;
                switch (u.Op)
                {
                    case "-" when f.Type.Kind == TypeKind.Float: return f with { Value = f.Value ^ 0x80000000L };
                    case "+" when f.Type.Kind == TypeKind.Float: return f;
                    case "-" when f.Type.IsNumeric: return Literal(-f.Value, u.Place);
                    case "+" when f.Type.IsNumeric: return f;
                    case "!" when f.Type.Kind == TypeKind.Bool: return Bool(f.Value == 0);
                    case "~" when f.Type.IsNumeric:
                    {
                        var t = f.IsLiteral ? HType.Int : f.Type;
                        long v = t.Kind switch
                        {
                            TypeKind.Byte => ~f.Value & 0xFF,
                            TypeKind.UInt => ~f.Value & 0xFFFF,
                            _ => ~f.Value,
                        };
                        return f.IsLiteral ? Literal(v, u.Place) : f with { Value = v };
                    }
                }
                return null;
            }
            case CastExpr c:
            {
                var f = Fold(c.Value);
                return f == null ? null : CastConstant(c, f);
            }
            case TypeValueExpr tv:
                return new Folded(HType.TypeT, HType.Numbers[tv.Type], null, false);
            case TypeofExpr { Value: NameExpr or MemberExpr or IntLiteral or FloatLiteral or CharLiteral or StringLiteral or BoolLiteral } to
                when Infer(to.Value, null) is { Kind: not TypeKind.Variant } known:
                return new Folded(HType.TypeT, known.Number, null, false);
            case BinaryExpr b:
            {
                var l = Fold(b.Left);
                if (l == null) return null;
                var r = Fold(b.Right);
                return r == null ? null : FoldBinary(b, l, r);
            }
        }
        return null;
    }

    private static Folded CastConstant(CastExpr c, Folded f)
    {
        var to = Simple(c.Type) ?? throw Error(c.Place, $"the type '{c.Type}' is not supported yet");
        if (to.Kind == TypeKind.Type)
        {
            if (f.Type.Kind == TypeKind.Type) return f;
            if (f.Type.Kind != TypeKind.Byte || f.Value > 0x19) throw Error(c.Place, $"a {f.Type} {f.Value} does not cast to type");
            return new Folded(HType.TypeT, f.Value, null, false);
        }
        if (f.Type.Kind == TypeKind.Type)
        {
            if (to.Kind is not (TypeKind.Byte or TypeKind.UInt)) throw Error(c.Place, $"a type does not cast to {to}");
            return new Folded(to, f.Value, null, false);
        }
        if (to.Kind == TypeKind.Variant) throw Error(c.Place, "a constant goes into a variant without a cast");
        if (to.Kind == TypeKind.String) throw Error(c.Place, "nothing casts to string: use ToString()");
        if (f.Type.Kind == TypeKind.String) throw Error(c.Place, $"a string does not cast to {to}");
        if (to.Kind == TypeKind.Float)
        {
            if (f.Type.Kind == TypeKind.Float) return f;
            if (!f.Type.IsNumeric) throw Error(c.Place, $"a {f.Type} does not cast to float");
            return new Folded(HType.Float, FloatBits((float)f.Value), null, false);
        }
        if (f.Type.Kind == TypeKind.Float)
        {
            if (to.Kind is not (TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long)) throw Error(c.Place, $"a float does not cast to {to}");
            float x = FloatOf(f.Value);
            if (float.IsNaN(x) || x <= -2147483649f || x >= 2147483648f) throw Error(c.Place, $"{x} does not fit a {to}");
            long whole = (long)Math.Truncate(x);
            if (!to.Holds(whole)) throw Error(c.Place, $"{whole} does not fit a {to}");
            return new Folded(to, whole, null, false);
        }
        if (to.Kind == TypeKind.Bool)
        {
            if (f.Type.Kind != TypeKind.Bool) throw Error(c.Place, $"a {f.Type} does not cast to bool");
            return f;
        }
        if (f.Type.Kind == TypeKind.Bool && to.Kind == TypeKind.Long) throw Error(c.Place, "a bool does not cast to long");
        if (f.Type.Kind == TypeKind.Char && to.Kind == TypeKind.Long) throw Error(c.Place, "a char does not cast to long");
        if (f.Type.Kind == TypeKind.Long && to.Kind is TypeKind.Byte or TypeKind.Char)
            throw Error(c.Place, $"a long does not cast to {to}");
        if (!to.Holds(f.Value)) throw Error(c.Place, $"{f.Value} does not fit a {to}");
        return new Folded(to, f.Value, null, false);
    }

    // a folded float's bits; a NaN as the VM's float part makes one (System/Float.asm's 0x7FC00000),
    // not .NET's (0xFFC00000 for 0 / 0), so a folded constant is what the board would compute
    private static long FloatBits(float x) => float.IsNaN(x) ? 0x7FC00000 : (uint)BitConverter.SingleToInt32Bits(x);

    private static float FloatOf(long bits) => BitConverter.Int32BitsToSingle((int)(uint)bits);

    /// <summary>A number constant as a float.</summary>
    private static float AsFloat(Folded f) => f.Type.Kind == TypeKind.Float ? FloatOf(f.Value) : f.Value;

    private static Folded? FoldBinary(BinaryExpr b, Folded l, Folded r)
    {
        var lk = l.Type.Kind;
        var rk = r.Type.Kind;
        if ((lk == TypeKind.Float || rk == TypeKind.Float) && l.Type.IsNumber && r.Type.IsNumber)
        {
            // IEEE single, as the float part computes it (round to nearest, ties to even)
            float a = AsFloat(l), c = AsFloat(r);
            Folded Float(float x) => new(HType.Float, FloatBits(x), null, false);
            return b.Op switch
            {
                "+" => Float(a + c),
                "-" => Float(a - c),
                "*" => Float(a * c),
                "/" => Float(a / c),
                "==" => Bool(a == c),
                "!=" => Bool(a != c),
                "<" => Bool(a < c),
                "<=" => Bool(a <= c),
                ">" => Bool(a > c),
                ">=" => Bool(a >= c),
                _ => null,
            };
        }
        if (l.Type.IsNumeric && r.Type.IsNumeric)
        {
            long a = l.Value, c = r.Value;
            switch (b.Op)
            {
                case "+": return Literal(a + c, b.Place);
                case "-": return Literal(a - c, b.Place);
                case "*": return Literal(a * c, b.Place);
                case "/":
                    if (c == 0) throw Error(b.Place, "a division by zero");
                    return Literal(a / c, b.Place);
                case "%":
                    if (c == 0) throw Error(b.Place, "a division by zero");
                    return Literal(a % c, b.Place);
                case "&": return Literal(a & c, b.Place);
                case "|": return Literal(a | c, b.Place);
                case "^": return Literal(a ^ c, b.Place);
                case "<<":
                case ">>":
                {
                    if (lk == TypeKind.Long ? c is < 0 or > 31 : c is < 0 or > 15)
                        throw Error(b.Place, $"a shift's count is 0 to {(lk == TypeKind.Long ? 31 : 15)}");
                    long mask = lk == TypeKind.Long ? 0xFFFFFFFFL : 0xFFFF;
                    long v = b.Op == "<<" ? (a << (int)c) & mask : (a & mask) >> (int)c;
                    if (lk == TypeKind.Long) v = (int)v;
                    else if (lk == TypeKind.Int && !l.IsLiteral) v = (short)v;
                    return Literal(v, b.Place);
                }
                case "==": return Bool(a == c);
                case "!=": return Bool(a != c);
                case "<": return Bool(a < c);
                case "<=": return Bool(a <= c);
                case ">": return Bool(a > c);
                case ">=": return Bool(a >= c);
            }
            return null;
        }
        if (l.Type.IsEnum && l.Type.SameAs(r.Type))
        {
            return b.Op switch
            {
                "==" => Bool(l.Value == r.Value),
                "!=" => Bool(l.Value != r.Value),
                "&" when lk == TypeKind.Flags => l with { Value = l.Value & r.Value },
                "|" when lk == TypeKind.Flags => l with { Value = l.Value | r.Value },
                "^" when lk == TypeKind.Flags => l with { Value = l.Value ^ r.Value },
                _ => null,
            };
        }
        if (lk == TypeKind.Bool && rk == TypeKind.Bool)
        {
            return b.Op switch
            {
                "&&" => Bool(l.Value != 0 && r.Value != 0),
                "||" => Bool(l.Value != 0 || r.Value != 0),
                "==" => Bool(l.Value == r.Value),
                "!=" => Bool(l.Value != r.Value),
                _ => null,
            };
        }
        if (lk == TypeKind.Char && rk == TypeKind.Char && b.Op != "+")
        {
            return b.Op switch
            {
                "==" => Bool(l.Value == r.Value),
                "!=" => Bool(l.Value != r.Value),
                "<" => Bool(l.Value < r.Value),
                "<=" => Bool(l.Value <= r.Value),
                ">" => Bool(l.Value > r.Value),
                ">=" => Bool(l.Value >= r.Value),
                _ => null,
            };
        }
        if (lk is TypeKind.String or TypeKind.Char && rk is TypeKind.String or TypeKind.Char)
        {
            string Text(Folded f) => f.Type.Kind == TypeKind.Char ? ((char)f.Value).ToString() : f.Text!;
            return b.Op switch
            {
                "+" => new Folded(HType.String, 0, Text(l) + Text(r), false),
                "==" when lk == rk => Bool(Text(l) == Text(r)),
                "!=" when lk == rk => Bool(Text(l) != Text(r)),
                _ => null,
            };
        }
        return null;
    }

    /// <summary>A constant's type where <paramref name="expected"/> is wanted (§6.1, §4.2).</summary>
    private static HType TypeOfConstant(Folded f, HType? expected)
    {
        if (f.Type.IsNumeric && expected?.Kind == TypeKind.Float) return HType.Float;
        if (!f.Type.IsNumeric) return f.Type;
        if (expected is { IsNumeric: true } && expected.Holds(f.Value) && (f.IsLiteral || f.Type.Kind != TypeKind.Long))
            return expected;
        return f.IsLiteral ? HType.OfLiteral(f.Value) : f.Type;
    }

    // ---- types ----

    private static bool IsComparison(string op) => op is "==" or "!=" or "<" or "<=" or ">" or ">=";

    private static bool IsArithmetic(string op) => op is "+" or "-" or "*" or "/" or "%";

    private (HType Left, HType Right) OperandTypes(Expr l, Expr r, HType? expected)
    {
        var fl = Fold(l);
        var fr = Fold(r);
        if (fl != null && fr == null)
        {
            var rt = Infer(r, expected);
            return (TypeOfConstant(fl, rt.IsNumber ? rt : expected), rt);
        }
        if (fr != null && fl == null)
        {
            var lt = Infer(l, expected);
            return (lt, TypeOfConstant(fr, lt.IsNumber ? lt : expected));
        }
        return (Infer(l, expected), Infer(r, expected));
    }

    /// <summary>A binary expression's operand types, the type it works in, and its result's type.</summary>
    private (HType Left, HType Right, HType Work, HType Result) Binary(BinaryExpr b, HType? expected)
    {
        string op = b.Op;
        var operandExpected = (IsArithmetic(op) || op is "&" or "|" or "^") && expected is { IsNumber: true } ? expected : null;
        var (lt, rt) = OperandTypes(b.Left, b.Right, operandExpected);
        // a long's shift count is not a long: a constant count takes its own type
        if (op is "<<" or ">>" && lt.Kind == TypeKind.Long && Fold(b.Right) is { } count) rt = TypeOfConstant(count, null);
        string Message() => $"'{op}' is not defined on {lt} and {rt}";
        if ((lt.Kind == TypeKind.Float || rt.Kind == TypeKind.Float) && lt.IsNumber && rt.IsNumber)
        {
            if (op is "+" or "-" or "*" or "/") return (lt, rt, HType.Float, HType.Float);
            if (IsComparison(op)) return (lt, rt, HType.Float, HType.Bool);
            throw Error(b.Place, Message());
        }
        if (op is "&&" or "||")
        {
            if (lt.Kind != TypeKind.Bool || rt.Kind != TypeKind.Bool) throw Error(b.Place, Message());
            return (lt, rt, HType.Bool, HType.Bool);
        }
        if (op == "+" && lt.Kind is TypeKind.String or TypeKind.Char && rt.Kind is TypeKind.String or TypeKind.Char)
            return (lt, rt, HType.String, HType.String);
        if (IsArithmetic(op))
        {
            var mt = HType.Meet(lt, rt) ?? throw Error(b.Place, Message());
            return (lt, rt, mt, mt);
        }
        if (lt.IsEnum || rt.IsEnum)
        {
            if (!lt.SameAs(rt)) throw Error(b.Place, Message());
            if (op is "==" or "!=") return (lt, rt, lt, HType.Bool);
            if (op is "&" or "|" or "^" && lt.Kind == TypeKind.Flags) return (lt, rt, lt, lt);
            throw Error(b.Place, Message());
        }
        if (op is "&" or "|" or "^")
        {
            var mt = lt.Kind == TypeKind.Byte && rt.Kind == TypeKind.Byte ? HType.Byte : HType.Meet(lt, rt) ?? throw Error(b.Place, Message());
            return (lt, rt, mt, mt);
        }
        if (op is "<<" or ">>")
        {
            if (lt.Kind is not (TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long) || rt.Kind is not (TypeKind.Byte or TypeKind.UInt or TypeKind.Int))
                throw Error(b.Place, Message());
            var result = lt.Kind == TypeKind.Byte ? HType.UInt : lt;
            return (lt, rt, result, result);
        }
        if (IsComparison(op))
        {
            if (lt.IsNumeric && rt.IsNumeric) return (lt, rt, HType.Meet(lt, rt)!, HType.Bool);
            bool equality = op is "==" or "!=";
            if (lt.Kind == rt.Kind && lt.Kind == TypeKind.Char) return (lt, rt, lt, HType.Bool);
            if (lt.Kind == rt.Kind && lt.Kind == TypeKind.Bool && equality) return (lt, rt, lt, HType.Bool);
            if (lt.Kind == TypeKind.Delegate && lt.SameAs(rt) && equality) return (lt, rt, lt, HType.Bool);
            if (lt.Kind == rt.Kind && lt.Kind == TypeKind.Type && equality) return (lt, rt, lt, HType.Bool);
            if (lt.Kind == rt.Kind && lt.Kind == TypeKind.String) return (lt, rt, lt, HType.Bool);
            throw Error(b.Place, Message());
        }
        throw Error(b.Place, $"'{op}' is not an operator");
    }

    /// <summary>The expression's type where <paramref name="expected"/> is wanted.</summary>
    private HType Infer(Expr x, HType? expected)
    {
        var f = Fold(x);
        if (f != null) return TypeOfConstant(f, expected);
        if (MethodForDelegate(x, expected) != null) return expected!;
        switch (x)
        {
            case CallExpr c when DelegateCallee(c.Callee) is { } d:
                return SignatureOf(d).Result;
            case NameExpr n: return TypeOfNamed(ResolveName(n));
            case MemberExpr m: return TypeOfNamed(ResolveMember(m));
            case CallExpr c when EnumCast(c) is { } e:
                CastCode(Infer(c.Args[0].Value, null), e.Type, c.Place);
                return e.Type;
            case CallExpr { Callee: MemberExpr dm } c when DictionaryReceiver(dm) is { } dictionary:
                return DictionaryQuery(dm, c.Args, dictionary, c.Place, emit: false);
            case CallExpr c: return ResolveCall(c).Method.Result;
            case CastExpr c:
            {
                var to = Simple(c.Type) ?? throw Error(c.Place, $"the type '{c.Type}' is not supported yet");
                CastCode(Infer(c.Value, null), to, c.Place);
                return to;
            }
            case TypeofExpr to:
                Infer(to.Value, null);
                return HType.TypeT;
            case IndexExpr ix:
            {
                var t = Infer(ix.Target, null);
                return t.Kind switch
                {
                    TypeKind.String => HType.Char,
                    TypeKind.Array or TypeKind.List or TypeKind.Dictionary => t.Element!,
                    _ => throw Error(ix.Place, $"a {t} cannot be indexed"),
                };
            }
            case UnaryExpr u:
            {
                var t = Infer(u.Operand, null);
                switch (u.Op)
                {
                    case "-" when t.IsNumeric: return t.Kind switch { TypeKind.Byte => HType.Int, TypeKind.UInt => HType.Long, _ => t };
                    case "+" when t.IsNumber: return t;
                    case "-" when t.Kind == TypeKind.Float: return t;
                    case "!" when t.Kind == TypeKind.Bool: return t;
                    case "~" when t.Kind is TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long or TypeKind.Flags: return t;
                }
                throw Error(u.Place, $"'{u.Op}' is not defined on {t}");
            }
            case BinaryExpr b: return Binary(b, expected).Result;
            case ConditionalExpr c:
            {
                if (Infer(c.Condition, HType.Bool).Kind != TypeKind.Bool) throw Error(c.Condition.Place, "a condition is a bool");
                var a = Infer(c.WhenTrue, expected);
                var b = Infer(c.WhenFalse, expected);
                if (HType.Widens(a, b)) return b;
                if (HType.Widens(b, a)) return a;
                throw Error(c.Place, $"the branches' types differ: {a} and {b}");
            }
        }
        throw Error(x.Place, "an expression expected");
    }

    // ---- code ----

    private void PushWord(long value)
    {
        int w = (int)(value & 0xFFFF);
        if (w == 0) e.Op(OpCode.PUSHI0);
        else if (w == 1) e.Op(OpCode.PUSHI1);
        else if (w <= 255) e.Op(OpCode.PUSHIB, w);
        else e.Op(OpCode.PUSHI, w);
    }

    private void EmitConstant(Folded f, HType t)
    {
        switch (t.Kind)
        {
            case TypeKind.Long:
                PushWord(f.Value >> 16);
                PushWord(f.Value);
                break;
            case TypeKind.Float:
            {
                long bits = f.Type.Kind == TypeKind.Float ? f.Value : FloatBits(f.Value);
                PushWord(bits >> 16);
                PushWord(bits);
                break;
            }
            case TypeKind.String:
                e.Op(OpCode.PUSHC, StringLabel(f.Text!));
                break;
            default:
                PushWord(f.Value);
                break;
        }
    }

    /// <summary>Emits the expression as <paramref name="target"/>, widening it (§5.1), or fails with what it is for.</summary>
    private void EmitAs(Expr x, HType target, string what)
    {
        var t = Infer(x, target);
        if (t.Kind == TypeKind.Void) throw Error(x.Place, $"{what}: a method has no value");
        if (!HType.Widens(t, target)) throw Error(x.Place, $"{what}: a {t} does not convert to {target}");
        Emit(x, target);
        Widen(t, target);
    }

    private void Widen(HType from, HType to)
    {
        if (to.Kind == TypeKind.Variant && from.Kind != TypeKind.Variant)
        {
            EmitBox(from);
            return;
        }
        if (from.Kind == TypeKind.Variant && to.Kind != TypeKind.Variant)
        {
            e.Op(OpCode.UNBOX, BoxId(to));
            return;
        }
        if (to.Kind == TypeKind.Float)
        {
            if (from.Kind == TypeKind.Float) return;
            if (from.Kind != TypeKind.Long) e.Op(from.Kind == TypeKind.Int ? OpCode.WIDEN : OpCode.WIDENU);
            e.Op(OpCode.FFROML);
            return;
        }
        if (to.Kind != TypeKind.Long || from.Kind == TypeKind.Long) return;
        e.Op(from.Kind == TypeKind.Int ? OpCode.WIDEN : OpCode.WIDENU);
    }

    /// <summary>A cast to or from float (§5.2): a number to float; a float toward zero to an integer type, checked.</summary>
    private void EmitFloatCast(HType from, HType to)
    {
        if (to.Kind == TypeKind.Float)
        {
            Widen(from, to);
            return;
        }
        if (from.Kind != TypeKind.Float) return;
        e.Op(OpCode.FTOL);
        switch (to.Kind)
        {
            case TypeKind.Int: e.Op(OpCode.NARROWI); break;
            case TypeKind.UInt: e.Op(OpCode.NARROWU); break;
            case TypeKind.Byte:
                e.Op(OpCode.NARROWU);
                e.Op(OpCode.CNVB);
                break;
        }
    }

    private void Load(Named named)
    {
        switch (named)
        {
            case VariableNamed { Variable: { Type.Kind: TypeKind.Pair } }:
                throw Error(e.Place, "a pair is read as its key and its value: p.key, p.value");
            case VariableNamed { Variable: { IsRef: true, Type.IsObject: true } v }:
            {
                // through the reference, then the stack made one more holder: by way of a hidden word local
                refTemporary ??= NewLocal(" ref" + nextSlot, HType.UInt, e.Place);
                e.Op(OpCode.PUSHRL, v.Slot);
                e.Op(OpCode.STL, refTemporary.Slot);
                e.Op(OpCode.PUSHLR, refTemporary.Slot);
                break;
            }
            case VariableNamed { Variable: var v }:
                if (v.IsRef) e.Op(v.Type.Slots == 2 ? OpCode.PUSHRLL : OpCode.PUSHRL, v.Slot);
                else if (v.Type.IsObject) e.Op(OpCode.PUSHLR, v.Slot);
                else e.Op(v.Type.Slots == 2 ? OpCode.PUSHLL : OpCode.PUSHL, v.Slot);
                break;
            case GlobalNamed { Global: var g }:
                e.Op(g.Type.IsObject ? OpCode.PUSHGR : g.Type.Slots == 2 ? OpCode.PUSHGL : OpCode.PUSHG, g.Label);
                break;
            case PropertyNamed p:
                EmitInvoke(p.Method, p.Receiver == null ? new List<Argument>() : new List<Argument> { new(p.Receiver, false) },
                    p.Receiver?.Place ?? p.Method.Decl.Place);
                break;
            case BuiltinNamed b:
                Emit(b.Receiver, null);
                e.Op(b.Op);
                break;
            case RecordMemberNamed r:
                Emit(r.Receiver, null);
                e.Op(OpCode.RGET, r.Member.Slot);
                break;
            case DictionaryCountNamed d:
                Emit(d.Receiver, null);
                e.Op(OpCode.RGET, "0");
                e.Op(OpCode.ACNT);
                break;
            case PairMemberNamed p:
                e.Op(OpCode.PUSHLR, p.Pair.Collection!.Slot);
                e.Op(OpCode.RGET, p.IsKey ? "0" : "1");
                e.Op(OpCode.PUSHL, p.Pair.Slot);
                e.Op(OpCode.LGET, HType.KindOf(p.IsKey ? p.Pair.Type.Key! : p.Pair.Type.Element!));
                break;
        }
    }

    /// <summary>The instruction a cast needs (HALT for none), or an error for a cast Hopper does not have (§5.2).</summary>
    private static OpCode CastCode(HType from, HType to, SourcePlace place)
    {
        var f = from.Kind;
        if (from.Kind == TypeKind.Variant) return to.Kind == TypeKind.Variant ? OpCode.HALT : OpCode.UNBOX;
        if (to.Kind == TypeKind.Variant) return from.Kind == TypeKind.Pair ? throw Error(place, "a pair does not cast to variant") : OpCode.BOX;
        if (to.Kind == TypeKind.Type)
            return f is TypeKind.Type or TypeKind.Byte ? OpCode.HALT : throw Error(place, $"a {from} does not cast to type");
        if (f == TypeKind.Type)
            return to.Kind is TypeKind.Byte or TypeKind.UInt or TypeKind.Type ? OpCode.HALT : throw Error(place, $"a type does not cast to {to}");
        if (to.Kind == TypeKind.Float)
            return from.IsNumber ? OpCode.HALT : throw Error(place, $"a {from} does not cast to float");     // EmitFloatCast's
        if (f == TypeKind.Float)
            return to.Kind is TypeKind.Byte or TypeKind.UInt or TypeKind.Int or TypeKind.Long ? OpCode.HALT
                : throw Error(place, $"a float does not cast to {to}");
        if (from.IsEnum && from.SameAs(to)) return OpCode.HALT;
        if (from.IsEnum) f = TypeKind.UInt;               // a member's value, a uint
        if (to.IsEnum)
        {
            return f switch
            {
                TypeKind.Byte or TypeKind.UInt => OpCode.HALT,
                TypeKind.Int => OpCode.CHK15,
                _ => throw Error(place, $"a {from} does not cast to {to}"),
            };
        }
        OpCode? code = to.Kind switch
        {
            TypeKind.Bool => f == TypeKind.Bool ? OpCode.HALT : null,
            TypeKind.Byte or TypeKind.Char => f switch
            {
                TypeKind.Bool or TypeKind.Byte or TypeKind.Char => OpCode.HALT,
                TypeKind.UInt or TypeKind.Int => OpCode.CNVB,
                _ => null,
            },
            TypeKind.UInt => f switch
            {
                TypeKind.Bool or TypeKind.Byte or TypeKind.Char or TypeKind.UInt => OpCode.HALT,
                TypeKind.Int => OpCode.CHK15,
                TypeKind.Long => OpCode.NARROWU,
                _ => null,
            },
            TypeKind.Int => f switch
            {
                TypeKind.Bool or TypeKind.Byte or TypeKind.Char or TypeKind.Int => OpCode.HALT,
                TypeKind.UInt => OpCode.CHK15,
                TypeKind.Long => OpCode.NARROWI,
                _ => null,
            },
            TypeKind.Long => f switch
            {
                TypeKind.Byte or TypeKind.UInt => OpCode.WIDENU,
                TypeKind.Int => OpCode.WIDEN,
                TypeKind.Long => OpCode.HALT,
                _ => null,
            },
            _ => null,
        };
        return code ?? throw Error(place, $"a {from} does not cast to {to}");
    }

    private void EmitIndex(Expr index)
    {
        var t = Infer(index, HType.UInt);
        if (t.Kind is not (TypeKind.Byte or TypeKind.UInt or TypeKind.Int)) throw Error(index.Place, $"an index is a uint or an int, not a {t}");
        Emit(index, HType.UInt);
    }

    /// <summary>Whether the expression is an array variable (a local, an argument that is not a ref, a global).</summary>
    private bool IsArrayVariable(Expr target) => target switch
    {
        NameExpr n => ResolveName(n) is VariableNamed { Variable.IsRef: false } or GlobalNamed,
        MemberExpr m when m.Target is NameExpr u && IsUnitName(u.Name) => ResolveMember(m) is GlobalNamed,
        _ => false,
    };

    /// <summary>The array variable an index or a store reaches.</summary>
    private Named ArrayVariable(Expr target)
    {
        Named named = target switch
        {
            NameExpr n => ResolveName(n),
            MemberExpr m => ResolveMember(m),
            _ => throw Error(target.Place, "only an array variable can be indexed (for now)"),
        };
        if (named is VariableNamed { Variable.IsRef: true } || named is not (VariableNamed or GlobalNamed))
            throw Error(target.Place, "only an array variable can be indexed (for now)");
        return named;
    }

    /// <summary>An index that is a plain local of an index's type: the fused forms take its slot.</summary>
    private Variable? IndexLocal(Expr index) =>
        PlainLocal(index) is { Type.Kind: TypeKind.Byte or TypeKind.UInt or TypeKind.Int } v ? v : null;

    private void EmitArrayLocalOp(Named array, Variable index, bool store)
    {
        // a byte array's (bool, byte, char) element: the typed forms, which do not test the element's size
        bool bytes = ElementOf(TypeOfNamed(array)) == ElementType.Byte;
        if (array is VariableNamed { Variable: var v })
            e.Op(store ? (bytes ? OpCode.ASETLLB : OpCode.ASETLL) : (bytes ? OpCode.AGETLLB : OpCode.AGETLL), v.Slot + " " + index.Slot);
        else if (bytes && InRange(array, index))
            e.OpInRange(store ? OpCode.ASETGLB : OpCode.AGETGLB, ((GlobalNamed)array).Global.Label + " " + index.Slot);
        else e.Op(store ? (bytes ? OpCode.ASETGLB : OpCode.ASETGL) : (bytes ? OpCode.AGETGLB : OpCode.AGETGL), ((GlobalNamed)array).Global.Label + " " + index.Slot);
    }

    private void EmitArrayOp(Named array, bool store)
    {
        if (array is VariableNamed { Variable: var v }) e.Op(store ? OpCode.ASETL : OpCode.AGETL, v.Slot);
        else e.Op(store ? OpCode.ASETG : OpCode.AGETG, ((GlobalNamed)array).Global.Label);
    }

    /// <summary>
    /// True when + - * and unary minus wrap (§9.2): the program defines UNCHECKED and the code being
    /// compiled is in one of its own units, not the library's (the root's Source folder).
    /// </summary>
    private bool Wrapping => defines.Contains("UNCHECKED") && !IsLibrary(currentUnit);

    private bool IsLibrary(UnitInfo unit)
    {
        string library = Path.GetFullPath(Path.Combine(options.Root, "Source")) + Path.DirectorySeparatorChar;
        return Path.GetFullPath(unit.File.Path).StartsWith(library, StringComparison.OrdinalIgnoreCase);
    }

    /// <summary>An operator's instruction: <see cref="ArithmeticOp"/>, or its wrapping twin where <see cref="Wrapping"/>.</summary>
    private OpCode Arithmetic(string op, HType t, SourcePlace place)
    {
        var code = ArithmeticOp(op, t, place);
        if (!Wrapping) return code;
        return code switch
        {
            OpCode.ADD or OpCode.ADDU => OpCode.ADDW,
            OpCode.SUB or OpCode.SUBU => OpCode.SUBW,
            OpCode.MUL or OpCode.MULU => OpCode.MULW,
            OpCode.ADDL => OpCode.WADDL,
            OpCode.SUBL => OpCode.WSUBL,
            _ => code,
        };
    }

    private static OpCode ArithmeticOp(string op, HType t, SourcePlace place) => (op, t.Kind) switch
    {
        ("+", TypeKind.Int) => OpCode.ADD,
        ("-", TypeKind.Int) => OpCode.SUB,
        ("*", TypeKind.Int) => OpCode.MUL,
        ("/", TypeKind.Int) => OpCode.DIV,
        ("%", TypeKind.Int) => OpCode.MOD,
        ("+", TypeKind.UInt) => OpCode.ADDU,
        ("-", TypeKind.UInt) => OpCode.SUBU,
        ("*", TypeKind.UInt) => OpCode.MULU,
        ("/", TypeKind.UInt) => OpCode.DIVU,
        ("%", TypeKind.UInt) => OpCode.MODU,
        ("+", TypeKind.Long) => OpCode.ADDL,
        ("-", TypeKind.Long) => OpCode.SUBL,
        ("*", TypeKind.Long) => OpCode.MULL,
        ("/", TypeKind.Long) => OpCode.DIVL,
        ("%", TypeKind.Long) => OpCode.MODL,
        ("+", TypeKind.Float) => OpCode.FADD,
        ("-", TypeKind.Float) => OpCode.FSUB,
        ("*", TypeKind.Float) => OpCode.FMUL,
        ("/", TypeKind.Float) => OpCode.FDIV,
        ("&", TypeKind.Long) => OpCode.ANDL,
        ("|", TypeKind.Long) => OpCode.ORL,
        ("^", TypeKind.Long) => OpCode.XORL,
        ("<<", TypeKind.Long) => OpCode.SHLL,
        (">>", TypeKind.Long) => OpCode.SHRL,
        ("&", _) => OpCode.AND,
        ("|", _) => OpCode.OR,
        ("^", _) => OpCode.XOR,
        ("<<", _) => OpCode.SHL,
        (">>", _) => OpCode.SHR,
        _ => throw Error(place, $"'{op}' is not defined on {t}"),
    };

    /// <summary>The comparison that leaves a bool, for operands of type <paramref name="t"/>.</summary>
    private static OpCode CompareOp(string op, HType t)
    {
        if (t.Kind == TypeKind.Float)
            return op switch { "==" => OpCode.FEQ, "!=" => OpCode.FNE, "<" => OpCode.FLT, "<=" => OpCode.FLE, ">" => OpCode.FGT, _ => OpCode.FGE };
        if (t.Kind == TypeKind.Long)
            return op switch { "==" => OpCode.EQL, "!=" => OpCode.NEL, "<" => OpCode.LTL, "<=" => OpCode.LEL, ">" => OpCode.GTL, _ => OpCode.GEL };
        bool unsigned = t.IsUnsignedWord;
        return op switch
        {
            "==" => OpCode.EQ,
            "!=" => OpCode.NE,
            "<" => unsigned ? OpCode.LTU : OpCode.LT,
            "<=" => unsigned ? OpCode.LEU : OpCode.LE,
            ">" => unsigned ? OpCode.GTU : OpCode.GT,
            _ => unsigned ? OpCode.GEU : OpCode.GE,
        };
    }

    /// <summary>The compare-and-jump for one-word operands of type <paramref name="t"/>.</summary>
    private static OpCode CompareJump(string op, HType t)
    {
        bool unsigned = t.IsUnsignedWord;
        return op switch
        {
            "==" => OpCode.JEQ,
            "!=" => OpCode.JNE,
            "<" => unsigned ? OpCode.JLTU : OpCode.JLT,
            "<=" => unsigned ? OpCode.JLEU : OpCode.JLE,
            ">" => unsigned ? OpCode.JGTU : OpCode.JGT,
            _ => unsigned ? OpCode.JGEU : OpCode.JGE,
        };
    }

    /// <summary>The local-against-a-constant compare-and-jump for one-word operands of type <paramref name="t"/>.</summary>
    private static OpCode LocalJump(string op, HType t)
    {
        bool unsigned = t.IsUnsignedWord;
        return op switch
        {
            "==" => OpCode.JEQLI,
            "!=" => OpCode.JNELI,
            "<" => unsigned ? OpCode.JLTULI : OpCode.JLTLI,
            "<=" => unsigned ? OpCode.JLEULI : OpCode.JLELI,
            ">" => unsigned ? OpCode.JGTULI : OpCode.JGTLI,
            _ => unsigned ? OpCode.JGEULI : OpCode.JGELI,
        };
    }

    private static string Inverse(string op) => op switch
    {
        "==" => "!=",
        "!=" => "==",
        "<" => ">=",
        "<=" => ">",
        ">" => "<=",
        _ => "<",
    };

    /// <summary>Emits the expression in the type <see cref="Infer"/> gives it; answers that type.</summary>
    private HType Emit(Expr x, HType? expected)
    {
        var t = Infer(x, expected);
        var f = Fold(x);
        if (f != null)
        {
            EmitConstant(f, t);
            return t;
        }
        if (MethodForDelegate(x, expected) is { } delegated)
        {
            e.Op(OpCode.PUSHA, delegated.Label);
            if (!delegated.Queued)
            {
                delegated.Queued = true;
                toCompile.Enqueue(delegated);
            }
            return t;
        }
        switch (x)
        {
            case CallExpr c when DelegateCallee(c.Callee) is { } d:
                if (t.Kind == TypeKind.Void) throw Error(c.Place, $"{d} is a method: it has no value");
                EmitDelegateCall(c, d);
                break;
            case NameExpr n:
                Load(ResolveName(n));
                break;
            case MemberExpr m:
                Load(ResolveMember(m));
                break;
            case CallExpr c when EnumCast(c) is { } e:
            {
                var from = Emit(c.Args[0].Value, null);
                var code = CastCode(from, e.Type, c.Place);
                if (code != OpCode.HALT) this.e.Op(code);
                break;
            }
            case CallExpr { Callee: MemberExpr dm } c when DictionaryReceiver(dm) is { } dictionary:
                DictionaryQuery(dm, c.Args, dictionary, c.Place, emit: true);
                break;
            case CallExpr c:
            {
                var (method, args) = ResolveCall(c);
                if (method.Result.Kind == TypeKind.Void) throw Error(c.Place, $"'{method.Decl.Name}' is a method: it has no value");
                EmitInvoke(method, args, c.Place);
                break;
            }
            case CastExpr c:
            {
                var from = Emit(c.Value, null);
                var code = CastCode(from, t, c.Place);
                if (code is OpCode.BOX or OpCode.UNBOX) Widen(from, t);
                else if (from.Kind == TypeKind.Float || t.Kind == TypeKind.Float) EmitFloatCast(from, t);
                else if (code != OpCode.HALT) e.Op(code);
                break;
            }
            case TypeofExpr to:
            {
                var of = Emit(to.Value, null);
                if (of.Kind == TypeKind.Variant)
                {
                    e.Op(OpCode.TYPEV);
                    break;
                }
                // evaluated for what it does, then its declared type
                e.Op(of.IsObject ? OpCode.DROPR : of.Slots == 2 ? OpCode.DROP2 : OpCode.DROP);
                PushWord(of.Number);
                break;
            }
            case IndexExpr ix:
            {
                var target = Infer(ix.Target, null);
                if (target.Kind == TypeKind.String)
                {
                    Emit(ix.Target, null);
                    EmitIndex(ix.Index);
                    e.Op(OpCode.SGET);
                }
                else if (target.Kind == TypeKind.List)
                {
                    Emit(ix.Target, null);
                    EmitIndex(ix.Index);
                    e.Op(OpCode.LGET, target.ListKind);
                }
                else if (target.Kind == TypeKind.Dictionary)
                {
                    Emit(ix.Target, null);
                    EmitAs(ix.Index, target.Key!, "the key");
                    e.Op(OpCode.DGET, target.DictionaryKinds);
                }
                else if (!IsArrayVariable(ix.Target))
                {
                    // an array that is not a variable (a record's member, a call's result): held in
                    // a hidden local while it is indexed
                    var temp = NewLocal(" t" + nextSlot, target, ix.Place);
                    Emit(ix.Target, null);
                    e.Op(OpCode.STLR, temp.Slot);
                    EmitIndex(ix.Index);
                    e.Op(OpCode.AGETL, temp.Slot);
                    e.Op(OpCode.RELL, temp.Slot);
                }
                else
                {
                    var array = ArrayVariable(ix.Target);
                    if (IndexLocal(ix.Index) is { } index) EmitArrayLocalOp(array, index, store: false);
                    else
                    {
                        EmitIndex(ix.Index);
                        EmitArrayOp(array, store: false);
                    }
                }
                break;
            }
            case UnaryExpr u:
            {
                var operand = Emit(u.Operand, null);
                switch (u.Op)
                {
                    case "-" when operand.Kind == TypeKind.Float:
                        e.Op(OpCode.FNEG);
                        break;
                    case "-":
                        if (operand.Kind == TypeKind.UInt) e.Op(OpCode.WIDENU);
                        e.Op(operand.Kind is TypeKind.Long or TypeKind.UInt ? (Wrapping ? OpCode.WNEGL : OpCode.NEGL) : (Wrapping ? OpCode.NEGW : OpCode.NEG));
                        break;
                    case "!":
                        e.Op(OpCode.NOT);
                        break;
                    case "~" when operand.Kind == TypeKind.Long:
                        e.Op(OpCode.COML);
                        break;
                    case "~":
                        e.Op(OpCode.COM);
                        if (operand.Kind == TypeKind.Byte)
                        {
                            e.Op(OpCode.PUSHIB, 255);
                            e.Op(OpCode.AND);
                        }
                        break;
                }
                break;
            }
            case BinaryExpr b:
                EmitBinary(b, expected);
                break;
            case ConditionalExpr c:
            {
                string otherwise = e.NewLabel(), end = e.NewLabel();
                JumpIf(c.Condition, false, otherwise);
                EmitAs(c.WhenTrue, t, "the ? branch");
                e.Jump(JumpKind.Always, end);
                e.Label(otherwise);
                EmitAs(c.WhenFalse, t, "the : branch");
                e.Label(end);
                break;
            }
        }
        return t;
    }

    private void EmitBinary(BinaryExpr b, HType? expected)
    {
        var (lt, rt, work, result) = Binary(b, expected);
        string op = b.Op;
        if (op is "&&" or "||")
        {
            string no = e.NewLabel(), end = e.NewLabel();
            JumpIf(b, false, no);
            e.Op(OpCode.PUSHI1);
            e.Jump(JumpKind.Always, end);
            e.Label(no);
            e.Op(OpCode.PUSHI0);
            e.Label(end);
            return;
        }
        if (result.Kind == TypeKind.String)
        {
            if (lt.Kind == TypeKind.Char)
            {
                e.Op(OpCode.PUSHC, StringLabel(""));
                Emit(b.Left, null);
                e.Op(OpCode.SCATC);
            }
            else Emit(b.Left, null);
            Emit(b.Right, null);
            e.Op(rt.Kind == TypeKind.Char ? OpCode.SCATC : OpCode.SCAT);
            return;
        }
        if (IsComparison(op))
        {
            EmitAs(b.Left, work, "the left operand");
            EmitAs(b.Right, work, "the right operand");
            if (work.Kind == TypeKind.String && op is "==" or "!=")
            {
                e.Op(OpCode.SEQ);
                if (op == "!=") e.Op(OpCode.NOT);
            }
            else if (work.Kind == TypeKind.String)
            {
                // ordering: SCMP's -1, 0 or 1 against 0
                e.Op(OpCode.SCMP);
                e.Op(OpCode.PUSHI0);
                e.Op(CompareOp(op, HType.Int));
            }
            else e.Op(CompareOp(op, work));
            return;
        }
        if (op is "<<" or ">>")
        {
            Emit(b.Left, lt);
            Emit(b.Right, rt);
            e.Op(Arithmetic(op, work, b.Place));
            return;
        }
        var constant = Fold(b.Right);
        if (op is "+" or "-" && constant != null && constant.Value is >= 1 and <= 255 && work.Kind is TypeKind.Int or TypeKind.UInt && !Wrapping)
        {
            EmitAs(b.Left, work, "the left operand");
            e.Op(op == "+" ? (work.Kind == TypeKind.Int ? OpCode.ADDI : OpCode.ADDUI) : (work.Kind == TypeKind.Int ? OpCode.SUBI : OpCode.SUBUI),
                (int)constant.Value);
            return;
        }
        EmitAs(b.Left, work, "the left operand");
        EmitAs(b.Right, work, "the right operand");
        e.Op(Arithmetic(op, work, b.Place));
    }

    /// <summary>Jumps to <paramref name="label"/> when the condition is <paramref name="when"/>.</summary>
    private void JumpIf(Expr condition, bool when, string label)
    {
        var f = Fold(condition);
        if (f != null)
        {
            if (f.Type.Kind != TypeKind.Bool) throw Error(condition.Place, "a condition is a bool");
            if ((f.Value != 0) == when) e.Jump(JumpKind.Always, label);
            return;
        }
        switch (condition)
        {
            case UnaryExpr { Op: "!" } u:
                if (Infer(u.Operand, HType.Bool).Kind != TypeKind.Bool) throw Error(u.Place, "'!' takes a bool");
                JumpIf(u.Operand, !when, label);
                return;
            case BinaryExpr { Op: "&&" or "||" } b:
            {
                Binary(b, null);
                bool and = b.Op == "&&";
                if (and != when)
                {
                    // && when false, || when true: either side decides
                    JumpIf(b.Left, when, label);
                    JumpIf(b.Right, when, label);
                }
                else
                {
                    string skip = e.NewLabel();
                    JumpIf(b.Left, !when, skip);
                    JumpIf(b.Right, when, label);
                    e.Label(skip);
                }
                return;
            }
            case BinaryExpr b when IsComparison(b.Op):
            {
                var (_, _, work, _) = Binary(b, null);
                if (work.Slots == 1 && !work.IsObject)
                {
                    var right = Fold(b.Right);
                    if (right != null && PlainLocal(b.Left) is { } local)
                    {
                        var jump = LocalJump(when ? b.Op : Inverse(b.Op), work);
                        long value = work.IsUnsignedWord ? right.Value & 0xFFFF : right.Value;
                        e.JumpLocal(jump, local.Slot, (int)value, label);
                        return;
                    }
                    if (right != null && right.Value == 0 && b.Op is "==" or "!=")
                    {
                        EmitAs(b.Left, work, "the left operand");
                        e.Jump((b.Op == "==") == when ? JumpKind.IfZero : JumpKind.IfNotZero, label);
                        return;
                    }
                    EmitAs(b.Left, work, "the left operand");
                    EmitAs(b.Right, work, "the right operand");
                    e.Jump(JumpKind.Compare, label, CompareJump(when ? b.Op : Inverse(b.Op), work));
                    return;
                }
                break;
            }
        }
        EmitAs(condition, HType.Bool, "a condition");
        e.Jump(when ? JumpKind.IfNotZero : JumpKind.IfZero, label);
    }
}

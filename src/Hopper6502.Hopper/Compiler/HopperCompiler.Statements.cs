namespace Hopper6502.Hopper.Compiler;

// Methods and statements.
public sealed partial class HopperCompiler
{
    private MethodInfo method = null!;
    private int nextSlot;
    private int argumentSlots;
    private List<string> objectSlots = new();
    private List<Variable> named = new();
    private readonly List<(string Break, string Continue)> loops = new();

    private void CompileMethod(MethodInfo m, bool isEntry)
    {
        method = m;
        currentUnit = m.Unit;
        e = new Emitter(isEntry ? "MAIN" : m.Label);
        if (options.Debug) e.LineWord = LineWordOf;
        functions.Add(e);
        scopes = new List<Dictionary<string, Variable>> { new(StringComparer.Ordinal) };
        nextSlot = 0;
        objectSlots = new List<string>();
        named = new List<Variable>();
        refTemporary = null;
        loops.Clear();

        // the arguments: the last one nearest the locals
        int offset = 0;
        for (int j = m.Params.Count - 1; j >= 0; j--)
        {
            var p = m.Params[j];
            string slot = "@" + offset;
            offset += p.IsRef ? 1 : p.Type.Slots;
            scopes[0][p.Name] = new Variable(p.Name, p.Type, slot, p.IsRef, true);
            named.Add(scopes[0][p.Name]);
            if (p.Type.IsObject && !p.IsRef) objectSlots.Add(slot);
        }
        argumentSlots = offset;

        if (isEntry)
        {
            var lineWord = e.LineWord;
            e.LineWord = null;                 // a debug build stops first in Hopper(), not in a global's initialiser
            EmitGlobalInitialisers();
            e.LineWord = lineWord;
        }
        e.Place = m.Decl.Place;
        e.Op(OpCode.ENTER, "@0");
        if (isEntry) FillConstantArrays();
        var body = m.Decl.Body!;
        Block(body);
        if (m.Result.Kind != TypeKind.Void)
        {
            if (Completes(body)) throw Error(m.Decl.Place, $"'{m.Decl.Name}' can reach its end without returning a value");
        }
        else if (!e.EndsFlow)
        {
            e.ReleaseAll();
            e.Op(OpCode.RET, "@" + argumentSlots);
        }
        e.Finish(nextSlot, objectSlots);
        e.Optimise();
        e.Relax();
        // the named variables, for the debugger: the arguments' slots are past the locals
        foreach (var v in named)
        {
            int slot = v.Slot.StartsWith('@') ? nextSlot + int.Parse(v.Slot[1..]) : int.Parse(v.Slot);
            variables.Add(new HopperVariable(e.Name, slot, (int)v.Type.Kind + (v.IsRef ? 128 : 0), v.IsParam ? 0 : v.From, v.To, v.Type.ToString(), v.Name));
        }
    }

    // set while the entry fills the constant arrays, the one code that may store into them
    private bool fillingConstants;

    /// <summary>
    /// The entry's first work: each constant array (const byte[] X = { ... }) filled from a string of
    /// its bytes, by a for loop over a local of its own: for (uint i = 0; i &lt; N; i++) { X[i] = byte(S[i]); }.
    /// </summary>
    private void FillConstantArrays()
    {
        var lineWord = e.LineWord;
        e.LineWord = null;
        fillingConstants = true;
        foreach (var g in globals.Where(g => g.Bytes != null))
        {
            var at = g.Decl.Place;
            var index = new NameExpr(at, "constant#index");
            var array = new NameExpr(at, g.Decl.Name);
            currentUnit = g.Unit;
            var element = new CastExpr(at, g.Type.Element!.Kind == TypeKind.Char ? "char" : "byte", new IndexExpr(at, new StringLiteral(at, g.Bytes!), index));
            Statement(new ForStmt(at,
                new LocalStmt(at, index.Name, new TypeSyntax("uint", at), new IntLiteral(at, 0)),
                new BinaryExpr(at, "<", index, new IntLiteral(at, g.Bytes!.Length)),
                new IncDecStmt(at, index, true),
                new BlockStmt(at, new List<Stmt> { new AssignStmt(at, new IndexExpr(at, array, index), "=", element) })));
        }
        currentUnit = method.Unit;
        fillingConstants = false;
        e.LineWord = lineWord;
    }

    private void EmitGlobalInitialisers()
    {
        foreach (var g in globals)
        {
            currentUnit = g.Unit;
            e.Place = g.Decl.Place;
            if (g.Decl.Init != null) EmitAs(g.Decl.Init, g.Type, $"the global '{g.Decl.Name}'");
            else if (!EmitDefaultObject(g.Type)) continue;
            StoreGlobal(g);
        }
        currentUnit = method.Unit;
    }

    /// <summary>Pushes an object variable's starting value ("", an array); false for a value type.</summary>
    private bool EmitDefaultObject(HType t)
    {
        switch (t.Kind)
        {
            case TypeKind.String or TypeKind.Directory:
                e.Op(OpCode.PUSHC, StringLabel(""));
                return true;
            case TypeKind.Array:
                PushWord(t.Size);
                e.Op(OpCode.ANEW, (int)ElementOf(t));
                return true;
            case TypeKind.List:
                e.Op(OpCode.LNEW, t.ListKind);
                return true;
            case TypeKind.Dictionary:
                e.Op(OpCode.DNEW, t.DictionaryKinds);
                return true;
            case TypeKind.Variant:
                // a global's, a member's or an element's default: the boxed byte 0
                e.Op(OpCode.PUSHI0);
                EmitBox(HType.Byte);
                return true;
            case TypeKind.Record:
            {
                // a record with every member at its default: made by its constructor when a
                // member is an object, else straight from its descriptor
                var r = RecordOf(t);
                MembersOf(r);
                r.Used = true;
                if (!r.HasObjects)
                {
                    e.Op(OpCode.RNEW, r.Descriptor);
                    return true;
                }
                if (!r.ConstructorQueued)
                {
                    r.ConstructorQueued = true;
                    constructors.Enqueue(r);
                }
                e.Op(OpCode.CALL, r.Constructor);
                return true;
            }
        }
        return false;
    }

    private readonly Queue<RecordInfo> constructors = new();

    /// <summary>A record's constructor: a new record, each object member at its default, returned.</summary>
    private void CompileConstructor(RecordInfo r)
    {
        var saved = e;
        e = new Emitter(r.Constructor);
        functions.Add(e);
        currentUnit = r.Unit;
        e.Op(OpCode.ENTER, "1");
        e.Op(OpCode.RNEW, r.Descriptor);
        e.Op(OpCode.STLR, "0");
        foreach (var m in r.Members!.Values.Where(m => m.Type.IsObject))
        {
            EmitDefaultObject(m.Type);
            e.Op(OpCode.RSETL, "0 " + m.Slot);
        }
        e.Op(OpCode.PUSHLR, "0");
        e.Op(OpCode.RELL, "0");
        e.Op(OpCode.RET1, "1");
        e.Finish(1, Array.Empty<string>());
        e.Relax();
        e = saved;
    }

    private void StoreGlobal(GlobalInfo g) =>
        e.Op(g.Type.IsObject ? OpCode.STGR : g.Type.Slots == 2 ? OpCode.STGL : OpCode.STG, g.Label);

    private void Store(Named named)
    {
        switch (named)
        {
            case VariableNamed { Variable: { Type.Kind: TypeKind.Pair } }:
                throw Error(e.Place, "a pair cannot be assigned");
            case VariableNamed { Variable: { IsRef: true, Type.IsObject: true } v }:
                // through the reference: the object it held let go, the new one (the stack's holder) stored
                e.Op(OpCode.PUSHRL, v.Slot);
                e.Op(OpCode.DROPR);
                e.Op(OpCode.STRL, v.Slot);
                break;
            case VariableNamed { Variable: var v }:
                if (v.IsRef) e.Op(v.Type.Slots == 2 ? OpCode.STRLL : OpCode.STRL, v.Slot);
                else if (v.Type.IsObject) e.Op(OpCode.STLR, v.Slot);
                else e.Op(v.Type.Slots == 2 ? OpCode.STLL : OpCode.STL, v.Slot);
                break;
            case GlobalNamed g:
                StoreGlobal(g.Global);
                break;
            case PropertyNamed p:
                EmitCall(SetterOf(p.Method)!, p.Method.Decl.Place);
                break;
            case RecordMemberNamed { Receiver: NameExpr n } r:
                switch (ResolveName(n))
                {
                    case VariableNamed { Variable: { IsParam: true, IsRef: false } }:
                        throw Error(n.Place, "a value parameter's record may not be changed");
                    case VariableNamed { Variable: var v }:
                        e.Op(OpCode.RSETL, v.Slot + " " + r.Member.Slot);
                        break;
                    case GlobalNamed g:
                        e.Op(OpCode.RSETG, g.Global.Label + " " + r.Member.Slot);
                        break;
                    default:
                        throw Error(n.Place, "this cannot be assigned");
                }
                break;
            default:
                throw Error(null, "this cannot be assigned");
        }
    }

    /// <summary>
    /// A list or dictionary a change reaches in place: a variable (as <see cref="IsRecordVariable"/>), or a
    /// <c>ref</c> parameter, whose reference the change goes through.
    /// </summary>
    private bool IsChangeableVariable(Expr x) =>
        IsRecordVariable(x) || x is NameExpr n && FindVariable(n.Name) is { IsRef: true };

    /// <summary>A record variable (a local, an argument or a global), which a member store can change in place.</summary>
    private bool IsRecordVariable(Expr x) =>
        x is NameExpr n && FindVariable(n.Name) is { IsRef: false } or null && ResolveName(n) is VariableNamed or GlobalNamed;

    /// <summary>
    /// A store that reaches through a value that is not a variable (<c>r.a.b = e</c>, <c>r.cells[i] = e</c>):
    /// that value is copied to a hidden local, changed there, and stored back where it came from.
    /// </summary>
    private void AssignThrough(Expr inner, Func<Expr, Expr> rebuild, string op, Expr value, SourcePlace place) =>
        Through(inner, temporary => Assign(rebuild(temporary), op, value, place), place);

    /// <summary>The value <paramref name="inner"/> copied to a hidden local, changed there by <paramref name="change"/>, stored back.</summary>
    private void Through(Expr inner, Action<Expr> change, SourcePlace place)
    {
        var type = Infer(inner, null);
        var temp = NewLocal(" t" + nextSlot, type, place);
        EmitAs(inner, type, "the value");
        Store(new VariableNamed(temp));
        scopes[^1][temp.Name] = temp;
        var temporary = new NameExpr(place, temp.Name);
        change(temporary);
        Assign(inner, "=", temporary, place);
        e.Op(OpCode.RELL, temp.Slot);
        scopes[^1].Remove(temp.Name);
    }

    /// <summary>Pushes a reference to the list or dictionary variable (its slot, or the global's address) a change goes through.</summary>
    private void EmitListReference(Expr x)
    {
        switch (ResolveName((NameExpr)x))
        {
            case VariableNamed { Variable: { IsParam: true, IsRef: false } v }:
                throw Error(x.Place, $"a value parameter's {(v.Type.Kind == TypeKind.Dictionary ? "dictionary" : "list")} may not be changed");
            case VariableNamed { Variable: { IsRef: true } v }:
                e.Op(OpCode.PUSHL, v.Slot);
                break;
            case VariableNamed { Variable: var v }:
                e.Op(OpCode.PUSHLA, v.Slot);
                break;
            case GlobalNamed g:
                e.Op(OpCode.PUSHA, g.Global.Label);
                break;
        }
    }

    private static readonly HashSet<string> ListChanges = new(StringComparer.Ordinal) { "Append", "Insert", "Remove", "Clear" };

    /// <summary>A change to a list: <c>Append(value)</c>, <c>Insert(index, value)</c>, <c>Remove(index)</c>, <c>Clear()</c>.</summary>
    private void ListCall(MemberExpr callee, List<Argument> args, SourcePlace place)
    {
        if (!IsChangeableVariable(callee.Target))
        {
            Through(callee.Target, temporary => ListCall(new MemberExpr(callee.Place, temporary, callee.Name), args, place), place);
            return;
        }
        var list = Infer(callee.Target, null);
        int count = callee.Name switch { "Append" => 1, "Insert" => 2, "Remove" => 1, _ => 0 };
        if (args.Count != count || args.Any(a => a.IsRef)) throw Error(place, $"{callee.Name} takes {count} argument{(count == 1 ? "" : "s")}");
        EmitListReference(callee.Target);
        switch (callee.Name)
        {
            case "Append":
                EmitAs(args[0].Value, list.Element!, "the value appended");
                e.Op(OpCode.LAPP, list.ListKind);
                break;
            case "Insert":
                EmitIndex(args[0].Value);
                EmitAs(args[1].Value, list.Element!, "the value inserted");
                e.Op(OpCode.LINS, list.ListKind);
                break;
            case "Remove":
                EmitIndex(args[0].Value);
                e.Op(OpCode.LREM, list.ListKind);
                break;
            default:
                e.Op(OpCode.LCLR, list.ListKind);
                break;
        }
    }

    /// <summary>A change to a dictionary: <c>Set(key, value)</c>, <c>Remove(key)</c>, <c>Clear()</c>.</summary>
    private void DictionaryCall(MemberExpr callee, List<Argument> args, SourcePlace place)
    {
        if (!IsChangeableVariable(callee.Target))
        {
            Through(callee.Target, temporary => DictionaryCall(new MemberExpr(callee.Place, temporary, callee.Name), args, place), place);
            return;
        }
        var dictionary = Infer(callee.Target, null);
        int count = callee.Name switch { "Set" => 2, "Remove" => 1, _ => 0 };
        if (args.Count != count || args.Any(a => a.IsRef)) throw Error(place, $"{callee.Name} takes {count} argument{(count == 1 ? "" : "s")}");
        if (callee.Name == "Clear")
        {
            // the old dictionary let go, then a new empty one in the variable (in the blocks the old one had)
            var variable = ResolveName((NameExpr)callee.Target);
            if (variable is VariableNamed { Variable: { IsParam: true, IsRef: false } })
                throw Error(callee.Target.Place, "a value parameter's dictionary may not be changed");
            e.Op(OpCode.PUSHI0);
            Store(variable);
            e.Op(OpCode.DNEW, dictionary.DictionaryKinds);
            Store(variable);
            return;
        }
        EmitListReference(callee.Target);
        EmitAs(args[0].Value, dictionary.Key!, "the key");
        if (callee.Name == "Set")
        {
            EmitAs(args[1].Value, dictionary.Element!, "the value");
            e.Op(OpCode.DSET, dictionary.DictionaryKinds);
        }
        else e.Op(OpCode.DREM, dictionary.DictionaryKinds);
    }

    private Variable NewLocal(string name, HType type, SourcePlace place)
    {
        if (FindVariable(name) != null) throw Error(place, $"'{name}' repeats the name of a local or parameter in scope");
        string slot = nextSlot.ToString();
        nextSlot += type.Slots;
        if (nextSlot > 255) throw Error(place, "more than 255 slots of locals");
        if (type.IsObject) objectSlots.Add(slot);
        var v = new Variable(name, type, slot, false, false) { From = place.Line, To = scopeEnds.Count > 0 ? scopeEnds[^1] : int.MaxValue };
        if (!name.StartsWith(' ')) named.Add(v);
        return v;
    }

    private void Block(BlockStmt block)
    {
        scopes.Add(new Dictionary<string, Variable>(StringComparer.Ordinal));
        scopeEnds.Add(block.EndLine);
        foreach (var s in block.Statements) Statement(s);
        scopeEnds.RemoveAt(scopeEnds.Count - 1);
        scopes.RemoveAt(scopes.Count - 1);
    }

    // the debugger's: the line each open block's locals stop being live on (a block's closing brace's;
    // a for's and a foreach's, the line after their body's)
    private readonly List<int> scopeEnds = new();

    private void Statement(Stmt s)
    {
        e.Place = s.Place;
        switch (s)
        {
            case BlockStmt b:
                Block(b);
                break;
            case LocalStmt l:
            {
                var type = TypeOf(l.Type, currentUnit, allowSize: true);
                if (type.Kind == TypeKind.Variant && l.Init == null) throw Error(l.Place, $"the variant '{l.Name}' needs a value");
                var v = NewLocal(l.Name, type, l.Place);
                if (l.Init != null)
                {
                    EmitAs(l.Init, type, $"'{l.Name}'");
                    Store(new VariableNamed(v));
                }
                else if (EmitDefaultObject(type)) Store(new VariableNamed(v));
                else if (loops.Count > 0)
                {
                    // a local takes its default each time control reaches it
                    e.Op(OpCode.PUSHI0);
                    if (type.Slots == 2) e.Op(OpCode.PUSHI0);
                    Store(new VariableNamed(v));
                }
                scopes[^1][l.Name] = v;
                break;
            }
            case AssignStmt a:
                Assign(a.Target, a.Op, a.Value, a.Place);
                break;
            case IncDecStmt i:
            {
                if (!Wrapping && i.Target is NameExpr n && ResolveName(n) is VariableNamed { Variable: { IsRef: false } v }
                    && v.Type.Kind is TypeKind.Int or TypeKind.UInt)
                {
                    e.Op(v.Type.Kind == TypeKind.Int ? (i.Increment ? OpCode.INCL : OpCode.DECL) : (i.Increment ? OpCode.INCLU : OpCode.DECLU), v.Slot);
                    break;
                }
                if (!Wrapping && i.Target is NameExpr gn && ResolveName(gn) is GlobalNamed { Global: var g } && g.Type.Kind is TypeKind.Int or TypeKind.UInt)
                {
                    e.Op(g.Type.Kind == TypeKind.Int ? (i.Increment ? OpCode.INCG : OpCode.DECG) : (i.Increment ? OpCode.INCGU : OpCode.DECGU), g.Label);
                    break;
                }
                Assign(i.Target, i.Increment ? "+=" : "-=", new IntLiteral(i.Place, 1), i.Place);
                break;
            }
            case CallStmt { Call: CallExpr { Callee: MemberExpr dictionaryCallee } dictionaryCall }
                when DictionaryReceiver(dictionaryCallee) is { } dictionaryType:
                if (dictionaryCallee.Name is "Contains" or "Get")
                {
                    DictionaryQuery(dictionaryCallee, dictionaryCall.Args, dictionaryType, s.Place, emit: false);
                    throw Error(s.Place, $"{dictionaryCallee.Name} answers a {(dictionaryCallee.Name == "Get" ? dictionaryType.Element : HType.Bool)}: use it, or discard it with '_ ='");
                }
                if (dictionaryCallee.Name is not ("Set" or "Remove" or "Clear")) throw Error(dictionaryCallee.Place, $"a {dictionaryType} has no method '{dictionaryCallee.Name}'");
                DictionaryCall(dictionaryCallee, dictionaryCall.Args, s.Place);
                break;
            case CallStmt { Call: CallExpr { Callee: MemberExpr listCallee } listCall } when ListChanges.Contains(listCallee.Name)
                && !(listCallee.Target is NameExpr owner && IsUnitName(owner.Name))       // File.Append(f, s): the unit's method
                && Infer(listCallee.Target, null).Kind == TypeKind.List:
                ListCall(listCallee, listCall.Args, s.Place);
                break;
            case CallStmt { Call: CallExpr delegateCall } when DelegateCallee(delegateCall.Callee) is { } delegateType:
                if (SignatureOf(delegateType).Result.Kind != TypeKind.Void)
                    throw Error(s.Place, $"{delegateType} answers a {SignatureOf(delegateType).Result}: use it, or discard it with '_ ='");
                EmitDelegateCall(delegateCall, delegateType);
                break;
            case CallStmt c:
            {
                var call = (CallExpr)c.Call;
                var (m, args) = ResolveCall(call);
                if (m.Result.Kind != TypeKind.Void)
                    throw Error(c.Place, $"'{m.Decl.Name}' answers a {m.Result}: use it, or discard it with '_ ='");
                EmitInvoke(m, args, call.Place);
                break;
            }
            case DiscardStmt d:
            {
                var t = Infer(d.Value, null);
                if (t.Kind == TypeKind.Void) throw Error(d.Place, "a method has no value to discard");
                Emit(d.Value, null);
                e.Op(t.IsObject ? OpCode.DROPR : t.Slots == 2 ? OpCode.DROP2 : OpCode.DROP);
                break;
            }
            case IfStmt i:
            {
                string otherwise = e.NewLabel();
                JumpIf(i.Condition, false, otherwise);
                Block(i.Then);
                if (i.Else == null)
                {
                    e.Label(otherwise);
                    break;
                }
                string end = e.NewLabel();
                if (!e.EndsFlow) e.Jump(JumpKind.Always, end);
                e.Label(otherwise);
                Statement(i.Else);
                e.Label(end);
                break;
            }
            case WhileStmt w:
            {
                string body = e.NewLabel(), test = e.NewLabel(), end = e.NewLabel();
                int entry = e.Count;
                e.Jump(JumpKind.Always, test);
                e.Label(body);
                Loop(w.Body, end, test);
                e.Label(test);
                e.Place = w.Place;
                JumpIf(w.Condition, true, body);
                e.RotateLoop(entry, test, end);
                e.Label(end);
                break;
            }
            case LoopStmt l:
            {
                string top = e.NewLabel(), end = e.NewLabel();
                e.Label(top);
                Loop(l.Body, end, top);
                e.Jump(JumpKind.Always, top);
                e.Label(end);
                break;
            }
            case ForStmt f:
            {
                scopes.Add(new Dictionary<string, Variable>(StringComparer.Ordinal));
                scopeEnds.Add(f.Body.EndLine + 1);
                if (f.Init != null) Statement(f.Init);
                string body = e.NewLabel(), step = e.NewLabel(), test = e.NewLabel(), end = e.NewLabel();
                int entry = e.Count;
                e.Jump(JumpKind.Always, test);
                e.Label(body);
                var proven = ProvenIndex(f);
                if (proven != null) provenIndices.Add(proven.Value);
                Loop(f.Body, end, step);
                if (proven != null) provenIndices.RemoveAt(provenIndices.Count - 1);
                e.Label(step);
                if (f.Step != null) Statement(f.Step);
                e.Label(test);
                e.Place = f.Place;
                JumpIf(f.Condition, true, body);
                e.FuseLoopStep(entry, test, end);
                e.Label(end);
                scopeEnds.RemoveAt(scopeEnds.Count - 1);
                scopes.RemoveAt(scopes.Count - 1);
                break;
            }
            case SwitchStmt sw:
                Switch(sw);
                break;
            case ForeachStmt f:
                Foreach(f);
                break;
            case BreakStmt:
                if (loops.Count == 0) throw Error(s.Place, "break outside a loop");
                e.Jump(JumpKind.Always, loops[^1].Break);
                break;
            case ContinueStmt:
                if (loops.Count == 0) throw Error(s.Place, "continue outside a loop");
                e.Jump(JumpKind.Always, loops[^1].Continue);
                break;
            case ReturnStmt r:
                if (method.Result.Kind == TypeKind.Void)
                {
                    if (r.Value != null) throw Error(r.Place, $"'{method.Decl.Name}' is a method: it returns no value");
                    e.ReleaseAll();
                    e.Op(OpCode.RET, "@" + argumentSlots);
                    break;
                }
                if (r.Value == null) throw Error(r.Place, $"'{method.Decl.Name}' returns a {method.Result}");
                EmitAs(r.Value, method.Result, "the value returned");
                e.ReleaseAll();
                e.Op(method.Result.Slots == 2 ? OpCode.RET2 : OpCode.RET1, "@" + argumentSlots);
                break;
            default:
                throw Error(s.Place, "a statement expected");
        }
    }

    private void Loop(BlockStmt body, string breakLabel, string continueLabel)
    {
        loops.Add((breakLabel, continueLabel));
        Block(body);
        loops.RemoveAt(loops.Count - 1);
    }

    private void Assign(Expr target, string op, Expr value, SourcePlace place)
    {
        if (target is MemberExpr { Target: var holder } member && !(holder is NameExpr unit && IsUnitName(unit.Name))
            && Infer(holder, null).Kind == TypeKind.Record && !IsRecordVariable(holder))
        {
            AssignThrough(holder, t => new MemberExpr(member.Place, t, member.Name), op, value, place);
            return;
        }
        if (target is IndexExpr { Target: MemberExpr arrayMember } element && Infer(arrayMember, null).Kind == TypeKind.Array
            && Infer(arrayMember.Target, null).Kind == TypeKind.Record)
        {
            AssignThrough(arrayMember, t => new IndexExpr(element.Place, t, element.Index), op, value, place);
            return;
        }
        if (target is IndexExpr entry && Infer(entry.Target, null) is { Kind: TypeKind.Dictionary } dictionary)
        {
            if (!IsChangeableVariable(entry.Target))
            {
                AssignThrough(entry.Target, t => new IndexExpr(entry.Place, t, entry.Index), op, value, place);
                return;
            }
            EmitListReference(entry.Target);
            EmitAs(entry.Index, dictionary.Key!, "the key");
            if (op == "=") EmitAs(value, dictionary.Element!, "the value assigned");
            else
            {
                Emit(entry, null);
                OperateAndNarrow(dictionary.Element!, op, value, place);
            }
            e.Op(OpCode.DSET, dictionary.DictionaryKinds);
            return;
        }
        if (target is IndexExpr listElement && Infer(listElement.Target, null) is { Kind: TypeKind.List } list)
        {
            if (!IsChangeableVariable(listElement.Target))
            {
                AssignThrough(listElement.Target, t => new IndexExpr(listElement.Place, t, listElement.Index), op, value, place);
                return;
            }
            EmitListReference(listElement.Target);
            EmitIndex(listElement.Index);
            var elementType = list.Element!;
            if (op == "=") EmitAs(value, elementType, "the value assigned");
            else
            {
                Emit(listElement, null);
                OperateAndNarrow(elementType, op, value, place);
            }
            e.Op(OpCode.LSET, list.ListKind);
            return;
        }
        Named named;
        Expr? index = null;
        HType type;
        if (target is IndexExpr { Target: NameExpr } through && Infer(through.Target, null).Kind == TypeKind.Array && !IsArrayVariable(through.Target))
        {
            // a ref parameter's array: copied out, changed, stored back through the reference
            AssignThrough(through.Target, t => new IndexExpr(through.Place, t, through.Index), op, value, place);
            return;
        }
        if (target is IndexExpr ix)
        {
            if (Infer(ix.Target, null).Kind != TypeKind.Array) throw Error(place, "only an array's element can be assigned by index");
            named = ArrayVariable(ix.Target);
            if (named is VariableNamed { Variable.IsParam: true }) throw Error(place, "a value parameter's array may not be changed");
            if (named is GlobalNamed { Global.Bytes: not null } && !fillingConstants) throw Error(place, "a constant array's elements may not be changed");
            index = ix.Index;
            type = TypeOfNamed(named).Element!;
        }
        else
        {
            named = target switch
            {
                NameExpr n => ResolveName(n),
                MemberExpr m => ResolveMember(m),
                _ => throw Error(place, "this cannot be assigned"),
            };
            if (named is PropertyNamed property && (property.Receiver != null || SetterOf(property.Method) == null))
                throw Error(place, "the property has no set");
            if (named is not (VariableNamed or GlobalNamed or RecordMemberNamed or PropertyNamed))
                throw Error(place, "this cannot be assigned");
            if (named is GlobalNamed { Global.Bytes: not null }) throw Error(place, "a constant array cannot be assigned");
            type = TypeOfNamed(named);
        }

        if (op == "=" && index != null && IndexLocal(index) is { } indexLocal)
        {
            EmitAs(value, type, "the value assigned");
            EmitArrayLocalOp(named, indexLocal, store: true);
            return;
        }
        if (named is VariableNamed { Variable: { IsRef: false } a } && a.Type.Kind is TypeKind.Int or TypeKind.UInt && index == null && !Wrapping)
        {
            // a = a + b and a += b, b a local of a's type: one instruction
            Expr? other = op switch
            {
                "+=" => value,
                "=" when value is BinaryExpr { Op: "+" } sum && sum.Left is NameExpr l && l.Name == ((NameExpr)target).Name => sum.Right,
                "=" when value is BinaryExpr { Op: "+" } sum && sum.Right is NameExpr r && r.Name == ((NameExpr)target).Name => sum.Left,
                _ => null,
            };
            if (other != null && target is NameExpr && PlainLocal(other) is { } b && b.Type.Kind == a.Type.Kind)
            {
                e.Op(a.Type.Kind == TypeKind.Int ? OpCode.ADDLL : OpCode.ADDULL, a.Slot + " " + b.Slot);
                return;
            }
        }
        if (op == "=")
        {
            if (index != null) EmitIndex(index);
            EmitAs(value, type, "the value assigned");
            if (index != null) EmitArrayOp(named, store: true);
            else Store(named);
            return;
        }

        if (index != null)
        {
            EmitIndex(index);
            e.Op(OpCode.DUP);
            EmitArrayOp(named, store: false);
        }
        else Load(named);

        OperateAndNarrow(type, op, value, place);

        if (index != null) EmitArrayOp(named, store: true);
        else Store(named);
    }

    /// <summary>The target's value (of <paramref name="type"/>) on top: it op= the value, stored back as the target's type (§7.2).</summary>
    private void OperateAndNarrow(HType type, string op, Expr value, SourcePlace place)
    {
        string binary = op[..^1];
        if (type.Kind == TypeKind.String)
        {
            if (binary != "+") throw Error(place, $"'{op}' is not defined on a string");
            var vt = Emit(value, null);
            if (vt.Kind is not (TypeKind.String or TypeKind.Char)) throw Error(value.Place, $"a {vt} does not join a string");
            e.Op(vt.Kind == TypeKind.Char ? OpCode.SCATC : OpCode.SCAT);
        }
        else
        {
            var vt = Infer(value, type);
            var work = type.Kind == TypeKind.Float || vt.Kind == TypeKind.Float
                ? (type.Kind == TypeKind.Float && HType.Widens(vt, type) && binary is "+" or "-" or "*" or "/" ? type
                    : throw Error(place, $"'{op}' is not defined on {type} and {vt}"))
                : binary is "&" or "|" && type.Kind == TypeKind.Flags && vt.SameAs(type) ? type
                : binary is "&" or "|" && type.Kind == TypeKind.Byte && vt.Kind == TypeKind.Byte ? HType.Byte
                : HType.Meet(type, vt) ?? throw Error(place, $"'{op}' is not defined on {type} and {vt}");
            Widen(type, work);
            EmitAs(value, work, "the value");
            e.Op(Arithmetic(binary, work, place));
            // back into the target's type, checked (§7.2)
            if (work.Kind == TypeKind.Long && type.Kind != TypeKind.Long)
                e.Op(type.Kind == TypeKind.Int ? OpCode.NARROWI : OpCode.NARROWU);
            if (type.Kind == TypeKind.Byte && work.Kind != TypeKind.Byte)
            {
                if (Wrapping)
                {
                    e.Op(OpCode.PUSHIB, 255);      // UNCHECKED: a byte target wraps modulo 256
                    e.Op(OpCode.AND);
                }
                else e.Op(OpCode.CHKB);
            }
        }
    }

    /// <summary>
    /// <c>foreach</c> (§7.10): the collection's value as the loop starts, held in a hidden local, and
    /// each character or element in turn in the loop's variable.
    /// </summary>
    private void Foreach(ForeachStmt f)
    {
        var t = Infer(f.Collection, null);
        var element = t.Kind switch
        {
            TypeKind.String => HType.Char,
            TypeKind.Array or TypeKind.List => t.Element!,
            TypeKind.Dictionary => HType.PairOf(t),
            _ => throw Error(f.Collection.Place, $"foreach does not take a {t}"),
        };
        scopes.Add(new Dictionary<string, Variable>(StringComparer.Ordinal));
        scopeEnds.Add(f.Body.EndLine + 1);
        var collection = NewLocal(" each" + nextSlot, t, f.Place);
        scopes[^1][collection.Name] = collection;
        EmitAs(f.Collection, t, "the collection");
        Store(new VariableNamed(collection));
        var index = NewLocal(" index" + nextSlot, HType.UInt, f.Place);
        scopes[^1][index.Name] = index;
        e.Op(OpCode.PUSHI0);
        e.Op(OpCode.STL, index.Slot);
        var count = NewLocal(" count" + nextSlot, HType.UInt, f.Place);
        scopes[^1][count.Name] = count;
        e.Op(OpCode.PUSHLR, collection.Slot);
        if (t.Kind == TypeKind.Dictionary) e.Op(OpCode.RGET, "0");
        e.Op(t.Kind == TypeKind.String ? OpCode.SLEN : OpCode.ACNT);
        e.Op(OpCode.STL, count.Slot);
        // a pair holds nothing of its own: its key and value are the dictionary's at the index
        if (FindVariable(f.Name) != null) throw Error(f.Place, $"'{f.Name}' repeats the name of a local or parameter in scope");
        var item = t.Kind == TypeKind.Dictionary
            ? new Variable(f.Name, element, index.Slot, false, false) { Collection = collection }
            : NewLocal(f.Name, element, f.Place);
        scopes[^1][item.Name] = item;

        string body = e.NewLabel(), step = e.NewLabel(), test = e.NewLabel(), end = e.NewLabel();
        e.Jump(JumpKind.Always, test);
        e.Label(body);
        if (t.Kind != TypeKind.Dictionary)
        {
            Emit(new IndexExpr(f.Place, new NameExpr(f.Place, collection.Name), new NameExpr(f.Place, index.Name)), null);
            Store(new VariableNamed(item));
        }
        Loop(f.Body, end, step);
        e.Label(step);
        e.Op(OpCode.INCLU, index.Slot);
        e.Label(test);
        e.Place = f.Place;
        JumpIf(new BinaryExpr(f.Place, "<", new NameExpr(f.Place, index.Name), new NameExpr(f.Place, count.Name)), true, body);
        e.Label(end);
        e.Op(OpCode.RELL, collection.Slot);
        scopeEnds.RemoveAt(scopeEnds.Count - 1);
        scopes.RemoveAt(scopes.Count - 1);
    }

    private void Switch(SwitchStmt sw)
    {
        var t = Infer(sw.Value, null);
        if (t.Kind is TypeKind.Array or TypeKind.Void) throw Error(sw.Value.Place, $"a switch does not take a {t}");
        var temp = NewLocal(" switch" + nextSlot, t, sw.Place);
        Emit(sw.Value, null);
        Store(new VariableNamed(temp));

        string end = e.NewLabel();
        var bodies = new List<string>();
        var seen = new HashSet<(long, string?)>();
        foreach (var c in sw.Cases)
        {
            string body = e.NewLabel();
            bodies.Add(body);
            foreach (var (low, high) in c.Labels)
            {
                var lo = CaseConstant(low, t);
                if (high == null)
                {
                    if (!seen.Add((lo.Value, lo.Text))) throw Error(low.Place, "a constant appears in a second case");
                    Load(new VariableNamed(temp));
                    EmitConstant(lo, t);
                    if (t.Kind == TypeKind.String)
                    {
                        e.Op(OpCode.SEQ);
                        e.Jump(JumpKind.IfNotZero, body);
                    }
                    else if (t.Kind == TypeKind.Long)
                    {
                        e.Op(OpCode.EQL);
                        e.Jump(JumpKind.IfNotZero, body);
                    }
                    else e.Jump(JumpKind.Compare, body, OpCode.JEQ);
                    continue;
                }
                if (t.Kind is not (TypeKind.Byte or TypeKind.Char)) throw Error(low.Place, "a range is for byte and char switches");
                var hi = CaseConstant(high, t);
                if (hi.Value < lo.Value) throw Error(high.Place, "a range's ends ascend");
                for (long v = lo.Value; v <= hi.Value; v++)
                    if (!seen.Add((v, null))) throw Error(low.Place, "a constant appears in a second case");
                string next = e.NewLabel();
                Load(new VariableNamed(temp));
                EmitConstant(lo, t);
                e.Jump(JumpKind.Compare, next, OpCode.JLTU);
                Load(new VariableNamed(temp));
                EmitConstant(hi, t);
                e.Jump(JumpKind.Compare, body, OpCode.JLEU);
                e.Label(next);
            }
        }
        string otherwise = sw.Default != null ? e.NewLabel() : end;
        e.Jump(JumpKind.Always, otherwise);
        for (int i = 0; i < sw.Cases.Count; i++)
        {
            e.Label(bodies[i]);
            Block(sw.Cases[i].Body);
            if (!e.EndsFlow) e.Jump(JumpKind.Always, end);
        }
        if (sw.Default != null)
        {
            e.Label(otherwise);
            Block(sw.Default);
        }
        e.Label(end);
    }

    private Folded CaseConstant(Expr x, HType t)
    {
        var f = Fold(x) ?? throw Error(x.Place, "a case label is a constant");
        var ft = TypeOfConstant(f, t);
        if (!HType.Widens(ft, t) || (t.IsNumeric && !t.Holds(f.Value))) throw Error(x.Place, $"a case label of a {t} switch must be a {t}");
        return f;
    }

    // ---- whether control can reach a statement's end (§7.12) ----

    private static bool Completes(Stmt s) => s switch
    {
        ReturnStmt => false,
        BlockStmt b => b.Statements.All(Completes),
        IfStmt i => i.Else == null || Completes(i.Then) || Completes(i.Else),
        LoopStmt l => Breaks(l.Body),
        SwitchStmt sw => sw.Default == null || sw.Cases.Any(c => Completes(c.Body)) || Completes(sw.Default),
        _ => true,
    };

    /// <summary>Whether a break in the statement leaves the loop around it.</summary>
    private static bool Breaks(Stmt s) => s switch
    {
        BreakStmt => true,
        BlockStmt b => b.Statements.Any(Breaks),
        IfStmt i => Breaks(i.Then) || (i.Else != null && Breaks(i.Else)),
        SwitchStmt sw => sw.Cases.Any(c => Breaks(c.Body)) || (sw.Default != null && Breaks(sw.Default)),
        _ => false,
    };
}

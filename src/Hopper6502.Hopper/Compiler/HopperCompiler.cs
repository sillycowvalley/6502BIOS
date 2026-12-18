using System.Text;

namespace Hopper6502.Hopper.Compiler;

/// <summary>What <see cref="HopperCompiler.Compile"/> takes.</summary>
public sealed class HopperOptions
{
    /// <summary>The Hopper root: <c>uses "/Source/System/IO"</c> names <c>Root/Source/System/IO.hs</c>.</summary>
    public string Root { get; init; } = "";

    /// <summary>Symbols defined before the program's first line.</summary>
    public IEnumerable<string> Defines { get; init; } = Array.Empty<string>();

    /// <summary>Reads a source file, or null when there is none (the disk when not given).</summary>
    public Func<string, string?>? ReadFile { get; init; }

    /// <summary>
    /// A debug build (hc -g in Reggie-16): a LINE instruction starts each source line's code, the
    /// program needs hvmd, and <see cref="HopperResult.Symbols"/> holds its .hsym.
    /// </summary>
    public bool Debug { get; init; }
}

/// <summary>
/// A named parameter or local of a compiled method, for the debugger: its method's vasm name, its slot,
/// its kind (its <see cref="TypeKind"/>, 128 more for a ref parameter), the lines it is live on (From up
/// to, not with, To; a parameter's From is 0), its Hopper type and its name.
/// </summary>
public sealed record HopperVariable(string Method, int Slot, int Kind, int From, int To, string Type, string Name);

/// <summary>A global, for the debugger: its vasm name, kind, offset in the globals' block and Hopper type.</summary>
public sealed record HopperGlobal(string Name, int Kind, int Offset, string Type);

/// <summary>A compiler message: where (when known) and what.</summary>
public sealed record HopperMessage(SourcePlace? Place, string Text)
{
    public override string ToString() => Place == null ? Text : $"{Place}: {Text}";
}

/// <summary>What <see cref="HopperCompiler.Compile"/> made.</summary>
public sealed class HopperResult
{
    public List<HopperMessage> Messages { get; } = new();
    public bool Success => Messages.Count == 0 && Program != null;

    /// <summary>The program as vasm source: what the compiler emitted, before it was assembled.</summary>
    public string Hasm { get; set; } = "";

    public ProgramFile? Program { get; set; }

    /// <summary>The source place of each instruction, by its offset in the image.</summary>
    public SortedDictionary<int, SourcePlace> Lines { get; } = new();

    /// <summary>Each compiled method's offset in the image, by its vasm name (the entry is "MAIN").</summary>
    public Dictionary<string, int> Methods { get; } = new(StringComparer.Ordinal);

    /// <summary>The globals in the image's order: each one's vasm name, kind, offset in the globals and Hopper type.</summary>
    public List<HopperGlobal> Globals { get; } = new();

    /// <summary>Each record type the program uses: its members, each one's first slot and Hopper type.</summary>
    public Dictionary<string, List<(string Name, int Slot, string Type)>> Records { get; } = new(StringComparer.Ordinal);

    /// <summary>Each compiled method's named parameters and locals (<see cref="HopperVariable"/>).</summary>
    public List<HopperVariable> Variables { get; } = new();

    /// <summary>A debug build's source files, by their number in a LINE's operand (the number times 2048 plus the line).</summary>
    public List<string> Files { get; } = new();

    /// <summary>A debug build's .hsym (<see cref="HopperSymbols"/>), or "".</summary>
    public string Symbols { get; set; } = "";
}

/// <summary>
/// The Hopper compiler (stage 1, <c>Docs/Hopper.md</c>): a program and the units it uses, in Reggie-16's
/// Hopper (<c>Hopper_Language.md</c>), to the new VM's bytecode, through <see cref="Hasm"/>.
/// </summary>
public sealed partial class HopperCompiler
{
    private sealed class UnitInfo
    {
        public required string Name { get; init; }
        public required FileSyntax File { get; init; }
        public Dictionary<string, ConstInfo> Consts { get; } = new(StringComparer.Ordinal);
        public Dictionary<string, GlobalInfo> Globals { get; } = new(StringComparer.Ordinal);
        /// <summary>The constant arrays (const byte[] X = { ... }): each a global the entry fills, read only.</summary>
        public Dictionary<string, GlobalInfo> ConstArrays { get; } = new(StringComparer.Ordinal);
        public Dictionary<string, List<MethodInfo>> Methods { get; } = new(StringComparer.Ordinal);
        public Dictionary<string, TypeInfo> Types { get; } = new(StringComparer.Ordinal);
    }

    /// <summary>A named type a unit declares.</summary>
    private abstract class TypeInfo
    {
        public required UnitInfo Unit { get; init; }
        public required HType Type { get; init; }
    }

    /// <summary>An enum or flags type and its members' values.</summary>
    private sealed class EnumInfo : TypeInfo
    {
        public required EnumDecl Decl { get; init; }
        public Dictionary<string, long>? Members { get; set; }
    }

    /// <summary>A delegate type and its signature.</summary>
    private sealed class DelegateInfo : TypeInfo
    {
        public required DelegateDecl Decl { get; init; }
        public List<ParamInfo>? Params { get; set; }
        public HType Result { get; set; } = HType.Void;
    }

    /// <summary>A member of a record: its type and its first slot.</summary>
    private sealed record RecordMember(string Name, HType Type, int Slot);

    /// <summary>A record type: its members, laid out in slots, and the names its code goes by.</summary>
    private sealed class RecordInfo : TypeInfo
    {
        public required RecordDecl Decl { get; init; }
        public Dictionary<string, RecordMember>? Members { get; set; }
        public int Slots { get; set; }
        public bool Busy { get; set; }
        public bool Used { get; set; }
        public bool ConstructorQueued { get; set; }
        public string Descriptor => "Desc." + Type.Name;
        public string Constructor => "New." + Type.Name;
        public bool HasObjects => Members!.Values.Any(m => m.Type.IsObject);
    }

    private sealed class ConstInfo
    {
        public required UnitInfo Unit { get; init; }
        public required ConstDecl Decl { get; init; }
        public Folded? Value { get; set; }
        public bool Busy { get; set; }
    }

    private sealed class GlobalInfo
    {
        public required UnitInfo Unit { get; init; }
        public required GlobalDecl Decl { get; init; }
        public required HType Type { get; init; }
        public required string Label { get; init; }
        /// <summary>A constant array's bytes (the entry fills the global from them), or null for a global.</summary>
        public string? Bytes { get; init; }
    }

    private sealed record ParamInfo(string Name, HType Type, bool IsRef);

    private sealed class MethodInfo
    {
        public required UnitInfo Unit { get; init; }
        public required MethodDecl Decl { get; init; }
        public required List<ParamInfo> Params { get; init; }
        public required HType Result { get; init; }
        public required string Label { get; init; }
        public bool Queued { get; set; }

        public string Key => $"{Unit.Name}.{Decl.Name}({string.Join(",", Params.Select(p => (p.IsRef ? "ref " : "") + p.Type))})";
    }

    /// <summary>A constant's value: an integer (also a bool's 0/1 and a char's code) or a string.</summary>
    private sealed record Folded(HType Type, long Value, string? Text, bool IsLiteral);

    private static readonly HashSet<string> TypeUnits = new(StringComparer.Ordinal)
    {
        "Bool", "Byte", "Char", "Int", "UInt", "Long", "Float", "String", "Type", "Variant",
    };

    private readonly HopperOptions options;
    private readonly Func<string, string?> readFile;
    private readonly HashSet<string> defines;
    private readonly List<UnitInfo> units = new();
    private readonly Dictionary<string, UnitInfo> unitsByName = new(StringComparer.Ordinal);
    private readonly HashSet<string> filesRead = new(StringComparer.OrdinalIgnoreCase);
    private readonly List<GlobalInfo> globals = new();
    private readonly List<HopperVariable> variables = new();
    private readonly Dictionary<string, string> strings = new(StringComparer.Ordinal);
    private readonly Queue<MethodInfo> toCompile = new();
    private readonly List<Emitter> functions = new();
    private readonly List<SourcePlace?> places = new();
    private string programDirectory = "";
    private readonly List<string> debugFiles = new();

    /// <summary>A debug build's LINE operand for a place: the file's number times 2048 plus the line.</summary>
    private int LineWordOf(SourcePlace place)
    {
        int file = debugFiles.FindIndex(f => string.Equals(f, place.File, StringComparison.OrdinalIgnoreCase));
        if (file < 0)
        {
            file = debugFiles.Count;
            debugFiles.Add(place.File);
        }
        if (file >= HopperSymbols.MaxFiles) throw Error(place, $"a debug build has room for {HopperSymbols.MaxFiles} source files");
        if (place.Line >= HopperSymbols.MaxLine) throw Error(place, $"a debug build has room for {HopperSymbols.MaxLine - 1} lines in a file");
        return file * HopperSymbols.MaxLine + place.Line;
    }

    private HopperCompiler(HopperOptions options)
    {
        this.options = options;
        readFile = options.ReadFile ?? (p => File.Exists(p) ? File.ReadAllText(p) : null);
        defines = new HashSet<string>(options.Defines, StringComparer.Ordinal);
    }

    /// <summary>Compiles the program in <paramref name="path"/> and every unit it uses.</summary>
    public static HopperResult Compile(string path, HopperOptions? options = null)
    {
        var result = new HopperResult();
        var compiler = new HopperCompiler(options ?? new HopperOptions());
        try
        {
            result.Hasm = compiler.Run(path);
        }
        catch (IOException ex)
        {
            result.Messages.Add(new HopperMessage(null, ex.Message));
            return result;
        }
        catch (HopperException ex)
        {
            result.Messages.Add(new HopperMessage(ex.Place, ex.Message));
            return result;
        }
        var assembled = Hopper.Hasm.Assemble(result.Hasm);
        if (!assembled.Success)
        {
            foreach (var m in assembled.Messages) result.Messages.Add(new HopperMessage(null, "vasm: " + m));
            return result;
        }
        result.Program = assembled.Program;
        foreach (var (offset, line) in assembled.Lines)
            if (compiler.places[line - 1] is { } place) result.Lines[offset] = place;
        foreach (var (name, offset) in assembled.Functions) result.Methods[name] = offset;
        int globalOffset = 0;
        foreach (var g in compiler.globals)
        {
            result.Globals.Add(new HopperGlobal(g.Label, (int)g.Type.Kind, globalOffset, g.Type.ToString()));
            globalOffset += g.Type.Slots * 2;
        }
        foreach (var unit in compiler.unitsByName.Values)
            foreach (var r in unit.Types.Values.OfType<RecordInfo>())
                if (r.Members != null)
                    result.Records[r.Type.ToString()] = r.Members.Values.OrderBy(m => m.Slot).Select(m => (m.Name, m.Slot, m.Type.ToString())).ToList();
        result.Variables.AddRange(compiler.variables);
        if (compiler.options.Debug)
        {
            result.Files.AddRange(compiler.debugFiles);
            result.Symbols = HopperSymbols.Write(result);
        }
        return result;
    }

    private static HopperException Error(SourcePlace? place, string message) => new(place, message);

    private string Run(string path)
    {
        programDirectory = Path.GetDirectoryName(Path.GetFullPath(path)) ?? "";
        var program = Read(Path.GetFullPath(path), null);
        if (!program.IsProgram) throw Error(new SourcePlace(path, 1, 1), "a program starts with 'program'");

        var entries = units.SelectMany(u => u.Methods.Values.SelectMany(l => l)).Where(m => m.Decl.IsEntry).ToList();
        if (entries.Count != 1)
            throw Error(new SourcePlace(path, 1, 1), entries.Count == 0 ? "the program has no entry point (Hopper())" : "more than one entry point");
        var entry = entries[0];
        entry.Queued = true;
        CompileMethod(entry, isEntry: true);
        while (toCompile.Count > 0 || constructors.Count > 0)
        {
            if (toCompile.Count > 0) CompileMethod(toCompile.Dequeue(), isEntry: false);
            else CompileConstructor(constructors.Dequeue());
        }
        return Output();
    }

    // ---- files and declarations ----

    private FileSyntax Read(string fullPath, SourcePlace? usedAt)
    {
        var text = readFile(fullPath);
        if (text == null) throw Error(usedAt, $"cannot read '{fullPath}'");
        filesRead.Add(fullPath);
        var tokens = new Lexer(fullPath, text, defines).Tokens();
        var file = new Parser(fullPath, tokens).ParseFile();

        var unit = new UnitInfo { Name = file.Name, File = file };
        if (unitsByName.ContainsKey(file.Name)) throw Error(new SourcePlace(fullPath, 1, 1), $"a second unit named '{file.Name}'");
        units.Add(unit);
        unitsByName[file.Name] = unit;

        // depth first: each used file is read before this file's declarations are taken
        foreach (var (usePath, place) in file.Uses)
        {
            var resolved = Resolve(usePath, Path.GetDirectoryName(fullPath) ?? "", place);
            if (!filesRead.Contains(resolved)) Read(resolved, place);
        }
        Declare(unit);
        return file;
    }

    private string Resolve(string usePath, string fromDirectory, SourcePlace place)
    {
        string withExtension = Path.HasExtension(usePath) ? usePath : usePath + ".hs";
        if (withExtension.StartsWith('/'))
        {
            var full = Path.GetFullPath(Path.Combine(options.Root, withExtension.TrimStart('/')));
            if (readFile(full) != null) return full;
        }
        else
        {
            foreach (var dir in new[] { fromDirectory, programDirectory })
            {
                var full = Path.GetFullPath(Path.Combine(dir, withExtension));
                if (readFile(full) != null) return full;
            }
        }
        throw Error(place, $"uses \"{usePath}\": no such file");
    }

    /// <summary>
    /// const byte[] X = { ... }: a global byte[N] (X its label), filled by the entry from a string of
    /// its bytes before Hopper() runs, which no statement may change.
    /// </summary>
    private void DeclareConstArray(UnitInfo unit, ConstDecl c)
    {
        if (c.Value is not ListLiteral list) throw Error(c.Value.Place, "a constant array's value is a list: { ... }");
        if (c.Type.Size != null) throw Error(c.Type.Place, "a constant array's size is its list's: T[], without a size");
        var element = Simple(c.Type.Name);
        if (element?.Kind is not (TypeKind.Byte or TypeKind.Char))
            throw Error(c.Type.Place, "a constant array's elements are byte or char");
        var saved = currentUnit;
        currentUnit = unit;
        string bytes = ListBytes(list);
        currentUnit = saved;
        var size = new IntLiteral(c.Place, bytes.Length);
        var decl = new GlobalDecl(c.Place, c.Name, c.Type with { Size = size }, null);
        var info = new GlobalInfo { Unit = unit, Decl = decl, Type = TypeOf(decl.Type, unit, allowSize: true), Label = unit.Name + "." + c.Name, Bytes = bytes };
        unit.ConstArrays[c.Name] = info;
        globals.Add(info);
    }

    private void Declare(UnitInfo unit)
    {
        var counts = new Dictionary<string, int>(StringComparer.Ordinal);
        foreach (var c in unit.File.Decls.OfType<ConstDecl>())
        {
            if (unit.Consts.ContainsKey(c.Name) || unit.ConstArrays.ContainsKey(c.Name)) throw Error(c.Place, $"'{c.Name}' is already declared");
            if (c.Type.IsArray)
            {
                DeclareConstArray(unit, c);
                continue;
            }
            unit.Consts[c.Name] = new ConstInfo { Unit = unit, Decl = c };
        }
        foreach (var t in unit.File.Decls.OfType<EnumDecl>())
        {
            if (unit.Types.ContainsKey(t.Name) || unit.Consts.ContainsKey(t.Name)) throw Error(t.Place, $"'{t.Name}' is already declared");
            unit.Types[t.Name] = new EnumInfo
            {
                Unit = unit, Decl = t, Type = HType.Named(t.IsFlags ? TypeKind.Flags : TypeKind.Enum, unit.Name, t.Name),
            };
        }
        foreach (var t in unit.File.Decls.OfType<DelegateDecl>())
        {
            if (unit.Types.ContainsKey(t.Name) || unit.Consts.ContainsKey(t.Name)) throw Error(t.Place, $"'{t.Name}' is already declared");
            unit.Types[t.Name] = new DelegateInfo { Unit = unit, Decl = t, Type = HType.Named(TypeKind.Delegate, unit.Name, t.Name) };
        }
        foreach (var t in unit.File.Decls.OfType<RecordDecl>())
        {
            if (unit.Types.ContainsKey(t.Name) || unit.Consts.ContainsKey(t.Name)) throw Error(t.Place, $"'{t.Name}' is already declared");
            unit.Types[t.Name] = new RecordInfo { Unit = unit, Decl = t, Type = HType.Named(TypeKind.Record, unit.Name, t.Name) };
        }
        foreach (var decl in unit.File.Decls)
        {
            switch (decl)
            {
                case GlobalDecl g:
                {
                    if (unit.Globals.ContainsKey(g.Name)) throw Error(g.Place, $"'{g.Name}' is already declared");
                    if (char.IsUpper(g.Name[0])) throw Error(g.Place, "a global's name must start with a lower-case letter (member variables must be private)");
                    var type = TypeOf(g.Type, unit, allowSize: true);
                    var info = new GlobalInfo { Unit = unit, Decl = g, Type = type, Label = unit.Name + "." + g.Name };
                    unit.Globals[g.Name] = info;
                    globals.Add(info);
                    break;
                }
                case MethodDecl m:
                {
                    var parameters = new List<ParamInfo>();
                    if (m.IsProperty && TypeUnits.Contains(unit.Name))
                    {
                        if (m.IsSetter) throw Error(m.Place, "a value type's property has no set");
                        parameters.Add(new ParamInfo("this", TypeOfUnit(unit.Name), false));
                    }
                    foreach (var p in m.Params)
                    {
                        if (parameters.Any(q => q.Name == p.Name)) throw Error(p.Place, $"a second parameter named '{p.Name}'");
                        var type = TypeOf(p.Type, unit, allowSize: false);
                        parameters.Add(new ParamInfo(p.Name, type, p.IsRef));
                    }
                    var result = m.Result == null ? HType.Void : TypeOf(m.Result, unit, allowSize: false);
                    if (!unit.Methods.TryGetValue(m.Name, out var list)) unit.Methods[m.Name] = list = new List<MethodInfo>();
                    foreach (var other in list)
                    {
                        if (other.Params.Count == parameters.Count &&
                            other.Params.Zip(parameters).All(z => z.First.Type.SameAs(z.Second.Type) && z.First.IsRef == z.Second.IsRef))
                            throw Error(m.Place, $"'{m.Name}' is already declared with these parameters");
                    }
                    counts[m.Name] = counts.GetValueOrDefault(m.Name) + 1;
                    string label = unit.Name + "." + m.Name + (counts[m.Name] > 1 ? "." + counts[m.Name] : "");
                    list.Add(new MethodInfo { Unit = unit, Decl = m, Params = parameters, Result = result, Label = label });
                    break;
                }
            }
        }
    }

    private static HType TypeOfUnit(string name) => name switch
    {
        "Bool" => HType.Bool,
        "Byte" => HType.Byte,
        "Char" => HType.Char,
        "Int" => HType.Int,
        "UInt" => HType.UInt,
        "Long" => HType.Long,
        "Float" => HType.Float,
        _ => HType.String,
    };

    private static HType? Simple(string name) => name switch
    {
        "bool" => HType.Bool,
        "byte" => HType.Byte,
        "char" => HType.Char,
        "uint" => HType.UInt,
        "int" => HType.Int,
        "long" => HType.Long,
        "float" => HType.Float,
        "string" => HType.String,
        "file" => HType.File,
        "directory" => HType.Directory,
        "type" => HType.TypeT,
        "variant" => HType.Variant,
        _ => null,
    };

    /// <summary>The enum or flags type a name (<c>Name</c> or <c>Unit.Name</c>) names, from <paramref name="unit"/>.</summary>
    private TypeInfo? FindType(string name, UnitInfo unit, SourcePlace place)
    {
        int dot = name.IndexOf('.');
        if (dot > 0)
        {
            return unitsByName.TryGetValue(name[..dot], out var owner) && owner.Types.TryGetValue(name[(dot + 1)..], out var qualified)
                ? qualified : null;
        }
        if (unit.Types.TryGetValue(name, out var mine)) return mine;
        var found = units.Where(u => u != unit && u.Types.ContainsKey(name)).ToList();
        if (found.Count > 1) throw Error(place, $"the type '{name}' is ambiguous");
        return found.Count == 1 ? found[0].Types[name] : null;
    }

    /// <summary>The enum's members and their values (each the one before plus 1 when not written).</summary>
    private Dictionary<string, long> MembersOf(EnumInfo e)
    {
        if (e.Members != null) return e.Members;
        var members = new Dictionary<string, long>(StringComparer.Ordinal);
        var saved = currentUnit;
        currentUnit = e.Unit;
        long next = 0;
        foreach (var (name, value, place) in e.Decl.Members)
        {
            if (members.ContainsKey(name)) throw Error(place, $"'{name}' is already a member of {e.Decl.Name}");
            if (value != null)
            {
                var f = Fold(value) ?? throw Error(value.Place, "a member's value is a constant");
                if (!(f.Type.IsNumeric || f.Type.SameAs(e.Type)) || f.Value is < 0 or > 65535)
                    throw Error(value.Place, "a member's value is a uint");
                next = f.Value;
            }
            if (next > 65535) throw Error(place, "a member's value is a uint");
            members[name] = next++;
        }
        currentUnit = saved;
        e.Members = members;
        return members;
    }

    /// <summary>The record's members, laid out: a slot each, two for a long; at most 127 slots.</summary>
    private Dictionary<string, RecordMember> MembersOf(RecordInfo r)
    {
        if (r.Members != null) return r.Members;
        if (r.Busy) throw Error(r.Decl.Place, $"the record '{r.Decl.Name}' contains itself");
        r.Busy = true;
        var members = new Dictionary<string, RecordMember>(StringComparer.Ordinal);
        int slot = 0;
        foreach (var (typeSyntax, name, place) in r.Decl.Members)
        {
            if (members.ContainsKey(name)) throw Error(place, $"'{name}' is already a member of {r.Decl.Name}");
            var type = TypeOf(typeSyntax, r.Unit, allowSize: true);
            if (type.Kind == TypeKind.Array && type.Size == 0) throw Error(place, "an array member is T[N], with a size");
            if (type.Kind == TypeKind.Record) MembersOf((RecordInfo)FindType(type.Name!, r.Unit, place)!);
            members[name] = new RecordMember(name, type, slot);
            slot += type.Slots;
        }
        if (slot > 127) throw Error(r.Decl.Place, $"the record '{r.Decl.Name}' is larger than 255 bytes");
        r.Slots = slot;
        r.Members = members;
        r.Busy = false;
        return members;
    }

    /// <summary>The delegate type's parameters and result.</summary>
    private DelegateInfo SignatureOf(HType t)
    {
        var d = (DelegateInfo)unitsByName[t.UnitName].Types[t.Name![(t.Name!.IndexOf('.') + 1)..]];
        if (d.Params != null) return d;
        var parameters = new List<ParamInfo>();
        foreach (var p in d.Decl.Params)
        {
            var type = TypeOf(p.Type, d.Unit, allowSize: false);
            parameters.Add(new ParamInfo(p.Name, type, p.IsRef));
        }
        d.Result = d.Decl.Result == null ? HType.Void : TypeOf(d.Decl.Result, d.Unit, allowSize: false);
        d.Params = parameters;
        return d;
    }

    private RecordInfo RecordOf(HType t) => (RecordInfo)unitsByName[t.UnitName].Types[t.Name![(t.Name!.IndexOf('.') + 1)..]];

    private HType TypeOf(TypeSyntax t, UnitInfo unit, bool allowSize)
    {
        if (t.DictionaryKey != null)
        {
            var key = TypeOf(t.DictionaryKey, unit, allowSize: false);
            if (key.Kind is not (TypeKind.String or TypeKind.Bool or TypeKind.Byte or TypeKind.Char or TypeKind.UInt or TypeKind.Int
                or TypeKind.Type or TypeKind.Enum or TypeKind.Flags or TypeKind.Delegate))
                throw Error(t.Place, $"a dictionary's keys are string, bool, byte, char, uint, int, type, an enum, flags or a delegate, not {key}");
            if (t.ListElement!.IsArray) throw Error(t.Place, "a dictionary's values are not arrays");
            var value = TypeOf(t.ListElement, unit, allowSize: false);
            if (value.Kind == TypeKind.Array) throw Error(t.Place, "a dictionary's values are not arrays");
            return t.IsArray ? throw Error(t.Place, "an array's elements are not dictionaries") : HType.DictionaryOf(key, value);
        }
        if (t.ListElement != null)
        {
            if (t.ListElement.IsArray) throw Error(t.Place, "a list's elements are not arrays");
            var element = TypeOf(t.ListElement, unit, allowSize: false);
            if (element.Kind == TypeKind.Array) throw Error(t.Place, "a list's elements are not arrays");
            var list = HType.ListOf(element);
            return t.IsArray ? throw Error(t.Place, "an array's elements are not lists") : list;
        }
        var simple = Simple(t.Name) ?? FindType(t.Name, unit, t.Place)?.Type
            ?? throw Error(t.Place, $"the type '{t.Name}' is not supported yet");
        if (!t.IsArray) return simple;
        if (simple.Kind is not (TypeKind.Bool or TypeKind.Byte or TypeKind.Char or TypeKind.UInt or TypeKind.Int or TypeKind.Type or TypeKind.Enum or TypeKind.Flags or TypeKind.Delegate))
            throw Error(t.Place, $"an array's elements are bool, byte, char, uint, int or type, not {simple}");
        int size = 0;
        if (t.Size != null)
        {
            if (!allowSize) throw Error(t.Place, "a parameter or result is T[], without a size");
            var saved = currentUnit;
            currentUnit = unit;
            var f = Fold(t.Size) ?? throw Error(t.Size.Place, "an array's size is a constant");
            currentUnit = saved;
            if (!f.Type.IsNumeric || f.Value < 1 || f.Value > 32767) throw Error(t.Size.Place, "an array's size is 1 to 32767");
            size = (int)f.Value;
        }
        return HType.ArrayOf(simple, size);
    }

    private static ElementType ElementOf(HType array) =>
        array.Element!.Kind is TypeKind.UInt or TypeKind.Int or TypeKind.Type or TypeKind.Enum or TypeKind.Flags or TypeKind.Delegate
            ? ElementType.Word : ElementType.Byte;

    // ---- the output ----

    private string StringLabel(string text)
    {
        if (!strings.TryGetValue(text, out var label))
        {
            label = "Str." + (strings.Count + 1);
            strings[text] = label;
        }
        return label;
    }

    private string Output()
    {
        var sb = new StringBuilder();
        void Line(string text)
        {
            sb.Append(text).Append('\n');
            places.Add(null);
        }
        Line("; made by the Hopper compiler");
        // a library unit's word or long global that nothing compiled names (and no initialiser sets) takes no room
        string library = Path.GetFullPath(Path.Combine(options.Root, "Source")) + Path.DirectorySeparatorChar;
        globals.RemoveAll(g => g.Unit.File.Path.StartsWith(library, StringComparison.Ordinal) && !g.Type.IsObject && g.Decl.Init == null
            && !functions.Any(f => f.Mentions(g.Label)));
        if (globals.Count > 0)
        {
            Line(".GLOBALS");
            foreach (var g in globals) Line((g.Type.Slots == 2 ? "    long " : "    word ") + g.Label);
        }
        var records = units.SelectMany(u => u.Types.Values.OfType<RecordInfo>()).Where(r => r.Used).ToList();
        if (strings.Count > 0 || records.Count > 0)
        {
            Line(".DATA");
            foreach (var (text, label) in strings) Line(label + " " + Quote(text));
            // a record's descriptor: its slots, then each slot's kind (0 a word, 1 and 2 a long, 3 an object)
            foreach (var r in records)
            {
                var kinds = new int[r.Slots];
                foreach (var m in r.Members!.Values)
                {
                    if (m.Type.Slots == 2) { kinds[m.Slot] = 1; kinds[m.Slot + 1] = 2; }
                    else if (m.Type.IsObject) kinds[m.Slot] = 3;
                }
                Line("    byte " + r.Descriptor + " " + string.Join(", ", new[] { r.Slots }.Concat(kinds)));
            }
        }
        for (int i = 0; i < functions.Count; i++) functions[i].Write(sb, isMain: i == 0, places);
        return sb.ToString();
    }

    private static string Quote(string text)
    {
        var sb = new StringBuilder("\"");
        foreach (char c in text)
        {
            sb.Append(c switch
            {
                '\\' => "\\\\",
                '"' => "\\\"",
                '\n' => "\\n",
                '\r' => "\\r",
                '\t' => "\\t",
                _ => c.ToString(),
            });
        }
        return sb.Append('"').ToString();
    }
}

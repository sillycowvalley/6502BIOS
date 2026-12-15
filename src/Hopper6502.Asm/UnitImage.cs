namespace Hopper6502.Asm;

/// <summary>
/// Pre-built units for the board's assembler (Applets/Asm; the format is in Docs/AsmUnits.md):
/// one unit file assembled as the board's asm assembles it (<see cref="AssemblerOptions.AsTheBoard"/>:
/// each method optimised on its own by <see cref="BoardOptimiser"/>, an inline method's body as written),
/// kept as its declarations with their values, and each method's, string's and
/// array's bytes with the places that take an address (relocations) and what it uses, in the
/// order the build first uses them. asm loads one instead of reading the unit's source when the
/// source's size and checksum and the symbols its conditions look at still match.
/// </summary>
public static class UnitImage
{
    /// <summary>The format's version (the third byte).</summary>
    public const int Version = 3;

    /// <summary>The most names an image may hold (asm's translation table).</summary>
    public const int MaxNames = 512;

    // the events and records in an image's block (Docs/AsmUnits.md)
    private const byte Decl = 0xF0, Uses = 0xF1, End = 0xF4;
    private const byte Prebuilt = 0x10, StateKnown = 2;   // Names.Flag.Prebuilt, Names.State.Known
    private const byte KindUnit = 1, KindConst = 2, KindMember = 3, KindMethod = 4, KindString = 5, KindArray = 6;
    private const byte FormWord = 0, FormLow = 1, FormHigh = 2;
    private const int MaxTargets = 255;

    /// <summary>
    /// The smallest source given an image: below it, asm reads the source faster than it looks up,
    /// reads and checks an image, and every file more on the card slows every lookup.
    /// </summary>
    public const int MinSource = 10000;

    /// <summary>
    /// The smallest C runtime unit (/usr/include/c) given an image: C programs read the runtime's
    /// math units together, and their images take less of asm's room than their sources.
    /// </summary>
    public const int MinCSource = 5000;

    /// <summary>
    /// Whether Install /usr gives the unit at <paramref name="boardPath"/>, of <paramref name="size"/>
    /// bytes, a pre-built image: one of at least <see cref="MinSource"/> bytes, or a C runtime
    /// unit of at least <see cref="MinCSource"/>.
    /// </summary>
    public static bool WantsImage(string boardPath, int size) =>
        size >= (boardPath.StartsWith("/usr/include/c/", StringComparison.Ordinal) ? MinCSource : MinSource);

    /// <summary>
    /// The most units an image may depend on (asm keeps their paths and checksums while it reads
    /// the image).
    /// </summary>
    public const int MaxDeps = 8;

    /// <summary>
    /// A unit's path on the board, as asm opens it, for one in this repository: Applets/System's in
    /// /usr/include/system, Interface's in /usr/include/interface, the C runtime's in
    /// /usr/include/c, in lower case (a name over 15 characters loses its ".asm", as Install /usr
    /// sends it). Any other path is the board's already.
    /// </summary>
    public static string BoardPath(string path)
    {
        string p = path.Replace('\\', '/');
        string folder = Path.GetFileName(Path.GetDirectoryName(p) ?? "") ?? "";
        string? to = folder switch { "System" => "system", "Interface" => "interface", "Runtime" => "c", _ => null };
        if (to == null) return p;
        string name = Path.GetFileName(p).ToLowerInvariant();
        if (name.Length > 15 && name.EndsWith(".asm", StringComparison.Ordinal)) name = name[..^4];
        return "/usr/include/" + to + "/" + name;
    }

    /// <summary>The list of the units with images (asm looks for no other image).</summary>
    public const string IndexPath = "/usr/lib/images";

    /// <summary>Where units are on the board, and where their images go.</summary>
    public const string IncludeFolder = "/usr/include", LibFolder = "/usr/lib";

    /// <summary>
    /// The list asm reads from <see cref="IndexPath"/>: how many (1), then each unit's path on the
    /// board in lower case (its length, its characters): "/usr/include/system/float.asm".
    /// </summary>
    public static byte[] Index(IEnumerable<string> boardPaths)
    {
        var paths = boardPaths.ToList();
        if (paths.Count > 255) throw new ArgumentException("more than 255 units");
        var bytes = new List<byte> { (byte)paths.Count };
        foreach (string p in paths)
        {
            if (p.Length > 127) throw new ArgumentException("a path too long: " + p);
            bytes.Add((byte)p.Length);
            bytes.AddRange(System.Text.Encoding.ASCII.GetBytes(p));
        }
        return bytes.ToArray();
    }

    /// <summary>
    /// The image's path on the board for a unit's (a .asm file in /usr/include, in lower case), or
    /// null if it cannot have one: "/usr/include/system/float.asm" gives "/usr/lib/system/float.u".
    /// </summary>
    public static string? ImagePath(string unitBoardPath) =>
        unitBoardPath.StartsWith(IncludeFolder + "/", StringComparison.Ordinal) && unitBoardPath.EndsWith(".asm", StringComparison.Ordinal)
            ? LibFolder + unitBoardPath[IncludeFolder.Length..^4] + ".u" : null;

    /// <summary>
    /// The unit a unit in this repository is built with (<see cref="Build"/>'s context), as the
    /// board's mku builds it: the C runtime's (Applets/C/Runtime) with CZP, every other's with
    /// System's Definitions. A unit uses whatever else it needs.
    /// </summary>
    public static List<string> ContextFor(string unitPath)
    {
        string full = Path.GetFullPath(unitPath);
        string? dir = Path.GetDirectoryName(full);
        while (dir != null && !Directory.Exists(Path.Combine(dir, "Applets", "System"))) dir = Path.GetDirectoryName(dir);
        if (dir == null) return new List<string>();
        string runtime = Path.Combine(dir, "Applets", "C", "Runtime");
        bool c = full.StartsWith(runtime + Path.DirectorySeparatorChar, StringComparison.Ordinal);
        return new List<string> { c ? Path.Combine(runtime, "CZP.asm") : Path.Combine(dir, "Applets", "System", "Definitions.asm") };
    }

    /// <summary>
    /// A source's size and checksum as asm works them out: two 16-bit sums, A of the bytes and
    /// B of each A, as the bytes go by.
    /// </summary>
    public static (int Size, int A, int B) Checksum(byte[] source)
    {
        int a = 0, b = 0;
        foreach (byte x in source)
        {
            a = (a + x) & 0xFFFF;
            b = (b + a) & 0xFFFF;
        }
        return (source.Length, a, b);
    }

    /// <summary>
    /// Builds the image of the unit in <paramref name="unitPath"/> (its source as the board has
    /// it: <paramref name="source"/>, LF line ends). Returns null, with the reason, for a unit
    /// asm should go on reading from its source.
    /// </summary>
    /// <paramref name="context"/> are units read before it (full paths), so it finds what it uses
    /// without a <c>uses</c> (System units count on the program's Definitions): an image never
    /// depends on them, as a name it does not qualify must be its own unit's.
    public static byte[]? Build(string unitPath, byte[] source, IEnumerable<string> context, out string? why,
        Func<string, string?>? readFile = null, Func<string, string>? boardPath = null)
    {
        try
        {
            why = null;
            return new Builder(unitPath, source, context.ToList(), readFile, boardPath ?? BoardPath).Build();
        }
        catch (Refused e)
        {
            why = e.Message;
            return null;
        }
    }

    private sealed class Refused : Exception
    {
        public Refused(string why) : base(why) { }
    }

    private sealed record Reloc(int Offset, byte Form, int Addend, object? Target);

    private sealed class Body
    {
        public byte[] Code = Array.Empty<byte>();
        public int Nodes;
        public List<Reloc> Relocs = new();
        public List<object> Uses = new();
        public int Offset;                   // in the block
    }

    private sealed class Builder
    {
        private readonly string unitPath;
        private readonly byte[] source;
        private readonly Func<string, string?>? readFile;
        private readonly List<string> contextUnits;
        private readonly List<string> names = new();
        private readonly Dictionary<string, int> nameIndex = new(StringComparer.Ordinal);
        private readonly List<(string unit, string name)> targets = new();
        private Model model = null!;
        private UnitInfo unit = null!;
        private CompileContext context = null!;

        private readonly Func<string, string> boardPath;
        private Func<string, string?> read = null!;
        private readonly HashSet<SourceFile> depFiles = new();
        private readonly HashSet<ConstInfo> depConsts = new();
        private readonly HashSet<(string, string)> depMembers = new();

        public Builder(string unitPath, byte[] source, List<string> contextUnits, Func<string, string?>? readFile, Func<string, string> boardPath)
        {
            this.boardPath = boardPath;
            this.unitPath = unitPath;
            this.contextUnits = contextUnits;
            this.source = source;
            this.readFile = readFile;
        }

        private int Name(string n)
        {
            if (!nameIndex.TryGetValue(n, out int i))
            {
                i = names.Count;
                names.Add(n);
                nameIndex[n] = i;
            }
            return i;
        }

        private int Target(object t)
        {
            var key = t switch
            {
                MethodInfo m => (m.Unit.Name, m.Name),
                ConstInfo c => (c.Unit.Name, c.FullName[(c.Unit.Name.Length + 1)..]),
                _ => throw new Refused("an unexpected reference"),
            };
            int i = targets.IndexOf(key);
            if (i < 0)
            {
                i = targets.Count;
                targets.Add(key);
                if (targets.Count > MaxTargets) throw new Refused($"more than {MaxTargets} methods and data referred to");
            }
            return i;
        }

        public byte[] Build()
        {
            // a host program that uses the unit, with the symbols asm starts with
            string folder = Path.GetDirectoryName(unitPath) ?? ".";
            string hostPath = Path.Combine(folder, "unitimage-host-program.asm");
            string full = Path.GetFullPath(unitPath);
            var hostText = new System.Text.StringBuilder("program UnitImageHost\n{\n#define CPU_65C02S\n");
            foreach (string c in contextUnits)
                if (!string.Equals(Path.GetFullPath(c), full, StringComparison.OrdinalIgnoreCase)) hostText.Append("uses \"" + Path.GetFullPath(c) + "\"\n");
            hostText.Append("uses \"" + Path.GetFileName(unitPath) + "\"\nHopper()\n{\n}\n}\n");
            string host = hostText.ToString();
            string? Read(string p) =>
                p == hostPath ? host
                : string.Equals(Path.GetFullPath(p), full, StringComparison.Ordinal) ? System.Text.Encoding.ASCII.GetString(source)
                : readFile != null ? readFile(p) : File.Exists(p) ? File.ReadAllText(p) : null;
            var messages = new List<AsmMessage>();
            read = Read;
            var pre = new Preprocessor(new AssemblerOptions().Defines, messages, Read);
            pre.Process(hostPath);
            if (messages.Any(m => !m.IsWarning)) throw new Refused(messages.First(m => !m.IsWarning).ToString());
            var file = pre.Files.FirstOrDefault(f => string.Equals(f.Path, full, StringComparison.Ordinal))
                ?? pre.Files.ElementAtOrDefault(1) ?? throw new Refused("the unit was not read");
            var trace = pre.Traces[file.Path];

            // the symbols its conditions look at must not be changed by it or by what it uses
            var changed = new HashSet<string>(StringComparer.Ordinal);
            var seen = new HashSet<string>(StringComparer.Ordinal);
            void Changes(string path)
            {
                if (!seen.Add(path) || !pre.Traces.TryGetValue(path, out var t)) return;
                foreach (var e in t.Events)
                {
                    if (e.Kind == TraceKind.Uses) Changes(e.Path!);
                    else changed.Add(e.Text);
                }
            }
            Changes(file.Path);
            foreach (var (name, _) in trace.Tests)
            {
                if (changed.Contains(name)) throw new Refused($"it looks at {name}, which it or a unit it uses defines or undefines");
            }

            model = new Model();
            var parser = new DeclarationParser(model, messages) { Embed = (_, _, _) => throw new Refused("embed") };
            foreach (var f in pre.Files) parser.Parse(f, Lexer.Tokenise(f, messages));
            if (messages.Any(m => !m.IsWarning)) throw new Refused(messages.First(m => !m.IsWarning).ToString());
            Assembler.EvaluateEnums(model, messages);
            if (messages.Any(m => !m.IsWarning)) throw new Refused(messages.First(m => !m.IsWarning).ToString());
            unit = model.Units.Values.FirstOrDefault(u => u.File == file) ?? throw new Refused("the file declares no unit");
            if (unit.IsProgram) throw new Refused("a program");
            if (unit.IsBanked) throw new Refused("a bank unit");
            if (model.Units.Values.Count(u => u.File == file) != 1) throw new Refused("more than one unit in the file");
            context = NewContext();
            if (model.Methods.Values.Any(m => m.Unit == unit && m.Tokens.Skip(m.BodyStart).Any(t => t.Text.Contains("EmulatorPCL"))))
                throw new Refused("BIT ZP.EmulatorPCL (RELEASE drops it)");

            // the constants that depend on an address: never cached (as in a build, where they are
            // worked out before the addresses are known)
            foreach (var c in model.Constants.Values.Where(c => !c.IsData && c.Value != null))
            {
                try { new NameResolver(model, c.Unit).Evaluate(c); }
                catch (DeferredValueException) { addressed.Add(c); }
                catch (AsmException) { }
            }

            // every address in the model, distinct, so a reference can be moved alone
            int next = 0x2000;
            foreach (var m in model.Methods.Values) { m.Address = next; next += 0x31; }
            foreach (var c in model.Constants.Values.Where(c => c.IsData)) { context.DataAddresses[c] = next; next += 0x31; }

            // the declarations in the order asm makes them, with the uses and #defines between them
            var decls = new List<(int line, int column, object item)>();
            foreach (var c in model.Constants.Values.Where(c => c.Unit == unit)) decls.Add((c.Token.Line, c.Token.Column, c));
            foreach (var e in model.Enums.Values.Where(e => e.Unit == unit))
                foreach (var (member, _) in e.Members) decls.Add((member.Line, member.Column, (e, member.Text)));
            foreach (var m in model.Methods.Values.Where(m => m.Unit == unit)) decls.Add((m.Token.Line, m.Token.Column, m));
            decls.Sort((x, y) => x.line != y.line ? x.line.CompareTo(y.line) : x.column.CompareTo(y.column));

            var bodies = new List<(Body body, object owner)>();
            var block = new List<byte>();
            fixes.Clear();
            int d = 0;
            Declaration(block, KindUnit, unit.Name, 0, 0, 0, unit.Name);
            foreach (var e in trace.Events)
            {
                for (; d < decls.Count && decls[d].line < e.Line; d++) Record(block, decls[d].item, bodies);
                switch (e.Kind)
                {
                    case TraceKind.Define or TraceKind.Undef: throw new Refused("it #defines or #undefs a symbol");
                    default:
                        if (e.Text.Length > 120) throw new Refused("a long uses path");
                        block.Add(Uses); block.Add((byte)e.Text.Length);
                        foreach (char ch in e.Text) block.Add((byte)ch);
                        Word(block, 0);                                     // asm puts the unit's tokens here
                        break;
                }
            }
            for (; d < decls.Count; d++) Record(block, decls[d].item, bodies);
            block.Add(End);

            // the target table (every reference numbered first), then the bodies
            foreach (var (body, _) in bodies)
            {
                foreach (var r in body.Relocs) if (r.Target != null) Target(r.Target);
                foreach (var u in body.Uses) Target(u);
            }
            int table = block.Count;
            foreach (var (u, n) in targets) { NameWord(block, u); NameWord(block, n); }
            foreach (var (body, _) in bodies)
            {
                if (body.Relocs.Count > 255 || body.Uses.Count > 255) throw new Refused("a method with too many references");
                body.Offset = block.Count;
                int bytes = body.Offset + 9, relocs = bytes + body.Code.Length, uses = relocs + 1 + 6 * body.Relocs.Count + 2;
                Word(block, body.Code.Length);
                block.Add((byte)body.Nodes);
                PointerWord(block, table);
                PointerWord(block, relocs);
                PointerWord(block, uses);
                block.AddRange(body.Code);
                block.Add((byte)body.Relocs.Count);
                int done = 0;                                               // each: the bytes before it
                foreach (var r in body.Relocs.OrderBy(r => r.Offset))
                {
                    if (r.Offset < done) throw new Refused("relocations that overlap");
                    Word(block, r.Offset - done);
                    block.Add(r.Form);
                    Word(block, r.Addend);
                    block.Add((byte)Target(r.Target!));
                    done = r.Offset + (r.Form == FormWord ? 2 : 1);
                }
                Word(block, body.Code.Length - done);
                block.Add((byte)body.Uses.Count);
                foreach (var u in body.Uses) block.Add((byte)Target(u));
            }
            // the bodies' places in their declarations (bodies were numbered in declaration order)
            for (int i = 0; i < bodyAt.Count; i++)
            {
                block[bodyAt[i]] = (byte)bodies[i].body.Offset;
                block[bodyAt[i] + 1] = (byte)(bodies[i].body.Offset >> 8);
            }
            // the names' numbers, now that every name is numbered
            foreach (var (at, n) in nameAt)
            {
                int i = Name(n);
                block[at] = (byte)i; block[at + 1] = (byte)(i >> 8);
            }
            if (names.Count > MaxNames) throw new Refused($"more than {MaxNames} names");
            if (block.Count > 0x7FFF) throw new Refused("too big");

            // the header
            var image = new List<byte> { (byte)'H', (byte)'U', Version };
            var (size, a, b) = Checksum(source);
            if (size > 0xFFFF) throw new Refused("the source is too big");
            Word(image, size); Word(image, a); Word(image, b);
            // the units it depends on, in the order they were read, and the symbols their
            // conditions looked at after the unit's own
            var deps = pre.Files.Where(f => depFiles.Contains(f)).ToList();
            var tests = new List<(string, bool)>();
            foreach (var t in trace.Tests.Concat(deps.SelectMany(d => pre.Traces[d.Path].Tests)))
                if (!tests.Any(x => x.Item1 == t.Name)) tests.Add(t);
            if (tests.Count > 255) throw new Refused("too many symbols looked at");
            image.Add((byte)tests.Count);
            foreach (var (n, state) in tests)
            {
                image.Add(state ? (byte)1 : (byte)0);
                image.Add((byte)n.Length);
                foreach (char ch in n) image.Add((byte)ch);
            }
            if (deps.Count > MaxDeps) throw new Refused($"more than {MaxDeps} units it depends on");
            image.Add((byte)deps.Count);
            foreach (var dep in deps)
            {
                string path = boardPath(dep.Path);
                if (path.Length > 127) throw new Refused("a long path: " + path);
                image.Add((byte)path.Length);
                foreach (char ch in path) image.Add((byte)ch);
                string text = read(dep.Path) ?? throw new Refused("cannot read " + dep.Path);
                var (dSize, dA, dB) = Checksum(System.Text.Encoding.ASCII.GetBytes(text.Replace("\r", "")));
                Word(image, dSize); Word(image, dA); Word(image, dB);
            }
            Word(image, names.Count);
            foreach (string n in names)
            {
                if (n.Length is 0 or > 255) throw new Refused("a name too long");
                image.Add((byte)n.Length);
                foreach (char ch in n) image.Add((byte)ch);
            }
            Word(image, block.Count);
            image.AddRange(block);
            Word(image, fixes.Count);
            foreach (int f in fixes) Word(image, f);
            return image.ToArray();
        }

        // the words asm fixes as it loads the block: a name's number (0x8000 + where) becomes the
        // name's entry, any other word (where) becomes an address in the token store
        private readonly List<int> fixes = new();
        private readonly List<int> bodyAt = new();
        private readonly List<(int at, string name)> nameAt = new();

        private static void Word(List<byte> to, int v) { to.Add((byte)v); to.Add((byte)(v >> 8)); }

        private void NameWord(List<byte> block, string name)
        {
            fixes.Add(0x8000 | block.Count);
            nameAt.Add((block.Count, name));
            Name(name);
            Word(block, 0);
        }

        private void PointerWord(List<byte> block, int offset)
        {
            fixes.Add(block.Count);
            Word(block, offset);
        }

        // a declaration event: the kind, the name, then the declaration's bytes from dTok on
        // (dTok, dValue, dState, dName) as asm keeps them
        private void Declaration(List<byte> block, byte kind, string name, int body, long value, byte state, string declName, bool hasBody = false)
        {
            block.Add(Decl);
            block.Add(kind);
            NameWord(block, name);
            if (hasBody) { bodyAt.Add(block.Count); PointerWord(block, 0); } else Word(block, 0);
            for (int i = 0; i < 4; i++) block.Add((byte)(value >> (8 * i)));
            block.Add(state);
            NameWord(block, declName);
        }

        private readonly List<ConstInfo> addressed = new();

        private void Forget() { foreach (var c in addressed) c.Cached = null; }

        private readonly HashSet<ConstInfo> checkedConsts = new();

        // a name written without its unit must be its own unit's (else what it means depends on the
        // program); the constants it uses are looked at too
        private void CheckNames(Expr e, UnitInfo u, string where)
        {
            switch (e)
            {
                case NameExpr n:
                {
                    object found;
                    try { found = new NameResolver(model, u).Lookup(n.Start); }
                    catch (AsmException ex) { throw new Refused(where + ": " + ex.Message); }
                    UnitInfo? of = found switch { ConstInfo c => c.Unit, MethodInfo m => m.Unit, _ => null };
                    if (of != null && of != u && !n.Start.Text.Contains('.'))
                        throw new Refused($"{where}: '{n.Start.Text}' is {of.Name}'s, without its unit");
                    if (found is ConstInfo k && !k.IsData && k.Value != null && checkedConsts.Add(k)) CheckNames(k.Value, k.Unit, k.FullName);
                    break;
                }
                case UnaryExpr un: CheckNames(un.Operand, u, where); break;
                case BinaryExpr b: CheckNames(b.Left, u, where); CheckNames(b.Right, u, where); break;
            }
        }

        private CompileContext NewContext() => new()
        {
            Model = model, Cpu = CpuKind.Wdc65C02S, Defines = new HashSet<string>(StringComparer.Ordinal), IsApplet = true,
            ValueFrom = Dep, Inlined = m => DepUnit(m.Unit),
        };

        // ---- what the image depends on: the units whose constants, enum members and inline
        // methods its values and bytes take, and theirs in turn (as mku marks them) ----

        private void DepUnit(UnitInfo u)
        {
            if (u != unit) depFiles.Add(u.File);
        }

        private void Dep(object o)
        {
            switch (o)
            {
                case ConstInfo c: DepConst(c); break;
                case (EnumInfo e, string member): DepMember(e, member); break;
            }
        }

        private void DepConst(ConstInfo c)
        {
            if (c.IsData || !depConsts.Add(c)) return;
            DepUnit(c.Unit);
            if (c.Value != null) DepNames(c.Value, c.Unit);
        }

        // a member's value: its expression, or the nearest one before it (asm walks back to it)
        private void DepMember(EnumInfo e, string member)
        {
            if (!depMembers.Add((e.FullName, member))) return;
            DepUnit(e.Unit);
            int i = e.Members.FindIndex(x => x.name.Text == member);
            for (; i >= 0; i--)
            {
                if (e.Members[i].value is { } value) { DepNames(value, e.Unit); break; }
            }
        }

        private void DepNames(Expr x, UnitInfo u)
        {
            switch (x)
            {
                case NameExpr n:
                {
                    object found;
                    try { found = new NameResolver(model, u) { ValueFrom = Dep }.Lookup(n.Start); }
                    catch (AsmException) { return; }
                    if (found is ConstInfo k) DepConst(k);
                    break;
                }
                case UnaryExpr un: DepNames(un.Operand, u); break;
                case BinaryExpr b: DepNames(b.Left, u); DepNames(b.Right, u); break;
            }
        }

        // a declaration's event (and its body)
        private void Record(List<byte> block, object item, List<(Body, object)> bodies)
        {
            string Short(string fullName) => fullName[(unit.Name.Length + 1)..];
            switch (item)
            {
                case ConstInfo c when !c.IsData:
                {
                    CheckNames(c.Value!, c.Unit, c.FullName);
                    if (addressed.Contains(c)) throw new Refused($"constant {c.FullName} depends on an address");
                    DepConst(c);
                    long v;
                    try { v = new NameResolver(model, c.Unit).Evaluate(c); }
                    catch (DeferredValueException) { throw new Refused($"constant {c.FullName} depends on an address"); }
                    catch (AsmException e) { throw new Refused(e.Message); }
                    Declaration(block, KindConst, Short(c.FullName), 0, v, StateKnown, Short(c.FullName));
                    break;
                }
                case ConstInfo c:
                {
                    if (c.LabelTableType != null) throw new Refused("a label table");
                    var body = DataBody(c);
                    bodies.Add((body, c));
                    Declaration(block, c.StringBytes != null ? KindString : KindArray, Short(c.FullName), 0,
                        (long)body.Code.Length << 16, (byte)(Prebuilt | (c.ElementSize == 2 ? 0x08 : 0)), Short(c.FullName), true);
                    break;
                }
                case (EnumInfo e, string member):
                    foreach (var (tok, value) in e.Members) if (tok.Text == member && value != null) CheckNames(value, e.Unit, e.FullName);
                    DepMember(e, member);
                    Declaration(block, KindMember, member, 0, e.Values[member], StateKnown, e.Name);
                    break;
                case MethodInfo m:
                {
                    var body = MethodBody(m);
                    bodies.Add((body, m));
                    Declaration(block, KindMethod, m.Name, 0, (long)body.Code.Length << 16,
                        (byte)(Prebuilt | (m.IsInline ? 0x01 : 0) | (m.NoOptimise ? 0x04 : 0)), m.Name, true);
                    break;
                }
            }
        }

        // a long branch or jump in a method's body: a reference to the method itself (an inline
        // method's copy is not where the method is)
        private static object Self(MethodInfo m) =>
            m.IsInline ? throw new Refused($"{m.FullName}: an inline method with a long branch") : m;

        private Body MethodBody(MethodInfo m)
        {
            // compiled as a build compiles it: before any address is known
            var ctx = NewContext();
            var placed = model.Methods.Values.ToDictionary(x => x, x => x.Address);
            foreach (var x in model.Methods.Values) x.Address = -1;
            Forget();
            List<Node> code;
            try
            {
                code = m.IsInline ? MethodCompiler.CompileInline(ctx, m) : MethodCompiler.Compile(ctx, m);
                if (!m.IsInline && !m.NoOptimise) BoardOptimiser.Optimise(code);   // as asm and mku compile it
                Optimiser.Relax(code, true, null);
            }
            catch (AsmException e) { throw new Refused($"{m.FullName}: {e.Message}"); }
            finally
            {
                foreach (var kv in placed) kv.Key.Address = kv.Value;
                Forget();
            }
            foreach (var kv in context.DataAddresses) ctx.DataAddresses[kv.Key] = kv.Value;
            foreach (var n in code)
            {
                if (n is InstructionNode { Operand: { } op }) CheckNames(op, n.Unit, m.FullName);
                if (n is BranchNode { ZeroPage: { } zp }) CheckNames(zp, n.Unit, m.FullName);
                if (n is CallNode call && call.Method.Unit != n.Unit && !call.Source.Text.Contains('.'))
                    throw new Refused($"{m.FullName}: calls {call.Method.FullName} without its unit");
            }
            var body = new Body();
            foreach (var u in ctx.Used) body.Uses.Add(u);
            foreach (var u in ctx.DataUsedList) body.Uses.Add(u);
            body.Nodes = code.Count(n => n.Size > 0);

            // lay it out at m.Address (an inline method's copy wherever it goes: also there)
            int origin = m.Address;
            var labels = new Dictionary<int, int>();
            int at = origin;
            foreach (var n in code)
            {
                n.Address = at;
                if (n is LabelNode l) labels[l.Id] = at;
                at += n.Size;
            }
            foreach (var n in code) if (n is BranchNode { Long: true, JumpLabel: int jl } lb) labels[jl] = lb.Address + lb.ShortSize;
            var memory = new byte[0x10000];
            foreach (var n in code)
            {
                try { Linker.Encode(n, labels, memory, ctx); }
                catch (AsmException e) { throw new Refused($"{m.FullName}: {e.Message}"); }
            }
            body.Code = memory[origin..at];
            foreach (var n in code)
            {
                int o = n.Address - origin;
                switch (n)
                {
                    case SwitchTableNode:
                        throw new Refused($"{m.FullName}: a switch jump table");
                    case CallNode c:
                        body.Relocs.Add(new Reloc(o + 1, FormWord, 0, c.Method));
                        break;
                    case JumpNode { Long: true } j:
                        body.Relocs.Add(new Reloc(o + 1, FormWord, labels[j.Target] - origin, Self(m)));
                        break;
                    case BranchNode b:
                        if (b.IsBitBranch) Constant(b.ZeroPage!, n.Unit, m);
                        if (b.Long) body.Relocs.Add(new Reloc(o + b.ShortSize + 1, FormWord, labels[b.Target] - origin, Self(m)));
                        break;
                    case InstructionNode i when i.Operand != null && i.Mode != Mode.Relative:
                    {
                        int length = i.Mode == Mode.ZeroPageRelative ? 2 : Opcodes.Length(i.Mode);
                        if (i.Mode == Mode.ZeroPageRelative) { Constant(i.Operand, n.Unit, m); break; }
                        var r = Relocation(i.Operand, n.Unit, o + 1, length == 3 ? 2 : 1, m.FullName);
                        if (r != null) body.Relocs.Add(r);
                        break;
                    }
                }
            }
            return Canonical(body);
        }

        private Body DataBody(ConstInfo c)
        {
            var body = new Body();
            if (c.StringBytes != null)
            {
                body.Code = (byte[])c.StringBytes.Clone();
                return body;
            }
            var ctx = NewContext();
            foreach (var kv in context.DataAddresses) ctx.DataAddresses[kv.Key] = kv.Value;
            var resolver = ctx.ResolverFor(c.Unit);
            var code = new List<byte>();
            for (int i = 0; i < c.Elements!.Count; i++)
            {
                long v;
                try { v = c.Elements[i].Evaluate(resolver); }
                catch (Exception e) when (e is AsmException or DeferredValueException) { throw new Refused($"{c.FullName}: {e.Message}"); }
                code.Add((byte)v);
                if (c.ElementSize == 2) code.Add((byte)(v >> 8));
                CheckNames(c.Elements[i], c.Unit, c.FullName);
                var r = Relocation(c.Elements[i], c.Unit, i * c.ElementSize, c.ElementSize, c.FullName);
                if (r != null) body.Relocs.Add(r);
            }
            foreach (var u in ctx.Used) body.Uses.Add(u);
            foreach (var u in ctx.DataUsedList) body.Uses.Add(u);
            body.Code = code.ToArray();
            return Canonical(body);
        }

        // the bytes a relocation fills in are 0 in the image (the loader writes them), so an image
        // does not depend on the addresses it was built with and the board's mku makes the same
        private static Body Canonical(Body body)
        {
            foreach (var r in body.Relocs)
            {
                body.Code[r.Offset] = 0;
                if (r.Form == FormWord) body.Code[r.Offset + 1] = 0;
            }
            return body;
        }

        // an operand that must not depend on an address
        private void Constant(Expr e, UnitInfo u, MethodInfo m)
        {
            if (Depends(e, u).Count != 0) throw new Refused($"{m.FullName}: a zero page operand that is an address");
        }

        // what an expression's value depends on (methods and data), found by evaluating it
        private List<object> Depends(Expr e, UnitInfo u)
        {
            Forget();
            var found = new List<object>();
            var resolver = new NameResolver(model, u)
            {
                MethodUsed = m => { if (!found.Contains(m)) found.Add(m); },
                DataUsed = c => { if (!found.Contains(c)) found.Add(c); },
                DataAddress = c => context.DataAddresses.TryGetValue(c, out int a) ? a : null,
            };
            try { e.Evaluate(resolver); }
            catch (Exception ex) when (ex is AsmException or DeferredValueException) { throw new Refused(ex.Message); }
            return found;
        }

        private long ValueWith(Expr e, UnitInfo u, object target, int address)
        {
            int saved;
            if (target is MethodInfo m) { saved = m.Address; m.Address = address; }
            else { saved = context.DataAddresses[(ConstInfo)target]; context.DataAddresses[(ConstInfo)target] = address; }
            Forget();
            try
            {
                var resolver = new NameResolver(model, u)
                {
                    DataAddress = c => context.DataAddresses.TryGetValue(c, out int a) ? a : null,
                };
                return e.Evaluate(resolver);
            }
            finally
            {
                if (target is MethodInfo mm) mm.Address = saved; else context.DataAddresses[(ConstInfo)target] = saved;
            }
        }

        // the relocation for an operand of 'bytes' bytes at 'offset', or null for a constant
        private Reloc? Relocation(Expr e, UnitInfo u, int offset, int bytes, string where)
        {
            var deps = Depends(e, u);
            if (deps.Count == 0) return null;
            if (deps.Count > 1) throw new Refused($"{where}: an operand with more than one address in it");
            object t = deps[0];
            int[] probes = { 0x2000, 0x2001, 0x20FF, 0x2100, 0x37C5, 0x4E00, 0x6A13, 0xBFFF };
            long V(int a) => ValueWith(e, u, t, a);
            if (bytes == 2)
            {
                int kw = (int)((V(0x3000) - 0x3000) & 0xFFFF);
                if (probes.All(a => ((V(a) - a) & 0xFFFF) == kw)) return new Reloc(offset, FormWord, kw, t);
                throw new Refused($"{where}: an operand that is not an address plus a constant");
            }
            int lowK = (int)((V(0x3000) - 0x3000) & 0xFF);
            if (probes.All(a => ((V(a) - a) & 0xFF) == lowK)) return new Reloc(offset, FormLow, lowK, t);
            // the high byte of (address + k): where it steps up gives k's low byte
            const int b = 0x4000;
            int step = -1;
            for (int j = 1; j < 256; j++) if (((V(b + j) ^ V(b + j - 1)) & 0xFF) != 0) { step = j; break; }
            int kLow = step < 0 ? 0 : (0x100 - step) & 0xFF;
            int m = (int)(((V(b) & 0xFF) - (((b + kLow) >> 8) & 0xFF)) & 0xFF);
            int k = (kLow + 256 * m) & 0xFFFF;
            if (probes.Concat(Enumerable.Range(0, 64).Select(x => 0x1000 + x * 0x2B7)).All(a => (V(a) & 0xFF) == (((a + k) >> 8) & 0xFF)))
                return new Reloc(offset, FormHigh, k, t);
            throw new Refused($"{where}: an operand that is not an address's low or high byte");
        }
    }
}

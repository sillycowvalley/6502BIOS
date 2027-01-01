namespace Hopper6502.Asm;

/// <summary>Options for an assembly.</summary>
public sealed class AssemblerOptions
{
    /// <summary>The symbols for the Hopper 6502 SBC v2 at 14 MHz (Docs/Research/NextBoard.md).</summary>
    public static readonly string[] HopperSbcV2Defines = { "CPU_14MHZ", "W65C22_VIA", "UART_16C550" };

    /// <summary>
    /// The symbols for the v2 board at a clock: <see cref="HopperSbcV2Defines"/>, with <c>CPU_8MHZ</c>
    /// instead of <c>CPU_14MHZ</c> at the 8 MHz bring-up clock, <c>CPU_10MHZ</c> at 10 MHz (slower
    /// GALs or SRAMs) and <c>CPU_16MHZ</c> at 16 MHz.
    /// </summary>
    public static string[] HopperSbcV2DefinesFor(long clockHz)
    {
        var defines = (string[])HopperSbcV2Defines.Clone();
        if (clockHz <= 8_000_000) defines[0] = "CPU_8MHZ";
        else if (clockHz <= 10_000_000) defines[0] = "CPU_10MHZ";
        else if (clockHz >= 16_000_000) defines[0] = "CPU_16MHZ";
        return defines;
    }

    /// <summary>Symbols defined before the program is read. Defaults to <see cref="HopperSbcV2Defines"/>.</summary>
    public List<string> Defines { get; set; } = new(HopperSbcV2Defines);

    /// <summary>
    /// Returns a file's text, or null if it does not exist. The IDE uses this to assemble
    /// unsaved editor contents. Defaults to reading the disk.
    /// </summary>
    public Func<string, string?>? ReadFile { get; set; }

    /// <summary>
    /// Returns the files and folders in a folder (full paths), or null if it is not a folder: how
    /// a <c>uses</c> path's letter case is matched to the files'. The IDE passes its own store
    /// (the browser keeps no disk). Defaults to the disk.
    /// </summary>
    public Func<string, IEnumerable<string>?>? ListFolder { get; set; }

    /// <summary>
    /// An applet's origin when it is not <see cref="Assembler.AppletOrigin"/>: set for a program
    /// assembled by <c>embed</c>, which runs where its <c>at</c> says.
    /// </summary>
    public int? Origin { get; set; }

    /// <summary>How deep this assembly is inside <c>embed</c>s (0 for the program itself).</summary>
    public int EmbedDepth { get; set; }

    /// <summary>
    /// False assembles without the optimiser (Docs/Assembler.md#optimiser): every used method is
    /// placed as written, in the order it is first used, and only branches that are out of reach
    /// grow.
    /// </summary>
    public bool Optimise { get; set; } = true;

    /// <summary>
    /// With <see cref="Optimise"/>: only what the board's own assembler (Applets/Asm) optimises,
    /// so its programs are the same byte for byte: each method on its own
    /// (<see cref="Hopper6502.Asm.BoardOptimiser"/>), with no copying between methods and no shared
    /// exits or stepping-stone jumps for branches out of reach.
    /// </summary>
    public bool AsTheBoard { get; set; }
}

/// <summary>Assembles Hopper Assembly into 65C02 machine code.</summary>
public static class Assembler
{
    /// <summary>The address BIOS applets load and start at.</summary>
    public const int AppletOrigin = 0x0B00;

    /// <summary>Assembles the program in <paramref name="path"/> and every unit it uses.</summary>
    public static AssemblyResult Assemble(string path, AssemblerOptions? options = null)
    {
        options ??= new AssemblerOptions();
        var result = new AssemblyResult();
        var messages = result.Messages;

        var pre = new Preprocessor(options.Defines, messages, options.ReadFile);
        pre.Process(path);
        foreach (var d in pre.Defines) result.Defines.Add(d);
        foreach (var f in pre.Files)
        {
            result.Files.Add(f.Path);
            result.Sources[f.Path] = f.Lines;
        }
        if (!result.Success) return result;

        var model = new Model();
        var parser = new DeclarationParser(model, messages) { Embed = (from, relative, origin) => Embed(options, from, relative, origin) };
        foreach (var file in pre.Files)
        {
            var tokens = Lexer.Tokenise(file, messages);
            parser.Parse(file, tokens);
        }
        if (!result.Success) return result;
        EvaluateEnums(model, messages);
        if (!result.Success) return result;

        if (model.Program == null)
        {
            messages.Add(new AsmMessage(path, 1, 1, "the first file must be a 'program'"));
            return result;
        }
        if (!model.Methods.TryGetValue(model.Program.Name + ".Hopper", out var hopper))
        {
            messages.Add(new AsmMessage(model.Program.File.Path, 1, 1, "where is 'Hopper()'? A program needs a Hopper() method"));
            return result;
        }

        var defines = pre.Defines;
        CpuKind cpu = CpuKind.Nmos6502;
        if (defines.Contains("CPU_65C02S")) cpu = CpuKind.Wdc65C02S;
        if (defines.Contains("CPU_65C02")) cpu = CpuKind.Cmos65C02;
        bool spell = defines.Contains("CPU_6502");
        if (spell) cpu = CpuKind.Wdc65C02S;
        result.Cpu = spell ? CpuKind.Nmos6502 : cpu;
        bool isApplet = defines.Contains("HOPPER_BIOS_APPLET");
        result.IsApplet = isApplet;

        int? origin = options.Origin;
        if (model.ProgramAt != null)
        {
            try
            {
                origin = (int)model.ProgramAt.Evaluate(new NameResolver(model, model.Program));
                result.IsAt = true;
            }
            catch (AsmException e) { Report(messages, e); return result; }
            catch (DeferredValueException) { Report(messages, new AsmException(null, "'at' needs a constant")); return result; }
        }
        var context = new CompileContext { Model = model, Cpu = cpu, Defines = defines, IsApplet = isApplet, Origin = origin, SpellFor6502 = spell };
        if (result.IsAt) ResidentOf(model, context);
        var entries = new List<MethodInfo> { hopper };
        foreach (string handler in new[] { "IRQ", "NMI" })
        {
            if (model.Methods.TryGetValue(model.Program.Name + "." + handler, out var m)) entries.Add(m);
        }
        foreach (var m in entries) context.MethodUsed(m);
        // an exporting program: all its own methods, in the order they are declared (an overlay
        // may call one the program does not), each an entry the optimiser keeps
        if (model.Exports)
            foreach (var m in model.Methods.Values.Where(m => m.Unit == model.Program && !m.IsInline))
            {
                context.MethodUsed(m);
                if (!entries.Contains(m)) entries.Add(m);
            }

        // compile every method that is used, including those found while compiling and those
        // named in data tables
        int compiled = 0;
        while (compiled < context.Used.Count)
        {
            for (; compiled < context.Used.Count; compiled++)
            {
                var method = context.Used[compiled];
                try
                {
                    method.Code = MethodCompiler.Compile(context, method);
                    if (!method.NoOptimise && options.Optimise)
                    {
                        if (options.AsTheBoard) BoardOptimiser.Optimise(method.Code);
                        else Optimiser.Optimise(method.Code);
                    }
                }
                catch (AsmException e)
                {
                    Report(messages, e);
                    method.Code = new List<Node>();
                }
            }
            for (int i = 0; i < context.DataUsedList.Count; i++)
            {
                var data = context.DataUsedList[i];
                if (data.Elements == null) continue;
                var resolver = context.ResolverFor(data.Unit);
                foreach (var e in data.Elements)
                {
                    try { e.Evaluate(resolver); }
                    catch (DeferredValueException) { }
                    catch (AsmException ex) { Report(messages, ex); }
                }
            }
        }
        if (!result.Success) return result;

        if (options.Optimise && !options.AsTheBoard) ProgramOptimiser.Optimise(context, entries);
        bool packed = options.Optimise && !options.AsTheBoard && defines.Contains("SMALLCODE") && Packer.Pack(context, messages, entries);
        if (!result.Success) return result;
        if (spell)
        {
            if (!packed) messages.Add(new AsmMessage(path, 1, 1, "CPU_6502 writes 65C02 code for the 6502: it needs SMALLCODE, and no overlays, or reserved areas past the start"));
            if (!result.Success) return result;
            context.Cpu = cpu = CpuKind.Nmos6502;
        }
        if (!packed)
        {
            foreach (var method in context.Used)
                Optimiser.Relax(method.Code!, cpu != CpuKind.Nmos6502, method.NoOptimise || !options.Optimise || options.AsTheBoard ? null : () => context.NextLabelId++);
        }

        try
        {
            Linker.Link(context, result, model);
        }
        catch (AsmException e)
        {
            Report(messages, e);
        }
        if (model.Exports && result.Success)
        {
            result.SymbolUnit = SymbolUnit(context, result, model);
            if (options.EmbedDepth == 0) BuildOverlays(path, options, result);
        }
        return result;
    }

    /// <summary>
    /// <c>program Name exports</c>: the program's symbols as a unit of constants, NameSym: where
    /// overlays run (the heap's first block's data, on the page after the program) and each
    /// method, string and array placed, as Unit_Name (Docs/Asm.md, Overlays).
    /// </summary>
    /// <summary>
    /// A program `at` an exporting program's symbols: the unit with the constant <c>Overlays</c>
    /// (its .sym) gives each of that program's methods and data (<c>Unit_Name</c>) its address.
    /// </summary>
    private static void ResidentOf(Model model, CompileContext context)
    {
        var sym = model.Constants.Values.FirstOrDefault(c => !c.IsData && c.Unit != model.Program && c.FullName == c.Unit.Name + ".Overlays")?.Unit;
        if (sym == null) return;
        var resolver = new NameResolver(model, sym);
        foreach (var c in model.Constants.Values.Where(c => c.Unit == sym && !c.IsData && c.Value != null))
        {
            string name = c.FullName[(sym.Name.Length + 1)..];
            if (name != "Overlays") context.Resident[name] = (int)c.Value!.Evaluate(resolver);
        }
    }

    private static string SymbolUnit(CompileContext context, AssemblyResult result, Model model)
    {
        var sb = new System.Text.StringBuilder();
        sb.Append("unit ").Append(model.Program!.Name).Append("Sym\n{\n");
        int area = (((result.End - 1) >> 8) + 1) * 256 + 2;
        sb.Append($"    const uint Overlays = 0x{area:X4};\n");
        foreach (var m in context.Used.OrderBy(m => m.Unit.Name, StringComparer.Ordinal).ThenBy(m => m.Name, StringComparer.Ordinal))
            sb.Append($"    const uint {m.Unit.Name}_{m.Name} = 0x{m.Address:X4};\n");
        foreach (var kv in context.DataAddresses.OrderBy(d => d.Key.FullName, StringComparer.Ordinal))
            sb.Append($"    const uint {kv.Key.FullName.Replace('.', '_')} = 0x{kv.Value:X4};\n");
        sb.Append("}\n");
        return sb.ToString();
    }

    /// <summary>
    /// An exporting program's overlays: <c>name.001.asm</c>, <c>name.002.asm</c> ... beside it, as many as
    /// there are, each assembled with the program's symbols as <c>name.sym</c> (which they <c>uses</c>).
    /// Their images are the files <c>name.001</c> ... (<see cref="AssemblyResult.Overlays"/>); their messages
    /// are the program's.
    /// </summary>
    private static void BuildOverlays(string path, AssemblerOptions options, AssemblyResult result)
    {
        string dir = Path.GetDirectoryName(Path.GetFullPath(path)) ?? ".";
        string stem = Path.GetFileNameWithoutExtension(path);
        string symPath = Path.Combine(dir, stem + ".sym");
        var read = options.ReadFile ?? (p => File.Exists(p) ? File.ReadAllText(p) : null);
        var list = options.ListFolder ?? (d => Directory.Exists(d) ? Directory.GetFileSystemEntries(d) : null);
        bool IsSym(string p) => string.Equals(Path.GetFullPath(p), symPath, StringComparison.OrdinalIgnoreCase);
        for (int n = 1; n < 1000; n++)
        {
            string overlay = Path.Combine(dir, $"{stem}.{n:D3}.asm");
            if (read(overlay) == null) break;
            var built = Assemble(overlay, new AssemblerOptions
            {
                Defines = new List<string>(options.Defines),
                ReadFile = p => IsSym(p) ? result.SymbolUnit : read(p),
                ListFolder = d => string.Equals(Path.GetFullPath(d).TrimEnd(Path.DirectorySeparatorChar), dir.TrimEnd(Path.DirectorySeparatorChar), StringComparison.OrdinalIgnoreCase)
                    ? (list(d) ?? Array.Empty<string>()).Where(e => !IsSym(e)).Append(symPath).ToList() : list(d),
                EmbedDepth = 1,
                Optimise = options.Optimise,
                AsTheBoard = options.AsTheBoard,
            });
            result.Messages.AddRange(built.Messages);
            result.Overlays.Add(built);
        }
    }

    /// <summary>
    /// <c>const byte[] name = embed "File" at origin;</c>: assembles File (relative to the file
    /// that embeds it, <c>.asm</c> added if it has no extension) as an applet that runs at
    /// <paramref name="origin"/>, and returns its image after its length (two bytes, low first).
    /// The embedded program gets this assembly's defines and files.
    /// </summary>
    private static byte[] Embed(AssemblerOptions options, Token from, string relative, int origin)
    {
        if (options.EmbedDepth >= 4) throw new AsmException(from, "embed: too deep (does a file embed itself?)");
        string dir = Path.GetDirectoryName(from.File.Path) ?? ".";
        string path = Path.Combine(dir, relative.Replace('\\', Path.DirectorySeparatorChar).Replace('/', Path.DirectorySeparatorChar));
        if (Path.GetExtension(path).Length == 0) path += ".asm";
        var inner = Assemble(path, new AssemblerOptions
        {
            Defines = new List<string>(options.Defines),
            ReadFile = options.ReadFile,
            ListFolder = options.ListFolder,
            Origin = origin,
            EmbedDepth = options.EmbedDepth + 1,
            Optimise = options.Optimise,
            AsTheBoard = options.AsTheBoard,
        });
        var error = inner.Messages.FirstOrDefault(m => !m.IsWarning);
        if (error != null) throw new AsmException(from, $"embed \"{relative}\": {error}");
        if (!inner.IsApplet) throw new AsmException(from, $"embed \"{relative}\": the embedded program must #define HOPPER_BIOS_APPLET");
        byte[] image = inner.Image;
        var bytes = new byte[image.Length + 2];
        bytes[0] = (byte)(image.Length & 0xFF);
        bytes[1] = (byte)(image.Length >> 8);
        image.CopyTo(bytes, 2);
        return bytes;
    }

    internal static void Report(List<AsmMessage> messages, AsmException e)
    {
        Token? at = e.At;
        messages.Add(new AsmMessage(at?.File.Path ?? "", at?.Line ?? 0, at?.Column ?? 0, e.Message));
    }

    private static EnumInfo? FindEnum(Model model, UnitInfo unit, string name)
    {
        if (model.Enums.TryGetValue(unit.Name + "." + name, out var e)) return e;
        if (model.Enums.TryGetValue(name, out e)) return e;
        if (model.ShortNames.TryGetValue(name, out var list))
        {
            foreach (string full in list)
                if (model.Enums.TryGetValue(full, out e)) return e;
        }
        return null;
    }

    internal static void EvaluateEnums(Model model, List<AsmMessage> messages)
    {
        foreach (var info in model.Enums.Values)
        {
            var resolver = new NameResolver(model, info.Unit);
            long next = 0;
            foreach (var (member, value) in info.Members)
            {
                try
                {
                    long v = value == null ? next : value.Evaluate(resolver);
                    if (!info.Values.TryAdd(member.Text, v)) throw new AsmException(member, $"'{member.Text}' appears twice in {info.Name}");
                    next = v + 1;
                }
                catch (AsmException e)
                {
                    Report(messages, e);
                }
                catch (DeferredValueException)
                {
                    Report(messages, new AsmException(member, "enum values must be constants"));
                }
            }
        }
        foreach (var c in model.Constants.Values.Where(c => c.LabelTableType != null))
        {
            c.LabelTableEnum = FindEnum(model, c.Unit, c.LabelTableType!.Text);
            if (c.LabelTableEnum == null)
                Report(messages, new AsmException(c.LabelTableType, "an array without '= { ... }' must have an enum type (a label table)"));
        }
        foreach (var (unit, start, length) in model.PendingReserves)
        {
            try
            {
                var resolver = new NameResolver(model, unit);
                model.Reserved.Add(((int)start.Evaluate(resolver), (int)length.Evaluate(resolver)));
            }
            catch (AsmException e)
            {
                Report(messages, e);
            }
        }
    }
}

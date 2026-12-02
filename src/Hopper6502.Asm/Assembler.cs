namespace Hopper6502.Asm;

/// <summary>Options for an assembly.</summary>
public sealed class AssemblerOptions
{
    /// <summary>
    /// The symbols the Hopper toolchain defines for the Hopper 6502 SBC
    /// (from its <c>Configuration.options</c>).
    /// </summary>
    public static readonly string[] HopperSbcDefines = { "CPU_8MHZ", "ZEROPAGE_IO", "W65C22_VIA", "ACIA_6850" };

    /// <summary>Symbols defined before the program is read. Defaults to <see cref="HopperSbcDefines"/>.</summary>
    public List<string> Defines { get; set; } = new(HopperSbcDefines);

    /// <summary>
    /// Returns a file's text, or null if it does not exist. The IDE uses this to assemble
    /// unsaved editor contents. Defaults to reading the disk.
    /// </summary>
    public Func<string, string?>? ReadFile { get; set; }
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
        foreach (var f in pre.Files) result.Files.Add(f.Path);
        if (!result.Success) return result;

        var model = new Model();
        var parser = new DeclarationParser(model, messages);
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
        result.Cpu = cpu;
        bool isApplet = defines.Contains("HOPPER_BIOS_APPLET");
        result.IsApplet = isApplet;

        var context = new CompileContext { Model = model, Cpu = cpu, Defines = defines, IsApplet = isApplet };
        context.MethodUsed(hopper);
        foreach (string handler in new[] { "IRQ", "NMI" })
        {
            if (model.Methods.TryGetValue(model.Program.Name + "." + handler, out var m)) context.MethodUsed(m);
        }

        // compile every method that is used, including those found while compiling and
        // those named in used data (a table of method addresses)
        int compiled = 0, scanned = 0;
        while (compiled < context.Used.Count || scanned < context.DataUsedList.Count)
        {
            while (compiled < context.Used.Count)
            {
                var method = context.Used[compiled++];
                try
                {
                    method.Code = MethodCompiler.Compile(context, method);
                    if (!method.NoOptimise) Optimiser.Optimise(method.Code);
                    Optimiser.Relax(method.Code, cpu != CpuKind.Nmos6502);
                }
                catch (AsmException e)
                {
                    Report(messages, e);
                }
            }
            while (scanned < context.DataUsedList.Count)
            {
                var data = context.DataUsedList[scanned++];
                if (data.Elements == null) continue;
                var resolver = context.ResolverFor(data.Unit);
                foreach (var element in data.Elements)
                {
                    try { element.Evaluate(resolver); }
                    catch (DeferredValueException) { } // addresses are known after layout
                    catch (AsmException) { }           // reported by the linker
                }
            }
        }
        if (!result.Success) return result;

        try
        {
            Linker.Link(context, result, model);
        }
        catch (AsmException e)
        {
            Report(messages, e);
        }
        return result;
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

    private static void EvaluateEnums(Model model, List<AsmMessage> messages)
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

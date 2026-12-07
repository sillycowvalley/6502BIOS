namespace Hopper6502.Asm;

/// <summary>Options for an assembly.</summary>
public sealed class AssemblerOptions
{
    /// <summary>
    /// The symbols the Hopper toolchain defines for the Hopper 6502 SBC
    /// (from its <c>Configuration.options</c>).
    /// </summary>
    public static readonly string[] HopperSbcDefines = { "CPU_8MHZ", "W65C22_VIA", "ACIA_6850" };

    /// <summary>The symbols for the Hopper 6502 SBC v2 at 14 MHz (Docs/Research/NextBoard.md).</summary>
    public static readonly string[] HopperSbcV2Defines = { "CPU_14MHZ", "W65C22_VIA", "UART_16C550" };

    /// <summary>
    /// The symbols for the Hopper 6502 SBC v3: 3.3 V, 8 MHz, 512K RAM banked, 512K flash, the
    /// UART on a 7.3728 MHz crystal (Docs/Research/Board3V3.md). <c>HOPPER_V3</c> marks what differs from v2.
    /// </summary>
    public static readonly string[] HopperSbcV3Defines = { "CPU_8MHZ", "W65C22_VIA", "UART_16C550", "HOPPER_V3" };

    /// <summary>
    /// The original Hopper BIOS's symbol for I/O in zero page. Every Hopper 6502 SBC has its I/O in
    /// zero page, so the living sources (BIOS/, Applets/, Interface/) do not test it; the frozen copies
    /// of the original in tests/TestData still do, and get it predefined (see <see cref="FrozenCopySymbols"/>).
    /// </summary>
    public const string OriginalZeroPageIo = "ZEROPAGE_IO";

    /// <summary>
    /// When true (the default) a program under a tests/TestData folder (the frozen copies of the
    /// original Hopper BIOS and applets) is assembled with <see cref="OriginalZeroPageIo"/> defined too.
    /// </summary>
    public bool FrozenCopySymbols { get; set; } = true;

    /// <summary>True for a path inside a tests/TestData folder.</summary>
    public static bool IsFrozenCopy(string path)
    {
        string full = Path.GetFullPath(path).Replace('\\', '/');
        return full.Contains("/tests/TestData/", StringComparison.OrdinalIgnoreCase);
    }

    /// <summary>
    /// The symbols for a board: version 1 (today's board, 8 MHz) gives <see cref="HopperSbcDefines"/>;
    /// version 2 gives <see cref="HopperSbcV2Defines"/>, with <c>CPU_8MHZ</c> instead of <c>CPU_14MHZ</c>
    /// at the 8 MHz bring-up clock; version 3 gives <see cref="HopperSbcV3Defines"/> (its clock is 8 MHz).
    /// </summary>
    public static string[] HopperSbcDefinesFor(int boardVersion, long clockHz = 14_000_000)
    {
        if (boardVersion == 3) return (string[])HopperSbcV3Defines.Clone();
        if (boardVersion != 2) return (string[])HopperSbcDefines.Clone();
        var defines = (string[])HopperSbcV2Defines.Clone();
        if (clockHz <= 8_000_000) defines[0] = "CPU_8MHZ";
        return defines;
    }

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

        var predefined = options.Defines;
        if (options.FrozenCopySymbols && AssemblerOptions.IsFrozenCopy(path) && !predefined.Contains(AssemblerOptions.OriginalZeroPageIo))
            predefined = new List<string>(predefined) { AssemblerOptions.OriginalZeroPageIo };
        var pre = new Preprocessor(predefined, messages, options.ReadFile);
        pre.Process(path);
        foreach (var d in pre.Defines) result.Defines.Add(d);
        foreach (var f in pre.Files)
        {
            result.Files.Add(f.Path);
            result.Sources[f.Path] = f.Lines;
        }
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
        var entries = new List<MethodInfo> { hopper };
        foreach (string handler in new[] { "IRQ", "NMI" })
        {
            if (model.Methods.TryGetValue(model.Program.Name + "." + handler, out var m)) entries.Add(m);
        }
        foreach (var m in entries) context.MethodUsed(m);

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
                    if (!method.NoOptimise) Optimiser.Optimise(method.Code);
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

        ProgramOptimiser.Optimise(context, entries);
        foreach (var method in context.Used) Optimiser.Relax(method.Code!, cpu != CpuKind.Nmos6502, method.NoOptimise ? null : () => context.NextLabelId++);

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

namespace Hopper6502.Asm.Tests;

/// <summary>Assembles source text held in memory (no files on disk).</summary>
public static class Source
{
    /// <summary>The folder the in-memory files appear to be in.</summary>
    public static readonly string Folder = Path.Combine(Path.GetTempPath(), "Hopper6502.Asm.Tests.Virtual");

    /// <summary>The full path of an in-memory file.</summary>
    public static string PathOf(string name) => Path.GetFullPath(Path.Combine(Folder, name));

    /// <summary>
    /// Assembles <paramref name="program"/> (as Main.asm) with the given units
    /// (name without extension, text), e.g. <c>("Print", "unit Print { ... }")</c>.
    /// </summary>
    public static AssemblyResult Assemble(string program, params (string name, string text)[] units)
    {
        var files = new Dictionary<string, string>(StringComparer.Ordinal) { [PathOf("Main.asm")] = program };
        foreach (var (name, text) in units) files[PathOf(name + ".asm")] = text;
        var options = new AssemblerOptions { ReadFile = path => files.TryGetValue(path, out var t) ? t : null };
        return Assembler.Assemble(PathOf("Main.asm"), options);
    }

    /// <summary>
    /// Assembles a BIOS applet whose <c>Hopper()</c> body is <paramref name="body"/>,
    /// with the given CPU define (null for the NMOS 6502) and extra declarations.
    /// </summary>
    public static AssemblyResult Applet(string body, string? cpu = "CPU_65C02S", string declarations = "", string modifiers = "")
    {
        string define = cpu == null ? "" : $"#define {cpu}\n";
        return Assemble(
            "program Test\n{\n" + define + "#define HOPPER_BIOS_APPLET\n" + declarations + "\n" +
            $"Hopper() {modifiers}\n{{\n{body}\n}}\n}}\n");
    }

    /// <summary>The image of a successful assembly, failing the test with the messages otherwise.</summary>
    public static byte[] Bytes(AssemblyResult result)
    {
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result.Image;
    }

    /// <summary>Hex bytes, space separated, for comparisons.</summary>
    public static string Hex(IEnumerable<byte> bytes) => string.Join(" ", bytes.Select(b => b.ToString("X2")));

    /// <summary>The applet's bytes for <paramref name="body"/> as hex, without the final RTS.</summary>
    public static string AppletHex(string body, string? cpu = "CPU_65C02S", string declarations = "", string modifiers = "")
    {
        byte[] image = Bytes(Applet(body, cpu, declarations, modifiers));
        Assert.Equal(0x60, image[^1]);
        return Hex(image[..^1]);
    }

    /// <summary>The applet's whole image as hex.</summary>
    public static string ImageHex(string body, string? cpu = "CPU_65C02S", string declarations = "", string modifiers = "") =>
        Hex(Bytes(Applet(body, cpu, declarations, modifiers)));

    /// <summary>The first error of a failed assembly.</summary>
    public static AsmMessage FirstError(AssemblyResult result) => Errors(result)[0];

    /// <summary>The error messages of a failed assembly.</summary>
    public static List<AsmMessage> Errors(AssemblyResult result)
    {
        Assert.False(result.Success, "expected the assembly to fail");
        return result.Messages.Where(m => !m.IsWarning).ToList();
    }
}

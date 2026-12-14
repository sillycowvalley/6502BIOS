using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>A program built for /bin: its name on the board ("ls") and its build.</summary>
public sealed record BinProgram(string Name, string Source, AssemblyResult Result);

/// <summary>
/// The programs that belong in the v2 board's <c>/bin</c> (Docs/Shell.md): every program in
/// <c>Applets/Commands</c> (ls, pwd, mkdir, ...) and the tools cc, cca, vasm, vm, edit, receive, asm and int. Built from the
/// repository's Applets folder. UI-free.
/// </summary>
public static class BinPrograms
{
    /// <summary>The tools that go in /bin besides Applets/Commands, relative to Applets.</summary>
    public static readonly string[] Tools = { "C/CC.asm", "C/CCA.asm", "VM/vasm.asm", "VM/VM.asm", "Editor/edit.asm", "Tools/receive.asm", "Asm/asm.asm", "Int/int.asm" };

    /// <summary>The sources, found above a folder (the IDE's by default); empty if Applets is not there.</summary>
    public static List<string> Sources(string? startFolder = null)
    {
        var sources = new List<string>();
        string? ls = RomImage.FindApplet(Path.Combine("Commands", "ls.asm"), startFolder);
        if (ls == null) return sources;
        sources.AddRange(HostFiles.Current.Entries(Path.GetDirectoryName(ls)!).Where(p => p.EndsWith(".asm", StringComparison.OrdinalIgnoreCase) && HostFiles.Current.FileExists(p)).OrderBy(p => p, StringComparer.Ordinal));
        foreach (string tool in Tools)
        {
            if (RomImage.FindApplet(tool, startFolder) is { } path) sources.Add(path);
        }
        return sources;
    }

    /// <summary>
    /// Builds every program for the v2 board. Returns the programs and, for each that does not
    /// build, a message; nothing at all when the Applets folder is not found.
    /// </summary>
    public static (List<BinProgram> Programs, List<string> Errors) Build(Func<string, string?> textOf, string? startFolder = null)
    {
        var programs = new List<BinProgram>();
        var errors = new List<string>();
        foreach (string source in Sources(startFolder))
        {
            var result = BuildService.Build(source, textOf);
            if (!result.Success || !result.IsApplet)
            {
                errors.Add($"{Path.GetFileName(source)}: {result.Messages.FirstOrDefault(m => !m.IsWarning)?.ToString() ?? "not a BIOS applet"}");
                continue;
            }
            string declared = BuildService.DeclaredName(textOf(source) ?? "") ?? Path.GetFileNameWithoutExtension(source);
            programs.Add(new BinProgram(BiosShell.Unix.ProgramName(declared), source, result));
        }
        return (programs, errors);
    }

    /// <summary>Gives a card image a new file system with /bin holding the programs.</summary>
    public static void FillCard(byte[] cardImage, IEnumerable<BinProgram> programs)
    {
        var card = new CardWriter(cardImage);
        card.Format();
        foreach (var program in programs) card.Write("/bin/" + program.Name, program.Result.Image, CardWriter.Executable);
    }
}

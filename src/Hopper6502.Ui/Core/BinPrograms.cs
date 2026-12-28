using System.Collections.Concurrent;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>A program built for /bin: its name on the board ("ls") and its build.</summary>
public sealed record BinProgram(string Name, string Source, AssemblyResult Result)
{
    /// <summary>
    /// Its files in /bin: the program, then its overlays (name.001 ..., data: Overlay.asm loads them,
    /// Docs/Assembler.md).
    /// </summary>
    public IEnumerable<PackedFile> Files()
    {
        yield return new PackedFile("/bin/" + Name, CardWriter.Executable, Result.Image);
        for (int i = 0; i < Result.Overlays.Count; i++)
            if (Result.Overlays[i].Size > 0)
                yield return new PackedFile($"/bin/{Name}.{i + 1:D3}", 0, Result.Overlays[i].Image);
    }
}

/// <summary>
/// The programs that belong in the v2 board's <c>/bin</c> (Docs/Shell.md): every program in
/// <c>Applets/Commands</c> (ls, pwd, mkdir, ...) and the tools cc, cc2, vasm, vm, vmd, hvm, hvmf, edit, receive, asm, mku, int, pas, turbo, gibl, folio, screen, paint and jukebox. Built from the
/// repository's Applets folder. UI-free.
/// </summary>
public static class BinPrograms
{
    /// <summary>The tools that go in /bin besides Applets/Commands, relative to Applets.</summary>
    public static readonly string[] Tools = { "C/CC.asm", "C/CC2.asm", "VM/vasm.asm", "VM/VM.asm", "VM/vmd.asm", "Hopper/VM/hvm.asm", "Hopper/VM/hvmf.asm", "Editor/edit.asm", "Screen/screen.asm", "Paint/paint.asm", "Jukebox/jukebox.asm", "Tools/receive.asm", "Asm/asm.asm", "Asm/mku.asm", "Int/int.asm", "Pascal/pas.asm", "Turbo/turbo.asm", "GIBL/gibl.asm", "Folio/folio.asm" };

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
    /// build, a message; nothing at all when the Applets folder is not found. Several are built at once, so
    /// <paramref name="textOf"/> is called from other threads.
    /// </summary>
    public static (List<BinProgram> Programs, List<string> Errors) Build(Func<string, string?> textOf, string? startFolder = null)
    {
        var programs = new List<BinProgram>();
        var errors = new List<string>();
        var sources = Sources(startFolder);
        var results = new AssemblyResult[sources.Count];
        // (the browser has one thread)
        if (OperatingSystem.IsBrowser()) for (int i = 0; i < results.Length; i++) results[i] = BuiltPrograms.Build(sources[i], textOf);
        else Parallel.ForEach(Partitioner.Create(Enumerable.Range(0, results.Length), EnumerablePartitionerOptions.NoBuffering), i => results[i] = BuiltPrograms.Build(sources[i], textOf));
        foreach (var (source, result) in sources.Zip(results))
        {
            if (!result.Success || !result.IsApplet)
            {
                errors.Add($"{Path.GetFileName(source)}: {result.Messages.FirstOrDefault(m => !m.IsWarning)?.ToString() ?? "not a BIOS applet"}");
                continue;
            }
            string declared = BuildService.DeclaredName(textOf(source) ?? "") ?? Path.GetFileNameWithoutExtension(source);
            programs.Add(new BinProgram(BiosShell.ProgramName(declared), source, result));
        }
        return (programs, errors);
    }

    /// <summary>
    /// Gives a card image a new file system with /bin holding the programs and, if given, the C
    /// runtime's files (<see cref="UsrFiles.CRuntime"/>) in /usr/include/c, with their images in
    /// /usr/lib/c and their list in /usr/lib/images, so cc works at once.
    /// </summary>
    public static void FillCard(byte[] cardImage, IEnumerable<BinProgram> programs, IEnumerable<UsrFile>? cRuntime = null)
    {
        var card = new CardWriter(cardImage);
        card.Format();
        foreach (var file in programs.SelectMany(p => p.Files())) card.Write(file.Path, file.Data, file.Flags);
        var files = cRuntime?.ToList() ?? new List<UsrFile>();
        if (files.Count == 0) return;
        foreach (string folder in new[] { "/usr", "/usr/include", UsrFiles.CRuntimeFolder, "/usr/lib", UsrFiles.CRuntimeImageFolder })
            card.MakeFolder(folder);
        foreach (var file in files) card.Write(file.Path, file.Data, 0);
    }
}

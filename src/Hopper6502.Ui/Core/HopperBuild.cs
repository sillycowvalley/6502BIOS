using Hopper6502.Hopper;
using Hopper6502.Hopper.Compiler;

namespace Hopper6502;

/// <summary>
/// Building a Hopper program (<c>.hs</c>) from the editor: the Hopper root its <c>uses</c> are found
/// under, the IDE's compiler (<c>Docs/Hopper.md</c>) with the editor's unsaved text, and what the
/// IDE puts on the board to run it (<c>hvm</c> and <c>hvmf</c> in <c>/bin</c>, and <c>hvmd</c> to debug it). UI-free.
/// </summary>
public static class HopperBuild
{
    /// <summary>True for a Hopper source file (<c>.hs</c>).</summary>
    public static bool IsHopper(string? path) => path != null && path.EndsWith(".hs", StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// The Hopper root for a program: the nearest folder above it holding <c>Source/System/System.hs</c>,
    /// else the repository's <c>Applets/Hopper</c>, else the program's own folder.
    /// </summary>
    public static string RootFor(string programPath)
    {
        var dir = Path.GetDirectoryName(Path.GetFullPath(programPath));
        while (dir != null)
        {
            if (HostFiles.Current.FileExists(Path.Combine(dir, "Source", "System", "System.hs"))) return dir;
            dir = Path.GetDirectoryName(dir);
        }
        if (RomImage.FindApplet(Path.Combine("Hopper", "Source", "System", "System.hs")) is { } system)
            return Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(system)!)!)!;
        return Path.GetDirectoryName(Path.GetFullPath(programPath)) ?? "";
    }

    /// <summary>
    /// Compiles a program, reading files through <paramref name="textOf"/> (the editor's text, else the
    /// disk); with <paramref name="debug"/>, a debug build for hvmd (a LINE before each line's code, and its .hsym).
    /// </summary>
    public static HopperResult Build(string programPath, Func<string, string?> textOf, bool debug = false) =>
        HopperCompiler.Compile(programPath, new HopperOptions
        {
            Root = RootFor(programPath),
            ReadFile = textOf,
            Debug = debug,
        });

    /// <summary>The first line at or after <paramref name="line"/> in a file that has code, or null.</summary>
    public static int? LineWithCode(HopperResult build, string path, int line)
    {
        string full = Path.GetFullPath(path);
        int? best = null;
        foreach (var place in build.Lines.Values)
        {
            if (place.Line < line || (best is int b && place.Line >= b)) continue;
            if (string.Equals(Path.GetFullPath(place.File), full, StringComparison.OrdinalIgnoreCase)) best = place.Line;
        }
        return best;
    }

    /// <summary>The line that says what was built.</summary>
    public static string Summary(HopperResult result, string programPath)
    {
        var program = result.Program!;
        bool usesFloat = (program.Flags & 1) != 0;
        return $"Built {Path.GetFileName(programPath)}: a Hopper program, {program.ToBytes().Length} bytes " +
               $"({program.Image.Length} of image, {program.GlobalsSize} of globals), {result.Methods.Count} methods" +
               (usesFloat ? ", using float (it runs in hvmf)." : ".");
    }

    /// <summary>The VMs a Hopper program runs on, as <c>/bin</c> takes them: hvm, hvmf and hvmd, built from the repository.</summary>
    public static List<(string Name, Hopper6502.Asm.AssemblyResult Result)> VirtualMachines(Func<string, string?> textOf)
    {
        var vms = new List<(string, Hopper6502.Asm.AssemblyResult)>();
        foreach (string name in new[] { "hvm", "hvmf", "hvmd" })
        {
            string? source = RomImage.FindApplet(Path.Combine("Hopper", "VM", name + ".asm"));
            if (source == null) continue;
            var result = BuiltPrograms.Build(source, textOf);
            if (result.Success) vms.Add((name, result));
        }
        return vms;
    }
}

using System.Text.RegularExpressions;
using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>
/// Building from the editor: which file is the program, assembling it with the editor's unsaved
/// text, and writing the .hex and .bin beside it. UI-free.
/// </summary>
public static partial class BuildService
{
    /// <summary>True when a source's first token (after comments) is <c>program</c>.</summary>
    public static bool IsProgram(string text) => FirstWord(text) == "program";

    /// <summary>The name after <c>program</c> or <c>unit</c> at the top of a source, or null.</summary>
    public static string? DeclaredName(string text)
    {
        var m = DeclarationRegex().Match(StripComments(text, 20000));
        return m.Success ? m.Groups[2].Value : null;
    }

    /// <summary>The first word of a source, skipping white space and comments.</summary>
    public static string FirstWord(string text)
    {
        var m = WordRegex().Match(StripComments(text, 20000));
        return m.Success ? m.Value : "";
    }

    /// <summary>The text (up to a length) with its comments turned into spaces.</summary>
    private static string StripComments(string text, int limit = int.MaxValue)
    {
        limit = Math.Min(text.Length, limit);
        var chars = text[..limit].ToCharArray();
        for (int i = 0; i < chars.Length - 1; i++)
        {
            if (chars[i] == '/' && chars[i + 1] == '/')
            {
                while (i < chars.Length && chars[i] != '\n') chars[i++] = ' ';
            }
            else if (chars[i] == '/' && chars[i + 1] == '*')
            {
                chars[i] = chars[i + 1] = ' ';
                i += 2;
                while (i < chars.Length && !(chars[i] == '*' && i + 1 < chars.Length && chars[i + 1] == '/')) chars[i++] = ' ';
                if (i < chars.Length - 1) chars[i] = chars[i + 1] = ' ';
            }
        }
        return new string(chars);
    }

    /// <summary>
    /// The program to build: the active file if it is a program; else the program the active
    /// unit was opened from (if still known); else the last program built; else the first open
    /// program. Null when there is none.
    /// </summary>
    public static string? ChooseProgram(string? activePath, Func<string, string?> textOf,
        string? ownerProgram, string? lastProgram, IEnumerable<string> openPaths)
    {
        bool Program(string? path) => path != null && textOf(path) is { } t && IsProgram(t);
        if (Program(activePath)) return activePath;
        if (Program(ownerProgram)) return ownerProgram;
        if (Program(lastProgram)) return lastProgram;
        return openPaths.FirstOrDefault(Program);
    }

    /// <summary>
    /// Assembles a program, reading files through <paramref name="textOf"/> (the editor's text, else the disk),
    /// with a board's symbols (<see cref="AssemblerOptions.HopperSbcV2DefinesFor"/>; v2's when null).
    /// </summary>
    public static AssemblyResult Build(string programPath, Func<string, string?> textOf, IEnumerable<string>? defines = null) =>
        Assembler.Assemble(programPath, new AssemblerOptions
        {
            ReadFile = textOf,
            ListFolder = HostFiles.ListFolder,
            Defines = new List<string>(defines ?? AssemblerOptions.HopperSbcV2Defines),
        });

    /// <summary>Writes Name.hex, Name.bin and/or Name.lst beside the program (a read-only one's in <see cref="IFileStore.ReadOnlyOutputFolder"/>). Returns the files written.</summary>
    public static List<string> WriteOutputs(AssemblyResult result, string programPath, bool hex, bool bin, bool lst = false)
    {
        var written = new List<string>();
        if (!result.Success) return written;
        string stem = Path.Combine(Path.GetDirectoryName(Path.GetFullPath(programPath)) ?? ".", Path.GetFileNameWithoutExtension(programPath));
        if (HostFiles.Current.IsReadOnly(stem + ".hex"))
        {
            // the browser's built-in folders: the outputs go in the user's folder instead
            if (HostFiles.Current.ReadOnlyOutputFolder is not { } elsewhere) return written;
            stem = Path.Combine(elsewhere, Path.GetFileNameWithoutExtension(programPath));
        }
        if (hex)
        {
            HostFiles.Current.WriteText(stem + ".hex", result.ToIntelHex());
            written.Add(stem + ".hex");
        }
        if (bin)
        {
            HostFiles.Current.WriteBytes(stem + ".bin", result.Image);
            written.Add(stem + ".bin");
        }
        if (lst)
        {
            HostFiles.Current.WriteText(stem + ".lst", result.ToListing().Replace("\n", Environment.NewLine));
            written.Add(stem + ".lst");
        }
        return written;
    }

    /// <summary>The address at the start of a listing line ("0B00  A9 18 ..."), or null for a header or blank line.</summary>
    public static ushort? ListingAddress(string line) =>
        line.Length >= 6 && line[4] == ' ' && ushort.TryParse(line.AsSpan(0, 4), System.Globalization.NumberStyles.HexNumber, null, out ushort a)
            ? a : null;

    /// <summary>A one-line summary of a successful build.</summary>
    public static string Summary(AssemblyResult result, string programPath)
    {
        string kind = result.IsApplet ? "BIOS applet" : "ROM program";
        int warnings = result.Messages.Count(m => m.IsWarning);
        return $"Built {Path.GetFileName(programPath)}: {kind}, {result.Size} bytes at 0x{result.Origin:X4}-0x{result.End - 1:X4}, " +
               $"{result.Methods.Count(m => !m.IsInlined)} methods" + (warnings > 0 ? $", {warnings} warning(s)." : ".");
    }

    /// <summary>
    /// The file a <c>uses "Folder/Name"</c> refers to, from the file that has it (letter case
    /// ignored, as on Windows), or null.
    /// </summary>
    public static string? ResolveUses(string fromFile, string relative)
    {
        string dir = Path.GetDirectoryName(Path.GetFullPath(fromFile)) ?? ".";
        string candidate = Path.Combine(dir, relative.Replace('\\', Path.DirectorySeparatorChar).Replace('/', Path.DirectorySeparatorChar));
        if (!candidate.EndsWith(".asm", StringComparison.OrdinalIgnoreCase)) candidate += ".asm";
        return ResolveIgnoringCase(candidate);
    }

    /// <summary>A file's real path, matching each part of the path without regard to case, or null.</summary>
    public static string? ResolveIgnoringCase(string path)
    {
        string full = Path.GetFullPath(path);
        if (HostFiles.Current.FileExists(full)) return full;
        string? root = Path.GetPathRoot(full);
        if (root == null) return null;
        string current = root;
        foreach (string part in full[root.Length..].Split(Path.DirectorySeparatorChar, StringSplitOptions.RemoveEmptyEntries))
        {
            string next = Path.Combine(current, part);
            if (HostFiles.Current.FolderExists(next) || HostFiles.Current.FileExists(next)) { current = next; continue; }
            if (!HostFiles.Current.FolderExists(current)) return null;
            string? match = HostFiles.Current.Entries(current)
                .FirstOrDefault(e => string.Equals(Path.GetFileName(e), part, StringComparison.OrdinalIgnoreCase));
            if (match == null) return null;
            current = match;
        }
        return HostFiles.Current.FileExists(current) ? current : null;
    }

    /// <summary>The <c>uses</c> paths in a source, in order.</summary>
    public static List<string> UsesOf(string text) =>
        UsesRegex().Matches(StripComments(text)).Select(m => m.Groups[1].Value).ToList();

    [GeneratedRegex(@"[A-Za-z_#][A-Za-z0-9_]*")]
    private static partial Regex WordRegex();

    [GeneratedRegex(@"\b(program|unit)\s+([A-Za-z_][A-Za-z0-9_]*)")]
    private static partial Regex DeclarationRegex();

    [GeneratedRegex("\\buses\\s+\"([^\"]+)\"")]
    private static partial Regex UsesRegex();
}

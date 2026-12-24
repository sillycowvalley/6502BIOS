using System.Text;
using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>
/// The BIOS shell the IDE types into (Docs/Shell.md). It is Unix-style, as Ken's: lower case
/// commands, case-sensitive names, programs without an extension (the executable flag marks them),
/// and a prompt of the current folder and <c>$</c> (<c>/bin $ </c>). UI-free.
/// </summary>
public static class BiosShell
{
    private static readonly Regex prompt = new(@"(^|\n)(/[^\n]*|\?)? \$ $", RegexOptions.Compiled);

    /// <summary>The longest line the shell takes (Docs/Shell.md, Line editing).</summary>
    public const int MaxLine = 63;

    /// <summary>The longest file name.</summary>
    public const int MaxName = 15;

    /// <summary>The answer to a y/n question (format, overwrite).</summary>
    public const string Yes = "y";

    /// <summary>The command that formats the disk.</summary>
    public const string Format = "format";

    /// <summary>True if the text ends with the shell's prompt (a line "/path $ ").</summary>
    public static bool EndsWithPrompt(string text) => prompt.IsMatch(text);

    /// <summary>The command that receives a program as Intel HEX.</summary>
    public static string Hex(string name) => $"hex {name}";

    /// <summary>
    /// A file name the BIOS accepts for a program, from the program's name: lower case letters and
    /// digits, starting with a letter, at most <see cref="MaxName"/> characters.
    /// </summary>
    public static string ProgramName(string programName)
    {
        var sb = new StringBuilder();
        foreach (char c in programName.ToLowerInvariant())
        {
            if (char.IsAsciiLetterOrDigit(c)) sb.Append(c);
        }
        if (sb.Length == 0 || !char.IsAsciiLetter(sb[0])) sb.Insert(0, 'a');
        return sb.Length > MaxName ? sb.ToString(0, MaxName) : sb.ToString();
    }

    /// <summary>True if <see cref="ProgramName"/> had to drop letters or digits from the name.</summary>
    public static bool IsShortened(string programName) =>
        ProgramName(programName).Length < programName.Count(char.IsAsciiLetterOrDigit);

    /// <summary>
    /// A file name the BIOS accepts for a data file, from a host file's name: its letters, digits,
    /// '.' and '-' as they are, at most <see cref="MaxName"/> (hello.c, my-notes.txt).
    /// </summary>
    public static string DataFileName(string hostFileName)
    {
        string name = hostFileName[(hostFileName.LastIndexOfAny(new[] { '/', '\\' }) + 1)..];
        string kept = new string(name.Where(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-').ToArray());
        if (kept.Trim('.').Length == 0) return "file";
        if (kept.Length <= MaxName) return kept;
        int extension = kept.LastIndexOf('.');                         // keep the extension: averyveryv.text
        string tail = extension > 0 && kept.Length - extension <= 6 ? kept[extension..] : "";
        return kept[..(MaxName - tail.Length)] + tail;
    }

    /// <summary>True if the text holds one of the BIOS's failure messages (either case).</summary>
    public static bool HasError(string text)
    {
        string t = text.ToUpperInvariant();
        return t.Contains("ERROR", StringComparison.Ordinal) || t.Contains("BAD HEX", StringComparison.Ordinal)
            || t.Contains("FULL", StringComparison.Ordinal) || t.Contains("NOT FOUND", StringComparison.Ordinal)
            || t.Contains("ILLEGAL", StringComparison.Ordinal) || t.Contains("EXPECTED", StringComparison.Ordinal)
            || t.Contains("TOO LONG", StringComparison.Ordinal) || t.Contains("IS A DIRECTORY", StringComparison.Ordinal);
    }
}

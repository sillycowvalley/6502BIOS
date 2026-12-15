using System.Text;
using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>
/// The BIOS shell the IDE types into (Docs/Shell.md). The v2 BIOS's is Unix-style, as Ken's: lower
/// case commands, case-sensitive names, programs without an extension (the executable flag marks
/// them), and a prompt of the current folder and <c>$</c> (<c>/bin $ </c>). The v3 board's BIOS
/// (BIOS/V3) keeps the earlier one: upper case, programs as <c>NAME.COM</c>, the prompt <c>&gt; </c>.
/// UI-free.
/// </summary>
public sealed class BiosShell
{
    /// <summary>The v2 BIOS's shell.</summary>
    public static readonly BiosShell Unix = new(true);

    /// <summary>The v3 BIOS's shell.</summary>
    public static readonly BiosShell Classic = new(false);

    private static readonly Regex unixPrompt = new(@"(^|\n)(/[^\n]*|\?)? \$ $", RegexOptions.Compiled);

    private BiosShell(bool unix) { IsUnix = unix; }

    /// <summary>True for the v2 BIOS's Unix-style shell.</summary>
    public bool IsUnix { get; }

    /// <summary>The longest line the shell takes (Docs/Shell.md, Line editing).</summary>
    public int MaxLine => 63;

    /// <summary>The longest program name: 15 characters on v2; NAME.COM in 13 on v3.</summary>
    public int MaxProgramName => IsUnix ? 15 : 13 - 4;

    /// <summary>True if the text ends with the shell's prompt (on v2 a line "/path $ ").</summary>
    public bool EndsWithPrompt(string text) =>
        IsUnix ? unixPrompt.IsMatch(text) : text.EndsWith("> ", StringComparison.Ordinal);

    /// <summary>The answer to a y/n question (format, overwrite).</summary>
    public string Yes => IsUnix ? "y" : "Y";

    /// <summary>The command that formats the disk.</summary>
    public string Format => IsUnix ? "format" : "FORMAT";

    /// <summary>The command that receives a program as Intel HEX.</summary>
    public string Hex(string name) => IsUnix ? $"hex {name}" : $"HEX {name}";

    /// <summary>
    /// The command that deletes an old copy of a program before an upload, or null when the shell's
    /// own "overwrite?" question is answered instead (v2: rm is a program in /bin, not built in).
    /// </summary>
    public string? Delete(string name) => IsUnix ? null : $"DEL {name}.COM";

    /// <summary>A program's file name on the disk.</summary>
    public string ProgramFile(string name) => IsUnix ? name : name + ".COM";

    /// <summary>Arguments as they are typed (v3 shells upper-case them).</summary>
    public string Arguments(string? arguments) =>
        string.IsNullOrWhiteSpace(arguments) ? "" : IsUnix ? arguments.Trim() : arguments.Trim().ToUpperInvariant();

    /// <summary>The name the RECEIVE applet (Applets/Tools/receive.asm) runs as.</summary>
    public string ReceiveName => IsUnix ? "receive" : "RECEIVE";

    /// <summary>
    /// A file name the BIOS accepts for a program, from the program's name: letters and digits,
    /// starting with a letter, at most <see cref="MaxProgramName"/> characters; lower case on v2,
    /// upper case on v3.
    /// </summary>
    public string ProgramName(string programName)
    {
        var sb = new StringBuilder();
        foreach (char c in IsUnix ? programName.ToLowerInvariant() : programName.ToUpperInvariant())
        {
            if (char.IsAsciiLetterOrDigit(c)) sb.Append(c);
        }
        if (sb.Length == 0 || !char.IsAsciiLetter(sb[0])) sb.Insert(0, IsUnix ? 'a' : 'A');
        return sb.Length > MaxProgramName ? sb.ToString(0, MaxProgramName) : sb.ToString();
    }

    /// <summary>True if <see cref="ProgramName"/> had to drop letters or digits from the name.</summary>
    public bool IsShortened(string programName) =>
        ProgramName(programName).Length < programName.Count(char.IsAsciiLetterOrDigit);

    /// <summary>
    /// A file name the BIOS accepts for a data file, from a host file's name. v2: its letters,
    /// digits, '.' and '-' as they are, at most 15 (hello.c, my-notes.txt). v3: upper case letters
    /// and digits, one '.', at most 13 (HELLO.C, MYPROGV2.ASM).
    /// </summary>
    public string DataFileName(string hostFileName)
    {
        string name = hostFileName[(hostFileName.LastIndexOfAny(new[] { '/', '\\' }) + 1)..];
        if (IsUnix)
        {
            string kept = new string(name.Where(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-').ToArray());
            if (kept.Trim('.').Length == 0) return "file";
            if (kept.Length <= 15) return kept;
            int extension = kept.LastIndexOf('.');                     // keep the extension: averyveryv.text
            string tail = extension > 0 && kept.Length - extension <= 6 ? kept[extension..] : "";
            return kept[..(15 - tail.Length)] + tail;
        }
        int dot = name.LastIndexOf('.');
        string Clean(string part, int max) =>
            new string(part.ToUpperInvariant().Where(char.IsAsciiLetterOrDigit).Take(max).ToArray());
        string ext = dot >= 0 ? Clean(name[(dot + 1)..], 3) : "";
        string stem = Clean(dot >= 0 ? name[..dot] : name, ext.Length > 0 ? 12 - ext.Length : 13);
        if (stem.Length == 0) stem = "FILE";
        return ext.Length > 0 ? $"{stem}.{ext}" : stem;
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

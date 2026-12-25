using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>A place in a source file (line and column from 1).</summary>
public sealed record SourceLocation(string Path, int Line, int Column);

/// <summary>
/// Go To Definition (F12) for Hopper Assembly: finds where <c>Unit.Name</c>, a bare name, an
/// enum member or a unit is declared, by reading the sources (no build needed). UI-free.
/// </summary>
public static class DefinitionFinder
{
    /// <summary>The dotted name at a column of a line (0-based), or "".</summary>
    public static string WordAt(string line, int column)
    {
        static bool Part(char c) => char.IsLetterOrDigit(c) || c == '_' || c == '.';
        if (line.Length == 0) return "";
        column = Math.Clamp(column, 0, line.Length);
        int start = column, end = column;
        while (start > 0 && Part(line[start - 1])) start--;
        while (end < line.Length && Part(line[end])) end++;
        return line[start..end].Trim('.');
    }

    /// <summary>The path in a <c>uses "..."</c> line, or null if the line is not one.</summary>
    public static string? UsesPathOn(string line)
    {
        var m = Regex.Match(line, "^\\s*uses\\s+\"([^\"]+)\"");
        return m.Success ? m.Groups[1].Value : null;
    }

    /// <summary>
    /// Every source a program pulls in through <c>uses</c>, the program first, read through
    /// <paramref name="textOf"/> (the editor's text, else the disk).
    /// </summary>
    public static List<string> Closure(string programPath, Func<string, string?> textOf)
    {
        var seen = new List<string>();
        var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var queue = new Queue<string>();
        queue.Enqueue(Path.GetFullPath(programPath));
        while (queue.Count > 0 && seen.Count < 500)
        {
            string path = queue.Dequeue();
            if (!set.Add(path)) continue;
            string? text = textOf(path);
            if (text == null) continue;
            seen.Add(path);
            foreach (string uses in BuildService.UsesOf(text))
            {
                string? found = BuildService.ResolveUses(path, uses);
                if (found != null) queue.Enqueue(found);
            }
        }
        return seen;
    }

    /// <summary>
    /// Where a name is declared. <paramref name="files"/> are the sources to search (the current
    /// file first is best). Returns null if not found.
    /// </summary>
    public static SourceLocation? Find(string word, string currentFile, IReadOnlyList<string> files, Func<string, string?> textOf)
    {
        if (string.IsNullOrEmpty(word)) return null;
        string[] parts = word.Split('.', StringSplitOptions.RemoveEmptyEntries);
        var ordered = new List<string> { currentFile };
        ordered.AddRange(files.Where(f => !string.Equals(f, currentFile, StringComparison.OrdinalIgnoreCase)));

        string[] Lines(string path) => (textOf(path) ?? "").Replace("\r\n", "\n").Split('\n');

        if (parts.Length >= 2)
        {
            string owner = parts[0], name = parts[1];
            // Unit.Name (or Unit.Method.label): the unit's file
            foreach (string file in ordered)
            {
                string text = textOf(file) ?? "";
                if (BuildService.DeclaredName(text) != owner) continue;
                var lines = Lines(file);
                if (parts.Length >= 3 && FindIn(lines, new[] { LabelPattern(parts[2]) }) is { } label) return new(file, label.line, label.col);
                if (FindIn(lines, DeclarationPatterns(name)) is { } hit) return new(file, hit.line, hit.col);
                return FindIn(lines, new[] { new Regex($@"\b(program|unit)\s+({Regex.Escape(owner)})\b") }) is { } top
                    ? new(file, top.line, top.col) : new(file, 1, 1);
            }
            // Enum.Member
            foreach (string file in ordered)
            {
                var lines = Lines(file);
                var head = FindIn(lines, new[] { new Regex($@"\b(enum|flags)\s+({Regex.Escape(owner)})\b") });
                if (head == null) continue;
                var member = new Regex($@"^\s*({Regex.Escape(name)})\s*(=|,|$)");
                for (int i = head.Value.line; i < lines.Length; i++)
                {
                    if (lines[i].Contains('}')) break;
                    var m = member.Match(lines[i]);
                    if (m.Success) return new(file, i + 1, m.Groups[1].Index + 1);
                }
                return new(file, head.Value.line, head.Value.col);
            }
            return null;
        }

        // a bare name: a declaration in the current file, then anywhere; or a unit's name
        foreach (string file in ordered)
        {
            if (FindIn(Lines(file), DeclarationPatterns(parts[0]).Append(LabelPattern(parts[0])).ToArray()) is { } hit)
                return new(file, hit.line, hit.col);
        }
        foreach (string file in ordered)
        {
            if (BuildService.DeclaredName(textOf(file) ?? "") == parts[0]) return new(file, 1, 1);
        }
        return null;
    }

    private static Regex[] DeclarationPatterns(string name)
    {
        string n = Regex.Escape(name);
        return new[]
        {
            new Regex($@"^\s*({n})\s*\(\s*\)\s*(inline|noopt|fast)?\s*(\{{.*)?(//.*)?$"),   // a method
            new Regex($@"\bconst\s+[A-Za-z_][A-Za-z0-9_]*\s*(\[\s*\])?\s+({n})\b"),      // a constant
            new Regex($@"\b(enum|flags)\s+({n})\b"),                                     // an enum
        };
    }

    private static Regex LabelPattern(string name) => new($@"^\s*({Regex.Escape(name)})\s*:");

    /// <summary>The first line matching any pattern (in order of patterns), with the column of its last group.</summary>
    private static (int line, int col)? FindIn(string[] lines, IEnumerable<Regex> patterns)
    {
        foreach (var pattern in patterns)
        {
            bool inBlock = false;
            for (int i = 0; i < lines.Length; i++)
            {
                string line = lines[i];
                bool startedInBlock = inBlock;
                if (startedInBlock || line.Contains("/*")) AsmClassifier.ClassifyLine(line, ref inBlock);
                if (startedInBlock) continue;
                int comment = line.IndexOf("//", StringComparison.Ordinal);
                string code = comment >= 0 ? line[..comment] : line;
                var m = pattern.Match(code);
                if (!m.Success) continue;
                var g = m.Groups.Cast<Group>().Skip(1).Where(x => x.Success && x.Length > 0 && char.IsLetter(x.Value[0]) && x.Value is not ("enum" or "flags" or "program" or "unit" or "inline" or "noopt" or "fast")).FirstOrDefault();
                return (i + 1, (g?.Index ?? m.Index) + 1);
            }
        }
        return null;
    }
}

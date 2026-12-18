using System.Text.RegularExpressions;

namespace Hopper6502.Asm;

/// <summary>
/// Reads the program and every unit it <c>uses</c>, applying conditional assembly
/// (<c>#define</c>, <c>#ifdef</c>, <c>#if defined(..)</c> ...) line by line.
/// Lines that are switched off are kept as blank lines so line numbers stay true.
/// Units are read at the point of their <c>uses</c>, so a <c>#define</c> made before a
/// <c>uses</c> is visible inside that unit.
/// </summary>
public sealed class Preprocessor
{
    private static readonly Regex usesPattern = new(@"^\s*uses\s+""([^""]+)""", RegexOptions.Compiled);
    private static readonly Regex directivePattern = new(@"^\s*#([A-Za-z]+)\b(.*)$", RegexOptions.Compiled);

    private readonly List<AsmMessage> messages;
    private readonly HashSet<string> visited = new(StringComparer.OrdinalIgnoreCase);
    private readonly Func<string, string?> readFile;
    private readonly Func<string, IEnumerable<string>?> listFolder;

    /// <summary>Creates a preprocessor.</summary>
    /// <param name="defines">Symbols defined before the program starts (board and command-line symbols).</param>
    /// <param name="messages">Where errors go.</param>
    /// <param name="readFile">Returns a file's text, or null if it does not exist (lets the IDE supply unsaved editor text).</param>
    /// <param name="listFolder">Returns a folder's entries (full paths), or null if it is not a folder; defaults to the disk.</param>
    public Preprocessor(IEnumerable<string> defines, List<AsmMessage> messages, Func<string, string?>? readFile = null,
        Func<string, IEnumerable<string>?>? listFolder = null)
    {
        this.listFolder = listFolder ?? (folder => Directory.Exists(folder) ? Directory.EnumerateFileSystemEntries(folder) : null);
        Defines = new HashSet<string>(defines, StringComparer.Ordinal);
        this.messages = messages;
        this.readFile = readFile ?? (path => File.Exists(path) ? File.ReadAllText(path) : null);
    }

    /// <summary>Every symbol defined so far.</summary>
    public HashSet<string> Defines { get; }

    /// <summary>The files read, in the order they were read (the program first).</summary>
    public List<SourceFile> Files { get; } = new();

    /// <summary>
    /// For each file read (by full path): the symbols its conditions looked at, with their state
    /// then, and its active <c>#define</c>, <c>#undef</c> and <c>uses</c> lines in order (pre-built
    /// units, <see cref="UnitImage"/>, record what they depend on and do).
    /// </summary>
    public Dictionary<string, FileTrace> Traces { get; } = new(StringComparer.Ordinal);

    private FileTrace? trace;

    /// <summary>Reads <paramref name="path"/> and everything it uses.</summary>
    public void Process(string path)
    {
        string? full = ResolvePath(path);
        if (full == null)
        {
            messages.Add(new AsmMessage(path, 0, 0, $"file not found: {path}"));
            return;
        }
        ProcessFile(full);
    }

    private void ProcessFile(string fullPath)
    {
        if (!visited.Add(fullPath)) return;
        string? text = readFile(fullPath);
        if (text == null)
        {
            messages.Add(new AsmMessage(fullPath, 0, 0, $"file not found: {fullPath}"));
            return;
        }
        string[] raw = text.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
        string[] kept = new string[raw.Length];
        var file = new SourceFile(fullPath, kept);
        var outer = trace;
        trace = new FileTrace();
        Traces[fullPath] = trace;
        int fileIndex = Files.Count;
        Files.Add(file);

        // Each open #if: whether its current branch is active, whether any branch was taken,
        // and whether the enclosing code was active.
        var stack = new Stack<(bool active, bool taken, bool parentActive)>();
        bool active = true;
        bool inBlockComment = false;
        var pendingUses = new List<string>();

        for (int i = 0; i < raw.Length; i++)
        {
            string line = raw[i];
            kept[i] = "";
            bool startsInComment = inBlockComment;
            inBlockComment = UpdateBlockComment(line, inBlockComment);
            if (!startsInComment)
            {
                var m = directivePattern.Match(line);
                if (m.Success)
                {
                    string directive = m.Groups[1].Value;
                    string rest = StripComment(m.Groups[2].Value).Trim();
                    switch (directive)
                    {
                        case "define":
                            if (active)
                            {
                                string name = rest.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? "";
                                if (name.Length == 0) Error(fullPath, i, "symbol expected after #define");
                                else
                                {
                                    Defines.Add(name);
                                    trace.Events.Add(new TraceEvent(i + 1, TraceKind.Define, name));
                                }
                            }
                            continue;
                        case "undef":
                            if (active)
                            {
                                Defines.Remove(rest);
                                trace.Events.Add(new TraceEvent(i + 1, TraceKind.Undef, rest));
                            }
                            continue;
                        case "ifdef":
                        case "ifndef":
                        case "if":
                        {
                            bool condition;
                            if (directive == "if") condition = EvaluateCondition(rest, fullPath, i);
                            else
                            {
                                condition = Test(rest);
                                if (directive == "ifndef") condition = !condition;
                            }
                            bool branchActive = active && condition;
                            stack.Push((branchActive, condition, active));
                            active = branchActive;
                            continue;
                        }
                        case "else":
                            if (stack.Count == 0) { Error(fullPath, i, "#else without #if"); continue; }
                            {
                                var top = stack.Pop();
                                bool branchActive = top.parentActive && !top.taken;
                                stack.Push((branchActive, true, top.parentActive));
                                active = branchActive;
                            }
                            continue;
                        case "endif":
                            if (stack.Count == 0) { Error(fullPath, i, "#endif without #if"); continue; }
                            active = stack.Pop().parentActive;
                            continue;
                        case "error":
                            if (active) Error(fullPath, i, rest.Trim('"'));
                            continue;
                    }
                }
            }
            if (!active) continue;
            kept[i] = line;
            if (!startsInComment)
            {
                var u = usesPattern.Match(line);
                if (u.Success)
                {
                    string? unitPath = ResolveUses(fullPath, u.Groups[1].Value);
                    if (unitPath == null) Error(fullPath, i, $"unit not found: \"{u.Groups[1].Value}\"");
                    else
                    {
                        trace.Events.Add(new TraceEvent(i + 1, TraceKind.Uses, u.Groups[1].Value, unitPath));
                        var mine = trace;
                        ProcessFile(unitPath);
                        trace = mine;
                    }
                }
            }
        }
        if (stack.Count != 0)
        {
            messages.Add(new AsmMessage(fullPath, raw.Length, 1, "#endif expected before the end of the file"));
        }
        trace = outer;
    }

    // a condition looks at a symbol: it is recorded in the file's trace
    private bool Test(string name)
    {
        bool state = Defines.Contains(name);
        trace?.Tests.Add((name, state));
        return state;
    }

    private void Error(string path, int lineIndex, string text) =>
        messages.Add(new AsmMessage(path, lineIndex + 1, 1, text));

    private static string StripComment(string s)
    {
        int c = s.IndexOf("//", StringComparison.Ordinal);
        return c >= 0 ? s[..c] : s;
    }

    private static bool UpdateBlockComment(string line, bool inComment)
    {
        int i = 0;
        bool inString = false;
        while (i < line.Length)
        {
            if (inComment)
            {
                int close = line.IndexOf("*/", i, StringComparison.Ordinal);
                if (close < 0) return true;
                i = close + 2;
                inComment = false;
                continue;
            }
            char c = line[i];
            if (c == '"') inString = !inString;
            else if (!inString && c == '/' && i + 1 < line.Length)
            {
                if (line[i + 1] == '/') return false;
                if (line[i + 1] == '*') { inComment = true; i += 2; continue; }
            }
            i++;
        }
        return inComment;
    }

    /// <summary>Evaluates an <c>#if</c> expression: <c>defined(X)</c>, <c>!</c>, <c>&amp;&amp;</c>, <c>||</c>, parentheses.</summary>
    public bool EvaluateCondition(string text, string path = "", int lineIndex = 0)
    {
        int pos = 0;
        try
        {
            bool value = ParseOr(text, ref pos);
            SkipSpaces(text, ref pos);
            if (pos != text.Length) throw new FormatException();
            return value;
        }
        catch (FormatException)
        {
            Error(path, lineIndex, $"bad #if expression: {text}");
            return false;
        }
    }

    private bool ParseOr(string s, ref int pos)
    {
        bool value = ParseAnd(s, ref pos);
        while (Accept(s, ref pos, "||")) value = ParseAnd(s, ref pos) | value;
        return value;
    }

    private bool ParseAnd(string s, ref int pos)
    {
        bool value = ParseUnary(s, ref pos);
        while (Accept(s, ref pos, "&&")) value = ParseUnary(s, ref pos) & value;
        return value;
    }

    private bool ParseUnary(string s, ref int pos)
    {
        if (Accept(s, ref pos, "!")) return !ParseUnary(s, ref pos);
        if (Accept(s, ref pos, "("))
        {
            bool inner = ParseOr(s, ref pos);
            if (!Accept(s, ref pos, ")")) throw new FormatException();
            return inner;
        }
        SkipSpaces(s, ref pos);
        int start = pos;
        while (pos < s.Length && (char.IsLetterOrDigit(s[pos]) || s[pos] == '_')) pos++;
        string word = s[start..pos];
        if (word == "defined")
        {
            if (!Accept(s, ref pos, "(")) throw new FormatException();
            SkipSpaces(s, ref pos);
            int nameStart = pos;
            while (pos < s.Length && (char.IsLetterOrDigit(s[pos]) || s[pos] == '_')) pos++;
            string name = s[nameStart..pos];
            if (!Accept(s, ref pos, ")") || name.Length == 0) throw new FormatException();
            return Test(name);
        }
        if (word == "true") return true;
        if (word == "false") return false;
        if (word.Length > 0) return Test(word);
        throw new FormatException();
    }

    private static bool Accept(string s, ref int pos, string what)
    {
        SkipSpaces(s, ref pos);
        if (string.CompareOrdinal(s, pos, what, 0, what.Length) == 0)
        {
            // do not read "!=" as "!" etc. — none of those occur in #if
            pos += what.Length;
            return true;
        }
        return false;
    }

    private static void SkipSpaces(string s, ref int pos)
    {
        while (pos < s.Length && char.IsWhiteSpace(s[pos])) pos++;
    }

    private string? ResolveUses(string fromFile, string relative)
    {
        string dir = Path.GetDirectoryName(fromFile) ?? ".";
        string candidate = Path.Combine(dir, relative.Replace('\\', Path.DirectorySeparatorChar).Replace('/', Path.DirectorySeparatorChar));
        if (candidate.EndsWith(".asm", StringComparison.OrdinalIgnoreCase)) return ResolvePath(candidate);
        // as the board's asm does: name.asm, else the name as it is (uses "demo.sym")
        return ResolvePath(candidate + ".asm") ?? (Path.HasExtension(candidate) ? ResolvePath(candidate) : null);
    }

    /// <summary>
    /// Finds a file, ignoring letter case in every part of the path (the sources were written
    /// on Windows, where <c>uses "Debugging/Debug"</c> finds <c>debug.asm</c>).
    /// </summary>
    public string? ResolvePath(string path)
    {
        string full = Path.GetFullPath(path);
        string? root = Path.GetPathRoot(full);
        if (root != null)
        {
            // walk the path, taking each name as it is spelled on disk, so the result is the same
            // on Windows (where any spelling opens the file) and on Linux
            string current = root;
            bool onDisk = true;
            foreach (string part in full[root.Length..].Split(Path.DirectorySeparatorChar, StringSplitOptions.RemoveEmptyEntries))
            {
                var entries = onDisk ? listFolder(current)?.ToList() : null;
                string? match = entries?.FirstOrDefault(e => Path.GetFileName(e) == part)
                    ?? entries?.FirstOrDefault(e => string.Equals(Path.GetFileName(e), part, StringComparison.OrdinalIgnoreCase));
                if (match == null) onDisk = false;
                current = match ?? Path.Combine(current, part);
            }
            if (readFile(current) != null) return current;
        }
        // a file that is not on disk (unsaved text the IDE supplies) is used as named
        return readFile(full) != null ? full : null;
    }
}

/// <summary>What a <see cref="TraceEvent"/> is.</summary>
public enum TraceKind { Define, Undef, Uses }

/// <summary>An active <c>#define</c>, <c>#undef</c> or <c>uses</c> line: its line, the symbol or the path as written, and the file a <c>uses</c> found.</summary>
public sealed record TraceEvent(int Line, TraceKind Kind, string Text, string? Path = null);

/// <summary>What one file's preprocessing looked at and did (<see cref="Preprocessor.Traces"/>).</summary>
public sealed class FileTrace
{
    /// <summary>Each symbol a condition looked at, and whether it was defined then, in order.</summary>
    public List<(string Name, bool State)> Tests { get; } = new();

    /// <summary>The active <c>#define</c>, <c>#undef</c> and <c>uses</c> lines, in order.</summary>
    public List<TraceEvent> Events { get; } = new();
}

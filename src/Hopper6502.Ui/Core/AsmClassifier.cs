using Hopper6502.Asm;

namespace Hopper6502;

/// <summary>What a piece of Hopper Assembly is, for colouring.</summary>
public enum AsmKind
{
    Text,
    Comment,
    String,
    Number,
    Keyword,
    Mnemonic,
    Condition,
    Register,
    Directive,
    Type,
}

/// <summary>A classified piece of a line: from Start (0-based column), Length characters.</summary>
public readonly record struct AsmSpan(int Start, int Length, AsmKind Kind);

/// <summary>
/// Splits a line of Hopper Assembly (Docs/Assembler.md) into coloured pieces: comments,
/// strings and characters, numbers (0x, 0b, decimal), 65C02 mnemonics (the assembler's own
/// list), keywords, if-conditions, registers, preprocessor directives and types. A
/// <c>/* block */</c> comment may run over lines: the caller passes in whether the line starts
/// inside one and gets back whether it ends inside one. UI-free.
/// </summary>
public static class AsmClassifier
{
    /// <summary>The language's keywords.</summary>
    public static readonly HashSet<string> Keywords = new(StringComparer.Ordinal)
    {
        "program", "unit", "uses", "const", "enum", "flags", "friend", "reserve",
        "if", "else", "loop", "switch", "case", "default", "return", "break", "continue",
        "inline", "noopt", "fast", "overlay",
    };

    /// <summary>The flags an <c>if</c> tests.</summary>
    public static readonly HashSet<string> Conditions = new(StringComparer.Ordinal)
    {
        "Z", "NZ", "C", "NC", "MI", "PL", "V", "NV",
    };

    /// <summary>The registers, as operands (<c>ASL A</c>, <c>LDA table, X</c>, <c>switch (Y)</c>).</summary>
    public static readonly HashSet<string> Registers = new(StringComparer.Ordinal) { "A", "X", "Y" };

    /// <summary>The types of constants.</summary>
    public static readonly HashSet<string> Types = new(StringComparer.Ordinal)
    {
        "byte", "char", "uint", "int", "word", "string", "bool", "long", "float",
    };

    /// <summary>The preprocessor's directives (with their #) and the word <c>defined</c>.</summary>
    public static readonly HashSet<string> Directives = new(StringComparer.Ordinal)
    {
        "#define", "#ifdef", "#ifndef", "#if", "#else", "#endif", "#error", "defined",
    };

    private static readonly HashSet<string> Mnemonics = new(Opcodes.AllMnemonics, StringComparer.Ordinal);

    /// <summary>True for a 65C02 mnemonic (upper case, as the assembler wants them).</summary>
    public static bool IsMnemonic(string word) => Mnemonics.Contains(word);

    /// <summary>
    /// The coloured pieces of a line, in order (plain text between them is left out).
    /// <paramref name="inBlockComment"/> says whether the line starts inside a block comment
    /// and is updated to say whether it ends inside one.
    /// </summary>
    public static List<AsmSpan> ClassifyLine(string line, ref bool inBlockComment)
    {
        var spans = new List<AsmSpan>();
        int i = 0, n = line.Length;
        while (i < n)
        {
            if (inBlockComment)
            {
                int close = line.IndexOf("*/", i, StringComparison.Ordinal);
                int end = close < 0 ? n : close + 2;
                spans.Add(new AsmSpan(i, end - i, AsmKind.Comment));
                i = end;
                if (close >= 0) inBlockComment = false;
                continue;
            }
            char c = line[i];
            if (c == '/' && i + 1 < n && line[i + 1] == '/')
            {
                spans.Add(new AsmSpan(i, n - i, AsmKind.Comment));
                break;
            }
            if (c == '/' && i + 1 < n && line[i + 1] == '*')
            {
                inBlockComment = true;
                int close = line.IndexOf("*/", i + 2, StringComparison.Ordinal);
                int end = close < 0 ? n : close + 2;
                spans.Add(new AsmSpan(i, end - i, AsmKind.Comment));
                i = end;
                if (close >= 0) inBlockComment = false;
                continue;
            }
            if (c == '"' || c == '\'')
            {
                int j = i + 1;
                while (j < n && line[j] != c)
                {
                    if (line[j] == '\\' && j + 1 < n) j++;
                    j++;
                }
                int end = Math.Min(n, j + 1);
                spans.Add(new AsmSpan(i, end - i, AsmKind.String));
                i = end;
                continue;
            }
            if (char.IsDigit(c))
            {
                int j = i + 1;
                if (c == '0' && j < n && (line[j] is 'x' or 'X' or 'b' or 'B'))
                {
                    j++;
                    while (j < n && char.IsAsciiHexDigit(line[j])) j++;
                }
                else
                {
                    while (j < n && char.IsDigit(line[j])) j++;
                }
                spans.Add(new AsmSpan(i, j - i, AsmKind.Number));
                i = j;
                continue;
            }
            if (c == '#' && i + 1 < n && char.IsLetter(line[i + 1]))
            {
                int j = i + 1;
                while (j < n && char.IsLetter(line[j])) j++;
                string word = line[i..j];
                if (Directives.Contains(word)) spans.Add(new AsmSpan(i, j - i, AsmKind.Directive));
                i = j;
                continue;
            }
            if (char.IsLetter(c) || c == '_')
            {
                int j = i + 1;
                while (j < n && (char.IsLetterOrDigit(line[j]) || line[j] == '_' || line[j] == '.')) j++;
                string word = line[i..j];
                var kind = Classify(word);
                if (kind != AsmKind.Text) spans.Add(new AsmSpan(i, j - i, kind));
                i = j;
                continue;
            }
            i++;
        }
        return spans;
    }

    /// <summary>The kind of a whole word (an identifier, possibly dotted).</summary>
    public static AsmKind Classify(string word)
    {
        if (word.Contains('.')) return AsmKind.Text;
        if (Keywords.Contains(word)) return AsmKind.Keyword;
        if (Types.Contains(word)) return AsmKind.Type;
        if (word == "defined") return AsmKind.Directive;
        if (Registers.Contains(word)) return AsmKind.Register;
        if (Conditions.Contains(word)) return AsmKind.Condition;
        if (Mnemonics.Contains(word)) return AsmKind.Mnemonic;
        return AsmKind.Text;
    }

    /// <summary>For each line of a text, whether it starts inside a block comment.</summary>
    public static bool[] BlockCommentStarts(IReadOnlyList<string> lines)
    {
        var starts = new bool[lines.Count];
        bool inside = false;
        for (int i = 0; i < lines.Count; i++)
        {
            starts[i] = inside;
            if (inside || lines[i].Contains("/*", StringComparison.Ordinal)) ClassifyLine(lines[i], ref inside);
        }
        return starts;
    }
}

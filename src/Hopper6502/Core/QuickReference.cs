using System.Text.RegularExpressions;

namespace Hopper6502;

/// <summary>What a block of a Markdown page is.</summary>
public enum DocBlockKind { Heading1, Heading2, Heading3, Paragraph, Code, Table, Bullet, Rule }

/// <summary>A block of a page: a heading, a paragraph, code, a table (rows of cells) or a bullet.</summary>
public sealed record DocBlock(DocBlockKind Kind, string Text, IReadOnlyList<IReadOnlyList<string>>? Rows = null);

/// <summary>
/// Help → Quick Reference: the pages in <see cref="Pages"/> as simple blocks (the Markdown the
/// docs use: headings, paragraphs, fenced code, tables, bullets), and the entry for a word for
/// F1 (a system call, a keyword, a mnemonic or a shell command). UI-free.
/// </summary>
public static partial class QuickReference
{
    /// <summary>
    /// The files in Docs/ the Quick Reference shows, in order: the language, the system calls
    /// and the BIOS shell's console commands.
    /// </summary>
    public static readonly string[] Pages = { "Assembler.md", "API.md", "Shell.md" };

    /// <summary>Splits Markdown into blocks; paragraphs are joined lines.</summary>
    public static List<DocBlock> Parse(string markdown)
    {
        var blocks = new List<DocBlock>();
        var lines = markdown.Replace("\r\n", "\n").Split('\n');
        var paragraph = new List<string>();
        void Flush()
        {
            if (paragraph.Count > 0) blocks.Add(new DocBlock(DocBlockKind.Paragraph, string.Join(" ", paragraph)));
            paragraph.Clear();
        }
        for (int i = 0; i < lines.Length; i++)
        {
            string line = lines[i];
            string trimmed = line.Trim();
            if (trimmed.StartsWith("```", StringComparison.Ordinal))
            {
                Flush();
                var code = new List<string>();
                for (i++; i < lines.Length && !lines[i].Trim().StartsWith("```", StringComparison.Ordinal); i++) code.Add(lines[i]);
                blocks.Add(new DocBlock(DocBlockKind.Code, string.Join("\n", code)));
                continue;
            }
            if (trimmed.Length == 0) { Flush(); continue; }
            if (trimmed == "---") { Flush(); blocks.Add(new DocBlock(DocBlockKind.Rule, "")); continue; }
            if (trimmed.StartsWith('#'))
            {
                Flush();
                int level = trimmed.TakeWhile(c => c == '#').Count();
                var kind = level == 1 ? DocBlockKind.Heading1 : level == 2 ? DocBlockKind.Heading2 : DocBlockKind.Heading3;
                blocks.Add(new DocBlock(kind, trimmed[level..].Trim()));
                continue;
            }
            if (trimmed.StartsWith('|'))
            {
                Flush();
                var rows = new List<IReadOnlyList<string>>();
                for (; i < lines.Length && lines[i].Trim().StartsWith('|'); i++)
                {
                    var cells = SplitRow(lines[i].Trim());
                    if (cells.All(c => Regex.IsMatch(c, @"^:?-+:?$"))) continue;   // the |---| line
                    rows.Add(cells);
                }
                i--;
                blocks.Add(new DocBlock(DocBlockKind.Table, "", rows));
                continue;
            }
            if (trimmed.StartsWith("- ", StringComparison.Ordinal) || trimmed.StartsWith("* ", StringComparison.Ordinal) || NumberedRegex().IsMatch(trimmed))
            {
                Flush();
                string text = trimmed.StartsWith('-') || trimmed.StartsWith('*') ? trimmed[2..] : trimmed;
                // continuation lines of the bullet
                while (i + 1 < lines.Length && lines[i + 1].StartsWith("  ", StringComparison.Ordinal) && lines[i + 1].Trim().Length > 0
                       && !lines[i + 1].Trim().StartsWith("- ", StringComparison.Ordinal))
                    text += " " + lines[++i].Trim();
                blocks.Add(new DocBlock(DocBlockKind.Bullet, text));
                continue;
            }
            paragraph.Add(trimmed);
        }
        Flush();
        return blocks;
    }

    private static List<string> SplitRow(string row)
    {
        string inner = row.Trim('|');
        var cells = new List<string>();
        var cell = new System.Text.StringBuilder();
        bool code = false;
        for (int i = 0; i < inner.Length; i++)
        {
            char c = inner[i];
            if (c == '`') code = !code;
            if (c == '\\' && i + 1 < inner.Length && inner[i + 1] == '|') { cell.Append('|'); i++; continue; }
            if (c == '|' && !code) { cells.Add(cell.ToString().Trim()); cell.Clear(); continue; }
            cell.Append(c);
        }
        cells.Add(cell.ToString().Trim());
        return cells;
    }

    /// <summary>
    /// The block to show for a word, or -1: a system call's entry (<c>PrintString</c>, or the
    /// applet wrapper's <c>Print.String</c>), a heading naming it (<c>if</c>, <c>switch</c>,
    /// <c>reserve</c>), the instructions section for a mnemonic, or else the first block with
    /// the word in code.
    /// </summary>
    public static int Find(IReadOnlyList<DocBlock> blocks, string word)
    {
        if (string.IsNullOrWhiteSpace(word)) return -1;
        string joined = word.Replace(".", "");
        // a system call's own entry: its name in bold in a table
        for (int i = 0; i < blocks.Count; i++)
            if (blocks[i].Rows is { } rows && rows.Any(r => r.Any(c => c.Contains($"**{joined}**", StringComparison.OrdinalIgnoreCase))))
                return i;
        // a heading that names it
        for (int i = 0; i < blocks.Count; i++)
            if (blocks[i].Kind is DocBlockKind.Heading2 or DocBlockKind.Heading3 &&
                (blocks[i].Text.Contains($"`{word}`", StringComparison.Ordinal) || blocks[i].Text.Equals(word, StringComparison.OrdinalIgnoreCase)))
                return i;
        if (AsmClassifier.IsMnemonic(word.ToUpperInvariant()))
            for (int i = 0; i < blocks.Count; i++)
                if (blocks[i].Kind is DocBlockKind.Heading2 && blocks[i].Text == "Instructions") return i;
        for (int i = 0; i < blocks.Count; i++)
        {
            bool inTable = blocks[i].Rows?.Any(r => r.Any(c => c.Contains($"`{word}`", StringComparison.Ordinal) || c == joined)) ?? false;
            if (inTable || blocks[i].Text.Contains($"`{word}`", StringComparison.Ordinal)) return i;
        }
        return -1;
    }

    /// <summary>Splits text at `code` spans: (text, isCode) pieces, with ** bold markers dropped.</summary>
    public static List<(string Text, bool Code)> Inline(string text)
    {
        var pieces = new List<(string, bool)>();
        var parts = text.Replace("**", "").Split('`');
        for (int i = 0; i < parts.Length; i++)
            if (parts[i].Length > 0) pieces.Add((parts[i], i % 2 == 1));
        return pieces;
    }

    [GeneratedRegex(@"^\d+\.\s")]
    private static partial Regex NumberedRegex();
}

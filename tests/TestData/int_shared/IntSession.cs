using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace IntShared;

/// <summary>
/// A board with int in its shell, as a shared session drives it: the
/// shell's prompt showing when it is handed over.
/// </summary>
public interface IIntBoard
{
    /// <summary>Runs the board a little; false once it has had long
    /// enough for one typed line.</summary>
    bool Run();

    /// <summary>Everything the console has said so far.</summary>
    string Output { get; }

    /// <summary>Types keys; starts <see cref="Run"/>'s time again.</summary>
    void Type(string keys);
}

/// <summary>
/// **One shared session of int**, read from its text file and played on a
/// board (README.md, beside this file, has the format). The file and this
/// class are the same in both repositories, so a session means the same
/// thing on every machine.
/// </summary>
public sealed class IntSession
{
    /// <summary>The 6502's int, and Ken's: Reggie, the Altoid-86 and the
    /// Pi, whose int is one C source.</summary>
    public const char Hopper6502 = '6', Ken = 'K';

    private sealed record Row(string Marks, string Text);

    private readonly List<Row> rows = new();

    public string Name { get; }

    /// <summary>Why Ken's int does not do this yet, or null.</summary>
    public string? NotYetOnKen { get; private set; }

    /// <summary>The files the session loads: a name and its text.</summary>
    public List<(string Name, string Text)> Files { get; } = new();

    private IntSession(string name) => Name = name;

    /// <summary>Reads a session; throws where the file is not one.</summary>
    public static IntSession Parse(string name, string text)
    {
        var session = new IntSession(name);
        string[] lines = text.Replace("\r", "").Split('\n');
        for (int n = 0; n < lines.Length; n++)
        {
            string line = lines[n];
            FormatException Wrong(string why) => new($"{name}, line {n + 1}: {why}: {line}");
            const string notYet = "NOT YET ON KEN: ", file = "FILE: ";
            if (line.Length < 4 || line[3] != '|' || !line[..3].All(c => " 6KLF".Contains(c)))
            {
                if (line.Contains('|')) throw Wrong("a '|' that is not in the fourth column");
                if (line.StartsWith(notYet, StringComparison.Ordinal)) session.NotYetOnKen = line[notYet.Length..];
                if (line.StartsWith(file, StringComparison.Ordinal)) session.Files.Add((line[file.Length..], ""));
                continue;
            }
            string marks = line[..3].Replace(" ", ""), body = Unescape(line[4..]);
            if (marks.Contains('F'))
            {
                if (session.Files.Count == 0) throw Wrong("a file's line before its FILE:");
                (string to, string so) = session.Files[^1];
                session.Files[^1] = (to, so + body + "\n");
                continue;
            }
            session.rows.Add(new Row(marks, body));
        }
        foreach (char machine in new[] { Hopper6502, Ken })
        {
            Row? last = session.For(machine).LastOrDefault();
            if (last is null || Typed(last.Text) is not (_, "")) throw new FormatException($"{name}: the last line is not a bare prompt");
        }
        return session;
    }

    /// <summary>The console's lines on one machine.</summary>
    private List<Row> For(char machine)
    {
        char other = machine == Ken ? Hopper6502 : Ken;
        return rows.Where(row => !row.Marks.Contains(other)).ToList();
    }

    private static string Unescape(string text) =>
        text.Replace("\\a", "\a").Replace("\\e", "\u001b").Replace("\\i", "\t");

    /// <summary>What the console shows before the typing in a line, and
    /// what is typed; null for a line nothing is typed in.</summary>
    private static (string Prompt, string Keys)? Typed(string line)
    {
        int tab = line.IndexOf('\t');
        if (tab >= 0) return (line[..tab], line[(tab + 1)..]);
        int at = line.StartsWith('\a') ? 1 : 0;
        return line.Length > at && line[at] == '>' ? (line[..(at + 1)], line[(at + 1)..]) : null;
    }

    /// <summary>
    /// Starts int, types each line once the console reads as the session
    /// says up to it, and leaves int again. Null when all of it came;
    /// otherwise what differed first, the board then left as it was.
    /// </summary>
    public string? Play(char machine, IIntBoard board)
    {
        List<Row> script = For(machine);
        int from = board.Output.Length;
        board.Type("int\r");
        var expected = new List<(Row Row, bool Echo)> { (new Row("", "int"), true) };
        foreach (Row row in script)
        {
            if (Typed(row.Text) is not var (prompt, keys))
            {
                expected.Add((row, false));
                continue;
            }
            expected.Add((new Row("", prompt), false));
            if (Await(board, from, expected) is string report) return report;
            if (ReferenceEquals(row, script[^1])) break;
            from = board.Output.Length;
            board.Type(keys + "\r");
            expected.Clear();
            expected.Add((new Row("", keys), true));
        }
        from = board.Output.Length;
        board.Type("\u0004");
        while (!board.Output[from..].EndsWith("$ ", StringComparison.Ordinal))
        {
            if (!board.Run()) return $"{Name}: int did not leave at Ctrl+D";
        }
        return null;
    }

    /// <summary>Runs until the console from <paramref name="from"/> is the
    /// lines expected, the last of them not ended; a report at the first
    /// line that is another, or when the time is up.</summary>
    private string? Await(IIntBoard board, int from, List<(Row Row, bool Echo)> expected)
    {
        while (true)
        {
            bool more = board.Run();
            string[] got = board.Output[from..].Replace("\r", "").Split('\n');
            int ended = got.Length - 1;
            bool wrong = got.Length > expected.Count;
            for (int n = 0; n < ended && !wrong; n++) wrong = !Same(got[n], expected[n].Row, expected[n].Echo);
            if (!wrong && got.Length == expected.Count)
            {
                string last = expected[^1].Row.Text;
                if (got[^1] == last) return null;
                wrong = !last.StartsWith(got[^1], StringComparison.Ordinal);
            }
            if (!wrong && more) continue;
            return $"{Name}: {(wrong ? "the console differs" : "the board said no more")}\n--- it said\n{Show(string.Join("\n", got))}\n"
                + $"--- the session says\n{Show(string.Join("\n", expected.Select(e => e.Row.Text)))}";
        }
    }

    /// <summary>A line of the console beside the session's: a listing's
    /// blanks outside quotes are each machine's own, and a typed line may
    /// be shown in capitals or as typed.</summary>
    private static bool Same(string got, Row want, bool echo) =>
        echo ? got.Equals(want.Text, StringComparison.OrdinalIgnoreCase)
        : want.Marks.Contains('L') ? Squeezed(got) == Squeezed(want.Text)
        : got == want.Text;

    private static string Squeezed(string line)
    {
        var kept = new StringBuilder();
        bool quoted = false;
        foreach (char c in line)
        {
            if (c == '"') quoted = !quoted;
            if (c != ' ' || quoted) kept.Append(c);
        }
        return kept.ToString();
    }

    private static string Show(string text) => text.Replace("\a", "\\a").Replace("\u001b", "\\e");
}

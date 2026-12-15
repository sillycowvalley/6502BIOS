using System.Text.RegularExpressions;

namespace Hopper6502.IdeTests;

/// <summary>
/// The board's bill of materials (Boards/HopperSBCv2/HopperSBCv2_BOM.html, printed to the PDF
/// the board page offers) names every part HopperSBCv2.md's Parts table does.
/// </summary>
public partial class BomTests
{
    [GeneratedRegex(@"\b(SW|U|R|C|D|X|Y|J|H)(\d{1,2})(?:-(?:SW|U|R|C|D|X|Y|J|H)?(\d{1,2}))?\b")]
    private static partial Regex RefPattern();

    /// <summary>The references in a text, ranges ("R10-R14") spelled out.</summary>
    private static HashSet<string> References(string text)
    {
        var refs = new HashSet<string>(StringComparer.Ordinal);
        foreach (Match m in RefPattern().Matches(text))
        {
            int first = int.Parse(m.Groups[2].Value), last = m.Groups[3].Success ? int.Parse(m.Groups[3].Value) : first;
            for (int n = first; n <= last; n++) refs.Add(m.Groups[1].Value + n);
        }
        return refs;
    }

    [Fact]
    public void TheBomNamesEveryPartOfTheBoard()
    {
        string board = Path.Combine(TestPaths.Root, "Boards", "HopperSBCv2");
        string doc = File.ReadAllText(Path.Combine(board, "HopperSBCv2.md")).Replace("\r", "");
        int start = doc.IndexOf("\n## Parts\n", StringComparison.Ordinal);
        int end = doc.IndexOf("\n## ", start + 1, StringComparison.Ordinal);
        var rows = doc[start..end].Split('\n').Where(l => l.StartsWith("| ", StringComparison.Ordinal) && !l.StartsWith("| Ref", StringComparison.Ordinal));
        var parts = new HashSet<string>(StringComparer.Ordinal);
        foreach (string row in rows)
        {
            var cells = row.Split('|');
            parts.UnionWith(References(cells[1] + " " + cells[2]));     // the Ref and Part columns
        }
        Assert.Contains("U1", parts);
        Assert.Contains("C14", parts);                                   // named in SW2's row
        var bom = References(File.ReadAllText(Path.Combine(board, "HopperSBCv2_BOM.html")));
        Assert.Empty(parts.Where(p => !bom.Contains(p)).Order(StringComparer.Ordinal));
        Assert.True(File.Exists(Path.Combine(board, "HopperSBCv2_BOM.pdf")));
    }
}

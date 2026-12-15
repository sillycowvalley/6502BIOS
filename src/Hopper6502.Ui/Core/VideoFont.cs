using System.Globalization;

namespace Hopper6502;

/// <summary>
/// The console's font: the Reggie video card's, 256 glyphs of 8 x 16 dots in IBM code page 437's
/// order, read from the embedded `Fonts/VIDFONT_R16.txt` (ported from TTLSim's
/// `Ida/Source/Reggie16.Core/VideoFont.cs`; the text from `Data/Circuits/Reggie CPU/Source`). Each
/// glyph is 16 rows from the top, bit 7 of each the leftmost dot. A modified version of Terminus
/// 8 x 16 by Dimitar Zhekov, under the SIL Open Font License 1.1: `VIDFONT_R16_OFL.txt` goes
/// beside every build, and the font is never called Terminus, the name the licence reserves.
/// </summary>
public sealed class VideoFont
{
    public const int Glyphs = 256, Rows = 16;

    private readonly byte[][] glyphs;

    private VideoFont(byte[][] glyphs) => this.glyphs = glyphs;

    private static readonly Lazy<VideoFont> card = new(() =>
    {
        using Stream stream = typeof(VideoFont).Assembly.GetManifestResourceStream("VIDFONT_R16.txt")
            ?? throw new InvalidOperationException("The IDE carries no VIDFONT_R16.txt.");
        using var reader = new StreamReader(stream);
        return Parse(reader.ReadToEnd());
    });

    /// <summary>The card's font, built in.</summary>
    public static VideoFont Card => card.Value;

    /// <summary>Glyph <paramref name="code"/>'s sixteen rows from the top, bit 7 the leftmost dot.</summary>
    public byte[] Glyph(int code) => glyphs[code & 0xFF];

    /// <summary>
    /// Reads the font's text: comment lines (`//`) and blank lines ignored, then for each code from
    /// 0x00 to 0xFF in order a line `0xNN U+XXXX ...` and sixteen rows of eight dots, `X` or `.`.
    /// </summary>
    public static VideoFont Parse(string text)
    {
        string[] lines = text.ReplaceLineEndings("\n").Split('\n');
        var glyphs = new byte[Glyphs][];
        int code = 0, n = 0;
        while (true)
        {
            while (n < lines.Length && (lines[n].Trim().Length == 0 || lines[n].StartsWith("//"))) n++;
            if (n == lines.Length) break;
            if (code == Glyphs) throw Fault(n, "a glyph past 0xFF");
            string[] head = lines[n].Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (head.Length < 2 || head[0] != $"0x{code:X2}" || !head[1].StartsWith("U+")
                || !int.TryParse(head[1][2..], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out _))
                throw Fault(n, $"expected the line naming 0x{code:X2}");
            n++;
            var rows = new byte[Rows];
            for (int r = 0; r < Rows; r++, n++)
            {
                string row = n < lines.Length ? lines[n].TrimEnd() : "";
                if (row.Length != 8 || row.Any(c => c != 'X' && c != '.')) throw Fault(n, $"row {r} of 0x{code:X2} is not eight of X and .");
                for (int x = 0; x < 8; x++)
                    if (row[x] == 'X') rows[r] |= (byte)(0x80 >> x);
            }
            glyphs[code++] = rows;
        }
        if (code != Glyphs) throw new FormatException($"The font has {code} glyphs, not {Glyphs}.");
        return new VideoFont(glyphs);
    }

    private static FormatException Fault(int line, string what) => new($"Line {line + 1}: {what}.");
}

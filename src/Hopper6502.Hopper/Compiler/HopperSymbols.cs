using System.Globalization;
using System.Text;

namespace Hopper6502.Hopper.Compiler;

/// <summary>
/// A debug build's .hsym, after Reggie-16's (<c>Hopper_Debugger.md</c>): text, one record a line,
/// numbers in decimal.
/// <code>
/// F n path                 a source file and its number (a LINE's operand: n * 2048 + the line)
/// M offset name            a method: its image offset and vasm name (MAIN is the entry, Hopper())
/// G index kind offset type name   a global, in the image's order: its TypeKind, its offset in the
///                          globals' block, its Hopper type and vasm name
/// V method slot kind from to type name   a parameter or local: its method's vasm name, its slot, its
///                          TypeKind (128 more for a ref), the lines it is live on (from up to, not with,
///                          to; a parameter's from is 0: always), its Hopper type and name
/// R type                   a record type the program uses, then its members:
/// N slot type name         a member: its first slot in the record, its Hopper type and name
/// X offset word            a LINE: its image offset and operand
/// </code>
/// hvmd knows nothing of this: the debugger reads it to turn LINE operands and image offsets into
/// source lines, methods and names.
/// </summary>
public sealed class HopperSymbols
{
    /// <summary>The source files a debug build can have, and the lines a file can have (one less).</summary>
    public const int MaxFiles = 32, MaxLine = 2048;

    public List<string> Files { get; } = new();
    public List<(int Offset, string Name)> Methods { get; } = new();
    public List<HopperGlobal> Globals { get; } = new();
    public List<HopperVariable> Variables { get; } = new();

    /// <summary>Each record type's members: name, first slot, Hopper type.</summary>
    public Dictionary<string, List<(string Name, int Slot, string Type)>> Records { get; } = new(StringComparer.Ordinal);

    /// <summary>A method's parameters, and the locals live on a line (Reggie-16's rule: from their declaration's line up to their block's closing brace's).</summary>
    public IEnumerable<HopperVariable> LiveAt(string method, int line) =>
        Variables.Where(v => v.Method == method && (v.From == 0 || (line >= v.From && line < v.To)));

    /// <summary>A method's vasm name from its display name ("Hopper" is MAIN).</summary>
    public static string VasmName(string method) => method == "Hopper" ? "MAIN" : method;

    /// <summary>Each LINE's operand, by its image offset.</summary>
    public SortedDictionary<int, int> Lines { get; } = new();

    /// <summary>The file and line a LINE's operand names, or null when the file is not known.</summary>
    public (string File, int Line)? Place(int word)
    {
        int file = word / MaxLine;
        return file < Files.Count ? (Files[file], word % MaxLine) : null;
    }

    /// <summary>The LINE operand of a line in a file, or null when the file is not in the build.</summary>
    public int? Word(string file, int line)
    {
        int n = Files.FindIndex(f => string.Equals(Path.GetFullPath(f), Path.GetFullPath(file), StringComparison.OrdinalIgnoreCase));
        return n < 0 ? null : n * MaxLine + line;
    }

    /// <summary>The method an image offset is in ("Hopper" for the entry), or null.</summary>
    public string? MethodAt(int offset)
    {
        string? name = null;
        foreach (var (start, method) in Methods)
        {
            if (start > offset) break;
            name = method == "MAIN" ? "Hopper" : method;
        }
        return name;
    }

    /// <summary>The operand of the last LINE before an image offset (the line a call returns into), or null.</summary>
    public int? WordBefore(int offset)
    {
        int? word = null;
        foreach (var (at, w) in Lines)
        {
            if (at >= offset) break;
            word = w;
        }
        return word;
    }

    /// <summary>The .hsym of a debug build.</summary>
    public static string Write(HopperResult build)
    {
        var sb = new StringBuilder();
        for (int i = 0; i < build.Files.Count; i++) sb.Append("F ").Append(i).Append(' ').Append(build.Files[i]).Append('\n');
        foreach (var (name, offset) in build.Methods.OrderBy(m => m.Value))
            sb.Append("M ").Append(offset).Append(' ').Append(name).Append('\n');
        for (int i = 0; i < build.Globals.Count; i++)
        {
            var g = build.Globals[i];
            sb.Append($"G {i} {g.Kind} {g.Offset} {g.Type} {g.Name}\n");
        }
        foreach (var v in build.Variables)
            sb.Append($"V {v.Method} {v.Slot} {v.Kind} {v.From} {(v.To == int.MaxValue ? 0 : v.To)} {v.Type} {v.Name}\n");
        foreach (var (type, members) in build.Records)
        {
            sb.Append($"R {type}\n");
            foreach (var (name, slot, memberType) in members) sb.Append($"N {slot} {memberType} {name}\n");
        }
        byte[] image = build.Program?.Image ?? Array.Empty<byte>();
        foreach (int offset in build.Lines.Keys)
            if (offset + 3 < image.Length && image[offset] == (byte)OpCode.EXT && image[offset + 1] == ((ushort)OpCode.LINE & 0xFF))
                sb.Append("X ").Append(offset).Append(' ').Append(image[offset + 2] | image[offset + 3] << 8).Append('\n');
        return sb.ToString();
    }

    /// <summary>Reads a .hsym (records it does not know are passed over).</summary>
    public static HopperSymbols Parse(string text)
    {
        var symbols = new HopperSymbols();
        List<(string, int, string)>? record = null;
        foreach (string raw in text.Split('\n'))
        {
            string line = raw.TrimEnd('\r');
            if (line.Length < 2 || line[1] != ' ') continue;
            string[] parts = line[2..].Split(' ');
            switch (line[0])
            {
                case 'F' when parts.Length >= 2:
                    int n = Number(parts[0]);
                    while (symbols.Files.Count <= n) symbols.Files.Add("");
                    symbols.Files[n] = line[(2 + parts[0].Length + 1)..];
                    break;
                case 'M' when parts.Length >= 2:
                    symbols.Methods.Add((Number(parts[0]), parts[1]));
                    break;
                case 'G' when parts.Length >= 5:
                    symbols.Globals.Add(new HopperGlobal(parts[4], Number(parts[1]), Number(parts[2]), parts[3]));
                    break;
                case 'V' when parts.Length >= 7:
                    int to = Number(parts[4]);
                    symbols.Variables.Add(new HopperVariable(parts[0], Number(parts[1]), Number(parts[2]), Number(parts[3]), to == 0 ? int.MaxValue : to, parts[5], parts[6]));
                    break;
                case 'R' when parts.Length >= 1:
                    symbols.Records[parts[0]] = record = new List<(string, int, string)>();
                    break;
                case 'N' when parts.Length >= 3 && record != null:
                    record.Add((parts[2], Number(parts[0]), parts[1]));
                    break;
                case 'X' when parts.Length >= 2:
                    symbols.Lines[Number(parts[0])] = Number(parts[1]);
                    break;
            }
        }
        symbols.Methods.Sort((a, b) => a.Offset.CompareTo(b.Offset));
        return symbols;
    }

    private static int Number(string text) => int.Parse(text, NumberStyles.Integer, CultureInfo.InvariantCulture);
}

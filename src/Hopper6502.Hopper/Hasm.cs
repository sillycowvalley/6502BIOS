using System.Globalization;
using System.Text;

namespace Hopper6502.Hopper;

/// <summary>A message from <see cref="Hasm"/>: the source line (from 1) and the text.</summary>
public sealed record VasmMessage(int Line, string Text)
{
    public override string ToString() => $"Line {Line}: {Text}";
}

/// <summary>What <see cref="Hasm.Assemble"/> made.</summary>
public sealed class VasmResult
{
    public List<VasmMessage> Messages { get; } = new();
    public bool Success => Messages.Count == 0;
    public ProgramFile? Program { get; set; }

    /// <summary>Each function's image offset, by name (<c>.MAIN</c> is "MAIN").</summary>
    public Dictionary<string, int> Functions { get; } = new(StringComparer.Ordinal);

    /// <summary>The source line of each instruction, by its image offset.</summary>
    public SortedDictionary<int, int> Lines { get; } = new();
}

/// <summary>
/// The VM assembler: <c>.hsa</c> source to a <see cref="ProgramFile"/>, the program <c>hvm</c> runs; the
/// IDE's Hopper compiler writes its code as this source. The language is in
/// <c>Applets/Hopper/VM/Docs/HVM.md</c>.
/// </summary>
public static class Hasm
{
    private enum Section { None, Const, Data, Globals, Code }

    private enum NameKind { Constant, Image, Global }

    private sealed record Name(NameKind Kind, int Value);

    private sealed record Patch(int At, string Name, int Line, bool Relative, string Function);

    public static VasmResult Assemble(string source)
    {
        var result = new VasmResult();
        var image = new List<byte>();
        var fixups = new List<int>();
        var names = new Dictionary<string, Name>(StringComparer.Ordinal);
        var labels = new Dictionary<string, int>(StringComparer.Ordinal);   // "function:label"
        var patches = new List<Patch>();
        int globals = 0;
        int entry = -1;
        byte flags = 0;   // bit 0: a float instruction or a float service: the program needs hvmf; bit 1: LINE, a debug build (hvmd)
        string function = "";
        bool needsEnter = false;           // a .FUNC starts with ENTER: CALL takes its operand without a test
        var section = Section.None;
        var lines = source.Replace("\r", "").Split('\n');

        void Error(int line, string text) => result.Messages.Add(new VasmMessage(line, text));

        bool Define(int line, string name, Name value)
        {
            if (names.ContainsKey(name)) { Error(line, $"'{name}' is already defined"); return false; }
            names[name] = value;
            return true;
        }

        void Operand(Operand part, string operand, OpCode op, int line)
        {
            switch (part)
            {
                case Hopper.Operand.Byte:
                {
                    int? v = Value(operand, names);
                    if (v == null || v < -128 || v > 255) { Error(line, $"'{operand}' is not a byte"); break; }
                    image.Add((byte)v.Value);
                    break;
                }
                case Hopper.Operand.Word:
                {
                    int? v = Value(operand, names);
                    if (v == null || v < -32768 || v > 65535) { Error(line, $"'{operand}' is not a word"); break; }
                    image.Add((byte)v.Value);
                    image.Add((byte)(v.Value >> 8));
                    break;
                }
                case Hopper.Operand.Relative:
                    if (!IsName(operand)) { Error(line, $"{op} needs a label"); break; }
                    patches.Add(new Patch(image.Count, operand, line, true, function));
                    image.Add(0);
                    break;
                case Hopper.Operand.Address:
                {
                    if (!IsName(operand) || names.TryGetValue(operand, out var c) && c.Kind == NameKind.Constant)
                    {
                        int? v = Value(operand, names);
                        if (v == null || v < 0 || v > 65535) { Error(line, $"'{operand}' is not an address"); break; }
                        image.Add((byte)v.Value);
                        image.Add((byte)(v.Value >> 8));
                        break;
                    }
                    fixups.Add(image.Count);
                    patches.Add(new Patch(image.Count, operand, line, false, function));
                    image.Add(0);
                    image.Add(0);
                    break;
                }
            }
        }

        for (int n = 0; n < lines.Length && result.Messages.Count == 0; n++)
        {
            int line = n + 1;
            var tokens = Tokenize(lines[n], line, Error);
            if (tokens == null || tokens.Count == 0) continue;
            string first = tokens[0];

            if (first.StartsWith('.'))
            {
                switch (first)
                {
                    case ".CONST": section = Section.Const; break;
                    case ".DATA": section = Section.Data; break;
                    case ".GLOBALS": section = Section.Globals; break;
                    case ".MAIN":
                    case ".FUNC":
                        function = first == ".MAIN" ? "MAIN" : tokens.Count == 2 ? tokens[1] : "";
                        if (function.Length == 0 || !IsName(function)) { Error(line, ".FUNC needs a name"); break; }
                        if (!Define(line, function, new Name(NameKind.Image, image.Count))) break;
                        result.Functions[function] = image.Count;
                        if (first == ".MAIN") entry = image.Count;
                        section = Section.Code;
                        needsEnter = first == ".FUNC";
                        break;
                    default: Error(line, $"unknown section {first}"); break;
                }
                if (first != ".FUNC" && tokens.Count != 1) Error(line, "nothing may follow " + first);
                continue;
            }

            switch (section)
            {
                case Section.Const:
                {
                    if (tokens.Count != 2 || !IsName(first)) { Error(line, "a constant is NAME value"); break; }
                    int? v = Value(tokens[1], names);
                    if (v == null) { Error(line, $"bad value '{tokens[1]}'"); break; }
                    Define(line, first, new Name(NameKind.Constant, v.Value));
                    break;
                }
                case Section.Data:
                {
                    if (tokens.Count == 2 && IsName(first) && tokens[1].StartsWith('"'))
                    {
                        if (!Define(line, first, new Name(NameKind.Image, image.Count))) break;
                        image.AddRange(HeapObject.StringConstant(tokens[1][1..]));
                        break;
                    }
                    if ((first == "byte" || first == "word") && tokens.Count >= 3 && IsName(tokens[1]))
                    {
                        if (!Define(line, tokens[1], new Name(NameKind.Image, image.Count))) break;
                        foreach (string t in tokens.Skip(2))
                        {
                            int? v = Value(t, names);
                            if (v == null) { Error(line, $"bad value '{t}'"); break; }
                            image.Add((byte)v.Value);
                            if (first == "word") image.Add((byte)(v.Value >> 8));
                        }
                        break;
                    }
                    Error(line, "data is NAME \"text\", byte NAME values or word NAME values");
                    break;
                }
                case Section.Globals:
                {
                    if (tokens.Count != 2 || (first != "word" && first != "long") || !IsName(tokens[1]))
                    {
                        Error(line, "a global is word NAME or long NAME");
                        break;
                    }
                    if (Define(line, tokens[1], new Name(NameKind.Global, globals))) globals += first == "word" ? 2 : 4;
                    break;
                }
                case Section.Code:
                {
                    int i = 0;
                    if (first.EndsWith(':'))
                    {
                        string label = first[..^1];
                        if (!IsName(label)) { Error(line, $"bad label '{first}'"); break; }
                        if (!labels.TryAdd(function + ":" + label, image.Count)) { Error(line, $"label '{label}' is already defined"); break; }
                        i = 1;
                        if (tokens.Count == 1) break;
                    }
                    if (!OpCodes.TryParse(tokens[i], out var op)) { Error(line, $"unknown instruction '{tokens[i]}'"); break; }
                    if (needsEnter && op != OpCode.ENTER) { Error(line, "a .FUNC starts with ENTER"); break; }
                    needsEnter = false;
                    var kind = OpCodes.OperandOf(op);
                    var parts = OpCodes.PartsOf(kind);
                    int count = tokens.Count - i - 1;
                    if (count != parts.Length)
                    {
                        Error(line, parts.Length == 0 ? $"{op} takes no operand"
                            : parts.Length == 1 ? $"{op} needs an operand" : $"{op} needs {parts.Length} operands");
                        break;
                    }
                    result.Lines[image.Count] = line;
                    if ((op >= OpCode.FADD && op <= OpCode.FTOL) || op is OpCode.FADDL or OpCode.FSUBL or OpCode.FMULL or OpCode.FGT || (op == OpCode.SYS && Value(tokens[i + 1], names) >= (int)Service.FloatToString)) flags |= 1;
                    if (op == OpCode.LINE) flags |= 2;
                    if (OpCodes.IsExtended(op)) image.Add((byte)OpCode.EXT);
                    image.Add((byte)op);
                    for (int k = 0; k < parts.Length && result.Messages.Count == 0; k++)
                        Operand(parts[k], tokens[i + 1 + k], op, line);
                    break;
                }
                default:
                    Error(line, "a section (.CONST, .DATA, .GLOBALS, .FUNC or .MAIN) must come first");
                    break;
            }
        }

        if (result.Messages.Count == 0 && entry < 0) Error(lines.Length, "no .MAIN");
        if (result.Messages.Count > 0) return result;

        foreach (var p in patches)
        {
            if (p.Relative)
            {
                if (!labels.TryGetValue(p.Function + ":" + p.Name, out int target)) { Error(p.Line, $"unknown label '{p.Name}'"); break; }
                int offset = target - (p.At + 1);
                if (offset < -128 || offset > 127) { Error(p.Line, $"'{p.Name}' is out of reach"); break; }
                image[p.At] = (byte)offset;
                continue;
            }
            int value;
            if (labels.TryGetValue(p.Function + ":" + p.Name, out int label)) value = label;
            else if (names.TryGetValue(p.Name, out var name) && name.Kind == NameKind.Image) value = name.Value;
            else if (name != null && name.Kind == NameKind.Global) value = image.Count + name.Value;
            else { Error(p.Line, name == null ? $"unknown name '{p.Name}'" : $"'{p.Name}' is defined after its use"); break; }
            image[p.At] = (byte)value;
            image[p.At + 1] = (byte)(value >> 8);
        }
        if (result.Messages.Count > 0) return result;

        result.Program = new ProgramFile
        {
            Flags = flags,
            Image = image.ToArray(),
            GlobalsSize = globals,
            Entry = entry,
            Fixups = fixups,
        };
        return result;
    }

    private static bool IsName(string s) =>
        s.Length > 0 && (char.IsLetter(s[0]) || s[0] == '_') && s.All(c => char.IsLetterOrDigit(c) || c == '_' || c == '.');

    /// <summary>A number (decimal, 0x hex, 'c', with a leading - allowed) or a constant's value.</summary>
    private static int? Value(string token, Dictionary<string, Name> names)
    {
        bool negative = token.StartsWith('-');
        string t = negative ? token[1..] : token;
        int? v = null;
        if (t.Length == 3 && t[0] == '\'' && t[2] == '\'') v = t[1];
        else if (t.StartsWith("0x", StringComparison.OrdinalIgnoreCase))
        {
            if (int.TryParse(t[2..], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out int h)) v = h;
        }
        else if (t.Length > 0 && char.IsDigit(t[0]))
        {
            if (int.TryParse(t, NumberStyles.None, CultureInfo.InvariantCulture, out int d)) v = d;
        }
        else if (!negative && names.TryGetValue(t, out var name) && name.Kind == NameKind.Constant) v = name.Value;
        return v == null ? null : negative ? -v : v;
    }

    /// <summary>
    /// The line's tokens: words split at spaces, tabs and commas, a string as one token starting
    /// with its '"' (the closing quote dropped; \n, \r and \t made, any other character after a \ as
    /// it is), and nothing after a ';'.
    /// </summary>
    private static List<string>? Tokenize(string text, int line, Action<int, string> error)
    {
        var tokens = new List<string>();
        int i = 0;
        while (i < text.Length)
        {
            char c = text[i];
            if (c == ';') break;
            if (c == ' ' || c == '\t' || c == ',') { i++; continue; }
            if (c == '"')
            {
                var sb = new StringBuilder("\"");
                i++;
                while (true)
                {
                    if (i >= text.Length) { error(line, "the string has no closing quote"); return null; }
                    char d = text[i++];
                    if (d == '"') break;
                    if (d == '\\' && i < text.Length)
                    {
                        char e = text[i++];
                        d = e switch { 'n' => '\n', 'r' => '\r', 't' => '\t', _ => e };
                    }
                    sb.Append(d);
                }
                tokens.Add(sb.ToString());
                continue;
            }
            if (c == '\'' && i + 2 < text.Length && text[i + 2] == '\'')
            {
                tokens.Add(text.Substring(i, 3));
                i += 3;
                continue;
            }
            int start = i;
            while (i < text.Length && text[i] != ' ' && text[i] != '\t' && text[i] != ',' && text[i] != ';' && text[i] != '"') i++;
            tokens.Add(text[start..i]);
        }
        return tokens;
    }
}

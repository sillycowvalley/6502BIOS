using System.Globalization;
using System.Text;
using Hopper6502.Hopper.Compiler;

namespace Hopper6502;

/// <summary>A variable as the Locals pane shows it: its name, its value as Hopper writes it, and its Hopper type.</summary>
public sealed record HopperValue(string Name, string Value, string Type);

/// <summary>
/// A stopped Hopper program's variables, read from the board's memory (through
/// <see cref="HopperRemote.Inspect{T}"/>, so the same for the emulated board and a real one) and
/// written as Reggie-16's debugger writes them (<c>Hopper_Debugger.md</c> §1):
/// - **Numbers:** an <c>int</c> or <c>long</c> in decimal; a <c>byte</c> or <c>uint</c> (and an
///   enum's or flags' value) unsigned. A <c>float</c> as a float.
/// - **Single values:** <c>true</c> or <c>false</c>; a <c>char</c> in quotes; a delegate as its
///   method's name, or <c>none</c>.
/// - **A string:** in double quotes, its first 60 characters, then <c>...</c>.
/// - **An array:** <c>[a, b, ...]</c>, its first eight elements. A list likewise as <c>&lt;a, b, ...&gt;</c>.
/// - **A record:** <c>{name = value, ...}</c>.
/// - **No object:** a variable that holds none shows <c>none</c>.
/// - **Which locals:** a frame shows its method's parameters and the locals live on its line, by block
///   scope (from the declaration's line up to the block's closing brace's).
/// UI-free.
/// </summary>
public static class HopperInspector
{
    private const int ValuesLow = 0xDA00, ValuesHigh = 0xDB00;
    private const int Shown = 8, StringShown = 60, Depth = 3;

    /// <summary>The frame's parameters and live locals, parameters first.</summary>
    public static List<HopperValue> Locals(HopperSymbols symbols, HopperFrame frame, HopperMachine m, Func<int, byte?> peek) =>
        symbols.LiveAt(frame.Method, frame.Line)
            .OrderBy(v => v.From == 0 ? 0 : 1).ThenByDescending(v => v.From == 0 ? v.Slot : 0).ThenBy(v => v.Slot)
            .Select(v => new HopperValue(v.Name, ValueOf(symbols, v, frame, m, peek), (v.Kind >= 128 ? "ref " : "") + v.Type))
            .ToList();

    /// <summary>The program's globals.</summary>
    public static List<HopperValue> Globals(HopperSymbols symbols, HopperMachine m, Func<int, byte?> peek) =>
        symbols.Globals.Select(g => new HopperValue(Short(g.Name), Format(symbols, g.Type, m.Globals + g.Offset, true, peek, m, Depth), g.Type)).ToList();

    /// <summary>
    /// A watch: NAME (a parameter or live local of the frame, else a global) or NAME[i] (an array's or a
    /// list's elements from i, eight of them); NAME? when there is none.
    /// </summary>
    public static HopperValue Evaluate(string expression, HopperSymbols symbols, HopperFrame frame, HopperMachine m, Func<int, byte?> peek)
    {
        string text = expression.Trim();
        int from = 0;
        string name = text;
        int open = text.IndexOf('[');
        if (open > 0 && text.EndsWith(']'))
        {
            name = text[..open].Trim();
            if (!int.TryParse(text[(open + 1)..^1], out from) || from < 0) return new HopperValue(text, text + "?", "");
        }
        var local = symbols.LiveAt(frame.Method, frame.Line).FirstOrDefault(v => v.Name == name);
        string type;
        int word, address;
        bool inMemory;
        if (local != null)
        {
            type = local.Type;
            (address, inMemory) = VariableAddress(local, frame, peek);
        }
        else if (symbols.Globals.FirstOrDefault(g => g.Name == name || g.Name.EndsWith("." + name, StringComparison.Ordinal)) is { } global)
        {
            type = global.Type;
            address = m.Globals + global.Offset;
            inMemory = true;
        }
        else return new HopperValue(text, text + "?", "");
        if (open < 0) return new HopperValue(text, Format(symbols, type, address, inMemory, peek, m, Depth), type);
        bool array = type.EndsWith(']'), list = type.StartsWith('<');
        if (!array && !list) return new HopperValue(text, text + "?", type);
        word = Word(address, inMemory, peek);
        return new HopperValue(text, word == 0 ? "none" : Elements(symbols, type, word, from, peek, m, Depth), type);
    }

    /// <summary>The VM's registers, for the Registers pane.</summary>
    public static string Registers(HopperMachine m, HopperFrame? frame) =>
        $"PC     {m.Pc:X4}\nBP     {m.Bp:X2}\nSP     {m.Sp:X2}\nCSP    {m.Depth:X2}\nImage  {m.Image:X4}\nGlobals {m.Globals:X4}" +
        (frame != null ? $"\n\n{frame.Frame.Method}" : "");

    // a global's name as Hopper writes it: Unit.name
    private static string Short(string vasm) => vasm;

    private static string ValueOf(HopperSymbols symbols, HopperVariable v, HopperFrame frame, HopperMachine m, Func<int, byte?> peek)
    {
        var (address, inMemory) = VariableAddress(v, frame, peek);
        return Format(symbols, v.Type, address, inMemory, peek, m, Depth);
    }

    // A variable's value's place: its slot (an index into the value stack, inMemory false) or, for a ref
    // parameter, what the reference names: another slot (high byte 0) or a global's address.
    private static (int Address, bool InMemory) VariableAddress(HopperVariable v, HopperFrame frame, Func<int, byte?> peek)
    {
        int slot = (frame.Bp + v.Slot) & 0xFF;
        if (v.Kind < 128) return (slot, false);
        int lo = peek(ValuesLow + slot) ?? 0, hi = peek(ValuesHigh + slot) ?? 0;
        return hi == 0 ? (lo, false) : (lo | hi << 8, true);
    }

    // a word: from the value stack's slot, or from memory
    private static int Word(int address, bool inMemory, Func<int, byte?> peek) => inMemory
        ? (peek(address) ?? 0) | (peek(address + 1) ?? 0) << 8
        : (peek(ValuesLow + (address & 0xFF)) ?? 0) | (peek(ValuesHigh + (address & 0xFF)) ?? 0) << 8;

    private static long Long(int address, bool inMemory, Func<int, byte?> peek) => inMemory
        ? (uint)(Word(address, true, peek) | Word(address + 2, true, peek) << 16)
        : (uint)(Word(address, false, peek) | Word(address + 1, false, peek) << 16);

    /// <summary>The value of a variable of a Hopper type at a place (a slot, or an address in memory).</summary>
    private static string Format(HopperSymbols symbols, string type, int address, bool inMemory, Func<int, byte?> peek, HopperMachine m, int depth)
    {
        if (type is "long" or "float")
        {
            uint bits = (uint)Long(address, inMemory, peek);
            return type == "long" ? ((int)bits).ToString(CultureInfo.InvariantCulture) : Float(bits);
        }
        return FormatWord(symbols, type, Word(address, inMemory, peek), peek, m, depth);
    }

    /// <summary>A word's value as a Hopper type writes it (an object's word is its address).</summary>
    private static string FormatWord(HopperSymbols symbols, string type, int word, Func<int, byte?> peek, HopperMachine m, int depth)
    {
        switch (type)
        {
            case "int": return ((short)word).ToString(CultureInfo.InvariantCulture);
            case "uint" or "byte": return word.ToString(CultureInfo.InvariantCulture);
            case "bool": return word != 0 ? "true" : "false";
            case "char": return "'" + Char(word) + "'";
            case "string": return word == 0 ? "none" : String(word, peek);
            case "type": return TypeName(word);
            case "variant": return word == 0 ? "none" : depth <= 0 ? "..." : Variant(symbols, word, peek, m, depth);
        }
        if (type.StartsWith('<') && KeyAndValue(type) is { } entry)
            return word == 0 ? "none" : depth <= 0 ? "..." : Dictionary(symbols, entry.Key, entry.Value, word, peek, m, depth);
        if (type.EndsWith(']') || type.StartsWith('<'))
            return word == 0 ? "none" : depth <= 0 ? "..." : Elements(symbols, type, word, 0, peek, m, depth);
        if (symbols.Records.TryGetValue(type, out var members))
            return word == 0 ? "none" : depth <= 0 ? "{...}" : Record(symbols, members, word, peek, m, depth);
        if (symbols.Methods.Any(x => x.Offset == word - m.Image) && word != 0)
            return symbols.MethodAt(word - m.Image) ?? word.ToString(CultureInfo.InvariantCulture);
        return word.ToString(CultureInfo.InvariantCulture);          // an enum's or flags' value, a delegate's none (0)
    }

    private static string Char(int c) => c is >= 0x20 and < 0x7F ? ((char)c).ToString() : $"\\x{c & 0xFF:X2}";

    private static string String(int obj, Func<int, byte?> peek)
    {
        int length = (peek(obj + 4) ?? 0) | (peek(obj + 5) ?? 0) << 8;
        var sb = new StringBuilder("\"");
        for (int i = 0; i < Math.Min(length, StringShown); i++)
        {
            int c = peek(obj + 8 + i) ?? (byte)'?';
            sb.Append(c == '"' ? "\\\"" : Char(c));
        }
        sb.Append('"');
        if (length > StringShown) sb.Append("...");
        return sb.ToString();
    }

    // An array's ([T] or T[N]) or a list's (<T>) elements from one, eight of them
    private static string Elements(HopperSymbols symbols, string type, int obj, int from, Func<int, byte?> peek, HopperMachine m, int depth)
    {
        bool list = type.StartsWith('<');
        string item = list ? type[1..^1] : type[..type.LastIndexOf('[')];
        int length = (peek(obj + 4) ?? 0) | (peek(obj + 5) ?? 0) << 8;
        int kind = peek(obj + 3) ?? 2;
        int first = list ? obj + 8 : obj + 6;
        int size = list ? (kind == 2 ? 4 : 2) : (kind == 1 ? 1 : 2);
        var parts = new List<string>();
        for (int i = from; i < Math.Min(length, from + Shown); i++)
        {
            int at = first + i * size;
            if (size == 4)
            {
                uint bits = (uint)((peek(at) ?? 0) | (peek(at + 1) ?? 0) << 8 | (peek(at + 2) ?? 0) << 16 | (peek(at + 3) ?? 0) << 24);
                parts.Add(item == "float" ? Float(bits) : ((int)bits).ToString(CultureInfo.InvariantCulture));
            }
            else
            {
                int word = size == 1 ? peek(at) ?? 0 : (peek(at) ?? 0) | (peek(at + 1) ?? 0) << 8;
                parts.Add(FormatWord(symbols, item, word, peek, m, depth - 1));
            }
        }
        string more = length > from + Shown ? ", ..." : "";
        return (list ? "<" : "[") + string.Join(", ", parts) + more + (list ? ">" : "]");
    }

    // The type numbers' names (Hopper_Language.md §3.9)
    private static string TypeName(int number) => number switch
    {
        0x01 => "char", 0x02 => "int", 0x03 => "byte", 0x04 => "uint", 0x06 => "bool", 0x07 => "enum", 0x08 => "flags",
        0x0B => "delegate", 0x0C => "type", 0x0D => "float", 0x0E => "long", 0x0F => "string", 0x10 => "pair", 0x12 => "array",
        0x13 => "dictionary", 0x14 => "variant", 0x15 => "file", 0x16 => "directory", 0x17 => "record", 0x19 => "list",
        _ => $"type 0x{number:X2}",
    };

    // A variant (a box: its value's type number at 3, the value at 6) as its value and the type it holds
    private static string Variant(HopperSymbols symbols, int box, Func<int, byte?> peek, HopperMachine m, int depth)
    {
        string type = TypeName(peek(box + 3) ?? 0);
        string value = type switch
        {
            "char" or "int" or "byte" or "uint" or "bool" or "type" or "string" or "long" or "float" =>
                Format(symbols, type, box + 6, true, peek, m, depth - 1),
            _ => type is "enum" or "flags" or "delegate" or "file" ? Word(box + 6, true, peek).ToString(CultureInfo.InvariantCulture) : "{...}",
        };
        return value + " (" + type + ")";
    }

    /// <summary>A dictionary type's (<c>&lt;K,V&gt;</c>) key and value types, or null for a list's.</summary>
    private static (string Key, string Value)? KeyAndValue(string type)
    {
        int depth = 0;
        for (int i = 1; i < type.Length - 1; i++)
        {
            char c = type[i];
            if (c is '<' or '[') depth++;
            else if (c is '>' or ']') depth--;
            else if (c == ',' && depth == 0) return (type[1..i].Trim(), type[(i + 1)..^1].Trim());
        }
        return null;
    }

    // A dictionary (a record of its keys' list and its values' list) as Hopper writes one: <<key, value>, ...>, eight entries
    private static string Dictionary(HopperSymbols symbols, string key, string value, int obj, Func<int, byte?> peek, HopperMachine m, int depth)
    {
        int keys = Word(obj + 6, true, peek), values = Word(obj + 8, true, peek);
        var k = Items(symbols, key, keys, peek, m, depth, out int length);
        var v = Items(symbols, value, values, peek, m, depth, out _);
        var parts = k.Zip(v).Select(z => "<" + z.First + ", " + z.Second + ">");
        return "<" + string.Join(", ", parts) + (length > Shown ? ", ..." : "") + ">";
    }

    // A list's first eight items, as their type writes them
    private static List<string> Items(HopperSymbols symbols, string item, int obj, Func<int, byte?> peek, HopperMachine m, int depth, out int length)
    {
        length = obj == 0 ? 0 : (peek(obj + 4) ?? 0) | (peek(obj + 5) ?? 0) << 8;
        var parts = new List<string>();
        for (int i = 0; i < Math.Min(length, Shown); i++)
            parts.Add(item is "long" or "float"
                ? Format(symbols, item, obj + 8 + i * 4, true, peek, m, depth - 1)
                : FormatWord(symbols, item, Word(obj + 8 + i * 2, true, peek), peek, m, depth - 1));
        return parts;
    }

    private static string Record(HopperSymbols symbols, List<(string Name, int Slot, string Type)> members, int obj, Func<int, byte?> peek, HopperMachine m, int depth) =>
        "{" + string.Join(", ", members.Select(member =>
            member.Name + " = " + Format(symbols, member.Type, obj + 6 + 2 * member.Slot, true, peek, m, depth - 1))) + "}";

    private static string Float(uint bits)
    {
        float f = BitConverter.Int32BitsToSingle((int)bits);
        return f.ToString("G7", CultureInfo.InvariantCulture);
    }
}

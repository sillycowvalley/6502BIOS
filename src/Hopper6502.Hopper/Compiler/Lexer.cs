using System.Text;

namespace Hopper6502.Hopper.Compiler;

/// <summary>A place in a source file: its path, line and column (both from 1).</summary>
public sealed record SourcePlace(string File, int Line, int Column)
{
    public override string ToString() => $"{File}({Line},{Column})";
}

/// <summary>A compile error at a place.</summary>
public sealed class HopperException : Exception
{
    public SourcePlace? Place { get; }

    public HopperException(SourcePlace? place, string message) : base(message) { Place = place; }
}

public enum TokenKind { Identifier, Keyword, Integer, Float, Character, String, Symbol, End }

public sealed record Token(TokenKind Kind, string Text, SourcePlace Place, long Value = 0, string? StringValue = null)
{
    public bool Is(string text) => (Kind == TokenKind.Symbol || Kind == TokenKind.Keyword) && Text == text;
    public override string ToString() => Kind == TokenKind.End ? "the end of the file" : $"'{Text}'";
}

/// <summary>
/// Hopper's tokens (Reggie-16's Hopper_Language.md §1.1-§2.7), with the preprocessor's lines
/// (§2A: #define, #ifdef, #ifndef, #if, #else, #endif, #error) applied as the file is read.
/// A <c>uses</c> line becomes the tokens <c>uses</c> and its string.
/// </summary>
public sealed class Lexer
{
    private static readonly HashSet<string> Keywords = new(StringComparer.Ordinal)
    {
        "array", "bool", "break", "byte", "case", "char", "const", "continue", "default", "delegate",
        "dictionary", "directory", "else", "enum", "false", "file", "flags", "float", "for", "foreach",
        "friend", "get", "if", "in", "int", "library", "list", "long", "loop", "pair", "program", "record",
        "ref", "return", "set", "string", "switch", "system", "true", "type", "typeof", "uint", "unit",
        "uses", "var", "variant", "while", "addrof", "inline", "noopt", "reserve",
    };

    private static readonly string[] TwoCharSymbols =
    {
        "++", "--", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "==", "!=", "<=", ">=", "<<", ">>", "&&", "||",
    };

    private readonly string text;
    private readonly string file;
    private readonly HashSet<string> defines;
    private int at;
    private int line = 1;
    private int lineStart;
    private readonly Stack<(bool Active, bool SeenElse, bool AnyTaken)> conditions = new();

    public Lexer(string file, string text, HashSet<string> defines)
    {
        this.file = file;
        this.text = text;
        this.defines = defines;
    }

    private SourcePlace Here => new(file, line, at - lineStart + 1);

    private bool Active => conditions.All(c => c.Active);

    public List<Token> Tokens()
    {
        var tokens = new List<Token>();
        while (true)
        {
            var t = Next();
            tokens.Add(t);
            if (t.Kind == TokenKind.End) break;
        }
        if (conditions.Count > 0) throw new HopperException(Here, "#if without #endif");
        return tokens;
    }

    private char Peek(int ahead = 0) => at + ahead < text.Length ? text[at + ahead] : '\0';

    private void NewLine()
    {
        line++;
        lineStart = at;
    }

    private bool AtLineStart()
    {
        for (int i = at - 1; i >= lineStart; i--)
            if (text[i] != ' ' && text[i] != '\t' && text[i] != '\r') return false;
        return true;
    }

    private Token Next()
    {
        while (true)
        {
            SkipSpace();
            if (at >= text.Length) return new Token(TokenKind.End, "", Here);
            char c = Peek();
            if (c == '#' && AtLineStart())
            {
                Directive();
                continue;
            }
            if (!Active)
            {
                SkipLine();
                continue;
            }
            return Read();
        }
    }

    private void SkipSpace()
    {
        while (at < text.Length)
        {
            char c = text[at];
            if (c == '\n') { at++; NewLine(); continue; }
            if (c == ' ' || c == '\t' || c == '\r') { at++; continue; }
            if (c == '/' && Peek(1) == '/') { SkipLine(); continue; }
            if (c == '/' && Peek(1) == '*') { BlockComment(); continue; }
            break;
        }
    }

    private void SkipLine()
    {
        while (at < text.Length && text[at] != '\n') at++;
    }

    private void BlockComment()
    {
        var start = Here;
        int depth = 0;
        while (true)
        {
            if (at >= text.Length) throw new HopperException(start, "a comment is not closed");
            char c = text[at];
            if (c == '/' && Peek(1) == '*') { depth++; at += 2; continue; }
            if (c == '*' && Peek(1) == '/') { depth--; at += 2; if (depth == 0) return; continue; }
            if (c == '"')
            {
                at++;
                while (at < text.Length && text[at] != '"')
                {
                    if (text[at] == '\\') at++;
                    if (at < text.Length && text[at] == '\n') { at++; NewLine(); continue; }
                    at++;
                }
                at++;
                continue;
            }
            if (c == '\n') { at++; NewLine(); continue; }
            at++;
        }
    }

    private void Directive()
    {
        var place = Here;
        int start = at;
        SkipLine();
        string lineText = text[start..at];
        int comment = lineText.IndexOf("//", StringComparison.Ordinal);
        if (comment >= 0) lineText = lineText[..comment];
        var words = lineText.Trim().Split(new[] { ' ', '\t', '\r' }, StringSplitOptions.RemoveEmptyEntries);
        string word = words[0];
        switch (word)
        {
            case "#define":
                if (Active) defines.Add(Arg(words, place));
                break;
            case "#ifdef":
            case "#ifndef":
            {
                bool value = defines.Contains(Arg(words, place)) == (word == "#ifdef");
                conditions.Push((value, false, value));
                break;
            }
            case "#if":
            {
                bool value = Condition(string.Join(" ", words.Skip(1)), place);
                conditions.Push((value, false, value));
                break;
            }
            case "#else":
            {
                if (conditions.Count == 0) throw new HopperException(place, "#else without #if");
                var (_, seenElse, anyTaken) = conditions.Pop();
                if (seenElse) throw new HopperException(place, "a second #else");
                conditions.Push((!anyTaken, true, true));
                break;
            }
            case "#endif":
                if (conditions.Count == 0) throw new HopperException(place, "#endif without #if");
                conditions.Pop();
                break;
            case "#error":
                if (Active) throw new HopperException(place, "#error " + string.Join(" ", words.Skip(1)));
                break;
            default:
                throw new HopperException(place, $"unknown directive {word}");
        }
    }

    private static string Arg(string[] words, SourcePlace place) =>
        words.Length == 2 ? words[1] : throw new HopperException(place, $"{words[0]} takes one symbol");

    /// <summary>defined(A), !, &amp;&amp;, || and parentheses.</summary>
    private bool Condition(string expression, SourcePlace place)
    {
        int i = 0;
        string s = expression.Replace(" ", "");
        bool Or()
        {
            bool v = And();
            while (i + 1 < s.Length && s[i] == '|' && s[i + 1] == '|') { i += 2; v = And() | v; }
            return v;
        }
        bool And()
        {
            bool v = Unary();
            while (i + 1 < s.Length && s[i] == '&' && s[i + 1] == '&') { i += 2; v = Unary() & v; }
            return v;
        }
        bool Unary()
        {
            if (i < s.Length && s[i] == '!') { i++; return !Unary(); }
            if (i < s.Length && s[i] == '(') { i++; bool v = Or(); Expect(')'); return v; }
            if (s.AsSpan(i).StartsWith("defined("))
            {
                i += 8;
                int start = i;
                while (i < s.Length && s[i] != ')') i++;
                string name = s[start..i];
                Expect(')');
                return defines.Contains(name);
            }
            throw new HopperException(place, "#if takes defined(...), !, && and ||");
        }
        void Expect(char c)
        {
            if (i >= s.Length || s[i] != c) throw new HopperException(place, $"#if: '{c}' expected");
            i++;
        }
        bool result = Or();
        if (i != s.Length) throw new HopperException(place, "#if: unexpected text");
        return result;
    }

    private Token Read()
    {
        var place = Here;
        char c = Peek();
        if (char.IsAsciiLetter(c))
        {
            int start = at;
            while (char.IsAsciiLetterOrDigit(Peek()) || Peek() == '_') at++;
            string word = text[start..at];
            return new Token(Keywords.Contains(word) ? TokenKind.Keyword : TokenKind.Identifier, word, place);
        }
        if (c == '_' && !char.IsAsciiLetterOrDigit(Peek(1)))
        {
            at++;
            return new Token(TokenKind.Identifier, "_", place);
        }
        if (char.IsAsciiDigit(c)) return Number(place);
        if (c == '\'')
        {
            int first = at;
            at++;
            int value = Escaped('\'', place);
            if (Peek() != '\'') throw new HopperException(place, "a character literal holds one character");
            at++;
            return new Token(TokenKind.Character, text[first..at], place, value);
        }
        if (c == '"')
        {
            at++;
            var sb = new StringBuilder();
            while (true)
            {
                if (at >= text.Length || Peek() == '\n') throw new HopperException(place, "a string is not closed on its line");
                if (Peek() == '"') { at++; break; }
                sb.Append((char)Escaped('"', place));
            }
            return new Token(TokenKind.String, "\"" + sb + "\"", place, 0, sb.ToString());
        }
        foreach (string two in TwoCharSymbols)
            if (c == two[0] && Peek(1) == two[1])
            {
                at += 2;
                return new Token(TokenKind.Symbol, two, place);
            }
        if ("{}()[];,:.?+-*/%=<>!&|^~".Contains(c))
        {
            at++;
            return new Token(TokenKind.Symbol, c.ToString(), place);
        }
        throw new HopperException(place, $"unexpected character '{c}'");
    }

    /// <summary>One character of a literal, its escape made (§2.5).</summary>
    private int Escaped(char quote, SourcePlace place)
    {
        char c = Peek();
        at++;
        if (c != '\\') return c;
        char e = Peek();
        at++;
        switch (e)
        {
            case '\\': return '\\';
            case 'n': return '\n';
            case 't': return '\t';
            case 'r': return '\r';
            case 'f': return '\f';
            case 'b': return '\b';
            case 'e': return 0x1B;
            case 'x':
            {
                string hex = text.Substring(at, Math.Min(2, text.Length - at));
                if (hex.Length != 2 || !hex.All(char.IsAsciiHexDigit)) throw new HopperException(place, "\\x takes two hex digits");
                at += 2;
                return Convert.ToInt32(hex, 16);
            }
            default:
                if (e == quote) return quote;
                throw new HopperException(place, $"unknown escape \\{e}");
        }
    }

    private Token Number(SourcePlace place)
    {
        int start = at;
        ulong value = 0;
        if (Peek() == '0' && Peek(1) == 'x')
        {
            at += 2;
            int digits = at;
            while (char.IsAsciiHexDigit(Peek())) { value = value * 16 + (ulong)Convert.ToInt32(Peek().ToString(), 16); at++; Check(); }
            if (at == digits) throw new HopperException(place, "0x needs hex digits");
        }
        else if (Peek() == '0' && Peek(1) == 'b')
        {
            at += 2;
            int digits = at;
            while (Peek() == '0' || Peek() == '1') { value = value * 2 + (ulong)(Peek() - '0'); at++; Check(); }
            if (at == digits) throw new HopperException(place, "0b needs binary digits");
        }
        else
        {
            while (char.IsAsciiDigit(Peek())) at++;
            bool point = Peek() == '.' && char.IsAsciiDigit(Peek(1));
            if (point)
            {
                at++;
                while (char.IsAsciiDigit(Peek())) at++;
            }
            bool exponent = (Peek() == 'e' || Peek() == 'E') &&
                (char.IsAsciiDigit(Peek(1)) || ((Peek(1) == '+' || Peek(1) == '-') && char.IsAsciiDigit(Peek(2))));
            if (exponent)
            {
                at += 2;
                while (char.IsAsciiDigit(Peek())) at++;
            }
            if (char.IsAsciiLetterOrDigit(Peek()) || Peek() == '_') throw new HopperException(place, "a number runs into a name");
            string digits = text[start..at];
            if (point || exponent)
            {
                // a float: IEEE single, the nearest to the decimal (ties to even)
                float f = float.Parse(digits, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture);
                if (float.IsInfinity(f)) throw new HopperException(place, "a float literal past 3.4E+38");
                return new Token(TokenKind.Float, digits, place, (long)(uint)BitConverter.SingleToInt32Bits(f));
            }
            foreach (char d in digits) { value = value * 10 + (ulong)(d - '0'); Check(); }
        }
        if (char.IsAsciiLetterOrDigit(Peek()) || Peek() == '_') throw new HopperException(place, "a number runs into a name");
        return new Token(TokenKind.Integer, text[start..at], place, (long)value);

        void Check()
        {
            if (value > uint.MaxValue) throw new HopperException(place, "a literal above 4,294,967,295");
        }
    }
}

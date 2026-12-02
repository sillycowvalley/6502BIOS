using System.Text;

namespace Hopper6502.Asm;

/// <summary>Turns the lines of a source file into tokens.</summary>
public static class Lexer
{
    private static readonly string[] twoCharSymbols = { "<<", ">>", "==", "!=", "<=", ">=", "&&", "||" };

    /// <summary>Tokenises a whole file. The list always ends with an <see cref="TokenKind.End"/> token.</summary>
    public static List<Token> Tokenise(SourceFile file, List<AsmMessage> messages)
    {
        var tokens = new List<Token>();
        bool inBlockComment = false;
        for (int lineIndex = 0; lineIndex < file.Lines.Length; lineIndex++)
        {
            string text = file.Lines[lineIndex];
            int line = lineIndex + 1;
            int i = 0;
            while (i < text.Length)
            {
                if (inBlockComment)
                {
                    int close = text.IndexOf("*/", i, StringComparison.Ordinal);
                    if (close < 0) { i = text.Length; break; }
                    i = close + 2;
                    inBlockComment = false;
                    continue;
                }
                char c = text[i];
                if (char.IsWhiteSpace(c)) { i++; continue; }
                if (c == '/' && i + 1 < text.Length && text[i + 1] == '/') break;
                if (c == '/' && i + 1 < text.Length && text[i + 1] == '*') { inBlockComment = true; i += 2; continue; }

                int column = i + 1;
                if (char.IsLetter(c) || c == '_')
                {
                    int start = i;
                    while (i < text.Length)
                    {
                        while (i < text.Length && (char.IsLetterOrDigit(text[i]) || text[i] == '_')) i++;
                        // join dotted names: Unit.Name, Enum.Member, Unit.Enum.Member
                        if (i + 1 < text.Length && text[i] == '.' && (char.IsLetter(text[i + 1]) || text[i + 1] == '_'))
                        {
                            i++;
                            continue;
                        }
                        break;
                    }
                    tokens.Add(new Token(TokenKind.Identifier, text[start..i], 0, file, line, column));
                    continue;
                }
                if (char.IsDigit(c))
                {
                    int start = i;
                    while (i < text.Length && (char.IsLetterOrDigit(text[i]) || text[i] == '_')) i++;
                    string literal = text[start..i];
                    if (!TryParseInteger(literal, out long value))
                    {
                        messages.Add(new AsmMessage(file.Path, line, column, $"bad number '{literal}'"));
                    }
                    tokens.Add(new Token(TokenKind.Integer, literal, value, file, line, column));
                    continue;
                }
                if (c == '\'')
                {
                    int start = i;
                    i++;
                    long value = 0;
                    if (i < text.Length)
                    {
                        if (text[i] == '\\' && i + 1 < text.Length) value = ReadEscape(text, ref i);
                        else { value = text[i]; i++; }
                    }
                    if (i < text.Length && text[i] == '\'') i++;
                    else messages.Add(new AsmMessage(file.Path, line, column, "unterminated character literal"));
                    tokens.Add(new Token(TokenKind.Char, text[start..i], value, file, line, column));
                    continue;
                }
                if (c == '"')
                {
                    i++;
                    var sb = new StringBuilder();
                    bool closed = false;
                    while (i < text.Length)
                    {
                        char s = text[i];
                        if (s == '"') { closed = true; i++; break; }
                        if (s == '\\' && i + 1 < text.Length) { sb.Append((char)ReadEscape(text, ref i)); continue; }
                        sb.Append(s);
                        i++;
                    }
                    if (!closed) messages.Add(new AsmMessage(file.Path, line, column, "unterminated string"));
                    tokens.Add(new Token(TokenKind.String, sb.ToString(), 0, file, line, column));
                    continue;
                }
                string symbol = c.ToString();
                if (i + 1 < text.Length)
                {
                    string two = text.Substring(i, 2);
                    if (Array.IndexOf(twoCharSymbols, two) >= 0) symbol = two;
                }
                i += symbol.Length;
                tokens.Add(new Token(TokenKind.Symbol, symbol, 0, file, line, column));
            }
        }
        tokens.Add(new Token(TokenKind.End, "", 0, file, file.Lines.Length, 1));
        return tokens;
    }

    /// <summary>Parses a decimal, <c>0x</c> hex or <c>0b</c> binary integer (underscores allowed).</summary>
    public static bool TryParseInteger(string literal, out long value)
    {
        string s = literal.Replace("_", "");
        value = 0;
        try
        {
            if (s.StartsWith("0x", StringComparison.OrdinalIgnoreCase))
            {
                value = Convert.ToInt64(s[2..], 16);
                return s.Length > 2;
            }
            if (s.StartsWith("0b", StringComparison.OrdinalIgnoreCase))
            {
                value = Convert.ToInt64(s[2..], 2);
                return s.Length > 2;
            }
            return long.TryParse(s, out value);
        }
        catch (FormatException)
        {
            return false;
        }
        catch (OverflowException)
        {
            return false;
        }
    }

    /// <summary>
    /// Reads an escape at text[i] (the backslash) and moves past it: <c>\n \r \t \0 \e</c>,
    /// <c>\xHH</c> (one or two hex digits, as in <c>"\x1B[2J"</c>), or the character itself.
    /// </summary>
    private static long ReadEscape(string text, ref int i)
    {
        char c = text[i + 1];
        i += 2;
        if (c != 'x' || i >= text.Length || !char.IsAsciiHexDigit(text[i])) return Escape(c);
        int value = 0;
        for (int digits = 0; digits < 2 && i < text.Length && char.IsAsciiHexDigit(text[i]); digits++, i++)
            value = value * 16 + Convert.ToInt32(text[i].ToString(), 16);
        return value;
    }

    private static long Escape(char c) => c switch
    {
        'n' => '\n',
        'r' => '\r',
        't' => '\t',
        '0' => 0,
        'e' => 0x1B,
        _ => c,
    };
}

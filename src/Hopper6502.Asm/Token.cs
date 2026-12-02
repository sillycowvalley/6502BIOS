namespace Hopper6502.Asm;

/// <summary>The kinds of token the lexer produces.</summary>
public enum TokenKind
{
    /// <summary>A name, possibly dotted (<c>ZP.ACCL</c>, <c>Print.Char</c>).</summary>
    Identifier,
    /// <summary>An integer literal (decimal, <c>0x</c> hex or <c>0b</c> binary).</summary>
    Integer,
    /// <summary>A character literal such as <c>'A'</c>; its value is in <see cref="Token.Value"/>.</summary>
    Char,
    /// <summary>A string literal; its decoded text is in <see cref="Token.Text"/>.</summary>
    String,
    /// <summary>Punctuation or an operator; the characters are in <see cref="Token.Text"/>.</summary>
    Symbol,
    /// <summary>End of the file.</summary>
    End,
}

/// <summary>One token, with where it came from.</summary>
public sealed class Token
{
    /// <summary>Creates a token.</summary>
    public Token(TokenKind kind, string text, long value, SourceFile file, int line, int column)
    {
        Kind = kind;
        Text = text;
        Value = value;
        File = file;
        Line = line;
        Column = column;
    }

    /// <summary>What kind of token this is.</summary>
    public TokenKind Kind { get; }

    /// <summary>The token's text (decoded for strings).</summary>
    public string Text { get; }

    /// <summary>The numeric value of an integer or character literal.</summary>
    public long Value { get; }

    /// <summary>The file the token is in.</summary>
    public SourceFile File { get; }

    /// <summary>The 1-based line number.</summary>
    public int Line { get; }

    /// <summary>The 1-based column number.</summary>
    public int Column { get; }

    /// <summary>True if this is the symbol <paramref name="symbol"/>.</summary>
    public bool Is(string symbol) => Kind == TokenKind.Symbol && Text == symbol;

    /// <summary>True if this is the identifier <paramref name="name"/>.</summary>
    public bool IsWord(string name) => Kind == TokenKind.Identifier && Text == name;

    /// <inheritdoc/>
    public override string ToString() => Kind == TokenKind.End ? "end of file" : $"'{Text}'";
}

/// <summary>A source file that took part in an assembly.</summary>
public sealed class SourceFile
{
    /// <summary>Creates a source file record.</summary>
    public SourceFile(string path, string[] lines)
    {
        Path = path;
        Lines = lines;
    }

    /// <summary>The full path of the file.</summary>
    public string Path { get; }

    /// <summary>The file's lines after conditional assembly (removed lines are blank).</summary>
    public string[] Lines { get; }

    /// <inheritdoc/>
    public override string ToString() => System.IO.Path.GetFileName(Path);
}

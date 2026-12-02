namespace Hopper6502.Asm;

/// <summary>An error or warning found while assembling.</summary>
public sealed class AsmMessage
{
    /// <summary>Creates a message.</summary>
    public AsmMessage(string path, int line, int column, string text, bool isWarning = false)
    {
        Path = path;
        Line = line;
        Column = column;
        Text = text;
        IsWarning = isWarning;
    }

    /// <summary>The file the message is about (empty if none).</summary>
    public string Path { get; }

    /// <summary>1-based line (0 if none).</summary>
    public int Line { get; }

    /// <summary>1-based column (0 if none).</summary>
    public int Column { get; }

    /// <summary>The message.</summary>
    public string Text { get; }

    /// <summary>True for a warning, false for an error.</summary>
    public bool IsWarning { get; }

    /// <inheritdoc/>
    public override string ToString()
    {
        string where = Path.Length == 0 ? "" : $"{System.IO.Path.GetFileName(Path)}({Line},{Column}): ";
        return where + (IsWarning ? "warning: " : "error: ") + Text;
    }
}

/// <summary>Thrown to abandon the current method or declaration after an error.</summary>
public sealed class AsmException : Exception
{
    /// <summary>Creates the exception for an error at a token.</summary>
    public AsmException(Token? at, string message) : base(message)
    {
        At = at;
    }

    /// <summary>The token the error is at, if known.</summary>
    public Token? At { get; }
}

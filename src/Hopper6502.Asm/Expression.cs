namespace Hopper6502.Asm;

/// <summary>Resolves the names in an expression.</summary>
public interface INameResolver
{
    /// <summary>
    /// Returns the value of a name. Throws <see cref="DeferredValueException"/> for an
    /// address that is not known until the code is laid out, or <see cref="AsmException"/>
    /// for an unknown name.
    /// </summary>
    long Resolve(Token name);
}

/// <summary>Thrown when an expression needs an address that is only known after layout.</summary>
public sealed class DeferredValueException : Exception
{
}

/// <summary>A constant expression, kept as a tree so it can be evaluated again after layout.</summary>
public abstract class Expr
{
    /// <summary>The first token of the expression, for messages.</summary>
    public required Token Start { get; init; }

    /// <summary>Evaluates the expression.</summary>
    public abstract long Evaluate(INameResolver resolver);
}

/// <summary>A literal number or character.</summary>
public sealed class NumberExpr : Expr
{
    /// <summary>The value.</summary>
    public long Value { get; init; }

    /// <inheritdoc/>
    public override long Evaluate(INameResolver resolver) => Value;
}

/// <summary>A name: a constant, enum member, data table, string or method.</summary>
public sealed class NameExpr : Expr
{
    /// <inheritdoc/>
    public override long Evaluate(INameResolver resolver) => resolver.Resolve(Start);
}

/// <summary>A unary operator.</summary>
public sealed class UnaryExpr : Expr
{
    /// <summary>The operator: <c>-</c>, <c>~</c>, <c>!</c> or <c>+</c>.</summary>
    public required string Op { get; init; }

    /// <summary>The operand.</summary>
    public required Expr Operand { get; init; }

    /// <inheritdoc/>
    public override long Evaluate(INameResolver resolver)
    {
        long v = Operand.Evaluate(resolver);
        return Op switch
        {
            "-" => -v,
            "~" => ~v,
            "!" => v == 0 ? 1 : 0,
            _ => v,
        };
    }
}

/// <summary>A binary operator.</summary>
public sealed class BinaryExpr : Expr
{
    /// <summary>The operator.</summary>
    public required string Op { get; init; }

    /// <summary>Left operand.</summary>
    public required Expr Left { get; init; }

    /// <summary>Right operand.</summary>
    public required Expr Right { get; init; }

    /// <inheritdoc/>
    public override long Evaluate(INameResolver resolver)
    {
        long a = Left.Evaluate(resolver);
        long b = Right.Evaluate(resolver);
        switch (Op)
        {
            case "+": return a + b;
            case "-": return a - b;
            case "*": return a * b;
            case "/":
                if (b == 0) throw new AsmException(Start, "division by zero in constant expression");
                return a / b;
            case "%":
                if (b == 0) throw new AsmException(Start, "division by zero in constant expression");
                return a % b;
            case "<<": return a << (int)b;
            case ">>": return a >> (int)b;
            case "&": return a & b;
            case "|": return a | b;
            case "^": return a ^ b;
            case "&&": return (a != 0 && b != 0) ? 1 : 0;
            case "||": return (a != 0 || b != 0) ? 1 : 0;
            case "==": return a == b ? 1 : 0;
            case "!=": return a != b ? 1 : 0;
            case "<": return a < b ? 1 : 0;
            case ">": return a > b ? 1 : 0;
            case "<=": return a <= b ? 1 : 0;
            case ">=": return a >= b ? 1 : 0;
        }
        throw new AsmException(Start, $"unknown operator '{Op}'");
    }
}

/// <summary>Parses constant expressions from a token list.</summary>
public sealed class ExpressionParser
{
    private static readonly string[][] levels =
    {
        new[] { "||" },
        new[] { "&&" },
        new[] { "|" },
        new[] { "^" },
        new[] { "&" },
        new[] { "==", "!=" },
        new[] { "<", ">", "<=", ">=" },
        new[] { "<<", ">>" },
        new[] { "+", "-" },
        new[] { "*", "/", "%" },
    };

    private readonly TokenCursor cursor;

    /// <summary>Creates a parser reading from <paramref name="cursor"/>.</summary>
    public ExpressionParser(TokenCursor cursor)
    {
        this.cursor = cursor;
    }

    /// <summary>True if the current token can start an expression.</summary>
    public static bool CanStart(Token t) =>
        t.Kind is TokenKind.Integer or TokenKind.Char or TokenKind.Identifier
        || t.Is("(") || t.Is("-") || t.Is("~") || t.Is("!") || t.Is("+");

    /// <summary>Parses one expression.</summary>
    public Expr Parse() => ParseLevel(0);

    private Expr ParseLevel(int level)
    {
        if (level == levels.Length) return ParseUnary();
        Expr left = ParseLevel(level + 1);
        while (true)
        {
            Token t = cursor.Current;
            if (t.Kind != TokenKind.Symbol || Array.IndexOf(levels[level], t.Text) < 0) return left;
            cursor.Advance();
            Expr right = ParseLevel(level + 1);
            left = new BinaryExpr { Start = left.Start, Op = t.Text, Left = left, Right = right };
        }
    }

    private Expr ParseUnary()
    {
        Token t = cursor.Current;
        if (t.Is("-") || t.Is("~") || t.Is("!") || t.Is("+"))
        {
            cursor.Advance();
            return new UnaryExpr { Start = t, Op = t.Text, Operand = ParseUnary() };
        }
        if (t.Is("("))
        {
            cursor.Advance();
            Expr inner = Parse();
            cursor.Expect(")");
            return inner;
        }
        if (t.Kind is TokenKind.Integer or TokenKind.Char)
        {
            cursor.Advance();
            return new NumberExpr { Start = t, Value = t.Value };
        }
        if (t.Kind == TokenKind.Identifier)
        {
            cursor.Advance();
            return new NameExpr { Start = t };
        }
        throw new AsmException(t, $"expression expected, found {t}");
    }
}

/// <summary>A position in a token list.</summary>
public sealed class TokenCursor
{
    private readonly List<Token> tokens;

    /// <summary>Creates a cursor at <paramref name="position"/>.</summary>
    public TokenCursor(List<Token> tokens, int position = 0)
    {
        this.tokens = tokens;
        Position = position;
    }

    /// <summary>The index of the current token.</summary>
    public int Position { get; set; }

    /// <summary>The current token.</summary>
    public Token Current => tokens[Math.Min(Position, tokens.Count - 1)];

    /// <summary>The token after the current one.</summary>
    public Token Next => tokens[Math.Min(Position + 1, tokens.Count - 1)];

    /// <summary>The token <paramref name="offset"/> places after the current one.</summary>
    public Token Peek(int offset) => tokens[Math.Min(Position + offset, tokens.Count - 1)];

    /// <summary>The token before the current one.</summary>
    public Token Previous => tokens[Math.Max(Position - 1, 0)];

    /// <summary>Moves to the next token and returns the one moved past.</summary>
    public Token Advance()
    {
        Token t = Current;
        if (Position < tokens.Count - 1) Position++;
        return t;
    }

    /// <summary>Consumes the symbol <paramref name="symbol"/> or reports an error.</summary>
    public Token Expect(string symbol)
    {
        if (!Current.Is(symbol)) throw new AsmException(Current, $"'{symbol}' expected, found {Current}");
        return Advance();
    }

    /// <summary>Consumes the symbol if it is next.</summary>
    public bool Accept(string symbol)
    {
        if (!Current.Is(symbol)) return false;
        Advance();
        return true;
    }

    /// <summary>Consumes an identifier or reports an error.</summary>
    public Token ExpectIdentifier()
    {
        if (Current.Kind != TokenKind.Identifier) throw new AsmException(Current, $"name expected, found {Current}");
        return Advance();
    }
}

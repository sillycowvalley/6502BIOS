using System.Text;

namespace Hopper6502.Asm;

/// <summary>Reads the declarations (units, constants, enums, methods) of each file into a <see cref="Model"/>.</summary>
public sealed class DeclarationParser
{
    private static readonly HashSet<string> simpleTypes = new(StringComparer.Ordinal)
    {
        "byte", "char", "bool", "uint", "int", "word", "long", "string", "type",
    };

    /// <summary>One past the highest overlay a program may have.</summary>
    private const int MaxOverlays = 64;

    private readonly Model model;
    private int overlay;                        // the one being declared ("overlay N;"), 0 the program
    private readonly List<AsmMessage> messages;

    /// <summary>Assembles an <c>embed</c>: the token naming it, the file, the origin; returns the bytes.</summary>
    public Func<Token, string, int, byte[]>? Embed { get; init; }

    /// <summary>Creates a parser filling <paramref name="model"/>.</summary>
    public DeclarationParser(Model model, List<AsmMessage> messages)
    {
        this.model = model;
        this.messages = messages;
    }

    /// <summary>Parses one file.</summary>
    public void Parse(SourceFile file, List<Token> tokens)
    {
        var cursor = new TokenCursor(tokens);
        try
        {
            Token kind = cursor.Current;
            if (!kind.IsWord("program") && !kind.IsWord("unit"))
                throw new AsmException(kind, "'program' or 'unit' expected");
            cursor.Advance();
            Token name = cursor.ExpectIdentifier();
            if (model.Units.ContainsKey(name.Text)) throw new AsmException(name, $"unit '{name.Text}' declared twice");
            bool banked = false;
            if (cursor.Current.IsWord("bank"))
            {
                if (kind.IsWord("program")) throw new AsmException(cursor.Current, "only a unit can be banked, not the program");
                banked = true;
                cursor.Advance();
            }
            var unit = new UnitInfo { Name = name.Text, File = file, IsProgram = kind.IsWord("program"), IsBanked = banked };
            model.Units[unit.Name] = unit;
            if (unit.IsProgram)
            {
                if (model.Program != null) throw new AsmException(kind, "only one 'program' is allowed");
                model.Program = unit;
                // "at origin" and "exports", in either order (Docs/Asm.md, Overlays)
                while (true)
                {
                    if (cursor.Current.IsWord("at"))
                    {
                        cursor.Advance();
                        model.ProgramAt = new ExpressionParser(cursor).Parse();
                        continue;
                    }
                    if (cursor.Current.IsWord("exports"))
                    {
                        cursor.Advance();
                        model.Exports = true;
                        continue;
                    }
                    break;
                }
            }
            cursor.Expect("{");
            while (!cursor.Current.Is("}"))
            {
                if (cursor.Current.Kind == TokenKind.End) throw new AsmException(cursor.Current, "'}' expected before end of file");
                try
                {
                    ParseMember(unit, cursor, tokens);
                }
                catch (AsmException e)
                {
                    Report(e);
                    SkipMember(cursor);
                }
            }
            cursor.Advance();
            if (cursor.Current.Kind != TokenKind.End)
                Report(new AsmException(cursor.Current, "nothing may follow the closing '}' of a unit"));
        }
        catch (AsmException e)
        {
            Report(e);
        }
    }

    private void Report(AsmException e)
    {
        Token? at = e.At;
        messages.Add(new AsmMessage(at?.File.Path ?? "", at?.Line ?? 0, at?.Column ?? 0, e.Message));
    }

    /// <summary>After an error, skips to the end of the current declaration.</summary>
    private static void SkipMember(TokenCursor cursor)
    {
        int depth = 0;
        while (cursor.Current.Kind != TokenKind.End)
        {
            Token t = cursor.Advance();
            if (t.Is("{")) depth++;
            else if (t.Is("}"))
            {
                depth--;
                if (depth <= 0) return;
            }
            else if (t.Is(";") && depth == 0) return;
        }
    }

    private void ParseMember(UnitInfo unit, TokenCursor cursor, List<Token> tokens)
    {
        Token t = cursor.Current;
        if (t.IsWord("uses"))
        {
            cursor.Advance();
            if (cursor.Current.Kind != TokenKind.String) throw new AsmException(cursor.Current, "unit path in quotes expected");
            cursor.Advance();
            return;
        }
        if (t.IsWord("friend"))
        {
            cursor.Advance();
            do
            {
                unit.Friends.Add(cursor.ExpectIdentifier().Text);
            } while (cursor.Accept(","));
            cursor.Expect(";");
            return;
        }
        if (t.IsWord("const"))
        {
            cursor.Advance();
            ParseConst(unit, cursor);
            return;
        }
        if (t.IsWord("enum") || t.IsWord("flags"))
        {
            cursor.Advance();
            ParseEnum(unit, cursor);
            return;
        }
        if (t.IsWord("reserve"))
        {
            cursor.Advance();
            var parser = new ExpressionParser(cursor);
            Expr start = parser.Parse();
            cursor.Expect(",");
            Expr length = parser.Parse();
            cursor.Accept(";");
            model.PendingReserves.Add((unit, start, length));
            return;
        }
        if (t.IsWord("overlay") && !cursor.Next.Is("("))
        {
            // overlay N;  overlay N, 1; (the first of a group)  overlay 0; (the program again)
            cursor.Advance();
            var parser = new ExpressionParser(cursor);
            Expr number = parser.Parse();
            if (number is not NumberExpr { Value: >= 0 and < MaxOverlays } n)
                throw new AsmException(t, $"overlay: a number from 0 to {MaxOverlays - 1} expected");
            overlay = (int)n.Value;
            model.LastOverlay = Math.Max(model.LastOverlay, overlay);
            if (cursor.Accept(","))
            {
                parser.Parse();
                model.OverlayGroups.Add(overlay);
            }
            cursor.Expect(";");
            return;
        }
        if (t.Kind == TokenKind.Identifier && cursor.Next.Is("("))
        {
            ParseMethod(unit, cursor, tokens);
            return;
        }
        if (t.Kind == TokenKind.Identifier && (simpleTypes.Contains(t.Text) || cursor.Next.Kind == TokenKind.Identifier))
            throw new AsmException(t, "no variables in assembly: use a 'const' address in zero page or RAM");
        throw new AsmException(t, $"declaration expected, found {t}");
    }

    private void ParseConst(UnitInfo unit, TokenCursor cursor)
    {
        Token typeToken = cursor.ExpectIdentifier();
        bool isArray = false;
        if (cursor.Current.Is("["))
        {
            cursor.Advance();
            cursor.Expect("]");
            isArray = true;
        }
        Token name = cursor.ExpectIdentifier();
        string fullName = unit.Name + "." + name.Text;
        if (model.Exists(fullName)) throw new AsmException(name, $"'{name.Text}' is already declared in {unit.Name}");
        string type = typeToken.Text;
        ConstInfo info;
        if (isArray)
        {
            if (cursor.Accept(";"))
            {
                // enum-typed array without initialiser: a table of label addresses
                info = new ConstInfo { FullName = fullName, Unit = unit, Type = type, Token = name, IsData = true, LabelTableType = typeToken, ElementSize = 2 };
            }
            else if (cursor.Current.Is("=") && cursor.Next.IsWord("embed"))
            {
                // const byte[] name = embed "File" at 0x0B06;
                cursor.Advance();
                Token embed = cursor.Advance();
                if (type != "byte") throw new AsmException(embed, "embed makes a byte[]");
                if (cursor.Current.Kind != TokenKind.String) throw new AsmException(cursor.Current, "embed: file name in quotes expected");
                string file = cursor.Advance().Text;
                if (!cursor.Current.IsWord("at")) throw new AsmException(cursor.Current, "embed: 'at' and the address it runs at expected");
                cursor.Advance();
                Expr at = new ExpressionParser(cursor).Parse();
                cursor.Expect(";");
                if (at is not NumberExpr number) throw new AsmException(embed, "embed: the address after 'at' must be a number");
                if (Embed == null) throw new AsmException(embed, "embed is not available here");
                info = new ConstInfo { FullName = fullName, Unit = unit, Type = type, Token = name, IsData = true, StringBytes = Embed(embed, file, (int)number.Value) };
            }
            else
            {
                cursor.Expect("=");
                cursor.Expect("{");
                var elements = new List<Expr>();
                var labels = new List<(Token Label, int Index)>();
                var parser = new ExpressionParser(cursor);
                while (!cursor.Current.Is("}"))
                {
                    while (cursor.Current.Kind == TokenKind.Identifier && cursor.Next.Is(":"))
                    {
                        // a label inside the array names the address of the element after it
                        labels.Add((cursor.Advance(), elements.Count));
                        cursor.Advance();
                    }
                    if (cursor.Current.Is("}")) break;
                    if (cursor.Current.Kind == TokenKind.String)
                    {
                        // a string inside a byte array contributes its characters
                        Token s = cursor.Advance();
                        foreach (char ch in s.Text) elements.Add(new NumberExpr { Start = s, Value = ch });
                    }
                    else
                    {
                        elements.Add(parser.Parse());
                    }
                    if (!cursor.Accept(",")) break;
                }
                cursor.Expect("}");
                cursor.Expect(";");
                int elementSize = type is "uint" or "int" or "word" ? 2 : 1;
                info = new ConstInfo { FullName = fullName, Unit = unit, Type = type, Token = name, IsData = true, Elements = elements, ElementSize = elementSize };
                foreach (var (label, index) in labels)
                {
                    string labelName = unit.Name + "." + label.Text;
                    if (model.Exists(labelName) || label.Text == name.Text)
                        throw new AsmException(label, $"'{label.Text}' is already declared in {unit.Name}");
                    Expr at = new BinaryExpr
                    {
                        Start = label,
                        Op = "+",
                        Left = new NameExpr { Start = name },
                        Right = new NumberExpr { Start = label, Value = index * elementSize },
                    };
                    model.Constants[labelName] = new ConstInfo { FullName = labelName, Unit = unit, Type = "uint", Token = label, Value = at };
                    model.AddShortName(label.Text, labelName);
                }
            }
        }
        else if (type == "string")
        {
            cursor.Expect("=");
            var sb = new StringBuilder();
            do
            {
                if (cursor.Current.Kind != TokenKind.String) throw new AsmException(cursor.Current, "string expected");
                sb.Append(cursor.Advance().Text);
            } while (cursor.Accept("+"));
            cursor.Expect(";");
            byte[] bytes = new byte[sb.Length + 1];
            for (int i = 0; i < sb.Length; i++) bytes[i] = (byte)sb[i];
            info = new ConstInfo { FullName = fullName, Unit = unit, Type = type, Token = name, IsData = true, StringBytes = bytes, Overlay = overlay };
        }
        else
        {
            cursor.Expect("=");
            Expr value = new ExpressionParser(cursor).Parse();
            cursor.Expect(";");
            info = new ConstInfo { FullName = fullName, Unit = unit, Type = type, Token = name, Value = value };
        }
        model.Constants[fullName] = info;
        model.AddShortName(name.Text, fullName);
    }

    private void ParseEnum(UnitInfo unit, TokenCursor cursor)
    {
        Token name = cursor.ExpectIdentifier();
        string fullName = unit.Name + "." + name.Text;
        if (model.Exists(fullName)) throw new AsmException(name, $"'{name.Text}' is already declared in {unit.Name}");
        var info = new EnumInfo { FullName = fullName, Name = name.Text, Unit = unit };
        cursor.Expect("{");
        var parser = new ExpressionParser(cursor);
        while (!cursor.Current.Is("}"))
        {
            Token member = cursor.ExpectIdentifier();
            Expr? value = null;
            if (cursor.Accept("=")) value = parser.Parse();
            info.Members.Add((member, value));
            if (!cursor.Accept(",")) break;
        }
        cursor.Expect("}");
        cursor.Accept(";");
        model.Enums[fullName] = info;
        model.AddShortName(name.Text, fullName);
    }

    private void ParseMethod(UnitInfo unit, TokenCursor cursor, List<Token> tokens)
    {
        Token name = cursor.Advance();
        cursor.Expect("(");
        if (!cursor.Current.Is(")")) throw new AsmException(cursor.Current, "methods take no arguments in assembly: pass values in registers or zero page");
        cursor.Advance();
        bool isInline = false, noOpt = false;
        if (cursor.Current.IsWord("inline")) { isInline = true; cursor.Advance(); }
        else if (cursor.Current.IsWord("noopt")) { noOpt = true; cursor.Advance(); }
        if (!cursor.Current.Is("{")) throw new AsmException(cursor.Current, "'{' expected (methods have no return type in assembly)");
        int bodyStart = cursor.Position;
        // skip the balanced body
        int depth = 0;
        do
        {
            Token t = cursor.Advance();
            if (t.Kind == TokenKind.End) throw new AsmException(name, $"'}}' expected: method '{name.Text}' is not closed");
            if (t.Is("{")) depth++;
            else if (t.Is("}")) depth--;
        } while (depth > 0);

        string fullName = unit.Name + "." + name.Text;
        if (model.Exists(fullName)) throw new AsmException(name, $"'{name.Text}' is already declared in {unit.Name} (no overloads in assembly)");
        model.Methods[fullName] = new MethodInfo
        {
            FullName = fullName,
            Name = name.Text,
            Unit = unit,
            Token = name,
            Tokens = tokens,
            BodyStart = bodyStart,
            IsInline = isInline,
            NoOptimise = noOpt,
            Overlay = overlay,
        };
        model.AddShortName(name.Text, fullName);
    }
}

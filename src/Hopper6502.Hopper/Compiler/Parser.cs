namespace Hopper6502.Hopper.Compiler;

/// <summary>Reads one file's tokens into its syntax (Reggie-16's Hopper_Language.md §1.3-§7).</summary>
public sealed class Parser
{
    private static readonly HashSet<string> SimpleTypes = new(StringComparer.Ordinal)
    {
        "bool", "byte", "char", "uint", "int", "long", "float", "string", "type", "variant", "file", "directory", "delegate",
    };

    private static readonly HashSet<string> AssignOps = new(StringComparer.Ordinal) { "=", "+=", "-=", "*=", "/=", "%=", "&=", "|=" };

    private readonly List<Token> tokens;
    private readonly List<Decl> pending = new();     // a property's set, declared after its get
    private readonly string path;
    private int at;
    private readonly HashSet<Expr> parenthesised = new(ReferenceEqualityComparer.Instance);

    public Parser(string path, List<Token> tokens)
    {
        this.path = path;
        this.tokens = tokens;
    }

    private Token Peek(int ahead = 0) => tokens[Math.Min(at + ahead, tokens.Count - 1)];

    private Token Take() => tokens[Math.Min(at++, tokens.Count - 1)];

    private static HopperException Error(Token t, string message) => new(t.Place, message);

    private Token Expect(string symbol)
    {
        var t = Peek();
        if (!t.Is(symbol)) throw Error(t, $"'{symbol}' expected, not {t}");
        return Take();
    }

    private bool Accept(string symbol)
    {
        if (!Peek().Is(symbol)) return false;
        at++;
        return true;
    }

    private Token ExpectIdentifier()
    {
        var t = Peek();
        if (t.Kind != TokenKind.Identifier) throw Error(t, $"a name expected, not {t}");
        return Take();
    }

    public FileSyntax ParseFile()
    {
        var first = Peek();
        bool isProgram = first.Is("program");
        if (!isProgram && !first.Is("unit")) throw Error(first, "a file starts with 'program' or 'unit'");
        Take();
        string name = ExpectIdentifier().Text;
        Expect("{");
        var uses = new List<(string, SourcePlace)>();
        var decls = new List<Decl>();
        while (!Peek().Is("}"))
        {
            if (Peek().Kind == TokenKind.End) throw Error(Peek(), "'}' expected at the end of the file");
            if (Peek().Is("uses"))
            {
                var u = Take();
                var s = Take();
                if (s.Kind != TokenKind.String) throw Error(s, "uses takes a string");
                uses.Add((s.StringValue!, u.Place));
                continue;
            }
            if (Peek().Is("friend"))
            {
                Take();
                ExpectIdentifier();
                Expect(";");
                continue;
            }
            decls.Add(TopLevel(isProgram));
            decls.AddRange(pending);
            pending.Clear();
        }
        Take();
        if (Peek().Kind != TokenKind.End) throw Error(Peek(), "nothing may follow the file's closing '}'");
        return new FileSyntax(path, isProgram, name, uses, decls);
    }

    // a constant's list of values: { a, b, c } (a comma after the last allowed)
    private ListLiteral ListValue()
    {
        var open = Take();
        var items = new List<Expr>();
        while (!Peek().Is("}"))
        {
            items.Add(Expression());
            if (!Peek().Is(",")) break;
            Take();
        }
        Expect("}");
        return new ListLiteral(open.Place, items);
    }

    private Decl TopLevel(bool isProgram)
    {
        var t = Peek();
        if (t.Is("const"))
        {
            Take();
            var type = Type();
            var name = ExpectIdentifier();
            Expect("=");
            var value = Peek().Is("{") ? ListValue() : Expression();
            Expect(";");
            return new ConstDecl(name.Place, name.Text, type, value);
        }
        if (t.Is("enum") || t.Is("flags"))
        {
            Take();
            var name = ExpectIdentifier();
            Expect("{");
            var members = new List<(string, Expr?, SourcePlace)>();
            while (!Peek().Is("}"))
            {
                var member = ExpectIdentifier();
                Expr? value = Accept("=") ? Expression() : null;
                members.Add((member.Text, value, member.Place));
                if (!Accept(",")) break;
            }
            Expect("}");
            return new EnumDecl(name.Place, name.Text, t.Is("flags"), members);
        }
        if (t.Is("record"))
        {
            Take();
            var name = ExpectIdentifier();
            Expect("{");
            var members = new List<(TypeSyntax, string, SourcePlace)>();
            while (!Peek().Is("}"))
            {
                var type = Type();
                var member = ExpectIdentifier();
                Expect(";");
                members.Add((type, member.Text, member.Place));
            }
            Expect("}");
            return new RecordDecl(name.Place, name.Text, members);
        }
        if (t.Is("delegate"))
        {
            Take();
            TypeSyntax? result = Peek().Kind == TokenKind.Identifier && Peek(1).Is("(") ? null : Type();
            var name = ExpectIdentifier();
            var parameters = Params();
            Expect(";");
            return new DelegateDecl(name.Place, name.Text, result, parameters);
        }
        if (t.Is("{") && isProgram)
            return new MethodDecl(t.Place, "Hopper", null, new List<Param>(), Block(), false, true, false);
        if (t.Kind == TokenKind.Identifier && Peek(1).Is("("))
        {
            // a method: no result
            var name = Take();
            var parameters = Params();
            var (body, isSystem) = Body();
            return new MethodDecl(name.Place, name.Text, null, parameters, body, isSystem, isProgram && name.Text == "Hopper", false);
        }
        var typeSyntax = Type();
        var id = ExpectIdentifier();
        if (Peek().Is("("))
        {
            var parameters = Params();
            var (body, isSystem) = Body();
            return new MethodDecl(id.Place, id.Text, typeSyntax, parameters, body, isSystem, false, false);
        }
        if (Peek().Is("{"))
        {
            // a property: get, then set if it has one (a method of its own, taking value)
            Take();
            if (!Peek().Is("get")) throw Error(Peek(), "a property's 'get' expected");
            Take();
            var (body, isSystem) = Body();
            if (Peek().Is("set"))
            {
                var set = Take();
                var (setBody, setSystem) = Body();
                pending.Add(new MethodDecl(id.Place, id.Text, null, new List<Param> { new("value", typeSyntax, false, set.Place) },
                    setBody, setSystem, false, true) { IsSetter = true });
            }
            Expect("}");
            return new MethodDecl(id.Place, id.Text, typeSyntax, new List<Param>(), body, isSystem, false, true);
        }
        Expr? init = null;
        if (Accept("=")) init = Expression();
        Expect(";");
        return new GlobalDecl(id.Place, id.Text, typeSyntax, init);
    }

    private List<Param> Params()
    {
        Expect("(");
        var list = new List<Param>();
        if (!Peek().Is(")"))
        {
            do
            {
                var place = Peek().Place;
                bool isRef = Accept("ref");
                var type = Type();
                var name = ExpectIdentifier();
                list.Add(new Param(name.Text, type, isRef, place));
            } while (Accept(","));
        }
        Expect(")");
        return list;
    }

    private (BlockStmt? Body, bool IsSystem) Body()
    {
        if (Peek().Is("system") || Peek().Is("library"))
        {
            Take();
            Expect(";");
            return (null, true);
        }
        return (Block(), false);
    }

    private bool StartsType(int ahead)
    {
        var t = Peek(ahead);
        return (t.Kind == TokenKind.Keyword && SimpleTypes.Contains(t.Text)) || t.Kind == TokenKind.Identifier;
    }

    private TypeSyntax Type()
    {
        var t = Peek();
        string name;
        if (t.Kind == TokenKind.Keyword && SimpleTypes.Contains(t.Text)) name = Take().Text;
        else if (t.Kind == TokenKind.Identifier)
        {
            name = Take().Text;
            while (Peek().Is(".") && Peek(1).Kind == TokenKind.Identifier) { Take(); name += "." + Take().Text; }
        }
        else if (t.Is("<"))
        {
            Take();
            var element = Type();
            if (Peek().Is(","))
            {
                Take();
                var value = Type();
                Expect(">");
                return new TypeSyntax("dictionary", t.Place, ListElement: value, DictionaryKey: element);
            }
            Expect(">");
            return new TypeSyntax("list", t.Place, ListElement: element);
        }
        else throw Error(t, $"a type expected, not {t}");
        if (Peek().Is("["))
        {
            Take();
            Expr? size = Peek().Is("]") ? null : Expression();
            Expect("]");
            return new TypeSyntax(name, t.Place, true, size);
        }
        return new TypeSyntax(name, t.Place);
    }

    private BlockStmt Block()
    {
        var open = Expect("{");
        var list = new List<Stmt>();
        while (!Peek().Is("}"))
        {
            if (Peek().Kind == TokenKind.End) throw Error(Peek(), "'}' expected");
            list.Add(Statement());
        }
        var close = Take();
        return new BlockStmt(open.Place, list) { EndLine = close.Place.Line };
    }

    /// <summary>A local's declaration starts here: a type, then a name.</summary>
    private bool IsDeclaration()
    {
        var t = Peek();
        if (t.Is("<")) return true;
        if (t.Kind == TokenKind.Keyword && SimpleTypes.Contains(t.Text)) return !Peek(1).Is("(");
        if (t.Kind != TokenKind.Identifier) return false;
        int save = at;
        try
        {
            Type();
            return Peek().Kind == TokenKind.Identifier;
        }
        catch (HopperException)
        {
            return false;
        }
        finally
        {
            at = save;
        }
    }

    private Stmt Statement()
    {
        var t = Peek();
        if (t.Is("{")) return Block();
        if (t.Is("if")) return If();
        if (t.Is("while"))
        {
            Take();
            Expect("(");
            var condition = Expression();
            Expect(")");
            return new WhileStmt(t.Place, condition, Block());
        }
        if (t.Is("loop"))
        {
            Take();
            return new LoopStmt(t.Place, Block());
        }
        if (t.Is("for")) return For();
        if (t.Is("switch")) return Switch();
        if (t.Is("foreach"))
        {
            Take();
            Expect("(");
            if (!(Peek().Kind == TokenKind.Identifier && Peek().Text == "var") && !Peek().Is("var")) throw Error(Peek(), "foreach takes 'var' and a name");
            Take();
            var name = ExpectIdentifier();
            Expect("in");
            var collection = Expression();
            Expect(")");
            return new ForeachStmt(t.Place, name.Text, collection, Block());
        }
        if (t.Is("break")) { Take(); Expect(";"); return new BreakStmt(t.Place); }
        if (t.Is("continue")) { Take(); Expect(";"); return new ContinueStmt(t.Place); }
        if (t.Is("return"))
        {
            Take();
            Expr? value = Peek().Is(";") ? null : Expression();
            Expect(";");
            return new ReturnStmt(t.Place, value);
        }
        var simple = Simple();
        Expect(";");
        return simple;
    }

    /// <summary>A declaration, an assignment, ++/--, a discard or a call (no ';').</summary>
    private Stmt Simple()
    {
        var t = Peek();
        if (t.Kind == TokenKind.Identifier && t.Text == "_" && Peek(1).Is("="))
        {
            Take();
            Take();
            return new DiscardStmt(t.Place, Expression());
        }
        if (IsDeclaration())
        {
            var type = Type();
            var name = ExpectIdentifier();
            Expr? init = Accept("=") ? Expression() : null;
            return new LocalStmt(name.Place, name.Text, type, init);
        }
        var target = Postfix();
        var op = Peek();
        if (op.Kind == TokenKind.Symbol && AssignOps.Contains(op.Text))
        {
            Take();
            return new AssignStmt(op.Place, target, op.Text, Expression());
        }
        if (op.Is("++") || op.Is("--"))
        {
            Take();
            return new IncDecStmt(op.Place, target, op.Text == "++");
        }
        if (target is CallExpr) return new CallStmt(t.Place, target);
        throw Error(op, "a statement is an assignment, ++, --, a call or a declaration");
    }

    private IfStmt If()
    {
        var t = Expect("if");
        Expect("(");
        var condition = Expression();
        Expect(")");
        var then = Block();
        Stmt? otherwise = null;
        if (Accept("else")) otherwise = Peek().Is("if") ? If() : Block();
        return new IfStmt(t.Place, condition, then, otherwise);
    }

    private ForStmt For()
    {
        var t = Expect("for");
        Expect("(");
        Stmt? init = Peek().Is(";") ? null : Simple();
        Expect(";");
        if (Peek().Is(";")) throw Error(Peek(), "a for loop's condition is required (loop is the endless loop)");
        var condition = Expression();
        Expect(";");
        Stmt? step = Peek().Is(")") ? null : Simple();
        Expect(")");
        return new ForStmt(t.Place, init, condition, step, Block());
    }

    private SwitchStmt Switch()
    {
        var t = Expect("switch");
        Expect("(");
        var value = Expression();
        Expect(")");
        Expect("{");
        var cases = new List<SwitchCase>();
        BlockStmt? otherwise = null;
        while (!Peek().Is("}"))
        {
            var c = Peek();
            if (c.Is("default"))
            {
                if (otherwise != null) throw Error(c, "a second default");
                Take();
                Expect(":");
                otherwise = Block();
                continue;
            }
            if (otherwise != null) throw Error(c, "default comes last");
            var labels = new List<(Expr, Expr?)>();
            while (Peek().Is("case"))
            {
                Take();
                do
                {
                    var low = Expression();
                    Expr? high = null;
                    if (Peek().Is(".") && Peek(1).Is(".")) { Take(); Take(); high = Expression(); }
                    labels.Add((low, high));
                } while (Accept(","));
                Expect(":");
            }
            if (labels.Count == 0) throw Error(c, "'case' or 'default' expected");
            cases.Add(new SwitchCase(labels, Block(), c.Place));
        }
        Take();
        return new SwitchStmt(t.Place, value, cases, otherwise);
    }

    public Expr Expression() => Conditional();

    private Expr Conditional()
    {
        var condition = Binary(0);
        if (!Peek().Is("?")) return condition;
        var q = Take();
        var whenTrue = Conditional();
        Expect(":");
        var whenFalse = Conditional();
        return new ConditionalExpr(q.Place, condition, whenTrue, whenFalse);
    }

    private static readonly string[][] Levels =
    {
        new[] { "||" }, new[] { "&&" }, new[] { "|" }, new[] { "^" }, new[] { "&" },
        new[] { "==", "!=" }, new[] { "<", "<=", ">", ">=" }, new[] { "<<", ">>" }, new[] { "+", "-" }, new[] { "*", "/", "%" },
    };

    private Expr Binary(int level)
    {
        if (level == Levels.Length) return Unary();
        var left = Binary(level + 1);
        while (Peek().Kind == TokenKind.Symbol && Levels[level].Contains(Peek().Text))
        {
            var op = Take();
            var right = Binary(level + 1);
            if (op.Text is "<<" or ">>")
            {
                foreach (var side in new[] { left, right })
                    if (side is BinaryExpr { Op: "+" or "-" } && !parenthesised.Contains(side))
                        throw Error(op, "a shift's operand may not be an unparenthesised + or -");
            }
            left = new BinaryExpr(op.Place, op.Text, left, right);
        }
        return left;
    }

    private Expr Unary()
    {
        var t = Peek();
        if (t.Is("-") || t.Is("+") || t.Is("!") || t.Is("~"))
        {
            Take();
            return new UnaryExpr(t.Place, t.Text, Unary());
        }
        return Postfix();
    }

    private Expr Postfix()
    {
        var e = Primary();
        while (true)
        {
            var t = Peek();
            if (t.Is(".") && !Peek(1).Is("."))
            {
                Take();
                var name = ExpectIdentifier();
                e = new MemberExpr(name.Place, e, name.Text);
            }
            else if (t.Is("("))
            {
                e = new CallExpr(t.Place, e, Args());
            }
            else if (t.Is("["))
            {
                Take();
                var index = Expression();
                Expect("]");
                e = new IndexExpr(t.Place, e, index);
            }
            else return e;
        }
    }

    private List<Argument> Args()
    {
        Expect("(");
        var list = new List<Argument>();
        if (!Peek().Is(")"))
        {
            do
            {
                bool isRef = Accept("ref");
                list.Add(new Argument(Expression(), isRef));
            } while (Accept(","));
        }
        Expect(")");
        return list;
    }

    private Expr Primary()
    {
        var t = Take();
        switch (t.Kind)
        {
            case TokenKind.Integer: return new IntLiteral(t.Place, t.Value);
            case TokenKind.Float: return new FloatLiteral(t.Place, t.Value);
            case TokenKind.Character: return new CharLiteral(t.Place, (int)t.Value);
            case TokenKind.String: return new StringLiteral(t.Place, t.StringValue!);
            case TokenKind.Identifier: return new NameExpr(t.Place, t.Text);
        }
        if (t.Is("true") || t.Is("false")) return new BoolLiteral(t.Place, t.Text == "true");
        if (t.Is("("))
        {
            var e = Expression();
            Expect(")");
            parenthesised.Add(e);
            return e;
        }
        if (t.Kind == TokenKind.Keyword && SimpleTypes.Contains(t.Text) && Peek().Is("("))
        {
            Take();
            var value = Expression();
            Expect(")");
            return new CastExpr(t.Place, t.Text, value);
        }
        if (t.Is("typeof"))
        {
            Expect("(");
            var value = Expression();
            Expect(")");
            return new TypeofExpr(t.Place, value);
        }
        if (t.Kind == TokenKind.Keyword && HType.Numbers.ContainsKey(t.Text)) return new TypeValueExpr(t.Place, t.Text);
        throw Error(t, $"an expression expected, not {t}");
    }
}

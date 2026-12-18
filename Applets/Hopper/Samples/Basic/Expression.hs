unit Expression
{
    // TiggerBASIC's recursive descent expression parser, its grammar, its order and its errors as
    // they were, but for two things: where it wrote Hopper VM code (HopperCode) it now works the
    // value out at once (Eval), so an expression is evaluated as it is read; and it reads the line
    // through Eval's cursor where it took the string apart a character at a time (a copy each).
    // Booleans are 1 and 0.
    uses "/Source/System/System"
    uses "Eval"
    uses "Errors"

    enum ExpressionType
    {
        Undefined, Integer, Boolean,
    }

    bool isHex(char c)
    {
        return Char.IsDigit(c) || ((c >= 'A') && (c <= 'F')) || ((c >= 'a') && (c <= 'f'));
    }

    ExpressionType ParsePrimary()
    {
        ExpressionType expressionType = ExpressionType.Undefined;
        loop // ParseUnary
        {
            char operator = Peek();
            if (   (operator == '+') || (operator == '-')
                || ((operator == 'N') && (PeekNth(1) == 'O') && (PeekNth(2) == 'T'))
               )
            {
                Consume(operator);
                if (operator == 'N')
                {
                    Consume('O');
                    Consume('T');
                    operator = '~';
                }
            }

            loop // ParsePrimary start
            {
                char token = Peek();
                // argumentless functions: TOP, GET, RND
                if ((token == 'T') && (PeekNth(1) == 'O') && (PeekNth(2) == 'P'))
                {
                    Skip(3);
                    Eval.PushTOP();
                    expressionType = ExpressionType.Integer;
                    break;
                }
                if ((token == 'G') && (PeekNth(1) == 'E') && (PeekNth(2) == 'T'))
                {
                    Skip(3);
                    Eval.Get();
                    expressionType = ExpressionType.Integer;
                    break;
                }
                if ((token == 'R') && (PeekNth(1) == 'N') && (PeekNth(2) == 'D'))
                {
                    Skip(3);
                    Eval.Rnd();
                    expressionType = ExpressionType.Integer;
                    break;
                }
                Eval.At = Eval.At + 1;
                if (Char.IsDigit(token))
                {
                    // integer literal
                    long integer = byte(token) - 48;
                    loop
                    {
                        char ch = Eval.Here;
                        if (!Char.IsDigit(ch)) { break; }
                        Eval.At = Eval.At + 1;
                        integer = integer * 10 + (byte(ch) - 48);
                        if (integer > 32767) { break; }
                    }
                    if (integer > 32767)
                    {
                        Error(4, Eval.Here);  // Integer expected
                        break;
                    }
                    Eval.PushInt(int(integer));
                    expressionType = ExpressionType.Integer;
                }
                else if (Char.IsUpper(token))
                {
                    Eval.GetVariable(byte(byte(token) - 65));
                    expressionType = ExpressionType.Integer;
                }
                else if (token == '(')
                {
                    expressionType = ParseExpression();
                    if (Eval.Condition != Conditions.None) { break; }
                    SkipSpaces();
                    if (Eval.Here != ')')
                    {
                        Error(17); // ')' expected.
                        break;
                    }
                    Skip(1);
                }
                else if (token == '&')
                {
                    // & prefix for hex
                    uint digits = 0;
                    uint ui = 0;
                    loop
                    {
                        char ch = Eval.Here;
                        if (!isHex(ch)) { break; }
                        Eval.At = Eval.At + 1;
                        digits++;
                        char d = Char.ToUpper(ch);
                        ui = (ui << 4) + ((d >= 'A') ? (byte(d) - 55) : (byte(d) - 48));
                    }
                    if ((digits == 0) || (digits > 4))
                    {
                        Error(24); // Invalid hexadecimal literal
                        break;
                    }
                    Eval.PushInt(int(ui));
                    expressionType = ExpressionType.Integer;
                }
                else if ((token == '!') || (token == '?') || (token == '@'))
                {
                    byte argumentsExpected = 1;
                    if (token == '@')
                    {
                        argumentsExpected = 2;
                    }
                    expressionType = ParseArguments(argumentsExpected);
                    if (Eval.Condition != Conditions.None) { break; }
                    if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                    if (token == '!')
                    {
                        Eval.PeekW();
                    }
                    else if (token == '?')
                    {
                        Eval.PeekB();
                    }
                    else
                    {
                        Eval.PeekBit();
                    }
                }
                else
                {
                    Error(3, token); // Unexpected character in expression
                }
                break;
            } // loop ParsePrimary end

            if (Eval.Condition != Conditions.None) { break; }
            if ((operator == '+') || (operator == '-') || (operator == '~'))
            {
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                if (operator == '-')
                {
                    Eval.Negate();
                }
                else if (operator == '~')
                {
                    Eval.Operation(Op.Not);
                }
            }
            break;
        } // loop ParseUnary
        return expressionType;
    }

    ExpressionType ParseFactor()
    {
        ExpressionType expressionType = ParsePrimary();
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char operator = Peek();
            if ((operator == '*') || (operator == '/') || (operator == '%'))
            {
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                Consume(operator);
                expressionType = ParsePrimary();
                if (Eval.Condition != Conditions.None) { break; }
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                if (operator == '*')
                {
                    Eval.Operation(Op.Mul);
                }
                else if (operator == '/')
                {
                    Eval.Operation(Op.Div);
                }
                else
                {
                    Eval.Operation(Op.Mod);
                }
                continue;
            }
            break;
        } // loop
        return expressionType;
    }

    ExpressionType ParseTerm()
    {
        ExpressionType expressionType = ParseFactor();
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char operator = Peek();
            if ((operator == '+') || (operator == '-'))
            {
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                Consume(operator);
                expressionType = ParseFactor();
                if (Eval.Condition != Conditions.None) { break; }
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                if (operator == '+') { Eval.Operation(Op.Add); }
                else                 { Eval.Operation(Op.Sub); }
                continue;
            }
            break;
        } // loop
        return expressionType;
    }

    ExpressionType ParseComparison()
    {
        ExpressionType expressionType = ParseTerm();
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char operator = Peek();
            if ((operator == '<') || (operator == '>') || (operator == '='))
            {
                // =, <, >,
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                Consume(operator);
                char operator2;
                if ((operator == '<') || (operator == '>'))
                {
                    operator2 = Peek();
                    if ((operator2 == '=') || (operator2 == '>'))
                    {
                        // <=, >=, <>
                        Consume(operator2);
                    }
                }

                expressionType = ParseTerm();
                if (Eval.Condition != Conditions.None) { break; }
                if (expressionType != ExpressionType.Integer) { Error(15); } // integer expression expected
                if (operator == '<')
                {
                    if (operator2 == '=')      { Eval.Operation(Op.Le); }
                    else if (operator2 == '>') { Eval.Operation(Op.Ne); }
                    else                       { Eval.Operation(Op.Lt); }
                }
                else if (operator == '>')
                {
                    if (operator2 == '=')      { Eval.Operation(Op.Ge); }
                    else                       { Eval.Operation(Op.Gt); }
                }
                else if (operator == '=')      { Eval.Operation(Op.Eq); }
                expressionType = ExpressionType.Boolean;
                break;
            }
            break;
        } // loop
        return expressionType;
    }

    ExpressionType ParseAnd()
    {
        ExpressionType expressionType = ParseComparison();
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char operator = Peek();
            if (    ((operator == 'A') && (PeekNth(1) == 'N') && (PeekNth(2) == 'D'))
                 || ((operator == 'I') && (PeekNth(1) == 'F')) // chained 'IF's behave like AND's
               )
            {
                if (expressionType != ExpressionType.Boolean) { Error(23); } // boolean expression expected
                Skip((operator == 'A') ? 3 : 2);
                expressionType = ParseComparison();
                if (Eval.Condition != Conditions.None) { break; }
                if (expressionType != ExpressionType.Boolean) { Error(23); } // boolean expression expected
                Eval.Operation(Op.And);
                continue;
            }
            break;
        } // loop
        return expressionType;
    }

    ExpressionType ParseExpression()
    {
        ExpressionType expressionType = ParseAnd();
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char operator = Peek();
            if ((operator == 'O') && (PeekNth(1) == 'R'))
            {
                if (expressionType != ExpressionType.Boolean) { Error(23); } // boolean expression expected
                Skip(2);
                expressionType = ParseAnd();
                if (Eval.Condition != Conditions.None) { break; }
                if (expressionType != ExpressionType.Boolean) { Error(23); } // boolean expression expected
                Eval.Operation(Op.Or);
                continue;
            }
            break;
        } // loop
        return expressionType;
    }

    // Used by '!', '?' and '@' for both Peek and Poke. Either the arguments are in parens like
    //   ?(M+L) = A  or A = ?(M+L)  or @(F, I)
    // or the argument is a single primary like
    //   !160=0 or PRINT !160
    // Calling ParseExpression(..) directly for this would continue through the expression and
    // confuse the assignment '=' with the comparison operator for equality.
    ExpressionType ParseArguments(byte argumentsExpected)
    {
        ExpressionType expressionType = ExpressionType.Undefined;
        if (Peek() == '(')
        {
            Skip(1);
            loop
            {
                expressionType = ParseExpression();
                if (Eval.Condition != Conditions.None) { break; }
                SkipSpaces();
                argumentsExpected--;
                if (argumentsExpected != 0)
                {
                    if (Eval.Here != ',')
                    {
                        Error(26); // ',' expected.
                        break;
                    }
                    Skip(1);
                    continue; // next argument
                }
                if (Eval.Here != ')')
                {
                    Error(17); // ')' expected.
                    break;
                }
                Skip(1);
                break;
            }
        }
        else
        {
            expressionType = ParsePrimary();
        }
        return expressionType;
    }
}

unit Tokens
{
    // The tokenizer: turns the typed line (Basic.inBuf) into a line record in Basic.tokBuf,
    // checking its syntax as it goes, so a wrong line is refused when it is typed, as Integer
    // BASIC refused it. Keywords are found in either case and everything is kept in upper case,
    // strings too (the Apple II had no lower case); a file name keeps its case.

    const byte kwAt     = 0x90;     // offset of the keyword table entry being tried
    const byte kwToken  = 0x91;
    const byte kwLen    = 0x92;     // its length and flags
    const byte kwCount  = 0x93;
    const byte kwChar   = 0xDE;     // the line's character being compared

    // Input:  Basic.inBuf, Basic.inLen
    // Output: Basic.tokBuf = [length][line low][line high][tokens][EOL];
    //         Flags.Numbered and Basic.lineNo when the line starts with a number (0-32767);
    //         the line number in the record is 0xFFFF when it does not.
    //         A syntax error reports and unwinds (Console.Error).
    Tokenize()
    {
        STZ Basic.scan
        LDA #3
        STA Basic.tokLen
        LDA Basic.flags
        AND #(~Basic.Flags.Numbered & 0xFF)
        STA Basic.flags
        LDA #0xFF
        STA Basic.lineNoL
        STA Basic.lineNoH

        skipSpaces();
        isDigit();
        if (C)
        {
            ReadNumber();
            LDA Basic.numL
            STA Basic.lineNoL
            LDA Basic.numH
            STA Basic.lineNoH
            LDA Basic.flags
            ORA # Basic.Flags.Numbered
            STA Basic.flags
        }
        loop
        {
            skipSpaces();
            if (Z) { break; }
            CMP #':'
            if (Z)                              // an empty statement is allowed
            {
                INC Basic.scan
                LDA # Basic.Token.Colon
                emit();
                continue;
            }
            statement();
            skipSpaces();
            if (Z) { break; }
            CMP #':'
            if (NZ) { Console.SyntaxError(); }
        }
        LDA # Basic.Token.EOL
        emit();
        LDA Basic.tokLen
        STA [Basic.tokBuf]
        LDY #1
        LDA Basic.lineNoL
        STA [Basic.tokBuf], Y
        INY
        LDA Basic.lineNoH
        STA [Basic.tokBuf], Y
    }

    // Reads a number of decimal digits at Basic.scan: 0-32767, else *** >32767 ERR.
    // Output: Basic.num
    ReadNumber()
    {
        STZ Basic.numL
        STZ Basic.numH
        loop
        {
            peek();
            isDigit();
            if (NC) { break; }
            INC Basic.scan
            AND #0x0F
            PHA
            ASL Basic.numL                  // num * 2
            ROL Basic.numH
            if (C) { Console.RangeError(); }
            LDA Basic.numL
            STA Basic.countL
            LDA Basic.numH
            STA Basic.countH
            ASL Basic.numL                  // num * 8
            ROL Basic.numH
            if (C) { Console.RangeError(); }
            ASL Basic.numL
            ROL Basic.numH
            if (C) { Console.RangeError(); }
            CLC                             // num * 10
            LDA Basic.numL
            ADC Basic.countL
            STA Basic.numL
            LDA Basic.numH
            ADC Basic.countH
            STA Basic.numH
            if (C) { Console.RangeError(); }
            PLA                             // + the digit
            CLC
            ADC Basic.numL
            STA Basic.numL
            if (C)
            {
                INC Basic.numH
                if (Z) { Console.RangeError(); }
            }
            LDA Basic.numH
            if (MI) { Console.RangeError(); }
        }
    }

    // ---- Statements -------------------------------------------------------------------------

    // One statement: a keyword and what it takes, or an assignment with no LET.
    statement()
    {
        IsLetter();
        if (NC) { Console.SyntaxError(); }
        matchKeyword();
        if (NC)
        {
            assignment();                   // a name: A = 1
            return;
        }
        LDA kwToken
        CMP # Basic.Token.Rem
        if (NC) { Console.SyntaxError(); }  // an operator or a function: not a statement
        emit();
        LDA Basic.kwEnd
        STA Basic.scan
        LDA kwToken
        switch (A)
        {
            case Basic.Token.Rem:
            {
                remark();
            }
            case Basic.Token.Save:
            case Basic.Token.Load:
            {
                fileName();
            }
            case Basic.Token.Let:
            {
                skipSpaces();
                assignment();
            }
            case Basic.Token.Print:
            {
                printList();
            }
            case Basic.Token.Goto:
            case Basic.Token.Gosub:
            {
                Expression();
            }
            case Basic.Token.Run:
            {
                skipSpaces();
                atEnd();
                if (NC) { Expression(); }   // RUN line
            }
            case Basic.Token.If:
            {
                ifThen();
            }
            case Basic.Token.For:
            {
                forTo();
            }
            case Basic.Token.Next:
            case Basic.Token.Dsp:
            case Basic.Token.NoDsp:
            {
                skipSpaces();
                scalarName();
            }
            case Basic.Token.Tab:
            case Basic.Token.Call:
            case Basic.Token.Himem:
            case Basic.Token.Lomem:
            case Basic.Token.Sleep:
            {
                Expression();
            }
            case Basic.Token.Poke:
            case Basic.Token.Pins:
            case Basic.Token.PinMode:
            {
                Expression();               // two: a, b
                comma();
                Expression();
            }
            case Basic.Token.Auto:
            case Basic.Token.Del:
            {
                Expression();               // n [, m]
                skipSpaces();
                CMP #','
                if (Z)
                {
                    comma();
                    Expression();
                }
            }
            case Basic.Token.Dim:
            {
                dimList();
            }
            case Basic.Token.Input:
            {
                inputList();
            }
            case Basic.Token.List:
            {
                skipSpaces();
                atEnd();
                if (NC)
                {
                    Expression();           // LIST from[,to]
                    skipSpaces();
                    CMP #','
                    if (Z)
                    {
                        INC Basic.scan
                        LDA # Basic.Token.Comma
                        emit();
                        Expression();
                    }
                }
            }
        }
    }

    // IF expression THEN line, or IF expression THEN statement
    ifThen()
    {
        Expression();
        skipSpaces();
        expectKeyword();
        CMP # Basic.Token.Then
        if (NZ) { Console.SyntaxError(); }
        LDA Basic.kwEnd
        STA Basic.scan
        skipSpaces();
        isDigit();
        if (C)
        {
            LDA # Basic.Token.ThenLine
            emit();
            Expression();
            return;
        }
        LDA # Basic.Token.Then
        emit();
        skipSpaces();
        statement();
    }

    // DIM name(size) or name$(size), several separated by commas
    dimList()
    {
        loop
        {
            skipSpaces();
            name();
            peek();
            CMP #'$'
            if (Z)
            {
                ORA #0x80
                emitNext();
                peek();
                CMP #'('
                if (NZ) { Console.SyntaxError(); }
                LDA # Basic.Token.SubOpen
            }
            else
            {
                CMP #'('
                if (NZ) { Console.SyntaxError(); }
                ORA #0x80
            }
            emitNext();
            Expression();
            closeParen();
            skipSpaces();
            CMP #','
            if (NZ) { break; }
            LDA # Basic.Token.Comma
            emitNext();
        }
    }

    // INPUT ["prompt",] variable [, variable]...
    inputList()
    {
        skipSpaces();
        CMP #'"'
        if (Z)
        {
            stringLiteral();
            skipSpaces();
            CMP #','
            if (NZ) { Console.SyntaxError(); }
            LDA # Basic.Token.Comma
            emitNext();
        }
        loop
        {
            skipSpaces();
            variable();
            skipSpaces();
            CMP #','
            if (NZ) { break; }
            LDA # Basic.Token.Comma
            emitNext();
        }
    }

    // A ',' that must be there.
    comma()
    {
        skipSpaces();
        CMP #','
        if (NZ) { Console.SyntaxError(); }
        LDA # Basic.Token.Comma
        emitNext();
    }

    // A ')' that must be there.
    closeParen()
    {
        skipSpaces();
        CMP #')'
        if (NZ) { Console.SyntaxError(); }
        LDA # Basic.Token.RParen
        emitNext();
    }

    // FOR name = expression TO expression [STEP expression]
    forTo()
    {
        skipSpaces();
        scalarName();
        skipSpaces();
        CMP #'='
        if (NZ) { Console.SyntaxError(); }
        INC Basic.scan
        LDA # Basic.Token.LetEq
        emit();
        Expression();
        skipSpaces();
        expectKeyword();
        CMP # Basic.Token.To
        if (NZ) { Console.SyntaxError(); }
        keywordToken();
        Expression();
        skipSpaces();
        IsLetter();
        if (NC) { return; }
        matchKeyword();
        if (NC) { return; }
        LDA kwToken
        CMP # Basic.Token.Step
        if (NZ) { return; }
        keywordToken();
        Expression();
    }

    // The keyword at Basic.scan: A = its token, or a syntax error if there is none.
    expectKeyword()
    {
        IsLetter();
        if (NC) { Console.SyntaxError(); }
        matchKeyword();
        if (NC) { Console.SyntaxError(); }
        LDA kwToken
    }

    // A REM's text: the blank after REM goes, the rest of the line stays, colons too.
    remark()
    {
        peek();
        CMP #' '
        if (Z) { INC Basic.scan }
        loop
        {
            peek();
            if (Z) { break; }
            INC Basic.scan
            ORA #0x80
            emit();
        }
    }

    // name = expression, name(i) = expression, name$ = string, name$(i) = string
    assignment()
    {
        variable();
        PHP
        skipSpaces();
        CMP #'='
        if (NZ) { Console.SyntaxError(); }
        INC Basic.scan
        LDA # Basic.Token.LetEq
        emit();
        PLP
        if (C)
        {
            stringOperand();
            return;
        }
        Expression();
    }

    // PRINT's items: strings and expressions, separated by ; or , (either may end the list).
    printList()
    {
        loop
        {
            skipSpaces();
            atEnd();
            if (C) { break; }
            CMP #';'
            if (Z)
            {
                INC Basic.scan
                LDA # Basic.Token.Semi
                emit();
                continue;
            }
            CMP #','
            if (Z)
            {
                INC Basic.scan
                LDA # Basic.Token.Comma
                emit();
                continue;
            }
            CMP #'"'
            if (Z)
            {
                stringLiteral();
            }
            else
            {
                isStringAhead();
                if (C)
                {
                    stringOperand();
                }
                else
                {
                    Expression();
                }
            }
            skipSpaces();
            atEnd();
            if (C) { break; }
            CMP #';'
            if (Z) { continue; }
            CMP #','
            if (Z) { continue; }
            Console.SyntaxError();          // two items with nothing between
        }
    }

    // "text": a quote not closed on the line is a syntax error.
    stringLiteral()
    {
        INC Basic.scan
        LDA # Basic.Token.Quote
        emit();
        loop
        {
            peek();
            if (Z) { Console.SyntaxError(); }
            INC Basic.scan
            CMP #'"'
            if (Z) { break; }
            ORA #0x80
            emit();
        }
        LDA # Basic.Token.Quote
        emit();
    }

    // A file name or path: up to a blank, a colon or the end, or in quotes. One is required.
    // It is kept in lower case, the board's names: what is typed shows in upper case, as on the
    // Apple II, so its case could not be seen. LOAD SIEVE reads sieve.int.
    fileName()
    {
        skipSpaces();
        STZ Basic.temp                      // characters taken
        STZ Basic.kwEnd                     // 1: in quotes
        CMP #'"'
        if (Z)
        {
            INC Basic.scan
            INC Basic.kwEnd
        }
        loop
        {
            LDY Basic.scan
            CPY Basic.inLen
            if (C) { break; }
            LDA [Basic.inBuf], Y
            INC Basic.scan
            CMP #'"'
            if (Z)
            {
                LDX Basic.kwEnd
                if (NZ) { break; }          // the closing quote
            }
            LDX Basic.kwEnd
            if (Z)
            {
                CMP #' '
                if (Z) { DEC Basic.scan break; }
                CMP #':'
                if (Z) { DEC Basic.scan break; }
            }
            CMP #'A'
            if (C)
            {
                CMP #('Z' + 1)
                if (NC) { ORA #0x20 }       // lower case
            }
            ORA #0x80
            emit();
            INC Basic.temp
        }
        LDA Basic.temp
        if (Z) { Console.SyntaxError(); }
    }

    // ---- Expressions ------------------------------------------------------------------------

    // An expression: operands and operators, checked here, evaluated at run time by
    // Eval.Expression. It ends at anything that cannot continue it (a ')' it did not open
    // included); a '(' it opened and did not close is a syntax error.
    Expression()
    {
        LDA Basic.depth                     // a subscript's expression is inside another
        PHA
        expression();
        PLA
        STA Basic.depth
    }

    expression()
    {
        STZ Basic.depth
        loop
        {
            operand();
            loop                            // operators, or the ')' that close
            {
                skipSpaces();
                CMP #')'
                if (Z)
                {
                    LDA Basic.depth
                    if (Z) { return; }      // not ours
                    DEC Basic.depth
                    INC Basic.scan
                    LDA # Basic.Token.RParen
                    emit();
                    continue;
                }
                binaryOperator();
                if (C) { break; }           // an operand follows
                LDA Basic.depth
                if (NZ) { Console.SyntaxError(); }
                return;
            }
        }
    }

    // Unary operators, '(' and functions, then a number or a name.
    operand()
    {
        loop
        {
            skipSpaces();
            CMP #'-'
            if (Z)
            {
                LDA # Basic.Token.Neg
                emitNext();
                continue;
            }
            CMP #'+'
            if (Z)
            {
                LDA # Basic.Token.Pos
                emitNext();
                continue;
            }
            CMP #'('
            if (Z)
            {
                LDA # Basic.Token.LParen
                emitNext();
                open();
                continue;
            }
            CMP #'"'
            if (Z)
            {
                stringLiteral();
                stringComparison();
                return;
            }
            isDigit();
            if (C)
            {
                ReadNumber();
                LDA # Basic.Token.Num
                emit();
                LDA Basic.numL
                emit();
                LDA Basic.numH
                emit();
                return;
            }
            IsLetter();
            if (NC) { Console.SyntaxError(); }
            matchKeyword();
            if (NC)
            {
                variable();
                if (C) { stringComparison(); }
                return;
            }
            LDA kwToken
            CMP # Basic.Token.Len
            if (Z)
            {
                stringFunction();
                return;
            }
            CMP # Basic.Token.Asc
            if (Z)
            {
                stringFunction();
                return;
            }
            CMP # Basic.Token.Not
            if (Z)
            {
                keywordToken();
                continue;
            }
            CMP # Basic.Token.Peek
            if (Z)
            {
                keywordToken();
                open();
                continue;
            }
            CMP # Basic.Token.PinsFn
            if (Z)
            {
                keywordToken();
                open();
                continue;
            }
            CMP # Basic.Token.Abs
            if (NC) { Console.SyntaxError(); }
            CMP #(Basic.Token.Rnd + 1)
            if (C) { Console.SyntaxError(); }
            keywordToken();                 // ABS( SGN( RND(
            open();
        }
    }

    // One more '(': at most Basic.maxDepth, else *** TOO LONG ERR.
    open()
    {
        INC Basic.depth
        LDA Basic.depth
        CMP #(Basic.maxDepth + 1)
        if (C) { Console.TooLongError(); }
    }

    // A binary operator at Basic.scan.
    // Output: C set if one was taken (an operand must follow)
    binaryOperator()
    {
        peek();
        switch (A)
        {
            case '+': { LDA # Basic.Token.Plus  emitNext(); SEC return; }
            case '-': { LDA # Basic.Token.Minus emitNext(); SEC return; }
            case '*': { LDA # Basic.Token.Mul   emitNext(); SEC return; }
            case '/': { LDA # Basic.Token.Div   emitNext(); SEC return; }
            case '^': { LDA # Basic.Token.Pow   emitNext(); SEC return; }
            case '=': { LDA # Basic.Token.Eq    emitNext(); SEC return; }
            case '#': { LDA # Basic.Token.Ne    emitNext(); SEC return; }
            case '<':
            {
                INC Basic.scan
                peek();
                CMP #'='
                if (Z) { LDA # Basic.Token.Le    emitNext(); SEC return; }
                CMP #'>'
                if (Z) { LDA # Basic.Token.NeAlt emitNext(); SEC return; }
                LDA # Basic.Token.Lt
                emit();
                SEC
                return;
            }
            case '>':
            {
                INC Basic.scan
                peek();
                CMP #'='
                if (Z) { LDA # Basic.Token.Ge emitNext(); SEC return; }
                LDA # Basic.Token.Gt
                emit();
                SEC
                return;
            }
        }
        IsLetter();
        if (NC) { CLC return; }
        matchKeyword();
        if (NC) { CLC return; }
        LDA kwToken
        CMP # Basic.Token.And
        if (Z) { keywordToken(); SEC return; }
        CMP # Basic.Token.Or
        if (Z) { keywordToken(); SEC return; }
        CMP # Basic.Token.Mod
        if (Z) { keywordToken(); SEC return; }
        CLC                                 // another keyword (THEN ...) ends the expression
    }

    // LEN( string ) or ASC( string ): a number operand.
    stringFunction()
    {
        keywordToken();
        skipSpaces();
        stringOperand();
        closeParen();
    }

    // After a string operand in an expression: = # or <>, then another string.
    stringComparison()
    {
        skipSpaces();
        CMP #'='
        if (Z)
        {
            LDA # Basic.Token.StrEq
        }
        else
        {
            CMP #'#'
            if (Z)
            {
                LDA # Basic.Token.StrNe
            }
            else
            {
                CMP #'<'
                if (NZ) { Console.SyntaxError(); }
                INC Basic.scan
                peek();
                CMP #'>'
                if (NZ) { Console.SyntaxError(); }
                LDA # Basic.Token.StrNeAlt
            }
        }
        emitNext();
        skipSpaces();
        stringOperand();
    }

    // A string: "text", name$ or name$(i[,j]).
    stringOperand()
    {
        skipSpaces();
        CMP #'"'
        if (Z)
        {
            stringLiteral();
            return;
        }
        variable();
        if (NC) { Console.SyntaxError(); }
    }

    // Output: C set if a name ending in '$' is at Basic.scan
    isStringAhead()
    {
        LDA Basic.scan
        PHA
        loop
        {
            peek();
            isAlphaNumeric();
            if (NC) { break; }
            INC Basic.scan
        }
        PLA
        STA Basic.scan
        CPY Basic.inLen                     // peek left Y at the character after the name
        if (C) { CLC return; }
        LDA [Basic.inBuf], Y
        CMP #'$'
        if (Z) { SEC return; }
        CLC
    }

    // A variable: name (a number), name(i) (an element of an array), name$ or name$(i[,j])
    // (a string, or part of one).
    // Output: C set for a string
    variable()
    {
        name();
        peek();
        CMP #'$'
        if (Z)
        {
            ORA #0x80
            emitNext();
            peek();
            CMP #'('
            if (Z)
            {
                LDA # Basic.Token.SubOpen
                emitNext();
                Expression();
                skipSpaces();
                CMP #','
                if (Z)
                {
                    LDA # Basic.Token.Comma
                    emitNext();
                    Expression();
                }
                closeParen();
            }
            SEC
            return;
        }
        CMP #'('
        if (Z)
        {
            ORA #0x80                       // the '(' is part of an array's name
            emitNext();
            Expression();
            closeParen();
        }
        CLC
    }

    // A number variable's name, and nothing after it (FOR, NEXT, DSP).
    scalarName()
    {
        name();
        peek();
        CMP #'$'
        if (Z) { Console.SyntaxError(); }
        CMP #'('
        if (Z) { Console.SyntaxError(); }
    }

    // A variable's name: a letter, then letters and digits, up to 100 of them. AND, MOD, OR,
    // STEP and THEN end a name wherever they start in it (A26).
    name()
    {
        peek();
        IsLetter();
        if (NC) { Console.SyntaxError(); }
        isBuried();
        if (C) { Console.SyntaxError(); }
        STZ Basic.temp
        loop
        {
            peek();
            Console.ToUpper();
            isAlphaNumeric();
            if (NC) { break; }
            isBuried();
            if (C) { break; }
            peek();
            ORA #0x80
            emitNext();
            INC Basic.temp
            LDA Basic.temp
            CMP #(Basic.maxVarName + 1)
            if (C) { Console.TooLongError(); }
        }
    }

    // Output: C set if AND, MOD, OR, STEP or THEN starts at Basic.scan
    isBuried()
    {
        matchKeyword();
        if (NC) { return; }
        LDA kwLen
        AND # Basic.KeywordBuried
        if (Z) { CLC return; }
        SEC
    }

    // Emits the matched keyword's token and moves past it.
    keywordToken()
    {
        LDA kwToken
        emit();
        LDA Basic.kwEnd
        STA Basic.scan
    }

    // ---- Keywords and characters --------------------------------------------------------------

    // Finds the keyword at Basic.scan.
    // Output: C set: kwToken, kwLen, and Basic.kwEnd = the index after it; C clear: none
    matchKeyword()
    {
        firstKeyword();
        loop
        {
            LDA [Basic.kw]
            if (Z) { CLC return; }
            STA kwToken
            LDY #1
            LDA [Basic.kw], Y
            STA kwLen
            AND # Basic.KeywordLength
            STA kwCount
            STZ kwAt                        // characters matched
            loop
            {
                LDA Basic.scan
                CLC
                ADC kwAt
                TAY
                CPY Basic.inLen
                if (C) { break; }           // the line ends first
                LDA [Basic.inBuf], Y
                Console.ToUpper();
                STA kwChar
                LDA kwAt
                CLC
                ADC #2
                TAY
                LDA [Basic.kw], Y
                CMP kwChar
                if (NZ) { break; }
                INC kwAt
                DEC kwCount
                if (Z) { break; }
            }
            LDA kwCount
            if (Z)
            {
                LDA Basic.scan
                CLC
                ADC kwAt
                STA Basic.kwEnd
                TAY
                LDA kwLen
                if (PL) { SEC return; }     // a prefix is enough
                CPY Basic.inLen             // a whole word: not followed by a letter or digit
                if (C) { SEC return; }
                LDA [Basic.inBuf], Y
                Console.ToUpper();
                isAlphaNumeric();
                if (NC) { SEC return; }
            }
            nextKeyword();
        }
    }

    // Finds the entry for a token (LIST).
    // Input: A = the token. Output: C set and Basic.kw = its entry; C clear if there is none
    FindKeyword()
    {
        STA kwToken
        firstKeyword();
        loop
        {
            LDA [Basic.kw]
            if (Z) { CLC return; }
            CMP kwToken
            if (Z) { SEC return; }
            nextKeyword();
        }
    }

    firstKeyword()
    {
        LDA #(Basic.Keywords % 256)
        STA Basic.kwL
        LDA #(Basic.Keywords / 256)
        STA Basic.kwH
    }

    // Basic.kw to the next entry: 2 + its length on.
    nextKeyword()
    {
        LDY #1
        LDA [Basic.kw], Y
        AND # Basic.KeywordLength
        CLC
        ADC #2
        ADC Basic.kwL
        STA Basic.kwL
        if (C) { INC Basic.kwH }
    }

    // Writes a byte to the record and moves past the character: see emit.
    emitNext()
    {
        INC Basic.scan
        emit();
    }

    // Writes a byte to the record: *** TOO LONG ERR past 255 bytes.
    // Input: A
    emit()
    {
        LDY Basic.tokLen
        CPY #0xFF
        if (C) { Console.TooLongError(); }
        STA [Basic.tokBuf], Y
        INC Basic.tokLen
    }

    // Output: A = the character at Basic.scan in upper case, 0 at the end (Z set then)
    peek()
    {
        LDY Basic.scan
        CPY Basic.inLen
        if (C)
        {
            LDA #0
            return;
        }
        LDA [Basic.inBuf], Y
        Console.ToUpper();
        CMP #0                              // Z for a 0 byte
    }

    // Moves past blanks. Output: A = the next character (as peek), Z set at the end
    skipSpaces()
    {
        loop
        {
            peek();
            CMP #' '
            if (NZ) { break; }
            INC Basic.scan
        }
        CMP #0
    }

    // Output: C set at the end of the statement (the line's end or ':'); A = the character
    atEnd()
    {
        peek();
        if (Z) { SEC return; }
        CMP #':'
        if (Z) { SEC return; }
        CLC
    }

    // Input: A. Output: C set for '0'-'9'. Preserves: A, X, Y
    isDigit()
    {
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (C) { CLC return; }
        SEC
    }

    // Input: A (upper case). Output: C set for 'A'-'Z'. Preserves: A, X, Y
    IsLetter()
    {
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (C) { CLC return; }
        SEC
    }

    // Input: A (upper case). Output: C set for 'A'-'Z' or '0'-'9'. Preserves: A, X, Y
    isAlphaNumeric()
    {
        isDigit();
        if (C) { return; }
        IsLetter();
    }
}

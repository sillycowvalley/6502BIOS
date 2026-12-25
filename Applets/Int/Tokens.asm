unit Tokens
{
    // The tokenizer: turns the typed line (Basic.InBuf) into tokens in Basic.Line,
    // checking its syntax as it goes, so a wrong line is refused when it is typed, as Integer
    // BASIC refused it. What may follow each word is the word's codes in Basic.Words.

    // Input:  Basic.InBuf, ending with 0; Basic.lineNo = the number of a line without one (AUTO), or
    //         bit 7 of its high byte clear: there is none
    // Output: the tokens from offset 3 of Basic.Line, ending with EOL; Basic.tokLen; Basic.lineNo =
    //         the number the line starts with (0-32767), if it does
    Tokenize()
    {
        LDA #3
        STA Basic.tokLen
        Digit();
        if (NC)
        {
            literalNumber();
            LDX # Basic.lineNoL
            Store.SetLine();
        }
        loop
        {
            ended();                        // an empty statement is allowed
            if (NZ) { statement(); }
            Peek();
            if (Z) { emit(); return; }      // EOL
            LDA # Basic.Token.Colon
            expect();
        }
    }

    // ---- Statements and their syntax --------------------------------------------------------------

    // One statement: a word and what its codes say, or an assignment. A word may be a name too, or how
    // one starts: DEL=1, MODE=1.
    statement()
    {
        Find();
        CMP # Basic.Token.Rem               // (REM=== is a remark)
        if (NZ)
        {
            LDX Basic.after
            LDY Basic.InBuf, X
            CPY #'='
            if (Z) { assign(); return; }
        }
        SEC
        SBC # Basic.Token.If                // an operator or a function is not a statement
        CMP #(Basic.Token.Num - Basic.Token.If)     // Num is no word
        if (C) { assign(); return; }
        accept();
    }

    // Takes the word found, then what its codes say: after the words from LParen to Gosub, an
    // expression first.
    accept()
    {
        take();
        SEC
        SBC # Basic.Token.LParen
        CMP #(Basic.Token.List - Basic.Token.LParen)
        loop
        {
            LDA # Basic.Code.Expr
            if (C)
            {
                Next();
                CMP #' '
                if (C) { return; }          // the next word
                CMP # Basic.Code.Loop5
                if (C)                      // back 5, 4 or 3 characters
                {
                    SBC #(Basic.Code.Loop5 + 5)
                    ADC Basic.kwL           // (C is clear)
                    STA Basic.kwL
                    if (NC) { DEC Basic.kwH }
                    SEC
                    continue;
                }
            }
#ifdef CPU_6502                              // an element may look for words of its own
            TAX
            LDA Basic.kwL
            PHA
            LDA Basic.kwH
            PHA
            TXA
#else
            LDX Basic.kwL
            PHX
            LDX Basic.kwH
            PHX
#endif
            element();
            PLA
            STA Basic.kwH
            PLA
            STA Basic.kwL
            SEC
        }
    }

    // What one code says. Input: A = the code
    element()
    {
        CMP # Basic.Code.Expr
        if (NC) { expect(); return; }
        ASL A
        TAX
        JMP [elements - 2 * Basic.Code.Expr, X]
    }

    const uint[] elements = {
        expression, atEnd, optional, numberName, variable, dimVariable, optional, assign, remark, fileName,
        item, separator, stringOperand, operand, then, prompt
    };

    // Ends accept, from an element: the statement ends here.
    quit()
    {
        PLA                                 // the return to accept
        PLA
        PLA                                 // and its place in the codes
        PLA
    }

    atEnd()
    {
        ended();
        if (NZ) { return; }
        JMP quit
    }

    // Code.More and Code.Step: the word 11 below the code, or the statement ends. Input: X = 2 * the code
    optional()
    {
        TXA
        LSR A
        SBC #(Basic.Code.More - Basic.Token.Comma - 1)  // C is clear
        maybe();
        if (NC) { return; }
        JMP quit
    }

    // A word that must be there. Input: A = its token
    expect()
    {
        maybe();
        if (NC) { return; }
        Console.SyntaxError();
    }

    // Takes a word if it is next. Input: A = its token. Output: C clear if it was there
    maybe()
    {
        PHA
        Find();
        PLA
        EOR Basic.token
        CMP #1
        if (C) { return; }
        take();
    }

    // THEN line, or THEN statement
    then()
    {
        LDA # Basic.Token.Then
        expect();
        Digit();
        if (NC) { expression(); return; }
        statement();
    }

    // variable = expression, or string
    assign()
    {
        variable();
        PHA
        LDA # Basic.Token.Eq
        expect();
        PLA
        CMP # Basic.Token.Str
        if (Z) { stringOperand(); return; }
        expression();
    }

    // A number variable and nothing after its name (FOR, NEXT, DSP).
    numberName()
    {
        variable();
        if (Z) { return; }
        Console.SyntaxError();
    }

    // DIM's: whatever it is, it must end with its ')'.
    dimVariable()
    {
        variable();
        LDY Basic.tokLen
        LDA Basic.Line - 1, Y
        CMP # Basic.Token.RParen
        if (Z) { return; }
        Console.SyntaxError();
    }

    // INPUT's "prompt",
    prompt()
    {
        Peek();
        CMP #'"'
        if (NZ) { return; }
        literal();
        LDA # Basic.Token.Comma
        expect();
    }

    // PRINT's item: a string or an expression, or nothing before a ';' or ','
    item()
    {
        Find();
        LSR A
        CMP #(Basic.Token.Comma / 2)        // Comma or Semi
        if (Z) { return; }
        primary();
        if (Z) { return; }                  // a string
        operators();
    }

    // PRINT's ';' or ','
    separator()
    {
        LDA # Basic.Token.Semi
        maybe();
        if (NC) { return; }
        LDA # Basic.Token.Comma
        expect();
    }

    // A REM's text: the blank after REM goes, the rest of the line stays, colons too. It is
    // there even when it is empty: LIST puts REM's blank before it.
    remark()
    {
        LDX Basic.scan
        LDA Basic.InBuf, X
        CMP #' '
        if (Z) { INX }
        LDA # Basic.Token.Text
        STA Basic.quote                     // (no character is that)
        text();
    }

    // "text": a quote not closed on the line is a syntax error. Input: A = the '"', X = Basic.scan.
    // Output: Z set
    literal()
    {
        INX
        STA Basic.quote
        LDA # Basic.Token.Quote
        text();
        if (Z) { Console.SyntaxError(); return; }
        INC Basic.scan
        LDA #0
    }

    // A file name or path: up to a colon or the end. One is required.
    fileName()
    {
        ended();
        if (Z) { Console.SyntaxError(); return; }
        LDA #':'
        STA Basic.quote
        LDA # Basic.Token.Text
        text();
    }

    // Emits a token, then the characters from X up to Basic.quote or the end, with bit 7 set.
    // Input: A = the token. Output: Basic.scan at the character that ended it; A = it, and its flags
    text()
    {
        emit();
        loop
        {
            LDA Basic.InBuf, X
            if (Z) { break; }
            CMP Basic.quote
            if (Z) { break; }
            ORA #0x80
            emit();
            INX
        }
        STX Basic.scan
        TAX
    }

    // ---- Expressions ------------------------------------------------------------------------

    // An expression: operands and operators, checked here, evaluated at run time by Eval. It
    // ends at anything that cannot carry it on.
    expression()
    {
        operand();
        operators();
    }

    // The rest of an expression, after its first operand.
    operators()
    {
        loop
        {
            Find();
            SEC
            SBC # Basic.Token.Or
            CMP #(Basic.Token.Len - Basic.Token.Or)
            if (C) { return; }
            take();
            operand();
        }
    }

    // A number, or a comparison of strings: = # or <>, then another string.
    // *** TOO LONG ERR if the stack runs low.
    operand()
    {
        TSX                                 // (here, for - - - 1 too)
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); return; }
        primary();
        if (NZ) { return; }
        Find();
        SEC
        SBC # Basic.Token.Eq
        CMP #3
        if (C) { Console.SyntaxError(); return; }
        take();
        stringOperand();
    }

    // A string: "text", name$ or name$(i[,j]).
    stringOperand()
    {
        primary();
        if (Z) { return; }
        Console.SyntaxError();
    }

    // A number, a variable, a string, or a word an operand may start with. Output: Z set if it is a string
    primary()
    {
        Peek();
        CMP #'"'
        if (Z) { literal(); return; }
        IsDigit();
        if (NC)
        {
            literalNumber();
            LDA # Basic.Token.Num
            emit();
            LDA Basic.opAL
            emit();
            LDA Basic.opAH
            emit();
        }
        else
        {
            Find();
            SEC
            SBC # Basic.Token.Minus
            CMP #(Basic.Token.Plus - Basic.Token.Minus + 1)
            if (C)                          // not a sign
            {
                SBC #(Basic.Token.Len - Basic.Token.Minus)
                CMP #(Basic.Token.If - Basic.Token.Len)
                if (C)                      // no word, or not one for here: it is a name
                {
                    variable();
                    CMP # Basic.Token.Str
                    return;
                }
            }
            accept();
        }
        LDA #1                              // a number
    }

    // A variable: name (a number), name(i) (an element of an array), name$ or name$(i[,j]) (a
    // string, or part of one). A name is a letter, then letters and digits; AND, MOD, OR, STEP
    // and THEN end it wherever they start.
    // Output: A = 0 (a number), Token.Arr or Token.Str, and the flags for it
    variable()
    {
        Peek();
        STX Basic.nameStart
        SBC #'A'                            // (C is set, or A is 0)
        CMP #26
        if (C) { Console.SyntaxError(); return; }
        loop
        {
            INC Basic.scan
            LDX Basic.scan
            LDA Basic.InBuf, X
            IsAlphaNumeric();
            if (C) { break; }
            Find();
            SEC
            SBC # Basic.Token.Step
            CMP #(Basic.Token.Pow - Basic.Token.Step + 1)
            if (NC) { break; }
        }
        LDX # Basic.Token.Str               // A = the character there less 'A', or 0 to 4: a word
        CMP #(256 + '$' - 'A')
        if (NZ)
        {
            DEX                             // Arr
            CMP #(256 + '(' - 'A')
            if (NZ) { LDX #0 }
        }
        PHX                                 // the kind
        TXA
        if (NZ)
        {
            INC Basic.scan                  // the '$' or '(' is the end of the name
            emit();
        }
        name();
        PLA
        PHA
        if (NZ)
        {
            CMP # Basic.Token.Str
            if (C)
            {
                LDA # Basic.Token.LParen
                maybe();
                if (C) { PLA return; }
                expression();
                LDA # Basic.Token.Comma
                maybe();
            }
            if (NC) { expression(); }
            LDA # Basic.Token.RParen
            expect();
        }
        PLA
    }

    // The number of the name in InBuf from Basic.nameStart to Basic.scan, a new one if it is
    // not there: emitted.
    name()
    {
        FirstName();
        LDA #0xFF
        STA Basic.temp
        loop
        {
            DEC Basic.temp
            LDA Basic.temp
            CMP Basic.names
            if (Z) { newName(); break; }
            LDX Basic.nameStart
            match();
            if (Z)
            {
                CPX Basic.scan
                if (Z) { break; }
            }
        }
        LDA Basic.temp
        emit();
    }

    // Puts the name in InBuf from Basic.nameStart to Basic.scan after the last one, and its value, 0, in
    // front of the others. *** MEM FULL ERR if there is no room.
    newName()
    {
        LDA Basic.names                     // the place: where the values start
        if (PL) { JMP Console.MemFullError }
        ASL A
        ADC #1
        STA Basic.lpL
        LDA Basic.valuesH
        STA Basic.lpH
        LDA Basic.scan                      // the name's length, + 3
        CLC
        SBC Basic.nameStart
        ADC #3
        Store.Room();
        Store.Open();
        LDX # Basic.nm
        Store.Subtract();
        DEC Basic.names
        LDY #0
        TYA
        LDX Basic.nameStart
        loop
        {
            STA [Basic.lp], Y
            INY
            LDA Basic.InBuf, X
            INX
            CPX Basic.scan
            if (Z) { break; }
        }
        ORA #0x80
        STA [Basic.lp], Y
        INY
        LDA #0
        STA [Basic.lp], Y
        INY
        STA [Basic.lp], Y
    }

    // ---- Words and characters -----------------------------------------------------------------

    // Finds the word at Basic.scan, past blanks. TO to '^', IF, NEXT, INPUT, FOR, REM, END, LET ... may run on into
    // a letter, as in Integer BASIC (FORI=1TON, IFA=BTHENC=0, REMARK: REM ARK). NOT and TAB to NODSP must not:
    // NOTE, TABLE, DELAY, PRINTER, CONE, POPULATION and DIME are names.
    // Output: A and Basic.token = the word, Basic.after = the index after it, Basic.kw = its
    //         last character; Token.Num: there is none
    Find()
    {
        Peek();
        First();
        STZ Basic.token
        loop
        {
            INC Basic.token
            LDA Basic.token
            CMP # Basic.Token.Num
            if (Z) { return; }              // past the last word
            LDX Basic.scan
            match();
            if (NZ) { continue; }
            STX Basic.after
            LDA [Basic.kw]
            CMP #('A' | 0x80)
            if (NC) { break; }
            LDA Basic.token
            CMP # Basic.Token.Not
            if (NZ)
            {
                SBC # Basic.Token.Tab       // (TO to '^', and IF, come out above too)
                CMP #(Basic.Token.NoDsp - Basic.Token.Tab + 1)
                if (C) { break; }
            }
            LDA Basic.InBuf, X
            CMP #'A'
            if (NC) { break; }
        }
        LDA Basic.token
    }

    // Compares the next word of the table (or the next name) with InBuf at X.
    // Output: Z set if it is there, X = the index after it; Basic.kw = the word's last character
    match()
    {
        loop
        {
            Letter();
            CMP #('(' | 0x80)
            if (Z)                          // the '(' that ends a word may have a blank before it
            {
                LDY Basic.InBuf, X
                CPY #' '
                if (Z) { INX }
            }
            EOR Basic.InBuf, X
            INX
            ASL A                           // 0 if at most bit 7 differs, and C if it does: the last character
            if (NZ) { break; }
            if (C) { return; }
        }
        loop
        {
            LDA [Basic.kw]
            if (MI) { return; }
            Next();
        }
    }

    // Basic.kw to before the first word. Preserves: X. Munts: Y
    First()
    {
        LDA #((Basic.Words - 1) % 256)
        LDY #((Basic.Words - 1) / 256)
        at();
    }

    // Basic.kw to before the first name. Preserves: X. Munts: Y
    FirstName()
    {
        LDA Basic.nmL
        LDY Basic.nmH
        at();
    }

    // Basic.kw = A, Y
    at()
    {
        STA Basic.kwL
        STY Basic.kwH
    }

    // Moves Basic.kw on to the next character, past the codes of the word before. Output: A = it,
    // C set. Preserves: X
    Letter()
    {
        loop
        {
            Next();
            CMP #' '
            if (C) { break; }
        }
    }

    // Moves Basic.kw on. Output: A = the byte there, and its flags. Preserves: X
    Next()
    {
        INC Basic.kwL
        if (Z) { INC Basic.kwH }
        LDA [Basic.kw]
    }

    // Takes the word Find found: emits its token and moves past it. Preserves: C
    take()
    {
        LDA Basic.after
        STA Basic.scan
        LDA Basic.token
        emit();
    }

    // Writes a byte to the tokens. *** TOO LONG ERR if they are more than a record holds (A=1+1+1...
    // is two for a character).
    // Input: A. Preserves: A, X, C
    emit()
    {
        LDY Basic.tokLen
        INY
        if (Z) { Console.TooLongError(); }  // (tokLen is not 0 then: Flow.StoppedAt)
        STY Basic.tokLen
        STA Basic.Line - 1, Y
    }

    // Moves past blanks. Output: X = Basic.scan, A = the character there (Z set at the end). Munts: Y
    Peek()
    {
        loop
        {
            LDX Basic.scan
            LDA Basic.InBuf, X
            CMP #' '
            if (NZ) { break; }
            INC Basic.scan
            if (Z) { break; }               // (never)
        }
        TAY
    }

    // Is the statement over? Output: as Peek, but Z set at a ':' too
    ended()
    {
        Peek();
        if (Z) { return; }
        CMP #':'
    }

    // Number, but one above 32767 is *** >32767 ERR.
    literalNumber()
    {
        Number();
        if (C) { return; }
        Console.Range32Error();
    }

    // Reads the digits at Basic.scan, past blanks between them too. Output: Basic.opA; C clear if it passes 32767. Munts: X, Y
    Number()
    {
        STZ Basic.opAL
        STZ Basic.opAH
        loop
        {
            Digit();
            if (C) { return; }
            TAY                             // the digit, and ten times the number: Y and restH
            STZ Basic.restH
            LDX #10
            loop
            {
                TYA
                CLC
                ADC Basic.opAL
                TAY
                LDA Basic.restH
                ADC Basic.opAH
                STA Basic.restH
                if (MI) { return; }         // (C is clear, and scan at the digit)
                DEX
                if (Z) { break; }
            }
            STA Basic.opAH
            STY Basic.opAL
            INC Basic.scan
        }
    }

    // Is there a digit at Basic.scan, past blanks? Output: as IsDigit
    Digit()
    {
        Peek();
        IsDigit();
    }

    // Input: A. Output: C clear and A = 0-9 for a digit, else C set. Preserves: X, Y
    IsDigit()
    {
        SEC
        SBC #'0'
        CMP #10
    }



    // Input: A. Output: C clear for a digit or 'A'-'Z', else C set and A less 'A'. Preserves: X, Y
    IsAlphaNumeric()
    {
        IsDigit();
        if (NC) { return; }
        SBC #('A' - '0')                    // C is set
        CMP #26
    }
}

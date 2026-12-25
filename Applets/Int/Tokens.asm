unit Tokens
{
    // The tokenizer: turns the typed line (Basic.InBuf) into tokens in the buffer at Basic.tok,
    // checking its syntax as it goes, so a wrong line is refused when it is typed, as Integer
    // BASIC refused it. What may follow each word is the word's codes in Basic.Words.

    // Input:  Basic.InBuf, ending with 0; Basic.lineNo = the number of a line without one (AUTO)
    // Output: the tokens from offset 3 of Basic.tok, ending with EOL; Basic.tokLen; flags' bit 5
    //         and Basic.lineNo when the line starts with a number (0-32767)
    Tokenize()
    {
        LDX #2                              // an error forgets the names this line makes
        loop
        {
            LDA Basic.npL, X
            STA Basic.oldNpL, X
            DEX
            if (MI) { break; }
        }
        SMB2 Basic.flags
        RMB5 Basic.flags
        LDA #3
        STA Basic.tokLen
        STZ Basic.scan
        Peek();
        IsDigit();
        if (NC)
        {
            literalNumber();
            LDA Basic.opAL
            STA Basic.lineNoL
            LDA Basic.opAH
            STA Basic.lineNoH
            SMB5 Basic.flags
        }
        loop
        {
            Peek();
            if (Z) { break; }
            CMP #':'                        // an empty statement is allowed
            if (NZ)
            {
                statement();
                Peek();
                if (Z) { break; }
                CMP #':'
                if (NZ) { Console.SyntaxError(); }
            }
            INC Basic.scan
            LDA # Basic.Token.Colon
            emit();
        }
        LDA # Basic.Token.EOL
        emit();
        RMB2 Basic.flags
    }

    // ---- Statements and their syntax --------------------------------------------------------------

    // One statement: a word and what its codes say, or an assignment.
    statement()
    {
        Peek();
        Find();
        if (C)
        {
            assign();
            return;
        }
        LDA Basic.token
        CMP # Basic.Token.Rem               // an operator or a function is not a statement
        if (NC) { Console.SyntaxError(); }
        CMP # Basic.Token.Not
        if (C)
        {
            CMP # Basic.Token.List
            if (NC) { Console.SyntaxError(); }
        }
        accept();
    }

    // Takes the word found, then what its codes say.
    accept()
    {
        take();
        loop
        {
            Next();
            CMP #' '
            if (C) { return; }              // the next word
            CMP # Basic.Code.Loop
            if (Z)
            {
                loop                        // back to the word's last character
                {
                    LDA Basic.kwL
                    if (Z) { DEC Basic.kwH }
                    DEC Basic.kwL
                    LDA [Basic.kw]
                    if (MI) { break; }
                }
                continue;
            }
            LDX Basic.kwL                   // an element may look for words of its own
            PHX
            LDX Basic.kwH
            PHX
            element();
            PLA
            STA Basic.kwH
            PLA
            STA Basic.kwL
        }
    }

    // Input: A = a code
    element()
    {
        CMP # Basic.Code.Expr
        if (NC) { expect(); return; }
        ASL A
        TAX
        JMP [elements - 2 * Basic.Code.Expr, X]
    }

    const uint[] elements = {
        expression, atEnd, more, numberName, variable, dimVariable, assign, remark, fileName,
        item, separator, stringOperand, operand, then, step, prompt
    };

    // An element that is not there where the statement may end: ends accept.
    quit()
    {
        PLA                                 // the return to accept
        PLA
        PLA                                 // and its place in the codes
        PLA
    }

    atEnd()
    {
        Peek();
        if (NZ)
        {
            CMP #':'
            if (NZ) { return; }
        }
        JMP quit
    }

    more()
    {
        LDA # Basic.Token.Comma
        maybe();
        if (Z) { return; }
        JMP quit
    }

    step()
    {
        LDA # Basic.Token.Step
        maybe();
        if (Z) { return; }
        JMP quit
    }

    // A word that must be there. Input: A = its token
    expect()
    {
        maybe();
        if (NZ) { Console.SyntaxError(); }
    }

    // Takes a word if it is next. Input: A = its token. Output: Z set if it was
    maybe()
    {
        PHA
        Peek();
        Find();
        PLA
        if (NC)
        {
            CMP Basic.token
            if (Z)
            {
                take();
                LDA #0
                return;
            }
        }
        LDA #1
    }

    // THEN line, or THEN statement
    then()
    {
        LDA # Basic.Token.Then
        expect();
        Peek();
        IsDigit();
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
        if (NZ) { Console.SyntaxError(); }
    }

    // DIM's: whatever it is, it must end with its ')'.
    dimVariable()
    {
        variable();
        LDY Basic.tokLen
        DEY
        LDA [Basic.tok], Y
        CMP # Basic.Token.RParen
        if (NZ) { Console.SyntaxError(); }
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
        Peek();
        CMP #';'
        if (Z) { return; }
        CMP #','
        if (Z) { return; }
        CMP #'"'
        if (NZ)
        {
            loop                            // a name with a '$'?
            {
                LDA Basic.InBuf, X
                INX
                IsAlphaNumeric();
                if (C) { break; }
            }
            LDA Basic.InBuf - 1, X
            CMP #'$'
            if (NZ) { expression(); return; }
        }
        stringOperand();
    }

    // PRINT's ';' or ','
    separator()
    {
        LDA # Basic.Token.Semi
        maybe();
        if (Z) { return; }
        LDA # Basic.Token.Comma
        expect();
    }

    // A REM's text: the blank after REM goes, the rest of the line stays, colons too.
    remark()
    {
        LDX Basic.scan
        LDA Basic.InBuf, X
        CMP #' '
        if (Z) { INX }
        LDA Basic.InBuf, X
        if (Z) { STX Basic.scan return; }
        LDA # Basic.Token.Text
        emit();
        loop
        {
            LDA Basic.InBuf, X
            if (Z) { break; }
            ORA #0x80
            emit();
            INX
        }
        STX Basic.scan
    }

    // "text": a quote not closed on the line is a syntax error.
    literal()
    {
        LDX Basic.scan
        LDA # Basic.Token.Quote
        emit();
        loop
        {
            INX
            LDA Basic.InBuf, X
            if (Z) { Console.SyntaxError(); }
            CMP #'"'
            if (Z) { break; }
            ORA #0x80
            emit();
        }
        INX
        STX Basic.scan
    }

    // A file name or path: up to a blank, a colon or the end, or in quotes. One is required.
    // It is kept in lower case, the board's names: what is typed shows in upper case, as on the
    // Apple II, so its case could not be seen. LOAD SIEVE reads sieve.int.
    fileName()
    {
        Peek();
        LDY #' '
        CMP #'"'
        if (Z)
        {
            TAY
            INX
        }
        STY Basic.quote
        LDA # Basic.Token.Text
        emit();
        LDA Basic.InBuf, X
        loop
        {
            if (Z) { break; }
            CMP #':'
            if (Z) { break; }
            CMP Basic.quote
            if (Z) { INX break; }
            PHA
            IsLetter();
            PLA
            if (NC) { ORA #0x20 }           // lower case
            ORA #0x80
            emit();
            INX
            LDA Basic.InBuf, X
        }
        STX Basic.scan
        LDY Basic.tokLen
        DEY
        LDA [Basic.tok], Y
        if (PL) { Console.SyntaxError(); }  // no name
    }

    // ---- Expressions ------------------------------------------------------------------------

    // An expression: operands and operators, checked here, evaluated at run time by Eval. It
    // ends at anything that cannot carry it on.
    expression()
    {
        TSX
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); }
        loop
        {
            operand();
            Peek();
            Find();
            if (C) { return; }
            LDX Basic.token
            CPX #(Basic.Token.Or + 1)
            if (C) { return; }
            LDA Basic.Priorities, X
            if (Z) { return; }
            take();
        }
    }

    // A number, a variable, a comparison of strings, or a word an operand may start with.
    operand()
    {
        Peek();
        CMP #'"'
        if (Z)
        {
            literal();
            comparison();
            return;
        }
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
            return;
        }
        Find();
        if (C)
        {
            variable();
            CMP # Basic.Token.Str
            if (Z) { comparison(); }
            return;
        }
        LDA Basic.token
        CMP # Basic.Token.List
        if (NC)
        {
            CMP # Basic.Token.Not
            if (C) { accept(); return; }
            SBC #(Basic.Token.Plus - 1)     // C is clear: token - Plus
            CMP #2
            if (NC) { accept(); return; }
        }
        Console.SyntaxError();
    }

    // After a string in an expression: = # or <>, then another string.
    comparison()
    {
        Peek();
        Find();
        if (NC)
        {
            LDA Basic.token
            SBC #(Basic.Token.Eq - 1)       // C is clear: token - Eq
            CMP #3
            if (NC)
            {
                take();
                stringOperand();
                return;
            }
        }
        Console.SyntaxError();
    }

    // A string: "text", name$ or name$(i[,j]).
    stringOperand()
    {
        Peek();
        CMP #'"'
        if (Z) { literal(); return; }
        variable();
        CMP # Basic.Token.Str
        if (NZ) { Console.SyntaxError(); }
    }

    // A variable: name (a number), name(i) (an element of an array), name$ or name$(i[,j]) (a
    // string, or part of one). A name is a letter, then letters and digits; AND, MOD, OR, STEP
    // and THEN end it wherever they start.
    // Output: A = 0 (a number), Token.Arr or Token.Str, and the flags for it
    variable()
    {
        Peek();
        STX Basic.nameStart
        IsLetter();
        if (C) { Console.SyntaxError(); }
        loop
        {
            Find();
            if (NC)
            {
                LDA Basic.token
                SBC #(Basic.Token.Mod - 1)  // C is clear: token - Mod
                CMP #5
                if (NC) { break; }
            }
            INC Basic.scan
            LDX Basic.scan
            LDA Basic.InBuf, X
            IsAlphaNumeric();
            if (C) { break; }
        }
        LDX Basic.scan
        CPX Basic.nameStart
        if (Z) { Console.SyntaxError(); }
        LDA Basic.InBuf, X
        LDX #0
        CMP #'$'
        if (Z) { LDX # Basic.Token.Str }
        CMP #'('
        if (Z) { LDX # Basic.Token.Arr }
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
        CMP # Basic.Token.Arr
        if (Z)
        {
            expression();
            LDA # Basic.Token.RParen
            expect();
        }
        else if (C)                         // a string: the '(' must follow its '$'
        {
            LDX Basic.scan
            LDA Basic.InBuf, X
            CMP #'('
            if (Z)
            {
                INC Basic.scan
                LDA # Basic.Token.LParen
                emit();
                expression();
                LDA # Basic.Token.Comma
                maybe();
                if (Z) { expression(); }
                LDA # Basic.Token.RParen
                expect();
            }
        }
        PLA
    }

    // The number of the name in InBuf from Basic.nameStart to Basic.scan, a new one if it is
    // not there: emitted with bit 7 set. The names lie from NP up, the newest first, each with
    // bit 7 set in its last character.
    name()
    {
        LDX Basic.npL
        LDA Basic.npH
        At();
        LDA Basic.names
        loop
        {
            STA Basic.temp
            if (Z) { newName(); break; }
            LDX Basic.nameStart
            match();
            if (Z)
            {
                CPX Basic.scan
                if (Z) { break; }
            }
            LDA Basic.temp
            DEC A
        }
        LDA Basic.temp                      // counted from 1
        ADC #(0x80 - 2)                     // C is set
        emit();
    }

    // Puts the name below the others. Output: Basic.temp = its number, from 1; C set
    newName()
    {
        LDA Basic.names
        if (MI) { Console.MemFullError(); } // 128 already
        Store.Room();
        INC Basic.names
        LDA Basic.names
        STA Basic.temp
        LDX Basic.scan
        LDY #0x80                           // the last character's bit
        loop
        {
            DEX
            LDA Basic.npL
            if (Z) { DEC Basic.npH }
            DEC Basic.npL
            TYA
            ORA Basic.InBuf, X
            STA [Basic.np]
            LDY #0
            CPX Basic.nameStart
            if (Z) { break; }
        }
    }

    // ---- Words and characters -----------------------------------------------------------------

    // Finds the word at Basic.scan. A word that ends with a letter must not run on into a
    // letter or a digit (PRINTX is a name), except MOD, AND, OR, STEP and THEN, and REM, END
    // and LET (REMARK is REM ARK, LETB=4 is LET B=4).
    // Output: C clear: Basic.token, Basic.after = the index after it, Basic.kw = its last
    //         character; C set: there is none
    Find()
    {
        First();
        STZ Basic.token
        loop
        {
            INC Basic.token
            LDA Basic.token
            CMP # Basic.Token.Num
            if (C) { return; }              // past the last word
            LDX Basic.scan
            match();
            if (NZ) { continue; }
            STX Basic.after
            LDA [Basic.kw]
            CMP #('A' | 0x80)
            if (NC) { return; }
            LDA Basic.token
            SBC # Basic.Token.Pow           // C is set
            CMP #(Basic.Token.Let + 1 - Basic.Token.Pow)
            if (NC) { return; }
            LDA Basic.InBuf, X
            IsAlphaNumeric();
            if (C) { break; }
        }
        CLC
    }

    // Compares the next word of the table (or the next name) with InBuf at X.
    // Output: Z set if it is there, X = the index after it; Basic.kw = the word's last character
    match()
    {
        loop
        {
            Next();
            CMP #' '
            if (NC) { continue; }           // the codes of the word before
            EOR Basic.InBuf, X
            if (NZ) { break; }
            INX
        }
        ASL A                               // 0 if only bit 7 differs: the last character
        PHP
        loop
        {
            LDA [Basic.kw]
            if (MI) { break; }
            Next();
        }
        INX
        PLP
    }

    // Basic.kw to before the first word.
    First()
    {
        PHX
        LDX #(Basic.Words % 256)
        LDA #(Basic.Words / 256)
        At();
        PLX
    }

    // Basic.kw = the byte before X (low), A (high).
    At()
    {
        STA Basic.kwH
        TXA
        if (Z) { DEC Basic.kwH }
        DEX
        STX Basic.kwL
    }

    // Moves Basic.kw on. Output: A = the byte there, and its flags. Preserves: X, Y
    Next()
    {
        INC Basic.kwL
        if (Z) { INC Basic.kwH }
        LDA [Basic.kw]
    }

    // Takes the word Find found: emits its token and moves past it.
    take()
    {
        LDA Basic.after
        STA Basic.scan
        LDA Basic.token
        emit();
    }

    // Writes a byte to the tokens: *** TOO LONG ERR past 255 of them.
    // Input: A. Preserves: A, X
    emit()
    {
        LDY Basic.tokLen
        STA [Basic.tok], Y
        INC Basic.tokLen
        if (Z) { Console.TooLongError(); }
    }

    // Moves past blanks. Output: X = Basic.scan, A = the character there (Z set at the end)
    Peek()
    {
        loop
        {
            LDX Basic.scan
            LDA Basic.InBuf, X
            CMP #' '
            if (NZ) { break; }
            INC Basic.scan
        }
        CMP #0
    }

    // Number, but one above 32767 is *** >32767 ERR.
    literalNumber()
    {
        Number();
        if (C) { Console.Range32Error(); }
    }

    // Reads the digits at Basic.scan. Output: Basic.opA; C set if it passes 32767. Munts: X
    Number()
    {
        STZ Basic.opAL
        STZ Basic.opAH
        loop
        {
            LDX Basic.scan
            LDA Basic.InBuf, X
            IsDigit();
            if (C) { CLC return; }
            INC Basic.scan
            STA Basic.restL                 // the digit, and ten times the number
            STZ Basic.restH
            LDX #10
            loop
            {
                CLC
                LDA Basic.restL
                ADC Basic.opAL
                STA Basic.restL
                LDA Basic.restH
                ADC Basic.opAH
                STA Basic.restH
                if (MI) { SEC return; }
                DEX
                if (Z) { break; }
            }
            STA Basic.opAH
            LDA Basic.restL
            STA Basic.opAL
        }
    }

    // Input: A. Output: C clear and A = 0-9 for a digit, else C set. Preserves: X, Y
    IsDigit()
    {
        SEC
        SBC #'0'
        CMP #10
    }

    // Input: A. Output: C clear for 'A'-'Z', else C set. Preserves: X, Y
    IsLetter()
    {
        SEC
        SBC #'A'
        CMP #26
    }

    // Input: A. Output: C clear for a digit or 'A'-'Z', else C set. Preserves: X, Y
    IsAlphaNumeric()
    {
        IsDigit();
        if (NC) { return; }
        SBC #('A' - '0')                    // C is set
        CMP #26
    }
}

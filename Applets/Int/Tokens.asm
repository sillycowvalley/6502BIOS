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
        RMB5 Basic.flags
        LDA #3
        STA Basic.tokLen
        STZ Basic.scan
        Peek();
        IsDigit();
        if (NC)
        {
            literalNumber();
            LDX # Basic.lineNoL
            Store.Set();
            SMB5 Basic.flags
        }
        loop
        {
            ended();                        // an empty statement is allowed
            if (NZ) { statement(); }
            LDA # Basic.Token.Colon
            maybe();
            if (NZ) { break; }
        }
        Peek();
        if (NZ) { Console.SyntaxError(); return; }
        emit();                             // EOL
        LDA Basic.names                     // the line's new names stay
        STA Basic.oldNames
    }

    // ---- Statements and their syntax --------------------------------------------------------------

    // One statement: a word and what its codes say, or an assignment.
    statement()
    {
        Find();
        CMP # Basic.Token.Num               // no word
        if (Z) { assign(); return; }
        CMP # Basic.Token.Goto              // an operator or a function is not a statement
        if (NC) { Console.SyntaxError(); return; }
        accept();
    }

    // Takes the word found, then what its codes say.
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
                CMP # Basic.Code.Loop
                if (Z)
                {
                    loop                    // back to the word's last character
                    {
                        LDA Basic.kwL
                        if (Z) { DEC Basic.kwH }
                        DEC Basic.kwL
                        LDA [Basic.kw]
                        if (MI) { break; }
                    }
                    continue;               // (C is still set)
                }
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
            SEC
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
        ended();
        if (NZ) { return; }
        JMP quit
    }

    more()
    {
        LDA # Basic.Token.Comma
        optional();
    }

    step()
    {
        LDA # Basic.Token.Step
        optional();
    }

    optional()
    {
        maybe();
        if (Z) { return; }
        JMP quit
    }

    // A word that must be there. Input: A = its token
    expect()
    {
        maybe();
        if (Z) { return; }
        Console.SyntaxError();
    }

    // Takes a word if it is next. Input: A = its token. Output: Z set if it was
    maybe()
    {
        PHA
        Find();
        PLA
        CMP Basic.token
        if (NZ) { return; }
        take();
        LDA #0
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
        if (Z) { return; }
        Console.SyntaxError();
    }

    // DIM's: whatever it is, it must end with its ')'.
    dimVariable()
    {
        variable();
        LDY Basic.tokLen
        DEY
        LDA [Basic.tok], Y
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
            CMP #(('$' - 'A') & 0xFF)       // (it is less 'A' now)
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
        if (Z) { return; }
        CMP #' '
        if (Z) { INX }
        STZ Basic.quote
        STZ Basic.stop
        LDA # Basic.Token.Text
        text();
    }

    // "text": a quote not closed on the line is a syntax error. Input: X = Basic.scan
    literal()
    {
        INX
        STA Basic.quote
        STA Basic.stop
        LDA # Basic.Token.Quote
        text();
        if (Z) { Console.SyntaxError(); return; }
        INC Basic.scan
    }

    // A file name or path: up to a blank, a colon or the end, or in quotes. One is required.
    fileName()
    {
        ended();
        if (Z) { Console.SyntaxError(); return; }
        LDY #' '
        CMP #'"'
        if (Z)
        {
            TAY
            INX
        }
        STY Basic.quote
        LDA #':'
        STA Basic.stop
        LDA # Basic.Token.Text
        text();
        CMP #'"'
        if (NZ) { return; }
        INC Basic.scan
    }

    // Emits a token, then the characters from X up to Basic.quote, Basic.stop or the end, with
    // bit 7 set. Input: A = the token. Output: Basic.scan at the character that ended it; A = it
    text()
    {
        emit();
        loop
        {
            LDA Basic.InBuf, X
            if (Z) { break; }
            CMP Basic.quote
            if (Z) { break; }
            CMP Basic.stop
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
        TSX
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); return; }
        loop
        {
            operand();
            Find();
            CMP # Basic.Token.Len
            if (C) { return; }
            TAX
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
        CMP # Basic.Token.Num
        if (Z)                              // no word
        {
            variable();
            CMP # Basic.Token.Str
            if (Z) { comparison(); }
            return;
        }
        CMP # Basic.Token.Goto
        if (NC)
        {
            CMP # Basic.Token.Plus
            if (C) { accept(); return; }
        }
        Console.SyntaxError();
    }

    // After a string in an expression: = # or <>, then another string.
    comparison()
    {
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
        Peek();
        CMP #'"'
        if (Z) { literal(); return; }
        variable();
        CMP # Basic.Token.Str
        if (Z) { return; }
        Console.SyntaxError();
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
        if (C) { Console.SyntaxError(); return; }
        loop
        {
            Find();
            SEC
            SBC # Basic.Token.Step
            CMP #5
            if (NC) { break; }
            INC Basic.scan
            LDX Basic.scan
            LDA Basic.InBuf, X
            IsAlphaNumeric();
            if (C) { break; }
        }
        LDX Basic.scan
        CPX Basic.nameStart
        if (Z) { Console.SyntaxError(); return; }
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
        if (NZ)
        {
            CMP # Basic.Token.Arr
            if (NZ)
            {
                LDA # Basic.Token.LParen
                maybe();
                if (NZ) { PLA return; }
                expression();
                LDA # Basic.Token.Comma
                maybe();
            }
            if (Z) { expression(); }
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
        LDA #0x7F
        STA Basic.temp
        loop
        {
            INC Basic.temp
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

    // Puts the name after the last one, at Basic.kw. *** MEM FULL ERR if there is no room.
    newName()
    {
        INC Basic.names
        if (Z) { JMP Console.MemFullError }
        LDA Basic.kwH
        CMP #(Basic.NamesFull / 256)
        if (C) { JMP Console.MemFullError }
        LDX Basic.nameStart
        loop
        {
            Next();
            LDA Basic.InBuf, X
            INX
            CPX Basic.scan
            if (Z) { break; }
            STA [Basic.kw]
        }
        ORA #0x80
        STA [Basic.kw]
    }

    // ---- Words and characters -----------------------------------------------------------------

    // Finds the word at Basic.scan, past blanks. A word that ends with a letter must not run on
    // into a letter or a digit (PRINTX is a name), except MOD, AND, OR, STEP and THEN, and REM,
    // END and LET (REMARK is REM ARK, LETB=4 is LET B=4).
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
            CMP # Basic.Token.Rem
            if (C) { break; }
            SBC #(Basic.Token.Step - 1)     // C is clear: token - Step ('^' is above the letters)
            CMP #6
            if (NC) { break; }
            LDA Basic.InBuf, X
            IsAlphaNumeric();
            if (C) { break; }
        }
        LDA Basic.token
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
        LDA #((Basic.Words - 1) % 256)
        STA Basic.kwL
        LDA #((Basic.Words - 1) / 256)
        STA Basic.kwH
    }

    // Basic.kw to before the first name.
    FirstName()
    {
        STZ Basic.kwL                       // (Names - 1 is a page)
        LDA #((Basic.Names - 1) / 256)
        STA Basic.kwH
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
        if (NZ) { return; }
        Console.TooLongError();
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

    // Reads the digits at Basic.scan. Output: Basic.opA; C clear if it passes 32767. Munts: X.
    // Preserves: Y
    Number()
    {
        STZ Basic.opAL
        STZ Basic.opAH
        loop
        {
            LDX Basic.scan
            LDA Basic.InBuf, X
            IsDigit();
            if (C) { return; }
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
                if (MI) { return; }         // (C is clear)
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

    // Input: A. Output: C clear for a digit or 'A'-'Z', else C set and A less 'A'. Preserves: X, Y
    IsAlphaNumeric()
    {
        IsDigit();
        if (NC) { return; }
        SBC #('A' - '0')                    // C is set
        CMP #26
    }
}

unit Lexer
{
    // Folio's tokens, read from the text at Pos (a line typed, or a function's source in
    // SrcBuf): TokType (Token), with TokVal for a number or a string and TokKw and NameBuf for a
    // name. A ';' starts a comment to the end of the line. LineNo counts the lines passed.

    enum Token
    {
        EOF    = 0x00,    // the end of the text
        EOL    = 0x0A,    // the end of a line
        Number = 0x80,    // TokVal (a number, or a character in quotes)
        Name   = 0x81,    // NameBuf (zero padded), TokKw
        Str    = 0x82,    // TokVal: its first character, after the opening quote
        Assign = 0x83,    // :=
        AddTo  = 0x84,    // +=
        SubFrom = 0x85,   // -=
        LessEq  = 0x86,   // <=
        MoreEq  = 0x87,   // >=
        NotEq   = 0x88,   // <>
        DotDot  = 0x89,   // ..
        // any other character is a token of its own: ( ) , : + - * / % = < > [ ]
    }

    // The keywords, numbered from 1 in this order (the types first: Type = their number)
    enum Kw
    {
        Byte    = 1,
        Char    = 2,
        Word    = 3,
        Int     = 4,
        Ptr     = 5,
        Def     = 6,
        Var     = 7,
        End     = 8,
        Print   = 9,
        Return  = 10,
        List    = 11,
        Run     = 12,
        Quit    = 13,
        Task    = 14,
        Then    = 15,
        Else    = 16,
        Break   = 17,
        Alloc   = 18,
        Free    = 19,
        And     = 20,
        Or      = 21,
        Not     = 22,
        In      = 23,
        By      = 24,
        Start   = 25,
        Wait    = 26,
        Yield   = 27,
        Key     = 28,
        Pin     = 29,
        Ms      = 30,
        Out     = 31,
        Load    = 32,
        Edit    = 33,
        Declare = 34,
        Forget  = 35,
        If      = 36,         // from here on: blocks that end with "end"
        For     = 37,
        While   = 38,
        Repeat  = 39,
        Forever = 40,
    }

    const string keywords = "byte\0char\0word\0int\0ptr\0def\0var\0end\0print\0return\0list\0run\0quit\0task\0then\0else\0break\0alloc\0free\0and\0or\0not\0in\0by\0start\0wait\0yield\0key\0pin\0ms\0out\0load\0edit\0declare\0forget\0if\0for\0while\0repeat\0forever\0";

    // The next token
    Next()
    {
        LDA TokType
        CMP # Token.EOL
        if (Z) { INC LineNo }
        loop
        {
            LDA [Pos]
            CMP #' '
            if (Z) { incPos(); continue; }
            CMP #0x09
            if (Z) { incPos(); continue; }
            CMP #';'
            if (Z)
            {
                loop
                {
                    incPos();
                    LDA [Pos]
                    if (Z) { break; }
                    CMP #0x0A
                    if (Z) { break; }
                }
                continue;
            }
            break;
        }
        LDX PosL                      // where the token starts (for an error that shows it)
        STX TokStartL
        LDX PosH
        STX TokStartH
        STZ TokKw
        CMP #0
        if (Z)
        {
            STA TokType           // the end: stays there
            return;
        }
        CMP #0x0A
        if (Z)
        {
            STA TokType
            incPos();
            return;
        }
        isDigit();
        if (C) { number(); return; }
        isLetter();
        if (C) { name(); return; }
        CMP #'"'
        if (Z) { str(); return; }
        CMP #0x27                   // '
        if (Z) { character(); return; }
        incPos();
        STA TokType
        LDX #0                      // the two-character tokens: first, second, token
        loop
        {
            LDA pairs, X
            if (Z) { break; }
            CMP TokType
            if (Z)
            {
                LDA pairs + 1, X
                CMP [Pos]
                if (Z)
                {
                    LDA pairs + 2, X
                    STA TokType
                    incPos();
                    break;
                }
            }
            INX
            INX
            INX
        }
    }

    const byte[] pairs = { ':', '=', Token.Assign, '+', '=', Token.AddTo, '-', '=', Token.SubFrom,
                           '<', '=', Token.LessEq, '<', '>', Token.NotEq, '>', '=', Token.MoreEq,
                           '.', '.', Token.DotDot, 0 };

    incPos()
    {
        INC PosL
        if (Z) { INC PosH }
    }

    // C set if A is '0'-'9'. Preserves A.
    isDigit()
    {
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (C) { CLC return; }
        SEC
    }

    // C set if A is a letter. Preserves A.
    isLetter()
    {
        PHA
        ORA #0x20
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC)
            {
                PLA
                SEC
                return;
            }
        }
        PLA
        CLC
    }

    // A decimal number, or hexadecimal after "0x"
    number()
    {
        STZ TokValL
        STZ TokValH
        LDA # Token.Number
        STA TokType
        LDY #1
        LDA [Pos], Y
        CMP #'x'
        if (Z)
        {
            LDA [Pos]
            CMP #'0'
        }
        if (Z)
        {
            incPos();
            incPos();
            loop
            {
                LDA [Pos]
                isDigit();
                if (C)
                {
                    SEC
                    SBC #'0'
                }
                else
                {
                    ORA #0x20
                    CMP #'a'
                    if (NC) { break; }
                    CMP #('f' + 1)
                    if (C) { break; }
                    SEC
                    SBC #('a' - 10)
                }
                LDX #4
                loop
                {
                    ASL TokValL
                    ROL TokValH
                    DEX
                    if (Z) { break; }
                }
                ORA TokValL
                STA TokValL
                incPos();
            }
            return;
        }
        loop
        {
            LDA [Pos]
            isDigit();
            if (NC) { break; }
            SEC
            SBC #'0'
            PHA
            ASL TokValL               // x 2
            ROL TokValH
            LDA TokValL
            STA Tmp
            LDA TokValH
            STA Tmp2
            ASL TokValL               // x 8
            ROL TokValH
            ASL TokValL
            ROL TokValH
            CLC                       // x 10
            LDA TokValL
            ADC Tmp
            STA TokValL
            LDA TokValH
            ADC Tmp2
            STA TokValH
            PLA
            CLC
            ADC TokValL
            STA TokValL
            if (C) { INC TokValH }
            incPos();
        }
    }

    // A name: up to 15 letters, digits and '_' (a letter first), into NameBuf; TokKw
    name()
    {
        LDX #15
        loop
        {
            STZ NameBuf, X
            DEX
            if (MI) { break; }
        }
        LDA # Token.Name
        STA TokType
        LDX #0
        loop
        {
            LDA [Pos]
            CMP #'_'
            if (NZ)
            {
                isDigit();
                if (NC)
                {
                    isLetter();
                    if (NC) { break; }
                }
            }
            CPX #15
            if (C)
            {
                LDA #(MsgNameLong % 256)
                LDY #(MsgNameLong / 256)
                ErrorName();
            }
            STA NameBuf, X
            INX
            incPos();
        }
        // which keyword (TokKw counts them from 1; 0: none): only those with its first letter
        STZ TokKw
        LDA NameBuf
        SEC
        SBC #'a'
        CMP #26
        if (C) { return; }            // not a lower-case letter: no keyword starts so
        TAX
        LDA kwFirst, X
        loop
        {
            if (Z) { STZ TokKw return; }   // none left
            STA TokKw
            TAX
            LDA kwAt, X
            TAX
            LDY #0
            loop
            {
                LDA keywords, X
                CMP NameBuf, Y
                if (NZ) { break; }
                CMP #0
                if (Z) { return; }    // the same, to the end
                INX
                INY
            }
            LDX TokKw
            LDA kwNext, X
        }
    }

    // Each keyword by its first letter (Folio.setUp, once): kwFirst[letter] is the first one
    // (its Kw, 0: none), kwNext[Kw] the next with the same letter, kwAt[Kw] where it starts in
    // keywords. So a name is compared only with the keywords that start as it does.
    const byte[] kwFirst = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] kwNext  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] kwAt    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    Keywords()
    {
        LDX #0                        // where the keyword starts
        LDY #1                        // its Kw
        loop
        {
            LDA keywords, X
            if (Z) { break; }
            TXA
            STA kwAt, Y
            LDA keywords, X
            SEC
            SBC #'a'
            PHX
            TAX
            LDA kwFirst, X            // put in front of its letter's list
            STA kwNext, Y
            TYA
            STA kwFirst, X
            PLX
            loop                      // past its 0
            {
                INX
                LDA keywords - 1, X
                if (Z) { break; }
            }
            INY
        }
    }

    // A string: TokVal is its first character; Pos goes past the closing quote
    str()
    {
        incPos();
        LDA PosL
        STA TokValL
        LDA PosH
        STA TokValH
        LDA # Token.Str
        STA TokType
        loop
        {
            LDA [Pos]
            if (Z) { ErrorSyntax(); }
            CMP #0x0A
            if (Z) { ErrorSyntax(); }
            incPos();
            CMP #'"'
            if (Z) { break; }
            CMP #0x5C                 // backslash: the next character is its own
            if (Z)
            {
                LDA [Pos]
                if (Z) { ErrorSyntax(); }
                CMP #0x0A
                if (Z) { ErrorSyntax(); }
                incPos();
            }
        }
    }

    // 'c' (or an escape, '\n'): a number
    character()
    {
        incPos();
        LDA [Pos]
        CMP #0x5C
        if (Z)
        {
            incPos();
            LDA [Pos]
            Escape();
        }
        STA TokValL
        STZ TokValH
        LDA # Token.Number
        STA TokType
        incPos();
        LDA [Pos]
        CMP #0x27
        if (NZ) { ErrorSyntax(); }
        incPos();
    }

    // The character an escape stands for: \n, \t, \0, else the character itself
    Escape()
    {
        CMP #'n'
        if (Z) { LDA #0x0A return; }
        CMP #'t'
        if (Z) { LDA #0x09 return; }
        CMP #'0'
        if (Z) { LDA #0 }
    }

    // Prints keyword A (1, 2 ...)
    PrintKeyword()
    {
        TAY
        LDX #0
        loop
        {
            DEY
            if (Z) { break; }
            loop
            {
                LDA keywords, X
                INX
                CMP #0
                if (Z) { break; }
            }
        }
        loop
        {
            LDA keywords, X
            if (Z) { break; }
            PHX
            Print.Char();
            PLX
            INX
        }
    }

    // A name that is not a keyword, else a syntax error
    NameToken()
    {
        LDA TokType
        CMP # Token.Name
        if (NZ) { ErrorSyntax(); }
        LDA TokKw
        if (NZ) { ErrorSyntax(); }
    }

    // A type (byte, char, word, int, ptr): A = its Kw, then the next token. Else a syntax error.
    TypeToken()
    {
        LDA TokType
        CMP # Token.Name
        if (NZ) { ErrorSyntax(); }
        LDA TokKw
        if (Z) { ErrorSyntax(); }
        CMP #(Kw.Ptr + 1)
        if (C) { ErrorSyntax(); }
        PHA
        Next();
        PLA
    }

    // Token A, else a syntax error; then the next token
    Expect()
    {
        CMP TokType
        if (NZ) { ErrorSyntax(); }
        Next();
    }

    // The end of the line, else a syntax error (the token stays)
    ExpectEOL()
    {
        LDA TokType
        CMP # Token.EOL
        if (Z) { return; }
        CMP # Token.EOF
        if (NZ) { ErrorSyntax(); }
    }
}

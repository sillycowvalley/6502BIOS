unit Scanner
{
    // pas's scanner (Applets/Pascal/Docs/Pas.md): the tokens of the source, which is in memory
    // whole (pas loads it before it opens its output: the BIOS has one file open at a time) and
    // ends with a 0 byte. A ^Z (0x1A) ends it too, as Turbo Pascal's editor wrote one. Comments
    // are { } and (* *), and do not nest; a comment that starts with $ (a directive) is skipped.
    // Case does not matter in a name: names and keywords are kept in upper case.

    friend Symbols, Gen, Expr, Parse, Pas, Loops, Desig, Types, Fail;

    const byte scanSlots = 0x90;
    const byte sPos      = scanSlots+0;   // the next character
    const byte sPosL     = scanSlots+0;
    const byte sPosH     = scanSlots+1;
    const byte sLine     = scanSlots+2;   // its line
    const byte sLineL    = scanSlots+2;
    const byte sLineH    = scanSlots+3;
    const byte Tok       = scanSlots+4;   // the token: Tokens below
    const byte TokNum    = scanSlots+5;   // a number's value (4 bytes, signed)
    const byte TokNum0   = scanSlots+5;
    const byte TokNum1   = scanSlots+6;
    const byte TokNum2   = scanSlots+7;
    const byte TokNum3   = scanSlots+8;
    const byte IdLen     = scanSlots+9;   // a name's length (in IdBuf, upper case, 0 after it)
    const byte StrLen    = scanSlots+10;  // a string's length (in StrBuf)
    const byte tokStart  = scanSlots+11;  // where the token's scan began (for Mark and Back)
    const byte tokStartL = scanSlots+11;
    const byte tokStartH = scanSlots+12;
    const byte tokLine   = scanSlots+13;
    const byte tokLineL  = scanSlots+13;
    const byte tokLineH  = scanSlots+14;
    const byte sTemp     = scanSlots+15;

    const byte maxName   = 31;

    // the tokens
    const byte tEof      = 0;
    const byte tIdent    = 1;
    const byte tNumber   = 2;
    const byte tString   = 3;             // a string or a character: StrLen characters in StrBuf
    const byte tSemi     = 4;
    const byte tColon    = 5;
    const byte tComma    = 6;
    const byte tDot      = 7;
    const byte tDotDot   = 8;
    const byte tLParen   = 9;
    const byte tRParen   = 10;
    const byte tLBrack   = 11;
    const byte tRBrack   = 12;
    const byte tAssign   = 13;
    const byte tEq       = 14;            // tEq .. tGe: the relations, in this order
    const byte tNe       = 15;
    const byte tLt       = 16;
    const byte tLe       = 17;
    const byte tGt       = 18;
    const byte tGe       = 19;
    const byte tPlus     = 20;
    const byte tMinus    = 21;
    const byte tStar     = 22;
    const byte tSlash    = 23;
    const byte tCaret    = 24;
    // the keywords: kFirst + their place in keywords
    const byte kFirst    = 32;
    const byte kAnd      = 32;
    const byte kArray    = 33;
    const byte kBegin    = 34;
    const byte kCase     = 35;
    const byte kConst    = 36;
    const byte kDiv      = 37;
    const byte kDo       = 38;
    const byte kDownto   = 39;
    const byte kElse     = 40;
    const byte kEnd      = 41;
    const byte kFile     = 42;
    const byte kFor      = 43;
    const byte kForward  = 44;
    const byte kFunction = 45;
    const byte kGoto     = 46;
    const byte kIf       = 47;
    const byte kIn       = 48;
    const byte kLabel    = 49;
    const byte kMod      = 50;
    const byte kNil      = 51;
    const byte kNot      = 52;
    const byte kOf       = 53;
    const byte kOr       = 54;
    const byte kPacked   = 55;
    const byte kProcedure = 56;
    const byte kProgram  = 57;
    const byte kRecord   = 58;
    const byte kRepeat   = 59;
    const byte kSet      = 60;
    const byte kShl      = 61;
    const byte kShr      = 62;
    const byte kString   = 63;
    const byte kThen     = 64;
    const byte kTo       = 65;
    const byte kType     = 66;
    const byte kUntil    = 67;
    const byte kVar      = 68;
    const byte kWhile    = 69;
    const byte kWith     = 70;
    const byte kXor      = 71;

    const string keywords = "AND\0ARRAY\0BEGIN\0CASE\0CONST\0DIV\0DO\0DOWNTO\0ELSE\0END\0FILE\0FOR\0FORWARD\0FUNCTION\0GOTO\0IF\0IN\0LABEL\0MOD\0NIL\0NOT\0OF\0OR\0PACKED\0PROCEDURE\0PROGRAM\0RECORD\0REPEAT\0SET\0SHL\0SHR\0STRING\0THEN\0TO\0TYPE\0UNTIL\0VAR\0WHILE\0WITH\0XOR\0\0";

    // the one-character tokens
    const string singles  = ";,()[]=+-*/^";
    const byte[] singleTok = { tSemi, tComma, tLParen, tRParen, tLBrack, tRBrack, tEq, tPlus, tMinus, tStar, tSlash, tCaret };

    // A = the character at sPos (0 at the end; a ^Z reads as 0), Z set if it is 0
    peek()
    {
        LDA [sPos]
        CMP #0x1A
        if (Z) { LDA #0 return; }
        CMP #0
    }

    // A = the character after sPos's
    peek2()
    {
        LDY #1
        LDA [sPos], Y
    }

    // sPos moves on one character. Munts: nothing but the flags
    advance()
    {
        INC sPosL
        if (Z) { INC sPosH }
    }

    // A new line: sLine + 1
    newLine()
    {
        INC sLineL
        if (Z) { INC sLineH }
    }

    // Moves past spaces, line ends and comments.
    skip()
    {
        loop
        {
            peek();
            if (Z) { return; }
            CMP #0x0A
            if (Z) { newLine(); advance(); continue; }
            CMP #'!'
            if (NC) { advance(); continue; }                    // a space, tab, CR or control
            CMP #'{'
            if (Z)
            {
                advance();
                peek();
                CMP #'$'
                if (Z) { directive(); }
                loop
                {
                    peek();
                    if (Z) { Fail.ErrorComment(); }
                    CMP #0x0A
                    if (Z) { newLine(); advance(); continue; }
                    CMP #'}'
                    if (Z) { break; }
                    advance();
                }
                advance();
                continue;
            }
            CMP #'('
            if (NZ) { return; }
            peek2();
            CMP #'*'
            if (NZ) { return; }
            advance();
            loop
            {
                advance();
                peek();
                if (Z) { Fail.ErrorComment(); }
                CMP #0x0A
                if (Z) { newLine(); continue; }
                CMP #'*'
                if (Z)
                {
                    peek2();
                    CMP #')'
                    if (Z) { break; }
                }
            }
            advance();
            advance();
        }
    }

    // At a comment's $: {$S+} makes the code small (Gen.small: frames and words through
    // calls to PFrame), {$S-} fast again (the default); {$I-} keeps I/O errors for IOResult
    // (Gen.ioOff), {$I+} stops on them again (the default). Others are ignored
    directive()
    {
        advance();
        peek();
        AND #0xDF
        CMP #'S'
        if (Z) { LDX #0 }
        else
        {
            CMP #'I'
            if (NZ) { return; }
            LDX #1
        }
        STX sTemp                           // 0: S, 1: I
        advance();
        peek();
        LDY #1                              // 1 for +, 0 for -
        CMP #'-'
        if (Z) { LDY #0 }
        else
        {
            CMP #'+'
            if (NZ) { return; }
        }
        LDA sTemp
        if (Z) { STY Gen.small return; }
        TYA
        EOR #1
        STA Gen.ioOff
    }

    const byte markPos   = 0xA8;          // Mark's place (2 bytes) and line (2 bytes)
    const byte markLine  = 0xAA;

    // Keeps where the current token began, for Back: Mark and Back let a parser look ahead
    // and come back (one at a time).
    Mark()
    {
        LDA tokStartL
        STA markPos
        LDA tokStartH
        STA markPos+1
        LDA tokLineL
        STA markLine
        LDA tokLineH
        STA markLine+1
    }

    // Back to the token Mark kept: scans it again.
    Back()
    {
        LDA markPos
        STA sPosL
        LDA markPos+1
        STA sPosH
        LDA markLine
        STA sLineL
        LDA markLine+1
        STA sLineH
        Next();
    }

    // The next token: Tok, and TokNum, IdBuf (IdLen) or StrBuf (StrLen) for its value.
    Next()
    {
        LDA sPosL
        STA tokStartL
        LDA sPosH
        STA tokStartH
        LDA sLineL
        STA tokLineL
        LDA sLineH
        STA tokLineH
        skip();
        peek();
        if (Z)
        {
            LDA #tEof
            STA Tok
            return;
        }
        CMP #'_'
        if (Z) { name(); return; }
        Char.IsAlpha();
        if (C) { name(); return; }
        CMP #'$'
        if (Z) { hexNumber(); return; }
        Char.IsDigit();
        if (C) { number(); return; }
        CMP #0x27                       // '
        if (Z) { text(); return; }
        CMP #'#'
        if (Z) { text(); return; }
        CMP #':'
        if (Z)
        {
            advance();
            LDX #tColon
            peek();
            CMP #'='
            if (Z) { advance(); LDX #tAssign }
            STX Tok
            return;
        }
        CMP #'.'
        if (Z)
        {
            advance();
            LDX #tDot
            peek();
            CMP #'.'
            if (Z) { advance(); LDX #tDotDot }
            STX Tok
            return;
        }
        CMP #'<'
        if (Z)
        {
            advance();
            LDX #tLt
            peek();
            CMP #'='
            if (Z) { advance(); LDX #tLe }
            CMP #'>'
            if (Z) { advance(); LDX #tNe }
            STX Tok
            return;
        }
        CMP #'>'
        if (Z)
        {
            advance();
            LDX #tGt
            peek();
            CMP #'='
            if (Z) { advance(); LDX #tGe }
            STX Tok
            return;
        }
        LDX #0
        loop
        {
            LDA singles, X
            if (Z) { Fail.ErrorChar(); }
            CMP [sPos]
            if (Z) { break; }
            INX
        }
        advance();
        LDA singleTok, X
        STA Tok
    }

    // A name or a keyword, in upper case (the first maxName characters kept)
    name()
    {
        LDY #0
        loop
        {
            peek();
            CMP #'_'
            if (NZ)
            {
                Char.IsAlphaNumeric();
                if (NC) { break; }
                Char.ToUpper();
            }
            CPY #maxName
            if (NC)
            {
                STA Fail.IdBuf, Y
                INY
            }
            advance();
        }
        LDA #0
        STA Fail.IdBuf, Y
        STY IdLen
        // a keyword?
        LDX #0
        LDA #kFirst
        STA sTemp
        loop
        {
            LDA keywords, X
            if (Z)
            {
                LDA #tIdent
                STA Tok
                return;
            }
            LDY #0
            loop
            {
                LDA keywords, X
                CMP Fail.IdBuf, Y
                if (NZ) { break; }
                CMP #0
                if (Z)
                {
                    LDA sTemp
                    CMP #kPacked
                    if (Z) { Next(); return; }      // packed is read and not used
                    STA Tok
                    return;
                }
                INX
                INY
            }
            loop
            {
                LDA keywords, X
                INX
                CMP #0
                if (Z) { break; }
            }
            INC sTemp
        }
    }

    // TokNum = 0
    clearNum()
    {
        STZ TokNum0
        STZ TokNum1
        STZ TokNum2
        STZ TokNum3
    }

    // TokNum = TokNum * 2
    double()
    {
        ASL TokNum0
        ROL TokNum1
        ROL TokNum2
        ROL TokNum3
    }

    // A decimal number (a real is not taken yet)
    number()
    {
        clearNum();
        loop
        {
            peek();
            Char.IsDigit();
            if (NC) { break; }
            SEC
            SBC #'0'
            PHA
            // TokNum = TokNum * 10 + digit
            double();
            LDA TokNum3
            PHA
            LDA TokNum2
            PHA
            LDA TokNum1
            PHA
            LDA TokNum0
            PHA
            double();
            double();
            CLC
            PLA
            ADC TokNum0
            STA TokNum0
            PLA
            ADC TokNum1
            STA TokNum1
            PLA
            ADC TokNum2
            STA TokNum2
            PLA
            ADC TokNum3
            STA TokNum3
            PLA
            CLC
            ADC TokNum0
            STA TokNum0
            if (C)
            {
                INC TokNum1
                if (Z)
                {
                    INC TokNum2
                    if (Z) { INC TokNum3 }
                }
            }
            advance();
        }
        peek();
        CMP #'.'
        if (Z)
        {
            peek2();
            Char.IsDigit();
            if (C) { Fail.ErrorReal(); }
        }
        CMP #'E'
        if (Z) { Fail.ErrorReal(); }
        CMP #'e'
        if (Z) { Fail.ErrorReal(); }
        LDA #tNumber
        STA Tok
    }

    // A hexadecimal number: $1F
    hexNumber()
    {
        advance();
        clearNum();
        loop
        {
            peek();
            Char.IsHex();
            if (NC) { break; }
            Char.ToUpper();
            CMP #'A'
            if (C) { SBC #7 }
            AND #0x0F
            PHA
            double();
            double();
            double();
            double();
            PLA
            ORA TokNum0
            STA TokNum0
            advance();
        }
        LDA #tNumber
        STA Tok
    }

    // A string: 'text' with '' for a quote, and #n characters, one after another
    // ('abc'#13#10'def'). A string of one character is a char.
    text()
    {
        STZ StrLen
        loop
        {
            peek();
            CMP #'#'
            if (Z)
            {
                advance();
                peek();
                CMP #'$'
                if (Z) { hexNumber(); }
                else
                {
                    Char.IsDigit();
                    if (NC) { Fail.ErrorChar(); }
                    number();
                }
                LDA TokNum0
                addChar();
                continue;
            }
            CMP #0x27
            if (NZ) { break; }
            loop
            {
                advance();
                peek();
                if (Z) { Fail.ErrorString(); }
                CMP #0x0A
                if (Z) { Fail.ErrorString(); }
                CMP #0x27
                if (Z)
                {
                    advance();
                    peek();
                    CMP #0x27
                    if (NZ) { break; }          // the closing quote
                }
                addChar();                      // a character, or '' for a quote
            }
        }
        LDA #tString
        STA Tok
    }

    // StrBuf gets the character A
    addChar()
    {
        LDY StrLen
        STA Fail.StrBuf, Y
        INY
        if (Z) { Fail.ErrorString(); }           // more than 255
        STY StrLen
    }
}

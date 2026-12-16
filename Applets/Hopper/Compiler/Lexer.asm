unit Lexer
{
    // hc's scanner (Docs/Hopper.md section 4): a Hopper source file, in memory whole and ending
    // with a 0 byte, into the token stream Tokens describes. It follows the IDE's Lexer
    // (src/Hopper6502.Hopper/Compiler/Lexer.cs) rule for rule: // and /* */ comments (the latter
    // nest, and skip strings), the preprocessor (#define, #ifdef, #ifndef, #if with defined(), !,
    // && and ||, #else, #endif, #error), numbers (decimal, 0x, 0b, and float literals), character
    // and string literals with their escapes, names and Keywords, and the symbols.
    //
    // A float literal is made by FloatLiteral, exactly as the IDE makes it (up to 19 significant
    // digits; any other is refused on the board).

    friend HC;

    const byte lexSlots   = 0x60;            // 0x60-0x6F
    const uint pos        = lexSlots+0;      // the next character
    const byte posL       = lexSlots+0;
    const byte posH       = lexSlots+1;
    const uint out        = lexSlots+2;      // where the next token goes
    const byte outL       = lexSlots+2;
    const byte outH       = lexSlots+3;
    const byte limitL     = lexSlots+4;      // the stream's room ends here
    const byte limitH     = lexSlots+5;
    const byte LineL      = lexSlots+6;      // the line pos is on
    const byte LineH      = lexSlots+7;
    const byte lastL      = lexSlots+8;      // the line of the last token written
    const byte lastH      = lexSlots+9;
    const byte tokL       = lexSlots+10;     // the line the token being read starts on
    const byte tokH       = lexSlots+11;
    const byte lineStart  = lexSlots+12;     // not 0 while only spaces precede pos on its line
    const byte savedSP    = lexSlots+13;
    const byte t0         = lexSlots+14;
    const byte t1         = lexSlots+15;
    // more, in hc's room
    const byte depth      = 0x80;            // the #if levels open
    const byte expSign    = 0x82;
    const byte expValue   = 0x83;
    const byte quote      = 0x84;            // the literal's quote, for Escaped
    const byte point      = 0x85;            // not 0: a float

    // each #if level: bit 0 active, bit 1 its #else seen, bit 2 a branch taken
    const byte[] levels = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte maxLevels = 16;

    // the symbols #define named: each its length, then its letters; a 0 after the last
    const byte[] defines = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte definesSize = 128;

    // why Lex failed: the message, and its line in Line
    const byte ErrorL = 0x86;
    const byte ErrorH = 0x87;

    const string errComment   = "a comment is not closed";
    const string errDirective = "unknown directive";
    const string errDefine    = "a directive takes one symbol";
    const string errIfLevels  = "#if nested too deep";
    const string errElse      = "#else without #if";
    const string errElse2     = "a second #else";
    const string errEndif     = "#endif without #if";
    const string errNoEndif   = "#if without #endif";
    const string errIf        = "#if takes defined(...), !, && and ||";
    const string errError     = "#error";
    const string errDefines   = "too many #defines";
    const string errChar      = "unexpected character";
    const string errCharLit   = "a character literal holds one character";
    const string errString    = "a string is not closed on its line";
    const string errLong      = "a string longer than 255 characters";
    const string errEscape    = "unknown escape";
    const string errHex2      = "\\x takes two hex digits";
    const string errHex       = "0x needs hex digits";
    const string errBinary    = "0b needs binary digits";
    const string errRunsInto  = "a number runs into a name";
    const string errBig       = "a literal above 4,294,967,295";
    const string errFloat     = "a float literal the board's compiler cannot make (more than 19 digits, or out of range)";
    const string errName      = "a name longer than 63 letters";
    const string errNames     = "out of room for names";
    const string errRoom      = "out of memory for tokens";

    // Before the first file: no #defines.
    // The keywords by first letter (Tokens.Keywords is in alphabetical order): for 'a' + i, where
    // its first keyword is and its number (0xFF: none starts with that letter)
    const byte[] kwAtL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] kwAtH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] kwNum = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    Init()
    {
        STZ defines
        // the keywords' index
        LDX #25
        LDA #0xFF
        loop
        {
            STA kwNum, X
            DEX
            if (MI) { break; }
        }
        LDA #(Tokens.Keywords % 256)
        STA ZP.STRL
        LDA #(Tokens.Keywords / 256)
        STA ZP.STRH
        LDY #0                      // the keyword's number
        STZ kwStop                  // (the last first letter, less 'a')
        loop
        {
            LDA [ZP.STR]
            if (Z) { break; }
            PHY
            LDY #1
            LDA [ZP.STR], Y         // its first letter
            PLY
            SEC
            SBC #'a'
            CMP kwStop
            if (NC) { break; }      // before the last one's: the run has ended
            STA kwStop
            TAX
            LDA kwNum, X
            CMP #0xFF
            if (Z)                  // the letter's first
            {
                TYA
                STA kwNum, X
                LDA ZP.STRL
                STA kwAtL, X
                LDA ZP.STRH
                STA kwAtH, X
            }
            LDA [ZP.STR]
            SEC
            ADC ZP.STRL
            STA ZP.STRL
            if (C) { INC ZP.STRH }
            INY
        }
        LDA ZP.STRL                 // the rest (or the end)
        STA kwRestL
        LDA ZP.STRH
        STA kwRestH
        STY kwRestNum
    }

    // The file at pos (0 at its end) into tokens at out, to before limit. C set and out after the
    // end token; C clear with Error and Line set.
    Lex()
    {
        TSX
        STX savedSP
        LDA #1
        STA LineL
        STA lastL
        STZ LineH
        STZ lastH
        STA lineStart
        STZ depth
        loop
        {
            next();
            if (NC) { break; }      // the end
        }
        LDA depth
        if (NZ)
        {
            LDA #(errNoEndif % 256)
            LDY #(errNoEndif / 256)
            fail();
        }
        LDA LineL
        STA tokL
        LDA LineH
        STA tokH
        room();
        LDA #Tokens.TEnd
        emit();
        SEC
    }

    // An error: the message at A (low), Y (high); back to Lex's caller with C clear.
    fail()
    {
        STA ErrorL
        STY ErrorH
        LDX savedSP
        TXS
        CLC
    }

    // A, Y: the message; Line: the token's line
    failHere()
    {
        PHA
        LDA tokL
        STA LineL
        LDA tokH
        STA LineH
        PLA
        fail();
    }

    // the byte at pos, and the one after it
    peek() inline
    {
        LDA [pos]
    }
    peek1()
    {
        LDY #1
        LDA [pos], Y
    }
    advance()
    {
        INC posL
        if (Z) { INC posH }
    }

    // A at out, which moves on; room is checked by room()
    emit()
    {
        STA [out]
        INC outL
        if (Z) { INC outH }
    }

    // room for a token (260 bytes) before limit, and the line marks it needs
    room()
    {
        CLC
        LDA outL
        ADC #4
        TAX
        LDA outH
        ADC #1
        CMP limitH
        if (Z) { CPX limitL }
        if (C)
        {
            LDA #(errRoom % 256)
            LDY #(errRoom / 256)
            failHere();
        }
        // the line marks: tok - last, 255 at a time
        loop
        {
            LDA tokH
            CMP lastH
            if (Z)
            {
                LDA tokL
                CMP lastL
                if (Z) { break; }
                SEC
                SBC lastL
                PHA
                LDA #Tokens.TLine
                emit();
                PLA
                emit();
                LDA tokL
                STA lastL
                break;
            }
            // more than 255 lines (or a page) apart: 255 at a time
            SEC
            LDA tokL
            SBC lastL
            TAX
            LDA tokH
            SBC lastH
            if (Z)
            {
                TXA
                PHA
                LDA #Tokens.TLine
                emit();
                PLA
                emit();
                LDA tokL
                STA lastL
                LDA tokH
                STA lastH
                break;
            }
            LDA #Tokens.TLine
            emit();
            LDA #255
            emit();
            CLC
            LDA lastL
            ADC #255
            STA lastL
            if (C) { INC lastH }
        }
    }

    newLine()
    {
        INC LineL
        if (Z) { INC LineH }
        LDA #1
        STA lineStart
    }

    // Reads the next token and writes it. C clear at the end of the file.
    next()
    {
        loop
        {
            skipSpace();
            peek();
            if (Z) { CLC return; }
            CMP #'#'
            if (Z)
            {
                LDA lineStart
                if (NZ)
                {
                    directive();
                    continue;
                }
            }
            active();
            if (NC)
            {
                skipLine();
                continue;
            }
            STZ lineStart
            LDA LineL
            STA tokL
            LDA LineH
            STA tokH
            room();
            read();
            SEC
            return;
        }
    }

    // C set when every #if level is active
    active()
    {
        LDX depth
        loop
        {
            CPX #0
            if (Z) { SEC return; }
            DEX
            LDA levels, X
            AND #1
            if (Z) { CLC return; }
        }
    }

    skipSpace()
    {
        loop
        {
            peek();
            switch (A)
            {
                case 0x0A:
                {
                    advance();
                    newLine();
                    continue;
                }
                case ' ':
                case 0x09:
                case 0x0D:
                {
                    advance();
                    continue;
                }
                case '/':
                {
                    peek1();
                    CMP #'/'
                    if (Z) { skipLine(); continue; }
                    CMP #'*'
                    if (Z) { blockComment(); continue; }
                    return;
                }
                default:
                {
                    return;
                }
            }
        }
    }

    // to the line's end (its '\n' left for skipSpace)
    skipLine()
    {
        loop
        {
            peek();
            if (Z) { return; }
            CMP #0x0A
            if (Z) { return; }
            advance();
        }
    }

    blockComment()
    {
        LDA LineL
        STA tokL
        LDA LineH
        STA tokH
        STZ t0                      // depth
        loop
        {
            peek();
            if (Z)
            {
                LDA #(errComment % 256)
                LDY #(errComment / 256)
                failHere();
            }
            CMP #'/'
            if (Z)
            {
                peek1();
                CMP #'*'
                if (Z)
                {
                    INC t0
                    advance();
                    advance();
                    continue;
                }
                advance();
                continue;
            }
            CMP #'*'
            if (Z)
            {
                peek1();
                CMP #'/'
                if (Z)
                {
                    advance();
                    advance();
                    DEC t0
                    if (Z) { STZ lineStart return; }
                    continue;
                }
                advance();
                continue;
            }
            CMP #'"'
            if (Z)
            {
                advance();
                loop
                {
                    peek();
                    if (Z) { break; }
                    CMP #'"'
                    if (Z) { break; }
                    CMP #'\\'
                    if (Z) { advance(); peek(); if (Z) { break; } }
                    CMP #0x0A
                    if (Z) { newLine(); }
                    advance();
                }
                peek();
                if (NZ) { advance(); }
                continue;
            }
            CMP #0x0A
            if (Z)
            {
                advance();
                newLine();
                continue;
            }
            advance();
        }
    }

    // ---- the preprocessor ----

    // pos at the '#' that starts a line
    directive()
    {
        LDA LineL
        STA tokL
        LDA LineH
        STA tokH
        advance();
        // the word after '#' into Names.Buffer
        word();
        LDA Names.Length
        CMP #6
        if (Z)
        {
            LDX #(wDefine % 256)
            LDY #(wDefine / 256)
            isWord();
            if (C) { doDefine(); return; }
            LDX #(wIfndef % 256)
            LDY #(wIfndef / 256)
            isWord();
            if (C) { LDA #0 doIfdef(); return; }
        }
        LDA Names.Length
        CMP #5
        if (Z)
        {
            LDX #(wIfdef % 256)
            LDY #(wIfdef / 256)
            isWord();
            if (C) { LDA #1 doIfdef(); return; }
            LDX #(wEndif % 256)
            LDY #(wEndif / 256)
            isWord();
            if (C) { doEndif(); return; }
            LDX #(wError % 256)
            LDY #(wError / 256)
            isWord();
            if (C) { doError(); return; }
        }
        LDA Names.Length
        CMP #4
        if (Z)
        {
            LDX #(wElse % 256)
            LDY #(wElse / 256)
            isWord();
            if (C) { doElse(); return; }
        }
        LDA Names.Length
        CMP #2
        if (Z)
        {
            LDX #(wIf % 256)
            LDY #(wIf / 256)
            isWord();
            if (C) { doIf(); return; }
        }
        LDA #(errDirective % 256)
        LDY #(errDirective / 256)
        failHere();
    }

    const string wDefine = "define";
    const string wIfndef = "ifndef";
    const string wIfdef  = "ifdef";
    const string wEndif  = "endif";
    const string wError  = "error";
    const string wElse   = "else";
    const string wIf     = "if";

    // C set if Names.Buffer (Names.Length letters) is the string at X (low), Y (high)
    isWord()
    {
        STX ZP.STRL
        STY ZP.STRH
        LDY #0
        loop
        {
            CPY Names.Length
            if (Z)
            {
                LDA [ZP.STR], Y
                if (Z) { SEC return; }
                CLC
                return;
            }
            LDA [ZP.STR], Y
            CMP Names.Buffer, Y
            if (NZ) { CLC return; }
            INY
        }
    }

    // letters, digits and '_' at pos into Names.Buffer (Names.Length of them)
    word()
    {
        LDX #0
        loop
        {
            peek();
            isNameChar();
            if (NC) { break; }
            CPX #Names.MaxLength
            if (C)
            {
                LDA #(errName % 256)
                LDY #(errName / 256)
                failHere();
            }
            peek();
            STA Names.Buffer, X
            INX
            advance();
        }
        STX Names.Length
    }

    // spaces and tabs at pos
    skipBlanks()
    {
        loop
        {
            peek();
            CMP #' '
            if (Z) { advance(); continue; }
            CMP #0x09
            if (Z) { advance(); continue; }
            CMP #0x0D
            if (Z) { advance(); continue; }
            break;
        }
    }

    // after a directive's argument: nothing but blanks and a // comment to the line's end
    endOfDirective()
    {
        skipBlanks();
        peek();
        if (Z) { return; }
        CMP #0x0A
        if (Z) { return; }
        CMP #'/'
        if (Z)
        {
            peek1();
            CMP #'/'
            if (Z) { skipLine(); return; }
        }
        LDA #(errDefine % 256)
        LDY #(errDefine / 256)
        failHere();
    }

    // the one symbol a directive takes, into Names.Buffer
    argument()
    {
        skipBlanks();
        word();
        LDA Names.Length
        if (Z)
        {
            LDA #(errDefine % 256)
            LDY #(errDefine / 256)
            failHere();
        }
        endOfDirective();
    }

    doDefine()
    {
        active();
        if (NC) { skipLine(); return; }
        argument();
        isDefined();
        if (C) { return; }
        // add it after the last
        LDX #0
        loop
        {
            LDA defines, X
            if (Z) { break; }
            SEC                     // X += length + 1
            ADC #0
            STA t0
            TXA
            CLC
            ADC t0
            TAX
        }
        // room: length + 2 bytes from X
        TXA
        CLC
        ADC Names.Length
        CLC
        ADC #2
        if (C)
        {
            LDA #(errDefines % 256)
            LDY #(errDefines / 256)
            failHere();
        }
        CMP #definesSize
        if (C)
        {
            LDA #(errDefines % 256)
            LDY #(errDefines / 256)
            failHere();
        }
        LDA Names.Length
        STA defines, X
        INX
        LDY #0
        loop
        {
            CPY Names.Length
            if (Z) { break; }
            LDA Names.Buffer, Y
            STA defines, X
            INX
            INY
        }
        STZ defines, X
    }

    // C set if the symbol in Names.Buffer is defined
    isDefined()
    {
        LDX #0
        loop
        {
            LDA defines, X
            if (Z) { CLC return; }
            STA t0
            CMP Names.Length
            if (Z)
            {
                STX t1
                INX
                LDY #0
                loop
                {
                    CPY Names.Length
                    if (Z) { SEC return; }
                    LDA defines, X
                    CMP Names.Buffer, Y
                    if (NZ) { break; }
                    INX
                    INY
                }
                LDX t1
            }
            TXA
            SEC
            ADC t0
            TAX
        }
    }

    // A = 1 for #ifdef, 0 for #ifndef
    doIfdef()
    {
        PHA
        argument();
        isDefined();
        PLA
        if (C)
        {
            // defined: #ifdef true, #ifndef false
        }
        else
        {
            EOR #1
        }
        push();
    }

    // a level, active when A is 1 (and a branch taken then)
    push()
    {
        LDX depth
        CPX #maxLevels
        if (C)
        {
            LDA #(errIfLevels % 256)
            LDY #(errIfLevels / 256)
            failHere();
        }
        AND #1
        if (NZ) { ORA #4 }
        STA levels, X
        INC depth
    }

    doElse()
    {
        skipLine();
        LDX depth
        if (Z)
        {
            LDA #(errElse % 256)
            LDY #(errElse / 256)
            failHere();
        }
        DEX
        LDA levels, X
        AND #2
        if (NZ)
        {
            LDA #(errElse2 % 256)
            LDY #(errElse2 / 256)
            failHere();
        }
        LDA levels, X
        AND #4                      // a branch taken: this one is not
        if (Z) { LDA #7 } else { LDA #6 }
        STA levels, X
    }

    doEndif()
    {
        skipLine();
        LDA depth
        if (Z)
        {
            LDA #(errEndif % 256)
            LDY #(errEndif / 256)
            failHere();
        }
        DEC depth
    }

    doError()
    {
        active();
        if (NC) { skipLine(); return; }
        LDA #(errError % 256)
        LDY #(errError / 256)
        failHere();
    }

    // #if: defined(A), !, && and || (spaces anywhere), to the line's end or a // comment
    doIf()
    {
        condOr();
        PHA
        skipBlanks();
        peek();
        if (NZ)
        {
            CMP #0x0A
            if (NZ)
            {
                CMP #'/'
                if (NZ) { ifError(); }
                peek1();
                CMP #'/'
                if (NZ) { ifError(); }
                skipLine();
            }
        }
        PLA
        push();
    }

    ifError()
    {
        LDA #(errIf % 256)
        LDY #(errIf / 256)
        failHere();
    }

    // A = 1 or 0
    condOr()
    {
        condAnd();
        loop
        {
            PHA
            skipBlanks();
            peek();
            CMP #'|'
            if (NZ) { PLA return; }
            peek1();
            CMP #'|'
            if (NZ) { PLA return; }
            advance();
            advance();
            condAnd();
            STA t0
            PLA
            ORA t0
        }
    }

    condAnd()
    {
        condUnary();
        loop
        {
            PHA
            skipBlanks();
            peek();
            CMP #'&'
            if (NZ) { PLA return; }
            peek1();
            CMP #'&'
            if (NZ) { PLA return; }
            advance();
            advance();
            condUnary();
            STA t0
            PLA
            AND t0
        }
    }

    condUnary()
    {
        skipBlanks();
        peek();
        CMP #'!'
        if (Z)
        {
            advance();
            condUnary();
            EOR #1
            return;
        }
        CMP #'('
        if (Z)
        {
            advance();
            condOr();
            PHA
            skipBlanks();
            peek();
            CMP #')'
            if (NZ) { ifError(); }
            advance();
            PLA
            return;
        }
        word();
        LDX #(wDefined % 256)
        LDY #(wDefined / 256)
        isWord();
        if (NC) { ifError(); }
        skipBlanks();
        peek();
        CMP #'('
        if (NZ) { ifError(); }
        advance();
        skipBlanks();
        word();
        skipBlanks();
        peek();
        CMP #')'
        if (NZ) { ifError(); }
        advance();
        isDefined();
        LDA #0
        ROL A                       // C into A
    }

    const string wDefined = "defined";

    // ---- the tokens ----

    // C set for A-Z, a-z
    isLetter()
    {
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (NC) { SEC return; }
        CMP #'a'
        if (NC) { return; }
        CMP #('z' + 1)
        if (NC) { SEC return; }
        CLC
    }

    // C set for 0-9
    isDigit()
    {
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC return; }
        CLC
    }

    // C set for a letter, a digit or '_'
    isNameChar()
    {
        CMP #'_'
        if (Z) { SEC return; }
        PHA
        isLetter();
        PLA
        if (C) { return; }
        isDigit();
    }

    // A = the hex digit's value, C set; C clear if it is not one
    hexValue()
    {
        PHA
        isDigit();
        PLA
        if (C) { SEC SBC #'0' SEC return; }
        ORA #0x20                   // lower case
        CMP #'a'
        if (NC) { return; }
        CMP #('f' + 1)
        if (C) { CLC return; }
        SEC
        SBC #('a' - 10)
        SEC
    }

    read()
    {
        peek();
        PHA
        isLetter();
        PLA
        if (C) { name(); return; }
        CMP #'_'
        if (Z)
        {
            peek1();
            isNameChar();
            if (NC)
            {
                // "_" alone is a name
                LDA #'_'
                STA Names.Buffer
                LDA #1
                STA Names.Length
                advance();
                nameToken();
                return;
            }
            LDA #'_'
        }
        PHA
        isDigit();
        PLA
        if (C) { number(); return; }
        CMP #0x27                   // '
        if (Z) { character(); return; }
        CMP #'"'
        if (Z) { string(); return; }
        symbol();
    }

    name()
    {
        word();
        // a keyword? those of the sorted run that start with its first letter (from the index),
        // then the few added after the run
        LDA Names.Buffer
        SEC
        SBC #'a'
        CMP #26
        if (NC)
        {
            TAY
            LDX kwNum, Y
            CPX #0xFF
            if (NZ)
            {
                LDA kwAtL, Y
                STA ZP.STRL
                LDA kwAtH, Y
                STA ZP.STRH
                LDA #1
                STA kwStop
                keyword();
                if (C) { return; }
            }
        }
        LDA kwRestL
        STA ZP.STRL
        LDA kwRestH
        STA ZP.STRH
        LDX kwRestNum
        STZ kwStop
        keyword();
        if (C) { return; }
        nameToken();
    }

    const byte[] kwStop    = { 0 };     // 1: stop at the first keyword with another first letter
    const byte[] kwRestL   = { 0 };     // the keywords after the sorted run, and the first's number
    const byte[] kwRestH   = { 0 };
    const byte[] kwRestNum = { 0 };

    // The name in Names.Buffer against the keywords from STR on (X the first's number): C set
    // when it is one (its token made), C clear when not
    keyword()
    {
        loop
        {
            LDA [ZP.STR]
            if (Z) { CLC return; }  // the end
            LDA kwStop
            if (NZ)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP Names.Buffer
                if (NZ) { CLC return; } // past the letter's keywords
            }
            LDA [ZP.STR]
            CMP Names.Length
            if (Z)
            {
                LDY #0
                loop
                {
                    CPY Names.Length
                    if (Z)
                    {
                        TXA
                        CLC
                        ADC #Tokens.TKeyword
                        emit();
                        SEC
                        return;
                    }
                    INY
                    LDA [ZP.STR], Y
                    DEY
                    CMP Names.Buffer, Y
                    if (NZ) { break; }
                    INY
                }
            }
            // the next keyword: length + 1 on
            LDA [ZP.STR]
            SEC
            ADC ZP.STRL
            STA ZP.STRL
            if (C) { INC ZP.STRH }
            INX
        }
    }

    // the name in Names.Buffer as a token
    nameToken()
    {
        Names.Find();
        if (NC)
        {
            LDA #(errNames % 256)
            LDY #(errNames / 256)
            failHere();
        }
        LDA #Tokens.TName
        emit();
        LDA ZP.ACCL
        emit();
        LDA ZP.ACCH
        emit();
    }

    symbol()
    {
        // two characters?
        LDX #0
        loop
        {
            LDA Tokens.Symbols2, X
            if (Z) { break; }
            CMP [pos]
            if (Z)
            {
                LDA Tokens.Symbols2+1, X
                STA t0
                peek1();
                CMP t0
                if (Z)
                {
                    advance();
                    advance();
                    TXA
                    LSR A
                    CLC
                    ADC #Tokens.TSymbol
                    emit();
                    return;
                }
            }
            INX
            INX
        }
        LDX #0
        loop
        {
            LDA Tokens.Symbols1, X
            if (Z) { break; }
            CMP [pos]
            if (Z)
            {
                advance();
                TXA
                CLC
                ADC #(Tokens.TSymbol + Tokens.SymbolCount2)
                emit();
                return;
            }
            INX
        }
        LDA #(errChar % 256)
        LDY #(errChar / 256)
        failHere();
    }

    // one character of a literal at pos, its escape made: A. quote holds the literal's quote.
    escaped()
    {
        peek();
        advance();
        CMP #'\\'
        if (NZ) { return; }
        peek();
        advance();
        switch (A)
        {
            case '\\': { LDA #'\\' return; }
            case 'n':  { LDA #0x0A return; }
            case 't':  { LDA #0x09 return; }
            case 'r':  { LDA #0x0D return; }
            case 'f':  { LDA #0x0C return; }
            case 'b':  { LDA #0x08 return; }
            case 'e':  { LDA #0x1B return; }
            case 'x':
            {
                peek();
                hexValue();
                if (NC) { hex2Error(); }
                ASL A
                ASL A
                ASL A
                ASL A
                STA t1
                advance();
                peek();
                hexValue();
                if (NC) { hex2Error(); }
                ORA t1
                PHA
                advance();
                PLA
                return;
            }
        }
        CMP quote
        if (Z) { return; }
        LDA #(errEscape % 256)
        LDY #(errEscape / 256)
        failHere();
    }

    hex2Error()
    {
        LDA #(errHex2 % 256)
        LDY #(errHex2 / 256)
        failHere();
    }

    character()
    {
        advance();
        LDA #0x27
        STA quote
        escaped();
        PHA
        peek();
        CMP #0x27
        if (NZ)
        {
            LDA #(errCharLit % 256)
            LDY #(errCharLit / 256)
            failHere();
        }
        advance();
        LDA #Tokens.TChar
        emit();
        PLA
        emit();
    }

    string()
    {
        advance();
        LDA #'"'
        STA quote
        LDA #Tokens.TString
        emit();
        // the length goes here, at out
        LDA outL
        STA ZP.IDXL
        LDA outH
        STA ZP.IDXH
        LDA #0
        emit();
        STZ t0                      // the length
        loop
        {
            peek();
            if (Z) { stringError(); }
            CMP #0x0A
            if (Z) { stringError(); }
            CMP #'"'
            if (Z) { advance(); break; }
            LDA t0
            CMP #255
            if (Z)
            {
                LDA #(errLong % 256)
                LDY #(errLong / 256)
                failHere();
            }
            escaped();
            emit();
            INC t0
        }
        LDA t0
        STA [ZP.IDX]
    }

    stringError()
    {
        LDA #(errString % 256)
        LDY #(errString / 256)
        failHere();
    }

    // ---- numbers ----

    // NEXT = 0
    clearNext()
    {
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }

    // NEXT = NEXT * 2 + C; C set when it overflows 32 bits
    shiftNext()
    {
        ROL ZP.NEXT0
        ROL ZP.NEXT1
        ROL ZP.NEXT2
        ROL ZP.NEXT3
    }

    bigError()
    {
        LDA #(errBig % 256)
        LDY #(errBig / 256)
        failHere();
    }

    // NEXT = NEXT * 10 + A (0-9); C set if it overflows 32 bits
    times10Plus()
    {
        STA t1
        // TOP = NEXT
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA ZP.NEXT2
        STA ZP.TOP2
        LDA ZP.NEXT3
        STA ZP.TOP3
        CLC
        shiftNext();                // * 2
        if (C) { return; }
        CLC
        shiftNext();                // * 4
        if (C) { return; }
        CLC
        LDA ZP.NEXT0
        ADC ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.NEXT1
        ADC ZP.TOP1
        STA ZP.NEXT1
        LDA ZP.NEXT2
        ADC ZP.TOP2
        STA ZP.NEXT2
        LDA ZP.NEXT3
        ADC ZP.TOP3
        STA ZP.NEXT3                // * 5
        if (C) { return; }
        CLC
        shiftNext();                // * 10
        if (C) { return; }
        CLC
        LDA ZP.NEXT0
        ADC t1
        STA ZP.NEXT0
        LDA ZP.NEXT1
        ADC #0
        STA ZP.NEXT1
        LDA ZP.NEXT2
        ADC #0
        STA ZP.NEXT2
        LDA ZP.NEXT3
        ADC #0
        STA ZP.NEXT3
    }

    number()
    {
        clearNext();
        peek();
        CMP #'0'
        if (Z)
        {
            peek1();
            CMP #'x'
            if (Z)
            {
                advance();
                advance();
                STZ t0              // digits seen
                loop
                {
                    peek();
                    hexValue();
                    if (NC) { break; }
                    STA t1
                    LDX #4
                    loop
                    {
                        CLC
                        shiftNext();
                        if (C) { bigError(); }
                        DEX
                        if (Z) { break; }
                    }
                    LDA ZP.NEXT0
                    ORA t1
                    STA ZP.NEXT0
                    INC t0
                    advance();
                }
                LDA t0
                if (Z)
                {
                    LDA #(errHex % 256)
                    LDY #(errHex / 256)
                    failHere();
                }
                integerToken();
                return;
            }
            CMP #'b'
            if (Z)
            {
                advance();
                advance();
                STZ t0
                loop
                {
                    peek();
                    CMP #'0'
                    if (Z) { CLC }
                    else
                    {
                        CMP #'1'
                        if (NZ) { break; }
                        SEC
                    }
                    shiftNext();
                    if (C) { bigError(); }
                    INC t0
                    advance();
                }
                LDA t0
                if (Z)
                {
                    LDA #(errBinary % 256)
                    LDY #(errBinary / 256)
                    failHere();
                }
                integerToken();
                return;
            }
        }
        // decimal, perhaps a float: the digits into NEXT (an integer) and FloatLiteral (a float)
        STZ point
        STZ t0                      // not 0 once the digits are too many for an integer
        FloatLiteral.Clear();
        loop
        {
            peek();
            isDigit();
            if (NC) { break; }
            CLC
            decimalDigit();
            advance();
        }
        peek();
        CMP #'.'
        if (Z)
        {
            peek1();
            isDigit();
            if (C)
            {
                INC point
                advance();
                loop
                {
                    peek();
                    isDigit();
                    if (NC) { break; }
                    SEC
                    decimalDigit();
                    advance();
                }
            }
        }
        // an exponent?
        STZ expSign
        STZ expValue
        peek();
        ORA #0x20
        CMP #'e'
        if (Z)
        {
            peek1();
            isDigit();
            if (C)
            {
                advance();
                exponent();
            }
            else
            {
                peek1();
                CMP #'+'
                if (Z) { exponentSign(); }
                else
                {
                    CMP #'-'
                    if (Z) { INC expSign exponentSign(); }
                }
            }
        }
        runsInto();
        LDA point
        if (NZ) { floatToken(); return; }
        LDA t0
        if (NZ) { bigError(); }
        integerToken();
    }

    // pos at 'e', a sign after it: a digit after the sign makes it an exponent
    exponentSign()
    {
        LDY #2
        LDA [pos], Y
        isDigit();
        if (NC) { STZ expSign return; }
        advance();
        advance();
        exponent();
    }

    // the exponent's digits at pos (its sign in expSign); a float from here
    exponent()
    {
        INC point
        loop
        {
            peek();
            isDigit();
            if (NC) { break; }
            SEC
            SBC #'0'
            STA t1
            LDA expValue
            CMP #25                 // 25 or more: the float is refused anyway
            if (C) { LDA #255 STA expValue advance(); continue; }
            ASL A
            ASL A
            ADC expValue            // * 5
            ASL A                   // * 10
            ADC t1
            STA expValue
            advance();
        }
    }

    // one decimal digit (A, as a character; C set after the point) into FloatLiteral, and into
    // NEXT (t0 set once it overflows 32 bits)
    decimalDigit()
    {
        PHP
        SEC
        SBC #'0'
        PLP
        PHA
        FloatLiteral.Digit();
        PLA
        LDX t0
        if (NZ) { return; }         // already too big for an integer
        times10Plus();
        if (C) { INC t0 }
    }

    // a letter, a digit or '_' right after a number is an error
    runsInto()
    {
        peek();
        isNameChar();
        if (C)
        {
            LDA #(errRunsInto % 256)
            LDY #(errRunsInto / 256)
            failHere();
        }
    }

    integerToken()
    {
        runsInto();
        LDA #Tokens.TInteger
        emitNext();
    }

    // the token A, then NEXT's 4 bytes
    emitNext()
    {
        emit();
        LDA ZP.NEXT0
        emit();
        LDA ZP.NEXT1
        emit();
        LDA ZP.NEXT2
        emit();
        LDA ZP.NEXT3
        emit();
    }

    // the float: FloatLiteral's digits with the exponent
    floatToken()
    {
        LDA expValue
        LDX expSign
        FloatLiteral.Make();
        if (NC)
        {
            LDA #(errFloat % 256)
            LDY #(errFloat / 256)
            failHere();
        }
        LDA #Tokens.TFloat
        emitNext();
    }
}

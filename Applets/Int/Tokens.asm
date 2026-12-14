unit Tokens
{
    // The tokenizer: turns the typed line (Basic.inBuf) into a line record in Basic.tokBuf,
    // checking its syntax as it goes, so a wrong line is refused when it is typed, as Integer
    // BASIC refused it. Keywords are found in either case; everything is kept in upper case
    // except a file name, which keeps its case (names on the disk are case-sensitive).

    const byte kwAt     = 0x90;     // offset of the keyword table entry being tried
    const byte kwToken  = 0x91;
    const byte kwLen    = 0x92;     // its length, and Basic.KeywordWhole
    const byte kwCount  = 0x93;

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
        peek();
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
            peek();
            if (Z) { break; }
            statement();
            skipSpaces();
            peek();
            if (Z) { break; }
            CMP #':'
            if (NZ) { Console.SyntaxError(); }
            INC Basic.scan
            LDA # Basic.Token.Colon
            emit();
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

    // One statement: its keyword, then what that keyword takes.
    statement()
    {
        matchKeyword();
        if (NC) { Console.SyntaxError(); }
        LDA Basic.kwEnd
        STA Basic.scan
        LDA kwToken
        emit();
        LDA kwToken
        switch (A)
        {
            case Basic.Token.Rem:
            {
                rest();
            }
            case Basic.Token.Save:
            case Basic.Token.Load:
            {
                fileName();
            }
        }
    }

    // A REM's text: the rest of the line, colons too.
    rest()
    {
        skipSpaces();
        loop
        {
            peek();
            if (Z) { break; }
            INC Basic.scan
            ORA #0x80
            emit();
        }
    }

    // A file name or path, as typed: up to a blank, a colon or the end. One is required.
    fileName()
    {
        skipSpaces();
        STZ Basic.temp
        loop
        {
            LDY Basic.scan
            CPY Basic.inLen
            if (C) { break; }
            LDA [Basic.inBuf], Y
            CMP #' '
            if (Z) { break; }
            CMP #':'
            if (Z) { break; }
            INC Basic.scan
            ORA #0x80
            emit();
            INC Basic.temp
        }
        LDA Basic.temp
        if (Z) { Console.SyntaxError(); }
    }

    // Finds the keyword at Basic.scan.
    // Output: C set: kwToken, and Basic.kwEnd = the index after it; C clear: none
    matchKeyword()
    {
        STZ kwAt
        loop
        {
            LDX kwAt
            LDA Basic.Keywords, X
            if (Z) { CLC return; }
            STA kwToken
            LDA Basic.Keywords + 1, X
            STA kwLen
            AND #0x7F
            STA kwCount
            INX
            INX
            LDY Basic.scan
            loop
            {
                CPY Basic.inLen
                if (C) { break; }           // the line ends first
                LDA [Basic.inBuf], Y
                Console.ToUpper();
                CMP Basic.Keywords, X
                if (NZ) { break; }
                INX
                INY
                DEC kwCount
                if (Z) { break; }
            }
            LDA kwCount
            if (Z)
            {
                LDA kwLen
                if (PL)                     // a prefix is enough
                {
                    STY Basic.kwEnd
                    SEC
                    return;
                }
                CPY Basic.inLen             // a whole word: not followed by a letter or digit
                if (C)
                {
                    STY Basic.kwEnd
                    SEC
                    return;
                }
                LDA [Basic.inBuf], Y
                Console.ToUpper();
                isAlphaNumeric();
                if (NC)
                {
                    STY Basic.kwEnd
                    SEC
                    return;
                }
            }
            LDA kwLen                       // the next entry
            AND #0x7F
            CLC
            ADC #2
            ADC kwAt
            STA kwAt
        }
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

    skipSpaces()
    {
        loop
        {
            peek();
            CMP #' '
            if (NZ) { break; }
            INC Basic.scan
        }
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

    // Input: A (upper case). Output: C set for 'A'-'Z' or '0'-'9'. Preserves: A, X, Y
    isAlphaNumeric()
    {
        isDigit();
        if (C) { return; }
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (C) { CLC return; }
        SEC
    }
}

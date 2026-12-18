unit Lexer
{
    friend Tokens, Tree;
      
    uses "../System/Definitions"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Char"
    uses "../System/Float"
    
    uses "Errors"
    uses "Tokens"
    
    // Lexer zero page allocation
    const byte lexSlots = 0x70;
    
    const byte currentLine   = lexSlots+0;  // Line number for errors
    const byte currentLineL  = lexSlots+0;
    const byte currentLineH  = lexSlots+1;
    
    const byte currentChar   = lexSlots+2;  // Current character
    const byte peekChar      = lexSlots+3;  // Lookahead character
    
    const byte TokenBuffer   = lexSlots+4;  // Pointer to token string buffer
    const byte TokenBufferL  = lexSlots+4;
    const byte TokenBufferH  = lexSlots+5;
    
    const byte tokenLength   = lexSlots+6;  // Current token length
    const byte TokenType     = lexSlots+7;  // Current token type
    
    const byte TokenValue    = lexSlots+8;  // Token value (for numbers)
    const byte TokenValueL   = lexSlots+8;
    const byte TokenValueH   = lexSlots+9;
    
    // File reading state
    const byte bufferIndexL  = lexSlots+10; // Index into current FileDataBuffer
    const byte bufferIndexH  = lexSlots+11;
    
    const byte keywordEntry  = lexSlots+12; // Tokens.CheckKeywords' place in its table
    const byte tokenLineL    = lexSlots+13; // the line the current token starts on (for errors:
    const byte tokenLineH    = lexSlots+14; // currentLine is past a newline the lexer has looked at)
    const byte fracDigits    = keywordEntry;  // scanFraction's digits after the '.' (not while a keyword is checked)
    
    const byte maxTokenLength = 64;
    const byte[] refills      = { 0, 0 };  // the chunks read (Tree.flushAndRead reads them again)
    
    // Initialize lexer
    Initialize()
    {
        // Allocate token buffer
        LDA #maxTokenLength
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            Errors.OutOfMemory();
            CLC
            return;
        }
        
        LDA ZP.IDXL
        STA TokenBufferL
        LDA ZP.IDXH
        STA TokenBufferH
        
        // Initialize state
        LDA #1
        STA currentLineL
        STZ currentLineH
        STA tokenLineL
        STZ tokenLineH
        
        STZ tokenLength
        STZ TokenType
        
        // Prime the pump - get first chunk
        STZ refills
        STZ refills+1
        refillBuffer();
        if (NC) 
        { 
            CLC
            return; 
        }
        
        STZ peekChar
        STZ currentChar
        
        // Get first two characters
        advance();
        advance();
        
        SEC
    }
    
    // Get current line number for error reporting
    GetLineNumber() // -> ACC: the current token's line
    {
        LDA tokenLineL
        STA ZP.ACCL
        LDA tokenLineH
        STA ZP.ACCH
    }
    
    // Refill buffer from file. A token can end anywhere, so the BIOS call must not change
    // what the parser holds: IDX, IDY, ACC, STR and TEMP (a parameter's type) are kept.
    refillBuffer()
    {
        LDA ZP.TEMP
        PHA
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA ZP.STRL
        PHA
        LDA ZP.STRH
        PHA
        // Save IDY before File call
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        // Save IDX before File call
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        
        File.NextStream();
        
        // Restore IDX after File call
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        // Restore IDY after File call
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        PLA
        STA ZP.TEMP
        
        if (NC)
        {
            CLC
            return;
        }
        INC refills
        if (Z) { INC refills+1 }
        
        STZ bufferIndexL
        STZ bufferIndexH
        
        SEC
    }
    
    PeekChar()
    {
        LDA peekChar
    }
    CurrentChar()
    {
        LDA currentChar
    }
    
    // Get next character
    advance()
    {
        // Move peek to current
        LDA peekChar
        STA currentChar
        
        // Check for newline
        CMP # Char.EOL
        if (Z)
        {
            INC currentLineL
            if (Z)
            {
                INC currentLineH
            }
        }
        
        LDA bufferIndexH
        CMP File.TransferLengthH
        if (Z)
        {
            LDA bufferIndexL
            CMP File.TransferLengthL
            if (Z)  // Need more data
            {
                refillBuffer();
                if (NC)
                {
                    STZ peekChar  // EOF
                    return;
                }
            }
        }
        
        // Get character from buffer
        
        PHY
        LDY bufferIndexL // 0..255
        LDA File.FileDataBuffer, Y
        STA peekChar
        PLY
        
        INC bufferIndexL
        if (Z) { INC bufferIndexH }
    }
    
    // Skip whitespace and comments
    skipWhitespace()
    {
        loop
        {
            LDA currentChar
            
            CMP #' '
            if (Z) { advance(); continue; }
            
            CMP # Char.Tab
            if (Z) { advance(); continue; }
            
            CMP # Char.EOL
            if (Z) { advance(); continue; }
            
            CMP # Char.CR
            if (Z) { advance(); continue; }
            
            // Check for // comment
            CMP #'/'
            if (Z)
            {
                LDA peekChar
                CMP #'/'
                if (Z)
                {
                    // Skip to end of line
                    loop
                    {
                        advance();
                        LDA currentChar
                        if (Z) { SEC break; }  // EOF
                        CMP # Char.EOL
                        if (Z) { SEC break; }
                    }
                    continue;
                }
            }
            
            LDA currentChar 
            
            // Check for /* comment
            CMP #'/'
            if (Z)
            {
                LDA peekChar
                CMP #'*'
                if (Z)
                {
                    advance();  // Skip *
                    advance();  // Move to next
                    
                    // Skip until */
                    loop
                    {
                        LDA currentChar
                        if (Z) // EOF without */
                        { 
                            LDA #Error.UnterminatedComment
                            Errors.ShowLine();
                            CLC
                            return; 
                        }
                        
                        CMP #'*'
                        if (Z)
                        {
                            LDA peekChar
                            CMP #'/'
                            if (Z)
                            {
                                advance();  // Skip /
                                advance();  // Move past comment
                                SEC
                                break;
                            }
                        }
                        advance();
                    } // loop
                    continue;
                }
            }
            SEC
            break;  // Not whitespace
        } // loop
    }
    
    // Collect identifier or keyword
    scanIdentifier()
    {
        PHY
        STZ tokenLength
        
        loop
        {
            LDA currentChar
            Char.IsAlphaNumeric();
            if (NC)
            {
                LDA currentChar
                CMP #'_'
                if (NZ) { SEC break; }  // End of identifier
            }
            
            // Add to token buffer
            LDY tokenLength
            CPY #(maxTokenLength-1)
            if (Z)
            {
                LDA #Error.TokenTooLong
                Errors.ShowLine();
                CLC
                break;
            }
            
            LDA currentChar
            STA [TokenBuffer], Y
            INC tokenLength
            
            advance();
        } // loop
        if (C)
        {
            // Null terminate
            LDY tokenLength
            LDA #0
            STA [TokenBuffer], Y
        }
        if (C)
        {
            // Check for keywords
            PHX
            Tokens.CheckKeywords();
            PLX
        }
        PLY
    }
    
    // Helper to store the 32-bit value and set token type
    storeLongValue()
    {
        // Store the 32-bit value in TokenBuffer (first 4 bytes)
        LDY #0
        LDA ZP.NEXT0
        STA [TokenBuffer], Y
        INY
        LDA ZP.NEXT1
        STA [TokenBuffer], Y
        INY
        LDA ZP.NEXT2
        STA [TokenBuffer], Y
        INY
        LDA ZP.NEXT3
        STA [TokenBuffer], Y
        INY
        LDA #0
        STA [TokenBuffer], Y
        
        LDA #Token.IntegerLiteral
        STA TokenType
        SEC
    }
    
    // NEXT = NEXT * 2 (32 bits, wraps)
    shiftNEXT()
    {
        ASL ZP.NEXT0
        ROL ZP.NEXT1
        ROL ZP.NEXT2
        ROL ZP.NEXT3
    }
    
    // NEXT = NEXT + A (32 bits, wraps)
    addDigit()
    {
        CLC
        ADC ZP.NEXT0
        STA ZP.NEXT0
        if (C)
        {
            INC ZP.NEXT1
            if (Z)
            {
                INC ZP.NEXT2
                if (Z)
                {
                    INC ZP.NEXT3
                }
            }
        }
    }
    
    // Helper to scan hex digits and build value
    scanHexValue()
    {
        // NEXT already initialized to 0
        
        loop
        {
            LDA currentChar
            Char.IsHex();
            if (NC) { break; }  // Not a hex digit
            
            // NEXT = NEXT * 16 (shift left 4 bits)
            shiftNEXT();
            shiftNEXT();
            shiftNEXT();
            shiftNEXT();
            
            // Convert hex digit to value and add
            LDA currentChar
            CMP #'A'
            if (C)  // >= 'A'
            {
                CMP #'a'
                if (C)  // >= 'a' (lowercase)
                {
                    SEC
                    SBC #'a'-10
                }
                else  // uppercase A-F
                {
                    SEC
                    SBC #'A'-10
                }
            }
            else  // 0-9
            {
                SEC
                SBC #'0'
            }
            
            addDigit();  // NEXT = NEXT + digit_value
            
            advance();
        }
        
        storeLongValue();
    }
    
    // Scan number
    scanNumber()
    {
        // Initialize 32-bit accumulator in NEXT
        LDA # 0
        LDX # ZP.NEXT
        Shared.LoadByte();
        
        // Check for hex prefix
        LDA currentChar
        CMP #'0'
        if (Z)
        {
            advance();
            LDA currentChar
            CMP #'x'
            if (Z)
            {
                advance();  // Skip 'x'
                scanHexValue();
                return;
            }
            CMP #'X'
            if (Z)
            {
                advance();  // Skip 'X'
                scanHexValue();
                return;
            }
            
            // Not hex, just a number starting with 0
            // We already consumed the '0', so add it to accumulator
            // NEXT is already 0, so nothing to add
            // Continue scanning for more digits
        }
        
        loop
        {
            LDA currentChar
            Char.IsDigit();
            if (NC) { break; }
            
            // NEXT = NEXT * 10: NEXT * 2 + NEXT * 8
            shiftNEXT();
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            LDA ZP.NEXT2
            STA ZP.TOP2
            LDA ZP.NEXT3
            STA ZP.TOP3
            shiftNEXT();
            shiftNEXT();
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
            STA ZP.NEXT3
            
            // Add current digit to NEXT
            LDA currentChar
            SEC
            SBC #'0'
            addDigit();  // NEXT = NEXT + digit
            
            advance();
        } // loop
        
        // digits, then '.': a float literal
        LDA currentChar
        CMP #'.'
        if (Z)
        {
            scanFraction();
            return;
        }
        storeLongValue();
    }
    
    // A float literal's fraction: NEXT has its whole number; the digits after the '.' join it
    // (up to 9 digits in all), then it becomes a float and is divided by 10 for each of them.
    scanFraction()
    {
        advance();                  // the '.'
        STZ fracDigits
        loop
        {
            LDA currentChar
            Char.IsDigit();
            if (NC) { break; }
            // room for another digit: NEXT < 214748364
            LDA ZP.NEXT3
            CMP #0x0C
            if (NC)
            {
                LDA currentChar
                PHA
                times10();
                PLA
                SEC
                SBC #'0'
                addDigit();
                INC fracDigits
            }
            advance();
        }
        Float.FromLong();           // NEXT = the digits as a float
        loop
        {
            LDA fracDigits
            if (Z) { break; }
            CMP #10
            if (C) { LDA #9 }       // at most 10^9 at a time
            PHA
            // save the float
            LDA ZP.NEXT3
            PHA
            LDA ZP.NEXT2
            PHA
            LDA ZP.NEXT1
            PHA
            LDA ZP.NEXT0
            PHA
            // TOP = 10^n as a float
            TSX
            LDA 0x0105, X           // n
            ASL A
            ASL A
            TAY
            LDA powersOfTen, Y
            STA ZP.NEXT0
            LDA powersOfTen+1, Y
            STA ZP.NEXT1
            LDA powersOfTen+2, Y
            STA ZP.NEXT2
            LDA powersOfTen+3, Y
            STA ZP.NEXT3
            Float.FromLong();
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            LDA ZP.NEXT2
            STA ZP.TOP2
            LDA ZP.NEXT3
            STA ZP.TOP3
            PLA
            STA ZP.NEXT0
            PLA
            STA ZP.NEXT1
            PLA
            STA ZP.NEXT2
            PLA
            STA ZP.NEXT3
            Float.Div();            // NEXT = NEXT / TOP
            PLA
            STA ZP.TEMP
            SEC
            LDA fracDigits
            SBC ZP.TEMP
            STA fracDigits
        }
        storeLongValue();
        LDA #Token.FloatLiteral
        STA TokenType
        SEC
    }
    
    // NEXT = NEXT * 10
    times10()
    {
        shiftNEXT();
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA ZP.NEXT2
        STA ZP.TOP2
        LDA ZP.NEXT3
        STA ZP.TOP3
        shiftNEXT();
        shiftNEXT();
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
        STA ZP.NEXT3
    }
    
    // 10^0 .. 10^9, 4 bytes each (low first)
    const byte[] powersOfTen = {
        0x01, 0x00, 0x00, 0x00,  0x0A, 0x00, 0x00, 0x00,  0x64, 0x00, 0x00, 0x00,
        0xE8, 0x03, 0x00, 0x00,  0x10, 0x27, 0x00, 0x00,  0xA0, 0x86, 0x01, 0x00,
        0x40, 0x42, 0x0F, 0x00,  0x80, 0x96, 0x98, 0x00,  0x00, 0xE1, 0xF5, 0x05,
        0x00, 0xCA, 0x9A, 0x3B };
    
    scanCharLiteral()
    {
        advance();  // Skip opening quote
        
        LDA currentChar
        if (Z)  // EOF
        {
            LDA #Error.UnterminatedString  // Reuse this error
            Errors.ShowLine();
            CLC
            return;
        }
        
        // Handle escape sequences
        CMP # '\\'  // Backslash ASCII
        if (Z)
        {
            advance();
            LDA currentChar
            switch (A)
            {
                case 'n':  { LDA # Char.EOL }
                case 'r':  { LDA # Char.CR } 
                case 't':  { LDA # Char.Tab }
                case 'b':  { LDA # Char.Backspace }
                case '0':  { LDA #0 }
                case '\\':   { LDA '\\' }  // Backslash
                case '\'':   { LDA '\'' }  // Single quote
                default:   { } // Use as-is
            }
        }
        
        // Store character value in TokenBuffer (for consistency)
        LDY #0
        STA [TokenBuffer], Y
        INY
        LDA #0
        STA [TokenBuffer], Y
        
        advance();
        LDA currentChar
        CMP #39  // Single quote
        if (NZ)  // Should be closing quote
        {
            LDA #Error.UnterminatedString  // Reuse this error
            Errors.ShowLine();
            CLC
            return;
        }
        
        advance();  // Skip closing quote
        
        LDA #Token.CharLiteral
        STA TokenType
        SEC
    }
    
    
    
    // Scan string literal
    scanString()
    {
        PHY
        advance();  // Skip opening quote
        STZ tokenLength
        
        loop
        {
            LDA currentChar
            if (Z)  // EOF
            {
                LDA #Error.UnterminatedString
                Errors.ShowLine();
                CLC
                break;
            }
            
            CMP #'"'
            if (Z)
            {
                advance();  // Skip closing quote
                SEC
                break;
            }
            
            // Handle escape sequences
            CMP #'\\'
            if (Z)
            {
                advance();
                LDA currentChar
                switch (A)
                {
                    case 'n':  { LDA #Char.EOL }
                    case 't':  { LDA #Char.Tab }
                    case 'b':  { LDA # Char.Backspace }
                    case '\\': { LDA #'\\' }
                    case '"':  { LDA #'"' }
                    default:   { } // Use as-is
                }
            }
            
            // Add to buffer
            LDY tokenLength
            CPY #(maxTokenLength-1)
            if (Z)
            {
                LDA # Error.StringTooLong
                Errors.ShowLine();
                CLC
                break;
            }
            
            STA [TokenBuffer], Y
            INC tokenLength
            
            advance();
        } // loop
        if (C)
        {
            // Null terminate
            LDY tokenLength
            LDA #0
            STA [TokenBuffer], Y
            
            LDA #Token.StringLiteral
            STA TokenType
        }
        PLY
    }
    
    // Get next token
    NextToken()  // Returns token type in A
    {
        skipWhitespace();
        if (NC)
        {
            return;
        }
        LDA currentLineL
        STA tokenLineL
        LDA currentLineH
        STA tokenLineH
        
        loop
        {
            LDA currentChar
            if (Z)  // EOF
            {
                LDA # Token.EndOfFile
                STA TokenType
                SEC
                break;
            }
            
            // Check for identifier/keyword
            Char.IsAlpha();
            if (C)
            {
                scanIdentifier();
                break;
            }
            
            // Check for number
            LDA currentChar
            Char.IsDigit();
            if (C)
            {
                scanNumber();
                break;
            }
            
            // Check for string
            LDA currentChar
            CMP #'"'
            if (Z)
            {
                scanString();
                break;
            }
            
            // Check for character literal
            LDA currentChar
            CMP #'\''
            if (Z)
            {
                scanCharLiteral();
                if (NC) { return; }
                break;
            }
        
            // Single and double character operators
            switch (A)
            {
                case '*':
                {
                    advance();
                    LDA # Token.Star
                    STA TokenType
                }
                case '/':
                {
                    advance();
                    LDA # Token.Slash
                    STA TokenType
                }
                case '%':
                {
                    advance();
                    LDA #Token.Percent
                    STA TokenType
                }
                case '(':
                {
                    advance();
                    LDA #Token.LeftParen
                    STA TokenType
                }
                case ')':
                {
                    advance();
                    LDA #Token.RightParen
                    STA TokenType
                }
                case '[':
                {
                    advance();
                    LDA #Token.LeftBracket
                    STA TokenType
                }
                case ']':
                {
                    advance();
                    LDA #Token.RightBracket
                    STA TokenType
                }
                case '{':
                {
                    advance();
                    LDA #Token.LeftBrace
                    STA TokenType
                }
                case '}':
                {
                    advance();
                    LDA #Token.RightBrace
                    STA TokenType
                }
                case ';':
                {
                    advance();
                    LDA #Token.Semicolon
                    STA TokenType
                }
                case ',':
                {
                    advance();
                    LDA #Token.Comma
                    STA TokenType
                }
                case '+': 
                { 
                    advance();
                    LDA currentChar  
                    CMP #'+'
                    if (Z)
                    {
                        advance();
                        LDA #Token.Increment
                    }
                    else
                    {
                        CMP #'='
                        if (Z)
                        {
                            advance();
                            LDA #Token.PlusAssign
                        }
                        else
                        {
                            LDA #Token.Plus
                        }
                    }
                    STA TokenType
                }
                case '-':
                {
                    advance();
                    LDA currentChar
                    CMP #'-'
                    if (Z)
                    {
                        advance();
                        LDA #Token.Decrement
                    }
                    else
                    {
                        CMP #'='
                        if (Z)
                        {
                            advance();
                            LDA #Token.MinusAssign
                        }
                        else
                        {
                            LDA #Token.Minus
                        }
                    }
                    STA TokenType
                }
                case '=':
                {
                    advance();
                    LDA currentChar
                    CMP #'='
                    if (Z)
                    {
                        advance();
                        LDA #Token.Equal
                    }
                    else
                    {
                        LDA #Token.Assign
                    }
                    STA TokenType
                }
                case '|':
                {
                    advance();
                    LDA currentChar
                    CMP #'|'
                    if (Z)
                    {
                        advance();
                        LDA #Token.LogicalOr
                    }
                    else
                    {
                        LDA #Token.BitwiseOr
                    }
                    STA TokenType
                }
                case '&':
                {
                    advance();
                    LDA currentChar
                    CMP #'&'
                    if (Z)
                    {
                        advance();
                        LDA #Token.LogicalAnd
                    }
                    else
                    {
                        LDA #Token.BitwiseAnd
                    }
                    STA TokenType
                }
                case '<':
                {
                    LDX #Token.Less
                    shiftOrCompare();
                }
                case '>':
                {
                    LDX #Token.Greater
                    shiftOrCompare();
                }
                case '^':
                {
                    advance();
                    LDA #Token.BitwiseXor
                    STA TokenType
                }
                case '~':
                {
                    advance();
                    LDA #Token.Tilde
                    STA TokenType
                }
                case ':':
                {
                    advance();
                    LDA #Token.Colon
                    STA TokenType
                }
                case '!':
                {
                    advance();
                    LDA currentChar
                    CMP #'='
                    if (Z)
                    {
                        advance();
                        LDA # Token.NotEqual
                    }
                    else
                    {
                        LDA # Token.Not
                    }
                    STA TokenType
                }
                default:
                {
                    LDA # Error.UnexpectedCharacter
                    Errors.ShowLine();
                    CLC
                    break;
                }
            } // switch
            SEC
            break;
        } // loop
              
        if (C)
        {
            LDA TokenType
        }
    }
    
    // '<' or '>' (X = Token.Less or Token.Greater, A = the character): <, <=, <<, <<= (and the
    // same for '>': the tokens for '>' are each one more than those for '<')
    shiftOrCompare()
    {
        PHA
        PHX
        advance();
        PLX
        PLA
        CMP currentChar
        if (Z)
        {
            // << or >>, then <<= or >>=
            TXA
            SEC
            SBC #(Token.Less - Token.ShiftLeft)
            TAX
            PHX
            advance();
            PLX
            LDA currentChar
            CMP #'='
            if (Z)
            {
                TXA
                SEC
                SBC #(Token.ShiftLeft - Token.ShlAssign)
                TAX
                PHX
                advance();
                PLX
            }
        }
        else
        {
            LDA currentChar
            CMP #'='
            if (Z)
            {
                INX
                INX                     // LessEqual, GreaterEqual
                PHX
                advance();
                PLX
            }
        }
        STX TokenType
    }
    
    // Cleanup
    Dispose()
    {
        LDA TokenBufferL
        STA ZP.IDXL
        LDA TokenBufferH
        STA ZP.IDXH
        Memory.Free();
    }
}

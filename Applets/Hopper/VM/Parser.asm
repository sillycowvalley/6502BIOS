unit Parser
{
    // hasm's parser: reads the .hsa source a line at a time and writes the image as it goes
    // (Applets/Hopper/VM/Docs/HVM.md). The IDE's Hasm (src/Hopper6502.Hopper/Hasm.cs) writes the same
    // bytes.

    uses "Image"
    uses "Symbols"
    uses "Labels"
    uses "ForwardRefs"
    uses "OpCodes"
    uses "../../System/Char"

    const byte parserSlots = 0x70; // 0x70..0x7F, 0xC0..0xC7

    const byte parserFlags    = parserSlots+0;   // bit 0: .MAIN seen; bit 1: a SYS; bit 7: a token pushed back
    const byte bufferIndexL   = parserSlots+1;
    const byte bufferIndexH   = parserSlots+2;
    const byte currentChar    = parserSlots+3;
    const byte tokenType      = parserSlots+4;
    const byte tokenValueL    = parserSlots+5;
    const byte tokenValueH    = parserSlots+6;
    const byte tokenLength    = parserSlots+7;
    const byte tokenBuffer    = parserSlots+8;   // the identifier or string (256 bytes)
    const byte tokenBufferL   = parserSlots+8;
    const byte tokenBufferH   = parserSlots+9;
    const byte currentLineL   = parserSlots+10;
    const byte currentLineH   = parserSlots+11;
    const byte parserSection  = parserSlots+12;
    const byte numberType     = parserSlots+13;
    const byte opArguments    = parserSlots+14;  // the instruction's Arguments
    const byte dataWidth      = parserSlots+15;  // 1: byte data, 2: word data
    const byte opPart         = parserSlots+15;  // an instruction's operand part (code lines)

    const byte EntryL         = 0xC0;            // .MAIN's image offset
    const byte EntryH         = 0xC1;
    const byte GlobalsL       = 0xC2;            // the globals' size
    const byte GlobalsH       = 0xC3;
    const byte nameValueL     = 0xC4;            // a name's value
    const byte nameValueH     = 0xC5;
    const byte nameType       = 0xC6;
    const byte refKind        = 0xC7;            // 1: a jump, 0: an address

    const string errDirective  = ".CONST, .DATA, .GLOBALS, .FUNC or .MAIN expected";
    const string errMAINRequired = ".MAIN required";
    const string errMAINSeen   = ".MAIN already seen";
    const string errIdentifier = "Identifier expected";
    const string errValue      = "Value expected";
    const string errByte       = "Byte expected";
    const string errAddress    = "Address expected";
    const string errLabel      = "Label expected";
    const string errOpCode     = "OpCode expected";
    const string errEndOfLine  = "End of line expected";
    const string errDefined    = "Already defined";
    const string errUndefined  = "Undefined symbol";
    const string errMemory     = "Out of memory";
    const string errLabelAdd   = "Failed to create new label";

    const string msgOnLine     = " on line ";
    const string mainName      = "MAIN";
    const string nameCONST     = ".CONST";
    const string nameDATA      = ".DATA";
    const string nameGLOBALS   = ".GLOBALS";
    const string nameFUNC      = ".FUNC";
    const string nameMAIN      = ".MAIN";
    const string nameByte      = "byte";
    const string nameWord      = "word";
    const string nameLong      = "long";

    enum TokenType
    {
        EOF        = 0,
        Directive  = 1,   // .CONST, .DATA, .GLOBALS, .FUNC, .MAIN
        Identifier = 2,
        Number     = 3,
        String     = 4,
        Colon      = 5,
        Comma      = 6,
        NewLine    = 7,
    }
    flags NumberType
    {
        Byte   = 0b0001,  // 0..255
        Word   = 0b0011,  // 0..65535
        Char   = 0b0100,  // -128..127
        Int    = 0b1100,  // -32768..32767
    }
    enum Section
    {
        None,
        Const,
        Data,
        Globals,
        Code,
    }

    // Refill buffer from file
    refillBuffer()
    {
        File.NextStream();
        if (NC)
        {
            CLC
            return;
        }
        STZ bufferIndexL
        STZ bufferIndexH
        SEC
    }
    
    ErrorLineSTR()
    {
        LDA ZP.STRL
        PHA
        LDA ZP.STRH
        PHA
        
        LDA #'"'
        Print.Char();
        
        LDA tokenBufferL
        STA STRL
        LDA tokenBufferH
        STA STRH
        Print.String();
        
        LDA #'"'
        Print.Char();
        Print.Space();
        LDA #'-'
        Print.Char();
        Print.Space();
        
        
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        ErrorLine();
    }
    
    ErrorLine()
    {
        Print.String();
        
        LDA # (msgOnLine % 256)
        STA ZP.STRL
        LDA # (msgOnLine / 256)
        STA ZP.STRH
        Print.String();
        
        LDA currentLineL
        STA ZP.TOP0
        LDA currentLineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        Print.NewLine();
        CLC
    }
    
    // Get next character -> A, store in currentChar
    next()
    {
        PHY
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
                    LDA #0  // EOF
                    STA currentChar
                    PLY
                    return;
                }
            }
        }
        
        // Get character from buffer
        LDY bufferIndexL
        LDA File.FileDataBuffer, Y
        STA currentChar
        
        INC bufferIndexL
        if (Z) { INC bufferIndexH }
        PLY
    }
    
    // Peek at current character without advancing
    peek()
    {
        LDA currentChar
    }
    
    // Skip whitespace (except newline)
    skipWhitespace()
    {
        loop
        {
            peek();
            CMP # ' '
            if (Z) { next(); continue; }
            CMP # Char.Tab
            if (Z) { next(); continue; }
            CMP # Char.CR
            if (Z) { next(); continue; }  // Skip CR, keep LF
            break;
        }
    }
    
    // hasm -g, at a comment's ';': ";@f path" (a file of the line map), ";@F L" (a place), ";@g K
    // name" (a global) or ";@v S K name" (a variable); any other comment is skipped as usual
    marker()
    {
        next();
        LDA currentChar
        CMP #'@'
        if (NZ) { return; }
        next();
        LDA currentChar
        CMP #'f'
        if (Z)
        {
            next();
            next();                 // past "f "
            Map.FileStart();
            loop
            {
                LDA currentChar
                if (Z) { break; }
                CMP # Char.EOL
                if (Z) { break; }
                CMP # Char.CR
                if (Z) { break; }
                Map.FileChar();
                next();
            }
            return;
        }
        CMP #'g'
        if (Z)
        {
            next();
            next();                 // past "g "
            decimal();
            LDA ZP.TOP0
            Map.Global();
            markerName();
            return;
        }
        CMP #'v'
        if (Z)
        {
            next();
            next();                 // past "v "
            decimal();
            LDA ZP.TOP0
            PHA
            next();
            decimal();
            PLX
            LDA ZP.TOP0
            Map.Variable();
            markerName();
            return;
        }
        decimal();
        LDA ZP.TOP0
        PHA
        next();                     // past the space
        decimal();
        PLA
        LDX ZP.TOP0
        LDY ZP.TOP1
        Map.Entry();
    }

    // the name after a marker's numbers, to the line's end
    markerName()
    {
        next();                     // past the space
        loop
        {
            LDA currentChar
            if (Z) { break; }
            CMP # Char.EOL
            if (Z) { break; }
            CMP # Char.CR
            if (Z) { break; }
            Map.NameChar();
            next();
        }
    }

    // TOP = the decimal number from currentChar on (it stops at the first other character)
    decimal()
    {
        STZ ZP.TOP0
        STZ ZP.TOP1
        loop
        {
            LDA currentChar
            SEC
            SBC #'0'
            CMP #10
            if (C) { return; }
            PHA
            LDA ZP.TOP0             // TOP = TOP * 10 + the digit
            STA ZP.TOP2
            LDA ZP.TOP1
            STA ZP.TOP3
            ASL ZP.TOP0
            ROL ZP.TOP1
            ASL ZP.TOP0
            ROL ZP.TOP1
            CLC
            LDA ZP.TOP0
            ADC ZP.TOP2
            STA ZP.TOP0
            LDA ZP.TOP1
            ADC ZP.TOP3
            STA ZP.TOP1
            ASL ZP.TOP0
            ROL ZP.TOP1
            PLA
            CLC
            ADC ZP.TOP0
            STA ZP.TOP0
            if (C) { INC ZP.TOP1 }
            next();
        }
    }

    // Skip comment to end of line
    skipComment()
    {
        loop
        {
            peek();
            if (Z) { break; }      // EOF
            CMP # Char.EOL
            if (Z) { break; }      // Don't consume newline
            next();
        }
    }
    
    // Bit 7 set: a character of an identifier (A-Z, a-z, 0-9, _ and .), for BIT charClass, X
    const byte[] charClass = {
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,   // 0x00
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,   // 0x10
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x80, 0,   // 0x20
        0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0, 0, 0, 0, 0, 0,   // 0x30
        0, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80,   // 0x40
        0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0, 0, 0, 0, 0x80,   // 0x50
        0, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80,   // 0x60
        0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0, 0, 0, 0, 0   // 0x70
    };
    
    // Read identifier or keyword into token buffer
    readIdentifier()
    {
        STZ tokenLength
        LDY #0
        
        loop
        {
            LDA currentChar
            TAX
            if (MI) { break; }          // 0x80 and up: not in the table
            BIT charClass, X
            if (PL) { break; }          // not an identifier character
            
            // Store character in buffer
            STA [tokenBuffer], Y
            next();
            INY
            CPY # 63  // Max identifier length
            if (Z) { break; }
        }
        
        // Null terminate
        LDA #0
        STA [tokenBuffer], Y
        STY tokenLength
        
        // Check if it's a directive (starts with .)
        LDY #0
        LDA [tokenBuffer], Y
        CMP #'.'
        if (Z)
        {
            LDA #TokenType.Directive
            STA tokenType
        }
        else
        {
            LDA #TokenType.Identifier
            STA tokenType
        }
    }
    
    // Read string literal
    readString()
    {
        next();  // Skip opening quote
        STZ tokenLength
        LDY #0
        
        loop
        {
            peek();
            if (Z) { break; }       // EOF - error!
            CMP #'"'
            if (Z) 
            { 
                next();  // Consume closing quote
                break; 
            }
            
            // Handle escape sequences
            CMP #'\\'
            if (Z)
            {
                next();
                peek();
                switch (A)
                {
                    case 'n':  { LDA # Char.EOL }
                    case 'r':  { LDA # Char.CR  }
                    case 't':  { LDA # Char.Tab  }
                    case '\\': {   } // use \
                    case '"':  {   } // use "
                    default:   {   } // else use character as-is
                }
                
            }
            
            // Store character
            STA [tokenBuffer], Y
            next();
            INY
            CPY #255  // Max string length
            if (Z) { break; }
        }
        
        // Null terminate
        LDA #0
        STA [tokenBuffer], Y
        STY tokenLength
        
        LDA # TokenType.String
        STA tokenType
    }   
    
    
    // Read number (decimal, hex, or char literal)
    readNumber()
    {
        STZ tokenValueL
        STZ tokenValueH
        
        peek();
        CMP #'\''
        if (Z)  // Character literal
        {
            next();
            peek();
            STA tokenValueL
            next();  // Should be closing '
            next();
            
            LDA # NumberType.Char    
#ifdef UNIVERSAL            
            BIT tokenValueL
            if (PL)
            {
                LDA # (NumberType.Char | NumberType.Byte)
            }
#else
            if (BBR7, tokenValueL)
            {
                LDA # (NumberType.Char | NumberType.Byte)
            }
#endif            
            STA numberType
            LDA #TokenType.Number
            STA tokenType
            return;
        }
        
        // Check for hex prefix
        CMP #'0'
        if (Z)
        {
            next();
            peek();
            CMP #'x'
            if (Z)
            {
                next();
                readHexNumber();
                return;
            }
            // Was just 0
            LDA # (NumberType.Byte | NumberType.Char)
            STA numberType
            LDA #TokenType.Number
            STA tokenType
            return;
        }
        
        // Decimal number
        loop
        {
            peek();
            Char.IsDigit();
            if (NC) { break; }
            
            // Multiply current value by 10
            // (Simple version - doesn't handle overflow)
            ASL tokenValueL
            ROL tokenValueH  // *2
            LDA tokenValueL
            STA ZP.IDXL
            LDA tokenValueH
            STA ZP.IDXH      // Save *2
            
            ASL tokenValueL
            ROL tokenValueH  // *4
            ASL tokenValueL
            ROL tokenValueH  // *8
            
            CLC
            LDA tokenValueL
            ADC ZP.IDXL
            STA tokenValueL
            LDA tokenValueH
            ADC ZP.IDXH
            STA tokenValueH  // *10
            
            // Add digit
            LDA currentChar
            SEC
            SBC #'0'
            CLC
            ADC tokenValueL
            STA tokenValueL
            if (C) { INC tokenValueH }
            
            next();
        }
        LDA tokenValueH
        if (Z)
        {
            LDA tokenValueL
            if (MI)
            {
                LDA # NumberType.Byte // 128..255
            }
            else
            {
                LDA # (NumberType.Byte | NumberType.Char)  // 1..127
            }
        }
        else
        {
            if (MI)
            {
                LDA # NumberType.Word                    // 32768..65535
            }
            else
            {
                LDA # (NumberType.Word | NumberType.Int) // 128..32767
            }
        }
        STA numberType
        
        LDA #TokenType.Number
        STA tokenType
    }
    
    // Read hex number (after 0x)
    readHexNumber()
    {
        LDX #0
        loop
        {
            PHX
            peek();
            PLX
            Char.IsHex();
            if (NC) { break; }
            INX
            
            // Shift left 4 bits
            ASL tokenValueL
            ROL tokenValueH
            ASL tokenValueL
            ROL tokenValueH
            ASL tokenValueL
            ROL tokenValueH
            ASL tokenValueL
            ROL tokenValueH
            
            // Convert hex digit
            LDA currentChar
            CMP #'A'
            if (C)  // A-F
            {
                SEC
                SBC #('A' - 10)
            }
            else
            {
                CMP #'a'
                if (C)  // a-f
                {
                    SEC
                    SBC #('a' - 10)
                }
                else  // 0-9
                {
                    SEC
                    SBC #'0'
                }
            }
            
            // Add to value
            ORA tokenValueL
            STA tokenValueL
       
            PHX     
            next();
            PLX
        }
        typeByValue();
    }

    // numberType from tokenValue (0..65535)
    typeByValue()
    {
        LDA tokenValueH
        if (Z)
        {
            LDA tokenValueL
            if (MI)
            {
                LDA # NumberType.Byte                    // 128..255
            }
            else
            {
                LDA # (NumberType.Byte | NumberType.Char)  // 0..127
            }
        }
        else
        {
            if (MI)
            {
                LDA # NumberType.Word                    // 32768..65535
            }
            else
            {
                LDA # (NumberType.Word | NumberType.Int) // 256..32767
            }
        }
        STA numberType
        LDA #TokenType.Number
        STA tokenType
    }
    
    
    UngetToken()
    {
#ifdef UNIVERSAL
        PHA
        LDA #0b10000000
        ORA parserFlags
        STA parserFlags
        PLA
#else        
        SMB7 parserFlags        // Set bit 7 = reuse token next time
#endif
    }
    
    // Get next token
    GetToken()
    {
        // Check if token was ungot
#ifdef UNIVERSAL
        BIT parserFlags
        if (MI)  // Bit 7 set = reuse current token
        {
            LDA #0b01111111
            AND parserFlags
            STA parserFlags      // Clear the flag
            return;              // tokenType, tokenValue, tokenBuffer unchanged
        }
#else        
        if (BBS7, parserFlags)  // Bit 7 set = reuse current token
        {
            RMB7 parserFlags     // Clear the flag
            return;              // tokenType, tokenValue, tokenBuffer unchanged
        }
#endif
        skipWhitespace();
        
        peek();
        if (Z)  // EOF
        {
            LDA #TokenType.EOF
            STA tokenType
            return;
        }
        switch (A)
        {
            case ';': // Check for comment
            {
                LDA Map.On
                if (NZ) { marker(); }
                skipComment();
                GetToken();  // Recurse to get next real token
            }
            case Char.EOL: // Checkfor newline
            {
                next();
                INC currentLineL if (Z) { INC currentLineH }
                LDA #TokenType.NewLine
                STA tokenType
            }
            case '"': // Check for string
            {
                readString();
            }
            case ':': // Check for colon
            {
                next();
                LDA #TokenType.Colon
                STA tokenType
            }
            case ',': // Check for comma
            {
                next();
                LDA #TokenType.Comma
                STA tokenType
            }
            default:
            {
                loop
                {
                    // Check for number
                    Char.IsDigit();
                    if (C)
                    {
                        readNumber();
                        break;
                    }
                
                    // Check for char literal or hex
                    CMP #'''
                    if (Z)
                    {
                        readNumber();
                        break;
                    }
                    
                    // Check for negative number
                    CMP #'-'
                    if (Z)
                    {
                        next();
                        readNumber();
                        // Negate the value
                        SEC
                        LDA #0
                        SBC tokenValueL
                        STA tokenValueL
                        LDA #0
                        SBC tokenValueH
                        STA tokenValueH
                        
                        LDA tokenValueH
                        CMP # 0xFF
                        if (Z)
                        {
                            LDA # NumberType.Char // -128..-1
                        }
                        else
                        {
                            LDA # NumberType.Int // -32768..-129
                        }
                        STA numberType
                        
                        LDA #TokenType.Number
                        STA tokenType
                        break;
                    }
                    
                    // Must be identifier/directive/instruction
                    readIdentifier();
                    break;
                }
        
            } // default
        } // switch
    }
    

    // STR = the message; C clear
    error()
    {
        ErrorLine();
        CLC
    }

    // A message, by its address in A (low) and Y (high): printed on its line; C clear
    fail()
    {
        STA ZP.STRL
        STY ZP.STRH
        ErrorLine();
        CLC
    }

    Initialize()
    {
        LDA #0
        STA ZP.ACCL
        LDA #1
        STA ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            STZ tokenBufferL
            STZ tokenBufferH
            return;
        }
        LDA ZP.IDXL
        STA tokenBufferL
        LDA ZP.IDXH
        STA tokenBufferH
        STZ parserSection
        STZ parserFlags
        STZ EntryL
        STZ EntryH
        STZ GlobalsL
        STZ GlobalsH
        STZ ForwardRefs.Function
        refillBuffer();
        if (C)
        {
            next();
        }
        LDA #1
        STA currentLineL
        STZ currentLineH
        Symbols.Initialize();
        Labels.Initialize();
        ForwardRefs.Initialize();
        SEC
    }

    Dispose()
    {
        LDA tokenBufferL
        ORA tokenBufferH
        if (NZ)
        {
            LDA tokenBufferL
            STA ZP.IDXL
            LDA tokenBufferH
            STA ZP.IDXH
            Memory.Free();
        }
        Symbols.Dispose();
        Labels.Dispose();
        ForwardRefs.Dispose();
    }

    // STR = the token's text
    tokenSTR()
    {
        LDA tokenBufferL
        STA ZP.STRL
        LDA tokenBufferH
        STA ZP.STRH
    }

    // Z if the token's text is the string at A (low), Y (high)
    isToken()
    {
        STA ZP.NEXT0
        STY ZP.NEXT1
        tokenSTR();
        String.Compare();
        if (C)
        {
            LDA #0
        }
        else
        {
            LDA #1
        }
    }

    // C if the next token ends the line (a newline or the end), else an error
    endOfLine()
    {
        GetToken();
        LDA tokenType
        if (Z)
        {
            SEC
            return;
        }
        CMP # TokenType.NewLine
        if (Z)
        {
            SEC
            return;
        }
        LDA #(errEndOfLine % 256)
        LDY #(errEndOfLine / 256)
        fail();
    }

    // TOP = the image offset
    offset()
    {
        Image.Offset();
    }

    // Defines the token's name as A (its type) with the value TOP. C if new.
    define()
    {
        PHA
        tokenSTR();
        PLA
        Symbols.Add();
        if (C) { return; }
        LDA #(errDefined % 256)
        LDY #(errDefined / 256)
        ErrorLineSTR2();
    }

    // As fail(), with the token's text first
    ErrorLineSTR2()
    {
        STA ZP.STRL
        STY ZP.STRH
        ErrorLineSTR();
        CLC
    }

    // A value token (a number, or a constant's name): tokenValue and numberType. C if it is one.
    value()
    {
        LDA tokenType
        CMP # TokenType.Number
        if (Z)
        {
            SEC
            return;
        }
        CMP # TokenType.Identifier
        if (NZ)
        {
            LDA #(errValue % 256)
            LDY #(errValue / 256)
            fail();
            return;
        }
        tokenSTR();
        Symbols.FindSymbol();          // TOP, A = its type
        if (C)
        {
            STA nameType
            AND # Symbols.SymbolType.Mask
            CMP # Symbols.SymbolType.Constant
            if (Z)
            {
                LDA ZP.TOP0
                STA tokenValueL
                LDA ZP.TOP1
                STA tokenValueH
                LDA nameType
                AND #0b00001111
                STA numberType
                SEC
                return;
            }
        }
        LDA #(errUndefined % 256)
        LDY #(errUndefined / 256)
        ErrorLineSTR2();
    }

    // A byte value: C if it fits -128..255
    byteValue()
    {
        value();
        if (NC) { return; }
        LDA numberType
        AND #0b00001010
        if (Z)
        {
            SEC
            return;
        }
        LDA #(errByte % 256)
        LDY #(errByte / 256)
        fail();
    }

    // emits tokenValue (a word)
    emitWord()
    {
        LDA tokenValueL
        Image.Emit();
        LDA tokenValueH
        Image.Emit();
    }

    // NAME value
    parseConstLine()
    {
        LDA tokenType
        CMP # TokenType.Identifier
        if (NZ)
        {
            LDA #(errIdentifier % 256)
            LDY #(errIdentifier / 256)
            fail();
            return;
        }
        // keep the name: the value's token reuses the buffer
        tokenSTR();
        String.Length();
        TAY
        loop
        {
            LDA [tokenBuffer], Y
            PHA
            DEY
            if (MI) { break; }
        }
        GetToken();
        value();
        if (NC)
        {
            tokenSTR();
            String.Length();
            TAX
            loop
            {
                PLA
                DEX
                if (MI) { break; }
            }
            return;
        }
        LDY #0
        loop
        {
            PLA
            STA [tokenBuffer], Y
            if (Z) { break; }
            INY
        }
        LDA tokenValueL
        STA ZP.TOP0
        LDA tokenValueH
        STA ZP.TOP1
        LDA numberType
        ORA # Symbols.SymbolType.Constant
        define();
        if (NC) { return; }
        endOfLine();
    }

    // NAME "text" | byte NAME values | word NAME values
    parseDataLine()
    {
        LDA tokenType
        CMP # TokenType.Identifier
        if (NZ)
        {
            LDA #(errIdentifier % 256)
            LDY #(errIdentifier / 256)
            fail();
            return;
        }
        STZ dataWidth
        LDA #(nameByte % 256)
        LDY #(nameByte / 256)
        isToken();
        if (Z)
        {
            LDA #1
            STA dataWidth
        }
        else
        {
            LDA #(nameWord % 256)
            LDY #(nameWord / 256)
            isToken();
            if (Z)
            {
                LDA #2
                STA dataWidth
            }
        }
        LDA dataWidth
        if (NZ)
        {
            GetToken();
            LDA tokenType
            CMP # TokenType.Identifier
            if (NZ)
            {
                LDA #(errIdentifier % 256)
                LDY #(errIdentifier / 256)
                fail();
                return;
            }
        }
        offset();
        LDA # Symbols.SymbolType.Data
        define();
        if (NC) { return; }
        LDA dataWidth
        if (Z)
        {
            // a string constant: count 1, type 1 (a string), 0, length, capacity, characters, 0
            GetToken();
            LDA tokenType
            CMP # TokenType.String
            if (NZ)
            {
                LDA #(errValue % 256)
                LDY #(errValue / 256)
                fail();
                return;
            }
            LDA #1
            Image.Emit();
            LDA #0
            Image.Emit();
            LDA #1
            Image.Emit();
            LDA #0
            Image.Emit();
            LDA tokenLength
            Image.Emit();
            LDA #0
            Image.Emit();
            LDA tokenLength
            Image.Emit();
            LDA #0
            Image.Emit();
            LDY #0
            loop
            {
                LDA [tokenBuffer], Y
                PHY
                Image.Emit();
                PLY
                CPY tokenLength
                if (Z) { break; }      // the 0 after them emitted
                INY
            }
            endOfLine();
            return;
        }
        loop
        {
            GetToken();
            value();
            if (NC) { return; }
            LDA tokenValueL
            Image.Emit();
            LDA dataWidth
            CMP #2
            if (Z)
            {
                LDA tokenValueH
                Image.Emit();
            }
            GetToken();
            LDA tokenType
            CMP # TokenType.Comma
            if (Z) { continue; }
            CMP # TokenType.NewLine
            if (Z)
            {
                SEC
                break;
            }
            LDA tokenType
            if (Z)
            {
                SEC
                break;
            }
            LDA #(errEndOfLine % 256)
            LDY #(errEndOfLine / 256)
            fail();
            break;
        }
    }

    // word NAME | long NAME
    parseGlobalsLine()
    {
        LDA #2
        STA dataWidth
        LDA #(nameWord % 256)
        LDY #(nameWord / 256)
        isToken();
        if (NZ)
        {
            LDA #4
            STA dataWidth
            LDA #(nameLong % 256)
            LDY #(nameLong / 256)
            isToken();
            if (NZ)
            {
                LDA #(errIdentifier % 256)
                LDY #(errIdentifier / 256)
                fail();
                return;
            }
        }
        GetToken();
        LDA tokenType
        CMP # TokenType.Identifier
        if (NZ)
        {
            LDA #(errIdentifier % 256)
            LDY #(errIdentifier / 256)
            fail();
            return;
        }
        LDA GlobalsL
        STA ZP.TOP0
        LDA GlobalsH
        STA ZP.TOP1
        LDA # Symbols.SymbolType.Global
        define();
        if (NC) { return; }
        CLC
        LDA GlobalsL
        ADC dataWidth
        STA GlobalsL
        if (C) { INC GlobalsH }
        endOfLine();
    }

    // The token is a name for a jump (A = 1) or an address (A = 0): its value now, or a
    // reference to patch. The two bytes (or one) emitted.
    nameOperand()
    {
        STA refKind
        tokenSTR();
        Labels.FindLabel();            // a label of this function: TOP
        if (C)
        {
            LDA ZP.TOP0
            STA nameValueL
            LDA ZP.TOP1
            STA nameValueH
            LDA refKind
            if (Z)
            {
                LDA nameValueL
                Image.Emit();
                LDA nameValueH
                Image.Emit();
                SEC
                return;
            }
            // a jump back: target - (offset + 1)
            offset();
            SEC
            LDA nameValueL
            SBC ZP.TOP0
            STA ZP.ACCL
            LDA nameValueH
            SBC ZP.TOP1
            STA ZP.ACCH
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
            LDA ZP.ACCL
            ASL A
            LDA ZP.ACCH
            ADC #0
            if (NZ)
            {
                LDA #(ForwardRefs.ErrOutOfReach % 256)
                LDY #(ForwardRefs.ErrOutOfReach / 256)
                ErrorLineSTR2();
                return;
            }
            LDA ZP.ACCL
            Image.Emit();
            SEC
            return;
        }
        LDA refKind
        if (Z)
        {
            tokenSTR();
            Symbols.FindSymbol();
            if (C)
            {
                STA nameType
                AND # Symbols.SymbolType.Mask
                CMP # Symbols.SymbolType.Global
                if (NZ)
                {
                    LDA ZP.TOP0          // data or a function: known
                    Image.Emit();
                    LDA ZP.TOP1
                    Image.Emit();
                    SEC
                    return;
                }
            }
        }
        // later: a reference
        offset();
        tokenSTR();
        LDA currentLineL
        STA ZP.ACCL
        LDA currentLineH
        STA ZP.ACCH
        LDA refKind
        ForwardRefs.Add();
        if (NC)
        {
            LDA #(errMemory % 256)
            LDY #(errMemory / 256)
            fail();
            return;
        }
        LDA #0
        Image.Emit();
        LDA refKind
        if (Z)
        {
            LDA #0
            Image.Emit();
        }
        SEC
    }

    // [label:] [OPCODE [operand]]
    parseCodeLine()
    {
        LDA tokenType
        CMP # TokenType.Identifier
        if (NZ)
        {
            LDA #(errOpCode % 256)
            LDY #(errOpCode / 256)
            fail();
            return;
        }
        tokenSTR();
        LDA tokenLength
        OpCodes.FindOpCode();          // A = the opcode, Y = its Arguments
        if (NC)
        {
            // not an instruction: a label (a colon leaves the token's text as it is)
            GetToken();
            LDA tokenType
            CMP # TokenType.Colon
            if (NZ)
            {
                LDA #(errOpCode % 256)
                LDY #(errOpCode / 256)
                fail();
                return;
            }
            offset();
            tokenSTR();
            Labels.Add();
            if (NC)
            {
                LDA #(errLabelAdd % 256)
                LDY #(errLabelAdd / 256)
                ErrorLineSTR2();
                return;
            }
            offset();
            tokenSTR();
            ForwardRefs.PatchLabel();
            if (NC) { return; }
            GetToken();
            LDA tokenType
            if (Z)
            {
                SEC
                return;
            }
            CMP # TokenType.NewLine
            if (Z)
            {
                SEC
                return;
            }
            CMP # TokenType.Identifier
            if (NZ)
            {
                LDA #(errOpCode % 256)
                LDY #(errOpCode / 256)
                fail();
                return;
            }
            tokenSTR();
            LDA tokenLength
            OpCodes.FindOpCode();
            if (NC)
            {
                LDA #(errOpCode % 256)
                LDY #(errOpCode / 256)
                ErrorLineSTR2();
                return;
            }
        }
        STY opArguments
        PHA
        TYA
        if (MI)
        {
            // behind EXT: EXT first
            LDA # OpCodes.OpCode.EXT
            Image.Emit();
            LDA opArguments
            AND #0x7F
            STA opArguments
            PLA
            PHA
            CMP # OpCodes.ExtOpCode.FADD
            if (C) { SMB0 Image.Flags }    // a float instruction: the program needs hvmf
        }
        PLA
        CMP # OpCodes.OpCode.SYS
        if (Z) { SMB1 parserFlags }        // SYS: its number decides (below)
        Image.Emit();
        // the operand's parts, in order
        LDA opArguments
        ASL A
        ADC opArguments                // C is clear: Arguments < 8
        STA opPart                     // the parts' row: Arguments * 3
        loop
        {
            LDY opPart
            LDA OpCodes.ArgumentParts, Y
            if (Z) { break; }
            STA opArguments            // this part's kind
            GetToken();
            LDA tokenType
            CMP # TokenType.Comma
            if (Z) { GetToken(); }     // hasm's commas are spaces
            parsePart();
            if (NC) { return; }
            INC opPart
        }
        if (BBS1, parserFlags)
        {
            RMB1 parserFlags
            LDA tokenValueL
            CMP #40                        // the float part's services
            if (C) { SMB0 Image.Flags }
        }
        endOfLine();
    }

    // One part of an instruction's operand (opArguments: its kind), the token read: emitted.
    // C if it was good.
    parsePart()
    {
        LDA opArguments
        CMP # OpCodes.Arguments.Byte
        if (Z)
        {
            byteValue();
            if (NC) { return; }
            LDA tokenValueL
            Image.Emit();
            SEC
            return;
        }
        CMP # OpCodes.Arguments.Word
        if (Z)
        {
            value();
            if (NC) { return; }
            emitWord();
            SEC
            return;
        }
        CMP # OpCodes.Arguments.Relative
        if (Z)
        {
            LDA tokenType
            CMP # TokenType.Identifier
            if (NZ)
            {
                LDA #(errLabel % 256)
                LDY #(errLabel / 256)
                fail();
                return;
            }
            LDA #1
            nameOperand();
            return;
        }
        // an address: a number, a constant, or a name (a fixup)
        LDA tokenType
        CMP # TokenType.Identifier
        if (Z)
        {
            tokenSTR();
            Symbols.FindSymbol();
            if (C)
            {
                AND # Symbols.SymbolType.Mask
                CMP # Symbols.SymbolType.Constant
                if (Z)
                {
                    LDA ZP.TOP0
                    Image.Emit();
                    LDA ZP.TOP1
                    Image.Emit();
                    SEC
                    return;
                }
            }
            offset();
            Image.AddFixup();
            LDA #0
            nameOperand();
            return;
        }
        value();
        if (NC) { return; }
        LDA numberType
        AND # NumberType.Byte
        if (Z)
        {
            LDA #(errAddress % 256)
            LDY #(errAddress / 256)
            fail();
            return;
        }
        emitWord();
        SEC
    }

    // A directive: C if it is one of the five
    parseDirective()
    {
        LDA #(nameCONST % 256)
        LDY #(nameCONST / 256)
        isToken();
        if (Z)
        {
            LDA # Section.Const
            STA parserSection
            endOfLine();
            return;
        }
        LDA #(nameDATA % 256)
        LDY #(nameDATA / 256)
        isToken();
        if (Z)
        {
            LDA # Section.Data
            STA parserSection
            endOfLine();
            return;
        }
        LDA #(nameGLOBALS % 256)
        LDY #(nameGLOBALS / 256)
        isToken();
        if (Z)
        {
            LDA # Section.Globals
            STA parserSection
            endOfLine();
            return;
        }
        LDA #(nameMAIN % 256)
        LDY #(nameMAIN / 256)
        isToken();
        if (Z)
        {
            LDA parserFlags
            AND #1
            if (NZ)
            {
                LDA #(errMAINSeen % 256)
                LDY #(errMAINSeen / 256)
                fail();
                return;
            }
            LDA parserFlags
            ORA #1
            STA parserFlags
            offset();
            LDA ZP.TOP0
            STA EntryL
            LDA ZP.TOP1
            STA EntryH
            LDY #0                     // the name MAIN
            loop
            {
                LDA mainName, Y
                STA [tokenBuffer], Y
                if (Z) { break; }
                INY
            }
            STY tokenLength
            function();
            if (NC) { return; }
            endOfLine();
            return;
        }
        LDA #(nameFUNC % 256)
        LDY #(nameFUNC / 256)
        isToken();
        if (Z)
        {
            GetToken();
            LDA tokenType
            CMP # TokenType.Identifier
            if (NZ)
            {
                LDA #(errIdentifier % 256)
                LDY #(errIdentifier / 256)
                fail();
                return;
            }
            function();
            if (NC) { return; }
            endOfLine();
            return;
        }
        LDA #(errDirective % 256)
        LDY #(errDirective / 256)
        fail();
    }

    // A new function, named by the token, here
    function()
    {
        offset();
        Map.Function();
        LDA # Symbols.SymbolType.Function
        define();
        if (NC) { return; }
        Labels.Dispose();
        Labels.Initialize();
        INC ForwardRefs.Function
        LDA # Section.Code
        STA parserSection
        SEC
    }

    // The whole source. C if it assembled.
    Parse()
    {
        loop
        {
            GetToken();
            LDA tokenType
            if (Z)
            {
                SEC
                break;
            }
            CMP # TokenType.NewLine
            if (Z) { continue; }
            CMP # TokenType.Directive
            if (Z)
            {
                parseDirective();
                if (NC) { break; }
                continue;
            }
            LDX parserSection
            switch (X)
            {
                case Section.Const:
                {
                    parseConstLine();
                }
                case Section.Data:
                {
                    parseDataLine();
                }
                case Section.Globals:
                {
                    parseGlobalsLine();
                }
                case Section.Code:
                {
                    parseCodeLine();
                }
                default:
                {
                    LDA #(errDirective % 256)
                    LDY #(errDirective / 256)
                    fail();
                }
            }
            if (NC) { break; }
            LDA Image.OutOfMemory
            if (NZ)
            {
                LDA #(errMemory % 256)
                LDY #(errMemory / 256)
                fail();
                break;
            }
        }
        if (NC) { return; }
        LDA parserFlags
        AND #1
        if (Z)
        {
            LDA #(errMAINRequired % 256)
            LDY #(errMAINRequired / 256)
            fail();
            return;
        }
        offset();                      // TOP: the image's size
        ForwardRefs.ResolveAll();
    }
}

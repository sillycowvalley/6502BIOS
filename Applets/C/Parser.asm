unit Parser
{
    uses "../System/Definitions"
    uses "Errors"
    uses "Tokens"
    uses "Lexer"
    uses "AST"
    
    // Parser zero page
    const byte parserSlots = 0xB0;
    
    const byte currentToken = parserSlots+0;   // Current token type
    
    // Separate node storage for each parse function
    const uint functionNode  = parserSlots+1;   // parseFunction's node
    const byte functionNodeL = parserSlots+1;
    const byte functionNodeH = parserSlots+2;
    
    const uint constantNode  = functionNode;    // only global so share parseFunction's node
    const byte constantNodeL = functionNodeL;
    const byte constantNodeH = functionNodeH;
    
    const uint compoundNode  = parserSlots+3;   // parseCompoundStatement's node
    const byte compoundNodeL = parserSlots+3;
    const byte compoundNodeH = parserSlots+4;
    
    const uint stmtNode      = parserSlots+5;   // parseExpressionStatement's and parseVariableDeclaration's node
    const byte stmtNodeL     = parserSlots+5;
    const byte stmtNodeH     = parserSlots+6;
    
    const uint exprNode      = parserSlots+7;   // parseCallExpression's node
    const byte exprNodeL     = parserSlots+7;
    const byte exprNodeH     = parserSlots+8;
    
    const uint rhsExprNode   = parserSlots+9;   // Right expression node
    const byte rhsExprNodeL  = parserSlots+9;
    const byte rhsExprNodeH  = parserSlots+10;
    
    const uint indexExprNode   = rhsExprNode; 
    const byte indexExprNodeL  = rhsExprNodeL;
    const byte indexExprNodeH  = rhsExprNodeH;
    
    const byte bufferSizeL     = rhsExprNodeL;
    const byte bufferSizeH     = rhsExprNodeH;
    
    const uint binNode   = parserSlots+11;
    const byte binNodeL  = parserSlots+11;
    const byte binNodeH  = parserSlots+12;
    
    const byte countL     = binNodeL;
    const byte countH     = binNodeH;
    
    const byte binOp      = parserSlots+13;
    const byte simpleOp   = binOp;
    
    const byte bpOffset   = parserSlots+14;
    const byte fnPtrDecl  = parserSlots+15;     // parseVariableDeclaration: T (*name)()
    
    // IDX = stmtNode
    stmtToIdx()
    {
        LDA stmtNodeL
        STA ZP.IDXL
        LDA stmtNodeH
        STA ZP.IDXH
    }

    // Helper: consume current token and get next
    consume()
    {
        Lexer.NextToken();
        if (NC) 
        {
            LDA # Error.UnexpectedFailure
            Errors.ShowLine();
            return;
        }
        STA currentToken
        SEC
    }
    
    // Helper: expect specific token
    // Input: A = expected token type
    expect()
    {
        CMP currentToken
        if (NZ)
        {
            // Error - unexpected token
            Errors.Expected();
            return;
        }
        consume();  // Get next token
    }
    
    // STR = the identifier in Lexer.TokenBuffer, kept once in Tree.names: a name used before
    // gets the same address. Preserves: IDX, Y. C clear on no memory (shown).
    internName()
    {
        PHY
        AST.PushIdx();
        // IDY = TokenBuffer - 2: [IDY], Y lines up with an entry's letters (Y from 2)
        SEC
        LDA Lexer.TokenBufferL
        SBC #2
        STA ZP.IDYL
        LDA Lexer.TokenBufferH
        SBC #0
        STA ZP.IDYH
        // X = its list (from the sum of its letters), ACC = a new entry's size (the length + 3)
        LDA #0
        LDY #2
        loop
        {
            TAX
            LDA [ZP.IDY], Y
            if (Z) { break; }
            CLC
            STX ZP.ACCL
            ADC ZP.ACCL
            INY
        }
        TXA
        ASL
        AND #((Tree.nameLists - 1) * 2)
        TAX
        INY
        STY ZP.ACCL
        STZ ZP.ACCH
        // STR = its entry, if it is in the list
        LDA Tree.names, X
        STA ZP.STRL
        LDA (Tree.names + 1), X
        loop
        {
            STA ZP.STRH
            ORA ZP.STRL
            if (Z) { break; }
            LDY #1
            loop
            {
                INY
                LDA [ZP.IDY], Y
                CMP [ZP.STR], Y
                if (NZ) { break; }
                CMP #0
                if (Z) { break; }
            }
            if (Z) { break; }       // the same letters
            LDA [ZP.STR]
            PHA
            LDY #1
            LDA [ZP.STR], Y
            PLY
            STY ZP.STRL
        }
        loop
        {
            LDA ZP.STRH
            if (Z)
            {
                // a new entry at the head of the list
                PHX
                Tree.AllocP(); // -> IDX (persistent, even in a body)
                PLX
                if (NC)
                {
                    LDA # Error.OutOfMemory
                    Errors.ShowLine();
                    break;
                }
                LDA Tree.names, X
                STA [ZP.IDX]
                LDY #1
                LDA (Tree.names + 1), X
                STA [ZP.IDX], Y
                loop
                {
                    INY
                    LDA [ZP.IDY], Y
                    STA [ZP.IDX], Y
                    if (Z) { break; }
                }
                LDA ZP.IDXL
                STA Tree.names, X
                STA ZP.STRL
                LDA ZP.IDXH
                STA (Tree.names + 1), X
                STA ZP.STRH
            }
            // STR = its letters
            CLC
            LDA ZP.STRL
            ADC #2
            STA ZP.STRL
            if (C) { INC ZP.STRH }
            SEC
            break;
        }
        AST.PopIdx();
        PLY
    }

    // Helper: allocate and copy string from TokenBuffer
    // Output: ZP.STR = pointer to allocated string, C set on success
    copyTokenString() // -> STR
    {
        PHY
        
        AST.PushIdx();
        
        loop
        {
            // Get string length
            LDY #0
            loop
            {
                LDA [Lexer.TokenBuffer], Y
                if (Z) { break; }
                INY
            }
            INY  // Include null terminator
            
            // Allocate memory
            TYA
            STA ZP.ACCL
            STZ ZP.ACCH
            Tree.Alloc(); // -> IDX
            if (NC) 
            { 
                LDA # Error.OutOfMemory
                Errors.ShowLine();
                break; 
            }
            
            // Copy string to allocated memory
            LDY #0
            loop
            {
                LDA [Lexer.TokenBuffer], Y
                STA [ZP.IDX], Y
                if (Z) { break; }
                INY
            }
            
            // Return pointer in STR
            LDA ZP.IDXL
            STA ZP.STRL
            LDA ZP.IDXH
            STA ZP.STRH
            
            
            SEC
            break;
        } // single exit
        
        AST.PopIdx();
        
        PLY
    }
    
        
    // Parse a type token (char, int, long) and handle char*
    // Output: A = type token (Token.Char/Int/Long/CharPtr), C set on success
    parseType()
    {
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.Char:
                {
                    consume();
                    if (NC) { break; }
                    
                    // Check for char*
                    LDA currentToken
                    CMP #Token.Star
                    if (Z)
                    {
                        consume();
                        LDA #Token.CharPtr
                    }
                    else
                    {
                        LDA #Token.Char
                    }
                }
                case Token.Int:
                {
                    consume();
                    LDA #Token.Int
                }
                case Token.Long:
                {
                    consume();
                    LDA #Token.Long
                }
                case Token.Float:
                {
                    consume();
                    LDA #Token.Float
                }
                default:
                {
                    // Not a type
                    LDA # Error.SyntaxError
                    Errors.ShowLine();
                    break;
                }
            }
            SEC
            break;
        } // single exit
    }
    
    // Double the size of the string buffer when it fills up
    // Called from parseArrayInitializer when buffer is full
    // Output: C set on success, clear on failure
    growStringBuffer()
    {
        LDA countL
        PHA
        LDA countH
        PHA
        
        loop
        {
            // Allocate new buffer (double size)
            LDA bufferSizeL
            STA ZP.ACCL
            LDA bufferSizeH
            STA ZP.ACCH
            ASL ZP.ACCL
            ROL ZP.ACCH
            Memory.Allocate();  // New buffer in IDX, preserves ZP.ACCL as new size
            if (NC) { break; } // catastrophic failure of Memory.Allocate()
            
            // Save new buffer pointer
            AST.PushIdx();
            
            // Copy old to new (bufferSize = bytes to copy)
            // Setup: source = IDY (old), dest = IDX (new)
            LDA ZP.STRL
            STA ZP.IDYL
            LDA ZP.STRH
            STA ZP.IDYH
            
            STZ countL
            STZ countH
            loop 
            {
                // More to copy - handle page boundary
                LDA [ZP.IDY]
                STA [ZP.IDX]
                IncIDY();
                IncIDX();
                
                INC countL if (Z) { INC countH }
                
                LDA countH
                CMP bufferSizeH
                if (Z)
                {
                    LDA countL
                    CMP bufferSizeL
                }
                if (C) // count >= bufferSize
                {
                    break;
                }
            } // copy loop
            
            // Free old buffer
            LDA ZP.STRL
            STA ZP.IDXL
            LDA ZP.STRH
            STA ZP.IDXH
            Memory.Free();
            
            // Update STR to point to new buffer
            PLA
            STA ZP.STRH
            PLA
            STA ZP.STRL
            
            if (NC) { break; } // catastrophic failure of Memory.Free()
            
            // Restore IDY (current position in string)
            LDA bufferSizeH
            STA ZP.IDYH
            LDA bufferSizeL
            STA ZP.IDYL
            
            // new buffer size
            LDA ZP.ACCL
            STA bufferSizeL
            LDA ZP.ACCH
            STA bufferSizeH
            
            // Calculate new IDX position (STR + IDY)
            LDA ZP.STRL
            CLC
            ADC ZP.IDYL
            STA ZP.IDXL
            LDA ZP.STRH
            ADC ZP.IDYH
            STA ZP.IDXH
            SEC
            break;
            
        } // single exit
        
        PLA
        STA countH
        PLA
        STA countL
    }
    
    
    // The array initializer's bytes (bufferSize of them, at STR, a heap block) copied into the
    // tree; the block freed. Out: STR = the copy, C set; C clear on no memory (shown).
    bytesToTree()
    {
        LDA bufferSizeL
        STA ZP.ACCL
        LDA bufferSizeH
        STA ZP.ACCH
        Tree.Alloc();
        if (NC) { Errors.OutOfMemory(); return; }
        LDA ZP.STRL
        STA ZP.IDYL
        LDA ZP.STRH
        STA ZP.IDYH
        LDA ZP.IDXL
        STA ZP.STRL
        PHA
        LDA ZP.IDXH
        STA ZP.STRH
        PHA
        LDX ZP.ACCH
        LDY #0
        loop
        {
            CPY ZP.ACCL
            if (Z)
            {
                CPX #0
                if (Z) { break; }
            }
            LDA [ZP.IDY], Y
            STA [ZP.IDX], Y
            INY
            if (Z)
            {
                INC ZP.IDYH
                INC ZP.IDXH
                DEX
            }
        }
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        // the block: back to the heap
        SEC
        LDA ZP.IDYH
        SBC ZP.ACCH
        STA ZP.IDXH
        LDA ZP.IDYL
        STA ZP.IDXL
        Memory.Free();
        SEC
    }

    // The array initializer's next byte: IDX and IDY (the count) on, the buffer grown when it is
    // full. C clear on no memory (shown).
    nextByte()
    {
        Shared.IncIDX();
        Shared.IncIDY();
        LDA ZP.IDYH
        CMP bufferSizeH
        if (Z)
        {
            LDA ZP.IDYL
            CMP bufferSizeL
        }
        if (C) // ZP.IDY >= bufferSize
        { 
            growStringBuffer();
            if (NC)
            {
                LDA # Error.OutOfMemory
                Errors.ShowLine();
                return;
            }
        }
        SEC
    }

    // A name in an array initializer (a function's): an Identifier, its byte's place (the count,
    // IDY) in its iOffset, chained after exprNode (the first); cc2 writes the function's address
    // there, low byte first. Its first byte is passed here, its second by the caller.
    fnAddress()
    {
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA ZP.STRL
        PHA
        LDA ZP.STRH
        PHA
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        loop
        {
            LDA #AST.NodeType.Identifier
            AST.CreateNode();       // -> IDX
            if (NC) { break; }
            internName();
            if (NC) { break; }
            AST.SetDataSTR();
            LDY #AST.iOffset
            PLA
            PHA
            INY
            STA [ZP.IDX], Y
            TSX
            LDA 0x0102, X
            DEY
            STA [ZP.IDX], Y
            AST.IDXToIDY();
            LDA exprNodeL
            STA ZP.IDXL
            LDA exprNodeH
            STA ZP.IDXH
            ORA ZP.IDXL
            if (Z)
            {
                LDA ZP.IDYL
                STA exprNodeL
                LDA ZP.IDYH
                STA exprNodeH
            }
            else
            {
                AST.AddSibling();
            }
            SEC
            break;
        }
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (NC) { return; }
        nextByte();
    }

    // Parse array initializer into bytes: { 'H', 'e', 32, 0x00 } -> StringLit (StringType.Hex, its count at iOffset)
    // Output: IDY = StringLit node, C set on success
    parseArrayInitializer()
    {
        LDA bufferSizeL
        PHA
        LDA bufferSizeH
        PHA
        LDA exprNodeL
        PHA
        LDA exprNodeH
        PHA
        STZ exprNodeL               // the names in it (fnAddress)
        STZ exprNodeH
        
        loop
        {
            // Expect '{'
            LDA #Token.LeftBrace
            expect();
            if (NC) { break; }
            
            // Allocate initial buffer (say, 16 bytes max for const string)
            LDA #16
            STA ZP.ACCL
            STA bufferSizeL
            LDA #0
            STA ZP.ACCH
            STA bufferSizeH
            Memory.Allocate(); // -> IDX
            if (NC) 
            { 
                LDA # Error.OutOfMemory
                Errors.ShowLine();
                break; 
            }
            
            // Save string buffer pointer
            LDA ZP.IDXL
            STA ZP.STRL
            LDA ZP.IDXH
            STA ZP.STRH
            
            STZ ZP.IDYL
            STZ ZP.IDYH
            loop
            {
                // Check for closing brace
                LDA currentToken
                CMP #Token.RightBrace
                if (Z) { SEC break; }  // Done
                
                // Parse and store value
                LDA currentToken
                CMP #Token.CharLiteral
                if (Z)
                {
                    // Character literal - get its value from TokenBuffer
                    LDA [Lexer.TokenBuffer]  // The actual character
                    STA [ZP.IDX]
                }
                else
                {
                    CMP #Token.IntegerLiteral
                    if (Z)
                    {
                        // Integer literal - get its value from TokenBuffer
                        LDA [Lexer.TokenBuffer] // LSB of IntegerLiteral
                        STA [ZP.IDX]
                        LDY #3                  // its other three bytes: 0
                        loop
                        {
                            LDA [Lexer.TokenBuffer], Y
                            if (NZ)
                            {
                                LDA # Error.ByteExpected
                                Errors.ShowLine();
                                break;
                            }
                            DEY
                            if (Z) { SEC break; }
                        }
                        if (NC) { break; }
                    }
                    else
                    {
                        CMP #Token.Identifier
                        if (Z)
                        {
                            fnAddress();        // a function's address: two bytes
                            if (NC) { break; }
                        }
                        else
                        {
                            LDA # Error.SyntaxError
                            Errors.ShowLine();
                            break;
                        }
                    }
                }
                
                nextByte();
                if (NC) { break; }
                
                consume();
                if (NC) { break; }
                
                // Check for comma
                LDA currentToken
                CMP #Token.Comma
                if (NZ) { SEC break; } // Done?
                consume(); // ,
                if (NC) { break; }
            } // char loop
            
            if (NC) { break; }
            LDA ZP.IDYL
            STA bufferSizeL             // now the count of bytes
            LDA ZP.IDYH
            STA bufferSizeH
            
            // Expect '}'
            LDA #Token.RightBrace
            expect();
            if (NC) { break; }
            bytesToTree();              // STR = them, in the tree
            if (NC) { break; }
            
            // Create StringLit node
            LDA #AST.NodeType.StringLit
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            LDY # AST.iStrFlags
            LDA # StringType.Hex
            STA [ZP.IDX], Y
            LDY # AST.iOffset           // its bytes' count (cc2 writes a byte[], 0s and all)
            LDA bufferSizeL
            STA [ZP.IDX], Y
            INY
            LDA bufferSizeH
            STA [ZP.IDX], Y
            LDY # AST.iChild            // the functions' names in it
            LDA exprNodeL
            STA [ZP.IDX], Y
            INY
            LDA exprNodeH
            STA [ZP.IDX], Y
            
            // Set string pointer as data
            AST.SetDataSTR();
            
            // Return StringLit in IDY
            AST.IDXToIDY();
            
            SEC
            break;
        } // single exit
        
        PLA
        STA exprNodeH
        PLA
        STA exprNodeL
        PLA
        STA bufferSizeH
        PLA
        STA bufferSizeL
    }
    
    parseConstDeclaration() // Input: A = type, -> IDY
    {
        PHA  // Save type

        // Create ConstDecl node
        LDA #AST.NodeType.ConstDecl
        AST.CreateNode(); // -> IDX
        PLA
        if (NC) { return; }
        
        // Store type
        LDY #AST.iConstType
        STA [ZP.IDX], Y
        
        // Save ConstDecl for return
        LDA ZP.IDXL
        STA constantNodeL
        LDA ZP.IDXH
        STA constantNodeH
        
        loop
        {
            // Reuse parseVariableDeclaration's pattern for identifier
            LDA #Token.Identifier
            expect();
            if (NC) { break; }
            
            LDA #AST.NodeType.Identifier
            AST.CreateNode();  // -> IDX
            internName(); // preserves IDX
            if (NC) { break; }
            
            AST.SetDataSTR();
            
            // Add to ConstDecl
            AST.IDXToIDY();
            
            LDA constantNodeH
            STA ZP.IDXH
            LDA constantNodeL
            STA ZP.IDXL
            AST.AddChild();
            
            // Parse '= expression;'
            LDA #Token.Assign
            expect();
            if (NC) { break; }
            
            LDA currentToken
            CMP #Token.LeftBrace
            if (Z)
            {
                // Parse array initializer
                parseArrayInitializer(); // -> IDY
            }
            else
            {
                // Parse regular expression (existing code)
                parseExpression(); // -> IDY, munts IDX
            }
            if (NC) { break; }
            
            LDA constantNodeH
            STA ZP.IDXH
            LDA constantNodeL
            STA ZP.IDXL
            AST.AddChild(); // Input: ZP.IDX = node, ZP.IDY = new child
            
            LDA #Token.Semicolon
            expect();
            if (NC) { break; }
            
            // Return ConstDecl in IDY
            LDA constantNodeL
            STA ZP.IDYL
            LDA constantNodeH
            STA ZP.IDYH
            SEC
            break;
        } // single exit
    }
    
    parseFunction() // -> IDY
    {
        PHA // store type
        consume();  // Move past type token
        if (NC) { return; }
        
        // Check if it was char and next is *
        PLA  // Get type back
        PHA  // Save it again
        CMP #Token.Char
        if (Z)
        {
            LDA currentToken
            CMP #Token.Star
            if (Z)
            {
                consume();  // Move past *
                PLA  // Remove Token.Char
                LDA #Token.CharPtr
                PHA  // Save Token.CharPtr instead
            }
        }
        
        // TODO: we need to be able to peek next token (not next char, which could be whitespace)        
        Lexer.CurrentChar();
        CMP #'('
        if (NZ)
        {
            PLA
            parseVariableDeclaration(); // A = type, -> IDY
            
            if (NC) { return; }
        
            // Set scope to Global since we're at program level
            LDY #AST.iVarScope
            LDA #VarScope.Global
            STA [ZP.IDY], Y
            
            return;
        }
        
        loop
        {
            STZ functionNodeL
            STZ functionNodeH
            
            // Create function node
            LDA # AST.NodeType.Function
            AST.CreateNode(); // -> IDX
            PLA
            if (NC) { break; }
            
            // Save function node
            LDX ZP.IDXL
            STX functionNodeL
            LDX ZP.IDXH
            STX functionNodeH
            
            // Store return type in Function node
            LDY #AST.iReturnType  // You'll need to add this field to Function node
            STA [functionNode], Y
            
            // Expect identifier (function name)
            LDA # Token.Identifier
            CMP currentToken
            if (NZ)
            {
                Errors.Expected();
                break;
            }
            
            // Create identifier node for function name
            LDA # AST.NodeType.Identifier
            AST.CreateNode(); // -> IDX
            if (NC)
            {
                break;
            }
            
            // Copy function name from token buffer
            internName(); // -> STR
            if (NC) 
            {
                break; 
            }
            
            // Move STR to ACC for SetData
            LDA ZP.STRL
            STA ZP.ACCL
            LDA ZP.STRH
            STA ZP.ACCH
            
            AST.SetData(); // IDX[iData] = ACC
            
            // Move identifier to IDY
            AST.IDXToIDY();
            
            // Get function node back in IDX
            LDA functionNodeL
            STA ZP.IDXL
            LDA functionNodeH
            STA ZP.IDXH
            
            AST.AddChild(); // IDX = function, IDY = identifier
            
            consume();  // Move past identifier
            if (NC) { break; }
            
            // Expect '('
            LDA # Token.LeftParen
            expect();
            if (NC) { break; }
            
            CMP #Token.RightParen
            if (NZ)  // Has parameters
            {
                loop
                {
                    // Parse parameter type (int/char/long)
                    LDA currentToken
                    switch (A)
                    {
                        case Token.Char:
                        {
                            consume();  // Move past 'char'
                            if (NC) { break; }
                            // currentToken now has whatever follows
                            LDA currentToken
                            CMP #Token.Star
                            if (Z)  // It's char*
                            {
                                consume();  // Move past '*'
                                if (NC) { break; }
                                LDA #Token.CharPtr
                                STA ZP.TEMP  // Store type as CharPtr
                            }
                            else
                            {
                                LDA #Token.Char
                                STA ZP.TEMP  // Just char
                            }
                        }
                        
                        case Token.FilePtr:
                        case Token.Int:
                        case Token.Long:
                        case Token.Float:
                        {
                            STA ZP.TEMP
                            consume();
                            if (NC) { break; }
                        }
                        default:
                        {
                            LDA # Token.Int  // For now, only support int
                            Errors.Expected();
                            break;
                        }
                    }
                    
                    // Create VarDecl node for parameter
                    LDA #AST.NodeType.VarDecl
                    AST.CreateNode(); // -> IDX
                    if (NC) { break; }
                    
                    // parameter as child -> IDY
                    AST.IDXToIDY();
                    
                    // Store type in iVarType field
                    LDY #AST.iVarType
                    LDA ZP.TEMP
                    STA [ZP.IDY], Y
                    
                    // Parse parameter name
                    LDA currentToken
                    CMP #Token.Identifier
                    if (NZ)
                    {
                        LDA # Token.Identifier
                        Errors.Expected();
                        break;
                    }
                    
                    // Save VarDecl node on stack
                    LDA ZP.IDYL
                    PHA
                    LDA ZP.IDYH
                    PHA
                    
                    // Create Identifier node for parameter name
                    LDA #AST.NodeType.Identifier
                    AST.CreateNode(); // -> IDX
                    if (NC) 
                    { 
                        PLA
                        PLA
                        break; 
                    }
                    
                    // Copy parameter name to Identifier
                    internName(); // -> STR
                    if (NC)
                    {
                        AST.FreeNode(); // Free the Identifier
                        PLA
                        PLA
                        break;
                    }
                    
                    AST.SetDataSTR(); // Store name in Identifier's iData
                    
                    consume();  // Move past identifier
                    if (NC) { break; }
                    
                    // Add Identifier as child of VarDecl
                    AST.IDXToIDY();
                    AST.PopIdx();
                    AST.AddChild(); // VarDecl gets Identifier child
                    
                    // Move VarDecl back to IDY for adding to function
                    AST.IDXToIDY();
                    
                    LDA functionNodeL
                    STA ZP.IDXL
                    LDA functionNodeH
                    STA ZP.IDXH
                    AST.AddChild(); // Function gets parameter as child
                    
                    // Check for comma (more parameters)
                    LDA currentToken
                    CMP #Token.Comma
                    if (Z)
                    {
                        consume();
                        if (NC) { break; }
                        continue;
                    }
                    break;
                } // loop
                
                // Second pass: assign offsets
            
                // Number the parameters:
                LDA functionNodeL
                STA AST.astNodeL
                LDA functionNodeH
                STA AST.astNodeH
            
                AST.CountFunctionParameters();  // [AST.astNode] -> A = count
                CLC
                ADC #3
                STA bpOffset
                
                // Get back to first parameter
                LDY #AST.iChild
                LDA [functionNode], Y
                STA ZP.IDYL
                INY
                LDA [functionNode], Y
                STA ZP.IDYH
                
                LDY #AST.iNext
                LDA [ZP.IDY], Y
                STA ZP.IDXL
                INY
                LDA [ZP.IDY], Y
                STA ZP.IDXH
                
                // Assign offsets to each parameter
                loop
                {
                    LDA ZP.IDXL
                    ORA ZP.IDXH
                    if (Z) { break; }  // No more parameters
                
                    // Store this parameter's BP offset
                    LDY #AST.iOffset
                    LDA bpOffset  // Start at 3 + count, decrement each time
                    STA [ZP.IDX], Y
                    DEC bpOffset
                    
                    // Move to next parameter
                    LDY #AST.iNext
                    AST.FollowIDX();
                }
            }
        
            // Expect ')'
            LDA # Token.RightParen
            expect();
            if (NC) { break; }
            
            // Parse compound statement (function body), in the arena (Tree)
            Tree.BodyStart();
            if (NC) { break; }
            parseCompoundStatement(); // -> IDY
            if (NC)
            {
                break;
            }
            declsFirst();            // its switches' temporaries
            
            // Add compound as another child of function
            LDA functionNodeL
            STA ZP.IDXL
            LDA functionNodeH
            STA ZP.IDXH
            
            AST.AddChild(); // IDX = function, IDY = compound
            
            // Return function node in IDY
            LDA functionNodeL
            STA ZP.IDYL
            LDA functionNodeH
            STA ZP.IDYH
            
            STZ functionNodeL
            STZ functionNodeH
            
            SEC
            break;
        } // single exit


        
        LDA functionNodeL
        ORA functionNodeH
        if (NZ)
        {
            // not an ideal exit
            LDA functionNodeL
            STA ZP.IDXL
            LDA functionNodeH
            STA ZP.IDXH
            AST.FreeNode();
            CLC
        }
    }
    
    
    // Parse variable declaration: long s;
    parseVariableDeclaration() // -> IDY = VarDecl node, A = type
    {
        // currentToken already has the type (Long/Int/Char)
        STA ZP.TEMP  // Save type in zero page instead of stack
        
        LDA stmtNodeH
        PHA
        LDA stmtNodeL
        PHA
        
        STZ stmtNodeH
        STZ stmtNodeL
        
        loop
        {
            STZ fnPtrDecl
            LDA currentToken
            CMP #Token.LeftParen
            if (Z)
            {
                // T (*name)(): a pointer to a function, kept as a char* (its address)
                consume();
                if (NC) { break; }
                LDA #Token.Star
                expect();
                if (NC) { break; }
                LDA #Token.CharPtr
                STA ZP.TEMP
                INC fnPtrDecl
            }
            
            // Create VarDecl node
            LDA #AST.NodeType.VarDecl
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save VarDecl node
            LDA ZP.IDXL
            STA stmtNodeL
            LDA ZP.IDXH
            STA stmtNodeH
            
            // Set variable type from TEMP
            LDY #AST.iVarType
            LDA ZP.TEMP
            STA [ZP.IDX], Y
            
            // Set scope to Local by default
            LDY #AST.iVarScope
            LDA #VarScope.Local
            STA [ZP.IDX], Y
            
            // Expect identifier
            LDA #Token.Identifier
            CMP currentToken
            if (NZ)
            {
                Errors.Expected();
                break;
            }
            
            // Create identifier node
            LDA #AST.NodeType.Identifier
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Copy variable name
            internName(); // -> STR
            if (NC)
            {
                AST.FreeNode();  // Free identifier
                break;
            }
            
            // Set identifier data
            LDA ZP.STRL
            STA ZP.ACCL
            LDA ZP.STRH
            STA ZP.ACCH
            
            AST.SetData(); // IDX[iData] = ACC
            
            // Move identifier to IDY
            AST.IDXToIDY();
            
            // Get VarDecl node back
            stmtToIdx();
            
            // Add identifier as child of VarDecl
            AST.AddChild(); // IDX = VarDecl, IDY = identifier
            
            consume();  // Move past identifier
            if (NC) { break; }
            LDA fnPtrDecl
            if (NZ)
            {
                LDA #Token.RightParen   // the rest of (*name)()
                expect();
                if (NC) { break; }
                LDA #Token.LeftParen
                expect();
                if (NC) { break; }
                LDA #Token.RightParen
                expect();
                if (NC) { break; }
            }
            
            // Check for '=' for initialization
            LDA currentToken
            CMP #Token.Assign
            if (Z)  // We have an initializer
            {
                consume();  // Move past '='
                if (NC) { break; }
                
                // Parse the initializer expression (e.g., "0" in "s = 0")
                parseExpression();  // Returns expression in IDY
                if (NC) { break; }
                
                // Save the initializer expression for later
                LDA ZP.IDYL
                PHA
                LDA ZP.IDYH
                PHA
                
                // Create an ASSIGN node for the initialization
                LDA #AST.NodeType.Assign
                AST.CreateNode();  // Returns new node in IDX
                if (NC) { break; }
                
                // Save the ASSIGN node while we build its children
                AST.PushIdx();
                
                // Get the original identifier from the VarDecl (its name is shared)
                stmtToIdx();
                AST.GetFirstChild();  // Get identifier in IDY
                
                // Extract the name's pointer from the original identifier
                LDY #AST.iData  
                LDA [ZP.IDY], Y
                STA ZP.STRL
                INY
                LDA [ZP.IDY], Y
                STA ZP.STRH
                
                // Create new identifier node for the ASSIGN, with the same name
                LDA #AST.NodeType.Identifier
                AST.CreateNode(); // -> IDX
                if (C)
                {
                    AST.SetDataSTR(); // IDX[iData] = STR
                }
                
                // Move new identifier to IDY for adding to ASSIGN
                AST.IDXToIDY();
                
                // Restore ASSIGN node to IDX
                AST.PopIdx();
                
                // Add identifier as first child of ASSIGN (left side)
                if (C)
                {
                    AST.AddChild();  // IDX = ASSIGN, IDY = identifier
                }
                
                // Restore initializer expression to IDY
                PLA
                STA ZP.IDYH
                PLA
                STA ZP.IDYL
                
                // Add initializer as second child of ASSIGN (right side)
                AST.AddChild();  // IDX = ASSIGN, IDY = initializer
                
                // ASSIGN is now complete with both children
                // Move it to IDY to wrap in ExprStmt
                AST.IDXToIDY();
                
                // Create ExprStmt wrapper (assignments as statements need this)
                LDA #AST.NodeType.ExprStmt
                AST.CreateNode();  // Returns new node in IDX
                if (NC) { break; }
                
                // Add complete ASSIGN as child of ExprStmt
                AST.AddChild();  // IDX = ExprStmt, IDY = ASSIGN
                
                // Move ExprStmt to IDY for adding as sibling
                AST.IDXToIDY();
                
                // Restore VarDecl to IDX for adding sibling
                stmtToIdx();
                
                // Add ExprStmt as sibling to VarDecl
                // (Both will be added to block by parseCompoundStatement)
                AST.AddSibling();  // IDX = VarDecl, IDY = ExprStmt
            }
            
                        
            LDA #Token.Semicolon
            expect();
            if (NC) { break; }
            
            // Return VarDecl in IDY
            LDA stmtNodeL
            STA ZP.IDYL
            LDA stmtNodeH
            STA ZP.IDYH
            
            STZ stmtNodeL
            STZ stmtNodeH
            
            SEC
            break;
        } // single exit
        
        LDA stmtNodeL
        ORA stmtNodeH
        if (NZ)
        {
            // not an ideal exit
            stmtToIdx();
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA stmtNodeL
        PLA
        STA stmtNodeH
    }
    
    // Parse: for (init; condition; update) body
    parseForStatement() // -> IDY
    {
        consume();  // Move past 'for'
        if (NC) { return; }
                        
        // Expect '('
        LDA #Token.LeftParen
        expect();
        if (NC) { return; }
        
        LDA stmtNodeH
        PHA
        LDA stmtNodeL
        PHA
        
        STZ stmtNodeH
        STZ stmtNodeL
        
        loop
        {
            // Create For node
            LDA #AST.NodeType.For
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save For node
            LDA ZP.IDXL
            STA stmtNodeL
            LDA ZP.IDXH
            STA stmtNodeH
            
            // Parse init expression (optional)
            LDA currentToken
            CMP # Token.Semicolon
            if (NZ)  // Not empty init
            {
                parseExpression(); // -> IDY
                if (NC)
                {
                    break;
                }

                // Store init expression in For node
                LDY #AST.iForInit
                LDA ZP.IDYL
                STA [stmtNode], Y
                INY
                LDA ZP.IDYH
                STA [stmtNode], Y
            }
            
            // Expect ';'
            LDA #Token.Semicolon
            expect();
            if (NC) { break; }

            // Parse condition expression (optional)
            LDA currentToken
            CMP #Token.Semicolon
            if (NZ)  // Not empty condition
            {
                parseExpression(); // -> IDY
                if (NC) { break; }
                
                // Store condition expression in For node
                LDY #AST.iForExit
                LDA ZP.IDYL
                STA [stmtNode], Y
                INY
                LDA ZP.IDYH
                STA [stmtNode], Y
            }
            
            // Expect ';'
            LDA #Token.Semicolon
            expect();
            if (NC) { break; }
            
            // Parse update expression (optional)
            LDA currentToken
            CMP #Token.RightParen
            if (NZ)  // Not empty update
            {
                parseExpression(); // -> IDY
                if (NC) { break; }
                
                // Store update expression in For node
                LDY #AST.iForNext
                LDA ZP.IDYL
                STA [stmtNode], Y
                INY
                LDA ZP.IDYH
                STA [stmtNode], Y
            }
            
            // Expect ')'
            LDA #Token.RightParen
            expect();
            if (NC) { break; }
            
            // Parse body statement
            parseStatement(); // -> IDY
            if (NC) { break; }
            
            // Add body as child of For node
            stmtToIdx();
            
            AST.AddChild(); // IDX = For, IDY = body
            
            // Return For node in IDY
            LDA stmtNodeL
            STA ZP.IDYL
            LDA stmtNodeH
            STA ZP.IDYH
            
            STZ stmtNodeL
            STZ stmtNodeH
            
            SEC
            break;
        } // single exit
        
        LDA stmtNodeL
        ORA stmtNodeH
        if (NZ)
        {
            // not an ideal exit
            stmtToIdx();
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA stmtNodeL
        PLA
        STA stmtNodeH
    }
    
    // Parse: while (condition) body
    parseWhileStatement() // -> IDY
    {
        consume();  // Move past 'while'
        if (NC) { return; }
        
        // Expect '('
        LDA #Token.LeftParen
        expect();
        if (NC) { return; }
        
        LDA stmtNodeH
        PHA
        LDA stmtNodeL
        PHA
        
        STZ stmtNodeH
        STZ stmtNodeL
        
        loop
        {
            // Create While node
            LDA # AST.NodeType.While
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save While node
            LDA ZP.IDXL
            STA stmtNodeL
            LDA ZP.IDXH
            STA stmtNodeH
            
            // Parse condition expression
            parseExpression(); // -> IDY
            if (NC) { break; }
            
            // Add condition as first child
            stmtToIdx();
            
            AST.AddChild(); // IDX = While, IDY = condition
            
            // Expect ')'
            LDA #Token.RightParen
            expect();
            if (NC) { break; }
            
            // Parse body statement
            parseStatement(); // -> IDY
            if (NC) { break; }
            
            // Add body as second child
            stmtToIdx();
            
            AST.AddChild(); // IDX = While, IDY = body
            
            // Return While node in IDY
            LDA stmtNodeL
            STA ZP.IDYL
            LDA stmtNodeH
            STA ZP.IDYH
            
            STZ stmtNodeL
            STZ stmtNodeH
            
            SEC
            break;
        } // single exit
        
        LDA stmtNodeL
        ORA stmtNodeH
        if (NZ)
        {
            // not an ideal exit
            stmtToIdx();
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA stmtNodeL
        PLA
        STA stmtNodeH
    }
    
    // Parse: if (condition) then-stmt [else else-stmt]
    parseIfStatement() // -> IDY
    {
        consume();  // Move past 'if'
        if (NC) { return; }
        
        // Expect '('
        LDA #Token.LeftParen
        expect();
        if (NC) { return; }
        
        LDA stmtNodeH
        PHA
        LDA stmtNodeL
        PHA
        
        STZ stmtNodeH
        STZ stmtNodeL
        
        loop
        {
            // Create If node
            LDA #AST.NodeType.If
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save If node
            LDA ZP.IDXL
            STA stmtNodeL
            LDA ZP.IDXH
            STA stmtNodeH
            
            // Parse condition expression
            parseExpression(); // -> IDY
            if (NC) { break; }
            
            // Add condition as first child
            stmtToIdx();
            AST.AddChild(); // IDX = If, IDY = condition
            
            // Expect ')'
            LDA #Token.RightParen
            expect();
            if (NC) { break; }
            
            // Parse then statement
            parseStatement(); // -> IDY
            if (NC) { break; }
            
            // Add then statement as second child (condition's sibling)
            stmtToIdx();
            AST.AddChild(); // IDX = If, IDY = then-stmt
            
            // Check for else clause
            LDA currentToken
            CMP #Token.Else
            if (Z)
            {
                consume(); // Skip 'else'
                if (NC) { break; }
                
                // Parse else statement
                parseStatement(); // -> IDY
                if (NC) { break; }
                
                // Add else statement as third child (then's sibling)
                stmtToIdx();
                AST.AddChild(); // IDX = If, IDY = else-stmt
            }
            
            // Return If node in IDY
            LDA stmtNodeL
            STA ZP.IDYL
            LDA stmtNodeH
            STA ZP.IDYH
            
            STZ stmtNodeL
            STZ stmtNodeH
            
            SEC
            break;
        } // single exit
        
        LDA stmtNodeL
        ORA stmtNodeH
        if (NZ)
        {
            // not an ideal exit
            stmtToIdx();
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA stmtNodeL
        PLA
        STA stmtNodeH
    }
    
    parseReturnStatement() // -> IDY = Return node
    {
        consume();  // Consume 'return'
        if (NC) { return; }
        
        // Create Return node
        LDA # AST.NodeType.Return
        AST.CreateNode(); // -> IDX
        if (NC) { return; }
        
        LDA stmtNodeH
        PHA
        LDA stmtNodeL
        PHA
        
        LDA ZP.IDXL
        STA stmtNodeL
        LDA ZP.IDXH
        STA stmtNodeH
        loop
        {
            // Check for expression or semicolon
            LDA currentToken
            CMP #Token.Semicolon
            if (NZ)  // Has return value
            {
                parseExpression(); // -> IDY
                if (NC) 
                { 
                    break; 
                }
                
                // Restore Return node
                LDA stmtNodeH
                STA ZP.IDXH
                LDA stmtNodeL
                STA ZP.IDXL
                AST.AddChild(); // Return gets expression
            }
            
            // Expect semicolon
            LDA # Token.Semicolon
            expect();
            if (NC) { break; }
            
            // Return Return node in IDY
            LDA stmtNodeL
            STA ZP.IDYL
            LDA stmtNodeH
            STA ZP.IDYH
            
            STZ stmtNodeL
            STZ stmtNodeH
            
            SEC
            
            break;
        }
        LDA stmtNodeL
        ORA stmtNodeH
        if (NZ)
        {
            // not an ideal exit
            stmtToIdx();
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA stmtNodeL
        PLA
        STA stmtNodeH
    }
    
    // A = NodeType
    parseSimpleStatement() // -> IDY = new node
    {
        LDX simpleOp
        PHX
        STA simpleOp // NodeType
        
        loop
        {
            consume();
            if (NC) { break; }
            
            // Create simple node
            LDA simpleOp
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Return new node in IDY
            AST.IDXToIDY();
            
            LDA simpleOp
            CMP #NodeType.Empty
            if (NZ)
            {
                // Expect semicolon
                LDA #Token.Semicolon
                consume(); // Sets carry appropriately      
            }
            SEC
            break;
        } // single exit
        PLA
        STA simpleOp
    }
    
    parseStatement() // -> IDY
    {
        LDA currentToken
        switch(A)
        {
            case Token.LeftBrace:
            {
                parseCompoundStatement(); // -> IDY
                if (NC) { return; }
            }
            case Token.For:
            case Token.While:
            {
                // a continue in it is its own, not a switch's around it
                LDX swFlagH
                PHX
                STZ swFlagH
                CMP #Token.For
                if (Z)
                {
                    parseForStatement(); // -> IDY
                }
                else
                {
                    parseWhileStatement(); // -> IDY
                }
                PLX
                STX swFlagH
                if (NC) { return; }
            }
            case Token.Switch:
            {
                parseSwitch(); // -> IDY
                if (NC) { return; }
            }
            case Token.If:
            {
                parseIfStatement(); // -> IDY
                if (NC) { return; }
            }
            case Token.Return:
            {
                parseReturnStatement(); // -> IDY
                if (NC) { return; }
            }
                       
            case Token.Char:
            {
               consume();  // Move past 'char'
               LDA currentToken
               CMP #Token.Star
               if (Z)  // It's char*
               {
                   consume();
                   LDA #Token.CharPtr
               }
               else
               {
                   LDA #Token.Char
               }
               parseVariableDeclaration(); // A = type
            }
            case Token.Long:
            case Token.Float:
            case Token.FilePtr:
            case Token.Int:
            case Token.Void:                // void (*f)(): a pointer to a function
            {
                PHA
                consume();
                PLA
                parseVariableDeclaration(); // -> IDY, A = type
                if (NC) { return; }
            }
            case Token.Break:
            {
                LDA #NodeType.Break
                parseSimpleStatement(); // -> IDY
                if (NC) { return; }
            }
            case Token.Continue:
            {
                LDA #NodeType.Continue
                parseSimpleStatement(); // -> IDY
                if (NC) { return; }
                LDA swFlagH
                if (NZ)
                {
                    switchContinue();   // in a switch: { f = 2; break; }
                    if (NC) { return; }
                }
            }
            case Token.Semicolon:
            {
                LDA # NodeType.Empty
                parseSimpleStatement(); // ->IDY
                if (NC) { return; }
            }
            default:
            {
                parseExpressionStatement(); // -> IDY
                if (NC) { return; }
            }
        }
        SEC
    }
    
    // Parse: { ... }
    parseCompoundStatement() // -> IDY
    {
        // Expect '{'
        LDA # Token.LeftBrace
        expect();
        if (NC) { return; }
        
        LDA compoundNodeH
        PHA
        LDA compoundNodeL
        PHA
        
        loop
        {
            STZ compoundNodeL
            STZ compoundNodeH
            
            // Create compound statement node
            LDA # AST.NodeType.CompoundStmt
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save compound node
            LDA ZP.IDXL
            STA compoundNodeL
            LDA ZP.IDXH
            STA compoundNodeH
            
            // Parse statements until '}'
            loop
            {
                LDA currentToken
                CMP # Token.RightBrace
                if (Z) { SEC break; }
                
                CMP # Token.EndOfFile
                if (Z) 
                {
                    LDA #Token.RightBrace
                    Errors.Expected();
                    break;
                }
                parseStatement(); // -> IDY
                if (NC) { break; }
                
                // Add statement as child of compound
                LDA compoundNodeL
                STA ZP.IDXL
                LDA compoundNodeH
                STA ZP.IDXH
                
                AST.AddChild(); // IDX = compound, IDY = statement
            } // inner loop
            
            if (NC) { break; }
            
            // Consume '}'
            consume();
            if (NC) { break; }
            
            // Return compound node in IDY
            LDA compoundNodeL
            STA ZP.IDYL
            LDA compoundNodeH
            STA ZP.IDYH
            
            STZ compoundNodeL
            STZ compoundNodeH
            
            SEC
            break;
        } // single exit
        
        LDA compoundNodeL
        ORA compoundNodeH
        if (NZ)
        {
            // not an ideal exit
            LDA compoundNodeL
            STA ZP.IDXL
            LDA compoundNodeH
            STA ZP.IDXH
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA compoundNodeL
        PLA
        STA compoundNodeH
    }
    
    // Parse: expression ;
    parseExpressionStatement() // -> IDY
    {
        // Create expression statement node
        LDA #AST.NodeType.ExprStmt
        AST.CreateNode(); // -> IDX
        if (NC) { return; }
        
        LDA exprNodeH
        PHA
        LDA exprNodeL
        PHA
        
        STZ exprNodeH
        STZ exprNodeL
        
        loop
        {
            // Save expr statement node
            LDA ZP.IDXL
            STA exprNodeL
            LDA ZP.IDXH
            STA exprNodeH
            
            // Parse the expression
            parseExpression(); // -> IDY
            if (NC) { break; }
            

            
            // Get expr statement back in IDX
            LDA exprNodeL
            STA ZP.IDXL
            LDA exprNodeH
            STA ZP.IDXH
            
            AST.AddChild(); // IDX = expr statement, IDY = expression
            
            // Move expr statement to IDY for return
            LDA exprNodeL
            STA ZP.IDYL
            LDA exprNodeH
            STA ZP.IDYH
            
            // Expect ';'
            LDA # Token.Semicolon
            expect();
            if (NC) { break; }
            
            STZ exprNodeL
            STZ exprNodeH
            
            SEC
            break;
        } // single exit
        
        LDA exprNodeL
        ORA exprNodeH
        if (NZ)
        {
            // not an ideal exit
            LDA exprNodeL
            STA ZP.IDXL
            LDA exprNodeH
            STA ZP.IDXH
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA exprNodeL
        PLA
        STA exprNodeH
    }
    
    // Top-level expression parser
    parseExpression() // -> IDY
    {
        parseAssignment(); // ->IDY
    }
    
    parseAssignmentOperator() // binOp = BinOpType.None | BinOpType.Add | BinOpType.Sub
    {
        loop
        {
            consume();  // Skip '=', '+=', '-='
            if (NC) { break; }
            
            // Parse right side (recursive for right-associativity)
            parseAssignment(); // -> IDY
            if (NC) { break; }
            
            // Save right side
            LDA ZP.IDYL
            STA rhsExprNodeL
            LDA ZP.IDYH
            STA rhsExprNodeH
            
            // Check if compound assignment (binOp != None)
            LDA binOp
            if (NZ)  // Compound assignment - need to create BinOp
            {
                // Create BinOp node
                LDA #AST.NodeType.BinOp
                AST.CreateNode(); // -> IDX
                if (NC) { break; }
                
                // Set operator type
                LDY # AST.iBinOp
                LDA binOp
                STA [ZP.IDX], Y
                
                // Save BinOp node (CloneNode will change IDX!)
                AST.PushIdx();
                
                // Add left operand (duplicate of original left)
                LDA exprNodeL
                STA ZP.IDYL
                LDA exprNodeH
                STA ZP.IDYH
                AST.CloneNode(); // IDY = node to clone, returns IDY = cloned node
                if (NC) 
                { 
                    PLA
                    PLA
                    break; 
                }
                // Restore BinOp node to IDX
                AST.PopIdx();
                
                AST.AddChild();  // IDX = BinOp, IDY = left
                
                // Add right operand
                LDA rhsExprNodeL
                STA ZP.IDYL
                LDA rhsExprNodeH
                STA ZP.IDYH
                AST.AddChild(); // IDX = BinOp, IDY = right
                
                // BinOp becomes the new right side
                LDA ZP.IDXL
                STA rhsExprNodeL
                LDA ZP.IDXH
                STA rhsExprNodeH
            }
            
            // Create Assign node
            LDA #AST.NodeType.Assign
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Add left side as first child
            LDA exprNodeL
            STA ZP.IDYL
            LDA exprNodeH
            STA ZP.IDYH
            
            AST.AddChild(); // IDX = Assign, IDY = left side
            
            // Add right side (or BinOp) as second child
            LDA rhsExprNodeL
            STA ZP.IDYL
            LDA rhsExprNodeH
            STA ZP.IDYH
            
            AST.AddChild(); // IDX = Assign, IDY = right side
            
            // Return Assign node in IDY
            AST.IDXToIDY();
            
            // Clear our work nodes (so they don't get dispose)
            STZ rhsExprNodeL
            STZ rhsExprNodeH
            
            SEC
            break;
        } // single exit
    }
    
    // Start a binary operation: consume the operator, create its BinOp node, left operand as first child
    // Input: A = BinOpType, IDY = left operand
    // Output: C set and IDX = the BinOp node, C clear on an error (shown)
    binaryLeft()
    {
        PHA
        consume();  // Consume the operator
        if (NC) { PLA return; }
        
        // Create BinOp node
        LDA # AST.NodeType.BinOp
        AST.CreateNode();  // -> IDX
        PLA
        if (NC) { return; }
        
        // Set operator type
        LDY #AST.iBinOp
        STA [ZP.IDX], Y
        
        // Add left operand as first child
        AST.AddChild();  // IDX = BinOp, IDY = left
        SEC
    }
    
    // Finish a binary operation after its right operand was parsed
    // Input: C = the right operand's result, IDX = the BinOp node, IDY = right operand
    // Output: C set and IDY = the BinOp node (for the next, left-associative, operator);
    //         C clear with the BinOp node freed on an error
    binaryRight()
    {
        if (NC)
        {
            AST.FreeNode();
            CLC
            return;
        }
        // Add right operand as second child
        AST.AddChild();  // IDX = BinOp, IDY = right
        
        // Move BinOp to IDY for next iteration (left-associative)
        AST.IDXToIDY();
        SEC
    }
    
    // Parse logical OR expressions (||)
    parseLogicalOr() // -> IDY
    {
        parseLogicalAnd(); // Parse left side -> IDY
        if (NC) { return; }
        
        loop
        {
            LDA currentToken
            CMP #Token.LogicalOr
            if (NZ) 
            { 
                SEC
                break;  // Not ||, return what we have
            }
            
            LDA #BinOpType.LogicalOr
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseLogicalAnd();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    parseBitwiseOr()  // -> IDY
    {
        parseBitwiseXor();  // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            CMP # Token.BitwiseOr    // Assuming you have Token.BitwiseOr for '|'
            if (NZ)
            {
                SEC
                break;  // Not |, return what we have
            }
            
            LDA #BinOpType.BitwiseOr
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseBitwiseXor();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    // ^: between | and & (C's precedence)
    parseBitwiseXor()  // -> IDY
    {
        parseBitwiseAnd();  // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            CMP # Token.BitwiseXor
            if (NZ)
            {
                SEC
                break;  // Not ^, return what we have
            }
            
            LDA #BinOpType.BitwiseXor
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseBitwiseAnd();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    parseBitwiseAnd()  // -> IDY
    {
        parseEquality();  // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            CMP # Token.BitwiseAnd    // Single & for bitwise AND
            if (NZ)
            {
                SEC
                break;  // Not &, return what we have
            }
            
            LDA #BinOpType.BitwiseAnd
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseEquality();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    // Parse logical AND expressions (&&)
    parseLogicalAnd() // -> IDY
    {
        parseBitwiseOr(); // Parse left side -> IDY
        if (NC) { return; }
        
        loop
        {
            LDA currentToken
            CMP #Token.LogicalAnd
            if (NZ) 
            { 
                SEC
                break;  // Not &&, return what we have
            }
            
            LDA #BinOpType.LogicalAnd
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseBitwiseOr();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    // Parse assignment expressions (right-associative)
    parseAssignment() // -> IDY
    {
        // Parse left side
        parseLogicalOr(); // -> IDY
        if (NC) { return; }
        
        // Save current exprNode state
        LDA exprNodeH
        PHA
        LDA exprNodeL
        PHA
        LDA rhsExprNodeH
        PHA
        LDA rhsExprNodeL
        PHA
        LDA binOp
        PHA
        
        STZ rhsExprNodeL
        STZ rhsExprNodeH
        
        // Save left side
        LDA ZP.IDYL
        STA exprNodeL
        LDA ZP.IDYH
        STA exprNodeH
       
        // Check for assignment operator
        LDA currentToken
        switch (A)
        {
            case Token.Assign:
            {
                LDA # BinOpType.None
                STA binOp
                parseAssignmentOperator();    
            }
            case Token.PlusAssign:
            {
                LDA # BinOpType.Add
                STA binOp
                parseAssignmentOperator();    
            }
            case Token.MinusAssign:
            {
                LDA # BinOpType.Sub
                STA binOp
                parseAssignmentOperator();    
            }
            case Token.ShlAssign:
            {
                LDA # BinOpType.Shl
                STA binOp
                parseAssignmentOperator();    
            }
            case Token.ShrAssign:
            {
                LDA # BinOpType.Shr
                STA binOp
                parseAssignmentOperator();    
            }
            default:
            {
                // No assignment - return what we have
                SEC
            }
        }
        
        // Clean up on error
        LDA rhsExprNodeL
        ORA rhsExprNodeH
        if (NZ)
        {
            LDA rhsExprNodeL
            STA ZP.IDXL
            LDA rhsExprNodeH
            STA ZP.IDXH
            AST.FreeNode();
            CLC
        }
        
        // Restore state
        PLA
        STA binOp
        PLA
        STA rhsExprNodeL
        PLA
        STA rhsExprNodeH
        PLA
        STA exprNodeL
        PLA
        STA exprNodeH
    }
    
    
    // Parse equality operators (==, !=)
    parseEquality() // -> IDY
    {
        parseRelational(); // Parse left side -> IDY
        if (NC) { return; }
        
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.Equal:    // ==
                {
                    LDA #BinOpType.EQ
                }
                case Token.NotEqual: // !=
                {
                    LDA #BinOpType.NE
                }
                default:
                {
                    SEC
                    break;  // Not ==, !=, return what we have
                }
            }
            
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseRelational();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
       
    // Parse relational operators (<, >, <=, >=)
    // Parse relational operators (<, >, <=, >=)
    parseRelational() // -> IDY
    {
        parseShift(); // Parse left side -> IDY
        if (NC) { return; }
        
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.Less:         // 
                {
                    LDA #BinOpType.LT
                }
                case Token.Greater:      // >
                {
                    LDA #BinOpType.GT
                }
                case Token.LessEqual:    // <=
                {
                    LDA #BinOpType.LE
                }
                case Token.GreaterEqual: // >=
                {
                    LDA #BinOpType.GE
                }
                default:
                {
                    SEC
                    break;  // Not a relational operator, return what we have
                }
            }
            
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseShift();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    // Parse shift operators (<<, >>): between relational and additive (C's precedence)
    parseShift() // -> IDY
    {
        parseAdditive(); // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.ShiftLeft:
                {
                    LDA #BinOpType.Shl
                }
                case Token.ShiftRight:
                {
                    LDA #BinOpType.Shr
                }
                default:
                {
                    SEC
                    break;  // Not << or >>, return what we have
                }
            }
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseAdditive();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    parseAdditive()  // -> IDY
    {
        parseMultiplicative();  // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.Plus:
                {
                    LDA #BinOpType.Add
                }
                case Token.Minus:
                {
                    LDA #BinOpType.Sub
                }
                default:
                {
                    SEC
                    break;  // Not +/-, return what we have
                }
            }
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseMultiplicative();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    // Parse multiplicative operators (*, /, %)
    parseMultiplicative() // -> IDY
    {
        parseUnary();  // Parse left side -> IDY
        if (NC) { return; }
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.Star:
                {
                    LDA # BinOpType.Mul
                }
                case Token.Slash:
                {
                    LDA # BinOpType.Div
                }
                case Token.Percent:
                {
                    LDA # BinOpType.Mod
                }
                default:
                {
                    SEC
                    break;  // Not * / %, return what we have
                }
            }
            binaryLeft();          // consume the operator; IDX = a BinOp node with left child IDY
            if (NC) { break; }
            AST.PushIdx();
            parseUnary();  // right operand -> IDY
            AST.PopIdx();
            binaryRight();         // IDY = the BinOp node (left-associative), or it is freed (NC)
            if (NC) { break; }
        } // loop
    }
    
    
    // Parse unary expression: ("-" | "+" | "!" | "*")* <postfix>
    // Output: IDY = expression node, C = success
    parseUnary() // -> IDY
    {
        // Check for unary operators
        LDA currentToken
        switch (A)
        {
            case Token.Minus:
            {
                LDA # AST.UnaryOpType.Minus
                PHA
                consume(); // Move past minus
                
                // Recursively parse the operand
                parseUnary();
                if (NC) 
                { 
                    PLA  // Clean up stack
                    return; 
                }
            }
            case Token.Not:
            {
                LDA # AST.UnaryOpType.Not
                PHA
                consume(); // Move past !
                parseUnary();
                if (NC)
                {
                    PLA
                    return;
                }
            }
            case Token.Tilde:
            {
                consume(); // Move past ~
                if (NC) { return; }
                parseUnary();
                if (NC) { return; }
                bitNot();  // x ^ -1
                return;
            }
            case Token.Plus:
            {
                consume(); // Move past plus
                // Just parse the operand - unary plus is a no-op
                parseUnary();
                return;
            }
            case Token.Star:  // Dereference operator
            {
                LDA # AST.UnaryOpType.Dereference
                PHA
                consume(); // Move past *
                
                // Recursively parse the operand (allows *(*ptr) etc.)
                parseUnary();
                if (NC) 
                { 
                    PLA  // Clean up stack
                    return; 
                }
            }
            default:
            {
                // Not a unary operator, parse postfix
                parsePostfix();
                return;
            }
        }
        
        // We have a unary minus - create the node
        // Operand already in IDY, operator type on stack
        
        // Save the operand expression
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        
        loop
        {
            // Create UnaryOp node
            LDA #AST.NodeType.UnaryOp
            AST.CreateNode(); // -> IDX
            if (NC) 
            { 
                PLA
                PLA
                PLA
                break; 
            }
            
            // Restore operand to IDY
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            
            // Set the operator type
            PLA
            LDY #AST.iUnaryOp
            STA [ZP.IDX], Y
            
            // Add operand as child
            AST.AddChild(); // IDX = UnaryOp, IDY = operand
            if (NC) { break; }
            
            // Move UnaryOp to IDY for return
            AST.IDXToIDY();
            
            SEC
            break;
        }
    }
    
    // Input: A = PostfixOpType, IDY = expression to apply postfix to
    // Output: IDY = PostfixOp node
    parsePostfixOperator() // -> IDY
    {
        // Save operator type
        PHA
        
        // Save the expression
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        
        loop
        {
            // Create PostfixOp node
            LDA #AST.NodeType.PostfixOp
            AST.CreateNode(); // -> IDX
            if (NC) 
            { 
                PLA
                PLA
                PLA
                break; 
            }
            
            // Restore expression as IDY
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            
            // Set the operator type
            PLA  // Get operator type
            LDY #AST.iPostfixOp
            STA [ZP.IDX], Y
            
            // Add expression as child of PostfixOp
            AST.AddChild(); // IDX = PostfixOp, IDY = expression
            
            // Move PostfixOp to IDY for return
            AST.IDXToIDY();
            
            consume(); // Move past ++ or --
            SEC
            break;
        }
    }
    
    // Parse array subscript: buffer[index] -> *(buffer + index)
    // Input: IDY = array/pointer expression
    // Output: IDY = dereferenced subscript expression, C set on success
    parseArraySubscript() // -> IDY
    {
        LDA exprNodeL
        PHA
        LDA exprNodeH
        PHA
        LDA indexExprNodeL
        PHA
        LDA indexExprNodeH
        PHA
        
        // Save array/pointer expression
        LDA ZP.IDYL
        STA exprNodeL
        LDA ZP.IDYH
        STA exprNodeH
        
        loop
        {
            consume();  // Skip '['
            if (NC) { break; }
            
            // Parse index expression
            parseExpression(); // -> IDY (index)
            if (NC) { break; }
            
            // Save index expression
            LDA ZP.IDYL
            STA indexExprNodeL
            LDA ZP.IDYH
            STA indexExprNodeH  // Fixed typo - was indexExprNodeL
            
            // Expect ']'
            LDA #Token.RightBracket
            expect();
            if (NC) 
            { 
                break; 
            }
            
            // Create BinOp(Add) for (buffer + index)
            LDA #AST.NodeType.BinOp
            AST.CreateNode(); // -> IDX
            if (NC) 
            { 
                break; 
            }
            
            // Set operator to Add
            LDY #AST.iBinOp
            LDA #AST.BinOpType.Add
            STA [ZP.IDX], Y
            
            // Add array/pointer as left operand
            LDA exprNodeL  // Use saved value instead of stack-relative
            STA ZP.IDYL
            LDA exprNodeH
            STA ZP.IDYH
            AST.AddChild(); // IDX = BinOp, IDY = buffer
            
            // Add index as right operand
            LDA indexExprNodeL
            STA ZP.IDYL
            LDA indexExprNodeH
            STA ZP.IDYH
            AST.AddChild(); // IDX = BinOp, IDY = index
            
            // Save BinOp
            AST.IDXToIDY();
            
            // Create UnaryOp(Dereference)
            LDA #AST.NodeType.UnaryOp
            AST.CreateNode(); // -> IDX
            if (NC) 
            { 
                break; 
            }
            
            // Set operator to Dereference
            LDY #AST.iUnaryOp
            LDA #UnaryOpType.Dereference
            STA [ZP.IDX], Y
            
            // Add BinOp as child
            AST.AddChild(); // IDX = UnaryOp, IDY = BinOp
            
            // Move result to IDY
            AST.IDXToIDY();
            
            SEC
            break;
        } // single exit
        
        PLA
        STA indexExprNodeH
        PLA
        STA indexExprNodeL
        PLA
        STA exprNodeH
        PLA
        STA exprNodeL
    }
    
    // Parse postfix expressions (function calls, array indexing, etc.)
    parsePostfix() // -> IDY
    {
        // Start with a primary
        parsePrimary(); // -> IDY
        if (NC) { return; }
        
        // Check for postfix operators
        loop
        {
            LDA currentToken
            switch (A)
            {
                case Token.LeftParen:
                {
                    // Convert to function call
                    parseCallExpression(); // -> IDY (uses IDY as the identifier)
                    if (NC) { break; }
                    // Continue checking for more postfix ops
                    continue;
                }
                case Token.Increment: // ++
                {
                    LDA #PostfixOpType.Increment
                    parsePostfixOperator(); // -> IDY
                    if (NC) { break; }
                }
                case Token.Decrement: // --
                {
                    LDA #PostfixOpType.Decrement
                    parsePostfixOperator(); // -> IDY
                    if (NC) { break; }
                }
                case Token.LeftBracket:  // Array subscript
                {
                    parseArraySubscript(); // IDY = array -> IDY = *(array + index)
                    if (NC) { return; }
                }
            }
            SEC
            break;  // No more postfix operators
        }
    }
    
    // Parse primary expressions (literals, identifiers, parenthesized)
    // An integer or float literal (A = AST.NodeType.IntLit or FloatLit): its 4 bytes from the
    // token. -> IDY
    literal32()
    {
        AST.CreateNode(); // -> IDX (A = the node type)
        if (NC) { return; }
        
        // Save the node
        AST.PushIdx();
        
        // Allocate 4 bytes for the 32-bit value
        LDA # 4
        STA ZP.ACCL
        STZ ZP.ACCH
        Tree.Alloc(); // -> IDX
        if (NC)
        {
            AST.PopIdx();
            AST.FreeNode();
            LDA # Error.OutOfMemory
            Errors.ShowLine();
            return;
        }
        
        // Copy the 32-bit value from TokenBuffer to allocated memory
        LDY #0
        LDA [Lexer.TokenBuffer], Y
        STA [ZP.IDX], Y
        INY
        LDA [Lexer.TokenBuffer], Y
        STA [ZP.IDX], Y
        INY
        LDA [Lexer.TokenBuffer], Y
        STA [ZP.IDX], Y
        INY
        LDA [Lexer.TokenBuffer], Y
        STA [ZP.IDX], Y
        
        // Store pointer in ACC for SetData
        LDA ZP.IDXL
        STA ZP.ACCL
        LDA ZP.IDXH
        STA ZP.ACCH
        
        // Restore node and set data pointer
        AST.PopIdx();
        AST.SetData(); // IDX[iData] = ACC (pointer to 4-byte value)
        
        // Move to IDY for return
        AST.IDXToIDY();
        
        consume();  // Move past the literal
        SEC
    }

    parsePrimary() // -> IDY
    {
        LDA currentToken
        switch (A)
        {
            case Token.Null:
            {
                // Create IntLit node with value 0
                LDA #AST.NodeType.IntLit
                AST.CreateNode(); // -> IDX
                
                // Save the node
                AST.PushIdx();
                
                // Allocate 4 bytes for the 32-bit value
                LDA # 4
                STA ZP.ACCL
                STZ ZP.ACCH
                Tree.Alloc(); // -> IDX
                if (NC)
                {
                    AST.PopIdx();
                    AST.FreeNode();
                    LDA # Error.OutOfMemory
                    Errors.ShowLine();
                    return;
                }
                
                // Copy the 32-bit value from TokenBuffer to allocated memory
                LDY #0
                LDA #0
                STA [ZP.IDX], Y
                INY
                STA [ZP.IDX], Y
                INY
                STA [ZP.IDX], Y
                INY
                STA [ZP.IDX], Y
                
                // Store pointer in ACC for SetData
                LDA ZP.IDXL
                STA ZP.ACCL
                LDA ZP.IDXH
                STA ZP.ACCH
                
                // Restore node and set data pointer
                AST.PopIdx();
                AST.SetData(); // IDX[iData] = ACC (pointer to 4-byte value)
                
                // Move to IDY for return
                AST.IDXToIDY();
                
                consume();
                SEC
            }
            case Token.CharLiteral:
            {
                // Create CharLit node
                LDA #AST.NodeType.CharLit
                AST.CreateNode(); // -> IDX
                if (NC) { return; }
                
                // Save the node
                AST.PushIdx();
                
                // Allocate 1 byte for the character value
                LDA #1
                STA ZP.ACCL
                STZ ZP.ACCH
                Tree.Alloc(); // -> IDX
                if (NC)
                {
                    AST.PopIdx();
                    AST.FreeNode();
                    LDA # Error.OutOfMemory
                    Errors.ShowLine();
                    return;
                }
                
                // Copy the character from TokenBuffer to allocated memory
                LDY #0
                LDA [Lexer.TokenBuffer], Y
                STA [ZP.IDX], Y
                
                // Store pointer in ACC for SetData
                LDA ZP.IDXL
                STA ZP.ACCL
                LDA ZP.IDXH
                STA ZP.ACCH
                
                // Restore node and set data pointer
                AST.PopIdx();
                AST.SetData(); // IDX[iData] = ACC (pointer to 1-byte value)
                
                // Move to IDY for return
                AST.IDXToIDY();
                
                consume();  // Move past the literal
                SEC
            }
            case Token.IntegerLiteral:
            {
                LDA #AST.NodeType.IntLit
                literal32();
            }
            case Token.FloatLiteral:
            {
                LDA #AST.NodeType.FloatLit
                literal32();
            }
            
            case Token.StringLiteral:
            {
                // Create StringLit node
                LDA #AST.NodeType.StringLit
                AST.CreateNode(); // -> IDX
                if (NC) { return; }
                
                LDY # AST.iStrFlags
                LDA # StringType.Normal
                STA [ZP.IDX], Y
                
                // Copy string data
                copyTokenString(); // -> STR
                if (NC)
                {
                    return;
                }
                
                // Move STR to ACC for SetData
                LDA ZP.STRL
                STA ZP.ACCL
                LDA ZP.STRH
                STA ZP.ACCH
                
                AST.SetData(); // IDX[iData] = ACC
                
                // Move to IDY for return
                AST.IDXToIDY();
                
                consume();  // Move past the literal
                SEC
            }
            
            case Token.Identifier:
            {
                // Create Identifier node
                LDA #AST.NodeType.Identifier
                AST.CreateNode(); // -> IDX
                if (NC) { return; }
                
                // Copy identifier name
                internName(); // -> STR
                if (NC)
                {
                    return;
                }
                
                // Move STR to ACC for SetData
                LDA ZP.STRL
                STA ZP.ACCL
                LDA ZP.STRH
                STA ZP.ACCH
                
                AST.SetData(); // IDX[iData] = ACC
                
                // Move to IDY for return
                AST.IDXToIDY();
                consume();  // Move past identifier
                SEC
            }
            
            case Token.LeftParen:
            {
                consume();  // Skip '('
                if (NC) { return; }
                
                parseExpression(); // -> IDY (recursive)
                if (NC) { return; }
                
                // Expect ')'
                LDA #Token.RightParen
                expect();
            }
            
            default:
            {
#ifdef DEBUG
LDA #'p' Print.Char();
#endif            
                // Unexpected token
                LDA #Error.SyntaxError
                Errors.ShowLine();
                CLC
            }
        }
    }
    
    // Parse function call (when we've seen identifier followed by '(')
    // Input: IDY = identifier node
    // Output: IDY = CallExpr node
    parseCallExpression() // -> IDY
    {
        // At this point, currentToken should be '(' and IDY has the identifier
        LDA currentToken
        CMP #Token.LeftParen
        if (NZ)
        {
            // Not a function call, just return the identifier
            SEC
            return;
        }
        
        consume();  // Skip '('
        if (NC) { return; }
        
        LDA exprNodeH
        PHA
        LDA exprNodeL
        PHA
        
        STZ exprNodeH
        STZ exprNodeL
        
        loop
        {
            // Create CallExpr node
            LDA #AST.NodeType.CallExpr
            AST.CreateNode(); // -> IDX
            if (NC) { break; }
            
            // Save call node
            LDA ZP.IDXL
            STA exprNodeL
            LDA ZP.IDXH
            STA exprNodeH
        
            // Add identifier as first child of CallExpr
            AST.AddChild(); // IDX = CallExpr, IDY = identifier
        
            // Parse arguments
            LDA currentToken
            CMP #Token.RightParen
            if (NZ)  // Has arguments
            {
                loop
                {
                    parseExpression(); // -> IDY
                    if (NC)
                    {
                        break;
                    }
                    
                    // Restore CallExpr to IDX
                    LDA exprNodeH
                    STA ZP.IDXH
                    LDA exprNodeL
                    STA ZP.IDXL
                
                    // Add argument as child
                    AST.AddChild(); // IDX = CallExpr, IDY = argument
                
                    
                    // Check for comma
                    LDA currentToken
                    CMP #Token.Comma
                    if (Z)
                    {
                        consume();
                        if (NC) { break; }
                        continue;
                    }
                    break;
                } // argument loop
                if (NC) { break; }
            } // arguments
            
            // Expect ')'
            LDA #Token.RightParen
            expect();
            if (NC) { break; }
        
            // Return CallExpr in IDY
            LDA exprNodeL
            STA ZP.IDYL
            LDA exprNodeH
            STA ZP.IDYH
            
            STZ exprNodeL
            STZ exprNodeH
            
            SEC
            break;
        } // single exit
        
        LDA exprNodeL
        ORA exprNodeH
        if (NZ)
        {
            // not an ideal exit
            LDA exprNodeL
            STA ZP.IDXL
            LDA exprNodeH
            STA ZP.IDXH
            AST.FreeNode();
            CLC
        }
        
        PLA
        STA exprNodeL
        PLA
        STA exprNodeH
    }
    
       
    // ---- switch and ~ (Docs/CC.md, "switch")
    //
    // A switch becomes an if chain in a loop that runs once (cc2 knows no switch):
    //     switch (e) { case 1: case 2: A; break; case 3: B; default: C; }
    // is, with t a temporary (e itself when e is a variable) and f a flag (only if a segment
    // falls into the next, or a continue is in it):
    //     { t = e; f = 0;
    //       for (;;) { if (t == 1 || t == 2) { A; break; }
    //                  if (t == 3) { f = 1; B; }
    //                  { C; }                      (default, last: reached only if nothing matched)
    //                  break; } }
    // A segment (its labels, then its statements) that follows one that may fall into it is
    // tested as f || ...; a default with cases after it as !(t == those). break leaves the
    // loop; a continue (not in a loop in the switch) is { f = 2; break; }, and the loop is
    // followed by if (f == 2) continue;. The temporaries are locals at the function's start,
    // named 1t and 1f and the switch's number in two letters (no C name starts with a digit);
    // t's type is e's (Signs).

    const byte swFlagL  = 0x90;     // the switch's flag's name (0: not in a switch, or in a loop in one)
    const byte swFlagH  = 0x91;
    const byte swCont   = 0x92;     // not zero: a continue in it was made f = 2; break;
    const byte swTL     = 0x93;     // the name its tests compare: e's, or its temporary's
    const byte swTH     = 0x94;
    const uint swBody   = 0x95;     // the loop's body: the segments (If nodes); e at its bytes 7-8
    const byte swBodyL  = 0x95;
    const byte swBodyH  = 0x96;
    const uint swSeg    = 0x97;     // the segment being parsed (labels, statements); then the result
    const byte swSegL   = 0x97;
    const byte swSegH   = 0x98;     // (0x90-0x98: kept for an outer switch while one is parsed)
    const byte swCount  = 0x99;     // the switches so far: their temporaries' names
    const byte swDeclsL = 0x9A;     // the function's temporaries: VarDecls, chained by iNext
    const byte swDeclsH = 0x9B;
    const uint swA      = 0x9C;     // a left side, a condition
    const byte swAL     = 0x9C;
    const byte swAH     = 0x9D;
    const byte swBL     = 0x9E;
    const byte swBH     = 0x9F;
    const byte swFalls  = 0xA0;     // building: the segment before may fall into this one
    const byte swNeedF  = 0xA1;     // building: the flag is used
    const byte swPendL  = 0xA2;     // the continue a switch's end made (0: none)
    const byte swPendH  = 0xA3;

    // ~x: x ^ -1 (as an int, or as a long for a long x; a char's is an int, as C's)
    // Input: IDY = x. Output: IDY = the BinOp, C clear on no memory (shown)
    bitNot()
    {
        LDA ZP.IDYL
        STA swAL
        LDA ZP.IDYH
        STA swAH
        LDA swAL
        PHA
        LDA swAH
        PHA
        LDA #1
        LDX #AST.NodeType.IntLit
        newLit();                   // IDY = 1
        if (NC) { PLA PLA return; }
        LDA #AST.NodeType.UnaryOp
        AST.CreateNode();           // IDX = -1 (Minus is 0)
        if (C) { AST.AddChild(); AST.IDXToIDY(); }
        PLA
        STA swAH
        PLA
        STA swAL
        if (NC) { return; }
        LDA #AST.BinOpType.BitwiseXor
        newBin();
    }

    // IDY = a new BinOp A of swA (left) and IDY (right). C clear on no memory (shown). Munts: IDX
    newBin()
    {
        PHA
        LDA #AST.NodeType.BinOp
        AST.CreateNode();           // IDX (IDY kept)
        PLA
        if (NC) { return; }
        LDY #AST.iBinOp
        STA [ZP.IDX], Y
        twoChildren();
    }

    // IDX gets the children swA and IDY; IDY = IDX, C set
    twoChildren()
    {
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        LDA swAL
        STA ZP.IDYL
        LDA swAH
        STA ZP.IDYH
        AST.AddChild();
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        AST.AddChild();
        AST.IDXToIDY();
        SEC
    }

    // IDY = the statement swA = IDY;. C clear on no memory (shown). Munts: IDX
    assignTo()
    {
        LDA #AST.NodeType.Assign
        AST.CreateNode();
        if (NC) { return; }
        twoChildren();
        LDA #AST.NodeType.ExprStmt
        AST.CreateNode();
        if (NC) { return; }
        AST.AddChild();
        AST.IDXToIDY();
        SEC
    }

    // IDY = a new literal of A (0..255): X = AST.NodeType.IntLit or CharLit (its value 4
    // bytes either way). C clear on no memory (shown). Munts: IDX
    newLit()
    {
        PHA
        TXA
        AST.CreateNode();           // IDX
        if (NC) { PLA return; }
        AST.PushIdx();
        LDA #4
        STA ZP.ACCL
        STZ ZP.ACCH
        Tree.Alloc();          // IDX = its value (zeroed)
        if (NC) { PLA PLA PLA Errors.OutOfMemory(); return; }
        TSX
        LDA 0x0103, X               // (0x0101-2: the node)
        STA [ZP.IDX]
        LDA ZP.IDXL
        STA ZP.ACCL
        LDA ZP.IDXH
        STA ZP.ACCH
        AST.PopIdx();
        AST.SetData();
        PLA
        AST.IDXToIDY();
        SEC
    }

    // IDY = a new Identifier named STR. C clear on no memory (shown). Munts: IDX
    newIdent()
    {
        LDA #AST.NodeType.Identifier
        AST.CreateNode();
        if (NC) { return; }
        AST.SetDataSTR();
        AST.IDXToIDY();
        SEC
    }

    // IDY = an Identifier of the name the switch tests (tIdent), or of its flag (fIdent)
    tIdent()
    {
        LDA swTL
        STA ZP.STRL
        LDA swTH
        STA ZP.STRH
        newIdent();
    }
    fIdent()
    {
        LDA swFlagL
        STA ZP.STRL
        LDA swFlagH
        STA ZP.STRH
        newIdent();
    }

    // IDY = the statement f = A;. C clear on no memory (shown). Munts: IDX
    setFlag()
    {
        PHA
        fIdent();
        PLX
        if (NC) { return; }
        LDA ZP.IDYL
        STA swAL
        LDA ZP.IDYH
        STA swAH
        TXA
        LDX #AST.NodeType.CharLit
        newLit();
        if (NC) { return; }
        assignTo();
    }

    // STR = the name 1A + two letters for swCount (A = 't' or 'f'), kept in Tree.names. Uses
    // the token buffer: the current token must not need it. C clear on no memory (shown)
    swName()
    {
        LDY #1
        STA [Lexer.TokenBuffer], Y
        LDA #'1'
        STA [Lexer.TokenBuffer]
        LDA swCount
        LSR A
        LSR A
        LSR A
        LSR A
        CLC
        ADC #'a'
        INY
        STA [Lexer.TokenBuffer], Y
        LDA swCount
        AND #0x0F
        CLC
        ADC #'a'
        INY
        STA [Lexer.TokenBuffer], Y
        LDA #0
        INY
        STA [Lexer.TokenBuffer], Y
        internName();
    }

    // A temporary: a VarDecl named STR of type A, first in swDecls. Out: IDX = it, C clear on
    // no memory (shown)
    newDecl()
    {
        PHA
        newIdent();                 // IDY
        if (NC) { PLA return; }
        LDA #AST.NodeType.VarDecl
        AST.CreateNode();           // IDX (a local: VarScope.Local is 0)
        PLA
        if (NC) { return; }
        LDY #AST.iVarType
        STA [ZP.IDX], Y
        AST.AddChild();
        LDY #AST.iNext
        LDA swDeclsL
        STA [ZP.IDX], Y
        INY
        LDA swDeclsH
        STA [ZP.IDX], Y
        LDA ZP.IDXL
        STA swDeclsL
        LDA ZP.IDXH
        STA swDeclsH
        SEC
    }

    // The function body in IDY gets the switches' temporaries (swDecls) at its start.
    // Preserves: IDY
    declsFirst()
    {
        LDA swDeclsH
        if (Z) { return; }
        LDA swDeclsL
        STA ZP.IDXL
        LDA swDeclsH
        STA ZP.IDXH
        loop
        {
            LDY #(AST.iNext + 1)
            LDA [ZP.IDX], Y
            if (Z) { break; }       // (a node is never in page 0)
            LDY #AST.iNext
            AST.FollowIDX();
        }
        LDY #AST.iChild
        LDA [ZP.IDY], Y
        LDY #AST.iNext
        STA [ZP.IDX], Y
        LDY #(AST.iChild + 1)
        LDA [ZP.IDY], Y
        LDY #(AST.iNext + 1)
        STA [ZP.IDX], Y
        LDY #AST.iChild
        LDA swDeclsL
        STA [ZP.IDY], Y
        INY
        LDA swDeclsH
        STA [ZP.IDY], Y
        STZ swDeclsL
        STZ swDeclsH
    }

    // The Continue in IDY, in a switch (not in a loop in it), becomes { f = 2; break; } in place
    // (and swCont is set). Preserves: IDY. C clear on no memory (shown)
    switchContinue()
    {
        LDA #1
        STA swCont
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        LDA #2
        setFlag();                  // IDY
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (NC) { return; }
        LDA #AST.NodeType.CompoundStmt
        STA [ZP.IDX]
        AST.AddChild();
        AST.PushIdx();
        LDA #AST.NodeType.Break
        AST.CreateNode();
        if (C) { AST.IDXToIDY(); }
        AST.PopIdx();
        if (NC) { return; }
        AST.AddChild();
        AST.IDXToIDY();
        SEC
    }

    // IDX = the statements of the segment being parsed (its second child)
    segBody()
    {
        LDA swSegL
        STA ZP.IDXL
        LDA swSegH
        STA ZP.IDXH
        LDY #AST.iChild
        AST.FollowIDX();
        LDY #AST.iNext
        AST.FollowIDX();
    }

    // case e: or default: the segment for it (a new one unless the current has no statements
    // yet). C clear on an error (shown)
    swLabel()
    {
        LDA swSegH
        if (NZ)
        {
            segBody();
            LDY #(AST.iChild + 1)
            LDA [ZP.IDX], Y
        }
        else
        {
            LDA #1                  // none yet
        }
        if (NZ)
        {
            // a new segment: an If (labels, statements), in the loop's body
            LDA #AST.NodeType.CompoundStmt
            AST.CreateNode();       // its labels
            if (NC) { return; }
            AST.IDXToIDY();
            LDA #AST.NodeType.If
            AST.CreateNode();
            if (NC) { return; }
            AST.AddChild();
            LDA ZP.IDXL
            STA swSegL
            LDA ZP.IDXH
            STA swSegH
            LDA #AST.NodeType.CompoundStmt
            AST.CreateNode();       // its statements
            if (NC) { return; }
            AST.IDXToIDY();
            LDA swSegL
            STA ZP.IDXL
            LDA swSegH
            STA ZP.IDXH
            AST.AddChild();
            AST.IDXToIDY();
            LDA swBodyL
            STA ZP.IDXL
            LDA swBodyH
            STA ZP.IDXH
            AST.AddChild();
        }
        LDA currentToken
        PHA
        consume();
        PLA
        if (NC) { return; }
        CMP #Token.Case
        if (Z)
        {
            parseExpression();      // IDY = its value
            if (NC) { return; }
            LDA swSegL
            STA ZP.IDXL
            LDA swSegH
            STA ZP.IDXH
            LDY #AST.iChild
            AST.FollowIDX();
            AST.AddChild();
        }
        else
        {
            LDA #1
            LDY #7
            STA [swSeg], Y          // the default (an If's byte 7, not used otherwise)
        }
        LDA #Token.Colon
        expect();
    }

    // swA = swA || (t == IDY), or t == IDY if swA is 0. C clear on no memory (shown). Munts: IDX
    orLabel()
    {
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        LDA swAL
        PHA
        LDA swAH
        PHA
        tIdent();
        if (NC) { PLA PLA PLA PLA return; }
        LDA ZP.IDYL
        STA swAL
        LDA ZP.IDYH
        STA swAH
        PLA
        STA swBH
        PLA
        STA swBL
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        LDA #AST.BinOpType.EQ
        newBin();
        if (NC) { return; }
        LDA swBH
        if (NZ)
        {
            STA swAH
            LDA swBL
            STA swAL
            LDA #AST.BinOpType.LogicalOr
            newBin();
            if (NC) { return; }
        }
        LDA ZP.IDYL
        STA swAL
        LDA ZP.IDYH
        STA swAH
        SEC
    }

    // swA = the labels from IDX on, each t == label, ORed in: X = 0 takes each out of its list
    // (its own segment's), else they stay (a default's, from the segments after it, which take
    // them out later: a label is then in two conditions). C clear on no memory (shown)
    orLabels()
    {
        loop
        {
            LDA ZP.IDXH
            if (Z) { SEC break; }
            AST.IDXToIDY();
            LDY #AST.iNext
            AST.FollowIDX();        // the next label
            PHX
            CPX #0
            if (Z)
            {
                LDA #0
                LDY #AST.iNext
                STA [ZP.IDY], Y
                INY
                STA [ZP.IDY], Y
            }
            AST.PushIdx();
            orLabel();
            AST.PopIdx();
            PLX
            if (NC) { break; }
        }
    }

    // C set if the statements in IDX may end without break or return (an empty list may; a
    // block ends as its last statement does)
    mayFall()
    {
        loop
        {
            LDY #AST.iChild
            AST.FollowIDX();
            LDA #AST.NodeType.Empty     // (none: falls; swFalls and swB: scratch here)
            STA swFalls
            loop
            {
                LDA ZP.IDXH
                if (Z) { break; }
                LDA ZP.IDXL
                STA swBL                // the last one
                LDA ZP.IDXH
                STA swBH
                LDA [ZP.IDX]
                STA swFalls                // and its type
                LDY #AST.iNext
                AST.FollowIDX();
            }
            LDA swFalls
            CMP #AST.NodeType.CompoundStmt
            if (NZ) { break; }
            LDA swBL
            STA ZP.IDXL
            LDA swBH
            STA ZP.IDXH
        }
        CMP #AST.NodeType.Break
        if (Z) { CLC return; }
        CMP #AST.NodeType.Return
        if (Z) { CLC return; }
        SEC
    }

    // The switch's statement from its segments (swBody): IDY. swPend = the Continue its end
    // made (0: none). C clear on no memory (shown)
    swBuild()
    {
        STZ swPendL
        STZ swPendH
        STZ swFalls
        STZ swNeedF
        LDA swBodyL
        STA ZP.IDXL
        LDA swBodyH
        STA ZP.IDXH
        LDY #AST.iChild
        AST.FollowIDX();
        loop
        {
            LDA ZP.IDXH
            if (Z) { break; }
            LDA ZP.IDXL
            STA swSegL
            LDA ZP.IDXH
            STA swSegH
            // its condition (swA; 0: none)
            STZ swAL
            STZ swAH
            LDY #7
            LDA [swSeg], Y
            if (NZ)
            {
                // the default: no case after it matches
                LDA swSegL
                STA ZP.IDXL
                LDA swSegH
                STA ZP.IDXH
                loop
                {
                    LDY #AST.iNext
                    AST.FollowIDX();
                    LDA ZP.IDXH
                    if (Z) { SEC break; }
                    AST.PushIdx();
                    LDY #AST.iChild
                    AST.FollowIDX();    // its labels
                    LDY #AST.iChild
                    AST.FollowIDX();
                    LDX #1
                    orLabels();
                    AST.PopIdx();
                    if (NC) { break; }
                }
                if (NC) { return; }
                LDA swAH
                if (NZ)
                {
                    LDA #AST.NodeType.UnaryOp
                    AST.CreateNode();
                    if (NC) { return; }
                    LDA #AST.UnaryOpType.Not
                    LDY #AST.iUnaryOp
                    STA [ZP.IDX], Y
                    LDA swAL
                    STA ZP.IDYL
                    LDA swAH
                    STA ZP.IDYH
                    AST.AddChild();
                    LDA ZP.IDXL
                    STA swAL
                    LDA ZP.IDXH
                    STA swAH
                }
            }
            else
            {
                LDY #AST.iChild
                LDA [swSeg], Y
                STA ZP.IDXL
                INY
                LDA [swSeg], Y
                STA ZP.IDXH
                LDY #AST.iChild
                AST.FollowIDX();        // its labels
                LDX #0
                orLabels();
                if (NC) { return; }
            }
            // after a segment that may fall into it: f || the condition
            LDA swFalls
            if (NZ)
            {
                LDA swAH
                if (NZ)
                {
                    STA swNeedF
                    LDA swAL
                    PHA
                    LDA swAH
                    PHA
                    fIdent();
                    if (NC) { PLA PLA return; }
                    LDA ZP.IDYL
                    STA swAL
                    LDA ZP.IDYH
                    STA swAH
                    PLA
                    STA ZP.IDYH
                    PLA
                    STA ZP.IDYL
                    LDA #AST.BinOpType.LogicalOr
                    newBin();
                    if (NC) { return; }
                    LDA ZP.IDYL
                    STA swAL
                    LDA ZP.IDYH
                    STA swAH
                }
            }
            // its statements: may they fall into the next segment? Then f = 1 first
            segBody();
            AST.PushIdx();
            mayFall();
            STZ swFalls
            if (C)
            {
                INC swFalls
                LDY #AST.iNext
                LDA [swSeg], Y
                INY
                ORA [swSeg], Y
                if (NZ)
                {
                    STA swNeedF
                    LDA swAL
                    PHA
                    LDA swAH
                    PHA
                    LDA #1
                    setFlag();              // IDY
                    PLA
                    STA swAH
                    PLA
                    STA swAL
                    if (NC) { PLA PLA return; }
                    AST.PeekIdx();          // f = 1; before its first statement
                    LDY #AST.iChild
                    LDA [ZP.IDX], Y
                    LDY #AST.iNext
                    STA [ZP.IDY], Y
                    LDY #(AST.iChild + 1)
                    LDA [ZP.IDX], Y
                    LDY #(AST.iNext + 1)
                    STA [ZP.IDY], Y
                    LDY #AST.iChild
                    LDA ZP.IDYL
                    STA [ZP.IDX], Y
                    INY
                    LDA ZP.IDYH
                    STA [ZP.IDX], Y
                }
            }
            AST.PopIdx();               // its statements
            // the segment: If (condition, statements), or its statements alone
            AST.IDXToIDY();
            LDA swAH
            if (NZ)
            {
                LDY #AST.iNext
                LDA ZP.IDYL
                STA [swA], Y
                INY
                LDA ZP.IDYH
                STA [swA], Y
                LDA swAL
                STA ZP.IDYL
                LDA swAH
                STA ZP.IDYH
            }
            else
            {
                LDA #AST.NodeType.CompoundStmt
                STA [swSeg]
            }
            LDY #AST.iChild
            LDA ZP.IDYL
            STA [swSeg], Y
            INY
            LDA ZP.IDYH
            STA [swSeg], Y
            LDA swSegL
            STA ZP.IDXL
            LDA swSegH
            STA ZP.IDXH
            LDY #AST.iNext
            AST.FollowIDX();
        }
        // the loop: for (;;) { the segments; break; }
        LDA #AST.NodeType.Break
        AST.CreateNode();
        if (NC) { return; }
        AST.IDXToIDY();
        LDA swBodyL
        STA ZP.IDXL
        LDA swBodyH
        STA ZP.IDXH
        AST.AddChild();
        LDA #AST.NodeType.For
        AST.CreateNode();               // (no init, condition or next)
        if (NC) { return; }
        LDA swBodyL
        STA ZP.IDYL
        LDA swBodyH
        STA ZP.IDYH
        AST.AddChild();
        AST.PushIdx();                  // the loop
        LDA #AST.NodeType.CompoundStmt
        AST.CreateNode();               // the statement
        if (NC) { PLA PLA return; }
        LDA ZP.IDXL
        STA swSegL
        LDA ZP.IDXH
        STA swSegH
        // t = e; (its temporary, typed by Signs from e, which its bytes 7-8 point to)
        LDY #7
        LDA [swBody], Y
        STA swAL
        INY
        LDA [swBody], Y
        STA swAH
        LDA #0
        STA [swBody], Y
        DEY
        STA [swBody], Y
        LDA swAH
        if (NZ)
        {
            LDA swTL
            STA ZP.STRL
            LDA swTH
            STA ZP.STRH
            LDA #0
            newDecl();                  // IDX
            if (NC) { PLA PLA return; }
            LDY #7
            LDA swAL
            STA [ZP.IDX], Y
            INY
            LDA swAH
            STA [ZP.IDX], Y
            LDA swAL
            PHA
            LDA swAH
            PHA                         // e
            tIdent();
            if (NC) { PLA PLA PLA PLA return; }
            LDA ZP.IDYL
            STA swAL
            LDA ZP.IDYH
            STA swAH
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            swStmt();                   // t = e;
            if (NC) { PLA PLA return; }
        }
        // f = 0;
        LDA swCont
        ORA swNeedF
        if (NZ)
        {
            LDA swFlagL
            STA ZP.STRL
            LDA swFlagH
            STA ZP.STRH
            LDA #Token.Char
            newDecl();
            if (NC) { PLA PLA return; }
            LDA #0
            setFlag();
            if (NC) { PLA PLA return; }
            swAdd();
        }
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        swAdd();                        // the loop
        // if (f == 2) continue;
        LDA swCont
        if (NZ)
        {
            fIdent();
            if (NC) { return; }
            LDA ZP.IDYL
            STA swAL
            LDA ZP.IDYH
            STA swAH
            LDA #2
            LDX #AST.NodeType.CharLit
            newLit();
            if (NC) { return; }
            LDA #AST.BinOpType.EQ
            newBin();
            if (NC) { return; }
            LDA #AST.NodeType.If
            AST.CreateNode();
            if (NC) { return; }
            AST.AddChild();
            AST.PushIdx();
            LDA #AST.NodeType.Continue
            AST.CreateNode();
            if (C)
            {
                AST.IDXToIDY();
                STA swPendH
                LDA ZP.IDYL
                STA swPendL
            }
            AST.PopIdx();
            if (NC) { return; }
            AST.AddChild();
            AST.IDXToIDY();
            swAdd();
        }
        LDA swSegL
        STA ZP.IDYL
        LDA swSegH
        STA ZP.IDYH
        SEC
    }

    // The statement swA = e (e: what was pushed before the call that called this, now IDY)
    swStmt()
    {
        assignTo();
        if (NC) { return; }
        swAdd();
    }

    // The statement in IDY goes last in the switch's statement (swSeg)
    swAdd()
    {
        LDA swSegL
        STA ZP.IDXL
        LDA swSegH
        STA ZP.IDXH
        AST.AddChild();
        SEC
    }

    // Parse: switch (e) { case c: ... default: ... } -> IDY
    parseSwitch()
    {
        LDX #(swSegH - swFlagL)
        loop
        {
            LDA swFlagL, X
            PHA
            DEX
            if (MI) { break; }
        }
        STZ swCont
        loop
        {
            consume();                  // past 'switch'
            if (NC) { break; }
            LDA #Token.LeftParen
            expect();
            if (NC) { break; }
            parseExpression();          // IDY = e
            if (NC) { break; }
            LDA #Token.RightParen
            CMP currentToken
            if (NZ) { Errors.Expected(); break; }
            LDA ZP.IDYL
            STA swAL
            LDA ZP.IDYH
            STA swAH
            LDA #'f'
            swName();                   // (the current token is ')')
            if (NC) { break; }
            LDA ZP.STRL
            STA swFlagL
            LDA ZP.STRH
            STA swFlagH
            LDA [swA]
            CMP #AST.NodeType.Identifier
            if (Z)
            {
                // a variable (or a constant): tested as it is
                LDY #AST.iData
                LDA [swA], Y
                STA swTL
                INY
                LDA [swA], Y
                STA swTH
                STZ swAL
                STZ swAH
            }
            else
            {
                LDA #'t'
                swName();
                if (NC) { break; }
                LDA ZP.STRL
                STA swTL
                LDA ZP.STRH
                STA swTH
            }
            INC swCount
            consume();                  // past ')'
            if (NC) { break; }
            LDA #Token.LeftBrace
            expect();
            if (NC) { break; }
            LDA #AST.NodeType.CompoundStmt
            AST.CreateNode();
            if (NC) { break; }
            LDA ZP.IDXL
            STA swBodyL
            LDA ZP.IDXH
            STA swBodyH
            LDY #7
            LDA swAL
            STA [swBody], Y             // e, for swBuild (0: none)
            INY
            LDA swAH
            STA [swBody], Y
            STZ swSegL
            STZ swSegH
            loop
            {
                LDA currentToken
                CMP #Token.RightBrace
                if (Z)
                {
                    consume();
                    break;
                }
                CMP #Token.Case
                if (NZ) { CMP #Token.Default }
                if (Z)
                {
                    swLabel();
                    if (NC) { break; }
                    continue;
                }
                LDA swSegH
                if (Z)
                {
                    LDA #Token.Case     // a statement before the first case
                    Errors.Expected();
                    break;
                }
                parseStatement();       // IDY
                if (NC) { break; }
                segBody();
                AST.AddChild();
            }
            if (NC) { break; }
            swBuild();                  // IDY
            break;
        }
        // the outer switch's state back (C and IDY kept)
        LDA #0
        ROL A
        TAY
        LDX #0
        loop
        {
            PLA
            STA swFlagL, X
            INX
            CPX #(swSegH - swFlagL + 1)
            if (Z) { break; }
        }
        TYA
        LSR A
        if (C)
        {
            // the continue its end made: in an outer switch too, one more
            LDA swPendH
            if (NZ)
            {
                LDA swFlagH
                if (NZ)
                {
                    LDA ZP.IDYL
                    PHA
                    LDA ZP.IDYH
                    PHA
                    LDA swPendL
                    STA ZP.IDYL
                    LDA swPendH
                    STA ZP.IDYH
                    switchContinue();
                    PLA
                    STA ZP.IDYH
                    PLA
                    STA ZP.IDYL
                }
            }
        }
    }

    // Main parse function
    Parse()
    {
        STZ swFlagL
        STZ swFlagH
        STZ swCount
        STZ swDeclsL
        STZ swDeclsH
        // Get first token
        consume();
        if (NC) 
        { 
#ifdef DEBUG
LDA #'x' Print.Char();
#endif
            LDA # Error.SyntaxError
            Errors.ShowLine();
            return; 
        }
        
        loop
        {
            // Check for end of file
            LDA currentToken
            CMP #Token.EndOfFile
            if (Z) 
            { 
                SEC  // Success - parsed everything
                break; 
            }
            
            LDA currentToken
            switch (A)
            {
                case Token.Const:
                {
                    consume();  // Move past 'const'
                    if (NC) { break; }
                    parseType();  // Get type in A
                    if (NC) { break; } 
                    parseConstDeclaration();  // A = type, -> IDY
                    if (NC) { break; } 
                    
                    // Add constant to AST root
                    AST.GetRoot(); // -> IDX
                    AST.AddChild(); // IDX = root, IDY = constant
                }
                case Token.Char:
                case Token.Long:
                case Token.Float:
                case Token.FilePtr:
                case Token.Int:
                case Token.Void:
                {
                    parseFunction(); // -> IDY
                    if (NC) { break; }   
                    
                    // Add function (or variable) to AST root
                    AST.GetRoot(); // -> IDX
                    AST.AddChild(); // IDX = root, IDY = function/variable  
                    LDA [ZP.IDY]
                    CMP #AST.NodeType.Function
                    if (Z) { Tree.BodyEnd(); }  // Signs, and persistent again
                }
                default:
                {
                    LDA currentToken
                    Errors.Unexpected();
                    break;
                }
            }
            if (NC) { break; }  // Error occurred
                        
            // Continue looping to parse next function
        } // single exit
    }
}

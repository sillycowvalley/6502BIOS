unit Errors
{
    enum Error
    {
        None = 0,
        SourceNotFound = 0x01,
        SourceLoadingError = 0x02,
        OutOfMemory = 0x03,
        UnexpectedCharacter = 0x04,
        UnterminatedComment = 0x05,
        UnterminatedString = 0x06,
        TokenTooLong = 0x07,
        StringTooLong = 0x08,
        SyntaxError = 0x09,
        UnexpectedFailure = 0x0A,
        
        NoEntryPoint = 0x0B,
        NotImplemented = 0x0C,
        
        TooFewArguments = 0x0D,
        UndefinedIdentifier = 0x0E,
        
        TypeExpected =0x0F,
        VoidFunction = 0x10,
        ExpressionExpected = 0x11,
        UnsupportedFormatter = 0x12,
        UnsupportedLValue = 0x13,
        UnsupportedLocalScope = 0x14,
        BreakOutsideLoop = 0x15,
        ContinueOutsideForLoop = 0x16, // only works in While for now
        
        ByteExpected = 0x17,
        FilenameTooLong = 0x18,
        FileSaveError = 0x19,
    }
    
    const string msgExpected  = "Expected ";
    const string msgUnexpected  = "Unexpected ";
    const string msgError     = "Error: 0x";
    const string expectVoid   = "void";
    const string expectIdent  = "identifier";
    const string msgLine      = "Line ";
    const string msgColon     = ": ";
    
    printErrorLine()
    {
        ErrorFile.Start();              // turbo's error file: this line
        LDA #(msgLine % 256)
        STA ZP.STRL
        LDA #(msgLine / 256)
        STA ZP.STRH
        Print.String();
        
        Shared.MoveAccToTop();
        Long.Print();
        
        LDA #(msgColon % 256)
        STA ZP.STRL
        LDA #(msgColon / 256)
        STA ZP.STRH
        Print.String();
    }
       
    // The program failed: LastError = Failed (the shell prints nothing more; the exit status
    // says so), unless a BIOS error is already there (the shell prints that one).
    Fail()
    {
        LDA ZP.LastError
        if (Z)
        {
            LDA # BIOSInterface.Failed
            STA ZP.LastError
        }
    }

    Show()
    {
        ErrorFile.Start();
        PHA
        
        LDA #(msgError % 256)
        STA ZP.STRL
        LDA #(msgError / 256)
        STA ZP.STRH
        Print.String();
        
        PLA
        Print.Hex(); // error #
        Print.NewLine();
        CLC
    }
    
    ShowLine()
    {
        PHA
        Lexer.GetLineNumber(); // -> ACC
        printErrorLine();
        
        PLA
        Show();
    }
    
    // Show error with specific line number
    // Input: A = error code, line numberfrom AST node in IDX
    ShowIDX()
    {
        PHY
        PHA  // Save error code
        
        LDY #AST.iLineNumber
        LDA [ZP.IDX], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDX], Y
        STA ZP.ACCH
        
        printErrorLine();
        
        PLA
        Show();
        
        PLY
    }
    
    // Show error with specific line number
    // Input: A = error code, line numberfrom AST node in IDY
    ShowIDY()
    {
        PHY
        PHA  // Save error code
        
        LDY #AST.iLineNumber
        LDA [ZP.IDY], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDY], Y
        STA ZP.ACCH
        
        printErrorLine();
        
        PLA
        Show();
        
        PLY
    }
    OutOfMemory()
    {
        LDA # Error.OutOfMemory
        Show();
        CLC
    }
    
    // Helper: print "Expected X" error
    // Input: A = token that was expected
    Expected()
    {
        LDX #(msgExpected % 256)
        LDY #(msgExpected / 256)
        tokenError();
    }
    
    // Helper: print "Unexpected X" error
    // Input: A = token that was expected
    Unexpected()
    {
        CMP #Token.Star
        if (Z)
        {
            LDA #Token.EndOfFile  // shown as '?' here
        }
        LDX #(msgUnexpected % 256)
        LDY #(msgUnexpected / 256)
        tokenError();
    }
    
    // Print "Line n: ", the message at X/Y (low/high) and the token in A
    // Output: C clear
    tokenError()
    {
        PHA
        PHX
        PHY
        
        Lexer.GetLineNumber(); // -> ACC
        printErrorLine();
        
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        Print.String();
        PLA
        
        // A contains the token
        loop
        {
            switch (A)
            {
                case Token.Void:
                {
                    LDA #(expectVoid % 256)
                    STA ZP.STRL
                    LDA #(expectVoid / 256)
                    STA ZP.STRH
                    Print.String();
                    break;
                }
                case Token.Identifier:
                {
                    LDA #(expectIdent % 256)
                    STA ZP.STRL
                    LDA #(expectIdent / 256)
                    STA ZP.STRH
                    Print.String();
                    break;
                }
                case Token.LeftParen:
                {
                    LDA #'('
                }
                case Token.RightParen:
                {
                    LDA #')'
                }
                case Token.LeftBrace:
                {
                    LDA #'{'
                }
                case Token.RightBrace:
                {
                    LDA #'}'
                }
                case Token.Semicolon:
                {
                    LDA #';'
                }
                case Token.Star:
                {
                    LDA #'*'
                }
                default:
                {
                    LDA #'?'
                }
            }
            Print.Char();
            break;
        } // loop
        Print.NewLine();
        CLC
    }
}

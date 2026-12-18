unit Tokens
{
    // Token types - EndOfFile = 0 for easy checking
    enum Token
    {
        EndOfFile    = 0,   // Makes if (Z) work for EOF check
        
        // Literals and identifiers
        Identifier      = 1,
        IntegerLiteral  = 2,
        StringLiteral   = 3,
        CharLiteral     = 4,
        FloatLiteral    = 5,
        
        // Type keywords (10-19)
        Void         = 10,
        Char         = 11,
        Int          = 12,
        Long         = 13,
        Const        = 14,
        CharPtr      = 15,  // char* type
        FilePtr      = 16,  // FILE* type
        Float        = 17,  // float (IEEE single)
        
        // Control flow keywords (20-29)
        If           = 20,
        Else         = 21,
        For          = 22,
        While        = 23,
        Return       = 24,
        Break        = 25,
        Continue     = 26,
        Switch       = 27,
        Case         = 28,
        Default      = 29,
        
        // Other keywords (30-39)
        Null         = 30,  // null constant
        
        // Arithmetic operators (40-49)
        Plus         = 40,  // +
        Minus        = 41,  // -
        Star         = 42,  // *
        Slash        = 43,  // /
        Percent      = 44,  // %
        Increment    = 45,  // ++
        Decrement    = 46,  // --
        BitwiseAnd   = 47,  // &
        BitwiseOr    = 48,  // |
        BitwiseXor   = 49,  // ^
        
        
        // Assignment operators (50-59)
        Assign       = 50,  // =
        PlusAssign   = 51,  // +=
        MinusAssign  = 52,  // -=
        ShlAssign    = 53,  // <<=
        ShrAssign    = 54,  // >>=
        ShiftLeft    = 55,  // <<
        ShiftRight   = 56,  // >>
        
        // Comparison operators (60-69)
        Equal        = 60,  // ==
        NotEqual     = 61,  // !=
        Less         = 62,  // 
        Greater      = 63,  // >
        LessEqual    = 64,  // <=
        GreaterEqual = 65,  // >=
        
        // Logical operators (70-79)
        LogicalAnd   = 70,  // &&
        LogicalOr    = 71,  // ||
        Not          = 72,  // !
        Tilde        = 73,  // ~
        
        // Punctuation (80-89)
        Semicolon    = 80,  // ;
        Comma        = 81,  // ,
        LeftParen    = 82,  // (
        RightParen   = 83,  // )
        LeftBrace    = 84,  // {
        RightBrace   = 85,  // }
        LeftBracket  = 86,  // [
        RightBracket = 87,  // ]
        Ampersand    = 88,  // & (for address-of)
        Ternary      = 89,  // ?
        Colon        = 90,  // :
    }
    
    // Keyword table for recognition: length, token, the keyword's characters; by length (and the
    // commoner first in a length), so CheckKeywords looks only at the identifier's length's
    // (from keywordAt); 0 ends it. ("FILE" is FILE*: CheckKeywords expects the '*')
    const byte[] keywords = {
        2, Token.If,       'i', 'f',                                    // 0
        3, Token.Int,      'i', 'n', 't',                               // 4
        3, Token.For,      'f', 'o', 'r',
        4, Token.Char,     'c', 'h', 'a', 'r',                          // 14
        4, Token.Void,     'v', 'o', 'i', 'd',
        4, Token.Else,     'e', 'l', 's', 'e',
        4, Token.Long,     'l', 'o', 'n', 'g',
        4, Token.Case,     'c', 'a', 's', 'e',
        4, Token.Null,     'n', 'u', 'l', 'l',
        4, Token.FilePtr,  'F', 'I', 'L', 'E',
        5, Token.While,    'w', 'h', 'i', 'l', 'e',                     // 56
        5, Token.Break,    'b', 'r', 'e', 'a', 'k',
        5, Token.Const,    'c', 'o', 'n', 's', 't',
        5, Token.Float,    'f', 'l', 'o', 'a', 't',
        6, Token.Return,   'r', 'e', 't', 'u', 'r', 'n',                // 84
        6, Token.Switch,   's', 'w', 'i', 't', 'c', 'h',
        6, Token.Float,    'd', 'o', 'u', 'b', 'l', 'e',                // double: a float
        7, Token.Default,  'd', 'e', 'f', 'a', 'u', 'l', 't',           // 108
        8, Token.Continue, 'c', 'o', 'n', 't', 'i', 'n', 'u', 'e',      // 117
        0
    };
    // where each length's keywords start in keywords (lengths 0 to 8; none for 0 and 1)
    const byte[] keywordAt = { 0, 0, 0, 4, 14, 56, 84, 108, 117 };
    
    // Check token buffer against the keywords of its length
    // Input: TokenBuffer = the identifier, tokenLength = its length
    // Output: TokenType = the keyword's token or Token.Identifier, C set (clear on an error)
    CheckKeywords()
    {
        LDX Lexer.tokenLength
        CPX #9
        if (NC)
        {
            LDA keywordAt, X
            TAX
            loop
            {
                LDA keywords, X          // keyword length: past this length's?
                CMP Lexer.tokenLength
                if (NZ) { break; }
                LDA keywords+1, X        // its token
                STA Lexer.TokenType
                STX Lexer.keywordEntry
                LDY #0
                loop
                {
                    LDA keywords+2, X
                    CMP [Lexer.TokenBuffer], Y
                    if (NZ) { break; }
                    INX
                    INY
                    CPY Lexer.tokenLength
                    if (Z)
                    {
                        matchedKeyword();
                        return;
                    }
                }
                // next entry: X += length + 2
                LDA Lexer.tokenLength
                SEC
                ADC #1
                ADC Lexer.keywordEntry
                TAX
            }
        }
        
        // Not a keyword, must be identifier
        LDA #Token.Identifier
        STA Lexer.TokenType
        SEC
    }
    
    // A keyword: TokenType is its token; "FILE" must be "FILE*"
    // Output: C set, clear on an error (shown)
    matchedKeyword()
    {
        LDA Lexer.TokenType
        CMP #Token.FilePtr
        if (Z)
        {
            LDA ZP.STRL
            PHA
            LDA ZP.STRH
            PHA
            // we're on a '*'?
            Lexer.CurrentChar();
            CMP #'*'
            if (Z)
            {
                Lexer.advance();  // Consume the *
                SEC
            }
            else
            {
                LDA #Token.Star
                Errors.Expected();
            }
            PLA
            STA ZP.STRH
            PLA
            STA ZP.STRL
            return;
        }
        SEC
    }
    
#ifdef DEBUG    
    // Token type names for debugging
    const string nameEOF         = "EOF";
    const string nameIdentifier  = "ID";
    const string nameInteger     = "NUM";
    const string nameString      = "STR";
    const string nameCharLit     = "CHR";
    
    const string nameVoid        = "void";
    const string nameChar        = "char";
    const string nameInt         = "int";
    const string nameLong        = "long";
    const string nameIf          = "if";
    const string nameElse        = "else";
    const string nameFor         = "for";
    const string nameWhile       = "while";
    const string nameReturn      = "return";
    const string nameBreak       = "break";
    const string nameContinue    = "continue";
    const string nameConst       = "const";
    
    const string namePlus        = "+";
    const string nameMinus       = "-";
    const string nameStar        = "*";
    const string nameSlash       = "/";
    const string namePercent     = "%";
    const string nameAssign      = "=";
    const string nameEqual       = "==";
    const string nameNotEqual    = "!=";
    const string nameLess        = "<";
    const string nameGreater     = ">";
    const string nameLessEqual   = "<=";
    const string nameGreaterEqual = ">=";
    const string nameLogicalAnd  = "&&";
    const string nameLogicalOr   = "||";
    const string nameNot         = "!";
    const string nameIncrement   = "++";
    const string nameDecrement   = "--";
    
    const string nameSemicolon   = ";";
    const string nameComma       = ",";
    const string nameLeftParen   = "(";
    const string nameRightParen  = ")";
    const string nameLeftBrace   = "{";
    const string nameRightBrace  = "}";
    const string nameLeftBracket = "[";
    const string nameRightBracket = "]";
    const string nameAmpersand   = "&";
    
    const string nameUnknown     = "?";
    
    const string nameCharPtr     = "char*";
    const string nameFilePtr     = "FILE*";
    const string nameNull        = "null";
    
    
    PrintToken()  // Input: A = token
    {
        switch (A)
        {
            // Literals and special
            case Token.EndOfFile:      { LDA #(nameEOF % 256)         STA ZP.STRL  LDA #(nameEOF / 256)         STA ZP.STRH }
            case Token.Identifier:     { LDA #(nameIdentifier % 256)  STA ZP.STRL  LDA #(nameIdentifier / 256)  STA ZP.STRH }
            case Token.IntegerLiteral: { LDA #(nameInteger % 256)     STA ZP.STRL  LDA #(nameInteger / 256)     STA ZP.STRH }
            case Token.StringLiteral:  { LDA #(nameString % 256)      STA ZP.STRL  LDA #(nameString / 256)      STA ZP.STRH }
            case Token.CharLiteral:    { LDA #(nameCharLit % 256)     STA ZP.STRL  LDA #(nameCharLit / 256)     STA ZP.STRH }
            
            case Token.CharPtr:        { LDA #(nameCharPtr % 256)     STA ZP.STRL  LDA #(nameCharPtr / 256)     STA ZP.STRH }
            case Token.FilePtr:        { LDA #(nameFilePtr % 256)     STA ZP.STRL  LDA #(nameFilePtr / 256)     STA ZP.STRH }
            case Token.Null:           { LDA #(nameNull % 256)        STA ZP.STRL  LDA #(nameNull / 256)        STA ZP.STRH }
            
            // Keywords
            case Token.Void:           { LDA #(nameVoid % 256)        STA ZP.STRL  LDA #(nameVoid / 256)        STA ZP.STRH }
            case Token.Char:           { LDA #(nameChar % 256)        STA ZP.STRL  LDA #(nameChar / 256)        STA ZP.STRH }
            case Token.Int:            { LDA #(nameInt % 256)         STA ZP.STRL  LDA #(nameInt / 256)         STA ZP.STRH }
            case Token.Long:           { LDA #(nameLong % 256)        STA ZP.STRL  LDA #(nameLong / 256)        STA ZP.STRH }
            case Token.If:             { LDA #(nameIf % 256)          STA ZP.STRL  LDA #(nameIf / 256)          STA ZP.STRH }
            case Token.Else:           { LDA #(nameElse % 256)        STA ZP.STRL  LDA #(nameElse / 256)        STA ZP.STRH }
            case Token.For:            { LDA #(nameFor % 256)         STA ZP.STRL  LDA #(nameFor / 256)         STA ZP.STRH }
            case Token.While:          { LDA #(nameWhile % 256)       STA ZP.STRL  LDA #(nameWhile / 256)       STA ZP.STRH }
            case Token.Return:         { LDA #(nameReturn % 256)      STA ZP.STRL  LDA #(nameReturn / 256)      STA ZP.STRH }
            case Token.Break:          { LDA #(nameBreak % 256)       STA ZP.STRL  LDA #(nameBreak / 256)       STA ZP.STRH }
            case Token.Continue:       { LDA #(nameContinue % 256)    STA ZP.STRL  LDA #(nameContinue / 256)    STA ZP.STRH }
            case Token.Const:          { LDA #(nameConst % 256)       STA ZP.STRL  LDA #(nameConst / 256)       STA ZP.STRH }
            
            // Operators
            case Token.Plus:           { LDA #(namePlus % 256)        STA ZP.STRL  LDA #(namePlus / 256)        STA ZP.STRH }
            case Token.Minus:          { LDA #(nameMinus % 256)       STA ZP.STRL  LDA #(nameMinus / 256)       STA ZP.STRH }
            case Token.Star:           { LDA #(nameStar % 256)        STA ZP.STRL  LDA #(nameStar / 256)        STA ZP.STRH }
            case Token.Slash:          { LDA #(nameSlash % 256)       STA ZP.STRL  LDA #(nameSlash / 256)       STA ZP.STRH }
            case Token.Percent:        { LDA #(namePercent % 256)     STA ZP.STRL  LDA #(namePercent / 256)     STA ZP.STRH }
            case Token.Assign:         { LDA #(nameAssign % 256)      STA ZP.STRL  LDA #(nameAssign / 256)      STA ZP.STRH }
            case Token.Equal:          { LDA #(nameEqual % 256)       STA ZP.STRL  LDA #(nameEqual / 256)       STA ZP.STRH }
            case Token.NotEqual:       { LDA #(nameNotEqual % 256)    STA ZP.STRL  LDA #(nameNotEqual / 256)    STA ZP.STRH }
            case Token.Less:           { LDA #(nameLess % 256)        STA ZP.STRL  LDA #(nameLess / 256)        STA ZP.STRH }
            case Token.Greater:        { LDA #(nameGreater % 256)     STA ZP.STRL  LDA #(nameGreater / 256)     STA ZP.STRH }
            case Token.LessEqual:      { LDA #(nameLessEqual % 256)   STA ZP.STRL  LDA #(nameLessEqual / 256)   STA ZP.STRH }
            case Token.GreaterEqual:   { LDA #(nameGreaterEqual % 256) STA ZP.STRL LDA #(nameGreaterEqual / 256) STA ZP.STRH }
            case Token.LogicalAnd:     { LDA #(nameLogicalAnd % 256)  STA ZP.STRL  LDA #(nameLogicalAnd / 256)  STA ZP.STRH }
            case Token.LogicalOr:      { LDA #(nameLogicalOr % 256)   STA ZP.STRL  LDA #(nameLogicalOr / 256)   STA ZP.STRH }
            case Token.Not:            { LDA #(nameNot % 256)         STA ZP.STRL  LDA #(nameNot / 256)         STA ZP.STRH }
            case Token.Increment:      { LDA #(nameIncrement % 256)   STA ZP.STRL  LDA #(nameIncrement / 256)   STA ZP.STRH }
            case Token.Decrement:      { LDA #(nameDecrement % 256)   STA ZP.STRL  LDA #(nameDecrement / 256)   STA ZP.STRH }
            
            // Punctuation
            case Token.Semicolon:      { LDA #(nameSemicolon % 256)   STA ZP.STRL  LDA #(nameSemicolon / 256)   STA ZP.STRH }
            case Token.Comma:          { LDA #(nameComma % 256)       STA ZP.STRL  LDA #(nameComma / 256)       STA ZP.STRH }
            case Token.LeftParen:      { LDA #(nameLeftParen % 256)   STA ZP.STRL  LDA #(nameLeftParen / 256)   STA ZP.STRH }
            case Token.RightParen:     { LDA #(nameRightParen % 256)  STA ZP.STRL  LDA #(nameRightParen / 256)  STA ZP.STRH }
            case Token.LeftBrace:      { LDA #(nameLeftBrace % 256)   STA ZP.STRL  LDA #(nameLeftBrace / 256)   STA ZP.STRH }
            case Token.RightBrace:     { LDA #(nameRightBrace % 256)  STA ZP.STRL  LDA #(nameRightBrace / 256)  STA ZP.STRH }
            case Token.LeftBracket:    { LDA #(nameLeftBracket % 256) STA ZP.STRL  LDA #(nameLeftBracket / 256) STA ZP.STRH }
            case Token.RightBracket:   { LDA #(nameRightBracket % 256) STA ZP.STRL LDA #(nameRightBracket / 256) STA ZP.STRH }
            case Token.Ampersand:      { LDA #(nameAmpersand % 256)   STA ZP.STRL  LDA #(nameAmpersand / 256)   STA ZP.STRH }
            
            default:                       { LDA #(nameUnknown % 256)     STA ZP.STRL  LDA #(nameUnknown / 256)     STA ZP.STRH }
        }
        
        Print.String();
    }
#endif    
}

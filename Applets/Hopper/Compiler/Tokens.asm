unit Tokens
{
    // The token stream hc makes of a Hopper source file (Docs/Hopper.md section 4) and hc2 reads
    // back: one byte that says what the token is, then its value. hc keeps each file's stream in
    // memory and writes it into NAME.hsy.
    //
    //   0x00             the end of the file
    //   0x01 n           the next token is n lines further down (n 1-255; more lines, more of these)
    //   0x02 lo hi       a name: its number in the names table (Names)
    //   0x03 b0 b1 b2 b3 an integer literal, 0 to 4,294,967,295 (low byte first)
    //   0x04 b0 b1 b2 b3 a float literal: the IEEE single's bits (low byte first)
    //   0x05 c           a character literal
    //   0x06 n c...      a string literal: n characters (0-255), escapes made
    //   0x10 + s         a symbol: s its place in symbols below
    //   0x40 + k         a keyword: k its place in Keywords below

    const byte TEnd     = 0x00;
    const byte TLine    = 0x01;
    const byte TName    = 0x02;
    const byte TInteger = 0x03;
    const byte TFloat   = 0x04;
    const byte TChar    = 0x05;
    const byte TString  = 0x06;
    const byte TSymbol  = 0x10;
    const byte TKeyword = 0x40;

    // The symbols, two characters first (the scanner tries those before the single ones)
    const byte SymbolCount2 = 17;
    const byte SymbolCount  = 42;
    const string Symbols2 = "++--+=-=*=/=%=&=|===!=<=>=<<>>&&||";
    const string Symbols1 = "{}()[];,:.?+-*/%=<>!&|^~";

    // TSymbol + these
    const byte SPlusPlus   = 0;
    const byte SMinusMinus = 1;
    const byte SPlusEq     = 2;
    const byte SMinusEq    = 3;
    const byte STimesEq    = 4;
    const byte SDivEq      = 5;
    const byte SModEq      = 6;
    const byte SAndEq      = 7;
    const byte SOrEq       = 8;
    const byte SEqEq       = 9;
    const byte SNotEq      = 10;
    const byte SLessEq     = 11;
    const byte SGreaterEq  = 12;
    const byte SShiftLeft  = 13;
    const byte SShiftRight = 14;
    const byte SAndAnd     = 15;
    const byte SOrOr       = 16;
    const byte SLBrace     = 17;
    const byte SRBrace     = 18;
    const byte SLParen     = 19;
    const byte SRParen     = 20;
    const byte SLBracket   = 21;
    const byte SRBracket   = 22;
    const byte SSemicolon  = 23;
    const byte SComma      = 24;
    const byte SColon      = 25;
    const byte SDot        = 26;
    const byte SQuestion   = 27;
    const byte SPlus       = 28;
    const byte SMinus      = 29;
    const byte STimes      = 30;
    const byte SDivide     = 31;
    const byte SMod        = 32;
    const byte SAssign     = 33;
    const byte SLess       = 34;
    const byte SGreater    = 35;
    const byte SNot        = 36;
    const byte SAnd        = 37;
    const byte SOr         = 38;
    const byte SXor        = 39;
    const byte STilde      = 40;

    // The Keywords: each its length, then its letters; a 0 ends the table. TKeyword + its place.
    const byte[] Keywords = {
        5, 'a','r','r','a','y',                 // 0
        4, 'b','o','o','l',                     // 1
        5, 'b','r','e','a','k',                 // 2
        4, 'b','y','t','e',                     // 3
        4, 'c','a','s','e',                     // 4
        4, 'c','h','a','r',                     // 5
        5, 'c','o','n','s','t',                 // 6
        8, 'c','o','n','t','i','n','u','e',     // 7
        7, 'd','e','f','a','u','l','t',         // 8
        8, 'd','e','l','e','g','a','t','e',     // 9
        10,'d','i','c','t','i','o','n','a','r','y', // 10
        9, 'd','i','r','e','c','t','o','r','y', // 11
        4, 'e','l','s','e',                     // 12
        4, 'e','n','u','m',                     // 13
        5, 'f','a','l','s','e',                 // 14
        4, 'f','i','l','e',                     // 15
        5, 'f','l','a','g','s',                 // 16
        5, 'f','l','o','a','t',                 // 17
        3, 'f','o','r',                         // 18
        7, 'f','o','r','e','a','c','h',         // 19
        6, 'f','r','i','e','n','d',             // 20
        3, 'g','e','t',                         // 21
        2, 'i','f',                             // 22
        2, 'i','n',                             // 23
        3, 'i','n','t',                         // 24
        7, 'l','i','b','r','a','r','y',         // 25
        4, 'l','i','s','t',                     // 26
        4, 'l','o','n','g',                     // 27
        4, 'l','o','o','p',                     // 28
        4, 'p','a','i','r',                     // 29
        7, 'p','r','o','g','r','a','m',         // 30
        6, 'r','e','c','o','r','d',             // 31
        3, 'r','e','f',                         // 32
        6, 'r','e','t','u','r','n',             // 33
        3, 's','e','t',                         // 34
        6, 's','t','r','i','n','g',             // 35
        6, 's','w','i','t','c','h',             // 36
        6, 's','y','s','t','e','m',             // 37
        4, 't','r','u','e',                     // 38
        4, 't','y','p','e',                     // 39
        6, 't','y','p','e','o','f',             // 40
        4, 'u','i','n','t',                     // 41
        4, 'u','n','i','t',                     // 42
        4, 'u','s','e','s',                     // 43
        3, 'v','a','r',                         // 44
        7, 'v','a','r','i','a','n','t',         // 45
        5, 'w','h','i','l','e',                 // 46
        6, 'a','d','d','r','o','f',             // 47
        6, 'i','n','l','i','n','e',             // 48
        5, 'n','o','o','p','t',                 // 49
        7, 'r','e','s','e','r','v','e',         // 50
        0 };

    const byte KArray     = 0;
    const byte KBool      = 1;
    const byte KBreak     = 2;
    const byte KByte      = 3;
    const byte KCase      = 4;
    const byte KChar      = 5;
    const byte KConst     = 6;
    const byte KContinue  = 7;
    const byte KDefault   = 8;
    const byte KDelegate  = 9;
    const byte KDictionary = 10;
    const byte KDirectory = 11;
    const byte KElse      = 12;
    const byte KEnum      = 13;
    const byte KFalse     = 14;
    const byte KFile      = 15;
    const byte KFlags     = 16;
    const byte KFloat     = 17;
    const byte KFor       = 18;
    const byte KForeach   = 19;
    const byte KFriend    = 20;
    const byte KGet       = 21;
    const byte KIf        = 22;
    const byte KIn        = 23;
    const byte KInt       = 24;
    const byte KLibrary   = 25;
    const byte KList      = 26;
    const byte KLong      = 27;
    const byte KLoop      = 28;
    const byte KPair      = 29;
    const byte KProgram   = 30;
    const byte KRecord    = 31;
    const byte KRef       = 32;
    const byte KReturn    = 33;
    const byte KSet       = 34;
    const byte KString    = 35;
    const byte KSwitch    = 36;
    const byte KSystem    = 37;
    const byte KTrue      = 38;
    const byte KType      = 39;
    const byte KTypeof    = 40;
    const byte KUint      = 41;
    const byte KUnit      = 42;
    const byte KUses      = 43;
    const byte KVar       = 44;
    const byte KVariant   = 45;
    const byte KWhile     = 46;
}

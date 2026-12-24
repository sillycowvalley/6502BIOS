unit Scanner
{
    // pas's scanner (Applets/Pascal/Docs/Pas.md): the tokens of the source, which is in memory
    // whole (pas loads it before it opens its output: the BIOS has one file open at a time) and
    // ends with a 0 byte. A ^Z (0x1A) ends it too, as Turbo Pascal's editor wrote one. Comments
    // are { } and (* *), and do not nest; a comment that starts with $ (a directive) is skipped.
    // {$I name} reads an include file there (one at a time, not nested): Includes() makes a
    // buffer as big as the largest the source names, and each is loaded into it when reached.
    // Case does not matter in a name: names and keywords are kept in upper case.

    friend Symbols, Gen, Expr, Parse, Pas, Start, Loops, Desig, Types, Fail, More;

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
    const byte tReal     = 25;            // a real: digits in TokNum, a power of ten in realVars+TokExp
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
    const byte kOverlay  = 55;
    const byte kPacked   = 56;
    const byte kProcedure = 57;
    const byte kProgram  = 58;
    const byte kRecord   = 59;
    const byte kRepeat   = 60;
    const byte kSet      = 61;
    const byte kShl      = 62;
    const byte kShr      = 63;
    const byte kString   = 64;
    const byte kThen     = 65;
    const byte kTo       = 66;
    const byte kType     = 67;
    const byte kUntil    = 68;
    const byte kVar      = 69;
    const byte kWhile    = 70;
    const byte kWith     = 71;
    const byte kXor      = 72;

    const string keywords = "AND\0ARRAY\0BEGIN\0CASE\0CONST\0DIV\0DO\0DOWNTO\0ELSE\0END\0FILE\0FOR\0FORWARD\0FUNCTION\0GOTO\0IF\0IN\0LABEL\0MOD\0NIL\0NOT\0OF\0OR\0OVERLAY\0PACKED\0PROCEDURE\0PROGRAM\0RECORD\0REPEAT\0SET\0SHL\0SHR\0STRING\0THEN\0TO\0TYPE\0UNTIL\0VAR\0WHILE\0WITH\0XOR\0\0";

    // for each first letter A..Z: where its keywords start in keywords (or the next letter's), and
    // the first one's token
    const byte[] kwStart = { 0, 10, 16, 27, 41, 50, 76, 81, 81, 87, 87, 87, 93, 97, 105, 119, 144, 144, 158, 177, 190, 196, 200, 211, 215, 215 };
    const byte[] kwToken = { 32, 34, 35, 37, 40, 42, 46, 47, 47, 49, 49, 49, 50, 51, 53, 56, 59, 59, 61, 65, 68, 69, 70, 72, 73, 73 };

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
            if (Z)
            {
                LDA incVars+incActive
                if (Z) { return; }
                leave();                    // an include's end: on in the file that named it
                continue;
            }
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
                LDA incVars+incPending
                if (NZ) { enter(); }        // {$I name}: the include now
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
        CMP #' '
        if (Z)
        {
            LDA sTemp
            if (NZ) { includeAt(); }          // {$I name}
            return;
        }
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

    // ---- include files: {$I name} -------------------------------------
    // The source and its includes take turns in one buffer, as big as the largest: an include
    // is loaded over the file that names it, and that file is loaded again at the include's end.

    // the name (".pas" added when it has no '.'), and the state
    const byte[] incName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] incVars = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte incActive  = 0;            // not 0 while an include is read
    const byte incPending = 1;            // not 0 from {$I name} to its comment's end
    const byte incMark    = 2;            // incActive at Mark's token (for Back)
    const byte incBuf     = 4;            // the buffer (2)
    const byte incMax     = 6;            // its size less the 0 after (2)
    const byte incPos     = 8;            // the source: on from here (2)
    const byte incLine    = 10;           // and this line (2)
    const byte incCount   = 12;           // includes found (Includes)
    const byte incDir     = 16;           // the include's {$I name} in the source: its '{' (2)
    const byte markDir    = 18;           // and Mark's token's include's (2)
    const byte incMain    = 14;           // the source's name (2)

    // At {$I name}'s space: the name into incName, sPos at what follows it
    includeName()
    {
        loop
        {
            peek();
            CMP #' '
            if (NZ) { break; }
            advance();
        }
        LDY #0
        LDX #0                              // a '.' seen
        loop
        {
            peek();
            CMP #'}'
            if (Z) { break; }
            CMP #'!'
            if (NC) { break; }              // a space, a line's end, the source's end
            CMP #'.'
            if (Z) { INX }
            STA incName, Y
            advance();
            INY
            CPY #27                         // (and ".pas": Fail.IdBuf's 32 bytes)
            if (Z) { break; }
        }
        TXA
        if (Z)
        {
            LDX #0
            loop
            {
                LDA extPas, X
                STA incName, Y
                if (Z) { break; }
                INX
                INY
            }
        }
        else
        {
            LDA #0
            STA incName, Y
        }
    }
    const string extPas = ".pas";

    // {$I name}: the include is read once the comment ends
    includeAt()
    {
        LDA incVars+incActive
        if (NZ) { Fail.ErrorUnsupported(); } // an include in an include
        SEC                                 // its '{' (sPos is past "{$I")
        LDA sPosL
        SBC #3
        STA incVars+incDir
        LDA sPosH
        SBC #0
        STA incVars+incDir+1
        includeName();
        LDA #1
        STA incVars+incPending
    }

    // The source or the include (incName) into the buffer, a 0 after it; sPos at its start.
    // The BIOS's registers (0x10-0x1F) are kept: the parser's.
    loadMain()
    {
        LDA incVars+incMain
        LDY incVars+incMain+1
        loadFile();
    }
    loadInclude()
    {
        LDA #(incName % 256)
        LDY #(incName / 256)
        loadFile();
    }
    const byte[] incKeep = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    loadFile()
    {
        PHA
        LDX #0x0F
        loop
        {
            LDA 0x10, X
            STA incKeep, X
            DEX
            if (MI) { break; }
        }
        PLA
        STA ZP.STRL
        STY ZP.STRH
        LDA incVars+incBuf
        STA ZP.IDXL
        STA sPosL
        LDA incVars+incBuf+1
        STA ZP.IDXH
        STA sPosH
        LDA incVars+incMax
        STA ZP.ACCL
        LDA incVars+incMax+1
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { Fail.ErrorInclude(); }
        CLC
        LDA sPosL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA sPosH
        ADC ZP.ACCH
        STA ZP.IDXH
        LDA #0
        STA [ZP.IDX]
        LDX #0x0F
        loop
        {
            LDA incKeep, X
            STA 0x10, X
            DEX
            if (MI) { break; }
        }
    }

    // the include over the source: the scanner goes on there, from line 1
    enter()
    {
        STZ incVars+incPending
        LDA sPosL
        STA incVars+incPos
        LDA sPosH
        STA incVars+incPos+1
        LDA sLineL
        STA incVars+incLine
        LDA sLineH
        STA incVars+incLine+1
        loadInclude();
        LDA #1
        STA sLineL
        STZ sLineH
        STA incVars+incActive
    }

    // the include's end: the source again, on from after the {$I name}
    leave()
    {
        loadMain();
        STZ incVars+incActive
        restore();
    }
    restore()
    {
        LDA incVars+incPos
        STA sPosL
        LDA incVars+incPos+1
        STA sPosH
        LDA incVars+incLine
        STA sLineL
        LDA incVars+incLine+1
        STA sLineH
    }

    // Before the compile: sPos at the source (in a block of the heap, a 0 after it), A, Y its
    // name. When a {$I name} in it names a file: the buffer, as big as the largest of them and
    // the source (the source moved into it). C clear if there is no room.
    Includes()
    {
        STA incVars+incMain
        STY incVars+incMain+1
        LDA sPosL
        STA incVars+incBuf
        LDA sPosH
        STA incVars+incBuf+1
        STZ incVars+incMax
        STZ incVars+incMax+1
        STZ incVars+incCount                // (any include found)
        loop
        {
            // on to the next '{' (or the end), a page at a time
            LDY #0
            loop
            {
                LDA [sPos], Y
                if (Z) { break; }
                CMP #'{'
                if (Z) { break; }
                INY
                if (Z) { INC sPosH }
            }
            TYA
            CLC
            ADC sPosL
            STA sPosL
            if (C) { INC sPosH }
            LDA [sPos]
            if (Z) { break; }               // (past a ^Z too: the 0 after the source)
            advance();
            peek();
            CMP #'$'
            if (NZ) { continue; }
            peek2();
            AND #0xDF
            CMP #'I'
            if (NZ) { continue; }
            advance();
            advance();
            peek();
            CMP #' '
            if (NZ) { continue; }
            includeName();
            LDA #(incName % 256)
            STA ZP.STRL
            LDA #(incName / 256)
            STA ZP.STRH
            LDA # File.FileType.Any
            File.Size();
            if (NC) { continue; }           // (said when it is reached)
            INC incVars+incCount
            LDA ZP.TOP2
            ORA ZP.TOP3
            if (NZ) { LDA #0xFF STA ZP.TOP1 }   // too big: no room
            maxTop();
        }
        // sPos at the 0: the source's length
        SEC
        LDA sPosL
        SBC incVars+incBuf
        STA ZP.TOP0
        LDA sPosH
        SBC incVars+incBuf+1
        STA ZP.TOP1
        LDA incVars+incBuf
        STA sPosL
        LDA incVars+incBuf+1
        STA sPosH
        LDA incVars+incCount
        if (Z) { SEC return; }              // no include: as it is
        STZ incVars+incCount
        LDA incVars+incMax+1
        CMP ZP.TOP1
        if (Z) { LDA incVars+incMax CMP ZP.TOP0 }
        if (NC) { maxTop(); SEC return; }   // the source the largest: its block will do
        maxTop();
        // a bigger block for the source, and it again
        LDA incVars+incBuf
        STA ZP.IDXL
        LDA incVars+incBuf+1
        STA ZP.IDXH
        Memory.Free();
        CLC
        LDA incVars+incMax
        ADC #1
        STA ZP.ACCL
        LDA incVars+incMax+1
        ADC #0
        STA ZP.ACCH
        if (C) { CLC return; }
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA incVars+incBuf
        LDA ZP.IDXH
        STA incVars+incBuf+1
        loadMain();
        SEC
    }

    // incMax = the larger of it and TOP (16 bits)
    maxTop()
    {
        LDA ZP.TOP1
        CMP incVars+incMax+1
        if (Z) { LDA ZP.TOP0 CMP incVars+incMax }
        if (C)
        {
            LDA ZP.TOP0
            STA incVars+incMax
            LDA ZP.TOP1
            STA incVars+incMax+1
        }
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
        LDA incVars+incActive               // (the token's: Mark comes right after Next)
        STA incVars+incMark
        LDA incVars+incDir
        STA incVars+markDir
        LDA incVars+incDir+1
        STA incVars+markDir+1
    }

    // Back to the token Mark kept: scans it again.
    // sPos, sLine = Mark's
    restoreMark()
    {
        LDA markPos
        STA sPosL
        LDA markPos+1
        STA sPosH
        LDA markLine
        STA sLineL
        LDA markLine+1
        STA sLineH
    }

    // Mark's place at IDX (7 bytes: Parse.deferTry's, kept)
    SaveMark()
    {
        LDY #0
        loop
        {
            LDA markPos, Y
            STA [ZP.IDX], Y
            INY
            CPY #4
            if (Z) { break; }
        }
        LDA incVars+incMark
        STA [ZP.IDX], Y
        INY
        LDA incVars+markDir
        STA [ZP.IDX], Y
        INY
        LDA incVars+markDir+1
        STA [ZP.IDX], Y
    }

    // Mark's place from IDX (SaveMark's), and Back to it
    BackTo()
    {
        LDY #0
        loop
        {
            LDA [ZP.IDX], Y
            STA markPos, Y
            INY
            CPY #4
            if (Z) { break; }
        }
        LDA [ZP.IDX], Y
        STA incVars+incMark
        INY
        LDA [ZP.IDX], Y
        STA incVars+markDir
        INY
        LDA [ZP.IDX], Y
        STA incVars+markDir+1
        Back();
    }

    Back()
    {
        restoreMark();
        LDA incVars+incMark
        if (Z)
        {
            LDA incVars+incActive
            if (NZ)                         // back from an include into the source
            {
                STZ incVars+incActive
                loadMain();
                restoreMark();
            }
        }
        else
        {
            LDA incVars+incActive
            if (Z)
            {
                LDA #1                      // (from the source into an include)
            }
            else
            {
                LDA incVars+incDir
                CMP incVars+markDir
                if (Z)
                {
                    LDA incVars+incDir+1
                    CMP incVars+markDir+1
                }
            }
            if (NZ)
            {
                // back into an include that is not in the buffer: the source, its {$I name} read
                // again (the include loaded), and Mark's place in it
                STZ incVars+incActive
                loadMain();
                LDA incVars+markDir
                STA sPosL
                LDA incVars+markDir+1
                STA sPosH
                skip();
                restoreMark();
            }
        }
        Next();
    }

    // The next token: Tok, and TokNum, IdBuf (IdLen) or StrBuf (StrLen) for its value.
    Next()
    {
        skip();
        LDA sPosL
        STA tokStartL
        LDA sPosH
        STA tokStartH
        LDA sLineL
        STA tokLineL
        LDA sLineH
        STA tokLineH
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
        LDY #0                              // the characters read
        LDX #0                              // and kept
        loop
        {
            LDA [sPos], Y                   // a letter (upper case kept), a digit or '_'
            CMP #'a'
            if (C)
            {
                CMP #('z' + 1)
                if (C) { break; }
                AND #0xDF
            }
            else
            {
                CMP #'_'
                if (NZ)
                {
                    CMP #'A'
                    if (C)
                    {
                        CMP #('Z' + 1)
                        if (C) { break; }
                    }
                    else
                    {
                        CMP #'0'
                        if (NC) { break; }
                        CMP #('9' + 1)
                        if (C) { break; }
                    }
                }
            }
            CPX #maxName
            if (NC)
            {
                STA Fail.IdBuf, X
                INX
            }
            INY
            if (Z) { INC sPosH }
        }
        TYA
        CLC
        ADC sPosL
        STA sPosL
        if (C) { INC sPosH }
        LDA #0
        STA Fail.IdBuf, X
        STX IdLen
        // a keyword? Only those with its first letter are looked at
        LDA Fail.IdBuf
        SEC
        SBC #'A'
        CMP #26
        if (C)                              // ('_')
        {
            LDA #tIdent
            STA Tok
            return;
        }
        TAY
        LDA kwToken, Y
        STA sTemp
        LDX kwStart, Y
        loop
        {
            LDA keywords, X
            CMP Fail.IdBuf
            if (NZ)                         // another letter (or the end): a name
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

    const byte[] realVars = { 0, 0, 0 };
    const byte TokExp = 0;                // (realVars+) tReal's power of ten, for its digits in TokNum
    const byte rAdd   = 1;                // what each digit adds to it: 0, or 0xFF after the point
    const byte rSign  = 2;                // its E's sign

    // A decimal number: digits (tNumber), or with [. digits] [E [+|-] digits] a real (tReal). Digits
    // past what TokNum holds only count: a whole number that long is a real too
    number()
    {
        clearNum();
        STZ realVars+TokExp
        LDA #0
        digits();
        LDA realVars+TokExp
        PHA                                 // not 0: a real
        peek();
        CMP #'.'
        if (Z)
        {
            peek2();
            Char.IsDigit();
            if (C)
            {
                PLA
                LDA #1
                PHA
                advance();
                LDA #0xFF
                digits();
            }
        }
        peek();
        AND #0xDF
        CMP #'E'
        if (Z)
        {
            peek2();
            CMP #'+'
            if (NZ) { CMP #'-' }
            if (Z) { SEC }
            else   { Char.IsDigit(); }
            if (C)
            {
                PLA
                LDA #1
                PHA
                advance();
                peek();
                STA realVars+rSign
                Char.IsDigit();
                if (NC) { advance(); }
                LDA #0
                loop
                {
                    STA sTemp
                    peek();
                    Char.IsDigit();
                    if (NC) { break; }
                    AND #0x0F
                    PHA
                    advance();
                    LDA sTemp               // sTemp * 10 + the digit
                    ASL A
                    ASL A
                    ADC sTemp
                    ASL A
                    STA sTemp
                    PLA
                    ADC sTemp
                }
                LDX realVars+rSign
                LDA sTemp
                CPX #'-'
                if (Z) { EOR #0xFF INC A }
                CLC
                ADC realVars+TokExp
                STA realVars+TokExp
            }
        }
        LDX #tNumber
        PLA
        if (NZ) { LDX #tReal }
        STX Tok
    }

    // TokNum = TokNum * 10 + each digit; TokExp + A for each
    digits()
    {
        STA realVars+rAdd
        loop
        {
            peek();
            Char.IsDigit();
            if (NC) { break; }
            LDX TokNum3
            CPX #0x19
            if (C)
            {
                LDA realVars+rAdd           // no room for it
                if (Z) { INC realVars+TokExp }
                advance();
                continue;
            }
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
            LDX #0
            loop
            {
                PLA
                ADC TokNum0, X
                STA TokNum0, X
                INX
                TXA
                EOR #4
                if (Z) { break; }
            }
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
            CLC
            LDA realVars+TokExp
            ADC realVars+rAdd
            STA realVars+TokExp
            advance();
        }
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

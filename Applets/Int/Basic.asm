unit Basic
{
    friend Console, Tokens, Store, Vars, Eval, Strings, Interp, Flow, Board, Disk, Int;
    // Integer BASIC's state: its zero page, its tokens and its messages (Applets/Int/Docs/Int.md).

    // ---- Zero page (0x60-0x8F) ----------------------------------------------------------------

    // The workspace, one heap block: variables grow up from LOMEM to VAREND,
    // the program grows down from HIMEM to PP (lines in order, no links).
    const uint lomem        = 0x60;
    const byte lomemL       = 0x60;
    const byte lomemH       = 0x61;
    const uint varEnd       = 0x62;
    const byte varEndL      = 0x62;
    const byte varEndH      = 0x63;
    const uint pp           = 0x64;
    const byte ppL          = 0x64;
    const byte ppH          = 0x65;
    const uint himem        = 0x66;
    const byte himemL       = 0x66;
    const byte himemH       = 0x67;

    // The buffers, one heap block: the typed line, the tokenized line, file output, a path.
    const uint inBuf        = 0x68;     // 128: the typed line, as typed (not folded)
    const byte inBufL       = 0x68;
    const byte inBufH       = 0x69;
    const uint tokBuf       = 0x6A;     // 256: the tokenized line, as a line record
    const byte tokBufL      = 0x6A;
    const byte tokBufH      = 0x6B;
    const uint outBuf       = 0x6C;     // 256: SAVE's output on its way to the file
    const byte outBufL      = 0x6C;
    const byte outBufH      = 0x6D;
    const uint nameBuf      = 0x6E;     // 64: the path SAVE and LOAD use
    const byte nameBufL     = 0x6E;
    const byte nameBufH     = 0x6F;

    const byte inLen        = 0x70;     // characters in inBuf
    const byte column       = 0x71;     // the console's column (0 = start of a line)
    const byte flags        = 0x72;     // Flags below
    const byte savedSP      = 0x73;     // the stack where Basic.Protect was entered
    const byte outCount     = 0x74;     // bytes waiting in outBuf (0 = none; 256 never waits)
    const byte tp           = 0x75;     // offset of the next token in the current record
    const byte scan         = 0x76;     // the tokenizer's index into inBuf
    const byte tokLen       = 0x77;     // bytes written to tokBuf

    const uint lp           = 0x78;     // a line record: the one running, listed or found
    const byte lpL          = 0x78;
    const byte lpH          = 0x79;
    const uint curLine      = 0x7A;     // the running line's number
    const byte curLineL     = 0x7A;
    const byte curLineH     = 0x7B;
    const uint lineNo       = 0x7C;     // the typed line's number
    const byte lineNoL      = 0x7C;
    const byte lineNoH      = 0x7D;
    const uint vector       = 0x7E;     // what Basic.Protect runs
    const byte vectorL      = 0x7E;
    const byte vectorH      = 0x7F;

    const uint src          = 0x80;     // moves
    const byte srcL         = 0x80;
    const byte srcH         = 0x81;
    const uint dst          = 0x82;
    const byte dstL         = 0x82;
    const byte dstH         = 0x83;
    const uint count        = 0x84;
    const byte countL       = 0x84;
    const byte countH       = 0x85;
    const uint num          = 0x86;     // a number being read or printed
    const byte numL         = 0x86;
    const byte numH         = 0x87;
    const byte pending      = 0x88;     // LIST: a blank is owed before the next item
    const byte recLen       = 0x89;     // a record's length
    const byte digits       = 0x8A;     // number printing: a digit has been printed
    const byte lastKey      = 0x8B;     // the line reader's last character (a CR then LF is one end)
    const uint kw           = 0x8C;     // a keyword table entry
    const byte kwL          = 0x8C;
    const byte kwH          = 0x8D;
    const byte kwEnd        = 0x8E;     // the tokenizer's index after a matched keyword
    const byte temp         = 0x8F;

    flags Flags
    {
        None      = 0x00,
        ToFile    = 0x01,   // output goes to outBuf and the file being saved
        Running   = 0x02,   // a program line is running (not the typed line)
        Exit      = 0x04,   // SYSTEM or Ctrl+D: leave
        Numbered  = 0x08,   // the typed line has a line number
        Loading   = 0x10,   // LOAD is entering a file's lines: an error shows the line
        Break     = 0x20,   // Ctrl+C ended the line the reader was reading
    }

    // Stage 2: the evaluator, variables, PRINT
    const byte vsp          = 0x9A;     // values on the evaluator's stack
    const byte osp          = 0x9B;     // operators on its stack
    const uint opA          = 0x9C;     // arithmetic: a (and the result), b
    const byte opAL         = 0x9C;
    const byte opAH         = 0x9D;
    const uint opB          = 0x9E;
    const byte opBL         = 0x9E;
    const byte opBH         = 0x9F;
    const byte sign         = 0xA0;     // a result's sign (bit 7)
    const uint vp           = 0xA1;     // a variable's value
    const byte vpL          = 0xA1;
    const byte vpH          = 0xA2;
    const uint rec          = 0xA3;     // a variable record
    const byte recL         = 0xA3;
    const byte recH         = 0xA4;
    const uint namePtr      = 0xA5;     // a name in a line record, less 1 (its bytes from offset 1)
    const byte namePtrL     = 0xA5;
    const byte namePtrH     = 0xA6;
    const byte nameLen      = 0xA7;
    const byte depth        = 0xA8;     // the tokenizer's parentheses
    const byte lastSep      = 0xA9;     // PRINT ended with ; or ,
    const uint rndX         = 0xAA;     // RND's state: 0 starts from the seed, 1
    const byte rndXL        = 0xAA;
    const byte rndXH        = 0xAB;
    const uint listFrom     = 0xAC;     // LIST's range
    const byte listFromL    = 0xAC;
    const byte listFromH    = 0xAD;
    const uint listTo       = 0xAE;
    const byte listToL      = 0xAE;
    const byte listToH      = 0xAF;
    const byte afterColon   = 0xB0;     // LIST: a keyword right after ':' has no blank before it
    const uint letPtr       = 0xB1;     // the variable an assignment writes
    const byte letPtrL      = 0xB1;
    const byte letPtrH      = 0xB2;

    // Stage 4b: AUTO (0x59-0x5F are the applets' too)
    const byte autoOn       = 0x59;     // AUTO: number the typed lines
    const uint autoLine     = 0x5A;     // the next line's number
    const byte autoLineL    = 0x5A;
    const byte autoLineH    = 0x5B;
    const uint autoStep     = 0x5C;
    const byte autoStepL    = 0x5C;
    const byte autoStepH    = 0x5D;

    // Stage 6: the caches (Ken's A78 and A89)
    const byte cacheHit     = 0x5E;     // Vars.Scan found the name in the variable cache

    // The variable cache: 64 entries, by the low 6 bits of where a name is in a program line.
    // Each holds that place (0 in its high byte: empty), the variable's data and size, the
    // name's length and its last byte (its kind). Emptied whenever the program or the
    // variables change. Written at run time (the applet runs from RAM).
    const byte[] Cache = {
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    };
    const uint cacheKeyL    = Cache;
    const uint cacheKeyH    = Cache + 64;
    const uint cacheVpL     = Cache + 128;
    const uint cacheVpH     = Cache + 192;
    const uint cacheSizeL   = Cache + 256;
    const uint cacheSizeH   = Cache + 320;
    const uint cacheLen     = Cache + 384;
    const uint cacheKind    = Cache + 448;

    // The branch cache: 16 entries, by the low 4 bits of a line number: the number (0xFF in
    // its high byte: empty) and its line's record. Emptied whenever the program changes.
    const byte[] Branches = {
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    };
    const uint branchLineL  = Branches;
    const uint branchLineH  = Branches + 16;
    const uint branchRecL   = Branches + 32;
    const uint branchRecH   = Branches + 48;

    // The workspace as it was claimed: HIMEM: and LOMEM: may not go outside it. Written at
    // the start (the applet runs from RAM).
    const byte[] Claim = { 0, 0, 0, 0 };    // low, then high, each low byte first

    // Stage 3: FOR, GOSUB, CON, TRACE
    const byte forSp        = 0xB3;     // open FOR loops (frames in forBase)
    const byte gosubSp      = 0xB4;     // open GOSUBs (frames in gosubBase)
    const byte traceOn      = 0xB5;     // TRACE
    const byte contValid    = 0xB6;     // CON has somewhere to go on
    const uint contLp       = 0xB7;     // where: the record, the token, Flags.Running
    const byte contLpL      = 0xB7;
    const byte contLpH      = 0xB8;
    const byte contTp       = 0xB9;
    const byte contFlags    = 0xBA;
    const uint fp           = 0xBB;     // a FOR or GOSUB frame
    const byte fpL          = 0xBB;
    const byte fpH          = 0xBC;
    const uint forBase      = 0xBD;     // 16 FOR frames of 10 bytes (in the buffers)
    const byte forBaseL     = 0xBD;
    const byte forBaseH     = 0xBE;
    const uint gosubBase    = 0xBF;     // 16 GOSUB frames of 4 bytes
    const byte gosubBaseL   = 0xBF;
    const byte gosubBaseH   = 0xC0;
    const uint contBuf      = 0xC1;     // 256: a typed line stopped by Ctrl+C, for CON
    const byte contBufL     = 0xC1;
    const byte contBufH     = 0xC2;
    const uint forLimit     = 0xC3;     // FOR's limit while its step is worked out
    const byte forLimitL    = 0xC3;
    const byte forLimitH    = 0xC4;

    // Stage 4: strings, arrays, INPUT, DSP
    const uint sPtr         = 0xC5;     // a string operand: its first character
    const byte sPtrL        = 0xC5;
    const byte sPtrH        = 0xC6;
    const byte sLen         = 0xC7;     // and its length
    const uint varSize      = 0xC8;     // the size of the record Vars found
    const byte varSizeL     = 0xC8;
    const byte varSizeH     = 0xC9;
    const byte dspValues    = 0xCA;     // DSP: 4 value addresses (0: none)
    const byte dspRecords   = 0xD2;     // and their records
    const byte dspAny       = 0xDA;     // a DSP is on
    const byte inputAt      = 0xDB;     // INPUT: the next reply in inBuf, 0xFF for none
    const byte prompted     = 0xDC;     // INPUT: a prompt was printed, so no '?' for the first read
    const byte temp2        = 0xDD;

    // ---- Sizes ---------------------------------------------------------------------------------

    const byte maxLine      = 127;      // characters in a typed line
    const uint buffersSize  = 1184;     // inBuf 128 + tokBuf 256 + outBuf 256 + nameBuf 64
                                        // + FOR frames 160 + GOSUB frames 64 + contBuf 256
    const byte maxFors      = 16;
    const byte forFrame     = 10;       // [variable][limit][step][record][token][flags]
    const byte maxDsps      = 4;
    const byte maxGosubs    = 16;
    const byte gosubFrame   = 4;        // [record][token][flags]
    const byte maxName      = 59;       // characters of a path, leaving room for ".INT"
    const byte maxVarName   = 100;      // characters of a variable's name
    const byte maxDepth     = 12;       // parentheses in an expression
    const byte stackSize    = 32;       // entries in each of the evaluator's stacks

    // The evaluator's stacks: values (low bytes, then high bytes) and operators. Written at
    // run time: the applet runs from RAM.
    const byte[] Stacks = {
        0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0,
        0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0,
        0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0
    };
    const uint valuesL      = Stacks;
    const uint valuesH      = Stacks + 32;
    const uint operators    = Stacks + 64;

    // ---- Tokens --------------------------------------------------------------------------------
    // A line record is [length][line low][line high][tokens][EOL]; the length counts it all.
    // A token below 0x80 is a keyword, an operator or a marker; a byte with bit 7 set is a
    // character: of a name, a string, a remark or a file name. A name is its characters, and
    // ends at the next token. A number is Num then its value, low byte first (0-32767). A
    // string is Quote, its characters, Quote. The typed line's record has line number 0xFFFF.

    enum Token
    {
        EOL     = 0x01,
        Colon   = 0x02,
        Num     = 0x03,
        Quote   = 0x04,
        StrEq   = 0x05,     // string comparisons: an operand of their own
        StrNe   = 0x06,     // #
        StrNeAlt = 0x07,    // <>
        SubOpen = 0x08,     // A$( : a substring, or DIM A$(
        Len     = 0x09,     // LEN( a string )
        Asc     = 0x0A,     // ASC( a string )

        Rem     = 0x40,     // statements: 0x40 and up
        End     = 0x41,
        List    = 0x42,
        Run     = 0x43,
        New     = 0x44,
        Save    = 0x45,
        Load    = 0x46,
        System  = 0x47,
        Let     = 0x48,
        Print   = 0x49,
        Clr     = 0x4A,
        Goto    = 0x4B,
        Gosub   = 0x4C,
        Return  = 0x4D,
        Pop     = 0x4E,
        If      = 0x4F,
        For     = 0x50,
        Next    = 0x51,
        Con     = 0x52,
        Trace   = 0x53,
        NoTrace = 0x54,
        Dim     = 0x55,
        Input   = 0x56,
        Tab     = 0x57,
        Dsp     = 0x58,
        NoDsp   = 0x59,
        Poke    = 0x5A,
        Call    = 0x5B,
        Pins    = 0x5C,
        PinMode = 0x5D,
        Auto    = 0x5E,
        Man     = 0x5F,
        Del     = 0x60,
        Himem   = 0x61,
        Lomem   = 0x62,
        Sleep   = 0x63,

        Or      = 0x20,     // binary operators, lowest priority first
        And     = 0x21,
        Eq      = 0x22,
        Ne      = 0x23,     // #
        NeAlt   = 0x24,     // <>
        Lt      = 0x25,
        Gt      = 0x26,
        Le      = 0x27,
        Ge      = 0x28,
        Plus    = 0x29,
        Minus   = 0x2A,
        Mul     = 0x2B,
        Div     = 0x2C,
        Mod     = 0x2D,
        Pow     = 0x2E,
        Neg     = 0x2F,     // unary
        Pos     = 0x30,
        Not     = 0x31,
        Abs     = 0x32,     // functions: their '(' is part of them
        Sgn     = 0x33,
        Rnd     = 0x34,
        LParen  = 0x35,
        RParen  = 0x36,
        LetEq   = 0x37,     // an assignment's '='
        Semi    = 0x38,     // PRINT's separators
        Comma   = 0x39,
        Then    = 0x3A,     // IF ... THEN statement
        ThenLine = 0x3B,    // IF ... THEN line
        To      = 0x3C,
        Step    = 0x3D,
        Peek    = 0x3E,     // functions, as ABS(
        PinsFn  = 0x3F,     // PINS( line )
    }

    // Each operator's priority (token - Token.Or), from Integer BASIC's table: the higher binds
    // tighter, and what is stacked is reduced while its priority is at least the arriving one's.
    // A unary operator is stacked at 9, below its arriving 10, so -2^2 is 4 and NOT 1=2 is
    // (NOT 1)=2. A '(' and the functions are markers: 0, never reduced by an operator.
    const byte[] Priorities = {
        3, 4, 6, 6, 6, 6, 6, 6, 6, 7, 7, 8, 8, 8, 9,   // OR AND = # <> < > <= >= + - * / MOD ^
        9, 9, 9,                                        // unary - + NOT
        0, 0, 0, 0,                                     // ABS( SGN( RND( (
        0, 0, 0, 0, 0, 0, 0, 0, 0,                      // ) = ; , THEN THEN TO STEP: never stacked
        0, 0                                            // PEEK( PINS(
    };

    // The keywords and the symbols: [token][length and flags][text], ending with 0.
    // KeywordWhole: must not run on into a letter or a digit (PRINTX is a name).
    // KeywordBuried: ends a name wherever it starts (A26: AND, MOD, OR, STEP, THEN).
    // Neither: a prefix is enough (REMARK is REM ARK, LETB=4 is LET B=4).
    // Entries that start with a symbol are only for LIST.
    const byte KeywordWhole  = 0x80;
    const byte KeywordBuried = 0x40;
    const byte KeywordLength = 0x3F;
    const byte[] Keywords = {
        Token.And,    3 + 0x40, 'A', 'N', 'D',
        Token.Mod,    3 + 0x40, 'M', 'O', 'D',
        Token.Or,     2 + 0x40, 'O', 'R',
        Token.Step,   4 + 0x40, 'S', 'T', 'E', 'P',
        Token.Then,   4 + 0x40, 'T', 'H', 'E', 'N',
        Token.Rem,    3, 'R', 'E', 'M',
        Token.End,    3, 'E', 'N', 'D',
        Token.Let,    3, 'L', 'E', 'T',
        Token.List,   4 + 0x80, 'L', 'I', 'S', 'T',
        Token.Run,    3 + 0x80, 'R', 'U', 'N',
        Token.New,    3 + 0x80, 'N', 'E', 'W',
        Token.Save,   4 + 0x80, 'S', 'A', 'V', 'E',
        Token.Load,   4 + 0x80, 'L', 'O', 'A', 'D',
        Token.System, 6 + 0x80, 'S', 'Y', 'S', 'T', 'E', 'M',
        Token.Print,  5 + 0x80, 'P', 'R', 'I', 'N', 'T',
        Token.Clr,    3 + 0x80, 'C', 'L', 'R',
        Token.Goto,   4 + 0x80, 'G', 'O', 'T', 'O',
        Token.Gosub,  5 + 0x80, 'G', 'O', 'S', 'U', 'B',
        Token.Return, 6 + 0x80, 'R', 'E', 'T', 'U', 'R', 'N',
        Token.Pop,    3 + 0x80, 'P', 'O', 'P',
        Token.If,     2 + 0x80, 'I', 'F',
        Token.For,    3 + 0x80, 'F', 'O', 'R',
        Token.Next,   4 + 0x80, 'N', 'E', 'X', 'T',
        Token.Con,    3 + 0x80, 'C', 'O', 'N',
        Token.Trace,  5 + 0x80, 'T', 'R', 'A', 'C', 'E',
        Token.NoTrace, 7 + 0x80, 'N', 'O', 'T', 'R', 'A', 'C', 'E',
        Token.To,     2 + 0x80, 'T', 'O',
        Token.Dim,    3 + 0x80, 'D', 'I', 'M',
        Token.Input,  5 + 0x80, 'I', 'N', 'P', 'U', 'T',
        Token.Tab,    3 + 0x80, 'T', 'A', 'B',
        Token.Dsp,    3 + 0x80, 'D', 'S', 'P',
        Token.NoDsp,  5 + 0x80, 'N', 'O', 'D', 'S', 'P',
        Token.Peek,   5, 'P', 'E', 'E', 'K', '(',
        Token.PinsFn, 5, 'P', 'I', 'N', 'S', '(',
        Token.Poke,   4 + 0x80, 'P', 'O', 'K', 'E',
        Token.Call,   4 + 0x80, 'C', 'A', 'L', 'L',
        Token.Pins,   4 + 0x80, 'P', 'I', 'N', 'S',
        Token.PinMode, 7 + 0x80, 'P', 'I', 'N', 'M', 'O', 'D', 'E',
        Token.Auto,   4 + 0x80, 'A', 'U', 'T', 'O',
        Token.Man,    3 + 0x80, 'M', 'A', 'N',
        Token.Del,    3 + 0x80, 'D', 'E', 'L',
        Token.Himem,  6, 'H', 'I', 'M', 'E', 'M', ':',
        Token.Lomem,  6, 'L', 'O', 'M', 'E', 'M', ':',
        Token.Sleep,  5 + 0x80, 'S', 'L', 'E', 'E', 'P',
        Token.Len,    4, 'L', 'E', 'N', '(',
        Token.Asc,    4, 'A', 'S', 'C', '(',
        Token.StrEq,  1, '=',
        Token.StrNe,  1, '#',
        Token.StrNeAlt, 2, '<', '>',
        Token.SubOpen, 1, '(',
        Token.ThenLine, 4, 'T', 'H', 'E', 'N',
        Token.Not,    3 + 0x80, 'N', 'O', 'T',
        Token.Abs,    4, 'A', 'B', 'S', '(',
        Token.Sgn,    4, 'S', 'G', 'N', '(',
        Token.Rnd,    4, 'R', 'N', 'D', '(',
        Token.Eq,     1, '=',
        Token.Ne,     1, '#',
        Token.NeAlt,  2, '<', '>',
        Token.Lt,     1, '<',
        Token.Gt,     1, '>',
        Token.Le,     2, '<', '=',
        Token.Ge,     2, '>', '=',
        Token.Plus,   1, '+',
        Token.Minus,  1, '-',
        Token.Mul,    1, '*',
        Token.Div,    1, '/',
        Token.Pow,    1, '^',
        Token.Neg,    1, '-',
        Token.Pos,    1, '+',
        Token.LParen, 1, '(',
        Token.RParen, 1, ')',
        Token.LetEq,  1, '=',
        Token.Semi,   1, ';',
        Token.Comma,  1, ',',
        Token.Quote,  1, '"',
        0
    };

    // ---- Messages (Integer BASIC's own, from Apple's manual; NO FILE and DISK are ours) -----------

    const string msgSyntax  = "SYNTAX";
    const string msgRange   = ">32767";
    const string msgNoEnd   = "NO END";
    const string msgMemFull = "MEM FULL";
    const string msgTooLong = "TOO LONG";
    const string msgNoFile  = "NO FILE";
    const string msgDisk    = "DISK";
    const string msgBadBranch = "BAD BRANCH";
    const string msgBadReturn = "BAD RETURN";
    const string msgBadNext = "BAD NEXT";
    const string msgGosubs  = "16 GOSUBS";
    const string msgFors    = "16 FORS";
    const string msgDim     = "DIM";
    const string msgRangeE  = "RANGE";
    const string msgString  = "STRING";
    const string msgStrOvfl = "STR OVFL";
    const string msg255     = ">255";
    const string msgRetype  = "RETYPE LINE";
    const string msgStars   = "*** ";
    const string msgErr     = " ERR";
    const string msgStopped = "STOPPED";
    const string msgAt      = " AT ";
    const string msgNoRoom  = "not enough memory\n";
    const string extension  = ".int";
}

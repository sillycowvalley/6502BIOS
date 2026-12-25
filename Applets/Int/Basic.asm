unit Basic
{
    friend Console, Tokens, Store, Vars, Eval, Strings, Interp, Flow, Board, Disk, Int;
    // Integer BASIC's state: its zero page, its tables at the top of memory, its tokens, and
    // the one table its keywords, symbols, syntax and messages are in (Applets/Int/Docs/Int.md).

    // ---- Zero page (0x59-0xDF) ----------------------------------------------------------------

    const byte savedSP      = 0x59;     // the stack as int started: errors go back to it
    const byte flags        = 0x5A;     // the bits below (tested with BBS and BBR)
    const byte column       = 0x5B;     // the console's column (0 = start of a line)
    const byte lastKey      = 0x5C;     // the line reader's last character
    const byte ch           = 0x5D;     // Console.Char's character
    const byte autoLineL    = 0x5E;     // AUTO: the next line's number
    const byte autoLineH    = 0x5F;

    // The workspace: arrays and strings grow up from LOMEM to VAREND; the program is at the
    // top, its lines in order from PP to HIMEM, and the names of the variables below it from NP.
    const byte lomemL       = 0x60;
    const byte lomemH       = 0x61;
    const byte varEnd       = 0x62;
    const byte varEndL      = 0x62;
    const byte varEndH      = 0x63;
    const byte pp           = 0x64;
    const byte ppL          = 0x64;
    const byte ppH          = 0x65;
    const byte himem        = 0x66;
    const byte himemL       = 0x66;
    const byte himemH       = 0x67;
    const byte np           = 0x68;
    const byte npL          = 0x68;
    const byte npH          = 0x69;
    const byte names        = 0x6A;     // how many names there are (at most 128)
    const byte oldNpL       = 0x6B;     // np and names before the line being tokenized
    const byte oldNpH       = 0x6C;
    const byte oldNames     = 0x6D;
    const byte autoStepL    = 0x6E;     // AUTO's step: 0 when it is off
    const byte autoStepH    = 0x6F;

    const byte lp           = 0x70;     // a line's record; Y is the place in it, all through
    const byte lpL          = 0x70;
    const byte lpH          = 0x71;
    const byte tok          = 0x72;     // the buffer the typed line is tokenized into
    const byte tokL         = 0x72;
    const byte tokH         = 0x73;
    const byte src          = 0x74;     // moves
    const byte srcL         = 0x74;
    const byte srcH         = 0x75;
    const byte dst          = 0x76;
    const byte dstL         = 0x76;
    const byte dstH         = 0x77;
    const byte distL        = 0x78;     // how far
    const byte distH        = 0x79;

    const byte kw           = 0x7A;     // a byte of Words, or of the names
    const byte kwL          = 0x7A;
    const byte kwH          = 0x7B;
    const byte token        = 0x7C;     // the word Tokens.Find found
    const byte after        = 0x7D;     // and the index in InBuf after it
    const byte scan         = 0x7E;     // the index in InBuf
    const byte tokLen       = 0x7F;     // bytes written to tok
    const byte nameStart    = 0x80;     // a name's first character in InBuf
    const byte lineNoL      = 0x81;     // the line to find or enter: its high byte has bit 7 set,
    const byte lineNoH      = 0x82;     // as in a record
    const byte lastNoL      = 0x83;     // LIST and DEL: the last line
    const byte lastNoH      = 0x84;
    const byte pending      = 0x85;     // LIST: 1 = a blank is owed, 0x80 = after a ':'
    const byte pad          = 0x86;     // Console.Number: the least columns
    const byte temp         = 0x87;
    const byte temp2        = 0x88;

    const byte opA          = 0x89;     // arithmetic: the value, and an operator's right side
    const byte opAL         = 0x89;
    const byte opAH         = 0x8A;
    const byte opB          = 0x8B;     // its left side
    const byte opBL         = 0x8B;
    const byte opBH         = 0x8C;
    const byte min          = 0x8D;     // the priority an operator must be above to be taken now
    const byte sign         = 0x8E;     // a result's sign (bit 7)
    const byte restL        = 0x8F;     // a division's remainder, a multiplication's sum
    const byte restH        = 0x90;
    const byte baseL        = 0x91;     // ^: what is multiplied, and how many times
    const byte baseH        = 0x92;
    const byte timesL       = 0x93;
    const byte timesH       = 0x94;
    const byte rndL         = 0x95;     // RND's last number (0: start from 1)
    const byte rndH         = 0x96;

    const byte vp           = 0x97;     // an array's element, or a string
    const byte vpL          = 0x97;
    const byte vpH          = 0x98;
    const byte sPtr         = 0x99;     // a string operand: its first character
    const byte sPtrL        = 0x99;
    const byte sPtrH        = 0x9A;
    const byte sLen         = 0x9B;     // and its length
    const byte sFirst       = 0x9C;     // A$(i,j): i - 1
    const byte lastDim      = 0x9D;     // the last variable DIM made

    const byte tp           = 0x9E;     // Y, kept while it is used for something else
    const byte forSp        = 0x9F;     // open FOR loops: 0-16
    const byte gosubSp      = 0xA0;     // open GOSUBs: 16-32
    const byte contLpL      = 0xA1;     // where Ctrl+C stopped, for CON (contLpH 0: nowhere)
    const byte contLpH      = 0xA2;
    const byte contY        = 0xA3;
    const byte inputY       = 0xA4;     // INPUT: where its statement starts
    const byte question     = 0xA5;     // INPUT: '?' or 0, printed before a line is read
    const byte replies      = 0xA6;     // INPUT: not 0 when the line read has another reply
    const byte pin          = 0xA7;
    const byte pinCall      = 0xA8;
    const byte claimL       = 0xA9;     // LOMEM's lowest
    const byte claimH       = 0xAA;
    const byte fileIndex    = 0xAB;     // LOAD: the next byte of FileDataBuffer
    const byte quote        = 0xAC;     // the character that ends a file name
    const byte sLast        = 0xAD;     // A$(i,j): j (0: to the end)

    // The bits of flags, by number.
    //   0  output goes to the file SAVE is writing
    //   1  LOAD is entering a file's lines: an error shows the line
    //   2  a line is being tokenized: an error forgets the names it made
    //   3  int NAME: leave when the program ends
    //   4  TRACE
    //   5  the line tokenized has a number
    const byte KeepFlags    = 0b00011000;

    // ---- The tables at the top of memory (0xD700-0xDFFF) ----------------------------------------
    // Fixed places, so they are indexed directly; the program's file holds none of them. A
    // variable is a number from 0x80 to 0xFF, so the lower halves of its pages are free.

    const uint Top          = 0xD700;   // HIMEM's highest: the workspace ends here
    const uint PlaceL       = 0xD700 - 1;   // where FOR (1-16) and GOSUB (17-32) go back to:
    const uint PlaceH       = 0xD720 - 1;   // the record
    const uint PlaceY       = 0xD740 - 1;   // and the token
    const uint ForVar       = 0xD760 - 1;   // FOR's (1-16): the variable
    const uint LimitL       = 0xD770 - 1;
    const uint LimitH       = 0xD780 - 1;
    const uint StepL        = 0xD790 - 1;
    const uint StepH        = 0xD7A0 - 1;
    const uint LineCacheH   = 0xD800;   // the line cache, by a line number's low byte: its high
    const uint LineCacheL   = 0xD900;   // byte (0: empty) and its record's address (low, high)
    const uint LineCacheP   = 0xDA00;
    const uint LineA        = 0xDC00;   // the typed line, tokenized into one or the other
    const uint LineB        = 0xDD00;
    const uint Watched      = 0xDB00;   // DSP: not 0 for a variable it reports
    const uint Path         = 0xDB00;   // (lower half) the path SAVE and LOAD use
    const uint ValuesH      = 0xDE00;   // the variables: a number, or where an array or a string is
    const uint InBuf        = 0xDE00;   // (lower half) the typed line in upper case, ending with 0
    const uint ValuesL      = 0xDF00;   // (its lower half stays 0: the string of a name not DIMmed)

    const byte maxLine      = 127;      // characters in a typed line
    const byte maxFors      = 16;
    const byte maxGosubs    = 32;       // gosubSp's last
    const byte stackFloor   = 0x48;     // nested parentheses stop here: *** TOO LONG ERR

    // ---- Tokens --------------------------------------------------------------------------------
    // A line's record is [length][line number][tokens][EOL], the number's high byte with bit 7
    // set. After the last line is one more record, of length 0: the token NoEnd, and the number
    // 0xFFFF, so a search always stops.
    // A byte with bit 7 set is a variable's number, or a character in a text. A token below is
    // a word of the table (its position there), or one of the last few, which have no word:
    //   Num low high; Quote and Text, then their characters; Arr n (its '(' is in its name);
    //   Str n (a string, and perhaps a '(' after it).

    enum Token
    {
        EOL     = 0,
        Colon   = 1,
        Comma   = 2,
        Semi    = 3,
        RParen  = 4,
        To      = 5,
        Eq      = 6,        // operators from here: Priorities and the evaluator's tables
        Ne      = 7,
        NeAlt   = 8,
        Le      = 9,
        Ge      = 10,
        Lt      = 11,
        Gt      = 12,
        Plus    = 13,
        Minus   = 14,
        Mul     = 15,
        Div     = 16,
        Pow     = 17,
        Mod     = 18,       // these five end a name wherever they start in it
        And     = 19,
        Or      = 20,
        Step    = 21,
        Then    = 22,
        Rem     = 23,       // the run loop's table starts here
        End     = 24,
        Let     = 25,
        Not     = 26,       // what an operand may start with
        LParen  = 27,
        Abs     = 28,
        Sgn     = 29,
        Rnd     = 30,
        Peek    = 31,
        PinsFn  = 32,
        Len     = 33,
        Asc     = 34,
        List    = 35,       // the other statements
        Run     = 36,
        New     = 37,
        Save    = 38,
        Load    = 39,
        System  = 40,
        Print   = 41,
        Clr     = 42,
        Goto    = 43,
        Gosub   = 44,
        Return  = 45,
        Pop     = 46,
        If      = 47,
        For     = 48,
        Next    = 49,
        Con     = 50,
        Trace   = 51,
        NoTrace = 52,
        Dim     = 53,
        Input   = 54,
        Tab     = 55,
        Dsp     = 56,
        NoDsp   = 57,
        Poke    = 58,
        Call    = 59,
        Pins    = 60,
        PinMode = 61,
        Auto    = 62,
        Man     = 63,
        Del     = 64,
        Himem   = 65,
        Lomem   = 66,
        Sleep   = 67,
        Num     = 68,       // no word: in a statement's place, IF ... THEN line
        Quote   = 69,
        Text    = 70,
        Arr     = 71,
        Str     = 72,
        NoEnd   = 73,
    }

    // What may follow a word: codes after it in Words. A token below 7 stands for itself, and
    // must be there; the others are Tokens' elements.
    enum Code
    {
        Expr    = 7,        // an expression
        AtEnd   = 8,        // the statement may end here
        More    = 9,        // a ',', or the statement ends
        Number  = 10,       // a number variable, and nothing after its name
        Var     = 11,       // any variable
        DimVar  = 12,       // name(size) or name$(size)
        Assign  = 13,       // variable = value
        Text    = 14,       // a remark
        File    = 15,       // a file name
        Item    = 16,       // PRINT's: a string, an expression, or nothing before a ';' or ','
        Sep     = 17,       // ';' or ','
        Str     = 18,       // a string
        Operand = 19,       // an operand
        Then    = 20,       // THEN line, or THEN statement
        Step    = 21,       // STEP, or the statement ends
        Prompt  = 22,       // INPUT's "prompt",
        Loop    = 23,       // back to the word's first code
    }

    // The words, in token order: the characters, the last with bit 7 set, then the codes of
    // what follows. LIST, the tokenizer and the error messages all read this table.
    const byte Last = 0x80;
    const byte[] Words = {
        ':'+Last, ','+Last, ';'+Last, ')'+Last, 'T', 'O'+Last,
        '='+Last, '#'+Last, '<', '>'+Last, '<', '='+Last, '>', '='+Last, '<'+Last, '>'+Last,
        '+'+Last, Code.Operand, '-'+Last, Code.Operand, '*'+Last, '/'+Last, '^'+Last,
        "MO", 'D'+Last, "AN", 'D'+Last, "O", 'R'+Last, "STE", 'P'+Last, "THE", 'N'+Last,
        "RE", 'M'+Last, Code.Text,
        "EN", 'D'+Last,
        "LE", 'T'+Last, Code.Assign,
        "NO", 'T'+Last, Code.Operand,
        '('+Last, Code.Expr, Token.RParen,
        "ABS", '('+Last, Code.Expr, Token.RParen,
        "SGN", '('+Last, Code.Expr, Token.RParen,
        "RND", '('+Last, Code.Expr, Token.RParen,
        "PEEK", '('+Last, Code.Expr, Token.RParen,
        "PINS", '('+Last, Code.Expr, Token.RParen,
        "LEN", '('+Last, Code.Str, Token.RParen,
        "ASC", '('+Last, Code.Str, Token.RParen,
        "LIS", 'T'+Last, Code.AtEnd, Code.Expr, Code.More, Code.Expr,
        "RU", 'N'+Last, Code.AtEnd, Code.Expr,
        "NE", 'W'+Last,
        "SAV", 'E'+Last, Code.File,
        "LOA", 'D'+Last, Code.File,
        "SYSTE", 'M'+Last,
        "PRIN", 'T'+Last, Code.AtEnd, Code.Item, Code.AtEnd, Code.Sep, Code.Loop,
        "CL", 'R'+Last,
        "GOT", 'O'+Last, Code.Expr,
        "GOSU", 'B'+Last, Code.Expr,
        "RETUR", 'N'+Last,
        "PO", 'P'+Last,
        "I", 'F'+Last, Code.Expr, Code.Then,
        "FO", 'R'+Last, Code.Number, Token.Eq, Code.Expr, Token.To, Code.Expr, Code.Step, Code.Expr,
        "NEX", 'T'+Last, Code.Number,
        "CO", 'N'+Last,
        "TRAC", 'E'+Last,
        "NOTRAC", 'E'+Last,
        "DI", 'M'+Last, Code.DimVar, Code.More, Code.Loop,
        "INPU", 'T'+Last, Code.Prompt, Code.Var, Code.More, Code.Loop,
        "TA", 'B'+Last, Code.Expr,
        "DS", 'P'+Last, Code.Number,
        "NODS", 'P'+Last, Code.Number,
        "POK", 'E'+Last, Code.Expr, Token.Comma, Code.Expr,
        "CAL", 'L'+Last, Code.Expr,
        "PIN", 'S'+Last, Code.Expr, Token.Comma, Code.Expr,
        "PINMOD", 'E'+Last, Code.Expr, Token.Comma, Code.Expr,
        "AUT", 'O'+Last, Code.Expr, Code.More, Code.Expr,
        "MA", 'N'+Last,
        "DE", 'L'+Last, Code.Expr, Code.More, Code.Expr,
        "HIMEM", ':'+Last, Code.Expr,
        "LOMEM", ':'+Last, Code.Expr,
        "SLEE", 'P'+Last, Code.Expr,
        // the messages: Integer BASIC's own, from Apple's manual (NO FILE and DISK are ours)
        "SYNTA", 'X'+Last,
        ">3276", '7'+Last,
        "NO EN", 'D'+Last,
        "MEM FUL", 'L'+Last,
        "TOO LON", 'G'+Last,
        "NO FIL", 'E'+Last,
        "DIS", 'K'+Last,
        "BAD BRANC", 'H'+Last,
        "BAD RETUR", 'N'+Last,
        "BAD NEX", 'T'+Last,
        "16 GOSUB", 'S'+Last,
        "16 FOR", 'S'+Last,
        "DI", 'M'+Last,
        "RANG", 'E'+Last,
        "STRIN", 'G'+Last,
        "STR OVF", 'L'+Last,
        ">25", '5'+Last,
        "RETYPE LIN", 'E'+Last,
        "***", ' '+Last,
        " ER", 'R'+Last,
        "STOPPE", 'D'+Last,
        " AT", ' '+Last
    };

    // The messages' places in Words.
    enum Message
    {
        Syntax  = 68,
        Range32 = 69,
        NoEnd   = 70,
        MemFull = 71,
        TooLong = 72,
        NoFile  = 73,
        Disk    = 74,
        BadBranch = 75,
        BadReturn = 76,
        BadNext = 77,
        Gosubs  = 78,
        Fors    = 79,
        Dim     = 80,
        Range   = 81,
        String  = 82,
        StrOvfl = 83,
        Over255 = 84,
        Retype  = 85,
        Stars   = 86,
        Err     = 87,
        Stopped = 88,
        At      = 89,
    }

    // Each token's priority as an operator, up to THEN (0: not one, so it ends an expression).
    // The higher binds tighter; equal ones go left to right. - and NOT before an operand bind
    // tighter than all (Unary), so -2^2 is 4 and NOT 1=2 is (NOT 1)=2.
    const byte Unary = 7;
    const byte[] Priorities = {
        0, 0, 0, 0, 0, 0,               // the end : , ; ) TO
        3, 3, 3, 3, 3, 3, 3,            // = # <> <= >= < >
        4, 4, 5, 5, 6, 5, 2, 1,         // + - * / ^ MOD AND OR
        0, 0                            // STEP THEN
    };
}

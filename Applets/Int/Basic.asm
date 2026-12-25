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
    // top, its lines in order from PP to HIMEM.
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
    const byte names        = 0x68;     // the next name's number: 0x80 and up (0: no more)
    const byte oldNames     = 0x69;     // as names, before the line being tokenized
    const byte autoStepL    = 0x6E;     // AUTO's step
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
    const byte nameStart    = 0x7F;     // a name's first character in InBuf
    const byte tokLen       = 0x80;     // bytes written to tok; as in a record, before
    const byte lineNoL      = 0x81;     // the line to find or enter (its high byte has bit 7
    const byte lineNoH      = 0x82;     // set)
    const byte lastNoL      = 0x83;     // LIST and DEL: the last line
    const byte lastNoH      = 0x84;
    const byte pending      = 0x85;     // LIST: 1 = a blank is owed, 0x80 = after a ':'
    const byte pad          = 0x86;     // Console.Number: the least columns
    const byte temp         = 0x87;
    const byte temp2        = 0x88;
    const byte oper         = 0x87;     // Eval: the operator, and where its right side starts
    const byte right        = 0x88;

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
    const byte times        = 0x91;     // ^: how many times, and what is multiplied (as opA, opB)
    const byte timesL       = 0x91;
    const byte timesH       = 0x92;
    const byte baseL        = 0x93;
    const byte baseH        = 0x94;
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
    const byte inputY       = 0xA1;     // INPUT: after its word
    const byte question     = 0xA2;     // INPUT: '?' or 0, printed before a line is read
    const byte replies      = 0xA3;     // INPUT: not 0 when the line read has another reply
    const byte pin          = 0xA4;
    const byte pinCall      = 0xA5;
    const byte quote        = 0xA6;     // the characters that end a text, in the tokenizer
    const byte stop         = 0xA7;
    const byte sLast        = 0xA8;     // A$(i,j): j (0: to the end)
    const byte firstZP      = 0x59;
    const byte lastZP       = 0xA8;

    // The bits of flags, by number.
    //   0  output goes to the file SAVE is writing
    //   1  LOAD is entering a file's lines: an error shows the line
    //   2  DEL, not LIST, is going through the lines
    //   3  int NAME: leave when the program ends
    //   4  TRACE
    //   5  the line tokenized has a number
    //   6  AUTO
    const byte KeepFlags    = 0b01011000;

    // ---- The tables at the top of memory (0xD300-0xDFFF) ----------------------------------------
    // Fixed places, so they are indexed directly; the program's file holds none of them. A
    // variable is a number from 0x80 to 0xFF, so the lower halves of its pages are free.

    const uint Top          = 0xD300;   // HIMEM's highest: the workspace ends here
    const uint Names        = 0xD301;   // the variables' names in the order of their numbers,
    const uint NamesFull    = 0xD600;   // each one's last character with bit 7 set
    const uint PlaceL       = 0xD700 - 1;   // places in the program: where FOR (1-16) and
    const uint PlaceH       = 0xD721 - 1;   // GOSUB (17-32) go back to, and CON (33): the
    const uint PlaceY       = 0xD742 - 1;   // record (0: nowhere), and the token in it
    const uint ForVar       = 0xD763 - 1;   // FOR's (1-16): the variable
    const uint LimitL       = 0xD773 - 1;
    const uint LimitH       = 0xD783 - 1;
    const uint StepL        = 0xD793 - 1;
    const uint StepH        = 0xD7A3 - 1;
    const uint LineCacheH   = 0xD800;   // the line cache, by a line number's low byte: its high
    const uint LineCacheL   = 0xD900;   // byte (0: empty) and its record's address (low, high)
    const uint LineCacheP   = 0xDA00;
    const uint LineA        = 0xDC00;   // the typed line, tokenized into one or the other
    const uint LineB        = 0xDD00;
    const uint Watched      = 0xDB00;   // DSP: not 0 for a number variable it reports
    const uint Lengths      = 0xDB00;   // the length of a string variable
    const uint Path         = 0xDB00;   // (lower half) the path SAVE and LOAD use
    const uint ValuesH      = 0xDE00;   // the variables: a number, or where an array or a string is
    const uint InBuf        = 0xDE00;   // (lower half) the typed line in upper case, ending with 0
    const uint ValuesL      = 0xDF00;

    const byte maxLine      = 127;      // characters in a typed line
    const byte maxFors      = 16;
    const byte maxGosubs    = 32;       // gosubSp's last
    const byte cont         = 33;       // CON's place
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
        Step    = 13,       // these five end a name wherever they start in it
        Then    = 14,
        Mod     = 15,
        And     = 16,
        Or      = 17,
        Pow     = 18,
        Mul     = 19,
        Div     = 20,
        Plus    = 21,       // what an operand may start with: + and -
        Minus   = 22,
        Len     = 23,       // a string in brackets
        Asc     = 24,
        Not     = 25,       // an operand
        LParen  = 26,       // a number in brackets: from here to Sleep an expression comes first
        Abs     = 27,
        Sgn     = 28,
        Rnd     = 29,
        Peek    = 30,
        PinsFn  = 31,
        Goto    = 32,       // the statements that start with an expression
        Gosub   = 33,
        If      = 34,
        Tab     = 35,
        Poke    = 36,
        Call    = 37,
        PinMode = SysCall.PinMode / 2,      // 38: Board.Pins uses its number so
        Auto    = 39,
        Pins    = SysCall.PinWrite / 2,     // 40
        Del     = 41,
        Himem   = 42,
        Lomem   = 43,
        Sleep   = 44,
        List    = 45,       // the other statements
        Run     = 46,
        New     = 47,
        Save    = 48,
        Load    = 49,
        System  = 50,
        Print   = 51,
        Clr     = 52,
        Return  = 53,
        Pop     = 54,
        For     = 55,
        Next    = 56,
        Con     = 57,
        Trace   = 58,
        NoTrace = 59,
        Dim     = 60,
        Input   = 61,
        Dsp     = 62,
        NoDsp   = 63,
        Man     = 64,
        Rem     = 65,
        End     = 66,
        Let     = 67,
        Num     = 68,       // no word: in a statement's place, IF ... THEN line
        Arr     = 69,
        Str     = 70,
        NoEnd   = 71,
        Quote   = 72,
        Text    = 73,
    }

    // What may follow a word: codes after it in Words (and an expression before that, after the
    // words from LParen to Sleep). A token below 7 stands for itself, and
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
        "STE", 'P'+Last, "THE", 'N'+Last, "MO", 'D'+Last, "AN", 'D'+Last, "O", 'R'+Last,
        '^'+Last, '*'+Last, '/'+Last, '+'+Last, Code.Operand, '-'+Last, Code.Operand,
        "LEN", '('+Last, Code.Str, Token.RParen,
        "ASC", '('+Last, Code.Str, Token.RParen,
        "NO", 'T'+Last, Code.Operand,
        '('+Last, Token.RParen,
        "ABS", '('+Last, Token.RParen,
        "SGN", '('+Last, Token.RParen,
        "RND", '('+Last, Token.RParen,
        "PEEK", '('+Last, Token.RParen,
        "PINS", '('+Last, Token.RParen,
        "GOT", 'O'+Last,
        "GOSU", 'B'+Last,
        "I", 'F'+Last, Code.Then,
        "TA", 'B'+Last,
        "POK", 'E'+Last, Token.Comma, Code.Expr,
        "CAL", 'L'+Last,
        "PINMOD", 'E'+Last, Token.Comma, Code.Expr,
        "AUT", 'O'+Last, Code.More, Code.Expr,
        "PIN", 'S'+Last, Token.Comma, Code.Expr,
        "DE", 'L'+Last, Code.More, Code.Expr,
        "HIMEM", ':'+Last,
        "LOMEM", ':'+Last,
        "SLEE", 'P'+Last,
        "LIS", 'T'+Last, Code.AtEnd, Code.Expr, Code.More, Code.Expr,
        "RU", 'N'+Last, Code.AtEnd, Code.Expr,
        "NE", 'W'+Last,
        "SAV", 'E'+Last, Code.File,
        "LOA", 'D'+Last, Code.File,
        "SYSTE", 'M'+Last,
        "PRIN", 'T'+Last, Code.AtEnd, Code.Item, Code.AtEnd, Code.Sep, Code.Loop,
        "CL", 'R'+Last,
        "RETUR", 'N'+Last,
        "PO", 'P'+Last,
        "FO", 'R'+Last, Code.Number, Token.Eq, Code.Expr, Token.To, Code.Expr, Code.Step, Code.Expr,
        "NEX", 'T'+Last, Code.Number,
        "CO", 'N'+Last,
        "TRAC", 'E'+Last,
        "NOTRAC", 'E'+Last,
        "DI", 'M'+Last, Code.DimVar, Code.More, Code.Loop,
        "INPU", 'T'+Last, Code.Prompt, Code.Var, Code.More, Code.Loop,
        "DS", 'P'+Last, Code.Number,
        "NODS", 'P'+Last, Code.Number,
        "MA", 'N'+Last,
        "RE", 'M'+Last, Code.Text,
        "EN", 'D'+Last,
        "LE", 'T'+Last, Code.Assign,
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
        "RANG", 'E'+Last,
        "STRIN", 'G'+Last,
        "STR OVF", 'L'+Last,
        ">25", '5'+Last,
        "RETYPE LINE", '\n'+Last,
        "***", ' '+Last,
        " ERR\n", 0x07+Last,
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
        Range   = 80,
        String  = 81,
        StrOvfl = 82,
        Over255 = 83,
        Retype  = 84,
        Stars   = 85,
        Err     = 86,
        Stopped = 87,
        At      = 88,
        Dim     = 60,       // DIM's own word
    }

    // Each token's priority as an operator, up to - (0: not one, so it ends an expression). The
    // higher binds tighter; equal ones go left to right. - and NOT before an operand bind
    // tighter than all (Unary), so -2^2 is 4 and NOT 1=2 is (NOT 1)=2.
    // The low three bits are what a comparison is true for: 1 = less, 2 = equal, 4 = greater.
    const byte Unary = 7 * 8;
    const byte Compares = 3 * 8;
    const byte[] Priorities = {
        0, 0, 0, 0, 0, 0,               // the end : , ; ) TO
        Compares + 2, Compares + 5, Compares + 5, Compares + 3, Compares + 6,   // = # <> <= >=
        Compares + 1, Compares + 4,     // < >
        0, 0, 5 * 8, 2 * 8, 1 * 8,      // STEP THEN MOD AND OR
        6 * 8, 5 * 8, 5 * 8, 4 * 8, 4 * 8   // ^ * / + -
    };
}

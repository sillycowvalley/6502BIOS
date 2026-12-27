unit Basic
{
    friend Console, Tokens, Store, Vars, Eval, Strings, Interp, Flow, Board, Disk, Int, Int6502;
    // Integer BASIC's state: its zero page, its tables at the top of memory, its tokens, and
    // the one table its keywords, symbols, syntax and messages are in (Applets/Int/Docs/Int.md).

    // ---- Zero page (0x59-0xDF) ----------------------------------------------------------------

    const byte savedSP      = 0x59;     // the stack as int started: errors go back to it
    const byte column       = 0x5A;     // the console's column (0 = start of a line)
    const byte ch           = 0x5C;     // Console.Char's character

    // Each of these is on when its bit 7 is set.
    const byte saving       = 0x5D;     // output goes to the file SAVE is writing
    const byte loading      = 0x5E;     // LOAD is entering a file's lines: an error shows the line
    const byte deleting     = 0x5F;     // DEL, not LIST, is going through the lines
    const byte leaving      = 0x69;     // int NAME: leave when the program ends
    const byte tracing      = 0x6A;     // TRACE


    // The workspace: arrays and strings grow up from LOMEM to VAREND; the program is at the
    // top, its lines in order from PP; after it are the variables' names, and their values up to
    // HIMEM, which is a page.
    const byte lomemH       = 0x61;     // LOMEM, which is a page too
    const byte varEnd       = 0x62;
    const byte varEndL      = 0x62;
    const byte varEndH      = 0x63;
    const byte pp           = 0x64;
    const byte ppL          = 0x64;
    const byte ppH          = 0x65;
    const byte values       = 0x66;     // the last page before HIMEM: variable 0x80 + n is 2 n into it
    const byte valuesH      = 0x67;
    const byte names        = 0x68;     // the next name's number: 0xFE and down (0x7F: no more)
    const byte autoStepL    = 0x6E;     // AUTO's step
    const byte autoStepH    = 0x6F;

    const byte lp           = 0x70;     // a line's record; Y is the place in it, all through
    const byte lpL          = 0x70;
    const byte lpH          = 0x71;
    const byte nm           = 0x72;     // the byte before the names: the last record's last
    const byte nmL          = 0x72;
    const byte nmH          = 0x73;
    const byte src          = 0x74;     // moves (its low byte is always 0)
    const byte srcL         = 0x74;
    const byte srcH         = 0x75;
    const byte dst          = 0x76;
    const byte dstL         = 0x76;
    const byte dstH         = 0x77;
    const byte distL        = 0x78;     // how far

    const byte kw           = 0x7A;     // a byte of Words, or of the names
    const byte kwL          = 0x7A;
    const byte kwH          = 0x7B;
    const byte token        = 0x7C;     // the word Tokens.Find looked for last: the one it found
    const byte after        = 0x7D;     // and the index in InBuf after it
    const byte scan         = 0x7E;     // the index in InBuf
    const byte nameStart    = 0x7F;     // a name's first character in InBuf
    const byte tokLen       = 0x80;     // bytes written to Line; as in a record, before
    const byte lineNo       = 0x81;     // the line to find or enter (its high byte has bit 7 set);
    const byte lineNoL      = 0x81;     // POKE's address, PINS' mask (Board.second)
    const byte lineNoH      = 0x82;
    const byte lastNoL      = 0x83;     // LIST and DEL: the last line
    const byte lastNoH      = 0x84;
    const byte pad          = 0x86;     // Console.Number: the least columns
    const byte temp         = 0x87;

    const byte opA          = 0x89;     // arithmetic: the value, and an operator's right side
    const byte opAL         = 0x89;
    const byte opAH         = 0x8A;
    const byte opB          = 0x8B;     // its left side
    const byte opBL         = 0x8B;
    const byte opBH         = 0x8C;
    const byte sign         = 0x8E;     // a result's sign (bit 7)
    const byte restL        = 0x8F;     // a division's remainder, a multiplication's sum (its low byte)
    const byte restH        = 0x90;
    const byte times        = 0x91;     // ^: how many times, and what is multiplied (as opA, opB)
    const byte timesL       = 0x91;
    const byte timesH       = 0x92;
    const byte baseL        = 0x93;
    const byte baseH        = 0x94;
    const byte rndL         = 0x95;     // RND's last number (never 0)
    const byte rndH         = 0x96;

    const byte vp           = 0x1B;     // a value's high byte (its low one is before it)
    const byte vpL          = 0x1B;
    const byte vpH          = 0x1C;
    const byte sPtr         = ZP.STR;   // a string operand: its first character. It is where the BIOS wants
    const byte sPtrL        = ZP.STRL;  // a file's name, and printing and reading keys leave it alone
    const byte sPtrH        = ZP.STRH;
    const byte sLen         = 0x9B;     // and its length
    const byte sFirst       = 0x1D;     // A$(i,j): i - 1
    const byte lastDim      = 0x9D;     // the last variable DIM made: its place in Values

    const byte tp           = 0x9E;     // Y, kept while it is used for something else
    const byte forSp        = 0x9F;     // open FOR loops: 0-16
    const byte gosubSp      = 0xA0;     // open GOSUBs: 128-144
    const byte inputY       = 0xA1;     // INPUT: after its word
    const byte replyY       = 0xA2;     // INPUT: the first variable for the reply line
    const byte replies      = 0xA3;     // INPUT: 0: no reply left on the line
    const byte pin          = 0xA4;
    const byte pinCall      = 0xA5;
    const byte quote        = 0xA6;     // the character that ends a text, in the tokenizer
    const byte sLast        = 0xA8;     // A$(i,j): j (255: to the end)
    const byte from         = 0xA9;     // GOTO: where its number's high byte is, if it can be an address
    const byte autoLineL    = 0xAA;     // AUTO: the next line's number, as lineNo: bit 7 of autoLineH is AUTO itself
    const byte autoLineH    = 0xAB;
    const byte to           = 0xAC;     // the string to assign to: its room (its length is after it)
    const byte toL          = 0xAC;
    const byte toH          = 0xAD;
    const byte toFirst      = 0xAE;     // where in it, less 1
    const byte toPtr        = 0xAF;     // and that place
    const byte toPtrL       = 0xAF;
    const byte toPtrH       = 0xB0;
    const byte watching     = 0xB1;     // DSP has been used
    const byte shift        = 0xB2;     // an address in a line is this many pages up, so that its bit 15 is set
    const byte key          = 0xB3;     // PEEK(-16384): the last key, with bit 7 set, until POKE -16368,0
    const byte firstZP      = 0x59;
    const byte lastZP       = 0xB3;
    const byte appleIO      = 0xC0;     // the page of the Apple II's keyboard

    // ---- Fixed memory: the last two pages below the 1.5 KB for the screen's driver -------------------------------------------

    const uint Top          = 0xD800;   // HIMEM's highest: the workspace ends here
    const uint Line         = 0xD800;   // the typed line, as a record; it is made from
    const uint InBuf        = 0xD899;   // the line in upper case, ending with 0: its tokens never
                                        // pass the character read
    const byte maxLine      = 179;      // characters in a typed line
    // The open loops: FOR's own five tables, 1 to 16 in each, then the places in the program: FOR's (1 to 16),
    // GOSUB's (17 to 32) and CON's (33). (Flow.shut goes through them all.)
    const uint LimitL       = 0xD94D - 1;
    const uint LimitH       = LimitL + maxFors;
    const uint StepL        = LimitH + maxFors;
    const uint StepH        = StepL + maxFors;
    const uint ForVar       = StepH + maxFors;  // its variable
    const uint PlaceL       = ForVar + maxFors; // the record, less nm, and the token (0: nowhere)
    const uint PlaceH       = PlaceL + cont;
    const uint PlaceY       = PlaceH + cont;
    const byte maxFors      = 16;
    const byte noGosubs     = 16;       // gosubSp's first,
    const byte maxGosubs    = 32;       // and its last
    const byte cont         = 33;       // CON's place
    const byte stackFloor   = 0x40;     // nested parentheses stop here, *** TOO LONG ERR: what comes after takes 36 bytes
                                        // at the most, and the BIOS's interrupts 22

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
        Step    = 6,        // Step to Pow that end with a letter end a name wherever they start in it
        Then    = 7,
        Or      = 8,        // the operators, to Pow, each after those that bind less tightly
        And     = 9,
        Eq      = 10,       // (the comparisons: see Binding)
        Ne      = 11,
        NeAlt   = 12,
        Le      = 13,
        Ge      = 14,
        Lt      = 15,
        Gt      = 16,
        Minus   = 17,       // what an operand may start with: - and +
        Plus    = 18,
        Mul     = 19,
        Div     = 20,
        Mod     = 21,
        Pow     = 22,
        Len     = 23,       // a string in brackets
        Asc     = 24,
        Not     = 25,       // an operand
        LParen  = 26,       // a number in brackets: from here to Gosub an expression comes first
        Abs     = 27,
        Sgn     = 28,
        Rnd     = 29,
        Peek    = 30,
        PinsFn  = 31,
        If      = 32,       // the statements that start with a number
        Tab     = 33,       // (Tab to NoDsp end where the letters do: see Tokens.Find)
        Poke    = 34,
        Call    = 35,
        Himem   = 36,
        Lomem   = 37,
        PinMode = SysCall.PinMode / 2,      // 38: Board.Pins uses its number so
        Auto    = 39,
        Pins    = SysCall.PinWrite / 2,     // 40
        Del     = 41,
        Vtab    = 42,
        Sleep   = 43,
        Goto    = 44,       // (these two work their number out themselves)
        Gosub   = 45,
        List    = 46,       // the other statements
        Run     = 47,
        New     = 48,
        Save    = 49,
        Load    = 50,
        System  = 51,
        Print   = 52,
        Clr     = 53,
        Return  = 54,
        Pop     = 55,
        Con     = 56,
        Man     = 57,
        Dim     = 58,
        NoTrace = 59,       // (Interp.trace: bit 7 of twice the token is clear, and of twice Trace set)
        NoDsp   = 60,       // (Interp.dsp: bit 1 is clear, and set in Dsp)
        Next    = 61,
        Dsp     = 62,
        Input   = 63,
        Trace   = 64,
        For     = 65,
        Rem     = 66,
        End     = 67,
        Let     = 68,
        TextOn  = 69,       // TEXT
        Num     = 70,       // no word: in a statement's place, IF ... THEN line
        Arr     = 71,       // (odd, and Str even: Vars.item)
        Str     = 72,
        NoEnd   = 73,
        Quote   = 74,
        Text    = 0x60,     // (and no character of InBuf: Tokens.remark)
    }

    // What may follow a word: codes after it in Words (and an expression before that, after the
    // words from LParen to Gosub). A token below 11 stands for itself, and must be there; the
    // others are Tokens' elements.
    enum Code
    {
        Expr    = 11,       // an expression
        AtEnd   = 12,       // the statement may end here
        More    = 11 + Token.Comma,     // 13: a ',', or the statement ends
        Number  = 14,       // a number variable, and nothing after its name
        Var     = 15,       // any variable
        DimVar  = 16,       // name(size) or name$(size)
        Step    = 11 + Token.Step,      // 17: STEP, or the statement ends
        Assign  = 18,       // variable = value
        Text    = 19,       // a remark's text
        File    = 20,       // a file name
        Item    = 21,       // PRINT's: a string, an expression, or nothing before a ';' or ','
        Sep     = 22,       // ';' or ','
        Str     = 23,       // a string
        Operand = 24,       // an operand
        Then    = 25,       // THEN line, or THEN statement
        Prompt  = 26,       // INPUT's "prompt",
        Loop5   = 27,       // back to the word's first code: 5, 4 or 3 places back from the one after this
        Loop4   = 28,
        Loop3   = 29,
    }

    // The words, in token order: the characters, the last with bit 7 set, then the codes of
    // what follows. LIST, the tokenizer and the error messages all read this table.
    const byte Last = 0x80;
    const byte[] Words = {
        ':'+Last, ','+Last, ';'+Last, ')'+Last, 'T', 'O'+Last,
        "STE", 'P'+Last, "THE", 'N'+Last, "O", 'R'+Last, "AN", 'D'+Last,
        '='+Last, '#'+Last, '<', '>'+Last, '<', '='+Last, '>', '='+Last, '<'+Last, '>'+Last,
        '-'+Last, Code.Operand, '+'+Last, Code.Operand,
        '*'+Last, '/'+Last, "MO", 'D'+Last, '^'+Last,
        "LEN", '('+Last, Code.Str, Token.RParen,
        "ASC", '('+Last, Code.Str, Token.RParen,
        "NO", 'T'+Last, Code.Operand,
        '('+Last, Token.RParen,
        "ABS", '('+Last, Token.RParen,
        "SGN", '('+Last, Token.RParen,
        "RND", '('+Last, Token.RParen,
        "PEEK", '('+Last, Token.RParen,
        "PINS", '('+Last, Token.RParen,
        "I", 'F'+Last, Code.Then,
        "TA", 'B'+Last,
        "POK", 'E'+Last, Token.Comma, Code.Expr,
        "CAL", 'L'+Last,
        "HIMEM", ':'+Last,
        "LOMEM", ':'+Last,
        "PINMOD", 'E'+Last, Token.Comma, Code.Expr,
        "AUT", 'O'+Last, Code.More, Code.Expr,
        "PIN", 'S'+Last, Token.Comma, Code.Expr,
        "DE", 'L'+Last, Code.More, Code.Expr,
        "VTA", 'B'+Last,
        "SLEE", 'P'+Last,
        "GOT", 'O'+Last,
        "GOSU", 'B'+Last,
        "LIS", 'T'+Last, Code.AtEnd, Code.Expr, Code.More, Code.Expr,
        "RU", 'N'+Last, Code.AtEnd, Code.Expr,
        "NE", 'W'+Last,
        "SAV", 'E'+Last, Code.File,
        "LOA", 'D'+Last, Code.File,
        "SYSTE", 'M'+Last,
        "PRIN", 'T'+Last, Code.AtEnd, Code.Item, Code.AtEnd, Code.Sep, Code.Loop5,
        "CL", 'R'+Last,
        "RETUR", 'N'+Last,
        "PO", 'P'+Last,
        "CO", 'N'+Last,
        "MA", 'N'+Last,
        "DI", 'M'+Last, Code.DimVar, Code.More, Code.Loop3,
        "NOTRAC", 'E'+Last,
        "NODS", 'P'+Last, Code.Number,
        "NEX", 'T'+Last, Code.Number, Code.More, Code.Loop3,
        "DS", 'P'+Last, Code.Number,
        "INPU", 'T'+Last, Code.Prompt, Code.Var, Code.More, Code.Loop4,
        "TRAC", 'E'+Last,
        "FO", 'R'+Last, Code.Number, Token.Eq, Code.Expr, Token.To, Code.Expr, Code.Step, Code.Expr,
        "RE", 'M'+Last, Code.Text,
        "EN", 'D'+Last,
        "LE", 'T'+Last, Code.Assign,
        "TEX", 'T'+Last,
        // the messages: Integer BASIC's own, from Apple's manual (NO FILE and DISK are ours)
        "SYNTA", 'X'+Last,
        ">3276", '7'+Last,
        "NO EN", 'D'+Last,
        "MEM FUL", 'L'+Last,
        "TOO LON", 'G'+Last,
        "NO FIL", 'E'+Last,
        "DIS", 'K'+Last,
        "BRANC", 'H'+Last,
        "16 GOSUB", 'S'+Last,
        "16 FOR", 'S'+Last,
        "RANG", 'E'+Last,
        "STRIN", 'G'+Last,
        "STR OVF", 'L'+Last,
        ">25", '5'+Last,
        "RETYPE LINE", '\n'+Last,
        "***", ' '+Last,
        "*** BAD", ' '+Last,
        " ERR\n", 0x07+Last,
        "STOPPED AT", ' '+Last
    };

    // The messages' places in Words.
    enum Message
    {
        Syntax  = 70,
        Range32 = 71,
        NoEnd   = 72,
        MemFull = 73,
        TooLong = 74,
        NoFile  = 75,
        Disk    = 76,
        Branch  = 77,
        Gosubs  = 78,
        Fors    = 79,
        Range   = 80,
        String  = 81,
        StrOvfl = 82,
        Over255 = 83,
        Retype  = 84,
        Stars   = 85,
        Bad     = 86,
        Err     = 87,
        Stopped = 88,
        Dim     = 58,       // these are the words themselves
        Return  = 54,       // (Console.Bad)
        Next    = 61,
    }

    // How tightly each operator binds, at its token: the last token that does not bind tighter, so an operand after it
    // ends there. Equal ones go left to right. 0 is for no operator, before an expression, and Unary for a - or NOT
    // before an operand, which bind tighter than all, so -2^2 is 4 and NOT 1=2 is (NOT 1)=2.
    // Between them, at a comparison's token less 9, is what it is true for, in the low three bits: 1 = greater, 2 = less, 4 = equal.
    const byte Unary = 7;
    // Before them is what Disk.Name puts after a file's name: ".int", or nothing at 0.
    const uint Binding = Endings + 6;
    const byte[] Endings = {
        0, ".int", 0,
        Token.Then,
        4, 3, 3, 6, 5, 2, 0xF9,         // = # <> <= >= < > (and Unary)
        Token.Or, Token.And,
        Token.Gt, Token.Gt, Token.Gt, Token.Gt, Token.Gt, Token.Gt, Token.Gt,
        Token.Plus, Token.Plus, Token.Mod, Token.Mod, Token.Mod, Token.Pow
    };
}

unit Basic
{
    friend Console, Tokens, Store, Interp, Disk, Int;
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
    }

    // ---- Sizes ---------------------------------------------------------------------------------

    const byte maxLine      = 127;      // characters in a typed line
    const uint buffersSize  = 704;      // inBuf 128 + tokBuf 256 + outBuf 256 + nameBuf 64
    const byte maxName      = 59;       // characters of a path, leaving room for ".INT"

    // ---- Tokens --------------------------------------------------------------------------------
    // A line record is [length][line low][line high][tokens][EOL]; the length counts it all.
    // A token below 0x80 is a keyword or a marker; a byte with bit 7 set is a character
    // (a REM's text, a file name). The typed line's record has line number 0xFFFF.

    enum Token
    {
        EOL     = 0x01,
        Colon   = 0x02,

        Rem     = 0x10,
        End     = 0x11,
        List    = 0x12,
        Run     = 0x13,
        New     = 0x14,
        Save    = 0x15,
        Load    = 0x16,
        System  = 0x17,
    }

    // The keywords: [token][length][text], ending with 0. KeywordWhole: the keyword must not
    // run on into a letter or a digit (a name). REM and END are matched as prefixes, as in
    // Integer BASIC ("REMARK" is REM ARK).
    const byte[] Keywords = {
        Token.Rem,    3, 'R', 'E', 'M',
        Token.End,    3, 'E', 'N', 'D',
        Token.List,   4 + 0x80, 'L', 'I', 'S', 'T',
        Token.Run,    3 + 0x80, 'R', 'U', 'N',
        Token.New,    3 + 0x80, 'N', 'E', 'W',
        Token.Save,   4 + 0x80, 'S', 'A', 'V', 'E',
        Token.Load,   4 + 0x80, 'L', 'O', 'A', 'D',
        Token.System, 6 + 0x80, 'S', 'Y', 'S', 'T', 'E', 'M',
        0
    };
    const byte KeywordWhole = 0x80;

    // ---- Messages (Integer BASIC's own, from Apple's manual; NO FILE and DISK are ours) -----------

    const string msgSyntax  = "SYNTAX";
    const string msgRange   = ">32767";
    const string msgNoEnd   = "NO END";
    const string msgMemFull = "MEM FULL";
    const string msgTooLong = "TOO LONG";
    const string msgNoFile  = "NO FILE";
    const string msgDisk    = "DISK";
    const string msgStars   = "*** ";
    const string msgErr     = " ERR";
    const string msgStopped = "STOPPED";
    const string msgAt      = " AT ";
    const string msgNoRoom  = "not enough memory\n";
    const string extension  = ".INT";
}

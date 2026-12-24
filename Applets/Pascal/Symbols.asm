unit Symbols
{
    // pas's names (Applets/Pascal/Docs/Pas.md): a table in the heap of 20-byte entries, each
    // with its name in a pool at the table's other end, searched from the newest, so an inner
    // name hides an outer one. An entry is known by its number, 16 bits (SymIndex, SymIndexH).
    // A routine's parameters follow it in the table; when the routine ends its locals go and its
    // parameters stay, hidden (bit 7 of their name's length), for its calls. The standard names
    // (INTEGER, TRUE, WRITELN ...) are the first entries, so a program may declare its own. The
    // table takes the heap left once the source and pas's other tables are in: entries grow up
    // from its start, names down from its end.

    friend Expr, Parse, Gen, Pas, Start, Loops, Types, Desig, More;

    const byte symSlots   = 0xA0;
    const byte SymBase    = symSlots+0;   // the table
    const byte SymBaseL   = symSlots+0;
    const byte SymBaseH   = symSlots+1;
    const byte SymCount   = symSlots+2;   // entries in it (low byte; SymCountH)
    const byte SymPtr     = symSlots+3;   // the entry found or added
    const byte SymPtrL    = symSlots+3;
    const byte SymPtrH    = symSlots+4;
    const byte ScopeStart = symSlots+5;   // the current routine's first entry (its parameters; ScopeStartH)
    const byte SymIndex   = symSlots+6;   // SymPtr's entry number (low byte; SymIndexH)
    const byte symLen     = symSlots+7;
    const byte[] SymCountH   = { 0 };
    const byte[] ScopeStartH = { 0 };
    const byte[] SymIndexH   = { 0 };
    const byte[] symVars  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte symOwner   = 0;            // FindField's record (2)
    const byte symSpan    = 2;            // its entries to look at
    const byte symEnd     = 3;            // the next entry's address (2)
    const byte symPool    = 5;            // the lowest name (2)
    const byte symName    = 7;            // a name's address (2)
    const byte symKeep    = 9;            // SymPtr kept while a name is read (2)
    const byte[] markVars = { 0 };        // Mark's count

    const byte maxLen     = 15;           // the letters of a name that count
    const byte entry      = 20;           // an entry's bytes

    // an entry
    const byte eKind      = 0;
    const byte eType      = 1;            // the type (a function's result's)
    const byte eStore     = 2;            // a variable's place: stZp, stFrame, stArray, stImage
    const byte eAddr      = 3;            // its address or frame offset; a constant's value (4 bytes to 6);
                                          // a builtin's id
    const byte eLo        = 7;            // an array's low bound (2 bytes)
    const byte eElem      = 9;            // an array's element type
    const byte eCount     = 10;           // an array's or string's elements (2 bytes)
    const byte eParams    = 12;           // a routine's parameters
    const byte eArgs      = 13;           // the bytes they take
    const byte eLocals    = 14;           // the bytes its locals take (with a function's result first)
    const byte eLevel     = 15;           // the routine's depth (1 for one in the program)
    const byte eFull      = 14;           // a type's or a variable's type in the types' table (Types)
    const byte eGen       = 15;           // a type: 1 if only Desig works on it (not the first pas's)
    const byte eRec       = 16;           // an entry (2 bytes): a record's type (a record variable's or
                                          // an array of records' type; a record type's: the type that
                                          // declared its fields)
    const byte eOwner     = 16;           // a field's: its record type
    const byte eName      = 18;           // its name in the pool (2 bytes): the length (bit 7: hidden),
                                          // then the letters

    // kinds
    const byte sConst     = 1;
    const byte sVar       = 2;
    const byte sType      = 3;
    const byte sFunc      = 4;
    const byte sProc      = 5;
    const byte sBuiltin   = 6;
    const byte sField     = 7;            // a record's field (hidden): eType, eAddr = its offset
    const byte sWithField = 8;            // (Find's kind for a field of a with's record)
    const byte sLabel     = 9;            // a label: eAddr its label in the method (2 bytes)
    // a record type: sType, eType = tRec, eCount = its size, eParams = its fields (the entries after
    // eRec, the type that declared them)

    // a variable's place
    const byte stZp       = 0;            // a global in zero page at eAddr
    const byte stFrame    = 1;            // a routine's: [FP] + eAddr
    const byte stArray    = 2;            // a global array in the data area: its address less its low bound's offset at eAddr (2 bytes)
    const byte stImage    = 3;            // a typed constant in the program: gNAME
    const byte stRef      = 4;            // a var parameter: its variable's address at [FP] + eAddr
    const byte stString   = 5;            // a global string: its address (its length's byte) at eAddr (2 bytes), its n in eCount
    const byte stRecord   = 6;            // a global record: its address at eAddr (2 bytes), its type's entry in eRec
    const byte stAbs      = 7;            // a global scalar in the data area: its address at eAddr (2 bytes)
    // the variables Desig works on (eType their type in Types' table):
    const byte stGen      = 8;            // a global in the data area: its address at eAddr (2 bytes)
    const byte stGenFrame = 9;            // a routine's (a local or a value parameter): [FP] + eAddr
    const byte stGenRef   = 10;           // a var parameter: its variable's address at [FP] + eAddr
    // (a type that is an array type has eStore = stArray, with eLo, eCount, eElem, and for an
    // array of records the element's size in eParams and its type's entry in eRec)

    // the builtins' ids
    const byte bWrite     = 1;
    const byte bWriteln   = 2;
    const byte bChr       = 3;
    const byte bOrd       = 4;
    const byte bAbs       = 5;
    const byte bSqr       = 6;
    const byte bOdd       = 7;
    const byte bSucc      = 8;
    const byte bPred      = 9;
    const byte bLength    = 10;
    const byte bCopy      = 11;
    const byte bPos       = 12;
    const byte bConcat    = 13;
    const byte bNew       = 14;
    const byte bDispose   = 15;
    const byte bMark      = 16;
    const byte bRelease   = 17;
    const byte bAssign    = 18;           // the files' (Parse.fileStatement, Expr.fileFunction)
    const byte bReset     = 19;
    const byte bRewrite   = 20;
    const byte bClose     = 21;
    const byte bRead      = 22;
    const byte bReadln    = 23;
    const byte bEof       = 24;
    const byte bEoln      = 25;
    const byte bInput     = 26;
    const byte bOutput    = 27;
    const byte bMem       = 28;           // Mem[address]: a byte of memory (Expr.memRead, Parse.memWrite)
    const byte bMillis    = 29;           // Millis: milliseconds since the board started (a longint)
    const byte bKbd       = 30;           // Read(Kbd, c): a key, not shown (Parse.fileFirst)
    const byte bKeyPressed = 31;          // KeyPressed: a key is waiting
    const byte bParamCount = 32;          // ParamCount, ParamStr(i): the command line's words
    const byte bParamStr  = 33;
    const byte bIOResult  = 34;           // IOResult: the first I/O error kept under {$I-}
    const byte bExit      = 35;           // Exit, Break, Halt: statements (Parse.identStatement); Loops.scan keeps no pointer past them
    const byte bBreak     = 36;
    const byte bHalt      = 37;
    const byte bDirEntry  = 38;           // DirEntry(folder, n): a folder's entry n (a string)
    const byte bIsBreak   = 39;           // IsBreak: Ctrl+C came (cleared)
    const byte bTrunc     = 40;           // Trunc(r)
    const byte bGet       = 41;           // Get(f), Put(f): a file's buffer variable f^ on
    const byte bPut       = 42;
    const byte bReadAt    = 43;           // ReadAt(name, block, v, n): n bytes of a file into v (Expr.readAt)
    const byte bChain     = 44;           // Chain(s): the shell runs the line s when the program returns (a statement: Expr.ChainLine)
    // the ones pas.004 has (More): the functions, then the statements, the files' last
    const byte bMore      = 45;
    const byte bHi        = 45;
    const byte bLo        = 46;
    const byte bSwap      = 47;
    const byte bUpCase    = 48;
    const byte bRound     = 49;           // the reals' (More.realFunction)
    const byte bInt       = 50;
    const byte bFrac      = 51;
    const byte bSqrt      = 52;
    const byte bRandom    = 53;
    const byte bSizeOf    = 54;
    const byte bInsert    = 55;
    const byte bDelete    = 56;
    const byte bStr       = 57;
    const byte bVal       = 58;
    const byte bRandomize = 59;
    const byte bFillChar  = 60;
    const byte bMove      = 61;
    const byte bDelay     = 62;
    const byte bClrScr    = 63;
    const byte bClrEol    = 64;
    const byte bGotoXY    = 65;
    const byte bErase     = 66;
    const byte bRename    = 67;

    // the standard names: name, 0, kind, type, value (2 bytes); a 0 after the last
    const byte[] standard = {
        "INTEGER", 0, sType, Gen.tInt, 0, 0,
        "BOOLEAN", 0, sType, Gen.tBool, 0, 0,
        "CHAR", 0, sType, Gen.tChar, 0, 0,
        "LONGINT", 0, sType, Gen.tLong, 0, 0,
        "REAL", 0, sType, Gen.tReal, 0, 0,
        "TRUE", 0, sConst, Gen.tBool, 1, 0,
        "FALSE", 0, sConst, Gen.tBool, 0, 0,
        "MAXINT", 0, sConst, Gen.tInt, 0xFF, 0x7F,
        "WRITE", 0, sBuiltin, 0, bWrite, 0,
        "WRITELN", 0, sBuiltin, 0, bWriteln, 0,
        "CHR", 0, sBuiltin, 0, bChr, 0,
        "ORD", 0, sBuiltin, 0, bOrd, 0,
        "ABS", 0, sBuiltin, 0, bAbs, 0,
        "SQR", 0, sBuiltin, 0, bSqr, 0,
        "ODD", 0, sBuiltin, 0, bOdd, 0,
        "SUCC", 0, sBuiltin, 0, bSucc, 0,
        "PRED", 0, sBuiltin, 0, bPred, 0,
        "LENGTH", 0, sBuiltin, 0, bLength, 0,
        "COPY", 0, sBuiltin, 0, bCopy, 0,
        "POS", 0, sBuiltin, 0, bPos, 0,
        "CONCAT", 0, sBuiltin, 0, bConcat, 0,
        "NEW", 0, sBuiltin, 0, bNew, 0,
        "DISPOSE", 0, sBuiltin, 0, bDispose, 0,
        "MARK", 0, sBuiltin, 0, bMark, 0,
        "RELEASE", 0, sBuiltin, 0, bRelease, 0,
        "TEXT", 0, sType, Types.tText, 0, 0,
        "ASSIGN", 0, sBuiltin, 0, bAssign, 0,
        "RESET", 0, sBuiltin, 0, bReset, 0,
        "REWRITE", 0, sBuiltin, 0, bRewrite, 0,
        "CLOSE", 0, sBuiltin, 0, bClose, 0,
        "READ", 0, sBuiltin, 0, bRead, 0,
        "READLN", 0, sBuiltin, 0, bReadln, 0,
        "EOF", 0, sBuiltin, 0, bEof, 0,
        "EOLN", 0, sBuiltin, 0, bEoln, 0,
        "INPUT", 0, sBuiltin, 0, bInput, 0,
        "OUTPUT", 0, sBuiltin, 0, bOutput, 0,
        "MEM", 0, sBuiltin, 0, bMem, 0,
        "MILLIS", 0, sBuiltin, 0, bMillis, 0,
        "KBD", 0, sBuiltin, 0, bKbd, 0,
        "KEYPRESSED", 0, sBuiltin, 0, bKeyPressed, 0,
        "PARAMCOUNT", 0, sBuiltin, 0, bParamCount, 0,
        "PARAMSTR", 0, sBuiltin, 0, bParamStr, 0,
        "IORESULT", 0, sBuiltin, 0, bIOResult, 0,
        "EXIT", 0, sBuiltin, 0, bExit, 0,
        "BREAK", 0, sBuiltin, 0, bBreak, 0,
        "HALT", 0, sBuiltin, 0, bHalt, 0,
        "DIRENTRY", 0, sBuiltin, 0, bDirEntry, 0,
        "ISBREAK", 0, sBuiltin, 0, bIsBreak, 0,
        "TRUNC", 0, sBuiltin, 0, bTrunc, 0,
        "GET", 0, sBuiltin, 0, bGet, 0,
        "PUT", 0, sBuiltin, 0, bPut, 0,
        "READAT", 0, sBuiltin, 0, bReadAt, 0,
        "CHAIN", 0, sBuiltin, 0, bChain, 0,
        "HI", 0, sBuiltin, 0, bHi, 0,
        "LO", 0, sBuiltin, 0, bLo, 0,
        "SWAP", 0, sBuiltin, 0, bSwap, 0,
        "UPCASE", 0, sBuiltin, 0, bUpCase, 0,
        "ROUND", 0, sBuiltin, 0, bRound, 0,
        "INT", 0, sBuiltin, 0, bInt, 0,
        "FRAC", 0, sBuiltin, 0, bFrac, 0,
        "SQRT", 0, sBuiltin, 0, bSqrt, 0,
        "RANDOM", 0, sBuiltin, 0, bRandom, 0,
        "SIZEOF", 0, sBuiltin, 0, bSizeOf, 0,
        "INSERT", 0, sBuiltin, 0, bInsert, 0,
        "DELETE", 0, sBuiltin, 0, bDelete, 0,
        "STR", 0, sBuiltin, 0, bStr, 0,
        "VAL", 0, sBuiltin, 0, bVal, 0,
        "RANDOMIZE", 0, sBuiltin, 0, bRandomize, 0,
        "FILLCHAR", 0, sBuiltin, 0, bFillChar, 0,
        "MOVE", 0, sBuiltin, 0, bMove, 0,
        "DELAY", 0, sBuiltin, 0, bDelay, 0,
        "CLRSCR", 0, sBuiltin, 0, bClrScr, 0,
        "CLREOL", 0, sBuiltin, 0, bClrEol, 0,
        "GOTOXY", 0, sBuiltin, 0, bGotoXY, 0,
        "ERASE", 0, sBuiltin, 0, bErase, 0,
        "RENAME", 0, sBuiltin, 0, bRename, 0,
        0 };

    const byte[] symMask = { 0xFF };      // same(): the bits of a name's length that count
    const byte maxSaved  = 32;
    const byte[] savedLo = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] savedHi = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] savedCount = { 0 };

    // The table, with the standard names: the largest block of the heap but 576 bytes (AsmOut's
    // buffers and a little more; call it once the other tables are made). Out: C set if there was room for it.
    Init()
    {
        Memory.Maximum();
        SEC
        LDA ZP.ACCL
        SBC #(576 % 256)
        STA ZP.ACCL
        STA symVars+symName
        LDA ZP.ACCH
        SBC #(576 / 256)
        STA ZP.ACCH
        STA symVars+symName+1
        CMP #4                              // 1 KB at least
        if (NC) { CLC return; }
        if (MI) { CLC return; }
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA SymBaseL
        STA symVars+symEnd
        CLC
        ADC symVars+symName
        STA symVars+symPool
        LDA ZP.IDXH
        STA SymBaseH
        STA symVars+symEnd+1
        ADC symVars+symName+1
        STA symVars+symPool+1
        STZ SymCount
        STZ SymCountH
        STZ ScopeStart
        STZ ScopeStartH
        STZ savedCount
        LDA #(standard % 256)
        STA ZP.IDXL
        LDA #(standard / 256)
        STA ZP.IDXH
        loop
        {
            LDA [ZP.IDXL]
            if (Z) { break; }
            LDY #0
            loop
            {
                stdByte();
                STA Fail.IdBuf, Y
                CMP #0
                if (Z) { break; }
                INY
            }
            STY Scanner.IdLen
            LDA ZP.IDXL
            PHA
            LDA ZP.IDXH
            PHA
            Add();
            PLA
            STA ZP.IDXH
            PLA
            STA ZP.IDXL
            stdByte();
            LDY #eKind
            STA [SymPtr], Y
            stdByte();
            LDY #eType
            STA [SymPtr], Y
            LDY #eFull
            STA [SymPtr], Y
            CMP #9
            if (C)
            {
                LDA #1
                LDY #eGen
                STA [SymPtr], Y             // TEXT: Desig's
            }
            stdByte();
            LDY #eAddr
            STA [SymPtr], Y
            stdByte();
            INY
            STA [SymPtr], Y
        }
        LDA SymCount                        // the program's names may be standard ones (Mem): an outer scope
        STA ScopeStart
        SEC
    }

    // A = the standard names' next byte (at IDX)
    stdByte()
    {
        LDA [ZP.IDXL]
        INC ZP.IDXL
        if (Z) { INC ZP.IDXH }
    }

    // SymPtr = entry A (low), X (high); SymIndex, SymIndexH = it. Munts: A
    At()
    {
        STA SymIndex
        STX SymIndexH
        STA SymPtrL
        STX SymPtrH
        ASL SymPtrL
        ROL SymPtrH
        ASL SymPtrL
        ROL SymPtrH                         // x 4
        LDA SymPtrH
        PHA
        LDA SymPtrL
        ASL SymPtrL
        ROL SymPtrH
        ASL SymPtrL
        ROL SymPtrH                         // x 16
        CLC
        ADC SymPtrL
        STA SymPtrL
        PLA
        ADC SymPtrH
        STA SymPtrH                         // x 20
        CLC
        LDA SymPtrL
        ADC SymBaseL
        STA SymPtrL
        LDA SymPtrH
        ADC SymBaseH
        STA SymPtrH
    }

    // Keeps the entry SymIndex on Symbols' own stack (Pop gives it back)
    Push()
    {
        LDX savedCount
        CPX #maxSaved
        if (C) { Fail.ErrorTooMany(); }
        LDA SymIndex
        STA savedLo, X
        LDA SymIndexH
        STA savedHi, X
        INC savedCount
    }

    // SymPtr, SymIndex = the entry Push kept last. Munts: A, X
    Pop()
    {
        DEC savedCount
        LDX savedCount
        LDA savedLo, X
        PHA
        LDA savedHi, X
        TAX
        PLA
        At();
    }

    // A (low), X (high) = the entry Push kept last, kept
    Top()
    {
        LDX savedCount
        LDA savedLo - 1, X
        PHA
        LDA savedHi - 1, X
        TAX
        PLA
    }

    // C clear if SymIndex is before ScopeStart (an outer scope's entry)
    InScope()
    {
        LDA SymIndex
        CMP ScopeStart
        LDA SymIndexH
        SBC ScopeStartH
    }

    // symLen = the length of the name in IdBuf that counts
    nameLen()
    {
        LDA Scanner.IdLen
        CMP #(maxLen + 1)
        if (C) { LDA #maxLen }
        STA symLen
    }

    // SymPtr = the name of the entry at SymPtr (keep() first, back() after)
    toName()
    {
        LDY #eName
        LDA [SymPtr], Y
        TAX
        INY
        LDA [SymPtr], Y
        STA SymPtrH
        STX SymPtrL
    }

    // keeps SymPtr
    keep()
    {
        LDA SymPtrL
        STA symVars+symKeep
        LDA SymPtrH
        STA symVars+symKeep+1
    }

    // SymPtr as keep() found it (the flags kept)
    back()
    {
        PHP
        LDA symVars+symKeep
        STA SymPtrL
        LDA symVars+symKeep+1
        STA SymPtrH
        PLP
    }

    // Z set if entry SymPtr is the name in IdBuf (symLen), its length's bits in symMask
    same()
    {
        keep();
        toName();
        LDA [SymPtr]
        AND symMask
        CMP symLen
        if (Z)
        {
            TAY
            loop
            {
                CPY #0
                if (Z) { break; }
                LDA [SymPtr], Y
                CMP Fail.IdBuf - 1, Y
                if (NZ) { break; }
                DEY
            }
        }
        back();
    }

    // Looks the name in IdBuf up, newest first; inside with, a field of its records first (kind
    // sWithField). Out: C set if found: SymPtr, SymIndex, A = its kind
    Find()
    {
        LDA Desig.withState+Desig.WithDepth
        if (NZ)
        {
            Desig.FindWith();
            if (C) { return; }
        }
        nameLen();
        LDA #0xFF
        STA symMask
        STZ stopAt
        STZ stopAt+1
        search();
        if (NC) { return; }
        LDY #eKind
        LDA [SymPtr], Y
        SEC
    }

    // From the newest entry back to entry stopAt: C set at the first whose name is IdBuf's
    // (symLen; all of its length byte: a hidden name's bit 7 is set): SymPtr, SymIndex
    const byte[] stopAt = { 0, 0 };
    search()
    {
        LDA SymCount
        LDX SymCountH
        CMP stopAt
        if (Z)
        {
            CPX stopAt+1
            if (Z) { CLC return; }
        }
        LDA stopAt
        LDX stopAt+1
        At();
        LDA SymPtrL
        STA stopPtr
        LDA SymPtrH
        STA stopPtr+1
        LDA SymCount
        LDX SymCountH
        CMP #0
        if (Z) { DEX }
        DEC A
        At();                               // the newest entry, then each one before it
        STZ steps
        LDX #0                              // the steps back (steps: their high byte)
        loop
        {
            LDY #(eName + 1)
            LDA [SymPtr], Y
            STA namePtr+1
            DEY
            LDA [SymPtr], Y
            STA namePtr
            LDA [namePtr]
            CMP symLen
            if (Z)
            {
                TAY
                loop
                {
                    LDA [namePtr], Y
                    CMP Fail.IdBuf - 1, Y
                    if (NZ) { break; }
                    DEY
                    if (Z) { break; }
                }
                if (Z)                      // the name: SymIndex less the steps
                {
                    STX steps+1
                    SEC
                    LDA SymIndex
                    SBC steps+1
                    STA SymIndex
                    LDA SymIndexH
                    SBC steps
                    STA SymIndexH
                    SEC
                    return;
                }
            }
            LDA SymPtrL
            CMP stopPtr
            if (Z)
            {
                LDY SymPtrH
                CPY stopPtr+1
                if (Z)
                {
                    LDA stopAt
                    STA SymIndex
                    LDA stopAt+1
                    STA SymIndexH
                    CLC
                    return;
                }
            }
            SEC
            SBC #entry
            STA SymPtrL
            if (NC) { DEC SymPtrH }
            INX
            if (Z) { INC steps }
        }
    }
    const byte[] stopPtr = { 0, 0 };        // entry stopAt's address
    const byte[] steps   = { 0, 0 };        // search's steps: high byte, then low (a moment)

    const byte namePtr = ZP.M14;            // Find: an entry's name (M14-M15: no BIOS call in between)

    // Adds the name in IdBuf (a name already in the current routine is an error).
    // Out: SymPtr, SymIndex: the new entry, cleared but for its name
    Add()
    {
        nameLen();
        LDA #0xFF
        STA symMask
        LDA symLen
        if (NZ)                             // (an anonymous record type: no name to clash)
        {
            LDA ScopeStart
            STA stopAt
            LDA ScopeStartH
            STA stopAt+1
            search();
            if (C) { Fail.ErrorDuplicate(); }
        }
        // room for the entry and the name between them
        LDA symVars+symEnd
        SEC                                 // + entry + 1 + symLen
        ADC #entry
        STA symVars+symName
        LDA symVars+symEnd+1
        ADC #0
        STA symVars+symName+1
        LDA symVars+symName
        CLC
        ADC symLen
        STA symVars+symName
        LDA symVars+symName+1
        ADC #0
        STA symVars+symName+1
        LDA symVars+symPool
        CMP symVars+symName
        LDA symVars+symPool+1
        SBC symVars+symName+1
        if (NC) { Fail.ErrorTooMany(); }
        CLC                                 // the name: symLen + 1 bytes below the others
        LDA symVars+symPool
        SBC symLen
        STA symVars+symPool
        LDA symVars+symPool+1
        SBC #0
        STA symVars+symPool+1
        CLC
        LDA symVars+symEnd
        ADC #entry
        STA symVars+symEnd
        LDA symVars+symEnd+1
        ADC #0
        STA symVars+symEnd+1
        // the entry
        LDA SymCount
        LDX SymCountH
        At();
        INC SymCount
        if (Z) { INC SymCountH }
        LDY #(entry - 1)
        LDA #0
        loop
        {
            STA [SymPtr], Y
            DEY
            if (MI) { break; }
        }
        LDY #eName
        LDA symVars+symPool
        STA [SymPtr], Y
        INY
        LDA symVars+symPool+1
        STA [SymPtr], Y
        keep();
        toName();
        LDY symLen
        TYA
        STA [SymPtr]
        loop
        {
            CPY #0
            if (Z) { break; }
            LDA Fail.IdBuf - 1, Y
            STA [SymPtr], Y
            DEY
        }
        back();
    }

    // Once SymCount has come down: the entries and names past it are free again (SymPtr and
    // SymIndex kept)
    Cut()
    {
        LDA SymIndex
        PHA
        LDA SymIndexH
        PHA
        LDA SymCount
        LDX SymCountH
        At();                               // where the next entry goes
        LDA SymPtrL
        STA symVars+symEnd
        LDA SymPtrH
        STA symVars+symEnd+1
        LDA SymCount
        LDX SymCountH
        CMP #0
        if (Z) { DEX }
        DEC A
        At();                               // the last entry: its name is the lowest
        LDY #eName
        LDA [SymPtr], Y
        STA symVars+symPool
        INY
        LDA [SymPtr], Y
        STA symVars+symPool+1
        PLX
        PLA
        At();
    }

    // The field in IdBuf of the record type at entry A (low), X (high): C set and SymPtr if
    // found. Its fields are the sField entries after the type that declared them (its eRec),
    // eParams of them (nested records' among them), whose eOwner is that type
    FindField()
    {
        At();
        LDY #eRec
        LDA [SymPtr], Y
        STA symVars+symOwner
        INY
        LDA [SymPtr], Y
        STA symVars+symOwner+1
        TAX
        LDA symVars+symOwner
        At();
        LDY #eParams
        LDA [SymPtr], Y
        STA symVars+symSpan                 // the entries after it
        nameLen();
        LDA #0x7F
        STA symMask
        LDA symVars+symOwner
        LDX symVars+symOwner+1
        loop
        {
            LDY symVars+symSpan
            if (Z) { CLC return; }
            DEC symVars+symSpan
            INC A
            if (Z) { INX }
            At();
            LDY #eKind
            LDA [SymPtr], Y
            CMP #sField
            if (Z)
            {
                LDY #eOwner
                LDA [SymPtr], Y
                CMP symVars+symOwner
                if (Z)
                {
                    INY
                    LDA [SymPtr], Y
                    CMP symVars+symOwner+1
                    if (Z)
                    {
                        same();
                        if (Z) { SEC return; }
                    }
                }
            }
            LDA SymIndex
            LDX SymIndexH
        }
    }

    // The entry at SymPtr hidden (A = 0x80) or seen (A = 0)
    hidden()
    {
        PHA
        keep();
        toName();
        LDA [SymPtr]
        AND #0x7F
        STA symVars+symName
        PLA
        ORA symVars+symName
        STA [SymPtr]
        back();
    }

    // Hides the entries from A (low), X (high) to the last (a routine's parameters, at its end)
    Hide()
    {
        loop
        {
            CPX SymCountH
            if (Z) { CMP SymCount }
            if (C) { break; }
            At();
            LDA #0x80
            hidden();
            LDA SymIndex
            LDX SymIndexH
            INC A
            if (Z) { INX }
        }
    }

    // Hides (Y = 0x80) or shows (Y = 0) markVars entries from entry A (low), X (high) (a
    // forward routine's parameters)
    Mark()
    {
        STY symLen
        loop
        {
            LDY markVars
            if (Z) { break; }
            DEC markVars
            At();
            LDA symLen
            hidden();
            LDA SymIndex
            LDX SymIndexH
            INC A
            if (Z) { INX }
        }
    }

    // Writes SymPtr's name (AsmOut)
    WriteName()
    {
        keep();
        toName();
        LDA [SymPtr]
        AND #0x7F
        TAX
        LDY #1
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [SymPtr], Y
            AsmOut.Char();
            INY
            DEX
        }
        back();
    }

    // A = field Y of SymPtr's entry
    Get()
    {
        LDA [SymPtr], Y
    }
}

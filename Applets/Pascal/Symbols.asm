unit Symbols
{
    // pas's names (Applets/Pascal/Docs/Pas.md): a table of 32-byte entries in the heap, searched
    // from the newest, so an inner name hides an outer one. A routine's parameters follow it in
    // the table; when the routine ends its locals go and its parameters stay, hidden (bit 7 of
    // their length), for its calls. The standard names (INTEGER, TRUE, WRITELN ...) are the first
    // entries, so a program may declare its own.

    friend Expr, Parse, Gen, Pas, Loops, Types, Desig;

    const byte symSlots   = 0xA0;
    const byte SymBase    = symSlots+0;   // the table
    const byte SymBaseL   = symSlots+0;
    const byte SymBaseH   = symSlots+1;
    const byte SymCount   = symSlots+2;   // entries in it
    const byte SymPtr     = symSlots+3;   // the entry found or added
    const byte SymPtrL    = symSlots+3;
    const byte SymPtrH    = symSlots+4;
    const byte ScopeStart = symSlots+5;   // the current routine's first entry (its parameters)
    const byte SymIndex   = symSlots+6;   // SymPtr's entry number
    const byte symLen     = symSlots+7;
    const byte[] symVars  = { 0, 0 };
    const byte symOwner   = 0;            // (FindField's: as symVars+symOwner)
    const byte symSpan    = 1;

    const byte maxSyms    = 160;
    const byte maxLen     = 15;           // the letters of a name that count

    // an entry
    const byte eLen       = 0;            // the name's length (bit 7: hidden), then its letters
    const byte eKind      = 16;
    const byte eType      = 17;           // the type (a function's result's)
    const byte eStore     = 18;           // a variable's place: stZp, stFrame, stArray, stImage
    const byte eAddr      = 19;           // its address or frame offset; a constant's value (4 bytes to 22);
                                          // a builtin's id
    const byte eLo        = 23;           // an array's low bound (2 bytes)
    const byte eElem      = 25;           // an array's element type
    const byte eCount     = 26;           // an array's or string's elements (2 bytes)
    const byte eParams    = 28;           // a routine's parameters
    const byte eArgs      = 29;           // the bytes they take
    const byte eLocals    = 30;           // the bytes its locals take (with a function's result first)
    const byte eLevel     = 31;           // the routine's depth (1 for one in the program)
    const byte eFull      = 30;           // a type's or a variable's type in the types' table (Types)
    const byte eGen       = 31;           // a type: 1 if only Desig works on it (not the first pas's)
    const byte eOwner     = 31;           // a field: its record type's entry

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
    // eArgs, the type that declared them)

    // a variable's place
    const byte stZp       = 0;            // a global in zero page at eAddr
    const byte stFrame    = 1;            // a routine's: [FP] + eAddr
    const byte stArray    = 2;            // a global array in the data area: its address less its low bound's offset at eAddr (2 bytes)
    const byte stImage    = 3;            // a typed constant in the program: gNAME
    const byte stRef      = 4;            // a var parameter: its variable's address at [FP] + eAddr
    const byte stString   = 5;            // a global string: its address (its length's byte) at eAddr (2 bytes), its n in eCount
    const byte stRecord   = 6;            // a global record: its address at eAddr (2 bytes), its type's entry in eArgs
    const byte stAbs      = 7;            // a global scalar in the data area: its address at eAddr (2 bytes)
    // the variables Desig works on (eType their type in Types' table):
    const byte stGen      = 8;            // a global in the data area: its address at eAddr (2 bytes)
    const byte stGenFrame = 9;            // a routine's (a local or a value parameter): [FP] + eAddr
    const byte stGenRef   = 10;           // a var parameter: its variable's address at [FP] + eAddr
    // (a type that is an array type has eStore = stArray, with eLo, eCount, eElem, and for an
    // array of records the element's size in eParams and its type's entry in eArgs)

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
        0 };

    // The table, with the standard names. Out: C set if there was room for it.
    Init()
    {
        LDA #((maxSyms * 32) % 256)
        STA ZP.ACCL
        LDA #((maxSyms * 32) / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA SymBaseL
        LDA ZP.IDXH
        STA SymBaseH
        STZ SymCount
        STZ ScopeStart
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
                STA Pas.IdBuf, Y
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
        SEC
    }

    // A = the standard names' next byte (at IDX)
    stdByte()
    {
        LDA [ZP.IDXL]
        INC ZP.IDXL
        if (Z) { INC ZP.IDXH }
    }

    // SymPtr = entry A (SymIndex = A). Munts: A
    At()
    {
        STA SymIndex
        STZ SymPtrH
        ASL A
        ROL SymPtrH
        ASL A
        ROL SymPtrH
        ASL A
        ROL SymPtrH
        ASL A
        ROL SymPtrH
        ASL A
        ROL SymPtrH
        CLC
        ADC SymBaseL
        STA SymPtrL
        LDA SymPtrH
        ADC SymBaseH
        STA SymPtrH
    }

    // symLen = the length of the name in IdBuf that counts
    nameLen()
    {
        LDA Scanner.IdLen
        CMP #(maxLen + 1)
        if (C) { LDA #maxLen }
        STA symLen
    }

    // Z set if entry SymPtr is the name in IdBuf (symLen)
    same()
    {
        LDY #eLen
        LDA [SymPtr], Y
        CMP symLen
        if (NZ) { return; }
        TAY
        loop
        {
            CPY #0
            if (Z) { return; }
            LDA [SymPtr], Y
            CMP Pas.IdBuf - 1, Y
            if (NZ) { return; }
            DEY
        }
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
        LDX SymCount
        loop
        {
            CPX #0
            if (Z) { CLC return; }
            DEX
            TXA
            At();
            same();
            if (Z) { break; }
        }
        LDY #eKind
        LDA [SymPtr], Y
        SEC
    }

    // Adds the name in IdBuf (a name already in the current routine is an error).
    // Out: SymPtr, SymIndex: the new entry, cleared but for its name
    Add()
    {
        nameLen();
        LDX SymCount
        loop
        {
            LDA symLen
            if (Z) { break; }               // (an anonymous record type: no name to clash)
            CPX ScopeStart
            if (Z) { break; }
            DEX
            TXA
            At();
            same();
            if (Z) { Pas.ErrorDuplicate(); }
        }
        LDA SymCount
        CMP #maxSyms
        if (C) { Pas.ErrorTooMany(); }
        At();
        INC SymCount
        LDY #31
        LDA #0
        loop
        {
            STA [SymPtr], Y
            DEY
            if (MI) { break; }
        }
        LDY symLen
        TYA
        STA [SymPtr]
        loop
        {
            CPY #0
            if (Z) { break; }
            LDA Pas.IdBuf - 1, Y
            STA [SymPtr], Y
            DEY
        }
    }

    // The field in IdBuf of the record type at entry A: C set and SymPtr if found. Its fields
    // are the sField entries after it (eParams of them, nested records' among them) whose
    // eOwner is it
    FindField()
    {
        PHA                                 // the record type
        Symbols.At();
        LDY #eArgs
        LDA [SymPtr], Y                     // the type that declared the fields
        STA symVars+symOwner
        Symbols.At();
        LDY #eParams
        LDA [SymPtr], Y
        STA symVars+symSpan                         // the entries after it
        PLA
        nameLen();
        LDA symVars+symOwner
        loop
        {
            LDX symVars+symSpan
            if (Z) { CLC return; }
            DEC symVars+symSpan
            INC A
            PHA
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
                    LDA [SymPtr]
                    AND #0x7F
                    CMP symLen
                    if (Z)
                    {
                        TAY
                        loop
                        {
                            CPY #0
                            if (Z) { PLA SEC return; }
                            LDA [SymPtr], Y
                            CMP Pas.IdBuf - 1, Y
                            if (NZ) { break; }
                            DEY
                        }
                    }
                }
            }
            PLA
        }
    }

    // Hides the entries from A to the last (a routine's parameters, at its end)
    Hide()
    {
        loop
        {
            CMP SymCount
            if (C) { break; }
            PHA
            At();
            LDA [SymPtr]
            ORA #0x80
            STA [SymPtr]
            PLA
            INC A
        }
    }

    // Hides (Y = 0x80) or shows (Y = 0) X entries from entry A (a forward routine's parameters)
    Mark()
    {
        STY symLen
        loop
        {
            CPX #0
            if (Z) { break; }
            PHX
            PHA
            At();
            LDA [SymPtr]
            AND #0x7F
            ORA symLen
            STA [SymPtr]
            PLA
            INC A
            PLX
            DEX
        }
    }

    // A = field Y of SymPtr's entry
    Get()
    {
        LDA [SymPtr], Y
    }
}

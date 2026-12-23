unit Desig
{
    // Designators of any type (Applets/Pascal/Docs/Pas.md): a variable, then any of .field,
    // [index, ...] and ^, for the variables the first pas does not work on (Symbols.stGen,
    // stGenFrame, stGenRef: arrays of arrays, records of records, pointers, a routine's arrays
    // and records ...) and for a pointer variable followed by ^. While one is read, where it
    // is so far is one of:
    //   mAbs    a fixed address (the data area, zero page): dOff
    //   mFrame  [CRuntime.FP] + dOff (a frame offset, FpShift not yet added)
    //   mIdy    [ZP.IDY] + dOff: an address worked out at run time
    // and dType is its type (a number in Types' table). Code is written only for what is not
    // known when compiling: a pointer's value, an index that is not a constant.

    friend Expr, Parse, Gen, Pas, Start, Symbols, Loops, Types, More;

    const byte mAbs   = 0;
    const byte mFrame = 1;
    const byte mIdy   = 2;
    // a with's record: where it is (mAbs, mFrame), or where its address was kept
    const byte mPtrAbs   = 3;             // in zero page at the offset
    const byte mPtrFrame = 4;             // at [CRuntime.FP] + the offset

    // the with statements being compiled, innermost last: mode, offset (2), type
    const byte maxWith  = 8;
    const byte[] withs  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] withState = { 0, 0 };    // the records in with (WithDepth), the one a field was found in
    const byte WithDepth = 0;
    const byte WithFound = 1;

    const byte[] dz   = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] arrVars = { 0 };         // the size of the array whose address an operand is (0: none)
    const byte ArrSize = arrVars;
    const byte dMode  = 0;
    const byte dOffL  = 1;                // dOff (2 bytes)
    const byte dOffH  = 2;
    const byte dType  = 3;
    const byte dPushed = 4;               // 1 while IDY waits on the 6502 stack for an index
    const byte dSize  = 5;                // an element's size (2 bytes)
    const byte dSizeH = 6;

    const string tIdyAbs    = "LDA %w|STA ZP.IDYL|";
    const string tIdyAbs2   = "LDA %w|STA ZP.IDYH|";
    const string tIdyFrame  = "LDY #%n|LDA [CRuntime.FP], Y|STA ZP.IDYL|INY|LDA [CRuntime.FP], Y|STA ZP.IDYH|";
    const string tIdyFrameS = "LDY #%n|PFrame.FrameIdy();|";
    const string tAddIdyA   = "LDA #%n|PFrame.AddIdy();|";
    const string tLoadIdyW  = "LDY #%n|PFrame.IdyTop();|";
    const string tIdyIdy    = "LDY #%n|LDA [ZP.IDYL], Y|TAX|DEY|LDA [ZP.IDYL], Y|STA ZP.IDYL|STX ZP.IDYH|";
    const string tAddIdyL   = "CLC|LDA ZP.IDYL|ADC #%n|STA ZP.IDYL|";
    const string tAddIdyH   = "LDA ZP.IDYH|ADC #%n|STA ZP.IDYH|";
    const string tPushIdy   = "LDA ZP.IDYL|PHA|LDA ZP.IDYH|PHA|";
    const string tPullIdy   = "PLA|STA ZP.IDYH|PLA|STA ZP.IDYL|";
    const string tTopIdyAbs = "CLC|LDA ZP.TOP0|ADC #%n|STA ZP.IDYL|";
    const string tTopIdyAbs2 = "LDA ZP.TOP1|ADC #%n|STA ZP.IDYH|";
    const string tTopIdyFp  = "CLC|LDA ZP.TOP0|ADC CRuntime.FPL|STA ZP.IDYL|LDA ZP.TOP1|ADC CRuntime.FPH|STA ZP.IDYH|";
    const string tTopIdyIdy = "CLC|LDA ZP.TOP0|ADC ZP.IDYL|STA ZP.IDYL|LDA ZP.TOP1|ADC ZP.IDYH|STA ZP.IDYH|";
    const string tScale     = "LDA #%n|STA ZP.NEXT0|LDA #";
    const string tScale2    = "%n|STA ZP.NEXT1|CMath.Mul16();|";
    const string tShiftTop  = "ASL ZP.TOP0|ROL ZP.TOP1|";
    const string tLoadIdy   = "LDY #%n|LDA [ZP.IDYL], Y|STA ZP.TOP%k|";
    const string tFrameAddr = "CLC|LDA CRuntime.FPL|ADC #%n|STA ZP.TOP0|LDA CRuntime.FPH|ADC #0x00|STA ZP.TOP1|";
    const string tIdyTop    = "LDA ZP.IDYL|STA ZP.TOP0|LDA ZP.IDYH|STA ZP.TOP1|";
    const string tFrameIdy  = "CLC|LDA CRuntime.FPL|ADC #%n|STA ZP.IDYL|LDA CRuntime.FPH|ADC #0x00|STA ZP.IDYH|";
    const string tIdxFrame  = "CLC|LDA CRuntime.FPL|ADC #%n|STA ZP.IDXL|LDA CRuntime.FPH|ADC #0x00|STA ZP.IDXH|";
    const string tMove      = "LDA #%n|PRuntime.Move();|";
    const string tPullIdx   = "PLA|STA ZP.IDXH|PLA|STA ZP.IDXL|";
    const string tAYIdy     = "STA ZP.IDYL|STY ZP.IDYH|";
    const string tMoveN     = "LDA #%n|STA ZP.ACCL|LDA #";
    const string tMoveN2    = "%n|STA ZP.ACCH|PRuntime.MoveN();|";

    // C set if SymPtr's variable (Tok its name) is one Desig reads: one of Desig's kinds, or
    // a scalar followed by ^
    Takes()
    {
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stGen
        if (C) { return; }
        PHA
        Scanner.Mark();
        Scanner.Next();
        LDA Scanner.Tok
        STA dz+dSize                        // (what follows the name, a moment)
        Scanner.Back();
        PLA
        CMP #Symbols.stArray
        if (Z) { whole(); return; }
        CMP #Symbols.stRecord
        if (Z) { whole(); return; }
        CMP #Symbols.stFrame
        if (Z) { outer(); if (C) { return; } }
        CMP #Symbols.stRef
        if (Z)
        {
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tStr
            if (NZ) { outer(); if (C) { return; } }
        }
        LDA dz+dSize
        CMP #Scanner.tCaret
        if (Z) { SEC return; }
        CLC
    }

    // C set if SymPtr's routine variable is an outer routine's
    outer()
    {
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        CMP Parse.Level
        if (Z) { CLC return; }
        SEC
    }

    // a first pas's array or record: C set if it is whole (no [ or . after it)
    whole()
    {
        LDA dz+dSize
        CMP #Scanner.tLBrack
        if (Z) { CLC return; }
        CMP #Scanner.tDot
        if (Z) { CLC return; }
        SEC
    }

    // ---- reading a designator -----------------------------------------

    // SymPtr: the variable, Tok its name: reads it and what follows it
    const byte[] fileBuf = { 0 };         // not 0: the designator is a file's f^

    Read()
    {
        STZ fileBuf
        STZ dz+dPushed
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA dz+dType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA dz+dOffL
        INY
        LDA [Symbols.SymPtr], Y
        STA dz+dOffH
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        switch (A)
        {
            case Symbols.stZp:
            {
                STZ dz+dOffH
                LDA #mAbs
            }
            case Symbols.stAbs:      { LDA #mAbs }
            case Symbols.stGen:      { LDA #mAbs }
            case Symbols.stFrame:    { frameVar(); }
            case Symbols.stGenFrame: { frameVar(); }
            case Symbols.stRef:      { refVar(); }
            case Symbols.stGenRef:   { refVar(); }
            case Symbols.stArray:  { firstPas(); }
            case Symbols.stRecord: { firstPas(); }
            default: { Fail.ErrorType(); }
        }
        STA dz+dMode
        // a first pas's record (a var record parameter): its entry in the table
        LDA dz+dType
        CMP #Gen.tRec
        if (Z)
        {
            LDY #Symbols.eFull
            LDA [Symbols.SymPtr], Y
            STA dz+dType
        }
        Scanner.Next();
        selectors();
    }

    const string tDisplayY   = "LDY #%n|";
    const string tDisplayRef = "LDA [%n], Y|TAX|INY|LDA [%n], Y|STA ZP.IDYH|STX ZP.IDYL|";

    // a routine's variable (SymPtr): its frame offset; an outer routine's through the display:
    // IDY = its frame, then the offset. Out: A = the mode
    frameVar()
    {
        STZ dz+dOffH
        outer();
        if (NC) { LDA #mFrame return; }
        displayIdy();
        LDA #mIdy
    }

    // a var parameter (SymPtr): IDY = the address it holds (an outer routine's: through the display)
    refVar()
    {
        STZ dz+dOffH
        outer();
        if (NC)
        {
            Expr.RefToIdy();
            STZ dz+dOffL
            LDA #mIdy
            return;
        }
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA Gen.FmtNumL
        LDA #(tDisplayY % 256)
        LDY #(tDisplayY / 256)
        Gen.Fmt();
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        Parse.Display();
        STA Gen.FmtNumL
        LDA #(tDisplayRef % 256)
        LDY #(tDisplayRef / 256)
        Gen.Fmt();
        STZ dz+dOffL
        LDA #mIdy
    }

    // IDY = the frame of SymPtr's routine variable's level (from the display)
    displayIdy()
    {
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        Parse.Display();
        STA Gen.FmtNumL
        STZ Gen.FmtNumH
        LDA #(tIdyAbs % 256)
        LDY #(tIdyAbs / 256)
        Gen.Fmt();
        INC Gen.FmtNumL
        LDA #(tIdyAbs2 % 256)
        LDY #(tIdyAbs2 / 256)
        Gen.Fmt();
    }

    // ---- with --------------------------------------------------------

    // C set and Symbols.SymPtr = the field if the name in IdBuf is a field of a with's record
    // (the innermost first): withState+WithFound is that with
    FindWith()
    {
        LDX withState+WithDepth
        loop
        {
            CPX #0
            if (Z) { CLC return; }
            DEX
            PHX
            TXA
            ASL A
            ASL A
            TAX
            LDA withs+3, X                  // its type
            Types.Ent();                    // the record's entry
            Symbols.FindField();
            PLX
            if (C)
            {
                STX withState+WithFound
                LDA #Symbols.sWithField
                SEC
                return;
            }
        }
    }

    // Starts a designator at the with field SymPtr (Tok its name), as Read does a variable
    readWith()
    {
        STZ dz+dPushed
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA dz+dType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        PHA                                 // the field's offset
        LDA withState+WithFound
        ASL A
        ASL A
        TAX
        LDA withs+1, X
        STA dz+dOffL
        LDA withs+2, X
        STA dz+dOffH
        LDA withs, X
        CMP #mPtrAbs
        if (Z)
        {
            // its address kept in zero page
            LDA dz+dOffL
            STA Gen.FmtNumL
            STZ Gen.FmtNumH
            LDA #(tIdyAbs % 256)
            LDY #(tIdyAbs / 256)
            Gen.Fmt();
            INC Gen.FmtNumL
            LDA #(tIdyAbs2 % 256)
            LDY #(tIdyAbs2 / 256)
            Gen.Fmt();
            STZ dz+dOffL
            STZ dz+dOffH
            LDA #mIdy
        }
        else
        {
            CMP #mPtrFrame
            if (Z)
            {
                // its address kept in the frame
                LDA dz+dOffL
                CLC
                ADC Gen.FpShift
                STA Gen.FmtNumL
                LDA #(tIdyFrameS % 256)
                STA Gen.alt
                LDA #(tIdyFrameS / 256)
                STA Gen.alt+1
                LDA #(tIdyFrame % 256)
                LDY #(tIdyFrame / 256)
                Gen.Either();
                STZ dz+dOffL
                STZ dz+dOffH
                LDA #mIdy
            }
        }
        STA dz+dMode
        PLA
        CLC
        ADC dz+dOffL
        STA dz+dOffL
        if (C) { INC dz+dOffH }
        Scanner.Next();
        selectors();
    }

    // Read, or readWith for a with's field (Symbols.Find's kind in A)
    readAny()
    {
        CMP #Symbols.sWithField
        if (Z) { readWith(); return; }
        Read();
    }

    const string tStoreSlotAbs   = "LDA ZP.IDYL|STA %w|LDA ZP.IDYH|STA ";
    const string tStoreSlotAbs2  = "%w|";
    const string tStoreSlotFrame = "LDY #%n|LDA ZP.IDYL|STA [CRuntime.FP], Y|INY|LDA ZP.IDYH|STA [CRuntime.FP], Y|";

    // with r, ... do: one record (Tok its first name; A its kind from Symbols.Find), entered in
    // the with table. A record whose address is worked out at run time keeps it in the slot A:
    // Parse.WithSlot gives one (zero page, or the frame's)
    WithRecord()
    {
        readAny();
        LDA dz+dType
        Types.Kind();
        CMP #Types.kRec
        if (NZ) { Fail.ErrorType(); }
        LDA withState+WithDepth
        CMP #maxWith
        if (C) { Fail.ErrorTooMany(); }
        ASL A
        ASL A
        TAX
        LDA dz+dType
        STA withs+3, X
        LDA dz+dMode
        CMP #mIdy
        if (NZ)
        {
            STA withs, X
            LDA dz+dOffL
            STA withs+1, X
            LDA dz+dOffH
            STA withs+2, X
            INC withState+WithDepth
            return;
        }
        PHX
        foldIdy();
        Parse.WithSlot();                   // A = its offset, C set: in the frame
        PLX
        STA withs+1, X
        STZ withs+2, X
        if (C)
        {
            PHA
            LDA #mPtrFrame
            STA withs, X
            PLA
            CLC
            ADC Gen.FpShift
            STA Gen.FmtNumL
            LDA #(tStoreSlotFrame % 256)
            LDY #(tStoreSlotFrame / 256)
            Gen.Fmt();
        }
        else
        {
            STA Gen.FmtNumL
            STZ Gen.FmtNumH
            LDA #mPtrAbs
            STA withs, X
            LDA #(tStoreSlotAbs % 256)
            LDY #(tStoreSlotAbs / 256)
            Gen.Fmt();
            INC Gen.FmtNumL
            LDA #(tStoreSlotAbs2 % 256)
            LDY #(tStoreSlotAbs2 / 256)
            Gen.Fmt();
        }
        INC withState+WithDepth
    }

    // a first pas's array or record (SymPtr): its type in Types' table; its address a pointer in
    // zero page (into IDY) or a constant; an array's less its low bound's offset. Out: A = mode
    firstPas()
    {
        LDY #Symbols.eFull
        LDA [Symbols.SymPtr], Y
        STA dz+dType
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stArray
        if (Z)
        {
            // dOff + lo * size: the array's own address
            LDY #Types.yLink
            LDA dz+dType
            Types.Get();
            Types.Size();
            LDA ZP.ACCL
            STA dz+dSize
            LDA ZP.ACCH
            STA dz+dSizeH
            LDA dz+dType
            Types.At();
            LDY #Types.yLo
            LDA [Types.TypPtr], Y
            STA ZP.NEXT0
            INY
            LDA [Types.TypPtr], Y
            STA ZP.NEXT1
            sizeTimes();
        }
        else
        {
            STZ ZP.TOP0
            STZ ZP.TOP1
        }
        LDA dz+dOffH
        if (NZ)
        {
            CLC
            LDA dz+dOffL
            ADC ZP.TOP0
            STA dz+dOffL
            LDA dz+dOffH
            ADC ZP.TOP1
            STA dz+dOffH
            LDA #mAbs
            return;
        }
        // its pointer in zero page
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDA dz+dOffL
        STA Gen.FmtNumL
        STZ Gen.FmtNumH
        LDA #(tIdyAbs % 256)
        LDY #(tIdyAbs / 256)
        Gen.Fmt();
        INC Gen.FmtNumL
        LDA #(tIdyAbs2 % 256)
        LDY #(tIdyAbs2 / 256)
        Gen.Fmt();
        PLA
        STA dz+dOffH
        PLA
        STA dz+dOffL
        LDA #mIdy
    }

    // .field, [index, ...] and ^, as many as follow
    selectors()
    {
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tDot
            if (Z) { field(); continue; }
            CMP #Scanner.tLBrack
            if (Z) { index(); continue; }
            CMP #Scanner.tCaret
            if (Z) { deref(); continue; }
            break;
        }
    }

    // .name: the field's offset added
    field()
    {
        LDA dz+dType
        Types.Kind();
        CMP #Types.kRec
        if (NZ) { Fail.ErrorType(); }
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        LDA dz+dType
        Types.Ent();                        // the record's entry
        Symbols.FindField();
        if (NC) { Fail.ErrorUnknown(); }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA dz+dType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        CLC
        ADC dz+dOffL
        STA dz+dOffL
        if (C) { INC dz+dOffH }
        Scanner.Next();
    }

    // ^: the pointer's value is the address now
    deref()
    {
        LDA dz+dType
        Types.Kind();
        CMP #Types.kFile
        if (Z)
        {
            // f^: the file's buffer variable (dz still the file: valueD and assignD see fileBuf)
            LDA #1
            STA fileBuf
            Scanner.Next();
            return;
        }
        CMP #Types.kPtr
        if (NZ) { Fail.ErrorType(); }
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                STA Gen.FmtNumL
                LDA dz+dOffH
                STA Gen.FmtNumH
                LDA #(tIdyAbs % 256)
                LDY #(tIdyAbs / 256)
                Gen.Fmt();
                INC Gen.FmtNumL
                if (Z) { INC Gen.FmtNumH }
                LDA #(tIdyAbs2 % 256)
                LDY #(tIdyAbs2 / 256)
                Gen.Fmt();
            }
            case mFrame:
            {
                LDA dz+dOffL
                CLC
                ADC Gen.FpShift
                STA Gen.FmtNumL
                LDA #(tIdyFrameS % 256)
                STA Gen.alt
                LDA #(tIdyFrameS / 256)
                STA Gen.alt+1
                LDA #(tIdyFrame % 256)
                LDY #(tIdyFrame / 256)
                Gen.Either();
            }
            default:
            {
                LDA #1
                fitIdy();                   // dOff + 1 in a byte
                LDA dz+dOffL
                INC A
                STA Gen.FmtNumL
                LDA #(tIdyIdy % 256)
                LDY #(tIdyIdy / 256)
                Gen.Fmt();
            }
        }
        LDA #mIdy
        STA dz+dMode
        STZ dz+dOffL
        STZ dz+dOffH
        LDA dz+dType
        Types.Target();
        STA dz+dType
        Scanner.Next();
    }

    // [index, ...]: each index an element further in
    index()
    {
        loop
        {
            LDA dz+dType
            Types.Kind();
            CMP #Types.kArr
            if (NZ) { Fail.ErrorIndex(); }
            Scanner.Next();
            // an index whose code may change IDY: IDY waits on the 6502 stack
            STZ dz+dPushed
            LDA dz+dMode
            CMP #mIdy
            if (Z)
            {
                LDA #Expr.lvSimple
                STA Expr.exLevel
                Expr.nextIsSimple();
                if (NZ)
                {
                    LDA #(tPushIdy % 256)
                    LDY #(tPushIdy / 256)
                    Gen.Fmt();
                    INC dz+dPushed
                }
            }
            LDX #7                          // this designator, kept: the index may be one too
            loop
            {
                LDA dz, X
                PHA
                DEX
                if (MI) { break; }
            }
            Expr.Inner();                   // the index: D
            LDX #0
            loop
            {
                PLA
                STA dz, X
                INX
                CPX #8
                if (Z) { break; }
            }
            element();
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (Z) { continue; }
            CMP #Scanner.tRBrack
            if (NZ) { Fail.ErrorExpected(); }
            Scanner.Next();
            break;
        }
    }

    // D is the index into the array dType: dOff moves to its element, dType becomes it
    element()
    {
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        // the element's size, and dOff less the low bound's offset
        LDY #Types.yLink
        LDA dz+dType
        Types.Get();
        PHA                                 // the element's type
        Types.Size();
        LDA ZP.ACCL
        STA dz+dSize
        LDA ZP.ACCH
        STA dz+dSizeH
        LDA dz+dType
        Types.At();
        LDY #Types.yLo
        LDA [Types.TypPtr], Y
        STA ZP.NEXT0
        INY
        LDA [Types.TypPtr], Y
        STA ZP.NEXT1
        sizeTimes();                        // TOP = lo * size
        SEC
        LDA dz+dOffL
        SBC ZP.TOP0
        STA dz+dOffL
        LDA dz+dOffH
        SBC ZP.TOP1
        STA dz+dOffH
        PLA
        STA dz+dType
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            // a constant: its offset now
            LDA Gen.dVal0
            STA ZP.NEXT0
            LDA Gen.dVal1
            STA ZP.NEXT1
            sizeTimes();
            CLC
            LDA dz+dOffL
            ADC ZP.TOP0
            STA dz+dOffL
            LDA dz+dOffH
            ADC ZP.TOP1
            STA dz+dOffH
            LDA dz+dPushed
            if (NZ)
            {
                LDA #(tPullIdy % 256)
                LDY #(tPullIdy / 256)
                Gen.Fmt();
            }
            return;
        }
        // in TOP, times the size
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA dz+dSizeH
        if (Z)
        {
            LDA dz+dSize
            DEC A
            AND dz+dSize
            if (Z)
            {
                // a power of two: shifts
                LDA dz+dSize
                loop
                {
                    LSR A
                    if (Z) { break; }
                    PHA
                    LDA #(tShiftTop % 256)
                    LDY #(tShiftTop / 256)
                    Gen.Fmt();
                    PLA
                }
                addIndex();
                return;
            }
        }
        LDA dz+dSizeH
        if (Z) { elemIndex(); return; }     // a size under 256: PRuntime.ElemAt
        LDA dz+dSize
        STA Gen.FmtNumL
        LDA #(tScale % 256)
        LDY #(tScale / 256)
        LDX #Gen.uMath
        Gen.Call();
        LDA dz+dSizeH
        STA Gen.FmtNumL
        LDA #(tScale2 % 256)
        LDY #(tScale2 / 256)
        Gen.Fmt();
        addIndex();
    }

    // IDY = the place so far (less its offset) + TOP: mIdy
    addIndex()
    {
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                STA Gen.FmtNumL
                LDA #(tTopIdyAbs % 256)
                LDY #(tTopIdyAbs / 256)
                Gen.Fmt();
                LDA dz+dOffH
                STA Gen.FmtNumL
                LDA #(tTopIdyAbs2 % 256)
                LDY #(tTopIdyAbs2 / 256)
                Gen.Fmt();
                STZ dz+dOffL
                STZ dz+dOffH
            }
            case mFrame:
            {
                LDA #(tTopIdyFp % 256)
                LDY #(tTopIdyFp / 256)
                Gen.Fmt();
                // the frame offset as it is now
                CLC
                LDA dz+dOffL
                ADC Gen.FpShift
                STA dz+dOffL
                if (C) { INC dz+dOffH }
            }
            default:
            {
                LDA dz+dPushed
                if (NZ)
                {
                    LDA #(tPullIdy % 256)
                    LDY #(tPullIdy / 256)
                    Gen.Fmt();
                }
                LDA #(tTopIdyIdy % 256)
                LDY #(tTopIdyIdy / 256)
                Gen.Fmt();
            }
        }
        LDA #mIdy
        STA dz+dMode
    }

    const string tElemAbs   = "LDX #%n|";
    const string tElemAbs2  = "LDY #%n|";
    const string tElemFp    = "LDX CRuntime.FPL|LDY CRuntime.FPH|";
    const string tElemIdy   = "LDX ZP.IDYL|LDY ZP.IDYH|";
    const string tElemAt    = "LDA #%n|PRuntime.ElemAt();|";

    // IDY = the place so far (less its offset) + TOP times dSize (under 256, not a power of two),
    // by PRuntime.ElemAt (the place in X, Y): mIdy, as addIndex
    elemIndex()
    {
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                STA Gen.FmtNumL
                LDA #(tElemAbs % 256)
                LDY #(tElemAbs / 256)
                Gen.Fmt();
                LDA dz+dOffH
                STA Gen.FmtNumL
                LDA #(tElemAbs2 % 256)
                LDY #(tElemAbs2 / 256)
                Gen.Fmt();
                STZ dz+dOffL
                STZ dz+dOffH
            }
            case mFrame:
            {
                LDA #(tElemFp % 256)
                LDY #(tElemFp / 256)
                Gen.Fmt();
                CLC
                LDA dz+dOffL
                ADC Gen.FpShift
                STA dz+dOffL
                if (C) { INC dz+dOffH }
            }
            default:
            {
                LDA dz+dPushed
                if (NZ)
                {
                    LDA #(tPullIdy % 256)
                    LDY #(tPullIdy / 256)
                    Gen.Fmt();
                }
                LDA #(tElemIdy % 256)
                LDY #(tElemIdy / 256)
                Gen.Fmt();
            }
        }
        LDA dz+dSize
        STA Gen.FmtNumL
        LDA #(tElemAt % 256)
        LDY #(tElemAt / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA #mIdy
        STA dz+dMode
    }

    // TOP = NEXT * dSize (16 bits, worked out now)
    sizeTimes()
    {
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDA dz+dSize
        STA ZP.TOP0
        LDA dz+dSizeH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Mul();
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
    }

    // mIdy: dOff + A in a byte (0-255) for [ZP.IDYL], Y: else dOff goes into IDY first
    fitIdy()
    {
        CLC
        ADC dz+dOffL
        LDA dz+dOffH
        ADC #0
        if (Z) { return; }
        foldIdy();
    }

    // mIdy: IDY = IDY + dOff, dOff = 0
    foldIdy()
    {
        LDA dz+dOffL
        ORA dz+dOffH
        if (Z) { return; }
        LDA dz+dOffL
        STA Gen.FmtNumL
        LDA Gen.small
        EOR #1
        ORA dz+dOffH                      // 0: small code, and no high byte
        if (Z)
        {
            LDA #(tAddIdyA % 256)
            LDY #(tAddIdyA / 256)
            Gen.FrameFmt();
            STZ dz+dOffL
            return;
        }
        LDA #(tAddIdyL % 256)
        LDY #(tAddIdyL / 256)
        Gen.Fmt();
        LDA dz+dOffH
        STA Gen.FmtNumL
        LDA #(tAddIdyH % 256)
        LDY #(tAddIdyH / 256)
        Gen.Fmt();
        STZ dz+dOffL
        STZ dz+dOffH
    }

    // ---- uses -----------------------------------------------------------

    // D = the value of SymPtr's variable and what follows it (a scalar)
    Value()
    {
        Read();
        valueD();
    }

    // D = the value of the with's field SymPtr and what follows it
    WithValue()
    {
        readWith();
        valueD();
    }

    // D = the scalar the designator read
    const string tSetLoad  = "LDA #%n|PSet.Load();|";
    const string tSetStore = "LDA #%n|PSet.Store();|";

    const string tBuffer = "PFile.From();|PFile.Buffer();|";
    const string tSetBuf = "LDA ZP.TOP0|PFile.SetBuf();|";

    valueD()
    {
        LDA fileBuf
        if (NZ)
        {
            // f^: the character where reading is
            STZ fileBuf
            addressD();
            LDX #Gen.D
            LDA #Gen.tInt
            Gen.LoadTop();                  // (the file's address: TOP)
            LDA #(tBuffer % 256)
            LDY #(tBuffer / 256)
            Gen.FileCall();
            LDA #Gen.tChar
            STA Gen.dType
            return;
        }
        LDA dz+dType
        Types.Kind();
        CMP #Types.kSet
        if (Z)
        {
            // a set: into PSet.Sa
            toIdy();
            LDA dz+dType
            Types.Size();
            LDA ZP.ACCL
            STA Gen.FmtNumL
            LDA #(tSetLoad % 256)
            LDY #(tSetLoad / 256)
            Gen.SetCall();
            LDA #Gen.kSet
            STA Gen.dKind
            LDA dz+dType
            STA Gen.dType
            return;
        }
        LDA dz+dType
        STA Gen.dType
        Gen.Width();
        if (Z)
        {
            // an array (of char) in a comparison: its address in TOP, its size noted
            LDA dz+dType
            Types.Kind();
            CMP #Types.kArr
            if (NZ) { Fail.ErrorType(); }    // a whole record is not a value
            LDA dz+dType
            Types.Size();
            LDA ZP.ACCH
            if (NZ) { Fail.ErrorType(); }
            LDA ZP.ACCL
            STA ArrSize
            addressD();
            LDA #Gen.tInt
            STA Gen.dType
            return;
        }
        PHA                                 // its width
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                PLA
                LDA #Gen.kVar
                STA Gen.dKind
                LDA dz+dOffL
                STA Gen.dVal0
                LDA dz+dOffH
                STA Gen.dVal1
            }
            case mFrame:
            {
                PLA
                LDA #Gen.kFrame
                STA Gen.dKind
                LDA dz+dOffL
                STA Gen.dVal0
            }
            default:
            {
                PLA
                PHA
                DEC A
                fitIdy();
                PLA
                CMP #1
                if (Z)
                {
                    LDX dz+dOffL
                    if (Z)
                    {
                        LDA #Gen.kInd
                        STA Gen.dKind
                        STZ Gen.dVal0
                        STZ Gen.dVal1
                        return;
                    }
                }
                STA Gen.genWidth
                Gen.Word2();
                if (Z)
                {
                    LDA dz+dOffL
                    STA Gen.FmtNumL
                    LDA #(tLoadIdyW % 256)
                    LDY #(tLoadIdyW / 256)
                    Gen.FrameFmt();
                    LDA #Gen.kTop
                    STA Gen.dKind
                    return;
                }
                STZ Gen.fmtK
                loop
                {
                    LDA Gen.fmtK
                    CLC
                    ADC dz+dOffL
                    STA Gen.FmtNumL
                    LDA #(tLoadIdy % 256)
                    LDY #(tLoadIdy / 256)
                    Gen.Fmt();
                    INC Gen.fmtK
                    LDA Gen.fmtK
                    CMP Gen.genWidth
                    if (Z) { break; }
                }
                LDA #Gen.kTop
                STA Gen.dKind
            }
        }
    }

    // D = the address of SymPtr's variable and what follows it (an int, for a var argument);
    // Expr.exType its type
    Address()
    {
        Read();
        addressD();
    }

    // Address for a with's field
    WithAddress()
    {
        readWith();
        addressD();
    }

    addressD()
    {
        LDA dz+dType
        STA Expr.exType
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                LDY dz+dOffH
                LDX #Gen.tInt
                Gen.ConstD();
                return;
            }
            case mFrame:
            {
                LDA dz+dOffL
                CLC
                ADC Gen.FpShift
                STA Gen.FmtNumL
                LDA #(tFrameAddr % 256)
                LDY #(tFrameAddr / 256)
                Gen.Fmt();
            }
            default:
            {
                foldIdy();
                LDA #(tIdyTop % 256)
                LDY #(tIdyTop / 256)
                Gen.Fmt();
            }
        }
        Expr.topInt();
    }

    // IDY = the address the designator read
    toIdy()
    {
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                STA Gen.FmtNumL
                LDA dz+dOffH
                STA Gen.FmtNumH
                LDA #(tAbsIdy % 256)
                LDY #(tAbsIdy / 256)
                Gen.Fmt();
                LDA dz+dOffH
                STA Gen.FmtNumL
                LDA #(tAbsIdy2 % 256)
                LDY #(tAbsIdy2 / 256)
                Gen.Fmt();
            }
            case mFrame:
            {
                LDA dz+dOffL
                CLC
                ADC Gen.FpShift
                STA Gen.FmtNumL
                LDA #(tFrameIdy % 256)
                LDY #(tFrameIdy / 256)
                Gen.Fmt();
            }
            default:
            {
                foldIdy();
            }
        }
        LDA #mIdy
        STA dz+dMode
        STZ dz+dOffL
        STZ dz+dOffH
    }
    const string tFrameIdyNow = "CLC|LDA CRuntime.FPL|ADC #%n|STA ZP.IDYL|LDA CRuntime.FPH|ADC #0x00|STA ZP.IDYH|";
    const string tAbsIdy  = "LDA #%n|STA ZP.IDYL|";
    const string tAbsIdy2 = "LDA #%n|STA ZP.IDYH|";

    const string tStoreIdyW = "LDY #%n|LDA ZP.TOP%k|STA [ZP.IDYL], Y|";

    // SymPtr's variable and what follows it := expression (Tok: its name)
    Assign()
    {
        Read();
        assignD();
    }

    // Assign to a with's field
    WithAssign()
    {
        readWith();
        assignD();
    }

    assignD()
    {
        LDA #Scanner.tAssign
        Parse.Expect();
        LDA fileBuf
        if (NZ)
        {
            // f^ := c: the character Put writes
            STZ fileBuf
            Expr.Expression();
            LDX #Gen.D
            LDA #Gen.tChar
            Gen.LoadTop();
            LDA #(tSetBuf % 256)
            LDY #(tSetBuf / 256)
            Gen.FileCall();
            return;
        }
        LDA dz+dType
        Types.Kind();
        CMP #Types.kSet
        if (Z) { setAssign(); return; }
        LDA dz+dType
        Gen.Width();
        if (Z) { copy(); return; }
        LDA dz+dMode
        switch (A)
        {
            case mAbs:
            {
                LDA dz+dOffL
                PHA
                LDA dz+dOffH
                PHA
                LDA dz+dType
                PHA
                Expr.Expression();
                PLA
                STA Gen.tType
                PLA
                STA Gen.tVal1
                PLA
                STA Gen.tVal0
                LDA #Gen.kVar
                STA Gen.tKind
                Parse.storeD();
            }
            case mFrame:
            {
                LDA dz+dOffL
                PHA
                LDA dz+dType
                PHA
                Expr.Expression();
                PLA
                STA Gen.tType
                PLA
                STA Gen.tVal0
                LDA #Gen.kFrame
                STA Gen.tKind
                Parse.storeD();
            }
            default:
            {
                // through IDY, which waits on the 6502 stack while the value is worked out
                foldIdy();
                LDA #(tPushIdy % 256)
                LDY #(tPushIdy / 256)
                Gen.Fmt();
                LDA dz+dType
                PHA
                Expr.Expression();
                LDA Gen.dKind
                CMP #Gen.kInd
                if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
                LDA #(tPullIdy % 256)
                LDY #(tPullIdy / 256)
                Gen.Fmt();
                PLA
                STA Gen.tType
                LDA #Gen.kInd
                STA Gen.tKind
                STZ Gen.tVal0
                STZ Gen.tVal1
                Parse.storeD();
            }
        }
    }

    // a set := a set expression: the target's address waits on the 6502 stack
    setAssign()
    {
        LDA dz+dType
        PHA
        toIdy();
        LDA #(tPushIdy % 256)
        LDY #(tPushIdy / 256)
        Gen.Fmt();
        Expr.Expression();
        LDA Gen.dKind
        CMP #Gen.kSet
        if (NZ) { Fail.ErrorType(); }
        LDA #(tPullIdy % 256)
        LDY #(tPullIdy / 256)
        Gen.Fmt();
        PLA
        storeSet();
    }

    // [IDY] = Sa, as a set of type A
    storeSet()
    {
        Types.Size();
        LDA ZP.ACCL
        STA Gen.FmtNumL
        LDA #(tSetStore % 256)
        LDY #(tSetStore / 256)
        Gen.SetCall();
    }

    // a whole array or record := another of its type: a copy (the target's address waits on
    // the 6502 stack while the source's is worked out)
    copy()
    {
        LDA dz+dType
        PHA
        toIdy();
        LDA #(tPushIdy % 256)
        LDY #(tPushIdy / 256)
        Gen.Fmt();
        LDA Scanner.Tok
        CMP #Scanner.tString
        if (Z)
        {
            // a string of its length into an array of char
            PLA
            PHA
            Types.Size();
            LDA ZP.ACCH
            if (NZ) { Fail.ErrorType(); }
            LDA Scanner.StrLen
            CMP ZP.ACCL
            if (NZ) { Fail.ErrorType(); }
            Gen.AddString();
            Scanner.Next();
            LDX #Gen.D
            Gen.StrAddr();
            LDA #(tAYIdy % 256)
            LDY #(tAYIdy / 256)
            Gen.Fmt();
            LDA #(tPullIdx % 256)
            LDY #(tPullIdx / 256)
            Gen.Fmt();
            PLA
            Types.Size();
            moveAcc();
            return;
        }
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorType(); }
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        variableKind();
        readAny();
        PLA
        PHA
        CMP dz+dType
        if (NZ) { sameSize(); }
        toIdy();                            // the source
        LDA #(tPullIdx % 256)
        LDY #(tPullIdx / 256)
        Gen.Fmt();                          // the target
        PLA
        Types.Size();
        moveAcc();
    }

    // C: the types A and dType have the same size, or a type error
    sameSize()
    {
        Types.Size();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA dz+dType
        Types.Size();
        PLA
        CMP ZP.ACCH
        if (NZ) { Fail.ErrorType(); }
        PLA
        CMP ZP.ACCL
        if (NZ) { Fail.ErrorType(); }
    }

    // A (a kind from Symbols.Find) is a variable's or a with field's, or a type error
    variableKind()
    {
        CMP #Symbols.sVar
        if (Z) { return; }
        CMP #Symbols.sWithField
        if (Z) { return; }
        Fail.ErrorType();
    }

    const string tNew     = "LDA #%n|STA ZP.ACCL|LDA #";
    const string tNew2    = "%n|STA ZP.ACCH|PRuntime.New();|";
    const string tDispose = "PRuntime.Dispose();|";
    const string tMark    = "PRuntime.Mark();|";
    const string tRelease = "PRuntime.Release();|";

    // New(p) (Tok: New): p's place's address in TOP, its type's size in ACC, PRuntime.New;
    // New(p, tag, ...): the tags are read and not used (the whole record is taken)
    New()
    {
        Scanner.Next();
        LDA #Scanner.tLParen
        Parse.Expect();
        Expr.Address();
        LDA Expr.exType
        Types.Kind();
        CMP #Types.kPtr
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA Expr.exType
        Types.Target();
        Types.Size();
        LDA ZP.ACCL
        STA Gen.FmtNumL
        LDA #(tNew % 256)
        LDY #(tNew / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA ZP.ACCH
        STA Gen.FmtNumL
        LDA #(tNew2 % 256)
        LDY #(tNew2 / 256)
        Gen.Fmt();
        // the tags
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
            Scanner.Next();
            Expr.Inner();
        }
        Fail.ExpectRParen();
    }

    // Dispose(p), Release(p): p's value in TOP; Mark(p): p's place's address (A: the builtin)
    Heap()
    {
        PHA
        Scanner.Next();
        LDA #Scanner.tLParen
        Parse.Expect();
        PLA
        PHA
        CMP #Symbols.bMark
        if (Z) { Expr.Address(); }
        else   { Expr.Inner(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        PLA
        CMP #Symbols.bMark
        if (Z)
        {
            LDA #(tMark % 256)
            LDY #(tMark / 256)
        }
        else
        {
            CMP #Symbols.bRelease
            if (Z)
            {
                LDA #(tRelease % 256)
                LDY #(tRelease / 256)
            }
            else
            {
                LDA #(tDispose % 256)
                LDY #(tDispose / 256)
            }
        }
        LDX #Gen.uPas
        Gen.Call();
        Fail.ExpectRParen();
    }

    // the types A and Expr.exType have the same size, or a type error
    SizesMatch()
    {
        PHA
        LDA Expr.exType
        STA dz+dType
        PLA
        sameSize();
    }

    // ZP.ACC bytes from [IDY] to [IDX]: PRuntime.Move (a byte's count) or MoveN
    moveAcc()
    {
        LDA ZP.ACCH
        if (Z)
        {
            LDA ZP.ACCL
            STA Gen.FmtNumL
            LDA #(tMove % 256)
            LDY #(tMove / 256)
            LDX #Gen.uPas
            Gen.Call();
            return;
        }
        LDA ZP.ACCL
        STA Gen.FmtNumL
        LDA #(tMoveN % 256)
        LDY #(tMoveN / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA ZP.ACCH
        STA Gen.FmtNumL
        LDA #(tMoveN2 % 256)
        LDY #(tMoveN2 / 256)
        Gen.Fmt();
    }

    // A value argument for the parameter of Desig's kind at frame offset A (from the frame as
    // it is now), of type X: the variable (Tok its name) copied there
    ValueArgument()
    {
        PHA
        PHX
        TXA
        Types.Kind();
        CMP #Types.kSet
        if (Z)
        {
            // a set: worked out in Sa, then stored there
            Expr.Inner();
            LDA Gen.dKind
            CMP #Gen.kSet
            if (NZ) { Fail.ErrorType(); }
            PLX
            PLA
            PHX
            STA Gen.FmtNumL
            LDA #(tFrameIdyNow % 256)
            LDY #(tFrameIdyNow / 256)
            Gen.Fmt();
            PLA
            storeSet();
            return;
        }
        LDA Scanner.Tok
        CMP #Scanner.tString
        if (Z)
        {
            // a string of its length, for an array of char
            PLA
            PHA
            Types.Size();
            LDA ZP.ACCH
            if (NZ) { Fail.ErrorType(); }
            LDA Scanner.StrLen
            CMP ZP.ACCL
            if (NZ) { Fail.ErrorType(); }
            Gen.AddString();
            Scanner.Next();
            LDX #Gen.D
            Gen.StrAddr();
            LDA #(tAYIdy % 256)
            LDY #(tAYIdy / 256)
            Gen.Fmt();
        }
        else
        {
            CMP #Scanner.tIdent
            if (NZ) { Fail.ErrorArguments(); }
            Symbols.Find();
            if (NC) { Fail.ErrorUnknown(); }
            variableKind();
            readAny();
            TSX
            LDA 0x0101, X
            CMP dz+dType
            if (NZ) { sameSize(); }
            toIdy();
        }
        PLA
        Types.Size();
        PLA
        STA Gen.FmtNumL
        LDA #(tIdxFrame % 256)
        LDY #(tIdxFrame / 256)
        Gen.Fmt();
        moveAcc();
    }
}

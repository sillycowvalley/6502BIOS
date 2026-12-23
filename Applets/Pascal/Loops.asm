unit Loops
{
    // pas's pointer loops (Applets/Pascal/Docs/Pas.md#pointer-loops): a loop that indexes an
    // array of bytes with its variable keeps a pointer to the element in zero page, so a[v] is
    // [p] and costs no addition. pas reads the loop ahead (Scanner.Mark and Back) to see whether
    // it may:
    //   for v := a to|downto b do S   S indexes a[v] (a global array of bytes, v a global integer),
    //                                 assigns no v and calls no routine: p = a + v is set before
    //                                 the loop and steps with v.
    //   while v < b do S, v <= b      S uses v only as a[v] and in v := v + s or v := v - s (s and
    //                                 b a constant or a global integer S does not assign), and
    //                                 calls no routine: p stands for v (v = p - a), the test is
    //                                 p against a + b, the step moves p, and v = p - a after the loop.
    // While such a loop is compiled its entry is in the table below (innermost last).

    friend Parse, Expr, Gen, Pas, Start, More;

    const byte maxLoops = 4;
    const byte[] trCount = { 0 };
    const byte[] trVar   = { 0, 0, 0, 0 };    // the variable's zero page address
    const byte[] trArr   = { 0, 0, 0, 0 };    // the array's entry
    const byte[] trPtr   = { 0, 0, 0, 0 };    // the pointer's zero page address
    const byte[] trMode  = { 0, 0, 0, 0 };    // modeFor or modeWhile
    const byte[] trY     = { 0, 0, 0, 0 };    // not 0: a Y loop (a[v] is [p], Y)
    const byte[] trEnd   = { 0, 0, 0, 0 };    // a Y loop's end's high byte, in zero page
    const byte[] trackY  = { 0 };             // Tracked: the entry's trY

    const byte modeFor   = 1;
    const byte modeWhile = 2;

    // the scan
    const byte[] sc = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte scVar    = 0;              // the variable
    const byte scMode   = 1;
    const byte scArr    = 2;              // the array a[v] names (0xFF: none yet)
    const byte scFail   = 3;              // not 0: not a pointer loop
    const byte scDepth  = 4;              // begin, case and repeat open
    const byte scParen  = 5;              // ( and [ open
    const byte scIfs    = 6;              // ifs without their else, outside blocks
    const byte scPrev1  = 7;              // the token before this one
    const byte scPrev2  = 8;              // and the one before that
    const byte scSym1   = 9;              // the token before's entry, if a name (else 0xFF)
    const byte scWasV   = 10;             // the token before this one was v (not in a step)
    const byte scStep   = 11;             // where a step v := v + s is: 0 none, 1 after :=, 2 after v, 3 after + or -
    const byte scBound  = 12;             // b's address (0: a constant)
    const byte scS      = 13;             // s's address, if a variable (0: none)
    const byte scPrevV  = 14;             // the token before this one was a zero page variable: its address (0: not)
    const byte scRel    = 15;             // a while's relation
    const byte scSym2   = 16;             // the entry of the token before that, if a name
    const byte scCur    = 17;             // this token's entry, if a name
    const byte scF      = 19;             // compileWhile: F's high byte, a moment
    const byte scCand   = 18;             // v after a[: a's entry (0xFF: not after a[)
    const byte scNoY    = 20;             // not 0: S may use Y (not a Y loop)
    const byte scPlain  = 21;             // not 0: S reads v as a value (not only in a[v])
    const byte[] assigned = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] assignedCount = { 0 };

    // ---- the table -------------------------------------------------

    // Element D (a zero page variable) of the array at SymIndex: C set and A = the pointer's
    // address if a pointer loop stands for it
    Tracked()
    {
        LDA Gen.dKind
        CMP #Gen.kVar
        if (NZ) { CLC return; }
        LDA Gen.dVal1
        if (NZ) { CLC return; }             // (a variable in the data area)
        LDX trCount
        loop
        {
            CPX #0
            if (Z) { CLC return; }
            DEX
            LDA trVar, X
            CMP Gen.dVal0
            if (NZ) { continue; }
            LDA trArr, X
            CMP Symbols.SymIndex
            if (NZ) { continue; }
            LDA Symbols.SymIndexH
            if (NZ) { continue; }
            LDA trY, X
            STA trackY
            LDA trPtr, X
            SEC
            return;
        }
    }

    // the zero page variable A: X = its entry in the table (the innermost), C set if it has one
    findVar()
    {
        STA Parse.pTemp
        LDX trCount
        loop
        {
            CPX #0
            if (Z) { CLC return; }
            DEX
            LDA trVar, X
            CMP Parse.pTemp
            if (Z) { SEC return; }
        }
    }

    // a new entry: the variable scVar, the array scArr, the pointer A, mode scMode
    push()
    {
        LDX trCount
        STA trPtr, X
        LDA sc+scVar
        STA trVar, X
        LDA sc+scArr
        STA trArr, X
        LDA sc+scMode
        STA trMode, X
        STZ trY, X
        INC trCount
    }

    // ---- reading ahead ---------------------------------------------

    // Reads the statement that starts at Tok (and, for a while, its condition before it) as
    // far as its end, noting what the rules above need. Leaves the scanner where it was.
    scan()
    {
        LDA #0xFF
        STA sc+scArr
        STZ sc+scFail
        STZ sc+scDepth
        STZ sc+scParen
        STZ sc+scIfs
        STZ sc+scPrev1
        STZ sc+scPrev2
        STZ sc+scWasV
        STZ sc+scStep
        STZ sc+scS
        STZ sc+scPrevV
        STZ assignedCount
        STZ sc+scNoY
        STZ sc+scPlain
        LDA #0xFF
        STA sc+scSym1
        STA sc+scSym2
        Scanner.Mark();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tEof
            if (Z) { break; }
            // the end of the statement?
            LDX sc+scDepth
            if (Z)
            {
                LDX sc+scParen
                if (Z)
                {
                    CMP #Scanner.tSemi
                    if (Z) { break; }
                    CMP #Scanner.kEnd
                    if (Z) { break; }
                    CMP #Scanner.kUntil
                    if (Z) { break; }
                    CMP #Scanner.kElse
                    if (Z)
                    {
                        LDX sc+scIfs
                        if (Z) { break; }
                        DEC sc+scIfs
                    }
                    CMP #Scanner.kIf
                    if (Z) { INC sc+scIfs }
                }
            }
            yToken();
            token();
            LDA Scanner.Tok
            switch (A)
            {
                case Scanner.kBegin:
                case Scanner.kCase:
                case Scanner.kRepeat:  { INC sc+scDepth }
                case Scanner.kEnd:
                case Scanner.kUntil:   { DEC sc+scDepth }
                case Scanner.tLParen:
                case Scanner.tLBrack:  { INC sc+scParen }
                case Scanner.tRParen:
                case Scanner.tRBrack:  { DEC sc+scParen }
            }
            // the history
            LDA sc+scPrev1
            STA sc+scPrev2
            LDA Scanner.Tok
            STA sc+scPrev1
            LDA sc+scSym1
            STA sc+scSym2
            LDA sc+scCur
            STA sc+scSym1
            Scanner.Next();
        }
        // a step not finished, or v the last thing seen
        LDA sc+scStep
        CMP #3
        if (Z) { INC sc+scFail }
        LDA sc+scWasV
        if (NZ) { plainV(); }
        Scanner.Back();
    }

    // v was used as a value (not in a[v], not in a step)
    plainV()
    {
        INC sc+scPlain
        LDA sc+scMode
        CMP #modeWhile
        if (Z) { INC sc+scFail }
    }

    // Could the code for Tok use Y? Then the loop is no Y loop (scNoY). Y is kept only by
    // code of zero page integers, chars and booleans, constants, arrays of bytes and the
    // operators other than * / div mod shl shr: no routine or builtin, no frame, string or
    // record, no for (a Y loop of its own) and no case.
    yToken()
    {
        LDA Scanner.Tok
        switch (A)
        {
            case Scanner.tStar:
            case Scanner.tSlash:
            case Scanner.tString:
            case Scanner.kDiv:
            case Scanner.kMod:
            case Scanner.kShl:
            case Scanner.kShr:
            case Scanner.kFor:
            case Scanner.kCase:
            case Scanner.kWith:  { INC sc+scNoY return; }
            case Scanner.kGoto:  { INC sc+scFail return; }   // a way out, past the loop
            case Scanner.tIdent:
            {
                Symbols.Find();
                if (NC) { return; }
                CMP #Symbols.sBuiltin
                if (Z)
                {
                    INC sc+scNoY
                    LDY #Symbols.eAddr
                    LDA [Symbols.SymPtr], Y
                    CMP #Symbols.bExit
                    if (C)
                    {
                        CMP #(Symbols.bHalt + 1)
                        if (NC) { INC sc+scFail }   // Exit, Break, Halt: a way out, past the loop
                    }
                    CMP #Symbols.bInsert
                    if (C) { INC sc+scFail return; }    // those that change a variable (Val ...)
                    CMP #Symbols.bRead
                    if (Z) { INC sc+scFail return; }
                    CMP #Symbols.bReadln
                    if (Z) { INC sc+scFail }
                    return;
                }
                CMP #Symbols.sVar
                if (NZ) { return; }
                LDY #Symbols.eStore
                LDA [Symbols.SymPtr], Y
                CMP #Symbols.stArray
                if (Z)
                {
                    LDY #Symbols.eElem
                    LDA [Symbols.SymPtr], Y
                    Gen.Width();
                    CMP #1
                    if (NZ) { INC sc+scNoY }
                    return;
                }
                CMP #Symbols.stZp
                if (NZ) { INC sc+scNoY return; }
                LDY #Symbols.eType
                LDA [Symbols.SymPtr], Y
                CMP #Gen.tLong
                if (C) { INC sc+scNoY }
            }
        }
    }

    // one token of the scan (Tok), with what came before
    token()
    {
        LDA #0xFF
        STA sc+scCur
        // what the token before it (v) turns out to have been
        LDA sc+scWasV
        if (NZ)
        {
            STZ sc+scWasV
            LDA Scanner.Tok
            CMP #Scanner.tAssign
            if (Z)
            {
                // v := ...: a for may not; a while only as a step at a statement's start
                LDA sc+scMode
                CMP #modeFor
                if (Z) { INC sc+scFail }
                LDA #1
                STA sc+scStep
                return;
            }
            CMP #Scanner.tRBrack
            if (Z)
            {
                LDA sc+scCand
                CMP #0xFF
                if (NZ)
                {
                    // a[v]: the same array each time
                    CMP sc+scArr
                    if (Z) { return; }
                    LDX sc+scArr
                    CPX #0xFF
                    if (NZ) { INC sc+scFail return; }
                    STA sc+scArr
                    return;
                }
            }
            plainV();
        }
        // a step's parts
        LDA sc+scStep
        if (NZ)
        {
            CMP #1
            if (Z)
            {
                // v again
                LDA Scanner.Tok
                CMP #Scanner.tIdent
                if (NZ) { INC sc+scFail STZ sc+scStep return; }
                isV();
                if (NC) { INC sc+scFail STZ sc+scStep return; }
                INC sc+scStep
                return;
            }
            CMP #2
            if (Z)
            {
                LDA Scanner.Tok
                CMP #Scanner.tPlus
                if (Z) { INC sc+scStep return; }
                CMP #Scanner.tMinus
                if (Z) { INC sc+scStep return; }
                INC sc+scFail
                STZ sc+scStep
                return;
            }
            // s: a number, a constant or a zero page integer
            STZ sc+scStep
            LDA Scanner.Tok
            CMP #Scanner.tNumber
            if (Z) { return; }
            CMP #Scanner.tIdent
            if (NZ) { INC sc+scFail return; }
            Symbols.Find();
            if (NC) { INC sc+scFail return; }
            CMP #Symbols.sConst
            if (Z) { return; }
            zeroPageInt();
            if (NC) { INC sc+scFail return; }
            STA sc+scS
            return;
        }
        // an assignment of the variable before ':='
        LDA Scanner.Tok
        CMP #Scanner.tAssign
        if (Z)
        {
            LDA sc+scPrevV
            if (NZ)
            {
                LDX assignedCount
                CPX #8
                if (C) { INC sc+scFail return; }
                STA assigned, X
                INC assignedCount
            }
        }
        STZ sc+scPrevV
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { return; }
        Symbols.Find();
        if (NC) { return; }
        CMP #Symbols.sProc
        if (Z) { INC sc+scFail return; }
        CMP #Symbols.sFunc
        if (Z) { INC sc+scFail return; }
        LDA Symbols.SymIndexH
        if (NZ) { INC sc+scFail return; }   // (pointer loops: arrays among the first 256 entries)
        LDA Symbols.SymIndex
        STA sc+scCur
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sVar
        if (NZ) { return; }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (NZ) { return; }
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA sc+scPrevV
        CMP sc+scVar
        if (Z)
        {
            INC sc+scWasV
            // after a[ ?
            LDA #0xFF
            LDX sc+scPrev1
            CPX #Scanner.tLBrack
            if (Z) { LDA sc+scSym2 }
            STA sc+scCand
        }
    }

    // C set if the name in Tok is the variable v
    isV()
    {
        Symbols.Find();
        if (NC) { return; }
        zeroPageInt();
        if (NC) { return; }
        CMP sc+scVar
        if (NZ) { CLC return; }
        SEC
    }

    // The entry at SymPtr: C set and A = its address if it is a zero page integer
    zeroPageInt()
    {
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sVar
        if (NZ) { CLC return; }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (NZ) { CLC return; }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        CMP #Gen.tInt
        if (NZ) { CLC return; }
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        SEC
    }

    // C set if the array scArr was found and is of bytes in the heap
    arrayOk()
    {
        LDA sc+scFail
        if (NZ) { CLC return; }
        LDA sc+scArr
        CMP #0xFF
        if (Z) { CLC return; }
        LDX #0
        Symbols.At();
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stArray
        if (NZ) { CLC return; }
        LDY #Symbols.eElem
        LDA [Symbols.SymPtr], Y
        Gen.Width();
        CMP #1
        if (NZ) { CLC return; }
        LDA trCount
        CMP #maxLoops
        if (C) { CLC return; }
        SEC
    }

    // ---- code --------------------------------------------------------

    const string tAddInto = "LDA %a|ADC %b|STA %d|";
    const string tSubInto = "LDA %a|SBC %b|STA %d|";
    const string tClc     = "CLC|";
    const string tSec     = "SEC|";

    // L = the array's address less its low bound's offset (SymPtr: the array): its pointer in
    // zero page, or a constant in the data area
    baseL()
    {
        LDA #Gen.tInt
        STA Gen.lType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA Gen.lVal0
        INY
        LDA [Symbols.SymPtr], Y
        STA Gen.lVal1
        STZ Gen.lVal2
        STZ Gen.lVal3
        LDA #Gen.kVar
        LDX Gen.lVal1
        if (NZ) { LDA #Gen.kConst }
        STA Gen.lKind
    }

    // the zero page integer A as the operand at X
    intVar()
    {
        STA 2, X
        STZ 3, X
        LDA #Gen.kVar
        STA 0, X
        LDA #Gen.tInt
        STA 1, X
    }

    // T = L + D (CLC first) or L - D (A = 1: SEC first), 2 bytes
    addLD()
    {
        PHA
        LDA #2
        STA Gen.genWidth
        PLA
        if (Z)
        {
            LDA #(tClc % 256)
            LDY #(tClc / 256)
            Gen.Fmt();
            LDA #(tAddInto % 256)
            LDY #(tAddInto / 256)
        }
        else
        {
            LDA #(tSec % 256)
            LDY #(tSec / 256)
            Gen.Fmt();
            LDA #(tSubInto % 256)
            LDY #(tSubInto / 256)
        }
        Gen.bytes();
    }

    // for: called after `do` (Tok: the statement's first token), the variable (Parse.fVar)
    // set. If the loop may keep a pointer, writes p = a + v and enters it in the table.
    ForPointer()
    {
        LDA Parse.fType
        CMP #Gen.tInt
        if (NZ) { return; }
        LDA Parse.fVar
        STA sc+scVar
        LDA #modeFor
        STA sc+scMode
        scan();
        arrayOk();
        if (NC) { return; }
        // p = a + v
        LDA #2
        Parse.Temp();
        PHA
        LDX #Gen.T
        intVar();
        baseL();
        LDA Parse.fVar
        LDX #Gen.D
        intVar();
        LDA #0
        addLD();
        PLA
        push();
        // a Y loop?
        LDA sc+scNoY
        if (NZ) { return; }
        LDA Parse.fDir
        CMP #Scanner.kTo
        if (NZ) { return; }
        LDA Parse.fLk
        CMP #Gen.kConst
        if (NZ) { return; }
        LDA Parse.fL1
        CMP #0x7F
        if (Z)
        {
            LDA Parse.fL0
            CMP #0xFF
            if (Z) { return; }              // to MAXINT: no limit + 1
        }
        forY();
    }

    const string tYEnd   = "CLC|LDA %a|ADC #%n|STA ZP.TOP0|";
    const string tYEnd2  = "LDA %a|ADC #%n|";
    const string tYSta   = "STA %n|";
    const string tYBase  = "SEC|LDA %n|SBC ZP.TOP0|TAY|";
    const string tYBase2 = "LDA %n|SBC #0x00|STA %n|";
    const string tYBase3 = "LDA ZP.TOP0|STA %n|";

    // The for just entered (the table's last) becomes a Y loop: e = a + limit + 1 (its high
    // byte kept), then p's low byte becomes e's and p's high byte and Y the rest, so that
    // [p], Y is a[v] and the page ends where Y wraps to 0 at e
    forY()
    {
        LDX trCount
        DEX
        LDA trArr, X
        LDX #0
        Symbols.At();
        baseL();
        LDA #1
        Parse.Temp();
        PHA                                 // e's high byte
        CLC
        LDA Parse.fL0
        ADC #1
        STA Gen.FmtNumL
        LDA Parse.fL1
        ADC #0
        PHA                                 // (limit + 1)'s high byte
        STZ Gen.fmtK
        LDA #(tYEnd % 256)
        LDY #(tYEnd / 256)
        Gen.Fmt();
        PLA
        STA Gen.FmtNumL
        INC Gen.fmtK
        LDA #(tYEnd2 % 256)
        LDY #(tYEnd2 / 256)
        Gen.Fmt();
        PLA
        PHA
        STA Gen.FmtNumL
        LDA #(tYSta % 256)
        LDY #(tYSta / 256)
        Gen.Fmt();
        LDX trCount
        DEX
        LDA trPtr, X
        STA Gen.FmtNumL
        LDA #(tYBase % 256)
        LDY #(tYBase / 256)
        Gen.Fmt();
        INC Gen.FmtNumL
        LDA #(tYBase2 % 256)
        LDY #(tYBase2 / 256)
        Gen.Fmt();
        DEC Gen.FmtNumL
        LDA #(tYBase3 % 256)
        LDY #(tYBase3 / 256)
        Gen.Fmt();
        LDX trCount
        DEX
        PLA
        STA trEnd, X
        LDA #1
        STA trY, X
        LDA sc+scPlain
        STA yPlain
    }

    const byte[] yPlain = { 0 };            // the last Y loop's scPlain

    // for: C set if the innermost loop is a Y loop for the variable fVar (its step: ForYStep)
    ForIsY()
    {
        LDX trCount
        if (Z) { CLC return; }
        DEX
        LDA trMode, X
        CMP #modeFor
        if (NZ) { CLC return; }
        LDA trVar, X
        CMP Parse.fVar
        if (NZ) { CLC return; }
        LDA trY, X
        if (Z) { CLC return; }
        SEC
    }

    const string tYStep  = "INY|BNE %l|INC %n|LDA %n|";
    const string tYTest  = "CMP %n|BNE %l|";

    // A Y loop's step and test, back to the label FmtLabel: Y steps, and at its wrap the
    // page; it ends at e. Leaves the table.
    ForYStep()
    {
        DEC trCount
        LDX trCount
        LDA trPtr, X
        INC A
        STA Gen.FmtNumL
        LDA #(tYStep % 256)
        LDY #(tYStep / 256)
        Gen.Fmt();
        LDX trCount
        LDA trEnd, X
        STA Gen.FmtNumL
        LDA #(tYTest % 256)
        LDY #(tYTest / 256)
        Gen.Fmt();
    }

    const string tIncP = "INC %d|BNE +2|INC ";
    const string tDecP = "LDA %d|BNE +2|DEC ";
    const string tHiP  = "%d|";
    const string tDecLo = "DEC %d|";

    // for: after its variable stepped: its pointer steps too (A = the direction's token)
    ForStep()
    {
        PHA
        LDX trCount
        if (Z) { PLA return; }
        DEX
        LDA trMode, X
        CMP #modeFor
        if (NZ) { PLA return; }
        LDA trVar, X
        CMP Parse.fVar
        if (NZ) { PLA return; }
        LDA trPtr, X
        DEC trCount
        LDX #Gen.T
        intVar();
        STZ Gen.fmtK
        PLA
        CMP #Scanner.kTo
        if (Z)
        {
            LDA #(tIncP % 256)
            LDY #(tIncP / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA #(tHiP % 256)
            LDY #(tHiP / 256)
            Gen.Fmt();
            return;
        }
        LDA #(tDecP % 256)
        LDY #(tDecP / 256)
        Gen.Fmt();
        INC Gen.fmtK
        LDA #(tHiP % 256)
        LDY #(tHiP / 256)
        Gen.Fmt();
        STZ Gen.fmtK
        LDA #(tDecLo % 256)
        LDY #(tDecLo / 256)
        Gen.Fmt();
    }

    const string tTestLo = "LDA %a|CMP %b|";
    const string tTestHi = "LDA %a|SBC %b|";
    const string tBcc    = "BCC %l|";
    const string tBne    = "BNE %l|";
    const string tBeq    = "BEQ %l|";

    // while: Tok is the condition's first token. If it is `v < b` or `v <= b` and the loop may
    // keep a pointer, compiles the whole while statement that way. C set if it did.
    WhilePointer()
    {
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { CLC return; }
        Symbols.Find();
        if (NC) { CLC return; }
        zeroPageInt();
        if (NC) { CLC return; }
        STA sc+scVar
        LDA #modeWhile
        STA sc+scMode
        Scanner.Mark();
        Scanner.Next();
        LDA Scanner.Tok
        PHA                                 // the relation
        CMP #Scanner.tLt
        if (NZ)
        {
            CMP #Scanner.tLe
            if (NZ) { PLA Scanner.Back(); CLC return; }
        }
        Scanner.Next();
        // b: a number (an integer), a constant integer or a zero page integer
        STZ sc+scBound
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (Z)
        {
            LDA Scanner.TokNum1
            BMI notWhile
            LDA Scanner.TokNum2
            ORA Scanner.TokNum3
            BNE notWhile
        }
        else
        {
            CMP #Scanner.tIdent
            BNE notWhile
            Symbols.Find();
            BCC notWhile
            CMP #Symbols.sConst
            if (Z)
            {
                LDY #Symbols.eType
                LDA [Symbols.SymPtr], Y
                CMP #Gen.tInt
                BNE notWhile
            }
            else
            {
                zeroPageInt();
                BCC notWhile
                STA sc+scBound
            }
        }
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.kDo
        BNE notWhile
        Scanner.Next();
        // the statement: v only as a[v] and in steps
        LDA Scanner.markPos
        PHA
        LDA Scanner.markPos+1
        PHA
        LDA Scanner.markLine
        PHA
        LDA Scanner.markLine+1
        PHA
        LDA Scanner.incVars+Scanner.incMark
        PHA
        LDA Scanner.incVars+Scanner.markDir
        PHA
        LDA Scanner.incVars+Scanner.markDir+1
        PHA
        scan();
        PLA
        STA Scanner.incVars+Scanner.markDir+1
        PLA
        STA Scanner.incVars+Scanner.markDir
        PLA
        STA Scanner.incVars+Scanner.incMark
        PLA
        STA Scanner.markLine+1
        PLA
        STA Scanner.markLine
        PLA
        STA Scanner.markPos+1
        PLA
        STA Scanner.markPos
        arrayOk();
        BCC notWhile
        // the array's pointer in zero page: low in the heap, so p = a + v cannot pass 0xFFFF
        LDY #(Symbols.eAddr + 1)
        LDA [Symbols.SymPtr], Y
        BNE notWhile
        // b and s must keep their values
        LDX assignedCount
        loop
        {
            CPX #0
            if (Z) { break; }
            DEX
            LDA assigned, X
            CMP sc+scBound
            BEQ notWhile
            CMP sc+scS
            BEQ notWhile
        }
        // it is: back to the condition's first token, and compiled here
        PLA
        STA sc+scRel
        Scanner.Back();
        compileWhile();
        SEC
        return;
    notWhile:
        PLA
        Scanner.Back();
        CLC
    }

    // the while statement, a pointer loop: Tok is v, the relation in sc+scRel, the array sc+scArr
    compileWhile()
    {
        // p = a + v, e = a + b (worked out before the loop)
        LDA sc+scArr
        LDX #0
        Symbols.At();
        LDA #2
        Parse.Temp();
        PHA                                 // p
        LDX #Gen.T
        intVar();
        baseL();
        LDA sc+scVar
        LDX #Gen.D
        intVar();
        LDA #0
        addLD();
        Scanner.Next();                     // past v
        Scanner.Next();                     // past the relation
        Expr.Factor();                      // b: D (no code)
        LDA #Gen.tInt
        STA Gen.dType
        LDA #2
        Parse.Temp();
        PHA                                 // e
        LDX #Gen.T
        intVar();
        LDA sc+scArr
        LDX #0
        Symbols.At();
        baseL();
        LDA #0
        addLD();
        LDA #Scanner.kDo
        Parse.Expect();
        // tested at the bottom: JMP T; B: the statement; T: p against e, to B while it holds
        Gen.NewLabel();                     // T: the test
        Gen.Jump();
        Gen.PushLabel();
        Gen.NewLabel();                     // B: the body
        Gen.PlaceLabel();
        Gen.PushLabel();
        // the statement, with the pointer in the table
        TSX
        LDA 0x0106, X                       // p (under e, T and B)
        push();
        Parse.Statement();
        DEC trCount
        Gen.PullLabel();                    // B
        LDA Gen.FmtLabelL
        STA Parse.pTemp
        LDA Gen.FmtLabelH
        STA sc+scF
        Gen.PullLabel();                    // T
        Gen.PlaceLabel();                   // T:
        LDA sc+scF
        STA Gen.FmtLabelH
        LDA Parse.pTemp
        STA Gen.FmtLabelL                   // the branch goes to B
        // p against e, high bytes first: to B while p < e (or p <= e), else on to F
        TSX
        LDA 0x0102, X                       // p
        LDX #Gen.L
        intVar();
        TSX
        LDA 0x0101, X                       // e
        LDX #Gen.D
        intVar();
        LDA #1
        STA Gen.fmtK
        LDA #(tTestLo % 256)
        LDY #(tTestLo / 256)
        Gen.Fmt();                          // LDA p+1, CMP e+1
        LDA #(tBcc % 256)
        LDY #(tBcc / 256)
        Gen.Fmt();                          // to B
        Gen.NewLabel();                     // F: past the loop
        LDA #(tBne % 256)
        LDY #(tBne / 256)
        Gen.Fmt();
        LDA Gen.FmtLabelL
        PHA
        LDA Gen.FmtLabelH
        PHA
        LDA sc+scF
        STA Gen.FmtLabelH
        LDA Parse.pTemp
        STA Gen.FmtLabelL                   // B
        STZ Gen.fmtK
        LDA #(tTestLo % 256)
        LDY #(tTestLo / 256)
        Gen.Fmt();                          // LDA p, CMP e
        LDA #(tBcc % 256)
        LDY #(tBcc / 256)
        Gen.Fmt();
        LDA sc+scRel
        CMP #Scanner.tLe
        if (Z)
        {
            LDA #(tBeq % 256)
            LDY #(tBeq / 256)
            Gen.Fmt();
        }
        PLA
        STA Gen.FmtLabelH
        PLA
        STA Gen.FmtLabelL
        Gen.PlaceLabel();                   // F:
        // v = p - a
        PLA                                 // e
        LDA sc+scArr
        LDX #0
        Symbols.At();
        baseL();                            // the array's address (a constant) into D
        Gen.LToD();
        PLA                                 // p
        LDX #Gen.L
        intVar();
        LDA sc+scVar
        LDX #Gen.T
        intVar();
        LDA #1
        addLD();
    }

    // An assignment to the zero page variable D (Tok after :=): if a while's pointer stands
    // for it, it is a step: p := p + s (or - s). C set if it was.
    Step()
    {
        LDA Gen.dVal1
        if (NZ) { CLC return; }             // (a variable in the data area)
        LDA Gen.dVal0
        findVar();
        if (NC) { return; }
        LDA trMode, X
        CMP #modeWhile
        if (NZ) { CLC return; }
        LDA trPtr, X
        PHA
        Scanner.Next();                     // past v
        LDA Scanner.Tok
        PHA                                 // + or -
        Scanner.Next();
        Expr.Factor();                      // s: D (no code)
        LDA #Gen.tInt
        STA Gen.dType
        PLA
        TAY
        PLA
        PHY
        PHA
        LDX #Gen.T
        intVar();
        PLA
        LDX #Gen.L
        intVar();
        PLA
        CMP #Scanner.tPlus
        if (Z) { LDA #0 }
        else   { LDA #1 }
        addLD();
        SEC
    }
}

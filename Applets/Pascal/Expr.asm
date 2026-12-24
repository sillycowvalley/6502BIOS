unit Expr
{
    // pas's expressions and conditions (Applets/Pascal/Docs/Pas.md). An expression's value is
    // the operand D (Gen): a constant, a variable or a frame variable is not loaded until an
    // operation needs it, so `k + prime` works on k and prime where they are. A left operand in
    // a register waits on the 6502 stack only when the right one's code would change that
    // register. A condition is branches: Cond goes to the label FmtLabel when it is false, and
    // `and`, `or` and `not` branch on each side in turn (left to right, as Turbo Pascal's
    // short-circuit code does).

    friend Parse, Pas, Start, Gen, Symbols, Loops, Desig, Types, More;

    const byte StopAndOr = 0x66;          // not 0: `and` and `or` end a simple expression (a condition's leaf)
    const byte exOp      = 0x67;
    const byte exType    = 0x68;
    const byte exLevel   = 0x69;          // binaryRight: 1 a factor follows, 2 a term
    const byte exTemp    = 0x6A;
    const byte exDepth   = 0x6B;
    const byte exCount   = 0x85;          // shiftBy's count
    const byte exSize    = 0xAE;          // Designator: a record's size

    const byte lvFactor  = 1;
    const byte lvTerm    = 2;
    const byte lvSimple  = 3;

    // ---- the grammar -----------------------------------------------

    // expression = simple [relation simple]: a relation's value is a boolean (0 or 1) in TOP
    Expression()
    {
        Simple();
        isRelation();
        if (NC) { return; }
        LDA Scanner.Tok
        PHA
        LDA #lvSimple
        binaryRight();
        Gen.NewLabel();                     // F: the relation is false
        PLA
        PHA
        TAX
        Gen.PushLabel();
        TXA
        Compare();
        Gen.PullLabel();
        PLA                                 // (the relation)
        Gen.PushLabel();
        Gen.NewLabel();                     // E: the end
        Gen.PushLabel();
        LDA #(tTrue % 256)
        LDY #(tTrue / 256)
        Gen.Fmt();
        Gen.PullLabel();                    // E
        LDA Gen.FmtLabelL
        STA exTemp
        LDA Gen.FmtLabelH
        STA exDepth
        Gen.PullLabel();                    // F
        Gen.PlaceLabel();                   // F:
        LDA #(tFalse % 256)
        LDY #(tFalse / 256)
        Gen.Fmt();
        LDA exDepth
        STA Gen.FmtLabelH
        LDA exTemp
        STA Gen.FmtLabelL
        Gen.PlaceLabel();                   // E:
        LDA #(tStoreBool % 256)
        LDY #(tStoreBool / 256)
        Gen.Fmt();
        LDA #Gen.kTop
        STA Gen.dKind
        LDA #Gen.tBool
        STA Gen.dType
    }
    const string tTrue      = "LDA #0x01|BRA %l|";
    const string tFalse     = "LDA #0x00|";
    const string tStoreBool = "STA ZP.TOP0|";

    // C set if the token is a relation (= <> < <= > >=)
    isRelation()
    {
        LDA Scanner.Tok
        CMP #Scanner.kIn
        if (Z) { SEC return; }
        CMP #Scanner.tEq
        if (NC) { return; }
        CMP #(Scanner.tGe + 1)
        if (C) { CLC return; }
        SEC
    }

    // simple = [+|-] term {(+|-|or|xor) term}
    Simple()
    {
        LDA Scanner.Tok
        CMP #Scanner.tMinus
        if (Z)
        {
            Scanner.Next();
            Term();
            negate();
        }
        else
        {
            CMP #Scanner.tPlus
            if (Z) { Scanner.Next(); }
            Term();
        }
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tPlus
            if (Z) { simpleOp(); continue; }
            CMP #Scanner.tMinus
            if (Z) { simpleOp(); continue; }
            CMP #Scanner.kXor
            if (Z) { simpleOp(); continue; }
            CMP #Scanner.kOr
            if (NZ) { break; }
            LDA StopAndOr
            if (NZ) { break; }
            simpleOp();
        }
    }

    // the operator in Tok and the term after it
    simpleOp()
    {
        LDA Scanner.Tok
        PHA
        LDA #lvTerm
        binaryRight();
        PLA
        BinOp();
    }

    // term = factor {(*|/|div|mod|and) factor}
    Term()
    {
        Factor();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tStar
            if (Z) { termOp(); continue; }
            CMP #Scanner.tSlash
            if (Z) { termOp(); continue; }
            CMP #Scanner.kDiv
            if (Z) { termOp(); continue; }
            CMP #Scanner.kMod
            if (Z) { termOp(); continue; }
            CMP #Scanner.kShl
            if (Z) { termOp(); continue; }
            CMP #Scanner.kShr
            if (Z) { termOp(); continue; }
            CMP #Scanner.kAnd
            if (NZ) { break; }
            LDA StopAndOr
            if (NZ) { break; }
            termOp();
        }
    }

    termOp()
    {
        LDA Scanner.Tok
        PHA
        LDA #lvFactor
        binaryRight();
        PLA
        BinOp();
    }

    // D is the left operand and Tok an operator: moves past it and parses the right operand
    // (a factor, A = lvFactor, a term, lvTerm, or a simple expression, lvSimple) into D, with the left one in L. A left
    // operand in a register goes on the 6502 stack first if the right one's code may change it.
    binaryRight()
    {
        STA exLevel
        Scanner.Next();
        LDX #Gen.D
        Gen.Volatile();
        if (C)
        {
            nextIsSimple();
            if (NC)
            {
                LDX #Gen.D
                Gen.Push();
            }
        }
        Gen.PushD();
        LDA exLevel
        CMP #lvFactor
        if (Z) { Factor(); }
        else
        {
            CMP #lvTerm
            if (Z) { Term(); }
            else   { Simple(); }
        }
        Gen.PullL();
    }

    // C set if the operand that starts at Tok is simple: a number, a character, a constant or
    // a scalar variable (in zero page or a frame) that nothing follows that would make it more
    // (an index, a call, or for a term a * / div mod and). Its code is then no code.
    nextIsSimple()
    {
        Scanner.Mark();
        STZ exTemp
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (Z) { INC exTemp }
        CMP #Scanner.tReal
        if (Z) { INC exTemp }
        CMP #Scanner.tString
        if (Z) { INC exTemp }
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (Z)
        {
            Symbols.Find();
            if (C)
            {
                CMP #Symbols.sConst
                if (Z) { INC exTemp }
                CMP #Symbols.sVar
                if (Z)
                {
                    LDY #Symbols.eStore
                    LDA [Symbols.SymPtr], Y
                    CMP #Symbols.stZp
                    if (Z) { INC exTemp }
                    CMP #Symbols.stAbs
                    if (Z) { INC exTemp }
                    CMP #Symbols.stFrame
                    if (Z)
                    {
                        LDY #Symbols.eLevel
                        LDA [Symbols.SymPtr], Y
                        CMP Parse.Level
                        if (Z) { INC exTemp }   // (an outer routine's is code: through the display)
                        LDA #Symbols.stFrame
                    }
                    CMP #Symbols.stString
                    if (Z) { INC exTemp }   // (a string variable whole: its address, no code yet)
                    CMP #Symbols.stRef
                    if (Z)
                    {
                        LDY #Symbols.eType
                        LDA [Symbols.SymPtr], Y
                        CMP #Gen.tStr
                        if (Z) { INC exTemp }   // (a routine's: the same)
                    }
                }
            }
        }
        LDA exTemp
        if (NZ)
        {
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tLBrack
            if (Z) { STZ exTemp }
            CMP #Scanner.tLParen
            if (Z) { STZ exTemp }
            CMP #Scanner.tCaret
            if (Z) { STZ exTemp }
            CMP #Scanner.tDot
            if (Z) { STZ exTemp }
            LDA exLevel
            CMP #lvSimple
            if (Z)
            {
                LDA Scanner.Tok
                CMP #Scanner.tPlus
                if (Z) { STZ exTemp }
                CMP #Scanner.tMinus
                if (Z) { STZ exTemp }
                CMP #Scanner.kXor
                if (Z) { STZ exTemp }
                CMP #Scanner.kOr
                if (Z)
                {
                    LDA StopAndOr
                    if (Z) { STZ exTemp }
                }
            }
            LDA exLevel
            CMP #lvFactor
            if (NZ)
            {
                LDA Scanner.Tok
                CMP #Scanner.tStar
                if (Z) { STZ exTemp }
                CMP #Scanner.tSlash
                if (Z) { STZ exTemp }
                CMP #Scanner.kDiv
                if (Z) { STZ exTemp }
                CMP #Scanner.kMod
                if (Z) { STZ exTemp }
                CMP #Scanner.kShl
                if (Z) { STZ exTemp }
                CMP #Scanner.kShr
                if (Z) { STZ exTemp }
                CMP #Scanner.kAnd
                if (Z)
                {
                    LDA StopAndOr
                    if (Z) { STZ exTemp }
                }
            }
        }
        Scanner.Back();
        LDA exTemp
        CMP #1
    }

    // factor = number | string | name | name[expression] | call | (expression) | not factor
    Factor()
    {
        LDA Scanner.Tok
        switch (A)
        {
            case Scanner.tNumber: { number(); }
            case Scanner.tReal:
            {
                number();
                LDA #Gen.tReal
                STA Gen.dType
                LDX #Gen.D
                LDA Scanner.realVars+Scanner.TokExp
                Gen.RealConst();
            }
            case Scanner.tString:
            {
                LDA Scanner.StrLen
                CMP #1
                if (Z)
                {
                    LDA Fail.StrBuf
                    LDY #0
                    LDX #Gen.tChar
                    Gen.ConstD();
                }
                else
                {
                    Gen.AddString();
                }
                Scanner.Next();
            }
            case Scanner.tLParen:
            {
                Scanner.Next();
                Inner();
                Fail.ExpectRParen();
            }
            case Scanner.kNot:
            {
                Scanner.Next();
                Factor();
                notD();
            }
            case Scanner.tIdent:
            {
                name();
            }
            case Scanner.tLBrack:
            {
                setConstructor();
            }
            case Scanner.kNil:
            {
                LDA #0
                LDY #0
                LDX #Gen.tInt
                Gen.ConstD();
                Scanner.Next();
            }
            default:
            {
                Fail.ErrorExpression();
            }
        }
    }

    // An expression inside brackets or a call's: `and` and `or` are operators again
    Inner()
    {
        LDA StopAndOr
        PHA
        STZ StopAndOr
        Expression();
        PLA
        STA StopAndOr
    }

    // D = the number in TokNum: an integer if it fits (to 32767), else a longint
    number()
    {
        LDX #3
        loop
        {
            LDA Scanner.TokNum, X
            STA Gen.dVal0, X
            DEX
            if (MI) { break; }
        }
        LDA #Gen.kConst
        STA Gen.dKind
        LDX #Gen.tInt
        LDA Scanner.TokNum2
        ORA Scanner.TokNum3
        if (NZ) { LDX #Gen.tLong }
        LDA Scanner.TokNum1
        if (MI) { LDX #Gen.tLong }
        STX Gen.dType
        Scanner.Next();
    }

    // a name in an expression: a constant, a variable, an element, a call
    name()
    {
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        switch (A)
        {
            case Symbols.sConst:
            {
                LDY #Symbols.eType
                LDA [Symbols.SymPtr], Y
                STA Gen.dType
                LDX #0
                LDY #Symbols.eAddr
                loop
                {
                    LDA [Symbols.SymPtr], Y
                    STA Gen.dVal0, X
                    INY
                    INX
                    CPX #4
                    if (Z) { break; }
                }
                LDA #Gen.kConst
                LDX Gen.dType
                CPX #Gen.tStr
                if (Z) { LDA #Gen.kStr }
                STA Gen.dKind
                Scanner.Next();
            }
            case Symbols.sVar:
            {
                variable();
            }
            case Symbols.sWithField:
            {
                Desig.WithValue();
            }
            case Symbols.sFunc:
            {
                CallRoutine();
            }
            case Symbols.sBuiltin:
            {
                builtin();
            }
            default:
            {
                Fail.ErrorExpression();
            }
        }
    }

    // D = the variable at SymPtr (Tok is its name)
    variable()
    {
        Desig.Takes();
        if (C) { Desig.Value(); return; }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA Gen.dType
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (Z)
        {
            LDA #Gen.kVar
            STA Gen.dKind
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            STA Gen.dVal0
            STZ Gen.dVal1
            Scanner.Next();
            return;
        }
        CMP #Symbols.stAbs
        if (Z)
        {
            LDA #Gen.kVar
            STA Gen.dKind
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            STA Gen.dVal0
            INY
            LDA [Symbols.SymPtr], Y
            STA Gen.dVal1
            Scanner.Next();
            return;
        }
        CMP #Symbols.stFrame
        if (Z)
        {
            CheckLevel();
            LDA #Gen.kFrame
            STA Gen.dKind
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            STA Gen.dVal0
            Scanner.Next();
            return;
        }
        CMP #Symbols.stRecord
        if (Z) { recordValue(); return; }
        CMP #Symbols.stRef
        if (Z)
        {
            LDA Gen.dType
            CMP #Gen.tRec
            if (Z) { recordValue(); return; }
            CMP #Gen.tStr
            if (Z)
            {
                // a routine's string: whole, or an element
                RefPlace();
                PHA
                PHY
                Scanner.Next();
                PLY
                PLA
                LDX Scanner.Tok
                CPX #Scanner.tLBrack
                if (Z) { RefElement(); return; }
                LDX #Gen.smRef
                strVarD();
                return;
            }
            // a var parameter: through the address it holds
            RefToIdy();
            Scanner.Next();
            idyValue();
            return;
        }
        // an array, a string or a typed string constant: one element, or a string whole
        Symbols.Push();
        Scanner.Next();
        Symbols.Pop();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (Z)
        {
            Element();
            return;
        }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stString
        if (Z)
        {
            LDA Symbols.SymIndex            // its entry
            LDY Symbols.SymIndexH
            LDX #Gen.smZp
            strVarD();
            return;
        }
        CMP #Symbols.stImage
        if (Z)
        {
            LDA Symbols.SymIndex            // its entry
            LDY Symbols.SymIndexH
            LDX #Gen.smImage
            strVarD();
            return;
        }
        Fail.ErrorIndex();
    }

    // D = a record's field (SymPtr: the record or a var record)
    recordValue()
    {
        Designator();
        if (NC) { Fail.ErrorType(); }        // a record whole is not a value
        LDA exType
        STA Gen.dType
        idyValue();
    }

    // SymPtr, a routine's string (its frame holds its address): A = its frame offset, Y = 0, or
    // the display if it is an outer routine's
    RefPlace()
    {
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        CMP Parse.Level
        if (Z) { LDA #0 }
        else { Parse.Display(); }
        PHA
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        PLY
    }

    // D = a string variable: X = its mode (Gen.smZp ...), A, Y = its value (an entry's low and
    // high byte, or RefPlace's)
    strVarD()
    {
        STA Gen.dVal1
        STY Gen.dVal2
        STX Gen.dVal0
        LDA #Gen.kStrVar
        STA Gen.dKind
        LDA #Gen.tStr
        STA Gen.dType
    }

    const string tRefElem0 = "LDY #%n|LDA [CRuntime.FP], Y|CLC|ADC %b|STA ZP.IDYL|";
    const string tRefElem1 = "INY|LDA [CRuntime.FP], Y|ADC %b|STA ZP.IDYH|";

    const string tOutElem0 = "LDA [%n], Y|CLC|ADC %b|STA ZP.IDYL|";
    const string tOutElem1 = "INY|LDA [%n], Y|ADC %b|STA ZP.IDYH|";

    // Tok is '[' after a routine's string, A, Y its place (RefPlace): ZP.IDY = its element's
    // address, D = the element (a char at [ZP.IDYL])
    RefElement()
    {
        PHY
        PHA
        Scanner.Next();
        Inner();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kFrame
        if (Z) { indexTop(); }
        LDA Gen.dKind
        CMP #Gen.kStack
        if (Z) { indexTop(); }
        PLA
        STA Gen.FmtNumL
        STZ Gen.fmtK
        PLA
        if (Z)
        {
            CLC
            LDA Gen.FmtNumL
            ADC Gen.FpShift
            STA Gen.FmtNumL
            LDA #(tRefElem0 % 256)
            LDY #(tRefElem0 / 256)
            Gen.Fmt();
            LDA #(tRefElem1 % 256)
            LDY #(tRefElem1 / 256)
        }
        else
        {
            PHA
            LDA #(Desig.tDisplayY % 256)
            LDY #(Desig.tDisplayY / 256)
            Gen.Fmt();
            PLA
            STA Gen.FmtNumL
            LDA #(tOutElem0 % 256)
            LDY #(tOutElem0 / 256)
            Gen.Fmt();
            LDA #(tOutElem1 % 256)
            LDY #(tOutElem1 / 256)
        }
        INC Gen.fmtK
        Gen.Fmt();
        LDA #Gen.kInd
        STA Gen.dKind
        LDA #Gen.tChar
        STA Gen.dType
        STZ Gen.dVal0
    }

    const string tRefIdy = "LDY #%n|LDA [CRuntime.FP], Y|STA ZP.IDYL|INY|LDA [CRuntime.FP], Y|STA ZP.IDYH|";
    const string tRefIdyS = "LDY #%n|PFrame.FrameIdy();|";

    // ZP.IDY = the address the var parameter at SymPtr holds
    RefToIdy()
    {
        CheckLevel();
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        CLC
        ADC Gen.FpShift
        STA Gen.FmtNumL
        LDA #(tRefIdyS % 256)
        STA Gen.alt
        LDA #(tRefIdyS / 256)
        STA Gen.alt+1
        LDA #(tRefIdy % 256)
        LDY #(tRefIdy / 256)
        Gen.Either();
    }

    // D = the value of type dType at ZP.IDY: [ZP.IDYL] for a byte, else loaded into TOP
    idyValue()
    {
        STZ Gen.dVal0
        LDA Gen.dType
        Gen.Width();
        CMP #1
        if (Z)
        {
            LDA #Gen.kInd
            STA Gen.dKind
            return;
        }
        STA Gen.genWidth
        Gen.Word2();
        if (Z)
        {
            STZ Gen.FmtNumL
            LDA #(tLoadElemW % 256)
            LDY #(tLoadElemW / 256)
            Gen.FrameFmt();
            LDA #Gen.kTop
            STA Gen.dKind
            return;
        }
        STZ Gen.fmtK
        loop
        {
            LDA Gen.fmtK
            STA Gen.FmtNumL
            LDA #(tLoadElem % 256)
            LDY #(tLoadElem / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA Gen.fmtK
            CMP Gen.genWidth
            if (Z) { break; }
        }
        LDA #Gen.kTop
        STA Gen.dKind
    }

    const string tFrameAddr = "CLC|LDA CRuntime.FPL|ADC #%n|STA ZP.TOP0|LDA CRuntime.FPH|ADC #0x00|STA ZP.TOP1|";
    const string tIdyTop    = "LDA ZP.IDYL|STA ZP.TOP0|LDA ZP.IDYH|STA ZP.TOP1|";
    const string tAYTop     = "STA ZP.TOP0|STY ZP.TOP1|";

    // A var argument (Tok: its name): D = its address (an int), exType = its type
    Address()
    {
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorArguments(); }
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        CMP #Symbols.sWithField
        if (Z) { Desig.WithAddress(); return; }
        CMP #Symbols.sBuiltin
        if (Z)
        {
            // input and output as text arguments: the console's input record, and 0 (Write's
            // console)
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            CMP #Symbols.bOutput
            if (Z)
            {
                LDA #0
                LDY #0
                LDX #Gen.tInt
                Gen.ConstD();
            }
            else
            {
                CMP #Symbols.bInput
                if (NZ) { Fail.ErrorArguments(); }
                LDA #(tConsoleAddr % 256)
                LDY #(tConsoleAddr / 256)
                Gen.FileCall();
                topInt();
            }
            LDA #Types.tText
            STA exType
            Scanner.Next();
            return;
        }
        CMP #Symbols.sVar
        if (NZ) { Fail.ErrorArguments(); }
        Desig.Takes();
        if (C) { Desig.Address(); return; }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA exType
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (Z)
        {
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            LDY #0
            LDX #Gen.tInt
            Gen.ConstD();
            Scanner.Next();
            return;
        }
        CMP #Symbols.stFrame
        if (Z)
        {
            CheckLevel();
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            CLC
            ADC Gen.FpShift
            STA Gen.FmtNumL
            LDA #(tFrameAddr % 256)
            LDY #(tFrameAddr / 256)
            Gen.Fmt();
            topInt();
            Scanner.Next();
            return;
        }
        CMP #Symbols.stAbs
        if (Z)
        {
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            PHA
            INY
            LDA [Symbols.SymPtr], Y
            TAY
            PLA
            LDX #Gen.tInt
            Gen.ConstD();
            Scanner.Next();
            return;
        }
        CMP #Symbols.stRef
        if (Z)
        {
            LDA exType
            CMP #Gen.tRec
            if (Z) { CheckLevel(); recordAddress(); return; }
            // the address it holds
            LDY #Symbols.eLevel
            LDA [Symbols.SymPtr], Y
            CMP Parse.Level
            if (NZ)                         // (an outer routine's string)
            {
                RefPlace();
                LDX #Gen.smRef
                BRA through
            }
            LDA #Gen.kFrame
            STA Gen.dKind
            LDA #Gen.tInt
            STA Gen.dType
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            STA Gen.dVal0
            Scanner.Next();
            return;
        }
        CMP #Symbols.stRecord
        if (Z) { recordAddress(); return; }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stArray
        if (Z)
        {
            LDY #Symbols.eElem
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tRec
            if (Z) { recordAddress(); return; }
            LDY #Symbols.eStore
            LDA [Symbols.SymPtr], Y
        }
        CMP #Symbols.stString
        if (Z)
        {
            // a string: its address (its pointer's value, or a constant)
            baseT();
            LDX #5
            loop
            {
                LDA Gen.T, X
                STA Gen.D, X
                DEX
                if (MI) { break; }
            }
            STZ Gen.dVal2
            STZ Gen.dVal3
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tLBrack
            if (Z) { Fail.ErrorArguments(); }    // (a var char from a string's element: not yet)
            return;
        }
        CMP #Symbols.stImage
        if (Z)
        {
            LDA Symbols.SymIndex
            LDY Symbols.SymIndexH
            LDX #Gen.smImage
        through:
            strVarD();
            LDX #Gen.D
            Gen.StrAddr();
            LDA #(tAYTop % 256)
            LDY #(tAYTop / 256)
            Gen.Fmt();
            topInt();
            Scanner.Next();
            return;
        }
        CMP #Symbols.stArray
        if (NZ) { Fail.ErrorArguments(); }
        // an element: its address
        LDY #Symbols.eElem
        LDA [Symbols.SymPtr], Y
        STA exType
        PHA
        Symbols.Push();
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (NZ) { Fail.ErrorIndex(); }
        Scanner.Next();
        Inner();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
        Symbols.Pop();
        Loops.Tracked();
        if (C)
        {
            // a pointer loop's p
            STA Gen.dVal0
            STZ Gen.dVal1
            LDA #Gen.kVar
            STA Gen.dKind
            LDA #Gen.tInt
            STA Gen.dType
            PLA
            STA exType
            return;
        }
        IndexToIdy();
        LDA #(tIdyTop % 256)
        LDY #(tIdyTop / 256)
        Gen.Fmt();
        topInt();
        PLA
        STA exType
    }

    // A var argument that is a record, an element of records or a field: its address (D, in TOP)
    recordAddress()
    {
        Designator();
        LDA #(tIdyTop % 256)
        LDY #(tIdyTop / 256)
        Gen.Fmt();
        topInt();
    }

    // D = an int in TOP
    topInt()
    {
        LDA #Gen.kTop
        STA Gen.dKind
        LDA #Gen.tInt
        STA Gen.dType
    }

    // A frame variable must be the current routine's (an outer routine's is not reached yet)
    CheckLevel()
    {
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        CMP Parse.Level
        if (NZ) { Fail.ErrorOuter(); }
    }

    const string tShiftTop   = "ASL ZP.TOP0|ROL ZP.TOP1|";
    const string tIdyImageK  = "LDA #((%g + 1 + %w) %% 256)|STA ZP.IDYL|LDA #((%g + 1 + %w) / 256)|STA ZP.IDYH|";
    const string tIdyVarK    = "CLC|LDA %d|ADC #%n|STA ZP.IDYL|";
    const string tIdyVarK1   = "LDA %d|ADC #%n|STA ZP.IDYH|";
    const string tIdyImage0  = "CLC|LDA #((%g + 1) %% 256)|ADC %b|STA ZP.IDYL|";
    const string tIdyImage1  = "LDA #((%g + 1) / 256)|ADC %b|STA ZP.IDYH|";
    const string tIdyVar0    = "CLC|LDA %d|ADC %b|STA ZP.IDYL|";
    const string tIdyVar1    = "LDA %d|ADC %b|STA ZP.IDYH|";
    const string tLoadElem   = "LDY #%n|LDA [ZP.IDYL], Y|STA ZP.TOP%k|";
    const string tLoadElemW  = "LDY #%n|PFrame.IdyTop();|";

    // Tok is '[' after an array's or string's name (SymPtr): D = the element
    Element()
    {
        Symbols.Push();
        Scanner.Next();
        Inner();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
        Symbols.Pop();
        Loops.Tracked();
        if (C)
        {
            // a pointer loop's a[v]: [p]
            STA Gen.dVal0
            LDA Loops.trackY
            STA Gen.dVal1                   // not 0: [p], Y
            ElementType();
            STA Gen.dType
            LDA #Gen.kInd
            STA Gen.dKind
            return;
        }
        IndexToIdy();
        ElementType();
        CMP #Gen.tRec
        if (Z)
        {
            // an element that is a record: one of its fields
            RecType();
            FieldSuffix();
            if (NC) { Fail.ErrorType(); }    // a record whole is not a value
            LDA exType
            STA Gen.dType
            idyValue();
            return;
        }
        STA Gen.dType
        STZ Gen.dVal0
        Gen.Width();
        CMP #1
        if (Z)
        {
            LDA #Gen.kInd
            STA Gen.dKind
            return;
        }
        // a wider element goes into TOP
        STA Gen.genWidth
        Gen.Word2();
        if (Z)
        {
            STZ Gen.FmtNumL
            LDA #(tLoadElemW % 256)
            LDY #(tLoadElemW / 256)
            Gen.FrameFmt();
            LDA #Gen.kTop
            STA Gen.dKind
            return;
        }
        STZ Gen.fmtK
        loop
        {
            LDA Gen.fmtK
            STA Gen.FmtNumL
            LDA #(tLoadElem % 256)
            LDY #(tLoadElem / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA Gen.fmtK
            CMP Gen.genWidth
            if (Z) { break; }
        }
        LDA #Gen.kTop
        STA Gen.dKind
    }

    const string tMulSize = "LDA #%n|STA ZP.NEXT0|STZ ZP.NEXT1|CMath.Mul16();|";

    // A = the size of an element of the array or string at SymPtr
    ElemSize()
    {
        ElementType();
        CMP #Gen.tRec
        if (Z)
        {
            LDY #Symbols.eParams
            LDA [Symbols.SymPtr], Y
            return;
        }
        Gen.Width();
    }

    const string tPtrIdy  = "LDA %d|STA ZP.IDYL|";
    const string tPtrIdy2 = "LDA %d|STA ZP.IDYH|";
    const string tAddIdy  = "CLC|LDA ZP.IDYL|ADC #%n|STA ZP.IDYL|BCC +2|INC ZP.IDYH|";
    const string tAddIdyS = "LDA #%n|PFrame.AddIdy();|";

    // Tok is a record's name (SymPtr: a record, a var record or an array of records): ZP.IDY =
    // its address, then a field's if `.field` follows. exType = the field's type, or tRec and
    // exSize = the record's size for the record whole (C clear then).
    Designator()
    {
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stRecord
        if (Z)
        {
            baseT();                        // its pointer, or its address
            STZ Gen.fmtK
            LDA #(tPtrIdy % 256)
            LDY #(tPtrIdy / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA #(tPtrIdy2 % 256)
            LDY #(tPtrIdy2 / 256)
            Gen.Fmt();
            Scanner.Next();
            RecType();
            FieldSuffix();
            return;
        }
        CMP #Symbols.stRef
        if (Z)
        {
            RefToIdy();
            Scanner.Next();
            RecType();
            FieldSuffix();
            return;
        }
        // an array of records: an element
        Symbols.Push();
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (NZ) { Fail.ErrorIndex(); }
        Scanner.Next();
        Inner();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
        Symbols.Pop();
        IndexToIdy();
        RecType();
        FieldSuffix();
    }

    // A (low), X (high) = the record type of the variable at SymPtr (its eRec)
    RecType()
    {
        LDY #(Symbols.eRec + 1)
        LDA [Symbols.SymPtr], Y
        TAX
        DEY
        LDA [Symbols.SymPtr], Y
    }

    // A (low), X (high) = a record type's entry: `.field` (Tok '.') adds the field's offset to
    // ZP.IDY: C set, exType its type. Else the record whole: C clear, exType tRec, exSize its size.
    FieldSuffix()
    {
        PHA
        PHX
        LDA Scanner.Tok
        CMP #Scanner.tDot
        if (NZ)
        {
            PLX
            PLA
            Symbols.At();
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA exSize
            LDA #Gen.tRec
            STA exType
            CLC
            return;
        }
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        PLX
        PLA
        Symbols.FindField();
        if (NC) { Fail.ErrorUnknown(); }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA exType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        if (NZ)
        {
            STA Gen.FmtNumL
            LDA #(tAddIdyS % 256)
            STA Gen.alt
            LDA #(tAddIdyS / 256)
            STA Gen.alt+1
            LDA #(tAddIdy % 256)
            LDY #(tAddIdy / 256)
            Gen.Either();
        }
        Scanner.Next();
        SEC
    }

    // A = the element type of the array or string at SymPtr
    ElementType()
    {
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stArray
        if (Z)
        {
            LDY #Symbols.eElem
            LDA [Symbols.SymPtr], Y
            return;
        }
        LDA #Gen.tChar
    }

    // ZP.IDY = the address of element D of the array or string at SymPtr
    IndexToIdy()
    {
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        ElemSize();
        STA exTemp                          // the element's size
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            // a constant index: its offset
            LDA Gen.dVal0
            STA ZP.ACCL
            LDA Gen.dVal1
            STA ZP.ACCH
            LDA exTemp
            Parse.mulAcc();
            LDA ZP.ACCL
            STA Gen.FmtNumL
            LDA ZP.ACCH
            STA Gen.FmtNumH
            LDY #Symbols.eStore
            LDA [Symbols.SymPtr], Y
            CMP #Symbols.stImage
            if (Z)
            {
                LDA #(tIdyImageK % 256)
                LDY #(tIdyImageK / 256)
                Gen.Fmt();
                return;
            }
            baseT();
            STZ Gen.fmtK
            LDA #(tIdyVarK % 256)
            LDY #(tIdyVarK / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA Gen.FmtNumH
            STA Gen.FmtNumL
            LDA #(tIdyVarK1 % 256)
            LDY #(tIdyVarK1 / 256)
            Gen.Fmt();
            return;
        }
        // an index that is not in a register as it is: into TOP, scaled
        LDA Gen.dKind
        CMP #Gen.kFrame
        if (Z) { indexTop(); }
        LDA Gen.dKind
        CMP #Gen.kStack
        if (Z) { indexTop(); }
        LDA exTemp
        CMP #1
        if (NZ)
        {
            indexTop();
            LDA exTemp
            DEC A
            AND exTemp
            if (Z)
            {
                // a power of two: shifts
                LDA exTemp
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
            }
            else
            {
                LDA exTemp
                STA Gen.FmtNumL
                LDA #(tMulSize % 256)
                LDY #(tMulSize / 256)
                LDX #Gen.uMath
                Gen.Call();
            }
        }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stImage
        if (Z)
        {
            STZ Gen.fmtK
            LDA #(tIdyImage0 % 256)
            LDY #(tIdyImage0 / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA #(tIdyImage1 % 256)
            LDY #(tIdyImage1 / 256)
            Gen.Fmt();
            return;
        }
        baseT();
        STZ Gen.fmtK
        LDA #(tIdyVar0 % 256)
        LDY #(tIdyVar0 / 256)
        Gen.Fmt();
        INC Gen.fmtK
        LDA #(tIdyVar1 % 256)
        LDY #(tIdyVar1 / 256)
        Gen.Fmt();
    }

    // the index D into TOP as an int
    indexTop()
    {
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
    }

    // T = the array's address less its low bound's offset: its pointer in zero page (kVar), or
    // a constant in the data area (SymPtr: an array, string or record)
    baseT()
    {
        LDA #Gen.tInt
        STA Gen.tType
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA Gen.tVal0
        INY
        LDA [Symbols.SymPtr], Y
        STA Gen.tVal1
        LDA #Gen.kVar
        LDX Gen.tVal1
        if (NZ) { LDA #Gen.kConst }
        STA Gen.tKind
    }

    // ---- calls and builtins ---------------------------------------

    const string tEnter = "SEC|LDA CRuntime.FPL|SBC #%n|STA CRuntime.FPL|BCS +2|DEC CRuntime.FPH|";
    const string tEnterS = "LDA #%n|PFrame.Enter();|";
    const string tCall  = "%m();|";
    const string tStrValue = "LDA #%n|PLocal.Value();|";

    // A call of the routine at SymPtr (Tok is its name): its arguments go in the frame below
    // the caller's; a function's value is then in TOP (D).
    CallRoutine()
    {
        Symbols.Push();                     // the routine
        LDY #Symbols.eArgs
        LDA [Symbols.SymPtr], Y
        PHA                                 // its arguments' bytes
        if (NZ)
        {
            STA Gen.FmtNumL
            LDA #(tEnterS % 256)
            STA Gen.alt
            LDA #(tEnterS / 256)
            STA Gen.alt+1
            LDA #(tEnter % 256)
            LDY #(tEnter / 256)
            LDX #Gen.uRuntime
            Gen.CallEither();
            PLA
            PHA
            CLC
            ADC Gen.FpShift
            STA Gen.FpShift
        }
        Scanner.Next();
        LDY #Symbols.eParams
        LDA [Symbols.SymPtr], Y
        if (NZ)
        {
            PHA                             // the parameters
            LDA Scanner.Tok
            CMP #Scanner.tLParen
            if (NZ) { Fail.ErrorArguments(); }
            LDA #0
            loop
            {
                PHA                         // this one's number
                Scanner.Next();
                paramAt();
                LDY #Symbols.eStore
                LDA [Symbols.SymPtr], Y
                CMP #Symbols.stGenFrame
                if (Z)
                {
                    // an array or record by value: copied into its place
                    LDY #Symbols.eType
                    LDA [Symbols.SymPtr], Y
                    TAX
                    LDY #Symbols.eLo
                    LDA [Symbols.SymPtr], Y
                    Desig.ValueArgument();
                    PLA
                    INC A
                    TSX
                    CMP 0x0101, X
                    if (Z) { break; }
                    TAX
                    LDA Scanner.Tok
                    CMP #Scanner.tComma
                    if (NZ) { Fail.ErrorArguments(); }
                    TXA
                    continue;
                }
                CMP #Symbols.stGenRef
                if (Z) { LDA #Symbols.stRef }
                CMP #Symbols.stRef
                if (Z)
                {
                    // var: the variable's address, of the parameter's type
                    LDY #Symbols.eType
                    LDA [Symbols.SymPtr], Y
                    PHA
                    LDY #Symbols.eRec
                    CMP #Gen.tStr
                    if (Z) { LDA [Symbols.SymPtr], Y }
                    else { LDA #0 }
                    if (NZ)
                    {
                        // a string by value: its own copy
                        PLA
                        Inner();
                        LDX #Gen.D
                        Gen.StrToSb();
                        paramAt();
                        LDY #Symbols.eCount
                        LDA [Symbols.SymPtr], Y
                        STA Gen.FmtNumL
                        LDA #(tStrValue % 256)
                        LDY #(tStrValue / 256)
                        Gen.LocalFmt();
                        topInt();
                    }
                    else
                    {
                        Address();
                        PLA
                        CMP exType
                        if (NZ) { sameType(); }
                    }
                }
                else
                {
                    Inner();
                }
                // T = the parameter's place: its offset among the arguments
                paramAt();
                LDY #Symbols.eType
                LDA [Symbols.SymPtr], Y
                STA Gen.tType
                LDY #Symbols.eStore
                LDA [Symbols.SymPtr], Y
                CMP #Symbols.stRef
                if (Z) { LDA #Gen.tInt STA Gen.tType }
                CMP #Symbols.stGenRef
                if (Z) { LDA #Gen.tInt STA Gen.tType }
                LDA #Gen.kFrame
                STA Gen.tKind
                LDY #Symbols.eLo
                LDA [Symbols.SymPtr], Y
                SEC
                SBC Gen.FpShift
                STA Gen.tVal0
                LDX #Gen.D
                Gen.Store();
                PLA
                INC A
                TSX
                CMP 0x0101, X
                if (Z) { break; }
                TAX
                LDA Scanner.Tok
                CMP #Scanner.tComma
                if (NZ) { Fail.ErrorArguments(); }
                TXA
            }
            PLA
            LDA Scanner.Tok
            CMP #Scanner.tRParen
            if (NZ) { Fail.ErrorArguments(); }
            Scanner.Next();
        }
        PLA                                 // the arguments' bytes
        STA exTemp
        LDA Gen.FpShift
        SEC
        SBC exTemp
        STA Gen.FpShift
        Symbols.Pop();
        LDA #(tCall % 256)
        LDY #(tCall / 256)
        Gen.Fmt();
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA Gen.dType
        LDX #Gen.kTop
        CMP #Gen.tStr
        if (Z) { LDX #Gen.kSb }             // a string function's
        STX Gen.dKind
    }

    // A var argument of type exType for a parameter of type A: the same, or a type error. A
    // first pas's record (tRec) and its entry in Types' table are the same type; so are two
    // arrays of one size
    sameType()
    {
        PHA
        Types.Kind();
        CMP #Gen.tRec
        if (Z) { LDA #Types.kRec }
        STA exTemp
        LDA exType
        Types.Kind();
        CMP #Gen.tRec
        if (Z) { LDA #Types.kRec }
        CMP exTemp
        if (NZ) { Fail.ErrorType(); }
        CMP #Types.kRec
        if (Z) { PLA return; }              // (a first pas's record and its entry in the table)
        CMP #Types.kArr
        if (Z)
        {
            PLA
            Desig.SizesMatch();
            return;
        }
        PLA
        Fail.ErrorType();
    }

    const byte[] paramNo = { 0 };

    // SymPtr = the parameter being passed: the routine on Symbols' stack (CallRoutine's Push),
    // its number on the 6502 stack under paramAt's return address
    paramAt()
    {
        TSX
        LDA 0x0103, X
        STA paramNo
        Symbols.Top();                      // the routine
        SEC                                 // + 1 + the parameter's number
        ADC paramNo
        if (C) { INX }
        Symbols.At();
    }

    // (expression) after a builtin's name: D
    argument()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (NZ) { Fail.ErrorArguments(); }
        Scanner.Next();
        Inner();
        Fail.ExpectRParen();
    }

    const string tIsBreak   = "PRuntime.IsBreak();|";
    const string tTrunc     = "PReal.Trunc();|";
    const string tConsoleAddr = "PFile.ConsoleTop();|";
    const string tDirFolder = "PHA|PHY|";
    const string tDirEntry  = "PLY|PLA|LDX #%n|PRuntime.DirEntry();|PStr.Lit();|";

    // DirEntry(folder, n): the name of the folder's entry n (a string)
    dirEntry()
    {
        nameArg();                          // the folder
        PHX
        intArg();                           // n
        Fail.ExpectRParen();
        PLA
        STA Gen.FmtNumL
        LDA #(tDirEntry % 256)
        LDY #(tDirEntry / 256)
        LDX #Gen.uStr
        Gen.Call();
        LDA #Gen.kSb
        STA Gen.dKind
        LDA #Gen.tStr
        STA Gen.dType
    }

    // (name: a string's address pushed (tDirFolder); X = 0 for a C string, 1 for a string (its
    // length first)
    nameArg()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (NZ) { Fail.ErrorArguments(); }
        Scanner.Next();
        Inner();
        LDX #Gen.D
        Gen.StrAddr();
        LDA #(tDirFolder % 256)
        LDY #(tDirFolder / 256)
        Gen.Fmt();
        LDX #0                              // a C string
        LDA Gen.dKind
        CMP #Gen.kStr
        if (NZ) { LDX #1 }                  // a string: its length first
    }

    const string tChain     = "PLY|PLA|LDX #%n|PRuntime.Chain();|";

    // Chain(s) (a statement): asks the shell to run the line s when the program returns
    ChainLine()
    {
        nameArg();
        Fail.ExpectRParen();
        STX Gen.FmtNumL
        LDA #(tChain % 256)
        LDY #(tChain / 256)
        LDX #Gen.uPas
        Gen.Call();
    }

    const string tPushTop   = "LDA ZP.TOP0|PHA|LDA ZP.TOP1|PHA|";
    const string tReadAt    = "PLA|STA ZP.IDXH|PLA|STA ZP.IDXL|PLA|STA ZP.ACCH|PLA|STA ZP.ACCL|PLY|PLA|LDX #%n|PRuntime.ReadAt();|";

    // ReadAt(name, block, v, n): the bytes read of n from the file's block (256 bytes each) into
    // the variable v (an integer)
    readAt()
    {
        nameArg();
        PHX
        intArg();                           // block
        pushTop();
        LDA #Scanner.tComma
        Parse.Expect();
        Address();                          // v
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        pushTop();
        intArg();                           // n
        Fail.ExpectRParen();
        PLA
        STA Gen.FmtNumL
        LDA #(tReadAt % 256)
        LDY #(tReadAt / 256)
        LDX #Gen.uPas
        Gen.Call();
        topInt();
    }

    pushTop()
    {
        LDA #(tPushTop % 256)
        LDY #(tPushTop / 256)
        Gen.Fmt();
    }

    // , then an integer into TOP
    intArg()
    {
        LDA #Scanner.tComma
        Parse.Expect();
        Inner();
        LDA Gen.dType
        CMP #Gen.tInt
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
    }

    // ---- sets ------------------------------------------------------------

    const byte[] setVars = { 0 };
    const byte setSense  = 0;             // setVars+setSense: 1 when `in` goes to FmtLabel if it holds

    const string tSetClear  = "PSet.Clear();|";
    const string tSetAdd    = "PSet.Add();|";
    const string tSetRange  = "PSet.AddRange();|";
    const string tSetIn     = "PSet.In();|";
    const string tSetUnion  = "PSet.Union();|";
    const string tSetDiff   = "PSet.Diff();|";
    const string tSetInter  = "PSet.Inter();|";
    const string tSetEqual  = "PSet.Equal();|";
    const string tSetSub    = "PSet.Sub();|";
    const string tSetSup    = "PSet.Sup();|";
    const string tBccL      = "BCC %l|";
    const string tBcsL      = "BCS %l|";
    const string tPushTop2  = "LDA ZP.TOP1|PHA|LDA ZP.TOP0|PHA|";
    const string tPullNext2 = "PLA|STA ZP.NEXT0|PLA|STA ZP.NEXT1|";

    // [a, b..c, ...] (Tok '['): D = the set, in PSet.Sa
    setConstructor()
    {
        LDA #(tSetClear % 256)
        LDY #(tSetClear / 256)
        Gen.SetCall();
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ)
        {
            loop
            {
                Inner();
                LDA Gen.dType
                CMP #Gen.tLong
                if (C) { Fail.ErrorType(); }
                LDX #Gen.D
                LDA #Gen.tInt
                Gen.LoadTop();
                LDA Scanner.Tok
                CMP #Scanner.tDotDot
                if (Z)
                {
                    LDA #(tPushTop2 % 256)
                    LDY #(tPushTop2 / 256)
                    Gen.Fmt();
                    Scanner.Next();
                    Inner();
                    LDX #Gen.D
                    LDA #Gen.tInt
                    Gen.LoadTop();
                    LDA #(tPullNext2 % 256)
                    LDY #(tPullNext2 / 256)
                    Gen.Fmt();
                    LDA #(tSetRange % 256)
                    LDY #(tSetRange / 256)
                }
                else
                {
                    LDA #(tSetAdd % 256)
                    LDY #(tSetAdd / 256)
                }
                Gen.SetCall();
                LDA Scanner.Tok
                CMP #Scanner.tComma
                if (NZ) { break; }
                Scanner.Next();
            }
        }
        LDA #Scanner.tRBrack
        Parse.Expect();
        LDA #Gen.kSet
        STA Gen.dKind
        LDA #Gen.tInt                       // (a set of any type: Desig takes it for any)
        STA Gen.dType
    }

    // D = L op D on two sets: + - *
    setOp()
    {
        LDA Gen.lKind
        CMP #Gen.kStack
        if (NZ) { Fail.ErrorType(); }        // (a set on the left is always waiting there)
        LDA exOp
        CMP #Scanner.tPlus
        if (Z)
        {
            LDA #(tSetUnion % 256)
            LDY #(tSetUnion / 256)
        }
        else
        {
            CMP #Scanner.tMinus
            if (Z)
            {
                LDA #(tSetDiff % 256)
                LDY #(tSetDiff / 256)
            }
            else
            {
                CMP #Scanner.tStar
                if (NZ) { Fail.ErrorType(); }
                LDA #(tSetInter % 256)
                LDY #(tSetInter / 256)
            }
        }
        Gen.SetCall();
        LDA #Gen.kSet
        STA Gen.dKind
    }

    // L in D (a set in Sa): to FmtLabel if it is not in (setVars+0 = 1: if it is)
    setIn()
    {
        LDA Gen.dKind
        CMP #Gen.kSet
        if (NZ) { Fail.ErrorType(); }
        LDA Gen.lType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        LDX #Gen.L
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA #(tSetIn % 256)
        LDY #(tSetIn / 256)
        Gen.SetCall();
        LDA #(tBccL % 256)
        LDY #(tBccL / 256)
        LDX setVars+setSense
        if (NZ)
        {
            LDA #(tBcsL % 256)
            LDY #(tBcsL / 256)
        }
        Gen.Fmt();
    }

    // L relation D on two sets (= <> <= >=): to FmtLabel if it does not hold
    setRelation()
    {
        LDA Gen.lKind
        CMP #Gen.kStack
        if (NZ) { Fail.ErrorType(); }
        LDA exOp
        LDX #0                              // 0: C set if it holds
        CMP #Scanner.tEq
        if (Z)
        {
            LDA #(tSetEqual % 256)
            LDY #(tSetEqual / 256)
        }
        else
        {
            CMP #Scanner.tNe
            if (Z)
            {
                LDX #1                      // C clear if it holds
                LDA #(tSetEqual % 256)
                LDY #(tSetEqual / 256)
            }
            else
            {
                CMP #Scanner.tLe
                if (Z)
                {
                    LDA #(tSetSub % 256)
                    LDY #(tSetSub / 256)
                }
                else
                {
                    CMP #Scanner.tGe
                    if (NZ) { Fail.ErrorType(); }
                    LDA #(tSetSup % 256)
                    LDY #(tSetSup / 256)
                }
            }
        }
        PHX
        Gen.SetCall();
        PLX
        LDA #(tBccL % 256)
        LDY #(tBccL / 256)
        CPX #0
        if (NZ)
        {
            LDA #(tBcsL % 256)
            LDY #(tBcsL / 256)
        }
        Gen.Fmt();
    }

    const string tOdd    = "LDA %b|AND #0x01|STA ZP.TOP0|";
    const string tAbsInt = "PRuntime.AbsInt();|";
    const string tAbsLong = "PRuntime.AbsLong();|";
    const string tAbsReal = "LDA ZP.TOP3|AND #0x7F|STA ZP.TOP3|";
    const string tSqr    = "LDA ZP.TOP%k|STA ZP.NEXT%k|";

    const string tMemRead = "LDA ZP.TOP0|STA ZP.IDYL|LDA ZP.TOP1|STA ZP.IDYH|LDA [ZP.IDYL]|STA ZP.TOP0|STZ ZP.TOP1|";
    const string tMillis  = "PRuntime.Millis();|";
    const string tKeyPressed = "PRuntime.KeyPressed();|";
    const string tParamCount = "PRuntime.ParamCount();|";
    const string tIOResult = "PFile.IOResult();|";
    const string tParamStr = "LDA ZP.TOP0|PRuntime.ParamPtr();|PStr.Lit();|";

    // Mem[address] (Tok is MEM): D = the byte there, an integer
    memRead()
    {
        MemAddress();
        LDA #(tMemRead % 256)
        LDY #(tMemRead / 256)
        Gen.Fmt();
        topInt();
    }

    // Tok is MEM: past [address], the address in TOP
    MemAddress()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (NZ) { Fail.ErrorIndex(); }
        Scanner.Next();
        Inner();
        LDA Scanner.Tok
        CMP #Scanner.tRBrack
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            LDA Gen.dType                   // a constant: its low 16 bits ($C000, a longint, too)
            CMP #Gen.tLong
            if (Z) { LDA #Gen.tInt STA Gen.dType }
        }
        LDA Gen.dType
        CMP #Gen.tInt
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
    }

    // pas.004's (More): the builtin at SymPtr, a statement or a function
    MoreStatement() noopt { JSR Overlay.Call  BIT 0x8004 }
    MoreFunction() noopt  { JSR Overlay.Call  BIT 0x8104 }

    // The functions used seldom (pas.004's: More.Function calls it; A: which, Tok its name): D = its value
    Seldom()
    {
        CMP #Symbols.bMillis
        if (Z)
        {
            Scanner.Next();
            LDA #(tMillis % 256)
            LDY #(tMillis / 256)
            LDX #Gen.uPas
            Gen.Call();
            LDA #Gen.kTop
            STA Gen.dKind
            LDA #Gen.tLong
            STA Gen.dType
            return;
        }
        CMP #Symbols.bIOResult
        if (Z)
        {
            Scanner.Next();
            LDA #(tIOResult % 256)
            LDY #(tIOResult / 256)
            Gen.FileCall();
            topInt();
            return;
        }
        CMP #Symbols.bParamCount
        if (Z)
        {
            Scanner.Next();
            LDA #(tParamCount % 256)
            LDY #(tParamCount / 256)
            LDX #Gen.uPas
            Gen.Call();
            topInt();
            return;
        }
        CMP #Symbols.bParamStr
        if (Z)
        {
            argument();
            LDA Gen.dType
            CMP #Gen.tInt
            if (NZ) { Fail.ErrorType(); }
            LDX #Gen.D
            LDA #Gen.tInt
            Gen.LoadTop();
            LDA #(tParamStr % 256)
            LDY #(tParamStr / 256)
            LDX #Gen.uStr
            Gen.Call();
            LDA #Gen.kSb
            STA Gen.dKind
            LDA #Gen.tStr
            STA Gen.dType
            return;
        }
        CMP #Symbols.bDirEntry
        if (Z) { dirEntry(); return; }
        CMP #Symbols.bReadAt
        if (Z) { readAt(); return; }
        CMP #Symbols.bIsBreak
        if (Z)
        {
            Scanner.Next();
            LDA #(tIsBreak % 256)
            LDY #(tIsBreak / 256)
            LDX #Gen.uPas
            Gen.Call();
            LDA #Gen.kTop
            STA Gen.dKind
            LDA #Gen.tBool
            STA Gen.dType
            return;
        }
        CMP #Symbols.bInput
        if (Z)
        {
            // input^: the console's buffer variable
            Scanner.Next();
            LDA #Scanner.tCaret
            Parse.Expect();
            LDA #(tConsoleAddr % 256)
            LDY #(tConsoleAddr / 256)
            Gen.FileCall();
            LDA #(Desig.tBuffer % 256)
            LDY #(Desig.tBuffer / 256)
            Gen.FileCall();
            topInt();
            LDA #Gen.tChar
            STA Gen.dType
            return;
        }
        CMP #Symbols.bKeyPressed
        if (Z)
        {
            Scanner.Next();
            LDA #(tKeyPressed % 256)
            LDY #(tKeyPressed / 256)
            LDX #Gen.uPas
            Gen.Call();
            LDA #Gen.kTop
            STA Gen.dKind
            LDA #Gen.tBool
            STA Gen.dType
            return;
        }
        Fail.ErrorExpression();
    }

    // a builtin function at SymPtr
    builtin()
    {
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.bMore
        if (C) { MoreFunction(); return; }
        CMP #Symbols.bMem
        if (Z) { memRead(); return; }
        CMP #Symbols.bCopy
        if (Z) { copy(); return; }
        CMP #Symbols.bPos
        if (Z) { pos(); return; }
        CMP #Symbols.bConcat
        if (Z) { concatCall(); return; }
        CMP #Symbols.bEof
        if (Z) { fileFunction(); return; }
        CMP #Symbols.bEoln
        if (Z) { fileFunction(); return; }
        CMP #Symbols.bTrunc
        if (NZ)
        {
            CMP #Symbols.bInput
            if (C) { MoreFunction(); return; }  // (Seldom's)
        }
        PHA
        argument();
        PLA
        LDX Gen.dType
        CPX #Gen.tReal
        if (Z)
        {
            CMP #Symbols.bAbs               // not Chr, Ord (before Abs) nor Odd of a real
            if (C) { EOR #Symbols.bOdd CMP #1 EOR #Symbols.bOdd }
            if (NC) { Fail.ErrorType(); }
        }
        switch (A)
        {
            case Symbols.bLength: { length(); }
            case Symbols.bChr:
            {
                LDA Gen.dKind
                CMP #Gen.kConst
                if (Z) { STZ Gen.dVal1 STZ Gen.dVal2 STZ Gen.dVal3 }
                LDA #Gen.tChar
                STA Gen.dType               // the low byte of an int, where it is
            }
            case Symbols.bOrd:
            {
                LDA Gen.dType
                CMP #Gen.tInt
                if (Z) { return; }
                LDA Gen.dKind
                CMP #Gen.kConst
                if (Z)
                {
                    LDA #Gen.tInt
                    STA Gen.dType
                    return;
                }
                LDX #Gen.D
                LDA #Gen.tInt
                Gen.LoadTop();
            }
            case Symbols.bTrunc:
            {
                LDA Gen.dType
                CMP #Gen.tReal
                if (Z)
                {
                    LDX #Gen.D
                    LDA #Gen.tReal
                    Gen.LoadTop();
                    LDA #(tTrunc % 256)
                    LDY #(tTrunc / 256)
                    LDX #(Gen.uFloat | Gen.uReal)
                    Gen.Call();
                    topInt();
                }
            }
            case Symbols.bOdd:
            {
                LDA Gen.dKind
                CMP #Gen.kFrame
                if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
                STZ Gen.fmtK
                LDA #(tOdd % 256)
                LDY #(tOdd / 256)
                Gen.Fmt();
                LDA #Gen.kTop
                STA Gen.dKind
                LDA #Gen.tBool
                STA Gen.dType
            }
            case Symbols.bAbs:
            {
                LDX #Gen.D
                LDA Gen.dType
                Gen.LoadTop();
                LDA Gen.dType
                CMP #Gen.tReal
                if (Z)
                {
                    LDA #(tAbsReal % 256)
                    LDY #(tAbsReal / 256)
                    Gen.Fmt();
                    return;
                }
                CMP #Gen.tLong
                if (Z)
                {
                    LDA #(tAbsLong % 256)
                    LDY #(tAbsLong / 256)
                }
                else
                {
                    LDA #(tAbsInt % 256)
                    LDY #(tAbsInt / 256)
                }
                LDX #Gen.uPas
                Gen.Call();
            }
            case Symbols.bSqr:
            {
                LDX #Gen.D
                LDA Gen.dType
                Gen.LoadTop();
                LDA Gen.dType
                Gen.Width();
                STA Gen.genWidth
                LDA #(tSqr % 256)
                LDY #(tSqr / 256)
                Gen.bytes();
                LDA #Gen.kNext
                STA Gen.lKind
                LDA Gen.dType
                STA Gen.lType
                LDA #Scanner.tStar
                BinOp();
            }
            case Symbols.bSucc:
            {
                LDA #Scanner.tPlus
                step();
            }

            case Symbols.bPred:
            {
                LDA #Scanner.tMinus
                step();
            }
            default:
            {
                Fail.ErrorExpression();
            }
        }
    }

    const string tFEof  = "PFile.Eof();|STA ZP.TOP0|";
    const string tFEoln = "PFile.Eoln();|STA ZP.TOP0|";

    // Eof[(f)], Eoln[(f)] (A: which; Tok its name): a boolean in TOP
    fileFunction()
    {
        PHA
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            LDA #1
            Parse.fileFirst();
            if (NC) { Fail.ErrorArguments(); }
            Fail.ExpectRParen();
        }
        else
        {
            LDA #(Parse.tFFromCon % 256)
            LDY #(Parse.tFFromCon / 256)
            Gen.FileCall();
        }
        PLA
        CMP #Symbols.bEof
        if (Z)
        {
            LDA #(tFEof % 256)
            LDY #(tFEof / 256)
        }
        else
        {
            LDA #(tFEoln % 256)
            LDY #(tFEoln / 256)
        }
        Gen.FileCall();
        LDA #Gen.kTop
        STA Gen.dKind
        LDA #Gen.tBool
        STA Gen.dType
    }

    const string tLenSb   = "LDA PStr.Sb|STA ZP.TOP0|STZ ZP.TOP1|";
    const string tLenAddr = "STA ZP.IDYL|STY ZP.IDYH|LDA [ZP.IDYL]|STA ZP.TOP0|STZ ZP.TOP1|";

    // D = Length(D): an int
    length()
    {
        LDA Gen.dType
        CMP #Gen.tChar
        if (Z)
        {
            LDA #1
            LDY #0
            LDX #Gen.tInt
            Gen.ConstD();
            return;
        }
        CMP #Gen.tStr
        if (NZ) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z)
        {
            LDA Gen.dVal2                   // a literal's length is known
            LDY #0
            LDX #Gen.tInt
            Gen.ConstD();
            return;
        }
        CMP #Gen.kSb
        if (Z)
        {
            LDA #(tLenSb % 256)
            LDY #(tLenSb / 256)
        }
        else
        {
            LDX #Gen.D
            Gen.StrAddr();
            LDA #(tLenAddr % 256)
            LDY #(tLenAddr / 256)
        }
        LDX #Gen.uStr
        Gen.Call();
        topInt();
    }

    const string tPushTop0 = "LDA ZP.TOP0|PHA|";
    const string tCopy     = "PLA|STA PStr.Count|PLA|STA PStr.Index|PStr.Copy();|";

    // D = Copy(s, index, count): in Sb
    copy()
    {
        Scanner.Next();
        LDA #Scanner.tLParen
        Parse.Expect();
        Inner();                            // s (into Sb only after index and count)
        Gen.PushD();
        LDA #Scanner.tComma
        Parse.Expect();
        intByte();
        LDA #Scanner.tComma
        Parse.Expect();
        intByte();
        Fail.ExpectRParen();
        Gen.PullD();
        LDX #Gen.D
        Gen.StrToSb();
        LDA #(tCopy % 256)
        LDY #(tCopy / 256)
        LDX #Gen.uStr
        Gen.Call();
    }

    // an int expression whose low byte goes on the 6502 stack (in the program)
    intByte()
    {
        Inner();
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA #(tPushTop0 % 256)
        LDY #(tPushTop0 / 256)
        Gen.Fmt();
    }

    const string tPos     = "PStr.Pos();|";
    const string tPosLit  = "PStr.PosLit();|";
    const string tPosChar = "PStr.PosChar();|";

    // D = Pos(sub, s): an int
    pos()
    {
        Scanner.Next();
        LDA #Scanner.tLParen
        Parse.Expect();
        Inner();                            // sub
        LDA Gen.dKind
        CMP #Gen.kSb
        if (Z) { Fail.ErrorUnsupported(); }  // (a worked-out sub: not yet)
        Gen.PushD();
        LDA #Scanner.tComma
        Parse.Expect();
        Inner();                            // s
        Fail.ExpectRParen();
        LDX #Gen.D
        Gen.StrToSb();
        Gen.PullD();
        LDA Gen.dType
        CMP #Gen.tChar
        if (Z)
        {
            LDX #Gen.D
            Gen.CharA();
            LDA #(tPosChar % 256)
            LDY #(tPosChar / 256)
        }
        else
        {
            CMP #Gen.tStr
            if (NZ) { Fail.ErrorType(); }
            LDX #Gen.D
            Gen.StrAddr();
            LDA Gen.dKind
            CMP #Gen.kStr
            if (Z)
            {
                LDA #(tPosLit % 256)
                LDY #(tPosLit / 256)
            }
            else
            {
                LDA #(tPos % 256)
                LDY #(tPos / 256)
            }
        }
        LDX #Gen.uStr
        Gen.Call();
        topInt();
    }

    // D = Concat(a, b, ...): in Sb
    concatCall()
    {
        Scanner.Next();
        LDA #Scanner.tLParen
        Parse.Expect();
        Inner();
        LDX #Gen.D
        Gen.StrToSb();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
            Scanner.Next();
            LDA #lvSimple
            STA exLevel
            nextIsSimple();
            if (C)
            {
                Inner();
                LDX #Gen.D
                Gen.StrAppend();
            }
            else
            {
                LDA #(Gen.tStrPush % 256)
                LDY #(Gen.tStrPush / 256)
                Gen.Fmt();
                Inner();
                LDX #Gen.D
                Gen.StrToSb();
                LDA #(tPopAppend % 256)
                LDY #(tPopAppend / 256)
                Gen.Fmt();
            }
        }
        Fail.ExpectRParen();
        LDA #Gen.kSb
        STA Gen.dKind
        LDA #Gen.tStr
        STA Gen.dType
    }

    // D = D + 1 (A = tPlus) or D - 1 (tMinus), of D's type
    step()
    {
        PHA
        LDA Gen.dType
        PHA
        CMP #Gen.tInt
        if (NZ)
        {
            CMP #Gen.tLong
            if (NZ)
            {
                LDX #Gen.D
                LDA #Gen.tInt
                Gen.LoadTop();
            }
        }
        Gen.DToL();
        LDA #1
        LDY #0
        LDX #Gen.tInt
        Gen.ConstD();
        PLA
        TAX
        PLA
        PHX
        BinOp();
        PLA
        STA Gen.dType
    }

    // D = -D
    negate()
    {
        Gen.DToL();
        LDA #0
        LDY #0
        LDX #Gen.tInt
        Gen.ConstD();
        // L = 0, D = the value: swap
        LDX #5
        loop
        {
            LDA Gen.L, X
            LDY Gen.D, X
            STA Gen.D, X
            STY Gen.L, X
            DEX
            if (MI) { break; }
        }
        LDA Gen.dType
        CMP #Gen.tReal
        if (Z)
        {
            LDA Gen.dKind
            CMP #Gen.kConst
            if (Z)
            {
                LDA Gen.dVal3
                if (NZ) { EOR #0x80 STA Gen.dVal3 }
                return;
            }
            LDX #Gen.D
            LDA #Gen.tReal
            Gen.LoadTop();
            LDA #(tNegReal % 256)
            LDY #(tNegReal / 256)
            Gen.Fmt();
            return;
        }
        LDA #Scanner.tMinus
        BinOp();
    }
    const string tNegReal = "LDA ZP.TOP3|EOR #0x80|STA ZP.TOP3|";

    const string tNotBool = "LDA %b|EOR #0x01|STA ZP.TOP0|";
    const string tNotInt  = "LDA ZP.TOP%k|EOR #0xFF|STA ZP.TOP%k|";

    // D = not D
    notD()
    {
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            LDA Gen.dType
            CMP #Gen.tBool
            if (Z)
            {
                LDA Gen.dVal0
                EOR #1
                STA Gen.dVal0
                return;
            }
            LDX #3
            loop
            {
                LDA Gen.dVal0, X
                EOR #0xFF
                STA Gen.dVal0, X
                DEX
                if (MI) { break; }
            }
            return;
        }
        LDA Gen.dType
        CMP #Gen.tBool
        if (Z)
        {
            LDA Gen.dKind
            CMP #Gen.kFrame
            if (Z) { LDX #Gen.D LDA #Gen.tBool Gen.LoadTop(); }
            STZ Gen.fmtK
            LDA #(tNotBool % 256)
            LDY #(tNotBool / 256)
            Gen.Fmt();
            LDA #Gen.kTop
            STA Gen.dKind
            return;
        }
        LDX #Gen.D
        LDA Gen.dType
        Gen.LoadTop();
        LDA Gen.dType
        Gen.Width();
        STA Gen.genWidth
        LDA #(tNotInt % 256)
        LDY #(tNotInt / 256)
        Gen.bytes();
    }

    // ---- operations -------------------------------------------------

    // A = 1 for int (and char, bool), 2 for long, 3 for real: the wider type's rank
    rank()
    {
        CMP #Gen.tReal
        if (Z) { LDA #3 return; }
        CMP #Gen.tLong
        if (Z) { LDA #2 return; }
        CMP #Gen.tStr
        if (Z) { Fail.ErrorType(); }
        LDA #1
    }

    // exType = the type an operation on L and D works in
    opType()
    {
        LDA Gen.lType
        rank();
        STA exTemp
        LDA Gen.dType
        rank();
        CMP exTemp
        if (NC) { LDA exTemp }
        CMP #3
        if (Z) { LDA #Gen.tReal STA exType return; }
        CMP #2
        if (Z) { LDA #Gen.tLong STA exType return; }
        // a boolean operation if both are booleans (and chars), else int
        LDA #Gen.tInt
        STA exType
        LDA Gen.lType
        Gen.Width();
        CMP #1
        if (NZ) { return; }
        LDA Gen.dType
        Gen.Width();
        CMP #1
        if (NZ) { return; }
        LDA Gen.lType
        STA exType
    }

    const string tClc     = "CLC|";
    const string tSec     = "SEC|";
    const string tAdd     = "LDA %a|ADC %b|STA ZP.TOP%k|";
    const string tSub     = "LDA %a|SBC %b|STA ZP.TOP%k|";
    const string tAnd     = "LDA %a|AND %b|STA ZP.TOP%k|";
    const string tOr      = "LDA %a|ORA %b|STA ZP.TOP%k|";
    const string tXor     = "LDA %a|EOR %b|STA ZP.TOP%k|";
    const string tAddD    = "LDA %a|ADC %b|STA %d|";
    const string tSubD    = "LDA %a|SBC %b|STA %d|";
    const string tAndD    = "LDA %a|AND %b|STA %d|";
    const string tOrD     = "LDA %a|ORA %b|STA %d|";
    const string tXorD    = "LDA %a|EOR %b|STA %d|";
    const byte[] opTemplates = { (tAdd % 256), (tAdd / 256), (tSub % 256), (tSub / 256), (tAnd % 256), (tAnd / 256),
                                 (tOr % 256), (tOr / 256), (tXor % 256), (tXor / 256),
                                 (tAddD % 256), (tAddD / 256), (tSubD % 256), (tSubD / 256), (tAndD % 256), (tAndD / 256),
                                 (tOrD % 256), (tOrD / 256), (tXorD % 256), (tXorD / 256) };
    const string tMul16   = "CMath.Mul16();|";
    const string tDiv16   = "CMath.Div16();|";
    const string tMod16   = "CMath.Mod16();|";
    const string tMul32   = "CMath32.Mul();|";
    const string tDiv32   = "CMath32.Div();|";
    const string tMod32   = "CMath32.Mod();|";
    const string tAddR    = "CFloat.Add();|";
    const string tSubR    = "CFloat.Sub();|";
    const string tMulR    = "CFloat.Mul();|";
    const string tDivR    = "CFloat.Div();|";
    const string tShift32 = "ASL ZP.TOP0|ROL ZP.TOP1|ROL ZP.TOP2|ROL ZP.TOP3|";

    // D = L op D, A = the operator's token
    BinOp()
    {
        STA exOp
        LDA Gen.dKind
        CMP #Gen.kSet
        if (Z) { setOp(); return; }
        LDA exOp
        // + on strings (or on two chars): one string
        CMP #Scanner.tPlus
        if (Z)
        {
            LDX #Gen.L
            Gen.IsString();
            if (C) { concat(); return; }
            LDX #Gen.D
            Gen.IsString();
            if (C) { concat(); return; }
            LDA Gen.lType
            CMP #Gen.tChar
            if (Z)
            {
                LDA Gen.dType
                CMP #Gen.tChar
                if (Z) { concat(); return; }
            }
        }
        LDA Gen.lKind
        CMP #Gen.kStr
        if (Z) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z) { Fail.ErrorType(); }
        opType();
        LDA exOp
        CMP #Scanner.tSlash
        if (Z) { LDA #Gen.tReal STA exType }
        // constants: worked out now
        LDA Gen.lKind
        CMP #Gen.kConst
        if (Z)
        {
            LDA Gen.dKind
            CMP #Gen.kConst
            if (Z)
            {
                LDA exType
                CMP #Gen.tReal
                if (NZ) { fold(); return; }
            }
        }
        LDA exOp
        CMP #Scanner.kShl
        if (Z) { shiftOp(); return; }
        CMP #Scanner.kShr
        if (Z) { shiftOp(); return; }
        LDA exType
        CMP #Gen.tReal
        if (Z) { realOp(); return; }
        CMP #Gen.tLong
        if (Z) { longOp(); return; }
        LDA exOp
        CMP #Scanner.tStar
        if (Z) { mulOp(); return; }
        CMP #Scanner.kDiv
        if (Z)
        {
            LDA #(tDiv16 % 256)
            LDY #(tDiv16 / 256)
            runtimeOp();
            return;
        }
        CMP #Scanner.kMod
        if (Z)
        {
            LDA #(tMod16 % 256)
            LDY #(tMod16 / 256)
            runtimeOp();
            return;
        }
        normalise();
        inlineOp();
    }

    // the runtime does it: L into NEXT, D into TOP, then the call A, Y (CMath, CMath32 for a long)
    runtimeOp()
    {
        PHA
        PHY
        LDA exType
        Gen.Arrange();
        LDX #Gen.uMath
        LDA exType
        CMP #Gen.tLong
        if (Z) { LDX #Gen.uMath32 }
        PLY
        PLA
        Gen.Call();
        resultTop();
    }

    // D = kTop of exType
    resultTop()
    {
        LDA #Gen.kTop
        STA Gen.dKind
        LDA exType
        STA Gen.dType
    }

    const string tPopAppend = "PStr.PopAppend();|";
    const string tAppendSb2 = "PStr.AppendSb2();|";

    // Z set if L is a string that waits in Sb2. A char that waits is on the 6502 stack: D goes
    // to Sb, and L comes off after it
    leftWaits()
    {
        LDA Gen.lKind
        CMP #Gen.kStack
        if (NZ) { return; }
        LDA Gen.lType
        CMP #Gen.tChar
        if (NZ) { LDA #0 return; }
        LDX #Gen.D
        Gen.StrToSb();
        LDA #1
    }

    // D = L + D, strings (or chars): in Sb
    concat()
    {
        leftWaits();
        if (Z)
        {
            // the left in Sb2, the right into Sb: Sb2 + Sb
            LDX #Gen.D
            Gen.StrToSb();
            LDA #(tPopAppend % 256)
            LDY #(tPopAppend / 256)
            LDX #Gen.uStr
            Gen.Call();
            return;
        }
        LDA Gen.dKind
        CMP #Gen.kSb
        if (Z)
        {
            // the right in Sb (the left a variable or a literal): it waits in Sb2
            LDX #Gen.D
            Gen.Push();
            LDX #Gen.L
            Gen.StrToSb();
            LDA #(tAppendSb2 % 256)
            LDY #(tAppendSb2 / 256)
            LDX #Gen.uStr
            Gen.Call();
            LDA #Gen.kSb
            STA Gen.dKind
            LDA #Gen.tStr
            STA Gen.dType
            return;
        }
        LDX #Gen.L
        Gen.StrToSb();
        LDX #Gen.D
        Gen.StrAppend();
        LDA #Gen.kSb
        STA Gen.dKind
        LDA #Gen.tStr
        STA Gen.dType
    }

    // L and D made operands an inline operation can name (a frame or stacked operand is loaded)
    normalise()
    {
        LDA Gen.lKind
        CMP #Gen.kStack
        if (Z)
        {
            LDX #Gen.L
            LDA Gen.lType
            Gen.LoadNext();
        }
        LDA Gen.lKind
        CMP #Gen.kFrame
        if (Z)
        {
            LDX #Gen.L
            LDA Gen.lType
            LDY Gen.dKind
            CPY #Gen.kTop
            if (Z) { Gen.LoadNext(); }
            else   { Gen.LoadTop(); }
        }
        LDA Gen.dKind
        CMP #Gen.kFrame
        if (Z)
        {
            LDA Gen.lKind
            CMP #Gen.kTop
            if (Z)
            {
                LDX #Gen.L
                LDA Gen.lType
                Gen.LoadNext();
            }
            LDX #Gen.D
            LDA Gen.dType
            Gen.LoadTop();
        }
    }

    // + - and or xor, a byte at a time into TOP (exType's width); the last operation of an
    // assignment to a zero page variable of its type straight into the variable
    inlineOp()
    {
        STZ exTemp                          // 0: into TOP; 1: into the variable
        LDA Parse.DirType
        CMP exType
        if (Z)
        {
            Parse.endsStatement();
            if (C)
            {
                INC exTemp
                LDA #Gen.kVar
                STA Gen.tKind
                LDA Parse.DirType
                STA Gen.tType
                LDA Parse.DirAddr
                STA Gen.tVal0
                STZ Gen.tVal1
            }
        }
        LDA exType
        Gen.Width();
        STA Gen.genWidth
        LDX #0                              // the operation: 0 + 1 - 2 and 3 or 4 xor
        LDA exOp
        CMP #Scanner.tPlus
        if (Z)
        {
            LDA #(tClc % 256)
            LDY #(tClc / 256)
            Gen.Fmt();
            LDX #0
        }
        else
        {
            CMP #Scanner.tMinus
            if (Z)
            {
                LDA #(tSec % 256)
                LDY #(tSec / 256)
                Gen.Fmt();
                LDX #1
            }
            else
            {
                LDX #2
                CMP #Scanner.kAnd
                if (NZ)
                {
                    LDX #3
                    CMP #Scanner.kOr
                    if (NZ)
                    {
                        LDX #4
                        CMP #Scanner.kXor
                        if (NZ) { Fail.ErrorType(); }
                    }
                }
            }
        }
        // its template: into TOP, or into the variable
        TXA
        LDX exTemp
        if (NZ) { CLC ADC #5 }
        ASL A
        TAX
        LDA opTemplates, X
        LDY opTemplates+1, X
        Gen.bytes();
        resultTop();
        LDA exTemp
        if (NZ)
        {
            LDA #Gen.kVar
            STA Gen.dKind
            LDA Parse.DirAddr
            STA Gen.dVal0
            STZ Gen.dVal1
        }
    }

    // int *: by a power of two (2 to 32768), shifts; else CMath.Mul16
    mulOp()
    {
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            LDX #Gen.D
            power();
            if (C)
            {
                STA exCount
                LDX #Gen.L
                shiftBy();
                return;
            }
        }
        LDA Gen.lKind
        CMP #Gen.kConst
        if (Z)
        {
            LDX #Gen.L
            power();
            if (C)
            {
                STA exCount
                LDX #Gen.D
                shiftBy();
                return;
            }
        }
        LDA #(tMul16 % 256)
        LDY #(tMul16 / 256)
        runtimeOp();
    }

    // the operand at X into TOP (exType) and shifted exCount times: right for shr, else left
    // (an integer's 8 at once, a byte moved)
    shiftBy()
    {
        LDA exType
        Gen.LoadTop();
        LDA exType
        CMP #Gen.tLong
        if (NZ)
        {
            LDA exCount
            CMP #8
            if (C)
            {
                SBC #8
                STA exCount
                LDA #(tShlByte % 256)
                LDY #(tShlByte / 256)
                LDX exOp
                CPX #Scanner.kShr
                if (Z)
                {
                    LDA #(tShrByte % 256)
                    LDY #(tShrByte / 256)
                }
                Gen.Fmt();
            }
        }
        loop
        {
            LDA exCount
            if (Z) { break; }
            DEC exCount
            LDA exType
            CMP #Gen.tLong
            if (Z)
            {
                LDA #(tShift32 % 256)
                LDY #(tShift32 / 256)
            }
            else
            {
                LDA #(tShiftTop % 256)
                LDY #(tShiftTop / 256)
                LDX exOp
                CPX #Scanner.kShr
                if (Z)
                {
                    LDA #(tShrTop % 256)
                    LDY #(tShrTop / 256)
                }
            }
            Gen.Fmt();
        }
        resultTop();
    }

    const string tShrTop  = "LSR ZP.TOP1|ROR ZP.TOP0|";
    const string tShlByte = "LDA ZP.TOP0|STA ZP.TOP1|STZ ZP.TOP0|";
    const string tShrByte = "LDA ZP.TOP1|STA ZP.TOP0|STZ ZP.TOP1|";
    const string tShlZero = "STZ ZP.TOP0|STZ ZP.TOP1|";
    const string tShl     = "PRuntime.Shl();|";
    const string tShr     = "PRuntime.Shr();|";

    // integer shl and shr (shr fills with 0s): by a constant inline, else PRuntime
    shiftOp()
    {
        LDA exType
        CMP #Gen.tReal
        if (Z) { Fail.ErrorType(); }
        CMP #Gen.tLong
        if (Z) { Fail.ErrorType(); }
        LDA #Gen.tInt
        STA exType
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ)
        {
            LDA #Gen.tInt
            Gen.Arrange();
            LDA #(tShl % 256)
            LDY #(tShl / 256)
            LDX exOp
            CPX #Scanner.kShl
            if (NZ)
            {
                LDA #(tShr % 256)
                LDY #(tShr / 256)
            }
            LDX #Gen.uPas
            Gen.Call();
            resultTop();
            return;
        }
        LDA Gen.dVal0
        STA exCount
        LDA Gen.dVal1
        ORA Gen.dVal2
        ORA Gen.dVal3
        if (NZ) { LDA #16 STA exCount }
        LDX #Gen.L
        LDA exCount
        CMP #16
        if (NC) { shiftBy(); return; }
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA #(tShlZero % 256)
        LDY #(tShlZero / 256)
        Gen.Fmt();
        resultTop();
    }

    // The constant at X: C set and A = n if it is 2^n (n = 1 to 15)
    power()
    {
        LDA 4, X
        ORA 5, X
        if (NZ) { CLC return; }
        LDY #0
        LDA 2, X
        if (Z)
        {
            LDY #8
            LDA 3, X
            if (Z) { CLC return; }          // 0
        }
        else
        {
            PHA
            LDA 3, X
            if (NZ) { PLA CLC return; }
            PLA
        }
        loop
        {
            LSR A
            if (C) { break; }
            INY
        }
        CMP #0
        if (NZ) { CLC return; }             // more bits than one
        TYA
        if (Z) { CLC return; }              // * 1: no shift (the runtime is fine)
        SEC
    }

    // a long operation: L in NEXT, D in TOP
    longOp()
    {
        LDA exOp
        CMP #Scanner.tStar
        if (Z)
        {
            LDA Gen.dKind
            CMP #Gen.kConst
            if (Z)
            {
                LDX #Gen.D
                power();
                if (C)
                {
                    STA exCount
                    LDX #Gen.L
                    shiftBy();
                    return;
                }
            }
            LDA #(tMul32 % 256)
            LDY #(tMul32 / 256)
            runtimeOp();
            return;
        }
        CMP #Scanner.kDiv
        if (Z)
        {
            LDA #(tDiv32 % 256)
            LDY #(tDiv32 / 256)
            runtimeOp();
            return;
        }
        CMP #Scanner.kMod
        if (Z)
        {
            LDA #(tMod32 % 256)
            LDY #(tMod32 / 256)
            runtimeOp();
            return;
        }
        LDA #Gen.tLong
        Gen.Arrange();
        inlineOp();
    }

    // a real operation: CFloat (TOP = NEXT op TOP)
    realOp()
    {
        LDA exOp
        CMP #Scanner.tPlus
        if (Z)
        {
            LDA #(tAddR % 256)
            LDY #(tAddR / 256)
        }
        else
        {
            CMP #Scanner.tMinus
            if (Z)
            {
                LDA #(tSubR % 256)
                LDY #(tSubR / 256)
            }
            else
            {
                CMP #Scanner.tStar
                if (Z)
                {
                    LDA #(tMulR % 256)
                    LDY #(tMulR / 256)
                }
                else
                {
                    CMP #Scanner.tSlash
                    if (NZ) { Fail.ErrorType(); }
                    LDA #(tDivR % 256)
                    LDY #(tDivR / 256)
                }
            }
        }
        PHA
        PHY
        LDA #Gen.tReal
        Gen.Arrange();
        PLY
        PLA
        LDX #Gen.uFloat
        Gen.Call();
        resultTop();
    }

    // L op D on two constants, worked out now (Long: NEXT = NEXT op TOP)
    fold()
    {
        LDX #3
        loop
        {
            LDA Gen.lVal0, X
            STA ZP.NEXT0, X
            LDA Gen.dVal0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        LDA exOp
        switch (A)
        {
            case Scanner.tPlus:  { Long.Add(); }
            case Scanner.tMinus: { Long.Sub(); }
            case Scanner.tStar:  { Long.Mul(); }
            case Scanner.kDiv:   { Long.Div(); if (NC) { Fail.ErrorDivZero(); } }
            case Scanner.kMod:   { Long.Mod(); if (NC) { Fail.ErrorDivZero(); } }
            case Scanner.kAnd:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    AND ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case Scanner.kOr:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    ORA ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case Scanner.kXor:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    EOR ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case Scanner.kShl:
            {
                LDX ZP.TOP0
                loop
                {
                    CPX #0
                    if (Z) { break; }
                    ASL ZP.NEXT0
                    ROL ZP.NEXT1
                    ROL ZP.NEXT2
                    ROL ZP.NEXT3
                    DEX
                }
            }
            case Scanner.kShr:
            {
                LDA exType
                CMP #Gen.tLong
                if (NZ) { STZ ZP.NEXT2 STZ ZP.NEXT3 }   // an integer's 16 bits
                LDX ZP.TOP0
                loop
                {
                    CPX #0
                    if (Z) { break; }
                    LSR ZP.NEXT3
                    ROR ZP.NEXT2
                    ROR ZP.NEXT1
                    ROR ZP.NEXT0
                    DEX
                }
            }
            default: { Fail.ErrorType(); }
        }
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA Gen.dVal0, X
            DEX
            if (MI) { break; }
        }
        LDA exType
        STA Gen.dType
        CMP #Gen.tInt
        if (Z)
        {
            // an int wraps: 16 bits, sign extended
            LDA #0
            LDY Gen.dVal1
            if (MI) { LDA #0xFF }
            STA Gen.dVal2
            STA Gen.dVal3
        }
    }

    // ---- comparisons and conditions -----------------------------

    const string tCmpEq   = "LDA %a|CMP %b|BNE %l|";
    const string tCmpNe   = "LDA %a|CMP %b|BNE %l|";
    const string tCmpNeEnd = "LDA %a|CMP %b|BEQ %l|";
    const string tCmpLo   = "LDA %a|CMP %b|";
    const string tCmpHi   = "LDA %a|SBC %b|";
    const string tSigned  = "BVC +2|EOR #0x80|";
    const string tBpl     = "BPL %l|";
    const string tBmi     = "BMI %l|";
    const string tBcs     = "BCS %l|";
    const string tBcc     = "BCC %l|";
    const string tFloatEq = "Float.EQ();|BCC %l|";
    const string tFloatNe = "Float.NE();|BCC %l|";
    const string tFloatLt = "Float.LT();|BCC %l|";
    const string tFloatLe = "Float.LE();|BCC %l|";
    const string tFloatGt = "Float.GT();|BCC %l|";
    const string tFloatGe = "Float.GE();|BCC %l|";
    const byte[] floatCmps = { (tFloatEq % 256), (tFloatEq / 256), (tFloatNe % 256), (tFloatNe / 256),
                               (tFloatLt % 256), (tFloatLt / 256), (tFloatLe % 256), (tFloatLe / 256),
                               (tFloatGt % 256), (tFloatGt / 256), (tFloatGe % 256), (tFloatGe / 256) };

    // L relation D (A = the relation's token): goes to FmtLabel if it does not hold
    Compare()
    {
        STA exOp
        CMP #Scanner.kIn
        if (Z) { STZ setVars+setSense setIn(); return; }
        LDA Desig.ArrSize
        if (NZ) { arrCompare(); return; }
        LDA Gen.dKind
        CMP #Gen.kSet
        if (Z) { setRelation(); return; }
        LDX #Gen.L
        Gen.IsString();
        if (C) { strCompare(); return; }
        LDX #Gen.D
        Gen.IsString();
        if (C) { strCompare(); return; }
        LDA Gen.lKind
        CMP #Gen.kStr
        if (Z) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z) { Fail.ErrorType(); }
        Gen.PushLabel();
        opType();
        LDA exType
        CMP #Gen.tReal
        if (Z)
        {
            LDA #Gen.tReal
            Gen.Arrange();
            Gen.PullLabel();
            LDA exOp
            SEC
            SBC #Scanner.tEq
            ASL A
            TAX
            LDA floatCmps+1, X
            TAY
            LDA floatCmps, X
            LDX #Gen.uFloat
            Gen.Call();
            return;
        }
        CMP #Gen.tLong
        if (Z)
        {
            LDA #Gen.tLong
            Gen.Arrange();
        }
        else
        {
            normalise();
        }
        Gen.PullLabel();
        LDA exType
        Gen.Width();
        STA Gen.genWidth
        // > and <= are < and >= the other way round
        LDA exOp
        CMP #Scanner.tGt
        if (Z) { swapLD(); LDA #Scanner.tLt STA exOp }
        CMP #Scanner.tLe
        if (Z) { swapLD(); LDA #Scanner.tGe STA exOp }
        LDA exOp
        CMP #Scanner.tEq
        if (Z)
        {
            LDA #(tCmpEq % 256)
            LDY #(tCmpEq / 256)
            Gen.bytes();
            return;
        }
        CMP #Scanner.tNe
        if (Z) { notEqual(); return; }
        // < or >=
        STZ Gen.fmtK
        LDA #(tCmpLo % 256)
        LDY #(tCmpLo / 256)
        Gen.Fmt();
        LDA Gen.genWidth
        CMP #1
        if (Z)
        {
            LDA exType
            CMP #Gen.tInt
            if (NZ)
            {
                // unsigned bytes: C clear if L < D
                LDA exOp
                CMP #Scanner.tLt
                if (Z)
                {
                    LDA #(tBcs % 256)
                    LDY #(tBcs / 256)
                }
                else
                {
                    LDA #(tBcc % 256)
                    LDY #(tBcc / 256)
                }
                Gen.Fmt();
                return;
            }
        }
        loop
        {
            INC Gen.fmtK
            LDA Gen.fmtK
            CMP Gen.genWidth
            if (Z) { break; }
            LDA #(tCmpHi % 256)
            LDY #(tCmpHi / 256)
            Gen.Fmt();
        }
        LDA #(tSigned % 256)
        LDY #(tSigned / 256)
        Gen.Fmt();
        LDA exOp
        CMP #Scanner.tLt
        if (Z)
        {
            LDA #(tBpl % 256)
            LDY #(tBpl / 256)
        }
        else
        {
            LDA #(tBmi % 256)
            LDY #(tBmi / 256)
        }
        Gen.Fmt();
    }

    const string tCmpSb2   = "PStr.CompareSb2();|";
    const string tCmpLit   = "PStr.CompareLit();|";
    const string tCmpVar   = "PStr.Compare();|";
    const string tBne      = "BNE %l|";
    const string tBeq      = "BEQ %l|";
    const byte[] strBranches = { (tBne % 256), (tBne / 256), (tBeq % 256), (tBeq / 256),
                                 (tBcs % 256), (tBcs / 256), 0, 0, 0, 0, (tBcc % 256), (tBcc / 256) };

    // L relation D on strings (exOp): goes to FmtLabel if it does not hold. A char constant
    // on either side is a string of one character.
    strCompare()
    {
        LDX #Gen.L
        charString();
        LDX #Gen.D
        charString();
        Gen.PushLabel();
        leftWaits();
        if (Z)
        {
            // the left in Sb2, the right into Sb
            LDX #Gen.D
            Gen.StrToSb();
            LDA #(tCmpSb2 % 256)
            LDY #(tCmpSb2 / 256)
        }
        else
        {
            LDA Gen.dKind
            CMP #Gen.kSb
            if (Z)
            {
                // the right in Sb: it waits in Sb2, the left into Sb
                LDX #Gen.D
                Gen.Push();
                LDX #Gen.L
                Gen.StrToSb();
                LDA #(tCmpSb2 % 256)
                LDY #(tCmpSb2 / 256)
                LDX #Gen.uStr
                Gen.Call();
                // Sb2 against Sb is the right against the left: the relation turns round
                LDA exOp
                SEC
                SBC #Scanner.tEq
                TAX
                LDA turned, X
                STA exOp
                Gen.PullLabel();
                strBranch();
                return;
            }
            LDX #Gen.L
            Gen.StrToSb();
            LDA Gen.dType
            CMP #Gen.tStr
            if (NZ) { Fail.ErrorType(); }
            LDX #Gen.D
            Gen.StrAddr();
            LDA Gen.dKind
            CMP #Gen.kStr
            if (Z)
            {
                LDA #(tCmpLit % 256)
                LDY #(tCmpLit / 256)
            }
            else
            {
                LDA #(tCmpVar % 256)
                LDY #(tCmpVar / 256)
            }
        }
        LDX #Gen.uStr
        Gen.Call();
        Gen.PullLabel();
        strBranch();
    }
    const string tTopIdy  = "LDA ZP.TOP0|STA ZP.IDYL|LDA ZP.TOP1|STA ZP.IDYH|";
    const string tTopIdx  = "LDA ZP.TOP0|STA ZP.IDXL|LDA ZP.TOP1|STA ZP.IDXH|";
    const string tPullIdy2 = "PLA|STA ZP.IDYL|PLA|STA ZP.IDYH|";
    const string tAYIdx   = "STA ZP.IDXL|STY ZP.IDXH|";
    const string tCmpN    = "LDA #%n|PRuntime.CompareN();|";

    // L relation D on two arrays of char (their addresses, Desig.ArrSize bytes), or one and a
    // string of its length: to FmtLabel if it does not hold
    arrCompare()
    {
        Gen.PushLabel();
        LDA Gen.lKind
        CMP #Gen.kStack
        if (Z)
        {
            LDA #(tPullIdy2 % 256)
            LDY #(tPullIdy2 / 256)
            Gen.Fmt();
        }
        else
        {
            LDX #Gen.L
            LDA #Gen.tInt
            Gen.LoadTop();
            LDA #(tTopIdy % 256)
            LDY #(tTopIdy / 256)
            Gen.Fmt();
        }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z)
        {
            LDA Gen.dVal2
            CMP Desig.ArrSize
            if (NZ) { Fail.ErrorType(); }
            LDX #Gen.D
            Gen.StrAddr();
            LDA #(tAYIdx % 256)
            LDY #(tAYIdx / 256)
            Gen.Fmt();
        }
        else
        {
            LDX #Gen.D
            LDA #Gen.tInt
            Gen.LoadTop();
            LDA #(tTopIdx % 256)
            LDY #(tTopIdx / 256)
            Gen.Fmt();
        }
        LDA Desig.ArrSize
        STA Gen.FmtNumL
        STZ Desig.ArrSize
        LDA #(tCmpN % 256)
        LDY #(tCmpN / 256)
        LDX #Gen.uPas
        Gen.Call();
        Gen.PullLabel();
        strBranch();
    }

    // a relation the other way round: = <> < <= > >= become = <> > >= < <=
    const byte[] turned = { Scanner.tEq, Scanner.tNe, Scanner.tGt, Scanner.tGe, Scanner.tLt, Scanner.tLe };

    // the branches to FmtLabel when the relation exOp does not hold, after a compare (Z equal,
    // C the left after or equal)
    strBranch()
    {
        LDA exOp
        CMP #Scanner.tGt
        if (Z)
        {
            // false if before (C clear) or equal (Z)
            LDA #(tBcc % 256)
            LDY #(tBcc / 256)
            Gen.Fmt();
            LDA #(tBeq % 256)
            LDY #(tBeq / 256)
            Gen.Fmt();
            return;
        }
        CMP #Scanner.tLe
        if (Z)
        {
            // false if after: C set and not equal
            Gen.PushLabel();                // F
            Gen.NewLabel();                 // N: equal
            LDA #(tBeq % 256)
            LDY #(tBeq / 256)
            Gen.Fmt();
            LDA Gen.FmtLabelL
            STA exTemp
            LDA Gen.FmtLabelH
            STA exDepth
            Gen.PullLabel();
            LDA #(tBcs % 256)
            LDY #(tBcs / 256)
            Gen.Fmt();
            LDA exTemp
            STA Gen.FmtLabelL
            LDA exDepth
            STA Gen.FmtLabelH
            Gen.PlaceLabel();
            return;
        }
        SEC
        SBC #Scanner.tEq
        ASL A
        TAX
        LDA strBranches+1, X
        TAY
        LDA strBranches, X
        Gen.Fmt();
    }

    // the char constant at X (L or D) becomes a string literal of one character
    charString()
    {
        LDA 1, X
        CMP #Gen.tChar
        if (NZ) { return; }
        LDA 0, X
        CMP #Gen.kConst
        if (NZ)
        {
            // any other char: the right one goes to Sb (the left out of its way), the left one
            // when it is its turn
            CPX #Gen.D
            if (NZ) { return; }
            LDA Gen.lKind
            CMP #Gen.kSb
            if (Z) { LDX #Gen.L Gen.Push(); }
            LDX #Gen.D
            Gen.StrToSb();
            return;
        }
        STX exTemp
        LDA 2, X
        STA Fail.StrBuf
        LDA #1
        STA Scanner.StrLen
        LDX #5                              // D waits in T
        loop
        {
            LDA Gen.D, X
            STA Gen.T, X
            DEX
            if (MI) { break; }
        }
        Gen.AddString();                    // D: the literal
        LDX exTemp
        CPX #Gen.D
        if (Z) { return; }
        LDY #0                              // the operand (L) gets it, and D comes back
        loop
        {
            LDA Gen.D, Y
            STA 0, X
            LDA Gen.T, Y
            STA Gen.D, Y
            INX
            INY
            CPY #6
            if (Z) { break; }
        }
    }

    // <>: false (to FmtLabel) only if every byte is the same
    notEqual()
    {
        Gen.PushLabel();                    // F
        Gen.NewLabel();                     // T: they differ
        STZ Gen.fmtK
        loop
        {
            LDA Gen.fmtK
            INC A
            CMP Gen.genWidth
            if (Z) { break; }
            LDA #(tCmpNe % 256)
            LDY #(tCmpNe / 256)
            Gen.Fmt();
            INC Gen.fmtK
        }
        LDA Gen.FmtLabelL
        STA exTemp
        LDA Gen.FmtLabelH
        STA exDepth
        Gen.PullLabel();
        LDA #(tCmpNeEnd % 256)
        LDY #(tCmpNeEnd / 256)
        Gen.Fmt();
        LDA exTemp
        STA Gen.FmtLabelL
        LDA exDepth
        STA Gen.FmtLabelH
        LDA Gen.genWidth
        CMP #1
        if (NZ) { Gen.PlaceLabel(); }
    }

    // swaps L and D
    swapLD()
    {
        LDX #5
        loop
        {
            LDA Gen.L, X
            LDY Gen.D, X
            STA Gen.D, X
            STY Gen.L, X
            DEX
            if (MI) { break; }
        }
    }

    // the relation that holds when relation A does not
    const byte[] inverse = { Scanner.tNe, Scanner.tEq, Scanner.tGe, Scanner.tGt, Scanner.tLe, Scanner.tLt };

    // The condition that comes: goes to FmtLabel if it is false
    Cond()
    {
        hasOr();
        if (NC) { condAnd(); return; }
        // terms joined by or: one that holds goes to T, past the rest
        Gen.PushLabel();                    // F
        Gen.NewLabel();                     // T
        Gen.PushLabel();
        loop
        {
            hasOr();
            if (NC) { break; }
            Gen.NewLabel();                 // N: this term does not hold, try the next
            Gen.PushLabel();
            condAnd();
            Gen.PullLabel();                // N
            LDA Gen.FmtLabelL
            STA exTemp
            LDA Gen.FmtLabelH
            STA exDepth
            Gen.PullLabel();                // T
            Gen.Jump();
            Gen.PushLabel();
            LDA exTemp
            STA Gen.FmtLabelL
            LDA exDepth
            STA Gen.FmtLabelH
            Gen.PlaceLabel();               // N:
            LDA Scanner.Tok
            CMP #Scanner.kOr
            if (NZ) { Fail.ErrorExpected(); }
            Scanner.Next();
        }
        Gen.PullLabel();                    // T
        LDA Gen.FmtLabelL
        STA exTemp
        LDA Gen.FmtLabelH
        STA exDepth
        Gen.PullLabel();                    // F
        LDX Gen.FmtLabelL
        LDY Gen.FmtLabelH
        LDA exTemp
        STA Gen.FmtLabelL
        LDA exDepth
        STA Gen.FmtLabelH
        Gen.PushLabel();                    // T, under the last term
        STX Gen.FmtLabelL
        STY Gen.FmtLabelH
        condAnd();                          // the last term: false goes to F
        Gen.PullLabel();
        Gen.PlaceLabel();                   // T:
    }

    // C set if an `or` comes, outside brackets, before the condition ends
    hasOr()
    {
        Scanner.Mark();
        STZ exDepth
        loop
        {
            LDA Scanner.Tok
            switch (A)
            {
                case Scanner.tLParen:
                case Scanner.tLBrack:
                {
                    INC exDepth
                }
                case Scanner.tRParen:
                case Scanner.tRBrack:
                {
                    LDA exDepth
                    if (Z) { CLC break; }
                    DEC exDepth
                }
                case Scanner.kOr:
                {
                    LDA exDepth
                    if (Z) { SEC break; }
                }
                case Scanner.tEof:
                {
                    CLC
                    break;
                }
                case Scanner.kThen:
                case Scanner.kDo:
                case Scanner.tSemi:
                case Scanner.kEnd:
                case Scanner.kElse:
                case Scanner.kUntil:
                case Scanner.kOf:
                case Scanner.kTo:
                case Scanner.kDownto:
                case Scanner.tComma:
                case Scanner.tColon:
                case Scanner.tDot:
                {
                    LDA exDepth
                    if (Z) { CLC break; }
                }
            }
            Scanner.Next();
        }
        PHP
        Scanner.Back();
        PLP
    }

    // factor {and factor}: each false one goes to FmtLabel
    condAnd()
    {
        Gen.PushLabel();
        loop
        {
            Gen.PullLabel();
            Gen.PushLabel();
            LDA #0
            condFactor();
            LDA Scanner.Tok
            CMP #Scanner.kAnd
            if (NZ) { break; }
            Scanner.Next();
        }
        Gen.PullLabel();
    }

    // A condition's factor: goes to FmtLabel if it is false (A = 0) or true (A = 1)
    condFactor()
    {
        PHA
        LDA Scanner.Tok
        CMP #Scanner.kNot
        if (Z)
        {
            Scanner.Next();
            PLA
            EOR #1
            condFactor();
            return;
        }
        CMP #Scanner.tLParen
        if (Z)
        {
            parenIsCond();
            if (C)
            {
                Scanner.Next();
                PLA
                if (Z)
                {
                    Cond();
                    Fail.ExpectRParen();
                    return;
                }
                // not (...): the inside's false goes past the jump to FmtLabel
                Gen.PushLabel();            // F
                Gen.NewLabel();             // N
                Gen.PushLabel();
                Cond();
                Fail.ExpectRParen();
                Gen.PullLabel();
                LDA Gen.FmtLabelL
                STA exTemp
                LDA Gen.FmtLabelH
                STA exDepth
                Gen.PullLabel();
                Gen.Jump();
                LDA exTemp
                STA Gen.FmtLabelL
                LDA exDepth
                STA Gen.FmtLabelH
                Gen.PlaceLabel();
                return;
            }
        }
        PLA
        leaf();
    }

    // Tok is '(': C set if what it opens is a condition, not a value that a relation or an
    // operator follows ((a + b) < c)
    parenIsCond()
    {
        Scanner.Mark();
        STZ exDepth
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tEof
            if (Z) { break; }
            CMP #Scanner.tLParen
            if (Z) { INC exDepth }
            CMP #Scanner.tRParen
            if (Z)
            {
                DEC exDepth
                if (Z) { break; }
            }
            Scanner.Next();
        }
        Scanner.Next();
        LDA #1
        STA exTemp                          // a condition, unless ...
        isRelation();
        if (C) { STZ exTemp }
        LDA Scanner.Tok
        CMP #Scanner.tPlus
        if (Z) { STZ exTemp }
        CMP #Scanner.tMinus
        if (Z) { STZ exTemp }
        CMP #Scanner.tStar
        if (Z) { STZ exTemp }
        CMP #Scanner.tSlash
        if (Z) { STZ exTemp }
        CMP #Scanner.kDiv
        if (Z) { STZ exTemp }
        CMP #Scanner.kMod
        if (Z) { STZ exTemp }
        Scanner.Back();
        LDA exTemp
        CMP #1
    }

    const string tTestFalse = "LDA %b|BEQ %l|";
    const string tTestTrue  = "LDA %b|BNE %l|";

    // a relation or a boolean value: goes to FmtLabel if it is false (A = 0) or true (A = 1)
    leaf()
    {
        PHA                                 // the sense
        Gen.PushLabel();
        LDA StopAndOr
        PHA
        LDA #1
        STA StopAndOr
        Simple();
        isRelation();
        if (C)
        {
            LDA Scanner.Tok
            PHA
            LDA #lvSimple
            binaryRight();
            PLA
            STA exOp
            PLA
            STA StopAndOr
            Gen.PullLabel();
            PLA
            LDX exOp
            CPX #Scanner.kIn
            if (Z)
            {
                STA setVars+setSense        // 1: to FmtLabel if it is in
                setIn();
                return;
            }
            CMP #0
            if (NZ)
            {
                LDA exOp
                SEC
                SBC #Scanner.tEq
                TAX
                LDA inverse, X
                STA exOp
            }
            LDA exOp
            Compare();
            return;
        }
        PLA
        STA StopAndOr
        Gen.PullLabel();
        PLA
        STA exTemp                          // the sense
        LDA Gen.dType
        CMP #Gen.tBool
        if (NZ) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            // a constant: always or never
            LDA Gen.dVal0
            if (NZ) { LDA #1 }
            CMP exTemp
            if (NZ) { return; }
            Gen.Jump();
            return;
        }
        CMP #Gen.kFrame
        if (Z) { LDX #Gen.D LDA #Gen.tBool Gen.LoadTop(); }
        LDA Gen.dKind
        CMP #Gen.kStack
        if (Z) { LDX #Gen.D LDA #Gen.tBool Gen.LoadTop(); }
        STZ Gen.fmtK
        LDA exTemp
        if (Z)
        {
            LDA #(tTestFalse % 256)
            LDY #(tTestFalse / 256)
        }
        else
        {
            LDA #(tTestTrue % 256)
            LDY #(tTestTrue / 256)
        }
        Gen.Fmt();
    }
}

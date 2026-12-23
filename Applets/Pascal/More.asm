unit More
{
    // Turbo Pascal 3's other builtins (Applets/Pascal/Docs/Pas.md), in pas.004: what pas writes for
    // Hi, Lo, Swap, UpCase, Random, SizeOf, Insert, Delete, Str, Val, Randomize, FillChar, Move,
    // Delay, ClrScr, ClrEol, GotoXY and Halt(n), and (Parse.fileStatement) for the files' statements
    // and Read. Its work is done by PEdit, PSys and PFile when the program runs. It keeps no data
    // of its own: it may be loaded again in the middle of a statement (SizeOf inside a constant's list ...).

    // ---- the statements ----------------------------------------------------

    const string tPull3     = "PLA|STA ZP.ACCH|PLA|STA ZP.ACCL|PLA|STA ZP.IDXH|PLA|STA ZP.IDXL|";
    const string tHalt      = "PRuntime.Break();|";
    const string tHaltCode  = "LDA ZP.TOP0|ORA ZP.TOP1|BEQ +4|LDA #0x02|STA ZP.LastError|";
    const string tInsert    = "PLA|STA ZP.TOP1|PLA|STA ZP.TOP0|PLA|STA ZP.IDXH|PLA|STA ZP.IDXL|PEdit.Insert();|";
    const string tFromSb2   = "STZ PStr.Sb|PStr.AppendSb2();|";
    const string tDelete    = "PEdit.Delete();|";
    const string tPushLong  = "PRuntime.PushTop();|";
    const string tStr       = "LDA ZP.TOP0|STA ZP.IDXL|LDA ZP.TOP1|STA ZP.IDXH|PLA|STA PRuntime.Width|PRuntime.PullTop();|PEdit.Str();|";
    const string tVal       = "PEdit.Val();|";
    const string tValTo     = "LDA #%n|PEdit.ValTo();|";
    const string tValCode   = "PEdit.ValCode();|";
    const string tRandomize = "PSys.Randomize();|";
    const string tFill      = "PSys.Fill();|";
    const string tMove      = "PSys.MoveBytes();|";
    const string tDelay     = "PSys.Delay();|";
    const string tClrScr    = "PSys.ClrScr();|";
    const string tClrEol    = "PSys.ClrEol();|";
    const string tGotoXY    = "PLA|PSys.GotoXY();|";

    // the builtin at SymPtr (Tok its name) as a statement: any but Write, Mem, Exit and Break
    Statement()
    {
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.bErase
        if (C) { Parse.fileStatement(); return; }
        CMP #Symbols.bMore
        if (NC)
        {
            CMP #Symbols.bNew
            if (Z) { Desig.New(); return; }
            CMP #Symbols.bChain
            if (Z) { Expr.ChainLine(); return; }
            CMP #Symbols.bGet
            if (Z) { Parse.getPut(); return; }
            CMP #Symbols.bPut
            if (Z) { Parse.getPut(); return; }
            CMP #Symbols.bHalt
            if (NZ)
            {
                CMP #Symbols.bDispose
                if (NC) { Fail.ErrorExpected(); }
                CMP #Symbols.bAssign
                if (NC) { Desig.Heap(); return; }       // Dispose, Mark, Release
                CMP #Symbols.bEof
                if (C) { Fail.ErrorExpected(); }
                Parse.fileStatement();
                return;
            }
        }
        PHA
        Scanner.Next();
        PLA
        switch (A)
        {
            case Symbols.bHalt:      { halt(); }
            case Symbols.bInsert:    { insert(); }
            case Symbols.bDelete:
            {
                lParen();
                stringVar();
                Expr.pushTop();
                comma();
                intTop();
                Expr.pushTop();
                comma();
                intTop();
                Fail.ExpectRParen();
                pull3();
                LDA #(tDelete % 256)
                LDY #(tDelete / 256)
                editCall();
            }
            case Symbols.bStr:       { str(); }
            case Symbols.bVal:       { val(); }
            case Symbols.bRandomize:
            {
                LDA #(tRandomize % 256)
                LDY #(tRandomize / 256)
                sysCall();
            }
            case Symbols.bFillChar:
            {
                lParen();
                address();
                Expr.pushTop();
                comma();
                intTop();
                Expr.pushTop();
                comma();
                Expr.Inner();               // a char, a boolean or an integer's low byte
                LDA Gen.dType
                CMP #Gen.tLong
                if (C) { Fail.ErrorType(); }
                LDX #Gen.D
                Gen.LoadTop();
                Fail.ExpectRParen();
                pull3();
                LDA #(tFill % 256)
                LDY #(tFill / 256)
                sysCall();
            }
            case Symbols.bMove:
            {
                lParen();
                address();
                Expr.pushTop();
                comma();
                address();
                Expr.pushTop();
                comma();
                intTop();
                Fail.ExpectRParen();
                pull3();
                LDA #(tMove % 256)
                LDY #(tMove / 256)
                sysCall();
            }
            case Symbols.bDelay:
            {
                lParen();
                intTop();
                Fail.ExpectRParen();
                LDA #(tDelay % 256)
                LDY #(tDelay / 256)
                sysCall();
            }
            case Symbols.bClrScr:
            {
                LDA #(tClrScr % 256)
                LDY #(tClrScr / 256)
                sysCall();
            }
            case Symbols.bClrEol:
            {
                LDA #(tClrEol % 256)
                LDY #(tClrEol / 256)
                sysCall();
            }
            case Symbols.bGotoXY:
            {
                lParen();
                intTop();
                LDA #(Expr.tPushTop0 % 256)
                LDY #(Expr.tPushTop0 / 256)
                Gen.Fmt();
                comma();
                intTop();
                Fail.ExpectRParen();
                LDA #(tGotoXY % 256)
                LDY #(tGotoXY / 256)
                sysCall();
            }
            default: { Fail.ErrorExpected(); }   // a function's
        }
    }

    // Halt or Halt(n): n other than 0 is the exit status Failed
    halt()
    {
        INC Parse.defer                     // (not put off)
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            intTop();
            Fail.ExpectRParen();
            LDA #(tHaltCode % 256)
            LDY #(tHaltCode / 256)
            Gen.Fmt();
        }
        LDA #(tHalt % 256)
        LDY #(tHalt / 256)
        LDX #Gen.uPas
        Gen.Call();
    }

    // Insert(source, s, index)
    insert()
    {
        lParen();
        Expr.Inner();
        LDX #Gen.D
        Gen.Volatile();
        if (C)
        {
            // worked out: it waits in Sb2 while s and the index (a Pos ...) are
            LDX #Gen.D
            Gen.StrToSb();
            LDX #Gen.D
            Gen.Push();
        }
        Gen.PushD();
        comma();
        stringVar();
        Expr.pushTop();
        comma();
        intTop();
        Expr.pushTop();
        Fail.ExpectRParen();
        Gen.PullD();
        LDA Gen.dKind
        CMP #Gen.kStack
        if (Z)
        {
            LDA #(tFromSb2 % 256)
            LDY #(tFromSb2 / 256)
            Gen.Fmt();
        }
        else
        {
            LDX #Gen.D
            Gen.StrToSb();
        }
        LDA #(tInsert % 256)
        LDY #(tInsert / 256)
        editCall();
    }

    // Str(x[:width], s): x an integer or a longint
    str()
    {
        lParen();
        Expr.Inner();
        number();
        LDX #Gen.D
        LDA #Gen.tLong
        Gen.LoadTop();
        LDA #(tPushLong % 256)
        LDY #(tPushLong / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA Scanner.Tok
        CMP #Scanner.tColon
        if (Z)
        {
            Scanner.Next();
            intTop();
        }
        else
        {
            LDA #0
            LDY #0
            LDX #Gen.tInt
            Gen.ConstD();
            LDX #Gen.D
            LDA #Gen.tInt
            Gen.LoadTop();
        }
        LDA #(Expr.tPushTop0 % 256)
        LDY #(Expr.tPushTop0 / 256)
        Gen.Fmt();
        comma();
        stringVar();
        Fail.ExpectRParen();
        LDA #(tStr % 256)
        LDY #(tStr / 256)
        editCall();
    }

    // Val(s, v, code): v an integer or a longint
    val()
    {
        lParen();
        Expr.Inner();
        LDX #Gen.D
        Gen.StrToSb();
        LDA #(tVal % 256)
        LDY #(tVal / 256)
        editCall();
        comma();
        address();
        LDA Expr.exType
        STA Gen.dType
        number();
        LDA Expr.exType
        SEC
        SBC #Gen.tInt
        STA Gen.FmtNumL                     // 0: an integer
        LDA #(tValTo % 256)
        LDY #(tValTo / 256)
        editCall();
        comma();
        address();
        LDA Expr.exType
        CMP #Gen.tInt
        if (NZ) { Fail.ErrorType(); }
        Fail.ExpectRParen();
        LDA #(tValCode % 256)
        LDY #(tValCode / 256)
        editCall();
    }

    // dType must be an integer or a longint (a real: not yet)
    number()
    {
        LDA Gen.dType
        CMP #Gen.tInt
        if (Z) { return; }
        CMP #Gen.tLong
        if (Z) { return; }
        CMP #Gen.tReal
        if (Z) { Fail.ErrorUnsupported(); }
        Fail.ErrorType();
    }

    // ---- the functions -----------------------------------------------------

    const string tHi        = "LDA ZP.TOP1|STA ZP.TOP0|STZ ZP.TOP1|";
    const string tLo        = "STZ ZP.TOP1|";
    const string tSwap      = "LDA ZP.TOP0|LDX ZP.TOP1|STA ZP.TOP1|STX ZP.TOP0|";
    const string tUpCase    = "PSys.UpCase();|";
    const string tRandom    = "PSys.Random();|";
    const string tRandom15  = "PSys.Random15();|PReal.TopFromLong();|PReal.Fraction();|";

    // the builtin function at SymPtr (Tok its name): D = its value
    Function()
    {
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        PHA
        Scanner.Next();
        PLA
        CMP #Symbols.bRandom
        if (Z) { random(); return; }
        CMP #Symbols.bSizeOf
        if (Z) { sizeOf(); return; }
        CMP #Symbols.bRandom
        if (C) { Fail.ErrorExpression(); }   // a statement's
        PHA
        lParen();
        Expr.Inner();
        Fail.ExpectRParen();
        PLA
        CMP #Symbols.bUpCase
        if (Z)
        {
            LDA Gen.dType
            CMP #Gen.tChar
            if (NZ) { Fail.ErrorType(); }
            LDX #Gen.D
            Gen.LoadTop();
            LDA #(tUpCase % 256)
            LDY #(tUpCase / 256)
            sysCall();
            return;
        }
        // Hi, Lo, Swap
        PHA
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            intConst();
            PLA
            LDX Gen.dVal0
            LDY #0
            CMP #Symbols.bLo
            if (NZ)
            {
                CMP #Symbols.bSwap
                if (Z) { TXA TAY }
                LDX Gen.dVal1
            }
            TXA
            LDX #Gen.tInt
            Gen.ConstD();
            return;
        }
        intD();
        PLA
        switch (A)
        {
            case Symbols.bHi: { LDA #(tHi % 256) LDY #(tHi / 256) }
            case Symbols.bLo: { LDA #(tLo % 256) LDY #(tLo / 256) }
            default:          { LDA #(tSwap % 256) LDY #(tSwap / 256) }
        }
        Gen.Fmt();
    }

    // Random(n): an integer from 0 to n - 1; Random: a real from 0 up to 1
    random()
    {
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            intTop();
            Fail.ExpectRParen();
            LDA #(tRandom % 256)
            LDY #(tRandom / 256)
            sysCall();
            return;
        }
        LDA #(Gen.uFloat | Gen.uReal)
        TSB Gen.Uses
        LDA #(tRandom15 % 256)
        LDY #(tRandom15 / 256)
        sysCall();
        LDA #Gen.kTop
        STA Gen.dKind
        LDA #Gen.tReal
        STA Gen.dType
    }

    // SizeOf(a type or a variable): a constant. An element's or a field's address is worked out
    // with nothing written (Gen.mute), for its type
    sizeOf()
    {
        lParen();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorArguments(); }
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        CMP #Symbols.sType
        BEQ whole
        CMP #Symbols.sVar
        BNE part
        Scanner.Mark();
        Scanner.Next();
        LDA Scanner.Tok
        PHA
        Scanner.Back();
        PLA
        CMP #Scanner.tRParen
        BNE part
    whole:
        LDY #Symbols.eFull
        LDA [Symbols.SymPtr], Y
        CMP #Gen.tStr
        if (Z)
        {
            LDY #Symbols.eCount             // a string: its length and its characters
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCL
            STZ ZP.ACCH
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        else { Types.Size(); }
        Scanner.Next();
        BRA size
    part:
        LDA Gen.mute
        PHA
        LDA Gen.lines
        PHA
        LDA Gen.lines+1
        PHA
        LDA #1
        STA Gen.mute
        Expr.Address();
        PLA
        STA Gen.lines+1
        PLA
        STA Gen.lines
        PLA
        STA Gen.mute
        LDA Expr.exType
        Types.Size();
    size:
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { Fail.ErrorUnsupported(); }
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Fail.ExpectRParen();
        PLA
        TAY
        PLA
        LDX #Gen.tInt
        Gen.ConstD();
    }

    // ---- the arguments -----------------------------------------------------

    lParen() { LDA #Scanner.tLParen Parse.Expect(); }
    comma()  { LDA #Scanner.tComma  Parse.Expect(); }

    // an integer expression into TOP
    intTop()
    {
        Expr.Inner();
        intConst();
        intD();
    }

    // a constant past 32767 ($C000) is its low 16 bits
    intConst()
    {
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ) { return; }
        LDA Gen.dType
        CMP #Gen.tLong
        if (NZ) { return; }
        LDA #Gen.tInt
        STA Gen.dType
    }

    // D, an integer, into TOP
    intD()
    {
        LDA Gen.dType
        CMP #Gen.tInt
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        Gen.LoadTop();
    }

    // a string variable's address into TOP
    stringVar()
    {
        address();
        LDA Expr.exType
        CMP #Gen.tStr
        if (NZ) { Fail.ErrorType(); }
    }

    // a variable's address into TOP, Expr.exType its type; a string's element (s[1]) too
    address()
    {
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (Z)
        {
            Symbols.Find();
            if (C)
            {
                CMP #Symbols.sVar
                if (Z)
                {
                    LDY #Symbols.eType
                    LDA [Symbols.SymPtr], Y
                    CMP #Gen.tStr
                    if (Z)
                    {
                        Scanner.Mark();
                        Scanner.Next();
                        LDA Scanner.Tok
                        PHA
                        Scanner.Back();
                        PLA
                        CMP #Scanner.tLBrack
                        if (Z)
                        {
                            Symbols.Find();
                            Expr.variable();        // [ZP.IDYL]: the element
                            LDA #(Expr.tIdyTop % 256)
                            LDY #(Expr.tIdyTop / 256)
                            Gen.Fmt();
                            Expr.topInt();
                            LDA #Gen.tChar
                            STA Expr.exType
                            return;
                        }
                    }
                }
            }
        }
        Expr.Address();
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
    }

    pull3()
    {
        LDA #(tPull3 % 256)
        LDY #(tPull3 / 256)
        Gen.Fmt();
    }

    // A, Y: a template that calls PSys
    sysCall()
    {
        PHA
        LDA #Gen.mSys
        TSB Gen.moreUsed
        PLA
        Gen.Fmt();
    }

    // A, Y: a template that calls PEdit (and PStr with it)
    editCall()
    {
        PHA
        LDA #Gen.mEdit
        TSB Gen.moreUsed
        PLA
        LDX #(Gen.uStr | Gen.uPas)
        Gen.Call();
    }
}

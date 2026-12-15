unit Gen
{
    // pas's code (Applets/Pascal/Docs/Pas.md): what it writes, through cc's AsmOut. Fmt writes a
    // template: '|' ends a line, and '%' takes the next letter:
    //   %a %b %d   byte fmtK of operand L, D or T (a constant, a variable, a register ...)
    //   %x         byte fmtK of the operand at fmtX
    //   %k         the digit fmtK
    //   %n %w      FmtNum as 0xNN, 0xNNNN
    //   %l         label FmtLabel: LNNNN
    //   %s         string FmtNum: sNNNN
    //   %m %g      SymPtr's name as a method (pNAME) or a typed constant (gNAME)
    // An operand is a descriptor of 6 bytes: its kind, its type and 4 bytes of value.

    friend Expr, Parse, Pas, Symbols, Loops;

    const byte genSlots  = 0xB0;
    const byte fmtPtr    = genSlots+0;
    const byte fmtPtrL   = genSlots+0;
    const byte fmtPtrH   = genSlots+1;
    const byte fmtK      = genSlots+2;    // the byte of an operand
    const byte FmtNum    = genSlots+3;
    const byte FmtNumL   = genSlots+3;
    const byte FmtNumH   = genSlots+4;
    const byte FmtLabel  = genSlots+5;
    const byte FmtLabelL = genSlots+5;
    const byte FmtLabelH = genSlots+6;
    const byte labelNext = genSlots+7;    // the next label's number (2 bytes)
    const byte fmtX      = genSlots+9;    // %x's operand
    // the operands: D (the one just parsed), L (the left one), T (where a value goes)
    const byte D         = genSlots+10;
    const byte dKind     = D+0;
    const byte dType     = D+1;
    const byte dVal0     = D+2;
    const byte dVal1     = D+3;
    const byte dVal2     = D+4;
    const byte dVal3     = D+5;
    const byte L         = genSlots+16;
    const byte lKind     = L+0;
    const byte lType     = L+1;
    const byte lVal0     = L+2;
    const byte lVal1     = L+3;
    const byte lVal2     = L+4;
    const byte lVal3     = L+5;
    const byte T         = genSlots+22;
    const byte tKind     = T+0;
    const byte tType     = T+1;
    const byte tVal0     = T+2;
    const byte tVal1     = T+3;
    const byte genTemp   = genSlots+28;
    const byte genWidth  = genSlots+29;
    const byte Uses      = genSlots+30;   // the runtime units the program needs: uXxx
    const byte FpShift   = genSlots+31;   // bytes of arguments below the frame (calls being made)
    const byte strNext   = genSlots+32;   // the next string's number (2 bytes)
    const byte pool      = genSlots+34;   // the strings to write after the current method
    const byte poolL     = genSlots+34;
    const byte poolH     = genSlots+35;
    const byte poolEnd   = genSlots+36;   // the end of what is in it
    const byte poolEndL  = genSlots+36;
    const byte poolEndH  = genSlots+37;

    const byte bytesT    = genSlots+38;   // bytes()'s template (2 bytes)
    const byte rWidth    = genSlots+40;   // renderOp's operand's width
    const byte strLeft   = genSlots+41;   // FlushStrings' characters to go
    const byte brkLabel  = genSlots+42;   // the method's break stub's label (2 bytes)
    const byte brkHave   = genSlots+44;   // not 0 once the method has one
    const byte brkNear   = genSlots+45;   // BreakStubHere's label (2 bytes)

    const uint poolSize  = 2048;

    // types
    const byte tInt      = 1;
    const byte tBool     = 2;
    const byte tChar     = 3;
    const byte tLong     = 4;
    const byte tReal     = 5;
    const byte tStr      = 6;
    const byte tRec      = 7;             // a record (no width: its size is its type's)
    const byte[] widths  = { 0, 2, 1, 1, 4, 4, 0, 0 };

    // operand kinds
    const byte kConst    = 1;             // value: the number (4 bytes, sign extended)
    const byte kVar      = 2;             // value: its address
    const byte kTop      = 3;             // in ZP.TOP
    const byte kNext     = 4;             // in ZP.NEXT
    const byte kInd      = 5;             // a byte at [ZP.IDYL]
    const byte kFrame    = 6;             // value: its offset in the frame
    const byte kStr      = 7;             // a string: value: its number (2 bytes), its length
    const byte kStack    = 8;             // on the 6502 stack (low byte on top); a string: in PStr.Sb2
    const byte kStrVar   = 9;             // a string variable: val0 = smZp (val1: its pointer's address),
                                          // smImage (val1: its entry), smRef (val1: its frame offset)
    const byte kSb       = 10;            // a string in PStr.Sb

    const byte smZp      = 1;
    const byte smImage   = 2;
    const byte smRef     = 3;

    // the runtime units
    const byte uMath     = 0x01;
    const byte uPrint    = 0x02;
    const byte uRuntime  = 0x04;
    const byte uFloat    = 0x08;
    const byte uPas      = 0x10;
    const byte uReal     = 0x20;
    const byte uStr      = 0x40;

    const string sTop    = "ZP.TOP";
    const string sNext   = "ZP.NEXT";
    const string sInd    = "[ZP.IDYL]";
    const string sImm    = "#0x";

    // The string pool and the first label. Out: C set if there was room.
    Init()
    {
        STZ labelNext
        STZ labelNext+1
        STZ strNext
        STZ strNext+1
        STZ Uses
        STZ FpShift
        STZ brkHave
        LDA #(poolSize % 256)
        STA ZP.ACCL
        LDA #(poolSize / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA poolL
        STA poolEndL
        LDA ZP.IDXH
        STA poolH
        STA poolEndH
        SEC
    }

    // A = the width of type A
    Width()
    {
        TAX
        LDA widths, X
    }

    // Writes the template at A (low), Y (high).
    Fmt()
    {
        STA fmtPtrL
        STY fmtPtrH
        loop
        {
            LDA [fmtPtr]
            if (Z) { break; }
            INC fmtPtrL
            if (Z) { INC fmtPtrH }
            CMP #'|'
            if (Z) { AsmOut.NewLine(); continue; }
            CMP #'%'
            if (NZ) { AsmOut.Char(); continue; }
            LDA [fmtPtr]
            INC fmtPtrL
            if (Z) { INC fmtPtrH }
            fmtCode();
        }
    }

    // a '%' code: A = its letter
    fmtCode()
    {
        switch (A)
        {
            case 'a': { LDX #L    renderOp(); }
            case 'b': { LDX #D    renderOp(); }
            case 'd': { LDX #T    renderOp(); }
            case 'x': { LDX fmtX  renderOp(); }
            case 'k':
            {
                LDA fmtK
                ORA #'0'
                AsmOut.Char();
            }
            case 'n': { LDA FmtNumL AsmOut.Byte(); }
            case 'w':
            {
                LDA FmtNumH
                AsmOut.Byte();
                LDA FmtNumL
                AsmOut.Hex();
            }
            case 'l':
            {
                LDA #'L'
                AsmOut.Char();
                LDA FmtLabelH
                AsmOut.Hex();
                LDA FmtLabelL
                AsmOut.Hex();
            }
            case 's':
            {
                LDA #'s'
                AsmOut.Char();
                LDA FmtNumH
                AsmOut.Hex();
                LDA FmtNumL
                AsmOut.Hex();
            }
            case 'm': { LDA #'p' symName(); }
            case '%': { AsmOut.Char(); }
            case 'g': { LDA #'g' symName(); }
        }
    }

    // Writes A, then SymPtr's name
    symName()
    {
        AsmOut.Char();
        LDA [Symbols.SymPtr]
        AND #0x7F
        TAX
        LDY #1
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [Symbols.SymPtr], Y
            AsmOut.Char();
            INY
            DEX
        }
    }

    // Writes byte fmtK of the operand at X (zero page address of its descriptor)
    renderOp()
    {
        STX genTemp
        LDA 1, X                    // its type
        Width();
        STA rWidth
        LDX genTemp
        LDA 0, X                    // its kind
        CMP #kConst
        if (Z)
        {
            LDA genTemp
            CLC
            ADC fmtK
            TAX
            LDA 2, X
            PHA
            LDA #(sImm % 256)
            LDY #(sImm / 256)
            AsmOut.Text();
            PLA
            AsmOut.Hex();
            return;
        }
        // a byte above the operand's width: 0 (an unsigned byte widened)
        LDA fmtK
        CMP rWidth
        if (C)
        {
            LDA #(sImm % 256)
            LDY #(sImm / 256)
            AsmOut.Text();
            LDA #0
            AsmOut.Hex();
            return;
        }
        LDA 0, X
        CMP #kVar
        if (Z)
        {
            LDA 3, X
            if (Z)
            {
                LDA 2, X
                CLC
                ADC fmtK
                AsmOut.Byte();
                return;
            }
            LDA 2, X
            CLC
            ADC fmtK
            PHA
            LDA 3, X
            ADC #0
            AsmOut.Byte();
            PLA
            AsmOut.Hex();
            return;
        }
        CMP #kTop
        if (Z)
        {
            LDA #(sTop % 256)
            LDY #(sTop / 256)
            AsmOut.Text();
            LDA fmtK
            ORA #'0'
            AsmOut.Char();
            return;
        }
        CMP #kNext
        if (Z)
        {
            LDA #(sNext % 256)
            LDY #(sNext / 256)
            AsmOut.Text();
            LDA fmtK
            ORA #'0'
            AsmOut.Char();
            return;
        }
        CMP #kInd
        if (Z)
        {
            LDA 2, X
            if (NZ)
            {
                // a pointer loop's [p]
                PHA
                LDA #'['
                AsmOut.Char();
                PLA
                AsmOut.Byte();
                LDA #']'
                AsmOut.Char();
                return;
            }
            LDA #(sInd % 256)
            LDY #(sInd / 256)
            AsmOut.Text();
            return;
        }
        Pas.ErrorInternal();
    }

    // A new label: FmtLabel
    NewLabel()
    {
        LDA labelNext
        STA FmtLabelL
        LDA labelNext+1
        STA FmtLabelH
        INC labelNext
        if (Z) { INC labelNext+1 }
    }

    const string tLabel = "%l:|";
    // Writes "LNNNN:" for FmtLabel
    PlaceLabel()
    {
        LDA #(tLabel % 256)
        LDY #(tLabel / 256)
        Fmt();
    }

    const string tBreak = "BBS0 ZP.FLAGS, %l|";
    // A loop's top or a routine's start: to the method's break stub on Ctrl+C or the NMI
    // button (the BIOS's break flag, FLAGS bit 0). FmtLabel is kept.
    BreakCheck()
    {
        LDA FmtLabelL
        PHA
        LDA FmtLabelH
        PHA
        LDA brkHave
        if (Z)
        {
            NewLabel();
            LDA FmtLabelL
            STA brkLabel
            LDA FmtLabelH
            STA brkLabel+1
            INC brkHave
        }
        else
        {
            LDA brkLabel
            STA FmtLabelL
            LDA brkLabel+1
            STA FmtLabelH
        }
        LDA #(tBreak % 256)
        LDY #(tBreak / 256)
        Fmt();
        PLA
        STA FmtLabelH
        PLA
        STA FmtLabelL
    }

    const string tNear = "%l:|JMP PRuntime.Break|";
    // After a JMP, where nothing runs on into it: a break stub for the loop that follows
    // (BreakNear), always in reach of its check
    BreakStubHere()
    {
        NewLabel();
        LDA FmtLabelL
        STA brkNear
        LDA FmtLabelH
        STA brkNear+1
        LDA #(tNear % 256)
        LDY #(tNear / 256)
        LDX #uPas
        Call();
    }

    // To BreakStubHere's stub on a break. FmtLabel is kept.
    BreakNear()
    {
        LDA FmtLabelL
        PHA
        LDA FmtLabelH
        PHA
        LDA brkNear
        STA FmtLabelL
        LDA brkNear+1
        STA FmtLabelH
        LDA #(tBreak % 256)
        LDY #(tBreak / 256)
        Fmt();
        PLA
        STA FmtLabelH
        PLA
        STA FmtLabelL
    }

    // A loop's way back (to FmtLabel), checked: "BBS0 ZP.FLAGS, S|JMP T|S: JMP PRuntime.Break"
    JumpChecked()
    {
        LDA FmtLabelL
        PHA
        LDA FmtLabelH
        PHA
        NewLabel();                         // S
        LDA #(tBreak % 256)
        LDY #(tBreak / 256)
        Fmt();
        LDA FmtLabelL
        STA brkNear
        LDA FmtLabelH
        STA brkNear+1
        PLA
        STA FmtLabelH
        PLA
        STA FmtLabelL
        Jump();                             // T
        LDA brkNear
        STA FmtLabelL
        LDA brkNear+1
        STA FmtLabelH
        LDA #(tNear % 256)
        LDY #(tNear / 256)
        LDX #uPas
        Call();
    }

    const string tStub = "RTS|%l:|JMP PRuntime.Break|";
    // The method's break stub, after its last RTS, if a check goes to it
    BreakStub()
    {
        LDA brkHave
        if (Z) { return; }
        STZ brkHave
        LDA brkLabel
        STA FmtLabelL
        LDA brkLabel+1
        STA FmtLabelH
        LDA #(tStub % 256)
        LDY #(tStub / 256)
        LDX #uPas
        Call();
    }

    const string tJmp = "JMP %l|";
    // Writes "JMP LNNNN" for FmtLabel
    Jump()
    {
        LDA #(tJmp % 256)
        LDY #(tJmp / 256)
        Fmt();
    }

    // pushes FmtLabel on the 6502 stack (for the caller: with its return address below)
    // - done inline by callers with PushLabel / PullLabel
    PushLabel() inline
    {
        LDA FmtLabelL
        PHA
        LDA FmtLabelH
        PHA
    }
    PullLabel() inline
    {
        PLA
        STA FmtLabelH
        PLA
        STA FmtLabelL
    }

    // Writes a call of the runtime: the template A, Y (as "CMath.Mul16();|"), and marks the unit X as used
    Call()
    {
        PHA
        TXA
        ORA Uses
        STA Uses
        PLA
        Fmt();
    }

    // ---- operands -------------------------------------------------

    // Copies the descriptor D to L
    DToL()
    {
        LDX #5
        loop
        {
            LDA D, X
            STA L, X
            DEX
            if (MI) { break; }
        }
    }

    // Copies the descriptor L to D
    LToD()
    {
        LDX #5
        loop
        {
            LDA L, X
            STA D, X
            DEX
            if (MI) { break; }
        }
    }

    // Pushes the descriptor D on the 6502 stack (the compiler's: what the parser holds while it
    // parses the rest). The caller's return address goes below it: callers use PushD and PullD
    // in pairs within one method.
    PushD() inline
    {
        LDX #5
        loop
        {
            LDA D, X
            PHA
            DEX
            if (MI) { break; }
        }
    }
    PullL() inline
    {
        LDX #0
        loop
        {
            PLA
            STA L, X
            INX
            CPX #6
            if (Z) { break; }
        }
    }
    PullD() inline
    {
        LDX #0
        loop
        {
            PLA
            STA D, X
            INX
            CPX #6
            if (Z) { break; }
        }
    }

    // D = the constant A (low), Y (high) of type X
    ConstD()
    {
        STA dVal0
        STY dVal1
        STX dType
        LDA #kConst
        STA dKind
        LDA #0
        LDY dVal1
        if (MI)
        {
            CPX #tInt
            if (Z) { LDA #0xFF }
        }
        STA dVal2
        STA dVal3
    }

    // Is the operand at X in a register (TOP, NEXT, [IDY]) the next operand's code may change?
    // Out: C set if so
    Volatile()
    {
        LDA 0, X
        CMP #kTop
        if (Z) { SEC return; }
        CMP #kNext
        if (Z) { SEC return; }
        CMP #kInd
        if (Z) { SEC return; }
        CMP #kSb
        if (Z) { SEC return; }
        CLC
    }

    const string tLoadTop    = "LDA %x|STA ZP.TOP%k|";
    const string tZeroTop    = "STZ ZP.TOP%k|";
    const string tFrameY     = "LDY #%n|";
    const string tFrameTop   = "LDA [CRuntime.FP], Y|STA ZP.TOP%k|";
    const string tIny        = "INY|";
    const string tPullTop    = "PLA|STA ZP.TOP%k|";
    const string tNextTop    = "LDA ZP.NEXT%k|STA ZP.TOP%k|";
    const string tTopNext    = "LDA ZP.TOP%k|STA ZP.NEXT%k|";
    const string tPushTop    = "LDA ZP.TOP%k|PHA|";
    const string tWidenTop   = "PRuntime.WidenTop();|";
    const string tFromLong   = "PReal.TopFromLong();|";
    const string tToReal     = "PRuntime.WidenTop();|PReal.TopFromLong();|";

    // The operand at X goes into TOP as type A (an int becomes a long or a real, a long a
    // real); its descriptor then says kTop, type A.
    LoadTop()
    {
        STX fmtX
        PHA
        Width();
        PHA                                 // the width wanted
        LDX fmtX
        LDA 1, X
        Width();
        STA genWidth                        // its own width
        LDX fmtX
        LDA 0, X
        switch (A)
        {
            case kTop:  { }
            case kNext:
            {
                LDA #(tNextTop % 256)
                LDY #(tNextTop / 256)
                bytes();
            }
            case kStack:
            {
                LDA #(tPullTop % 256)
                LDY #(tPullTop / 256)
                bytes();
            }
            case kFrame:
            {
                LDA 2, X
                CLC
                ADC FpShift
                STA FmtNumL
                LDA #(tFrameY % 256)
                LDY #(tFrameY / 256)
                Fmt();
                STZ fmtK
                loop
                {
                    LDA #(tFrameTop % 256)
                    LDY #(tFrameTop / 256)
                    Fmt();
                    INC fmtK
                    LDA fmtK
                    CMP genWidth
                    if (Z) { break; }
                    LDA #(tIny % 256)
                    LDY #(tIny / 256)
                    Fmt();
                }
            }
            default:
            {
                // a constant, a variable or [IDY]: the bytes it has (a constant's, all)
                LDA 0, X
                CMP #kConst
                if (Z)
                {
                    PLA
                    PHA
                    STA genWidth
                }
                STZ fmtK
                loop
                {
                    LDA fmtK
                    CMP genWidth
                    if (Z) { break; }
                    LDX fmtX
                    LDA 0, X
                    CMP #kConst
                    if (Z)
                    {
                        TXA
                        CLC
                        ADC fmtK
                        TAX
                        LDA 2, X
                        if (Z)
                        {
                            LDA #(tZeroTop % 256)
                            LDY #(tZeroTop / 256)
                            Fmt();
                            INC fmtK
                            continue;
                        }
                    }
                    LDA #(tLoadTop % 256)
                    LDY #(tLoadTop / 256)
                    Fmt();
                    INC fmtK
                }
                // a constant is loaded as wide as wanted: as a long, if a long or real is
                LDX fmtX
                LDA 0, X
                CMP #kConst
                if (Z)
                {
                    PLA
                    PHA
                    STA genWidth
                    CMP #4
                    if (Z) { LDA #tLong STA 1, X }
                }
            }
        }
        PLA                                 // the width wanted
        STA genTemp
        LDX fmtX
        LDA #kTop
        STA 0, X
        PLA                                 // the type wanted
        PHA
        CMP 1, X
        if (Z) { PLA return; }              // no change
        // an unsigned byte becomes an int: TOP1 = 0
        LDA genWidth
        CMP #1
        if (Z)
        {
            LDA genTemp
            CMP #1
            if (NZ)
            {
                LDA #(tZeroTop1 % 256)
                LDY #(tZeroTop1 / 256)
                Fmt();
                LDA #tInt
                STA 1, X
            }
        }
        PLA
        PHA
        CMP #tLong
        if (Z)
        {
            LDA 1, X
            CMP #tInt
            if (Z)
            {
                LDA #(tWidenTop % 256)
                LDY #(tWidenTop / 256)
                LDX #uPas
                Call();
            }
        }
        PLA
        PHA
        CMP #tReal
        if (Z)
        {
            LDX fmtX
            LDA 1, X
            CMP #tLong
            if (Z)
            {
                LDA #(tFromLong % 256)
                LDY #(tFromLong / 256)
                LDX #(uFloat | uReal)
                Call();
            }
            else
            {
                CMP #tReal
                if (NZ)
                {
                    LDA #(tToReal % 256)
                    LDY #(tToReal / 256)
                    LDX #(uFloat | uPas | uReal)
                    Call();
                }
            }
        }
        LDX fmtX
        PLA
        STA 1, X
    }
    const string tZeroTop1 = "STZ ZP.TOP1|";

    // the template A, Y for each byte of the operand (genWidth bytes)
    bytes()
    {
        STA bytesT
        STY bytesT+1
        STZ fmtK
        loop
        {
            LDA fmtK
            CMP genWidth
            if (Z) { break; }
            LDA bytesT
            LDY bytesT+1
            Fmt();
            INC fmtK
        }
    }

    // The operand at X goes into NEXT as type A; TOP is never changed (it may hold the other
    // operand): a value is loaded as its own type and made type A in NEXT. Its descriptor then
    // says kNext, type A.
    LoadNext()
    {
        STX fmtX
        PHA
        LDA 1, X
        Width();
        STA genWidth                        // its own width
        LDX fmtX
        LDA 0, X
        switch (A)
        {
            case kNext: { }
            case kStack:
            {
                LDA #(tPullNext % 256)
                LDY #(tPullNext / 256)
                bytes();
            }
            case kTop:
            {
                LDA #(tTopNext % 256)
                LDY #(tTopNext / 256)
                bytes();
            }
            case kFrame:
            {
                LDA 2, X
                CLC
                ADC FpShift
                STA FmtNumL
                LDA #(tFrameY % 256)
                LDY #(tFrameY / 256)
                Fmt();
                STZ fmtK
                loop
                {
                    LDA #(tFrameNext % 256)
                    LDY #(tFrameNext / 256)
                    Fmt();
                    INC fmtK
                    LDA fmtK
                    CMP genWidth
                    if (Z) { break; }
                    LDA #(tIny % 256)
                    LDY #(tIny / 256)
                    Fmt();
                }
            }
            case kConst:
            {
                // as wide as wanted (as a long for a real), its bytes as they are
                PLA
                PHA
                Width();
                STA genWidth
                LDX fmtX
                CMP #4
                if (Z) { LDA #tLong STA 1, X }
                else
                {
                    PLA
                    PHA
                    STA 1, X
                }
                LDA #(tLoadNext % 256)
                LDY #(tLoadNext / 256)
                bytes();
            }
            default:
            {
                LDA #(tLoadNext % 256)
                LDY #(tLoadNext / 256)
                bytes();
            }
        }
        LDX fmtX
        LDA #kNext
        STA 0, X
        PLA
        CMP 1, X
        if (NZ) { convertNext(); }
    }
    const string tPullNext = "PLA|STA ZP.NEXT%k|";
    const string tFrameNext = "LDA [CRuntime.FP], Y|STA ZP.NEXT%k|";
    const string tLoadNext = "LDA %x|STA ZP.NEXT%k|";

    // NEXT (the operand at fmtX) becomes type A, in place (TOP is not changed)
    convertNext()
    {
        STA genTemp
        Width();
        CMP #2
        if (NC) { return; }                 // to a byte: nothing to do
        LDX fmtX
        LDA 1, X
        Width();
        CMP #1
        if (Z)
        {
            // an unsigned byte becomes an int
            LDA #(tZeroNext1 % 256)
            LDY #(tZeroNext1 / 256)
            Fmt();
            LDX fmtX
            LDA #tInt
            STA 1, X
        }
        LDA genTemp
        CMP #tInt
        if (Z) { return; }
        LDX fmtX
        LDA 1, X
        CMP #tInt
        if (Z)
        {
            LDA #(tWidenNext % 256)
            LDY #(tWidenNext / 256)
            LDX #uPas
            Call();
            LDX fmtX
            LDA #tLong
            STA 1, X
        }
        LDA genTemp
        CMP #tReal
        if (Z)
        {
            LDA 1, X
            CMP #tReal
            if (NZ)
            {
                LDA #(tNextReal % 256)
                LDY #(tNextReal / 256)
                LDX #uFloat
                Call();
                LDX fmtX
                LDA #tReal
                STA 1, X
            }
        }
    }
    const string tZeroNext1 = "STZ ZP.NEXT1|";
    const string tWidenNext = "PRuntime.WidenNext();|";
    const string tNextReal  = "Float.FromLong();|";

    // L into NEXT and D into TOP, both type A (for an operation done by the runtime: TOP = NEXT op TOP)
    Arrange()
    {
        PHA
        LDX #L
        LoadNext();
        PLA
        LDX #D
        LoadTop();
    }

    // The operand at X (in TOP or [IDY]) goes on the 6502 stack: kStack.
    Push()
    {
        STX fmtX
        LDA 0, X
        CMP #kSb
        if (Z)
        {
            // a string waits in Sb2
            LDA #(tStrPush % 256)
            LDY #(tStrPush / 256)
            LDX #uStr
            Call();
            LDX fmtX
            LDA #kStack
            STA 0, X
            return;
        }
        CMP #kTop
        if (NZ)
        {
            LDA 1, X
            LoadTop();
            LDX fmtX
        }
        LDA 1, X
        Width();
        STA genWidth
        // high byte first, so the low byte comes off first
        loop
        {
            DEC genWidth
            if (MI) { break; }
            LDA genWidth
            STA fmtK
            LDA #(tPushTop % 256)
            LDY #(tPushTop / 256)
            Fmt();
        }
        LDX fmtX
        LDA #kStack
        STA 0, X
    }

    const string tStoreVar   = "LDA %x|STA %d|";
    const string tStzVar     = "STZ %d|";
    const string tTopFrame   = "LDA ZP.TOP%k|STA [CRuntime.FP], Y|";
    const string tTopElem    = "LDY #%n|LDA ZP.TOP%k|STA [ZP.IDYL], Y|";

    // Stores the operand at X (of T's type, or one that becomes it) in T: a variable, a frame
    // variable or [IDY].
    Store()
    {
        STX fmtX
        // a constant of another integer type: the same constant (its 4 bytes are its value)
        LDA 0, X
        CMP #kConst
        if (Z)
        {
            LDA tType
            CMP #tReal
            if (NZ) { STA 1, X }
        }
        LDA tType
        CMP 1, X
        if (NZ)
        {
            LDA tType
            LoadTop();
            LDX fmtX
        }
        LDA 0, X
        CMP #kStack
        if (Z) { LDA tType LoadTop(); LDX fmtX }
        LDA 0, X
        CMP #kNext
        if (Z) { LDA tType LoadTop(); LDX fmtX }
        LDA 0, X
        CMP #kFrame
        if (Z) { LDA tType LoadTop(); LDX fmtX }
        LDA tType
        Width();
        STA genWidth
        LDX fmtX
        LDA tKind
        CMP #kFrame
        if (Z)
        {
            LDA 0, X
            CMP #kTop
            if (NZ)
            {
                LDA tType
                LoadTop();
                LDA tType
                Width();
                STA genWidth
            }
            LDA tVal0
            CLC
            ADC FpShift
            STA FmtNumL
            LDA #(tFrameY % 256)
            LDY #(tFrameY / 256)
            Fmt();
            STZ fmtK
            loop
            {
                LDA #(tTopFrame % 256)
                LDY #(tTopFrame / 256)
                Fmt();
                INC fmtK
                LDA fmtK
                CMP genWidth
                if (Z) { break; }
                LDA #(tIny % 256)
                LDY #(tIny / 256)
                Fmt();
            }
            return;
        }
        // an element wider than a byte: from TOP, through [ZP.IDYL], Y
        LDA tKind
        CMP #kInd
        if (Z)
        {
            LDA genWidth
            CMP #1
            if (NZ)
            {
                LDA 0, X
                CMP #kTop
                if (NZ)
                {
                    LDA tType
                    LoadTop();
                    LDA tType
                    Width();
                    STA genWidth
                }
                STZ fmtK
                loop
                {
                    LDA fmtK
                    STA FmtNumL
                    LDA #(tTopElem % 256)
                    LDY #(tTopElem / 256)
                    Fmt();
                    INC fmtK
                    LDA fmtK
                    CMP genWidth
                    if (Z) { break; }
                }
                return;
            }
        }
        // a variable or [IDY]: byte by byte
        STZ fmtK
        loop
        {
            LDA fmtK
            CMP genWidth
            if (Z) { break; }
            LDX fmtX
            LDA 0, X
            CMP #kConst
            if (Z)
            {
                LDA tKind
                CMP #kVar
                if (Z)
                {
                    TXA
                    CLC
                    ADC fmtK
                    TAX
                    LDA 2, X
                    if (Z)
                    {
                        LDA #(tStzVar % 256)
                        LDY #(tStzVar / 256)
                        Fmt();
                        INC fmtK
                        continue;
                    }
                }
            }
            LDA #(tStoreVar % 256)
            LDY #(tStoreVar / 256)
            Fmt();
            INC fmtK
        }
    }

    // ---- string values ----------------------------------------------

    const string tStrPush    = "PStr.Push();|";
    const string tAddrLit    = "LDA #(%s %% 256)|LDY #(%s / 256)|";
    const string tAddrZp     = "LDA %n|LDY ";
    const string tAddrZp2    = "%n|";
    const string tAddrImage  = "LDA #((%g + 1) %% 256)|LDY #((%g + 1) / 256)|";
    const string tAddrRef    = "LDY #%n|LDA [CRuntime.FP], Y|TAX|INY|LDA [CRuntime.FP], Y|TAY|TXA|";
    const string tStrLit     = "PStr.Lit();|";
    const string tStrLoad    = "PStr.Load();|";
    const string tStrChar    = "PStr.LoadChar();|";
    const string tStrAppLit  = "PStr.AppendLit();|";
    const string tStrApp     = "PStr.Append();|";
    const string tStrAppChar = "PStr.AppendChar();|";
    const string tCharA      = "LDA %x|";
    const string tTopA       = "LDA ZP.TOP0|";

    // C set if the operand at X is a string (a literal, a variable, Sb, one waiting in Sb2)
    IsString()
    {
        LDA 1, X
        CMP #tStr
        if (Z) { SEC return; }
        CLC
    }

    // A, Y = the address of the string at X: a literal (a C string) or a string variable
    StrAddr()
    {
        STX fmtX
        LDA 0, X
        CMP #kStr
        if (Z)
        {
            LDA 2, X
            STA FmtNumL
            LDA 3, X
            STA FmtNumH
            LDA #(tAddrLit % 256)
            LDY #(tAddrLit / 256)
            Fmt();
            return;
        }
        LDA 2, X
        CMP #smZp
        if (Z)
        {
            LDA 3, X
            STA FmtNumL
            LDA #(tAddrZp % 256)
            LDY #(tAddrZp / 256)
            Fmt();
            LDX fmtX
            LDA 3, X
            INC A
            STA FmtNumL
            LDA #(tAddrZp2 % 256)
            LDY #(tAddrZp2 / 256)
            Fmt();
            return;
        }
        CMP #smImage
        if (Z)
        {
            LDA 3, X
            Symbols.At();
            LDA #(tAddrImage % 256)
            LDY #(tAddrImage / 256)
            Fmt();
            return;
        }
        LDA 3, X                            // smRef
        CLC
        ADC FpShift
        STA FmtNumL
        LDA #(tAddrRef % 256)
        LDY #(tAddrRef / 256)
        Fmt();
    }

    // A = the char at X (a constant, a variable, [IDY] or any other, through TOP)
    CharA()
    {
        STX fmtX
        LDA 0, X
        CMP #kConst
        if (Z) { charX(); return; }
        CMP #kVar
        if (Z) { charX(); return; }
        CMP #kInd
        if (Z) { charX(); return; }
        LDA #tChar
        LoadTop();
        LDA #(tTopA % 256)
        LDY #(tTopA / 256)
        Fmt();
    }
    charX()
    {
        STZ fmtK
        LDA #(tCharA % 256)
        LDY #(tCharA / 256)
        Fmt();
    }

    // The string or char at X into Sb (nothing if it is there); its descriptor then says kSb
    StrToSb()
    {
        STX fmtX
        LDA 0, X
        CMP #kSb
        if (Z) { return; }
        LDA 1, X
        CMP #tChar
        if (Z)
        {
            CharA();
            LDA #(tStrChar % 256)
            LDY #(tStrChar / 256)
        }
        else
        {
            CMP #tStr
            if (NZ) { Pas.ErrorType(); }
            StrAddr();
            LDX fmtX
            LDA 0, X
            CMP #kStr
            if (Z)
            {
                LDA #(tStrLit % 256)
                LDY #(tStrLit / 256)
            }
            else
            {
                LDA #(tStrLoad % 256)
                LDY #(tStrLoad / 256)
            }
        }
        LDX #uStr
        Call();
        LDX fmtX
        LDA #kSb
        STA 0, X
        LDA #tStr
        STA 1, X
    }

    // Sb = Sb + the string or char at X (not one in Sb)
    StrAppend()
    {
        STX fmtX
        LDA 1, X
        CMP #tChar
        if (Z)
        {
            CharA();
            LDA #(tStrAppChar % 256)
            LDY #(tStrAppChar / 256)
        }
        else
        {
            CMP #tStr
            if (NZ) { Pas.ErrorType(); }
            StrAddr();
            LDX fmtX
            LDA 0, X
            CMP #kStr
            if (Z)
            {
                LDA #(tStrAppLit % 256)
                LDY #(tStrAppLit / 256)
            }
            else
            {
                LDA #(tStrApp % 256)
                LDY #(tStrApp / 256)
            }
        }
        LDX #uStr
        Call();
    }

    // ---- strings --------------------------------------------------

    // Puts the string in StrBuf in the pool. Out: D = kStr: its number and length
    AddString()
    {
        LDA poolEndL
        CLC
        ADC #3
        STA ZP.IDXL
        LDA poolEndH
        ADC #0
        STA ZP.IDXH
        LDA ZP.IDXL
        CLC
        ADC Scanner.StrLen
        STA ZP.ACCL
        LDA ZP.IDXH
        ADC #0
        STA ZP.ACCH
        // room? (pool + poolSize - 1)
        LDA poolL
        CLC
        ADC #((poolSize - 1) % 256)
        STA genTemp
        LDA poolH
        ADC #((poolSize - 1) / 256)
        CMP ZP.ACCH
        if (NC) { Pas.ErrorTooMany(); }
        if (Z)
        {
            LDA genTemp
            CMP ZP.ACCL
            if (NC) { Pas.ErrorTooMany(); }
        }
        LDY #0
        LDA strNext
        STA [poolEnd], Y
        STA dVal0
        INY
        LDA strNext+1
        STA [poolEnd], Y
        STA dVal1
        INY
        LDA Scanner.StrLen
        STA [poolEnd], Y
        STA dVal2
        LDY #0
        loop
        {
            CPY Scanner.StrLen
            if (Z) { break; }
            LDA Pas.StrBuf, Y
            STA [ZP.IDX], Y
            INY
        }
        LDA ZP.ACCL
        STA poolEndL
        LDA ZP.ACCH
        STA poolEndH
        INC strNext
        if (Z) { INC strNext+1 }
        LDA #kStr
        STA dKind
        LDA #tStr
        STA dType
    }

    const string tConstString = "const string %s = \"";
    const string tEndString   = "\";|";
    const string tMoreString  = "\" +|    \"";

    // Writes the strings in the pool as const string sNNNN = "..."; and empties it.
    FlushStrings()
    {
        LDA poolL
        STA ZP.IDXL
        LDA poolH
        STA ZP.IDXH
        loop
        {
            LDA ZP.IDXL
            CMP poolEndL
            if (Z)
            {
                LDA ZP.IDXH
                CMP poolEndH
                if (Z) { break; }
            }
            LDY #0
            LDA [ZP.IDX], Y
            STA FmtNumL
            INY
            LDA [ZP.IDX], Y
            STA FmtNumH
            INY
            LDA [ZP.IDX], Y
            STA strLeft                     // its length
            LDA ZP.IDXL                     // IDX = its characters
            CLC
            ADC #3
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
            LDA #(tConstString % 256)
            LDY #(tConstString / 256)
            Fmt();
            LDY #0
            STZ genTemp                     // characters on this line
            loop
            {
                LDA strLeft
                if (Z) { break; }
                DEC strLeft
                LDA [ZP.IDX], Y
                stringChar();
                INY
                INC genTemp
                LDA genTemp
                CMP #48
                if (Z)
                {
                    STZ genTemp
                    LDA strLeft
                    if (NZ)
                    {
                        PHY
                        LDA #(tMoreString % 256)
                        LDY #(tMoreString / 256)
                        Fmt();
                        PLY
                    }
                }
            }
            PHY
            LDA #(tEndString % 256)
            LDY #(tEndString / 256)
            Fmt();
            PLY
            TYA
            CLC
            ADC ZP.IDXL
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
        LDA poolL
        STA poolEndL
        LDA poolH
        STA poolEndH
    }

    // Writes the character A inside a string's quotes. Preserves: Y
    stringChar()
    {
        CMP #'"'
        if (Z) { hexChar(); return; }
        CMP #'\\'
        if (Z) { hexChar(); return; }
        CMP #' '
        if (NC) { hexChar(); return; }
        CMP #0x7F
        if (C) { hexChar(); return; }
        AsmOut.Char();
    }

    // \xHH
    hexChar()
    {
        PHA
        LDA #'\\'
        AsmOut.Char();
        LDA #'x'
        AsmOut.Char();
        PLA
        AsmOut.Hex();
    }
}

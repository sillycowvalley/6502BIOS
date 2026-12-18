unit AsmOut
{
    // cc's output: the Hopper Assembly text it writes, a line at a time, into a 256-byte
    // buffer that goes to the file whenever it fills (File.AppendStream).
    // Lines are indented by `depth` (4 spaces a level, the depth at their first character).
    //
    // The peephole window: the last lines that are plain instructions (up to 9, each up to 19
    // characters) wait in the window before they are written, and are rewritten there:
    //   STA x, LDA x            the LDA goes (when A set the flags before the STA)
    //   STZ x, LDA x            LDA #0x00
    //   LDA v, STA a, LDA v     the second LDA goes
    //   LDA ZP.TOPk             LDA of the value stored there (a constant, a variable or a
    //                           register the window has not changed since): copy propagation
    //   STA ZP.TOPk ... STA ZP.TOPk   the first store goes if nothing between reads TOPk (ZP.NEXTk too)
    //   LDA a, LDA b            the first goes (not a load through a pointer)
    // Any other line (a block, if, loop, label, call, branch ...) writes the window out first, so
    // no rule looks past one. The line after a branch over it (BVC +2) is never changed.

    uses "../System/File"

    friend AsmGen, CC, CC2, Pas, Gen, Parse;

    const byte outSlots   = 0x86;
    const byte outBuffer  = outSlots+0;   // the 256-byte buffer
    const byte outBufferL = outSlots+0;
    const byte outBufferH = outSlots+1;
    const byte outCount   = outSlots+2;   // bytes in it
    const byte depth      = outSlots+3;   // the block depth: 4 spaces each
    const byte lineStart  = outSlots+4;   // not zero at the start of a line
    const byte outFailed  = outSlots+5;   // not zero once a write failed
    const byte outText    = outSlots+6;   // Text's string
    const byte outTextL   = outSlots+6;
    const byte outTextH   = outSlots+7;
    const byte outTemp    = outSlots+8;

    const byte winPtr     = 0x60;         // the window's 240 bytes (CC's sourceName, not used by now)
    const byte winPtrL    = 0x60;
    const byte winPtrH    = 0x61;
    // a line's slot (24 bytes)
    const byte sKind      = 0;            // its instruction: kLda ... (0: not a plain instruction)
    const byte sMask      = 1;            // the registers it names: bits 0-3 ZP.TOP0-3, 4-7 ZP.NEXT0-3
    const byte sFlags     = 2;            // fPinned, fIndirect
    const byte sDepth     = 3;
    const byte sLen       = 4;
    const byte sText      = 5;
    const byte maxText    = 19;
    const byte winLines   = 9;
    const byte fPinned    = 0x80;         // after a branch: not changed
    const byte fIndirect  = 0x40;         // its operand is [ ... ]
    const string kinds    = "LDASTASTZPHAPLATXATYAADCSBCANDORAEORCLCSECINCDECASLROLCMPLDYINYTAYCPY";   // others: not plain
    const byte kLda       = 1;
    const byte kSta       = 2;
    const byte kStz       = 3;
    const byte kPha       = 4;
    const byte kPla       = 5;
    const byte kTxa       = 6;
    const byte kTya       = 7;
    const byte kEor       = 12;           // kAdc .. kEor: set A and its flags
    const byte kClc       = 13;
    const byte kSec       = 14;
    const byte kInc       = 15;
    const byte kRol       = 18;           // kInc .. kRol: change their operand
    const string tZpRegs  = "ZP.TOP\0ZP.NEXT";   // matchReg: 0 and 7
    const string tLdaZero = "LDA #0x00";

    // the window: the slots in order (oldest first; the one after the last is the line being made)
    const byte[] winOrd   = { 0, 24, 48, 72, 96, 120, 144, 168, 192, 216 };
    const byte[] winVars  = { 0, 0, 0, 0, 0, 0, 0 };
    const byte wCount     = 0;            // lines in the window
    const byte wPin       = 1;            // the next line comes after a branch
    const byte wDirect    = 2;            // the line being made is written as it comes
    const byte wI         = 3;            // emit's place
    const byte wE         = 4;            // and end
    const byte wPos       = 5;            // the line being made: where its next character goes
    const byte wEnd       = 6;            // and where it would be too long
    const byte[] Touched  = { 0 };        // not 0 once a line that may change C (or a jump in) has come (AsmGen clears it)
    // while the rules run (no BIOS call then)
    const byte oN         = ZP.M0;        // the newest line's slot
    const byte oP         = ZP.M1;        // the one before it
    const byte oQ         = ZP.M2;        // and the one before that
    const byte oJ         = ZP.M3;
    const byte oK         = ZP.M4;
    const byte tA         = ZP.M5;
    const byte tB         = ZP.M6;
    const byte tR         = ZP.M7;        // a register's mask
    const byte jPos       = ZP.M8;
    const byte kPos       = ZP.M9;
    const byte tC         = ZP.M10;       // parse: a character
    const byte tC0        = ZP.M11;       // parse: the instruction's three letters
    const byte tC1        = ZP.M12;
    const byte tC2        = ZP.M13;

    // Starts the file at STR. Out: C set if it could (and the buffers were allocated).
    // One block: the buffer and the window each start a page if there is room (up to 254
    // bytes before them), so that no [outBuffer], Y or [winPtr], Y crosses a page (a cycle
    // each); else the buffer at the block's start and the window after it (pas: Symbols.Init
    // leaves 576 bytes). The block's address is kept after the window's 240 bytes (Close).
    Open()
    {
        File.StartSave();
        if (NC) { return; }
        LDA #((254 + 256 + 242) % 256)
        STA ZP.ACCL
        LDA #((254 + 256 + 242) / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (C)
        {
            LDA ZP.IDXH
            LDX ZP.IDXL
            if (NZ) { INC A }       // the first page boundary in it
            LDX #0
        }
        else
        {
            STZ ZP.LastError        // (no room for that: not an error)
            LDA #((256 + 242) % 256)
            STA ZP.ACCL
            LDA #((256 + 242) / 256)
            STA ZP.ACCH
            Memory.AllocateRaw();
            if (NC) { return; }
            LDA ZP.IDXH
            LDX ZP.IDXL
        }
        STX outBufferL
        STA outBufferH
        STX winPtrL                 // 256 bytes on
        INC A
        STA winPtrH
        LDY #240
        LDA ZP.IDXL
        STA [winPtr], Y
        INY
        LDA ZP.IDXH
        STA [winPtr], Y
        STZ winVars+wCount
        STZ winVars+wPin
        STZ winVars+wDirect
        STZ outCount
        STZ depth
        STZ outFailed
        LDA #1
        STA lineStart
        SEC
    }

    // Writes what is in the buffer to the file.
    flush()
    {
        LDA outCount
        if (Z) { return; }
        LDA outBufferL
        STA File.SectorSourceL
        LDA outBufferH
        STA File.SectorSourceH
        LDA outCount
        STA File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        if (NC)
        {
            LDA #1
            STA outFailed
        }
        STZ outCount
    }

    // Finishes the file. Out: C set if every write worked.
    Close()
    {
        LDA lineStart
        if (Z) { NewLine(); }
        flushWin();
        flush();
        LDA #File.Flags.Data
        File.EndSave();
        if (NC) { INC outFailed }
        LDY #240                    // the block (Open)
        LDA [winPtr], Y
        STA ZP.IDXL
        INY
        LDA [winPtr], Y
        STA ZP.IDXH
        Memory.Free();
        LDA outFailed
        if (NZ) { CLC return; }
        SEC
    }

    // Writes the character in A (a line: into the window). Preserves: X, Y
    Char()
    {
        CMP #0x0A
        if (Z) { NewLine(); return; }
        PHY
        LDY winVars+wDirect
        if (NZ) { put(); }
        else
        {
            LDY lineStart
            if (NZ) { startLine(); }
            LDY winVars+wPos            // the character's place in the window
            CPY winVars+wEnd
            if (Z)
            {
                // too long for the window: written as it comes
                PHX
                PHA
                goDirect();
                PLA
                put();
                PLX
            }
            else
            {
                STA [winPtr], Y
                INC winVars+wPos
            }
        }
        PLY
    }

    // A run of a template's characters at A (low), Y (high), up to a '|', '%', line end or 0,
    // into the window at once (as Char would, one by one); a single character through Char where
    // the window is not taking them as they come. Out: A = the characters written
    const byte runSrc  = ZP.M14;            // (M14-M15, M12-M13, M11: no BIOS call while they are used)
    const byte runDst  = ZP.M12;
    const byte runRoom = ZP.M11;
    Run()
    {
        STA runSrc
        STY runSrc+1
        LDY #0
        LDA winVars+wDirect
        ORA lineStart
        if (Z)
        {
            SEC
            LDA winVars+wEnd
            SBC winVars+wPos
            if (NZ)
            {
                STA runRoom
                CLC
                LDA winPtrL
                ADC winVars+wPos
                STA runDst
                LDA winPtrH
                ADC #0
                STA runDst+1
                loop
                {
                    LDA [runSrc], Y
                    if (Z) { break; }
                    CMP #'%'
                    if (Z) { break; }
                    CMP #'|'
                    if (Z) { break; }
                    CMP #0x0A
                    if (Z) { break; }
                    STA [runDst], Y
                    INY
                    CPY runRoom
                    if (Z) { break; }
                }
                TYA
                CLC
                ADC winVars+wPos
                STA winVars+wPos
            }
        }
        TYA
        if (Z)
        {
            LDA [runSrc]                    // one through Char
            Char();
            LDA #1
        }
    }

    // The first character of a line (A, kept): its slot's flags and depth, and where its
    // characters go (wPos, up to wEnd; its sLen is set when it ends, setLen). Munts: Y
    startLine()
    {
        PHA
        STZ lineStart
        LDY winVars+wCount
        LDA winOrd, Y
        INC A
        INC A
        TAY                             // sFlags
        LDA #0
        STA [winPtr], Y
        INY
        LDA depth
        STA [winPtr], Y                 // sDepth
        INY
        INY
        STY winVars+wPos                // sText
        TYA
        CLC
        ADC #maxText
        STA winVars+wEnd
        PLA
    }

    // The line being made: its sLen, from wPos. Munts: A, X, Y
    setLen()
    {
        LDX winVars+wCount
        LDA winOrd, X
        CLC
        ADC #sLen
        TAY
        EOR #0xFF                       // wPos - (sLen's place + 1)
        CLC
        ADC winVars+wPos
        STA [winPtr], Y
    }

    // The line being made goes out as it is (indent and text so far) and the rest as it comes.
    goDirect()
    {
        setLen();
        flushWin();
        LDX winVars+wCount
        LDA winOrd, X
        emitText();
        INC winVars+wDirect
    }

    // Writes A to the buffer. Munts: Y
    put()
    {
        LDY outCount
        STA [outBuffer], Y
        INC outCount
        if (Z) { flushFull(); }  // 256 bytes
    }

    // The buffer holds 256 bytes.
    flushFull()
    {
        LDA outBufferL
        STA File.SectorSourceL
        LDA outBufferH
        STA File.SectorSourceH
        STZ File.TransferLengthL
        LDA #1
        STA File.TransferLengthH
        File.AppendStream();
        if (NC)
        {
            LDA #1
            STA outFailed
        }
        STZ outCount
    }

    // Ends the line: a plain instruction into the window (the rules), anything else after the
    // window. Preserves: X, Y
    NewLine()
    {
        PHX
        PHY
        LDA winVars+wDirect
        ORA lineStart
        if (NZ)
        {
            // written as it came, or an empty line
            STA Touched
            LDA winVars+wDirect
            if (Z) { flushWin(); }
            STZ winVars+wDirect
            LDA #0x0A
            put();
        }
        else
        {
            setLen();                   // X = wCount
            LDY winOrd, X
            parse();
            LDX winVars+wCount
            LDY winOrd, X
            LDA [winPtr], Y             // sKind
            DEC A
            CMP #kTya
            if (C) { STA Touched }      // not LDA .. TYA
            INC A
            if (Z)
            {
                flushWin();
                LDX winVars+wCount
                LDA winOrd, X
                emit();
                // after a branch over it (BVC +2): the next line stays as it is
                LDX winVars+wCount
                LDA winOrd, X
                CLC
                ADC #(sText + 4)
                TAY
                STZ winVars+wPin
                LDA [winPtr], Y
                CMP #'+'
                if (Z) { INC winVars+wPin }
            }
            else
            {
                LDA winVars+wPin
                if (NZ)
                {
                    INY
                    INY
                    LDA [winPtr], Y
                    ORA #fPinned
                    STA [winPtr], Y
                    STZ winVars+wPin
                }
                INC winVars+wCount
                loop
                {
                    rules();
                    if (NC) { break; }
                }
                LDA winVars+wCount
                CMP #(winLines + 1)
                if (C) { emitOldest(); }
            }
        }
        LDA #1
        STA lineStart
        PLY
        PLX
    }

    // ---- the window

    // Writes out every line in the window.
    flushWin()
    {
        loop
        {
            LDA winVars+wCount
            if (Z) { break; }
            emitOldest();
        }
    }

    // Writes out the oldest line and takes it from the window.
    emitOldest()
    {
        LDA winOrd
        emit();
        LDX #0
        delete();
    }

    // Writes the line in slot A and its line end.
    emit()
    {
        emitText();
        LDA #0x0A
        put();
    }

    // Writes the line in slot A: its indent, then its text. Munts: A, X, Y
    emitText()
    {
        CLC
        ADC #sDepth
        TAY
        LDA [winPtr], Y                 // sDepth
        ASL A
        ASL A
        TAX                             // X = the spaces
        INY
        LDA [winPtr], Y                 // sLen
        STA winVars+wE
        INY
        STY winVars+wI                  // sText
        LDY outCount
        loop
        {
            DEX
            if (MI) { break; }
            LDA #' '
            STA [outBuffer], Y
            INY
            if (Z) { flushX(); }
        }
        LDX winVars+wE
        if (NZ)
        {
            textFrom();                     // the text: Y counts in the buffer and the window both
            loop
            {
                LDA [textPtr], Y
                STA [outBuffer], Y
                INY
                if (Z)
                {
                    LDA textPtr             // kept across the flush (the BIOS's scratch), a page on
                    PHA
                    LDA textPtr+1
                    PHA
                    flushX();
                    PLA
                    INC A
                    STA textPtr+1
                    PLA
                    STA textPtr
                }
                DEX
                if (Z) { break; }
            }
        }
        STY outCount
    }

    const byte textPtr = ZP.M14;            // emitText: the window's text less Y (M14-M15)

    // textPtr = winPtr + wI - Y (so that [textPtr], Y is the window's character wI)
    textFrom()
    {
        STY textPtr
        SEC
        LDA winPtrL
        SBC textPtr
        STA textPtr
        LDA winPtrH
        SBC #0
        STA textPtr+1
        CLC
        LDA textPtr
        ADC winVars+wI
        STA textPtr
        if (C) { INC textPtr+1 }
    }

    // The buffer is full (Y went round to 0): to the file. Preserves: X. Out: Y = 0
    flushX()
    {
        PHX
        flushFull();
        PLX
        LDY #0
    }

    // The line in slot Y: its sKind, sMask and fIndirect (fPinned is kept).
    parse()
    {
        STY tA
        LDA #0
        STA [winPtr], Y                 // sKind
        INY
        STA [winPtr], Y                 // sMask
        INY
        LDA [winPtr], Y
        AND #fPinned
        STA [winPtr], Y                 // sFlags
        LDY tA
        INY
        INY
        INY
        INY
        LDA [winPtr], Y                 // sLen
        STA tB
        CMP #3
        if (NC) { return; }
        if (NZ)
        {
            LDY tA
            LDA #(sText + 3)
            textAt();
            CMP #' '
            if (NZ) { return; }
        }
        // its instruction: its first three characters
        LDA tA
        CLC
        ADC #sText
        TAY
        LDA [winPtr], Y
        STA tC0
        INY
        LDA [winPtr], Y
        STA tC1
        INY
        LDA [winPtr], Y
        STA tC2
        LDX #0
        LDY #1                          // the kind
        loop
        {
            LDA kinds, X
            if (Z) { return; }          // not one of them
            CMP tC0
            if (Z)
            {
                LDA kinds+1, X
                CMP tC1
                if (Z)
                {
                    LDA kinds+2, X
                    CMP tC2
                    if (Z) { break; }
                }
            }
            INX
            INX
            INX
            INY
        }
        TYA
        LDY tA
        STA [winPtr], Y                 // sKind = its place + 1
        // its operand
        LDA tB
        CMP #6
        if (NC) { return; }
        LDA #(sText + 4)
        textAt();
        CMP #'['
        if (Z)
        {
            LDY tA
            INY
            INY
            LDA [winPtr], Y
            ORA #fIndirect
            STA [winPtr], Y
            LDA #(sText + 5)
            LDX #0
            matchReg();
            if (Z)
            {
                LDA #(sText + 11)
                textAt();
                CMP #']'
                if (Z) { LDA #0x03 setMask(); }
                return;
            }
            LDA #(sText + 5)
            LDX #7
            matchReg();
            if (Z)
            {
                LDA #(sText + 12)
                textAt();
                CMP #']'
                if (Z) { LDA #0x30 setMask(); }
            }
            return;
        }
        LDA tB
        CMP #11
        if (Z)
        {
            LDA #(sText + 4)
            LDX #0
            matchReg();
            if (Z)
            {
                LDA #(sText + 10)
                bitOf();
            }
            return;
        }
        CMP #12
        if (Z)
        {
            LDA #(sText + 4)
            LDX #7
            matchReg();
            if (Z)
            {
                LDA #(sText + 11)
                bitOf();
                ASL A
                ASL A
                ASL A
                ASL A
                setMask();
            }
        }
    }
    // ---- the rules

    // One rewrite of the window, if one applies (the newest line is the last one). C set if so.
    rules()
    {
        LDX winVars+wCount
        DEX
        STX jPos
        LDA winOrd, X
        STA oN
        LDA winOrd-1, X
        STA oP
        LDA winOrd-2, X
        STA oQ
        // the newest: LDA
        LDY oN
        LDA [winPtr], Y
        CMP #kLda
        if (Z)
        {
            LDY oN
            pinned();
            if (Z)
            {
                ruleLoad();
                if (C) { return; }
            }
        }
        else
        {
            // the newest: a store to a register
            CMP #kSta
            if (Z) { ruleDead(); if (C) { return; } }
            CMP #kStz
            if (Z) { ruleDead(); if (C) { return; } }
        }
        // LDA a, LDA b: the first goes
        LDX #0
        loop
        {
            INX
            CPX winVars+wCount
            if (Z) { CLC return; }
            LDY winOrd, X
            LDA [winPtr], Y
            CMP #kLda
            if (NZ)
            {
                CMP #kPla
                if (NC) { continue; }
                CMP #(kTya + 1)
                if (C) { continue; }
            }
            LDY winOrd-1, X
            LDA [winPtr], Y
            CMP #kLda
            if (NZ) { continue; }
            INY
            INY
            LDA [winPtr], Y
            if (NZ) { continue; }       // pinned or through a pointer
            DEX
            delete();
            SEC
            return;
        }
    }

    // Z set if the line in slot Y is not pinned and its operand is not through a pointer
    pinned()
    {
        INY
        INY
        LDA [winPtr], Y
    }

    // The newest line (oN) is an LDA that may go or change. C set if it did.
    ruleLoad()
    {
        LDA jPos
        if (Z) { CLC return; }
        // STA x, LDA x (A set the flags before the STA): the LDA goes
        // STZ x, LDA x: LDA #0x00
        LDA oP
        STA oJ
        sameOperand();
        if (Z)
        {
            LDY oP
            LDA [winPtr], Y
            CMP #kStz
            if (Z)
            {
                setZero();
                SEC
                return;
            }
            CMP #kSta
            if (Z)
            {
                LDA jPos
                CMP #2
                if (C)
                {
                    LDY oQ
                    LDA [winPtr], Y
                    CMP #kLda
                    if (C)
                    {
                        CMP #(kEor + 1)
                        if (NC)
                        {
                            CMP #kSta
                            if (NZ)
                            {
                                CMP #kStz
                                if (NZ)
                                {
                                    CMP #kPha
                                    if (NZ)
                                    {
                                        LDX jPos
                                        delete();
                                        SEC
                                        return;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        // LDA v, STA a, LDA v: the second LDA goes
        LDA jPos
        CMP #2
        if (C)
        {
            LDY oP
            LDA [winPtr], Y
            CMP #kSta
            if (Z)
            {
                LDY oP
                pinned();
                AND #fIndirect
                if (Z)
                {
                    LDA oQ
                    sameLine();
                    if (Z)
                    {
                        LDX jPos
                        delete();
                        SEC
                        return;
                    }
                }
            }
        }
        // LDA ZP.TOPk: what was stored there
        LDY oN
        INY
        LDA [winPtr], Y
        if (Z) { CLC return; }
        STA tR
        LDX jPos
        loop
        {
            DEX
            if (MI) { CLC return; }
            LDY winOrd, X
            writesTR();
            if (C) { break; }
        }
        LDY winOrd, X
        LDA [winPtr], Y
        CMP #kStz
        if (Z)
        {
            setZero();
            SEC
            return;
        }
        CMP #kSta
        if (NZ) { CLC return; }
        // the load before the STA (only STA, STZ, PHA, CLC, SEC between)
        loop
        {
            DEX
            if (MI) { CLC return; }
            LDY winOrd, X
            LDA [winPtr], Y
            CMP #kLda
            if (Z) { break; }
            CMP #kSta
            if (Z) { continue; }
            CMP #kStz
            if (Z) { continue; }
            CMP #kPha
            if (Z) { continue; }
            CMP #kClc
            if (Z) { continue; }
            CMP #kSec
            if (Z) { continue; }
            CLC
            return;
        }
        STX kPos
        LDY winOrd, X
        STY oK
        pinned();
        AND #fIndirect
        if (NZ) { CLC return; }
        // the source: a constant, a register or a variable (0xNN) nothing has changed since
        LDA oK
        CLC
        ADC #(sText + 4)
        TAY
        LDA [winPtr], Y
        CMP #'#'
        if (NZ)
        {
            LDY oK
            INY
            LDA [winPtr], Y
            STA tR                      // a register's mask, or 0
            if (Z)
            {
                LDA oK
                CLC
                ADC #sLen
                TAY
                LDA [winPtr], Y
                CMP #8
                if (NZ) { CLC return; } // not LDA 0xNN
            }
            LDX kPos
            loop
            {
                INX
                CPX jPos
                if (Z) { break; }
                LDY winOrd, X
                LDA tR
                if (NZ)
                {
                    writesTR();
                    if (C) { CLC return; }
                    continue;
                }
                // a variable: no store through a pointer, no change to it
                STY oJ
                LDA [winPtr], Y
                CMP #kSta
                if (Z)
                {
                    pinned();
                    AND #fIndirect
                    if (NZ) { CLC return; }
                    LDA #kSta
                }
                CMP #kStz+1
                if (C)
                {
                    CMP #kInc
                    if (NC) { continue; }
                    CMP #(kRol + 1)
                    if (C) { continue; }
                }
                CMP #kSta
                if (NC) { continue; }   // LDA
                LDA oK
                sameOperandOf();
                if (Z) { CLC return; }
            }
        }
        // LDA ZP.TOPk becomes the source's LDA
        LDA oK
        sameLine();
        if (Z) { CLC return; }
        LDX #0
        loop
        {
            TXA
            CLC
            ADC oK
            TAY
            LDA [winPtr], Y
            PHA
            TXA
            CLC
            ADC oN
            TAY
            PLA
            CPX #sDepth
            if (NZ)
            {
                CPX #sFlags
                if (NZ) { STA [winPtr], Y }
            }
            INX
            CPX #(sText + maxText)
            if (Z) { break; }
        }
        LDY oN
        parse();
        SEC
    }

    // The newest line (oN) stores to a register: an earlier store to it that nothing read since goes.
    ruleDead()
    {
        LDY oN
        pinned();
        AND #fIndirect
        if (NZ) { CLC return; }
        LDY oN
        INY
        LDA [winPtr], Y
        if (Z) { CLC return; }
        STA tR
        LDX jPos
        loop
        {
            DEX
            if (MI) { CLC return; }
            LDY winOrd, X
            INY
            LDA [winPtr], Y
            AND tR
            if (Z) { continue; }
            LDY winOrd, X
            writesTR();
            if (NC) { CLC return; }     // read
            LDY winOrd, X
            LDA [winPtr], Y
            CMP #kSta
            if (Z) { break; }
            CMP #kStz
            if (Z) { break; }
            CLC
            return;                     // INC ...: read too
        }
        LDY winOrd, X
        pinned();
        if (NZ) { CLC return; }
        delete();
        SEC
    }

    // C set if the line in slot Y stores to (or changes) the register tR, directly
    writesTR()
    {
        STY tA
        INY
        LDA [winPtr], Y
        CMP tR
        if (NZ) { CLC return; }
        INY
        LDA [winPtr], Y
        AND #fIndirect
        if (NZ) { CLC return; }
        LDY tA
        LDA [winPtr], Y
        CMP #kSta
        if (Z) { SEC return; }
        CMP #kStz
        if (Z) { SEC return; }
        CMP #kInc
        if (NC) { CLC return; }
        CMP #(kRol + 1)
        if (C) { CLC return; }
        SEC
    }

    // The newest line (oN) becomes LDA #0x00
    setZero()
    {
        LDA oN
        CLC
        ADC #sLen
        TAY
        LDA #9
        STA [winPtr], Y
        LDX #0
        loop
        {
            INY
            LDA tLdaZero, X
            if (Z) { break; }
            STA [winPtr], Y
            INX
        }
        LDY oN
        parse();
    }

    // Z set if the operands of the lines in slots oN and oJ are the same (not through a pointer)
    sameOperand()
    {
        LDA oN
        sameOperandOf();
    }
    // Z set if the operands of the lines in slots A and oJ are the same (A's not through a pointer)
    sameOperandOf()
    {
        STA tA
        LDY tA
        pinned();
        AND #fIndirect
        if (NZ) { return; }
        LDA #4
        sameFrom();
    }
    // Z set if the lines in slots A and oN are the same text
    sameLine()
    {
        STA tA
        LDA oN
        STA oJ
        LDA #0
        sameFrom();
    }
    // Z set if the texts of slots tA and oJ are the same from character A on
    sameFrom()
    {
        STA tB
        LDA tA
        CLC
        ADC #sLen
        TAY
        LDA [winPtr], Y
        PHA
        LDA oJ
        CLC
        ADC #sLen
        TAY
        PLA
        CMP [winPtr], Y
        if (NZ) { return; }
        CMP tB
        if (Z) { return; }
        if (NC) { LDA #1 return; }
        STA tR
        loop
        {
            LDA tB
            CLC
            ADC #sText
            ADC tA
            TAY
            LDA [winPtr], Y
            PHA
            LDA tB
            CLC
            ADC #sText
            ADC oJ
            TAY
            PLA
            CMP [winPtr], Y
            if (NZ) { return; }
            INC tB
            LDA tB
            CMP tR
            if (Z) { return; }
        }
    }

    // Takes the line at place X out of the window
    delete()
    {
        LDY winOrd, X
        loop
        {
            CPX #winLines
            if (Z) { break; }
            LDA winOrd+1, X
            STA winOrd, X
            INX
        }
        TYA
        STA winOrd, X
        DEC winVars+wCount
    }

    // A = byte A of slot tA. Preserves: X
    textAt()
    {
        CLC
        ADC tA
        TAY
        LDA [winPtr], Y
    }
    // the digit at byte A of slot tA (0-3): its mask set, A = it
    bitOf()
    {
        textAt();
        SEC
        SBC #'0'
        CMP #4
        if (C) { return; }
        TAX
        LDA #1
        loop
        {
            CPX #0
            if (Z) { break; }
            ASL A
            DEX
        }
        PHA
        setMask();
        PLA
    }
    // sMask of slot tA = A
    setMask()
    {
        LDY tA
        INY
        STA [winPtr], Y
    }
    // Z set if "ZP.TOP" (X = 0) or "ZP.NEXT" (X = 7) is at byte A of slot tA
    matchReg()
    {
        STA tR
        loop
        {
            LDA tZpRegs, X
            if (Z) { return; }
            STA tC
            TXA
            AND #7                      // 0..6 within the name
            CLC
            ADC tR
            textAt();
            CMP tC
            if (NZ) { return; }
            INX
        }
    }

    // Writes a space. Preserves: X, Y
    Space()
    {
        LDA #' '
        Char();
    }

    // Writes the string at A (low), Y (high). Preserves: X
    Text()
    {
        STA outTextL
        STY outTextH
        LDY #0
        loop
        {
            LDA [outText], Y
            if (Z) { break; }
            Char();
            INY
        }
    }

    // Writes the string at STR. Preserves: X
    String()
    {
        LDA ZP.STRL
        LDY ZP.STRH
        Text();
    }

    // Writes A as two hexadecimal digits. Preserves: X, Y
    Hex()
    {
        PHA
        LSR A
        LSR A
        LSR A
        LSR A
        digit();
        PLA
        AND #0x0F
        digit();
    }
    digit()
    {
        CMP #10
        if (C) { ADC #('A' - 11) } else { ADC #'0' }
        Char();
    }

    // Writes A as "0x" and two hexadecimal digits. Preserves: X, Y
    Byte()
    {
        PHA
        LDA #'0'
        Char();
        LDA #'x'
        Char();
        PLA
        Hex();
    }

    // Writes A in decimal (0-255). Preserves: X, Y
    Decimal()
    {
        PHY
        PHX
        LDX #0
        loop
        {
            CMP #100
            if (NC) { break; }
            SBC #100
            INX
        }
        STA outTemp
        CPX #0
        if (NZ)
        {
            TXA
            ORA #'0'
            Char();
            LDX #1          // tens are written now, even 0
        }
        LDA outTemp
        LDY #0
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INY
        }
        STA outTemp
        TYA
        if (Z)
        {
            CPX #0
            if (NZ) { LDA #'0' Char(); }
        }
        else
        {
            ORA #'0'
            Char();
        }
        LDA outTemp
        ORA #'0'
        Char();
        PLX
        PLY
    }
}

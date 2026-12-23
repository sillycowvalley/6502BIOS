unit PEdit
{
    // Insert, Delete, Str and Val for pas's programs (Applets/Pascal/Docs/Pas.md#strings), beside
    // PStr, whose Sb they work in. ZP is CZP's; scratch: M8-M11 (0x38-0x3B) beside PStr's. On the
    // board this is /usr/include/pas/pedit.asm.

    const byte len  = 0x38;
    const byte room = 0x39;
    const byte at   = 0x3A;
    const byte take = 0x3B;

    // Insert(Sb, s, i): s at IDX, i in TOP. Past s's end it goes at the end; what does not fit in
    // s's n is cut off
    Insert()
    {
        measure();
        first();
        LDA at
        CMP len
        if (C)
        {
            if (NZ) { LDX len INX STX at }  // past the end: after the last
        }
        LDA PStr.Sb
        if (Z) { return; }
        // the length it gets
        CLC
        ADC len
        if (C) { LDA room }
        CMP room
        if (C) { LDA room }
        STA take
        // the characters from `at` on, up by Sb's length, the last first
        STA [ZP.IDXL]
        CLC
        LDA at
        ADC PStr.Sb
        if (NC)
        {
            STA len                         // where the first of them goes
            LDY take
            loop
            {
                CPY len
                if (NC) { break; }
                PHY
                TYA
                SEC
                SBC PStr.Sb
                TAY
                LDA [ZP.IDXL], Y
                PLY
                STA [ZP.IDXL], Y
                DEY
            }
        }
        // Sb there
        LDX #0
        LDY at
        loop
        {
            CPX PStr.Sb
            if (Z) { break; }
            CPY take
            if (C) { if (NZ) { break; } }   // past the end
            INX
            LDA PStr.Sb, X
            STA [ZP.IDXL], Y
            INY
            if (Z) { break; }
        }
    }

    // Delete(s, i, n): s at IDX, i in ACC, n in TOP
    Delete()
    {
        LDA ZP.TOP1
        if (MI) { return; }
        if (NZ) { LDA #255 STA ZP.TOP0 }
        LDA ZP.TOP0
        STA take
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        measure();
        first();
        LDA at
        CMP len
        if (C) { if (NZ) { return; } }      // past the end
        // no more than there are from i on
        LDA len
        SEC
        SBC at
        INC A
        CMP take
        if (NC) { STA take }
        LDA take
        if (Z) { return; }
        SEC
        LDA len
        SBC take
        STA [ZP.IDXL]                       // the new length
        STA len
        LDY at
        loop
        {
            CPY len
            if (C) { if (NZ) { break; } }
            PHY
            TYA
            CLC
            ADC take
            TAY
            LDA [ZP.IDXL], Y
            PLY
            STA [ZP.IDXL], Y
            INY
            if (Z) { break; }
        }
    }

    // len = the length of s (at IDX), room = its n (the byte before it)
    measure()
    {
        LDA ZP.IDXL
        if (Z) { DEC ZP.IDXH }
        DEC ZP.IDXL
        LDA [ZP.IDXL]
        STA room
        INC ZP.IDXL
        if (Z) { INC ZP.IDXH }
        LDA [ZP.IDXL]
        STA len
    }

    // at = TOP as a place in a string: 1 to 255
    first()
    {
        LDA ZP.TOP0
        LDX ZP.TOP1
        if (MI) { LDA #1 }
        else
        {
            CPX #0
            if (NZ) { LDA #255 }
            CMP #0
            if (Z) { LDA #1 }
        }
        STA at
    }

    // ---- numbers -------------------------------------------------------------

    // Str(x:w, s): x in TOP (a longint), w in PRuntime.Width, s at IDX
    Str()
    {
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        STZ PStr.Sb
        STZ at                              // 1: negative
        LDA ZP.TOP3
        if (MI)
        {
            INC at
            PRuntime.AbsLong();
        }
        // the digits, last first, on the 6502 stack
        LDA at
        STA len                             // the characters: the sign and the digits
        STZ take
        loop
        {
            LDX #32                         // TOP = TOP / 10, the remainder a digit
            LDA #0
            loop
            {
                ASL ZP.TOP0
                ROL ZP.TOP1
                ROL ZP.TOP2
                ROL ZP.TOP3
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC ZP.TOP0
                }
                DEX
                if (Z) { break; }
            }
            ORA #'0'
            PHA
            INC take
            INC len
            LDA ZP.TOP0
            ORA ZP.TOP1
            ORA ZP.TOP2
            ORA ZP.TOP3
            if (Z) { break; }
        }
        loop
        {
            LDA len
            CMP PRuntime.Width
            if (C) { break; }
            LDA #' '
            PStr.AppendChar();
            INC len
        }
        LDA at
        if (NZ)
        {
            LDA #'-'
            PStr.AppendChar();
        }
        loop
        {
            PLA
            PStr.AppendChar();
            DEC take
            if (Z) { break; }
        }
        PLA
        TAY
        PLA
        PStr.Store();
    }

    const byte[] value = { 0, 0, 0, 0 };
    const byte[] code  = { 0 };             // 0, or where in the string it is not a number
    const byte[] base  = { 0 };             // 10 or 16
    const byte[] minus = { 0 };             // 1: negative
    const byte[] place = { 0 };             // the next character

    // Val(Sb, v, code): value and code. [+|-] digits, or $ and hexadecimal digits; no spaces. ValTo
    // then stores v and ValCode the code
    Val()
    {
        LDX #3
        loop
        {
            STZ value, X
            DEX
            if (MI) { break; }
        }
        STZ minus
        STZ len                             // the digits read
        LDA #10
        STA base
        LDX #1
        STX place
        LDA PStr.Sb
        BEQ bad
        LDA PStr.Sb, X
        CMP #'-'
        if (Z) { INC minus INC place }
        else
        {
            CMP #'+'
            if (Z) { INC place }
        }
        LDX place
        DEX
        CPX PStr.Sb
        BCS bad
        INX
        LDA PStr.Sb, X
        CMP #'$'
        if (Z)
        {
            INC place
            LDA #16
            STA base
        }
    digit:
        LDX place
        DEX
        CPX PStr.Sb
        BCS done
        INX
        LDA PStr.Sb, X
        SEC
        SBC #'0'
        CMP #10
        if (C)
        {
            AND #0xDF                       // 'A' - '0' is 0x11, 'a' - '0' 0x31
            CMP #0x11
            BCC bad
            SBC #7
        }
        CMP base
        BCS bad
        PHA
        // value = value * base + the digit
        LDX #3
        loop
        {
            LDA value, X
            STA ZP.NEXT0, X
            STZ value, X
            DEX
            if (MI) { break; }
        }
        LDY base
        loop
        {
            CLC
            LDA value
            ADC ZP.NEXT0
            STA value
            LDA value+1
            ADC ZP.NEXT1
            STA value+1
            LDA value+2
            ADC ZP.NEXT2
            STA value+2
            LDA value+3
            ADC ZP.NEXT3
            STA value+3
            BCS over
            DEY
            if (Z) { break; }
        }
        PLA
        CLC
        ADC value
        STA value
        LDX #1
        loop
        {
            LDA value, X
            ADC #0
            STA value, X
            INX
            TXA
            EOR #4
            if (Z) { break; }
        }
        BCS bad
        INC len
        INC place
        BRA digit
    over:
        PLA
    bad:
        LDA place
        STA code
        return;
    done:
        LDA len
        BEQ bad
        // too big for a longint: at its last digit
        LDA value+3
        if (MI)
        {
            LDA base
            CMP #16
            BEQ fits                        // ($FFFFFFFF is -1)
            LDA value+3
            EOR #0x80
            ORA value+2
            ORA value+1
            ORA value
            BNE wide
            LDA minus
            BNE fits                        // -2147483648
        wide:
            DEC place
            BRA bad
        }
    fits:
        STZ code
    }

    // v (its address in TOP) = the value, if there is one; A = 0: an integer, else a longint
    ValTo()
    {
        LDX code
        if (NZ) { return; }
        LDX #4
        CMP #0
        if (Z)
        {
            LDX #2
            // an integer: to 32767 (-32768), or to $FFFF
            LDA value+2
            ORA value+3
            BNE wide
            LDA value+1
            BPL fits
            LDA base
            CMP #16
            BEQ fits
            LDA minus
            BEQ wide
            LDA value+1
            EOR #0x80
            ORA value
            BEQ fits
        wide:
            LDX place
            DEX
            STX code
            return;
        }
    fits:
        STX len                             // its bytes
        LDA minus
        if (NZ)
        {
            SEC
            LDY #0xFC
            LDX #0
            loop
            {
                LDA #0
                SBC value, X
                STA value, X
                INX
                INY
                if (Z) { break; }
            }
        }
        LDX len
        LDY #0
        loop
        {
            LDA value, Y
            STA [ZP.TOP0], Y
            INY
            DEX
            if (Z) { break; }
        }
    }

    // code's variable (its address in TOP)
    ValCode()
    {
        LDA code
        STA [ZP.TOP0]
        LDA #0
        LDY #1
        STA [ZP.TOP0], Y
    }
}

unit PScale
{
    // Decimal digits and a power of ten made into a real (IEEE single, rounded to nearest): for
    // pas's programs (PRead, PNum) and for pas itself (a constant such as 1.5), so that a number is
    // the same bits wherever it is read. Uses no unit; ZP is CZP's. On the board this is
    // /usr/include/pas/pscale.asm.

    const byte m0   = 0x30;                 // ZP.M0-M4: the value's 40 bits
    const byte m1   = 0x31;
    const byte m2   = 0x32;
    const byte m3   = 0x33;
    const byte m4   = 0x34;
    const byte expL = 0x35;                 // ZP.M5-M6: its exponent, as a real's (signed 16 bits)
    const byte expH = 0x36;
    const byte Ten  = 0x37;                 // ZP.M7: the power of ten (signed)
    const byte copy = 0x38;                 // ZP.M8-M12

    // NEXT = NEXT (unsigned) * 10^Ten as a real: too big is infinity, too small 0
    Make()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA m1, X
            DEX
            if (MI) { break; }
        }
        STZ m0
        LDA ZP.NEXT0
        ORA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z) { return; }
        LDA #(127 + 31)
        STA expL
        STZ expH
        loop
        {
            // the top bit up to bit 39
            loop
            {
                LDA m4
                if (MI) { break; }
                ASL m0
                ROL m1
                ROL m2
                ROL m3
                ROL m4
                LDA expL
                if (Z) { DEC expH }
                DEC expL
            }
            LDA Ten
            if (Z) { break; }
            if (MI) { tenth(); }
            else    { tenTimes(); }
        }
        // to 24 bits: a half to even
        ASL m1
        if (C)
        {
            LDA m1
            ORA m0
            if (Z)
            {
                LDA m2
                LSR A
            }
            if (C)
            {
                INC m2
                if (Z)
                {
                    INC m3
                    if (Z)
                    {
                        INC m4
                        if (Z)
                        {
                            LDA #0x80
                            STA m4
                            INC expL
                            if (Z) { INC expH }
                        }
                    }
                }
            }
        }
        LDA expH
        if (NZ)
        {
            if (MI) { LDA #0 }
            else    { LDA #0xFF }
            STA expL
        }
        LDA expL
        if (NZ)
        {
            CMP #0xFF
            if (NZ)
            {
                LSR A
                STA ZP.NEXT3
                LDA m4
                AND #0x7F
                if (C) { ORA #0x80 }
                STA ZP.NEXT2
                LDA m3
                STA ZP.NEXT1
                LDA m2
                STA ZP.NEXT0
                return;
            }
        }
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        LDX #0
        CMP #0
        if (NZ) { LDX #0x80 LDA #0x7F }     // infinity
        STX ZP.NEXT2
        STA ZP.NEXT3
    }

    // the value / 10: / 5 here, / 2 in its exponent
    tenth()
    {
        INC Ten
        LDA expL
        if (Z) { DEC expH }
        DEC expL
        LDX #40
        LDA #0
        loop
        {
            ASL m0
            ROL m1
            ROL m2
            ROL m3
            ROL m4
            ROL A
            CMP #5
            if (C)
            {
                SBC #5
                INC m0
            }
            DEX
            if (Z) { break; }
        }
    }

    // the value * 10: + a quarter of it, * 8 in its exponent
    tenTimes()
    {
        DEC Ten
        LDX #4
        loop
        {
            LDA m0, X
            STA copy, X
            DEX
            if (MI) { break; }
        }
        LDY #2
        loop
        {
            LSR copy+4
            ROR copy+3
            ROR copy+2
            ROR copy+1
            ROR copy
            DEY
            if (Z) { break; }
        }
        CLC
        LDA m0
        ADC copy
        STA m0
        LDA m1
        ADC copy+1
        STA m1
        LDA m2
        ADC copy+2
        STA m2
        LDA m3
        ADC copy+3
        STA m3
        LDA m4
        ADC copy+4
        STA m4
        LDA #3
        if (C)
        {
            ROR m4
            ROR m3
            ROR m2
            ROR m1
            ROR m0
            LDA #4
        }
        CLC
        ADC expL
        STA expL
        if (C) { INC expH }
    }
}

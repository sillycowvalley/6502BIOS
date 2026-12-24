unit PMath
{
    // Round, Int, Frac and Sqrt for pas's programs (Applets/Pascal/Docs/Pas.md): a real in TOP.
    // Uses PReal and CFloat beside it; scratch: M0-M17. On the board this is
    // /usr/include/pas/pmath.asm.

    const byte rem  = 0x30;                 // ZP.M0-M3: Sqrt's remainder
    const byte root = 0x34;                 // ZP.M4-M7: and root
    const byte next = 0x38;                 // ZP.M8-M11: what is taken off
    const byte left = 0x3C;                 // ZP.M12-M15: what would be left

    // TOP0-1 = the real in TOP to the nearest integer, a half away from zero (its low 16 bits)
    Round()
    {
        LDA ZP.TOP3
        PHA
        AND #0x7F
        STA ZP.TOP3
        CLC                                 // twice it, truncated, + 1, halved: no real is
        LDA ZP.TOP2                         // rounded on the way
        ADC #0x80
        STA ZP.TOP2
        if (C) { INC ZP.TOP3 }
        PReal.Trunc();
        INC ZP.TOP0
        if (Z)
        {
            INC ZP.TOP1
            if (Z) { INC ZP.TOP2 }
        }
        LSR ZP.TOP2
        ROR ZP.TOP1
        ROR ZP.TOP0
        PLA
        if (PL) { return; }
        SEC
        LDA #0
        SBC ZP.TOP0
        STA ZP.TOP0
        LDA #0
        SBC ZP.TOP1
        STA ZP.TOP1
    }

    // TOP = the real in TOP without its fraction
    Int()
    {
        LDA ZP.TOP2
        ASL A
        LDA ZP.TOP3
        ROL A                               // its exponent
        CMP #127
        if (NC)
        {
            STZ ZP.TOP0                     // below 1: 0
            STZ ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
            return;
        }
        CMP #150
        if (C) { return; }                  // no bits below 1
        STA rem
        SEC
        LDA #150
        SBC rem                             // the fraction's bits: 1 to 23
        LDX #0
        loop
        {
            CMP #8
            if (NC) { break; }
            STZ ZP.TOP0, X
            INX
            SBC #8
        }
        TAY
        LDA #0xFF
        loop
        {
            CPY #0
            if (Z) { break; }
            ASL A
            DEY
        }
        AND ZP.TOP0, X
        STA ZP.TOP0, X
    }

    // TOP = the fraction of the real in TOP, with its sign
    Frac()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        Int();
        CFloat.Sub();
    }

    // TOP = the square root of the real in TOP, rounded to nearest: 0's is 0, a negative
    // number's is no number (written as nan)
    Sqrt()
    {
        LDA ZP.TOP2
        ASL A
        LDA ZP.TOP3
        ROL A                               // its exponent (C: its sign)
        if (Z)
        {
            STZ ZP.TOP0
            STZ ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
            return;
        }
        if (C)
        {
            LDA #0x7F
            STA ZP.TOP3
            LDA #0xC0
            STA ZP.TOP2
            return;
        }
        CMP #0xFF
        if (Z) { return; }                  // infinity, no number
        PHA
        // the mantissa at the top of 32 bits, halved if the exponent's power of two is even
        LSR A
        LDA ZP.TOP2
        ORA #0x80
        STA ZP.TOP3
        LDA ZP.TOP1
        STA ZP.TOP2
        LDA ZP.TOP0
        STA ZP.TOP1
        STZ ZP.TOP0
        if (C)
        {
            LSR ZP.TOP3
            ROR ZP.TOP2
            ROR ZP.TOP1
            ROR ZP.TOP0
        }
        LDX #7
        loop
        {
            STZ rem, X
            DEX
            if (MI) { break; }
        }
        LDY #25                             // the root's bits: 24 and one to round by
        loop
        {
            twoBits();
            ASL root
            ROL root+1
            ROL root+2
            ROL root+3
            // next = root * 2 + 1
            SEC
            LDA root
            ROL A
            STA next
            LDA root+1
            ROL A
            STA next+1
            LDA root+2
            ROL A
            STA next+2
            LDA root+3
            ROL A
            STA next+3
            SEC
            LDA rem
            SBC next
            STA left
            LDA rem+1
            SBC next+1
            STA left+1
            LDA rem+2
            SBC next+2
            STA left+2
            LDA rem+3
            SBC next+3
            if (C)
            {
                STA rem+3
                LDA left+2
                STA rem+2
                LDA left+1
                STA rem+1
                LDA left
                STA rem
                INC root
            }
            DEY
            if (Z) { break; }
        }
        // rounded (never a half: the last bit's square would be odd)
        INC root
        if (Z)
        {
            INC root+1
            if (Z)
            {
                INC root+2
                if (Z) { INC root+3 }
            }
        }
        LSR root+3
        ROR root+2
        ROR root+1
        ROR root
        // with the exponent (e + 127) / 2: less 1, for the mantissa's top bit is added to it
        PLA
        CLC
        ADC #127
        ROR A
        DEC A
        LSR A
        TAY
        LDA #0
        ROR A
        CLC
        ADC root+2
        STA ZP.TOP2
        TYA
        ADC root+3
        STA ZP.TOP3
        LDA root+1
        STA ZP.TOP1
        LDA root
        STA ZP.TOP0
    }

    // rem = rem * 4 + the next two bits of TOP
    twoBits()
    {
        LDX #2
        loop
        {
            ASL ZP.TOP0
            ROL ZP.TOP1
            ROL ZP.TOP2
            ROL ZP.TOP3
            ROL rem
            ROL rem+1
            ROL rem+2
            ROL rem+3
            DEX
            if (Z) { break; }
        }
    }
}

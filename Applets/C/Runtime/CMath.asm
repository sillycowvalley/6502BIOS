unit CMath
{
    // The C runtime's multiply, divide and remainder (Applets/C/Docs/CC.md): TOP = NEXT op TOP.
    uses "CZP"

    const byte crtR0   = 0x5F;           // Mul16's product, divide's remainder
    const byte crtR1   = 0x60;
    const byte crtSign = 0x61;           // the signs

    // TOP = NEXT * TOP for longs (the low 32 bits, the same signed or not): shift and add
    // while the multiplier (TOP) has bits left. Uses M0..M3.
    Mul32()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.M0, X
            STZ ZP.NEXT0, X             // NEXT = the product
            DEX
            if (MI) { break; }
        }
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            ORA ZP.TOP2
            ORA ZP.TOP3
            if (Z) { break; }
            LSR ZP.TOP3
            ROR ZP.TOP2
            ROR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDX #0                  // NEXT += M0..M3 (TXA EOR keeps the carry)
                loop
                {
                    LDA ZP.NEXT0, X
                    ADC ZP.M0, X
                    STA ZP.NEXT0, X
                    INX
                    TXA
                    EOR #4
                    if (Z) { break; }
                }
            }
            ASL ZP.M0
            ROL ZP.M1
            ROL ZP.M2
            ROL ZP.M3
        }
        nextToTop();
    }

    // TOP = NEXT / TOP for longs, toward zero. By 0: C clear (DivisionByZero), TOP = NEXT.
    Div32()
    {
        divide32();
        if (C)
        {
            LDA crtSign
            AND #0x01                   // the signs differ
            if (NZ) { LDX #ZP.NEXT0 negate32(); }
        }
        nextToTop();
    }

    // TOP = NEXT % TOP for longs, with the sign of NEXT. By 0: C clear (DivisionByZero), TOP = NEXT.
    Mod32()
    {
        divide32();
        if (C)
        {
            LDX #3
            loop
            {
                LDA ZP.M0, X
                STA ZP.NEXT0, X
                DEX
                if (MI) { break; }
            }
            LDA crtSign                 // NEXT was negative
            if (MI) { LDX #ZP.NEXT0 negate32(); }
        }
        nextToTop();
    }

    // NEXT = |NEXT| / |TOP|, M0..M3 = the remainder, crtSign as signs() sets it. Uses M0..M8.
    // C clear (DivisionByZero) if TOP = 0.
    divide32()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (Z)
        {
            LDA #0x30                   // ErrorID.DivisionByZero
            STA ZP.LastError
            CLC
            return;
        }
        STZ crtSign
        LDA ZP.NEXT3
        if (MI)
        {
            LDA #0x81
            STA crtSign
            LDX #ZP.NEXT0
            negate32();
        }
        LDA ZP.TOP3
        if (MI)
        {
            LDA crtSign
            EOR #0x01
            STA crtSign
            LDX #ZP.TOP0
            negate32();
        }
        STZ ZP.M0
        STZ ZP.M1
        STZ ZP.M2
        STZ ZP.M3
        LDA #32
        STA ZP.M8
        loop
        {
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            ROL ZP.M0
            ROL ZP.M1
            ROL ZP.M2
            ROL ZP.M3
            LDX #0                      // M4..M7 = the remainder - TOP
            SEC
            loop
            {
                LDA ZP.M0, X
                SBC ZP.TOP0, X
                STA ZP.M4, X
                INX
                TXA
                EOR #4
                if (Z) { break; }
            }
            if (C)
            {
                LDX #3
                loop
                {
                    LDA ZP.M4, X
                    STA ZP.M0, X
                    DEX
                    if (MI) { break; }
                }
                INC ZP.NEXT0
            }
            DEC ZP.M8
            if (Z) { break; }
        }
        SEC
    }

    // negates the long at zero page address X. Uses Y.
    negate32()
    {
        SEC
        LDY #4
        loop
        {
            LDA #0
            SBC 0x00, X
            STA 0x00, X
            INX
            DEY
            if (Z) { break; }
        }
    }

    // TOP0-1 = NEXT0-1 * TOP0-1 for ints (the low 16 bits). Works on the sizes, the smaller
    // one as the multiplier, so its loop runs once for each of that one's bits.
    Mul16()
    {
        signs();
        LDA ZP.TOP1
        CMP ZP.NEXT1
        if (Z)
        {
            LDA ZP.TOP0
            CMP ZP.NEXT0
        }
        if (C)
        {
            // TOP >= NEXT: swap them
            LDX ZP.TOP0
            LDY ZP.TOP1
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            STX ZP.NEXT0
            STY ZP.NEXT1
        }
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // both under 256: 8 x 8 bits, the product's low byte shifted into TOP0
            LDA #0
            LDX #8
            LSR ZP.TOP0
            loop
            {
                if (C)
                {
                    CLC
                    ADC ZP.NEXT0
                }
                ROR A
                ROR ZP.TOP0
                DEX
                if (Z) { break; }
            }
            STA ZP.TOP1
            LDA crtSign
            AND #0x01               // the signs differ
            if (NZ) { negateTop(); }
            return;
        }
        STZ crtR0
        STZ crtR1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }       // no more bits
            LSR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA crtR0
                ADC ZP.NEXT0
                STA crtR0
                LDA crtR1
                ADC ZP.NEXT1
                STA crtR1
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
        }
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
        LDA crtSign
        AND #0x01               // the signs differ
        if (NZ) { negateTop(); }
    }

    // TOP0-1 = NEXT0-1 / TOP0-1 for ints, toward zero
    Div16()
    {
        signs();
        divide();
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA crtSign
        AND #0x01               // the signs differ
        if (NZ) { negateTop(); }
    }

    // TOP0-1 = NEXT0-1 % TOP0-1 for ints, with the sign of NEXT
    Mod16()
    {
        signs();
        divide();
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
        LDA crtSign
        AND #0x80               // NEXT was negative
        if (NZ) { negateTop(); }
    }

    // crtSign: bit 7 NEXT was negative, bit 0 the signs differ; NEXT and TOP made positive
    signs()
    {
        STZ crtSign
        LDA ZP.NEXT1
        if (MI)
        {
            LDA #0x81
            STA crtSign
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
        }
        LDA ZP.TOP1
        if (MI)
        {
            LDA crtSign
            EOR #0x01
            STA crtSign
            negateTop();
        }
    }

    negateTop()
    {
        SEC
        LDA #0
        SBC ZP.TOP0
        STA ZP.TOP0
        LDA #0
        SBC ZP.TOP1
        STA ZP.TOP1
    }

    // NEXT0-1 = NEXT0-1 / TOP0-1, crtR0-1 = the remainder (unsigned)
    divide()
    {
        LDA ZP.TOP1
        if (Z)
        {
            // a divisor under 256: the remainder fits in A (and C for its 9th bit)
            LDX #16
            LDA ZP.NEXT1
            if (Z)
            {
                LDA ZP.NEXT0
                STA ZP.NEXT1
                STZ ZP.NEXT0
                LDX #8
            }
            LDA #0
            loop
            {
                ASL ZP.NEXT0
                ROL ZP.NEXT1
                ROL A
                if (C)
                {
                    SBC ZP.TOP0         // (C set: no borrow in)
                    INC ZP.NEXT0
                }
                else
                {
                    CMP ZP.TOP0
                    if (C)
                    {
                        SBC ZP.TOP0
                        INC ZP.NEXT0
                    }
                }
                DEX
                if (Z) { break; }
            }
            STA crtR0
            STZ crtR1
            return;
        }
        STZ crtR0
        STZ crtR1
        LDX #16
        LDA ZP.NEXT1
        if (Z)
        {
            // under 256: its high byte's 8 steps would only shift zeros
            LDA ZP.NEXT0
            STA ZP.NEXT1
            STZ ZP.NEXT0
            LDX #8
        }
        loop
        {
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL crtR0
            ROL crtR1
            SEC
            LDA crtR0
            SBC ZP.TOP0
            TAY
            LDA crtR1
            SBC ZP.TOP1
            if (C)
            {
                STA crtR1
                STY crtR0
                INC ZP.NEXT0
            }
            DEX
            if (Z) { break; }
        }
    }

    nextToTop()
    {
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA ZP.NEXT2
        STA ZP.TOP2
        LDA ZP.NEXT3
        STA ZP.TOP3
    }
}

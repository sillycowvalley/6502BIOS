unit CMath
{
    // The C runtime's int multiply, divide and remainder (Applets/C/Docs/CC.md): TOP = NEXT op
    // TOP. The long ones are CMath32.
    uses "CZP"

    const byte crtR0   = 0x5F;           // Mul16's product, divide's remainder
    const byte crtR1   = 0x60;

    // TOP0-1 = NEXT0-1 * TOP0-1 for ints (the low 16 bits): the sizes multiplied (Mul16U),
    // the product negated if the signs differ
    Mul16()
    {
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            LDA ZP.TOP1
            if (MI)
            {
                SEC
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
                Mul16U();
                return;
            }
            Mul16U();
            negateTop();
            return;
        }
        LDA ZP.TOP1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.TOP0
            STA ZP.TOP0
            LDA #0
            SBC ZP.TOP1
            STA ZP.TOP1
            Mul16U();
            negateTop();
            return;
        }
        Mul16U();
    }

    // TOP0-1 = NEXT0-1 * TOP0-1, unsigned (the low 16 bits, the same as for ints): what cc calls
    // when both are known not negative. Two bytes: 8 x 8 bits, unrolled; else the smaller one as
    // the multiplier, so its loop runs once for each of that one's bits.
    Mul16U()
    {
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // 8 x 8 bits: the product's low byte shifted into TOP0 as its bits shift out
            LSR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }     // (A = 0)
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            STA ZP.TOP1
            return;
        }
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
    }

    // TOP0-1 = NEXT0-1 / TOP0-1 for ints, toward zero: the sizes divided (Div16U), the
    // quotient negated if the signs differ
    Div16()
    {
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            LDA ZP.TOP1
            if (MI)
            {
                negateTop();
                Div16U();
                return;
            }
            Div16U();
            negateTop();
            return;
        }
        LDA ZP.TOP1
        if (MI)
        {
            negateTop();
            Div16U();
            negateTop();
            return;
        }
        Div16U();
    }

    // TOP0-1 = TOP0-1 / AY for ints (A the divisor's low byte, Y its high): Div16 for a dividend
    // cc worked out in TOP, so that it does not have to be moved to NEXT first. Mod16T, Div16UT
    // and Mod16UT the same for Mod16, Div16U and Mod16U.
    Div16T()
    {
        LDX ZP.TOP0
        STX ZP.NEXT0
        LDX ZP.TOP1
        STX ZP.NEXT1
        STA ZP.TOP0
        STY ZP.TOP1             // (N: the dividend's sign still)
        if (PL)
        {
            TYA
            if (PL) { Div16U(); return; }
        }
        Div16();
    }

    Mod16T()
    {
        LDX ZP.TOP0
        STX ZP.NEXT0
        LDX ZP.TOP1
        STX ZP.NEXT1
        STA ZP.TOP0
        STY ZP.TOP1
        if (PL)
        {
            TYA
            if (PL) { Mod16U(); return; }
        }
        Mod16();
    }

    Div16UT()
    {
        LDX ZP.TOP0
        STX ZP.NEXT0
        LDX ZP.TOP1
        STX ZP.NEXT1
        STA ZP.TOP0
        STY ZP.TOP1
        Div16U();
    }

    Mod16UT()
    {
        LDX ZP.TOP0
        STX ZP.NEXT0
        LDX ZP.TOP1
        STX ZP.NEXT1
        STA ZP.TOP0
        STY ZP.TOP1
        Mod16U();
    }

    // TOP0-1 = NEXT0-1 % TOP0-1 for ints, with the sign of NEXT: the sizes' remainder (Mod16U),
    // negated if NEXT was negative
    Mod16()
    {
        LDA ZP.TOP1
        if (MI) { negateTop(); }
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            Mod16U();
            negateTop();
            return;
        }
        Mod16U();
    }

    // TOP0-1 = NEXT0-1 % TOP0-1, unsigned: what cc calls when both are known not negative
    Mod16U()
    {
        Div16U();
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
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

    // TOP0-1 = NEXT0-1 / TOP0-1, unsigned: what cc calls when both are known not negative.
    // crtR0-1 = the remainder. Shift and subtract, a pass for each quotient bit that can be set,
    // the quotient shifted into NEXT as the dividend shifts out.
    Div16U()
    {
        LDA ZP.TOP1
        if (Z)
        {
            // a divisor under 256: the high byte's passes if it is not under the divisor (else
            // it starts the remainder), then the low byte's, the remainder in A
            LDA ZP.NEXT1
            if (NZ)
            {
                CMP ZP.TOP0
                if (C)
                {
                    LDA #0
                    LDX #1
                    dividePasses();
                }
                else
                {
                    STZ ZP.NEXT1
                }
            }
            BIT ZP.TOP0
            if (MI)
            {
                LDX #0
                dividePasses();
                STA crtR0
                STZ crtR1
                quotient();
                return;
            }
            // a divisor under 128: the low byte's passes unrolled (see dividePasses)
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            STA crtR0
            STZ crtR1
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            return;
        }
        // a divisor of 256 or more: a quotient under 256, 8 passes with the remainder starting
        // as the dividend's high byte. While the remainder is under 128, a pass cannot reach the
        // divisor (the shift keeps it under 256): only the shift.
        LDA ZP.NEXT1
        STZ ZP.NEXT1
        STZ crtR1
        if (Z)
        {
            // a dividend under 256: the quotient is 0
            LDA ZP.NEXT0
            STA crtR0
            STZ ZP.TOP0
            STZ ZP.TOP1
            return;
        }
        LDX #8
        loop
        {
            CMP #0x80
            if (C) { break; }
            ASL ZP.NEXT0
            ROL A
            DEX
            if (Z) { break; }
        }
        STA crtR0
        CPX #0
        if (NZ)
        {
            loop
            {
                ASL ZP.NEXT0
                ROL crtR0
                ROL crtR1
                LDA crtR1
                CMP ZP.TOP1
                if (C)
                {
                    // the high bytes do not rule it out
                    LDA crtR0
                    SBC ZP.TOP0             // (C set)
                    TAY
                    LDA crtR1
                    SBC ZP.TOP1
                    if (C)
                    {
                        STA crtR1
                        STY crtR0
                        INC ZP.NEXT0
                    }
                }
                DEX
                if (Z) { break; }
            }
        }
        quotient();
    }

    // TOP0-1 = the quotient (NEXT0-1)
    quotient()
    {
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
    }

    // NEXT's byte X = itself / TOP0 (a divisor under 256), with the remainder A (under TOP0)
    // coming in and going out: 8 passes, each quotient bit shifted in as a dividend bit shifts
    // out (the first shifts in C, which the last shifts out), the remainder 9 bits at most.
    // Munts: Y
    dividePasses()
    {
        LDY #8
        loop
        {
            ROL ZP.NEXT0, X
            ROL A
            if (C)
            {
                SBC ZP.TOP0             // (C set: no borrow in) 9 bits: past the divisor
                SEC                     // a quotient bit
            }
            else
            {
                CMP ZP.TOP0
                if (C) { SBC ZP.TOP0 }  // C stays set: a quotient bit
            }
            DEY
            if (Z) { break; }
        }
        ROL ZP.NEXT0, X
    }
}

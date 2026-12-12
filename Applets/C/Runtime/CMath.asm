unit CMath
{
    // The C runtime's multiply, divide and remainder (Applets/C/Docs/CC.md): TOP = NEXT op TOP.
    uses "CZP"

    const byte sysLongMul = 0x38;
    const byte sysLongDiv = 0x3A;
    const byte sysLongMod = 0x3C;

    const byte crtR0   = 0x5F;           // Mul16's product, divide's remainder
    const byte crtR1   = 0x60;
    const byte crtSign = 0x61;           // the signs

    // TOP = NEXT op TOP for longs (Long's results are in NEXT)
    Mul32() { LDX #sysLongMul bios(); nextToTop(); }

    Div32() { LDX #sysLongDiv bios(); nextToTop(); }

    Mod32() { LDX #sysLongMod bios(); nextToTop(); }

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

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

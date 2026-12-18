unit CShift
{
    // The C runtime's << and >> by a variable (Applets/C/Docs/CC.md): TOP =
    // NEXT shifted by TOP0 (cc writes a shift by a constant inline). Whole bytes at
    // once, then a bit at a time. A count past the type's bits gives 0 (or -1 for a negative
    // value shifted right); a negative count is not defined, as in C. A program without such
    // a shift does not read this unit.
    uses "CZP"

    // TOP0-1 = NEXT0-1 << TOP0, for an int
    Shl16()
    {
        LDX ZP.TOP0
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        CPX #8
        if (C)
        {
            TXA
            SBC #8
            TAX
            LDA ZP.NEXT0
            STZ ZP.TOP0
        }
        loop
        {
            CPX #0
            if (Z) { break; }
            ASL ZP.TOP0
            ROL A
            DEX
        }
        STA ZP.TOP1
    }

    // TOP0-1 = NEXT0-1 >> TOP0 for an int: arithmetic (the sign comes in at the top)
    Shr16()
    {
        LDY ZP.NEXT1
        shr16();
    }

    // TOP0-1 = NEXT0-1 >> TOP0, logical (0 comes in at the top): for a char*
    Shr16U()
    {
        LDY #0
        shr16();
    }

    // Shr16 and Shr16U: Y = what bit 7 brings in (as CPY #0x80 sets C)
    shr16()
    {
        LDX ZP.TOP0
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        CPX #8
        if (C)
        {
            STA ZP.TOP0
            TXA
            SBC #8
            TAX
            LDA #0
            CPY #0x80
            if (C) { LDA #0xFF }
        }
        loop
        {
            CPX #0
            if (Z) { break; }
            CPY #0x80
            ROR A
            ROR ZP.TOP0
            DEX
        }
        STA ZP.TOP1
    }

    // TOP0-3 = NEXT0-3 << TOP0, for a long
    Shl()
    {
        LDX ZP.TOP0
        nextToTop();
        loop
        {
            CPX #8
            if (NC) { break; }
            LDA ZP.TOP2
            STA ZP.TOP3
            LDA ZP.TOP1
            STA ZP.TOP2
            LDA ZP.TOP0
            STA ZP.TOP1
            STZ ZP.TOP0
            TXA
            SBC #8
            TAX
        }
        loop
        {
            CPX #0
            if (Z) { break; }
            ASL ZP.TOP0
            ROL ZP.TOP1
            ROL ZP.TOP2
            ROL ZP.TOP3
            DEX
        }
    }

    // TOP0-3 = NEXT0-3 >> TOP0 for a long: arithmetic
    Shr()
    {
        LDX ZP.TOP0
        nextToTop();
        LDY #0
        LDA ZP.TOP3
        if (MI) { LDY #0xFF }           // the sign
        loop
        {
            CPX #8
            if (NC) { break; }
            LDA ZP.TOP1
            STA ZP.TOP0
            LDA ZP.TOP2
            STA ZP.TOP1
            LDA ZP.TOP3
            STA ZP.TOP2
            STY ZP.TOP3
            TXA
            SBC #8
            TAX
        }
        loop
        {
            CPX #0
            if (Z) { break; }
            CPY #0x80
            ROR ZP.TOP3
            ROR ZP.TOP2
            ROR ZP.TOP1
            ROR ZP.TOP0
            DEX
        }
    }

    // TOP0-3 = NEXT0-3
    nextToTop()
    {
        LDY #3
        loop
        {
            LDA ZP.NEXT0, Y
            STA ZP.TOP0, Y
            DEY
            if (MI) { break; }
        }
    }
}

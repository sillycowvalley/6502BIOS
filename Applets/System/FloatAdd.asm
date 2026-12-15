unit FloatAdd
{
    // A faster Float.AddTo and SubTo (CFloat's), apart to keep Float small enough for mku. Uses
    // Float (RoundPack, and its Add for infinity and NaN: x + 0, 0 + y and 0 + 0 are here) and ZP's
    // TOP, NEXT and M0-M17.
    uses "Float"


    // NEXT = NEXT + TOP, as Float.Add
    Add()
    {
        LDX #0
        AddTo();
    }

    // NEXT = NEXT - TOP, as Float.Sub
    Sub()
    {
        LDX #0
        SubTo();
    }

    // X = 0 (NEXT) or Float.ToTop (TOP): that one = NEXT + TOP, as Float.AddTo
    AddTo()
    {
        LDA #0
        addSigned();
    }

    // X = 0 (NEXT) or Float.ToTop (TOP): that one = NEXT - TOP, as Float.SubTo
    SubTo()
    {
        LDA #0x80
        addSigned();
    }

    // aExp, bExp (only aExp if C) as Float's unpackExps; C set if a or b is zero, denormal, infinite
    // or NaN (exponent 0x00 or 0xFF)
    expsSpecial() inline
    {
        LDA ZP.NEXT2
        ASL A
        LDA ZP.NEXT3
        ROL A
        STA Float.aExp
        DEC A
        CMP #0xFE
        if (NC)
        {
            LDA ZP.TOP2
            ASL A
            LDA ZP.TOP3
            ROL A
            STA Float.bExp
            DEC A
            CMP #0xFE
        }
    }


    // the float at dest = the one at Y with A for its top byte. C set
    copyOut()
    {
        LDX Float.dest
        STA ZP.NEXT3, X
        LDA 0x0002, Y
        STA ZP.NEXT2, X
        LDA 0x0001, Y
        STA ZP.NEXT1, X
        LDA 0x0000, Y
        STA ZP.NEXT0, X
        SEC
    }

    // addSigned's zero, infinity and NaN operands: x + 0, 0 + y and 0 + 0 here, the rest by Float
    addSpecial()
    {
        LDA ZP.TOP2             // bExp (expsSpecial left it out if a is special)
        ASL A
        LDA ZP.TOP3
        ROL A
        STA Float.bExp
        LDA Float.bExp                // x + 0 = x (a zero or a denormal counts as 0)
        if (Z)
        {
            LDX Float.aExp
            DEX
            CPX #0xFE
            if (NC)
            {
                LDY # ZP.NEXT0
                LDA ZP.NEXT3
                copyOut();
                return;
            }
            LDA Float.aExp
            if (Z)
            {
                LDA ZP.NEXT3    // 0 + 0: -0 only if both are -0 (as Float)
                AND Float.bSign
                AND #0x80
                Float.resultZero();
                return;
            }
        }
        LDA Float.aExp                // 0 + y = y (its sign as added)
        if (Z)
        {
            LDX Float.bExp
            DEX
            CPX #0xFE
            if (NC)
            {
                LDY # ZP.TOP0
                LDA Float.bSign
                copyOut();
                return;
            }
        }
        LDX Float.dest                // the rest as Float does it
        LDA Float.bSign
        EOR ZP.TOP3
        AND #0x80
        if (Z)
        {
            Float.AddTo();
            return;
        }
        Float.SubTo();
    }

    // the float at dest (X) = NEXT + TOP with TOP's sign flipped by A (0x80 to subtract)
    addSigned()
    {
        STX Float.dest
        EOR ZP.TOP3
        STA Float.bSign               // (bit 7: b's sign)
        expsSpecial();
        if (C)
        {
            addSpecial();
            return;
        }
        LDA Float.bSign
        EOR ZP.NEXT3
        STA Float.bSign               // bit 7: the signs differ (the sizes subtract)
        LDA ZP.NEXT3
        AND #0x80
        STA Float.aSign
        STZ Float.expH
        STZ Float.bGuard
        SEC                     // a = the one with the larger exponent
        LDA Float.aExp
        SBC Float.bExp
        if (C)
        {
            TAX                 // X = the exponent difference
            LDA Float.aExp
            STA Float.expL
            LDA ZP.NEXT0
            STA Float.aMant0
            LDA ZP.NEXT1
            STA Float.aMant1
            LDA ZP.NEXT2
            ORA #0x80
            STA Float.aMant2
            LDA ZP.TOP0
            STA Float.bMant0
            LDA ZP.TOP1
            STA Float.bMant1
            LDA ZP.TOP2
            ORA #0x80
            STA Float.bMant2
        }
        else
        {
            EOR #0xFF           // C is clear: bExp - aExp
            ADC #1
            TAX
            LDA Float.bExp
            STA Float.expL
            LDA Float.aSign           // a is TOP
            EOR Float.bSign
            AND #0x80
            STA Float.aSign
            LDA ZP.TOP0
            STA Float.aMant0
            LDA ZP.TOP1
            STA Float.aMant1
            LDA ZP.TOP2
            ORA #0x80
            STA Float.aMant2
            LDA ZP.NEXT0
            STA Float.bMant0
            LDA ZP.NEXT1
            STA Float.bMant1
            LDA ZP.NEXT2
            ORA #0x80
            STA Float.bMant2
        }
        CPX #8
        if (C)
        {
            CPX #26
            if (C)
            {
                STZ Float.aGuard
                Float.RoundPack();    // b is too small to matter
                return;
            }
            loop                // whole bytes first: guard = mant0, sticky kept in bit 0
            {
                CPX #8
                if (NC) { break; }
                LDA Float.bGuard
                if (NZ) { LDA #1 }  // what falls off the guard is only sticky
                ORA Float.bMant0
                STA Float.bGuard
                LDA Float.bMant1
                STA Float.bMant0
                LDA Float.bMant2
                STA Float.bMant1
                STZ Float.bMant2
                TXA
                SBC #8          // C is set (X >= 8)
                TAX
            }
            CPX #0
            if (NZ)
            {
                LDA Float.bGuard      // then bits, the guard in A
                loop
                {
                    LSR Float.bMant2
                    ROR Float.bMant1
                    ROR Float.bMant0
                    ROR A
                    if (C) { ORA #1 }   // the sticky bit
                    DEX
                    if (Z) { break; }
                }
                STA Float.bGuard
            }
        }
        else
        {
            CPX #0
            if (NZ)
            {
                LDA #0          // bits into the guard (A): none falls off it
                loop
                {
                    LSR Float.bMant2
                    ROR Float.bMant1
                    ROR Float.bMant0
                    ROR A
                    DEX
                    if (Z) { break; }
                }
                STA Float.bGuard
            }
        }
        BIT Float.bSign
        if (PL)
        {
            LDA Float.bGuard          // (a's guard is 0: a is not shifted)
            STA Float.aGuard
            CLC
            LDA Float.aMant0
            ADC Float.bMant0
            STA Float.aMant0
            LDA Float.aMant1
            ADC Float.bMant1
            STA Float.aMant1
            LDA Float.aMant2
            ADC Float.bMant2
            STA Float.aMant2
            if (C)
            {
                ROR Float.aMant2      // C is set: the carry becomes the top bit
                ROR Float.aMant1
                ROR Float.aMant0
                ROR Float.aGuard
                if (C)
                {
                    LDA Float.aGuard  // the sticky bit
                    ORA #1
                    STA Float.aGuard
                }
                INC Float.expL
            }
            Float.RoundPack();
            return;
        }
        // different signs: a - b, negated (with b's sign) if |a| < |b|
        SEC
        LDA #0                  // (a's guard is 0)
        SBC Float.bGuard
        STA Float.aGuard
        LDA Float.aMant0
        SBC Float.bMant0
        STA Float.aMant0
        LDA Float.aMant1
        SBC Float.bMant1
        STA Float.aMant1
        LDA Float.aMant2
        SBC Float.bMant2
        STA Float.aMant2
        if (NC)
        {
            LDX #0              // |a| < |b| (equal exponents, so the guards are 0)
            TXA
            SBC Float.aMant0          // C is clear: 0 - x - 1, then + 1 below
            STA Float.aMant0
            TXA
            SBC Float.aMant1
            STA Float.aMant1
            TXA
            SBC Float.aMant2
            STA Float.aMant2
            INC Float.aMant0
            if (Z)
            {
                INC Float.aMant1
                if (Z) { INC Float.aMant2 }
            }
            LDA Float.aSign
            EOR #0x80
            STA Float.aSign
            LDA Float.aMant2
        }
        ORA Float.aMant1
        ORA Float.aMant0
        ORA Float.aGuard
        if (Z)
        {
            LDX Float.dest            // x - x = +0
            STZ ZP.NEXT3, X
            STZ ZP.NEXT2, X
            STZ ZP.NEXT1, X
            STZ ZP.NEXT0, X
            SEC
            return;
        }
        LDX #0                  // normalise: X = the shifts, mant2 in A
        LDA Float.aMant2
        loop
        {
            if (MI) { break; }
            INX
            ASL Float.aGuard
            ROL Float.aMant0
            ROL Float.aMant1
            ROL A
        }
        STA Float.aMant2
        STX Float.r0
        LDA Float.expL
        SEC
        SBC Float.r0
        STA Float.expL
        if (NC) { DEC Float.expH }
        Float.RoundPack();
    }

}

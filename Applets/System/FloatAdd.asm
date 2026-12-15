unit FloatAdd
{
    // A faster Float.AddTo and SubTo (CFloat's), apart to keep Float small enough for mku. Uses
    // Float (RoundPack, and its Add for zero, infinity and NaN, but x + 0 and 0 + y) and ZP's
    // TOP, NEXT and M0-M17.
    uses "Float"

    // Float's registers (Float.RoundPack takes the sum in them)
    const byte aSign  = ZP.M0;
    const byte aExp   = ZP.M1;
    const byte aMant0 = ZP.M2;
    const byte aMant1 = ZP.M3;
    const byte aMant2 = ZP.M4;
    const byte aGuard = ZP.M5;
    const byte bSign  = ZP.M6;
    const byte bExp   = ZP.M7;
    const byte bMant0 = ZP.M8;
    const byte bMant1 = ZP.M9;
    const byte bMant2 = ZP.M10;
    const byte bGuard = ZP.M11;
    const byte expL   = ZP.M12;
    const byte expH   = ZP.M13;
    const byte r0     = ZP.M14;
    const byte dest   = ZP.M17;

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
        STA aExp
        DEC A
        CMP #0xFE
        if (NC)
        {
            LDA ZP.TOP2
            ASL A
            LDA ZP.TOP3
            ROL A
            STA bExp
            DEC A
            CMP #0xFE
        }
    }


    // the float at dest = the one at Y with A for its top byte. C set
    copyOut()
    {
        LDX dest
        STA ZP.NEXT3, X
        LDA 0x0002, Y
        STA ZP.NEXT2, X
        LDA 0x0001, Y
        STA ZP.NEXT1, X
        LDA 0x0000, Y
        STA ZP.NEXT0, X
        SEC
    }

    // addSigned's zero, infinity and NaN operands: x + 0 and 0 + y here, the rest by Float
    addSpecial()
    {
        LDA ZP.TOP2             // bExp (expsSpecial left it out if a is special)
        ASL A
        LDA ZP.TOP3
        ROL A
        STA bExp
        LDA bExp                // x + 0 = x (a zero or a denormal counts as 0)
        if (Z)
        {
            LDX aExp
            DEX
            CPX #0xFE
            if (NC)
            {
                LDY # ZP.NEXT0
                LDA ZP.NEXT3
                copyOut();
                return;
            }
        }
        LDA aExp                // 0 + y = y (its sign as added)
        if (Z)
        {
            LDX bExp
            DEX
            CPX #0xFE
            if (NC)
            {
                LDY # ZP.TOP0
                LDA bSign
                copyOut();
                return;
            }
        }
        LDX dest                // the rest as Float does it
        LDA bSign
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
        STX dest
        EOR ZP.TOP3
        STA bSign               // (bit 7: b's sign)
        expsSpecial();
        if (C)
        {
            addSpecial();
            return;
        }
        LDA bSign
        EOR ZP.NEXT3
        STA bSign               // bit 7: the signs differ (the sizes subtract)
        LDA ZP.NEXT3
        AND #0x80
        STA aSign
        STZ expH
        STZ bGuard
        SEC                     // a = the one with the larger exponent
        LDA aExp
        SBC bExp
        if (C)
        {
            TAX                 // X = the exponent difference
            LDA aExp
            STA expL
            LDA ZP.NEXT0
            STA aMant0
            LDA ZP.NEXT1
            STA aMant1
            LDA ZP.NEXT2
            ORA #0x80
            STA aMant2
            LDA ZP.TOP0
            STA bMant0
            LDA ZP.TOP1
            STA bMant1
            LDA ZP.TOP2
            ORA #0x80
            STA bMant2
        }
        else
        {
            EOR #0xFF           // C is clear: bExp - aExp
            ADC #1
            TAX
            LDA bExp
            STA expL
            LDA aSign           // a is TOP
            EOR bSign
            AND #0x80
            STA aSign
            LDA ZP.TOP0
            STA aMant0
            LDA ZP.TOP1
            STA aMant1
            LDA ZP.TOP2
            ORA #0x80
            STA aMant2
            LDA ZP.NEXT0
            STA bMant0
            LDA ZP.NEXT1
            STA bMant1
            LDA ZP.NEXT2
            ORA #0x80
            STA bMant2
        }
        CPX #8
        if (C)
        {
            CPX #26
            if (C)
            {
                STZ aGuard
                Float.RoundPack();    // b is too small to matter
                return;
            }
            loop                // whole bytes first: guard = mant0, sticky kept in bit 0
            {
                CPX #8
                if (NC) { break; }
                LDA bGuard
                if (NZ) { LDA #1 }  // what falls off the guard is only sticky
                ORA bMant0
                STA bGuard
                LDA bMant1
                STA bMant0
                LDA bMant2
                STA bMant1
                STZ bMant2
                TXA
                SBC #8          // C is set (X >= 8)
                TAX
            }
            CPX #0
            if (NZ)
            {
                LDA bGuard      // then bits, the guard in A
                loop
                {
                    LSR bMant2
                    ROR bMant1
                    ROR bMant0
                    ROR A
                    if (C) { ORA #1 }   // the sticky bit
                    DEX
                    if (Z) { break; }
                }
                STA bGuard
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
                    LSR bMant2
                    ROR bMant1
                    ROR bMant0
                    ROR A
                    DEX
                    if (Z) { break; }
                }
                STA bGuard
            }
        }
        BIT bSign
        if (PL)
        {
            LDA bGuard          // (a's guard is 0: a is not shifted)
            STA aGuard
            CLC
            LDA aMant0
            ADC bMant0
            STA aMant0
            LDA aMant1
            ADC bMant1
            STA aMant1
            LDA aMant2
            ADC bMant2
            STA aMant2
            if (C)
            {
                ROR aMant2      // C is set: the carry becomes the top bit
                ROR aMant1
                ROR aMant0
                ROR aGuard
                if (C)
                {
                    LDA aGuard  // the sticky bit
                    ORA #1
                    STA aGuard
                }
                INC expL
            }
            Float.RoundPack();
            return;
        }
        // different signs: a - b, negated (with b's sign) if |a| < |b|
        SEC
        LDA #0                  // (a's guard is 0)
        SBC bGuard
        STA aGuard
        LDA aMant0
        SBC bMant0
        STA aMant0
        LDA aMant1
        SBC bMant1
        STA aMant1
        LDA aMant2
        SBC bMant2
        STA aMant2
        if (NC)
        {
            LDX #0              // |a| < |b| (equal exponents, so the guards are 0)
            TXA
            SBC aMant0          // C is clear: 0 - x - 1, then + 1 below
            STA aMant0
            TXA
            SBC aMant1
            STA aMant1
            TXA
            SBC aMant2
            STA aMant2
            INC aMant0
            if (Z)
            {
                INC aMant1
                if (Z) { INC aMant2 }
            }
            LDA aSign
            EOR #0x80
            STA aSign
            LDA aMant2
        }
        ORA aMant1
        ORA aMant0
        ORA aGuard
        if (Z)
        {
            LDX dest            // x - x = +0
            STZ ZP.NEXT3, X
            STZ ZP.NEXT2, X
            STZ ZP.NEXT1, X
            STZ ZP.NEXT0, X
            SEC
            return;
        }
        LDX #0                  // normalise: X = the shifts, mant2 in A
        LDA aMant2
        loop
        {
            if (MI) { break; }
            INX
            ASL aGuard
            ROL aMant0
            ROL aMant1
            ROL A
        }
        STA aMant2
        STX r0
        LDA expL
        SEC
        SBC r0
        STA expL
        if (NC) { DEC expH }
        Float.RoundPack();
    }

}

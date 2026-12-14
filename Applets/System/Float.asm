unit Float
{
    // Uses only FloatPrint (Print's digits) and ZP's TOP, NEXT, M0-M17 and LastError.
    uses "FloatPrint"
    friend FloatPrint;

    const byte numericOverflow = 0x31;  // ErrorID.NumericOverflow

    // IEEE 754 single precision in NEXT and TOP, results in NEXT (Docs/API.md): round to
    // nearest, ties to even; denormals count as zero. TOP is not changed. Scratch: M0..M17.
    // Unpacked, a = NEXT and b = TOP: sign (bit 7), biased exponent, mantissa (3 bytes, LSB
    // first, hidden bit set), guard byte (the bits below; bit 0 sticky).

    const byte aSign  = ZP.M0;
    const byte aExp   = ZP.M1;
    const byte aMant0 = ZP.M2;
    const byte aMant1 = ZP.M3;
    const byte aMant2 = ZP.M4;
    const byte aGuard = ZP.M5;
    const byte bSign  = ZP.M6;  // b is a + 6
    const byte bExp   = ZP.M7;
    const byte bMant0 = ZP.M8;
    const byte bMant1 = ZP.M9;
    const byte bMant2 = ZP.M10;
    const byte bGuard = ZP.M11;
    const byte expL   = ZP.M12;  // result exponent, signed 16-bit
    const byte expH   = ZP.M13;
    const byte r0     = ZP.M14;  // product low bytes / division remainder
    const byte r1     = ZP.M15;
    const byte r2     = ZP.M16;
    const byte r3     = ZP.M17;

    enum Kind
    {
        Zero   = 0,
        Normal = 1,
        Inf    = 2,
        NaN    = 3,
    }

    // a = NEXT, b = TOP
    unpackBoth()
    {
        unpackExps();
        LDA ZP.NEXT3
        AND #0x80
        STA aSign
        LDA ZP.TOP3
        AND #0x80
        STA bSign
        LDX # ZP.NEXT0
        mantA();
        LDX # ZP.TOP0
        mantB();
    }

    // aExp, bExp = NEXT's and TOP's biased exponents
    unpackExps() inline
    {
        LDA ZP.NEXT2
        ASL A                   // C = exponent bit 0
        LDA ZP.NEXT3
        ROL A
        STA aExp
        LDA ZP.TOP2
        ASL A
        LDA ZP.TOP3
        ROL A
        STA bExp
    }

    // a's mantissa (the hidden bit set) from the float at zero page X, guard 0
    mantA() inline
    {
        LDA 0, X
        STA aMant0
        LDA 1, X
        STA aMant1
        LDA 2, X
        ORA #0x80
        STA aMant2
        STZ aGuard
    }

    // b's mantissa from the float at zero page X, guard 0
    mantB() inline
    {
        LDA 0, X
        STA bMant0
        LDA 1, X
        STA bMant1
        LDA 2, X
        ORA #0x80
        STA bMant2
        STZ bGuard
    }

    // Y = 0 (a) or 6 (b). Out: A = Kind
    kind()
    {
        LDA aExp, Y
        if (Z) { return; }      // Kind.Zero (denormals too)
        CMP #0xFF
        if (NZ)
        {
            LDA # Kind.Normal
            return;
        }
        LDA aMant2, Y
        AND #0x7F
        ORA aMant1, Y
        ORA aMant0, Y
        if (Z)
        {
            LDA # Kind.Inf
            return;
        }
        LDA # Kind.NaN
    }

    // C set if a or b is zero, denormal, infinite or NaN (exponent 0x00 or 0xFF)
    special() inline
    {
        LDA aExp
        DEC A
        CMP #0xFE
        if (NC)
        {
            LDA bExp
            DEC A
            CMP #0xFE
        }
    }

    // Out: r0 = kind of a, r1 = kind of b, A = the larger of the two, C set if either is NaN
    kinds()
    {
        LDY #0
        kind();
        STA r0
        LDY #6
        kind();
        STA r1
        CMP r0
        if (NC) { LDA r0 }
        CMP # Kind.NaN
    }

    resultNaN()
    {
        LDA #0x00
        STA ZP.NEXT0
        STA ZP.NEXT1
        LDA #0xC0
        STA ZP.NEXT2
        LDA #0x7F
        STA ZP.NEXT3
        SEC
    }

    // infinity with the sign in A
    resultInf()
    {
        ORA #0x7F
        STA ZP.NEXT3
        LDA #0x80
        STA ZP.NEXT2
        STZ ZP.NEXT1
        STZ ZP.NEXT0
        SEC
    }

    // zero with the sign in A
    resultZero()
    {
        STA ZP.NEXT3
        STZ ZP.NEXT2
        STZ ZP.NEXT1
        STZ ZP.NEXT0
        SEC
    }

    // Rounds a (sign, exponent in expL/H, normalised mantissa, guard) to NEXT
    roundPack()
    {
        LDA aGuard
        CMP #0x80
        if (Z)
        {
            LDA aMant0          // a tie: round to even
            LSR A
        }
        if (C)
        {
            INC aMant0
            if (Z)
            {
                INC aMant1
                if (Z)
                {
                    INC aMant2
                    if (Z)
                    {
                        LDA #0x80  // 0xFFFFFF + 1: one more bit
                        STA aMant2
                        INC expL
                        if (Z) { INC expH }
                    }
                }
            }
        }
        LDA expH
        if (MI)
        {
            LDA aSign           // too small: zero
            resultZero();
            return;
        }
        if (NZ)
        {
            LDA aSign           // too big: infinity
            resultInf();
            return;
        }
        LDA expL
        if (Z)
        {
            LDA aSign
            resultZero();
            return;
        }
        CMP #0xFF
        if (Z)
        {
            LDA aSign
            resultInf();
            return;
        }
        LSR A                   // C = exponent bit 0
        ORA aSign
        STA ZP.NEXT3
        LDA aMant2
        AND #0x7F               // exponent bit 0 replaces the hidden bit
        if (C) { ORA #0x80 }
        STA ZP.NEXT2
        LDA aMant1
        STA ZP.NEXT1
        LDA aMant0
        STA ZP.NEXT0
        SEC
    }

    // exchanges a and b (6 bytes each)
    swap()
    {
        LDA aSign
        LDY bSign
        STA bSign
        STY aSign
        LDA aExp
        LDY bExp
        STA bExp
        STY aExp
        LDA aMant0
        LDY bMant0
        STA bMant0
        STY aMant0
        LDA aMant1
        LDY bMant1
        STA bMant1
        STY aMant1
        LDA aMant2
        LDY bMant2
        STA bMant2
        STY aMant2
        LDA aGuard
        LDY bGuard
        STA bGuard
        STY aGuard
    }

    // NEXT = NEXT - TOP
    Sub()
    {
        LDA #0x80
        addSigned();
    }

    // NEXT = NEXT + TOP
    Add()
    {
        LDA #0
        addSigned();
    }

    // NEXT = NEXT + TOP with TOP's sign flipped by A (0x80 to subtract)
    addSigned()
    {
        STA r1
        unpackExps();
        special();
        if (C)
        {
            unpackBoth();
            LDA bSign
            EOR r1
            STA bSign
            kinds();
            if (C)
            {
                resultNaN();
                return;
            }
            CMP # Kind.Inf
            if (Z)
            {
                LDA r0
                CMP # Kind.Inf
                if (Z)
                {
                    LDA r1
                    CMP # Kind.Inf
                    if (Z)
                    {
                        LDA aSign
                        CMP bSign
                        if (NZ)
                        {
                            resultNaN();  // inf - inf
                            return;
                        }
                    }
                    LDA aSign
                    resultInf();
                    return;
                }
                LDA bSign
                resultInf();
                return;
            }
            LDA r1
            if (Z)
            {
                LDA r0
                if (Z)
                {
                    LDA aSign       // 0 + 0: -0 only if both are -0
                    AND bSign
                    resultZero();
                    return;
                }
                SEC                 // x + 0 = x
                return;
            }
            swap();                 // 0 + y = y (with y's sign)
            STZ expH
            LDA aExp
            STA expL
            roundPack();
            return;
        }
        // both normal: unpacked with a the one with the larger exponent
        LDA aExp
        CMP bExp
        if (C)
        {
            LDA ZP.NEXT3
            AND #0x80
            STA aSign
            LDA ZP.TOP3
            EOR r1
            AND #0x80
            STA bSign
            LDX # ZP.NEXT0
            mantA();
            LDX # ZP.TOP0
            mantB();
        }
        else
        {
            LDY bExp
            STA bExp
            STY aExp
            LDA ZP.TOP3
            EOR r1
            AND #0x80
            STA aSign
            LDA ZP.NEXT3
            AND #0x80
            STA bSign
            LDX # ZP.TOP0
            mantA();
            LDX # ZP.NEXT0
            mantB();
        }
        STZ expH
        LDA aExp
        STA expL
        SEC
        SBC bExp                // exponent difference
        CMP #26
        if (C)
        {
            roundPack();        // b is too small to matter
            return;
        }
        TAX
        loop                    // whole bytes first: guard = mant0, sticky kept in bit 0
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
            SBC #8              // C is set (X >= 8)
            TAX
        }
        CPX #0
        if (NZ)
        {
            LDA bGuard          // then bits, the guard in A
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
        LDA aSign
        CMP bSign
        if (Z)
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
            roundPack();
            return;
        }
        // different signs: subtract the smaller magnitude from the larger
        LDA aGuard
        CMP bGuard
        LDA aMant0
        SBC bMant0
        LDA aMant1
        SBC bMant1
        LDA aMant2
        SBC bMant2
        if (NC) { swap(); }     // |a| < |b|
        SEC
        LDA aGuard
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
        ORA aMant1
        ORA aMant0
        ORA aGuard
        if (Z)
        {
            resultZero();       // x - x = +0 (A = 0)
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
        roundPack();
    }

    // NEXT = NEXT * TOP
    Mul()
    {
        unpackExps();
        special();
        if (C)
        {
            unpackBoth();
            LDA aSign
            EOR bSign
            STA aSign
            kinds();
            if (C)
            {
                resultNaN();
                return;
            }
            CMP # Kind.Inf
            if (Z)
            {
                LDA r0
                if (NZ) { LDA r1 }
                if (Z)
                {
                    resultNaN();    // inf * 0
                    return;
                }
                LDA aSign
                resultInf();
                return;
            }
            LDA aSign
            resultZero();
            return;
        }
        LDA ZP.NEXT3
        EOR ZP.TOP3
        AND #0x80
        STA aSign
        STZ expH                // exponent = aExp + bExp - 127
        LDA aExp
        CLC
        ADC bExp
        if (C) { INC expH }
        SEC
        SBC #127
        STA expL
        if (NC) { DEC expH }
        // the multiplier (in r2..r0) is the one with a zero low byte if only one has (2.0, 0.75)
        LDX # ZP.NEXT0
        LDY # ZP.TOP0
        LDA ZP.TOP0
        if (NZ)
        {
            LDA ZP.NEXT0
            if (Z)
            {
                LDX # ZP.TOP0
                LDY # ZP.NEXT0
            }
        }
        mantB();                // the multiplicand
        TYA
        TAX
        LDA 2, X
        ORA #0x80
        STA r2
        LDA 1, X
        STA r1
        LDA 0, X
        STA r0
        ORA r1
        if (Z)
        {
            LDA r2
            CMP #0x80
            if (Z)
            {
                LDA bMant0      // a power of two: the product is the multiplicand
                STA aMant0
                LDA bMant1
                STA aMant1
                LDA bMant2
                STA aMant2
                STZ aGuard
                roundPack();
                return;
            }
        }
        LDA bMant0              // the multiplicand - 1: mulBit adds it with C set
        if (Z)
        {
            LDA bMant1
            if (Z) { DEC bMant2 }
            DEC bMant1
        }
        DEC bMant0
        // 48-bit product in aMant2..0 and r2..0, a multiplier byte at a time
        STZ aMant0
        STZ aMant1
        STZ aMant2
        LDA r0
        mulByte();
        STA r0
        LDA r1
        mulByte();
        STA r1
        LDA r2
        mulByte();
        STA r2
        LDA aMant2
        if (MI)
        {
            INC expL            // product in [2, 4)
            if (Z) { INC expH }
        }
        else
        {
            ASL r1              // (r0 is only sticky)
            ROL r2
            ROL aMant0
            ROL aMant1
            ROL aMant2
        }
        LDA r1
        ORA r0
        if (NZ) { LDA #1 }      // sticky
        ORA r2
        STA aGuard
        roundPack();
    }

    // A = a multiplier byte (Z set if 0): aMant2..0 = (aMant2..0 + bMant2..0 x A) / 256,
    // A = the byte shifted out (the product's next low byte). Uses Y and bExp.
    mulByte()
    {
        if (Z)
        {
            LDA aMant0          // x 0: a shift by a byte
            LDY aMant1
            STY aMant0
            LDY aMant2
            STY aMant1
            STZ aMant2
            return;
        }
        STA bExp
        LDA aMant2              // aMant2 is kept in A
        LSR bExp                // C = the first bit
        mulBit(); mulBit(); mulBit(); mulBit();
        mulBit(); mulBit(); mulBit(); mulBit();
        STA aMant2
        LDA bExp
    }

    // one multiplier bit (C): A (aMant2), aMant1, aMant0 += b's mantissa (- 1, + C) if C is
    // set, then shifted right with a product bit into bExp's top and the next multiplier bit out
    mulBit() inline
    {
        if (C)
        {
            TAY
            LDA aMant0
            ADC bMant0
            STA aMant0
            LDA aMant1
            ADC bMant1
            STA aMant1
            TYA
            ADC bMant2
        }
        ROR A
        ROR aMant1
        ROR aMant0
        ROR bExp
    }

    // NEXT = NEXT / TOP (x / 0 is infinity, 0 / 0 is NaN; no error is set)
    Div()
    {
        unpackBoth();
        LDA aSign               // the quotient's sign
        EOR bSign
        STA aSign
        special();
        if (C)
        {
            kinds();
            if (C)
            {
                resultNaN();
                return;
            }
            LDA r0
            CMP # Kind.Inf
            if (Z)
            {
                LDA r1
                CMP # Kind.Inf
                if (Z)
                {
                    resultNaN();    // inf / inf
                    return;
                }
                LDA aSign
                resultInf();
                return;
            }
            LDA r1
            CMP # Kind.Inf
            if (Z)
            {
                LDA aSign           // x / inf = 0
                resultZero();
                return;
            }
            LDA r1
            if (Z)
            {
                LDA r0
                if (Z)
                {
                    resultNaN();    // 0 / 0
                    return;
                }
                LDA aSign
                resultInf();
                return;
            }
            LDA aSign
            resultZero();           // 0 / x
            return;
        }
        // exponent = aExp - bExp + 127
        SEC
        LDA aExp
        SBC bExp
        STA expL
        LDA #0
        SBC #0
        STA expH
        CLC
        LDA expL
        ADC #127
        STA expL
        LDA expH
        ADC #0
        STA expH
        // remainder r = a's mantissa (doubled if smaller than b's, so the quotient is in [1, 2))
        LDA aMant0
        STA r0
        LDA aMant1
        STA r1
        LDA aMant2
        STA r2
        STZ r3
        LDA aMant0
        CMP bMant0
        LDA aMant1
        SBC bMant1
        LDA aMant2
        SBC bMant2
        if (NC)
        {
            ASL r0
            ROL r1
            ROL r2
            ROL r3
            LDA expL
            if (Z) { DEC expH }
            DEC expL
        }
        // 32 quotient bits into NEXT3..NEXT0
        LDX #32
        loop
        {
            SEC
            LDA r0
            SBC bMant0
            PHA
            LDA r1
            SBC bMant1
            PHA
            LDA r2
            SBC bMant2
            TAY
            LDA r3
            SBC #0
            if (C)
            {
                STA r3
                STY r2
                PLA
                STA r1
                PLA
                STA r0
            }
            else
            {
                PLA
                PLA
            }
            ROL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            ASL r0
            ROL r1
            ROL r2
            ROL r3
            DEX
            if (Z) { break; }
        }
        LDA ZP.NEXT3
        STA aMant2
        LDA ZP.NEXT2
        STA aMant1
        LDA ZP.NEXT1
        STA aMant0
        LDA ZP.NEXT0
        STA aGuard
        LDA r0
        ORA r1
        ORA r2
        ORA r3
        if (NZ)
        {
            PHA                 // sticky
            LDA aGuard
            ORA #1
            STA aGuard
            PLA
        }
        roundPack();
    }

    // NEXT = (long)NEXT, toward zero; C clear (NumericOverflow) if it does not fit.
    ToLong()
    {
        unpackBoth();
        LDA aExp
        CMP #127
        if (NC)
        {
            LDA #0              // |x| < 1 (and zero, denormals)
            resultZero();
            return;
        }
        SBC #127                // C is set: A = unbiased exponent
        CMP #31
        if (C)
        {
            if (Z)              // 2^31 exactly: only -2^31 fits in 32 bits
            {
                LDA aSign
                if (MI)
                {
                    LDA aMant2
                    CMP #0x80
                    if (Z)
                    {
                        LDA aMant1
                        ORA aMant0
                        if (Z)
                        {
                            STZ ZP.NEXT0
                            STZ ZP.NEXT1
                            STZ ZP.NEXT2
                            LDA #0x80
                            STA ZP.NEXT3
                            SEC
                            return;
                        }
                    }
                }
            }
            LDA # numericOverflow  // ErrorID.NumericOverflow
            STA ZP.LastError
            CLC
            return;
        }
        TAX
        LDA aMant0
        STA ZP.NEXT0
        LDA aMant1
        STA ZP.NEXT1
        LDA aMant2
        STA ZP.NEXT2
        STZ ZP.NEXT3
        loop
        {
            CPX #23
            if (Z) { break; }
            if (C)
            {
                ASL ZP.NEXT0    // exponent > 23
                ROL ZP.NEXT1
                ROL ZP.NEXT2
                ROL ZP.NEXT3
                DEX
            }
            else
            {
                LSR ZP.NEXT3    // exponent < 23
                ROR ZP.NEXT2
                ROR ZP.NEXT1
                ROR ZP.NEXT0
                INX
            }
        }
        LDA aSign
        if (MI)
        {
            LDX # ZP.NEXT0
            negate();
        }
        SEC
    }

    // NEXT = (float)NEXT, the long in NEXT rounded to nearest (ties to even). C set.
    FromLong()
    {
        LDA ZP.NEXT3
        AND #0x80
        STA aSign
        if (NZ)
        {
            LDX # ZP.NEXT0      // |NEXT| (-2^31 stays 0x80000000, right unsigned)
            negate();
        }
        LDA ZP.NEXT0
        ORA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z)
        {
            resultZero();       // A = 0: +0
            return;
        }
        LDA #(127 + 31)         // bit 31 set is 1.x * 2^31
        STA expL
        STZ expH
        loop
        {
            LDA ZP.NEXT3
            if (NZ) { break; }
            LDA ZP.NEXT2        // a zero top byte: up 8 bits
            STA ZP.NEXT3
            LDA ZP.NEXT1
            STA ZP.NEXT2
            LDA ZP.NEXT0
            STA ZP.NEXT1
            STZ ZP.NEXT0
            LDA expL
            SEC
            SBC #8
            STA expL
        }
        loop
        {
            LDA ZP.NEXT3
            if (MI) { break; }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            DEC expL
        }
        LDA ZP.NEXT3
        STA aMant2
        LDA ZP.NEXT2
        STA aMant1
        LDA ZP.NEXT1
        STA aMant0
        LDA ZP.NEXT0            // the 8 bits below the mantissa, exact
        STA aGuard
        roundPack();
    }

    // Prints TOP with A (0..9) fraction digits (Docs/API.md): System/FloatPrint.asm
    Print()
    {
        FloatPrint.Print();
    }

    // X = zero page address of a float. Out: C set if it is a NaN
    isNaN()
    {
        LDA 3, X
        ASL A
        CMP #0xFE               // exponent bits 7..1 all set?
        if (C)
        {
            LDA 2, X
            ASL A               // C = exponent bit 0
            if (C)
            {
                ORA 1, X
                ORA 0, X
                if (NZ) { return; }
            }
        }
        CLC
    }

    // A = the outcomes that hold, of 0x01 (NEXT < TOP), 0x02 (equal; -0 = +0), 0x04
    // (NEXT > TOP) and 0x08 (unordered: a NaN). Out: C set if NEXT against TOP is one of them
    compare()
    {
        STA r0
        LDX # ZP.NEXT0
        isNaN();
        if (NC)
        {
            LDX # ZP.TOP0
            isNaN();
        }
        LDA #0x08
        if (NC)
        {
            LDA ZP.NEXT3
            ORA ZP.TOP3
            ASL A               // drop the signs
            ORA ZP.NEXT2
            ORA ZP.NEXT1
            ORA ZP.NEXT0
            ORA ZP.TOP2
            ORA ZP.TOP1
            ORA ZP.TOP0
            if (Z)
            {
                LDA #0x02       // both zero
            }
            else
            {
                LDA ZP.NEXT3
                EOR ZP.TOP3
                if (MI)
                {
                    LDA ZP.TOP3 // different signs: NEXT > TOP if TOP is negative
                    ASL A
                    LDA #0x01
                    if (C) { LDA #0x04 }
                }
                else
                {
                    LDX #3      // same sign: compare the patterns from the top
                    loop
                    {
                        LDA ZP.NEXT0, X
                        CMP ZP.TOP0, X
                        if (NZ)
                        {
                            LDA #0
                            ROR A           // 0x80: NEXT's pattern is the larger,
                            EOR ZP.NEXT3    // the smaller number if negative
                            ASL A
                            LDA #0x01
                            if (C) { LDA #0x04 }
                            break;
                        }
                        LDA #0x02
                        DEX
                        if (MI) { break; }
                    }
                }
            }
        }
        AND r0
        CMP #1
    }

    // C = NEXT == TOP
    EQ() { LDA #0x02 compare(); }

    // C = NEXT != TOP (a NaN is not equal to anything)
    NE() { LDA #0x0D compare(); }

    // C = NEXT < TOP (clear for a NaN, as are the others)
    LT() { LDA #0x01 compare(); }

    // C = NEXT >= TOP
    GE() { LDA #0x06 compare(); }

    // C = NEXT <= TOP
    LE() { LDA #0x03 compare(); }

    // C = NEXT > TOP
    GT() { LDA #0x04 compare(); }

    // X = #ZP.NEXT0 or #ZP.TOP0
    IsZero()
    {
        LDA 0x00, X
        ORA 0x01, X
        ORA 0x02, X
        if (Z)
        {
            LDA 0x03, X
            AND # 0x7F          // ignore the sign for -0
            if (Z)
            {
                SEC
                return;
            }
        }
        CLC
    }

    // negates the 32-bit value at zero page address X. Uses Y.
    negate()
    {
        SEC
        LDY #4
        loop
        {
            LDA #0
            SBC 0x00, X
            STA 0x00, X
            INX
            DEY                 // keeps C
            if (Z) { break; }
        }
    }
}

unit Float
{
    // Uses no other unit: outside itself it names only ZP's TOP, NEXT, M0-M17, LastError and
    // BIOSDISPATCH (Interface/ZeroPage.asm for an applet, Applets/C/Runtime/CZP.asm for C), and
    // makes its one BIOS call (PrintChar) by number.

    const byte numericOverflow = 0x31;   // ErrorID.NumericOverflow
    const byte sysPrintChar    = 0x24;   // SysCall.PrintChar

    // IEEE 754 single precision in NEXT and TOP (results in NEXT). The BIOS has no float
    // calls: this unit is the implementation (an applet that uses it carries it).
    // Rounding is to nearest, ties to even. NaN and infinity follow IEEE 754.
    // Denormal inputs count as zero and results too small for a normal number become
    // zero (flush to zero). TOP is not changed. Scratch: M0..M17.
    //
    // Unpacked operands: a = NEXT, b = TOP
    //   sign (bit 7), exponent (biased), mantissa (3 bytes, LSB first, hidden bit set),
    //   guard byte (bits below the mantissa; bit 0 is sticky).

    const byte aSign  = ZP.M0;
    const byte aExp   = ZP.M1;
    const byte aMant0 = ZP.M2;
    const byte aMant1 = ZP.M3;
    const byte aMant2 = ZP.M4;
    const byte aGuard = ZP.M5;
    const byte bSign  = ZP.M6;          // b is a + 6
    const byte bExp   = ZP.M7;
    const byte bMant0 = ZP.M8;
    const byte bMant1 = ZP.M9;
    const byte bMant2 = ZP.M10;
    const byte bGuard = ZP.M11;
    const byte expL   = ZP.M12;         // result exponent, signed 16-bit
    const byte expH   = ZP.M13;
    const byte r0     = ZP.M14;         // product low bytes / division remainder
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

    // X = zero page address of a float, Y = 0 (into a) or 6 (into b)
    unpack()
    {
        LDA 3, X
        AND #0x80
        STA aSign, Y
        LDA 2, X
        ASL A                           // C = exponent bit 0
        LDA 3, X
        ROL A
        STA aExp, Y
        LDA 0, X
        STA aMant0, Y
        LDA 1, X
        STA aMant1, Y
        LDA 2, X
        ORA #0x80                       // the hidden bit
        STA aMant2, Y
        LDA #0
        STA aGuard, Y
    }

    // a = NEXT, b = TOP (unpack written out for each: the arithmetic's most frequent step)
    unpackBoth()
    {
        LDA ZP.NEXT3
        AND #0x80
        STA aSign
        LDA ZP.NEXT2
        ASL A                           // C = exponent bit 0
        LDA ZP.NEXT3
        ROL A
        STA aExp
        LDA ZP.NEXT0
        STA aMant0
        LDA ZP.NEXT1
        STA aMant1
        LDA ZP.NEXT2
        ORA #0x80                       // the hidden bit
        STA aMant2
        STZ aGuard
        LDA ZP.TOP3
        AND #0x80
        STA bSign
        LDA ZP.TOP2
        ASL A
        LDA ZP.TOP3
        ROL A
        STA bExp
        LDA ZP.TOP0
        STA bMant0
        LDA ZP.TOP1
        STA bMant1
        LDA ZP.TOP2
        ORA #0x80
        STA bMant2
        STZ bGuard
    }

    // Y = 0 (a) or 6 (b). Out: A = Kind
    kind()
    {
        LDA aExp, Y
        if (Z) { return; }              // Kind.Zero (denormals too)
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

    // Out: r0 = kind of a, r1 = kind of b, A = the larger of the two, C set if either is NaN
    kinds()
    {
        LDA aExp                        // both normal (the usual case): no more to look at
        if (NZ)
        {
            INC A                       // 0xFF (inf or NaN) -> 0
            if (NZ)
            {
                LDA bExp
                if (NZ)
                {
                    INC A
                    if (NZ)
                    {
                        LDA # Kind.Normal
                        STA r0
                        STA r1
                        CLC
                        return;
                    }
                }
            }
        }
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

    // shifts a's mantissa and guard right one bit (C in at the top), keeping the sticky bit
    shiftRightA()
    {
        ROR aMant2
        ROR aMant1
        ROR aMant0
        ROR aGuard
        if (C)
        {
            PHA
            LDA aGuard
            ORA #1
            STA aGuard
            PLA
        }
    }

    // Rounds a (sign, exponent in expL/H, normalised mantissa, guard) to NEXT
    roundPack()
    {
        LDA aGuard
        CMP #0x80
        if (Z)
        {
            LDA aMant0                  // a tie: round to even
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
                        LDA #0x80       // 0xFFFFFF + 1: one more bit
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
            LDA aSign                   // too small: zero
            resultZero();
            return;
        }
        if (NZ)
        {
            LDA aSign                   // too big: infinity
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
        LSR A                           // C = exponent bit 0
        ORA aSign
        STA ZP.NEXT3
        LDA aMant2
        AND #0x7F                       // exponent bit 0 replaces the hidden bit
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
        unpackBoth();
        LDA bSign
        EOR #0x80
        STA bSign
        addUnpacked();
    }

    // NEXT = NEXT + TOP
    Add()
    {
        unpackBoth();
        addUnpacked();
    }

    addUnpacked()
    {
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
                        resultNaN();    // inf - inf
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
                LDA aSign               // 0 + 0: -0 only if both are -0
                AND bSign
                resultZero();
                return;
            }
            SEC                         // x + 0 = x
            return;
        }
        LDA r0
        if (Z)
        {
            swap();                     // 0 + y = y (with y's sign)
            STZ expH
            LDA aExp
            STA expL
            roundPack();
            return;
        }
        // both normal: make a the one with the larger exponent
        LDA aExp
        CMP bExp
        if (NC) { swap(); }
        STZ expH
        LDA aExp
        STA expL
        SEC
        SBC bExp                        // exponent difference
        CMP #26
        if (C)
        {
            roundPack();                // b is too small to matter
            return;
        }
        TAX
        loop                            // whole bytes first: guard = mant0, sticky kept in bit 0
        {
            CPX #8
            if (NC) { break; }
            LDA bGuard
            if (NZ) { LDA #1 }          // what falls off the guard is only sticky
            ORA bMant0
            STA bGuard
            LDA bMant1
            STA bMant0
            LDA bMant2
            STA bMant1
            STZ bMant2
            TXA
            SBC #8                      // C is set (X >= 8)
            TAX
        }
        loop
        {
            CPX #0
            if (Z) { break; }
            LSR bMant2
            ROR bMant1
            ROR bMant0
            ROR bGuard
            if (C)
            {
                LDA bGuard              // the sticky bit
                ORA #1
                STA bGuard
            }
            DEX
        }
        LDA aSign
        CMP bSign
        if (Z)
        {
            CLC
            LDA aGuard
            ADC bGuard
            STA aGuard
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
                shiftRightA();          // C is set: the carry becomes the top bit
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
        if (NC) { swap(); }             // |a| < |b|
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
            resultZero();               // x - x = +0 (A = 0)
            return;
        }
        loop
        {
            LDA aMant2
            if (MI) { break; }
            ASL aGuard
            ROL aMant0
            ROL aMant1
            ROL aMant2
            LDA expL
            if (Z) { DEC expH }
            DEC expL
        }
        roundPack();
    }

    // sign of a = sign of a XOR sign of b
    productSign()
    {
        LDA aSign
        EOR bSign
        STA aSign
    }

    // NEXT = NEXT * TOP
    Mul()
    {
        unpackBoth();
        productSign();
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
                resultNaN();            // inf * 0
                return;
            }
            LDA aSign
            resultInf();
            return;
        }
        LDA r0
        AND r1
        if (Z)
        {
            LDA aSign
            resultZero();
            return;
        }
        // exponent = aExp + bExp - 127
        CLC
        LDA aExp
        ADC bExp
        STA expL
        LDA #0
        ADC #0
        STA expH
        SEC
        LDA expL
        SBC #127
        STA expL
        LDA expH
        SBC #0
        STA expH
        // 48-bit product in NEXT2..NEXT0 (high) and r2..r0 (low), a multiplier byte at a time,
        // low byte first; a zero byte is a shift by 8. The one with more zero low bytes
        // (a constant such as 2.0 or 0.25) is made the multiplier.
        LDA bMant0
        if (NZ)
        {
            LDA aMant0
            if (Z)
            {
                LDX #2
                loop
                {
                    LDA aMant0, X
                    LDY bMant0, X
                    STA bMant0, X
                    STY aMant0, X
                    DEX
                    if (MI) { break; }
                }
            }
        }
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        LDA bMant0
        mulByte();
        STA r0
        LDA bMant1
        mulByte();
        STA r1
        LDA bMant2
        mulByte();
        STA r2
        LDA ZP.NEXT2
        if (MI)
        {
            INC expL                    // product in [2, 4)
            if (Z) { INC expH }
        }
        else
        {
            ASL r0
            ROL r1
            ROL r2
            ROL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
        }
        LDA ZP.NEXT2
        STA aMant2
        LDA ZP.NEXT1
        STA aMant1
        LDA ZP.NEXT0
        STA aMant0
        LDA r2
        STA aGuard
        LDA r1
        ORA r0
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

    // A = a multiplier byte (Z set if 0): NEXT2..NEXT0 = (NEXT2..NEXT0 + a's mantissa x A) / 256,
    // A = the byte shifted out (the product's next low byte). Uses X and bExp.
    mulByte()
    {
        if (Z)
        {
            LDA ZP.NEXT0                // x 0: a shift by a byte
            LDX ZP.NEXT1
            STX ZP.NEXT0
            LDX ZP.NEXT2
            STX ZP.NEXT1
            STZ ZP.NEXT2
            return;
        }
        STA bExp
        LDX #8
        LSR bExp                        // C = the first bit
        loop
        {
            if (C)
            {
                CLC
                LDA ZP.NEXT0
                ADC aMant0
                STA ZP.NEXT0
                LDA ZP.NEXT1
                ADC aMant1
                STA ZP.NEXT1
                LDA ZP.NEXT2
                ADC aMant2
                STA ZP.NEXT2
            }
            ROR ZP.NEXT2
            ROR ZP.NEXT1
            ROR ZP.NEXT0
            ROR bExp                    // a product bit in at the top, the next multiplier bit out
            DEX
            if (Z) { break; }
        }
        LDA bExp
    }

    // NEXT = NEXT / TOP (x / 0 is infinity, 0 / 0 is NaN; no error is set)
    Div()
    {
        unpackBoth();
        productSign();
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
                resultNaN();            // inf / inf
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
            LDA aSign                   // x / inf = 0
            resultZero();
            return;
        }
        LDA r1
        if (Z)
        {
            LDA r0
            if (Z)
            {
                resultNaN();            // 0 / 0
                return;
            }
            LDA aSign
            resultInf();
            return;
        }
        LDA r0
        if (Z)
        {
            LDA aSign
            resultZero();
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

    // NEXT = (long)NEXT, truncated toward zero. C clear (NumericOverflow) for NaN,
    // infinity or values outside the 32-bit range (-2147483648 itself fits).
    ToLong()
    {
        LDX # ZP.NEXT0
        LDY #0
        unpack();
        LDA aExp
        CMP #127
        if (NC)
        {
            LDA #0                      // |x| < 1 (and zero, denormals)
            resultZero();
            return;
        }
        SBC #127                        // C is set: A = unbiased exponent
        CMP #31
        if (C)
        {
            if (Z)                      // 2^31 exactly: only -2^31 fits in 32 bits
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
            LDA # numericOverflow       // ErrorID.NumericOverflow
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
                ASL ZP.NEXT0            // exponent > 23
                ROL ZP.NEXT1
                ROL ZP.NEXT2
                ROL ZP.NEXT3
                DEX
            }
            else
            {
                LSR ZP.NEXT3            // exponent < 23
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
            LDX # ZP.NEXT0              // |NEXT| (-2^31 stays 0x80000000, right unsigned)
            negate();
        }
        LDA ZP.NEXT0
        ORA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z)
        {
            resultZero();               // A = 0: +0
            return;
        }
        LDA #(127 + 31)                 // bit 31 set is 1.x * 2^31
        STA expL
        STZ expH
        loop
        {
            LDA ZP.NEXT3
            if (NZ) { break; }
            LDA ZP.NEXT2                // a zero top byte: up 8 bits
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
        LDA ZP.NEXT0                    // the 8 bits below the mantissa, exact
        STA aGuard
        roundPack();
    }

    // Prints the float in TOP in decimal: '-' if its sign is set, the integer part, and with
    // A = 1..9 a '.' and A fraction digits (A = 0: none; more than 9 counts as 9), rounded to
    // the last digit printed, halves away from zero. NaN prints "nan", infinities "inf"
    // and "-inf". TOP and NEXT are kept. Uses M0..M17 and up to 50 bytes of the stack.
    //
    // The digits are those of N, a whole number in M0..M15 (LSB first): for |x| = m * 2^e
    // (m the 24-bit mantissa), N = m * 2^e when e >= 0 (no fraction: A zeros follow), else
    // N = m * 10^A / 2^-e rounded.
    Print()
    {
        CMP #10
        if (C) { LDA #9 }
        STA r3                          // M17 = the fraction digits
        LDX # ZP.TOP0
        LDY #0
        unpack();
        LDY #0
        kind();
        STA r2                          // M16 = the kind, for now
        CMP # Kind.NaN
        if (Z)
        {
            LDA #'n' printChar();
            LDA #'a' printChar();
            LDA #'n' printChar();
            return;
        }
        LDA aSign
        if (MI)
        {
            LDA #'-' printChar();
        }
        LDA r2
        CMP # Kind.Inf
        if (Z)
        {
            LDA #'i' printChar();
            LDA #'n' printChar();
            LDA #'f' printChar();
            return;
        }
        CMP # Kind.Zero
        if (Z)
        {
            STZ aMant0                  // zero (denormals too): m = 0
            STZ aMant1
            STZ aMant2
        }
        LDA aExp
        STA r2                          // M16 = the exponent
        LDA aMant0                      // N = m
        STA ZP.M0
        LDA aMant1
        STA ZP.M1
        LDA aMant2
        STA ZP.M2
        LDX #3
        clearFrom();
        LDA r2
        CMP #150
        if (C)
        {
            SBC #150                    // e >= 0: N = m << e, then A zeros
            STA r2
            loop
            {
                LDA r2
                CMP #8
                if (NC) { break; }
                LDX #15                 // up a byte
                loop
                {
                    LDA ZP.M0 - 1, X
                    STA ZP.M0, X
                    DEX
                    if (Z) { break; }
                }
                STZ ZP.M0
                LDA r2
                SBC #8                  // C is set
                STA r2
            }
            loop
            {
                LDA r2
                if (Z) { break; }
                ASL ZP.M0
                LDX #1
                loop
                {
                    ROL ZP.M0, X
                    INX
                    TXA                 // keeps C
                    EOR #16
                    if (Z) { break; }
                }
                DEC r2
            }
            LDX r3                      // the fraction's zeros are N's lowest digits
            STX r2                      // M16 = the digits pushed
            loop
            {
                CPX #0
                if (Z) { break; }
                LDA #'0'
                PHA
                DEX
            }
        }
        else
        {
            LDX r3                      // e < 0: N = m * 10^A (below 2^54)
            loop
            {
                CPX #0
                if (Z) { break; }
                times10();
                DEX
            }
            LDX #8
            clearFrom();
            LDA #150                    // s = -e = 150 - exponent: N = (N >> (s - 1) + 1) >> 1
            SEC
            SBC r2
            TAX
            loop
            {
                DEX
                if (Z) { break; }
                halve();
            }
            INC ZP.M0
            if (Z)
            {
                INC ZP.M1
                if (Z)
                {
                    INC ZP.M2
                    if (Z)
                    {
                        INC ZP.M3
                        if (Z)
                        {
                            INC ZP.M4
                            if (Z)
                            {
                                INC ZP.M5
                                if (Z) { INC ZP.M6 }
                            }
                        }
                    }
                }
            }
            halve();
            STZ r2
        }
        loop                            // the digits, lowest first, at least A + 1 of them
        {
            divide10();
            ORA #'0'
            PHA
            INC r2
            LDA r2
            CMP r3
            if (Z) { continue; }        // not more than A yet
            if (NC) { continue; }
            LDX #15
            loop
            {
                LDA ZP.M0, X
                if (NZ) { break; }
                DEX
                if (MI) { break; }
            }
            CPX #0xFF
            if (Z) { break; }           // N = 0
        }
        loop
        {
            LDA r2
            CMP r3
            if (Z)
            {
                LDA r3
                if (NZ)
                {
                    LDA #'.' printChar();
                }
            }
            PLA
            printChar();
            DEC r2
            if (Z) { break; }
        }
        SEC
    }

    // M0..M7 = M0..M7 * 10 (as (N * 4 + N) * 2), with M8..M15 as scratch. Keeps X.
    times10()
    {
        PHX
        LDX #7
        loop
        {
            LDA ZP.M0, X
            STA ZP.M8, X
            DEX
            if (MI) { break; }
        }
        twice();
        twice();
        CLC
        LDX #0
        loop
        {
            LDA ZP.M0, X
            ADC ZP.M8, X
            STA ZP.M0, X
            INX
            TXA
            EOR #8
            if (Z) { break; }
        }
        twice();
        PLX
    }

    // M0+X..M15 = 0
    clearFrom()
    {
        loop
        {
            STZ ZP.M0, X
            INX
            CPX #16
            if (Z) { break; }
        }
    }

    // M0..M7 = M0..M7 * 2
    twice()
    {
        ASL ZP.M0
        ROL ZP.M1
        ROL ZP.M2
        ROL ZP.M3
        ROL ZP.M4
        ROL ZP.M5
        ROL ZP.M6
        ROL ZP.M7
    }

    // M0..M7 = M0..M7 / 2
    halve()
    {
        LSR ZP.M7
        ROR ZP.M6
        ROR ZP.M5
        ROR ZP.M4
        ROR ZP.M3
        ROR ZP.M2
        ROR ZP.M1
        ROR ZP.M0
    }

    // M0..M15 = M0..M15 / 10, A = the remainder. A zero byte with a zero remainder so far
    // gives a zero quotient byte at once.
    divide10()
    {
        LDA #0
        LDX #15
        loop
        {
            CMP #0
            if (Z)
            {
                LDY ZP.M0, X
                if (Z)
                {
                    DEX
                    if (MI) { break; }
                    continue;
                }
            }
            LDY #8
            loop
            {
                ASL ZP.M0, X
                ROL A                   // below 20: no carry out
                CMP #10
                if (C)
                {
                    SBC #10
                    INC ZP.M0, X
                }
                DEY
                if (Z) { break; }
            }
            DEX
            if (MI) { break; }
        }
    }

    // exchanges NEXT and TOP (keeps C)
    swapNextTop()
    {
        LDX #3
        loop
        {
            LDY ZP.TOP0, X
            LDA ZP.NEXT0, X
            STA ZP.TOP0, X
            STY ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
    }

    // A = the character
    printChar()
    {
        LDX # sysPrintChar
        JMP [ZP.BIOSDISPATCH]
    }

    // Out: C set if NEXT or TOP is NaN
    eitherNaN()
    {
        unpackBoth();
        kinds();
    }

    // Out: Z set if NEXT and TOP are both zeros (of either sign)
    bothZero()
    {
        LDA ZP.NEXT3
        ORA ZP.TOP3
        ASL A                           // drop the signs
        ORA ZP.NEXT2
        ORA ZP.NEXT1
        ORA ZP.NEXT0
        ORA ZP.TOP2
        ORA ZP.TOP1
        ORA ZP.TOP0
    }

    // C = NEXT == TOP
    EQ()
    {
        eitherNaN();
        if (C) { CLC return; }
        bothZero();
        if (Z) { SEC return; }
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            CMP ZP.TOP0, X
            if (NZ) { CLC return; }
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // C = NEXT < TOP
    LT()
    {
        eitherNaN();
        if (C) { CLC return; }
        bothZero();
        if (Z) { CLC return; }
        LDA ZP.NEXT3
        EOR ZP.TOP3
        if (MI)
        {
            LDA ZP.NEXT3                // different signs: NEXT < TOP if NEXT is negative
            ASL A
            return;
        }
        // same sign: equal patterns are not less; else compare the patterns from the top
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            CMP ZP.TOP0, X
            if (NZ) { break; }          // C = NEXT's pattern is the larger
            DEX
            if (MI) { CLC return; }
        }
        BIT ZP.NEXT3
        if (MI) { return; }             // negative: the larger pattern is the smaller number
        ROL A
        EOR #0x01
        LSR A
    }

    // X = #ZP.NEXT0 or #ZP.TOP0
    IsZero()
    {
        LDA 0x00, X
        ORA 0x01, X
        ORA 0x02, X
        if (Z)
        {
            LDA 0x03, X
            AND # 0x7F    // ignore the sign for -0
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
            DEY                         // keeps C
            if (Z) { break; }
        }
    }

    // Not equal comparison
    // Input:  ZP.NEXT, ZP.TOP = values to compare (IEEE floats)
    // Output: C set if NEXT != TOP, clear otherwise
    // Note:   NaN != anything (NaN included), per IEEE 754
    NE()
    {
        EQ();
        if (C) { CLC } else { SEC }
    }
    
    // Greater than or equal comparison
    // Input:  ZP.NEXT, ZP.TOP = values to compare (IEEE floats)
    // Output: C set if NEXT >= TOP, clear otherwise
    // Note:   (TOP < NEXT) or (NEXT == TOP), so a NaN gives clear, per IEEE 754
    GE()
    {
        swapNextTop();
        LT();                   // TOP < NEXT
        swapNextTop();   // NEXT and TOP back (C is kept)
        if (NC) { EQ(); }
    }
    
    // Less than or equal comparison
    // Input:  ZP.NEXT, ZP.TOP = values to compare (IEEE floats)
    // Output: C set if NEXT <= TOP, clear otherwise
    // Note:   (NEXT < TOP) or (NEXT == TOP), so a NaN gives clear, per IEEE 754
    LE()
    {
        LT();
        if (NC) { EQ(); }
    }
    
    // Greater than comparison
    // Input:  ZP.NEXT, ZP.TOP = values to compare (IEEE floats)
    // Output: C set if NEXT > TOP, clear otherwise; NEXT and TOP are kept
    GT()
    {
        swapNextTop();
        LT();                   // TOP < NEXT
        swapNextTop();   // NEXT and TOP back (C is kept)
    }
}

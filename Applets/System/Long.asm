unit Long
{
    // Signed 32-bit integers, LSB first, in ZP.NEXT and ZP.TOP. Results go to NEXT.
    // The BIOS has no integer maths calls but LongPrint: this unit is the implementation
    // (an applet carries only the methods it calls). TOP is never changed, Y is kept,
    // X is not. Scratch: M0..M15. Uses no other unit: outside itself it names only ZP's TOP,
    // NEXT, M0-M15, LastError and BIOSDISPATCH, and makes its one BIOS call by number.
    //
    // Mul, Div and Mod work on the magnitudes: M0..M3 = |TOP|, M4..M7 = |NEXT|,
    // M8..M11 = the remainder, M12 = scratch, M13 bit 7 = NEXT's sign,
    // M14 bit 7 = the result's sign.
    // (The source is kept short: asm on the board reads all of it for any program that uses it.)

    const byte divisionByZero = 0x30;   // ErrorID.DivisionByZero
    const byte sysLongPrint   = 0x3E;   // SysCall.LongPrint

    // NEXT = NEXT + TOP (wraps modulo 2^32). C set. Unrolled: loops add in their inner loops.
    Add()
    {
        CLC
        LDA ZP.NEXT0
        ADC ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.NEXT1
        ADC ZP.TOP1
        STA ZP.NEXT1
        LDA ZP.NEXT2
        ADC ZP.TOP2
        STA ZP.NEXT2
        LDA ZP.NEXT3
        ADC ZP.TOP3
        STA ZP.NEXT3
        SEC
    }

    // NEXT = NEXT - TOP (wraps modulo 2^32). C set.
    Sub()
    {
        SEC
        LDA ZP.NEXT0
        SBC ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.NEXT1
        SBC ZP.TOP1
        STA ZP.NEXT1
        LDA ZP.NEXT2
        SBC ZP.TOP2
        STA ZP.NEXT2
        LDA ZP.NEXT3
        SBC ZP.TOP3
        STA ZP.NEXT3
        SEC
    }

    // NEXT = NEXT * TOP (the low 32 bits). C set. Works on the magnitudes: both below 65536 is
    // mulSmall, otherwise mulWide.
    Mul()
    {
        absolutes();
        LDA ZP.M2
        ORA ZP.M3
        ORA ZP.M6
        ORA ZP.M7
        if (Z) { mulSmall(); } else { mulWide(); }
        LDX # ZP.NEXT0
        LDA ZP.M14
        if (MI) { negate(); }
        SEC
    }

    // NEXT = M5M4 * M1M0. The multiplier starts in NEXT's low half and shifts out of it as the
    // product shifts in; mul8 when one is below 256.
    mulSmall()
    {
        LDA ZP.M1
        if (Z)
        {
            // |TOP| < 256 multiplies
            LDA ZP.M0
            mul8();
            return;
        }
        LDA ZP.M5
        if (Z)
        {
            // |NEXT| < 256 multiplies |TOP|
            LDA ZP.M4
            PHA
            LDA ZP.M0
            STA ZP.M4
            LDA ZP.M1
            STA ZP.M5
            PLA
            mul8();
            return;
        }
        LDA ZP.M0
        STA ZP.NEXT0
        LDA ZP.M1
        STA ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDX #16
        LSR ZP.NEXT1
        ROR ZP.NEXT0
        loop
        {
            if (C)
            {
                CLC
                LDA ZP.NEXT2
                ADC ZP.M4
                STA ZP.NEXT2
                LDA ZP.NEXT3
                ADC ZP.M5
                STA ZP.NEXT3
            }
            ROR ZP.NEXT3
            ROR ZP.NEXT2
            ROR ZP.NEXT1
            ROR ZP.NEXT0
            DEX
            if (Z) { break; }
        }
    }

    // NEXT = M5M4 * A (24 bits), as mulSmall with 8 steps
    mul8()
    {
        STA ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDX #8
        LSR ZP.NEXT0
        loop
        {
            if (C)
            {
                CLC
                LDA ZP.NEXT1
                ADC ZP.M4
                STA ZP.NEXT1
                LDA ZP.NEXT2
                ADC ZP.M5
                STA ZP.NEXT2
            }
            ROR ZP.NEXT2
            ROR ZP.NEXT1
            ROR ZP.NEXT0
            DEX
            if (Z) { break; }
        }
    }

    // NEXT = M4..M7 * M0..M3, a byte of the narrower one at a time from the lowest; its top
    // byte stops when its bits run out
    mulWide()
    {
        LDA ZP.M2
        ORA ZP.M3
        if (NZ)
        {
            // |TOP| is wide: |NEXT| multiplies if it is narrower
            LDA ZP.M6
            ORA ZP.M7
            if (Z)
            {
                LDX #3
                loop
                {
                    LDA ZP.M0, X
                    PHA
                    LDA ZP.M4, X
                    STA ZP.M0, X
                    PLA
                    STA ZP.M4, X
                    DEX
                    if (MI) { break; }
                }
            }
        }
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        // M12 = the multiplier's top byte in use (0xFF: none)
        LDX #3
        loop
        {
            LDA ZP.M0, X
            if (NZ) { break; }
            DEX
            if (MI) { break; }
        }
        STX ZP.M12
        CPX #0xFF
        if (NZ)
        {
            // a multiplier byte at a time, from the lowest; the top one stops when its bits run out
            PHY
            LDX #0
            loop
            {
                LDY #8
                loop
                {
                    LSR ZP.M0, X
                    if (C)
                    {
                        CLC
                        LDA ZP.NEXT0
                        ADC ZP.M4
                        STA ZP.NEXT0
                        LDA ZP.NEXT1
                        ADC ZP.M5
                        STA ZP.NEXT1
                        LDA ZP.NEXT2
                        ADC ZP.M6
                        STA ZP.NEXT2
                        LDA ZP.NEXT3
                        ADC ZP.M7
                        STA ZP.NEXT3
                    }
                    ASL ZP.M4
                    ROL ZP.M5
                    ROL ZP.M6
                    ROL ZP.M7
                    LDA ZP.M0, X
                    if (Z)
                    {
                        CPX ZP.M12
                        if (Z) { break; }
                    }
                    DEY
                    if (Z) { break; }
                }
                CPX ZP.M12
                if (Z) { break; }
                INX
            }
            PLY
        }
    }

    // M0..M3 = |TOP|, M4..M7 = |NEXT|, M13 and M14 the signs
    absolutes()
    {
        LDA ZP.NEXT3
        STA ZP.M13
        EOR ZP.TOP3
        STA ZP.M14
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M0, X
            LDA ZP.NEXT0, X
            STA ZP.M4, X
            DEX
            if (MI) { break; }
        }
        LDX # ZP.M0
        LDA ZP.M3
        if (MI) { negate(); }
        LDX # ZP.M4
        LDA ZP.M7
        if (MI) { negate(); }
    }

    // negates the 32-bit value at zero page address X (X is kept)
    negate()
    {
        SEC
        LDA #0
        SBC 0x00, X
        STA 0x00, X
        LDA #0
        SBC 0x01, X
        STA 0x01, X
        LDA #0
        SBC 0x02, X
        STA 0x02, X
        LDA #0
        SBC 0x03, X
        STA 0x03, X
    }

    // NEXT = NEXT / TOP, truncated toward zero (-2147483648 / -1 = -2147483648).
    // C clear (DivisionByZero) if TOP = 0, NEXT unchanged.
    Div()
    {
        divide();
        if (NC) { return; }
        LDX # ZP.M4
        LDA ZP.M14
        result();
    }

    // NEXT = NEXT % TOP, with the sign of NEXT.
    // C clear (DivisionByZero) if TOP = 0, NEXT unchanged.
    Mod()
    {
        divide();
        if (NC) { return; }
        LDX # ZP.M8
        LDA ZP.M13
        result();
    }

    // NEXT = the value at zero page address X, negated if A (N) is negative. C set.
    result()
    {
        if (MI) { negate(); }
        LDA 0x00, X
        STA ZP.NEXT0
        LDA 0x01, X
        STA ZP.NEXT1
        LDA 0x02, X
        STA ZP.NEXT2
        LDA 0x03, X
        STA ZP.NEXT3
        SEC
    }

    // M4..M7 = |NEXT| / |TOP|, M8..M11 = the remainder. C clear (DivisionByZero) if TOP = 0.
    divide()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (Z)
        {
            LDA # divisionByZero
            STA ZP.LastError
            CLC
            return;
        }
        absolutes();
        STZ ZP.M8
        STZ ZP.M9
        STZ ZP.M10
        STZ ZP.M11
        LDA ZP.M1
        ORA ZP.M2
        ORA ZP.M3
        if (Z)
        {
            divideByByte();
            SEC
            return;
        }
        // A divisor of 256 or more. The dividend's leading zero bytes, and then as many bytes
        // as the divisor has above its lowest, give no quotient bits: they move up whole.
        LDX #32
        loop
        {
            LDA ZP.M7
            if (NZ) { break; }
            shiftByte();
            if (Z) { SEC return; }
        }
        LDA ZP.M3
        if (NZ)
        {
            LDA #3
        }
        else
        {
            LDA ZP.M2
            if (NZ) { LDA #2 } else { LDA #1 }
        }
        STA ZP.M15
        loop
        {
            shiftByte();
            if (Z) { SEC return; }
            DEC ZP.M15
            if (Z) { break; }
        }
        loop
        {
            ASL ZP.M4
            ROL ZP.M5
            ROL ZP.M6
            ROL ZP.M7
            ROL ZP.M8
            ROL ZP.M9
            ROL ZP.M10
            ROL ZP.M11
            // the remainder less the divisor, kept if it does not borrow
            SEC
            LDA ZP.M8
            SBC ZP.M0
            STA ZP.M15
            LDA ZP.M9
            SBC ZP.M1
            PHA
            LDA ZP.M10
            SBC ZP.M2
            PHA
            LDA ZP.M11
            SBC ZP.M3
            if (C)
            {
                STA ZP.M11
                PLA
                STA ZP.M10
                PLA
                STA ZP.M9
                LDA ZP.M15
                STA ZP.M8
                INC ZP.M4
            }
            else
            {
                PLA
                PLA
            }
            DEX
            if (Z) { break; }
        }
        SEC
    }

    // the remainder and dividend (M11..M4) up a byte; X = bits left, less 8 (Z if none)
    shiftByte()
    {
        LDA ZP.M10
        STA ZP.M11
        LDA ZP.M9
        STA ZP.M10
        LDA ZP.M8
        STA ZP.M9
        LDA ZP.M7
        STA ZP.M8
        LDA ZP.M6
        STA ZP.M7
        LDA ZP.M5
        STA ZP.M6
        LDA ZP.M4
        STA ZP.M5
        STZ ZP.M4
        TXA
        SEC
        SBC #8
        TAX
    }

    // M4..M7 / M0 (a divisor below 256), M8 = the remainder. A byte at a time from the top,
    // the remainder in A (plus C); a zero byte with a zero remainder is a zero quotient byte.
    divideByByte()
    {
        PHY
        LDA #0
        LDX #3
        loop
        {
            CMP #0
            if (Z)
            {
                LDY ZP.M4, X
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
                ASL ZP.M4, X
                ROL A
                if (C)
                {
                    // a 9-bit remainder is always >= the divisor (C is set)
                    SBC ZP.M0
                    INC ZP.M4, X
                }
                else
                {
                    CMP ZP.M0
                    if (C)
                    {
                        SBC ZP.M0
                        INC ZP.M4, X
                    }
                }
                DEY
                if (Z) { break; }
            }
            DEX
            if (MI) { break; }
        }
        STA ZP.M8
        PLY
    }

    // Prints TOP in decimal (with '-' if negative). The BIOS call LongPrint.
    Print()
    {
        LDX # sysLongPrint
        JMP [ZP.BIOSDISPATCH]
    }

    // Out: C = NEXT < TOP (signed, correct for any operands), Z = NEXT == TOP
    Compare()
    {
        SEC
        LDA ZP.NEXT0
        SBC ZP.TOP0
        STA ZP.M15
        LDA ZP.NEXT1
        SBC ZP.TOP1
        TSB ZP.M15
        LDA ZP.NEXT2
        SBC ZP.TOP2
        TSB ZP.M15
        // N and V of the whole subtraction (ORA keeps V)
        LDA ZP.NEXT3
        SBC ZP.TOP3
        TAX
        ORA ZP.M15
        STA ZP.M15
        TXA
        // overflow: the true sign is the opposite
        if (V) { EOR #0x80 }
        ASL A
        LDA ZP.M15
    }

    // Out: Z = NEXT == TOP
    same()
    {
        LDA ZP.NEXT0
        CMP ZP.TOP0
        if (NZ) { return; }
        LDA ZP.NEXT1
        CMP ZP.TOP1
        if (NZ) { return; }
        LDA ZP.NEXT2
        CMP ZP.TOP2
        if (NZ) { return; }
        LDA ZP.NEXT3
        CMP ZP.TOP3
    }

    // C = !C
    invert()
    {
        ROL A
        EOR #0x01
        LSR A
    }

    // C set if NEXT < TOP
    LT()
    {
        Compare();
    }

    // C set if NEXT >= TOP
    GE()
    {
        Compare();
        invert();
    }

    // C set if NEXT == TOP
    EQ()
    {
        same();
        CLC
        if (Z) { SEC }
    }

    // C set if NEXT != TOP
    NE()
    {
        same();
        CLC
        if (NZ) { SEC }
    }

    // C set if NEXT <= TOP
    LE()
    {
        Compare();
        if (Z) { SEC }
    }

    // C set if NEXT > TOP
    GT()
    {
        LE();
        invert();
    }
}

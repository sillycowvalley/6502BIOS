unit Long
{
    // Signed 32-bit integers, LSB first, in ZP.NEXT and ZP.TOP. Results go to NEXT.
    // The BIOS has no integer maths calls but LongPrint: this unit is the implementation
    // (an applet carries only the methods it calls). TOP is never changed, Y is kept,
    // X is not. Scratch: M0..M15. Uses no other unit: outside itself it names only ZP's TOP,
    // NEXT, M0-M15, LastError and BIOSDISPATCH, and makes its one BIOS call by number.

    const byte divisionByZero = 0x30;   // ErrorID.DivisionByZero
    const byte sysLongPrint   = 0x3E;   // SysCall.LongPrint

    // NEXT = NEXT + TOP (wraps modulo 2^32). C set.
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

    // NEXT = NEXT * TOP (the low 32 bits). C set.
    // Works on the magnitudes: both below 65536 is a 16 x 16 multiply (8 x 16 when one is
    // below 256), otherwise shift and add from the smaller one's lowest bit until no bits are left.
    Mul()
    {
        absolutes();
        LDA ZP.M2
        ORA ZP.M3
        ORA ZP.M6
        ORA ZP.M7
        if (Z)
        {
            LDA ZP.M5
            if (Z)
            {
                LDA ZP.M4               // |TOP| < 256 multiplies |NEXT|
                mul8();
            }
            else
            {
                LDA ZP.M1
                if (Z)
                {
                    LDX ZP.M0           // |NEXT| < 256 multiplies |TOP|
                    LDA ZP.M4
                    STA ZP.M0
                    LDA ZP.M5
                    STA ZP.M1
                    TXA
                    mul8();
                }
                else
                {
                    mul16();
                }
            }
        }
        else
        {
            mulWide();
        }
        LDA ZP.M14
        if (MI)
        {
            LDX # ZP.NEXT0
            negate();
        }
        SEC
    }

    // NEXT = M1M0 * A (24 bits; NEXT3 = 0)
    mul8()
    {
        STA ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDX #8
        LSR ZP.NEXT0                    // C = the multiplier's lowest bit
        loop
        {
            if (C)
            {
                CLC
                LDA ZP.NEXT1
                ADC ZP.M0
                STA ZP.NEXT1
                LDA ZP.NEXT2
                ADC ZP.M1
                STA ZP.NEXT2
            }
            ROR ZP.NEXT2                // the product shifts in as the multiplier shifts out
            ROR ZP.NEXT1
            ROR ZP.NEXT0
            DEX
            if (Z) { break; }
        }
    }

    // NEXT = M1M0 * M5M4
    mul16()
    {
        LDA ZP.M4
        STA ZP.NEXT0
        LDA ZP.M5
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
                ADC ZP.M0
                STA ZP.NEXT2
                LDA ZP.NEXT3
                ADC ZP.M1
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

    // NEXT = M0..M3 * M4..M7 (low 32 bits), from the smaller operand's lowest bit
    mulWide()
    {
        LDA ZP.M6
        ORA ZP.M7
        if (NZ)
        {
            LDA ZP.M2
            ORA ZP.M3
            if (Z)                      // |NEXT| is the small one: it multiplies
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
        loop
        {
            LDA ZP.M4
            ORA ZP.M5
            ORA ZP.M6
            ORA ZP.M7
            if (Z) { break; }           // no multiplier bits left
            LSR ZP.M7
            ROR ZP.M6
            ROR ZP.M5
            ROR ZP.M4
            if (C)
            {
                CLC
                LDA ZP.NEXT0
                ADC ZP.M0
                STA ZP.NEXT0
                LDA ZP.NEXT1
                ADC ZP.M1
                STA ZP.NEXT1
                LDA ZP.NEXT2
                ADC ZP.M2
                STA ZP.NEXT2
                LDA ZP.NEXT3
                ADC ZP.M3
                STA ZP.NEXT3
            }
            ASL ZP.M0
            ROL ZP.M1
            ROL ZP.M2
            ROL ZP.M3
        }
    }

    // M0..M3 = |NEXT|, M4..M7 = |TOP|, M13 bit 7 = the sign of NEXT,
    // M14 bit 7 = the sign of the product or quotient
    absolutes()
    {
        LDA ZP.NEXT3
        STA ZP.M13
        EOR ZP.TOP3
        STA ZP.M14
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.M0, X
            LDA ZP.TOP0, X
            STA ZP.M4, X
            DEX
            if (MI) { break; }
        }
        LDA ZP.M3
        if (MI)
        {
            LDX # ZP.M0
            negate();
        }
        LDA ZP.M7
        if (MI)
        {
            LDX # ZP.M4
            negate();
        }
    }

    // negates the 32-bit value at zero page address X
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
        LDA ZP.M14
        if (MI)
        {
            LDX # ZP.M0
            negate();
        }
        LDX #3
        loop
        {
            LDA ZP.M0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // NEXT = NEXT % TOP, with the sign of NEXT.
    // C clear (DivisionByZero) if TOP = 0, NEXT unchanged.
    Mod()
    {
        divide();
        if (NC) { return; }
        LDA ZP.M13
        if (MI)
        {
            LDX # ZP.M8
            negate();
        }
        LDX #3
        loop
        {
            LDA ZP.M8, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // M0..M3 = |NEXT| / |TOP|, M8..M11 = the remainder. C clear (DivisionByZero) if TOP = 0.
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
        LDA ZP.M5
        ORA ZP.M6
        ORA ZP.M7
        if (Z)
        {
            divideByByte();
        }
        else
        {
            divideWide();
        }
        SEC
    }

    // M0..M3 / M4 (a divisor below 256): the remainder fits in A (plus C). The dividend is
    // divided a byte at a time from the top; a zero byte with a zero remainder gives a zero
    // quotient byte at once (numbers with leading zero bytes are quick).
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
                LDY ZP.M0, X
                if (Z)                  // 0 remainder, 0 byte: quotient byte 0, remainder 0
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
                ROL A
                if (C)
                {
                    SBC ZP.M4           // 9-bit remainder: always >= the divisor (C is set)
                    INC ZP.M0, X
                }
                else
                {
                    CMP ZP.M4
                    if (C)
                    {
                        SBC ZP.M4
                        INC ZP.M0, X
                    }
                }
                DEY
                if (Z) { break; }
            }
            DEX
            if (MI) { break; }
        }
        STA ZP.M8
        STZ ZP.M9
        STZ ZP.M10
        STZ ZP.M11
        PLY
    }

    // M0..M3 / M4..M7 (a divisor of 256 or more). Leading zero bytes of the dividend, and as
    // many bytes as the divisor has above its lowest, go straight into the remainder (no
    // quotient bit can come from them); the bits left are divided one at a time.
    divideWide()
    {
        STZ ZP.M8
        STZ ZP.M9
        STZ ZP.M10
        STZ ZP.M11
        LDA #1                          // M15 = the divisor's bytes above its lowest
        LDX ZP.M6
        if (NZ) { LDA #2 }
        LDX ZP.M7
        if (NZ) { LDA #3 }
        STA ZP.M15
        LDX #32
        loop
        {
            LDA ZP.M3
            if (NZ) { break; }
            shiftByte();                // a leading zero byte
            if (Z) { return; }          // a zero dividend
        }
        loop
        {
            shiftByte();
            if (Z) { return; }          // the dividend is smaller than the divisor
            DEC ZP.M15
            if (Z) { break; }
        }
        loop
        {
            ASL ZP.M0
            ROL ZP.M1
            ROL ZP.M2
            ROL ZP.M3
            ROL ZP.M8
            ROL ZP.M9
            ROL ZP.M10
            ROL ZP.M11
            SEC
            LDA ZP.M8
            SBC ZP.M4
            STA ZP.M12
            LDA ZP.M9
            SBC ZP.M5
            STA ZP.M14
            LDA ZP.M10
            SBC ZP.M6
            PHA
            LDA ZP.M11
            SBC ZP.M7
            if (C)
            {
                STA ZP.M11
                PLA
                STA ZP.M10
                LDA ZP.M14
                STA ZP.M9
                LDA ZP.M12
                STA ZP.M8
                INC ZP.M0
            }
            else
            {
                PLA
            }
            DEX
            if (Z) { break; }
        }
        LDA ZP.M13                      // the quotient's sign again (M14 was scratch)
        EOR ZP.TOP3
        STA ZP.M14
    }

    // the remainder and dividend (M11..M8, M3..M0) up a byte; X = bits left, less 8 (Z if none)
    shiftByte()
    {
        LDA ZP.M10
        STA ZP.M11
        LDA ZP.M9
        STA ZP.M10
        LDA ZP.M8
        STA ZP.M9
        LDA ZP.M3
        STA ZP.M8
        LDA ZP.M2
        STA ZP.M3
        LDA ZP.M1
        STA ZP.M2
        LDA ZP.M0
        STA ZP.M1
        STZ ZP.M0
        TXA
        SEC
        SBC #8
        TAX
    }

    // Prints TOP in decimal (with '-' if negative). The BIOS call LongPrint.
    Print()
    {
        LDX # sysLongPrint
        JMP [ZP.BIOSDISPATCH]
    }

    // Out: C = NEXT < TOP (signed, correct for any operands), Z = NEXT == TOP
    compare()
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
        LDA ZP.NEXT3
        SBC ZP.TOP3                     // N and V of the full subtraction
        TAX
        ORA ZP.M15                     // ORA keeps V
        STA ZP.M15
        TXA                             // N = sign of the difference, V kept
        if (V)
        {
            EOR #0x80                   // overflow: the true sign is the opposite
        }
        ASL A                           // C = NEXT < TOP
        LDA ZP.M15                     // Z = equal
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
        compare();
    }

    // C set if NEXT >= TOP
    GE()
    {
        compare();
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
        compare();
        if (Z) { SEC }
    }

    // C set if NEXT > TOP
    GT()
    {
        LE();
        invert();
    }
}

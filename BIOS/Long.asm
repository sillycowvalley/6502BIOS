unit Long
{
    // Signed 32-bit integers, LSB first, in ZP.NEXT and ZP.TOP. Results go to NEXT.
    // TOP is never changed. Scratch: M0..M12.

    // NEXT = NEXT + TOP
    Add()
    {
        CLC                             // unrolled: the VM adds in its inner loops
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

    // NEXT = NEXT - TOP
    Sub()
    {
        SEC                             // unrolled: the VM adds in its inner loops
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

    // NEXT = NEXT * TOP (low 32 bits; the same for signed and unsigned). Shift and add from
    // the multiplier's lowest bit, stopping when no bits are left: a small multiplier is
    // quick. The operand with the smaller top half is the multiplier.
    Mul()
    {
        LDA ZP.TOP2
        ORA ZP.TOP3
        if (NZ)
        {
            LDA ZP.NEXT2
            ORA ZP.NEXT3
        }
        LDX #3
        if (Z)                          // TOP is small (or NEXT is not): TOP multiplies
        {
            loop
            {
                LDA ZP.NEXT0, X
                STA ZP.M0, X            // M0..M3 = multiplicand
                LDA ZP.TOP0, X
                STA ZP.M4, X            // M4..M7 = multiplier
                STZ ZP.NEXT0, X         // NEXT = product
                DEX
                if (MI) { break; }
            }
        }
        else                            // NEXT is small: NEXT multiplies
        {
            loop
            {
                LDA ZP.TOP0, X
                STA ZP.M0, X
                LDA ZP.NEXT0, X
                STA ZP.M4, X
                STZ ZP.NEXT0, X
                DEX
                if (MI) { break; }
            }
        }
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
        SEC
    }

    // M0..M3 = M0..M3 / M4..M7, M8..M11 = remainder (unsigned). Uses X.
    DivideUnsigned()
    {
        LDA ZP.M5
        ORA ZP.M6
        ORA ZP.M7
        if (Z)
        {
            divideByByte();             // decimal printing and most C divisions
            return;
        }
        STZ ZP.M8
        STZ ZP.M9
        STZ ZP.M10
        STZ ZP.M11
        LDX #32
        loop                            // leading zero bytes of the dividend: 8 steps each that
        {                               // leave the remainder 0, so move the bytes up instead
            LDA ZP.M3
            if (NZ) { break; }
            CPX #8
            if (Z) { break; }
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
            PHA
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
                PLA
                STA ZP.M9
                LDA ZP.M12
                STA ZP.M8
                INC ZP.M0
            }
            else
            {
                PLA
                PLA
            }
            DEX
            if (Z) { break; }
        }
    }

    // DivideUnsigned when the divisor is below 256: the remainder fits in A (plus C). The
    // dividend is divided a byte at a time from the top; a zero byte with a zero remainder
    // gives a zero quotient byte at once (numbers with leading zero bytes are quick).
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

    // M0..M3 = |NEXT|, M4..M7 = |TOP|, divide. M13 bit 7 = sign of NEXT,
    // M14 bit 7 = sign of the quotient. C clear (DivisionByZero) if TOP = 0.
    divide()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (Z)
        {
            LDA # ErrorID.DivisionByZero
            SysCalls.Error();
            return;
        }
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
            Negate();
        }
        LDA ZP.M7
        if (MI)
        {
            LDX # ZP.M4
            Negate();
        }
        DivideUnsigned();
        SEC
    }

    // negates the 32-bit value at zero page address X (X ends 4 higher). Uses Y.
    Negate()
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

    // NEXT = NEXT / TOP, truncated toward zero
    Div()
    {
        divide();
        if (NC) { return; }
        LDA ZP.M14
        if (MI)
        {
            LDX # ZP.M0
            Negate();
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

    // NEXT = NEXT % TOP, with the sign of NEXT
    Mod()
    {
        divide();
        if (NC) { return; }
        LDA ZP.M13
        if (MI)
        {
            LDX # ZP.M8
            Negate();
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

    // Prints TOP in decimal (with '-' if negative). TOP is preserved.
    Print()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M0, X
            DEX
            if (MI) { break; }
        }
        LDA ZP.M3
        if (MI)
        {
            LDA #'-'
            Serial.WriteChar();
            LDX # ZP.M0
            Negate();
        }
        LDY #0
        loop
        {
            LDA #10
            STA ZP.M4
            STZ ZP.M5
            STZ ZP.M6
            STZ ZP.M7
            DivideUnsigned();
            LDA ZP.M8
            PHA                         // digits come out lowest first
            INY
            LDA ZP.M0
            ORA ZP.M1
            ORA ZP.M2
            ORA ZP.M3
            if (Z) { break; }
        }
        loop
        {
            PLA
            ORA #'0'
            Serial.WriteChar();
            DEY
            if (Z) { break; }
        }
        SEC
    }

    // Out: C = NEXT < TOP (signed, correct for any operands), Z = NEXT == TOP
    compare()
    {
        SEC
        LDA ZP.NEXT0
        SBC ZP.TOP0
        STA ZP.TEMP
        LDA ZP.NEXT1
        SBC ZP.TOP1
        TSB ZP.TEMP
        LDA ZP.NEXT2
        SBC ZP.TOP2
        TSB ZP.TEMP
        LDA ZP.NEXT3
        SBC ZP.TOP3                     // N and V of the full subtraction
        TAX
        ORA ZP.TEMP                     // ORA keeps V
        STA ZP.TEMP
        TXA                             // N = sign of the difference, V kept
        if (V)
        {
            EOR #0x80                   // overflow: the true sign is the opposite
        }
        ASL A                           // C = NEXT < TOP
        LDA ZP.TEMP                     // Z = equal
    }

    LT()
    {
        compare();
    }

    GE()
    {
        compare();
        invert();
    }

    // C = !C
    invert()
    {
        ROL A
        EOR #0x01
        LSR A
    }

    EQ()
    {
        compare();
        CLC
        if (Z) { SEC }
    }

    NE()
    {
        compare();
        CLC
        if (NZ) { SEC }
    }

    LE()
    {
        compare();
        if (Z) { SEC }
    }

    GT()
    {
        LE();
        invert();
    }
}

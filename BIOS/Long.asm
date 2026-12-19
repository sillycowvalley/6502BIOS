unit Long
{
    // What the BIOS itself needs of 32-bit maths: LongPrint, the divide by a byte behind it
    // and TimeSeconds, and CFile's byte count. The other integer maths is native code in
    // Applets/System/Long.asm. Scratch: M0..M4.

    // NEXT = IDY * ACC (16 x 16 bits, unsigned: the byte count of an FRead or FWrite).
    // The multiplier (IDY) shifts out of NEXT's low half as the product shifts in.
    MulWords()
    {
        LDA ZP.IDYL
        STA ZP.NEXT0
        LDA ZP.IDYH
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
                ADC ZP.ACCL
                STA ZP.NEXT2
                LDA ZP.NEXT3
                ADC ZP.ACCH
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

    // M0..M3 = M0..M3 / M4 (unsigned, M4 not 0), A = the remainder. Uses X; keeps Y. The
    // dividend is divided a byte at a time from the top, the remainder in A (plus C); a zero
    // byte with a zero remainder gives a zero quotient byte at once.
    DivideByByte()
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
        PLY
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

    // M0..M3 = TOP. Uses X.
    TopToM0()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M0, X
            DEX
            if (MI) { break; }
        }
    }

    // Prints TOP in decimal (with '-' if negative). TOP is preserved.
    Print()
    {
        TopToM0();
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
            DivideByByte();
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
}

unit CMath
{
    // The C runtime's multiply, divide and remainder (Applets/C/Docs/CC.md): TOP = NEXT op TOP.
    uses "CZP"

    const byte crtR0   = 0x5F;           // Mul16's product, divide's remainder
    const byte crtR1   = 0x60;
    const byte crtSign = 0x61;           // the signs
    const byte r32     = 0x62;           // 0x62-0x65: Mul32's product, Div32's remainder

    // TOP0-3 = NEXT0-3 * TOP0-3 for longs (the low 32 bits). On the sizes, the smaller one
    // as the multiplier, so its loop runs once for each of that one's bits.
    Mul32()
    {
        signs32();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            CMP ZP.NEXT0, X
            if (NZ) { break; }
            DEX
            if (MI) { break; }
        }
        if (C)
        {
            // TOP >= NEXT: swap them
            LDX #3
            loop
            {
                LDA ZP.TOP0, X
                LDY ZP.NEXT0, X
                STA ZP.NEXT0, X
                STY ZP.TOP0, X
                DEX
                if (MI) { break; }
            }
        }
        STZ r32
        STZ r32+1
        STZ r32+2
        STZ r32+3
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            ORA ZP.TOP2
            ORA ZP.TOP3
            if (Z) { break; }       // no more bits
            LSR ZP.TOP3
            ROR ZP.TOP2
            ROR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA r32
                ADC ZP.NEXT0
                STA r32
                LDA r32+1
                ADC ZP.NEXT1
                STA r32+1
                LDA r32+2
                ADC ZP.NEXT2
                STA r32+2
                LDA r32+3
                ADC ZP.NEXT3
                STA r32+3
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
        }
        r32ToTop();
        LDA crtSign
        AND #0x01                   // the signs differ
        if (NZ) { negateTop32(); }
    }

    // TOP0-3 = NEXT0-3 / TOP0-3 for longs, toward zero
    Div32()
    {
        signs32();
        divide32();
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        LDA crtSign
        AND #0x01
        if (NZ) { negateTop32(); }
    }

    // TOP0-3 = NEXT0-3 % TOP0-3 for longs, with the sign of NEXT
    Mod32()
    {
        signs32();
        divide32();
        r32ToTop();
        LDA crtSign
        AND #0x80
        if (NZ) { negateTop32(); }
    }

    r32ToTop()
    {
        LDX #3
        loop
        {
            LDA r32, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }

    // crtSign: bit 7 NEXT was negative, bit 0 the signs differ; NEXT and TOP made positive
    signs32()
    {
        STZ crtSign
        LDA ZP.NEXT3
        if (MI)
        {
            LDA #0x81
            STA crtSign
            SEC
            LDX #0xFC                   // -4 up to 0: INX keeps C, the borrow
            loop
            {
                LDA #0
                SBC ZP.NEXT0+4, X
                STA ZP.NEXT0+4, X
                INX
                if (Z) { break; }
            }
        }
        LDA ZP.TOP3
        if (MI)
        {
            LDA crtSign
            EOR #0x01
            STA crtSign
            negateTop32();
        }
    }

    negateTop32()
    {
        SEC
        LDX #0xFC                       // -4 up to 0: INX keeps C, the borrow
        loop
        {
            LDA #0
            SBC ZP.TOP0+4, X
            STA ZP.TOP0+4, X
            INX
            if (Z) { break; }
        }
    }

    // NEXT0-3 = NEXT0-3 / TOP0-3, r32 = the remainder (unsigned). A divisor under 256 is
    // divideBytes(); for a larger one, leading zero bytes of the dividend are skipped.
    divide32()
    {
        STZ r32
        STZ r32+1
        STZ r32+2
        STZ r32+3
        LDA ZP.TOP1
        ORA ZP.TOP2
        ORA ZP.TOP3
        if (Z)
        {
            LDX #3
            divideBytes();
            STA r32
            return;
        }
        LDX #32
        loop
        {
            LDA ZP.NEXT3
            if (NZ) { break; }
            CPX #8
            if (Z) { break; }
            LDA ZP.NEXT2
            STA ZP.NEXT3
            LDA ZP.NEXT1
            STA ZP.NEXT2
            LDA ZP.NEXT0
            STA ZP.NEXT1
            STZ ZP.NEXT0
            TXA
            SEC
            SBC #8
            TAX
        }
        loop
        {
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            ROL r32
            ROL r32+1
            ROL r32+2
            ROL r32+3
            SEC
            LDA r32
            SBC ZP.TOP0
            PHA
            LDA r32+1
            SBC ZP.TOP1
            PHA
            LDA r32+2
            SBC ZP.TOP2
            PHA
            LDA r32+3
            SBC ZP.TOP3
            if (C)
            {
                STA r32+3
                PLA
                STA r32+2
                PLA
                STA r32+1
                PLA
                STA r32
                INC ZP.NEXT0
            }
            else
            {
                PLA
                PLA
                PLA
            }
            DEX
            if (Z) { break; }
        }
    }

    // TOP0-1 = NEXT0-1 * TOP0-1 for ints (the low 16 bits): the sizes multiplied (Mul16U),
    // the product negated if the signs differ
    Mul16()
    {
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            LDA ZP.TOP1
            if (MI)
            {
                SEC
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
                Mul16U();
                return;
            }
            Mul16U();
            negateTop();
            return;
        }
        LDA ZP.TOP1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.TOP0
            STA ZP.TOP0
            LDA #0
            SBC ZP.TOP1
            STA ZP.TOP1
            Mul16U();
            negateTop();
            return;
        }
        Mul16U();
    }

    // TOP0-1 = NEXT0-1 * TOP0-1, unsigned (the low 16 bits, the same as for ints): what cc calls
    // when both are known not negative. Two bytes: 8 x 8 bits, unrolled; else the smaller one as
    // the multiplier, so its loop runs once for each of that one's bits.
    Mul16U()
    {
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // 8 x 8 bits: the product's low byte shifted into TOP0 as its bits shift out
            LSR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }     // (A = 0)
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            STA ZP.TOP1
            return;
        }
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
    }

    // TOP0-1 = NEXT0-1 / TOP0-1 for ints, toward zero: the sizes divided (Div16U), the
    // quotient negated if the signs differ
    Div16()
    {
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            LDA ZP.TOP1
            if (MI)
            {
                negateTop();
                Div16U();
                return;
            }
            Div16U();
            negateTop();
            return;
        }
        LDA ZP.TOP1
        if (MI)
        {
            negateTop();
            Div16U();
            negateTop();
            return;
        }
        Div16U();
    }

    // TOP0-1 = NEXT0-1 % TOP0-1 for ints, with the sign of NEXT: the sizes' remainder (Mod16U),
    // negated if NEXT was negative
    Mod16()
    {
        LDA ZP.TOP1
        if (MI) { negateTop(); }
        LDA ZP.NEXT1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
            Mod16U();
            negateTop();
            return;
        }
        Mod16U();
    }

    // TOP0-1 = NEXT0-1 % TOP0-1, unsigned: what cc calls when both are known not negative
    Mod16U()
    {
        Div16U();
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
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

    // TOP0-1 = NEXT0-1 / TOP0-1, unsigned: what cc calls when both are known not negative.
    // crtR0-1 = the remainder. Shift and subtract, a pass for each quotient bit that can be set,
    // the quotient shifted into NEXT as the dividend shifts out.
    Div16U()
    {
        LDA ZP.TOP1
        if (Z)
        {
            // a divisor under 256: the high byte's passes if it is not under the divisor (else
            // it starts the remainder), then the low byte's, the remainder in A
            LDA ZP.NEXT1
            if (NZ)
            {
                CMP ZP.TOP0
                if (C)
                {
                    LDA #0
                    LDX #1
                    dividePasses();
                }
                else
                {
                    STZ ZP.NEXT1
                }
            }
            BIT ZP.TOP0
            if (MI)
            {
                LDX #0
                dividePasses();
                STA crtR0
                STZ crtR1
                quotient();
                return;
            }
            // a divisor under 128: the low byte's passes unrolled (see dividePasses)
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            ROL A
            CMP ZP.TOP0
            if (C) { SBC ZP.TOP0 }
            ROL ZP.NEXT0
            STA crtR0
            STZ crtR1
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            return;
        }
        // a divisor of 256 or more: a quotient under 256, 8 passes with the remainder starting
        // as the dividend's high byte. While the remainder is under 128, a pass cannot reach the
        // divisor (the shift keeps it under 256): only the shift.
        LDA ZP.NEXT1
        STZ ZP.NEXT1
        STZ crtR1
        if (Z)
        {
            // a dividend under 256: the quotient is 0
            LDA ZP.NEXT0
            STA crtR0
            STZ ZP.TOP0
            STZ ZP.TOP1
            return;
        }
        LDX #8
        loop
        {
            CMP #0x80
            if (C) { break; }
            ASL ZP.NEXT0
            ROL A
            DEX
            if (Z) { break; }
        }
        STA crtR0
        CPX #0
        if (NZ)
        {
            loop
            {
                ASL ZP.NEXT0
                ROL crtR0
                ROL crtR1
                LDA crtR1
                CMP ZP.TOP1
                if (C)
                {
                    // the high bytes do not rule it out
                    LDA crtR0
                    SBC ZP.TOP0             // (C set)
                    TAY
                    LDA crtR1
                    SBC ZP.TOP1
                    if (C)
                    {
                        STA crtR1
                        STY crtR0
                        INC ZP.NEXT0
                    }
                }
                DEX
                if (Z) { break; }
            }
        }
        quotient();
    }

    // TOP0-1 = the quotient (NEXT0-1)
    quotient()
    {
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
    }

    // NEXT's byte X = itself / TOP0 (a divisor under 256), with the remainder A (under TOP0)
    // coming in and going out: 8 passes, each quotient bit shifted in as a dividend bit shifts out.
    // A divisor under 128 cannot take the remainder past 8 bits. Munts: Y
    dividePasses()
    {
        LDY #8
        BIT ZP.TOP0
        if (PL)
        {
            loop
            {
                ROL ZP.NEXT0, X         // (the first: C is shifted out by the last)
                ROL A
                CMP ZP.TOP0
                if (C) { SBC ZP.TOP0 }  // C stays set: a quotient bit
                DEY
                if (Z) { break; }
            }
            ROL ZP.NEXT0, X
            return;
        }
        loop
        {
            ROL ZP.NEXT0, X
            ROL A
            if (C)
            {
                SBC ZP.TOP0             // (C set: no borrow in) 9 bits: past the divisor
                SEC                     // a quotient bit
            }
            else
            {
                CMP ZP.TOP0
                if (C) { SBC ZP.TOP0 }
            }
            DEY
            if (Z) { break; }
        }
        ROL ZP.NEXT0, X
    }

    // NEXT0-X = NEXT0-X / TOP0 (a divisor under 256), A = the remainder: a byte at a time,
    // from NEXT's byte X down, the remainder in A (C its 9th bit). Leading zero bytes are
    // skipped, and the first byte under the divisor starts the remainder: no passes for either.
    // Munts: X, Y
    divideBytes()
    {
        loop
        {
            LDA ZP.NEXT0, X
            if (NZ)
            {
                CMP ZP.TOP0
                if (C)
                {
                    LDA #0              // this byte has a quotient bit: passes from it
                    break;
                }
                STZ ZP.NEXT0, X         // under the divisor: its quotient byte is 0
                DEX
                if (MI) { return; }
                break;
            }
            CPX #0
            if (Z) { break; }           // (8 passes for 0 / 0, as ever)
            DEX
        }
        loop
        {
            LDY #8
            loop
            {
                ASL ZP.NEXT0, X
                ROL A
                if (C)
                {
                    SBC ZP.TOP0         // (C set: no borrow in)
                    INC ZP.NEXT0, X
                }
                else
                {
                    CMP ZP.TOP0
                    if (C)
                    {
                        SBC ZP.TOP0
                        INC ZP.NEXT0, X
                    }
                }
                DEY
                if (Z) { break; }
            }
            DEX
            if (MI) { break; }
        }
    }
}

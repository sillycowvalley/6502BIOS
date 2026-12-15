unit CMath32
{
    // The C runtime's long multiply, divide and remainder (Applets/C/Docs/CC.md): TOP0-3 =
    // NEXT0-3 op TOP0-3. A program that has none does not read this unit.
    uses "CZP"

    const byte crtSign = 0x61;           // the signs
    const byte r32     = 0x62;           // 0x62-0x65: Mul's product, the divide's remainder

    // TOP0-3 = NEXT0-3 * TOP0-3 for longs (the low 32 bits). On the sizes, the smaller one
    // as the multiplier, so its loop runs once for each of that one's bits.
    Mul()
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
                LDX #0xFC                   // -4 up to 0: INX keeps C, the carry
                loop
                {
                    LDA r32+4, X
                    ADC ZP.NEXT0+4, X
                    STA r32+4, X
                    INX
                    if (Z) { break; }
                }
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
    Div()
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
    Mod()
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

    // NEXT's byte X = itself / TOP0 (a divisor under 256), with the remainder A (under TOP0)
    // coming in and going out: 8 passes, each quotient bit shifted in as a dividend bit shifts
    // out (the first shifts in C, which the last shifts out), the remainder 9 bits at most.
    // Munts: Y
    dividePasses()
    {
        LDY #8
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
                if (C) { SBC ZP.TOP0 }  // C stays set: a quotient bit
            }
            DEY
            if (Z) { break; }
        }
        ROL ZP.NEXT0, X
    }

    // NEXT0-X = NEXT0-X / TOP0 (a divisor under 256), A = the remainder: a byte at a time,
    // from NEXT's byte X down (dividePasses). Leading zero bytes are skipped, and the first byte
    // under the divisor starts the remainder: no passes for either. Munts: X, Y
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
            dividePasses();
            DEX
            if (MI) { break; }
        }
    }
}

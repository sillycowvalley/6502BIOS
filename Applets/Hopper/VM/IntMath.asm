unit IntMath
{
    friend Runtime;
    // The VM's 16-bit multiply and divide, checked (Applets/Hopper/VM/Docs/HVM.md): the second value op
    // the top, the result in the second's place, X one up. Y is not kept (the handler keeps it in
    // PCY). Scratch: ZP.TOP, ZP.NEXT, ZP.ACC, T2 (the signs).

    // NEXT = the second value, TOP = the top; X one up
    load()
    {
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        LDA Runtime.VSLO1, X
        STA ZP.NEXT0
        LDA Runtime.VSHI1, X
        STA ZP.NEXT1
        INX
    }

    // A, ACC's high byte in the top value
    storeAcc()
    {
        LDA ZP.ACCL
        STA Runtime.VSLO, X
        LDA ZP.ACCH
        STA Runtime.VSHI, X
    }

    // NEXT = |NEXT|, TOP = |TOP|; T2 bit 7 = the signs differ, bit 6 = NEXT was negative
    absolutes()
    {
        STZ Runtime.T2
        LDA ZP.NEXT1
        if (MI)
        {
            LDA #0b11000000
            STA Runtime.T2
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
        }
        LDA ZP.TOP1
        if (MI)
        {
            LDA Runtime.T2
            EOR #0b10000000
            STA Runtime.T2
            SEC
            LDA #0
            SBC ZP.TOP0
            STA ZP.TOP0
            LDA #0
            SBC ZP.TOP1
            STA ZP.TOP1
        }
    }

    // ACC = NEXT * TOP, unsigned. C set if the product does not fit in 16 bits. The smaller one
    // multiplies, stopping when its bits run out.
    multiply()
    {
        LDA ZP.NEXT1
        CMP ZP.TOP1
        if (Z)
        {
            LDA ZP.NEXT0
            CMP ZP.TOP0
        }
        if (NC)               // NEXT < TOP: swap them
        {
            LDY ZP.TOP0
            LDA ZP.NEXT0
            STA ZP.TOP0
            STY ZP.NEXT0
            LDY ZP.TOP1
            LDA ZP.NEXT1
            STA ZP.TOP1
            STY ZP.NEXT1
        }
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // both under 256: the product fits, so no overflow tests; stops when the
            // multiplier's bits run out
            STZ ZP.ACCL
            STZ ZP.ACCH
            loop
            {
                LSR ZP.TOP0
                if (C)
                {
                    CLC
                    LDA ZP.ACCL
                    ADC ZP.NEXT0
                    STA ZP.ACCL
                    LDA ZP.ACCH
                    ADC ZP.NEXT1
                    STA ZP.ACCH
                    LDA ZP.TOP0
                }
                if (Z) { break; }
                ASL ZP.NEXT0
                ROL ZP.NEXT1
            }
            CLC
            return;
        }
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LSR ZP.TOP1       // the next bit of the multiplier
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA ZP.ACCL
                ADC ZP.NEXT0
                STA ZP.ACCL
                LDA ZP.ACCH
                ADC ZP.NEXT1
                STA ZP.ACCH
                if (C) { return; }
            }
            LDA ZP.TOP0       // no multiplier bits left: done
            ORA ZP.TOP1
            if (Z)
            {
                CLC
                return;
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            if (C) { return; } // the multiplicand overflows with bits still to add
        }
    }

    // MULW (UNCHECKED): the low 16 bits of the product, which are the same signed or unsigned
    MulWrap()
    {
        load();
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LSR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA ZP.ACCL
                ADC ZP.NEXT0
                STA ZP.ACCL
                LDA ZP.ACCH
                ADC ZP.NEXT1
                STA ZP.ACCH
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
        }
        storeAcc();
    }

    MulUnsigned()
    {
        load();
        multiply();
        if (C) { Runtime.Overflow(); }
        storeAcc();
    }

    MulSigned()
    {
        load();
        mulSigned();
    }

    // MulSigned with NEXT and TOP loaded and X at the result's place (MULLL's way in)
    mulSigned()
    {
        absolutes();
        multiply();
        if (C) { Runtime.Overflow(); }
        BIT Runtime.T2
        if (MI)
        {
            // negative: at most 0x8000
            LDA ZP.ACCH
            CMP #0x80
            if (C)
            {
                if (NZ) { Runtime.Overflow(); }
                LDA ZP.ACCL
                if (NZ) { Runtime.Overflow(); }
            }
            SEC
            LDA #0
            SBC ZP.ACCL
            STA ZP.ACCL
            LDA #0
            SBC ZP.ACCH
            STA ZP.ACCH
        }
        else
        {
            LDA ZP.ACCH
            if (MI) { Runtime.Overflow(); }
        }
        storeAcc();
    }

    // A: bit 0 set = the remainder (else the quotient), bit 1 set = signed (truncated toward zero,
    // the remainder with the dividend's sign). By 0: fault 0x04; -32768 / -1: fault 0x0D.
    Divide()
    {
        STA Runtime.T3
        load();
        divide();
    }

    // Divide with T3 the kind, NEXT and TOP loaded and X at the result's place (DIVLL's and
    // DIVIB's way in)
    divide()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        if (Z) { Runtime.DivisionByZero(); }
        STZ Runtime.T2
        LDA Runtime.T3
        AND #0b00000010
        if (NZ)
        {
            // -32768 / -1 does not fit
            LDA ZP.TOP0
            AND ZP.TOP1
            CMP #0xFF
            if (Z)
            {
                LDA ZP.NEXT1
                CMP #0x80
                if (Z)
                {
                    LDA ZP.NEXT0
                    if (Z)
                    {
                        LDA Runtime.T3
                        AND #0b00000001
                        if (Z) { Runtime.Overflow(); }
                    }
                }
            }
            absolutes();
        }

        LDA ZP.TOP1
        if (Z)
        {
            // a divisor below 256: the remainder (under it) fits in A. Each step shifts the
            // dividend's next bit into it and subtracts the divisor where it fits (a 9-bit
            // remainder always does); the carry is the quotient bit, which the next ROL brings
            // into NEXT as the dividend's next bit leaves it. A byte of NEXT at a time from the
            // top, its 8 steps unrolled; a high byte under the divisor is the first remainder
            // (its quotient byte is 0).
            PHX
            LDA ZP.NEXT1
            CMP ZP.TOP0
            if (C)
            {
                LDX #1
                LDA #0        // the remainder
            }
            else
            {
                STZ ZP.NEXT1
                LDX #0
            }
            loop
            {
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X
                ROL A
                if (C) { SBC ZP.TOP0 SEC } else { CMP ZP.TOP0 if (C) { SBC ZP.TOP0 } }
                ROL ZP.NEXT0, X   // the last quotient bit in
                DEX
                if (MI) { break; }
            }
            PLX
            STA ZP.ACCL
            STZ ZP.ACCH
        }
        else
        {
            // a divisor of 256 or more: the quotient is under 256, so the high byte is the first
            // remainder; shift NEXT0 into it, subtract TOP where it fits, 8 steps
            LDA ZP.NEXT1
            STA ZP.ACCL
            STZ ZP.ACCH
            STZ ZP.NEXT1
            LDY #8
            loop
            {
                ASL ZP.NEXT0
                ROL ZP.ACCL
                ROL ZP.ACCH
                if (C)
                {
                    // a 17-bit remainder is always at least TOP
                    LDA ZP.ACCL
                    SBC ZP.TOP0       // C is set
                    STA ZP.ACCL
                    LDA ZP.ACCH
                    SBC ZP.TOP1
                    STA ZP.ACCH
                    INC ZP.NEXT0
                }
                else
                {
                    SEC
                    LDA ZP.ACCL
                    SBC ZP.TOP0
                    STA Runtime.T4
                    LDA ZP.ACCH
                    SBC ZP.TOP1
                    if (C)            // it fits
                    {
                        STA ZP.ACCH
                        LDA Runtime.T4
                        STA ZP.ACCL
                        INC ZP.NEXT0
                    }
                }
                DEY
                if (Z) { break; }
            }
        }

        LDA Runtime.T3
        AND #0b00000001
        if (NZ)
        {
            BIT Runtime.T2        // the remainder takes the dividend's sign
            if (V)
            {
                SEC
                LDA #0
                SBC ZP.ACCL
                STA ZP.ACCL
                LDA #0
                SBC ZP.ACCH
                STA ZP.ACCH
            }
            storeAcc();
            return;
        }
        BIT Runtime.T2            // the quotient is negative when the signs differ
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
        }
        LDA ZP.NEXT0
        STA Runtime.VSLO, X
        LDA ZP.NEXT1
        STA Runtime.VSHI, X
    }
}

unit FloatLiteral
{
    // A float literal's value, made exactly as the IDE makes it (the IEEE single nearest to the
    // decimal, ties to even; src/Hopper6502.Hopper/Compiler/Lexer.cs). The lexer gives it the
    // digits one at a time (Digit), then the exponent (Make): the value is the digits, as a whole
    // number N, times 10^p. Make finds the nearest single by long division in whole numbers,
    // N * 2^k / 10^-p (or N * 10^p / 2^-k) to 24 significant bits, rounded with the exact
    // remainder. Up to 19 significant digits (zeros past them are fine), p from -45 to 38, and no
    // value so small that the single would lose bits (below about 1.2E-38) or too big for one.

    const byte flSlots = 0x97;              // 0x97-0x9F
    const byte t       = flSlots+0;
    const byte m0      = flSlots+1;
    const byte m1      = flSlots+2;
    const byte m2      = flSlots+3;
    const byte p       = flSlots+4;         // the power of ten (signed)
    const byte bitsN   = flSlots+5;
    const byte zeros   = flSlots+6;         // the zero bits brought down after N's
    const byte e       = flSlots+7;         // the single's exponent field
    const byte count   = flSlots+8;

    // the numbers, 24 bytes each (10^19 * 10^38 and 10^45 fit), low byte first
    const byte size = 24;
    const byte[] bigN = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };   // the dividend
    const byte[] bigD = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };   // the divisor
    const byte[] bigR = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };   // the remainder
    const byte[] quot = { 0, 0, 0, 0 };                                          // the quotient
    // between Digit and Make: the significant digits, the places after the point, the zeros
    // dropped from the whole part, refused (not 0), k's size and k's sign (1: below 0)
    const byte[] state = { 0, 0, 0, 0, 0, 0 };
    const byte sDigits  = 0;
    const byte sPlaces  = 1;
    const byte sDropped = 2;
    const byte sRefused = 3;
    const byte sK       = 4;
    const byte sKNeg    = 5;

    // A new literal: no digits yet.
    Clear()
    {
        LDX #(size - 1)
        loop
        {
            STZ bigN, X
            DEX
            if (MI) { break; }
        }
        LDX #5
        loop
        {
            STZ state, X
            DEX
            if (MI) { break; }
        }
    }

    // One digit, A (0-9); C set if it is after the point.
    Digit()
    {
        PHP
        STA t
        // a zero before any significant digit: only counted as a place
        LDA state + sDigits
        ORA t
        if (Z)
        {
            PLP
            if (C) { countPlace(); }
            return;
        }
        LDA state + sDigits
        CMP #19
        if (C)
        {
            // past 19 significant digits: a zero is dropped (counted in the whole part, and not a
            // place after the point); anything else is refused
            LDA t
            if (NZ) { INC state + sRefused PLP return; }
            PLP
            if (NC)
            {
                INC state + sDropped
                if (Z) { INC state + sRefused }
            }
            return;
        }
        INC state + sDigits
        PLP
        if (C) { countPlace(); }
        LDA t
        times10Plus();          // N = N * 10 + t (it fits: at most 19 digits)
    }

    countPlace()
    {
        INC state + sPlaces
        if (Z) { INC state + sRefused }
    }

    // N = N * 10 + A
    times10Plus()
    {
        STA t                   // the carry into each byte
        LDX #0
        loop
        {
            // the byte * 10 + t: m1 low, m0 high
            STZ m0
            LDA bigN, X
            ASL A
            ROL m0
            STA m1              // * 2
            LDA m0
            STA m2
            LDA m1
            ASL A
            ROL m0
            ASL A
            ROL m0              // * 8
            CLC
            ADC m1
            STA m1
            LDA m0
            ADC m2
            STA m0              // * 10
            CLC
            LDA m1
            ADC t
            STA bigN, X
            LDA m0
            ADC #0
            STA t
            INX
            CPX #size
            if (Z) { break; }
        }
    }

    // big number at X: shifted left one place, C in at the bottom (carry kept through the bytes)
    shiftN()
    {
        LDX #0
        LDY #size
        loop
        {
            ROL bigN, X
            INX
            DEY
            if (Z) { break; }
        }
    }
    shiftD()
    {
        LDX #0
        LDY #size
        loop
        {
            ROL bigD, X
            INX
            DEY
            if (Z) { break; }
        }
    }
    shiftR()
    {
        LDX #0
        LDY #size
        loop
        {
            ROL bigR, X
            INX
            DEY
            if (Z) { break; }
        }
    }

    // The literal's float into NEXT (its bits), C set; C clear if it cannot be made exactly.
    // A = the exponent written after 'e' (0-255), X = 1 if it was negative.
    Make()
    {
        // p = exponent - places + dropped, each at most 60
        CMP #61
        if (C) { CLC return; }
        CPX #0
        if (NZ)
        {
            EOR #0xFF
            CLC
            ADC #1
        }
        STA p
        LDA state + sPlaces
        CMP #61
        if (C) { CLC return; }
        LDA state + sDropped
        CMP #61
        if (C) { CLC return; }
        LDA p
        SEC
        SBC state + sPlaces
        CLC
        ADC state + sDropped
        STA p
        LDA state + sRefused
        if (NZ) { CLC return; }
        // zero is zero
        LDX #(size - 1)
        loop
        {
            LDA bigN, X
            if (NZ) { break; }
            DEX
            if (MI)
            {
                STZ ZP.NEXT0
                STZ ZP.NEXT1
                STZ ZP.NEXT2
                STZ ZP.NEXT3
                SEC
                return;
            }
        }
        // p from -45 to 38
        LDA p
        if (MI)
        {
            CMP #(256 - 45)
            if (NC) { CLC return; }
        }
        else
        {
            CMP #39
            if (C) { CLC return; }
        }
        // D = 1
        LDX #(size - 1)
        loop
        {
            STZ bigD, X
            DEX
            if (MI) { break; }
        }
        INC bigD
        LDA p
        if (MI)
        {
            // D = 10^-p
            EOR #0xFF
            CLC
            ADC #1
            STA count
            loop
            {
                tenTimesD();        // (10^45 fits)
                DEC count
                if (Z) { break; }
            }
        }
        else
        {
            // N = N * 10^p
            STA count
            loop
            {
                LDA count
                if (Z) { break; }
                LDA #0
                times10Plus();
                DEC count
            }
        }
        // k = 24 + bits(D) - bits(N)
        LDA #(bigN % 256)
        LDY #(bigN / 256)
        bits();
        STA bitsN
        LDA #(bigD % 256)
        LDY #(bigD / 256)
        bits();
        CLC
        ADC #24
        STA t                       // 24 + bits(D), at most 174
        STZ zeros
        STZ state + sKNeg
        CMP bitsN
        if (C)
        {
            SEC
            SBC bitsN
            STA state + sK
            STA zeros               // k zero bits brought down after N's
        }
        else
        {
            // k below 0: D = D << -k, and N's bits alone brought down
            INC state + sKNeg
            LDA bitsN
            SEC
            SBC t
            STA state + sK
            STA count
            loop
            {
                CLC
                shiftD();
                DEC count
                if (Z) { break; }
            }
        }
        // R = 0, the quotient 0
        LDX #(size - 1)
        loop
        {
            STZ bigR, X
            DEX
            if (MI) { break; }
        }
        STZ quot
        STZ quot+1
        STZ quot+2
        STZ quot+3
        // N's top bit to the top of bigN: (size * 8 - bits(N)) places
        SEC
        LDA #(size * 8)
        SBC bitsN
        STA count
        loop
        {
            LDA count
            if (Z) { break; }
            CLC
            shiftN();
            DEC count
        }
        CLC
        LDA bitsN
        ADC zeros
        STA count                   // the bits to bring down (24 + bits(D): at most 174)
        loop
        {
            // R = 2R + the next bit (N's, from the top, then zeros)
            CLC
            shiftN();               // C = the bit
            shiftR();
            // R >= D: R -= D and a 1 in the quotient
            compareRD();
            if (C)
            {
                LDX #0
                LDY #size
                SEC
                loop
                {
                    LDA bigR, X
                    SBC bigD, X
                    STA bigR, X
                    INX
                    DEY
                    if (Z) { break; }
                }
                SEC
            }
            ROL quot
            ROL quot+1
            ROL quot+2
            ROL quot+3
            DEC count
            if (Z) { break; }
        }
        // the exponent field: 150 - k (127 + 23), checked to be 1-254 at the end
        LDA state + sKNeg
        if (NZ)
        {
            LDA state + sK
            CLC
            ADC #150
            if (C) { CLC return; }  // far too big
        }
        else
        {
            LDA #150
            SEC
            SBC state + sK
            if (NC) { CLC return; } // far too small
        }
        STA e
        // 25 bits: the lowest is the rounding bit, the remainder the rest
        LDA quot+3
        AND #0x01
        if (NZ)
        {
            LDA quot
            AND #1
            STA t                   // the rounding bit
            LSR quot+3
            ROR quot+2
            ROR quot+1
            ROR quot
            INC e
            if (Z) { CLC return; }
            LDA t
            if (NZ)
            {
                // round up when the remainder is not 0, or the quotient is odd
                isZeroR();
                if (NC) { roundUp(); }
                else
                {
                    LDA quot
                    AND #1
                    if (NZ) { roundUp(); }
                }
            }
        }
        else
        {
            // 24 bits: 2R against D
            CLC
            shiftR();
            compareRD();
            if (C)
            {
                if (NZ) { roundUp(); }
                else
                {
                    LDA quot
                    AND #1
                    if (NZ) { roundUp(); }
                }
            }
        }
        // the exponent field in 1..254
        LDA e
        if (Z) { CLC return; }
        CMP #255
        if (C) { CLC return; }
        // the bits: the exponent field in 30..23, the quotient's low 23 bits
        LDA quot
        STA ZP.NEXT0
        LDA quot+1
        STA ZP.NEXT1
        LDA quot+2
        AND #0x7F
        STA ZP.NEXT2
        LDA e
        LSR A
        STA ZP.NEXT3
        if (C)
        {
            LDA ZP.NEXT2
            ORA #0x80
            STA ZP.NEXT2
        }
        SEC
    }

    // quot += 1; 2^24 becomes 2^23 with the exponent one more (255: refused by Make)
    roundUp()
    {
        INC quot
        if (Z)
        {
            INC quot+1
            if (Z)
            {
                INC quot+2
                if (Z) { INC quot+3 }
            }
        }
        LDA quot+3
        if (NZ)
        {
            LSR quot+3
            ROR quot+2
            ROR quot+1
            ROR quot
            INC e
            if (Z) { DEC e }        // keep 255: refused
        }
    }

    // C set if R >= D, and Z set too if they are equal
    compareRD()
    {
        LDX #(size - 1)
        loop
        {
            LDA bigR, X
            CMP bigD, X
            if (NZ) { return; }
            DEX
            if (MI) { break; }
        }
        LDA #0
        CMP #0                      // equal: C and Z set
    }

    // C set if R is 0
    isZeroR()
    {
        LDX #(size - 1)
        loop
        {
            LDA bigR, X
            if (NZ) { CLC return; }
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // D = D * 10 (it fits: at most 10^45): D * 2 into R, D * 8, then their sum
    tenTimesD()
    {
        CLC
        shiftD();
        LDX #(size - 1)
        loop
        {
            LDA bigD, X
            STA bigR, X
            DEX
            if (MI) { break; }
        }
        CLC
        shiftD();
        CLC
        shiftD();
        LDX #0
        LDY #size
        CLC
        loop
        {
            LDA bigD, X
            ADC bigR, X
            STA bigD, X
            INX
            DEY
            if (Z) { break; }
        }
    }

    // A = how many bits the number at A (low), Y (high) needs (0 for 0)
    bits()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDY #(size - 1)
        loop
        {
            LDA [ZP.STR], Y
            if (NZ) { break; }
            DEY
            if (MI) { LDA #0 return; }
        }
        // Y = the top byte that is not 0: Y * 8 + the bits of A
        STA t
        TYA
        ASL A
        ASL A
        ASL A
        TAX
        loop
        {
            INX
            LSR t
            if (Z) { break; }
        }
        TXA
    }
}

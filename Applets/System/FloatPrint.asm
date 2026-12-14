unit FloatPrint
{
    // Float.Print's decimal digits: a part of System/Float.asm (a friend, using its unpackBoth
    // and kind), apart to keep each file under the BIOS's 32K. Also ZP's TOP, NEXT, M0-M17 and
    // BIOSDISPATCH.

    const byte sysPrintChar = 0x24;     // SysCall.PrintChar

    // Prints TOP with A (0..9) fraction digits, rounded halves away from zero (Docs/API.md).
    // Keeps TOP and NEXT; up to 50 bytes of stack.
    // Digits of N (M0..M15): |x| = m * 2^e; N = m * 2^e (e >= 0), else m * 10^A / 2^-e rounded.
    Print()
    {
        CMP #10
        if (C) { LDA #9 }
        STA ZP.M17              // the fraction digits
        Float.unpackBoth();     // b = TOP (a = NEXT, not used)
        LDY #6
        Float.kind();
        STA ZP.M16              // the kind, for now
        CMP #3                  // Kind.NaN
        if (Z)
        {
            LDA #'n' printChar();
            LDA #'a' printChar();
            LDA #'n' printChar();
            return;
        }
        LDA Float.bSign
        if (MI)
        {
            LDA #'-' printChar();
        }
        LDA ZP.M16
        CMP #2                  // Kind.Inf
        if (Z)
        {
            LDA #'i' printChar();
            LDA #'n' printChar();
            LDA #'f' printChar();
            return;
        }
        CMP #0                  // Kind.Zero
        if (Z)
        {
            STZ Float.bMant0    // zero (denormals too): m = 0
            STZ Float.bMant1
            STZ Float.bMant2
        }
        LDA Float.bExp
        STA ZP.M16              // the exponent
        LDA Float.bMant0        // N = m
        STA ZP.M0
        LDA Float.bMant1
        STA ZP.M1
        LDA Float.bMant2
        STA ZP.M2
        LDX #3
        clearFrom();
        LDA ZP.M16
        CMP #150
        if (C)
        {
            SBC #150            // e >= 0: N = m << e, then A zeros
            STA ZP.M16
            loop
            {
                LDA ZP.M16
                CMP #8
                if (NC) { break; }
                LDX #15         // up a byte
                loop
                {
                    LDA ZP.M0 - 1, X
                    STA ZP.M0, X
                    DEX
                    if (Z) { break; }
                }
                STZ ZP.M0
                LDA ZP.M16
                SBC #8          // C is set
                STA ZP.M16
            }
            loop
            {
                LDA ZP.M16
                if (Z) { break; }
                ASL ZP.M0
                LDX #1
                loop
                {
                    ROL ZP.M0, X
                    INX
                    TXA         // keeps C
                    EOR #16
                    if (Z) { break; }
                }
                DEC ZP.M16
            }
            LDX ZP.M17          // the fraction's zeros are N's lowest digits
            STX ZP.M16          // the digits pushed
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
            LDX ZP.M17          // e < 0: N = m * 10^A (below 2^54)
            loop
            {
                CPX #0
                if (Z) { break; }
                times10();
                DEX
            }
            LDX #8
            clearFrom();
            LDA #150            // s = -e = 150 - exponent: N = (N >> (s - 1) + 1) >> 1
            SEC
            SBC ZP.M16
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
            STZ ZP.M16
        }
        loop                    // the digits, lowest first, at least A + 1 of them
        {
            divide10();
            ORA #'0'
            PHA
            INC ZP.M16
            LDA ZP.M16
            CMP ZP.M17
            if (Z) { continue; }  // not more than A yet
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
            if (Z) { break; }   // N = 0
        }
        loop
        {
            LDA ZP.M16
            CMP ZP.M17
            if (Z)
            {
                LDA ZP.M17
                if (NZ)
                {
                    LDA #'.' printChar();
                }
            }
            PLA
            printChar();
            DEC ZP.M16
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
                ROL A           // below 20: no carry out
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

    // A = the character
    printChar()
    {
        LDX # sysPrintChar
        JMP [ZP.BIOSDISPATCH]
    }
}

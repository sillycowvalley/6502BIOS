program Crunch
{
    // Interface Age, June 1980, "Assignment: Benchmark": the Prime Number
    // Cruncher. For each N to 1000 the K from 2 to 500, L = INT(N / K): L of 0
    // prints N; L of 1 goes on; N/K with a fraction goes on; a whole N/K ends
    // N unprinted; a K loop that runs out prints N. It prints 1 and the 168
    // primes to 997, 169 numbers, after 60195 trials of a K.
    //
    // The magazine allowed integer variables, so this follows the integer
    // listing every compiled language uses (M > L is "L times K is short of
    // N"):
    //
    //     printf("Starting:\n");
    //     for (n = 1; n <= 1000; n++) {
    //         composite = 0;
    //         for (k = 2; k <= 500; k++) {
    //             l = n / k;
    //             if (l == 0) {
    //                 break;
    //             }
    //             if (l != 1) {
    //                 if (l * k == n) {
    //                     composite = 1;
    //                     break;
    //                 }
    //             }
    //         }
    //         if (composite == 0) {
    //             printf("%d ", n);
    //         }
    //     }
    //     printf("%c\nFinished.\n", 7);
    //
    // Every division and multiplication is made, unsigned (every operand is
    // positive). Time it with the shell's time (`time crunch`). The same work
    // in C and VM assembly: Applets/C/Samples/crunch.c and
    // Applets/VM/Samples/Crunch.vma.

    #define CPU_65C02S

    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"
    uses "../Applets/System/Long"
    uses "../Applets/System/Shared"

    const uint lastN = 1000;
    const uint lastK = 500;

    const byte nL  = 0x60;
    const byte nH  = 0x61;
    const byte kL  = 0x62;
    const byte kH  = 0x63;

    // udivide(): dN = dN / dV, dR = the remainder
    const byte dNL = 0x64;
    const byte dNH = 0x65;
    const byte dVL = 0x66;
    const byte dVH = 0x67;
    const byte dRL = 0x68;
    const byte dRH = 0x69;

    // umultiply(): mR = mA * mB
    const byte mAL = 0x6A;
    const byte mAH = 0x6B;
    const byte mBL = 0x6C;
    const byte mBH = 0x6D;
    const byte mRL = 0x6E;
    const byte mRH = 0x6F;

    const string startingText = "Starting:\n";
    const string finishedText = "Finished.\n";

    // dN = dN / dV (unsigned 16 bit), dR = dN % dV: shift and subtract, a pass
    // for each quotient bit that can be set. A divisor under 256 keeps the
    // remainder in A (C its 9th bit); when the dividend's high byte is under
    // the divisor, the quotient's high byte is 0 and the remainder starts as
    // that byte: 8 passes. A divisor of 256 or more makes a quotient under
    // 256: 8 passes, the remainder starting as the high byte.
    // Munts: A, X, Y
    udivide()
    {
        LDA dVH
        if (Z)
        {
            LDA dNH
            CMP dVL
            if (C)
            {
                // the quotient's high byte is not 0: 16 passes
                LDX #16
                LDA #0
                loop
                {
                    ASL dNL
                    ROL dNH
                    ROL A
                    if (C)
                    {
                        SBC dVL                 // (C set: no borrow in)
                        INC dNL
                    }
                    else
                    {
                        CMP dVL
                        if (C)
                        {
                            SBC dVL
                            INC dNL
                        }
                    }
                    DEX
                    if (Z) { break; }
                }
                STA dRL
                STZ dRH
                return;
            }
            STZ dNH
            LDX #8
            loop
            {
                ASL dNL
                ROL A
                if (C)
                {
                    SBC dVL                     // (C set: no borrow in)
                    INC dNL
                }
                else
                {
                    CMP dVL
                    if (C)
                    {
                        SBC dVL
                        INC dNL
                    }
                }
                DEX
                if (Z) { break; }
            }
            STA dRL
            STZ dRH
            return;
        }
        // a divisor of 256 or more
        LDA dNH
        STA dRL
        STZ dRH
        STZ dNH
        if (Z)
        {
            // a dividend under 256: the quotient is 0
            LDA dNL
            STA dRL
            STZ dNL
            return;
        }
        LDX #8
        loop
        {
            ASL dNL
            ROL dRL
            ROL dRH
            LDA dRL
            if (C)
            {
                // C set: past 16 bits, so past the divisor
                SBC dVL
                STA dRL
                LDA dRH
                SBC dVH
                STA dRH
                INC dNL
            }
            else
            {
                SEC
                SBC dVL
                TAY
                LDA dRH
                SBC dVH
                if (C)
                {
                    STA dRH
                    STY dRL
                    INC dNL
                }
            }
            DEX
            if (Z) { break; }
        }
    }

    // mR = mA * mB (unsigned 16 bit): a pass for each bit of mB, until none
    // is left
    // Munts: A, mA, mB
    umultiply()
    {
        STZ mRL
        STZ mRH
        loop
        {
            LDA mBL
            ORA mBH
            if (Z) { break; }
            LSR mBH
            ROR mBL
            if (C)
            {
                CLC
                LDA mRL
                ADC mAL
                STA mRL
                LDA mRH
                ADC mAH
                STA mRH
            }
            ASL mAL
            ROL mAH
        }
    }

    // C set if N is printed (a prime, or 1), clear if it is composite
    trials()
    {
        LDA #2
        STA kL
        STZ kH
        loop
        {
            // l = n / k
            LDA nL
            STA dNL
            LDA nH
            STA dNH
            LDA kL
            STA dVL
            LDA kH
            STA dVH
            udivide();

            LDA dNH
            if (Z)
            {
                LDA dNL
                if (Z)
                {
                    SEC                 // l == 0: printed
                    return;
                }
                CMP #1
            }
            if (NZ)                     // Z here is l == 1
            {
                // l * k == n: composite
                LDA dNL
                STA mBL
                LDA dNH
                STA mBH
                LDA kL
                STA mAL
                LDA kH
                STA mAH
                umultiply();
                LDA mRL
                CMP nL
                if (Z)
                {
                    LDA mRH
                    CMP nH
                    if (Z)
                    {
                        CLC
                        return;
                    }
                }
            }

            // k++, to 500
            INC kL
            if (Z) { INC kH }
            LDA kL
            CMP #((lastK + 1) % 256)
            if (Z)
            {
                LDA kH
                CMP #((lastK + 1) / 256)
                if (Z)
                {
                    SEC                 // ran out: printed
                    return;
                }
            }
        }
    }

    Hopper()
    {
        LDA #(startingText % 256)
        STA ZP.STRL
        LDA #(startingText / 256)
        STA ZP.STRH
        Print.String();

        LDA #1
        STA nL
        STZ nH
        loop
        {
            trials();
            if (C)
            {
                LDA nL
                STA ZP.TOP0
                LDA nH
                STA ZP.TOP1
                STZ ZP.TOP2
                STZ ZP.TOP3
                Long.Print();
                Print.Space();
            }

            // n++, to 1000
            LDA nL
            CMP #(lastN % 256)
            if (Z)
            {
                LDA nH
                CMP #(lastN / 256)
                if (Z) { break; }
            }
            INC nL
            if (Z) { INC nH }
        }

        LDA #7
        Print.Char();
        Print.NewLine();
        LDA #(finishedText % 256)
        STA ZP.STRL
        LDA #(finishedText / 256)
        STA ZP.STRH
        Print.String();
    }
}

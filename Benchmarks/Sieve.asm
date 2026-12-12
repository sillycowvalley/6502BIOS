program Sieve
{
    // The BYTE sieve: Jim Gilbreath, "A High-Level Language Benchmark", BYTE, September 1981.
    // The Sieve of Eratosthenes over odd numbers, SIZE = 8190, ten iterations. Each iteration
    // sets all 8191 flags, scans every one, strikes out the multiples of each prime it finds
    // and counts the primes. The answer is 1899. Gilbreath's C listing, which this follows:
    //
    //     printf("10 iterations\n");
    //     for (iter = 1; iter <= 10; iter++) {
    //         count = 0;
    //         for (i = 0; i <= size; i++)
    //             flags[i] = true;
    //         for (i = 0; i <= size; i++)
    //             if (flags[i]) {
    //                 prime = i + i + 3;
    //                 k = i + prime;
    //                 while (k <= size) {
    //                     flags[k] = false;
    //                     k += prime;
    //                 }
    //                 count++;
    //             }
    //     }
    //     printf("\n%d primes\n", count);
    //
    // The flags are 8191 bytes from the heap, starting on a page boundary, so flags[i] is
    // [ptr], Y with ptr = the page of i and Y = the low byte of i. A strike keeps the address
    // of flags[k] and tests it against the address of flags[8190].
    // Timed from "10 iterations" to the count, as the article timed it.

    #define CPU_65C02S

    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"
    uses "../Applets/System/Time"
    uses "../Applets/System/Long"
    uses "../Applets/System/Shared"
    uses "../Applets/System/Memory"
    uses "Stopwatch"

    const uint size     = 8190;

    const byte baseH    = 0x60;   // page of flags[0]
    const byte endL     = 0x61;   // address of flags[size]
    const byte endH     = 0x62;
    const byte ptr      = 0x63;   // 0x63-0x64: page of flags[i] (low byte 0)
    const byte ptrL     = 0x63;
    const byte ptrH     = 0x64;
    const byte kp       = 0x65;   // 0x65-0x66: address of flags[k]
    const byte kpL      = 0x65;
    const byte kpH      = 0x66;
    const byte primeL   = 0x67;
    const byte primeH   = 0x68;
    const byte countL   = 0x69;
    const byte countH   = 0x6A;
    const byte iter     = 0x6B;

    const string iterationsText = "10 iterations\n";
    const string primesText     = " primes\n";
    const string noMemoryText   = "Not enough memory\n";

    // flags[0..size] = true
    fill()
    {
        LDA baseH
        STA ptrH
        STZ ptrL
        LDA #1
        LDX #((size + 1) / 256)     // 31 whole pages
        loop
        {
            LDY #0
            loop
            {
                STA [ptr], Y
                INY
                if (Z) { break; }
            }
            INC ptrH
            DEX
            if (Z) { break; }
        }
        LDY #((size + 1) % 256)     // and 255 bytes of the last page
        loop
        {
            DEY
            STA [ptr], Y
            if (Z) { break; }
        }
    }

    // One pass of the scan: count = the primes, every multiple struck out
    scan()
    {
        STZ countL
        STZ countH
        LDA baseH
        STA ptrH
        STZ ptrL
        LDY #0
        loop
        {
            LDA [ptr], Y
            if (NZ)
            {
                // prime = i + i + 3, i = (ptrH - baseH) * 256 + Y
                LDA ptrH
                SEC
                SBC baseH
                STA primeH
                TYA
                ASL A
                ROL primeH
                CLC
                ADC #3
                STA primeL
                if (C) { INC primeH }

                // kp = &flags[i] + prime = &flags[k]
                TYA
                CLC
                ADC primeL
                STA kpL
                LDA ptrH
                ADC primeH
                STA kpH

                loop
                {
                    // while (k <= size)
                    LDA endL
                    CMP kpL
                    LDA endH
                    SBC kpH
                    if (NC) { break; }

                    LDA #0
                    STA [kp]                // flags[k] = false

                    CLC                     // k += prime
                    LDA kpL
                    ADC primeL
                    STA kpL
                    LDA kpH
                    ADC primeH
                    STA kpH
                }

                INC countL                  // count++
                if (Z) { INC countH }
            }

            CPY endL                        // i == size: done
            if (Z)
            {
                LDA ptrH
                CMP endH
                if (Z) { break; }
            }
            INY                             // i++
            if (Z) { INC ptrH }
        }
    }

    Hopper()
    {
        // 8191 flags and up to 255 bytes to reach a page boundary
        LDA #((size + 1 + 255) % 256)
        STA ZP.ACCL
        LDA #((size + 1 + 255) / 256)
        STA ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            LDA #(noMemoryText % 256)
            STA ZP.STRL
            LDA #(noMemoryText / 256)
            STA ZP.STRH
            Print.String();
            return;
        }
        LDA ZP.IDXH
        LDX ZP.IDXL
        if (NZ)
        {
            INC A
        }
        STA baseH
        CLC
        ADC #(size / 256)
        STA endH
        LDA #(size % 256)
        STA endL

        LDA #(iterationsText % 256)
        STA ZP.STRL
        LDA #(iterationsText / 256)
        STA ZP.STRH
        Print.String();
        Stopwatch.Start();

        LDA #10
        STA iter
        loop
        {
            fill();
            scan();
            DEC iter
            if (Z) { break; }
        }

        Print.NewLine();
        LDA countL
        STA ZP.TOP0
        LDA countH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(primesText % 256)
        STA ZP.STRL
        LDA #(primesText / 256)
        STA ZP.STRH
        Print.String();
        Stopwatch.Stop();
    }
}

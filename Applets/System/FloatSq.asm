unit FloatSq
{
    // FloatMul's tables and its squares (apart to keep each file under 10,000 bytes: no
    // pre-built image). Uses Float's registers by name (a friend) and ZP's M0-M17, ACC and IDX
    // (kept) and BIOSDISPATCH.
    uses "Float"
    friend FloatMul;

    // Mul's quarter squares, 512 bytes each from the page in tablePage, built by the first Mul
    // in the heap: sqLo, sqHi = i * i / 4 and nsqLo, nsqHi = (i - 255)^2 / 4 for i = 0..511, so
    // a * b = sq[a + b] - nsq[255 - a + b]. tablePage is 0 before the first Mul, 1 if the heap
    // had no room (then Float.MulTo multiplies).
    const byte[] tablePage = { 0 };

    const byte sA = ZP.M0;      // sqLo + a, with Y = b
    const byte sB = ZP.M5;      // sqHi + a
    const byte sC = ZP.M11;     // nsqLo + 255 - a
    const byte sD = ZP.M13;     // nsqHi + 255 - a
    const byte q0 = ZP.M7;      // the product: aMant2..0, r2, r1, q0 (q0 low)

    // Builds the tables (2K and up to a page to align them, from the heap) and sets tablePage.
    // Keeps X, ACC and IDX. Uses M0-M11.
    buildTables()
    {
        PHX
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        STZ ZP.ACCL
        LDA #9                  // 0x0900: 2K and a page
        STA ZP.ACCH
        LDX #0x00               // SysCall.MemAllocate
        bios();
        LDA #1
        if (C)
        {
            LDA ZP.IDXL         // the first whole page
            CMP #1
            LDA ZP.IDXH
            ADC #0
            STA ZP.M1           // the page; M0: sqLo, M2: sqHi
            INC A
            INC A
            STA ZP.M3
            INC A
            INC A
            STA ZP.M9           // M8: nsqLo, M10: nsqHi
            INC A
            INC A
            STA ZP.M11
            STZ ZP.M0
            STZ ZP.M2
            STZ ZP.M8
            STZ ZP.M10
            STZ ZP.M4           // sq: M5..M4
            STZ ZP.M5
            STZ ZP.M6           // its step to the next: M7..M6 (i + 1) / 2
            STZ ZP.M7
            LDX #2
            loop                // sq[i] for i = 0..511
            {
                LDY #0
                loop
                {
                    LDA ZP.M4
                    STA [ZP.M0], Y
                    LDA ZP.M5
                    STA [ZP.M2], Y
                    TYA
                    LSR A
                    if (C)      // i odd: one more
                    {
                        INC ZP.M6
                        if (Z) { INC ZP.M7 }
                    }
                    CLC
                    LDA ZP.M4
                    ADC ZP.M6
                    STA ZP.M4
                    LDA ZP.M5
                    ADC ZP.M7
                    STA ZP.M5
                    INY
                    if (Z) { break; }
                }
                INC ZP.M1
                INC ZP.M3
                DEX
                if (Z) { break; }
            }
            DEC ZP.M1           // back to the first pages
            DEC ZP.M1
            DEC ZP.M3
            DEC ZP.M3
            loop                // nsq[i] = sq[255 - i] for i = 0..255 (Y = 0)
            {
                TYA
                EOR #0xFF
                TAY
                LDA [ZP.M0], Y
                TAX
                LDA [ZP.M2], Y
                PHA
                TYA
                EOR #0xFF
                TAY
                PLA
                STA [ZP.M10], Y
                TXA
                STA [ZP.M8], Y
                INY
                if (Z) { break; }
            }
            INC ZP.M0           // nsq[256 + i] = sq[1 + i]
            INC ZP.M2
            INC ZP.M9
            INC ZP.M11
            loop
            {
                LDA [ZP.M0], Y
                STA [ZP.M8], Y
                LDA [ZP.M2], Y
                STA [ZP.M10], Y
                INY
                if (Z) { break; }
            }
            LDA ZP.M1
        }
        STA tablePage
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        PLX
    }

    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }

    // aMant2..0, aGuard (expL/H one up for a product in [2, 4)) = b's mantissa squared, by
    // the tables: the cross products a0a1, a0a2, a1a2, twice, and the squares a0a0, a1a1,
    // a2a2 (sq[a + a]: the pointers' a with Y = a)
    mulSquare()
    {
        LDA Float.expH                // (M12 and M13 are sC and sD: the exponent waits on the stack)
        PHA
        LDA Float.expL
        PHA
        sqPointers();
        LDA Float.bMant0
        STA sA
        STA sB
        EOR #0xFF
        STA sC
        STA sD
        LDY Float.bMant1              // a0 a1 at r1
        sqPair();
        STA Float.r1
        STY Float.r2
        LDY Float.bMant2              // a0 a2 at r2
        sqPair();
        ADC Float.r2
        STA Float.r2
        TYA
        ADC #0
        STA Float.aMant0
        LDA Float.bMant1
        STA sA
        STA sB
        EOR #0xFF
        STA sC
        STA sD
        LDY Float.bMant2              // a1 a2 at aMant0
        sqPair();
        ADC Float.aMant0
        STA Float.aMant0
        TYA
        ADC #0
        STA Float.aMant1
        STZ Float.aMant2
        ASL Float.r1                  // twice
        ROL Float.r2
        ROL Float.aMant0
        ROL Float.aMant1
        ROL Float.aMant2
        LDA Float.bMant0              // the squares (LDA, STA and TAY keep C)
        STA sA
        STA sB
        TAY
        LDA [sA], Y
        STA q0
        LDA [sB], Y
        ADC Float.r1
        STA Float.r1
        LDA Float.bMant1
        STA sA
        STA sB
        TAY
        LDA [sA], Y
        ADC Float.r2
        STA Float.r2
        LDA [sB], Y
        ADC Float.aMant0
        STA Float.aMant0
        LDA Float.bMant2
        STA sA
        STA sB
        TAY
        LDA [sA], Y
        ADC Float.aMant1
        STA Float.aMant1
        LDA [sB], Y
        ADC Float.aMant2
        STA Float.aMant2
        PLA
        TAX
        PLA
        STA Float.expH
        mulDone();
    }

    // the pointers' high bytes (from tablePage)
    sqPointers()
    {
        LDA tablePage
        STA sA + 1
        INC A
        INC A
        STA sB + 1
        INC A
        INC A
        STA sC + 1
        INC A
        INC A
        STA sD + 1
    }

    // mulTable's and mulSquare's end: the product (aMant2..0, r2, r1, q0) normalised to
    // aMant2..0 and aGuard; expL = X (one up for a product in [2, 4)); aSign (M0 was sA)
    mulDone()
    {
        LDA Float.aMant2
        if (MI)
        {
            INX                 // in [2, 4)
            if (Z) { INC Float.expH }
        }
        else
        {
            ASL Float.r1              // (q0 is only sticky)
            ROL Float.r2
            ROL Float.aMant0
            ROL Float.aMant1
            ROL Float.aMant2
        }
        STX Float.expL
        LDA Float.r1
        ORA q0
        if (NZ) { LDA #1 }      // sticky
        ORA Float.r2
        STA Float.aGuard
        LDA ZP.NEXT3
        EOR ZP.TOP3
        AND #0x80
        STA Float.aSign
    }

    // A = the low byte, Y = the high byte of the pointers' a x Y, C clear; X lost
    sqPair() inline
    {
        SEC
        LDA [sA], Y
        SBC [sC], Y
        TAX
        LDA [sB], Y
        SBC [sD], Y
        TAY
        TXA
        CLC
    }

}

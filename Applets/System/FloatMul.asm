unit FloatMul
{
    // A faster Float.Mul, by quarter squares (CFloat's): 2K of tables in the heap, built by the
    // first Mul (FloatSq, beside it, with the squares). Uses Float (RoundPack, and its Mul for
    // what is not quick here: infinity, NaN, and no room in the heap for the tables) and
    // ZP's TOP, NEXT and M0-M17.
    uses "Float"
    uses "FloatSq"


    // NEXT = NEXT * TOP, as Float.Mul
    Mul()
    {
        LDX #0
        MulTo();
    }

    // X = 0 (NEXT) or Float.ToTop (TOP): that one = NEXT * TOP, as Float.MulTo
    MulTo()
    {
        LDA FloatSq.tablePage
        if (Z)
        {
            FloatSq.buildTables();
            LDA FloatSq.tablePage
        }
        CMP #2
        if (NC)
        {
            Float.MulTo();      // no tables
            return;
        }
        STX Float.dest
        LDA ZP.NEXT2            // aExp, bExp; C set if either is 0x00 or 0xFF
        ASL A
        LDA ZP.NEXT3
        ROL A
        STA Float.aExp
        DEC A
        CMP #0xFE
        if (NC)
        {
            LDA ZP.TOP2
            ASL A
            LDA ZP.TOP3
            ROL A
            STA Float.bExp
            DEC A
            CMP #0xFE
        }
        if (C)
        {
            LDA ZP.TOP2         // neither infinite nor NaN: one is 0 (or denormal), so 0
            ASL A
            LDA ZP.TOP3
            ROL A
            INC A
            if (NZ)
            {
                LDA Float.aExp
                INC A
                if (NZ)
                {
                    LDA ZP.NEXT3
                    EOR ZP.TOP3
                    AND #0x80
                    Float.resultZero();
                    return;
                }
            }
            Float.MulTo();      // infinity, NaN (X is still dest)
            return;
        }
        STZ Float.expH                // exponent = aExp + bExp - 127
        CLC
        LDA Float.aExp
        ADC Float.bExp
        ROL Float.expH                // the carry (C clear: expH was 0)
        SBC #126                // - 127
        STA Float.expL
        if (NC) { DEC Float.expH }
        LDA ZP.NEXT0            // x * x (the same mantissa): its own square
        CMP ZP.TOP0
        if (Z)
        {
            LDA ZP.NEXT1
            CMP ZP.TOP1
            if (Z)
            {
                LDA ZP.NEXT2
                EOR ZP.TOP2
                ASL A
                if (Z)
                {
                    LDA ZP.TOP0
                    STA Float.bMant0
                    LDA ZP.TOP1
                    STA Float.bMant1
                    LDA ZP.TOP2
                    ORA #0x80
                    STA Float.bMant2
                    FloatSq.mulSquare();
                    Float.RoundPack();
                    return;
                }
            }
        }
        // the multiplier (X) is the one with a zero low byte if only one has (2.0, 0.75)
        LDX # ZP.TOP0
        LDY # ZP.NEXT0
        LDA ZP.TOP0
        if (NZ)
        {
            LDA ZP.NEXT0
            if (Z)
            {
                LDX # ZP.NEXT0
                LDY # ZP.TOP0
            }
        }
        LDA 0, X
        ORA 1, X
        if (Z)
        {
            LDA 2, X
            ASL A               // the multiplier's fraction bits
            if (Z)
            {
                mulPower();     // a power of two: the product is the multiplicand
                return;
            }
        }
        LDA 0x0002, Y           // the multiplicand (Y) in b, with its hidden bit
        ORA #0x80
        STA Float.bMant2
        LDA 0x0001, Y
        STA Float.bMant1
        LDA 0x0000, Y
        STA Float.bMant0
        mulTable();
        Float.RoundPack();
    }

    // Mul by a power of two: the multiplicand (Y) with the exponent expL/H
    mulPower()
    {
        LDA ZP.NEXT3
        EOR ZP.TOP3
        AND #0x80
        STA Float.aSign
        LDA Float.expH
        if (Z)
        {
            LDX Float.expL
            DEX
            CPX #0xFE
            if (NC)             // a normal number: packed as it is
            {
                LDX Float.dest
                LDA Float.expL
                LSR A           // C = exponent bit 0
                ORA Float.aSign
                STA ZP.NEXT3, X
                LDA 0x0002, Y
                AND #0x7F
                if (C) { ORA #0x80 }
                STA ZP.NEXT2, X
                LDA 0x0001, Y
                STA ZP.NEXT1, X
                LDA 0x0000, Y
                STA ZP.NEXT0, X
                SEC
                return;
            }
        }
        LDA 0x0002, Y           // too big or too small: RoundPack says which
        ORA #0x80
        STA Float.aMant2
        LDA 0x0001, Y
        STA Float.aMant1
        LDA 0x0000, Y
        STA Float.aMant0
        STZ Float.aGuard
        Float.RoundPack();
    }

    // aMant2..0, aGuard (expL/H one up for a product in [2, 4)) = the multiplier (at X) x b's
    // mantissa, by the tables: a row of three products for each multiplier byte
    mulTable()
    {
        LDA Float.expH                // (M12 and M13 are sC and sD: the exponent waits on the stack)
        PHA
        LDA Float.expL
        PHA
        LDA 2, X                // the multiplier's bytes, low first on the stack
        ORA #0x80
        PHA
        LDA 1, X
        PHA
        LDA 0, X
        PHA
        FloatSq.sqPointers();
        PLA                     // a0: the product's low four bytes
        if (NZ)
        {
            STA FloatSq.sA
            STA FloatSq.sB
            EOR #0xFF
            STA FloatSq.sC
            STA FloatSq.sD
            LDY Float.bMant0
            FloatSq.sqPair();
            STA FloatSq.q0
            STY Float.r1
            LDY Float.bMant1
            FloatSq.sqPair();
            ADC Float.r1
            STA Float.r1
            TYA
            ADC #0
            STA Float.r2
            LDY Float.bMant2
            FloatSq.sqPair();
            ADC Float.r2
            STA Float.r2
            TYA
            ADC #0
            STA Float.aMant0
            STZ Float.aMant1
            STZ Float.aMant2
        }
        else
        {
            STZ FloatSq.q0
            STZ Float.r1
            STZ Float.r2
            STZ Float.aMant0
            STZ Float.aMant1
            STZ Float.aMant2
        }
        PLA                     // a1
        if (NZ)
        {
            STA FloatSq.sA
            STA FloatSq.sB
            EOR #0xFF
            STA FloatSq.sC
            STA FloatSq.sD
            LDY Float.bMant0
            FloatSq.sqPair();
            ADC Float.r1
            STA Float.r1
            TYA
            ADC Float.r2
            STA Float.r2
            if (C)
            {
                INC Float.aMant0
                if (Z)
                {
                    INC Float.aMant1
                    if (Z)
                    {
                        INC Float.aMant2
                    }
                }
            }
            LDY Float.bMant1
            FloatSq.sqPair();
            ADC Float.r2
            STA Float.r2
            TYA
            ADC Float.aMant0
            STA Float.aMant0
            if (C)
            {
                INC Float.aMant1
                if (Z)
                {
                    INC Float.aMant2
                }
            }
            LDY Float.bMant2
            FloatSq.sqPair();
            ADC Float.aMant0
            STA Float.aMant0
            TYA
            ADC Float.aMant1
            STA Float.aMant1
            if (C)
            {
                INC Float.aMant2
            }
        }
        PLA                     // a2
        STA FloatSq.sA
        STA FloatSq.sB
        EOR #0xFF
        STA FloatSq.sC
        STA FloatSq.sD
        LDY Float.bMant0
        FloatSq.sqPair();
        ADC Float.r2
        STA Float.r2
        TYA
        ADC Float.aMant0
        STA Float.aMant0
        if (C)
        {
            INC Float.aMant1
            if (Z)
            {
                INC Float.aMant2
            }
        }
        LDY Float.bMant1
        FloatSq.sqPair();
        ADC Float.aMant0
        STA Float.aMant0
        TYA
        ADC Float.aMant1
        STA Float.aMant1
        if (C)
        {
            INC Float.aMant2
        }
        LDY Float.bMant2
        FloatSq.sqPair();
        ADC Float.aMant1
        STA Float.aMant1
        TYA
        ADC Float.aMant2
        STA Float.aMant2
        PLA
        TAX
        PLA
        STA Float.expH
        FloatSq.mulDone();
    }
}

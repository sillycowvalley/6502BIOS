unit FloatMul
{
    // A faster Float.Mul, by quarter squares (CFloat's): 2K of tables in the heap, built by the
    // first Mul (FloatSq, beside it, with the squares). Uses Float (RoundPack, and its Mul for
    // what is not quick here: zero, infinity, NaN, and no room in the heap for the tables) and
    // ZP's TOP, NEXT and M0-M17.
    uses "Float"
    uses "FloatSq"

    const byte aSign = FloatSq.aSign;
    const byte aExp = FloatSq.aExp;
    const byte aMant0 = FloatSq.aMant0;
    const byte aMant1 = FloatSq.aMant1;
    const byte aMant2 = FloatSq.aMant2;
    const byte aGuard = FloatSq.aGuard;
    const byte bExp = FloatSq.bExp;
    const byte bMant0 = FloatSq.bMant0;
    const byte bMant1 = FloatSq.bMant1;
    const byte bMant2 = FloatSq.bMant2;
    const byte expL = FloatSq.expL;
    const byte expH = FloatSq.expH;
    const byte r1 = FloatSq.r1;
    const byte r2 = FloatSq.r2;
    const byte dest = FloatSq.dest;
    const byte sA = FloatSq.sA;
    const byte sB = FloatSq.sB;
    const byte sC = FloatSq.sC;
    const byte sD = FloatSq.sD;
    const byte q0 = FloatSq.q0;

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
        STX dest
        LDA ZP.NEXT3
        EOR ZP.TOP3
        AND #0x80
        STA aSign
        LDA ZP.NEXT2            // aExp, bExp; C set if either is 0x00 or 0xFF
        ASL A
        LDA ZP.NEXT3
        ROL A
        STA aExp
        DEC A
        CMP #0xFE
        if (NC)
        {
            LDA ZP.TOP2
            ASL A
            LDA ZP.TOP3
            ROL A
            STA bExp
            DEC A
            CMP #0xFE
        }
        if (C)
        {
            Float.MulTo();      // zero, infinity, NaN (X is still dest)
            return;
        }
        STZ expH                // exponent = aExp + bExp - 127
        CLC
        LDA aExp
        ADC bExp
        ROL expH                // the carry (C clear: expH was 0)
        SBC #126                // - 127
        STA expL
        if (NC) { DEC expH }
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
                    STA bMant0
                    LDA ZP.TOP1
                    STA bMant1
                    LDA ZP.TOP2
                    ORA #0x80
                    STA bMant2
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
        STA bMant2
        LDA 0x0001, Y
        STA bMant1
        LDA 0x0000, Y
        STA bMant0
        mulTable();
        Float.RoundPack();
    }

    // Mul by a power of two: the multiplicand (Y) with the exponent expL/H
    mulPower()
    {
        LDA expH
        if (Z)
        {
            LDX expL
            DEX
            CPX #0xFE
            if (NC)             // a normal number: packed as it is
            {
                LDX dest
                LDA expL
                LSR A           // C = exponent bit 0
                ORA aSign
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
        STA aMant2
        LDA 0x0001, Y
        STA aMant1
        LDA 0x0000, Y
        STA aMant0
        STZ aGuard
        Float.RoundPack();
    }

    // aMant2..0, aGuard (expL/H one up for a product in [2, 4)) = the multiplier (at X) x b's
    // mantissa, by the tables: a row of three products for each multiplier byte
    mulTable()
    {
        LDA expH
        PHA
        LDA 2, X                // the multiplier's bytes, low first on the stack
        ORA #0x80
        PHA
        LDA 1, X
        PHA
        LDA 0, X
        PHA
        LDX expL                // (M12 and M13 are sC and sD)
        FloatSq.sqPointers();
        PLA                     // a0: the product's low four bytes
        if (NZ)
        {
            STA sA
            STA sB
            EOR #0xFF
            STA sC
            STA sD
            LDY bMant0
            FloatSq.sqPair();
            STA q0
            STY r1
            LDY bMant1
            FloatSq.sqPair();
            ADC r1
            STA r1
            TYA
            ADC #0
            STA r2
            LDY bMant2
            FloatSq.sqPair();
            ADC r2
            STA r2
            TYA
            ADC #0
            STA aMant0
            STZ aMant1
            STZ aMant2
        }
        else
        {
            STZ q0
            STZ r1
            STZ r2
            STZ aMant0
            STZ aMant1
            STZ aMant2
        }
        PLA                     // a1
        if (NZ)
        {
            STA sA
            STA sB
            EOR #0xFF
            STA sC
            STA sD
            LDY bMant0
            FloatSq.sqPair();
            ADC r1
            STA r1
            TYA
            ADC r2
            STA r2
            if (C)
            {
                INC aMant0
                if (Z)
                {
                    INC aMant1
                    if (Z)
                    {
                        INC aMant2
                    }
                }
            }
            LDY bMant1
            FloatSq.sqPair();
            ADC r2
            STA r2
            TYA
            ADC aMant0
            STA aMant0
            if (C)
            {
                INC aMant1
                if (Z)
                {
                    INC aMant2
                }
            }
            LDY bMant2
            FloatSq.sqPair();
            ADC aMant0
            STA aMant0
            TYA
            ADC aMant1
            STA aMant1
            if (C)
            {
                INC aMant2
            }
        }
        PLA                     // a2
        STA sA
        STA sB
        EOR #0xFF
        STA sC
        STA sD
        LDY bMant0
        FloatSq.sqPair();
        ADC r2
        STA r2
        TYA
        ADC aMant0
        STA aMant0
        if (C)
        {
            INC aMant1
            if (Z)
            {
                INC aMant2
            }
        }
        LDY bMant1
        FloatSq.sqPair();
        ADC aMant0
        STA aMant0
        TYA
        ADC aMant1
        STA aMant1
        if (C)
        {
            INC aMant2
        }
        LDY bMant2
        FloatSq.sqPair();
        ADC aMant1
        STA aMant1
        TYA
        ADC aMant2
        STA aMant2
        PLA
        STA expH
        FloatSq.mulDone();
    }
}

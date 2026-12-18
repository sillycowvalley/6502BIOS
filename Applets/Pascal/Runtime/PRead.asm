unit PRead
{
    // Read(r) for pas's programs (Applets/Pascal/Docs/Pas.md): a real read with PFile's
    // characters and made with System/Float (both in the program when it reads a real). Its own
    // unit, so that a program that does not read reals does not carry its source through asm.
    // On the board this is /usr/include/pas/pread.asm.

    // Read(r): TOP = a real read from the file being read (PFile; blanks and line ends before it
    // skipped): [sign] digits [. digits] [e|E [sign] digits]. Its first 9 digits count.
    const byte[] rr = { 0, 0, 0, 0, 0, 0, 0 };
    const byte rrExp   = 4;               // the power of ten to scale by (signed)
    const byte rrSign  = 5;               // not 0: negative
    const byte rrMore  = 6;               // the exponent's sign, a moment
    ReadReal()
    {
        PFile.Blanks();
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        STZ rr+rrExp
        STZ rr+rrSign
        signRead();
        STA rr+rrSign
        LDA #0
        digits();                           // the integer part
        PFile.Peek();
        if (NC)
        {
            CMP #'.'
            if (Z)
            {
                PFile.Skip();
                LDA #0xFF                   // each fraction digit kept: 10 less
                digits();
            }
        }
        PFile.Peek();
        if (NC)
        {
            ORA #0x20
            CMP #'e'
            if (Z)
            {
                PFile.Skip();
                signRead();
                STA rr+rrMore
                STZ ZP.TOP0                 // the exponent's digits
                loop
                {
                    PFile.Peek();
                    if (C) { break; }
                    CMP #'0'
                    if (NC) { break; }
                    CMP #('9' + 1)
                    if (C) { break; }
                    AND #0x0F
                    PHA
                    LDA ZP.TOP0
                    ASL A
                    ASL A
                    ADC ZP.TOP0
                    ASL A
                    STA ZP.TOP0
                    PLA
                    CLC
                    ADC ZP.TOP0
                    STA ZP.TOP0
                    PFile.Skip();
                }
                LDA rr+rrMore
                if (NZ)
                {
                    SEC
                    LDA rr+rrExp
                    SBC ZP.TOP0
                }
                else
                {
                    CLC
                    LDA rr+rrExp
                    ADC ZP.TOP0
                }
                STA rr+rrExp
            }
        }
        Float.FromLong();                   // NEXT = the digits as a real
        LDA #0x00                           // TOP = 10.0
        STA ZP.TOP0
        STA ZP.TOP1
        LDA #0x20
        STA ZP.TOP2
        LDA #0x41
        STA ZP.TOP3
        loop
        {
            LDA rr+rrExp
            if (Z) { break; }
            if (MI)
            {
                Float.Div();
                INC rr+rrExp
            }
            else
            {
                Float.Mul();
                DEC rr+rrExp
            }
        }
        LDA rr+rrSign
        if (NZ)
        {
            LDA ZP.NEXT3
            EOR #0x80
            STA ZP.NEXT3
        }
        LDX #3                              // TOP = NEXT
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }

    // A = 1 after a '-' read, 0 after a '+' read or none
    signRead()
    {
        PFile.Peek();
        if (C) { LDA #0 return; }
        CMP #'-'
        if (Z) { PFile.Skip(); LDA #1 return; }
        CMP #'+'
        if (Z) { PFile.Skip(); }
        LDA #0
    }

    // NEXT = NEXT * 10 + each digit read while NEXT < 100,000,000 (rrExp + 1 for each later
    // one); rrExp + A (0 or -1) for each one kept
    digits()
    {
        STA rr+rrMore
        loop
        {
            PFile.Peek();
            if (C) { break; }
            CMP #'0'
            if (NC) { break; }
            CMP #('9' + 1)
            if (C) { break; }
            AND #0x0F
            PHA
            PFile.Skip();
            LDA ZP.NEXT3                    // past 99,999,999 (0x05F5E0FF): the digit only counts
            CMP #0x05
            if (C)
            {
                PLA
                LDA rr+rrMore
                if (Z) { INC rr+rrExp }
                continue;
            }
            // NEXT = NEXT * 10 + digit
            LDX #3
            loop
            {
                LDA ZP.NEXT0, X
                STA rr, X
                DEX
                if (MI) { break; }
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            CLC
            LDA ZP.NEXT0
            ADC rr
            STA ZP.NEXT0
            LDA ZP.NEXT1
            ADC rr+1
            STA ZP.NEXT1
            LDA ZP.NEXT2
            ADC rr+2
            STA ZP.NEXT2
            LDA ZP.NEXT3
            ADC rr+3
            STA ZP.NEXT3
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL ZP.NEXT2
            ROL ZP.NEXT3
            PLA
            CLC
            ADC ZP.NEXT0
            STA ZP.NEXT0
            if (C)
            {
                INC ZP.NEXT1
                if (Z)
                {
                    INC ZP.NEXT2
                    if (Z) { INC ZP.NEXT3 }
                }
            }
            CLC
            LDA rr+rrExp
            ADC rr+rrMore
            STA rr+rrExp
        }
    }
}

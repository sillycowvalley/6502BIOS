unit Eval
{
    // The expression evaluator: precedence climbing on the processor's stack. X is the operator before
    // the operand being worked out. When the one after it binds tighter, X and the value so far go on
    // the stack and the later one is X, so there are no stacks of values and operators, and no calls.
    // Numbers are 16-bit: anything outside is *** >32767 ERR, and so is a division by 0. A sum may be
    // -32768, as in Integer BASIC, but that can only be added to, compared and stored.
    // * / and MOD work on the magnitudes and then take the sign, so -7/2 is -3,
    // and MOD's sign is the product's: 7 MOD -2 is -1.

    // If there is a ',' at Y, the expression after it.
    Another()
    {
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (NZ) { return; }
        Next();
    }

    // Expression, from the token after the one at Y.
    Next() fast
    {
        INY
        Expression();
    }

    // Evaluates the expression at Basic.lp, Y.
    // Output: Basic.opA = its value; Y at the token that ends it
    Expression() fast
    {
        LDX #0                              // nothing before it
        Operand();
    }

    // An operand, and the operators after it that bind tighter than X.
    // Input: X = an operator, or 0 or Unary: see Basic.Binding. Output: as Expression
    Operand() fast
    {
        LDA [Basic.lp], Y
        if (PL)
        {
            CMP # Basic.Token.Num
            if (NZ)
            {
                PHX
                operand();
                PLX
                LDA Basic.opAH
            }
            else
            {
                INY
                LDA [Basic.lp], Y
                STA Basic.opAL
                INY
                LDA [Basic.lp], Y
                INY
            }
        }
        else                                // a variable
        {
            INY
            STY Basic.tp
            ASL A
            TAY
            LDA [Basic.values], Y
            STA Basic.opAL
            INY
            LDA [Basic.values], Y
            LDY Basic.tp
        }
        STA Basic.opAH
        loop
        {
            LDA Basic.Binding, X
            CMP [Basic.lp], Y
            if (NC) { break; }
            CPX # Basic.Token.Or
            if (NC) { return; }             // (0 or Unary)
            PLA
            STA Basic.opBL
            PLA
            STA Basic.opBH
            operate();
            PLX
        }
        PHX
        LDA Basic.opAH
        PHA
        LDA Basic.opAL
        PHA
        LDA [Basic.lp], Y
        TAX
        INY
        Operand();
    }

    // opA = opB operator opA. Input: X = the operator's token
    operate() fast
    {
        CPX # Basic.Token.Plus
        if (Z) { Add(); return; }
        if (C)
        {
            TXA
            Interp.Go();
            return;
        }
        CPX # Basic.Token.Eq
        if (C) { Compare(); return; }
        CPX # Basic.Token.And
        LDA Basic.opBL
        ORA Basic.opBH
        if (C)
        {
            if (Z) { truth(); return; }     // AND: 0 if opB is, and else as opA
            LDA #0
        }
        ORA Basic.opAL
        ORA Basic.opAH
        truth();
    }

    // The other operands, at Y. Output: Basic.opA; Y past it
    // *** TOO LONG ERR if the stack runs low.
    operand() fast
    {
        TSX
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); return; }
        LDA [Basic.lp], Y
        INY
        CMP # Basic.Token.Arr
        if (Z)
        {
            Vars.Element();
            Fetch();
            return;
        }
        if (C) { Strings.Compare(); return; }
        CMP # Basic.Token.LParen
        if (C) { Interp.Do(); return; }
        CMP # Basic.Token.Len
        if (C) { Interp.Go(); return; }
        CMP # Basic.Token.Minus             // - or +
        PHP
        LDX # Basic.Unary
        Operand();
        PLP
        if (NZ) { return; }
        Negate();
    }

    // opA = the value at Basic.vp. Output: Y = Basic.tp
    Fetch() fast
    {
        LDY #0
        LDA [Basic.vp], Y
        STA Basic.opAL
        INY
        LDA [Basic.vp], Y
        STA Basic.opAH
        LDY Basic.tp
    }

    // ---- The operators: opA = opB operator opA ---------------------------------------------------

    // A comparison, or -. Input: X = its token
    Compare() fast
    {
        SEC
        LDA Basic.opBL
        SBC Basic.opAL
        STA Basic.opAL
        LDA Basic.opBH
        SBC Basic.opAH
        CPX # Basic.Token.Minus             // (V stays)
        if (C) { Checked(); return; }
        if (V)
        {
            EOR #0x80
            ORA #1                          // (not 0)
        }
        CMP #0x80                           // C set: less
        compared();
    }

    // Input: A and opAL = 0 if they are equal, else C = less. X = the comparison
    compared() fast
    {
        ORA Basic.opAL
        if (NZ) { LDA #0xFD }
        ADC #4
        Relate();
    }

    // opA = 1 if comparison X is true for A (1 = greater, 2 = less, 4 = equal), else 0
    Relate() fast
    {
        AND Basic.Binding - 9, X
        truth();
    }

    // opA = 1 if A is not 0 (its flags are set), else 0
    truth() fast
    {
        if (NZ) { LDA #1 }
        Byte();
    }

    // opA = A. Preserves: X
    Byte() fast
    {
        STA Basic.opAL
        STZ Basic.opAH
    }

    Add() fast
    {
        CLC
        LDA Basic.opBL
        ADC Basic.opAL
        STA Basic.opAL
        LDA Basic.opBH
        ADC Basic.opAH
        Checked();
    }

    // The high byte of a sum is in A, and V says if it passed 16 bits.
    Checked() fast
    {
        if (V) { Console.Range32Error(); return; }
        STA Basic.opAH
    }

    Quotient()
    {
        Divide();
        LDA Basic.opBL
        signed();
    }

    // With the product's sign
    Modulo()
    {
        Divide();
        LDA Basic.restL
        LDX Basic.restH
        signed();
    }

    // Past 32767, the sum's bit 15 is set, or opB's while there are bits of opA to come.
    Multiply() fast
    {
        magnitudes();
        LDX #0                              // the sum: X and Basic.restL
        STX Basic.restL
        loop
        {
            LSR Basic.opAH
            ROR Basic.opAL
            if (C)
            {
                CLC
                LDA Basic.restL
                ADC Basic.opBL
                STA Basic.restL
                TXA
                ADC Basic.opBH
                TAX
                if (MI) { Console.Range32Error(); return; }
            }
            LDA Basic.opAL
            ORA Basic.opAH
            if (Z) { break; }
            ASL Basic.opBL
            ROL Basic.opBH
            if (MI) { Console.Range32Error(); return; }
        }
        LDA Basic.restL
        signed();
    }

    // opB ^ opA: 0 for opA below 0, 1 for 0, else opB * opB ... (opA times)
    Power()
    {
        LDX #3                              // times = opA, base = opB
        loop
        {
            LDA Basic.opA, X
            STA Basic.times, X
            DEX
            if (MI) { break; }
        }
        LDA #1
        Byte();
        LDA Basic.timesH
        if (MI) { STZ Basic.opAL return; }
        loop
        {
            LDA Basic.timesL
            if (Z)
            {
                DEC Basic.timesH
                if (MI) { break; }
            }
            DEC Basic.timesL
            LDA Basic.baseL
            STA Basic.opBL
            LDA Basic.baseH
            STA Basic.opBH
            Multiply();
        }
    }

    // ---- Arithmetic ------------------------------------------------------------------------------

    // opA = A (low), X (high), with Basic.sign
    signed() fast
    {
        STA Basic.opAL
        STX Basic.opAH
        Signed();
    }

    // Negates opA if Basic.sign's bit 7 is set.
    Signed() fast
    {
        LDA Basic.sign
        if (PL) { return; }
        Negate();
    }

    // opA = -opA. Munts: X
    Negate()
    {
        LDX # Basic.opA
        negateX();
    }

    // Negates the number at X. -32768 has no positive number: *** >32767 ERR
    negateX()
    {
        SEC
        LDA #0
        SBC 0x00, X
        STA 0x00, X
        LDA #0
        SBC 0x01, X
        STA 0x01, X
        if (V) { Console.Range32Error(); }
    }

    // Makes opA and opB positive; Basic.sign's bit 7 = their signs differed. Output: A = Basic.opAH
    magnitudes() fast
    {
        LDA Basic.opAH
        EOR Basic.opBH
        STA Basic.sign
        LDA Basic.opBH
        if (MI)
        {
            LDX # Basic.opB
            negateX();
        }
        Abs();
    }

    // opB = opB / opA, both made positive, and the remainder in Basic.rest. A divisor of 0 is
    // *** >32767 ERR. Preserves: Y. Output: X = Basic.opBH
    Divide() fast
    {
        PHY
        magnitudes();
        LDX #0
        STX Basic.restH
        TAY                                 // (opAH)
        if (Z)                              // up to 255: the remainder is A, and each byte of opB gets its bits of the quotient
        {
            LDA Basic.opBH
            CMP Basic.opAL
            if (C)
            {
                TXA
                INX
            }
            else { STX Basic.opBH }         // the high byte is 0
            loop
            {
                LDY #8
                loop
                {
                    ASL Basic.opB, X
                    ROL A
                    if (NC) { CMP Basic.opAL }
                    if (C)
                    {
                        SBC Basic.opAL
                        INC Basic.opB, X
                    }
                    DEY
                    if (Z) { break; }
                }
                DEX
                if (MI) { break; }
            }
        }
        else                                // and else the quotient has 7 bits at the most
        {
            LDA Basic.opBH
            STX Basic.opBH
            LDX #8
            loop
            {
                ASL Basic.opBL
                ROL A
                ROL Basic.restH
                TAY                         // the remainder's low byte
                CMP Basic.opAL
                LDA Basic.restH
                SBC Basic.opAH
                if (C)
                {
                    STA Basic.restH
                    INC Basic.opBL
                    TYA
                    SBC Basic.opAL
                    TAY
                }
                TYA
                DEX
                if (Z) { break; }
            }
        }
        STA Basic.restL
        PLY
        LDX Basic.opBH                      // (all ones after a division by 0)
        if (MI) { Console.Range32Error(); return; }
    }

    // ---- What an operand may start with: from Interp.Handlers. The number in brackets is in opA --

    Not()
    {
        LDX # Basic.Unary
        Operand();
        LDX # Basic.Token.Eq                // is it 0?
        LDA Basic.opAH
        compared();
    }

    Abs()
    {
        LDA Basic.opAH
        if (PL) { return; }
        Negate();
    }

    Sgn()
    {
        LDA Basic.opAH
        STA Basic.sign
        ORA Basic.opAL
        truth();
        Signed();
    }

    // RND(n): the next number of a 16-bit xorshift (shifts 7, 9, 8), its low 15 bits
    // MOD n. So 0 to n-1 for n above 0, n+1 to 0 below 0, and *** >32767 ERR for 0.
    Rnd()
    {
        LDA Basic.rndH                      // x ^= x << 7, its high byte
        LSR A
        LDA Basic.rndL
        ROR A
        EOR Basic.rndH
        STA Basic.rndH
        ROR A                               // x ^= x >> 9, and x ^= x << 7's low byte
        EOR Basic.rndL
        STA Basic.rndL
        STA Basic.opBL
        EOR Basic.rndH                      // x ^= x << 8
        STA Basic.rndH
        AND #0x7F
        STA Basic.opBH
        Modulo();
    }

    // PEEK(address): the byte there (-1 is 0xFFFF). With APPLE_IO, from the page of the Apple II's keyboard, -16384 and
    // up, it is the last key, a capital and with bit 7 set, until POKE -16368,0.
    Peek()
    {
        LDA [Basic.opA]
#ifdef APPLE_IO
        LDX Basic.opAH
        CPX # Basic.appleIO
        if (Z)
        {
            LDX ZP.SerialInReadPointer      // (not SerialIsAvailable: a Ctrl+C is Interp.Run's)
            CPX ZP.SerialInWritePointer
            if (NZ)
            {
                Console.Key();
                CMP #0x60
                if (C) { AND #0x5F }
                ORA #0x80
                STA Basic.key
            }
            LDA Basic.key
        }
#endif
        Byte();
    }

    // PINS(n): pin n (0 to 15, else *** RANGE ERR) of the VIA's ports, 1 or 0
    Pins()
    {
        Strings.AsByte();
        CMP #16
        if (C) { Console.RangeError(); return; }
        LDX # SysCall.PinRead
        Console.System();
        Byte();
    }

    // LEN( string )
    Len()
    {
        Strings.Operand();
        INY
        LDA Basic.sLen
        Byte();
    }

    // ASC( string ): its first character's code, with bit 7 set, as the Apple II's were: 193 for A (0 for
    // an empty string)
    Asc()
    {
        Len();
        LDA Basic.opAL
        if (Z) { return; }
        LDA [Basic.sPtr]
        Byte();
    }
}

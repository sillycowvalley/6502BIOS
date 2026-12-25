unit Eval
{
    // The expression evaluator: precedence climbing on the processor's stack. An operator that
    // binds tighter than Basic.min keeps min, itself and the value so far on the stack while its
    // right side is evaluated, so there are no stacks of values and operators.
    // Numbers are 16-bit, -32767 to 32767: anything outside is *** >32767 ERR, and so is a
    // division by 0. * / and MOD work on the magnitudes and then take the sign, so -7/2 is -3,
    // and MOD's sign is the product's: 7 MOD -2 is -1.

    // Expression, from the token after the one at Y.
    Next()
    {
        INY
        Expression();
    }

    // Evaluates the expression at Basic.lp, Y, as far as its operators bind tighter than
    // Basic.min (0: all of it).
    // Output: Basic.opA = its value; Y at the token that ends it, and X = that token
    Expression()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        if (MI)
        {
            variable();
        }
        else
        {
            CMP # Basic.Token.Num
            if (Z) { number(); } else { operand(); }
        }
        loop
        {
            LDA [Basic.lp], Y
            TAX
            LDA Basic.min
            CMP Basic.Priorities, X
            if (C) { return; }
            INY
            STX Basic.oper
            STY Basic.right
            LDA Basic.opAL
            STA Basic.opBL
            LDA Basic.opAH
            STA Basic.opBH
            LDA [Basic.lp], Y               // a variable or a number on its right, and nothing
            INY                             // after that binds tighter: no need of the stack
            TAX
            if (MI)
            {
                variable();
                tighter();
                if (NC) { operate(); continue; }
            }
            else
            {
                EOR # Basic.Token.Num       // (C stays clear)
                if (Z)
                {
                    number();
                    tighter();
                    if (NC) { operate(); continue; }
                }
            }
            LDY Basic.right
            LDX Basic.oper
            PHX
            LDA Basic.opBH
            PHA
            LDA Basic.opBL
            PHA
            LDA Basic.Priorities, X
            ORA #7                          // (without what it compares)
            Prefix();
            PLA
            STA Basic.opBL
            PLA
            STA Basic.opBH
            PLX
            operate();
        }
    }

    // opA = the variable X
    variable() inline
    {
        LDA Basic.ValuesL, X
        STA Basic.opAL
        LDA Basic.ValuesH, X
        STA Basic.opAH
    }

    // opA = the number at Y, Y past it
    number() inline
    {
        LDA [Basic.lp], Y
        STA Basic.opAL
        INY
        LDA [Basic.lp], Y
        STA Basic.opAH
        INY
    }

    // Input: C clear. Output: C set if the operator at Y binds tighter than Basic.oper, X = that
    tighter() inline
    {
        LDA [Basic.lp], Y
        TAX
        LDA Basic.Priorities, X
        LDX Basic.oper
        SBC Basic.Priorities, X
    }

    // opA = opB operator opA. Input: X = the operator's token
    operate()
    {
        CPX # Basic.Token.Step
        if (NC) { compare(); return; }
        TXA
        ASL A
        TAX
        JMP [operators - 2 * Basic.Token.Mod, X]
    }

    const uint[] operators = { Modulo, and, or, power, Multiply, divide, add, compare };

    // An operand that is not a variable or a number: an element, a string comparison, + or -, or a
    // word. Input: A = the token, C = it is above Num, Y past it
    operand()
    {
        if (C)
        {
            CMP # Basic.Token.Arr
            if (NZ) { Strings.Compare(); return; }
            Element();
            LDA [Basic.vp]
            STA Basic.opAH
            RMB0 Basic.vpL
            LDA [Basic.vp]
            STA Basic.opAL
            return;
        }
        CMP # Basic.Token.Minus
        if (NC) { Expression(); return; }   // +
        if (Z)
        {
            LDA # Basic.Unary
            Prefix();
            Negate();
            return;
        }
        ASL A
        CMP #(2 * Basic.Token.LParen)
        if (C)                             // a number in brackets comes first
        {
            PHA
            Nested();
            PLA
        }
        TAX
        JMP [Interp.Handlers - 2 * Basic.Token.Len, X]
    }

    // An expression inside another, up to its ')' or ','. Output: Basic.opA; Y past that, and
    // X = that if it is a ','
    Nested()
    {
        LDA [Basic.lp], Y                   // name ')' needs no more
        if (MI)
        {
            TAX
            INY
            LDA [Basic.lp], Y
            CMP # Basic.Token.RParen
            if (Z)
            {
                variable();
                INY
                return;
            }
            DEY
        }
        LDA #0
        Prefix();
        INY
    }

    // An operand, and the operators after it that bind tighter than A. Output: as Expression.
    // *** TOO LONG ERR if the stack runs low.
    Prefix()
    {
        LDX Basic.min
        PHX
        STA Basic.min
        TSX
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); return; }
        Expression();
        PLA
        STA Basic.min
    }

    // The element of an array at Basic.lp, Y (at the variable), Y then past its ')'.
    // Output: Basic.vp = the address of its high byte (odd): RMB0 Basic.vpL is its low byte's.
    // *** RANGE ERR for an array not DIMmed, or an index outside 1 to its size.
    Element()
    {
        LDA [Basic.lp], Y
        INY
        PHA
        Nested();
        PLX
        Vars.Locate();
        if (Z) { Console.RangeError(); return; }
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z) { Console.RangeError(); return; }
        LDA [Basic.vp]                      // size >= index
        CMP Basic.opAL
        SMB0 Basic.vpL
        LDA [Basic.vp]
        SBC Basic.opAH
        if (NC) { Console.RangeError(); return; }
        LDA Basic.opAL                      // + 2 index (+ 1, from the SMB0)
        ASL A
        ROL Basic.opAH
        CLC
        ADC Basic.vpL
        STA Basic.vpL
        LDA Basic.vpH
        ADC Basic.opAH
        STA Basic.vpH
    }

    // ---- The operators: opA = opB operator opA ---------------------------------------------------

    // A comparison, or -. Input: X = the comparison's token, or 2 * the token -
    compare()
    {
        SEC
        LDA Basic.opBL
        SBC Basic.opAL
        STA Basic.opAL
        LDA Basic.opBH
        SBC Basic.opAH
        CPX # Basic.Token.Step              // (V stays)
        if (C) { Checked(); return; }
        if (V)
        {
            EOR #0x80
            ORA #1                          // (not 0)
        }
        CMP #0x80
        if (C)
        {
            LDA #1
        }
        else
        {
            ORA Basic.opAL
            if (NZ) { LDA #2 }
            INC A
            INC A
        }
        Relate();
    }

    // opA = 1 if comparison X is true for A (1 = less, 2 = equal, 4 = greater), else 0
    Relate()
    {
        AND Basic.Priorities, X
        truth();
    }

    // opA = 1 if A is not 0 (its flags are set), else 0
    truth()
    {
        if (NZ) { LDA #1 }
        Byte();
    }

    // opA = A. Preserves: A, X
    Byte()
    {
        STA Basic.opAL
        STZ Basic.opAH
    }

    and()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        if (NZ)
        {
            LDA Basic.opBL
            ORA Basic.opBH
        }
        truth();
    }

    or()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        ORA Basic.opBL
        ORA Basic.opBH
        truth();
    }

    add()
    {
        CLC
        LDA Basic.opBL
        ADC Basic.opAL
        STA Basic.opAL
        LDA Basic.opBH
        ADC Basic.opAH
        Checked();
    }

    // The high byte of a sum is in A, and V says if it passed 16 bits. -32768 is outside too.
    Checked()
    {
        if (V) { Console.Range32Error(); return; }
        STA Basic.opAH
        CMP #0x80
        if (NZ) { return; }
        LDA Basic.opAL
        if (NZ) { return; }
        Console.Range32Error();
    }

    divide()
    {
        Divide();
        LDA Basic.opBL
        LDX Basic.opBH
        signed();
    }

    // With the product's sign
    Modulo()
    {
        Divide();
        remainder();
    }

    // One of the two must be under 256, or the product passes 32767. Past that, too, the sum's
    // bit 15 is set, or opB's while there are bits of opA to come.
    Multiply()
    {
        magnitudes();
        LDA Basic.opAH
        if (NZ)                             // opA is to be the one under 256
        {
            LDX Basic.opBH
            if (NZ) { Console.Range32Error(); return; }
            STA Basic.opBH
            LDA Basic.opAL
            LDX Basic.opBL
            STA Basic.opBL
            STX Basic.opAL
        }
        STZ Basic.restL
        STZ Basic.restH
        loop
        {
            LSR Basic.opAL
            if (C)
            {
                CLC
                LDA Basic.restL
                ADC Basic.opBL
                STA Basic.restL
                LDA Basic.restH
                ADC Basic.opBH
                STA Basic.restH
                if (MI) { Console.Range32Error(); return; }
            }
            LDA Basic.opAL
            if (Z) { break; }
            ASL Basic.opBL
            ROL Basic.opBH
            if (MI) { Console.Range32Error(); return; }
        }
        remainder();
    }

    // opB ^ opA: 0 for opA below 0, 1 for 0, else opB * opB ... (opA times)
    power()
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
            ORA Basic.timesH
            if (Z) { break; }
            LDA Basic.baseL
            STA Basic.opBL
            LDA Basic.baseH
            STA Basic.opBH
            Multiply();
            LDA Basic.timesL
            if (Z) { DEC Basic.timesH }
            DEC Basic.timesL
        }
    }

    // ---- Arithmetic ------------------------------------------------------------------------------

    // opA = the remainder, or the product, with Basic.sign
    remainder()
    {
        LDA Basic.restL
        LDX Basic.restH
        signed();
    }

    // opA = A (low), X (high), with Basic.sign
    signed()
    {
        STA Basic.opAL
        STX Basic.opAH
        LDA Basic.sign
        if (PL) { return; }
        Negate();
    }

    // opA = -opA. Munts: X
    Negate()
    {
        LDX #0
        negateX();
    }

    // Negates opA (X = 0) or opB (X = 2).
    negateX()
    {
        SEC
        LDA #0
        SBC Basic.opAL, X
        STA Basic.opAL, X
        LDA #0
        SBC Basic.opAH, X
        STA Basic.opAH, X
    }

    // Makes opA and opB positive; Basic.sign's bit 7 = their signs differed.
    magnitudes()
    {
        LDA Basic.opAH
        EOR Basic.opBH
        STA Basic.sign
        LDA Basic.opAH
        if (MI) { Negate(); }
        LDA Basic.opBH
        if (PL) { return; }
        LDX #(Basic.opB - Basic.opA)
        negateX();
    }

    // opB = opB / opA, both made positive, and the remainder in Basic.rest. A divisor of 0 is
    // *** >32767 ERR.
    Divide()
    {
        magnitudes();
        STZ Basic.restH
        LDA Basic.opAH
        if (Z)                              // by a byte: the remainder stays in A
        {
            LDA Basic.opAL
            if (Z) { Console.Range32Error(); return; }
            LDA Basic.opBH                  // a quotient under 256: half the steps
            CMP Basic.opAL
            if (NC)
            {
                LDX Basic.opBL
                STX Basic.opBH
                STZ Basic.opBL
                LDX #8
            }
            else
            {
                LDX #16
                LDA #0
            }
            loop
            {
                ASL Basic.opBL
                ROL Basic.opBH
                ROL A
                if (NC)
                {
                    CMP Basic.opAL
                    if (NC) { DEX if (NZ) { continue; } break; }
                }
                SBC Basic.opAL              // C is set
                INC Basic.opBL
                DEX
                if (Z) { break; }
            }
            STA Basic.restL
            return;
        }
        LDX #8
        LDA Basic.opBH                      // by more: the quotient is a byte
        STA Basic.restL
        STZ Basic.opBH
        loop
        {
            ASL Basic.opBL
            ROL Basic.restL
            ROL Basic.restH
            LDA Basic.restL
            SEC
            SBC Basic.opAL
            STA Basic.temp
            LDA Basic.restH
            SBC Basic.opAH
            if (C)
            {
                STA Basic.restH
                LDA Basic.temp
                STA Basic.restL
                INC Basic.opBL
            }
            DEX
            if (Z) { break; }
        }
    }

    // ---- What an operand may start with: from Interp.Handlers. The number in brackets is in opA --

    Not()
    {
        LDA # Basic.Unary
        Prefix();
        STZ Basic.opBL                      // 0 = it
        STZ Basic.opBH
        LDX # Basic.Token.Eq
        compare();
    }

    Bracket()
    {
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
        if (MI)
        {
            LDA #0xFF
            STA Basic.opAL
            STA Basic.opAH
            return;
        }
        ORA Basic.opAL
        truth();
    }

    // RND(n): the next number of a 16-bit xorshift (shifts 7, 3, 4: Ken's), its low 15 bits
    // MOD n. So 0 to n-1 for n above 0, n+1 to 0 below 0, and *** >32767 ERR for 0.
    Rnd()
    {
        LDA Basic.rndL
        ORA Basic.rndH
        if (Z) { INC Basic.rndL }           // the seed
        LDX #7                              // x ^= x << 7
        shiftLeft();
        copy();                             // x ^= x >> 3
        LDX #3
        loop
        {
            LSR Basic.restH
            ROR Basic.restL
            DEX
            if (Z) { break; }
        }
        mix();
        LDX #4                              // x ^= x << 4
        shiftLeft();
        LDA Basic.rndL
        STA Basic.opBL
        LDA Basic.rndH
        AND #0x7F
        STA Basic.opBH
        Modulo();
    }

    // x ^= x << X
    shiftLeft()
    {
        copy();
        loop
        {
            ASL Basic.restL
            ROL Basic.restH
            DEX
            if (Z) { break; }
        }
        mix();
    }

    copy()
    {
        LDA Basic.rndL
        STA Basic.restL
        LDA Basic.rndH
        STA Basic.restH
    }

    mix()
    {
        LDA Basic.restL
        EOR Basic.rndL
        STA Basic.rndL
        LDA Basic.restH
        EOR Basic.rndH
        STA Basic.rndH
    }

    // PEEK(address): the byte there (-1 is 0xFFFF)
    Peek()
    {
        LDA [Basic.opA]
        Byte();
    }

    // PINS(n): pin n (0 to 15, else *** RANGE ERR) of the VIA's ports, 1 or 0
    Pins()
    {
        LDA Basic.opAH
        if (NZ) { Console.RangeError(); return; }
        LDA Basic.opAL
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

    // ASC( string ): its first character's code (0 for an empty string)
    Asc()
    {
        Len();
        if (Z) { return; }
        LDA [Basic.sPtr]
        AND #0x7F
        Byte();
    }
}

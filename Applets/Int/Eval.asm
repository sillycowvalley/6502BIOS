unit Eval
{
    // The expression evaluator: precedence climbing on the processor's stack. An operator that
    // binds tighter than Basic.min pushes min, the value so far and its own handler's address,
    // and evaluates its right side; the RTS that ends the right side goes to the handler. So
    // there are no stacks of values and operators to keep.
    // Numbers are 16-bit, -32767 to 32767: anything outside is *** >32767 ERR, and so is a
    // division by 0. * / and MOD work on the magnitudes and then take the sign, so -7/2 is -3,
    // and MOD's sign is the product's: 7 MOD -2 is -1.

    // Evaluates the expression at Basic.lp, Y (Basic.min = 0: all of it).
    // Output: Basic.opA = its value; Y at the token that ends it, and X = that token
    Expression()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        if (PL) { JMP operand }
        LDA Basic.ValuesL, X                // a variable
        STA Basic.opAL
        LDA Basic.ValuesH, X
        STA Basic.opAH
        JMP binary
    }

    // The value is in Basic.opA: an operator that binds tighter than min takes it as its left
    // side, else the expression is done.
    binary()
    {
        LDA [Basic.lp], Y
        TAX
        LDA Basic.min
        CMP Basic.Priorities, X
        if (C) { return; }
        INY
        PHA
        LDA Basic.Priorities, X
        STA Basic.min
        LDA Basic.opAH
        PHA
        LDA Basic.opAL
        PHA
        LDA handlersH - Basic.Token.Eq, X
        PHA
        LDA handlersL - Basic.Token.Eq, X
        PHA
        JMP Expression
    }

    // The operators' handlers, less 1, for RTS: = # <> <= >= < > + - * / ^ MOD AND OR
    // Each finds its left side on the stack (low, then high), its right side in Basic.opA, and
    // leaves its result there.
    const byte[] handlersL = {
        (equal - 1) % 256, (notEqual - 1) % 256, (notEqual - 1) % 256, (atMost - 1) % 256,
        (atLeast - 1) % 256, (less - 1) % 256, (greater - 1) % 256, (add - 1) % 256,
        (subtract - 1) % 256, (multiply - 1) % 256, (divide - 1) % 256, (power - 1) % 256,
        (modulo - 1) % 256, (and - 1) % 256, (or - 1) % 256
    };
    const byte[] handlersH = {
        (equal - 1) / 256, (notEqual - 1) / 256, (notEqual - 1) / 256, (atMost - 1) / 256,
        (atLeast - 1) / 256, (less - 1) / 256, (greater - 1) / 256, (add - 1) / 256,
        (subtract - 1) / 256, (multiply - 1) / 256, (divide - 1) / 256, (power - 1) / 256,
        (modulo - 1) / 256, (and - 1) / 256, (or - 1) / 256
    };

    // Not a variable: a number, an element, a string comparison, + or -, or a function.
    // Input: A = the token, Y past it
    operand()
    {
        CMP # Basic.Token.Num
        if (Z)
        {
            LDA [Basic.lp], Y
            STA Basic.opAL
            INY
            LDA [Basic.lp], Y
            STA Basic.opAH
            INY
            JMP binary
        }
        if (C)
        {
            CMP # Basic.Token.Arr
            if (NZ) { JMP Strings.Compare }
            Element();
            LDA [Basic.vp]
            STA Basic.opAH
            RMB0 Basic.vpL
            LDA [Basic.vp]
            STA Basic.opAL
            JMP binary
        }
        CMP # Basic.Token.Minus
        if (Z)
        {
            LDA # Basic.Unary
            Prefix();
            Negate();
            JMP binary
        }
        if (NC) { JMP Expression }          // +
        ASL A
        TAX
        JMP [Interp.Handlers - 2 * Basic.Token.Rem, X]
    }

    // After an operator: the priority it was found under, and on.
    byteResult()
    {
        STA Basic.opAL
        STZ Basic.opAH
        JMP after
    }

    after()
    {
        PLA
        STA Basic.min
        JMP binary
    }

    // After a function: A is its value.
    ByteValue()
    {
        STA Basic.opAL
        STZ Basic.opAH
        JMP binary
    }

    // An expression inside another, up to its ')': in brackets, or a function's.
    // Output: Basic.opA; Y past the ')'
    Nested()
    {
        LDA #0
        Prefix();
        INY
    }

    // An operand, and the operators after it that bind tighter than A.
    // *** TOO LONG ERR if the stack runs low.
    Prefix()
    {
        LDX Basic.min
        PHX
        STA Basic.min
        TSX
        CPX # Basic.stackFloor
        if (NC) { Console.TooLongError(); }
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
        PHA
        INY
        Nested();
        PLX
        LDA Basic.ValuesH, X
        if (Z) { Console.RangeError(); }
        STA Basic.vpH
        LDA Basic.ValuesL, X
        STA Basic.vpL
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z) { Console.RangeError(); }
        LDA [Basic.vp]                      // size >= index
        CMP Basic.opAL
        SMB0 Basic.vpL
        LDA [Basic.vp]
        SBC Basic.opAH
        if (NC) { Console.RangeError(); }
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

    // ---- The operators --------------------------------------------------------------------------

    add()
    {
        PLA
        CLC
        ADC Basic.opAL
        STA Basic.opAL
        PLA
        ADC Basic.opAH
        JMP checked
    }

    subtract()
    {
        PLA
        SEC
        SBC Basic.opAL
        STA Basic.opAL
        PLA
        SBC Basic.opAH
        JMP checked
    }

    // A sum: its high byte is in A, and V says if it passed 16 bits. -32768 is outside too.
    checked()
    {
        if (V) { Console.Range32Error(); }
        STA Basic.opAH
        CMP #0x80
        if (Z)
        {
            LDA Basic.opAL
            if (Z) { Console.Range32Error(); }
        }
        JMP after
    }

    multiply()
    {
        pull();
        Multiply();
        JMP after
    }

    divide()
    {
        pull();
        magnitudes();
        Divide();
        LDA Basic.opBL
        LDX Basic.opBH
        signed();
        JMP after
    }

    modulo()
    {
        pull();
        Modulo();
        JMP after
    }

    // a ^ b: 0 for b below 0, 1 for b = 0, else a * a ... (b times)
    power()
    {
        PLA
        STA Basic.baseL
        PLA
        STA Basic.baseH
        LDA Basic.opAL
        STA Basic.timesL
        LDA #1
        LDX Basic.opAH
        if (MI)
        {
            LDA #0
            STA Basic.timesL
            TAX
        }
        STX Basic.timesH
        STA Basic.opAL
        STZ Basic.opAH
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
        JMP after
    }

    equal()
    {
        LDX #1
        JMP same
    }

    notEqual()
    {
        LDX #0
        JMP same
    }

    // X = 1: is it the same? X = 0: is it different?
    same()
    {
        PLA
        EOR Basic.opAL
        STA Basic.opAL
        PLA
        EOR Basic.opAH
        ORA Basic.opAL
        STX Basic.temp
        if (NZ) { LDA #1 }
        EOR Basic.temp
        JMP byteResult
    }

    less()
    {
        LDX #0
        SEC
        JMP below
    }

    atLeast()
    {
        LDX #1
        SEC
        JMP below
    }

    atMost()
    {
        LDX #0
        CLC
        JMP below
    }

    greater()
    {
        LDX #1
        CLC
        JMP below
    }

    // C set: is the left side less than the right? C clear: is it less, or the same?
    // X = 1: the other way round.
    below()
    {
        PLA
        SBC Basic.opAL
        PLA
        SBC Basic.opAH
        if (V) { EOR #0x80 }
        ASL A                               // C = yes
        TXA
        ADC #0
        AND #1
        JMP byteResult
    }

    and()
    {
        PLA
        STA Basic.temp
        PLA
        ORA Basic.temp
        if (NZ)
        {
            LDA Basic.opAL
            ORA Basic.opAH
            if (NZ) { LDA #1 }
        }
        JMP byteResult
    }

    or()
    {
        PLA
        ORA Basic.opAL
        STA Basic.opAL
        PLA
        ORA Basic.opAL
        ORA Basic.opAH
        if (NZ) { LDA #1 }
        JMP byteResult
    }

    // ---- Arithmetic ------------------------------------------------------------------------------

    // Basic.opB = the left side, from under the return address.
    pull()
    {
        PLA
        PLX
        STA Basic.temp
        STX Basic.temp2
        PLA
        STA Basic.opBL
        PLA
        STA Basic.opBH
        LDA Basic.temp2
        PHA
        LDA Basic.temp
        PHA
    }

    // opA = opB * opA. Two numbers of 256 or more cannot give 32767 or less, so one of them is
    // a byte: the loop ends with its last bit.
    Multiply()
    {
        magnitudes();
        LDA Basic.opAH                      // the byte in opA
        if (NZ)
        {
            LDX Basic.opBH
            if (NZ) { Console.Range32Error(); }
            STA Basic.opBH
            LDA Basic.opAL
            LDX Basic.opBL
            STX Basic.opAL
            STA Basic.opBL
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
                if (MI) { Console.Range32Error(); }
            }
            LDA Basic.opAL
            if (Z) { break; }
            ASL Basic.opBL
            ROL Basic.opBH
            if (MI) { Console.Range32Error(); }
        }
        remainder();
    }

    // opA = opB MOD opA, with the product's sign
    Modulo()
    {
        magnitudes();
        Divide();
        remainder();
    }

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

    // Makes opA and opB positive; Basic.sign's bit 7 = their signs differed.
    magnitudes()
    {
        LDA Basic.opAH
        EOR Basic.opBH
        STA Basic.sign
        LDX #(Basic.opB - Basic.opA)
        LDA Basic.opBH
        if (MI) { negateX(); }
        LDA Basic.opAH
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

    // opB = opB / opA, both positive, and the remainder in Basic.rest. A divisor of 0 is
    // *** >32767 ERR.
    Divide()
    {
        LDX #8
        STZ Basic.restH
        LDA Basic.opAH
        if (Z)                              // by a byte: the remainder stays in A
        {
            LDA Basic.opAL
            if (Z) { Console.Range32Error(); }
            LDA Basic.opBH                  // under 256: half the steps
            if (Z)
            {
                LDA Basic.opBL
                STA Basic.opBH
                STZ Basic.opBL
            }
            else
            {
                LDX #16
            }
            LDA #0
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

    // ---- What an operand may start with: from Interp.Handlers, Y past the token -------------------

    Not()
    {
        LDA # Basic.Unary
        Prefix();
        LDX #0
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z) { INX }
        TXA
        JMP ByteValue
    }

    Bracket()
    {
        Nested();
        JMP binary
    }

    Abs()
    {
        Nested();
        LDA Basic.opAH
        if (MI) { Negate(); }
        JMP binary
    }

    Sgn()
    {
        Nested();
        LDA Basic.opAH
        if (MI)
        {
            LDA #0xFF
            STA Basic.opAL
            STA Basic.opAH
            JMP binary
        }
        ORA Basic.opAL
        if (NZ) { LDA #1 }
        JMP ByteValue
    }

    // RND(n): the next number of a 16-bit xorshift (shifts 7, 3, 4: Ken's), its low 15 bits
    // MOD n. So 0 to n-1 for n above 0, n+1 to 0 below 0, and *** >32767 ERR for 0.
    Rnd()
    {
        Nested();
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
        JMP binary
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
        Nested();
        LDA [Basic.opA]
        JMP ByteValue
    }

    // PINS(n): pin n (0 to 15, else *** RANGE ERR) of the VIA's ports, 1 or 0
    Pins()
    {
        Nested();
        LDA Basic.opAH
        if (NZ) { Console.RangeError(); }
        LDA Basic.opAL
        CMP #16
        if (C) { Console.RangeError(); }
        GPIO.PinRead();
        JMP ByteValue
    }

    // LEN( string )
    Len()
    {
        Strings.Operand();
        INY
        LDA Basic.sLen
        JMP ByteValue
    }

    // ASC( string ): its first character's code (0 for an empty string)
    Asc()
    {
        Strings.Operand();
        INY
        LDA Basic.sLen
        if (NZ)
        {
            LDA [Basic.sPtr]
            AND #0x7F
        }
        JMP ByteValue
    }
}

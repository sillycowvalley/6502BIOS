unit Eval
{
    // The expression evaluator, as Integer BASIC's: one pass over the tokens with a stack of
    // values and a stack of operators, the operators reduced by priority (Basic.Priorities).
    // Numbers are 16-bit, -32767 to 32767: anything outside is *** >32767 ERR, and so is a
    // division by 0. * / and MOD work on the magnitudes and then take the sign, so -7/2 is -3,
    // and MOD's sign is the product's: 7 MOD -2 is -1.

    // Evaluates the expression at Basic.lp, Basic.tp. It may be inside another (a subscript):
    // its stacks start where the other's are.
    // Output: Basic.opA = its value; Basic.tp past it
    Expression()
    {
        LDA #0                              // the bottom: an operator 0, a marker
        pushOperator();
        loop
        {
            operand();
            loop                            // operators and ')'
            {
                LDY Basic.tp
                LDA [Basic.lp], Y
                CMP # Basic.Token.RParen
                if (Z)
                {
                    reduceToMarker();
                    LDX Basic.osp
                    LDA Basic.operators - 1, X
                    if (Z) { break; }       // not ours: the end
                    INC Basic.tp
                    DEC Basic.osp
                    CMP # Basic.Token.LParen
                    if (Z) { continue; }
                    function();             // ABS( SGN( RND(
                    continue;
                }
                CMP # Basic.Token.Or
                if (NC) { break; }          // the end
                CMP #(Basic.Token.Pow + 1)
                if (C) { break; }
                INC Basic.tp
                PHA
                TAX
                LDA Basic.Priorities - Basic.Token.Or, X
                reduceFor();
                PLA
                pushOperator();
                operand();
            }
            break;
        }
        loop                                // reduce to the bottom
        {
            LDX Basic.osp
            LDA Basic.operators - 1, X
            if (Z) { break; }
            reduce();
        }
        DEC Basic.osp                       // the bottom
        popA();
    }

    // Unary operators, '(' and functions (stacked), then a number or a variable (pushed).
    operand()
    {
        loop
        {
            LDY Basic.tp
            LDA [Basic.lp], Y
            if (MI)
            {
                LDA Basic.tp
                PHA
                Vars.Scan();
                CMP #('$' | 0x80)
                if (Z)
                {
                    PLA
                    STA Basic.tp
                    Strings.Compare();      // string = string
                    pushA();
                    return;
                }
                CMP #('(' | 0x80)
                if (Z)
                {
                    PLA
                    STA Basic.tp
                    Vars.Element();
                }
                else
                {
                    PLA
                    Vars.FindScanned();     // a number: the name read once
                }
                LDA [Basic.vp]
                STA Basic.opAL
                LDY #1
                LDA [Basic.vp], Y
                STA Basic.opAH
                pushA();
                return;
            }
            CMP # Basic.Token.Quote
            if (Z)
            {
                Strings.Compare();
                pushA();
                return;
            }
            INC Basic.tp
            CMP # Basic.Token.Len
            if (Z)
            {
                Strings.Length();
                pushA();
                return;
            }
            CMP # Basic.Token.Asc
            if (Z)
            {
                Strings.Code();
                pushA();
                return;
            }
            CMP # Basic.Token.Num
            if (Z)
            {
                INY
                LDA [Basic.lp], Y
                STA Basic.opAL
                INY
                LDA [Basic.lp], Y
                STA Basic.opAH
                INC Basic.tp
                INC Basic.tp
                pushA();
                return;
            }
            CMP # Basic.Token.Peek
            if (Z) { pushOperator(); continue; }
            CMP # Basic.Token.PinsFn
            if (Z) { pushOperator(); continue; }
            CMP # Basic.Token.Neg
            if (NC) { Console.SyntaxError(); }
            CMP #(Basic.Token.LParen + 1)
            if (C) { Console.SyntaxError(); }
            pushOperator();                 // - + NOT ABS( SGN( RND( (
        }
    }

    // Reduces while the stacked operator's priority is at least A's.
    // Input: A = the arriving operator's priority
    reduceFor()
    {
        STA Basic.temp
        loop
        {
            LDX Basic.osp
            LDA Basic.operators - 1, X
            CMP # Basic.Token.Or
            if (NC) { break; }              // the bottom
            TAX
            LDA Basic.Priorities - Basic.Token.Or, X
            CMP Basic.temp
            if (NC) { break; }              // lower: stays
            reduce();
        }
    }

    // Reduces down to the nearest marker: '(', a function, or the bottom.
    reduceToMarker()
    {
        loop
        {
            LDX Basic.osp
            LDA Basic.operators - 1, X
            CMP # Basic.Token.Or
            if (NC) { break; }              // the bottom
            CMP # Basic.Token.Abs
            if (C) { break; }               // a function or '('
            reduce();
        }
    }

    // Applies the operator on top of the operator stack.
    reduce()
    {
        DEC Basic.osp
        LDX Basic.osp
        LDA Basic.operators, X
        CMP # Basic.Token.Neg
        if (C)                              // unary
        {
            PHA
            popA();
            PLA
            switch (A)
            {
                case Basic.Token.Neg: { negateA(); }
                case Basic.Token.Not: { isZero(); }
            }
            pushA();
            return;
        }
        PHA
        popB();
        popA();
        PLA
        switch (A)
        {
            case Basic.Token.Or:    { or(); }
            case Basic.Token.And:   { and(); }
            case Basic.Token.Eq:    { equal(); }
            case Basic.Token.Ne:    { equal(); isZero(); }
            case Basic.Token.NeAlt: { equal(); isZero(); }
            case Basic.Token.Lt:    { less(); }
            case Basic.Token.Gt:    { swap(); less(); }
            case Basic.Token.Le:    { swap(); less(); isZero(); }
            case Basic.Token.Ge:    { less(); isZero(); }
            case Basic.Token.Plus:  { Add(); }
            case Basic.Token.Minus: { subtract(); }
            case Basic.Token.Mul:   { Multiply(); }
            case Basic.Token.Div:   { divide(); }
            case Basic.Token.Mod:   { modulo(); }
            case Basic.Token.Pow:   { power(); }
        }
        pushA();
    }

    // A ')' closed a function: apply it to the value on top.
    // Input: A = its token
    function()
    {
        PHA
        popA();
        PLA
        switch (A)
        {
            case Basic.Token.Abs:
            {
                LDA Basic.opAH
                if (MI) { negateA(); }
            }
            case Basic.Token.Sgn:
            {
                LDA Basic.opAH
                if (MI)
                {
                    LDA #0xFF
                    STA Basic.opAL
                    STA Basic.opAH
                }
                else
                {
                    ORA Basic.opAL
                    if (NZ)
                    {
                        LDA #1
                        STA Basic.opAL
                        STZ Basic.opAH
                    }
                }
            }
            case Basic.Token.Rnd:
            {
                random();
            }
            case Basic.Token.Peek:
            {
                LDA [Basic.opA]             // the byte at that address (-1 is 0xFFFF)
                STA Basic.opAL
                STZ Basic.opAH
            }
            case Basic.Token.PinsFn:
            {
                pinRead();
            }
        }
        pushA();
    }

    // PINS(n): pin n (0 to 15, else *** RANGE ERR) of the VIA's ports, 1 or 0.
    pinRead()
    {
        LDA Basic.opAH
        if (NZ) { Vars.RangeError(); }
        LDA Basic.opAL
        CMP #16
        if (C) { Vars.RangeError(); }
        GPIO.PinRead();
        STA Basic.opAL
        STZ Basic.opAH
    }

    // ---- The stacks ---------------------------------------------------------------------------

    // Input: A = operator. *** TOO LONG ERR when the stack is full.
    pushOperator()
    {
        LDX Basic.osp
        CPX # Basic.stackSize
        if (C) { Console.TooLongError(); }
        STA Basic.operators, X
        INC Basic.osp
    }

    pushA()
    {
        LDX Basic.vsp
        CPX # Basic.stackSize
        if (C) { Console.TooLongError(); }
        LDA Basic.opAL
        STA Basic.valuesL, X
        LDA Basic.opAH
        STA Basic.valuesH, X
        INC Basic.vsp
    }

    popA()
    {
        DEC Basic.vsp
        LDX Basic.vsp
        LDA Basic.valuesL, X
        STA Basic.opAL
        LDA Basic.valuesH, X
        STA Basic.opAH
    }

    popB()
    {
        DEC Basic.vsp
        LDX Basic.vsp
        LDA Basic.valuesL, X
        STA Basic.opBL
        LDA Basic.valuesH, X
        STA Basic.opBH
    }

    swap()
    {
        LDA Basic.opAL
        LDX Basic.opBL
        STA Basic.opBL
        STX Basic.opAL
        LDA Basic.opAH
        LDX Basic.opBH
        STA Basic.opBH
        STX Basic.opAH
    }

    // ---- Arithmetic: a and b in, the result in a ----------------------------------------------

    // a + b
    Add()
    {
        CLC
        LDA Basic.opAL
        ADC Basic.opBL
        STA Basic.opAL
        LDA Basic.opAH
        ADC Basic.opBH
        STA Basic.opAH
        if (V) { Console.RangeError(); }
        checkRange();
    }

    // a - b
    subtract()
    {
        SEC
        LDA Basic.opAL
        SBC Basic.opBL
        STA Basic.opAL
        LDA Basic.opAH
        SBC Basic.opBH
        STA Basic.opAH
        if (V) { Console.RangeError(); }
        checkRange();
    }

    // -32768 is outside the range.
    checkRange()
    {
        LDA Basic.opAH
        CMP #0x80
        if (Z)
        {
            LDA Basic.opAL
            if (Z) { Console.RangeError(); }
        }
    }

    // a * b
    Multiply()
    {
        magnitudes();
        LDA #0                              // the product: TOP3 TOP2 TOP1 TOP0
        STA ZP.TOP2
        STA ZP.TOP3
        LDX #16
        loop
        {
            LSR Basic.opBH
            ROR Basic.opBL
            if (C)
            {
                CLC
                LDA ZP.TOP2
                ADC Basic.opAL
                STA ZP.TOP2
                LDA ZP.TOP3
                ADC Basic.opAH
                STA ZP.TOP3
            }
            ROR ZP.TOP3
            ROR ZP.TOP2
            ROR ZP.TOP1
            ROR ZP.TOP0
            DEX
            if (Z) { break; }
        }
        LDA ZP.TOP3
        ORA ZP.TOP2
        if (NZ) { Console.RangeError(); }
        LDA ZP.TOP1
        if (MI) { Console.RangeError(); }
        STA Basic.opAH
        LDA ZP.TOP0
        STA Basic.opAL
        applySign();
    }

    // a / b
    divide()
    {
        magnitudes();
        divideMagnitudes();
        applySign();
    }

    // a MOD b: the remainder, with the product's sign
    modulo()
    {
        magnitudes();
        divideMagnitudes();
        LDA ZP.TOP0
        STA Basic.opAL
        LDA ZP.TOP1
        STA Basic.opAH
        applySign();
    }

    // a ^ b: 0 for b below 0, 1 for b = 0, else a * a ... (b times)
    power()
    {
        LDA Basic.opBH
        if (MI)
        {
            STZ Basic.opAL
            STZ Basic.opAH
            return;
        }
        LDA Basic.opAL                      // the base and the count in NEXT
        STA ZP.NEXT0
        LDA Basic.opAH
        STA ZP.NEXT1
        LDA Basic.opBL
        STA ZP.NEXT2
        LDA Basic.opBH
        STA ZP.NEXT3
        LDA #1
        STA Basic.opAL
        STZ Basic.opAH
        loop
        {
            LDA ZP.NEXT2
            ORA ZP.NEXT3
            if (Z) { break; }
            LDA ZP.NEXT0
            STA Basic.opBL
            LDA ZP.NEXT1
            STA Basic.opBH
            Multiply();
            LDA ZP.NEXT2
            if (Z) { DEC ZP.NEXT3 }
            DEC ZP.NEXT2
        }
    }

    // Makes a and b positive; Basic.sign bit 7 = the signs differ.
    magnitudes()
    {
        LDA Basic.opAH
        EOR Basic.opBH
        STA Basic.sign
        LDA Basic.opAH
        if (MI) { negateA(); }
        LDA Basic.opBH
        if (MI)
        {
            SEC
            LDA #0
            SBC Basic.opBL
            STA Basic.opBL
            LDA #0
            SBC Basic.opBH
            STA Basic.opBH
        }
    }

    applySign()
    {
        LDA Basic.sign
        if (MI) { negateA(); }
    }

    // a / b on magnitudes: the quotient in a, the remainder in TOP0, TOP1.
    // A divisor of 0 is *** >32767 ERR.
    divideMagnitudes()
    {
        LDA Basic.opBL
        ORA Basic.opBH
        if (Z) { Console.RangeError(); }
        STZ ZP.TOP0
        STZ ZP.TOP1
        LDX #16
        loop
        {
            ASL Basic.opAL
            ROL Basic.opAH
            ROL ZP.TOP0
            ROL ZP.TOP1
            SEC
            LDA ZP.TOP0
            SBC Basic.opBL
            TAY
            LDA ZP.TOP1
            SBC Basic.opBH
            if (C)
            {
                STA ZP.TOP1
                STY ZP.TOP0
                INC Basic.opAL
            }
            DEX
            if (Z) { break; }
        }
    }

    negateA()
    {
        SEC
        LDA #0
        SBC Basic.opAL
        STA Basic.opAL
        LDA #0
        SBC Basic.opAH
        STA Basic.opAH
    }

    // a = 1 if a is 0, else 0 (NOT)
    isZero()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z)
        {
            LDA #1
            STA Basic.opAL
            STZ Basic.opAH
            return;
        }
        STZ Basic.opAL
        STZ Basic.opAH
    }

    // a = 1 if a = b, else 0
    equal()
    {
        LDA Basic.opAL
        CMP Basic.opBL
        if (Z)
        {
            LDA Basic.opAH
            CMP Basic.opBH
            if (Z)
            {
                LDA #1
                STA Basic.opAL
                STZ Basic.opAH
                return;
            }
        }
        STZ Basic.opAL
        STZ Basic.opAH
    }

    // a = 1 if a < b (signed), else 0
    less()
    {
        LDA Basic.opAL
        CMP Basic.opBL
        LDA Basic.opAH
        SBC Basic.opBH
        if (V) { EOR #0x80 }
        STZ Basic.opAH
        STZ Basic.opAL
        if (MI) { INC Basic.opAL }
    }

    // a = 1 if a and b are both not 0, else 0
    and()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z) { return; }                  // a is 0: so is the answer
        LDA Basic.opBL
        ORA Basic.opBH
        if (NZ) { LDA #1 }
        STA Basic.opAL
        STZ Basic.opAH
    }

    // a = 1 if a or b is not 0, else 0
    or()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        ORA Basic.opBL
        ORA Basic.opBH
        if (NZ) { LDA #1 }
        STA Basic.opAL
        STZ Basic.opAH
    }

    // RND(n): the next number of a 16-bit xorshift (shifts 7, 3, 4: Ken's), its low 15 bits
    // MOD n. So 0 to n-1 for n above 0, n+1 to 0 below 0, and *** >32767 ERR for 0.
    // Input: a = n. Output: a
    random()
    {
        LDA Basic.opAL                      // n to b
        STA Basic.opBL
        LDA Basic.opAH
        STA Basic.opBH
        LDA Basic.rndXL
        ORA Basic.rndXH
        if (Z)
        {
            LDA #1                          // the seed
            STA Basic.rndXL
        }
        LDA Basic.rndXH                     // x ^= x << 7
        LSR A
        LDA Basic.rndXL
        ROR A
        EOR Basic.rndXH
        STA Basic.rndXH
        LDA #0
        ROR A
        EOR Basic.rndXL
        STA Basic.rndXL
        LDA Basic.rndXL                     // x ^= x >> 3
        STA ZP.TOP0
        LDA Basic.rndXH
        LSR A
        ROR ZP.TOP0
        LSR A
        ROR ZP.TOP0
        LSR A
        ROR ZP.TOP0
        EOR Basic.rndXH
        STA Basic.rndXH
        LDA ZP.TOP0
        EOR Basic.rndXL
        STA Basic.rndXL
        LDA Basic.rndXH                     // x ^= x << 4
        STA ZP.TOP1
        LDA Basic.rndXL
        ASL A
        ROL ZP.TOP1
        ASL A
        ROL ZP.TOP1
        ASL A
        ROL ZP.TOP1
        ASL A
        ROL ZP.TOP1
        EOR Basic.rndXL
        STA Basic.rndXL
        LDA ZP.TOP1
        EOR Basic.rndXH
        STA Basic.rndXH
        LDA Basic.rndXL                     // its low 15 bits MOD n
        STA Basic.opAL
        LDA Basic.rndXH
        AND #0x7F
        STA Basic.opAH
        modulo();
    }
}

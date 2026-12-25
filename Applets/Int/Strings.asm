unit Strings
{
    // Strings, as Integer BASIC had them: a string variable has the room DIM gave it and a
    // current length; A$(i) is the string from character i, A$(i,j) characters i to j. A string
    // is never part of arithmetic: it is assigned, printed, compared (= # <>), or measured
    // (LEN( ASC( ). A string operand is Basic.sPtr and Basic.sLen; its characters have bit 7 set,
    // in a line and in a variable.

    // The string operand at Basic.lp, Y: "text" (or a file name), name$ or name$(i[,j]).
    // Output: Basic.sPtr, Basic.sLen; Y past it
    Operand()
    {
        LDA [Basic.lp], Y
        INY
        operandAfter();
    }

    // Operand, from past its token. Input: A = the token
    operandAfter()
    {
        CMP # Basic.Token.Quote
        if (C)                              // or Text
        {
            LDX #0xFF                       // sPtr = lp + Y; it ends at the next token
            CLC
            TYA
            ADC Basic.lpL
            STA Basic.sPtrL
            LDA Basic.lpH
            ADC #0
            STA Basic.sPtrH
            loop
            {
                INX
                LDA [Basic.lp], Y
                if (PL) { break; }
                INY
                if (Z) { break; }           // (never)
            }
            STX Basic.sLen
            return;
        }
        part();
        LDX Basic.sLast
        if (NZ)                             // (i,j): i - 1 <= j <= the length
        {
            CMP Basic.sLast
            if (NC) { Console.StringError(); return; }
            TXA
        }
        SBC Basic.sFirst                    // (C is set)
        if (NC) { Console.StringError(); return; }
        STA Basic.sLen
    }

    // name$, name$(i) or name$(i,j), at Basic.lp, Y.
    // Output: Basic.vp = its length's address; Basic.sFirst = i - 1 (0 without one), at most the length;
    //         Basic.sPtr = the address of character i; Basic.sLast = j (0 without one); Y past it;
    //         A = the length, and C set
    part()
    {
        LDA [Basic.lp], Y                   // the variable
        PHA
        INY
        LDX #0
        STZ Basic.sLast
        LDA [Basic.lp], Y
        CMP # Basic.Token.LParen
        if (Z)
        {
            index();
#ifdef CPU_6502
            SBC #0                          // C is clear: Eval.Expression ends so
#else
            DEC A
#endif
            PHA
            LDA [Basic.lp], Y
            AND # Basic.Token.Comma         // 0 for the ')'
            if (NZ) { index(); }
            STA Basic.sLast
            INY
            PLX
        }
        STX Basic.sFirst
        PLA
        Vars.Block();
        SEC
        LDA Basic.vpL
        ADC Basic.sFirst
        STA Basic.sPtrL
        LDA Basic.vpH
        ADC #0
        STA Basic.sPtrH
        LDA [Basic.vp]
        CMP Basic.sFirst
        if (C) { return; }
        Console.StringError();
    }

    // A string index: 1 to 255. 0 is *** STRING ERR; below 0 or over 255, *** >255 ERR.
    // Input: Y at the token before it. Output: A = the index; Y at the token after it
    index()
    {
        Eval.Next();
        Check();
    }

    // As index, for the value in Basic.opA. Preserves: X
    Check()
    {
        AsByte();
        if (NZ) { return; }
        Console.StringError();
    }

    // A = the value in Basic.opA, and its flags: *** >255 ERR if it is not a byte. Preserves: X
    AsByte()
    {
        LDA Basic.opAH
        if (NZ) { Console.Over255Error(); return; }
        LDA Basic.opAL
    }

    // name$ = string, name$(i) = string: the copy starts at character i (1 without one) and
    // the string ends where the copy ends (A$(1) = "J" leaves A$ as J). i may be at most the
    // length + 1; past the room DIM gave is *** STR OVFL ERR.
    Assign()
    {
        target();
        INY                                 // '='
        Operand();
        copy();
    }

    // INPUT name$: a line of its own, with no '?'. Y is past its Token.Str
    Input()
    {
        target();
        Flow.ReadReply();
        STX Basic.sLen
        InBuf();
        copy();
    }

    // Basic.sPtr = Basic.InBuf
    InBuf()
    {
        LDA #(Basic.InBuf % 256)
        STA Basic.sPtrL
        LDA #(Basic.InBuf / 256)
        STA Basic.sPtrH
    }

    // The string to assign to, as part: Basic.to, toFirst and toPtr.
    target()
    {
        part();
        LDX Basic.vpL                       // (odd: the room is before the length)
        DEX
        STX Basic.toL
        LDX Basic.vpH
        STX Basic.toH
        LDX Basic.sFirst
        STX Basic.toFirst
        LDX Basic.sPtrL
        STX Basic.toPtrL
        LDX Basic.sPtrH
        STX Basic.toPtrH
    }

    // Copies the operand there.
    copy()
    {
        STY Basic.tp
        CLC                                 // the new length, within the room
        LDA Basic.toFirst
        ADC Basic.sLen
        if (C) { overflow(); return; }
        TAX
        SBC [Basic.to]                      // C is clear: new length - room - 1
        if (C) { overflow(); return; }
        LDY #1
        TXA
        STA [Basic.to], Y
        DEY
        loop
        {
            CPY Basic.sLen
            if (Z) { break; }
            LDA [Basic.sPtr], Y
            ORA #0x80
            STA [Basic.toPtr], Y
            INY
            if (Z) { break; }               // (never)
        }
        LDY Basic.tp
    }

    overflow()
    {
        LDX # Basic.Message.StrOvfl
        Console.Error();
    }

    // string = string, string # string, string <> string, in an expression: 1 or 0.
    // Input: A = the first token, Y past it
    Compare()
    {
        operandAfter();
        LDA Basic.sLen
        PHA
        LDA Basic.sPtrL
        PHA
        LDA Basic.sPtrH
        PHA
        LDA [Basic.lp], Y                   // the comparison
        PHA
        INY
        Operand();
        STY Basic.tp
        PLA
        STA Basic.temp
        PLA
        STA Basic.dstH
        PLA
        STA Basic.dstL
        PLA
        LDX #3                              // different (4: the same)
        CMP Basic.sLen
        if (Z)
        {
            TAY
            loop
            {
                if (Z) { INX break; }
                DEY
                LDA [Basic.dst], Y
                CMP [Basic.sPtr], Y
                if (NZ) { break; }
                TYA
            }
        }
        LDY Basic.tp
        TXA
        LDX Basic.temp
        Eval.Relate();
    }

    // PRINT's string item.
    Print()
    {
        Operand();
        PHY
        LDY #0
        loop
        {
            CPY Basic.sLen
            if (Z) { break; }
            LDA [Basic.sPtr], Y
            Console.Char();
            INY
            if (Z) { break; }               // (never)
        }
        PLY
    }
}

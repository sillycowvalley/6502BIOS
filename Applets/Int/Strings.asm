unit Strings
{
    // Strings, as Integer BASIC had them: a string variable has the room DIM gave it and a
    // current length; A$(i) is the string from character i, A$(i,j) characters i to j. A string
    // is never part of arithmetic: it is assigned, printed, compared (= # <>), or measured
    // (LEN( ASC( ). A string operand is Basic.sPtr and Basic.sLen; its characters have bit 7 set,
    // in a line and in a variable.

    // The string operand at Basic.lp, Y: "text", name$ or name$(i[,j]).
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
        if (Z)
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
            }
            STX Basic.sLen
            return;
        }
        part();
        LDA Basic.Lengths, X
        LDX Basic.sLast
        if (NZ)                             // (i,j): i <= j <= the length
        {
            CMP Basic.sLast
            if (NC) { Console.StringError(); return; }
            TXA
            CMP Basic.sFirst
            if (Z) { Console.StringError(); return; }
        }
        SEC                                 // (i): i - 1 <= the length
        SBC Basic.sFirst
        if (NC) { Console.StringError(); return; }
        STA Basic.sLen
        LDX # Basic.sPtr
        place();
    }

    // name$, name$(i) or name$(i,j), at Basic.lp, Y.
    // Output: X = the variable; Basic.vp = where it is; Basic.sFirst = i - 1 (0 without one);
    //         Basic.sLast = j (0 without one); Y past it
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
            INY
            index();
            DEC A
            PHA
            LDA #0
            CPX # Basic.Token.Comma
            if (Z)
            {
                INY
                index();
            }
            STA Basic.sLast
            INY                             // ')'
            PLX
        }
        STX Basic.sFirst
        PLX
        Vars.Locate();
    }

    // A string index: 1 to 255. 0 is *** STRING ERR; below 0 or over 255, *** >255 ERR.
    // Output: A = the index; Y at the token after it, X = that token
    index()
    {
        LDA #0
        Eval.Prefix();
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

    // The pointer at X = the address of character Basic.sFirst + 1 of the string at Basic.vp.
    place()
    {
        LDA Basic.vpL                       // even, so vp + 2 + sFirst
        ORA #1
        SEC
        ADC Basic.sFirst
        STA 0x00, X
        LDA Basic.vpH
        ADC #0
        STA 0x01, X
    }

    // name$ = string, name$(i) = string: the copy starts at character i (1 without one) and
    // the string ends where the copy ends (A$(1) = "J" leaves A$ as J). i may be at most the
    // length + 1; past the room DIM gave is *** STR OVFL ERR.
    Assign()
    {
        target();
        PHX
        LDX Basic.sFirst
        PHX
        INY                                 // '='
        Operand();
        JMP copy
    }

    // INPUT name$: a line of its own, with no '?'. Y is past its Token.Str
    Input()
    {
        target();
        PHX
        LDX Basic.sFirst
        PHX
        Flow.ReadReply();
        STX Basic.sLen
        STZ Basic.sPtrL
        LDA #(Basic.InBuf / 256)
        STA Basic.sPtrH
        JMP copy
    }

    // The string to assign to, as part, with i checked.
    target()
    {
        part();
        LDA Basic.Lengths, X
        CMP Basic.sFirst
        if (C) { return; }
        Console.StringError();
    }

    // Copies the operand into the string on the stack: i - 1, and the variable below it.
    copy()
    {
        PLA
        STA Basic.sFirst
        PLX
        PHY
        Vars.Locate();
        CLC                                 // the new length, within the room
        LDA Basic.sFirst
        ADC Basic.sLen
        if (C) { overflow(); return; }
        if (NZ)
        {
            LDY Basic.vpH                   // not DIMmed: no room
            if (Z) { overflow(); return; }
            DEC A
            CMP [Basic.vp]
            if (C) { overflow(); return; }
            INC A
        }
        STA Basic.Lengths, X
        LDX # Basic.dst
        place();
        LDY #0
        loop
        {
            CPY Basic.sLen
            if (Z) { break; }
            LDA [Basic.sPtr], Y
            ORA #0x80
            STA [Basic.dst], Y
            INY
        }
        PLY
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
        LDA Basic.sPtrL
        PHA
        LDA Basic.sPtrH
        PHA
        LDA Basic.sLen
        PHA
        LDA [Basic.lp], Y                   // the comparison
        PHA
        INY
        Operand();
        STY Basic.tp
        PLA
        STA Basic.temp
        PLA
        PLX
        STX Basic.dstH
        PLX
        STX Basic.dstL
        LDX #1                              // different
        CMP Basic.sLen
        if (Z)
        {
            TAY
            loop
            {
                if (Z) { INX break; }       // the same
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
        }
        PLY
    }
}

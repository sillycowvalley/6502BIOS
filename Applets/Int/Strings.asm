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
        LDX Basic.sLast
        if (NZ)                             // (i,j): i <= j <= the length
        {
            CMP Basic.sLast
            if (NC) { Console.StringError(); }
            TXA
            CMP Basic.sFirst
            if (Z) { Console.StringError(); }
        }
        SEC                                 // (i): i - 1 <= the length
        SBC Basic.sFirst
        if (NC) { Console.StringError(); }
        STA Basic.sLen
        place();
        STX Basic.sPtrL
        STA Basic.sPtrH
    }

    // name$, name$(i) or name$(i,j), at Basic.lp, Y.
    // Output: Basic.vp = the string; Basic.sFirst = i - 1 (0 without one); Basic.sLast = j (0
    //         without one); A = its length; Y past it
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
        LDA Basic.ValuesL, X
        STA Basic.vpL
        LDA Basic.ValuesH, X
        if (Z) { LDA #(Basic.ValuesL / 256) }   // not DIMmed: no room, no length
        STA Basic.vpH
        SMB0 Basic.vpL
        LDA [Basic.vp]
        RMB0 Basic.vpL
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
        LDA Basic.opAH
        if (NZ) { Console.Over255Error(); }
        LDA Basic.opAL
        if (Z) { Console.StringError(); }
    }

    // Output: X (low), A (high) = the address of character Basic.sFirst + 1 of the string
    place()
    {
        LDA Basic.vpL                       // even, so vp + 2 + sFirst
        ORA #1
        SEC
        ADC Basic.sFirst
        TAX
        LDA Basic.vpH
        ADC #0
    }

    // name$ = string, name$(i) = string: the copy starts at character i (1 without one) and
    // the string ends where the copy ends (A$(1) = "J" leaves A$ as J). i may be at most the
    // length + 1; past the room DIM gave is *** STR OVFL ERR.
    Assign()
    {
        target();
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.sFirst
        PHA
        INY                                 // '='
        Operand();
        PLA
        STA Basic.sFirst
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        copy();
    }

    // INPUT name$: a line of its own, with no '?'.
    Input()
    {
        target();
        Flow.ReadReply();
        STX Basic.sLen
        LDA #(Basic.InBuf % 256)
        STA Basic.sPtrL
        LDA #(Basic.InBuf / 256)
        STA Basic.sPtrH
        copy();
    }

    // The string to assign to, and where in it: as part, with i checked.
    target()
    {
        part();
        CMP Basic.sFirst
        if (NC) { Console.StringError(); }
    }

    // Copies the operand into the string at Basic.vp, from character Basic.sFirst + 1.
    copy()
    {
        STY Basic.tp
        CLC                                 // the new length, within the room
        LDA Basic.sFirst
        ADC Basic.sLen
        if (C) { overflow(); }
        CMP [Basic.vp]
        if (C) { if (NZ) { overflow(); } }
        PHA
        place();
        STX Basic.dstL
        STA Basic.dstH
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
        PLA
        LDY #1
        STA [Basic.vp], Y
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
        EOR # Basic.Token.Eq                // 0: =
        STA Basic.temp
        PLX
        PLA
        STA Basic.dstH
        PLA
        STA Basic.dstL
        LDY Basic.sLen
        CPX Basic.sLen
        if (Z)
        {
            loop                            // Z: the same so far
            {
                TYA
                if (Z) { break; }
                DEY
                LDA [Basic.dst], Y
                EOR [Basic.sPtr], Y
                if (NZ) { break; }
            }
        }
        PHP
        LDY Basic.tp
        LDA #0
        PLP
        if (Z) { INC A }                    // 1: they are the same
        LDX Basic.temp
        if (NZ) { EOR #1 }
        JMP Eval.ByteValue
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
            AND #0x7F
            Console.Char();
            INY
        }
        PLY
    }
}

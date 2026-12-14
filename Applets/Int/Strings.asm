unit Strings
{
    // Strings, as Integer BASIC had them: a string variable has the room DIM gave it and a
    // current length; A$(i) is the string from character i, A$(i,j) characters i to j. A string
    // is never part of arithmetic: it is assigned, printed, compared (= # <>), or measured
    // (LEN( ASC( ). A string operand is Basic.sPtr and Basic.sLen; a literal's characters keep
    // bit 7 (as in the line record), so every use masks it off.

    // The string operand at Basic.lp, Basic.tp: "text", name$ or name$(i[,j]).
    // Output: Basic.sPtr, Basic.sLen; Basic.tp past it
    Operand()
    {
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Quote
        if (Z)
        {
            INY
            STY Basic.tp
            CLC                             // sPtr = lp + tp
            TYA
            ADC Basic.lpL
            STA Basic.sPtrL
            LDA Basic.lpH
            ADC #0
            STA Basic.sPtrH
            loop
            {
                LDA [Basic.lp], Y
                CMP # Basic.Token.Quote
                if (Z) { break; }
                INY
            }
            TYA
            SEC
            SBC Basic.tp
            STA Basic.sLen
            INY
            STY Basic.tp
            return;
        }
        Vars.Find();
        LDA [Basic.vp]                      // the current length, then the characters
        STA Basic.sLen
        CLC
        LDA Basic.vpL
        ADC #1
        STA Basic.sPtrL
        LDA Basic.vpH
        ADC #0
        STA Basic.sPtrH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.SubOpen
        if (NZ) { return; }
        INC Basic.tp
        LDA Basic.sPtrL                     // keep the string while i and j are found
        PHA
        LDA Basic.sPtrH
        PHA
        LDA Basic.sLen
        PHA
        Eval.Expression();
        index();                            // i
        PHA
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INC Basic.tp
            Eval.Expression();
            index();                        // j
            STA Basic.temp2
            INC Basic.tp                    // ')'
            PLA
            STA Basic.temp                  // i
            PLA
            STA Basic.sLen
            CMP Basic.temp2                 // j <= the length
            if (NC) { ErrorString(); }
            LDA Basic.temp2                 // i <= j
            CMP Basic.temp
            if (NC) { ErrorString(); }
        }
        else
        {
            INC Basic.tp                    // ')'
            PLA
            STA Basic.temp                  // i
            PLA
            STA Basic.sLen
            STA Basic.temp2                 // j = the length
            DEC Basic.temp                  // i <= the length + 1
            CMP Basic.temp
            if (NC) { ErrorString(); }
            INC Basic.temp
        }
        PLA
        STA Basic.sPtrH
        PLA
        STA Basic.sPtrL
        LDA Basic.temp2                     // the length: j - i + 1
        SEC
        SBC Basic.temp
        INC A
        STA Basic.sLen
        LDA Basic.temp                      // the start: + i - 1
        DEC A
        CLC
        ADC Basic.sPtrL
        STA Basic.sPtrL
        if (C) { INC Basic.sPtrH }
    }

    // A string index in Basic.opA: 1 to 255. 0 is *** STRING ERR; below 0 or over 255,
    // *** >255 ERR. Output: A = the index
    index()
    {
        LDA Basic.opAH
        if (NZ) { Error255(); }
        LDA Basic.opAL
        if (Z) { ErrorString(); }
    }

    // name$ = string, name$(i) = string: the copy starts at character i (1 without one) and
    // the string ends where the copy ends (A$(1) = "J" leaves A$ as J). i may be at most the
    // length + 1; past the room DIM gave is *** STR OVFL ERR.
    Assign()
    {
        target();
        INC Basic.tp                        // '='
        PHA                                 // the start
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.varSizeL
        PHA
        Operand();
        PLA
        STA Basic.varSizeL
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        PLA
        copy();
    }

    // INPUT name$: a line of its own, with no '?'.
    Input()
    {
        target();
        PHA
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.varSizeL
        PHA
        Console.ReadLine();
        Interp.AfterRead();
        LDA Basic.inBufL
        STA Basic.sPtrL
        LDA Basic.inBufH
        STA Basic.sPtrH
        LDA Basic.inLen
        STA Basic.sLen
        PLA
        STA Basic.varSizeL
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        PLA
        copy();
    }

    // The string variable to assign to, and where in it.
    // Output: Basic.vp, Basic.varSize; A = the start (1, or i)
    target()
    {
        Vars.Find();
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.SubOpen
        if (NZ)
        {
            LDA #1
            return;
        }
        INC Basic.tp
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.varSizeL
        PHA
        Eval.Expression();
        INC Basic.tp                        // ')'
        PLA
        STA Basic.varSizeL
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        index();
        DEC A                               // i - 1 <= the length
        CMP [Basic.vp]
        if (Z) { INC A return; }
        if (NC) { INC A return; }
        ErrorString();
    }

    // Copies the operand into the string at Basic.vp from character A, folding to upper case.
    copy()
    {
        STA Basic.temp                      // the start
        DEC A                               // the new length: start - 1 + sLen
        CLC
        ADC Basic.sLen
        if (C) { strOvfl(); }
        STA Basic.temp2
        LDA Basic.varSizeL                  // the room: size - 1
        DEC A
        CMP Basic.temp2
        if (NC) { strOvfl(); }
        CLC                                 // dst = vp + start
        LDA Basic.vpL
        ADC Basic.temp
        STA Basic.dstL
        LDA Basic.vpH
        ADC #0
        STA Basic.dstH
        LDY #0
        loop
        {
            CPY Basic.sLen
            if (Z) { break; }
            LDA [Basic.sPtr], Y
            AND #0x7F
            Console.ToUpper();
            STA [Basic.dst], Y
            INY
        }
        LDA Basic.temp2
        STA [Basic.vp]
    }

    // string = string, string # string, string <> string: 1 or 0, in Basic.opA.
    Compare()
    {
        Operand();
        LDA Basic.sPtrL
        PHA
        LDA Basic.sPtrH
        PHA
        LDA Basic.sLen
        PHA
        LDY Basic.tp
        LDA [Basic.lp], Y
        INC Basic.tp
        PHA
        Operand();
        PLA
        STA Basic.temp                      // the comparison
        PLA
        STA Basic.temp2                     // the first's length
        PLA
        STA Basic.dstH
        PLA
        STA Basic.dstL
        STZ Basic.opAH
        STZ Basic.opAL                      // 0: not equal
        LDA Basic.temp2
        CMP Basic.sLen
        if (Z)
        {
            LDY #0
            loop
            {
                CPY Basic.sLen
                if (Z)
                {
                    INC Basic.opAL          // equal
                    break;
                }
                LDA [Basic.dst], Y
                EOR [Basic.sPtr], Y
                AND #0x7F
                if (NZ) { break; }
                INY
            }
        }
        LDA Basic.temp
        CMP # Basic.Token.StrEq
        if (Z) { return; }
        LDA Basic.opAL                      // # and <>: the other way round
        EOR #1
        STA Basic.opAL
    }

    // LEN( string ): its length, in Basic.opA.
    Length()
    {
        Operand();
        INC Basic.tp                        // ')'
        LDA Basic.sLen
        STA Basic.opAL
        STZ Basic.opAH
    }

    // ASC( string ): its first character's code (0 for an empty string), in Basic.opA.
    Code()
    {
        Operand();
        INC Basic.tp                        // ')'
        STZ Basic.opAH
        STZ Basic.opAL
        LDA Basic.sLen
        if (Z) { return; }
        LDA [Basic.sPtr]
        AND #0x7F
        STA Basic.opAL
    }

    // PRINT's string item.
    Print()
    {
        Operand();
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
    }

    Error255()
    {
        LDA #(Basic.msg255 % 256)
        LDY #(Basic.msg255 / 256)
        Console.Error();
    }

    ErrorString()
    {
        LDA #(Basic.msgString % 256)
        LDY #(Basic.msgString / 256)
        Console.Error();
    }

    strOvfl()
    {
        LDA #(Basic.msgStrOvfl % 256)
        LDY #(Basic.msgStrOvfl / 256)
        Console.Error();
    }
}

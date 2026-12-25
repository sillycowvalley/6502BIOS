unit Vars
{
    // The variables. The tokenizer gives each name a number, 0x80 to 0xFF, and a line holds that
    // number, so finding a variable is one indexed load. A, A( and A$ are three names.
    //   a number: its value, in Basic.ValuesL and ValuesH
    //   an array: where DIM put it: [size, 2 bytes][elements 1 to size, 2 bytes each]
    //   a string: where DIM put it: [room, 2 bytes][characters, with bit 7 set]; its length is
    //             in Basic.Lengths
    // An array or a string not DIMmed is 0. Arrays and strings lie from LOMEM up to VAREND, each
    // at an even address.

    // CLR, RUN: every variable is 0 or not DIMmed, no DSP, no loops or GOSUBs, and RND starts
    // again.
    Clear()
    {
        LDX #0x80
        loop
        {
            STZ Basic.ValuesL, X
            STZ Basic.ValuesH, X
            STZ Basic.Watched, X            // and Lengths
            INX
            if (Z) { break; }
        }
        STX Basic.rndL
        STX Basic.rndH
        STX Basic.lastDim
        STX Basic.forSp
        LDA # Basic.maxFors
        STA Basic.gosubSp
        LDA Basic.lomemL
        STA Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
    }

    // Finds the name of a variable. Input: X = its number
    // Output: A = its first character, for Console.Rest
    SeekName()
    {
        TXA
        AND #0x7F
        TAX
        INX
        Tokens.FirstName();
        Console.Seek();
    }

    // Basic.vp = where DIM put the array or string X. Output: Z set if it did not. Preserves: X
    Locate()
    {
        LDA Basic.ValuesL, X
        STA Basic.vpL
        LDA Basic.ValuesH, X
        STA Basic.vpH
    }

    // DIM name(n) or name$(n), and more after ',': makes each, all 0. One that is there already
    // is *** DIM ERR, unless it is the last one made: that one is made larger or smaller where it
    // is (what still fits is kept, the rest is 0). Each takes 2 n + 2 bytes.
    Dim()
    {
        loop
        {
            item();
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { return; }
            INY
        }
    }

    item()
    {
        LDA [Basic.lp], Y                   // Arr or Str: Str is even
        LSR A
        PHP
        INY
        LDA [Basic.lp], Y                   // the variable
        PHA
        INY
        if (NC) { INY }                     // a string's '('
        Eval.Expression();
        CPX # Basic.Token.RParen
        if (NZ) { Console.SyntaxError(); return; }  // A$(i,j)
        INY
        STY Basic.tp
        PLX
        PLP
        if (NC) { Strings.Check(); }        // 1 to 255 characters
        LDA Basic.opAH
        if (MI) { Console.RangeError(); return; }
        ORA Basic.opAL
        if (Z) { Console.RangeError(); return; }
        LDA Basic.varEndL                   // where: a new one at VAREND
        STA Basic.vpL
        LDA Basic.varEndH
        STA Basic.vpH
        LDA Basic.ValuesH, X
        if (NZ)                             // there already: it must be the last
        {
            CPX Basic.lastDim
            if (NZ)
            {
                LDX # Basic.Message.Dim
                Console.Error();
                return;
            }
            Locate();
        }
        LDA Basic.opAL                      // its end: + 2 n + 1, + 1
        SEC
        ROL A
        STA Basic.distL
        LDA Basic.opAH
        ROL A
        STA Basic.distH
        SEC
        LDA Basic.vpL
        ADC Basic.distL
        STA Basic.distL
        LDA Basic.vpH
        ADC Basic.distH
        STA Basic.distH
        if (C) { Console.MemFullError(); return; }
        LDA Basic.ppL
        CMP Basic.distL
        LDA Basic.ppH
        SBC Basic.distH
        if (NC) { Console.MemFullError(); return; }
        STX Basic.lastDim
        LDA Basic.vpL
        STA Basic.ValuesL, X
        LDA Basic.vpH
        STA Basic.ValuesH, X
        loop                                // what is new is 0
        {
            LDA Basic.varEndL
            CMP Basic.distL
            LDA Basic.varEndH
            SBC Basic.distH
            if (C) { break; }
            LDA #0
            STA [Basic.varEnd]
            INC Basic.varEndL
            if (Z) { INC Basic.varEndH }
        }
        LDA Basic.distL
        STA Basic.varEndL
        LDA Basic.distH
        STA Basic.varEndH
        LDY #1
        LDA Basic.opAH
        STA [Basic.vp], Y
        LDA Basic.opAL
        STA [Basic.vp]
        LDY Basic.tp
        CMP Basic.Lengths, X                // a string keeps what fits
        if (C) { return; }
        STA Basic.Lengths, X
    }
}

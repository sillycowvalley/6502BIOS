unit Vars
{
    // The variables. The tokenizer gives each name a number, 0x80 to 0xFF, and a line holds that
    // number, so finding a variable is one indexed load. A, A( and A$ are three names.
    //   a number: its value, in Basic.ValuesL and ValuesH
    //   an array: where DIM put it: [size, 2 bytes][elements 1 to size, 2 bytes each]
    //   a string: where DIM put it: [room][length][characters, with bit 7 set]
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
            STZ Basic.Watched, X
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
        TXA                                 // the newest is first: its place is names - number
        AND #0x7F
        EOR #0xFF
        SEC
        ADC Basic.names
        PHA
        LDX Basic.npL
        LDA Basic.npH
        Tokens.At();
        PLX
        Console.Seek();
    }

    // DIM name(n) or name$(n), and more after ',': makes each, all 0. One that is there already
    // is *** DIM ERR, unless it is the last one made: that one is made larger or smaller where it
    // is (what still fits is kept, the rest is 0).
    Dim()
    {
        loop
        {
            item();
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { break; }
            INY
        }
    }

    // One of them. Arr is odd and Str is even, so bit 0 of the kind is the carry all through.
    item()
    {
        LDA [Basic.lp], Y                   // Arr or Str
        LSR A
        PHP
        INY
        LDA [Basic.lp], Y                   // the variable
        PHA
        INY
        if (NC) { INY }                     // a string's '('
        Eval.Expression();
        CPX # Basic.Token.RParen
        if (NZ) { Console.SyntaxError(); }  // A$(i,j)
        INY
        STY Basic.tp
        PLX
        PLP
        PHP
        if (NC)                             // the bytes less 1. A string: n + 2, made even
        {
            Strings.Check();
            CLC
            ADC #2
            ORA #1
            STA Basic.distL
            LDA #0
            ROL A
        }
        else                                // an array: 2 n + 2
        {
            LDA Basic.opAH
            if (MI) { Console.RangeError(); }
            ORA Basic.opAL
            if (Z) { Console.RangeError(); }
            LDA Basic.opAL
            ROL A
            STA Basic.distL
            LDA Basic.opAH
            ROL A
        }
        STA Basic.distH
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
            }
            STA Basic.vpH
            LDA Basic.ValuesL, X
            STA Basic.vpL
        }
        SEC                                 // its end
        LDA Basic.vpL
        ADC Basic.distL
        STA Basic.distL
        LDA Basic.vpH
        ADC Basic.distH
        STA Basic.distH
        if (C) { Console.MemFullError(); }
        LDA Basic.npL
        CMP Basic.distL
        LDA Basic.npH
        SBC Basic.distH
        if (NC) { Console.MemFullError(); }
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
        LDA Basic.opAL                      // the size, or the room and the length it has
        STA [Basic.vp]
        LDY #1
        PLP
        if (NC)
        {
            CMP [Basic.vp], Y
            if (C) { LDA [Basic.vp], Y }
        }
        else
        {
            LDA Basic.opAH
        }
        STA [Basic.vp], Y
        LDY Basic.tp
    }
}

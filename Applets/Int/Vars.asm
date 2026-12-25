unit Vars
{
    // The variables. The tokenizer gives each name a number, 0xFE and down, and a line holds that
    // number, so a variable's value is at twice it in the last page before HIMEM: nothing is looked
    // for when the program runs. A, A( and A$ are three names. The values grow down from HIMEM as
    // names are met, and the names lie before them, after the program's last record: a byte that
    // is not 0 if DSP reports it, then the characters, the last with bit 7 set.
    //   a number: its value
    //   an array: the address, always even, of its size; after it, elements 0 to size, 2 bytes each
    //   a string: the address, always even, of the room DIM gave it, a byte; after it, its length, a byte,
    //             and the characters, with bit 7 set
    // An array or a string not DIMmed is 0, and that itself is a string of length 0 with no room. Arrays and strings lie from LOMEM up to VAREND.

    // CLR, RUN: every variable is 0 or not DIMmed, no DSP, no loops or GOSUBs, and RND starts
    // again. Preserves: Y
    Clear()
    {
        PHY
        LDX Basic.names                     // twice the last name's number: 0 for the 127th
        INX
        TXA
        ASL A
        TAY
        LDA #0
        loop
        {
            STA [Basic.values], Y
            INY
            if (Z) { break; }
        }
        STZ Basic.watching
        STY Basic.lastDim
        LDX Basic.names
        loop
        {
            INX
            INX                             // 0 past 0xFE, the first name
            if (Z) { break; }
            DEX
            PHX
            SeekName();
            LDA #0
            STA [Basic.kw]
            PLX
        }
        STX Basic.rndH
        STX Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
        PLY
        Flow.Forget();
    }

    // Finds the name of a variable. Input: X = its number
    // Output: Basic.kw at the byte before it, which is not 0 if DSP reports it, and A = that byte. Munts: Y
    SeekName()
    {
        TXA
        EOR #0xFF
        TAX
        Tokens.FirstName();
        Console.Skip();
        Tokens.Next();
    }

    // Basic.vp = the value at Basic.lp, Y: a variable or an element of an array.
    // Output: Basic.tp = Y past it. Munts: Y
    // *** RANGE ERR for an array not DIMmed, or an index outside 0 to its size.
    Where() fast
    {
        LDA [Basic.lp], Y
        if (MI)
        {
            INY
            STY Basic.tp
            ASL A
            STA Basic.vpL
            LDA Basic.valuesH
            STA Basic.vpH
            return;
        }
        INY
        Element();
    }

    // Where, for an element, from past its Arr
    Element() fast
    {
        LDA [Basic.lp], Y
        INY
        PHA
        Eval.Expression();
        INY                                 // ')'
        STY Basic.tp
        PLA
        ASL A
        TAY
        LDA [Basic.values], Y
        STA Basic.vpL
        INY
        LDA [Basic.values], Y
        if (Z) { Console.RangeError(); return; }
        STA Basic.vpH
        LDY #0                              // size >= index
        LDA [Basic.vp], Y
        CMP Basic.opAL
        INY
        LDA [Basic.vp], Y
        SBC Basic.opAH
        if (NC) { Console.RangeError(); return; }
        LDA Basic.opAL                      // + 2 index + 2: ROL and SEC add 1 each
        ROL A
        ROL Basic.opAH
        SEC
        ADC Basic.vpL
        STA Basic.vpL
        LDA Basic.vpH
        ADC Basic.opAH
        STA Basic.vpH
    }

    // Basic.vp = the length of string A: in the block DIM made for it, or its value, 0, if there is none.
    // Preserves: Y
    Block()
    {
        STY Basic.tp
        ASL A
        TAY
        LDA [Basic.values], Y
        TAX
        INY
        LDA [Basic.values], Y
        if (Z)
        {
            DEY
            TYA
            TAX
            LDA Basic.valuesH
        }
        INX
        STX Basic.vpL
        STA Basic.vpH
        LDY Basic.tp
    }

    // DIM name(n) or name$(n), and more after ',': makes each, all 0. One that is there already
    // is *** DIM ERR, unless it is the last one made: that one is made again where it is. An array takes
    // 2 n + 4 bytes, a string n + 2 (or n + 3: an even number). *** MEM FULL ERR if they are not there.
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
        INY
        LDA [Basic.lp], Y                   // the variable
        PHA
        PHP
        INY
        if (NC) { INY }                     // a string's '('
        Eval.Expression();
        LDA [Basic.lp], Y
        CMP # Basic.Token.RParen
        if (NZ) { JMP Console.SyntaxError } // A$(i,j)
        INY
        STY Basic.tp
        LDX Basic.opAL                      // its size, or its room and its length, 0
        LDA Basic.opAH
        STX Basic.restL
        STA Basic.restH
        PLP
        if (NC)                             // how many times two bytes: a string's
        {
            Strings.Check();                // 1 to 255 characters
            LSR A
            ADC #1
        }
        else                                // and an array's
        {
            LDA Basic.opAH
            if (MI) { JMP Console.RangeError }
            TXA
            ADC #1                          // (C is set)
            if (C) { INC Basic.opAH }
        }
        STA Basic.opAL
        PLA                                 // its place in Values
        SEC
        ROL A
        TAY
        LDA [Basic.values], Y
        if (NZ)                             // there already: it must be the last
        {
            CPY Basic.lastDim
            if (NZ)
            {
                LDX # Basic.Message.Dim
                JMP Console.Error
            }
            STA Basic.varEndH
            LDA #0                          // (if there is no room, it is gone)
            STA [Basic.values], Y
            DEY
            LDA [Basic.values], Y
            STA Basic.varEndL
            INY
        }
        SEC                                 // (PP - VAREND) / 2 >= opA
        LDA Basic.ppL
        SBC Basic.varEndL
        TAX
        LDA Basic.ppH
        SBC Basic.varEndH
        LSR A
        STA Basic.temp
        TXA
        ROR A
        CMP Basic.opAL
        LDA Basic.temp
        SBC Basic.opAH
        if (NC) { JMP Console.MemFullError }
        STY Basic.lastDim
        LDA Basic.varEndH
        STA [Basic.values], Y
        DEY
        LDA Basic.varEndL
        STA [Basic.values], Y
        LDX Basic.restH
        LDA Basic.restL
        loop                                // its first two bytes, then 0
        {
            STA [Basic.varEnd]
            INC Basic.varEndL
            TXA
            STA [Basic.varEnd]
            INC Basic.varEndL
            if (Z) { INC Basic.varEndH }
            LDA Basic.opAL
            if (Z) { DEC Basic.opAH }
            DEC Basic.opAL
            LDA #0
            TAX
            LDA Basic.opAL
            ORA Basic.opAH
            if (Z) { break; }
            TXA
        }
        LDY Basic.tp
    }
}

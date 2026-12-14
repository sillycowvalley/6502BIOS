unit Vars
{
    // The variables, as Integer BASIC kept them: records laid end to end from LOMEM up to
    // VAREND, found by walking. A record is [name length][name][size low][size high][value];
    // the name's bytes have bit 7 set, as in a line record, and a number's size is 2.
    // A variable is made on its first mention, worth 0 (*** MEM FULL ERR if there is no room).

    // Finds the variable whose name is at Basic.lp, Basic.tp, making it if it is not there.
    // Output: Basic.vp = its value; Basic.tp past the name
    Find()
    {
        CLC                                 // namePtr = lp + tp - 1: the name from offset 1
        LDA Basic.lpL
        ADC Basic.tp
        STA Basic.namePtrL
        LDA Basic.lpH
        ADC #0
        STA Basic.namePtrH
        LDA Basic.namePtrL
        if (Z) { DEC Basic.namePtrH }
        DEC Basic.namePtrL
        LDY #1
        loop                                // its length
        {
            LDA [Basic.namePtr], Y
            if (PL) { break; }
            INY
        }
        DEY
        STY Basic.nameLen
        TYA
        CLC
        ADC Basic.tp
        STA Basic.tp

        LDA Basic.lomemL
        STA Basic.recL
        LDA Basic.lomemH
        STA Basic.recH
        loop
        {
            LDA Basic.recL
            CMP Basic.varEndL
            if (Z)
            {
                LDA Basic.recH
                CMP Basic.varEndH
                if (Z)
                {
                    make();
                    return;
                }
            }
            LDA [Basic.rec]
            CMP Basic.nameLen
            if (Z)
            {
                TAY
                loop                        // compare from the last character back
                {
                    LDA [Basic.rec], Y
                    CMP [Basic.namePtr], Y
                    if (NZ) { break; }
                    DEY
                    if (Z) { break; }
                }
                CPY #0
                if (Z)                      // found: the value is after the size
                {
                    LDA Basic.nameLen
                    SEC                     // + 1 + 2
                    ADC #2
                    ADC Basic.recL
                    STA Basic.vpL
                    LDA Basic.recH
                    ADC #0
                    STA Basic.vpH
                    return;
                }
            }
            next();
        }
    }

    // Moves Basic.rec to the next record: 1 + name + 2 + size bytes on.
    next()
    {
        LDA [Basic.rec]
        TAY
        INY                                 // the size
        LDA [Basic.rec], Y
        STA Basic.countL
        INY
        LDA [Basic.rec], Y
        STA Basic.countH
        INY                                 // Y = 1 + name + 2
        TYA
        CLC
        ADC Basic.recL
        STA Basic.recL
        if (C) { INC Basic.recH }
        CLC
        LDA Basic.recL
        ADC Basic.countL
        STA Basic.recL
        LDA Basic.recH
        ADC Basic.countH
        STA Basic.recH
    }

    // Makes a number variable at VAREND (Basic.rec) for the name at Basic.namePtr.
    make()
    {
        LDA Basic.nameLen                   // the new end: + 1 + name + 2 + 2
        CLC
        ADC #5
        ADC Basic.varEndL
        STA Basic.countL
        LDA Basic.varEndH
        ADC #0
        STA Basic.countH
        LDA Basic.ppL                       // it must not pass PP
        CMP Basic.countL
        LDA Basic.ppH
        SBC Basic.countH
        if (NC) { Console.MemFullError(); }

        LDA Basic.nameLen
        STA [Basic.rec]
        TAY
        loop
        {
            LDA [Basic.namePtr], Y
            STA [Basic.rec], Y
            DEY
            if (Z) { break; }
        }
        LDY Basic.nameLen
        INY
        LDA #2                              // the size
        STA [Basic.rec], Y
        INY
        LDA #0
        STA [Basic.rec], Y
        INY
        STA [Basic.rec], Y                  // the value, 0
        INY
        STA [Basic.rec], Y
        DEY
        TYA                                 // vp = rec + 1 + name + 2
        CLC
        ADC Basic.recL
        STA Basic.vpL
        LDA Basic.recH
        ADC #0
        STA Basic.vpH
        LDA Basic.countL
        STA Basic.varEndL
        LDA Basic.countH
        STA Basic.varEndH
    }

    // CLR, RUN: forgets every variable, and RND starts its numbers again.
    Clear()
    {
        LDA Basic.lomemL
        STA Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
        STZ Basic.rndXL
        STZ Basic.rndXH
        Flow.ClearStacks();
    }
}

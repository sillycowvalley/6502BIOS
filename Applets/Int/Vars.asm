unit Vars
{
    // The variables, as Integer BASIC kept them: records laid end to end from LOMEM up to
    // VAREND, found by walking. A record is [name length][name][link low][link high][data],
    // the link being the next record's address (Woz's records were linked too), so a step is
    // one load; the data's size is the link less the data's address. The name's bytes have
    // bit 7 set, as in a line record. Three kinds, told apart by the name's last character:
    //   A      a number: 2 bytes
    //   A(     an array, made by DIM A(n): 2n bytes, elements 1 to n
    //   A$     a string: [current length][room for n characters], made by DIM A$(n)
    // A number or a string is made on its first mention (a string with no room: assigning to
    // it is *** STR OVFL ERR); an array only by DIM (else *** RANGE ERR).

    // Finds the variable whose name is at Basic.lp, Basic.tp, making it if it is not there.
    // Output: Basic.vp = its data, Basic.varSize, Basic.rec; Basic.tp past the name
    Find()
    {
        Scan();
        FindScanned();
    }

    // Find, for a name Scan has read.
    FindScanned()
    {
        search();
        if (C) { return; }
        LDA Basic.nameLen                   // an array is never made here
        TAY
        LDA [Basic.namePtr], Y
        CMP #('(' | 0x80)
        if (Z) { RangeError(); }
        CMP #('$' | 0x80)
        if (Z)
        {
            LDA #1                          // a string with no room: its length byte
            STA Basic.varSizeL
        }
        else
        {
            LDA #2
            STA Basic.varSizeL
        }
        STZ Basic.varSizeH
        make();
    }

    // The kind of the variable named at Basic.lp, Basic.tp: the name's last byte.
    // Output: A = '$' | 0x80 (a string), '(' | 0x80 (an array element), else a number
    Kind()
    {
        LDY Basic.tp
        loop                                // to a token, or a '(' or '$' (A(I))
        {
            LDA [Basic.lp], Y
            if (PL) { break; }
            INY
            CMP #('(' | 0x80)
            if (Z) { break; }
            CMP #('$' | 0x80)
            if (Z) { break; }
        }
        DEY
        LDA [Basic.lp], Y
    }

    // As Find, but nothing is made.
    // Output: C set if found (Basic.vp, Basic.varSize, Basic.rec); C clear: Basic.rec = VAREND
    Lookup()
    {
        Scan();
        search();
    }

    // Reads the name at Basic.lp, Basic.tp: Basic.namePtr, Basic.nameLen, Basic.tp past it.
    // Output: A = its last byte: '$' | 0x80 (a string), '(' | 0x80 (an array), else a number
    Scan()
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
        STZ Basic.cacheHit
        LDA Basic.flags                     // a program line's name: in the cache?
        AND # Basic.Flags.Running
        if (NZ)
        {
            LDA Basic.namePtrL
            AND #63
            TAX
            LDA Basic.cacheKeyL, X
            CMP Basic.namePtrL
            if (Z)
            {
                LDA Basic.cacheKeyH, X
                CMP Basic.namePtrH
                if (Z)
                {
                    INC Basic.cacheHit
                    LDA Basic.cacheVpL, X
                    STA Basic.vpL
                    LDA Basic.cacheVpH, X
                    STA Basic.vpH
                    LDA Basic.cacheSizeL, X
                    STA Basic.varSizeL
                    LDA Basic.cacheSizeH, X
                    STA Basic.varSizeH
                    LDA Basic.cacheLen, X
                    STA Basic.nameLen
                    CLC
                    ADC Basic.tp
                    STA Basic.tp
                    LDA Basic.cacheKind, X
                    return;
                }
            }
        }
        LDY #1
        loop                                // its length: to a token, or a '(' or '$' (A(I))
        {
            LDA [Basic.namePtr], Y
            if (PL) { break; }
            INY
            CMP #('(' | 0x80)
            if (Z) { break; }
            CMP #('$' | 0x80)
            if (Z) { break; }
        }
        DEY
        STY Basic.nameLen
        TYA
        CLC
        ADC Basic.tp
        STA Basic.tp
        LDA [Basic.namePtr], Y
    }

    // Walks the records for the name Scan read.
    // Output: as Lookup
    search()
    {
        LDA Basic.cacheHit
        if (NZ) { SEC return; }             // Scan found it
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
                if (Z) { CLC return; }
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
                if (Z)
                {
                    found();
                    remember();
                    SEC
                    return;
                }
            }
            next();
        }
    }

    // Puts what Scan and search found in the cache, if the name is in a program line.
    remember()
    {
        LDA Basic.flags
        AND # Basic.Flags.Running
        if (Z) { return; }
        LDA Basic.namePtrL
        AND #63
        TAX
        LDA Basic.namePtrL
        STA Basic.cacheKeyL, X
        LDA Basic.namePtrH
        STA Basic.cacheKeyH, X
        LDA Basic.vpL
        STA Basic.cacheVpL, X
        LDA Basic.vpH
        STA Basic.cacheVpH, X
        LDA Basic.varSizeL
        STA Basic.cacheSizeL, X
        LDA Basic.varSizeH
        STA Basic.cacheSizeH, X
        LDY Basic.nameLen
        TYA
        STA Basic.cacheLen, X
        LDA [Basic.namePtr], Y
        STA Basic.cacheKind, X
    }

    // Empties the variable cache: the program or the variables changed.
    ForgetCache()
    {
        LDX #63
        loop
        {
            STZ Basic.cacheKeyH, X
            DEX
            if (MI) { break; }
        }
    }

    // The record at Basic.rec: its data and size.
    found()
    {
        LDA Basic.nameLen                   // data = rec + 1 + name + 2
        CLC
        ADC #3
        ADC Basic.recL
        STA Basic.vpL
        LDA Basic.recH
        ADC #0
        STA Basic.vpH
        LDY Basic.nameLen                   // size = link - data
        INY
        LDA [Basic.rec], Y
        SEC
        SBC Basic.vpL
        STA Basic.varSizeL
        INY
        LDA [Basic.rec], Y
        SBC Basic.vpH
        STA Basic.varSizeH
    }

    // Moves Basic.rec to the next record: its link.
    next()
    {
        LDA [Basic.rec]
        TAY
        INY
        LDA [Basic.rec], Y
        TAX
        INY
        LDA [Basic.rec], Y
        STA Basic.recH
        STX Basic.recL
    }

    // Makes a record at VAREND (Basic.rec) for the name at Basic.namePtr, with
    // Basic.varSize bytes of data, all 0. *** MEM FULL ERR if it would reach the program.
    make()
    {
        LDA Basic.nameLen                   // the data: rec + 1 + name + 2
        CLC
        ADC #3
        ADC Basic.recL
        STA Basic.vpL
        LDA Basic.recH
        ADC #0
        STA Basic.vpH
        dataEnd();                          // its end in count, checked against PP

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
        LDY Basic.nameLen                   // the link: the end
        INY
        LDA Basic.countL
        STA [Basic.rec], Y
        INY
        LDA Basic.countH
        STA [Basic.rec], Y
        LDA Basic.vpL                       // zero the data
        STA Basic.dstL
        LDA Basic.vpH
        STA Basic.dstH
        zero();
        LDA Basic.countL
        STA Basic.varEndL
        LDA Basic.countH
        STA Basic.varEndH
        remember();
    }

    // count = vp + varSize: *** MEM FULL ERR if that passes PP (or 64K).
    dataEnd()
    {
        CLC
        LDA Basic.vpL
        ADC Basic.varSizeL
        STA Basic.countL
        LDA Basic.vpH
        ADC Basic.varSizeH
        STA Basic.countH
        if (C) { Console.MemFullError(); }
        LDA Basic.ppL
        CMP Basic.countL
        LDA Basic.ppH
        SBC Basic.countH
        if (NC) { Console.MemFullError(); }
    }

    // Zeroes from Basic.dst up to Basic.count (nothing if count is not above dst).
    zero()
    {
        loop
        {
            LDA Basic.dstL                  // while dst < count
            CMP Basic.countL
            LDA Basic.dstH
            SBC Basic.countH
            if (C) { break; }
            LDA #0
            STA [Basic.dst]
            INC Basic.dstL
            if (Z) { INC Basic.dstH }
        }
    }

    // The element of the array named at Basic.lp, Basic.tp: name( expression ).
    // Output: Basic.vp = its address. *** RANGE ERR for an array not DIMmed, or an index
    // outside 1 to its size.
    Element()
    {
        Lookup();
        if (NC) { RangeError(); }
        LDA Basic.vpL                       // the data and its size, while the index is found
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.varSizeL
        PHA
        LDA Basic.varSizeH
        PHA
        Eval.Expression();
        INC Basic.tp                        // ')'
        PLA
        STA Basic.varSizeH
        PLA
        STA Basic.varSizeL
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        LDA Basic.opAH                      // 1 or more
        if (MI) { RangeError(); }
        ORA Basic.opAL
        if (Z) { RangeError(); }
        LDA Basic.opAL                      // offset = 2 (i - 1)
        SEC
        SBC #1
        STA Basic.opAL
        LDA Basic.opAH
        SBC #0
        STA Basic.opAH
        ASL Basic.opAL
        ROL Basic.opAH
        LDA Basic.opAL                      // under the size
        CMP Basic.varSizeL
        LDA Basic.opAH
        SBC Basic.varSizeH
        if (C) { RangeError(); }
        CLC
        LDA Basic.vpL
        ADC Basic.opAL
        STA Basic.vpL
        LDA Basic.vpH
        ADC Basic.opAH
        STA Basic.vpH
    }

    // DIM name(n) or name$(n), at Basic.lp, Basic.tp. A name that is there already is
    // *** DIM ERR, unless it is the last variable made: that one is made larger or smaller
    // where it is (what still fits is kept, the rest is 0).
    Dim()
    {
        ForgetCache();                      // a size may change
        Lookup();
        PHP
        LDA Basic.nameLen
        TAY
        LDA [Basic.namePtr], Y
        PHA                                 // the kind
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.SubOpen
        if (Z) { INC Basic.tp }             // name$( : the '(' is a token
        LDA Basic.recL                      // the record, while n is found
        PHA
        LDA Basic.recH
        PHA
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        LDA Basic.namePtrL
        PHA
        LDA Basic.namePtrH
        PHA
        LDA Basic.nameLen
        PHA
        LDA Basic.varSizeL
        PHA
        LDA Basic.varSizeH
        PHA
        Eval.Expression();
        INC Basic.tp                        // ')'
        PLA
        STA Basic.varSizeH
        PLA
        STA Basic.varSizeL
        PLA
        STA Basic.nameLen
        PLA
        STA Basic.namePtrH
        PLA
        STA Basic.namePtrL
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        PLA
        STA Basic.recH
        PLA
        STA Basic.recL
        PLA
        CMP #('$' | 0x80)
        if (Z)
        {
            LDA Basic.opAH                  // a string: 1 to 255 characters
            if (NZ) { Strings.Error255(); }
            LDA Basic.opAL
            if (Z) { Strings.ErrorString(); }
            CLC
            ADC #1
            STA Basic.varSizeL
            LDA #0
            ADC #0
            STA Basic.varSizeH
        }
        else
        {
            LDA Basic.opAH                  // an array: 1 to 32767 elements, 2 bytes each
            if (MI) { RangeError(); }
            ORA Basic.opAL
            if (Z) { RangeError(); }
            LDA Basic.opAL
            ASL A
            STA Basic.varSizeL
            LDA Basic.opAH
            ROL A
            STA Basic.varSizeH
        }
        PLP
        if (NC)                             // new
        {
            make();
            return;
        }
        next();                             // there: only the last may change
        LDA Basic.recL
        CMP Basic.varEndL
        if (NZ) { dimError(); }
        LDA Basic.recH
        CMP Basic.varEndH
        if (NZ) { dimError(); }
        LDA Basic.vpL                       // rec back to the record: vp - 3 - name
        SEC
        SBC #3
        STA Basic.recL
        LDA Basic.vpH
        SBC #0
        STA Basic.recH
        LDA Basic.recL
        SEC
        SBC Basic.nameLen
        STA Basic.recL
        if (NC) { DEC Basic.recH }
        dataEnd();                          // the new end, in count
        LDY Basic.nameLen                   // the new link
        INY
        LDA Basic.countL
        STA [Basic.rec], Y
        INY
        LDA Basic.countH
        STA [Basic.rec], Y
        LDA Basic.varEndL                   // zero what is new
        STA Basic.dstL
        LDA Basic.varEndH
        STA Basic.dstH
        zero();
        LDA Basic.countL
        STA Basic.varEndL
        LDA Basic.countH
        STA Basic.varEndH
        LDA Basic.nameLen                   // a string keeps what fits
        TAY
        LDA [Basic.rec], Y
        CMP #('$' | 0x80)
        if (Z)
        {
            LDA Basic.varSizeL
            DEC A                           // its room
            CMP [Basic.vp]
            if (NC) { STA [Basic.vp] }
        }
    }

    // CLR, RUN: forgets every variable (and the DSPs on them), and RND starts again.
    Clear()
    {
        LDA Basic.lomemL
        STA Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
        STZ Basic.rndXL
        STZ Basic.rndXH
        STZ Basic.dspAny
        ForgetCache();
        LDX #7
        loop
        {
            STZ Basic.dspValues, X
            DEX
            if (MI) { break; }
        }
        Flow.ClearStacks();
    }

    RangeError()
    {
        LDA #(Basic.msgRangeE % 256)
        LDY #(Basic.msgRangeE / 256)
        Console.Error();
    }

    dimError()
    {
        LDA #(Basic.msgDim % 256)
        LDY #(Basic.msgDim / 256)
        Console.Error();
    }
}

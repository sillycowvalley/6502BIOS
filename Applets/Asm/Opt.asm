unit Opt
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt, Exports;

    // asm's optimiser: the IDE's per-method rules (BoardOptimiser.cs, the same as
    // Optimiser.Optimise) on a list of the method's labels, branches, jumps, calls and returns.
    //
    // A method's first pass (Gen.size) records the list: 3 bytes an item (kind, opcode, label),
    // growing down from AZ.symTop (the arena's free middle; given back when the method is
    // written). Every other instruction is "other code": one Code item for a run of them (its
    // size in place of opcode and label), a Term item for RTS, RTI, STP and JMP written in the
    // source. An inline method's code is other code. Then the rules run on the list until
    // nothing changes (at most 50 rounds; the rules for jumps and calls only if it has some):
    //   unreachable branches, jumps, calls and returns after a jump, return or tail call go;
    //   labels nothing uses go; Bxx L1; JMP L2; L1: becomes B!xx L2; a jump or branch to a
    //   jump goes to its target; a jump to the next label goes; a jump to RTS becomes RTS;
    //   JSR f; RTS becomes JMP f.
    // Then the list lays the method out (layout: its size, its labels' addresses, which
    // branches are long), and the pass that writes it takes each branch, jump, call and
    // return's item in turn, in the same order, and makes what it says. A method with a raw
    // branch offset (Bxx +n), or noopt, is left as written; one whose inline code has labels is
    // sized by passes over its body (Gen.size).

    enum Item
    {
        End = 0, Code, Term, Label, UserLabel, Branch, Jump, Return, Call,
    }
    const byte Deleted = 0x80;
    const byte Tail    = 0x40;

    const uint base    = 0xDFF0;   // AZ.symTop before the list: its first item is 3 below (2)
    const uint last    = 0xDFF2;   // the last item's kind (Code items are joined)
    const uint raw     = 0xDFF3;   // not 0: a raw branch offset (not optimised)
    const uint changed = 0xDFF4;   // a rule changed something this round
    const uint hops    = 0xDFF5;
    const uint lab     = 0xDFF6;   // a label being followed
    const uint rounds  = 0xDFF7;
    const uint cur     = 0xDFF8;   // the item taken last (later passes) (2)
    const uint mode    = 0xDFFA;   // 0 as written, 1 recording, 2 taking
    const uint slow    = 0xDFFB;   // not 0: an inline method's code has labels (not laid out here)
    const uint codeAt0 = 0xDFFC;   // where the last item started (2)
    const uint serial  = 0xDFFE;   // a branch's number (layout)
    const uint kinds   = 0xDFFF;   // bit 0: the list has a jump, bit 1: a call

    // ---- recording and taking (Gen) ----

    // A method starts (AZ.method): the list starts here; recorded unless it is noopt.
    Start()
    {
        LDA AZ.symTopL
        STA base
        STA Source.bgMark                     // (big: Done gives back to here)
        LDA AZ.symTopH
        STA base+1
        STA Source.bgMark+1
        STZ last
        STZ raw
        STZ slow
        STZ kinds
        LDA #1
        STA mode
        LDY # Names.dState
        LDA [AZ.method], Y
        AND # Names.Flag.NoOpt
        if (NZ) { STZ mode }
    }

    // The method is written: the list's room is given back. Big: and the names made when its
    // body was read back (Source.BodyBack: between Source.bgMark and base), which it forgets.
    Done()
    {
#ifndef MKU
        LDA AZ.fMode
        CMP #3
        if (Z)
        {
            Source.BigPop();
            STZ Source.bgMethod+1             // (no method is in page 0)
        }
#endif
        LDA Source.bgMark                     // base, or below it the names a body read back made
        STA AZ.symTopL
        LDA Source.bgMark+1
        STA AZ.symTopH
        STZ mode
    }

    // A pass over the body starts: taking from the first item.
    Begin()
    {
        LDA base
        STA cur
        LDA base+1
        STA cur+1
    }

    // After the first pass: the rules run on the list and it is laid out (mode 2, C set:
    // AZ.pc = the method's size, AZ.brLong and the labels' addresses as the passes would leave
    // them). A method with a raw branch offset is as written (mode 0); one whose inline code has
    // labels is sized by passes over its body (C clear: mode 2, or 0 if nothing changed).
    Optimise()
    {
        LDA # Item.End
        Rec();
        LDA raw
        if (NZ) { STZ mode CLC return; }
        run();
        LDA #2
        STA mode
        LDA slow
        if (NZ) { CLC return; }
        layout();
        SEC
    }

    // A = a branch, jump, call or return's Item, X = its opcode, Y = its label. Out: C set
    // if it is taken from the list: A = the item's kind (N set: deleted; Tail), X = its
    // opcode, Y = its label.
    Node()
    {
        PHA
        LDA mode
        CMP #2
        if (Z)
        {
            LDA AZ.inlineD
            if (Z)
            {
                PLA
                loop
                {
                    SEC
                    LDA cur
                    SBC #3
                    STA cur
                    STA AZ.w12
                    LDA cur+1
                    SBC #0
                    STA cur+1
                    STA AZ.w12+1
                    LDA [AZ.w12]
                    AND #0x0F
                    CMP # Item.Branch
                    if (C) { break; }
                }
                LDY #1
                LDA [AZ.w12], Y
                TAX
                INY
                LDA [AZ.w12], Y
                TAY
                LDA [AZ.w12]                  // (C is set)
                return;
            }
        }
        PLA
        record();
        CLC
    }

    // A = kind, X = opcode, Y = label (X, Y kept): an item, if the list is being recorded
    // (in an inline method: other code)
    record()
    {
        PHA
        LDA mode
        CMP #1
        if (NZ) { PLA return; }
        LDA AZ.inlineD
        if (NZ)
        {
            PLA
            CMP # Item.Label                  // a label, branch or jump: not laid out here
            if (C) { STA slow }
            LDA # Item.Code
            PHA
        }
        PLA
        Rec();
    }

    // A = an implied instruction's opcode (kept): other code (RTS, RTI and STP end it).
    Implied()
    {
        CMP #0x60
        BEQ term
        CMP #0x40
        BEQ term
        CMP #0xDB
        if (NZ) { Code(); return; }
term:
        Term();
    }

    // A JMP written in the source (A kept): other code that ends.
    Term()
    {
        PHA
        LDA # Item.Term
        record();
        PLA
    }

    // Other code (A kept).
    Code()
    {
        LDX mode
        DEX
        if (NZ) { return; }                  // only while recording
        LDX last                             // more of it
        DEX
        if (Z) { return; }
        PHA
        LDA # Item.Code
        record();
        PLA
    }

    // A raw branch offset (Bxx +n) outside an inline method: the method is not optimised.
    Raw()
    {
        LDA AZ.inlineD
        if (Z)
        {
            LDA #1
            STA raw
        }
        LDA #0x80
        Code();
    }

    // A = a label (kept), X = Item.Label or Item.UserLabel: it is placed here.
    Place()
    {
        PHA
        TAY
        TXA
        record();
        PLA
    }

    // A = kind, X = opcode, Y = label: a new item at the list's end (other code after other
    // code is not a new item).
    Rec()
    {
        CMP # Item.Code
        if (Z)
        {
            CMP last
            if (Z) { return; }
        }
        PHA
        PHX
        PHY
        LDA last                              // other code before: its size
        DEC A
        CMP #2
        if (NC)
        {
            LDY #1
            SEC
            LDA AZ.pcL
            SBC codeAt0
            STA [AZ.symTop], Y
            INY
            LDA AZ.pcH
            SBC codeAt0+1
            STA [AZ.symTop], Y
        }
        LDA AZ.pcL
        STA codeAt0
        LDA AZ.pcH
        STA codeAt0+1
        SEC
        LDA AZ.symTopL
        SBC #3
        STA AZ.symTopL
        if (NC) { DEC AZ.symTopH }
        Store.checkRoom();
        PLA
        LDY #2
        STA [AZ.symTop], Y
        PLA
        DEY
        STA [AZ.symTop], Y
        PLA
        STA [AZ.symTop]
        STA last
        CMP # Item.Jump
        if (Z) { LDA #1 TSB kinds }
        CMP # Item.Call
        if (Z) { LDA #2 TSB kinds }
    }

    // ---- the rules ----

    // AZ.p at the first item. Out: A = its kind (Z set at the end).
    first()
    {
        LDA base
        STA AZ.pL
        LDA base+1
        STA AZ.pH
        nextP();
    }

    // AZ.p at the next item that is not deleted. Out: A = its kind (Z set at the end).
    nextP()
    {
        loop
        {
            SEC
            LDA AZ.pL
            SBC #3
            STA AZ.pL
            if (NC) { DEC AZ.pH }
            LDA [AZ.p]
            if (PL) { return; }
        }
    }

    // X = AZ.p, AZ.q or AZ.r: that pointer to the next item that is not deleted. Out: A = its
    // kind (Z set at the end).
    next()
    {
        loop
        {
            SEC
            LDA 0, X
            SBC #3
            STA 0, X
            if (NC) { DEC 1, X }
            LDA [0, X]
            if (PL) { return; }
        }
    }

    // AZ.q = AZ.p
    qFromP()
    {
        LDA AZ.pL
        STA AZ.qL
        LDA AZ.pH
        STA AZ.qH
    }

    // AZ.r = AZ.q
    rFromQ()
    {
        LDA AZ.qL
        STA AZ.rL
        LDA AZ.qH
        STA AZ.rH
    }

    // AZ.q's item is deleted.
    deleteQ()
    {
        LDX # AZ.q
        delete();
    }

    // AZ.p's item is deleted.
    deleteP()
    {
        LDX # AZ.p
        delete();
    }

    // X = AZ.p or AZ.q: that item is deleted.
    delete()
    {
        LDA [0, X]
        ORA # Deleted
        STA [0, X]
        STA changed
    }

    run()
    {
        // where each label is (AZ.labelLo/Hi: its item)
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Label
            if (C)
            {
                CMP #(Item.UserLabel + 1)
                if (NC)
                {
                    LDY #2
                    LDA [AZ.p], Y
                    TAX
                    LDA AZ.pL
                    STA AZ.labelLo, X
                    LDA AZ.pH
                    STA AZ.labelHi, X
                }
            }
            nextP();
        }
        LDA #50
        STA rounds
        loop
        {
            STZ changed
            unreachable();
            unusedLabels();
            LDA kinds                         // (rules for jumps or calls, if there are any)
            LSR A
            if (C)
            {
                overJump();
                thread();
                toNext();
                toReturn();
            }
            LDA kinds
            AND #2
            if (NZ) { tailCalls(); }
            LDA changed
            if (Z) { break; }
            DEC rounds
            if (Z) { break; }
        }
    }

    // After a jump, return or tail call: the branches, jumps, calls and returns up to the
    // next label or other code go.
    unreachable()
    {
        first();
        loop
        {
            if (Z) { break; }
            terminator();
            if (C)
            {
                qFromP();
                loop
                {
                    LDX # AZ.q
                    next();
                    AND #0x0F
                    CMP # Item.Branch                 // End, Code, Term and labels stay
                    if (NC) { break; }
                    deleteQ();
                }
            }
            nextP();
        }
    }

    // A = an item's kind: C set if nothing runs on after it (a jump, a return, a tail call or
    // a JMP or RTS written in the source).
    terminator()
    {
        CMP #(Item.Call | Tail)
        if (Z) { return; }
        CMP # Item.Term
        if (Z) { return; }
        CMP # Item.Jump
        if (Z) { return; }
        CMP # Item.Return
        if (Z) { return; }
        CLC
    }

    // Labels nothing branches or jumps to go (AZ.brFromLo: used).
    unusedLabels()
    {
        LDA AZ.nLabels
        if (Z) { return; }
        LDX AZ.nLabels                        // (the first pass's labels)
        loop
        {
            DEX
            STZ AZ.brFromLo, X
            if (Z) { break; }
        }
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Branch
            if (Z) { used(); }
            CMP # Item.Jump
            if (Z) { used(); }
            nextP();
        }
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Label
            if (Z)
            {
                LDY #2
                LDA [AZ.p], Y
                TAX
                LDA AZ.brFromLo, X
                if (Z) { deleteP(); }
            }
            nextP();
        }
    }

    // AZ.p's label is used (A kept)
    used()
    {
        PHA
        LDY #2
        LDA [AZ.p], Y
        TAX
        LDA #1
        STA AZ.brFromLo, X
        PLA
    }

    // A = a label, AZ.r = an item: C set if the label is among the labels starting there.
    followsLabel()
    {
        STA lab
        LDA [AZ.r]
        loop
        {
            SEC
            SBC # Item.Label
            CMP #2
            if (C) { CLC return; }            // not a label
            LDY #2
            LDA [AZ.r], Y
            CMP lab
            if (Z) { SEC return; }
            LDX # AZ.r
            next();
        }
    }

    // Bxx L1; JMP L2; L1: becomes B!xx L2; L1:
    overJump()
    {
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Branch
            if (Z)
            {
                qFromP();
                LDX # AZ.q
                next();
                CMP # Item.Jump
                if (Z)
                {
                    rFromQ();
                    LDX # AZ.r
                    next();
                    LDY #2
                    LDA [AZ.p], Y
                    followsLabel();
                    if (C)
                    {
                        LDY #1                // the opposite branch
                        LDA [AZ.p], Y
                        TAX
                        AND #0x0F
                        CMP #0x0F
                        TXA
                        if (Z) { EOR #0x80 } else { EOR #0x20 }   // BBR/BBS, Bxx
                        STA [AZ.p], Y
                        INY
                        LDA [AZ.q], Y         // to the jump's label
                        STA [AZ.p], Y
                        deleteQ();
                    }
                }
            }
            nextP();
        }
    }

    // A = a label: AZ.q = the first item at it that is not a label. Out: A = its kind (0 if
    // the label is deleted).
    codeAt()
    {
        TAX
        LDA AZ.labelLo, X
        STA AZ.qL
        LDA AZ.labelHi, X
        STA AZ.qH
        LDA [AZ.q]
        if (MI) { LDA #0 return; }
        loop
        {
            CMP # Item.Label
            if (NZ)
            {
                CMP # Item.UserLabel
                if (NZ) { return; }
            }
            LDX # AZ.q
            next();
        }
    }

    // A branch or jump to a jump goes to that jump's label (at most 16 steps).
    thread()
    {
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Branch
            if (Z) { follow(); }
            CMP # Item.Jump
            if (Z) { follow(); }
            nextP();
        }
    }

    // AZ.p = a branch or jump (A kept)
    follow()
    {
        PHA
        LDY #2
        LDA [AZ.p], Y
        STA lab
        STZ hops
        loop
        {
            LDA lab
            codeAt();
            CMP # Item.Jump
            if (NZ) { break; }
            LDA AZ.qL                         // not itself
            CMP AZ.pL
            if (Z)
            {
                LDA AZ.qH
                CMP AZ.pH
                if (Z) { break; }
            }
            LDY #2
            LDA [AZ.q], Y
            CMP lab
            if (Z) { break; }
            LDX hops
            CPX #16
            if (C) { break; }
            INC hops
            STA lab
        }
        LDA lab
        LDY #2
        CMP [AZ.p], Y
        if (NZ)
        {
            STA [AZ.p], Y
            LDA #1
            STA changed
        }
        PLA
    }

    // A jump to the label just after it goes.
    toNext()
    {
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Jump
            if (Z)
            {
                qFromP();
                rFromQ();
                LDX # AZ.r
                next();
                LDY #2
                LDA [AZ.p], Y
                followsLabel();
                if (C) { deleteP(); }
            }
            nextP();
        }
    }

    // A jump to RTS is RTS.
    toReturn()
    {
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Jump
            if (Z)
            {
                LDY #2
                LDA [AZ.p], Y
                codeAt();
                CMP # Item.Return
                if (Z)
                {
                    STA [AZ.p]
                    STA changed
                }
            }
            nextP();
        }
    }

    // JSR f; RTS is JMP f.
    tailCalls()
    {
        first();
        loop
        {
            if (Z) { break; }
            CMP # Item.Call
            if (Z)
            {
                qFromP();
                LDX # AZ.q
                next();
                CMP # Item.Return
                if (Z)
                {
                    LDA #(Item.Call | Tail)
                    STA [AZ.p]
                    deleteQ();
                }
            }
            nextP();
        }
    }

    // ---- the layout (as the IDE's Relax without the optimiser's stepping stones) ----

    // Branches and jumps start short and grow (bit 5 of the kind: long) until every one
    // reaches; then the labels' addresses and AZ.pc are the method's, and AZ.brLong says which
    // grew, by number in the order Gen makes them (as Gen.relax leaves it).
    layout()
    {
        loop
        {
            // each label's address (AZ.pc: the end)
            STZ AZ.pcL
            STZ AZ.pcH
            first();
            loop
            {
                if (Z) { break; }
                AND #0x0F
                CMP # Item.Label
                if (C)
                {
                    CMP #(Item.UserLabel + 1)
                    if (NC)
                    {
                        LDY #2
                        LDA [AZ.p], Y
                        TAX
                        LDA AZ.pcL
                        STA AZ.labelLo, X
                        LDA AZ.pcH
                        STA AZ.labelHi, X
                    }
                }
                addSize();
                nextP();
            }
            // a short branch or jump that does not reach grows
            STZ changed
            LDA AZ.pcL
            PHA
            LDA AZ.pcH
            PHA
            STZ AZ.pcL
            STZ AZ.pcH
            STZ serial
            first();
            loop
            {
                if (Z) { break; }
                AND #0x0F
                CMP # Item.Branch
                if (Z) { numbered(); }
                CMP # Item.Jump
                if (Z)
                {
                    LDY #1
                    LDA [AZ.p], Y
                    if (Z) { numbered(); }            // (0x4C: JMP label, always long, no number)
                }
                addSize();
                nextP();
            }
            PLA
            STA AZ.pcH
            PLA
            STA AZ.pcL
            LDA changed
            if (Z) { break; }
        }
    }

    // AZ.p = a branch or jump that Gen numbers: its long flag in AZ.brLong (the last walk,
    // where nothing grows, leaves them right); a short one grows if it does not reach.
    numbered()
    {
        LDX serial
        INC serial
        LDA [AZ.p]
        AND #0x20
        STA AZ.brLong, X
        if (Z) { reach(); }
    }

    // AZ.p = a short branch or jump at AZ.pc: long if its label is out of reach
    reach()
    {
        LDA #2                                // from after it
        jumpOrBranchSize();
        CLC
        ADC AZ.pcL
        STA AZ.t0
        LDA AZ.pcH
        ADC #0
        STA AZ.t1
        LDY #2
        LDA [AZ.p], Y
        TAX
        SEC
        LDA AZ.labelLo, X
        SBC AZ.t0
        TAY
        LDA AZ.labelHi, X
        SBC AZ.t1
        // in reach: -128..127 (high byte 0 with bit 7 clear, or 0xFF with bit 7 set)
        if (Z)
        {
            TYA
            if (PL) { return; }
        }
        else
        {
            CMP #0xFF
            if (Z)
            {
                TYA
                if (MI) { return; }
            }
        }
        LDA [AZ.p]
        ORA #0x20
        STA [AZ.p]
        STA changed
    }

    // AZ.p = a branch or jump (A = its short size, 2): Out: A = its short size (3 for BBR/BBS)
    jumpOrBranchSize()
    {
        PHA
        LDA [AZ.p]
        AND #0x0F
        CMP # Item.Branch
        if (Z)
        {
            LDY #1
            LDA [AZ.p], Y
            AND #0x0F
            CMP #0x0F
            if (Z) { PLA INC A return; }
        }
        PLA
    }

    // AZ.pc += the size of AZ.p's item
    addSize()
    {
        LDA [AZ.p]
        TAX
        AND #0x0F
        CMP # Item.Term + 1
        if (NC)
        {
            CMP # Item.Code                   // other code: its size
            if (C)
            {
                CLC
                LDY #1
                LDA [AZ.p], Y
                ADC AZ.pcL
                STA AZ.pcL
                INY
                LDA [AZ.p], Y
                ADC AZ.pcH
                STA AZ.pcH
            }
            return;
        }
        TAY
        LDA itemSizes - Item.Label, Y
        CPY # Item.Branch
        if (Z)
        {
            jumpOrBranchSize();               // 2 or 3
            CPX #0x20                         // long: + 3 (the JMP)
            if (C) { ADC #2 }                 // (C set: + 3)
        }
        CPY # Item.Jump
        if (Z)
        {
            PHA
            TXA
            AND #0x20
            if (NZ) { PLA INC A PHA }         // JMP
            LDY #1
            LDA [AZ.p], Y
            if (NZ) { PLA LDA #3 PHA }        // JMP label
            PLA
        }
        CLC
        ADC AZ.pcL
        STA AZ.pcL
        if (C) { INC AZ.pcH }
    }
    // Label, UserLabel, Branch (short), Jump (short), Return, Call
    const byte[] itemSizes = { 0, 0, 2, 2, 1, 3 };
}

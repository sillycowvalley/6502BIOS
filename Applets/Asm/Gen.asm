unit Gen
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // Compiles methods into 65C02S code, as the IDE's MethodCompiler and Linker do with only
    // the optimisations asm makes (AssemblerOptions.AsTheBoard): every used method in order of
    // first use; then the data in order of first use. A method's first pass records its
    // labels, branches, jumps, calls and returns for Opt, whose rules decide what each becomes
    // and which lays the method out (branches and jumps start short and grow, an inverted branch
    // over a JMP or BRA to JMP, when their label is out of reach). A method that Opt does not
    // lay out (noopt, raw branch offsets, an inline method's code with labels) is sized by more
    // passes until nothing grows. Then once more to write the bytes.

    enum Pass
    {
        Sizing   = 0,
        Emitting = 1,
    }

#ifndef MKU
    overlay 2;
#endif
    const string msgNoHopper = "where is Hopper()?\n";
    const string msgNoApplet = "only BIOS applets (HOPPER_BIOS_APPLET) are assembled\n";
    const string msgTooBig   = "the program is too big\n";
    const string msgTable    = "switch jump tables are not supported\n";
    const string msgNoLoop   = "break or continue outside a loop\n";
    const string msgNotMethod = "not a method: ";
    const string msgMode     = "no such addressing mode\n";
    const string msgLabels   = "too many labels in a method\n";
    const string msgCase     = "'case' or 'default' expected\n";
#ifndef MKU
    overlay 0;
#endif
    const string msgTooMany  = "more than 256 methods and data\n";

    // ---- the used lists ----

    // AZ.decl is a method whose code or address is used: it is assembled (an inline one is not).
    MethodUsed()
    {
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND #(Names.Flag.Used | Names.Flag.Inline)
        if (NZ) { return; }
#ifdef MKU
        Writer.Use();                         // what the body uses (mku assembles no program)
#else
        LDA [AZ.decl], Y
        ORA # Names.Flag.Used
        STA [AZ.decl], Y
        LDA AZ.nUsedM
        roomForOne();
        LDX AZ.nUsedM
        LDA AZ.declL
        STA AZ.usedMLo, X
        LDA AZ.declH
        STA AZ.usedMHi, X
        INC AZ.nUsedM
#endif
    }

    // AZ.decl is a string or array whose address is used: it is placed.
    DataUsed()
    {
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND # Names.Flag.Used
        if (NZ) { return; }
#ifdef MKU
        Writer.Use();
#else
        LDA [AZ.decl], Y
        ORA # Names.Flag.Used
        STA [AZ.decl], Y
        LDA AZ.nUsedD
        roomForOne();
        LDX AZ.fMode
        CPX #3
        if (Z)
        {
            TAX                               // big: the data's own list
            LDA AZ.declL
            STA Source.dataLo, X
            LDA AZ.declH
            STA Source.dataHi, X
        }
        else
        {
            LDA AZ.nUsedD
            EOR #0xFF                         // 255 - n: from the shared list's end
            TAX
            LDA AZ.declL
            STA AZ.usedMLo, X
            LDA AZ.declH
            STA AZ.usedMHi, X
        }
        INC AZ.nUsedD
#endif
    }

#ifndef MKU
    overlay 2;
#endif
    // X = a data's number in the used list (its order of first use): AZ.decl = it. Preserves: X
    dataDecl()
    {
        LDA AZ.fMode
        CMP #3
        if (Z)
        {
            LDA Source.dataLo, X              // big: the data's own list
            STA AZ.declL
            LDA Source.dataHi, X
            STA AZ.declH
            return;
        }
        PHX
        TXA
        EOR #0xFF                             // 255 - X: data fill the list from its end
        TAX
        LDA AZ.usedMLo, X
        STA AZ.declL
        LDA AZ.usedMHi, X
        STA AZ.declH
        PLX
    }

#ifndef MKU
    overlay 0;
#endif
    // A = the methods or the data used so far: stops if their list is full (methods and data,
    // 256 in all; big: 255 of each, the data listed apart).
    roomForOne()
    {
        LDX AZ.fMode
        CPX #3
        if (Z) { CMP #255 }
        else
        {
            CLC
            LDA AZ.nUsedM
            ADC AZ.nUsedD
        }
        if (C)
        {
            LDA #(msgTooMany % 256)
            LDY #(msgTooMany / 256)
            Driver.FailAY();
        }
    }

    // ---- the whole program ----

#ifndef MKU
    overlay 2;
#endif
    // Out: the program written to the output file (AZ.outPath) or a message.
    Run()
    {
        // an applet only
        LDA # Names.Kw.Applet
        Names.KwName();
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
        if (Z)
        {
            LDA #(msgNoApplet % 256)
            LDY #(msgNoApplet / 256)
            Driver.FailAY();
        }
        // Hopper() in the program
        LDA # Names.Kw.Hopper
        Names.KwName();
        LDA AZ.progUnitL
        STA AZ.rL
        LDA AZ.progUnitH
        STA AZ.rH
        LDA #0
        Expr.inR();
        LDA #0
        if (C)
        {
            LDY # Names.dKind
            LDA [AZ.decl], Y
        }
        CMP # Names.Kind.Method
        if (NZ)
        {
            LDA #(msgNoHopper % 256)
            LDY #(msgNoHopper / 256)
            Driver.FailAY();
        }
        STZ AZ.nUsedM
        STZ AZ.nUsedD
        MethodUsed();
        // compile every used method (finding more as it goes), then look in the used arrays
        STZ AZ.t0                             // methods compiled
        loop
        {
            loop
            {
                LDA AZ.t0
                CMP AZ.nUsedM
                if (Z) { break; }
                TAX
                LDA AZ.usedMLo, X
                STA AZ.methodL
                LDA AZ.usedMHi, X
                STA AZ.methodH
                LDA AZ.t0
                PHA
                size();
                Opt.Done();
                PLA
                STA AZ.t0
                // its size
                LDY # (Names.dValue + 2)
                LDA AZ.pcL
                STA [AZ.method], Y
                INY
                LDA AZ.pcH
                STA [AZ.method], Y
                INC AZ.t0
            }
            LDA AZ.t0
            PHA
            STZ AZ.t1
            loop
            {
                LDA AZ.t1
                CMP AZ.nUsedD
                if (Z) { break; }
                PHA
                TAX
                dataDecl();
                STZ AZ.pass                   // evaluate only
                arrayElements();
                PLA
                STA AZ.t1
                INC AZ.t1
            }
            PLA
            STA AZ.t0
            CMP AZ.nUsedM
            if (Z) { break; }
        }
        layout();
        emitAll();
    }

    // Overlays: each used method's and data's overlay (a byte each, the methods' first), above the
    // token store; the one being laid out or written; its group's area and the group's end so far
    const byte segP  = 0x5A;                  // (2)
    const byte[] seg = { 0, 0, 0, 0, 0 };     // now, base (2), end (2)

    // the list, from the numbers Decls left in the addresses' place (only with overlays)
    segments()
    {
        LDA Decls.Over+1
        if (Z) { return; }
        LDA AZ.tokWL
        STA segP
        LDA AZ.tokWH
        STA segP+1
        LDX #0
        loop
        {
            CPX AZ.nUsedM
            if (Z) { break; }
            LDA AZ.usedMLo, X
            STA AZ.declL
            LDA AZ.usedMHi, X
            STA AZ.declH
            segNote();
            INX
        }
        LDX #0
        loop
        {
            CPX AZ.nUsedD
            if (Z) { break; }
            dataDecl();
            segNote();
            INX
        }
        LDA AZ.tokWL
        STA Source.bgStoreEnd
        LDA AZ.tokWH
        STA Source.bgStoreEnd+1
    }
    segNote()
    {
        LDY # Names.dValue
        LDA [AZ.decl], Y
        STA [AZ.tokW]
        INC AZ.tokWL
        if (Z) { INC AZ.tokWH }
    }

    // Z set if method X (C clear) or data X (C set) is in the overlay seg (the program: 0)
    inSeg()
    {
        LDA Decls.Over+1
        if (Z) { return; }
        TXA
        if (C)
        {
            CLC
            ADC AZ.nUsedM
            TAY
            if (C)
            {
                INC segP+1
                LDA [segP], Y
                DEC segP+1
                CMP seg
                return;
            }
        }
        TAY
        LDA [segP], Y
        CMP seg
    }

    // The addresses: methods from 0x0B00 in order, then the data; then each overlay's, from its
    // group's area: the first group's is the heap's first block, the next's after the largest.
    layout()
    {
        Origin();
        segments();
        STZ seg
        LDA Origin16
        STA AZ.addrL
        LDA Origin16+1
        STA AZ.addrH
        loop
        {
            LDX #0
            loop
            {
                CPX AZ.nUsedM
                if (Z) { break; }
                CLC
                inSeg();
                if (Z)
                {
                    LDA AZ.usedMLo, X
                    STA AZ.declL
                    LDA AZ.usedMHi, X
                    STA AZ.declH
                    placeDecl();
                }
                INX
            }
            LDX #0
            loop
            {
                CPX AZ.nUsedD
                if (Z) { break; }
                SEC
                inSeg();
                if (Z)
                {
                    dataDecl();
                    placeDecl();
                }
                INX
            }
            // it must end below the BIOS (0xE000): the shell loads a program only below the top of RAM
            LDA AZ.addrH
            CMP #0xE0
            if (C)
            {
                LDA #(msgTooBig % 256)
                LDY #(msgTooBig / 256)
                Driver.FailAY();
            }
            LDA seg
            if (Z)
            {
                LDA AZ.addrL
                STA AZ.endAddrL
                LDA AZ.addrH
                STA AZ.endAddrH
                SEC                           // the heap's first block's data: the page after, + 2
                LDA AZ.addrL
                SBC #1
                LDA AZ.addrH
                SBC #0
                INC A
                STA seg+4
                LDA #2
                STA seg+3
                SEC
            }
            else
            {
                LDA seg+3
                CMP AZ.addrL
                LDA seg+4
                SBC AZ.addrH
                if (NC)
                {
                    LDA AZ.addrL
                    STA seg+3
                    LDA AZ.addrH
                    STA seg+4
                }
                CLC
            }
            LDA seg
            CMP Decls.Over+1
            if (Z) { break; }
            INC seg
            // the first overlay, or the first of a group: the area after what is there
            LDA seg
            AND #7
            TAX
            LDA seg
            LSR A
            LSR A
            LSR A
            TAY
            LDA Decls.bitOf, X
            AND Decls.Over+2, Y
            if (NZ)
            {
                LDA seg+3
                STA seg+1
                LDA seg+4
                STA seg+2
            }
            LDA seg+1
            STA AZ.addrL
            LDA seg+2
            STA AZ.addrH
        }
    }

    // where the program starts: 0x0B00, or the value of its header's "at"
    const byte[] Origin16 = { 0x00, 0x0B };

    // Origin16 = the program's origin
    Origin()
    {
        STZ Origin16
        LDA #0x0B
        STA Origin16+1
    }

    // AZ.decl's address = AZ.addr; AZ.addr += its size
    placeDecl()
    {
        LDY # Names.dValue
        LDA AZ.addrL
        STA [AZ.decl], Y
        INY
        LDA AZ.addrH
        STA [AZ.decl], Y
        INY
        CLC
        LDA AZ.addrL
        ADC [AZ.decl], Y
        STA AZ.addrL
        INY
        LDA AZ.addrH
        ADC [AZ.decl], Y
        STA AZ.addrH
    }

    // Writes the code and the data: the overlays (name.NNN), then the program.
    emitAll()
    {
        loop
        {
            emitSegment();
            LDA seg
            if (Z) { break; }
            DEC seg
        }
    }

    emitSegment()
    {
        LDX #0                                // an overlay with no method (never called): no file
        loop
        {
            CPX AZ.nUsedM
            if (Z) { return; }
            CLC
            inSeg();
            if (Z) { break; }
            INX
        }
        Driver.OpenOutput();
        STZ AZ.t0
        loop
        {
            LDX AZ.t0
            CPX AZ.nUsedM
            if (Z) { break; }
            CLC
            inSeg();
            if (Z)
            {
                LDA AZ.usedMLo, X
                STA AZ.methodL
                LDA AZ.usedMHi, X
                STA AZ.methodH
                LDA AZ.t0
                PHA
                size();                           // the same branches as before
                LDY # Names.dValue
                LDA [AZ.method], Y
                STA AZ.addrL
                INY
                LDA [AZ.method], Y
                STA AZ.addrH
                LDA # Pass.Emitting
                STA AZ.pass
                body();
                Opt.Done();
                PLA
                STA AZ.t0
            }
            INC AZ.t0
        }
        STZ AZ.t1
        loop
        {
            LDX AZ.t1
            CPX AZ.nUsedD
            if (Z) { break; }
            SEC
            inSeg();
            if (Z)
            {
                LDA AZ.t1
                PHA
                dataDecl();
                LDY # Names.dKind
                LDA [AZ.decl], Y
                CMP # Names.Kind.String
                if (Z) { stringBytes(); }
                else
                {
                    LDA # Pass.Emitting
                    STA AZ.pass
                    arrayElements();
                }
                PLA
                STA AZ.t1
            }
            INC AZ.t1
        }
        Driver.CloseOutput();
    }

    // AZ.decl = a string: its characters (the strings joined by '+') and a 0
    stringBytes()
    {
        prebuilt();
        if (NZ) { emitBody(); return; }       // (emitting: the methods are written)
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.tokL
        INY
        LDA [AZ.decl], Y
        STA AZ.tokH
        Source.StrBack();                     // big: read back from its file
        loop
        {
            LDY #1
            LDA [AZ.tok], Y
            STA AZ.t2
            INY
            loop
            {
                LDA AZ.t2
                if (Z) { break; }
                LDA [AZ.tok], Y
                PHY
                Driver.OutByte();
                PLY
                INY
                DEC AZ.t2
            }
            Store.Advance();
            LDA # Store.Tk.Plus
            Store.Accept();
            if (NC) { break; }
        }
        LDA #0
        Driver.OutByte();
    }

    // AZ.decl = an array: evaluates its elements in its unit (writing them when AZ.pass is
    // Emitting; a string element gives its characters)
    arrayElements()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Array
        if (NZ) { return; }
        prebuilt();
        if (NZ)
        {
            LDA AZ.pass
            if (Z) { markUses(); } else { emitBody(); }
            return;
        }
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        Expr.Enter();
        LDY # Names.dState
        LDA [AZ.decl], Y
        STA AZ.t3                             // Flag.Words
        LDA AZ.declL
        PHA
        LDA AZ.declH
        PHA
        LDA # Store.Tk.LBrace
        Store.Expect();
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            CMP # Store.Tk.Str
            if (Z)
            {
                LDY #1
                LDA [AZ.tok], Y
                STA AZ.t2
                INY
                loop
                {
                    LDA AZ.t2
                    if (Z) { break; }
                    LDA [AZ.tok], Y
                    PHY
                    element();
                    PLY
                    INY
                    DEC AZ.t2
                }
                Store.Advance();
            }
            else
            {
                LDA AZ.t3
                PHA
                Expr.Eval();
                PLA
                STA AZ.t3
                LDA AZ.val0
                element();
#ifdef MKU
                Writer.Element();             // a relocation, if it is an address
#endif
            }
            LDA # Store.Tk.Comma
            Store.Accept();
            if (NC) { break; }
        }
        PLA
        STA AZ.declH
        PLA
        STA AZ.declL
        PLA
        STA AZ.unitH
        PLA
        STA AZ.unitL
    }

    // A = an element's low byte (AZ.val1 its high byte for 2-byte elements)
    element()
    {
        LDX AZ.pass
        if (Z) { return; }
        Driver.OutByte();
        LDA AZ.t3
        AND # Names.Flag.Words
        if (Z) { return; }
        LDA AZ.val1
        Driver.OutByte();
    }

    // ---- one method ----

    // Sizes AZ.method: passes until no branch grows. Out: AZ.pc = its size.
    size()
    {
        Opt.Start();
        LDA AZ.methodL                        // pre-built: its size, and what it uses
        STA AZ.declL
        LDA AZ.methodH
        STA AZ.declH
        prebuilt();
        if (NZ)
        {
            LDA [AZ.p]
            STA AZ.pcL
            LDY #1
            LDA [AZ.p], Y
            STA AZ.pcH
            markUses();
            STZ Opt.mode
            return;
        }
        clearLong();
        loop
        {
            LDA # Pass.Sizing
            STA AZ.pass
            body();
            LDA Opt.mode
            CMP #1
            if (Z)
            {
                Opt.Optimise();               // the first pass recorded the list
                if (C) { return; }            // and it is laid out
                LDX AZ.nBranch                // else sized again (the rules used AZ.brFrom)
                loop
                {
                    DEX
                    STZ AZ.brLong, X
                    if (Z) { break; }
                }
                continue;
            }
            STZ AZ.changed
            relax();
            LDA AZ.changed
            if (Z) { break; }
        }
    }

    clearLong()
    {
        LDX #0
        loop
        {
            STZ AZ.brLong, X
            INX
            if (Z) { break; }
        }
    }

    // After a sizing pass: a short branch whose label is out of reach becomes long.
    relax()
    {
        LDX #0
        loop
        {
            CPX AZ.nBranch
            if (Z) { return; }
            LDA AZ.brLong, X
            if (Z)
            {
                LDY AZ.brLabel, X
                SEC
                LDA AZ.labelLo, Y
                SBC AZ.brFromLo, X
                STA AZ.t0
                LDA AZ.labelHi, Y
                SBC AZ.brFromHi, X
                // in reach: -128..127 (high byte 0xFF with bit 7 set, or 0 with bit 7 clear)
                if (Z)
                {
                    LDA AZ.t0
                    if (MI) { grow(); }
                }
                else
                {
                    CMP #0xFF
                    if (Z)
                    {
                        LDA AZ.t0
                        if (PL) { grow(); }
                    }
                    else
                    {
                        grow();
                    }
                }
            }
            INX
        }
    }

    grow()
    {
        LDA #1
        STA AZ.brLong, X
        STA AZ.changed
    }

    // One pass over AZ.method's body (AZ.pass): from its '{' to the closing RTS.
    body()
    {
        LDA AZ.methodL
        STA AZ.declL
        LDA AZ.methodH
        STA AZ.declH
        STZ AZ.pcL
        STZ AZ.pcH
        prebuilt();
        if (NZ) { emitBody(); return; }
        Expr.Enter();
#ifndef MKU
        Source.BodyBack();                    // big: the body read back from its file
#endif
        Opt.Begin();                          // (after BodyBack: it can move Opt.base)
        STZ AZ.nLabels
        STZ AZ.nBranch
        STZ AZ.depth
        STZ AZ.loopSP
        STZ AZ.nUser
#ifdef MKU
        LDA Writer.inlineBody                // mku: an inline method on its own has no RTS
        STA AZ.inlineD
        block();
        LDA Writer.inlineBody
        if (NZ) { return; }
#else
        STZ AZ.inlineD
        block();
#endif
        returnNode();
    }

    // RTS (a return), unless the optimiser took it away
    returnNode()
    {
        LDA # Opt.Item.Return
        Opt.Node();
        if (C)
        {
            if (MI) { return; }
        }
        LDA #0x60
        node();
    }

    // ---- pre-built bodies (Decls.parseImage; Docs/AsmUnits.md) ----
    //
    // A body: its size (2), its instructions (1), the addresses of its image's target table, its
    // relocations and what it uses (2 each), then its bytes. Its relocations: how many, then
    // each: the bytes before it (2, from the last), form 1, addend 2, target 1, then the bytes
    // after the last (2). What it uses: how many, then each target, in
    // the order a build first uses them. A target table entry: its
    // unit's name and its name (2 + 2; once found, 0 0 then its declaration).

#ifndef MKU
    overlay 0;
#endif
    // AZ.decl = a declaration. Out: Z clear and AZ.p = its body if it is pre-built.
    prebuilt()
    {
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND # Names.Flag.Prebuilt
        if (Z) { return; }
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.pL
        INY
        LDA [AZ.decl], Y
        STA AZ.pH                             // not 0: Z clear
    }

#ifndef MKU
    overlay 2;
#endif
    // AZ.p = a body: Out: AZ.q = its relocations' count.
    relocations()
    {
        LDY #5
        pointer();
    }

#ifndef MKU
    overlay 0;
#endif
    // AZ.p = a body, Y = where a pointer is in it: Out: AZ.q = the pointer.
    pointer()
    {
        LDA [AZ.p], Y
        STA AZ.qL
        INY
        LDA [AZ.p], Y
        STA AZ.qH
    }

#ifndef MKU
    overlay 2;
#endif
    // AZ.p = a body: what it uses is used (methods assembled, data placed), in its order.
    markUses()
    {
        UsesOf();
        LDA [AZ.q]
        if (Z) { return; }
        TAX
        loop
        {
            INC AZ.qL
            if (Z) { INC AZ.qH }
            PHX
            LDA AZ.qL
            PHA
            LDA AZ.qH
            PHA
            LDA [AZ.q]
            target();                         // AZ.decl (AZ.p kept)
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Method
            if (Z) { MethodUsed(); } else { DataUsed(); }
            PLA
            STA AZ.qH
            PLA
            STA AZ.qL
            PLX
            DEX
            if (Z) { break; }
        }
    }

#ifndef MKU
    overlay 0;
#endif
    // AZ.p = a body: Out: AZ.q = the count of what it uses.
    UsesOf()
    {
        LDY #7
        pointer();
    }

#ifndef MKU
    overlay 2;
#endif
    // AZ.p = a body, A = a target's number in its table. Out: AZ.decl = the method or
    // data it is (found once: else asm starts again without pre-built units).
    target()
    {
        Entry();
        LDY #1
        LDA [AZ.r], Y
        if (Z)
        {
            LDY #2                            // found before
            LDA [AZ.r], Y
            STA AZ.declL
            INY
            LDA [AZ.r], Y
            STA AZ.declH
            return;
        }
        LDA AZ.rL
        STA AZ.qL
        LDA AZ.rH
        STA AZ.qH
        LDA [AZ.q]                            // its unit's declaration
        STA AZ.nameL
        LDA [AZ.q], Y
        STA AZ.nameH
        Expr.unitNamed();
        LDA AZ.rH
        if (Z) { Driver.NoImages(); }
        LDY #2                                // then its name there
        LDA [AZ.q], Y
        STA AZ.nameL
        INY
        LDA [AZ.q], Y
        STA AZ.nameH
        LDA #0
        Expr.inR();
        if (NC) { Driver.NoImages(); }
        LDA #0
        STA [AZ.q]
        LDY #1
        STA [AZ.q], Y
        INY
        LDA AZ.declL
        STA [AZ.q], Y
        INY
        LDA AZ.declH
        STA [AZ.q], Y
    }

#ifndef MKU
    overlay 0;
#endif
    // AZ.p = a body, A = a target's number: Out: AZ.r = its entry in the target table.
    Entry()
    {
        STZ AZ.t0                             // 4 x the number
        ASL A
        ROL AZ.t0
        ASL A
        ROL AZ.t0
        CLC
        LDY #3
        ADC [AZ.p], Y                         // + the table
        STA AZ.rL
        INY
        LDA [AZ.p], Y
        ADC AZ.t0
        STA AZ.rH
    }

#ifndef MKU
    overlay 2;
#endif
    // AZ.p = a body: its bytes go through byte(), each relocation patched for where its
    // target is.
    emitBody()
    {
        CLC
        LDA AZ.pL
        ADC #9
        STA AZ.sL                             // the bytes
        LDA AZ.pH
        ADC #0
        STA AZ.sH
        relocations();
        LDA [AZ.q]
        STA AZ.w12                            // relocations left
        loop
        {
            INC AZ.qL
            if (Z) { INC AZ.qH }
            LDA [AZ.q]                        // the bytes before it (or after the last)
            STA AZ.w4
            LDY #1
            LDA [AZ.q], Y
            STA AZ.w4+1
            loop
            {
                LDA AZ.w4
                ORA AZ.w4+1
                if (Z) { break; }
                LDA AZ.w4
                if (Z) { DEC AZ.w4+1 }
                DEC AZ.w4
                LDA [AZ.s]
                emitOne();
            }
            LDA AZ.w12
            if (Z) { break; }
            DEC AZ.w12
            patch();
#ifdef MKU
            Writer.Patch();                   // the same relocation in the body mku compiles
#endif
            LDA #5                            // past it
            Decls.addQ();
        }
    }

    // A = a byte of a body: out, past it.
    emitOne()
    {
        byte();
        INC AZ.sL
        if (Z) { INC AZ.sH }
    }

    // AZ.q at a relocation: its target + addend, in its form, in place of the body's bytes.
    patch()
    {
        LDY #5
        LDA [AZ.q], Y
        LDX AZ.qL
        PHX
        LDX AZ.qH
        PHX
        target();
        PLA
        STA AZ.qH
        PLA
        STA AZ.qL
        LDY # Names.dValue
        LDA [AZ.decl], Y
        STA AZ.val0
        INY
        LDA [AZ.decl], Y
        STA AZ.val1
        CLC
        LDY #3
        LDA [AZ.q], Y
        ADC AZ.val0
        STA AZ.val0
        INY
        LDA [AZ.q], Y
        ADC AZ.val1
        STA AZ.val1
        LDY #2
        LDA [AZ.q], Y                         // the form: 0 both bytes, 1 low, 2 high
        CMP #2
        if (Z)
        {
            LDA AZ.val1
            emitOne();
            return;
        }
        PHA
        LDA AZ.val0
        emitOne();
        PLA
        if (Z)
        {
            LDA AZ.val1
            emitOne();
        }
    }

    // ---- bytes and nodes ----

    // A = a byte of code
    byte()
    {
        LDX AZ.pass
        if (NZ)
        {
            Driver.OutByte();
        }
        INC AZ.pcL
        if (Z) { INC AZ.pcH }
    }

    // A = an instruction's first byte: a new node (for 'switch' tables) then the byte
    node()
    {
        INC AZ.nodes
        STZ AZ.lastCall
        byte();
    }

    // A = a label number: it is here
    place()
    {
        LDX # Opt.Item.Label
        placeAs();
    }

    // A = a label number, X = Opt.Item.Label or UserLabel: it is here
    placeAs()
    {
        Opt.Place();
        TAX
        LDA AZ.pcL
        STA AZ.labelLo, X
        LDA AZ.pcH
        STA AZ.labelHi, X
    }

    // Out: A = a new label number.
    newLabel()
    {
        LDA AZ.nLabels
        INC AZ.nLabels
        if (Z)
        {
            LDA #(msgLabels % 256)
            LDY #(msgLabels / 256)
            Driver.FailAY();
        }
    }

    // A label's address in the image: AZ.addr + its offset. Out: A = low, X = high.
    labelAddress()
    {
        TAX
        CLC
        LDA AZ.labelLo, X
        ADC AZ.addrL
        PHA
        LDA AZ.labelHi, X
        ADC AZ.addrH
        TAX
        PLA
    }

    // A = label: BRA, or JMP once it is out of reach
    jump()
    {
        STA AZ.target
        LDX #0
        optJump();
        if (C) { return; }
        LDX AZ.nBranch
        INC AZ.nBranch
        LDA AZ.brLong, X
        if (NZ)
        {
            LDA #0x4C
            node();
            jumpTarget();
            return;
        }
        LDA #0x80
        LDY #0                                // not a bit branch
        shortBranch();
    }

    // A = label: JMP (a 'JMP label' written in the source: always long)
    longJump()
    {
        STA AZ.target
        LDX #0x4C                             // (always long)
        optJump();
        if (C) { return; }
        LDA #0x4C
        node();
        jumpTarget();
    }

    // AZ.target = a jump's label: what the optimiser made of it. Out: C set if it is done
    // (taken away, or an RTS), else AZ.target = its label.
    optJump()
    {
        LDA # Opt.Item.Jump
        LDY AZ.target
        Opt.Node();
        if (NC) { return; }
        if (MI) { return; }
        STY AZ.target
        AND #0x0F
        CMP # Opt.Item.Return
        if (Z)
        {
            LDA #0x60
            node();
            SEC
            return;
        }
        CLC
    }

    // the two bytes of AZ.target's address
    jumpTarget()
    {
        LDA AZ.target
        labelAddress();
        PHX
        byte();
        PLA
        byte();
#ifdef MKU
        Writer.Jump();                        // a relocation: the method itself
#endif
    }

    // the offset from the byte after this one to AZ.target
    offset()
    {
        LDX AZ.target
        CLC
        LDA AZ.pcL
        ADC #1
        STA AZ.t0
        SEC
        LDA AZ.labelLo, X
        SBC AZ.t0
        byte();
    }

    // A = branch opcode, AZ.target = label, AZ.zpv = the zero page byte when AZ.bitBr = 1 (BBR/BBS)
    branch()
    {
        STA AZ.opcode
        TAX
        LDA # Opt.Item.Branch
        LDY AZ.target
        Opt.Node();
        if (C)
        {
            if (MI) { return; }
            STX AZ.opcode
            STY AZ.target
        }
        LDX AZ.nBranch
        INC AZ.nBranch
        LDA AZ.brLong, X
        if (NZ)
        {
            // the opposite branch over a JMP
            LDA AZ.bitBr
            if (NZ)
            {
                LDA AZ.opcode
                EOR #0x80
                node();
                LDA AZ.zpv
                byte();
            }
            else
            {
                LDA AZ.opcode
                EOR #0x20
                node();
            }
            LDA #3
            byte();
            LDA #0x4C
            byte();
            jumpTarget();
            return;
        }
        LDA AZ.opcode
        LDY AZ.bitBr
        shortBranch();
    }

    // X = the branch's number, A = its opcode, Y = 1 for a bit branch (its zero page byte in
    // AZ.zpv), AZ.target = its label: the branch, its offset filled in once the label is known.
    shortBranch()
    {
        STA AZ.opcode
        PHY
        LDA #2                                // where it branches from: after it
        CPY #0
        if (NZ) { LDA #3 }
        CLC
        ADC AZ.pcL
        STA AZ.brFromLo, X
        LDA AZ.pcH
        ADC #0
        STA AZ.brFromHi, X
        LDA AZ.target
        STA AZ.brLabel, X
        LDA AZ.opcode
        node();
        PLY
        if (NZ)
        {
            LDA AZ.zpv
            byte();
        }
        offset();
    }

    // ---- statements ----

    block()
    {
        LDA # Store.Tk.LBrace
        Store.Expect();
        INC AZ.depth
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            CMP # Store.Tk.Eof
            if (Z) { Driver.Syntax(); }
            statement();
        }
        DEC AZ.depth
        Store.Advance();
    }

    statement()
    {
        Store.Kind();
        CMP # Store.Tk.LBrace
        if (Z) { block(); return; }
        CMP # Store.Tk.Semi
        if (Z) { Store.Advance(); return; }
        CMP # Store.Tk.Id
        if (NC) { Driver.Syntax(); }
        Store.IsStatementKw();
        if (NZ) { keywordStatement(); return; }
        plainStatement();
    }

    // A statement that is a label, an instruction or a call.
    plainStatement()
    {
        Store.IdFirst();
        STA AZ.t3                             // its parts
        LDA #1
        Store.PeekKind();
        CMP # Store.Tk.LParen
        if (Z)
        {
            // "Name ( )" is a call, even of a mnemonic's name
            LDA #2
            Store.PeekKind();
            CMP # Store.Tk.RParen
            if (Z) { call(); return; }
            LDA # Store.Tk.LParen
        }
        LDX AZ.t3
        CPX #1
        if (Z)
        {
            // a label?
            CMP # Store.Tk.Colon
            if (Z)
            {
                userLabel();                  // AZ.name (IdFirst): A = its number
                LDX # Opt.Item.UserLabel
                placeAs();
                Store.Advance();
                Store.Advance();              // ':'
                return;
            }
            // an instruction?
            PHA
            Names.Mnemonic();
            if (NZ)
            {
                PLA
                instruction();
                return;
            }
            PLA
        }
        CMP # Store.Tk.LParen
        if (Z) { call(); return; }
        Driver.Syntax();
    }

    // A statement that starts with a keyword (if ... continue).
    keywordStatement()
    {
        LDA # Names.Kw.If
        Store.IsKw();
        if (Z) { ifStatement(); return; }
        LDA # Names.Kw.Loop
        Store.IsKw();
        if (Z) { loopStatement(); return; }
        LDA # Names.Kw.Switch
        Store.IsKw();
        if (Z) { switchStatement(); return; }
        LDA # Names.Kw.Return
        Store.IsKw();
        if (Z)
        {
            Store.Advance();
            LDA # Store.Tk.Semi
            Store.Expect();
#ifdef MKU
            Writer.Return();                  // not in an inline method
#endif
            returnNode();
            return;
        }
        LDA # Names.Kw.Break
        Store.IsKw();
        if (Z)
        {
            LDX #1
            breakOrContinue();
            return;
        }
        LDA # Names.Kw.Continue
        Store.IsKw();
        if (Z)
        {
            LDX #0
            breakOrContinue();
            return;
        }
        plainStatement();                     // else, case, default: not here
    }

    // X = 1 for break, 0 for continue
    breakOrContinue()
    {
        PHX
        Store.Advance();
        LDA # Store.Tk.Semi
        Store.Expect();
        PLX
        LDY AZ.loopSP
        if (Z)
        {
            LDA #(msgNoLoop % 256)
            LDY #(msgNoLoop / 256)
            Driver.FailAY();
        }
        CPX #0
        if (NZ) { LDA AZ.loopBreak-1, Y }
        else    { LDA AZ.loopCont-1, Y }
        jump();
    }

    // AZ.name = a label's name: Out: A = its number (a new one the first time).
    userLabel()
    {
        LDX #0
        loop
        {
            CPX AZ.nUser
            if (Z) { break; }
            LDA AZ.userName, X
            CMP AZ.nameL
            if (Z)
            {
                LDA AZ.userNameH, X
                CMP AZ.nameH
                if (Z)
                {
                    LDA AZ.userId, X
                    return;
                }
            }
            INX
        }
        CPX #64
        if (Z)
        {
            LDA #(msgLabels % 256)            // AZ.userId's room
            LDY #(msgLabels / 256)
            Driver.FailAY();
        }
        LDA AZ.nameL
        STA AZ.userName, X
        LDA AZ.nameH
        STA AZ.userNameH, X
        PHX
        newLabel();
        PLX
        STA AZ.userId, X
        INC AZ.nUser
    }

    // Name(); : JSR, or the body of an inline method
    call()
    {
        Expr.Find();
        if (NC) { notMethod(); }
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Method
        if (NZ) { notMethod(); }
        Store.Parens();
        LDA # Store.Tk.Semi
        Store.Expect();
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND # Names.Flag.Inline
        if (NZ)
        {
            inlineBody();
            return;
        }
        MethodUsed();
        LDA # Opt.Item.Call
        Opt.Node();
        LDX #0x20                            // JSR
        if (C)
        {
            if (MI) { return; }
            AND # Opt.Tail
            if (NZ) { LDX #0x4C }            // JMP: a tail call
        }
        PHX
        TXA
        node();
        PLA
        CMP #0x20
        if (Z)
        {
            LDA #1
            STA AZ.lastCall
        }
        LDY # Names.dValue
        LDA [AZ.decl], Y
        PHA
        INY
        LDA [AZ.decl], Y
        TAX
        PLA
        PHX
        byte();
        PLA
        byte();
#ifdef MKU
        Writer.Call();                        // a relocation: the method called
#endif
    }

    notMethod()
    {
        LDA #(msgNotMethod % 256)
        LDY #(msgNotMethod / 256)
        Driver.FailIdAY();
    }

    // AZ.decl = an inline method: its body here, in its own unit, outside any loop
    inlineBody()
    {
#ifdef MKU
        Writer.Folded();                      // mku: the image depends on its unit
#endif
        prebuilt();                           // pre-built: its bytes here
        if (NZ)
        {
            LDA #0
            Opt.Code();                       // other code
            markUses();
            emitBody();
            LDY #2
            LDA [AZ.p], Y
            CLC
            ADC AZ.nodes
            STA AZ.nodes
            STZ AZ.lastCall
            return;
        }
        Expr.SaveCursor();
        LDA AZ.loopSP
        PHA
        LDA AZ.depth
        PHA
        STZ AZ.loopSP
        Expr.Enter();
        INC AZ.inlineD
        block();
        PLA
        STA AZ.depth
        PLA
        STA AZ.loopSP
        Expr.RestoreCursor();
        DEC AZ.inlineD                        // (not last: RestoreCursor must not be a tail call)
        STZ AZ.lastCall
    }

    // the condition codes (Names.Kw.Z .. NV order) and the branch taken when each holds
    const byte[] conditionBranch = {
        0xF0,   // Z  BEQ
        0xD0,   // NZ BNE
        0xB0,   // C  BCS
        0x90,   // NC BCC
        0x30,   // MI BMI
        0x10,   // PL BPL
        0x70,   // V  BVS
        0x50,   // NV BVC
    };

    // Past the keyword and its '(', at a name: Out: AZ.name = its first part, A = its parts.
    parenName()
    {
        Store.Advance();
        LDA # Store.Tk.LParen
        Store.Expect();
        Store.Kind();
        CMP # Store.Tk.Id
        if (NC) { Driver.Syntax(); }
        Store.IdFirst();
    }

    ifStatement()
    {
        STZ AZ.bitBr                          // 1: a bit branch
        parenName();
        // BBSn / BBRn zp?
        Names.Mnemonic();
        if (NZ)
        {
            LDA # OpTable.Mode.ZeroPageRelative
            OpTable.Lookup();
            if (C)
            {
                EOR #0x80                     // skip when the condition does not hold
                PHA
                Store.Advance();
                LDA # Store.Tk.Comma
                Store.Expect();
                Expr.Eval();
#ifdef MKU
                Writer.NoAddress();                // not an address here
#endif
                LDA AZ.val0
                STA AZ.zpv
                LDA #1
                STA AZ.bitBr
                PLA
                ifThen();
                return;
            }
        }
        LDX #0
        loop
        {
            STX AZ.kwi
            TXA
            CLC
            ADC # Names.Kw.Z
            Names.Is();
            if (Z) { break; }
            LDX AZ.kwi
            INX
            CPX #8
            if (Z) { Driver.Syntax(); }
        }
        LDX AZ.kwi
        LDA conditionBranch, X
        EOR #0x20                             // skip when the condition does not hold
        PHA
        Store.Advance();
        PLA
        ifThen();
    }

    // A = the branch that skips the block (AZ.bitBr, AZ.zpv for a bit branch); at ')'
    ifThen()
    {
        PHA
        LDA AZ.bitBr
        PHA
        LDA AZ.zpv
        PHA
        LDA # Store.Tk.RParen
        Store.Expect();
        newLabel();
        STA AZ.target
        PLA
        STA AZ.zpv
        PLA
        STA AZ.bitBr
        PLA
        LDX AZ.target
        PHX                                   // next
        branch();
        block();
        LDA # Names.Kw.Else
        Store.IsKw();
        if (Z)
        {
            Store.Advance();
            newLabel();                       // end
            PHA
            jump();
            PLA
            PLX
            PHA                               // end stays
            TXA
            place();                          // next
            LDA # Names.Kw.If
            Store.IsKw();
            if (Z) { ifStatement(); }
            else   { block(); }
            PLA
            place();                          // end
            return;
        }
        PLA
        place();                              // next
    }

    loopStatement()
    {
        Store.Advance();
        newLabel();
        PHA                                   // continue
        place();
        newLabel();                           // break
        LDX AZ.loopSP
        STA AZ.loopBreak, X
        PLA
        STA AZ.loopCont, X
        INC AZ.loopSP
        block();
        DEC AZ.loopSP
        LDX AZ.loopSP
        LDA AZ.loopBreak, X
        PHA
        LDA AZ.loopCont, X
        jump();
        PLA
        place();
    }

    // switch (A|X|Y) { case v: [case w:] { } ... default: { } }: compares and branches; a
    // switch that the IDE would make a jump table is refused.
    switchStatement()
    {
        parenName();
        LDA #0xC9                             // CMP #
        STA AZ.t1
        LDA # Names.Kw.A
        Names.Is();
        if (NZ)
        {
            LDA #0xE0                         // CPX #
            STA AZ.t1
            LDA # Names.Kw.X
            Names.Is();
            if (NZ)
            {
                LDA #0xC0                     // CPY #
                STA AZ.t1
                LDA # Names.Kw.Y
                Names.Is();
                if (NZ) { Driver.Syntax(); }
            }
        }
        Store.Advance();
        LDA # Store.Tk.RParen
        Store.Expect();
        LDA # Store.Tk.LBrace
        Store.Expect();
        // a table candidate: X or Y, not inline, every case one call, > 8 cases, a default
        // that is one call, and nothing after the switch
        LDA AZ.t1
        CMP #0xC9
        if (Z) { LDA #0 }
        else
        {
            LDA AZ.inlineD
            if (Z) { LDA #1 } else { LDA #0 }
        }
        PHA                                   // [5] candidate
        LDA #0
        PHA                                   // [4] cases
        PHA                                   // [3] default is one call
        LDA AZ.t1
        PHA                                   // [2] compare
        newLabel();
        PHA                                   // [1] end
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            LDA # Names.Kw.Case
            Store.IsKw();
            if (Z)
            {
                newLabel();
                PHA                           // match
                newLabel();
                PHA                           // next
                loop
                {
                    LDA # Names.Kw.Case
                    Store.IsKw();
                    if (NZ) { break; }
                    Store.Advance();
                    Expr.Eval();
#ifdef MKU
                    Writer.NoAddress();                // not an address here
#endif
                    LDA # Store.Tk.Colon
                    Store.Expect();
                    TSX
                    LDA 0x0104, X             // compare
                    Opt.Code();
                    node();
                    LDA AZ.val0
                    byte();
                    TSX
                    LDA 0x0102, X             // match
                    STA AZ.target
                    STZ AZ.bitBr
                    LDA #0xF0                 // BEQ
                    branch();
                    TSX
                    INC 0x0106, X             // cases
                }
                TSX
                LDA 0x0101, X                 // next
                jump();
                TSX
                LDA 0x0102, X                 // match
                place();
                caseBlock();                  // C set if one call
                if (NC)
                {
                    TSX
                    LDA #0
                    STA 0x0107, X             // not a table
                }
                TSX
                LDA 0x0103, X                 // end
                jump();
                PLA
                place();                      // next
                PLA                           // match
                continue;
            }
            LDA # Names.Kw.Default
            Store.IsKw();
            if (NZ)
            {
                LDA #(msgCase % 256)
                LDY #(msgCase / 256)
                Driver.FailAY();
            }
            Store.Advance();
            LDA # Store.Tk.Colon
            Store.Expect();
            caseBlock();
            LDA #0
            ROL A
            TSX
            STA 0x0103, X                     // default is one call
        }
        Store.Advance();                      // '}'
        PLA
        place();                              // end
        PLA                                   // compare
        PLA
        STA AZ.t0                             // default one call
        PLA
        STA AZ.t1                             // cases
        PLA                                   // candidate
        if (Z) { return; }
        LDA AZ.t0
        if (Z) { return; }
        LDA AZ.t1
        CMP #9
        if (NC) { return; }
        // nothing after it?
        Store.Kind();
        CMP # Store.Tk.RBrace
        if (Z)
        {
            LDA AZ.depth
            CMP #1
            if (Z) { tableError(); }
        }
        LDA # Names.Kw.Return
        Store.IsKw();
        if (Z) { tableError(); }
    }

    tableError()
    {
        LDA #(msgTable % 256)
        LDY #(msgTable / 256)
        Driver.FailAY();
    }

    // A case's block. Out: C set if it is exactly one call.
    caseBlock()
    {
        LDA AZ.nodes
        PHA
        block();
        PLA
        CLC
        ADC #1
        CMP AZ.nodes
        if (NZ) { CLC return; }
        LDA AZ.lastCall
        if (Z) { CLC return; }
        SEC
    }

    // ---- instructions ----

    // An instruction: AZ.name = its mnemonic's entry, AZ.opRec = its record (Names.Mnemonic).
    instruction()
    {
        // JMP, BIT and BRA by their record's first opcode (no other record starts with it)
        STZ AZ.isJmp
        STZ AZ.isBra
        LDY #3
        LDA [AZ.opRec], Y
        CMP #0x4C                             // JMP
        if (Z) { INC AZ.isJmp }
        CMP #0x80                             // BRA
        if (Z) { INC AZ.isBra }
        CMP #0x89                             // BIT
        PHP
        Store.Advance();
        PLP
        if (Z)
        {
            // BIT ZP.EmulatorPCL is dropped in a RELEASE build
            releaseTrace();
            if (C) { return; }
        }
        // a mnemonic with one mode: relative, bit branch or implied are decided by it
        OpTable.Modes();                      // A = how many, X = the list
        CMP #1
        if (Z)
        {
            LDA OpTable.modeLists+1, X        // the mode
            CMP # OpTable.Mode.Relative
            if (Z)
            {
                OpTable.Lookup();             // the opcode
                STZ AZ.bitBr
                branchOperand();
                return;
            }
            CMP # OpTable.Mode.ZeroPageRelative
            if (Z)
            {
                OpTable.Lookup();
                PHA
                Expr.Eval();
#ifdef MKU
                Writer.NoAddress();                // not an address here
#endif
                LDA AZ.val0
                STA AZ.zpv
                LDA # Store.Tk.Comma
                Store.Expect();
                LDA #1
                STA AZ.bitBr
                PLA
                branchOperand();
                return;
            }
            CMP # OpTable.Mode.Implied
            if (Z)
            {
                OpTable.Lookup();
                LDX Opt.mode              // other code, while the list is recorded
                DEX
                if (Z) { Opt.Implied(); }
                node();
                return;
            }
        }
        else
        {
            // modes are in increasing order: Accumulator, if there, is the first
            LDA OpTable.modeLists+1, X
            CMP # OpTable.Mode.Accumulator
            if (Z)
            {
                LDA # Names.Kw.A
                Store.IsKw();
                if (Z)
                {
                    Store.Advance();
                    LDA # OpTable.Mode.Accumulator
                    emit();
                    return;
                }
            }
        }
        Store.Kind();
        CMP # Store.Tk.Hash
        if (Z)
        {
            Store.Advance();
            Expr.Eval();
            LDA # OpTable.Mode.Immediate
            emit();
            return;
        }
        CMP # Store.Tk.LBracket
        if (Z)
        {
            Store.Advance();
            Expr.Eval();
            LDA # Store.Tk.RBracket
            Store.Accept();
            if (C)
            {
                LDA # Store.Tk.Comma
                Store.Accept();
                if (C)
                {
                    Store.Advance();          // Y
                    LDA # OpTable.Mode.ZeroPageIndirectY
                    emit();
                    return;
                }
                LDA AZ.isJmp
                if (NZ) { LDA # OpTable.Mode.Indirect }
                else    { LDA # OpTable.Mode.ZeroPageIndirect }
                emit();
                return;
            }
            LDA # Store.Tk.Comma
            Store.Expect();
            Store.Advance();                  // X
            LDA # Store.Tk.RBracket
            Store.Expect();
            LDA AZ.isJmp
            if (NZ) { LDA # OpTable.Mode.IndirectX }
            else    { LDA # OpTable.Mode.ZeroPageIndirectX }
            emit();
            return;
        }
        operandFollows();
        if (C)
        {
            // JMP label (a name that is nothing else)
            LDA AZ.isJmp
            if (NZ)
            {
                Store.Kind();
                CMP # Store.Tk.Id
                if (C)
                {
                    Store.IdFirst();
                    CMP #1
                    if (Z)
                    {
                        Expr.Find();
                        if (NC)
                        {
                            Store.IdFirst();
                            userLabel();
                            PHA
                            Store.Advance();
                            PLA
                            longJump();
                            return;
                        }
                    }
                }
            }
            Expr.Eval();
            STZ AZ.index                      // 0, 1 X, 2 Y
            LDA # Store.Tk.Comma
            Store.Accept();
            if (C)
            {
                LDA # Names.Kw.X
                Store.IsKw();
                if (Z) { LDA #1 } else { LDA #2 }
                STA AZ.index
                Store.Advance();
            }
            // zero page when the value is known (no address in it) and below 0x100, and the
            // instruction has that mode
            LDA AZ.vflags
            AND #1
            if (Z)
            {
                LDA AZ.val1
                ORA AZ.val2
                ORA AZ.val3
                if (Z)
                {
                    LDX AZ.index
                    LDA zpModes, X
                    PHA
                    OpTable.Lookup();
                    PLA
                    if (C) { emit(); return; }
                }
            }
            LDX AZ.index
            LDA absModes, X
            PHA
            OpTable.Lookup();
            PLA
            if (C) { emit(); return; }
            LDX AZ.index
            LDA zpModes, X
            emit();
            return;
        }
        LDA # OpTable.Mode.Accumulator
        emit();
    }

    const byte[] zpModes = { OpTable.Mode.ZeroPage, OpTable.Mode.ZeroPageX, OpTable.Mode.ZeroPageY };
    const byte[] absModes = { OpTable.Mode.Absolute, OpTable.Mode.AbsoluteX, OpTable.Mode.AbsoluteY };

    // A = mode: the opcode and the operand (AZ.val) for it
    emit()
    {
        STA AZ.mode
        OpTable.Lookup();
        if (NC)
        {
            LDA #(msgMode % 256)
            LDY #(msgMode / 256)
            Driver.FailAY();
        }
        LDX Opt.mode                      // other code, while the list is recorded
        DEX
        if (Z)
        {
            LDX AZ.isJmp                      // (JMP ends it)
            if (Z) { Opt.Code(); } else { Opt.Term(); }
        }
        node();
        LDA AZ.mode
        CMP #(OpTable.Mode.Accumulator + 1)   // Implied, Accumulator: no operand
        if (NC) { return; }
        LDA AZ.val0
        byte();
        // Absolute, AbsoluteX, AbsoluteY, Indirect, IndirectX (6-10): the high byte too
        LDA AZ.mode
        SEC
        SBC # OpTable.Mode.Absolute
        CMP #(OpTable.Mode.IndirectX - OpTable.Mode.Absolute + 1)
#ifdef MKU
        if (C)
        {
            LDX #1
            Writer.Operand();                 // a relocation, if it is an address's byte
            return;
        }
        LDA AZ.val1
        byte();
        LDX #2
        Writer.Operand();
#else
        if (C) { return; }
        LDA AZ.val1
        byte();
#endif
    }

    // In a RELEASE build, "BIT ZP.EmulatorPCL" is dropped. Out: C set if it was.
    releaseTrace()
    {
        LDA # Names.Kw.Release
        Names.KwName();
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
        if (Z) { CLC return; }
        Store.Kind();
        CMP # Store.Tk.Id
        if (NC) { CLC return; }
        Store.IdFirst();
        CMP #2
        if (NZ) { CLC return; }
        LDA # Names.Kw.ZP
        Names.Is();
        if (NZ) { CLC return; }
        LDA #1
        Store.IdPart();
        LDA # Names.Kw.EmulatorPCL
        Names.Is();
        if (NZ) { CLC return; }
        Store.Advance();
        SEC
    }

    // Out: C set if an operand follows the mnemonic (as the IDE's OperandFollows).
    operandFollows()
    {
        Store.Kind();
        CMP # Store.Tk.Byte
        if (Z) { SEC return; }
        CMP # Store.Tk.Num
        if (Z) { SEC return; }
        CMP # Store.Tk.LParen
        if (Z) { SEC return; }
        CMP # Store.Tk.Minus
        if (Z) { SEC return; }
        CMP # Store.Tk.Tilde
        if (Z) { SEC return; }
        CMP # Store.Tk.Id
        if (NC) { CLC return; }
        // not a keyword that starts a statement
        Store.IsStatementKw();
        if (NZ) { CLC return; }
        // not a call or a label
        LDA #1
        Store.PeekKind();
        CMP # Store.Tk.Colon
        if (Z) { CLC return; }
        CMP # Store.Tk.LParen
        if (Z)
        {
            LDA #2
            Store.PeekKind();
            CMP # Store.Tk.RParen
            if (Z) { CLC return; }
        }
        // a mnemonic that is not also a declared name starts the next instruction
        Store.IdFirst();
        CMP #1
        if (Z)
        {
            LDY # Names.oFlags                // a mnemonic (AZ.opRec is kept)
            LDA [AZ.name], Y
            AND # Names.IsMnemonic
            if (NZ)
            {
                Expr.Find();
                if (NC) { CLC return; }
            }
        }
        SEC
    }

    // A branch's operand: +n / -n / n (an offset as written), or a label. AZ.isBra = 1 for BRA,
    // AZ.bitBr = 1 for BBR/BBS (AZ.zpv), A = the opcode.
    branchOperand()
    {
        STA AZ.opcode
        Store.Kind();
        CMP # Store.Tk.Id
        if (C)
        {
            Store.IdFirst();
            userLabel();
            STA AZ.target
            Store.Advance();
            LDA AZ.isBra
            if (NZ)
            {
                LDA AZ.target
                jump();
                return;
            }
            LDA AZ.opcode
            branch();
            return;
        }
        // an offset as written
        STZ AZ.neg
        Store.Kind();
        CMP # Store.Tk.Minus
        if (Z) { LDA #1 STA AZ.neg Store.Advance(); }
        else
        {
            CMP # Store.Tk.Plus
            if (Z) { Store.Advance(); }
        }
        LDA AZ.opcode
        PHA
        Expr.Eval();
        PLA
        STA AZ.opcode
        LDA AZ.neg
        if (NZ) { Expr.negate(); }
        Opt.Raw();
        LDA AZ.opcode
        node();
        LDA AZ.bitBr
        if (NZ)
        {
            LDA AZ.zpv
            byte();
        }
        LDA AZ.val0
        byte();
    }
#ifndef MKU
    overlay 0;
#endif
}

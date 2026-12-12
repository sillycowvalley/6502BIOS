unit Gen
{
    friend Asm, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen;

    // Compiles methods into 65C02S code, as the IDE's MethodCompiler and Linker do without the
    // optimiser (AssemblerOptions.Optimise = false): every used method in order of first use,
    // each ending with its own RTS; then the data in order of first use. A method is compiled
    // in passes: while sizing, branches and jumps start short and grow (an inverted branch over
    // a JMP, or BRA to JMP) when their label is out of reach, until nothing grows; then once
    // more to write the bytes.

    enum Pass
    {
        Sizing   = 0,
        Emitting = 1,
    }

    const string msgNoHopper = "where is Hopper()?\n";
    const string msgNoApplet = "only BIOS applets (HOPPER_BIOS_APPLET) are assembled\n";
    const string msgTooBig   = "the program is too big\n";
    const string msgTable    = "switch jump tables are not supported\n";
    const string msgNoLoop   = "break or continue outside a loop\n";
    const string msgNotMethod = "not a method: ";
    const string msgMode     = "no such addressing mode\n";
    const string msgLabels   = "too many labels in a method\n";
    const string msgCase     = "'case' or 'default' expected\n";

    // ---- the used lists ----

    // AZ.decl is a method whose code or address is used: it is assembled (an inline one is not).
    MethodUsed()
    {
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND #(Names.Flag.Used | Names.Flag.Inline)
        if (NZ) { return; }
        LDA [AZ.decl], Y
        ORA # Names.Flag.Used
        STA [AZ.decl], Y
        LDX AZ.nUsedM
        LDA AZ.declL
        STA AZ.usedMLo, X
        LDA AZ.declH
        STA AZ.usedMHi, X
        INC AZ.nUsedM
    }

    // AZ.decl is a string or array whose address is used: it is placed.
    DataUsed()
    {
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND # Names.Flag.Used
        if (NZ) { return; }
        LDA [AZ.decl], Y
        ORA # Names.Flag.Used
        STA [AZ.decl], Y
        LDX AZ.nUsedD
        LDA AZ.declL
        STA AZ.usedDLo, X
        LDA AZ.declH
        STA AZ.usedDHi, X
        INC AZ.nUsedD
    }

    // ---- the whole program ----

    // Out: the program written to the output file (AZ.outPath) or a message.
    Run()
    {
        // an applet only
        LDA # Names.Kw.Applet
        ASL A
        TAX
        LDA AZ.keywords, X
        STA AZ.nameL
        LDA AZ.keywords+1, X
        STA AZ.nameH
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
        if (Z)
        {
            LDA #(msgNoApplet % 256)
            STA ZP.STRL
            LDA #(msgNoApplet / 256)
            STA ZP.STRH
            Asm.Fail();
        }
        // Hopper() in the program
        LDA # Names.Kw.Hopper
        ASL A
        TAX
        LDA AZ.keywords, X
        STA AZ.nameL
        LDA AZ.keywords+1, X
        STA AZ.nameH
        Expr.firstDecl();
        loop
        {
            LDA AZ.declH
            if (Z)
            {
                LDA #(msgNoHopper % 256)
                STA ZP.STRL
                LDA #(msgNoHopper / 256)
                STA ZP.STRH
                Asm.Fail();
            }
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Method
            if (Z)
            {
                LDA AZ.progUnitL
                STA AZ.rL
                LDA AZ.progUnitH
                STA AZ.rH
                Expr.unitIsR();
                if (Z) { break; }
            }
            Expr.nextDecl();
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
                LDA AZ.usedDLo, X
                STA AZ.declL
                LDA AZ.usedDHi, X
                STA AZ.declH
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

    // The addresses: methods from 0x0B00 in order, then the data.
    layout()
    {
        STZ AZ.addrL
        LDA #0x0B
        STA AZ.addrH
        LDX #0
        loop
        {
            CPX AZ.nUsedM
            if (Z) { break; }
            LDA AZ.usedMLo, X
            STA AZ.declL
            LDA AZ.usedMHi, X
            STA AZ.declH
            placeDecl();
            INX
        }
        LDX #0
        loop
        {
            CPX AZ.nUsedD
            if (Z) { break; }
            LDA AZ.usedDLo, X
            STA AZ.declL
            LDA AZ.usedDHi, X
            STA AZ.declH
            placeDecl();
            INX
        }
        LDA AZ.addrL
        STA AZ.endAddrL
        LDA AZ.addrH
        STA AZ.endAddrH
        // a BIOS file holds at most 32767 bytes: the end may be 0x8AFF
        CMP #0x8B
        if (C)
        {
            LDA #(msgTooBig % 256)
            STA ZP.STRL
            LDA #(msgTooBig / 256)
            STA ZP.STRH
            Asm.Fail();
        }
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

    // Writes the code and the data.
    emitAll()
    {
        Asm.OpenOutput();
        STZ AZ.t0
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
            PLA
            STA AZ.t0
            INC AZ.t0
        }
        STZ AZ.t1
        loop
        {
            LDA AZ.t1
            CMP AZ.nUsedD
            if (Z) { break; }
            PHA
            TAX
            LDA AZ.usedDLo, X
            STA AZ.declL
            LDA AZ.usedDHi, X
            STA AZ.declH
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
            INC AZ.t1
        }
        Asm.CloseOutput();
    }

    // AZ.decl = a string: its characters (the strings joined by '+') and a 0
    stringBytes()
    {
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.tokL
        INY
        LDA [AZ.decl], Y
        STA AZ.tokH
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
                Asm.OutByte();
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
        Asm.OutByte();
    }

    // AZ.decl = an array: evaluates its elements in its unit (writing them when AZ.pass is
    // Emitting; a string element gives its characters)
    arrayElements()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Array
        if (NZ) { return; }
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        LDY # Names.dUnit
        LDA [AZ.decl], Y
        STA AZ.unitL
        INY
        LDA [AZ.decl], Y
        STA AZ.unitH
        LDY # Names.dState
        LDA [AZ.decl], Y
        STA AZ.t3                             // Flag.Words
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.tokL
        INY
        LDA [AZ.decl], Y
        STA AZ.tokH
        LDY # Names.dFile
        LDA [AZ.decl], Y
        STA AZ.file
        INY
        LDA [AZ.decl], Y
        STA AZ.lineL
        INY
        LDA [AZ.decl], Y
        STA AZ.lineH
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
        Asm.OutByte();
        LDA AZ.t3
        AND # Names.Flag.Words
        if (Z) { return; }
        LDA AZ.val1
        Asm.OutByte();
    }

    // ---- one method ----

    // Sizes AZ.method: passes until no branch grows. Out: AZ.pc = its size.
    size()
    {
        LDX #0
        loop
        {
            STZ AZ.brLong, X
            INX
            if (Z) { break; }
        }
        loop
        {
            LDA # Pass.Sizing
            STA AZ.pass
            body();
            STZ AZ.changed
            relax();
            LDA AZ.changed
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
        LDY # Names.dUnit
        LDA [AZ.method], Y
        STA AZ.unitL
        INY
        LDA [AZ.method], Y
        STA AZ.unitH
        LDY # Names.dTok
        LDA [AZ.method], Y
        STA AZ.tokL
        INY
        LDA [AZ.method], Y
        STA AZ.tokH
        LDY # Names.dFile
        LDA [AZ.method], Y
        STA AZ.file
        LDY # Names.dExtra
        LDA [AZ.method], Y
        STA AZ.lineL
        INY
        LDA [AZ.method], Y
        STA AZ.lineH
        STZ AZ.pcL
        STZ AZ.pcH
        STZ AZ.nLabels
        STZ AZ.nBranch
        STZ AZ.depth
        STZ AZ.loopSP
        STZ AZ.nUser
        STZ AZ.inlineD
        block();
        LDA #0x60                            // RTS
        node();
    }

    // ---- bytes and nodes ----

    // A = a byte of code
    byte()
    {
        LDX AZ.pass
        if (NZ)
        {
            Asm.OutByte();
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
            STA ZP.STRL
            LDA #(msgLabels / 256)
            STA ZP.STRH
            Asm.Fail();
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
        // short: remember where it branches from
        CLC
        LDA AZ.pcL
        ADC #2
        STA AZ.brFromLo, X
        LDA AZ.pcH
        ADC #0
        STA AZ.brFromHi, X
        LDA AZ.target
        STA AZ.brLabel, X
        LDA #0x80
        node();
        offset();
    }

    // A = label: JMP (a 'JMP label' written in the source: always long)
    longJump()
    {
        STA AZ.target
        LDA #0x4C
        node();
        jumpTarget();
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
        CLC
        LDA AZ.pcL
        ADC #2
        LDY AZ.bitBr
        if (NZ) { INC A }
        STA AZ.brFromLo, X
        LDA AZ.pcH
        ADC #0
        STA AZ.brFromHi, X
        LDA AZ.target
        STA AZ.brLabel, X
        LDA AZ.opcode
        node();
        LDA AZ.bitBr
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
            if (Z) { Asm.Syntax(); }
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
        if (NZ) { Asm.Syntax(); }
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
            LDA #1
            Store.PeekMore();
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
                Store.IdFirst();
                userLabel();                  // A = its number
                place();
                Store.Advance();
                Store.Advance();              // ':'
                return;
            }
            // an instruction?
            PHA
            Store.IdFirst();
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
        Asm.Syntax();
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
            LDA #0x60
            node();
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
            STA ZP.STRL
            LDA #(msgNoLoop / 256)
            STA ZP.STRH
            Asm.Fail();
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
        Store.Advance();
        LDA # Store.Tk.LParen
        Store.Expect();
        LDA # Store.Tk.RParen
        Store.Expect();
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
        LDA #0x20                            // JSR
        node();
        LDA #1
        STA AZ.lastCall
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
    }

    notMethod()
    {
        LDA #(msgNotMethod % 256)
        STA ZP.STRL
        LDA #(msgNotMethod / 256)
        STA ZP.STRH
        Asm.Where();
        Print.String();
        Expr.printId();
        Print.NewLine();
        Asm.Stop();
    }

    // AZ.decl = an inline method: its body here, in its own unit, outside any loop
    inlineBody()
    {
        LDA AZ.tokL
        PHA
        LDA AZ.tokH
        PHA
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        LDA AZ.lineL
        PHA
        LDA AZ.lineH
        PHA
        LDA AZ.file
        PHA
        LDA AZ.loopSP
        PHA
        LDA AZ.depth
        PHA
        STZ AZ.loopSP
        LDY # Names.dUnit
        LDA [AZ.decl], Y
        STA AZ.unitL
        INY
        LDA [AZ.decl], Y
        STA AZ.unitH
        LDY # Names.dTok
        LDA [AZ.decl], Y
        STA AZ.tokL
        INY
        LDA [AZ.decl], Y
        STA AZ.tokH
        LDY # Names.dFile
        LDA [AZ.decl], Y
        STA AZ.file
        LDY # Names.dExtra
        LDA [AZ.decl], Y
        STA AZ.lineL
        INY
        LDA [AZ.decl], Y
        STA AZ.lineH
        INC AZ.inlineD
        block();
        DEC AZ.inlineD
        STZ AZ.lastCall
        PLA
        STA AZ.depth
        PLA
        STA AZ.loopSP
        PLA
        STA AZ.file
        PLA
        STA AZ.lineH
        PLA
        STA AZ.lineL
        PLA
        STA AZ.unitH
        PLA
        STA AZ.unitL
        PLA
        STA AZ.tokH
        PLA
        STA AZ.tokL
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

    ifStatement()
    {
        Store.Advance();
        LDA # Store.Tk.LParen
        Store.Expect();
        Store.Kind();
        CMP # Store.Tk.Id
        if (NZ) { Asm.Syntax(); }
        STZ AZ.bitBr                          // 1: a bit branch
        Store.IdFirst();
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
            if (Z) { Asm.Syntax(); }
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
        Store.Advance();
        LDA # Store.Tk.LParen
        Store.Expect();
        Store.Kind();
        CMP # Store.Tk.Id
        if (NZ) { Asm.Syntax(); }
        Store.IdFirst();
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
                if (NZ) { Asm.Syntax(); }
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
                    LDA # Store.Tk.Colon
                    Store.Expect();
                    TSX
                    LDA 0x0104, X             // compare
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
                STA ZP.STRL
                LDA #(msgCase / 256)
                STA ZP.STRH
                Asm.Fail();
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
        STA ZP.STRL
        LDA #(msgTable / 256)
        STA ZP.STRH
        Asm.Fail();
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
        STZ AZ.isJmp
        STZ AZ.isBra
        STZ AZ.t3                             // BIT
        LDY #1                                // the mnemonic's second letter tells
        LDA [AZ.opRec], Y
        CMP #'M'
        if (Z)
        {
            LDA # Names.Kw.Jmp
            Names.Is();
            if (Z) { INC AZ.isJmp }
        }
        else
        {
            CMP #'I'
            if (Z)
            {
                LDA # Names.Kw.Bit
                Names.Is();
                if (Z) { INC AZ.t3 }
            }
            else
            {
                CMP #'R'
                if (Z)
                {
                    LDA # Names.Kw.Bra
                    Names.Is();
                    if (Z) { INC AZ.isBra }
                }
            }
        }
        LDA AZ.t3
        PHA
        Store.Advance();
        PLA
        if (NZ)
        {
            // BIT ZP.EmulatorPCL is dropped in a RELEASE build
            releaseTrace();
            if (C) { return; }
        }
        // a mnemonic with one mode: relative, bit branch or implied are decided by it
        LDY #4
        LDA [AZ.opRec], Y                     // how many modes
        CMP #1
        if (Z)
        {
            INY
            LDA [AZ.opRec], Y                 // the mode
            INY
            CMP # OpTable.Mode.Relative
            if (Z)
            {
                LDA [AZ.opRec], Y             // the opcode
                STZ AZ.bitBr
                branchOperand();
                return;
            }
            CMP # OpTable.Mode.ZeroPageRelative
            if (Z)
            {
                LDA [AZ.opRec], Y
                PHA
                Expr.Eval();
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
                LDA [AZ.opRec], Y
                node();
                return;
            }
        }
        else
        {
            // modes are in increasing order: Accumulator, if there, is the first
            INY
            LDA [AZ.opRec], Y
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
                if (Z)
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
            STA ZP.STRL
            LDA #(msgMode / 256)
            STA ZP.STRH
            Asm.Fail();
        }
        node();
        LDA AZ.mode
        CMP # OpTable.Mode.Accumulator
        if (Z) { return; }
        CMP # OpTable.Mode.Implied
        if (Z) { return; }
        LDA AZ.val0
        byte();
        LDA AZ.mode
        CMP # OpTable.Mode.Absolute
        if (Z) { LDA AZ.val1 byte(); return; }
        CMP # OpTable.Mode.AbsoluteX
        if (Z) { LDA AZ.val1 byte(); return; }
        CMP # OpTable.Mode.AbsoluteY
        if (Z) { LDA AZ.val1 byte(); return; }
        CMP # OpTable.Mode.Indirect
        if (Z) { LDA AZ.val1 byte(); return; }
        CMP # OpTable.Mode.IndirectX
        if (Z) { LDA AZ.val1 byte(); return; }
    }

    // In a RELEASE build, "BIT ZP.EmulatorPCL" is dropped. Out: C set if it was.
    releaseTrace()
    {
        LDA # Names.Kw.Release
        ASL A
        TAX
        LDA AZ.keywords, X
        STA AZ.nameL
        LDA AZ.keywords+1, X
        STA AZ.nameH
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
        if (Z) { CLC return; }
        Store.Kind();
        CMP # Store.Tk.Id
        if (NZ) { CLC return; }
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
        if (NZ) { CLC return; }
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
            LDA #1
            Store.PeekMore();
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
        if (Z)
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
}

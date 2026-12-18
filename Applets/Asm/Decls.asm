unit Decls
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt, Exports;

    // The declaration pass: walks the token store once and makes a declaration for every unit,
    // constant, string, array, enum member and method (as the IDE's DeclarationParser does).

    const string msgUnit   = "'program' or 'unit' expected\n";
    const string msgDecl   = "declaration expected\n";
    const string msgTable  = "label tables are not supported\n";

    // The program's header: "at" (its expression's token, 0: none; its file and line) and "exports"
    const byte[] Header = { 0, 0, 0, 0, 0, 0, 0 };
    const byte hAtTok   = 0;
    const byte hAtFile  = 2;
    const byte hAtLine  = 3;
    const byte hExports = 5;
    const byte hCount   = 6;              // methods exported so far

    // an exporting program's own methods, in the order they are declared, go in AZ.usedM from
    // index 1 (Gen.Run assembles them all after Hopper: an overlay may call one the program does
    // not), and their names are reached (Reach)
    const byte maxExported = 127;
    const string msgExports = "too many methods to export\n";

    // the method just declared (AZ.decl, AZ.name), in the exporting program's own unit: noted
    exported()
    {
        LDA AZ.unitL
        CMP AZ.progUnitL
        if (NZ) { return; }
        LDA AZ.unitH
        CMP AZ.progUnitH
        if (NZ) { return; }
        LDY # Names.oFlags
        LDA [AZ.name], Y
        ORA # Names.Reached
        STA [AZ.name], Y
        LDX Header+hCount
        CPX #maxExported
        if (C)
        {
            LDA #(msgExports % 256)
            LDY #(msgExports / 256)
            Driver.FailAY();
        }
        INX
        STX Header+hCount
        LDA AZ.declL
        STA AZ.usedMLo, X
        LDA AZ.declH
        STA AZ.usedMHi, X
    }

    // Out: AZ.progUnit = the program's unit.
    Parse()
    {
        STZ AZ.progUnitL
        STZ AZ.progUnitH
        LDX #6
        loop
        {
            STZ Header, X
            DEX
            if (MI) { break; }
        }
        Store.Start();
        parseFile();
    }

    // At a File token: one file's unit (and the units it used, as they come).
    parseFile()
    {
        LDY #1
        LDA [AZ.tok], Y
        STA AZ.file
        STZ AZ.lineH
        LDA #1
        STA AZ.lineL
        LDA #2
        Store.addTok();
        Store.Skip();
        LDA # Names.Kw.Program
        Store.IsKw();
        if (Z)
        {
            LDA #1
            STA AZ.t0
        }
        else
        {
            LDA # Names.Kw.Unit
            Store.IsKw();
            if (NZ)
            {
                LDA #(msgUnit % 256)
                LDY #(msgUnit / 256)
                Driver.FailAY();
            }
            STZ AZ.t0
        }
        Store.Advance();
        expectName();                         // AZ.name
        LDA AZ.t0
        PHA
        LDA # Names.Kind.Unit
        Names.NewDecl();
        ownUnit();
        PLA
        if (NZ)
        {
            LDA AZ.declL
            STA AZ.progUnitL
            LDA AZ.declH
            STA AZ.progUnitH
        }
        Store.Advance();
        LDA # Names.Kw.Bank
        Store.IsKw();
        if (Z)
        {
#ifdef MKU
            Writer.Bank();                    // the unit mku builds must not be one
#endif
            Store.Advance();
        }
        // a program's "at origin" and "exports" (Docs/Asm.md: overlays)
        loop
        {
            LDA # Names.Kw.At
            Store.IsKw();
            if (Z)
            {
                Store.Advance();
                LDA AZ.tokL
                STA Header+hAtTok
                LDA AZ.tokH
                STA Header+hAtTok+1
                LDA AZ.file
                STA Header+hAtFile
                LDA AZ.lineL
                STA Header+hAtLine
                LDA AZ.lineH
                STA Header+hAtLine+1
                Expr.Skip();
                continue;
            }
            LDA # Names.Kw.Exports
            Store.IsKw();
            if (Z)
            {
                Store.Advance();
                LDA #1
                STA Header+hExports
                continue;
            }
            break;
        }
        LDA # Store.Tk.LBrace
        Store.Expect();
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            CMP # Store.Tk.File
            if (Z) { usedFile(); continue; }
            CMP # Store.Tk.Image
            if (Z) { usedImage(); continue; }
            member();
        }
        Store.Advance();                      // '}'
        // the file's end (a unit used after the closing brace would be odd, but is read)
        loop
        {
            Store.Kind();
            CMP # Store.Tk.Image
            if (Z) { usedImage(); continue; }
            CMP # Store.Tk.File
            if (NZ) { break; }
            usedFile();
        }
        Store.Kind();
        if (Z)
        {
            LDA #1
            Store.addTok();                   // past Eof
            Store.Skip();
        }
    }

    // At a File token: a unit the current one uses (the current unit is kept).
    usedFile()
    {
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        parseFile();
        PLA
        STA AZ.unitH
        PLA
        STA AZ.unitL
    }

    // The current token must be a one-part name: Out: AZ.name.
    expectName()
    {
        Store.Kind();
        CMP # Store.Tk.Id
        if (NC) { Driver.Syntax(); }
        Store.IdFirst();
    }

    member()
    {
        Store.Kind();
        CMP # Store.Tk.Id
        if (NC) { badMember(); }
        LDA # Names.Kw.Const
        Store.IsKw();
        if (Z) { Store.Advance(); constant(); return; }
        LDA # Names.Kw.Enum
        Store.IsKw();
        if (Z) { Store.Advance(); enumeration(); return; }
        LDA # Names.Kw.Flags
        Store.IsKw();
        if (Z) { Store.Advance(); enumeration(); return; }
        LDA # Names.Kw.Friend
        Store.IsKw();
        if (Z)
        {
            loop
            {
                Store.Advance();
                Store.Kind();
                CMP # Store.Tk.Semi
                if (Z) { break; }
                CMP # Store.Tk.Eof
                if (Z) { break; }
            }
            Store.Advance();
            return;
        }
        LDA # Names.Kw.Uses
        Store.IsKw();
        if (Z)
        {
            Store.Advance();
            Store.Kind();
            CMP # Store.Tk.Str
            if (Z) { Store.Advance(); }
            return;
        }
        LDA # Names.Kw.Reserve
        Store.IsKw();
        if (Z)
        {
            Store.Advance();
            Expr.Skip();
            LDA # Store.Tk.Comma
            Store.Expect();
            Expr.Skip();
            LDA # Store.Tk.Semi
            Store.Accept();
            return;
        }
        LDA #1
        Store.PeekKind();
        CMP # Store.Tk.LParen
        if (Z) { method(); return; }
        badMember();
    }

    badMember()
    {
        LDA #(msgDecl % 256)
        LDY #(msgDecl / 256)
        Driver.FailAY();
    }

    // after 'const': type ['[' ']'] name = ...;
    constant()
    {
        expectName();                         // the type
        STZ AZ.t1                             // 1: string, 2: words
        LDA # Names.Kw.String
        Names.Is();
        if (Z) { LDA #1 STA AZ.t1 }
        LDA # Names.Kw.Uint
        Names.Is();
        if (Z) { LDA #2 STA AZ.t1 }
        LDA # Names.Kw.Int
        Names.Is();
        if (Z) { LDA #2 STA AZ.t1 }
        LDA # Names.Kw.Word
        Names.Is();
        if (Z) { LDA #2 STA AZ.t1 }
        Store.Advance();
        STZ AZ.t2                             // 1: an array
        LDA # Store.Tk.LBracket
        Store.Accept();
        if (C)
        {
            LDA # Store.Tk.RBracket
            Store.Expect();
            LDA #1
            STA AZ.t2
        }
        expectName();
        LDA AZ.t2
        if (NZ)
        {
            LDA # Names.Kind.Array
            declAssign();                     // at '{'
            LDA AZ.t1
            CMP #2
            if (Z)
            {
                LDY # Names.dState
                LDA # Names.Flag.Words
                STA [AZ.decl], Y
            }
            LDA # Store.Tk.LBrace
            Store.Expect();
            STZ AZ.val0                       // elements
            STZ AZ.val1
            loop
            {
                Store.Kind();
                CMP # Store.Tk.RBrace
                if (Z) { break; }
                CMP # Store.Tk.Str
                if (Z) { addString(); }
                else
                {
                    LDA AZ.val0
                    PHA
                    LDA AZ.val1
                    PHA
                    Expr.Skip();
                    PLA
                    STA AZ.val1
                    PLA
                    STA AZ.val0
                    INC AZ.val0
                    if (Z) { INC AZ.val1 }
                }
                LDA # Store.Tk.Comma
                Store.Accept();
                if (NC) { break; }
            }
            LDA # Store.Tk.RBrace
            Store.Expect();
            LDA # Store.Tk.Semi
            Store.Expect();
            // size = elements x 1 or 2
            LDY # Names.dState
            LDA [AZ.decl], Y
            AND # Names.Flag.Words
            if (NZ)
            {
                ASL AZ.val0
                ROL AZ.val1
            }
            setSize();
            return;
        }
        LDA AZ.t1
        CMP #1
        if (Z)
        {
            LDA # Names.Kind.String
            declAssign();
            LDA AZ.tokL
            PHA
            LDA AZ.tokH
            PHA
            Source.StrBack();                 // big: its value read back (C set)
            PHP
            LDA #1                            // the 0 at the end
            STA AZ.val0
            STZ AZ.val1
            loop
            {
                Store.Kind();
                CMP # Store.Tk.Str
                if (NZ) { Driver.Syntax(); }
                addString();
                LDA # Store.Tk.Plus
                Store.Accept();
                if (NC) { break; }
            }
            PLP
            PLA
            TAX
            PLA
            if (C)
            {
                STA AZ.tokL                   // back past the StrBack token
                STX AZ.tokH
                Store.Advance();
            }
            LDA # Store.Tk.Semi
            Store.Expect();
            setSize();
            return;
        }
        LDA # Names.Kind.Const
        declAssign();
        Expr.Skip();                          // (skipping keeps AZ.decl, AZ.r and AZ.s)
        LDA # Store.Tk.Semi
        Store.Expect();
    }

    // At a Str token: AZ.val0/1 += its characters, and past it.
    addString()
    {
        LDY #1
        LDA [AZ.tok], Y
        CLC
        ADC AZ.val0
        STA AZ.val0
        if (C) { INC AZ.val1 }
        Store.Advance();
    }

    // A = a kind: the current name's declaration, past the name and its '=' (at its value).
    declAssign()
    {
        Names.NewDecl();
        Store.Advance();
        LDA AZ.kind
        CMP # Names.Kind.Array
        if (Z)
        {
            LDA # Store.Tk.Semi
            CMP [AZ.tok]
            if (Z)
            {
                LDA #(msgTable % 256)
                LDY #(msgTable / 256)
                Driver.FailAY();
            }
        }
        LDA # Store.Tk.Assign
        Store.Expect();
        setTok();
    }

    // the declaration's token = the current token
    setTok()
    {
        LDY # Names.dTok
        LDA AZ.tokL
        STA [AZ.decl], Y
        INY
        LDA AZ.tokH
        STA [AZ.decl], Y
    }

    // the declaration's size = AZ.val0/1
    setSize()
    {
        LDY # (Names.dValue + 2)
        LDA AZ.val0
        STA [AZ.decl], Y
        INY
        LDA AZ.val1
        STA [AZ.decl], Y
    }

    // after 'enum' or 'flags': Name { A [= e], B ... } [;]
    enumeration()
    {
        expectName();
        LDA AZ.nameL
        STA AZ.sL                             // the enum's name entry
        LDA AZ.nameH
        STA AZ.sH
        Store.Advance();
        LDA # Store.Tk.LBrace
        Store.Expect();
        STZ AZ.rL                             // the member before
        STZ AZ.rH
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            expectName();
            LDA # Names.Kind.Member
            Names.NewDecl();
            LDY # Names.dName
            LDA AZ.sL
            STA [AZ.decl], Y
            INY
            LDA AZ.sH
            STA [AZ.decl], Y
            LDY # Names.dExtra
            LDA AZ.rL
            STA [AZ.decl], Y
            INY
            LDA AZ.rH
            STA [AZ.decl], Y
            LDA AZ.declL
            STA AZ.rL
            LDA AZ.declH
            STA AZ.rH
            Store.Advance();
            LDA # Store.Tk.Assign
            Store.Accept();
            if (C)
            {
                setTok();
                Expr.Skip();                  // (keeps AZ.r and AZ.s)
            }
            LDA # Store.Tk.Comma
            Store.Accept();
            if (NC) { break; }
        }
        LDA # Store.Tk.RBrace
        Store.Expect();
        LDA # Store.Tk.Semi
        Store.Accept();
    }

    // Name() [inline|noopt] { ... }
    method()
    {
        expectName();
        LDA # Names.Kind.Method
        Names.NewDecl();
        LDA Header+hExports
        if (NZ) { exported(); }
        Store.Parens();
        LDA # Names.Kw.Inline
        Store.IsKw();
        if (Z)
        {
            LDY # Names.dState
            LDA # Names.Flag.Inline
            STA [AZ.decl], Y
            Store.Advance();
        }
        else
        {
            LDA # Names.Kw.NoOpt
            Store.IsKw();
            if (Z)
            {
                LDY # Names.dState
                LDA # Names.Flag.NoOpt
                STA [AZ.decl], Y
                Store.Advance();
            }
        }
        Store.Kind();
        CMP # Store.Tk.LBrace
        if (NZ) { Driver.Syntax(); }
        setTok();
        // skip the body
        STZ AZ.t0
        loop
        {
            Store.Kind();
            CMP # Store.Tk.LBrace
            if (Z) { INC AZ.t0 }
            CMP # Store.Tk.RBrace
            if (Z)
            {
                DEC AZ.t0
                if (Z) { Store.Advance(); return; }
            }
            CMP # Store.Tk.Eof
            if (Z) { Driver.Syntax(); }
            Store.Advance();
        }
    }

    // ---- pre-built units (Source.image; Docs/AsmUnits.md) ----

    // At an Image token: a pre-built unit's declarations (and the units it uses, as they come).
    usedImage()
    {
        LDA AZ.unitL
        PHA
        LDA AZ.unitH
        PHA
        parseImage();
        PLA
        STA AZ.unitH
        PLA
        STA AZ.unitL
    }

    parseImage()
    {
        LDY #1
        LDA [AZ.tok], Y
        STA AZ.file
        INY                                   // where it ends, for when it is done
        LDA [AZ.tok], Y
        PHA
        INY
        LDA [AZ.tok], Y
        PHA
        // its events
        CLC
        LDA AZ.tokL
        ADC #4                                // the data
        STA AZ.qL
        LDA AZ.tokH
        ADC #0
        STA AZ.qH
        loop
        {
            LDA [AZ.q]
            CMP #0xF0
            if (Z)
            {
                imageDecl();
                LDA #13
                addQ();
                continue;
            }
            CMP #0xF1                         // uses (else the end)
            if (NZ) { break; }
            LDY #1
            LDA [AZ.q], Y
            CLC
            ADC #2
            TAY                           // the slot: the unit's tokens (0: read already)
            LDA [AZ.q], Y
            STA AZ.t0
            INY
            LDA [AZ.q], Y
            if (NZ)
            {
                LDX AZ.file                   // (its declarations' file, after the unit)
                PHX
                LDX AZ.qL
                PHX
                LDX AZ.qH
                PHX
                LDX AZ.tokL
                PHX
                LDX AZ.tokH
                PHX
                STA AZ.tokH
                LDA AZ.t0
                STA AZ.tokL
                Store.Kind();
                CMP # Store.Tk.Image
                if (Z) { usedImage(); } else { usedFile(); }
                PLA
                STA AZ.tokH
                PLA
                STA AZ.tokL
                PLA
                STA AZ.qH
                PLA
                STA AZ.qL
                PLA
                STA AZ.file
            }
            LDY #1
            LDA [AZ.q], Y
            CLC
            ADC #4
            addQ();
        }
        PLA
        STA AZ.tokH
        PLA
        STA AZ.tokL
        Store.Skip();
    }

    // AZ.q += A
    addQ()
    {
        CLC
        ADC AZ.qL
        STA AZ.qL
        if (C) { INC AZ.qH }
    }

    // AZ.q at a declaration event (0xF0, kind, name, then dTok, dValue, dState and dName as
    // the declaration keeps them, 2 bytes on): its declaration (a member's dName is its enum's;
    // any other's is its own name, which NewDecl has written if it keeps one).
    imageDecl()
    {
        LDY #2
        LDA [AZ.q], Y
        STA AZ.nameL
        INY
        LDA [AZ.q], Y
        STA AZ.nameH
        LDY #1
        LDA [AZ.q], Y
        Names.NewDecl();
        LDX #(Names.dState - 1)               // the event's last byte copied, + 1
        LDA AZ.kind
        CMP # Names.Kind.Member
        if (Z) { LDX # Names.dName }
        STX AZ.t0
        LDY #4
        loop
        {
            LDA [AZ.q], Y
            INY
            INY
            STA [AZ.decl], Y
            DEY
            CPY AZ.t0
            if (Z) { break; }
        }
        LDA AZ.kind
        CMP # Names.Kind.Unit
        if (Z) { ownUnit(); }
    }

    // AZ.decl = a unit: it is the unit of its file (AZ.file), and the current one.
    ownUnit()
    {
        LDX AZ.file
        LDA AZ.declL
        STA AZ.fileUnitLo, X
        STA AZ.unitL
        LDA AZ.declH
        STA AZ.fileUnitHi, X
        STA AZ.unitH
    }

    // ---- what Hopper() reaches (after pass 1; Source.keep) ----

    // Marks Names.Reached on Hopper and on every name part in the declarations of names marked,
    // until no more are: a method is kept if any declaration of its name could use it.
    // the lines in the reached methods' bodies (Driver.passTwoFits)
    const uint reachedLines = 0xDFDA;     // (2)

    Reach()
    {
        STZ reachedLines
        STZ reachedLines+1
        LDA # Names.Kw.Hopper
        Names.KwName();
        LDY # Names.oFlags
        LDA [AZ.name], Y
        ORA # Names.Reached
        STA [AZ.name], Y
        loop
        {
            STZ AZ.t1                         // a name was marked
            LDA #1
            Names.EachName();
            LDA AZ.t1
            if (Z) { break; }
        }
    }

    // AZ.r = a reached name: the names in its declarations not looked at yet are reached.
    scanDecls()
    {
        LDY # Names.oDecls
        LDA [AZ.r], Y
        STA AZ.declL
        INY
        LDA [AZ.r], Y
        STA AZ.declH
        loop
        {
            LDA AZ.declH
            if (Z) { return; }
            LDY # Names.dState
            LDA [AZ.decl], Y
            if (PL)                           // bit 7: looked at (pass 1's declarations go)
            {
                ORA #0x80
                STA [AZ.decl], Y
                AND # Names.Flag.Prebuilt
                if (NZ)
                {
                    scanBody();
                }
                else
                {
                    LDY #(Names.dTok + 1)
                    LDA [AZ.decl], Y
                    if (NZ)
                    {
                        STA AZ.tokH
                        DEY
                        LDA [AZ.decl], Y
                        STA AZ.tokL
                        STZ AZ.lineL              // (Skip counts the lines it passes)
                        STZ AZ.lineH
                        scanTokens();
                        CLC
                        LDA AZ.lineL
                        ADC reachedLines
                        STA reachedLines
                        LDA AZ.lineH
                        ADC reachedLines+1
                        STA reachedLines+1
                    }
                }
            }
            Expr.nextDecl();
        }
    }

    // AZ.tok = a declaration's tokens (a body's or an array's '{', or an expression): marks the
    // name parts in them.
    scanTokens()
    {
        STZ AZ.t0                             // brackets open
        LDA [AZ.tok]
        STA AZ.t3                             // LBrace: it ends with its '}'
        loop
        {
            LDA [AZ.tok]
            if (Z) { return; }                // Eof
            CMP # Store.Tk.Id
            if (C)
            {
                markId();
            }
            else
            {
                CMP # Store.Tk.Semi               // ';' or ',' ends an expression
                if (C)
                {
                    CMP #(Store.Tk.Comma + 1)
                    if (NC) { LDX AZ.t0 if (Z) { return; } }
                }
                CMP # Store.Tk.LBrace         // { } ( ) [ ]: openers even, closers odd
                if (C)
                {
                    CMP #(Store.Tk.RBracket + 1)
                    if (NC)
                    {
                        LSR A
                        if (NC) { INC AZ.t0 }
                        else
                        {
                            LDX AZ.t0
                            if (Z) { return; }    // the end of an enum
                            DEC AZ.t0
                            if (Z)
                            {
                                LDA AZ.t3
                                CMP # Store.Tk.LBrace
                                if (Z) { return; }
                            }
                        }
                    }
                }
            }
            Store.Advance();
        }
    }

    // AZ.decl = a pre-built method or data: the names of what it uses (and their units) are reached.
    scanBody()
    {
        Gen.prebuilt();                       // AZ.p
        Gen.UsesOf();                         // AZ.q
        LDA [AZ.q]
        STA AZ.t2
        loop
        {
            LDA AZ.t2
            if (Z) { return; }
            DEC AZ.t2
            INC AZ.qL
            if (Z) { INC AZ.qH }
            LDA [AZ.q]
            Gen.Entry();                      // AZ.r
            LDY #0
            loop
            {
                LDA [AZ.r], Y
                STA AZ.nameL
                INY
                LDA [AZ.r], Y
                STA AZ.nameH
                INY
                PHY
                markName();
                PLY
                CPY #4
                if (Z) { break; }
            }
        }
    }

    // AZ.name is reached (AZ.t1 = 1 if it was not before).
    markName()
    {
        LDY # Names.oFlags
        LDA [AZ.name], Y
        if (PL)
        {
            ORA # Names.Reached
            STA [AZ.name], Y
            LDA #1
            STA AZ.t1
        }
    }

    // The current token is a name: each of its parts is reached (AZ.t1 = 1 for one not before).
    markId()
    {
        Store.IdFirst();
        STA AZ.t2                             // parts
        STZ AZ.hash
        loop
        {
            LDA AZ.hash
            Store.IdPart();
            markName();
            INC AZ.hash
            LDA AZ.hash
            CMP AZ.t2
            if (Z) { break; }
        }
    }
}

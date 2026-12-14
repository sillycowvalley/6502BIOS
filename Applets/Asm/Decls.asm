unit Decls
{
    friend Asm, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen;

    // The declaration pass: walks the token store once and makes a declaration for every unit,
    // constant, string, array, enum member and method (as the IDE's DeclarationParser does).

    const string msgUnit   = "'program' or 'unit' expected\n";
    const string msgDecl   = "declaration expected\n";
    const string msgTable  = "label tables are not supported\n";

    // Out: AZ.progUnit = the program's unit.
    Parse()
    {
        STZ AZ.progUnitL
        STZ AZ.progUnitH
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
                STA ZP.STRL
                LDA #(msgUnit / 256)
                STA ZP.STRH
                Asm.Fail();
            }
            STZ AZ.t0
        }
        Store.Advance();
        expectName();                         // AZ.name
        LDA AZ.t0
        PHA
        LDA # Names.Kind.Unit
        Names.NewDecl();
        // a unit is its own unit
        LDY # Names.dUnit
        LDA AZ.declL
        STA [AZ.decl], Y
        STA AZ.unitL
        INY
        LDA AZ.declH
        STA [AZ.decl], Y
        STA AZ.unitH
        PLA
        LDY # Names.dExtra
        STA [AZ.decl], Y
        CMP #0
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
        if (Z) { Store.Advance(); }
        LDA # Store.Tk.LBrace
        Store.Expect();
        loop
        {
            Store.Kind();
            CMP # Store.Tk.RBrace
            if (Z) { break; }
            CMP # Store.Tk.File
            if (Z)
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
                continue;
            }
            member();
        }
        Store.Advance();                      // '}'
        // the file's end (a unit used after the closing brace would be odd, but is read)
        loop
        {
            Store.Kind();
            CMP # Store.Tk.File
            if (NZ) { break; }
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
        Store.Kind();
        if (Z)
        {
            LDA #1
            Store.addTok();                   // past Eof
            Store.Skip();
        }
    }

    // The current token must be a one-part name: Out: AZ.name.
    expectName()
    {
        Store.Kind();
        CMP # Store.Tk.Id
        if (NC) { Asm.Syntax(); }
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
        STA ZP.STRL
        LDA #(msgDecl / 256)
        STA ZP.STRH
        Asm.Fail();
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
            Names.NewDecl();
            Store.Advance();
            LDA # Store.Tk.Semi
            CMP [AZ.tok]
            if (Z)
            {
                LDA #(msgTable % 256)
                STA ZP.STRL
                LDA #(msgTable / 256)
                STA ZP.STRH
                Asm.Fail();
            }
            LDA # Store.Tk.Assign
            Store.Expect();
            setTok();                         // at '{'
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
            LDA AZ.declL
            PHA
            LDA AZ.declH
            PHA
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
                    CLC
                    ADC AZ.val0
                    STA AZ.val0
                    if (C) { INC AZ.val1 }
                    Store.Advance();
                }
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
            PLA
            STA AZ.declH
            PLA
            STA AZ.declL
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
            Names.NewDecl();
            Store.Advance();
            LDA # Store.Tk.Assign
            Store.Expect();
            setTok();
            LDA #1                            // the 0 at the end
            STA AZ.val0
            STZ AZ.val1
            loop
            {
                Store.Kind();
                CMP # Store.Tk.Str
                if (NZ) { Asm.Syntax(); }
                LDY #1
                LDA [AZ.tok], Y
                CLC
                ADC AZ.val0
                STA AZ.val0
                if (C) { INC AZ.val1 }
                Store.Advance();
                LDA # Store.Tk.Plus
                Store.Accept();
                if (NC) { break; }
            }
            LDA # Store.Tk.Semi
            Store.Expect();
            setSize();
            return;
        }
        LDA # Names.Kind.Const
        Names.NewDecl();
        Store.Advance();
        LDA # Store.Tk.Assign
        Store.Expect();
        setTok();
        LDA AZ.declL
        PHA
        LDA AZ.declH
        PHA
        Expr.Skip();
        PLA
        STA AZ.declH
        PLA
        STA AZ.declL
        LDA # Store.Tk.Semi
        Store.Expect();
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
            LDY # Names.dOwn
            LDA AZ.nameL
            STA [AZ.decl], Y
            INY
            LDA AZ.nameH
            STA [AZ.decl], Y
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
                LDA AZ.sL
                PHA
                LDA AZ.sH
                PHA
                LDA AZ.rL
                PHA
                LDA AZ.rH
                PHA
                Expr.Skip();
                PLA
                STA AZ.rH
                PLA
                STA AZ.rL
                PLA
                STA AZ.sH
                PLA
                STA AZ.sL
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
        LDY # Names.dExtra                    // its line
        LDA AZ.lineL
        STA [AZ.decl], Y
        INY
        LDA AZ.lineH
        STA [AZ.decl], Y
        Store.Advance();
        LDA # Store.Tk.LParen
        Store.Expect();
        LDA # Store.Tk.RParen
        Store.Expect();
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
        if (NZ) { Asm.Syntax(); }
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
            if (Z) { Asm.Syntax(); }
            Store.Advance();
        }
    }
}

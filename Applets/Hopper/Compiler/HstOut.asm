unit HstOut
{
    // hc2's name.hst, for hc3 (Docs/Hopper.md section 4):
    //   "HST" and a version byte (1)
    //   each method bound: its declaration (2 bytes), its body's node (2), its trees' length (2)
    //     and the trees (Ast.Area on: hc3 puts them back there); 0xFFFF after the last
    //   the types made (Types: how many in all, 1 byte; then from Types.simpleCount on, each its
    //     kind, element and extra (2))
    //   the declarations (2 bytes: how many), each: its kind, its flags (Decls' FSystem, FEntry,
    //     FProperty; 0x80 when hc2 worked it out), its type, its parameters' count, a system;
    //     method's opcode and operand, its label (a length and the characters: a method's or
    //     global's), then each parameter's type and ref
    //   the globals (2 bytes: how many), in the order the IDE declares them: each its declaration
    //     and its starting value's tree among the entry's (0: none)

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte[] small = { 'H', 'S', 'T', 1, 0, 0, 0, 0 };
    const string extHst = ".hst";
    const byte FWorked = 0x80;

    // name.hst opened, its header written
    Open()
    {
        LDA #(extHst % 256)
        LDY #(extHst / 256)
        Pass.NameWith();
        Pass.FileNameIn();
        File.StartSave();
        if (NC) { cannotWrite(); }
        LDX #4
        append();
    }

    // small's first X bytes onto the file
    append()
    {
        LDA #(small % 256)
        STA File.SectorSourceL
        LDA #(small / 256)
        STA File.SectorSourceH
        STX File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        if (NC) { cannotWrite(); }
    }

    // The method ACC, its body TOP0/1: its record and its trees
    Method()
    {
        LDA ZP.ACCL
        STA small
        LDA ZP.ACCH
        STA small+1
        LDA ZP.TOP0
        STA small+2
        LDA ZP.TOP1
        STA small+3
        SEC
        LDA Ast.freeL
        SBC #(Ast.Area % 256)
        STA small+4
        STA ZP.TOP2
        LDA Ast.freeH
        SBC #(Ast.Area / 256)
        STA small+5
        STA ZP.TOP3
        LDX #6
        append();
        LDA #(Ast.Area % 256)
        STA File.SectorSourceL
        LDA #(Ast.Area / 256)
        STA File.SectorSourceH
        LDA ZP.TOP2
        STA File.TransferLengthL
        LDA ZP.TOP3
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { cannotWrite(); }
    }

    // the end of the methods, the types and the declarations; the file closed
    Close()
    {
        LDA #0xFF
        STA small
        STA small+1
        LDX #2
        append();
        // the types
        LDA Types.count
        STA small
        LDX #1
        append();
        LDX #Types.simpleCount
        loop
        {
            CPX Types.count
            if (Z) { break; }
            LDA Types.kinds, X
            STA small
            LDA Types.elements, X
            STA small+1
            LDA Types.extrasL, X
            STA small+2
            LDA Types.extrasH, X
            STA small+3
            PHX
            LDX #4
            append();
            PLX
            INX
        }
        // the declarations
        LDA Decls2.DeclCountL
        STA small
        LDA Decls2.DeclCountH
        STA small+1
        LDX #2
        append();
        STZ ZP.TOP0
        STZ ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            CMP Decls2.DeclCountL
            if (Z)
            {
                LDA ZP.TOP1
                CMP Decls2.DeclCountH
                if (Z) { break; }
            }
            declaration();
            INC ZP.TOP0
            if (Z) { INC ZP.TOP1 }
        }
        // the globals, in the order the IDE declares them: each its declaration and its
        // starting value's tree in the entry's (0: none)
        LDA Bind.GlobalCount
        STA small
        STZ small+1
        LDX #2
        append();
        STZ Spell.r
        loop
        {
            LDX Spell.r
            CPX Bind.GlobalCount
            if (Z) { break; }
            LDA Bind.globalsL, X
            STA small
            LDA Bind.globalsH, X
            STA small+1
            LDA Bind.initsL, X
            STA small+2
            LDA Bind.initsH, X
            STA small+3
            LDX #4
            append();
            INC Spell.r
        }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { cannotWrite(); }
    }

    // the declaration TOP0/1's record
    declaration()
    {
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        Decls2.InfoOf();
        LDA [ZP.IDX]
        STA small                   // its kind
        STZ small+1
        STZ small+2
        STZ small+3
        STZ small+4
        STZ small+5
        STZ Spell.Used
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FDone
        if (NZ)
        {
            LDA #FWorked
            STA small+1
            LDY #Decls2.OType
            LDA [ZP.IDX], Y
            STA small+2
            LDA [ZP.IDX]
            CMP #Decls.KGlobal
            if (Z)
            {
                LDA ZP.TOP0
                PHA
                LDA ZP.TOP1
                PHA
                LDA ZP.TOP0
                STA ZP.ACCL
                LDA ZP.TOP1
                STA ZP.ACCH
                Spell.Label();
                PLA
                STA ZP.TOP1
                PLA
                STA ZP.TOP0
            }
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                // its flags (its table's), its parameters, its VM code, its label
                LDY #Decls2.OTable
                LDA [ZP.IDX], Y
                STA Expr.qL
                INY
                LDA [ZP.IDX], Y
                STA Expr.qH
                LDY #5
                LDA [Expr.q], Y
                ORA small+1
                STA small+1
                LDY #Decls2.OValue
                LDA [ZP.IDX], Y
                STA small+3
                LDY #Decls2.OSysOp
                LDA [ZP.IDX], Y
                STA small+4
                INY
                LDA [ZP.IDX], Y
                STA small+5
                LDA ZP.TOP0
                PHA
                LDA ZP.TOP1
                PHA
                LDA ZP.TOP0
                STA ZP.ACCL
                LDA ZP.TOP1
                STA ZP.ACCH
                Spell.Label();
                PLA
                STA ZP.TOP1
                PLA
                STA ZP.TOP0
            }
        }
        LDX #6
        append();
        LDA Spell.Used
        STA small
        LDX #1
        append();
        LDA Spell.Used
        if (NZ)
        {
            LDA #(Spell.Buffer % 256)
            STA File.SectorSourceL
            LDA #(Spell.Buffer / 256)
            STA File.SectorSourceH
            LDA Spell.Used
            STA File.TransferLengthL
            STZ File.TransferLengthH
            File.AppendStream();
            if (NC) { cannotWrite(); }
        }
        // the parameters (a method's worked out): type, ref each
        LDA small+1
        AND #FWorked
        if (Z) { return; }
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        Decls2.InfoOf();
        LDA [ZP.IDX]
        CMP #Decls.KMethod
        if (NZ) { return; }
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        STA Spell.r                 // the count
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDYH
        loop
        {
            LDA Spell.r
            if (Z) { break; }
            LDA [ZP.IDY]
            STA small
            LDY #1
            LDA [ZP.IDY], Y
            STA small+1
            LDA ZP.IDYL
            PHA
            LDA ZP.IDYH
            PHA
            LDX #2
            append();
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            CLC
            LDA ZP.IDYL
            ADC #4
            STA ZP.IDYL
            if (C) { INC ZP.IDYH }
            DEC Spell.r
        }
    }

    cannotWrite()
    {
        Pass.CannotWrite();
    }
}

unit Exports
{
    friend Asm, Driver, Gen;

    // "program Name exports": once the program is written, its symbols are written beside it as
    // a unit of constants, name.sym (Docs/Asm.md, "Overlays"):
    //   unit NameSym
    //   {
    //       const uint Overlays = 0x1E02;      // where overlays run: the heap's first block
    //       const uint CMath_Mul16 = 0x0C40;   // each method, string and array: Unit_Name
    //       ...
    //   }
    // A program assembled "at NameSym.Overlays" uses it to reach this one's code and data.

    const string tUnit   = "unit ";
    const string tSym    = "Sym\n{\n";
    const string tConst  = "    const uint ";
    const string tAreaIs = "Overlays";
    const string tEquals = " = 0x";
    const string tSemi   = ";\n";
    const string tEnd    = "}\n";
    const string extSym  = ".sym";

    // Writes the output path's .sym (pathBuf2 is the output path; pathBuf is free now).
    Write()
    {
        LDX #0
        loop
        {
            LDA AZ.pathBuf2, X
            STA AZ.pathBuf, X
            if (Z) { break; }
            INX
        }
        LDY #0
        loop
        {
            LDA extSym, Y
            STA AZ.pathBuf, X
            if (Z) { break; }
            INX
            INY
        }
        LDA #(AZ.pathBuf % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { Driver.cannotWrite(); }
        STZ AZ.outLen
        unitNames();
        LDA #(tUnit % 256)
        LDY #(tUnit / 256)
        text();
        LDA AZ.progUnitL
        STA AZ.declL
        LDA AZ.progUnitH
        STA AZ.declH
        unitOf();
        nameOut();
        LDA #(tSym % 256)
        LDY #(tSym / 256)
        text();
        // the overlays' area: the heap's first block's data, on the page after the program
        LDA #(tConst % 256)
        LDY #(tConst / 256)
        text();
        LDA #(tAreaIs % 256)
        LDY #(tAreaIs / 256)
        text();
        LDA #(tEquals % 256)
        LDY #(tEquals / 256)
        text();
        SEC
        LDA AZ.endAddrL
        SBC #1
        LDA AZ.endAddrH
        SBC #0
        INC A                               // the page after the last one loaded
        hex();
        LDA #0x02
        hex();
        LDA #(tSemi % 256)
        LDY #(tSemi / 256)
        text();
        // every method, string and array placed: each name's declarations
        LDA #1
        eachDecl();
        LDA #(tEnd % 256)
        LDY #(tEnd / 256)
        text();
        LDA AZ.outLen
        if (NZ)
        {
            LDA #0
            Driver.flush();
        }
        LDA #0
        File.EndSave();
        if (NC) { Driver.cannotWrite(); }
    }

    // each file's unit's name entry (0: not known), as fileUnitLo/Hi has its unit
    const byte[] uNameLo = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] uNameHi = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] xs = { 0, 0 };           // eachDecl: what it does (0 units, 1 entries), the bucket

    // the units' names (a unit's declaration is in its own name's chain)
    unitNames()
    {
        LDA #0
        eachDecl();
    }

    // A = 0: notes each unit's name; 1: writes an entry for each placed method, string, array;
    // 2: the .sym's constants (Resident)
    eachDecl()
    {
        STA xs
        STZ xs+1
        loop
        {
            LDX xs+1
            LDA AZ.bucketLo, X
            STA AZ.pL
            LDA AZ.bucketHi, X
            STA AZ.pH
            loop
            {
                LDA AZ.pH
                if (Z) { break; }
                // its declarations
                LDY # Names.oDecls
                LDA [AZ.p], Y
                STA AZ.declL
                INY
                LDA [AZ.p], Y
                STA AZ.declH
                loop
                {
                    LDA AZ.declH
                    if (Z) { break; }
                    LDA xs
                    if (Z) { aUnit(); }
                    else
                    {
                        CMP #1
                        if (Z) { anEntry(); }
                        else   { aResident(); }
                    }
                    LDY # Names.dNext
                    LDA [AZ.decl], Y
                    TAX
                    INY
                    LDA [AZ.decl], Y
                    STA AZ.declH
                    STX AZ.declL
                }
                LDY # Names.oNext
                LDA [AZ.p], Y
                TAX
                INY
                LDA [AZ.p], Y
                STA AZ.pH
                STX AZ.pL
            }
            INC xs+1
            if (Z) { break; }
        }
    }

    // AZ.decl (of name AZ.p): a unit's: its name for each file of it
    aUnit()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Unit
        if (NZ) { return; }
        LDX #0
        loop
        {
            CPX AZ.nFiles
            if (Z) { break; }
            LDA AZ.fileUnitLo, X
            CMP AZ.declL
            if (Z)
            {
                LDA AZ.fileUnitHi, X
                CMP AZ.declH
                if (Z)
                {
                    LDA AZ.pL
                    STA uNameLo, X
                    LDA AZ.pH
                    STA uNameHi, X
                }
            }
            INX
        }
    }

    // AZ.decl (of name AZ.p): a method, string or array placed: "    const uint Unit_Name = 0xNNNN;"
    anEntry()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Method
        if (NC) { return; }
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND #(Names.Flag.Used | Names.Flag.Inline)
        CMP # Names.Flag.Used
        if (NZ) { return; }                 // not placed (or inline)
        LDA #(tConst % 256)
        LDY #(tConst / 256)
        text();
        unitOf();
        nameOut();
        LDA #'_'
        Driver.OutByte();
        LDA AZ.pL
        STA AZ.nameL
        LDA AZ.pH
        STA AZ.nameH
        nameOut();
        LDA #(tEquals % 256)
        LDY #(tEquals / 256)
        text();
        LDY #(Names.dValue + 1)
        LDA [AZ.decl], Y
        hex();
        LDY # Names.dValue
        LDA [AZ.decl], Y
        hex();
        LDA #(tSemi % 256)
        LDY #(tSemi / 256)
        text();
    }


    // ---- a program "at" an exporting program's symbols ----

    // Resident's state: the .sym's file, AZ.p and AZ.decl kept, the value, the unit's name entry,
    // the name's length and its unit part's
    const byte[] rs = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte rsFile  = 0;
    const byte rsP     = 1;
    const byte rsDecl  = 3;
    const byte rsValue = 5;
    const byte rsUnit  = 7;
    const byte rsLen   = 9;
    const byte rsULen  = 10;

    // Each method, string and array the exporting program has (its .sym's constants Unit_Name,
    // the .sym being the unit with the constant Overlays) is used already, at its address there:
    // it is not assembled again (Docs/Asm.md, "Overlays")
    Resident()
    {
        LDA #(tAreaIs % 256)
        STA AZ.qL
        LDA #(tAreaIs / 256)
        STA AZ.qH
        LDA #8
        STA AZ.len
        Names.Intern();
        LDY # Names.oDecls
        LDA [AZ.name], Y
        STA AZ.declL
        INY
        LDA [AZ.name], Y
        STA AZ.declH
        loop
        {
            LDA AZ.declH
            if (Z) { return; }              // no .sym
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Const
            if (Z) { break; }
            LDY # Names.dNext
            LDA [AZ.decl], Y
            TAX
            INY
            LDA [AZ.decl], Y
            STA AZ.declH
            STX AZ.declL
        }
        LDY # Names.dFile
        LDA [AZ.decl], Y
        STA rs+rsFile
        unitNames();
        LDA #2
        eachDecl();
    }

    // AZ.decl (of name AZ.p): a constant Unit_Name of the .sym: Unit.Name is used, at its value
    aResident()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.Const
        if (NZ) { return; }
        LDY # Names.dFile
        LDA [AZ.decl], Y
        CMP rs+rsFile
        if (NZ) { return; }
        // the '_' after the unit's name
        LDY # Names.oLen
        LDA [AZ.p], Y
        STA rs+rsLen
        LDX #0
        LDY # Names.oChars
        loop
        {
            CPX rs+rsLen
            if (Z) { return; }              // (Overlays)
            LDA [AZ.p], Y
            CMP #'_'
            if (Z) { break; }
            INY
            INX
        }
        CPX #0
        if (Z) { return; }
        STX rs+rsULen
        INX
        CPX rs+rsLen
        if (Z) { return; }                  // nothing after it
        LDA AZ.pL
        STA rs+rsP
        LDA AZ.pH
        STA rs+rsP+1
        LDA AZ.declL
        STA rs+rsDecl
        LDA AZ.declH
        STA rs+rsDecl+1
        // its value
        STZ AZ.vflags
        Expr.ValueOf();
        LDA AZ.val0
        STA rs+rsValue
        LDA AZ.val1
        STA rs+rsValue+1
        // the unit's name entry
        CLC
        LDA rs+rsP
        ADC # Names.oChars
        STA AZ.qL
        LDA rs+rsP+1
        ADC #0
        STA AZ.qH
        LDA rs+rsULen
        STA AZ.len
        Names.Intern();
        LDA AZ.nameL
        STA rs+rsUnit
        LDA AZ.nameH
        STA rs+rsUnit+1
        // the name after the '_'
        SEC
        LDA rs+rsP
        ADC # Names.oChars
        STA AZ.qL
        LDA rs+rsP+1
        ADC #0
        STA AZ.qH
        CLC
        LDA AZ.qL
        ADC rs+rsULen
        STA AZ.qL
        if (C) { INC AZ.qH }
        CLC
        LDA rs+rsLen
        SBC rs+rsULen
        STA AZ.len
        Names.Intern();
        // each of its declarations in that unit: a method, string or array, used at the value
        LDY # Names.oDecls
        LDA [AZ.name], Y
        STA AZ.declL
        INY
        LDA [AZ.name], Y
        STA AZ.declH
        loop
        {
            LDA AZ.declH
            if (Z) { break; }
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Method
            if (C)
            {
                LDY # Names.dFile
                LDA [AZ.decl], Y
                TAX
                LDA uNameLo, X
                CMP rs+rsUnit
                if (Z)
                {
                    LDA uNameHi, X
                    CMP rs+rsUnit+1
                    if (Z)
                    {
                        LDY # Names.dState
                        LDA [AZ.decl], Y
                        ORA # Names.Flag.Used
                        STA [AZ.decl], Y
                        LDY # Names.dValue
                        LDA rs+rsValue
                        STA [AZ.decl], Y
                        INY
                        LDA rs+rsValue+1
                        STA [AZ.decl], Y
                        INY
                        LDA #0
                        STA [AZ.decl], Y
                        INY
                        STA [AZ.decl], Y
                    }
                }
            }
            LDY # Names.dNext
            LDA [AZ.decl], Y
            TAX
            INY
            LDA [AZ.decl], Y
            STA AZ.declH
            STX AZ.declL
        }
        LDA rs+rsP
        STA AZ.pL
        LDA rs+rsP+1
        STA AZ.pH
        LDA rs+rsDecl
        STA AZ.declL
        LDA rs+rsDecl+1
        STA AZ.declH
    }
    // AZ.name = the name of AZ.decl's unit (its file's)
    unitOf()
    {
        LDY # Names.dFile
        LDA [AZ.decl], Y
        TAX
        LDA uNameLo, X
        STA AZ.nameL
        LDA uNameHi, X
        STA AZ.nameH
    }

    // AZ.name's characters
    nameOut()
    {
        LDA AZ.nameH
        if (Z) { return; }
        LDY # Names.oLen
        LDA [AZ.name], Y
        STA AZ.t0
        LDY # Names.oChars
        loop
        {
            LDA AZ.t0
            if (Z) { break; }
            LDA [AZ.name], Y
            PHY
            Driver.OutByte();
            PLY
            INY
            DEC AZ.t0
        }
    }

    // the C string at A, Y
    text()
    {
        STA AZ.qL
        STY AZ.qH
        LDY #0
        loop
        {
            LDA [AZ.q], Y
            if (Z) { break; }
            PHY
            Driver.OutByte();
            PLY
            INY
        }
    }

    // A as two hex digits
    hex()
    {
        PHA
        LSR A
        LSR A
        LSR A
        LSR A
        digit();
        PLA
        AND #0x0F
        digit();
    }
    digit()
    {
        CMP #10
        if (C) { ADC #('A' - 10 - 1) }
        else   { ORA #'0' }
        Driver.OutByte();
    }
}

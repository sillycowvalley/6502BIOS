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

    // A = 0: notes each unit's name; 1: writes an entry for each placed method, string, array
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
                    else   { anEntry(); }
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

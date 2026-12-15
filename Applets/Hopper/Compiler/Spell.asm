unit Spell
{
    // hc2's spelling of names into a buffer: a declaration's "Unit.Name", a method's label
    // ("Unit.Name" or "Unit.Name.k" for its k-th overload, as HopperCompiler labels them), and a
    // system; member's key ("Unit.Name(type,type)", MethodInfo.Key) for its VM code.

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte spellSlots = 0xDD;           // 0xDD-0xDF
    const byte Used       = 0xDD;           // the buffer's bytes so far
    const byte r          = 0xDE;
    const byte r2         = 0xDF;

    const byte[] Buffer = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte maxUsed = 127;

    // A onto the buffer (past its end is dropped: no name is that long)
    Char()
    {
        LDX Used
        CPX #maxUsed
        if (C) { return; }
        STA Buffer, X
        INC Used
    }

    // the string at A, Y (0 at its end)
    String()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            Char();
            INY
        }
    }

    // the number ACC in decimal
    Number()
    {
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        LDX #0
        loop
        {
            LDA #0
            LDY #16
            loop
            {
                ASL ZP.TOP0
                ROL ZP.TOP1
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC ZP.TOP0
                }
                DEY
                if (Z) { break; }
            }
            CLC
            ADC #'0'
            PHA
            INX
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
        }
        loop
        {
            PLA
            PHX
            Char();
            PLX
            DEX
            if (Z) { break; }
        }
    }

    // the name numbered ACC
    Name()
    {
        Decls2.NameAt();
        LDA [ZP.IDX]
        STA r
        LDY #0
        loop
        {
            CPY r
            if (Z) { break; }
            INY
            LDA [ZP.IDX], Y
            Char();
        }
    }

    // a declaration's unit and name: "Unit.Name" (ACC the declaration)
    UnitDotName()
    {
        Decls2.InfoOf();
        LDY #Decls2.OName
        LDA [ZP.IDX], Y
        PHA
        INY
        LDA [ZP.IDX], Y
        PHA
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        TAX
        LDA Decls2.UnitNameL, X
        STA ZP.ACCL
        LDA Decls2.UnitNameH, X
        STA ZP.ACCH
        Name();
        LDA #'.'
        Char();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Name();
    }

    // a method's label: Unit.Name, or Unit.Name.k for its k-th overload (k > 1)
    Label()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        UnitDotName();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Decls2.InfoOf();
        LDY #Decls2.OOverload
        LDA [ZP.IDX], Y
        CMP #2
        if (C)
        {
            PHA
            LDA #'.'
            Char();
            PLA
            STA ZP.ACCL
            STZ ZP.ACCH
            Number();
        }
    }

    // The key of the method ACC into Buffer: "Unit.Name(type,type)" (MethodInfo.Key); X its length
    Key()
    {
        STZ Used
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        UnitDotName();
        LDA #'('
        Char();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Expr.Signature();
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        STA r
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDYH
        loop
        {
            LDA r
            if (Z) { break; }
            LDY #1
            LDA [ZP.IDY], Y
            if (NZ)
            {
                LDA #(sRef % 256)
                LDY #(sRef / 256)
                String();
            }
            LDA [ZP.IDY]
            TypeName();
            CLC
            LDA ZP.IDYL
            ADC #4
            STA ZP.IDYL
            if (C) { INC ZP.IDYH }
            DEC r
            if (Z) { break; }
            LDA #','
            Char();
        }
        LDA #')'
        Char();
        LDX Used
    }

    const string sRef = "ref ";

    // the type A as HType.ToString writes it
    TypeName()
    {
        PHA
        Types.Kind();
        CMP #Types.KArray
        if (C)
        {
            CMP #Types.KFile
            if (NC) { PLA Expr.NotYet(); }      // arrays, lists, named types: later
        }
        PLA
        Types.Kind();
        ASL A
        TAX
        LDA kindNames, X
        LDY kindNames+1, X
        String();
    }

    const string nVoid = "void";
    const string nBool = "bool";
    const string nByte = "byte";
    const string nChar = "char";
    const string nUInt = "uint";
    const string nInt  = "int";
    const string nLong = "long";
    const string nString = "string";
    const string nFile = "file";
    const string nDirectory = "directory";
    const string nFloat = "float";
    const uint[] kindNames = { nVoid, nBool, nByte, nChar, nUInt, nInt, nLong, nString, nVoid, nVoid, nVoid, nVoid,
                               nVoid, nVoid, nFile, nDirectory, nFloat };
}

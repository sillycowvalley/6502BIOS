unit Output
{
    // hc2's name.hsa (src/Hopper6502.Hopper/Compiler/HopperCompiler.cs Output, Emitter.Write): the
    // globals, the data (the strings, then the records' descriptors), then each function's
    // instructions, in hasm's language. The IDE's text also has comments (the source's lines);
    // hasm skips them, so the board's has none.

    friend HC2, Compile, Expr, Decls2, Emit, Parse, Types, Ast;

    const byte outSlots = 0xDD;             // 0xDD-0xDF
    const byte used     = 0xDD;             // the buffer's bytes so far
    const byte f        = 0xDE;             // the function being written
    const byte r        = 0xDF;

    const byte[] Buffer = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const string sData    = ".DATA";
    const string sMain    = ".MAIN";
    const string sFunc    = ".FUNC ";
    const string sStr     = "Str.";
    const string sIndent  = "    ";
    const string sRell    = "RELL";
    const string sPushL   = "PUSHL";
    const string sPushI   = "PUSHI";
    const string sJnz     = "JNZ";
    const string sJmp     = "JMP";
    const string sJz      = "JZ";
    const string sJmpB    = "JMPB";
    const string sJzB     = "JZB";
    const string sJnzB    = "JNZB";

    // ---- the buffer ----

    // A into the buffer (written out when full)
    Char()
    {
        LDX used
        STA Buffer, X
        INC used
        if (Z) { flush(); }
    }

    // the buffer onto the file
    flush()
    {
        LDA #(Buffer % 256)
        STA File.SectorSourceL
        LDA #(Buffer / 256)
        STA File.SectorSourceH
        LDA used
        STA File.TransferLengthL
        STZ File.TransferLengthH
        if (Z)
        {
            LDA used
            if (Z)
            {
                // 256 bytes (used wrapped to 0) or none: Char calls this only when full
                INC File.TransferLengthH
            }
        }
        File.AppendStream();
        if (NC) { cannotWrite(); }
        STZ used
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
            PHY
            Char();
            PLY
            INY
        }
    }

    NewLine()
    {
        LDA #0x0A
        Char();
    }

    Space()
    {
        LDA #' '
        Char();
    }

    // the number ZP.ACC in decimal
    Number()
    {
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        LDX #0                      // the digits, lowest first, on the stack
        loop
        {
            // TOP / 10: quotient in TOP, remainder in A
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
            PHY
            LDX ZP.IDXL
            PHX
            LDX ZP.IDXH
            PHX
            Char();
            PLX
            STX ZP.IDXH
            PLX
            STX ZP.IDXL
            PLY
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

    // ---- a system member's key ----

    // The key of the method ACC into Buffer: "Unit.Name(type,type)" (MethodInfo.Key); X its length
    Key()
    {
        STZ used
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
        LDX used
        STZ used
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

    // ---- name.hsa ----

    Write()
    {
        LDA #(HC2.extHsa % 256)
        LDY #(HC2.extHsa / 256)
        HC2.NameWith();
        LDA #(HC2.fileName % 256)
        STA ZP.STRL
        LDA #(HC2.fileName / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { cannotWrite(); }
        STZ used
        // the strings
        LDA Expr.StringCount
        if (NZ)
        {
            LDA #(sData % 256)
            LDY #(sData / 256)
            String();
            NewLine();
            LDX #0
            loop
            {
                CPX Expr.StringCount
                if (Z) { break; }
                PHX
                LDA #(sStr % 256)
                LDY #(sStr / 256)
                String();
                PLX
                PHX
                INX
                STX ZP.ACCL
                STZ ZP.ACCH
                Number();
                Space();
                PLX
                PHX
                LDA Expr.stringsL, X
                STA ZP.IDXL
                LDA Expr.stringsH, X
                STA ZP.IDXH
                quote();
                NewLine();
                PLX
                INX
            }
        }
        // the functions
        STZ f
        loop
        {
            LDA f
            CMP Compile.FunctionCount
            if (Z) { break; }
            function();
            INC f
        }
        LDA used
        if (NZ) { flush(); }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { cannotWrite(); }
    }

    // the string at IDX (its length, then its characters) in quotes, escaped as Quote does
    quote()
    {
        LDA #'"'
        Char();
        LDA [ZP.IDX]
        STA r
        LDY #0
        loop
        {
            CPY r
            if (Z) { break; }
            INY
            LDA [ZP.IDX], Y
            PHY
            LDX ZP.IDXL
            PHX
            LDX ZP.IDXH
            PHX
            escaped();
            PLX
            STX ZP.IDXH
            PLX
            STX ZP.IDXL
            PLY
        }
        LDA #'"'
        Char();
    }

    escaped()
    {
        CMP #'\\'
        if (Z) { LDA #'\\' backslash(); return; }
        CMP #'"'
        if (Z) { LDA #'"' backslash(); return; }
        CMP #0x0A
        if (Z) { LDA #'n' backslash(); return; }
        CMP #0x0D
        if (Z) { LDA #'r' backslash(); return; }
        CMP #0x09
        if (Z) { LDA #'t' backslash(); return; }
        Char();
    }

    backslash()
    {
        PHA
        LDA #'\\'
        Char();
        PLA
        Char();
    }

    // the function f: its header, then each item
    function()
    {
        LDX f
        LDA Compile.functionsL, X
        STA ZP.IDYL
        LDA Compile.functionsH, X
        STA ZP.IDYH
        LDA [ZP.IDY]
        if (Z)
        {
            LDA #(sMain % 256)
            LDY #(sMain / 256)
            String();
        }
        else
        {
            LDA #(sFunc % 256)
            LDY #(sFunc / 256)
            String();
            LDY #Compile.FDecl
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            Label();
        }
        NewLine();
        // the items: first to end
        LDX f
        LDA Compile.functionsL, X
        STA ZP.IDYL
        LDA Compile.functionsH, X
        STA ZP.IDYH
        LDY #Compile.FLocals
        LDA [ZP.IDY], Y
        STA Emit.LocalsN
        LDY #Compile.FFirst
        LDA [ZP.IDY], Y
        STA Emit.scanL
        INY
        LDA [ZP.IDY], Y
        STA Emit.scanH
        LDY #Compile.FEnd
        LDA [ZP.IDY], Y
        STA Emit.lastL
        INY
        LDA [ZP.IDY], Y
        STA Emit.lastH
        loop
        {
            LDA Emit.scanH
            CMP Emit.lastH
            if (Z)
            {
                LDA Emit.scanL
                CMP Emit.lastL
            }
            if (C) { break; }
            item();
            Emit.nextItem();
        }
    }

    // the item at Emit.scan
    item()
    {
        LDA [Emit.scan]
        CMP #Emit.ILabel
        if (Z)
        {
            LDA #'L'
            Char();
            LDY #1
            LDA [Emit.scan], Y
            STA ZP.ACCL
            INY
            LDA [Emit.scan], Y
            STA ZP.ACCH
            Number();
            LDA #':'
            Char();
            NewLine();
            return;
        }
        CMP #Emit.IRelease
        if (Z) { releases(); return; }
        CMP #Emit.IJump
        if (Z) { jump(); return; }
        // an instruction: its name, then its parts
        indent();
        LDY #2
        LDA [Emit.scan], Y
        TAX
        DEY
        LDA [Emit.scan], Y
        opName();
        LDY #3
        LDA [Emit.scan], Y
        if (NZ)
        {
            Space();
            LDY #3
            part();
            LDY #6
            LDA [Emit.scan], Y
            if (NZ)
            {
                Space();
                LDY #6
                part();
            }
        }
        NewLine();
    }

    indent()
    {
        LDA #(sIndent % 256)
        LDY #(sIndent / 256)
        String();
    }

    // the name of the instruction A (its byte), X (1: EXT)
    opName()
    {
        HC2.OpArguments();          // HC2.ptr at its name's length
        LDA [HC2.ptr]
        STA r
        LDY #0
        loop
        {
            CPY r
            if (Z) { break; }
            INY
            LDA [HC2.ptr], Y
            PHY
            Char();
            PLY
        }
    }

    // the part at Emit.scan + Y (its kind, then its value)
    part()
    {
        LDA [Emit.scan], Y
        PHA
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCL
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCH
        PLA
        Part();
    }

    // the part of kind A, value ACC
    Part()
    {
        switch (A)
        {
            case Emit.PNumber:   { Number(); }
            case Emit.PSlot:
            {
                CLC
                LDA ZP.ACCL
                ADC Emit.LocalsN
                STA ZP.ACCL
                LDA ZP.ACCH
                ADC #0
                STA ZP.ACCH
                Number();
            }
            case Emit.PGlobal:   { UnitDotName(); }
            case Emit.PFunction: { Label(); }
            case Emit.PString:
            {
                LDA #(sStr % 256)
                LDY #(sStr / 256)
                PHA
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA #(sStr % 256)
                LDY #(sStr / 256)
                String();
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                PLA
                Number();
            }
            case Emit.PLabel:
            {
                LDA #'L'
                PHA
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA #'L'
                Char();
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                PLA
                Number();
            }
            default: { Expr.NotYet(); }
        }
    }

    // a release: RELL for each object slot of the function f
    releases()
    {
        LDX f
        LDA Compile.functionsL, X
        STA ZP.IDYL
        LDA Compile.functionsH, X
        STA ZP.IDYH
        LDY #Compile.FObjects
        LDA [ZP.IDY], Y
        STA r
        LDY #Compile.FList
        LDA [ZP.IDY], Y
        TAX
        INY
        LDA [ZP.IDY], Y
        STA ZP.IDYH
        STX ZP.IDYL
        LDY #0
        loop
        {
            LDA r
            if (Z) { break; }
            PHY
            indent();
            LDA #(sRell % 256)
            LDY #(sRell / 256)
            String();
            Space();
            PLY
            LDA [ZP.IDY], Y
            PHA
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            STZ ZP.ACCH
            INY
            PLA
            PHY
            Part();
            NewLine();
            PLY
            DEC r
        }
    }

    // a jump: short (JMPB, JZB, JNZB, the compare, JxxLI) or long (JMP, JZ, JNZ; the compare's
    // bool then JNZ; PUSHL PUSHI the compare JNZ)
    jump()
    {
        LDY #1
        LDA [Emit.scan], Y
        CMP #Emit.JCompareLocal
        if (Z) { compareLocal(); return; }
        LDY #6
        LDA [Emit.scan], Y
        if (Z)
        {
            // short
            indent();
            LDY #1
            LDA [Emit.scan], Y
            switch (A)
            {
                case Emit.JAlways:    { LDA #(sJmpB % 256) LDY #(sJmpB / 256) String(); }
                case Emit.JIfZero:    { LDA #(sJzB % 256) LDY #(sJzB / 256) String(); }
                case Emit.JIfNotZero: { LDA #(sJnzB % 256) LDY #(sJnzB / 256) String(); }
                default:
                {
                    LDY #2
                    LDA [Emit.scan], Y
                    LDX #0
                    opName();
                }
            }
            label();
            return;
        }
        LDY #1
        LDA [Emit.scan], Y
        CMP #Emit.JCompare
        if (Z)
        {
            // the compare's bool, then JNZ
            indent();
            LDY #2
            LDA [Emit.scan], Y
            compareOf();
            LDX #0
            opName();
            NewLine();
            indent();
            LDA #(sJnz % 256)
            LDY #(sJnz / 256)
            String();
            label();
            return;
        }
        indent();
        LDY #1
        LDA [Emit.scan], Y
        switch (A)
        {
            case Emit.JAlways:    { LDA #(sJmp % 256) LDY #(sJmp / 256) String(); }
            case Emit.JIfZero:    { LDA #(sJz % 256) LDY #(sJz / 256) String(); }
            default:              { LDA #(sJnz % 256) LDY #(sJnz / 256) String(); }
        }
        label();
    }

    // " Ln" and the line's end for the jump at Emit.scan
    label()
    {
        Space();
        LDY #4
        LDA [Emit.scan], Y
        STA ZP.ACCL
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCH
        LDA #Emit.PLabel
        Part();
        NewLine();
    }

    // JxxLI slot constant label; or long: PUSHL slot, PUSHI constant, the compare, JNZ label
    compareLocal()
    {
        LDY #6
        LDA [Emit.scan], Y
        if (Z)
        {
            indent();
            LDY #2
            LDA [Emit.scan], Y
            LDX #0
            opName();
            Space();
            LDY #7
            part();
            Space();
            LDY #10
            LDA [Emit.scan], Y
            STA ZP.ACCL
            INY
            LDA [Emit.scan], Y
            STA ZP.ACCH
            Number();
            label();
            return;
        }
        indent();
        LDA #(sPushL % 256)
        LDY #(sPushL / 256)
        String();
        Space();
        LDY #7
        part();
        NewLine();
        indent();
        LDA #(sPushI % 256)
        LDY #(sPushI / 256)
        String();
        Space();
        LDY #10
        LDA [Emit.scan], Y
        STA ZP.ACCL
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCH
        Number();
        NewLine();
        indent();
        LDY #2
        LDA [Emit.scan], Y
        compareOf();
        LDX #0
        opName();
        NewLine();
        indent();
        LDA #(sJnz % 256)
        LDY #(sJnz / 256)
        String();
        label();
    }

    // A = the comparison that gives a compare-and-jump's bool (Emitter.CompareOf)
    compareOf()
    {
        LDX #0
        loop
        {
            CMP jumps, X
            if (Z) { LDA compares, X return; }
            INX
            CPX #20
            if (Z) { return; }
        }
    }

    const byte[] jumps = {
        OpCodes.OpCode.JEQ, OpCodes.OpCode.JNE, OpCodes.OpCode.JLT, OpCodes.OpCode.JLE, OpCodes.OpCode.JGT, OpCodes.OpCode.JGE,
        OpCodes.OpCode.JLTU, OpCodes.OpCode.JLEU, OpCodes.OpCode.JGTU, OpCodes.OpCode.JGEU,
        OpCodes.OpCode.JEQLI, OpCodes.OpCode.JNELI, OpCodes.OpCode.JLTLI, OpCodes.OpCode.JLELI, OpCodes.OpCode.JGTLI, OpCodes.OpCode.JGELI,
        OpCodes.OpCode.JLTULI, OpCodes.OpCode.JLEULI, OpCodes.OpCode.JGTULI, OpCodes.OpCode.JGEULI };
    const byte[] compares = {
        OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LT, OpCodes.OpCode.LE, OpCodes.OpCode.GT, OpCodes.OpCode.GE,
        OpCodes.OpCode.LTU, OpCodes.OpCode.LEU, OpCodes.OpCode.GTU, OpCodes.OpCode.GEU,
        OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LT, OpCodes.OpCode.LE, OpCodes.OpCode.GT, OpCodes.OpCode.GE,
        OpCodes.OpCode.LTU, OpCodes.OpCode.LEU, OpCodes.OpCode.GTU, OpCodes.OpCode.GEU };

    cannotWrite()
    {
        ErrorFile.Start();
        LDA #(HC2.msgWrite % 256)
        LDY #(HC2.msgWrite / 256)
        HC2.Text();
        LDA #(HC2.fileName % 256)
        LDY #(HC2.fileName / 256)
        HC2.Text();
        Print.NewLine();
        HC2.stop();
    }
}

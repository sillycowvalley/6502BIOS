unit Output
{
    // hc3's name.hsa (src/Hopper6502.Hopper/Compiler/HopperCompiler.cs Output, Emitter.Write): the
    // globals, the data (the strings, then the records' descriptors), then each function's
    // instructions, in hasm's language. The IDE's text also has comments (the source's lines);
    // hasm skips them, so the board's has none.

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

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

    const string extHsa   = ".hsa";
    const string sData    = ".DATA";
    const string sGlobals = ".GLOBALS";
    const string sWord    = "    word ";
    const string sByte    = "    byte ";
    const string sDesc    = "Desc.";
    const string sNew     = "New.";
    const string sLong    = "    long ";
    const string sMain    = ".MAIN";
    const string sFunc    = ".FUNC ";
    const string sVar     = ";@v ";
    const string sGlobal  = ";@g ";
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

    // a declaration's label (ACC the declaration): its record's
    Label()
    {
        HstIn.Record();
        LDY #HstIn.RLabel
        LDA [ZP.IDX], Y
        STA r
        loop
        {
            LDA r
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
            DEC r
        }
    }

    // ---- name.hsa ----

    Write()
    {
        LDA #(extHsa % 256)
        LDY #(extHsa / 256)
        Pass.NameWith();
        Pass.FileNameIn();
        File.StartSave();
        if (NC) { cannotWrite(); }
        STZ used
        files();
        // the globals: a word or a long each
        LDA HstIn.GlobalCount
        if (NZ)
        {
            LDA #(sGlobals % 256)
            LDY #(sGlobals / 256)
            String();
            NewLine();
            LDX #0
            loop
            {
                CPX HstIn.GlobalCount
                if (Z) { break; }
                PHX
                HstIn.Global();
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA Pass.debugIt
                if (NZ) { globalName(); }
                HstIn.Record();
                LDY #HstIn.RType
                LDA [ZP.IDX], Y
                Types.Slots();
                CMP #2
                if (Z) { LDA #(sLong % 256) LDY #(sLong / 256) }
                else   { LDA #(sWord % 256) LDY #(sWord / 256) }
                String();
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                Label();
                NewLine();
                PLX
                INX
            }
        }
        // the strings, then the records' descriptors
        HstIn.FirstRecord();
        HstIn.RecordsEnd();
        LDA #0
        ROL A
        EOR #1
        ORA Gen.StringCount
        if (NZ)
        {
            LDA #(sData % 256)
            LDY #(sData / 256)
            String();
            NewLine();
            LDX #0
            loop
            {
                CPX Gen.StringCount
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
                LDA Gen.StringsL, X
                STA ZP.IDXL
                LDA Gen.StringsH, X
                STA ZP.IDXH
                quote();
                NewLine();
                PLX
                INX
            }
            descriptors();
        }
        // the functions
        STZ f
        loop
        {
            LDA f
            CMP Stmt.FunctionCount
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

    // each record's descriptor: "    byte Desc.T slots, kinds" (a kind each slot: 0 a word, 1 and
    // 2 a long's halves, 3 an object)
    descriptors()
    {
        HstIn.FirstRecord();
        loop
        {
            HstIn.RecordsEnd();
            if (C) { return; }
            LDA ZP.IDYL
            PHA
            LDA ZP.IDYH
            PHA
            LDA #(sByte % 256)
            LDY #(sByte / 256)
            String();
            LDA #(sDesc % 256)
            LDY #(sDesc / 256)
            String();
            TSX
            LDA 0x0102, X
            STA ZP.IDYL
            LDA 0x0101, X
            STA ZP.IDYH
            LDA [ZP.IDY]
            STA ZP.ACCL
            LDY #1
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            Label();
            Space();
            TSX
            LDA 0x0102, X
            STA ZP.IDYL
            LDA 0x0101, X
            STA ZP.IDYH
            LDY #2
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            STZ ZP.ACCH
            Number();
            // each slot's kind
            STZ f                   // the slot
            loop
            {
                TSX
                LDA 0x0102, X
                STA ZP.IDYL
                LDA 0x0101, X
                STA ZP.IDYH
                LDY #2
                LDA [ZP.IDY], Y
                CMP f
                if (Z) { break; }
                slotKind();
                PHA
                LDA #','
                Char();
                Space();
                PLA
                CLC
                ADC #'0'
                Char();
                INC f
            }
            NewLine();
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            HstIn.NextRecord();
        }
    }

    // A = the kind of slot f of the record at IDY: 0 a word, 1 a long's first half, 2 its second,
    // 3 an object
    slotKind()
    {
        LDY #3
        LDA [ZP.IDY], Y
        STA r                       // the members
        LDY #4
        loop
        {
            LDA r
            if (Z) { LDA #0 return; }
            INY
            LDA [ZP.IDY], Y         // its slot
            CMP f
            if (Z)
            {
                DEY
                LDA [ZP.IDY], Y
                PHA
                Types.IsObject();
                PLA
                if (C) { LDA #3 return; }
                Types.Slots();
                CMP #2
                if (Z) { LDA #1 return; }
                LDA #0
                return;
            }
            // a long's second half
            CLC
            ADC #1
            CMP f
            if (Z)
            {
                DEY
                LDA [ZP.IDY], Y
                Types.Slots();
                CMP #2
                if (Z) { LDA #2 return; }
                INY
            }
            INY
            DEC r
        }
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

    // -g: ";@g kind name" for the global ACC (kept)
    globalName()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA #(sGlobal % 256)
        LDY #(sGlobal / 256)
        String();
        TSX
        LDA 0x0102, X
        STA ZP.ACCL
        LDA 0x0101, X
        STA ZP.ACCH
        HstIn.Record();
        LDY #HstIn.RType
        LDA [ZP.IDX], Y
        Types.Kind();
        numberA();
        Space();
        TSX
        LDA 0x0102, X
        STA ZP.ACCL
        LDA 0x0101, X
        STA ZP.ACCH
        Label();
        NewLine();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
    }

    // -g: ";@v slot kind name" for each of function f's named variables (Stmt.vars)
    variables()
    {
        LDX f
        LDA Stmt.functionsL, X
        STA ZP.IDYL
        LDA Stmt.functionsH, X
        STA ZP.IDYH
        LDY #Stmt.FVars
        LDA [ZP.IDY], Y
        PHA
        INY
        LDA [ZP.IDY], Y
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        LDA ZP.IDYH
        if (Z) { return; }
        LDA [ZP.IDY]
        STA r                       // the count
        LDY #1
        loop
        {
            LDA r
            if (Z) { break; }
            DEC r
            PHY
            LDA #(sVar % 256)
            LDY #(sVar / 256)
            String();
            PLY
            LDA [ZP.IDY], Y         // its slot
            INY
            numberA();
            Space();
            LDA [ZP.IDY], Y         // its kind
            INY
            numberA();
            Space();
            LDA [ZP.IDY], Y         // its name
            TAX
            INY
            loop
            {
                CPX #0
                if (Z) { break; }
                LDA [ZP.IDY], Y
                PHX
                PHY
                Char();
                PLY
                PLX
                INY
                DEX
            }
            PHY
            NewLine();
            PLY
        }
    }

    // the number A (keeps Y and IDY)
    numberA()
    {
        PHY
        STA ZP.ACCL
        STZ ZP.ACCH
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        Number();
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        PLY
    }

    // the function f: its header, then each item
    function()
    {
        LDX f
        LDA Stmt.functionsL, X
        STA ZP.IDYL
        LDA Stmt.functionsH, X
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
            PHA
            LDA #(sFunc % 256)
            LDY #(sFunc / 256)
            String();
            PLA
            CMP #2
            if (Z)
            {
                LDA #(sNew % 256)
                LDY #(sNew / 256)
                String();
            }
            LDX f
            LDA Stmt.functionsL, X
            STA ZP.IDYL
            LDA Stmt.functionsH, X
            STA ZP.IDYH
            LDY #Stmt.FDecl
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            Label();
        }
        NewLine();
        LDA Pass.debugIt
        if (NZ) { variables(); }
        // the items: first to end
        LDX f
        LDA Stmt.functionsL, X
        STA ZP.IDYL
        LDA Stmt.functionsH, X
        STA ZP.IDYH
        LDY #Stmt.FLocals
        LDA [ZP.IDY], Y
        STA Emit.LocalsN
        LDY #Stmt.FFirst
        LDA [ZP.IDY], Y
        STA Emit.scanL
        INY
        LDA [ZP.IDY], Y
        STA Emit.scanH
        LDY #Stmt.FEnd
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

    const string sFile  = ";@f ";
    const string sPlace = ";@";

    // -g: ";@f path" for each file (hasm -g numbers them from 0, in this order)
    files()
    {
        LDA Pass.debugIt
        if (Z) { return; }
        HstIn.Files();
        LDA [ZP.IDY]
        TAX                         // the files
        loop
        {
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            CPX #0
            if (Z) { return; }
            PHX
            LDY #0
            loop
            {
                LDA sFile, Y
                if (Z) { break; }
                charKept();
                INY
            }
            LDA [ZP.IDY]
            TAX                     // its length
            loop
            {
                CPX #0
                if (Z) { break; }
                INC ZP.IDYL
                if (Z) { INC ZP.IDYH }
                LDA [ZP.IDY]
                charKept();
                DEX
            }
            LDA #0x0A
            charKept();
            PLX
            DEX
        }
    }

    // Char, with X, Y and IDY kept
    charKept()
    {
        PHX
        PHY
        PHA
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        TSX
        LDA 0x0103, X
        Char();
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        PLA
        PLY
        PLX
    }

    // -g: ";@file line" (file 255: no place) for the place item at Emit.scan
    place()
    {
        LDA #(sPlace % 256)
        LDY #(sPlace / 256)
        String();
        LDY #1
        LDA [Emit.scan], Y
        STA ZP.ACCL
        STZ ZP.ACCH
        Number();
        Space();
        LDY #2
        LDA [Emit.scan], Y
        STA ZP.ACCL
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCH
        Number();
        NewLine();
    }

    // the item at Emit.scan
    item()
    {
        LDA [Emit.scan]
        CMP #Emit.IPlace
        if (Z) { place(); return; }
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
        Pass.OpArguments();          // Pass.ptr at its name's length
        LDA [Pass.ptr]
        STA r
        LDY #0
        loop
        {
            CPY r
            if (Z) { break; }
            INY
            LDA [Pass.ptr], Y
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
            case Emit.PGlobal:   { Label(); }
            case Emit.PFunction: { Label(); }
            case Emit.PDescriptor:
            {
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA #(sDesc % 256)
                LDY #(sDesc / 256)
                String();
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                Label();
            }
            case Emit.PConstructor:
            {
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA #(sNew % 256)
                LDY #(sNew / 256)
                String();
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                Label();
            }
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
            default: { Gen.NotYet(); }
        }
    }

    // a release: RELL for each object slot of the function f
    releases()
    {
        LDX f
        LDA Stmt.functionsL, X
        STA ZP.IDYL
        LDA Stmt.functionsH, X
        STA ZP.IDYH
        LDY #Stmt.FObjects
        LDA [ZP.IDY], Y
        STA r
        LDY #Stmt.FList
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
            constant();
            label();
            return;
        }
        LDY #2
        LDA [Emit.scan], Y
        CMP #OpCodes.OpCode.INCJLELI
        if (Z)
        {
            indent();               // INCJLELI's long form: INCL first
            LDA #OpCodes.OpCode.INCL
            LDX #0
            opName();
            Space();
            LDY #7
            part();
            NewLine();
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
        constant();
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

    // a JxxLI's constant, with its sign when it is negative
    constant()
    {
        LDY #10
        LDA [Emit.scan], Y
        STA ZP.ACCL
        INY
        LDA [Emit.scan], Y
        STA ZP.ACCH
        LDY #3
        LDA [Emit.scan], Y
        if (NZ)
        {
            LDA #'-'
            Char();
            SEC
            LDA #0
            SBC ZP.ACCL
            STA ZP.ACCL
            LDA #0
            SBC ZP.ACCH
            STA ZP.ACCH
        }
        Number();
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
            CPX #21
            if (Z) { return; }
        }
    }

    const byte[] jumps = {
        OpCodes.OpCode.JEQ, OpCodes.OpCode.JNE, OpCodes.OpCode.JLT, OpCodes.OpCode.JLE, OpCodes.OpCode.JGT, OpCodes.OpCode.JGE,
        OpCodes.OpCode.JLTU, OpCodes.OpCode.JLEU, OpCodes.OpCode.JGTU, OpCodes.OpCode.JGEU,
        OpCodes.OpCode.JEQLI, OpCodes.OpCode.JNELI, OpCodes.OpCode.JLTLI, OpCodes.OpCode.JLELI, OpCodes.OpCode.JGTLI, OpCodes.OpCode.JGELI,
        OpCodes.OpCode.JLTULI, OpCodes.OpCode.JLEULI, OpCodes.OpCode.JGTULI, OpCodes.OpCode.JGEULI, OpCodes.OpCode.INCJLELI };
    const byte[] compares = {
        OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LT, OpCodes.OpCode.LE, OpCodes.OpCode.GT, OpCodes.OpCode.GE,
        OpCodes.OpCode.LTU, OpCodes.OpCode.LEU, OpCodes.OpCode.GTU, OpCodes.OpCode.GEU,
        OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LT, OpCodes.OpCode.LE, OpCodes.OpCode.GT, OpCodes.OpCode.GE,
        OpCodes.OpCode.LTU, OpCodes.OpCode.LEU, OpCodes.OpCode.GTU, OpCodes.OpCode.GEU, OpCodes.OpCode.LE };

    cannotWrite()
    {
        Pass.CannotWrite();
    }
}

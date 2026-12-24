unit Parse
{
    // pas's declarations and statements (Applets/Pascal/Docs/Pas.md), one pass: each routine
    // is written as a method pNAME() when its body is read, the main program as Hopper().
    // Globals are in zero page from 0x70 (an array: a pointer there to its memory in the heap,
    // taken when the program starts); a routine's parameters, locals and result are in a frame
    // (CRuntime: [FP] + offset), so routines may recurse.

    friend Expr, Pas, Start, Gen, Symbols, Loops, Desig, Types, More;

    const byte Level     = 0x62;          // the routine being compiled: 0 the program, 1 a routine in it ...
    const byte CurFunc   = 0x63;          // its entry (low byte; CurFuncH; 0xFFFF: none)
    const byte[] CurFuncH = { 0 };
    const byte GlobNext  = 0x64;          // the next free global byte in zero page
    const byte FrameNext = 0x65;          // the next free byte of the routine's frame
    const byte pTemp     = 0x6C;
    const byte pCount    = 0x6D;          // names declared together
    const byte pFirst    = 0x6E;          // the first of them (its entry's low byte; pFirstH)
    const byte[] pFirstH = { 0 };
    const byte Routines  = 0x6F;          // routines declared (the program then starts frames)
    const byte arrCount  = 0x70;          // global arrays to allocate
    const byte tyType    = 0x71;          // parseType's type
    const byte tyArray   = 0x72;          // not 0 for an array
    const byte tyLo      = 0x73;          // its low bound (2 bytes)
    const byte tyCount   = 0x75;          // its elements (2 bytes)
    const byte tyElem    = 0x77;          // its element type
    const byte pWidth    = 0x78;          // Write's field width
    const byte pDecimals = 0x79;          // and decimals (0xFF: none)
    const byte argOff    = 0x7A;          // a routine's parameters' bytes so far
    const byte[] tyRec   = { 0, 0 };      // parseType's record type (or an array's element's): its entry
    const byte tyFull    = 0x8F;          // parseType's type in Types' table
    const byte tyGen     = 0xAF;          // 1 if only Desig works on it: not the first pas's kinds
    const byte tySize    = 0xAD;          // its size (an array's element's size)
    const byte pRef      = 0x5F;          // routine: the parameters being declared are var parameters
    const byte DirAddr   = 0x59;          // an assignment's zero page variable, for its last operation
    const byte DirType   = 0x5A;          // and its type (0: none)

    const byte globFirst = 0x70;          // the program's globals: 0x70 ..
    const byte globEnd   = 0xDF;          // .. 0xDE (0xDF is v3's bank register)
    const byte globKeep  = 16;            // zero page kept for hidden variables (for limits ...)
    const byte ptrCount  = 0xDC;          // the variables with a pointer in zero page
    const byte dataNext  = 0xDA;          // the data area's lowest address so far (2 bytes): it grows down
    const uint dataTop   = 0xDFF8;        // from here (the heap's top block, which the program claims)
    const byte maxPointers = 16;          // arrays, records and strings with a pointer in zero page
    const byte maxListed = 32;            // and those as well as strings in the data area
    const byte[] arrList = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };  // what Hopper() sets up
    const byte[] arrListH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };  // (their entries' high bytes)

    // the display: for each level, the zero page that holds the frame of the routine running at
    // that level, for its routines' use of its variables (0: none yet); and a bit for each level
    // whose routine being compiled has had its variables used by one inside it
    const byte maxLevel  = 8;
    const byte[] display = { 0, 0, 0, 0, 0, 0, 0, 0, 0 };   // display+level: the slot; display+0 the bits
    // for each level, its routine being compiled: its with and for slots (the next, the end),
    // their bytes, and 1 once its frame's layout is fixed (at its first routine or its statements)
    const byte[] slotNext  = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] slotEnd   = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] slotBytes = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] frozen    = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] recVars = { 0, 0, 0, 0 };   // recordDef's: the record's entry (2), its size so far, 1 while flat
    const byte recOwner  = 0;
    const byte recMax    = 2;
    const byte recFlat   = 3;

    // ---- the program ------------------------------------------------

    const string tHeader   = "program PasProgram|{|";
    const string tDefine   = "#define CPU_65C02S||";
    const string tEnd      = "}|";
    const string tUsesZp   = "uses \"/usr/include/c/czp\"|";
    const string tUsesMath = "uses \"/usr/include/c/cmath\"|";
    const string tUsesMath32 = "uses \"/usr/include/c/cmath32\"|";
    const string tUsesPrint = "uses \"/usr/include/c/cprint\"|";
    const string tUsesRun  = "uses \"/usr/include/c/cruntime\"|";
    const string tUsesFloat = "uses \"/usr/include/c/cfloat\"|";
    const string tUsesPas  = "uses \"/usr/include/pas/pruntime\"|";
    const string tUsesReal = "uses \"/usr/include/pas/preal\"|";
    const string tUsesStr  = "uses \"/usr/include/pas/pstr\"|";
    const string tUsesSet  = "uses \"/usr/include/pas/pset\"|";
    const string tUsesFile = "uses \"/usr/include/pas/pfile\"|";
    const string tUsesRead = "uses \"/usr/include/pas/pread\"|";
    const string tUsesFrame = "uses \"/usr/include/pas/pframe\"|";
    const string tUsesEdit = "uses \"/usr/include/pas/pedit\"|";
    const string tUsesLocal = "uses \"/usr/include/pas/plocal\"|";
    const string tUsesMathR = "uses \"/usr/include/pas/pmath\"|";
    const string tUsesNum  = "uses \"/usr/include/pas/pnum\"|";
    const string tUsesScale = "uses \"/usr/include/pas/pscale\"|";
    const string tUsesSys  = "uses \"/usr/include/pas/psys\"|";

    // program name; block.
    Program()
    {
        STZ Level
        LDA #0xFF
        STA CurFunc
        STA CurFuncH
        LDA #globFirst
        STA GlobNext
        STZ Routines
        STZ arrCount
        STZ ptrCount
        STZ DirType
        LDA #(dataTop % 256)
        STA dataNext
        LDA #(dataTop / 256)
        STA dataNext+1
        LDA #(tHeader % 256)
        LDY #(tHeader / 256)
        Gen.Fmt();
        INC AsmOut.depth
        LDA #(tDefine % 256)
        LDY #(tDefine / 256)
        Gen.Fmt();
        LDA Scanner.Tok
        CMP #Scanner.kProgram
        if (Z)
        {
            Scanner.Next();
            LDA #Scanner.tIdent
            Expect();
            LDA Scanner.Tok
            CMP #Scanner.tLParen
            if (Z)
            {
                // (input, output): taken and not used
                loop
                {
                    Scanner.Next();
                    LDA Scanner.Tok
                    CMP #Scanner.tEof
                    if (Z) { break; }
                    CMP #Scanner.tRParen
                    if (Z) { Scanner.Next(); break; }
                }
            }
            LDA #Scanner.tSemi
            Expect();
        }
        Declarations();
        mainBody();
        LDA Scanner.Tok
        CMP #Scanner.tDot
        if (NZ) { Fail.ErrorExpected(); }
        // the runtime units used, now that they are known
        LDA #(tUsesZp % 256)
        LDY #(tUsesZp / 256)
        Gen.Fmt();
        LDA Gen.Uses
        AND #Gen.uMath
        if (NZ)
        {
            LDA #(tUsesMath % 256)
            LDY #(tUsesMath / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uMath32
        if (NZ)
        {
            LDA #(tUsesMath32 % 256)
            LDY #(tUsesMath32 / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uPrint
        if (NZ)
        {
            LDA #(tUsesPrint % 256)
            LDY #(tUsesPrint / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uRuntime
        if (NZ)
        {
            LDA #(tUsesRun % 256)
            LDY #(tUsesRun / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uFloat
        if (NZ)
        {
            LDA #(tUsesFloat % 256)
            LDY #(tUsesFloat / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uPas
        if (NZ)
        {
            LDA #(tUsesPas % 256)
            LDY #(tUsesPas / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uReal
        if (NZ)
        {
            LDA #(tUsesReal % 256)
            LDY #(tUsesReal / 256)
            Gen.Fmt();
        }
        LDA Gen.Uses
        AND #Gen.uStr
        if (NZ)
        {
            LDA #(tUsesStr % 256)
            LDY #(tUsesStr / 256)
            Gen.Fmt();
        }
        LDA Gen.setUsed
        if (NZ)
        {
            LDA #(tUsesSet % 256)
            LDY #(tUsesSet / 256)
            Gen.Fmt();
        }
        LDA Gen.frameUsed
        if (NZ)
        {
            LDA #(tUsesFrame % 256)
            LDY #(tUsesFrame / 256)
            Gen.Fmt();
        }
        LDA Gen.moreUsed
        AND #Gen.mEdit
        if (NZ)
        {
            LDA #(tUsesEdit % 256)
            LDY #(tUsesEdit / 256)
            Gen.Fmt();
        }
        LDA Gen.moreUsed
        AND #Gen.mLocal
        if (NZ)
        {
            LDA #(tUsesLocal % 256)
            LDY #(tUsesLocal / 256)
            Gen.Fmt();
        }
        LDA Gen.moreUsed
        AND #Gen.mSys
        if (NZ)
        {
            LDA #(tUsesSys % 256)
            LDY #(tUsesSys / 256)
            Gen.Fmt();
        }
        LDA Gen.moreUsed
        AND #Gen.mMath
        if (NZ)
        {
            LDA #(tUsesMathR % 256)
            LDY #(tUsesMathR / 256)
            Gen.Fmt();
        }
        LDA Gen.fileUsed
        AND #2                              // (Read of a real, and Str and Val)
        STA pTemp
        LDA Gen.moreUsed
        AND #Gen.mNum
        ORA pTemp
        if (NZ)
        {
            LDA #(tUsesScale % 256)
            LDY #(tUsesScale / 256)
            Gen.Fmt();
        }
        LDA Gen.moreUsed
        AND #Gen.mNum
        if (NZ)
        {
            LDA #(tUsesNum % 256)
            LDY #(tUsesNum / 256)
            Gen.Fmt();
        }
        LDA Gen.fileUsed
        if (NZ)
        {
            LDA #(tUsesFile % 256)
            LDY #(tUsesFile / 256)
            Gen.Fmt();
            LDA Gen.fileUsed
            AND #2
            if (NZ)
            {
                LDA #(tUsesRead % 256)
                LDY #(tUsesRead / 256)
                Gen.Fmt();
            }
        }
        LDA ov
        if (NZ)                             // the areas' end, and the overlays' runtime
        {
            INC A
            STA Gen.FmtNumL
            LDA #(tOver % 256)
            LDY #(tOver / 256)
            Gen.Fmt();
            LDA #(tOverLast % 256)
            LDY #(tOverLast / 256)
            Gen.Fmt();
        }
        DEC AsmOut.depth
        LDA #(tEnd % 256)
        LDY #(tEnd / 256)
        Gen.Fmt();
    }

    // Moves past the token A, or stops with an error if it is not there
    Expect()
    {
        CMP Scanner.Tok
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Next();
    }

    // overlays: how many, the group (counted from 1), 1 while one more declaration joins it,
    // and not 0 in one's routine() (until its heading is known: 1; its block: 2)
    const byte[] ov = { 0, 0, 0, 0 };
    const string tOver      = "overlay %n";
    const string tOverFirst = ", 1";
    const string tOverEnd   = ";|";
    const string tOverBack  = "overlay 0;|%m() noopt|{|JSR POvl.Call|JMP o%m|BIT ";
    const string tOverBack2 = "%w|}|";
    const string tOverHead  = "o%m()|{|";
    const string tOverStart = "LDA #(oEND %% 256)|STA ZP.ACCL|LDA #(oEND / 256)|STA ZP.ACCH|POvl.Start();|if (NC) { return; }|";
    const string tOverLast  = ", 1;|const string oEND = \"\";|overlay 0;|uses \"/usr/include/pas/povl\"|";
    const string tOverUnwind = "POvl.Unwind();|";

    // const, var, procedure and function sections, until begin
    Declarations()
    {
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.kOverlay
            if (Z)
            {
                Scanner.Next();
                LDA Level
                if (Z)                      // (one inside a routine is an ordinary routine of it)
                {
                    INC ov
                    LDA ov
                    CMP #62
                    if (C) { Fail.ErrorTooMany(); }
                    LDA #1
                    STA ov+3
                    inner();
                    STZ ov+3
                    LDA #1
                    STA ov+2
                }
                continue;
            }
            LDX Level
            if (Z) { STZ ov+2 }             // any other declaration ends the group
            CMP #Scanner.kConst
            if (Z) { constSection(); continue; }
            CMP #Scanner.kVar
            if (Z)
            {
                LDX Level
                LDA frozen, X
                if (NZ) { Fail.ErrorUnsupported(); } // a routine's variables after its routines: not yet
                varSection();
                continue;
            }
            CMP #Scanner.kProcedure
            if (Z) { inner(); continue; }
            CMP #Scanner.kFunction
            if (Z) { inner(); continue; }
            CMP #Scanner.kBegin
            if (Z) { break; }
            CMP #Scanner.kType
            if (Z) { typeSection(); continue; }
            CMP #Scanner.kLabel
            if (Z) { labelSection(); continue; }
            Fail.ErrorExpected();
        }
    }

    // a routine inside the one being compiled (or in the program): that one's frame is laid out first
    inner()
    {
        LDX Level
        if (NZ)
        {
            LDA frozen, X
            if (Z) { freeze(); }
        }
        routine();
    }

    const string tHopper   = "Hopper()|{|";
    const string tStart    = "CRuntime.Start();|if (NC) { return; }|";
    const string tClaim    = "LDA #%n|STA ZP.ACCL|LDA #";
    const string tClaim2   = "%n|STA ZP.ACCH|PRuntime.Claim();|if (NC) { return; }|";
    const string tAlloc    = "LDA #%n|STA ZP.ACCL|LDA #";
    const string tAlloc2   = "%n|STA ZP.ACCH|PRuntime.Alloc();|if (NC) { return; }|";
    const string tBias     = "SEC|LDA ZP.IDXL|SBC #%n|STA %d|";
    const string tBias2    = "LDA ZP.IDXH|SBC #%n|STA %d|";
    const string tMethodEnd = "}|";
    // the stack, for a break's way out, and PRuntime.Break the BIOS's break handler
    // (Address.BreakVector, 0x0643): Ctrl+C or the NMI button sends the program there
    const string tBreakSP  = "TSX|STX PRuntime.BreakSP|LDA #(PRuntime.Break %% 256)|STA 0x0643|LDA #(PRuntime.Break / 256)|STA 0x0644|";

    // The program's statements: Hopper(), which first starts the frames and takes the arrays
    mainBody()
    {
        LDA #(tHopper % 256)
        LDY #(tHopper / 256)
        Gen.Fmt();
        INC AsmOut.depth
        LDA #(tBreakSP % 256)
        LDY #(tBreakSP / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA ov
        if (NZ)                             // the overlays' areas first: the heap's first block
        {
            LDA #(tOverStart % 256)
            LDY #(tOverStart / 256)
            Gen.Fmt();
        }
        // the data area first: the heap's top block, cleared
        SEC
        LDA #(dataTop % 256)
        SBC dataNext
        STA Gen.FmtNumL
        LDA #(dataTop / 256)
        SBC dataNext+1
        PHA
        ORA Gen.FmtNumL
        if (NZ)
        {
            LDA #(tClaim % 256)
            LDY #(tClaim / 256)
            LDX #Gen.uPas
            Gen.Call();
            PLA
            PHA
            STA Gen.FmtNumL
            LDA #(tClaim2 % 256)
            LDY #(tClaim2 / 256)
            Gen.Fmt();
        }
        PLA
        LDA Routines
        if (NZ)
        {
            LDA #(tStart % 256)
            LDY #(tStart / 256)
            LDX #Gen.uRuntime
            Gen.Call();
        }
        // the arrays, records and strings with a pointer: their memory; a string's n
        LDX #0
        loop
        {
            CPX arrCount
            if (Z) { break; }
            PHX
            LDA arrListH, X
            PHA
            LDA arrList, X
            PLX
            Symbols.At();
            LDY #(Symbols.eAddr + 1)
            LDA [Symbols.SymPtr], Y
            if (Z) { allocate(); }
            else   { strMax(); }
            PLX
            INX
        }
        // the typed constants' first values
        STZ Gen.FmtNumL
        STZ Gen.FmtNumH
        loop
        {
            LDA Gen.FmtNumL
            CMP tc+tcCount
            if (Z)
            {
                LDA Gen.FmtNumH
                CMP tc+tcCount+1
                if (Z) { break; }
            }
            LDA #(tInitCall % 256)
            LDY #(tInitCall / 256)
            Gen.Fmt();
            INC Gen.FmtNumL
            if (Z) { INC Gen.FmtNumH }
        }
        exitStart();
#ifdef PAS_OVERLAY
        JSR PasSym.Pas_Compound            // the statements: pas.002, through pas's stub
#else
        Compound();
#endif
        exitEnd();
        endMethod();
        LDA defer+1
        if (NZ) { Deferred(); }
    }

    // Exit's and Break's labels: Exit's (its label and whether an Exit went there), the loops'
    // (Break's) innermost last
    const byte maxBreaks = 8;
    const byte[] exitLbl  = { 0, 0, 0 };
    const byte[] brkLo    = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] brkHi    = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] brkUsed  = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] brkCount = { 0 };

    // a routine's (or the program's) statements: Exit's label, a new one
    exitStart()
    {
        Gen.NewLabel();
        LDA Gen.FmtLabelL
        STA exitLbl
        LDA Gen.FmtLabelH
        STA exitLbl+1
        STZ exitLbl+2
    }

    // after them: Exit's label, if an Exit went there
    exitEnd()
    {
        LDA exitLbl+2
        if (Z) { return; }
        LDA exitLbl
        STA Gen.FmtLabelL
        LDA exitLbl+1
        STA Gen.FmtLabelH
        Gen.PlaceLabel();
    }

    // a loop's way out (FmtLabel) for Break, until breakEnd
    breakTo()
    {
        LDX brkCount
        CPX #maxBreaks
        if (C) { Fail.ErrorTooMany(); }
        LDA Gen.FmtLabelL
        STA brkLo, X
        LDA Gen.FmtLabelH
        STA brkHi, X
        STZ brkUsed, X
        INC brkCount
    }

    // the loop's end: FmtLabel = its way out; NZ if a Break went there
    breakEnd()
    {
        DEC brkCount
        LDX brkCount
        LDA brkLo, X
        STA Gen.FmtLabelL
        LDA brkHi, X
        STA Gen.FmtLabelH
        LDA brkUsed, X
    }

    // Exit or Break (A): a jump out of the routine or the loop
    wayOut()
    {
        INC defer                           // (Exit, Break: not put off)
        CMP #Symbols.bExit
        if (Z)
        {
            LDA #1
            STA exitLbl+2
            LDA exitLbl
            STA Gen.FmtLabelL
            LDA exitLbl+1
            STA Gen.FmtLabelH
        }
        else
        {
            LDX brkCount
            if (Z) { Fail.ErrorExpected(); }   // Break outside a loop
            DEX
            LDA #1
            STA brkUsed, X
            LDA brkLo, X
            STA Gen.FmtLabelL
            LDA brkHi, X
            STA Gen.FmtLabelH
        }
        Gen.Jump();
        Scanner.Next();
    }

    const string tGet = "PFile.From();|PFile.Get();|";
    const string tPut = "PFile.Put();|";

    // Get(f), Put(f) (A: which): the file's buffer variable f^ on; f^ written
    getPut()
    {
        PHA
        Scanner.Next();
        LDA #Scanner.tLParen
        Expect();
        Expr.Address();
        LDA Expr.exType
        Types.Kind();
        CMP #Types.kFile
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        PLA
        CMP #Symbols.bGet
        if (Z)
        {
            LDA #(tGet % 256)
            LDY #(tGet / 256)
        }
        else
        {
            LDA #(tPut % 256)
            LDY #(tPut / 256)
        }
        Gen.FileCall();
        Fail.ExpectRParen();
    }

    // "}" and the method's strings
    endMethod()
    {
        DEC AsmOut.depth
        LDA #(tMethodEnd % 256)
        LDY #(tMethodEnd / 256)
        Gen.Fmt();
        Gen.FlushStrings();
        STZ Gen.lines
        STZ Gen.lines+1
    }

    // After a routine: the statements it put off (deferTry), each its own method
    const string tDeferHead = "d%l()|{|";

    Deferred()
    {
        Scanner.Mark();
        LDA #(dHere % 256)
        STA ZP.IDXL
        LDA #(dHere / 256)
        STA ZP.IDXH
        Scanner.SaveMark();
        loop
        {
            LDA defer+1
            if (Z) { break; }
            DEC defer+1
            LDA Gen.qLow
            STA ZP.IDXL
            LDA Gen.qLow+1
            STA ZP.IDXH
            LDY #7
            LDA [ZP.IDX], Y
            STA Gen.FmtLabelL
            INY
            LDA [ZP.IDX], Y
            STA Gen.FmtLabelH
            INY
            LDA [ZP.IDX], Y
            PHA                             // how many (0: a case's rest of arms)
            INY
            LDA [ZP.IDX], Y
            PHA                             // the case's selector: address
            INY
            LDA [ZP.IDX], Y
            PHA                             // and type
            CLC
            LDA Gen.qLow
            ADC #12
            STA Gen.qLow
            if (C) { INC Gen.qLow+1 }
            LDA #(tDeferHead % 256)
            LDY #(tDeferHead / 256)
            Gen.Fmt();
            INC AsmOut.depth
            STZ Gen.lines
            STZ Gen.lines+1
            Scanner.BackTo();
            PLA
            TAY
            PLA
            TAX
            PLA
#ifdef PAS_OVERLAY
            JSR PasSym.Pas_Run                 // pas.002, through pas's stub
#else
            Run();
#endif
            DEC AsmOut.depth
            LDA #(tMethodEnd % 256)
            LDY #(tMethodEnd / 256)
            Gen.Fmt();
            Gen.FlushStrings();
            STZ Gen.lines
            STZ Gen.lines+1
        }
        LDA #(dHere % 256)
        STA ZP.IDXL
        LDA #(dHere / 256)
        STA ZP.IDXH
        Scanner.BackTo();
    }

    const string tStrN      = "LDA #%n|STA ";
    const string tStrN2     = "%w|";

    // the string at SymPtr: its n in the byte before it
    strMax()
    {
        LDY #Symbols.eCount
        LDA [Symbols.SymPtr], Y
        STA Gen.FmtNumL
        LDA #(tStrN % 256)
        LDY #(tStrN / 256)
        Gen.Fmt();
        SEC
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        SBC #1
        STA Gen.FmtNumL
        INY
        LDA [Symbols.SymPtr], Y
        SBC #0
        STA Gen.FmtNumH
        LDA #(tStrN2 % 256)
        LDY #(tStrN2 / 256)
        Gen.Fmt();
    }

    // the array at SymPtr: its memory, and its pointer less the low bound's offset
    const string tStrAlloc  = "LDA #%n|STA ZP.ACCL|";
    const string tStrAlloc2 = "LDA #%n|STA ZP.ACCH|PRuntime.Alloc();|if (NC) { return; }|";
    const string tStrMax    = "LDA #%n|STA [ZP.IDXL]|CLC|LDA ZP.IDXL|ADC #0x01|STA %d|";
    const string tStrMax2   = "LDA ZP.IDXH|ADC #0x00|STA %d|";

    // the string at SymPtr: n + 2 bytes; n in the first, its address the second's
    strAllocate()
    {
        LDY #Symbols.eCount
        LDA [Symbols.SymPtr], Y
        PHA
        CLC
        ADC #2
        STA Gen.FmtNumL
        LDA #0
        ADC #0
        PHA                                 // the size's high byte (string[255]: 257)
        LDA #(tStrAlloc % 256)
        LDY #(tStrAlloc / 256)
        LDX #Gen.uPas
        Gen.Call();
        PLA
        STA Gen.FmtNumL
        LDA #(tStrAlloc2 % 256)
        LDY #(tStrAlloc2 / 256)
        Gen.Fmt();
        Expr.baseT();
        PLA
        STA Gen.FmtNumL
        STZ Gen.fmtK
        LDA #(tStrMax % 256)
        LDY #(tStrMax / 256)
        Gen.Fmt();
        INC Gen.fmtK
        LDA #(tStrMax2 % 256)
        LDY #(tStrMax2 / 256)
        Gen.Fmt();
    }

    // ZP.ACC = ZP.ACC * A (16 bits, as the compiler works it out). Munts: ZP.TOP0-1, NEXT0-1
    mulAcc()
    {
        STA ZP.NEXT2
        STZ ZP.TOP0
        STZ ZP.TOP1
        loop
        {
            LDA ZP.NEXT2
            if (Z) { break; }
            LSR ZP.NEXT2
            if (C)
            {
                CLC
                LDA ZP.TOP0
                ADC ZP.ACCL
                STA ZP.TOP0
                LDA ZP.TOP1
                ADC ZP.ACCH
                STA ZP.TOP1
            }
            ASL ZP.ACCL
            ROL ZP.ACCH
        }
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
    }

    allocate()
    {
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        CMP #Gen.tStr
        if (Z) { strAllocate(); return; }
        CMP #Gen.tRec
        if (Z)
        {
            // a record: its size, cleared
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCL
            STZ ZP.ACCH
            STZ ZP.IDXL
            STZ ZP.IDXH
        }
        else
        {
            Expr.ElemSize();
            STA pTemp                       // the element's size
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCL
            INY
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCH
            LDA pTemp
            mulAcc();                       // count * size
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            LDY #Symbols.eLo
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCL
            INY
            LDA [Symbols.SymPtr], Y
            STA ZP.ACCH
            LDA pTemp
            mulAcc();                       // the low bound's offset
            LDA ZP.ACCL
            STA ZP.IDXL
            LDA ZP.ACCH
            STA ZP.IDXH
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
        }
        LDA ZP.ACCL
        STA Gen.FmtNumL
        LDA #(tAlloc % 256)
        LDY #(tAlloc / 256)
        LDX #Gen.uPas
        Gen.Call();
        LDA ZP.ACCH
        STA Gen.FmtNumL
        LDA #(tAlloc2 % 256)
        LDY #(tAlloc2 / 256)
        Gen.Fmt();
        Expr.baseT();
        STZ Gen.fmtK
        LDA ZP.IDXL
        STA Gen.FmtNumL
        LDA #(tBias % 256)
        LDY #(tBias / 256)
        Gen.Fmt();
        INC Gen.fmtK
        LDA ZP.IDXH
        STA Gen.FmtNumL
        LDA #(tBias2 % 256)
        LDY #(tBias2 / 256)
        Gen.Fmt();
    }

    // ZP.ACC bytes of the data area for the variable at SymPtr: its address at eAddr (2 bytes),
    // less the bytes A says (an array's low bound's offset, in ZP.IDX)
    data()
    {
        SEC
        LDA dataNext
        SBC ZP.ACCL
        STA dataNext
        LDA dataNext+1
        SBC ZP.ACCH
        STA dataNext+1
        if (NC) { Fail.ErrorTooMany(); }
        CMP #0x20                           // below 0x2000: too much
        if (NC) { Fail.ErrorTooMany(); }
        SEC
        LDA dataNext
        SBC ZP.IDXL
        LDY #Symbols.eAddr
        STA [Symbols.SymPtr], Y
        LDA dataNext+1
        SBC ZP.IDXH
        INY
        STA [Symbols.SymPtr], Y
    }

    // the array at SymPtr: count * size bytes of the data area, its address less the low bound's offset
    arrayData()
    {
        Expr.ElemSize();
        STA pTemp                           // the element's size
        LDY #Symbols.eLo
        LDA [Symbols.SymPtr], Y
        STA ZP.ACCL
        INY
        LDA [Symbols.SymPtr], Y
        STA ZP.ACCH
        LDA pTemp
        mulAcc();                           // the low bound's offset
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDY #Symbols.eCount
        LDA [Symbols.SymPtr], Y
        STA ZP.ACCL
        INY
        LDA [Symbols.SymPtr], Y
        STA ZP.ACCH
        LDA pTemp
        mulAcc();                           // count * size
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        data();
    }

    // ---- declarations ----------------------------------------------

    // const name = constant; | name : string[n] = 'text';
    constSection()
    {
        Scanner.Next();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { break; }
            Symbols.Add();
            Symbols.Push();
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tColon
            if (Z)
            {
                Symbols.Pop();
                typedConst();
                continue;
            }
            LDA #Scanner.tEq
            Expect();
            Expr.Expression();
            Symbols.Pop();
            LDA Gen.dKind
            CMP #Gen.kConst
            if (NZ)
            {
                CMP #Gen.kStr
                if (NZ) { Fail.ErrorConstant(); }
            }
            LDA #Symbols.sConst
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
            LDA Gen.dType
            INY
            STA [Symbols.SymPtr], Y
            LDX #0
            LDY #Symbols.eAddr
            loop
            {
                LDA Gen.dVal0, X
                STA [Symbols.SymPtr], Y
                INY
                INX
                CPX #4
                if (Z) { break; }
            }
            LDA #Scanner.tSemi
            Expect();
        }
    }

    const string tTyped    = "const byte[] %g = { %n";
    const string tTypedByte = ", %n";
    const string tTypedEnd = " };|";
    const string tTypedLine = "|   ";       // a new line every 16 bytes (asm reads lines of up to 255 characters)

    const string tInitHead = "const byte[] c%w = { ";
    const string tInitByte = "%n";
    const string tInitCall = "LDA #(c%w %% 256)|LDY #(c%w / 256)|PRuntime.Init();|";

    // The typed constants other than strings: how many cNNNN tables so far (2 bytes); and of the
    // one being read, the address of its next byte (2), the bytes to come (2), those to come in
    // this table, those on its line, and not 0 while its place is chosen
    const byte[] tc = { 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte tcCount = 0;
    const byte tcAddr  = 2;
    const byte tcLeft  = 4;
    const byte tcChunk = 6;
    const byte tcLine  = 7;
    const byte tcPlace = 8;

    // name : type = value; (the entry at SymPtr). A string is in the program (typedString). Any
    // other is a variable of the program's (a routine's too: it keeps its value) which Hopper() gives its
    // first value from tables cNNNN: its address, how many bytes (128 at most), the bytes
    typedConst()
    {
        Symbols.Push();
        Scanner.Next();                     // past ':'
        parseType();
        LDA #Scanner.tEq
        Expect();
        Symbols.Pop();
        LDA tyArray
        ORA tyGen
        if (Z)
        {
            LDA tyType
            CMP #Gen.tStr
            if (Z) { typedString(); return; }
        }
        LDA Level
        PHA
        STZ Level
        INC tc+tcPlace
        variable();
        STZ tc+tcPlace
        PLA
        STA Level
        LDA dataNext
        STA tc+tcAddr
        LDA dataNext+1
        STA tc+tcAddr+1
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (Z)
        {
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            STA tc+tcAddr
            STZ tc+tcAddr+1
        }
        LDA tyFull
        PHA
        Types.Size();
        LDA ZP.ACCL
        STA tc+tcLeft
        LDA ZP.ACCH
        STA tc+tcLeft+1
        STZ tc+tcChunk
        PLA
        typedValue();
        LDA #Scanner.tSemi
        Expect();
    }

    // a value of type A, its bytes into the tables: a constant; an array's (value, ...), or a string
    // of its length for an array of char
    typedValue()
    {
        PHA
        Types.Kind();
        CMP #Types.kArr
        if (Z)
        {
            PLA
            PHA
            LDY #Types.yCount
            Types.Get();
            TAX
            INY
            LDA [Types.TypPtr], Y
            PHA                             // how many (high, low), the element's type
            PHX
            LDY #Types.yLink
            LDA [Types.TypPtr], Y
            PHA
            CMP #Gen.tChar
            if (Z)
            {
                LDA Scanner.Tok
                CMP #Scanner.tString
                if (Z)
                {
                    PLA
                    PLA
                    CMP Scanner.StrLen
                    if (NZ) { Fail.ErrorConstant(); }
                    PLA
                    if (NZ) { Fail.ErrorConstant(); }
                    PLA
                    LDX #0
                    loop
                    {
                        CPX Scanner.StrLen
                        if (Z) { break; }
                        LDA Fail.StrBuf, X
                        PHX
                        typedByte();
                        PLX
                        INX
                    }
                    Scanner.Next();
                    return;
                }
            }
            LDA #Scanner.tLParen
            Expect();
            loop
            {
                PLA
                PHA
                typedValue();
                PLA                         // one fewer to come
                PLX
                PLY
                CPX #0
                if (Z) { DEY }
                DEX
                PHY
                PHX
                PHA
                TXA
                if (Z) { TYA }
                if (Z) { break; }
                LDA #Scanner.tComma
                Expect();
            }
            PLA
            PLA
            PLA
            PLA
            LDA #Scanner.tRParen
            Expect();
            return;
        }
        CMP #Gen.tStr
        if (C) { Fail.ErrorUnsupported(); }  // a record, a set, a pointer: not yet
        Expr.Expression();
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ) { Fail.ErrorConstant(); }
        PLA
        Types.Kind();
        CMP #Gen.tReal
        if (Z)
        {
            LDX Gen.dType
            CPX #Gen.tInt
            if (NZ) { CPX #Gen.tLong }
            if (Z)
            {
                LDX #Gen.D
                LDA 1, X
                CMP #Gen.tReal
                if (NZ)
                {
                    LDA #0
                    Gen.RealConst();
                }
            }
        }
        CMP Gen.dType
        if (NZ)
        {
            CMP #Gen.tLong
            if (Z)
            {
                LDX Gen.dType
                CPX #Gen.tInt
            }
            else
            {
                CMP #Gen.tInt               // $C000 in an integer
                if (Z)
                {
                    LDX Gen.dType
                    CPX #Gen.tLong
                    if (Z)
                    {
                        LDX Gen.dVal2
                        if (Z) { LDX Gen.dVal3 }
                    }
                }
            }
            if (NZ) { Fail.ErrorType(); }
        }
        Gen.Width();
        LDX #0
        loop
        {
            PHA
            PHX
            LDA Gen.dVal0, X
            typedByte();
            PLX
            INX
            PLA
            DEC A
            if (Z) { break; }
        }
    }

    // the byte A into the table (a new one when it is full)
    typedByte()
    {
        PHA
        LDA tc+tcChunk
        if (Z)
        {
            LDA tc+tcCount
            STA Gen.FmtNumL
            LDA tc+tcCount+1
            STA Gen.FmtNumH
            INC tc+tcCount
            if (Z) { INC tc+tcCount+1 }
            LDA #(tInitHead % 256)
            LDY #(tInitHead / 256)
            Gen.Fmt();
            LDA tc+tcAddr
            STA Gen.FmtNumL
            LDA #(tInitByte % 256)
            LDY #(tInitByte / 256)
            Gen.Fmt();
            LDA tc+tcAddr+1
            typedText();
            LDA tc+tcLeft                   // 128 bytes, or what is left
            LDX tc+tcLeft+1
            if (NZ) { LDA #128 }
            CMP #128
            if (C) { LDA #128 }
            STA tc+tcChunk
            typedText();
            SEC
            LDA tc+tcLeft
            SBC tc+tcChunk
            STA tc+tcLeft
            if (NC) { DEC tc+tcLeft+1 }
            CLC
            LDA tc+tcAddr
            ADC tc+tcChunk
            STA tc+tcAddr
            if (C) { INC tc+tcAddr+1 }
            STZ tc+tcLine
        }
        PLA
        typedText();
        INC tc+tcLine
        DEC tc+tcChunk
        if (Z)
        {
            LDA #(tTypedEnd % 256)
            LDY #(tTypedEnd / 256)
            Gen.Fmt();
            return;
        }
        LDA tc+tcLine
        AND #15
        if (Z)
        {
            LDA #(tTypedLine % 256)
            LDY #(tTypedLine / 256)
            Gen.Fmt();
        }
    }

    // ", " and A
    typedText()
    {
        STA Gen.FmtNumL
        LDA #(tTypedByte % 256)
        LDY #(tTypedByte / 256)
        Gen.Fmt();
    }

    // name : string[n] = 'text'; (the entry at SymPtr, tyCount n): a string in the program, gNAME
    typedString()
    {
        LDA #Symbols.sVar
        LDY #Symbols.eKind
        STA [Symbols.SymPtr], Y
        LDA #Gen.tStr
        INY
        STA [Symbols.SymPtr], Y
        LDA #Symbols.stImage
        INY
        STA [Symbols.SymPtr], Y
        LDA #Gen.tStr
        LDY #Symbols.eFull
        STA [Symbols.SymPtr], Y
        LDA Scanner.Tok
        CMP #Scanner.tString
        if (NZ) { Fail.ErrorConstant(); }
        LDA tyCount
        STA pTemp
        CMP Scanner.StrLen
        if (NC) { Fail.ErrorConstant(); }    // longer than n
        LDA pTemp
        LDY #Symbols.eCount
        STA [Symbols.SymPtr], Y
        // const byte[] gNAME = { n, length, the characters, 0 to n }: a string at gNAME + 1
        LDA pTemp
        STA Gen.FmtNumL
        LDA #(tTyped % 256)
        LDY #(tTyped / 256)
        Gen.Fmt();
        LDA Scanner.StrLen
        STA Gen.FmtNumL
        LDA #(tTypedByte % 256)
        LDY #(tTypedByte / 256)
        Gen.Fmt();
        LDX #0
        loop
        {
            CPX pTemp
            if (Z) { break; }
            LDA #0
            CPX Scanner.StrLen
            if (NC) { LDA Fail.StrBuf, X }
            STA Gen.FmtNumL
            PHX
            LDA #(tTypedByte % 256)
            LDY #(tTypedByte / 256)
            Gen.Fmt();
            PLX
            INX
            TXA
            AND #15
            if (Z)
            {
                PHX
                LDA #(tTypedLine % 256)
                LDY #(tTypedLine / 256)
                Gen.Fmt();
                PLX
            }
        }
        LDA #(tTypedEnd % 256)
        LDY #(tTypedEnd / 256)
        Gen.Fmt();
        Scanner.Next();
        LDA #Scanner.tSemi
        Expect();
    }

    // names declared together: name {, name}, added: pFirst, pCount
    names()
    {
        LDA Symbols.SymCount
        STA pFirst
        LDA Symbols.SymCountH
        STA pFirstH
        STZ pCount
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { Fail.ErrorExpected(); }
            Symbols.Add();
            INC pCount
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
            Scanner.Next();
        }
    }

    // var names : type; ...
    varSection()
    {
        Scanner.Next();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { break; }
            names();
            LDA #Scanner.tColon
            Expect();
            parseType();
            LDA #Scanner.tSemi
            Expect();
            // each name: its place
            LDA pFirst
            LDX pFirstH
            loop
            {
                Symbols.At();
                Symbols.Push();
                variable();
                Symbols.Pop();
                LDA Symbols.SymIndex
                LDX Symbols.SymIndexH
                INC A
                if (Z) { INX }
                DEC pCount
                if (Z) { break; }
            }
        }
    }

    // The entry at SymPtr is a variable of the type parseType read: its place
    variable()
    {
        LDA #Symbols.sVar
        LDY #Symbols.eKind
        STA [Symbols.SymPtr], Y
        LDA tyFull
        LDY #Symbols.eFull
        STA [Symbols.SymPtr], Y
        LDA tyGen
        if (NZ) { generalVar(); return; }
        LDA Level
        if (NZ)
        {
            // a routine's array or record: Desig's
            LDA tyArray
            if (NZ) { generalVar(); return; }
            LDA tyType
            CMP #Gen.tRec
            if (Z) { generalVar(); return; }
        }
        LDA tyArray
        if (Z)
        {
            LDA tyType
            CMP #Gen.tRec
            if (Z)
            {
                // a record: its memory in the heap, taken when the program starts
                LDA Level
                if (NZ) { Fail.ErrorUnsupported(); }  // a routine's record: not yet
                LDA #Gen.tRec
                LDY #Symbols.eType
                STA [Symbols.SymPtr], Y
                LDA #Symbols.stRecord
                INY
                STA [Symbols.SymPtr], Y
                LDY #Symbols.eCount
                LDA tySize
                STA [Symbols.SymPtr], Y
                LDY #Symbols.eRec
                LDA tyRec
                STA [Symbols.SymPtr], Y
                INY
                LDA tyRec+1
                STA [Symbols.SymPtr], Y
                pointerRoom();
                if (C) { listed(); return; }
                LDY #Symbols.eCount
                LDA [Symbols.SymPtr], Y
                STA ZP.ACCL
                STZ ZP.ACCH
                STZ ZP.IDXL
                STZ ZP.IDXH
                data();
                return;
            }
        }
        LDA tyType
        CMP #Gen.tStr
        if (Z)
        {
            // a string: its memory in the heap (n, then its length and n characters), taken
            // when the program starts, like an array's
            // (a routine's: each call takes its own; its frame has the address, as a var
            // parameter's)
            LDA #Gen.tStr
            LDY #Symbols.eType
            STA [Symbols.SymPtr], Y
            LDY #Symbols.eCount
            LDA tyCount
            STA [Symbols.SymPtr], Y
            LDA Level
            if (NZ)
            {
                LDY #Symbols.eLevel
                STA [Symbols.SymPtr], Y
                LDA #strLocal
                LDY #Symbols.eRec
                STA [Symbols.SymPtr], Y
                LDA FrameNext
                LDY #Symbols.eAddr
                STA [Symbols.SymPtr], Y
                CLC
                ADC #2
                if (C) { Fail.ErrorTooMany(); }
                STA FrameNext
                LDA #Symbols.stRef
                LDY #Symbols.eStore
                STA [Symbols.SymPtr], Y
                return;
            }
            LDA #Symbols.stString
            LDY #Symbols.eStore
            STA [Symbols.SymPtr], Y
            pointerRoom();
            if (C) { listed(); return; }
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            CLC
            ADC #2                          // n, its length, n characters
            STA ZP.ACCL
            LDA #0
            ADC #0
            STA ZP.ACCH
            LDA #0xFF                       // its address: its length's byte
            STA ZP.IDXL
            STA ZP.IDXH
            data();
            listed();                       // (for its n, when the program starts)
            return;
        }
        LDA tyArray
        if (NZ)
        {
            LDA Level
            if (NZ) { Fail.ErrorUnsupported(); }  // a routine's array: not yet
            LDA #Gen.tInt
            LDY #Symbols.eType
            STA [Symbols.SymPtr], Y
            LDA #Symbols.stArray
            INY
            STA [Symbols.SymPtr], Y
            LDY #Symbols.eLo
            LDA tyLo
            STA [Symbols.SymPtr], Y
            INY
            LDA tyLo+1
            STA [Symbols.SymPtr], Y
            INY
            LDA tyElem
            STA [Symbols.SymPtr], Y     // eElem
            INY
            LDA tyCount
            STA [Symbols.SymPtr], Y     // eCount
            INY
            LDA tyCount+1
            STA [Symbols.SymPtr], Y
            LDY #Symbols.eParams
            LDA tySize
            STA [Symbols.SymPtr], Y     // the element's size
            LDY #Symbols.eRec
            LDA tyRec
            STA [Symbols.SymPtr], Y     // a record element's type
            INY
            LDA tyRec+1
            STA [Symbols.SymPtr], Y
            pointerRoom();
            if (C) { listed(); return; }
            arrayData();
            return;
        }
        LDA tyType
        LDY #Symbols.eType
        STA [Symbols.SymPtr], Y
        LDA Level
        if (Z)
        {
            // in zero page while it lasts (less what is kept for hidden variables), else the data area
            LDA tyType
            Gen.Width();
            CLC
            ADC GlobNext
            CMP #(globEnd + 1 - globKeep)
            if (NC)
            {
                LDA #Symbols.stZp
                LDY #Symbols.eStore
                STA [Symbols.SymPtr], Y
                LDA tyType
                Gen.Width();
                global();
                return;
            }
            LDA #Symbols.stAbs
            LDY #Symbols.eStore
            STA [Symbols.SymPtr], Y
            LDA tyType
            Gen.Width();
            STA ZP.ACCL
            STZ ZP.ACCH
            STZ ZP.IDXL
            STZ ZP.IDXH
            data();
            return;
        }
        LDA #Symbols.stFrame
        INY
        STA [Symbols.SymPtr], Y
        LDA Level
        LDY #Symbols.eLevel
        STA [Symbols.SymPtr], Y
        LDA FrameNext
        LDY #Symbols.eAddr
        STA [Symbols.SymPtr], Y
        LDA tyType
        Gen.Width();
        CLC
        ADC FrameNext
        if (C) { Fail.ErrorTooMany(); }
        STA FrameNext
    }

    // The variable at SymPtr is one Desig works on (of type tyFull): a global's place in the data
    // area, a routine's in its frame
    generalVar()
    {
        LDA tyFull
        LDY #Symbols.eType
        STA [Symbols.SymPtr], Y
        LDA tyFull
        Types.Size();
        // a global in the data area; a routine's in its frame, or if the frame has no room for
        // it, in the data area too (static, as Turbo Pascal 3's {$A+}: not recursive with it)
        LDA Level
        if (NZ)
        {
            LDA ZP.ACCH
            if (Z)
            {
                LDA ZP.ACCL
                CLC
                ADC FrameNext
                if (NC) { frameVar(); return; }
            }
        }
        LDA #Symbols.stGen
        LDY #Symbols.eStore
        STA [Symbols.SymPtr], Y
        STZ ZP.IDXL
        STZ ZP.IDXH
        data();
    }

    // generalVar's in the frame (ACC bytes)
    frameVar()
    {
        LDA #Symbols.stGenFrame
        LDY #Symbols.eStore
        STA [Symbols.SymPtr], Y
        LDA Level
        LDY #Symbols.eLevel
        STA [Symbols.SymPtr], Y
        LDA FrameNext
        LDY #Symbols.eAddr
        STA [Symbols.SymPtr], Y
        LDA ZP.ACCL
        CLC
        ADC FrameNext
        STA FrameNext
    }

    // An array, record or string at SymPtr: C set if it takes a pointer in zero page (its eAddr;
    // the memory from the heap when the program starts), else C clear: the data area. The
    // pointer while zero page lasts (less what is kept for hidden variables) and the list has
    // room: a while's pointer loop takes only such an array (its address is low in the heap)
    pointerRoom()
    {
        LDA tc+tcPlace
        if (NZ) { CLC return; }             // a typed constant: its address is needed when compiling
        LDA ptrCount
        CMP #maxPointers
        if (C) { CLC return; }
        LDA arrCount
        CMP #maxListed
        if (C) { CLC return; }
        LDA GlobNext
        CLC
        ADC #2
        CMP #(globEnd + 1 - globKeep)
        if (C) { CLC return; }
        LDA #2
        global();
        INC ptrCount
        SEC
    }

    // the variable at SymPtr in the list of those the program's start sets up
    listed()
    {
        LDX arrCount
        CPX #maxListed
        if (C) { Fail.ErrorTooMany(); }
        LDA Symbols.SymIndex
        STA arrList, X
        LDA Symbols.SymIndexH
        STA arrListH, X
        INC arrCount
    }

    // A bytes of zero page for the variable at SymPtr: its eAddr
    global()
    {
        CLC
        ADC GlobNext
        CMP #(globEnd + 1)
        if (C) { Fail.ErrorTooMany(); }
        LDX GlobNext
        STA GlobNext
        TXA
        LDY #Symbols.eAddr
        STA [Symbols.SymPtr], Y
    }

    // A = A bytes of zero page (a hidden variable: a for loop's limit)
    Temp()
    {
        CLC
        ADC GlobNext
        CMP #(globEnd + 1)
        if (C) { Fail.ErrorTooMany(); }
        LDX GlobNext
        STA GlobNext
        TXA
    }

    // a type: a name (INTEGER ...) or array [lo..hi] of a name: tyType, tyArray, tyLo,
    // tyCount, tyElem
    parseType()
    {
        STZ tyArray
        STZ tyGen
        LDA Scanner.Tok
        CMP #Scanner.kRecord
        if (Z) { anonymousRecord(); return; }
        CMP #Scanner.kArray
        if (Z)
        {
            Scanner.Next();
            LDA #Scanner.tLBrack
            Expect();
            arrayRest();
            return;
        }
        CMP #Scanner.tCaret
        if (Z) { pointerType(); return; }
        CMP #Scanner.kSet
        if (Z) { setType(); return; }
        typeName();
    }

    // set of an ordinal type of values 0-255: hi div 8 + 1 bytes (tyFull, tyGen 1)
    setType()
    {
        Scanner.Next();
        LDA #Scanner.kOf
        Expect();
        typeName();
        LDA tyType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        LDA tyLo+1
        if (MI) { Fail.ErrorType(); }        // below 0
        // hi = lo + count - 1, at most 255 (integer's: 0..255)
        CLC
        LDA tyLo
        ADC tyCount
        STA pTemp
        LDA tyLo+1
        ADC tyCount+1
        TAX
        LDA tyCount
        ORA tyCount+1
        if (Z) { LDX #1 STZ pTemp }         // integer: 0..255
        LDA pTemp
        SEC
        SBC #1
        PHA
        TXA
        SBC #0
        if (NZ) { Fail.ErrorType(); }        // past 255
        LDA tyFull
        PHA
        LDA #Types.kSet
        Types.New();
        STA tyFull
        STA tyType
        PLA
        LDY #Types.yLink
        STA [Types.TypPtr], Y
        PLA                                 // hi
        LSR A
        LSR A
        LSR A
        INC A
        LDY #Types.ySize
        STA [Types.TypPtr], Y
        LDA #1
        STA tyGen
        STZ tyArray
    }

    // index {, index} ] of type (after '[' or ','): an array type, tyFull. One of the first pas's
    // (tyArray 1, tyLo, tyCount, tyElem, tySize, tyRec) when its element is a scalar or a flat
    // record; else tyGen 1. [a, b] is an array of arrays.
    arrayRest()
    {
        // the index: an ordinal type (lo..hi, a name, an enumeration) with its range
        typeName();
        LDA tyArray
        ORA tyGen
        if (NZ) { Fail.ErrorType(); }
        LDA tyType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        LDA tyCount
        ORA tyCount+1
        if (Z) { Fail.ErrorType(); }         // integer: too many
        LDA tyLo
        PHA
        LDA tyLo+1
        PHA
        LDA tyCount
        PHA
        LDA tyCount+1
        PHA
        LDA Scanner.Tok
        CMP #Scanner.tComma
        if (Z)
        {
            Scanner.Next();
            arrayRest();                    // the element: an array of the rest
        }
        else
        {
            LDA #Scanner.tRBrack
            Expect();
            LDA #Scanner.kOf
            Expect();
            parseType();                    // the element
        }
        LDA tyType
        CMP #Gen.tStr
        if (Z)
        {
            LDA tyGen
            if (Z) { Fail.ErrorUnsupported(); }  // arrays of strings: not yet
        }
        // its size: count * the element's
        LDA tyFull
        Types.Size();
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        PLA
        STA ZP.NEXT1
        STA tyCount+1
        PLA
        STA ZP.NEXT0
        STA tyCount
        PLA
        STA tyLo+1
        PLA
        STA tyLo
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        Long.Mul();                         // NEXT = count * size
        LDA ZP.NEXT2
        ORA ZP.NEXT3
        if (NZ) { Fail.ErrorTooMany(); }
        LDA #Types.kArr
        Types.New();
        PHA
        LDY #Types.ySize
        LDA ZP.NEXT0
        STA [Types.TypPtr], Y
        INY
        LDA ZP.NEXT1
        STA [Types.TypPtr], Y
        INY
        LDA tyLo
        STA [Types.TypPtr], Y
        INY
        LDA tyLo+1
        STA [Types.TypPtr], Y
        INY
        LDA tyCount
        STA [Types.TypPtr], Y
        INY
        LDA tyCount+1
        STA [Types.TypPtr], Y
        INY
        LDA tyFull
        STA [Types.TypPtr], Y               // the element
        // one of the first pas's: of a scalar or a flat record, not of an array
        LDA tyGen
        ORA tyArray
        if (Z)
        {
            LDA tyType
            CMP #Gen.tRec
            if (NZ)
            {
                Gen.Width();
                if (Z) { INC tyGen }        // (a string)
            }
        }
        else
        {
            LDA #1
            STA tyGen
        }
        PLA
        STA tyFull
        LDA tyGen
        if (NZ)
        {
            STZ tyArray
            LDA tyFull
            STA tyType
            return;
        }
        LDA tyType
        STA tyElem
        CMP #Gen.tRec
        if (NZ)
        {
            Gen.Width();
            STA tySize                      // the element's size (a record's: typeName's)
        }
        LDA #1
        STA tyArray
        LDA #Gen.tInt
        STA tyType
    }

    // ^name: a pointer type (tyFull, tyType); name may be declared later in the type section
    pointerType()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        Symbols.Find();
        if (C)
        {
            CMP #Symbols.sType
            if (NZ) { Fail.ErrorType(); }
        }
        else
        {
            // not yet: a type entry with no type, which its declaration fills
            Symbols.Add();
            LDA #Symbols.sType
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
        }
        Symbols.Push();
        Scanner.Next();
        LDA #Types.kPtr
        Types.New();
        STA tyFull
        STA tyType
        LDA #2
        LDY #Types.ySize
        STA [Types.TypPtr], Y
        Symbols.Pop();
        LDA Symbols.SymIndex
        LDY #Types.yEnt
        STA [Types.TypPtr], Y
        INY
        LDA Symbols.SymIndexH
        STA [Types.TypPtr], Y
        STZ tyArray
        STZ tyGen
    }

    // record ... end with no name: a type entry with no name, then recordDef
    anonymousRecord()
    {
        LDA pFirst
        PHA
        LDA pFirstH
        PHA
        LDA pCount
        PHA
        STZ Scanner.IdLen
        Symbols.Add();
        LDA Symbols.SymIndex
        LDX Symbols.SymIndexH
        recordDef();
        PLA
        STA pCount
        PLA
        STA pFirstH
        PLA
        STA pFirst
    }

    // an array's bound: a constant (D)
    bound()
    {
        Expr.Simple();
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ) { Fail.ErrorConstant(); }
    }

    // a type's name, an enumeration (a, b, c) or a subrange lo..hi: tyType, and an ordinal
    // type's range in tyLo and tyCount (a count of 0: integer's, too many)
    typeName()
    {
        STZ tyArray
        STZ tyGen
        STZ tyCount
        STZ tyCount+1
        STZ tyLo
        STZ tyLo+1
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z) { enumeration(); return; }
        CMP #Scanner.tIdent
        if (Z)
        {
            Symbols.Find();
            if (C)
            {
                CMP #Symbols.sType
                if (NZ) { subrange(); return; }
            }
        }
        else
        {
            CMP #Scanner.kString
            if (NZ) { subrange(); return; }
        }
        LDA Scanner.Tok
        CMP #Scanner.kString
        if (Z)
        {
            // string (string[255]) or string[n]
            LDA #Gen.tStr
            STA tyType
            STA tyFull
            LDA #255
            STA tyCount
            STZ tyCount+1
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tLBrack
            if (NZ) { return; }
            Scanner.Next();
            bound();
            LDA Gen.dVal1
            if (NZ) { Fail.ErrorConstant(); }
            LDA Gen.dVal0
            if (Z) { Fail.ErrorConstant(); }
            STA tyCount
            LDA #Gen.tStr
            STA tyType
            STA tyFull
            LDA #Scanner.tRBrack
            Expect();
            return;
        }
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        CMP #Symbols.sType
        if (NZ) { Fail.ErrorType(); }
        LDY #Symbols.eFull
        LDA [Symbols.SymPtr], Y
        if (Z) { Fail.ErrorUnknown(); }      // ^T's T, not declared yet
        STA tyFull
        Scanner.Next();
        LDY #Symbols.eGen
        LDA [Symbols.SymPtr], Y
        STA tyGen
        if (NZ)
        {
            LDA tyFull
            STA tyType
            return;
        }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stArray
        if (Z)
        {
            // an array type
            LDY #Symbols.eLo
            LDA [Symbols.SymPtr], Y
            STA tyLo
            INY
            LDA [Symbols.SymPtr], Y
            STA tyLo+1
            INY
            LDA [Symbols.SymPtr], Y         // eElem
            STA tyElem
            INY
            LDA [Symbols.SymPtr], Y         // eCount
            STA tyCount
            INY
            LDA [Symbols.SymPtr], Y
            STA tyCount+1
            LDY #Symbols.eParams
            LDA [Symbols.SymPtr], Y
            STA tySize
            LDY #Symbols.eRec
            LDA [Symbols.SymPtr], Y
            STA tyRec
            INY
            LDA [Symbols.SymPtr], Y
            STA tyRec+1
            LDA #Gen.tInt
            STA tyType
            LDA #1
            STA tyArray
            return;
        }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        STA tyType
        CMP #Gen.tLong
        if (NC)
        {
            // an ordinal type: its range (CHAR's and BOOLEAN's are not in their entries)
            LDY #Symbols.eLo
            LDA [Symbols.SymPtr], Y
            STA tyLo
            INY
            LDA [Symbols.SymPtr], Y
            STA tyLo+1
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA tyCount
            INY
            LDA [Symbols.SymPtr], Y
            STA tyCount+1
            ORA tyCount
            if (Z)
            {
                LDA tyType
                CMP #Gen.tChar
                if (Z) { INC tyCount+1 }    // 256
                CMP #Gen.tBool
                if (Z) { LDA #2 STA tyCount }
            }
            return;
        }
        LDA tyType
        CMP #Gen.tRec
        if (Z)
        {
            LDA Symbols.SymIndex
            STA tyRec
            LDA Symbols.SymIndexH
            STA tyRec+1
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA tySize
            return;
        }
        CMP #Gen.tStr
        if (Z)
        {
            LDY #Symbols.eCount
            LDA [Symbols.SymPtr], Y
            STA tyCount
            STZ tyCount+1
        }
    }

    // ( name, name ... ): each a constant of tEnum, 0 up; tyType tEnum, tyLo 0, tyCount
    enumeration()
    {
        LDA #Gen.tEnum
        STA tyType
        STA tyFull
        loop
        {
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { Fail.ErrorExpected(); }
            Symbols.Add();
            LDA #Symbols.sConst
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
            LDA #Gen.tEnum
            INY
            STA [Symbols.SymPtr], Y
            LDA tyCount
            LDY #Symbols.eAddr
            STA [Symbols.SymPtr], Y
            INC tyCount
            if (Z) { Fail.ErrorTooMany(); }  // 256 names
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
        }
        LDA #Scanner.tRParen
        Expect();
    }

    // lo..hi, two constants of one ordinal type: tyType theirs, tyLo, tyCount
    subrange()
    {
        bound();
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        STA tyType
        STA tyFull
        LDA Gen.dVal0
        STA tyLo
        LDA Gen.dVal1
        STA tyLo+1
        LDA #Scanner.tDotDot
        Expect();
        bound();
        // the count: hi - lo + 1
        SEC
        LDA Gen.dVal0
        SBC tyLo
        STA tyCount
        LDA Gen.dVal1
        SBC tyLo+1
        STA tyCount+1
        if (V) { EOR #0x80 }                // hi < lo (signed): an error; a count past 32767 is taken
        if (MI) { Fail.ErrorConstant(); }
        INC tyCount
        if (Z) { INC tyCount+1 }
    }

    // type name = type; ...
    typeSection()
    {
        Scanner.Next();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { break; }
            // a name ^name used before it is declared has its entry (no type yet): this is it
            Symbols.Find();
            if (C)
            {
                CMP #Symbols.sType
                if (NZ) { Symbols.Add(); }  // (a duplicate: said so)
                Symbols.InScope();
                if (NC) { Symbols.Add(); }  // an outer one: this one hides it
                else
                {
                    LDY #Symbols.eFull
                    LDA [Symbols.SymPtr], Y
                    if (NZ) { Symbols.Add(); }  // (a duplicate: said so)
                }
            }
            else
            {
                Symbols.Add();
            }
            Symbols.Push();
            Scanner.Next();
            LDA #Scanner.tEq
            Expect();
            LDA Scanner.Tok
            CMP #Scanner.kRecord
            if (Z)
            {
                Symbols.Top();
                recordDef();
            }
            else
            {
                STZ tyArray
                parseType();
            }
            Symbols.Pop();
            LDA #Symbols.sType
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
            LDA tyFull
            LDY #Symbols.eFull
            STA [Symbols.SymPtr], Y
            LDA tyGen
            LDY #Symbols.eGen
            STA [Symbols.SymPtr], Y
            LDA tyArray
            if (NZ)
            {
                LDA #Symbols.stArray
                LDY #Symbols.eStore
                STA [Symbols.SymPtr], Y
                LDY #Symbols.eLo
                LDA tyLo
                STA [Symbols.SymPtr], Y
                INY
                LDA tyLo+1
                STA [Symbols.SymPtr], Y
                INY
                LDA tyElem
                STA [Symbols.SymPtr], Y
                INY
                LDA tyCount
                STA [Symbols.SymPtr], Y
                INY
                LDA tyCount+1
                STA [Symbols.SymPtr], Y
                LDY #Symbols.eParams
                LDA tySize
                STA [Symbols.SymPtr], Y
                LDY #Symbols.eRec
                LDA tyRec
                STA [Symbols.SymPtr], Y
                INY
                LDA tyRec+1
                STA [Symbols.SymPtr], Y
            }
            else
            {
                LDA tyType
                LDY #Symbols.eType
                STA [Symbols.SymPtr], Y
                CMP #Gen.tLong
                if (NC)
                {
                    // an ordinal type: its range
                    LDY #Symbols.eLo
                    LDA tyLo
                    STA [Symbols.SymPtr], Y
                    INY
                    LDA tyLo+1
                    STA [Symbols.SymPtr], Y
                    LDY #Symbols.eCount
                    LDA tyCount
                    STA [Symbols.SymPtr], Y
                    INY
                    LDA tyCount+1
                    STA [Symbols.SymPtr], Y
                    LDA tyType
                }
                CMP #Gen.tRec
                if (Z)
                {
                    // the same record type under another name: its size and fields
                    LDA tyRec
                    CMP Symbols.SymIndex
                    if (Z)
                    {
                        LDA tyRec+1
                        CMP Symbols.SymIndexH
                    }
                    if (NZ)
                    {
                        Symbols.Push();
                        LDA tyRec
                        LDX tyRec+1
                        Symbols.At();
                        LDY #Symbols.eCount
                        LDA [Symbols.SymPtr], Y
                        STA ZP.TOP0
                        LDY #Symbols.eParams
                        LDA [Symbols.SymPtr], Y
                        STA ZP.TOP1
                        LDY #Symbols.eRec
                        LDA [Symbols.SymPtr], Y
                        STA ZP.TOP2
                        INY
                        LDA [Symbols.SymPtr], Y
                        STA ZP.TOP3
                        Symbols.Pop();
                        LDA ZP.TOP0
                        LDY #Symbols.eCount
                        STA [Symbols.SymPtr], Y
                        LDA ZP.TOP1
                        LDY #Symbols.eParams
                        STA [Symbols.SymPtr], Y
                        LDY #Symbols.eRec
                        LDA ZP.TOP2
                        STA [Symbols.SymPtr], Y
                        INY
                        LDA ZP.TOP3
                        STA [Symbols.SymPtr], Y
                    }
                    LDA #Gen.tRec
                }
                CMP #Gen.tStr
                if (Z)
                {
                    LDA tyCount
                    LDY #Symbols.eCount
                    STA [Symbols.SymPtr], Y
                }
            }
            LDA #Scanner.tSemi
            Expect();
        }
    }

    // record field, ...: type; ... [case [tag :] type of labels: (fields); ...] end: the record
    // type at entry A (low), X (high) (its fields in the entries after it, each with it as its
    // eOwner). tyFull its entry in Types' table. A flat record (fields of integer, longint, real,
    // boolean, char and enumerations only) is one of the first pas's: tyType tRec, tyRec, tySize;
    // else tyGen 1.
    recordDef()
    {
        PHA
        PHX
        // an outer record's state, if this is one of its fields' types
        LDA recVars+recOwner
        PHA
        LDA recVars+recOwner+1
        PHA
        LDA recVars+recMax
        PHA
        LDA recVars+recFlat
        PHA
        LDA argOff
        PHA
        TSX
        LDA 0x0107, X                       // the type
        STA recVars+recOwner
        LDA 0x0106, X
        STA recVars+recOwner+1
        STZ recVars+recMax
        LDA #1
        STA recVars+recFlat
        STZ argOff                          // the offset
        Scanner.Next();
        LDA Symbols.ScopeStart
        PHA
        LDA Symbols.ScopeStartH
        PHA
        LDA Symbols.SymCount
        STA Symbols.ScopeStart              // the fields clash only with each other
        LDA Symbols.SymCountH
        STA Symbols.ScopeStartH
        fieldList();
        LDA #Scanner.kEnd
        Expect();
        LDA Symbols.ScopeStart              // the first field
        LDX Symbols.ScopeStartH
        Symbols.Hide();
        PLA
        STA Symbols.ScopeStartH
        PLA
        STA Symbols.ScopeStart
        // its entry in Types' table
        LDA #Types.kRec
        Types.New();
        STA tyFull
        LDA recVars+recMax
        STA tySize
        LDY #Types.ySize
        STA [Types.TypPtr], Y
        LDA recVars+recOwner
        STA tyRec
        LDY #Types.yEnt
        STA [Types.TypPtr], Y
        LDA recVars+recOwner+1
        STA tyRec+1
        INY
        STA [Types.TypPtr], Y
        LDA recVars+recFlat
        EOR #1
        STA tyGen
        // its name's entry
        LDA tyRec
        LDX tyRec+1
        Symbols.At();
        LDA #Symbols.sType
        LDY #Symbols.eKind
        STA [Symbols.SymPtr], Y
        LDA tyFull
        LDY #Symbols.eFull
        STA [Symbols.SymPtr], Y
        LDA tyGen
        LDY #Symbols.eGen
        STA [Symbols.SymPtr], Y
        LDA #Gen.tRec
        LDX tyGen
        if (NZ) { LDA tyFull }
        LDY #Symbols.eType
        STA [Symbols.SymPtr], Y
        STA tyType
        LDA tySize
        LDY #Symbols.eCount
        STA [Symbols.SymPtr], Y
        LDA Symbols.SymCount
        CLC
        SBC tyRec                           // the entries after it (fewer than 256)
        PHA
        LDA Symbols.SymCountH
        SBC tyRec+1
        if (NZ) { Fail.ErrorTooMany(); }
        PLA
        LDY #Symbols.eParams
        STA [Symbols.SymPtr], Y
        LDY #Symbols.eRec
        LDA tyRec
        STA [Symbols.SymPtr], Y
        INY
        LDA tyRec+1
        STA [Symbols.SymPtr], Y
        STZ tyArray
        // the outer record's state back
        PLA
        STA argOff
        PLA
        STA recVars+recFlat
        PLA
        STA recVars+recMax
        PLA
        STA recVars+recOwner+1
        PLA
        STA recVars+recOwner
        PLX                                 // the type
        PLA
    }

    // fields up to `end` or `)`: field, ...: type; ...; then a variant part
    fieldList()
    {
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.kEnd
            if (Z) { return; }
            CMP #Scanner.tRParen
            if (Z) { return; }
            CMP #Scanner.kCase
            if (Z) { variants(); return; }
            names();
            LDA #Scanner.tColon
            Expect();
            LDA pFirst
            PHA
            LDA pFirstH
            PHA
            LDA pCount
            PHA
            parseType();
            PLA
            STA pCount
            PLA
            STA pFirstH
            PLA
            STA pFirst
            fields();
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { return; }
            Scanner.Next();
        }
    }

    // pCount fields from pFirst, of the type parseType read, at argOff on
    fields()
    {
        LDA tyType
        CMP #Gen.tStr
        if (Z)
        {
            LDA tyGen
            if (Z) { Fail.ErrorUnsupported(); }  // strings in records: not yet
        }
        LDA tyFull
        CMP #Gen.tStr
        if (C) { STZ recVars+recFlat }      // not flat: a string, a record, an array, a pointer
        LDA tyFull
        Types.Size();
        LDA ZP.ACCH
        if (NZ) { Fail.ErrorTooMany(); }
        LDA ZP.ACCL
        STA pTemp                           // its size
        LDA pFirst
        LDX pFirstH
        loop
        {
            LDY pCount
            if (Z) { break; }
            Symbols.At();
            LDA #Symbols.sField
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
            LDA tyFull
            INY
            STA [Symbols.SymPtr], Y         // eType
            LDA argOff
            LDY #Symbols.eAddr
            STA [Symbols.SymPtr], Y
            LDA recVars+recOwner
            LDY #Symbols.eOwner
            STA [Symbols.SymPtr], Y
            INY
            LDA recVars+recOwner+1
            STA [Symbols.SymPtr], Y
            LDA pTemp
            CLC
            ADC argOff
            if (C) { Fail.ErrorTooMany(); }
            STA argOff
            CMP recVars+recMax
            if (C) { STA recVars+recMax }
            LDA Symbols.SymIndex
            LDX Symbols.SymIndexH
            INC A
            if (Z) { INX }
            DEC pCount
        }
    }

    // case [tag :] type of labels : (fields); ...: each variant from the same offset; the record
    // as long as its longest
    variants()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        Scanner.Mark();
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tColon
        if (Z)
        {
            // a tag field
            Scanner.Back();
            names();
            LDA #Scanner.tColon
            Expect();
            LDA pFirst
            PHA
            LDA pFirstH
            PHA
            LDA pCount
            PHA
            typeName();
            PLA
            STA pCount
            PLA
            STA pFirstH
            PLA
            STA pFirst
            fields();
        }
        else
        {
            Scanner.Back();
            typeName();                     // no tag: its type only
        }
        LDA #Scanner.kOf
        Expect();
        LDA argOff
        PHA                                 // where each variant starts
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.kEnd
            if (Z) { break; }
            CMP #Scanner.tRParen
            if (Z) { break; }
            // its labels: constants, not used
            loop
            {
                LDA Scanner.Tok
                CMP #Scanner.tColon
                if (Z) { break; }
                CMP #Scanner.tEof
                if (Z) { Fail.ErrorExpected(); }
                Scanner.Next();
            }
            Scanner.Next();
            LDA #Scanner.tLParen
            Expect();
            PLA
            PHA
            STA argOff
            fieldList();
            LDA #Scanner.tRParen
            Expect();
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { break; }
            Scanner.Next();
        }
        PLA
        LDA recVars+recMax
        STA argOff
    }

    const string tMethod   = "%m()|{|";
    const string tLeave    = "CLC|LDA CRuntime.FPL|ADC #%n|STA CRuntime.FPL|BCC +2|INC CRuntime.FPH|";
    const string tLeaveS   = "LDA #%n|PFrame.Leave();|";

    // SymPtr = the routine routine() declares: its entry on the stack, under the caller's return
    topRoutine()
    {
        TSX
        LDA 0x0103, X
        PHA
        LDA 0x0104, X
        PLX
        Symbols.At();
    }

    // a routine's strings (stRef with one of these in eRec; 0: a var parameter, not its own)
    const byte strValue = 1;                // by value: the call made it
    const byte strLocal = 2;                // its variable: made at its start
    const string tStrSlot   = "LDY #%n|";
    const string tStrNew    = "LDA #%n|PLocal.New();|";
    const string tStrFree   = "PLocal.Free();|";
    const string tStrResult = "PLocal.Result();|";

    // CurFunc's strings, its result among them: A = strLocal: made; 0: the result into Sb, all
    // given back (the parameters too)
    strings()
    {
        STA argOff
        curFunc();
        LDY #Symbols.eParams
        LDA [Symbols.SymPtr], Y
        STA pCount
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sFunc
        if (Z)
        {
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tStr
            if (Z)
            {
                LDA argOff
                if (Z)
                {
                    LDA #(tStrResult % 256)
                    LDY #(tStrResult / 256)
                    Gen.LocalFmt();
                }
                else
                {
                    LDA #0
                    stringNew();
                }
            }
        }
        LDA argOff
        if (Z)
        {
            // the parameters: after the routine (a forward one's are not in the scope)
            curFunc();
            loop
            {
                LDA pCount
                if (Z) { break; }
                DEC pCount
                nextEntry();
                LDA #strValue
                string();
            }
        }
        LDA Symbols.ScopeStart
        LDX Symbols.ScopeStartH
        loop
        {
            CPX Symbols.SymCountH
            if (Z) { CMP Symbols.SymCount }
            if (Z) { break; }
            Symbols.At();
            LDA #strLocal
            string();
            LDA Symbols.SymIndex
            LDX Symbols.SymIndexH
            INC A
            if (Z) { INX }
        }
    }

    curFunc() { LDA CurFunc LDX CurFuncH Symbols.At(); }

    nextEntry()
    {
        LDA Symbols.SymIndex
        LDX Symbols.SymIndexH
        INC A
        if (Z) { INX }
        Symbols.At();
    }

    // the entry at SymPtr, if it is this routine's string of the kind A: made or given back
    string()
    {
        LDY #Symbols.eRec
        CMP [Symbols.SymPtr], Y
        if (NZ) { return; }
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sVar
        if (NZ) { return; }
        INY
        LDA [Symbols.SymPtr], Y
        CMP #Gen.tStr
        if (NZ) { return; }
        INY
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stRef
        if (NZ) { return; }
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        CMP Level
        if (NZ) { return; }                 // (a routine's inside it)
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        LDX argOff
        if (NZ) { stringNew(); return; }
        stringSlot();
        LDA #(tStrFree % 256)
        LDY #(tStrFree / 256)
        Gen.LocalFmt();
    }

    // the string of the entry at SymPtr made, its address at A in the frame
    stringNew()
    {
        stringSlot();
        LDY #Symbols.eCount
        LDA [Symbols.SymPtr], Y
        STA Gen.FmtNumL
        LDA #(tStrNew % 256)
        LDY #(tStrNew / 256)
        Gen.LocalFmt();
    }

    stringSlot()
    {
        STA Gen.FmtNumL
        LDA #(tStrSlot % 256)
        LDY #(tStrSlot / 256)
        Gen.Fmt();
    }

    // procedure name [(parameters)]; block;   function name [(parameters)] : type; block;
    routine()
    {
        LDA Scanner.Tok
        PHA                                 // procedure or function
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        // the body of a routine declared forward in this scope: its heading is known
        Symbols.Find();
        if (C)
        {
            Symbols.InScope();
            if (C)
            {
                LDY #Symbols.eLocals
                LDA [Symbols.SymPtr], Y
                CMP #0xFF
                if (Z)
                {
                    PLA
                    LDA Symbols.ScopeStart
                    PHA
                    LDA Symbols.ScopeStartH
                    PHA
                    LDA Symbols.SymCount
                    PHA
                    LDA Symbols.SymCountH
                    PHA                     // the entries to keep at its end
                    LDA Symbols.SymIndex
                    PHA
                    LDA Symbols.SymIndexH
                    PHA                     // the routine
                    LDY #Symbols.eParams
                    LDA [Symbols.SymPtr], Y
                    STA Symbols.markVars
                    LDA Symbols.SymIndex
                    LDX Symbols.SymIndexH
                    INC A
                    if (Z) { INX }
                    LDY #0
                    Symbols.Mark();         // its parameters seen again
                    LDA Symbols.SymCount
                    STA Symbols.ScopeStart
                    LDA Symbols.SymCountH
                    STA Symbols.ScopeStartH
                    Scanner.Next();
                    LDA #Scanner.tSemi
                    Expect();
                    JMP block
                }
            }
        }
        Symbols.Add();
        INC Routines
        PLA
        LDX #Symbols.sProc
        CMP #Scanner.kFunction
        if (Z) { LDX #Symbols.sFunc }
        TXA
        LDY #Symbols.eKind
        STA [Symbols.SymPtr], Y
        LDA Level
        INC A
        LDY #Symbols.eLevel
        STA [Symbols.SymPtr], Y
        // the routine's scope: its parameters on
        LDA Symbols.ScopeStart
        PHA
        LDA Symbols.ScopeStartH
        PHA
        LDA #0
        PHA
        PHA                                 // 0: its parameters are kept at its end
        LDA Symbols.SymIndex
        PHA
        LDA Symbols.SymIndexH
        PHA                                 // the routine
        LDA Symbols.SymIndex
        LDX Symbols.SymIndexH
        INC A
        if (Z) { INX }
        STA Symbols.ScopeStart
        STX Symbols.ScopeStartH
        Scanner.Next();
        STZ argOff
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            loop
            {
                STZ pRef
                LDA Scanner.Tok
                CMP #Scanner.kVar
                if (Z)
                {
                    INC pRef                // var: each one its variable's address
                    Scanner.Next();
                }
                names();
                LDA #Scanner.tColon
                Expect();
                typeName();
                // Desig's: an array, a record by value, one of the new kinds
                LDA tyGen
                ORA tyArray
                if (Z)
                {
                    LDA tyType
                    CMP #Gen.tRec
                    if (Z)
                    {
                        LDA pRef
                        if (Z) { INC tyGen }
                    }
                }
                else
                {
                    LDA #1
                    STA tyGen
                    LDA tyFull
                    STA tyType
                }
                LDA tyType
                CMP #Gen.tStr
                if (Z)
                {
                    // by value: its own copy's address, as a var one's but the routine's
                    LDX pRef
                    STZ tyRec
                    if (Z) { LDA #strValue STA tyRec STA pRef }
                }
                LDA pFirst
                LDX pFirstH
                loop
                {
                    Symbols.At();
                    LDA #Symbols.sVar
                    LDY #Symbols.eKind
                    STA [Symbols.SymPtr], Y
                    LDA tyType
                    LDX tyGen
                    if (NZ) { LDA tyFull }
                    INY
                    STA [Symbols.SymPtr], Y
                    LDA tyFull
                    LDY #Symbols.eFull
                    STA [Symbols.SymPtr], Y
                    LDA tyGen
                    if (Z)
                    {
                        LDA #Symbols.stFrame
                        LDX pRef
                        if (NZ) { LDA #Symbols.stRef }
                    }
                    else
                    {
                        LDA #Symbols.stGenFrame
                        LDX pRef
                        if (NZ) { LDA #Symbols.stGenRef }
                    }
                    LDY #Symbols.eStore
                    STA [Symbols.SymPtr], Y
                    LDA Level
                    INC A
                    LDY #Symbols.eLevel
                    STA [Symbols.SymPtr], Y
                    LDA argOff
                    LDY #Symbols.eLo
                    STA [Symbols.SymPtr], Y
                    LDY #Symbols.eCount
                    LDA tyCount
                    STA [Symbols.SymPtr], Y     // a string's n
                    LDY #Symbols.eRec
                    LDA tyRec
                    STA [Symbols.SymPtr], Y     // a var record's type; a string's strValue, or 0
                    INY
                    LDA tyRec+1
                    STA [Symbols.SymPtr], Y
                    LDA tyType
                    Gen.Width();
                    LDX tyGen
                    if (NZ)
                    {
                        LDA tyFull
                        Types.Size();
                        LDA ZP.ACCH
                        if (NZ) { Fail.ErrorTooMany(); }
                        LDA ZP.ACCL
                    }
                    LDX pRef
                    if (NZ) { LDA #2 }      // an address
                    CLC
                    ADC argOff
                    STA argOff
                    LDA Symbols.SymIndex
                    LDX Symbols.SymIndexH
                    INC A
                    if (Z) { INX }
                    DEC pCount
                    if (Z) { break; }
                }
                LDA Scanner.Tok
                CMP #Scanner.tSemi
                if (NZ) { break; }
                Scanner.Next();
            }
            LDA #Scanner.tRParen
            Expect();
        }
        // the routine's parameters and their bytes
        topRoutine();
        LDA Symbols.SymCount
        SEC
        SBC Symbols.ScopeStart
        LDY #Symbols.eParams
        STA [Symbols.SymPtr], Y
        LDA argOff
        INY
        STA [Symbols.SymPtr], Y         // eArgs
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sFunc
        if (Z)
        {
            LDA #Scanner.tColon
            Expect();
            Symbols.Push();
            typeName();
            Symbols.Pop();
            LDY #Symbols.eCount
            LDA tyCount                     // a string's n
            STA [Symbols.SymPtr], Y
            LDA tyType
            LDY #Symbols.eType
            STA [Symbols.SymPtr], Y
        }
        LDA #Scanner.tSemi
        Expect();
        LDA Scanner.Tok
        CMP #Scanner.kForward
        if (Z)
        {
            LDA ov+3
            if (NZ) { Fail.ErrorUnsupported(); }
            // its heading now, its block later: eLocals 0xFF until then
            topRoutine();
            LDA #0xFF
            LDY #Symbols.eLocals
            STA [Symbols.SymPtr], Y
            Scanner.Next();
            JMP tail
        }
        // its block
    block:
        LDA Level
        PHA
        LDA FrameNext
        PHA
        LDA CurFunc
        PHA
        LDA CurFuncH
        PHA
        INC Level
        LDA Level
        CMP #maxLevel
        if (C) { Fail.ErrorTooMany(); }
        levelBit();
        EOR #0xFF
        AND display
        STA display                         // nothing inside it has used its variables yet
        TSX
        LDA 0x0106, X                       // the routine
        STA CurFunc
        LDA 0x0105, X
        STA CurFuncH
        TAX
        LDA CurFunc
        Symbols.At();
        STZ FrameNext
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sFunc
        if (Z)
        {
            LDY #Symbols.eType              // its result: offset 0
            LDA [Symbols.SymPtr], Y
            Gen.Width();
            CMP #0
            if (Z) { LDA #2 }               // a string's: its address
            STA FrameNext
        }
        LDA ov+3
        if (NZ) { overHead(); }
        // its with and for statements' slots, counted ahead (its routines' too)
        slotsAhead();
        LDX Level
        STA slotBytes, X
        STZ frozen, X
        Declarations();
        LDX Level
        LDA frozen, X
        if (Z) { freeze(); }
        LDA CurFunc
        LDX CurFuncH
        Symbols.At();
        LDX ov+3
        if (NZ) { LDX Level DEX }
        else    { LDX #1 }
        if (Z)
        {
            LDA #(tOverHead % 256)
            LDY #(tOverHead / 256)
        }
        else
        {
            LDA #(tMethod % 256)
            LDY #(tMethod / 256)
        }
        Gen.Fmt();
        INC AsmOut.depth
        LDA FrameNext
        if (NZ)
        {
            STA Gen.FmtNumL
            LDA #(Expr.tEnterS % 256)
            STA Gen.alt
            LDA #(Expr.tEnterS / 256)
            STA Gen.alt+1
            LDA #(Expr.tEnter % 256)
            LDY #(Expr.tEnter / 256)
            LDX #Gen.uRuntime
            Gen.CallEither();
        }
        // a routine inside it uses its variables: its frame in the display while it runs
        LDA Level
        levelBit();
        AND display
        if (NZ)
        {
            LDX Level
            LDA display, X
            STA Gen.FmtNumL
            LDA #(tDisplayIn % 256)
            LDY #(tDisplayIn / 256)
            Gen.Fmt();
        }
        LDA #strLocal
        strings();
        exitStart();
#ifdef PAS_OVERLAY
        JSR PasSym.Pas_Compound            // the statements: pas.002, through pas's stub
#else
        Compound();
#endif
        exitEnd();
        LDA #0
        strings();
        LDA CurFunc
        LDX CurFuncH
        Symbols.At();
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sFunc
        if (Z)
        {
            // its value into TOP
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tStr
            if (NZ)                         // (a string's is in Sb)
            {
                STA Gen.dType
                LDA #Gen.kFrame
                STA Gen.dKind
                STZ Gen.dVal0
                LDX #Gen.D
                LDA Gen.dType
                Gen.LoadTop();
            }
            LDA CurFunc
            LDX CurFuncH
            Symbols.At();
        }
        LDA Level
        levelBit();
        AND display
        if (NZ)
        {
            LDX Level
            LDA display, X
            STA Gen.FmtNumL
            LDA #(tDisplayOut % 256)
            LDY #(tDisplayOut / 256)
            Gen.Fmt();
            LDA CurFunc
            LDX CurFuncH
            Symbols.At();
        }
        LDY #Symbols.eArgs
        LDA [Symbols.SymPtr], Y
        CLC
        ADC FrameNext
        if (C) { Fail.ErrorTooMany(); }
        if (NZ)
        {
            STA Gen.FmtNumL
            LDA #(tLeaveS % 256)
            STA Gen.alt
            LDA #(tLeaveS / 256)
            STA Gen.alt+1
            LDA #(tLeave % 256)
            LDY #(tLeave / 256)
            LDX #Gen.uRuntime
            Gen.CallEither();
        }
        endMethod();
        LDA defer+1
        if (NZ) { Deferred(); }
        LDA ov+3
        if (NZ) { overBack(); }
        PLA
        STA CurFuncH
        PLA
        STA CurFunc
        PLA
        STA FrameNext
        PLA
        STA Level
        // its locals go; its parameters stay, hidden, for its calls
    tail:
        PLX                                 // the routine (high)
        PLA                                 // (low)
        Symbols.At();
        PLA
        TAX                                 // the entries to keep (high)
        PLA                                 // (low; 0: up to its parameters)
        STA pTemp
        ORA #0
        if (Z) { CPX #0 }
        if (Z)
        {
            LDY #Symbols.eParams
            LDA [Symbols.SymPtr], Y
            SEC
            ADC Symbols.SymIndex
            STA Symbols.SymCount
            LDA Symbols.SymIndexH
            ADC #0
            STA Symbols.SymCountH
            Symbols.Cut();
            LDA Symbols.SymIndex
            LDX Symbols.SymIndexH
            INC A
            if (Z) { INX }
            Symbols.Hide();
        }
        else
        {
            LDA pTemp                       // a forward routine's body: what was there before it
            STA Symbols.SymCount
            STX Symbols.SymCountH
            Symbols.Cut();
            LDY #Symbols.eParams
            LDA [Symbols.SymPtr], Y
            STA Symbols.markVars
            LDA Symbols.SymIndex
            LDX Symbols.SymIndexH
            INC A
            if (Z) { INX }
            LDY #0x80
            Symbols.Mark();
        }
        PLA
        STA Symbols.ScopeStartH
        PLA
        STA Symbols.ScopeStart
        LDA #Scanner.tSemi
        Expect();
    }

    // an overlay's block starts (Level 1): what follows is in its file
    overHead()
    {
        LDX Level
        DEX
        if (NZ) { return; }
        Gen.FlushStrings();                 // the program's own string constants stay in it
        LDA ov
        STA Gen.FmtNumL
        LDA #(tOver % 256)
        LDY #(tOver / 256)
        Gen.Fmt();
        LDA ov+2
        if (Z)
        {
            INC ov+1
            LDA ov+1
            CMP #16                         // (POvl's tables)
            if (Z) { Fail.ErrorTooMany(); }
            LDA #(tOverFirst % 256)
            LDY #(tOverFirst / 256)
            Gen.Fmt();
        }
        LDA #(tOverEnd % 256)
        LDY #(tOverEnd / 256)
        Gen.Fmt();
    }

    // and ends: the program again, with its stub
    overBack()
    {
        LDX Level
        DEX
        if (NZ) { return; }
        LDA CurFunc
        LDX CurFuncH
        Symbols.At();
        LDA #(tOverBack % 256)
        LDY #(tOverBack / 256)
        Gen.Fmt();
        LDA ov
        STA Gen.FmtNumL
        LDA ov+1
        STA Gen.FmtNumH
        LDA #(tOverBack2 % 256)
        LDY #(tOverBack2 / 256)
        Gen.Fmt();
    }

    // ---- statements -------------------------------------------------

    // begin statement {; statement} end
    Compound()
    {
        LDA #Scanner.kBegin
        Expect();
        loop
        {
            deferDue();
            if (C)
            {
                LDA #255
                deferTry();                 // a run of them put off
            }
            if (NC) { Statement(); }
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { break; }
            Scanner.Next();
        }
        LDA #Scanner.kEnd
        Expect();
    }

    // ---- a long method: statements put off, each compiled later in its own method -------
    // Once a method has written deferAt * 256 lines, a statement that has no goto, label, Exit
    // or Break, outside a with and a pointer loop, is tried first with nothing written; then
    // pas writes a call to dLNNNN and keeps the statement's place (Scanner's Mark) in the pool's
    // top (Gen.qLow): after the routine, Deferred compiles it again as dLNNNN (whose own
    // statements may be put off too). asm reads a method whole, so none gets too long for it.
    const byte deferAt = 0x20;              // from 288 lines on (0x120)

    // C set once the method has written 288 lines
    deferDue()
    {
        LDA Gen.lines+1
        CMP #2
        if (C) { return; }
        CMP #1
        if (NC) { return; }
        LDA Gen.lines
        CMP #deferAt
    }
    const byte[] defer = { 0, 0 };          // not 0: the statement tried may not be put off; the statements put off
    const byte[] dHere = { 0, 0, 0, 0, 0, 0, 0 };   // Deferred's: where the source was (pas has it)
    const byte[] dSemi = { 0, 0, 0, 0, 0, 0, 0, 0, 0 };   // deferTry's trial: the last ';' (Mark) and the lines then
    const byte[] dSlot = { 0, 0, 0, 0, 0, 0 };   // deferTry's: the place kept (2), the most, how many, a case's selector (2)
    const string tDeferCall = "d%l();|";

    // statements at Tok put off (A: up to so many, separated by ';', some 256 lines of them)?
    // C set if they were (their call written)
    deferTry()
    {
        TAX
        LDA Gen.mute
        ORA Desig.withState+Desig.WithDepth
        ORA Loops.trCount
        if (NZ) { CLC return; }
        STX dSlot+2                         // the most
        // 12 bytes below the queue (Mark, the method's label, how many, a case's selector), a page
        // above the strings at least
        SEC
        LDA Gen.qLow
        SBC #12
        STA dSlot
        STA ZP.IDXL
        LDA Gen.qLow+1
        SBC #0
        STA dSlot+1
        STA ZP.IDXH
        SEC
        SBC Gen.poolEndH
        CMP #2
        if (NC) { CLC return; }
        Scanner.Mark();
        Scanner.SaveMark();
        LDA Gen.poolEndL                    // what the trial takes, given back after it
        PHA
        LDA Gen.poolEndH
        PHA
        LDA Gen.strOff
        PHA
        LDA Gen.strBase
        PHA
        LDA Gen.strBase+1
        PHA
        LDX Level
        LDA slotNext, X
        PHA
        LDA Gen.lines
        PHA
        LDA Gen.lines+1
        PHA
        STZ Gen.lines
        STZ Gen.lines+1
        LDA dSlot+4
        PHA
        LDA dSlot+5
        PHA
        LDA GlobNext
        PHA
        // the trial: compiled with nothing written, its lines counted
        INC Gen.mute
        STZ defer
        STZ dSlot+3                         // how many (0: a case's rest of arms)
        LDA dSlot+2
        if (Z)
        {
            LDA dSlot+4                     // the selector: address, type
            PHA
            LDA dSlot+5
            PHA
            caseArms();
            PLA
            PLA
        }
        loop
        {
            LDA dSlot+2
            if (Z) { break; }
            Statement();
            LDA defer
            if (NZ)
            {
                // one that may not be put off: the run ends before it (at the ';' kept), if any
                LDA dSlot+3
                if (Z) { break; }
                LDA #(dSemi % 256)
                STA ZP.IDXL
                LDA #(dSemi / 256)
                STA ZP.IDXH
                Scanner.BackTo();
                LDY #7
                LDA [ZP.IDX], Y
                STA Gen.lines
                INY
                LDA [ZP.IDX], Y
                STA Gen.lines+1
                STZ defer
                break;
            }
            INC dSlot+3
            LDA dSlot+3
            CMP dSlot+2
            if (Z) { break; }
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { break; }
            LDA Gen.lines+1
            if (NZ) { break; }              // (enough for one method)
            Scanner.Mark();                 // the ';', and the lines so far
            LDA #(dSemi % 256)
            STA ZP.IDXL
            LDA #(dSemi / 256)
            STA ZP.IDXH
            Scanner.SaveMark();
            LDY #7
            LDA Gen.lines
            STA [ZP.IDX], Y
            INY
            LDA Gen.lines+1
            STA [ZP.IDX], Y
            Scanner.Next();
        }
        DEC Gen.mute
        // zero page the trial took, given back (a slot it kept for later: let go)
        PLA
        STA GlobNext
        CMP Gen.widthAt+1
        if (NC) { STZ Gen.widthAt+1 }
        LDX #8
        loop
        {
            LDA display, X
            if (NZ)
            {
                CMP GlobNext
                if (C) { STZ display, X }
            }
            DEX
            if (Z) { break; }
        }
        PLA
        STA dSlot+5
        PLA
        STA dSlot+4
        LDA Gen.lines+1
        if (Z)
        {
            LDA Gen.lines
            CMP #8
            if (NC) { INC defer }           // (a few lines: not worth a method)
        }
        PLA
        STA Gen.lines+1
        PLA
        STA Gen.lines
        PLA
        LDX Level
        STA slotNext, X
        PLA
        STA Gen.strBase+1
        PLA
        STA Gen.strBase
        PLA
        STA Gen.strOff
        PLA
        STA Gen.poolEndH
        PLA
        STA Gen.poolEndL
        LDA dSlot
        STA ZP.IDXL
        LDA dSlot+1
        STA ZP.IDXH
        LDA defer
        if (NZ)
        {
            Scanner.BackTo();               // compiled here after all
            CLC
            return;
        }
        Gen.NewLabel();
        LDY #7
        LDA Gen.FmtLabelL
        STA [ZP.IDX], Y
        INY
        LDA Gen.FmtLabelH
        STA [ZP.IDX], Y
        INY
        LDA dSlot+3
        STA [ZP.IDX], Y
        INY
        LDA dSlot+4
        STA [ZP.IDX], Y
        INY
        LDA dSlot+5
        STA [ZP.IDX], Y
        LDA ZP.IDXL
        STA Gen.qLow
        LDA ZP.IDXH
        STA Gen.qLow+1
        INC defer+1
        LDA #(tDeferCall % 256)
        LDY #(tDeferCall / 256)
        Gen.Fmt();
        SEC
    }

    // A statements, separated by ';', or (A = 0) a case's rest of arms on the selector at X
    // (its address), Y (its type): pas.002's second entry, Deferred's
    Run()
    {
        CMP #0
        if (Z)
        {
            PHX
            PHY
            caseArms();
            PLA
            PLA
            return;
        }
        loop
        {
            PHA
            Statement();
            PLA
            DEC A
            if (Z) { break; }
            PHA
            Scanner.Next();                 // (the ';')
            PLA
        }
    }

    Statement()
    {
        deferDue();
        if (C)
        {
            LDA #1
            deferTry();
            if (C) { return; }
        }
        STZ Desig.ArrSize
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (Z) { labelled(); return; }
        switch (A)
        {
            case Scanner.tIdent:   { identStatement(); }
            case Scanner.kBegin:   { Compound(); }
            case Scanner.kIf:      { ifStatement(); }
            case Scanner.kWhile:   { whileStatement(); }
            case Scanner.kRepeat:  { repeatStatement(); }
            case Scanner.kFor:     { forStatement(); }
            case Scanner.kCase:    { caseStatement(); }
            case Scanner.kGoto:    { gotoStatement(); }
            case Scanner.kWith:    { withStatement(); }
        }
    }

    // The routine's frame is laid out (its locals are known, and its routines are next or its
    // statements): its with and for slots after the locals, its parameters after them
    freeze()
    {
        LDX Level
        LDA #1
        STA frozen, X
        LDA FrameNext
        STA slotNext, X
        CLC
        ADC slotBytes, X
        if (C) { Fail.ErrorTooMany(); }
        STA FrameNext
        STA slotEnd, X
        LDA CurFunc
        LDX CurFuncH
        Symbols.At();
        LDA FrameNext
        LDY #Symbols.eLocals
        STA [Symbols.SymPtr], Y
        LDY #Symbols.eParams
        LDA [Symbols.SymPtr], Y
        STA pCount
        loop
        {
            LDA pCount
            if (Z) { break; }
            DEC pCount
            LDA Symbols.SymIndex
            LDX Symbols.SymIndexH
            INC A
            if (Z) { INX }
            Symbols.At();
            LDY #Symbols.eLo
            LDA [Symbols.SymPtr], Y
            CLC
            ADC FrameNext
            if (C) { Fail.ErrorTooMany(); }
            LDY #Symbols.eAddr
            STA [Symbols.SymPtr], Y
        }
    }

    // A = 2 bytes for each record of the with statements and each for statement from here
    // (after a routine's heading) to the routine's end, its routines' among them: read ahead
    // and back
    slotsAhead()
    {
        Scanner.Mark();
        LDA #0
        PHA                                 // the count
        STZ pTemp                           // begin / case / record ... end depth
        LDA #1
        STA pCount                          // blocks to end: its own, and its routines'
        STZ pFirst                          // what opened depth 1
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.tEof
            if (Z) { break; }
            CMP #Scanner.kCase
            if (Z)
            {
                LDX pFirst
                CPX #Scanner.kRecord
                if (Z) { LDA #0 }           // (a variant part: the record's end closes it)
            }
            CMP #Scanner.kBegin
            if (Z) { LDA #Scanner.kCase }
            CMP #Scanner.kRecord
            if (Z) { LDA #Scanner.kCase }
            CMP #Scanner.kCase
            if (Z)
            {
                LDA pTemp
                if (Z)
                {
                    LDA Scanner.Tok
                    STA pFirst
                }
                INC pTemp
            }
            LDA Scanner.Tok
            CMP #Scanner.kEnd
            if (Z)
            {
                DEC pTemp
                if (Z)
                {
                    LDA pFirst
                    CMP #Scanner.kBegin
                    if (Z)
                    {
                        DEC pCount
                        if (Z) { break; }
                    }
                }
            }
            LDA Scanner.Tok
            CMP #Scanner.kProcedure
            if (Z) { INC pCount }
            CMP #Scanner.kFunction
            if (Z) { INC pCount }
            CMP #Scanner.kForward
            if (Z) { DEC pCount }
            CMP #Scanner.kFor
            if (Z)
            {
                PLA
                INC A                       // its limit's slot
                PHA
            }
            CMP #Scanner.kWith
            if (Z)
            {
                PLA
                INC A
                PHA
                loop
                {
                    Scanner.Next();
                    LDA Scanner.Tok
                    CMP #Scanner.kDo
                    if (Z) { break; }
                    CMP #Scanner.tEof
                    if (Z) { break; }
                    CMP #Scanner.tComma
                    if (Z)
                    {
                        PLA
                        INC A
                        PHA
                    }
                }
            }
            Scanner.Next();
        }
        Scanner.Back();
        PLA
        ASL A
        if (C) { Fail.ErrorTooMany(); }
    }

    const string tDisplayIn  = "LDA %n|PHA|LDA %n+1|PHA|LDA CRuntime.FPL|STA %n|LDA CRuntime.FPH|STA %n+1|";
    const string tDisplayOut = "PLA|STA %n+1|PLA|STA %n|";

    // A = the bit of level A (1-7) in display+0
    levelBit()
    {
        TAX
        LDA #0
        SEC
        loop
        {
            ROL A
            DEX
            if (Z) { break; }
        }
    }

    // A = the display's zero page for level A, which a routine inside it uses (taken the first
    // time; the level's routine then keeps its frame there)
    Display()
    {
        PHA
        levelBit();
        ORA display
        STA display
        PLX
        LDA display, X
        if (NZ) { return; }
        PHX
        LDA #2
        Temp();
        PLX
        STA display, X
    }

    // label n, ...;: each an entry (sLabel) named by its number (0xFF and its 2 bytes), with a
    // label of the method's (eAddr, 2 bytes)
    labelSection()
    {
        loop
        {
            Scanner.Next();
            labelName();
            Symbols.Add();
            LDA #Symbols.sLabel
            LDY #Symbols.eKind
            STA [Symbols.SymPtr], Y
            LDA Level
            LDY #Symbols.eLevel
            STA [Symbols.SymPtr], Y
            Gen.NewLabel();
            LDA Gen.FmtLabelL
            LDY #Symbols.eAddr
            STA [Symbols.SymPtr], Y
            LDA Gen.FmtLabelH
            INY
            STA [Symbols.SymPtr], Y
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
        }
        LDA #Scanner.tSemi
        Expect();
    }

    // IdBuf = the name of the label whose number is the token
    labelName()
    {
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (NZ) { Fail.ErrorExpected(); }
        LDA #0xFF
        STA Fail.IdBuf
        LDA Scanner.TokNum0
        STA Fail.IdBuf+1
        LDA Scanner.TokNum1
        STA Fail.IdBuf+2
        LDA #3
        STA Scanner.IdLen
    }

    // SymPtr = the label whose number is the token, with its label in FmtLabel
    findLabel()
    {
        labelName();
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        CMP #Symbols.sLabel
        if (NZ) { Fail.ErrorExpected(); }
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        STA Gen.FmtLabelL
        INY
        LDA [Symbols.SymPtr], Y
        STA Gen.FmtLabelH
    }

    // n: statement
    const string tFarTail = "JMP go%l|";
    const string tFarHead = "go%l()|{|";

    // A label of the program's statements that a routine goes to (goto) is the start of a method
    // of its own, goL..., which the statements before it go on to: a routine's goto jumps there
    labelled()
    {
        INC defer                           // (not put off: a goto may come to it)
        findLabel();
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y             // (a label's: not 0 when a routine goes to it)
        TAX
        LDA Gen.mute
        if (NZ) { LDX #0 }                  // in a trial (deferTry) no method ends: the run stops before it
        TXA
        if (NZ)
        {
            LDA #(tFarTail % 256)
            LDY #(tFarTail / 256)
            Gen.Fmt();
            Gen.PushLabel();
            endMethod();
            Gen.PullLabel();
            LDA #(tFarHead % 256)
            LDY #(tFarHead / 256)
            Gen.Fmt();
            LDA ov
            if (NZ)
            {
                LDA #(tOverUnwind % 256)
                LDY #(tOverUnwind / 256)
                Gen.Fmt();
            }
            INC AsmOut.depth
        }
        else
        {
            Gen.PlaceLabel();
        }
        Scanner.Next();
        LDA #Scanner.tColon
        Expect();
        Statement();
    }

    // goto n (a label of the same routine)
    const string tGotoMain = "LDX PRuntime.BreakSP|TXS|JMP go%l|";

    // goto n: a label of the same routine, or from a routine one of the program's statements'
    // (not inside a structured statement: see labelled; the stack as the program's statements
    // have it, the frames left are not given back)
    gotoStatement()
    {
        INC defer                           // (not put off)
        Scanner.Next();
        findLabel();
        LDY #Symbols.eLevel
        LDA [Symbols.SymPtr], Y
        CMP Level
        if (NZ)
        {
            CMP #0
            if (NZ) { Fail.ErrorUnsupported(); }  // an outer routine's label: not yet
            LDA #1
            LDY #Symbols.eType
            STA [Symbols.SymPtr], Y         // (labelled: a method of its own)
            LDA #(tGotoMain % 256)
            LDY #(tGotoMain / 256)
            LDX #Gen.uPas
            Gen.Call();
            Scanner.Next();
            return;
        }
        Gen.Jump();
        Scanner.Next();
    }

    // with r, ... do statement: the records' fields are names in the statement
    withStatement()
    {
        LDA Desig.withState+Desig.WithDepth
        PHA
        loop
        {
            Scanner.Next();
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { Fail.ErrorExpected(); }
            Symbols.Find();
            if (NC) { Fail.ErrorUnknown(); }
            Desig.variableKind();
            Desig.WithRecord();
            LDA Scanner.Tok
            CMP #Scanner.tComma
            if (NZ) { break; }
        }
        LDA #Scanner.kDo
        Expect();
        Statement();
        PLA
        STA Desig.withState+Desig.WithDepth
    }

    // A = a slot of 2 bytes for a with's record's address: C set: at that frame offset (the
    // routine's, which counted its with records before its statements), else in zero page
    WithSlot()
    {
        LDA Level
        if (Z)
        {
            LDA #2
            Temp();
            CLC
            return;
        }
        LDX Level
        LDA slotNext, X
        CMP slotEnd, X
        if (C) { Fail.ErrorInternal(); }
        PHA
        CLC
        ADC #2
        STA slotNext, X
        PLA
        SEC
    }

    // an assignment or a call
    identStatement()
    {
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        switch (A)
        {
            case Symbols.sVar:  { assignment(); }
            case Symbols.sWithField: { Desig.WithAssign(); }
            case Symbols.sProc: { Expr.CallRoutine(); }
            case Symbols.sFunc:
            {
                LDA Symbols.SymIndex
                CMP CurFunc
                if (Z)
                {
                    LDA Symbols.SymIndexH
                    CMP CurFuncH
                }
                if (Z)
                {
                    // the current function's name := its value?
                    Scanner.Mark();
                    Scanner.Next();
                    LDA Scanner.Tok
                    PHA
                    Scanner.Back();
                    PLA
                    CMP #Scanner.tAssign
                    if (Z) { result(); return; }
                }
                Expr.CallRoutine();
            }
            case Symbols.sBuiltin:
            {
                LDY #Symbols.eAddr
                LDA [Symbols.SymPtr], Y
                CMP #Symbols.bWrite
                if (Z) { write(); return; }
                CMP #Symbols.bMem
                if (Z) { memWrite(); return; }
                CMP #Symbols.bWriteln
                if (Z) { write(); return; }
                CMP #Symbols.bExit
                if (Z) { wayOut(); return; }
                CMP #Symbols.bBreak
                if (Z) { wayOut(); return; }
                Expr.MoreStatement();       // (it refuses a function)
            }
            default: { Fail.ErrorExpected(); }
        }
    }

    // (the templates for pushing TOP and pulling IDY are Expr.tPushTop and Desig.tPullIdy: one copy each)
    const string tMemWrite = "PLA|STA ZP.IDYH|PLA|STA ZP.IDYL|LDA ZP.TOP0|STA [ZP.IDYL]|";

    // Mem[address] := value (Tok is MEM): the value's low byte there (an integer, char, boolean
    // or enumeration)
    memWrite()
    {
        Expr.MemAddress();
        LDA #(Expr.tPushTop % 256)
        LDY #(Expr.tPushTop / 256)
        Gen.Fmt();
        LDA #Scanner.tAssign
        Expect();
        Expr.Expression();
        LDA Gen.dType
        Gen.Width();
        CMP #1
        if (NZ)
        {
            CMP #2
            if (NZ) { Fail.ErrorType(); }
        }
        LDX #Gen.D
        LDA Gen.dType
        Gen.LoadTop();
        LDA #(tMemWrite % 256)
        LDY #(tMemWrite / 256)
        Gen.Fmt();
    }

    // function name := expression: its result (frame offset 0)
    result()
    {
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        PHA
        Scanner.Next();
        PLA
        PHA
        CMP #Gen.tStr
        if (Z)
        {
            PLA
            LDA #0
            LDY #0
            LDX #Gen.smRef
            stringAssign();
            return;
        }
        LDA #Scanner.tAssign
        Expect();
        Expr.Expression();
        PLA
        STA Gen.tType
        LDA #Gen.kFrame
        STA Gen.tKind
        STZ Gen.tVal0
        storeD();
    }

    const string tStrStore = "PStr.Store();|";

    // string := expression: the string variable (X = its mode, A, Y = its value) gets the
    // value through Sb. Tok is ':='.
    stringAssign()
    {
        PHX
        PHA
        PHY
        LDA #Scanner.tAssign
        Expect();
        Expr.Expression();
        LDX #Gen.D
        Gen.StrToSb();
        PLA
        STA Gen.tVal2
        PLA
        STA Gen.tVal1
        PLA
        STA Gen.tVal0
        LDA #Gen.kStrVar
        STA Gen.tKind
        LDA #Gen.tStr
        STA Gen.tType
        LDX #Gen.T
        Gen.StrAddr();
        LDA #(tStrStore % 256)
        LDY #(tStrStore / 256)
        LDX #Gen.uStr
        Gen.Call();
    }

    // C set if the variable at SymPtr is a record, a var record or an array of records
    isRecord()
    {
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stRecord
        if (Z) { SEC return; }
        CMP #Symbols.stRef
        if (Z)
        {
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tRec
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #Symbols.stArray
        if (NZ) { CLC return; }
        LDY #Symbols.eElem
        LDA [Symbols.SymPtr], Y
        CMP #Gen.tRec
        if (Z) { SEC return; }
        CLC
    }

    const string tMove = "PLA|STA ZP.IDXH|PLA|STA ZP.IDXL|LDA #%n|PRuntime.Move();|";

    // record := record (a copy), or record.field := expression; the target's address waits on
    // the 6502 stack while the value is worked out
    recordAssign()
    {
        Expr.Designator();
        PHP                                 // C: a field
        LDA Expr.exType
        PHA
        LDA #(tPushIdy % 256)
        LDY #(tPushIdy / 256)
        Gen.Fmt();
        LDA #Scanner.tAssign
        Expect();
        PLA
        PLP
        if (NC)
        {
            // the whole record: from another record's address (IDY)
            LDA Expr.exSize
            PHA
            LDA Scanner.Tok
            CMP #Scanner.tIdent
            if (NZ) { Fail.ErrorType(); }
            Symbols.Find();
            if (NC) { Fail.ErrorUnknown(); }
            isRecord();
            if (NC) { Fail.ErrorType(); }
            Expr.Designator();
            if (C) { Fail.ErrorType(); }     // a field is not a record
            PLA
            CMP Expr.exSize
            if (NZ) { Fail.ErrorType(); }
            STA Gen.FmtNumL
            LDA #(tMove % 256)
            LDY #(tMove / 256)
            LDX #Gen.uPas
            Gen.Call();
            return;
        }
        PHA                                 // the field's type
        Expr.Expression();
        LDA Gen.dKind
        CMP #Gen.kInd
        if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
        LDA #(Desig.tPullIdy % 256)
        LDY #(Desig.tPullIdy / 256)
        Gen.Fmt();
        PLA
        STA Gen.tType
        LDA #Gen.kInd
        STA Gen.tKind
        STZ Gen.tVal0
        storeD();
    }

    // a routine's string (SymPtr): whole (s := ...) or an element (s[i] := ...)
    refString()
    {
        Expr.RefPlace();
        PHA
        PHY
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (Z)
        {
            // its element's address now, kept while the value is worked out
            PLY
            PLA
            Expr.RefElement();
            LDA #(tPushIdy % 256)
            LDY #(tPushIdy / 256)
            Gen.Fmt();
            LDA #Scanner.tAssign
            Expect();
            Expr.Expression();
            LDA Gen.dKind
            CMP #Gen.kInd
            if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
            LDA #(Desig.tPullIdy % 256)
            LDY #(Desig.tPullIdy / 256)
            Gen.Fmt();
            LDA #Gen.tChar
            STA Gen.tType
            LDA #Gen.kInd
            STA Gen.tKind
            STZ Gen.tVal0
            storeD();
            return;
        }
        PLY
        PLA
        LDX #Gen.smRef
        stringAssign();
    }

    // Stores D in T (a string cannot be)
    storeD()
    {
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z) { Fail.ErrorType(); }
        LDX #Gen.D
        Gen.Store();
    }

    const string tPushIdy = "LDA ZP.IDYL|PHA|LDA ZP.IDYH|PHA|";
    const string tInc     = "INC %d|";
    const string tIncHi   = "BNE +2|INC %d|";

    // variable := expression (SymPtr: the variable)
    assignment()
    {
        Desig.Takes();
        if (C) { Desig.Assign(); return; }
        isRecord();
        if (C) { recordAssign(); return; }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stAbs
        if (Z) { LDA #Symbols.stZp }        // (in the data area: as one in zero page, but DirType)
        CMP #Symbols.stZp
        if (Z)
        {
            Expr.variable();                // D: the variable (past its name)
            LDA #Scanner.tAssign
            Expect();
            Loops.Step();                   // a while's pointer stands for it: p moves
            if (C) { return; }
            increment();
            if (C) { return; }
            Gen.PushD();
            LDA Gen.dVal0
            STA DirAddr                     // the last operation may put its value there
            LDA Gen.dType
            LDX Gen.dVal1
            if (NZ) { LDA #0 }              // (only a zero page variable)
            STA DirType
            Expr.Expression();
            STZ DirType
            Gen.PullL();
            // T = the variable (L): stored there unless an operation already put it there
            LDX #5
            loop
            {
                LDA Gen.L, X
                STA Gen.T, X
                DEX
                if (MI) { break; }
            }
            LDA Gen.dKind
            CMP #Gen.kVar
            if (Z)
            {
                LDA Gen.dVal0
                CMP Gen.tVal0
                if (Z)
                {
                    LDA Gen.dVal1
                    CMP Gen.tVal1
                    if (Z)
                    {
                        LDA Gen.dType
                        CMP Gen.tType
                        if (Z) { return; }  // the variable to itself
                    }
                }
            }
            storeD();
            return;
        }
        CMP #Symbols.stRef
        if (Z)
        {
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            CMP #Gen.tStr
            if (Z) { refString(); return; }
            // through the address it holds: the value first, then the address into IDY
            Symbols.Push();
            Scanner.Next();
            LDA #Scanner.tAssign
            Expect();
            Expr.Expression();
            LDA Gen.dKind
            CMP #Gen.kInd
            if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
            Symbols.Pop();
            Expr.RefToIdy();
            LDY #Symbols.eType
            LDA [Symbols.SymPtr], Y
            STA Gen.tType
            LDA #Gen.kInd
            STA Gen.tKind
            STZ Gen.tVal0
            storeD();
            return;
        }
        CMP #Symbols.stFrame
        if (Z)
        {
            Expr.variable();
            LDA #Scanner.tAssign
            Expect();
            Gen.PushD();
            Expr.Expression();
            Gen.PullL();
            LDX #5
            loop
            {
                LDA Gen.L, X
                STA Gen.T, X
                DEX
                if (MI) { break; }
            }
            storeD();
            return;
        }
        // an element: its index first (a string whole has no index)
        Symbols.Push();
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLBrack
        if (NZ)
        {
            Symbols.Pop();
            LDY #Symbols.eStore
            LDA [Symbols.SymPtr], Y
            CMP #Symbols.stArray
            if (Z) { Fail.ErrorIndex(); }
            LDY #Symbols.eStore
            LDA [Symbols.SymPtr], Y
            CMP #Symbols.stString
            if (Z)
            {
                LDA Symbols.SymIndex
                LDX #Gen.smZp
            }
            else
            {
                LDA Symbols.SymIndex        // a typed string constant
                LDX #Gen.smImage
            }
            LDY Symbols.SymIndexH           // its entry
            stringAssign();
            return;
        }
        Scanner.Next();
        Expr.Inner();
        LDA #Scanner.tRBrack
        Expect();
        LDA #Scanner.tAssign
        Expect();
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z) { deferred(); return; }
        CMP #Gen.kVar
        if (Z) { deferred(); return; }
        // the address now, kept on the 6502 stack while the value is worked out
        Symbols.Top();
        Symbols.At();
        Expr.IndexToIdy();
        LDA #(tPushIdy % 256)
        LDY #(tPushIdy / 256)
        Gen.Fmt();
        Expr.Expression();
        LDA Gen.dKind
        CMP #Gen.kInd
        if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
        LDA #(Desig.tPullIdy % 256)
        LDY #(Desig.tPullIdy / 256)
        Gen.Fmt();
        Symbols.Pop();
        elementT();
        storeD();
    }

    // an element whose index (D) is a constant or a variable: its address is worked out after
    // the value (the array's or string's entry: Symbols.Push kept it)
    deferred()
    {
        Gen.PushD();                        // the index
        Expr.Expression();
        LDA Gen.dKind
        CMP #Gen.kInd
        if (Z) { LDX #Gen.D LDA Gen.dType Gen.LoadTop(); }
        Gen.DToL();                         // the value
        Gen.PullD();                        // the index
        Symbols.Pop();
        Loops.Tracked();
        if (C)
        {
            // a pointer loop's a[v]: [p]
            PHA
            elementT();
            PLA
            STA Gen.tVal0
            LDA Loops.trackY
            STA Gen.tVal1                   // not 0: [p], Y
            Gen.LToD();
            storeD();
            return;
        }
        // an element wider than a byte: its index is scaled in TOP, so a value there waits
        Expr.ElementType();
        Gen.Width();
        CMP #1
        if (NZ)
        {
            LDA Gen.lKind
            CMP #Gen.kTop
            if (Z) { LDX #Gen.L Gen.Push(); }
        }
        Expr.IndexToIdy();
        elementT();
        Gen.LToD();
        storeD();
    }

    // T = the element at [ZP.IDYL] of the array or string at SymPtr
    elementT()
    {
        Expr.ElementType();
        STA Gen.tType
        LDA #Gen.kInd
        STA Gen.tKind
        STZ Gen.tVal0
    }

    // variable := variable + 1 (or - 1), a zero page int, char or byte: INC (DEC). D is the
    // variable, Tok what follows :=. C set if it was.
    increment()
    {
        Scanner.Mark();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { CLC return; }
        Gen.DToL();                         // L: the variable
        Symbols.Find();
        if (NC) { CLC return; }
        CMP #Symbols.sVar
        if (NZ) { CLC return; }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (NZ) { notIncrement(); return; }
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        CMP Gen.lVal0
        if (NZ) { notIncrement(); return; }
        LDA Gen.lVal1
        if (NZ) { notIncrement(); return; } // (in the data area)
        LDA Gen.lType
        CMP #Gen.tInt
        if (NZ) { notIncrement(); return; }
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tPlus
        if (Z) { LDA #0 }
        else
        {
            CMP #Scanner.tMinus
            if (NZ) { notIncrement(); return; }
            LDA #1
        }
        PHA                                 // 0: + 1, 1: - 1
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (NZ) { PLA notIncrement(); return; }
        LDA Scanner.TokNum0
        CMP #1
        if (NZ) { PLA notIncrement(); return; }
        LDA Scanner.TokNum1
        ORA Scanner.TokNum2
        ORA Scanner.TokNum3
        if (NZ) { PLA notIncrement(); return; }
        Scanner.Next();
        endsStatement();
        if (NC) { PLA notIncrement(); return; }
        // L is the variable
        LDX #5
        loop
        {
            LDA Gen.L, X
            STA Gen.T, X
            DEX
            if (MI) { break; }
        }
        STZ Gen.fmtK
        PLA
        if (Z)
        {
            LDA #(tInc % 256)
            LDY #(tInc / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA #(tIncHi % 256)
            LDY #(tIncHi / 256)
            Gen.Fmt();
            SEC
            return;
        }
        LDA #(tDec % 256)
        LDY #(tDec / 256)
        Gen.Fmt();
        INC Gen.fmtK
        LDA #(tDecHi % 256)
        LDY #(tDecHi / 256)
        Gen.Fmt();
        STZ Gen.fmtK
        LDA #(tDecLo % 256)
        LDY #(tDecLo / 256)
        Gen.Fmt();
        SEC
    }
    const string tDec   = "LDA %d|BNE +2|";
    const string tDecHi = "DEC %d|";
    const string tDecLo = "DEC %d|";

    // not an increment after all: back to the value's first token, D the variable again
    notIncrement()
    {
        Gen.LToD();
        Scanner.Back();
        CLC
    }

    // C set if Tok ends a statement (; end else until)
    endsStatement()
    {
        LDA Scanner.Tok
        CMP #Scanner.tSemi
        if (Z) { SEC return; }
        CMP #Scanner.kEnd
        if (Z) { SEC return; }
        CMP #Scanner.kElse
        if (Z) { SEC return; }
        CMP #Scanner.kUntil
        if (Z) { SEC return; }
        CMP #Scanner.tEof
        if (Z) { SEC return; }
        CLC
    }

    const byte cLo = 0x7B;                // caseStatement's label (2 bytes; forStatement's fVar..: not in use then)
    const byte cHi = 0x7D;                // and the range's end (2 bytes)
    const byte cRange = 0x7F;             // not 0: a range

    // case expression of labels: statement; ... [else statements] end: the selector is worked
    // out once (into a hidden variable unless it is one); each arm's labels are compared in turn
    caseStatement()
    {
        Scanner.Next();
        Expr.Expression();
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }
        LDA Gen.dKind
        CMP #Gen.kVar
        if (NZ)
        {
            LDA Gen.dType
            Gen.Width();
            Temp();
            STA Gen.tVal0
            STZ Gen.tVal1
            LDA #Gen.kVar
            STA Gen.tKind
            LDA Gen.dType
            STA Gen.tType
            storeD();
            LDA Gen.tVal0
            STA Gen.dVal0
        }
        LDA Gen.dVal0
        PHA                                 // the selector's address
        LDA Gen.dType
        PHA                                 // and type
        LDA #Scanner.kOf
        Expect();
        caseArms();
        PLA
        PLA
    }

    // a case's arms, [else statements] end (the selector's address and type on the 6502 stack,
    // under this call): each arm's labels compared in turn. Past the method's lines, the rest go
    // in a method of their own (deferTry), a case of them on the same selector
    caseArms()
    {
        Gen.NewLabel();                     // E: the end
        Gen.PushLabel();
        loop
        {
            LDA Scanner.Tok
            CMP #Scanner.kElse
            if (Z) { break; }
            CMP #Scanner.kEnd
            if (Z) { break; }
            deferDue();
            if (C)
            {
                // the rest of the arms (and else, end) put off: a case of them in its own method
                TSX
                LDA 0x0106, X               // the selector (under E and this call)
                STA dSlot+4
                LDA 0x0105, X
                STA dSlot+5
                LDA #0
                deferTry();
                if (C)
                {
                    Gen.PullLabel();
                    Gen.PlaceLabel();       // E:
                    return;
                }
            }
            Gen.NewLabel();                 // N: the next arm
            Gen.PushLabel();
            Gen.NewLabel();                 // A: this arm's statement
            Gen.PushLabel();
            loop
            {
                caseLabel();
                // L = the selector (under A, N and E on the 6502 stack)
                TSX
                LDA 0x010A, X
                STA Gen.lVal0
                STZ Gen.lVal1
                LDA 0x0109, X
                STA Gen.lType
                LDA #Gen.kVar
                STA Gen.lKind
                LDA Scanner.Tok
                CMP #Scanner.tColon
                if (Z)
                {
                    LDA cRange
                    if (Z)
                    {
                        // the last label, a value: not it goes to N, and the statement follows
                        TSX
                        LDA 0x0104, X
                        STA Gen.FmtLabelL
                        LDA 0x0103, X
                        STA Gen.FmtLabelH
                        caseLo();
                        LDA #Scanner.tEq
                        Expr.Compare();
                        break;
                    }
                }
                // a label of several, or a range: it goes to A
                Gen.NewLabel();             // X: not this label
                Gen.PushLabel();
                caseLo();
                LDA cRange
                if (Z)
                {
                    LDA #Scanner.tEq
                    Expr.Compare();
                }
                else
                {
                    LDA #Scanner.tGe
                    Expr.Compare();
                    TSX
                    LDA 0x010C, X
                    STA Gen.lVal0
                    LDA 0x010B, X
                    STA Gen.lType
                    LDA #Gen.kVar
                    STA Gen.lKind
                    LDA cHi
                    STA Gen.dVal0
                    LDA cHi+1
                    STA Gen.dVal1
                    caseD();
                    Gen.PullLabel();
                    Gen.PushLabel();
                    LDA #Scanner.tLe
                    Expr.Compare();
                }
                TSX
                LDA 0x0104, X               // A
                STA Gen.FmtLabelL
                LDA 0x0103, X
                STA Gen.FmtLabelH
                Gen.Jump();
                Gen.PullLabel();
                Gen.PlaceLabel();           // X:
                LDA Scanner.Tok
                CMP #Scanner.tColon
                if (Z)
                {
                    // none of them: to N
                    TSX
                    LDA 0x0104, X
                    STA Gen.FmtLabelL
                    LDA 0x0103, X
                    STA Gen.FmtLabelH
                    Gen.Jump();
                    break;
                }
                LDA #Scanner.tComma
                Expect();
            }
            Scanner.Next();                 // past ':'
            Gen.PullLabel();
            Gen.PlaceLabel();               // A:
            Statement();
            // to E (under N)
            TSX
            LDA 0x0104, X
            STA Gen.FmtLabelL
            LDA 0x0103, X
            STA Gen.FmtLabelH
            Gen.Jump();
            Gen.PullLabel();
            Gen.PlaceLabel();               // N:
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { break; }
            Scanner.Next();
        }
        LDA Scanner.Tok
        CMP #Scanner.kElse
        if (Z)
        {
            loop
            {
                Scanner.Next();
                Statement();
                LDA Scanner.Tok
                CMP #Scanner.tSemi
                if (NZ) { break; }
            }
        }
        LDA #Scanner.kEnd
        Expect();
        Gen.PullLabel();
        Gen.PlaceLabel();                   // E:
    }

    // a case label: cLo, and cHi with cRange if it is a range a..b (constants)
    caseLabel()
    {
        STZ cRange
        Expr.Simple();
        ordConst();
        LDA Gen.dVal0
        STA cLo
        LDA Gen.dVal1
        STA cLo+1
        LDA Scanner.Tok
        CMP #Scanner.tDotDot
        if (NZ) { return; }
        Scanner.Next();
        Expr.Simple();
        ordConst();
        LDA Gen.dVal0
        STA cHi
        LDA Gen.dVal1
        STA cHi+1
        INC cRange
    }

    // D is a constant, not a real
    ordConst()
    {
        LDA Gen.dType
        CMP #Gen.tReal
        if (NZ)
        {
            LDA Gen.dKind
            CMP #Gen.kConst
            if (Z) { return; }
        }
        Fail.ErrorConstant();
    }

    // D = the label cLo, of the selector's type (L's)
    caseLo()
    {
        LDA cLo
        STA Gen.dVal0
        LDA cLo+1
        STA Gen.dVal1
        caseD();
    }

    // D = the constant in dVal0-1, of L's type
    caseD()
    {
        LDA #Gen.kConst
        STA Gen.dKind
        LDA Gen.lType
        STA Gen.dType
        LDA #0
        LDY Gen.dVal1
        if (MI) { LDA #0xFF }
        STA Gen.dVal2
        STA Gen.dVal3
    }

    // if condition then statement [else statement]
    ifStatement()
    {
        Scanner.Next();
        Gen.NewLabel();                     // F: the condition is false
        Gen.PushLabel();
        Expr.Cond();
        LDA #Scanner.kThen
        Expect();
        Statement();
        LDA Scanner.Tok
        CMP #Scanner.kElse
        if (Z)
        {
            Gen.NewLabel();                 // E: the end
            Gen.Jump();
            LDA Gen.FmtLabelL
            STA pTemp
            LDA Gen.FmtLabelH
            TAX
            Gen.PullLabel();
            PHX
            LDX pTemp
            PHX
            Gen.PlaceLabel();               // F:
            Scanner.Next();
            Statement();
            PLA
            STA Gen.FmtLabelL
            PLA
            STA Gen.FmtLabelH
            Gen.PlaceLabel();               // E:
            return;
        }
        Gen.PullLabel();
        Gen.PlaceLabel();                   // F:
    }

    // while condition do statement
    whileStatement()
    {
        Scanner.Next();
        Loops.WhilePointer();
        if (C) { return; }
        Gen.NewLabel();                     // T: the test
        Gen.PlaceLabel();
        Gen.PushLabel();
        Gen.NewLabel();                     // F: the end
        Gen.PushLabel();
        breakTo();
        Expr.Cond();
        LDA #Scanner.kDo
        Expect();
        Statement();
        breakEnd();
        Gen.PullLabel();
        LDA Gen.FmtLabelL
        STA pTemp
        LDA Gen.FmtLabelH
        TAX
        Gen.PullLabel();
        Gen.Jump();                         // to T
        STX Gen.FmtLabelH
        LDA pTemp
        STA Gen.FmtLabelL
        Gen.PlaceLabel();                   // F:
    }

    // repeat statements until condition
    repeatStatement()
    {
        Scanner.Next();
        Gen.NewLabel();                     // E: past the loop (Break)
        breakTo();
        Gen.NewLabel();                     // T: the top
        Gen.PlaceLabel();
        Gen.PushLabel();
        loop
        {
            Statement();
            LDA Scanner.Tok
            CMP #Scanner.tSemi
            if (NZ) { break; }
            Scanner.Next();
        }
        LDA #Scanner.kUntil
        Expect();
        Gen.PullLabel();
        Expr.Cond();                        // false: back to the top
        breakEnd();
        if (NZ) { Gen.PlaceLabel(); }       // E:
    }

    // forOther's: the variable's descriptor (6 bytes), the limit's (6), the direction, the
    // labels E and T (2 each); kept on the 6502 stack while the statement is compiled
    const byte[] forVars = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte foV   = 0;
    const byte foB   = 6;
    const byte foDir = 12;
    const byte foE   = 13;
    const byte foT   = 15;
    const byte foSize = 17;

    // for v := a to|downto b do S, v a local or a global in the data area: v := a, the limit
    // (not a constant) into a slot; if v > b (<) to E; T: S; if v = b to E; v := v + 1 (- 1);
    // to T; E:
    forOther()
    {
        Expr.variable();                    // D: the variable
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorFor(); }
        LDA Gen.dKind
        CMP #Gen.kFrame
        if (NZ)
        {
            CMP #Gen.kVar
            if (NZ) { Fail.ErrorFor(); }     // (an outer routine's: not yet)
        }
        LDX #5
        loop
        {
            LDA Gen.D, X
            STA forVars+foV, X
            DEX
            if (MI) { break; }
        }
        LDA #Scanner.tAssign
        Expect();
        Expr.Expression();
        forT();
        storeD();
        LDA Scanner.Tok
        CMP #Scanner.kTo
        if (NZ)
        {
            CMP #Scanner.kDownto
            if (NZ) { Fail.ErrorExpected(); }
        }
        STA forVars+foDir
        Scanner.Next();
        Expr.Expression();                  // the limit
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ)
        {
            // into a slot: the routine's frame, or zero page
            LDX #Gen.D
            LDA forVars+foV+1               // the variable's type
            Gen.LoadTop();
            LDA forVars+foV+1
            STA Gen.tType
            STA Gen.dType
            WithSlot();
            STA Gen.tVal0
            STA Gen.dVal0
            STZ Gen.tVal1
            STZ Gen.dVal1
            LDX #Gen.kVar
            if (C) { LDX #Gen.kFrame }
            STX Gen.tKind
            PHX
            storeD();
            PLA
            STA Gen.dKind
        }
        LDX #5
        loop
        {
            LDA Gen.D, X
            STA forVars+foB, X
            DEX
            if (MI) { break; }
        }
        LDA #Scanner.kDo
        Expect();
        // the first test: to E unless v <= b (>=)
        Gen.NewLabel();                     // E
        breakTo();
        LDA Gen.FmtLabelL
        STA forVars+foE
        LDA Gen.FmtLabelH
        STA forVars+foE+1
        forLD();
        LDA #Scanner.tLe
        LDX forVars+foDir
        CPX #Scanner.kTo
        if (NZ) { LDA #Scanner.tGe }
        Expr.Compare();
        Gen.NewLabel();                     // T
        Gen.PlaceLabel();
        LDA Gen.FmtLabelL
        STA forVars+foT
        LDA Gen.FmtLabelH
        STA forVars+foT+1
        // the statement, this loop's state on the 6502 stack meanwhile
        LDX #0
        loop
        {
            LDA forVars, X
            PHA
            INX
            CPX #foSize
            if (Z) { break; }
        }
        Statement();
        breakEnd();
        LDX #(foSize - 1)
        loop
        {
            PLA
            STA forVars, X
            DEX
            if (MI) { break; }
        }
        // v = b: to E
        forLD();
        LDA forVars+foE
        STA Gen.FmtLabelL
        LDA forVars+foE+1
        STA Gen.FmtLabelH
        LDA #Scanner.tNe
        Expr.Compare();
        // v := v + 1 (- 1), back to T
        forLD();
        LDA #1
        LDY #0
        LDX #Gen.tInt                       // (char + char would be a string)
        Gen.ConstD();
        LDA #Scanner.tPlus
        LDX forVars+foDir
        CPX #Scanner.kTo
        if (NZ) { LDA #Scanner.tMinus }
        Expr.BinOp();
        forT();
        storeD();
        LDA forVars+foT
        STA Gen.FmtLabelL
        LDA forVars+foT+1
        STA Gen.FmtLabelH
        Gen.Jump();
        LDA forVars+foE
        STA Gen.FmtLabelL
        LDA forVars+foE+1
        STA Gen.FmtLabelH
        Gen.PlaceLabel();                   // E:
    }

    // L = the for variable, D = its limit
    forLD()
    {
        LDX #5
        loop
        {
            LDA forVars+foV, X
            STA Gen.L, X
            LDA forVars+foB, X
            STA Gen.D, X
            DEX
            if (MI) { break; }
        }
        // a constant limit: its sign above
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            LDA #0
            LDY Gen.dVal1
            if (MI) { LDA #0xFF }
            STA Gen.dVal2
            STA Gen.dVal3
        }
    }

    // T = the for variable
    forT()
    {
        LDX #5
        loop
        {
            LDA forVars+foV, X
            STA Gen.T, X
            DEX
            if (MI) { break; }
        }
    }

    const string tForEq    = "LDA %a|CMP %b|BNE %l|";
    const string tForEqEnd = "LDA %a|CMP %b|BEQ %l|";
    const string tForInc   = "INC %a|";
    const string tForInc2  = "INC %a|BNE +2|INC ";
    const string tForDec2  = "LDA %a|BNE +2|DEC ";
    const string tForDec   = "DEC %a|";
    const string tForHi    = "%a|";

    const byte fVar  = 0x7B;              // forStatement, once its statement is compiled
    const byte fType = 0x7C;
    const byte fDir  = 0x7D;
    const byte fLk   = 0x7E;              // the limit: kConst or kVar, and its value
    const byte fL0   = 0x7F;
    const byte fL1   = 0x80;
    const byte fE    = 0x81;              // the end's label (2 bytes)
    const byte fT    = 0x83;              // the top's label (2 bytes)
    const byte fSkip = 0x5E;              // not 0: the first test is not needed

    // a constant start (fL0, fL1) and a constant limit (D), direction on the stack under the
    // return address: fSkip = 1 if the start meets the limit (signed)
    constantRange()
    {
        TSX
        LDA 0x0103, X                       // the direction
        CMP #Scanner.kTo
        if (Z)
        {
            // start <= limit: limit - start >= 0
            SEC
            LDA Gen.dVal0
            SBC fL0
            LDA Gen.dVal1
            SBC fL1
        }
        else
        {
            SEC
            LDA fL0
            SBC Gen.dVal0
            LDA fL1
            SBC Gen.dVal1
        }
        BVC +2
        EOR #0x80
        if (PL) { INC fSkip }
    }

    // for variable := expression to|downto expression do statement: the variable is a
    // zero page int, char or boolean; the limit is worked out once; the variable is compared
    // with it before it steps, so it never steps past it.
    forStatement()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { Fail.ErrorExpected(); }
        Symbols.Find();
        if (NC) { Fail.ErrorUnknown(); }
        CMP #Symbols.sVar
        if (NZ) { Fail.ErrorFor(); }
        LDY #Symbols.eStore
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.stZp
        if (NZ) { forOther(); return; }
        Expr.variable();                    // D: the variable
        LDA Gen.dType
        CMP #Gen.tLong
        if (C) { Fail.ErrorFor(); }
        STA fType                           // (for Loops.ForPointer; forOperands sets both again)
        LDA Gen.dVal0
        STA fVar
        LDA Gen.dVal0
        PHA                                 // the variable
        LDA Gen.dType
        PHA                                 // its type
        LDA #Scanner.tAssign
        Expect();
        Expr.Expression();
        // a constant start: kept to see whether the loop needs its first test
        LDA Gen.dKind
        STA fLk
        LDA Gen.dVal0
        STA fL0
        LDA Gen.dVal1
        STA fL1
        forVarT();
        storeD();
        LDA Scanner.Tok
        CMP #Scanner.kTo
        if (NZ)
        {
            CMP #Scanner.kDownto
            if (NZ) { Fail.ErrorExpected(); }
        }
        PHA                                 // the direction
        Scanner.Next();
        LDA fLk
        PHA                                 // the start, if a constant
        LDA fL0
        PHA
        LDA fL1
        PHA
        Expr.Expression();                  // the limit
        PLA
        STA fL1
        PLA
        STA fL0
        PLA
        STA fLk
        STZ fSkip                           // 1: the first test is not needed
        LDA Gen.dKind
        CMP #Gen.kConst
        if (Z)
        {
            LDA fLk
            CMP #Gen.kConst
            if (Z) { constantRange(); }
        }
        LDA Gen.dKind
        CMP #Gen.kConst
        if (NZ)
        {
            // worked out once, into a hidden variable
            TSX
            LDA 0x0102, X                   // the type
            PHA
            LDX #Gen.D
            Gen.LoadTop();
            PLA
            PHA
            STA Gen.tType
            Gen.Width();
            Temp();
            STA Gen.tVal0
            STZ Gen.tVal1
            LDA #Gen.kVar
            STA Gen.tKind
            storeD();
            LDA #Gen.kVar
            STA Gen.dKind
            LDA Gen.tVal0
            STA Gen.dVal0
            STZ Gen.dVal1
            PLA
            STA Gen.dType
        }
        LDA Gen.dKind
        PHA
        LDA Gen.dVal0
        PHA
        LDA Gen.dVal1
        PHA
        LDA #Scanner.kDo
        Expect();
        TSX
        LDA 0x0104, X
        STA fDir                            // (for Loops.ForPointer: the direction and the limit)
        LDA Gen.dKind
        STA fLk
        LDA Gen.dVal0
        STA fL0
        LDA Gen.dVal1
        STA fL1
        Loops.ForPointer();                 // a pointer for a[v], if the loop may keep one
        // the stack: the variable, its type, the direction, the limit's kind and value (2)
        forOperands();
        Gen.NewLabel();                     // E: the end
        breakTo();
        LDA fSkip
        if (Z)
        {
            Gen.PushLabel();
            LDA #Scanner.tLe                // before the first time: variable <= limit (>=)
            LDX fDir
            CPX #Scanner.kTo
            if (NZ) { LDA #Scanner.tGe }
            Expr.Compare();                 // else to E
        }
        else
        {
            Gen.PushLabel();
        }
        Gen.NewLabel();                     // T: the top
        Gen.PlaceLabel();
        Gen.PushLabel();
        Statement();
        breakEnd();
        Gen.PullLabel();
        LDA Gen.FmtLabelL
        STA fT
        LDA Gen.FmtLabelH
        STA fT+1
        Gen.PullLabel();
        LDA Gen.FmtLabelL
        STA fE
        LDA Gen.FmtLabelH
        STA fE+1
        forOperands();
        PLA
        PLA
        PLA
        PLA
        PLA
        PLA
        forBottom();
        if (C) { return; }
        // the variable at the limit: to E; else it steps, and back to T
        LDA fType
        Gen.Width();
        CMP #1
        if (Z)
        {
            STZ Gen.fmtK
            forToE();
            LDA fDir
            CMP #Scanner.kTo
            if (Z)
            {
                LDA #(tForInc % 256)
                LDY #(tForInc / 256)
            }
            else
            {
                LDA #(tForDec % 256)
                LDY #(tForDec / 256)
            }
            Gen.Fmt();
        }
        else
        {
            Gen.NewLabel();                 // N: the low bytes differ
            LDA #1
            STA Gen.fmtK
            LDA #(tForEq % 256)
            LDY #(tForEq / 256)
            Gen.Fmt();
            DEC Gen.fmtK
            LDA Gen.FmtLabelL
            PHA
            LDA Gen.FmtLabelH
            PHA
            forToE();
            PLA
            STA Gen.FmtLabelH
            PLA
            STA Gen.FmtLabelL
            Gen.PlaceLabel();               // N:
            LDA fDir
            CMP #Scanner.kTo
            if (Z)
            {
                LDA #(tForInc2 % 256)
                LDY #(tForInc2 / 256)
                Gen.Fmt();
                INC Gen.fmtK
                LDA #(tForHi % 256)
                LDY #(tForHi / 256)
                Gen.Fmt();
            }
            else
            {
                LDA #(tForDec2 % 256)
                LDY #(tForDec2 / 256)
                Gen.Fmt();
                INC Gen.fmtK
                LDA #(tForHi % 256)
                LDY #(tForHi / 256)
                Gen.Fmt();
                DEC Gen.fmtK
                LDA #(tForDec % 256)
                LDY #(tForDec / 256)
                Gen.Fmt();
            }
        }
        LDA fDir
        Loops.ForStep();                    // its pointer steps too, if it has one
        LDA fT
        STA Gen.FmtLabelL
        LDA fT+1
        STA Gen.FmtLabelH
        Gen.Jump();
        LDA fE
        STA Gen.FmtLabelL
        LDA fE+1
        STA Gen.FmtLabelH
        Gen.PlaceLabel();                   // E:
    }

    const string tForNe = "LDA %a|CMP #%n|BNE %l|";

    // A constant limit that is not the type's last value (MAXINT for to, -32768 for downto; 255
    // or 0 for a byte): the variable steps first, and the loop goes back to T while it is not
    // the limit + 1 (- 1): one compare of the low byte in most passes, and no jump. C set if done
    // (E placed).
    forBottom()
    {
        LDA fLk
        CMP #Gen.kConst
        if (NZ) { CLC return; }
        // limit + 1 (to) or - 1 (downto) into fL0, fL1, unless it wraps past the type
        LDA fType
        Gen.Width();
        STA pTemp
        LDA fDir
        CMP #Scanner.kTo
        if (Z)
        {
            CLC
            LDA fL0
            ADC #1
            STA fL0
            LDA fL1
            ADC #0
            STA fL1
            LDX pTemp
            CPX #1
            if (Z)
            {
                LDA fL0
                if (Z) { CLC return; }      // 255 + 1
            }
            else
            {
                LDA fL1
                CMP #0x80
                if (Z)
                {
                    LDA fL0
                    if (Z) { CLC return; }  // 32767 + 1
                }
            }
        }
        else
        {
            SEC
            LDA fL0
            SBC #1
            STA fL0
            LDA fL1
            SBC #0
            STA fL1
            LDX pTemp
            CPX #1
            if (Z)
            {
                LDA fL0
                CMP #0xFF
                if (Z) { CLC return; }      // 0 - 1
            }
            else
            {
                LDA fL1
                CMP #0x7F
                if (Z)
                {
                    LDA fL0
                    CMP #0xFF
                    if (Z) { CLC return; }  // -32768 - 1
                }
            }
        }
        Loops.ForIsY();
        if (C)
        {
            forYStep();
        }
        else
        {
        // the step
        STZ Gen.fmtK
        LDA pTemp
        CMP #1
        if (Z)
        {
            LDA fDir
            CMP #Scanner.kTo
            if (Z)
            {
                LDA #(tForInc % 256)
                LDY #(tForInc / 256)
            }
            else
            {
                LDA #(tForDec % 256)
                LDY #(tForDec / 256)
            }
            Gen.Fmt();
        }
        else
        {
            LDA fDir
            CMP #Scanner.kTo
            if (Z)
            {
                LDA #(tForInc2 % 256)
                LDY #(tForInc2 / 256)
                Gen.Fmt();
                INC Gen.fmtK
                LDA #(tForHi % 256)
                LDY #(tForHi / 256)
                Gen.Fmt();
            }
            else
            {
                LDA #(tForDec2 % 256)
                LDY #(tForDec2 / 256)
                Gen.Fmt();
                INC Gen.fmtK
                LDA #(tForHi % 256)
                LDY #(tForHi / 256)
                Gen.Fmt();
                DEC Gen.fmtK
                LDA #(tForDec % 256)
                LDY #(tForDec / 256)
                Gen.Fmt();
            }
        }
        LDA fDir
        Loops.ForStep();                    // its pointer steps too, if it has one
        // back to T while the variable is not past the limit: low byte first
        LDA fT
        STA Gen.FmtLabelL
        LDA fT+1
        STA Gen.FmtLabelH
        STZ Gen.fmtK
        LDA fL0
        STA Gen.FmtNumL
        LDA #(tForNe % 256)
        LDY #(tForNe / 256)
        Gen.Fmt();
        LDA pTemp
        CMP #1
        if (NZ)
        {
            INC Gen.fmtK
            LDA fL1
            STA Gen.FmtNumL
            LDA #(tForNe % 256)
            LDY #(tForNe / 256)
            Gen.Fmt();
        }
        }
        // done: the variable is the limit, as Turbo Pascal leaves it
        LDA fDir
        CMP #Scanner.kTo
        if (Z)
        {
            LDA fL0
            BNE +2
            DEC fL1
            DEC fL0
        }
        else
        {
            INC fL0
            BNE +2
            INC fL1
        }
        LDA #Gen.kConst
        STA Gen.dKind
        LDA fL0
        STA Gen.dVal0
        LDA fL1
        STA Gen.dVal1
        LDA #0
        STA Gen.dVal2
        STA Gen.dVal3
        LDA fType
        STA Gen.dType
        LDX #5
        loop
        {
            LDA Gen.L, X
            STA Gen.T, X
            DEX
            if (MI) { break; }
        }
        LDX #Gen.D
        Gen.Store();
        LDA fE
        STA Gen.FmtLabelL
        LDA fE+1
        STA Gen.FmtLabelH
        Gen.PlaceLabel();                   // E:
        SEC
    }

    // A Y loop's step (Loops.ForY): the variable steps only if the statement reads it, then
    // Y, and at its wrap the page, back to T until the end
    forYStep()
    {
        LDA Loops.yPlain
        if (NZ)
        {
            STZ Gen.fmtK
            LDA #(tForInc2 % 256)
            LDY #(tForInc2 / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA #(tForHi % 256)
            LDY #(tForHi / 256)
            Gen.Fmt();
        }
        LDA fT
        STA Gen.FmtLabelL
        LDA fT+1
        STA Gen.FmtLabelH
        Loops.ForYStep();
    }

    // "LDA var|CMP limit|BEQ E" for byte fmtK
    forToE()
    {
        LDA fE
        STA Gen.FmtLabelL
        LDA fE+1
        STA Gen.FmtLabelH
        LDA #(tForEqEnd % 256)
        LDY #(tForEqEnd / 256)
        Gen.Fmt();
    }

    // T = the for variable (its address and type on the 6502 stack: under forVarT's return address)
    forVarT()
    {
        TSX
        LDA 0x0104, X                       // the variable
        STA Gen.tVal0
        STZ Gen.tVal1
        LDA 0x0103, X                       // its type
        STA Gen.tType
        LDA #Gen.kVar
        STA Gen.tKind
    }

    // L = the for variable, D = the limit, fVar ... from the 6502 stack (as forStatement left it,
    // under the return address and the caller's own return address)
    forOperands()
    {
        TSX
        LDA 0x0108, X
        STA fVar
        STA Gen.lVal0
        LDA 0x0107, X
        STA fType
        STA Gen.lType
        STA Gen.dType
        LDA 0x0106, X
        STA fDir
        LDA 0x0105, X
        STA fLk
        STA Gen.dKind
        LDA 0x0104, X
        STA fL0
        STA Gen.dVal0
        LDA 0x0103, X
        STA fL1
        STA Gen.dVal1
        STZ Gen.lVal1
        LDA #Gen.kVar
        STA Gen.lKind
        // a constant limit: its sign above
        LDA #0
        LDY Gen.dVal1
        if (MI) { LDA #0xFF }
        STA Gen.dVal2
        STA Gen.dVal3
    }

    // ---- Write and WriteLn ------------------------------------------

    const string tWriteStr   = "LDA #(%s %% 256)|LDY #(%s / 256)|CPrint.Text();|";
    const string tSpaces     = "LDA #%n|PRuntime.Spaces();|";
    const string tCharA      = "LDA %b|";
    const string tPrintChar  = "CPrint.Char();|";
    const string tPrintInt   = "CPrint.PrintInt();|";
    const string tPrintLong  = "CPrint.PrintLong();|";
    const string tWriteInt   = "LDA %v|PRuntime.WriteInt();|";
    const string tWriteLong  = "LDA %v|PRuntime.WriteLong();|";
    const string tWriteBool  = "LDA %v|PRuntime.WriteBool();|";
    const string tWriteReal  = "LDX #";
    const string tWriteReal2 = "%n|LDA ";
    const string tWriteReal3 = "%v|PReal.Write();|";
    const string tFReal      = "%v|PNum.ToSb();|";
    const string tPadOne     = "LDA %v|PRuntime.PadOne();|";
    const string tNewLine    = "LDA #0x0A|CPrint.Char();|";

    // C set if the width (Tok) is a number or a constant's name, alone (a ',', ')' or ':' next)
    widthConst()
    {
        Scanner.Mark();
        LDA Scanner.Tok
        CMP #Scanner.tNumber
        if (NZ)
        {
            CMP #Scanner.tIdent
            if (NZ) { Scanner.Back(); CLC return; }
            Symbols.Find();
            if (NC) { Scanner.Back(); CLC return; }
            CMP #Symbols.sConst
            if (NZ) { Scanner.Back(); CLC return; }
        }
        Scanner.Next();
        LDA Scanner.Tok
        PHA
        Scanner.Back();
        PLA
        CMP #Scanner.tComma
        if (Z) { SEC return; }
        CMP #Scanner.tRParen
        if (Z) { SEC return; }
        CMP #Scanner.tColon
        if (Z) { SEC return; }
        CLC
    }

    const string tPushTop4 = "PRuntime.PushTop();|";
    const string tPullTop4 = "PRuntime.PullTop();|";
    const string tWidthAt  = "LDA ZP.TOP0|STA %n|";

    // a width worked out when the program runs: into a zero page byte (Gen.widthAt), the value
    // (pushed as a descriptor) kept across it. A = 1 (pWidth: not 0)
    widthRuntime()
    {
        Gen.PullD();
        LDA #0
        PHA                                 // 1: the value waits on the 6502 stack
        LDA Gen.dKind
        CMP #Gen.kTop
        if (NZ) { CMP #Gen.kInd }
        if (Z)
        {
            LDX #Gen.D
            LDA Gen.dType
            Gen.LoadTop();
            LDA #(tPushTop4 % 256)
            LDY #(tPushTop4 / 256)
            Gen.Fmt();
            PLA
            LDA #1
            PHA
        }
        Gen.PushD();
        Expr.Inner();
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA Gen.widthAt+1
        if (Z)
        {
            LDA #1
            Temp();
            STA Gen.widthAt+1
        }
        STA Gen.FmtNumL
        LDA #(tWidthAt % 256)
        LDY #(tWidthAt / 256)
        Gen.Fmt();
        Gen.PullD();
        PLA
        if (NZ)
        {
            LDA #(tPullTop4 % 256)
            LDY #(tPullTop4 / 256)
            Gen.Fmt();
            LDA #Gen.kTop
            STA Gen.dKind
        }
        Gen.PushD();
        LDA #1
        STA Gen.widthAt
    }

    // write[ln] [(value[:width[:decimals]] {, ...})]
    write()
    {
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        PHA                                 // bWrite or bWriteln
        STZ toFile
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            LDA #0
            fileFirst();                    // Write(f, ...): to f
            loop
            {
                LDA Scanner.Tok
                CMP #Scanner.tRParen
                if (Z) { break; }           // (Write(f) alone)
                Expr.Inner();
                Gen.PushD();
                STZ pWidth
                LDA #0xFF
                STA pDecimals
                LDA Scanner.Tok
                CMP #Scanner.tColon
                if (Z)
                {
                    Scanner.Next();
                    widthConst();
                    if (C)
                    {
                        Expr.Inner();
                        constByte();
                    }
                    else
                    {
                        widthRuntime();
                    }
                    STA pWidth
                    LDA Scanner.Tok
                    CMP #Scanner.tColon
                    if (Z)
                    {
                        LDA pWidth
                        PHA
                        Scanner.Next();
                        Expr.Inner();
                        constByte();
                        STA pDecimals
                        PLA
                        STA pWidth
                    }
                }
                Gen.PullD();
                LDA toFile
                if (NZ) { fileValue(); }
                else    { writeValue(); }
                STZ Gen.widthAt
                LDA Scanner.Tok
                CMP #Scanner.tComma
                if (NZ) { break; }
                Scanner.Next();
            }
            LDA #Scanner.tRParen
            Expect();
        }
        PLA
        CMP #Symbols.bWriteln
        if (Z)
        {
            LDA toFile
            if (NZ)
            {
                LDA #(tFNewLine % 256)
                LDY #(tFNewLine / 256)
                Gen.FileCall();
            }
            else
            {
                LDA #(tNewLine % 256)
                LDY #(tNewLine / 256)
                LDX #Gen.uPrint
                Gen.Call();
            }
        }
        LDA toFile
        if (NZ)
        {
            LDA #(tFConsole % 256)
            LDY #(tFConsole / 256)
            Gen.FileCall();
        }
    }

    const byte[] fileVars = { 0 };
    const byte toFile = fileVars;         // (as fileVars+0) not 0 while Write writes to a file

    const string tFTo      = "PFile.To();|";
    const string tFConsole = "PFile.ToConsole();|";
    const string tFNewLine = "PFile.NewLine();|";
    const string tFText    = "LDX %v|PFile.Text();|";
    const string tFAddr    = "LDA #(%s %% 256)|LDY #(%s / 256)|";
    const string tFCharW   = "LDX %v|LDA ZP.TOP0|PFile.CharW();|";
    const string tFInt     = "LDX %v|PFile.Int();|";
    const string tFChars   = "LDX %v|LDA #";
    const string tFChars2  = "%n|PFile.Chars();|";
    const string tFStr     = "LDX %v|PFile.Str();|";
    const string tFTrue    = "PFile.BoolText();|";

    // after Write( or Read(: a text variable (or output, input) first is the file: its address
    // to PFile.To (Write's) or PFile.From (Read's, A = 1); C set if there was one
    fileFirst()
    {
        PHA
        LDA Scanner.Tok
        CMP #Scanner.tIdent
        if (NZ) { PLA CLC return; }
        Symbols.Find();
        if (NC) { PLA CLC return; }
        CMP #Symbols.sBuiltin
        if (Z)
        {
            LDY #Symbols.eAddr
            LDA [Symbols.SymPtr], Y
            CMP #Symbols.bOutput
            if (Z) { PLA bothSkip(); SEC return; }
            CMP #Symbols.bInput
            if (Z) { PLA bothSkip(); SEC return; }
            CMP #Symbols.bKbd
            if (Z)
            {
                PLA
                if (Z) { Fail.ErrorType(); }   // Write(Kbd, ...)
                STA kbdRead
                bothSkip();
                SEC
                return;
            }
            PLA
            CLC
            return;
        }
        CMP #Symbols.sVar
        if (NZ) { PLA CLC return; }
        LDY #Symbols.eType
        LDA [Symbols.SymPtr], Y
        Types.Kind();
        CMP #Types.kFile
        if (NZ) { PLA CLC return; }
        Scanner.Mark();                     // f^ is a value, not the file
        Scanner.Next();
        LDA Scanner.Tok
        PHA
        Scanner.Back();
        PLA
        CMP #Scanner.tCaret
        if (Z) { PLA CLC return; }
        Expr.Address();
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        PLA
        if (NZ)
        {
            LDA #(tFFrom % 256)
            LDY #(tFFrom / 256)
        }
        else
        {
            LDA #1
            STA toFile
            LDA #(tFTo % 256)
            LDY #(tFTo / 256)
        }
        Gen.FileCall();
        LDA Scanner.Tok
        CMP #Scanner.tComma
        if (Z) { Scanner.Next(); }
        SEC
    }

    // past input or output and a comma after it
    bothSkip()
    {
        Scanner.Next();
        LDA Scanner.Tok
        CMP #Scanner.tComma
        if (Z) { Scanner.Next(); }
    }

    // Write(f, D): through PFile (pWidth the field)
    fileValue()
    {
        LDA Desig.ArrSize
        if (NZ)
        {
            // an array of char: its address in TOP
            LDX #Gen.D
            LDA #Gen.tInt
            Gen.LoadTop();
            LDA pWidth
            STA Gen.FmtNumL
            LDA #(tFChars % 256)
            LDY #(tFChars / 256)
            Gen.Fmt();
            LDA Desig.ArrSize
            STA Gen.FmtNumL
            STZ Desig.ArrSize
            LDA #(tFChars2 % 256)
            LDY #(tFChars2 / 256)
            Gen.FileCall();
            return;
        }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z)
        {
            LDA Gen.dVal0
            STA Gen.FmtNumL
            LDA Gen.dVal1
            STA Gen.FmtNumH
            LDA Gen.dVal3
            STA Gen.FmtOff
            LDA #(tFAddr % 256)
            LDY #(tFAddr / 256)
            Gen.Fmt();
            fText();
            return;
        }
        CMP #Gen.kSb
        if (Z) { LDA #Gen.kStrVar }         // (a string worked out: from Sb)
        CMP #Gen.kStrVar
        if (Z)
        {
            LDX #Gen.D
            Gen.StrAddr();
            LDA pWidth
            STA Gen.FmtNumL
            LDA #(tFStr % 256)
            LDY #(tFStr / 256)
            Gen.FileCall();
            return;
        }
        LDA Gen.dType
        CMP #Gen.tChar
        if (Z)
        {
            LDX #Gen.D
            LDA #Gen.tChar
            Gen.LoadTop();
            LDA pWidth
            STA Gen.FmtNumL
            LDA #(tFCharW % 256)
            LDY #(tFCharW / 256)
            Gen.FileCall();
            return;
        }
        CMP #Gen.tBool
        if (Z)
        {
            LDX #Gen.D
            LDA #Gen.tBool
            Gen.LoadTop();
            LDA #(tFTrue % 256)
            LDY #(tFTrue / 256)
            Gen.Fmt();
            fText();
            return;
        }
        CMP #Gen.tReal
        if (Z)
        {
            LDA #Gen.mNum
            TSB Gen.moreUsed
            LDA #Gen.uStr
            TSB Gen.Uses
            LDA #(tFReal % 256)
            LDY #(tFReal / 256)
            realValue();
            LDA #(Gen.tAddrSb % 256)
            LDY #(Gen.tAddrSb / 256)
            Gen.Fmt();
            STZ Gen.FmtNumL
            STZ Gen.widthAt
            LDA #(tFStr % 256)
            LDY #(tFStr / 256)
            Gen.FileCall();
            return;
        }
        CMP #Gen.tLong
        if (C) { Fail.ErrorType(); }         // (a longint to a file: not yet)
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA pWidth
        STA Gen.FmtNumL
        LDA #(tFInt % 256)
        LDY #(tFInt / 256)
        Gen.FileCall();
    }

    // PFile.Text of the C string at A Y, in pWidth
    fText()
    {
        LDA pWidth
        STA Gen.FmtNumL
        LDA #(tFText % 256)
        LDY #(tFText / 256)
        Gen.FileCall();
    }

    const string tFFrom     = "PFile.From();|";
    const string tFFromCon  = "PFile.FromConsole();|";
    const string tFReset    = "PFile.Reset();|";
    const string tFRewrite  = "PFile.Rewrite();|";
    const string tFClose    = "PFile.Close();|";
    const string tFErase    = "PFile.Erase();|";
    const string tFNameX    = "LDX #%n|";
    const string tFAssign   = "PFile.Assign();|";
    const string tFRename   = "PFile.Rename();|";
    const string tFReadLong = "PFile.ReadLong();|";
    const string tFReadStr  = "PFile.ReadStr();|";
    const string tFReadLn   = "PFile.ReadLn();|";
    const string tFReadChar = "PFile.ReadChar();|STA ZP.TOP0|";
    const string tFReadInt  = "PFile.ReadInt();|";
    const string tFReadReal = "PRead.ReadReal();|";
    const string tFStore    = "LDY #%n|LDA ZP.TOP%k|STA [ZP.IDYL], Y|";

    // Assign(f, name), Reset(f), Rewrite(f), Close(f), Erase(f), Rename(f, name), Read([f,] v, ...), ReadLn([f,] v, ...)
    // (SymPtr: the builtin)
    fileStatement()
    {
        LDY #Symbols.eAddr
        LDA [Symbols.SymPtr], Y
        PHA
        Scanner.Next();
        PLA
        CMP #Symbols.bRead
        if (C)
        {
            CMP #Symbols.bErase
            if (NC) { readStatement(); return; }
        }
        PHA
        LDA #Scanner.tLParen
        Expect();
        Expr.Address();                     // the text variable
        LDA Expr.exType
        Types.Kind();
        CMP #Types.kFile
        if (NZ) { Fail.ErrorType(); }
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        PLA
        CMP #Symbols.bAssign
        if (NZ) { CMP #Symbols.bRename }
        if (Z)
        {
            PHA
            LDA #(Expr.tPushTop % 256)
            LDY #(Expr.tPushTop / 256)
            Gen.Fmt();
            LDA #Scanner.tComma
            Expect();
            Expr.Inner();                   // the name: a string (or a char: a string of one)
            LDA Gen.dType
            CMP #Gen.tStr
            if (NZ)
            {
                LDX #Gen.D
                Gen.StrToSb();
            }
            LDX #Gen.D
            Gen.StrAddr();
            LDX #0                          // a C string
            LDA Gen.dKind
            CMP #Gen.kStr
            if (NZ) { LDX #1 }              // a string: its length first
            STX Gen.FmtNumL
            LDA #(tFPullTop2 % 256)
            LDY #(tFPullTop2 / 256)
            Gen.Fmt();
            LDA #(tFNameX % 256)
            LDY #(tFNameX / 256)
            Gen.Fmt();
            PLA
            CMP #Symbols.bAssign
            if (Z)
            {
                LDA #(tFAssign % 256)
                LDY #(tFAssign / 256)
            }
            else
            {
                LDA #(tFRename % 256)
                LDY #(tFRename / 256)
            }
            Gen.FileCall();
            Fail.ExpectRParen();
            return;
        }
        CMP #Symbols.bReset
        if (Z)
        {
            LDA #(tFReset % 256)
            LDY #(tFReset / 256)
        }
        else
        {
            CMP #Symbols.bRewrite
            if (Z)
            {
                LDA #(tFRewrite % 256)
                LDY #(tFRewrite / 256)
            }
            else
            {
                CMP #Symbols.bErase
                if (Z)
                {
                    LDA #(tFErase % 256)
                    LDY #(tFErase / 256)
                }
                else
                {
                    LDA #(tFClose % 256)
                    LDY #(tFClose / 256)
                }
            }
        }
        Gen.FileCall();
        Fail.ExpectRParen();
    }
    const string tFPullTop2 = "TAX|PLA|STA ZP.TOP1|PLA|STA ZP.TOP0|TXA|";

    // Read([f,] v, ...), ReadLn (A: which): each v a char, an integer (or a subrange of one), a longint,
    // a real or a string
    readStatement()
    {
        PHA
        STZ kbdRead
        LDA Scanner.Tok
        CMP #Scanner.tLParen
        if (Z)
        {
            Scanner.Next();
            LDA #1
            fileFirst();
            if (NC)
            {
                LDA #(tFFromCon % 256)
                LDY #(tFFromCon / 256)
                Gen.FileCall();
            }
            loop
            {
                LDA Scanner.Tok
                CMP #Scanner.tRParen
                if (Z) { break; }
                readItem();
                LDA Scanner.Tok
                CMP #Scanner.tComma
                if (NZ) { break; }
                Scanner.Next();
            }
            Fail.ExpectRParen();
        }
        else
        {
            LDA #(tFFromCon % 256)
            LDY #(tFFromCon / 256)
            Gen.FileCall();
        }
        PLA
        CMP #Symbols.bReadln
        if (Z)
        {
            LDA #(tFReadLn % 256)
            LDY #(tFReadLn / 256)
            Gen.FileCall();
        }
    }

    const byte[] kbdRead = { 0 };         // not 0 in Read(Kbd, ...): each v a key, not shown
    const string tReadKey = "PRuntime.ReadKey();|";

    // Read's v: its address waits on the 6502 stack while PFile reads its value into TOP
    readItem()
    {
        Expr.Address();
        LDX #Gen.D
        LDA #Gen.tInt
        Gen.LoadTop();
        LDA #(Expr.tPushTop % 256)
        LDY #(Expr.tPushTop / 256)
        Gen.Fmt();
        LDA Expr.exType
        CMP #Gen.tStr
        if (Z)
        {
            LDA kbdRead
            if (NZ) { Fail.ErrorType(); }
            LDA #(Desig.tPullIdy % 256)
            LDY #(Desig.tPullIdy / 256)
            Gen.Fmt();
            LDA #(tFReadStr % 256)
            LDY #(tFReadStr / 256)
            Gen.FileCall();
            return;
        }
        if (C) { Fail.ErrorType(); }
        PHA
        Gen.Width();
        PHA
        LDA Expr.exType
        CMP #Gen.tReal
        if (Z)
        {
            LDA Gen.fileUsed
            ORA #3
            STA Gen.fileUsed                // (PFile's characters, and PRead)
            LDA #(tFReadReal % 256)
            LDY #(tFReadReal / 256)
            LDX #(Gen.uFloat | Gen.uReal)
            Gen.Call();
        }
        else
        {
            LDA kbdRead
            if (NZ)
            {
                LDA Expr.exType
                CMP #Gen.tChar
                if (NZ) { Fail.ErrorType(); }  // Read(Kbd, ...): chars
                LDA #(tReadKey % 256)
                LDY #(tReadKey / 256)
                LDX #Gen.uPas
                Gen.Call();
            }
            else
            {
                LDA #(tFReadInt % 256)
                LDY #(tFReadInt / 256)
                LDX Expr.exType
                CPX #Gen.tChar
                if (Z)
                {
                    LDA #(tFReadChar % 256)
                    LDY #(tFReadChar / 256)
                }
                CPX #Gen.tLong
                if (Z)
                {
                    LDA #(tFReadLong % 256)
                    LDY #(tFReadLong / 256)
                }
                Gen.FileCall();
            }
        }
        LDA #(Desig.tPullIdy % 256)
        LDY #(Desig.tPullIdy / 256)
        Gen.Fmt();
        PLA
        STA Gen.genWidth
        STZ Gen.fmtK
        loop
        {
            LDA Gen.fmtK
            STA Gen.FmtNumL
            LDA #(tFStore % 256)
            LDY #(tFStore / 256)
            Gen.Fmt();
            INC Gen.fmtK
            LDA Gen.fmtK
            CMP Gen.genWidth
            if (Z) { break; }
        }
        PLA
    }

    // A = D, a constant 0..255 (a field width)
    constByte()
    {
        ordConst();
        LDA Gen.dVal1
        if (NZ) { Fail.ErrorConstant(); }
        LDA Gen.dVal0
    }

    // pad: pWidth - A spaces, if that is more than 0
    pad()
    {
        STA pTemp
        LDA pWidth
        SEC
        SBC pTemp
        if (NC) { return; }
        if (Z) { return; }
        STA Gen.FmtNumL
        LDA #(tSpaces % 256)
        LDY #(tSpaces / 256)
        LDX #Gen.uPas
        Gen.Call();
    }

    const string tWriteStrVar = "LDX %v|PStr.Write();|";
    const string tWriteSb     = "LDX %v|PStr.WriteSb();|";

    // writes D, with pWidth and pDecimals
    writeValue()
    {
        LDA Desig.ArrSize
        if (NZ) { fileValue(); return; }    // an array of char: PFile writes to the console
        LDA Gen.dKind
        CMP #Gen.kStrVar
        if (Z)
        {
            LDX #Gen.D
            Gen.StrAddr();
            LDA pWidth
            STA Gen.FmtNumL
            LDA #(tWriteStrVar % 256)
            LDY #(tWriteStrVar / 256)
            LDX #Gen.uStr
            Gen.Call();
            return;
        }
        CMP #Gen.kSb
        if (Z)
        {
            LDA pWidth
            STA Gen.FmtNumL
            LDA #(tWriteSb % 256)
            LDY #(tWriteSb / 256)
            LDX #Gen.uStr
            Gen.Call();
            return;
        }
        LDA Gen.dKind
        CMP #Gen.kStr
        if (Z)
        {
            LDA Gen.widthAt
            if (NZ) { Fail.ErrorUnsupported(); }  // a literal in a width worked out when running: not yet
            LDA Gen.dVal2
            pad();
            LDA Gen.dVal0
            STA Gen.FmtNumL
            LDA Gen.dVal1
            STA Gen.FmtNumH
            LDA Gen.dVal3
            STA Gen.FmtOff
            LDA #(tWriteStr % 256)
            LDY #(tWriteStr / 256)
            LDX #Gen.uPrint
            Gen.Call();
            return;
        }
        LDA Gen.dType
        switch (A)
        {
            case Gen.tChar:
            {
                LDA Gen.widthAt
                if (NZ)
                {
                    LDA #(tPadOne % 256)
                    LDY #(tPadOne / 256)
                    LDX #Gen.uPas
                    Gen.Call();
                }
                else
                {
                    LDA #1
                    pad();
                }
                LDA Gen.dKind
                CMP #Gen.kConst
                if (NZ)
                {
                    CMP #Gen.kVar
                    if (NZ)
                    {
                        CMP #Gen.kInd
                        if (NZ)
                        {
                            LDX #Gen.D
                            LDA #Gen.tChar
                            Gen.LoadTop();
                        }
                    }
                }
                STZ Gen.fmtK
                LDA #(tCharA % 256)
                LDY #(tCharA / 256)
                Gen.Fmt();
                LDA #(tPrintChar % 256)
                LDY #(tPrintChar / 256)
                LDX #Gen.uPrint
                Gen.Call();
            }
            case Gen.tInt:
            {
                LDX #Gen.D
                LDA #Gen.tInt
                Gen.LoadTop();
                LDA pWidth
                if (Z)
                {
                    LDA #(tPrintInt % 256)
                    LDY #(tPrintInt / 256)
                    LDX #Gen.uPrint
                    Gen.Call();
                    return;
                }
                STA Gen.FmtNumL
                LDA #(tWriteInt % 256)
                LDY #(tWriteInt / 256)
                LDX #Gen.uPas
                Gen.Call();
            }
            case Gen.tLong:
            {
                LDX #Gen.D
                LDA #Gen.tLong
                Gen.LoadTop();
                LDA pWidth
                if (Z)
                {
                    LDA #(tPrintLong % 256)
                    LDY #(tPrintLong / 256)
                    LDX #Gen.uPrint
                    Gen.Call();
                    return;
                }
                STA Gen.FmtNumL
                LDA #(tWriteLong % 256)
                LDY #(tWriteLong / 256)
                LDX #Gen.uPas
                Gen.Call();
            }
            case Gen.tBool:
            {
                LDX #Gen.D
                LDA #Gen.tBool
                Gen.LoadTop();
                LDA pWidth
                STA Gen.FmtNumL
                LDA #(tWriteBool % 256)
                LDY #(tWriteBool / 256)
                LDX #Gen.uPas
                Gen.Call();
            }
            case Gen.tReal:
            {
                LDA #(tWriteReal3 % 256)
                LDY #(tWriteReal3 / 256)
                realValue();
            }
            default: { Fail.ErrorType(); }
        }
    }

    // D, a real, written with pWidth and pDecimals by the call A, Y
    realValue()
    {
        PHA
        PHY
        LDX #Gen.D
        LDA #Gen.tReal
        Gen.LoadTop();
        LDA #(tWriteReal % 256)
        LDY #(tWriteReal / 256)
        LDX #(Gen.uReal | Gen.uFloat)
        Gen.Call();
        LDA pDecimals
        STA Gen.FmtNumL
        LDA #(tWriteReal2 % 256)
        LDY #(tWriteReal2 / 256)
        Gen.Fmt();
        LDA pWidth
        STA Gen.FmtNumL
        PLY
        PLA
        Gen.Fmt();
    }
}

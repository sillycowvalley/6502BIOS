program Pas exports
{
    // pas: compiles a Pascal program (Applets/Pascal/Docs/Pas.md) to Hopper Assembly in one
    // pass. "pas sieve" reads sieve.pas, writes sieve.asm and asks the shell to run
    // "@asm sieve.asm" (the BIOS's Chain call, a quiet line), which makes the program sieve;
    // "pas -r sieve" chains "@asm -r sieve.asm", which also runs it. A failure leaves the exit
    // status Failed (Docs/Shell.md), and with /.turbo.err there the error line goes there too
    // (System/ErrorFile, for turbo). The source is loaded whole first: the
    // BIOS has one file open at a time, and the output is written as it is made.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Char"
    uses "../System/ErrorFile"
    uses "../C/AsmOut"

    uses "Scanner"
    uses "Symbols"
    uses "Gen"
    uses "Expr"
    uses "Parse"
    uses "Loops"
    uses "Types"
    uses "Desig"
    uses "Fail"
    uses "../System/Overlay"

    friend Scanner, Symbols, Gen, Expr, Parse, Loops, Types, Desig, Fail;

    const byte run     = 0x5B;            // 1 with -r: compile, assemble and run

    const byte[] srcName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] chainLine = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0 };

    const string extPas      = ".pas";
    const string extAsm      = ".asm";
    const string chainAsm    = "@asm ";       // '@': a quiet line (Docs/Shell.md)
    const string chainAsmRun = "@asm -r ";
    const string msgUsage    = "usage: pas [-r] name\n";
    const string msgCompiling = "Compiling ";
    const string msgWrote    = "Wrote ";
    const string msgNotFound = "file not found: ";
    const string msgMemory   = "out of memory\n";
    const string msgNoWrite  = "cannot write ";

    Hopper()
    {
        LDA #2                              // pas.001 and pas.002
        Overlay.Start();
        if (NC) { Fail.failed(); return; }
        TSX
        STX Fail.savedSP
        STZ Fail.outOpen
        compile();
        if (NC) { Fail.failed(); }
    }


    // Compiles and chains asm. C clear if it failed (and said why).
    compile()
    {
        arguments();
        if (NC) { return; }
        LDA #(msgCompiling % 256)
        LDY #(msgCompiling / 256)
        text();
        LDA #(srcName % 256)
        LDY #(srcName / 256)
        text();
        Print.NewLine();
        load();
        if (NC) { return; }
        Types.Init();
        if (NC) { outOfMemory(); CLC return; }
        Gen.Init();
        if (NC) { outOfMemory(); CLC return; }
        Symbols.Init();
        if (NC) { outOfMemory(); CLC return; }
        LDA #(Fail.outName % 256)
        STA ZP.STRL
        LDA #(Fail.outName / 256)
        STA ZP.STRH
        AsmOut.Open();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNoWrite % 256)
            LDY #(msgNoWrite / 256)
            text();
            LDA #(Fail.outName % 256)
            LDY #(Fail.outName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        INC Fail.outOpen
        Scanner.Next();
        ParseProgram();
        STZ Fail.outOpen
        AsmOut.Close();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNoWrite % 256)
            LDY #(msgNoWrite / 256)
            text();
            LDA #(Fail.outName % 256)
            LDY #(Fail.outName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        LDA #(msgWrote % 256)
        LDY #(msgWrote / 256)
        text();
        LDA #(Fail.outName % 256)
        LDY #(Fail.outName / 256)
        text();
        Print.NewLine();
        LDA #(chainLine % 256)
        STA ZP.STRL
        LDA #(chainLine / 256)
        STA ZP.STRH
        Args.Chain();
    }

    // Prints the string at A (low), Y (high)
    text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    outOfMemory()
    {
        ErrorFile.Start();
        LDA #(msgMemory % 256)
        LDY #(msgMemory / 256)
        text();
    }

    // "-r" first: run = 1. Then the source: srcName (".pas" added when its last part has no
    // '.'), Fail.outName (it with ".asm" for its extension) and chainLine ("asm [-r] Fail.outName").
    // C clear if there is no source (the usage shown).
    arguments()
    {
        STZ run
        LDA #1
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z) { INC run }
            }
        }
        Args.Count();
        SEC
        SBC run
        CMP #2
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            text();
            CLC
            return;
        }
        LDA run
        INC A
        Args.GetArg();
        LDX #0xFF                           // the '.' of the last part
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA srcName, Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { TYA TAX }
            CMP #'/'
            if (Z) { LDX #0xFF }
            INY
            CPY #56
            if (Z) { LDA #0 STA srcName, Y break; }
        }
        CPX #0xFF
        if (Z)
        {
            // no extension: ".pas" (the '.' is where the base ended)
            STY ZP.TEMP
            LDX #0
            loop
            {
                LDA extPas, X
                STA srcName, Y
                if (Z) { break; }
                INX
                INY
            }
            LDX ZP.TEMP
        }
        // Fail.outName = the base and ".asm"
        STX ZP.TEMP
        LDY #0
        loop
        {
            CPY ZP.TEMP
            if (Z) { break; }
            LDA srcName, Y
            STA Fail.outName, Y
            INY
        }
        LDX #0
        loop
        {
            LDA extAsm, X
            STA Fail.outName, Y
            if (Z) { break; }
            INX
            INY
        }
        // chainLine = "asm " or "asm -r ", and Fail.outName
        LDX #0
        LDY #0
        loop
        {
            LDA run
            if (Z) { LDA chainAsm, X }
            else   { LDA chainAsmRun, X }
            if (Z) { break; }
            STA chainLine, Y
            INX
            INY
        }
        LDX #0
        loop
        {
            LDA Fail.outName, X
            STA chainLine, Y
            if (Z) { break; }
            INX
            INY
        }
        SEC
    }

    // The source into the heap, a 0 after it: Scanner.sPos at its start. C clear if it could not be.
    load()
    {
        LDA #(srcName % 256)
        STA ZP.STRL
        LDA #(srcName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Size();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNotFound % 256)
            LDY #(msgNotFound / 256)
            text();
            LDA #(srcName % 256)
            LDY #(srcName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        LDA ZP.TOP0
        CLC
        ADC #1
        STA ZP.ACCL
        LDA ZP.TOP1
        ADC #0
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); CLC return; }
        LDA ZP.IDXL
        STA Scanner.sPosL
        LDA ZP.IDXH
        STA Scanner.sPosH
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        LDA #(srcName % 256)
        STA ZP.STRL
        LDA #(srcName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { outOfMemory(); CLC return; }
        // a 0 after the bytes loaded
        CLC
        LDA Scanner.sPosL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA Scanner.sPosH
        ADC ZP.ACCH
        STA ZP.IDXH
        LDA #0
        STA [ZP.IDX]
        LDA #1
        STA Scanner.sLineL
        STZ Scanner.sLineH
        LDA #(srcName % 256)
        LDY #(srcName / 256)
        Scanner.Includes();                 // {$I name}: a buffer for the largest
        if (NC) { outOfMemory(); CLC return; }
    }


    // ---- the overlays: pas.001 (the declarations), pas.002 (the statements) ----
    // pas keeps here what both need: Expr, Desig and the rest of the units, all their changing
    // data, and the stubs to the two overlays' entries (Overlay.Call reads BIT 0x8000 + KK*256 + NN)

    ParseProgram() noopt { JSR Overlay.Call  BIT 0x8001 }   // pas.001: Parse.Program
    Compound() noopt     { JSR Overlay.Call  BIT 0x8002 }   // pas.002: Parse.Compound

    // Never run: what the overlays call and the data they change, so that pas has them (and
    // pas.sym names them)
    Keep()
    {
        Desig.Assign();
        Desig.Heap();
        Desig.New();
        Desig.Takes();
        Desig.WithAssign();
        Desig.WithRecord();
        Desig.variableKind();
        Expr.Address();
        Expr.BinOp();
        Expr.CallRoutine();
        Expr.CheckLevel();
        Expr.Compare();
        Expr.Cond();
        Expr.Designator();
        Expr.ElemSize();
        Expr.ElementType();
        Expr.Expression();
        Expr.Factor();
        Expr.IndexToIdy();
        Expr.Inner();
        Expr.RefElement();
        Expr.RefToIdy();
        Expr.Simple();
        Expr.baseT();
        Expr.variable();
        LDA Parse.CurFuncH
        LDA Parse.pFirstH
        LDA Parse.tyRec
        LDA Parse.arrList
        LDA Parse.arrListH
        LDA Parse.display
        LDA Parse.slotNext
        LDA Parse.slotEnd
        LDA Parse.slotBytes
        LDA Parse.frozen
        LDA Parse.recVars
        LDA Parse.forVars
        LDA Parse.fileVars
        LDA Parse.kbdRead
        LDA Parse.exitLbl
        LDA Parse.brkLo
        LDA Parse.brkHi
        LDA Parse.brkUsed
        LDA Parse.brkCount
        LDA Expr.paramNo
        LDA Expr.setVars
        LDA Desig.withs
        LDA Desig.withState
        LDA Desig.dz
        LDA Desig.arrVars
        LDA Loops.trCount
        LDA Loops.trVar
        LDA Loops.trArr
        LDA Loops.trPtr
        LDA Loops.trMode
        LDA Loops.trY
        LDA Loops.trEnd
        LDA Loops.trackY
        LDA Loops.sc
        LDA Loops.assigned
        LDA Loops.assignedCount
        LDA Loops.yPlain
        LDA Gen.setUsed
        LDA Gen.fileUsed
        LDA Gen.frameUsed
        LDA Gen.small
        LDA Gen.alt
        LDA Gen.ioOff
        LDA Symbols.SymCountH
        LDA Symbols.ScopeStartH
        LDA Symbols.SymIndexH
        LDA Symbols.symVars
        LDA Symbols.markVars
        LDA Symbols.symMask
        LDA Symbols.savedLo
        LDA Symbols.savedHi
        LDA Symbols.savedCount
        LDA Types.state
        LDA Fail.IdBuf
        LDA Fail.StrBuf
        LDA Fail.outName
    }
}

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

    Hopper()
    {
        LDA #3                              // pas.001, pas.002 and pas.003
        Overlay.Start();
        if (NC) { Fail.failed(); return; }
        TSX
        STX Fail.savedSP
        STZ Fail.outOpen
        Begin();                            // pas.003
        if (NC) { Fail.failed(); return; }
        Overlay.Done();                     // (pas.003 not loaded back after ParseProgram)
        ParseProgram();                     // pas.001
        Finish();                           // pas.001 still
        if (NC) { Fail.failed(); }
    }













    // ---- the overlays: pas.001 (the declarations), pas.002 (the statements) ----
    // pas keeps here what both need: Expr, Desig and the rest of the units, all their changing
    // data, and the stubs to the two overlays' entries (Overlay.Call reads BIT 0x8000 + KK*256 + NN)

    Begin() noopt        { JSR Overlay.Call  BIT 0x8003 }   // pas.003: Start.Begin
    ParseProgram() noopt { JSR Overlay.Call  BIT 0x8001 }   // pas.001: Parse.Program
    Finish() noopt       { JSR Overlay.Call  BIT 0x8101 }   // pas.001: Start.Finish
    Compound() noopt     { JSR Overlay.Call  BIT 0x8002 }   // pas.002: Parse.Compound

    // Never run: what the overlays call and the data they change, so that pas has them (and
    // pas.sym names them)
    Keep()
    {
        LDA Fail.srcName
        LDA Fail.chainLine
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

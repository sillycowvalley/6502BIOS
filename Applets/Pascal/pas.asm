program Pas exports
{
    // pas: compiles a Pascal program (Applets/Pascal/Docs/Pas.md) to Hopper Assembly in one
    // pass. "pas sieve" reads sieve.pas, writes sieve.asm and asks the shell to run
    // "@asm -d sieve.asm" (the BIOS's Chain call, a quiet line), which makes the program sieve
    // and deletes sieve.asm ("pas -k" keeps it: "@asm sieve.asm"); "pas -r sieve" chains
    // "@asm -rd sieve.asm", which also runs it. A failure leaves the exit
    // status Failed (Docs/Shell.md), and with /.turbo.err there the error line goes there too
    // (System/ErrorFile, for turbo). The source is loaded whole first: the
    // BIOS has one file open at a time, and the output is written as it is made.

    #define CPU_65C02S
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code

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

    friend Scanner, Symbols, Gen, Expr, Parse, Loops, Types, Desig, Fail, More;

    Hopper()
    {
        LDX #0x59                           // an applet's zero page (0x59-0xDE) cleared: the last
        loop                                // program's bytes stay there (ls left Expr.StopAndOr set)
        {
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        LDA #4                              // pas.001 to pas.004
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













    // ---- the overlays: pas.001 (the declarations), pas.002 (the statements), pas.003 (the start)
    // and pas.004 (More: the builtins used seldom; its stubs are in Expr, MoreStatement and MoreFunction) ----
    // pas keeps here what both need: Expr, Desig and the rest of the units, all their changing
    // data, and the stubs to the two overlays' entries (Overlay.Call reads BIT 0x8000 + KK*256 + NN)

    Begin() noopt        { JSR Overlay.Call  BIT 0x8003 }   // pas.003: Start.Begin
    ParseProgram() noopt { JSR Overlay.Call  BIT 0x8001 }   // pas.001: Parse.Program
    Finish() noopt       { JSR Overlay.Call  BIT 0x8101 }   // pas.001: Start.Finish
    Compound() noopt     { JSR Overlay.Call  BIT 0x8002 }   // pas.002: Parse.Compound
    Run() noopt          { JSR Overlay.Call  BIT 0x8102 }   // pas.002: Parse.Run (Parse.Deferred's)

    // Never run: what the overlays call and the data they change that pas's own code does not
    // use, so that pas has them too (and pas.sym names them). A method called once is written
    // where it is called, so one that only this calls is no use here
    Keep()
    {
        LDA Fail.srcName
        LDA Fail.chainLine
        Expr.Cond();
        Expr.Expression();
        Desig.storeSet();
        Desig.variableKind();
        Desig.readAny();
        Desig.moveAcc();
        Types.Target();
        Gen.Store();
        Parse.Temp();
        Expr.ElemSize();
        Expr.RefElement();
        Expr.variable();
        LDA Parse.defer
        LDA Parse.dHere
        LDA Parse.dSemi
        LDA Parse.dSlot
        LDA Parse.ov
        LDA Parse.CurFuncH
        LDA Parse.pFirstH
        LDA Parse.tyRec
        LDA Parse.arrList
        LDA Parse.arrListH
        LDA Parse.slotNext
        LDA Parse.slotEnd
        LDA Parse.slotBytes
        LDA Parse.frozen
        LDA Parse.recVars
        LDA Parse.forVars
        LDA Parse.exitLbl
        LDA Parse.tc
        LDA Parse.kbdRead
        LDA Gen.moreUsed
        LDA Gen.mute
        Expr.MoreStatement();
        Expr.pushTop();
        Gen.Volatile();
        Gen.Push();
        Scanner.Mark();
        Scanner.Back();
        LDA Parse.brkLo
        LDA Parse.brkHi
        LDA Parse.brkUsed
        LDA Parse.brkCount
        LDA Loops.trMode
        LDA Loops.trEnd
        LDA Loops.sc
        LDA Loops.assigned
        LDA Loops.assignedCount
        LDA Loops.yPlain
        LDA Symbols.ScopeStartH
        LDA Symbols.markVars
    }
}

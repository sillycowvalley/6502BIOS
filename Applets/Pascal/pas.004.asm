program PasMore at PasSym.Overlays
{
    // pas.004, pas's overlay 4 (Applets/Pascal/Docs/Pas.md, "How it works"): some builtins: More.Statement, More.Function and More.RealConst, from Expr's stubs MoreStatement and MoreFunction and Gen's RealConst.
    // Built with pas.asm (its overlays are pas.001.asm to pas.004.asm beside it). What pas has
    // (pas.sym: Expr, Desig, the units' changing data ...) is called there, More and the
    // rest of Parse that it calls (fileStatement) are here.

    #define CPU_65C02S
    #define PAS_OVERLAY                     // Parse: the declarations call the statements through pas's stub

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
    uses "More"
    uses "Runtime/PScale"
    uses "Fail"
    uses "pas.sym"

    Hopper() noopt
    {
        JMP More.Statement
        JMP More.Function
        JMP More.RealConst
    }
}

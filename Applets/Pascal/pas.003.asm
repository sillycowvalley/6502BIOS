program PasStart at PasSym.Overlays
{
    // pas.003, pas's overlay 3 (Applets/Pascal/Docs/Pas.md, "How it works"): the start, run once: Start.Begin, from pas's Begin stub (the arguments, the source, the tables, the output).
    // Built with pas.asm (its overlays are pas.001.asm, pas.002.asm beside it). What pas has
    // (pas.sym: Expr, Desig, the units' changing data ...) is called there, the rest of Parse
    // and Loops is here.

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
    uses "Fail"
    uses "Start"
    uses "pas.sym"

    Hopper() noopt
    {
        JMP Start.Begin
    }
}

program Ov2 at DemoSym.Overlays
{
    // demo.002 (OverlayTests): Count
    #define CPU_65C02S

    uses "../../../Applets/System/Definitions"
    uses "../../../Applets/System/Print"
    uses "demo.sym"

    Hopper() noopt
    {
        JMP count
    }

    // A: a character. "2" and it, then overlay 1's Again, then 'c' (by Print.Char, which demo has:
    // called there, not assembled here). Out: A = Again's
    count()
    {
        PHA
        LDA #'2'
        JSR DemoSym.Demo_Shared
        PLA
        JSR DemoSym.Demo_Shared
        JSR DemoSym.Demo_Again
        PHA
        LDA #'c'
        Print.Char();
        PLA
    }
}

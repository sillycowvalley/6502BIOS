program Ov1 at DemoSym.Overlays
{
    // demo.001 (OverlayTests): Greet, then Again
    #define CPU_65C02S

    uses "../../../Applets/System/Definitions"
    uses "demo.sym"

    Hopper() noopt
    {
        JMP greet
        JMP again
    }

    // A: a character. "1" and it, then overlay 2's Count (which calls Again here), then 'e'.
    // Out: A = 'r'
    greet()
    {
        PHA
        LDA #'1'
        JSR DemoSym.Demo_Shared
        PLA
        JSR DemoSym.Demo_Shared
        LDA #'z'
        JSR DemoSym.Demo_Count
        JSR DemoSym.Demo_Shared             // A from Count
        LDA #'e'
        JSR DemoSym.Demo_Shared
        LDA #'r'
    }

    // "b", A = 'k'
    again()
    {
        LDA #'b'
        JSR DemoSym.Demo_Shared
        LDA #'k'
    }
}

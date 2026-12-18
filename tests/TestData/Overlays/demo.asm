program Demo exports
{
    // A program with two overlays (OverlayTests): demo.001 is ov1.asm, demo.002 ov2.asm, each
    // assembled "at DemoSym.Overlays" with demo.sym, which asm writes beside the program.
    #define CPU_65C02S

    uses "../../../Applets/System/Definitions"
    uses "../../../Applets/System/Print"
    uses "../../../Applets/System/Overlay"

    const string hello = "start ";

    Hopper()
    {
        LDA #2
        Overlay.Start();
        if (NC) { return; }
        LDA #(hello % 256)
        STA ZP.STRL
        LDA #(hello / 256)
        STA ZP.STRH
        Print.String();
        LDA #'x'
        Greet();                            // overlay 1: "1x", then overlay 2's Count
        Print.Char();                       // what came back in A
        LDA #'y'
        Count();
        Print.Char();
        Print.NewLine();
    }

    // the stubs: overlay NN, entry KK in BIT (0x8000 + KK * 256 + NN)
    Greet() noopt { JSR Overlay.Call  BIT 0x8001 }
    Count() noopt { JSR Overlay.Call  BIT 0x8002 }
    Again() noopt { JSR Overlay.Call  BIT 0x8101 }

    // called by the overlays
    Shared()
    {
        Print.Char();
    }
}

program Demo
{
    // A program with overlays (OverlayTests): demo.001 (Greet) and demo.002 (Count) take turns in one
    // area, demo.003 (Last) has the one after it, and nothing calls Never (demo.004: no file).
    #define CPU_65C02S

    uses "../../../Applets/System/Definitions"
    uses "../../../Applets/System/Print"
    uses "../../../Applets/Pascal/Runtime/POvl"

    const string hello = "start ";

    Hopper()
    {
        TSX                                 // where a missing overlay ends the program
        STX 0x6C
        LDA #(areasEnd % 256)
        STA ZP.ACCL
        LDA #(areasEnd / 256)
        STA ZP.ACCH
        POvl.Start();
        if (NC) { return; }
        LDA #(hello % 256)
        STA ZP.STRL
        LDA #(hello / 256)
        STA ZP.STRH
        Print.String();
        Greet();
        Count();
        Last();
        Count();
        Print.NewLine();
    }

    // called by the overlays
    Shared()
    {
        Print.Char();
    }

    overlay 1, 1;
    const string one = "one";
    greet()
    {
        LDA #'['
        Shared();
        LDA #(one % 256)
        STA ZP.STRL
        LDA #(one / 256)
        STA ZP.STRH
        Print.String();
        Count();                            // replaces this one, which is loaded back
        LDA #(one % 256)
        STA ZP.STRL
        LDA #(one / 256)
        STA ZP.STRH
        Print.String();
        LDA #']'
        Shared();
    }
    overlay 0;
    Greet() noopt { JSR POvl.Call  JMP greet  BIT 0x0101 }

    overlay 2;
    const string two = " number two ";
    count()
    {
        LDA #(two % 256)
        STA ZP.STRL
        LDA #(two / 256)
        STA ZP.STRH
        Print.String();
    }
    overlay 0;
    Count() noopt { JSR POvl.Call  JMP count  BIT 0x0102 }

    overlay 3, 1;
    last()
    {
        LDA #'<'
        Shared();
        Greet();                            // the other group's: this one stays
        LDA #'>'
        Shared();
    }
    overlay 0;
    Last() noopt { JSR POvl.Call  JMP last  BIT 0x0203 }

    overlay 4;
    never()
    {
        LDA #'!'
        Shared();
    }
    overlay 0;
    Never() noopt { JSR POvl.Call  JMP never  BIT 0x0204 }

    overlay 5, 1;
    const string areasEnd = "";
    overlay 0;
}

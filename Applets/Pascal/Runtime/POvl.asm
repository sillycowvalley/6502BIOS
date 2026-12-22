unit POvl
{
    // Overlays for the Pascal runtime. A stub in the program calls one:
    //     pNAME() noopt { JSR POvl.Call  JMP opNAME  BIT 0xGGNN }
    // overlay NN (its file name.0NN) of group GG; the JMP and BIT are never run. Each group has an
    // area; Call loads the overlay unless it is there, and on the way back loads the caller's again
    // only if one that is still running was replaced. A function's result (TOP) is kept.
    const byte sysPrintString = 0x22;
    const byte sysMemAllocateRaw = 0x82;
    const byte sysArgGet      = 0x6E;
    const byte sysFileLoad    = 0x70;
    const byte zBIOS = 0x22;

    const byte[] cur   = { 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0 };   // each group: the overlay in its area
    const byte[] live  = { 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0 };   // the one running (the innermost call)
    const byte[] baseL = { 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0 };   // the area
    const byte[] baseH = { 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0 };
    const byte[] go    = { 0, 0 };
    const byte[] digit = { 0 };
    const byte[] path = { '/','b','i','n','/',
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] from  = { 5 };                                 // 5: as typed, 0: in /bin
    const string noRoom = "out of memory\n";
    const string noLoad = "overlay not found: ";
    const string newLine = "\n";

    // ACC = the areas' end: takes them, the heap's first block. C clear if there is no room.
    Start()
    {
        SEC
        LDA ZP.ACCL
        SBC #2
        STA ZP.ACCL
        LDA ZP.ACCH
        SBC 0x04                // HEAPSTART
        STA ZP.ACCH
        LDX #sysMemAllocateRaw
        bios();
        if (NC)
        {
            LDA #(noRoom % 256)
            LDY #(noRoom / 256)
            print();
            CLC
            return;
        }
        LDA #0
        LDX #sysArgGet
        bios();
        LDY #0
        loop
        {
            LDA [ZP.STRL], Y
            if (Z) { break; }
            STA path+5, Y
            INY
            CPY #50
            if (Z) { break; }
        }
        STY digit
        LDA #'.'
        STA path+5, Y
        LDA #'0'
        STA path+6, Y
        SEC
    }

    // no overlay is running: a goto out of them to the program's statements
    Unwind()
    {
        LDX #15
        loop
        {
            STZ live, X
            DEX
            if (MI) { break; }
        }
    }

    Call()
    {
        PLA
        STA ZP.IDYL
        PLA
        STA ZP.IDYH
        LDY #2
        LDA [ZP.IDYL], Y
        STA go
        INY
        LDA [ZP.IDYL], Y
        STA go+1
        LDY #6
        LDA [ZP.IDYL], Y
        TAX                     // the group
        LDA live, X
        PHA
        DEY
        LDA [ZP.IDYL], Y         // the overlay
        STA live, X
        PHX
        CMP cur, X
        if (NZ)
        {
            LDY go
            PHA
            TYA
            STA baseL, X
            LDA go+1
            STA baseH, X
            PLA
            load();
        }
        jump();
        PLX
        PLA
        STA live, X
        if (NZ)
        {
            CMP cur, X
            if (NZ) { load(); }
        }
    }
    jump() noopt { JMP [go] }

    // overlay A into group X's area. Keeps go, TOP
    load()
    {
        STA cur, X
        LDY #'0'
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INY
        }
        ORA #'0'
        PHY
        LDY digit
        STA path+8, Y
        PLA
        STA path+7, Y
        LDA baseL, X
        STA ZP.IDXL
        LDA baseH, X
        STA ZP.IDXH
        fromPath();
        if (C) { return; }
        LDA from
        if (NZ)                 // as typed: in /bin, then
        {
            STZ from
            STZ ZP.LastError
            fromPath();
            if (C) { return; }
        }
        LDA #(noLoad % 256)
        LDY #(noLoad / 256)
        print();
        LDA #((path+5) % 256)
        LDY #((path+5) / 256)
        print();
        LDA #(newLine % 256)
        LDY #(newLine / 256)
        print();
        LDA #2
        STA ZP.LastError
        LDX 0x6C                // PRuntime.BreakSP: the program ends
        TXS
    }

    fromPath()
    {
        CLC
        LDA #(path % 256)
        ADC from
        STA ZP.STRL
        LDA #(path / 256)
        ADC #0
        STA ZP.STRH
        STZ ZP.ACCL
        LDA #0x60
        STA ZP.ACCH
        LDA #2
        LDX #sysFileLoad
        bios();
    }

    print()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #sysPrintString
        bios();
    }

    bios() { JMP [zBIOS] }
}

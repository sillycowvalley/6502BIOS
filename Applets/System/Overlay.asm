unit Overlay
{
    // Overlays (Docs/Asm.md, "Overlays"): a program bigger than memory keeps part of its code in
    // files beside it, name.001, name.002 ..., each assembled "at" the program's NameSym.Overlays
    // (asm writes NameSym, name.sym, for a program that "exports"). Each one starts with a jump
    // table (its Hopper() noopt: JMP to each entry), so entry k is at the area + 3 k. They share
    // one area: the heap's first block, which Start takes. A call into an overlay goes through a
    // stub in the program:
    //     Name() noopt { JSR Overlay.Call  BIT (0x8000 + KK * 256 + NN) }
    // for overlay NN (1-255), entry KK (0-127): the 0x8000 keeps the BIT absolute (3 bytes)
    // Call loads overlay NN if another is there (FileLoad: about 17 cycles a byte), calls its
    // entry, and on the way back loads the caller's overlay again if the callee's code replaced
    // it, so any call works, recursion too. A, X, Y and the flags go through both ways; IDX,
    // IDY, ACC and STR are kept across a load. The BIT is never run: it holds NN and KK.
    //
    // Uses no unit and no zero page of its own.

    const byte sysPrintString = 0x22;
    const byte sysMemAllocate = 0x00;
    const byte sysArgGet      = 0x6E;
    const byte sysFileLoad    = 0x70;
    const byte sysFileSize    = 0x72;

    const byte zACC  = 0x10;              // the BIOS's ZP numbers
    const byte zTOP  = 0x12;
    const byte zIDX  = 0x1A;
    const byte zIDY  = 0x1C;
    const byte zSTR  = 0x1E;
    const byte zBIOS = 0x22;
    const byte zLastError = 0x01;

    // its state (in the program, resident)
    const byte[] st = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte sCur   = 0;                // the overlay in the area (0: none)
    const byte sArea  = 1;                // the area (2)
    const byte sMax   = 3;                // its size: the largest overlay (2)
    const byte sA     = 5;                // the registers, a moment
    const byte sX     = 6;
    const byte sY     = 7;
    const byte sP     = 8;
    const byte sSave  = 9;                // IDX, IDY, ACC, STR across a load (8)
    const byte sGo    = 17;               // the entry to call (2)
    const byte sSP    = 19;               // the stack as the program started: the way out
    const byte sDigit = 20;               // where the number goes in the path
    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const string inBin    = "/bin/";
    const string noRoom   = "out of memory\n";
    const string noLoad   = "cannot load ";

    // At the program's start (the heap untouched): A = how many overlays. Finds them (beside
    // the program as typed, else in /bin), and takes the area as big as the largest from the
    // heap. Out: C set, or C clear (said so)
    Start()
    {
        PHA
        TSX
        INX
        INX
        INX
        STX st+sSP                          // (the caller's: past this call and A)
        STZ st+sCur
        STZ st+sMax
        STZ st+sMax+1
        // the program's name as typed, then ".001"
        LDA #0
        LDX #sysArgGet
        bios();
        LDY #0
        loop
        {
            LDA [zSTR], Y
            STA path, Y
            if (Z) { break; }
            INY
            CPY #40
            if (Z) { break; }
        }
        STY st+sDigit
        LDA #1
        setNumber();
        LDA #(path % 256)
        STA zSTR
        LDA #(path / 256)
        STA zSTR+1
        LDA #2                              // DirWalkAction.FindFile
        LDX #sysFileSize
        bios();
        if (NC)
        {
            // in /bin, then
            STZ zLastError                  // (not there as typed is no error: the shell would say it at the end)
            LDY st+sDigit
            loop
            {
                DEY
                if (MI) { break; }
                LDA path, Y
                CMP #'/'
                if (Z) { PLA cannot(); }    // a path given: not there
            }
            LDY st+sDigit
            loop
            {
                LDA path, Y
                STA path + 5, Y
                DEY
                if (MI) { break; }
            }
            LDY #4
            loop
            {
                LDA inBin, Y
                STA path, Y
                DEY
                if (MI) { break; }
            }
            CLC
            LDA st+sDigit
            ADC #5
            STA st+sDigit
        }
        // the largest
        PLA
        TAX
        loop
        {
            PHX
            TXA
            setNumber();
            LDA #(path % 256)
            STA zSTR
            LDA #(path / 256)
            STA zSTR+1
            LDA #2
            LDX #sysFileSize
            bios();
            if (NC) { PLX cannot(); }
            PLX
            LDA zTOP+1
            CMP st+sMax+1
            if (Z) { LDA zTOP CMP st+sMax }
            if (C)
            {
                LDA zTOP
                STA st+sMax
                LDA zTOP+1
                STA st+sMax+1
            }
            DEX
            if (Z) { break; }
        }
        LDA st+sMax
        STA zACC
        LDA st+sMax+1
        STA zACC+1
        LDX #sysMemAllocate
        bios();
        if (NC)
        {
            LDA #(noRoom % 256)
            STA zSTR
            LDA #(noRoom / 256)
            STA zSTR+1
            LDX #sysPrintString
            bios();
            CLC
            return;
        }
        LDA zIDX
        STA st+sArea
        LDA zIDX+1
        STA st+sArea+1
        SEC
    }

    // the path's number: A as three digits
    setNumber()
    {
        LDY st+sDigit
        PHA
        LDA #'.'
        STA path, Y
        PLA
        LDX #'0'
        loop
        {
            CMP #100
            if (NC) { break; }
            SBC #100
            INX
        }
        PHA
        TXA
        STA path + 1, Y
        PLA
        LDX #'0'
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INX
        }
        PHA
        TXA
        STA path + 2, Y
        PLA
        ORA #'0'
        STA path + 3, Y
        LDA #0
        STA path + 4, Y
    }

    // "cannot load path", and the program ends (as Start found the stack)
    cannot()
    {
        LDA #(noLoad % 256)
        STA zSTR
        LDA #(noLoad / 256)
        STA zSTR+1
        LDX #sysPrintString
        bios();
        LDA #(path % 256)
        STA zSTR
        LDA #(path / 256)
        STA zSTR+1
        LDX #sysPrintString
        bios();
        LDA #0x0A
        LDX #0x24                           // PrintChar
        bios();
        LDX st+sSP
        TXS
        RTS
    }

    // A stub's JSR here (see above): calls overlay NN's entry KK
    Call()
    {
        PHP
        STA st+sA
        PLA
        STA st+sP
        STX st+sX
        STY st+sY
        // the stub's return address: its BIT's operand is NN, KK
        PLA
        STA st+sGo
        PLA
        STA st+sGo+1
        LDA zIDY
        PHA
        LDA zIDY+1
        PHA
        LDA st+sGo
        STA zIDY
        LDA st+sGo+1
        STA zIDY+1
        LDY #2
        LDA [zIDY], Y                       // NN
        TAX
        INY
        LDA [zIDY], Y                       // 0x80 + KK
        AND #0x7F
        STA st+sGo
        PLA
        STA zIDY+1
        PLA
        STA zIDY
        // the entry: the area + 3 KK
        LDA st+sGo
        ASL A
        STZ st+sGo+1
        ROL st+sGo+1
        CLC
        ADC st+sGo
        STA st+sGo
        LDA st+sGo+1
        ADC #0
        STA st+sGo+1
        CLC
        LDA st+sGo
        ADC st+sArea
        STA st+sGo
        LDA st+sGo+1
        ADC st+sArea+1
        STA st+sGo+1
        // the caller's overlay waits on the stack; the callee's comes in
        LDA st+sCur
        PHA
        TXA
        CMP st+sCur
        if (NZ) { load(); }
        // its entry, as a JSR: back to back()
        LDA #((Overlay.back - 1) / 256)
        PHA
        LDA #((Overlay.back - 1) % 256)
        PHA
        LDA st+sP
        PHA
        LDA st+sA
        LDX st+sX
        LDY st+sY
        PLP
        JMP [st+sGo]
    }

    // where an overlay's entry returns to: the caller's overlay back if it was replaced
    back() noopt
    {
        PHP
        STA st+sA
        PLA
        STA st+sP
        STX st+sX
        STY st+sY
        PLA                                 // the caller's overlay
        CMP st+sCur
        if (NZ)
        {
            TAX
            if (NZ) { load(); }
        }
        LDA st+sP
        PHA
        LDA st+sA
        LDX st+sX
        LDY st+sY
        PLP
        RTS
    }

    // overlay X into the area (IDX, IDY, ACC and STR kept)
    load()
    {
        STX st+sCur
        LDA zACC
        STA st+sSave
        LDA zACC+1
        STA st+sSave+1
        LDA zIDX
        STA st+sSave+4
        LDA zIDX+1
        STA st+sSave+5
        LDA zIDY
        STA st+sSave+6
        LDA zIDY+1
        STA st+sSave+7
        LDA zSTR
        STA st+sSave+2
        LDA zSTR+1
        STA st+sSave+3
        TXA
        setNumber();
        LDA #(path % 256)
        STA zSTR
        LDA #(path / 256)
        STA zSTR+1
        LDA st+sArea
        STA zIDX
        LDA st+sArea+1
        STA zIDX+1
        LDA st+sMax
        STA zACC
        LDA st+sMax+1
        STA zACC+1
        LDA #2
        LDX #sysFileLoad
        bios();
        if (NC) { cannot(); }
        LDA st+sSave+4
        STA zIDX
        LDA st+sSave+5
        STA zIDX+1
        LDA st+sSave+6
        STA zIDY
        LDA st+sSave+7
        STA zIDY+1
        LDA st+sSave+2
        STA zSTR
        LDA st+sSave+3
        STA zSTR+1
        LDA st+sSave
        STA zACC
        LDA st+sSave+1
        STA zACC+1
    }

    // the BIOS call X
    bios()
    {
        JMP [zBIOS]
    }
}

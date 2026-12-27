unit Loader
{
    // hvm's (and hvmf's) loader: loads the Hopper program named by the first argument (hasm or
    // the IDE's Hopper compiler writes it) and runs it (Applets/Hopper/VM/Docs/HVM.md). FLOAT
    // (#defined by hvmf.asm) builds hvmf, with the float part; without it, a program that needs
    // the float part is handed to hvmf with the same arguments. DEBUGGER (#defined by hvmd.asm, with
    // FLOAT) builds hvmd, which runs a debug build under the debugger (Stub.asm).

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Print"
    uses "../../System/Long"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/Serial"
    uses "../../System/Time"
    uses "../../System/GPIO"

    uses "Runtime"
    uses "IntMath"
    uses "LongMath"
    uses "Objects"
    uses "Lists"
    uses "Dicts"
    uses "Services"
#ifdef FLOAT
    uses "../../System/Float"
    uses "../../System/FloatAdd"
    uses "../../System/FloatMul"
#endif
#ifdef DEBUGGER
    uses "Stub"
#endif

    const byte loaderSlots = 0x80;       // 0x80..0x87, while loading
    const byte fileL       = loaderSlots+0;   // the file as loaded
    const byte fileH       = loaderSlots+1;
    const byte imageSizeL  = loaderSlots+2;
    const byte imageSizeH  = loaderSlots+3;
    const byte globalsL    = loaderSlots+4;   // the globals' block
    const byte globalsH    = loaderSlots+5;
    const byte fixupsL     = loaderSlots+6;   // fixups left
    const byte fixupsH     = loaderSlots+7;

#ifdef DEBUGGER
    const string msgUsage     = "usage: hvmd name\n";
#else
#ifdef FLOAT
    const string msgUsage     = "usage: hvmf name\n";
#else
    const string msgUsage     = "usage: hvm name\n";
    const string handOnTo     = "@hvmf";
#endif
#endif
    const string msgBadBinary = "Bad Binary\n";

    // Takes Runtime's fixed pages (pagesStart .. 0xD9FF, and up to the top of memory) from the empty heap: a block from the
    // heap's start up to pagesStart, then one from there to the top (the heap cuts a block from
    // the start of the first that is large enough), and the first back. C clear: no room.
    claimPages()
    {
        LDA #(Runtime.pagesStart / 256)
        SEC
        SBC ZP.HEAPSTART
        if (NC) { return; }
        if (Z)
        {
            CLC
            return;
        }
        DEC A                            // pages * 256 - 2
        STA ZP.ACCH
        LDA #0xFE
        STA ZP.ACCL
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA #0xFE                        // all the rest: the pages, and what is above them
        STA ZP.ACCL
        LDA ZP.RamTop
        CLC                              // (one page less: the header)
        SBC #(Runtime.pagesStart / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        if (NC) { return; }
        LDA ZP.IDXH
        CMP #(Runtime.pagesStart / 256)
        if (NZ)
        {
            LDA # 0x0B
            Runtime.Fault();
        }
        LDA ZP.IDYL
        STA ZP.IDXL
        LDA ZP.IDYH
        STA ZP.IDXH
        Memory.Free();
        SEC
    }

#ifndef FLOAT
    // The program needs the float part: the shell runs "@hvmf" and the same arguments (quietly,
    // as if typed) once hvm returns
    handOn()
    {
        LDY #0
        loop
        {
            LDA handOnTo, Y
            if (Z) { break; }
            STA File.FileDataBuffer, Y
            INY
        }
        LDA #1                           // each argument after hvm's own name
        loop
        {
            PHA
            Args.GetArg();               // keeps Y
            PLA
            if (NC) { break; }
            PHA
            LDA #' '
            STA File.FileDataBuffer, Y
            INY
            PHY
            LDY #0                       // the argument's characters
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                PLX                      // X: where it goes
                STA File.FileDataBuffer, X
                INX
                PHX
                INY
                CPX #64
                if (Z) { break; }        // too long: Chain refuses it
            }
            PLY
            PLA
            INC A
            CPY #64
            if (C) { break; }
        }
        LDA #0
        STA File.FileDataBuffer, Y
        LDA #(File.FileDataBuffer % 256)
        STA ZP.STRL
        LDA #(File.FileDataBuffer / 256)
        STA ZP.STRH
        Args.Chain();                    // C clear (too long): the BIOS's error
    }
#endif

    // On Ctrl+C or the NMI button: back to the BIOS (the break flag stays set)
    onBreak()
    {
        Runtime.Exit();
    }

    // ZP.IDX += A
    addToIDX()
    {
        CLC
        ADC ZP.IDXL
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
    }

    Run()
    {
        TSX
        STX Runtime.BreakSP
        STZ Services.FileState           // no file open

        claimPages();
        if (NC)
        {
            LDA #0x20                   // the BIOS's OutOfMemory
            STA ZP.LastError
            return;
        }

        Args.Count();
        CMP #2
        if (NC)
        {
            LDA #(msgUsage % 256)
            STA ZP.STRL
            LDA #(msgUsage / 256)
            STA ZP.STRH
            Print.String();
            LDA # BIOSInterface.Failed
            STA ZP.LastError
            return;
        }
        LDA #1
        Args.GetArg();                   // STR = the name

        LDA # File.FileType.VM
        File.Size();
        if (NC) { return; }              // the BIOS's error: file not found ...
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA fileL
        LDA ZP.IDXH
        STA fileH
        LDA # File.FileType.VM
        File.Load();
        if (NC) { return; }

        // the header
        LDY #0
        LDA [fileL], Y
        CMP #'H'
        if (Z)
        {
            INY
            LDA [fileL], Y
            CMP #'B'
            if (Z)
            {
                INY
                LDA [fileL], Y
                CMP #1
            }
        }
        if (NZ)
        {
            LDA #(msgBadBinary % 256)
            STA ZP.STRL
            LDA #(msgBadBinary / 256)
            STA ZP.STRH
            Print.String();
            LDA # BIOSInterface.Failed
            STA ZP.LastError
            return;
        }
#ifndef FLOAT
        LDY #3                           // the flags: bit 0, it needs the float part
        LDA [fileL], Y
        AND #1
        if (NZ)
        {
            handOn();
            return;
        }
#endif
        LDY #4
        LDA [fileL], Y
        STA imageSizeL
        INY
        LDA [fileL], Y
        STA imageSizeH
        INY
        LDA [fileL], Y                   // the globals
        STA ZP.ACCL
        INY
        LDA [fileL], Y
        STA ZP.ACCH
        LDY #10
        LDA [fileL], Y
        STA fixupsL
        INY
        LDA [fileL], Y
        STA fixupsH
        CLC                              // the image
        LDA fileL
        ADC #12
        STA Runtime.BaseL
        LDA fileH
        ADC #0
        STA Runtime.BaseH
        STZ globalsL
        STZ globalsH
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ)
        {
            Memory.Allocate();           // cleared: every global starts at 0
            if (NC) { return; }
            LDA ZP.IDXL
            STA globalsL
            LDA ZP.IDXH
            STA globalsH
        }
#ifdef DEBUGGER
        LDA globalsL                     // for the debugger's r
        STA Stub.globalsL
        LDA globalsH
        STA Stub.globalsH
#endif

        // each fixup: an image offset to an address (in the globals past the image)
        CLC
        LDA Runtime.BaseL
        ADC imageSizeL
        STA ZP.IDXL
        LDA Runtime.BaseH
        ADC imageSizeH
        STA ZP.IDXH                      // IDX: the next fixup
        loop
        {
            LDA fixupsL
            ORA fixupsH
            if (Z) { break; }
            CLC                          // IDY: the word to fix
            LDA [ZP.IDX]
            ADC Runtime.BaseL
            STA ZP.IDYL
            LDY #1
            LDA [ZP.IDX], Y
            ADC Runtime.BaseH
            STA ZP.IDYH
            LDA [ZP.IDY], Y              // the word >= the image's size: a global
            CMP imageSizeH
            if (Z)
            {
                LDA [ZP.IDY]
                CMP imageSizeL
            }
            if (C)
            {
                SEC
                LDA [ZP.IDY]
                SBC imageSizeL
                STA ZP.TOP0
                LDA [ZP.IDY], Y
                SBC imageSizeH
                STA ZP.TOP1
                CLC
                LDA ZP.TOP0
                ADC globalsL
                STA [ZP.IDY]
                LDA ZP.TOP1
                ADC globalsH
                STA [ZP.IDY], Y
            }
            else
            {
                CLC
                LDA [ZP.IDY]
                ADC Runtime.BaseL
                STA [ZP.IDY]
                LDA [ZP.IDY], Y
                ADC Runtime.BaseH
                STA [ZP.IDY], Y
            }
            LDA #2
            addToIDX();
            LDA fixupsL
            if (Z) { DEC fixupsH }
            DEC fixupsL
        }

        Runtime.Initialize();
#ifdef DEBUGGER
        Stub.Initialize();
#endif
        LDA #(onBreak % 256)             // the low byte first: the high byte arms it
        STA Address.BreakVector
        LDA #(onBreak / 256)
        STA Address.BreakVector+1

        LDY #8                           // the entry
        CLC
        LDA [fileL], Y
        ADC Runtime.BaseL
        PHA
        INY
        LDA [fileL], Y
        ADC Runtime.BaseH
        STA Runtime.CODEH
        PLY
        Runtime.Execute();
    }
}

unit PRuntime
{
    friend PReal;
    // The Pascal runtime's own part (Applets/Pascal/Docs/Pas.md), beside the C runtime's units
    // that pas's programs also use (CZP, CRuntime's frames, CMath, CPrint, CFloat). Like those, it
    // makes its BIOS calls by number and uses no other unit: its ZP names are CZP's, which every
    // pas program uses. On the board it is /usr/include/pas/pruntime.asm.

    const byte sysMemAllocate = 0x00;
    const byte sysMemFree     = 0x02;
    const byte sysMemMaximum  = 0x06;
    const byte sysMemAllocateRaw = 0x82;
    const byte sysPrintString = 0x22;
    const byte sysPrintChar   = 0x24;
    const byte sysLongPrint   = 0x3E;
    const byte sysTimeMillis  = 0x30;
    const byte sysWaitChar    = 0x1C;
    const byte sysIsAvailable = 0x1E;
    const byte sysIsBreak     = 0x20;
    const byte sysFileEntry   = 0x7E;
    const byte sysFileReadAt  = 0x86;
    const byte sysArgCount    = 0x6C;
    const byte sysArgGet      = 0x6E;

    const byte prSlots  = 0x66;
    const byte Width    = prSlots+0;      // a field's width
    const byte prMag    = prSlots+1;      // a value's magnitude (4 bytes)
    const byte ramTop   = 0x2B;           // the BIOS's: the first page above the programs' memory
    const byte prMag0   = prSlots+1;
    const byte prMag1   = prSlots+2;
    const byte prMag2   = prSlots+3;
    const byte prMag3   = prSlots+4;
    const byte prLength = prSlots+5;      // the characters it takes
    const byte BreakSP  = 0x6C;           // the stack as Hopper() started

    // The break handler (Address.BreakVector, which Hopper() sets): on Ctrl+C or the NMI button
    // the BIOS sends the program here, wherever it is; back to the shell as Hopper() returns, the
    // BIOS's break flag still set, so the shell drops the chain up to a '!' line
    Break()
    {
        LDX BreakSP
        TXS
    }

    const string sTrue      = "TRUE";
    const string sFalse     = "FALSE";
    const string noMemory   = "out of memory\n";

    // TOP = the milliseconds since the board started (Millis: a longint)
    Millis()
    {
        LDX #sysTimeMillis
        JMP [ZP.BIOSDISPATCH]
    }

    // TOP = 1 if a key is waiting, else 0 (KeyPressed)
    KeyPressed()
    {
        LDX #sysIsAvailable
        bios();
        LDA #0
        ROL A
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    // TOP = the words after the program's name on its command line (ParamCount)
    ParamCount()
    {
        LDX #sysArgCount
        bios();
        DEC A
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    const string noWord = "";

    // A (low), Y (high) = word A of the command line, a C string (ParamStr: 0 the program's name;
    // past the last, ''), for PStr.Lit
    ParamPtr()
    {
        PHA
        LDX #sysArgCount
        bios();
        STA prMag0
        PLA
        CMP prMag0
        if (C)
        {
            LDA #(noWord % 256)
            LDY #(noWord / 256)
            return;
        }
        LDX #sysArgGet
        bios();
        LDA ZP.STRL
        LDY ZP.STRH
    }

    // TOP (4 bytes) onto the 6502 stack, under this call's return: Write's value while its width
    // is worked out
    PushTop()
    {
        PLA
        STA prMag0
        PLA
        STA prMag1
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDA ZP.TOP2
        PHA
        LDA ZP.TOP3
        PHA
        LDA prMag1
        PHA
        LDA prMag0
        PHA
    }

    // TOP back from the 6502 stack (PushTop's)
    PullTop()
    {
        PLA
        STA prMag0
        PLA
        STA prMag1
        PLA
        STA ZP.TOP3
        PLA
        STA ZP.TOP2
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        LDA prMag1
        PHA
        LDA prMag0
        PHA
    }

    // IDY = the address X (low), Y (high) + TOP times A: an array's element (A its size, not a
    // power of two; TOP the index). Munts TOP
    ElemAt()
    {
        STX ZP.IDYL
        STY ZP.IDYH
        STA prMag0
        loop
        {
            LSR prMag0
            if (C)
            {
                CLC
                LDA ZP.IDYL
                ADC ZP.TOP0
                STA ZP.IDYL
                LDA ZP.IDYH
                ADC ZP.TOP1
                STA ZP.IDYH
            }
            LDA prMag0
            if (Z) { break; }
            ASL ZP.TOP0
            ROL ZP.TOP1
        }
    }

    // A = a char's field width: A - 1 spaces first (none for 0 or 1)
    PadOne()
    {
        CMP #2
        if (NC) { return; }
        DEC A
        Spaces();
    }

    // TOP = 1 if Ctrl+C or the NMI button came since the last look (IsBreak; the BIOS clears it)
    IsBreak()
    {
        LDX #sysIsBreak
        bios();
        LDA #0
        ROL A
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    // DirEntry(folder, n): the folder (A, Y; X = 0: a C string, 1: a string, its length first)
    // and n (TOP): A (low), Y (high) = the name of its entry n (0 the first), a C string with '/'
    // after a folder's; past the last, ''. The next n after the last asked carries on from it.
    const byte[] dirFolder = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] dirName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] dirLast   = { 0xFE, 0xFF, 0, 0 };   // the last n asked (0xFFFE: none), its entry
    DirEntry()
    {
        cName();
        dirFrom();
    }

    // the name (A, Y; X = 0: a C string, 1: a string, its length first) into dirFolder, a C
    // string (31 characters at most). Uses IDX, prMag2
    cName()
    {
        STA ZP.IDXL
        STY ZP.IDXH
        LDY #0
        LDA #0xFF
        CPX #0
        if (NZ)
        {
            LDA [ZP.IDXL]                   // a string's length
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
        }
        STA prMag2
        loop
        {
            CPY prMag2
            if (Z) { break; }
            CPY #31
            if (Z) { break; }
            LDA [ZP.IDXL], Y
            if (Z) { break; }
            STA dirFolder, Y
            INY
        }
        LDA #0
        STA dirFolder, Y
    }

    // DirEntry's walk: dirFolder, n (TOP)
    dirFrom()
    {
        // from the last one asked when n is the next, else from the first
        STZ ZP.ACCL
        STZ ZP.ACCH
        LDA ZP.TOP0
        STA prMag0                          // the entries to pass over
        LDA ZP.TOP1
        STA prMag1
        SEC
        LDA ZP.TOP0
        SBC dirLast
        TAX
        LDA ZP.TOP1
        SBC dirLast+1
        if (Z)
        {
            DEX
            if (Z)
            {
                STZ prMag0
                STZ prMag1
                CLC
                LDA dirLast+2
                ADC #1
                STA ZP.ACCL
                LDA dirLast+3
                ADC #0
                STA ZP.ACCH
            }
        }
        LDA ZP.TOP0
        STA dirLast
        LDA ZP.TOP1
        STA dirLast+1
        loop
        {
            LDA #(dirFolder % 256)
            STA ZP.STRL
            LDA #(dirFolder / 256)
            STA ZP.STRH
            LDX #sysFileEntry
            bios();
            if (NC)
            {
                LDA #0xFE
                STA dirLast
                LDA #0xFF
                STA dirLast+1
                LDA #(noWord % 256)
                LDY #(noWord / 256)
                return;
            }
            LDX prMag0
            if (Z)
            {
                LDX prMag1
                if (Z) { break; }
                DEC prMag1
            }
            DEC prMag0
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        AND #0x40                           // Flags.Folder
        STA prMag2
        LDA ZP.ACCL
        STA dirLast+2
        LDA ZP.ACCH
        STA dirLast+3
        LDY #0
        loop
        {
            LDA [ZP.STRL], Y
            if (Z) { break; }
            STA dirName, Y
            INY
            CPY #31
            if (Z) { break; }
        }
        LDA prMag2
        if (NZ)
        {
            LDA #'/'
            STA dirName, Y
            INY
        }
        LDA #0
        STA dirName, Y
        LDA #(dirName % 256)
        LDY #(dirName / 256)
    }

    // ReadAt(name, block, v, n): the name (A, Y; X as DirEntry's), block (ACC: 256 bytes a
    // block), v's address (IDX) and n (TOP): reads n bytes of the file from the block's start
    // into v. TOP = the bytes read: fewer at the file's end, 0 past it or with no such file
    ReadAt()
    {
        PHA
        LDA ZP.IDXL
        STA prMag0
        LDA ZP.IDXH
        STA prMag1
        PLA
        cName();
        LDA prMag0
        STA ZP.IDXL
        LDA prMag1
        STA ZP.IDXH
        LDX ZP.ACCL
        LDY ZP.ACCH
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        STX ZP.TOP1                         // where: block * 256
        STY ZP.TOP2
        STZ ZP.TOP0
        STZ ZP.TOP3
        LDA #(dirFolder % 256)
        STA ZP.STRL
        LDA #(dirFolder / 256)
        STA ZP.STRH
        LDA #2                              // DirWalkAction.FindFile
        LDX #sysFileReadAt
        bios();
        if (NC)
        {
            STZ ZP.ACCL
            STZ ZP.ACCH
            STZ ZP.LastError                // no file is 0 bytes, not the program's failure
        }
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
    }

    // TOP = the next key, not shown (Read(Kbd, c))
    ReadKey()
    {
        LDX #sysWaitChar
        bios();
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    // TOP2-3 = TOP1's sign: an integer becomes a longint
    WidenTop()
    {
        LDA ZP.TOP1
        ASL A
        LDA #0
        if (C) { LDA #0xFF }
        STA ZP.TOP2
        STA ZP.TOP3
    }

    // NEXT2-3 = NEXT1's sign
    WidenNext()
    {
        LDA ZP.NEXT1
        ASL A
        LDA #0
        if (C) { LDA #0xFF }
        STA ZP.NEXT2
        STA ZP.NEXT3
    }

    // TOP = NEXT shl TOP (integers; a count past 15 gives 0)
    Shl()
    {
        LDX ZP.TOP0
        LDA ZP.TOP1
        if (NZ) { LDX #16 }
        loop
        {
            CPX #0
            if (Z) { break; }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            DEX
        }
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
    }

    // TOP = NEXT shr TOP (integers, 0s in from the left)
    Shr()
    {
        LDX ZP.TOP0
        LDA ZP.TOP1
        if (NZ) { LDX #16 }
        loop
        {
            CPX #0
            if (Z) { break; }
            LSR ZP.NEXT1
            ROR ZP.NEXT0
            DEX
        }
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
    }

    // A spaces
    Spaces()
    {
        loop
        {
            CMP #0
            if (Z) { break; }
            PHA
            LDA #' '
            LDX #sysPrintChar
            bios();
            PLA
            DEC A
        }
    }

    // Write(i:A): the integer in TOP0-1, right-aligned in A characters
    WriteInt()
    {
        PHA
        WidenTop();
        PLA
        WriteLong();
    }

    // Write(l:A): the longint in TOP, right-aligned in A characters
    WriteLong()
    {
        STA Width
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA prMag0, X
            DEX
            if (MI) { break; }
        }
        STZ prLength
        LDA ZP.TOP3
        if (MI)
        {
            INC prLength                    // its '-'
            negateMag();
        }
        Digits();
        CLC
        ADC prLength
        PadTo();
        LDX #sysLongPrint
        bios();
    }

    // prMag = -prMag (X from 0xFC up to 0: INX keeps the borrow in C)
    negateMag()
    {
        SEC
        LDX #0xFC
        loop
        {
            LDA #0
            SBC prMag0+4, X
            STA prMag0+4, X
            INX
            if (Z) { break; }
        }
    }

    // the powers of ten from 10 to 10^9, each 4 bytes (LSB first)
    const byte[] tens = { 0x0A, 0x00, 0x00, 0x00,  0x64, 0x00, 0x00, 0x00,  0xE8, 0x03, 0x00, 0x00,
                          0x10, 0x27, 0x00, 0x00,  0xA0, 0x86, 0x01, 0x00,  0x40, 0x42, 0x0F, 0x00,
                          0x80, 0x96, 0x98, 0x00,  0x00, 0xE1, 0xF5, 0x05,  0x00, 0xCA, 0x9A, 0x3B };

    // A = the decimal digits of prMag (unsigned, 1 to 10)
    Digits()
    {
        LDY #1                              // digits so far
        LDX #0                              // tens' place
        loop
        {
            // prMag >= the next power of ten?
            LDA prMag0
            CMP tens, X
            LDA prMag1
            SBC tens+1, X
            LDA prMag2
            SBC tens+2, X
            LDA prMag3
            SBC tens+3, X
            if (NC) { break; }
            INY
            INX
            INX
            INX
            INX
            CPX #36
            if (Z) { break; }
        }
        TYA
    }

    // spaces for a field Width wide that A characters fill
    PadTo()
    {
        STA prLength
        LDA Width
        SEC
        SBC prLength
        if (NC) { return; }
        Spaces();
    }

    // Write(b:A): TRUE or FALSE (TOP0), right-aligned in A characters
    WriteBool()
    {
        STA Width
        LDA ZP.TOP0
        if (Z)
        {
            LDA #5
            PadTo();
            LDA #(sFalse % 256)
            STA ZP.STRL
            LDA #(sFalse / 256)
            STA ZP.STRH
        }
        else
        {
            LDA #4
            PadTo();
            LDA #(sTrue % 256)
            STA ZP.STRL
            LDA #(sTrue / 256)
            STA ZP.STRH
        }
        LDX #sysPrintString
        bios();
    }

    // TOP0-1 = |TOP0-1|
    AbsInt()
    {
        LDA ZP.TOP1
        if (MI)
        {
            SEC
            LDA #0
            SBC ZP.TOP0
            STA ZP.TOP0
            LDA #0
            SBC ZP.TOP1
            STA ZP.TOP1
        }
    }

    // TOP = |TOP|
    AbsLong()
    {
        LDA ZP.TOP3
        if (MI)
        {
            SEC
            LDX #0xFC                       // up to 0: INX keeps the borrow in C
            loop
            {
                LDA #0
                SBC ZP.TOP0+4, X
                STA ZP.TOP0+4, X
                INX
                if (Z) { break; }
            }
        }
    }

    // The data area (pas's globals other than zero page ones): ACC bytes below 0xD9F8, which pas
    // gave fixed addresses. They are in the heap's top block (what is above 0xDA00 with them: the screen's
    // driver may have it, and then the heap ends there), claimed first and cleared: of the
    // empty heap (first fit, cut from the start) a block of all but the top t bytes is taken,
    // then the top t, then the first is given back. Out: C set, or C clear (said so)
    Claim()
    {
        // t = (ACC + 10 + 7) & ~7: the top block, header and all, so that its data starts at or
        // below 0xD9F8 - ACC, and the pages from 0xDA00 to the top of memory
        CLC
        LDA ZP.ACCL
        ADC #17
        AND #0xF8
        STA prMag0
        LDA ZP.ACCH
        ADC ramTop
        SEC
        SBC #0xDA
        STA prMag1
        LDX #sysMemMaximum
        bios();                             // ACC = the largest request: the heap less 2
        SEC
        LDA ZP.ACCL
        SBC prMag0
        STA ZP.ACCL
        LDA ZP.ACCH
        SBC prMag1
        STA ZP.ACCH
        if (NC) { noRoom(); return; }
        LDX #sysMemAllocateRaw
        bios();                             // all but the top t
        if (NC) { noRoom(); return; }
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        SEC
        LDA prMag0
        SBC #2
        STA ZP.ACCL
        LDA prMag1
        SBC #0
        STA ZP.ACCH
        LDX #sysMemAllocate
        bios();                             // the top t, cleared: from the top - t + 2
        if (NC) { PLA PLA noRoom(); return; }
        SEC
        LDA #0x02
        SBC prMag0
        STA prMag0
        LDA ramTop
        SBC prMag1
        CMP ZP.IDXH
        if (NZ) { PLA PLA noRoom(); return; }
        LDA prMag0
        CMP ZP.IDXL
        if (NZ) { PLA PLA noRoom(); return; }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        LDX #sysMemFree
        bios();
        SEC
    }

    // An array's memory: ACC bytes, cleared. Out: C set and IDX = it, or C clear (said so)
    Alloc()
    {
        LDX #sysMemAllocate
        bios();
        if (C) { return; }
        noRoom();
    }

    // "out of memory", C clear
    noRoom()
    {
        LDA #(noMemory % 256)
        STA ZP.STRL
        LDA #(noMemory / 256)
        STA ZP.STRH
        LDX #sysPrintString
        bios();
        CLC
    }

    // IDX = ACC bytes of the heap. No room: the program ends
    Take()
    {
        LDX #sysMemAllocateRaw
        bios();
        if (NC)
        {
            noRoom();
            LDX BreakSP
            TXS
        }
    }

    const byte[] spilled = { 0, 0, 0 };     // the last string Spill kept: the one before it (2), the string
                                            // [2] how many wait: the last is not in the heap
    // Another left side is to wait in the string at A (low), Y (high) (PStr's Sb2): the one
    // there, if one is, is kept in the heap until Unspill. No room: the program ends
    Spill()
    {
        LDX spilled+2
        INC spilled+2
        CPX #0
        if (Z) { return; }
        STA ZP.IDYL
        STY ZP.IDYH
        LDA [ZP.IDYL]
        CLC
        ADC #3
        STA ZP.ACCL
        LDA #0
        ADC #0
        STA ZP.ACCH
        Take();
        LDA spilled
        STA [ZP.IDXL]
        LDY #1
        LDA spilled+1
        STA [ZP.IDXL], Y
        LDA ZP.IDXL
        STA spilled
        LDA ZP.IDXH
        STA spilled+1
        CLC                                 // after the link
        LDA ZP.IDXL
        ADC #2
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
        copyString();
    }

    // The left side in the string at A, Y is done with: the one Spill kept is back there
    Unspill()
    {
        DEC spilled+2
        if (Z) { return; }
        STA ZP.IDXL
        STY ZP.IDXH
        LDA spilled
        STA ZP.IDYL
        LDA spilled+1
        STA ZP.IDYH
        LDA [ZP.IDYL]
        PHA
        LDY #1
        LDA [ZP.IDYL], Y
        PHA
        CLC
        LDA ZP.IDYL
        ADC #2
        STA ZP.IDYL
        if (C) { INC ZP.IDYH }
        copyString();
        LDA spilled
        STA ZP.IDXL
        LDA spilled+1
        STA ZP.IDXH
        PLA
        STA spilled+1
        PLA
        STA spilled
        LDX #sysMemFree
        bios();
    }

    // The string at [ZP.IDY] to [ZP.IDX]: its length and its characters
    copyString()
    {
        LDA [ZP.IDYL]
        TAY
        loop
        {
            LDA [ZP.IDYL], Y
            STA [ZP.IDXL], Y
            DEY
            CPY #0xFF
            if (Z) { break; }
        }
    }

    // A bytes from [ZP.IDY] to [ZP.IDX] (a record's copy)
    Move()
    {
        TAY
        loop
        {
            CPY #0
            if (Z) { break; }
            DEY
            LDA [ZP.IDYL], Y
            STA [ZP.IDXL], Y
        }
    }

    // A typed constant's first value: A (low), Y (high) = its address (2 bytes), how many bytes, the bytes
    Init()
    {
        STA ZP.IDYL
        STY ZP.IDYH
        LDA [ZP.IDYL]
        STA ZP.IDXL
        LDY #1
        LDA [ZP.IDYL], Y
        STA ZP.IDXH
        INY
        LDA [ZP.IDYL], Y
        PHA
        CLC
        LDA ZP.IDYL
        ADC #3
        STA ZP.IDYL
        if (C) { INC ZP.IDYH }
        PLA
        Move();
    }

    // New's blocks: each is the next one's address (2 bytes), then the variable; the newest first
    const byte[] heapList = { 0, 0 };

    // New(p): ACC bytes for p^ (cleared), its address into p (at the address in TOP). Out of
    // memory: said so, and the program stops
    New()
    {
        CLC
        LDA ZP.ACCL
        ADC #2
        STA ZP.ACCL
        if (C) { INC ZP.ACCH }
        LDX #sysMemAllocate
        bios();
        if (NC)
        {
            noRoom();
            LDX BreakSP
            TXS
            RTS                             // out of Hopper(): the program ends
        }
        LDA heapList
        STA [ZP.IDXL]
        LDY #1
        LDA heapList+1
        STA [ZP.IDXL], Y
        LDA ZP.IDXL
        STA heapList
        LDA ZP.IDXH
        STA heapList+1
        CLC
        LDA ZP.IDXL
        ADC #2
        STA [ZP.TOP0]
        LDA ZP.IDXH
        ADC #0
        STA [ZP.TOP0], Y
    }

    // Mark(p): the heap as it is now into p (at the address in TOP)
    Mark()
    {
        LDA heapList
        STA [ZP.TOP0]
        LDY #1
        LDA heapList+1
        STA [ZP.TOP0], Y
    }

    // Release(p): the blocks New took since Mark(p) gave back (p's value in TOP)
    Release()
    {
        loop
        {
            LDA heapList
            CMP ZP.TOP0
            if (Z)
            {
                LDA heapList+1
                CMP ZP.TOP1
                if (Z) { return; }
            }
            LDA heapList
            ORA heapList+1
            if (Z) { return; }
            LDA heapList
            STA ZP.IDXL
            LDA heapList+1
            STA ZP.IDXH
            LDA [ZP.IDXL]
            STA heapList
            LDY #1
            LDA [ZP.IDXL], Y
            STA heapList+1
            LDX #sysMemFree
            bios();
        }
    }

    // Dispose(p): p^ given back (p's value in TOP): its block out of the list
    Dispose()
    {
        SEC
        LDA ZP.TOP0
        SBC #2
        STA ZP.TOP0
        LDA ZP.TOP1
        SBC #0
        STA ZP.TOP1                         // its block
        LDA #(heapList % 256)
        STA ZP.IDXL
        LDA #(heapList / 256)
        STA ZP.IDXH                         // what points at it
        loop
        {
            LDA [ZP.IDXL]
            CMP ZP.TOP0
            if (Z)
            {
                LDY #1
                LDA [ZP.IDXL], Y
                CMP ZP.TOP1
                if (Z) { break; }
            }
            LDY #1
            LDA [ZP.IDXL], Y
            TAX
            LDA [ZP.IDXL]
            STA ZP.IDXL
            STX ZP.IDXH
            ORA ZP.IDXH
            if (Z) { return; }              // not New's
        }
        // IDX's link = the block's
        LDA [ZP.TOP0]
        STA [ZP.IDXL]
        LDY #1
        LDA [ZP.TOP0], Y
        STA [ZP.IDXL], Y
        LDA ZP.TOP0
        STA ZP.IDXL
        LDA ZP.TOP1
        STA ZP.IDXH
        LDX #sysMemFree
        bios();
    }

    // ACC bytes from [ZP.IDY] to [ZP.IDX] (an array's or a big record's copy). Munts: IDX, IDY, ACC
    MoveN()
    {
        LDY #0
        loop
        {
            LDA ZP.ACCH
            if (Z) { break; }
            loop
            {
                LDA [ZP.IDYL], Y
                STA [ZP.IDXL], Y
                INY
                if (Z) { break; }
            }
            INC ZP.IDYH
            INC ZP.IDXH
            DEC ZP.ACCH
        }
        LDA ZP.ACCL
        Move();
    }

    // A bytes at [ZP.IDY] against A bytes at [ZP.IDX] (packed arrays of char): the flags as CMP
    // leaves them, Z equal, C the left after or equal
    CompareN()
    {
        STA Width
        LDY #0
        loop
        {
            CPY Width
            if (Z) { LDA #0 CMP #0 return; }     // equal: Z and C
            LDA [ZP.IDYL], Y
            CMP [ZP.IDXL], Y
            if (NZ) { return; }
            INY
        }
    }

    // the BIOS call X
    // Chain(s): the line (A, Y; X = 0: a C string, 1: a string, its length first), 63 characters
    // at most, for the shell to run when the program returns (the BIOS's Chain, 0x84: '@' first
    // makes it quiet; the BIOS copies the line). A string gets a 0 after its last character while
    // the BIOS reads it. A longer line, or one that does not fit the shell's queue, is refused
    // with FilenameTooLong, and the program then ends failed.
    Chain()
    {
        STA ZP.STRL
        STY ZP.STRH
        CPX #0
        if (NZ)
        {
            LDA [ZP.STRL]                   // the length
            INC ZP.STRL
            if (Z) { INC ZP.STRH }
            TAY                             // the byte after the last character
            LDA [ZP.STRL], Y
            PHA
            PHY
            LDA #0
            STA [ZP.STRL], Y
            LDX #0x84
            bios();
            PLY
            PLA
            STA [ZP.STRL], Y                // put back (C kept)
            return;
        }
        LDX #0x84
        bios();
    }

    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

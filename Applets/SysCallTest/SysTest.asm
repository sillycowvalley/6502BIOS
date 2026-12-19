program SysTest
{
    // Exercises the BIOS system calls and prints results for Hopper6502.Bios.Tests.
    // SYSTEST            : prints the arguments
    // SYSTEST MATH       : Long add/sub/mul/div/mod and comparisons over a table of pairs
    // SYSTEST NUMBERS    : the same for each pair of longs in LONGS.DAT
    // SYSTEST PRINT      : LongPrint edge values
    // SYSTEST HEAP       : heap edge cases and a random allocate / free stress run
    // SYSTEST TIME       : Delay(1000) between two markers, Millis and Seconds
    // SYSTEST MONO       : Millis never goes backwards
    // SYSTEST GPIO       : pin calls
    // SYSTEST CFILE      : C-style file calls
    // SYSTEST STREAM     : stream file calls, 0-byte file, 32 KB limit
    // SYSTEST BREAK      : waits for Ctrl-C / NMI
    // SYSTEST KEYS       : prints the code of each key until 'Q'
    // SYSTEST INVALID    : invalid call IDs
    // SYSTEST UNUSED     : the Long IDs the v2 BIOS no longer has are invalid
    // SYSTEST REGS       : Y is preserved by every call
    // SYSTEST ERASE      : FileFormat
    // SYSTEST XSAVE      : FileExists and FileEntry in the middle of a save
    // SYSTEST FILL name n: saves n pieces of 256 bytes (n = 0-255) as name with AppendStream
    // SYSTEST LOAD name  : FileSize and FileLoad (v2 board): prints size, bytes loaded, 16-bit sum
    // SYSTEST AT name    : FileReadAt at the offsets in atTests: prints "bytes sum" (hex) for each
    // SYSTEST AC         : FileReadAt's kept file after a save, another save, a rename, a delete, a
    //                      folder change and a format: prints the byte each read gives ('-': none)
    // SYSTEST FLOAT [F]  : for each pair of floats in FLOATS.DAT prints
    //                      ADD SUB MUL DIV TOLONG(first) LT EQ ADDTO SUBTO MULTO (into TOP);
    //                      with F, the heap full first (Mul has no room for its tables)
    // SYSTEST FROMLONG   : for each long in FROMLONG.DAT prints Float.FromLong's result
    // SYSTEST FPRINT     : for each float and digit count (5 bytes) in FPRINT.DAT, Float.Print
    // Folders (v2): each prints C as 1 or 0 at the end of its line
    // SYSTEST DMK path   : makes a folder (FileStartSave, FileEndSave with the folder flag)
    // SYSTEST DCD path   : DirChange
    // SYSTEST DPW [n]    : DirName into a buffer of n bytes (default 64): prints the path
    // SYSTEST DRN a b    : FileRename
    // SYSTEST DLS [path] : FileEntry for each entry of the folder (default the current one):
    //                      prints "number name length flags"

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Time"
    uses "../System/GPIO"
    uses "../System/File"
    uses "../System/Serial"
    uses "../System/Float"
    uses "../System/FloatMul"
    uses "../System/FloatAdd"

    const byte slots    = 0x60;
    const byte ptrL     = slots + 0;
    const byte ptrH     = slots + 1;
    const byte ptr      = slots + 0;
    const byte countL   = slots + 2;
    const byte countH   = slots + 3;
    const byte index    = slots + 4;
    const byte randL    = slots + 5;
    const byte randH    = slots + 6;
    const byte fillByte = slots + 7;
    const byte sizeL    = slots + 8;
    const byte sizeH    = slots + 9;
    const byte failsL   = slots + 10;
    const byte failsH   = slots + 11;
    const byte okL      = slots + 12;
    const byte okH      = slots + 13;
    const byte prev0    = slots + 14;   // 4 bytes
    const byte availL   = slots + 18;
    const byte availH   = slots + 19;
    const byte errors   = slots + 20;
    const byte temp     = slots + 21;

    // heap stress slots: 16 entries of pointer (2), size (2), fill (1); the float pair
    // (0x0400 is in the reserved extended stack pages, which the BIOS does not use)
    const uint table    = 0x0400;
    // the C file calls' buffers: user RAM well above the program (FRead fills 1000 bytes at
    // fileBuffer + 0x100), not the BIOS's RAM at 0x0500-0x0AFF
    const uint fileBuffer = 0xD000;

    // operand pairs for MATH: NEXT then TOP, LSB first
    const byte[] pairs = {
        0x00,0x00,0x00,0x00,  0x00,0x00,0x00,0x00,   // 0 / 0
        0x05,0x00,0x00,0x00,  0x03,0x00,0x00,0x00,   // 5, 3
        0xFB,0xFF,0xFF,0xFF,  0x03,0x00,0x00,0x00,   // -5, 3
        0x05,0x00,0x00,0x00,  0xFD,0xFF,0xFF,0xFF,   // 5, -3
        0xFB,0xFF,0xFF,0xFF,  0xFD,0xFF,0xFF,0xFF,   // -5, -3
        0xFF,0xFF,0xFF,0x7F,  0x01,0x00,0x00,0x00,   // MAX, 1
        0x00,0x00,0x00,0x80,  0x01,0x00,0x00,0x00,   // MIN, 1
        0x00,0x00,0x00,0x80,  0xFF,0xFF,0xFF,0xFF,   // MIN, -1
        0xFF,0xFF,0xFF,0x7F,  0x00,0x00,0x00,0x80,   // MAX, MIN
        0x00,0x00,0x00,0x80,  0xFF,0xFF,0xFF,0x7F,   // MIN, MAX
        0x15,0xCD,0x5B,0x07,  0xE8,0x03,0x00,0x00,   // 123456789, 1000
        0xEB,0x32,0xA4,0xF8,  0xE8,0x03,0x00,0x00,   // -123456789, 1000
        0x78,0x56,0x34,0x12,  0xF0,0xDE,0xBC,0x9A,   // 0x12345678, 0x9ABCDEF0
        0x01,0x00,0x00,0x00,  0x01,0x00,0x00,0x00,   // 1, 1
        0xFF,0xFF,0xFF,0xFF,  0xFF,0xFF,0xFF,0xFF,   // -1, -1
        0x64,0x00,0x00,0x00,  0x07,0x00,0x00,0x00,   // 100, 7
        0xFF,0xFF,0x00,0x00,  0x01,0x00,0x01,0x00,   // 0xFFFF, 0x10001
        0x40,0x42,0x0F,0x00,  0xC0,0xBD,0xF0,0xFF,   // 1000000, -1000000
        0x00,0x00,0x00,0x00,  0x01,0x00,0x00,0x00,   // 0, 1
        0x01,0x00,0x00,0x80,  0xFF,0xFF,0xFF,0xFF    // MIN+1, -1
    };
    const byte pairCount = 20;

    const byte[] printValues = {
        0x00,0x00,0x00,0x00,  0xFF,0xFF,0xFF,0xFF,  0xFF,0xFF,0xFF,0x7F,  0x00,0x00,0x00,0x80,
        0x40,0x42,0x0F,0x00,  0x0A,0x00,0x00,0x00,  0xF6,0xFF,0xFF,0xFF,  0x09,0x00,0x00,0x00
    };
    const byte printCount = 8;

    const string modeW      = "w";
    const string modeWX     = "wx";     // write an executable
    const string modeR      = "r";
    const string nameText   = "test.txt";
    const string nameCom    = "cprog";
    const string nameMissing = "MISSING.TXT";
    const string nameEmpty  = "EMPTY.DAT";
    const string nameBig    = "BIG.DAT";
    const string nameFloats = "FLOATS.DAT";
    const string nameLongs  = "LONGS.DAT";
    const string nameFromLong = "FROMLONG.DAT";
    const string nameFPrint = "FPRINT.DAT";
    const string nameMix    = "MIX.DAT";
    const string nameSys    = "systest";
    const string nameA      = "A.TXT";
    const string nameEmptyPath = "";
    const string msgOk      = " OK";
    const string msgBad     = " BAD ";

    // ---- C file call wrappers ----
    fopen()  { LDX # SysCall.FOpen   JMP [ZP.BIOSDISPATCH] }
    fclose() { LDX # SysCall.FClose  JMP [ZP.BIOSDISPATCH] }
    fgetc()  { LDX # SysCall.FGetC   JMP [ZP.BIOSDISPATCH] }
    fread()  { LDX # SysCall.FRead   JMP [ZP.BIOSDISPATCH] }
    fputc()  { LDX # SysCall.FPutC   JMP [ZP.BIOSDISPATCH] }
    fwrite() { LDX # SysCall.FWrite  JMP [ZP.BIOSDISPATCH] }
    callX()  { JMP [ZP.BIOSDISPATCH] }

    // ---- float call wrappers (the comparisons beyond LT and EQ come from System/Float) ----
    fadd() { PHY Float.Add(); PLY }
    fsub() { PHY Float.Sub(); PLY }
    fmul() { PHY Float.Mul(); PLY }
    fdiv() { PHY Float.Div(); PLY }
    ftolong() { PHY Float.ToLong(); PLY }
    flt() { PHY Float.LT(); PLY }
    feq() { PHY Float.EQ(); PLY }

    // ---- helpers ----
    printAY()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    ok()   { LDA #(msgOk % 256)  LDY #(msgOk / 256)  printAY(); Print.NewLine(); }

    // A = code of the failed check
    bad()
    {
        PHA
        LDA #(msgBad % 256)
        LDY #(msgBad / 256)
        printAY();
        PLA
        Print.Hex();
        Print.NewLine();
        INC errors
    }

    // prints the four bytes at zero page X as 8 hex digits (MSB first)
    // (system calls destroy X but keep Y)
    printLong()
    {
        TXA
        TAY
        LDA 0x0003, Y
        Print.Hex();
        LDA 0x0002, Y
        Print.Hex();
        LDA 0x0001, Y
        Print.Hex();
        LDA 0x0000, Y
        Print.Hex();
    }

    // prints '1' if C else '0'
    printC()
    {
        LDA #'0'
        if (C) { LDA #'1' }
        Print.Char();
    }

    // copies pair 'index' to table
    pairToTable()
    {
        LDA index
        ASL A
        ASL A
        ASL A
        TAY
        LDX #0
        loop
        {
            LDA pairs, Y
            STA table, X
            INY
            INX
            CPX #8
            if (Z) { break; }
        }
    }

    // ---- MATH ----
    // each pair: ADD SUB MUL DIV MOD LT GT EQ NE LE GE, then "S" if NEXT or TOP changed
    math()
    {
        STZ index
        loop
        {
            pairToTable();
            mathOne();
            INC index
            LDA index
            CMP # pairCount
            if (Z) { break; }
        }
    }

    // NUMBERS: the pairs in LONGS.DAT
    numbers()
    {
        LDA #(nameLongs % 256) LDY #(nameLongs / 256) openData();
        if (NC) { return; }
        loop
        {
            LDA #8
            readRecord();
            if (NZ) { break; }
            mathOne();
        }
        closeData();
    }

    // the line for the pair in table
    mathOne()
    {
        loadTable(); Long.Add(); LDX # ZP.NEXT printLong(); Print.Space();
        loadTable(); Long.Sub(); LDX # ZP.NEXT printLong(); Print.Space();
        loadTable(); Long.Mul(); LDX # ZP.NEXT printLong(); Print.Space();
        loadTable(); STZ ZP.LastError Long.Div();
        if (C) { LDX # ZP.NEXT printLong(); } else { printDZ(); }
        Print.Space();
        loadTable(); STZ ZP.LastError Long.Mod();
        if (C) { LDX # ZP.NEXT printLong(); } else { printDZ(); }
        Print.Space();
        loadTable(); Long.LT(); printC();
        loadTable(); Long.GT(); printC();
        loadTable(); Long.EQ(); printC();
        loadTable(); Long.NE(); printC();
        loadTable(); Long.LE(); printC();
        loadTable(); Long.GE(); printC();
        // comparisons change neither NEXT nor TOP
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            CMP table, X
            if (NZ) { LDA #'S' Print.Char(); break; }
            LDA ZP.TOP0, X
            CMP table + 4, X
            if (NZ) { LDA #'S' Print.Char(); break; }
            DEX
            if (MI) { break; }
        }
        Print.NewLine();
    }

    // A/Y = the name of a data file: opens it for reading. C clear (and BAD 130) if missing.
    openData()
    {
        setName();
        LDA #(modeR % 256) LDY #(modeR / 256) setMode();
        fopen();
        LDA ZP.TOP0
        if (Z) { LDA #130 bad(); CLC return; }
        SEC
    }

    // A = a record's size: reads the next one into table. Z set if a whole record came.
    readRecord()
    {
        PHA
        fileOne();
        LDA #(table % 256)
        STA ZP.IDXL
        LDA #(table / 256)
        STA ZP.IDXH
        PLA
        PHA
        STA ZP.IDYL
        STZ ZP.IDYH
        LDA #1
        STA ZP.ACCL
        STZ ZP.ACCH
        fread();
        PLA
        CMP ZP.TOP0
    }

    closeData()
    {
        fileOne();
        fclose();
    }

    printDZ()
    {
        LDA ZP.LastError
        CMP #0x30
        if (Z)
        {
            LDA #'D' Print.Char(); LDA #'Z' Print.Char();
            LDY #6
            loop { LDA #'-' Print.Char(); DEY if (Z) { break; } }
        }
        else
        {
            LDA #'?' Print.Char();
        }
    }

    // ---- PRINT ----
    printTest()
    {
        STZ index
        loop
        {
            LDA index
            ASL A
            ASL A
            TAY
            LDX #0
            loop
            {
                LDA printValues, Y
                STA ZP.TOP0, X
                INY
                INX
                CPX #4
                if (Z) { break; }
            }
            Long.Print();
            Print.Space();
            INC index
            LDA index
            CMP # printCount
            if (Z) { break; }
        }
        Print.NewLine();
    }

    // ---- HEAP ----
    // 16-bit Galois LFSR, 8 steps
    random()
    {
        LDX #8
        loop
        {
            LSR randH
            ROR randL
            if (C)
            {
                LDA randH
                EOR #0xB4
                STA randH
            }
            DEX
            if (Z) { break; }
        }
    }

    // Y = table offset of slot 'index' (5 bytes each)
    slotOffset()
    {
        LDA index
        ASL A
        ASL A
        CLC
        ADC index
        TAY
    }

    heap()
    {
        STZ errors
        // Free(0) is harmless
        STZ ZP.IDXL
        STZ ZP.IDXH
        Memory.Free();
        if (NC) { LDA #1 bad(); }
        // a pointer that is not a block
        LDA #0x05
        STA ZP.IDXL
        LDA #0x0B
        STA ZP.IDXH
        STZ ZP.LastError
        Memory.Free();
        if (C) { LDA #2 bad(); }
        LDA ZP.LastError
        CMP #0x21
        if (NZ) { LDA #3 bad(); }
        // too big: C clear, IDX = 0, OutOfMemory
        LDA #0xF8
        STA ZP.ACCL
        LDA #0xFF
        STA ZP.ACCH
        STZ ZP.LastError
        LDA #0x77
        STA ZP.IDXL
        Memory.Allocate();
        if (C) { LDA #4 bad(); }
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (NZ) { LDA #5 bad(); }
        LDA ZP.LastError
        CMP #0x20
        if (NZ) { LDA #6 bad(); }
        LDA ZP.ACCH                 // ACC preserved
        CMP #0xFF
        if (NZ) { LDA #7 bad(); }
        STZ ZP.LastError
        // the first block of an empty heap starts on a page: 254 bytes -> IDXL = 2
        LDA #254
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        LDA ZP.IDXL
        CMP #2
        if (NZ) { LDA #8 bad(); }
        LDA ZP.IDXH
        STA ptrH
        // a second 254-byte block starts on the next page
        Memory.Allocate();
        LDA ZP.IDXL
        CMP #2
        if (NZ) { LDA #9 bad(); }
        LDA ZP.IDXH
        SEC
        SBC ptrH
        CMP #1
        if (NZ) { LDA #10 bad(); }
        // double free is detected (Free keeps IDX)
        Memory.Free();
        if (NC) { LDA #11 bad(); }
        Memory.Free();
        if (C) { LDA #12 bad(); }
        LDA ZP.LastError
        CMP #0x21
        if (NZ) { LDA #21 bad(); }
        STZ ZP.LastError
        LDA #2
        STA ZP.IDXL
        LDA ptrH
        STA ZP.IDXH
        Memory.Free();
        if (NC) { LDA #13 bad(); }
        // Maximum can be allocated in one piece, then nothing is left
        Memory.Available();
        LDA ZP.ACCL
        STA availL
        LDA ZP.ACCH
        STA availH
        Memory.Maximum();
        Memory.Allocate();
        if (NC) { LDA #14 bad(); }
        LDA ZP.IDXL
        STA ptrL
        LDA ZP.IDXH
        STA ptrH
        Memory.Available();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { LDA #15 bad(); }
        LDA ptrL
        STA ZP.IDXL
        LDA ptrH
        STA ZP.IDXH
        Memory.Free();
        Memory.Available();
        LDA ZP.ACCL
        CMP availL
        if (NZ) { LDA #16 bad(); }
        LDA ZP.ACCH
        CMP availH
        if (NZ) { LDA #17 bad(); }

        // stress: 3000 random steps over 16 slots
        LDY #79
        LDA #0
        loop
        {
            STA table, Y
            DEY
            if (MI) { break; }
        }
        LDA #0xE1
        STA randL
        LDA #0xAC
        STA randH
        STZ okL
        STZ okH
        STZ failsL
        STZ failsH
        LDA #(3000 % 256)
        STA countL
        LDA #(3000 / 256)
        STA countH
        loop
        {
            random();
            LDA randL
            AND #0x0F
            STA index
            slotOffset();
            LDA table + 1, Y
            if (NZ)
            {
                checkAndFree();
            }
            else
            {
                allocateSlot();
            }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
            LDA countL
            ORA countH
            if (Z) { break; }
        }
        // free everything left
        STZ index
        loop
        {
            slotOffset();
            LDA table + 1, Y
            if (NZ) { checkAndFree(); }
            INC index
            LDA index
            CMP #16
            if (Z) { break; }
        }
        Memory.Available();
        LDA ZP.ACCL
        CMP availL
        if (NZ) { LDA #18 bad(); }
        LDA ZP.ACCH
        CMP availH
        if (NZ) { LDA #19 bad(); }
        Memory.Maximum();
        LDA ZP.ACCL
        CMP availL
        if (NZ) { LDA #20 bad(); }   // all merged back into one block
        LDA #'H' Print.Char();
        Print.Space();
        LDA okL
        STA ZP.TOP0
        LDA okH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        Print.Space();
        LDA failsL
        STA ZP.TOP0
        LDA failsH
        STA ZP.TOP1
        Long.Print();
        LDA errors
        if (Z) { ok(); } else { Print.NewLine(); }
    }

    allocateSlot()
    {
        // size 1..4096 (mostly small)
        random();
        LDA randH
        AND #0x0F
        STA ZP.ACCH
        LDA randL
        STA ZP.ACCL
        LDA randL
        AND #0x30
        if (NZ) { STZ ZP.ACCH }      // 3 in 4 are under 256 bytes
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { INC ZP.ACCL }
        STZ ZP.LastError
        Memory.Allocate();
        if (NC)
        {
            LDA ZP.LastError
            CMP #0x20
            if (NZ) { LDA #30 bad(); }
            LDA ZP.IDXL
            ORA ZP.IDXH
            if (NZ) { LDA #31 bad(); }
            STZ ZP.LastError
            INC failsL
            if (Z) { INC failsH }
            return;
        }
        INC okL
        if (Z) { INC okH }
        slotOffset();
        LDA ZP.IDXL
        STA table, Y
        LDA ZP.IDXH
        STA table + 1, Y
        LDA ZP.ACCL
        STA table + 2, Y
        LDA ZP.ACCH
        STA table + 3, Y
        LDA randH
        ORA #1
        STA table + 4, Y
        STA fillByte
        // the block must be zero; then fill it
        LDA ZP.ACCL
        STA sizeL
        LDA ZP.ACCH
        STA sizeH
        LDA ZP.IDXL
        STA ptrL
        LDA ZP.IDXH
        STA ptrH
        zeroCheckFill();
    }

    // Checks that the sizeH:sizeL bytes at ptr are zero, in order, and fills them with
    // fillByte; reports the first byte that is not zero (error 32) and stops there.
    // Whole pages (four bytes a turn), then the rest. Munts: A, X, Y, ptr, sizeL, sizeH
    zeroCheckFill()
    {
        LDX fillByte
        LDY #0
        loop
        {
            LDA sizeH
            if (Z) { break; }
            loop
            {
                LDA [ptr], Y
                if (NZ) { LDA #32 bad(); return; }
                TXA
                STA [ptr], Y
                INY
                LDA [ptr], Y
                if (NZ) { LDA #32 bad(); return; }
                TXA
                STA [ptr], Y
                INY
                LDA [ptr], Y
                if (NZ) { LDA #32 bad(); return; }
                TXA
                STA [ptr], Y
                INY
                LDA [ptr], Y
                if (NZ) { LDA #32 bad(); return; }
                TXA
                STA [ptr], Y
                INY
                if (Z) { break; }
            }
            INC ptrH
            DEC sizeH
        }
        restOfPage();
        if (Z) { return; }
        loop
        {
            LDA [ptr], Y
            if (NZ) { LDA #32 bad(); return; }
            TXA
            STA [ptr], Y
            INY
            if (Z) { break; }
        }
    }

    // For the last sizeL bytes at ptr: ptr = ptr - (256 - sizeL) and Y = 256 - sizeL,
    // so that the bytes end where Y wraps to 0. Z set if sizeL is 0 (nothing left).
    restOfPage()
    {
        LDA sizeL
        if (Z) { return; }
        EOR #0xFF
        INC A
        TAY
        STA sizeL
        LDA ptrL
        SEC
        SBC sizeL
        STA ptrL
        if (NC) { DEC ptrH }
        LDA #1      // NZ
    }

    checkAndFree()
    {
        LDA table, Y
        STA ptrL
        STA ZP.IDXL
        LDA table + 1, Y
        STA ptrH
        STA ZP.IDXH
        LDA table + 2, Y
        STA sizeL
        LDA table + 3, Y
        STA sizeH
        LDA table + 4, Y
        STA fillByte
        LDA #0
        STA table + 1, Y
        checkFill();
        Memory.Free();
        if (NC) { LDA #34 bad(); }
    }

    // Checks that the sizeH:sizeL bytes at ptr are all fillByte, in order; reports the
    // first that is not (error 33) and stops there. Munts: A, Y, ptr, sizeL, sizeH
    checkFill()
    {
        LDY #0
        loop
        {
            LDA sizeH
            if (Z) { break; }
            LDA fillByte
            loop
            {
                CMP [ptr], Y
                if (NZ) { LDA #33 bad(); return; }
                INY
                CMP [ptr], Y
                if (NZ) { LDA #33 bad(); return; }
                INY
                CMP [ptr], Y
                if (NZ) { LDA #33 bad(); return; }
                INY
                CMP [ptr], Y
                if (NZ) { LDA #33 bad(); return; }
                INY
                if (Z) { break; }
            }
            INC ptrH
            DEC sizeH
        }
        restOfPage();
        if (Z) { return; }
        LDA fillByte
        loop
        {
            CMP [ptr], Y
            if (NZ) { LDA #33 bad(); return; }
            INY
            if (Z) { break; }
        }
    }

    // ---- TIME ----
    time()
    {
        LDA #'['
        Print.Char();
        Time.Millis();
        LDX #3
        loop { LDA ZP.TOP0, X STA prev0, X DEX if (MI) { break; } }
        LDA #(1000 % 256)
        STA ZP.TOP0
        LDA #(1000 / 256)
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Time.Delay();
        LDA #']'
        Print.Char();
        LDA ZP.TOP0                 // TOP preserved
        CMP #(1000 % 256)
        if (NZ) { LDA #40 bad(); }
        Time.Millis();
        LDX #3
        loop { LDA ZP.TOP0, X STA ZP.NEXT0, X DEX if (MI) { break; } }
        LDX #3
        loop { LDA prev0, X STA ZP.TOP0, X DEX if (MI) { break; } }
        Long.Sub();                 // NEXT = elapsed ms
        LDX #3
        loop { LDA ZP.NEXT0, X STA ZP.TOP0, X DEX if (MI) { break; } }
        Print.Space();
        Long.Print();
        Print.Space();
        Time.Seconds();
        Long.Print();
        Print.NewLine();
    }

    // Millis must never decrease over 20000 reads
    mono()
    {
        STZ errors
        Time.Millis();
        LDX #3
        loop { LDA ZP.TOP0, X STA prev0, X DEX if (MI) { break; } }
        LDA #(20000 % 256)
        STA countL
        LDA #(20000 / 256)
        STA countH
        loop
        {
            Time.Millis();
            // TOP >= prev (unsigned)?
            LDA ZP.TOP0
            CMP prev0
            LDA ZP.TOP1
            SBC prev0 + 1
            LDA ZP.TOP2
            SBC prev0 + 2
            LDA ZP.TOP3
            SBC prev0 + 3
            if (NC) { LDA #41 bad(); }
            LDX #3
            loop { LDA ZP.TOP0, X STA prev0, X DEX if (MI) { break; } }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
            LDA countL
            ORA countH
            if (Z) { break; }
        }
        LDA #'M' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- GPIO ----
    gpio()
    {
        STZ errors
        // pin 0 output high, pin 1 output low, pin 10 input
        LDA #0  LDY #1  GPIO.PinMode();
        LDA #0  LDY #1  GPIO.PinWrite();
        LDA #1  LDY #1  GPIO.PinMode();
        LDA #1  LDY #0  GPIO.PinWrite();
        LDA #10 LDY #0  GPIO.PinMode();
        LDA #0  GPIO.PinRead();
        if (Z) { LDA #50 bad(); }
        CMP #1
        if (NZ) { LDA #51 bad(); }
        LDA #1  GPIO.PinRead();
        if (NZ) { LDA #52 bad(); }
        LDA #10 GPIO.PinRead();     // pulled up
        CMP #1
        if (NZ) { LDA #53 bad(); }
        // out of range
        STZ ZP.LastError
        LDA #16 LDY #1 GPIO.PinMode();
        if (C) { LDA #54 bad(); }
        LDA ZP.LastError
        CMP #0x31
        if (NZ) { LDA #55 bad(); }
        STZ ZP.LastError
        LDA #200 LDY #1 GPIO.PinWrite();
        if (C) { LDA #56 bad(); }
        LDA #16 GPIO.PinRead();
        if (C) { LDA #57 bad(); }
        STZ ZP.LastError
        // pins 8 and 9 are the I2C bus: output is refused, input (released) is fine
        LDA #8 LDY #1  GPIO.PinMode();
        if (C) { LDA #60 bad(); }
        LDA #9 LDY #1  GPIO.PinMode();
        if (C) { LDA #61 bad(); }
        LDA ZP.DDRB
        AND #0x03
        if (NZ) { LDA #62 bad(); }
        LDA #9 LDY #0  GPIO.PinMode();
        if (NC) { LDA #63 bad(); }
        STZ ZP.LastError
        // port B: driving pin 10 must not set the I2C output bits (PB0, PB1)
        LDA #10 LDY #1  GPIO.PinMode();
        LDA #10 LDY #1  GPIO.PinWrite();   // the test checks the VIA's ORB afterwards
        LDA ZP.DDRA                 // only bits 0 and 1 set
        CMP #0x03
        if (NZ) { LDA #58 bad(); }
        LDA #'G' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- C FILES ----
    setName()   // A/Y = name
    {
        STA ZP.STRL
        STY ZP.STRH
    }
    setMode()   // A/Y = mode string
    {
        STA ZP.NEXT0
        STY ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }
    fileOne()
    {
        LDA #1
        STA ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }

    cfile()
    {
        STZ errors
        // write: 26 letters with fputc, then 1000 bytes with fwrite (4 * 250)
        LDA #(nameText % 256) LDY #(nameText / 256) setName();
        LDA #(modeW % 256) LDY #(modeW / 256) setMode();
        fopen();
        LDA ZP.TOP0
        CMP #1
        if (NZ) { LDA #60 bad(); return; }
        // a second fopen fails while one is open
        LDA #(modeR % 256) LDY #(modeR / 256) setMode();
        fopen();
        LDA ZP.TOP0
        if (NZ) { LDA #61 bad(); }
        LDA #'A'
        STA index
        loop
        {
            fileOne();
            LDA index
            STA ZP.ACCL
            STZ ZP.ACCH
            fputc();
            LDA ZP.TOP0
            CMP index
            if (NZ) { LDA #62 bad(); }
            INC index
            LDA index
            CMP #('Z' + 1)
            if (Z) { break; }
        }
        // source: fileBuffer.. with i & 0xFF
        LDX #0
        loop
        {
            TXA
            STA fileBuffer, X
            INX
            if (Z) { break; }
        }
        LDA #4
        STA index
        loop
        {
            fileOne();
            LDA #(fileBuffer % 256)
            STA ZP.IDXL
            LDA #(fileBuffer / 256)
            STA ZP.IDXH
            LDA #125                    // 2 elements of 125 bytes
            STA ZP.IDYL
            STZ ZP.IDYH
            LDA #2
            STA ZP.ACCL
            STZ ZP.ACCH
            fwrite();
            LDA ZP.TOP0
            CMP #250
            if (NZ) { LDA #63 bad(); }
            LDA ZP.TOP1
            if (NZ) { LDA #64 bad(); }
            DEC index
            if (Z) { break; }
        }
        fileOne();
        fclose();
        LDA ZP.TOP0
        if (NZ) { LDA #65 bad(); }
        // closing again fails
        fileOne();
        fclose();
        LDA ZP.TOP0
        CMP #0xFF
        if (NZ) { LDA #66 bad(); }

        // read it back
        LDA #(nameText % 256) LDY #(nameText / 256) setName();
        LDA #(modeR % 256) LDY #(modeR / 256) setMode();
        fopen();
        LDA ZP.TOP0
        CMP #1
        if (NZ) { LDA #67 bad(); return; }
        LDA #'A'
        STA index
        loop
        {
            fileOne();
            fgetc();
            LDA ZP.TOP0
            CMP index
            if (NZ) { LDA #68 bad(); break; }
            LDA ZP.TOP1
            if (NZ) { LDA #69 bad(); break; }
            INC index
            LDA index
            CMP #('Z' + 1)
            if (Z) { break; }
        }
        // fread 1000 bytes (asking for 1200) into fileBuffer + 0x100
        fileOne();
        LDA #((fileBuffer + 256) % 256)
        STA ZP.IDXL
        LDA #((fileBuffer + 256) / 256)
        STA ZP.IDXH
        LDA #1
        STA ZP.IDYL
        STZ ZP.IDYH
        LDA #(1200 % 256)
        STA ZP.ACCL
        LDA #(1200 / 256)
        STA ZP.ACCH
        fread();
        LDA ZP.TOP0
        CMP #(1000 % 256)
        if (NZ) { LDA #70 bad(); }
        LDA ZP.TOP1
        CMP #(1000 / 256)
        if (NZ) { LDA #71 bad(); }
        // the first 250 bytes are 0..249
        LDX #0
        loop
        {
            TXA
            CMP fileBuffer + 256, X
            if (NZ) { LDA #72 bad(); break; }
            INX
            CPX #250
            if (Z) { break; }
        }
        fileOne();
        fgetc();
        LDA ZP.TOP0
        AND ZP.TOP1
        AND ZP.TOP2
        AND ZP.TOP3
        CMP #0xFF
        if (NZ) { LDA #73 bad(); }   // EOF = -1
        fileOne();
        fclose();
        LDA ZP.TOP0
        if (NZ) { LDA #74 bad(); }

        // "wx" writes an executable
        LDA #(nameCom % 256) LDY #(nameCom / 256) setName();
        LDA #(modeWX % 256) LDY #(modeWX / 256) setMode();
        fopen();
        fileOne();
        LDA #0x60                   // RTS
        STA ZP.ACCL
        fputc();
        fileOne();
        fclose();
        LDA #(nameCom % 256) LDY #(nameCom / 256) setName();
        LDA # FileType.Executable
        File.Exists();
        if (NC) { LDA #75 bad(); }

        // missing file
        LDA #(nameMissing % 256) LDY #(nameMissing / 256) setName();
        LDA #(modeR % 256) LDY #(modeR / 256) setMode();
        STZ ZP.LastError
        fopen();
        LDA ZP.TOP0
        if (NZ) { LDA #76 bad(); }
        LDA ZP.LastError
        CMP #0x10
        if (NZ) { LDA #77 bad(); }
        STZ ZP.LastError
        // fgetc without an open file
        fileOne();
        fgetc();
        LDA ZP.TOP3
        CMP #0xFF
        if (NZ) { LDA #78 bad(); }
        LDA #'C' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- STREAM ----
    stream()
    {
        STZ errors
        // 0-byte file
        LDA #(nameEmpty % 256) LDY #(nameEmpty / 256) setName();
        File.StartSave();
        if (NC) { LDA #80 bad(); }
        LDA #0
        File.EndSave();
        if (NC) { LDA #81 bad(); }
        LDA #(nameEmpty % 256) LDY #(nameEmpty / 256) setName();
        LDA # FileType.Any
        File.Exists();
        if (NC) { LDA #82 bad(); }
        LDA # FileType.Executable
        File.Exists();
        if (C) { LDA #83 bad(); }
        LDA # FileType.Any
        File.StartLoad();
        if (NC) { LDA #84 bad(); }
        File.NextStream();
        if (C) { LDA #85 bad(); }
        // FileDelete
        LDA #(nameEmpty % 256) LDY #(nameEmpty / 256) setName();
        File.Delete();
        if (NC) { LDA #97 bad(); }
        LDA # FileType.Any
        File.Exists();
        if (C) { LDA #98 bad(); }
        STZ ZP.LastError
        File.Delete();
        if (C) { LDA #99 bad(); }
        LDA ZP.LastError
        CMP #0x10
        if (NZ) { LDA #79 bad(); }
        STZ ZP.LastError
        bigFile();
        // bad names
        STZ ZP.LastError
        LDA #(msgBad % 256) LDY #(msgBad / 256) setName();     // " BAD " has spaces
        LDA # FileType.Any
        File.Exists();
        if (C) { LDA #93 bad(); }
        LDA ZP.LastError
        CMP #0x13
        if (NZ) { LDA #94 bad(); }
        STZ ZP.LastError
        LDA #'F' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // a file past 32 KB (40000 bytes) saves and FileSize reports it
    bigFile()
    {
        LDA #(nameBig % 256) LDY #(nameBig / 256) setName();
        File.StartSave();
        STZ File.SectorSourceL
        LDA #0x10
        STA File.SectorSourceH
        LDA #(40000 % 256)
        STA File.TransferLengthL
        LDA #(40000 / 256)
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { LDA #86 bad(); }
        LDA #0
        File.EndSave();
        if (NC) { LDA #92 bad(); }
        LDA #(nameBig % 256) LDY #(nameBig / 256) setName();
        LDA # FileType.Any
        File.Size();
        if (NC) { LDA #87 bad(); }
        LDA ZP.TOP0
        CMP #(40000 % 256)
        if (NZ) { LDA #88 bad(); }
        LDA ZP.TOP1
        CMP #(40000 / 256)
        if (NZ) { LDA #88 bad(); }
        LDA ZP.TOP2
        ORA ZP.TOP3
        if (NZ) { LDA #88 bad(); }
    }

    // ---- LOAD (v2) ----
    // SYSTEST LOAD name: prints "size bytes sum" (hex) after FileSize and FileLoad into the heap;
    // also checks that a buffer one byte too small is refused untouched and a missing file fails.
    loadTest()
    {
        STZ errors
        LDA #2
        Args.GetArg();
        LDA # FileType.Any
        File.Size();
        if (NC) { LDA #110 bad(); return; }
        LDX # ZP.TOP
        printLong();
        Print.Space();
        LDA ZP.TOP0
        STA sizeL
        STA ZP.ACCL
        LDA ZP.TOP1
        STA sizeH
        STA ZP.ACCH
        Memory.Allocate();
        if (NC) { LDA #111 bad(); return; }
        LDA ZP.IDXL
        STA ptrL
        LDA ZP.IDXH
        STA ptrH
        LDA #0x5A
        STA [ptr]
        // one byte too small: OutOfMemory, nothing loaded
        SEC
        LDA sizeL
        SBC #1
        STA ZP.ACCL
        LDA sizeH
        SBC #0
        STA ZP.ACCH
        loadArg();
        if (C) { LDA #112 bad(); }
        LDA ZP.LastError
        CMP #0x20
        if (NZ) { LDA #113 bad(); }
        STZ ZP.LastError
        LDA [ptr]
        CMP #0x5A
        if (NZ) { LDA #114 bad(); }
        // the whole file
        LDA sizeL
        STA ZP.ACCL
        LDA sizeH
        STA ZP.ACCH
        loadArg();
        if (NC) { LDA #115 bad(); }
        LDA ZP.ACCH
        Print.Hex();
        LDA ZP.ACCL
        Print.Hex();
        Print.Space();
        // 16-bit sum of the bytes loaded
        STZ countL
        STZ countH
        loop
        {
            LDA sizeL
            ORA sizeH
            if (Z) { break; }
            CLC
            LDA [ptr]
            ADC countL
            STA countL
            if (C) { INC countH }
            INC ptrL
            if (Z) { INC ptrH }
            LDA sizeL
            if (Z) { DEC sizeH }
            DEC sizeL
        }
        LDA countH
        Print.Hex();
        LDA countL
        Print.Hex();
        Print.Space();
        // a missing file
        LDA #(nameMissing % 256) LDY #(nameMissing / 256) setName();
        LDA # FileType.Any
        File.Load();
        if (C) { LDA #116 bad(); }
        LDA ZP.LastError
        CMP #0x10
        if (NZ) { LDA #117 bad(); }
        STZ ZP.LastError
        LDA #'L' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- AT (v2) ----
    // offset (3 bytes) and most bytes (2) for each FileReadAt
    const byte[] atTests = {
        0x00, 0x00, 0x00,  10, 0x00,      // the start
        0xF4, 0x01, 0x00,  30, 0x00,      // 500: across a sector
        0xFF, 0x00, 0x00,   2, 0x00,      // 255: across the half
        0x00, 0x04, 0x00, 0x58, 0x02,     // 1024: 600 bytes, over two sectors
        0x39, 0x30, 0x00, 0x00, 0x00,     // 12345: none
        0x36, 0x9C, 0x00, 100, 0x00,      // 39990: 10 left
        0x40, 0x9C, 0x00,   5, 0x00,      // 40000: the end
        0x50, 0xC3, 0x00,   5, 0x00,      // 50000: past it
        0x00, 0x00, 0x01,   5, 0x00,      // 65536: far past it
    };

    // SYSTEST AT name: each FileReadAt into a 1 KB buffer, then a missing file
    atTest()
    {
        STZ errors
        LDA #0x00
        STA ZP.ACCL
        LDA #0x04
        STA ZP.ACCH
        Memory.Allocate();
        if (NC) { LDA #120 bad(); return; }
        LDA ZP.IDXL
        STA ptrL
        LDA ZP.IDXH
        STA ptrH
        STZ index
        loop
        {
            LDX index
            CPX #45
            if (Z) { break; }
            LDA atTests, X
            STA ZP.TOP0
            LDA atTests+1, X
            STA ZP.TOP1
            LDA atTests+2, X
            STA ZP.TOP2
            STZ ZP.TOP3
            LDA atTests+3, X
            STA ZP.ACCL
            LDA atTests+4, X
            STA ZP.ACCH
            LDA ptrL
            STA ZP.IDXL
            LDA ptrH
            STA ZP.IDXH
            LDA #2
            Args.GetArg();
            LDA # FileType.Any
            File.ReadAt();
            if (NC) { LDA #121 bad(); return; }
            LDA ZP.ACCH
            Print.Hex();
            LDA ZP.ACCL
            Print.Hex();
            Print.Space();
            LDA ZP.ACCL           // 16-bit sum of the bytes read
            STA countL
            LDA ZP.ACCH
            STA countH
            LDA ptrL
            STA ZP.IDXL
            LDA ptrH
            STA ZP.IDXH
            STZ randL
            STZ randH
            loop
            {
                LDA countL
                ORA countH
                if (Z) { break; }
                CLC
                LDA [ZP.IDX]
                ADC randL
                STA randL
                if (C) { INC randH }
                INC ZP.IDXL
                if (Z) { INC ZP.IDXH }
                LDA countL
                if (Z) { DEC countH }
                DEC countL
            }
            LDA randH
            Print.Hex();
            LDA randL
            Print.Hex();
            Print.Space();
            CLC
            LDA index
            ADC #5
            STA index
        }
        // a missing file
        LDA #(nameMissing % 256) LDY #(nameMissing / 256) setName();
        STZ ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        LDA #1
        STA ZP.ACCL
        STZ ZP.ACCH
        LDA # FileType.Any
        File.ReadAt();
        if (C) { LDA #122 bad(); }
        LDA ZP.LastError
        CMP #0x10
        if (NZ) { LDA #123 bad(); }
        STZ ZP.LastError
        LDA #'A' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- AC (v2): FileReadAt keeps the last file it found ----
    const string acOne   = "AC1";
    const string acTwo   = "AC2";
    const string acThree = "AC3";
    const string acDir   = "ACD";
    const string acUp    = "..";
    const byte[] acByte  = { 0 };

    // saves the file named at A/Y as the one byte X. Out: C as EndSave's
    acSave()
    {
        setName();
        STX acByte
        File.StartSave();
        if (NC) { return; }
        LDA #(acByte % 256)
        STA File.SectorSourceL
        LDA #(acByte / 256)
        STA File.SectorSourceH
        LDA #1
        STA File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        if (NC) { return; }
        LDA # File.Flags.Data
        File.EndSave();
    }

    // FileReadAt of the file named at A/Y: prints its first byte, or '-' if it is not there
    acRead()
    {
        setName();
        STZ ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        LDA #(acByte % 256)
        STA ZP.IDXL
        LDA #(acByte / 256)
        STA ZP.IDXH
        LDA #1
        STA ZP.ACCL
        STZ ZP.ACCH
        LDA # FileType.Any
        File.ReadAt();
        STZ ZP.LastError
        if (C)
        {
            LDA ZP.ACCL
            if (NZ)
            {
                LDA acByte
                Print.Char();
                return;
            }
        }
        LDA #'-'
        Print.Char();
    }

    // SYSTEST AC: each read after a change gives the file as it is now
    atCache()
    {
        LDA #(acOne % 256) LDY #(acOne / 256) LDX #'a' acSave();
        LDA #(acOne % 256) LDY #(acOne / 256) acRead();            // a
        LDA #(acOne % 256) LDY #(acOne / 256) acRead();            // a (kept)
        LDA #(acOne % 256) LDY #(acOne / 256) LDX #'b' acSave();
        LDA #(acOne % 256) LDY #(acOne / 256) acRead();            // b: saved again
        LDA #(acTwo % 256) LDY #(acTwo / 256) LDX #'x' acSave();
        LDA #(acOne % 256) LDY #(acOne / 256) acRead();            // b: after another file's save
        LDA #(acOne % 256) STA ZP.STRL LDA #(acOne / 256) STA ZP.STRH
        LDA #(acThree % 256) STA ZP.IDXL LDA #(acThree / 256) STA ZP.IDXH
        File.Rename();
        LDA #(acOne % 256) LDY #(acOne / 256) acRead();            // -: renamed
        LDA #(acThree % 256) LDY #(acThree / 256) acRead();        // b
        LDA #(acThree % 256) LDY #(acThree / 256) setName(); File.Delete();
        LDA #(acThree % 256) LDY #(acThree / 256) acRead();        // -: deleted
        LDA #(acDir % 256) LDY #(acDir / 256) setName(); File.StartSave();
        LDA # File.Flags.Folder File.EndSave();
        LDA #(acTwo % 256) LDY #(acTwo / 256) acRead();            // x
        LDA #(acDir % 256) LDY #(acDir / 256) setName(); File.DirChange();
        LDA #(acTwo % 256) LDY #(acTwo / 256) LDX #'y' acSave();
        LDA #(acUp % 256) LDY #(acUp / 256) setName(); File.DirChange();
        LDA #(acTwo % 256) LDY #(acTwo / 256) acRead();            // x: the root's
        LDA #(acDir % 256) LDY #(acDir / 256) setName(); File.DirChange();
        LDA #(acTwo % 256) LDY #(acTwo / 256) acRead();            // y: the folder's
        File.Format();
        LDA #(acTwo % 256) LDY #(acTwo / 256) acRead();            // -: formatted
        Print.NewLine();
    }

    // FileLoad of argument 2 to ptr, at most ACC bytes
    loadArg()
    {
        LDA #2
        Args.GetArg();
        LDA ptrL
        STA ZP.IDXL
        LDA ptrH
        STA ZP.IDXH
        LDA # FileType.Any
        File.Load();
    }

    // saves MIX.DAT (2 * 600 bytes) with FileExists and FileEntry called half way
    crossSave()
    {
        LDA #(nameMix % 256) LDY #(nameMix / 256) setName();
        File.StartSave();
        mixChunk();
        LDA #(nameA % 256) LDY #(nameA / 256) setName();
        LDA # FileType.Any
        File.Exists();              // A.TXT, which the tests write
        if (NC) { LDA #131 bad(); }
        LDA #(nameMissing % 256) LDY #(nameMissing / 256) setName();
        LDA # FileType.Any
        File.Exists();
        LDA #(nameEmptyPath % 256) LDY #(nameEmptyPath / 256) setName();
        STZ ZP.ACCL
        STZ ZP.ACCH
        File.Entry();               // the current folder's first entry (v3: an invalid call)
        STZ ZP.LastError
        mixChunk();
        LDA #0
        File.EndSave();
        PHP
        LDA #'X' Print.Char();
        PLP
        printC();
        Print.NewLine();
    }
    mixChunk()
    {
        STZ File.SectorSourceL
        LDA #0x10
        STA File.SectorSourceH
        LDA #(600 % 256)
        STA File.TransferLengthL
        LDA #(600 / 256)
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { LDA #132 bad(); }
    }

    // FILL name n : saves n * 256 bytes (from 0x1000) as name
    fill()
    {
        LDA #3
        Args.GetArg();
        if (NC) { return; }
        LDY #0
        STZ countL
        loop                        // decimal, up to 255
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            SEC
            SBC #'0'
            STA temp
            LDA countL
            ASL A
            ASL A
            CLC
            ADC countL
            ASL A
            CLC
            ADC temp
            STA countL
            INY
        }
        LDA #2
        Args.GetArg();
        File.StartSave();
        if (NC) { LDA #95 bad(); return; }
        loop
        {
            LDA countL
            if (Z) { break; }
            STZ File.SectorSourceL
            LDA #0x10
            STA File.SectorSourceH
            STZ File.TransferLengthL
            LDA #1
            STA File.TransferLengthH
            File.AppendStream();
            if (NC) { LDA #96 bad(); break; }
            DEC countL
        }
        LDA #0
        File.EndSave();
        PHP                         // Print.Char does not keep C
        LDA #'W' Print.Char();
        PLP
        printC();
        Print.NewLine();
    }

    // ---- BREAK / KEYS ----
    breakTest()
    {
        LDA #'?'
        Print.Char();
        loop
        {
            Serial.IsBreak();
            if (C) { break; }
        }
        LDA #'!'
        Print.Char();
        Serial.IsBreak();           // cleared by the first test
        printC();
        Print.NewLine();
    }

    keys()
    {
        loop
        {
            Serial.WaitForChar();
            PHA
            Print.Hex();
            Print.Space();
            PLA
            CMP #'Q'
            if (Z) { break; }
        }
        Print.NewLine();
    }

    // ---- INVALID ----
    invalid()
    {
        STZ errors
        STZ ZP.LastError
        LDX #0x88                   // the first ID after every board's calls (v2: FileReadAt is 0x86)
        callX();
        if (C) { LDA #100 bad(); }
        LDA ZP.LastError
        CMP #0x01
        if (NZ) { LDA #101 bad(); }
        STZ ZP.LastError
        LDX #0xFF
        callX();
        if (C) { LDA #102 bad(); }
        STZ ZP.LastError
        LDA #'I' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- UNUSED ----
    // the Long IDs the v2 BIOS no longer has (0x34-0x4A but LongPrint, 0x3E) are invalid
    unused()
    {
        STZ errors
        LDA #0x34
        STA index
        loop
        {
            STZ ZP.LastError
            LDX index
            callX();
            if (C) { LDA index bad(); }
            LDA ZP.LastError
            CMP #0x01
            if (NZ) { LDA index bad(); }
            INC index
            INC index
            LDA index
            CMP #0x3E
            if (Z) { INC index INC index }
            CMP #0x4C
            if (Z) { break; }
        }
        STZ ZP.LastError
        LDA #'U' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // loads the pair at 0x0400 into NEXT and TOP
    // NEXT = table[0..3], TOP = table[4..7]
    loadTable()
    {
        LDX #3
        loop
        {
            LDA table, X
            STA ZP.NEXT0, X
            LDA table + 4, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }

    floatTest()
    {
        Args.Count();
        CMP #3
        if (C) { fillHeap(); }
        LDA #(nameFloats % 256) LDY #(nameFloats / 256) openData();
        if (NC) { return; }
        loop
        {
            LDA #8
            readRecord();
            if (NZ) { break; }
            loadTable(); fadd(); LDX # ZP.NEXT printLong(); Print.Space();
            loadTable(); fsub(); LDX # ZP.NEXT printLong(); Print.Space();
            loadTable(); fmul(); LDX # ZP.NEXT printLong(); Print.Space();
            loadTable(); fdiv(); LDX # ZP.NEXT printLong(); Print.Space();
            loadTable(); STZ ZP.LastError ftolong();
            if (C) { LDX # ZP.NEXT printLong(); }
            else
            {
                LDY #8
                loop { LDA #'-' Print.Char(); DEY if (Z) { break; } }
            }
            STZ ZP.LastError
            Print.Space();
            loadTable(); flt(); printC();
            loadTable(); feq(); printC();
            loadTable(); Float.NE(); printC();
            loadTable(); Float.GE(); printC();
            loadTable(); Float.LE(); printC();
            loadTable(); Float.GT(); printC();
            Float.LT(); printC();                   // GT left NEXT and TOP as they were
            Print.Space();
            loadTable(); PHY LDX # Float.ToTop FloatAdd.AddTo(); PLY LDX # ZP.TOP printLong(); Print.Space();
            loadTable(); PHY LDX # Float.ToTop FloatAdd.SubTo(); PLY LDX # ZP.TOP printLong(); Print.Space();
            loadTable(); PHY LDX # Float.ToTop FloatMul.MulTo(); PLY LDX # ZP.TOP printLong();
            Print.NewLine();
        }
        closeData();
    }

    // allocates 256 bytes at a time until the heap has no room
    fillHeap()
    {
        loop
        {
            STZ ZP.ACCL
            LDA #1
            STA ZP.ACCH
            Memory.Allocate();
            if (NC) { break; }
        }
    }

    // FROMLONG: Float.FromLong of each long in FROMLONG.DAT, as hex, then "S" if TOP changed
    fromLong()
    {
        LDA #(nameFromLong % 256) LDY #(nameFromLong / 256) openData();
        if (NC) { return; }
        loop
        {
            LDA #4
            readRecord();
            if (NZ) { break; }
            loadTable();
            PHY Float.FromLong(); PLY
            if (NC) { LDA #'C' Print.Char(); }
            LDX # ZP.NEXT printLong();
            LDX #3
            loop
            {
                LDA ZP.TOP0, X
                CMP table + 4, X
                if (NZ) { LDA #'S' Print.Char(); break; }
                DEX
                if (MI) { break; }
            }
            Print.NewLine();
        }
        closeData();
    }

    // FPRINT: Float.Print of each float (with its digit count) in FPRINT.DAT, a line each,
    // then "S" if TOP or NEXT changed
    floatPrint()
    {
        LDA #(nameFPrint % 256) LDY #(nameFPrint / 256) openData();
        if (NC) { return; }
        loop
        {
            LDA #5
            readRecord();
            if (NZ) { break; }
            LDX #3
            loop
            {
                LDA table, X
                STA ZP.TOP0, X
                EOR #0xFF
                STA ZP.NEXT0, X
                DEX
                if (MI) { break; }
            }
            LDA table + 4
            PHY Float.Print(); PLY
            LDX #3
            loop
            {
                LDA ZP.TOP0, X
                CMP table, X
                if (NZ) { LDA #'S' Print.Char(); break; }
                LDA ZP.NEXT0, X
                EOR #0xFF
                CMP table, X
                if (NZ) { LDA #'S' Print.Char(); break; }
                DEX
                if (MI) { break; }
            }
            Print.NewLine();
        }
        closeData();
    }

    // ---- REGS ----
    // every call with Y = 0xA5 must return Y = 0xA5
    regs()
    {
        STZ errors
        LDY #0xA5  Print.Space();          CPY #0xA5 if (NZ) { LDA #110 bad(); }
        LDA #'w'
        LDY #0xA5  Serial.WriteChar();     CPY #0xA5 if (NZ) { LDA #109 bad(); }
        LDY #0xA5  Print.NewLine();        CPY #0xA5 if (NZ) { LDA #108 bad(); }
        LDY #0xA5  LDA #'x' Print.Char();  CPY #0xA5 if (NZ) { LDA #111 bad(); }
        LDY #0xA5  LDA #0x12 Print.Hex();  CPY #0xA5 if (NZ) { LDA #112 bad(); }
        LDA #(msgOk % 256) STA ZP.STRL LDA #(msgOk / 256) STA ZP.STRH
        LDY #0xA5  Print.String();         CPY #0xA5 if (NZ) { LDA #113 bad(); }
        LDY #0xA5  Long.Print();           CPY #0xA5 if (NZ) { LDA #114 bad(); }
        LDY #0xA5  Long.Mul();             CPY #0xA5 if (NZ) { LDA #115 bad(); }
        LDY #0xA5  Long.Div();             CPY #0xA5 if (NZ) { LDA #116 bad(); }
        LDY #0xA5  Long.LT();              CPY #0xA5 if (NZ) { LDA #117 bad(); }
        LDY #0xA5  Time.Millis();          CPY #0xA5 if (NZ) { LDA #118 bad(); }
        LDY #0xA5  Time.Seconds();         CPY #0xA5 if (NZ) { LDA #119 bad(); }
        LDY #0xA5  Memory.Available();     CPY #0xA5 if (NZ) { LDA #120 bad(); }
        LDY #0xA5  Memory.Maximum();       CPY #0xA5 if (NZ) { LDA #121 bad(); }
        LDY #0xA5  Memory.Allocate();      CPY #0xA5 if (NZ) { LDA #122 bad(); }
        LDY #0xA5  Memory.Free();          CPY #0xA5 if (NZ) { LDA #123 bad(); }
        LDY #0xA5  Serial.IsAvailable();   CPY #0xA5 if (NZ) { LDA #124 bad(); }
        LDY #0xA5  Args.Count();           CPY #0xA5 if (NZ) { LDA #125 bad(); }
        LDA #1
        LDY #0xA5  Args.GetArg();          CPY #0xA5 if (NZ) { LDA #126 bad(); }
        LDY #0xA5  File.Free();            CPY #0xA5 if (NZ) { LDA #127 bad(); }
        LDA #3
        LDY #0xA5  Print.Spaces();         CPY #0xA5 if (NZ) { LDA #128 bad(); }
        LDA #'R' Print.Char();
        LDA errors
        if (Z) { ok(); }
    }

    // ---- ARGS ----
    showArgs()
    {
        Args.Count();
        STA index
        Print.Hex();
        STZ temp
        loop
        {
            LDA temp
            CMP index
            if (Z) { break; }
            Args.GetArg();
            LDA #' '
            Print.Char();
            LDA #'['
            Print.Char();
            Print.String();
            LDA #']'
            Print.Char();
            INC temp
        }
        LDA index
        Args.GetArg();              // one past the end: C clear
        printC();
        Print.NewLine();
    }

    // ---- folders (v2) ----
    dirChange() { LDX # SysCall.DirChange JMP [ZP.BIOSDISPATCH] }
    dirName()   { LDX # SysCall.DirName   JMP [ZP.BIOSDISPATCH] }
    fileRename(){ LDX # SysCall.FileRename JMP [ZP.BIOSDISPATCH] }
    fileEntry() { LDX # SysCall.FileEntry JMP [ZP.BIOSDISPATCH] }

    // A = argument index. Out: A = its decimal value (0-255), or 64 if there is none.
    decimalArg()
    {
        Args.GetArg();
        if (NC) { LDA #64 return; }
        LDY #0
        STZ countL
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            SEC
            SBC #'0'
            STA temp
            LDA countL
            ASL A
            ASL A
            CLC
            ADC countL
            ASL A
            CLC
            ADC temp
            STA countL
            INY
        }
        LDA countL
    }

    folders()
    {
        LDA #1
        Args.GetArg();
        LDY #1
        LDA [ZP.STR], Y
        PHA
        LDA #2
        Args.GetArg();              // STR = the path (C clear: none)
        PLA
        switch (A)
        {
            case 'M':
            {
                File.StartSave();
                if (C)
                {
                    LDA #0x40       // a folder
                    File.EndSave();
                }
            }
            case 'C':
            {
                dirChange();
            }
            case 'P':
            {
                LDA #2
                decimalArg();
                PHA
                LDA #(fileBuffer % 256)
                STA ZP.IDXL
                LDA #(fileBuffer / 256)
                STA ZP.IDXH
                PLA
                dirName();
                PHP
                LDA #(fileBuffer % 256)
                STA ZP.STRL
                LDA #(fileBuffer / 256)
                STA ZP.STRH
                Print.String();
                Print.Space();
                PLP
            }
            case 'R':
            {
                LDA ZP.STRL
                PHA
                LDA ZP.STRH
                PHA
                LDA #3
                Args.GetArg();
                LDA ZP.STRL
                STA ZP.IDXL
                LDA ZP.STRH
                STA ZP.IDXH
                PLA
                STA ZP.STRH
                PLA
                STA ZP.STRL
                fileRename();
            }
            case 'L':
            {
                if (NC)             // no path: the current folder ("")
                {
                    LDA #(nameEmptyPath % 256)
                    STA ZP.STRL
                    LDA #(nameEmptyPath / 256)
                    STA ZP.STRH
                }
                LDA ZP.STRL
                STA ptrL            // the path, for each call
                LDA ZP.STRH
                STA ptrH
                STZ countL          // the entry to start at
                STZ countH
                loop
                {
                    LDA ptrL
                    STA ZP.STRL
                    LDA ptrH
                    STA ZP.STRH
                    LDA countL
                    STA ZP.ACCL
                    LDA countH
                    STA ZP.ACCH
                    fileEntry();
                    if (NC) { break; }
                    STA index       // the flags
                    LDA ZP.ACCL
                    STA countL
                    LDA ZP.ACCH
                    STA countH
                    Print.Hex();
                    LDA countL
                    Print.Hex();
                    Print.Space();
                    Print.String();
                    Print.Space();
                    Long.Print();
                    Print.Space();
                    LDA index
                    Print.Hex();
                    Print.NewLine();
                    INC countL
                    if (Z) { INC countH }
                }
                LDA ZP.LastError
                CMP #1              // C set if an error stopped it
                if (C) { CLC } else { SEC }
            }
        }
        printC();
        Print.NewLine();
    }

    Hopper()
    {
        Args.Count();
        CMP #2
        if (NC)
        {
            showArgs();
            return;
        }
        LDA #1
        Args.GetArg();
        LDY #0
        LDA [ZP.STR], Y
        switch (A)
        {
            case 'M': { INY LDA [ZP.STR], Y CMP #'O' if (Z) { mono(); } else { math(); } }
            case 'P': { printTest(); }
            case 'H': { heap(); }
            case 'E': { File.Format(); printC(); Print.NewLine(); }
            case 'X': { crossSave(); }
            case 'T': { time(); }
            case 'G': { gpio(); }
            case 'C': { cfile(); }
            case 'S': { stream(); }
            case 'B': { breakTest(); }
            case 'K': { keys(); }
            case 'I': { invalid(); }
            case 'L': { loadTest(); }
            case 'A': { INY LDA [ZP.STR], Y CMP #'C' if (Z) { atCache(); } else { atTest(); } }
            case 'R': { regs(); }
            case 'F':
            {
                INY
                LDA [ZP.STR], Y
                switch (A)
                {
                    case 'I': { fill(); }
                    case 'R': { fromLong(); }
                    case 'P': { floatPrint(); }
                    default:  { floatTest(); }
                }
            }
            case 'N': { numbers(); }
            case 'U': { unused(); }
            case 'D': { folders(); }
            default:  { showArgs(); }
        }
    }
}

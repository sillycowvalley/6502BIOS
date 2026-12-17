unit Services
{
    // SYS n: the services (Applets/Hopper/VM/Docs/HVM.md). Each takes its arguments from the value stack
    // and leaves its results there. Called with Y free (the handler keeps it in PCY); X comes in
    // through SPX and goes back as the stack's pointer.

    const byte servicesSlots = 0x75;          // 0x75..0x7F
    const byte digits        = servicesSlots+0; // the magnitude being written (4 bytes)
    const byte digits0       = servicesSlots+0;
    const byte digits1       = servicesSlots+1;
    const byte digits2       = servicesSlots+2;
    const byte digits3       = servicesSlots+3;
    const byte negative      = servicesSlots+4;
    const byte count         = servicesSlots+5;

    const byte FileState     = servicesSlots+6; // the open file: 0 none, 1 reading, 2 writing (cleared at start)

#ifdef FLOAT
    const byte serviceCount  = 41;
#else
    const byte serviceCount  = 40;
#endif

    const uint[] serviceTable = {
        writeChar, writeString, writeLn, writeInt, writeUInt, writeLong,
        intToString, uintToString, longToString,
        readChar, isAvailable, isBreak,
        millis, seconds, delay,
        pinMode, pinRead, pinWrite,
        argCount, argGet, die, chain, memAvailable,
        fileExists, fileDelete, fileSize, fileRename, fileOpen, fileCreate,
        fileRead, fileReadLine, fileAppendByte, fileAppendString, fileFlush, fileIsValid,
        dirExists, dirCreate, dirCount, dirName, currentDirectory
#ifdef FLOAT
        , floatToString
#endif
    };

    const string modeRead  = "r";
    const string modeWrite = "w";

    // A = the service's number
    Dispatch()
    {
        CMP # serviceCount
        if (C)
        {
            LDA # 0x0A
            Runtime.Fault();
        }
        STX Runtime.SPX
        ASL A
        TAX
        JMP [serviceTable, X]
    }

    // push A as a word
    pushA()
    {
        DEX
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
    }

    // push C as a bool
    pushC()
    {
        LDA #0
        ROL A
        pushA();
    }

    // push TOP as a long (high word first)
    pushTop()
    {
        DEX
        LDA ZP.TOP2
        STA Runtime.VSLO, X
        LDA ZP.TOP3
        STA Runtime.VSHI, X
        DEX
        LDA ZP.TOP0
        STA Runtime.VSLO, X
        LDA ZP.TOP1
        STA Runtime.VSHI, X
    }

    // TOP = the top value as a long: A = 0 unsigned, else signed; dropped
    popToTop()
    {
        PHA
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        INX
        LDA #0
        STA ZP.TOP2
        STA ZP.TOP3
        PLA
        if (Z) { return; }
        BIT ZP.TOP1
        if (MI)
        {
            LDA #0xFF
            STA ZP.TOP2
            STA ZP.TOP3
        }
    }

    // TOP = the top long; dropped
    popLong()
    {
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        LDA Runtime.VSLO1, X
        STA ZP.TOP2
        LDA Runtime.VSHI1, X
        STA ZP.TOP3
        INX
        INX
    }

    writeChar()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        PHX
        Print.Char();
        PLX
    }

    writeString()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        INX
        PHX
        LDY # Objects.offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        CLC
        LDA Runtime.O0L
        ADC # Objects.offsetChars
        STA ZP.STRL
        LDA Runtime.O0H
        ADC #0
        STA ZP.STRH
        LDA Runtime.LENH
        if (Z)
        {
            Print.String();      // up to 255 characters, to the 0 after them
        }
        else
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                Print.Char();
                INY
                if (Z) { INC ZP.STRH }
            }
        }
        PLX
        Objects.Release();
    }

    writeLn()
    {
        LDX Runtime.SPX
        PHX
        Print.NewLine();
        PLX
    }

    writeInt()
    {
        LDX Runtime.SPX
        LDA #1
        popToTop();
        PHX
        Long.Print();
        PLX
    }

    writeUInt()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        PHX
        Long.Print();
        PLX
    }

    writeLong()
    {
        LDX Runtime.SPX
        popLong();
        PHX
        Long.Print();
        PLX
    }

    intToString()
    {
        LDX Runtime.SPX
        LDA #1
        popToTop();
        toString();
    }

    uintToString()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        toString();
    }

    longToString()
    {
        LDX Runtime.SPX
        popLong();
        toString();
    }

    // digits = |digits| / 10, A = the remainder
    divideByTen()
    {
        LDY #3
        LDA #0
        loop
        {
            PHY
            LDY #8
            loop
            {
                ASL digits0
                ROL digits1
                ROL digits2
                ROL digits3
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC digits0
                }
                DEY
                if (Z) { break; }
            }
            PLY
            DEY
            if (MI) { break; }
        }
    }

    // TOP's decimal text as a new string, pushed
    toString()
    {
        STZ negative
        LDA ZP.TOP0
        STA digits0
        LDA ZP.TOP1
        STA digits1
        LDA ZP.TOP2
        STA digits2
        LDA ZP.TOP3
        STA digits3
        if (MI)
        {
            INC negative
            SEC
            LDA #0
            SBC digits0
            STA digits0
            LDA #0
            SBC digits1
            STA digits1
            LDA #0
            SBC digits2
            STA digits2
            LDA #0
            SBC digits3
            STA digits3
        }
        // the digits on the 6502 stack, last first
        STZ count
        loop
        {
            divideByTen();
            CLC
            ADC #'0'
            PHA
            INC count
            LDA digits0
            ORA digits1
            ORA digits2
            ORA digits3
            if (Z) { break; }
        }
        LDA negative
        if (NZ)
        {
            LDA #'-'
            PHA
            INC count
        }
        LDA count
        STA Runtime.LENL
        STZ Runtime.LENH
        Objects.newString();
        Objects.charsOfNew();
        LDY #0
        loop
        {
            PLA
            STA [Runtime.O2], Y
            INY
            CPY count
            if (Z) { break; }
        }
        pushO1();
    }

    pushO1()
    {
        DEX
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
    }

    // ReadChar, IsAvailable, IsBreak: X from SPX, as every service has it (Dispatch leaves X the
    // service's number)
    readChar()
    {
        LDX Runtime.SPX
        PHX
#ifdef DEBUGGER
        Stub.ReadKey();                  // hvmd: the keys come from the debugger
#else
        Serial.WaitForChar();
#endif
        PLX
        pushA();
    }

    isAvailable()
    {
        LDX Runtime.SPX
        PHX
#ifdef DEBUGGER
        Stub.HasKey();
#else
        Serial.IsAvailable();
#endif
        PLX
        pushC();
    }

    isBreak()
    {
        LDX Runtime.SPX
        PHX
        Serial.IsBreak();
        PLX
        pushC();
    }

    millis()
    {
        LDX Runtime.SPX
        PHX
        Time.Millis();
        PLX
        pushTop();
    }

    seconds()
    {
        LDX Runtime.SPX
        PHX
        Time.Seconds();
        PLX
        pushTop();
    }

    delay()
    {
        LDX Runtime.SPX
        LDA #0
        popToTop();
        PHX
        Time.Delay();
        PLX
    }

    // the mode on top, the pin under it
    pinMode()
    {
        LDX Runtime.SPX
        LDY Runtime.VSLO, X
        LDA Runtime.VSLO1, X
        INX
        INX
        PHX
        GPIO.PinMode();
        PLX
    }

    pinRead()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        PHX
        GPIO.PinRead();
        PLX
        pushA();
    }

    // the value on top, the pin under it
    pinWrite()
    {
        LDX Runtime.SPX
        LDY Runtime.VSLO, X
        LDA Runtime.VSLO1, X
        INX
        INX
        PHX
        GPIO.PinWrite();
        PLX
    }

    // the program's arguments: its own name is the first ("hvm name ...")
    argCount()
    {
        LDX Runtime.SPX
        PHX
        Args.Count();
        PLX
        DEC A
        pushA();
    }

    argGet()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        INC A
        PHX
        Args.GetArg();
        PLX
        if (NC)
        {
            STZ ZP.STRL          // out of range: ""
            STZ ZP.STRH
        }
        // its length
        STZ Runtime.LENL
        STZ Runtime.LENH
        LDA ZP.STRH
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                INY
            }
            STY Runtime.LENL
        }
        Objects.newString();
        Objects.charsOfNew();
        LDY #0
        loop
        {
            CPY Runtime.LENL
            if (Z) { break; }
            LDA [ZP.STR], Y
            STA [Runtime.O2], Y
            INY
        }
        pushO1();
    }

    die()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        Runtime.Fault();
    }

    chain()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        CLC
        ADC # Objects.offsetChars
        STA ZP.STRL
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        ADC #0
        STA ZP.STRH
        INX
        PHX
        Args.Chain();
        PLX
        if (NC)
        {
            LDA # 0x11
            Runtime.Fault();
        }
        Objects.Release();
    }

    memAvailable()
    {
        LDX Runtime.SPX
        PHX
        Memory.Available();
        PLX
        DEX
        LDA ZP.ACCL
        STA Runtime.VSLO, X
        LDA ZP.ACCH
        STA Runtime.VSHI, X
    }

    // ---- files and folders (one file open at a time; the BIOS's calls, Docs/API.md)

    // STR = the characters of the string at X, O0 = it (let go after); X past it
    pathAt()
    {
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        CLC
        ADC # Objects.offsetChars
        STA ZP.STRL
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        ADC #0
        STA ZP.STRH
        INX
    }

    // A BIOS call with X its ID, the value stack's X kept; C as it returns. A refusal is the
    // service's answer, not the program's exit status: LastError is cleared
    call()
    {
        STX Runtime.T0
        LDX Runtime.SPX
        PHX
        LDX Runtime.T0
        Runtime.biosCall();
        PLX
        STX Runtime.SPX
        STZ ZP.LastError
    }

    // The let go of O0, C kept
    releaseKeepC()
    {
        PHP
        Objects.Release();
        PLP
    }

    // NEXT = the FILE* (1)
    fileStar()
    {
        LDA #1
        STA ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }

    fileExists()
    {
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDA # File.FileType.Any
        LDX # SysCall.FileExists
        call();
        releaseKeepC();
        LDX Runtime.SPX
        pushC();
    }

    fileDelete()
    {
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDX # SysCall.FileDelete
        call();
        Objects.Release();
        LDX Runtime.SPX
    }

    fileSize()
    {
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDA # File.FileType.Any
        LDX # SysCall.FileSize
        call();
        if (NC)
        {
            STZ ZP.TOP0
            STZ ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
        }
        Objects.Release();
        LDX Runtime.SPX
        pushTop();
    }

    fileRename()
    {
        // the path, then the new path on top
        LDX Runtime.SPX
        pathAt();
        LDA ZP.STRL
        STA ZP.IDXL
        LDA ZP.STRH
        STA ZP.IDXH
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        pathAt();
        STX Runtime.SPX
        LDX # SysCall.FileRename
        call();
        releaseKeepC();
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        releaseKeepC();
        LDX Runtime.SPX
        pushC();
    }

    // A = 1 read, 2 write: the path on top opened; the file's value (A, or 0) pushed
    open()
    {
        STA Runtime.T1
        LDA FileState
        if (NZ)
        {
            LDA # 0x11               // a second open file
            Runtime.Fault();
        }
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDA Runtime.T1
        CMP #1
        if (Z)
        {
            LDA #(modeRead % 256)
            STA ZP.NEXT0
            LDA #(modeRead / 256)
            STA ZP.NEXT1
        }
        else
        {
            LDA #(modeWrite % 256)
            STA ZP.NEXT0
            LDA #(modeWrite / 256)
            STA ZP.NEXT1
        }
        LDA Runtime.T1
        PHA
        LDX # SysCall.FOpen
        call();
        Objects.Release();
        PLA
        LDX ZP.TOP0
        if (Z) { LDA #0 }
        STA FileState
        LDX Runtime.SPX
        pushA();
    }

    fileOpen()
    {
        LDA #1
        open();
    }

    fileCreate()
    {
        LDA #2
        open();
    }

    // The file's value on top, dropped: Z if it is the open file, in the state A. The open file
    // used for the other kind of operation is closed (the handle invalid from then on)
    isOpen()
    {
        STA Runtime.T1
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        STX Runtime.SPX
        CMP FileState
        if (NZ) { return; }      // not the open file
        CMP #0
        if (Z)                   // a handle that holds none
        {
            LDA #1
            return;
        }
        CMP Runtime.T1
        if (Z) { return; }
        Close();
        LDA #1
    }

    // The open file closed: no file is open
    Close()
    {
        fileStar();
        LDX # SysCall.FClose
        call();
        STZ FileState
    }

    fileRead()
    {
        LDA #1
        isOpen();
        if (NZ)
        {
            LDX Runtime.SPX
            LDA #0
            pushA();
            return;
        }
        fileStar();
        LDX # SysCall.FGetC
        call();
        LDA ZP.TOP1
        if (MI)
        {
            Close();                 // the end: the file is no longer valid
            LDA #0
        }
        else
        {
            LDA ZP.TOP0
        }
        LDX Runtime.SPX
        pushA();
    }

    fileReadLine()
    {
        // a new string with room for 255 characters, its length set when the line ends
        LDA #255
        STA Runtime.LENL
        STZ Runtime.LENH
        Objects.newString();
        Objects.charsOfNew();
        STZ Runtime.T2                    // the characters read
        LDA #1
        isOpen();
        if (Z)
        {
            loop
            {
                fileStar();
                LDX # SysCall.FGetC
                call();
                LDA ZP.TOP1
                if (MI)
                {
                    LDA Runtime.T2
                    if (Z) { Close(); }  // nothing left: the file is no longer valid
                    break;
                }
                LDA ZP.TOP0
                CMP #10
                if (Z) { break; }
                CMP #13
                if (NZ)
                {
                    LDY Runtime.T2
                    STA [Runtime.O2], Y
                    INC Runtime.T2
                    LDA Runtime.T2
                    CMP #255
                    if (Z) { break; }
                }
            }
        }
        LDY Runtime.T2
        LDA #0
        STA [Runtime.O2], Y
        LDY # Objects.offsetLength
        LDA Runtime.T2
        STA [Runtime.O1], Y
        INY
        LDA #0
        STA [Runtime.O1], Y
        LDX Runtime.SPX
        pushO1();
    }

    fileAppendByte()
    {
        // the file, then the byte on top
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA ZP.ACCL
        STZ ZP.ACCH
        INX
        STX Runtime.SPX
        LDA #2
        isOpen();
        if (NZ) { return; }
        fileStar();
        LDX # SysCall.FPutC
        call();
    }

    fileAppendString()
    {
        // the file, then the string on top
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        INX
        STX Runtime.SPX
        LDA #2
        isOpen();
        if (Z)
        {
            CLC
            LDA Runtime.O0L
            ADC # Objects.offsetChars
            STA ZP.IDXL
            LDA Runtime.O0H
            ADC #0
            STA ZP.IDXH
            LDY # Objects.offsetLength
            LDA [Runtime.O0], Y
            STA ZP.ACCL
            INY
            LDA [Runtime.O0], Y
            STA ZP.ACCH
            LDA #1
            STA ZP.IDYL
            STZ ZP.IDYH
            fileStar();
            LDX # SysCall.FWrite
            call();
        }
        Objects.Release();
        LDX Runtime.SPX
    }

    fileFlush()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        STX Runtime.SPX
        CMP #0
        if (Z) { return; }
        CMP FileState
        if (NZ) { return; }
        Close();
        LDX Runtime.SPX
    }

    fileIsValid()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        INX
        STX Runtime.SPX
        CMP #0
        if (NZ)
        {
            CMP FileState
            if (Z)
            {
                SEC
                pushC();
                return;
            }
        }
        CLC
        pushC();
    }

    dirExists()
    {
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDA # File.FileType.Folder
        LDX # SysCall.FileExists
        call();
        releaseKeepC();
        LDX Runtime.SPX
        pushC();
    }

    dirCreate()
    {
        LDX Runtime.SPX
        pathAt();
        STX Runtime.SPX
        LDX # SysCall.FileStartSave
        call();
        if (C)
        {
            LDA # File.Flags.Folder
            LDX # SysCall.FileEndSave
            call();
        }
        Objects.Release();
        LDX Runtime.SPX
    }

    // The path (second) and a bool (top, popped): T4/T5 = the path's characters, T3 = 0x40 for
    // folders, 0 for files; O0 = the path (let go after)
    entries()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        if (NZ) { LDA # File.Flags.Folder }
        STA Runtime.T3
        INX
        pathAt();
        STX Runtime.SPX
        LDA ZP.STRL
        STA Runtime.T4
        LDA ZP.STRH
        STA Runtime.T5
        STZ ZP.ACCL                       // the entry to start at
        STZ ZP.ACCH
    }

    // The next entry of the kind T3 from ACC: C if there is one (its name at STR, ACC its number)
    nextEntry()
    {
        loop
        {
            LDA Runtime.T4
            STA ZP.STRL
            LDA Runtime.T5
            STA ZP.STRH
            LDX # SysCall.FileEntry
            call();
            if (NC) { return; }
            AND # File.Flags.Folder
            CMP Runtime.T3
            if (Z)
            {
                SEC
                return;
            }
            INC ZP.ACCL                   // not this kind: the next
            if (Z) { INC ZP.ACCH }
        }
    }

    dirCount()
    {
        // the path, a bool (folders) on top: how many
        entries();
        STZ Runtime.LENL
        STZ Runtime.LENH
        loop
        {
            nextEntry();
            if (NC) { break; }
            INC Runtime.LENL
            if (Z) { INC Runtime.LENH }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        Objects.Release();
        LDX Runtime.SPX
        DEX
        LDA Runtime.LENL
        STA Runtime.VSLO, X
        LDA Runtime.LENH
        STA Runtime.VSHI, X
    }

    dirName()
    {
        // the path, a bool (folders), the index on top: that entry's name ("" past the last)
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        STA Runtime.LENL
        LDA Runtime.VSHI, X
        STA Runtime.LENH
        INX
        STX Runtime.SPX
        entries();
        loop
        {
            nextEntry();
            if (NC)
            {
                STZ ZP.STRL               // past the last: ""
                STZ ZP.STRH
                break;
            }
            LDA Runtime.LENL
            ORA Runtime.LENH
            if (Z) { break; }
            LDA Runtime.LENL
            if (Z) { DEC Runtime.LENH }
            DEC Runtime.LENL
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        Objects.Release();
        LDX Runtime.SPX
        STX Runtime.SPX
        stringOfStr();
    }

    // The C string at STR (none when STRH is 0) pushed as a new string
    stringOfStr()
    {
        STZ Runtime.LENL
        STZ Runtime.LENH
        LDA ZP.STRH
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                INY
            }
            STY Runtime.LENL
        }
        Objects.newString();
        Objects.charsOfNew();
        LDY #0
        loop
        {
            CPY Runtime.LENL
            if (Z) { break; }
            LDA [ZP.STR], Y
            STA [Runtime.O2], Y
            INY
        }
        LDX Runtime.SPX
        pushO1();
    }

    currentDirectory()
    {
        // the folder's path, through a block of 80 bytes
        LDA #80
        STA ZP.ACCL
        STZ ZP.ACCH
        Objects.allocate();
        LDA Runtime.O1L
        STA ZP.IDXL
        STA ZP.STRL
        LDA Runtime.O1H
        STA ZP.IDXH
        STA ZP.STRH
        LDA #80
        LDX # SysCall.DirName
        call();
        LDA Runtime.O1L
        PHA
        LDA Runtime.O1H
        PHA
        stringOfStr();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        PHX
        Memory.Free();
        PLX
    }

#ifdef FLOAT
    // ---- the float part (hvmf)

    // The float (two values) and the digits after the point (on top, at most 9): its text, as
    // System/Float.asm's Print writes it, caught on its way to the console
    floatToString()
    {
        LDX Runtime.SPX
        LDA Runtime.VSLO, X
        CMP #10
        if (C) { LDA #9 }
        STA Runtime.T3
        LDA #64                           // room for the longest: 39 digits, a sign, a point, 9
        STA Runtime.LENL
        STZ Runtime.LENH
        Objects.newString();
        Objects.charsOfNew();
        LDX Runtime.SPX
        LDA Runtime.VSLO1, X
        STA ZP.TOP0
        LDA Runtime.VSHI1, X
        STA ZP.TOP1
        LDA Runtime.VSLO2, X
        STA ZP.TOP2
        LDA Runtime.VSHI2, X
        STA ZP.TOP3
        INX
        INX
        INX
        STX Runtime.SPX
        STZ Runtime.T2                    // the characters caught
        LDA ZP.BIOSDISPATCHL              // the BIOS's calls through catch() while it prints
        STA Runtime.T4
        LDA ZP.BIOSDISPATCHH
        STA Runtime.T5
        LDA #(catch % 256)
        STA ZP.BIOSDISPATCHL
        LDA #(catch / 256)
        STA ZP.BIOSDISPATCHH
        LDA Runtime.T3
        Float.Print();
        LDA Runtime.T4
        STA ZP.BIOSDISPATCHL
        LDA Runtime.T5
        STA ZP.BIOSDISPATCHH
        LDY Runtime.T2
        LDA #0
        STA [Runtime.O2], Y
        LDY # Objects.offsetLength
        LDA Runtime.T2
        STA [Runtime.O1], Y
        INY
        LDA #0
        STA [Runtime.O1], Y
        LDX Runtime.SPX
        pushO1();
    }

    // A BIOS call (X its ID) while floatToString prints: PrintChar's A joins the string; any
    // other goes to the BIOS. Keeps A, X and Y
    catch()
    {
        CPX # SysCall.PrintChar
        if (NZ) { JMP [Runtime.T4] }
        PHY
        LDY Runtime.T2
        STA [Runtime.O2], Y
        INC Runtime.T2
        PLY
    }
#endif
}

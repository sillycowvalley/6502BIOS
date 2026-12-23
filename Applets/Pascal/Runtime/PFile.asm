unit PFile
{
    // Text files and the console's input for pas's programs (Applets/Pascal/Docs/Pas.md). The
    // BIOS has one file open at a time, and a program may load overlays from the card while
    // its files are open, so a file is never kept open: Reset loads it whole into the heap, and
    // Rewrite gathers what is written in the heap (the buffer doubles when it is full) until
    // Close saves it. A text variable is 48 bytes:
    //   0 its buffer (2), 2 the bytes in it (2), 4 where reading is (2), 6 the buffer's size (2),
    //   8 its mode (0 closed, 1 read, 2 write, 3 the console's input), 9 its name (39 and a 0)
    // Uses no unit; its zero page is 0x6E-0x6F and CZP's (TOP, NEXT, IDX, IDY, ACC, STR).

    const byte sysMemAllocate = 0x00;
    const byte sysMemFree     = 0x02;
    const byte sysStartSave   = 0x0E;
    const byte sysAppend      = 0x10;
    const byte sysEndSave     = 0x12;
    const byte sysWaitChar    = 0x1C;
    const byte sysPrintString = 0x22;
    const byte sysPrintChar   = 0x24;
    const byte sysFileDelete  = 0x0A;
    const byte sysFileRename  = 0x7C;
    const byte sysFileLoad    = 0x70;
    const byte sysFileSize    = 0x72;

    const byte fp   = 0x6E;               // the file being worked on (2 bytes)
    const byte fpL  = 0x6E;
    const byte fpH  = 0x6F;

    const byte oBuf   = 0;
    const byte oLen   = 2;
    const byte oPos   = 4;
    const byte oCap   = 6;
    const byte oMode  = 8;
    const byte oName  = 9;
    const byte maxName = 38;

    const byte mClosed  = 0;
    const byte mRead    = 1;
    const byte mWrite   = 2;
    const byte mConsole = 3;

    const byte[] out  = { 0, 0 };         // the file Write writes to (0: the console)
    const byte[] work = { 0, 0, 0, 0, 0, 0, 0, 0 };   // Int's digits, a moment's bytes
    const byte[] line = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] console = { 0, 0, 0, 0, 0, 0, 0, 0, mConsole, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0 };   // input: the console's line
    const string noMemory = "out of memory\n";
    const string sTrue    = "TRUE";
    const string sFalse   = "FALSE";
    const string noFile   = "cannot open ";
    const string cannotSave = "cannot write ";

    // ---- naming, opening, closing ----------------------------------------

    // Assign(f, name): TOP = f, A Y = the name: a C string (X = 0) or a string (X = 1: its length first)
    Assign()
    {
        STA ZP.IDXL
        STY ZP.IDXH
        TOPfp();
        LDY #0
        CPX #0
        if (NZ)
        {
            LDA [ZP.IDXL]                   // a string's length
            STA work
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
        }
        else
        {
            LDA #0xFF
            STA work
        }
        loop
        {
            CPY work
            if (Z) { break; }
            CPY #maxName
            if (Z) { break; }
            LDA [ZP.IDXL], Y
            if (Z) { break; }
            PHY
            PHA
            TYA
            CLC
            ADC #oName
            TAY
            PLA
            STA [fp], Y
            PLY
            INY
        }
        TYA
        CLC
        ADC #oName
        TAY
        LDA #0
        STA [fp], Y
    }

    // fp = TOP
    TOPfp()
    {
        LDA ZP.TOP0
        STA fpL
        LDA ZP.TOP1
        STA fpH
    }

    // STR = f's name
    nameSTR()
    {
        CLC
        LDA fpL
        ADC #oName
        STA ZP.STRL
        LDA fpH
        ADC #0
        STA ZP.STRH
    }

    // Reset(f) (TOP): the file loaded whole; a file that is not there: said so, the program stops
    Reset()
    {
        TOPfp();
        closeIt();
        LDY #oName
        LDA [fp], Y
        if (Z)
        {
            // no name: the console
            LDA #mConsole
            LDY #oMode
            STA [fp], Y
            return;
        }
        nameSTR();
        LDA #2                              // DirWalkAction.FindFile
        LDX #sysFileSize
        bios();
        if (NC) { cannot(); return; }
        LDA ZP.TOP0
        STA work
        LDA ZP.TOP1
        STA work+1
        LDA ZP.TOP2
        ORA ZP.TOP3
        if (NZ) { memory(); }
        LDA work
        STA ZP.ACCL
        LDA work+1
        STA ZP.ACCH
        INC ZP.ACCL                         // (at least a byte)
        if (Z) { INC ZP.ACCH }
        LDX #sysMemAllocate
        bios();
        if (NC) { memory(); }
        LDY #oBuf
        LDA ZP.IDXL
        STA [fp], Y
        INY
        LDA ZP.IDXH
        STA [fp], Y
        LDA work
        STA ZP.ACCL
        LDY #oLen
        STA [fp], Y
        LDA work+1
        STA ZP.ACCH
        INY
        STA [fp], Y
        LDA #0
        LDY #oPos
        STA [fp], Y
        INY
        STA [fp], Y
        nameSTR();
        LDA #2
        LDX #sysFileLoad
        bios();
        if (NC) { cannot(); return; }
        LDA #mRead
        LDY #oMode
        STA [fp], Y
    }

    // Rewrite(f) (TOP): an empty buffer of 256 bytes
    Rewrite()
    {
        TOPfp();
        closeIt();
        LDA #0
        STA ZP.ACCL
        LDA #1
        STA ZP.ACCH
        LDX #sysMemAllocate
        bios();
        if (NC) { memory(); }
        LDY #oBuf
        LDA ZP.IDXL
        STA [fp], Y
        INY
        LDA ZP.IDXH
        STA [fp], Y
        LDA #0
        LDY #oLen
        STA [fp], Y
        INY
        STA [fp], Y
        LDY #oCap
        STA [fp], Y
        INY
        LDA #1
        STA [fp], Y
        LDA #mWrite
        LDY #oMode
        STA [fp], Y
    }

    // Erase(f) (TOP): the file with its name deleted
    Erase()
    {
        TOPfp();
        nameSTR();
        LDX #sysFileDelete
        bios();
        if (NC) { cannot(); }
    }

    // Rename(f, name): TOP = f, A Y = the name (X as Assign's): the file gets it, and f too. A
    // string gets a 0 after its last character while the BIOS reads it
    Rename()
    {
        STA work
        STY work+1
        STX work+2
        TOPfp();
        LDA work
        STA ZP.IDXL
        STY ZP.IDXH
        LDY #0
        CPX #0
        if (NZ)
        {
            LDA [ZP.IDXL]
            TAY
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            LDA [ZP.IDXL], Y
            STA work+3
            LDA #0
            STA [ZP.IDXL], Y
        }
        STY work+4
        LDA ZP.IDXL
        STA work+5
        LDA ZP.IDXH
        STA work+6
        nameSTR();
        LDX #sysFileRename
        bios();
        ROL work+7                          // C kept
        LDA work+5
        STA ZP.IDXL
        LDA work+6
        STA ZP.IDXH
        LDX work+2
        if (NZ)
        {
            LDY work+4
            LDA work+3
            STA [ZP.IDXL], Y
        }
        LSR work+7
        if (NC) { cannot(); return; }
        LDA fpL
        STA ZP.TOP0
        LDA fpH
        STA ZP.TOP1
        LDA work
        LDY work+1
        LDX work+2
        Assign();
    }

    // Close(f) (TOP): a file written is saved now; its buffer goes back to the heap
    Close()
    {
        TOPfp();
        closeIt();
    }

    // fp's file closed (saved first if it was written)
    closeIt()
    {
        LDY #oMode
        LDA [fp], Y
        CMP #mWrite
        if (Z)
        {
            nameSTR();
            LDX #sysStartSave
            bios();
            if (NC) { cannotWrite(); }
            LDY #oBuf
            LDA [fp], Y
            STA 0x42                        // SectorSource (FS0-FS1)
            INY
            LDA [fp], Y
            STA 0x43
            LDY #oLen
            LDA [fp], Y
            STA 0x44                      // TransferLength
            INY
            LDA [fp], Y
            STA 0x45
            LDA 0x44
            ORA 0x45
            if (NZ)
            {
                LDX #sysAppend
                bios();
                if (NC) { cannotWrite(); }
            }
            LDA #0x00
            LDX #sysEndSave
            bios();
            if (NC) { cannotWrite(); }
        }
        LDY #oMode
        LDA [fp], Y
        CMP #mRead
        if (C)
        {
            CMP #mConsole
            if (NZ)
            {
                LDY #oBuf
                LDA [fp], Y
                STA ZP.IDXL
                INY
                LDA [fp], Y
                STA ZP.IDXH
                LDX #sysMemFree
                bios();
            }
        }
        LDA #mClosed
        LDY #oMode
        STA [fp], Y
    }

    // {$I+} (IoCheck 1, the default): an I/O error is said, and the program stops (as on Ctrl+C:
    // PRuntime.Break's way out). {$I-} (pas sets IoCheck 0 around the calls): its code is kept
    // for IOResult (1 the file is not there, 2 it cannot be written) and the call returns
    const byte[] IoCheck = { 1 };
    const byte[] ioCode  = { 0 };

    cannot()
    {
        LDA #1
        unchecked();
        if (C) { return; }
        LDA #(noFile % 256)
        LDY #(noFile / 256)
        named();
    }
    cannotWrite()
    {
        LDA #2
        unchecked();
        if (C) { return; }
        LDA #(cannotSave % 256)
        LDY #(cannotSave / 256)
        named();
    }
    // C set (and the code A kept) under {$I-}
    unchecked()
    {
        LDX IoCheck
        if (NZ) { CLC return; }
        STZ ZP.LastError                    // (the program's to see to, not the shell's)
        LDX ioCode
        if (Z) { STA ioCode }               // (the first error since IOResult)
        SEC
    }

    // TOP = the code of the first I/O error since the last IOResult (0: none), which it clears
    IOResult()
    {
        LDA ioCode
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ioCode
    }
    named()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #sysPrintString
        bios();
        nameSTR();
        LDX #sysPrintString
        bios();
        LDA #0x0A
        LDX #sysPrintChar
        bios();
        stop();
    }
    memory()
    {
        LDA #(noMemory % 256)
        STA ZP.STRL
        LDA #(noMemory / 256)
        STA ZP.STRH
        LDX #sysPrintString
        bios();
        stop();
    }
    stop()
    {
        LDX 0x6C                            // PRuntime.BreakSP: out of Hopper()
        TXS
    }

    // ---- writing --------------------------------------------------------

    // Write's file: TOP = f (Write(f, ...)), or the console (ToConsole)
    To()
    {
        LDA ZP.TOP0
        STA out
        LDA ZP.TOP1
        STA out+1
    }
    ToConsole()
    {
        STZ out
        STZ out+1
    }

    // A: one character to Write's file
    Char()
    {
        LDX out+1
        if (Z)
        {
            LDX #sysPrintChar
            bios();
            return;
        }
        PHA
        LDA out
        STA fpL
        STX fpH
        LDY #oMode
        LDA [fp], Y
        CMP #mWrite
        if (NZ) { PLA return; }             // not open for writing: lost
        // full: a buffer twice the size
        LDY #oLen
        LDA [fp], Y
        LDY #oCap
        CMP [fp], Y
        if (Z)
        {
            LDY #(oLen + 1)
            LDA [fp], Y
            LDY #(oCap + 1)
            CMP [fp], Y
            if (Z) { grow(); }
        }
        // buf[len] = A, len + 1
        CLC
        LDY #oBuf
        LDA [fp], Y
        LDY #oLen
        ADC [fp], Y
        STA ZP.IDXL
        LDY #(oBuf + 1)
        LDA [fp], Y
        LDY #(oLen + 1)
        ADC [fp], Y
        STA ZP.IDXH
        PLA
        STA [ZP.IDXL]
        LDY #oLen
        LDA [fp], Y
        CLC
        ADC #1
        STA [fp], Y
        INY
        LDA [fp], Y
        ADC #0
        STA [fp], Y
    }

    // fp's buffer twice as big (its bytes copied)
    grow()
    {
        LDY #oCap
        LDA [fp], Y
        ASL A
        STA ZP.ACCL
        INY
        LDA [fp], Y
        ROL A
        STA ZP.ACCH
        LDX #sysMemAllocate
        bios();
        if (NC) { memory(); }
        // copy len bytes from the old buffer (IDY) to the new (work)
        LDA ZP.IDXL
        STA work
        LDA ZP.IDXH
        STA work+1
        LDY #oBuf
        LDA [fp], Y
        STA ZP.IDYL
        INY
        LDA [fp], Y
        STA ZP.IDYH
        LDY #(oLen + 1)
        LDA [fp], Y
        TAX                                 // pages
        LDY #0
        loop
        {
            CPX #0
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
            DEX
        }
        PHY
        LDY #oLen
        LDA [fp], Y
        STA work+2
        PLY
        loop
        {
            CPY work+2
            if (Z) { break; }
            LDA [ZP.IDYL], Y
            STA [ZP.IDXL], Y
            INY
        }
        // the old one back, the new one in
        LDY #oBuf
        LDA [fp], Y
        STA ZP.IDXL
        INY
        LDA [fp], Y
        STA ZP.IDXH
        LDX #sysMemFree
        bios();
        LDY #oBuf
        LDA work
        STA [fp], Y
        INY
        LDA work+1
        STA [fp], Y
        LDY #oCap
        LDA [fp], Y
        ASL A
        STA [fp], Y
        INY
        LDA [fp], Y
        ROL A
        STA [fp], Y
    }

    // X spaces
    Spaces()
    {
        loop
        {
            CPX #0
            if (Z) { break; }
            PHX
            LDA #' '
            Char();
            PLX
            DEX
        }
    }

    // a new line
    NewLine()
    {
        LDA #0x0A
        Char();
    }

    // the C string at A Y, right-aligned in X characters
    Text()
    {
        STA work+4
        STY work+5
        STA ZP.IDYL
        STY ZP.IDYH
        LDY #0
        loop
        {
            LDA [ZP.IDYL], Y
            if (Z) { break; }
            INY
        }
        TYA
        chars();
    }

    // the string at A Y (its length first), right-aligned in X characters
    Str()
    {
        STA ZP.IDYL
        STY ZP.IDYH
        LDA [ZP.IDYL]
        PHA
        INC ZP.IDYL
        if (Z) { INC ZP.IDYH }
        LDA ZP.IDYL
        STA work+4
        LDA ZP.IDYH
        STA work+5
        PLA
        chars();
    }

    // A, Y = "TRUE" or "FALSE", as TOP0 (a boolean)
    BoolText()
    {
        LDA ZP.TOP0
        if (Z)
        {
            LDA #(sFalse % 256)
            LDY #(sFalse / 256)
            return;
        }
        LDA #(sTrue % 256)
        LDY #(sTrue / 256)
    }

    // A characters at TOP (an array of char), right-aligned in X characters
    Chars()
    {
        PHA
        LDA ZP.TOP0
        STA work+4
        LDA ZP.TOP1
        STA work+5
        PLA
        chars();
    }

    // A characters from work+4, right-aligned in X
    chars()
    {
        STA work+6
        TXA
        SEC
        SBC work+6
        if (C)
        {
            TAX
            Spaces();
        }
        STZ work+7
        loop
        {
            LDA work+7
            CMP work+6
            if (Z) { break; }
            LDA work+4
            STA ZP.IDYL
            LDA work+5
            STA ZP.IDYH
            LDY work+7
            LDA [ZP.IDYL], Y
            Char();
            INC work+7
        }
    }

    // the character A right-aligned in X characters
    CharW()
    {
        PHA
        DEX
        if (MI) { INX }
        Spaces();
        PLA
        Char();
    }

    // the integer in TOP right-aligned in X characters
    Int()
    {
        STX work+6
        // its digits, last first, into work (a sign in work+7)
        STZ work+7
        LDA ZP.TOP1
        if (MI)
        {
            INC work+7
            SEC
            LDA #0
            SBC ZP.TOP0
            STA ZP.TOP0
            LDA #0
            SBC ZP.TOP1
            STA ZP.TOP1
        }
        LDY #0
        loop
        {
            // TOP = TOP / 10, the remainder a digit
            LDX #16
            LDA #0
            loop
            {
                ASL ZP.TOP0
                ROL ZP.TOP1
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC ZP.TOP0
                }
                DEX
                if (Z) { break; }
            }
            ORA #'0'
            STA work, Y
            INY
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
        }
        // the spaces, the sign, the digits
        STY work+5
        TYA
        CLC
        ADC work+7
        STA work+4
        LDA work+6
        SEC
        SBC work+4
        if (C)
        {
            TAX
            Spaces();
        }
        LDA work+7
        if (NZ)
        {
            LDA #'-'
            Char();
        }
        loop
        {
            LDY work+5
            if (Z) { break; }
            DEY
            STY work+5
            LDA work, Y
            Char();
        }
    }

    // ---- reading --------------------------------------------------------

    // Read's file: fp = TOP (Read(f, ...), Eof(f) ...), or the console's input
    From()
    {
        TOPfp();
    }
    FromConsole()
    {
        LDA #(console % 256)
        STA fpL
        LDA #(console / 256)
        STA fpH
    }

    // A = the character where reading is (0x0A at the end of a line or of the file); C set at
    // the end of the file
    peek()
    {
        LDY #oMode
        LDA [fp], Y
        CMP #mConsole
        if (Z)
        {
            // the console: a line typed (with its 0x0A) when the last is used up
            LDY #oPos
            LDA [fp], Y
            LDY #oLen
            CMP [fp], Y
            if (Z) { typeLine(); }
        }
        else
        {
            CMP #mRead
            if (NZ) { LDA #0x0A SEC return; }
        }
        LDY #(oPos + 1)
        LDA [fp], Y
        LDY #(oLen + 1)
        CMP [fp], Y
        if (Z)
        {
            LDY #oPos
            LDA [fp], Y
            LDY #oLen
            CMP [fp], Y
        }
        if (C) { LDA #0x0A SEC return; }    // pos >= len: the end
        CLC
        LDY #oBuf
        LDA [fp], Y
        LDY #oPos
        ADC [fp], Y
        STA ZP.IDXL
        LDY #(oBuf + 1)
        LDA [fp], Y
        LDY #(oPos + 1)
        ADC [fp], Y
        STA ZP.IDXH
        LDA [ZP.IDXL]
        CMP #0x0D
        if (Z) { LDA #0x0A }
        CLC
    }

    // one character on (a CR LF as one)
    skip()
    {
        LDA [ZP.IDXL]
        PHA
        stepPos();
        PLA
        CMP #0x0D
        if (Z)
        {
            peek();
            if (C) { return; }
            LDA [ZP.IDXL]
            CMP #0x0A
            if (Z) { stepPos(); }
        }
    }
    stepPos()
    {
        LDY #oPos
        LDA [fp], Y
        CLC
        ADC #1
        STA [fp], Y
        INY
        LDA [fp], Y
        ADC #0
        STA [fp], Y
    }

    // the console's line: typed with echo and backspace, then 0x0A
    typeLine()
    {
        LDA #(line % 256)
        LDY #oBuf
        STA [fp], Y
        LDA #(line / 256)
        INY
        STA [fp], Y
        LDX #0
        loop
        {
            PHX
            LDX #sysWaitChar
            bios();
            PLX
            CMP #0x0D
            if (Z) { break; }
            CMP #0x0A
            if (Z) { break; }
            CMP #0x08
            if (Z)
            {
                CPX #0
                if (NZ)
                {
                    DEX
                    PHX
                    LDA #0x08
                    LDX #sysPrintChar
                    bios();
                    LDA #' '
                    LDX #sysPrintChar
                    bios();
                    LDA #0x08
                    LDX #sysPrintChar
                    bios();
                    PLX
                }
                continue;
            }
            CMP #' '
            if (NC) { continue; }
            CPX #79
            if (Z) { continue; }
            STA line, X
            INX
            PHX
            LDX #sysPrintChar
            bios();
            PLX
        }
        LDA #0x0A
        STA line, X
        INX
        TXA
        LDY #oLen
        STA [fp], Y
        LDA #0
        INY
        STA [fp], Y
        LDY #oPos
        STA [fp], Y
        INY
        STA [fp], Y
        LDA #0x0A
        LDX #sysPrintChar
        bios();
    }

    // Eof: A = 1 at the end of the file (the console: never)
    Eof()
    {
        LDY #oMode
        LDA [fp], Y
        CMP #mConsole
        if (Z) { LDA #0 return; }
        peek();
        LDA #0
        ROL A
    }

    // Eoln: A = 1 at the end of a line or the file
    Eoln()
    {
        peek();
        CMP #0x0A
        if (Z) { LDA #1 return; }
        LDA #0
    }

    // Read(c): A = the character (a space for the end of a line, then on past it)
    ReadChar()
    {
        peek();
        if (C) { LDA #' ' return; }
        PHA
        skip();
        PLA
        CMP #0x0A
        if (Z) { LDA #' ' }
    }

    // ReadLn: on past the end of the line
    ReadLn()
    {
        loop
        {
            peek();
            if (C) { return; }
            PHA
            skip();
            PLA
            CMP #0x0A
            if (Z) { return; }
        }
    }

    // For PReal.ReadReal: Blanks skips blanks and line ends; Peek is the next character (C set at
    // the end); Skip passes it
    Blanks()
    {
        loop
        {
            peek();
            if (C) { return; }
            CMP #' '
            if (Z) { skip(); continue; }
            CMP #0x0A
            if (Z) { skip(); continue; }
            CMP #0x09
            if (Z) { skip(); continue; }
            break;
        }
    }
    Peek() { peek(); }
    Skip() { skip(); }

    // f^ (a file's buffer variable; the file in fp, From): TOP = the character where reading is, a
    // space at a line's or the file's end
    Buffer()
    {
        peek();
        if (C) { LDA #' ' }
        CMP #0x0A
        if (Z) { LDA #' ' }
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    // input as a text argument: TOP = the console's file record
    ConsoleTop()
    {
        LDA #(console % 256)
        STA ZP.TOP0
        LDA #(console / 256)
        STA ZP.TOP1
    }

    // Get(f) (From): on one character
    Get()
    {
        peek();
        if (NC) { skip(); }
    }

    // f^ := c (A), Put(f) (TOP = f): written to f
    const byte[] putChar = { 0 };
    SetBuf()
    {
        STA putChar
    }
    Put()
    {
        LDA out
        PHA
        LDA out+1
        PHA
        To();
        LDA putChar
        Char();
        PLA
        STA out+1
        PLA
        STA out
    }

    // Read(i): TOP = an integer (the low 16 bits)
    ReadInt()
    {
        ReadLong();
    }

    // Read(l): TOP = a longint (blanks and line ends before it skipped)
    ReadLong()
    {
        LDX #3
        loop
        {
            STZ ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        Blanks();
        peek();
        if (C) { return; }
        STZ work+7                          // 1: negative
        CMP #'-'
        if (Z) { INC work+7 skip(); }
        else
        {
            CMP #'+'
            if (Z) { skip(); }
        }
        loop
        {
            peek();
            if (C) { break; }
            CMP #'0'
            if (NC) { break; }
            CMP #('9' + 1)
            if (C) { break; }
            AND #0x0F
            PHA
            // TOP = TOP * 10 + digit
            LDX #3
            loop
            {
                LDA ZP.TOP0, X
                STA ZP.NEXT0, X
                DEX
                if (MI) { break; }
            }
            double();
            double();
            CLC
            LDX #0xFC                       // up to 0: INX keeps the carry
            loop
            {
                LDA ZP.TOP0+4, X
                ADC ZP.NEXT0+4, X
                STA ZP.TOP0+4, X
                INX
                if (Z) { break; }
            }
            double();
            PLA
            CLC
            ADC ZP.TOP0
            STA ZP.TOP0
            if (C)
            {
                INC ZP.TOP1
                if (Z)
                {
                    INC ZP.TOP2
                    if (Z) { INC ZP.TOP3 }
                }
            }
            skip();
        }
        LDA work+7
        if (NZ)
        {
            SEC
            LDX #0xFC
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

    // TOP = TOP * 2
    double()
    {
        ASL ZP.TOP0
        ROL ZP.TOP1
        ROL ZP.TOP2
        ROL ZP.TOP3
    }

    // Read(s): the string at IDY (its n in the byte before it) = the characters up to the end of the
    // line (left for ReadLn) or the file, n at most
    ReadStr()
    {
        LDA ZP.IDYL
        STA work+4
        LDX ZP.IDYH
        STX work+5
        CMP #0
        if (Z) { DEC ZP.IDYH }
        DEC ZP.IDYL
        LDA [ZP.IDYL]
        STA work+3                          // n
        STZ work+2                          // how many so far
        loop
        {
            LDA work+2
            CMP work+3
            if (Z) { break; }
            peek();
            if (C) { break; }
            CMP #0x0A
            if (Z) { break; }
            PHA
            skip();
            INC work+2
            strIDY();
            LDY work+2
            PLA
            STA [ZP.IDYL], Y
        }
        strIDY();
        LDA work+2
        STA [ZP.IDYL]
    }
    strIDY()
    {
        LDA work+4
        STA ZP.IDYL
        LDA work+5
        STA ZP.IDYH
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

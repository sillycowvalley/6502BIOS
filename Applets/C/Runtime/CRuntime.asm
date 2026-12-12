unit CRuntime
{
    // The runtime of a C program that cc wrote as Hopper Assembly (Applets/C/Docs/CAsm.md).
    // A value is worked on in ZP.TOP (char: TOP0, int and char*: TOP0-1, long: TOP0-3);
    // a binary operation's left value waits on the 6502 stack and is pulled into ZP.NEXT.
    // A function's locals and arguments are in its frame, [FP] + offset: locals first, then
    // its arguments in order. The frames are in a block of the heap and grow down.

    // It uses no System or Interface unit (only CZP's zero page names): asm on the board then
    // has room for bigger programs. The BIOS calls are made here by their numbers
    // (Interface/BIOSInterface.asm).
    uses "CZP"

    const byte sysMemAllocate    = 0x00;
    const byte sysMemFree        = 0x02;
    const byte sysWaitForChar    = 0x1C;
    const byte sysIsAvailable    = 0x1E;
    const byte sysPrintString    = 0x22;
    const byte sysPrintChar      = 0x24;
    const byte sysPrintHex       = 0x26;
    const byte sysTimeDelay      = 0x2E;
    const byte sysTimeMillis     = 0x30;
    const byte sysTimeSeconds    = 0x32;
    const byte sysLongMul        = 0x38;
    const byte sysLongDiv        = 0x3A;
    const byte sysLongMod        = 0x3C;
    const byte sysLongPrint      = 0x3E;
    const byte sysPinMode        = 0x4C;
    const byte sysPinWrite       = 0x50;
    const byte sysFOpen          = 0x60;
    const byte sysFClose         = 0x62;
    const byte sysFGetC          = 0x64;
    const byte sysFRead          = 0x66;
    const byte sysFPutC          = 0x68;
    const byte sysFWrite         = 0x6A;
    const byte sysArgCount       = 0x6C;
    const byte sysArgGet         = 0x6E;
    const byte sysMemAllocateRaw = 0x82;

    const byte crtSlots  = 0x5A;
    const byte FP        = crtSlots+0;   // the current frame
    const byte FPL       = crtSlots+0;
    const byte FPH       = crtSlots+1;
    const byte stack     = crtSlots+2;   // the frames' block
    const byte stackL    = crtSlots+2;
    const byte stackH    = crtSlots+3;
    const byte crtTemp   = crtSlots+4;
    const byte crtR0     = crtSlots+5;   // Mul16's product, divide's remainder
    const byte crtR1     = crtSlots+6;
    const byte crtSign   = crtSlots+7;   // Div16's and Mod16's signs

    const uint stackSize = 1024;

    const string noStack = "out of memory\n";

    // Allocates the frames' block. Out: C set if it could, else C clear (and it said so).
    Start()
    {
        LDA #(stackSize % 256)
        STA ZP.ACCL
        LDA #(stackSize / 256)
        STA ZP.ACCH
        LDX #sysMemAllocateRaw bios();
        if (NC)
        {
            LDA #(noStack % 256)
            STA ZP.STRL
            LDA #(noStack / 256)
            STA ZP.STRH
            LDX #sysPrintString bios();
            CLC
            return;
        }
        LDA ZP.IDXL
        STA stackL
        CLC
        ADC #(stackSize % 256)
        STA FPL
        LDA ZP.IDXH
        STA stackH
        ADC #(stackSize / 256)
        STA FPH
        SEC
    }

    // Frees the frames' block.
    Stop()
    {
        LDA stackL
        STA ZP.IDXL
        LDA stackH
        STA ZP.IDXH
        LDX #sysMemFree bios();
    }

    // A function's start: makes room for A bytes of locals.
    Enter()
    {
        STA crtTemp
        SEC
        LDA FPL
        SBC crtTemp
        STA FPL
        if (NC) { DEC FPH }
    }

    // A function's end: drops A bytes (its locals and arguments).
    Leave()
    {
        CLC
        ADC FPL
        STA FPL
        if (C) { INC FPH }
    }

    // TOP0-1 = the int at [FP] + Y
    Load16() inline
    {
        LDA [FP], Y
        STA ZP.TOP0
        INY
        LDA [FP], Y
        STA ZP.TOP1
    }

    // The int at [FP] + Y = TOP0-1
    Store16() inline
    {
        LDA ZP.TOP0
        STA [FP], Y
        INY
        LDA ZP.TOP1
        STA [FP], Y
    }

    // TOP0-3 = the long at [FP] + Y
    Load32()
    {
        LDA [FP], Y
        STA ZP.TOP0
        INY
        LDA [FP], Y
        STA ZP.TOP1
        INY
        LDA [FP], Y
        STA ZP.TOP2
        INY
        LDA [FP], Y
        STA ZP.TOP3
    }

    // The long at [FP] + Y = TOP0-3
    Store32()
    {
        LDA ZP.TOP0
        STA [FP], Y
        INY
        LDA ZP.TOP1
        STA [FP], Y
        INY
        LDA ZP.TOP2
        STA [FP], Y
        INY
        LDA ZP.TOP3
        STA [FP], Y
    }

    // TOP2-3 = TOP1's sign (an int becomes a long)
    Widen()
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

    // Pulls a long into NEXT0-3. The caller pushed TOP3, TOP2, TOP1, TOP0 (in that order).
    // Munts: X, A
    Pull32()
    {
        PLX
        PLY
        PLA
        STA ZP.NEXT0
        PLA
        STA ZP.NEXT1
        PLA
        STA ZP.NEXT2
        PLA
        STA ZP.NEXT3
        PHY
        PHX
    }

    // TOP = NEXT op TOP for longs (Long's results are in NEXT)
    Mul32() { LDX #sysLongMul bios(); nextToTop(); }
    Div32() { LDX #sysLongDiv bios(); nextToTop(); }
    Mod32() { LDX #sysLongMod bios(); nextToTop(); }

    // TOP0-1 = NEXT0-1 * TOP0-1 for ints (the low 16 bits). Works on the sizes, the smaller
    // one as the multiplier, so its loop runs once for each of that one's bits.
    Mul16()
    {
        signs();
        LDA ZP.TOP1
        CMP ZP.NEXT1
        if (Z)
        {
            LDA ZP.TOP0
            CMP ZP.NEXT0
        }
        if (C)
        {
            // TOP >= NEXT: swap them
            LDX ZP.TOP0
            LDY ZP.TOP1
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            STX ZP.NEXT0
            STY ZP.NEXT1
        }
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // both under 256: 8 x 8 bits, the product's low byte shifted into TOP0
            LDA #0
            LDX #8
            LSR ZP.TOP0
            loop
            {
                if (C)
                {
                    CLC
                    ADC ZP.NEXT0
                }
                ROR A
                ROR ZP.TOP0
                DEX
                if (Z) { break; }
            }
            STA ZP.TOP1
            LDA crtSign
            AND #0x01               // the signs differ
            if (NZ) { negateTop(); }
            return;
        }
        STZ crtR0
        STZ crtR1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }       // no more bits
            LSR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA crtR0
                ADC ZP.NEXT0
                STA crtR0
                LDA crtR1
                ADC ZP.NEXT1
                STA crtR1
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
        }
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
        LDA crtSign
        AND #0x01               // the signs differ
        if (NZ) { negateTop(); }
    }

    // TOP0-1 = NEXT0-1 / TOP0-1 for ints, toward zero
    Div16()
    {
        signs();
        divide();
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA crtSign
        AND #0x01               // the signs differ
        if (NZ) { negateTop(); }
    }

    // TOP0-1 = NEXT0-1 % TOP0-1 for ints, with the sign of NEXT
    Mod16()
    {
        signs();
        divide();
        LDA crtR0
        STA ZP.TOP0
        LDA crtR1
        STA ZP.TOP1
        LDA crtSign
        AND #0x80               // NEXT was negative
        if (NZ) { negateTop(); }
    }

    // crtSign: bit 7 NEXT was negative, bit 0 the signs differ; NEXT and TOP made positive
    signs()
    {
        STZ crtSign
        LDA ZP.NEXT1
        if (MI)
        {
            LDA #0x81
            STA crtSign
            SEC
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
        }
        LDA ZP.TOP1
        if (MI)
        {
            LDA crtSign
            EOR #0x01
            STA crtSign
            negateTop();
        }
    }

    negateTop()
    {
        SEC
        LDA #0
        SBC ZP.TOP0
        STA ZP.TOP0
        LDA #0
        SBC ZP.TOP1
        STA ZP.TOP1
    }

    // NEXT0-1 = NEXT0-1 / TOP0-1, crtR0-1 = the remainder (unsigned)
    divide()
    {
        LDA ZP.TOP1
        if (Z)
        {
            // a divisor under 256: the remainder fits in A (and C for its 9th bit)
            LDX #16
            LDA ZP.NEXT1
            if (Z)
            {
                LDA ZP.NEXT0
                STA ZP.NEXT1
                STZ ZP.NEXT0
                LDX #8
            }
            LDA #0
            loop
            {
                ASL ZP.NEXT0
                ROL ZP.NEXT1
                ROL A
                if (C)
                {
                    SBC ZP.TOP0         // (C set: no borrow in)
                    INC ZP.NEXT0
                }
                else
                {
                    CMP ZP.TOP0
                    if (C)
                    {
                        SBC ZP.TOP0
                        INC ZP.NEXT0
                    }
                }
                DEX
                if (Z) { break; }
            }
            STA crtR0
            STZ crtR1
            return;
        }
        STZ crtR0
        STZ crtR1
        LDX #16
        LDA ZP.NEXT1
        if (Z)
        {
            // under 256: its high byte's 8 steps would only shift zeros
            LDA ZP.NEXT0
            STA ZP.NEXT1
            STZ ZP.NEXT0
            LDX #8
        }
        loop
        {
            ASL ZP.NEXT0
            ROL ZP.NEXT1
            ROL crtR0
            ROL crtR1
            SEC
            LDA crtR0
            SBC ZP.TOP0
            TAY
            LDA crtR1
            SBC ZP.TOP1
            if (C)
            {
                STA crtR1
                STY crtR0
                INC ZP.NEXT0
            }
            DEX
            if (Z) { break; }
        }
    }

    nextToTop()
    {
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA ZP.NEXT2
        STA ZP.TOP2
        LDA ZP.NEXT3
        STA ZP.TOP3
    }

    // printf's %d: prints the int in TOP0-1
    PrintInt()
    {
        Widen();
        LDX #sysLongPrint bios();
    }

    // printf's %ld: prints the long in TOP0-3
    PrintLong()
    {
        LDX #sysLongPrint bios();
    }

    // Prints the string at A (low), Y (high)
    Text()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #sysPrintString bios();
    }

    // printf's %u: prints TOP0-3 (the caller cleared the bytes above its value)
    PrintUnsigned()
    {
        // Long.Print takes it as signed: a 16-bit value is never negative here
        LDX #sysLongPrint bios();
    }

    // printf's %x: prints TOP0-3 in hexadecimal, at least A digits (leading zero bytes left out)
    PrintHex()
    {
        STA crtTemp
        LDX #3
        loop
        {
            // byte X is printed if it is not 0, if one above it was, or if the width needs it
            CPX #0
            if (Z) { break; }
            LDA ZP.TOP0, X
            if (NZ) { break; }
            TXA
            ASL A               // the width needs byte X if it is over 2X digits
            CMP crtTemp
            if (C) { DEX continue; }
            break;
        }
        loop
        {
            LDA ZP.TOP0, X
            PHX
            LDX #sysPrintHex bios();
            PLX
            DEX
            if (MI) { break; }
        }
    }

    // kbhit(): TOP0 = 1 if a key is waiting (or Ctrl+C or NMI broke in), else 0
    KbHit()
    {
        LDX #sysIsAvailable bios();
        LDA #0
        ROL A
        STA ZP.TOP0
    }

    // main(char* exe, char* arg): its arguments in a frame of 4 bytes (arg 0 if there is none)
    MainArgs()
    {
        LDA #4
        Enter();
        LDA #0
        LDX #sysArgGet bios();
        LDY #0
        LDA ZP.STRL
        STA [FP], Y
        INY
        LDA ZP.STRH
        STA [FP], Y
        INY
        LDA #0
        STA [FP], Y
        INY
        STA [FP], Y
        LDX #sysArgCount bios();
        CMP #2
        if (NC) { return; }
        LDA #1
        LDX #sysArgGet bios();
        LDY #2
        LDA ZP.STRL
        STA [FP], Y
        INY
        LDA ZP.STRH
        STA [FP], Y
    }

    // printf's %s: prints the string at TOP0-1
    PrintString()
    {
        LDA ZP.TOP0
        STA ZP.STRL
        LDA ZP.TOP1
        STA ZP.STRH
        LDX #sysPrintString bios();
    }

    // printf's %c: prints the char in TOP0
    PrintChar()
    {
        LDA ZP.TOP0
        Char();
    }

    // malloc: TOP0-1 = a block of TOP0-1 bytes (0 if there is none)
    Malloc()
    {
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        Allocate();
        LDA ZP.IDXL
        STA ZP.TOP0
        LDA ZP.IDXH
        STA ZP.TOP1
    }

    // free: frees the block at TOP0-1 (nothing for 0)
    Free()
    {
        LDA ZP.TOP0
        STA ZP.IDXL
        ORA ZP.TOP1
        if (Z) { return; }
        LDA ZP.TOP1
        STA ZP.IDXH
        LDX #sysMemFree bios();
    }

    // fopen(name, mode): NEXT = the name, TOP = the mode -> TOP = the FILE* (1) or 0
    FOpen()
    {
        LDA ZP.NEXT0
        STA ZP.STRL
        LDA ZP.NEXT1
        STA ZP.STRH
        fileToNext();
        LDX # sysFOpen
        JMP [ZP.BIOSDISPATCH]
    }

    // fclose(file): TOP = the file -> TOP = 0 or -1
    FClose()
    {
        fileToNext();
        LDX # sysFClose
        JMP [ZP.BIOSDISPATCH]
    }

    // fgetc(file): TOP = the file -> TOP = the byte, or -1
    FGetC()
    {
        fileToNext();
        LDX # sysFGetC
        JMP [ZP.BIOSDISPATCH]
    }

    // fputc(c, file): NEXT = c, TOP = the file -> TOP = c, or -1
    FPutC()
    {
        LDA ZP.NEXT0
        STA ZP.ACCL
        LDA ZP.NEXT1
        STA ZP.ACCH
        fileToNext();
        LDX # sysFPutC
        JMP [ZP.BIOSDISPATCH]
    }

    // fread(buffer, size, count, file): IDX, IDY, ACC as the BIOS takes them, TOP = the file
    // -> TOP = the bytes read, or -1
    FRead()
    {
        fileToNext();
        LDX # sysFRead
        JMP [ZP.BIOSDISPATCH]
    }

    // fwrite: as fread -> TOP = the bytes written, or -1
    FWrite()
    {
        fileToNext();
        LDX # sysFWrite
        JMP [ZP.BIOSDISPATCH]
    }

    // NEXT = the FILE* in TOP0-1
    fileToNext()
    {
        LDA ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.TOP1
        STA ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }

    // millis(): TOP0-3
    Millis()
    {
        LDX #sysTimeMillis
        JMP [ZP.BIOSDISPATCH]
    }

    // seconds(): TOP0-3
    Seconds()
    {
        LDX #sysTimeSeconds
        JMP [ZP.BIOSDISPATCH]
    }

    // delay(ms): TOP0-3
    Delay()
    {
        LDX #sysTimeDelay
        JMP [ZP.BIOSDISPATCH]
    }

    // putchar and printf's text: prints A
    Char()
    {
        LDX #sysPrintChar
        JMP [ZP.BIOSDISPATCH]
    }

    // getch(): A = the next key (waits)
    GetCh()
    {
        LDX #sysWaitForChar
        JMP [ZP.BIOSDISPATCH]
    }

    // pinMode: A = pin, Y = mode
    PinMode()
    {
        LDX #sysPinMode
        JMP [ZP.BIOSDISPATCH]
    }

    // digitalWrite: A = pin, Y = value
    PinWrite()
    {
        LDX #sysPinWrite
        JMP [ZP.BIOSDISPATCH]
    }

    // ACC = size -> IDX = a cleared block, C set if there was one
    Allocate()
    {
        LDX #sysMemAllocate
        JMP [ZP.BIOSDISPATCH]
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

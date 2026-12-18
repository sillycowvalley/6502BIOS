unit CRuntime
{
    // The C runtime's core (Applets/C/Docs/CC.md): the frames of the functions that keep their
    // variables in one ([FP] + offset: locals first, then arguments; a 1 KB block of the heap,
    // growing down), main's arguments and widening an int. A program uses it only if it needs
    // them; the other units are CMath, CPrint, CIo, CFile and COled. None uses the System or
    // Interface units: the BIOS calls are made by number (Interface/BIOSInterface.asm).
    uses "CZP"

    const byte sysMemAllocate    = 0x00;
    const byte sysMemFree        = 0x02;
    const byte sysPrintString    = 0x22;
    const byte sysArgCount       = 0x6C;
    const byte sysArgGet         = 0x6E;
    const byte sysMemAllocateRaw = 0x82;

    const byte crtSlots  = 0x5A;
    const byte FP        = crtSlots+0;   // the current frame (cc2 writes its moves as 0x5A, 0x5B)
    const byte FPL       = crtSlots+0;
    const byte FPH       = crtSlots+1;
    const byte stack     = crtSlots+2;   // the frames' block
    const byte stackL    = crtSlots+2;
    const byte stackH    = crtSlots+3;
    const byte crtTemp   = crtSlots+4;

    const uint stackSize = 1024;

    const string noStack = "out of memory\n";
    const string stackFull = "stack full\n";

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

    // A recursion too deep for the 6502 stack (a recursive function in zero page checks it at its
    // start): says so and returns from cmain(), with the stack it started with (0x66, as cbreak()),
    // as failed (LastError = Failed, the exit status).
    StackFull()
    {
        LDA #(stackFull % 256)
        STA ZP.STRL
        LDA #(stackFull / 256)
        STA ZP.STRH
        LDX #sysPrintString bios();
        LDA #0x02
        STA ZP.LastError
        LDX 0x66
        TXS
    }

    // A call through a pointer (cc's f() for a variable f): to the address in ZP.TOP0-1, which
    // returns to the caller.
    CallTop()
    {
        JMP [ZP.TOP]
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

    // Makes room for A bytes (main's arguments). A compiled function moves FP itself, inline:
    // CLC, LDA FPL, ADC #n, STA FPL, then INC FPH on a carry (its end: up by its frame's n bytes)
    // or DEC FPH on none (a call's arguments or its locals: down by 256 - n).
    Enter()
    {
        STA crtTemp
        SEC
        LDA FPL
        SBC crtTemp
        STA FPL
        if (NC) { DEC FPH }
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

    // ACC = size -> IDX = a cleared block, C set if there was one (COled's frame buffer)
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

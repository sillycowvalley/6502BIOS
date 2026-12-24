unit PLocal
{
    // The strings of pas's routines (Applets/Pascal/Docs/Pas.md#strings): each call takes its
    // own from the heap, and gives them back at its end. The frame holds a string's address, as
    // it does a var parameter's. Beside PStr and PRuntime. On the board this is
    // /usr/include/pas/plocal.asm.

    const byte sysMemFree = 0x02;

    const byte fp = 0x5A;                   // CRuntime.FP, the current frame (2)

    // A local string[A] (or a function's result): '' now, its address at [FP] + Y
    New()
    {
        PHY
        take();
        PLY
        LDA ZP.IDXL
        STA [fp], Y
        INY
        LDA ZP.IDXH
        STA [fp], Y
    }

    // A value argument for a string[A]: Sb, as much of it as fits. TOP0-1 = its address
    Value()
    {
        take();
        LDA ZP.IDXL
        STA ZP.TOP0
        LDY ZP.IDXH
        STY ZP.TOP1
        PStr.Store();
    }

    // IDX = a new string[A]: ''
    take()
    {
        PHA
        CLC
        ADC #2                              // its n, its length
        STA ZP.ACCL
        LDA #0
        ADC #0
        STA ZP.ACCH
        PRuntime.Take();
        PLA
        STA [ZP.IDXL]
        INC ZP.IDXL                         // (its address: its length's)
        if (Z) { INC ZP.IDXH }
        LDA #0
        STA [ZP.IDXL]
    }

    // The string whose address is at [FP] + Y given back
    Free()
    {
        LDA [fp], Y
        STA ZP.IDXL
        INY
        LDA [fp], Y
        STA ZP.IDXH
        LDA ZP.IDXL
        if (Z) { DEC ZP.IDXH }
        DEC ZP.IDXL
        LDX #sysMemFree
        bios();
    }

    // Sb = a function's result (at [FP]), given back
    Result()
    {
        LDY #1
        LDA [fp], Y
        TAY
        LDA [fp]
        PStr.Load();
        LDY #0
        Free();
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

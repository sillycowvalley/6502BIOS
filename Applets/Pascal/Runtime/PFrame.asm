unit PFrame
{
    // Frames and pointers for the Pascal runtime (Applets/Pascal/Docs/Pas.md): pas calls these
    // instead of repeating their code in every routine, so its programs are smaller (each call
    // is 3 bytes where the code was 6 to 9 more). A program uses this unit only if it has
    // frames (CRuntime's) or loads words through IDY. Its ZP names are CZP's; it uses no
    // other unit. On the board it is /usr/include/pas/pframe.asm.

    const byte prFp  = 0x5A;              // CRuntime.FP, the current frame (2)
    const byte prFpH = 0x5B;

    // TOP0-1 = the word at [FP] + Y
    FrameTop()
    {
        LDA [prFp], Y
        STA ZP.TOP0
        INY
        LDA [prFp], Y
        STA ZP.TOP1
    }

    // the word at [FP] + Y = TOP0-1
    TopFrame()
    {
        LDA ZP.TOP0
        STA [prFp], Y
        INY
        LDA ZP.TOP1
        STA [prFp], Y
    }

    // IDY = the word at [FP] + Y
    FrameIdy()
    {
        LDA [prFp], Y
        STA ZP.IDYL
        INY
        LDA [prFp], Y
        STA ZP.IDYH
    }

    // TOP0-1 = the word at [IDY] + Y
    IdyTop()
    {
        LDA [ZP.IDYL], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDYL], Y
        STA ZP.TOP1
    }

    // the word at [IDY] + Y = TOP0-1
    TopIdy()
    {
        LDA ZP.TOP0
        STA [ZP.IDYL], Y
        INY
        LDA ZP.TOP1
        STA [ZP.IDYL], Y
    }

    // IDY += A
    AddIdy()
    {
        CLC
        ADC ZP.IDYL
        STA ZP.IDYL
        if (C) { INC ZP.IDYH }
    }

    // a routine's start: FP -= A (its frame)
    Enter()
    {
        EOR #0xFF
        SEC
        ADC prFp
        STA prFp
        if (NC) { DEC prFpH }
    }

    // its end: FP += A
    Leave()
    {
        CLC
        ADC prFp
        STA prFp
        if (C) { INC prFpH }
    }
}

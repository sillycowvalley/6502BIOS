unit LongMath
{
    friend Runtime;
    // Moves two longs between the value stack and System/Long's NEXT and TOP (Long.* do the work;
    // they keep Y but not X, so X waits in SPX). A long is two values: the low word on top.

    // TOP = the top long, NEXT = the long under it; SPX = X
    Load()
    {
        load();
    }

    // Load's work, inline in the hottest float handlers
    load() inline
    {
        STX Runtime.SPX
        LDA Runtime.VSLO, X
        STA ZP.TOP0
        LDA Runtime.VSHI, X
        STA ZP.TOP1
        LDA Runtime.VSLO1, X
        STA ZP.TOP2
        LDA Runtime.VSHI1, X
        STA ZP.TOP3
        LDA Runtime.VSLO2, X
        STA ZP.NEXT0
        LDA Runtime.VSHI2, X
        STA ZP.NEXT1
        LDA Runtime.VSLO3, X
        STA ZP.NEXT2
        LDA Runtime.VSHI3, X
        STA ZP.NEXT3
    }

    // NEXT in the lower long's place, the top long dropped
    Store()
    {
        LDX Runtime.SPX
        INX
        INX
        LDA ZP.NEXT0
        STA Runtime.VSLO, X
        LDA ZP.NEXT1
        STA Runtime.VSHI, X
        LDA ZP.NEXT2
        STA Runtime.VSLO1, X
        LDA ZP.NEXT3
        STA Runtime.VSHI1, X
    }

    // C as a bool in the two longs' place
    Bool()
    {
        LDX Runtime.SPX
        INX
        INX
        INX
        LDA #0
        ROL A
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
    }
}

unit PSet
{
    // Sets for pas's programs (Applets/Pascal/Docs/Pas.md). A set of an ordinal type whose
    // values are 0 to hi is hi div 8 + 1 bytes, a bit each (value v: byte v div 8, bit v mod 8).
    // A set expression is worked out in Sa (32 bytes: a set of 0..255); a left side waits on a
    // stack of 4 while the right side is worked out there. Uses no unit; its zero page is CZP's
    // (TOP, NEXT, IDY) and M0-M1 (no Float or string call is under way while a set is worked on).

    const byte sp  = 0x30;                // ZP.M0: the stack's depth, in bytes (a multiple of 32)
    const byte tmp = 0x31;                // ZP.M1

    const byte[] Sa    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] stack = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] bits  = { 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80 };
    const byte[] depth = { 0 };

    // Sa = []
    Clear()
    {
        LDX #31
        loop
        {
            STZ Sa, X
            DEX
            if (MI) { break; }
        }
    }

    // Sa = Sa + [TOP] (a value past 255 or below 0 is not taken)
    Add()
    {
        LDA ZP.TOP1
        if (NZ) { return; }
        LDA ZP.TOP0
        bit();
        ORA Sa, X
        STA Sa, X
    }

    // X = A div 8, A = its bit
    bit()
    {
        PHA
        LSR A
        LSR A
        LSR A
        TAX
        PLA
        AND #0x07
        TAY
        LDA bits, Y
    }

    // Sa = Sa + [NEXT .. TOP]
    AddRange()
    {
        LDA ZP.NEXT1
        if (MI) { STZ ZP.NEXT0 STZ ZP.NEXT1 }
        LDA ZP.NEXT1
        if (NZ) { return; }                 // from past 255
        LDA ZP.TOP1
        if (MI) { return; }                 // to below 0
        if (NZ) { LDA #0xFF STA ZP.TOP0 }   // to past 255: to 255
        loop
        {
            LDA ZP.TOP0
            CMP ZP.NEXT0
            if (NC) { return; }             // past the end
            LDA ZP.NEXT0
            bit();
            ORA Sa, X
            STA Sa, X
            LDA ZP.NEXT0
            INC ZP.NEXT0
            CMP #0xFF
            if (Z) { return; }
        }
    }

    // Sa = the set of A bytes at [IDY] (the rest 0)
    Load()
    {
        STA tmp
        LDY #0
        loop
        {
            CPY tmp
            if (Z) { break; }
            LDA [ZP.IDYL], Y
            STA Sa, Y
            INY
        }
        loop
        {
            CPY #32
            if (Z) { break; }
            LDA #0
            STA Sa, Y
            INY
        }
    }

    // the set of A bytes at [IDY] = Sa (what does not fit is left out)
    Store()
    {
        STA tmp
        LDY #0
        loop
        {
            CPY tmp
            if (Z) { break; }
            LDA Sa, Y
            STA [ZP.IDYL], Y
            INY
        }
    }

    // Sa onto the stack (it stays in Sa too)
    Push()
    {
        LDX depth
        LDY #0
        loop
        {
            LDA Sa, Y
            STA stack, X
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
        STX depth
    }

    // X = the top of the stack, taken off
    pop()
    {
        SEC
        LDA depth
        SBC #32
        STA depth
        TAX
    }

    // Sa = popped + Sa
    Union()
    {
        pop();
        LDY #0
        loop
        {
            LDA stack, X
            ORA Sa, Y
            STA Sa, Y
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
    }

    // Sa = popped * Sa
    Inter()
    {
        pop();
        LDY #0
        loop
        {
            LDA stack, X
            AND Sa, Y
            STA Sa, Y
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
    }

    // Sa = popped - Sa
    Diff()
    {
        pop();
        LDY #0
        loop
        {
            LDA Sa, Y
            EOR #0xFF
            AND stack, X
            STA Sa, Y
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
    }

    // C set if TOP is in Sa
    In()
    {
        LDA ZP.TOP1
        if (NZ) { CLC return; }
        LDA ZP.TOP0
        bit();
        AND Sa, X
        if (Z) { CLC return; }
        SEC
    }

    // C set if popped = Sa
    Equal()
    {
        pop();
        LDY #0
        loop
        {
            LDA stack, X
            CMP Sa, Y
            if (NZ) { CLC return; }
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
        SEC
    }

    // C set if popped <= Sa (each of its members is in Sa)
    Sub()
    {
        pop();
        LDY #0
        loop
        {
            LDA Sa, Y
            EOR #0xFF
            AND stack, X
            if (NZ) { CLC return; }
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
        SEC
    }

    // C set if popped >= Sa (each of Sa's members is in it)
    Sup()
    {
        pop();
        LDY #0
        loop
        {
            LDA stack, X
            EOR #0xFF
            AND Sa, Y
            if (NZ) { CLC return; }
            INX
            INY
            CPY #32
            if (Z) { break; }
        }
        SEC
    }
}

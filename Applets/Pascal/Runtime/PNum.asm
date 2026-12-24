unit PNum
{
    // Str and Val of a real, and Write of one to a file, for pas's programs
    // (Applets/Pascal/Docs/Pas.md#strings). Uses PStr, PReal, PRuntime and PScale beside it. On
    // the board this is /usr/include/pas/pnum.asm.

    const byte sysPrintChar = 0x24;
    const uint breakWay = 0x0644;           // Address.BreakVector's high byte: 0 holds Ctrl+C back

    const byte[] kept = { 0, 0, 0 };        // while hooked: the BIOS's entry, breakWay's byte

    // Str(TOP:Width:X, s): s at IDX
    Str()
    {
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA PRuntime.Width
        ToSb();
        PLA
        TAY
        PLA
        PStr.Store();
    }

    // Sb = the real in TOP as PReal.Write writes it: in A characters, X decimals (0xFF: none
    // given). What it writes goes to Sb: the BIOS's entry is hook's meanwhile, and a Ctrl+C
    // waits until it is the BIOS's again
    ToSb()
    {
        STZ PStr.Sb
        PHA
        LDA breakWay
        STA kept+2
        STZ breakWay
        LDA ZP.BIOSDISPATCH
        STA kept
        LDA ZP.BIOSDISPATCH+1
        STA kept+1
        LDA #(hook % 256)
        STA ZP.BIOSDISPATCH
        LDA #(hook / 256)
        STA ZP.BIOSDISPATCH+1
        PLA
        PReal.Write();
        LDA kept
        STA ZP.BIOSDISPATCH
        LDA kept+1
        STA ZP.BIOSDISPATCH+1
        LDA kept+2
        STA breakWay
    }

    // the BIOS's entry while hooked: a character written goes to Sb
    hook()
    {
        CPX #sysPrintChar
        if (NZ) { JMP [kept] }
        PHX
        PStr.AppendChar();
        PLX
    }

    const byte[] value = { 0, 0, 0, 0 };    // Val's
    const byte[] code  = { 0 };             // 0, or where in the string it is not a number
    const byte[] minus = { 0 };             // 1: negative
    const byte[] place = { 0 };             // the next character
    const byte[] count = { 0 };             // the digits read
    const byte[] power = { 0 };             // the power of ten
    const byte[] step  = { 0 };             // digits: what each digit adds to it (0, or 0xFF)

    // Val(Sb, v, code): value and code. [+|-] digits [. digits] [E [+|-] digits], no spaces. ValTo
    // then stores v and ValCode the code
    Val()
    {
        LDX #3
        loop
        {
            STZ ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        STZ count
        STZ power
        LDA #1
        STA place
        sign();
        STA minus
        LDA #0
        digits();
        char();
        CMP #'.'
        if (Z)
        {
            INC place
            LDA #0xFF
            digits();
        }
        LDA count
        BEQ bad
        char();
        AND #0xDF
        CMP #'E'
        if (Z)
        {
            INC place
            exponent();
            BCC bad
        }
        char();
        BCS bad                             // something after it
        LDA power
        STA PScale.Ten
        PScale.Make();
        LDA minus
        if (NZ)
        {
            LDA ZP.NEXT3
            ORA #0x80
            STA ZP.NEXT3
        }
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA value, X
            DEX
            if (MI) { break; }
        }
        STZ code
        return;
    bad:
        LDA place
        STA code
    }

    // A = the next character, C set; past the end A = 0, C clear
    char()
    {
        LDX place
        DEX
        CPX PStr.Sb
        if (C) { LDA #0 CLC return; }
        LDA PStr.Sb+1, X
        SEC
    }

    // A = 1 past a '-', 0 past a '+' or none
    sign()
    {
        char();
        CMP #'-'
        if (Z) { INC place LDA #1 return; }
        CMP #'+'
        if (Z) { INC place }
        LDA #0
    }

    // the next character is a digit: past it, A = it (0-9), C set; else C clear
    digit()
    {
        char();
        SEC
        SBC #'0'
        CMP #10
        if (C) { CLC return; }
        INC place
        SEC
    }

    // NEXT = NEXT * 10 + each digit while it is under 0x19000000 (later ones only count);
    // power + A for each one kept
    digits()
    {
        STA step
        loop
        {
            digit();
            if (NC) { break; }
            INC count
            LDX ZP.NEXT3
            CPX #0x19
            if (C)
            {
                LDA step
                if (Z) { INC power }
                continue;
            }
            PHA
            LDX #3
            loop
            {
                LDA ZP.NEXT0, X
                STA value, X
                DEX
                if (MI) { break; }
            }
            twice();
            twice();
            CLC
            LDA ZP.NEXT0
            ADC value
            STA ZP.NEXT0
            LDA ZP.NEXT1
            ADC value+1
            STA ZP.NEXT1
            LDA ZP.NEXT2
            ADC value+2
            STA ZP.NEXT2
            LDA ZP.NEXT3
            ADC value+3
            STA ZP.NEXT3
            twice();
            PLA
            CLC
            ADC ZP.NEXT0
            STA ZP.NEXT0
            if (C)
            {
                INC ZP.NEXT1
                if (Z)
                {
                    INC ZP.NEXT2
                    if (Z) { INC ZP.NEXT3 }
                }
            }
            CLC
            LDA power
            ADC step
            STA power
        }
    }

    twice()
    {
        ASL ZP.NEXT0
        ROL ZP.NEXT1
        ROL ZP.NEXT2
        ROL ZP.NEXT3
    }

    // [+|-] digits: power + them (to 99). C clear if there is no digit
    exponent()
    {
        sign();
        PHA
        digit();
        if (NC) { PLA CLC return; }
        loop
        {
            STA step
            digit();
            if (NC) { break; }
            LDX step
            CPX #10
            if (C) { LDA #9 LDX #9 }        // past 99: 99
            CPX #0
            loop
            {
                if (Z) { break; }
                CLC
                ADC #10
                DEX
            }
        }
        PLA
        if (NZ)
        {
            SEC
            LDA #0
            SBC step
            STA step
        }
        CLC
        LDA power
        ADC step
        STA power
        SEC
    }

    // v (its address in TOP) = the value, if there is one
    ValTo()
    {
        LDA code
        if (NZ) { return; }
        LDY #3
        loop
        {
            LDA value, Y
            STA [ZP.TOP0], Y
            DEY
            if (MI) { break; }
        }
    }

    // code (an integer, its address in TOP)
    ValCode()
    {
        LDA code
        STA [ZP.TOP0]
        LDY #1
        LDA #0
        STA [ZP.TOP0], Y
    }
}

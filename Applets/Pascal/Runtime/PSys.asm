unit PSys
{
    // Turbo Pascal 3's Random, FillChar, Move, UpCase, Delay and the screen's ClrScr, ClrEol and
    // GotoXY, for pas's programs (Applets/Pascal/Docs/Pas.md). Uses no unit (ZP is CZP's) and no
    // zero page of its own. On the board this is /usr/include/pas/psys.asm.

    const byte sysPrintChar = 0x24;
    const byte sysTimeDelay = 0x2E;
    const byte sysTimeMillis = 0x30;
    const byte sysLongPrint = 0x3E;

    // ---- random numbers: a 16-bit xorshift (shifts 7, 9, 8), never 0 -------

    const byte[] seed = { 0x35, 0x1C };

    // Randomize: the clock is the seed
    Randomize()
    {
        LDX #sysTimeMillis
        bios();
        LDA ZP.TOP0
        STA seed
        LDA ZP.TOP1
        STA seed+1
        ORA seed
        if (Z) { INC seed }
    }

    // the next number, in seed
    next()
    {
        LDA seed+1                          // x ^= x << 7
        LSR A
        LDA seed
        ROR A
        EOR seed+1
        STA seed+1
        LDA #0
        ROR A
        EOR seed
        STA seed
        LDA seed+1                          // x ^= x >> 9
        LSR A
        EOR seed
        STA seed
        EOR seed+1                          // x ^= x << 8
        STA seed+1
    }

    // Random(n) (n in TOP): TOP = 0 to n - 1: the top 16 bits of a number times n
    Random()
    {
        next();
        LDA seed
        STA ZP.NEXT0
        LDA seed+1
        STA ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDX #16
        loop
        {
            LSR ZP.NEXT1
            ROR ZP.NEXT0
            if (C)
            {
                CLC
                LDA ZP.NEXT2
                ADC ZP.TOP0
                STA ZP.NEXT2
                LDA ZP.NEXT3
                ADC ZP.TOP1
                STA ZP.NEXT3
            }
            ROR ZP.NEXT3
            ROR ZP.NEXT2
            DEX
            if (Z) { break; }
        }
        LDA ZP.NEXT2
        STA ZP.TOP0
        LDA ZP.NEXT3
        STA ZP.TOP1
    }

    // Random alone: TOP = 0 to 32767, a longint (then PReal makes it a real from 0 up to 1)
    Random15()
    {
        next();
        LDA seed
        STA ZP.TOP0
        LDA seed+1
        AND #0x7F
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
    }

    // ---- memory ------------------------------------------------------------

    // FillChar(v, n, x): ACC bytes from IDX = TOP0
    Fill()
    {
        LDY #0
        LDX ZP.ACCH
        LDA ZP.TOP0
        loop
        {
            CPX #0
            if (Z) { break; }
            loop
            {
                STA [ZP.IDXL], Y
                INY
                if (Z) { break; }
            }
            INC ZP.IDXH
            DEX
        }
        loop
        {
            CPY ZP.ACCL
            if (Z) { break; }
            STA [ZP.IDXL], Y
            INY
        }
    }

    // Move(a, b, n): TOP bytes from IDX to ACC; the two may overlap
    MoveBytes()
    {
        LDA ZP.IDXL
        STA ZP.IDYL
        LDA ZP.IDXH
        STA ZP.IDYH
        LDA ZP.ACCL
        STA ZP.IDXL
        LDA ZP.ACCH
        STA ZP.IDXH
        LDA ZP.IDYL                         // from below to above: the last byte first
        CMP ZP.IDXL
        LDA ZP.IDYH
        SBC ZP.IDXH
        LDX ZP.TOP1
        LDY ZP.TOP0
        if (NC)
        {
            TXA
            CLC
            ADC ZP.IDYH
            STA ZP.IDYH
            TXA
            CLC
            ADC ZP.IDXH
            STA ZP.IDXH
            loop
            {
                loop
                {
                    CPY #0
                    if (Z) { break; }
                    DEY
                    LDA [ZP.IDYL], Y
                    STA [ZP.IDXL], Y
                }
                CPX #0
                if (Z) { return; }
                DEX
                DEC ZP.IDYH
                DEC ZP.IDXH
                DEY
                LDA [ZP.IDYL], Y            // (byte 255, then the 255 below it)
                STA [ZP.IDXL], Y
            }
        }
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
        loop
        {
            CPY ZP.TOP0
            if (Z) { break; }
            LDA [ZP.IDYL], Y
            STA [ZP.IDXL], Y
            INY
        }
    }

    // UpCase(c): TOP0 (a char) as a capital
    UpCase()
    {
        LDA ZP.TOP0
        CMP #'a'
        if (NC) { return; }
        CMP #('z' + 1)
        if (C) { return; }
        AND #0xDF
        STA ZP.TOP0
    }

    // Delay(ms): TOP milliseconds (none if it is negative)
    Delay()
    {
        LDA ZP.TOP1
        if (MI) { return; }
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDX #sysTimeDelay
        JMP [ZP.BIOSDISPATCH]
    }

    // ---- the screen (VT100) --------------------------------------------------

    ClrScr()
    {
        LDA #'2'
        sequence();
        LDA #'J'
        char();
        LDA #'H'
        sequence();
    }

    ClrEol()
    {
        LDA #'K'
        sequence();
    }

    // GotoXY(x, y): the column (A) and the row (TOP), both from 1
    GotoXY()
    {
        PHA
        LDA #0x1B
        char();
        LDA #'['
        char();
        LDA ZP.TOP0
        decimal();
        LDA #';'
        char();
        PLA
        decimal();
        LDA #'H'
        char();
    }

    // ESC [ and A
    sequence()
    {
        PHA
        LDA #0x1B
        char();
        LDA #'['
        char();
        PLA
        char();
    }

    // A in decimal
    decimal()
    {
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDX #sysLongPrint
        JMP [ZP.BIOSDISPATCH]
    }

    char()
    {
        LDX #sysPrintChar
        JMP [ZP.BIOSDISPATCH]
    }

    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

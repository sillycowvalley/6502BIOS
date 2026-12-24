unit PReal
{
    // Write(r:w:d) for pas's programs (Applets/Pascal/Docs/Pas.md): a real is IEEE single
    // precision, done by System/Float.asm (on the board /usr/include/system/float.asm).
    // On the board this is /usr/include/pas/preal.asm.

    uses "PRuntime"
    uses "../../System/Float"

    const byte prDecimals = 0x6D;

    // TOP = the longint in TOP as a real (NEXT is kept: it may hold the other operand)
    TopFromLong()
    {
        swap();
        Float.FromLong();
        swap();
    }

    // TOP = Trunc(the real in TOP): its integer part toward zero (the low 16 bits)
    Trunc()
    {
        swap();
        Float.ToLong();
        swap();
    }

    // Random: TOP / 32768 (its exponent less 15; 0 stays 0)
    Fraction()
    {
        LDA ZP.TOP3
        if (Z) { return; }
        SEC
        LDA ZP.TOP2
        SBC #0x80
        STA ZP.TOP2
        LDA ZP.TOP3
        SBC #0x07
        STA ZP.TOP3
    }

    // TOP and NEXT change places
    swap()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            LDY ZP.NEXT0, X
            STA ZP.NEXT0, X
            STY ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }

    // Writes the real in TOP with X decimals (0xFF: none given, 6 written), right-aligned in A
    // characters. The width counts the integer part as its truncation (a value that rounds up
    // to one more digit takes one more character).
    Write()
    {
        STA PRuntime.Width
        CPX #0xFF
        if (Z) { LDX #6 }
        STX prDecimals
        STZ PRuntime.prLength
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        LDA ZP.NEXT3
        if (MI)
        {
            INC PRuntime.prLength           // its '-'
            AND #0x7F
            STA ZP.NEXT3
        }
        LDA ZP.TOP2
        ASL A
        LDA ZP.NEXT3
        ROL A
        CMP #0xFF
        if (Z) { LDA #3 STZ prDecimals }    // inf, nan
        else   { whole(); }
        CLC
        ADC PRuntime.prLength
        LDX prDecimals
        if (NZ)
        {
            SEC                             // the point and the decimals
            ADC prDecimals
        }
        PRuntime.PadTo();
        LDA prDecimals
        Float.Print();
    }

    // A = the digits of NEXT's integer part (NEXT is not negative). One past a longint is divided
    // by ten until it is not; that leaves no error. Keeps TOP
    whole()
    {
        LDA ZP.LastError
        PHA
        loop
        {
            LDX #3
            loop
            {
                LDA ZP.NEXT0, X
                STA PRuntime.prMag0, X
                DEX
                if (MI) { break; }
            }
            Float.ToLong();
            if (C) { break; }
            INC PRuntime.prLength
            LDX #3
            loop
            {
                LDA PRuntime.prMag0, X
                STA ZP.NEXT0, X
                LDA ZP.TOP0, X
                PHA
                LDA ten, X
                STA ZP.TOP0, X
                DEX
                if (MI) { break; }
            }
            Float.Div();
            LDX #0
            loop
            {
                PLA
                STA ZP.TOP0, X
                INX
                CPX #4
                if (Z) { break; }
            }
        }
        PLA
        STA ZP.LastError
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA PRuntime.prMag0, X
            DEX
            if (MI) { break; }
        }
        PRuntime.Digits();
    }

    const byte[] ten = { 0x00, 0x00, 0x20, 0x41 };   // 10.0
}

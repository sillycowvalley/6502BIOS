unit Board
{
    // The statements that reach the board: POKE, CALL, PINS, PINMODE, SLEEP (PEEK( and PINS( are
    // in Eval), and AUTO. The number after the word is in Basic.opA.

    // POKE address, value: value 0 to 255 (else *** >255 ERR) into that byte. An address
    // above 32767 is written as a negative number, as on the Apple II: -1 is 0xFFFF.
    Poke()
    {
        second();
        Strings.AsByte();
        STA [Basic.opB]
    }

    // CALL address: runs the machine code there, which returns with RTS.
    Call()
    {
        PHY
        callIt();
        PLY
    }

    callIt()
    {
        JMP [Basic.opA]
    }

    // , expression: Basic.opB is what was in opA, and opA the expression
    second()
    {
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        INY                                 // ','
        Eval.Expression();
        PLA
        STA Basic.opBH
        PLA
        STA Basic.opBL
    }

    // PINS mask, bits: each pin (0 to 15) whose bit is set in mask is written its bit of bits.
    // PINMODE mask, outputs: each pin in mask is made an output (its bit set) or an input.
    // Pins the BIOS keeps (the I2C pins 8 and 9 as outputs, 15) are left as they are.
    Pins()
    {
        LDA # SysCall.PinWrite
        each();
    }

    PinMode()
    {
        LDA # SysCall.PinMode
        each();
    }

    // Input: A = the system call for each pin
    each()
    {
        STA Basic.pinCall
        second();
        PHY
        STZ Basic.pin
        loop
        {
            LDY #0                          // the bits' next bit
            LSR Basic.opAH
            ROR Basic.opAL
            if (C) { INY }
            LSR Basic.opBH                  // the mask's
            ROR Basic.opBL
            if (C)
            {
                LDX Basic.pinCall
                LDA Basic.pin
                Console.System();
            }
            INC Basic.pin
            if (BBS4, Basic.pin) { break; }
        }
        PLY
    }

    // SLEEP n: waits n hundredths of a second (0 to 32767; below 0 is *** RANGE ERR).
    Sleep()
    {
        LDA Basic.opAH
        if (MI) { Console.RangeError(); return; }
        STA ZP.TOP1
        LDA Basic.opAL
        STA ZP.TOP0
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDA #10                             // n milliseconds, ten times
        loop
        {
            PHA
            LDX # SysCall.TimeDelay         // leaves ZP.TOP as it was
            Console.System();
            PLA
            DEC A
            if (Z) { break; }
        }
    }

    // AUTO n [, step]: the prompt becomes the next line's number (n, then every step; 10
    // without one), and what is typed is that line. MAN or Ctrl+C ends it.
    Auto()
    {
        LDA Basic.opAL
        STA Basic.autoLineL
        LDA Basic.opAH
        if (MI) { Console.RangeError(); return; }
        STA Basic.autoLineH
        LDA #10
        Eval.Byte();
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INY
            Eval.Expression();
            LDA Basic.opAH
            if (MI) { Console.RangeError(); return; }
            ORA Basic.opAL
            if (Z) { Console.RangeError(); return; }
        }
        LDA Basic.opAL
        STA Basic.autoStepL
        LDA Basic.opAH
        STA Basic.autoStepH
    }
}

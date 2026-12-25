unit Board
{
    // The statements that reach the board: POKE, CALL, PINS, PINMODE, SLEEP (PEEK( and PINS( are
    // in Eval), and AUTO.

    // POKE address, value: value 0 to 255 (else *** >255 ERR) into that byte. An address
    // above 32767 is written as a negative number, as on the Apple II: -1 is 0xFFFF.
    Poke()
    {
        two();
        LDA Basic.opAH
        if (NZ) { Console.Over255Error(); }
        LDA Basic.opAL
        STA [Basic.opB]
    }

    // CALL address: runs the machine code there, which returns with RTS.
    Call()
    {
        Eval.Expression();
        PHY
        callIt();
        PLY
    }

    callIt()
    {
        JMP [Basic.opA]
    }

    // expression, expression: Basic.opB and Basic.opA
    two()
    {
        Eval.Expression();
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
        PHA
        two();
        PLA
        STA Basic.pinCall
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
                system();
            }
            INC Basic.pin
            if (BBS4, Basic.pin) { break; }
        }
        PLY
        STZ ZP.LastError
    }

    system()
    {
        JMP [ZP.BIOSDISPATCH]
    }

    // SLEEP n: waits n hundredths of a second (0 to 32767; below 0 is *** RANGE ERR).
    Sleep()
    {
        positive();
        STA ZP.TOP1
        LDA Basic.opAL
        STA ZP.TOP0
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDX #10                             // n milliseconds, ten times
        loop
        {
            PHX
            Time.Delay();                   // leaves ZP.TOP as it was
            PLX
            DEX
            if (Z) { break; }
        }
    }

    // An expression, *** RANGE ERR below 0. Output: Basic.opA, A = its high byte
    positive()
    {
        Eval.Expression();
        LDA Basic.opAH
        if (MI) { Console.RangeError(); }
    }

    // AUTO n [, step]: the prompt becomes the next line's number (n, then every step; 10
    // without one), and what is typed is that line. MAN or Ctrl+C ends it.
    Auto()
    {
        positive();
        STA Basic.autoLineH
        LDA Basic.opAL
        STA Basic.autoLineL
        LDA #10
        STA Basic.opAL
        STZ Basic.opAH
        CPX # Basic.Token.Comma
        if (Z)
        {
            INY
            positive();
            ORA Basic.opAL
            if (Z) { Console.RangeError(); }
        }
        LDA Basic.opAL
        STA Basic.autoStepL
        LDA Basic.opAH
        STA Basic.autoStepH
    }
}

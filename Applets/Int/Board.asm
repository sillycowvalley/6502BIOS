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
        STA [Basic.lineNo]
    }

    // CALL address: runs the machine code there, which returns with RTS.
    Call()
    {
        TYA
        PHA
        callIt();
        PLY
    }

    callIt()
    {
        JMP [Basic.opA]
    }

    // , expression: Basic.lineNo = the number before it, and Basic.opA = the expression
    second()
    {
        LDX # Basic.lineNoL
        Store.Set();
        Eval.Next();                        // ','
    }

    // PINS mask, bits: each pin (0 to 15) whose bit is set in mask is written its bit of bits.
    // PINMODE mask, outputs: each pin in mask is made an output (its bit set) or an input.
    // Pins the BIOS keeps (the I2C pins 8 and 9 as outputs, 15) are left as they are.
    // Input: X = the BIOS call for each pin: 2 * the token
    Pins()
    {
        STX Basic.pinCall
        second();
        PHY
        LDA #15
        STA Basic.pin
        loop
        {
            LDY #0                          // the bits' next bit, from the highest
            ASL Basic.opAL
            ROL Basic.opAH
            if (C) { INY }
            ASL Basic.lineNoL               // the mask's
            ROL Basic.lineNoH
            if (C)
            {
                LDX Basic.pinCall
                LDA Basic.pin
                Console.System();
            }
            DEC Basic.pin
            if (MI) { break; }
        }
        PLY
    }

    // SLEEP n: waits n hundredths of a second (0 to 32767; below 0 is *** RANGE ERR).
    Sleep()
    {
        LDX # ZP.TOP0
        Store.Set();
        if (MI) { Console.RangeError(); return; }
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDA #10                             // n milliseconds, ten times
        STA Basic.pin
        loop
        {
            LDX # SysCall.TimeDelay         // leaves ZP.TOP as it was
            Console.System();
            DEC Basic.pin
            if (Z) { break; }
        }
    }

    // AUTO n [, step]: the prompt becomes the next line's number (n, then every step; 10
    // without one), and what is typed is that line. MAN or Ctrl+C ends it.
    Auto()
    {
        LDX # Basic.autoLineL
        Store.SetLine();
        if (PL) { Console.RangeError(); return; }
        LDA #10
        Eval.Byte();
        Eval.Another();
        LDX # Basic.autoStepL
        Store.Set();
    }
}

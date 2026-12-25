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
        LDX Basic.lineNoH                   // zero page is the BIOS's and int's, but for the VIA: it stays as it is
        if (Z)
        {
            LDX Basic.lineNoL
            CPX #0xF0
            if (NC) { return; }
        }
#ifdef APPLE_IO
        CPX # Basic.appleIO                 // POKE -16368,0: the key has been read
        if (Z) { STA Basic.key return; }
#endif
        STA [Basic.lineNo]
    }

    // CALL address: runs the machine code there, which returns with RTS. The Apple's monitor was where
    // the BIOS is, and programs' own routines often in what is the BIOS's zero page: a CALL there does nothing.
    // (With APPLE_IO, CALL -936 clears the screen.)
    Call()
    {
#ifdef APPLE_IO
        LDA Basic.opAL
        CMP #0x58
        if (Z)
        {
            LDX Basic.opAH
            CPX #0xFC
            if (Z)
            {
                LDA #0x1B                   // ESC c
                Console.Char();
                LDA #'c'
                Console.Char();
                STZ Basic.column
                return;
            }
        }
#endif
        LDX Basic.opAH                      // (page 0, and the BIOS from 0xE000)
        DEX
        CPX #0xDF
        if (C) { return; }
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
            if (BBS0, ZP.FLAGS) { break; }  // Ctrl+C: Interp.Run sees it too
            DEC Basic.pin
            if (Z) { break; }
        }
    }

    // AUTO n [, step]: the prompt becomes the next line's number (n, then every step; 10
    // without one), and what is typed is that line. MAN or Ctrl+C ends it.
    Auto()
    {
        LDX # Basic.autoLineL
        LDA Basic.opAH
        if (MI) { Console.RangeError(); return; }
        Store.Set();                        // (it is not on yet: there may be an error in the step)
        LDA #10
        Eval.Byte();
        Eval.Another();
        LDX # Basic.autoStepL
        Store.Set();
        SMB7 Basic.autoLineH
    }
}

unit Board
{
    // The statements that reach the board and the workspace: POKE, CALL (PEEK( and PINS( are
    // in Eval), PINS, PINMODE, SLEEP, AUTO, MAN, DEL, HIMEM:, LOMEM:.

    // POKE address, value: value 0 to 255 (else *** >255 ERR) into that byte. An address
    // above 32767 is written as a negative number, as on the Apple II: -1 is 0xFFFF.
    Poke()
    {
        Eval.Expression();
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        INC Basic.tp                        // ','
        Eval.Expression();
        LDA Basic.opAH
        if (NZ) { Strings.Error255(); }
        PLA
        STA Basic.opBH
        PLA
        STA Basic.opBL
        LDA Basic.opAL
        STA [Basic.opB]
    }

    // CALL address: runs the machine code there, which returns with RTS.
    Call()
    {
        Eval.Expression();
        LDA Basic.opAL
        STA Basic.vectorL
        LDA Basic.opAH
        STA Basic.vectorH
        callIt();
    }

    callIt() noopt
    {
        JMP [Basic.vector]
    }

    // PINS mask, bits: each pin (0 to 15) whose bit is set in mask is written its bit of bits.
    // PINMODE mask, outputs: each pin in mask is made an output (its bit set) or an input.
    // Pins the BIOS keeps (the I2C pins 8 and 9 as outputs, 15) are left as they are.
    Pins()
    {
        twoWords();
        STZ Basic.temp                      // pin 0
        loop
        {
            LSR Basic.opBH                  // the mask's next bit
            ROR Basic.opBL
            if (C)
            {
                LDY #0
                LDA Basic.opAL
                AND #1
                if (NZ) { INY }
                LDA Basic.temp
                GPIO.PinWrite();
            }
            nextPin();
            if (Z) { break; }
        }
        STZ ZP.LastError
    }

    PinMode()
    {
        twoWords();
        STZ Basic.temp
        loop
        {
            LSR Basic.opBH
            ROR Basic.opBL
            if (C)
            {
                LDY #0
                LDA Basic.opAL
                AND #1
                if (NZ) { INY }
                LDA Basic.temp
                GPIO.PinMode();
            }
            nextPin();
            if (Z) { break; }
        }
        STZ ZP.LastError
    }

    // mask in b, bits in a.
    twoWords()
    {
        Eval.Expression();
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        INC Basic.tp                        // ','
        Eval.Expression();
        PLA
        STA Basic.opBH
        PLA
        STA Basic.opBL
    }

    // The bits' next bit, and the next pin. Output: Z set after pin 15
    nextPin()
    {
        LSR Basic.opAH
        ROR Basic.opAL
        INC Basic.temp
        LDA Basic.temp
        CMP #16
    }

    // SLEEP n: waits n hundredths of a second (0 to 32767; below 0 is *** RANGE ERR).
    Sleep()
    {
        Eval.Expression();
        LDA Basic.opAH
        if (MI) { Vars.RangeError(); }
        LDA Basic.opAL                      // milliseconds: n * 10 = n * 8 + n * 2
        STA ZP.TOP0
        LDA Basic.opAH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        ASL ZP.TOP0                         // * 2
        ROL ZP.TOP1
        ROL ZP.TOP2
        LDA ZP.TOP0
        STA Basic.opBL
        LDA ZP.TOP1
        STA Basic.opBH
        LDA ZP.TOP2
        STA Basic.temp
        ASL ZP.TOP0                         // * 8
        ROL ZP.TOP1
        ROL ZP.TOP2
        ASL ZP.TOP0
        ROL ZP.TOP1
        ROL ZP.TOP2
        CLC
        LDA ZP.TOP0
        ADC Basic.opBL
        STA ZP.TOP0
        LDA ZP.TOP1
        ADC Basic.opBH
        STA ZP.TOP1
        LDA ZP.TOP2
        ADC Basic.temp
        STA ZP.TOP2
        Time.Delay();
    }

    // ---- AUTO, MAN, DEL ----------------------------------------------------------------------

    // AUTO n [, step]: the prompt becomes the next line's number (n, then every step; 10
    // without one), and what is typed is that line. MAN or Ctrl+C ends it.
    Auto()
    {
        Eval.Expression();
        LDA Basic.opAH
        if (MI) { Vars.RangeError(); }
        LDA Basic.opAL
        STA Basic.autoLineL
        LDA Basic.opAH
        STA Basic.autoLineH
        LDA #10
        STA Basic.autoStepL
        STZ Basic.autoStepH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INC Basic.tp
            Eval.Expression();
            LDA Basic.opAH
            if (MI) { Vars.RangeError(); }
            ORA Basic.opAL
            if (Z) { Vars.RangeError(); }
            LDA Basic.opAL
            STA Basic.autoStepL
            LDA Basic.opAH
            STA Basic.autoStepH
        }
        LDA #1
        STA Basic.autoOn
    }

    Man()
    {
        STZ Basic.autoOn
    }

    // One line under AUTO: "100 " is the prompt.
    AutoLine()
    {
        LDA Basic.autoLineL
        STA Basic.numL
        LDA Basic.autoLineH
        STA Basic.numH
        Console.Number();
        Console.Space();
        Console.ReadLine();
        LDA Basic.flags
        AND # Basic.Flags.Break
        if (NZ)
        {
            STZ Basic.autoOn                // Ctrl+C ends it
            return;
        }
        LDA Basic.flags
        AND #(~Basic.Flags.Exit & 0xFF)     // Ctrl+D is only an empty line
        STA Basic.flags
        LDA Basic.inLen
        if (Z) { return; }
        Tokens.Tokenize();
        LDA [Basic.tokBuf]
        CMP #4
        if (Z) { return; }                  // nothing on it
        LDY #3
        LDA [Basic.tokBuf], Y
        CMP # Basic.Token.Man
        if (Z)
        {
            INY
            LDA [Basic.tokBuf], Y
            CMP # Basic.Token.EOL
            if (Z)
            {
                STZ Basic.autoOn
                return;
            }
        }
        LDA Basic.flags
        AND # Basic.Flags.Numbered
        if (Z)                              // the line is the next number's
        {
            LDY #1
            LDA Basic.autoLineL
            STA [Basic.tokBuf], Y
            STA Basic.lineNoL
            INY
            LDA Basic.autoLineH
            STA [Basic.tokBuf], Y
            STA Basic.lineNoH
        }
        Store.Enter();
        CLC                                 // the next number; past 32767, AUTO ends
        LDA Basic.autoLineL
        ADC Basic.autoStepL
        STA Basic.autoLineL
        LDA Basic.autoLineH
        ADC Basic.autoStepH
        STA Basic.autoLineH
        if (MI) { STZ Basic.autoOn }
    }

    // DEL n [, m]: deletes line n, or lines n to m.
    Del()
    {
        Eval.Expression();
        LDA Basic.opAL
        STA Basic.listFromL
        STA Basic.listToL
        LDA Basic.opAH
        STA Basic.listFromH
        STA Basic.listToH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INC Basic.tp
            Eval.Expression();
            LDA Basic.opAL
            STA Basic.listToL
            LDA Basic.opAH
            STA Basic.listToH
        }
        LDA Basic.lpL                       // the running record: DEL may run from a line
        PHA
        LDA Basic.lpH
        PHA
        loop                                // the first line from n on, while it is <= m
        {
            LDA Basic.listFromL
            STA Basic.lineNoL
            LDA Basic.listFromH
            STA Basic.lineNoH
            Store.Find();
            Store.AtEnd();
            if (Z) { break; }
            LDA Basic.listToL
            LDY #1
            CMP [Basic.lp], Y
            LDA Basic.listToH
            INY
            SBC [Basic.lp], Y
            if (NC) { break; }              // past m
            Store.DeleteAt();
        }
        PLA
        STA Basic.lpH
        PLA
        STA Basic.lpL
        STZ Basic.contValid
    }

    // ---- HIMEM:, LOMEM: ------------------------------------------------------------------------

    // HIMEM: address: the program's end. The program is emptied. *** MEM FULL ERR past the
    // workspace's top, or at or below the variables' end.
    Himem()
    {
        Eval.Expression();
        LDA Basic.Claim + 2                 // top >= address
        CMP Basic.opAL
        LDA Basic.Claim + 3
        SBC Basic.opAH
        if (NC) { Console.MemFullError(); }
        LDA Basic.varEndL                   // VAREND < address
        CMP Basic.opAL
        LDA Basic.varEndH
        SBC Basic.opAH
        if (C) { Console.MemFullError(); }
        LDA Basic.opAL
        STA Basic.himemL
        LDA Basic.opAH
        STA Basic.himemH
        LDA Basic.varEndL                   // New forgets the variables too: they stay
        PHA
        LDA Basic.varEndH
        PHA
        Store.New();
        PLA
        STA Basic.varEndH
        PLA
        STA Basic.varEndL
        Console.Stop();
    }

    // LOMEM: address: the variables' start. The variables are forgotten. *** MEM FULL ERR
    // below the workspace's bottom, or at or above the program's start.
    Lomem()
    {
        Eval.Expression();
        LDA Basic.opAL                      // address >= bottom
        CMP Basic.Claim
        LDA Basic.opAH
        SBC Basic.Claim + 1
        if (NC) { Console.MemFullError(); }
        LDA Basic.opAL                      // address < PP
        CMP Basic.ppL
        LDA Basic.opAH
        SBC Basic.ppH
        if (C) { Console.MemFullError(); }
        LDA Basic.opAL
        STA Basic.lomemL
        LDA Basic.opAH
        STA Basic.lomemH
        Vars.Clear();
        Console.Stop();
    }
}

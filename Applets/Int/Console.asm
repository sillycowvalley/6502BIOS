unit Console
{
    // The console: characters, numbers, words, the line reader, and the errors, which end what
    // is running and go back to the prompt.

    // ---- Output -------------------------------------------------------------------------------

    // Sends a character to the console, or to the file SAVE is writing.
    // Input:  A = character
    // Preserves: X, Y
    Char()
    {
        PHX
        STA Basic.ch
        if (BBS0, Basic.flags)              // SAVE: one byte, from zero page
        {
            LDA # Basic.ch
            STA File.SectorSourceL
            STZ File.SectorSourceH
            LDA #1
            STA File.TransferLengthL
            STZ File.TransferLengthH
            File.AppendStream();
            if (NC) { Disk.Error(); }
        }
        else
        {
            Print.Char();
        }
        INC Basic.column
        LDA Basic.ch
        CMP #' '
        if (NC) { STZ Basic.column }        // a new line (or the bell after one)
        PLX
    }

    NewLine()
    {
        LDA #0x0A
        Char();
    }

    Space()
    {
        LDA #' '
        Char();
    }

    // Prints Basic.opA as a signed number, with no blanks. Preserves: Y
    SignedNumber()
    {
        LDA Basic.opAH
        if (MI)
        {
            LDA #'-'
            Char();
            Eval.Negate();
        }
        LDX Basic.opAL
        LDA Basic.opAH
        Number();
    }

    // Prints a number, 0-65535, right-aligned in Basic.pad columns.
    // Input: X = low, A = high. Preserves: Y. Munts: opA, opB, temp
    Number()
    {
        STX Basic.opBL
        STA Basic.opBH
        LDX #10
        STX Basic.opAL
        STZ Basic.opAH
        LDX #0                              // digits
        loop
        {
            PHX
            Eval.Divide();
            PLX
            LDA Basic.restL
            ORA #'0'
            PHA                             // the last digit first
            INX
            LDA Basic.opBL
            ORA Basic.opBH
            if (Z) { break; }
        }
        STX Basic.temp
        loop
        {
            CPX Basic.pad
            if (C) { break; }
            Space();
            INX
        }
        loop
        {
            PLA
            Char();
            DEC Basic.temp
            if (Z) { break; }
        }
    }

    // Prints word X of Basic.Words. Preserves: Y
    Word()
    {
        Tokens.First();
        Seek();
        Rest();
    }

    // Finds the Xth word from Basic.kw. Output: Basic.kw at its first character, A = it
    Seek()
    {
        loop
        {
            DEX
            if (Z) { break; }
            loop
            {
                Tokens.Next();
                if (MI) { break; }
            }
        }
        loop                                // past the codes of the word before
        {
            Tokens.Next();
            CMP #' '
            if (C) { break; }
        }
    }

    // Prints the word from Basic.kw on. Input: A = its first character
    Rest()
    {
        loop
        {
            PHA
            AND #0x7F
            Char();
            PLA
            if (MI) { break; }
            Tokens.Next();
        }
    }

    // Prints the number of the line at Basic.lp. Preserves: Y
    LineNumber()
    {
        PHY
        LDY #1
        LDA [Basic.lp], Y
        TAX
        INY
        LDA [Basic.lp], Y
        AND #0x7F
        PLY
        Number();
    }

    // ---- The end of a run ----------------------------------------------------------------------

    // Each reports its error and goes back to the prompt.
    SyntaxError()  { LDX # Basic.Message.Syntax  Error(); }
    Range32Error() { LDX # Basic.Message.Range32 Error(); }
    RangeError()   { LDX # Basic.Message.Range   Error(); }
    StringError()  { LDX # Basic.Message.String  Error(); }
    Over255Error() { LDX # Basic.Message.Over255 Error(); }
    MemFullError() { LDX # Basic.Message.MemFull Error(); }
    TooLongError() { LDX # Basic.Message.TooLong Error(); }

    // Reports "*** <message> ERR" and a bell where the line is (after TRACE's "#210 " it reads
    // "#210 *** >32767 ERR"), then goes back to the prompt.
    // Input:  X = the message
    Error()
    {
        PHX
        RMB0 Basic.flags                    // an error during SAVE goes to the console
        if (BBS2, Basic.flags)              // the line is not kept: nor the names it made
        {
            LDX #2
            loop
            {
                LDA Basic.oldNpL, X
                STA Basic.npL, X
                DEX
                if (MI) { break; }
            }
        }
        if (BBS1, Basic.flags)              // LOAD: the line it could not take
        {
            LDX #0
            loop
            {
                LDA Basic.InBuf, X
                if (Z) { break; }
                Char();
                INX
            }
            NewLine();
        }
        LDX # Basic.Message.Stars
        Word();
        PLX
        Word();
        LDX # Basic.Message.Err
        Word();
        NewLine();
        LDA #0x07                           // the bell
        Char();
        Interp.Ready();
    }

    // ---- The line reader ------------------------------------------------------------------------

    // Reads a line into InBuf in upper case, echoing it so, as the Apple II showed it: up to
    // 127 characters, then a 0. Backspace or Delete removes a character, Ctrl+C abandons the
    // line, Ctrl+D on an empty line ends it.
    // Output: Basic.lastKey = what ended it (3: Ctrl+C, 4: Ctrl+D). Preserves: Y
    ReadLine()
    {
        LDX #0
        loop
        {
            STZ Basic.InBuf, X
            STX Basic.scan
            Serial.WaitForChar();
            CMP #0x0A
            if (Z)
            {
                LDA Basic.lastKey
                CMP #0x0D
                if (Z)                      // the LF of a CR LF
                {
                    STZ Basic.lastKey
                    LDX Basic.scan
                    continue;
                }
                LDA #0x0D
            }
            STA Basic.lastKey
            LDX Basic.scan
            switch (A)
            {
                case 0x0D:
                {
                    break;
                }
                case 0x03:
                {
                    STZ Basic.InBuf         // abandon the line
                    break;
                }
                case 0x04:
                {
                    TXA
                    if (Z) { return; }
                }
                case 0x08:
                case 0x7F:
                {
                    TXA
                    if (NZ)
                    {
                        DEX
                        LDA #0x08
                        Char();
                        Space();
                        LDA #0x08
                        Char();
                    }
                }
                case 0x1B:                  // an arrow key ...: ESC [ ... final, or ESC O final
                {
                    Serial.WaitForChar();
                    ORA #0x14               // '[' and 'O' are 0x5F now
                    CMP #0x5F
                    if (Z)
                    {
                        loop
                        {
                            Serial.WaitForChar();
                            CMP #0x40
                            if (C) { break; }
                        }
                    }
                    LDX Basic.scan
                }
                default:
                {
                    Keep();
                    if (C) { Char(); }
                }
            }
        }
        NewLine();
    }

    // Puts a character in InBuf at X, in upper case, if there is room and it is not a control
    // character; X moves on. Output: C set and A = the character kept, or C clear
    Keep()
    {
        CMP #' '
        if (NC) { return; }
        CMP #0x7F
        if (C) { CLC return; }
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC) { AND #0xDF }
        }
        CPX # Basic.maxLine
        if (C) { CLC return; }
        STA Basic.InBuf, X
        INX
        SEC
    }
}

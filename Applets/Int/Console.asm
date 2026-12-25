unit Console
{
    // The console: characters, numbers, words, the line reader, and the errors, which end what
    // is running and go back to the prompt.

    // A BIOS call. Input: X = its number (SysCall), the rest as the call wants. Preserves: Y
    System()
    {
        JMP [ZP.BIOSDISPATCH]
    }

    // ---- Output -------------------------------------------------------------------------------

    // Sends a character to the console, or to the file SAVE is writing.
    // Input:  A = character (its bit 7 does not count)
    // Preserves: X, Y
    Char()
    {
        PHX
        AND #0x7F
        if (BBS0, Basic.flags)              // SAVE: one byte, from zero page
        {
            STA Basic.ch
            LDA # Basic.ch
            STA File.SectorSourceL
            STZ File.SectorSourceH
            LDA #1
            STA File.TransferLengthL
            STZ File.TransferLengthH
            LDX # SysCall.FileAppendStream
            System();
            if (NC) { Disk.Error(); return; }
        }
        else
        {
            LDX # SysCall.SerialWriteChar   // keeps A
            System();
        }
        INC Basic.column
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
    // Input: X = low, A = high. Preserves: Y. Munts: opA, opB, temp2
    Number()
    {
        STX Basic.opBL
        STA Basic.opBH
        LDA #10
        STA Basic.opAL
        STZ Basic.opAH
        STZ Basic.temp2                     // digits
        loop
        {
            Eval.Divide();                  // A = the remainder: the last digit first
            ORA #'0'
            PHA
            INC Basic.temp2
            LDA Basic.opBL
            ORA Basic.opBH
            if (Z) { break; }
        }
        LDX Basic.temp2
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
            DEC Basic.temp2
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

    // Finds the Xth word (from 1) from Basic.kw. Output: Basic.kw at its first character, A = it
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

    // Prints the word from Basic.kw on. Input: A = its first character. Output: A = its last,
    // with bit 7 set
    Rest()
    {
        loop
        {
            PHA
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

    // ---- Errors --------------------------------------------------------------------------------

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
        LDA Basic.oldNames                  // a line not kept: nor are the names it made
        STA Basic.names
        RMB0 Basic.flags                    // an error during SAVE goes to the console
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
        Interp.Ready();
    }

    // ---- The line reader ------------------------------------------------------------------------

    // Output: A = the next key
    key()
    {
        LDX # SysCall.SerialWaitForChar
        System();
    }

    // Reads a line into InBuf in upper case, echoing it so, as the Apple II showed it: up to
    // 127 characters, then a 0. Backspace or Delete removes a character, Ctrl+C abandons the
    // line, Ctrl+D on an empty line ends it.
    // Output: X = its length; Basic.lastKey = what ended it (3: Ctrl+C, 4: Ctrl+D). Preserves: Y
    ReadLine()
    {
        LDX #0
        loop
        {
            STZ Basic.InBuf, X
            STX Basic.scan
            key();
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
                    key();
                    ORA #0x14               // '[' and 'O' are 0x5F now
                    CMP #0x5F
                    if (Z)
                    {
                        loop
                        {
                            key();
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

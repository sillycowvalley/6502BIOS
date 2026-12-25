unit Console
{
    // The console: characters, numbers, words, the line reader, and the errors, which end what
    // is running and go back to the prompt.

    // A BIOS call. Input: X = its number (SysCall), the rest as the call wants. Preserves: Y. Munts: X
    System()
    {
        JMP [ZP.BIOSDISPATCH]
    }

    // ---- Output -------------------------------------------------------------------------------

    // Sends a character to the console, or to the file SAVE is writing.
    // Input:  A = character (its bit 7 does not count)
    // Preserves: Y. Munts: X
    Char()
    {
        AND #0x7F
        STA Basic.ch
        INC Basic.column
        CMP #' '
        if (NC) { STZ Basic.column }        // a new line (or the bell after one)
        LDX # SysCall.SerialWriteChar
        if (BBS7, Basic.saving)             // SAVE: one byte, from zero page
        {
            LDX Basic.column
            CPX #(Basic.maxLine + 1)
            if (C)                          // LOAD could not take the line
            {
                LSR Basic.saving            // (off)
                TooLongError();
                return;
            }
            LDX #0                          // (a full disk: EndSave says so)
            STX File.SectorSourceH
            STX File.TransferLengthH
            INX
            STX File.TransferLengthL
            LDA # Basic.ch
            STA File.SectorSourceL
            LDX # SysCall.FileAppendStream
        }
        System();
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

    // Prints the number at Basic.lp, Y. Output: Y past it
    NumberAt()
    {
        LDA [Basic.lp], Y
        TAX
        INY
        LDA [Basic.lp], Y
        INY
        Number();
    }

    // Prints a number, 0-32767 (bit 15 does not count), right-aligned in Basic.pad columns.
    // Input: X = low, A = high. Output: pad = 0. Preserves: Y. Munts: opA, opB
    Number()
    {
        STX Basic.opBL
        AND #0x7F
        STA Basic.opBH
        LDA #10
        Eval.Byte();
        LDA #0                              // it ends the digits
        PHA
        loop
        {
            Eval.Divide();                  // the remainder: the last digit first
            LDA Basic.restL
            ORA #'0'
            PHA
            DEC Basic.pad
            TXA                             // (opBH)
            ORA Basic.opBL
            if (Z) { break; }
        }
        loop
        {
            DEC Basic.pad
            if (MI) { break; }
            Space();
        }
        loop
        {
            PLA
            if (Z) { break; }
            Char();
        }
        STA Basic.pad                       // 0 for the next
    }

    // Prints word X of Basic.Words. Munts: Y
    Word()
    {
        Seek();
        Rest();
    }

    // Finds word X of Basic.Words. Output: Basic.kw at its first character, A = it. Munts: Y
    Seek()
    {
        Tokens.First();
        Skip();
        Tokens.Letter();
    }

    // Moves Basic.kw past X - 1 words, or names: to the last one's last character. Munts: Y
    Skip()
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
    }

    // Prints the name whose first character is after Basic.kw. Munts: Y
    Name()
    {
        Tokens.Next();
        Rest();
    }

    // Prints the word from Basic.kw on. Input: A = its first character. Output: A = its last,
    // with bit 7 set. Munts: Y
    Rest()
    {
        PHA
        Char();
        PLA
        if (PL) { Name(); return; }
    }

    // Prints the number of the line at Basic.lp. Preserves: Y
    LineNumber()
    {
        PHY
        LDY #1
        NumberAt();
        PLY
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
    // "#210 *** >32767 ERR"), and "STOPPED AT <line>" if a program is running, then goes back to
    // the prompt.
    // Input:  X = the message
    Error()
    {
        STX Basic.quote
        ASL Basic.loading
        if (C)                              // LOAD: it ends here, at the line it could not take
        {
            LDX # SysCall.PrintString       // the line: ZP.STR is InBuf from Disk.Name on
            System();
            NewLine();
            Store.Unlink();                 // (Basic.lp is the end: no STOPPED AT)
        }
        LDX # Basic.Message.Stars
        JMP tell
    }

    // As Error, for "*** BAD <word> ERR". Input: X = the word
    Bad()
    {
        STX Basic.quote
        LDX # Basic.Message.Bad
        JMP tell
    }

    // Input: X = the first word, Basic.quote = the second
    tell()
    {
        words();
        Flow.StoppedAt();
    }

    // Prints "*** <message> ERR" and a bell. Input: X = the message
    Report()
    {
        STX Basic.quote
        LDX # Basic.Message.Stars
        words();
    }

    words()
    {
        Word();
        LDX Basic.quote
        Word();
        LDX # Basic.Message.Err
        Word();
    }

    // ---- The line reader ------------------------------------------------------------------------

    // Output: A = the next key
    key()
    {
        LDX # SysCall.SerialWaitForChar
        System();
    }

    // Reads a line into InBuf in upper case, echoing it so, as the Apple II showed it: up to
    // Basic.maxLine characters, then a 0. Backspace or Delete removes a character, Ctrl+C abandons the
    // line, Ctrl+D on an empty line leaves int.
    // Output: X = its length, Basic.scan = 0; Z set if Ctrl+C ended it.
    // Preserves: Y
    ReadLine()
    {
        STZ Basic.scan
        loop
        {
            key();
            CMP #0x0D
            if (Z) { break; }
            CMP #0x03
            if (Z) { break; }
            typed();
        }
        PHA
        NewLine();
        End();
        CPX # Basic.maxLine                 // more may have been typed
        if (C) { TooLongError(); return; }
        PLA
        CMP #0x03
    }

    // Ends the line in InBuf at Basic.scan. Output: X = its length; Basic.scan = 0
    End()
    {
        LDX Basic.scan
        STZ Basic.InBuf, X
        STZ Basic.scan
    }

    // Takes a key that does not end the line. Input: A = it
    typed()
    {
        switch (A)
        {
            case 0x1B:                      // an arrow key ...: ESC [ ... final, or ESC O final
            {
                key();
                loop
                {
                    key();
                    CMP #0x40
                    if (C) { break; }
                }
            }
            case 0x04:
            {
                LDX Basic.scan
                if (Z) { Interp.Leave(); }
            }
            case 0x08:
            case 0x7F:
            {
                LDX Basic.scan
                if (Z) { return; }
                DEC Basic.scan
                back();
                Space();
                back();
            }
            default:
            {
                Keep();
            }
        }
    }

    back()
    {
        LDA #0x08
        Char();
    }

    // Puts a character in InBuf at Basic.scan, in upper case, and echoes it (LOAD does not). A
    // control character is ignored. If there is no room for it, the bell rings. Input: A. Output, in
    // LOAD: C set if there was no room. Preserves: Y
    Keep()
    {
        CMP #'{'                            // (not { | } ~)
        if (NC)
        {
            CMP #0x60
            if (C) { AND #0x5F }
        }
        CMP #' '
        if (NC) { return; }
        LDX Basic.scan
        CPX # Basic.maxLine
        if (C)
        {
            LDA #0x07                       // the bell
        }
        else
        {
            STA Basic.InBuf, X
            INC Basic.scan
        }
        if (BBS7, Basic.loading) { return; }
        Char();
    }
}

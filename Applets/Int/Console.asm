unit Console
{
    // The console: the line reader, output (to the console, or to the file SAVE is writing),
    // numbers, and the error report that ends a statement and goes back to the prompt.

    // ---- Unwinding ----------------------------------------------------------------------------

    // Runs the method in Basic.vector. An error (Console.Error) or a stop (Console.Stop)
    // anywhere inside it comes back here, with the stack as it was.
    // Input:  Basic.vector = the method
    // Munts:  everything
    Protect() noopt
    {
        TSX
        STX Basic.savedSP
        JMP [Basic.vector]
    }

    // Leaves whatever is running and returns from Console.Protect.
    Stop() noopt
    {
        STZ Basic.vsp                       // the evaluator's stacks: empty
        STZ Basic.osp
        LDA Basic.flags
        AND #(~(Basic.Flags.Running | Basic.Flags.ToFile | Basic.Flags.Loading) & 0xFF)
        STA Basic.flags
        LDX Basic.savedSP
        TXS
    }

    // Reports "*** <message> ERR" and a bell, then Console.Stop. Where the line is: after
    // TRACE's "#210 " it reads "#210 *** >32767 ERR".
    // Input:  A = message low, Y = message high
    Error()
    {
        PHA
        PHY
        LDA Basic.flags
        AND #(~Basic.Flags.ToFile & 0xFF)       // an error during SAVE goes to the console
        STA Basic.flags
        STZ ZP.LastError
        LDA Basic.flags
        AND # Basic.Flags.Loading
        if (NZ)                             // LOAD: the line it could not take, as in the file
        {
            LDY #0
            loop
            {
                CPY Basic.inLen
                if (Z) { break; }
                LDA [Basic.inBuf], Y
                Char();
                INY
            }
            NewLine();
        }
        LDA #(Basic.msgStars % 256)
        LDY #(Basic.msgStars / 256)
        String();
        PLY
        PLA
        String();
        LDA #(Basic.msgErr % 256)
        LDY #(Basic.msgErr / 256)
        String();
        NewLine();
        LDA #0x07                               // the bell
        Char();
        Stop();
    }

    // Error() with the message in A and Y: shorthands.
    SyntaxError()
    {
        LDA #(Basic.msgSyntax % 256)
        LDY #(Basic.msgSyntax / 256)
        Error();
    }
    RangeError()
    {
        LDA #(Basic.msgRange % 256)
        LDY #(Basic.msgRange / 256)
        Error();
    }
    MemFullError()
    {
        LDA #(Basic.msgMemFull % 256)
        LDY #(Basic.msgMemFull / 256)
        Error();
    }
    TooLongError()
    {
        LDA #(Basic.msgTooLong % 256)
        LDY #(Basic.msgTooLong / 256)
        Error();
    }

    // ---- Output -------------------------------------------------------------------------------

    // Sends a character to the console, or to outBuf while SAVE is writing.
    // Input:  A = character
    // Preserves: X, Y
    Char()
    {
        PHX
        PHY
        PHA
        LDA Basic.flags
        AND # Basic.Flags.ToFile
        if (NZ)
        {
            PLA
            LDY Basic.outCount
            STA [Basic.outBuf], Y
            INC Basic.outCount
            if (Z)                              // 256 waiting
            {
                LDA #1
                flushCount();
            }
        }
        else
        {
            PLA
            PHA
            Print.Char();
            PLA
            CMP #0x0A
            if (Z)
            {
                STZ Basic.column
            }
            else
            {
                CMP #0x0D
                if (Z)
                {
                    STZ Basic.column
                }
                else
                {
                    CMP #0x08
                    if (Z)
                    {
                        LDA Basic.column
                        if (NZ) { DEC Basic.column }
                    }
                    else
                    {
                        CMP #' '
                        if (C) { INC Basic.column }
                    }
                }
            }
        }
        PLY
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

    // Prints a null-terminated string.
    // Input:  A = low, Y = high
    // Munts:  ZP.STR
    String()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            Char();
            INY
        }
    }

    // Prints Basic.opA as a signed number, with no blanks.
    SignedNumber()
    {
        LDA Basic.opAL
        STA Basic.numL
        LDA Basic.opAH
        STA Basic.numH
        if (MI)
        {
            LDA #'-'
            Char();
            SEC
            LDA #0
            SBC Basic.numL
            STA Basic.numL
            LDA #0
            SBC Basic.numH
            STA Basic.numH
        }
        Number();
    }

    // Blanks to the next column that is a multiple of 8 (PRINT's ',').
    Tab()
    {
        loop
        {
            Space();
            LDA Basic.column
            AND #7
            if (Z) { break; }
        }
    }

    // Prints Basic.num, 0-65535, with no blanks.
    Number()
    {
        STZ Basic.temp
        number();
    }

    // Prints Basic.num, 0-65535, right-aligned in five columns (LIST's line numbers).
    PaddedNumber()
    {
        LDA #1
        STA Basic.temp
        number();
    }

    const byte[] powersL = { 10000 % 256, 1000 % 256, 100, 10, 1 };
    const byte[] powersH = { 10000 / 256, 1000 / 256, 0, 0, 0 };

    // Input: Basic.temp = 1 to pad with blanks. Munts: Basic.num, Basic.digits
    number()
    {
        STZ Basic.digits
        LDX #0
        loop
        {
            LDY #0
            loop                                // Y = how many of this power
            {
                LDA Basic.numL
                CMP powersL, X
                LDA Basic.numH
                SBC powersH, X
                if (NC) { break; }
                STA Basic.numH
                LDA Basic.numL
                SBC powersL, X                  // C is set
                STA Basic.numL
                INY
            }
            TYA
            ORA Basic.digits
            if (Z)
            {
                CPX #4
                if (Z)
                {
                    LDA #'0'                    // the number 0
                    Char();
                }
                else
                {
                    LDA Basic.temp
                    if (NZ) { Space(); }
                }
            }
            else
            {
                LDA #1
                STA Basic.digits
                TYA
                ORA #'0'
                Char();
            }
            INX
            CPX #5
            if (Z) { break; }
        }
    }

    // ---- The file SAVE writes -------------------------------------------------------------------

    // Sends what is waiting in outBuf to the file. A disk that is full stops with *** DISK ERR.
    Flush()
    {
        LDA Basic.outCount
        if (Z) { return; }
        LDA #0
        flushCount();
    }

    // Input: A = high byte of the count (1 for 256 with outCount 0), Basic.outCount = low byte
    flushCount()
    {
        STA File.TransferLengthH
        LDA Basic.outCount
        STA File.TransferLengthL
        LDA Basic.outBufL
        STA File.SectorSourceL
        LDA Basic.outBufH
        STA File.SectorSourceH
        STZ Basic.outCount
        File.AppendStream();
        if (NC)
        {
            LDA #(Basic.msgDisk % 256)
            LDY #(Basic.msgDisk / 256)
            Error();
        }
    }

    // ---- The line reader ------------------------------------------------------------------------

    // Reads a line into inBuf (as typed), echoing it in upper case, as the Apple II showed it.
    // Backspace or Delete removes a character, Ctrl+C abandons the line, Ctrl+D on an empty
    // line sets Flags.Exit. A line holds up to 127 characters.
    // Output: Basic.inLen
    ReadLine()
    {
        STZ Basic.inLen
        LDA Basic.flags
        AND #(~Basic.Flags.Break & 0xFF)
        STA Basic.flags
        loop
        {
            Serial.WaitForChar();
            LDX Basic.lastKey
            STA Basic.lastKey
            switch (A)
            {
                case 0x0D:
                {
                    NewLine();
                    break;
                }
                case 0x0A:
                {
                    CPX #0x0D
                    if (Z) { continue; }        // the LF of a CR LF
                    NewLine();
                    break;
                }
                case 0x03:
                {
                    LDA Basic.flags
                    ORA # Basic.Flags.Break
                    STA Basic.flags
                    STZ Basic.inLen             // Ctrl+C: abandon the line
                    NewLine();
                    break;
                }
                case 0x04:
                {
                    LDA Basic.inLen
                    if (Z)                      // Ctrl+D on an empty line: leave
                    {
                        LDA Basic.flags
                        ORA # Basic.Flags.Exit
                        STA Basic.flags
                        break;
                    }
                }
                case 0x08:
                case 0x7F:
                {
                    LDA Basic.inLen
                    if (NZ)
                    {
                        DEC Basic.inLen
                        LDA #0x08
                        Char();
                        Space();
                        LDA #0x08
                        Char();
                    }
                }
                case 0x1B:
                {
                    skipEscape();
                }
                default:
                {
                    CMP #' '
                    if (NC) { continue; }       // other control characters
                    CMP #0x7F
                    if (C) { continue; }
                    LDY Basic.inLen
                    CPY # Basic.maxLine
                    if (C) { continue; }        // full
                    STA [Basic.inBuf], Y
                    INC Basic.inLen
                    ToUpper();
                    Char();
                }
            }
        }
    }

    // An escape sequence (an arrow key ...): ESC [ ... final, or ESC O final.
    skipEscape()
    {
        Serial.WaitForChar();
        CMP #'['
        if (NZ)
        {
            CMP #'O'
            if (NZ) { return; }
        }
        loop
        {
            Serial.WaitForChar();
            CMP #0x40
            if (C) { break; }                   // the final character
        }
    }

    // Input: A = character. Output: A in upper case. Preserves: X, Y
    ToUpper()
    {
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC)
            {
                AND #0xDF
            }
        }
    }
}

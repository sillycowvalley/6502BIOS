unit Disk
{
    // SAVE and LOAD. A saved program is text: SAVE is LIST aimed at a file, and LOAD reads the
    // file's lines as if they were typed. A name with no '.' in its last part gets ".int":
    // SAVE PROG writes prog.int (names typed in BASIC are kept in lower case). A name on the
    // shell's command line (int name) keeps its case.

    // SAVE name
    Save()
    {
        Strings.Operand();
        Name();
        LDX # SysCall.FileStartSave
        Console.System();
        if (NC) { Error(); return; }
        ROR Basic.saving                    // (C is set) the listing goes to the file
        STZ Basic.column
        Store.ListAll();
        LSR Basic.saving
        LDA # File.Flags.Data
        LDX # SysCall.FileEndSave
        Console.System();
        if (C) { return; }
        Error();
    }

    Error()
    {
        LDX # Basic.Message.Disk
        Console.Error();
    }

    // LOAD name
    Load()
    {
        Strings.Operand();
        LDX Basic.savedSP                   // (it ends at Ready)
        TXS
        LoadNamed();
        Interp.Ready();
    }

    // Loads the file whose name is at ZP.STR (see Name): *** NO FILE ERR if there is none.
    // The program is replaced, and every line of the file is entered as if it were typed: a line
    // that is not numbered is *** SYNTAX ERR.
    LoadNamed()
    {
        Name();
        LDA # File.FileType.Any
        LDX # SysCall.FileStartLoad
        Console.System();
        if (NC)
        {
            LDX # Basic.Message.NoFile
            Console.Error();
            return;
        }
        ROR Basic.loading                   // (C is set) bit 7: on
        STZ ZP.LastError
        Store.New();
        STZ Basic.scan                      // characters of the line so far
        STZ Basic.lineNoL                   // and no line number (Flow.StoppedAt)
        STZ Basic.lineNoH
        loop
        {
            LDX # SysCall.FileNextStream
            Console.System();
            if (NC) { break; }
            LDY #0
            loop
            {
                LDA File.FileDataBuffer, Y
                CMP #0x0E                   // a new line (LF or CR; a tab too)
                if (NC)
                {
                    PHY
                    line();
                    PLY
                }
                else
                {
                    Console.Keep();
                    if (C)
                    {
                        Console.TooLongError();
                        return;
                    }
                }
                INY
                CPY File.TransferLengthL    // 0: all 256
                if (Z) { break; }
            }
        }
        line();
        LDA ZP.LastError                    // not the file's end: the disk could not be read
        if (NZ) { Error(); return; }
        ASL Basic.loading                   // 0: off
    }

    // Enters the line of Basic.scan characters in InBuf, if there is one. Output: Basic.scan = 0
    line()
    {
        Console.End();
        ASL Basic.lineNoH                   // no number yet (bit 7), but keep the last one for Flow.StoppedAt
        LSR Basic.lineNoH
        Tokens.Tokenize();
        LDA Basic.lineNoH
        if (MI)
        {
            Store.Enter();
        }
        else
        {
            LDA Basic.Line + 3
            if (NZ) { Console.SyntaxError(); return; }  // not blanks
        }
        STZ Basic.scan
    }

    // Copies the name at ZP.STR (up to a 0, or a token) to Basic.InBuf (the typed line is not
    // wanted now), without blanks and quotes, and with ".int" if its last part has no '.', and
    // points ZP.STR at it. A name typed in BASIC has bit 7 set, and goes into lower case.
    // Preserves: Y
    Name()
    {
        PHY
        LDX #1
        STX Basic.temp                      // 1: no '.' yet
        DEX
        LDY #0xFF
        loop
        {
            INY
            LDA [ZP.STR], Y
            CMP #('A' | 0x80)
            if (C) { ORA #0x20 }
            AND #0x7F
            CMP #' '
            if (NC) { break; }
            CMP #('"' + 1)
            if (NC) { continue; }           // no blanks or quotes
            STA Basic.InBuf, X
            INX
            EOR #'.'                        // 0; '/' is 1
            LSR A
            if (NZ) { continue; }
            ROL A
            STA Basic.temp
        }
        LDY Basic.temp
        loop
        {
            LDA Basic.Endings, Y
            STA Basic.InBuf, X
            if (Z) { break; }
            INX
            INY
        }
        PLY
        Strings.InBuf();
    }

}

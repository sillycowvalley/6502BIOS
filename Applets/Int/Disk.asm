unit Disk
{
    // SAVE and LOAD. A saved program is text: SAVE is LIST aimed at a file, and LOAD reads the
    // file's lines as if they were typed. A name with no '.' in its last part gets ".int":
    // SAVE PROG writes prog.int (names typed in BASIC are kept in lower case). A name on the
    // shell's command line (int name) keeps its case.

    // SAVE name
    Save()
    {
        Name();
        LDX # SysCall.FileStartSave
        Console.System();
        if (NC) { Error(); return; }
        SMB0 Basic.flags                    // the listing goes to the file
        Store.ListAll();
        RMB0 Basic.flags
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
        Name();
        LoadNamed();
        Interp.Ready();
    }

    // Loads the file whose name is at ZP.STR: *** NO FILE ERR if there is none. The program
    // is replaced, and every line of the file is entered as if it were typed: a line that is
    // not numbered is *** SYNTAX ERR.
    LoadNamed()
    {
        LDA # File.FileType.Any
        LDX # SysCall.FileStartLoad
        Console.System();
        if (NC)
        {
            LDX # Basic.Message.NoFile
            Console.Error();
            return;
        }
        Store.New();
        SMB1 Basic.flags
        LDX #0                              // characters of the line so far
        loop
        {
            PHX
            LDX # SysCall.FileNextStream
            Console.System();
            PLX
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
                    if (NC)
                    {
                        STZ Basic.InBuf, X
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
        RMB1 Basic.flags
    }

    // Enters the line of X characters in InBuf, if there is one. Output: X = 0
    line()
    {
        STZ Basic.InBuf, X
        Tokens.Tokenize();
        if (BBS5, Basic.flags)
        {
            Store.Enter();
        }
        else
        {
            LDA Basic.tokLen
            CMP #4                          // blanks
            if (NZ) { Console.SyntaxError(); return; }
        }
        LDX #0
    }

    // Copies the name after Basic.lp, Y (up to a 0, or a token) to Basic.Path, with ".int" if
    // its last part has no '.', and points ZP.STR at it. A name typed in BASIC has bit 7 set, and
    // goes into lower case. Output: Y past it
    Name()
    {
        LDX #0
        STZ Basic.temp                      // 0: no '.' yet
        loop
        {
            INY
            LDA [Basic.lp], Y
            CMP #('A' | 0x80)
            if (C) { ORA #0x20 }
            AND #0x7F
            CMP #' '
            if (NC) { break; }
            STA Basic.Path, X
            INX
            CMP #'.'
            if (Z)
            {
                LDA #4
                STA Basic.temp
            }
            CMP #'/'
            if (Z) { STZ Basic.temp }
        }
        PHY
        LDY Basic.temp
        loop
        {
            LDA extension, Y
            STA Basic.Path, X
            if (Z) { break; }
            INX
            INY
        }
        PLY
        STZ ZP.STRL
        LDA #(Basic.Path / 256)
        STA ZP.STRH
    }

    const byte[] extension = { ".int", 0 };
}

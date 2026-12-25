unit Disk
{
    // SAVE and LOAD. A saved program is text: SAVE is LIST aimed at a file, and LOAD reads the
    // file's lines as if they were typed. A name with no '.' in its last part gets ".int":
    // SAVE PROG writes prog.int (names typed in BASIC are kept in lower case). A name on the
    // shell's command line (int name) keeps its case.

    // SAVE name
    Save()
    {
        name();
        File.StartSave();
        if (NC) { Error(); }
        SMB0 Basic.flags                    // the listing goes to the file
        Store.ListAll();
        RMB0 Basic.flags
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { Error(); }
    }

    Error()
    {
        LDX # Basic.Message.Disk
        Console.Error();
    }

    // LOAD name
    Load()
    {
        name();
        LoadNamed();
        Interp.Ready();
    }

    // Loads the file whose name is at ZP.STR: *** NO FILE ERR if there is none. The program
    // is replaced, and every line of the file is entered as if it were typed: a line that is
    // not numbered is *** SYNTAX ERR.
    LoadNamed()
    {
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC)
        {
            LDX # Basic.Message.NoFile
            Console.Error();
        }
        Store.New();
        SMB1 Basic.flags
        LDX #0                              // characters of the line so far
        loop
        {
            PHX
            File.NextStream();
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
                    }
                }
                INY
                CPY File.TransferLengthL    // 0: all 256
                if (Z) { break; }
            }
        }
        line();
        RMB1 Basic.flags
        STZ ZP.LastError
    }

    // Enters the line of X characters in InBuf, if there is one. Output: X = 0
    line()
    {
        STZ Basic.InBuf, X
        TXA
        if (Z) { return; }
        Tokens.Tokenize();
        if (BBS5, Basic.flags)
        {
            Store.Enter();
        }
        else
        {
            LDA Basic.tokLen
            CMP #4                          // blanks
            if (NZ) { Console.SyntaxError(); }
        }
        LDX #0
    }

    // The file name after a SAVE or LOAD token, as Name does.
    name()
    {
        INY                                 // Text
        TYA
        CLC
        ADC Basic.lpL
        STA ZP.STRL
        LDA Basic.lpH
        ADC #0
        STA ZP.STRH
        PHY
        Name();
        PLA
        CLC
        ADC Basic.temp
        TAY
    }

    // Copies the name at ZP.STR (up to a 0, or a token) to Basic.Path, with ".int" if its last
    // part has no '.', and points ZP.STR at it. *** TOO LONG ERR past 63 characters.
    // Output: Basic.temp = its length
    Name()
    {
        LDY #0
        LDX #0                              // not 0: there is a '.'
        loop
        {
            LDA [ZP.STR], Y
            AND #0x7F
            CMP #' '
            if (NC) { break; }
            STA Basic.Path, Y
            CMP #'.'
            if (Z) { TAX }
            CMP #'/'
            if (Z) { LDX #0 }
            INY
            CPY # 64
            if (Z) { Console.TooLongError(); }
        }
        STY Basic.temp
        TXA
        if (Z)
        {
            loop
            {
                LDA extension, X
                STA Basic.Path, Y
                INY
                INX
                CPX #4
                if (Z) { break; }
            }
        }
        LDA #0
        STA Basic.Path, Y
        LDA #(Basic.Path % 256)
        STA ZP.STRL
        LDA #(Basic.Path / 256)
        STA ZP.STRH
    }

    const byte[] extension = { ".int" };
}

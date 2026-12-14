unit Disk
{
    // SAVE and LOAD. A saved program is text: SAVE is LIST aimed at a file, and LOAD reads the
    // file's lines as if they were typed. A name with no '.' in its last part gets ".int":
    // SAVE PROG writes prog.int (names typed in BASIC are kept in lower case). A name on the
    // shell's command line (int name) keeps its case.

    const byte nameLen  = 0x94;
    const byte hasDot   = 0x95;
    const byte fileIdx  = 0x96;     // the next byte of FileDataBuffer
    const byte fileLenL = 0x97;     // bytes in FileDataBuffer (256: 0 and 1)
    const byte fileLenH = 0x98;

    // SAVE name: the name follows the token at Basic.lp, Basic.tp.
    Save()
    {
        nameFromTokens();
        LDA Basic.nameBufL
        STA ZP.STRL
        LDA Basic.nameBufH
        STA ZP.STRH
        File.StartSave();
        if (NC) { diskError(); }
        STZ Basic.outCount
        LDA Basic.flags
        ORA # Basic.Flags.ToFile
        STA Basic.flags
        STZ Basic.listFromL                 // every line
        STZ Basic.listFromH
        LDA #0xFF
        STA Basic.listToL
        LDA #0x7F
        STA Basic.listToH
        Store.List();
        Console.Flush();
        LDA Basic.flags
        AND #(~Basic.Flags.ToFile & 0xFF)
        STA Basic.flags
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { diskError(); }
    }

    // LOAD name: the name follows the token at Basic.lp, Basic.tp.
    Load()
    {
        nameFromTokens();
        LoadNamed();
    }

    // Loads the file named in Basic.nameBuf: *** NO FILE ERR if there is none. The program
    // is replaced, and every line of the file is entered as if it were typed: a line that is
    // not numbered is *** SYNTAX ERR.
    LoadNamed()
    {
        LDA Basic.nameBufL
        STA ZP.STRL
        LDA Basic.nameBufH
        STA ZP.STRH
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC)
        {
            LDA #(Basic.msgNoFile % 256)
            LDY #(Basic.msgNoFile / 256)
            Console.Error();
        }
        Store.New();
        STZ Basic.inLen
        LDA Basic.flags
        ORA # Basic.Flags.Loading
        STA Basic.flags
        loop
        {
            File.NextStream();
            if (NC) { break; }
            STZ fileIdx
            LDA File.TransferLengthL
            STA fileLenL
            LDA File.TransferLengthH
            STA fileLenH
            loop
            {
                LDA fileLenH
                if (Z)
                {
                    LDA fileIdx
                    CMP fileLenL
                    if (Z) { break; }       // this piece is done
                }
                LDX fileIdx
                LDA File.FileDataBuffer, X
                INC fileIdx
                if (Z) { STZ fileLenH }     // all 256
                CMP #0x0A
                if (Z) { fileLine(); continue; }
                CMP #0x0D
                if (Z) { fileLine(); continue; }
                LDY Basic.inLen
                CPY # Basic.maxLine
                if (C) { Console.TooLongError(); }
                STA [Basic.inBuf], Y
                INC Basic.inLen
            }
        }
        fileLine();
        LDA Basic.flags
        AND #(~Basic.Flags.Loading & 0xFF)
        STA Basic.flags
        STZ ZP.LastError
    }

    // Enters the line gathered in inBuf, if there is one.
    fileLine()
    {
        LDA Basic.inLen
        if (Z) { return; }
        Tokens.Tokenize();
        STZ Basic.inLen
        LDA Basic.flags
        AND # Basic.Flags.Numbered
        if (NZ)
        {
            Store.Enter();
            return;
        }
        LDA [Basic.tokBuf]
        CMP #4
        if (Z) { return; }                  // blanks
        Console.SyntaxError();
    }

    // The file name that follows a SAVE or LOAD token, into nameBuf.
    nameFromTokens()
    {
        StartName();
        loop
        {
            LDY Basic.tp
            LDA [Basic.lp], Y
            if (PL) { break; }
            INC Basic.tp
            AND #0x7F
            NameChar();
        }
        EndName();
    }

    // Starts a name in nameBuf.
    StartName()
    {
        STZ nameLen
        STZ hasDot
    }

    // Adds a character to the name: *** TOO LONG ERR past Basic.maxName.
    // Input: A
    NameChar()
    {
        LDY nameLen
        CPY # Basic.maxName
        if (C) { Console.TooLongError(); }
        STA [Basic.nameBuf], Y
        INC nameLen
        CMP #'/'
        if (Z) { STZ hasDot }
        CMP #'.'
        if (Z)
        {
            LDA #1
            STA hasDot
        }
    }

    // Ends the name: ".INT" if its last part has no '.', then the null.
    EndName()
    {
        LDA hasDot
        if (Z)
        {
            LDX #0
            loop
            {
                LDA Basic.extension, X
                if (Z) { break; }
                LDY nameLen
                STA [Basic.nameBuf], Y
                INC nameLen
                INX
            }
        }
        LDY nameLen
        LDA #0
        STA [Basic.nameBuf], Y
    }

    diskError()
    {
        LDA #(Basic.msgDisk % 256)
        LDY #(Basic.msgDisk / 256)
        Console.Error();
    }
}

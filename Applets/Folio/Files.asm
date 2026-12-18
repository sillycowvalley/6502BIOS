unit Files
{
    // Text files in and out of the image: "load file" compiles every var, def and task in a text
    // file, and "edit name" puts one function's source in folio.tmp (in the current folder) for
    // EDIT. The BIOS has one file open at a time, so a file is read whole into memory first, then
    // fed line by line through the prompt's own path (ReadLine, DoLine), and the image is saved
    // once at the end. folio.tmp is deleted as soon as it is read back.

    const string tmpName    = "folio.tmp";
    const string chainEdit  = "@edit folio.tmp";
    const string chainBack  = "!folio ";
    const string backFlag   = " -e";
    const string msgNoChange = ": no change\n";
    const string skelDef    = "def ";
    const string skelEnd    = "\nend\n";

    const byte[] FileName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // ---- load ----------------------------------------------------------------------------------

    // "load file"
    Load()
    {
        LDY #0                        // the file's name: the rest of the line, one word
        loop
        {
            LDA [Pos], Y
            CMP #' '
            if (NZ) { break; }
            INY
        }
        LDX #0
        loop
        {
            LDA [Pos], Y
            CMP #' '
            if (Z) { break; }
            CMP #0x0A
            if (Z) { break; }
            CMP #0
            if (Z) { break; }
            STA FileName, X
            INX
            INY
            CPX #63
            if (Z) { break; }
        }
        STZ FileName, X
        CPX #0
        if (Z)
        {
            Lexer.Next();
            ErrorSyntax();
        }
        readFile();
        feed();
    }

    // FileName whole into a new block (Block), with a 0 after it; Feed .. FeedEnd is its text
    readFile()
    {
        nameToStr();
        LDA # FileType.Any
        File.Size();
        if (NC)
        {
            LDA #(FileName % 256)
            STA WhatL
            LDA #(FileName / 256)
            STA WhatH
            LDA #(MsgNoFile % 256)
            LDY #(MsgNoFile / 256)
            ErrorWhat();
        }
        LDA ZP.TOP2
        ORA ZP.TOP3
        if (NZ) { noMemory(); }
        CLC
        LDA ZP.TOP0
        ADC #1
        STA ZP.ACCL
        LDA ZP.TOP1
        ADC #0
        STA ZP.ACCH
        if (C) { noMemory(); }
        Memory.Allocate();            // cleared: the 0 after the text is there already
        if (NC) { noMemory(); }
        LDA ZP.IDXL
        STA BlockL
        STA FeedL
        LDA ZP.IDXH
        STA BlockH
        STA FeedH
        nameToStr();
        LDA # FileType.Any
        File.Load();                  // ACC: the most, then the bytes read
        CLC
        LDA BlockL
        ADC ZP.ACCL
        STA FeedEndL
        LDA BlockH
        ADC ZP.ACCH
        STA FeedEndH
    }

    nameToStr()
    {
        LDA #(FileName % 256)
        STA ZP.STRL
        LDA #(FileName / 256)
        STA ZP.STRH
    }

    noMemory()
    {
        LDA #(MsgMemory % 256)
        LDY #(MsgMemory / 256)
        Error();
    }

    // Every line of Feed .. FeedEnd, as if typed; an error is reported and the next line goes on.
    // Then the block is freed and the image saved.
    feed()
    {
        INC Batch
        INC FeedOn
        loop
        {
            LDA FeedL
            CMP FeedEndL
            LDA FeedH
            SBC FeedEndH
            if (C) { break; }
            step();
        }
        STZ FeedOn
        STZ Batch
        freeBlock();
        Image.Save();
    }

    freeBlock()
    {
        LDA BlockL
        STA ZP.IDXL
        LDA BlockH
        STA ZP.IDXH
        Memory.Free();
    }

    // One line (and a def's or task's lines to its end), with its own place for an error to
    // come back to
    step()
    {
        LDA SavedSP
        PHA
        guarded();
        PLA
        STA SavedSP
    }

    guarded()
    {
        TSX
        STX SavedSP
        StartLine();
        ReadLine();
        if (NC) { return; }
        DoLine();
    }

    // ---- edit ----------------------------------------------------------------------------------

    // "edit name": its source (or "def name" and "end" for a new name) into folio.tmp; then the
    // shell runs "edit folio.tmp" and "folio image -e", which takes it back (TakeBack)
    Edit()
    {
        Lexer.Next();
        Lexer.NameToken();
        Names.Lookup();
        if (C)
        {
            LDA Kind
            CMP # Found.Function
            if (NZ)
            {
                LDA #(MsgDefined % 256)
                LDY #(MsgDefined / 256)
                ErrorName();
            }
            LDY # Field.Src
            LDA [Rec], Y
            STA PtrL
            INY
            LDA [Rec], Y
            STA PtrH
            INY
            LDA [Rec], Y
            STA CntL
            INY
            LDA [Rec], Y
            STA CntH
        }
        else
        {
            skeleton();
            LDA CodeBufL
            STA PtrL
            LDA CodeBufH
            STA PtrH
            STY CntL
            STZ CntH
        }
        LDA #(tmpName % 256)
        STA ZP.STRL
        LDA #(tmpName / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { cannotWrite(); }
        LDA PtrL
        STA File.SectorSourceL
        LDA PtrH
        STA File.SectorSourceH
        LDA CntL
        STA File.TransferLengthL
        LDA CntH
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { cannotWrite(); }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { cannotWrite(); }
        LDA #(chainEdit % 256)        // the two lines for the shell, built in SrcBuf
        STA ZP.STRL
        LDA #(chainEdit / 256)
        STA ZP.STRH
        Args.Chain();
        LDY #0
        LDA #(chainBack % 256)
        LDX #(chainBack / 256)
        append();
        LDA #(ImageName % 256)
        LDX #(ImageName / 256)
        append();
        LDA #(backFlag % 256)
        LDX #(backFlag / 256)
        append();
        LDA #0
        STA [SrcBuf], Y
        LDA SrcBufL
        STA ZP.STRL
        LDA SrcBufH
        STA ZP.STRH
        Args.Chain();
    }

    // The string at A (low), X (high) into SrcBuf at Y (Y after it)
    append()
    {
        STA ZP.IDXL
        STX ZP.IDXH
        PHY
        LDY #0
        loop
        {
            LDA [ZP.IDX], Y
            if (Z) { break; }
            INY
        }
        STY Tmp3                      // its length
        PLY
        LDX #0
        loop
        {
            CPX Tmp3
            if (Z) { break; }
            PHY
            TXA
            TAY
            LDA [ZP.IDX], Y
            PLY
            STA [SrcBuf], Y
            INY
            INX
        }
    }

    // "def NAME\nend\n" in CodeBuf: Y its length
    skeleton()
    {
        LDY #0
        LDA #(skelDef % 256)
        LDX #(skelDef / 256)
        put();
        LDA #(NameBuf % 256)
        LDX #(NameBuf / 256)
        put();
        LDA #(skelEnd % 256)
        LDX #(skelEnd / 256)
        put();
    }

    // The string at A (low), X (high) into CodeBuf at Y (Y after it)
    put()
    {
        STA ZP.IDXL
        STX ZP.IDXH
        LDX #0
        loop
        {
            PHY
            TXA
            TAY
            LDA [ZP.IDX], Y
            PLY
            CMP #0                    // PLY set the flags from Y
            if (Z) { break; }
            STA [CodeBuf], Y
            INY
            INX
        }
    }

    cannotWrite()
    {
        LDA #(tmpName % 256)
        STA WhatL
        LDA #(tmpName / 256)
        STA WhatH
        LDA #(MsgNoSave % 256)
        LDY #(MsgNoSave / 256)
        ErrorWhat();
    }

    // "folio image -e", after EDIT: folio.tmp read back and deleted. Unchanged: "name: no change";
    // else compiled as a load (a new name, a changed one, or several).
    TakeBack()
    {
        TSX
        STX SavedSP
        LDY #0
        loop
        {
            LDA tmpName, Y
            STA FileName, Y
            if (Z) { break; }
            INY
        }
        nameToStr();
        LDA # FileType.Any
        File.Exists();
        if (NC) { return; }
        readFile();
        nameToStr();
        File.Delete();
        STZ Tmp2
        StartLine();                  // its first line: def or task, and the name
        LDA BlockL
        STA PosL
        LDA BlockH
        STA PosH
        Lexer.Next();
        Lexer.Next();
        LDA TokType
        CMP # Token.Name
        if (Z)
        {
            LDA TokKw
            if (Z)
            {
                Names.Lookup();
                if (C)
                {
                    LDA Kind
                    CMP # Found.Function
                    if (Z)
                    {
                        LDY # Field.Src
                        LDA [Rec], Y
                        STA ZP.IDYL
                        INY
                        LDA [Rec], Y
                        STA ZP.IDYH
                        INY
                        LDA [Rec], Y
                        STA CntL
                        INY
                        LDA [Rec], Y
                        STA CntH
                        same();
                    }
                }
                else
                {
                    skeleton();
                    STY CntL
                    STZ CntH
                    LDA CodeBufL
                    STA ZP.IDYL
                    LDA CodeBufH
                    STA ZP.IDYH
                    same();
                }
            }
        }
        LDA Tmp2
        if (NZ)
        {
            freeBlock();
            LDA #(NameBuf % 256)
            LDY #(NameBuf / 256)
            Text();
            LDA #(msgNoChange % 256)
            LDY #(msgNoChange / 256)
            Text();
            return;
        }
        feed();
    }

    // Tmp2 1 if the file is the text at IDY, CntL/H bytes
    same()
    {
        SEC                           // the same length
        LDA FeedEndL
        SBC BlockL
        CMP CntL
        if (NZ) { return; }
        LDA FeedEndH
        SBC BlockH
        CMP CntH
        if (NZ) { return; }
        LDA BlockL
        STA ZP.IDXL
        LDA BlockH
        STA ZP.IDXH
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { break; }
            LDA [ZP.IDX]
            CMP [ZP.IDY]
            if (NZ) { return; }
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            LDA CntL
            if (Z) { DEC CntH }
            DEC CntL
        }
        INC Tmp2                      // the same
    }
}

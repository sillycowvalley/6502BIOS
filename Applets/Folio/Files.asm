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
    const string backFlag   = " -e ";
    const string msgNoChange = ": no change\n";
    const string msgCalled  = "still called: ";
    const string msgArgs    = ": arguments changed; called by ";
    const string msgComma   = ", ";
    const string msgUsed    = ": still used by ";
    const string msgForgot  = ": forgotten\n";
    const byte[] callerScan = { 0, 0, 0, 0 };   // called(): listing (1: say each caller), hits, the message
    const uint listing = callerScan + 0;
    const uint hits    = callerScan + 1;
    const uint saying  = callerScan + 2;

    // The function edited ("folio image -e name"): when folio.tmp comes back with another name
    // in its first line, a rename (renaming)
    const byte[] OldName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const string skelDef    = "def ";
    const string skelEnd    = "\nend\n";

    const byte[] FileName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // ---- load ----------------------------------------------------------------------------------

    // "load file"
    Load()
    {
        ZeroGlobals();                // the globals from 0 again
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
            LDA [Feed]
            if (Z) { break; }             // a 0: the text ends there (an image, not a text file)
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
        LDA #(NameBuf % 256)          // the name edited
        LDX #(NameBuf / 256)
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
        Args.Count();                 // the name edited, if given: OldName
        CMP #4
        if (C)
        {
            LDA #3
            Args.GetArg();
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                STA OldName, Y
                if (Z) { break; }
                INY
                CPY #15
                if (Z) { break; }
            }
        }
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
        LDA TokKw
        STA FirstKw
        Lexer.Next();
        LDA TokType
        CMP # Token.Name
        if (Z)
        {
            LDA TokKw
            if (Z)
            {
                renaming();
                if (NC)
                {
                    freeBlock();
                    return;
                }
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
        STZ RenameOf
    }

    // folio.tmp's first line names (NameBuf) another function than the one edited (OldName): a
    // rename. Refused (said, C clear) when the new name is taken, or when another function still
    // calls the old one. Otherwise RenameOf: the def takes over the old function's place (its
    // ID: nothing calls it), with the new name, and an error puts the old one back.
    renaming()
    {
        LDA OldName
        if (Z) { SEC return; }        // "-e" alone
        LDA FirstKw
        CMP # Kw.Def
        if (NZ)
        {
            CMP # Kw.Task
            if (NZ) { SEC return; }
        }
        LDY #15
        loop
        {
            LDA NameBuf, Y
            CMP OldName, Y
            if (NZ) { break; }
            DEY
            if (MI) { SEC return; }   // the same name
        }
        Names.Lookup();
        if (C)
        {
            LDA #(MsgDefined % 256)
            LDY #(MsgDefined / 256)
            Text();
            LDA #(NameBuf % 256)
            LDY #(NameBuf / 256)
            refuse();
            return;
        }
        swapNames();
        Names.Lookup();               // the old one: a function still?
        swapNames();
        if (NC) { SEC return; }
        LDA Kind
        CMP # Found.Function
        if (NZ) { SEC return; }
        LDA FnIdx
        STA OldIdx
        called();
        if (C)
        {
            LDA #(msgCalled % 256)
            LDY #(msgCalled / 256)
            Text();
            LDA #(OldName % 256)
            LDY #(OldName / 256)
            refuse();
            return;
        }
        LDA OldIdx
        INC A
        STA RenameOf
        SEC
    }

    // The name at A (low), Y (high), a new line; C clear
    refuse()
    {
        Text();
        Print.NewLine();
        CLC
    }

    // NameBuf and OldName change places (C kept)
    swapNames()
    {
        LDX #15
        loop
        {
            LDA NameBuf, X
            TAY
            LDA OldName, X
            STA NameBuf, X
            TYA
            STA OldName, X
            DEX
            if (MI) { break; }
        }
    }

    // C set if OldName is a word in the source of any function but OldIdx (outside strings,
    // characters and comments): a call, or a start. With listing set, each one is said (after
    // OldName and the message at saying, then ", ") and the scan goes on.
    called()
    {
        STZ Tmp2
        STZ hits
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z)                    // Tmp2 is TakeBack's again
            {
                STZ Tmp2
                LDA hits
                CMP #1                // C: one or more
                return;
            }
            CMP OldIdx
            if (NZ)
            {
                LDX # FTab
                Names.Point();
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
                scan();
                if (C)
                {
                    LDA listing
                    if (Z) { return; }
                    LDA hits
                    if (Z)
                    {
                        LDA #(OldName % 256)
                        LDY #(OldName / 256)
                        Text();
                        LDA saying
                        LDY saying + 1
                    }
                    else
                    {
                        LDA #(msgComma % 256)
                        LDY #(msgComma / 256)
                    }
                    Text();
                    LDA RecL
                    LDY RecH
                    Text();
                    INC hits
                }
            }
            INC Tmp2
        }
    }

    // The function being compiled (FRec, Slot) has new arguments or a new type: C set if other
    // functions or tasks still call it, said as "f: arguments changed; called by g, h"
    ArgsCallers()
    {
        LDY #15
        loop
        {
            LDA [FRec], Y
            STA OldName, Y
            DEY
            if (MI) { break; }
        }
        LDA Slot
        LDX #(msgArgs % 256)
        LDY #(msgArgs / 256)
        users();
    }

    // called() for function A (0xFF: none) with the message at X, Y: C set if any, all said
    users()
    {
        STA OldIdx
        STX saying
        STY saying + 1
        INC listing
        called();
        STZ listing
        if (C) { Print.NewLine(); SEC }
    }

    // ---- forget --------------------------------------------------------------------------------

    // "forget name": a global (its record goes, and its bytes when they are the last in use) or a
    // function or task (its slot stays, a hole the next def takes: no name, its code a HALT),
    // refused while another function's source uses the name
    Forget()
    {
        Lexer.Next();
        Lexer.NameToken();
        Lexer.Next();
        Lexer.ExpectEOL();
        STZ LCount
        Names.Lookup();
        if (NC)
        {
            LDA #(MsgUnknown % 256)
            LDY #(MsgUnknown / 256)
            ErrorName();
        }
        LDY #15
        loop
        {
            LDA NameBuf, Y
            STA OldName, Y
            DEY
            if (MI) { break; }
        }
        LDA #0xFF                     // a global: every source counts
        LDX Kind
        CPX # Found.Function
        if (Z) { LDA FnIdx }
        LDX #(msgUsed % 256)
        LDY #(msgUsed / 256)
        users();
        if (C) { return; }
        LDA Kind
        CMP # Found.Function
        if (Z)
        {
            LDA FnIdx
            LDX # FTab
            Names.Point();
            LDA RecL
            STA FRecL
            LDA RecH
            STA FRecH
            hole();
        }
        else
        {
            LDA FnIdx                 // the globals after it move down
            LDX # GTab
            Names.Point();
            LDA FnIdx
            loop
            {
                INC A
                CMP GCount
                if (Z) { break; }
                PHA
                LDY #32
                loop
                {
                    LDA [Rec], Y
                    PHY
                    PHA
                    TYA
                    SEC
                    SBC #32
                    TAY
                    PLA
                    STA [Rec], Y
                    PLY
                    INY
                    CPY #64
                    if (Z) { break; }
                }
                CLC
                LDA RecL
                ADC #32
                STA RecL
                if (C) { INC RecH }
                PLA
            }
            DEC GCount
        }
        STZ Restore                   // the bytes in use: to the end of the last span
        STZ TaskBase
        STZ TaskNext
        Compile.Spans();
        STX GUsed
        Image.Save();
        LDA #(OldName % 256)
        LDY #(OldName / 256)
        Text();
        LDA #(msgForgot % 256)
        LDY #(msgForgot / 256)
        Text();
    }

    // FRec becomes a hole: no name, a HALT for its code, a new line for its source
    hole()
    {
        LDY # Field.Code
        Compile.FreeField();
        LDY # Field.Src
        Compile.FreeField();
        LDY #31
        loop
        {
            LDA #0
            STA [FRec], Y
            DEY
            if (MI) { break; }
        }
        LDA # OpCode.HALT
        LDY # Field.Code
        block();
        LDA #0x0A
        LDY # Field.Src
        block();
    }

    // A one-byte block holding A, at field Y of FRec (and its length 1 after it)
    block()
    {
        PHA
        PHY
        LDA #1
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { noMemory(); }
        PLY
        PLA
        STA [ZP.IDX]
        LDA ZP.IDXL
        STA [FRec], Y
        INY
        LDA ZP.IDXH
        STA [FRec], Y
        INY
        LDA #1
        STA [FRec], Y
    }

    // C set if OldName is a word of the text at IDY, CntL/H bytes (it ends with "end" and a
    // new line, so a word never runs past it)
    scan()
    {
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { CLC return; }
            LDA [ZP.IDY]
            CMP #'"'
            if (Z) { quoted(); continue; }
            CMP #0x27
            if (Z) { quoted(); continue; }
            CMP #';'
            if (Z)
            {
                loop                  // a comment: to the end of the line
                {
                    advance();
                    CMP #0x0A
                    if (Z) { break; }
                    LDA CntL
                    ORA CntH
                    if (Z) { break; }
                    LDA [ZP.IDY]
                }
                continue;
            }
            wordChar();
            if (NC)
            {
                advance();
                continue;
            }
            LDX #0                    // a word: 1 in X once it differs from OldName
            LDY #0
            loop
            {
                LDA [ZP.IDY], Y
                wordChar();
                if (NC) { break; }
                CPY #15
                if (C)
                {
                    LDX #1
                }
                else
                {
                    CMP OldName, Y
                    if (NZ) { LDX #1 }
                }
                INY
            }
            CPX #0
            if (Z)
            {
                CPY #15
                if (NC)
                {
                    LDA OldName, Y
                    if (Z) { SEC return; }
                }
            }
            loop
            {
                advance();
                DEY
                if (Z) { break; }
            }
        }
    }

    // A string or a character: from its quote (A) past the one that ends it
    quoted()
    {
        STA Tmp3
        advance();
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { return; }
            LDA [ZP.IDY]
            advance();
            CMP #0x5C                 // \: the next character is in it
            if (Z)
            {
                LDA CntL
                ORA CntH
                if (Z) { return; }
                advance();
                continue;
            }
            CMP Tmp3
            if (Z) { return; }
        }
    }

    // IDY on by one, CntL/H down by one (A kept)
    advance()
    {
        INC ZP.IDYL
        if (Z) { INC ZP.IDYH }
        PHA
        LDA CntL
        if (Z) { DEC CntH }
        DEC CntL
        PLA
    }

    // C set if A is a letter, a digit or _ (A kept)
    wordChar()
    {
        CMP #'_'
        if (Z) { SEC return; }
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC return; }
        PHA
        ORA #0x20                     // either case
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (C) { CLC } else { SEC }
        }
        PLA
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

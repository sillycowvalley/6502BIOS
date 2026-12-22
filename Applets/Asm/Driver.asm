unit Driver
{
    friend Asm, Mku, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // What asm (asm.asm) and mku (mku.asm) share: a build's start and restarts, messages, the
    // stop back to the shell, and the output file.

    uses "../System/ErrorFile"          // an error line also to /.turbo.err, for turbo

    const string msgSyntax = "syntax error\n";
    const string msgSave   = "cannot write ";
    const string msgBytes  = " bytes\n";

    // A pre-built unit that does not fit this program after all (Gen.target: a name it uses is
    // not there): starts again, reading every unit's source.
    NoImages()
    {
        LDX AZ.savedSP
        TXS
        LDA #1
        STA AZ.noImg
        STZ AZ.fMode
        Build();
    }

    // Out of memory in two passes too (Store.noRoom): starts again keeping no method's body,
    // each read back from its file when it is assembled (Big; Docs/Asm.md, "Memory").
    BigRetry()
    {
        LDX AZ.savedSP
        TXS
        LDA #3
        STA AZ.fMode
        Build();
    }

#ifndef MKU
    // Out of memory in big mode with pre-built units (an image is loaded whole: Docs/AsmUnits.md):
    // starts again, big, reading every unit's source, so that their bodies are read back too.
    BigNoImages()
    {
        LDA #1
        STA AZ.noImg
        BigRetry();
    }
#endif

    // After pass 1: pass 2 keeps what pass 1 kept and the rest of the reached methods' bodies,
    // about 4 bytes a line more (Decls.reachedLines). If that is more than the arena holds,
    // pass 2 would run out of memory too: big at once (Docs/Asm.md, "Memory").
    passTwoFits()
    {
#ifndef MKU
        LDA Decls.reachedLines
        ASL A
        STA AZ.t0
        LDA Decls.reachedLines+1
        ROL A
        ASL AZ.t0
        ROL A
        if (C) { BigRetry(); }
        STA AZ.t1                             // t0-t1: 4 x the lines
        CLC
        LDA AZ.tokWL
        ADC AZ.t0
        LDA AZ.tokWH
        ADC AZ.t1
        if (C) { BigRetry(); }
        CMP AZ.symTopH                        // past the declarations' end: it cannot fit
        if (C) { BigRetry(); }
#endif
    }

    // Out of memory in one pass (Store.noRoom): starts again with two, keeping only the
    // methods reached from Hopper() (Docs/Asm.md, "Memory").
    Retry()
    {
#ifdef MKU
        LDA #(Store.msgNoRoom % 256)           // mku: no second pass (it needs every body)
        LDY #(Store.msgNoRoom / 256)
        FailAY();
#else
        LDX AZ.savedSP
        TXS
        bigBySize();                          // big at once, for a file far past the arena
        LDA #1
        STA AZ.fMode
        Build();
#endif
    }

#ifndef MKU
    // After one pass ran out: a program file over 64 KB, or over twice the arena, holds more than
    // two passes can keep (its bodies are the program's own): BigRetry.
    bigBySize()
    {
        LDX #0                                // the program's file, as it was opened
        Source.FilePath();
        LDA #(AZ.pathBuf % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Size();
        if (NC) { return; }
        LDA ZP.TOP3
        ORA ZP.TOP2
        if (NZ) { BigRetry(); }
        SEC
        LDA #(AZ.ramStart / 256)
        SBC AZ.baseH                          // the arena's pages
        ASL A
        if (C) { return; }
        CMP ZP.TOP1
        if (NC) { BigRetry(); }
    }
#endif

#ifndef MKU
    // ---- asm's own overlays (Docs/Asm.md, "Memory") ----
    //
    // asm.001 (the reading of files and the declarations: before Gen.Run) and asm.002 (most of Gen)
    // take turns below the arena. Code in one is called only while it is there.

    overlay 3, 1;
    const string areaEnd = "";                // where the area ends: the arena's start
    overlay 0;

    const byte[] there   = { 0 };             // the overlay in the area: '1', '2'
    const string inBin   = "/bin/asm";
    const string msgLoad = "overlay not found: ";

    // A = '1' or '2': that overlay into the area, from beside asm as it was typed, or from /bin
    phase()
    {
        CMP there
        if (Z) { return; }
        STA there
        LDA #0
        Args.GetArg();
        load();
        if (C) { return; }
        STZ ZP.LastError
        LDA #(inBin % 256)
        STA ZP.STRL
        LDA #(inBin / 256)
        STA ZP.STRH
        load();
        if (C) { return; }
        STZ ZP.LastError                      // (said here)
        LDA #(msgLoad % 256)
        LDY #(msgLoad / 256)
        PrintAY();
        LDA #(AZ.pathBuf % 256)
        LDY #(AZ.pathBuf / 256)
        PrintAY();
        Print.NewLine();
        Stop();
    }

    // ZP.STR = asm's path: the overlay 'there' beside it. Out: C clear if it is not there
    load()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            STA AZ.pathBuf, Y
            INY
            CPY #120
            if (Z) { break; }
        }
        LDA #'.'
        STA AZ.pathBuf, Y
        LDA #'0'
        STA AZ.pathBuf+1, Y
        STA AZ.pathBuf+2, Y
        LDA there
        STA AZ.pathBuf+3, Y
        LDA #0
        STA AZ.pathBuf+4, Y
        LDA #(AZ.pathBuf % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf / 256)
        STA ZP.STRH
        LDA #2                                // the area: the heap's first block (Store.Initialize's)
        STA ZP.IDXL
        LDA ZP.HEAPSTART
        STA ZP.IDXH
        STZ ZP.ACCL
        LDA #0x40
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
    }
#endif

    // Assembles the program (AZ.fMode: 0 in one pass, 1 in two) and says how big it is.
    Build()
    {
        STZ Opt.mode                          // (fixed RAM: not cleared when asm starts)
#ifndef MKU
        LDA #'1'
        phase();
#endif
#ifdef MKU
        Writer.Build();                       // mku: the unit's image
#else
        STZ AZ.vsp
        STZ AZ.eval
        STZ AZ.nodes
        STZ AZ.lastCall
        LDA AZ.baseL
        STA AZ.tokWL
        LDA AZ.baseH
        STA AZ.tokWH
        STZ AZ.symTopL                        // AZ.symStart
        LDA #(AZ.symStart / 256)
        STA AZ.symTopH
        STZ Source.bgReading                  // (fixed RAM: not cleared when asm starts)
        STZ Source.bgInject
        LDA AZ.fMode
        CMP #3
        if (Z) { Source.BigBegin(); }        // big: bodies read back (Source.BodyBack)
        Names.Initialize();
        LDA AZ.noImg
        if (Z) { Source.ImageIndex(); }      // the units with pre-built images
        LDA AZ.fMode
        CMP #1
        if (Z)
        {
            // pass 1: every file, keeping only the names in method bodies, to find what is reached
            Source.ReadProgram();
            LDA AZ.symTopL
            STA AZ.symTop1
            LDA AZ.symTopH
            STA AZ.symTop1+1
            Decls.Parse();
            Decls.Reach();
            passTwoFits();                    // else big at once (BigRetry)
            // pass 2: again, keeping the bodies of the methods reached; pass 1's declarations go
            LDA AZ.symTop1
            STA AZ.symTopL
            LDA AZ.symTop1+1
            STA AZ.symTopH
            LDA AZ.baseL
            STA AZ.tokWL
            LDA AZ.baseH
            STA AZ.tokWH
            Names.Restart();
            LDA #2
            STA AZ.fMode
        }
        Source.ReadProgram();
        LDA AZ.tokWL
        STA Source.bgStoreEnd
        LDA AZ.tokWH
        STA Source.bgStoreEnd+1
        Decls.Parse();
        LDA Source.bgStoreEnd                 // (Decls may read strings back after it)
        STA AZ.tokWL
        LDA Source.bgStoreEnd+1
        STA AZ.tokWH
        LDA #'2'
        phase();
        Gen.Run();
        // "name: N bytes"
        LDA #(AZ.pathBuf2 % 256)
        LDY #(AZ.pathBuf2 / 256)
        Driver.PrintAY();
        colonSpace();
        SEC
        LDA AZ.endAddrL
        SBC Gen.Origin16
        PHA
        LDA AZ.endAddrH
        SBC Gen.Origin16+1
        TAX
        PLA
        printAX();
        LDA #(msgBytes % 256)
        LDY #(msgBytes / 256)
        Driver.PrintAY();
        LDA AZ.drop
        if (NZ) { dropSource(); }       // -d: the source deleted, now that the program is saved
        LDA AZ.run
        if (NZ)                         // -r: the shell runs the program next, quietly
        {
            LDA #'@'
            STA AZ.pathBuf2 - 1         // the end of pathBuf, free now
            LDA #((AZ.pathBuf2 - 1) % 256)
            STA ZP.STRL
            LDA #((AZ.pathBuf2 - 1) / 256)
            STA ZP.STRH
            Args.Chain();
        }
#endif
    }

#ifndef MKU
    // -d: the source (file 0, as it was opened) deleted; a delete that fails is no failure (the
    // program is made).
    dropSource()
    {
        LDX #0
        Source.FilePath();
        LDA #(AZ.pathBuf % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf / 256)
        STA ZP.STRH
        File.Delete();
        STZ ZP.LastError
    }
#endif

    // ---- messages ----

    // A, Y = a message (low, high byte): prints it.
    PrintAY()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    // A, X = a number (low, high): prints it
    printAX()
    {
        STA ZP.TOP0
        STX ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
    }

    // ": "
    colonSpace()
    {
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
    }

    // A, Y = a message: prints "path:line: " and the message, and stops.
    FailAY()
    {
        CLC
        failWith();
    }

    // A, Y = a message: prints "path:line: ", the message and the current name (Expr.printId),
    // and stops.
    FailIdAY()
    {
        SEC
        failWith();
    }

    // A, Y = a message, C set to add the current name.
    failWith()
    {
        ErrorFile.Start();              // turbo's error file: this line
        PHP
        PHA
        PHY
        LDX AZ.file
        LDA AZ.fileLo, X
        STA AZ.nameL
        LDA AZ.fileHi, X
        STA AZ.nameH
        if (NZ)
        {
            Names.PrintName();
            LDA #':'
            Print.Char();
        }
        LDA AZ.lineL
        LDX AZ.lineH
        printAX();
        colonSpace();
        PLY
        PLA
        PrintAY();
        PLP
        if (C)
        {
            Expr.printId();
            Print.NewLine();
        }
        Stop();
    }

    Syntax()
    {
        LDA #(msgSyntax % 256)
        LDY #(msgSyntax / 256)
        FailAY();
    }

    // File.StartSave, or "cannot write"
    startSave()
    {
        File.StartSave();
        if (NC) { cannotWrite(); }
    }

    // A, X = bytes (low, high) from page Y (outBuf, or the piece): appended, or "cannot write"
    appendPage()
    {
        STA File.TransferLengthL
        STX File.TransferLengthH
        STZ File.SectorSourceL
        STY File.SectorSourceH
        appendStream();
    }

    // File.AppendStream, or "cannot write"
    appendStream()
    {
        File.AppendStream();
        if (NC) { cannotWrite(); }
    }

    // "cannot write <path>", and stops.
    cannotWrite()
    {
        ErrorFile.Start();
        LDA #(msgSave % 256)
        LDY #(msgSave / 256)
        PrintAY();
        LDA #(AZ.pathBuf2 % 256)
        LDY #(AZ.pathBuf2 / 256)
        PrintAY();
        Print.NewLine();
        Stop();
    }

    // Back to the shell from anywhere (the stack as it was when asm started), failed:
    // LastError = Failed, unless a BIOS error is already there (the shell prints that one).
    Stop()
    {
        ErrorFile.Stop();
        LDX AZ.savedSP
        TXS
#ifndef MKU
        LDA AZ.fMode
        CMP #3
        if (Z) { bigDelete(); }               // big: no piece is left behind
#endif
        LDA ZP.LastError
        if (Z)
        {
            LDA # BIOSInterface.Failed
            STA ZP.LastError
        }
        CLC
    }

    // ---- the output file ----

    // Starts saving the program: pathBuf2 = the output path (the argument, or the source's
    // path without ".asm").
    OpenOutput()
    {
        LDA AZ.outPathL
        STA AZ.pL
        LDA AZ.outPathH
        STA AZ.pH
        if (Z)
        {
            LDA AZ.argPathL
            STA AZ.pL
            LDA AZ.argPathH
            STA AZ.pH
        }
        LDX #0
        Source.AppendPath();
        LDA AZ.outPathH
        if (Z) { Source.DropExtension(); }
#ifndef MKU
        LDA Gen.seg
        if (NZ)                               // an overlay: ".NNN"
        {
            Source.pathLen();
            LDA #'0'
            STA AZ.pathBuf+1, X
            TAY
            LDA Gen.seg
            loop
            {
                CMP #10
                if (NC) { break; }
                SBC #10
                INY
            }
            ORA #'0'
            STA AZ.pathBuf+3, X
            TYA
            STA AZ.pathBuf+2, X
            LDA #'.'
            STA AZ.pathBuf, X
            STZ AZ.pathBuf+4, X
        }
#endif
        Source.CopyPath();
        STZ AZ.outLen
#ifndef MKU
        STZ bgFill
        STZ bgFill+1
        STZ bgOut
        LDA AZ.fMode
        CMP #3
        if (Z) { return; }                    // big: the program goes to temporary files first
#endif
        saveOutput();
    }

    // Starts saving the program (pathBuf2), or "cannot write"
    saveOutput()
    {
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        startSave();
    }

#ifndef MKU
    // Big: the program is made in pieces of 4 KB, each a whole temporary file (/.asma ...), so
    // that the method bodies can be read back between them (no file may be read while one is
    // being written); CloseOutput then writes the program from them (FileLoad may be used while
    // a file is being written).
    const uint bgFill  = 0xDFD0;              // bytes in the piece (2)
    const uint bgOut   = 0xDFD2;              // pieces written
    const uint bgPiece = Source.bigBelow;     // the piece (4 KB, below readBuf)
    const string bgName = "/.asma";

    // The flush of outBuf (A = 1: 256 bytes, else AZ.outLen) into the piece; a full piece written.
    bigFlush()
    {
        LDX AZ.outLen
        CMP #0
        if (NZ) { LDX #0 }                    // 0: 256
        LDA bgFill
        STA AZ.pL
        CLC
        LDA bgFill+1
        ADC #(bgPiece / 256)
        STA AZ.pH
        LDY #0
        loop
        {
            LDA AZ.outBuf, Y
            STA [AZ.p], Y
            INY
            DEX
            if (Z) { break; }
        }
        CLC
        TYA
        if (Z) { INC bgFill+1 }               // 256
        else
        {
            ADC bgFill
            STA bgFill
            if (C) { INC bgFill+1 }
        }
        STZ AZ.outLen
        LDA bgFill+1
        CMP #0x10
        if (Z) { bigPiece(); }
    }

    // The piece as /.asmN
    bigPiece()
    {
        LDA bgFill
        ORA bgFill+1
        if (Z) { return; }
        LDX bgOut
        bigName();
        startSave();
        LDA bgFill
        LDX bgFill+1
        LDY #(bgPiece / 256)
        appendPage();
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { cannotWrite(); }
        INC bgOut
        STZ bgFill
        STZ bgFill+1
    }

    // STR = /.asmN, N = 'a' + X (26 pieces: 104 KB)
    bigName()
    {
        TXA
        CLC
        ADC #'a'
        STA bgName+5
        LDA #(bgName % 256)
        STA ZP.STRL
        LDA #(bgName / 256)
        STA ZP.STRH
    }

    // Big: the program from the pieces, then the pieces deleted
    bigClose()
    {
        bigPiece();                           // the last
        saveOutput();
        LDX #0
        loop
        {
            CPX bgOut
            if (Z) { break; }
            PHX
            bigName();
            LDA #(bgPiece % 256)
            STA ZP.IDXL
            LDA #(bgPiece / 256)
            STA ZP.IDXH
            STZ ZP.ACCL
            LDA #0x10
            STA ZP.ACCH
            LDA # File.FileType.Any
            File.Load();
            if (NC) { cannotWrite(); }
            LDA ZP.ACCL
            LDX ZP.ACCH
            LDY #(bgPiece / 256)
        appendPage();
            PLX
            INX
        }
    }

    // Big: the pieces deleted (once the program is saved)
    bigDelete()
    {
        LDX #0
        loop
        {
            CPX bgOut
            if (Z) { break; }
            PHX
            bigName();
            File.Delete();
            PLX
            INX
        }
    }
#endif

    // A = the next byte of the program
    OutByte()
    {
#ifdef MKU
        LDX Writer.mode                       // mku: the unit's code into the token store
        if (NZ) { Store.Put(); return; }
#endif
        LDX AZ.outLen
        STA AZ.outBuf, X
        INC AZ.outLen
        if (Z)
        {
            LDA #1                            // 256 bytes
            flush();
        }
    }

    // A = 1 for a full buffer, else AZ.outLen bytes: to the file
    flush()
    {
#ifndef MKU
        LDX AZ.fMode
        CPX #3
        if (Z) { bigFlush(); return; }
#endif
        TAX                                   // (1: 256 bytes, outLen 0)
        LDA AZ.outLen
        LDY #(AZ.outBuf / 256)
        appendPage();
        STZ AZ.outLen
    }

    CloseOutput()
    {
        LDA AZ.outLen
        if (NZ)
        {
            LDA #0
            flush();
        }
#ifndef MKU
        LDA AZ.fMode
        CMP #3
        if (Z) { bigClose(); }
#endif
        LDA # File.Flags.Executable
#ifndef MKU
        LDX Gen.seg
        if (NZ) { LDA #0 }
#endif
        File.EndSave();
#ifndef MKU
        LDA AZ.fMode
        CMP #3
        if (Z) { bigDelete(); }
#endif
    }
}

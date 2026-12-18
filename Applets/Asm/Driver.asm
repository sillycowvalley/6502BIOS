unit Driver
{
    friend Asm, Mku, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt, Exports;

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
        LDA #1
        STA AZ.fMode
        Build();
#endif
    }

    // Assembles the program (AZ.fMode: 0 in one pass, 1 in two) and says how big it is.
    Build()
    {
        STZ Opt.mode                          // (fixed RAM: not cleared when asm starts)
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
        Names.Initialize();
        LDA AZ.noImg
        if (Z) { Source.ImageIndex(); }      // the units with pre-built images
        LDA AZ.fMode
        if (NZ)
        {
            // pass 1: every file, keeping only the names in method bodies, to find what is reached
            Source.ReadProgram();
            LDA AZ.symTopL
            STA AZ.symTop1
            LDA AZ.symTopH
            STA AZ.symTop1+1
            Decls.Parse();
            Decls.Reach();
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
        Decls.Parse();
        Gen.Run();
        // "name: N bytes"
        LDA #(AZ.pathBuf2 % 256)
        LDY #(AZ.pathBuf2 / 256)
        Driver.PrintAY();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        SEC
        LDA AZ.endAddrL
        SBC Gen.Origin16
        STA ZP.TOP0
        LDA AZ.endAddrH
        SBC Gen.Origin16+1
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(msgBytes % 256)
        LDY #(msgBytes / 256)
        Driver.PrintAY();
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

    // ---- messages ----

    // A, Y = a message (low, high byte): prints it.
    PrintAY()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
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
        STA ZP.TOP0
        LDA AZ.lineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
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
        Source.CopyPath();
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { cannotWrite(); }
        STZ AZ.outLen
    }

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
        LDX #(AZ.outBuf % 256)
        STX File.SectorSourceL
        LDX #(AZ.outBuf / 256)
        STX File.SectorSourceH
        STA File.TransferLengthH
        LDA AZ.outLen
        STA File.TransferLengthL
        File.AppendStream();
        if (NC) { cannotWrite(); }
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
        LDA # File.Flags.Executable
        LDX Decls.Header+Decls.hAtTok+1
        if (NZ) { LDA #0 }                    // a program "at" elsewhere (an overlay): data
        File.EndSave();
#ifndef MKU
        LDA Decls.Header+Decls.hExports
        if (NZ) { Exports.Write(); }
#endif
    }
}

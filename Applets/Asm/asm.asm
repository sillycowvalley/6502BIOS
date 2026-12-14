program Asm
{
    // asm source [program]: assembles a Hopper Assembly BIOS applet on the board. The program
    // and the units it uses are read from the card; the program is written as 'program' (by
    // default the source's name without ".asm"), ready to run. The code is what the IDE's
    // assembler makes without its optimiser (AssemblerOptions.Optimise = false), byte for byte.
    // Docs/Asm.md says what it takes; it runs as a 65C02S program.
    // "asm -r source": then runs the program, if it assembled (it chains "@name", a quiet line).
    // A failure leaves LastError not 0: the exit status (Docs/Shell.md).

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Long"

    uses "AZ"
    uses "Names"
    uses "Store"
    uses "OpTable"
    uses "Source"
    uses "Decls"
    uses "Expr"
    uses "Gen"

    const string msgUsage  = "usage: asm [-r] source [program]\n";
    const string msgSyntax = "syntax error\n";
    const string msgSave   = "cannot write ";
    const string msgBytes  = " bytes\n";

    Hopper()
    {
        TSX
        STX AZ.savedSP
        STZ AZ.run
        LDA #1
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z) { INC AZ.run }
            }
        }
        Args.Count();
        SEC
        SBC AZ.run
        CMP #2
        if (NC)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            Asm.PrintAY();
            Stop();
        }
        LDA AZ.run
        INC A
        Args.GetArg();
        LDA ZP.STRL
        STA AZ.argPathL
        LDA ZP.STRH
        STA AZ.argPathH
        STZ AZ.outPathL
        STZ AZ.outPathH
        LDA AZ.run
        INC A
        INC A
        Args.GetArg();
        if (C)
        {
            LDA ZP.STRL
            STA AZ.outPathL
            LDA ZP.STRH
            STA AZ.outPathH
        }
        Store.Initialize();
        if (NC)
        {
            LDA #(Store.msgNoRoom % 256)
            LDY #(Store.msgNoRoom / 256)
            Asm.PrintAY();
            Stop();
        }
        STZ AZ.fMode                          // one pass
        STZ AZ.noImg                          // with pre-built units
        build();
    }

    // A pre-built unit that does not fit this program after all (Gen.target: a name it uses is
    // not there): starts again, reading every unit's source.
    NoImages()
    {
        LDX AZ.savedSP
        TXS
        LDA #1
        STA AZ.noImg
        STZ AZ.fMode
        build();
    }

    // Out of memory in one pass (Store.noRoom): starts again with two, keeping only the
    // methods reached from Hopper() (Docs/Asm.md, "Memory").
    Retry()
    {
        LDX AZ.savedSP
        TXS
        LDA #1
        STA AZ.fMode
        build();
    }

    // Assembles the program (AZ.fMode: 0 in one pass, 1 in two) and says how big it is.
    build()
    {
        STZ AZ.vsp
        STZ AZ.eval
        STZ AZ.nodes
        STZ AZ.lastCall
        LDA AZ.baseL
        STA AZ.tokWL
        LDA AZ.baseH
        STA AZ.tokWH
        STZ AZ.symTopL                        // AZ.ramStart
        LDA #(AZ.ramStart / 256)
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
        Asm.PrintAY();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        SEC
        LDA AZ.endAddrL
        STA ZP.TOP0
        LDA AZ.endAddrH
        SBC #0x0B
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(msgBytes % 256)
        LDY #(msgBytes / 256)
        Asm.PrintAY();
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
        File.EndSave();
    }
}

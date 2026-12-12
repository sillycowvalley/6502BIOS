program Asm
{
    // asm source [program]: assembles a Hopper Assembly BIOS applet on the board. The program
    // and the units it uses are read from the card; the program is written as 'program' (by
    // default the source's name without ".asm"), ready to run. The code is what the IDE's
    // assembler makes without its optimiser (AssemblerOptions.Optimise = false), byte for byte.
    // Docs/Asm.md says what it takes; it runs as a 65C02S program.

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

    const string msgUsage  = "usage: asm source [program]\n";
    const string msgMemory = "out of memory\n";
    const string msgSyntax = "syntax error\n";
    const string msgSave   = "cannot write ";
    const string msgBytes  = " bytes\n";

    Hopper()
    {
        TSX
        STX AZ.savedSP
        Args.Count();
        CMP #2
        if (NC)
        {
            LDA #(msgUsage % 256)
            STA ZP.STRL
            LDA #(msgUsage / 256)
            STA ZP.STRH
            Print.String();
            return;
        }
        LDA #1
        Args.GetArg();
        LDA ZP.STRL
        STA AZ.argPathL
        LDA ZP.STRH
        STA AZ.argPathH
        STZ AZ.outPathL
        STZ AZ.outPathH
        LDA #2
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
            LDA #(msgMemory % 256)
            STA ZP.STRL
            LDA #(msgMemory / 256)
            STA ZP.STRH
            Print.String();
            return;
        }
        STZ AZ.vsp
        STZ AZ.eval
        STZ AZ.nodes
        STZ AZ.lastCall
        Names.Initialize();
        Source.ReadProgram();
        Decls.Parse();
        Gen.Run();
        // "name: N bytes"
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        Print.String();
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
        STA ZP.STRL
        LDA #(msgBytes / 256)
        STA ZP.STRH
        Print.String();
    }

    // ---- messages ----

    // Prints "path:line: " for the current file and line (ZP.STR kept).
    Where()
    {
        LDA ZP.STRL
        PHA
        LDA ZP.STRH
        PHA
        LDX AZ.file
        LDA AZ.fileLo, X
        STA AZ.nameL
        LDA AZ.fileHi, X
        STA AZ.nameH
        LDA AZ.nameH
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
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
    }

    // ZP.STR = a message: prints where, the message, and stops.
    Fail()
    {
        Where();
        Print.String();
        Stop();
    }

    Syntax()
    {
        LDA #(msgSyntax % 256)
        STA ZP.STRL
        LDA #(msgSyntax / 256)
        STA ZP.STRH
        Fail();
    }

    // Back to the shell from anywhere (the stack as it was when asm started).
    Stop()
    {
        LDX AZ.savedSP
        TXS
        CLC
    }

    // ---- the output file ----

    const string asmExt = ".asm";

    // Starts saving the program: pathBuf2 = the output path (the argument, or the source's
    // path without ".asm").
    OpenOutput()
    {
        LDA AZ.outPathH
        if (NZ)
        {
            LDA AZ.outPathL
            STA AZ.pL
            LDA AZ.outPathH
            STA AZ.pH
            LDY #0
            loop
            {
                LDA [AZ.p], Y
                STA AZ.pathBuf2, Y
                if (Z) { break; }
                INY
                CPY #127
                if (Z) { LDA #0 STA AZ.pathBuf2, Y break; }
            }
        }
        else
        {
            LDY #0
            loop
            {
                LDA [AZ.argPath], Y
                STA AZ.pathBuf2, Y
                if (Z) { break; }
                INY
                CPY #127
                if (Z) { LDA #0 STA AZ.pathBuf2, Y break; }
            }
            // drop ".asm" (any case)
            CPY #5
            if (C)
            {
                LDA AZ.pathBuf2-4, Y
                CMP #'.'
                if (Z)
                {
                    LDA AZ.pathBuf2-3, Y
                    ORA #0x20
                    CMP #'a'
                    if (Z)
                    {
                        LDA AZ.pathBuf2-2, Y
                        ORA #0x20
                        CMP #'s'
                        if (Z)
                        {
                            LDA AZ.pathBuf2-1, Y
                            ORA #0x20
                            CMP #'m'
                            if (Z)
                            {
                                LDA #0
                                STA AZ.pathBuf2-4, Y
                            }
                        }
                    }
                }
            }
        }
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC)
        {
            LDA #(msgSave % 256)
            STA ZP.STRL
            LDA #(msgSave / 256)
            STA ZP.STRH
            Print.String();
            LDA #(AZ.pathBuf2 % 256)
            STA ZP.STRL
            LDA #(AZ.pathBuf2 / 256)
            STA ZP.STRH
            Print.String();
            Print.NewLine();
            Stop();
        }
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
        if (NC)
        {
            LDA #(msgSave % 256)
            STA ZP.STRL
            LDA #(msgSave / 256)
            STA ZP.STRH
            Print.String();
            LDA #(AZ.pathBuf2 % 256)
            STA ZP.STRL
            LDA #(AZ.pathBuf2 / 256)
            STA ZP.STRH
            Print.String();
            Print.NewLine();
            Stop();
        }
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

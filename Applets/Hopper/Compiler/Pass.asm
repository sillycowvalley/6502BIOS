unit Pass
{
    // What hc2 and hc3 share (Docs/Hopper.md section 4): the program's name and its files' names,
    // the memory block each works in, a file read whole, stopping with an error, chaining the
    // next pass, and the VM's instructions' sizes and names (../VM/OpCodes).

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    // zero page: 0x59-0x5D, 0xD0-0xD2
    const byte savedSP   = 0x59;
    const byte blockL    = 0x5A;            // the memory the pass works in
    const byte blockH    = 0x5B;
    const byte blockEndL = 0x5C;
    const byte blockEndH = 0x5D;
    const uint ptr       = 0xD0;
    const byte ptrL      = 0xD0;
    const byte ptrH      = 0xD1;
    const byte i         = 0xD2;

    const byte[] baseName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] FileName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const string msgRead   = "cannot read ";
    const string msgWrite  = "cannot write ";
    const string msgMemory = "out of memory\n";

    // Remembers the stack for stop (the pass's first call)
    Start()
    {
        TSX
        INX
        INX                         // (as the caller's caller sees it)
        STX savedSP
    }

    // Prints the string at A (low), Y (high)
    Text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    // An error printed: back to the shell with the exit status Failed
    Stop()
    {
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        LDX savedSP
        TXS
        CLC
    }

    // The message at A, Y (its own line's end) as the error, then stop
    FailWith()
    {
        ErrorFile.Start();
        Text();
        Stop();
    }

    // The message at A, Y and a line's end as the error, then stop
    Message()
    {
        ErrorFile.Start();
        Text();
        Print.NewLine();
        Stop();
    }

    OutOfMemory()
    {
        LDA #(msgMemory % 256)
        LDY #(msgMemory / 256)
        FailWith();
    }

    // "cannot write name.ext", then stop
    CannotWrite()
    {
        LDA #(msgWrite % 256)
        LDY #(msgWrite / 256)
        aboutFile();
    }

    // "cannot read name.ext", then stop
    CannotRead()
    {
        LDA #(msgRead % 256)
        LDY #(msgRead / 256)
        aboutFile();
    }

    aboutFile()
    {
        PHA
        PHY
        ErrorFile.Start();
        PLY
        PLA
        Text();
        LDA #(FileName % 256)
        LDY #(FileName / 256)
        Text();
        Print.NewLine();
        Stop();
    }

    const byte[] runIt   = { 0 };           // 1: -r given (hasm then runs the program)
    const byte[] debugIt = { 0 };           // 1: -g given (the line map, name.hsm)
    const string optRun   = "-r ";
    const string optDebug = "-g ";

    // C set if the argument at ZP.STR is "-r" or "-g" (and its flag set); C clear for anything else
    IsOption()
    {
        LDY #0
        LDA [ZP.STR], Y
        CMP #'-'
        if (NZ) { CLC return; }
        LDY #2
        LDA [ZP.STR], Y
        if (NZ) { CLC return; }
        DEY
        LDA [ZP.STR], Y
        CMP #'r'
        if (Z) { STA runIt SEC return; }
        CMP #'g'
        if (Z) { STA debugIt SEC return; }
        CLC
    }

    // baseName = the name in "[-r] [-g] name" (else the usage at A, Y); FileName = it with the
    // extension at ZP.TOP0/1
    Arguments()
    {
        PHA
        PHY
        Args.Count();
        STA i
        LDX #1
        loop
        {
            TXA
            INC A
            CMP i
            if (C) { break; }       // X is the last: the name
            PHX
            TXA
            Args.GetArg();
            IsOption();
            PLX
            if (NC) { LDX #0 break; }
            INX
        }
        TXA
        CMP i
        if (C) { LDX #0 }           // no name
        PLY
        PLA
        CPX #0
        if (Z) { FailWith(); }
        TXA
        Args.GetArg();
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA baseName, Y
            if (Z) { break; }
            INY
            CPY #56
            if (Z) { LDA #0 STA baseName, Y break; }
        }
        LDA ZP.TOP0
        LDY ZP.TOP1
        NameWith();
    }

    // FileName = baseName and the extension at A, Y
    NameWith()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #0
        loop
        {
            LDA baseName, X
            STA FileName, X
            if (Z) { break; }
            INX
        }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA FileName, X
            if (Z) { break; }
            INX
            INY
        }
    }

    // ZP.STR = FileName
    FileNameIn()
    {
        LDA #(FileName % 256)
        STA ZP.STRL
        LDA #(FileName / 256)
        STA ZP.STRH
    }

    // The file FileName let go
    Delete()
    {
        FileNameIn();
        File.Delete();
    }

    // The block (all the heap but 512 bytes) taken, the file FileName read whole to its start:
    // IDX just after it, ACC its size
    Load()
    {
        Block();
        FileNameIn();
        LDA # File.FileType.Any
        File.Load();                // IDX the block, ACC its size
        if (NC) { CannotRead(); }
        CLC
        LDA blockL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA blockH
        ADC ZP.ACCH
        STA ZP.IDXH
    }

    // The block (all the heap but 512 bytes) taken: IDX its start, ACC its size
    Block()
    {
        Memory.Maximum();
        SEC
        LDA ZP.ACCH
        SBC #2
        STA ZP.ACCH
        if (NC) { OutOfMemory(); }
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Memory.AllocateRaw();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        if (NC) { OutOfMemory(); }
        LDA ZP.IDXL
        STA blockL
        LDA ZP.IDXH
        STA blockH
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        STA blockEndL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA blockEndH
    }

    // Chains the command at A, Y (e.g. "@hc3 "), "-r " and "-g " when given, and baseName
    Chain()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            STA FileName, Y
            INY
        }
        TYA
        TAX
        LDA runIt
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA optRun, Y
                if (Z) { break; }
                STA FileName, X
                INX
                INY
            }
        }
        LDA debugIt
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA optDebug, Y
                if (Z) { break; }
                STA FileName, X
                INX
                INY
            }
        }
        LDY #0
        loop
        {
            LDA baseName, Y
            STA FileName, X
            if (Z) { break; }
            INX
            INY
        }
        FileNameIn();
        Args.Chain();
    }

    // ---- the VM's instructions ----

    // A = the size of the instruction A (its byte), X (1: EXT): the opcode and its parts
    OpSize()
    {
        OpArguments();              // A = its Arguments
        PHA
        AND #0x80
        if (NZ) { LDA #2 } else { LDA #1 }
        STA i                       // the opcode (and EXT)
        PLA
        AND #0x7F
        // each part: Byte and Relative 1, Word and Address 2
        STA ptrL
        ASL A
        CLC
        ADC ptrL                    // * 3
        TAX
        loop
        {
            LDA OpCodes.ArgumentParts, X
            if (Z) { break; }
            CMP # OpCodes.Arguments.Word
            if (C) { INC i }        // Word, Address: 2
            INC i
            INX
        }
        LDA i
    }

    // The instruction A (its byte), X (1: EXT) in OpCodes' table: A its Arguments (0x80: EXT),
    // ptr at its name (a length, then the letters)
    OpArguments()
    {
        STA i
        CPX #0
        if (NZ) { LDA #0x80 } else { LDA #0 }
        STA ptrH                    // the EXT bit wanted
        LDA #(OpCodes.opCodes % 256)
        STA ZP.IDXL
        LDA #(OpCodes.opCodes / 256)
        STA ZP.IDXH
        loop
        {
            LDA [ZP.IDX]
            CMP i
            if (Z)
            {
                LDY #1
                LDA [ZP.IDX], Y
                AND #0x80
                CMP ptrH
                if (Z)
                {
                    LDA [ZP.IDX], Y
                    PHA
                    CLC
                    LDA ZP.IDXL
                    ADC #2
                    STA ptrL
                    LDA ZP.IDXH
                    ADC #0
                    STA ptrH
                    PLA
                    return;
                }
            }
            LDY #2
            LDA [ZP.IDX], Y
            CLC
            ADC #3
            ADC ZP.IDXL
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
    }
}

unit Image
{
    // The image file: an ordinary VM program (Applets/VM/buffer.asm writes the same), which vm
    // runs and stops reading at the end of its code, then Folio's part:
    //
    //   "VMB", functions + 1, 0 0 (no data), each function's size (2 bytes each)
    //   function 0, the start: ENTER n, CALL main, HALT (main, else the first function; HALT alone
    //   when there are none), then each function's code, in order
    //   "FOL", 1 (the version), the globals, the bytes of the globals page in use, the functions
    //   each global's record, then each function's record (Names.asm: 32 bytes each)
    //   each function's source (its length is in its record)
    //
    // Function n of Folio (from 0) is function n + 1 of the program: its ID is 2n + 4.

    const string mainName = "main";

    // Writes the image. A failure says so and goes back to the prompt.
    // 1 while a change is not in the file yet (run saves only then)
    const byte[] Unsaved = { 0 };

    // A statement typed at the prompt: its code block and size (0: none), saved after the
    // functions as one more (ID FCount), which vm runs (-f); Load leaves it out
    const byte[] Hidden = { 0, 0, 0 };

    Save()
    {
        LDA #1
        STA Unsaved
        LDA Batch
        if (NZ) { return; }           // loading a file: saved at its end
        nameToStr();
        File.StartSave();
        if (NC) { cannotSave(); }
        // the start, in StrBuf: Tmp bytes. ENTER n, CALL main (else the first def), then HALT;
        // with tasks, the frame dropped and STOP, so the tasks run on. HALT alone with no def.
        STZ Tmp
        LDX #15
        loop
        {
            STZ NameBuf, X
            DEX
            if (MI) { break; }
        }
        LDX #0
        loop
        {
            LDA mainName, X
            if (Z) { break; }
            STA NameBuf, X
            INX
        }
        LDA FCount
        LDX # FTab
        Names.Find();
        if (C)
        {
            PHA
            LDY # Field.Task
            LDA [Rec], Y
            if (NZ) { PLA } else { PLA entry(); }
        }
        LDA Tmp
        if (Z)                        // the first def
        {
            STZ Tmp2
            loop
            {
                LDA Tmp2
                CMP FCount
                if (Z) { break; }
                LDX # FTab
                Names.Point();
                LDY # Field.Task
                LDA [Rec], Y
                if (Z)
                {
                    LDA [Rec]         // not a hole
                    if (NZ)
                    {
                        LDA Tmp2
                        entry();
                        break;
                    }
                }
                INC Tmp2
            }
        }
        LDA Tmp
        if (Z)
        {
            LDA # OpCode.HALT
            STA [StrBuf]
            INC Tmp
        }
        // the header and the sizes, in CodeBuf
        LDY #0
        LDA #'V'
        STA [CodeBuf], Y
        INY
        LDA #'M'
        STA [CodeBuf], Y
        INY
        LDA #'B'
        STA [CodeBuf], Y
        INY
        LDA Hidden + 2                // the start, the functions, a statement's
        CMP #1
        LDA FCount
        ADC #1
        STA [CodeBuf], Y
        INY
        LDA #0
        STA [CodeBuf], Y
        INY
        STA [CodeBuf], Y
        INY
        LDA Tmp
        STA [CodeBuf], Y
        INY
        LDA #0
        STA [CodeBuf], Y
        INY
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            PHY
            LDX # FTab
            Names.Point();
            LDY # Field.Size
            LDA [Rec], Y
            PLY
            STA [CodeBuf], Y
            INY
            LDA #0
            STA [CodeBuf], Y
            INY
            INC Tmp2
        }
        LDA Hidden + 2
        if (NZ)
        {
            STA [CodeBuf], Y
            INY
            LDA #0
            STA [CodeBuf], Y
            INY
        }
        TYA
        LDX # CodeBuf
        putBytes();
        LDA Tmp
        LDX # StrBuf
        putBytes();
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDY # Field.Code
            LDA [Rec], Y
            STA File.SectorSourceL
            INY
            LDA [Rec], Y
            STA File.SectorSourceH
            INY
            LDA [Rec], Y
            STA File.TransferLengthL
            STZ File.TransferLengthH
            put();
            INC Tmp2
        }
        LDA Hidden + 2
        if (NZ)
        {
            STA File.TransferLengthL
            STZ File.TransferLengthH
            LDA Hidden
            STA File.SectorSourceL
            LDA Hidden + 1
            STA File.SectorSourceH
            put();
        }
        // Folio's part
        LDY #0
        LDA #'F'
        STA [CodeBuf], Y
        INY
        LDA #'O'
        STA [CodeBuf], Y
        INY
        LDA #'L'
        STA [CodeBuf], Y
        INY
        LDA #1
        STA [CodeBuf], Y
        INY
        LDA GCount
        STA [CodeBuf], Y
        INY
        LDA GUsed
        STA [CodeBuf], Y
        INY
        LDA FCount
        STA [CodeBuf], Y
        LDA #7
        LDX # CodeBuf
        putBytes();
        LDA GCount
        LDX # GTab
        putRecords();
        LDA FCount
        LDX # FTab
        putRecords();
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDY # Field.Src
            LDA [Rec], Y
            STA File.SectorSourceL
            INY
            LDA [Rec], Y
            STA File.SectorSourceH
            INY
            LDA [Rec], Y
            STA File.TransferLengthL
            INY
            LDA [Rec], Y
            STA File.TransferLengthH
            put();
            INC Tmp2
        }
        LDA # File.Flags.VM          // the shell runs it through vm
        File.EndSave();
        if (NC) { cannotSave(); }
        STZ Unsaved
    }

    // The start for function A (Rec: its record): ENTER n (its value and arguments, as zeros), CALL
    // it, then HALT; with tasks, its zeros dropped, LEAVE and STOP. Tmp: the bytes.
    entry()
    {
        ASL A
        CLC
        ADC #4
        PHA
        LDY # Field.Type
        LDA [Rec], Y
        if (NZ) { LDA #2 }
        LDY # Field.ArgBytes
        CLC
        ADC [Rec], Y
        STA Tmp2                      // n
        LDA # OpCode.ENTER
        stub();
        LDA Tmp2
        stub();
        LDA # OpCode.CALL
        stub();
        PLA
        stub();
        Tasks.Count();
        if (Z)
        {
            LDA # OpCode.HALT
            stub();
            return;
        }
        loop
        {
            LDA Tmp2
            CMP #2
            if (NC) { break; }
            LDA # OpCode.DROPW
            stub();
            DEC Tmp2
            DEC Tmp2
        }
        LDA Tmp2
        if (NZ)
        {
            LDA # OpCode.DROPB
            stub();
        }
        LDA # OpCode.LEAVE
        stub();
        LDA # OpCode.STOP
        stub();
    }

    // A into the start, StrBuf[Tmp]
    stub()
    {
        LDY Tmp
        STA [StrBuf], Y
        INC Tmp
    }

    nameToStr()
    {
        LDA #(ImageName % 256)
        STA ZP.STRL
        LDA #(ImageName / 256)
        STA ZP.STRH
    }

    // A bytes from the block whose pointer is at zero page X
    putBytes()
    {
        STA File.TransferLengthL
        STZ File.TransferLengthH
        LDA 0x00, X
        STA File.SectorSourceL
        LDA 0x01, X
        STA File.SectorSourceH
        put();
    }

    // A records (32 bytes each) from the table whose pointer is at zero page X
    putRecords()
    {
        STZ File.TransferLengthH
        ASL A ROL File.TransferLengthH
        ASL A ROL File.TransferLengthH
        ASL A ROL File.TransferLengthH
        ASL A ROL File.TransferLengthH
        ASL A ROL File.TransferLengthH
        STA File.TransferLengthL
        LDA 0x00, X
        STA File.SectorSourceL
        LDA 0x01, X
        STA File.SectorSourceH
        put();
    }

    put()
    {
        LDA File.TransferLengthL
        ORA File.TransferLengthH
        if (Z) { return; }
        File.AppendStream();
        if (NC) { cannotSave(); }
    }

    cannotSave()
    {
        STZ LineNo
        LDA #(MsgNoSave % 256)
        LDY #(MsgNoSave / 256)
        Text();
        LDA #(ImageName % 256)
        LDY #(ImageName / 256)
        Text();
        Print.NewLine();
        Fail();
    }

    // Reads the image, or makes it (and saves it) when there is none. A failure says so and
    // goes back (Fail).
    Load()
    {
        nameToStr();
        LDA # FileType.Any
        File.Exists();
        if (NC)
        {
            Save();
            return;
        }
        nameToStr();
        LDA # FileType.Any
        File.StartLoad();
        if (NC) { notImage(); }
        STZ ReadL
        STZ ReadH
        STZ File.TransferLengthL
        STZ File.TransferLengthH
        LDA #'V'
        expect();
        LDA #'M'
        expect();
        LDA #'B'
        expect();
        readByte();
        DEC A
        CMP #(MaxFunctions + 1)
        if (C) { notImage(); }       // none (the start is always there), or too many
        STA FCount
        readByte();
        STA CntL
        readByte();
        STA CntH
        LDA FCount                    // the sizes, into CodeBuf
        INC A
        ASL A
        STA Tmp
        LDY #0
        loop
        {
            readByte();
            STA [CodeBuf], Y
            INY
            CPY Tmp
            if (Z) { break; }
        }
        skip();                       // the data (there is none)
        LDY #0
        LDA [CodeBuf], Y
        STA CntL
        INY
        LDA [CodeBuf], Y
        STA CntH
        skip();                       // the start
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            INC A
            ASL A
            TAY
            LDA [CodeBuf], Y
            STA CntL
            STZ CntH
            STA ZP.ACCL
            STZ ZP.ACCH
            Memory.Allocate();
            if (NC) { noMemory(); }
            LDA Tmp2
            LDX # FTab
            Names.Point();
            LDY # Field.Code
            LDA ZP.IDXL
            STA [Rec], Y
            INY
            LDA ZP.IDXH
            STA [Rec], Y
            INY
            LDA CntL
            STA [Rec], Y
            readInto();
            INC Tmp2
        }
        LDA #'F'
        expect();
        LDA #'O'
        expect();
        LDA #'L'
        expect();
        LDA #1
        expect();
        readByte();
        CMP #(MaxGlobals + 1)
        if (C) { notImage(); }
        STA GCount
        readByte();
        STA GUsed
        readByte();                   // the functions: one fewer when a statement's was saved
        CMP FCount
        if (NZ)
        {
            INC A
            CMP FCount
            if (NZ) { notImage(); }
            DEC FCount
            LDA FCount                // its code goes
            LDX # FTab
            Names.Point();
            LDY # Field.Code
            LDA [Rec], Y
            STA ZP.IDXL
            INY
            LDA [Rec], Y
            STA ZP.IDXH
            Memory.Free();
        }
        STZ CntH                      // the globals' records
        LDA GCount
        ASL A ROL CntH
        ASL A ROL CntH
        ASL A ROL CntH
        ASL A ROL CntH
        ASL A ROL CntH
        STA CntL
        LDA GTabL
        STA ZP.IDXL
        LDA GTabH
        STA ZP.IDXH
        readInto();
        STZ Tmp2                      // the functions' records, but where their code is
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDY #0
            loop
            {
                readByte();
                CPY # Field.Code
                if (C)
                {
                    CPY # Field.SrcLen
                    if (NC) { INY continue; }
                }
                STA [Rec], Y
                INY
                CPY #32
                if (Z) { break; }
            }
            INC Tmp2
        }
        STZ Tmp2                      // the sources
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDY # Field.SrcLen
            LDA [Rec], Y
            STA CntL
            STA ZP.ACCL
            INY
            LDA [Rec], Y
            STA CntH
            STA ZP.ACCH
            Memory.Allocate();
            if (NC) { noMemory(); }
            LDY # Field.Src
            LDA ZP.IDXL
            STA [Rec], Y
            INY
            LDA ZP.IDXH
            STA [Rec], Y
            readInto();
            INC Tmp2
        }
    }

    // The next byte must be A
    expect()
    {
        STA Tmp
        readByte();
        CMP Tmp
        if (NZ) { notImage(); }
    }

    // CntL/H bytes into [IDX]
    readInto()
    {
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { break; }
            readByte();
            STA [ZP.IDX]
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            LDA CntL
            if (Z) { DEC CntH }
            DEC CntL
        }
    }

    // CntL/H bytes passed over
    skip()
    {
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { break; }
            readByte();
            LDA CntL
            if (Z) { DEC CntH }
            DEC CntL
        }
    }

    // A = the next byte of the file (the end of it: not an image). Preserves X, Y.
    readByte()
    {
        PHY
        PHX
        LDA ReadH
        CMP File.TransferLengthH
        if (Z)
        {
            LDA ReadL
            CMP File.TransferLengthL
            if (Z)
            {
                File.NextStream();
                if (NC) { notImage(); }
                STZ ReadL
                STZ ReadH
            }
        }
        LDY ReadL
        LDA File.FileDataBuffer, Y
        INC ReadL
        if (Z) { INC ReadH }
        PLX
        PLY
    }

    notImage()
    {
        STZ LineNo
        LDA #(MsgNotImage % 256)
        LDY #(MsgNotImage / 256)
        Text();
        LDA #(ImageName % 256)
        LDY #(ImageName / 256)
        Text();
        Print.NewLine();
        Fail();
    }

    noMemory()
    {
        LDA #(MsgMemory % 256)
        LDY #(MsgMemory / 256)
        Error();
    }
}

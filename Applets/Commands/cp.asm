program Cp
{
    // cp from to, cp from... folder: copies a file, or files into a folder under their own
    // names, as Ken's cp. The copy keeps the file's flags (a program stays a program) and
    // replaces a file called 'to'. With several files the last path must be a folder ("not a
    // directory"). A file that cannot be copied is reported ("path: message") and cp goes on.
    // Each file passes through RAM (one file can be open at a time): up to about 50K.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Path"
    uses "../System/Print"
    uses "../System/Report"

    const byte fromL  = 0x60;
    const byte fromH  = 0x61;
    const byte toL    = 0x62;
    const byte toH    = 0x63;
    const byte dataL  = 0x64;
    const byte dataH  = 0x65;
    const byte sizeL  = 0x66;
    const byte sizeH  = 0x67;
    const byte flags  = 0x68;
    const byte last   = 0x69;           // the index of 'to'
    const byte index  = 0x6A;
    const byte folder = 0x6B;           // 'to' is a folder
    const byte bufL   = 0x6C;           // the joined path (64 bytes)
    const byte bufH   = 0x6D;
    const byte lenL   = 0x6E;           // the file's length
    const byte lenH   = 0x6F;

    Hopper()
    {
        Args.Count();
        DEC
        STA last
        CMP #2
        if (NC)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        Args.GetArg();
        LDA ZP.STRL
        STA toL
        LDA ZP.STRH
        STA toH
        LDA #64                         // the joined path's buffer
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA bufL
        LDA ZP.IDXH
        STA bufH
        STZ folder
        setTo();
        LDA # File.FileType.Folder
        File.Exists();
        if (C)
        {
            INC folder
        }
        else
        {
            LDA ZP.LastError
            if (NZ) { return; }
            LDA last
            CMP #3
            if (C)                      // several: 'to' must be a folder
            {
                setTo();
                LDA # Report.NotADirectory
                Report.Error();
                return;
            }
        }
        Memory.Maximum();               // the data: the largest block left
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA dataL
        LDA ZP.IDXH
        STA dataH
        LDA ZP.ACCL
        STA sizeL                       // (the most a file can be)
        LDA ZP.ACCH
        STA sizeH
        LDA #1
        STA index
        loop
        {
            LDA index
            CMP last
            if (Z) { break; }
            Args.GetArg();
            LDA ZP.STRL
            STA fromL
            LDA ZP.STRH
            STA fromH
            copyOne();
            if (NC)
            {
                setFrom();
                LDA ZP.LastError
                Report.Error();
            }
            INC index
        }
    }

    // from to 'to', or into it. C clear on an error.
    copyOne()
    {
        // the source's flags
        STZ flags
        setFrom();
        LDA # File.FileType.Folder
        File.Exists();
        if (C)
        {
            LDA #0x1A                   // ErrorID.IsADirectory
            STA ZP.LastError
            CLC
            return;
        }
        setFrom();
        LDA # File.FileType.Executable
        File.Exists();
        if (C) { LDA # File.Flags.Executable STA flags }
        setFrom();
        LDA # File.FileType.VM
        File.Exists();
        if (C) { LDA # File.Flags.VM TSB flags }
        // the whole file into RAM
        LDA dataL
        STA ZP.IDXL
        LDA dataH
        STA ZP.IDXH
        LDA sizeL
        STA ZP.ACCL
        LDA sizeH
        STA ZP.ACCH
        setFrom();
        LDA # File.FileType.Any
        File.Load();                    // ACC = its length
        if (NC) { return; }
        LDA ZP.ACCL
        STA lenL
        LDA ZP.ACCH
        STA lenH
        // and out again: to 'to', or into it under its own name
        setTo();
        LDA folder
        if (NZ)
        {
            LDA toL
            STA ZP.IDYL
            LDA toH
            STA ZP.IDYH
            LDA bufL
            STA ZP.IDXL
            LDA bufH
            STA ZP.IDXH
            setFrom();
            Path.Join();
            if (NC)
            {
                LDA #0x12               // ErrorID.FilenameTooLong
                STA ZP.LastError
                return;
            }
        }
        File.StartSave();
        if (NC) { return; }
        LDA lenL
        STA File.TransferLengthL
        LDA lenH
        STA File.TransferLengthH
        LDA dataL
        STA File.SectorSourceL
        LDA dataH
        STA File.SectorSourceH
        File.AppendStream();
        if (NC) { return; }
        LDA flags
        File.EndSave();
    }

    setFrom()
    {
        LDA fromL
        STA ZP.STRL
        LDA fromH
        STA ZP.STRH
    }

    setTo()
    {
        LDA toL
        STA ZP.STRL
        LDA toH
        STA ZP.STRH
    }
}

program Cp
{
    // cp from to: copies a file, or into the folder 'to' under its own name, as Ken's cp. The
    // copy keeps the file's flags (a program stays a program) and replaces a file called 'to'.
    // The whole file passes through RAM (one file can be open at a time): up to about 50K.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Path"

    const byte fromL  = 0x60;
    const byte fromH  = 0x61;
    const byte toL    = 0x62;
    const byte toH    = 0x63;
    const byte dataL  = 0x64;
    const byte dataH  = 0x65;
    const byte sizeL  = 0x66;
    const byte sizeH  = 0x67;
    const byte flags  = 0x68;

    Hopper()
    {
        LDA #1
        Args.GetArg();
        if (NC) { usage(); return; }
        LDA ZP.STRL
        STA fromL
        LDA ZP.STRH
        STA fromH
        LDA #2
        Args.GetArg();
        if (NC) { usage(); return; }
        LDA ZP.STRL
        STA toL
        LDA ZP.STRH
        STA toH
        // the source's flags
        STZ flags
        setFrom();
        LDA # File.FileType.Folder
        File.Exists();
        if (C)
        {
            LDA #0x1A                   // ErrorID.IsADirectory
            STA ZP.LastError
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
        // into a folder: the folder, '/', the source's name
        LDA toL
        STA ZP.STRL
        LDA toH
        STA ZP.STRH
        LDA # File.FileType.Folder
        File.Exists();
        if (C)
        {
            LDA toL
            STA ZP.IDYL
            LDA toH
            STA ZP.IDYH
            LDA #64
            STA ZP.ACCL
            STZ ZP.ACCH
            Memory.Allocate();
            if (NC) { return; }
            setFrom();
            Path.Join();
            if (NC)
            {
                LDA #0x12               // ErrorID.FilenameTooLong
                STA ZP.LastError
                return;
            }
            LDA ZP.STRL
            STA toL
            LDA ZP.STRH
            STA toH
        }
        LDA ZP.LastError
        if (NZ) { return; }
        // the whole file into RAM
        Memory.Maximum();
        Memory.Allocate();              // the largest block
        if (NC) { return; }
        LDA ZP.IDXL
        STA dataL
        LDA ZP.IDXH
        STA dataH
        setFrom();
        LDA # File.FileType.Any
        File.Load();                    // IDX = where, ACC = the most
        if (NC) { return; }
        LDA ZP.ACCL
        STA sizeL
        LDA ZP.ACCH
        STA sizeH
        // and out again
        LDA toL
        STA ZP.STRL
        LDA toH
        STA ZP.STRH
        File.StartSave();
        if (NC) { return; }
        LDA dataL
        STA File.SectorSourceL
        LDA dataH
        STA File.SectorSourceH
        LDA sizeL
        STA File.TransferLengthL
        LDA sizeH
        STA File.TransferLengthH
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

    usage()
    {
        LDA #0x11                       // ErrorID.FilenameExpected
        STA ZP.LastError
    }
}

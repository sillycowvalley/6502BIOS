program Mv
{
    // mv from to, mv from... folder: renames a file, or moves files into a folder under their
    // own names, as Ken's mv. No data moves. A file already called 'to' is refused ("file
    // exists"); folders are not moved ("is a directory"). With several files the last path must be
    // a folder ("not a directory"). A file that cannot be moved is reported ("path: message") and
    // mv goes on with the next.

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
    const byte last   = 0x64;           // the index of 'to'
    const byte index  = 0x65;
    const byte folder = 0x66;           // 'to' is a folder
    const byte bufL   = 0x67;           // the joined path (64 bytes)
    const byte bufH   = 0x68;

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
        STZ folder
        LDA # File.FileType.Folder
        File.Exists();
        if (C)
        {
            INC folder
            LDA #64
            STA ZP.ACCL
            STZ ZP.ACCH
            Memory.Allocate();
            if (NC) { return; }
            LDA ZP.IDXL
            STA bufL
            LDA ZP.IDXH
            STA bufH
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
            moveOne();
            if (NC)
            {
                LDA fromL
                STA ZP.STRL
                LDA fromH
                STA ZP.STRH
                LDA ZP.LastError
                Report.Error();
            }
            INC index
        }
    }

    // from to 'to', or into it. C clear on an error.
    moveOne()
    {
        setTo();
        LDA folder
        if (NZ)                         // into the folder
        {
            LDA ZP.STRL
            STA ZP.IDYL
            LDA ZP.STRH
            STA ZP.IDYH
            LDA bufL
            STA ZP.IDXL
            LDA bufH
            STA ZP.IDXH
            LDA fromL
            STA ZP.STRL
            LDA fromH
            STA ZP.STRH
            Path.Join();
            if (NC)
            {
                LDA #0x12               // ErrorID.FilenameTooLong
                STA ZP.LastError
                return;
            }
        }
        LDA ZP.STRL                     // IDX = the new path
        STA ZP.IDXL
        LDA ZP.STRH
        STA ZP.IDXH
        LDA fromL
        STA ZP.STRL
        LDA fromH
        STA ZP.STRH
        File.Rename();
    }

    setTo()
    {
        LDA toL
        STA ZP.STRL
        LDA toH
        STA ZP.STRH
    }
}

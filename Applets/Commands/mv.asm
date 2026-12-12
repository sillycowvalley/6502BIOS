program Mv
{
    // mv from to: renames a file, or moves it into the folder 'to' under its own name, as Ken's
    // mv. No data moves. A file already called 'to' is refused ("file exists"); folders are not
    // moved ("is a directory").

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Path"

    const byte fromL = 0x60;
    const byte fromH = 0x61;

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
        LDA # File.FileType.Folder
        File.Exists();
        if (C)                          // into the folder
        {
            LDA ZP.STRL
            STA ZP.IDYL
            LDA ZP.STRH
            STA ZP.IDYH
            LDA #64
            STA ZP.ACCL
            STZ ZP.ACCH
            Memory.Allocate();
            if (NC) { return; }
            LDA fromL
            STA ZP.STRL
            LDA fromH
            STA ZP.STRH
            Path.Join();
            if (NC) { tooLong(); return; }
        }
        LDA ZP.LastError
        if (NZ) { return; }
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

    usage()
    {
        LDA #0x11                       // ErrorID.FilenameExpected
        STA ZP.LastError
    }

    tooLong()
    {
        LDA #0x12                       // ErrorID.FilenameTooLong
        STA ZP.LastError
    }
}

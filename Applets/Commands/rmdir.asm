program Rmdir
{
    // rmdir path...: removes each folder, which must be empty and not the current folder.
    // A file is refused with "file not found" (it is not a folder), as Ken's rmdir.
    // A path that cannot be removed is reported ("path: message") and rmdir goes on.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Report"

    const byte index = 0x60;
    const byte argL  = 0x61;
    const byte argH  = 0x62;

    Hopper()
    {
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA ZP.STRL
            STA argL
            LDA ZP.STRH
            STA argH
            LDA # File.FileType.Folder
            File.Exists();
            if (C)
            {
                LDA argL
                STA ZP.STRL
                LDA argH
                STA ZP.STRH
                File.Delete();          // DirectoryNotEmpty if it is not empty
            }
            else
            {
                LDA ZP.LastError
                if (Z)
                {
                    LDA #0x10           // ErrorID.FileNotFound: no such folder
                    STA ZP.LastError
                }
                CLC
            }
            if (NC)
            {
                LDA argL
                STA ZP.STRL
                LDA argH
                STA ZP.STRH
                LDA ZP.LastError
                Report.Error();
            }
            INC index
        }
        LDA index
        CMP #1
        if (Z)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
        }
    }
}

program Rmdir
{
    // rmdir path...: removes each folder, which must be empty and not the current folder.
    // A file is refused with "file not found" (it is not a folder), as Ken's rmdir.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"

    const byte index = 0x60;

    Hopper()
    {
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA # File.FileType.Folder
            File.Exists();
            if (NC)
            {
                LDA ZP.LastError
                if (Z)
                {
                    LDA #0x10           // ErrorID.FileNotFound: no such folder
                    STA ZP.LastError
                }
                return;
            }
            File.Delete();              // DirectoryNotEmpty if it is not empty
            if (NC) { return; }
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

program Mkdir
{
    // mkdir path...: makes each folder. The folder it goes in must exist; a name that exists
    // already (file or folder) is refused with "file exists". As Ken's mkdir, without -p.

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
            LDA # File.FileType.Any
            File.Exists();
            if (C)
            {
                LDA #0x1B                // ErrorID.FileExists: the shell says so
                STA ZP.LastError
                return;
            }
            LDA ZP.LastError
            if (NZ) { return; }         // a bad path
            File.StartSave();
            if (NC) { return; }
            LDA # File.Flags.Folder
            File.EndSave();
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

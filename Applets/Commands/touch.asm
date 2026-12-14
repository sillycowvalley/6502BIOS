program Touch
{
    // touch path...: makes each file that is not there, empty, as Ken's touch. A file that is there
    // is left as it is: the board has no clock, so there is no time to set. A folder is refused
    // ("is a directory").
    // A path that cannot be made is reported ("path: message") and touch goes on with the next.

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
            if (C)                      // a folder cannot be touched
            {
                setArg();
                LDA #0x1A               // ErrorID.IsADirectory
                Report.Error();
                INC index
                continue;
            }
            setArg();
            LDA # File.FileType.Any
            File.Exists();
            if (NC)
            {
                LDA ZP.LastError
                if (Z)
                {
                    setArg();
                    File.StartSave();
                    if (C)
                    {
                        LDA # File.Flags.Data
                        File.EndSave();
                    }
                }
                LDA ZP.LastError
                if (NZ)
                {
                    setArg();
                    LDA ZP.LastError
                    Report.Error();
                }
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

    setArg()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
    }
}

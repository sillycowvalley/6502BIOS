program Mkdir
{
    // mkdir [-p] path...: makes each folder, as Ken's mkdir. The folder it goes in must exist; a
    // name that exists already (file or folder) is refused with "file exists".
    // -p: makes the folders on the way too, and a folder that exists already is no error.
    // A path that cannot be made is reported ("path: message") and mkdir goes on with the next.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Report"

    const byte index   = 0x60;
    const byte parents = 0x61;
    const byte count   = 0x62;
    const byte argL    = 0x63;
    const byte argH    = 0x64;
    const byte cut     = 0x65;          // -p: where the path is cut

    Hopper()
    {
        STZ parents
        STZ count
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
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'p'
                if (Z) { STA parents }
            }
            else
            {
                INC count
                LDA parents
                if (Z)
                {
                    makeOne();
                }
                else
                {
                    makeAll();
                }
                if (NC)
                {
                    setArg();
                    LDA ZP.LastError
                    Report.Error();
                }
            }
            INC index
        }
        LDA count
        if (Z)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
        }
    }

    // -p: each folder on the way (the path cut after each part), then the path itself
    makeAll()
    {
        LDY #0
        loop
        {
            INY                         // to the next '/' (one at the start is the root)
            LDA [argL], Y
            if (Z) { break; }
            CMP #'/'
            if (NZ) { continue; }
            DEY
            LDA [argL], Y
            INY
            CMP #'/'
            if (Z) { continue; }        // "a//b"
            STY cut
            LDA #0
            STA [argL], Y
            makeOne();
            PHP
            LDY cut
            LDA #'/'
            STA [argL], Y
            PLP
            if (NC) { return; }
        }
        DEY                             // a '/' at the end: already made
        LDA [argL], Y
        CMP #'/'
        if (Z) { SEC return; }
        makeOne();
    }

    // the folder at arg, if it is not there (-p) or refused if it is. C clear on an error.
    makeOne()
    {
        LDA parents
        if (NZ)
        {
            setArg();
            LDA # File.FileType.Folder
            File.Exists();
            if (C) { return; }          // there already
        }
        setArg();
        LDA # File.FileType.Any
        File.Exists();
        if (C)
        {
            LDA #0x1B                   // ErrorID.FileExists
            STA ZP.LastError
            CLC
            return;
        }
        LDA ZP.LastError
        if (NZ) { CLC return; }         // a bad path
        setArg();
        File.StartSave();
        if (NC) { return; }
        LDA # File.Flags.Folder
        File.EndSave();
    }

    setArg()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
    }
}

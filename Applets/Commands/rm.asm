program Rm
{
    // rm [-r] path...: removes each file, or folder if it is empty (and not the current folder),
    // as Ken's rm. -r: a folder is emptied first (everything in it, folders too), then removed;
    // the root, the current folder and a folder it is in are refused ("cannot remove").
    // A path that cannot be removed is reported ("path: message") and rm goes on with the next.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Report"

    const byte index   = 0x60;
    const byte recurse = 0x61;
    const byte count   = 0x62;
    const byte argL    = 0x63;
    const byte argH    = 0x64;
    const byte hereL   = 0x65;          // the current folder's path (64 bytes)
    const byte hereH   = 0x66;
    const byte pathL   = 0x67;          // the folder being emptied (64 bytes)
    const byte pathH   = 0x68;
    const byte topEnd  = 0x69;          // the length of the folder named

    Hopper()
    {
        STZ recurse
        STZ pathH
        STZ count
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z) { STA recurse }
            }
            else
            {
                INC count
                removeOne();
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

    // STR = a path
    removeOne()
    {
        LDA ZP.STRL
        STA argL
        LDA ZP.STRH
        STA argH
        LDA recurse
        if (NZ) { removeTree(); return; }
        deleteArg();
    }

    // -r: the folder at arg and everything in it, or the file
    removeTree()
    {
        LDA pathH
        if (Z)                          // the buffers, the first time
        {
            LDA #128
            STA ZP.ACCL
            STZ ZP.ACCH
            Memory.Allocate();
            if (NC) { reportArg(); return; }
            LDA ZP.IDXL
            STA hereL
            CLC
            ADC #64
            STA pathL
            LDA ZP.IDXH
            STA hereH
            ADC #0
            STA pathH
            LDA #64
            File.DirName();             // IDX = here
            if (NC) { reportArg(); return; }
        }
        // the folder's own path, through cd (so "." and ".." are worked out), then back
        setArg();
        File.DirChange();
        if (NC)                         // not a folder
        {
            STZ ZP.LastError
            deleteArg();
            return;
        }
        LDA pathL
        STA ZP.IDXL
        LDA pathH
        STA ZP.IDXH
        LDA #64
        File.DirName();
        PHP
        LDA hereL
        STA ZP.STRL
        LDA hereH
        STA ZP.STRH
        File.DirChange();
        PLP
        if (NC) { reportArg(); return; }
        // not the root, the current folder or a folder it is in
        LDY #1
        LDA [pathL], Y
        if (Z) { refuse(); return; }
        LDY #0
        loop
        {
            LDA [pathL], Y
            if (Z)
            {
                LDA [hereL], Y          // here is path, or in it
                if (Z) { refuse(); return; }
                CMP #'/'
                if (Z) { refuse(); return; }
                break;
            }
            CMP [hereL], Y
            if (NZ) { break; }
            INY
        }
        length();
        STY topEnd
        // empty it: remove the first entry, or go into it if it is a folder; remove a folder
        // once it is empty and go back up, until the folder named is gone
        loop
        {
            setPath();
            STZ ZP.ACCL
            STZ ZP.ACCH
            File.Entry();
            if (NC)                     // empty
            {
                LDA ZP.LastError
                if (NZ) { reportPath(); return; }
                removePath();
                if (NC) { return; }
                length();
                CPY topEnd
                if (Z) { return; }      // the folder named: done
                up();
                continue;
            }
            PHA                         // its flags
            length();                   // add '/' and the name
            LDA #'/'
            STA [pathL], Y
            INY
            LDX #0
            loop
            {
                PHY
                TXA
                TAY
                LDA [ZP.STR], Y
                PLY
                STA [pathL], Y
                CMP #0
                if (Z) { break; }
                INX
                INY
                CPY #63
                if (Z)
                {
                    LDA #0
                    STA [pathL], Y
                    PLA
                    LDA #0x12           // ErrorID.FilenameTooLong
                    STA ZP.LastError
                    reportPath();
                    return;
                }
            }
            PLA
            AND # File.Flags.Folder
            if (Z)                      // a file: remove it
            {
                removePath();
                if (NC) { return; }
                up();
            }
        }
    }

    deleteArg()
    {
        setArg();
        File.Delete();
        if (NC) { reportArg(); }
    }

    // removes path: C clear (reported) if it fails
    removePath()
    {
        setPath();
        File.Delete();
        if (NC) { reportPath(); CLC }
    }

    // path = its parent (cuts at the last '/')
    up()
    {
        length();
        loop
        {
            DEY
            LDA [pathL], Y
            CMP #'/'
            if (Z) { break; }
        }
        LDA #0
        STA [pathL], Y
    }

    // Y = path's length
    length()
    {
        LDY #0
        loop
        {
            LDA [pathL], Y
            if (Z) { break; }
            INY
        }
    }

    refuse()
    {
        setArg();
        LDA # Report.CannotRemove
        Report.Error();
    }

    reportArg()
    {
        setArg();
        LDA ZP.LastError
        Report.Error();
    }

    reportPath()
    {
        setPath();
        LDA ZP.LastError
        Report.Error();
    }

    setArg()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
    }

    setPath()
    {
        LDA pathL
        STA ZP.STRL
        LDA pathH
        STA ZP.STRH
    }
}

program Du
{
    // du [-s] [-a] [path...]: the bytes a folder uses on the disk, with everything in it and in
    // its folders, as Ken's du: each folder in it (after the folders in that one), then the folder
    // itself, one a line: the bytes, a tab, the path. -s: only the folder named; -a: a line for
    // every file too. A file named prints its own. Bytes on the disk: each file takes whole
    // 512-byte sectors, as df counts them. No path: the current folder ("."). The walk keeps one
    // path and, for each level, its next entry and its bytes so far (32 levels): no recursion.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Report"

    const byte index   = 0x60;
    const byte summary = 0x61;          // -s
    const byte count   = 0x62;          // paths given
    const byte argL    = 0x63;
    const byte argH    = 0x64;
    const byte pathL   = 0x65;          // the folder being added up (64 bytes)
    const byte pathH   = 0x66;
    const byte entL    = 0x67;          // each level's next entry (2 bytes a level, 32 levels)
    const byte entH    = 0x68;
    const byte totL    = 0x69;          // each level's bytes (4 bytes a level)
    const byte totH    = 0x6A;
    const byte depth   = 0x6B;
    const byte flags   = 0x6C;
    const byte every   = 0x6D;          // -a

    const string here = ".";

    Hopper()
    {
        STZ summary
        STZ every
        STZ count
        STZ ZP.ACCL                     // the path, then the levels: 64 + 64 + 128
        LDA #1
        STA ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA pathL
        LDA ZP.IDXH
        STA pathH
        CLC
        LDA ZP.IDXL
        ADC #64
        STA entL
        LDA ZP.IDXH
        ADC #0
        STA entH
        CLC
        LDA ZP.IDXL
        ADC #128
        STA totL
        LDA ZP.IDXH
        ADC #0
        STA totH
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
                CMP #'s'
                if (Z) { STA summary }
                CMP #'a'
                if (Z) { STA every }
            }
            else
            {
                INC count
                duOne();
            }
            INC index
        }
        LDA count
        if (Z)
        {
            LDA #(here % 256)
            STA ZP.STRL
            LDA #(here / 256)
            STA ZP.STRH
            duOne();
        }
    }

    // STR = a path
    duOne()
    {
        LDA ZP.STRL
        STA argL
        LDA ZP.STRH
        STA argH
        LDY #0                          // path = arg
        loop
        {
            LDA [argL], Y
            STA [pathL], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                LDA #0x12               // ErrorID.FilenameTooLong
                STA ZP.LastError
                report();
                return;
            }
        }
        STZ depth
        clearLevel();
        // a folder? ("/", "." and ".." are not found by Exists, but have entries)
        setPath();
        LDA # File.FileType.Folder
        File.Exists();
        if (NC)
        {
            STZ ZP.LastError
            setPath();
            LDA # File.FileType.Any
            File.Exists();
            if (C)                      // a file: its own size
            {
                setPath();
                LDA # File.FileType.Any
                File.Size();
                if (NC) { report(); return; }
                addTop();
                show();
                return;
            }
            STZ ZP.LastError
            setPath();
            STZ ZP.ACCL
            STZ ZP.ACCH
            File.Entry();
            LDA ZP.LastError
            if (NZ) { report(); return; }
        }
        loop
        {
            // the next entry of the folder at this level
            setPath();
            LDA depth
            ASL
            TAY
            LDA [entL], Y
            STA ZP.ACCL
            INY
            LDA [entL], Y
            STA ZP.ACCH
            File.Entry();
            if (C)
            {
                STA flags
                LDA depth               // the next time, the one after it
                ASL
                TAY
                CLC
                LDA ZP.ACCL
                ADC #1
                STA [entL], Y
                INY
                LDA ZP.ACCH
                ADC #0
                STA [entL], Y
                LDA flags
                AND # File.Flags.Folder
                if (NZ)
                {
                    down();             // a folder: into it
                    continue;
                }
                addTop();               // a file
                LDA every
                if (NZ)                 // -a: its line too
                {
                    append();
                    if (C)
                    {
                        STZ ZP.TOP0     // (addTop left TOP in whole sectors)
                        line();
                        cut();
                    }
                }
                continue;
            }
            LDA ZP.LastError            // the folder is done
            if (NZ) { report(); STZ ZP.LastError }
            LDA summary
            if (Z) { show(); }
            else
            {
                LDA depth
                if (Z) { show(); }
            }
            LDA depth
            if (Z) { return; }
            up();
        }
    }

    // a folder: path += "/" + its name (STR), and a new level. Too long: reported, not gone into.
    down()
    {
        append();
        if (NC) { return; }
        LDA depth
        CMP #31
        if (Z) { cut(); return; }       // too deep (cannot be: a path holds 31 at most)
        INC depth
        clearLevel();
    }

    // path += "/" + the name at STR. C clear (reported) if it does not fit.
    append()
    {
        LDY #0
        loop
        {
            LDA [pathL], Y
            if (Z) { break; }
            INY
        }
        PHY                             // where it ends now
        DEY
        LDA [pathL], Y                  // no '/' after one ("/", "d/")
        INY
        CMP #'/'
        if (NZ)
        {
            LDA #'/'
            STA [pathL], Y
            INY
        }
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
                setPath();
                LDA #0x12               // ErrorID.FilenameTooLong
                Report.Error();
                PLY
                LDA #0
                STA [pathL], Y          // back as it was
                CLC
                return;
            }
        }
        PLY
        SEC
    }

    // the level is done: add its bytes to the level above, and back to that folder
    up()
    {
        LDA depth                       // Y = the level above's bytes
        DEC
        ASL
        ASL
        TAY
        LDX #4
        CLC
        loop
        {
            INY                         // this level's byte
            INY
            INY
            INY
            LDA [totL], Y
            DEY
            DEY
            DEY
            DEY
            ADC [totL], Y               // (INY, DEY and DEX keep the carry)
            STA [totL], Y
            INY
            DEX
            if (Z) { break; }
        }
        DEC depth
        cut();
    }

    // path = its folder: cut at its last '/' ("/bin" back to "/")
    cut()
    {
        LDY #0
        LDX #0
        loop
        {
            LDA [pathL], Y
            if (Z) { break; }
            CMP #'/'
            if (Z) { TYA TAX }
            INY
        }
        TXA
        if (Z) { INC }
        TAY
        LDA #0
        STA [pathL], Y
    }

    // this level: from its first entry, no bytes yet
    clearLevel()
    {
        LDA depth
        ASL
        TAY
        LDA #0
        STA [entL], Y
        INY
        STA [entL], Y
        LDA depth
        ASL
        ASL
        TAY
        LDA #0
        STA [totL], Y
        INY
        STA [totL], Y
        INY
        STA [totL], Y
        INY
        STA [totL], Y
    }

    // this level's bytes += TOP rounded up to whole sectors (TOP1-3 left rounded)
    addTop()
    {
        CLC                             // TOP + 511, then the low 9 bits cleared
        LDA ZP.TOP0
        ADC #0xFF
        LDA ZP.TOP1
        ADC #0x01
        AND #0xFE
        STA ZP.TOP1
        LDA ZP.TOP2
        ADC #0
        STA ZP.TOP2
        LDA ZP.TOP3
        ADC #0
        STA ZP.TOP3
        LDA depth
        ASL
        ASL
        TAY
        INY                             // (byte 0 stays 0: whole sectors)
        CLC
        LDA [totL], Y
        ADC ZP.TOP1
        STA [totL], Y
        INY
        LDA [totL], Y
        ADC ZP.TOP2
        STA [totL], Y
        INY
        LDA [totL], Y
        ADC ZP.TOP3
        STA [totL], Y
    }

    // "bytes<tab>path" for this level
    show()
    {
        LDA depth
        ASL
        ASL
        TAY
        LDA [totL], Y
        STA ZP.TOP0
        INY
        LDA [totL], Y
        STA ZP.TOP1
        INY
        LDA [totL], Y
        STA ZP.TOP2
        INY
        LDA [totL], Y
        STA ZP.TOP3
        line();
    }

    // "TOP<tab>path"
    line()
    {
        Long.Print();
        LDA #0x09
        Print.Char();
        setPath();
        Print.String();
        Print.NewLine();
    }

    report()
    {
        setPath();
        LDA ZP.LastError
        Report.Error();
    }

    setPath()
    {
        LDA pathL
        STA ZP.STRL
        LDA pathH
        STA ZP.STRH
    }
}

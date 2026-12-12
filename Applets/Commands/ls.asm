program Ls
{
    // ls [-l] [path]: lists a folder (the current one when no path is given), one entry a
    // line in the order they are on the disk, a folder's name with '/' after it.
    // -l: also the length, and 'x' for a program or 'v' for a VM program.
    // As Ken's ls, but not sorted and without dates (the board has no clock).

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Print"

    const byte longForm = 0x60;
    const byte pathL    = 0x61;
    const byte pathH    = 0x62;
    const byte entryL   = 0x63;
    const byte entryH   = 0x64;
    const byte flags    = 0x65;
    const byte index    = 0x66;

    const string here = "";

    Hopper()
    {
        STZ longForm
        LDA #(here % 256)
        STA pathL
        LDA #(here / 256)
        STA pathH
        LDA #1
        STA index
        loop                            // the options and the path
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
                CMP #'l'
                if (Z) { INC longForm }
            }
            else
            {
                LDA ZP.STRL
                STA pathL
                LDA ZP.STRH
                STA pathH
            }
            INC index
        }
        STZ entryL
        STZ entryH
        loop
        {
            LDA pathL
            STA ZP.STRL
            LDA pathH
            STA ZP.STRH
            LDA entryL
            STA ZP.ACCL
            LDA entryH
            STA ZP.ACCH
            File.Entry();
            if (NC) { break; }
            STA flags
            LDA ZP.ACCL
            STA entryL
            LDA ZP.ACCH
            STA entryH
            showEntry();
            INC entryL
            if (Z) { INC entryH }
        }
    }

    // STR = the name, TOP = the length, flags.
    showEntry()
    {
        LDY #0                          // the name's length
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            INY
        }
        PHY
        Print.String();
        PLY
        LDA flags
        AND # File.Flags.Folder
        if (NZ)
        {
            LDA #'/'
            Print.Char();
            INY
        }
        LDA longForm
        if (NZ)
        {
            STY index                   // pad to 17 columns
            SEC
            LDA #17
            SBC index
            TAY
            Print.Spaces();
            Long.Print();
            LDA flags
            if (MI)
            {
                Print.Space();
                LDA #'x'
                Print.Char();
            }
            else
            {
                AND # File.Flags.VM
                if (NZ)
                {
                    Print.Space();
                    LDA #'v'
                    Print.Char();
                }
            }
        }
        Print.NewLine();
    }
}

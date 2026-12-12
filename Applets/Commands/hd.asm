program Hd
{
    // hd path: prints the file in hex, 16 bytes to a line, each line led by its offset
    // ("0180: 4C 23 0B ..."), so a file on the card can be checked byte for byte.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"

    const byte offsetL = 0x60;     // offset of the next byte in the file
    const byte offsetH = 0x61;
    const byte index   = 0x62;     // next byte in FileDataBuffer

    Hopper()
    {
        LDA #1
        Args.GetArg();
        if (NC)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC) { return; }
        STZ offsetL
        STZ offsetH
        loop
        {
            File.NextStream();
            if (NC) { break; }
            STZ index
            loop
            {
                LDA index
                CMP File.TransferLengthL
                if (Z)
                {
                    LDA File.TransferLengthH
                    if (Z) { break; }   // fewer than 256
                }
                LDA offsetL
                AND #0x0F
                if (Z)                  // a new line: its offset
                {
                    LDA offsetH
                    Print.Hex();
                    LDA offsetL
                    Print.Hex();
                    LDA #':'
                    Print.Char();
                }
                Print.Space();
                LDX index
                LDA File.FileDataBuffer, X
                Print.Hex();
                INC offsetL
                if (Z) { INC offsetH }
                LDA offsetL
                AND #0x0F
                if (Z) { Print.NewLine(); }
                INC index
                if (Z) { break; }       // all 256
            }
        }
        LDA offsetL
        AND #0x0F
        if (NZ) { Print.NewLine(); }
    }
}

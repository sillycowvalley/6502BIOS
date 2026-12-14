program Cat
{
    // cat path...: prints each file in turn, as Ken's cat (to the console: there are no pipes).
    // A file that cannot be read is reported ("path: message") and cat goes on with the next.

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
            LDA # File.FileType.Any
            File.StartLoad();
            if (NC) { report(); INC index continue; }
            loop
            {
                File.NextStream();
                if (NC) { break; }
                LDX #0
                loop
                {
                    CPX File.TransferLengthL
                    if (Z)
                    {
                        LDA File.TransferLengthH
                        if (Z) { break; }   // fewer than 256
                    }
                    LDA File.FileDataBuffer, X
                    PHX
                    Print.Char();
                    PLX
                    INX
                    if (Z) { break; }       // all 256
                }
            }
            LDA ZP.LastError
            if (NZ) { report(); }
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

    report()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
        LDA ZP.LastError
        Report.Error();
    }
}

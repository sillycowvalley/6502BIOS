unit Stream
{
    // Reads a file a byte at a time, through File.NextStream's 256-byte buffer, for the /bin
    // commands that look at text (more, head, tail, wc, grep). One file at a time.

    const byte leftL = 0x5A;            // bytes left in the buffer
    const byte leftH = 0x5B;
    const byte pos   = 0x5C;            // the next one
    const byte Shown = 0x5D;            // Header: a file has been Shown (clear it at the start)

    const string headerOpen  = "==> ";
    const string headerClose = " <==\n";

    // For several files (head, tail, more): "==> path <==", after an empty line from the second.
    // In: STR = path.
    Header()
    {
        LDA Shown
        if (NZ) { Print.NewLine(); }
        INC Shown
        LDA ZP.STRH
        PHA
        LDA ZP.STRL
        PHA
        LDA #(headerOpen % 256)
        STA ZP.STRL
        LDA #(headerOpen / 256)
        STA ZP.STRH
        Print.String();
        PLA
        STA ZP.STRL
        PLA
        STA ZP.STRH
        Print.String();
        LDA #(headerClose % 256)
        STA ZP.STRL
        LDA #(headerClose / 256)
        STA ZP.STRH
        Print.String();
    }

    // In: STR = path. Out: C set if it is open, clear with LastError.
    Open()
    {
        STZ leftL
        STZ leftH
        LDA # File.FileType.Any
        File.StartLoad();
    }

    // Out: C set and A = the next byte; C clear at the end (LastError on a disk error). Keeps Y.
    Next()
    {
        LDA leftL
        ORA leftH
        if (Z)
        {
            PHY
            File.NextStream();
            PLY
            if (NC) { return; }
            LDA File.TransferLengthL
            STA leftL
            LDA File.TransferLengthH
            STA leftH
            STZ pos
            ORA leftL
            if (Z) { CLC return; }
        }
        LDA leftL
        if (Z) { DEC leftH }
        DEC leftL
        LDX pos
        INC pos
        LDA File.FileDataBuffer, X
        SEC
    }
}

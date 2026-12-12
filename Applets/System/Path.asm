unit Path
{
    // Paths for the /bin commands: '/' separates folders.

    // IDX = buffer (64 bytes), IDY = a folder's path, STR = a path. Writes the folder, '/' and
    // the last part of STR into the buffer ("docs" and "/a/b.txt" give "docs/b.txt").
    // Out: STR = the buffer; C clear if it does not fit (63 characters).
    Join()
    {
        LDY #0
        loop                            // the folder
        {
            LDA [ZP.IDY], Y
            if (Z) { break; }
            STA [ZP.IDX], Y
            INY
            CPY #62
            if (Z) { CLC return; }
        }
        LDA #'/'
        STA [ZP.IDX], Y
        INY
        PHY
        lastPart();                     // Y = where the last part starts
        PLX                             // X = where it goes
        loop
        {
            LDA [ZP.STR], Y
            PHY
            PHA
            TXA
            TAY
            PLA
            STA [ZP.IDX], Y
            PLY
            CMP #0                      // A is the character (PLY set the flags from Y)
            if (Z) { break; }
            INX
            INY
            CPX #63
            if (Z) { CLC return; }
        }
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        SEC
    }

    // STR = a path. Out: Y = where its last part starts (after the last '/').
    lastPart()
    {
        LDX #0
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            INY
            CMP #'/'
            if (Z) { TYA TAX }
        }
        TXA
        TAY
    }
}

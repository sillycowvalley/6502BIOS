unit Map
{
    // hasm -g: the line map, name.hsm (Docs/Hopper.md section 5), from the comments hc3 -g writes
    // in the .hsa (the IDE's Hasm skips them, as hasm does without -g):
    //   ";@f path"   a file, numbered from 0 in the order they come (they come first)
    //   ";@F L"      the instructions from here come from line L of file F (255: from no line)
    // name.hsm: 'H' 'M' 1, the files' count, each file (its length, its characters), the entries'
    // count (2), then each entry: its image offset (2), its file, its line (2), in offset order. An
    // entry holds until the next one's offset.

    const byte mapSlots = 0x95;             // 0x95..0x9E (hasm's)
    const uint ptr      = mapSlots+0;       // the next free byte
    const byte ptrL     = mapSlots+0;
    const byte ptrH     = mapSlots+1;
    const byte baseL    = mapSlots+2;       // the area: the files, then the entries
    const byte baseH    = mapSlots+3;
    const byte endL     = mapSlots+4;
    const byte endH     = mapSlots+5;
    const byte firstL   = mapSlots+6;       // the first entry (once there is one)
    const byte firstH   = mapSlots+7;
    const byte countL   = mapSlots+8;       // the entries
    const byte countH   = mapSlots+9;

    const uint areaSize = 6144;             // the files and about 1,100 entries

    const byte[] On      = { 0 };           // 1: -g
    const byte[] header  = { 'H', 'M', 1, 0 };   // its last: the files' count
    const byte[] lengthL = { 0 };           // where the file being read has its length
    const byte[] lengthH = { 0 };
    const byte[] entry   = { 0, 0, 0 };     // Entry's file and line

    // -g: the area allocated. C clear if there is no room.
    Start()
    {
        LDA #(areaSize % 256)
        STA ZP.ACCL
        LDA #(areaSize / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA ptrL
        STA baseL
        CLC
        ADC #(areaSize % 256)
        STA endL
        LDA ZP.IDXH
        STA ptrH
        STA baseH
        ADC #(areaSize / 256)
        STA endH
        STZ firstH
        STZ countL
        STZ countH
        LDA #1
        STA On
        SEC
    }

    // A onto the area (dropped when it is full; Save then writes no map)
    put()
    {
        PHA
        LDA ptrH
        CMP endH
        if (Z)
        {
            LDA ptrL
            CMP endL
        }
        if (C)
        {
            PLA
            STZ On                  // full: no map
            return;
        }
        PLA
        STA [ptr]
        INC ptrL
        if (Z) { INC ptrH }
    }

    // ";@f path": a file begins (its characters come next)
    FileStart()
    {
        LDA ptrL
        STA lengthL
        LDA ptrH
        STA lengthH
        LDA #0
        put();
        INC header+3
    }

    // a character of the file's path
    FileChar()
    {
        put();
        LDA lengthL
        STA ZP.IDXL
        LDA lengthH
        STA ZP.IDXH
        LDA [ZP.IDX]
        INC A
        STA [ZP.IDX]
    }

    // ";@F L": file A, line X (low), Y (high) from the next instruction (Image's offset) on
    Entry()
    {
        STA entry
        STX entry+1
        STY entry+2
        LDA On
        if (Z) { return; }
        LDA firstH
        if (Z)
        {
            LDA ptrL
            STA firstL
            LDA ptrH
            STA firstH
        }
        Image.Offset();             // TOP: the next instruction's offset
        // the same offset as the last entry: that one changes
        LDA countL
        ORA countH
        if (NZ)
        {
            SEC
            LDA ptrL
            SBC #5
            STA ZP.IDXL
            LDA ptrH
            SBC #0
            STA ZP.IDXH
            LDA [ZP.IDX]
            CMP ZP.TOP0
            if (Z)
            {
                LDY #1
                LDA [ZP.IDX], Y
                CMP ZP.TOP1
                if (Z)
                {
                    LDA ZP.IDXL
                    STA ptrL
                    LDA ZP.IDXH
                    STA ptrH
                    LDA countL
                    if (Z) { DEC countH }
                    DEC countL
                }
            }
        }
        LDA ZP.TOP0
        put();
        LDA ZP.TOP1
        put();
        LDA entry
        put();
        LDA entry+1
        put();
        LDA entry+2
        put();
        INC countL
        if (Z) { INC countH }
    }

    const string extHsm = ".hsm";
    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0 };

    // name.hsm written beside the program (ZP.STR its name). C clear if it could not be.
    Save()
    {
        LDA On
        if (Z) { SEC return; }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA path, Y
            if (Z) { break; }
            INY
            CPY #64
            if (Z) { CLC return; }
        }
        LDX #0
        loop
        {
            LDA extHsm, X
            STA path, Y
            if (Z) { break; }
            INX
            INY
        }
        LDA #(path % 256)
        STA ZP.STRL
        LDA #(path / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { return; }
        LDA firstH                  // no entry: the files end the area
        if (Z)
        {
            LDA ptrL
            STA firstL
            LDA ptrH
            STA firstH
        }
        LDA #(header % 256)
        LDY #(header / 256)
        LDX #4
        append();
        if (NC) { return; }
        SEC                         // the files
        LDA firstL
        SBC baseL
        TAX
        LDA firstH
        SBC baseH
        TAY
        LDA baseL
        STA File.SectorSourceL
        LDA baseH
        STA File.SectorSourceH
        appendXY();
        if (NC) { return; }
        LDA countL                  // the entries' count, then the entries
        STA entry
        LDA countH
        STA entry+1
        LDA #(entry % 256)
        LDY #(entry / 256)
        LDX #2
        append();
        if (NC) { return; }
        SEC
        LDA ptrL
        SBC firstL
        TAX
        LDA ptrH
        SBC firstH
        TAY
        LDA firstL
        STA File.SectorSourceL
        LDA firstH
        STA File.SectorSourceH
        appendXY();
        if (NC) { return; }
        LDA # File.Flags.Data
        File.EndSave();
    }

    // X bytes at A, Y onto the file
    append()
    {
        STA File.SectorSourceL
        STY File.SectorSourceH
        LDY #0
        appendXY();
    }

    // X (low), Y (high) bytes at File.SectorSource onto the file (none: nothing). C clear if not.
    appendXY()
    {
        STX File.TransferLengthL
        STY File.TransferLengthH
        TXA
        ORA File.TransferLengthH
        if (Z) { SEC return; }
        File.AppendStream();
    }
}

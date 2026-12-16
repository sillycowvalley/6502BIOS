unit Map
{
    // hasm -g: the line map, name.hsm (Docs/Hopper.md section 5), from the comments hc3 -g writes
    // in the .hsa (the IDE's Hasm skips them, as hasm does without -g):
    //   ";@f path"   a file, numbered from 0 in the order they come (they come first)
    //   ";@F L"      the instructions from here come from line L of file F (255: from no line)
    //   ";@g K name" a global (the next in .GLOBALS): its kind K (hc's TypeKind number)
    //   ";@v S K name" a variable of the function it is in: its slot S, its kind K (128 more: ref)
    // name.hsm: 'H' 'M' 2, the files' count, each file (its length, its characters), the entries'
    // count (2), then each entry: its image offset (2), its file, its line (2), in offset order. An
    // entry holds until the next one's offset. Then the names' bytes (2) and the names: 'G' K name
    // for each global in order; 'F' and its offset (2) at each function's start, 'V' S K name for
    // each of its variables (a name: its length, its characters).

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
    const uint namesSize = 2048;            // the globals' and variables' names

    const byte[] On      = { 0 };           // 1: -g
    const byte[] header  = { 'H', 'M', 2, 0 };   // its last: the files' count
    const byte[] names   = { 0, 0 };        // the names' area: where it starts
    const byte[] namesP  = { 0, 0 };        // its next free byte
    const byte[] nameLen = { 0, 0 };        // where the name being read has its length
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
        LDA #(namesSize % 256)
        STA ZP.ACCL
        LDA #(namesSize / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA names
        STA namesP
        LDA ZP.IDXH
        STA names+1
        STA namesP+1
        LDA #1
        STA On
        SEC
    }

    // A onto the names' area (past its end: no map)
    putName()
    {
        PHA
        SEC
        LDA namesP
        SBC names
        LDA namesP+1
        SBC names+1
        CMP #(namesSize / 256)
        if (C)
        {
            PLA
            STZ On
            return;
        }
        LDA namesP
        STA ZP.IDXL
        LDA namesP+1
        STA ZP.IDXH
        PLA
        STA [ZP.IDX]
        INC namesP
        if (Z) { INC namesP+1 }
    }

    // a function starts at offset TOP ('F'); TOP kept
    Function()
    {
        LDA On
        if (Z) { return; }
        LDA #'F'
        putName();
        LDA ZP.TOP0
        putName();
        LDA ZP.TOP1
        putName();
    }

    // ";@g K" ('G', A the kind) or ";@v S K" ('V', X the slot, A the kind): its name comes next
    Global()
    {
        PHA
        LDA #'G'
        putName();
        PLA
        putName();
        nameStart();
    }
    Variable()
    {
        PHA
        LDA #'V'
        putName();
        TXA
        putName();
        PLA
        putName();
        nameStart();
    }
    nameStart()
    {
        LDA namesP
        STA nameLen
        LDA namesP+1
        STA nameLen+1
        LDA #0
        putName();
    }

    // a character of the name
    NameChar()
    {
        putName();
        LDA nameLen
        STA ZP.IDXL
        LDA nameLen+1
        STA ZP.IDXH
        LDA [ZP.IDX]
        INC A
        STA [ZP.IDX]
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
        SEC                         // the names' bytes, then the names
        LDA namesP
        SBC names
        STA entry
        LDA namesP+1
        SBC names+1
        STA entry+1
        LDA #(entry % 256)
        LDY #(entry / 256)
        LDX #2
        append();
        if (NC) { return; }
        LDX entry
        LDY entry+1
        LDA names
        STA File.SectorSourceL
        LDA names+1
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

program Hd
{
    // hd -l name offset: the source line of a Hopper program's instruction, from its line map
    // name.hsm (hc -g; Applets/Hopper/VM/Map.asm): "path(line)". hvm chains it after a fault's
    // "fault 0xNN at 0xOOOO" (the offset just past the instruction's opcode or operand, so the
    // instruction is the one at or before offset - 1). Nothing is printed when there is no map or
    // the offset has no line.

    #define CPU_65C02

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/Print"
    uses "../../System/Long"

    const byte hdSlots = 0x60;
    const uint map     = hdSlots+0;         // the map, loaded whole
    const byte mapL    = hdSlots+0;
    const byte mapH    = hdSlots+1;
    const uint p       = hdSlots+2;
    const byte pL      = hdSlots+2;
    const byte pH      = hdSlots+3;
    const byte wantL   = hdSlots+4;         // the instruction's offset
    const byte wantH   = hdSlots+5;
    const byte countL  = hdSlots+6;         // the entries left
    const byte countH  = hdSlots+7;
    const byte file    = hdSlots+8;         // the entry found: its file, its line
    const byte lineL   = hdSlots+9;
    const byte lineH   = hdSlots+10;

    const string msgUsage = "usage: hd -l name offset\n";
    const string extHsm   = ".hsm";
    const uint   mapMax   = 8192;

    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0 };

    usage()
    {
        LDA #(msgUsage % 256)
        STA ZP.STRL
        LDA #(msgUsage / 256)
        STA ZP.STRH
        Print.String();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
    }

    Hopper()
    {
        Args.Count();
        CMP #4
        if (NZ) { usage(); return; }
        LDA #1
        Args.GetArg();
        LDY #0
        LDA [ZP.STR], Y
        CMP #'-'
        if (NZ) { usage(); return; }
        INY
        LDA [ZP.STR], Y
        CMP #'l'
        if (NZ) { usage(); return; }
        INY
        LDA [ZP.STR], Y
        if (NZ) { usage(); return; }
        LDA #3
        Args.GetArg();
        hexArgument();
        if (NC) { usage(); return; }
        // the instruction: at or before offset - 1
        LDA wantL
        if (Z) { DEC wantH }
        DEC wantL
        LDA #2
        Args.GetArg();
        lookup();
    }

    // want = the hex number at STR (with or without "0x"); C clear if it is not one
    hexArgument()
    {
        STZ wantL
        STZ wantH
        LDY #0
        LDA [ZP.STR], Y
        CMP #'0'
        if (Z)
        {
            INY
            LDA [ZP.STR], Y
            ORA #0x20
            CMP #'x'
            if (Z) { INY } else { LDY #0 }
        }
        LDA [ZP.STR], Y
        if (Z) { CLC return; }      // no digits
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { SEC return; }
            ORA #0x20               // (digits are unchanged)
            SEC
            SBC #'0'
            CMP #10
            if (C)
            {
                SBC #('a' - '0' - 10)
                CMP #10
                if (NC) { CLC return; }
                CMP #16
                if (C) { CLC return; }
            }
            LDX #4
            loop
            {
                ASL wantL
                ROL wantH
                DEX
                if (Z) { break; }
            }
            ORA wantL
            STA wantL
            INY
        }
    }

    // STR = the program's name: its map read, the line at want printed
    lookup()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA path, Y
            if (Z) { break; }
            INY
            CPY #64
            if (Z) { return; }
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
        LDA #(mapMax % 256)
        STA ZP.ACCL
        LDA #(mapMax / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA mapL
        LDA ZP.IDXH
        STA mapH
        LDA #(path % 256)
        STA ZP.STRL
        LDA #(path / 256)
        STA ZP.STRH
        LDA #(mapMax % 256)
        STA ZP.ACCL
        LDA #(mapMax / 256)
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { STZ ZP.LastError return; }    // no map: nothing to say
        LDY #0
        LDA [map], Y
        CMP #'H'
        if (NZ) { return; }
        INY
        LDA [map], Y
        CMP #'M'
        if (NZ) { return; }
        // past the files to the entries
        LDA mapL
        STA pL
        LDA mapH
        STA pH
        LDY #3
        LDA [p], Y
        TAX                         // the files
        LDA #4
        step();
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [p]
            INC A
            step();
            DEX
        }
        LDA [p]
        STA countL
        LDY #1
        LDA [p], Y
        STA countH
        LDA #2
        step();
        LDA #0xFF
        STA file                    // none yet
        loop
        {
            LDA countL
            ORA countH
            if (Z) { break; }
            LDY #1                  // past want: stop
            LDA [p], Y
            CMP wantH
            if (Z)
            {
                LDA [p]
                CMP wantL
                if (Z) { CLC }      // equal: it holds
                else { if (C) { break; } }
            }
            else
            {
                if (C) { break; }
            }
            LDY #2
            LDA [p], Y
            STA file
            INY
            LDA [p], Y
            STA lineL
            INY
            LDA [p], Y
            STA lineH
            LDA #5
            step();
            LDA countL
            if (Z) { DEC countH }
            DEC countL
        }
        LDA file
        CMP #0xFF
        if (Z) { return; }
        // its file's path
        LDA mapL
        STA pL
        LDA mapH
        STA pH
        LDA #4
        step();
        LDX file
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [p]
            INC A
            step();
            DEX
        }
        LDA [p]
        TAX                         // its length
        LDY #1
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [p], Y
            PHX
            PHY
            Print.Char();
            PLY
            PLX
            INY
            DEX
        }
        LDA #'('
        Print.Char();
        LDA lineL
        STA ZP.TOP0
        LDA lineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #')'
        Print.Char();
        Print.NewLine();
    }

    // p += A
    step()
    {
        CLC
        ADC pL
        STA pL
        if (C) { INC pH }
    }
}

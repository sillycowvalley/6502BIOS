unit Names
{
    // The names of a compile (hc, Docs/Hopper.md section 4): each name once, numbered from 0 in
    // the order first seen. They are kept one after another in an area the program gives Init:
    // each the address of the next name in its hash chain (2 bytes, 0 at a chain's end), its length
    // (1 byte), its letters, then its number (2 bytes). Find adds a name it does not have; Count is how many there are.

    const byte namesSlots = 0x70;           // 0x70-0x7F
    const byte areaL      = namesSlots+0;   // the area
    const byte areaH      = namesSlots+1;
    const uint end        = namesSlots+2;   // where the next name goes
    const byte endL       = namesSlots+2;
    const byte endH       = namesSlots+3;
    const byte limitL     = namesSlots+4;   // the area's end
    const byte limitH     = namesSlots+5;
    const byte CountL     = namesSlots+6;   // how many names
    const byte CountH     = namesSlots+7;
    const uint entry      = namesSlots+8;   // a name being looked at
    const byte entryL     = namesSlots+8;
    const byte entryH     = namesSlots+9;
    const byte hash       = namesSlots+10;
    const byte Length     = namesSlots+13;  // the name to find: its length, its letters in Buffer

    const byte MaxLength  = 63;
    const byte[] Buffer = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // the first name of each chain (64 chains), 0 for none
    const byte[] chainsL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] chainsH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    // A name's number is kept after its letters (2 bytes), so Find can answer it.

    // In: IDX = the area, ACC = its size. No names.
    Init()
    {
        LDA ZP.IDXL
        STA areaL
        STA endL
        LDA ZP.IDXH
        STA areaH
        STA endH
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        STA limitL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA limitH
        STZ CountL
        STZ CountH
        LDX #63
        loop
        {
            STZ chainsL, X
            STZ chainsH, X
            DEX
            if (MI) { break; }
        }
    }

    // The name in Buffer (Length letters): ACC = its number, C set; added if new. C clear if
    // there is no room for it.
    Find()
    {
        // hash = the letters and the length, mixed, to 0..63
        LDA Length
        STA hash
        LDY #0
        loop
        {
            CPY Length
            if (Z) { break; }
            LDA hash
            ASL A
            ADC Buffer, Y
            STA hash
            INY
        }
        LDA hash
        LSR A
        LSR A
        EOR hash
        AND #63
        STA hash
        TAX
        LDA chainsL, X
        STA entryL
        LDA chainsH, X
        STA entryH
        loop
        {
            LDA entryL
            ORA entryH
            if (Z) { break; }
            // the length first
            LDY #2
            LDA [entry], Y
            CMP Length
            if (Z)
            {
                LDX #0
                loop
                {
                    CPX Length
                    if (Z)
                    {
                        // found: its number follows its letters
                        INY
                        LDA [entry], Y
                        STA ZP.ACCL
                        INY
                        LDA [entry], Y
                        STA ZP.ACCH
                        SEC
                        return;
                    }
                    INY
                    LDA [entry], Y
                    CMP Buffer, X
                    if (NZ) { break; }
                    INX
                }
            }
            // the next in the chain
            LDY #1
            LDA [entry], Y
            TAX
            LDA [entry]
            STA entryL
            STX entryH
        }
        // new: room for 2 + 1 + Length + 2 bytes?
        CLC
        LDA endL
        ADC Length
        STA ZP.ACCL
        LDA endH
        ADC #0
        STA ZP.ACCH
        CLC
        LDA ZP.ACCL
        ADC #5
        STA ZP.ACCL
        if (C) { INC ZP.ACCH }
        LDA ZP.ACCH
        CMP limitH
        if (Z)
        {
            LDA ZP.ACCL
            CMP limitL
        }
        if (C)
        {
            if (NZ) { CLC return; }        // past the end
        }
        // link it at the head of its chain
        LDX hash
        LDA chainsL, X
        STA [end]
        LDY #1
        LDA chainsH, X
        STA [end], Y
        LDA endL
        STA chainsL, X
        LDA endH
        STA chainsH, X
        INY
        LDA Length
        STA [end], Y
        LDX #0
        loop
        {
            CPX Length
            if (Z) { break; }
            INY
            LDA Buffer, X
            STA [end], Y
            INX
        }
        INY
        LDA CountL
        STA [end], Y
        STA ZP.ACCL
        INY
        LDA CountH
        STA [end], Y
        STA ZP.ACCH
        INC CountL
        if (Z) { INC CountH }
        // end += Length + 5
        CLC
        LDA endL
        ADC Length
        STA endL
        if (C) { INC endH }
        CLC
        LDA endL
        ADC #5
        STA endL
        if (C) { INC endH }
        SEC
    }

    // IDX = the first name: its length at [IDX]+2, its letters after; the next is Length + 5 on.
    // (hc writes them in order with First and Next.)
    First()
    {
        LDA areaL
        STA ZP.IDXL
        LDA areaH
        STA ZP.IDXH
    }

    // IDX = the name after the one at IDX
    Next()
    {
        LDY #2
        LDA [ZP.IDX], Y
        CLC
        ADC #5
        CLC
        ADC ZP.IDXL
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
    }

    // The name numbered ACC into Buffer, its length in Length (ACC below Count)
    Spell()
    {
        First();
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            Next();
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        LDY #2
        LDA [ZP.IDX], Y
        STA Length
        LDX #0
        loop
        {
            CPX Length
            if (Z) { break; }
            INY
            LDA [ZP.IDX], Y
            STA Buffer, X
            INX
        }
    }
}

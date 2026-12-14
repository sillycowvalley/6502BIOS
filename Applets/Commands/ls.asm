program Ls
{
    // ls [-l] [path]: lists a folder (the current one when no path is given), sorted by name byte
    // by byte (capitals before small letters), a folder's name with '/' after it.
    // Without -l: the names run down columns, as many as fit 79 characters, each as wide as the
    // longest name plus two spaces. -l: one entry a line, with the length, and 'x' for a program
    // or 'v' for a VM program.
    // As Ken's ls, without dates (the board has no clock). The entries are read into the heap
    // first; when the heap is too small for them all, ls lists them one a line, unsorted. Given a
    // path, ls goes into that folder while it reads (File.Entry then need not look the path up for
    // each entry) and back to its own folder after.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Print"

    const byte longForm = 0x60;
    const byte path     = 0x61;         // the folder to list ("" = the current one)
    const byte pathL    = 0x61;
    const byte pathH    = 0x62;
    const byte entryL   = 0x63;         // the next entry to read; then the rows left to print
    const byte entryH   = 0x64;
    const byte flags    = 0x65;
    const byte index    = 0x66;         // the next argument; then scratch
    const byte rec      = 0x67;         // the record being filled (grows up from the block's start)
    const byte recL     = 0x67;
    const byte recH     = 0x68;
    const byte arr      = 0x69;         // the sorted pointers to the records (grow down from the end)
    const byte arrL     = 0x69;
    const byte arrH     = 0x6A;
    const byte endL     = 0x6B;         // the block's end
    const byte endH     = 0x6C;
    const byte ptr      = 0x6D;         // a place in the pointers
    const byte ptrL     = 0x6D;
    const byte ptrH     = 0x6E;
    const byte other    = 0x6F;         // a record compared with
    const byte otherL   = 0x6F;
    const byte otherH   = 0x70;
    const byte width    = 0x71;         // the longest name ('/' counted), then the column's width
    const byte stepL    = 0x72;         // the rows, times 2: from one column to the next
    const byte stepH    = 0x73;
    const byte savedL   = 0x74;         // the folder ls started in, while it is in the one it lists
    const byte savedH   = 0x75;
    const byte loL      = 0x76;         // the binary search
    const byte loH      = 0x77;
    const byte hiL      = 0x78;
    const byte hiH      = 0x79;
    const byte mid      = 0x7A;
    const byte midL     = 0x7A;
    const byte midH     = 0x7B;

    // A record: the name (0-15, zero ended), the flags (16), the length (17-20)
    const byte recFlags  = 16;
    const byte recLength = 17;
    const byte recSize   = 21;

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
        STZ savedH
        LDA [path]
        if (NZ)
        {
            enter();
            STZ ZP.LastError            // not going in is no error: File.Entry says if the path is wrong
        }
        list();
        LDA savedH
        if (NZ) { leave(); }
    }

    // The entries of the folder at path.
    list()
    {
        Memory.Maximum();               // all of the heap
        Memory.AllocateRaw();
        if (NC) { plainList(); return; }
        LDA ZP.IDXL
        STA recL
        CLC
        ADC ZP.ACCL
        STA endL
        STA arrL
        LDA ZP.IDXH
        STA recH
        ADC ZP.ACCH
        STA endH
        STA arrH
        STZ width
        STZ entryL
        STZ entryH
        loop                            // read the entries, sorting as they come
        {
            setEntry();
            File.Entry();
            if (NC) { break; }
            STA flags
            LDA ZP.ACCL
            STA entryL
            LDA ZP.ACCH
            STA entryH
            SEC                         // room for a record and its pointer?
            LDA arrL
            SBC recL
            TAX
            LDA arrH
            SBC recH
            if (Z)
            {
                CPX #(recSize + 2)
                if (NC) { plainList(); return; }
            }
            addEntry();
            INC entryL
            if (Z) { INC entryH }
        }
        LDA ZP.LastError
        if (NZ) { return; }
        LDA arrL
        STA ptrL
        LDA arrH
        STA ptrH
        LDA longForm
        if (NZ)
        {
            loop                        // one a line
            {
                atEnd();
                if (C) { break; }
                fromRecord();
                LDY # recLength
                LDX #0
                loop
                {
                    LDA [ZP.STR], Y
                    STA ZP.TOP, X
                    INY
                    INX
                    CPX #4
                    if (Z) { break; }
                }
                showEntry();
                nextPointer();
            }
            return;
        }
        columns();
    }

    // Into the folder at path, so that each File.Entry need not look it up again (the folder
    // ls started in is kept at saved). Nothing changes if it cannot be done.
    enter()
    {
        STZ ZP.ACCL
        LDA #1
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA #255
        File.DirName();
        if (NC) { return; }
        LDA pathL
        STA ZP.STRL
        LDA pathH
        STA ZP.STRH
        File.DirChange();
        if (NC) { return; }
        LDA ZP.IDXL
        STA savedL
        LDA ZP.IDXH
        STA savedH
        LDA #(here % 256)
        STA pathL
        LDA #(here / 256)
        STA pathH
    }

    // Back to the folder ls started in, keeping LastError.
    leave()
    {
        LDA ZP.LastError
        PHA
        LDA savedL
        STA ZP.STRL
        LDA savedH
        STA ZP.STRH
        File.DirChange();
        PLA
        STA ZP.LastError
    }

    setEntry()
    {
        LDA pathL
        STA ZP.STRL
        LDA pathH
        STA ZP.STRH
        LDA entryL
        STA ZP.ACCL
        LDA entryH
        STA ZP.ACCH
    }

    // As ls always did: one a line, in the order they are on the disk.
    plainList()
    {
        STZ ZP.LastError                // the heap ran out: no error
        STZ entryL
        STZ entryH
        loop
        {
            setEntry();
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

    // File.Entry's STR, TOP and flags into a record at rec, and its pointer into its place.
    addEntry()
    {
        LDY #0                          // the name
        loop
        {
            LDA [ZP.STR], Y
            STA [rec], Y
            if (Z) { break; }
            INY
        }
        LDA flags
        AND # File.Flags.Folder
        if (NZ) { INY }
        CPY width
        if (C) { STY width }
        LDY # recFlags
        LDA flags
        STA [rec], Y
        LDX #0
        loop                            // the length
        {
            INY
            LDA ZP.TOP, X
            STA [rec], Y
            INX
            CPX #4
            if (Z) { break; }
        }
        LDA arrL                        // the first name not before the new one: a binary
        STA loL                         // search of lo..hi (the pointers there are sorted)
        LDA arrH
        STA loH
        LDA endL
        STA hiL
        LDA endH
        STA hiH
        loop
        {
            LDA loL
            CMP hiL
            LDA loH
            SBC hiH
            if (C) { break; }
            SEC                         // mid = lo + (hi - lo) / 2, a pointer's place
            LDA hiL
            SBC loL
            TAX
            LDA hiH
            SBC loH
            LSR
            STA midH
            TXA
            ROR
            AND #0xFE
            CLC
            ADC loL
            STA midL
            LDA midH
            ADC loH
            STA midH
            LDA [mid]
            STA otherL
            LDY #1
            LDA [mid], Y
            STA otherH
            LDY #0                      // compare the names
            loop
            {
                LDA [rec], Y
                CMP [other], Y
                if (NZ) { break; }
                TAX
                if (Z) { break; }
                INY
            }
            if (C)                      // the new name comes after it
            {
                CLC
                LDA midL
                ADC #2
                STA loL
                LDA midH
                ADC #0
                STA loH
            }
            else
            {
                LDA midL
                STA hiL
                LDA midH
                STA hiH
            }
        }
        SEC                             // a new pointer in front, and those before lo
        LDA arrL                        // moved down one to make room at lo - 2
        SBC #2
        STA arrL
        STA ptrL
        LDA arrH
        SBC #0
        STA arrH
        STA ptrH
        loop
        {
            LDA ptrL
            CLC
            ADC #2
            TAX
            LDA ptrH
            ADC #0
            CPX loL
            if (Z)
            {
                CMP loH
                if (Z) { break; }
            }
            LDY #2
            LDA [ptr], Y
            STA [ptr]
            INY
            LDA [ptr], Y
            LDY #1
            STA [ptr], Y
            nextPointer();
        }
        LDA recL
        STA [ptr]
        LDY #1
        LDA recH
        STA [ptr], Y
        CLC
        LDA recL
        ADC # recSize
        STA recL
        if (C) { INC recH }
    }

    // The names down columns, as many as fit 79 characters.
    columns()
    {
        LDA width
        CLC
        ADC #2
        STA width
        LDA #79                         // X = the columns
        LDX #0
        loop
        {
            CMP width
            if (NC) { break; }
            SBC width
            INX
        }
        TXA
        if (Z) { INX }
        STX index
        SEC                             // the entries: (end - arr) / 2
        LDA endL
        SBC arrL
        STA ZP.ACCL
        LDA endH
        SBC arrH
        LSR
        STA ZP.ACCH
        ROR ZP.ACCL
        STZ entryL                      // rows = the entries / columns, rounded up
        STZ entryH
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            INC entryL
            if (Z) { INC entryH }
            SEC
            LDA ZP.ACCL
            SBC index
            STA ZP.ACCL
            LDA ZP.ACCH
            SBC #0
            STA ZP.ACCH
            if (NC) { break; }
        }
        LDA entryL
        ASL
        STA stepL
        LDA entryH
        ROL
        STA stepH
        loop                            // a row
        {
            LDA entryL
            ORA entryH
            if (Z) { break; }
            LDA arrL
            STA ptrL
            LDA arrH
            STA ptrH
            loop                        // a name in it
            {
                fromRecord();
                printName();
                STY index
                CLC
                LDA ptrL
                ADC stepL
                STA ptrL
                LDA ptrH
                ADC stepH
                STA ptrH
                atEnd();
                if (C) { break; }
                SEC
                LDA width
                SBC index
                TAY
                Print.Spaces();
            }
            Print.NewLine();
            CLC
            LDA arrL
            ADC #2
            STA arrL
            if (C) { INC arrH }
            LDA entryL
            if (Z) { DEC entryH }
            DEC entryL
        }
    }

    // C set when ptr has reached the end.
    atEnd()
    {
        LDA ptrL
        CMP endL
        LDA ptrH
        SBC endH
    }

    nextPointer()
    {
        CLC
        LDA ptrL
        ADC #2
        STA ptrL
        if (C) { INC ptrH }
    }

    // STR = the record ptr points at, flags = its flags.
    fromRecord()
    {
        LDA [ptr]
        STA ZP.STRL
        LDY #1
        LDA [ptr], Y
        STA ZP.STRH
        LDY # recFlags
        LDA [ZP.STR], Y
        STA flags
    }

    // STR = the name, flags: Y = the characters printed.
    printName()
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
    }

    // STR = the name, TOP = the length, flags.
    showEntry()
    {
        printName();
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

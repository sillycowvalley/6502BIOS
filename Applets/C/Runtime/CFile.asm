unit CFile
{
    // The C runtime's file functions (Applets/C/Docs/CC.md): the BIOS's one FILE* (Docs/API.md).
    uses "CZP"

    const byte sysFOpen  = 0x60;
    const byte sysFClose = 0x62;
    const byte sysFGetC  = 0x64;
    const byte sysFRead  = 0x66;
    const byte sysFPutC  = 0x68;
    const byte sysFWrite = 0x6A;
    const byte sysFileEntry = 0x7E;

    const byte[] dirName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] dirLast = { 0xFE, 0xFF, 0, 0 };    // the last n asked (0xFFFE: none), its entry
    const byte[] dirVars = { 0, 0, 0, 0 };          // the folder, the entries still to pass over

    // fopen(name, mode): NEXT = the name, TOP = the mode -> TOP = the FILE* (1) or 0
    FOpen()
    {
        LDA ZP.NEXT0
        STA ZP.STRL
        LDA ZP.NEXT1
        STA ZP.STRH
        fileToNext();
        LDX # sysFOpen
        JMP [ZP.BIOSDISPATCH]
    }

    // fclose(file): TOP = the file -> TOP = 0 or -1
    FClose()
    {
        fileToNext();
        LDX # sysFClose
        JMP [ZP.BIOSDISPATCH]
    }

    // fgetc(file): TOP = the file -> TOP = the byte, or -1
    FGetC()
    {
        fileToNext();
        LDX # sysFGetC
        JMP [ZP.BIOSDISPATCH]
    }

    // fputc(c, file): NEXT = c, TOP = the file -> TOP = c, or -1
    FPutC()
    {
        LDA ZP.NEXT0
        STA ZP.ACCL
        LDA ZP.NEXT1
        STA ZP.ACCH
        fileToNext();
        LDX # sysFPutC
        JMP [ZP.BIOSDISPATCH]
    }

    // fread(buffer, size, count, file): IDX, IDY, ACC as the BIOS takes them, TOP = the file
    // -> TOP = the bytes read, or -1
    FRead()
    {
        fileToNext();
        LDX # sysFRead
        JMP [ZP.BIOSDISPATCH]
    }

    // fwrite: as fread -> TOP = the bytes written, or -1
    FWrite()
    {
        fileToNext();
        LDX # sysFWrite
        JMP [ZP.BIOSDISPATCH]
    }

    // dirEntry(folder, n): NEXT = the folder (a C string, "" the current one), TOP = n -> TOP =
    // the name of its entry n (0 the first), with '/' after a folder's, in a buffer the next call
    // uses again; 0 past the last. An n just after the last one asked carries on from its entry,
    // so a listing is one BIOS call a name.
    DirEntry()
    {
        LDA ZP.NEXT0
        STA dirVars
        LDA ZP.NEXT1
        STA dirVars+1
        STZ ZP.ACCL
        STZ ZP.ACCH
        LDA ZP.TOP0
        STA dirVars+2
        LDA ZP.TOP1
        STA dirVars+3
        SEC
        LDA ZP.TOP0
        SBC dirLast
        TAX
        LDA ZP.TOP1
        SBC dirLast+1
        if (Z)
        {
            CPX #1
            if (Z)                                  // n = the last + 1: from the entry after its
            {
                STZ dirVars+2
                STZ dirVars+3
                CLC
                LDA dirLast+2
                ADC #1
                STA ZP.ACCL
                LDA dirLast+3
                ADC #0
                STA ZP.ACCH
            }
        }
        LDA ZP.TOP0
        STA dirLast
        LDA ZP.TOP1
        STA dirLast+1
        loop
        {
            LDA dirVars
            STA ZP.STRL
            LDA dirVars+1
            STA ZP.STRH
            LDX # sysFileEntry
            bios();
            if (NC)                                 // no more
            {
                LDA #0xFE
                STA dirLast
                LDA #0xFF
                STA dirLast+1
                STZ ZP.TOP0
                STZ ZP.TOP1
                return;
            }
            LDX dirVars+2                           // A: the entry's flags, kept
            if (Z)
            {
                LDX dirVars+3
                if (Z) { break; }
                DEC dirVars+3
            }
            DEC dirVars+2
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        AND #0x40                                   // Flags.Folder
        TAX
        LDA ZP.ACCL
        STA dirLast+2
        LDA ZP.ACCH
        STA dirLast+3
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            STA dirName, Y
            INY
            CPY #31
            if (Z) { break; }
        }
        CPX #0
        if (NZ)
        {
            LDA #'/'
            STA dirName, Y
            INY
        }
        LDA #0
        STA dirName, Y
        LDA #(dirName % 256)
        STA ZP.TOP0
        LDA #(dirName / 256)
        STA ZP.TOP1
    }

    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }

    // NEXT = the FILE* in TOP0-1
    fileToNext()
    {
        LDA ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.TOP1
        STA ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
    }
}

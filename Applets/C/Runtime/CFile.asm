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

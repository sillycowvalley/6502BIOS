unit CIo
{
    // The C runtime's keys, time, pins and heap (Applets/C/Docs/CC.md).
    uses "CZP"

    const byte sysMemAllocate = 0x00;
    const byte sysMemFree     = 0x02;
    const byte sysWaitForChar = 0x1C;
    const byte sysIsAvailable = 0x1E;
    const byte sysTimeDelay   = 0x2E;
    const byte sysTimeMillis  = 0x30;
    const byte sysTimeSeconds = 0x32;
    const byte sysPinMode     = 0x4C;
    const byte sysPinWrite    = 0x50;

    // getch(): A = the next key (waits)
    GetCh()
    {
        LDX #sysWaitForChar
        JMP [ZP.BIOSDISPATCH]
    }

    // kbhit(): TOP0 = 1 if a key is waiting (or Ctrl+C or NMI broke in), else 0
    KbHit()
    {
        LDX #sysIsAvailable bios();
        LDA #0
        ROL A
        STA ZP.TOP0
    }

    // millis(): TOP0-3
    Millis()
    {
        LDX #sysTimeMillis
        JMP [ZP.BIOSDISPATCH]
    }

    // seconds(): TOP0-3
    Seconds()
    {
        LDX #sysTimeSeconds
        JMP [ZP.BIOSDISPATCH]
    }

    // delay(ms): TOP0-3
    Delay()
    {
        LDX #sysTimeDelay
        JMP [ZP.BIOSDISPATCH]
    }

    // pinMode: A = pin, Y = mode
    PinMode()
    {
        LDX #sysPinMode
        JMP [ZP.BIOSDISPATCH]
    }

    // digitalWrite: A = pin, Y = value
    PinWrite()
    {
        LDX #sysPinWrite
        JMP [ZP.BIOSDISPATCH]
    }

    // malloc: TOP0-1 = a block of TOP0-1 bytes (0 if there is none)
    Malloc()
    {
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        LDX #sysMemAllocate bios();
        LDA ZP.IDXL
        STA ZP.TOP0
        LDA ZP.IDXH
        STA ZP.TOP1
    }

    // free: frees the block at TOP0-1 (nothing for 0)
    Free()
    {
        LDA ZP.TOP0
        STA ZP.IDXL
        ORA ZP.TOP1
        if (Z) { return; }
        LDA ZP.TOP1
        STA ZP.IDXH
        LDX #sysMemFree bios();
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

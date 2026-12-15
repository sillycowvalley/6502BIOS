unit ZP
{
    // The zero page names a C program and its runtime use: the same addresses as
    // Interface/ZeroPage.asm, without the rest of it, so that asm on the board has room for the
    // program (every name costs its memory).

    #define HOPPER_BIOS_APPLET

    const byte FLAGS        = 0x00;  // bit 0: Ctrl+C or the NMI button (the break flag)
    const byte LastError    = 0x01;
    const byte TEMP         = 0x0D;
    const byte ACCL         = 0x10;
    const byte ACCH         = 0x11;
    const byte TOP0         = 0x12;
    const byte TOP1         = 0x13;
    const byte TOP2         = 0x14;
    const byte TOP3         = 0x15;
    const byte NEXT0        = 0x16;
    const byte NEXT1        = 0x17;
    const byte NEXT2        = 0x18;
    const byte NEXT3        = 0x19;
    const byte IDXL         = 0x1A;
    const byte IDXH         = 0x1B;
    const byte IDYL         = 0x1C;
    const byte IDYH         = 0x1D;
    const byte STRL         = 0x1E;
    const byte STRH         = 0x1F;
    const byte BIOSDISPATCH = 0x22;
    const byte TOP          = 0x12;
    const byte NEXT         = 0x16;
    const byte IDX          = 0x1A;
    const byte STR          = 0x1E;
    const byte M0           = 0x30;
    const byte M1           = 0x31;
    const byte M2           = 0x32;
    const byte M3           = 0x33;
    const byte M4           = 0x34;
    const byte M5           = 0x35;
    const byte M6           = 0x36;
    const byte M7           = 0x37;
    const byte M8           = 0x38;
    const byte M9           = 0x39;
    const byte M10          = 0x3A;
    const byte M11          = 0x3B;
    const byte M12          = 0x3C;
    const byte M13          = 0x3D;
    const byte M14          = 0x3E;
    const byte M15          = 0x3F;
    const byte M16          = 0x40;
    const byte M17          = 0x41;
}

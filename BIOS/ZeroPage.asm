unit Slots
{
    // The BIOS's own zero page slots and enums. The names and addresses applets compile
    // against are in Interface/ZeroPage.asm (unit ZP); the slots below are ones the
    // interface leaves to the BIOS (applets use 0x59-0xDF; 0x59-0xEB on the v1 board).

    const byte S0        = 0x08;  // shell scratch (0x08-0x09: the old I2C buffer indexes)
    const byte S1        = 0x09;
    const byte S2        = 0x0E;  // shell scratch (0x0E-0x0F: the old DEBUG-only STR2)
    const byte S3        = 0x0F;
    const byte ArgLength = 0x2A;  // bytes of LineBuffer holding the command line
    const byte RamTop    = 0x2B;  // first page above RAM (0x80, 0xC0 or 0xE0)
    const byte S4        = 0x2C;  // shell scratch
    const byte S5        = 0x2D;
    const byte S6        = 0x2E;
    const byte S7        = 0x2F;

    // Bits of ZP.FLAGS. Bits shared with the IRQ / NMI handlers (Break, XOff) are only
    // changed with TSB / TRB, which cannot be interrupted half way.
    flags Flag
    {
        Break      = 0x01,   // Ctrl-C or NMI seen (set by the ISRs)
        EEPROM     = 0x02,   // the 24AA512 answered at reset
        XOff       = 0x04,   // XOFF sent, XON not yet (set by the ISR, cleared by the main line)
        Formatted  = 0x08,   // the EEPROM holds a valid file system
        Exiting    = 0x80,   // EXIT typed: the shell is leaving
    }

    enum ErrorID
    {
        None              = 0x00,
        InvalidSystemCall = 0x01,
        FileNotFound      = 0x10,
        FilenameExpected  = 0x11,
        FilenameTooLong   = 0x12,
        IllegalFilename   = 0x13,
        DirectoryFull     = 0x14,
        EEPROMFull        = 0x15,
        EEPROMError       = 0x16,
        OutOfMemory       = 0x20,
        HeapCorrupt       = 0x21,
        DivisionByZero    = 0x30,
        NumericOverflow   = 0x31,
    }
}

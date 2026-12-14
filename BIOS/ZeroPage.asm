unit Slots
{
    // The BIOS's own zero page slots and enums. The names and addresses applets compile
    // against are in Interface/ZeroPage.asm (unit ZP); the slots below are ones the
    // interface leaves to the BIOS (applets use 0x59-0xDF).

    const byte S0        = 0x08;  // shell scratch (0x08-0x09: the old I2C buffer indexes)
    const byte S1        = 0x09;
    const byte S2        = 0x0E;  // shell scratch (0x0E-0x0F: the old DEBUG-only STR2)
    const byte S3        = 0x0F;
    const byte TxRoom    = 0x28;  // Serial.WriteChar: room left in the UART's transmit FIFO, less one
    const byte ChainAt   = 0x29;  // where the shell reads the first queued line in ChainBuffer
    const byte ArgLength = 0x2A;  // bytes of LineBuffer holding the command line
    const byte RamTop    = 0x2B;  // first page above RAM (0x80, 0xC0 or 0xE0)
    const byte S4        = 0x2C;  // shell scratch
    const byte S5        = 0x2D;
    const byte S6        = 0x2E;
    const byte S7        = 0x2F;

    // Bits of ZP.FLAGS, set and cleared with SMBn / RMBn and tested with BBSn / BBRn
    // (n = the bit number in the comment). Bits shared with the IRQ / NMI handlers (Break,
    // XOff) are only changed with single read-modify-write instructions, which cannot be
    // interrupted half way.
    flags Flag
    {
        Break      = 0x01,   // bit 0: Ctrl-C or NMI seen (set by the ISRs)
        Disk       = 0x02,   // bit 1: the disk (v2 card, v3 flash) answered at reset
        XOff       = 0x04,   // bit 2: receiving paused (set by the ISR, cleared by the main line)
        Formatted  = 0x08,   // bit 3: the disk holds a valid file system
        Quiet      = 0x10,   // bit 4: the shell is reading a quiet chained line ('@'): no prompt, no echo
        Raw        = 0x20,   // bit 5: v3 XMODEM is running: Ctrl-C is data, not a break
        FlashHex   = 0x40,   // bit 6: v3 FLASH is receiving a BIOS: HEX records go to the RAM staging copy
        Exiting    = 0x80,   // bit 7: EXIT typed: the shell is leaving
    }

    enum ErrorID
    {
        None              = 0x00,
        InvalidSystemCall = 0x01,
        Failed            = 0x02,   // a program failed and said why itself: the shell prints nothing
        FileNotFound      = 0x10,
        FilenameExpected  = 0x11,
        FilenameTooLong   = 0x12,
        IllegalFilename   = 0x13,
        DirectoryFull     = 0x14,
        EEPROMFull        = 0x15,
        EEPROMError       = 0x16,
        FlashError        = 0x17,   // v3: a flash byte or sector did not read back as written or erased
        TransferFailed    = 0x18,   // v3: an XMODEM transfer was cancelled or gave up
        DirectoryNotEmpty = 0x19,   // FileDelete of a folder that holds entries (or is the current folder)
        IsADirectory      = 0x1A,   // FileStartSave over a folder
        FileExists        = 0x1B,   // FileRename to a path that is taken
        OutOfMemory       = 0x20,
        HeapCorrupt       = 0x21,
        DivisionByZero    = 0x30,
        NumericOverflow   = 0x31,
    }
}

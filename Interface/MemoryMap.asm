unit Address // MemoryMap.asm
{
    const uint StackPage0           = 0x0100;
    const uint StackPage1           = 0x0200;
    const uint StackPage2           = 0x0300;
    const uint StackPage3           = 0x0400;
    const uint FolioGlobals         = 0x0400;  // v2: Folio's globals, kept from one run to the next (vm -k); GIBL's stacks too
    
    const uint SerialInBuffer       = 0x0500;  // 256-byte buffer 0x0500-0x05FF
    
    const uint I2CInBuffer          = 0x0600;  // 256-byte buffer 0x0600-0x06FF for the original BIOS's I2C.RequestFrom (the new BIOS keeps its own state here)
    
    const uint WorkSpace            = 0x0700;  // 256 byte general workspace
    
    const uint LineBuffer           = WorkSpace;                         // first 64 bytes (of the 256) for the command line parser
    const uint HexBuffer            = WorkSpace + Limits.LineBufferSize; // Intel HEX data buffer (128 bytes)
    const uint GeneralBuffer        = HexBuffer + Limits.HexBufferSize;  // temporary workspace (64 bytes
    
    // always have File buffers (even if there is no disk) simply to keep the base for user programs constant
    const uint FileSystemBuffers       = WorkSpace               + 256;                          // 768 bytes - file system buffers (may be shared or smaller in future)
    const uint UserMemory              = 0x0B00;  // start of user RAM (program, then heap)

    // v2: the last disk error (EEPROMError), as the BIOS recorded it (/bin/diskerr prints it):
    // +0 why (1 busy, 2 card error, 3 no data request, 4 no file system, 5 bad chain,
    // 6 card too small; 0 none since reset), +1 the card command, +2/+3 the sector (low, high),
    // +4 the card's status register, +5 its error register
    const uint DiskError               = 0x063C;

    // v2: the exit status of the last command line the shell ran: 0 for success, else the error
    // it left in LastError (BIOSInterface.Failed: a program that failed and said why itself).
    // A program reads the status of the line before it here; it fails by leaving LastError not 0.
    const uint ExitStatus              = 0x0642;

    // v2 (BIOS 1.5): the running program's break handler, low byte then high (high byte 0: none).
    // On Ctrl-C or the NMI button the program goes to it, wherever it is (a BIOS call first
    // finishes), with interrupts on and binary mode; the stack is as it was, so the handler puts
    // back its own. The BIOS clears it before each program starts and when it calls the handler.
    // Write the low byte first: the high byte arms it (Docs/API.md, "Break handler").
    const uint BreakVector             = 0x0643;

    // The driver of the screen on the v3 board's video card (Applets/Screen): while bit 5 of ZP.FLAGS is set the
    // BIOS calls it with each character (A) on its way to the serial port. It preserves A, X and Y.
    const uint ScreenVector            = 0x0646;

    // The same driver's input, from the keyboard and mouse card: while bit 6 of ZP.FLAGS is set every
    // interrupt calls it until it answers C clear; with C set A is a byte typed. It preserves Y.
    const uint InputVector             = 0x06F8;

    // The BIOS's copies of the v3 board's GPIO card's two words, low byte first: the output latch, then the
    // directions (a 1 for an output). PinMode and PinWrite of pins 16 to 31 change them and write both words from
    // them; a program that writes the card itself keeps them too (Applets/System/Pins.asm).
    const uint CardPins                = 0x06FA;
}

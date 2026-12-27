unit Card
{
    // The Reggie-16 video card and the keyboard and mouse card in slots of the v3 board (TTLSim's Video_Card.md), and where its
    // driver stays.
    //
    // A word is stored high byte first, to High, then its low byte to the register.

    const uint High    = 0xE008;        // the high byte every card shares
    const uint Address = 0xE010;        // bits 14-0: where; bit 15: the font
    const uint Data    = 0xE011;        // the word there; it moves on by one
    const uint Control = 0xE012;        // bit 14 the page, 13-8 the top row, 0 the display on
    const uint Cursor  = 0xE013;        // bit 15 shown, 12-8 the row, 6-0 the column + 1

    // The driver's memory: from here to the BIOS. Programs with buffers at the top of the memory
    // (asm, mku, Hopper's VM, pas's) keep below it.
    const uint Driver    = 0xDA00;
    const uint Variables = 0xDFC8;        // 56 bytes
    const uint Top       = Variables + 2;  // the text row at the top of the console's screen, on page 0

    // The keyboard and mouse card (TTLSim's Input_Module.md): a 16550's registers, each a word whose
    // high byte is 0.
    const uint Keyboard    = 0xE000;            // its receive buffer
    const uint KeyInterrupt = 0xE001;           // interrupt enable
    const uint KeyFifo     = 0xE002;
    const uint KeyLine     = 0xE003;            // line control
    const uint KeyStatus   = 0xE005;            // bit 0 a byte is here, bit 1 one was lost
    const uint KeyScratch  = 0xE007;

    const byte RamTop    = 0x2B;        // the BIOS's first page above the programs' memory
    const byte ScreenBit = 0x20;        // in ZP.FLAGS: the BIOS calls the driver
    const byte InputBit  = 0x40;        // and asks it for keys
}

program BIOS
{
    // Hopper 6502 BIOS for the Hopper 6502 SBC (Docs/BIOS.md).
    // Needs a 65C02S (WDC W65C02S or Rockwell R65C02: RMB/SMB/BBR/BBS, no WAI/STP)
    // and runs from an 8K ROM at 0xE000.
    // The board symbols pick the board: ACIA_6850 = v1 (24AA512 EEPROM file system),
    // UART_16C550 = v2 (CompactFlash file system, ROM copied into the RAM under it);
    // HOPPER_V3 = v3 (3.3 V: an FT245R USB FIFO (USB_FT245), banked RAM, the BIOS and the HF3 file system in flash,
    // FlashErase and FlashWrite, XMODEM). v3 has no CompactFlash: CFDISK here means the
    // v2-style board (RAM copy of the BIOS, DISK messages, FileLoad and FileSize), and the
    // file system's code is banked (Disk.asm, Xmodem.asm).

    #define CPU_65C02S
    #define ROM_8K
    #define HOPPER_BIOS
#ifdef UART_16C550
    #define CFDISK
#endif
#ifdef HOPPER_V3
    #define CFDISK
#endif

    uses "../Interface/ZeroPage"
    uses "../Interface/Limits"
    uses "../Interface/MemoryMap"
    uses "../Interface/BIOSInterface"
    uses "ZeroPage"
    uses "MemoryMap"
    uses "SysCalls"
    uses "Serial"
    uses "Print"
    uses "Time"
    uses "Long"
    uses "Float"
    uses "GPIO"
    uses "Heap"
#ifdef CFDISK
#ifdef HOPPER_V3
    uses "Flash"
    uses "Disk"
    uses "Xmodem"
#else
    uses "CompactFlash"
#endif
#else
    uses "EEPROM"
#endif
    uses "File"
    uses "CFile"
    uses "Args"
    uses "Messages"
    uses "Shell"
    uses "Hex"

    IRQ()
    {
        PHA
        PHX
        if (BBS6, ZP.IFR)               // timer 1 flag
        {
            BIT ZP.T1CL                 // reading T1CL clears the flag
            INC ZP.TICK0
            if (Z)
            {
                INC ZP.TICK1
                if (Z)
                {
                    INC ZP.TICK2
                    if (Z)
                    {
                        INC ZP.TICK3
                    }
                }
            }
        }
        Serial.ISR();
        PLX
        PLA
    }

    NMI()
    {
        SMB0 ZP.FLAGS                   // Flag.Break
    }

    // first page above RAM: 0xE0 (56K), 0xC0 (48K) or 0x80 (32K)
    probeRam()
    {
        LDA #0xE0
        STA Slots.RamTop
        LDX #0xC0
        isRam();
        if (C) { return; }
        LDA #0xC0
        STA Slots.RamTop
        LDX #0x80
        isRam();
        if (C) { return; }
        LDA #0x80
        STA Slots.RamTop
    }

    // X = page. Out: C set if its first byte holds what is written to it.
    isRam()
    {
        STZ ZP.IDYL
        STX ZP.IDYH
        LDA #0x55
        STA [ZP.IDY]
        CMP [ZP.IDY]
        if (NZ) { CLC return; }
        LDA #0xAA
        STA [ZP.IDY]
        CMP [ZP.IDY]
        if (NZ) { CLC return; }
        SEC
    }

#ifdef CFDISK
    // v2: copies the ROM (0xE000-0xFFFF) into the RAM under it, then switches the ROM off
    // with VIA PB7. Reads come from the ROM and writes go to the RAM until then; afterwards
    // the identical RAM copy runs and the board makes it read-only.
    copyRom()
    {
#ifdef HOPPER_V3
        LDA #6
        STA ZP.BANK                     // v3: the window shows the RAM that is there without banking
#endif
        STZ ZP.IDYL
        LDA #0xE0
        STA ZP.IDYH
        LDY #0
        loop
        {
            LDA [ZP.IDY], Y
            STA [ZP.IDY], Y
            INY
            if (Z)
            {
                INC ZP.IDYH
                if (Z) { break; }
            }
        }
        LDA #0x80
        STA ZP.PORTB                    // output bit first, so PB7 goes straight to high
        STA ZP.DDRB                     // PB7 an output: ROM off, RAM copy write-protected
    }

#endif
    Hopper()
    {
        // the reset code has run CLD, set the stack and the dispatch vector;
        // interrupts stay disabled until every handler's state is ready
        SEI
#ifdef CFDISK
        copyRom();
#endif
        STZ ZP.FLAGS
        STZ ZP.LastError
        STZ Slots.ArgLength
#ifdef CFDISK
        LDA #0x80                       // PB7 high: the ROM stays off; I2C lines released
        STA ZP.PORTB
        STA ZP.DDRB
#else
        STZ ZP.DDRB                     // I2C lines released, port B output bits low
        STZ ZP.PORTB
#endif
        Serial.Initialize();
        Time.Initialize();
        probeRam();
        LDA #(Address.UserMemory / 256)
        STA ZP.HEAPSTART
        Heap.Initialize();
        File.Initialize();
        CFile.Initialize();
        CLI
        Shell.Run();
        SEI
    }
}

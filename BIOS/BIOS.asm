program BIOS
{
    // Hopper 6502 BIOS for the Hopper 6502 SBC (Docs/BIOS.md).
    // Needs a 65C02S (WDC W65C02S or Rockwell R65C02: RMB/SMB/BBR/BBS, no WAI/STP)
    // and runs from an 8K ROM at 0xE000.

    #define CPU_65C02S
    #define ROM_8K
    #define HOPPER_BIOS
    #define HASEEPROM
    #define CFILES
    #define HASFLOAT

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
#ifdef HASFLOAT
    uses "Float"
#endif
    uses "GPIO"
    uses "Heap"
    uses "EEPROM"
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

    Hopper()
    {
        // the reset code has run CLD, set the stack and the dispatch vector;
        // interrupts stay disabled until every handler's state is ready
        SEI
        STZ ZP.FLAGS
        STZ ZP.LastError
        STZ Slots.ArgLength
        STZ ZP.DDRB                     // I2C lines released, port B output bits low
        STZ ZP.PORTB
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

program BIOS
{
    // Hopper 6502 BIOS for the Hopper 6502 SBC (Docs/BIOS.md).
    // Needs a 65C02S (WDC W65C02S or Rockwell R65C02: RMB/SMB/BBR/BBS, no WAI/STP)
    // and runs from an 8K ROM at 0xE000. Its first 32 bytes are the v3 board's card window, kept
    // empty, so one BIOS serves both boards.
    // For the v2 board (UART_16C550): a TL16C550C UART, a CompactFlash file system, and the ROM
    // copied into the RAM under it at reset.

    #define CPU_65C02S
    #define ROM_8K
    #define HOPPER_BIOS
    #define SMALLCODE                   // packed: Docs/Assembler.md, Small code

    reserve 0xE000, 32                  // the v3 board's cards (Boards/HopperSBCv3): never read or written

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
    uses "GPIO"
    uses "Heap"
    uses "CompactFlash"
    uses "File"
    uses "CFile"
    uses "Args"
    uses "Messages"
    uses "Shell"
    uses "Hex"

    const string startScreen = "@screen";       // quiet: no prompt, no echo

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
        if (BBS6, ZP.FLAGS) { Serial.Keys(); }     // Flag.Input
        BIT Buffers.BreakPending
        if (MI) { deliver(); }          // a break for the program's handler
        PLX
        PLA
    }

    NMI()
    {
        PHA
        PHX
        Args.Break();                   // the break flag; the queued lines dropped (up to a '!' line)
        deliver();
        PLX
        PLA
    }

    // A break the program's handler has not had (Address.BreakVector, Docs/API.md): if the
    // interrupt came from the program's own code (0x0B00 to the top of RAM), its return goes to the handler
    // instead, with interrupts on and binary mode (P = 0), and the handler is spent. From the
    // BIOS (a call, the screen's driver, the IRQ under an NMI, FileLoad's loop in page 6) it waits: the call's return
    // (SysCalls) or a later interrupt delivers it. The stack: this call's return, X, A, then the
    // CPU's P, PCL, PCH.
    deliver()
    {
        LDA Address.BreakVector+1
        if (Z) { return; }              // no handler
        TSX
        LDA 0x0107, X                   // the interrupted PC's high byte
        CMP #(Address.UserMemory / 256)
        if (NC) { return; }
        CMP Slots.RamTop
        if (C) { return; }              // the BIOS, or the screen's driver
        LDA Address.BreakVector+1
        STA 0x0107, X
        LDA Address.BreakVector
        STA 0x0106, X
        STZ 0x0105, X
        STZ Address.BreakVector+1
        STZ Buffers.BreakPending
    }

    // Copies the ROM (0xE020-0xFFFF) into the RAM under it, then switches the ROM off with VIA PB7.
    // It starts past the card window, where a copy would read and write the v3 board's cards.
    // Reads come from the ROM and writes go to the RAM until then; afterwards
    // the identical RAM copy runs and the board makes it read-only.
    copyRom()
    {
        STZ ZP.IDYL
        LDA #0xE0
        STA ZP.IDYH
        LDY #0x20                       // the first page from 0xE020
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

    // With a video card in a slot (v3) the shell's first line runs /bin/screen, which loads the card's font
    // and its driver. The card is there if a word written to the last cell of its page 1, which
    // is on no screen, reads back.
    findScreen()
    {
        lastCell();
        LDA #0x5A
        STA 0xE008                      // the word's high byte, then its low one
        LSR
        STA 0xE011
        lastCell();
        LDA 0xE011
        CMP #0x2D
        if (NZ) { return; }
        LDA 0xE008
        CMP #0x5A
        if (NZ) { return; }
        LDA #(startScreen % 256)
        STA ZP.STRL
        LDA #(startScreen / 256)
        STA ZP.STRH
        JMP Args.Chain
    }

    // The card's address to its last word, and time for it to fetch it.
    lastCell()
    {
        LDA #0x7F
        STA 0xE008
        ASL
        INC A
        STA 0xE010
        LDX #3
        loop
        {
            DEX
            if (Z) { break; }
        }
    }

    Hopper()
    {
        // the reset code has run CLD, set the stack and the dispatch vector;
        // interrupts stay disabled until every handler's state is ready
        SEI
        copyRom();
        STZ ZP.FLAGS
        STZ ZP.LastError
        STZ Slots.ArgLength
        STZ Slots.ChainAt
        STZ Buffers.ChainEnd
        STZ Buffers.ChainIns
        STZ Address.ExitStatus
        STZ Address.BreakVector+1       // no program, no break handler
        STZ Address.CardPins            // the GPIO card's lines are inputs after a reset
        STZ Address.CardPins+1
        STZ Address.CardPins+2
        STZ Address.CardPins+3
        Serial.Initialize();            // (copyRom left PB7 high: the ROM off; I2C lines released)
        Time.Initialize();
        LDA #0xE0                       // the first page above RAM: the BIOS's copy is above it
        STA Slots.RamTop
        LDA #(Address.UserMemory / 256)
        STA ZP.HEAPSTART
        Heap.Initialize();
        File.Initialize();
        CFile.Initialize();
        CLI
        findScreen();
        Shell.Run();
        SEI
    }
}

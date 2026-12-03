// A ROM program for the Hopper 6502 SBC v2, without the BIOS.
// It does what the v2 BIOS does first, and reports each step over the serial port:
//   1. copies the ROM (0xE000-0xFFFF) into the RAM under it and switches the ROM off with VIA PB7,
//      then checks that the RAM copy is write-protected;
//   2. sets up the TL16C550C: 115200 baud (divisor 4 from the 7.3728 MHz crystal), 8N1, FIFOs,
//      automatic RTS/CTS;
//   3. checks for a card (no card detect line: with no card the status reads 0xFF), puts the CompactFlash card in 8-bit mode (SET FEATURES 0x01),
//      prints the first four bytes of sector 0, writes a pattern to sector 1, reads it back and
//      compares.
// Used by the integration tests (tests/Hopper6502.Integration.Tests/BoardV2Tests.cs).
program CfTest
{
    #define CPU_65C02
    #define ROM_8K

    // CompactFlash task file (8-bit True IDE)
    const byte cfData    = 0xE0;
    const byte cfFeature = 0xE1;   // write: feature; read: error
    const byte cfCount   = 0xE2;
    const byte cfLba0    = 0xE3;
    const byte cfLba1    = 0xE4;
    const byte cfLba2    = 0xE5;
    const byte cfDevice  = 0xE6;
    const byte cfStatus  = 0xE7;   // write: command

    // TL16C550C
    const byte uartData  = 0xE8;   // RBR / THR; DLL with DLAB
    const byte uartIer   = 0xE9;   // DLM with DLAB
    const byte uartFcr   = 0xEA;
    const byte uartLcr   = 0xEB;
    const byte uartMcr   = 0xEC;
    const byte uartLsr   = 0xED;

    // W65C22S
    const byte viaPortB  = 0xF0;
    const byte viaDdrB   = 0xF2;

    // zero page
    const uint pointer   = 0x10;
    const byte pointerL  = 0x10;
    const byte pointerH  = 0x11;
    const uint text      = 0x12;
    const byte textL     = 0x12;
    const byte textH     = 0x13;

    const uint sectorBuffer = 0x0200;   // 512 bytes: 0x0200-0x03FF

    const string msgHello    = "Hopper 6502 SBC v2\n";
    const string msgCopied   = "ROM copied to RAM, ROM off\n";
    const string msgWritable = "RAM copy NOT write-protected\n";
    const string msgNoCard   = "No card\n";
    const string msgSector0  = "Sector 0:";
    const string msgPassed   = "CF sector 1 write and read: OK\n";
    const string msgFailed   = "CF sector 1 compare FAILED\n";
    const string msgCfError  = "CF error\n";

    Hopper()
    {
        run();
        loop
        {
            LDA uartLsr
            AND #0x40               // TEMT: the last byte has left the UART
            if (NZ) { break; }
        }
    }

    run()
    {
        copyRomToRam();
        initUart();

        LDA #(msgHello % 256) STA textL LDA #(msgHello / 256) STA textH
        printString();
        LDA #(msgCopied % 256) STA textL LDA #(msgCopied / 256) STA textH
        printString();

        // the RAM copy must be write-protected now: try to change the last byte of the image
        LDA 0xFFFF
        EOR #0xFF
        STA 0xFFFF
        CMP 0xFFFF
        if (Z)
        {
            LDA #(msgWritable % 256) STA textL LDA #(msgWritable / 256) STA textH
            printString();
            return;
        }

        LDA cfStatus
        CMP #0xFF                   // nothing drives the bus: no card
        if (Z)
        {
            LDA #(msgNoCard % 256) STA textL LDA #(msgNoCard / 256) STA textH
            printString();
            return;
        }

        cfEightBit();
        if (NC) { cfFailed(); return; }

        // sector 0: print its first four bytes
        LDA #0
        cfSelect();
        LDA #0x20                   // READ SECTORS
        STA cfStatus
        cfReadSector();
        if (NC) { cfFailed(); return; }
        LDA #(msgSector0 % 256) STA textL LDA #(msgSector0 / 256) STA textH
        printString();
        LDX #0
        loop
        {
            LDA #' '
            printChar();
            LDA sectorBuffer, X
            printHex();
            INX
            CPX #4
            if (Z) { break; }
        }
        LDA #'\n'
        printChar();

        // sector 1: write a pattern, read it back, compare
        LDA #1
        cfSelect();
        LDA #0x30                   // WRITE SECTORS
        STA cfStatus
        cfWriteSector();
        if (NC) { cfFailed(); return; }

        LDA #1
        cfSelect();
        LDA #0x20                   // READ SECTORS
        STA cfStatus
        cfReadSector();
        if (NC) { cfFailed(); return; }

        LDY #0
        loop
        {
            TYA
            EOR #0xA5
            CMP sectorBuffer, Y
            if (NZ) { break; }
            TYA
            EOR #0x5A
            CMP sectorBuffer + 256, Y
            if (NZ) { break; }
            INY
            if (Z)
            {
                LDA #(msgPassed % 256) STA textL LDA #(msgPassed / 256) STA textH
                printString();
                return;
            }
        }
        LDA #(msgFailed % 256) STA textL LDA #(msgFailed / 256) STA textH
        printString();
    }

    // Copies 0xE000-0xFFFF onto itself (reads come from the ROM, writes go to the RAM under it),
    // then drives PB7 high: the ROM goes off and the identical RAM copy carries on.
    copyRomToRam()
    {
        STZ pointerL
        LDA #0xE0
        STA pointerH
        LDY #0
        loop
        {
            LDA [pointer], Y
            STA [pointer], Y
            INY
            if (Z)
            {
                INC pointerH
                if (Z) { break; }
            }
        }
        LDA #0x80
        STA viaPortB                // PB7 output latch high first
        STA viaDdrB                 // then PB7 an output: ROM off
    }

    // 115200 baud, 8 data bits, no parity, 1 stop bit, FIFOs on (trigger 14), automatic RTS/CTS.
    initUart()
    {
        LDA #0x80
        STA uartLcr                 // DLAB: the divisor latch
        LDA #4
        STA uartData                // DLL
        STZ uartIer                 // DLM
        LDA #0x03
        STA uartLcr                 // 8N1, DLAB off
        LDA #0xC7
        STA uartFcr                 // FIFOs on and cleared, receive trigger 14
        LDA #0x22
        STA uartMcr                 // RTS on, automatic flow control
    }

    // Sends A when the transmit holding register is empty.
    printChar()
    {
        PHA
        loop
        {
            LDA uartLsr
            AND #0x20               // THRE
            if (NZ) { break; }
        }
        PLA
        STA uartData
    }

    // Prints the zero-terminated string at [text].
    printString()
    {
        LDY #0
        loop
        {
            LDA [text], Y
            if (Z) { break; }
            printChar();
            INY
        }
    }

    // Prints A as two hex digits.
    printHex()
    {
        PHA
        LSR A LSR A LSR A LSR A
        printDigit();
        PLA
        AND #0x0F
        printDigit();
    }

    printDigit()
    {
        CMP #10
        if (C) { ADC #('A' - 10 - 1) }   // carry is set: adds one more
        else   { ADC #'0' }
        printChar();
    }

    // Waits while the card is busy. C set when it is ready without an error.
    cfWait()
    {
        loop
        {
            LDA cfStatus
            if (PL) { break; }      // BSY clear
        }
        LSR A                       // ERR (bit 0) into C
        if (C) { CLC return; }
        SEC
    }

    // SET FEATURES 0x01: 8-bit transfers. C set on success.
    cfEightBit()
    {
        cfWait();
        if (NC) { return; }
        LDA #0x01
        STA cfFeature
        LDA #0xEF
        STA cfStatus
        cfWait();
    }

    // One sector at LBA A (0-255), LBA addressing.
    cfSelect()
    {
        PHA
        cfWait();
        PLA
        STA cfLba0
        LDA #1
        STA cfCount
        STZ cfLba1
        STZ cfLba2
        LDA #0xE0                   // LBA mode, LBA bits 24-27 = 0
        STA cfDevice
    }

    // Reads 512 bytes into sectorBuffer once the card asks for the transfer. C set on success.
    cfReadSector()
    {
        cfWait();
        if (NC) { return; }
        LDA cfStatus
        AND #0x08                   // DRQ
        if (Z) { CLC return; }
        LDY #0
        loop
        {
            LDA cfData
            STA sectorBuffer, Y
            INY
            if (Z) { break; }
        }
        loop
        {
            LDA cfData
            STA sectorBuffer + 256, Y
            INY
            if (Z) { break; }
        }
        cfWait();
    }

    // Writes the test pattern (Y xor 0xA5, then Y xor 0x5A) as one sector. C set on success.
    cfWriteSector()
    {
        cfWait();
        if (NC) { return; }
        LDA cfStatus
        AND #0x08                   // DRQ
        if (Z) { CLC return; }
        LDY #0
        loop
        {
            TYA
            EOR #0xA5
            STA cfData
            INY
            if (Z) { break; }
        }
        loop
        {
            TYA
            EOR #0x5A
            STA cfData
            INY
            if (Z) { break; }
        }
        cfWait();
    }

    cfFailed()
    {
        LDA #(msgCfError % 256) STA textL LDA #(msgCfError / 256) STA textH
        printString();
    }
}

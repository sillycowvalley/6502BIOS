unit CompactFlash
{
    friend File;

    // CompactFlash card in 8-bit True IDE mode on the v2 board (ZP 0xE0-0xE7, /CS0 only).
    // Sectors are 512 bytes, addressed with 16-bit LBA (the file system's 32 MB volume).
    // Every command waits for the card to finish; a card still busy after about 2 s,
    // or one that reports an error, gives EEPROMError ("DISK ERROR" on this board).
    //
    // Uses A, X, Y, TEMP, FS13/FS14 (buffer), FS15/FS16 (LBA), 0x0A (second write page).

    const byte bufferL   = ZP.FS13;    // where ReadSector puts / WriteSector takes the first 256 bytes
    const byte bufferH   = ZP.FS14;
    const byte buffer    = ZP.FS13;
    const byte lbaL      = ZP.FS15;    // the sector
    const byte lbaH      = ZP.FS16;
    const byte buffer2H  = 0x0A;       // WriteSector: page of the second 256 bytes

    // fastPage's loop, copied into RAM at reset (the BIOS's own copy is write-protected) so
    // its eight stores can be patched with the destination: STA abs,Y is a cycle quicker
    // than STA [zp],Y and Y steps by 8 (about 16 cycles a byte against 19).
    const uint fastLoop  = 0x06C0;     // 0x06C0-0x06F1
    const byte[] fastLoopCode = {
        0x18,                           // CLC (stays clear until Y wraps)
        0xA0, 0x00,                     // LDY #0
        0xA5, 0xE0, 0x99, 0x00, 0x00,   // loop: LDA CFDATA, STA dest+0,Y
        0xA5, 0xE0, 0x99, 0x00, 0x00,   //       ... dest+1,Y
        0xA5, 0xE0, 0x99, 0x00, 0x00,
        0xA5, 0xE0, 0x99, 0x00, 0x00,
        0xA5, 0xE0, 0x99, 0x00, 0x00,
        0xA5, 0xE0, 0x99, 0x00, 0x00,
        0xA5, 0xE0, 0x99, 0x00, 0x00,
        0xA5, 0xE0, 0x99, 0x00, 0x00,   //       ... dest+7,Y
        0x98,                           // TYA
        0x69, 0x08,                     // ADC #8
        0xA8,                           // TAY
        0xD0, 0xD2,                     // BNE loop
        0x60                            // RTS
    };
    const byte fastLoopSize = 50;

    // The last disk error: why (DiskWhy), the command and sector it was for, and the card's
    // status and error registers then.
    // (Address.DiskError, which /bin/diskerr prints.)
    const uint DiskWhy    = Address.DiskError;     // Why
    const uint DiskCmd    = Address.DiskError + 1;
    const uint DiskLbaL   = Address.DiskError + 2;
    const uint DiskLbaH   = Address.DiskError + 3;
    const uint DiskStatus = Address.DiskError + 4;
    const uint DiskErr    = Address.DiskError + 5;

    const uint waitBits   = 0x0636;    // waitFor: the status bits it waits for

    enum Why
    {
        Busy        = 1,               // still busy after about 2 s
        CardError   = 2,               // the card set its error bit (DiskErr says which)
        NoData      = 3,               // a read or write the card did not ask data for
        NoFileSystem = 4,              // no card, or no HF4 file system on it
        BadChain    = 5,               // a file's chain leads to a sector that is not data
        TooSmall    = 6,               // the card is too small for a file system
    }

    const byte busy      = 0x80;       // status bits
    const byte drq       = 0x08;
    const byte ready     = 0x40;
    const byte err       = 0x01;

    const byte cmdRead     = 0x20;
    const byte cmdWrite    = 0x30;
    const byte cmdIdentify = 0xEC;
    const byte cmdFeatures = 0xEF;

    // Out: C set if a card answered and took 8-bit transfers. The IDE-44 adapter has no card
    // detect line: with no card nothing drives the data bus, so the status reads 0xFF (busy with
    // every other bit set, which no card shows), or the device register does not keep a write.
    Initialize()
    {
        STZ DiskWhy                     // no disk error yet
        LDX #(fastLoopSize - 1)
        loop
        {
            LDA fastLoopCode, X
            STA fastLoop, X
            DEX
            if (MI) { break; }
        }
        LDA ZP.CFSTATUS
        INC
        if (Z) { CLC return; }          // 0xFF: no card
        wait();
        if (NC) { return; }
        LDA #0xE0
        STA ZP.CFDEVICE                 // master, LBA
        CMP ZP.CFDEVICE
        if (NZ) { CLC return; }         // not kept: no card
        LDA #0x01
        STA ZP.CFFEATURE                // SET FEATURES 0x01: 8-bit transfers
        LDA # cmdFeatures
        STA ZP.CFCOMMAND
        STA DiskCmd
        wait();
    }

    // Waits while the card is busy. Out: C set if it then reports no error.
    wait()
    {
        LDA #0
        waitFor();
    }

    // A = status bits that must be set (drq, or 0): waits until the card is not busy and has
    // them. A card may raise BSY a moment after a command (ATA allows 400 ns), so a status
    // read straight after it can show neither BSY nor DRQ: the bits are waited for, not
    // looked at once. Out: C set; C clear after about 2 s (Busy or NoData) or on CardError.
    waitFor()
    {
        STA waitBits
#if defined(CPU_10MHZ)
        LDA #29                         // 29 x 65536 polls: about 2 s at 10 MHz
#else
  #if defined(CPU_16MHZ)
        LDA #46                         // 46 x 65536 polls: about 2 s at 16 MHz
  #else
        LDA #42                         // 42 x 65536 polls: about 2 s at 14.7456 MHz
  #endif
#endif
        STA ZP.TEMP
        LDX #0
        LDY #0
        loop
        {
            LDA ZP.CFSTATUS
            if (PL)
            {
                BIT waitBits            // V = waiting for ready, before a command: the error
                if (NV)                 //     bit is then the last command's
                {
                    LSR A               // err (bit 0) into C
                    if (C)
                    {
                        LDA # Why.CardError
                        Failed();
                        return;
                    }
                }
                LDA ZP.CFSTATUS
                AND waitBits
                CMP waitBits
                if (Z) { SEC return; }
            }
            DEX
            if (Z)
            {
                DEY
                if (Z)
                {
                    DEC ZP.TEMP
                    if (Z) { break; }
                }
            }
        }
        LDA ZP.CFSTATUS
        if (MI) { LDA # Why.Busy }
        else    { LDA # Why.NoData }
        Failed();
    }

    // A = Why: records the last disk error (with the card's registers) and sets EEPROMError.
    Failed()
    {
        STA DiskWhy
        LDA ZP.CFSTATUS
        STA DiskStatus
        LDA ZP.CFERROR
        STA DiskErr
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    // A = command for one sector at lbaL/lbaH. Out: C set when the card wants the data.
    command()
    {
        PHA
        STA DiskCmd
        LDA # ready                     // not busy (a write before may still be going on) and ready
        waitFor();
        if (NC) { PLA return; }
        LDA #1
        STA ZP.CFCOUNT
        LDA lbaL
        STA ZP.CFLBA0
        STA DiskLbaL
        LDA lbaH
        STA ZP.CFLBA1
        STA DiskLbaH
        STZ ZP.CFLBA2
        LDA #0xE0
        STA ZP.CFDEVICE
        PLA
        STA ZP.CFCOMMAND
        LDA # drq
        waitFor();
    }

    // Starts reading sector lbaL/lbaH; the caller then reads 512 bytes with readPage / readLimited.
    startRead()
    {
        LDA # cmdRead
        command();
    }

    // Reads sector lbaL/lbaH into [buffer] (512 bytes). Out: C set on success.
    ReadSector()
    {
        startRead();
        readBoth();
    }

    // After a command (C clear: it failed): 512 bytes from the card to [buffer].
    readBoth()
    {
        if (NC) { return; }
        readPage();
        INC bufferH
        readPage();
        DEC bufferH
        SEC
    }

    // A = 0 or 1: reads sector lbaL/lbaH and keeps only that half (256 bytes at [buffer]).
    ReadHalf()
    {
        PHA
        startRead();
        PLA                             // C kept
        if (NC) { return; }
        if (Z)
        {
            readPage();
            LDA #0
            readLimited();              // the second half is read and dropped
        }
        else
        {
            LDA #0
            readLimited();              // the first half is read and dropped
            readPage();
        }
        SEC
    }

    // Reads the card's IDENTIFY DEVICE data into [buffer] (512 bytes).
    Identify()
    {
        LDA # cmdIdentify
        command();
        readBoth();
    }

    // 256 bytes from the card to [buffer]: fastPage's loop in RAM
    readPage()
    {
        fastPage();
    }

    // 256 bytes from the card to bufferL/bufferH, through the loop in RAM: patches its eight
    // stores with buffer + 0 ... buffer + 7 (unless they already point there), then runs it.
    fastPage()
    {
        LDA bufferL
        CMP fastLoop + 6
        if (Z)
        {
            LDY bufferH
            CPY fastLoop + 7
            if (Z) { JMP fastLoop }     // the same page as last time
        }
        LDY bufferH
        LDX #0
        loop
        {
            STA fastLoop + 6, X
            PHA
            TYA
            STA fastLoop + 7, X
            PLA
            INC A
            if (Z) { INY }
            INX
            INX
            INX
            INX
            INX
            CPX #40
            if (Z) { break; }
        }
        JMP fastLoop
    }

    // 256 bytes from the card to Buffers.StreamBuffer (FileNextStream's second half), so the
    // loop in RAM stays patched for FileDataBuffer: about 16 cycles a byte.
    readStreamPage()
    {
        CLC                             // stays clear until Y wraps
        LDY #0
        loop
        {
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 0, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 1, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 2, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 3, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 4, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 5, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 6, Y
            LDA ZP.CFDATA
            STA Buffers.StreamBuffer + 7, Y
            TYA
            ADC #8
            TAY
            if (Z) { break; }
        }
    }

    // A = n: reads 256 bytes from the card, keeping the first n at [buffer] (n = 0 keeps none)
    readLimited()
    {
        LDY #0
        CMP #0
        if (NZ)
        {
            STA ZP.TEMP
            loop
            {
                LDA ZP.CFDATA
                STA [buffer], Y
                INY
                CPY ZP.TEMP
                if (Z) { break; }
            }
            loop                        // the rest is read and dropped
            {
                LDA ZP.CFDATA
                INY
                if (Z) { return; }
            }
        }
        LDX #32                         // 256 bytes read and dropped, eight a loop
        loop
        {
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            LDA ZP.CFDATA
            DEX
            if (Z) { break; }
        }
    }

    // Writes sector lbaL/lbaH: 256 bytes from [buffer], then 256 from page buffer2H.
    // Out: C set on success.
    WriteSector()
    {
        LDA # cmdWrite
        command();
        if (NC) { return; }
        writePage();
        LDA bufferH
        PHA
        LDA buffer2H
        STA bufferH
        writePage();
        PLA
        STA bufferH
        wait();                         // the card writes the sector
    }

    writePage()
    {
        LDY #0
        loop
        {
            LDA [buffer], Y
            STA ZP.CFDATA
            INY
            LDA [buffer], Y
            STA ZP.CFDATA
            INY
            LDA [buffer], Y
            STA ZP.CFDATA
            INY
            LDA [buffer], Y
            STA ZP.CFDATA
            INY
            if (Z) { break; }
        }
    }
}

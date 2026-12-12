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

    // A sector left half done: 1 = a read whose second half has not been taken yet (ReadHalf),
    // 2 = a write whose second half has not been given yet (StartWriteHalf). The card keeps
    // the transfer open; the next command first finishes it (the rest read and dropped, or
    // zeros written), so the card never sees a command in the middle of a transfer.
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

    const uint open      = 0x0636;
    const uint openL     = 0x0637;     // its sector
    const uint openH     = 0x0638;

    const byte busy      = 0x80;       // status bits
    const byte drq       = 0x08;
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
        STZ open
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
        wait();
    }

    // Waits while the card is busy. Out: C set if it then reports no error.
    wait()
    {
        LDA #40                         // 40 x 65536 polls: about 2 s at 14 MHz
        STA ZP.TEMP
        LDX #0
        LDY #0
        loop
        {
            LDA ZP.CFSTATUS
            if (PL)
            {
                AND # err
                if (Z) { SEC return; }
                break;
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
        failed();
    }

    failed()
    {
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    // Finishes a transfer left half done (see 'open').
    close()
    {
        LDA open
        if (Z) { return; }
        STZ open
        CMP #1
        if (Z)
        {
            LDA #0
            readLimited();              // the second half of a read: dropped
            return;
        }
        LDY #64                         // the second half of a write: zeros
        loop
        {
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            DEY
            if (Z) { break; }
        }
        wait();
    }

    // Out: Z set if the open transfer (A = its kind) is on sector lbaL/lbaH.
    isOpen()
    {
        CMP open
        if (NZ) { return; }
        LDA lbaL
        CMP openL
        if (NZ) { return; }
        LDA lbaH
        CMP openH
    }

    // Records the transfer on sector lbaL/lbaH as half done (A = its kind).
    setOpen()
    {
        STA open
        LDA lbaL
        STA openL
        LDA lbaH
        STA openH
        SEC
    }

    // A = command for one sector at lbaL/lbaH. Out: C set when the card wants the data.
    command()
    {
        PHA
        close();
        LDA #1
        STA ZP.CFCOUNT
        LDA lbaL
        STA ZP.CFLBA0
        LDA lbaH
        STA ZP.CFLBA1
        STZ ZP.CFLBA2
        LDA #0xE0
        STA ZP.CFDEVICE
        PLA
        STA ZP.CFCOMMAND
        wait();
        if (NC) { return; }
        LDA ZP.CFSTATUS
        AND # drq
        if (NZ) { SEC return; }
        failed();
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

    // A = 0 or 1: reads that half of sector lbaL/lbaH (256 bytes at [buffer]). After the first
    // half the read stays open, so the second half comes straight from the card next time,
    // unless another command came in between.
    ReadHalf()
    {
        CMP #0
        if (NZ)
        {
            LDA #1
            isOpen();
            if (Z)
            {
                STZ open
                readPage();             // the second half, still waiting in the card
                SEC
                return;
            }
            startRead();
            if (NC) { return; }
            LDA #0
            readLimited();              // the first half is read and dropped
            readPage();
            SEC
            return;
        }
        startRead();
        if (NC) { return; }
        readPage();
        LDA #1
        setOpen();
    }

    // Starts writing sector lbaL/lbaH with 256 bytes from [buffer]; the card then waits for
    // the second half (FinishWrite). Out: C set on success.
    StartWriteHalf()
    {
        LDA # cmdWrite
        command();
        if (NC) { return; }
        writePage();
        LDA #2
        setOpen();
    }

    // The second half of sector lbaL/lbaH from [buffer], if its write is still open.
    // Out: C set when written; C clear with LastError 0 if the write was closed meanwhile
    // (the sector then holds the first half and zeros), else a disk error.
    FinishWrite()
    {
        LDA #2
        isOpen();
        if (NZ) { CLC return; }
        STZ open
        writePage();
        wait();
    }

    // Reads the card's IDENTIFY DEVICE data into [buffer] (512 bytes).
    Identify()
    {
        LDA # cmdIdentify
        command();
        readBoth();
    }

    // 256 bytes from the card to [buffer] (four a loop: the card's wait states make each
    // read slow, so the loop's own cost is kept small)
    readPage()
    {
        LDY #0
        loop
        {
            LDA ZP.CFDATA
            STA [buffer], Y
            INY
            LDA ZP.CFDATA
            STA [buffer], Y
            INY
            LDA ZP.CFDATA
            STA [buffer], Y
            INY
            LDA ZP.CFDATA
            STA [buffer], Y
            INY
            if (Z) { break; }
        }
    }

    // 256 bytes from the card to bufferL/bufferH, through the loop in RAM: patches its eight
    // stores with buffer + 0 ... buffer + 7, then runs it.
    fastPage()
    {
        LDA bufferL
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
        LDX #64                         // 256 bytes read and dropped
        loop
        {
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

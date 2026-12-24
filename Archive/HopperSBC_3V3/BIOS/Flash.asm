unit Flash
{
    // v3: the SST39VF040 flash (512K), reached through the banking window (0xC000-0xDFFF) with
    // bank register bit 6 set. A flash address is 19 bits in ZP.TOP0-TOP2. The flash's command
    // addresses are 0x5555 (bank 0x42, window 0xD555) and 0x2AAA (bank 0x41, window 0xCAAA).
    // Every call puts the bank register back as it found it, and uses ZP.IDY.

    friend File;
    friend Disk;

    const byte bank5555 = 0x42;
    const byte bank2AAA = 0x41;

    const uint fromBank  = 0x0619;      // write: the window the source is read with
    const uint toBank    = 0x061A;      // read: the window the destination is written with
    const uint data      = 0x061B;      // the byte being written
    const uint flashPage = 0x061C;      // read: the flash page in the window

    // AA to 5555, 55 to 2AAA, then A to 5555
    command()
    {
        PHA
        LDY # bank5555
        STY ZP.BANK
        LDY #0xAA
        STY 0xD555
        LDY # bank2AAA
        STY ZP.BANK
        LDY #0x55
        STY 0xCAAA
        LDY # bank5555
        STY ZP.BANK
        PLA
        STA 0xD555
    }

    // ZP.TOP (flash address) -> ZP.BANK and ZP.IDY (its place in the window)
    target()
    {
        LDA ZP.TOP1
        LSR A
        LSR A
        LSR A
        LSR A
        LSR A
        STA ZP.TEMP
        LDA ZP.TOP2
        AND #0x07
        ASL A
        ASL A
        ASL A
        ORA ZP.TEMP
        ORA #0x40
        STA ZP.BANK
        LDA ZP.TOP1
        AND #0x1F
        ORA #0xC0
        STA ZP.IDYH
        LDA ZP.TOP0
        STA ZP.IDYL
    }

    // waits while the chip is busy: DQ6 toggles on each read until the operation is done
    waitDone()
    {
        loop
        {
            LDA [ZP.IDY]
            STA ZP.TEMP
            LDA [ZP.IDY]
            EOR ZP.TEMP
            AND #0x40
            if (Z) { break; }
        }
    }

    // In: ZP.TOP = any flash address in the 4K sector. Out: C set when the sector reads 0xFF.
    Erase()
    {
        LDA ZP.BANK
        PHA
        LDA #0x80
        command();
        LDY # bank5555                  // AA, 55 again, then 30 to the sector
        STY ZP.BANK
        LDY #0xAA
        STY 0xD555
        LDY # bank2AAA
        STY ZP.BANK
        LDY #0x55
        STY 0xCAAA
        target();
        LDA #0x30
        STA [ZP.IDY]
        waitDone();
        LDA [ZP.IDY]
        CMP #0xFF                       // C set only for 0xFF
        PLA
        STA ZP.BANK
        checked();
    }

    // FlashWrite. In: ZP.TOP = flash address, ZP.IDX = source, ZP.ACC = bytes.
    // Out: C set when every byte reads back as written; ZP.TOP is past the last byte.
    Write()
    {
        LDA ZP.BANK
        STA fromBank
        write();
    }

    // Write, with the source read through the window fromBank names. A byte of 0xFF is only
    // checked: an erased byte already holds it.
    write()
    {
        LDA ZP.BANK
        PHA
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { SEC break; }
            LDA fromBank
            STA ZP.BANK
            LDA [ZP.IDX]
            STA data
            CMP #0xFF
            if (NZ)
            {
                LDA #0xA0
                command();
                target();
                LDA data
                STA [ZP.IDY]
                waitDone();
            }
            else
            {
                target();
            }
            LDA [ZP.IDY]
            CMP data
            if (NZ) { CLC break; }
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            INC ZP.TOP0
            if (Z)
            {
                INC ZP.TOP1
                if (Z) { INC ZP.TOP2 }
            }
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        PLA
        STA ZP.BANK
        checked();
    }

    // In: ZP.TOP = flash address, ZP.IDX = destination, ZP.ACC = bytes (at most 4096, inside
    // one 4K sector), toBank = the window the destination is written with (it matters only for
    // a destination in 0xC000-0xDFFF). IDX, IDY, ACC, X and Y are used.
    read()
    {
        LDA ZP.BANK
        PHA
        target();
        LDA ZP.BANK
        STA flashPage
        LDY #0
        LDA ZP.IDXH
        CMP #0xB0
        if (NC)                         // below 0xB000: never in the window
        {
            loop
            {
                LDA ZP.ACCH
                if (Z) { break; }
                loop
                {
                    LDA [ZP.IDY], Y
                    STA [ZP.IDX], Y
                    INY
                    if (Z) { break; }
                }
                INC ZP.IDYH
                INC ZP.IDXH
                DEC ZP.ACCH
            }
            loop
            {
                CPY ZP.ACCL
                if (Z) { break; }
                LDA [ZP.IDY], Y
                STA [ZP.IDX], Y
                INY
            }
        }
        else
        {
            loop
            {
                LDA ZP.ACCL
                ORA ZP.ACCH
                if (Z) { break; }
                LDA [ZP.IDY], Y
                LDX toBank
                STX ZP.BANK
                STA [ZP.IDX], Y
                LDX flashPage
                STX ZP.BANK
                INY
                if (Z)
                {
                    INC ZP.IDYH
                    INC ZP.IDXH
                }
                LDA ZP.ACCL
                if (Z) { DEC ZP.ACCH }
                DEC ZP.ACCL
            }
        }
        PLA
        STA ZP.BANK
    }

    // C clear: records FlashError
    checked()
    {
        if (NC)
        {
            LDA # ErrorID.FlashError
            SysCalls.Error();
        }
    }

    // FLASH (shell): receives a BIOS as Intel HEX (records anywhere in 0xC000-0xFFFF: the banked
    // part at 0xC000-0xDFFF, the fixed 8K at 0xE000; bytes no record gives stay 0xFF), staged in
    // RAM at 0x2000-0x5FFF, then erases the flash's 0x0C000-0x0FFFF and writes the image there,
    // every byte read back. The BIOS running now is the RAM copy, so the new one runs from the
    // next reset.
    Command()
    {
        LDA #0x20
        STA ZP.IDXH
        STZ ZP.IDXL
        LDY #0
        LDA #0xFF
        loop
        {
            STA [ZP.IDX], Y
            INY
            if (Z)
            {
                INC ZP.IDXH
                LDX ZP.IDXH
                CPX #0x60
                if (Z) { break; }
            }
        }
        LDA #(Messages.SendHex % 256)
        LDY #(Messages.SendHex / 256)
        Print.AY();
        SMB6 ZP.FLAGS                   // Flag.FlashHex
        Hex.records();
        RMB6 ZP.FLAGS
        PHP
        PHA
        Print.NewLine();                // ends the line of dots
        PLA
        PLP
        if (NC)
        {
            CMP #0
            if (Z) { return; }          // Ctrl-C
            LDA #(Messages.BadHex % 256)
            LDY #(Messages.BadHex / 256)
            Print.AY();
            Hex.drain();
            return;
        }
        LDA #20
        Hex.drainFor();                 // the end of the last line
        STZ ZP.TOP0
        STZ ZP.TOP2
        LDA #0xC0
        loop
        {
            STA ZP.TOP1
            Erase();
            if (NC) { return; }
            CLC
            LDA ZP.TOP1
            ADC #0x10
            if (Z) { break; }
        }
        LDA #0xC0
        STA ZP.TOP1
        LDA #0x20
        STA ZP.IDXH
        STZ ZP.IDXL
        STZ ZP.ACCL
        LDA #0x40
        STA ZP.ACCH                     // 0x4000 bytes from 0x2000
        Write();
        if (NC) { return; }
        LDA #(Messages.Flashed % 256)
        LDY #(Messages.Flashed / 256)
        Print.AY();
    }
}

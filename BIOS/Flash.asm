unit Flash
{
    // v2: the SST39VF040 flash (512K), reached through the banking window (0xC000-0xDFFF) with
    // bank register bit 6 set. A flash address is 19 bits in ZP.TOP0-TOP2. The flash's command
    // addresses are 0x5555 (bank 0x42, window 0xD555) and 0x2AAA (bank 0x41, window 0xCAAA).
    // Both calls put the bank register back as they found it, and use ZP.IDY.

    const byte bank5555 = 0x42;
    const byte bank2AAA = 0x41;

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

    // In: ZP.TOP = flash address, ZP.IDX = source (not in the window), ZP.ACC = bytes.
    // Out: C set when every byte reads back as written; ZP.TOP is past the last byte.
    Write()
    {
        LDA ZP.BANK
        PHA
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { SEC break; }
            LDA #0xA0
            command();
            target();
            LDA [ZP.IDX]
            STA [ZP.IDY]
            waitDone();
            LDA [ZP.IDY]
            CMP [ZP.IDX]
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

    // C clear: records FlashError
    checked()
    {
        if (NC)
        {
            LDA # ErrorID.FlashError
            SysCalls.Error();
        }
    }
}

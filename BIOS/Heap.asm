unit Heap
{
    // First-fit heap from HEAPSTART (a page boundary) to the top of RAM.
    //
    // Every block starts with a 2-byte size (header included, a multiple of 8).
    // Free blocks also hold the address of the next free block at offset 2; the free
    // list is kept in address order and neighbours are merged when a block is freed.
    // An allocation is cut from the START of the first block that is large enough, so
    // a request of n * 256 - 2 bytes from an empty, page-aligned heap returns a pointer
    // whose block header sits on a page boundary (the VM applet relies on this).
    // Allocated memory is cleared to zero.
    //
    // Scratch: M0..M7, IDY.

    // HEAPSTART = first page. Sets HEAPSIZE and makes the whole heap one free block.
    Initialize()
    {
        SEC
        LDA ZP.RamTop
        SBC ZP.HEAPSTART
        STA ZP.HEAPSIZE
        STZ ZP.FREELISTL
        STZ ZP.FREELISTH
        if (Z) { return; }              // no room at all
        if (NC)
        {
            STZ ZP.HEAPSIZE
            return;
        }
        LDA ZP.HEAPSTART
        STA ZP.FREELISTH
        STA ZP.IDYH
        STZ ZP.IDYL
        LDY #0
        TYA
        STA [ZP.IDY], Y                 // size low
        INY
        LDA ZP.HEAPSIZE
        STA [ZP.IDY], Y                 // size high
        INY
        LDA #0
        STA [ZP.IDY], Y                 // next = 0
        INY
        STA [ZP.IDY], Y
    }

    // ACC = bytes wanted. Out: IDX = memory (cleared), C set; or IDX = 0, C clear and
    // LastError = OutOfMemory. ACC is preserved.
    Allocate()
    {
        CLC
        LDA ZP.ACCL
        ADC #9                          // 2-byte header, round up to 8
        AND #0xF8
        STA ZP.M0
        LDA ZP.ACCH
        ADC #0
        STA ZP.M1                       // M0/M1 = block size needed
        if (C)
        {
            outOfMemory();              // request too big for 16 bits
            return;
        }
        STZ ZP.M2                       // M2/M3 = previous free block (0 = none)
        STZ ZP.M3
        LDA ZP.FREELISTL
        STA ZP.IDXL
        LDA ZP.FREELISTH
        STA ZP.IDXH
        loop
        {
            LDA ZP.IDXH
            if (Z)
            {
                outOfMemory();          // end of the free list
                return;
            }
            LDY #0
            LDA [ZP.IDX], Y
            CMP ZP.M0
            INY
            LDA [ZP.IDX], Y
            SBC ZP.M1
            if (C) { break; }           // size >= needed
            LDA ZP.IDXL
            STA ZP.M2
            LDA ZP.IDXH
            STA ZP.M3
            nextFree();
        }
        // M4/M5 = size left over
        LDY #0
        SEC
        LDA [ZP.IDX], Y
        SBC ZP.M0
        STA ZP.M4
        INY
        LDA [ZP.IDX], Y
        SBC ZP.M1
        STA ZP.M5
        ORA ZP.M4
        if (Z)
        {
            // exact fit: the whole block leaves the list
            LDY #2
            LDA [ZP.IDX], Y
            STA ZP.M6
            INY
            LDA [ZP.IDX], Y
            STA ZP.M7
        }
        else
        {
            // split: the rest becomes a free block after this one
            CLC
            LDA ZP.IDXL
            ADC ZP.M0
            STA ZP.M6
            STA ZP.IDYL
            LDA ZP.IDXH
            ADC ZP.M1
            STA ZP.M7
            STA ZP.IDYH
            LDY #0
            LDA ZP.M4
            STA [ZP.IDY], Y
            LDA ZP.M0
            STA [ZP.IDX], Y
            INY
            LDA ZP.M5
            STA [ZP.IDY], Y
            LDA ZP.M1
            STA [ZP.IDX], Y
            INY
            LDA [ZP.IDX], Y
            STA [ZP.IDY], Y
            INY
            LDA [ZP.IDX], Y
            STA [ZP.IDY], Y
        }
        // the previous free block (or FREELIST) now points at M6/M7
        LDA ZP.M6
        LDX ZP.M7
        setNextOfM2();
        // clear the block after its header: M4/M5 = size - 2 bytes from IDX + 2
        LDY #0
        SEC
        LDA [ZP.IDX], Y
        SBC #2
        STA ZP.M4
        INY
        LDA [ZP.IDX], Y
        SBC #0
        STA ZP.M5
        CLC
        LDA ZP.IDXL
        ADC #2
        STA ZP.IDXL
        STA ZP.IDYL
        LDA ZP.IDXH
        ADC #0
        STA ZP.IDXH
        STA ZP.IDYH
        LDY #0
        loop
        {
            LDA ZP.M4
            ORA ZP.M5
            if (Z) { break; }
            TYA
            STA [ZP.IDY], Y
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            LDA ZP.M4
            if (Z) { DEC ZP.M5 }
            DEC ZP.M4
        }
        SEC
    }

    outOfMemory()
    {
        STZ ZP.IDXL
        STZ ZP.IDXH
        LDA # ErrorID.OutOfMemory
        SysCalls.Error();
    }

    // IDX = [IDX + 2] (the next free block)
    nextFree()
    {
        LDY #2
        LDA [ZP.IDX], Y
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
    }

    // A/X = address: stores it as the next pointer of the free block at M2/M3,
    // or in FREELIST when M2/M3 = 0
    setNextOfM2()
    {
        LDY ZP.M3
        if (Z)
        {
            STA ZP.FREELISTL
            STX ZP.FREELISTH
            return;
        }
        PHA
        LDA ZP.M2
        STA ZP.IDYL
        STY ZP.IDYH
        LDY #2
        PLA
        STA [ZP.IDY], Y
        INY
        TXA
        STA [ZP.IDY], Y
    }

    // IDX = memory from Allocate (0 does nothing). C clear (HeapCorrupt) if IDX is not
    // a block of this heap or is already free. IDX is preserved.
    Free()
    {
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        free();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    free()
    {
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (Z)
        {
            SEC
            return;
        }
        // M0/M1 = block = IDX - 2; it must be 8-aligned and inside the heap
        SEC
        LDA ZP.IDXL
        SBC #2
        STA ZP.M0
        STA ZP.IDYL
        LDA ZP.IDXH
        SBC #0
        STA ZP.M1
        STA ZP.IDYH
        LDA ZP.M0
        AND #0x07
        if (NZ) { corrupt(); return; }
        LDA ZP.M1
        CMP ZP.HEAPSTART
        if (NC) { corrupt(); return; }
        CMP ZP.RamTop
        if (C) { corrupt(); return; }
        // M4/M5 = size: a multiple of 8, not 0
        LDY #0
        LDA [ZP.IDY], Y
        STA ZP.M4
        INY
        LDA [ZP.IDY], Y
        STA ZP.M5
        LDA ZP.M4
        AND #0x07
        if (NZ) { corrupt(); return; }
        LDA ZP.M4
        ORA ZP.M5
        if (Z) { corrupt(); return; }
        // M6/M7 = block end (block + size) must not pass the top of RAM
        CLC
        LDA ZP.M0
        ADC ZP.M4
        STA ZP.M6
        LDA ZP.M1
        ADC ZP.M5
        STA ZP.M7
        if (C) { corrupt(); return; }
        CMP ZP.RamTop
        if (Z)
        {
            LDA ZP.M6
            if (NZ) { corrupt(); return; }
        }
        else
        {
            if (C) { corrupt(); return; }
        }
        // find the neighbours: M2/M3 = previous free block (0 = none), IDX = next one
        STZ ZP.M2
        STZ ZP.M3
        LDA ZP.FREELISTL
        STA ZP.IDXL
        LDA ZP.FREELISTH
        STA ZP.IDXH
        loop
        {
            LDA ZP.IDXH
            if (Z) { break; }
            // stop at the first free block above this one
            LDA ZP.M0
            CMP ZP.IDXL
            LDA ZP.M1
            SBC ZP.IDXH
            if (NC) { break; }          // block < IDX
            // IDX <= block: IDX + its size must not pass the block (else double free)
            LDY #0
            CLC
            LDA [ZP.IDX], Y
            ADC ZP.IDXL
            STA ZP.TEMP
            INY
            LDA [ZP.IDX], Y
            ADC ZP.IDXH
            TAX
            LDA ZP.M0
            CMP ZP.TEMP
            TXA
            STA ZP.TEMP
            LDA ZP.M1
            SBC ZP.TEMP
            if (NC) { corrupt(); return; }   // block inside a free block
            LDA ZP.IDXL
            STA ZP.M2
            LDA ZP.IDXH
            STA ZP.M3
            nextFree();
        }
        // the block must end at or before the next free block
        LDA ZP.IDXH
        if (NZ)
        {
            LDA ZP.IDXL
            CMP ZP.M6
            LDA ZP.IDXH
            SBC ZP.M7
            if (NC) { corrupt(); return; }
        }
        // merge with the next free block if they touch, else link to it
        // (block end = IDX implies IDX is not 0: the end is never 0)
        LDA ZP.IDXL
        CMP ZP.M6
        if (Z)
        {
            LDA ZP.IDXH
            CMP ZP.M7
            if (Z)
            {
                // size += next's size, next = next's next
                CLC
                LDY #0
                LDA [ZP.IDX], Y
                ADC ZP.M4
                STA ZP.M4
                INY
                LDA [ZP.IDX], Y
                ADC ZP.M5
                STA ZP.M5
                nextFree();
            }
        }
        LDY #2
        LDA ZP.IDXL
        STA [ZP.IDY], Y
        INY
        LDA ZP.IDXH
        STA [ZP.IDY], Y
        LDY #0
        LDA ZP.M4
        STA [ZP.IDY], Y
        INY
        LDA ZP.M5
        STA [ZP.IDY], Y
        // merge with the previous free block if they touch, else link it to this block
        LDA ZP.M3
        if (NZ)
        {
            LDA ZP.M2
            STA ZP.IDXL
            LDA ZP.M3
            STA ZP.IDXH
            CLC
            LDY #0
            LDA [ZP.IDX], Y
            ADC ZP.M2
            STA ZP.TEMP
            INY
            LDA [ZP.IDX], Y
            ADC ZP.M3
            CMP ZP.M1
            if (Z)
            {
                LDA ZP.TEMP
                CMP ZP.M0
                if (Z)
                {
                    // previous size += size, previous next = block's next
                    CLC
                    LDY #0
                    LDA [ZP.IDX], Y
                    ADC ZP.M4
                    STA [ZP.IDX], Y
                    INY
                    LDA [ZP.IDX], Y
                    ADC ZP.M5
                    STA [ZP.IDX], Y
                    INY
                    LDA [ZP.IDY], Y
                    STA [ZP.IDX], Y
                    INY
                    LDA [ZP.IDY], Y
                    STA [ZP.IDX], Y
                    SEC
                    return;
                }
            }
        }
        LDA ZP.M0
        LDX ZP.M1
        setNextOfM2();
        SEC
    }

    corrupt()
    {
        LDA # ErrorID.HeapCorrupt
        SysCalls.Error();
    }

    // Out: ACC = total free bytes usable (the sum over free blocks of size - 2)
    Available()
    {
        STZ ZP.ACCL
        STZ ZP.ACCH
        walk();
        loop
        {
            LDA ZP.IDXH
            if (Z) { break; }
            CLC
            LDA ZP.ACCL
            ADC ZP.M4
            STA ZP.ACCL
            LDA ZP.ACCH
            ADC ZP.M5
            STA ZP.ACCH
            step();
        }
        SEC
    }

    // Out: ACC = the largest single allocation possible (largest free block - 2)
    Maximum()
    {
        STZ ZP.ACCL
        STZ ZP.ACCH
        walk();
        loop
        {
            LDA ZP.IDXH
            if (Z) { break; }
            LDA ZP.ACCL
            CMP ZP.M4
            LDA ZP.ACCH
            SBC ZP.M5
            if (NC)
            {
                LDA ZP.M4
                STA ZP.ACCL
                LDA ZP.M5
                STA ZP.ACCH
            }
            step();
        }
        SEC
    }

    // IDX = first free block, M4/M5 = its size - 2
    walk()
    {
        LDA ZP.FREELISTL
        STA ZP.IDXL
        LDA ZP.FREELISTH
        STA ZP.IDXH
        usable();
    }

    // IDX = next free block, M4/M5 = its size - 2
    step()
    {
        nextFree();
        usable();
    }

    usable()
    {
        LDA ZP.IDXH
        if (Z) { return; }              // end of the list
        LDY #0
        SEC
        LDA [ZP.IDX], Y
        SBC #2
        STA ZP.M4
        INY
        LDA [ZP.IDX], Y
        SBC #0
        STA ZP.M5
    }
}

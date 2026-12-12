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
    // Scratch: M0..M12 (p and q are private pointers). IDX and IDY are preserved,
    // except that Allocate returns its result in IDX.

    const byte p  = ZP.M10;            // the free block being looked at
    const byte pL = ZP.M10;
    const byte pH = ZP.M11;
    const byte q  = ZP.M8;             // a second block pointer
    const byte qL = ZP.M8;
    const byte qH = ZP.M9;

    // HEAPSTART = first page. Sets HEAPSIZE and makes the whole heap one free block.
    Initialize()
    {
        SEC
        LDA Slots.RamTop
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
        STA qH
        STZ qL
        LDY #0
        TYA
        STA [q], Y                 // size low
        INY
        LDA ZP.HEAPSIZE
        STA [q], Y                 // size high
        INY
        LDA #0
        STA [q], Y                 // next = 0
        INY
        STA [q], Y
    }

    // As Allocate, but the memory is not cleared (MemAllocateRaw): for buffers the caller
    // writes before it reads.
    AllocateRaw()
    {
        LDA #1
        STA ZP.M12
        allocate();
    }

    // ACC = bytes wanted. Out: IDX = memory (cleared), C set; or IDX = 0, C clear and
    // LastError = OutOfMemory. ACC is preserved.
    Allocate()
    {
        STZ ZP.M12                      // clear it
        allocate();
    }

    // M12 = 0 to clear the memory.
    allocate()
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
        STA pL
        LDA ZP.FREELISTH
        STA pH
        loop
        {
            LDA pH
            if (Z)
            {
                outOfMemory();          // end of the free list
                return;
            }
            LDY #0
            LDA [p], Y
            CMP ZP.M0
            INY
            LDA [p], Y
            SBC ZP.M1
            if (C) { break; }           // size >= needed
            LDA pL
            STA ZP.M2
            LDA pH
            STA ZP.M3
            nextFree();
        }
        // M4/M5 = size left over
        LDY #0
        SEC
        LDA [p], Y
        SBC ZP.M0
        STA ZP.M4
        INY
        LDA [p], Y
        SBC ZP.M1
        STA ZP.M5
        ORA ZP.M4
        if (Z)
        {
            // exact fit: the whole block leaves the list
            LDY #2
            LDA [p], Y
            STA ZP.M6
            INY
            LDA [p], Y
            STA ZP.M7
        }
        else
        {
            // split: the rest becomes a free block after this one
            CLC
            LDA pL
            ADC ZP.M0
            STA ZP.M6
            STA qL
            LDA pH
            ADC ZP.M1
            STA ZP.M7
            STA qH
            LDY #0
            LDA ZP.M4
            STA [q], Y
            LDA ZP.M0
            STA [p], Y
            INY
            LDA ZP.M5
            STA [q], Y
            LDA ZP.M1
            STA [p], Y
            INY
            LDA [p], Y
            STA [q], Y
            INY
            LDA [p], Y
            STA [q], Y
        }
        // the previous free block (or FREELIST) now points at M6/M7
        LDA ZP.M6
        LDX ZP.M7
        setNextOfM2();
        // IDX = the block after its header
        CLC
        LDA pL
        ADC #2
        STA ZP.IDXL
        LDA pH
        ADC #0
        STA ZP.IDXH
        LDA ZP.M12
        if (NZ) { SEC return; }         // AllocateRaw: not cleared
        // clear it: M4/M5 = size - 2 bytes from IDX
        LDY #0
        SEC
        LDA [p], Y
        SBC #2
        STA ZP.M4
        INY
        LDA [p], Y
        SBC #0
        STA ZP.M5
        LDA ZP.IDXL
        STA qL
        LDA ZP.IDXH
        STA qH
        // whole pages, then the rest
        LDA #0
        LDY #0
        LDX ZP.M5
        loop
        {
            CPX #0
            if (Z) { break; }
            loop
            {
                STA [q], Y
                INY
                STA [q], Y
                INY
                STA [q], Y
                INY
                STA [q], Y
                INY
                if (Z) { break; }
            }
            INC qH
            DEX
        }
        loop
        {
            CPY ZP.M4
            if (Z) { break; }
            STA [q], Y
            INY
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

    // p = [p + 2] (the next free block)
    nextFree()
    {
        LDY #2
        LDA [p], Y
        TAX
        INY
        LDA [p], Y
        STA pH
        STX pL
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
        STA qL
        STY qH
        LDY #2
        PLA
        STA [q], Y
        INY
        TXA
        STA [q], Y
    }

    // IDX = memory from Allocate (0 does nothing). C clear (HeapCorrupt) if IDX is not
    // a block of this heap or is already free. IDX is preserved.
    Free()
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
        STA qL
        LDA ZP.IDXH
        SBC #0
        STA ZP.M1
        STA qH
        LDA ZP.M0
        AND #0x07
        if (NZ) { corrupt(); return; }
        LDA ZP.M1
        CMP ZP.HEAPSTART
        if (NC) { corrupt(); return; }
        CMP Slots.RamTop
        if (C) { corrupt(); return; }
        // M4/M5 = size: a multiple of 8, not 0
        LDY #0
        LDA [q], Y
        STA ZP.M4
        INY
        LDA [q], Y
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
        CMP Slots.RamTop
        if (Z)
        {
            LDA ZP.M6
            if (NZ) { corrupt(); return; }
        }
        else
        {
            if (C) { corrupt(); return; }
        }
        // find the neighbours: M2/M3 = previous free block (0 = none), p = next one
        STZ ZP.M2
        STZ ZP.M3
        LDA ZP.FREELISTL
        STA pL
        LDA ZP.FREELISTH
        STA pH
        loop
        {
            LDA pH
            if (Z) { break; }
            // stop at the first free block above this one
            LDA ZP.M0
            CMP pL
            LDA ZP.M1
            SBC pH
            if (NC) { break; }          // block < p
            // p <= block: p + its size must not pass the block (else double free)
            LDY #0
            CLC
            LDA [p], Y
            ADC pL
            STA ZP.TEMP
            INY
            LDA [p], Y
            ADC pH
            TAX
            LDA ZP.M0
            CMP ZP.TEMP
            TXA
            STA ZP.TEMP
            LDA ZP.M1
            SBC ZP.TEMP
            if (NC) { corrupt(); return; }   // block inside a free block
            LDA pL
            STA ZP.M2
            LDA pH
            STA ZP.M3
            nextFree();
        }
        // the block must end at or before the next free block
        LDA pH
        if (NZ)
        {
            LDA pL
            CMP ZP.M6
            LDA pH
            SBC ZP.M7
            if (NC) { corrupt(); return; }
        }
        // merge with the next free block if they touch, else link to it
        // (block end = p implies p is not 0: the end is never 0)
        LDA pL
        CMP ZP.M6
        if (Z)
        {
            LDA pH
            CMP ZP.M7
            if (Z)
            {
                // size += next's size, next = next's next
                CLC
                LDY #0
                LDA [p], Y
                ADC ZP.M4
                STA ZP.M4
                INY
                LDA [p], Y
                ADC ZP.M5
                STA ZP.M5
                nextFree();
            }
        }
        LDY #2
        LDA pL
        STA [q], Y
        INY
        LDA pH
        STA [q], Y
        LDY #0
        LDA ZP.M4
        STA [q], Y
        INY
        LDA ZP.M5
        STA [q], Y
        // merge with the previous free block if they touch, else link it to this block
        LDA ZP.M3
        if (NZ)
        {
            LDA ZP.M2
            STA pL
            LDA ZP.M3
            STA pH
            CLC
            LDY #0
            LDA [p], Y
            ADC ZP.M2
            STA ZP.TEMP
            INY
            LDA [p], Y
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
                    LDA [p], Y
                    ADC ZP.M4
                    STA [p], Y
                    INY
                    LDA [p], Y
                    ADC ZP.M5
                    STA [p], Y
                    INY
                    LDA [q], Y
                    STA [p], Y
                    INY
                    LDA [q], Y
                    STA [p], Y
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
            LDA pH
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
            LDA pH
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

    // p = first free block, M4/M5 = its size - 2
    walk()
    {
        LDA ZP.FREELISTL
        STA pL
        LDA ZP.FREELISTH
        STA pH
        usable();
    }

    // p = next free block, M4/M5 = its size - 2
    step()
    {
        nextFree();
        usable();
    }

    usable()
    {
        LDA pH
        if (Z) { return; }              // end of the list
        LDY #0
        SEC
        LDA [p], Y
        SBC #2
        STA ZP.M4
        INY
        LDA [p], Y
        SBC #0
        STA ZP.M5
    }
}

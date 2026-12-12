unit Disk bank
{
    // v3: the HF3 file system in the 512K flash (Docs/FileSystem.md). This unit is banked: the
    // boot copies it from the flash's 0x0C000 into RAM page 9, and File's doors (File.asm)
    // switch the window to it and call through Entries.
    //
    // The flash, in 4K sectors:
    //   0x00000-0x07FFF  clusters 1-8      file data
    //   0x08000-0x0BFFF  4 metadata slots  (one 4K sector each)
    //   0x0C000-0x0FFFF  the BIOS          (banked part, then the fixed 8K)
    //   0x10000-0x7FFFF  clusters 9-120    file data
    //
    // The metadata (header, cluster table, directory) is held in RAM here while the BIOS runs.
    // A commit writes all of it to the next slot (the oldest): erase, the table and directory,
    // then the header with its sequence number and checksum last. At boot the valid slot with
    // the highest sequence number wins, so a commit cut off by a power failure leaves the one
    // before it. Clusters are erased when a save takes them (round robin from the last one
    // taken), and the save's chain is only in RAM until its commit.
    //
    // Metadata (0x890 bytes):
    //   0-2    'H' 'F' '3'
    //   3-6    sequence number (LSB first)
    //   7-13   zero
    //   14-15  checksum: the 16-bit sum of all the bytes, these two counted as zero
    //   16     cluster table: one byte per cluster (128): 0 free, 0xFF last of its file, else
    //          the next; entries 0 and 121-127 hold 0xFF
    //   144    directory: 64 entries of 32 bytes: name[16] zero padded, flags (bit 7
    //          executable), first cluster (0 for an empty file), length (3), 11 spare.
    //          name[0] = 0: unused

    friend Xmodem;

    const uint meta        = 0xD700;
    const uint sequence    = 0xD703;
    const uint checkL      = 0xD70E;
    const uint checkH      = 0xD70F;
    const uint table       = 0xD710;
    const uint dir         = 0xD790;
    const uint metaSize    = 0x0890;
    const uint slotHeader  = 0xD6F0;    // 16 bytes: a slot's header while choosing one
    const byte clusters    = 120;
    const byte entries     = 64;
    const byte entrySize   = 32;

    reserve 0xD6F0, 0x0910               // the metadata and slotHeader: code stays below

    const uint best        = 0x061D;    // the slot chosen (0xFF: none)
    const uint rejected    = 0x061E;    // 4 bytes: not 0 for a slot whose checksum failed
    const uint bestSeq     = 0x0622;    // 4 bytes: its sequence number
    const uint slot        = 0x0626;    // the slot being looked at
    const byte sumL        = ZP.M4;
    const byte sumH        = ZP.M5;
    const byte countL      = ZP.M6;
    const byte countH      = ZP.M7;
    const byte destL       = ZP.M8;     // Load: where the next cluster goes
    const byte destH       = ZP.M9;
    const byte leftL       = ZP.M10;    // Load: bytes still to read
    const byte leftH       = ZP.M11;
    const byte savedL      = ZP.M12;    // Initialize: the checksum the slot holds
    const byte savedH      = ZP.M13;

    const string signature = "HF3";

    // File's doors, in the order of File.doInitialize ... File.doSend
    const uint[] Entries = {
        Disk.Initialize, Disk.lookUp, Disk.Delete, Disk.Dir, Disk.StartSave,
        Disk.Flush, Disk.EndSave, Disk.StartLoad, Disk.NextStream, Disk.Format,
        Disk.Load, Disk.Size, Disk.FreeSpace, Xmodem.Receive, Xmodem.Send
    };

    // At reset (after the bank was copied): reads the newest valid metadata.
    Initialize()
    {
        STZ File.mode
        STZ File.pending
        SMB1 ZP.FLAGS                   // Flag.EEPROM: the flash is always there
        RMB3 ZP.FLAGS                   // Flag.Formatted
        LDX #3
        loop
        {
            STZ rejected, X
            DEX
            if (MI) { break; }
        }
        loop
        {
            chooseSlot();
            if (NC)
            {
                LDX #3                  // none: a FORMAT starts the sequence again
                loop
                {
                    STZ sequence, X
                    DEX
                    if (MI) { break; }
                }
                break;
            }
            LDA best
            slotAddress();
            LDA #(meta % 256)
            STA ZP.IDXL
            LDA #(meta / 256)
            STA ZP.IDXH
            LDA #(metaSize % 256)
            STA ZP.ACCL
            LDA #(metaSize / 256)
            STA ZP.ACCH
            readHere();
            LDA checkL
            STA savedL
            LDA checkH
            STA savedH
            checksum();                 // (sets checkL / checkH to zero)
            LDA sumL
            CMP savedL
            if (Z)
            {
                LDA sumH
                CMP savedH
                if (Z)
                {
                    STA checkH
                    LDA savedL
                    STA checkL
                    countFree();
                    SMB3 ZP.FLAGS       // Flag.Formatted
                    LDA sequence        // the next clusters taken start somewhere new
                    loop
                    {
                        CMP # clusters
                        if (NC) { break; }
                        SBC # clusters
                    }
                    STA File.hint
                    break;
                }
            }
            LDX best
            LDA #1
            STA rejected, X
        }
        STZ ZP.LastError
    }

    // Out: C set and best = the slot with a signature and the highest sequence number that is
    // not rejected; C clear if there is none.
    chooseSlot()
    {
        LDA #0xFF
        STA best
        STZ slot
        loop
        {
            LDX slot
            LDA rejected, X
            if (Z)
            {
                TXA
                slotAddress();
                LDA #(slotHeader % 256)
                STA ZP.IDXL
                LDA #(slotHeader / 256)
                STA ZP.IDXH
                LDA #16
                STA ZP.ACCL
                STZ ZP.ACCH
                readHere();
                LDA slotHeader
                CMP #'H'
                if (Z)
                {
                    LDA slotHeader + 1
                    CMP #'F'
                    if (Z)
                    {
                        LDA slotHeader + 2
                        CMP #'3'
                    }
                }
                if (Z)                  // signed: newer than the best so far?
                {
                    LDA best
                    if (PL)
                    {
                        SEC
                        LDA bestSeq
                        SBC slotHeader + 3
                        LDA bestSeq + 1
                        SBC slotHeader + 4
                        LDA bestSeq + 2
                        SBC slotHeader + 5
                        LDA bestSeq + 3
                        SBC slotHeader + 6
                    }
                    else
                    {
                        CLC
                    }
                    if (NC)
                    {
                        LDA slot
                        STA best
                        LDX #3
                        loop
                        {
                            LDA slotHeader + 3, X
                            STA bestSeq, X
                            DEX
                            if (MI) { break; }
                        }
                    }
                }
            }
            INC slot
            LDA slot
            CMP #4
            if (Z) { break; }
        }
        LDA best
        ASL A                           // C set for 0xFF
        if (C) { CLC return; }
        SEC
    }

    // A = slot (0-3). Out: TOP = its flash address (0x08000 + slot * 0x1000).
    slotAddress()
    {
        ASL A
        ASL A
        ASL A
        ASL A
        ORA #0x80
        STA ZP.TOP1
        STZ ZP.TOP0
        STZ ZP.TOP2
    }

    // Flash.read into this bank (or low RAM)
    readHere()
    {
        LDA ZP.BANK
        STA Flash.toBank
        Flash.read();
    }

    // Out: sumL/sumH = the 16-bit sum of the metadata's bytes, with checkL/checkH set to zero.
    checksum()
    {
        STZ checkL
        STZ checkH
        STZ sumL
        STZ sumH
        LDA #(meta % 256)
        STA ZP.IDYL
        LDA #(meta / 256)
        STA ZP.IDYH
        LDA #(metaSize % 256)
        STA countL
        LDA #(metaSize / 256)
        STA countH
        loop
        {
            LDA [ZP.IDY]
            CLC
            ADC sumL
            STA sumL
            if (C) { INC sumH }
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
            LDA countL
            ORA countH
            if (Z) { break; }
        }
    }

    // freeCount = the clusters the table says are free
    countFree()
    {
        STZ File.freeCount
        LDX # clusters
        loop
        {
            LDA table, X
            if (Z) { INC File.freeCount }
            DEX
            if (Z) { break; }
        }
    }

    // Writes the metadata to the next slot: erase, body, then the header.
    // Out: C clear (FlashError) if the flash did not take it.
    commit()
    {
        INC sequence
        if (Z)
        {
            INC sequence + 1
            if (Z)
            {
                INC sequence + 2
                if (Z) { INC sequence + 3 }
            }
        }
        checksum();
        LDA sumL
        STA checkL
        LDA sumH
        STA checkH
        LDA sequence
        AND #3
        slotAddress();
        Flash.Erase();
        if (NC) { return; }
        LDA #16
        STA ZP.TOP0
        LDA #((meta + 16) % 256)
        STA ZP.IDXL
        LDA #((meta + 16) / 256)
        STA ZP.IDXH
        LDA #((metaSize - 16) % 256)
        STA ZP.ACCL
        LDA #((metaSize - 16) / 256)
        STA ZP.ACCH
        writeHere();
        if (NC) { return; }
        LDA sequence
        AND #3
        slotAddress();
        LDA #(meta % 256)
        STA ZP.IDXL
        LDA #(meta / 256)
        STA ZP.IDXH
        LDA #16
        STA ZP.ACCL
        STZ ZP.ACCH
        writeHere();
    }

    // Flash.write from this bank (or low RAM)
    writeHere()
    {
        LDA ZP.BANK
        STA Flash.fromBank
        Flash.write();
    }

    // Out: C set if the flash holds a file system, else EEPROMError. Unless a save is in
    // progress, first frees the clusters of a save that was abandoned or failed (they were
    // only ever taken in RAM).
    ready()
    {
        LDA ZP.FLAGS
        AND #(Flag.EEPROM | Flag.Formatted)
        CMP #(Flag.EEPROM | Flag.Formatted)
        if (NZ)
        {
            diskError();
            return;
        }
        LDA File.mode
        CMP # FileMode.Saving
        if (Z) { return; }              // C is set
        LDA File.pending
        freeChain();
        STZ File.pending
        SEC
    }

    diskError()
    {
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    notFound()
    {
        LDA # ErrorID.FileNotFound
        SysCalls.Error();
    }

    full()
    {
        LDA # ErrorID.EEPROMFull
        SysCalls.Error();
    }

    // A = first cluster: marks its chain free in the table, counting the clusters.
    // Stops at anything that is not a cluster number.
    freeChain()
    {
        LDY # clusters                  // a chain is never longer (a damaged one could loop)
        loop
        {
            validCluster();
            if (NC) { break; }
            TAX
            LDA table, X
            STZ table, X
            INC File.freeCount
            DEY
            if (Z) { break; }
        }
    }

    // A = a table value. Out: C set if it is a cluster number (1-120). A is kept.
    validCluster()
    {
        CMP #1
        if (NC) { return; }
        CMP #(clusters + 1)
        if (C) { CLC return; }
        SEC
    }

    // A = cluster (1-120), chunk = its 256-byte piece. Out: TOP = the flash address.
    clusterAddress()
    {
        DEC A
        CMP #8
        if (C) { ADC #7 }               // clusters 9 on: past the metadata and the BIOS (+8)
        PHA
        ASL A
        ASL A
        ASL A
        ASL A
        ORA File.chunk
        STA ZP.TOP1
        PLA
        LSR A
        LSR A
        LSR A
        LSR A
        STA ZP.TOP2
        STZ ZP.TOP0
    }

    // A = entry (0-63). Out: ptr = the entry.
    entryAt()
    {
        STZ File.ptrH
        ASL A
        ASL A
        ASL A
        ROL File.ptrH
        ASL A
        ROL File.ptrH
        ASL A
        ROL File.ptrH
        CLC
        ADC #(dir % 256)
        STA File.ptrL
        LDA File.ptrH
        ADC #(dir / 256)
        STA File.ptrH
    }

    // Looks for NameBuffer in the directory. Out: C set; A = 1 (NZ) if found, entry and ptr
    // give it; A = 0 (Z) if not, hasFree / freeEntry give the first free entry.
    findEntry()
    {
        STZ File.hasFree
        STZ File.entry
        loop
        {
            LDA File.entry
            entryAt();
            LDA [File.ptr]
            if (Z)
            {
                LDA File.hasFree
                if (Z)
                {
                    INC File.hasFree
                    LDA File.entry
                    STA File.freeEntry
                }
            }
            else
            {
                LDY #0
                loop
                {
                    LDA [File.ptr], Y
                    CMP Buffers.NameBuffer, Y
                    if (NZ) { break; }
                    INY
                    CPY #16
                    if (Z)
                    {
                        LDA #1
                        SEC
                        return;
                    }
                }
            }
            INC File.entry
            LDA File.entry
            CMP # entries
            if (Z) { break; }
        }
        LDA #0
        SEC
    }

    // ready, findEntry, and the executable test when type = FindExecutable.
    // Out: C clear on error; else A = 1 / NZ if found, A = 0 / Z if not.
    lookUp()
    {
        ready();
        if (NC) { return; }
        findEntry();
        if (Z) { return; }
        LDA File.type
        CMP # File.DirWalkAction.FindExecutable
        if (Z)
        {
            LDY #16
            LDA [File.ptr], Y
            if (PL)
            {
                LDA #0                  // a data file: not what was asked for
                SEC
                return;
            }
        }
        LDA #1
        SEC
    }

    // lookUp; FileNotFound if the file is not there. Out: C set, cluster, chunk and length
    // from its entry.
    open()
    {
        lookUp();
        if (NC) { return; }
        if (Z)
        {
            notFound();
            return;
        }
        LDY #17
        LDA [File.ptr], Y
        STA File.cluster
        INY
        LDX #0
        loop
        {
            LDA [File.ptr], Y
            STA File.length0, X
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
        STZ File.chunk
        SEC
    }

    // NameBuffer, type. Out: C set and TOP = the file's length.
    Size()
    {
        lookUp();
        if (NC) { return; }
        if (Z)
        {
            notFound();
            return;
        }
        LDY #18
        LDX #0
        loop
        {
            LDA [File.ptr], Y
            STA ZP.TOP0, X
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
        STZ ZP.TOP3
        SEC
    }

    // NameBuffer, type. Opens the file for NextStream.
    StartLoad()
    {
        open();
        if (NC) { return; }
        LDA # FileMode.Loading
        STA File.mode
        SEC
    }

    // Out: C set and up to 256 bytes in FileDataBuffer (count in TransferLength);
    // C clear at the end of the file (or on an error).
    NextStream()
    {
        LDA File.mode
        CMP # FileMode.Loading
        if (NZ)
        {
            CLC
            return;
        }
        LDA File.length0
        ORA File.length1
        ORA File.length2
        if (Z)
        {
            STZ File.mode               // end of file
            CLC
            return;
        }
        LDA File.cluster
        validCluster();
        if (NC)
        {
            STZ File.mode               // the chain ends early: corrupt
            diskError();
            return;
        }
        clusterAddress();
        STZ ZP.IDXL
        LDA #(Buffers.FileDataBuffer / 256)
        STA ZP.IDXH
        STZ ZP.ACCL
        LDA #1
        STA ZP.ACCH
        readHere();
        STZ File.TransferLengthL
        STZ File.TransferLengthH
        LDA File.length1
        ORA File.length2
        if (NZ)
        {
            INC File.TransferLengthH    // a full 256 bytes
            LDA File.length1
            if (Z) { DEC File.length2 }
            DEC File.length1
        }
        else
        {
            LDA File.length0
            STA File.TransferLengthL
            STZ File.length0
        }
        INC File.chunk
        LDA File.chunk
        CMP #16
        if (Z)
        {
            STZ File.chunk
            LDX File.cluster
            LDA table, X
            STA File.cluster
        }
        SEC
    }

    // NameBuffer, type, IDX = where to load, ACC = the most bytes that may be loaded.
    // Loads the whole file, a cluster at a time, written with the caller's window.
    // Out: C set and ACC = bytes loaded; C clear with FileNotFound, OutOfMemory (nothing
    // is loaded) or EEPROMError.
    Load()
    {
        open();
        if (NC) { return; }
        LDA File.length2
        if (Z)
        {
            LDA ZP.ACCL
            CMP File.length0
            LDA ZP.ACCH
            SBC File.length1
        }
        else
        {
            CLC
        }
        if (NC)
        {
            LDA # ErrorID.OutOfMemory
            SysCalls.Error();
            return;
        }
        LDA ZP.IDXL
        STA destL
        LDA ZP.IDXH
        STA destH
        LDA File.length0
        STA leftL
        LDA File.length1
        STA leftH
        LDA File.callerBank
        STA Flash.toBank
        loop
        {
            LDA leftL
            ORA leftH
            if (Z) { break; }
            LDA File.cluster
            validCluster();
            if (NC)
            {
                diskError();
                return;
            }
            clusterAddress();           // chunk is 0
            LDA destL
            STA ZP.IDXL
            LDA destH
            STA ZP.IDXH
            LDA leftH
            CMP #0x10
            if (C)                      // a whole cluster
            {
                STZ ZP.ACCL
                LDA #0x10
                STA ZP.ACCH
            }
            else
            {
                STA ZP.ACCH
                LDA leftL
                STA ZP.ACCL
            }
            SEC
            LDA leftL
            SBC ZP.ACCL
            STA leftL
            LDA leftH
            SBC ZP.ACCH
            STA leftH
            CLC
            LDA destL
            ADC ZP.ACCL
            STA destL
            LDA destH
            ADC ZP.ACCH
            STA destH
            Flash.read();
            LDX File.cluster
            LDA table, X
            STA File.cluster
        }
        LDA File.length0
        STA ZP.ACCL
        LDA File.length1
        STA ZP.ACCH
        STZ File.mode
        SEC
    }

    // NameBuffer. Starts saving it (replacing a file of that name at EndSave).
    StartSave()
    {
        ready();
        if (NC) { return; }
        findEntry();
        STZ File.saveOld
        if (NZ)
        {
            LDY #17
            LDA [File.ptr], Y
            STA File.saveOld
            LDA File.entry
        }
        else
        {
            LDA File.hasFree
            if (Z)
            {
                LDA # ErrorID.DirectoryFull
                SysCalls.Error();
                return;
            }
            LDA File.freeEntry
        }
        STA File.saveEntry
        LDX #15
        loop
        {
            LDA Buffers.NameBuffer, X
            STA File.SaveName, X
            DEX
            if (MI) { break; }
        }
        STZ File.first
        STZ File.cluster
        STZ File.length0
        STZ File.length1
        STZ File.length2
        STZ File.fill
        LDA #16
        STA File.chunk                  // no cluster yet
        LDA # FileMode.Saving
        STA File.mode
        SEC
    }

    // FileDataBuffer is full: writes its 256 bytes.
    Flush()
    {
        LDA #0
        writeChunk();
    }

    // A = bytes of FileDataBuffer to write (0 = 256), into the next 256 bytes of the file,
    // taking (and erasing) a new cluster when the last one is full.
    // Out: C clear on failure (EEPROMFull, FlashError).
    writeChunk()
    {
        PHA
        LDA File.chunk
        CMP #16
        if (Z)
        {
            newCluster();
            if (NC) { PLA CLC return; }
        }
        LDA File.cluster
        clusterAddress();
        STZ ZP.IDXL
        LDA #(Buffers.FileDataBuffer / 256)
        STA ZP.IDXH
        PLA
        STA ZP.ACCL
        STZ ZP.ACCH
        if (Z) { INC ZP.ACCH }          // 256
        writeHere();
        if (NC) { return; }
        INC File.chunk
        SEC
    }

    // Takes the next free cluster after hint, links it to the save's chain and erases it.
    // Out: C clear on failure.
    newCluster()
    {
        LDA File.freeCount
        if (Z)
        {
            full();
            return;
        }
        LDX File.hint
        LDY # clusters
        loop
        {
            INX
            CPX #(clusters + 1)
            if (C) { LDX #1 }
            LDA table, X
            if (Z) { break; }
            DEY
            if (Z)
            {
                full();                 // the count was wrong: none is free
                return;
            }
        }
        STX File.hint
        LDA #0xFF
        STA table, X
        DEC File.freeCount
        LDY File.cluster
        if (NZ)
        {
            TXA
            STA table, Y
        }
        else
        {
            STX File.first
            STX File.pending
        }
        STX File.cluster
        STZ File.chunk
        TXA
        clusterAddress();
        Flash.Erase();
    }

    // type = 0x80 executable / 0x00 data. Finishes the file started by StartSave: its last
    // bytes, its directory entry, the replaced file's clusters freed, and one commit.
    EndSave()
    {
        LDA File.mode
        STZ File.mode
        CMP # FileMode.Saving
        if (NZ)
        {
            CLC                         // nothing saved (LastError tells why it failed)
            return;
        }
        LDA File.fill
        if (NZ)
        {
            writeChunk();
            if (NC) { return; }
        }
        LDA File.saveEntry
        entryAt();
        LDY #0
        loop
        {
            LDA File.SaveName, Y
            STA [File.ptr], Y
            INY
            CPY #16
            if (Z) { break; }
        }
        LDA File.type
        AND #0x80
        STA [File.ptr], Y               // 16: flags
        INY
        LDA File.first
        STA [File.ptr], Y               // 17: first cluster
        INY
        LDX #0
        loop
        {
            LDA File.length0, X         // 18-20: length
            STA [File.ptr], Y
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
        LDA #0
        loop
        {
            STA [File.ptr], Y           // 21-31: spare
            INY
            CPY # entrySize
            if (Z) { break; }
        }
        LDA File.saveOld
        freeChain();
        STZ File.pending
        commit();
    }

    // NameBuffer
    Delete()
    {
        ready();
        if (NC) { return; }
        findEntry();
        if (Z)
        {
            notFound();
            return;
        }
        LDY #17
        LDA [File.ptr], Y
        PHA
        LDY #0
        LDA #0
        loop
        {
            STA [File.ptr], Y
            INY
            CPY # entrySize
            if (Z) { break; }
        }
        PLA
        freeChain();
        commit();
    }

    // Prints the directory: name, size, '*' for executables, then the free space.
    Dir()
    {
        ready();
        if (NC) { return; }
        STZ File.scan
        loop
        {
            LDA File.scan
            entryAt();
            LDA [File.ptr]
            if (NZ)
            {
                printEntry();
            }
            INC File.scan
            LDA File.scan
            CMP # entries
            if (Z) { break; }
        }
        FreeSpace();
        Long.Print();
        LDA #(Messages.BytesFree % 256)
        LDY #(Messages.BytesFree / 256)
        Print.AY();
        SEC
    }

    // the entry at ptr
    printEntry()
    {
        LDY #0
        loop
        {
            LDA [File.ptr], Y
            if (Z) { break; }
            Serial.WriteChar();
            INY
            CPY #16
            if (Z) { break; }
        }
        STY ZP.TEMP
        SEC
        LDA #(File.nameLength + 1)
        SBC ZP.TEMP
        TAY
        Print.Spaces();
        LDY #18
        LDA [File.ptr], Y
        STA ZP.TOP0
        INY
        LDA [File.ptr], Y
        STA ZP.TOP1
        INY
        LDA [File.ptr], Y
        STA ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDY #16
        LDA [File.ptr], Y
        if (MI)
        {
            Print.Space();
            LDA #'*'
            Serial.WriteChar();
        }
        Print.NewLine();
    }

    // Out: TOP = free bytes (free clusters * 4096), C set; C clear on error.
    FreeSpace()
    {
        STZ ZP.TOP0
        STZ ZP.TOP3
        ready();
        if (NC) { return; }
        LDA File.freeCount
        ASL A
        ASL A
        ASL A
        ASL A
        STA ZP.TOP1
        LDA File.freeCount
        LSR A
        LSR A
        LSR A
        LSR A
        STA ZP.TOP2
        SEC
    }

    // Erases every file: an empty table and directory, committed.
    Format()
    {
        STZ File.pending
        LDX #2
        loop
        {
            LDA signature, X
            STA meta, X
            DEX
            if (MI) { break; }
        }
        LDX #7
        loop
        {
            STZ meta, X                 // 7-13 (14-15: the checksum)
            INX
            CPX #14
            if (Z) { break; }
        }
        LDX #0
        loop
        {
            TXA
            validCluster();
            LDA #0
            if (NC) { LDA #0xFF }
            STA table, X
            INX
            CPX #128
            if (Z) { break; }
        }
        LDA #(dir % 256)
        STA ZP.IDYL
        LDA #(dir / 256)
        STA ZP.IDYH
        LDX #8                          // 2048 bytes
        LDY #0
        loop
        {
            LDA #0
            loop
            {
                STA [ZP.IDY], Y
                INY
                if (Z) { break; }
            }
            INC ZP.IDYH
            DEX
            if (Z) { break; }
        }
        LDA # clusters
        STA File.freeCount
        SMB3 ZP.FLAGS                   // Flag.Formatted
        commit();
    }
}

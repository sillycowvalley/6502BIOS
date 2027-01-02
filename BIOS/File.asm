unit File
{
    // The file system (Docs/FileSystem.md) on the v2 board's CompactFlash card: files in chains
    // of 512-byte sectors, an allocation table, and one directory of 1024 entries in which each
    // entry names the folder it is in. Names are paths: "/" separates folders, "." is this
    // folder and ".." the parent; a path that does not start with "/" starts at the current
    // folder. Data moves through FileDataBuffer 256 bytes at a time.

    const byte SectorSource    = ZP.FS0;    // AppendStream source (API)
    const byte SectorSourceL   = ZP.FS0;
    const byte SectorSourceH   = ZP.FS1;
    const byte TransferLength  = ZP.FS2;    // byte count in / out (API)
    const byte TransferLengthL = ZP.FS2;
    const byte TransferLengthH = ZP.FS3;

    const byte nameLength      = 15;        // characters in a name (one part of a path)

    enum FileMode
    {
        Idle    = 0,
        Loading = 1,
        Saving  = 2,
        Failed  = 3,
    }

    enum DirWalkAction
    {
        FindFile       = 2,             // any file or folder
        FindExecutable = 3,             // a program (EntryFlag.Executable)
        FindVM         = 4,             // a Hopper VM program (EntryFlag.VM)
        FindFolder     = 5,             // a folder (EntryFlag.Folder)
    }

    // the flag each DirWalkAction from FindExecutable on looks for
    const byte[] actionFlags = { EntryFlag.Executable, EntryFlag.VM, EntryFlag.Folder };

    // Directory entry flags (byte 16)
    flags EntryFlag
    {
        VM         = 0x20,  // a Hopper VM program (run through vm)
        Folder     = 0x40,  // a folder: no data, other entries name it as their parent
        Executable = 0x80,
    }

    // A = character. Out: C set for 'a'-'z', 'A'-'Z', '0'-'9', '.' or '-'. A is kept.
    IsNameChar()
    {
        CMP #'-'
        if (Z) { SEC return; }
        CMP #'.'
        if (Z) { SEC return; }
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC return; }
        PHA
        ORA #0x20                       // 'A'-'Z' as 'a'-'z'
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            PLA
            if (NC) { SEC return; }
            CLC
            return;
        }
        PLA
        CLC
    }

    // A = character, returned in upper case
    ToUpper()
    {
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC)
            {
                AND #0xDF
            }
        }
    }

    // STR = path, A = DirWalkAction. Out: C set if the file (or, for FindFile, folder) exists.
    Exists()
    {
        STA type
        lookUp();
        if (NC) { return; }
        CMP #1
    }

    // SectorSource = data, TransferLength = bytes. Out: C clear when the disk is full
    // or the file would pass its size limit (EEPROMFull). SectorSource and TransferLength are kept.
    AppendStream()
    {
        LDA SectorSourceL
        STA ZP.M2
        LDA SectorSourceH
        STA ZP.M3
        LDA TransferLengthL
        STA ZP.M0
        LDA TransferLengthH
        STA ZP.M1
        loop
        {
            LDA ZP.M0
            ORA ZP.M1
            if (Z) { break; }
            LDA mode
            CMP # FileMode.Saving
            if (NZ) { CLC return; }
            LDA length2
            CMP #0xFF
            if (Z)                      // near 16 MB: a byte at a time, AppendByte checks the limit
            {
                LDA [ZP.M2]
                AppendByte();
                if (NC) { return; }
                LDA #1
            }
            else
            {
                // as many bytes as fit in FileDataBuffer: 256 - fill, at most what is left
                SEC
                LDA #0
                SBC fill                // room: 0 means 256
                LDX ZP.M1
                if (Z)                  // under 256 left: at most M0
                {
                    CMP #0
                    if (Z)
                    {
                        LDA ZP.M0
                    }
                    else
                    {
                        CMP ZP.M0
                        if (C) { LDA ZP.M0 }
                    }
                }
                STA ZP.M4               // bytes this time (0 = 256)
                LDY #0
                LDX fill
                loop
                {
                    LDA [ZP.M2], Y
                    STA Buffers.FileDataBuffer, X
                    INX
                    INY
                    CPY ZP.M4
                    if (Z) { break; }
                }
                STX fill
                LDA ZP.M4               // length += bytes this time
                SEC                     // 256: length0 stays, one more in length1
                if (NZ)
                {
                    CLC
                    ADC length0
                    STA length0
                }
                if (C)
                {
                    INC length1
                    if (Z) { INC length2 }
                }
                LDA fill
                if (Z)
                {
                    flushHalf();
                    if (NC) { failSave(); return; }
                }
                LDA ZP.M4
            }
            // source += A, left -= A (A = 0: 256)
            STA ZP.M4
            CLC
            ADC ZP.M2
            STA ZP.M2
            if (C) { INC ZP.M3 }
            SEC
            LDA ZP.M0
            SBC ZP.M4
            STA ZP.M0
            if (NC) { DEC ZP.M1 }
            LDA ZP.M4
            if (Z)
            {
                INC ZP.M3
                DEC ZP.M1
            }
        }
        SEC
    }

    failSave()
    {
        LDA # FileMode.Failed
        STA mode
        CLC
    }

    // Abandons any load or save (the next operation re-reads what it needs).
    Close()
    {
        STZ mode
    }

    // The volume is up to 65535 sectors of 512 bytes (32 MB):
    //   sector 0        header: 'H' 'F' '4', then (2 bytes each, LSB first) the volume size in
    //                   sectors, free sectors, where to look for a free sector, the first
    //                   sector of a save in progress (0: none), and the directory's end (one
    //                   past the highest entry ever used)
    //   sectors 1-256   allocation table: 2 bytes per sector, 0 = free, 0xFFFF = last sector
    //                   of its file, otherwise the next sector (the entries of sectors 0-320
    //                   and of sectors past the volume hold 0xFFFF)
    //   sectors 257-320 directory: 16 entries of 32 bytes per sector, 1024 entries: name[16]
    //                   zero padded, flags (EntryFlag), parent (2: its folder's entry + 1,
    //                   0 = the root), first sector (2), length (3), 8 spare.
    //                   name[0] = 0: entry unused
    //   sectors 321-    file data
    //
    // Table, directory and header sectors pass through SectorBuffer (0x0800-0x09FF), a
    // write-back cache of one sector. Data moves 256 bytes at a time through FileDataBuffer;
    // the other half of a data sector waits in StreamBuffer (0x0300-0x03FF), so each data
    // sector goes to or from the card once: NextStream reads the whole sector for its first
    // half and copies the second from StreamBuffer; a save copies its first half there and
    // writes the sector with the second. One load or save is open at a time, so they share it.
    // A save links its chain into the table as it goes (in SectorBuffer, written when the
    // buffer is needed for another sector) and records its first sector in the header;
    // EndSave writes the directory entry (the table first), then the header without it. A save
    // that is abandoned, fails, or is cut off by a power failure is freed by the next file call:
    // a link that never reached the card leaves its sector free there. If its directory entry did
    // reach the card, the file is whole: the next file call keeps it and finishes the header.

    const byte mode        = ZP.FS4;    // FileMode
    const byte sectorL     = ZP.FS5;    // load: the sector being read; save: the sector being filled
    const byte sectorH     = ZP.FS6;
    const byte length0     = ZP.FS7;    // load: bytes left; save: bytes written (FS5-FS9 in this order)
    const byte length1     = ZP.FS8;
    const byte length2     = ZP.FS9;
    const byte fill        = ZP.FS10;   // save: bytes in FileDataBuffer
    const byte half        = ZP.FS11;   // which half of the sector FileDataBuffer is (0 or 1)
    const byte entry       = ZP.FS12;   // the directory entry found (low byte)
    const byte freeEntry   = 0x0B;      // the first free directory entry (low byte) ...
    const byte hasFree     = 0x0C;      // ... if this is not 0
    const byte ptr         = ZP.M15;    // a directory or table entry in SectorBuffer
    const byte ptrL        = ZP.M15;
    const byte ptrH        = ZP.M16;
    const byte scan        = ZP.FLENGTHL;
    const byte type        = ZP.FLENGTHH; // DirWalkAction / file type argument

    // Per-call working values in BIOS zero page scratch (one byte shorter and a cycle quicker
    // than RAM): M5-M7, M10-M14 and M17 are free while File runs (AppendStream uses M0-M4,
    // ptr is M15/M16, CFile keeps M8/M9 across its File calls, and File calls no Heap or Time).

    // State kept apart from the calls that may run during a save (FileExists, FileDir, ...)
    const uint SaveName    = 0x0600;    // name of the file being saved (16 bytes)
    const uint saveEntryL  = 0x0610;    // its directory entry
    const uint saveEntryH  = 0x0611;
    const uint saveParentL = 0x0612;    // the folder of the file being saved (just before
    const uint saveParentH = 0x0613;    //   firstL/H: EndSave copies the four together)
    const uint firstL      = 0x0614;    // first sector of the new file (0: none yet)
    const uint firstH      = 0x0615;
    const uint bufferState = 0x0616;    // what SectorBuffer holds (BufferState)
    const uint bufferTagL  = 0x0617;    // the sector it holds
    const uint bufferTagH  = 0x0618;
    const uint header      = 0x0619;    // header bytes 3-12, as on the card:
    const uint volumeL     = 0x0619;    //   sectors in the volume
    const uint volumeH     = 0x061A;
    const uint freeL       = 0x061B;    //   free sectors, not counting a save in progress
    const uint freeH       = 0x061C;
    const uint hintL       = 0x061D;    //   where to look for a free sector
    const uint hintH       = 0x061E;
    const uint pendingL    = 0x061F;    //   first sector of the save in progress
    const uint pendingH    = 0x0620;
    const uint dirEndL     = 0x0621;    //   one past the highest directory entry ever used
    const uint dirEndH     = 0x0622;
    const byte headerSize  = 10;
    const uint liveFreeL   = 0x0623;    // free sectors now
    const uint liveFreeH   = 0x0624;
    const byte chainL      = ZP.M10;    // a sector being allocated or freed
    const byte chainH      = ZP.M11;
    const byte counting    = ZP.M14;    // freeChain: not 0 to add the freed sectors to liveFree
    const byte wrapped     = ZP.M17;    // allocSector: the search has wrapped round
    const byte hashA       = ZP.M10;   // the directory filter's hash (File.hash): chainL, chainH and
    const byte hashB       = ZP.M11;   //   counting are not in use while it runs
    const byte hashC       = ZP.M14;
    const uint cwdL        = 0x0629;    // the current folder (its entry + 1; 0 = the root)
    const uint cwdH        = 0x062A;
    const byte folderL     = ZP.M5;    // the folder a path walk has reached
    const byte folderH     = ZP.M6;
    const byte entryH      = ZP.M7;    // the directory entry found (high byte)
    const uint freeEntryH  = 0x062E;    // the first free entry (high byte)
    const byte pathPos     = ZP.M12;    // walk: the position in the path at STR
    const byte walkAll     = ZP.M13;    // walk: not 0 to walk the last part of the path too
    const uint saveOldL    = 0x0631;    // first sector of the file it replaces (0: none)
    const uint saveOldH    = 0x0632;
    const uint otherL      = 0x0633;    // Rename: the entry being renamed; Delete: the folder
    const uint otherH      = 0x0634;
    const uint nameSize    = 0x0635;    // DirName: the buffer's size
    // (0x0636: CompactFlash.waitBits; 0x0637-0x0638: Buffers.ChainEnd, ChainIns; 0x063C-0x0641: CompactFlash's last disk error)
    const uint tableL      = 0x0639;    // Load: the table sector whose half is in FileDataBuffer (0: none)
    const uint tableH      = 0x063A;
    const uint tableHalf   = 0x063B;    //   which half: 0 or 0x80
    const uint atType      = 0x06F2;   // ReadAt's last file: its DirWalkAction (0xFF: none; walk sets it)
    const uint atEntry     = 0x06F3;   //   its first sector and length (sectorL ... length2, 5 bytes)
    const uint atPath      = 0x07F0;   //   its path as given (16 bytes, the 0 included; a longer one is not kept)

    const uint firstData   = 321;
    const uint dirSector   = 257;       // the first directory sector (0x0101)
    const byte dirSectors  = 64;
    const byte entrySize   = 32;
    const byte flagsAt     = 16;        // offsets in a directory entry
    const byte parentAt    = 17;
    const byte firstAt     = 19;
    const byte lengthAt    = 21;

    enum BufferState
    {
        Empty = 0,
        Clean = 1,      // a sector as it is on the card
        Dirty = 2,      // a sector changed in RAM, not yet written
    }

    const string signature = "HF4";
    const string binFolder = "/bin";

    // At reset: finds the card and reads the header.
    Initialize()
    {
        LDA #0xFF                       // ReadAt's last file: none
        STA atType
        STZ mode
        STZ bufferState
        STZ cwdL
        STZ cwdH
        CompactFlash.Initialize();
        if (C)
        {
            SMB1 ZP.FLAGS               // Flag.Disk (the card)
            loadHeader();
            if (C) { filterBuild(); }
        }
        STZ ZP.LastError
    }

    // Out: C set if the card is present and formatted, else EEPROMError. Unless a save is in
    // progress, first frees the chain of a save that was abandoned, failed or cut off; one cut
    // off after its directory entry was written is finished instead.
    ready()
    {
        LDA ZP.FLAGS
        AND #(Flag.Disk | Flag.Formatted)
        CMP #(Flag.Disk | Flag.Formatted)
        if (NZ)
        {
            LDA # CompactFlash.Why.NoFileSystem
            diskError();
            return;
        }
        LDA mode
        CMP # FileMode.Saving
        if (Z) { return; }              // C is set
        LDA pendingL
        ORA pendingH
        if (Z) { SEC return; }
        loadHeader();                   // the free count from before that save
        if (NC) { return; }
        LDA pendingL
        STA chainL
        LDA pendingH
        STA chainH
        firstEntry();                   // does an entry have that chain?
        loop
        {
            belowEnd();
            if (NC)                     // no: the save never finished
            {
                STZ counting
                freeChain();
                if (NC) { return; }
                break;
            }
            loadFound();
            if (NC) { return; }
            LDA [ptr]
            if (NZ)
            {
                LDY # firstAt
                LDA [ptr], Y
                CMP chainL
                if (Z)
                {
                    INY
                    LDA [ptr], Y
                    CMP chainH
                    if (Z)
                    {
                        // yes: only the header was not written. The file stays; its sectors,
                        // (length + 511) / 512, come off the free count
                        INY             // lengthAt
                        CLC
                        LDA [ptr], Y
                        ADC #0xFF
                        INY
                        LDA [ptr], Y
                        ADC #1
                        TAX
                        INY
                        LDA [ptr], Y
                        ADC #0
                        ROR A
                        STA chainH
                        TXA
                        ROR A
                        STA chainL
                        SEC
                        LDA liveFreeL
                        SBC chainL
                        STA liveFreeL
                        LDA liveFreeH
                        SBC chainH
                        STA liveFreeH
                        break;
                    }
                }
            }
            nextEntry();
        }
        STZ pendingL
        STZ pendingH
        evict();                        // the freed chain in the table first, then the header
        if (NC) { return; }
        commit();
    }

    // A = CompactFlash.Why: the last disk error (for the shell's message), EEPROMError.
    diskError()
    {
        STA CompactFlash.DiskWhy
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    // A chain that leads to a sector that is not data (the sector in sectorL/H).
    badChain()
    {
        LDA sectorL
        STA CompactFlash.DiskLbaL
        LDA sectorH
        STA CompactFlash.DiskLbaH
        LDA # CompactFlash.Why.BadChain
        diskError();
    }

    notFound()
    {
        LDA # ErrorID.FileNotFound
        SysCalls.Error();
    }

    // Reads the header into its RAM copy and checks the signature (sets or clears Flag.Formatted).
    loadHeader()
    {
        RMB3 ZP.FLAGS                   // Flag.Formatted
        setLba0();
        bufferSector();
        if (NC) { return; }
        LDX #2
        loop
        {
            LDA Buffers.SectorBuffer, X
            CMP signature, X
            if (NZ)
            {
                LDA # CompactFlash.Why.NoFileSystem
                diskError();
                return;
            }
            DEX
            if (MI) { break; }
        }
        LDX #(headerSize - 1)
        loop
        {
            LDA Buffers.SectorBuffer + 3, X
            STA header, X
            DEX
            if (MI) { break; }
        }
        LDA freeL
        STA liveFreeL
        LDA freeH
        STA liveFreeH
        SMB3 ZP.FLAGS                   // Flag.Formatted
        SEC
    }

    setLba0()
    {
        STZ CompactFlash.lbaL
        STZ CompactFlash.lbaH
    }

    // Writes sector 0 straight from the RAM copy of the header: the signature, the header
    // bytes, then zeros (all the sector holds). SectorBuffer is not used, so a table sector
    // waiting there stays there; a copy of sector 0 in it is dropped.
    writeHeader()
    {
        setLba0();
        LDA bufferState
        DEC A
        CMP #2
        if (NC)                         // Clean or Dirty: holds bufferTag
        {
            LDA bufferTagL
            ORA bufferTagH
            if (Z) { STZ bufferState }
        }
        LDA # CompactFlash.cmdWrite
        CompactFlash.command();
        if (NC) { return; }
        LDX #0
        loop
        {
            LDA signature, X
            STA ZP.CFDATA
            INX
            CPX #3
            if (Z) { break; }
        }
        LDX #0
        loop
        {
            LDA header, X
            STA ZP.CFDATA
            INX
            CPX # headerSize
            if (Z) { break; }
        }
        LDY #(256 - 3 - headerSize)
        loop
        {
            STZ ZP.CFDATA
            DEY
            if (Z) { break; }
        }
        LDY #64
        loop
        {
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            STZ ZP.CFDATA
            DEY
            if (Z) { break; }
        }
        CompactFlash.wait();
    }

    // Writes SectorBuffer to sector lbaL/lbaH.
    writeBufferTo()
    {
        tag();
        writeBuffer();
    }

    // SectorBuffer has been changed: writes it to its sector now.
    writeBuffer()
    {
        LDA # BufferState.Dirty
        STA bufferState
        evict();
    }

    // Points the card's buffer at SectorBuffer.
    setBuffer()
    {
        STZ CompactFlash.bufferL
        LDA #(Buffers.SectorBuffer / 256)
        STA CompactFlash.bufferH
        INC A
        STA CompactFlash.buffer2H
    }

    // Makes SectorBuffer hold sector lbaL/lbaH, reading it unless it already does.
    // Out: C clear on a disk error.
    bufferSector()
    {
        LDA bufferState
        DEC A
        CMP #2
        if (NC)                         // Clean or Dirty: holds bufferTag
        {
            LDA CompactFlash.lbaL
            CMP bufferTagL
            if (Z)
            {
                LDA CompactFlash.lbaH
                CMP bufferTagH
                if (Z) { SEC return; }
            }
        }
        evict();
        if (NC) { return; }
        setBuffer();
        CompactFlash.ReadSector();
        if (NC) { return; }
        tag();
        SEC
    }

    // SectorBuffer is the card's sector lbaL/lbaH
    tag()
    {
        LDA CompactFlash.lbaL
        STA bufferTagL
        LDA CompactFlash.lbaH
        STA bufferTagH
        LDA # BufferState.Clean
        STA bufferState
    }

    // Writes SectorBuffer to its sector if it is dirty. lbaL/lbaH are kept.
    // Out: C clear on a disk error.
    evict()
    {
        LDA bufferState
        CMP # BufferState.Dirty
        if (NZ) { SEC return; }         // empty or clean
        LDA CompactFlash.lbaL
        PHA
        LDA CompactFlash.lbaH
        PHA
        LDA bufferTagL
        STA CompactFlash.lbaL
        LDA bufferTagH
        STA CompactFlash.lbaH
        setBuffer();
        CompactFlash.WriteSector();
        if (C) { tag(); }               // the sector now holds exactly SectorBuffer
        PLA
        STA CompactFlash.lbaH
        PLA
        STA CompactFlash.lbaL
    }

    // A = sector low, X = high. Out: its table sector in SectorBuffer, ptr = its entry.
    tableEntry()
    {
        PHA
        TXA
        CLC
        ADC #1
        STA CompactFlash.lbaL
        LDA #0
        ADC #0
        STA CompactFlash.lbaH
        PLA
        ASL A
        STA ptrL
        LDA #(Buffers.SectorBuffer / 256)
        ADC #0
        STA ptrH
        bufferSector();
    }

    // A = entry number low, X = high (0-1023). Out: its directory sector in SectorBuffer,
    // ptr = the entry.
    loadEntry()
    {
        PHA
        STX ZP.TEMP
        LSR A
        LSR A
        LSR A
        LSR A
        STA CompactFlash.lbaL
        LDA ZP.TEMP
        ASL A
        ASL A
        ASL A
        ASL A
        ORA CompactFlash.lbaL           // entry / 16: 0-63
        CLC
        ADC #(dirSector % 256)
        STA CompactFlash.lbaL
        LDA #(dirSector / 256)
        STA CompactFlash.lbaH
        PLA
        AND #0x0F
        ASL A
        ASL A
        ASL A
        ASL A
        ASL A
        STA ptrL
        LDA #(Buffers.SectorBuffer / 256)
        ADC #0
        STA ptrH
        bufferSector();
    }

    // The entry found (entry, entryH) into SectorBuffer, ptr = it.
    loadFound()
    {
        LDA entry
        LDX entryH
        loadEntry();
    }

    // A = sector low, X = high. Out: C set if it is a data sector of the volume. A and X kept.
    isData()
    {
        CMP #(firstData % 256)
        PHA
        TXA
        SBC #(firstData / 256)
        PLA
        if (NC) { return; }             // below the data area
        CMP volumeL
        PHA
        TXA
        SBC volumeH
        PLA
        if (C) { CLC return; }          // past the end of the volume
        SEC
    }

    // Out: C set if entry (entry, entryH) is below the directory's end.
    belowEnd()
    {
        LDA entry
        CMP dirEndL
        LDA entryH
        SBC dirEndH
        if (C) { CLC return; }
        SEC
    }

    // Starts a scan of the directory at entry 0.
    firstEntry()
    {
        STZ entry
        STZ entryH
    }

    nextEntry()
    {
        INC entry
        if (Z) { INC entryH }
    }

    // ptr = the next entry in SectorBuffer (meaningless once the scan moves to the next sector,
    // which loads it again)
    nextPtr()
    {
        CLC
        LDA ptrL
        ADC #32
        STA ptrL
        if (C) { INC ptrH }
    }

    // Looks for NameBuffer in the folder folderL/folderH.
    // Out: C clear on a disk error. Else A = 1 (and NZ) if found: entry and ptr give the entry;
    // or A = 0 (and Z) if not: hasFree / freeEntry give the first free entry (if any).
    findEntry()
    {
        STZ hasFree
        firstEntry();
        loop
        {
            belowEnd();
            if (NC) { break; }
            LDA entry
            AND #0x0F
            if (Z)                      // a new directory sector (16 entries each)
            {
                loadFound();
                if (NC) { return; }
            }
            LDA [ptr]
            if (Z)
            {
                noteFree();
            }
            else
            {
                matchEntry();
                if (C)
                {
                    LDA #1
                    return;
                }
            }
            nextEntry();
            nextPtr();
        }
        LDA entryH                      // none free below the end: the end itself, if there is room
        CMP #(1024 / 256)
        if (NC) { noteFree(); }
        LDA #0
        SEC
    }

    // entry is free: the first free entry, unless one was found before.
    noteFree()
    {
        LDA hasFree
        if (Z)
        {
            INC hasFree
            LDA entry
            STA freeEntry
            LDA entryH
            STA freeEntryH
        }
    }

    // Out: C set if the entry at ptr is named NameBuffer and is in folderL/folderH.
    matchEntry()
    {
        LDY #0
        loop
        {
            LDA [ptr], Y
            CMP Buffers.NameBuffer, Y
            if (NZ)
            {
                CLC
                return;
            }
            INY
            CPY #16
            if (Z) { break; }
        }
        // Y = 16; fall into inFolder for the parent
        inFolder();
    }

    // Out: C set if the entry at ptr is in folderL/folderH.
    inFolder()
    {
        LDY # parentAt
        LDA [ptr], Y
        CMP folderL
        if (NZ) { CLC return; }
        INY
        LDA [ptr], Y
        CMP folderH
        if (NZ) { CLC return; }
        SEC
    }

    // Out: C set if the entry at ptr is a folder.
    isFolder()
    {
        LDY # flagsAt
        LDA [ptr], Y
        AND # EntryFlag.Folder
        CMP #1                          // C set if not 0
    }

    // Copies the part of the path at STR + pathPos up to '/' or the end into NameBuffer (zero
    // padded; names are case-sensitive). Out: C set and X = its length, A = the character after it (0 or '/'),
    // pathPos at that character; else FilenameTooLong / IllegalFilename.
    component()
    {
        LDX #0
        LDY pathPos
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            CMP #'/'
            if (Z) { break; }
            CPX # nameLength
            if (C)
            {
                LDA # ErrorID.FilenameTooLong
                SysCalls.Error();
                return;
            }
            IsNameChar();
            if (NC)
            {
                LDA # ErrorID.IllegalFilename
                SysCalls.Error();
                return;
            }
            STA Buffers.NameBuffer, X
            INX
            INY
        }
        STY pathPos
        PHA
        PHX
        LDA #0
        loop
        {
            STA Buffers.NameBuffer, X   // zero padded to 16 bytes
            INX
            CPX #16
            if (Z) { break; }
        }
        PLX
        PLA
        SEC
    }

    // NameBuffer holds a folder's name, ".", or "..": moves folderL/folderH into it.
    // Out: C clear with FileNotFound if there is no such folder (or EEPROMError).
    enter()
    {
        LDA Buffers.NameBuffer
        CMP #'.'
        if (Z)
        {
            LDA Buffers.NameBuffer + 1
            if (Z) { SEC return; }      // "."
            CMP #'.'
            if (Z)
            {
                LDA Buffers.NameBuffer + 2
                if (Z)                  // "..": the parent (the root's is the root)
                {
                    LDA folderL
                    ORA folderH
                    if (Z) { SEC return; }
                    parentOf();
                    return;
                }
            }
        }
        seekEntry();
        if (NC) { return; }
        if (Z)
        {
            notFound();
            return;
        }
        isFolder();
        if (NC)
        {
            notFound();
            return;
        }
        asFolder();
        SEC
    }

    // folder = entry + 1: the number of the folder at entry. Out: A = folderH.
    asFolder()
    {
        CLC
        LDA entry
        ADC #1
        STA folderL
        LDA entryH
        ADC #0
        STA folderH
    }

    // folderL/folderH (not the root) becomes its own parent. Out: C clear on a disk error.
    parentOf()
    {
        SEC
        LDA folderL
        SBC #1
        PHA
        LDA folderH
        SBC #0
        TAX
        PLA
        loadEntry();
        if (NC) { return; }
        LDY # parentAt
        LDA [ptr], Y
        STA folderL
        INY
        LDA [ptr], Y
        STA folderH
        SEC
    }

    // STR = a path. ready, then walks its folders from the root ("/...") or the current folder: folder is
    // the folder holding its last part, NameBuffer that part. With walkAll set the last part
    // is walked too (folder is the folder the path names; NameBuffer is not used).
    // Out: C set; else FilenameExpected (no last part), FileNotFound (a folder on the way is
    // missing), FilenameTooLong, IllegalFilename or EEPROMError.
    walk()
    {
        LDA #0xFF                       // ReadAt's last file forgotten: every call that changes
        STA atType                      // the directory or the current folder walks a path
        ready();
        if (NC) { return; }
        LDA cwdL
        STA folderL
        LDA cwdH
        STA folderH
        STZ pathPos
        LDA [ZP.STR]
        CMP #'/'
        if (Z)
        {
            STZ folderL
            STZ folderH
            INC pathPos
        }
        loop
        {
            component();
            if (NC) { return; }
            PHA                         // the character after the part (flags kept)
            if (Z)                      // A = 0: the last part
            {
                LDA walkAll
                if (Z)
                {
                    PLA
                    CPX #0
                    if (NZ) { SEC return; }
                    LDA # ErrorID.FilenameExpected
                    SysCalls.Error();
                    return;
                }
            }
            CPX #0
            if (NZ)
            {
                enter();
                if (NC) { PLA return; }
            }
            PLA
            if (Z) { SEC return; }      // walkAll: the whole path walked
            INC pathPos                 // past the '/'
        }
    }

    // STR = path (the last part a name). ready, walk, findEntry, and the flag test when
    // type = FindExecutable, FindVM or FindFolder. Out: C clear on error; else A = 1 / NZ if found, A = 0 / Z if not.
    lookUp()
    {
        STZ walkAll
        walk();
        if (NC) { return; }
        seekEntry();
        if (NC) { return; }
        if (Z) { return; }
        LDX type
        CPX # DirWalkAction.FindExecutable
        if (C)                          // a program, a VM program or a folder: its flag must be set
        {
            LDA actionFlags - DirWalkAction.FindExecutable, X
            LDY # flagsAt
            AND [ptr], Y
            if (Z)
            {
                SEC                     // not what was asked for (A = 0)
                return;
            }
        }
        LDA #1
        SEC
    }

    // lookUp; FileNotFound if the file is not there. Out: C set, entry and ptr = its entry.
    find()
    {
        lookUp();
        if (NC) { return; }
        if (Z) { notFound(); }
    }

    // find. Out: C set, sector and length from its entry.
    open()
    {
        find();
        if (NC) { return; }
        LDY # firstAt
        LDX #0
        loop
        {
            LDA [ptr], Y
            STA sectorL, X              // sectorL, sectorH, length0, length1, length2
            STA atEntry, X              //   (for ReadAt's openAt)
            INY
            INX
            CPX #5
            if (Z) { break; }
        }
        SEC
    }

    // open for ReadAt: the last file it opened is kept (atPath, atType, atEntry), so the same
    // path again is not looked up; walk drops it (any call that changes the directory or the
    // current folder walks a path)
    openAt()
    {
        LDA type
        CMP atType
        if (Z)
        {
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                CMP atPath, Y
                if (NZ) { break; }
                CMP #0
                if (Z)                  // the same path
                {
                    LDX #4
                    loop
                    {
                        LDA atEntry, X
                        STA sectorL, X
                        DEX
                        if (MI) { break; }
                    }
                    SEC
                    return;
                }
                INY
            }
        }
        open();
        if (NC) { return; }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA atPath, Y
            if (Z) { break; }
            INY
            CPY #16
            if (Z) { SEC return; }      // too long to keep (atType is still none)
        }
        LDA type                        // (open put its entry in atEntry)
        STA atType
        SEC
    }

    // STR = path, A = DirWalkAction. Opens the file for NextStream.
    StartLoad()
    {
        STA type
        STZ mode
        open();
        if (NC) { return; }
        STZ half
        LDA # FileMode.Loading
        STA mode
        SEC
    }

    // Out: C set and up to 256 bytes in FileDataBuffer (count in TransferLength);
    // C clear at the end of the file (or on a disk error, with LastError set).
    // At the end TransferLength is left as it was.
    NextStream()
    {
        LDA mode
        CMP # FileMode.Loading
        if (NZ)
        {
            CLC
            return;
        }
        LDA length0
        ORA length1
        ORA length2
        if (Z)
        {
            STZ mode                    // end of file
            CLC
            return;
        }
        LDA half
        if (Z)                          // the first half: the whole sector, read once
        {
            readSector();
            if (NC)
            {
                STZ mode
                return;
            }
        }
        else                            // the second half, from StreamBuffer
        {
            LDX #0
            loop
            {
                LDA Buffers.StreamBuffer, X
                STA Buffers.FileDataBuffer, X
                LDA Buffers.StreamBuffer + 1, X
                STA Buffers.FileDataBuffer + 1, X
                LDA Buffers.StreamBuffer + 2, X
                STA Buffers.FileDataBuffer + 2, X
                LDA Buffers.StreamBuffer + 3, X
                STA Buffers.FileDataBuffer + 3, X
                INX
                INX
                INX
                INX
                if (Z) { break; }
            }
        }
        STZ TransferLengthL
        STZ TransferLengthH
        LDA length1
        ORA length2
        if (NZ)
        {
            INC TransferLengthH         // a full 256 bytes
            LDA length1
            if (Z) { DEC length2 }
            DEC length1
        }
        else
        {
            LDA length0
            STA TransferLengthL
            STZ length0
        }
        LDA half
        EOR #1
        STA half
        if (Z)                          // both halves read: on to the next sector
        {
            nextSector();
            if (NC) { STZ mode return; }
        }
        SEC
    }

    // sector = the next sector of its chain. Out: C clear on a disk error.
    nextSector()
    {
        LDA sectorL
        LDX sectorH
        tableEntry();
        if (NC) { return; }
        LDA [ptr]
        STA sectorL
        LDY #1
        LDA [ptr], Y
        STA sectorH
        SEC
    }

    // The sector at sectorL/H: its first half into FileDataBuffer, its second into
    // StreamBuffer. Out: C clear on a disk error or a chain that leads out of the data.
    readSector()
    {
        LDA sectorL
        LDX sectorH
        isData();
        if (NC)
        {
            badChain();
            return;
        }
        STA CompactFlash.lbaL
        STX CompactFlash.lbaH
        STZ CompactFlash.bufferL
        LDA #(Buffers.FileDataBuffer / 256)
        STA CompactFlash.bufferH
        CompactFlash.startRead();
        if (NC) { return; }
        CompactFlash.readPage();
        CompactFlash.readStreamPage();
        SEC
    }

    // STR = path, A = DirWalkAction, TOP = where in the file (24 bits), IDX = where to put the
    // bytes, ACC = the most bytes. Reads from the middle of a file: the sectors before are only
    // followed in the table. Out: C set and ACC = bytes read (fewer at the end of the file, 0
    // past it); C clear with FileNotFound or a disk error. TOP is changed. Closes a load in
    // progress.
    ReadAt()
    {
        STA type
        STZ mode
        openAt();
        if (NC) { return; }
        SEC                             // length = the bytes from TOP on (none past the end)
        LDA length0
        SBC ZP.TOP0
        STA length0
        LDA length1
        SBC ZP.TOP1
        STA length1
        LDA length2
        SBC ZP.TOP2
        if (NC)
        {
            STZ length0
            STZ length1
            LDA #0
        }
        if (Z)                          // ACC = the smaller of ACC and length
        {
            LDA ZP.ACCL
            CMP length0
            LDA ZP.ACCH
            SBC length1
            if (C)
            {
                LDA length0
                STA ZP.ACCL
                LDA length1
                STA ZP.ACCH
            }
        }
        loop                            // past the sectors before TOP: 512 bytes each
        {
            LDA ZP.TOP2
            if (Z)
            {
                LDA ZP.TOP1
                CMP #2
                if (NC) { break; }
            }
            nextSector();
            if (NC) { return; }
            SEC
            LDA ZP.TOP1
            SBC #2
            STA ZP.TOP1
            if (NC) { DEC ZP.TOP2 }
        }
        LDA ZP.IDXL                     // chain: where the next byte goes
        STA chainL
        LDA ZP.IDXH
        STA chainH
        LDA ZP.ACCL                     // length: the bytes still to copy
        STA length0
        LDA ZP.ACCH
        STA length1
        LDY ZP.TOP0                     // Y and TOP1 (the half): where in the sector
        loop
        {
            LDA length0
            ORA length1
            if (Z) { break; }
            PHY
            readSector();
            PLY
            if (NC) { return; }
            loop
            {
                LDA ZP.TOP1
                if (Z)
                {
                    LDA Buffers.FileDataBuffer, Y
                }
                else
                {
                    LDA Buffers.StreamBuffer, Y
                }
                STA [chainL]
                INC chainL
                if (Z) { INC chainH }
                LDA length0
                if (Z) { DEC length1 }
                DEC length0
                INY
                if (Z)
                {
                    INC ZP.TOP1
                    LDA ZP.TOP1
                    CMP #2
                    if (Z) { break; }   // the end of the sector
                }
                LDA length0
                ORA length1
                if (Z) { break; }
            }
            STZ ZP.TOP1
            nextSector();
            if (NC) { return; }
            LDY #0
        }
        SEC
    }

    // Load: sector = the next sector of its chain. The table is read a half sector at a time
    // into FileDataBuffer (free during a Load), so SectorBuffer keeps the directory sector the
    // program will look in next. A table sector already in SectorBuffer is used from there.
    // Out: C clear on a disk error.
    loadNext()
    {
        LDA mode
        CMP # FileMode.Saving
        if (Z) { nextSector(); return; }   // a save keeps FileDataBuffer: the table through SectorBuffer
        LDA sectorH                     // its table sector: sector / 256 + 1
        CLC
        ADC #1
        STA CompactFlash.lbaL
        LDA #0
        ADC #0
        STA CompactFlash.lbaH
        LDA bufferState
        DEC A
        CMP #2
        if (NC)                         // Clean or Dirty: SectorBuffer holds bufferTag
        {
            LDA CompactFlash.lbaL
            CMP bufferTagL
            if (Z)
            {
                LDA CompactFlash.lbaH
                CMP bufferTagH
                if (Z)
                {
                    nextSector();
                    return;
                }
            }
        }
        LDA sectorL
        AND #0x80                       // which half: entries 0-127 or 128-255
        STA ZP.TEMP
        LDA CompactFlash.lbaL
        CMP tableL
        if (Z)
        {
            LDA CompactFlash.lbaH
            CMP tableH
            if (Z)
            {
                LDA ZP.TEMP
                CMP tableHalf
                if (Z) { tableWord(); return; }
            }
        }
        LDA ZP.TEMP
        STA tableHalf
        STZ CompactFlash.bufferL
        LDA #(Buffers.FileDataBuffer / 256)
        STA CompactFlash.bufferH
        LDA ZP.TEMP
        ROL A
        ROL A
        AND #1                          // 0 or 1
        CompactFlash.ReadHalf();
        if (NC) { return; }
        LDA CompactFlash.lbaL
        STA tableL
        LDA CompactFlash.lbaH
        STA tableH
        tableWord();
    }

    // sector = its table entry in FileDataBuffer.
    tableWord()
    {
        LDA sectorL
        ASL A                           // (sector % 128) * 2
        TAY
        LDA Buffers.FileDataBuffer, Y
        STA sectorL
        LDA Buffers.FileDataBuffer + 1, Y
        STA sectorH
        SEC
    }

    // STR = path, IDX = where to load, ACC = the most bytes that may be loaded,
    // A = DirWalkAction. Loads the whole file straight from the card.
    // Out: C set and ACC = bytes loaded; C clear with FileNotFound, OutOfMemory (the file is
    // larger than ACC: nothing is loaded) or EEPROMError. Closes a load in progress, keeps a save.
    Load()
    {
        STA type
        LDA mode
        CMP # FileMode.Saving
        if (NZ) { STZ mode }            // a load in progress is closed
        // a save in progress stays open: its place and length are kept (sectorL ... length2; its
        // data waits in FileDataBuffer and StreamBuffer, which a load does not touch then)
        LDX #4
        loop
        {
            LDA sectorL, X
            PHA
            DEX
            if (MI) { break; }
        }
        load();
        LDX #0
        LDY #5                          // (LDX, INX, DEY, PLA, STA keep load's C)
        loop
        {
            PLA
            STA sectorL, X
            INX
            DEY
            if (Z) { break; }
        }
    }

    load()
    {
        STZ tableL                      // FileDataBuffer holds no table half yet
        STZ tableH
        open();
        if (NC) { return; }
        LDA length2
        if (Z)
        {
            LDA ZP.ACCL
            CMP length0
            LDA ZP.ACCH
            SBC length1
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
        LDA length0
        STA ZP.ACCL
        LDA length1
        STA ZP.ACCH
        LDA ZP.IDXL
        STA chainL                      // where the next sector goes
        LDA ZP.IDXH
        STA chainH
        loop
        {
            LDA length0
            ORA length1
            if (Z) { break; }
            LDA sectorL
            LDX sectorH
            isData();
            if (NC)
            {
                badChain();
                return;
            }
            STA CompactFlash.lbaL
            STX CompactFlash.lbaH
            LDA chainL
            STA CompactFlash.bufferL
            LDA chainH
            STA CompactFlash.bufferH
            CompactFlash.startRead();
            if (NC) { return; }
            LDA length1
            CMP #2
            if (C)                      // a whole sector
            {
                CompactFlash.fastPage();
                INC CompactFlash.bufferH
                CompactFlash.fastPage();
                INC chainH
                INC chainH
                DEC length1
                DEC length1
            }
            else                        // the last part
            {
                LDA length1
                if (NZ)
                {
                    CompactFlash.readPage();
                    INC CompactFlash.bufferH
                    LDA length0
                    CompactFlash.readLimited();
                }
                else
                {
                    LDA length0
                    CompactFlash.readLimited();
                    LDA #0
                    CompactFlash.readLimited();
                }
                break;
            }
            LDA length0
            ORA length1
            if (Z) { break; }
            loadNext();
            if (NC) { return; }
        }
        SEC
    }

    // STR = path, A = DirWalkAction. Out: C set and TOP = the file's length.
    // Load and save state are kept.
    Size()
    {
        STA type
        find();
        if (NC) { return; }
        LDY # lengthAt
        copyLength();
        SEC
    }

    // Y = lengthAt: the entry's 3-byte length at ptr into TOP.
    copyLength()
    {
        LDX #0
        loop
        {
            LDA [ptr], Y
            STA ZP.TOP0, X
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
        STZ ZP.TOP3
    }

    // STR = path. Starts saving it (replacing a file of that name at EndSave). A folder of
    // that name is not replaced (IsADirectory).
    StartSave()
    {
        STZ mode
        STZ walkAll
        walk();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        STZ saveOldL
        STZ saveOldH
        if (NZ)
        {
            isFolder();
            if (C)
            {
                LDA # ErrorID.IsADirectory
                SysCalls.Error();
                return;
            }
            LDY # firstAt
            LDA [ptr], Y
            STA saveOldL
            INY
            LDA [ptr], Y
            STA saveOldH
            LDA entry
            LDX entryH
        }
        else
        {
            LDA hasFree
            if (Z)
            {
                LDA # ErrorID.DirectoryFull
                SysCalls.Error();
                return;
            }
            LDA freeEntry
            LDX freeEntryH
        }
        STA saveEntryL
        STX saveEntryH
        // an entry at the directory's end moves the end (written with the header before the entry)
        CMP dirEndL
        TXA
        SBC dirEndH
        if (C)
        {
            CLC
            LDA saveEntryL
            ADC #1
            STA dirEndL
            LDA saveEntryH
            ADC #0
            STA dirEndH
        }
        LDX #15
        loop
        {
            LDA Buffers.NameBuffer, X
            STA SaveName, X
            DEX
            if (MI) { break; }
        }
        LDA folderL
        STA saveParentL
        LDA folderH
        STA saveParentH
        STZ firstL
        STZ firstH
        STZ length0
        STZ length1
        STZ length2
        STZ fill
        STZ half
        LDA # FileMode.Saving
        STA mode
        SEC
    }

    // A = byte to add to the file being saved. Out: C clear on failure.
    AppendByte()
    {
        LDX mode
        CPX # FileMode.Saving
        if (NZ)
        {
            CLC
            return;
        }
        LDX length2
        INX
        if (Z)
        {
            LDX length1
            INX
            if (Z)
            {
                LDX length0
                INX
                if (Z)
                {
                    LDA # ErrorID.EEPROMFull    // 16 MB - 1 is the most a file can hold
                    SysCalls.Error();
                    failSave();
                    return;
                }
            }
        }
        LDX fill
        STA Buffers.FileDataBuffer, X
        INC length0
        if (Z)
        {
            INC length1
            if (Z) { INC length2 }
        }
        INC fill
        if (Z)
        {
            flushHalf();
            if (NC) { failSave(); }
            return;
        }
        SEC
    }

    // FileDataBuffer is full: the first half of a sector waits in StreamBuffer, the second
    // is written with it.
    flushHalf()
    {
        LDA half
        if (Z)
        {
            newSector();
            if (NC) { return; }
            LDX #0
            loop
            {
                LDA Buffers.FileDataBuffer, X
                STA Buffers.StreamBuffer, X
                LDA Buffers.FileDataBuffer + 1, X
                STA Buffers.StreamBuffer + 1, X
                LDA Buffers.FileDataBuffer + 2, X
                STA Buffers.StreamBuffer + 2, X
                LDA Buffers.FileDataBuffer + 3, X
                STA Buffers.StreamBuffer + 3, X
                INX
                INX
                INX
                INX
                if (Z) { break; }
            }
            INC half
            SEC
            return;
        }
        writeData();
        STZ half
    }

    // Writes the save's sector: the first half from StreamBuffer, then FileDataBuffer.
    writeData()
    {
        LDA sectorL
        STA CompactFlash.lbaL
        LDA sectorH
        STA CompactFlash.lbaH
        STZ CompactFlash.bufferL
        LDA #(Buffers.StreamBuffer / 256)
        STA CompactFlash.bufferH
        LDA #(Buffers.FileDataBuffer / 256)
        STA CompactFlash.buffer2H
        CompactFlash.WriteSector();
    }

    // Allocates a sector and links it to the end of the save's chain (or records it as the
    // first). Out: sector = the new sector; C clear on failure.
    newSector()
    {
        allocSector();
        if (NC) { return; }
        LDA firstL
        ORA firstH
        if (Z)
        {
            LDA chainL
            STA firstL
            STA pendingL
            LDA chainH
            STA firstH
            STA pendingH
            writeHeader();              // the save in progress, with the free count from before it
            if (NC) { return; }
        }
        else
        {
            LDA sectorL
            LDX sectorH
            tableEntry();
            if (NC) { return; }
            LDA chainL
            STA [ptr]
            LDY #1
            LDA chainH
            STA [ptr], Y
            LDA # BufferState.Dirty
            STA bufferState
        }
        LDA chainL
        STA sectorL
        LDA chainH
        STA sectorH
        SEC
    }

    // Out: chain = a free sector, now marked as the last of a chain (in SectorBuffer, dirty);
    // C clear with EEPROMFull if there is none.
    allocSector()
    {
        LDA liveFreeL
        ORA liveFreeH
        if (Z)
        {
            full();
            return;
        }
        LDA hintL
        STA chainL
        LDA hintH
        STA chainH
        STZ wrapped
        loop
        {
            LDA chainL
            LDX chainH
            isData();
            if (NC)
            {
                LDA wrapped
                if (NZ)
                {
                    full();             // the table and the free count disagree
                    return;
                }
                INC wrapped
                LDA #(firstData % 256)
                STA chainL
                LDX #(firstData / 256)
                STX chainH
            }
            tableEntry();
            if (NC) { return; }
            LDA [ptr]
            LDY #1
            ORA [ptr], Y
            if (Z) { break; }
            INC chainL
            if (Z) { INC chainH }
        }
        LDA #0xFF
        STA [ptr]
        STA [ptr], Y                    // the last sector of its chain
        LDA # BufferState.Dirty
        STA bufferState
        LDA liveFreeL
        if (Z) { DEC liveFreeH }
        DEC liveFreeL
        CLC
        LDA chainL
        ADC #1
        STA hintL
        LDA chainH
        ADC #0
        STA hintH
        SEC
    }

    full()
    {
        LDA # ErrorID.EEPROMFull
        SysCalls.Error();
    }

    // A = flags: EntryFlag.Executable, EntryFlag.VM, or EntryFlag.Folder (a folder: StartSave,
    // no data, EndSave). Finishes the file started by StartSave.
    EndSave()
    {
        STA type
        LDA mode
        STZ mode
        CMP # FileMode.Saving
        if (NZ)
        {
            CLC                         // nothing saved (LastError tells why it failed)
            return;
        }
        // the last sector
        LDA half
        if (NZ)
        {
            writeData();
            if (NC) { return; }
        }
        else
        {
            LDA fill
            if (NZ)
            {
                newSector();
                if (NC) { return; }
                LDA sectorL
                STA CompactFlash.lbaL
                LDA sectorH
                STA CompactFlash.lbaH
                STZ CompactFlash.bufferL
                LDA #(Buffers.FileDataBuffer / 256)
                STA CompactFlash.bufferH
                STA CompactFlash.buffer2H
                CompactFlash.WriteSector();
                if (NC) { return; }
            }
        }
        // 1. with no data, the header with the directory's end, in case the entry moved it (the
        //    first sector of a file wrote the header with it already)
        LDA firstL
        ORA firstH
        if (Z)
        {
            writeHeader();
            if (NC) { return; }
        }
        // 2. the directory entry (writing it also writes the table, if it is waiting)
        LDA saveEntryL
        LDX saveEntryH
        loadEntry();
        if (NC) { return; }
        LDY #0
        loop
        {
            LDA SaveName, Y
            STA [ptr], Y
            INY
            CPY #16
            if (Z) { break; }
        }
        LDA type
        AND #(EntryFlag.Executable | EntryFlag.Folder | EntryFlag.VM)
        STA [ptr], Y                    // 16: flags
        INY
        LDX #0
        loop
        {
            LDA saveParentL, X          // saveParentL/H (17), then firstL/H (19)
            STA [ptr], Y
            INY
            INX
            CPX #4
            if (Z) { break; }
        }
        LDX #0
        loop
        {
            LDA length0, X              // length0-length2
            STA [ptr], Y
            INY
            INX
            CPX #3
            if (Z) { break; }
        }
        LDA #0
        loop
        {
            STA [ptr], Y                // 24-31: spare
            INY
            CPY # entrySize
            if (Z) { break; }
        }
        filterAdd();                    // its bits before the entry is on the card
        writeBuffer();
        if (NC) { return; }
        // 3. the header: no save in progress
        STZ pendingL
        STZ pendingH
        commit();
        if (NC) { return; }
        // 4. free the replaced file's chain, then the header with the new free count
        LDA saveOldL
        STA chainL
        LDA saveOldH
        STA chainH
        ORA chainL
        if (NZ)
        {
            freeAndCommit();
        }
    }

    // Writes the header with the current free count.
    commit()
    {
        LDA liveFreeL
        STA freeL
        LDA liveFreeH
        STA freeH
        writeHeader();
    }

    // Frees the chain at chain (counting it), then writes the header.
    freeAndCommit()
    {
        LDA #1
        STA counting
        freeChain();
        if (NC) { return; }
        evict();
        if (NC) { return; }
        commit();
    }

    // Marks the chain starting at chain free in the table (adding each sector to liveFree
    // if counting is not 0). Stops at the end marker or anything that is not a data sector.
    // Out: C clear on a disk error.
    freeChain()
    {
        loop
        {
            LDA chainL
            LDX chainH
            isData();
            if (NC) { break; }
            tableEntry();
            if (NC) { return; }
            LDA [ptr]
            STA chainL
            LDA #0
            STA [ptr]
            LDY #1
            LDA [ptr], Y
            STA chainH
            LDA #0
            STA [ptr], Y
            LDA # BufferState.Dirty
            STA bufferState
            LDA counting
            if (NZ)
            {
                INC liveFreeL
                if (Z) { INC liveFreeH }
            }
        }
        SEC
    }

    // STR = path. Deletes a file, or a folder that is empty and is not the current folder
    // (else DirectoryNotEmpty).
    Delete()
    {
        STZ mode
        STZ type
        find();
        if (NC) { return; }
        isFolder();
        if (C)
        {
            asFolder();
            CMP cwdH
            if (Z)
            {
                LDA folderL
                CMP cwdL
                if (Z) { notEmpty(); return; }
            }
            LDA entry
            PHA
            LDA entryH
            PHA
            firstEntry();
            nextInFolder();
            PLA
            STA entryH
            PLA
            STA entry
            if (C) { notEmpty(); return; }
            LDA ZP.LastError
            if (NZ) { CLC return; }
            loadFound();
            if (NC) { return; }
        }
        LDY # firstAt
        LDA [ptr], Y
        STA chainL
        INY
        LDA [ptr], Y
        STA chainH
        LDY #0
        LDA #0
        loop
        {
            STA [ptr], Y
            INY
            CPY # entrySize
            if (Z) { break; }
        }
        writeBuffer();                  // the file is gone ...
        if (NC) { return; }
        freeAndCommit();                // ... then its sectors are free
    }

    notEmpty()
    {
        LDA # ErrorID.DirectoryNotEmpty
        SysCalls.Error();
    }

    // STR = path of a folder. Makes it the current folder.
    DirChange()
    {
        LDA #1
        STA walkAll
        walk();
        if (NC) { return; }
        LDA folderL
        STA cwdL
        LDA folderH
        STA cwdH
        SEC
    }

    // IDX = buffer, A = its size (at least 2). Writes the current folder's path there ("/" for
    // the root, else "/bin/sub"). Out: C set; C clear with FilenameTooLong if it does not fit
    // (the buffer then holds "?"). Uses HexBuffer for the folders on the way up.
    DirName()
    {
        STA nameSize
        ready();
        if (NC) { return; }
        LDA cwdL
        STA folderL
        LDA cwdH
        STA folderH
        LDX #0
        loop
        {
            LDA folderL
            ORA folderH
            if (Z) { break; }
            CPX # Limits.HexBufferSize
            if (Z) { tooLong(); return; }
            LDA folderL
            STA Address.HexBuffer, X
            LDA folderH
            STA Address.HexBuffer + 1, X
            INX
            INX
            PHX
            parentOf();
            PLX
            if (NC) { return; }
        }
        // from the root down: "/name" for each
        STZ pathPos
        loop
        {
            CPX #0
            if (Z) { break; }
            DEX
            DEX
            PHX
            SEC
            LDA Address.HexBuffer, X
            SBC #1
            PHA
            LDA Address.HexBuffer + 1, X
            SBC #0
            TAX
            PLA
            loadEntry();
            if (NC) { PLX return; }
            LDA #'/'
            LDY #0
            loop
            {
                PHY
                putChar();
                PLY
                if (NC) { PLX tooLong(); return; }
                LDA [ptr], Y
                if (Z) { break; }
                INY
                CPY #17
                if (Z) { break; }
            }
            PLX
        }
        LDA pathPos
        if (Z)
        {
            LDA #'/'                    // the root
            putChar();
            if (NC) { tooLong(); return; }
        }
        LDA #0
        LDY pathPos
        STA [ZP.IDX], Y
        SEC
    }

    // A = a character for DirName's buffer. Out: C clear if it is full (one byte is kept
    // for the terminator).
    putChar()
    {
        LDY pathPos
        INY
        CPY nameSize
        if (C) { CLC return; }
        DEY
        STA [ZP.IDX], Y
        INC pathPos
        SEC
    }

    tooLong()
    {
        LDA #'?'
        STA [ZP.IDX]
        LDY #1
        LDA #0
        STA [ZP.IDX], Y
        LDA # ErrorID.FilenameTooLong
        SysCalls.Error();
    }

    // STR = path of a file, IDX = its new path. Renames it, or moves it to another folder.
    // A folder is not renamed or moved (IsADirectory), as in Ken's mv. Out: C set; else
    // FileNotFound, FileExists (the new path is taken) or EEPROMError. STR is changed.
    Rename()
    {
        STZ mode
        STZ type
        find();
        if (NC) { return; }
        isFolder();
        if (C)
        {
            LDA # ErrorID.IsADirectory
            SysCalls.Error();
            return;
        }
        LDA entry
        STA otherL
        LDA entryH
        STA otherH
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        walk();                         // walkAll is clear
        if (NC) { return; }
        seekEntry();
        if (NC) { return; }
        if (NZ)
        {
            LDA # ErrorID.FileExists
            SysCalls.Error();
            return;
        }
        LDA otherL
        LDX otherH
        loadEntry();
        if (NC) { return; }
        LDY #0
        loop
        {
            LDA Buffers.NameBuffer, Y
            STA [ptr], Y
            INY
            CPY #16
            if (Z) { break; }
        }
        LDA folderL                     // Y = 16: the parent is at 17
        INY
        STA [ptr], Y
        LDA folderH
        INY
        STA [ptr], Y
        filterAdd();
        writeBuffer();
    }

    // STR = path of a folder, ACC = an entry number to start at. Finds the next entry in that
    // folder. Out: C set, ACC = its number (pass ACC + 1 for the next), STR = its name
    // (NameBuffer), TOP = its length, A = its flags (EntryFlag); C clear when there are no more
    // (LastError not set), or on an error.
    Entry()
    {
        LDA #1
        STA walkAll
        walk();
        if (NC) { return; }
        LDA ZP.ACCL
        STA entry
        LDA ZP.ACCH
        STA entryH
        nextInFolder();
        if (NC) { return; }
        LDA entry
        STA ZP.ACCL
        LDA entryH
        STA ZP.ACCH
        LDY #0
        loop
        {
            LDA [ptr], Y
            STA Buffers.NameBuffer, Y
            INY
            CPY #16
            if (Z) { break; }
        }
        LDA #(Buffers.NameBuffer % 256)
        STA ZP.STRL
        LDA #(Buffers.NameBuffer / 256)
        STA ZP.STRH
        LDY # lengthAt
        copyLength();
        LDY # flagsAt
        LDA [ptr], Y
        SEC
    }

    // From entry (entry, entryH) on, finds the next used entry in folderL/folderH.
    // Out: C set, entry and ptr = it; C clear at the directory's end (or on a disk error).
    nextInFolder()
    {
        belowEnd();
        if (NC) { return; }
        loadFound();
        if (NC) { return; }
        loop
        {
            LDA [ptr]
            if (NZ)
            {
                inFolder();
                if (C) { return; }
            }
            nextEntry();
            nextPtr();
            belowEnd();
            if (NC) { return; }
            LDA entry
            AND #0x0F
            if (Z)                      // a new directory sector
            {
                loadFound();
                if (NC) { return; }
            }
        }
    }

    // Out: TOP = free bytes on the card, C set; C clear on error.
    FreeSpace()
    {
        STZ ZP.TOP0
        STZ ZP.TOP3
        ready();
        if (NC) { return; }
        LDA liveFreeL                   // sectors * 512
        ASL A
        STA ZP.TOP1
        LDA liveFreeH
        ROL A
        STA ZP.TOP2
        ROL ZP.TOP3
        SEC
    }

    // Erases every file: writes an empty table, directory and header over the volume, then
    // makes the folder /bin.
    Format()
    {
        STZ mode
        STZ cwdL
        STZ cwdH
        if (BBR1, ZP.FLAGS)             // no Flag.Disk: no card
        {
            LDA # CompactFlash.Why.NoFileSystem
            diskError();
            return;
        }
        LDA #0                          // an empty filter: /bin is added by EndSave
        filterFill();
        RMB3 ZP.FLAGS                   // Flag.Formatted
        STZ bufferState
        // the volume: the card's size, at most 65535 sectors
        setBuffer();
        CompactFlash.Identify();
        if (NC) { return; }
        LDA Buffers.SectorBuffer + 120   // IDENTIFY words 60-61: sectors on the card
        STA volumeL
        LDA Buffers.SectorBuffer + 121
        STA volumeH
        LDA Buffers.SectorBuffer + 122
        ORA Buffers.SectorBuffer + 123
        if (NZ)
        {
            LDA #0xFF
            STA volumeL
            STA volumeH
        }
        LDA volumeL                     // at least one data sector
        CMP #((firstData + 1) % 256)
        LDA volumeH
        SBC #((firstData + 1) / 256)
        if (NC)
        {
            LDA # CompactFlash.Why.TooSmall
            diskError();                // too small
            return;
        }
        // the allocation table: 0xFFFF for the sectors that are not data sectors
        STZ scan
        loop
        {
            STZ ptrL
            LDA #(Buffers.SectorBuffer / 256)
            STA ptrH
            LDX #0
            loop
            {
                TXA
                PHX
                LDX scan
                isData();
                PLX
                LDA #0
                if (NC) { LDA #0xFF }
                STA [ptr]
                INC ptrL
                STA [ptr]
                INC ptrL
                if (Z) { INC ptrH }
                INX
                if (Z) { break; }
            }
            CLC
            LDA scan
            ADC #1
            STA CompactFlash.lbaL
            LDA #0
            ADC #0
            STA CompactFlash.lbaH
            writeBufferTo();
            if (NC) { return; }
            INC scan
            if (Z) { break; }
        }
        // the directory
        clearBuffer();
        LDA #(dirSector % 256)
        STA scan
        loop
        {
            LDA scan
            STA CompactFlash.lbaL
            LDA #(dirSector / 256)
            STA CompactFlash.lbaH
            writeBufferTo();
            if (NC) { return; }
            INC scan
            LDA scan
            CMP #((dirSector + dirSectors) % 256)
            if (Z) { break; }
        }
        // the header
        SEC
        LDA volumeL
        SBC #(firstData % 256)
        STA freeL
        STA liveFreeL
        LDA volumeH
        SBC #(firstData / 256)
        STA freeH
        STA liveFreeH
        LDA #(firstData % 256)
        STA hintL
        LDA #(firstData / 256)
        STA hintH
        LDX #3                          // pendingL ... dirEndH (header bytes, in order)
        loop
        {
            STZ pendingL, X
            DEX
            if (MI) { break; }
        }
        writeHeader();
        if (NC) { return; }
        SMB3 ZP.FLAGS                   // Flag.Formatted
        // the folder /bin (STR is changed)
        LDA #(binFolder % 256)
        STA ZP.STRL
        LDA #(binFolder / 256)
        STA ZP.STRH
        StartSave();
        if (NC) { return; }
        LDA # EntryFlag.Folder
        EndSave();
    }

    // SectorBuffer = zeros, holding no sector
    clearBuffer()
    {
        STZ bufferState
        LDY #0
        TYA
        loop
        {
            STA Buffers.SectorBuffer, Y
            STA Buffers.SectorBuffer + 256, Y
            INY
            if (Z) { break; }
        }
    }

    // The directory filter (Docs/FileSystem.md): 2048 bits in Buffers.DirFilter, two for each
    // directory entry, chosen by a hash of its name and its folder. A name whose two bits are not
    // both set is not in that folder, and a lookup says so without reading the card. Every entry
    // written (EndSave, Rename) sets its bits first; a delete leaves them. Built from the
    // directory at reset, emptied by format.

    // findEntry for a name that may be there: one whose bits are not both set is not looked for.
    // Out: as findEntry, but when not found hasFree / freeEntry are not set.
    seekEntry()
    {
        LDA #(Buffers.NameBuffer % 256)
        STA ptrL
        LDA #(Buffers.NameBuffer / 256)
        STA ptrH
        hash();
        LDX #1
        loop
        {
            filterBit();
            AND [ptr], Y
            if (Z)                      // certainly not there: no card reads
            {
                SEC                     // A = 0, Z
                return;
            }
            DEX
            if (MI) { break; }
        }
        findEntry();
    }

    // Sets the bits of the entry at ptr (its name and folder); ptr is kept, folderL/folderH
    // become its folder.
    filterAdd()
    {
        LDY # parentAt
        LDA [ptr], Y
        STA folderL
        INY
        LDA [ptr], Y
        STA folderH
        hash();
        LDA ptrL
        PHA
        LDA ptrH
        PHA
        LDX #1
        loop
        {
            filterBit();
            ORA [ptr], Y
            STA [ptr], Y
            DEX
            if (MI) { break; }
        }
        PLA
        STA ptrH
        PLA
        STA ptrL
    }

    // X = 0: the hash's first bit (byte hashA, bit hashC bits 0-2), X = 1: its second
    // (byte hashB, bit hashC bits 4-6). Out: ptr = the filter, Y = its byte, A = its mask. X kept.
    filterBit()
    {
        LDA hashC
        CPX #0
        if (NZ)
        {
            LSR A
            LSR A
            LSR A
            LSR A
        }
        AND #7
        TAY
        LDA #(Buffers.DirFilter / 256)
        STA ptrH
        STZ ptrL
        LDA GPIO.bitMask, Y
        LDY hashA, X
    }

    // A = the byte every filter byte is set to (0: empty, 0xFF: every lookup reads the card).
    filterFill()
    {
        LDX #0
        loop
        {
            STA Buffers.DirFilter, X
            INX
            if (Z) { break; }
        }
    }

    // Sets the bits of every entry below the directory's end; all of them on a disk error.
    filterBuild()
    {
        LDA #0
        filterFill();
        firstEntry();
        loop
        {
            belowEnd();
            if (NC) { return; }
            LDA entry
            AND #0x0F
            if (Z)                      // a new directory sector
            {
                loadFound();
                if (NC)
                {
                    LDA #0xFF
                    filterFill();
                    return;
                }
            }
            LDA [ptr]
            if (NZ) { filterAdd(); }
            nextEntry();
            nextPtr();
        }
    }

    // The hash of the name at ptr (up to its first zero, at most 16 bytes) and folderL/folderH
    // into hashA, hashB, hashC: for each byte, a += it, b = rotate left (b xor a), c += b, a ^= c.
    hash()
    {
        STZ hashA
        STZ hashB
        STZ hashC
        LDY #0
        loop
        {
            LDA [ptr], Y
            if (Z) { break; }
            hashStep();
            INY
            CPY #16
            if (Z) { break; }
        }
        LDA folderL
        hashStep();
        LDA folderH
        hashStep();
    }

    // A = a byte of the hash. Y kept.
    hashStep()
    {
        CLC
        ADC hashA
        STA hashA
        EOR hashB
        ASL A
        ADC #0
        STA hashB
        CLC
        ADC hashC
        STA hashC
        EOR hashA
        STA hashA
    }
}

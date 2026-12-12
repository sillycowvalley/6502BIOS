unit File
{
    // The file system (Docs/FileSystem.md): files in chains of sectors, an allocation table
    // and a directory. The v1 board keeps it on its 24AA512 EEPROM (256-byte sectors), the
    // v2 board (CFDISK) on a CompactFlash card (512-byte sectors). The calls, their registers
    // and FileDataBuffer (256-byte pieces) are the same on both.

    const byte SectorSource    = ZP.FS0;    // AppendStream source (API)
    const byte SectorSourceL   = ZP.FS0;
    const byte SectorSourceH   = ZP.FS1;
    const byte TransferLength  = ZP.FS2;    // byte count in / out (API)
    const byte TransferLengthL = ZP.FS2;
    const byte TransferLengthH = ZP.FS3;

    const byte nameLength      = 13;

    enum FileMode
    {
        Idle    = 0,
        Loading = 1,
        Saving  = 2,
        Failed  = 3,
    }

    enum DirWalkAction
    {
        FindFile       = 2,
        FindExecutable = 3,
    }

    // A = character. Out: C set for 'A'-'Z', '0'-'9' or '.'. A is kept.
    IsNameChar()
    {
        CMP #'.'
        if (Z) { SEC return; }
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC return; }
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (NC) { SEC return; }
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

    // STR = filename: upper case copy, zero padded, into Buffers.NameBuffer.
    // Out: C set if valid, else FilenameExpected / FilenameTooLong / IllegalFilename.
    checkName()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            CPY # nameLength
            if (C)
            {
                LDA # ErrorID.FilenameTooLong
                SysCalls.Error();
                return;
            }
            ToUpper();
            IsNameChar();
            if (NC)
            {
                LDA # ErrorID.IllegalFilename
                SysCalls.Error();
                return;
            }
            STA Buffers.NameBuffer, Y
            INY
        }
        CPY #0
        if (Z)
        {
            LDA # ErrorID.FilenameExpected
            SysCalls.Error();
            return;
        }
        loop
        {
            STA Buffers.NameBuffer, Y   // A = 0
            INY
            CPY #16
            if (Z) { break; }
        }
        SEC
    }

    // A/Y = 4-character extension (".COM"). Out: C set if the name in NameBuffer ends with it.
    EndsWith()
    {
        STA ZP.M0
        STY ZP.M1
        LDX #0
        loop
        {
            LDA Buffers.NameBuffer, X
            if (Z) { break; }
            INX
        }
        CPX #5
        if (NC) { return; }             // too short for a name and an extension
        DEX
        DEX
        DEX
        DEX
        LDY #0
        loop
        {
            LDA Buffers.NameBuffer, X
            CMP [ZP.M0], Y
            if (NZ)
            {
                CLC
                return;
            }
            INX
            INY
            CPY #4
            if (Z) { break; }
        }
        SEC
    }

    // STR = filename, A = DirWalkAction. Out: C set if the file exists.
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
            LDA [ZP.M2]
            AppendByte();
            if (NC) { return; }
            INC ZP.M2
            if (Z) { INC ZP.M3 }
            LDA ZP.M0
            if (Z) { DEC ZP.M1 }
            DEC ZP.M0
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

#ifdef HOPPER_V3
    // ---- v3 board: the HF3 file system in the flash (Docs/FileSystem.md) ----
    //
    // The file system's code is in the BIOS's bank (Disk.asm, RAM page 9, copied from the
    // flash at boot). These doors take what must be read with the caller's window (the name
    // at STR, the bytes of AppendStream), then switch the window to the bank and call it.

    friend Disk;
    friend Xmodem;

    const byte mode        = ZP.FS4;    // FileMode
    const byte cluster     = ZP.FS5;    // load: the cluster being read; save: the cluster being filled
    const byte chunk       = ZP.FS6;    // the 256-byte piece of the cluster (0-15; save: 16 = none)
    const byte length0     = ZP.FS7;    // load: bytes left; save: bytes written
    const byte length1     = ZP.FS8;
    const byte length2     = ZP.FS9;
    const byte fill        = ZP.FS10;   // save: bytes in FileDataBuffer
    const byte entry       = ZP.FS12;   // the directory entry found
    const byte freeEntry   = 0x0B;      // the first free directory entry ...
    const byte hasFree     = 0x0C;      // ... if this is not 0
    const byte ptr         = ZP.M15;    // a directory entry
    const byte ptrL        = ZP.M15;
    const byte ptrH        = ZP.M16;
    const byte scan        = ZP.FLENGTHL;
    const byte type        = ZP.FLENGTHH; // DirWalkAction / file type argument

    const uint SaveName    = 0x0600;    // name of the file being saved (16 bytes)
    const uint saveEntry   = 0x0610;    // its directory entry
    const uint saveOld     = 0x0611;    // first cluster of the file it replaces (0: none)
    const uint first       = 0x0612;    // first cluster of the new file (0: none yet)
    const uint pending     = 0x0613;    // the same while it is in no directory entry (0: none)
    const uint hint        = 0x0614;    // the cluster allocated last
    const uint freeCount   = 0x0615;    // free clusters
    const uint bankA       = 0x0617;    // A across the bank switch
    const uint callerBank  = 0x0618;    // the window the caller had (FileLoad's destination)

    const byte biosBank    = 9;         // RAM page 9: the banked part of the BIOS

    // entries of Disk.Entries (two bytes each)
    const byte doInitialize = 0;
    const byte doLookUp     = 2;
    const byte doDelete     = 4;
    const byte doDir        = 6;
    const byte doStartSave  = 8;
    const byte doFlush      = 10;
    const byte doEndSave    = 12;
    const byte doStartLoad  = 14;
    const byte doNextStream = 16;
    const byte doFormat     = 18;
    const byte doLoad       = 20;
    const byte doSize       = 22;
    const byte doFreeSpace  = 24;
    const byte doReceive    = 26;
    const byte doSend       = 28;

    // X = entry. Calls the bank with A, and returns its A and flags with the window as it was.
    bank()
    {
        STA bankA
        LDA callerBank
        PHA
        LDA ZP.BANK
        PHA
        STA callerBank
        LDA # biosBank
        STA ZP.BANK
        LDA bankA
        enter();
        STA bankA
        PHP
        PLX
        PLA
        STA ZP.BANK
        PLA
        STA callerBank
        PHX
        LDA bankA
        PLP
    }

    enter()
    {
        JMP [Disk.Entries, X]
    }

    // At reset: copies the banked part of the BIOS (the flash's 0x0C000-0x0DFFF) into RAM
    // page 9, then reads the file system's metadata.
    Initialize()
    {
        STZ ZP.TOP0
        STZ ZP.TOP2
        LDA #0xC0
        copyBank();
        LDA #0xD0
        copyBank();
        LDX # doInitialize
        bank();
    }

    // A = 0xC0 or 0xD0: 4K of the flash's 0x0C000-0x0DFFF to the same place in RAM page 9
    copyBank()
    {
        STA ZP.TOP1
        STA ZP.IDXH
        STZ ZP.IDXL
        STZ ZP.ACCL
        LDA #0x10
        STA ZP.ACCH
        LDA # biosBank
        STA Flash.toBank
        Flash.read();
    }

    // STR = filename (for Exists, type set). Out: C clear on error; else A = 1 / NZ if found,
    // A = 0 / Z if not.
    lookUp()
    {
        checkName();
        if (NC) { return; }
        LDX # doLookUp
        bank();
    }

    // STR = filename
    Delete()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doDelete
        bank();
    }

    // Prints the directory: name, size, '*' for executables, then the free space.
    Dir()
    {
        LDX # doDir
        bank();
    }

    // STR = filename. Starts saving it (replacing a file of that name at EndSave).
    StartSave()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doStartSave
        bank();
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
            LDX # doFlush               // 256 bytes: to the flash
            bank();
            if (NC) { failSave(); }
            return;
        }
        SEC
    }

    // A = 0x80 executable / 0x00 data. Finishes the file started by StartSave.
    EndSave()
    {
        STA type
        LDX # doEndSave
        bank();
    }

    // STR = filename, A = DirWalkAction. Opens the file for NextStream.
    StartLoad()
    {
        STA type
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doStartLoad
        bank();
    }

    // Out: C set and up to 256 bytes in FileDataBuffer (count in TransferLength);
    // C clear at the end of the file (or on an error, with LastError set).
    NextStream()
    {
        LDX # doNextStream
        bank();
    }

    // Erases every file.
    Format()
    {
        STZ mode
        LDX # doFormat
        bank();
    }

    // STR = filename, IDX = where to load, ACC = the most bytes that may be loaded,
    // A = DirWalkAction. Loads the whole file. Out: C set and ACC = bytes loaded.
    Load()
    {
        STA type
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doLoad
        bank();
    }

    // STR = filename, A = DirWalkAction. Out: C set and TOP = the file's length.
    Size()
    {
        STA type
        checkName();
        if (NC) { return; }
        LDX # doSize
        bank();
    }

    // Out: TOP = free bytes, C set; C clear on error.
    FreeSpace()
    {
        LDX # doFreeSpace
        bank();
    }

    // RX name: receives a file by XMODEM and saves it.
    Receive()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doReceive
        bank();
    }

    // TX name: sends a file by XMODEM.
    Send()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        LDX # doSend
        bank();
    }
#else
#ifdef CFDISK
    // ---- v2 board: CompactFlash ----
    //
    // The volume is up to 65535 sectors of 512 bytes (32 MB):
    //   sector 0        header: 'H' 'F' '2', then (2 bytes each, LSB first) the volume size in
    //                   sectors, free sectors, where to look for a free sector, and the first
    //                   sector of a save in progress (0: none)
    //   sectors 1-256   allocation table: 2 bytes per sector, 0 = free, 0xFFFF = last sector
    //                   of its file, otherwise the next sector (the entries of sectors 0-272
    //                   and of sectors past the volume hold 0xFFFF)
    //   sectors 257-272 directory: 16 entries of 32 bytes per sector (name[16] zero padded,
    //                   flags (bit 7 executable), first sector (2), length (3), 10 spare).
    //                   name[0] = 0: entry unused
    //   sectors 273-    file data
    //
    // Table, directory and header sectors pass through SectorBuffer (0x0800-0x09FF), a
    // write-back cache of one sector. Data moves 256 bytes at a time through FileDataBuffer,
    // so a save fills it twice per sector; the first half waits in SectorBuffer (and goes to
    // the card if something else needs the buffer meanwhile).
    // A save links its chain into the table as it goes and records its first sector in the
    // header; EndSave writes the directory entry, then the header without it. A save that is
    // abandoned, fails, or is cut off by a power failure is freed by the next file call.

    const byte mode        = ZP.FS4;    // FileMode
    const byte sectorL     = ZP.FS5;    // load: the sector being read; save: the sector being filled
    const byte sectorH     = ZP.FS6;
    const byte length0     = ZP.FS7;    // load: bytes left; save: bytes written (FS5-FS9 in this order)
    const byte length1     = ZP.FS8;
    const byte length2     = ZP.FS9;
    const byte fill        = ZP.FS10;   // save: bytes in FileDataBuffer
    const byte half        = ZP.FS11;   // which half of the sector FileDataBuffer is (0 or 1)
    const byte entry       = ZP.FS12;   // the directory entry found
    const byte freeEntry   = 0x0B;      // the first free directory entry ...
    const byte hasFree     = 0x0C;      // ... if this is not 0
    const byte ptr         = ZP.M15;    // a directory or table entry in SectorBuffer
    const byte ptrL        = ZP.M15;
    const byte ptrH        = ZP.M16;
    const byte scan        = ZP.FLENGTHL;
    const byte type        = ZP.FLENGTHH; // DirWalkAction / file type argument

    // State kept apart from the calls that may run during a save (FileExists, FileDir, ...)
    const uint SaveName    = 0x0600;    // name of the file being saved (16 bytes)
    const uint saveEntry   = 0x0610;    // its directory entry
    const uint saveOldL    = 0x0611;    // first sector of the file it replaces (0: none)
    const uint saveOldH    = 0x0612;
    const uint firstL      = 0x0613;    // first sector of the new file (0: none yet)
    const uint firstH      = 0x0614;
    const uint bufferState = 0x0615;    // what SectorBuffer holds (BufferState)
    const uint bufferTagL  = 0x0616;    // the sector it holds
    const uint bufferTagH  = 0x0617;
    const uint header      = 0x0618;    // header bytes 3-10, as on the card:
    const uint volumeL     = 0x0618;    //   sectors in the volume
    const uint volumeH     = 0x0619;
    const uint freeL       = 0x061A;    //   free sectors, not counting a save in progress
    const uint freeH       = 0x061B;
    const uint hintL       = 0x061C;    //   where to look for a free sector
    const uint hintH       = 0x061D;
    const uint pendingL    = 0x061E;    //   first sector of the save in progress
    const uint pendingH    = 0x061F;
    const uint liveFreeL   = 0x0620;    // free sectors now
    const uint liveFreeH   = 0x0621;
    const uint chainL      = 0x0622;    // a sector being allocated or freed
    const uint chainH      = 0x0623;
    const uint counting    = 0x0624;    // freeChain: not 0 to add the freed sectors to liveFree
    const uint wrapped     = 0x0625;    // allocSector: the search has wrapped round

    const uint firstData   = 273;
    const uint dirSector   = 257;       // the first directory sector (0x0101)
    const byte entrySize   = 32;

    enum BufferState
    {
        Empty = 0,
        Clean = 1,      // a sector as it is on the card
        Dirty = 2,      // a sector changed in RAM, not yet written
        Half  = 3,      // the first half of the save's sector
    }

    const string signature = "HF2";

    // At reset: finds the card and reads the header.
    Initialize()
    {
        STZ mode
        STZ bufferState
        CompactFlash.Initialize();
        if (C)
        {
            SMB1 ZP.FLAGS               // Flag.EEPROM
            loadHeader();
        }
        STZ ZP.LastError
    }

    // Out: C set if the card is present and formatted, else EEPROMError. Unless a save is in
    // progress, first frees the chain of a save that was abandoned, failed or cut off.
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
        STZ counting
        freeChain();
        if (NC) { return; }
        STZ pendingL
        STZ pendingH
        writeHeader();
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
                diskError();
                return;
            }
            DEX
            if (MI) { break; }
        }
        LDX #7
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

    // Writes the RAM copy of the header to sector 0.
    writeHeader()
    {
        setLba0();
        bufferSector();
        if (NC) { return; }
        LDX #7
        loop
        {
            LDA header, X
            STA Buffers.SectorBuffer + 3, X
            DEX
            if (MI) { break; }
        }
        writeBuffer();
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

    // Writes SectorBuffer to the card if it must be kept: a dirty sector to its own place,
    // the first half of the save's sector to that sector (the second half follows later).
    // lbaL/lbaH are kept. Out: C clear on a disk error.
    evict()
    {
        LDA bufferState
        CMP # BufferState.Dirty
        if (NC) { SEC return; }         // empty or clean
        if (NZ)                         // Half
        {
            LDA mode
            CMP # FileMode.Saving
            if (NZ)
            {
                STZ bufferState         // the save was abandoned: drop its data
                SEC
                return;
            }
        }
        LDA CompactFlash.lbaL
        PHA
        LDA CompactFlash.lbaH
        PHA
        LDA bufferState
        CMP # BufferState.Half
        if (Z)
        {
            LDA sectorL
            LDX sectorH
        }
        else
        {
            LDA bufferTagL
            LDX bufferTagH
        }
        STA CompactFlash.lbaL
        STX CompactFlash.lbaH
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

    // A = entry number (0-255). Out: its directory sector in SectorBuffer, ptr = the entry.
    loadEntry()
    {
        PHA
        LSR A
        LSR A
        LSR A
        LSR A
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

    // Looks for NameBuffer in the directory.
    // Out: C clear on a disk error. Else A = 1 (and NZ) if found: entry and ptr give the entry;
    // or A = 0 (and Z) if not: hasFree / freeEntry give the first free entry.
    findEntry()
    {
        STZ hasFree
        STZ entry
        loop
        {
            LDA entry
            loadEntry();
            if (NC) { return; }
            LDA [ptr]
            if (Z)
            {
                LDA hasFree
                if (Z)
                {
                    INC hasFree
                    LDA entry
                    STA freeEntry
                }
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
            INC entry
            if (Z) { break; }
        }
        LDA #0
        SEC
    }

    // Out: C set if the entry at ptr is named NameBuffer.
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
            if (Z) { return; }          // C is set
        }
    }

    // checkName, ready, findEntry, and the executable test when type = FindExecutable.
    // Out: C clear on error; else A = 1 / NZ if found, A = 0 / Z if not.
    lookUp()
    {
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        if (Z) { return; }
        LDA type
        CMP # DirWalkAction.FindExecutable
        if (Z)
        {
            LDY #16
            LDA [ptr], Y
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

    // lookUp; FileNotFound if the file is not there. Out: C set, sector and length from its entry.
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
        LDX #0
        loop
        {
            LDA [ptr], Y
            STA sectorL, X              // sectorL, sectorH, length0, length1, length2
            INY
            INX
            CPX #5
            if (Z) { break; }
        }
        SEC
    }

    // STR = filename, A = DirWalkAction. Opens the file for NextStream.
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
        LDA sectorL
        LDX sectorH
        isData();
        if (NC)
        {
            STZ mode                    // the chain ends early: corrupt
            diskError();
            return;
        }
        STA CompactFlash.lbaL
        STX CompactFlash.lbaH
        STZ CompactFlash.bufferL
        LDA #(Buffers.FileDataBuffer / 256)
        STA CompactFlash.bufferH
        LDA half
        CompactFlash.ReadHalf();
        if (NC)
        {
            STZ mode
            return;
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

    // STR = filename, IDX = where to load, ACC = the most bytes that may be loaded,
    // A = DirWalkAction. Loads the whole file straight from the card.
    // Out: C set and ACC = bytes loaded; C clear with FileNotFound, OutOfMemory (the file is
    // larger than ACC: nothing is loaded) or EEPROMError. Closes a load in progress.
    Load()
    {
        STA type
        STZ mode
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
                diskError();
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
                CompactFlash.readPage();
                INC CompactFlash.bufferH
                CompactFlash.readPage();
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
            nextSector();
            if (NC) { return; }
        }
        SEC
    }

    // STR = filename, A = DirWalkAction. Out: C set and TOP = the file's length.
    // Load and save state are kept.
    Size()
    {
        STA type
        lookUp();
        if (NC) { return; }
        if (Z)
        {
            notFound();
            return;
        }
        LDY #19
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
        SEC
    }

    // STR = filename. Starts saving it (replacing a file of that name at EndSave).
    StartSave()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        STZ saveOldL
        STZ saveOldH
        if (NZ)
        {
            LDY #17
            LDA [ptr], Y
            STA saveOldL
            INY
            LDA [ptr], Y
            STA saveOldH
            LDA entry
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
        }
        STA saveEntry
        LDX #15
        loop
        {
            LDA Buffers.NameBuffer, X
            STA SaveName, X
            DEX
            if (MI) { break; }
        }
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

    // FileDataBuffer is full: the first half of a sector waits in SectorBuffer, the second
    // is written with it.
    flushHalf()
    {
        LDA half
        if (Z)
        {
            newSector();
            if (NC) { return; }
            evict();
            if (NC) { return; }
            LDY #0
            loop
            {
                LDA Buffers.FileDataBuffer, Y
                STA Buffers.SectorBuffer, Y
                INY
                if (Z) { break; }
            }
            LDA # BufferState.Half
            STA bufferState
            INC half
            SEC
            return;
        }
        writeData();
        STZ half
    }

    // Writes the save's sector: the first half (in SectorBuffer, or read back from the card),
    // then FileDataBuffer.
    writeData()
    {
        LDA sectorL
        STA CompactFlash.lbaL
        LDA sectorH
        STA CompactFlash.lbaH
        LDA bufferState
        CMP # BufferState.Half
        if (NZ)
        {
            bufferSector();             // it went to the card meanwhile
            if (NC) { return; }
        }
        STZ bufferState                 // SectorBuffer is no longer a copy of any sector
        setBuffer();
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

    // A = 0x80 executable / 0x00 data. Finishes the file started by StartSave.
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
        // 1. the directory entry (writing it also writes the table, if it is waiting)
        LDA saveEntry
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
        AND #0x80
        STA [ptr], Y                    // 16: flags
        INY
        LDX #0
        loop
        {
            LDA firstL, X               // firstL, firstH
            STA [ptr], Y
            INY
            INX
            CPX #2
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
            STA [ptr], Y                // 22-31: spare
            INY
            CPY # entrySize
            if (Z) { break; }
        }
        writeBuffer();
        if (NC) { return; }
        // 2. the header: no save in progress
        STZ pendingL
        STZ pendingH
        commit();
        if (NC) { return; }
        // 3. free the replaced file's chain, then the header with the new free count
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

    // STR = filename
    Delete()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        if (Z)
        {
            LDA # ErrorID.FileNotFound
            SysCalls.Error();
            return;
        }
        LDY #17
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

    // Prints the directory: name, size, '*' for executables, then the free space.
    Dir()
    {
        ready();
        if (NC) { return; }
        STZ scan
        loop
        {
            LDA scan
            loadEntry();
            if (NC) { return; }
            LDA [ptr]
            if (NZ)
            {
                printEntry();
            }
            INC scan
            if (Z) { break; }
        }
        FreeSpace();
        if (NC) { return; }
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
            LDA [ptr], Y
            if (Z) { break; }
            Serial.WriteChar();
            INY
            CPY #16
            if (Z) { break; }
        }
        STY ZP.TEMP
        SEC
        LDA #(nameLength + 1)
        SBC ZP.TEMP
        TAY
        Print.Spaces();
        LDY #19
        LDA [ptr], Y
        STA ZP.TOP0
        INY
        LDA [ptr], Y
        STA ZP.TOP1
        INY
        LDA [ptr], Y
        STA ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDY #16
        LDA [ptr], Y
        if (MI)
        {
            Print.Space();
            LDA #'*'
            Serial.WriteChar();
        }
        Print.NewLine();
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

    // Erases every file: writes an empty table, directory and header over the volume.
    Format()
    {
        STZ mode
        if (BBR1, ZP.FLAGS)             // no Flag.EEPROM: no card
        {
            diskError();
            return;
        }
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
            CMP #((dirSector + 16) % 256)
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
        STZ pendingL
        STZ pendingH
        LDX #2
        loop
        {
            LDA signature, X
            STA Buffers.SectorBuffer, X
            DEX
            if (MI) { break; }
        }
        setLba0();
        tag();                          // SectorBuffer is sector 0: the zeros and the signature
        writeHeader();
        if (NC) { return; }
        SMB3 ZP.FLAGS                   // Flag.Formatted
        SEC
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
#else
    // EEPROM file system (Docs/FileSystem.md).
    //
    // The 64 KB EEPROM is 256 sectors of 256 bytes:
    //   sector 0      allocation table (FAT): one byte per sector, 0 = free, 1 = last
    //                 sector of its file, otherwise the next sector of the file.
    //                 Bytes 0-2 hold the signature 'H' 'F' '1' (sectors 0-2 are never free).
    //   sectors 1-2   directory: 16 entries of 16 bytes each per sector
    //                 (name[13] zero padded, first sector, length low, length high;
    //                  bit 7 of length high = executable). name[0] = 0: entry unused.
    //   sectors 3-255 file data.
    //
    // A save writes its data sectors first and only then the FAT and the directory entry,
    // and it frees the chain of a file it replaces last, so running out of space (or a
    // failure part way) leaves the EEPROM as it was.


    const byte mode            = ZP.FS4;    // FileMode
    const byte sector          = ZP.FS5;    // load: next sector; save: last sector written
    const byte first           = ZP.FS6;    // save: first sector of the new file
    const byte lengthL         = ZP.FS7;    // load: bytes left; save: bytes written
    const byte lengthH         = ZP.FS8;
    const byte fill            = ZP.FS9;    // save: bytes in FileDataBuffer
    const byte entrySector     = ZP.FS10;   // directory entry found (or first free one)
    const byte entryOffset     = ZP.FS11;
    const byte oldStart        = ZP.FS12;   // save: first sector of the file being replaced
    const byte scanSector      = ZP.FLENGTHL;
    const byte type            = ZP.FLENGTHH; // DirWalkAction / file type argument

    // State of the save in progress, kept apart so that other calls made during the save
    // (FileExists, FileDir, ...) cannot disturb it
    const uint SaveName        = 0x0600;    // name of the file being saved (16 bytes)
    const uint saveEntrySector = 0x0610;    // its directory entry
    const uint saveEntryOffset = 0x0611;
    const uint saveOldStart    = 0x0612;    // first sector of the file it replaces

    const byte entrySize       = 16;
    const byte firstDataSector = 3;
    const byte endOfChain      = 1;

    const string signature = "HF1";

    // At reset: finds the EEPROM and checks its signature.
    Initialize()
    {
        STZ mode
        EEPROM.Probe();
        if (C)
        {
            SMB1 ZP.FLAGS               // Flag.EEPROM
            loadFAT();
        }
        STZ ZP.LastError
    }

    // Out: C set if the EEPROM is present and formatted, else EEPROMError.
    ready()
    {
        LDA ZP.FLAGS
        AND #(Flag.EEPROM | Flag.Formatted)
        CMP #(Flag.EEPROM | Flag.Formatted)
        if (Z) { return; }              // C is set
        eepromError();
    }

    eepromError()
    {
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    // A = high byte of a 256-byte buffer for EEPROM.ReadSector / WriteSector
    setBuffer()
    {
        STZ EEPROM.bufferL
        STA EEPROM.bufferH
    }

    // Reads the FAT and checks the signature (sets or clears Flag.Formatted).
    // While a save is in progress the copy in RAM holds its new sectors: keep it.
    loadFAT()
    {
        LDA mode
        CMP # FileMode.Saving
        if (Z) { return; }              // C is set
        LDA #(Buffers.FATBuffer / 256)
        setBuffer();
        LDA #0
        EEPROM.ReadSector();
        if (NC) { return; }
        LDX #2
        loop
        {
            LDA Buffers.FATBuffer, X
            CMP signature, X
            if (NZ)
            {
                RMB3 ZP.FLAGS           // Flag.Formatted
                eepromError();
                return;
            }
            DEX
            if (MI) { break; }
        }
        SMB3 ZP.FLAGS                   // Flag.Formatted
        SEC
    }

    writeFAT()
    {
        LDA #(Buffers.FATBuffer / 256)
        setBuffer();
        LDA #0
        EEPROM.WriteSector();
    }

    // A = directory sector (1 or 2), read into DirBuffer
    loadDir()
    {
        PHA
        LDA #(Buffers.DirBuffer / 256)
        setBuffer();
        PLA
        EEPROM.ReadSector();
    }

    // A = directory sector, written from DirBuffer
    writeDir()
    {
        PHA
        LDA #(Buffers.DirBuffer / 256)
        setBuffer();
        PLA
        EEPROM.WriteSector();
    }

    // Looks for NameBuffer in the directory.
    // Out: C clear on an EEPROM error. Else A = 1 (and NZ) if found: entrySector/entryOffset
    // give the entry and DirBuffer holds its sector; or A = 0 (and Z) if not found:
    // entrySector/entryOffset give the first free entry (entrySector = 0 if none).
    findEntry()
    {
        STZ entrySector
        LDA #1
        STA scanSector
        loop
        {
            LDA scanSector
            loadDir();
            if (NC) { return; }
            LDX #0
            loop
            {
                LDA Buffers.DirBuffer, X
                if (Z)
                {
                    LDA entrySector
                    if (Z)
                    {
                        LDA scanSector
                        STA entrySector
                        STX entryOffset
                    }
                }
                else
                {
                    matchEntry();
                    if (C)
                    {
                        LDA scanSector
                        STA entrySector
                        STX entryOffset
                        LDA #1
                        SEC
                        return;
                    }
                }
                TXA
                CLC
                ADC # entrySize
                TAX
                if (Z) { break; }
            }
            INC scanSector
            LDA scanSector
            CMP #3
            if (Z) { break; }
        }
        LDA #0
        SEC
    }

    // X = entry offset in DirBuffer. Out: C set if its name is NameBuffer. X is kept.
    matchEntry()
    {
        PHX
        LDY #0
        loop
        {
            LDA Buffers.DirBuffer, X
            CMP Buffers.NameBuffer, Y
            if (NZ)
            {
                CLC
                break;
            }
            INX
            INY
            CPY # nameLength
            if (Z)
            {
                SEC
                break;
            }
        }
        PLX
    }

    // checkName, ready, findEntry, and the executable test when type = FindExecutable.
    // Out: C clear on error; else A = 1 / NZ if found, A = 0 / Z if not.
    lookUp()
    {
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        if (Z) { return; }
        LDA type
        CMP # DirWalkAction.FindExecutable
        if (Z)
        {
            LDX entryOffset
            LDA Buffers.DirBuffer + 15, X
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

    // STR = filename, A = DirWalkAction. Opens the file for NextStream.
    StartLoad()
    {
        STA type
        STZ mode
        lookUp();
        if (NC) { return; }
        if (Z)
        {
            LDA # ErrorID.FileNotFound
            SysCalls.Error();
            return;
        }
        loadFAT();
        if (NC) { return; }
        LDX entryOffset
        LDA Buffers.DirBuffer + 13, X
        STA sector
        LDA Buffers.DirBuffer + 14, X
        STA lengthL
        LDA Buffers.DirBuffer + 15, X
        AND #0x7F
        STA lengthH
        LDA # FileMode.Loading
        STA mode
        SEC
    }

    // Out: C set and up to 256 bytes in FileDataBuffer (count in TransferLength);
    // C clear at the end of the file (or on an EEPROM error, with LastError set).
    // At the end TransferLength is left as it was: readers that compare their position
    // in FileDataBuffer with TransferLength keep asking and keep getting C clear.
    NextStream()
    {
        LDA mode
        CMP # FileMode.Loading
        if (NZ)
        {
            CLC
            return;
        }
        LDA lengthL
        ORA lengthH
        if (Z)
        {
            STZ mode                    // end of file
            CLC
            return;
        }
        LDA sector
        CMP # firstDataSector
        if (NC)
        {
            STZ mode                    // chain ends early: corrupt
            eepromError();
            return;
        }
        LDA #(Buffers.FileDataBuffer / 256)
        setBuffer();
        LDA sector
        EEPROM.ReadSector();
        if (NC)
        {
            STZ mode
            return;
        }
        STZ TransferLengthL
        STZ TransferLengthH
        LDA lengthH
        if (NZ)
        {
            INC TransferLengthH         // a full sector
            DEC lengthH
        }
        else
        {
            LDA lengthL
            STA TransferLengthL
            STZ lengthL
        }
        LDX sector
        LDA Buffers.FATBuffer, X
        STA sector
        SEC
    }

    // STR = filename. Starts saving it (replacing a file of that name at EndSave).
    StartSave()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        loadFAT();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        STZ oldStart
        if (NZ)
        {
            LDX entryOffset
            LDA Buffers.DirBuffer + 13, X
            STA oldStart
        }
        else
        {
            LDA entrySector
            if (Z)
            {
                LDA # ErrorID.DirectoryFull
                SysCalls.Error();
                return;
            }
        }
        LDX #15
        loop
        {
            LDA Buffers.NameBuffer, X
            STA SaveName, X
            DEX
            if (MI) { break; }
        }
        LDA entrySector
        STA saveEntrySector
        LDA entryOffset
        STA saveEntryOffset
        LDA oldStart
        STA saveOldStart
        STZ first
        STZ sector
        STZ lengthL
        STZ lengthH
        STZ fill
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
        LDX lengthH
        CPX #0x7F
        if (Z)
        {
            LDX lengthL
            CPX #0xFF
            if (Z)
            {
                LDA # ErrorID.EEPROMFull    // 32767 bytes is the most a file can hold
                SysCalls.Error();
                failSave();
                return;
            }
        }
        LDX fill
        STA Buffers.FileDataBuffer, X
        INC lengthL
        if (Z) { INC lengthH }
        INC fill
        if (Z)
        {
            flush();
            return;
        }
        SEC
    }

    // Writes FileDataBuffer to a new sector at the end of the file's chain.
    flush()
    {
        LDA #(Buffers.FileDataBuffer / 256)
        setBuffer();
        allocSector();
        if (NC)
        {
            failSave();
            return;
        }
        PHA
        EEPROM.WriteSector();
        PLA
        if (NC)
        {
            failSave();
            return;
        }
        LDX sector
        if (Z)
        {
            STA first
        }
        else
        {
            STA Buffers.FATBuffer, X
        }
        STA sector
        STZ fill
        SEC
    }

    // Out: A = a free sector, now marked as the end of a chain; C clear (EEPROMFull) if none.
    allocSector()
    {
        LDX # firstDataSector
        loop
        {
            LDA Buffers.FATBuffer, X
            if (Z)
            {
                LDA # endOfChain
                STA Buffers.FATBuffer, X
                TXA
                SEC
                return;
            }
            INX
            if (Z) { break; }
        }
        LDA # ErrorID.EEPROMFull
        SysCalls.Error();
    }

    // A = 0x80 executable / 0x00 data. Finishes the file started by StartSave.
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
        LDA fill
        if (NZ)
        {
            flush();
            if (NC) { STZ mode return; }
            STZ mode
        }
        // 1. the FAT with the new chain (a replaced file's chain is still allocated)
        writeFAT();
        if (NC) { return; }
        // 2. the directory entry
        LDA saveEntrySector
        loadDir();
        if (NC) { return; }
        LDX saveEntryOffset
        LDY #0
        loop
        {
            LDA SaveName, Y
            STA Buffers.DirBuffer, X
            INX
            INY
            CPY # nameLength
            if (Z) { break; }
        }
        LDA first
        STA Buffers.DirBuffer, X
        LDA lengthL
        STA Buffers.DirBuffer + 1, X
        LDA type
        AND #0x80
        ORA lengthH
        STA Buffers.DirBuffer + 2, X
        LDA saveEntrySector
        writeDir();
        if (NC) { return; }
        // 3. free the replaced file's chain
        LDA saveOldStart
        if (NZ)
        {
            freeChain();
            writeFAT();
            if (NC) { return; }
        }
        SEC
    }

    // A = first sector of a chain: marks the chain free in the FAT buffer.
    freeChain()
    {
        LDY #0                          // at most 256 steps, even if the chain loops
        loop
        {
            CMP # firstDataSector
            if (NC) { break; }
            TAX
            LDA Buffers.FATBuffer, X
            STZ Buffers.FATBuffer, X
            DEY
            if (Z) { break; }
        }
    }

    // STR = filename
    Delete()
    {
        STZ mode
        checkName();
        if (NC) { return; }
        ready();
        if (NC) { return; }
        loadFAT();
        if (NC) { return; }
        findEntry();
        if (NC) { return; }
        if (Z)
        {
            LDA # ErrorID.FileNotFound
            SysCalls.Error();
            return;
        }
        LDX entryOffset
        LDA Buffers.DirBuffer + 13, X
        STA oldStart
        LDY # entrySize
        loop
        {
            STZ Buffers.DirBuffer, X
            INX
            DEY
            if (Z) { break; }
        }
        LDA entrySector
        writeDir();                     // the file is gone ...
        if (NC) { return; }
        LDA oldStart
        freeChain();
        writeFAT();                     // ... then its sectors are free
    }

    // Prints the directory: name, size, '*' for executables, then the free space.
    Dir()
    {
        ready();
        if (NC) { return; }
        LDA #1
        STA scanSector
        loop
        {
            LDA scanSector
            loadDir();
            if (NC) { return; }
            LDX #0
            loop
            {
                LDA Buffers.DirBuffer, X
                if (NZ)
                {
                    printEntry();
                }
                TXA
                CLC
                ADC # entrySize
                TAX
                if (Z) { break; }
            }
            INC scanSector
            LDA scanSector
            CMP #3
            if (Z) { break; }
        }
        FreeSpace();
        if (NC) { return; }
        Print.Word();
        LDA #(Messages.BytesFree % 256)
        LDY #(Messages.BytesFree / 256)
        Print.AY();
        SEC
    }

    // X = entry offset in DirBuffer (kept)
    printEntry()
    {
        PHX
        LDY #0
        loop
        {
            LDA Buffers.DirBuffer, X
            if (Z) { break; }
            Serial.WriteChar();
            INX
            INY
            CPY # nameLength
            if (Z) { break; }
        }
        STY ZP.TEMP
        SEC
        LDA #(nameLength + 1)
        SBC ZP.TEMP
        TAY
        Print.Spaces();
        PLX
        PHX
        LDA Buffers.DirBuffer + 14, X
        STA ZP.TOP0
        LDA Buffers.DirBuffer + 15, X
        AND #0x7F
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        PLX
        LDA Buffers.DirBuffer + 15, X
        if (MI)
        {
            Print.Space();
            LDA #'*'
            Serial.WriteChar();
        }
        Print.NewLine();
    }

    // Out: ACC = free bytes on the EEPROM, C set; C clear on error.
    FreeSpace()
    {
        STZ ZP.ACCL
        STZ ZP.ACCH
        ready();
        if (NC) { return; }
        loadFAT();
        if (NC) { return; }
        LDX # firstDataSector
        loop
        {
            LDA Buffers.FATBuffer, X
            if (Z) { INC ZP.ACCH }
            INX
            if (Z) { break; }
        }
        SEC
    }

    // Erases every file: writes an empty FAT (with the signature) and directory.
    Format()
    {
        STZ mode
        if (BBR1, ZP.FLAGS)             // no Flag.EEPROM
        {
            eepromError();
            return;
        }
        RMB3 ZP.FLAGS                   // Flag.Formatted
        LDX #0
        loop
        {
            STZ Buffers.FATBuffer, X
            STZ Buffers.DirBuffer, X
            INX
            if (Z) { break; }
        }
        LDX #2
        loop
        {
            LDA signature, X
            STA Buffers.FATBuffer, X
            DEX
            if (MI) { break; }
        }
        LDA #1
        writeDir();
        if (NC) { return; }
        LDA #2
        writeDir();
        if (NC) { return; }
        writeFAT();
        if (NC) { return; }
        SMB3 ZP.FLAGS                   // Flag.Formatted
        SEC
    }
#endif
#endif
}

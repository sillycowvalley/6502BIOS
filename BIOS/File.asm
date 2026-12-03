unit File
{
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

    const byte SectorSource    = ZP.FS0;    // AppendStream source (API)
    const byte SectorSourceL   = ZP.FS0;
    const byte SectorSourceH   = ZP.FS1;
    const byte TransferLength  = ZP.FS2;    // byte count in / out (API)
    const byte TransferLengthL = ZP.FS2;
    const byte TransferLengthH = ZP.FS3;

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
    const byte nameLength      = 13;
    const byte firstDataSector = 3;
    const byte endOfChain      = 1;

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

    // STR = filename, A = DirWalkAction. Out: C set if the file exists.
    Exists()
    {
        STA type
        lookUp();
        if (NC) { return; }
        CMP #1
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

    // SectorSource = data, TransferLength = bytes. Out: C clear when the EEPROM is full
    // or the file would pass 32767 bytes (EEPROMFull). SectorSource and TransferLength are kept.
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

    failSave()
    {
        LDA # FileMode.Failed
        STA mode
        CLC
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

    // Abandons any load or save (the FAT is re-read by the next operation that needs it).
    Close()
    {
        STZ mode
    }
}

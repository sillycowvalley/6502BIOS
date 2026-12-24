unit Xmodem bank
{
    // v3: RX name and TX name (Docs/Shell.md): files over the console by XMODEM-CRC, in 128-byte
    // (SOH) and 1K (STX) blocks. Banked, like Disk. While a transfer runs Flag.Raw is set, so the
    // serial ISR keeps Ctrl-C (0x03) as data. Blocks go through user memory (the shell is the
    // only thing running): the block being received at 0x0B00, the last good one at 0x0F00.
    //
    // RX writes each block once the next has arrived, so the last one is known when EOT comes:
    // its trailing 0x1A padding is removed. A .COM name is saved as executable.
    // TX sends 1K blocks, and a last block of at most 128 bytes as SOH; the last is padded with 0x1A.

    const byte soh      = 0x01;
    const byte stx      = 0x02;
    const byte ctrlC    = 0x03;
    const byte eot      = 0x04;
    const byte ack      = 0x06;
    const byte nak      = 0x15;
    const byte can      = 0x18;
    const byte pad      = 0x1A;
    const byte crcMode  = 'C';

    const uint packet   = Address.UserMemory;           // the block being received or sent
    const uint held     = Address.UserMemory + 0x0400;  // RX: the last good block

    const uint blockNo  = 0x0628;       // the block expected (RX) or being sent (TX)
    const uint sizeL    = 0x0629;       // bytes in the block's data
    const uint sizeH    = 0x062A;
    const uint heldL    = 0x062B;       // RX: bytes in held (0: none)
    const uint heldH    = 0x062C;
    const uint tries    = 0x062D;
    const uint lastTick = 0x062E;
    const uint started  = 0x062F;       // RX: not 0 once a block has arrived
    const uint dataL    = 0x0630;       // TX: bytes of the file in the block
    const uint dataH    = 0x0631;

    const byte crcL     = ZP.M6;
    const byte crcH     = ZP.M7;
    const byte bufL     = ZP.M8;        // a place in a block
    const byte bufH     = ZP.M9;
    const byte countL   = ZP.M10;
    const byte countH   = ZP.M11;

    const string rxReady = "RECEIVING: SEND THE FILE BY XMODEM\n";
    const string txReady = "SENDING: RECEIVE THE FILE BY XMODEM\n";
    const string com     = ".COM";

    // X = timeout in quarter seconds (counts of ZP.TICK1, 256 ms each; the first may be short).
    // Out: C set and A = a byte; C clear on timeout.
    getByte()
    {
        LDA ZP.TICK1
        STA lastTick
        loop
        {
            Serial.IsAvailable();
            if (C)
            {
                Serial.WaitForChar();
                SEC
                return;
            }
            LDA ZP.TICK1
            CMP lastTick
            if (NZ)
            {
                STA lastTick
                DEX
                if (Z) { CLC return; }
            }
        }
    }

    // Reads and drops bytes until a second passes without one.
    purge()
    {
        loop
        {
            LDX #5
            getByte();
            if (NC) { break; }
        }
    }

    // A = a byte: crc = the XMODEM CRC (CCITT, 0x1021) with it added. X is used.
    crcByte()
    {
        EOR crcH
        STA crcH
        LDX #8
        loop
        {
            ASL crcL
            ROL crcH
            if (C)
            {
                LDA crcH
                EOR #0x10
                STA crcH
                LDA crcL
                EOR #0x21
                STA crcL
            }
            DEX
            if (Z) { break; }
        }
    }

    cancel()
    {
        LDA # can
        Serial.WriteChar();
        Serial.WriteChar();
        Serial.WriteChar();
    }

    // The transfer gave up: the save (if any) is abandoned, TransferFailed unless an error is
    // already recorded.
    fail()
    {
        STZ File.mode
        purge();
        RMB5 ZP.FLAGS                   // Flag.Raw
        LDA ZP.LastError
        if (Z)
        {
            LDA # ErrorID.TransferFailed
            SysCalls.Error();
        }
        CLC
    }

    // ---- RX ----

    // NameBuffer = the file to save.
    Receive()
    {
        Disk.StartSave();
        if (NC) { return; }
        LDA #(rxReady % 256)
        LDY #(rxReady / 256)
        Print.AY();
        SMB5 ZP.FLAGS                   // Flag.Raw
        LDA #1
        STA blockNo
        STZ heldL
        STZ heldH
        STZ started
        LDA #20
        STA tries
        LDA # crcMode
        Serial.WriteChar();
        loop
        {
            LDX #12                     // 3 s
            getByte();
            if (NC)
            {
                DEC tries
                if (Z)
                {
                    cancel();
                    fail();
                    return;
                }
                LDA started
                if (Z) { LDA # crcMode }
                else   { LDA # nak }
                Serial.WriteChar();
                continue;
            }
            CMP # eot
            if (Z)
            {
                LDA # ack
                Serial.WriteChar();
                finish();
                return;
            }
            CMP # can
            if (Z) { fail(); return; }
            CMP # ctrlC
            if (Z) { cancel(); fail(); return; }
            LDX #0
            CMP # stx
            if (Z) { LDX #4 }           // 1024 bytes
            CMP # soh
            if (Z)
            {
                LDA #128
                STA sizeL
                STZ sizeH
            }
            else
            {
                CPX #0
                if (Z) { continue; }    // noise between blocks
                STZ sizeL
                STX sizeH
            }
            receiveBlock();
            if (NC)
            {
                purge();
                LDA # nak
                Serial.WriteChar();
                DEC tries
                if (Z)
                {
                    cancel();
                    fail();
                    return;
                }
                continue;
            }
            CMP blockNo
            if (NZ)
            {
                INC A
                CMP blockNo
                if (Z)                  // the last block again: our ACK was lost
                {
                    LDA # ack
                    Serial.WriteChar();
                    continue;
                }
                cancel();               // out of step
                fail();
                return;
            }
            writeHeld();
            if (NC)
            {
                cancel();
                fail();
                return;
            }
            LDA #(packet % 256)         // held = this block
            STA ZP.IDXL
            LDA #(packet / 256)
            STA ZP.IDXH
            LDA #(held % 256)
            STA ZP.IDYL
            LDA #(held / 256)
            STA ZP.IDYH
            LDX #4                      // 1024 bytes (the size goes with it)
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                STA [ZP.IDY], Y
                INY
                if (Z)
                {
                    INC ZP.IDXH
                    INC ZP.IDYH
                    DEX
                    if (Z) { break; }
                }
            }
            LDA sizeL
            STA heldL
            LDA sizeH
            STA heldH
            INC blockNo
            LDA #1
            STA started
            LDA #10
            STA tries
            LDA # ack
            Serial.WriteChar();
        }
    }

    // After SOH / STX: the block number, its complement, size bytes into packet and the CRC
    // (high byte first). Out: C set and A = the block number if all arrived and check out.
    receiveBlock()
    {
        LDX #4
        getByte();
        if (NC) { return; }
        STA blockNoIn
        LDX #4
        getByte();
        if (NC) { return; }
        EOR blockNoIn
        CMP #0xFF
        if (NZ) { CLC return; }
        STZ crcL
        STZ crcH
        LDA #(packet % 256)
        STA bufL
        LDA #(packet / 256)
        STA bufH
        LDA sizeL
        STA countL
        LDA sizeH
        STA countH
        loop
        {
            LDX #4
            getByte();
            if (NC) { return; }
            STA [bufL]
            crcByte();
            INC bufL
            if (Z) { INC bufH }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
            LDA countL
            ORA countH
            if (Z) { break; }
        }
        LDX #4
        getByte();
        if (NC) { return; }
        CMP crcH
        if (NZ) { CLC return; }
        LDX #4
        getByte();
        if (NC) { return; }
        CMP crcL
        if (NZ) { CLC return; }
        LDA blockNoIn
        SEC
    }

    const uint blockNoIn = 0x0632;

    // Appends held (heldL/H bytes) to the file. Out: C clear on failure.
    writeHeld()
    {
        LDA heldL
        ORA heldH
        if (Z) { SEC return; }
        LDA #(held % 256)
        STA File.SectorSourceL
        LDA #(held / 256)
        STA File.SectorSourceH
        LDA heldL
        STA File.TransferLengthL
        LDA heldH
        STA File.TransferLengthH
        File.AppendStream();
    }

    // EOT: the last block without its padding, then the file.
    finish()
    {
        loop
        {
            LDA heldL
            ORA heldH
            if (Z) { break; }
            LDA heldL
            SEC
            SBC #1
            STA ZP.IDXL
            LDA heldH
            SBC #0
            STA ZP.IDXH                 // the last byte's offset
            CLC
            LDA ZP.IDXL
            ADC #(held % 256)
            STA ZP.IDXL
            LDA ZP.IDXH
            ADC #(held / 256)
            STA ZP.IDXH
            LDA [ZP.IDX]
            CMP # pad
            if (NZ) { break; }
            LDA heldL
            if (Z) { DEC heldH }
            DEC heldL
        }
        writeHeld();
        if (NC) { fail(); return; }
        RMB5 ZP.FLAGS                   // Flag.Raw
        LDA #(com % 256)
        LDY #(com / 256)
        File.EndsWith();
        LDA #0
        if (C) { LDA #0x80 }
        STA File.type
        Disk.EndSave();
    }

    // ---- TX ----

    // NameBuffer = the file to send.
    Send()
    {
        LDA # File.DirWalkAction.FindFile
        STA File.type
        Disk.StartLoad();
        if (NC) { return; }
        LDA #(txReady % 256)
        LDY #(txReady / 256)
        Print.AY();
        SMB5 ZP.FLAGS                   // Flag.Raw
        LDA #20
        STA tries
        loop                            // the receiver asks with 'C'
        {
            LDX #12
            getByte();
            if (NC)
            {
                DEC tries
                if (Z) { fail(); return; }
                continue;
            }
            CMP # crcMode
            if (Z) { break; }
            CMP # can
            if (Z) { fail(); return; }
            CMP # ctrlC
            if (Z) { fail(); return; }
        }
        LDA #1
        STA blockNo
        loop
        {
            gather();
            if (NC) { cancel(); fail(); return; }
            LDA dataL
            ORA dataH
            if (Z) { break; }
            sendWithRetries();
            if (NC) { fail(); return; }
            INC blockNo
        }
        LDA #10
        STA tries
        loop
        {
            LDA # eot
            Serial.WriteChar();
            LDX #40
            getByte();
            if (C)
            {
                CMP # ack
                if (Z) { break; }
            }
            DEC tries
            if (Z) { fail(); return; }
        }
        RMB5 ZP.FLAGS                   // Flag.Raw
        STZ File.mode
        SEC
    }

    // Fills packet with up to 1024 bytes of the file (dataL/H), sets the block's size (128
    // or 1024) and pads it with 0x1A. Out: C clear on a read error.
    gather()
    {
        STZ dataL
        STZ dataH
        loop
        {
            LDA dataH
            CMP #4
            if (Z) { break; }           // 1024
            Disk.NextStream();
            if (NC)
            {
                LDA ZP.LastError
                if (NZ) { CLC return; }
                break;                  // the end of the file
            }
            CLC
            LDA dataL
            ADC #(packet % 256)
            STA ZP.IDYL
            LDA dataH
            ADC #(packet / 256)
            STA ZP.IDYH
            LDY #0
            loop
            {
                LDA File.TransferLengthH
                if (Z)
                {
                    CPY File.TransferLengthL
                    if (Z) { break; }
                }
                LDA Buffers.FileDataBuffer, Y
                STA [ZP.IDY], Y
                INY
                if (Z) { break; }       // 256
            }
            CLC
            LDA dataL
            ADC File.TransferLengthL
            STA dataL
            LDA dataH
            ADC File.TransferLengthH
            STA dataH
            LDA File.TransferLengthH
            if (Z) { break; }           // less than 256: the end of the file
        }
        STZ sizeL                       // 1024, or 128 for at most 128 bytes
        LDA #4
        STA sizeH
        LDA dataH
        if (Z)
        {
            LDA dataL
            CMP #129
            if (NC)
            {
                LDA #128
                STA sizeL
                STZ sizeH
            }
        }
        CLC                             // pad from dataL/H to sizeL/H
        LDA dataL
        ADC #(packet % 256)
        STA bufL
        LDA dataH
        ADC #(packet / 256)
        STA bufH
        SEC
        LDA sizeL
        SBC dataL
        STA countL
        LDA sizeH
        SBC dataH
        STA countH
        loop
        {
            LDA countL
            ORA countH
            if (Z) { break; }
            LDA # pad
            STA [bufL]
            INC bufL
            if (Z) { INC bufH }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
        }
        SEC
    }

    // Sends the block until it is acknowledged. Out: C clear when the receiver cancels or
    // after 10 tries.
    sendWithRetries()
    {
        LDA #10
        STA tries
        loop
        {
            sendBlock();
            LDX #40                     // 10 s
            getByte();
            if (C)
            {
                CMP # ack
                if (Z) { SEC return; }
                CMP # can
                if (Z) { CLC return; }
            }
            DEC tries
            if (Z) { CLC return; }
        }
    }

    // SOH or STX, the block number and its complement, the data and the CRC.
    sendBlock()
    {
        LDA # soh
        LDX sizeH
        if (NZ) { LDA # stx }
        Serial.WriteChar();
        LDA blockNo
        Serial.WriteChar();
        EOR #0xFF
        Serial.WriteChar();
        STZ crcL
        STZ crcH
        LDA #(packet % 256)
        STA bufL
        LDA #(packet / 256)
        STA bufH
        LDA sizeL
        STA countL
        LDA sizeH
        STA countH
        loop
        {
            LDA [bufL]
            Serial.WriteChar();
            crcByte();
            INC bufL
            if (Z) { INC bufH }
            LDA countL
            if (Z) { DEC countH }
            DEC countL
            LDA countL
            ORA countH
            if (Z) { break; }
        }
        LDA crcH
        Serial.WriteChar();
        LDA crcL
        Serial.WriteChar();
    }
}

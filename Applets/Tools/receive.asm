program Receive
{
    // receive: saves files that arrive on the serial port. Two forms:
    //
    // receive (no argument): a stream of packed files (the IDE's Install /bin, Install /usr and
    // Copy File to Board). Bytes 0x03, 0x04, 0x10, 0x11 and 0x13 never appear raw in it: each
    // is sent as 0x10 and the byte XOR 0x20, so the line stays clear of <Ctrl><C>, XON and XOFF,
    // and a raw 0x04 ends the stream. Each file is: its flags (EndSave's), its path ending in a
    // null, its size and its CRC-16 (XMODEM: polynomial 0x1021, starting at 0; both low byte
    // first), then its bytes packed with LZSS (Docs/IDE.md#the-transfer-format). Prints "ready"
    // when it is waiting, and "saved path" for each file.
    //
    // receive path: one file as pairs of hex digits (upper case); spaces and line ends between
    // them are ignored, and a '.' ends the file. Prints "ready" when it is waiting and
    // "saved 0xNNNN bytes" when the file is written.
    //
    // Either way a file is held in RAM until it is complete (and its size and CRC match), and
    // only then saved, so a transfer that is cut off or goes wrong never leaves a part of a
    // file behind. <Ctrl><C> stops it: nothing more is saved. After an error it reads the
    // rest of what is sent (to the stream's 0x04, or the hex's '.') and drops it, so it cannot
    // reach the shell as commands. The IDE sends the stream a file at a time, the next once it
    // sees "saved", so nothing arrives while the card is written; after "bad data" or "save
    // failed" it sends only the 0x04.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Char"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"

    const byte bufL     = 0x60;   // the buffer a file is put together in
    const byte bufH     = 0x61;
    const byte dstL     = 0x62;   // where the next byte goes
    const byte dstH     = 0x63;
    const byte srcL     = 0x64;   // a match's source
    const byte srcH     = 0x65;
    const byte leftL    = 0x66;   // bytes of the file still to come
    const byte leftH    = 0x67;
    const byte doneL    = 0x68;   // bytes of the file so far
    const byte doneH    = 0x69;
    const byte crcL     = 0x6A;   // the CRC of the bytes so far
    const byte crcH     = 0x6B;
    const byte wantL    = 0x6C;   // the CRC the file should have
    const byte wantH    = 0x6D;
    const byte sizeL    = 0x6E;   // the file's size
    const byte sizeH    = 0x6F;
    const byte roomL    = 0x70;   // the buffer's size
    const byte roomH    = 0x71;
    const byte flagBits = 0x72;   // LZSS: the flag byte, shifted as its items are used
    const byte flagLeft = 0x73;   // LZSS: items the flag byte still covers
    const byte count    = 0x74;   // a match's length
    const byte offL     = 0x75;   // a match's distance back
    const byte offH     = 0x76;
    const byte fileFlag = 0x77;   // the file's flags
    const byte high     = 0x78;   // hex: the first digit of a pair
    const byte haveHigh = 0x79;   // hex: bit 7 set while 'high' holds a digit

    const byte endByte  = 0x04;   // ends the stream (never raw inside it)
    const byte escByte  = 0x10;   // the next byte, XOR 0x20, is data

    const uint pathBuffer = Address.HexBuffer;   // the stream's paths (128 bytes)
    const byte pathMax    = 127;

    const string usage     = "usage: receive [path]\n";
    const string ready     = "ready\n";
    const string savedText = "saved ";
    const string savedHex  = "saved 0x";
    const string bytesText = " bytes\n";
    const string failed    = "save failed ";
    const string badText   = "bad data ";
    const string shortText = "cut short\n";
    const string stopped   = "stopped\n";
    const string noRoom    = "out of memory\n";

    Hopper()
    {
        Args.Count();
        CMP #3
        if (C)
        {
            LDA #(usage % 256) STA ZP.STRL
            LDA #(usage / 256) STA ZP.STRH
            Print.String();
            return;
        }
        // the largest block of RAM holds the file
        Memory.Maximum();
        LDA ZP.ACCL STA roomL
        LDA ZP.ACCH STA roomH
        Memory.Allocate();              // (not AllocateRaw: the v3 BIOS has no such call)
        if (NC) { return; }             // LastError says why
        LDA ZP.IDXL STA bufL
        LDA ZP.IDXH STA bufH

        LDA #(ready % 256) STA ZP.STRL
        LDA #(ready / 256) STA ZP.STRH
        Print.String();

        Args.Count();
        CMP #2
        if (Z)
        {
            hexFile();
            return;
        }
        loop
        {
            Serial.WaitForChar();       // a file's flags, or the end
            CMP # endByte
            if (Z) { return; }
            CMP # Char.CtrlC
            if (Z) { stop(); return; }
            CMP # escByte
            if (Z)
            {
                escaped();
                if (NC) { return; }
            }
            STA fileFlag
            packedFile();
            if (NC) { return; }         // said why, and read the rest
        }
    }

    // ---- the stream ----

    // A file of the stream, after its flags: reads it, checks it and saves it.
    // Output: C set if saved; C clear once the error is printed and the rest read.
    packedFile()
    {
        // the path
        LDY #0
        loop
        {
            PHY
            getByte();
            PLY
            if (NC) { return; }
            STA pathBuffer, Y
            CMP #0
            if (Z) { break; }
            INY
            CPY # pathMax
            if (Z)
            {
                LDA #0
                STA pathBuffer, Y
                bad();
                return;
            }
        }
        getByte(); if (NC) { return; } STA sizeL
        getByte(); if (NC) { return; } STA sizeH
        getByte(); if (NC) { return; } STA wantL
        getByte(); if (NC) { return; } STA wantH
        // it must fit in the buffer
        LDA roomL
        CMP sizeL
        LDA roomH
        SBC sizeH
        if (NC) { bad(); return; }
        startFile();
        LDA sizeL STA leftL
        LDA sizeH STA leftH
        STZ flagLeft
        loop
        {
            LDA leftL
            ORA leftH
            if (Z) { break; }
            LDA flagLeft
            if (Z)
            {
                getByte(); if (NC) { return; }
                STA flagBits
                LDA #8
                STA flagLeft
            }
            DEC flagLeft
            LSR flagBits
            if (NC)
            {
                getByte(); if (NC) { return; }     // a literal
                emit();
                continue;
            }
            // a match: the distance back (1-4096) and the length (3-18)
            getByte(); if (NC) { return; }
            STA offL
            getByte(); if (NC) { return; }
            PHA
            AND #0x0F
            CLC
            ADC #3
            STA count
            PLA
            LSR A LSR A LSR A LSR A
            STA offH
            INC offL                    // stored less one
            if (Z) { INC offH }
            // no further back than the file's start
            LDA doneL
            CMP offL
            LDA doneH
            SBC offH
            if (NC) { bad(); return; }
            // no longer than the bytes still to come
            LDA leftH
            if (Z)
            {
                LDA leftL
                CMP count
                if (NC) { bad(); return; }
            }
            SEC
            LDA dstL
            SBC offL
            STA srcL
            LDA dstH
            SBC offH
            STA srcH
            loop
            {
                LDA [srcL]
                emit();
                INC srcL
                if (Z) { INC srcH }
                DEC count
                if (Z) { break; }
            }
        }
        LDA crcL
        CMP wantL
        if (NZ) { bad(); return; }
        LDA crcH
        CMP wantH
        if (NZ) { bad(); return; }
        save();
        if (NC)
        {
            failedSave();
            drain();
            CLC
            return;
        }
        LDA #(savedText % 256) STA ZP.STRL
        LDA #(savedText / 256) STA ZP.STRH
        Print.String();
        printPath();
        SEC
    }

    // A byte of the stream, unescaped. Output: C set and A = the byte; C clear once the stream
    // is over (<Ctrl><C>, or its end in the middle of a file: said).
    getByte()
    {
        Serial.WaitForChar();
        CMP # escByte
        if (Z) { escaped(); return; }
        CMP # Char.CtrlC
        if (Z) { stop(); CLC return; }
        CMP # endByte
        if (Z) { cutShort(); CLC return; }
        SEC
    }

    // The byte after an escape. Output: C set and A = the data byte; C clear once the stream is
    // over (said).
    escaped()
    {
        Serial.WaitForChar();
        CMP # Char.CtrlC
        if (Z) { stop(); CLC return; }
        CMP # endByte
        if (Z) { cutShort(); CLC return; }
        EOR #0x20
        SEC
    }

    // The file's data does not check out: says so and reads the rest. Output: C clear.
    bad()
    {
        LDA #(badText % 256) STA ZP.STRL
        LDA #(badText / 256) STA ZP.STRH
        Print.String();
        printPath();
        drain();
        CLC
    }

    cutShort()
    {
        LDA #(shortText % 256) STA ZP.STRL
        LDA #(shortText / 256) STA ZP.STRH
        Print.String();
    }

    stop()
    {
        LDA #(stopped % 256) STA ZP.STRL
        LDA #(stopped / 256) STA ZP.STRH
        Print.String();
    }

    printPath()
    {
        LDA #(pathBuffer % 256) STA ZP.STRL
        LDA #(pathBuffer / 256) STA ZP.STRH
        Print.String();
        Print.NewLine();
    }

    // Reads and drops the rest of the stream, to its end (a raw 0x04) or <Ctrl><C>. A '.' is
    // data here: the stream carries every byte value but its five escaped ones.
    drain()
    {
        loop
        {
            Serial.WaitForChar();
            CMP # endByte
            if (Z) { break; }
            CMP # Char.CtrlC
            if (Z) { break; }
        }
    }

    // Reads and drops the rest of a hex file, to its '.' or <Ctrl><C>.
    drainHex()
    {
        loop
        {
            Serial.WaitForChar();
            CMP #'.'
            if (Z) { break; }
            CMP # Char.CtrlC
            if (Z) { break; }
        }
    }

    // ---- both forms ----

    // Starts a file in the buffer: nothing in it, the CRC at 0.
    startFile()
    {
        LDA bufL STA dstL
        LDA bufH STA dstH
        STZ doneL
        STZ doneH
        STZ crcL
        STZ crcH
    }

    // Puts A in the buffer and adds it to the CRC (CRC-16/XMODEM, a byte at a time without a
    // table: Greg Cook's method). Munts: A, X, Y.
    emit()
    {
        STA [dstL]
        INC dstL
        if (Z) { INC dstH }
        INC doneL
        if (Z) { INC doneH }
        LDX leftL
        if (Z) { DEC leftH }
        DEC leftL
        EOR crcH
        STA crcH
        LSR A LSR A LSR A LSR A
        TAX
        ASL A
        EOR crcL
        STA crcL
        TXA
        EOR crcH
        STA crcH
        ASL A ASL A ASL A
        TAX
        ASL A ASL A
        EOR crcH
        TAY
        TXA
        ROL A
        EOR crcL
        STA crcH
        STY crcL
    }

    // Saves the buffer (doneL/H bytes) as the stream's file (its path in pathBuffer), with the
    // flags in fileFlag. Output: C set on success.
    save()
    {
        LDA #(pathBuffer % 256) STA ZP.STRL
        LDA #(pathBuffer / 256) STA ZP.STRH
        saveAt();
    }

    // Saves the buffer (doneL/H bytes) as the file named at ZP.STR, with the flags in fileFlag.
    // Output: C set on success.
    saveAt()
    {
        File.StartSave();
        if (NC) { return; }
        LDA bufL STA File.SectorSourceL
        LDA bufH STA File.SectorSourceH
        LDA doneL STA File.TransferLengthL
        LDA doneH STA File.TransferLengthH
        ORA doneL
        if (NZ)
        {
            File.AppendStream();
            if (NC) { return; }
        }
        LDA fileFlag
        File.EndSave();
    }

    failedSave()
    {
        LDA #(failed % 256) STA ZP.STRL
        LDA #(failed / 256) STA ZP.STRH
        Print.String();
        printPath();
    }

    // ---- hex ----

    // receive path: the file as hex digit pairs to a '.', then saved.
    hexFile()
    {
        STZ fileFlag                // a data file
        STZ haveHigh
        startFile();
        LDA roomL STA leftL         // the room left (emit counts it down)
        LDA roomH STA leftH
        loop
        {
            Serial.WaitForChar();
            CMP #'.'
            if (Z) { break; }
            CMP # Char.CtrlC
            if (Z) { stop(); return; }
            hexValue();
            if (NC) { continue; }   // a space or a line end
            BIT haveHigh
            if (PL)
            {
                STA high
                LDA #0x80
                STA haveHigh
                continue;
            }
            STZ haveHigh
            ASL high ASL high ASL high ASL high
            ORA high
            PHA
            LDA leftL
            ORA leftH
            if (Z)
            {
                PLA
                LDA #(noRoom % 256) STA ZP.STRL
                LDA #(noRoom / 256) STA ZP.STRH
                Print.String();
                drainHex();
                return;
            }
            PLA
            emit();
        }
        LDA #1
        Args.GetArg();              // ZP.STR = the name
        saveAt();
        if (NC)
        {
            LDA #(failed % 256) STA ZP.STRL
            LDA #(failed / 256) STA ZP.STRH
            Print.String();
            LDA #1
            Args.GetArg();
            Print.String();
            Print.NewLine();
            return;
        }
        LDA #(savedHex % 256) STA ZP.STRL
        LDA #(savedHex / 256) STA ZP.STRH
        Print.String();
        LDA doneH Print.Hex();
        LDA doneL Print.Hex();
        LDA #(bytesText % 256) STA ZP.STRL
        LDA #(bytesText / 256) STA ZP.STRH
        Print.String();
    }

    // A hex digit's value. Input: A = a character. Output: C set and A = 0-15 for '0'-'9' and
    // 'A'-'F'; C clear for anything else.
    hexValue()
    {
        CMP #'0'
        if (NC) { CLC return; }
        CMP #0x3A                   // past '9'
        if (NC)
        {
            SEC
            SBC #'0'
            SEC
            return;
        }
        CMP #'A'
        if (NC) { CLC return; }
        CMP #0x47                   // past 'F'
        if (NC)
        {
            SEC
            SBC #0x37               // 'A' - 10
            SEC
            return;
        }
        CLC
    }
}

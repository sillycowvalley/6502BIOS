unit EEPROM
{
    friend File;

    // 24AA512 serial EEPROM at I2C address 0x50, bit-banged on VIA port B:
    // PB0 = SCL, PB1 = SDA. A line is released (pulled high by its resistor) by making its
    // pin an input and driven low by making it an output; the port's output bits stay 0.
    //
    // Data moves in 256-byte sectors: sector s is EEPROM bytes s * 256 .. s * 256 + 255,
    // written as two 128-byte page writes. Every transfer starts by polling the chip
    // until it acknowledges its address, which waits out the previous write cycle
    // (about 5 ms); no answer after 256 tries is an EEPROMError.
    //
    // Uses X and Y, OutB, InB, LastAck (retry count), FS13/FS14 (buffer), FS15/FS16 (address).

    const byte scl       = 0x01;
    const byte sda       = 0x02;
    const byte chipWrite = 0xA0;
    const byte chipRead  = 0xA1;

    const byte bufferL   = ZP.FS13;    // the 256-byte buffer for ReadSector / WriteSector
    const byte bufferH   = ZP.FS14;
    const byte buffer    = ZP.FS13;
    const byte addressH  = ZP.FS15;
    const byte addressL  = ZP.FS16;

    sclLow()  inline { LDA # scl TSB ZP.DDRB }
    sclHigh() inline { LDA # scl TRB ZP.DDRB }
    // SCL high then straight back low (or a start / stop condition): the NOP gives
    // margin over tHIGH and the set-up times (600 ns) for the pull-up's rise time
    sclPulse() inline { LDA # scl TRB ZP.DDRB NOP LDA # scl TSB ZP.DDRB }

    // one bit of writeByte: the top bit of OutB onto SDA, then a clock pulse
    writeBit() inline
    {
        ASL ZP.OutB
        if (C)
        {
            sdaHigh();
        }
        else
        {
            sdaLow();
        }
        sclPulse();
    }

    // one bit of readByte: SDA into InB
    readBit() inline
    {
        LDA # scl TRB ZP.DDRB           // SCL high
        LDA ZP.PORTB
        LSR A
        LSR A                           // SDA into C
        ROL ZP.InB
        LDA # scl TSB ZP.DDRB           // SCL low
    }
    sdaLow()  inline { LDA # sda TSB ZP.DDRB }
    sdaHigh() inline { LDA # sda TRB ZP.DDRB }

    start()
    {
        sdaHigh();
        sclHigh();
        NOP
        sdaLow();
        sclLow();
    }

    stop()
    {
        sdaLow();
        sclHigh();
        NOP
        sdaHigh();
    }

    // A = byte to send. Out: C set if the chip acknowledged. Keeps X and Y.
    writeByte()
    {
        STA ZP.OutB
        writeBit(); writeBit(); writeBit(); writeBit();     // unrolled: the save path's hot loop
        writeBit(); writeBit(); writeBit(); writeBit();
        sdaHigh();                      // let the chip drive the ACK bit
        sclHigh();
        LDA ZP.PORTB
        AND # sda                       // 0 = ACK
        EOR # sda
        CMP #1                          // C = ACK
        sclLow();
    }

    // C set: this is the last byte (answer NACK). Out: A = byte. Keeps X and Y.
    readByte() inline
    {
        ROR ZP.LastAck                  // bit 7 = last
        sdaHigh();
        readBit(); readBit(); readBit(); readBit();     // unrolled: this is the file system's hot loop
        readBit(); readBit(); readBit(); readBit();
        BIT ZP.LastAck
        if (PL)
        {
            sdaLow();                   // ACK: more to come
        }
        sclPulse();
        sdaHigh();
        LDA ZP.InB
    }

    // Starts a write transfer at addressH/addressL: polls until the chip answers.
    // Out: C set on success; C clear (EEPROMError) after a stop if it never answers or
    // does not acknowledge the address.
    select()
    {
        STZ ZP.LastAck
        loop
        {
            start();
            LDA # chipWrite
            writeByte();
            if (C) { break; }
            stop();
            DEC ZP.LastAck
            if (Z)
            {
                failed();
                return;
            }
        }
        LDA addressH
        writeByte();
        if (C)
        {
            LDA addressL
            writeByte();
        }
        if (NC) { failed(); }
    }

    // Ends the transfer and reports EEPROMError.
    failed()
    {
        stop();
        LDA # ErrorID.EEPROMError
        SysCalls.Error();
    }

    // Out: C set if the chip answers. Leaves its address pointer at 0.
    Probe()
    {
        STZ addressH
        STZ addressL
        select();
        if (C) { stop(); }
    }

    // A = sector: reads 256 bytes into [buffer]. Out: C set on success.
    ReadSector()
    {
        STA addressH
        STZ addressL
        select();
        if (NC) { return; }
        start();                        // repeated start, then read
        LDA # chipRead
        writeByte();
        if (NC) { failed(); return; }
        LDY #0
        loop
        {
            CPY #0xFF                   // C set for the last byte
            readByte();
            STA [buffer], Y
            INY
            if (Z) { break; }
        }
        stop();
        SEC
    }

    // A = sector: writes 256 bytes from [buffer]. Out: C set on success.
    WriteSector()
    {
        STA addressH
        LDY #0
        loop
        {
            STY addressL                // 0, then 128
            select();
            if (NC) { return; }
            loop
            {
                LDA [buffer], Y
                writeByte();
                if (NC) { failed(); return; }
                INY
                TYA
                AND #0x7F
                if (Z) { break; }       // end of the 128-byte page
            }
            stop();                     // starts the write cycle
            CPY #0
            if (Z) { break; }
        }
        SEC
    }
}

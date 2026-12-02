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
    sclHigh() inline { LDA # scl TRB ZP.DDRB NOP }    // NOP: margin over tHIGH (600 ns) for the pull-up rise
    sdaLow()  inline { LDA # sda TSB ZP.DDRB }
    sdaHigh() inline { LDA # sda TRB ZP.DDRB }

    start()
    {
        sdaHigh();
        sclHigh();
        sdaLow();
        sclLow();
    }

    stop()
    {
        sdaLow();
        sclHigh();
        sdaHigh();
    }

    // A = byte to send. Out: C set if the chip acknowledged. Uses X.
    writeByte()
    {
        STA ZP.OutB
        LDX #8
        loop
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
            sclHigh();
            sclLow();
            DEX
            if (Z) { break; }
        }
        sdaHigh();                      // let the chip drive the ACK bit
        sclHigh();
        LDA ZP.PORTB
        AND # sda                       // 0 = ACK
        EOR # sda
        CMP #1                          // C = ACK
        sclLow();
    }

    // C set: this is the last byte (answer NACK). Out: A = byte. Uses X, keeps Y.
    readByte()
    {
        ROR ZP.LastAck                  // bit 7 = last
        sdaHigh();
        LDX #8
        loop
        {
            sclHigh();
            LDA ZP.PORTB
            LSR A
            LSR A                       // SDA into C
            ROL ZP.InB
            sclLow();
            DEX
            if (Z) { break; }
        }
        BIT ZP.LastAck
        if (PL)
        {
            sdaLow();                   // ACK: more to come
        }
        sclHigh();
        sclLow();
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

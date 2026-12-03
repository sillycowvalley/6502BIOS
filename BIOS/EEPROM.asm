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

    // Timing at 8 MHz (1 cycle = 125 ns), counted from the cycle in which one write to DDRB
    // lands to the cycle in which the next one lands (RMB / SMB / DEC write in their last
    // cycle, STA / STX in their third). The 24AA512 needs tHIGH >= 600 ns (5 cycles),
    // tLOW >= 1.3 us (11 cycles) and start / stop set-up and hold times >= 600 ns. The NOPs
    // below keep at least 7 cycles (875 ns) wherever 5 would be legal, for the pull-ups' rise
    // time. Bit 0 of DDRB is SCL, bit 1 is SDA.
    sclLow()  inline { SMB0 ZP.DDRB }
    sclHigh() inline { RMB0 ZP.DDRB }
    sdaLow()  inline { SMB1 ZP.DDRB }
    sdaHigh() inline { RMB1 ZP.DDRB }
    // SCL high then straight back low: high for 7 cycles
    sclPulse() inline { RMB0 ZP.DDRB NOP SMB0 ZP.DDRB }

    // one bit of readByte: SDA into InB. X = DDRB with SCL low and SDA released, so
    // DEC releases SCL (bit 0 goes 1 -> 0) and STX pulls it low again. SCL is high for
    // 8 cycles (1 us at 8 MHz; tHIGH >= 600 ns) and low for 14 (tLOW >= 1.3 us).
    readBit() inline
    {
        DEC ZP.DDRB                     // SCL high
        NOP
        LDA ZP.PORTB
        STX ZP.DDRB                     // SCL low
        LSR A
        LSR A                           // SDA into C
        ROL ZP.InB
    }

    // SCL high for 7 cycles before SDA falls (tSU;STA) and SDA low for 7 before SCL falls (tHD;STA)
    start()
    {
        sdaHigh();
        sclHigh();
        NOP
        sdaLow();
        NOP
        sclLow();
    }

    // SCL high for 7 cycles before SDA rises (tSU;STO)
    stop()
    {
        sdaLow();
        sclHigh();
        NOP
        sdaHigh();
    }

    // A = byte to send. Out: C set if the chip acknowledged. Uses X, keeps Y.
    // Each bit (written out, 7 down to 0: the save path's hot loop) puts bit n of OutB onto
    // SDA, then pulses SCL. X = DDRB with SCL low and SDA released; A = X with SDA driven low
    // for a 0 bit. Storing A changes SDA while SCL is low (5 cycles before SCL rises), DEC
    // releases SCL (bit 0 goes 1 -> 0) and the second store pulls it low again: SCL high for
    // 7 cycles (875 ns), low for at least 16 (2 us).
    writeByte()
    {
        STA ZP.OutB
        sdaHigh();
        LDX ZP.DDRB                     // SCL low (it always is between bits), SDA released
        TXA                             // bit 7
        if (BBR7, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 6
        if (BBR6, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 5
        if (BBR5, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 4
        if (BBR4, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 3
        if (BBR3, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 2
        if (BBR2, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 1
        if (BBR1, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        TXA                             // bit 0
        if (BBR0, ZP.OutB) { ORA # sda }
        STA ZP.DDRB                     // SDA set, SCL still low
        DEC ZP.DDRB                     // SCL high
        NOP
        NOP
        STA ZP.DDRB                     // SCL low
        sdaHigh();                      // let the chip drive the ACK bit
        NOP                             // SCL low for 12 cycles (1.5 us; 10 is too short)
        sclHigh();
        CLC
        if (BBR1, ZP.PORTB) { SEC }     // SDA low = ACK: C set
        sclLow();                       // SCL high for 13 or 14 cycles
    }

    // C set: this is the last byte (answer NACK). Out: A = byte. Uses X, keeps Y.
    readByte() inline
    {
        ROR ZP.LastAck                  // bit 7 = last
        sdaHigh();
        LDX ZP.DDRB                     // SCL low, SDA released
        readBit(); readBit(); readBit(); readBit();     // unrolled: this is the file system's hot loop
        readBit(); readBit(); readBit(); readBit();
        if (BBR7, ZP.LastAck)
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

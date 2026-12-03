unit GPIO
{
    // Pins 0-7 are VIA port A, pins 8-15 port B (8 = SCL, 9 = SDA of the I2C bus; on the v2
    // board pin 14 = PB6 is card detect and pin 15 = PB7 keeps the ROM switched off: PinMode
    // refuses both, PinWrite refuses pin 15).
    // PORTB/DDRB are one byte below PORTA/DDRA, so X = 1 selects port A, X = 0 port B.

    const byte[] bitMask = { 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80 };

    // A = pin. Out: A = bit mask, X = port offset, C set; C clear (NumericOverflow) if pin > 15.
    pinSetup()
    {
        CMP #16
        if (C)
        {
            LDA # ErrorID.NumericOverflow
            SysCalls.Error();
            return;
        }
        LDX #1
        CMP #8
        if (C)
        {
            DEX
            AND #0x07
        }
        STA ZP.TEMP
        PHX
        LDX ZP.TEMP
        LDA bitMask, X
        PLX
        SEC
    }

    // A = pin, Y = 0 input / 1 output. Pins 8 and 9 are the EEPROM's I2C bus: making either an
    // output is refused (C clear, NumericOverflow), as it would stop the file system.
    PinMode()
    {
#ifdef CFDISK
        CMP #14
        if (C) { LDA #16 }              // PB6 card detect, PB7 the ROM switch
#endif
        CPY #0
        if (NZ)
        {
            CMP #8
            if (Z) { LDA #16 }          // refused like an out-of-range pin
            CMP #9
            if (Z) { LDA #16 }
        }
        pinSetup();
        if (NC) { return; }
        CPY #0
        if (Z)
        {
            EOR #0xFF
            AND ZP.DDRB, X
        }
        else
        {
            ORA ZP.DDRB, X
        }
        STA ZP.DDRB, X
        SEC
    }

    // A = pin, Y = 0 low / other high
    PinWrite()
    {
#ifdef CFDISK
        CMP #15
        if (Z) { LDA #16 }              // PB7: the ROM switch
#endif
        pinSetup();
        if (NC) { return; }
        CPY #0
        if (Z)
        {
            EOR #0xFF
            AND ZP.PORTB, X
        }
        else
        {
            ORA ZP.PORTB, X
        }
        CPX #0
        if (Z)
        {
            AND #0xFC                   // PB0/PB1 (I2C) inputs read high: keep their output bits 0
#ifdef CFDISK
            ORA #0x80                   // PB7 stays high: ROM off
#endif
        }
        STA ZP.PORTB, X
        SEC
    }

    // A = pin. Out: A = 0 or 1, Z set when low.
    PinRead()
    {
        pinSetup();
        if (NC) { return; }
        AND ZP.PORTB, X
        if (NZ)
        {
            LDA #1
        }
        SEC
    }
}

unit GPIO
{
    friend File;              // File.filterBit uses bitMask

    // Pins 0-7 are VIA port A, pins 8-15 port B (8 = SCL, 9 = SDA of the I2C bus; on the v2
    // board pin 15 = PB7 keeps the ROM switched off: PinMode and PinWrite refuse it).
    // PORTB/DDRB are one byte below PORTA/DDRA, so X = 1 selects port A, X = 0 port B.
    //
    // Pins 16-31 are the 16 lines of the GPIO card in a slot of the v3 board. Its latch cannot be read
    // back, so the BIOS keeps both its words (Address.CardPins) and writes them from there.

    const uint cardHigh      = 0xE008;      // the high byte every card shares
    const uint cardDirection = 0xE009;
    const uint cardData      = 0xE00D;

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

    // A = pin from 16, Y = 0 or 1 for its bit, X = 0 the latch, 2 the directions
    cardPin()
    {
        CMP #32
        if (C) { JMP pinSetup }         // refused
        CMP #24
        if (C) { INX }
        PHX
        AND #0x07
        TAX
        LDA bitMask, X
        PLX
        CPY #0
        if (Z)
        {
            EOR #0xFF
            AND Address.CardPins, X
        }
        else
        {
            ORA Address.CardPins, X
        }
        STA Address.CardPins, X
        PHP
        SEI                             // the keyboard card's interrupt uses the shared high byte
        LDA Address.CardPins+1
        STA cardHigh
        LDA Address.CardPins
        STA cardData
        LDA Address.CardPins+3
        STA cardHigh
        LDA Address.CardPins+2
        STA cardDirection
        PLP
        SEC
    }

    // A = pin, Y = 0 input / 1 output. Pins 8 and 9 are the I2C bus (open drain: a
    // line is pulled low by making it an output): making either an output is refused
    // (C clear, NumericOverflow), as it would hold the bus.
    PinMode()
    {
        LDX #2
        CMP #16
        if (C) { JMP cardPin }
        CMP #15
        if (Z) { LDA #16 }              // PB7: the ROM switch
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
        LDX #0
        CMP #16
        if (C) { JMP cardPin }
        CMP #15
        if (Z) { LDA #16 }              // PB7: the ROM switch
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
            ORA #0x80                   // PB7 stays high: ROM off
        }
        STA ZP.PORTB, X
        SEC
    }

    // A = pin. Out: A = 0 or 1, Z set when low.
    PinRead()
    {
        CMP #16
        if (C)
        {
            CMP #32
            if (C) { JMP pinSetup }     // refused
            PHP
            SEI
            LDX cardData
            CMP #24
            if (C) { LDX cardHigh }
            PLP
            STX ZP.TEMP
            AND #0x07
            TAX
            LDA bitMask, X
            AND ZP.TEMP
        }
        else
        {
            pinSetup();
            AND ZP.PORTB, X
        }
        if (NZ)
        {
            LDA #1
        }
        SEC
    }
}

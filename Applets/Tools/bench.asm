program Bench
{
    // BENCH: the bench test of the board's user LED, user button and I2C header.
    //
    // 1. Scans the I2C bus (PB0 = SCL, PB1 = SDA) for every 7-bit address from 0x08 to 0x77 and
    //    prints those that acknowledge: "I2C: 3C" with an SSD1306 OLED on the header,
    //    "I2C: NONE" with nothing there.
    // 2. Lights the user LED (pin 0, PA0) while the user button (pin 1, PA1) is held down.
    //    Any key ends it, with the LED off.
    //
    // I2C is bit-banged as the BIOS does it: a line is released (pulled high by its resistor) by
    // making its pin an input and driven low by making it an output; port B's output bits stay 0.
    // Each half bit waits about 100 cycles (7 us at 14 MHz): well under 100 kHz on every board.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/GPIO"
    uses "../System/Print"
    uses "../System/Serial"

    const byte address  = 0x60;   // the address being tried
    const byte found    = 0x61;   // addresses that acknowledged
    const byte outByte  = 0x62;   // the byte being sent
    const byte bitCount = 0x63;

    const string i2cText  = "I2C:";
    const string noneText = " NONE";
    const string holdText = "HOLD THE USER BUTTON: THE USER LED LIGHTS. ANY KEY ENDS.\n";

    Hopper()
    {
        LDA #(i2cText % 256) STA ZP.STRL
        LDA #(i2cText / 256) STA ZP.STRH
        Print.String();
        STZ found
        LDA #0x08
        STA address
        loop
        {
            probe();
            if (C)
            {
                Print.Space();
                LDA address
                Print.Hex();
                INC found
            }
            INC address
            LDA address
            CMP #0x78
            if (Z) { break; }
        }
        LDA found
        if (Z)
        {
            LDA #(noneText % 256) STA ZP.STRL
            LDA #(noneText / 256) STA ZP.STRH
            Print.String();
        }
        Print.NewLine();

        LDA #(holdText % 256) STA ZP.STRL
        LDA #(holdText / 256) STA ZP.STRH
        Print.String();
        LDA #0 LDY # GPIO.PINMODE.OUTPUT
        GPIO.PinMode();
        LDA #1 LDY # GPIO.PINMODE.INPUT
        GPIO.PinMode();
        loop
        {
            LDA #1
            GPIO.PinRead();             // Z set while the button is held (low)
            if (Z) { LDY #1 } else { LDY #0 }
            LDA #0
            GPIO.PinWrite();
            Serial.IsAvailable();
            if (C) { break; }
        }
        Serial.WaitForChar();           // take the key
        LDA #0 LDY #0
        GPIO.PinWrite();                // LED off
    }

    // about 100 cycles
    halfBit()
    {
        LDX #20
        loop
        {
            DEX
            if (Z) { break; }
        }
    }

    sclLow()  { SMB0 ZP.DDRB halfBit(); }
    sclHigh() { RMB0 ZP.DDRB halfBit(); }
    sdaLow()  { SMB1 ZP.DDRB halfBit(); }
    sdaHigh() { RMB1 ZP.DDRB halfBit(); }

    // address = the 7-bit address. Out: C set if a device acknowledged it.
    probe()
    {
        // start: SDA falls while SCL is high
        sdaHigh();
        sclHigh();
        sdaLow();
        sclLow();

        LDA address
        ASL A                           // the address, R/W = 0 (write)
        STA outByte
        LDA #8
        STA bitCount
        loop
        {
            ASL outByte
            if (C) { sdaHigh(); } else { sdaLow(); }
            sclHigh();
            sclLow();
            DEC bitCount
            if (Z) { break; }
        }

        // the acknowledge: the device pulls SDA low during the ninth clock
        sdaHigh();
        sclHigh();
        LDA ZP.PORTB
        PHA
        sclLow();

        // stop: SDA rises while SCL is high
        sdaLow();
        sclHigh();
        sdaHigh();

        PLA
        AND #0x02                       // SDA
        if (Z) { SEC } else { CLC }
    }
}

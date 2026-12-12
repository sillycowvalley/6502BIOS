program Oled
{
    // OLED: fills a 128 x 64 SSD1306 OLED on the I2C header (address 0x3C) with eight lines of
    // text, the bring-up's check that the module shows what it is sent.
    //
    //     HOPPER SBC V2
    //     OLED 128X64
    //     6502 OK
    //
    // Characters are 5 x 7 in 6-column cells: 21 to a line, then two blank columns. Every byte of
    // the display's memory is written, so nothing left from power-up shows.
    // I2C is bit-banged as BENCH does it (PB0 = SCL, PB1 = SDA). Prints "OLED: NONE" if nothing
    // acknowledges at 0x3C.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Print"

    const byte outByte  = 0x60;   // the byte being sent
    const byte bitCount = 0x61;
    const byte acked    = 0x62;   // the last byte's acknowledge: 0 = acknowledged
    const byte page     = 0x63;   // the line being drawn, 0 to 7
    const byte column   = 0x64;   // the character in the line, 0 to 20
    const uint glyph    = 0x65;   // 0x65-0x66: the character's 5 bytes in the font
    const byte textAt   = 0x67;   // the character's offset in lines

    const byte oledAddress = 0x3C;

    const string noneText = "OLED: NONE\n";
    const string doneText = "OLED: DONE\n";

    // Display off; clock; multiplex 64; offset 0; start line 0; charge pump on; horizontal
    // addressing; segments and COMs not flipped; COM pins alternative; contrast; precharge;
    // VCOMH; RAM shown; not inverted; display on. Then the whole display: columns 0-127,
    // pages 0-7.
    const byte[] setup = { 0xAE, 0xD5, 0x80, 0xA8, 0x3F, 0xD3, 0x00, 0x40, 0x8D, 0x14,
                           0x20, 0x00, 0xA0, 0xC0, 0xDA, 0x12, 0x81, 0xCF, 0xD9, 0xF1,
                           0xDB, 0x40, 0xA4, 0xA6, 0xAF,
                           0x21, 0, 127, 0x22, 0, 7 };
    const byte setupLength = 31;

    // Eight lines of 21 characters, space to Z only: blank, HOPPER SBC V2, blank, OLED 128X64,
    // blank, 6502 OK, blank, blank.
    const string lines = "                      HOPPER SBC V2                             OLED 128X64                               6502 OK                                                       ";
    // 5 x 7 characters from space (0x20) to Z (0x5A), five columns each, bit 0 at the top.
    const byte[] font = {
        0x00, 0x00, 0x00, 0x00, 0x00,   0x00, 0x00, 0x5F, 0x00, 0x00,   0x00, 0x07, 0x00, 0x07, 0x00,
        0x14, 0x7F, 0x14, 0x7F, 0x14,   0x24, 0x2A, 0x7F, 0x2A, 0x12,   0x23, 0x13, 0x08, 0x64, 0x62,
        0x36, 0x49, 0x55, 0x22, 0x50,   0x00, 0x05, 0x03, 0x00, 0x00,   0x00, 0x1C, 0x22, 0x41, 0x00,
        0x00, 0x41, 0x22, 0x1C, 0x00,   0x08, 0x2A, 0x1C, 0x2A, 0x08,   0x08, 0x08, 0x3E, 0x08, 0x08,
        0x00, 0x50, 0x30, 0x00, 0x00,   0x08, 0x08, 0x08, 0x08, 0x08,   0x00, 0x60, 0x60, 0x00, 0x00,
        0x20, 0x10, 0x08, 0x04, 0x02,   0x3E, 0x51, 0x49, 0x45, 0x3E,   0x00, 0x42, 0x7F, 0x40, 0x00,
        0x42, 0x61, 0x51, 0x49, 0x46,   0x21, 0x41, 0x45, 0x4B, 0x31,   0x18, 0x14, 0x12, 0x7F, 0x10,
        0x27, 0x45, 0x45, 0x45, 0x39,   0x3C, 0x4A, 0x49, 0x49, 0x30,   0x01, 0x71, 0x09, 0x05, 0x03,
        0x36, 0x49, 0x49, 0x49, 0x36,   0x06, 0x49, 0x49, 0x29, 0x1E,   0x00, 0x36, 0x36, 0x00, 0x00,
        0x00, 0x56, 0x36, 0x00, 0x00,   0x08, 0x14, 0x22, 0x41, 0x00,   0x14, 0x14, 0x14, 0x14, 0x14,
        0x00, 0x41, 0x22, 0x14, 0x08,   0x02, 0x01, 0x51, 0x09, 0x06,   0x32, 0x49, 0x79, 0x41, 0x3E,
        0x7E, 0x11, 0x11, 0x11, 0x7E,   0x7F, 0x49, 0x49, 0x49, 0x36,   0x3E, 0x41, 0x41, 0x41, 0x22,
        0x7F, 0x41, 0x41, 0x22, 0x1C,   0x7F, 0x49, 0x49, 0x49, 0x41,   0x7F, 0x09, 0x09, 0x01, 0x01,
        0x3E, 0x41, 0x41, 0x51, 0x32,   0x7F, 0x08, 0x08, 0x08, 0x7F,   0x00, 0x41, 0x7F, 0x41, 0x00,
        0x20, 0x40, 0x41, 0x3F, 0x01,   0x7F, 0x08, 0x14, 0x22, 0x41,   0x7F, 0x40, 0x40, 0x40, 0x40,
        0x7F, 0x02, 0x04, 0x02, 0x7F,   0x7F, 0x04, 0x08, 0x10, 0x7F,   0x3E, 0x41, 0x41, 0x41, 0x3E,
        0x7F, 0x09, 0x09, 0x09, 0x06,   0x3E, 0x41, 0x51, 0x21, 0x5E,   0x7F, 0x09, 0x19, 0x29, 0x46,
        0x46, 0x49, 0x49, 0x49, 0x31,   0x01, 0x01, 0x7F, 0x01, 0x01,   0x3F, 0x40, 0x40, 0x40, 0x3F,
        0x1F, 0x20, 0x40, 0x20, 0x1F,   0x7F, 0x20, 0x18, 0x20, 0x7F,   0x63, 0x14, 0x08, 0x14, 0x63,
        0x03, 0x04, 0x78, 0x04, 0x03,   0x61, 0x51, 0x49, 0x45, 0x43 };

    Hopper()
    {
        // the commands: control byte 0x00, then the setup
        LDA #0x00
        begin();
        LDA acked
        if (NZ)
        {
            stop();
            LDA #(noneText % 256) STA ZP.STRL
            LDA #(noneText / 256) STA ZP.STRH
            Print.String();
            return;
        }
        LDX #0
        loop
        {
            LDA setup, X
            PHX
            send();
            PLX
            INX
            CPX # setupLength
            if (Z) { break; }
        }
        stop();

        // the pixels: control byte 0x40, then 8 pages of 128 columns
        LDA #0x40
        begin();
        STZ page
        STZ textAt
        loop
        {
            STZ column
            loop
            {
                LDX textAt
                LDA lines, X
                SEC
                SBC #0x20               // the font starts at space
                STA glyph
                STZ glyph+1
                ASL glyph ROL glyph+1   // * 4
                ASL glyph ROL glyph+1
                CLC
                ADC glyph               // + 1: * 5
                STA glyph
                LDA #0
                ADC glyph+1
                STA glyph+1
                CLC
                LDA glyph
                ADC #(font % 256)
                STA glyph
                LDA glyph+1
                ADC #(font / 256)
                STA glyph+1
                LDY #0
                loop
                {
                    LDA [glyph], Y
                    PHY
                    send();
                    PLY
                    INY
                    CPY #5
                    if (Z) { break; }
                }
                LDA #0                  // the gap between characters
                send();
                INC textAt
                INC column
                LDA column
                CMP #21
                if (Z) { break; }
            }
            LDA #0                      // columns 126-127
            send();
            LDA #0
            send();
            INC page
            LDA page
            CMP #8
            if (Z) { break; }
        }
        stop();
        LDA #(doneText % 256) STA ZP.STRL
        LDA #(doneText / 256) STA ZP.STRH
        Print.String();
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

    // A = the control byte. Starts a write to the OLED and sends A after its address.
    begin()
    {
        PHA
        sdaHigh();                      // start: SDA falls while SCL is high
        sclHigh();
        sdaLow();
        sclLow();
        LDA #(oledAddress * 2)          // R/W = 0: write
        send();
        PLA
        send();
    }

    // A = the byte. Sends it and reads the acknowledge into acked (0 = acknowledged).
    send()
    {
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
        sdaHigh();                      // the device pulls SDA low during the ninth clock
        sclHigh();
        LDA ZP.PORTB
        AND #0x02
        STA acked
        sclLow();
    }

    stop()
    {
        sdaLow();                       // stop: SDA rises while SCL is high
        sclHigh();
        sdaHigh();
    }
}

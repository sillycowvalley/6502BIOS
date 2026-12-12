program Oled
{
    // The OLED driver for C programs: a 128 x 64 SSD1306 at I2C address 0x3C on the I2C header
    // (PB0 = SCL, PB1 = SDA). CC keeps it (CC.asm: embed "Oled" at 0x0B06) and copies it into a
    // program that calls an oled function, just after the program's 6-byte header, so it runs at
    // 0x0B06. The C built-ins (Library.asm) call it through the jump table at its start.
    //
    // The picture is drawn in a 1024-byte frame buffer from the heap (Begin allocates it), one
    // byte for 8 pixels down, 128 bytes a row of 8 pixels, as the SSD1306 keeps it; Show sends it.
    //
    // Inputs (CC sets them before the call):
    //     x = M0-M1, y = M2-M3 (signed 16 bit: a pixel off the screen is not drawn),
    //     w = M4-M5, h = M6-M7, on = M8 (0 clears, otherwise sets), A = a character, STR = text.
    // Characters are 5 x 7 from the font below (space to Z; a to z show as A to Z), 6 pixels apart.
    //
    // I2C is bit-banged as BENCH does it: a line is released (pulled high) by making its pin an
    // input and driven low by making it an output; port B's output bits stay 0. A bit is about
    // 37 cycles (I2C fast mode: about 380 kHz at 14 MHz), so Show takes about 25 ms.

    #define CPU_65C02S
    #define HOPPER_BIOS_APPLET

    uses "../System/Definitions"
    uses "../System/Memory"

    // zero page: CC's programs keep 0x60-0x64 and globals from 0x70 (Docs/CCZeroPage.md)
    const byte fb       = 0x68;   // 0x68-0x69: the frame buffer (from Begin)
    const byte fbH      = 0x69;
    const byte ptr      = 0x6A;   // 0x6A-0x6B: a byte in the frame buffer
    const byte ptrH     = 0x6B;
    const byte outByte  = 0x6C;   // the byte being sent
    const byte acked    = 0x6D;   // the last byte's acknowledge: 0 = acknowledged
    const byte glyph    = 0x6E;   // 0x6E-0x6F: the character's 5 bytes in the font
    const byte glyphH   = 0x6F;

    // the inputs
    const byte xL = 0x30;   // ZP.M0
    const byte xH = 0x31;
    const byte yL = 0x32;
    const byte yH = 0x33;
    const byte wL = 0x34;
    const byte wH = 0x35;
    const byte hL = 0x36;
    const byte hH = 0x37;
    const byte on = 0x38;   // ZP.M8
    // the drawing's own
    const byte count  = 0x39;   // pixels left in a row of a rectangle, columns of a character
    const byte rows   = 0x3A;   // rows left
    const byte startL = 0x3B;   // x where a row starts
    const byte startH = 0x3C;
    const byte column = 0x3D;   // the character's column being drawn
    const byte bits   = 0x3E;   // its bits, bit 0 at the top
    const byte topL   = 0x3F;   // y of the character's top
    const byte topH   = 0x40;

    const byte oledAddress = 0x3C;

    // Display off; clock; multiplex 64; offset 0; start line 0; charge pump on; horizontal
    // addressing; segments and COMs not flipped; COM pins alternative; contrast; precharge;
    // VCOMH; RAM shown; not inverted; display on.
    const byte[] setup = { 0xAE, 0xD5, 0x80, 0xA8, 0x3F, 0xD3, 0x00, 0x40, 0x8D, 0x14,
                           0x20, 0x00, 0xA0, 0xC0, 0xDA, 0x12, 0x81, 0xCF, 0xD9, 0xF1,
                           0xDB, 0x40, 0xA4, 0xA6, 0xAF };
    const byte setupLength = 25;

    // the whole display: columns 0-127, pages 0-7
    const byte[] window = { 0x21, 0, 127, 0x22, 0, 7 };

    const byte[] pixelBits = { 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80 };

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

    // The jump table: 0x0B06 Begin, 0x0B09 Clear, 0x0B0C Show, 0x0B0F Pixel, 0x0B12 Rect,
    // 0x0B15 Char, 0x0B18 Text (Library.asm calls these addresses).
    Hopper() noopt
    {
        JMP Begin
        JMP Clear
        JMP Show
        JMP Pixel
        JMP Rect
        JMP Char
        JMP Text
    }

    // Allocates and clears the frame buffer and sets the OLED up.
    // Out: A = 1 if the OLED answered, 0 if not (or no memory for the frame buffer).
    Begin() noopt
    {
        LDA #0
        STA ZP.ACCL
        LDA #4                          // 1024 bytes
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { LDA #0 return; }
        LDA ZP.IDXL
        STA fb
        LDA ZP.IDXH
        STA fbH
        Clear();

        // the commands: control byte 0x00, then the setup
        LDA #0x00
        begin();
        LDA acked
        if (NZ)
        {
            stop();
            LDA #0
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
        LDA #1
    }

    // Clears the frame buffer (Show puts it on the OLED).
    Clear() noopt
    {
        LDA fb
        STA ptr
        LDA fbH
        STA ptrH
        LDX #4
        LDA #0
        loop
        {
            LDY #0
            loop
            {
                STA [ptr], Y
                INY
                if (Z) { break; }
            }
            INC ptrH
            DEX
            if (Z) { break; }
        }
    }

    // Sends the frame buffer to the OLED.
    Show() noopt
    {
        LDA #0x00                       // commands: the whole display
        begin();
        LDX #0
        loop
        {
            LDA window, X
            PHX
            send();
            PLX
            INX
            CPX #6
            if (Z) { break; }
        }
        stop();

        LDA #0x40                       // the pixels
        begin();
        LDA fb
        STA ptr
        LDA fbH
        STA ptrH
        LDX #4
        loop
        {
            LDY #0
            loop
            {
                LDA [ptr], Y
                send();
                INY
                if (Z) { break; }
            }
            INC ptrH
            DEX
            if (Z) { break; }
        }
        stop();
    }

    // Sets (on not 0) or clears (on = 0) the pixel at x, y; nothing off the screen.
    // Munts: A, X, ptr
    Pixel() noopt
    {
        LDA xH
        if (NZ) { return; }             // x < 0 or x > 255
        LDA xL
        if (MI) { return; }             // x > 127
        LDA yH
        if (NZ) { return; }
        LDA yL
        CMP #64
        if (C) { return; }

        // ptr = fb + (y / 8) * 128 + x = fb + (y & 0xF8) * 16 + x
        AND #0xF8
        STA ptr
        STZ ptrH
        ASL ptr ROL ptrH
        ASL ptr ROL ptrH
        ASL ptr ROL ptrH
        ASL ptr ROL ptrH
        CLC
        LDA ptr
        ADC xL
        STA ptr
        LDA ptrH
        ADC #0
        STA ptrH
        CLC
        LDA ptr
        ADC fb
        STA ptr
        LDA ptrH
        ADC fbH
        STA ptrH

        LDA yL
        AND #7
        TAX
        LDA pixelBits, X
        LDX on
        if (Z)
        {
            EOR #0xFF
            AND [ptr]
        }
        else
        {
            ORA [ptr]
        }
        STA [ptr]
    }

    // Fills the rectangle w wide and h high with its top left at x, y (on as for Pixel).
    // w and h of 1 to 255; anything else draws nothing.
    Rect() noopt
    {
        LDA wH
        if (NZ) { return; }
        LDA wL
        if (Z) { return; }
        LDA hH
        if (NZ) { return; }
        LDA hL
        if (Z) { return; }
        STA rows
        LDA xL
        STA startL
        LDA xH
        STA startH
        loop
        {
            LDA startL
            STA xL
            LDA startH
            STA xH
            LDA wL
            STA count
            loop
            {
                Pixel();
                INC xL
                if (Z) { INC xH }
                DEC count
                if (Z) { break; }
            }
            INC yL
            if (Z) { INC yH }
            DEC rows
            if (Z) { break; }
        }
    }

    // Draws character A with its top left at x, y, then x += 6. Only its lit pixels are drawn.
    Char() noopt
    {
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC) { SBC #31 }         // C is clear: a to z less 32
        }
        CMP #0x20
        if (NC) { LDA #0x20 }
        CMP #0x5B
        if (C) { LDA #0x20 }

        // glyph = font + (A - 0x20) * 5
        SEC
        SBC #0x20
        STA glyph
        STZ glyphH
        ASL glyph ROL glyphH            // * 4
        ASL glyph ROL glyphH
        CLC
        ADC glyph                       // + 1: * 5
        STA glyph
        LDA glyphH
        ADC #0
        STA glyphH
        CLC
        LDA glyph
        ADC #(font % 256)
        STA glyph
        LDA glyphH
        ADC #(font / 256)
        STA glyphH

        LDA yL
        STA topL
        LDA yH
        STA topH
        LDA #1
        STA on
        STZ column
        loop
        {
            LDY column
            LDA [glyph], Y
            STA bits
            LDA topL
            STA yL
            LDA topH
            STA yH
            loop
            {
                LSR bits
                if (C) { Pixel(); }
                LDA bits
                if (Z) { break; }       // no more lit pixels in this column
                INC yL
                if (Z) { INC yH }
            }
            INC xL
            if (Z) { INC xH }
            INC column
            LDA column
            CMP #5
            if (Z) { break; }
        }
        LDA topL                        // y as it was, x past the gap
        STA yL
        LDA topH
        STA yH
        INC xL
        if (Z) { INC xH }
    }

    // Draws the text at STR with its top left at x, y.
    Text() noopt
    {
        loop
        {
            LDA [ZP.STR]
            if (Z) { break; }
            Char();
            INC ZP.STRL
            if (Z) { INC ZP.STRH }
        }
    }

    // ---- I2C ----

    // start: SDA falls while SCL is high
    start()
    {
        RMB1 ZP.DDRB                    // SDA high
        NOP NOP
        RMB0 ZP.DDRB                    // SCL high
        NOP NOP NOP NOP NOP
        SMB1 ZP.DDRB                    // SDA low
        NOP NOP NOP NOP NOP
        SMB0 ZP.DDRB                    // SCL low
        NOP NOP
    }

    // stop: SDA rises while SCL is high
    stop()
    {
        SMB1 ZP.DDRB                    // SDA low
        NOP NOP
        RMB0 ZP.DDRB                    // SCL high
        NOP NOP NOP NOP NOP
        RMB1 ZP.DDRB                    // SDA high
        NOP NOP NOP NOP NOP
    }

    // A = the control byte. Starts a write to the OLED and sends A after its address.
    begin()
    {
        PHA
        start();
        LDA #(oledAddress * 2)          // R/W = 0: write
        send();
        LDA acked
        if (NZ) { PLA return; }         // nothing there
        PLA
        send();
    }

    // A = the byte. Sends it and reads the acknowledge into acked (0 = acknowledged).
    // A bit is about 37 cycles: SCL high about 11 (0.8 us at 14 MHz), low about 26 (1.9 us),
    // inside I2C fast mode's 0.6 us and 1.3 us; about 380 kHz at 14 MHz.
    // Munts: A. Keeps X and Y.
    send()
    {
        PHY
        STA outByte
        LDY #8
        loop
        {
            ASL outByte
            if (C) { RMB1 ZP.DDRB } else { SMB1 ZP.DDRB }   // SDA = the bit
            RMB0 ZP.DDRB                // SCL high
            NOP NOP NOP
            SMB0 ZP.DDRB                // SCL low
            DEY
            if (Z) { break; }
        }
        RMB1 ZP.DDRB                    // the device pulls SDA low during the ninth clock
        NOP NOP
        RMB0 ZP.DDRB                    // SCL high
        NOP NOP NOP
        LDA ZP.PORTB
        AND #0x02
        STA acked
        SMB0 ZP.DDRB                    // SCL low
        PLY
    }
}

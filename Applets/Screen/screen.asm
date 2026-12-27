program Screen
{
    // screen: everything the board prints is shown on the video card too, as well as sent to the
    // serial port, and with the keyboard and mouse card in a slot its keys type at the console. It loads the card's font, puts the driver at the top of the memory (Driver.asm) and
    // tells the BIOS; the driver stays until screen off or a reset. The BIOS runs it at reset when it
    // finds the card.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "Card"
    uses "Font"

    const byte[] driver = embed "Driver" at 0xDA00;     // Card.Driver

    const string usage  = "usage: screen [off]\n";
    const string noCard = "screen: no video card\n";
    const string word   = "off";

    const byte from  = 0x60;            // 2 bytes
    const byte to    = 0x62;            // 2 bytes
    const byte pages = 0x64;

    Hopper()
    {
        Args.Count();
        CMP #1
        if (Z) { on(); return; }
        CMP #2
        if (Z)
        {
            LDA #1
            Args.GetArg();
            LDY #3
            loop
            {
                LDA [ZP.STR], Y
                CMP word, Y
                if (NZ) { break; }
                DEY
                if (MI) { off(); return; }
            }
        }
        LDA #(usage % 256)
        LDX #(usage / 256)
        fail();
    }

    // Prints the message at X:A; the command has failed.
    fail()
    {
        STA ZP.STRL
        STX ZP.STRH
        Print.String();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
    }

    on()
    {
        release();                      // no interrupt reads a card's high byte from here on
        LDX #0x5A
        probe();
        if (Z)
        {
            LDX #0xA5
            probe();
        }
        if (NZ)
        {
            LDA #(noCard % 256)
            LDX #(noCard / 256)
            LDY #0xE0
            STY Card.RamTop
            fail();
            return;
        }
        LDA #(Card.Driver / 256)
        STA Card.RamTop
        loadFont();
        copyDriver();
        LDX #(0xFF - Card.Variables % 256)
        loop                            // its variables from 0
        {
            STZ Card.Variables, X
            DEX
            if (MI) { break; }
        }
        JSR Card.Driver + 3             // start
        LDA #(Card.Driver % 256)
        STA Address.ScreenVector
        LDA #(Card.Driver / 256)
        STA Address.ScreenVector+1
        LDA # Card.ScreenBit
        TSB ZP.FLAGS
        keyboard();
        if (NZ) { return; }
        LDA #((Card.Driver + 6) % 256)
        STA Address.InputVector
        LDA #((Card.Driver + 6) / 256)
        STA Address.InputVector+1
        LDA # Card.InputBit
        TSB ZP.FLAGS
        LDA #1
        STA Card.KeyInterrupt           // from here its interrupts are answered
    }

    // Sets the keyboard and mouse card up. Z set if there is one: its scratch register keeps what is
    // written.
    keyboard()
    {
        LDA #0x5A
        STA Card.KeyScratch
        CMP Card.KeyScratch
        if (NZ) { return; }
        LDA #0xA5
        STA Card.KeyScratch
        CMP Card.KeyScratch
        if (NZ) { return; }
        LDA #0x80                       // 115200 baud, 8-N-1
        STA Card.KeyLine
        LDA #1
        STA Card.Keyboard
        LDA #0
        STA Card.KeyInterrupt
        LDA #3
        STA Card.KeyLine
        LDA #0x87                       // the FIFO on and cleared, an interrupt at 8 bytes
        STA Card.KeyFifo
        LDA #0
    }

    off()
    {
        release();
        STZ Card.High                   // the display off
        LDA #0
        STA Card.Control
        LDA #0xE0
        STA Card.RamTop
    }

    // The BIOS calls the driver no more, and the keyboard card interrupts no more.
    release()
    {
        LDA ZP.FLAGS
        AND # Card.InputBit
        if (NZ)
        {
            LDA #0
            STA Card.KeyInterrupt
        }
        LDA #(Card.ScreenBit + Card.InputBit)
        TRB ZP.FLAGS
    }

    // Writes X to both halves of the last cell of page 1, which no screen shows. Z set if it reads back.
    probe()
    {
        lastCell();
        STX Card.High
        STX Card.Data
        lastCell();
        CPX Card.Data
        if (NZ) { return; }
        CPX Card.High
    }

    lastCell()
    {
        LDA #0x7F
        STA Card.High
        LDA #0xFF
        STA Card.Address
        LDY #4                          // the card fetches the word: 0.84 us
        loop
        {
            DEY
            if (Z) { break; }
        }
    }

    loadFont()
    {
        LDA #(Font.Glyphs % 256)
        STA from
        LDA #(Font.Glyphs / 256)
        STA from+1
        LDA #16
        STA pages
        LDA #0x80                       // the font, from its first byte
        STA Card.High
        STZ Card.Address
        LDY #0
        loop
        {
            LDA [from], Y
            STA Card.Data
            INY
            if (NZ) { continue; }
            INC from+1
            DEC pages
            if (Z) { break; }
        }
    }

    // The driver's length comes first, in two bytes.
    copyDriver()
    {
        LDA #((driver + 2) % 256)
        STA from
        LDA #((driver + 2) / 256)
        STA from+1
        STZ to
        LDA #(Card.Driver / 256)
        STA to+1
        LDX driver+1
        INX
        LDY #0
        loop
        {
            LDA [from], Y
            STA [to], Y
            INY
            if (NZ) { continue; }
            INC from+1
            INC to+1
            DEX
            if (Z) { break; }
        }
    }
}

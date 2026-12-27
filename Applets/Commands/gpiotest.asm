program GpioTest
{
    // gpiotest: tests the GPIO card, a line a test ending ok or FAIL and the lines that are wrong.
    // gpiotest -i shows the lines as inputs, each time one changes. Both leave every line an input.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/GPIO"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/Serial"
    uses "../System/Pins"

    const string usage      = "usage: gpiotest [-i]\n";
    const string msgTitle   = "gpiotest: the GPIO card at E009 and E00D, nothing driving its lines\n";
    const string msgOk      = " ok\n";
    const string msgFail    = " FAIL, lines";
    const string msg1       = "1 the direction word, a walking 1 and a walking 0";
    const string msgNone    = "  no card answers; the other tests are skipped\n";
    const string msg2       = "2 the lines as outputs, a walking 1 and a walking 0";
    const string msg3       = "3 each line let go falls to 0";
    const string msg4       = "4 the BIOS's pins 16 to 31";
    const string msgOld     = " FAIL\n  this BIOS does not have them: 1.16 does\n";
    const string msgPassed  = "gpiotest: all passed\n";
    const string msgFailed  = "gpiotest: some tests failed\n";
    const string msgInputs  = "The lines, 15 to 0 in hex, at each change; a key stops it\n";

    const byte failed = 0x70;           // tests failed
    const byte kind   = 0x71;           // walk: 0 the direction word, 1 the lines as outputs, 2 let go
    const byte flip   = 0x72;           // 0 a walking 1, 0xFF a walking 0
    const byte line   = 0x73;
    const byte bit    = 0x74;           // 2 bytes
    const byte word   = 0x76;           // 2 bytes
    const byte wrong  = 0x78;           // 2 bytes: a 1 for each line found wrong

    Hopper()
    {
        Args.Count();
        CMP #1
        if (NZ)
        {
            CMP #2
            if (Z)
            {
                LDA #1
                Args.GetArg();
                LDA [ZP.STR]
                CMP #'-'
                if (Z)
                {
                    LDY #1
                    LDA [ZP.STR], Y
                    CMP #'i'
                    if (Z)
                    {
                        INY
                        LDA [ZP.STR], Y
                        if (Z)
                        {
                            inputs();
                            return;
                        }
                    }
                }
            }
            LDA #(usage % 256)
            LDX #(usage / 256)
            say();
            fails();
            return;
        }
        tests();
    }

    fails()
    {
        LDA # BIOSInterface.Failed
        STA ZP.LastError
    }

    // Prints the string at X:A.
    say()
    {
        STA ZP.STRL
        STX ZP.STRH
        JMP Print.String
    }

    // Every line an input, every output's level 0.
    rest()
    {
        LDA #0
        TAX
        Pins.Mode();
        JMP Pins.Write
    }

    tests()
    {
        STZ failed
        LDA #(msgTitle % 256)
        LDX #(msgTitle / 256)
        say();
        rest();

        LDA #(msg1 % 256)
        LDX #(msg1 / 256)
        say();
        STZ kind
        walk();
        verdict();
        LDA wrong
        AND wrong+1
        CMP #0xFF                       // no bit of the word can be changed
        if (Z)
        {
            LDA #(msgNone % 256)
            LDX #(msgNone / 256)
            say();
            rest();
            fails();
            return;
        }

        LDA #(msg2 % 256)
        LDX #(msg2 / 256)
        say();
        LDA #0xFF
        TAX
        Pins.Mode();
        INC kind
        walk();
        verdict();

        LDA #(msg3 % 256)
        LDX #(msg3 / 256)
        say();
        LDA #0xFF
        TAX
        Pins.Write();
        INC kind
        walk();
        verdict();

        rest();
        LDA #(msg4 % 256)
        LDX #(msg4 / 256)
        say();
        bios();
        rest();

        LDA failed
        if (NZ)
        {
            LDA #(msgFailed % 256)
            LDX #(msgFailed / 256)
            say();
            fails();
            return;
        }
        LDA #(msgPassed % 256)
        LDX #(msgPassed / 256)
        say();
    }

    // Ends a test: ok, or FAIL and the lines wrong. Preserves wrong.
    verdict()
    {
        LDA wrong
        ORA wrong+1
        if (Z)
        {
            LDA #(msgOk % 256)
            LDX #(msgOk / 256)
            JMP say
        }
        INC failed
        LDA #(msgFail % 256)
        LDX #(msgFail / 256)
        say();
        LDA wrong
        STA word
        LDA wrong+1
        STA word+1
        STZ line
        loop
        {
            LSR word+1
            ROR word
            if (C)
            {
                Print.Space();
                LDA line
                STA ZP.TOP0
                STZ ZP.TOP1
                STZ ZP.TOP2
                STZ ZP.TOP3
                Long.Print();
            }
            INC line
            LDA line
            CMP #16
            if (Z) { break; }
        }
        JMP Print.NewLine
    }

    // A walking 1 and a walking 0 through the word that kind names: wrong = the bits that read back wrong.
    walk()
    {
        STZ wrong
        STZ wrong+1
        LDA #1
        STA bit
        STZ bit+1
        loop
        {
            STZ flip
            one();
            DEC flip
            one();
            ASL bit
            ROL bit+1
            if (C) { break; }
        }
    }

    one()
    {
        LDA bit
        EOR flip
        STA word
        LDA bit+1
        EOR flip
        STA word+1
        TAX
        LDY kind
        CPY #1
        if (Z)
        {
            LDA word
            Pins.Write();
        }
        else
        {
            LDA word
            Pins.Mode();
        }
        settle();
        LDA kind
        if (Z) { Pins.ReadMode(); }
        else { Pins.Read(); }
        JMP compare
    }

    // X:A should be word: the bits that differ go into wrong.
    compare()
    {
        EOR word
        TSB wrong
        TXA
        EOR word+1
        TSB wrong+1
    }

    // 87 us at 14.7456 MHz: a line let go falls through 10k, with a cable on it.
    settle()
    {
        LDX #0
        loop
        {
            DEX
            if (Z) { break; }
        }
    }

    // Test 4: each pin an output on its own, high and then low.
    bios()
    {
        LDA #16
        LDY # GPIO.PINMODE.INPUT
        GPIO.PinMode();
        if (NC)
        {
            INC failed
            STZ ZP.LastError
            LDA #(msgOld % 256)
            LDX #(msgOld / 256)
            say();
            return;
        }
        STZ wrong
        STZ wrong+1
        LDA #1
        STA bit
        STZ bit+1
        LDA #16
        STA line
        loop
        {
            LDA line
            LDY #1
            GPIO.PinWrite();
            LDA line
            LDY # GPIO.PINMODE.OUTPUT
            GPIO.PinMode();
            LDA bit
            STA word
            LDA bit+1
            STA word+1
            settle();
            Pins.Read();
            compare();
            LDA line
            GPIO.PinRead();
            if (Z) { mark(); }
            LDA line
            LDY #0
            GPIO.PinWrite();
            STZ word
            STZ word+1
            settle();
            Pins.Read();
            compare();
            LDA line
            GPIO.PinRead();
            if (NZ) { mark(); }
            LDA line
            LDY # GPIO.PINMODE.INPUT
            GPIO.PinMode();
            INC line
            ASL bit
            ROL bit+1
            if (C) { break; }
        }
        JMP verdict
    }

    // This line is wrong.
    mark()
    {
        LDA bit
        TSB wrong
        LDA bit+1
        TSB wrong+1
    }

    // gpiotest -i
    inputs()
    {
        rest();
        LDA #(msgInputs % 256)
        LDX #(msgInputs / 256)
        say();
        settle();
        Pins.Read();
        loop
        {
            STA word
            STX word+1
            TXA
            Print.Hex();
            LDA word
            Print.Hex();
            Print.NewLine();
            loop
            {
                Serial.IsAvailable();
                if (C)
                {
                    Serial.WaitForChar();   // take the key
                    return;
                }
                Pins.Read();
                CPX word+1
                if (NZ) { break; }
                CMP word
                if (NZ) { break; }
            }
        }
    }
}

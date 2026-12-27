program RtcTest
{
    // rtctest: tests the real-time clock card, a line a test ending ok or FAIL. The nine tests are
    // those of Reggie-16's rtctest (TTLSim, RTC_Card.md, Bring-up), the seconds timed on the VIA's clock.
    // It writes over the card's RAM and time and leaves the clock not set: date sets it.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/Time"
    uses "../System/Clock"

    const string msgTitle   = "rtctest: the clock card at E00A and E00B\n";
    const string msgOk      = " ok\n";
    const string msgFail    = " FAIL\n";
    const string msg1       = "1 register D reads ";
    const string msgFlat    = "  the battery is flat, missing or in backwards\n";
    const string msgNone    = "  no card answers\n";
    const string msgSilent  = "  the card answers, but its DS12885 does not\n";
    const string msgOther   = "  not what a clock card gives\n";
    const string msgSkipped = "rtctest: the chip does not answer; the other tests are skipped\n";
    const string msg2       = "2 the card's RAM, each byte its own number, then the complement";
    const string msg3       = "3 every data bit, a walking 1 and a walking 0";
    const string msg4       = "4 a write leaves the card's latch alone";
    const string msg5       = "5 registers B and A";
    const string msg6       = "6 31 December 2027 23:59:58, set and read back";
    const string msg7       = "7 three of the chip's seconds:";
    const string msgMs      = " ms";
    const string msgStopped = " none; the oscillator is not running";
    const string msg8       = "8 New Year 2028, kept by the chip";
    const string msg9       = "9 28 February 2028 23:59:59 into the leap day";
    const string msgWrong   = "\n  register ";
    const string msgWanted  = " should read ";
    const string msgReads   = ", reads ";
    const string msgHigh    = "  and the high byte was not 0 in some reads\n";
    const string msgLeft    = "The clock is left not set: set it with date.\n";
    const string msgPassed  = "rtctest: all passed\n";
    const string msgFailed  = "rtctest: some tests failed\n";

    // The times set and expected: year, month, day, week, hour, minute, second (Clock's order).
    const byte[] times =
    {
        27, 12, 31, 6, 23, 59, 58,
        28,  1,  1, 7,  0,  0,  0,
        28,  2, 28, 2, 23, 59, 59,
        28,  2, 29, 3,  0,  0,  0,
    };
    const byte setNewYear = 0;
    const byte isNewYear  = 7;
    const byte setLeap    = 14;
    const byte isLeap     = 21;

    const byte bad     = 0x70;          // wrong values in this test
    const byte failed  = 0x71;          // tests failed
    const byte high    = 0x72;          // the high bytes read, ORed
    const byte wanted  = 0x73;
    const byte got     = 0x74;
    const byte mask    = 0x75;
    const byte entry   = 0x76;          // where in times
    const byte seen    = 0x77;          // rise: UIP has been 0
    const byte start   = 0x78;          // 2 bytes: the low half of a time in ms
    const byte began   = 0x7A;          // 2 bytes
    const byte regNo   = 0x7C;

    Hopper()
    {
        STZ failed
        STZ high
        LDA #(msgTitle % 256)
        LDX #(msgTitle / 256)
        say();
        answers();
        if (NC)
        {
            LDA #(msgSkipped % 256)
            LDX #(msgSkipped / 256)
            say();
            fails();
            return;
        }
        ram();
        bits();
        latch();
        control();
        newYear();
        leapDay();

        LDA high
        if (NZ)
        {
            INC failed
            LDA #(msgHigh % 256)
            LDX #(msgHigh / 256)
            say();
        }
        LDX # Clock.RegA
        LDA #0x21                       // running, and 256 Hz on the card's H1 for a meter
        Clock.Write();
        LDX # Clock.RegB
        LDA #0x88                       // SET held: date and Ken see a clock that is not set
        Clock.Write();
        LDA #(msgLeft % 256)
        LDX #(msgLeft / 256)
        say();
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

    // Starts a test: its line, no wrong values.
    test()
    {
        STZ bad
        JMP say
    }

    // Ends a test: ok or FAIL.
    verdict()
    {
        LDA bad
        if (Z)
        {
            LDA #(msgOk % 256)
            LDX #(msgOk / 256)
        }
        else
        {
            INC failed
            LDA #(msgFail % 256)
            LDX #(msgFail / 256)
        }
        JMP say
    }

    // A = register X, its high byte noted. Preserves X and Y.
    get()
    {
        Clock.Read();
        PHA
        LDA Clock.HighByte
        TSB high
        PLA
    }

    // Register X should read A: if not, says so (the first four of a test). Preserves X and Y.
    expect()
    {
        STA wanted
        get();
        check();
    }

    // As expect, for a value already read: A.
    check()
    {
        CMP wanted
        if (Z) { return; }
        STA got
        INC bad
        if (Z) { DEC bad }              // never back to 0
        LDA bad
        CMP #5
        if (C) { return; }
        PHX
        PHY
        STX regNo
        LDA #(msgWrong % 256)
        LDX #(msgWrong / 256)
        say();
        LDA regNo
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(msgWanted % 256)
        LDX #(msgWanted / 256)
        say();
        LDA wanted
        Print.Hex();
        LDA #(msgReads % 256)
        LDX #(msgReads / 256)
        say();
        LDA got
        Print.Hex();
        PLY
        PLX
    }

    // Test 1. C set if a chip answers, whatever its cell.
    answers()
    {
        LDA #(msg1 % 256)
        LDX #(msg1 / 256)
        test();
        LDX # Clock.RegD
        Clock.Read();
        STA got
        LDA Clock.HighByte
        STA wanted
        Print.Hex();
        LDA got
        Print.Hex();
        LDA wanted
        if (Z)
        {
            LDA got
            EOR #0x80
        }
        STA bad
        verdict();
        // two bytes of the RAM: only a chip keeps both
        LDX #14
        LDA #0x55
        Clock.Write();
        INX
        ASL                             // 0xAA
        Clock.Write();
        Clock.Read();
        CMP #0xAA
        if (Z)
        {
            DEX
            Clock.Read();
            CMP #0x55
            if (Z)
            {
                LDA bad
                if (NZ)
                {
                    LDA wanted
                    ORA got
                    if (Z)
                    {
                        LDA #(msgFlat % 256)
                        LDX #(msgFlat / 256)
                    }
                    else
                    {
                        LDA #(msgOther % 256)
                        LDX #(msgOther / 256)
                    }
                    say();
                }
                SEC
                return;
            }
        }
        LDA wanted
        ORA got
        if (Z)
        {
            LDA #(msgNone % 256)
            LDX #(msgNone / 256)
        }
        else
        {
            LDA wanted
            if (Z)
            {
                LDA got
                EOR #0xFF
            }
            if (Z)
            {
                LDA #(msgSilent % 256)
                LDX #(msgSilent / 256)
            }
            else
            {
                LDA #(msgOther % 256)
                LDX #(msgOther / 256)
            }
        }
        say();
        CLC
    }

    // Test 2: registers 14 to 127.
    ram()
    {
        LDA #(msg2 % 256)
        LDX #(msg2 / 256)
        test();
        STZ mask
        loop
        {
            LDX #14
            loop
            {
                TXA
                EOR mask
                Clock.Write();
                INX
                if (MI) { break; }
            }
            LDX #14
            loop
            {
                TXA
                EOR mask
                expect();
                INX
                if (MI) { break; }
            }
            LDA mask
            if (NZ) { break; }
            DEC mask                    // 0xFF: the complement
        }
        verdict();
    }

    // Test 3.
    bits()
    {
        LDA #(msg3 % 256)
        LDX #(msg3 / 256)
        test();
        LDX #14
        LDA #1
        STA mask
        loop
        {
            LDA mask
            Clock.Write();
            expect();
            LDA mask
            EOR #0xFF
            Clock.Write();
            expect();
            ASL mask
            if (Z) { break; }
        }
        LDA #0xA5                       // the card takes the low byte only
        STA Clock.HighByte
        LDA #0x5A
        Clock.Write();
        expect();
        STZ Clock.HighByte
        verdict();
    }

    // Test 4.
    latch()
    {
        LDA #(msg4 % 256)
        LDX #(msg4 / 256)
        test();
        LDX #20
        LDA #0x33
        Clock.Write();
        STA wanted
        get();                          // the latch: 0x33, and the register stays named
        LDA #0xCC
        STA Clock.Data
        Clock.Wait();
        LDA Clock.Data
        check();
        LDA #0xCC
        expect();
        verdict();
    }

    // Test 5.
    control()
    {
        LDA #(msg5 % 256)
        LDX #(msg5 / 256)
        test();
        LDX # Clock.RegB
        LDA #0x86
        Clock.Write();
        expect();
        DEX
        LDA #0x20
        Clock.Write();
        STA wanted
        get();
        AND #0x7F
        check();
        verdict();
    }

    // Tests 6 to 8.
    newYear()
    {
        LDA #(msg6 % 256)
        LDX #(msg6 / 256)
        test();
        LDY # setNewYear
        setTime();
        LDY # setNewYear
        isTime();
        verdict();

        LDA #(msg7 % 256)
        LDX #(msg7 / 256)
        test();
        rise();
        if (C)
        {
            LDA start
            STA began
            LDA start+1
            STA began+1
            rise();
            if (C) { rise(); }
            if (C) { rise(); }
        }
        if (NC)
        {
            INC bad
            LDA #(msgStopped % 256)
            LDX #(msgStopped / 256)
            say();
        }
        else
        {
            SEC
            LDA start
            SBC began
            STA ZP.TOP0
            TAX
            LDA start+1
            SBC began+1
            STA ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
            CMP #(2990 / 256)           // 2990 to 3010 pass: both have the same high byte
            if (NZ) { INC bad }
            CPX #(2990 % 256)
            if (NC) { INC bad }
            CPX #(3011 % 256)
            if (C) { INC bad }
            Print.Space();
            Long.Print();
            LDA #(msgMs % 256)
            LDX #(msgMs / 256)
            say();
        }
        verdict();

        LDA #(msg8 % 256)
        LDX #(msg8 / 256)
        test();
        LDY # isNewYear
        isTime();
        verdict();
    }

    // Test 9.
    leapDay()
    {
        LDA #(msg9 % 256)
        LDX #(msg9 / 256)
        test();
        LDY # setLeap
        setTime();
        rise();
        LDY # isLeap
        isTime();
        verdict();
    }

    // Sets the chip to the time at times + Y.
    setTime()
    {
        LDX #0
        loop
        {
            LDA times, Y
            STA Clock.Time, X
            INY
            INX
            CPX #7
            if (Z) { break; }
        }
        JMP Clock.Set
    }

    // The chip's time should be the one at times + Y, or up to 3 seconds later in its minute.
    isTime()
    {
        STY entry
        Clock.Get();
        if (NC) { INC bad }
        LDY #0
        loop
        {
            PHY
            TYA
            CLC
            ADC entry
            TAX
            LDA times, X
            STA wanted
            LDX Clock.Registers, Y
            LDA Clock.Time, Y
            CPY #6
            if (Z)
            {
                SEC
                SBC wanted
                CMP #4
                if (C) { LDA #0xFF }
                else { LDA #0 }
                CLC
                ADC wanted
            }
            check();
            PLY
            INY
            CPY #7
            if (Z) { break; }
        }
    }

    // Waits for the chip's next update to come due (UIP going from 0 to 1), 1.5 s at most:
    // C set and start = the time in ms; C clear if there was none.
    rise()
    {
        Time.Millis();
        LDA ZP.TOP0
        STA start
        LDA ZP.TOP1
        STA start+1
        STZ seen
        loop
        {
            LDX # Clock.RegA
            get();
            if (MI)
            {
                LDA seen
                if (NZ) { break; }
            }
            else
            {
                LDA #1
                STA seen
            }
            Time.Millis();
            SEC
            LDA ZP.TOP0
            SBC start
            LDA ZP.TOP1
            SBC start+1
            CMP #6                      // 1536 ms
            if (C) { CLC return; }
        }
        Time.Millis();
        LDA ZP.TOP0
        STA start
        LDA ZP.TOP1
        STA start+1
        SEC
    }
}

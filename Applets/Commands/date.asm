program Date
{
    // date [yymmddhhmm[.ss]]: prints the time the clock card keeps, "Sun Dec 27 17:45:00 2026", or sets
    // the card first. As Ken's date, but the years are 2000-2099 and the time is whatever zone it was
    // set in: the BIOS keeps no date of its own, so the card is read every time.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/Clock"

    const string usage   = "usage: date [yymmddhhmm[.ss]]\n";
    const string msgNone = "date: no clock card, or its battery is flat\n";
    const string msgSet  = "date: the clock is not set\n";
    const string days    = "SunMonTueWedThuFriSat";
    const string months  = "JanFebMarAprMayJunJulAugSepOctNovDec";

    const byte[] monthDays = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    // The day of the week is (year + year / 4 + monthShift + day) mod 7, one less in a leap year's
    // January and February; 0 is Sunday.
    const byte[] monthShift = { 6, 2, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 };

    const byte tens  = 0x6A;
    const byte leap  = 0x6B;            // 1 in a leap year
    const byte limit = 0x6C;

    Hopper()
    {
        Args.Count();
        CMP #3
        if (C) { badUsage(); return; }
        CMP #2
        if (C)
        {
            LDA #1
            Args.GetArg();
            parse();
            if (NC) { badUsage(); return; }
            Clock.IsPresent();
            if (NC) { noCard(); return; }
            Clock.Set();
        }
        else
        {
            Clock.IsPresent();
            if (NC) { noCard(); return; }
            Clock.IsSet();
            if (NC) { notSet(); return; }
        }
        Clock.Get();
        if (NC) { notSet(); return; }
        show();
    }

    badUsage()
    {
        LDA #(usage % 256)
        LDX #(usage / 256)
        fail();
    }

    noCard()
    {
        LDA #(msgNone % 256)
        LDX #(msgNone / 256)
        fail();
    }

    notSet()
    {
        LDA #(msgSet % 256)
        LDX #(msgSet / 256)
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

    // The argument into Clock's fields. C clear if it is not a time.
    parse()
    {
        LDY #0
        LDX #0                          // year, month, day
        loop
        {
            pair();
            if (NC) { return; }
            STA Clock.Time, X
            INX
            CPX #3
            if (Z) { break; }
        }
        pair();
        if (NC) { return; }
        STA Clock.Hour
        pair();
        if (NC) { return; }
        STA Clock.Minute
        STZ Clock.Second
        LDA [ZP.STR], Y
        if (NZ)
        {
            CMP #'.'
            if (NZ) { CLC return; }
            INY
            pair();
            if (NC) { return; }
            STA Clock.Second
            LDA [ZP.STR], Y
            if (NZ) { CLC return; }
        }

        STZ leap
        LDA Clock.Year
        AND #3
        if (Z) { INC leap }
        LDX Clock.Month
        DEX
        CPX #12
        if (C) { CLC return; }          // 0 too
        LDA monthDays, X
        CPX #1
        if (Z)
        {
            CLC
            ADC leap
        }
        STA limit
        LDA Clock.Day
        if (Z) { CLC return; }
        LDA limit
        CMP Clock.Day
        if (NC) { return; }
        LDA #23
        CMP Clock.Hour
        if (NC) { return; }
        LDA #59
        CMP Clock.Minute
        if (NC) { return; }
        CMP Clock.Second
        if (NC) { return; }

        LDA Clock.Year
        LSR LSR
        CLC
        ADC Clock.Year
        ADC monthShift, X
        ADC Clock.Day                   // 160 at most: no carry on the way
        CPX #2
        if (NC) { SEC SBC leap }
        loop
        {
            CMP #7
            if (NC) { break; }
            SBC #7
        }
        INC A
        STA Clock.Week
        SEC
    }

    // Two digits at [STR], Y: A = their value, Y moved past them, C set; C clear if they are not digits.
    // Preserves X.
    pair()
    {
        digit();
        if (NC) { return; }
        STA tens
        ASL ASL
        ADC tens                        // x 5
        ASL
        STA tens
        digit();
        if (NC) { return; }
        CLC
        ADC tens
        SEC
    }

    digit()
    {
        LDA [ZP.STR], Y
        SEC
        SBC #'0'
        CMP #10
        if (C) { CLC return; }
        INY
        SEC
    }

    // Prints the time in Clock's fields.
    show()
    {
        LDA Clock.Week
        times3();
        LDY #3
        loop
        {
            LDA days, X
            Print.Char();               // preserves Y; not X
            INC tens
            LDX tens
            DEY
            if (Z) { break; }
        }
        Print.Space();
        LDA Clock.Month
        times3();
        LDY #3
        loop
        {
            LDA months, X
            Print.Char();
            INC tens
            LDX tens
            DEY
            if (Z) { break; }
        }
        Print.Space();
        LDA Clock.Day
        CMP #10
        if (NC)
        {
            Print.Space();
            LDA Clock.Day
            ORA #'0'
            Print.Char();
        }
        else { two(); }
        Print.Space();
        LDA Clock.Hour
        two();
        LDA #':'
        Print.Char();
        LDA Clock.Minute
        two();
        LDA #':'
        Print.Char();
        LDA Clock.Second
        two();
        Print.Space();
        LDA #20
        two();
        LDA Clock.Year
        two();
        Print.NewLine();
    }

    // X and tens = (A - 1) * 3
    times3()
    {
        DEC A
        STA tens
        ASL
        ADC tens
        STA tens
        TAX
    }

    // Prints A (0-99) as two digits.
    two()
    {
        LDX #'0'
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INX
        }
        PHA
        TXA
        Print.Char();
        PLA
        ORA #'0'
        Print.Char();
    }
}

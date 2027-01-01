program Soak
{
    // soak [-r] [passes]: tests the board over and over until a key is pressed (or for a number of
    // passes) and counts the faults. A pass tests, in this order:
    //   cpu     a sum whose answer is known, run here and from a copy in 16 other pages of RAM, 16
    //           different ones each pass, so both RAMs are fetched from
    //   ram     all free memory: two patterns of numbers and their complements, filled, then read
    //   bios    the BIOS's copy in RAM has the checksum it had at the start
    //   card    sectors 0 to 320 (the file system's tables) have the checksums they had at the
    //           start; 32 sectors past the file system are written and read back
    //   serial  the UART's scratch register, and 256 bytes sent to itself (its loopback)
    //   timer   the VIA's interrupt enable register, and timer 2 against a loop of known length
    // No file is written: the file system ends at sector 65534 and soak writes sectors 65536 to
    // 67583 only, when the card has them, with the sector's number read back from the card before
    // each command. -r: the card is only read, and so it is once any fault has been found.
    // The exit status is Failed if there was a fault.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/GPIO"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"

    const string usage     = "usage: soak [-r] [passes]\n";
    const string msgTitle  = "soak: testing until a key is pressed\n";
    const string msgWrites = "card: sectors 65536 to 67583 are written, past the file system\n";
    const string msgSmall  = "card: only read, it has no room past the file system\n";
    const string msgReads  = "card: only read\n";
    const string msgNoCard = "card: does not answer, not tested\n";
    const string msgStop   = "card: only read from now on, there was a fault\n";
    const string msgPass   = "pass ";
    const string msgFaults = "  faults ";
    const string names     = "cpu   ram   bios  card  serialtimer ";      // six each
    const string msgPasses = "soak: passes ";
    const string msgNone   = ", no faults\n";
    const string msgFound  = ", faults:";

    const string msgCpu    = "cpu: wrong answer, run at ";
    const string msgRam    = "ram ";
    const string msgWrote  = ": wrote ";
    const string msgRead   = ", read ";
    const string msgThen   = ", then ";
    const string msgBios   = "bios: its memory";
    const string msgSector = "card: sector ";
    const string msgByte   = " byte ";
    const string msgOnce   = " read wrong, right the second time\n";
    const string msgRight  = ", right the second time\n";
    const string msgWrong  = ", wrong again\n";
    const string msgChange = " has changed\n";
    const string msgFail   = " failed, status ";
    const string msgError  = " error ";
    const string msgNumber = " its number reads back wrong, left alone\n";
    const string msgSerial = "serial: sent ";
    const string msgNothing = ", nothing came back\n";
    const string msgBack   = ", came back ";
    const string msgScratch = "serial: scratch register";
    const string msgEnable = "timer: enable register";
    const string msgTimer  = "timer: counted ";
    const string msgNot    = ", not ";

    const byte passes   = 0x60;         // 4 bytes: the pass being run, from 1
    const byte limit    = 0x64;         // 2 bytes: the passes asked for, 0 for no end
    const byte test     = 0x66;         // the test being run
    const byte shown    = 0x67;         // its faults printed
    const byte total    = 0x68;         // 2 bytes: faults, 65535 at most
    const byte counts   = 0x6A;         // 12 bytes: each test's
    const byte lastMs   = 0x76;         // 4 bytes: the clock's last second, in ms
    const byte seconds  = 0x7A;
    const byte minutes  = 0x7B;
    const byte hours    = 0x7C;         // 2 bytes
    const byte writing  = 0x7E;         // the card is written
    const byte noCard   = 0x7F;

    const byte ptr      = 0x80;         // 2 bytes
    const byte first    = 0x82;         // the first page of the memory tested
    const byte end      = 0x83;         // past its last
    const byte seed     = 0x84;         // the pattern's first number
    const byte mask     = 0x85;         // what each number is EORed with
    const byte flip     = 0x86;         // the pattern is 55 AA 55 AA (or AA 55)
    const byte want     = 0x87;
    const byte got      = 0x88;
    const byte again    = 0x89;
    const byte page     = 0x8A;         // cpu: the page of the copy
    const byte left     = 0x8B;
    const byte buffer   = 0x8C;         // the page of the card's sector buffer (2 pages, then 3 of checksums)
    const byte sums     = 0x8D;         // 2 bytes: where in the checksums
    const byte sum      = 0x8F;         // 2 bytes
    const byte biosSum  = 0x91;         // 2 bytes
    const byte learned  = 0x93;         // the checksums are known
    const byte lba      = 0x94;         // 3 bytes
    const byte spare    = 0x97;         // 2 bytes: this pass's first sector written, from 65536
    const byte command  = 0x99;
    const byte waits    = 0x9A;
    const byte where    = 0x9B;         // 2 bytes: the wrong byte of a sector
    const byte timed    = 0x9D;         // 2 bytes: timer 2's count at the start
    const byte nowTimed = 0x9F;         // 2 bytes
    const byte enabled  = 0xA1;         // the UART's or the VIA's interrupts
    const byte spread   = 0xA2;         // cpu: the next page for a copy
    const byte entry    = 0xA3;         // 2 bytes
    const byte rounds   = 0xA5;
    const byte place    = 0xA6;         // the card: it failed because its number read back wrong
    const byte bits     = 0xA7;         // the card's status bits waited for
    const byte wrong    = 0xA8;         // serial and timer: 1 a wrong value (want, got), 2 nothing came

    const byte k0       = 0xB0;         // the sum's
    const byte k1       = 0xB1;
    const byte k2       = 0xB2;
    const byte k3       = 0xB3;
    const byte kd       = 0xB4;         // decimal
    const byte k4       = 0xB7;
    const byte kp       = 0xB5;         // 2 bytes: points at kt
    const byte kt       = 0xB8;         // 8 bytes

    const byte[] answer = { 0x8A, 0xFE, 0x0F, 0x1B, 0x72 };     // k0 to kd after the sum

    const byte cfError  = 0x01;         // the card's status bits
    const byte cfDrq    = 0x08;
    const byte cfReady  = 0x40;
    const byte cmdRead     = 0x20;
    const byte cmdWrite    = 0x30;
    const byte cmdIdentify = 0xEC;
    const byte cmdFeatures = 0xEF;


    Hopper()
    {
        arguments();
        if (NC)
        {
            LDA #(usage % 256)
            LDX #(usage / 256)
            say();
            fails();
            return;
        }
        setUp();
        if (NC) { return; }             // no memory: the shell says so
        loop
        {
            LDX # passes
            bump();
            LDA passes                  // the LED changes with each pass
            AND #1
            led();
            STZ test
            loop
            {
                STZ shown
                status();
                oneTest();
                Serial.IsAvailable();
                if (C)
                {
                    Serial.WaitForChar();
                    LDA passes          // this pass did not end
                    if (Z)
                    {
                        LDA passes+1
                        if (Z) { DEC passes+2 }
                        DEC passes+1
                    }
                    DEC passes
                    finish();
                    return;
                }
                INC test
                LDA test
                CMP #6
                if (Z) { break; }
            }
            LDA limit
            ORA limit+1
            if (NZ)
            {
                LDA passes
                CMP limit
                if (Z)
                {
                    LDA passes+1
                    CMP limit+1
                    if (Z) { finish(); return; }
                }
            }
        }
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

    // A = 0 or 1: the user LED.
    led()
    {
        TAY
        LDA #0
        JMP GPIO.PinWrite
    }

    // -r and the number of passes. C clear: neither.
    arguments()
    {
        STZ limit
        STZ limit+1
        LDA #1
        STA writing
        STA place                       // the argument's number
        loop
        {
            LDA place
            Args.GetArg();
            if (NC) { SEC return; }
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (NZ) { CLC return; }
                INY
                LDA [ZP.STR], Y
                if (NZ) { CLC return; }
                STZ writing
            }
            else
            {
                number();
                if (NC) { return; }
            }
            INC place
        }
    }

    // limit = the number at STR, 1 to 65535. C clear if it is not one.
    number()
    {
        STZ limit
        STZ limit+1
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            SEC
            SBC #'0'
            CMP #10
            if (C) { CLC return; }
            STA want
            STZ got
            LDX #10                     // limit = limit * 10 + the digit
            loop
            {
                CLC
                LDA want
                ADC limit
                STA want
                LDA got
                ADC limit+1
                STA got
                if (C) { CLC return; }
                DEX
                if (Z) { break; }
            }
            LDA want
            STA limit
            LDA got
            STA limit+1
            INY
        }
        LDA limit
        ORA limit+1
        CMP #1                          // C clear for 0
    }

    // C clear: no memory.
    setUp()
    {
        LDX #(hours + 1 - passes)
        loop
        {
            CPX #(limit - passes)
            if (NZ)
            {
                CPX #(limit + 1 - passes)
                if (NZ) { STZ passes, X }
            }
            DEX
            if (MI) { break; }
        }
        STZ learned
        STZ noCard
        STZ spare
        STZ spare+1
        STZ shown
        Memory.Maximum();
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXH
        INC
        STA buffer                      // whole pages
        STA spread
        CLC
        ADC #5                          // a sector, and the checksums
        STA first
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA end
        LDA first
        STA spread

        LDA #(msgTitle % 256)
        LDX #(msgTitle / 256)
        say();
        LDA #0                          // the LED's pin
        LDY # GPIO.PINMODE.OUTPUT
        GPIO.PinMode();
        sumBios();
        LDA sum
        STA biosSum
        LDA sum+1
        STA biosSum+1
        measure();
        LDA nowTimed
        STA timed
        LDA nowTimed+1
        STA timed+1
        findCard();
        LDX #3
        loop
        {
            LDA ZP.TICK0, X
            STA lastMs, X
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // Is there a card, and has it room past the file system? Says what will be done with it.
    findCard()
    {
        STZ lba
        STZ lba+1
        STZ lba+2
        eightBits();
        LDA # cmdIdentify
        start();
        if (NC)
        {
            LDA #1
            STA noCard
            LDA #(msgNoCard % 256)
            LDX #(msgNoCard / 256)
            say();
            LDX # total                 // a fault: there is no running this program without one
            bump();
            LDX #(counts + 6)
            JMP bump
        }
        take();
        LDA writing
        if (Z)
        {
            LDA #(msgReads % 256)
            LDX #(msgReads / 256)
            JMP say
        }
        // words 60 and 61: the card's sectors, 67584 (0x10800) or more
        LDA buffer
        STA ptr+1
        STZ ptr
        LDY #121
        LDA [ptr], Y
        CMP #0x08
        LDY #122
        LDA [ptr], Y
        SBC #1
        INY
        LDA [ptr], Y
        SBC #0
        if (NC)
        {
            STZ writing
            LDA #(msgSmall % 256)
            LDX #(msgSmall / 256)
            JMP say
        }
        LDA #(msgWrites % 256)
        LDX #(msgWrites / 256)
        JMP say
    }

    // ---- the line that shows what is going on, and the faults ----

    // "pass 12  0:03:25  faults 0  ram", over the last one
    status()
    {
        clock();
        LDA #0x0D
        Print.Char();
        LDA #(msgPass % 256)
        LDX #(msgPass / 256)
        say();
        printPasses();
        Print.Space();
        Print.Space();
        printTime();
        LDA #(msgFaults % 256)
        LDX #(msgFaults / 256)
        say();
        LDA total
        LDX total+1
        decimal();
        Print.Space();
        Print.Space();
        LDA test                        // its name, six characters
        ASL
        CLC
        ADC test
        ASL
        TAY
        LDA #6
        STA left
        loop
        {
            LDA names, Y
            Print.Char();
            INY
            DEC left
            if (Z) { break; }
        }
    }

    printPasses()
    {
        LDX #3
        loop
        {
            LDA passes, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        JMP Long.Print
    }

    // Prints X:A in decimal.
    decimal()
    {
        STA ZP.TOP0
        STX ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        JMP Long.Print
    }

    // Hours, minutes and seconds brought up to the millisecond counter.
    clock()
    {
        loop
        {
            Time.Millis();
            SEC                         // TOP = now - lastMs
            LDX #0xFC
            loop
            {
                LDA ZP.TOP0 + 4, X
                SBC lastMs + 4, X
                STA ZP.TOP0 + 4, X
                INX
                if (Z) { break; }
            }
            LDA ZP.TOP2
            ORA ZP.TOP3
            if (Z)
            {
                LDA ZP.TOP0
                CMP #(1000 % 256)
                LDA ZP.TOP1
                SBC #(1000 / 256)
                if (NC) { return; }
            }
            CLC
            LDA lastMs
            ADC #(1000 % 256)
            STA lastMs
            LDA lastMs+1
            ADC #(1000 / 256)
            STA lastMs+1
            if (C)
            {
                INC lastMs+2
                if (Z) { INC lastMs+3 }
            }
            INC seconds
            LDA seconds
            CMP #60
            if (Z)
            {
                STZ seconds
                INC minutes
                LDA minutes
                CMP #60
                if (Z)
                {
                    STZ minutes
                    INC hours
                    if (Z) { INC hours+1 }
                }
            }
        }
    }

    // "0:03:25"
    printTime()
    {
        LDA hours
        LDX hours+1
        decimal();
        LDA minutes
        two();
        LDA seconds
        two();
    }

    // ":05"
    two()
    {
        PHA
        LDA #':'
        Print.Char();
        PLA
        LDY #('0' - 1)
        SEC
        loop
        {
            INY
            SBC #10
            if (NC) { break; }
        }
        ADC #(10 + '0')
        PHA
        TYA
        Print.Char();
        PLA
        JMP Print.Char
    }

    // One more in the word at X in zero page (passes: 4 bytes), 65535 at most but for passes.
    bump()
    {
        INC 0x00, X
        if (NZ) { return; }
        INC 0x01, X
        if (NZ) { return; }
        CPX # passes
        if (Z)
        {
            INC passes+2
            if (Z) { INC passes+3 }
            return;
        }
        DEC 0x00, X
        DEC 0x01, X
    }

    // Counts a fault. C set: print it (the first three of a test), on a line of its own.
    fault()
    {
        LDX # total
        bump();
        LDA test
        ASL
        ADC # counts
        TAX
        bump();
        LDA shown
        CMP #3
        if (C) { CLC return; }
        INC shown
        CMP #0
        if (Z) { Print.NewLine(); }
        SEC
    }

    // ": wrote xx, read xx"
    wroteRead()
    {
        LDA #(msgWrote % 256)
        LDX #(msgWrote / 256)
        say();
        LDA want
        Print.Hex();
        LDA #(msgRead % 256)
        LDX #(msgRead / 256)
        say();
        LDA got
        JMP Print.Hex
    }

    // The end: what was done, and the faults of each test that had any.
    finish()
    {
        LDA shown
        if (Z) { Print.NewLine(); }
        LDA #0
        led();
        clock();
        LDA #(msgPasses % 256)
        LDX #(msgPasses / 256)
        say();
        printPasses();
        LDA #','
        Print.Char();
        Print.Space();
        printTime();
        LDA total
        ORA total+1
        if (Z)
        {
            LDA #(msgNone % 256)
            LDX #(msgNone / 256)
            JMP say
        }
        fails();
        LDA #(msgFound % 256)
        LDX #(msgFound / 256)
        say();
        STZ test
        loop
        {
            LDA test
            ASL
            TAX
            LDA counts, X
            ORA counts+1, X
            if (NZ)
            {
                Print.Space();
                LDA test
                ASL
                CLC
                ADC test
                ASL
                TAY
                LDA #6
                STA left
                loop
                {
                    LDA names, Y
                    CMP #' '
                    if (Z) { break; }
                    Print.Char();
                    INY
                    DEC left
                    if (Z) { break; }
                }
                Print.Space();
                LDA test
                ASL
                TAY
                LDX counts+1, Y
                LDA counts, Y
                decimal();
            }
            INC test
            LDA test
            CMP #6
            if (Z) { break; }
        }
        JMP Print.NewLine
    }

    oneTest()
    {
        LDA test
        if (Z) { JMP cpu }
        DEC
        if (Z) { JMP ram }
        DEC
        if (Z) { JMP bios }
        DEC
        if (Z) { JMP card }
        DEC
        if (Z) { JMP serial }
        JMP timer
    }

    // ---- cpu ----

    cpu()
    {
        LDA #16
        STA left
        kernel();                       // here
        LDA #(kernel / 256)
        STA page
        right();
        loop
        {
            LDA spread                  // and in 16 other pages, 13 apart
            STA page
            CLC
            ADC #13
            if (NC) { CMP end }
            if (C)
            {
                SBC end                 // round again
                CLC
                ADC first
            }
            STA spread
            LDA page
            STA entry+1
            STZ entry
            LDA #(kernel % 256)
            STA ptr
            LDA #(kernel / 256)
            STA ptr+1
            LDY #0
            loop
            {
                LDA [ptr], Y
                STA [entry], Y
                INY
                if (Z) { break; }
            }
            LDA #8
            STA rounds
            loop
            {
                away();
                right();
                DEC rounds
                if (Z) { break; }
            }
            DEC left
            if (Z) { break; }
        }
    }

    away()
    {
        JMP [entry]
    }

    // Are k0 to kd the answer?
    right()
    {
        LDX #4
        loop
        {
            LDA k0, X
            CMP answer, X
            if (NZ) { break; }
            DEX
            if (MI) { return; }
        }
        fault();
        if (NC) { return; }
        LDA #(msgCpu % 256)
        LDX #(msgCpu / 256)
        say();
        LDA page
        Print.Hex();
        LDA page
        CMP #(kernel / 256)
        if (Z) { LDA #(kernel % 256) }
        else { LDA #0 }
        Print.Hex();
        JMP Print.NewLine
    }

    // The sum: 256 rounds of everything the CPU does with numbers, decimal too. It must run
    // wherever it is copied (one page, branches only).
    kernel() noopt
    {
        LDA #0x5A
        STA k0
        LDA #0xC3
        STA k1
        LDA #0x17
        STA k2
        STA k3
        STZ kd
        LDX #7
table:
        TXA
        ASL A
        ORA #0x50
        STA kt, X
        DEX
        BPL table
        LDA # kt
        STA kp
        STZ kp+1
        LDX #0
        CLC
mix:
        TXA
        ADC k0
        STA k0
        ROL k1
        EOR k1
        SBC k2
        STA k2
        PHA
        TXA
        AND #7
        TAY
        LDA [kp], Y
        ROR A
        ADC k2
        STA [kp], Y
        EOR k3
        STA k3
        LDA k0
        STA k4
        LDA #0x0F
        TSB k4
        ROR A
        TRB k4
        LDA k4
        EOR k3
        CMP #0x80                       // round, so no bit is lost
        ROL A
        STA k3
        PLA
        CMP k1
        INC k1
        DEC k2
        BVC flat
        INC k0
flat:
        PHX
        PHY
        PLX                             // X and Y change places
        PLY
        EOR k2
        ADC kt, X
        LSR A
        EOR k0
        STA k0
        LDA k3
        ADC #0                          // the bit shifted out
        STA k3
        TYA
        TAX
        SED
        CLC
        LDA kd
        ADC #0x37
        STA kd
        CLD
        INX
        BNE mix
        LDX #7
fold:
        LDA k3
        ADC kt, X
        ROL A
        STA k3
        DEX
        BPL fold
        RTS
    }

    // ---- ram ----

    ram()
    {
        LDA passes                      // each pass starts the numbers elsewhere; never at 0
        if (Z) { INC }
        STA seed
        STZ flip
        STZ mask
        pattern();
        DEC mask                        // the complement: each bit has now been both
        pattern();
        STZ mask
        LDA #0x55                       // and the data bus turned over at every byte
        STA seed
        STA flip
        pattern();
        LDA #0xAA
        STA seed
        pattern();
    }

    pattern()
    {
        LDA first
        STA ptr+1
        STZ ptr
        LDX seed
        loop
        {
            fillPage();
            INC ptr+1
            LDA ptr+1
            CMP end
            if (Z) { break; }
        }
        LDA first
        STA ptr+1
        LDX seed
        loop
        {
            checkPage();
            INC ptr+1
            LDA ptr+1
            CMP end
            if (Z) { break; }
        }
    }

    // The numbers go round every 255 and a page is 256, so each page's differ from the next ones'
    fillPage()
    {
        LDY #0
        LDA flip
        if (NZ)
        {
            TXA
            loop
            {
                STA [ptr], Y
                EOR #0xFF
                INY
                STA [ptr], Y
                EOR #0xFF
                INY
                if (Z) { break; }
            }
            return;
        }
        loop
        {
            TXA
            EOR mask
            STA [ptr], Y
            TXA
            ASL A
            if (C) { EOR #0x1D }
            TAX
            INY
            if (Z) { break; }
        }
    }

    checkPage()
    {
        LDY #0
        loop
        {
            TXA
            EOR mask
            EOR [ptr], Y
            if (NZ) { bad(); }
            LDA flip
            if (NZ)
            {
                TXA
                EOR #0xFF
            }
            else
            {
                TXA
                ASL A
                if (C) { EOR #0x1D }
            }
            TAX
            INY
            if (Z) { break; }
        }
    }

    // A = the bits that differ, at [ptr], Y. Keeps X and Y.
    bad()
    {
        STA got
        TXA
        EOR mask
        STA want
        EOR got
        STA got
        LDA [ptr], Y                    // the second time
        STA again
        PHX
        PHY
        fault();
        if (C)
        {
            LDA #(msgRam % 256)
            LDX #(msgRam / 256)
            say();
            LDA ptr+1
            Print.Hex();
            PLA
            PHA
            Print.Hex();
            wroteRead();
            LDA #(msgThen % 256)
            LDX #(msgThen / 256)
            say();
            LDA again
            Print.Hex();
            Print.NewLine();
        }
        PLY
        PLX
    }

    // ---- bios ----

    // sum = the checksum of 0xE020 to 0xFFFF (0xE000 to 0xE01F are the v3 board's cards)
    sumBios()
    {
        STZ sum
        STZ sum+1
        STZ ptr
        LDA #0xE0
        STA ptr+1
        LDY #0x20
        loop
        {
            addPage();
            INC ptr+1
            if (Z) { break; }
        }
    }

    // Adds [ptr], Y to the page's end to sum; Y = 0 after.
    addPage()
    {
        loop
        {
            CLC
            LDA sum
            ADC [ptr], Y
            STA sum
            ADC sum+1
            STA sum+1
            INY
            if (Z) { break; }
        }
    }

    bios()
    {
        sumBios();
        sameBios();
        if (Z) { return; }
        sumBios();
        fault();
        if (NC) { return; }
        LDA #(msgBios % 256)
        LDX #(msgBios / 256)
        say();
        sameBios();
        onceOrChanged();
        LDA sum                         // (a change counts once)
        STA biosSum
        LDA sum+1
        STA biosSum+1
    }

    // Z set if sum is biosSum
    sameBios()
    {
        LDA sum
        CMP biosSum
        if (Z)
        {
            LDA sum+1
            CMP biosSum+1
        }
    }

    // Z set: it was right the second time; clear: it has changed.
    onceOrChanged()
    {
        if (Z)
        {
            LDA #(msgOnce % 256)
            LDX #(msgOnce / 256)
        }
        else
        {
            LDA #(msgChange % 256)
            LDX #(msgChange / 256)
        }
        JMP say
    }

    // ---- card ----

    card()
    {
        LDA noCard
        if (NZ) { return; }
        LDA writing
        if (NZ)
        {
            LDA total
            ORA total+1
            if (NZ)
            {
                STZ writing
                Print.NewLine();
                INC shown
                LDA #(msgStop % 256)
                LDX #(msgStop / 256)
                say();
            }
        }
        eightBits();
        LDA learned
        if (Z)
        {
            area();
            if (NC) { return; }
            INC learned
        }
        area();
        if (NC) { return; }
        LDA writing
        if (Z) { return; }
        spares();
    }

    // Sectors 0 to 320: their checksums kept (learned = 0), or compared. C clear: the card failed.
    area()
    {
        STZ lba
        STZ lba+1
        STZ lba+2
        STZ sums
        LDA buffer
        INC
        INC
        STA sums+1
        loop
        {
            sumSector();
            if (NC) { return; }
            LDA learned
            if (NZ)
            {
                sameSum();
                if (NZ)
                {
                    sumSector();
                    if (NC) { return; }
                    fault();
                    if (C)
                    {
                        sector();
                        sameSum();
                        onceOrChanged();
                    }
                }
            }
            LDA sum                     // (a changed one counts once)
            STA [sums]
            LDY #1
            LDA sum+1
            STA [sums], Y
            CLC
            LDA sums
            ADC #2
            STA sums
            if (C) { INC sums+1 }
            INC lba
            if (Z) { INC lba+1 }
            LDA lba+1
            if (NZ)
            {
                LDA lba
                CMP #(321 - 256)
                if (Z) { break; }
            }
        }
        SEC
    }

    sameSum()
    {
        LDA [sums]
        CMP sum
        if (Z)
        {
            LDY #1
            LDA [sums], Y
            CMP sum+1
        }
    }

    sumSector()
    {
        readSector();
        if (NC) { return; }
        STZ sum
        STZ sum+1
        STZ ptr
        LDA buffer
        STA ptr+1
        LDY #0
        addPage();
        INC ptr+1
        addPage();
        SEC
    }

    // "card: sector 65540"
    sector()
    {
        LDA #(msgSector % 256)
        LDX #(msgSector / 256)
        say();
        LDA lba
        LDX lba+1
        STA ZP.TOP0
        STX ZP.TOP1
        LDA lba+2
        STA ZP.TOP2
        STZ ZP.TOP3
        JMP Long.Print
    }

    // The sector at spare + left
    spareSector()
    {
        CLC
        LDA spare
        ADC left
        STA lba
        LDA spare+1
        STA lba+1
        LDA #1
        STA lba+2
    }

    // 32 sectors written, then read back. The next pass takes the next 32 of the 2048.
    spares()
    {
        STZ left
        loop
        {
            spareSector();
            firstNumber();
            LDA buffer
            STA ptr+1
            STZ ptr
            STZ mask
            STZ flip
            fillPage();
            INC ptr+1
            fillPage();
            writeSector();
            if (NC) { return; }
            INC left
            LDA left
            CMP #32
            if (Z) { break; }
        }
        STZ left
        loop
        {
            spareSector();
            readSector();
            if (NC) { return; }
            compareSector();
            if (NC)
            {
                LDA got
                STA again
                LDA want
                PHA
                LDA where
                PHA
                LDA where+1
                PHA
                readSector();
                if (NC) { PLA PLA PLA return; }
                compareSector();        // the second time: C set if right
                PLA
                STA where+1
                PLA
                STA where
                PLA
                STA want
                LDA again
                STA got
                ROR again               // bit 7: right the second time
                fault();
                if (C)
                {
                    sector();
                    LDA #(msgByte % 256)
                    LDX #(msgByte / 256)
                    say();
                    LDA where
                    LDX where+1
                    decimal();
                    wroteRead();
                    ASL again
                    if (C)
                    {
                        LDA #(msgRight % 256)
                        LDX #(msgRight / 256)
                    }
                    else
                    {
                        LDA #(msgWrong % 256)
                        LDX #(msgWrong / 256)
                    }
                    say();
                }
            }
            INC left
            LDA left
            CMP #32
            if (Z) { break; }
        }
        CLC
        LDA spare
        ADC #32
        STA spare
        if (C)
        {
            LDA spare+1
            INC
            AND #7
            STA spare+1
        }
    }

    // X = the first number of sector lba in this pass
    firstNumber()
    {
        LDA passes
        EOR lba
        if (Z) { INC }
        TAX
    }

    // The buffer against the numbers written. C set: the same; clear: where, want, got.
    compareSector()
    {
        LDA buffer
        STA ptr+1
        STZ ptr
        firstNumber();
        LDY #0
        loop
        {
            TXA
            EOR [ptr], Y
            if (NZ)
            {
                LDA [ptr], Y
                STA got
                STX want
                STY where
                SEC
                LDA ptr+1
                SBC buffer
                STA where+1
                CLC
                return;
            }
            TXA
            ASL A
            if (C) { EOR #0x1D }
            TAX
            INY
            if (Z)
            {
                LDA ptr+1
                CMP buffer
                if (NZ) { SEC return; }
                INC ptr+1
            }
        }
    }

    // SET FEATURES: 8-bit transfers, in case the card was reset
    eightBits()
    {
        LDA # cfReady
        waitFor();
        LDA #0xE0
        STA ZP.CFDEVICE
        LDA #1
        STA ZP.CFFEATURE
        LDA # cmdFeatures
        STA ZP.CFCOMMAND
        LDA #0
        JMP waitFor
    }

    // A = the status bits that must be set (0: none), the card not busy. C set; clear after
    // about 2 s or, but for cfReady (the last command's error is still there), on its error bit.
    waitFor()
    {
        STA bits
        LDA #46
        STA waits
        LDX #0
        LDY #0
        loop
        {
            LDA ZP.CFSTATUS
            if (PL)
            {
                BIT bits                // V: cfReady
                if (NV)
                {
                    LSR A
                    if (C) { CLC return; }
                }
                LDA ZP.CFSTATUS
                AND bits
                CMP bits
                if (Z) { SEC return; }
            }
            DEX
            if (Z)
            {
                DEY
                if (Z)
                {
                    DEC waits
                    if (Z) { CLC return; }
                }
            }
        }
    }

    // A = a command for the sector lba. Its number is read back first: a wrong one is never
    // used. C set: the card wants the data, or has it.
    start()
    {
        STA command
        STZ place
        LDA # cfReady
        waitFor();
        if (NC) { return; }
        LDA #1
        STA ZP.CFCOUNT
        LDA lba
        STA ZP.CFLBA0
        LDA lba+1
        STA ZP.CFLBA1
        LDA lba+2
        STA ZP.CFLBA2
        LDA #0xE0
        STA ZP.CFDEVICE
        LDX #3
        loop
        {
            LDA ZP.CFCOUNT, X           // the count, then the number's three bytes
            CPX #0
            if (Z) { EOR #1 }
            else { EOR lba - 1, X }
            if (NZ) { break; }
            DEX
            if (MI)
            {
                LDA ZP.CFDEVICE
                EOR #0xE0
                break;
            }
        }
        if (NZ)
        {
            INC place
            CLC
            return;
        }
        LDA command
        STA ZP.CFCOMMAND
        LDA # cfDrq
        JMP waitFor
    }

    // Sector lba into the buffer. C clear: it failed, and that has been said.
    readSector()
    {
        LDA # cmdRead
        start();
        if (NC) { JMP cardFault }
        take();
        SEC
    }

    // 512 bytes from the card to the buffer, four at a time
    take()
    {
        LDA buffer
        STA ptr+1
        STZ ptr
        LDX #2
        LDY #0
        loop
        {
            LDA ZP.CFDATA
            STA [ptr], Y
            INY
            LDA ZP.CFDATA
            STA [ptr], Y
            INY
            LDA ZP.CFDATA
            STA [ptr], Y
            INY
            LDA ZP.CFDATA
            STA [ptr], Y
            INY
            if (Z)
            {
                INC ptr+1
                DEX
                if (Z) { return; }
            }
        }
    }

    // The buffer to sector lba. C clear: it failed, and that has been said.
    writeSector()
    {
        LDA lba+2                       // never the file system
        if (Z) { CLC return; }
        LDA # cmdWrite
        start();
        if (NC) { JMP cardFault }
        LDA buffer
        STA ptr+1
        STZ ptr
        LDX #2
        LDY #0
        loop
        {
            LDA [ptr], Y
            STA ZP.CFDATA
            INY
            LDA [ptr], Y
            STA ZP.CFDATA
            INY
            LDA [ptr], Y
            STA ZP.CFDATA
            INY
            LDA [ptr], Y
            STA ZP.CFDATA
            INY
            if (Z)
            {
                INC ptr+1
                DEX
                if (Z) { break; }
            }
        }
        LDA #0
        waitFor();                      // the card writes it
        if (NC) { JMP cardFault }
    }

    // C clear after.
    cardFault()
    {
        LDA ZP.CFSTATUS
        STA want
        LDA ZP.CFERROR
        STA got
        fault();
        if (C)
        {
            sector();
            LDA place
            if (NZ)
            {
                LDA #(msgNumber % 256)
                LDX #(msgNumber / 256)
                say();
            }
            else
            {
                LDA #(msgFail % 256)
                LDX #(msgFail / 256)
                say();
                LDA want
                Print.Hex();
                LDA #(msgError % 256)
                LDX #(msgError / 256)
                say();
                LDA got
                Print.Hex();
                Print.NewLine();
            }
        }
        CLC
    }

    // ---- serial ----

    serial()
    {
        LDX #0                          // every value in the scratch register
        loop
        {
            STX ZP.UARTSCR
            TXA
            EOR #0xFF                   // and the bus turned over
            EOR ZP.UARTSCR
            INC
            if (NZ)
            {
                DEC
                EOR #0xFF
                STX want
                EOR want
                STA got
                PHX
                fault();
                if (C)
                {
                    LDA #(msgScratch % 256)
                    LDX #(msgScratch / 256)
                    say();
                    wroteRead();
                    Print.NewLine();
                }
                PLX
            }
            INX
            if (Z) { break; }
        }
        loopback();                     // nothing can be printed until it is over
        LDA wrong
        if (Z) { return; }
        fault();
        if (NC) { return; }
        LDA #(msgSerial % 256)
        LDX #(msgSerial / 256)
        say();
        LDA want
        Print.Hex();
        LDA wrong
        LSR A
        if (NC)
        {
            LDA #(msgNothing % 256)
            LDX #(msgNothing / 256)
            JMP say
        }
        LDA #(msgBack % 256)
        LDX #(msgBack / 256)
        say();
        LDA got
        Print.Hex();
        JMP Print.NewLine
    }

    // 256 bytes through the UART's own loopback, 8 at a time: what the UART sends it receives,
    // and the line stays idle. wrong: 0 all came back, 1 one differed, 2 one did not come.
    loopback()
    {
        STZ wrong
        loop
        {
            if (BBS6, ZP.UARTLSR) { break; }    // all that was printed has gone
        }
        LDA #0x01                       // RTS off, and 3 ms for the last keys to come in
        STA ZP.UARTMCR
        LDX #4
        loop
        {
            LDA ZP.TICK0
            loop
            {
                CMP ZP.TICK0
                if (NZ) { break; }
            }
            DEX
            if (Z) { break; }
        }
        SEI
        LDA ZP.UARTIER
        STA enabled
        STZ ZP.UARTIER
        LDA #0x10
        STA ZP.UARTMCR
        LDA #0x07
        STA ZP.UARTFCR
        LDX #0
        loop
        {
            SEI                         // the BIOS's interrupt would take what comes back
            LDY #8
            loop
            {
                STX ZP.UARTDATA
                INX
                DEY
                if (Z) { break; }
            }
            TXA
            SEC
            SBC #8
            STA want
            loop
            {
                LDA #0
                LDY #0
                loop
                {
                    if (BBS0, ZP.UARTLSR) { SEC break; }
                    INY
                    if (Z)
                    {
                        INC
                        if (Z) { CLC break; }
                    }
                }
                if (NC) { LDA #2 STA wrong break; }
                LDA ZP.UARTDATA
                CMP want
                if (NZ) { STA got LDA #1 STA wrong break; }
                INC want
                CPX want
                if (Z) { break; }
            }
            LDA wrong
            if (NZ) { break; }
            CLI
            CPX #0
            if (Z) { break; }
        }
        SEI
        LDA #0x07
        STA ZP.UARTFCR
        LDA #0x23                       // as the BIOS has it
        STA ZP.UARTMCR
        LDA enabled
        STA ZP.UARTIER
        CLI
    }

    // ---- timer ----

    timer()
    {
        STZ wrong
        SEI
        LDA ZP.IER
        STA enabled
        LDX #0x80
        loop
        {
            LDA #0x7F
            STA ZP.IER                  // all off, then those of X on
            STX ZP.IER
            CPX ZP.IER
            if (NZ)
            {
                LDA ZP.IER
                STA got
                STX want
                INC wrong
            }
            INX
            if (Z) { break; }
        }
        LDA #0x7F
        STA ZP.IER
        LDA enabled
        STA ZP.IER
        CLI
        LDA wrong
        if (NZ)
        {
            fault();
            if (C)
            {
                LDA #(msgEnable % 256)
                LDX #(msgEnable / 256)
                say();
                wroteRead();
                Print.NewLine();
            }
        }
        measure();
        SEC                             // within 4 of the first count
        LDA nowTimed
        SBC timed
        TAX
        LDA nowTimed+1
        SBC timed+1
        TAY
        TXA
        CLC
        ADC #4
        TAX
        TYA
        ADC #0
        if (Z)
        {
            CPX #9
            if (NC) { return; }
        }
        fault();
        if (C)
        {
            LDA #(msgTimer % 256)
            LDX #(msgTimer / 256)
            say();
            LDA nowTimed
            LDX nowTimed+1
            decimal();
            LDA #(msgNot % 256)
            LDX #(msgNot / 256)
            say();
            LDA timed
            LDX timed+1
            decimal();
            Print.NewLine();
        }
        LDA nowTimed
        STA timed
        LDA nowTimed+1
        STA timed+1
    }

    // nowTimed = the cycles timer 2 counts through a loop of about 3,000
    measure()
    {
        SEI
        LDA #0xFF
        STA ZP.T2CL
        STA ZP.T2CH
        LDX #0
        loop
        {
            PHA
            PLA
            DEX
            if (Z) { break; }
        }
        LDA ZP.T2CL
        LDX ZP.T2CH
        CLI
        EOR #0xFF
        STA nowTimed
        TXA
        EOR #0xFF
        STA nowTimed+1
    }
}

program Cmp
{
    // cmp [-s] [-l] a b: compares two files byte by byte, as Ken's cmp. Prints nothing when they
    // are the same, "a b differ: char 5, line 2" at the first byte that differs (both counted from
    // 1), or "EOF on a" when a is the start of b (and so on). -l: every byte that differs, a line
    // each: its number, 5 wide, then the two bytes in octal ("   12 141 142"). -s: nothing
    // printed for a difference, only the exit status. The exit status (Address.ExitStatus) is 0
    // when they are the same, Failed when they differ or a file cannot be read. One file can be
    // open at a time, so the first file is read into RAM: it can be up to about 50K.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Report"
    uses "../System/Stream"

    const byte aL     = 0x60;           // the paths
    const byte aH     = 0x61;
    const byte bL     = 0x62;
    const byte bH     = 0x63;
    const byte dataL  = 0x64;           // a, in RAM
    const byte dataH  = 0x65;
    const byte endL   = 0x66;           // past its end
    const byte endH   = 0x67;
    const byte posL   = 0x68;           // the byte of a being compared
    const byte posH   = 0x69;
    const byte charL  = 0x6A;           // its number (from 1)
    const byte charH  = 0x6B;
    const byte lineL  = 0x6C;           // its line (from 1)
    const byte lineH  = 0x6D;
    const byte all    = 0x6E;           // -l
    const byte first  = 0x6F;           // the index of a
    const byte quiet  = 0x70;           // -s
    const byte bad    = 0x71;           // they differ, or one cannot be read

    const string differ = " differ: char ";
    const string line   = ", line ";
    const string eofOn  = "EOF on ";

    const byte[] tensL = { 10, 100, 0xE8, 0x10 };
    const byte[] tensH = { 0,  0,   0x03, 0x27 };

    Hopper()
    {
        STZ bad
        compare();
        LDA bad
        if (NZ)
        {
            LDA # BIOSInterface.Failed  // the exit status
            STA ZP.LastError
        }
    }

    compare()
    {
        STZ all
        STZ quiet
        LDA #1
        STA first
        loop                            // -s -l, or together (-sl)
        {
            LDA first
            Args.GetArg();
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'-'
            if (NZ) { break; }
            LDY #1
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                LDX #1
                CMP #'l'
                if (Z) { STX all }
                CMP #'s'
                if (Z) { STX quiet }
                INY
            }
            INC first
        }
        LDA first
        INC
        Args.GetArg();
        if (NC)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        LDA ZP.STRL
        STA bL
        LDA ZP.STRH
        STA bH
        LDA first
        Args.GetArg();
        LDA ZP.STRL
        STA aL
        LDA ZP.STRH
        STA aH
        // a into RAM
        Memory.Maximum();
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA dataL
        STA posL
        LDA ZP.IDXH
        STA dataH
        STA posH
        setA();
        LDA # File.FileType.Any
        File.Load();                    // ACC = its length
        if (NC) { setA(); report(); return; }
        CLC
        LDA dataL
        ADC ZP.ACCL
        STA endL
        LDA dataH
        ADC ZP.ACCH
        STA endH
        // b through the stream
        setB();
        Stream.Open();
        if (NC) { setB(); report(); return; }
        LDA #1
        STA charL
        STA lineL
        STZ charH
        STZ lineH
        loop
        {
            Stream.Next();
            if (NC)                     // b has ended
            {
                LDA ZP.LastError
                if (NZ) { setB(); report(); return; }
                atEnd();
                if (Z) { return; }      // so has a: the same
                setB();
                eof();
                return;
            }
            PHA
            atEnd();
            if (Z)                      // a has ended
            {
                PLA
                setA();
                eof();
                return;
            }
            PLA
            CMP [posL]
            if (NZ)
            {
                LDX #1
                STX bad
                LDX quiet
                if (NZ) { return; }
                LDX all
                if (Z) { differs(); return; }
                PHA
                listOne();
                PLA
            }
            CMP #0x0A
            if (Z)
            {
                INC lineL
                if (Z) { INC lineH }
            }
            INC charL
            if (Z) { INC charH }
            INC posL
            if (Z) { INC posH }
        }
    }

    // Z set if pos is at a's end
    atEnd()
    {
        LDA posL
        CMP endL
        if (Z)
        {
            LDA posH
            CMP endH
        }
    }

    // "a b differ: char 5, line 2"
    differs()
    {
        setA();
        Print.String();
        Print.Space();
        setB();
        Print.String();
        LDA #(differ % 256)
        STA ZP.STRL
        LDA #(differ / 256)
        STA ZP.STRH
        Print.String();
        LDA charL
        LDX charH
        number();
        LDA #(line % 256)
        STA ZP.STRL
        LDA #(line / 256)
        STA ZP.STRH
        Print.String();
        LDA lineL
        LDX lineH
        number();
        Print.NewLine();
    }

    // -l: "   12 141 142" (A = b's byte)
    listOne()
    {
        PHA
        LDY #4                          // the number, 5 wide
        LDX #0
        loop
        {
            LDA charL
            CMP tensL, X
            LDA charH
            SBC tensH, X
            if (NC) { break; }
            DEY
            INX
            CPX #4
            if (Z) { break; }
        }
        Print.Spaces();
        LDA charL
        LDX charH
        number();
        LDA [posL]
        octal();
        PLA
        octal();
        Print.NewLine();
    }

    // " ooo": A in octal, 3 wide
    octal()
    {
        PHA
        Print.Space();
        PLA
        PHA
        LSR
        LSR
        LSR
        PHA
        LSR
        LSR
        LSR                             // the first digit
        if (Z) { Print.Space(); }
        else { ORA #'0' Print.Char(); }
        PLA
        AND #7                          // the second
        TAX
        PLA
        PHA
        CMP #8
        if (NC) { Print.Space(); }
        else { TXA ORA #'0' Print.Char(); }
        PLA
        AND #7
        ORA #'0'
        Print.Char();
    }

    // "EOF on path" (STR = the path)
    eof()
    {
        LDA #1
        STA bad
        LDA quiet
        if (NZ) { return; }
        LDA ZP.STRH
        PHA
        LDA ZP.STRL
        PHA
        LDA #(eofOn % 256)
        STA ZP.STRL
        LDA #(eofOn / 256)
        STA ZP.STRH
        Print.String();
        PLA
        STA ZP.STRL
        PLA
        STA ZP.STRH
        Print.String();
        Print.NewLine();
    }

    // prints X:A
    number()
    {
        STA ZP.TOP0
        STX ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
    }

    // STR = the path
    report()
    {
        LDA ZP.LastError
        Report.Error();
        LDA #1
        STA bad
    }

    setA()
    {
        LDA aL
        STA ZP.STRL
        LDA aH
        STA ZP.STRH
    }

    setB()
    {
        LDA bL
        STA ZP.STRL
        LDA bH
        STA ZP.STRH
    }
}

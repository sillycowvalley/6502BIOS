program Tail
{
    // tail [-n count] path...: prints the last lines of each file (10 unless -n says; -5 is
    // -n 5), as Ken's tail. With several files each starts with "==> path <==". There is no
    // standard input: a file must be named. Each file is read twice: once to count its lines,
    // then to print the last ones.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Report"
    uses "../System/Stream"
    uses "../System/Decimal"

    const byte index  = 0x60;
    const byte countL = 0x61;
    const byte countH = 0x62;
    const byte files  = 0x63;
    const byte argL   = 0x64;
    const byte argH   = 0x65;
    const byte skip0  = 0x66;           // lines: then the lines to skip (24 bits)
    const byte skip1  = 0x67;
    const byte skip2  = 0x68;
    const byte last   = 0x69;           // the last byte

    Hopper()
    {
        LDA #10
        STA countL
        STZ countH
        STZ Stream.Shown
        LDA #1
        STA index
        loop                            // -n count, or -count
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'-'
            if (NZ) { break; }
            INC index
            LDY #1
            LDA [ZP.STR], Y
            CMP #'n'
            if (Z)
            {
                LDA index
                INC index
                Args.GetArg();
                if (NC) { break; }
            }
            else
            {
                INC ZP.STRL
                if (Z) { INC ZP.STRH }
            }
            Decimal.Parse();
            if (NC)
            {
                LDA # Report.NotANumber
                Report.Error();
                return;
            }
            LDA ZP.ACCL
            STA countL
            LDA ZP.ACCH
            STA countH
        }
        Args.Count();
        SEC
        SBC index
        STA files
        if (Z)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA ZP.STRL
            STA argL
            LDA ZP.STRH
            STA argH
            tailOne();
            INC index
        }
    }

    tailOne()
    {
        // count the lines (a last one without a newline counts)
        setArg();
        Stream.Open();
        if (NC) { report(); return; }
        LDA files
        CMP #2
        if (C)                          // several: "==> path <=="
        {
            setArg();
            Stream.Header();
        }
        STZ skip0
        STZ skip1
        STZ skip2
        LDA #0x0A
        STA last
        loop
        {
            Stream.Next();
            if (NC) { break; }
            STA last
            CMP #0x0A
            if (Z) { inc(); }
        }
        LDA ZP.LastError
        if (NZ) { report(); return; }
        LDA last
        CMP #0x0A
        if (NZ) { inc(); }
        // skip all but the last count
        SEC
        LDA skip0
        SBC countL
        STA skip0
        LDA skip1
        SBC countH
        STA skip1
        LDA skip2
        SBC #0
        STA skip2
        if (NC)                         // fewer lines than that: all of them
        {
            STZ skip0
            STZ skip1
            STZ skip2
        }
        setArg();
        Stream.Open();
        if (NC) { report(); return; }
        loop
        {
            LDA skip0
            ORA skip1
            ORA skip2
            if (Z) { break; }
            Stream.Next();
            if (NC) { break; }
            CMP #0x0A
            if (Z)
            {
                LDA skip0
                if (Z)
                {
                    LDA skip1
                    if (Z) { DEC skip2 }
                    DEC skip1
                }
                DEC skip0
            }
        }
        loop
        {
            Stream.Next();
            if (NC) { break; }
            Print.Char();
        }
        LDA ZP.LastError
        if (NZ) { report(); }
    }

    inc()
    {
        INC skip0
        if (Z)
        {
            INC skip1
            if (Z) { INC skip2 }
        }
    }

    report()
    {
        setArg();
        LDA ZP.LastError
        Report.Error();
    }

    setArg()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
    }
}

program Head
{
    // head [-n count] path...: prints the first lines of each file (10 unless -n says; -5 is
    // -n 5), as Ken's head. With several files each starts with "==> path <==". There is no
    // standard input: a file must be named.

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
    const byte leftL  = 0x66;
    const byte leftH  = 0x67;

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
            headOne();
            INC index
        }
    }

    headOne()
    {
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
        LDA countL
        STA leftL
        LDA countH
        STA leftH
        loop
        {
            LDA leftL
            ORA leftH
            if (Z) { return; }
            Stream.Next();
            if (NC) { break; }
            PHA
            Print.Char();
            PLA
            CMP #0x0A
            if (Z)
            {
                LDA leftL
                if (Z) { DEC leftH }
                DEC leftL
            }
        }
        LDA ZP.LastError
        if (NZ) { report(); }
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

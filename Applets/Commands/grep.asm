program Grep
{
    // grep [-vcnilq] text path...: prints the lines of each file that hold the text, as Ken's
    // grep, for fixed text: the shell cannot type a pattern's ^ $ * [ ] or \. -v: the lines that
    // do not hold it; -c: only how many lines; -n: each line's number before it; -i: case does
    // not matter; -l: only the names of the files that have such a line; -q: nothing printed,
    // only the exit status. With several files each line (or count) starts with "path:". A line
    // is looked at up to its first 255 characters. There is no standard input: a file must be
    // named. The exit status (Address.ExitStatus) is 0 when a line was selected, Failed when none
    // was or a file could not be read.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Report"
    uses "../System/Stream"

    const byte index   = 0x60;
    const byte files   = 0x61;
    const byte argL    = 0x62;
    const byte argH    = 0x63;
    const byte textL   = 0x64;
    const byte textH   = 0x65;
    const byte textLen = 0x66;
    const byte invert  = 0x67;          // -v
    const byte counts  = 0x68;          // -c
    const byte numbers = 0x69;          // -n
    const byte bufL    = 0x6A;          // the line (256 bytes)
    const byte bufH    = 0x6B;
    const byte len     = 0x6C;
    const byte ended   = 0x6D;          // the file has ended
    const byte icase   = 0x6E;          // -i
    const byte names   = 0x6F;          // -l
    const byte lineNo  = 0x70;          // 4 bytes
    const byte found   = 0x74;          // 4 bytes: lines found
    const byte held    = 0x78;          // match: the line's character
    const byte quiet   = 0x79;          // -q
    const byte any     = 0x7A;          // a line was selected
    const byte bad     = 0x7B;          // a file could not be read

    Hopper()
    {
        STZ any
        STZ bad
        search();
        LDA ZP.LastError
        if (NZ) { return; }             // the usage, or out of memory: that error
        LDA bad
        if (Z)
        {
            LDA any
            if (NZ) { return; }         // success: a line selected
        }
        LDA # BIOSInterface.Failed      // the exit status
        STA ZP.LastError
    }

    search()
    {
        STZ quiet
        STZ invert
        STZ counts
        STZ numbers
        STZ icase
        STZ names
        LDA #1
        STA index
        loop                            // the options: -v -c -n, or together (-vn)
        {
            LDA index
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
                CMP #'v'
                if (Z) { STX invert }
                CMP #'c'
                if (Z) { STX counts }
                CMP #'n'
                if (Z) { STX numbers }
                CMP #'i'
                if (Z) { STX icase }
                CMP #'l'
                if (Z) { STX names }
                CMP #'q'
                if (Z) { STX quiet }
                INY
            }
            INC index
        }
        LDA index                       // the text
        Args.GetArg();
        if (NC) { usage(); return; }
        LDA ZP.STRL
        STA textL
        LDA ZP.STRH
        STA textH
        LDY #0
        loop
        {
            LDA [textL], Y
            if (Z) { break; }
            INY
        }
        STY textLen
        INC index
        Args.Count();
        SEC
        SBC index
        STA files
        if (Z) { usage(); return; }
        STZ ZP.ACCL                     // the line's buffer
        LDA #1
        STA ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA bufL
        LDA ZP.IDXH
        STA bufH
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA ZP.STRL
            STA argL
            LDA ZP.STRH
            STA argH
            grepOne();
            INC index
        }
    }

    grepOne()
    {
        setArg();
        Stream.Open();
        if (NC) { report(); return; }
        LDX #7
        loop
        {
            STZ lineNo, X               // and found
            DEX
            if (MI) { break; }
        }
        STZ ended
        loop
        {
            // the next line, up to 255 characters of it
            STZ len
            loop
            {
                Stream.Next();
                if (NC) { INC ended break; }
                CMP #0x0A
                if (Z) { break; }
                LDY len
                CPY #255
                if (Z) { continue; }
                STA [bufL], Y
                INC len
            }
            LDA ended
            if (NZ)
            {
                LDA len
                if (Z) { break; }       // no last line
            }
            LDX #0
            inc();
            match();
            LDA #0
            ROL                         // A = 1 if it holds the text
            EOR invert
            if (NZ)
            {
                LDX #4
                inc();
                LDA #1
                STA any
                LDA quiet
                if (NZ) { return; }     // -q: one is enough
                LDA names
                if (NZ)                 // -l: the name, and on to the next file
                {
                    setArg();
                    Print.String();
                    Print.NewLine();
                    return;
                }
                LDA counts
                if (Z) { show(); }
            }
            LDA ended
            if (NZ) { break; }
        }
        LDA ZP.LastError
        if (NZ) { report(); return; }
        LDA names
        ORA quiet
        if (NZ) { return; }
        LDA counts
        if (NZ)
        {
            name();
            LDX #4
            print();
            Print.NewLine();
        }
    }

    // C set if the line holds the text
    match()
    {
        SEC
        LDA len
        SBC textLen
        if (NC) { return; }             // shorter than the text
        TAX                             // X = the last place it can start
        LDA bufL
        STA ZP.IDXL
        LDA bufH
        STA ZP.IDXH
        loop
        {
            LDY #0
            loop
            {
                CPY textLen
                if (Z) { SEC return; }
                LDA [ZP.IDX], Y
                fold();
                STA held
                LDA [textL], Y
                fold();
                CMP held
                if (NZ) { break; }
                INY
            }
            CPX #0
            if (Z) { CLC return; }
            DEX
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
        }
    }

    // -i: 'A'-'Z' as 'a'-'z'
    fold()
    {
        PHA
        LDA icase
        if (Z) { PLA return; }
        PLA
        CMP #'A'
        if (C)
        {
            CMP #('Z' + 1)
            if (NC) { ORA #0x20 }
        }
    }

    // [path:][number:]line
    show()
    {
        name();
        LDA numbers
        if (NZ)
        {
            LDX #0
            print();
            LDA #':'
            Print.Char();
        }
        LDY #0
        loop
        {
            CPY len
            if (Z) { break; }
            LDA [bufL], Y
            PHY
            Print.Char();
            PLY
            INY
        }
        Print.NewLine();
    }

    // "path:" when there are several files
    name()
    {
        LDA files
        CMP #2
        if (C)
        {
            setArg();
            Print.String();
            LDA #':'
            Print.Char();
        }
    }

    // prints lineNo[X..X+3] (X = 0) or found (X = 4)
    print()
    {
        LDA lineNo, X
        STA ZP.TOP0
        LDA lineNo + 1, X
        STA ZP.TOP1
        LDA lineNo + 2, X
        STA ZP.TOP2
        LDA lineNo + 3, X
        STA ZP.TOP3
        Long.Print();
    }

    // lineNo[X..X+3] += 1
    inc()
    {
        INC lineNo, X
        if (Z)
        {
            INC lineNo + 1, X
            if (Z)
            {
                INC lineNo + 2, X
                if (Z) { INC lineNo + 3, X }
            }
        }
    }

    usage()
    {
        LDA #0x11                       // ErrorID.FilenameExpected
        STA ZP.LastError
    }

    report()
    {
        setArg();
        LDA ZP.LastError
        Report.Error();
        LDA #1
        STA bad
    }

    setArg()
    {
        LDA argL
        STA ZP.STRL
        LDA argH
        STA ZP.STRH
    }
}

program Wc
{
    // wc path...: counts the lines, words and bytes of each file and prints them, 7 wide, before
    // its name, as Ken's wc (which counts lines and words; bytes are ours); with several files a
    // last line gives the totals ("total"). A word is a run of printing characters ended by a
    // space, tab or line end; other control characters neither start nor end one. There is no
    // standard input: a file must be named.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Print"
    uses "../System/Report"
    uses "../System/Stream"

    const byte index  = 0x60;
    const byte files  = 0x61;
    const byte argL   = 0x62;
    const byte argH   = 0x63;
    const byte inWord = 0x64;
    const byte counts = 0x68;           // lines, words, bytes: 4 bytes each
    const byte totals = 0x74;           // the same for all the files

    const string totalName = "total";

    // 10, 100 .. 1000000: a number below 10 million is printed 7 wide
    const byte[] tensL = { 10, 100, 0xE8, 0x10, 0xA0, 0x40 };
    const byte[] tensM = { 0,  0,   0x03, 0x27, 0x86, 0x42 };
    const byte[] tensH = { 0,  0,   0,    0,    0x01, 0x0F };

    Hopper()
    {
        LDX #11
        loop
        {
            STZ totals, X
            DEX
            if (MI) { break; }
        }
        Args.Count();
        DEC
        STA files
        if (Z)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA ZP.STRL
            STA argL
            LDA ZP.STRH
            STA argH
            countOne();
            INC index
        }
        LDA files
        CMP #2
        if (C)
        {
            LDX #11
            loop
            {
                LDA totals, X
                STA counts, X
                DEX
                if (MI) { break; }
            }
            LDA #(totalName % 256)
            STA argL
            LDA #(totalName / 256)
            STA argH
            show();
        }
    }

    countOne()
    {
        setArg();
        Stream.Open();
        if (NC) { report(); return; }
        LDX #11
        loop
        {
            STZ counts, X
            DEX
            if (MI) { break; }
        }
        STZ inWord
        loop
        {
            Stream.Next();
            if (NC) { break; }
            PHA
            LDX #8                      // bytes
            inc();
            PLA
            CMP #0x0A
            if (Z)
            {
                LDX #0                  // lines
                inc();
                LDA #0x0A
            }
            CMP #' '
            if (Z) { STZ inWord continue; }
            CMP #0x09
            if (Z) { STZ inWord continue; }
            CMP #0x0A
            if (Z) { STZ inWord continue; }
            CMP #'!'
            if (NC) { continue; }       // another control character: neither starts nor ends one
            CMP #0x7F
            if (Z) { continue; }
            LDA inWord
            if (Z)                      // a word starts
            {
                INC inWord
                LDX #4                  // words
                inc();
            }
        }
        LDA ZP.LastError
        if (NZ) { report(); return; }
        CLC                             // add to the totals
        LDX #0
        loop
        {
            LDA counts, X
            ADC totals, X
            STA totals, X
            INX
            CPX #12
            if (Z) { break; }
        }
        show();
    }

    // counts[X..X+3] += 1
    inc()
    {
        INC counts, X
        if (Z)
        {
            INC counts + 1, X
            if (Z)
            {
                INC counts + 2, X
                if (Z) { INC counts + 3, X }
            }
        }
    }

    // "  lines   words   bytes name"
    show()
    {
        LDX #0
        loop
        {
            PHX
            LDA counts, X
            STA ZP.TOP0
            LDA counts + 1, X
            STA ZP.TOP1
            LDA counts + 2, X
            STA ZP.TOP2
            LDA counts + 3, X
            STA ZP.TOP3
            pad();
            Long.Print();
            Print.Space();
            PLX
            INX
            INX
            INX
            INX
            CPX #12
            if (Z) { break; }
        }
        setArg();
        Print.String();
        Print.NewLine();
    }

    // spaces before TOP so that it takes 7 columns
    pad()
    {
        LDA ZP.TOP3
        if (NZ) { return; }
        LDY #6                          // 7 - one digit
        LDX #0
        loop
        {
            LDA ZP.TOP0                 // TOP >= tens[X]: one more digit
            CMP tensL, X
            LDA ZP.TOP1
            SBC tensM, X
            LDA ZP.TOP2
            SBC tensH, X
            if (NC) { break; }
            DEY
            INX
            CPX #6
            if (Z) { break; }
        }
        Print.Spaces();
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

program More
{
    // more path...: prints each file a screen at a time, as Ken's more. After 23 lines (a line
    // longer than 80 characters counts as more than one) it shows "--More--" on the 24th and
    // waits: space for the next screen, Enter for one more line, q (or Ctrl-C) to stop.
    // With several files each starts with "==> path <==". There is no standard input: a file
    // must be named.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Report"
    uses "../System/Stream"

    const byte index = 0x60;
    const byte files = 0x61;
    const byte argL  = 0x62;
    const byte argH  = 0x63;
    const byte lines = 0x64;            // lines on the screen since the last wait
    const byte col   = 0x65;

    const string prompt = "--More--";
    const string erase  = "\r        \r";

    Hopper()
    {
        STZ Stream.Shown
        STZ lines
        STZ col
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
            moreOne();
            if (NC) { return; }         // q
            INC index
        }
    }

    // C clear if the reader quit
    moreOne()
    {
        setArg();
        Stream.Open();
        if (NC) { report(); SEC return; }
        LDA files
        CMP #2
        if (C)                          // several: "==> path <=="
        {
            LDA Stream.Shown
            if (NZ)
            {
                newLine();              // the empty line before it
                if (NC) { return; }
            }
            setArg();
            Stream.Header();
            newLine();
            if (NC) { return; }
        }
        loop
        {
            Stream.Next();
            if (NC) { break; }
            PHA
            Print.Char();
            PLA
            CMP #0x0A
            if (Z)
            {
                STZ col
                newLine();
                if (NC) { return; }
                continue;
            }
            CMP #' '
            if (C)
            {
                INC col
                LDA col
                CMP #80
                if (Z)                  // the terminal wraps
                {
                    STZ col
                    newLine();
                    if (NC) { return; }
                }
            }
        }
        LDA ZP.LastError
        if (NZ) { report(); }
        SEC
    }

    // A line is done: after 23, wait. C clear if the reader quit.
    newLine()
    {
        INC lines
        LDA lines
        CMP #23
        if (NC) { SEC return; }
        LDA #(prompt % 256)
        STA ZP.STRL
        LDA #(prompt / 256)
        STA ZP.STRH
        Print.String();
        loop
        {
            Serial.WaitForChar();
            CMP #' '
            if (Z) { STZ lines break; }
            CMP #0x0D
            if (Z) { LDA #22 STA lines break; }
            CMP #0x0A
            if (Z) { LDA #22 STA lines break; }
            CMP #'q'
            if (Z) { break; }
            CMP #0x03                   // Ctrl-C
            if (Z) { break; }
        }
        LDA #(erase % 256)
        STA ZP.STRL
        LDA #(erase / 256)
        STA ZP.STRH
        Print.String();
        LDA lines
        CMP #23                         // still 23: the reader quit
        if (Z) { CLC return; }
        SEC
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

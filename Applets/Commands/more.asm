program More
{
    // more path...: prints each file a screen at a time, as Ken's more. After a screen less two lines (28 of 30; a line
    // longer than 80 characters counts as more than one), when there is more to show, it shows
    // "--More--" on the line below and waits: Enter for one more line, q (or Q, Ctrl-C, Ctrl-D) to
    // stop, space or any other key for the next screen. The prompt is erased before what
    // follows. With several files each starts with its name between two lines of colons.
    // There is no standard input: a file must be named.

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
    const byte textL = 0x66;            // putText
    const byte textH = 0x67;

    const string prompt = "--More--";
    const string erase  = "\r        \r";
    const string colons = "::::::::::::::\n";

    Hopper()
    {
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
            if (NC) { return; }         // the reader quit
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
        if (C)                          // several: the name between colons
        {
            putColons();
            if (NC) { return; }
            LDA argL
            STA textL
            LDA argH
            STA textH
            putText();
            if (NC) { return; }
            LDA #0x0A
            put();
            if (NC) { return; }
            putColons();
            if (NC) { return; }
        }
        loop
        {
            Stream.Next();
            if (NC) { break; }
            put();
            if (NC) { return; }
        }
        LDA ZP.LastError
        if (NZ) { report(); }
        SEC
    }

    putColons()
    {
        LDA #(colons % 256)
        STA textL
        LDA #(colons / 256)
        STA textH
        putText();
    }

    // put()s the characters at text. C clear if the reader quit.
    putText()
    {
        loop
        {
            LDA [textL]
            if (Z) { SEC return; }
            put();
            if (NC) { return; }
            INC textL
            if (Z) { INC textH }
        }
    }

    // Prints A, after waiting if the screen is full. C clear if the reader quit.
    put()
    {
        PHA
        LDA lines
        CMP #(Limits.ScreenRows - 2)
        if (C)
        {
            wait();
            if (NC) { PLA CLC return; }
        }
        PLA
        PHA
        Print.Char();
        PLA
        CMP #0x0A
        if (Z)
        {
            STZ col
            INC lines
            SEC
            return;
        }
        CMP #' '
        if (C)
        {
            INC col
            LDA col
            CMP #80
            if (Z)                      // the terminal wraps
            {
                STZ col
                INC lines
            }
        }
        SEC
    }

    // "--More--" and a key. C clear if the reader quit.
    wait()
    {
        LDA #(prompt % 256)
        STA ZP.STRL
        LDA #(prompt / 256)
        STA ZP.STRH
        Print.String();
        STZ lines                       // the next screen
        Serial.WaitForChar();
        CMP #0x0D
        if (Z) { LDX #(Limits.ScreenRows - 3) STX lines }    // one more line
        CMP #0x0A
        if (Z) { LDX #(Limits.ScreenRows - 3) STX lines }
        PHA
        LDA #(erase % 256)
        STA ZP.STRL
        LDA #(erase / 256)
        STA ZP.STRH
        Print.String();
        PLA
        CMP #'q'
        if (Z) { CLC return; }
        CMP #'Q'
        if (Z) { CLC return; }
        CMP #0x03                       // Ctrl-C
        if (Z) { CLC return; }
        CMP #0x04                       // Ctrl-D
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

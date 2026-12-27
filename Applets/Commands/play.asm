program Play
{
    // play file: plays a sound file on the sound card, as Ken's play. The file is words, low byte
    // first: 0xE001, the title a character a word ending in 0, then register writes, 0x0RVV, and
    // waits, 0xFnnn, nnn hundredths of a second; any other word is passed over. A wait is counted
    // from the start, so the time the writes and the disk take is not added to the music's.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"
    uses "../System/Sound"
    uses "../System/Stream"

    const string usage  = "usage: play file\n";
    const string msgNot = "play: not a sound file\n";

    const byte wordL = 0x60;
    const byte wordH = 0x61;
    const byte due   = 0x62;            // 4 bytes: when the wait ends, in ms
    const byte step  = 0x66;            // 2 bytes

    Hopper()
    {
        Args.Count();
        CMP #2
        if (NZ)
        {
            LDA #(usage % 256)
            LDX #(usage / 256)
            fail();
            return;
        }
        LDA #1
        Args.GetArg();
        Stream.Open();
        if (NC) { return; }             // the shell says why
        title();
        if (NC)
        {
            LDA ZP.LastError
            if (NZ) { return; }
            LDA #(msgNot % 256)
            LDX #(msgNot / 256)
            fail();
            return;
        }
        Sound.Silence();
        Time.Millis();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA due, X
            DEX
            if (MI) { break; }
        }
        music();
        Sound.Silence();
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

    // The file's next word. C clear at its end.
    next()
    {
        Stream.Next();
        if (NC) { return; }
        STA wordL
        Stream.Next();
        STA wordH
    }

    // The first word checked and the title printed. C clear if this is not a sound file.
    title()
    {
        next();
        if (NC) { return; }
        LDA wordL
        CMP #0x01
        if (NZ) { CLC return; }
        LDA wordH
        CMP #0xE0
        if (NZ) { CLC return; }
        LDY #74                         // 73 characters at most, then the 0
        loop
        {
            next();
            if (NC) { return; }
            LDA wordL
            if (Z) { break; }
            Print.Char();
            DEY
            if (Z) { Print.NewLine(); CLC return; }
        }
        Print.NewLine();
        SEC
    }

    // To the file's end, or a break.
    music()
    {
        loop
        {
            Serial.IsBreak();
            if (C) { return; }
            next();
            if (NC) { return; }
            LDX wordH
            CPX #0x10
            if (NC)
            {
                LDA wordL
                Sound.Write();
                continue;
            }
            CPX #0xF0
            if (C)
            {
                rest();
                if (C) { return; }
            }
        }
    }

    // Waits until the word's hundredths of a second after the last wait's end. C set on a break.
    rest()
    {
        LDA wordH
        AND #0x0F
        STA wordH
        ASL wordL                       // x 2
        ROL wordH
        LDA wordL
        STA step
        LDA wordH
        STA step+1
        ASL wordL                       // x 8
        ROL wordH
        ASL wordL
        ROL wordH
        CLC
        LDA wordL
        ADC step
        STA step
        LDA wordH
        ADC step+1
        STA step+1                      // x 10: 40,950 at most
        CLC
        LDA due
        ADC step
        STA due
        LDA due+1
        ADC step+1
        STA due+1
        if (C)
        {
            INC due+2
            if (Z) { INC due+3 }
        }
        loop
        {
            Serial.IsBreak();
            if (C) { return; }
            Time.Millis();
            LDA ZP.TOP0
            CMP due
            LDA ZP.TOP1
            SBC due+1
            LDA ZP.TOP2
            SBC due+2
            LDA ZP.TOP3
            SBC due+3
            if (PL) { break; }
            nextTick();
        }
        CLC
    }

    // Waits for the millisecond after TOP's. It only reads memory, so the emulator counts it
    // rather than runs it, which leaves the PC time to make the sound.
    nextTick()
    {
        LDA ZP.TOP0
        loop
        {
            CMP ZP.TICK0
            if (NZ) { break; }
        }
    }
}

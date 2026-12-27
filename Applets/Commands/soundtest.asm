program SoundTest
{
    // soundtest: sounds to test the sound card by ear, one a key, as Reggie-16's soundtest
    // (TTLSim). The card cannot be read, so the program cannot tell whether it is there.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"
    uses "../System/Sound"

    const string menu1  = "soundtest: 1 A left, 2 B right, 3 C both, 4 chord, 5 scale,\n";
    const string menu2  = "  6 noise, 7 envelope bass, 8 Ode to Joy, q quit\n";
    const string msg1   = "A, left\n";
    const string msg2   = "B, right\n";
    const string msg3   = "C, both\n";
    const string msg4   = "chord and fade\n";
    const string msg5   = "scale\n";
    const string msg6   = "noise\n";
    const string msg7   = "envelope bass\n";
    const string msg8   = "Ode to Joy\n";

    // Tone periods at the chip's 2 MHz, 125000 / Hz, for MIDI notes 33 (A1) to 96 (C7).
    const uint[] periods =
    {
        2273, 2145, 2025, 1911, 1804, 1703, 1607, 1517,
        1432, 1351, 1276, 1204, 1136, 1073, 1012,  956,
         902,  851,  804,  758,  716,  676,  638,  602,
         568,  536,  506,  478,  451,  426,  402,  379,
         358,  338,  319,  301,  284,  268,  253,  239,
         225,  213,  201,  190,  179,  169,  159,  150,
         142,  134,  127,  119,  113,  106,  100,   95,
          89,   84,   80,   75,   71,   67,   63,   60,
    };
    const byte[] notes = { 60, 62, 64, 65, 67, 69, 71, 72 };
    const byte[] riff  = { 45, 45, 48, 50, 52, 50, 48, 43 };

    // Ode to Joy, in C major: MIDI notes and lengths in eighths; the bass's root a half bar.
    const byte[] odeNotes =
    {
        76, 76, 77, 79, 79, 77, 76, 74, 72, 72, 74, 76, 76, 74, 74,
        76, 76, 77, 79, 79, 77, 76, 74, 72, 72, 74, 76, 74, 72, 72,
        74, 74, 76, 72, 74, 76, 77, 76, 72, 74, 76, 77, 76, 74, 72, 74, 67,
        76, 76, 77, 79, 79, 77, 76, 74, 72, 72, 74, 76, 74, 72, 72,
    };
    const byte[] odeLengths =
    {
        2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 1, 4,
        2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 1, 4,
        2, 2, 2, 2, 2, 1, 1, 2, 2, 2, 1, 1, 2, 2, 2, 2, 4,
        2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 1, 4,
    };
    const byte[] odeBass =
    {
        48, 48, 43, 43, 48, 48, 43, 43, 48, 48, 43, 43, 48, 48, 43, 48,
        43, 43, 43, 48, 43, 43, 48, 43, 48, 48, 43, 43, 48, 48, 43, 48,
    };

    const byte stopped = 0x60;          // a break: every pause ends at once
    const byte count   = 0x61;
    const byte pass    = 0x62;
    const byte noteAt  = 0x63;
    const byte left    = 0x64;          // eighths left of the melody's note
    const byte start   = 0x65;          // 2 bytes
    const byte length  = 0x67;          // 2 bytes
    const byte high    = 0x69;

    Hopper()
    {
        STZ stopped
        Sound.Silence();
        LDA #(menu1 % 256)
        LDX #(menu1 / 256)
        say();
        LDA #(menu2 % 256)
        LDX #(menu2 / 256)
        say();
        loop
        {
            LDA #'>'
            Print.Char();
            Print.Space();
            Serial.WaitForChar();
            CMP #0x20
            if (NC)
            {
                CMP #0x03
                if (Z) { break; }
                LDA #' '
            }
            Print.Char();
            PHA
            Print.NewLine();
            PLA
            switch (A)
            {
                case '1': { beepA(); }
                case '2': { beepB(); }
                case '3': { beepC(); }
                case '4': { chord(); }
                case '5': { scale(); }
                case '6': { noise(); }
                case '7': { bass(); }
                case '8': { ode(); }
                case 'q': { INC stopped }
            }
            LDA stopped
            if (NZ) { break; }
        }
        Sound.Silence();
        Print.NewLine();
    }

    // Prints the string at X:A.
    say()
    {
        STA ZP.STRL
        STX ZP.STRH
        JMP Print.String
    }

    // Waits A hundredths of a second (1 to 255), or not at all after a break.
    pause()
    {
        STA length
        STZ length+1                    // x 10
        ASL length
        ROL length+1
        LDA length
        LDX length+1
        ASL length
        ROL length+1
        ASL length
        ROL length+1
        CLC
        ADC length
        STA length
        TXA
        ADC length+1
        STA length+1
        Time.Millis();
        LDA ZP.TOP0
        STA start
        LDA ZP.TOP1
        STA start+1
        loop
        {
            LDA stopped
            if (NZ) { return; }
            Serial.IsBreak();
            if (C) { INC stopped return; }
            Time.Millis();
            SEC
            LDA ZP.TOP0
            SBC start
            TAX
            LDA ZP.TOP1
            SBC start+1
            CPX length
            SBC length+1
            if (C) { return; }
            LDA ZP.TOP0                 // the next millisecond: reading memory alone, which the
            loop                        // emulator counts rather than runs, so the PC has time
            {                           // to make the sound
                CMP ZP.TICK0
                if (NZ) { break; }
            }
        }
    }

    // Channel X (0-2) plays MIDI note A. Changes X and Y.
    tone()
    {
        SEC
        SBC #33
        ASL
        TAY
        TXA
        ASL
        TAX
        LDA periods, Y
        Sound.Write();
        INX
        INY
        LDA periods, Y
        Sound.Write();
    }

    // Channel X's level = A. Preserves A and X.
    level()
    {
        PHX
        PHA
        TXA
        ORA #8
        TAX
        PLA
        Sound.Write();
        PLX
    }

    // Every channel's level = A.
    levels()
    {
        LDX #0
        level();
        INX
        level();
        INX
        level();
    }

    // The mixer = A.
    mixer()
    {
        LDX #7
        JMP Sound.Write
    }

    beepA()
    {
        LDA #(msg1 % 256)
        LDX #(msg1 / 256)
        say();
        LDA #0xFE
        LDX #0
        beep();
    }

    beepB()
    {
        LDA #(msg2 % 256)
        LDX #(msg2 / 256)
        say();
        LDA #0xFD
        LDX #1
        beep();
    }

    beepC()
    {
        LDA #(msg3 % 256)
        LDX #(msg3 / 256)
        say();
        LDA #0xFB
        LDX #2
        beep();
    }

    // 440 Hz on channel X for a second, the mixer = A.
    beep()
    {
        PHX
        PHX
        mixer();
        PLX
        LDA #69
        tone();
        PLX
        PHX
        LDA #15
        level();
        LDA #100
        pause();
        PLX
        LDA #0
        level();
    }

    chord()
    {
        LDA #(msg4 % 256)
        LDX #(msg4 / 256)
        say();
        LDX #0
        LDA #60
        tone();
        LDX #1
        LDA #64
        tone();
        LDX #2
        LDA #67
        tone();
        LDA #0xF8
        mixer();
        LDA #13
        STA count
        levels();
        LDA #150
        pause();
        loop
        {
            DEC count
            if (MI) { break; }
            LDA count
            levels();
            LDA #12
            pause();
        }
    }

    scale()
    {
        LDA #(msg5 % 256)
        LDX #(msg5 / 256)
        say();
        LDA #0xFE
        mixer();
        STZ count
        loop
        {
            LDY count
            LDA notes, Y
            LDX #0
            tone();
            LDX #0
            LDA #15
            level();
            LDA #22
            pause();
            LDX #0
            LDA #0
            level();
            LDA #3
            pause();
            INC count
            LDA count
            CMP #8
            if (Z) { break; }
        }
    }

    // Noise on C through its periods, a rumble to a hiss.
    noise()
    {
        LDA #(msg6 % 256)
        LDX #(msg6 / 256)
        say();
        LDA #0xDF
        mixer();
        LDX #2
        LDA #13
        level();
        LDA #31
        STA count
        loop
        {
            LDA count
            LDX #6
            Sound.Write();
            LDA #15
            pause();
            DEC count
            if (MI) { break; }
        }
        LDX #2
        LDA #0
        level();
    }

    // The envelope's sawtooth as the waveform on B: one ramp a cycle, so its period is a tone's / 16.
    bass()
    {
        LDA #(msg7 % 256)
        LDX #(msg7 / 256)
        say();
        LDA #0xFF
        mixer();
        LDX #1
        LDA #0x10
        level();
        STZ count
        loop
        {
            LDA count
            AND #7
            TAY
            LDA riff, Y
            SEC
            SBC #33
            ASL
            TAY
            LDA periods, Y
            PHA
            INY
            LDA periods, Y
            STA high
            PLA
            LSR high
            ROR
            LSR high
            ROR
            LSR high
            ROR
            LSR high
            ROR
            LDX #11
            Sound.Write();
            INX
            LDA high
            Sound.Write();
            INX
            LDA #0x08                   // a sawtooth, started again
            Sound.Write();
            LDA #30
            pause();
            INC count
            LDA count
            CMP #16
            if (Z) { break; }
        }
        LDX #1
        LDA #0
        level();
    }

    // The melody on A, the bass on B.
    ode()
    {
        LDA #(msg8 % 256)
        LDX #(msg8 / 256)
        say();
        LDA #0xFC
        mixer();
        STZ count
        STZ noteAt
        STZ left
        loop
        {
            LDA left
            if (Z)
            {
                LDY noteAt
                INC noteAt
                LDA odeLengths, Y
                STA left
                LDA odeNotes, Y
                LDX #0
                tone();
                LDX #0
                LDA #14
                level();
            }
            LDA count
            LSR
            if (NC)
            {
                LSR                     // C: the off beat, a fifth up
                TAY
                LDA odeBass, Y
                if (C)
                {
                    CLC
                    ADC #7
                }
                LDX #1
                tone();
                LDX #1
                LDA #12
                level();
            }
            LDA #17
            pause();
            DEC left
            if (Z)
            {
                LDX #0                  // a gap before the next note
                LDA #0
                level();
            }
            LDX #1
            LDA #0
            level();
            LDA #5
            pause();
            INC count
            if (MI) { break; }
        }
    }
}

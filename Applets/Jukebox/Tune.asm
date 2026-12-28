unit Tune
{
    // A sound file played on the sound card a piece at a time (play.asm says what is in one), and the
    // chip's registers as the file leaves them, which is what jukebox shows. Pump makes the writes that
    // are due and comes straight back, so it is called from between the parts of whatever else goes on.
    //
    // While it plays, the file is read with File.ReadAt, a buffer at a time from anywhere in it. Measure
    // reads it whole first, twice: for its length, and for the marks, one for each of the progress
    // line's 60 cells: where the file is there, and the time and the registers, which Seek goes to.

    uses "../System/Definitions"
    uses "../System/File"
    uses "../System/Long"
    uses "../System/Sound"

    // Zero page: 0x75 to 0xA5
    const byte ptr      = 0x75;         // 2 bytes: the next word in the buffer
    const byte end      = 0x77;         // 2 bytes: past its last
    const byte at       = 0x79;         // 3 bytes: where in the file the next buffer starts
    const byte due      = 0x7C;         // 3 bytes: when the wait ends, in ms
    const byte Time     = 0x7F;         // 3 bytes: the music passed, in hundredths of a second
    const byte Struck   = 0x82;         // 3 bytes: that, at the last write to register 13
    const byte waiting  = 0x85;
    const byte Ended    = 0x86;         // not 0: the file's end is reached
    const byte Paused   = 0x87;
    const byte pausedAt = 0x88;         // 3 bytes
    const byte Now      = 0x8B;         // 3 bytes: Clock's, in ms
    const byte word     = 0x8E;         // 2 bytes
    const byte Seconds  = 0x90;         // 2 bytes: played
    const byte second   = 0x92;         // 3 bytes: Time at the next
    const byte Length   = 0x95;         // 2 bytes: the tune's, in seconds
    const byte TitleEnd = 0x97;         // the title's length
    const byte mark     = 0x98;         // the marks made
    const byte ripe     = 0x99;         // not 0: the next mark is due
    const byte next     = 0x9A;         // 3 bytes: Time there
    const byte from     = 0x9D;         // 2 bytes
    const byte Regs     = 0xA0;         // 16 bytes

    // Memory above the program
    const uint Title    = 0x6E80;       // 74 bytes
    const uint Name     = 0x6ED0;       // 16: the file's, in the current folder
    const uint total    = 0x6EE0;       // 3
    const uint markAt   = 0x7300;       // 3 x 64: a mark's place in the file, low bytes first
    const uint markTime = 0x73C0;       // 3 x 64
    const uint markRegs = 0x7500;       // 16 for each
    const uint buffer   = 0x8000;
    const uint size     = 1024;

    const byte Marks = 60;

    // Now = the milliseconds since the start. Preserves X and Y.
    Clock()
    {
        loop
        {
            LDA ZP.TICK0
            STA Now
            LDA ZP.TICK1
            STA Now+1
            LDA ZP.TICK2
            STA Now+2
            LDA ZP.TICK0
            CMP Now
            if (Z) { return; }
        }
    }

    // ---- playing ----

    // Everything due by now: the writes to the card, up to the next wait.
    Pump()
    {
        LDA Paused
        ORA Ended
        if (NZ) { return; }
        loop
        {
            LDA waiting
            if (NZ)
            {
                Clock();
                LDA Now
                CMP due
                LDA Now+1
                SBC due+1
                LDA Now+2
                SBC due+2
                if (MI) { return; }
                STZ waiting
            }
            LDA ptr
            CMP end
            if (Z)
            {
                LDA ptr+1
                CMP end+1
                if (Z)
                {
                    refill();
                    if (NC) { INC Ended  return; }
                }
            }
            LDY #1
            LDA [ptr], Y
            CMP #0x10
            if (NC)
            {
                TAX
                LDA [ptr]
                STA Regs, X
                Sound.Write();
                CPX #13
                if (Z)
                {
                    LDA Time
                    STA Struck
                    LDA Time+1
                    STA Struck+1
                    LDA Time+2
                    STA Struck+2
                }
            }
            else
            {
                CMP #0xF0
                if (C) { rest(); }
            }
            LDA ptr
            CLC
            ADC #2
            STA ptr
            if (C) { INC ptr+1 }
        }
    }

    // A = the high byte of a wait, whose low byte is at ptr: due and Time go on by it.
    rest()
    {
        AND #0x0F
        STA word+1
        LDA [ptr]
        STA word
        CLC
        ADC Time
        STA Time
        LDA word+1
        ADC Time+1
        STA Time+1
        if (C) { INC Time+2 }
        ASL word                        // x 2
        ROL word+1
        LDA word
        LDX word+1
        ASL word                        // x 8
        ROL word+1
        ASL word
        ROL word+1
        CLC
        ADC word                        // x 10
        STA word
        TXA
        ADC word+1
        STA word+1                      // 40,950 at most
        CLC
        LDA word
        ADC due
        STA due
        LDA word+1
        ADC due+1
        STA due+1
        if (C) { INC due+2 }
        INC waiting
    }

    // The file's next bytes. C clear at its end.
    refill()
    {
        nameIt();
        LDX #2
        loop
        {
            LDA at, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        LDA #(buffer % 256)
        STA ZP.IDXL
        STA ptr
        LDA #(buffer / 256)
        STA ZP.IDXH
        STA ptr+1
        LDA #(size % 256)
        STA ZP.ACCL
        LDA #(size / 256)
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.ReadAt();
        if (NC) { return; }
        LDA ZP.ACCL
        AND #0xFE                       // whole words
        STA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { CLC return; }
        CLC
        LDA ZP.ACCL
        ADC # (buffer % 256)
        STA end
        LDA ZP.ACCH
        ADC # (buffer / 256)
        STA end+1
        CLC
        LDA ZP.ACCL
        ADC at
        STA at
        LDA ZP.ACCH
        ADC at+1
        STA at+1
        if (C) { INC at+2 }
        SEC
    }

    nameIt()
    {
        LDA #(Name % 256)
        STA ZP.STRL
        LDA #(Name / 256)
        STA ZP.STRH
    }

    // Seconds, after Pump.
    Tick()
    {
        loop
        {
            LDA Time
            CMP second
            LDA Time+1
            SBC second+1
            LDA Time+2
            SBC second+2
            if (NC) { return; }
            INC Seconds
            if (Z) { INC Seconds+1 }
            LDA second
            CLC
            ADC #100
            STA second
            if (C)
            {
                INC second+1
                if (Z) { INC second+2 }
            }
        }
    }

    // The chip quiet; Regs stay.
    Hush()
    {
        JMP Sound.Silence
    }

    // The chip as Regs are, registers X to 0. Register 13 starts the envelope again, so a pause ends without it.
    sound()
    {
        LDA Regs+7
        ORA #0xC0                       // its ports stay outputs
        STA Regs+7
        loop
        {
            LDA Regs, X
            Sound.Write();
            DEX
            if (MI) { return; }
        }
    }

    // Paused, or going on where it stopped.
    Pause()
    {
        Clock();
        LDA Paused
        if (Z)
        {
            INC Paused
            LDX #2
            loop
            {
                LDA Now, X
                STA pausedAt, X
                DEX
                if (MI) { break; }
            }
            JMP Hush
        }
        STZ Paused
        SEC                             // due += Now - pausedAt
        LDA Now
        SBC pausedAt
        STA Now
        LDA Now+1
        SBC pausedAt+1
        STA Now+1
        LDA Now+2
        SBC pausedAt+2
        STA Now+2
        CLC
        LDA due
        ADC Now
        STA due
        LDA due+1
        ADC Now+1
        STA due+1
        LDA due+2
        ADC Now+2
        STA due+2
        LDX #12
        JMP sound
    }

    // To mark X, if there is one.
    Seek()
    {
        CPX mark
        if (C) { return; }
        LDA markAt, X
        STA at
        LDA markAt + 64, X
        STA at+1
        LDA markAt + 128, X
        STA at+2
        LDA markTime, X
        STA Time
        STA Struck
        LDA markTime + 64, X
        STA Time+1
        STA Struck+1
        LDA markTime + 128, X
        STA Time+2
        STA Struck+2
        Empty();
        TXA
        registers();
        LDY #15
        loop
        {
            LDA [from], Y
            STA Regs, Y
            DEY
            if (MI) { break; }
        }
        LDX #2                          // Seconds = Time / 100
        loop
        {
            LDA Time, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        hundredth();
        LDA ZP.NEXT0
        STA Seconds
        LDA ZP.NEXT1
        STA Seconds+1
        STZ second
        STZ second+1
        STZ second+2
        LDA Seconds                     // second = 100 x (Seconds + 1)
        STA ZP.NEXT0
        LDA Seconds+1
        STA ZP.NEXT1
        INC ZP.NEXT0
        if (Z) { INC ZP.NEXT1 }
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        times100();
        Long.Mul();
        LDX #2
        loop
        {
            LDA ZP.NEXT0, X
            STA second, X
            DEX
            if (MI) { break; }
        }
        LDA Paused
        if (NZ)
        {
            LDX #2
            loop
            {
                LDA due, X
                STA pausedAt, X
                DEX
                if (MI) { return; }
            }
        }
        LDX #13
        JMP sound
    }

    // Nothing read, and the next burst due now. Preserves X.
    Empty()
    {
        STZ ptr
        STZ end
        STZ ptr+1
        STZ end+1
        STZ waiting
        STZ Ended
        Clock();
        LDA Now
        STA due
        LDA Now+1
        STA due+1
        LDA Now+2
        STA due+2
    }

    // from = mark A's registers.
    registers()
    {
        STZ from+1
        ASL
        ASL
        ASL
        ROL from+1
        ASL
        ROL from+1
        STA from
        LDA from+1
        CLC
        ADC #(markRegs / 256)
        STA from+1
    }

    times100()
    {
        LDA #100
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
    }

    // NEXT's low 3 bytes / 100.
    hundredth()
    {
        STZ ZP.NEXT3
        times100();
        JMP Long.Div
    }

    // ---- reading ----

    // Opens the file Name and reads its title. C clear if it cannot be opened (LastError says why) or is not a
    // sound file (LastError 0).
    Load()
    {
        nameIt();
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC) { return; }
        JMP Heading
    }

    // The title of the file StartLoad opened. C clear if it is not a sound file.
    Heading()
    {
        File.NextStream();
        if (NC) { return; }
        LDA File.FileDataBuffer
        CMP #0x01
        if (NZ) { CLC return; }
        LDA File.FileDataBuffer + 1
        CMP #0xE0
        if (NZ) { CLC return; }
        LDY #2
        LDX #0
        loop
        {
            LDA File.TransferLengthH
            if (Z)
            {
                CPY File.TransferLengthL
                if (C) { CLC return; }
            }
            LDA File.FileDataBuffer, Y
            STA Title, X
            if (Z) { break; }
            INY
            INY
            INX
            CPX #74                     // 73 characters at most, then the 0
            if (Z) { CLC return; }
        }
        STX TitleEnd
        SEC
    }

    // After Load: the length and the marks, then everything as before the first burst.
    Measure()
    {
        STZ total
        STZ total+1
        STZ total+2
        first();
        loop
        {
            if (NC) { break; }
            loop
            {
                LDA File.FileDataBuffer + 1, Y
                CMP #0xF0
                if (C)
                {
                    AND #0x0F
                    TAX
                    LDA File.FileDataBuffer, Y
                    CLC
                    ADC total
                    STA total
                    TXA
                    ADC total+1
                    STA total+1
                    if (C) { INC total+2 }
                }
                INY
                INY
                CPY word
                if (Z) { break; }
            }
            piece();
        }
        LDX #2
        loop
        {
            LDA total, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
        hundredth();
        LDA ZP.NEXT0
        STA Length
        LDA ZP.NEXT1
        STA Length+1

        clear();
        nameIt();
        LDA # File.FileType.Any
        File.StartLoad();
        if (C) { File.NextStream(); }
        if (C) { first(); }
        INC ripe
        loop
        {
            if (NC) { break; }
            loop
            {
                LDA File.FileDataBuffer + 1, Y
                CMP #0x10
                if (NC)
                {
                    TAX
                    LDA ripe
                    if (NZ)
                    {
                        PHX
                        make();
                        PLX
                    }
                    LDA File.FileDataBuffer, Y
                    STA Regs, X
                }
                else
                {
                    CMP #0xF0
                    if (C)
                    {
                        AND #0x0F
                        TAX
                        LDA File.FileDataBuffer, Y
                        CLC
                        ADC Time
                        STA Time
                        TXA
                        ADC Time+1
                        STA Time+1
                        if (C) { INC Time+2 }
                        isRipe();
                    }
                }
                INY
                INY
                CPY word
                if (Z) { break; }
            }
            LDA File.TransferLengthL
            CLC
            ADC at
            STA at
            LDA File.TransferLengthH
            ADC at+1
            STA at+1
            if (C) { INC at+2 }
            piece();
        }
        restart();
    }

    // Every variable of a tune's 0, and the file's place after its title.
    clear()
    {
        STZ mark
        STZ ripe
        STZ at
        STZ at+1
        STZ at+2
        JMP zero
    }

    restart()
    {
        zero();
        STZ at+1
        STZ at+2
        LDA TitleEnd
        INC A
        INC A
        ASL
        STA at
        LDA #100
        STA second
        STZ second+1
        STZ second+2
        STZ Seconds
        STZ Seconds+1
        STZ Paused
        JMP Empty
    }

    zero()
    {
        LDX #15
        loop
        {
            STZ Regs, X
            DEX
            if (MI) { break; }
        }
        LDX #2
        loop
        {
            STZ Time, X
            STZ Struck, X
            STZ next, X
            DEX
            if (MI) { break; }
        }
    }

    // The first piece, from after its title. As piece.
    first()
    {
        LDA TitleEnd
        INC A
        INC A
        ASL
        TAY
        JMP words
    }

    // The file's next piece. Out: C set, Y = its first word and word = the end of its words; C clear at the end.
    piece()
    {
        File.NextStream();
        if (NC) { return; }
        LDY #0
        JMP words
    }

    words()
    {
        LDA File.TransferLengthL
        AND #0xFE
        STA word                        // 0: all 256
        LDA File.TransferLengthH
        if (NZ) { SEC return; }
        CPY word
        if (NC) { SEC return; }
        CLC
    }

    // ripe = Time has come to next, unless every mark is made. Preserves Y.
    isRipe()
    {
        STZ ripe
        LDA mark
        CMP # Marks
        if (C) { return; }
        LDA Time
        CMP next
        LDA Time+1
        SBC next+1
        LDA Time+2
        SBC next+2
        if (C) { INC ripe }
    }

    // A mark at the word at Y. Preserves Y.
    make()
    {
        LDX mark
        TYA
        CLC
        ADC at
        STA markAt, X
        LDA at+1
        ADC #0
        STA markAt + 64, X
        LDA at+2
        ADC #0
        STA markAt + 128, X
        LDA Time
        STA markTime, X
        LDA Time+1
        STA markTime + 64, X
        LDA Time+2
        STA markTime + 128, X
        PHY
        TXA
        registers();
        LDY #15
        loop
        {
            LDA Regs, Y
            STA [from], Y
            DEY
            if (MI) { break; }
        }
        INC mark
        LDX #2                          // next = total x mark / 60
        loop
        {
            LDA total, X
            STA ZP.NEXT0, X
            STZ ZP.TOP1, X
            DEX
            if (MI) { break; }
        }
        STZ ZP.NEXT3
        LDA mark
        STA ZP.TOP0
        Long.Mul();
        LDA # Marks
        STA ZP.TOP0
        Long.Div();
        LDX #2
        loop
        {
            LDA ZP.NEXT0, X
            STA next, X
            DEX
            if (MI) { break; }
        }
        PLY
        JMP isRipe
    }
}

unit AsmOut
{
    // cca's output: the Hopper Assembly text it writes, a line at a time, into a 256-byte
    // buffer that goes to the file whenever it fills (File.AppendStream).
    // Lines are indented by `depth` (4 spaces a level) when their first character is written.

    uses "../System/File"

    friend AsmGen, CCA;

    const byte outSlots   = 0x86;
    const byte outBuffer  = outSlots+0;   // the 256-byte buffer
    const byte outBufferL = outSlots+0;
    const byte outBufferH = outSlots+1;
    const byte outCount   = outSlots+2;   // bytes in it
    const byte depth      = outSlots+3;   // the block depth: 4 spaces each
    const byte lineStart  = outSlots+4;   // not zero at the start of a line
    const byte outFailed  = outSlots+5;   // not zero once a write failed
    const byte outText    = outSlots+6;   // Text's string
    const byte outTextL   = outSlots+6;
    const byte outTextH   = outSlots+7;
    const byte outTemp    = outSlots+8;

    // Starts the file at STR. Out: C set if it could (and the buffer was allocated).
    Open()
    {
        File.StartSave();
        if (NC) { return; }
        LDA #0
        STA ZP.ACCL
        LDA #1
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA outBufferL
        LDA ZP.IDXH
        STA outBufferH
        STZ outCount
        STZ depth
        STZ outFailed
        LDA #1
        STA lineStart
        SEC
    }

    // Writes what is in the buffer to the file.
    flush()
    {
        LDA outCount
        if (Z) { return; }
        LDA outBufferL
        STA File.SectorSourceL
        LDA outBufferH
        STA File.SectorSourceH
        LDA outCount
        STA File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        if (NC)
        {
            LDA #1
            STA outFailed
        }
        STZ outCount
    }

    // Finishes the file. Out: C set if every write worked.
    Close()
    {
        flush();
        LDA #File.Flags.Data
        File.EndSave();
        if (NC) { INC outFailed }
        LDA outBufferL
        STA ZP.IDXL
        LDA outBufferH
        STA ZP.IDXH
        Memory.Free();
        LDA outFailed
        if (NZ) { CLC return; }
        SEC
    }

    // Writes the character in A (the line's indent first, at its start).
    // Preserves: X, Y
    Char()
    {
        PHX
        PHY
        PHA
        LDA lineStart
        if (NZ)
        {
            STZ lineStart
            LDA depth
            ASL A
            ASL A
            if (NZ)
            {
                STA outTemp
                loop
                {
                    LDA #' '
                    put();
                    DEC outTemp
                    if (Z) { break; }
                }
            }
        }
        PLA
        PHA
        put();
        PLA
        CMP #0x0A
        if (Z) { STA lineStart }
        PLY
        PLX
    }

    // Writes A to the buffer. Munts: Y
    put()
    {
        LDY outCount
        STA [outBuffer], Y
        INC outCount
        if (Z) { flushFull(); }  // 256 bytes
    }

    // The buffer holds 256 bytes.
    flushFull()
    {
        LDA outBufferL
        STA File.SectorSourceL
        LDA outBufferH
        STA File.SectorSourceH
        STZ File.TransferLengthL
        LDA #1
        STA File.TransferLengthH
        File.AppendStream();
        if (NC)
        {
            LDA #1
            STA outFailed
        }
        STZ outCount
    }

    // Ends the line.
    NewLine()
    {
        LDA #0x0A
        put();
        LDA #1
        STA lineStart
    }

    // Writes a space. Preserves: X, Y
    Space()
    {
        LDA #' '
        Char();
    }

    // Writes the string at A (low), Y (high). Preserves: X
    Text()
    {
        STA outTextL
        STY outTextH
        LDY #0
        loop
        {
            LDA [outText], Y
            if (Z) { break; }
            Char();
            INY
        }
    }

    // Writes the string at STR. Preserves: X
    String()
    {
        LDA ZP.STRL
        LDY ZP.STRH
        Text();
    }

    // Writes A as two hexadecimal digits. Preserves: X, Y
    Hex()
    {
        PHA
        LSR A
        LSR A
        LSR A
        LSR A
        digit();
        PLA
        AND #0x0F
        digit();
    }
    digit()
    {
        CMP #10
        if (C) { ADC #('A' - 11) } else { ADC #'0' }
        Char();
    }

    // Writes A as "0x" and two hexadecimal digits. Preserves: X, Y
    Byte()
    {
        PHA
        LDA #'0'
        Char();
        LDA #'x'
        Char();
        PLA
        Hex();
    }

    // Writes A in decimal (0-255). Preserves: X, Y
    Decimal()
    {
        PHY
        PHX
        LDX #0
        loop
        {
            CMP #100
            if (NC) { break; }
            SBC #100
            INX
        }
        STA outTemp
        CPX #0
        if (NZ)
        {
            TXA
            ORA #'0'
            Char();
            LDX #1          // tens are written now, even 0
        }
        LDA outTemp
        LDY #0
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INY
        }
        STA outTemp
        TYA
        if (Z)
        {
            CPX #0
            if (NZ) { LDA #'0' Char(); }
        }
        else
        {
            ORA #'0'
            Char();
        }
        LDA outTemp
        ORA #'0'
        Char();
        PLX
        PLY
    }
}

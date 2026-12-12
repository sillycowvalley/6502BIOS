unit CFile
{
    // C-style file calls on top of the File unit. There is one FILE*, with the value 1.
    // A name ending in ".COM" is saved as an executable.

    const byte cMode   = ZP.FSOURCEADDRESSL;      // 0 closed, 1 reading, 2 writing
    const byte cType   = ZP.FSOURCEADDRESSH;      // 0x80 if writing an executable ("wx")
    const byte cIndexL = ZP.FDESTINATIONADDRESSL; // read position in FileDataBuffer
    const byte cIndexH = ZP.FDESTINATIONADDRESSH;
    const byte countL  = ZP.M8;                   // FRead / FWrite byte counter
    const byte countH  = ZP.M9;


    // At reset and when a program ends
    Initialize()
    {
        STZ cMode
        File.Close();
    }

    // TOP = 0
    topZero()
    {
        STZ ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
    }

    // TOP = -1, C clear
    topMinusOne()
    {
        LDA #0xFF
        STA ZP.TOP0
        STA ZP.TOP1
        STA ZP.TOP2
        STA ZP.TOP3
        CLC
    }

    // A = mode wanted. Out: C set if NEXT is the FILE* and the file is open in that mode.
    check()
    {
        CMP cMode
        if (NZ) { CLC return; }
        LDA ZP.NEXT0
        CMP #1
        if (NZ) { CLC return; }
        LDA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (NZ) { CLC return; }
        SEC
    }

    // STR = path, NEXT = pointer to "r", "w" or "wx" (write an executable). Out: TOP = 1 (FILE*) or 0.
    Open()
    {
        topZero();
        LDA cMode
        if (NZ) { CLC return; }         // only one file at a time
        LDA [ZP.NEXT]
        File.ToUpper();
        CMP #'R'
        if (Z)
        {
            LDA # File.DirWalkAction.FindFile
            File.StartLoad();
            if (NC) { return; }
            STZ cIndexL
            STZ cIndexH
            STZ File.TransferLengthL    // empty: the first read fetches a sector
            STZ File.TransferLengthH
            LDA #1
        }
        else
        {
            CMP #'W'
            if (NZ) { CLC return; }
            File.StartSave();
            if (NC) { return; }
            LDY #1
            LDA [ZP.NEXT], Y            // "wx": an executable
            File.ToUpper();
            CMP #'X'
            LDA #0
            if (Z) { LDA # File.EntryFlag.Executable }
            STA cType
            LDA #2
        }
        STA cMode
        INC ZP.TOP0
        SEC
    }

    // NEXT = FILE*. Out: TOP = 0, or -1 on failure.
    Close()
    {
        LDA cMode
        if (Z)
        {
            topMinusOne();
            return;
        }
        check();
        if (NC)
        {
            topMinusOne();
            return;
        }
        LDX cMode
        STZ cMode
        topZero();
        CPX #2
        if (NZ)
        {
            File.Close();
            SEC
            return;
        }
        LDA cType
        File.EndSave();
        if (NC) { topMinusOne(); }
    }

    // Out: C set, A = next byte; C clear at the end of the file
    getByte()
    {
        LDA cIndexL
        CMP File.TransferLengthL
        if (Z)
        {
            LDA cIndexH
            CMP File.TransferLengthH
            if (Z)
            {
                File.NextStream();
                if (NC) { return; }     // TransferLength is unchanged: stays at the end
                STZ cIndexL
                STZ cIndexH
            }
        }
        LDX cIndexL
        LDA Buffers.FileDataBuffer, X
        INC cIndexL
        if (Z) { INC cIndexH }
        SEC
    }

    // NEXT = FILE*. Out: TOP = byte 0-255, or -1 at the end of the file or on error.
    GetC()
    {
        LDA #1
        check();
        if (NC)
        {
            topMinusOne();
            return;
        }
        getByte();
        if (NC)
        {
            topMinusOne();
            return;
        }
        PHA
        topZero();
        PLA
        STA ZP.TOP0
        SEC
    }

    // ACC = byte, NEXT = FILE*. Out: TOP = the byte, or -1.
    PutC()
    {
        LDA #2
        check();
        if (NC)
        {
            topMinusOne();
            return;
        }
        LDA ZP.ACCL
        File.AppendByte();
        if (NC)
        {
            topMinusOne();
            return;
        }
        topZero();
        LDA ZP.ACCL
        STA ZP.TOP0
        SEC
    }

    // NEXT = IDY * ACC (the byte count of an FRead / FWrite), countL/H = 0
    byteCount()
    {
        LDA ZP.IDYL
        STA ZP.NEXT0
        LDA ZP.IDYH
        STA ZP.NEXT1
        STZ ZP.NEXT2
        STZ ZP.NEXT3
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Mul();
        STZ countL
        STZ countH
    }

    // TOP = countL/H
    topCount()
    {
        topZero();
        LDA countL
        STA ZP.TOP0
        LDA countH
        STA ZP.TOP1
        SEC
    }

    // IDX = buffer, IDY = element size, ACC = element count, NEXT = FILE*.
    // Out: TOP = bytes read (fewer at the end of the file), or -1. Copies runs straight from
    // FileDataBuffer.
    Read()
    {
        LDA #1
        check();
        if (NC)
        {
            topMinusOne();
            return;
        }
        byteCount();
        loop
        {
            LDA ZP.NEXT0
            ORA ZP.NEXT1
            if (Z) { break; }
            LDA cIndexL
            CMP File.TransferLengthL
            if (Z)
            {
                LDA cIndexH
                CMP File.TransferLengthH
                if (Z)                  // the buffer is used up: the next part of the file
                {
                    File.NextStream();
                    if (NC) { break; }  // the end of the file
                    STZ cIndexL
                    STZ cIndexH
                }
            }
            // n = the bytes left in the buffer (0 = 256), at most NEXT
            SEC
            LDA File.TransferLengthL
            SBC cIndexL
            LDX ZP.NEXT1
            if (Z)
            {
                CMP #0
                if (Z)
                {
                    LDA ZP.NEXT0
                }
                else
                {
                    CMP ZP.NEXT0
                    if (C) { LDA ZP.NEXT0 }
                }
            }
            STA ZP.TEMP
            LDX cIndexL
            LDY #0
            loop
            {
                LDA Buffers.FileDataBuffer, X
                STA [ZP.IDX], Y
                INX
                INY
                CPY ZP.TEMP
                if (Z) { break; }
            }
            STX cIndexL
            LDA ZP.TEMP
            advance();
            CLC                         // cIndexH: 1 once the 256 bytes are used
            LDA cIndexL
            if (Z) { INC cIndexH }
        }
        topCount();
    }

    // A = n bytes moved (0 = 256): IDX += n, NEXT -= n, count += n.
    advance()
    {
        STA ZP.TEMP
        CLC
        ADC ZP.IDXL
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
        SEC
        LDA ZP.NEXT0
        SBC ZP.TEMP
        STA ZP.NEXT0
        if (NC) { DEC ZP.NEXT1 }
        CLC
        LDA countL
        ADC ZP.TEMP
        STA countL
        if (C) { INC countH }
        LDA ZP.TEMP
        if (Z)                          // 256
        {
            INC ZP.IDXH
            DEC ZP.NEXT1
            INC countH
        }
    }

    // IDX = buffer, IDY = element size, ACC = element count, NEXT = FILE*.
    // Out: TOP = bytes written, or -1 if not all could be written. One AppendStream.
    Write()
    {
        LDA #2
        check();
        if (NC)
        {
            topMinusOne();
            return;
        }
        byteCount();
        LDA ZP.IDXL
        STA File.SectorSourceL
        LDA ZP.IDXH
        STA File.SectorSourceH
        LDA ZP.NEXT0
        STA File.TransferLengthL
        STA countL
        LDA ZP.NEXT1
        STA File.TransferLengthH
        STA countH
        File.AppendStream();
        if (NC)
        {
            topMinusOne();
            return;
        }
        CLC                             // IDX past the bytes written, NEXT = 0
        LDA ZP.IDXL
        ADC countL
        STA ZP.IDXL
        LDA ZP.IDXH
        ADC countH
        STA ZP.IDXH
        STZ ZP.NEXT0
        STZ ZP.NEXT1
        topCount();
    }
}

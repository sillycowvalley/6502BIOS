unit CFile
{
    // C-style file calls on top of the File unit. There is one FILE*, with the value 1.
    // A name ending in ".COM" is saved as an executable.

    const byte cMode   = ZP.FSOURCEADDRESSL;      // 0 closed, 1 reading, 2 writing
    const byte cType   = ZP.FSOURCEADDRESSH;      // 0x80 if writing a .COM file
    const byte cIndexL = ZP.FDESTINATIONADDRESSL; // read position in FileDataBuffer
    const byte cIndexH = ZP.FDESTINATIONADDRESSH;
    const byte countL  = ZP.M8;                   // FRead / FWrite byte counter
    const byte countH  = ZP.M9;

    const string comExtension = ".COM";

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

    // STR = filename, NEXT = pointer to "r" or "w". Out: TOP = 1 (FILE*) or 0.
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
            LDA #(comExtension % 256)
            STA ZP.IDYL
            LDA #(comExtension / 256)
            STA ZP.IDYH
            File.EndsWith();
            LDA #0
            ROR A                       // 0x80 if .COM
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
                if (NC)
                {
                    STZ cIndexL         // TransferLength is 0 now: stay at the end
                    STZ cIndexH
                    return;
                }
                STZ cIndexL
                STZ cIndexH
            }
        }
        LDX cIndexL
        LDA Address.FileDataBuffer, X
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

    // NEXT = 0? Out: Z set when NEXT0/1 = 0; else counts one byte (NEXT - 1, count + 1)
    countDown()
    {
        LDA ZP.NEXT0
        ORA ZP.NEXT1
        if (Z) { return; }
        LDA ZP.NEXT0
        if (Z) { DEC ZP.NEXT1 }
        DEC ZP.NEXT0
        INC countL
        if (Z) { INC countH }
        LDA #1                          // NZ
    }

    // IDX = buffer, IDY = element size, ACC = element count, NEXT = FILE*.
    // Out: TOP = bytes read (fewer at the end of the file), or -1.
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
            getByte();
            if (NC) { break; }
            STA [ZP.IDX]
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            countDown();
        }
        topCount();
    }

    // IDX = buffer, IDY = element size, ACC = element count, NEXT = FILE*.
    // Out: TOP = bytes written, or -1 if not all could be written.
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
        loop
        {
            LDA ZP.NEXT0
            ORA ZP.NEXT1
            if (Z) { break; }
            LDA [ZP.IDX]
            File.AppendByte();
            if (NC)
            {
                topMinusOne();
                return;
            }
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            countDown();
        }
        topCount();
    }
}

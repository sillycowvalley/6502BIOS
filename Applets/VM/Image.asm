unit Image
{
    // vasm's output: the program file (Applets/VM/Docs/VM.md) built in the heap. The image grows
    // in a block that doubles when it is full, the 12-byte header first; the fixups (each the
    // image offset of a word the VM relocates) go in a block of their own.

    const byte imageSlots = 0x60; // 0x60..0x6F

    const byte block     = imageSlots+0;   // the header, then the image
    const byte blockL    = imageSlots+0;
    const byte blockH    = imageSlots+1;
    const byte used      = imageSlots+2;   // bytes of the block in use
    const byte usedL     = imageSlots+2;
    const byte usedH     = imageSlots+3;
    const byte capacity  = imageSlots+4;
    const byte capacityL = imageSlots+4;
    const byte capacityH = imageSlots+5;
    const byte fixups    = imageSlots+6;   // the fixups' block
    const byte fixupsL   = imageSlots+6;
    const byte fixupsH   = imageSlots+7;
    const byte fixupCount  = imageSlots+8; // how many (2 bytes)
    const byte fixupCountL = imageSlots+8;
    const byte fixupCountH = imageSlots+9;
    const byte OutOfMemory = imageSlots+10; // not 0 once a byte or a fixup could not be kept
    const byte theByte   = imageSlots+11;
    const byte pointer   = imageSlots+12;   // scratch
    const byte pointerL  = imageSlots+12;
    const byte pointerH  = imageSlots+13;
    const byte Flags     = imageSlots+14;   // the header's flags: bit 0, it needs the float part

    const byte headerSize  = 12;
    const uint fixupsSize  = 2048;          // 1024 fixups

    // The blocks: 4K for the image, the fixups'. C if done.
    Initialize()
    {
        STZ OutOfMemory
        STZ Flags
        STZ fixupCountL
        STZ fixupCountH
        LDA #(fixupsSize % 256)
        STA ZP.ACCL
        LDA #(fixupsSize / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA fixupsL
        LDA ZP.IDXH
        STA fixupsH
        STZ capacityL
        LDA #0x10
        STA capacityH
        STZ ZP.ACCL
        STA ZP.ACCH
        Memory.AllocateRaw();          // written before it is read
        if (NC) { return; }
        LDA ZP.IDXL
        STA blockL
        LDA ZP.IDXH
        STA blockH
        LDA # headerSize
        STA usedL
        STZ usedH
        SEC
    }

    // TOP = the image offset of the next byte
    Offset()
    {
        SEC
        LDA usedL
        SBC # headerSize
        STA ZP.TOP0
        LDA usedH
        SBC #0
        STA ZP.TOP1
    }

    // pointer = block + headerSize + TOP (the image offset in TOP)
    at()
    {
        CLC
        LDA ZP.TOP0
        ADC blockL
        STA pointerL
        LDA ZP.TOP1
        ADC blockH
        STA pointerH
        CLC
        LDA pointerL
        ADC # headerSize
        STA pointerL
        if (C) { INC pointerH }
    }

    // The byte A at image offset TOP
    PatchByte()
    {
        PHA
        at();
        PLA
        STA [pointer]
    }

    // The word ACC at image offset TOP
    PatchWord()
    {
        at();
        LDA ZP.ACCL
        STA [pointer]
        PHY
        LDY #1
        LDA ZP.ACCH
        STA [pointer], Y
        PLY
    }

    // A word in the image at TOP
    ReadWord()
    {
        at();
        LDA [pointer]
        STA ZP.ACCL
        PHY
        LDY #1
        LDA [pointer], Y
        STA ZP.ACCH
        PLY
    }

    // The block twice as large, the image copied. C if done.
    grow()
    {
        ASL capacityL
        ROL capacityH
        if (C)
        {
            CLC
            return;
        }
        LDA capacityL
        STA ZP.ACCL
        LDA capacityH
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA blockL                 // pointer and IDY: the old block
        STA pointerL
        STA ZP.IDYL
        LDA blockH
        STA pointerH
        STA ZP.IDYH
        LDA ZP.IDXL
        STA blockL
        LDA ZP.IDXH
        STA blockH
        LDA usedL                  // ACC: its bytes
        STA ZP.ACCL
        LDA usedH
        STA ZP.ACCH
        LDY #0
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA [ZP.IDY], Y
            STA [ZP.IDX], Y
            INY
            if (Z)
            {
                INC ZP.IDYH
                INC ZP.IDXH
            }
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        LDA pointerL               // the old block back
        STA ZP.IDXL
        LDA pointerH
        STA ZP.IDXH
        Memory.Free();
        SEC
    }

    // A to the image. NC (and OutOfMemory set) when there is no room.
    Emit()
    {
        STA theByte
        LDA usedH
        CMP capacityH
        if (Z)
        {
            LDA usedL
            CMP capacityL
        }
        if (C)
        {
            PHY
            PHX
            grow();
            PLX
            PLY
            if (NC)
            {
                LDA #1
                STA OutOfMemory
                CLC
                return;
            }
        }
        CLC
        LDA usedL
        ADC blockL
        STA pointerL
        LDA usedH
        ADC blockH
        STA pointerH
        LDA theByte
        STA [pointer]
        INC usedL
        if (Z) { INC usedH }
        SEC
    }

    // The image offset TOP is a fixup
    AddFixup()
    {
        LDA fixupCountH
        CMP #(fixupsSize / 512)
        if (C)
        {
            LDA #1
            STA OutOfMemory
            return;
        }
        LDA fixupCountL           // pointer = fixups + 2 * count
        ASL A
        STA pointerL
        LDA fixupCountH
        ROL A
        STA pointerH
        CLC
        LDA pointerL
        ADC fixupsL
        STA pointerL
        LDA pointerH
        ADC fixupsH
        STA pointerH
        LDA ZP.TOP0
        STA [pointer]
        PHY
        LDY #1
        LDA ZP.TOP1
        STA [pointer], Y
        PLY
        INC fixupCountL
        if (Z) { INC fixupCountH }
    }

    // The header's word at Y: ACC
    headerWord()
    {
        LDA ZP.ACCL
        STA [block], Y
        INY
        LDA ZP.ACCH
        STA [block], Y
        INY
    }

    // Saves the file STR with the VM flag: TOP = the globals' size, NEXT = the entry's offset.
    // C if done.
    Save()
    {
        LDY #0
        LDA #'H'
        STA [block], Y
        INY
        LDA #'B'
        STA [block], Y
        INY
        LDA #1
        STA [block], Y
        INY
        LDA Flags
        STA [block], Y
        INY
        SEC                        // the image's size
        LDA usedL
        SBC # headerSize
        STA ZP.ACCL
        LDA usedH
        SBC #0
        STA ZP.ACCH
        headerWord();
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        headerWord();
        LDA ZP.NEXT0
        STA ZP.ACCL
        LDA ZP.NEXT1
        STA ZP.ACCH
        headerWord();
        LDA fixupCountL
        STA ZP.ACCL
        LDA fixupCountH
        STA ZP.ACCH
        headerWord();

        LDA # File.FileType.Any
        File.Exists();
        if (C) { File.Delete(); }
        File.StartSave();
        if (NC) { return; }
        LDA blockL
        STA File.SectorSourceL
        LDA blockH
        STA File.SectorSourceH
        LDA usedL
        STA File.TransferLengthL
        LDA usedH
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { return; }
        LDA fixupCountL
        ORA fixupCountH
        if (NZ)
        {
            LDA fixupsL
            STA File.SectorSourceL
            LDA fixupsH
            STA File.SectorSourceH
            LDA fixupCountL
            ASL A
            STA File.TransferLengthL
            LDA fixupCountH
            ROL A
            STA File.TransferLengthH
            File.AppendStream();
            if (NC) { return; }
        }
        LDA # File.Flags.VM        // a Hopper VM program: the shell runs it through vm
        File.EndSave();
    }
}

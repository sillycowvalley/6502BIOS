unit ForwardRefs
{
    // vasm's names used before they are known: a label later in the same function (patched when
    // it is defined), or a function, data or global (patched at the end, ResolveAll). A global
    // waits for the end even when it is known: its address follows the whole image.

    const byte forwardSlots = 0xB0; // 0xB0..0xBF

    const byte refsHead     = forwardSlots+0;
    const byte refsHeadL    = forwardSlots+0;
    const byte refsHeadH    = forwardSlots+1;
    const byte refsCurrent  = forwardSlots+2;
    const byte refsCurrentL = forwardSlots+2;
    const byte refsCurrentH = forwardSlots+3;
    const byte Function     = forwardSlots+4;   // the function being assembled (Parser sets it)
    const byte refKind      = forwardSlots+5;
    const byte valueL       = forwardSlots+6;   // where the name is
    const byte valueH       = forwardSlots+7;
    const byte imageEndL    = forwardSlots+8;   // the image's size, for globals
    const byte imageEndH    = forwardSlots+9;
    const byte lineL        = forwardSlots+10;
    const byte lineH        = forwardSlots+11;
    const byte savedL       = forwardSlots+12;
    const byte savedH       = forwardSlots+13;

    // A node:
    const byte iNext     = 0;    // the next node (2)
    const byte iOffset   = 2;    // the image offset to patch (2)
    const byte iKind     = 4;    // bit 0: a relative byte, else an address word; bit 7: done
    const byte iFunction = 5;    // the function it is in
    const byte iLine     = 6;    // the source line (2)
    const byte iName     = 8;    // the name, null-terminated

    const string errUnknownName  = "Undefined symbol ";
    const string errUnknownLabel = "Undefined label ";
    const string ErrOutOfReach   = "Label out of reach ";
    const string errConstAfter   = "Constant defined after its use ";
    const string msgOnLine       = " on line ";

    Initialize()
    {
        STZ refsHeadL
        STZ refsHeadH
    }

    Dispose()
    {
        loop
        {
            LDA refsHeadL
            ORA refsHeadH
            if (Z) { break; }
            LDA refsHeadL
            STA ZP.IDXL
            LDA refsHeadH
            STA ZP.IDXH
            LDY # iNext
            LDA [ZP.IDX], Y
            STA refsHeadL
            INY
            LDA [ZP.IDX], Y
            STA refsHeadH
            Memory.Free();
        }
    }

    // A reference to the name STR at image offset TOP: A = 1 relative, 0 an address; the line
    // in ACC. C if kept.
    Add()
    {
        STA refKind
        LDA ZP.ACCL
        STA lineL
        LDA ZP.ACCH
        STA lineH
        String.Length();
        CLC
        ADC #(iName + 1)
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { return; }
        LDY # iNext
        LDA refsHeadL
        STA [ZP.IDX], Y
        INY
        LDA refsHeadH
        STA [ZP.IDX], Y
        INY
        LDA ZP.TOP0
        STA [ZP.IDX], Y
        INY
        LDA ZP.TOP1
        STA [ZP.IDX], Y
        INY
        LDA refKind
        STA [ZP.IDX], Y
        INY
        LDA Function
        STA [ZP.IDX], Y
        INY
        LDA lineL
        STA [ZP.IDX], Y
        INY
        LDA lineH
        STA [ZP.IDX], Y
        LDA ZP.IDXL
        STA refsHeadL
        PHA
        LDA ZP.IDXH
        STA refsHeadH
        STA ZP.IDYH                // IDY: the node's name
        PLA
        CLC
        ADC # iName
        STA ZP.IDYL
        if (C) { INC ZP.IDYH }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA [ZP.IDY], Y
            if (Z) { break; }
            INY
        }
        SEC
    }

    // IDX = the node refsCurrent; NEXT = its name
    node()
    {
        LDA refsCurrentL
        STA ZP.IDXL
        LDA refsCurrentH
        STA ZP.IDXH
        CLC
        LDA ZP.IDXL
        ADC # iName
        STA ZP.NEXT0
        LDA ZP.IDXH
        ADC #0
        STA ZP.NEXT1
    }

    // refsCurrent = the next node
    following()
    {
        LDY # iNext
        LDA [ZP.IDX], Y
        STA refsCurrentL
        INY
        LDA [ZP.IDX], Y
        STA refsCurrentH
    }

    // Patches the node IDX with valueL/H. C if done (a relative one out of reach: NC).
    patch()
    {
        LDY # iKind
        LDA [ZP.IDX], Y
        ORA #0x80
        STA [ZP.IDX], Y
        LDY # iOffset
        LDA [ZP.IDX], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP1
        LDY # iKind
        LDA [ZP.IDX], Y
        AND #1
        if (Z)
        {
            LDA valueL
            STA ZP.ACCL
            LDA valueH
            STA ZP.ACCH
            Image.PatchWord();
            SEC
            return;
        }
        // value - (offset + 1), -128..127
        SEC
        LDA valueL
        SBC ZP.TOP0
        STA ZP.ACCL
        LDA valueH
        SBC ZP.TOP1
        STA ZP.ACCH
        LDA ZP.ACCL
        if (Z) { DEC ZP.ACCH }
        DEC ZP.ACCL
        LDA ZP.ACCL
        ASL A                      // the high byte must be the low byte's sign
        LDA ZP.ACCH
        ADC #0
        if (NZ)
        {
            LDA #(ErrOutOfReach % 256)
            STA ZP.STRL
            LDA #(ErrOutOfReach / 256)
            STA ZP.STRH
            report();
            CLC
            return;
        }
        LDA ZP.ACCL
        Image.PatchByte();
        SEC
    }

    // Prints STR, the node IDX's name and its line
    report()
    {
        Print.String();
        LDA ZP.NEXT0
        STA ZP.STRL
        LDA ZP.NEXT1
        STA ZP.STRH
        Print.String();
        LDA #(msgOnLine % 256)
        STA ZP.STRL
        LDA #(msgOnLine / 256)
        STA ZP.STRH
        Print.String();
        LDY # iLine
        LDA [ZP.IDX], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        Print.NewLine();
    }

    // The label STR is at image offset TOP: its references in this function are patched.
    // C if all were.
    PatchLabel()
    {
        LDA ZP.TOP0
        STA valueL
        LDA ZP.TOP1
        STA valueH
        LDA ZP.STRL
        STA savedL
        LDA ZP.STRH
        STA savedH
        LDA refsHeadL
        STA refsCurrentL
        LDA refsHeadH
        STA refsCurrentH
        loop
        {
            LDA refsCurrentL
            ORA refsCurrentH
            if (Z)
            {
                SEC
                break;
            }
            node();
            LDY # iKind
            LDA [ZP.IDX], Y
            if (PL)                // not done yet
            {
                LDY # iFunction
                LDA [ZP.IDX], Y
                CMP Function
                if (Z)
                {
                    String.Compare();     // STR == NEXT
                    if (C)
                    {
                        patch();
                        if (NC) { break; }
                        LDA savedL
                        STA ZP.STRL
                        LDA savedH
                        STA ZP.STRH
                    }
                }
            }
            following();
        }
    }

    // The end of the source: TOP = the image's size. Every reference left is a function, data
    // or a global. C if all were found.
    ResolveAll()
    {
        LDA ZP.TOP0
        STA imageEndL
        LDA ZP.TOP1
        STA imageEndH
        LDA refsHeadL
        STA refsCurrentL
        LDA refsHeadH
        STA refsCurrentH
        loop
        {
            LDA refsCurrentL
            ORA refsCurrentH
            if (Z)
            {
                SEC
                break;
            }
            node();
            LDY # iKind
            LDA [ZP.IDX], Y
            if (PL)
            {
                AND #1
                if (NZ)
                {
                    LDA #(errUnknownLabel % 256)
                    STA ZP.STRL
                    LDA #(errUnknownLabel / 256)
                    STA ZP.STRH
                    report();
                    CLC
                    break;
                }
                LDA ZP.NEXT0
                STA ZP.STRL
                LDA ZP.NEXT1
                STA ZP.STRH
                LDA ZP.IDXL
                PHA
                LDA ZP.IDXH
                PHA
                Symbols.FindSymbol();      // TOP = its value, A = its type
                TAX
                PLA
                STA ZP.IDXH
                PLA
                STA ZP.IDXL
                if (NC)
                {
                    LDA #(errUnknownName % 256)
                    STA ZP.STRL
                    LDA #(errUnknownName / 256)
                    STA ZP.STRH
                    report();
                    CLC
                    break;
                }
                TXA
                AND # Symbols.SymbolType.Mask
                CMP # Symbols.SymbolType.Constant
                if (Z)
                {
                    LDA #(errConstAfter % 256)
                    STA ZP.STRL
                    LDA #(errConstAfter / 256)
                    STA ZP.STRH
                    report();
                    CLC
                    break;
                }
                CMP # Symbols.SymbolType.Global
                if (Z)
                {
                    CLC
                    LDA ZP.TOP0
                    ADC imageEndL
                    STA ZP.TOP0
                    LDA ZP.TOP1
                    ADC imageEndH
                    STA ZP.TOP1
                }
                LDA ZP.TOP0
                STA valueL
                LDA ZP.TOP1
                STA valueH
                patch();
            }
            following();
        }
    }
}

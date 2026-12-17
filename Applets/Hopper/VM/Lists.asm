unit Lists
{
    friend Objects;
    friend Dicts;

    // The VM's lists (Applets/Hopper/VM/Docs/HVM.md): an object of type 4 whose elements follow its header,
    // 2 bytes each (a word, an object) or 4 (a long), in a block with room for more; full, it moves
    // to a block twice as large. A list that changes while something else holds it is copied
    // first. A change reaches the list through the variable that holds it, G0: a slot when G0H is
    // 0, else a global's address, so the variable takes the new block.
    //
    //   0 count (2)   2 type (4)   3 the elements' kind (1 a word, 2 a long, 3 an object)
    //   4 length (2)   6 capacity (2)   8 the elements
    //
    // Called with Y free (the handler keeps it in PCY). Scratch: O0, O1, O2, LEN, T0..T5, ACC.

    const byte typeList       = 4;
    const byte kindLong       = 2;
    const byte kindObject     = 3;
    const byte offsetKind     = 3;
    const byte offsetLength   = 4;
    const byte offsetCapacity = 6;
    const byte offsetItems    = 8;
    const byte firstCapacity  = 4;

    // ACC = 8 + LEN elements of kind T3 (bytes)
    blockSize()
    {
        LDA Runtime.LENL
        STA ZP.ACCL
        LDA Runtime.LENH
        STA ZP.ACCH
        ASL ZP.ACCL
        ROL ZP.ACCH
        LDA Runtime.T3
        CMP # kindLong
        if (Z)
        {
            ASL ZP.ACCL
            ROL ZP.ACCH
        }
        CLC
        LDA ZP.ACCL
        ADC # offsetItems
        STA ZP.ACCL
        if (C) { INC ZP.ACCH }
    }

    // O1 = a new empty list of kind T3, room for 4
    New()
    {
        LDA # firstCapacity
        STA Runtime.LENL
        STZ Runtime.LENH
        blockSize();
        Objects.allocate();
        LDY # Objects.offsetType
        LDA # typeList
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T3
        STA [Runtime.O1], Y
        LDY # offsetCapacity
        LDA # firstCapacity
        STA [Runtime.O1], Y
    }

    // O1 = the element LEN of the list O0 (kind T3)
    element()
    {
        LDA Runtime.LENL
        STA Runtime.O1L
        LDA Runtime.LENH
        STA Runtime.O1H
        ASL Runtime.O1L
        ROL Runtime.O1H
        LDA Runtime.T3
        CMP # kindLong
        if (Z)
        {
            ASL Runtime.O1L
            ROL Runtime.O1H
        }
        CLC
        LDA Runtime.O1L
        ADC Runtime.O0L
        STA Runtime.O1L
        LDA Runtime.O1H
        ADC Runtime.O0H
        STA Runtime.O1H
        CLC
        LDA Runtime.O1L
        ADC # offsetItems
        STA Runtime.O1L
        if (C) { INC Runtime.O1H }
    }

    // LEN = the word at X (an index); C if it is the list O0's length or more
    indexAtX()
    {
        LDA Runtime.VSLO, X
        STA Runtime.LENL
        LDA Runtime.VSHI, X
        STA Runtime.LENH
        LDY # (offsetLength + 1)
        LDA Runtime.LENH
        CMP [Runtime.O0], Y
        if (Z)
        {
            DEY
            LDA Runtime.LENL
            CMP [Runtime.O0], Y
        }
    }

    // O0 = the list in the variable G0
    load()
    {
        LDA Runtime.G0H
        if (Z)
        {
            LDY Runtime.G0L
            LDA Runtime.VSLO, Y
            STA Runtime.O0L
            LDA Runtime.VSHI, Y
            STA Runtime.O0H
            return;
        }
        LDA [Runtime.G0]
        STA Runtime.O0L
        LDY #1
        LDA [Runtime.G0], Y
        STA Runtime.O0H
    }

    // G0 = the reference at X (a slot, or a global's address)
    reference()
    {
        LDA Runtime.VSLO, X
        STA Runtime.G0L
        LDA Runtime.VSHI, X
        STA Runtime.G0H
    }

    // The list in the variable G0, made ready for a change that adds A elements: its own (copied
    // if anything else holds it) and with room. O0 = the list, its kind in T3.
    Prepare()
    {
        STA Runtime.T4                     // 0 or 1 more
        load();
        LDY # offsetKind
        LDA [Runtime.O0], Y
        STA Runtime.T3
        // shared?
        STZ Runtime.T5
        LDY #1
        LDA [Runtime.O0], Y
        if (Z)
        {
            LDA [Runtime.O0]
            CMP #1
        }
        if (NZ) { INC Runtime.T5 }
        // LEN = the length + T4; room?
        CLC
        LDY # offsetLength
        LDA [Runtime.O0], Y
        ADC Runtime.T4
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        ADC #0
        STA Runtime.LENH
        LDY # (offsetCapacity + 1)
        LDA [Runtime.O0], Y
        CMP Runtime.LENH
        if (Z)
        {
            DEY
            LDA [Runtime.O0], Y
            CMP Runtime.LENL
        }
        // C: capacity >= what is needed
        if (C)
        {
            LDA Runtime.T5
            if (Z) { return; }             // its own, with room
            // a copy of the same capacity
            LDY # offsetCapacity
            LDA [Runtime.O0], Y
            STA Runtime.LENL
            INY
            LDA [Runtime.O0], Y
            STA Runtime.LENH
        }
        else
        {
            // twice the capacity (4 at least)
            LDY # offsetCapacity
            LDA [Runtime.O0], Y
            ASL A
            STA Runtime.LENL
            INY
            LDA [Runtime.O0], Y
            ROL A
            STA Runtime.LENH
            if (C) { Runtime.Overflow(); }
            LDA Runtime.LENH
            if (Z)
            {
                LDA Runtime.LENL
                CMP # firstCapacity
                if (NC)
                {
                    LDA # firstCapacity
                    STA Runtime.LENL
                }
            }
        }
        LDA Runtime.LENL
        PHA
        LDA Runtime.LENH
        PHA
        blockSize();
        Objects.allocate();                // O1: the new block
        PLA
        LDY # (offsetCapacity + 1)
        STA [Runtime.O1], Y
        PLA
        DEY
        STA [Runtime.O1], Y
        // its type, kind and length, and the elements
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        STA [Runtime.O1], Y
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        STA [Runtime.O1], Y
        LDY # Objects.offsetType
        LDA [Runtime.O0], Y
        STA [Runtime.O1], Y
        INY
        LDA [Runtime.O0], Y
        STA [Runtime.O1], Y
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        LDA Runtime.LENL                   // LEN elements, in bytes
        PHA
        LDA Runtime.LENH
        PHA
        blockSize();
        SEC
        LDA ZP.ACCL
        SBC # offsetItems
        STA Runtime.LENL
        LDA ZP.ACCH
        SBC #0
        STA Runtime.LENH
        CLC
        LDA Runtime.O0L
        ADC # offsetItems
        STA Runtime.O0L
        if (C) { INC Runtime.O0H }
        CLC
        LDA Runtime.O1L
        ADC # offsetItems
        STA Runtime.O2L
        LDA Runtime.O1H
        ADC #0
        STA Runtime.O2H
        Objects.copy();
        PLA
        STA Runtime.LENH
        PLA
        STA Runtime.LENL
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        LDA Runtime.T5
        if (Z)
        {
            // its own: the old block goes, its elements now the new block's
            LDA Runtime.O0L
            STA ZP.IDXL
            LDA Runtime.O0H
            STA ZP.IDXH
            PHX
            Memory.Free();
            PLX
        }
        else
        {
            // shared: the old block loses the variable; the copy's objects gain a holder
            Objects.Release();
            LDA Runtime.O1L
            STA Runtime.O0L
            LDA Runtime.O1H
            STA Runtime.O0H
            LDA Runtime.T3
            CMP # kindObject
            if (Z) { holdElements(); }
        }
        LDA Runtime.O1L
        STA Runtime.O0L
        LDA Runtime.O1H
        STA Runtime.O0H
        Objects.storeInVariable();
    }

    // Each object element of the list O0 (LEN of them) gains (A = 0) or loses (A = 1) a holder.
    // Keeps O0.
    holdElements()
    {
        LDA #0
        eachElement();
    }
    releaseElements()
    {
        LDA #1
        eachElement();
    }
    eachElement()
    {
        STA Runtime.T4
        LDA Runtime.O0L
        STA Runtime.O2L
        LDA Runtime.O0H
        STA Runtime.O2H
        CLC
        LDA Runtime.O2L
        ADC # offsetItems
        STA Runtime.O2L
        if (C) { INC Runtime.O2H }
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        loop
        {
            LDA Runtime.LENL
            ORA Runtime.LENH
            if (Z) { break; }
            LDA [Runtime.O2]
            STA Runtime.O0L
            LDY #1
            LDA [Runtime.O2], Y
            STA Runtime.O0H
            LDA Runtime.O2L
            PHA
            LDA Runtime.O2H
            PHA
            LDA Runtime.LENL
            PHA
            LDA Runtime.LENH
            PHA
            LDA Runtime.T4
            PHA
            if (Z) { Objects.AddRef(); } else { Objects.Release(); }
            PLA
            STA Runtime.T4
            PLA
            STA Runtime.LENH
            PLA
            STA Runtime.LENL
            PLA
            STA Runtime.O2H
            PLA
            STA Runtime.O2L
            CLC
            LDA Runtime.O2L
            ADC #2
            STA Runtime.O2L
            if (C) { INC Runtime.O2H }
            LDA Runtime.LENL
            if (Z) { DEC Runtime.LENH }
            DEC Runtime.LENL
        }
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
    }

    // The list O0, going: its object elements lose it as a holder. Keeps O0, O2, LEN, T3..T5, X.
    ReleaseElements()
    {
        LDY # offsetKind
        LDA [Runtime.O0], Y
        CMP # kindObject
        if (NZ) { return; }
        LDA Runtime.O2L
        PHA
        LDA Runtime.O2H
        PHA
        LDA Runtime.LENL
        PHA
        LDA Runtime.LENH
        PHA
        LDA Runtime.T3
        PHA
        LDA Runtime.T4
        PHA
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        releaseElements();
        PLA
        STA Runtime.T4
        PLA
        STA Runtime.T3
        PLA
        STA Runtime.LENH
        PLA
        STA Runtime.LENL
        PLA
        STA Runtime.O2H
        PLA
        STA Runtime.O2L
    }

    // The value at X (a long: X and X+1) into the element O1 (kind T3); an object element lets
    // the old one go. X past the value.
    store()
    {
        LDA Runtime.T3
        CMP # kindLong
        if (Z)
        {
            LDY #0
            LDA Runtime.VSLO, X
            STA [Runtime.O1], Y
            INY
            LDA Runtime.VSHI, X
            STA [Runtime.O1], Y
            INY
            LDA Runtime.VSLO1, X
            STA [Runtime.O1], Y
            INY
            LDA Runtime.VSHI1, X
            STA [Runtime.O1], Y
            INX
            INX
            return;
        }
        CMP # kindObject
        if (Z)
        {
            LDA [Runtime.O1]
            STA Runtime.O0L
            LDY #1
            LDA [Runtime.O1], Y
            STA Runtime.O0H
            LDA Runtime.VSLO, X
            STA [Runtime.O1]
            LDA Runtime.VSHI, X
            STA [Runtime.O1], Y
            INX
            Objects.Release();
            return;
        }
        LDA Runtime.VSLO, X
        STA [Runtime.O1]
        LDY #1
        LDA Runtime.VSHI, X
        STA [Runtime.O1], Y
        INX
    }

    // T3 = the kind (the operand); T2 = the value's slots (2 for a long)
    Slots()
    {
        LDA #1
        LDY Runtime.T3
        CPY # kindLong
        if (Z) { LDA #2 }
        STA Runtime.T2
    }

    // the list, then the index on top: the element in their place (an object gains a holder); the
    // list let go; out of range: fault 0x01
    Get()
    {
        LDA Runtime.VSLO1, X
        STA Runtime.O0L
        LDA Runtime.VSHI1, X
        STA Runtime.O0H
        indexAtX();
        if (C) { Runtime.ListIndex(); }
        element();
        INX                                // the list's slot
        LDA Runtime.T3
        CMP # kindLong
        if (Z)
        {
            LDY #2
            LDA [Runtime.O1], Y
            STA Runtime.VSLO, X
            INY
            LDA [Runtime.O1], Y
            STA Runtime.VSHI, X
            DEX
            LDA [Runtime.O1]
            STA Runtime.VSLO, X
            LDY #1
            LDA [Runtime.O1], Y
            STA Runtime.VSHI, X
        }
        else
        {
            LDA [Runtime.O1]
            STA Runtime.VSLO, X
            LDY #1
            LDA [Runtime.O1], Y
            STA Runtime.VSHI, X
            LDA Runtime.T3
            CMP # kindObject
            if (Z)
            {
                LDA Runtime.O0L
                PHA
                LDA Runtime.O0H
                PHA
                LDA Runtime.VSLO, X
                STA Runtime.O0L
                LDA Runtime.VSHI, X
                STA Runtime.O0H
                Objects.AddRef();
                PLA
                STA Runtime.O0H
                PLA
                STA Runtime.O0L
            }
        }
        Objects.Release();
    }

    // the reference, the index, the value on top: the element = the value
    Set()
    {
        PHX
        TXA
        CLC
        ADC Runtime.T2
        TAX
        LDA Runtime.VSLO1, X               // the reference
        STA Runtime.G0L
        LDA Runtime.VSHI1, X
        STA Runtime.G0H
        LDA #0
        Prepare();
        indexAtX();
        if (C) { Runtime.ListIndex(); }
        element();
        PLX
        store();
        INX                                // the index
        INX                                // the reference
    }

    // the reference, the value on top: the value added at the end
    Append()
    {
        PHX
        TXA
        CLC
        ADC Runtime.T2
        TAX
        reference();
        LDA #1
        Prepare();
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        CLC
        ADC #1
        STA [Runtime.O0], Y
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        ADC #0
        STA [Runtime.O0], Y
        element();
        // the new element holds nothing yet: a removed one's old reference may still be there
        LDA #0
        STA [Runtime.O1]
        LDY #1
        STA [Runtime.O1], Y
        PLX
        store();
        INX                                // the reference
    }

    // the reference, the index, the value on top: the value put in at the index (0 to the length)
    Insert()
    {
        PHX
        TXA
        CLC
        ADC Runtime.T2
        TAX
        LDA Runtime.VSLO1, X
        STA Runtime.G0L
        LDA Runtime.VSHI1, X
        STA Runtime.G0H
        LDA #1
        Prepare();
        indexAtX();                        // index > length: fault
        if (C)
        {
            if (NZ) { Runtime.ListIndex(); }
        }
        // move the elements from the index up one: LEN bytes from the end down
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.T0
        INY
        LDA [Runtime.O0], Y
        STA Runtime.T1
        element();                         // O1: the index's element
        LDA Runtime.O1L
        PHA
        LDA Runtime.O1H
        PHA
        LDA Runtime.T0                     // O2: the end
        STA Runtime.LENL
        LDA Runtime.T1
        STA Runtime.LENH
        LDA Runtime.O1L
        PHA
        LDA Runtime.O1H
        PHA
        element();
        LDA Runtime.O1L
        STA Runtime.O2L
        LDA Runtime.O1H
        STA Runtime.O2H
        PLA
        STA Runtime.O1H
        PLA
        STA Runtime.O1L
        shiftUp();
        INC Runtime.T0                     // one more
        if (Z) { INC Runtime.T1 }
        LDY # offsetLength
        LDA Runtime.T0
        STA [Runtime.O0], Y
        INY
        LDA Runtime.T1
        STA [Runtime.O0], Y
        PLA
        STA Runtime.O1H
        PLA
        STA Runtime.O1L
        // the new element holds nothing yet: an object one must not let go of what moved up
        LDA #0
        STA [Runtime.O1]
        LDY #1
        STA [Runtime.O1], Y
        PLX
        store();
        INX                                // the index
        INX                                // the reference
    }

    // The bytes from O1 to O2 (the end) move up by one element (2 bytes, 4 for a long), last first
    shiftUp()
    {
        LDY #2
        LDA Runtime.T3
        CMP # kindLong
        if (Z) { LDY #4 }
        STY Runtime.T4                     // the element's size
        loop
        {
            LDA Runtime.O2L
            CMP Runtime.O1L
            if (Z)
            {
                LDA Runtime.O2H
                CMP Runtime.O1H
                if (Z) { break; }
            }
            // O2 one byte back, then the byte moves up by the size
            LDA Runtime.O2L
            if (Z) { DEC Runtime.O2H }
            DEC Runtime.O2L
            LDA [Runtime.O2]
            LDY Runtime.T4
            STA [Runtime.O2], Y
        }
    }

    // the reference, the index on top: the element taken out (an object let go)
    Remove()
    {
        LDA Runtime.VSLO1, X
        STA Runtime.G0L
        LDA Runtime.VSHI1, X
        STA Runtime.G0H
        LDA #0
        Prepare();
        indexAtX();
        if (C) { Runtime.ListIndex(); }
        element();
        LDA Runtime.T3
        CMP # kindObject
        if (Z)
        {
            LDA Runtime.O0L
            PHA
            LDA Runtime.O0H
            PHA
            LDA [Runtime.O1]
            STA Runtime.O0L
            LDY #1
            LDA [Runtime.O1], Y
            STA Runtime.O0H
            Objects.Release();
            PLA
            STA Runtime.O0H
            PLA
            STA Runtime.O0L
        }
        // the elements after it move down one: LEN = the bytes after it
        LDY # offsetLength
        SEC
        LDA [Runtime.O0], Y
        SBC #1
        STA [Runtime.O0], Y
        STA Runtime.T0
        INY
        LDA [Runtime.O0], Y
        SBC #0
        STA [Runtime.O0], Y
        STA Runtime.T1
        // the bytes from the next element to the old end
        LDA Runtime.O1L
        STA Runtime.O2L
        LDA Runtime.O1H
        STA Runtime.O2H
        SEC
        LDA Runtime.T0
        SBC Runtime.LENL
        STA Runtime.LENL
        LDA Runtime.T1
        SBC Runtime.LENH
        STA Runtime.LENH                   // the elements after it
        ASL Runtime.LENL
        ROL Runtime.LENH
        LDY #2
        LDA Runtime.T3
        CMP # kindLong
        if (Z)
        {
            ASL Runtime.LENL
            ROL Runtime.LENH
            LDY #4
        }
        STY Runtime.T4
        loop
        {
            LDA Runtime.LENL
            ORA Runtime.LENH
            if (Z) { break; }
            LDY Runtime.T4
            LDA [Runtime.O2], Y
            STA [Runtime.O2]
            INC Runtime.O2L
            if (Z) { INC Runtime.O2H }
            LDA Runtime.LENL
            if (Z) { DEC Runtime.LENH }
            DEC Runtime.LENL
        }
        INX
        INX
    }

    // the reference on top: the variable gets a new empty list; the old one loses it
    Clear()
    {
        reference();
        load();
        LDY # offsetKind
        LDA [Runtime.O0], Y
        STA Runtime.T3
        Objects.Release();
        New();
        LDA Runtime.O1L
        STA Runtime.O0L
        LDA Runtime.O1H
        STA Runtime.O0H
        Objects.storeInVariable();
        INX
    }
}

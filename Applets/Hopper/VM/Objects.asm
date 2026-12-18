unit Objects
{
    friend Services;
    friend Lists;
    friend Dicts;

    // The VM's objects (Applets/Hopper/VM/Docs/HVM.md): strings and arrays, each a block from the BIOS's
    // heap (or a finished object in the image) holding how many holders it has. An object goes
    // when its count reaches 0; one that is about to change while another holds it is copied
    // first. The methods are called with Y free (the handler keeps it in PCY); X is the value
    // stack's pointer and comes back as each method says. Scratch: O0, O1, O2, LEN, T2..T5.
    //
    //   0 count (2)   2 type   3 element type   4 length (2)
    //   6 a string's capacity (2), 8 its characters and a 0; 6 an array's elements

    const byte typeString   = 1;
    const byte typeArray    = 2;
    const byte typeRecord   = 3;
    const byte typeBox      = 6;    // a variant: the boxed value's type, its exact type's id, the value
    const byte offsetBoxedType = 3;
    const byte offsetBoxedId   = 4;
    const byte offsetBoxed     = 6;
    const byte boxSize         = 10;
    const byte kindObject   = 3;    // a record member's kind in its descriptor (0 a word, 1 and 2 a long's halves)
    const byte offsetDescriptor = 4;
    const byte offsetMembers    = 6;
    const byte elementByte  = 1;
    const byte elementWord  = 2;

    const byte offsetCount    = 0;
    const byte offsetType     = 2;
    const byte offsetElement  = 3;
    const byte offsetLength   = 4;
    const byte offsetCapacity = 6;
    const byte offsetChars    = 8;
    const byte offsetElements = 6;

    // O0 gains a holder (nothing for 0)
    AddRef()
    {
        LDA Runtime.O0L
        ORA Runtime.O0H
        if (Z) { return; }
        LDA [Runtime.O0]
        INC A
        STA [Runtime.O0]
        if (Z)
        {
            LDY #1
            LDA [Runtime.O0], Y
            INC A
            STA [Runtime.O0], Y
        }
    }

    // O0 loses a holder (nothing for 0); at none it goes back to the heap. Keeps X.
    Release()
    {
        LDA Runtime.O0L
        ORA Runtime.O0H
        if (Z) { return; }
        LDY #1
        LDA [Runtime.O0]
        if (Z)
        {
            LDA [Runtime.O0], Y
            DEC A
            STA [Runtime.O0], Y
        }
        LDA [Runtime.O0]
        DEC A
        STA [Runtime.O0]
        ORA [Runtime.O0], Y
        if (NZ) { return; }
        LDY # offsetType
        LDA [Runtime.O0], Y
        CMP # typeRecord
        if (Z) { releaseMembers(); }
        LDY # offsetType
        LDA [Runtime.O0], Y
        CMP # Lists.typeList
        if (Z) { Lists.ReleaseElements(); }
        LDY # offsetType
        LDA [Runtime.O0], Y
        CMP # typeBox
        if (Z) { releaseBoxed(); }
        LDA Runtime.O0L
        STA ZP.IDXL
        LDA Runtime.O0H
        STA ZP.IDXH
        PHX
        Memory.Free();
        PLX
    }

    // C if the type number A (Hopper_Language.md §3.9) is an object's: string 0x0F and on, but file 0x15
    isObjectType()
    {
        CMP # 0x15
        if (Z)
        {
            CLC
            return;
        }
        CMP # 0x0F
    }

    // The box O0, going: an object it holds loses it as a holder. Keeps O0 and X.
    releaseBoxed()
    {
        LDY # offsetBoxedType
        LDA [Runtime.O0], Y
        isObjectType();
        if (NC) { return; }
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        LDY # offsetBoxed
        LDA [Runtime.O0], Y
        PHA
        INY
        LDA [Runtime.O0], Y
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        Release();
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
    }

    // T3 = a type number, T0/T1 = its exact type's id; the value on top (a long or float: two): a
    // box holding it in its place
    Box()
    {
        LDA # boxSize
        STA ZP.ACCL
        STZ ZP.ACCH
        allocate();                        // O1
        LDY # offsetType
        LDA # typeBox
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T3
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T0
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T1
        STA [Runtime.O1], Y
        INY
        LDA Runtime.VSLO, X
        STA [Runtime.O1], Y
        INY
        LDA Runtime.VSHI, X
        STA [Runtime.O1], Y
        LDA Runtime.T3
        CMP # 0x0D                         // float, long: the high word too
        if (C)
        {
            CMP # 0x0F
            if (NC)
            {
                INY
                LDA Runtime.VSLO1, X
                STA [Runtime.O1], Y
                INY
                LDA Runtime.VSHI1, X
                STA [Runtime.O1], Y
                INX
            }
        }
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
    }

    // T0/T1 = an exact type's id; the box on top: its value in its place (a long or float: two; an
    // object gains the stack as a holder); another type's: fault 0x09. The box let go.
    Unbox()
    {
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDY # offsetBoxedId
        LDA [Runtime.O0], Y
        CMP Runtime.T0
        if (Z)
        {
            INY
            LDA [Runtime.O0], Y
            CMP Runtime.T1
        }
        if (NZ)
        {
            LDA # 0x09
            Runtime.Fault();
        }
        LDY # offsetBoxedType
        LDA [Runtime.O0], Y
        STA Runtime.T3
        CMP # 0x0D
        if (C)
        {
            CMP # 0x0F
            if (NC)
            {
                LDY # (offsetBoxed + 2)
                LDA [Runtime.O0], Y
                STA Runtime.VSLO, X
                INY
                LDA [Runtime.O0], Y
                STA Runtime.VSHI, X
                DEX
            }
        }
        LDY # offsetBoxed
        LDA [Runtime.O0], Y
        STA Runtime.VSLO, X
        INY
        LDA [Runtime.O0], Y
        STA Runtime.VSHI, X
        LDA Runtime.T3
        isObjectType();
        if (C)
        {
            LDA Runtime.O0L
            PHA
            LDA Runtime.O0H
            PHA
            LDA Runtime.VSLO, X
            STA Runtime.O0L
            LDA Runtime.VSHI, X
            STA Runtime.O0H
            AddRef();
            PLA
            STA Runtime.O0H
            PLA
            STA Runtime.O0L
        }
        Release();
    }

    // The box on top: the type number of what it holds in its place; the box let go
    TypeOf()
    {
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDY # offsetBoxedType
        LDA [Runtime.O0], Y
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
        Release();
    }

    // The record O0, going: its object members lose it as a holder. Keeps O0, O2, T5 and X.
    releaseMembers()
    {
        LDA Runtime.O2L
        PHA
        LDA Runtime.O2H
        PHA
        LDA Runtime.T5
        PHA
        LDY # offsetDescriptor
        LDA [Runtime.O0], Y
        STA Runtime.O2L
        INY
        LDA [Runtime.O0], Y
        STA Runtime.O2H
        LDA #0
        STA Runtime.T5                // the slot
        loop
        {
            LDA [Runtime.O2]          // the slots
            CMP Runtime.T5
            if (Z) { break; }
            LDY Runtime.T5
            INY
            LDA [Runtime.O2], Y
            CMP # kindObject
            if (Z)
            {
                LDA Runtime.O0L
                PHA
                LDA Runtime.O0H
                PHA
                LDA Runtime.O2L
                PHA
                LDA Runtime.O2H
                PHA
                LDA Runtime.T5
                PHA
                ASL A
                CLC
                ADC # offsetMembers
                TAY
                LDA [Runtime.O0], Y
                PHA
                INY
                LDA [Runtime.O0], Y
                STA Runtime.O0H
                PLA
                STA Runtime.O0L
                Release();
                PLA
                STA Runtime.T5
                PLA
                STA Runtime.O2H
                PLA
                STA Runtime.O2L
                PLA
                STA Runtime.O0H
                PLA
                STA Runtime.O0L
            }
            INC Runtime.T5
        }
        PLA
        STA Runtime.T5
        PLA
        STA Runtime.O2H
        PLA
        STA Runtime.O2L
    }

    // O1 = a new record, its members 0: T0/T1 = its descriptor
    NewRecord()
    {
        LDA [Runtime.T0]              // the slots
        ASL A
        STA ZP.ACCL
        LDA #0
        ROL A
        STA ZP.ACCH
        CLC
        LDA ZP.ACCL
        ADC # offsetMembers
        STA ZP.ACCL
        if (C) { INC ZP.ACCH }
        allocate();
        LDY # offsetType
        LDA # typeRecord
        STA [Runtime.O1], Y
        LDY # offsetDescriptor
        LDA Runtime.T0
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T1
        STA [Runtime.O1], Y
    }

    // The record O0 held by the variable G0 (a slot when G0H is 0, else an address) has another
    // holder: the variable gets a copy of its own, O0, whose object members gain it as a holder.
    RecordCopy()
    {
        LDY # offsetDescriptor
        LDA [Runtime.O0], Y
        STA Runtime.T0
        INY
        LDA [Runtime.O0], Y
        STA Runtime.T1
        NewRecord();                  // O1: the copy
        LDA [Runtime.T0]              // LEN = the members' bytes
        ASL A
        STA Runtime.LENL
        LDA #0
        ROL A
        STA Runtime.LENH
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        CLC
        LDA Runtime.O0L
        ADC # offsetMembers
        STA Runtime.O0L
        if (C) { INC Runtime.O0H }
        CLC
        LDA Runtime.O1L
        ADC # offsetMembers
        STA Runtime.O2L
        LDA Runtime.O1H
        ADC #0
        STA Runtime.O2H
        copy();
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        Release();                    // at least one holder is left
        LDA Runtime.O1L
        STA Runtime.O0L
        LDA Runtime.O1H
        STA Runtime.O0H
        // the copy's object members have one more holder
        LDA #0
        STA Runtime.T5
        loop
        {
            LDA [Runtime.T0]
            CMP Runtime.T5
            if (Z) { break; }
            LDY Runtime.T5
            INY
            LDA [Runtime.T0], Y
            CMP # kindObject
            if (Z)
            {
                LDA Runtime.O0L
                PHA
                LDA Runtime.O0H
                PHA
                LDA Runtime.T5
                ASL A
                CLC
                ADC # offsetMembers
                TAY
                LDA [Runtime.O0], Y
                PHA
                INY
                LDA [Runtime.O0], Y
                STA Runtime.O0H
                PLA
                STA Runtime.O0L
                AddRef();
                PLA
                STA Runtime.O0H
                PLA
                STA Runtime.O0L
            }
            INC Runtime.T5
        }
        storeInVariable();
    }

    // The variable G0 (a slot when G0H is 0, else an address) = O0
    storeInVariable()
    {
        LDA Runtime.G0H
        if (Z)
        {
            LDY Runtime.G0L
            LDA Runtime.O0L
            STA Runtime.VSLO, Y
            LDA Runtime.O0H
            STA Runtime.VSHI, Y
        }
        else
        {
            LDA Runtime.O0L
            STA [Runtime.G0]
            LDY #1
            LDA Runtime.O0H
            STA [Runtime.G0], Y
        }
    }

    // O1 = a new block of ACC bytes, cleared; out of memory: fault 0x0C. Keeps X.
    allocate()
    {
        PHX
        Memory.Allocate();
        PLX
        if (NC)
        {
            LDA # 0x0C
            Runtime.Fault();
        }
        LDA ZP.IDXL
        STA Runtime.O1L
        LDA ZP.IDXH
        STA Runtime.O1H
        LDA #1
        STA [Runtime.O1]             // one holder: the value stack
    }

    // O1 = a new string of LEN characters (all 0 for now), capacity LEN
    newString()
    {
        CLC
        LDA Runtime.LENL
        ADC # (offsetChars + 1)
        STA ZP.ACCL
        LDA Runtime.LENH
        ADC #0
        STA ZP.ACCH
        if (C) { Runtime.Overflow(); }
        allocate();
        LDY # offsetType
        LDA # typeString
        STA [Runtime.O1], Y
        LDY # offsetLength
        LDA Runtime.LENL
        STA [Runtime.O1], Y
        LDY # offsetCapacity
        STA [Runtime.O1], Y
        LDA Runtime.LENH
        LDY # (offsetLength + 1)
        STA [Runtime.O1], Y
        LDY # (offsetCapacity + 1)
        STA [Runtime.O1], Y
    }

    // Copies LEN bytes from [O0] to [O2]; O2 ends past them. Changes O0 and LEN.
    copy()
    {
        LDY #0
        loop
        {
            LDA Runtime.LENL
            ORA Runtime.LENH
            if (Z) { break; }
            LDA [Runtime.O0], Y
            STA [Runtime.O2], Y
            INY
            if (Z)
            {
                INC Runtime.O0H
                INC Runtime.O2H
            }
            LDA Runtime.LENL
            if (Z) { DEC Runtime.LENH }
            DEC Runtime.LENL
        }
        CLC
        TYA
        ADC Runtime.O2L
        STA Runtime.O2L
        if (C) { INC Runtime.O2H }
    }

    // O0 = the object on top, its length in the top's place; the object released
    Length()
    {
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.VSLO, X
        INY
        LDA [Runtime.O0], Y
        STA Runtime.VSHI, X
        Release();
    }

    // The index on top, the string under it: the character in their place
    StringGet()
    {
        LDA Runtime.VSLO1, X
        STA Runtime.O0L
        LDA Runtime.VSHI1, X
        STA Runtime.O0H
        LDY # (offsetLength + 1)
        LDA Runtime.VSHI, X           // index < length (unsigned)
        CMP [Runtime.O0], Y
        if (Z)
        {
            DEY
            LDA Runtime.VSLO, X
            CMP [Runtime.O0], Y
        }
        if (C) { Runtime.StringIndex(); }
        CLC
        LDA Runtime.O0L
        ADC # offsetChars
        STA Runtime.O1L
        LDA Runtime.O0H
        ADC #0
        STA Runtime.O1H
        CLC
        LDA Runtime.O1L
        ADC Runtime.VSLO, X
        STA Runtime.O1L
        LDA Runtime.O1H
        ADC Runtime.VSHI, X
        STA Runtime.O1H
        INX
        LDA [Runtime.O1]
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
        Release();
    }

    // O2 = O1's characters
    charsOfNew()
    {
        CLC
        LDA Runtime.O1L
        ADC # offsetChars
        STA Runtime.O2L
        LDA Runtime.O1H
        ADC #0
        STA Runtime.O2H
    }

    // O0 = the characters of the string at the value X + Y (0 or 1), LEN = its length
    charsOf()
    {
        STY Runtime.T5
        TXA
        CLC
        ADC Runtime.T5
        TAY
        LDA Runtime.VSLO, Y
        STA Runtime.O0L
        LDA Runtime.VSHI, Y
        STA Runtime.O0H
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        CLC
        LDA Runtime.O0L
        ADC # offsetChars
        STA Runtime.O0L
        if (C) { INC Runtime.O0H }
    }

    // The string on top after the string under it: the new string in their place, both released
    Concat()
    {
        LDY # offsetLength           // the new length
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDA [Runtime.O0], Y
        STA Runtime.T2
        INY
        LDA [Runtime.O0], Y
        STA Runtime.T3
        LDA Runtime.VSLO1, X
        STA Runtime.O0L
        LDA Runtime.VSHI1, X
        STA Runtime.O0H
        DEY
        CLC
        LDA [Runtime.O0], Y
        ADC Runtime.T2
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        ADC Runtime.T3
        STA Runtime.LENH
        if (C) { Runtime.Overflow(); }
        newString();
        charsOfNew();
        LDY #1
        charsOf();                   // the first string's characters
        copy();
        LDY #0
        charsOf();                   // the second's
        copy();
        twoToOne();
    }

    // The two strings at X, X+1 released, O1 in their place
    twoToOne()
    {
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        Release();
        INX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
        Release();
    }

    // The character on top after the string under it: the new string in their place
    ConcatChar()
    {
        LDY #1
        charsOf();
        INC Runtime.LENL
        if (Z)
        {
            INC Runtime.LENH
            if (Z) { Runtime.Overflow(); }
        }
        newString();
        charsOfNew();
        LDY #1
        charsOf();
        copy();
        LDA Runtime.VSLO, X
        STA [Runtime.O2]
        INX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
        Release();
    }

    // The two strings on top: a bool, the same characters, in their place; both released
    Equal()
    {
        LDY #0
        charsOf();
        LDA Runtime.O0L
        STA Runtime.O2L
        LDA Runtime.O0H
        STA Runtime.O2H
        LDA Runtime.LENL
        STA Runtime.T2
        LDA Runtime.LENH
        STA Runtime.T3
        LDY #1
        charsOf();
        LDA #0
        STA Runtime.T4               // the answer: not yet the same
        LDA Runtime.LENL
        CMP Runtime.T2
        if (Z)
        {
            LDA Runtime.LENH
            CMP Runtime.T3
            if (Z)
            {
                LDY #0
                loop
                {
                    LDA Runtime.LENL
                    ORA Runtime.LENH
                    if (Z)
                    {
                        INC Runtime.T4
                        break;
                    }
                    LDA [Runtime.O0], Y
                    CMP [Runtime.O2], Y
                    if (NZ) { break; }
                    INY
                    if (Z)
                    {
                        INC Runtime.O0H
                        INC Runtime.O2H
                    }
                    LDA Runtime.LENL
                    if (Z) { DEC Runtime.LENH }
                    DEC Runtime.LENL
                }
            }
        }
        STZ Runtime.O1L              // nothing in their place but the bool
        STZ Runtime.O1H
        twoToOne();
        LDA Runtime.T4
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
    }

    // The two strings on top: an int in their place, -1, 0 or 1 as the one under comes before,
    // with or after the one on top (ordinal, by their bytes; a shorter first); both released
    Compare()
    {
        LDY #0
        charsOf();
        LDA Runtime.O0L
        STA Runtime.O2L
        LDA Runtime.O0H
        STA Runtime.O2H
        LDA Runtime.LENL
        STA Runtime.T2
        LDA Runtime.LENH
        STA Runtime.T3
        LDY #1
        charsOf();
        STZ Runtime.T4               // the answer: the same so far
        LDY #0
        loop
        {
            LDA Runtime.LENL
            ORA Runtime.LENH
            if (Z)                   // the first is done: before, unless the second is too
            {
                LDA Runtime.T2
                ORA Runtime.T3
                if (NZ) { DEC Runtime.T4 }
                break;
            }
            LDA Runtime.T2
            ORA Runtime.T3
            if (Z) { INC Runtime.T4 break; }
            LDA [Runtime.O0], Y
            CMP [Runtime.O2], Y
            if (NZ)
            {
                if (C) { INC Runtime.T4 } else { DEC Runtime.T4 }
                break;
            }
            INY
            if (Z)
            {
                INC Runtime.O0H
                INC Runtime.O2H
            }
            LDA Runtime.LENL
            if (Z) { DEC Runtime.LENH }
            DEC Runtime.LENL
            LDA Runtime.T2
            if (Z) { DEC Runtime.T3 }
            DEC Runtime.T2
        }
        STZ Runtime.O1L
        STZ Runtime.O1H
        twoToOne();
        LDA Runtime.T4
        STA Runtime.VSLO, X
        if (MI) { LDA #0xFF } else { LDA #0 }
        STA Runtime.VSHI, X
    }

    // ACC = an array's bytes: 6 + the length * the element's width (A); C if too big
    arraySize()
    {
        TAY                                 // the element type (the loads below change the flags)
        LDA Runtime.LENL
        STA ZP.ACCL
        LDA Runtime.LENH
        STA ZP.ACCH
        CPY # elementWord
        if (Z)
        {
            ASL ZP.ACCL
            ROL ZP.ACCH
            if (C) { return; }
        }
        CLC
        LDA ZP.ACCL
        ADC # offsetElements
        STA ZP.ACCL
        LDA ZP.ACCH
        ADC #0
        STA ZP.ACCH
    }

    // A = the element type; the length on top: a new array, its elements 0, in its place
    NewArray()
    {
        STA Runtime.T2
        LDA Runtime.VSLO, X
        STA Runtime.LENL
        LDA Runtime.VSHI, X
        STA Runtime.LENH
        LDA Runtime.T2
        arraySize();
        if (C) { Runtime.Overflow(); }
        allocate();
        LDY # offsetType
        LDA # typeArray
        STA [Runtime.O1], Y
        INY
        LDA Runtime.T2
        STA [Runtime.O1], Y
        INY
        LDA Runtime.LENL
        STA [Runtime.O1], Y
        INY
        LDA Runtime.LENH
        STA [Runtime.O1], Y
        LDA Runtime.O1L
        STA Runtime.VSLO, X
        LDA Runtime.O1H
        STA Runtime.VSHI, X
    }

    // The array O0 held by the variable G0 (a slot when G0H is 0, else an address) has another
    // holder: the variable gets a copy of its own, O0, and the old one loses the variable.
    ArrayCopy()
    {
        LDY # offsetLength
        LDA [Runtime.O0], Y
        STA Runtime.LENL
        INY
        LDA [Runtime.O0], Y
        STA Runtime.LENH
        LDY # offsetElement
        LDA [Runtime.O0], Y
        arraySize();
        LDA ZP.ACCL
        STA Runtime.T2
        LDA ZP.ACCH
        STA Runtime.T3
        allocate();                  // count 1: the variable
        LDA Runtime.O1L
        STA Runtime.O2L
        LDA Runtime.O1H
        STA Runtime.O2H
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        SEC                          // all but the count
        LDA Runtime.T2
        SBC #2
        STA Runtime.LENL
        LDA Runtime.T3
        SBC #0
        STA Runtime.LENH
        CLC
        LDA Runtime.O0L
        ADC #2
        STA Runtime.O0L
        if (C) { INC Runtime.O0H }
        CLC
        LDA Runtime.O2L
        ADC #2
        STA Runtime.O2L
        if (C) { INC Runtime.O2H }
        copy();
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        Release();                   // at least one holder is left
        LDA Runtime.O1L
        STA Runtime.O0L
        LDA Runtime.O1H
        STA Runtime.O0H
        LDA Runtime.G0H
        if (Z)
        {
            LDY Runtime.G0L
            LDA Runtime.O0L
            STA Runtime.VSLO, Y
            LDA Runtime.O0H
            STA Runtime.VSHI, Y
        }
        else
        {
            LDA Runtime.O0L
            STA [Runtime.G0]
            LDY #1
            LDA Runtime.O0H
            STA [Runtime.G0], Y
        }
    }
}

unit Dicts
{
    // The VM's dictionaries (Applets/Hopper/VM/Docs/HVM.md): a record of two members, the keys' list
    // and the values' list, the same length, an entry at the same index in each. A new key goes at
    // the end of both, so the dictionary keeps the order its keys came in; a key is found by going
    // along the keys. A change reaches the dictionary through the variable that holds it, G0: the
    // record is copied first if anything else holds it, and each list then changes through its
    // member as the Lists code changes a list through a variable (Lists.asm).
    //
    // An instruction's operand: the values' kind in the low four bits (1 a word, 2 a long, 3 an
    // object), the keys' in the high four (1 a word, 3 a string).
    //
    // Called with Y free (the handler keeps it in PCY). Scratch: O0, O1, O2, G0, LEN, T0..T5, ACC.

    const byte offsetKeys   = 6;     // the record's member 0
    const byte offsetValues = 8;     // its member 1

    // the record's descriptor: two members, both objects
    const byte[] descriptor = { 2, 3, 3 };

    // T3 = the values' kind, T4 = the keys' kind (from the operand in A), T2 = a value's slots
    kinds()
    {
        PHA
        AND #0x0F
        STA Runtime.T3
        PLA
        LSR A
        LSR A
        LSR A
        LSR A
        STA Runtime.T4
        Lists.Slots();
    }

    // A = the operand: a new empty dictionary on top
    New()
    {
        kinds();
        LDA Runtime.T3
        PHA
        LDA Runtime.T4
        PHA
        LDA #(descriptor % 256)
        STA Runtime.T0
        LDA #(descriptor / 256)
        STA Runtime.T1
        Objects.NewRecord();               // O1: the record
        LDA Runtime.O1L
        STA Runtime.G0L
        LDA Runtime.O1H
        STA Runtime.G0H
        PLA                                // the keys' list
        STA Runtime.T3
        Lists.New();
        LDY # offsetKeys
        LDA Runtime.O1L
        STA [Runtime.G0], Y
        INY
        LDA Runtime.O1H
        STA [Runtime.G0], Y
        PLA                                // the values' list
        STA Runtime.T3
        Lists.New();
        LDY # offsetValues
        LDA Runtime.O1L
        STA [Runtime.G0], Y
        INY
        LDA Runtime.O1H
        STA [Runtime.G0], Y
        DEX
        LDA Runtime.G0L
        STA Runtime.VSLO, X
        LDA Runtime.G0H
        STA Runtime.VSHI, X
    }

    // C: the strings O1 and G0 hold the same characters. Keeps O1; changes G0.
    sameString()
    {
        LDY # Objects.offsetLength
        LDA [Runtime.O1], Y
        CMP [Runtime.G0], Y
        if (NZ)
        {
            CLC
            return;
        }
        STA ZP.ACCL
        INY
        LDA [Runtime.O1], Y
        CMP [Runtime.G0], Y
        if (NZ)
        {
            CLC
            return;
        }
        STA ZP.ACCH
        LDA Runtime.O1H
        STA Runtime.T5
        LDY # Objects.offsetChars
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }              // Z: the same
            LDA [Runtime.O1], Y
            CMP [Runtime.G0], Y
            if (NZ) { break; }
            INY
            if (Z)
            {
                INC Runtime.O1H
                INC Runtime.G0H
            }
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        CLC
        if (Z) { SEC }
        LDY Runtime.T5
        STY Runtime.O1H
    }

    // LEN = the index of the key at X (a string when T4 is an object's kind) among the keys of the
    // dictionary O0; C clear if it is there, set if not. Keeps O0, X, T2..T4; changes T5.
    find()
    {
        LDY # offsetKeys
        LDA [Runtime.O0], Y
        STA Runtime.O2L
        INY
        LDA [Runtime.O0], Y
        STA Runtime.O2H
        LDY # Lists.offsetLength
        LDA [Runtime.O2], Y
        STA Runtime.T0
        INY
        LDA [Runtime.O2], Y
        STA Runtime.T1
        CLC
        LDA Runtime.O2L
        ADC # Lists.offsetItems
        STA Runtime.O2L
        if (C) { INC Runtime.O2H }
        STZ Runtime.LENL
        STZ Runtime.LENH
        LDA Runtime.VSLO, X                // the key: a word, or a string's address
        STA Runtime.O1L
        LDA Runtime.VSHI, X
        STA Runtime.O1H
        loop
        {
            LDA Runtime.LENL
            CMP Runtime.T0
            if (Z)
            {
                LDA Runtime.LENH
                CMP Runtime.T1
                if (Z)
                {
                    SEC
                    return;
                }
            }
            LDA Runtime.T4
            CMP # Lists.kindObject
            if (Z)
            {
                LDA [Runtime.O2]
                STA Runtime.G0L
                LDY #1
                LDA [Runtime.O2], Y
                STA Runtime.G0H
                sameString();
                if (C)
                {
                    CLC
                    return;
                }
            }
            else
            {
                LDA [Runtime.O2]
                CMP Runtime.O1L
                if (Z)
                {
                    LDY #1
                    LDA [Runtime.O2], Y
                    CMP Runtime.O1H
                    if (Z)
                    {
                        CLC
                        return;
                    }
                }
            }
            CLC
            LDA Runtime.O2L
            ADC #2
            STA Runtime.O2L
            if (C) { INC Runtime.O2H }
            INC Runtime.LENL
            if (Z) { INC Runtime.LENH }
        }
    }

    // The key at X, a string, loses the stack as a holder (a word key: nothing). Keeps O0 and LEN.
    releaseKey()
    {
        LDA Runtime.T4
        CMP # Lists.kindObject
        if (NZ) { return; }
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        LDA Runtime.LENL
        PHA
        LDA Runtime.LENH
        PHA
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        Objects.Release();
        PLA
        STA Runtime.LENH
        PLA
        STA Runtime.LENL
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
    }

    // O0 = the dictionary in the variable G0, its own: copied first if anything else holds it
    own()
    {
        Lists.load();
        LDY #1
        LDA [Runtime.O0], Y
        if (Z)
        {
            LDA [Runtime.O0]
            CMP #1
        }
        if (NZ)
        {
            LDA Runtime.T2
            PHA
            LDA Runtime.T3
            PHA
            LDA Runtime.T4
            PHA
            Objects.RecordCopy();
            PLA
            STA Runtime.T4
            PLA
            STA Runtime.T3
            PLA
            STA Runtime.T2
        }
    }

    // A = the operand; the dictionary, the key on top: the key's value in their place (no key:
    // fault 0x03); the dictionary let go
    Get()
    {
        kinds();
        LDA Runtime.VSLO1, X
        STA Runtime.O0L
        LDA Runtime.VSHI1, X
        STA Runtime.O0H
        find();
        if (C) { Runtime.KeyNotFound(); }
        releaseKey();
        LDA Runtime.O0L                    // the dictionary, let go once the value is out
        PHA
        LDA Runtime.O0H
        PHA
        LDA Runtime.LENL                   // the index in the key's place
        STA Runtime.VSLO, X
        LDA Runtime.LENH
        STA Runtime.VSHI, X
        LDY # offsetValues                 // the values' list, with a holder more, in the dictionary's
        LDA [Runtime.O0], Y
        STA Runtime.VSLO1, X
        PHA
        INY
        LDA [Runtime.O0], Y
        STA Runtime.VSHI1, X
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        Objects.AddRef();
        Lists.Get();
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        Objects.Release();
    }

    // A = the operand; the dictionary, the key on top: a bool in their place, whether the key is there
    Contains()
    {
        kinds();
        LDA Runtime.VSLO1, X
        STA Runtime.O0L
        LDA Runtime.VSHI1, X
        STA Runtime.O0H
        find();
        LDA #0
        if (NC) { LDA #1 }
        PHA
        releaseKey();
        INX
        LDA Runtime.VSLO, X
        STA Runtime.O0L
        LDA Runtime.VSHI, X
        STA Runtime.O0H
        Objects.Release();
        PLA
        STA Runtime.VSLO, X
        STZ Runtime.VSHI, X
    }

    // A = the operand; the reference, the key, the value on top: the key's value set, or the key
    // and the value added at the end
    Set()
    {
        kinds();
        PHX                                // the value
        TXA
        CLC
        ADC Runtime.T2
        TAX                                // the key
        LDA Runtime.VSLO1, X
        STA Runtime.G0L
        LDA Runtime.VSHI1, X
        STA Runtime.G0H
        own();
        find();
        if (NC)
        {
            // there: the reference, the index, the value, to the values' list
            releaseKey();
            LDA Runtime.LENL
            STA Runtime.VSLO, X
            LDA Runtime.LENH
            STA Runtime.VSHI, X
            CLC
            LDA Runtime.O0L
            ADC # offsetValues
            STA Runtime.VSLO1, X
            LDA Runtime.O0H
            ADC #0
            STA Runtime.VSHI1, X
            PLX
            Lists.Set();
            return;
        }
        // not there: the value appended to the values' list, then the key to the keys'
        LDA Runtime.VSLO, X                // the key in the reference's place
        STA Runtime.VSLO1, X
        LDA Runtime.VSHI, X
        STA Runtime.VSHI1, X
        CLC                                // the values' list's member in the key's
        LDA Runtime.O0L
        ADC # offsetValues
        STA Runtime.VSLO, X
        LDA Runtime.O0H
        ADC #0
        STA Runtime.VSHI, X
        PLX
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        LDA Runtime.T4
        PHA
        Lists.Append();                    // X at the key
        PLA
        STA Runtime.T3
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        DEX                                // the keys' list's member under the key
        LDA Runtime.VSLO1, X
        STA Runtime.VSLO, X
        LDA Runtime.VSHI1, X
        STA Runtime.VSHI, X
        CLC
        LDA Runtime.O0L
        ADC # offsetKeys
        STA Runtime.VSLO1, X
        LDA Runtime.O0H
        ADC #0
        STA Runtime.VSHI1, X
        Lists.Slots();
        Lists.Append();
    }

    // A = the operand; the reference, the key on top: the key and its value taken out (no key:
    // fault 0x03)
    Remove()
    {
        kinds();
        LDA Runtime.VSLO1, X
        STA Runtime.G0L
        LDA Runtime.VSHI1, X
        STA Runtime.G0H
        own();
        find();
        if (C) { Runtime.KeyNotFound(); }
        releaseKey();
        LDA Runtime.O0L
        PHA
        LDA Runtime.O0H
        PHA
        LDA Runtime.LENL
        PHA
        LDA Runtime.LENH
        PHA
        // the keys' list's member, the index
        LDA Runtime.LENL
        STA Runtime.VSLO, X
        LDA Runtime.LENH
        STA Runtime.VSHI, X
        CLC
        LDA Runtime.O0L
        ADC # offsetKeys
        STA Runtime.VSLO1, X
        LDA Runtime.O0H
        ADC #0
        STA Runtime.VSHI1, X
        Lists.Remove();
        // the values' list's member, the index
        DEX
        DEX
        PLA
        STA Runtime.VSHI, X
        PLA
        STA Runtime.VSLO, X
        PLA
        STA Runtime.O0H
        PLA
        STA Runtime.O0L
        CLC
        LDA Runtime.O0L
        ADC # offsetValues
        STA Runtime.VSLO1, X
        LDA Runtime.O0H
        ADC #0
        STA Runtime.VSHI1, X
        Lists.Remove();
    }
}

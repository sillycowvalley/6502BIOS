unit Types
{
    // pas's types (Applets/Pascal/Docs/Pas.md): a type is a byte, the number of an entry of 8
    // bytes in a table in the heap. Entries 1-8 are the types of the first pas, as Gen names
    // them (tInt ... tRec), so a scalar's type is the same byte as before; the structured types
    // a program makes (arrays, records, pointers) are entries from 9 up:
    //   0 its kind: Gen.tInt ... Gen.tStr for the first ones, kRec, kArr, kPtr
    //   1 its size (2 bytes)
    //   3 an array's index's low bound (2 bytes)
    //   5 an array's elements (2 bytes)
    //   3 a record's entry among the names (2 bytes; its fields after it); a pointer's type
    //     name's entry (its type is that entry's, worked out when it is used: ^T may come
    //     before T)
    //   7 an array's or a set's element type

    friend Expr, Parse, Gen, Pas, Start, Symbols, Loops, Desig, More;

    const byte TypPtr   = 0xDD;           // the entry At found (2 bytes)
    const byte TypPtrL  = 0xDD;
    const byte TypPtrH  = 0xDE;

    const byte maxTypes = 255;

    // the kinds past the first ones
    const byte kRec     = 9;
    const byte kArr     = 10;
    const byte kPtr     = 11;
    const byte kSet     = 12;             // a set: its size, yLink its element type
    const byte kFile    = 13;             // text: 48 bytes (PFile's)
    const byte tText    = 9;              // the type TEXT: the first entry past the first ones

    // an entry
    const byte yKind    = 0;
    const byte ySize    = 1;
    const byte yLo      = 3;
    const byte yCount   = 5;
    const byte yLink    = 7;
    const byte yEnt     = 3;              // a record's or a pointer's entry (2 bytes)

    const byte[] state  = { 0, 0, 0 };    // the table (2 bytes), the entries in it
    const byte sBase    = 0;
    const byte sCount   = 2;

    // The table, with the first 8 types. Out: C set if there was room for it.
    Init()
    {
        LDA #((maxTypes * 8 + 8) % 256)
        STA ZP.ACCL
        LDA #((maxTypes * 8 + 8) / 256)
        STA ZP.ACCH
        Memory.Allocate();                  // cleared
        if (NC) { return; }
        LDA ZP.IDXL
        STA state+sBase
        LDA ZP.IDXH
        STA state+sBase+1
        LDA #10
        STA state+sCount
        LDA #1
        loop
        {
            PHA
            At();
            PLA
            PHA
            STA [TypPtr]                    // its kind: itself
            Gen.Width();
            LDY #ySize
            STA [TypPtr], Y
            PLA
            INC A
            CMP #9
            if (Z) { break; }
        }
        LDA #tText
        At();
        LDA #kFile
        STA [TypPtr]
        LDA #48
        LDY #ySize
        STA [TypPtr], Y
        SEC
    }

    // TypPtr = entry A. Munts: A
    At()
    {
        STZ TypPtrH
        ASL A
        ROL TypPtrH
        ASL A
        ROL TypPtrH
        ASL A
        ROL TypPtrH
        CLC
        ADC state+sBase
        STA TypPtrL
        LDA TypPtrH
        ADC state+sBase+1
        STA TypPtrH
    }

    // A new entry of kind A (the rest 0): A = its number, TypPtr = it
    New()
    {
        PHA
        LDA state+sCount
        CMP #maxTypes
        if (C) { Fail.ErrorTooMany(); }
        INC state+sCount
        PHA
        At();
        PLA
        TAX
        PLA
        STA [TypPtr]
        TXA
    }

    // A = the kind of type A (for an entry past the first ones; the first ones are their own)
    Kind()
    {
        CMP #9
        if (NC) { return; }
        At();
        LDA [TypPtr]
    }

    // C set if type A is an array or a record of the new kinds (worked on through its address)
    IsStructured()
    {
        Kind();
        CMP #kRec
        if (Z) { SEC return; }
        CMP #kArr
        if (Z) { SEC return; }
        CLC
    }

    // ZP.ACC = the size of type A (a string's or a first-pas record's: 0)
    Size()
    {
        CMP #9
        if (NC)
        {
            Gen.Width();
            STA ZP.ACCL
            STZ ZP.ACCH
            return;
        }
        At();
        LDY #ySize
        LDA [TypPtr], Y
        STA ZP.ACCL
        INY
        LDA [TypPtr], Y
        STA ZP.ACCH
    }

    // A = byte Y of entry A
    Get()
    {
        At();
        LDA [TypPtr], Y
    }

    // A (low), X (high) = the entry of record or pointer type A (yEnt)
    Ent()
    {
        At();
        LDY #(yEnt + 1)
        LDA [TypPtr], Y
        TAX
        DEY
        LDA [TypPtr], Y
    }

    // A = the type a pointer type A points at (its type name's type)
    Target()
    {
        Ent();
        Symbols.At();
        LDY #Symbols.eKind
        LDA [Symbols.SymPtr], Y
        CMP #Symbols.sType
        if (NZ) { Fail.ErrorUnknown(); }     // ^T and T never declared
        LDY #Symbols.eFull
        LDA [Symbols.SymPtr], Y
    }
}

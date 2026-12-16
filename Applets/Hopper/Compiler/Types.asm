unit Types
{
    // hc2's types (src/Hopper6502.Hopper/Compiler/HType.cs): a type is a number (a byte) in a table
    // of types, each 4 bytes: its kind (TypeKind's numbers), its element's type (an array's or a
    // list's), and 2 bytes more: an array's size (0 for T[]), or the declaration of an enum, flags,
    // record or delegate type. A type is made once (Intern), so two types are the same type when
    // they are the same number, but for arrays (a size of 0 meets any size).

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    // TypeKind
    const byte KVoid      = 0;
    const byte KBool      = 1;
    const byte KByte      = 2;
    const byte KChar      = 3;
    const byte KUInt      = 4;
    const byte KInt       = 5;
    const byte KLong      = 6;
    const byte KString    = 7;
    const byte KArray     = 8;
    const byte KEnum      = 9;
    const byte KFlags     = 10;
    const byte KRecord    = 11;
    const byte KList      = 12;
    const byte KDelegate  = 13;
    const byte KFile      = 14;
    const byte KDirectory = 15;
    const byte KFloat     = 16;

    // the simple types' numbers
    const byte Void      = 0;
    const byte Bool      = 1;
    const byte Byte      = 2;
    const byte Char      = 3;
    const byte UInt      = 4;
    const byte Int       = 5;
    const byte Long      = 6;
    const byte String    = 7;
    const byte Float     = 8;
    const byte File      = 9;
    const byte Directory = 10;
    const byte simpleCount = 11;
    const byte None      = 0xFF;            // no type (an expected type not given)

    const byte maxTypes = 128;
    // the table: kind, element, extra (2 bytes)
    const byte[] kinds    = { KVoid, KBool, KByte, KChar, KUInt, KInt, KLong, KString, KFloat, KFile, KDirectory,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] elements = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] extrasL  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] extrasH  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] count = { simpleCount };

    const byte typesSlots = 0xC8;           // 0xC8-0xCF
    const byte NewKind    = typesSlots+0;   // Intern's input: the kind, the element, the extra
    const byte NewElement = typesSlots+1;
    const byte NewExtraL  = typesSlots+2;
    const byte NewExtraH  = typesSlots+3;
    const byte a          = typesSlots+4;
    const byte b          = typesSlots+5;

    const string errTypes = "too many types";

    // A = the type NewKind / NewElement / NewExtra: the one made before if there is one
    Intern()
    {
        LDX #simpleCount
        loop
        {
            CPX count
            if (Z) { break; }
            LDA kinds, X
            CMP NewKind
            if (Z)
            {
                LDA elements, X
                CMP NewElement
                if (Z)
                {
                    LDA extrasL, X
                    CMP NewExtraL
                    if (Z)
                    {
                        LDA extrasH, X
                        CMP NewExtraH
                        if (Z) { TXA return; }
                    }
                }
            }
            INX
        }
        CPX #maxTypes
        if (C) { LDA #(errTypes % 256) LDY #(errTypes / 256) Pass.Message(); }
        LDA NewKind
        STA kinds, X
        LDA NewElement
        STA elements, X
        LDA NewExtraL
        STA extrasL, X
        LDA NewExtraH
        STA extrasH, X
        INC count
        TXA
    }

    // A = an array of the type in A with X (low) and Y (high) elements (0 for T[])
    ArrayOf()
    {
        STA NewElement
        STX NewExtraL
        STY NewExtraH
        LDA #KArray
        STA NewKind
        Intern();
    }

    // A = a list of the type in A
    ListOf()
    {
        STA NewElement
        STZ NewExtraL
        STZ NewExtraH
        LDA #KList
        STA NewKind
        Intern();
    }

    // A = the named type of kind A, its declaration X (low), Y (high)
    Named()
    {
        STA NewKind
        STZ NewElement
        STX NewExtraL
        STY NewExtraH
        Intern();
    }

    // A = the kind of the type in A (None: Void)
    Kind()
    {
        CMP #None
        if (Z) { LDA #KVoid return; }
        TAX
        LDA kinds, X
    }

    // A = the element type of the type in A
    Element()
    {
        TAX
        LDA elements, X
    }

    // X, Y = the type A's extra: an array's size, a named type's declaration
    Extra()
    {
        TAY
        LDX extrasL, Y
        LDA extrasH, Y
        TAY
    }

    // C set if the types A and X are the same type (HType.SameAs)
    SameAs()
    {
        STA a
        STX b
        CMP b
        if (Z) { SEC return; }
        CMP #None
        if (Z) { CLC return; }
        CPX #None
        if (Z) { CLC return; }
        // arrays: the same element, and the same size or one of them 0
        LDY a
        LDA kinds, Y
        CMP #KArray
        if (NZ) { CLC return; }
        LDA kinds, X
        CMP #KArray
        if (NZ) { CLC return; }
        LDA elements, Y
        CMP elements, X
        if (NZ)
        {
            // the elements the same type? (their own arrays are not elements)
            CLC
            return;
        }
        LDA extrasL, Y
        ORA extrasH, Y
        if (Z) { SEC return; }
        LDA extrasL, X
        ORA extrasH, X
        if (Z) { SEC return; }
        LDA extrasL, Y
        CMP extrasL, X
        if (NZ) { CLC return; }
        LDA extrasH, Y
        CMP extrasH, X
        if (NZ) { CLC return; }
        SEC
    }

    // A = the stack slots of the type in A: 2 for long and float, 0 for void, else 1
    Slots()
    {
        Kind();
        CMP #KLong
        if (Z) { LDA #2 return; }
        CMP #KFloat
        if (Z) { LDA #2 return; }
        CMP #KVoid
        if (Z) { LDA #0 return; }
        LDA #1
    }

    // C set for an object (string, array, record, list, directory)
    IsObject()
    {
        Kind();
        CMP #KString
        if (Z) { SEC return; }
        CMP #KArray
        if (Z) { SEC return; }
        CMP #KRecord
        if (Z) { SEC return; }
        CMP #KList
        if (Z) { SEC return; }
        CMP #KDirectory
        if (Z) { SEC return; }
        CLC
    }

    // C set for byte, uint, int, long
    IsNumeric()
    {
        Kind();
        CMP #KByte
        if (Z) { SEC return; }
        CMP #KUInt
        if (Z) { SEC return; }
        CMP #KInt
        if (Z) { SEC return; }
        CMP #KLong
        if (Z) { SEC return; }
        CLC
    }

    // C set for a numeric type or float
    IsNumber()
    {
        PHA
        IsNumeric();
        PLA
        if (C) { return; }
        Kind();
        CMP #KFloat
        if (Z) { SEC return; }
        CLC
    }

    // C set for an enum or flags type
    IsEnum()
    {
        Kind();
        CMP #KEnum
        if (Z) { SEC return; }
        CMP #KFlags
        if (Z) { SEC return; }
        CLC
    }

    // C set for one word compared without a sign: byte, uint, char, bool, enum, flags, delegate, file
    IsUnsignedWord()
    {
        Kind();
        CMP #KByte
        if (Z) { SEC return; }
        CMP #KUInt
        if (Z) { SEC return; }
        CMP #KChar
        if (Z) { SEC return; }
        CMP #KBool
        if (Z) { SEC return; }
        CMP #KEnum
        if (Z) { SEC return; }
        CMP #KFlags
        if (Z) { SEC return; }
        CMP #KDelegate
        if (Z) { SEC return; }
        CMP #KFile
        if (Z) { SEC return; }
        CLC
    }

    // A = a list's elements' kind for the VM: 1 a word, 2 a long, 3 an object
    ListKind()
    {
        Element();
        PHA
        Slots();
        CMP #2
        if (Z) { PLA LDA #2 return; }
        PLA
        IsObject();
        if (C) { LDA #3 return; }
        LDA #1
    }

    // A = ANEW's element type for an array type A: 2 (Word) for uint, int, enum, flags, delegate; else 1
    ElementOf()
    {
        Element();
        Kind();
        CMP #KUInt
        if (Z) { LDA #2 return; }
        CMP #KInt
        if (Z) { LDA #2 return; }
        CMP #KEnum
        if (Z) { LDA #2 return; }
        CMP #KFlags
        if (Z) { LDA #2 return; }
        CMP #KDelegate
        if (Z) { LDA #2 return; }
        LDA #1
    }

    // C set if the integer ZP.NEXT (32 bits, signed) fits the type A (HType.Holds)
    Holds()
    {
        Kind();
        CMP #KByte
        if (Z) { fitsByte(); return; }
        CMP #KChar
        if (Z) { fitsByte(); return; }
        CMP #KUInt
        if (Z)
        {
            LDA ZP.NEXT2
            ORA ZP.NEXT3
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #KInt
        if (Z)
        {
            // -32768..32767: NEXT3, NEXT2 all copies of NEXT1's sign
            LDA ZP.NEXT1
            if (MI)
            {
                LDA ZP.NEXT2
                AND ZP.NEXT3
                CMP #0xFF
                if (Z) { SEC return; }
                CLC
                return;
            }
            LDA ZP.NEXT2
            ORA ZP.NEXT3
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #KLong
        if (Z) { SEC return; }      // (every folded value is a long's)
        CLC
    }

    fitsByte()
    {
        LDA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z) { SEC return; }
        CLC
    }

    // A = the first type the integer literal NEXT fits (HType.OfLiteral): byte, uint, int, else long
    OfLiteral()
    {
        LDA ZP.NEXT3
        if (MI)
        {
            // below 0: int if -32768.., else long
            CMP #0xFF
            if (NZ) { LDA #Long return; }
            LDA ZP.NEXT2
            CMP #0xFF
            if (NZ) { LDA #Long return; }
            LDA ZP.NEXT1
            if (PL) { LDA #Long return; }
            LDA #Int
            return;
        }
        ORA ZP.NEXT2
        if (NZ) { LDA #Long return; }
        LDA ZP.NEXT1
        if (NZ) { LDA #UInt return; }
        LDA #Byte
    }

    // C set if a value of type A converts to type X implicitly (HType.Widens)
    Widens()
    {
        PHA
        PHX
        SameAs();
        PLX
        PLA
        if (C) { return; }
        STX b
        Kind();
        STA a
        LDA b
        Kind();
        // a = from's kind, A = to's kind
        CMP #KFloat
        if (Z)
        {
            LDA a
            CMP #KByte
            if (Z) { SEC return; }
            CMP #KUInt
            if (Z) { SEC return; }
            CMP #KInt
            if (Z) { SEC return; }
            CMP #KLong
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #KLong
        if (Z)
        {
            LDA a
            CMP #KByte
            if (Z) { SEC return; }
            CMP #KUInt
            if (Z) { SEC return; }
            CMP #KInt
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #KUInt
        if (Z)
        {
            LDA a
            CMP #KByte
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #KInt
        if (Z)
        {
            LDA a
            CMP #KByte
            if (Z) { SEC return; }
        }
        CLC
    }

    // A = the type two numeric types A and X meet in (HType.Meet); None if either is not numeric
    Meet()
    {
        STX b
        Kind();
        STA a
        LDA b
        Kind();
        STA b
        // both numeric?
        LDA a
        numericKind();
        if (NC) { LDA #None return; }
        LDA b
        numericKind();
        if (NC) { LDA #None return; }
        LDA a
        CMP #KLong
        if (Z) { LDA #Long return; }
        LDA b
        CMP #KLong
        if (Z) { LDA #Long return; }
        LDA a
        CMP #KInt
        if (Z)
        {
            LDA b
            CMP #KInt
            if (Z) { LDA #Int return; }
            CMP #KByte
            if (Z) { LDA #Int return; }
            LDA #Long                   // int and uint
            return;
        }
        LDA b
        CMP #KInt
        if (Z)
        {
            LDA a
            CMP #KByte
            if (Z) { LDA #Int return; }
            LDA #Long
            return;
        }
        LDA #UInt
    }

    // C set if the kind A is byte, uint, int or long
    numericKind()
    {
        CMP #KByte
        if (Z) { SEC return; }
        CMP #KUInt
        if (Z) { SEC return; }
        CMP #KInt
        if (Z) { SEC return; }
        CMP #KLong
        if (Z) { SEC return; }
        CLC
    }
}

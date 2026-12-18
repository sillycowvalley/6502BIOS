unit Expr
{
    // Folio's expressions, as VM code. A value is held as a description (VKind ... ConstH) until
    // it is known how it is used: a constant, a local or a global is not pushed yet, so
    // "x += 1" is INCLW, "n * 3" is MULIB 3, "[p] := 0" is WRITEBL and "k <= last" is BLELR. A
    // value on the stack is a byte (its type byte or char) or a word. Ctx says where the value
    // goes: into a byte (1), where + and - can be byte sums, else a word (2).

    enum Desc
    {
        Stack  = 0,    // on the VM's stack, VType its width
        Const  = 1,    // ConstL/H: VType Kw.Word, or Kw.Int when it is negative
        Local  = 2,    // VOff: its BP offset
        Global = 3,    // VOff: its byte in the globals page
    }

    const byte Other = 5;             // LKind - VKind: an X offset from one description to the other

    // ---- Values --------------------------------------------------------------------------------

    // A = the width of the value at VKind + X (1 or 2): a constant under 256 is 1
    WidthX()
    {
        LDA VKind, X
        CMP # Desc.Const
        if (Z)
        {
            LDA ConstH, X
            if (Z) { LDA #1 return; }
            LDA #2
            return;
        }
        LDA VType, X
        CMP #(Kw.Char + 1)
        if (C) { LDA #2 return; }
        LDA #1
    }

    // C set if the value at VKind + X is signed (char, int)
    SignedX()
    {
        LDA VType, X
        CMP # Kw.Char
        if (Z) { SEC return; }
        CMP # Kw.Int
        if (Z) { SEC return; }
        CLC
    }

    // V* and L* change places
    Swap()
    {
        LDX #4
        loop
        {
            LDA VKind, X
            LDY LKind, X
            STA LKind, X
            STY VKind, X
            DEX
            if (MI) { break; }
        }
    }

    // A = the push to emit. C set if it is a PUSHLW of the local word the code has just stored
    // with POPLW (an assignment's, StoreOn): that POPLW becomes STLW, which keeps the value on
    // the stack, and nothing is emitted. A kept.
    keepStored()
    {
        CMP # OpCode.PUSHLW
        if (NZ) { CLC return; }
        LDX StoreOn
        if (Z) { CLC return; }
        LDX StoreEnd
        CPX CodeLenL
        if (NZ) { CLC return; }
        LDX CodeLenH
        if (NZ) { CLC return; }
        PHA
        LDY StoreEnd
        DEY
        LDA [CodeBuf], Y              // the POPLW's local
        CMP VOff
        if (NZ) { PLA CLC return; }
        DEY
        LDA # OpCode.STLW
        STA [CodeBuf], Y
        STZ StoreOn
        PLA
        SEC
    }

    // A = the push to emit. C set if it is a PUSHLW right after another (Push2On): that one
    // becomes PUSH2LW, with this one's local after it. A kept.
    pushTwo()
    {
        CMP # OpCode.PUSHLW
        if (NZ) { CLC return; }
        LDX Push2On
        if (Z) { CLC return; }
        LDX Push2End
        CPX CodeLenL
        if (NZ) { CLC return; }
        LDX CodeLenH
        if (NZ) { CLC return; }
        PHA
        LDY Push2End
        DEY
        DEY
        LDA # OpCode.PUSH2LW
        STA [CodeBuf], Y
        LDA VOff
        EmitByte();
        STZ Push2On
        PLA
        SEC
    }

    // Pushes the value as A bytes (1 or 2): a byte widened (CHARW for a char), a word's high
    // byte dropped. Then VKind is Desc.Stack and VType the type it has now.
    Push()
    {
        STA Want
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            LDA Want
            CMP #1
            if (Z)
            {
                LDA ConstL
                EmitByteConst();
                LDA # Kw.Byte
                STA VType
            }
            else
            {
                LDA ConstL
                LDX ConstH
                EmitConst();
            }
            STZ VKind
            return;
        }
        CMP # Desc.Stack
        if (NZ)
        {
            LDX #0
            WidthX();
            CMP #1
            if (Z)
            {
                LDA # OpCode.PUSHLB
            }
            else
            {
                LDA # OpCode.PUSHLW
            }
            LDY VKind
            CPY # Desc.Global
            if (Z)
            {
                CLC
                ADC #(OpCode.PUSHGB - OpCode.PUSHLB)  // PUSHGB, PUSHGW: 0x0C on
            }
            keepStored();
            if (NC)
            {
                pushTwo();
                if (NC)
                {
                    PHA
                    LDX VOff
                    Emit2();
                    PLA
                    CMP # OpCode.PUSHLW
                    if (Z)                // a second one right after can join it
                    {
                        STA Push2On
                        LDA CodeLenL
                        STA Push2End
                    }
                }
            }
            STZ VKind
        }
        LDX #0
        WidthX();
        CMP Want
        if (Z) { return; }
        CMP #1
        if (Z)                        // a byte to a word
        {
            LDA VType
            CMP # Kw.Char
            if (Z)
            {
                LDA # OpCode.CHARW
                EmitByte();
                LDA # Kw.Int
            }
            else
            {
                LDA # OpCode.PUSHB0
                EmitByte();
                LDA # Kw.Word
            }
            STA VType
            return;
        }
        LDA # OpCode.DROPB            // a word to a byte
        EmitByte();
        LDA VType
        CMP # Kw.Int
        if (Z)
        {
            LDA # Kw.Char
        }
        else
        {
            LDA # Kw.Byte
        }
        STA VType
    }

    // ---- Expressions ---------------------------------------------------------------------------

    // e: t { (+ | -) t }
    Expression()
    {
        term();
        loop
        {
            LDA TokType
            CMP #'+'
            if (NZ)
            {
                CMP #'-'
                if (NZ) { break; }
            }
            PHA
            LDA Ctx                   // the left as a byte only for a byte sum
            CMP #2
            if (NZ)
            {
                LDX #0
                WidthX();
            }
            prepare();
            LDX #0
            loop
            {
                LDA VKind, X
                PHA
                INX
                CPX #5
                if (Z) { break; }
            }
            Lexer.Next();
            term();
            LDX #4
            loop
            {
                PLA
                STA LKind, X
                DEX
                if (MI) { break; }
            }
            PLA
            STA Op
            combine();
        }
    }

    // t: u { (* | / | %) u }
    term()
    {
        unary();
        loop
        {
            LDA TokType
            CMP #'*'
            if (NZ)
            {
                CMP #'/'
                if (NZ)
                {
                    CMP #'%'
                    if (NZ) { break; }
                }
            }
            PHA
            LDA #2
            prepare();
            LDX #0
            loop
            {
                LDA VKind, X
                PHA
                INX
                CPX #5
                if (Z) { break; }
            }
            Lexer.Next();
            unary();
            LDX #4
            loop
            {
                PLA
                STA LKind, X
                DEX
                if (MI) { break; }
            }
            PLA
            STA Op
            combine();
        }
    }

    // The left of an operator is pushed (A bytes) before the right is compiled; a constant waits
    prepare()
    {
        LDX VKind
        CPX # Desc.Const
        if (Z) { return; }
        Push();
    }

    // u: - u | p
    unary()
    {
        LDA TokType
        CMP #'-'
        if (Z)
        {
            Lexer.Next();
            unary();
            LDA VKind
            CMP # Desc.Const
            if (Z)
            {
                SEC
                LDA #0
                SBC ConstL
                STA ConstL
                LDA #0
                SBC ConstH
                STA ConstH
            }
            else
            {
                LDA #2
                Push();
                LDA # OpCode.NEGW
                EmitByte();
            }
            LDA # Kw.Int
            STA VType
            return;
        }
        primary();
    }

    // p: a number | a string (its address) | ( e ) | [ e ] (the byte there) | alloc u | a
    // variable | a call
    primary()
    {
        LDA TokType
        CMP # Token.Number
        if (Z)
        {
            LDA # Desc.Const
            STA VKind
            LDA # Kw.Word
            STA VType
            LDA TokValL
            STA ConstL
            LDA TokValH
            STA ConstH
            Lexer.Next();
            return;
        }
        CMP # Token.Str
        if (Z)
        {
            StringAddress();
            Lexer.Next();
            return;
        }
        CMP #'('
        if (Z)
        {
            Lexer.Next();
            Expression();
            LDA #')'
            Lexer.Expect();
            return;
        }
        CMP #'['
        if (Z)
        {
            Lexer.Next();
            LDA Ctx
            PHA
            LDA #2
            STA Ctx
            Expression();
            PLA
            STA Ctx
            LDA #']'
            Lexer.Expect();
            LDA VKind                 // a local word: READBL
            CMP # Desc.Local
            if (Z)
            {
                LDA VType
                CMP #(Kw.Char + 1)
                if (C)
                {
                    LDA # OpCode.READBL
                    LDX VOff
                    Emit2();
                    byteOnStack();
                    return;
                }
            }
            LDA #2
            Push();
            LDA # OpCode.READB
            EmitByte();
            byteOnStack();
            return;
        }
        LDA TokKw
        CMP # Kw.Word
        if (C)
        {
            CMP #(Kw.Int + 1)
            if (NC)                   // word [e], int [e]: the word at e (READW)
            {
                PHA
                Lexer.Next();
                LDA #'['
                Lexer.Expect();
                LDA Ctx
                PHA
                LDA #2
                STA Ctx
                Expression();
                PLA
                STA Ctx
                LDA #']'
                Lexer.Expect();
                LDA #2
                Push();
                LDA # OpCode.READW
                EmitByte();
                STZ VKind
                PLA
                STA VType
                return;
            }
        }
        LDA TokKw
        CMP # Kw.Key
        if (Z)                        // key: the next character typed (it waits for one)
        {
            LDA # OpCode.SYSCALL
            LDX # SysCall.SerialWaitForChar
            Emit2();
            LDA # OpCode.PUSHA
            EmitByte();
            byteOnStack();
            Lexer.Next();
            return;
        }
        LDA TokKw
        CMP # Kw.Pin
        if (Z)                        // pin P: its level, 0 or 1 (P a number or a bracket)
        {
            Lexer.Next();
            LDA Ctx
            PHA
            LDA #1
            STA Ctx
            unary();
            PLA
            STA Ctx
            LDA #1
            Push();
            LDA # OpCode.POPA
            EmitByte();
            LDA # OpCode.SYSCALL
            LDX # SysCall.PinRead
            Emit2();
            LDA # OpCode.PUSHA
            EmitByte();
            byteOnStack();
            return;
        }
        LDA TokKw
        CMP # Kw.Alloc
        if (Z)
        {
            Lexer.Next();
            LDA Ctx
            PHA
            LDA #2
            STA Ctx
            unary();
            PLA
            STA Ctx
            LDA #2
            Push();
            LDA # OpCode.POPZW
            LDX # ZP.ACC
            Emit2();
            LDA # OpCode.SYSCALL
            LDX # SysCall.MemAllocate
            Emit2();
            LDA # OpCode.PUSHZW
            LDX # ZP.IDX
            Emit2();
            LDA # Kw.Ptr
            STA VType
            return;
        }
        Lexer.NameToken();
        Names.Lookup();
        if (NC) { Compile.Unknown(); }
        LDA Kind
        CMP # Found.Function
        if (Z)
        {
            notTask();
            LDY # Field.Type
            LDA [Rec], Y
            if (Z)
            {
                LDA #(MsgNoValue % 256)
                LDY #(MsgNoValue / 256)
                ErrorName();
            }
            Call();
            return;
        }
        Variable();
        Lexer.Next();
    }

    // V* = the variable Lookup found (Rec, Kind)
    Variable()
    {
        LDA Kind
        INC A                         // Found.Local, Found.Global: Desc.Local, Desc.Global
        STA VKind
        LDY # Field.Type
        LDA [Rec], Y
        STA VType
        INY
        LDA [Rec], Y
        STA VOff
    }

    byteOnStack()
    {
        STZ VKind
        LDA # Kw.Byte
        STA VType
    }

    // The left (L*) Op the right (V*): constants are added and taken away here; a constant on
    // one side is an instruction's operand where it can be (MULIB, DIVIB); * 2 is DUPW, ADDW; x * x
    // (a local word) is SQRW
    combine()
    {
        LDA # Kw.Word                 // the result: int if either is signed, a ptr if either is
        STA ResType
        LDX #0
        jointType();
        LDX # Other
        jointType();
        LDA LKind
        CMP # Desc.Const
        if (Z)
        {
            LDA VKind
            CMP # Desc.Const
            if (Z)
            {
                LDA Op
                CMP #'+'
                if (Z)
                {
                    CLC
                    LDA LeftL
                    ADC ConstL
                    STA ConstL
                    LDA LeftH
                    ADC ConstH
                    STA ConstH
                    LDA ResType
                    STA VType
                    return;
                }
                CMP #'-'
                if (Z)
                {
                    SEC
                    LDA LeftL
                    SBC ConstL
                    STA ConstL
                    LDA LeftH
                    SBC ConstH
                    STA ConstH
                    LDA ResType
                    STA VType
                    return;
                }
                LDA LeftL                 // * / %: the left goes first
                LDX LeftH
                EmitConst();
                STZ LKind
                LDA # Kw.Word
                STA LType
            }
            else
            {
                leftConst();
                return;
            }
        }
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            rightConst();
            return;
        }
        LDA Op                        // x * x: SQRW
        CMP #'*'
        if (Z)
        {
            square();
            if (C) { result(); return; }
        }
        LDX # Other                   // both: the right as wide as the left
        WidthX();
        PHA
        Push();
        PLA
        CMP #1
        if (Z)
        {
            LDA Op
            CMP #'+'
            if (Z) { LDA # OpCode.ADDB } else { LDA # OpCode.SUBB }
            EmitByte();
            byteOnStack();
            return;
        }
        LDA Op
        opFor();
        EmitByte();
        result();
    }

    // C set if the right (V*) is the local word whose PUSHLW the code has just ended with (the
    // left): SQRW emitted, the right not pushed
    square()
    {
        LDA VKind
        CMP # Desc.Local
        if (NZ) { CLC return; }
        LDX # Other
        WidthX();
        CMP #2
        if (NZ) { CLC return; }
        LDA Push2On
        if (Z) { CLC return; }
        LDA Push2End
        CMP CodeLenL
        if (NZ) { CLC return; }
        LDA CodeLenH
        if (NZ) { CLC return; }
        LDY Push2End
        DEY
        LDA [CodeBuf], Y              // the left's local
        CMP VOff
        if (NZ) { CLC return; }
        LDA # OpCode.SQRW
        EmitByte();
        STZ Push2On
        SEC
    }

    // ResType from the type at VKind + X
    jointType()
    {
        LDA VType, X
        CMP # Kw.Ptr
        if (Z)
        {
            LDA ResType
            CMP # Kw.Int
            if (NZ)
            {
                LDA # Kw.Ptr
                STA ResType
            }
            return;
        }
        SignedX();
        if (C)
        {
            LDA # Kw.Int
            STA ResType
        }
    }

    // A word on the stack of type ResType
    result()
    {
        STZ VKind
        LDA ResType
        STA VType
    }

    // The left on the stack, the right a constant
    rightConst()
    {
        LDA Op
        CMP #'*'
        if (Z)
        {
            LDA ConstL
            LDX ConstH
            byConst();
            return;
        }
        CMP #'/'
        if (Z)
        {
            LDA ConstH
            if (Z)
            {
                LDA ConstL
                CMP #1
                if (Z) { result(); return; }        // x / 1
                CMP #0
                if (NZ)
                {
                    LDA ResType
                    CMP # Kw.Int
                    if (Z)                          // signed by a byte: DIVIB
                    {
                        LDA # OpCode.DIVIB
                        LDX ConstL
                        Emit2();
                        result();
                        return;
                    }
                }
            }
        }
        LDA Op
        CMP #'%'
        if (NZ)
        {
            CMP #'/'
            if (NZ)                                 // + or -
            {
                LDX # Other
                WidthX();
                CMP #1
                if (Z)                              // a byte sum
                {
                    LDA ConstL
                    if (NZ)
                    {
                        EmitByteConst();
                        LDA Op
                        CMP #'+'
                        if (Z) { LDA # OpCode.ADDB } else { LDA # OpCode.SUBB }
                        EmitByte();
                    }
                    byteOnStack();
                    return;
                }
                LDA ConstL
                ORA ConstH
                if (Z) { result(); return; }        // x + 0, x - 0
            }
        }
        LDA ConstL
        LDX ConstH
        EmitConst();
        LDA Op
        opFor();
        EmitByte();
        result();
    }

    // The left a constant, the right still to be pushed
    leftConst()
    {
        LDA Op
        CMP #'*'
        if (Z)
        {
            LDA #2
            Push();
            LDA LeftL
            LDX LeftH
            byConst();
            return;
        }
        CMP #'/'
        if (NZ)
        {
            CMP #'%'
            if (NZ)                       // + or -: c - x is -x + c
            {
                LDA #2
                LDX Ctx
                CPX #1
                if (Z)
                {
                    LDX # Other
                    WidthX();
                    CMP #1
                    if (Z)
                    {
                        LDX #0
                        WidthX();
                    }
                }
                STA Tmp3                  // 1: a byte sum
                Push();
                LDA Op
                CMP #'-'
                if (Z)
                {
                    LDA # OpCode.NEGW
                    LDX Tmp3
                    CPX #1
                    if (Z) { LDA # OpCode.NEGB }
                    EmitByte();
                }
                LDA LeftL
                ORA LeftH
                if (NZ)
                {
                    LDA Tmp3
                    CMP #1
                    if (Z)
                    {
                        LDA LeftL
                        EmitByteConst();
                        LDA # OpCode.ADDB
                        EmitByte();
                        byteOnStack();
                        return;
                    }
                    LDA LeftL
                    LDX LeftH
                    EmitConst();
                    LDA # OpCode.ADDW
                    EmitByte();
                }
                LDA Tmp3
                CMP #1
                if (Z) { byteOnStack(); return; }
                result();
                return;
            }
        }
        LDA #2                            // c / x, c % x
        Push();
        LDA LeftL
        LDX LeftH
        EmitConst();
        LDA # OpCode.SWAPW
        EmitByte();
        LDA Op
        opFor();
        EmitByte();
        result();
    }

    // The word on the stack times the constant A (low), X (high)
    byConst()
    {
        CPX #0
        if (Z)
        {
            CMP #1
            if (Z) { result(); return; }          // x * 1
            CMP #2
            if (Z)                                // x * 2: x + x
            {
                LDA # OpCode.DUPW
                EmitByte();
                LDA # OpCode.ADDW
                EmitByte();
                result();
                return;
            }
            TAX
            LDA # OpCode.MULIB
            Emit2();
            result();
            return;
        }
        EmitConst();
        LDA #'*'
        opFor();
        EmitByte();
        result();
    }

    // A = the instruction for operator A with both words on the stack (signed: ResType int)
    opFor()
    {
        LDX ResType
        CMP #'+'
        if (Z) { LDA # OpCode.ADDW return; }
        CMP #'-'
        if (Z) { LDA # OpCode.SUBW return; }
        CMP #'*'
        if (Z)
        {
            LDA # OpCode.MULW
            CPX # Kw.Int
            if (Z) { LDA # OpCode.MULI }
            return;
        }
        CMP #'/'
        if (Z)
        {
            LDA # OpCode.DIVW
            CPX # Kw.Int
            if (Z) { LDA # OpCode.DIVI }
            return;
        }
        LDA # OpCode.MODW
        CPX # Kw.Int
        if (Z) { LDA # OpCode.MODI }
    }

    // A call (Rec: the function's record, FnIdx: its number): a word for its value if it has a
    // type, the arguments (each as wide as it is), CALL, the arguments dropped. CRet: its type.
    // A task is started, not called
    notTask()
    {
        LDY # Field.Task
        LDA [Rec], Y
        if (NZ)
        {
            LDA #(MsgIsTask % 256)
            LDY #(MsgIsTask / 256)
            ErrorName();
        }
    }

    Call()
    {
        notTask();
        LDA FnIdx
        ASL A
        CLC
        ADC #4                        // its ID: function 0 of the image is the start (Image.asm)
        STA CId
        LDY # Field.Type
        LDA [Rec], Y
        STA CRet
        INY
        INY                           // Field.Args
        LDA [Rec], Y
        STA CLeft
        INY
        LDA [Rec], Y
        STA CMask
        LDY # Field.ArgBytes
        LDA [Rec], Y
        STA CBytes
        LDA RecL                      // its name, for an error
        STA CNameL
        LDA RecH
        STA CNameH
        LDA CRet
        if (NZ)
        {
            LDA # OpCode.PUSHW0
            EmitByte();
        }
        Lexer.Next();
        LDA TokType
        CMP #'('
        if (Z)
        {
            Lexer.Next();
            LDA TokType
            CMP #')'
            if (NZ)
            {
                loop
                {
                    LDA CLeft
                    if (Z) { wrongArgs(); }
                    LDA Ctx
                    PHA
                    LDA CId
                    PHA
                    LDA CRet
                    PHA
                    LDA CBytes
                    PHA
                    LDA CMask
                    PHA
                    LDA CLeft
                    PHA
                    LDA CNameL
                    PHA
                    LDA CNameH
                    PHA
                    LDA CMask
                    AND #1
                    EOR #1
                    INC A                 // 1: a byte argument, 2: a word
                    STA Ctx
                    Expression();
                    LDA Ctx
                    Push();
                    PLA
                    STA CNameH
                    PLA
                    STA CNameL
                    PLA
                    STA CLeft
                    PLA
                    STA CMask
                    PLA
                    STA CBytes
                    PLA
                    STA CRet
                    PLA
                    STA CId
                    PLA
                    STA Ctx
                    LSR CMask
                    DEC CLeft
                    LDA TokType
                    CMP #','
                    if (NZ) { break; }
                    Lexer.Next();
                }
            }
            LDA #')'
            Lexer.Expect();
        }
        LDA CLeft
        if (NZ) { wrongArgs(); }
        LDA # OpCode.CALL
        LDX CId
        Emit2();
        loop
        {
            LDA CBytes
            CMP #2
            if (NC) { break; }
            LDA # OpCode.DROPW
            EmitByte();
            DEC CBytes
            DEC CBytes
        }
        LDA CBytes
        if (NZ)
        {
            LDA # OpCode.DROPB
            EmitByte();
        }
        STZ VKind                     // its value: a word (a byte or char one widened)
        LDA CRet
        CMP # Kw.Char
        if (Z) { LDA # Kw.Int }
        CMP # Kw.Byte
        if (Z) { LDA # Kw.Word }
        STA VType
    }

    wrongArgs()
    {
        LDA CNameL
        STA WhatL
        LDA CNameH
        STA WhatH
        LDA #(MsgArgs % 256)
        LDY #(MsgArgs / 256)
        ErrorWhat();
    }

    // C set if the value is the constant 1
    IsOne()
    {
        LDA VKind
        CMP # Desc.Const
        if (NZ) { CLC return; }
        LDA ConstH
        if (NZ) { CLC return; }
        LDA ConstL
        CMP #1
        if (NZ) { CLC return; }
        SEC
    }

    // The string token's address: PUSHF and its offset after the function's code (filled in at
    // the end, Compile.finish); its characters into StrBuf
    StringAddress()
    {
        LDY FixCount
        CPY #32
        if (NC)
        {
            LDA CodeLenL
            INC A
            STA [FixBuf], Y
            INC FixCount
        }
        LDA # OpCode.PUSHF
        LDX StrLenL
        Emit2();
        LDA TokValL
        STA PtrL
        LDA TokValH
        STA PtrH
        loop
        {
            LDA [Ptr]
            incPtr();
            CMP #'"'
            if (Z) { break; }
            CMP #0x5C
            if (Z)
            {
                LDA [Ptr]
                incPtr();
                Lexer.Escape();
            }
            StrByte();
        }
        LDA #0
        StrByte();
        STZ VKind
        LDA # Kw.Ptr
        STA VType
    }

    incPtr()
    {
        INC PtrL
        if (Z) { INC PtrH }
    }

    // ---- Code ----------------------------------------------------------------------------------

    // Pushes the byte A
    EmitByteConst()
    {
        CMP #0
        if (Z) { LDA # OpCode.PUSHB0 EmitByte(); return; }
        CMP #1
        if (Z) { LDA # OpCode.PUSHB1 EmitByte(); return; }
        TAX
        LDA # OpCode.PUSHB
        Emit2();
    }

    // Pushes the word A (low), X (high)
    EmitConst()
    {
        CPX #0
        if (Z)
        {
            CMP #0
            if (Z) { LDA # OpCode.PUSHW0 EmitByte(); return; }
            CMP #1
            if (Z) { LDA # OpCode.PUSHW1 EmitByte(); return; }
        }
        PHX
        TAX
        LDA # OpCode.PUSHW
        Emit2();
        PLA
        EmitByte();
    }

    // A into the code (counted, but not kept, past 255 bytes). Preserves X, Y.
    EmitByte()
    {
        PHY
        LDY CodeLenH
        if (Z)
        {
            LDY CodeLenL
            STA [CodeBuf], Y
        }
        INC CodeLenL
        if (Z) { INC CodeLenH }
        PLY
    }

    // The instruction A with the operand X. Preserves X, Y.
    Emit2()
    {
        EmitByte();
        TXA
        EmitByte();
    }

    // A into the strings. Preserves X, Y.
    StrByte()
    {
        PHY
        LDY StrLenH
        if (Z)
        {
            LDY StrLenL
            STA [StrBuf], Y
        }
        INC StrLenL
        if (Z) { INC StrLenH }
        PLY
    }
}

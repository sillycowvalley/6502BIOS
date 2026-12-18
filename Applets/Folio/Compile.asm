unit Compile
{
    // Compiles one function, the source in SrcBuf ("def ..." to its "end"), into CodeBuf: the
    // VM's instructions (Applets/VM/Docs/VMOverview.md), then its strings. A value is a word on
    // the VM's stack; a constant is held back (ValFlags.IsConst, ConstL/H) until it is known
    // how it is used, so "x += 1" is INCLW and "n * 3" is MULIB 3. The function's frame: its
    // arguments from BP+5 up (the last one nearest), its locals from BP+0 down, and above its
    // arguments a word for its value when it has a type (the caller pushes it).

    flags Value
    {
        IsConst  = 0x80,
        IsSigned = 0x40,
    }

    const byte vmCodePage = 0x68;     // vm's codePage: the running function's address (VMOverview.md)

    const byte MarkL = 0xA7;          // CodeLen before an instruction that may be taken back
    const byte MarkH = 0xA8;

    // ---- The function --------------------------------------------------------------------------

    Function()
    {
        LDA SrcBufL
        STA PosL
        LDA SrcBufH
        STA PosH
        STZ TokType
        LDA #1
        STA LineNo
        STZ LCount
        STZ CodeLenL
        STZ CodeLenH
        STZ StrLenL
        STZ StrLenH
        STZ FixCount
        STZ NextLocal
        STZ EndedRet
        STZ RetCount
        Lexer.Next();                 // def
        Lexer.Next();
        Lexer.NameToken();
        Names.Lookup();
        if (C)
        {
            LDA Kind
            CMP # Found.Function
            if (NZ) { Names.defined(); }
            LDA FnIdx                 // a redefinition: in its own place
            STA Slot
            LDX # FTab
            Names.Point();
            LDA RecL
            STA FRecL
            LDA RecH
            STA FRecH
            LDY #31
            loop
            {
                LDA [FRec], Y
                STA Backup, Y
                DEY
                if (MI) { break; }
            }
            INC Restore
        }
        else
        {
            LDA FCount
            CMP # MaxFunctions
            if (C) { Names.tooMany(); }
            STA Slot
            LDX # FTab
            Names.Point();
            LDA RecL
            STA FRecL
            LDA RecH
            STA FRecH
            Names.NameInto();
            INC NewFn
        }
        arguments();
        // its type
        LDA #0
        PHA
        LDA TokType
        CMP #':'
        if (Z)
        {
            PLA
            Lexer.Next();
            Lexer.TypeToken();
            PHA
        }
        PLA
        LDY # Field.Type
        STA [FRec], Y
        Lexer.ExpectEOL();

        LDA # OpCode.ENTER            // its locals: the size is filled in at the end
        LDX #0
        Emit2();
        loop
        {
            Lexer.Next();
            LDA TokType
            CMP # Token.EOL
            if (Z) { continue; }
            CMP # Token.Name
            if (Z)
            {
                LDA TokKw
                CMP # Kw.End
                if (Z) { break; }
            }
            statement();
            Lexer.ExpectEOL();
        }
        Lexer.Next();
        Lexer.ExpectEOL();
        LDA #0
        SEC
        SBC NextLocal
        LDY #1
        STA [CodeBuf], Y
        epilogue();
        finish();
        commit();
    }

    // "(a : type, ...)", the arguments: LTab's first records, at BP+5 up, the last one nearest
    arguments()
    {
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
                    Lexer.NameToken();
                    LDA LCount
                    LDX # LTab
                    Names.Find();
                    if (C) { Names.defined(); }
                    Names.AddLocal();
                    Lexer.Next();
                    LDA #':'
                    Lexer.Expect();
                    Lexer.TypeToken();
                    LDY # Field.Type
                    STA [Rec], Y
                    LDA TokType
                    CMP #','
                    if (NZ) { break; }
                    Lexer.Next();
                }
            }
            LDA #')'
            Lexer.Expect();
        }
        LDA LCount
        CMP #(MaxArgs + 1)
        if (C) { Names.tooMany(); }
        LDY # Field.Args
        STA [FRec], Y
        // the offsets, from the last argument back, and the mask of the bytes
        STZ Tmp                       // the mask
        LDA #5
        STA Tmp2                      // the next offset
        LDA LCount
        STA Op
        loop
        {
            LDA Op
            if (Z) { break; }
            DEC Op
            LDA Op
            LDX # LTab
            Names.Point();
            LDY # Field.Type
            LDA [Rec], Y
            Names.Size();
            INY                       // Field.Offset
            CMP #1
            if (Z)
            {
                LDA Tmp2
                STA [Rec], Y
                INC Tmp2
                SEC
                ROL Tmp
            }
            else
            {
                LDA Tmp2
                INC A
                STA [Rec], Y
                INC Tmp2
                INC Tmp2
                ASL Tmp
            }
        }
        LDY # Field.Mask
        LDA Tmp
        STA [FRec], Y
        LDY # Field.ArgBytes
        LDA Tmp2
        SEC
        SBC #5
        STA [FRec], Y
    }

    // The strings after the code, each string's offset in place: C set, CodeLen the size. A
    // function over 255 bytes: "name: N bytes, too big for a page".
    finish()
    {
        CLC
        LDA CodeLenL
        ADC StrLenL
        STA CntL
        LDA CodeLenH
        ADC StrLenH
        STA CntH
        if (NZ)
        {
            STZ LineNo
            LDA FRecL
            LDY FRecH
            Text();
            LDA #':'
            Print.Char();
            Print.Space();
            LDA CntL
            LDX CntH
            PrintWord();
            LDA #(MsgTooBig % 256)
            LDY #(MsgTooBig / 256)
            Text();
            Fail();
        }
        CLC
        LDA CodeBufL
        ADC CodeLenL
        STA PtrL
        LDA CodeBufH
        ADC #0
        STA PtrH
        LDY #0
        loop
        {
            CPY StrLenL
            if (Z) { break; }
            LDA [StrBuf], Y
            STA [Ptr], Y
            INY
        }
        STZ Tmp2
        loop
        {
            LDY Tmp2
            CPY FixCount
            if (Z) { break; }
            LDA [FixBuf], Y
            TAY
            LDA [CodeBuf], Y
            CLC
            ADC CodeLenL
            STA [CodeBuf], Y
            INC Tmp2
        }
        LDA CntL
        STA CodeLenL
    }

    // The new code and source into their own blocks, the old ones freed; the image saved;
    // "name: N bytes".
    commit()
    {
        LDA CodeLenL
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { noMemory(); }
        LDA ZP.IDXL
        STA LeftL
        LDA ZP.IDXH
        STA LeftH
        LDA SrcLenL
        STA ZP.ACCL
        LDA SrcLenH
        STA ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            LDA LeftL
            STA ZP.IDXL
            LDA LeftH
            STA ZP.IDXH
            Memory.Free();
            noMemory();
        }
        LDA ZP.IDXL
        STA MarkL
        LDA ZP.IDXH
        STA MarkH
        LDY #0
        loop
        {
            CPY CodeLenL
            if (Z) { break; }
            LDA [CodeBuf], Y
            STA [Left], Y
            INY
        }
        LDA MarkL
        STA ZP.IDXL
        LDA MarkH
        STA ZP.IDXH
        LDA SrcBufL
        STA ZP.IDYL
        LDA SrcBufH
        STA ZP.IDYH
        LDA SrcLenL
        STA CntL
        LDA SrcLenH
        STA CntH
        Copy();
        LDA Restore
        if (NZ)                       // a redefinition: the old blocks go
        {
            LDY # Field.Code
            freeField();
            LDY # Field.Src
            freeField();
        }
        LDY # Field.Code
        LDA LeftL
        STA [FRec], Y
        INY
        LDA LeftH
        STA [FRec], Y
        INY
        LDA CodeLenL
        STA [FRec], Y
        INY                           // Field.Src
        LDA MarkL
        STA [FRec], Y
        INY
        LDA MarkH
        STA [FRec], Y
        INY                           // Field.SrcLen
        LDA SrcLenL
        STA [FRec], Y
        INY
        LDA SrcLenH
        STA [FRec], Y
        LDA NewFn
        if (NZ)
        {
            INC FCount
            STZ NewFn
        }
        STZ Restore
        Image.Save();
        LDA FRecL
        LDY FRecH
        Text();
        LDA #':'
        Print.Char();
        Print.Space();
        LDA CodeLenL
        LDX #0
        PrintWord();
        LDA #(MsgBytes % 256)
        LDY #(MsgBytes / 256)
        Text();
    }

    // Frees the block whose address is at field Y of FRec
    freeField()
    {
        LDA [FRec], Y
        STA ZP.IDXL
        INY
        LDA [FRec], Y
        STA ZP.IDXH
        Memory.Free();
    }

    noMemory()
    {
        LDA #(MsgMemory % 256)
        LDY #(MsgMemory / 256)
        Error();
    }

    // Copies CntL/H bytes from [IDY] to [IDX]
    Copy()
    {
        loop
        {
            LDA CntL
            ORA CntH
            if (Z) { break; }
            LDA [ZP.IDY]
            STA [ZP.IDX]
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            LDA CntL
            if (Z) { DEC CntH }
            DEC CntL
        }
    }

    // ---- Statements: each starts at its first token and ends at the end of its line ------------

    statement()
    {
        STZ EndedRet
        LDA TokType
        CMP # Token.Name
        if (NZ) { ErrorSyntax(); }
        LDA TokKw
        switch (A)
        {
            case Kw.Var:
            {
                Names.Locals();
            }
            case Kw.Print:
            {
                printStatement();
            }
            case Kw.Return:
            {
                returnStatement();
            }
            case 0:
            {
                Names.Lookup();
                if (NC) { unknown(); }
                LDA Kind
                CMP # Found.Function
                if (Z)
                {
                    callExpr();
                    LDA CRet
                    if (NZ)
                    {
                        LDA # OpCode.DROPW    // its value is not used
                        EmitByte();
                    }
                    return;
                }
                assignment();
            }
            default:
            {
                ErrorSyntax();
            }
        }
    }

    unknown()
    {
        LDA #(MsgUnknown % 256)
        LDY #(MsgUnknown / 256)
        ErrorName();
    }

    // "x := e", "x += e", "x -= e" (Rec: x's record, Kind: local or global)
    assignment()
    {
        LDY # Field.Type
        LDA [Rec], Y
        STA AsgType
        INY
        LDA [Rec], Y
        STA AsgOff
        LDA Kind
        STA AsgKind
        Lexer.Next();
        LDA TokType
        STA AsgOp
        CMP # Token.Assign
        if (NZ)
        {
            CMP # Token.AddTo
            if (NZ)
            {
                CMP # Token.SubFrom
                if (NZ) { ErrorSyntax(); }
            }
        }
        Lexer.Next();
        LDA AsgOp
        CMP # Token.Assign
        if (Z)
        {
            Expression();
            store();
            return;
        }
        // a local word += e: ADDLW, or INCLW for 1
        LDA AsgKind
        CMP # Found.Local
        if (Z)
        {
            LDA AsgOp
            CMP # Token.AddTo
            if (Z)
            {
                LDA AsgType
                Names.Size();
                CMP #2
                if (Z)
                {
                    Expression();
                    isOne();
                    if (C)
                    {
                        LDA # OpCode.INCLW
                    }
                    else
                    {
                        materialize();
                        LDA # OpCode.ADDLW
                    }
                    LDX AsgOff
                    Emit2();
                    return;
                }
            }
        }
        LDA CodeLenL
        STA MarkL
        LDA CodeLenH
        STA MarkH
        LDA AsgType
        LDX AsgOff
        LDY AsgKind
        loadVar();
        Expression();
        LDA AsgKind                   // a local byte += 1: INCLB
        CMP # Found.Local
        if (Z)
        {
            LDA AsgOp
            CMP # Token.AddTo
            if (Z)
            {
                isOne();
                if (C)
                {
                    LDA MarkL
                    STA CodeLenL
                    LDA MarkH
                    STA CodeLenH
                    LDA # OpCode.INCLB
                    LDX AsgOff
                    Emit2();
                    return;
                }
            }
        }
        materialize();
        LDA AsgOp
        CMP # Token.AddTo
        if (Z)
        {
            LDA # OpCode.ADDW
        }
        else
        {
            LDA # OpCode.SUBW
        }
        EmitByte();
        store();
    }

    // The value into the variable AsgType, AsgOff, AsgKind
    store()
    {
        LDA AsgType
        Names.Size();
        CMP #1
        if (Z)
        {
            byteValue();
            LDA AsgKind
            CMP # Found.Local
            if (Z) { LDA # OpCode.POPLB } else { LDA # OpCode.POPGB }
        }
        else
        {
            materialize();
            LDA AsgKind
            CMP # Found.Local
            if (Z) { LDA # OpCode.POPLW } else { LDA # OpCode.POPGW }
        }
        LDX AsgOff
        Emit2();
    }

    // Pushes the variable of type A at offset X, Y = Found.Local or Found.Global, as a word
    loadVar()
    {
        PHA
        Names.Size();
        CMP #1
        if (Z)
        {
            CPY # Found.Local
            if (Z) { LDA # OpCode.PUSHLB } else { LDA # OpCode.PUSHGB }
            Emit2();
            LDA # OpCode.PUSHB0
            EmitByte();
        }
        else
        {
            CPY # Found.Local
            if (Z) { LDA # OpCode.PUSHLW } else { LDA # OpCode.PUSHGW }
            Emit2();
        }
        STZ ValFlags
        PLA
        CMP # Kw.Int
        if (Z)
        {
            LDA # Value.IsSigned
            STA ValFlags
        }
    }

    // "print a, b ...": a string, "char e" (the character), or e (in decimal)
    printStatement()
    {
        Lexer.Next();
        LDA TokType
        CMP # Token.EOL
        if (Z) { return; }
        loop
        {
            LDA TokType
            CMP # Token.Str
            if (Z)
            {
                printString();
                Lexer.Next();
            }
            else
            {
                LDA TokKw
                CMP # Kw.Char
                if (Z)
                {
                    Lexer.Next();
                    Expression();
                    byteValue();
                    LDA # OpCode.POPA
                    EmitByte();
                    LDA # OpCode.SYSCALL
                    LDX # SysCall.PrintChar
                    Emit2();
                }
                else
                {
                    Expression();
                    materialize();
                    LDA ValFlags
                    AND # Value.IsSigned
                    if (NZ)
                    {
                        LDA # OpCode.DUPW         // the high word: 0 or 0xFFFF
                        EmitByte();
                        LDA # OpCode.SHRW
                        LDX #15
                        Emit2();
                        LDA # OpCode.NEGW
                        EmitByte();
                    }
                    else
                    {
                        LDA # OpCode.PUSHW0
                        EmitByte();
                    }
                    LDA # OpCode.POPZQ
                    LDX # ZP.TOP0
                    Emit2();
                    LDA # OpCode.SYSCALL
                    LDX # SysCall.LongPrint
                    Emit2();
                }
            }
            LDA TokType
            CMP #','
            if (NZ) { break; }
            Lexer.Next();
        }
    }

    // The string token: its characters go after the code (finish), its address is the
    // function's (vm's codePage) plus its offset there
    printString()
    {
        LDA TokValL
        STA PtrL
        LDA TokValH
        STA PtrH
        LDA [Ptr]
        CMP #'"'
        if (Z) { return; }            // ""
        LDY #1
        CMP #0x5C
        if (Z) { INY }
        LDA [Ptr], Y
        CMP #'"'
        if (Z)                        // one character: PrintChar, or PrintNewLine for "\n"
        {
            LDA [Ptr]
            CMP #0x5C
            if (Z)
            {
                LDY #1
                LDA [Ptr], Y
                Lexer.Escape();
            }
            CMP #0x0A
            if (Z)
            {
                LDA # OpCode.SYSCALL
                LDX # SysCall.PrintNewLine
                Emit2();
                return;
            }
            TAX
            LDA # OpCode.PUSHB
            Emit2();
            LDA # OpCode.POPA
            EmitByte();
            LDA # OpCode.SYSCALL
            LDX # SysCall.PrintChar
            Emit2();
            return;
        }
        LDA # OpCode.PUSHZW
        LDX # vmCodePage
        Emit2();
        LDY FixCount
        CPY #32
        if (NC)
        {
            LDA CodeLenL
            INC A
            STA [FixBuf], Y
            INC FixCount
        }
        LDA # OpCode.PUSHB
        LDX StrLenL
        Emit2();
        LDA # OpCode.PUSHB0
        EmitByte();
        LDA # OpCode.ADDW
        EmitByte();
        LDA # OpCode.POPZW
        LDX # ZP.STR
        Emit2();
        LDA # OpCode.SYSCALL
        LDX # SysCall.PrintString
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
    }

    incPtr()
    {
        INC PtrL
        if (Z) { INC PtrH }
    }

    // "return" or "return e"
    returnStatement()
    {
        Lexer.Next();
        LDY # Field.Type
        LDA [FRec], Y
        if (NZ)
        {
            PHA
            Expression();
            PLA
            Names.Size();
            CMP #1
            if (Z)
            {
                byteValue();          // a byte: its value is 0-255
                LDA # OpCode.PUSHB0
                EmitByte();
            }
            else
            {
                materialize();
            }
            LDY # Field.ArgBytes
            LDA [FRec], Y
            CLC
            ADC #6                    // the low byte of the word above the arguments
            TAX
            LDA # OpCode.POPLW
            Emit2();
        }
        LDY RetCount              // to the epilogue (Function)
        CPY #32
        if (C) { Names.tooMany(); }
        TYA
        CLC
        ADC #32
        TAY
        LDA CodeLenL
        INC A
        STA [FixBuf], Y
        INC RetCount
        LDA # OpCode.BRAF
        LDX #0
        Emit2();
        LDA #1
        STA EndedRet
    }

    // The end of the function, where every return goes: its locals dropped, LEAVE, RET. A
    // return just before it falls through.
    epilogue()
    {
        LDA EndedRet
        if (NZ)
        {
            SEC
            LDA CodeLenL
            SBC #2
            STA CodeLenL
            LDA CodeLenH
            SBC #0
            STA CodeLenH
            DEC RetCount
        }
        LDA CodeLenL
        STA Tmp2                      // where the returns go
        LDA #0
        SEC
        SBC NextLocal
        STA Tmp
        loop
        {
            LDA Tmp
            CMP #2
            if (NC) { break; }
            LDA # OpCode.DROPW
            EmitByte();
            DEC Tmp
            DEC Tmp
        }
        LDA Tmp
        if (NZ)
        {
            LDA # OpCode.DROPB
            EmitByte();
        }
        LDA # OpCode.LEAVE
        EmitByte();
        LDA # OpCode.RET
        EmitByte();
        loop
        {
            LDA RetCount
            if (Z) { break; }
            DEC RetCount
            CLC
            ADC #31
            TAY
            LDA [FixBuf], Y
            TAY
            STA Tmp
            CLC                       // the offset: from the byte after the operand
            LDA Tmp2
            SBC Tmp
            STA [CodeBuf], Y
        }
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
            LDA ValFlags
            PHA
            LDA ConstL
            PHA
            LDA ConstH
            PHA
            Lexer.Next();
            term();
            PLA
            STA LeftH
            PLA
            STA LeftL
            PLA
            STA LeftFlags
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
            LDA ValFlags
            PHA
            LDA ConstL
            PHA
            LDA ConstH
            PHA
            Lexer.Next();
            unary();
            PLA
            STA LeftH
            PLA
            STA LeftL
            PLA
            STA LeftFlags
            PLA
            STA Op
            combine();
        }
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
            LDA ValFlags
            if (MI)
            {
                SEC
                LDA #0
                SBC ConstL
                STA ConstL
                LDA #0
                SBC ConstH
                STA ConstH
                LDA ValFlags
                ORA # Value.IsSigned
                STA ValFlags
                return;
            }
            LDA # OpCode.NEGW
            EmitByte();
            return;
        }
        primary();
    }

    // p: a number | ( e ) | a variable | a call
    primary()
    {
        LDA TokType
        CMP # Token.Number
        if (Z)
        {
            LDA # Value.IsConst
            STA ValFlags
            LDA TokValL
            STA ConstL
            LDA TokValH
            STA ConstH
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
        Lexer.NameToken();
        Names.Lookup();
        if (NC) { unknown(); }
        LDA Kind
        CMP # Found.Function
        if (Z)
        {
            LDY # Field.Type
            LDA [Rec], Y
            if (Z)
            {
                LDA #(MsgNoValue % 256)
                LDY #(MsgNoValue / 256)
                ErrorName();
            }
            callExpr();
            return;
        }
        LDY # Field.Offset
        LDA [Rec], Y
        TAX
        LDY # Field.Type
        LDA [Rec], Y
        LDY Kind
        loadVar();
        Lexer.Next();
    }

    // The left (LeftFlags, LeftL/H) Op the right (ValFlags, ConstL/H): constants are added and
    // taken away here; a constant on one side is used as an operand where an instruction takes
    // one (MULIB, DIVIB)
    combine()
    {
        LDA LeftFlags
        ORA ValFlags
        AND # Value.IsSigned
        STA Tmp                       // the result is signed if either side is
        LDA LeftFlags
        if (MI)
        {
            LDA ValFlags
            if (MI)                   // both constants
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
                    constResult();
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
                    constResult();
                    return;
                }
                LDA LeftL
                LDX LeftH
                emitConst();
                rightConst();
                return;
            }
            leftConst();
            return;
        }
        LDA ValFlags
        if (MI)
        {
            rightConst();
            return;
        }
        LDA Op
        opFor();
        EmitByte();
        LDA Tmp
        STA ValFlags
    }

    constResult()
    {
        LDA Tmp
        ORA # Value.IsConst
        STA ValFlags
    }

    // The left is on the stack, the right a constant
    rightConst()
    {
        LDA Op
        CMP #'*'
        if (Z)
        {
            LDA ConstH
            if (Z)
            {
                LDA ConstL
                CMP #1
                if (Z) { notConst(); return; }       // x * 1
                LDA # OpCode.MULIB
                LDX ConstL
                Emit2();
                notConst();
                return;
            }
        }
        LDA Op
        CMP #'/'
        if (Z)
        {
            LDA ConstH
            if (Z)
            {
                LDA ConstL
                CMP #1
                if (Z) { notConst(); return; }       // x / 1
                CMP #0
                if (NZ)
                {
                    LDA Tmp
                    if (NZ)                         // signed by a byte: DIVIB
                    {
                        LDA # OpCode.DIVIB
                        LDX ConstL
                        Emit2();
                        notConst();
                        return;
                    }
                }
            }
        }
        LDA Op
        CMP #'*'
        if (NZ)
        {
            CMP #'/'
            if (NZ)
            {
                CMP #'%'
                if (NZ)                           // + or -
                {
                    LDA ConstL
                    ORA ConstH
                    if (Z) { notConst(); return; }   // x + 0, x - 0
                }
            }
        }
        LDA ConstL
        LDX ConstH
        emitConst();
        LDA Op
        opFor();
        EmitByte();
        notConst();
    }

    // The left a constant, the right on the stack
    leftConst()
    {
        LDA Op
        CMP #'-'
        if (Z)
        {
            LDA # OpCode.NEGW         // c - x: -x + c
            EmitByte();
            LDA #'+'
            STA Op
        }
        CMP #'*'
        if (Z)
        {
            LDA LeftH
            if (Z)
            {
                LDA # OpCode.MULIB
                LDX LeftL
                Emit2();
                notConst();
                return;
            }
        }
        LDA LeftL
        LDX LeftH
        emitConst();
        LDA Op
        CMP #'/'
        if (Z) { swap(); }
        CMP #'%'
        if (Z) { swap(); }
        LDA Op
        opFor();
        EmitByte();
        notConst();
    }

    swap()
    {
        LDA # OpCode.SWAPW
        EmitByte();
    }

    notConst()
    {
        LDA Tmp
        STA ValFlags
    }

    // A = the instruction for Op with both sides on the stack (Tmp: signed)
    opFor()
    {
        CMP #'+'
        if (Z) { LDA # OpCode.ADDW return; }
        CMP #'-'
        if (Z) { LDA # OpCode.SUBW return; }
        CMP #'*'
        if (Z) { LDA # OpCode.MULW return; }
        LDX Tmp
        CMP #'/'
        if (Z)
        {
            LDA # OpCode.DIVW
            CPX #0
            if (NZ) { LDA # OpCode.DIVI }
            return;
        }
        LDA # OpCode.MODW
        CPX #0
        if (NZ) { LDA # OpCode.MODI }
    }

    // A call (Rec: the function's record, FnIdx: its number): a word for its value if it has a
    // type, the arguments, CALL, and the arguments dropped. CRet: its type.
    callExpr()
    {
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
                    Expression();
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
                    LSR CMask
                    if (C) { byteValue(); } else { materialize(); }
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
        STZ ValFlags
        LDA CRet
        CMP # Kw.Int
        if (Z)
        {
            LDA # Value.IsSigned
            STA ValFlags
        }
    }

    wrongArgs()
    {
        LDA #(MsgArgs % 256)
        LDY #(MsgArgs / 256)
        Error();
    }

    // C set if the value is the constant 1
    isOne()
    {
        LDA ValFlags
        if (PL) { CLC return; }
        LDA ConstH
        if (NZ) { CLC return; }
        LDA ConstL
        CMP #1
        if (NZ) { CLC return; }
        SEC
    }

    // A constant held back is pushed now (a word)
    materialize()
    {
        LDA ValFlags
        if (PL) { return; }
        AND #(~Value.IsConst & 0xFF)
        STA ValFlags
        LDA ConstL
        LDX ConstH
        emitConst();
    }

    // The value as a byte: a constant pushed as one, else the high byte dropped
    byteValue()
    {
        LDA ValFlags
        if (MI)
        {
            AND #(~Value.IsConst & 0xFF)
            STA ValFlags
            LDA ConstL
            if (Z) { LDA # OpCode.PUSHB0 EmitByte(); return; }
            CMP #1
            if (Z) { LDA # OpCode.PUSHB1 EmitByte(); return; }
            LDA # OpCode.PUSHB
            LDX ConstL
            Emit2();
            return;
        }
        LDA # OpCode.DROPB
        EmitByte();
    }

    // Pushes the word A (low), X (high)
    emitConst()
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

    // ---- Code ----------------------------------------------------------------------------------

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

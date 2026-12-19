unit Compile
{
    // Compiles one function, the source in SrcBuf ("def ..." to its "end"), into CodeBuf: the
    // VM's instructions (Applets/VM/Docs/VMOverview.md), then its strings (PUSHF finds them).
    // The function's frame: its arguments from BP+5 up (the last one nearest), its locals from
    // BP+0 down, and above its arguments a word for its value when it has a type (the caller
    // pushes it). Expressions are in Expr.asm, branches and loops in Flow.asm.

    const byte MarkL = 0xA7;          // CodeLen before an instruction that may be taken back
    const byte MarkH = 0xA8;

    // ---- The function --------------------------------------------------------------------------

    // A task whose variables no longer fit its old bytes is compiled again above the others'
    const byte[] moving = { 0, 0 };   // 1: compiling again; the base

    Function()
    {
        loop
        {
            once();
            if (NC) { break; }
        }
    }

    // C set when it is to be compiled again (a task moved)
    once()
    {
        begin();
        Lexer.Next();                 // def, task or declare
        STZ IsTask
        STZ declaring
        LDA TokKw
        CMP # Kw.Task
        if (Z) { INC IsTask }
        CMP # Kw.Declare
        if (Z) { INC declaring }
        Lexer.Next();
        Lexer.NameToken();
        Names.Lookup();
        LDX #0
        if (NC)
        {
            LDA RenameOf              // a rename in EDIT: the old function's place (Files.renaming)
            if (NZ)
            {
                DEC A
                STA FnIdx
                LDA # Found.Function
                STA Kind
                INX
                SEC
            }
        }
        STZ RenameOf
        if (C)
        {
            PHX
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
            INC HaveName              // errors name it from here on
            backup();
            PLX
            if (NZ)                   // renamed: the new name (an error puts the old one back)
            {
                LDY #15
                loop
                {
                    LDA NameBuf, Y
                    STA [FRec], Y
                    DEY
                    if (MI) { break; }
                }
            }
            LDY # Field.Task          // a def stays a def, a task a task
            LDA [FRec], Y
            CMP IsTask
            if (NZ)
            {
                STZ HaveName
                Names.defined();
            }
            LDA IsTask
            if (NZ)                   // its old bytes first (spans: moved if they do not fit)
            {
                INY
                LDA [FRec], Y
                STA TaskBase
            }
        }
        else
        {
            LDA IsTask
            if (NZ)
            {
                Tasks.Count();
                CMP # Tasks.MaxTasks
                if (C)
                {
                    LDA #(MsgTasks % 256)
                    LDY #(MsgTasks / 256)
                    Error();
                }
                LDA GUsed
                STA TaskBase
            }
            STZ Slot                  // the first hole (a function forgotten), else a new one
            loop
            {
                LDA Slot
                CMP FCount
                if (Z)
                {
                    CMP # MaxFunctions
                    if (C) { Names.tooMany(); }
                    INC NewFn
                    break;
                }
                LDX # FTab
                Names.Point();
                LDA [Rec]
                if (Z) { break; }
                INC Slot
            }
            LDA Slot
            LDX # FTab
            Names.Point();
            LDA RecL
            STA FRecL
            LDA RecH
            STA FRecH
            LDA NewFn
            if (Z) { backup(); }      // a hole: it stays one if this fails
            INC HaveName              // errors name it from here on
            Names.NameInto();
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
        LDA Restore
        if (NZ) { redefinition(); }
        LDY # Field.Declared
        LDA declaring
        STA [FRec], Y                 // a def gives it a body; a declare has none
        if (NZ)
        {
            LDA # OpCode.HALT         // its code until its def: stops cleanly if it is called
            EmitByte();
            finish();
            commit();
            CLC
            return;
        }
        LDA moving
        if (NZ)                       // compiled again, at the top of the others' bytes
        {
            LDA moving + 1
            STA TaskBase
            STZ moving
        }
        LDA TaskBase
        STA TaskNext
        LDA IsTask
        if (NZ)                       // a task: no arguments, no type, no frame
        {
            LDY # Field.Type
            LDA [FRec], Y
            ORA LCount
            if (NZ)
            {
                LDA #(MsgTaskArgs % 256)
                LDY #(MsgTaskArgs / 256)
                Error();
            }
        }
        else
        {
            LDA # OpCode.ENTER        // its locals: the size is filled in at the end
            LDX #0
            Emit2();
        }
        Block();
        CMP # Kw.End
        if (NZ) { ErrorSyntax(); }
        Lexer.Next();
        Lexer.ExpectEOL();
        LDA IsTask
        if (NZ)
        {
            LDA EndedRet
            if (Z)
            {
                LDA # OpCode.STOP     // the end of a task
                EmitByte();
            }
        }
        else
        {
            LDA #0
            SEC
            SBC NextLocal
            LDY #1
            STA [CodeBuf], Y
            epilogue();
        }
        LDA IsTask
        if (NZ)
        {
            Spans();
            if (C)                    // its variables meet another's bytes: again, at the top
            {
                LDA Restore
                if (NZ)
                {
                    LDY #31
                    loop
                    {
                        LDA Backup, Y
                        STA [FRec], Y
                        DEY
                        if (MI) { break; }
                    }
                    STZ Restore
                    LDA Slot
                    INC A
                    STA RenameOf      // (a rename finds its place again)
                }
                LDA spans
                STA moving + 1
                LDA #1
                STA moving
                SEC
                return;
            }
        }
        finish();
        commit();
        CLC
    }

    // FRec into Backup, so an error puts it back
    backup()
    {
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

    // The source in SrcBuf from its start; nothing compiled yet
    begin()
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
        STZ LoopDepth
        STZ BreakCount
        STZ HaveName
        STZ StepLen
        STZ StoreOn
        STZ Push2On
    }

    // A function with no name, no arguments and no type, for the record of a statement
    const byte[] hiddenRec = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // Statements typed at the prompt (in SrcBuf, then "end"): the body of a hidden function, its
    // code in CodeBuf (CodeLenL bytes), as a def's would be. Errors as a def's, with no name;
    // A = the first line's number (0 for one line: errors then say no line).
    Statement()
    {
        PHA
        begin();
        PLA
        STA LineNo
        STZ IsTask
        STZ declaring
        LDA #(hiddenRec % 256)
        STA FRecL
        LDA #(hiddenRec / 256)
        STA FRecH
        LDA # OpCode.ENTER            // its locals: the size is filled in at the end
        LDX #0
        Emit2();
        Block();
        CMP # Kw.End
        if (NZ) { ErrorSyntax(); }
        LDA #0
        SEC
        SBC NextLocal
        LDY #1
        STA [CodeBuf], Y
        epilogue();
        finish();
    }

    // The globals page: spans the byte after the last in use, without the function being
    // redefined (Restore: Slot), also in X; C set when TaskBase .. TaskNext meets the bytes of another
    // global or task
    const byte[] spans = { 0, 0, 0, 0 };   // the top, a clash, the span's first byte, a count

    Spans()
    {
        STZ spans
        STZ spans + 1
        STZ spans + 3
        loop                          // the globals
        {
            LDA spans + 3
            CMP GCount
            if (Z) { break; }
            LDX # GTab
            Names.Point();
            LDY # Field.Offset
            LDA [Rec], Y
            STA spans + 2
            DEY
            LDA [Rec], Y
            Names.Size();
            CLC
            ADC spans + 2
            span();
            INC spans + 3
        }
        STZ spans + 3
        loop                          // the tasks
        {
            LDA spans + 3
            CMP FCount
            if (Z) { break; }
            LDX Restore
            if (NZ)
            {
                CMP Slot
                if (Z) { INC spans + 3 continue; }
            }
            LDX # FTab
            Names.Point();
            LDY # Field.Task
            LDA [Rec], Y
            if (NZ)
            {
                INY
                LDA [Rec], Y
                STA spans + 2
                INY
                CLC
                ADC [Rec], Y
                span();
            }
            INC spans + 3
        }
        LDX spans                     // X: the top
        LDA spans + 1
        CMP #1
    }

    // A span from spans + 2 to A (the byte after it): the top, and a clash
    span()
    {
        STA Tmp3
        CMP spans
        if (C) { STA spans }
        LDA spans + 2
        CMP TaskNext
        if (NC)
        {
            LDA TaskBase
            CMP Tmp3
            if (NC) { INC spans + 1 }
        }
    }

    // A redefinition. Of a function only declared: its arguments and type must be the declared
    // ones. A declare for a function with a body: refused. Else: argsChanged
    redefinition()
    {
        LDA Backup                    // a hole taken: nothing to check
        if (Z) { return; }
        LDY # Field.Declared
        LDA Backup, Y
        if (NZ)
        {
            SameSignature();
            if (NC)
            {
                LDA #(msgDiffers % 256)
                LDY #(msgDiffers / 256)
                refuse();
            }
            return;
        }
        LDA declaring
        if (NZ)
        {
            LDA #(msgDefined % 256)
            LDY #(msgDefined / 256)
            refuse();
        }
        argsChanged();
    }

    // "f" and the message at A (low), Y (high); the old record stays (Fail)
    refuse()
    {
        PHA
        PHY
        LDA FRecL
        LDY FRecH
        Text();
        PLY
        PLA
        Text();
        Print.NewLine();
        Fail();
    }

    const string msgDiffers  = ": arguments differ from its declare";
    const string msgDefined  = ": already defined";
    const string msgDeclared = ": declared\n";
    const byte[] declaring   = { 0 };     // 1 while a declare is compiled

    // A redefinition with other arguments (their number or sizes) or another type is refused
    // while other functions or tasks still call it, and the old one stays: Files.ArgsCallers
    // says by whom
    argsChanged()
    {
        SameSignature();
        if (C) { return; }            // the same: its callers fit it
        Files.ArgsCallers();          // changed: refused if it is still called
        if (C) { Fail(); }
    }

    // C set if FRec has the arguments (their number, sizes and bytes) and the type of Backup,
    // the record it replaces
    const byte[] signature = { Field.Type, Field.Args, Field.Mask, Field.ArgBytes };
    SameSignature()
    {
        LDX #3
        loop
        {
            LDY signature, X
            LDA [FRec], Y
            CMP Backup, Y
            if (NZ) { CLC return; }
            DEX
            if (MI) { SEC return; }
        }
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
            FreeField();
            LDY # Field.Src
            FreeField();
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
        LDY # Field.Task              // a task: its bytes of the globals page are in use
        LDA IsTask
        STA [FRec], Y
        if (NZ)
        {
            INY
            LDA TaskBase
            STA [FRec], Y
            INY
            LDA TaskNext
            SEC
            SBC TaskBase
            STA [FRec], Y
            LDA TaskNext              // in use: up to the last byte of any
            CMP spans
            if (NC) { LDA spans }
            STA GUsed
        }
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
        LDA declaring
        if (NZ)
        {
            LDA #(msgDeclared % 256)
            LDY #(msgDeclared / 256)
            Text();
            return;
        }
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
    FreeField()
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

    // Statements up to "end" or "else": A = which (Kw.End, Kw.Else)
    Block()
    {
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
                if (Z) { return; }
                CMP # Kw.Else
                if (Z) { return; }
            }
            statement();
            Lexer.ExpectEOL();
        }
    }

    statement()
    {
        STZ EndedRet
        LDA #2
        STA Ctx
        LDA TokType
        CMP #'['
        if (Z)
        {
            pointerAssignment();
            return;
        }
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
            case Kw.Word:
            {
                wordAssignment();
            }
            case Kw.Int:
            {
                wordAssignment();
            }
            case Kw.If:
            {
                Flow.If();
            }
            case Kw.While:
            {
                Flow.While();
            }
            case Kw.Repeat:
            {
                Flow.Repeat();
            }
            case Kw.Forever:
            {
                Flow.Forever();
            }
            case Kw.For:
            {
                Flow.For();
            }
            case Kw.Break:
            {
                Flow.Break();
            }
            case Kw.Start:
            {
                Tasks.Start();
            }
            case Kw.Wait:
            {
                Tasks.Wait();
            }
            case Kw.Yield:
            {
                Tasks.Yield();
            }
            case Kw.Pin:
            {
                Tasks.Pin();
            }
            case Kw.Free:
            {
                Lexer.Next();
                Expression();
                LDA #2
                Push();
                LDA # OpCode.POPZW
                LDX # ZP.IDX
                Emit2();
                LDA # OpCode.SYSCALL
                LDX # SysCall.MemFree
                Emit2();
            }
            case 0:
            {
                Names.Lookup();
                if (NC) { Unknown(); }
                LDA Kind
                CMP # Found.Function
                if (Z)
                {
                    Call();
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

    Unknown()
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
        LDA AsgType
        Names.Size();
        STA Ctx                       // the value goes into a byte or a word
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
            Flow.Value();
            store();
            return;
        }
        // a local word += e: INCLW for 1, ADDLL for a local word, else ADDLW
        LDA AsgKind
        CMP # Found.Local
        if (Z)
        {
            LDA AsgOp
            CMP # Token.AddTo
            if (Z)
            {
                LDA Ctx
                CMP #2
                if (Z)
                {
                    Expression();
                    IsOne();
                    if (C)
                    {
                        LDA # OpCode.INCLW
                        LDX AsgOff
                        Emit2();
                        return;
                    }
                    LDA VKind
                    CMP # Desc.Local
                    if (Z)
                    {
                        LDA VType
                        CMP # Kw.Word
                        if (C)
                        {
                            LDA # OpCode.ADDLL
                            LDX AsgOff
                            Emit2();
                            LDA VOff
                            EmitByte();
                            return;
                        }
                    }
                    LDA #2
                    Push();
                    LDA # OpCode.ADDLW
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
        STZ StoreOn                   // this push may be taken back
        STZ Push2On
        LDA AsgKind                   // x, e, ADDB or ADDW (SUBB, SUBW), x
        INC A
        STA VKind
        LDA AsgType
        STA VType
        LDA AsgOff
        STA VOff
        LDA Ctx
        Push();
        Expression();
        LDA AsgKind                   // a local byte += 1: INCLB
        CMP # Found.Local
        if (Z)
        {
            LDA AsgOp
            CMP # Token.AddTo
            if (Z)
            {
                IsOne();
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
        LDA Ctx
        Push();
        LDA AsgOp
        CMP # Token.AddTo
        if (Z) { LDA # OpCode.ADDB } else { LDA # OpCode.SUBB }
        LDX Ctx
        CPX #2
        if (Z) { CLC ADC #(OpCode.ADDW - OpCode.ADDB) }   // ADDW, SUBW
        EmitByte();
        store();
    }

    // The value into the variable AsgType, AsgOff, AsgKind (Ctx: its bytes)
    store()
    {
        LDA Ctx
        Push();
        LDA # OpCode.POPLB
        LDX Ctx
        CPX #2
        if (Z) { LDA # OpCode.POPLW }
        LDX AsgKind
        CPX # Found.Global
        if (Z) { CLC ADC #(OpCode.POPGB - OpCode.POPLB) }
        LDX AsgOff
        Emit2();
        LDA AsgKind                   // a local word: the next push of it can be STLW
        CMP # Found.Local
        if (Z)
        {
            LDA Ctx
            CMP #2
            if (Z)
            {
                STA StoreOn
                LDA CodeLenL
                STA StoreEnd
            }
        }
    }

    // word [e] := v, int [e] := v: WRITEW, the low byte first
    wordAssignment()
    {
        Lexer.Next();
        LDA #'['
        Lexer.Expect();
        Expression();
        LDA #2
        Push();
        LDA #']'
        Lexer.Expect();
        LDA # Token.Assign
        Lexer.Expect();
        Expression();
        LDA #2
        Push();
        LDA # OpCode.WRITEW
        EmitByte();
    }

    // "[a] := e": the byte at a. WRITEBL for a local word and a constant, else WRITEB.
    pointerAssignment()
    {
        Lexer.Next();
        Expression();
        LDA VOff
        PHA
        LDA VKind                     // a local word: WRITEBL can write through it
        LDX VType
        CPX # Kw.Word
        if (NC) { LDA #0 }
        PHA
        LDA CodeLenL
        STA MarkL
        LDA CodeLenH
        STA MarkH
        STZ StoreOn                   // this push may be taken back
        STZ Push2On
        LDA #2
        Push();
        LDA #']'
        Lexer.Expect();
        LDA # Token.Assign
        Lexer.Expect();
        LDA #1
        STA Ctx
        Expression();
        PLA
        PLX
        CMP # Desc.Local
        if (Z)
        {
            LDA VKind
            CMP # Desc.Const
            if (Z)
            {
                LDA MarkL             // the address was not needed on the stack
                STA CodeLenL
                LDA MarkH
                STA CodeLenH
                LDA # OpCode.WRITEBL
                Emit2();
                LDA ConstL
                EmitByte();
                return;
            }
        }
        LDA #1
        Push();
        LDA # OpCode.WRITEB
        EmitByte();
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
                    LDA #1
                    STA Ctx
                    Expression();
                    LDA #1
                    Push();
                    LDA # OpCode.POPA
                    EmitByte();
                    LDA # OpCode.SYSCALL
                    LDX # SysCall.PrintChar
                    Emit2();
                }
                else
                {
                    LDA #2
                    STA Ctx
                    Expression();
                    LDA #2
                    Push();
                    LDX #0
                    SignedX();
                    if (C)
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

    // A string: PrintChar for one character, PrintNewLine for "\n", else its address and
    // PrintString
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
        if (Z)                        // one character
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
            EmitByteConst();
            LDA # OpCode.POPA
            EmitByte();
            LDA # OpCode.SYSCALL
            LDX # SysCall.PrintChar
            Emit2();
            return;
        }
        StringAddress();
        LDA # OpCode.POPZW
        LDX # ZP.STR
        Emit2();
        LDA # OpCode.SYSCALL
        LDX # SysCall.PrintString
        Emit2();
    }

    // "return" or "return e": its value into the word above the arguments, then to the end
    returnStatement()
    {
        Lexer.Next();
        LDY # Field.Type
        LDA [FRec], Y
        if (NZ)
        {
            Names.Size();
            STA Ctx
            Expression();
            LDA #2
            Push();
            LDY # Field.ArgBytes
            LDA [FRec], Y
            CLC
            ADC #6                    // the low byte of the word above the arguments
            TAX
            LDA # OpCode.POPLW
            Emit2();
        }
        LDA IsTask                    // a task ends
        if (NZ)
        {
            LDA # OpCode.STOP
            EmitByte();
            LDA #1
            STA EndedRet
            return;
        }
        LDY RetCount                  // to the epilogue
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
    // return just before it falls through; with no locals, each return is LEAVE, RET itself.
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
        LDA CodeLenH
        if (NZ) { return; }           // too big: refused in finish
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
            LDA NextLocal
            if (Z)                    // no locals: LEAVE, RET in place of BRAF
            {
                LDA # OpCode.RET
                STA [CodeBuf], Y
                DEY
                LDA # OpCode.LEAVE
                STA [CodeBuf], Y
                continue;
            }
            CLC                       // the offset: from the byte after the operand
            LDA Tmp2
            SBC Tmp
            STA [CodeBuf], Y
        }
    }
}

unit Gen
{
    // hc3's expressions (src/Hopper6502.Hopper/Compiler/HopperCompiler.Expressions.cs: Emit,
    // EmitAs, EmitInvoke, Load): the code for each expression from what hc2 wrote on its nodes
    // (Ast's Bind, Ref, Fold, Value), and the variables of the method being compiled.

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte genSlots  = 0xA0;            // 0xA0-0xBF
    const byte MethodL   = genSlots+0;      // the method being compiled (its declaration)
    const byte MethodH   = genSlots+1;
    const byte NextSlot  = genSlots+2;      // its locals' slots so far
    const byte ArgSlots  = genSlots+3;      // its arguments' slots
    const byte ObjectCount = genSlots+4;    // its object slots (let go at its end)
    const uint x         = genSlots+5;      // the expression node
    const byte xL        = genSlots+5;
    const byte xH        = genSlots+6;
    const byte expected  = genSlots+7;
    const byte t0        = genSlots+8;
    const byte t1        = genSlots+9;
    const byte t2        = genSlots+10;
    const uint q         = genSlots+11;     // a pointer
    const byte qL        = genSlots+11;
    const byte qH        = genSlots+12;
    const byte JumpToL   = genSlots+13;     // JumpIf's label
    const byte JumpToH   = genSlots+14;
    const byte when      = genSlots+15;     // JumpIf's: jump when the condition is this (0 or 1)
    const byte op        = genSlots+16;
    const byte work      = genSlots+17;

    // what a name means (Bind's)
    const byte BVariable = 1;
    const byte BGlobal   = 2;
    const byte BMember   = 3;
    const byte BBuiltin  = 4;
    const byte BList     = 5;
    const byte BMethod   = 6;
    const byte BCallI    = 7;
    const byte BEnumCast = 8;
    const byte BSetter   = 9;

    // the variables, by number (the parameters 0.., then the locals): type, part, slot, ref
    const byte maxVars = 64;
    const byte[] varType = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] varPart = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] varSlot = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] varRef  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // the method's object slots (part, value: 2 bytes each)
    const byte[] ObjectSlots = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // the program's strings, in the order first used (Str.1 on): where each is in the file
    const byte maxStrings = 128;
    const byte[] StringsL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] StringsH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] StringCount = { 0 };

    const string errNotYet  = "hc3: not supported yet on the board's compiler";
    const byte[] emptyText  = { 0 };
    const string errStrings = "hc3: too many strings";

    NotYet()
    {
        LDA #(errNotYet % 256)
        LDY #(errNotYet / 256)
        Pass.Message();
    }

    // ---- nodes ----

    // ACC = the field at Y of x
    Field()
    {
        LDA [x], Y
        STA ZP.ACCL
        INY
        LDA [x], Y
        STA ZP.ACCH
    }

    KindOf()
    {
        LDA [x]
    }

    // x = the field at Y of x
    Down()
    {
        LDA [x], Y
        PHA
        INY
        LDA [x], Y
        STA xH
        PLA
        STA xL
    }

    // A = the type of x where hc2 bound it (Infer: written on the node)
    Infer()
    {
        LDY #Ast.Type
        LDA [x], Y
    }

    // ---- code ----

    // The method ACC called with the argument list TOP0/1: each argument as its parameter's type,
    // then its VM code or CALL (EmitInvoke). The method queued to be compiled.
    EmitInvoke()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        HstIn.Record();
        HstIn.Params();
        LDA ZP.IDYL
        STA qL
        LDA ZP.IDYH
        STA qH
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDA qL
            PHA
            LDA qH
            PHA
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDA xH
            PHA
            LDA xL
            PHA
            LDY #Ast.A
            LDA [ZP.TOP0], Y
            STA xL
            INY
            LDA [ZP.TOP0], Y
            STA xH
            LDY #1
            LDA [q], Y
            if (NZ) { reference(); } else { LDA [q] EmitAs(); }
            PLA
            STA xL
            PLA
            STA xH
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            PLA
            STA qH
            PLA
            STA qL
            CLC
            LDA qL
            ADC #2
            STA qL
            if (C) { INC qH }
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        CallOf();
    }

    // The method ACC, its arguments pushed: its VM code, or CALL its label (and it queued)
    CallOf()
    {
        HstIn.Record();
        LDY #HstIn.RFlags
        LDA [ZP.IDX], Y
        AND #HstIn.FSystem
        if (NZ)
        {
            // its VM code: the opcode and its operand
            LDY #HstIn.RSysOperand
            LDA [ZP.IDX], Y
            TAX
            DEY
            LDA [ZP.IDX], Y
            CMP #OpCodes.OpCode.SYS
            if (NZ) { NotYet(); }   // EXT ones: later
            PHA
            TXA
            TAY
            PLA
            LDX #Emit.PNumber
            opPart();
            return;
        }
        // CALL its label, and queued
        LDA #OpCodes.OpCode.CALL
        STA Emit.OpByte
        STZ Emit.OpExt
        LDA #Emit.PFunction
        STA Emit.Part1
        LDA ZP.ACCL
        STA Emit.Value1L
        LDA ZP.ACCH
        STA Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
        Stmt.Enqueue();
    }

    // The expression x as the type A: emitted, widened (EmitAs)
    EmitAs()
    {
        PHA                         // the target
        Emit();                     // A its type
        PHA
        TSX
        LDA 0x0102, X               // the target
        TAX
        PLA
        widen();
        PLA
    }

    // the code that widens a value of type A to type X (Widen)
    Widen()
    {
        widen();
    }

    widen()
    {
        STA t0
        TXA
        Types.Kind();
        CMP #Types.KFloat
        if (Z)
        {
            // to a float: an int or uint first to a long, then FFROML
            LDA t0
            Types.Kind();
            CMP #Types.KFloat
            if (Z) { return; }
            CMP #Types.KLong
            if (NZ)
            {
                CMP #Types.KInt
                if (Z) { LDA #OpCodes.ExtOpCode.WIDEN } else { LDA #OpCodes.ExtOpCode.WIDENU }
                extOp();
            }
            LDA #OpCodes.ExtOpCode.FFROML
            extOp();
            return;
        }
        CMP #Types.KLong
        if (NZ) { return; }
        LDA t0
        Types.Kind();
        CMP #Types.KLong
        if (Z) { return; }
        CMP #Types.KInt
        if (Z) { LDA #OpCodes.ExtOpCode.WIDEN } else { LDA #OpCodes.ExtOpCode.WIDENU }
        extOp();
    }

    // an EXT instruction, the byte A, no operand
    extOp()
    {
        STA Emit.OpByte
        LDA #1
        STA Emit.OpExt
        STZ Emit.Part1
        STZ Emit.Part2
        Emit.Op();
    }

    // an instruction A with no operand
    Op()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        STZ Emit.Part1
        STZ Emit.Part2
        Emit.Op();
    }

    // an instruction A with the operand: Emit part X, value Y (low) (high byte 0)
    opPart()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        opParts();
    }

    // the instruction OpByte (OpExt 1 for EXT) with the operand: part X, value Y
    opParts()
    {
        STX Emit.Part1
        STY Emit.Value1L
        STZ Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }

    // an EXT instruction A with the operand: Emit part X, value Y (low) (high byte 0)
    extPart()
    {
        STA Emit.OpByte
        LDA #1
        STA Emit.OpExt
        opParts();
    }

    // The expression x's code (Emit): A its type
    Emit()
    {
        Infer();
        PHA
        LDY #Ast.Fold
        LDA [x], Y
        CMP #Types.None
        if (NZ)
        {
            PLA
            PHA
            emitConstant();
            PLA
            return;
        }
        KindOf();
        switch (A)
        {
            case Ast.XName:
            {
                Load();
                PLA
                return;
            }
            case Ast.XCall:
            {
                LDY #Ast.Bind
                LDA [x], Y
                CMP #BCallI
                if (Z) { DelegateCall(); PLA return; }
                CMP #BEnumCast
                if (Z)
                {
                    // the argument's value, then what the cast needs
                    LDA xL
                    PHA
                    LDA xH
                    PHA
                    LDY #Ast.B
                    Down();
                    operand();
                    STA t0
                    PLA
                    STA xH
                    PLA
                    STA xL
                    LDY #Ast.Type
                    LDA [x], Y
                    castCode();
                    PLA
                    return;
                }
                LDY #Ast.D
                Field();
                LDA ZP.ACCL
                STA ZP.TOP0
                LDA ZP.ACCH
                STA ZP.TOP1
                LDY #Ast.C
                Field();
                EmitInvoke();
                PLA
                return;
            }
            case Ast.XBinary:
            {
                emitBinary();
                PLA
                return;
            }
            case Ast.XIndex:
            {
                emitElement();
                PLA
                return;
            }
            case Ast.XCast:
            {
                emitCast();
                PLA
                return;
            }
            case Ast.XMember:
            {
                Load();
                PLA
                return;
            }
            case Ast.XCount:
            {
                LDY #Ast.A
                LDA #Types.None
                child();
                LDY #Ast.A
                LDA [x], Y
                STA ZP.IDXL
                INY
                LDA [x], Y
                STA ZP.IDXH
                LDY #Ast.Type
                LDA [ZP.IDX], Y
                CMP #Types.String
                if (Z) { LDA #OpCodes.OpCode.SLEN } else { LDA #OpCodes.OpCode.ACNT }
                Op();
                PLA
                return;
            }
            case Ast.XUnary:
            {
                emitUnary();
                PLA
                return;
            }
        }
        NotYet();
    }

    // the operand x.A emitted: A its type; x kept
    operand()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDY #Ast.A
        Down();
        Emit();
        TAX
        PLA
        STA xH
        PLA
        STA xL
        TXA
    }

    // type(value) (CastCode): the value, then what the cast needs
    emitCast()
    {
        operand();                  // A from
        STA t0
        LDY #Ast.Type
        LDA [x], Y                  // to
        castCode();
    }

    // what a cast from type t0 to type A needs (CastCode, EmitFloatCast)
    castCode()
    {
        CMP #Types.Float
        if (Z)
        {
            TAX
            LDA t0
            widen();                // to a float
            return;
        }
        LDX t0
        CPX #Types.Float
        if (Z)
        {
            // toward zero: FTOL, then narrowed
            PHA
            LDA #OpCodes.ExtOpCode.FTOL
            extOp();
            PLA
            CMP #Types.Int
            if (Z) { LDA #OpCodes.ExtOpCode.NARROWI extOp(); return; }
            CMP #Types.UInt
            if (Z) { LDA #OpCodes.ExtOpCode.NARROWU extOp(); return; }
            CMP #Types.Byte
            if (Z) { LDA #OpCodes.ExtOpCode.NARROWU extOp(); LDA #OpCodes.OpCode.CNVB Op(); }
            return;
        }
        // an enum: the same nothing; another, its value a uint
        PHA
        LDA t0
        Types.IsEnum();
        if (C)
        {
            PLA
            PHA
            TAX
            LDA t0
            Types.SameAs();
            if (C) { PLA return; }
            LDA #Types.UInt
            STA t0
        }
        PLA
        PHA
        Types.IsEnum();
        if (C)
        {
            PLA
            LDA t0
            CMP #Types.Int
            if (Z) { LDA #OpCodes.OpCode.CHK15 Op(); }
            return;
        }
        PLA
        CMP #Types.Bool
        if (Z) { return; }
        CMP #Types.Byte
        if (NZ) { CMP #Types.Char }
        if (Z)
        {
            LDA t0
            CMP #Types.UInt
            if (Z) { LDA #OpCodes.OpCode.CNVB Op(); return; }
            CMP #Types.Int
            if (Z) { LDA #OpCodes.OpCode.CNVB Op(); return; }
            return;
        }
        CMP #Types.UInt
        if (Z)
        {
            LDA t0
            CMP #Types.Int
            if (Z) { LDA #OpCodes.OpCode.CHK15 Op(); return; }
            CMP #Types.Long
            if (Z) { LDA #OpCodes.ExtOpCode.NARROWU extOp(); return; }
            return;
        }
        CMP #Types.Int
        if (Z)
        {
            LDA t0
            CMP #Types.UInt
            if (Z) { LDA #OpCodes.OpCode.CHK15 Op(); return; }
            CMP #Types.Long
            if (Z) { LDA #OpCodes.ExtOpCode.NARROWI extOp(); return; }
            return;
        }
        CMP #Types.Long
        if (Z)
        {
            LDA t0
            CMP #Types.Int
            if (Z) { LDA #OpCodes.ExtOpCode.WIDEN extOp(); return; }
            CMP #Types.Long
            if (Z) { return; }
            LDA #OpCodes.ExtOpCode.WIDENU
            extOp();
        }
    }

    // -x, +x, !x, ~x: the operand, then NEG (NEGL), NOT, COM (a byte's masked)
    emitUnary()
    {
        operand();                  // A its type
        STA t0
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        CMP #Tokens.SMinus
        if (Z)
        {
            LDA t0
            CMP #Types.Float
            if (Z) { LDA #OpCodes.ExtOpCode.FNEG extOp(); return; }
            CMP #Types.UInt
            if (Z) { LDA #OpCodes.ExtOpCode.WIDENU extOp(); LDA #OpCodes.ExtOpCode.NEGL extOp(); return; }
            CMP #Types.Long
            if (Z) { LDA #OpCodes.ExtOpCode.NEGL extOp(); return; }
            LDA #OpCodes.OpCode.NEG
            Op();
            return;
        }
        CMP #Tokens.SNot
        if (Z) { LDA #OpCodes.OpCode.NOT Op(); return; }
        CMP #Tokens.STilde
        if (Z)
        {
            LDA t0
            CMP #Types.Long
            if (Z) { LDA #OpCodes.ExtOpCode.COML extOp(); return; }
            LDA #OpCodes.OpCode.COM
            Op();
            LDA t0
            CMP #Types.Byte
            if (Z)
            {
                LDY #255
                LDA #OpCodes.OpCode.PUSHIB
                LDX #Emit.PNumber
                opPart();
                LDA #OpCodes.OpCode.AND
                Op();
            }
        }
    }

    // the constant on x as the type A (EmitConstant)
    emitConstant()
    {
        Types.Kind();
        CMP #Types.KString
        if (Z)
        {
            stringLabel();          // A = its number (1..)
            TAY
            LDA #OpCodes.OpCode.PUSHC
            LDX #Emit.PString
            opPart();
            return;
        }
        CMP #Types.KLong
        if (Z)
        {
            LDY #(Ast.Value+3)
            LDA [x], Y
            TAX
            DEY
            LDA [x], Y
            PushWord();
            LDY #(Ast.Value+1)
            LDA [x], Y
            TAX
            DEY
            LDA [x], Y
            PushWord();
            return;
        }
        CMP #Types.KFloat
        if (Z)
        {
            LDY #Ast.Fold
            LDA [x], Y
            CMP #Types.Float
            if (NZ) { NotYet(); }   // an integer as a float: later
            LDY #(Ast.Value+3)
            LDA [x], Y
            TAX
            DEY
            LDA [x], Y
            PushWord();
            LDY #(Ast.Value+1)
            LDA [x], Y
            TAX
            DEY
            LDA [x], Y
            PushWord();
            return;
        }
        LDY #(Ast.Value+1)
        LDA [x], Y
        TAX
        DEY
        LDA [x], Y
        PushWord();
    }

    // the word A (low), X (high): PUSHI0, PUSHI1, PUSHIM1, PUSHIB or PUSHI (PushWord)
    PushWord()
    {
        STA t0
        STX t1
        ORA t1
        if (Z) { LDA #OpCodes.OpCode.PUSHI0 Op(); return; }
        LDA t1
        if (Z)
        {
            LDA t0
            CMP #1
            if (Z) { LDA #OpCodes.OpCode.PUSHI1 Op(); return; }
            TAY
            LDA #OpCodes.OpCode.PUSHIB
            LDX #Emit.PNumber
            opPart();
            return;
        }
        CMP #0xFF
        if (Z)
        {
            LDA t0
            CMP #0xFF
            if (Z) { LDA #OpCodes.OpCode.PUSHIM1 Op(); return; }
        }
        LDA #OpCodes.OpCode.PUSHI
        STA Emit.OpByte
        STZ Emit.OpExt
        LDA #Emit.PNumber
        STA Emit.Part1
        LDA t0
        STA Emit.Value1L
        LDA t1
        STA Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }

    // the strings' texts, copied as each is first used (the trees' area is the next method's
    // soon): a length, then the characters, each
    const uint PoolSize = 2048;
    const byte[] PoolL    = { 0 };          // the next free byte
    const byte[] PoolH    = { 0 };
    const byte[] PoolEndL = { 0 };
    const byte[] PoolEndH = { 0 };

    // A = the label number of x's string (StringLabel): Str.n, n the first use's place
    stringLabel()
    {
        LDY #Ast.Value              // its text in the trees' area
        LDA [x], Y
        STA ZP.TOP2
        INY
        LDA [x], Y
        STA ZP.TOP3
        labelOf();
    }

    // A = the label number of the text at TOP2/3 (a length, then the characters)
    labelOf()
    {
        LDX #0
        loop
        {
            CPX StringCount
            if (Z) { break; }
            LDA StringsL, X
            STA qL
            LDA StringsH, X
            STA qH
            sameText();
            if (C) { INX TXA return; }
            INX
        }
        CPX #maxStrings
        if (C) { LDA #(errStrings % 256) LDY #(errStrings / 256) Pass.Message(); }
        LDA PoolL                   // a new one: its text into the pool
        STA StringsL, X
        STA qL
        LDA PoolH
        STA StringsH, X
        STA qH
        LDA [ZP.TOP2]
        TAY                         // its length
        SEC                         // room for the length and the characters?
        ADC PoolL
        STA PoolL
        LDA PoolH
        ADC #0
        STA PoolH
        CMP PoolEndH
        if (Z) { LDA PoolL CMP PoolEndL }
        if (C)
        {
            if (NZ) { LDA #(errStrings % 256) LDY #(errStrings / 256) Pass.Message(); }
        }
        loop                        // the characters, then the length (Y down to 0)
        {
            LDA [ZP.TOP2], Y
            STA [q], Y
            CPY #0
            if (Z) { break; }
            DEY
        }
        INC StringCount
        INX
        TXA
    }

    // C set if the strings at q and TOP2/3 (each a length, then the characters) are the same
    sameText()
    {
        LDA [q]
        CMP [ZP.TOP2]
        if (NZ) { CLC return; }
        TAY
        loop
        {
            CPY #0
            if (Z) { SEC return; }
            LDA [q], Y
            CMP [ZP.TOP2], Y
            if (NZ) { CLC return; }
            DEY
        }
    }

    // the variable or global x names as a ref argument (EmitReference): PUSHL a ref's slot (the
    // address it holds), PUSHLA a local's, PUSHA a global's address
    reference()
    {
        LDY #Ast.Bind
        LDA [x], Y
        CMP #BVariable
        if (Z)
        {
            LDY #Ast.Ref
            LDA [x], Y
            TAX
            LDA varRef, X
            if (NZ) { LDA #OpCodes.OpCode.PUSHL loadSlot(); return; }
        }
        Stmt.listReference();
    }

    // the variable or global x names, loaded (Load); a method as a delegate: PUSHA its label
    Load()
    {
        LDY #Ast.Bind
        LDA [x], Y
        CMP #BMethod
        if (Z)
        {
            LDY #Ast.Ref
            LDA [x], Y
            STA ZP.ACCL
            INY
            LDA [x], Y
            STA ZP.ACCH
            LDA #OpCodes.OpCode.PUSHA
            STA Emit.OpByte
            STZ Emit.OpExt
            LDA #Emit.PFunction
            STA Emit.Part1
            LDA ZP.ACCL
            STA Emit.Value1L
            LDA ZP.ACCH
            STA Emit.Value1H
            STZ Emit.Part2
            Emit.Op();
            Stmt.Enqueue();
            return;
        }
        CMP #BGlobal
        if (Z)
        {
            LDY #Ast.Ref
            LDA [x], Y
            STA ZP.ACCL
            INY
            LDA [x], Y
            STA ZP.ACCH
            LDY #Ast.Type
            LDA [x], Y
            PHA
            Types.IsObject();
            PLA
            if (C) { LDA #OpCodes.OpCode.PUSHGR globalOp(); return; }
            Types.Slots();
            CMP #2
            if (Z) { LDA #OpCodes.OpCode.PUSHGL } else { LDA #OpCodes.OpCode.PUSHG }
            globalOp();
            return;
        }
        CMP #BMember
        if (Z)
        {
            // the record, then RGET its slot
            LDY #Ast.A
            LDA #Types.None
            child();
            LDY #Ast.Ref
            LDA [x], Y
            TAY
            LDA #OpCodes.ExtOpCode.RGET
            LDX #Emit.PNumber
            extPart();
            return;
        }
        CMP #BBuiltin
        if (Z)
        {
            LDY #Ast.A
            LDA #Types.None
            child();
            LDY #Ast.Ref
            LDA [x], Y
            if (Z) { LDA #OpCodes.OpCode.SLEN } else { LDA #OpCodes.OpCode.ACNT }
            Op();
            return;
        }
        CMP #BVariable
        if (NZ) { NotYet(); }
        LDY #Ast.Ref
        LDA [x], Y
        TAX
        LDA varRef, X
        if (NZ) { LDA #OpCodes.OpCode.PUSHRL LDY #OpCodes.ExtOpCode.PUSHRLL refSlot(); return; }
        LDA varType, X
        PHX
        PHA
        Types.IsObject();
        PLA
        PLX
        if (C) { LDA #OpCodes.OpCode.PUSHLR loadSlot(); return; }
        PHX
        Types.Slots();
        PLX
        CMP #2
        if (Z) { LDA #OpCodes.OpCode.PUSHLL } else { LDA #OpCodes.OpCode.PUSHL }
        loadSlot();
    }

    // the ref variable X loaded or stored through: A the instruction for one slot, Y the EXT one
    // for two (a long's or a float's)
    refSlot()
    {
        PHA
        PHY
        PHX
        LDA varType, X
        Types.Slots();
        PLX
        CMP #2
        if (Z)
        {
            PLA
            PLY
            LDY #1
            STY Emit.OpExt
            slotOp();
            return;
        }
        PLY
        PLA
        loadSlot();
    }

    // the instruction A with the slot of variable X
    loadSlot()
    {
        STZ Emit.OpExt
        slotOp();
    }

    // the instruction A (behind EXT if Emit.OpExt) with the slot of variable X
    slotOp()
    {
        STA Emit.OpByte
        LDA varPart, X
        STA Emit.Part1
        LDA varSlot, X
        STA Emit.Value1L
        STZ Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }

    // ---- operators ----

    // EmitBinary: the binary x, its operands' types (C: left, right) and work type (D) as hc2
    // wrote them
    emitBinary()
    {
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        CMP #Tokens.SAndAnd
        if (NZ) { CMP #Tokens.SOrOr }
        if (Z)
        {
            // && ||: their bool from the jumps
            Emit.NewLabel();
            LDA Emit.LabelL
            PHA
            LDA Emit.LabelH
            PHA                     // no
            Emit.NewLabel();
            LDA Emit.LabelL
            PHA
            LDA Emit.LabelH
            PHA                     // end
            TSX
            LDA 0x0104, X
            STA JumpToL
            LDA 0x0103, X
            STA JumpToH
            LDA #0
            JumpIf();
            LDA #OpCodes.OpCode.PUSHI1
            Op();
            TSX
            LDA 0x0102, X
            STA JumpToL
            LDA 0x0101, X
            STA JumpToH
            jumpAlways();
            TSX
            LDA 0x0104, X
            STA Emit.LabelL
            LDA 0x0103, X
            STA Emit.LabelH
            Emit.Label();           // no
            LDA #OpCodes.OpCode.PUSHI0
            Op();
            PLA
            STA Emit.LabelH
            PLA
            STA Emit.LabelL
            Emit.Label();           // end
            PLA
            PLA
            return;
        }
        LDY #Ast.Type
        LDA [x], Y
        CMP #Types.String
        if (Z)
        {
            // + on strings and chars
            LDY #Ast.C
            LDA [x], Y
            CMP #Types.Char
            if (Z)
            {
                LDA #(emptyText % 256)
                STA ZP.TOP2
                LDA #(emptyText / 256)
                STA ZP.TOP3
                labelOf();
                TAY
                LDA #OpCodes.OpCode.PUSHC
                LDX #Emit.PString
                opPart();
                LDY #Ast.A
                LDA #Types.None
                child();
                LDA #OpCodes.OpCode.SCATC
                Op();
            }
            else
            {
                LDY #Ast.A
                LDA #Types.None
                child();
            }
            LDY #Ast.B
            LDA #Types.None
            child();
            LDY #(Ast.C + 1)
            LDA [x], Y
            CMP #Types.Char
            if (Z) { LDA #OpCodes.OpCode.SCATC } else { LDA #OpCodes.OpCode.SCAT }
            Op();
            return;
        }
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        STA op
        LDY #Ast.D
        LDA [x], Y
        STA work
        LDA op
        compareIndex();
        if (C)
        {
            LDY #Ast.A
            LDA work
            ORA #0x80
            child();
            LDY #Ast.B
            LDA work
            ORA #0x80
            child();
            LDY #Ast.E
            LDA [x], Y
            AND #0x7F
            STA op
            LDY #Ast.D
            LDA [x], Y
            STA work
            CMP #Types.String
            if (Z)
            {
                LDA op
                CMP #Tokens.SEqEq
                if (Z) { LDA #OpCodes.OpCode.SEQ Op(); return; }
                CMP #Tokens.SNotEq
                if (Z) { LDA #OpCodes.OpCode.SEQ Op(); LDA #OpCodes.OpCode.NOT Op(); return; }
                // ordering: SCMP's -1, 0 or 1 against 0
                LDA #OpCodes.ExtOpCode.SCMP
                extOp();
                LDA #OpCodes.OpCode.PUSHI0
                Op();
                LDA #Types.Int
                STA work
                LDA op
                compareIndex();
                compareOp();
                return;
            }
            LDA op
            compareIndex();
            compareOp();
            return;
        }
        LDA op
        CMP #Tokens.SShiftLeft
        if (NZ) { CMP #Tokens.SShiftRight }
        if (Z)
        {
            LDY #Ast.A
            LDA #Types.None
            child();
            LDY #Ast.B
            LDA #Types.None
            child();
            arithmetic();
            return;
        }
        // + or - a constant 1 to 255 in int or uint: ADDI, ADDUI, SUBI, SUBUI
        LDA op
        CMP #Tokens.SPlus
        if (NZ) { CMP #Tokens.SMinus }
        if (Z)
        {
            LDA work
            CMP #Types.Int
            if (NZ) { CMP #Types.UInt }
            if (Z)
            {
                LDY #Ast.B
                LDA [x], Y
                STA ZP.IDYL
                INY
                LDA [x], Y
                STA ZP.IDYH
                LDY #Ast.Fold
                LDA [ZP.IDY], Y
                CMP #Types.None
                if (NZ)
                {
                    LDY #(Ast.Value + 3)
                    LDA [ZP.IDY], Y
                    DEY
                    ORA [ZP.IDY], Y
                    DEY
                    ORA [ZP.IDY], Y
                    if (Z)
                    {
                        DEY
                        LDA [ZP.IDY], Y
                        if (NZ)
                        {
                            PHA
                            LDY #Ast.A
                            LDA work
                            ORA #0x80
                            child();
                            LDY #Ast.E
                            LDA [x], Y
                            AND #0x7F
                            CMP #Tokens.SPlus
                            if (Z)
                            {
                                LDY #Ast.D
                                LDA [x], Y
                                CMP #Types.Int
                                if (Z) { LDA #OpCodes.OpCode.ADDI } else { LDA #OpCodes.OpCode.ADDUI }
                            }
                            else
                            {
                                LDY #Ast.D
                                LDA [x], Y
                                CMP #Types.Int
                                if (Z) { LDA #OpCodes.OpCode.SUBI } else { LDA #OpCodes.OpCode.SUBUI }
                            }
                            PLY
                            LDX #Emit.PNumber
                            opPart();
                            return;
                        }
                    }
                }
            }
        }
        LDY #Ast.A
        LDA work
        ORA #0x80
        child();
        LDY #Ast.B
        LDA work
        ORA #0x80
        child();
        arithmetic();
    }

    // the field Y of x emitted (A: the type expected, Types.None for none; bit 7: EmitAs it);
    // x kept
    child()
    {
        PHA
        LDA xL
        PHA
        LDA xH
        PHA
        Down();
        TSX
        LDA 0x0103, X
        CMP #Types.None
        if (Z) { Emit(); }
        else
        {
            AND #0x7F
            EmitAs();
        }
        PLA
        STA xH
        PLA
        STA xL
        PLA
    }

    // the arithmetic op of the binary x (ArithmeticOp: its operator, its work type)
    arithmetic()
    {
        LDY #Ast.D
        LDA [x], Y
        TAX
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        Arithmetic();
    }

    // the arithmetic op A (a symbol) in the type X (ArithmeticOp)
    Arithmetic()
    {
        STX work
        PHA
        TXA
        Types.Kind();
        CMP #Types.KLong
        if (Z)
        {
            PLA
            LDX #4
            loop
            {
                CMP longBitOps, X
                if (Z) { LDA longBitExt, X extOp(); return; }
                DEX
                if (MI) { break; }
            }
            PHA
        }
        PLA
        CMP #Tokens.SAnd
        if (Z) { LDA #OpCodes.OpCode.AND Op(); return; }
        CMP #Tokens.SOr
        if (Z) { LDA #OpCodes.OpCode.OR Op(); return; }
        CMP #Tokens.SXor
        if (Z) { LDA #OpCodes.OpCode.XOR Op(); return; }
        CMP #Tokens.SShiftLeft
        if (Z) { LDA #OpCodes.OpCode.SHL Op(); return; }
        CMP #Tokens.SShiftRight
        if (Z) { LDA #OpCodes.OpCode.SHR Op(); return; }
        SEC
        SBC #Tokens.SPlus           // 0 + 1 - 2 * 3 / 4 %
        STA t0
        LDA work
        Types.Kind();
        CMP #Types.KInt
        if (Z) { LDX t0 LDA intOps, X Op(); return; }
        CMP #Types.KUInt
        if (Z) { LDX t0 LDA uintOps, X Op(); return; }
        CMP #Types.KLong
        if (Z) { LDX t0 LDA longOps, X extOp(); return; }
        LDX t0
        LDA floatOps, X
        extOp();
    }

    const byte[] longBitOps = { Tokens.SAnd, Tokens.SOr, Tokens.SXor, Tokens.SShiftLeft, Tokens.SShiftRight };
    const byte[] longBitExt = { OpCodes.ExtOpCode.ANDL, OpCodes.ExtOpCode.ORL, OpCodes.ExtOpCode.XORL, OpCodes.ExtOpCode.SHLL, OpCodes.ExtOpCode.SHRL };
    const byte[] intOps   = { OpCodes.OpCode.ADD, OpCodes.OpCode.SUB, OpCodes.OpCode.MUL, OpCodes.OpCode.DIV, OpCodes.OpCode.MOD };
    const byte[] uintOps  = { OpCodes.OpCode.ADDU, OpCodes.OpCode.SUBU, OpCodes.OpCode.MULU, OpCodes.OpCode.DIVU, OpCodes.OpCode.MODU };
    const byte[] longOps  = { OpCodes.ExtOpCode.ADDL, OpCodes.ExtOpCode.SUBL, OpCodes.ExtOpCode.MULL, OpCodes.ExtOpCode.DIVL, OpCodes.ExtOpCode.MODL };
    const byte[] floatOps = { OpCodes.ExtOpCode.FADD, OpCodes.ExtOpCode.FSUB, OpCodes.ExtOpCode.FMUL, OpCodes.ExtOpCode.FDIV, OpCodes.ExtOpCode.FADD };

    // C set and A its place (== 0, != 1, < 2, <= 3, > 4, >= 5) if the operator A compares
    compareIndex()
    {
        LDX #0
        loop
        {
            CMP comparisons, X
            if (Z) { TXA SEC return; }
            INX
            CPX #6
            if (Z) { CLC return; }
        }
    }

    const byte[] comparisons = { Tokens.SEqEq, Tokens.SNotEq, Tokens.SLess, Tokens.SLessEq, Tokens.SGreater, Tokens.SGreaterEq };
    const byte[] inverses    = { 1, 0, 5, 4, 3, 2 };

    // the comparison A (its place) that leaves a bool, in the type work (CompareOp)
    compareOp()
    {
        PHA
        LDA work
        Types.Kind();
        PLX
        CMP #Types.KFloat
        if (Z) { LDA floatCompares, X extOp(); return; }
        CMP #Types.KLong
        if (Z) { LDA longCompares, X extOp(); return; }
        PHX
        LDA work
        Types.IsUnsignedWord();
        PLX
        if (C) { LDA unsignedCompares, X } else { LDA signedCompares, X }
        Op();
    }

    const byte[] signedCompares   = { OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LT, OpCodes.OpCode.LE, OpCodes.OpCode.GT, OpCodes.OpCode.GE };
    const byte[] unsignedCompares = { OpCodes.OpCode.EQ, OpCodes.OpCode.NE, OpCodes.OpCode.LTU, OpCodes.OpCode.LEU, OpCodes.OpCode.GTU, OpCodes.OpCode.GEU };
    const byte[] longCompares     = { OpCodes.ExtOpCode.EQL, OpCodes.ExtOpCode.NEL, OpCodes.ExtOpCode.LTL, OpCodes.ExtOpCode.LEL, OpCodes.ExtOpCode.GTL, OpCodes.ExtOpCode.GEL };
    const byte[] floatCompares    = { OpCodes.ExtOpCode.FEQ, OpCodes.ExtOpCode.FNE, OpCodes.ExtOpCode.FLT, OpCodes.ExtOpCode.FLE, OpCodes.ExtOpCode.FGT, OpCodes.ExtOpCode.FGE };
    const byte[] signedJumps      = { OpCodes.OpCode.JEQ, OpCodes.OpCode.JNE, OpCodes.OpCode.JLT, OpCodes.OpCode.JLE, OpCodes.OpCode.JGT, OpCodes.OpCode.JGE };
    const byte[] unsignedJumps    = { OpCodes.OpCode.JEQ, OpCodes.OpCode.JNE, OpCodes.OpCode.JLTU, OpCodes.OpCode.JLEU, OpCodes.OpCode.JGTU, OpCodes.OpCode.JGEU };
    const byte[] signedLocals     = { OpCodes.OpCode.JEQLI, OpCodes.OpCode.JNELI, OpCodes.OpCode.JLTLI, OpCodes.OpCode.JLELI, OpCodes.OpCode.JGTLI, OpCodes.OpCode.JGELI };
    const byte[] unsignedLocals   = { OpCodes.OpCode.JEQLI, OpCodes.OpCode.JNELI, OpCodes.OpCode.JLTULI, OpCodes.OpCode.JLEULI, OpCodes.OpCode.JGTULI, OpCodes.OpCode.JGEULI };

    // ---- jumps ----

    // a jump to JumpTo always
    jumpAlways()
    {
        LDA #Emit.JAlways
        STA Emit.JumpKind
        LDA JumpToL
        STA Emit.LabelL
        LDA JumpToH
        STA Emit.LabelH
        Emit.Jump();
    }

    // Jumps to JumpTo when the condition x is A (0 or 1) (JumpIf)
    JumpIf()
    {
        STA when
        LDY #Ast.Fold
        LDA [x], Y
        CMP #Types.None
        if (NZ)
        {
            LDY #Ast.Value
            LDA [x], Y
            if (NZ) { LDA #1 }
            CMP when
            if (Z) { jumpAlways(); }
            return;
        }
        KindOf();
        CMP #Ast.XUnary
        if (Z)
        {
            LDY #Ast.E
            LDA [x], Y
            AND #0x7F
            CMP #Tokens.SNot
            if (Z)
            {
                // !b: b's jump the other way
                LDA when
                EOR #1
                STA when
                LDY #Ast.A
                jumpSide();
                return;
            }
            LDA #Ast.XUnary
        }
        CMP #Ast.XBinary
        if (Z)
        {
            LDY #Ast.E
            LDA [x], Y
            AND #0x7F
            CMP #Tokens.SAndAnd
            if (Z) { LDA #1 andOr(); return; }
            CMP #Tokens.SOrOr
            if (Z) { LDA #0 andOr(); return; }
            compareIndex();
            if (C)
            {
                STA op
                LDY #Ast.D
                LDA [x], Y
                STA work
                Types.Slots();
                CMP #1
                if (Z)
                {
                    LDA work
                    Types.IsObject();
                    if (NC)
                    {
                        compareJump();
                        return;
                    }
                }
            }
        }
        LDA when
        PHA
        LDA JumpToL
        PHA
        LDA JumpToH
        PHA
        LDA #Types.Bool
        EmitAs();
        PLA
        STA JumpToH
        PLA
        STA JumpToL
        PLA
        if (NZ) { LDA #Emit.JIfNotZero } else { LDA #Emit.JIfZero }
        jumpKind();
    }

    // a jump of kind A to JumpTo
    jumpKind()
    {
        STA Emit.JumpKind
        LDA JumpToL
        STA Emit.LabelL
        LDA JumpToH
        STA Emit.LabelH
        Emit.Jump();
    }

    // && (A 1) or || (A 0) in a condition: when A differs from when, either side decides
    andOr()
    {
        CMP when
        if (NZ)
        {
            LDA when
            PHA
            LDY #Ast.A
            jumpSide();
            PLA
            STA when
            LDY #Ast.B
            jumpSide();
            return;
        }
        // both sides decide: the left's opposite skips the right
        LDA JumpToL
        PHA
        LDA JumpToH
        PHA
        LDA when
        PHA
        Emit.NewLabel();
        LDA Emit.LabelL
        STA JumpToL
        PHA
        LDA Emit.LabelH
        STA JumpToH
        PHA                         // skip
        TSX
        LDA 0x0103, X
        EOR #1
        STA when
        LDY #Ast.A
        jumpSide();
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0                 // skip
        PLA
        STA when
        PLA
        STA JumpToH
        PLA
        STA JumpToL
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDY #Ast.B
        jumpSide();
        PLA
        STA Emit.LabelH
        PLA
        STA Emit.LabelL
        Emit.Label();
    }

    // JumpIf on the field Y of x (to JumpTo, when as it is); x, JumpTo kept
    jumpSide()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDA JumpToL
        PHA
        LDA JumpToH
        PHA
        Down();
        LDA when
        JumpIf();
        PLA
        STA JumpToH
        PLA
        STA JumpToL
        PLA
        STA xH
        PLA
        STA xL
    }

    // a comparison x (its place op, its one-word work type) as a jump: a local against a
    // constant (JxxLI), against 0 (JZ, JNZ), or its operands and a compare-and-jump
    compareJump()
    {
        LDA when
        if (Z)
        {
            LDX op
            LDA inverses, X
            STA op
        }
        // the right a constant?
        LDY #Ast.B
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        LDY #Ast.Fold
        LDA [ZP.IDY], Y
        CMP #Types.None
        if (NZ)
        {
            plainLocal();           // X the variable
            if (C)
            {
                // JxxLI slot constant label
                PHX
                LDA work
                Types.IsUnsignedWord();
                PLX
                LDY op
                if (C) { LDA unsignedLocals, Y } else { LDA signedLocals, Y }
                STA Emit.Compare
                LDA varPart, X
                STA Emit.Part1
                LDA varSlot, X
                STA Emit.Value1L
                STZ Emit.Value1H
                LDY #Ast.Value
                LDA [ZP.IDY], Y
                STA Emit.Value2L
                INY
                LDA [ZP.IDY], Y
                STA Emit.Value2H
                // a negative constant in a signed compare: written with its sign
                STZ Emit.Part2
                LDA work
                Types.IsUnsignedWord();
                if (NC)
                {
                    LDY #(Ast.Value + 3)
                    LDA [ZP.IDY], Y
                    if (MI) { LDA #1 STA Emit.Part2 }
                }
                LDA #Emit.JCompareLocal
                jumpKind();
                return;
            }
            // == 0 and != 0: JZ, JNZ
            LDY #Ast.Value
            LDA [ZP.IDY], Y
            INY
            ORA [ZP.IDY], Y
            INY
            ORA [ZP.IDY], Y
            INY
            ORA [ZP.IDY], Y
            if (Z)
            {
                LDA op
                CMP #2
                if (NC)
                {
                    // op (== 0, != 1) as it is now: JIfZero for ==
                    PHA
                    LDA JumpToL
                    PHA
                    LDA JumpToH
                    PHA
                    LDY #Ast.A
                    LDA work
                    ORA #0x80
                    child();
                    PLA
                    STA JumpToH
                    PLA
                    STA JumpToL
                    PLA
                    if (Z) { LDA #Emit.JIfZero } else { LDA #Emit.JIfNotZero }
                    jumpKind();
                    return;
                }
            }
        }
        LDA op
        PHA
        LDA work
        PHA
        LDA JumpToL
        PHA
        LDA JumpToH
        PHA
        LDY #Ast.A
        LDA work
        ORA #0x80
        child();
        TSX
        LDA 0x0103, X
        LDY #Ast.B
        ORA #0x80
        child();
        PLA
        STA JumpToH
        PLA
        STA JumpToL
        PLA
        STA work
        PLA
        STA op
        LDA work
        Types.IsUnsignedWord();
        LDX op
        if (C) { LDA unsignedJumps, X } else { LDA signedJumps, X }
        STA Emit.Compare
        LDA #Emit.JCompare
        jumpKind();
    }

    // C set if the left of x is a local or an argument (not ref) holding one word, X its number
    // (PlainLocal)
    plainLocal()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDXL
        INY
        LDA [x], Y
        STA ZP.IDXH
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #BVariable
        if (NZ) { CLC return; }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        TAX
        LDA varRef, X
        if (NZ) { CLC return; }
        LDA varType, X
        PHX
        PHA
        Types.IsObject();
        PLA
        PLX
        if (C) { CLC return; }
        PHX
        Types.Slots();
        PLX
        CMP #1
        if (NZ) { CLC return; }
        SEC
    }

    // ---- stores ----

    // the value on the stack into variable X (Store)
    Store()
    {
        LDA varRef, X
        if (NZ) { LDA #OpCodes.OpCode.STRL LDY #OpCodes.ExtOpCode.STRLL refSlot(); return; }
        LDA varType, X
        PHX
        PHA
        Types.IsObject();
        PLA
        PLX
        if (C) { LDA #OpCodes.OpCode.STLR loadSlot(); return; }
        PHX
        Types.Slots();
        PLX
        CMP #2
        if (Z) { LDA #OpCodes.OpCode.STLL } else { LDA #OpCodes.OpCode.STL }
        loadSlot();
    }

    // the call x through a delegate value (EmitDelegateCall): each argument as the delegate's
    // parameter's type, the callee, CALLI
    DelegateCall()
    {
        LDY #Ast.Ref
        LDA [x], Y
        STA ZP.ACCL
        INY
        LDA [x], Y
        STA ZP.ACCH
        HstIn.Record();
        HstIn.Params();             // IDY: type, ref each
        LDA ZP.IDYL
        STA qL
        LDA ZP.IDYH
        STA qH
        LDY #Ast.B
        LDA [x], Y
        STA ZP.TOP0
        INY
        LDA [x], Y
        STA ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDA qL
            PHA
            LDA qH
            PHA
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDA xL
            PHA
            LDA xH
            PHA
            LDY #Ast.A
            LDA [ZP.TOP0], Y
            STA xL
            INY
            LDA [ZP.TOP0], Y
            STA xH
            LDA [q]
            EmitAs();
            PLA
            STA xH
            PLA
            STA xL
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            PLA
            STA qH
            PLA
            STA qL
            CLC
            LDA qL
            ADC #2
            STA qL
            if (C) { INC qH }
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        LDY #Ast.A
        LDA #Types.None
        child();
        LDA #OpCodes.ExtOpCode.CALLI
        extOp();
    }

    // ---- globals, defaults, elements ----

    // the instruction A with the global ACC
    globalOp()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        LDA #Emit.PGlobal
        STA Emit.Part1
        LDA ZP.ACCL
        STA Emit.Value1L
        LDA ZP.ACCH
        STA Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }

    // the value on the stack into the global ACC of type A (StoreGlobal)
    StoreGlobal()
    {
        PHA
        Types.IsObject();
        PLA
        if (C) { LDA #OpCodes.OpCode.STGR globalOp(); return; }
        Types.Slots();
        CMP #2
        if (Z) { LDA #OpCodes.OpCode.STGL } else { LDA #OpCodes.OpCode.STG }
        globalOp();
    }

    // An object variable's starting value of type A pushed ("", an array, a list): C set; C clear
    // for a value type (EmitDefaultObject)
    DefaultObject()
    {
        PHA
        Types.Kind();
        CMP #Types.KString
        if (NZ) { CMP #Types.KDirectory }
        if (Z)
        {
            PLA
            LDA #(emptyText % 256)
            STA ZP.TOP2
            LDA #(emptyText / 256)
            STA ZP.TOP3
            labelOf();
            TAY
            LDA #OpCodes.OpCode.PUSHC
            LDX #Emit.PString
            opPart();
            SEC
            return;
        }
        CMP #Types.KArray
        if (Z)
        {
            PLA
            PHA
            Types.Extra();          // X, Y its size
            TXA
            PHA
            TYA
            TAX
            PLA
            PushWord();
            PLA
            Types.ElementOf();
            TAY
            LDA #OpCodes.OpCode.ANEW
            LDX #Emit.PNumber
            opPart();
            SEC
            return;
        }
        CMP #Types.KList
        if (Z)
        {
            PLA
            Types.ListKind();
            STA Emit.Value1L
            LDA #OpCodes.ExtOpCode.LNEW
            STA Emit.OpByte
            LDA #1
            STA Emit.OpExt
            LDA #Emit.PNumber
            STA Emit.Part1
            STZ Emit.Value1H
            STZ Emit.Part2
            Emit.Op();
            SEC
            return;
        }
        CMP #Types.KRecord
        if (Z)
        {
            // straight from its descriptor, or its constructor when a member is an object
            PLA
            Types.Extra();
            STX ZP.ACCL
            STY ZP.ACCH
            HstIn.RecordOf();       // IDY its entry
            hasObjects();
            if (C)
            {
                LDA #OpCodes.OpCode.CALL
                STA Emit.OpByte
                STZ Emit.OpExt
                LDA #Emit.PConstructor
                STA Emit.Part1
                LDA ZP.ACCL
                STA Emit.Value1L
                LDA ZP.ACCH
                STA Emit.Value1H
                STZ Emit.Part2
                Emit.Op();
                Stmt.EnqueueConstructor();
                SEC
                return;
            }
            LDA #OpCodes.ExtOpCode.RNEW
            STA Emit.OpByte
            LDA #1
            STA Emit.OpExt
            LDA #Emit.PDescriptor
            STA Emit.Part1
            LDA ZP.ACCL
            STA Emit.Value1L
            LDA ZP.ACCH
            STA Emit.Value1H
            STZ Emit.Part2
            Emit.Op();
            SEC
            return;
        }
        PLA
        CLC
    }

    // C set if the record at IDY (HstIn's entry) has an object member
    hasObjects()
    {
        LDY #3
        LDA [ZP.IDY], Y
        STA t1
        LDY #4
        loop
        {
            LDA t1
            if (Z) { CLC return; }
            LDA [ZP.IDY], Y
            PHY
            Types.IsObject();
            PLY
            if (C) { return; }
            INY
            INY
            DEC t1
        }
    }

    // C set if the node IDX is a plain local (PlainLocal), X its number; A its type
    plainNode()
    {
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #BVariable
        if (NZ) { CLC return; }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        TAX
        LDA varRef, X
        if (NZ) { CLC return; }
        LDA varType, X
        PHX
        PHA
        Types.IsObject();
        PLA
        PLX
        if (C) { CLC return; }
        PHX
        PHA
        Types.Slots();
        STA t0
        PLA
        PLX
        PHA
        LDA t0
        CMP #1
        if (NZ) { PLA CLC return; }
        PLA
        SEC
    }

    // C set if the index node IDX is a plain local of byte, uint or int (IndexLocal), X its number
    IndexLocal()
    {
        plainNode();
        if (NC) { return; }
        PHX
        Types.Kind();
        PLX
        CMP #Types.KByte
        if (Z) { SEC return; }
        CMP #Types.KUInt
        if (Z) { SEC return; }
        CMP #Types.KInt
        if (Z) { SEC return; }
        CLC
    }

    // C set if the node IDX is an array variable (IsArrayVariable): a global, or a variable not a ref
    arrayVariable()
    {
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #BGlobal
        if (Z) { SEC return; }
        CMP #BVariable
        if (NZ) { CLC return; }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        TAX
        LDA varRef, X
        if (NZ) { CLC return; }
        SEC
    }

    // An array's element op: A the op for a variable (AGETL...), with the array node at IDX as its
    // first part, and the index's variable X as its second if the op takes one (Y 1)
    ArrayOp()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        STZ Emit.Part2
        CPY #0
        if (NZ)
        {
            LDA varPart, X
            STA Emit.Part2
            LDA varSlot, X
            STA Emit.Value2L
            STZ Emit.Value2H
        }
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #BGlobal
        if (Z)
        {
            // the global form of the op
            LDA Emit.OpByte
            LDX #0
            loop
            {
                CMP localArrayOps, X
                if (Z) { break; }
                INX
            }
            LDA globalArrayOps, X
            STA Emit.OpByte
            LDA #Emit.PGlobal
            STA Emit.Part1
            LDY #Ast.Ref
            LDA [ZP.IDX], Y
            STA Emit.Value1L
            INY
            LDA [ZP.IDX], Y
            STA Emit.Value1H
            Emit.Op();
            return;
        }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        TAX
        LDA varPart, X
        STA Emit.Part1
        LDA varSlot, X
        STA Emit.Value1L
        STZ Emit.Value1H
        Emit.Op();
    }

    const byte[] localArrayOps  = { OpCodes.OpCode.AGETL, OpCodes.OpCode.ASETL, OpCodes.OpCode.AGETLL, OpCodes.OpCode.ASETLL };
    const byte[] globalArrayOps = { OpCodes.OpCode.AGETG, OpCodes.OpCode.ASETG, OpCodes.OpCode.AGETGL, OpCodes.OpCode.ASETGL };

    // x[i]: a string's char, or an array variable's element
    emitElement()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDXL
        INY
        LDA [x], Y
        STA ZP.IDXH
        LDY #Ast.Type
        LDA [ZP.IDX], Y
        Types.Kind();
        CMP #Types.KString
        if (Z)
        {
            LDY #Ast.A
            LDA #Types.None
            child();
            LDY #Ast.B
            LDA #Types.None
            child();
            LDA #OpCodes.OpCode.SGET
            Op();
            return;
        }
        CMP #Types.KList
        if (Z)
        {
            LDY #Ast.Type
            LDA [ZP.IDX], Y
            PHA
            LDY #Ast.A
            LDA #Types.None
            child();
            LDY #Ast.B
            LDA #Types.None
            child();
            PLA
            Types.ListKind();
            TAY
            LDA #OpCodes.ExtOpCode.LGET
            LDX #Emit.PNumber
            extPart();
            return;
        }
        CMP #Types.KArray
        if (NZ) { NotYet(); }
        arrayVariable();
        if (NC) { NotYet(); }       // an array that is not a variable: later
        LDY #Ast.B
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA ZP.IDYL
        STA ZP.IDXL
        LDA ZP.IDYH
        STA ZP.IDXH
        IndexLocal();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (C)
        {
            LDA #OpCodes.OpCode.AGETLL
            LDY #1
            ArrayOp();
            return;
        }
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDY #Ast.B
        LDA #Types.None
        child();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        LDA #OpCodes.OpCode.AGETL
        LDY #0
        ArrayOp();
    }
}

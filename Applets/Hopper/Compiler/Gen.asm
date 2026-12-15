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

    // what a name means (Bind's)
    const byte BVariable = 1;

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

    // A = the type of x (Infer, from what hc2 worked out)
    Infer()
    {
        LDY #Ast.Fold
        LDA [x], Y
        CMP #Types.None
        if (NZ) { return; }
        KindOf();
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.Bind
            LDA [x], Y
            CMP #BVariable
            if (NZ) { NotYet(); }
            LDY #Ast.Ref
            LDA [x], Y
            TAX
            LDA varType, X
            return;
        }
        CMP #Ast.XCall
        if (Z)
        {
            LDY #Ast.C
            Field();
            HstIn.Record();
            LDY #HstIn.RType
            LDA [ZP.IDX], Y
            return;
        }
        NotYet();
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
            LDY #1
            LDA [q], Y
            if (NZ) { NotYet(); }   // ref arguments: later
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
            LDA [q]
            EmitAs();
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
        LDA expected
        PHA
        TSX
        LDA 0x0102, X               // the target
        STA expected
        Emit();                     // A its type
        PHA
        TSX
        LDA 0x0103, X               // the target (under the type and the old expected)
        TAX
        PLA
        widen();
        PLA
        STA expected
        PLA
    }

    // the code that widens a value of type A to type X (Widen)
    widen()
    {
        STA t0
        TXA
        Types.Kind();
        CMP #Types.KFloat
        if (Z)
        {
            LDA t0
            Types.Kind();
            CMP #Types.KFloat
            if (Z) { return; }
            NotYet();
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
        STX Emit.Part1
        STY Emit.Value1L
        STZ Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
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
        }
        NotYet();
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
        if (Z) { NotYet(); }
        CMP #Types.KFloat
        if (Z) { NotYet(); }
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

    // A = the label number of x's string (StringLabel): Str.n, n the first use's place
    stringLabel()
    {
        // its text: where it is in the file (the trees' area is the next method's soon)
        LDY #(Ast.Value+1)
        LDA [x], Y
        TAX
        DEY
        LDA [x], Y
        PHX
        PLY
        HstIn.InFile();
        STA ZP.TOP2
        STY ZP.TOP3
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
        LDA ZP.TOP2
        STA StringsL, X
        LDA ZP.TOP3
        STA StringsH, X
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

    // the variable x names, loaded (Load)
    Load()
    {
        LDY #Ast.Bind
        LDA [x], Y
        CMP #BVariable
        if (NZ) { NotYet(); }
        LDY #Ast.Ref
        LDA [x], Y
        TAX
        LDA varRef, X
        if (NZ) { LDA #OpCodes.OpCode.PUSHRL loadSlot(); return; }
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

    // the instruction A with the slot of variable X
    loadSlot()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        LDA varPart, X
        STA Emit.Part1
        LDA varSlot, X
        STA Emit.Value1L
        STZ Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }
}

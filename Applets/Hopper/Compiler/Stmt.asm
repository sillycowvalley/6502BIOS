unit Stmt
{
    // hc3's methods and statements (src/Hopper6502.Hopper/Compiler/HopperCompiler.cs Run, and
    // HopperCompiler.Statements.cs): the entry compiled, then each method a call reaches in the
    // order the calls are made (the queue), each from the trees hc2 wrote. The functions are kept
    // for Output: each one's kind and declaration, its items, its locals and its object slots.

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    // the queue of methods to compile (declarations, 2 bytes each)
    const byte maxQueue = 128;
    const byte[] queue = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] queueEnds = { 0, 0 };      // the head, the tail (each a count)

    // the functions compiled: 12 bytes each among the items (kind: 0 the entry, 1 a method, 2 a
    // constructor; its declaration (2); its first item (2); its end (2); its locals; its object
    // slots' count; their list (2, among the items))
    const byte FunctionSize = 12;
    const byte FKind    = 0;
    const byte FDecl    = 1;
    const byte FFirst   = 3;
    const byte FEnd     = 5;
    const byte FLocals  = 7;
    const byte FObjects = 8;
    const byte FList    = 9;
    const byte maxFunctions = 96;
    const byte[] functionsL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] functionsH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] FunctionCount = { 0 };
    const uint fn = 0xDA;                   // the function being compiled (its record)
    const byte fnL = 0xDA;
    const byte fnH = 0xDB;

    const string errQueue     = "hc3: too many methods";
    const string errFunctions = "hc3: too many functions";

    // Compiles the program: its entry, then each method reached (HopperCompiler.Run)
    Program()
    {
        HstIn.Entry();
        HstIn.Mark();
        LDA #0
        Method();                   // the entry
        loop
        {
            LDA queueEnds
            CMP queueEnds+1
            if (Z) { break; }
            ASL A
            TAX
            LDA queue, X
            STA ZP.ACCL
            LDA queue+1, X
            STA ZP.ACCH
            INC queueEnds
            LDA #1
            Method();
        }
    }

    // the method ACC onto the queue, once (EmitInvoke)
    Enqueue()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        HstIn.Mark();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        if (C) { return; }
        LDA queueEnds+1
        CMP #maxQueue
        if (C) { LDA #(errQueue % 256) LDY #(errQueue / 256) Pass.Message(); }
        ASL A
        TAX
        LDA ZP.ACCL
        STA queue, X
        LDA ZP.ACCH
        STA queue+1, X
        INC queueEnds+1
    }

    // Compiles the method ACC (A 0: the entry, 1 a method) (CompileMethod)
    Method()
    {
        PHA
        LDA ZP.ACCL
        STA Gen.MethodL
        LDA ZP.ACCH
        STA Gen.MethodH
        // a function record
        LDX FunctionCount
        CPX #maxFunctions
        if (C) { LDA #(errFunctions % 256) LDY #(errFunctions / 256) Pass.Message(); }
        LDA #FunctionSize
        Emit.Reserve();
        LDX FunctionCount
        LDA ZP.IDXL
        STA functionsL, X
        STA fnL
        LDA ZP.IDXH
        STA functionsH, X
        STA fnH
        INC FunctionCount
        PLA
        STA [fn]                    // its kind
        LDY #FDecl
        LDA Gen.MethodL
        STA [fn], Y
        INY
        LDA Gen.MethodH
        STA [fn], Y
        Emit.Start();
        LDY #FFirst
        LDA Emit.firstL
        STA [fn], Y
        INY
        LDA Emit.firstH
        STA [fn], Y
        STZ Gen.NextSlot
        STZ Gen.ObjectCount
        STZ loopDepth
        arguments();
        // its trees (the entry's have the globals' starting values too)
        LDA Gen.MethodL
        STA ZP.ACCL
        LDA Gen.MethodH
        STA ZP.ACCH
        HstIn.Trees();              // ACC its block
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDY #FKind
        LDA [fn], Y
        if (Z) { initialisers(); }
        LDA #OpCodes.OpCode.ENTER
        LDX #Emit.PSlot
        LDY #0
        Gen.opPart();
        // the body
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Block();
        // falling off the end: a method returns
        LDA Gen.MethodL
        STA ZP.ACCL
        LDA Gen.MethodH
        STA ZP.ACCH
        HstIn.Record();
        LDY #HstIn.RType
        LDA [ZP.IDX], Y
        CMP #Types.Void
        if (NZ) { finish(); return; }   // (hc2 found it cannot reach its end)
        Emit.EndsFlow();
        if (NC)
        {
            Emit.ReleaseAll();
            LDA #OpCodes.OpCode.RET
            LDX #Emit.PSlot
            LDY Gen.ArgSlots
            Gen.opPart();
        }
        finish();
    }

    // the globals' starting values, in the order the IDE declares them (EmitGlobalInitialisers)
    initialisers()
    {
        LDX #0
        loop
        {
            CPX HstIn.GlobalCount
            if (Z) { break; }
            PHX
            HstIn.Global();         // ACC its declaration, TOP0/1 its starting value
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            HstIn.Record();
            LDY #HstIn.RType
            LDA [ZP.IDX], Y
            PHA
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (NZ)
            {
                LDA ZP.TOP0
                STA Gen.xL
                LDA ZP.TOP1
                STA Gen.xH
                PLA
                PHA
                Gen.EmitAs();
                SEC
            }
            else
            {
                PLA
                PHA
                Gen.DefaultObject();
            }
            PLA
            TAX
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            if (C)
            {
                TXA
                Gen.StoreGlobal();
            }
            PLX
            INX
        }
    }

    // the arguments: the last one nearest the locals, slots @0 up; object ones let go at the end
    arguments()
    {
        LDA Gen.MethodL
        STA ZP.ACCL
        LDA Gen.MethodH
        STA ZP.ACCH
        HstIn.Record();
        LDY #HstIn.RCount
        LDA [ZP.IDX], Y
        STA Gen.t2                  // the count
        HstIn.Params();             // IDY: type, ref each
        STZ Gen.ArgSlots            // the offset so far
        loop
        {
            LDA Gen.t2
            if (Z) { break; }
            DEC Gen.t2
            LDA Gen.t2
            ASL A
            TAY
            LDA [ZP.IDY], Y         // its type
            LDX Gen.t2
            STA Gen.varType, X
            INY
            LDA [ZP.IDY], Y         // ref
            STA Gen.varRef, X
            LDA #Emit.PSlot
            STA Gen.varPart, X
            LDA Gen.ArgSlots
            STA Gen.varSlot, X
            // an object argument (not ref) is let go at the end
            LDA Gen.varRef, X
            if (Z)
            {
                LDA Gen.varType, X
                Types.IsObject();
                if (C)
                {
                    LDA #Emit.PSlot
                    LDY Gen.ArgSlots
                    addObjectSlot();
                }
            }
            LDX Gen.t2
            LDA Gen.varType, X
            Types.Slots();
            CLC
            ADC Gen.ArgSlots
            STA Gen.ArgSlots
        }
    }

    // the object slot (A its Emit part, Y its value) onto the function's list
    addObjectSlot()
    {
        PHA
        LDA Gen.ObjectCount
        ASL A
        TAX
        PLA
        STA Gen.ObjectSlots, X
        TYA
        STA Gen.ObjectSlots+1, X
        INC Gen.ObjectCount
    }

    // the function's end: its locals and object slots kept, its jumps chosen (Finish, Relax)
    finish()
    {
        LDY #FLocals
        LDA Gen.NextSlot
        STA [fn], Y
        STA Emit.LocalsN
        INY
        LDA Gen.ObjectCount
        STA [fn], Y
        STA Emit.ReleaseN
        LDY #FEnd
        LDA Emit.freeL
        STA [fn], Y
        INY
        LDA Emit.freeH
        STA [fn], Y
        Emit.Relax();
        // the object slots' list, after the function's items
        LDA Gen.ObjectCount
        ASL A
        Emit.Reserve();
        LDY #FList
        LDA ZP.IDXL
        STA [fn], Y
        INY
        LDA ZP.IDXH
        STA [fn], Y
        LDA Gen.ObjectCount
        ASL A
        TAY
        loop
        {
            CPY #0
            if (Z) { break; }
            DEY
            LDA Gen.ObjectSlots, Y
            STA [ZP.IDX], Y
        }
    }

    // ---- statements ----

    // the block ACC: its statements (Block)
    Block()
    {
        LDA ZP.ACCL
        STA Gen.xL
        LDA ZP.ACCH
        STA Gen.xH
        LDY #Ast.A
        Gen.Field();                // the first statement
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            Statement();
            PLA
            STA Gen.xH
            PLA
            STA Gen.xL
            LDY #Ast.Next
            Gen.Field();
        }
    }

    // the statement ACC (Statement)
    Statement()
    {
        LDA ZP.ACCL
        STA Gen.xL
        LDA ZP.ACCH
        STA Gen.xH
        Gen.KindOf();
        switch (A)
        {
            case Ast.SBlock:
            {
                LDA Gen.xL
                STA ZP.ACCL
                LDA Gen.xH
                STA ZP.ACCH
                Block();
                return;
            }
            case Ast.SCall:
            {
                callStatement();
                return;
            }
            case Ast.SLocal:
            {
                local();
                return;
            }
            case Ast.SIf:
            {
                ifStatement();
                return;
            }
            case Ast.SReturn:
            {
                returnStatement();
                return;
            }
            case Ast.SWhile:
            {
                whileStatement();
                return;
            }
            case Ast.SLoop:
            {
                loopStatement();
                return;
            }
            case Ast.SFor:
            {
                forStatement();
                return;
            }
            case Ast.SBreak:
            {
                LDX loopDepth
                LDA breaksL-1, X
                STA Gen.JumpToL
                LDA breaksH-1, X
                STA Gen.JumpToH
                Gen.jumpAlways();
                return;
            }
            case Ast.SContinue:
            {
                LDX loopDepth
                LDA continuesL-1, X
                STA Gen.JumpToL
                LDA continuesH-1, X
                STA Gen.JumpToH
                Gen.jumpAlways();
                return;
            }
            case Ast.SIncDec:
            {
                incDec();
                return;
            }
            case Ast.SAssign:
            {
                assign();
                return;
            }
        }
        Gen.NotYet();
    }

    // ---- loops ----

    const byte maxLoops = 16;
    const byte[] breaksL    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] breaksH    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] continuesL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] continuesH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte loopDepth = 0xDC;
    const string errLoops = "hc3: loops nested too deep";

    // ACC = a new label
    newLabel()
    {
        Emit.NewLabel();
    }

    // the label ACC here
    labelAt()
    {
        LDA ZP.ACCL
        STA Emit.LabelL
        LDA ZP.ACCH
        STA Emit.LabelH
        Emit.Label();
    }

    // a jump always to the label ACC
    jumpTo()
    {
        LDA ZP.ACCL
        STA Gen.JumpToL
        LDA ZP.ACCH
        STA Gen.JumpToH
        Gen.jumpAlways();
    }

    // the block ACC as a loop's body: break to TOP0/1, continue to TOP2/3 (Loop)
    loopBody()
    {
        LDX loopDepth
        CPX #maxLoops
        if (C) { LDA #(errLoops % 256) LDY #(errLoops / 256) Pass.Message(); }
        LDA ZP.TOP0
        STA breaksL, X
        LDA ZP.TOP1
        STA breaksH, X
        LDA ZP.TOP2
        STA continuesL, X
        LDA ZP.TOP3
        STA continuesH, X
        INC loopDepth
        Block();
        DEC loopDepth
    }

    // while (condition) body: JMP test; body: ...; test: JumpIf true body; end:
    whileStatement()
    {
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // body  (0x0105/0x0106 after the next two)
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // test  (0x0103/0x0104)
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // end   (0x0101/0x0102)
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA                         // x: the others 2 deeper
        TSX
        LDA 0x0106, X
        STA ZP.ACCL
        LDA 0x0105, X
        STA ZP.ACCH
        jumpTo();                   // test
        TSX
        LDA 0x0108, X
        STA ZP.ACCL
        LDA 0x0107, X
        STA ZP.ACCH
        labelAt();                  // body
        TSX
        LDA 0x0104, X
        STA ZP.TOP0
        LDA 0x0103, X
        STA ZP.TOP1                 // break: end
        LDA 0x0106, X
        STA ZP.TOP2
        LDA 0x0105, X
        STA ZP.TOP3                 // continue: test
        LDA 0x0102, X
        STA Gen.xL
        LDA 0x0101, X
        STA Gen.xH
        LDY #Ast.B
        Gen.Field();
        loopBody();
        TSX
        LDA 0x0106, X
        STA ZP.ACCL
        LDA 0x0105, X
        STA ZP.ACCH
        labelAt();                  // test
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        TSX
        LDA 0x0106, X
        STA Gen.JumpToL
        LDA 0x0105, X
        STA Gen.JumpToH             // body
        LDY #Ast.A
        Gen.Down();
        LDA #1
        Gen.JumpIf();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        labelAt();                  // end
        PLA
        PLA
        PLA
        PLA
    }

    // loop body: top: ...; JMP top; end:
    loopStatement()
    {
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // top
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // end
        TSX
        LDA 0x0104, X
        STA ZP.ACCL
        LDA 0x0103, X
        STA ZP.ACCH
        labelAt();                  // top
        TSX
        LDA 0x0102, X
        STA ZP.TOP0
        LDA 0x0101, X
        STA ZP.TOP1                 // break: end
        LDA 0x0104, X
        STA ZP.TOP2
        LDA 0x0103, X
        STA ZP.TOP3                 // continue: top
        LDY #Ast.B
        Gen.Field();
        loopBody();
        TSX
        LDA 0x0104, X
        STA ZP.ACCL
        LDA 0x0103, X
        STA ZP.ACCH
        jumpTo();                   // top
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        labelAt();                  // end
        PLA
        PLA
    }

    // for (init; condition; step) body: init; JMP test; body: ...; step: step; test: JumpIf true
    // body; end:
    forStatement()
    {
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.C
        Gen.Field();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { Statement(); }    // init
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // body  (0x0107/0x0108 under the rest and x)
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // step  (0x0105/0x0106)
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // test  (0x0103/0x0104)
        newLabel();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // end   (0x0101/0x0102)
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA                         // x: the others 2 deeper
        TSX
        LDA 0x0106, X
        STA ZP.ACCL
        LDA 0x0105, X
        STA ZP.ACCH
        jumpTo();                   // test
        TSX
        LDA 0x010A, X
        STA ZP.ACCL
        LDA 0x0109, X
        STA ZP.ACCH
        labelAt();                  // body
        TSX
        LDA 0x0104, X
        STA ZP.TOP0
        LDA 0x0103, X
        STA ZP.TOP1                 // break: end
        LDA 0x0108, X
        STA ZP.TOP2
        LDA 0x0107, X
        STA ZP.TOP3                 // continue: step
        LDA 0x0102, X
        STA Gen.xL
        LDA 0x0101, X
        STA Gen.xH
        LDY #Ast.B
        Gen.Field();
        loopBody();
        TSX
        LDA 0x0108, X
        STA ZP.ACCL
        LDA 0x0107, X
        STA ZP.ACCH
        labelAt();                  // step
        TSX
        LDA 0x0102, X
        STA Gen.xL
        LDA 0x0101, X
        STA Gen.xH
        LDY #Ast.D
        Gen.Field();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { Statement(); }    // step
        TSX
        LDA 0x0106, X
        STA ZP.ACCL
        LDA 0x0105, X
        STA ZP.ACCH
        labelAt();                  // test
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        TSX
        LDA 0x0108, X
        STA Gen.JumpToL
        LDA 0x0107, X
        STA Gen.JumpToH             // body
        LDY #Ast.A
        Gen.Down();
        LDA #1
        Gen.JumpIf();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        labelAt();                  // end
        PLA
        PLA
        PLA
        PLA
        PLA
        PLA
    }

    // ---- assignments ----

    // ++ and -- of an int or uint variable: INCL, DECL, INCLU, DECLU; anything else is += 1 or
    // -= 1 (hc2 made the 1, in B)
    incDec()
    {
        LDY #Ast.B
        LDA [Gen.x], Y
        INY
        ORA [Gen.x], Y
        if (NZ) { assign(); return; }
        LDY #Ast.E
        LDA [Gen.x], Y
        PHA
        LDY #Ast.A
        Gen.Down();
        LDY #Ast.Ref
        LDA [Gen.x], Y
        TAX
        PLA
        AND #1
        PHA                         // 1: ++
        LDA Gen.varType, X
        CMP #Types.Int
        if (Z)
        {
            PLA
            if (NZ) { LDA #OpCodes.OpCode.INCL } else { LDA #OpCodes.OpCode.DECL }
        }
        else
        {
            PLA
            if (NZ) { LDA #OpCodes.OpCode.INCLU } else { LDA #OpCodes.OpCode.DECLU }
        }
        Gen.loadSlot();
    }

    // target = value (Assign): an array variable's element (by a local index: ASETLL, ASETGL), a
    // variable (a = a + b: ADDLL, ADDULL), a global
    assign()
    {
        LDY #Ast.A
        LDA [Gen.x], Y
        STA ZP.IDXL
        INY
        LDA [Gen.x], Y
        STA ZP.IDXH
        LDA [ZP.IDX]
        CMP #Ast.XIndex
        if (Z)
        {
            element();
            return;
        }
        // a = a + b, a = b + a, a += b: ADDLL a b
        addLocals();
        if (C) { return; }
        LDY #Ast.D
        LDA [Gen.x], Y
        if (NZ) { compound(); return; }
        LDY #Ast.Type
        LDA [Gen.x], Y
        PHA
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.B
        Gen.Down();
        TSX
        LDA 0x0103, X
        Gen.EmitAs();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        PLA                         // the type
        PHA
        LDY #Ast.A
        Gen.Down();                 // the target
        LDY #Ast.Bind
        LDA [Gen.x], Y
        CMP #Gen.BGlobal
        if (Z)
        {
            LDY #Ast.Ref
            LDA [Gen.x], Y
            STA ZP.ACCL
            INY
            LDA [Gen.x], Y
            STA ZP.ACCH
            PLA
            Gen.StoreGlobal();
            return;
        }
        PLA
        LDY #Ast.Ref
        LDA [Gen.x], Y
        TAX
        Gen.Store();
    }

    // target op= value: the target's value, OperateAndNarrow, stored back
    compound()
    {
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.A
        Gen.Down();
        LDA #Types.None
        Gen.Load();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        operate();
        LDY #Ast.Type
        LDA [Gen.x], Y
        PHA
        LDY #Ast.A
        Gen.Down();
        LDY #Ast.Bind
        LDA [Gen.x], Y
        CMP #Gen.BGlobal
        if (Z)
        {
            LDY #Ast.Ref
            LDA [Gen.x], Y
            STA ZP.ACCL
            INY
            LDA [Gen.x], Y
            STA ZP.ACCH
            PLA
            Gen.StoreGlobal();
            return;
        }
        PLA
        LDY #Ast.Ref
        LDA [Gen.x], Y
        TAX
        Gen.Store();
    }

    // the target's value on the stack: op the value (OperateAndNarrow): a string's SCAT or SCATC;
    // else widened to the work type (C), the value, the op, narrowed back (NARROWI, NARROWU, CHKB)
    operate()
    {
        LDY #Ast.Type
        LDA [Gen.x], Y
        CMP #Types.String
        if (Z)
        {
            LDA Gen.xL
            PHA
            LDA Gen.xH
            PHA
            LDY #Ast.B
            Gen.Down();
            Gen.Emit();
            TAX
            PLA
            STA Gen.xH
            PLA
            STA Gen.xL
            CPX #Types.Char
            if (Z) { LDA #OpCodes.OpCode.SCATC } else { LDA #OpCodes.OpCode.SCAT }
            Gen.Op();
            return;
        }
        LDY #Ast.C
        LDA [Gen.x], Y
        TAX
        LDY #Ast.Type
        LDA [Gen.x], Y
        Gen.Widen();
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.C
        LDA [Gen.x], Y
        PHA
        LDY #Ast.B
        Gen.Down();
        PLA
        Gen.EmitAs();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        LDY #Ast.C
        LDA [Gen.x], Y
        TAX
        LDY #Ast.D
        LDA [Gen.x], Y
        Gen.Arithmetic();
        // back into the target's type
        LDY #Ast.C
        LDA [Gen.x], Y
        CMP #Types.Long
        if (Z)
        {
            LDY #Ast.Type
            LDA [Gen.x], Y
            CMP #Types.Long
            if (NZ)
            {
                CMP #Types.Int
                if (Z) { LDA #OpCodes.ExtOpCode.NARROWI } else { LDA #OpCodes.ExtOpCode.NARROWU }
                Gen.extOp();
            }
        }
        LDY #Ast.Type
        LDA [Gen.x], Y
        CMP #Types.Byte
        if (Z)
        {
            LDY #Ast.C
            LDA [Gen.x], Y
            CMP #Types.Byte
            if (NZ) { LDA #OpCodes.OpCode.CHKB Gen.Op(); }
        }
    }

    // the target IDX an element: with a local index, the value then ASETLL or ASETGL; else the
    // index, the value, ASETL or ASETG
    element()
    {
        LDY #Ast.B
        LDA [ZP.IDX], Y
        PHA
        INY
        LDA [ZP.IDX], Y
        PHA                         // the index
        LDY #Ast.A
        LDA [ZP.IDX], Y
        PHA
        INY
        LDA [ZP.IDX], Y
        PHA                         // the array
        TSX
        LDA 0x0104, X
        STA ZP.IDXL
        LDA 0x0103, X
        STA ZP.IDXH
        Gen.IndexLocal();           // X its variable
        if (C)
        {
            LDY #Ast.D
            LDA [Gen.x], Y
            if (NZ) { CLC }         // (op=: not this form)
        }
        if (C)
        {
            PHX
            valueAs();
            PLX
            PLA
            STA ZP.IDXH
            PLA
            STA ZP.IDXL
            PLA
            PLA
            LDA #OpCodes.OpCode.ASETLL
            LDY #1
            Gen.ArrayOp();
            return;
        }
        // the index, then the value
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        TSX
        LDA 0x0106, X
        STA Gen.xL
        LDA 0x0105, X
        STA Gen.xH
        LDA #Types.None
        Gen.Emit();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        LDY #Ast.D
        LDA [Gen.x], Y
        if (NZ)
        {
            // op=: the element (DUP the index, AGETL or AGETG), operated on
            LDA #OpCodes.OpCode.DUP
            Gen.Op();
            TSX
            LDA 0x0102, X
            STA ZP.IDXL
            LDA 0x0101, X
            STA ZP.IDXH
            LDA #OpCodes.OpCode.AGETL
            LDY #0
            Gen.ArrayOp();
            operate();
        }
        else
        {
            valueAs();
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        PLA
        PLA
        LDA #OpCodes.OpCode.ASETL
        LDY #0
        Gen.ArrayOp();
    }

    // the statement x's value as its target's type; x kept
    valueAs()
    {
        LDY #Ast.Type
        LDA [Gen.x], Y
        PHA
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.B
        Gen.Down();
        TSX
        LDA 0x0103, X
        Gen.EmitAs();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        PLA
    }

    // C set if the assignment x is a = a + b or a = b + a, a and b plain locals of the same int
    // or uint type: ADDLL a b (ADDULL)
    addLocals()
    {
        // the target: a variable, not a ref, int or uint
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #Gen.BVariable
        if (NZ) { CLC return; }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        STA Gen.t1                  // a
        TAX
        LDA Gen.varRef, X
        if (NZ) { CLC return; }
        LDA Gen.varType, X
        CMP #Types.Int
        if (NZ)
        {
            CMP #Types.UInt
            if (NZ) { CLC return; }
        }
        // the value: a + b; or += b
        LDY #Ast.B
        LDA [Gen.x], Y
        STA ZP.IDYL
        INY
        LDA [Gen.x], Y
        STA ZP.IDYH
        LDY #Ast.D
        LDA [Gen.x], Y
        if (NZ)
        {
            CMP #Tokens.SPlus
            if (NZ) { CLC return; }
            LDY #Ast.E
            LDA [Gen.x], Y
            CMP #(Tokens.TSymbol + Tokens.SPlusEq)
            if (NZ) { CLC return; }     // (++ is += 1: a 1 is not a local)
            LDA ZP.IDYL
            STA ZP.IDXL
            LDA ZP.IDYH
            STA ZP.IDXH
            addPlain();
            return;
        }
        LDA [ZP.IDY]
        CMP #Ast.XBinary
        if (NZ) { CLC return; }
        LDY #Ast.E
        LDA [ZP.IDY], Y
        AND #0x7F
        CMP #Tokens.SPlus
        if (NZ) { CLC return; }
        // the other side: the left if the right is a, else the right if the left is a
        LDY #Ast.A
        sameVariable();
        if (C)
        {
            LDY #Ast.B
        }
        else
        {
            LDY #Ast.B
            sameVariable();
            if (NC) { CLC return; }
            LDY #Ast.A
        }
        LDA [ZP.IDY], Y
        STA ZP.IDXL
        INY
        LDA [ZP.IDY], Y
        STA ZP.IDXH
        addPlain();
    }

    // ADDLL a b (ADDULL) if the node IDX is b, a plain local of a's (t1's) type: C set
    addPlain()
    {
        Gen.plainNode();            // X b, A its type
        if (NC) { CLC return; }
        STX Gen.t2
        LDX Gen.t1
        CMP Gen.varType, X
        if (NZ) { CLC return; }
        CMP #Types.Int
        if (Z) { LDA #OpCodes.OpCode.ADDLL } else { LDA #OpCodes.OpCode.ADDULL }
        STA Emit.OpByte
        STZ Emit.OpExt
        LDA Gen.varPart, X
        STA Emit.Part1
        LDA Gen.varSlot, X
        STA Emit.Value1L
        STZ Emit.Value1H
        LDX Gen.t2
        LDA Gen.varPart, X
        STA Emit.Part2
        LDA Gen.varSlot, X
        STA Emit.Value2L
        STZ Emit.Value2H
        Emit.Op();
        SEC
    }

    // C set if the field Y of the binary IDY names the variable t1
    sameVariable()
    {
        LDA [ZP.IDY], Y
        STA ZP.IDXL
        INY
        LDA [ZP.IDY], Y
        STA ZP.IDXH
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.Bind
        LDA [ZP.IDX], Y
        CMP #Gen.BVariable
        if (NZ) { CLC return; }
        LDY #Ast.Ref
        LDA [ZP.IDX], Y
        CMP Gen.t1
        if (NZ) { CLC return; }
        SEC
    }

    // a local (NewLocal): its slot the next, its starting value stored
    local()
    {
        LDY #Ast.Ref
        LDA [Gen.x], Y
        TAX
        LDY #Ast.Type
        LDA [Gen.x], Y
        STA Gen.varType, X
        STZ Gen.varRef, X
        LDA #Emit.PNumber
        STA Gen.varPart, X
        LDA Gen.NextSlot
        STA Gen.varSlot, X
        LDA Gen.varType, X
        PHX
        PHA
        Types.Slots();
        CLC
        ADC Gen.NextSlot
        STA Gen.NextSlot
        PLA
        Types.IsObject();
        if (C)
        {
            PLX
            PHX
            LDA #Emit.PNumber
            LDY Gen.varSlot, X
            addObjectSlot();
        }
        PLX
        LDY #Ast.C
        LDA [Gen.x], Y
        INY
        ORA [Gen.x], Y
        if (Z)
        {
            // no starting value: an object's default, or 0 each time a loop comes round to it
            PHX
            LDA Gen.varType, X
            Gen.DefaultObject();
            PLX
            if (C) { Gen.Store(); return; }
            LDA loopDepth
            if (Z) { return; }
            PHX
            LDA #OpCodes.OpCode.PUSHI0
            Gen.Op();
            PLX
            LDA Gen.varType, X
            PHX
            Types.Slots();
            CMP #2
            if (Z) { LDA #OpCodes.OpCode.PUSHI0 Gen.Op(); }
            PLX
            Gen.Store();
            return;
        }
        PHX
        LDA Gen.varType, X
        PHA
        LDY #Ast.C
        Gen.Down();
        PLA
        Gen.EmitAs();
        PLX
        Gen.Store();
    }

    // if: the condition false jumps past then (to else)
    ifStatement()
    {
        Emit.NewLabel();
        LDA Emit.LabelL
        STA Gen.JumpToL
        PHA
        LDA Emit.LabelH
        STA Gen.JumpToH
        PHA                         // otherwise
        LDA Gen.xL
        PHA
        LDA Gen.xH
        PHA
        LDY #Ast.A
        Gen.Down();
        LDA #0
        Gen.JumpIf();
        TSX
        LDA 0x0102, X
        STA Gen.xL
        LDA 0x0101, X
        STA Gen.xH
        LDY #Ast.B
        Gen.Field();
        Block();
        PLA
        STA Gen.xH
        PLA
        STA Gen.xL
        LDY #Ast.C
        LDA [Gen.x], Y
        INY
        ORA [Gen.x], Y
        if (Z)
        {
            PLA
            STA Emit.LabelH
            PLA
            STA Emit.LabelL
            Emit.Label();
            return;
        }
        // else: then jumps past it
        Emit.NewLabel();
        LDA Emit.LabelL
        PHA
        LDA Emit.LabelH
        PHA                         // end
        Emit.EndsFlow();
        if (NC)
        {
            TSX
            LDA 0x0102, X
            STA Gen.JumpToL
            LDA 0x0101, X
            STA Gen.JumpToH
            Gen.jumpAlways();
        }
        TSX
        LDA 0x0104, X
        STA Emit.LabelL
        LDA 0x0103, X
        STA Emit.LabelH
        Emit.Label();               // otherwise
        LDY #Ast.C
        Gen.Field();
        Statement();
        PLA
        STA Emit.LabelH
        PLA
        STA Emit.LabelL
        Emit.Label();               // end
        PLA
        PLA
    }

    // return: its value as the method's result, every object slot let go, RET1, RET2 or RET
    returnStatement()
    {
        LDA Gen.MethodL
        STA ZP.ACCL
        LDA Gen.MethodH
        STA ZP.ACCH
        HstIn.Record();
        LDY #HstIn.RType
        LDA [ZP.IDX], Y
        PHA
        CMP #Types.Void
        if (NZ)
        {
            LDY #Ast.A
            Gen.Down();
            TSX
            LDA 0x0101, X
            Gen.EmitAs();
        }
        Emit.ReleaseAll();
        PLA
        PHA
        Types.Slots();
        TAX
        PLA
        LDA #OpCodes.OpCode.RET
        CPX #1
        if (Z) { LDA #OpCodes.OpCode.RET1 }
        CPX #2
        if (Z) { LDA #OpCodes.OpCode.RET2 }
        LDX #Emit.PSlot
        LDY Gen.ArgSlots
        Gen.opPart();
    }

    // a call as a statement (hc2 has checked it answers no value)
    callStatement()
    {
        LDY #Ast.A
        Gen.Down();                 // x = the call
        LDY #Ast.D
        Gen.Field();
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        LDY #Ast.C
        Gen.Field();
        Gen.EmitInvoke();
    }
}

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
        arguments();
        // the entry: the globals' starting values first (later)
        LDA #OpCodes.OpCode.ENTER
        LDX #Emit.PSlot
        LDY #0
        Gen.opPart();
        // the body
        LDA Gen.MethodL
        STA ZP.ACCL
        LDA Gen.MethodH
        STA ZP.ACCH
        HstIn.Trees();              // ACC its block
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
        if (NZ) { Gen.NotYet(); }   // a function's end: later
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
            LDA Gen.varRef, X
            if (NZ) { LDA #1 }      // a ref: its address, a slot
            else
            {
                LDA Gen.varType, X
                Types.Slots();
            }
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
        }
        Gen.NotYet();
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

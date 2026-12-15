unit Compile
{
    // hc2's methods and statements (src/Hopper6502.Hopper/Compiler/HopperCompiler.cs Run, and
    // HopperCompiler.Statements.cs): the entry compiled, then each method a call reaches in the
    // order they are reached (the queue); each method's body read into trees and its statements'
    // code emitted. The functions are kept for Output: each one's kind and declaration, its items,
    // its locals and its object slots.

    friend HC2, Output, Expr, Decls2, Emit, Parse, Types, Ast;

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

    // the functions compiled: 12 bytes each in Info's area (kind: 0 the entry, 1 a method,
    // 2 a constructor; its declaration (2); its first item (2); its end (2); its locals; its object
    // slots' count; their list (2, in Info's area))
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

    const string errProgram   = "a program starts with 'program'";
    const string errNoEntry   = "the program has no entry point (Hopper())";
    const string errEntries   = "more than one entry point";
    const string errQueue     = "too many methods";
    const string errFunctions = "too many functions";
    const string errAnswers   = "answers a value: use it, or discard it with '_ ='";
    const string errStatement = "a statement expected";

    // Compiles the program: its entry, then each method reached (HopperCompiler.Run)
    Program()
    {
        LDA Decls2.UnitProgram
        if (Z)
        {
            STZ HC2.FileNumber
            LDA #1
            STA Parse.LineL
            STZ Parse.LineH
            LDA #(errProgram % 256)
            LDY #(errProgram / 256)
            HC2.Fail();
        }
        // the entry: exactly one method marked so
        STZ ZP.TOP0                 // how many
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA ZP.ACCL
            CMP Decls2.DeclCountL
            if (Z)
            {
                LDA ZP.ACCH
                CMP Decls2.DeclCountH
                if (Z) { break; }
            }
            Decls2.InfoOf();
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                LDY #Decls2.OTable
                LDA [ZP.IDX], Y
                STA Expr.qL
                INY
                LDA [ZP.IDX], Y
                STA Expr.qH
                LDY #5
                LDA [Expr.q], Y
                AND #Decls.FEntry
                if (NZ)
                {
                    INC ZP.TOP0
                    LDA ZP.ACCL
                    STA ZP.TOP2
                    LDA ZP.ACCH
                    STA ZP.TOP3
                }
            }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        LDA ZP.TOP0
        CMP #1
        if (NZ)
        {
            STZ HC2.FileNumber
            LDA #1
            STA Parse.LineL
            STZ Parse.LineH
            LDA ZP.TOP0
            if (Z) { LDA #(errNoEntry % 256) LDY #(errNoEntry / 256) }
            else   { LDA #(errEntries % 256) LDY #(errEntries / 256) }
            HC2.Fail();
        }
        LDA ZP.TOP2
        STA ZP.ACCL
        LDA ZP.TOP3
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        ORA #Decls2.FQueued
        STA [ZP.IDX], Y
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

    // the method ACC onto the queue (EmitInvoke)
    Enqueue()
    {
        LDA queueEnds+1
        CMP #maxQueue
        if (C) { LDA #(errQueue % 256) LDY #(errQueue / 256) Expr.fail(); }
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
        STA Expr.MethodL
        LDA ZP.ACCH
        STA Expr.MethodH
        // a function record
        LDX FunctionCount
        CPX #maxFunctions
        if (C) { LDA #(errFunctions % 256) LDY #(errFunctions / 256) Expr.fail(); }
        LDA #FunctionSize
        LDY #0
        Expr.Allocate();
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
        LDA Expr.MethodL
        STA [fn], Y
        INY
        LDA Expr.MethodH
        STA [fn], Y
        Emit.Start();
        LDY #FFirst
        LDA Emit.firstL
        STA [fn], Y
        INY
        LDA Emit.firstH
        STA [fn], Y
        // its unit, its scope
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Expr.Signature();           // IDX its record
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        STA Expr.CurUnit
        STZ Expr.VarCount
        STZ Expr.Depth
        STZ Expr.NextSlot
        STZ Expr.ObjectCount
        STZ loops
        arguments();
        // the entry: the globals' starting values first (later)
        LDA #OpCodes.OpCode.ENTER
        LDX #Emit.PSlot
        LDY #0
        Expr.opPart();
        // the body
        body();                     // ACC its block
        Block();
        // falling off the end: a method returns
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        CMP #Types.Void
        if (NZ)
        {
            Expr.NotYet();          // a function's end check: later
        }
        Emit.EndsFlow();
        if (NC)
        {
            Emit.ReleaseAll();
            LDA #OpCodes.OpCode.RET
            LDX #Emit.PSlot
            LDY Expr.ArgSlots
            Expr.opPart();
        }
        finish();
    }

    // the arguments: the last one nearest the locals, slots @0 up; object ones let go at the end
    arguments()
    {
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        STA Expr.t2                 // the count
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP2
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP3
        STZ Expr.ArgSlots           // the offset so far
        loop
        {
            LDA Expr.t2
            if (Z) { break; }
            DEC Expr.t2
            // the parameter t2: 4 bytes each
            LDA Expr.t2
            ASL A
            ASL A
            TAY
            LDA [ZP.TOP2], Y        // its type
            PHA
            INY
            LDA [ZP.TOP2], Y        // ref
            STA Expr.t0
            INY
            LDA [ZP.TOP2], Y
            STA ZP.ACCL
            INY
            LDA [ZP.TOP2], Y
            STA ZP.ACCH             // its name
            LDA #1
            STA Expr.t1             // a parameter
            PLA
            PHA
            LDX #Emit.PSlot
            LDY Expr.ArgSlots
            Expr.AddVariable();
            PLA
            PHA
            Types.Slots();
            CLC
            ADC Expr.ArgSlots
            PHA
            // an object argument (not ref) is let go at the end
            LDA Expr.t0
            if (Z)
            {
                TSX
                LDA 0x0102, X       // its type
                Types.IsObject();
                if (C)
                {
                    LDA #Emit.PSlot
                    LDY Expr.ArgSlots
                    addObjectSlot();
                }
            }
            PLA
            STA Expr.ArgSlots
            PLA
        }
    }

    // the object slot (A its Emit part, Y its value) onto the function's list
    addObjectSlot()
    {
        PHA
        LDA Expr.ObjectCount
        ASL A
        TAX
        PLA
        STA Expr.objectSlots, X
        TYA
        STA Expr.objectSlots+1, X
        INC Expr.ObjectCount
    }

    // ACC = the method's body read into trees (the trees' area emptied first)
    body()
    {
        Ast.Clear();
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA Expr.qL
        INY
        LDA [ZP.IDX], Y
        STA Expr.qH
        // its body's offset: after kind, name, place, flags, result, count, the parameters
        LDY #8
        LDA [Expr.q], Y             // the count
        STA Expr.t0
        ASL A
        ASL A
        ASL A
        SEC
        SBC Expr.t0                 // * 7
        CLC
        ADC #9
        TAY
        LDA [Expr.q], Y
        STA ZP.ACCL
        INY
        LDA [Expr.q], Y
        STA ZP.ACCH                 // the body's offset
        LDX Expr.CurUnit
        lineOf();                   // TOP: its line
        LDX Expr.CurUnit
        Decls2.Tokens();
        CLC
        ADC ZP.ACCL
        PHA
        TYA
        ADC ZP.ACCH
        TAY
        PLA
        PHA
        PHY
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        PLY
        PLA
        Parse.At();
        LDA Expr.CurUnit
        STA HC2.FileNumber
        Parse.Block();
    }

    // TOP = the line of the token at offset ACC in file X (its line marks counted)
    lineOf()
    {
        Decls2.Tokens();
        STA ZP.IDXL
        STY ZP.IDXH
        CLC
        ADC ZP.ACCL
        STA ZP.TOP2
        TYA
        ADC ZP.ACCH
        STA ZP.TOP3                 // the token
        LDA #1
        STA ZP.TOP0
        STZ ZP.TOP1
        loop
        {
            LDA ZP.IDXH
            CMP ZP.TOP3
            if (Z)
            {
                LDA ZP.IDXL
                CMP ZP.TOP2
            }
            if (C) { return; }
            LDA [ZP.IDX]
            LDX #1
            CMP #Tokens.TLine
            if (Z)
            {
                LDY #1
                LDA [ZP.IDX], Y
                CLC
                ADC ZP.TOP0
                STA ZP.TOP0
                if (C) { INC ZP.TOP1 }
                LDX #2
            }
            else
            {
                CMP #Tokens.TName
                if (Z) { LDX #3 }
                CMP #Tokens.TInteger
                if (Z) { LDX #5 }
                CMP #Tokens.TFloat
                if (Z) { LDX #5 }
                CMP #Tokens.TChar
                if (Z) { LDX #2 }
                CMP #Tokens.TString
                if (Z)
                {
                    LDY #1
                    LDA [ZP.IDX], Y
                    CLC
                    ADC #2
                    TAX
                    if (C) { INC ZP.IDXH }
                }
            }
            TXA
            CLC
            ADC ZP.IDXL
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
    }

    // the function's end: its locals and object slots kept, its jumps chosen (Finish, Relax)
    finish()
    {
        LDY #FLocals
        LDA Expr.NextSlot
        STA [fn], Y
        STA Emit.LocalsN
        INY
        LDA Expr.ObjectCount
        STA [fn], Y
        STA Emit.ReleaseN
        // the object slots' list into Info's area
        ASL A
        LDY #0
        Expr.Allocate();
        LDY #FList
        LDA ZP.IDXL
        STA [fn], Y
        INY
        LDA ZP.IDXH
        STA [fn], Y
        LDA Expr.ObjectCount
        ASL A
        TAY
        loop
        {
            CPY #0
            if (Z) { break; }
            DEY
            LDA Expr.objectSlots, Y
            STA [ZP.IDX], Y
        }
        LDY #FEnd
        LDA Emit.freeL
        STA [fn], Y
        INY
        LDA Emit.freeH
        STA [fn], Y
        Emit.Relax();
    }

    // ---- statements ----

    const byte loops = 0xDC;                // the loops open (break and continue's targets: later)

    // the block ACC: its statements, in a scope (Block)
    Block()
    {
        Expr.OpenScope();
        LDA ZP.ACCL
        STA Expr.xL
        LDA ZP.ACCH
        STA Expr.xH
        LDY #Ast.A
        Expr.Field();               // the first statement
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
            STA Expr.xH
            PLA
            STA Expr.xL
            LDY #Ast.Next
            Expr.Field();
        }
        Expr.CloseScope();
    }

    // the statement ACC (Statement)
    Statement()
    {
        LDA ZP.ACCL
        STA Expr.xL
        LDA ZP.ACCH
        STA Expr.xH
        Expr.KindOf();
        switch (A)
        {
            case Ast.SBlock:
            {
                LDA Expr.xL
                STA ZP.ACCL
                LDA Expr.xH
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
        Expr.NotYet();
    }

    // a call as a statement: a list's change and a delegate's call later; a method answering a
    // value is an error
    callStatement()
    {
        LDY #Ast.A
        Expr.Down();                // x = the call
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.IDXL
        INY
        LDA [Expr.x], Y
        STA ZP.IDXH
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (Z)
        {
            // a variable or a global holding a delegate: later
            LDY #Ast.A
            LDA [ZP.IDX], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDX], Y
            STA ZP.ACCH
            Expr.FindVariable();
            if (C) { Expr.NotYet(); }
        }
        Expr.ResolveCall();         // IDX its record
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        CMP #Types.Void
        if (NZ) { LDA #(errAnswers % 256) LDY #(errAnswers / 256) Expr.fail(); }
        LDY #Ast.C
        Expr.Field();
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDY #Ast.D
        Expr.Field();
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Expr.EmitInvoke();
    }
}

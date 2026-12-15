unit Bind
{
    // hc2's work on each method (Docs/Hopper.md section 4): its body read into trees, every name
    // and call in it resolved, every constant folded, all written on the nodes (Ast's Bind, Ref,
    // Type, Fold, Value), as the IDE's compiler works them out (HopperCompiler's Infer, Fold,
    // ResolveName, ResolveCall); then the tree into name.hst for hc3. The methods are those the
    // entry reaches, through its calls and theirs, each once. What is not ported yet stops with
    // "not supported yet".

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    // what a name means (Ast.Bind)
    const byte BVariable = 1;               // Ref: its variable's number (the parameters 0.., then the locals)

    const byte bindSlots = 0xD6;            // 0xD6-0xD7, 0xDA-0xDC
    const byte NextVar   = 0xD6;            // the next local's number
    const byte n         = 0xD7;

    // the queue of methods to bind (declarations, 2 bytes each)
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

    const string errProgram   = "a program starts with 'program'";
    const string errNoEntry   = "the program has no entry point (Hopper())";
    const string errEntries   = "more than one entry point";
    const string errQueue     = "too many methods";
    const string errAnswers   = "answers a value: use it, or discard it with '_ ='";

    // The program: its entry, then every method reached (HopperCompiler.Run's checks)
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
        reach();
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
            Method();
        }
    }

    // the method ACC is reached: queued once
    reach()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FQueued
        if (Z)
        {
            LDA [ZP.IDX], Y
            ORA #Decls2.FQueued
            STA [ZP.IDX], Y
            LDA queueEnds+1
            CMP #maxQueue
            if (C) { LDA #(errQueue % 256) LDY #(errQueue / 256) Expr.fail(); }
            ASL A
            TAX
            PLA
            STA queue+1, X
            PLA
            STA queue, X
            INC queueEnds+1
            return;
        }
        PLA
        PLA
    }

    // Binds the method ACC: its parameters as variables 0.., its body
    Method()
    {
        LDA ZP.ACCL
        STA Expr.MethodL
        LDA ZP.ACCH
        STA Expr.MethodH
        Expr.Signature();           // IDX its record
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        STA Expr.CurUnit
        STZ Expr.VarCount
        STZ Expr.Depth
        // the parameters, in order: their numbers 0..
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        STA NextVar                 // the count, and the first local's number
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP2
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP3
        STZ n
        loop
        {
            LDA n
            CMP NextVar
            if (Z) { break; }
            ASL A
            ASL A
            TAY
            LDA [ZP.TOP2], Y        // its type
            PHA
            INY
            LDA [ZP.TOP2], Y
            STA Expr.t0             // ref
            INY
            LDA [ZP.TOP2], Y
            STA ZP.ACCL
            INY
            LDA [ZP.TOP2], Y
            STA ZP.ACCH             // its name
            LDA #1
            STA Expr.t1
            PLA
            LDX #0
            LDY n
            Expr.AddVariable();
            INC n
        }
        // the body
        body();                     // ACC its block
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Block();
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        CMP #Types.Void
        if (NZ) { Expr.NotYet(); }  // a function's end check: later
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        HstOut.Method();            // the tree into name.hst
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
        // its body's offset: after kind, name, place, flags, result, count, the parameters (7 each)
        LDY #8
        LDA [Expr.q], Y
        STA Expr.t0
        ASL A
        ASL A
        ASL A
        SEC
        SBC Expr.t0
        CLC
        ADC #9
        TAY
        LDA [Expr.q], Y
        STA ZP.ACCL
        INY
        LDA [Expr.q], Y
        STA ZP.ACCH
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
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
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
        STA ZP.TOP3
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

    // ---- statements ----

    // the block ACC: its statements, in a scope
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

    // the statement ACC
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
        call();
    }

    // the resolved call x: its arguments bound, its method reached (or its VM code found)
    call()
    {
        LDY #Ast.C
        Expr.Field();
        Decls2.InfoOf();
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA Expr.qL
        INY
        LDA [ZP.IDX], Y
        STA Expr.qH
        LDY #5
        LDA [Expr.q], Y
        AND #Decls.FSystem
        if (NZ) { systemCode(); } else { reach(); }
        // each argument
        LDY #Ast.D
        Expr.Field();
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            STA Expr.xH
            LDA ZP.ACCL
            STA Expr.xL
            LDY #Ast.A
            Expr.Down();            // its value
            Expression();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL             // the argument node
            LDY #Ast.Next
            Expr.Field();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
        }
    }

    // the system; method ACC's VM code found (once)
    systemCode()
    {
        Decls2.InfoOf();
        LDY #Decls2.OSysOp
        LDA [ZP.IDX], Y
        INY
        ORA [ZP.IDX], Y
        if (NZ) { return; }         // found already (SYS 0: its operand 0, the opcode not)
        Expr.Library();
    }

    // ---- expressions ----

    // the expression x: folded, or its names and calls resolved
    Expression()
    {
        Expr.Fold();
        if (C) { folded(); return; }
        Expr.KindOf();
        switch (A)
        {
            case Ast.XName:
            {
                Expr.ResolveName();
                LDA Expr.NamedKind
                CMP #Expr.NVariable
                if (NZ) { Expr.NotYet(); }
                LDY #Ast.Bind
                LDA #BVariable
                STA [Expr.x], Y
                // its number: the variable's (kept in its slot's value)
                LDX Expr.NamedL
                Expr.VarAt();
                LDY #Expr.VSlot
                LDA [Expr.q], Y
                LDY #Ast.Ref
                STA [Expr.x], Y
                INY
                LDA #0
                STA [Expr.x], Y
                return;
            }
            case Ast.XCall:
            {
                Expr.ResolveCall();
                call();
                return;
            }
        }
        Expr.NotYet();
    }

    // x folds to the constant Expr.F...: written on it
    folded()
    {
        LDY #Ast.Fold
        LDA Expr.FType
        STA [Expr.x], Y
        LDY #Ast.Literal
        LDA Expr.FLiteral
        STA [Expr.x], Y
        LDA Expr.FType
        Types.Kind();
        CMP #Types.KString
        if (Z)
        {
            // its text: in the trees' area already (a literal's copy)
            LDY #Ast.Value
            LDA Expr.FTextL
            STA [Expr.x], Y
            INY
            LDA Expr.FTextH
            STA [Expr.x], Y
            return;
        }
        LDY #Ast.Value
        LDA Expr.FValue0
        STA [Expr.x], Y
        INY
        LDA Expr.FValue1
        STA [Expr.x], Y
        INY
        LDA Expr.FValue2
        STA [Expr.x], Y
        INY
        LDA Expr.FValue3
        STA [Expr.x], Y
    }
}

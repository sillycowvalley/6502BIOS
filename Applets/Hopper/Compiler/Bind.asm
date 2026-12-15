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
    const byte BGlobal   = 2;               // Ref: its declaration

    // every global, in the order the IDE declares them (its unit's declare order, then its own):
    // its declaration, and its starting value's tree in the entry's trees (0: none)
    const byte maxGlobals = 64;
    const byte[] globalsL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] globalsH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] initsL   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] initsH   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] GlobalCount = { 0 };
    const byte[] loops = { 0 };             // the loops open (break and continue need one)
    const byte[] entry = { 0 };             // 1 while the entry is bound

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
    const string errEnd       = "can reach its end without returning a value";
    const string errRepeats   = "repeats the name of a local or parameter in scope";
    const string errCondition = "a condition is a bool";
    const string errNoValue   = "is a method: it returns no value";
    const string errReturns   = "returns a value";
    const string errGlobals   = "too many globals";
    const string errLoop      = "break or continue outside a loop";
    const string errAssign    = "this cannot be assigned";
    const string errIndex     = "an index is a uint or an int";
    const string errArray     = "only an array variable can be indexed (for now)";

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
        PHA
        LDA ZP.TOP3
        PHA
        globals();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        LDA #1
        STA entry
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

    // every global's type worked out, in the order the IDE declares them; the list kept
    globals()
    {
        STZ GlobalCount
        STZ n                       // the unit's place in the order
        loop
        {
            LDX n
            CPX Decls2.FileCount
            if (Z) { return; }
            LDA Decls2.DeclareOrder, X
            TAX
            LDA Decls2.UnitFirstL, X
            STA ZP.ACCL
            LDA Decls2.UnitFirstH, X
            STA ZP.ACCH
            LDA Decls2.UnitCountL, X
            STA ZP.TOP2
            LDA Decls2.UnitCountH, X
            STA ZP.TOP3
            loop
            {
                LDA ZP.TOP2
                ORA ZP.TOP3
                if (Z) { break; }
                Decls2.InfoOf();
                LDA [ZP.IDX]
                CMP #Decls.KGlobal
                if (Z)
                {
                    LDX GlobalCount
                    CPX #maxGlobals
                    if (C) { LDA #(errGlobals % 256) LDY #(errGlobals / 256) Expr.fail(); }
                    LDA ZP.ACCL
                    STA globalsL, X
                    LDA ZP.ACCH
                    STA globalsH, X
                    STZ initsL, X
                    STZ initsH, X
                    INC GlobalCount
                    LDA ZP.ACCL
                    PHA
                    LDA ZP.ACCH
                    PHA
                    LDA ZP.TOP2
                    PHA
                    LDA ZP.TOP3
                    PHA
                    Expr.GlobalType();
                    PLA
                    STA ZP.TOP3
                    PLA
                    STA ZP.TOP2
                    PLA
                    STA ZP.ACCH
                    PLA
                    STA ZP.ACCL
                }
                INC ZP.ACCL
                if (Z) { INC ZP.ACCH }
                LDA ZP.TOP2
                if (Z) { DEC ZP.TOP3 }
                DEC ZP.TOP2
            }
            INC n
        }
    }

    // each global's starting value read into the entry's trees and bound as its type, in its unit
    initialisers()
    {
        STZ n
        loop
        {
            LDX n
            CPX GlobalCount
            if (Z) { break; }
            LDA globalsL, X
            STA ZP.ACCL
            LDA globalsH, X
            STA ZP.ACCH
            Decls2.InfoOf();
            LDY #Decls2.OUnit
            LDA [ZP.IDX], Y
            STA Expr.CurUnit
            LDY #Decls2.OTable
            LDA [ZP.IDX], Y
            STA Expr.qL
            INY
            LDA [ZP.IDX], Y
            STA Expr.qH
            LDY #7                  // its starting value's tokens (0xFFFF: none)
            LDA [Expr.q], Y
            STA ZP.ACCL
            INY
            AND [Expr.q], Y
            CMP #0xFF
            if (NZ)
            {
                LDA [Expr.q], Y
                STA ZP.ACCH
                LDX Expr.CurUnit
                lineOf();           // TOP: its line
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
                Parse.Expression(); // ACC its tree
                LDX n
                LDA ZP.ACCL
                STA initsL, X
                STA Expr.xL
                LDA ZP.ACCH
                STA initsH, X
                STA Expr.xH
                LDA globalsL, X
                STA ZP.ACCL
                LDA globalsH, X
                STA ZP.ACCH
                Expr.GlobalType();
                EmitAs();
            }
            INC n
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
        // the body (the entry's after the globals' starting values)
        Ast.Clear();
        LDA entry
        if (NZ)
        {
            initialisers();
            STZ entry
            LDA Expr.MethodL
            STA ZP.ACCL
            LDA Expr.MethodH
            STA ZP.ACCH
            Expr.Signature();
            LDY #Decls2.OUnit
            LDA [ZP.IDX], Y
            STA Expr.CurUnit
        }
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
        if (NZ)
        {
            // a function may not reach its end
            PLA
            STA ZP.ACCH
            PHA
            TSX
            LDA 0x0102, X
            STA ZP.ACCL
            completes();
            if (C)
            {
                LDA ZP.ACCL
                STA Expr.xL
                LDA ZP.ACCH
                STA Expr.xH
                LDA #(errEnd % 256)
                LDY #(errEnd / 256)
                Expr.fail();
            }
        }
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
            case Ast.SLocal:
            {
                local();
                return;
            }
            case Ast.SIf:
            {
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.A
                Expr.Down();
                Condition();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.B
                Expr.Field();
                Block();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                LDY #Ast.C
                Expr.Field();
                LDA ZP.ACCL
                ORA ZP.ACCH
                if (NZ) { Statement(); }
                return;
            }
            case Ast.SReturn:
            {
                returnStatement();
                return;
            }
            case Ast.SWhile:
            {
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.B
                Expr.Field();
                loopBody();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                LDY #Ast.A
                Expr.Down();
                Condition();
                return;
            }
            case Ast.SLoop:
            {
                LDY #Ast.B
                Expr.Field();
                loopBody();
                return;
            }
            case Ast.SFor:
            {
                forStatement();
                return;
            }
            case Ast.SBreak:
            {
                inLoop();
                return;
            }
            case Ast.SContinue:
            {
                inLoop();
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
        Expr.NotYet();
    }

    inLoop()
    {
        LDA loops
        if (Z) { LDA #(errLoop % 256) LDY #(errLoop / 256) Expr.fail(); }
    }

    // the block ACC as a loop's body
    loopBody()
    {
        INC loops
        Block();
        DEC loops
    }

    // for (init; condition; step) body: in a scope of its own
    forStatement()
    {
        Expr.OpenScope();
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.C
        Expr.Field();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { Statement(); }
        TSX
        LDA 0x0102, X
        STA Expr.xL
        LDA 0x0101, X
        STA Expr.xH
        LDY #Ast.B
        Expr.Field();
        loopBody();
        TSX
        LDA 0x0102, X
        STA Expr.xL
        LDA 0x0101, X
        STA Expr.xH
        LDY #Ast.D
        Expr.Field();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { Statement(); }
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDY #Ast.A
        Expr.Down();
        Condition();
        Expr.CloseScope();
    }

    // ++ and --: an int or uint variable's INCL and DECL; anything else target += 1 (a 1 made for
    // it in B), as Assign does it
    incDec()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        Expr.KindOf();
        CMP #Ast.XName
        if (Z)
        {
            targetName();
            LDY #Ast.Bind
            LDA [Expr.x], Y
            CMP #BVariable
            if (Z)
            {
                LDX Expr.NamedL
                Expr.VarAt();
                LDY #Expr.VRef
                LDA [Expr.q], Y
                if (Z)
                {
                    LDY #Expr.VType
                    LDA [Expr.q], Y
                    CMP #Types.Int
                    if (Z) { PLA PLA return; }
                    CMP #Types.UInt
                    if (Z) { PLA PLA return; }
                }
            }
        }
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        // the 1
        LDY #Ast.Line
        LDA [Expr.x], Y
        STA ZP.TOP0
        INY
        LDA [Expr.x], Y
        STA ZP.TOP1
        LDA #Ast.XInt
        Ast.New();
        if (NC) { Pass.OutOfMemory(); }
        LDY #Ast.A
        LDA #1
        STA [Ast.Node], Y
        LDY #Ast.B
        LDA Ast.NodeL
        STA [Expr.x], Y
        INY
        LDA Ast.NodeH
        STA [Expr.x], Y
        // the target, then += or -=
        LDY #Ast.E
        LDA [Expr.x], Y
        PHA
        LDA #(Tokens.TSymbol + Tokens.SPlusEq)
        STA [Expr.x], Y
        assign();
        LDY #Ast.E
        PLA
        STA [Expr.x], Y
        if (NZ) { return; }
        LDY #Ast.D
        LDA #Tokens.SMinus
        STA [Expr.x], Y
    }

    // target = value, target op= value (Assign): a variable, a global, an array variable's
    // element; the target's type written on the statement
    assign()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        Expr.KindOf();
        CMP #Ast.XIndex
        if (Z)
        {
            // an array variable's element
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            LDY #Ast.A
            Expr.Down();
            Expr.KindOf();
            CMP #Ast.XName
            if (NZ) { LDA #(errArray % 256) LDY #(errArray / 256) Expr.fail(); }
            targetName();
            Types.Kind();
            CMP #Types.KArray
            if (NZ) { Expr.NotYet(); }  // a list's element: later
            LDY #Ast.Bind
            LDA [Expr.x], Y
            CMP #BVariable
            if (Z)
            {
                LDX Expr.NamedL
                Expr.VarAt();
                LDY #Expr.VRef
                LDA [Expr.q], Y
                if (NZ) { LDA #(errArray % 256) LDY #(errArray / 256) Expr.fail(); }
                LDY #Expr.VParam
                LDA [Expr.q], Y
                if (NZ) { LDA #(errAssign % 256) LDY #(errAssign / 256) Expr.fail(); }
            }
            LDY #Ast.Type
            LDA [Expr.x], Y
            Types.Element();
            PHA
            TSX
            LDA 0x0103, X
            STA Expr.xL
            LDA 0x0102, X
            STA Expr.xH
            LDY #Ast.B
            Expr.Down();
            emitIndex();
            PLA
            STA ZP.TOP0             // the element's type
            PLA
            PLA
        }
        else
        {
            CMP #Ast.XName
            if (NZ) { Expr.NotYet(); }  // a member: later
            targetName();
            STA ZP.TOP0
        }
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDY #Ast.Type
        LDA ZP.TOP0
        STA [Expr.x], Y
        LDY #Ast.E
        LDA [Expr.x], Y
        CMP #(Tokens.TSymbol + Tokens.SAssign)
        if (Z)
        {
            LDY #Ast.D
            LDA #0
            STA [Expr.x], Y
            LDY #Ast.Type
            LDA [Expr.x], Y
            PHA
            LDY #Ast.B
            Expr.Down();
            PLA
            EmitAs();
            return;
        }
        // op=: the operator (D), the type it works in (C)
        SEC
        SBC #Tokens.TSymbol
        TAX
        LDA compoundOps, X
        LDY #Ast.D
        STA [Expr.x], Y
        operate();
    }

    // each op='s operator (by its symbol): += -= *= /= %= &= |=
    const byte[] compoundOps = { 0, 0, Tokens.SPlus, Tokens.SMinus, Tokens.STimes, Tokens.SDivide, Tokens.SMod,
                                 Tokens.SAnd, Tokens.SOr };

    const string errCompound = "the operator is not defined on these types";

    // the statement x: target (its type Type) op= value (B), the operator D (OperateAndNarrow):
    // the type it works in written in C, the value as that type
    operate()
    {
        LDY #Ast.Type
        LDA [Expr.x], Y
        CMP #Types.String
        if (Z)
        {
            LDY #Ast.D
            LDA [Expr.x], Y
            CMP #Tokens.SPlus
            if (NZ) { badCompound(); }
            LDY #Ast.B
            Expr.Down();
            LDA #Types.None
            Emit();
            CMP #Types.String
            if (Z) { return; }
            CMP #Types.Char
            if (Z) { return; }
            badCompound();
        }
        LDY #Ast.D
        LDA [Expr.x], Y
        STA Expr.t2                 // the operator
        LDY #Ast.Type
        LDA [Expr.x], Y
        STA Expr.t3                 // the target's type
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.B
        Expr.Down();
        LDA Expr.t3
        STA Expr.expected
        Expr.Infer();               // vt
        STA ZP.TOP1
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDY #Ast.D
        LDA [Expr.x], Y
        STA Expr.t2
        LDY #Ast.Type
        LDA [Expr.x], Y
        STA Expr.t3
        // a float: the target's, if vt widens to it and the operator is + - * /
        CMP #Types.Float
        if (Z)
        {
            LDA ZP.TOP1
            LDX #Types.Float
            Types.Widens();
            if (NC) { badCompound(); }
            LDA Expr.t2
            CMP #Tokens.SMod
            if (Z) { badCompound(); }
            Expr.isBitwise();
            if (C) { badCompound(); }
            LDA #Types.Float
            workIs();
            return;
        }
        LDA ZP.TOP1
        CMP #Types.Float
        if (Z) { badCompound(); }
        LDA Expr.t2
        Expr.isBitwise();
        if (C)
        {
            LDA Expr.t3
            Types.Kind();
            CMP #Types.KFlags
            if (Z)
            {
                LDA ZP.TOP1
                LDX Expr.t3
                Types.SameAs();
                if (C) { LDA Expr.t3 workIs(); return; }
            }
            LDA Expr.t3
            CMP #Types.Byte
            if (Z)
            {
                LDA ZP.TOP1
                CMP #Types.Byte
                if (Z) { workIs(); return; }
            }
        }
        LDA Expr.t3
        LDX ZP.TOP1
        Types.Meet();
        CMP #Types.None
        if (Z) { badCompound(); }
        PHA
        Types.Kind();
        CMP #Types.KLong
        if (Z)
        {
            LDA Expr.t2
            Expr.isBitwise();
            if (C) { LDA #(Expr.errLongBits % 256) LDY #(Expr.errLongBits / 256) Expr.fail(); }
        }
        PLA
        workIs();
    }

    // the work type A written (C), the value bound as it
    workIs()
    {
        LDY #Ast.C
        STA [Expr.x], Y
        PHA
        LDY #Ast.B
        Expr.Down();
        PLA
        EmitAs();
    }

    badCompound()
    {
        LDA #(errCompound % 256)
        LDY #(errCompound / 256)
        Expr.fail();
    }

    // a local: its type, its starting value as that type, then its name in scope (NewLocal)
    local()
    {
        LDY #Ast.A
        Expr.Field();
        Expr.FindVariable();
        if (C) { LDA #(errRepeats % 256) LDY #(errRepeats / 256) Expr.fail(); }
        LDY #Ast.B
        Expr.Field();
        LDA Expr.CurUnit
        Expr.TypeOf();
        LDY #Ast.Type
        STA [Expr.x], Y
        LDY #Ast.C
        LDA [Expr.x], Y
        INY
        ORA [Expr.x], Y
        if (NZ)
        {
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            LDY #Ast.Type
            LDA [Expr.x], Y
            PHA
            LDY #Ast.C
            Expr.Down();
            PLA
            EmitAs();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
        }
        // its number
        LDY #Ast.Ref
        LDA NextVar
        STA [Expr.x], Y
        INY
        LDA #0
        STA [Expr.x], Y
        LDY #Ast.A
        Expr.Field();
        STZ Expr.t0
        STZ Expr.t1
        LDY #Ast.Type
        LDA [Expr.x], Y
        LDX #0
        LDY NextVar
        Expr.AddVariable();
        INC NextVar
    }

    // return, with the method's result's type
    returnStatement()
    {
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        PHA
        LDY #Ast.A
        LDA [Expr.x], Y
        INY
        ORA [Expr.x], Y
        TAX
        PLA
        CMP #Types.Void
        if (Z)
        {
            CPX #0
            if (NZ) { LDA #(errNoValue % 256) LDY #(errNoValue / 256) Expr.fail(); }
            return;
        }
        CPX #0
        if (Z) { LDA #(errReturns % 256) LDY #(errReturns / 256) Expr.fail(); }
        PHA
        LDY #Ast.A
        Expr.Down();
        PLA
        EmitAs();
    }

    // C set if control can come out of the end of the statement ACC (Completes)
    completes()
    {
        LDA ZP.ACCL
        STA ZP.IDYL
        LDA ZP.ACCH
        STA ZP.IDYH
        LDA [ZP.IDY]
        CMP #Ast.SReturn
        if (Z) { CLC return; }
        CMP #Ast.SBlock
        if (Z)
        {
            LDY #Ast.A
            loop
            {
                LDA [ZP.IDY], Y
                STA ZP.ACCL
                INY
                LDA [ZP.IDY], Y
                STA ZP.ACCH
                ORA ZP.ACCL
                if (Z) { SEC return; }
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                completes();
                PLA
                STA ZP.IDYH
                PLA
                STA ZP.IDYL
                if (NC) { return; }
                LDY #Ast.Next
            }
        }
        CMP #Ast.SIf
        if (Z)
        {
            LDY #Ast.C
            LDA [ZP.IDY], Y
            INY
            ORA [ZP.IDY], Y
            if (Z) { SEC return; }
            LDY #Ast.C
            LDA [ZP.IDY], Y
            PHA
            INY
            LDA [ZP.IDY], Y
            PHA
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            completes();
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            if (C) { return; }
            completes();
            return;
        }
        CMP #Ast.SLoop
        if (Z) { Expr.NotYet(); }   // a loop's breaks: later
        CMP #Ast.SSwitch
        if (Z) { Expr.NotYet(); }   // later
        SEC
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
        // each argument as its parameter's type
        LDY #Ast.C
        Expr.Field();
        Expr.Signature();
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP2
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP3                 // the parameters: type, ref, name (4 bytes each)
        LDY #Ast.D
        Expr.Field();
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDY #1
            LDA [ZP.TOP2], Y
            if (NZ) { Expr.NotYet(); }  // ref arguments: later
            LDA ZP.TOP2
            PHA
            LDA ZP.TOP3
            PHA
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
            LDA [ZP.TOP2]
            EmitAs();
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
            PLA
            STA ZP.TOP3
            PLA
            STA ZP.TOP2
            CLC
            LDA ZP.TOP2
            ADC #4
            STA ZP.TOP2
            if (C) { INC ZP.TOP3 }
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

    // The expression x where the type A is expected (Emit): its type written on it (Ast.Type), and
    // its parts as the IDE's compiler emits them. A = its type.
    Emit()
    {
        STA Expr.expected
        PHA
        Expr.Infer();
        LDY #Ast.Type
        STA [Expr.x], Y
        PLA
        STA Expr.expected
        Expr.Fold();
        if (C)
        {
            // an integer where a float is wanted: its float's bits
            LDY #Ast.Type
            LDA [Expr.x], Y
            CMP #Types.Float
            if (Z)
            {
                LDA Expr.FType
                Types.IsNumeric();
                if (C) { Expr.ToFloat(); }
            }
            folded();
            typeOf();
            return;
        }
        Expr.KindOf();
        switch (A)
        {
            case Ast.XName:
            {
                bindName();
                typeOf();
                return;
            }
            case Ast.XIndex:
            {
                index();
                typeOf();
                return;
            }
            case Ast.XCast:
            {
                operandOnly();
                typeOf();
                return;
            }
            case Ast.XUnary:
            {
                operandOnly();
                typeOf();
                return;
            }
            case Ast.XCall:
            {
                Expr.ResolveCall();
                LDY #Decls2.OType
                LDA [ZP.IDX], Y
                CMP #Types.Void
                if (Z) { LDA #(Expr.errVoid % 256) LDY #(Expr.errVoid / 256) Expr.fail(); }
                call();
                typeOf();
                return;
            }
            case Ast.XBinary:
            {
                binary();
                typeOf();
                return;
            }
        }
        Expr.NotYet();
    }

    // the name x: what it names written on it (a variable's number, a global's declaration)
    bindName()
    {
        Expr.ResolveName();
        LDA Expr.NamedKind
        CMP #Expr.NGlobal
        if (Z)
        {
            LDY #Ast.Bind
            LDA #BGlobal
            STA [Expr.x], Y
            LDY #Ast.Ref
            LDA Expr.NamedL
            STA [Expr.x], Y
            INY
            LDA Expr.NamedH
            STA [Expr.x], Y
            return;
        }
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
    }

    // the name x as a target or an array: its type written on it too; A its type
    targetName()
    {
        LDA #Types.None
        STA Expr.expected
        Expr.Infer();
        LDY #Ast.Type
        STA [Expr.x], Y
        bindName();
        typeOf();
    }

    // an element x[i]: the target (a string, a list, an array variable), then the index
    index()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        Expr.KindOf();
        CMP #Ast.XName
        if (Z) { targetName(); }
        else
        {
            LDA #Types.None
            Emit();
        }
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.B
        Expr.Down();
        emitIndex();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
    }

    // the index x (EmitIndex): a uint where a uint is wanted; a byte, uint or int
    emitIndex()
    {
        LDA #Types.UInt
        STA Expr.expected
        Expr.Infer();
        Types.Kind();
        CMP #Types.KByte
        if (NZ)
        {
            CMP #Types.KUInt
            if (NZ)
            {
                CMP #Types.KInt
                if (NZ) { LDA #(errIndex % 256) LDY #(errIndex / 256) Expr.fail(); }
            }
        }
        LDA #Types.UInt
        Emit();
    }

    // x's operand (field A) where nothing is expected; x kept
    operandOnly()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        LDA #Types.None
        Emit();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
    }

    // A = x's type (as Emit wrote it)
    typeOf()
    {
        LDY #Ast.Type
        LDA [Expr.x], Y
    }

    // The expression x as the type A (EmitAs): its type must widen to A
    EmitAs()
    {
        PHA
        Emit();
        CMP #Types.Void
        if (Z) { LDA #(Expr.errVoid % 256) LDY #(Expr.errVoid / 256) Expr.fail(); }
        PHA
        TSX
        LDA 0x0102, X
        TAX
        PLA
        PHA
        Types.Widens();
        PLA
        if (NC) { LDA #(Expr.errConvert % 256) LDY #(Expr.errConvert / 256) Expr.fail(); }
        PLA
    }

    // The binary x (EmitBinary): its operands' types and the type it works in written on it
    // (C: left, right; D: work), then its operands as EmitBinary emits them
    binary()
    {
        Expr.Binary();
        LDY #Ast.C
        LDA Expr.BinLeft
        STA [Expr.x], Y
        INY
        LDA Expr.BinRight
        STA [Expr.x], Y
        LDY #Ast.D
        LDA Expr.BinWork
        STA [Expr.x], Y
        LDA Expr.BinOp
        CMP #Tokens.SAndAnd
        if (Z) { Condition(); return; }
        CMP #Tokens.SOrOr
        if (Z) { Condition(); return; }
        LDA Expr.BinWork
        CMP #Types.String
        if (Z)
        {
            LDA #Types.None
            LDX #Types.None
            operands();
            return;
        }
        LDA Expr.BinOp
        CMP #Tokens.SShiftLeft
        if (NZ) { CMP #Tokens.SShiftRight }
        if (Z)
        {
            LDY #Ast.C
            LDA [Expr.x], Y
            INY
            PHA
            LDA [Expr.x], Y
            TAX
            PLA
            operands();
            return;
        }
        LDY #Ast.D
        LDA [Expr.x], Y
        TAX
        ORA #0x80                   // (as: EmitAs)
        operands();
    }

    // the binary x's operands: the left where A is expected, the right where X is (bit 7 of A:
    // each EmitAs its type)
    operands()
    {
        PHX
        PHA
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        TSX
        LDA 0x0103, X
        operand();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.B
        Expr.Down();
        TSX
        LDA 0x0103, X
        AND #0x80
        ORA 0x0104, X
        operand();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        PLA
        PLA
    }

    operand()
    {
        CMP #Types.None
        if (Z) { Emit(); return; }
        BIT #0x80
        if (Z) { Emit(); return; }
        AND #0x7F
        EmitAs();
    }

    // The condition x (JumpIf): a bool; && and || each side a condition; a comparison its
    // operands in the type it works in
    Condition()
    {
        Expr.Fold();
        if (C)
        {
            LDA Expr.FType
            CMP #Types.Bool
            if (NZ) { LDA #(errCondition % 256) LDY #(errCondition / 256) Expr.fail(); }
            LDA #Types.Bool
            Emit();
            return;
        }
        Expr.KindOf();
        CMP #Ast.XUnary
        if (Z)
        {
            LDY #Ast.E
            LDA [Expr.x], Y
            AND #0x7F
            CMP #Tokens.SNot
            if (Z)
            {
                // !b: b a condition
                LDA #Types.Bool
                STA Expr.expected
                Expr.Infer();
                CMP #Types.Bool
                if (NZ) { LDA #(errCondition % 256) LDY #(errCondition / 256) Expr.fail(); }
                LDY #Ast.Type
                STA [Expr.x], Y
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.A
                Expr.Down();
                Condition();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                return;
            }
            LDA #Ast.XUnary
        }
        CMP #Ast.XBinary
        if (Z)
        {
            LDY #Ast.E
            LDA [Expr.x], Y
            AND #0x7F
            CMP #Tokens.SAndAnd
            if (NZ) { CMP #Tokens.SOrOr }
            if (Z)
            {
                LDA #Types.None
                STA Expr.expected
                Expr.Binary();
                LDY #Ast.Type
                STA [Expr.x], Y
                LDY #Ast.C
                LDA Expr.BinLeft
                STA [Expr.x], Y
                INY
                LDA Expr.BinRight
                STA [Expr.x], Y
                LDY #Ast.D
                LDA Expr.BinWork
                STA [Expr.x], Y
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.A
                Expr.Down();
                Condition();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                LDA Expr.xL
                PHA
                LDA Expr.xH
                PHA
                LDY #Ast.B
                Expr.Down();
                Condition();
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                return;
            }
        }
        LDA #Types.Bool
        EmitAs();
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

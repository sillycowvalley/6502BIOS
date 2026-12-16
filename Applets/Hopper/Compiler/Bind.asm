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
    const byte BMember   = 3;               // a record's member: Ref its slot
    const byte BBuiltin  = 4;               // Length or Count: Ref 0 Length, 1 Count
    const byte BList     = 5;               // a list call statement: Ref 0 Append, 1 Insert, 2 Remove, 3 Clear
    const byte BMethod   = 6;               // a method as a delegate's value: Ref its declaration
    const byte BCallI    = 7;
    const byte BEnumCast = 8;
    const byte BSetter   = 9;               // an assignment's target, a property's get call: Ref its set               // Type(value): a cast to an enum written as a call               // a call through a delegate value: Ref the delegate type's declaration

    const byte lineL = 0xDA;                // the line of the nodes hc2 makes
    const byte lineH = 0xDB;
    const byte k     = 0xDC;

    // the nodes being made (Through, ListCall, Foreach), by number
    const byte[] madeL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] madeH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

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
    const string errNoSet     = "the property has no set";
    const string errIndex     = "an index is a uint or an int";
    const string errArray     = "only an array variable can be indexed (for now)";
    const string errValueList = "a value parameter's list may not be changed";
    const string errListArgs  = "the list change takes other arguments";
    const string errForeach   = "foreach does not take this";
    const string errValueRec  = "a value parameter's record may not be changed";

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
        LDA Pass.debugIt
        if (NZ) { names(); }
        LDA Expr.MethodL
        STA ZP.ACCL
        LDA Expr.MethodH
        STA ZP.ACCH
        HstOut.Method();            // the tree into name.hst
    }

    // -g: the variables' names after the trees, the body (TOP0/1) pointing at them (its D): their
    // count, then each by its number: its length (0: hidden) and its letters. None without a page
    // of room, or past 200 bytes.
    names()
    {
        SEC                         // a page's room at least (at most 200 bytes and a name)
        LDA Ast.limitH
        SBC Ast.freeH
        CMP #2
        if (NC) { return; }
        LDA Ast.freeL
        STA ZP.IDYL
        LDA Ast.freeH
        STA ZP.IDYH
        LDY #0
        LDA NextVar
        STA [ZP.IDY], Y
        INY
        STY n                       // the bytes so far
        LDX #0
        loop
        {
            CPX NextVar
            if (Z) { break; }
            CPX #64
            if (Z) { break; }
            PHX
            LDA Expr.NamesH, X
            CMP #0xFF
            if (Z) { LDA #0 LDY n STA [ZP.IDY], Y INC n }
            else
            {
                STA ZP.ACCH
                LDA Expr.NamesL, X
                STA ZP.ACCL
                Decls2.NameAt();    // IDX its length, then its letters
                LDA [ZP.IDX]
                TAX
                INX                 // with the length
                LDY #0
                loop
                {
                    LDA [ZP.IDX], Y
                    PHY
                    LDY n
                    STA [ZP.IDY], Y
                    INC n
                    PLY
                    INY
                    DEX
                    if (Z) { break; }
                }
            }
            PLX
            INX
            LDA n
            CMP #200                // (a byte's worth, past the limit check below)
            if (C) { return; }
        }
        CLC
        LDA ZP.IDYL
        ADC n
        STA Ast.freeL
        LDA ZP.IDYH
        ADC #0
        STA Ast.freeH
        LDY #Ast.D
        LDA ZP.IDYL
        STA [ZP.TOP0], Y
        INY
        LDA ZP.IDYH
        STA [ZP.TOP0], Y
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
            case Ast.SSeq:
            {
                seq();
                return;
            }
            case Ast.SRelease:
            {
                return;             // (its hidden local's number in Ref already)
            }
            case Ast.SForeach:
            {
                foreachStatement();
                return;
            }
            case Ast.SSwitch:
            {
                switchStatement();
                return;
            }
        }
        Expr.NotYet();
    }

    // ---- the nodes hc2 makes ----

    // made X = a new node of kind A (on the line lineL/H)
    make()
    {
        PHX
        PHA
        LDA lineL
        STA ZP.TOP0
        LDA lineH
        STA ZP.TOP1
        PLA
        Ast.New();
        if (NC) { Pass.OutOfMemory(); }
        PLX
        LDA Ast.NodeL
        STA madeL, X
        LDA Ast.NodeH
        STA madeH, X
    }

    // IDY = made X
    madeAt()
    {
        LDA madeL, X
        STA ZP.IDYL
        LDA madeH, X
        STA ZP.IDYH
    }

    // field Y of made X = made A
    setMade()
    {
        PHY
        TAY
        LDA madeL, Y
        STA ZP.TOP2
        LDA madeH, Y
        STA ZP.TOP3
        PLY
        setField();
    }

    // field Y of made X = TOP2/3
    setField()
    {
        PHY
        madeAt();
        PLY
        LDA ZP.TOP2
        STA [ZP.IDY], Y
        INY
        LDA ZP.TOP3
        STA [ZP.IDY], Y
    }

    // field Y of made X = field A of x (a node of the statement's)
    setFromX()
    {
        PHY
        TAY
        LDA [Expr.x], Y
        STA ZP.TOP2
        INY
        LDA [Expr.x], Y
        STA ZP.TOP3
        PLY
        setField();
    }

    // made X = a name node for the hidden local NextVar + A (its name 0xFF00 + its number)
    hiddenName()
    {
        CLC
        ADC NextVar
        PHA
        LDA #Ast.XName
        make();
        PLA
        STA ZP.TOP2
        LDA #0xFF
        STA ZP.TOP3
        LDY #Ast.A
        setField();
    }

    // the line of x, for the nodes made
    lineOfX()
    {
        LDY #Ast.Line
        LDA [Expr.x], Y
        STA lineL
        INY
        LDA [Expr.x], Y
        STA lineH
    }

    // x (a statement) becomes a sequence of the statements from made X (Next linked), then bound
    becomeSeq()
    {
        LDA #Ast.SSeq
        STA [Expr.x]
        LDA madeL, X
        STA ZP.TOP2
        LDA madeH, X
        STA ZP.TOP3
        LDY #Ast.A
        LDA ZP.TOP2
        STA [Expr.x], Y
        INY
        LDA ZP.TOP3
        STA [Expr.x], Y
        seq();
    }

    // the statements of the sequence x, in order, in the scope as it is
    seq()
    {
        LDY #Ast.A
        Expr.Field();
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
    }

    // Through: the value made 0 (inner) into a hidden local, the change made 1 (a statement using
    // the hidden local's name), inner = the hidden local, the hidden local let go: x becomes
    // these, then they are bound
    through()
    {
        // the hidden local: its type the inner's
        LDX #0
        madeAt();
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.IDYL
        STA Expr.xL
        LDA ZP.IDYH
        STA Expr.xH
        LDA #Types.None
        STA Expr.expected
        Expr.Infer();
        STA k
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDA #Ast.SLocal
        LDX #2
        make();                     // 2: the local
        madeAt();
        LDY #Ast.Type
        LDA k
        STA [ZP.IDY], Y
        LDY #Ast.A
        LDA NextVar
        STA [ZP.IDY], Y
        INY
        LDA #0xFF
        STA [ZP.IDY], Y
        LDX #2
        LDA #0
        LDY #Ast.C
        setMade();                  // its value: inner
        LDA #Ast.SAssign
        LDX #3
        make();                     // 3: inner = the hidden local
        LDX #3
        LDA #0
        LDY #Ast.A
        setMade();
        LDA #0
        LDX #4
        hiddenName();               // 4
        LDX #3
        LDA #4
        LDY #Ast.B
        setMade();
        LDX #3
        madeAt();
        LDY #Ast.E
        LDA #(Tokens.TSymbol + Tokens.SAssign)
        STA [ZP.IDY], Y
        LDA #Ast.SRelease
        LDX #5
        make();                     // 5: let it go (its number in Ref)
        LDX #5
        madeAt();
        LDY #Ast.Ref
        LDA NextVar
        STA [ZP.IDY], Y
        // the order: 2, 1, 3, 5
        LDX #2
        LDA #1
        LDY #Ast.Next
        setMade();
        LDX #1
        LDA #3
        LDY #Ast.Next
        setMade();
        LDX #3
        LDA #5
        LDY #Ast.Next
        setMade();
        LDX #2
        becomeSeq();
    }

    // made 1 = an assignment like x's, its target field A of made 7 (a new target over the hidden
    // local, made by the caller), the value and the operator x's
    changeAssign()
    {
        LDA #Ast.SAssign
        LDX #1
        make();
        LDX #1
        LDA #7
        LDY #Ast.A
        setMade();
        LDX #1
        LDA #Ast.B
        LDY #Ast.B
        setFromX();
        LDY #Ast.E
        LDA [Expr.x], Y
        PHA
        LDX #1
        madeAt();
        PLA
        LDY #Ast.E
        STA [ZP.IDY], Y
    }

    // made 7 = a node of kind A like the target T (TOP0/1) but over the hidden local: its field A
    // the hidden local's name, its field B T's
    overHidden()
    {
        PHA
        LDY #Ast.B
        LDA [ZP.TOP0], Y
        STA k
        INY
        LDA [ZP.TOP0], Y
        TAX
        PLA
        PHX
        LDX k
        PHX                         // T's field B
        LDX #7
        make();
        LDA #0
        LDX #8
        hiddenName();
        LDX #7
        LDA #8
        LDY #Ast.A
        setMade();
        PLA
        STA ZP.TOP2
        PLA
        STA ZP.TOP3
        LDX #7
        LDY #Ast.B
        setField();
    }

    // C set if the node TOP0/1 is a name of a variable (not a ref) or a global (IsRecordVariable)
    isRecordVariable()
    {
        LDA [ZP.TOP0]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP0
        STA Expr.xL
        LDA ZP.TOP1
        STA Expr.xH
        Expr.ResolveName();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        LDA Expr.NamedKind
        CMP #Expr.NGlobal
        if (Z) { SEC return; }
        CMP #Expr.NVariable
        if (NZ) { CLC return; }
        LDX Expr.NamedL
        Expr.VarAt();
        LDY #Expr.VRef
        LDA [Expr.q], Y
        if (NZ) { CLC return; }
        SEC
    }

    // A = the type of the node TOP0/1 where nothing is expected; x kept
    typeOfNode()
    {
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP0
        STA Expr.xL
        LDA ZP.TOP1
        STA Expr.xH
        LDA #Types.None
        STA Expr.expected
        Expr.Infer();
        TAX
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        TXA
    }

    // foreach (name in collection) body (Foreach): x becomes
    //   for (each = collection, index = 0, count = each's Count, name (no default);
    //        index < count; index++) { name = each[index]; body }
    //   let each go
    foreachStatement()
    {
        lineOfX();
        LDY #Ast.C
        LDA [Expr.x], Y
        STA ZP.TOP0
        INY
        LDA [Expr.x], Y
        STA ZP.TOP1
        typeOfNode();
        STA k                       // the collection's type
        Types.Kind();
        CMP #Types.KString
        if (Z) { LDA #Types.Char }
        else
        {
            CMP #Types.KArray
            if (NZ)
            {
                CMP #Types.KList
                if (NZ) { LDA #(errForeach % 256) LDY #(errForeach / 256) Expr.fail(); }
            }
            LDA k
            Types.Element();
        }
        PHA                         // the element's type
        // 0: each = collection
        LDA #Ast.SLocal
        LDX #0
        make();
        madeAt();
        LDY #Ast.Type
        LDA k
        STA [ZP.IDY], Y
        LDY #Ast.A
        LDA NextVar
        STA [ZP.IDY], Y
        INY
        LDA #0xFF
        STA [ZP.IDY], Y
        LDX #0
        LDA #Ast.C
        LDY #Ast.C
        setFromX();
        // 1: index = 0
        LDA #Ast.SLocal
        LDX #1
        make();
        madeAt();
        LDY #Ast.Type
        LDA #Types.UInt
        STA [ZP.IDY], Y
        LDY #Ast.A
        LDA NextVar
        CLC
        ADC #1
        STA [ZP.IDY], Y
        INY
        LDA #0xFF
        STA [ZP.IDY], Y
        LDA #Ast.XInt
        LDX #9
        make();                     // 9: 0
        LDX #1
        LDA #9
        LDY #Ast.C
        setMade();
        // 2: count = each's Length or Count
        LDA #Ast.SLocal
        LDX #2
        make();
        madeAt();
        LDY #Ast.Type
        LDA #Types.UInt
        STA [ZP.IDY], Y
        LDY #Ast.A
        LDA NextVar
        CLC
        ADC #2
        STA [ZP.IDY], Y
        INY
        LDA #0xFF
        STA [ZP.IDY], Y
        LDA #Ast.XCount
        LDX #10
        make();                     // 10
        LDA #0
        LDX #11
        hiddenName();               // 11: each
        LDX #10
        LDA #11
        LDY #Ast.A
        setMade();
        LDX #2
        LDA #10
        LDY #Ast.C
        setMade();
        // 3: name, no default
        LDA #Ast.SLocal
        LDX #3
        make();
        madeAt();
        PLA
        PHA
        LDY #Ast.Type
        STA [ZP.IDY], Y
        LDY #Ast.E
        LDA #1
        STA [ZP.IDY], Y
        LDX #3
        LDA #Ast.A
        LDY #Ast.A
        setFromX();
        // the init: 0, 1, 2, 3 in a sequence (12)
        LDX #0
        LDA #1
        LDY #Ast.Next
        setMade();
        LDX #1
        LDA #2
        LDY #Ast.Next
        setMade();
        LDX #2
        LDA #3
        LDY #Ast.Next
        setMade();
        LDA #Ast.SSeq
        LDX #12
        make();
        LDX #12
        LDA #0
        LDY #Ast.A
        setMade();
        // the body (13): name = each[index] (4), then x's body
        LDA #Ast.SAssign
        LDX #4
        make();
        madeAt();
        LDY #Ast.E
        LDA #(Tokens.TSymbol + Tokens.SAssign)
        STA [ZP.IDY], Y
        LDA #Ast.XName
        LDX #5
        make();                     // 5: name
        LDX #5
        LDA #Ast.A
        LDY #Ast.A
        setFromX();
        LDX #4
        LDA #5
        LDY #Ast.A
        setMade();
        LDA #Ast.XIndex
        LDX #6
        make();                     // 6: each[index]
        LDA #0
        LDX #7
        hiddenName();
        LDX #6
        LDA #7
        LDY #Ast.A
        setMade();
        LDA #1
        LDX #8
        hiddenName();
        LDX #6
        LDA #8
        LDY #Ast.B
        setMade();
        LDX #4
        LDA #6
        LDY #Ast.B
        setMade();
        LDX #4
        LDA #Ast.B
        LDY #Ast.Next
        setFromX();                 // then the body
        LDA #Ast.SSeq
        LDX #13
        make();
        LDX #13
        LDA #4
        LDY #Ast.A
        setMade();
        // the condition (14): index < count
        LDA #Ast.XBinary
        LDX #14
        make();
        madeAt();
        LDY #Ast.E
        LDA #Tokens.SLess
        STA [ZP.IDY], Y
        LDA #1
        LDX #7
        hiddenName();
        LDX #14
        LDA #7
        LDY #Ast.A
        setMade();
        LDA #2
        LDX #8
        hiddenName();
        LDX #14
        LDA #8
        LDY #Ast.B
        setMade();
        // the step (15): index++
        LDA #Ast.SIncDec
        LDX #15
        make();
        madeAt();
        LDY #Ast.E
        LDA #1
        STA [ZP.IDY], Y
        LDY #Ast.Line               // line 0: no place of its own (the IDE's INCLU keeps the body's)
        LDA #0
        STA [ZP.IDY], Y
        INY
        STA [ZP.IDY], Y
        LDA #1
        LDX #7
        hiddenName();
        LDX #15
        LDA #7
        LDY #Ast.A
        setMade();
        // the for (0 again: the made 0 is in the init already)
        LDA #Ast.SFor
        LDX #9
        make();
        LDX #9
        LDA #14
        LDY #Ast.A
        setMade();
        LDX #9
        LDA #13
        LDY #Ast.B
        setMade();
        LDX #9
        LDA #12
        LDY #Ast.C
        setMade();
        LDX #9
        LDA #15
        LDY #Ast.D
        setMade();
        // let each go (10: its number in Ref)
        LDA #Ast.SRelease
        LDX #10
        make();
        LDX #10
        madeAt();
        LDY #Ast.Ref
        LDA NextVar
        STA [ZP.IDY], Y
        LDX #9
        LDA #10
        LDY #Ast.Next
        setMade();
        PLA
        LDX #9
        becomeSeq();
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

    const string errSwitch = "a switch does not take this";
    const string errLabel  = "a case label is a constant of the switch's type";
    const string errRange  = "a range is for byte and char switches";

    // switch (value) { case labels: body ... default: body } (Switch): the value's type on x
    // (Type), its hidden local's number (Ref); each label a constant of that type (its Fold,
    // Value and Type written); each body a block
    switchStatement()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDY #Ast.A
        Expr.Down();
        LDA #Types.None
        Emit();                     // A its type
        PHA
        Types.Kind();
        CMP #Types.KArray
        if (Z) { LDA #(errSwitch % 256) LDY #(errSwitch / 256) Expr.fail(); }
        CMP #Types.KVoid
        if (Z) { LDA #(errSwitch % 256) LDY #(errSwitch / 256) Expr.fail(); }
        PLA
        TAX
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        TXA
        LDY #Ast.Type
        STA [Expr.x], Y
        // the hidden local (a name no one writes)
        LDY #Ast.Ref
        LDA NextVar
        STA [Expr.x], Y
        INY
        LDA #0
        STA [Expr.x], Y
        LDA NextVar
        STA ZP.ACCL
        LDA #0xFF
        STA ZP.ACCH
        STZ Expr.t0
        STZ Expr.t1
        LDY #Ast.Type
        LDA [Expr.x], Y
        LDX #0
        LDY NextVar
        Expr.AddVariable();
        INC NextVar
        // each case: its labels, then its body
        LDY #Ast.B
        LDA [Expr.x], Y
        STA ZP.TOP0
        INY
        LDA [Expr.x], Y
        STA ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDY #Ast.A
            LDA [ZP.TOP0], Y
            STA ZP.TOP2
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP3             // the first label
            loop
            {
                LDA ZP.TOP2
                ORA ZP.TOP3
                if (Z) { break; }
                LDA ZP.TOP2
                PHA
                LDA ZP.TOP3
                PHA
                LDY #Ast.A
                caseConstant();
                TSX
                LDA 0x0102, X
                STA ZP.TOP2
                LDA 0x0101, X
                STA ZP.TOP3
                LDY #Ast.B
                LDA [ZP.TOP2], Y
                INY
                ORA [ZP.TOP2], Y
                if (NZ)
                {
                    LDY #Ast.Type
                    LDA [Expr.x], Y
                    CMP #Types.Byte
                    if (NZ)
                    {
                        CMP #Types.Char
                        if (NZ) { LDA #(errRange % 256) LDY #(errRange / 256) Expr.fail(); }
                    }
                    LDY #Ast.B
                    caseConstant();
                }
                PLA
                STA ZP.TOP3
                PLA
                STA ZP.TOP2
                LDY #Ast.Next
                LDA [ZP.TOP2], Y
                TAX
                INY
                LDA [ZP.TOP2], Y
                STA ZP.TOP3
                STX ZP.TOP2
            }
            TSX
            LDA 0x0102, X
            STA ZP.IDYL
            LDA 0x0101, X
            STA ZP.IDYH
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            Block();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        LDY #Ast.C
        Expr.Field();
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ) { Block(); }
    }

    // the label TOP2/3's field Y: a constant of the switch x's type (CaseConstant), written on it
    caseConstant()
    {
        LDA [ZP.TOP2], Y
        PHA
        INY
        LDA [ZP.TOP2], Y
        PHA
        LDY #Ast.Type
        LDA [Expr.x], Y
        PHA                         // the switch's type
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        TSX
        LDA 0x0105, X
        STA Expr.xL
        LDA 0x0104, X
        STA Expr.xH
        Expr.Fold();
        if (NC) { badLabel(); }
        TSX
        LDA 0x0103, X
        STA Expr.expected
        Expr.typeOfConstant();      // ft
        PHA
        TSX
        LDA 0x0104, X
        TAX
        PLA
        Types.Widens();
        if (NC) { badLabel(); }
        TSX
        LDA 0x0103, X
        Types.IsNumeric();
        if (C)
        {
            LDA Expr.FValue0
            STA ZP.NEXT0
            LDA Expr.FValue1
            STA ZP.NEXT1
            LDA Expr.FValue2
            STA ZP.NEXT2
            LDA Expr.FValue3
            STA ZP.NEXT3
            TSX
            LDA 0x0103, X
            Types.Holds();
            if (NC) { badLabel(); }
        }
        // written as the switch's type (a float's bits for a number)
        TSX
        LDA 0x0103, X
        LDY #Ast.Type
        STA [Expr.x], Y
        CMP #Types.Float
        if (Z)
        {
            LDA Expr.FType
            Types.IsNumeric();
            if (C) { Expr.ToFloat(); }
        }
        folded();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        PLA
        PLA
        PLA
    }

    badLabel()
    {
        LDA #(errLabel % 256)
        LDY #(errLabel / 256)
        Expr.fail();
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
            Expr.ResolveName();         // a property's name becomes its get's call (assign's)
            LDA Expr.NamedKind
            CMP #Expr.NProperty
            if (NZ) { targetName(); }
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
        // now target += 1 or target -= 1
        LDY #Ast.E
        LDA [Expr.x], Y
        if (NZ) { LDA #(Tokens.TSymbol + Tokens.SPlusEq) } else { LDA #(Tokens.TSymbol + Tokens.SMinusEq) }
        STA [Expr.x], Y
        LDA #Ast.SAssign
        STA [Expr.x]
        assign();
    }

    // target = value, target op= value (Assign): a variable, a global, an array variable's
    // element; the target's type written on the statement
    assign()
    {
        lineOfX();
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.TOP0
        INY
        LDA [Expr.x], Y
        STA ZP.TOP1                 // the target
        LDA [ZP.TOP0]
        CMP #Ast.XMember
        if (Z)
        {
            // holder.name, the holder a record that is not a variable: through a hidden local
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDY #Ast.A
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0             // the holder
            unitHolder();           // Unit.name: not a record's member
            if (C) { LDA #Types.None } else { typeOfNode(); }
            Types.Kind();
            CMP #Types.KRecord
            if (Z)
            {
                isRecordVariable();
                if (NC)
                {
                    LDX #0
                    LDA ZP.TOP0
                    STA madeL, X
                    LDA ZP.TOP1
                    STA madeH, X
                    PLA
                    STA ZP.TOP1
                    PLA
                    STA ZP.TOP0
                    LDA #Ast.XMember
                    overHidden();
                    changeAssign();
                    through();
                    return;
                }
            }
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
        }
        LDA [ZP.TOP0]
        CMP #Ast.XIndex
        if (Z)
        {
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDY #Ast.A
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0             // the indexed
            typeOfNode();
            STA k
            Types.Kind();
            CMP #Types.KList
            if (Z)
            {
                isRecordVariable();
                if (C)
                {
                    PLA
                    STA ZP.TOP1
                    PLA
                    STA ZP.TOP0     // the target
                    listStore();
                    return;
                }
                throughIndex();
                return;
            }
            LDA k
            Types.Kind();
            CMP #Types.KArray
            if (Z)
            {
                LDA [ZP.TOP0]
                CMP #Ast.XMember
                if (Z)
                {
                    // a record's array member: through a hidden local
                    LDA ZP.TOP0
                    PHA
                    LDA ZP.TOP1
                    PHA
                    LDY #Ast.A
                    LDA [ZP.TOP0], Y
                    TAX
                    INY
                    LDA [ZP.TOP0], Y
                    STA ZP.TOP1
                    STX ZP.TOP0
                    typeOfNode();
                    TAX
                    PLA
                    STA ZP.TOP1
                    PLA
                    STA ZP.TOP0
                    TXA
                    Types.Kind();
                    CMP #Types.KRecord
                    if (Z) { throughIndex(); return; }
                }
            }
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
        }
        LDA [ZP.TOP0]
        CMP #Ast.XMember
        if (Z) { memberTarget(); return; }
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
            CMP #Ast.XCall
            if (Z) { LDA #Expr.NProperty STA Expr.NamedKind }    // ++ made it a get's call
            else
            {
                CMP #Ast.XName
                if (NZ) { Expr.NotYet(); }  // a member: later
                Expr.ResolveName();
            }
            LDA Expr.NamedKind
            CMP #Expr.NProperty
            if (Z)
            {
                // a property (the name made its get's call): its set
                PLA
                STA Expr.xH
                PLA
                STA Expr.xL
                propertyAssign();
                return;
            }
            targetName();
            STA ZP.TOP0
        }
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDA ZP.TOP0
        assignValue();
    }

    // the statement x's target has the type A (written on x): its value as that type (=), or
    // operated on (op=)
    assignValue()
    {
        LDY #Ast.Type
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

    // indexed[i] op= value, the indexed (TOP0/1, on the stack too: the target under it) not a
    // variable: through a hidden local
    throughIndex()
    {
        LDX #0
        LDA ZP.TOP0
        STA madeL, X
        LDA ZP.TOP1
        STA madeH, X
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0                 // the target
        LDA #Ast.XIndex
        overHidden();
        changeAssign();
        through();
    }

    // holder.name op= value: a record variable's member (RSETL, RSETG), or Unit.global
    memberTarget()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP0
        STA Expr.xL
        LDA ZP.TOP1
        STA Expr.xH
        LDA #Types.None
        STA Expr.expected
        Expr.Infer();
        LDY #Ast.Type
        STA [Expr.x], Y
        PHA
        LDA [Expr.x]
        CMP #Ast.XCall
        if (Z)
        {
            // Unit.Property (the member made its get's call): its set
            PLA
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
            propertyAssign();
            return;
        }
        Expr.ResolveMember();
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
        }
        else
        {
            CMP #Expr.NMember
            if (NZ) { LDA #(errAssign % 256) LDY #(errAssign / 256) Expr.fail(); }
            LDY #Ast.Bind
            LDA #BMember
            STA [Expr.x], Y
            LDY #Ast.Ref
            LDA Expr.NamedL
            STA [Expr.x], Y
            INY
            LDA #0
            STA [Expr.x], Y
            // the holder: a variable (not a value parameter) or a global
            LDY #Ast.A
            Expr.Down();
            Expr.KindOf();
            CMP #Ast.XName
            if (NZ) { LDA #(errAssign % 256) LDY #(errAssign / 256) Expr.fail(); }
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
                    LDY #Expr.VParam
                    LDA [Expr.q], Y
                    if (NZ) { LDA #(errValueRec % 256) LDY #(errValueRec / 256) Expr.fail(); }
                }
            }
        }
        PLA
        TAX
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        TXA
        assignValue();
    }

    // C set if the holder TOP0/1 is a unit's name (Unit.name); TOP0/1 kept
    unitHolder()
    {
        LDA [ZP.TOP0]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.A
        LDA [ZP.TOP0], Y
        STA ZP.ACCL
        INY
        LDA [ZP.TOP0], Y
        STA ZP.ACCH
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        Expr.IsUnitName();
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
    }

    // the statement x's target is a property's get call (the IDE's PropertyNamed): its set found
    // (or the error) and written on the target (BSetter, Ref); op= binds the get's call as the
    // value it starts from; then the value, as assignValue does; the set reached
    propertyAssign()
    {
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.TOP0
        INY
        LDA [Expr.x], Y
        STA ZP.TOP1                 // the target
        LDY #Ast.C
        LDA [ZP.TOP0], Y
        STA ZP.ACCL
        INY
        LDA [ZP.TOP0], Y
        STA ZP.ACCH                 // its get
        Expr.Signature();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        PHA                         // the property's type
        setterOf();
        LDY #Ast.Bind
        LDA #BSetter
        STA [ZP.TOP0], Y
        LDY #Ast.Ref
        LDA ZP.ACCL
        STA [ZP.TOP0], Y
        INY
        LDA ZP.ACCH
        STA [ZP.TOP0], Y
        PLA
        TAX                         // the type
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA                         // the set, to reach at the end
        TXA
        PHA
        LDY #Ast.E
        LDA [Expr.x], Y
        CMP #(Tokens.TSymbol + Tokens.SAssign)
        if (NZ)
        {
            // op=: the get's call, the value it starts from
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
        PLA                         // the type
        assignValue();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        reach();
    }

    // ACC = the set beside the property ACC (a method of its unit, of its name, FSetter); or the error
    setterOf()
    {
        Decls2.InfoOf();
        LDY #Decls2.OName
        LDA [ZP.IDX], Y
        STA Expr.t2
        INY
        LDA [ZP.IDX], Y
        STA Expr.t3
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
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
            if (Z) { LDA #(errNoSet % 256) LDY #(errNoSet / 256) Expr.fail(); }
            Decls2.InfoOf();
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                LDY #Decls2.OName
                LDA [ZP.IDX], Y
                CMP Expr.t2
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP Expr.t3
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
                        AND #Decls.FSetter
                        if (NZ) { return; }
                    }
                }
            }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            LDA ZP.TOP2
            if (Z) { DEC ZP.TOP3 }
            DEC ZP.TOP2
        }
    }

    // a list variable's element (the target TOP0/1): the list's reference, the index, the value
    // (op=: the element, operated on), LSET
    listStore()
    {
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP0
        STA Expr.xL
        LDA ZP.TOP1
        STA Expr.xH
        LDY #Ast.A
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        Expr.Down();
        listReference();            // A the list's type
        Types.Element();
        STA k
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDA k
        PHA
        LDY #Ast.B
        Expr.Down();
        emitIndex();
        PLA
        STA k
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        LDY #Ast.E
        LDA [Expr.x], Y
        CMP #(Tokens.TSymbol + Tokens.SAssign)
        if (NZ)
        {
            // op=: the element as a value first
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            LDA k
            PHA
            LDY #Ast.A
            Expr.Down();
            LDA #Types.None
            Emit();
            PLA
            STA k
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
        }
        LDA k
        assignValue();
    }

    // the list x (a name) changed: a variable not a value parameter, or a global; A its type
    listReference()
    {
        Expr.KindOf();
        CMP #Ast.XName
        if (NZ) { LDA #(errAssign % 256) LDY #(errAssign / 256) Expr.fail(); }
        targetName();
        PHA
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
                LDY #Expr.VParam
                LDA [Expr.q], Y
                if (NZ) { LDA #(errValueList % 256) LDY #(errValueList / 256) Expr.fail(); }
            }
        }
        PLA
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
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ)
        {
            LDA Expr.CurUnit
            Expr.TypeOf();
            LDY #Ast.Type
            STA [Expr.x], Y
        }
        LDY #Ast.C
        LDA [Expr.x], Y
        INY
        ORA [Expr.x], Y
        if (Z)
        {
            // no value: a record's default (RNEW or its constructor) makes it used
            LDY #Ast.E
            LDA [Expr.x], Y
            if (Z)
            {
                LDY #Ast.Type
                LDA [Expr.x], Y
                MarkUsed();
            }
        }
        else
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

    // a record type A given its default: used (its descriptor in the program), and so is each
    // record its members hold (its constructor makes them); anything else nothing
    MarkUsed()
    {
        PHA
        Types.Kind();
        CMP #Types.KRecord
        if (NZ) { PLA return; }
        PLA
        Types.Extra();
        STX ZP.ACCL
        STY ZP.ACCH
        Expr.MembersOf();           // IDX its information
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FUsed
        if (NZ) { return; }
        LDA [ZP.IDX], Y
        ORA #Decls2.FUsed
        STA [ZP.IDX], Y
        LDY #(Decls2.OValue + 1)
        LDA [ZP.IDX], Y
        STA k                       // the members
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP1
        loop
        {
            LDA k
            if (Z) { break; }
            LDA k
            PHA
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDA [ZP.TOP0]
            MarkUsed();
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            PLA
            STA k
            CLC
            LDA ZP.TOP0
            ADC #4
            STA ZP.TOP0
            if (C) { INC ZP.TOP1 }
            DEC k
        }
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
        if (Z)
        {
            // a loop completes only if a break leaves it
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            breaks();
            return;
        }
        CMP #Ast.SSwitch
        if (Z)
        {
            // no default, a case that completes, or the default completes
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
            PHA                     // the default
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.TOP0
            INY
            LDA [ZP.IDY], Y
            STA ZP.TOP1             // the first case
            loop
            {
                LDA ZP.TOP0
                ORA ZP.TOP1
                if (Z) { break; }
                LDA ZP.TOP0
                PHA
                LDA ZP.TOP1
                PHA
                LDY #Ast.B
                LDA [ZP.TOP0], Y
                STA ZP.ACCL
                INY
                LDA [ZP.TOP0], Y
                STA ZP.ACCH
                completes();
                PLA
                STA ZP.TOP1
                PLA
                STA ZP.TOP0
                if (C) { PLA PLA SEC return; }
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
            completes();
            return;
        }
        SEC
    }

    // C set if a break in the statement ACC leaves the loop around it (Breaks)
    breaks()
    {
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { CLC return; }
        LDA ZP.ACCL
        STA ZP.IDYL
        LDA ZP.ACCH
        STA ZP.IDYH
        LDA [ZP.IDY]
        CMP #Ast.SBreak
        if (Z) { SEC return; }
        CMP #Ast.SIf
        if (Z)
        {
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
            breaks();
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            if (C) { return; }
            breaks();
            return;
        }
        CMP #Ast.SBlock
        if (Z) { LDY #Ast.A breaksInList(); return; }
        CMP #Ast.SSwitch
        if (Z)
        {
            LDY #Ast.C
            LDA [ZP.IDY], Y
            PHA
            INY
            LDA [ZP.IDY], Y
            PHA                     // the default
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.TOP0
            INY
            LDA [ZP.IDY], Y
            STA ZP.TOP1
            loop
            {
                LDA ZP.TOP0
                ORA ZP.TOP1
                if (Z) { break; }
                LDA ZP.TOP0
                PHA
                LDA ZP.TOP1
                PHA
                LDY #Ast.B
                LDA [ZP.TOP0], Y
                STA ZP.ACCL
                INY
                LDA [ZP.TOP0], Y
                STA ZP.ACCH
                breaks();
                PLA
                STA ZP.TOP1
                PLA
                STA ZP.TOP0
                if (C) { PLA PLA SEC return; }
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
            breaks();
            return;
        }
        CLC
    }

    // C set if any statement in the list at field Y of IDY breaks
    breaksInList()
    {
        LDA [ZP.IDY], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDY], Y
        STA ZP.ACCH
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { CLC return; }
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            breaks();
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            if (C) { return; }
            LDY #Ast.Next
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
        }
    }

    // a call as a statement: a list's change and a delegate's call later; a method answering a
    // value is an error
    callStatement()
    {
        listCall();
        if (C) { return; }
        LDY #Ast.A
        Expr.Down();                // x = the call
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.IDXL
        INY
        LDA [Expr.x], Y
        STA ZP.IDXH
        Expr.DelegateCallee();
        if (C)
        {
            delegateCall();
            CMP #Types.Void
            if (NZ) { LDA #(errAnswers % 256) LDY #(errAnswers / 256) Expr.fail(); }
            return;
        }
        Expr.ResolveCall();         // IDX its record
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        CMP #Types.Void
        if (NZ) { LDA #(errAnswers % 256) LDY #(errAnswers / 256) Expr.fail(); }
        call();
    }

    const byte[] nAppend = { 6, 'A', 'p', 'p', 'e', 'n', 'd' };
    const byte[] nInsert = { 6, 'I', 'n', 's', 'e', 'r', 't' };
    const byte[] nRemove = { 6, 'R', 'e', 'm', 'o', 'v', 'e' };
    const byte[] nClear  = { 5, 'C', 'l', 'e', 'a', 'r' };
    const uint[] listChanges = { nAppend, nInsert, nRemove, nClear };
    const byte[] listCounts  = { 1, 2, 1, 0 };

    // C set if the call statement x is list.Append(v), Insert(i, v), Remove(i) or Clear(): bound
    // (Bind BList, Ref which); a list that is not a variable through a hidden local (ListCall)
    listCall()
    {
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.IDYL
        INY
        LDA [Expr.x], Y
        STA ZP.IDYH                 // the call
        LDY #Ast.A
        LDA [ZP.IDY], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP1                 // the callee
        LDA [ZP.TOP0]
        CMP #Ast.XMember
        if (NZ) { CLC return; }
        // its name one of the four
        LDX #0
        loop
        {
            CPX #8
            if (Z) { CLC return; }
            LDA listChanges, X
            STA Expr.qL
            LDA listChanges+1, X
            STA Expr.qH
            LDY #Ast.B
            LDA [ZP.TOP0], Y
            STA ZP.ACCL
            INY
            LDA [ZP.TOP0], Y
            STA ZP.ACCH
            PHX
            Expr.nameIs();
            PLX
            if (C) { break; }
            INX
            INX
        }
        TXA
        LSR A
        STA k                       // which
        // on a list
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        LDY #Ast.A
        LDA [ZP.TOP0], Y
        TAX
        INY
        LDA [ZP.TOP0], Y
        STA ZP.TOP1
        STX ZP.TOP0                 // the list
        LDA k
        PHA
        typeOfNode();
        TAX
        PLA
        STA k
        TXA
        Types.Kind();
        CMP #Types.KList
        if (NZ) { PLA PLA CLC return; }
        lineOfX();
        LDA k
        PHA
        isRecordVariable();
        PLA
        STA k
        if (NC)
        {
            // through a hidden local: made 1 the same call on it
            LDX #0
            LDA ZP.TOP0
            STA madeL, X
            LDA ZP.TOP1
            STA madeH, X
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0             // the callee
            LDA #Ast.XMember
            overHidden();           // 7
            LDA #Ast.XCall
            LDX #9
            make();
            LDX #9
            LDA #7
            LDY #Ast.A
            setMade();
            LDY #Ast.A
            LDA [Expr.x], Y
            STA ZP.IDYL
            INY
            LDA [Expr.x], Y
            STA ZP.IDYH
            LDY #Ast.B
            LDA [ZP.IDY], Y
            STA ZP.TOP2
            INY
            LDA [ZP.IDY], Y
            STA ZP.TOP3
            LDX #9
            LDY #Ast.B
            setField();             // its arguments
            LDA #Ast.SCall
            LDX #1
            make();
            LDX #1
            LDA #9
            LDY #Ast.A
            setMade();
            through();
            SEC
            return;
        }
        PLA
        PLA
        // the list itself, its element type
        LDY #Ast.Bind
        LDA #BList
        STA [Expr.x], Y
        LDY #Ast.Ref
        LDA k
        STA [Expr.x], Y
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP0
        STA Expr.xL
        LDA ZP.TOP1
        STA Expr.xH
        listReference();
        Types.Element();
        STA ZP.TOP2                 // the element's type
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        // the arguments: how many, none ref
        LDY #Ast.A
        LDA [Expr.x], Y
        STA ZP.IDYL
        INY
        LDA [Expr.x], Y
        STA ZP.IDYH
        LDY #Ast.B
        LDA [ZP.IDY], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP1                 // the first argument
        LDX k
        LDA listCounts, X
        STA ZP.TOP3
        LDA ZP.TOP0
        PHA
        LDA ZP.TOP1
        PHA
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDA ZP.TOP3
            if (Z) { badListArgs(); }
            LDY #Ast.E
            LDA [ZP.TOP0], Y
            if (NZ) { badListArgs(); }
            DEC ZP.TOP3
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        LDA ZP.TOP3
        if (NZ) { badListArgs(); }
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        // Append v, Insert i v, Remove i
        LDA k
        CMP #3
        if (Z) { SEC return; }
        CMP #1
        if (C)
        {
            // the index first
            LDA ZP.TOP2
            PHA
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            LDA Expr.xL
            PHA
            LDA Expr.xH
            PHA
            argument();
            emitIndex();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            PLA
            STA ZP.TOP2
            LDA k
            CMP #2
            if (Z) { SEC return; }
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        LDA Expr.xL
        PHA
        LDA Expr.xH
        PHA
        LDA ZP.TOP2
        PHA
        argument();
        PLA
        EmitAs();
        PLA
        STA Expr.xH
        PLA
        STA Expr.xL
        SEC
    }

    // x = the value of the argument TOP0/1
    argument()
    {
        LDY #Ast.A
        LDA [ZP.TOP0], Y
        STA Expr.xL
        INY
        LDA [ZP.TOP0], Y
        STA Expr.xH
    }

    badListArgs()
    {
        LDA #(errListArgs % 256)
        LDY #(errListArgs / 256)
        Expr.fail();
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
            LDY #1
            LDA [ZP.TOP2], Y
            if (NZ) { LDA [ZP.TOP2] reference(); } else { LDA [ZP.TOP2] EmitAs(); }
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

    const string errRefArg  = "a ref argument is a variable";
    const string errRefType = "a ref argument must be of its parameter's type";

    // x a ref argument of the type A (EmitReference): a variable or global by name, of that type
    reference()
    {
        PHA
        Expr.KindOf();
        CMP #Ast.XName
        if (NZ) { LDA #(errRefArg % 256) LDY #(errRefArg / 256) Expr.fail(); }
        bindName();
        Expr.typeOfNamed();
        LDY #Ast.Type
        STA [Expr.x], Y
        TSX
        CMP 0x0101, X
        if (NZ) { LDA #(errRefType % 256) LDY #(errRefType / 256) Expr.fail(); }
        PLA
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
        // a method where a delegate is wanted
        LDY #Ast.Type
        LDA [Expr.x], Y
        STA Expr.expected
        Expr.MethodForDelegate();
        if (C)
        {
            LDY #Ast.Bind
            LDA #BMethod
            STA [Expr.x], Y
            LDY #Ast.Ref
            LDA ZP.ACCL
            STA [Expr.x], Y
            INY
            LDA ZP.ACCH
            STA [Expr.x], Y
            reach();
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
            case Ast.XMember:
            {
                Expr.ResolveMember();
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
                    typeOf();
                    return;
                }
                CMP #Expr.NMember
                if (Z) { LDA #BMember } else { LDA #BBuiltin }
                LDY #Ast.Bind
                STA [Expr.x], Y
                LDY #Ast.Ref
                LDA Expr.NamedL
                STA [Expr.x], Y
                INY
                LDA #0
                STA [Expr.x], Y
                operandOnly();
                typeOf();
                return;
            }
            case Ast.XCount:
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
                Expr.EnumCast();
                if (C)
                {
                    LDY #Ast.Bind
                    LDA #BEnumCast
                    STA [Expr.x], Y
                    LDA Expr.xL
                    PHA
                    LDA Expr.xH
                    PHA
                    LDY #Ast.B
                    Expr.Down();
                    operandOnly();          // the argument's value
                    PLA
                    STA Expr.xH
                    PLA
                    STA Expr.xL
                    typeOf();
                    return;
                }
                Expr.DelegateCallee();
                if (C)
                {
                    delegateCall();
                    typeOf();
                    CMP #Types.Void
                    if (Z) { LDA #(Expr.errVoid % 256) LDY #(Expr.errVoid / 256) Expr.fail(); }
                    return;
                }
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

    const string errDelegateArgs = "the delegate takes other arguments";

    // the call x through a value of the delegate type A (EmitDelegateCall): each argument as its
    // parameter's type, then the callee
    delegateCall()
    {
        Types.Extra();
        STX ZP.ACCL
        STY ZP.ACCH
        LDY #Ast.Bind
        LDA #BCallI
        STA [Expr.x], Y
        LDY #Ast.Ref
        LDA ZP.ACCL
        STA [Expr.x], Y
        INY
        LDA ZP.ACCH
        STA [Expr.x], Y
        Expr.Signature();           // IDX its information
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        STA k                       // its parameters' count
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP2
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP3
        LDY #Ast.B
        Expr.Field();               // the first argument
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA k
            if (Z) { badDelegateArgs(); }
            DEC k
            LDY #1
            LDA [ZP.TOP2], Y
            if (NZ) { Expr.NotYet(); }  // ref: later
            LDA ZP.ACCL
            STA ZP.IDYL
            LDA ZP.ACCH
            STA ZP.IDYH
            LDY #Ast.E
            LDA [ZP.IDY], Y
            if (NZ) { badDelegateArgs(); }
            LDA k
            PHA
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
            Expr.Down();
            LDA [ZP.TOP2]
            EmitAs();
            PLA
            STA Expr.xH
            PLA
            STA Expr.xL             // the argument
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
            PLA
            STA k
            CLC
            LDA ZP.TOP2
            ADC #4
            STA ZP.TOP2
            if (C) { INC ZP.TOP3 }
        }
        LDA k
        if (NZ) { badDelegateArgs(); }
        // the callee, then the call's type: the delegate's result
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
        LDY #Ast.Ref
        LDA [Expr.x], Y
        STA ZP.ACCL
        INY
        LDA [Expr.x], Y
        STA ZP.ACCH
        Expr.Signature();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        LDY #Ast.Type
        STA [Expr.x], Y
    }

    badDelegateArgs()
    {
        LDA #(errDelegateArgs % 256)
        LDY #(errDelegateArgs / 256)
        Expr.fail();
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

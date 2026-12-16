unit Expr
{
    // hc2's expressions (src/Hopper6502.Hopper/Compiler/HopperCompiler.Expressions.cs, function
    // for function): names and calls resolved, constants folded (Fold), types inferred (Infer) and
    // the code emitted (Emit, EmitAs). What is not ported yet stops with "not supported yet".

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte exprSlots = 0xA0;            // 0xA0-0xBF (Compile shares them)
    const byte CurUnit   = exprSlots+0;
    const byte MethodL   = exprSlots+1;     // the method being compiled (its declaration)
    const byte MethodH   = exprSlots+2;
    const byte Depth     = exprSlots+6;     // the scopes open
    const byte VarCount  = exprSlots+7;
    const uint x         = exprSlots+8;     // the expression node
    const byte xL        = exprSlots+8;
    const byte xH        = exprSlots+9;
    const byte expected  = exprSlots+10;
    // a folded constant (Folded): its type, value (4 bytes), text, literal or not
    const byte FType     = exprSlots+11;
    const byte FValue0   = exprSlots+12;
    const byte FValue1   = exprSlots+13;
    const byte FValue2   = exprSlots+14;
    const byte FValue3   = exprSlots+15;
    const byte FTextL    = exprSlots+16;
    const byte FTextH    = exprSlots+17;
    const byte FLiteral  = exprSlots+18;
    const byte InfoFreeL = exprSlots+19;    // Info's area: what is worked out about declarations
    const byte InfoFreeH = exprSlots+20;
    const byte InfoEndL  = exprSlots+21;
    const byte InfoEndH  = exprSlots+22;
    // what a name names (Named)
    const byte NamedType = exprSlots+3;     // a record member's type (ResolveMember)
    const byte NamedKind = exprSlots+23;
    const byte NamedL    = exprSlots+24;    // a variable's number, a declaration
    const byte NamedH    = exprSlots+25;
    const byte t0        = exprSlots+26;
    const byte t1        = exprSlots+27;
    const byte t2        = exprSlots+28;
    const byte t3        = exprSlots+29;
    const uint rec       = 0xD8;            // a declaration's information (Signature)
    const byte recL      = 0xD8;
    const byte recH      = 0xD9;
    const uint q         = exprSlots+30;    // a pointer
    const byte qL        = exprSlots+30;
    const byte qH        = exprSlots+31;

    const byte NVariable = 1;
    const byte NGlobal   = 2;
    const byte NProperty = 3;
    const byte NMember   = 4;
    const byte NBuiltin  = 5;

    // the variables in scope: name (2), type, slot (as an Emit part: kind, value), ref, param, depth
    const byte VarSize = 8;
    const byte maxVars = 48;
    const byte[] vars = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte VName  = 0;
    const byte VType  = 2;
    const byte VPart  = 3;
    const byte VSlot  = 4;
    const byte VRef   = 5;
    const byte VParam = 6;
    const byte VDepth = 7;

    // the candidates of a call (declarations, 2 bytes each)
    const byte maxCandidates = 16;
    const byte[] candidates = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] candidateCount = { 0 };

    const string errNotYet    = "not supported yet on the board's compiler";
    const string errIndexed   = "this cannot be indexed";
    const string errUnknown   = "not known here";
    const string errNoMethod  = "no method takes these arguments";
    const string errAmbiguous = "the call is ambiguous";
    const string errVoid      = "a method has no value";
    const string errConvert   = "the value does not convert";
    const string errVars      = "too many locals";
    const string errInfo      = "out of memory for the declarations' information";
    const string errAnswers   = "answers a value: use it, or discard it with '_ ='";
    const string errService   = "has no VM service yet";
    const string errType      = "the type is not supported yet";
    const string errAmbType   = "the type is ambiguous";

    NotYet()
    {
        LDA #(errNotYet % 256)
        LDY #(errNotYet / 256)
        fail();
    }

    // an error at the node x's line
    fail()
    {
        PHA
        PHY
        LDY #Ast.Line
        LDA [x], Y
        STA Parse.LineL
        INY
        LDA [x], Y
        STA Parse.LineH
        LDA CurUnit
        STA HC2.FileNumber
        PLY
        PLA
        HC2.Fail();
    }

    // ---- reading nodes ----

    // ACC = the node x's field Y (2 bytes)
    Field()
    {
        LDA [x], Y
        STA ZP.ACCL
        INY
        LDA [x], Y
        STA ZP.ACCH
    }

    // A = the node x's kind
    KindOf()
    {
        LDA [x]
    }

    // x = the node x's field Y (2 bytes)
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

    // ---- Info's area ----

    // IDX = A (low), Y (high) bytes of Info's area
    Allocate()
    {
        PHA
        LDA InfoFreeL
        STA ZP.IDXL
        LDA InfoFreeH
        STA ZP.IDXH
        PLA
        CLC
        ADC InfoFreeL
        STA InfoFreeL
        TYA
        ADC InfoFreeH
        STA InfoFreeH
        CMP InfoEndH
        if (Z)
        {
            LDA InfoFreeL
            CMP InfoEndL
        }
        if (C)
        {
            if (NZ) { LDA #(errInfo % 256) LDY #(errInfo / 256) fail(); }
        }
    }

    // ---- variables ----

    // q = variable X's entry
    VarAt()
    {
        TXA
        ASL A
        ASL A
        ASL A
        CLC
        ADC #(vars % 256)
        STA qL
        LDA #(vars / 256)
        ADC #0
        STA qH
    }

    // C set (X its number) if the name ACC is a variable in scope (FindVariable: the innermost)
    FindVariable()
    {
        LDX VarCount
        loop
        {
            CPX #0
            if (Z) { CLC return; }
            DEX
            PHX
            VarAt();
            PLX
            LDY #VName
            LDA [q], Y
            CMP ZP.ACCL
            if (Z)
            {
                INY
                LDA [q], Y
                CMP ZP.ACCH
                if (Z) { SEC return; }
            }
        }
    }

    // each variable's name by its number (0xFF high: hidden), for -g
    const byte[] NamesL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] NamesH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // a variable: name ACC, type A, slot (Emit part kind X, value Y), ref t0, param t1; in the
    // innermost scope. X = its number.
    AddVariable()
    {
        PHA
        PHX
        PHY
        CPY #64                     // -g: its name by its number (Bind.names)
        if (NC)
        {
            LDA ZP.ACCL
            STA NamesL, Y
            LDA ZP.ACCH
            STA NamesH, Y
        }
        LDX VarCount
        CPX #maxVars
        if (C) { LDA #(errVars % 256) LDY #(errVars / 256) fail(); }
        VarAt();
        LDY #VName
        LDA ZP.ACCL
        STA [q], Y
        INY
        LDA ZP.ACCH
        STA [q], Y
        PLA
        LDY #VSlot
        STA [q], Y
        PLA
        LDY #VPart
        STA [q], Y
        PLA
        LDY #VType
        STA [q], Y
        LDA t0
        LDY #VRef
        STA [q], Y
        LDA t1
        LDY #VParam
        STA [q], Y
        LDA Depth
        LDY #VDepth
        STA [q], Y
        LDX VarCount
        INC VarCount
    }

    // a scope opens; CloseScope lets its variables go
    OpenScope()
    {
        INC Depth
    }

    CloseScope()
    {
        loop
        {
            LDX VarCount
            if (Z) { break; }
            DEX
            VarAt();
            LDY #VDepth
            LDA [q], Y
            CMP Depth
            if (NC) { break; }      // below this scope
            DEC VarCount
        }
        DEC Depth
    }

    // ---- declarations ----

    // C set if the name ACC begins with a capital (IsPublic)
    IsPublic()
    {
        Decls2.NameAt();
        LDY #1
        LDA [ZP.IDX], Y
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (C) { CLC return; }
        SEC
    }

    // C set (ACC the declaration) if unit A has a declaration of kind X named ACC; "Kind 0" is any
    // of enum, flags, record and delegate (a type)
    InUnit()
    {
        STA t0                      // the unit
        STX t1                      // the kind
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1                 // the name
        LDX t0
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
            if (Z)
            {
                LDA ZP.TOP0
                STA ZP.ACCL
                LDA ZP.TOP1
                STA ZP.ACCH
                CLC
                return;
            }
            Decls2.InfoOf();
            LDA [ZP.IDX]
            kindMatches();
            if (C)
            {
                LDY #Decls2.OName
                LDA [ZP.IDX], Y
                CMP ZP.TOP0
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP ZP.TOP1
                    if (Z) { SEC return; }
                }
            }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            LDA ZP.TOP2
            if (Z) { DEC ZP.TOP3 }
            DEC ZP.TOP2
        }
    }

    // C set if the declaration kind A is what t1 asks for (0: a type)
    kindMatches()
    {
        LDX t1
        if (NZ)
        {
            CMP t1
            if (Z) { SEC return; }
            CLC
            return;
        }
        CMP #Decls.KEnum
        if (Z) { SEC return; }
        CMP #Decls.KFlags
        if (Z) { SEC return; }
        CMP #Decls.KRecord
        if (Z) { SEC return; }
        CMP #Decls.KDelegate
        if (Z) { SEC return; }
        CLC
    }

    // C set (A the unit) if the name ACC names a unit
    UnitNamed()
    {
        LDX #0
        loop
        {
            CPX Decls2.FileCount
            if (Z) { CLC return; }
            LDA Decls2.UnitNameL, X
            CMP ZP.ACCL
            if (Z)
            {
                LDA Decls2.UnitNameH, X
                CMP ZP.ACCH
                if (Z) { TXA SEC return; }
            }
            INX
        }
    }

    // C set if the name ACC is a unit's and not a variable's or this unit's global's (IsUnitName)
    IsUnitName()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        FindVariable();
        if (C) { PLA STA ZP.ACCH PLA STA ZP.ACCL CLC return; }
        LDA CurUnit
        LDX #Decls.KGlobal
        InUnit();
        if (C) { PLA STA ZP.ACCH PLA STA ZP.ACCL CLC return; }
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        UnitNamed();
    }

    // The methods named ACC as Find gives them (the current unit's, else the one other unit's
    // public ones) into candidates; candidateCount of them
    FindMethods()
    {
        STZ candidateCount
        LDA ZP.ACCL
        STA t2
        LDA ZP.ACCH
        STA t3
        LDA CurUnit
        methodsIn();
        LDA candidateCount
        if (NZ) { return; }
        LDA t2
        STA ZP.ACCL
        LDA t3
        STA ZP.ACCH
        IsPublic();
        if (NC) { return; }
        // every other unit's: exactly one unit may have them
        LDX #0
        loop
        {
            CPX Decls2.FileCount
            if (Z) { break; }
            CPX CurUnit
            if (NZ)
            {
                PHX
                LDA candidateCount
                PHA
                TXA
                methodsIn();
                PLA
                PLX
                CMP candidateCount
                if (NZ)
                {
                    // found in this unit: another unit with them too is ambiguous
                    CMP #0
                    if (NZ) { LDA #(errAmbiguous % 256) LDY #(errAmbiguous / 256) fail(); }
                }
            }
            INX
        }
    }

    // unit A's methods named t2/t3 onto the candidates
    methodsIn()
    {
        TAX
        STX t0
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
            if (Z) { return; }
            Decls2.InfoOf();
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                LDY #Decls2.OName
                LDA [ZP.IDX], Y
                CMP t2
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP t3
                    if (Z) { addCandidate(); }
                }
            }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            LDA ZP.TOP2
            if (Z) { DEC ZP.TOP3 }
            DEC ZP.TOP2
        }
    }

    // the declaration ACC onto the candidates
    addCandidate()
    {
        LDA candidateCount
        CMP #maxCandidates
        if (C) { return; }
        ASL A
        TAX
        LDA ZP.ACCL
        STA candidates, X
        LDA ZP.ACCH
        STA candidates+1, X
        INC candidateCount
    }

    // ---- a method's parameters and result (MethodInfo), worked out once ----

    // The method (or delegate) ACC: its parameters (Info's 4 bytes each: type, ref, name) and result
    // worked out. IDX = its information record.
    Signature()
    {
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FDone
        if (NZ) { return; }
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDX #0                      // t0-t3 and q kept: the callers' (signature uses them)
        loop
        {
            LDA t0, X
            PHA
            INX
            CPX #4
            if (Z) { break; }
        }
        LDA qL
        PHA
        LDA qH
        PHA
        signature();
        PLA
        STA qH
        PLA
        STA qL
        LDX #3
        loop
        {
            PLA
            STA t0, X
            DEX
            if (MI) { break; }
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        ORA #Decls2.FDone
        STA [ZP.IDX], Y
    }

    // the record at IDX: parameters and result
    signature()
    {
        LDA ZP.IDXL
        STA recL
        LDA ZP.IDXH
        STA recH
        // its table: name, place, (flags), result, count, params...
        LDY #Decls2.OTable
        LDA [rec], Y
        STA qL
        INY
        LDA [rec], Y
        STA qH
        LDY #Decls2.OUnit
        LDA [rec], Y
        STA t0                      // its unit
        // a method: kind(1) name(2) place(2) flags(1) result(2); a delegate: kind name place result
        LDA [rec]
        CMP #Decls.KMethod
        if (Z)
        {
            LDY #5
            LDA [q], Y
            STA t3                  // the flags
            INY
        }
        else
        {
            STZ t3
            LDY #5
        }
        // the result
        LDA [q], Y
        STA ZP.ACCL
        INY
        LDA [q], Y
        STA ZP.ACCH
        INY
        STY t1                      // the count's offset
        LDA ZP.ACCL
        AND ZP.ACCH
        CMP #0xFF
        if (Z) { LDA #Types.Void }
        else
        {
            LDA qL
            PHA
            LDA qH
            PHA
            LDA t0
            PHA
            LDA t1
            PHA
            LDA t3
            PHA
            LDA recL
            PHA
            LDA recH
            PHA
            LDA t0
            typeAt();               // A = the type at token offset ACC in unit t0
            TAX
            PLA
            STA recH
            PLA
            STA recL
            PLA
            STA t3
            PLA
            STA t1
            PLA
            STA t0
            PLA
            STA qH
            PLA
            STA qL
            TXA
        }
        LDY #Decls2.OType
        STA [rec], Y
        // the parameters: a property of a value type's unit has "this" first
        LDY t1
        LDA [q], Y
        STA t2                      // the count
        LDA t3
        AND #Decls.FProperty
        if (NZ)
        {
            LDA t0
            thisType();             // C set and A the type when the unit is one of the value types'
            if (C)
            {
                PHA
                INC t2
                LDY #Decls2.OValue
                LDA t2
                STA [rec], Y
                LDA t2
                ASL A
                ASL A
                LDY #0
                Allocate();
                PLA
                STA [ZP.IDX]        // this: its type, not ref, its name
                LDY #1
                LDA #0
                STA [ZP.IDX], Y
                thisName();
                LDY #2
                STA [ZP.IDX], Y
                TXA
                INY
                STA [ZP.IDX], Y
                CLC
                LDA ZP.IDXL
                ADC #4
                STA ZP.TOP2
                LDA ZP.IDXH
                ADC #0
                STA ZP.TOP3
                SEC
                LDA ZP.IDXL
                LDY #Decls2.OPointer
                STA [rec], Y
                INY
                LDA ZP.IDXH
                STA [rec], Y
                DEC t2              // the written ones still to do
                params();
                return;
            }
        }
        LDY #Decls2.OValue
        LDA t2
        STA [rec], Y
        LDA t2
        ASL A
        ASL A
        LDY #0
        Allocate();
        LDY #Decls2.OPointer
        LDA ZP.IDXL
        STA [rec], Y
        STA ZP.TOP2
        INY
        LDA ZP.IDXH
        STA [rec], Y
        STA ZP.TOP3
        params();
    }

    // t2 parameters from the table at q (offset t1 + 1 on), into Info at TOP2/3: type, ref, name
    params()
    {
        LDA t1
        CLC
        ADC #1
        STA t1                      // the first parameter's table
        loop
        {
            LDA t2
            if (Z) { break; }
            LDY t1
            LDA [q], Y              // ref
            PHA
            INY
            LDA [q], Y
            STA ZP.ACCL
            INY
            LDA [q], Y
            STA ZP.ACCH             // its type's offset
            LDA t0
            PHY
            LDA ZP.TOP2
            PHA
            LDA ZP.TOP3
            PHA
            LDA t2
            PHA
            LDA t1
            PHA
            LDA qL
            PHA
            LDA qH
            PHA
            LDA recL
            PHA
            LDA recH
            PHA
            LDA t0
            PHA
            typeAt();
            STA t3
            PLA
            STA t0
            PLA
            STA recH
            PLA
            STA recL
            PLA
            STA qH
            PLA
            STA qL
            PLA
            STA t1
            PLA
            STA t2
            PLA
            STA ZP.TOP3
            PLA
            STA ZP.TOP2
            PLY
            // type, ref, name
            LDA t3
            STA [ZP.TOP2]
            PLA                     // ref
            PHY
            LDY #1
            STA [ZP.TOP2], Y
            PLY
            INY
            LDA [q], Y              // the name
            PHY
            LDY #2
            STA [ZP.TOP2], Y
            PLY
            INY
            LDA [q], Y
            PHY
            LDY #3
            STA [ZP.TOP2], Y
            PLY
            CLC
            LDA ZP.TOP2
            ADC #4
            STA ZP.TOP2
            if (C) { INC ZP.TOP3 }
            CLC
            LDA t1
            ADC #7
            STA t1
            DEC t2
        }
    }

    // C set and A "this"'s type if unit A is a value type's (Bool, Byte, Char, Int, UInt, Long,
    // Float, String: TypeUnits)
    thisType()
    {
        TAX
        LDA Decls2.UnitNameL, X
        STA ZP.ACCL
        LDA Decls2.UnitNameH, X
        STA ZP.ACCH
        Decls2.NameAt();
        LDX #0
        loop
        {
            LDA typeUnits, X
            if (Z) { CLC return; }
            // its length, then its letters, then the type (t3: signature's t1 and t2 are in use)
            STA t3
            LDY #0
            LDA [ZP.IDX]
            CMP t3
            if (Z)
            {
                loop
                {
                    CPY t3
                    if (Z)
                    {
                        INX
                        LDA typeUnits, X
                        AND #0x7F
                        SEC
                        return;
                    }
                    INY
                    INX
                    LDA typeUnits, X
                    CMP [ZP.IDX], Y
                    if (NZ) { break; }
                }
            }
            // the next: skip to after its type
            loop
            {
                LDA typeUnits, X
                INX
                CMP #0x80
                if (C) { break; }
            }
        }
    }

    const byte[] nThis = { 4, 't', 'h', 'i', 's' };

    // A, X = the number of the name "this" (0xFFFF: none); IDX, ACC and q kept
    thisName()
    {
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA qL
        PHA
        LDA qH
        PHA
        LDA #(nThis % 256)
        STA qL
        LDA #(nThis / 256)
        STA qH
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA ZP.ACCL
            CMP Decls2.NameCountL
            if (Z)
            {
                LDA ZP.ACCH
                CMP Decls2.NameCountH
                if (Z)
                {
                    LDA #0xFF
                    STA ZP.ACCL
                    STA ZP.ACCH
                    break;
                }
            }
            nameIs();
            if (C) { break; }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        LDA ZP.ACCL
        LDX ZP.ACCH
        PLY
        STY qH
        PLY
        STY qL
        PLY
        STY ZP.ACCH
        PLY
        STY ZP.ACCL
        PLY
        STY ZP.IDXH
        PLY
        STY ZP.IDXL
    }

    // each: the length, the letters, the type | 0x80
    const byte[] typeUnits = {
        4, 'B','o','o','l', Types.Bool | 0x80,
        4, 'B','y','t','e', Types.Byte | 0x80,
        4, 'C','h','a','r', Types.Char | 0x80,
        3, 'I','n','t', Types.Int | 0x80,
        4, 'U','I','n','t', Types.UInt | 0x80,
        4, 'L','o','n','g', Types.Long | 0x80,
        5, 'F','l','o','a','t', Types.Float | 0x80,
        6, 'S','t','r','i','n','g', Types.String | 0x80,
        0 };

    // A = the type whose syntax starts at token offset ACC in unit A's file (TypeOf, no size)
    typeAt()
    {
        PHA
        TAX
        Decls2.Tokens();            // A, Y the file's tokens
        CLC
        ADC ZP.ACCL
        STA ZP.TOP0
        TYA
        ADC ZP.ACCH
        TAY
        LDA ZP.TOP0
        LDX #1                      // (its line: not needed for a type's syntax)
        STX ZP.ACCL
        STZ ZP.ACCH
        Parse.At();
        Parse.Type();               // ACC the node
        PLA
        TypeOf();
    }

    // A = the type node ACC means in unit A (TypeOf); its kind's... the type number
    TypeOf()
    {
        STA t0
        LDA ZP.ACCL
        STA ZP.IDYL
        LDA ZP.ACCH
        STA ZP.IDYH
        // a list
        LDY #Ast.D
        LDA [ZP.IDY], Y
        INY
        ORA [ZP.IDY], Y
        if (NZ)
        {
            LDY #Ast.D
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDA t0
            TypeOf();
            Types.ListOf();
            return;
        }
        LDY #Ast.E
        LDA [ZP.IDY], Y
        AND #0x80
        if (NZ)
        {
            // an array: its elements' type, and its size (a constant) when it has one
            LDA ZP.IDYL
            PHA
            LDA ZP.IDYH
            PHA
            LDY #Ast.E
            LDA [ZP.IDY], Y
            AND #0x7F
            STA [ZP.IDY], Y
            LDA t0
            PHA
            TypeOf();               // the elements' (bit 7 off for now)
            STA t1
            PLA
            STA t0
            PLA
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            LDY #Ast.E
            LDA [ZP.IDY], Y
            ORA #0x80
            STA [ZP.IDY], Y
            LDA t1
            Types.Kind();
            CMP #Types.KBool
            if (Z) { arrayOf(); return; }
            CMP #Types.KByte
            if (Z) { arrayOf(); return; }
            CMP #Types.KChar
            if (Z) { arrayOf(); return; }
            CMP #Types.KUInt
            if (Z) { arrayOf(); return; }
            CMP #Types.KInt
            if (Z) { arrayOf(); return; }
            CMP #Types.KEnum
            if (Z) { arrayOf(); return; }
            CMP #Types.KFlags
            if (Z) { arrayOf(); return; }
            CMP #Types.KDelegate
            if (Z) { arrayOf(); return; }
            LDA #(errElements % 256)
            LDY #(errElements / 256)
            typeFail();
        }
        LDA [ZP.IDY], Y
        if (NZ)
        {
            // a keyword type
            KeywordType();
            if (C) { return; }
            NotYetType();
        }
        namedType();
    }

    const string errTypeName = "is not a type here";

    // A = the named type the type node IDY names (an enum, flags, record or delegate) in unit t0:
    // Name (Find's), or Unit.Name
    namedType()
    {
        LDA CurUnit
        PHA
        LDA t0
        STA CurUnit
        LDY #Ast.B
        LDA [ZP.IDY], Y
        INY
        ORA [ZP.IDY], Y
        if (NZ)
        {
            // Unit.Name
            LDY #Ast.A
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
            UnitNamed();            // A the unit
            TAX
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            if (NC) { notAType(); }
            TXA
            LDX #0
            InUnit();
            if (NC) { notAType(); }
        }
        else
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDX #0
            FindDecl();
            if (NC) { notAType(); }
        }
        PLA
        STA CurUnit
        // its kind: the declaration's
        Decls2.InfoOf();
        LDA [ZP.IDX]
        TAX
        LDA namedKinds, X
        LDX ZP.ACCL
        LDY ZP.ACCH
        Types.Named();
    }

    // each declaration kind's type kind (enum, flags, record, delegate)
    const byte[] namedKinds = { 0, 0, Types.KEnum, Types.KFlags, Types.KRecord, Types.KDelegate };

    notAType()
    {
        LDA #(errTypeName % 256)
        LDY #(errTypeName / 256)
        typeFail();
    }

    // ---- records ----

    const string errContains = "the record contains itself";
    const string errLarge    = "the record is larger than 255 bytes";

    // The record ACC's members worked out (MembersOf): IDX its information; its slots (OValue),
    // its members (OPointer: 4 bytes each: type, slot, name)
    MembersOf()
    {
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FDone
        if (NZ) { return; }
        LDA [ZP.IDX], Y
        AND #Decls2.FBusy
        if (NZ) { LDA #(errContains % 256) LDY #(errContains / 256) fail(); }
        LDA [ZP.IDX], Y
        ORA #Decls2.FBusy
        STA [ZP.IDX], Y
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        PHA                         // its unit
        LDY #5
        LDA [q], Y                  // the count
        PHA
        ASL A
        ASL A
        LDY #0
        Allocate();                 // IDX the members' list
        PLA
        STA t2                      // the count
        LDA qL
        PHA
        LDA qH
        PHA
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        STZ t3                      // the member
        STZ t1                      // the slots so far
        loop
        {
            LDA t3
            CMP t2
            if (Z) { break; }
            // member t3: its type at 6 + 6 * t3 in the table
            ASL A
            CLC
            ADC t3
            ASL A
            CLC
            ADC #6
            TAY
            TSX
            LDA 0x0104, X
            STA qL
            LDA 0x0103, X
            STA qH
            LDA [q], Y
            STA ZP.ACCL
            INY
            LDA [q], Y
            STA ZP.ACCH
            INY
            LDA [q], Y
            PHA
            INY
            LDA [q], Y
            PHA                     // its name
            LDA t1
            PHA
            LDA t2
            PHA
            LDA t3
            PHA
            TSX
            LDA 0x010A, X           // the unit
            typeAt();
            STA ZP.TOP0             // its type
            PLA
            STA t3
            PLA
            STA t2
            PLA
            STA t1
            // a record member: its own members first
            LDA ZP.TOP0
            Types.Kind();
            CMP #Types.KRecord
            if (Z)
            {
                LDA t1
                PHA
                LDA t2
                PHA
                LDA t3
                PHA
                LDA ZP.TOP0
                PHA
                Types.Extra();
                STX ZP.ACCL
                STY ZP.ACCH
                MembersOf();
                PLA
                STA ZP.TOP0
                PLA
                STA t3
                PLA
                STA t2
                PLA
                STA t1
            }
            // the entry: type, slot, name
            TSX
            LDA 0x0104, X
            STA ZP.IDYL
            LDA 0x0103, X
            STA ZP.IDYH
            LDA t3
            ASL A
            ASL A
            TAY
            LDA ZP.TOP0
            STA [ZP.IDY], Y
            INY
            LDA t1
            STA [ZP.IDY], Y
            INY
            PLA
            TAX                     // (the name's high byte)
            PLA
            STA [ZP.IDY], Y
            INY
            TXA
            STA [ZP.IDY], Y
            LDA ZP.TOP0
            Types.Slots();
            CLC
            ADC t1
            STA t1
            INC t3
        }
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL                 // the list
        PLA
        PLA                         // (q)
        PLA                         // (the unit)
        LDA t1
        CMP #128
        if (C) { LDA #(errLarge % 256) LDY #(errLarge / 256) fail(); }
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Decls2.InfoOf();
        LDY #Decls2.OValue
        LDA t1
        STA [ZP.IDX], Y
        INY
        LDA t2
        STA [ZP.IDX], Y             // (OValue+1: the count)
        LDY #Decls2.OPointer
        LDA ZP.IDYL
        STA [ZP.IDX], Y
        INY
        LDA ZP.IDYH
        STA [ZP.IDX], Y
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #(0xFF - Decls2.FBusy)
        ORA #Decls2.FDone
        STA [ZP.IDX], Y
    }

    // C set if the record type A has a member named TOP2/3: A its type, X its slot
    FindMember()
    {
        Types.Extra();
        STX ZP.ACCL
        STY ZP.ACCH
        MembersOf();
        LDY #(Decls2.OValue + 1)
        LDA [ZP.IDX], Y
        STA t2                      // the count
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        loop
        {
            LDA t2
            if (Z) { CLC return; }
            LDY #2
            LDA [q], Y
            CMP ZP.TOP2
            if (Z)
            {
                INY
                LDA [q], Y
                CMP ZP.TOP3
                if (Z)
                {
                    LDY #1
                    LDA [q], Y
                    TAX
                    LDA [q]
                    SEC
                    return;
                }
            }
            CLC
            LDA qL
            ADC #4
            STA qL
            if (C) { INC qH }
            DEC t2
        }
    }

    const string errElements = "an array's elements are bool, byte, char, uint or int";
    const string errSize     = "an array's size is a constant, 1 to 32767";

    // A = an array of the type t1 (the type node IDY, unit t0): its size the constant in C, or 0
    arrayOf()
    {
        LDY #Ast.C
        LDA [ZP.IDY], Y
        INY
        ORA [ZP.IDY], Y
        if (Z)
        {
            LDA t1
            LDX #0
            LDY #0
            Types.ArrayOf();
            return;
        }
        LDA t1
        PHA
        LDA CurUnit
        PHA
        LDA xL
        PHA
        LDA xH
        PHA
        LDA t0
        STA CurUnit
        LDY #Ast.C
        LDA [ZP.IDY], Y
        STA xL
        INY
        LDA [ZP.IDY], Y
        STA xH
        Fold();
        if (NC) { badSize(); }
        LDA FType
        Types.IsNumeric();
        if (NC) { badSize(); }
        // 1 to 32767
        LDA FValue3
        ORA FValue2
        if (NZ) { badSize(); }
        LDA FValue1
        if (MI) { badSize(); }
        ORA FValue0
        if (Z) { badSize(); }
        PLA
        STA xH
        PLA
        STA xL
        PLA
        STA CurUnit
        PLA
        LDX FValue0
        LDY FValue1
        Types.ArrayOf();
    }

    badSize()
    {
        LDA #(errSize % 256)
        LDY #(errSize / 256)
        typeFail();
    }

    // the type error A, Y (on the line of x if there is one, else the declaration's)
    typeFail()
    {
        fail();
    }

    NotYetType()
    {
        LDA #(errType % 256)
        LDY #(errType / 256)
        HC2.Fail();
    }

    // ---- constants (Fold) ----

    // C set and F... the value if the expression x is a constant the compiler can work out
    Fold()
    {
        KindOf();
        switch (A)
        {
            case Ast.XInt:
            {
                LDY #Ast.A
                LDA [x], Y
                STA FValue0
                INY
                LDA [x], Y
                STA FValue1
                INY
                LDA [x], Y
                STA FValue2
                INY
                LDA [x], Y
                STA FValue3
                // as written: above 2,147,483,647 is an error
                if (MI) { LDA #(errLong % 256) LDY #(errLong / 256) fail(); }
                literal();
                return;
            }
            case Ast.XFloat:
            {
                LDY #Ast.A
                LDA [x], Y
                STA FValue0
                INY
                LDA [x], Y
                STA FValue1
                INY
                LDA [x], Y
                STA FValue2
                INY
                LDA [x], Y
                STA FValue3
                LDA #Types.Float
                STA FType
                LDA #1
                STA FLiteral
                SEC
                return;
            }
            case Ast.XChar:
            {
                LDY #Ast.A
                LDA [x], Y
                STA FValue0
                STZ FValue1
                STZ FValue2
                STZ FValue3
                LDA #Types.Char
                STA FType
                STZ FLiteral
                SEC
                return;
            }
            case Ast.XBool:
            {
                LDY #Ast.A
                LDA [x], Y
                STA FValue0
                STZ FValue1
                STZ FValue2
                STZ FValue3
                LDA #Types.Bool
                STA FType
                STZ FLiteral
                SEC
                return;
            }
            case Ast.XString:
            {
                LDY #Ast.A
                LDA [x], Y
                STA FTextL
                INY
                LDA [x], Y
                STA FTextH
                LDA #Types.String
                STA FType
                STZ FLiteral
                SEC
                return;
            }
            case Ast.XName:
            {
                // a variable or this unit's global is not a constant; a const is its value
                LDY #Ast.A
                Field();
                FindVariable();
                if (C) { CLC return; }
                LDA CurUnit
                LDX #Decls.KGlobal
                InUnit();
                if (C) { CLC return; }
                LDX #Decls.KConst
                FindDecl();
                if (C) { ConstValue(); return; }
                CLC
                return;
            }
            case Ast.XMember:
            {
                foldMember();
                return;
            }
            case Ast.XBinary:
            {
                foldBinary();
                return;
            }
            case Ast.XUnary:
            {
                foldUnary();
                return;
            }
            case Ast.XCast:
            {
                foldCast();
                return;
            }
            case Ast.XCall:
            {
                EnumCast();
                if (NC) { return; }
                PHA
                LDA xL
                PHA
                LDA xH
                PHA
                LDY #Ast.B
                Down();
                LDY #Ast.A
                Down();
                Fold();
                PLA
                STA xH
                PLA
                STA xL
                PLA
                if (NC) { return; }
                STA t0                  // the enum
                LDX FType
                CPX t0
                if (Z) { SEC return; }
                LDA FType
                LDX t0
                CastCode();
                if (NC) { badCast(); }
                LDA FValue3
                ORA FValue2
                if (NZ) { badCast(); }
                LDA t0
                STA FType
                STZ FLiteral
                SEC
                return;
            }
        }
        CLC
    }

    // ---- enums ----

    const string errNoValue = "has no such member";
    const string errMember  = "a member's value is a uint";

    // C set and A the enum or flags type the node IDY names (TypeNamedBy): Type (Find's: not a
    // variable, a global or a unit) or Unit.Type; ACC its declaration
    typeNamedBy()
    {
        LDA [ZP.IDY]
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            FindVariable();
            if (C) { CLC return; }
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDA CurUnit
            LDX #Decls.KGlobal
            InUnit();
            if (C) { CLC return; }
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            UnitNamed();
            if (C) { CLC return; }
            LDX #0
            FindDecl();
            if (NC) { return; }
            enumType();
            return;
        }
        CMP #Ast.XMember
        if (NZ) { CLC return; }
        LDY #Ast.A
        LDA [ZP.IDY], Y
        STA ZP.IDXL
        INY
        LDA [ZP.IDY], Y
        STA ZP.IDXH
        LDA [ZP.IDX]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.A
        LDA [ZP.IDX], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDX], Y
        STA ZP.ACCH
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        IsUnitName();
        TAX
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        if (NC) { CLC return; }
        TXA
        PHA
        LDY #Ast.B
        LDA [ZP.IDY], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDY], Y
        STA ZP.ACCH
        PLA
        LDX #0
        InUnit();
        if (NC) { return; }
        enumType();
    }

    // the declaration ACC: C set and A its type if an enum or flags
    enumType()
    {
        Decls2.InfoOf();
        LDA [ZP.IDX]
        CMP #Decls.KEnum
        if (Z) { LDA #Types.KEnum } else
        {
            CMP #Decls.KFlags
            if (NZ) { CLC return; }
            LDA #Types.KFlags
        }
        LDX ZP.ACCL
        LDY ZP.ACCH
        Types.Named();
        SEC
    }

    // C set and A the enum type if the call x is a cast to an enum written as a call (EnumCast):
    // one argument, not ref, the callee an enum or flags type (and, a plain name, no method's)
    EnumCast()
    {
        LDY #Ast.B
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        ORA ZP.IDYL
        if (Z) { CLC return; }
        LDY #Ast.Next
        LDA [ZP.IDY], Y
        INY
        ORA [ZP.IDY], Y
        if (NZ) { CLC return; }     // more than one
        LDY #Ast.E
        LDA [ZP.IDY], Y
        if (NZ) { CLC return; }     // ref
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        typeNamedBy();
        if (NC) { return; }
        PHA
        LDA [ZP.IDY]
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDA candidateCount
            PHA
            FindMethods();
            LDA candidateCount
            TAX
            PLA
            STA candidateCount
            CPX #0
            if (NZ) { PLA CLC return; }
        }
        PLA
        SEC
    }

    // Type.Member (x a member node): C set and F the member's value, its type the enum's; C clear
    // when the target names no enum (MembersOf for an enum)
    enumMember()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        typeNamedBy();
        if (NC) { return; }
        PHA                         // the enum's type
        // its declaration: each member's name, place, value or none (6 bytes each after 6)
        Decls2.InfoOf();
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        PHA                         // its unit
        LDY #5
        LDA [q], Y
        STA t2                      // the members
        STZ ZP.TOP2                 // next (2 bytes)
        STZ ZP.TOP3
        LDA #6
        STA t3                      // the member's place in the table
        loop
        {
            LDA t2
            if (Z) { LDA #(errNoValue % 256) LDY #(errNoValue / 256) fail(); }
            // a value given: folded in the enum's unit
            LDY t3
            INY
            INY
            INY
            INY
            LDA [q], Y
            STA ZP.ACCL
            INY
            AND [q], Y
            CMP #0xFF
            if (NZ)
            {
                LDA [q], Y
                STA ZP.ACCH
                memberValue();      // TOP2/3 = it
            }
            // this one?
            LDY t3
            LDA [q], Y
            PHA
            INY
            LDA [q], Y
            TAX
            PLA
            LDY #Ast.B
            CMP [x], Y
            if (Z)
            {
                TXA
                INY
                CMP [x], Y
                if (Z) { break; }
            }
            INC ZP.TOP2
            if (Z) { INC ZP.TOP3 }
            CLC
            LDA t3
            ADC #6
            STA t3
            DEC t2
        }
        PLA                         // (the unit)
        LDA ZP.TOP2
        STA FValue0
        LDA ZP.TOP3
        STA FValue1
        STZ FValue2
        STZ FValue3
        PLA
        STA FType
        STZ FLiteral
        SEC
    }

    // TOP2/3 = the member's value at token offset ACC, a constant in the enum's unit (on the
    // stack under this call: unit, then the type); q, t2, t3 kept
    memberValue()
    {
        LDA qL
        PHA
        LDA qH
        PHA
        LDA t2
        PHA
        LDA t3
        PHA
        LDA xL
        PHA
        LDA xH
        PHA
        LDA CurUnit
        PHA
        LDA VarCount
        PHA
        STZ VarCount
        TSX
        LDA 0x010B, X               // the unit (under the 8 and the return)
        STA CurUnit
        TAX
        Decls2.Tokens();
        CLC
        ADC ZP.ACCL
        STA ZP.TOP0
        TYA
        ADC ZP.ACCH
        TAY
        LDA ZP.TOP0
        LDX #1
        STX ZP.ACCL
        STZ ZP.ACCH
        Parse.At();
        Parse.Expression();
        LDA ZP.ACCL
        STA xL
        LDA ZP.ACCH
        STA xH
        Fold();
        if (NC) { LDA #(errMember % 256) LDY #(errMember / 256) fail(); }
        // a number or the enum itself, 0 to 65535
        LDA FType
        Types.IsNumeric();
        if (NC)
        {
            TSX
            LDA 0x010C, X           // the enum's type
            CMP FType
            if (NZ) { LDA #(errMember % 256) LDY #(errMember / 256) fail(); }
        }
        LDA FValue3
        ORA FValue2
        if (NZ) { LDA #(errMember % 256) LDY #(errMember / 256) fail(); }
        LDA FValue0
        STA ZP.TOP2
        LDA FValue1
        STA ZP.TOP3
        PLA
        STA VarCount
        PLA
        STA CurUnit
        PLA
        STA xH
        PLA
        STA xL
        PLA
        STA t3
        PLA
        STA t2
        PLA
        STA qH
        PLA
        STA qL
    }

    // F = the bool Z (1 if set)
    boolOfZ()
    {
        if (Z) { LDA #1 } else { LDA #0 }
        boolOf();
        LDA FValue0
    }

    const string errCast = "the value does not cast to that type";

    // A = the simple type the keyword token A names (Simple); C clear for none
    KeywordType()
    {
        switch (A)
        {
            case Tokens.TKeyword + Tokens.KBool:      { LDA #Types.Bool SEC return; }
            case Tokens.TKeyword + Tokens.KByte:      { LDA #Types.Byte SEC return; }
            case Tokens.TKeyword + Tokens.KChar:      { LDA #Types.Char SEC return; }
            case Tokens.TKeyword + Tokens.KUint:      { LDA #Types.UInt SEC return; }
            case Tokens.TKeyword + Tokens.KInt:       { LDA #Types.Int SEC return; }
            case Tokens.TKeyword + Tokens.KLong:      { LDA #Types.Long SEC return; }
            case Tokens.TKeyword + Tokens.KFloat:     { LDA #Types.Float SEC return; }
            case Tokens.TKeyword + Tokens.KString:    { LDA #Types.String SEC return; }
            case Tokens.TKeyword + Tokens.KFile:      { LDA #Types.File SEC return; }
            case Tokens.TKeyword + Tokens.KDirectory: { LDA #Types.Directory SEC return; }
        }
        CLC
    }

    // A = the type the cast x casts to
    castTo()
    {
        LDY #Ast.E
        LDA [x], Y
        KeywordType();
        if (NC) { NotYetType(); }
    }

    badCast()
    {
        LDA #(errCast % 256)
        LDY #(errCast / 256)
        fail();
    }

    // type(constant) (CastConstant): integers, bools and chars here; floats later
    foldCast()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDY #Ast.A
        Down();
        Fold();
        PLA
        STA xH
        PLA
        STA xL
        if (NC) { return; }
        castTo();
        STA t0                      // to
        CMP #Types.String
        if (Z) { badCast(); }
        LDA FType
        CMP #Types.String
        if (Z) { badCast(); }
        LDA t0
        CMP #Types.Float
        if (Z)
        {
            LDA FType
            CMP #Types.Float
            if (Z) { SEC return; }
            Types.IsNumeric();
            if (NC) { badCast(); }
            ToFloat();
            STZ FLiteral
            SEC
            return;
        }
        LDA FType
        CMP #Types.Float
        if (Z)
        {
            // toward zero, into a byte, uint, int or long that holds it
            LDA t0
            Types.IsNumeric();
            if (NC) { badCast(); }
            LDA FValue0
            STA ZP.NEXT0
            LDA FValue1
            STA ZP.NEXT1
            LDA FValue2
            STA ZP.NEXT2
            LDA FValue3
            STA ZP.NEXT3
            Float.ToLong();
            if (NC) { badCast(); }
            LDA ZP.NEXT0
            STA FValue0
            LDA ZP.NEXT1
            STA FValue1
            LDA ZP.NEXT2
            STA FValue2
            LDA ZP.NEXT3
            STA FValue3
            LDA t0
            Types.Holds();
            if (NC) { badCast(); }
            LDA t0
            STA FType
            STZ FLiteral
            SEC
            return;
        }
        LDA t0
        CMP #Types.Bool
        if (Z)
        {
            LDA FType
            CMP #Types.Bool
            if (NZ) { badCast(); }
            SEC
            return;
        }
        LDA t0
        CMP #Types.Long
        if (Z)
        {
            LDA FType
            CMP #Types.Bool
            if (Z) { badCast(); }
            CMP #Types.Char
            if (Z) { badCast(); }
        }
        LDA FType
        CMP #Types.Long
        if (Z)
        {
            LDA t0
            CMP #Types.Byte
            if (Z) { badCast(); }
            CMP #Types.Char
            if (Z) { badCast(); }
        }
        LDA FValue0
        STA ZP.NEXT0
        LDA FValue1
        STA ZP.NEXT1
        LDA FValue2
        STA ZP.NEXT2
        LDA FValue3
        STA ZP.NEXT3
        LDA t0
        Types.Holds();
        if (NC) { badCast(); }
        LDA t0
        STA FType
        STZ FLiteral
        SEC
    }

    // C set if a value of type A casts to type X (CastCode's errors); floats and enums later
    CastCode()
    {
        STA t2
        STX t3
        LDA t3
        CMP #Types.Float
        if (Z)
        {
            LDA t2
            Types.IsNumber();       // a number casts to float
            return;
        }
        LDA t2
        CMP #Types.Float
        if (Z)
        {
            LDA t3
            Types.IsNumeric();      // a float to byte, uint, int, long
            return;
        }
        LDA t2
        Types.IsEnum();
        if (C)
        {
            LDA t2
            LDX t3
            Types.SameAs();
            if (C) { SEC return; }
            LDA #Types.UInt         // a member's value, a uint
            STA t2
        }
        LDA t3
        Types.IsEnum();
        if (C)
        {
            LDA t2
            CMP #Types.Byte
            if (Z) { SEC return; }
            CMP #Types.UInt
            if (Z) { SEC return; }
            CMP #Types.Int
            if (Z) { SEC return; }
            CLC
            return;
        }
        LDA t3
        CMP #Types.Bool
        if (Z) { LDA t2 CMP #Types.Bool if (Z) { SEC return; } CLC return; }
        CMP #Types.Byte
        if (Z) { byteOrChar(); return; }
        CMP #Types.Char
        if (Z) { byteOrChar(); return; }
        CMP #Types.UInt
        if (Z) { LDA t2 CMP #Types.String if (C) { CLC return; } CMP #Types.Bool if (C) { SEC return; } CLC return; }
        CMP #Types.Int
        if (Z) { LDA t2 CMP #Types.String if (C) { CLC return; } CMP #Types.Bool if (C) { SEC return; } CLC return; }
        CMP #Types.Long
        if (Z)
        {
            LDA t2
            CMP #Types.Byte
            if (Z) { SEC return; }
            CMP #Types.UInt
            if (Z) { SEC return; }
            CMP #Types.Int
            if (Z) { SEC return; }
            CMP #Types.Long
            if (Z) { SEC return; }
        }
        CLC
    }

    // from t2 to byte or char: bool, byte, char, uint, int
    byteOrChar()
    {
        LDA t2
        CMP #Types.Bool
        if (C)
        {
            CMP #(Types.Int + 1)
            if (NC) { SEC return; }
        }
        CLC
    }

    const string errUnary = "the operator is not defined on that type";

    // A = the type of the unary x: - a byte is an int, - a uint a long; ! a bool; ~ a byte, uint,
    // int or flags
    inferUnary()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        LDA #Types.None
        STA expected
        LDY #Ast.A
        Down();
        Infer();
        STA t1
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        CMP #Tokens.SMinus
        if (Z)
        {
            LDA t1
            CMP #Types.Byte
            if (Z) { LDA #Types.Int return; }
            CMP #Types.UInt
            if (Z) { LDA #Types.Long return; }
            Types.IsNumber();
            if (C) { LDA t1 return; }
            badUnary();
        }
        CMP #Tokens.SPlus
        if (Z)
        {
            LDA t1
            Types.IsNumber();
            if (C) { LDA t1 return; }
            badUnary();
        }
        CMP #Tokens.SNot
        if (Z)
        {
            LDA t1
            CMP #Types.Bool
            if (Z) { return; }
            badUnary();
        }
        LDA t1
        CMP #Types.Byte
        if (Z) { return; }
        CMP #Types.UInt
        if (Z) { return; }
        CMP #Types.Int
        if (Z) { return; }
        CMP #Types.Long
        if (Z) { return; }
        Types.Kind();
        CMP #Types.KFlags
        if (Z) { LDA t1 return; }
        badUnary();
    }

    badUnary()
    {
        LDA #(errUnary % 256)
        LDY #(errUnary / 256)
        fail();
    }

    // F (an integer) as a float: its bits, the nearest single (ties to even) (FloatBits)
    ToFloat()
    {
        LDA #Types.Float
        STA FType
        LDA FValue3
        AND #0x80
        STA t3                      // the sign
        if (NZ)
        {
            SEC
            LDA #0
            SBC FValue0
            STA FValue0
            LDA #0
            SBC FValue1
            STA FValue1
            LDA #0
            SBC FValue2
            STA FValue2
            LDA #0
            SBC FValue3
            STA FValue3
        }
        LDA FValue0
        ORA FValue1
        ORA FValue2
        ORA FValue3
        if (Z) { return; }          // 0: all bits 0
        // normalise: bit 31 set, the exponent 127 + 31 less each shift
        LDA #(127 + 31)
        STA t2
        loop
        {
            LDA FValue3
            if (MI) { break; }
            ASL FValue0
            ROL FValue1
            ROL FValue2
            ROL FValue3
            DEC t2
        }
        // 24 bits kept (FValue1..3), FValue0 rounds: above half up, half to even
        LDA FValue0
        CMP #0x80
        if (Z)
        {
            LDA FValue1
            AND #1
            if (NZ) { roundUp(); }
        }
        else
        {
            if (C) { roundUp(); }
        }
        // sign, exponent (8 bits), mantissa (23 bits, the top bit dropped)
        LDA FValue1
        STA FValue0
        LDA FValue2
        STA FValue1
        LDA FValue3
        ASL A                       // the top bit out
        LSR t2                      // the exponent's low bit into C
        ROR A
        STA FValue2
        LDA t2
        ORA t3
        STA FValue3
    }

    // FValue1..3 + 1 (a carry out: 2^24, the exponent one more)
    roundUp()
    {
        INC FValue1
        if (Z)
        {
            INC FValue2
            if (Z)
            {
                INC FValue3
                if (Z)
                {
                    LDA #0x80
                    STA FValue3
                    INC t2
                }
            }
        }
    }

    // ---- constants ----

    const string errSelf     = "the constant depends on itself";
    const string errConstant = "a constant's value must be a constant expression";
    const string errFit      = "the value does not fit the constant's type";
    const string errZero     = "a division by zero";
    const string errShift    = "a shift's count is 0 to 15";
    const string errShiftL   = "a shift's count is 0 to 31";
    const string errPrivate  = "is private";

    // C set (ACC the declaration) if the name ACC is a declaration of kind X as Find finds it:
    // the current unit's, else the one other unit's public one
    FindDecl()
    {
        STX t2
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA CurUnit
        InUnit();
        if (C) { PLA PLA SEC return; }
        IsPublic();
        if (NC) { PLA PLA CLC return; }
        STZ t3                      // found in how many
        LDX #0
        loop
        {
            CPX Decls2.FileCount
            if (Z) { break; }
            CPX CurUnit
            if (NZ)
            {
                PHX
                TSX
                LDA 0x0103, X
                STA ZP.ACCH
                LDA 0x0104, X
                STA ZP.ACCL
                PLX
                PHX
                TXA
                LDX t2
                InUnit();
                PLX
                if (C)
                {
                    INC t3
                    LDA ZP.ACCL
                    STA t0
                    LDA ZP.ACCH
                    STA t1
                }
            }
            INX
        }
        PLA
        PLA
        LDA t3
        if (Z) { CLC return; }
        CMP #1
        if (NZ) { LDA #(errAmbiguous % 256) LDY #(errAmbiguous / 256) fail(); }
        LDA t0
        STA ZP.ACCL
        LDA t1
        STA ZP.ACCH
        SEC
    }

    // F = the value of the const ACC, in its own type (ConstValue); C set
    ConstValue()
    {
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FDone
        if (NZ)
        {
            LDY #Decls2.OType
            LDA [ZP.IDX], Y
            STA FType
            INY
            LDA [ZP.IDX], Y
            STA FValue0
            INY
            LDA [ZP.IDX], Y
            STA FValue1
            INY
            LDA [ZP.IDX], Y
            STA FValue2
            INY
            LDA [ZP.IDX], Y
            STA FValue3
            STZ FLiteral
            SEC
            return;
        }
        LDA [ZP.IDX], Y
        AND #Decls2.FBusy
        if (NZ) { LDA #(errSelf % 256) LDY #(errSelf / 256) fail(); }
        LDA [ZP.IDX], Y
        ORA #Decls2.FBusy
        STA [ZP.IDX], Y
        // in its unit, no variables in scope
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA CurUnit
        PHA
        LDA VarCount
        PHA
        LDA xL
        PHA
        LDA xH
        PHA
        STZ VarCount
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        STA CurUnit
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        // its type (kind, name, place, type, value: 2 bytes each after the kind)
        LDY #7
        LDA [q], Y
        PHA
        INY
        LDA [q], Y
        PHA                         // its value's tokens
        LDY #5
        LDA [q], Y
        STA ZP.ACCL
        INY
        LDA [q], Y
        STA ZP.ACCH
        LDA CurUnit
        typeAt();
        STA t3                      // its type
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        LDA t3
        PHA
        LDX CurUnit
        Decls2.Tokens();
        CLC
        ADC ZP.ACCL
        STA ZP.TOP0
        TYA
        ADC ZP.ACCH
        TAY
        LDA ZP.TOP0
        LDX #1
        STX ZP.ACCL
        STZ ZP.ACCH
        Parse.At();
        Parse.Expression();         // ACC the node
        LDA ZP.ACCL
        STA xL
        LDA ZP.ACCH
        STA xH
        Fold();
        if (NC) { LDA #(errConstant % 256) LDY #(errConstant / 256) fail(); }
        PLA
        STA t3                      // its type
        // it must fit: a number the type holds, else the same type
        Types.IsNumeric();
        if (C)
        {
            LDA FType
            Types.IsNumeric();
            if (NC) { notFit(); }
            LDA FValue0
            STA ZP.NEXT0
            LDA FValue1
            STA ZP.NEXT1
            LDA FValue2
            STA ZP.NEXT2
            LDA FValue3
            STA ZP.NEXT3
            LDA t3
            Types.Holds();
            if (NC) { notFit(); }
        }
        else
        {
            LDA t3
            CMP #Types.Float
            if (Z)
            {
                // a number becomes the float nearest it
                LDA FType
                Types.IsNumeric();
                if (C)
                {
                    ToFloat();
                    LDA #Types.Float
                    STA t3
                }
            }
            LDA FType
            LDX t3
            Types.SameAs();
            if (NC) { notFit(); }
        }
        LDA t3
        STA FType
        STZ FLiteral
        PLA
        STA xH
        PLA
        STA xL
        PLA
        STA VarCount
        PLA
        STA CurUnit
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #(0xFF - Decls2.FBusy)
        STA [ZP.IDX], Y
        // kept, but for a string's (its text is in the trees' area, which the next method empties)
        LDA FType
        CMP #Types.String
        if (Z) { SEC return; }
        LDA [ZP.IDX], Y
        ORA #Decls2.FDone
        STA [ZP.IDX], Y
        LDY #Decls2.OType
        LDA FType
        STA [ZP.IDX], Y
        INY
        LDA FValue0
        STA [ZP.IDX], Y
        INY
        LDA FValue1
        STA [ZP.IDX], Y
        INY
        LDA FValue2
        STA [ZP.IDX], Y
        INY
        LDA FValue3
        STA [ZP.IDX], Y
        SEC
    }

    notFit()
    {
        LDA #(errFit % 256)
        LDY #(errFit / 256)
        fail();
    }

    // Unit.Name: that unit's const (C set, F its value); C clear for anything else
    foldMember()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        LDA [ZP.IDY]
        CMP #Ast.XName
        if (NZ) { CLC return; }
        LDY #Ast.A
        LDA [ZP.IDY], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDY], Y
        STA ZP.ACCH
        IsUnitName();
        if (NC)
        {
            enumMember();
            return;
        }
        PHA
        LDY #Ast.B
        Field();
        PLA
        LDX #Decls.KConst
        InUnit();
        if (NC) { enumMember(); return; }
        Decls2.InfoOf();
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        CMP CurUnit
        if (NZ)
        {
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            LDY #Decls2.OName
            LDA [ZP.IDX], Y
            PHA
            INY
            LDA [ZP.IDX], Y
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            IsPublic();
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            if (NC) { LDA #(errPrivate % 256) LDY #(errPrivate / 256) fail(); }
        }
        ConstValue();
    }

    // -x, +x, !x of a constant x (Fold's UnaryExpr); ~ later
    foldUnary()
    {
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        PHA
        LDA xL
        PHA
        LDA xH
        PHA
        LDY #Ast.A
        Down();
        Fold();
        PLA
        STA xH
        PLA
        STA xL
        PLA
        if (NC) { return; }
        CMP #Tokens.SMinus
        if (Z)
        {
            LDA FType
            CMP #Types.Float
            if (Z)
            {
                LDA FValue3
                EOR #0x80
                STA FValue3
                SEC
                return;
            }
            Types.IsNumeric();
            if (NC) { CLC return; }
            SEC
            LDA #0
            SBC FValue0
            STA FValue0
            LDA #0
            SBC FValue1
            STA FValue1
            LDA #0
            SBC FValue2
            STA FValue2
            LDA #0
            SBC FValue3
            STA FValue3
            literal();
            return;
        }
        CMP #Tokens.SPlus
        if (Z)
        {
            LDA FType
            Types.IsNumber();
            return;
        }
        CMP #Tokens.SNot
        if (Z)
        {
            LDA FType
            CMP #Types.Bool
            if (NZ) { CLC return; }
            LDA FValue0
            EOR #1
            STA FValue0
            SEC
            return;
        }
        // ~: a flags' within 16 bits; a number's as its type (a literal's as an int's)
        LDA FType
        Types.Kind();
        CMP #Types.KFlags
        if (Z)
        {
            LDA FValue0
            EOR #0xFF
            STA FValue0
            LDA FValue1
            EOR #0xFF
            STA FValue1
            SEC
            return;
        }
        LDA FType
        Types.IsNumeric();
        if (NC) { CLC return; }
        LDX #3
        loop
        {
            LDA FValue0, X
            EOR #0xFF
            STA FValue0, X
            DEX
            if (MI) { break; }
        }
        LDA FLiteral
        if (NZ) { literal(); return; }
        LDA FType
        CMP #Types.Byte
        if (Z) { STZ FValue1 STZ FValue2 STZ FValue3 SEC return; }
        CMP #Types.UInt
        if (Z) { STZ FValue2 STZ FValue3 }
        SEC
    }

    // l op r of constants (Fold's BinaryExpr, FoldBinary): integers, bools and chars here
    foldBinary()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDY #Ast.A
        Down();
        Fold();
        if (NC)
        {
            PLA
            STA xH
            PLA
            STA xL
            CLC
            return;
        }
        // the left's value kept (and its text)
        LDA FTextL
        PHA
        LDA FTextH
        PHA
        LDA FValue0
        PHA
        LDA FValue1
        PHA
        LDA FValue2
        PHA
        LDA FValue3
        PHA
        LDA FType
        PHA
        LDA FLiteral
        PHA
        TSX
        LDA 0x010A, X
        STA xL
        LDA 0x0109, X
        STA xH
        LDY #Ast.B
        Down();
        Fold();
        if (NC)
        {
            PLA
            PLA
            PLA
            PLA
            PLA
            PLA
            PLA
            PLA
            PLA
            STA xH
            PLA
            STA xL
            CLC
            return;
        }
        // NEXT the left, TOP the right
        LDA FValue0
        STA ZP.TOP0
        LDA FValue1
        STA ZP.TOP1
        LDA FValue2
        STA ZP.TOP2
        LDA FValue3
        STA ZP.TOP3
        LDA FType
        STA t1                      // the right's type
        PLA
        STA t3                      // the left's literal
        PLA
        STA t0                      // the left's type
        PLA
        STA ZP.NEXT3
        PLA
        STA ZP.NEXT2
        PLA
        STA ZP.NEXT1
        PLA
        STA ZP.NEXT0
        PLA
        STA leftTextH
        PLA
        STA leftTextL
        PLA
        STA xH
        PLA
        STA xL
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        STA t2                      // the operator
        LDA t0
        CMP #Types.Float
        if (Z) { foldFloats(); return; }
        LDA t1
        CMP #Types.Float
        if (Z) { foldFloats(); return; }
        LDA t0
        Types.IsNumeric();
        if (C)
        {
            LDA t1
            Types.IsNumeric();
            if (C) { foldNumbers(); return; }
        }
        LDA t0
        Types.IsEnum();
        if (C)
        {
            // the same enum: == and !=; flags' & | ^ too
            LDA t0
            LDX t1
            Types.SameAs();
            if (NC) { CLC return; }
            LDA t2
            CMP #Tokens.SEqEq
            if (Z) { LDA ZP.NEXT0 CMP ZP.TOP0 if (Z) { LDA ZP.NEXT1 CMP ZP.TOP1 } boolOfZ(); return; }
            CMP #Tokens.SNotEq
            if (Z) { LDA ZP.NEXT0 CMP ZP.TOP0 if (Z) { LDA ZP.NEXT1 CMP ZP.TOP1 } boolOfZ(); EOR #1 boolOf(); return; }
            LDA t0
            Types.Kind();
            CMP #Types.KFlags
            if (NZ) { CLC return; }
            LDA t2
            Expr.isBitwise();
            if (NC) { CLC return; }
            LDA t2
            CMP #Tokens.SAnd
            if (Z) { LDA ZP.NEXT0 AND ZP.TOP0 STA FValue0 LDA ZP.NEXT1 AND ZP.TOP1 STA FValue1 }
            CMP #Tokens.SOr
            if (Z) { LDA ZP.NEXT0 ORA ZP.TOP0 STA FValue0 LDA ZP.NEXT1 ORA ZP.TOP1 STA FValue1 }
            LDA t2
            CMP #Tokens.SXor
            if (Z) { LDA ZP.NEXT0 EOR ZP.TOP0 STA FValue0 LDA ZP.NEXT1 EOR ZP.TOP1 STA FValue1 }
            STZ FValue2
            STZ FValue3
            LDA t0
            STA FType
            STZ FLiteral
            SEC
            return;
        }
        LDA t0
        CMP #Types.Bool
        if (Z)
        {
            LDA t1
            CMP #Types.Bool
            if (Z)
            {
                LDA t2
                CMP #Tokens.SAndAnd
                if (Z) { LDA ZP.NEXT0 AND ZP.TOP0 boolOf(); return; }
                CMP #Tokens.SOrOr
                if (Z) { LDA ZP.NEXT0 ORA ZP.TOP0 boolOf(); return; }
                CMP #Tokens.SEqEq
                if (Z) { LDA ZP.NEXT0 EOR ZP.TOP0 EOR #1 boolOf(); return; }
                CMP #Tokens.SNotEq
                if (Z) { LDA ZP.NEXT0 EOR ZP.TOP0 boolOf(); return; }
                CLC
                return;
            }
        }
        LDA t0
        CMP #Types.Char
        if (Z)
        {
            LDA t1
            CMP #Types.Char
            if (Z)
            {
                LDA t2
                CMP #Tokens.SPlus
                if (NZ) { compareNumbers(); return; }
            }
        }
        LDA t0
        stringOrChar();
        if (C)
        {
            LDA t1
            stringOrChar();
            if (C) { foldStrings(); return; }
        }
        CLC
    }

    const byte leftTextL = 0x8B;            // foldBinary's left text
    const byte leftTextH = 0x8C;

    // NEXT op (t2) TOP where one is a float (t0, t1 their types), both numbers (FoldBinary's
    // float part): + - * / a float, the comparisons a bool; C clear for anything else
    foldFloats()
    {
        LDA t0
        Types.IsNumber();
        if (NC) { CLC return; }
        LDA t1
        Types.IsNumber();
        if (NC) { CLC return; }
        LDA t0
        CMP #Types.Float
        if (NZ) { Float.FromLong(); }
        LDA t1
        CMP #Types.Float
        if (NZ)
        {
            LDX #3
            loop { LDA ZP.NEXT0, X PHA LDA ZP.TOP0, X STA ZP.NEXT0, X DEX if (MI) { break; } }
            Float.FromLong();
            LDX #0
            loop { LDA ZP.NEXT0, X STA ZP.TOP0, X PLA STA ZP.NEXT0, X INX CPX #4 if (Z) { break; } }
        }
        LDA t2
        CMP #Tokens.SPlus
        if (Z) { Float.Add(); floatResult(); return; }
        CMP #Tokens.SMinus
        if (Z) { Float.Sub(); floatResult(); return; }
        CMP #Tokens.STimes
        if (Z) { Float.Mul(); floatResult(); return; }
        CMP #Tokens.SDivide
        if (Z) { Float.Div(); floatResult(); return; }
        CMP #Tokens.SEqEq
        if (Z) { Float.EQ(); boolFromC(); return; }
        CMP #Tokens.SNotEq
        if (Z) { Float.NE(); boolFromC(); return; }
        CMP #Tokens.SLess
        if (Z) { Float.LT(); boolFromC(); return; }
        CMP #Tokens.SLessEq
        if (Z) { Float.LE(); boolFromC(); return; }
        CMP #Tokens.SGreater
        if (Z) { Float.GT(); boolFromC(); return; }
        CMP #Tokens.SGreaterEq
        if (Z) { Float.GE(); boolFromC(); return; }
        CLC
    }

    // F = NEXT, a float; C set
    floatResult()
    {
        LDA ZP.NEXT0
        STA FValue0
        LDA ZP.NEXT1
        STA FValue1
        LDA ZP.NEXT2
        STA FValue2
        LDA ZP.NEXT3
        STA FValue3
        LDA #Types.Float
        STA FType
        STZ FLiteral
        SEC
    }

    const string errLongText = "the string is longer than 255 characters";

    // l op r, each a string or a char (FoldBinary's string part): + the two joined; == and !=
    // of two strings; C clear for anything else
    foldStrings()
    {
        LDA t2
        CMP #Tokens.SPlus
        if (Z)
        {
            // the lengths: a char's 1
            LDA #1
            STA ZP.TOP2             // the left's
            LDA t0
            CMP #Types.Char
            if (NZ) { LDA [leftTextL] STA ZP.TOP2 }
            LDA #1
            STA ZP.TOP3             // the right's
            LDA t1
            CMP #Types.Char
            if (NZ) { LDA [FTextL] STA ZP.TOP3 }
            CLC
            LDA ZP.TOP2
            ADC ZP.TOP3
            if (C) { LDA #(errLongText % 256) LDY #(errLongText / 256) fail(); }
            PHA
            CLC
            ADC #1
            LDY #0
            if (C) { INY }
            Ast.Bytes();            // IDX the new text
            if (NC) { Pass.OutOfMemory(); }
            PLA
            STA [ZP.IDX]
            // the left's characters
            LDY #1
            LDA t0
            CMP #Types.Char
            if (Z)
            {
                LDA ZP.NEXT0
                STA [ZP.IDX], Y
                INY
            }
            else
            {
                LDX #0
                loop
                {
                    CPX ZP.TOP2
                    if (Z) { break; }
                    PHY
                    INX
                    TXA
                    TAY
                    LDA [leftTextL], Y
                    PLY
                    STA [ZP.IDX], Y
                    INY
                }
            }
            // the right's
            LDA t1
            CMP #Types.Char
            if (Z)
            {
                LDA ZP.TOP0
                STA [ZP.IDX], Y
            }
            else
            {
                LDX #0
                loop
                {
                    CPX ZP.TOP3
                    if (Z) { break; }
                    PHY
                    INX
                    TXA
                    TAY
                    LDA [FTextL], Y
                    PLY
                    STA [ZP.IDX], Y
                    INY
                }
            }
            LDA ZP.IDXL
            STA FTextL
            LDA ZP.IDXH
            STA FTextH
            LDA #Types.String
            STA FType
            STZ FLiteral
            SEC
            return;
        }
        // == and != of two strings
        LDA t0
        CMP #Types.String
        if (NZ) { CLC return; }
        LDA t1
        CMP #Types.String
        if (NZ) { CLC return; }
        LDA t2
        CMP #Tokens.SEqEq
        if (NZ)
        {
            CMP #Tokens.SNotEq
            if (NZ) { CLC return; }
        }
        // the same text: 1
        LDA [leftTextL]
        CMP [FTextL]
        if (NZ) { LDA #0 }
        else
        {
            TAY
            loop
            {
                CPY #0
                if (Z) { LDA #1 break; }
                LDA [leftTextL], Y
                CMP [FTextL], Y
                if (NZ) { LDA #0 break; }
                DEY
            }
        }
        LDX t2
        CPX #Tokens.SNotEq
        if (Z) { EOR #1 }
        boolOf();
    }

    // F = the bool A (0 or 1); C set
    boolOf()
    {
        AND #1
        STA FValue0
        STZ FValue1
        STZ FValue2
        STZ FValue3
        LDA #Types.Bool
        STA FType
        STZ FLiteral
        SEC
    }

    // NEXT op (t2) TOP, both integers (left type t0, literal t3): F the result; C set, or C clear
    // for an operator that does not fold
    foldNumbers()
    {
        LDA t2
        CMP #Tokens.SPlus
        if (Z) { Long.Add(); numberResult(); return; }
        CMP #Tokens.SMinus
        if (Z) { Long.Sub(); numberResult(); return; }
        CMP #Tokens.STimes
        if (Z) { Long.Mul(); numberResult(); return; }
        CMP #Tokens.SDivide
        if (Z)
        {
            Long.Div();
            if (NC) { LDA #(errZero % 256) LDY #(errZero / 256) fail(); }
            numberResult();
            return;
        }
        CMP #Tokens.SMod
        if (Z)
        {
            Long.Mod();
            if (NC) { LDA #(errZero % 256) LDY #(errZero / 256) fail(); }
            numberResult();
            return;
        }
        CMP #Tokens.SAnd
        if (Z)
        {
            LDX #3
            loop { LDA ZP.NEXT0, X AND ZP.TOP0, X STA ZP.NEXT0, X DEX if (MI) { break; } }
            numberResult();
            return;
        }
        CMP #Tokens.SOr
        if (Z)
        {
            LDX #3
            loop { LDA ZP.NEXT0, X ORA ZP.TOP0, X STA ZP.NEXT0, X DEX if (MI) { break; } }
            numberResult();
            return;
        }
        CMP #Tokens.SXor
        if (Z)
        {
            LDX #3
            loop { LDA ZP.NEXT0, X EOR ZP.TOP0, X STA ZP.NEXT0, X DEX if (MI) { break; } }
            numberResult();
            return;
        }
        CMP #Tokens.SShiftLeft
        if (Z) { foldShift(); return; }
        CMP #Tokens.SShiftRight
        if (Z) { foldShift(); return; }
        compareNumbers();
    }

    // F = NEXT as an integer literal (Literal); C set
    numberResult()
    {
        LDA ZP.NEXT0
        STA FValue0
        LDA ZP.NEXT1
        STA FValue1
        LDA ZP.NEXT2
        STA FValue2
        LDA ZP.NEXT3
        STA FValue3
        literal();
    }

    // NEXT << TOP or NEXT >> TOP: in 32 bits for a long, else 16 (an int not a literal: signed
    // again); the count 0 to 15 (0 to 31 for a long)
    foldShift()
    {
        LDA t0
        Types.Kind();
        CMP #Types.KLong
        if (Z)
        {
            LDA ZP.TOP1
            ORA ZP.TOP2
            ORA ZP.TOP3
            if (NZ) { shiftCountL(); }
            LDA ZP.TOP0
            CMP #32
            if (C) { shiftCountL(); }
        }
        else
        {
            LDA ZP.TOP1
            ORA ZP.TOP2
            ORA ZP.TOP3
            if (NZ) { shiftCount(); }
            LDA ZP.TOP0
            CMP #16
            if (C) { shiftCount(); }
            STZ ZP.NEXT2
            STZ ZP.NEXT3
        }
        LDX ZP.TOP0
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA t2
            CMP #Tokens.SShiftLeft
            if (Z)
            {
                ASL ZP.NEXT0
                ROL ZP.NEXT1
                ROL ZP.NEXT2
                ROL ZP.NEXT3
            }
            else
            {
                LSR ZP.NEXT3
                ROR ZP.NEXT2
                ROR ZP.NEXT1
                ROR ZP.NEXT0
            }
            DEX
        }
        LDA t0
        Types.Kind();
        CMP #Types.KLong
        if (NZ)
        {
            STZ ZP.NEXT2
            STZ ZP.NEXT3
            CMP #Types.KInt
            if (Z)
            {
                LDA t3
                if (Z)
                {
                    // (short)v
                    LDA ZP.NEXT1
                    if (MI)
                    {
                        LDA #0xFF
                        STA ZP.NEXT2
                        STA ZP.NEXT3
                    }
                }
            }
        }
        numberResult();
    }

    shiftCount()
    {
        LDA #(errShift % 256)
        LDY #(errShift / 256)
        fail();
    }
    shiftCountL()
    {
        LDA #(errShiftL % 256)
        LDY #(errShiftL / 256)
        fail();
    }

    // NEXT compared with TOP by the operator t2 (signed, 32 bits): F the bool; C clear for an
    // operator that is not a comparison
    compareNumbers()
    {
        LDA t2
        CMP #Tokens.SEqEq
        if (Z) { Long.EQ(); boolFromC(); return; }
        CMP #Tokens.SNotEq
        if (Z) { Long.NE(); boolFromC(); return; }
        CMP #Tokens.SLess
        if (Z) { Long.LT(); boolFromC(); return; }
        CMP #Tokens.SLessEq
        if (Z) { Long.LE(); boolFromC(); return; }
        CMP #Tokens.SGreater
        if (Z) { Long.GT(); boolFromC(); return; }
        CMP #Tokens.SGreaterEq
        if (Z) { Long.GE(); boolFromC(); return; }
        CLC
    }

    boolFromC()
    {
        LDA #0
        ROL A
        boolOf();
    }

    // the value F as an integer literal (Literal)
    literal()
    {
        LDA FValue0
        STA ZP.NEXT0
        LDA FValue1
        STA ZP.NEXT1
        LDA FValue2
        STA ZP.NEXT2
        LDA FValue3
        STA ZP.NEXT3
        Types.OfLiteral();
        STA FType
        LDA #1
        STA FLiteral
        SEC
    }

    const string errLong = "the constant does not fit a long";

    // A = the type a constant F has where expected is wanted (TypeOfConstant)
    typeOfConstant()
    {
        LDA FType
        Types.IsNumeric();
        if (NC) { LDA FType return; }
        LDA expected
        Types.Kind();
        CMP #Types.KFloat
        if (Z) { LDA #Types.Float return; }
        LDA expected
        CMP #Types.None
        if (NZ)
        {
            Types.IsNumeric();
            if (C)
            {
                LDA FValue0
                STA ZP.NEXT0
                LDA FValue1
                STA ZP.NEXT1
                LDA FValue2
                STA ZP.NEXT2
                LDA FValue3
                STA ZP.NEXT3
                LDA expected
                Types.Holds();
                if (C)
                {
                    LDA FLiteral
                    if (NZ) { LDA expected return; }
                    LDA FType
                    Types.Kind();
                    CMP #Types.KLong
                    if (NZ) { LDA expected return; }
                }
            }
        }
        LDA FLiteral
        if (NZ)
        {
            LDA FValue0
            STA ZP.NEXT0
            LDA FValue1
            STA ZP.NEXT1
            LDA FValue2
            STA ZP.NEXT2
            LDA FValue3
            STA ZP.NEXT3
            Types.OfLiteral();
            return;
        }
        LDA FType
    }

    // ---- binary operators ----

    // Binary's state (zero page 0x80-0x89: hc2 has no emitter)
    const byte binSlots = 0x80;
    const uint bin      = 0x80;             // the binary node
    const byte binL     = 0x80;
    const byte binH     = 0x81;
    const byte BinOp    = 0x82;             // its operator (a Tokens symbol)
    const byte opExp    = 0x83;             // its operands' expected type
    const byte BinLeft  = 0x84;             // its operands' types
    const byte BinRight = 0x85;
    const byte BinWork  = 0x86;             // the type it works in
    const byte binFl    = 0x87;             // its operands fold (1)
    const byte binFr    = 0x88;
    const byte binExp   = 0x89;             // expected, as Binary found it
    const byte binResult = 0x8A;
    const byte binState = 10;               // the bytes Infer keeps around a nested Binary

    const string errOperator = "the operator is not defined on these types";

    // A = the type of the binary x where expected is wanted, Binary's state kept (Infer's case)
    InferBinary()
    {
        LDX #0
        loop
        {
            LDA binSlots, X
            PHA
            INX
            CPX #binState
            if (Z) { break; }
        }
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        Binary();
        STA binResult
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        LDX #(binState - 1)
        loop
        {
            PLA
            STA binSlots, X
            DEX
            if (MI) { break; }
        }
        LDA binResult
    }

    // C set for + - * / %
    isArithmetic()
    {
        CMP #Tokens.SPlus
        if (C)
        {
            CMP #(Tokens.SMod + 1)
            if (NC) { SEC return; }
        }
        CLC
    }

    // C set for & | ^
    isBitwise()
    {
        CMP #Tokens.SAnd
        if (C)
        {
            CMP #(Tokens.SXor + 1)
            if (NC) { SEC return; }
        }
        CLC
    }

    // C set for == != < <= > >=
    IsComparison()
    {
        CMP #Tokens.SEqEq
        if (Z) { SEC return; }
        CMP #Tokens.SNotEq
        if (Z) { SEC return; }
        CMP #Tokens.SLessEq
        if (Z) { SEC return; }
        CMP #Tokens.SGreaterEq
        if (Z) { SEC return; }
        CMP #Tokens.SLess
        if (Z) { SEC return; }
        CMP #Tokens.SGreater
        if (Z) { SEC return; }
        CLC
    }

    // x = the field Y of the binary
    operand()
    {
        LDA binL
        STA xL
        LDA binH
        STA xH
        Down();
    }

    // A = the binary x's result type where expected is wanted; BinLeft, BinRight, BinWork its
    // operands' types and the type it works in (Binary, OperandTypes). x and expected as they were.
    Binary()
    {
        LDA xL
        STA binL
        LDA xH
        STA binH
        LDA expected
        STA binExp
        LDY #Ast.E
        LDA [x], Y
        AND #0x7F
        STA BinOp
        // the operands' expected: an arithmetic or bitwise operator's, when a number is wanted
        LDA #Types.None
        STA opExp
        LDA BinOp
        isArithmetic();
        if (NC)
        {
            LDA BinOp
            isBitwise();
        }
        if (C)
        {
            LDA expected
            CMP #Types.None
            if (NZ)
            {
                Types.IsNumber();
                if (C) { LDA expected STA opExp }
            }
        }
        // OperandTypes: a constant side takes the other side's type
        LDY #Ast.A
        operand();
        Fold();
        LDA #0
        ROL A
        STA binFl
        LDY #Ast.B
        operand();
        Fold();
        LDA #0
        ROL A
        STA binFr
        LDA binFl
        if (NZ)
        {
            LDA binFr
            if (Z)
            {
                LDY #Ast.B
                operand();
                LDA opExp
                STA expected
                Infer();
                STA BinRight
                LDY #Ast.A
                operand();
                LDA BinRight
                constantBeside();
                STA BinLeft
                binaryEnd();
                return;
            }
        }
        LDA binFr
        if (NZ)
        {
            LDA binFl
            if (Z)
            {
                LDY #Ast.A
                operand();
                LDA opExp
                STA expected
                Infer();
                STA BinLeft
                LDY #Ast.B
                operand();
                LDA BinLeft
                constantBeside();
                STA BinRight
                binaryEnd();
                return;
            }
        }
        LDY #Ast.A
        operand();
        LDA opExp
        STA expected
        Infer();
        STA BinLeft
        LDY #Ast.B
        operand();
        LDA opExp
        STA expected
        Infer();
        STA BinRight
        binaryEnd();
    }

    // A = the result (rules); x and expected as Binary found them
    binaryEnd()
    {
        // a long's shift count is not a long: a constant count takes its own type
        LDA BinOp
        CMP #Tokens.SShiftLeft
        if (NZ) { CMP #Tokens.SShiftRight }
        if (Z)
        {
            LDA BinLeft
            Types.Kind();
            CMP #Types.KLong
            if (Z)
            {
                LDY #Ast.B
                operand();
                Fold();
                if (C)
                {
                    LDA #Types.None
                    STA expected
                    typeOfConstant();
                    STA BinRight
                }
            }
        }
        rules();
        PHA
        LDA binExp
        STA expected
        LDA binL
        STA xL
        LDA binH
        STA xH
        PLA
    }

    // A = the constant x's type beside an operand of type A: TypeOfConstant(f, A.IsNumber ? A : opExp)
    constantBeside()
    {
        PHA
        Types.IsNumber();
        PLA
        if (NC) { LDA opExp }
        STA expected
        Fold();
        typeOfConstant();
    }

    // Binary's rules on BinOp, BinLeft, BinRight: A = the result, BinWork set
    rules()
    {
        // float: + - * / and the comparisons
        LDA BinLeft
        Types.Kind();
        CMP #Types.KFloat
        if (NZ)
        {
            LDA BinRight
            Types.Kind();
            CMP #Types.KFloat
        }
        if (Z)
        {
            LDA BinLeft
            Types.IsNumber();
            if (C)
            {
                LDA BinRight
                Types.IsNumber();
                if (C)
                {
                    LDA #Types.Float
                    STA BinWork
                    LDA BinOp
                    CMP #Tokens.SMod
                    if (NZ)
                    {
                        isArithmetic();
                        if (C) { LDA #Types.Float return; }
                    }
                    LDA BinOp
                    IsComparison();
                    if (C) { LDA #Types.Bool return; }
                    badOperator();
                }
            }
        }
        // && ||
        LDA BinOp
        CMP #Tokens.SAndAnd
        if (NZ) { CMP #Tokens.SOrOr }
        if (Z)
        {
            LDA BinLeft
            CMP #Types.Bool
            if (NZ) { badOperator(); }
            LDA BinRight
            CMP #Types.Bool
            if (NZ) { badOperator(); }
            LDA #Types.Bool
            STA BinWork
            return;
        }
        // + on strings and chars
        LDA BinOp
        CMP #Tokens.SPlus
        if (Z)
        {
            LDA BinLeft
            stringOrChar();
            if (C)
            {
                LDA BinRight
                stringOrChar();
                if (C)
                {
                    LDA #Types.String
                    STA BinWork
                    return;
                }
            }
        }
        // arithmetic: the types' meeting
        LDA BinOp
        isArithmetic();
        if (C)
        {
            meet();
            STA BinWork
            return;
        }
        // enums and flags
        LDA BinLeft
        Types.IsEnum();
        if (NC)
        {
            LDA BinRight
            Types.IsEnum();
        }
        if (C)
        {
            LDA BinLeft
            LDX BinRight
            Types.SameAs();
            if (NC) { badOperator(); }
            LDA BinLeft
            STA BinWork
            LDA BinOp
            CMP #Tokens.SEqEq
            if (Z) { LDA #Types.Bool return; }
            CMP #Tokens.SNotEq
            if (Z) { LDA #Types.Bool return; }
            isBitwise();
            if (C)
            {
                LDA BinLeft
                Types.Kind();
                CMP #Types.KFlags
                if (Z) { LDA BinLeft return; }
            }
            badOperator();
        }
        // & | ^: byte and byte stay a byte
        LDA BinOp
        isBitwise();
        if (C)
        {
            LDA BinLeft
            CMP #Types.Byte
            if (Z)
            {
                LDA BinRight
                CMP #Types.Byte
                if (Z)
                {
                    STA BinWork
                    return;
                }
            }
            meet();
            STA BinWork
            return;
        }
        // << >>
        LDA BinOp
        CMP #Tokens.SShiftLeft
        if (NZ) { CMP #Tokens.SShiftRight }
        if (Z)
        {
            LDA BinLeft
            Types.Kind();
            CMP #Types.KLong
            if (NZ)
            {
                LDA BinLeft
                shiftable();
                if (NC) { badOperator(); }
            }
            LDA BinRight
            shiftable();
            if (NC) { badOperator(); }
            LDA BinLeft
            CMP #Types.Byte
            if (Z) { LDA #Types.UInt }
            STA BinWork
            return;
        }
        // the comparisons
        LDA BinOp
        IsComparison();
        if (NC) { badOperator(); }
        LDA BinLeft
        Types.IsNumeric();
        if (C)
        {
            LDA BinRight
            Types.IsNumeric();
            if (C)
            {
                meet();
                STA BinWork
                LDA #Types.Bool
                return;
            }
        }
        LDA BinLeft
        STA BinWork
        Types.Kind();
        STA t0
        LDA BinRight
        Types.Kind();
        CMP t0
        if (NZ) { badOperator(); }
        LDA t0
        CMP #Types.KChar
        if (Z) { LDA #Types.Bool return; }
        CMP #Types.KString
        if (Z) { LDA #Types.Bool return; }
        CMP #Types.KBool
        if (Z)
        {
            equality();
            if (NC) { badOperator(); }
            LDA #Types.Bool
            return;
        }
        CMP #Types.KDelegate
        if (Z)
        {
            LDA BinLeft
            LDX BinRight
            Types.SameAs();
            if (NC) { badOperator(); }
            equality();
            if (NC) { badOperator(); }
            LDA #Types.Bool
            return;
        }
        badOperator();
    }

    // C set for == and !=
    equality()
    {
        LDA BinOp
        CMP #Tokens.SEqEq
        if (Z) { SEC return; }
        CMP #Tokens.SNotEq
        if (Z) { SEC return; }
        CLC
    }

    // C set for a string or a char
    stringOrChar()
    {
        Types.Kind();
        CMP #Types.KString
        if (Z) { SEC return; }
        CMP #Types.KChar
        if (Z) { SEC return; }
        CLC
    }

    // C set for byte, uint and int
    shiftable()
    {
        Types.Kind();
        CMP #Types.KByte
        if (Z) { SEC return; }
        CMP #Types.KUInt
        if (Z) { SEC return; }
        CMP #Types.KInt
        if (Z) { SEC return; }
        CLC
    }

    // A = where BinLeft and BinRight meet (HType.Meet), else the error
    meet()
    {
        LDA BinLeft
        LDX BinRight
        Types.Meet();
        CMP #Types.None
        if (Z) { badOperator(); }
    }

    badOperator()
    {
        LDA #(errOperator % 256)
        LDY #(errOperator / 256)
        fail();
    }

    // ---- delegates ----

    const string errService2 = "a runtime service cannot become a delegate";
    const string errCalled   = "this cannot be called";
    const byte sigL = 0xA4;                 // the delegate's information (MethodForDelegate)
    const byte sigH = 0xA5;

    // C set (ACC the method) if x is a name for exactly one method that fits the delegate type
    // expected (MethodForDelegate)
    MethodForDelegate()
    {
        LDA expected
        CMP #Types.None
        if (Z) { CLC return; }
        Types.Kind();
        CMP #Types.KDelegate
        if (NZ) { CLC return; }
        // (a call's candidates may be being weighed: kept)
        LDX #(maxCandidates * 2)
        loop
        {
            DEX
            LDA candidates, X
            STA savedCandidates, X
            CPX #0
            if (Z) { break; }
        }
        LDA candidateCount
        STA savedCandidates + (maxCandidates * 2)
        methodForDelegate();
        PHP
        LDX #(maxCandidates * 2)
        loop
        {
            DEX
            LDA savedCandidates, X
            STA candidates, X
            CPX #0
            if (Z) { break; }
        }
        LDA savedCandidates + (maxCandidates * 2)
        STA candidateCount
        PLP
    }

    const byte[] savedCandidates = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    methodForDelegate()
    {
        STZ candidateCount
        KindOf();
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            Field();
            FindVariable();
            if (C) { CLC return; }
            LDY #Ast.A
            Field();
            LDA CurUnit
            LDX #Decls.KGlobal
            InUnit();
            if (C) { CLC return; }
            LDY #Ast.A
            Field();
            FindMethods();
        }
        else
        {
            CMP #Ast.XMember
            if (NZ) { CLC return; }
            LDY #Ast.A
            LDA [x], Y
            STA ZP.IDYL
            INY
            LDA [x], Y
            STA ZP.IDYH
            LDA [ZP.IDY]
            CMP #Ast.XName
            if (NZ) { CLC return; }
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            IsUnitName();
            if (NC) { CLC return; }
            PHA
            LDY #Ast.B
            LDA [x], Y
            STA t2
            INY
            LDA [x], Y
            STA t3
            PLA
            methodsIn();
        }
        LDA candidateCount
        if (Z) { CLC return; }
        // the delegate's signature
        LDA expected
        Types.Extra();
        STX ZP.ACCL
        STY ZP.ACCH
        Signature();
        LDA ZP.IDXL
        STA sigL
        LDA ZP.IDXH
        STA sigH
        // each candidate: not a property, the same result, the same parameters
        STZ t3                      // how many fit
        LDX #0
        loop
        {
            TXA
            LSR A
            CMP candidateCount
            if (Z) { break; }
            PHX
            LDA candidates, X
            STA ZP.ACCL
            LDA candidates+1, X
            STA ZP.ACCH
            LDA t3
            PHA
            fitsDelegate();
            PLA
            STA t3
            PLX
            if (C)
            {
                INC t3
                LDA candidates, X
                STA t0
                LDA candidates+1, X
                STA t1
            }
            INX
            INX
        }
        LDA t3
        CMP #1
        if (NZ) { CLC return; }
        LDA t0
        STA ZP.ACCL
        LDA t1
        STA ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #5
        LDA [q], Y
        AND #Decls.FSystem
        if (NZ) { LDA #(errService2 % 256) LDY #(errService2 / 256) fail(); }
        SEC
    }

    // C set if the method ACC fits the delegate whose information is at sig
    fitsDelegate()
    {
        LDA t0
        PHA
        LDA t1
        PHA
        Signature();                // IDX its information
        PLA
        STA t1
        PLA
        STA t0
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #5
        LDA [q], Y
        AND #Decls.FProperty
        if (NZ) { CLC return; }
        LDA sigL
        STA ZP.IDYL
        LDA sigH
        STA ZP.IDYH
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
        TAX
        LDA [ZP.IDY], Y
        Types.SameAs();
        if (NC) { return; }
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        CMP [ZP.IDY], Y
        if (NZ) { CLC return; }
        STA t2                      // the count
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP1
        LDA [ZP.IDY], Y
        STA ZP.TOP3
        DEY
        LDA [ZP.IDY], Y
        STA ZP.TOP2
        LDY #0
        loop
        {
            LDA t2
            if (Z) { SEC return; }
            INY
            LDA [ZP.TOP0], Y        // ref
            CMP [ZP.TOP2], Y
            if (NZ) { CLC return; }
            DEY
            LDA [ZP.TOP0], Y        // type
            PHA
            LDA [ZP.TOP2], Y
            TAX
            PLA
            PHY
            Types.SameAs();
            PLY
            if (NC) { return; }
            INY
            INY
            INY
            INY
            DEC t2
        }
    }

    // C set and A the delegate type if the callee of the call x is a value (a variable, a global,
    // a record's member, an element) (DelegateCallee); a value that is not a delegate is an error
    DelegateCallee()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        LDA [ZP.IDY]
        CMP #Ast.XIndex
        if (Z) { calleeType(); return; }
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            FindVariable();
            if (C) { calleeType(); return; }
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            LDA CurUnit
            LDX #Decls.KGlobal
            InUnit();
            if (C) { calleeType(); return; }
            CLC
            return;
        }
        CMP #Ast.XMember
        if (NZ) { CLC return; }
        // m.Name: a value when m is a record (Unit.Name is a method)
        LDY #Ast.A
        LDA [ZP.IDY], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP1
        LDA [ZP.TOP0]
        CMP #Ast.XName
        if (Z)
        {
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
            IsUnitName();           // (TOP0-3 not kept)
            PLY
            STY ZP.TOP1
            PLY
            STY ZP.TOP0
            if (C) { CLC return; }
        }
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        LDA ZP.TOP0
        STA xL
        LDA ZP.TOP1
        STA xH
        LDA #Types.None
        STA expected
        Infer();
        TAX
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        TXA
        Types.Kind();
        CMP #Types.KRecord
        if (NZ) { CLC return; }
        calleeType();
    }

    // A = the callee's type (x the call): a delegate, else the error; C set
    calleeType()
    {
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        LDY #Ast.A
        Down();
        LDA #Types.None
        STA expected
        Infer();
        TAX
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        TXA
        PHA
        Types.Kind();
        CMP #Types.KDelegate
        if (NZ) { LDA #(errCalled % 256) LDY #(errCalled / 256) fail(); }
        PLA
        SEC
    }

    // ---- names ----

    // what the name in node x names (ResolveName): NamedKind, NamedL/H
    ResolveName()
    {
        LDY #Ast.A
        Field();
        FindVariable();
        if (C)
        {
            STX NamedL
            LDA #NVariable
            STA NamedKind
            return;
        }
        // this unit's global
        LDA CurUnit
        LDX #Decls.KGlobal
        InUnit();
        if (C)
        {
            LDA ZP.ACCL
            STA NamedL
            LDA ZP.ACCH
            STA NamedH
            LDA #NGlobal
            STA NamedKind
            return;
        }
        // a property of no parameters: this unit's, or (a public name) another's
        LDY #Ast.A
        Field();
        LDA ZP.ACCL
        STA t2
        LDA ZP.ACCH
        STA t3
        STZ t1
        LDA CurUnit
        propertyIn();
        if (NC)
        {
            LDA t2
            STA ZP.ACCL
            LDA t3
            STA ZP.ACCH
            IsPublic();
            if (NC) { LDA #(errUnknown % 256) LDY #(errUnknown / 256) fail(); }
            LDX #0
            loop
            {
                CPX Decls2.FileCount
                if (Z) { LDA #(errUnknown % 256) LDY #(errUnknown / 256) fail(); }
                CPX CurUnit
                if (NZ)
                {
                    PHX
                    TXA
                    propertyIn();
                    PLX
                    if (C) { break; }
                }
                INX
            }
        }
        STZ ZP.IDYL
        STZ ZP.IDYH
        callProperty();
    }

    // C set and ACC the property named t2/t3 of t1 parameters in unit A (the candidates kept:
    // a property may be named inside another call's arguments while that call is chosen)
    propertyIn()
    {
        TAX
        STX t0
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
            if (Z) { CLC return; }
            Decls2.InfoOf();
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                LDY #Decls2.OName
                LDA [ZP.IDX], Y
                CMP t2
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP t3
                    if (Z)
                    {
                        LDA ZP.TOP2
                        PHA
                        LDA ZP.TOP3
                        PHA
                        LDA ZP.ACCL
                        PHA
                        LDA ZP.ACCH
                        PHA
                        isProperty();
                        PLA
                        STA ZP.ACCH
                        PLA
                        STA ZP.ACCL
                        PLA
                        STA ZP.TOP3
                        PLA
                        STA ZP.TOP2         // C kept
                        if (C) { return; }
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

    // C set if the method ACC is a property of t1 parameters
    isProperty()
    {
        Signature();
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        CMP t1
        if (NZ) { CLC return; }
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #5
        LDA [q], Y
        AND #Decls.FProperty
        if (Z) { CLC return; }
        SEC
    }

    // The node x names the property ACC (of the value whose node is IDY; IDY 0: none): x made
    // that call (EmitInvoke's), resolved: an XCall, C the method, E 1, D the value as its argument,
    // A x itself (no delegate's), B none. NamedKind NProperty.
    callProperty()
    {
        LDA #NProperty
        STA NamedKind
        LDA #Ast.XCall
        STA [x]
        LDY #Ast.C
        LDA ZP.ACCL
        STA [x], Y
        INY
        LDA ZP.ACCH
        STA [x], Y
        LDY #Ast.E
        LDA #1
        STA [x], Y
        LDY #Ast.A
        LDA xL
        STA [x], Y
        INY
        LDA xH
        STA [x], Y
        LDA #0
        LDY #Ast.B
        STA [x], Y
        INY
        STA [x], Y
        LDY #Ast.D
        STA [x], Y
        INY
        STA [x], Y
        LDA ZP.IDYL
        ORA ZP.IDYH
        if (Z) { return; }
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        LDY #Ast.Line
        LDA [x], Y
        STA ZP.TOP0
        INY
        LDA [x], Y
        STA ZP.TOP1
        LDA #Ast.XArg
        Ast.New();
        if (NC) { Pass.OutOfMemory(); }
        PLA
        LDY #(Ast.A + 1)
        STA [Ast.Node], Y
        PLA
        DEY
        STA [Ast.Node], Y
        LDY #Ast.D
        LDA Ast.NodeL
        STA [x], Y
        INY
        LDA Ast.NodeH
        STA [x], Y
    }

    // A = the type of what is named (TypeOfNamed)
    typeOfNamed()
    {
        LDA NamedKind
        CMP #NVariable
        if (Z)
        {
            LDX NamedL
            VarAt();
            LDY #VType
            LDA [q], Y
            return;
        }
        CMP #NGlobal
        if (Z)
        {
            LDA NamedL
            STA ZP.ACCL
            LDA NamedH
            STA ZP.ACCH
            GlobalType();
            return;
        }
        CMP #NMember
        if (Z) { LDA NamedType return; }
        CMP #NBuiltin
        if (Z) { LDA #Types.UInt return; }
        // NProperty: its result
        LDY #Ast.C
        Field();
        Signature();
        LDY #Decls2.OType
        LDA [ZP.IDX], Y
    }

    const string errNoMember = "has no such member";
    const string errOther    = "is a global of another unit";
    const byte[] nLength = { 6, 'L', 'e', 'n', 'g', 't', 'h' };
    const byte[] nCount  = { 5, 'C', 'o', 'u', 'n', 't' };

    // C set if the name ACC is the text at q (a length, then the letters)
    nameIs()
    {
        Decls2.NameAt();
        LDA [ZP.IDX]
        CMP [q]
        if (NZ) { CLC return; }
        TAY
        loop
        {
            CPY #0
            if (Z) { SEC return; }
            LDA [ZP.IDX], Y
            CMP [q], Y
            if (NZ) { CLC return; }
            DEY
        }
    }

    // what the member x (target.Name) names (ResolveMember): Unit.global (NGlobal); a record's member
    // (NMember: NamedL its slot, NamedType its type); a string's Length, an array's or list's Count
    // (NBuiltin: NamedL 0 Length, 1 Count)
    ResolveMember()
    {
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        LDA [ZP.IDY]
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            IsUnitName();
            if (C)
            {
                PHA
                LDY #Ast.B
                Field();
                PLA
                PHA
                LDX #Decls.KGlobal
                InUnit();
                PLX
                if (C)
                {
                    CPX CurUnit
                    if (NZ) { LDA #(errOther % 256) LDY #(errOther / 256) fail(); }
                    LDA ZP.ACCL
                    STA NamedL
                    LDA ZP.ACCH
                    STA NamedH
                    LDA #NGlobal
                    STA NamedKind
                    return;
                }
                // Unit.Property
                TXA
                PHA
                LDY #Ast.B
                Field();
                LDA ZP.ACCL
                STA t2
                LDA ZP.ACCH
                STA t3
                STZ t1
                PLA
                propertyIn();
                if (NC) { LDA #(errNoMember % 256) LDY #(errNoMember / 256) fail(); }
                STZ ZP.IDYL
                STZ ZP.IDYH
                callProperty();
                return;
            }
        }
        // a value's member
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        LDA #Types.None
        STA expected
        LDY #Ast.A
        Down();
        Infer();
        STA t0
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        LDY #Ast.B
        LDA [x], Y
        STA ZP.TOP2
        INY
        LDA [x], Y
        STA ZP.TOP3
        LDA t0
        Types.Kind();
        CMP #Types.KRecord
        if (Z)
        {
            LDA t0
            FindMember();
            if (NC) { LDA #(errNoMember % 256) LDY #(errNoMember / 256) fail(); }
            STA NamedType
            STX NamedL
            LDA #NMember
            STA NamedKind
            return;
        }
        CMP #Types.KString
        if (Z)
        {
            LDA #(nLength % 256)
            STA qL
            LDA #(nLength / 256)
            STA qH
            LDA ZP.TOP2
            STA ZP.ACCL
            LDA ZP.TOP3
            STA ZP.ACCH
            nameIs();
            if (C) { STZ NamedL builtin(); return; }
        }
        LDA t0
        Types.Kind();
        CMP #Types.KArray
        if (NZ) { CMP #Types.KList }
        if (Z)
        {
            LDA #(nCount % 256)
            STA qL
            LDA #(nCount / 256)
            STA qH
            LDA ZP.TOP2
            STA ZP.ACCL
            LDA ZP.TOP3
            STA ZP.ACCH
            nameIs();
            if (C) { LDA #1 STA NamedL builtin(); return; }
        }
        // a property of the value
        LDA ZP.TOP2
        STA t2
        LDA ZP.TOP3
        STA t3
        LDA t0
        receiverUnit();
        if (C)
        {
            LDX #1
            STX t1
            propertyIn();
        }
        if (NC) { LDA #(errNoMember % 256) LDY #(errNoMember / 256) fail(); }
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH
        callProperty();
    }

    builtin()
    {
        LDA #NBuiltin
        STA NamedKind
    }

    // A = the type of the global ACC (worked out once: its declaration's type, in its unit)
    GlobalType()
    {
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FDone
        if (NZ)
        {
            LDY #Decls2.OType
            LDA [ZP.IDX], Y
            return;
        }
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        PHA
        LDY #5                      // its type's tokens (kind, name, place, type, init)
        LDA [q], Y
        STA ZP.ACCL
        INY
        LDA [q], Y
        STA ZP.ACCH
        PLA
        typeAt();
        STA t3
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        Decls2.InfoOf();
        LDY #Decls2.OType
        LDA t3
        STA [ZP.IDX], Y
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        ORA #Decls2.FDone
        STA [ZP.IDX], Y
        LDA t3
    }

    // ---- Infer ----

    // A = the type of x where the type expected is wanted (Infer); x and expected kept
    Infer()
    {
        Fold();
        if (C) { typeOfConstant(); return; }
        MethodForDelegate();
        if (C) { LDA expected return; }
        KindOf();
        switch (A)
        {
            case Ast.XName:
            {
                ResolveName();
                typeOfNamed();
                return;
            }
            case Ast.XCall:
            {
                // a delegate's call: its result
                DelegateCallee();
                if (C)
                {
                    Types.Extra();
                    STX ZP.ACCL
                    STY ZP.ACCH
                    Signature();
                    LDY #Decls2.OType
                    LDA [ZP.IDX], Y
                    return;
                }
                EnumCast();
                if (C)
                {
                    // the value's type must cast to it
                    PHA
                    LDA xL
                    PHA
                    LDA xH
                    PHA
                    LDA expected
                    PHA
                    LDY #Ast.B
                    Down();
                    LDY #Ast.A
                    Down();
                    LDA #Types.None
                    STA expected
                    Infer();
                    STA t1
                    PLA
                    STA expected
                    PLA
                    STA xH
                    PLA
                    STA xL
                    PLA
                    PHA
                    TAX
                    LDA t1
                    CastCode();
                    if (NC) { badCast(); }
                    PLA
                    return;
                }
                ResolveCall();
                LDY #Decls2.OType
                LDA [ZP.IDX], Y
                return;
            }
            case Ast.XBinary:
            {
                InferBinary();
                return;
            }
            case Ast.XMember:
            {
                ResolveMember();
                typeOfNamed();
                return;
            }
            case Ast.XCount:
            {
                LDA #Types.UInt
                return;
            }
            case Ast.XCast:
            {
                LDA xL
                PHA
                LDA xH
                PHA
                LDA expected
                PHA
                LDA #Types.None
                STA expected
                LDY #Ast.A
                Down();
                Infer();
                STA t1
                PLA
                STA expected
                PLA
                STA xH
                PLA
                STA xL
                castTo();
                PHA
                TAX
                LDA t1
                CastCode();
                if (NC) { badCast(); }
                PLA
                return;
            }
            case Ast.XUnary:
            {
                inferUnary();
                return;
            }
            case Ast.XIndex:
            {
                // a string's element is a char; an array's or a list's its element type
                LDA xL
                PHA
                LDA xH
                PHA
                LDA expected
                PHA
                LDA #Types.None
                STA expected
                LDY #Ast.A
                Down();
                Infer();
                TAX
                PLA
                STA expected
                PLA
                STA xH
                PLA
                STA xL
                TXA
                PHA
                Types.Kind();
                CMP #Types.KString
                if (Z) { PLA LDA #Types.Char return; }
                CMP #Types.KArray
                if (Z) { PLA Types.Element(); return; }
                CMP #Types.KList
                if (Z) { PLA Types.Element(); return; }
                PLA
                LDA #(errIndexed % 256)
                LDY #(errIndexed / 256)
                fail();
            }
        }
        NotYet();
    }

    // ---- calls ----

    // The call x resolved (ResolveCall): the method in its C (and IDX its information), the
    // arguments (the receiver first for a value's method) in its D. Kept in the node: once.
    ResolveCall()
    {
        LDY #Ast.E
        LDA [x], Y                  // resolved already (the method in C may be number 0)
        if (NZ)
        {
            LDY #Ast.C
            Field();
            Decls2.InfoOf();
            return;
        }
        // the calls inside the arguments first (they use the candidates' list too)
        LDY #Ast.B
        Field();
        LDA xL
        PHA
        LDA xH
        PHA
        LDA ZP.ACCL
        STA xL
        LDA ZP.ACCH
        STA xH
        nestedCalls();
        PLA
        STA xH
        PLA
        STA xL
        // the arguments are the call's
        LDY #Ast.B
        Field();
        LDY #Ast.D
        LDA ZP.ACCL
        STA [x], Y
        INY
        LDA ZP.ACCH
        STA [x], Y
        LDY #Ast.A
        LDA [x], Y
        STA ZP.IDYL
        INY
        LDA [x], Y
        STA ZP.IDYH                 // the callee
        LDA [ZP.IDY]
        CMP #Ast.XName
        if (Z)
        {
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDY], Y
            STA ZP.ACCH
            // a variable is not a method
            FindVariable();
            if (C) { LDA #(errNoMethod % 256) LDY #(errNoMethod / 256) fail(); }
            FindMethods();
            choose();
            return;
        }
        CMP #Ast.XMember
        if (Z)
        {
            // Unit.Method
            LDY #Ast.A
            LDA [ZP.IDY], Y
            STA ZP.IDXL
            INY
            LDA [ZP.IDY], Y
            STA ZP.IDXH
            LDA [ZP.IDX]
            CMP #Ast.XName
            if (Z)
            {
                LDY #Ast.A
                LDA [ZP.IDX], Y
                STA ZP.ACCL
                INY
                LDA [ZP.IDX], Y
                STA ZP.ACCH
                LDA ZP.IDYL
                PHA
                LDA ZP.IDYH
                PHA
                IsUnitName();
                PLY
                PLX
                STX ZP.IDYL
                STY ZP.IDYH
                if (C)
                {
                    // that unit's methods of the member's name (private ones only its own)
                    STZ candidateCount
                    PHA
                    LDY #Ast.B
                    LDA [ZP.IDY], Y
                    STA t2
                    INY
                    LDA [ZP.IDY], Y
                    STA t3
                    PLA
                    methodsIn();
                    choose();
                    return;
                }
            }
            valueMethod();
            return;
        }
        NotYet();
    }

    // Every call in the expression x and those after it (an argument list), and in their parts,
    // resolved; x kept
    nestedCalls()
    {
        loop
        {
            LDA xL
            ORA xH
            if (Z) { return; }
            LDA xL
            PHA
            LDA xH
            PHA
            KindOf();
            CMP #Ast.XCall
            if (Z)
            {
                ResolveCall();
            }
            else
            {
                CMP #Ast.XName
                if (NZ)
                {
                    CMP #Ast.XMember
                    if (Z) { LDY #Ast.A nestedIn(); }      // (its name is not an expression)
                    else
                    {
                        CMP #(Ast.XBool + 1)
                        if (C)
                        {
                            // A, B, C each an expression (or 0) in the rest
                            LDY #Ast.A
                            nestedIn();
                            KindOf();
                            CMP #Ast.XArg
                            if (NZ)
                            {
                                CMP #Ast.XCast
                                if (NZ)
                                {
                                    CMP #Ast.XUnary
                                    if (NZ)
                                    {
                                        LDY #Ast.B
                                        nestedIn();
                                        KindOf();
                                        CMP #Ast.XCond
                                        if (Z) { LDY #Ast.C nestedIn(); }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            PLA
            STA xH
            PLA
            STA xL
            LDY #Ast.Next
            LDA [x], Y
            PHA
            INY
            LDA [x], Y
            STA xH
            PLA
            STA xL
        }
    }

    // the expression in field Y of x (one, not a list): its calls resolved; x kept
    nestedIn()
    {
        LDA [x], Y
        STA ZP.IDXL
        INY
        LDA [x], Y
        STA ZP.IDXH
        ORA ZP.IDXL
        if (Z) { return; }
        LDA xL
        PHA
        LDA xH
        PHA
        LDA ZP.IDXL
        STA xL
        LDA ZP.IDXH
        STA xH
        nestedCalls();              // (an expression's Next is 0 but an argument's)
        PLA
        STA xH
        PLA
        STA xL
    }

    // x is value.Name(...): the methods of that name in the receiver's type's unit, the receiver
    // their first argument (ResolveCall's member case); IDY the callee
    valueMethod()
    {
        LDY #Ast.B
        LDA [ZP.IDY], Y
        STA ZP.TOP2
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP3                 // the member's name
        LDA ZP.TOP2
        PHA
        LDA ZP.TOP3
        PHA
        LDY #Ast.A
        LDA [ZP.IDY], Y
        PHA
        INY
        LDA [ZP.IDY], Y
        PHA                         // the receiver
        // the receiver's type
        LDA xL
        PHA
        LDA xH
        PHA
        LDA expected
        PHA
        LDY #Ast.A
        Down();
        LDY #Ast.A
        Down();
        LDA #Types.None
        STA expected
        Infer();
        STA t0
        PLA
        STA expected
        PLA
        STA xH
        PLA
        STA xL
        // the receiver as the first argument: a new XArg before the call's
        LDY #Ast.Line
        LDA [x], Y
        STA ZP.TOP0
        INY
        LDA [x], Y
        STA ZP.TOP1
        LDA #Ast.XArg
        Ast.New();
        if (NC) { Pass.OutOfMemory(); }
        PLA
        LDY #(Ast.A + 1)
        STA [Ast.Node], Y
        PLA
        DEY
        STA [Ast.Node], Y
        LDY #Ast.B
        LDA [x], Y
        LDY #Ast.Next
        STA [Ast.Node], Y
        LDY #(Ast.B + 1)
        LDA [x], Y
        LDY #(Ast.Next + 1)
        STA [Ast.Node], Y
        LDY #Ast.D
        LDA Ast.NodeL
        STA [x], Y
        INY
        LDA Ast.NodeH
        STA [x], Y
        // that unit's methods of the member's name
        PLA
        STA t3
        PLA
        STA t2
        STZ candidateCount
        LDA t0
        receiverUnit();
        if (C) { methodsIn(); }
        choose();
    }

    // The unit of the type A's methods (HType.UnitName): C set, A its number
    receiverUnit()
    {
        PHA
        Types.Kind();
        CMP #Types.KEnum
        if (Z) { PLA declaredIn(); return; }
        CMP #Types.KFlags
        if (Z) { PLA declaredIn(); return; }
        CMP #Types.KRecord
        if (Z) { PLA declaredIn(); return; }
        CMP #Types.KDelegate
        if (Z) { PLA declaredIn(); return; }
        PLA
        Types.Kind();
        ASL A
        TAX
        LDA kindUnits, X
        STA qL
        LDA kindUnits+1, X
        STA qH
        ORA qL
        if (Z) { CLC return; }
        // the unit whose name is that text
        LDX #0
        loop
        {
            CPX Decls2.FileCount
            if (Z) { CLC return; }
            PHX
            LDA Decls2.UnitNameL, X
            STA ZP.ACCL
            LDA Decls2.UnitNameH, X
            STA ZP.ACCH
            Decls2.NameAt();        // IDX: its length, its letters
            PLX
            LDA [ZP.IDX]
            TAY
            CMP [q]
            if (Z)
            {
                loop
                {
                    CPY #0
                    if (Z) { TXA SEC return; }
                    LDA [ZP.IDX], Y
                    CMP [q], Y
                    if (NZ) { break; }
                    DEY
                }
            }
            INX
        }
    }

    // A = the unit the named type A is declared in
    declaredIn()
    {
        Types.Extra();              // X, Y its declaration
        STX ZP.ACCL
        STY ZP.ACCH
        Decls2.InfoOf();
        LDY #Decls2.OUnit
        LDA [ZP.IDX], Y
        SEC
    }

    // each kind's unit's name (a length, then the letters), 0 for none
    const byte[] uBool   = { 4, 'B', 'o', 'o', 'l' };
    const byte[] uByte   = { 4, 'B', 'y', 't', 'e' };
    const byte[] uChar   = { 4, 'C', 'h', 'a', 'r' };
    const byte[] uUInt   = { 4, 'U', 'I', 'n', 't' };
    const byte[] uInt    = { 3, 'I', 'n', 't' };
    const byte[] uLong   = { 4, 'L', 'o', 'n', 'g' };
    const byte[] uString = { 6, 'S', 't', 'r', 'i', 'n', 'g' };
    const byte[] uArray  = { 5, 'A', 'r', 'r', 'a', 'y' };
    const byte[] uList   = { 4, 'L', 'i', 's', 't' };
    const byte[] uFile   = { 4, 'F', 'i', 'l', 'e' };
    const byte[] uDirectory = { 9, 'D', 'i', 'r', 'e', 'c', 't', 'o', 'r', 'y' };
    const byte[] uFloat  = { 5, 'F', 'l', 'o', 'a', 't' };
    const uint[] kindUnits = { 0, uBool, uByte, uChar, uUInt, uInt, uLong, uString, uArray, 0, 0, 0, uList, 0,
                               uFile, uDirectory, uFloat };

    // The candidates filtered (not properties, the right number of arguments with ref as written),
    // then the one chosen: exactly matching, else by widening. Into the call x's C; IDX its information.
    choose()
    {
        // the arguments: how many, which ref
        LDY #Ast.D
        Field();
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        STZ t0                      // the count
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            INC t0
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            TAX
            INY
            LDA [ZP.TOP0], Y
            STA ZP.TOP1
            STX ZP.TOP0
        }
        // filter: keep each candidate that fits
        LDX #0
        STZ t1                      // the kept
        loop
        {
            TXA
            LSR A
            CMP candidateCount
            if (Z) { break; }
            PHX
            LDA candidates, X
            STA ZP.ACCL
            LDA candidates+1, X
            STA ZP.ACCH
            fits();
            PLX
            if (C)
            {
                LDA t1
                ASL A
                TAY
                LDA candidates, X
                STA candidates, Y
                LDA candidates+1, X
                STA candidates+1, Y
                INC t1
            }
            INX
            INX
        }
        LDA t1
        STA candidateCount
        if (Z) { LDA #(errNoMethod % 256) LDY #(errNoMethod / 256) fail(); }
        // exact first, then by widening
        LDA #0
        pick();
        if (NC)
        {
            LDA #1
            pick();
            if (NC) { LDA #(errNoMethod % 256) LDY #(errNoMethod / 256) fail(); }
        }
        // ACC the chosen
        LDY #Ast.C
        LDA ZP.ACCL
        STA [x], Y
        INY
        LDA ZP.ACCH
        STA [x], Y
        LDY #Ast.E
        LDA #1
        STA [x], Y
        Decls2.InfoOf();
    }

    // C set if the method ACC is no property, takes t0 parameters, ref where the arguments are
    fits()
    {
        Signature();                // IDX its record
        LDY #Decls2.OTable
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #5
        LDA [q], Y
        AND #Decls.FProperty
        if (NZ) { CLC return; }
        LDY #Decls2.OValue
        LDA [ZP.IDX], Y
        CMP t0
        if (NZ) { CLC return; }
        // ref as written
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        LDY #Ast.D
        Field();
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { SEC return; }
            LDY #1
            LDA [q], Y              // the parameter's ref
            STA t3
            LDA ZP.ACCL
            STA ZP.TOP0
            LDA ZP.ACCH
            STA ZP.TOP1
            LDY #Ast.E
            LDA [ZP.TOP0], Y
            AND #1
            CMP t3
            if (NZ) { CLC return; }
            CLC
            LDA qL
            ADC #4
            STA qL
            if (C) { INC qH }
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            STA ZP.ACCL
            INY
            LDA [ZP.TOP0], Y
            STA ZP.ACCH
        }
    }

    // From the candidates the ones whose every (not ref) argument's type is the parameter's (A 0)
    // or widens to it (A 1): C set and ACC the one when exactly one; more is ambiguous
    pick()
    {
        STA t2                      // how
        STZ t3                      // how many match
        LDX #0
        loop
        {
            TXA
            LSR A
            CMP candidateCount
            if (Z) { break; }
            PHX
            LDA candidates, X
            STA ZP.ACCL
            LDA candidates+1, X
            STA ZP.ACCH
            LDA t0
            PHA
            LDA t1
            PHA
            LDA t2
            PHA
            LDA t3
            PHA
            matches();
            PLA
            STA t3
            PLA
            STA t2
            PLA
            STA t1
            PLA
            STA t0
            PLX
            if (C)
            {
                INC t3
                LDA candidates, X
                STA t0
                LDA candidates+1, X
                STA t1
            }
            INX
            INX
        }
        LDA t3
        if (Z) { CLC return; }
        CMP #1
        if (NZ) { LDA #(errAmbiguous % 256) LDY #(errAmbiguous / 256) fail(); }
        LDA t0
        STA ZP.ACCL
        LDA t1
        STA ZP.ACCH
        SEC
    }

    // C set if the method ACC's parameters take the call x's arguments (t2 0: exactly, 1: widening).
    // A literal argument takes its parameter's type only when there is one candidate.
    matches()
    {
        Signature();
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        PHA
        INY
        LDA [ZP.IDX], Y
        PHA
        LDY #Ast.D
        Field();
        PLA
        STA qH
        PLA
        STA qL
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { SEC return; }
            LDY #1
            LDA [q], Y
            if (Z)
            {
                // not ref: the argument's type against the parameter's
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDA qL
                PHA
                LDA qH
                PHA
                LDA t2
                PHA
                LDA xH
            PHA
            LDA xL
            PHA
                LDA ZP.ACCL
                STA ZP.TOP0
                LDA ZP.ACCH
                STA ZP.TOP1
                LDY #Ast.A
                LDA [ZP.TOP0], Y
                STA xL
                INY
                LDA [ZP.TOP0], Y
                STA xH
                // expected: the parameter's type when there is one candidate
                LDA #Types.None
                LDX candidateCount
                CPX #1
                if (Z) { LDA [q] }
                PHA
                LDA expected
                STA t3
                PLA
                STA expected
                LDA t3
                PHA
                Infer();
                STA t3
                PLA
                STA expected
                PLA
            STA xL
            PLA
            STA xH
                PLA
                STA t2
                PLA
                STA qH
                PLA
                STA qL
                LDA t3
                LDX t2
                if (Z)
                {
                    LDA [q]
                    TAX
                    LDA t3
                    Types.SameAs();
                }
                else
                {
                    LDA [q]
                    TAX
                    LDA t3
                    Types.Widens();
                }
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                if (NC) { return; }
            }
            CLC
            LDA qL
            ADC #4
            STA qL
            if (C) { INC qH }
            LDA ZP.ACCL
            STA ZP.TOP0
            LDA ZP.ACCH
            STA ZP.TOP1
            LDY #Ast.Next
            LDA [ZP.TOP0], Y
            STA ZP.ACCL
            INY
            LDA [ZP.TOP0], Y
            STA ZP.ACCH
        }
    }

    // ---- the library (Library.cs): a system; member's code by its key ----

    // The system; method ACC: its VM code into its information record (OSysOp, OSysOperand):
    // the opcode (an EXT one with 0x80 in OSysFlags... see Decls2), the operand (0xFF none, 0xFE: no
    // code at all). Found by its key in library (Library.cs).
    Library()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Spell.Key();                // the key in Spell.Buffer, its length X
        LDA #(library % 256)
        STA qL
        LDA #(library / 256)
        STA qH
        loop
        {
            LDA [q]
            if (Z) { LDA #(errService % 256) LDY #(errService / 256) fail(); }
            STA t0                  // the key's length
            CPX t0
            if (Z)
            {
                LDY #0
                loop
                {
                    CPY t0
                    if (Z)
                    {
                        // found: the opcode and operand after the key
                        PLA
                        STA ZP.ACCH
                        PLA
                        STA ZP.ACCL
                        Decls2.InfoOf();
                        LDY t0
                        INY
                        LDA [q], Y
                        PHA
                        INY
                        LDA [q], Y
                        LDY #Decls2.OSysOperand
                        STA [ZP.IDX], Y
                        PLA
                        LDY #Decls2.OSysOp
                        STA [ZP.IDX], Y
                        return;
                    }
                    INY
                    LDA [q], Y
                    DEY
                    CMP Spell.Buffer, Y
                    if (NZ) { break; }
                    INY
                }
            }
            // the next: length + 1 + 2 on
            LDA t0
            CLC
            ADC #3
            ADC qL
            STA qL
            if (C) { INC qH }
        }
    }

    // each: the key's length, the key, the opcode, the operand (0xFF none, 0xFE no code at all)
    const byte[] library = {
        16, 'I','O','.','W','r','i','t','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 1,
        14, 'I','O','.','W','r','i','t','e','(','c','h','a','r',')', OpCodes.OpCode.SYS, 0,
        12, 'I','O','.','W','r','i','t','e','L','n','(',')', OpCodes.OpCode.SYS, 2,
        9, 'I','O','.','R','e','a','d','(',')', OpCodes.OpCode.SYS, 9,
        16, 'I','O','.','I','s','A','v','a','i','l','a','b','l','e','(',')', OpCodes.OpCode.SYS, 10,
        12, 'I','O','.','I','s','B','r','e','a','k','(',')', OpCodes.OpCode.SYS, 11,
        17, 'I','n','t','.','T','o','S','t','r','i','n','g','(','i','n','t',')', OpCodes.OpCode.SYS, 6,
        19, 'U','I','n','t','.','T','o','S','t','r','i','n','g','(','u','i','n','t',')', OpCodes.OpCode.SYS, 7,
        19, 'B','y','t','e','.','T','o','S','t','r','i','n','g','(','b','y','t','e',')', OpCodes.OpCode.SYS, 7,
        19, 'L','o','n','g','.','T','o','S','t','r','i','n','g','(','l','o','n','g',')', OpCodes.OpCode.SYS, 8,
        26, 'F','l','o','a','t','.','T','o','S','t','r','i','n','g','(','f','l','o','a','t',',','b','y','t','e',')', OpCodes.OpCode.SYS, 40,
        13, 'T','i','m','e','.','M','i','l','l','i','s','(',')', OpCodes.OpCode.SYS, 12,
        14, 'T','i','m','e','.','S','e','c','o','n','d','s','(',')', OpCodes.OpCode.SYS, 13,
        16, 'T','i','m','e','.','D','e','l','a','y','(','u','i','n','t',')', OpCodes.OpCode.SYS, 14,
        22, 'M','C','U','.','P','i','n','M','o','d','e','(','b','y','t','e',',','b','y','t','e',')', OpCodes.OpCode.SYS, 15,
        21, 'M','C','U','.','D','i','g','i','t','a','l','R','e','a','d','(','b','y','t','e',')', OpCodes.OpCode.SYS, 16,
        27, 'M','C','U','.','D','i','g','i','t','a','l','W','r','i','t','e','(','b','y','t','e',',','b','o','o','l',')', OpCodes.OpCode.SYS, 17,
        21, 'D','i','a','g','n','o','s','t','i','c','s','.','D','i','e','(','b','y','t','e',')', OpCodes.OpCode.SYS, 20,
        18, 'M','e','m','o','r','y','.','A','v','a','i','l','a','b','l','e','(',')', OpCodes.OpCode.SYS, 22,
        17, 'S','y','s','t','e','m','.','a','r','g','C','o','u','n','t','(',')', OpCodes.OpCode.SYS, 18,
        19, 'S','y','s','t','e','m','.','a','r','g','G','e','t','(','u','i','n','t',')', OpCodes.OpCode.SYS, 19,
        25, 'S','y','s','t','e','m','.','c','u','r','r','e','n','t','D','i','r','e','c','t','o','r','y','(',')', OpCodes.OpCode.SYS, 39,
        21, 'R','u','n','t','i','m','e','.','C','h','a','i','n','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 21,
        19, 'F','i','l','e','.','e','x','i','s','t','s','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 23,
        19, 'F','i','l','e','.','d','e','l','e','t','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 24,
        20, 'F','i','l','e','.','G','e','t','S','i','z','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 25,
        26, 'F','i','l','e','.','R','e','n','a','m','e','(','s','t','r','i','n','g',',','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 26,
        17, 'F','i','l','e','.','O','p','e','n','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 27,
        19, 'F','i','l','e','.','C','r','e','a','t','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 28,
        15, 'F','i','l','e','.','R','e','a','d','(','f','i','l','e',')', OpCodes.OpCode.SYS, 29,
        19, 'F','i','l','e','.','R','e','a','d','L','i','n','e','(','f','i','l','e',')', OpCodes.OpCode.SYS, 30,
        22, 'F','i','l','e','.','A','p','p','e','n','d','(','f','i','l','e',',','b','y','t','e',')', OpCodes.OpCode.SYS, 31,
        24, 'F','i','l','e','.','A','p','p','e','n','d','(','f','i','l','e',',','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 32,
        16, 'F','i','l','e','.','F','l','u','s','h','(','f','i','l','e',')', OpCodes.OpCode.SYS, 33,
        18, 'F','i','l','e','.','I','s','V','a','l','i','d','(','f','i','l','e',')', OpCodes.OpCode.SYS, 34,
        24, 'D','i','r','e','c','t','o','r','y','.','E','x','i','s','t','s','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 35,
        24, 'D','i','r','e','c','t','o','r','y','.','d','e','l','e','t','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 24,
        24, 'D','i','r','e','c','t','o','r','y','.','C','r','e','a','t','e','(','s','t','r','i','n','g',')', OpCodes.OpCode.SYS, 36,
        28, 'D','i','r','e','c','t','o','r','y','.','c','o','u','n','t','(','s','t','r','i','n','g',',','b','o','o','l',')', OpCodes.OpCode.SYS, 37,
        33, 'D','i','r','e','c','t','o','r','y','.','e','n','t','r','y','(','s','t','r','i','n','g',',','b','o','o','l',',','u','i','n','t',')', OpCodes.OpCode.SYS, 38,
        22, 'D','i','r','e','c','t','o','r','y','.','h','e','l','d','(','s','t','r','i','n','g',')', 0, 0xFE,
        27, 'D','i','r','e','c','t','o','r','y','.','p','a','t','h','O','f','(','d','i','r','e','c','t','o','r','y',')', 0, 0xFE,
        0 };

}

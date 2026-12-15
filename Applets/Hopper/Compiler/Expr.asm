unit Expr
{
    // hc2's expressions (src/Hopper6502.Hopper/Compiler/HopperCompiler.Expressions.cs, function
    // for function): names and calls resolved, constants folded (Fold), types inferred (Infer) and
    // the code emitted (Emit, EmitAs). What is not ported yet stops with "not supported yet".

    friend HC2, Compile, Output, Decls2, Emit, Parse, Types, Ast;

    const byte exprSlots = 0xA0;            // 0xA0-0xBF (Compile shares them)
    const byte CurUnit   = exprSlots+0;
    const byte MethodL   = exprSlots+1;     // the method being compiled (its declaration)
    const byte MethodH   = exprSlots+2;
    const byte NextSlot  = exprSlots+3;
    const byte ArgSlots  = exprSlots+4;
    const byte ObjectCount = exprSlots+5;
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

    // the object slots the function lets go (Emit parts: kind, value)
    const byte[] objectSlots = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // the candidates of a call (declarations, 2 bytes each)
    const byte maxCandidates = 16;
    const byte[] candidates = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] candidateCount = { 0 };

    // the strings in the program's data: each its length byte's address (Str.n is the n-th)
    const byte maxStrings = 128;
    const byte[] stringsL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] stringsH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] StringCount = { 0 };

    const string errNotYet    = "not supported yet on the board's compiler";
    const string errUnknown   = "not known here";
    const string errNoMethod  = "no method takes these arguments";
    const string errAmbiguous = "the call is ambiguous";
    const string errVoid      = "a method has no value";
    const string errConvert   = "the value does not convert";
    const string errVars      = "too many locals";
    const string errStrings   = "too many strings";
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

    // a variable: name ACC, type A, slot (Emit part kind X, value Y), ref t0, param t1; in the
    // innermost scope. X = its number.
    AddVariable()
    {
        PHA
        PHX
        PHY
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
            LDA t3
            PHA
            LDA t0
            typeAt();               // A = the type at token offset ACC in unit t0
            TAX
            PLA
            STA t3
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
                STA [ZP.IDX]        // this: its type, not ref, no name
                LDY #1
                LDA #0
                STA [ZP.IDX], Y
                LDA #0xFF
                INY
                STA [ZP.IDX], Y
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
            // its length, then its letters, then the type
            STA t1
            LDY #0
            LDA [ZP.IDX]
            CMP t1
            if (Z)
            {
                loop
                {
                    CPY t1
                    if (Z)
                    {
                        INX
                        LDA typeUnits, X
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
        if (NZ) { NotYetType(); }   // arrays: later
        LDA [ZP.IDY], Y
        if (NZ)
        {
            // a keyword type
            switch (A)
            {
                case Tokens.TKeyword + Tokens.KBool:      { LDA #Types.Bool return; }
                case Tokens.TKeyword + Tokens.KByte:      { LDA #Types.Byte return; }
                case Tokens.TKeyword + Tokens.KChar:      { LDA #Types.Char return; }
                case Tokens.TKeyword + Tokens.KUint:      { LDA #Types.UInt return; }
                case Tokens.TKeyword + Tokens.KInt:       { LDA #Types.Int return; }
                case Tokens.TKeyword + Tokens.KLong:      { LDA #Types.Long return; }
                case Tokens.TKeyword + Tokens.KFloat:     { LDA #Types.Float return; }
                case Tokens.TKeyword + Tokens.KString:    { LDA #Types.String return; }
                case Tokens.TKeyword + Tokens.KFile:      { LDA #Types.File return; }
                case Tokens.TKeyword + Tokens.KDirectory: { LDA #Types.Directory return; }
            }
            NotYetType();
        }
        NotYetType();               // named types: later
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
                literal();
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
                // a variable or this unit's global is not a constant; a const: later
                LDY #Ast.A
                Field();
                FindVariable();
                if (C) { CLC return; }
                LDA CurUnit
                LDX #Decls.KGlobal
                InUnit();
                if (C) { CLC return; }
                LDA CurUnit
                LDX #Decls.KConst
                InUnit();
                if (C) { NotYet(); }
                CLC
                return;
            }
        }
        CLC
    }

    // the value F as an integer literal (Literal): above 2,147,483,647 is an error
    literal()
    {
        LDA FValue3
        if (MI) { LDA #(errLong % 256) LDY #(errLong / 256) fail(); }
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
        NotYet();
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
        NotYet();
    }

    // ---- Infer ----

    // A = the type of x where the type expected is wanted (Infer); x and expected kept
    Infer()
    {
        Fold();
        if (C) { typeOfConstant(); return; }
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
                // a delegate's call: later
                ResolveCall();
                LDY #Decls2.OType
                LDA [ZP.IDX], Y
                return;
            }
        }
        NotYet();
    }

    // ---- calls ----

    // The call x resolved (ResolveCall): the method in its C (and IDX its information), the
    // arguments (the receiver first for a value's method) in its D. Kept in the node: once.
    ResolveCall()
    {
        LDY #Ast.C
        LDA [x], Y
        INY
        ORA [x], Y
        if (NZ)
        {
            LDY #Ast.C
            Field();
            Decls2.InfoOf();
            return;
        }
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
            NotYet();               // a value's method: later
        }
        NotYet();
    }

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
            LDA t2
            PHA
            LDA t3
            PHA
            matches();
            PLA
            STA t3
            PLA
            STA t2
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

    // The method ACC called with the arguments ACC2 (the list in TOP0/1): each argument, then the
    // service's code or CALL (EmitInvoke). The method queued to be compiled.
    EmitInvoke()
    {
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Signature();
        LDY #Decls2.OPointer
        LDA [ZP.IDX], Y
        STA qL
        INY
        LDA [ZP.IDX], Y
        STA qH
        // each argument as its parameter's type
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
            ADC #4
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
        if (NZ) { Library(); return; }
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
        Decls2.InfoOf();
        LDY #Decls2.OFlags
        LDA [ZP.IDX], Y
        AND #Decls2.FQueued
        if (Z)
        {
            LDA [ZP.IDX], Y
            ORA #Decls2.FQueued
            STA [ZP.IDX], Y
            Compile.Enqueue();
        }
    }

    // ---- the library (Library.cs): a system; member's code by its key ----

    // the system; method ACC: its code
    Library()
    {
        Output.Key();               // the key "Unit.Name(types)" in Output.Buffer, its length X
        LDA #(library % 256)
        STA ZP.IDXL
        LDA #(library / 256)
        STA ZP.IDXH
        loop
        {
            LDA [ZP.IDX]
            if (Z) { LDA #(errService % 256) LDY #(errService / 256) fail(); }
            STA t0                  // the key's length
            CPX t0
            if (Z)
            {
                LDY #0
                loop
                {
                    CPY t0
                    if (Z) { libraryCode(); return; }
                    INY
                    LDA [ZP.IDX], Y
                    DEY
                    CMP Output.Buffer, Y
                    if (NZ) { break; }
                    INY
                }
            }
            // the next: length + 1 + 2 on
            LDA t0
            CLC
            ADC #3
            ADC ZP.IDXL
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
    }

    // the entry at IDX matched: its code (the 2 bytes after the key: the opcode, the operand
    // (0xFF none) - SYS n, or READB and friends)
    libraryCode()
    {
        LDY t0
        INY
        LDA [ZP.IDX], Y
        STA Emit.OpByte
        STZ Emit.OpExt
        INY
        LDA [ZP.IDX], Y
        CMP #0xFE
        if (Z) { return; }          // no code: a directory is its path
        CMP #0xFF
        if (Z)
        {
            STZ Emit.Part1
        }
        else
        {
            STA Emit.Value1L
            STZ Emit.Value1H
            LDA #Emit.PNumber
            STA Emit.Part1
        }
        STZ Emit.Part2
        LDA Emit.OpByte
        CMP #0xFF                   // an EXT opcode: READB and friends
        if (Z) { NotYet(); }
        Emit.Op();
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

    // ---- code ----

    // The expression x as the type A: inferred, emitted, widened (EmitAs)
    EmitAs()
    {
        PHA                         // the target
        LDA expected
        PHA
        TSX
        LDA 0x0102, X               // the target
        STA expected
        Infer();
        STA t0                      // its type
        CMP #Types.Void
        if (Z) { LDA #(errVoid % 256) LDY #(errVoid / 256) fail(); }
        TSX
        LDA 0x0102, X
        TAX
        LDA t0
        PHA
        Types.Widens();
        PLA
        if (NC) { LDA #(errConvert % 256) LDY #(errConvert / 256) fail(); }
        PHA                         // the type
        Emit();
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
        if (Z) { NotYet(); }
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
    op()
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

    // The expression x's code where expected is wanted (Emit): A its type
    Emit()
    {
        Infer();
        PHA
        Fold();
        if (C)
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
                ResolveName();
                Load();
                PLA
                return;
            }
            case Ast.XCall:
            {
                ResolveCall();
                LDY #Decls2.OType
                LDA [ZP.IDX], Y
                CMP #Types.Void
                if (Z) { LDA #(errVoid % 256) LDY #(errVoid / 256) fail(); }
                LDY #Ast.C
                Field();
                LDA ZP.ACCL
                PHA
                LDA ZP.ACCH
                PHA
                LDY #Ast.D
                Field();
                LDA ZP.ACCL
                STA ZP.TOP0
                LDA ZP.ACCH
                STA ZP.TOP1
                PLA
                STA ZP.ACCH
                PLA
                STA ZP.ACCL
                EmitInvoke();
                PLA
                return;
            }
        }
        NotYet();
    }

    // the constant F as the type A (EmitConstant)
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
        LDA FValue0
        LDX FValue1
        PushWord();
    }

    // the word A (low), X (high): PUSHI0, PUSHI1, PUSHIM1, PUSHIB or PUSHI (PushWord)
    PushWord()
    {
        STA t0
        STX t1
        ORA t1
        if (Z) { LDA #OpCodes.OpCode.PUSHI0 op(); return; }
        LDA t1
        if (Z)
        {
            LDA t0
            CMP #1
            if (Z) { LDA #OpCodes.OpCode.PUSHI1 op(); return; }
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
            if (Z) { LDA #OpCodes.OpCode.PUSHIM1 op(); return; }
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

    // A = the label number of the string FText (StringLabel): Str.n, n the first use's place
    stringLabel()
    {
        LDX #0
        loop
        {
            CPX StringCount
            if (Z) { break; }
            LDA stringsL, X
            STA qL
            LDA stringsH, X
            STA qH
            sameText();
            if (C) { INX TXA return; }
            INX
        }
        CPX #maxStrings
        if (C) { LDA #(errStrings % 256) LDY #(errStrings / 256) fail(); }
        LDA FTextL
        STA stringsL, X
        LDA FTextH
        STA stringsH, X
        INC StringCount
        INX
        TXA
    }

    // C set if the strings at q and FText (each a length, then the characters) are the same
    sameText()
    {
        LDA FTextL
        STA ZP.TOP0
        LDA FTextH
        STA ZP.TOP1
        LDA [q]
        CMP [ZP.TOP0]
        if (NZ) { CLC return; }
        TAY
        loop
        {
            CPY #0
            if (Z) { SEC return; }
            LDA [q], Y
            CMP [ZP.TOP0], Y
            if (NZ) { CLC return; }
            DEY
        }
    }

    // the value named (Load)
    Load()
    {
        LDA NamedKind
        CMP #NVariable
        if (Z)
        {
            LDX NamedL
            VarAt();
            LDY #VRef
            LDA [q], Y
            if (NZ) { LDA #OpCodes.OpCode.PUSHRL loadSlot(); return; }
            LDY #VType
            LDA [q], Y
            PHA
            Types.IsObject();
            PLA
            if (C) { LDA #OpCodes.OpCode.PUSHLR loadSlot(); return; }
            Types.Slots();
            CMP #2
            if (Z) { LDA #OpCodes.OpCode.PUSHLL } else { LDA #OpCodes.OpCode.PUSHL }
            loadSlot();
            return;
        }
        NotYet();
    }

    // the instruction A with the variable at q's slot
    loadSlot()
    {
        STA Emit.OpByte
        STZ Emit.OpExt
        LDY #VPart
        LDA [q], Y
        STA Emit.Part1
        INY
        LDA [q], Y
        STA Emit.Value1L
        STZ Emit.Value1H
        STZ Emit.Part2
        Emit.Op();
    }
}

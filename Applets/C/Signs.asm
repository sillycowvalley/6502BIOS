unit Signs
{
    // cc's look at signs, after the parser (Docs/CC.md, "Unsigned arithmetic"): an int * / %
    // whose two sides are known not to be negative is marked (BinOp iUnsigned; CreateNode
    // leaves it 0), and cc2 calls the unsigned routine for it (CMath.Mul16U, Div16U, Mod16U),
    // which has no signs to handle.
    //
    // Known not negative: a literal 0..32767, a char local, a / or % of two such, or an int local
    // of the function (not a parameter or a global) whose every store is one of these, or v++
    // as the next of a for whose condition is v < an int literal or an int or char local, or
    // v <= a literal under 32512, when that for's condition and body do not store v (so v++
    // cannot pass 32767). Anything else stays signed. For each function, every int local
    // starts as a candidate (its VarDecl's iNonNeg 1), and a walk of the body drops each one a
    // store does not keep, until a walk drops none; then its * / % are marked.
    //
    // The marking walk also makes a float's f++ or f-- whose value is not used (a statement, a
    // for's next) the tree f += 1.0 makes: f = f + 1.0 (floatStep), which cc2 writes.

    uses "AST"
    uses "Tokens"

    const byte iNonNeg  = 7;            // a VarDecl's byte (unused otherwise): 1 if still a candidate

    // the parser's zero page, free once it is done
    const byte sMode    = 0xB0;         // what walk() does: wSigns, wStores or wMark
    const byte sStop    = 0xB1;         // not zero: the walk stops
    const byte sChanged = 0xB2;         // not zero if a walk dropped a candidate
    const byte sVarL    = 0xB3;         // wStores: the variable (its VarDecl); floatStep: f
    const byte sVarH    = 0xB4;
    const byte sForL    = 0xB5;         // signsFor's For; floatStep: its BinOp
    const byte sForH    = 0xB6;

    const byte wSigns   = 0;            // stores drop candidates
    const byte wStores  = 1;            // a store to sVar stops the walk
    const byte wMark    = 2;            // * / % with both sides known not negative marked

    // Marks the program's * / % (the tree at AST.astRoot)
    Plan()
    {
        STZ sStop
        AST.GetRoot();
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            nodeType();
            CMP #AST.NodeType.Function
            if (Z) { planFunction(); }
            next();
        }
    }

    // The Function node in IDX. Preserves: IDX
    planFunction()
    {
        LDA ZP.IDXL
        STA AST.functionNodeL
        LDA ZP.IDXH
        STA AST.functionNodeH
        AST.PushIdx();
        // every int local a candidate
        bodyChild();
        loop
        {
            isNull();
            if (Z) { break; }
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (Z)
            {
                LDY #AST.iVarType
                LDA [ZP.IDX], Y
                if (Z) { tempType(); }  // a switch's temporary (Parser.parseSwitch)
                LDX #0
                CMP #Token.Int
                if (Z) { INX }
                TXA
                LDY #iNonNeg
                STA [ZP.IDX], Y
            }
            next();
        }
        loop
        {
            STZ sChanged
            LDX #wSigns
            bodyWalk();
            LDA sChanged
            if (Z) { break; }
        }
        LDX #wMark
        bodyWalk();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Walks the current function's body in mode X. Munts: IDX
    bodyWalk()
    {
        STX sMode
        bodyChild();
        loop
        {
            isNull();
            if (Z) { break; }
            walk();
            next();
        }
    }

    // A switch's temporary, the VarDecl in IDX (type 0, its bytes 7-8 the switch's expression):
    // its type is the expression's (a char's, a long's, else an int). Out: A = it
    tempType()
    {
        AST.PushIdx();
        LDY #7
        AST.FollowIDX();
        exprType();
        LDX #Token.Int
        CMP #Token.Char
        if (Z) { TAX }
        CMP #Token.Long
        if (Z) { TAX }
        AST.PopIdx();
        LDA #0
        LDY #8
        STA [ZP.IDX], Y             // (as CreateNode leaves a node's byte 8)
        TXA
        LDY #AST.iVarType
        STA [ZP.IDX], Y
    }

    // A = the type of the expression in IDX as a Token (Char, Int, Long, CharPtr ...): a
    // variable's, constant's or function's own, a literal's, an operation's wider side's (at
    // least an int; a comparison's an int), *p a char. Preserves: IDX
    exprType()
    {
        AST.PushIdx();
        typeIn();
        TAX
        AST.PopIdx();
        TXA
    }
    typeIn()    // Munts: IDX
    {
        nodeType();
        switch (A)
        {
            case AST.NodeType.CharLit:
            {
                LDA #Token.Char
            }
            case AST.NodeType.IntLit:
            {
                literal();
                if (NZ) { LDA #Token.Long } else { LDA #Token.Int }
            }
            case AST.NodeType.Identifier:
            {
                nameToStr();
                AST.FindVariable();
                if (C)
                {
                    LDY #AST.iVarType
                    LDA [ZP.IDX], Y
                    return;
                }
                AST.FindConstant();
                if (C)
                {
                    LDY #AST.iConstType
                    LDA [ZP.IDX], Y
                    return;
                }
                LDA #Token.Int
            }
            case AST.NodeType.CallExpr:
            {
                child();
                nameToStr();
                AST.FindFunction();
                if (C)
                {
                    LDY #AST.iReturnType
                    LDA [ZP.IDX], Y
                    return;
                }
                LDA #Token.Int          // a built-in
            }
            case AST.NodeType.BinOp:
            {
                LDY #AST.iBinOp
                LDA [ZP.IDX], Y
                CMP #AST.BinOpType.LT
                if (C) { LDA #Token.Int return; }   // a comparison, && or ||
                PHA
                child();
                exprType();
                PLY
                CMP #Token.Long
                if (Z) { return; }
                CPY #AST.BinOpType.Shl
                if (C)
                {
                    CPY #AST.BinOpType.Mul
                    if (NC) { LDA #Token.Int return; }  // << >>: the left side's
                }
                next();
                typeIn();
                CMP #Token.Long
                if (Z) { return; }
                LDA #Token.Int
            }
            case AST.NodeType.UnaryOp:
            {
                LDY #AST.iUnaryOp
                LDA [ZP.IDX], Y
                CMP #AST.UnaryOpType.Dereference
                if (Z) { LDA #Token.Char return; }
                CMP #AST.UnaryOpType.Minus
                if (NZ) { LDA #Token.Int return; }   // !
                child();
                typeIn();
                CMP #Token.Char
                if (Z) { LDA #Token.Int }
            }
            case AST.NodeType.PostfixOp:
            case AST.NodeType.Assign:
            {
                child();
                typeIn();
            }
            default:
            {
                LDA #Token.Int
            }
        }
    }

    // STR = the name of the Identifier in IDX
    nameToStr()
    {
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.STRL
        INY
        LDA [ZP.IDX], Y
        STA ZP.STRH
    }

    // ---- the tree

    nodeType()  // A = IDX's node type
    {
        LDA [ZP.IDX]
    }
    child()     // IDX = IDX's first child
    {
        LDY #AST.iChild
        LDA [ZP.IDX], Y                 // (AST.FollowIDX's, here: the walks' every step)
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
    }
    next()      // IDX = IDX's next sibling
    {
        LDY #AST.iNext
        LDA [ZP.IDX], Y                 // (AST.FollowIDX's, here: the walks' every step)
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
    }
    isNull()    // Z set if IDX is 0
    {
        LDA ZP.IDXL
        ORA ZP.IDXH
    }

    // IDX = the first statement of the current function's body (its CompoundStmt's first child)
    bodyChild()
    {
        LDA AST.functionNodeL
        STA ZP.IDXL
        LDA AST.functionNodeH
        STA ZP.IDXH
        child();
        loop
        {
            next();
            nodeType();
            CMP #AST.NodeType.CompoundStmt
            if (Z) { break; }
        }
        child();
    }

    // IDX = the local the Identifier in IDX names (its VarDecl, at the top of the current
    // function's body): C set, or C clear if it names none (names are kept once: the same name
    // is at the same address)
    variable()
    {
        nodeType();
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.STRL
        INY
        LDA [ZP.IDX], Y
        STA ZP.STRH
        bodyChild();
        loop
        {
            isNull();
            if (Z) { CLC return; }
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (Z)
            {
                // its Identifier's name
                LDY #AST.iChild
                LDA [ZP.IDX], Y
                STA ZP.IDYL
                INY
                LDA [ZP.IDX], Y
                STA ZP.IDYH
                LDY #AST.iData
                LDA [ZP.IDY], Y
                CMP ZP.STRL
                if (Z)
                {
                    INY
                    LDA [ZP.IDY], Y
                    CMP ZP.STRH
                    if (Z) { SEC return; }
                }
            }
            next();
        }
    }

    // IDY = the IntLit in IDX's value (4 bytes); A = its bytes 2 and 3 ORed, Z set for an int
    literal()
    {
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDYH
        LDY #2
        LDA [ZP.IDY], Y
        INY
        ORA [ZP.IDY], Y
    }

    // Visits the node in IDX and what is under it (visit() decides): a for's init, condition
    // and next, then its children, until sStop. Preserves: IDX
    walk()
    {
        LDA ZP.IDXL                     // (as AST.PushIdx: the walk's every node, so here
        PHA                             // it is 12 cycles, not a call's 59)
        LDA ZP.IDXH
        PHA
        visit();                        // C set: not what is under it
        if (NC)
        {
            nodeType();
            CMP #AST.NodeType.For
            if (Z)
            {
                LDY #AST.iForInit
                field();
                LDY #AST.iForExit
                field();
                LDY #AST.iForNext
                field();
            }
            children();
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Walks the children of the node in IDX. Preserves: IDX
    children()
    {
        LDA ZP.IDXL                     // (as AST.PushIdx: the walk's every node, so here
        PHA                             // it is 12 cycles, not a call's 59)
        LDA ZP.IDXH
        PHA
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            LDA sStop
            if (NZ) { break; }
            walk();
            next();
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Walks the node that byte Y of IDX points to (if not 0). Preserves: IDX
    field()
    {
        LDA ZP.IDXL                     // (as AST.PushIdx: the walk's every node, so here
        PHA                             // it is 12 cycles, not a call's 59)
        LDA ZP.IDXH
        PHA
        AST.FollowIDX();
        isNull();
        if (NZ) { walk(); }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // The node in IDX, for sMode. C set: not what is under it. Preserves: IDX
    visit()
    {
        LDA sMode
        if (Z) { visitSigns(); return; }
        CMP #wStores
        if (Z) { visitStores(); return; }
        // wMark: a float's f++ or f-- whose value is not used becomes f = f + 1.0, and a * / %
        // with both sides known not negative is marked
        nodeType();
        CMP #AST.NodeType.ExprStmt
        if (Z)
        {
            AST.PushIdx();
            child();
            floatStep();
            AST.PopIdx();
            CLC
            return;
        }
        CMP #AST.NodeType.For
        if (Z)
        {
            AST.PushIdx();
            LDY #AST.iForNext
            AST.FollowIDX();
            floatStep();
            AST.PopIdx();
            CLC
            return;
        }
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.Shr
        if (Z)
        {
            // >> on a char*: logical (marked as an unsigned * / % is; cc2's CMath.Shr16U)
            AST.PushIdx();
            child();
            exprType();
            TAX
            AST.PopIdx();
            CPX #Token.CharPtr
            if (Z)
            {
                LDA #1
                LDY #AST.iUnsigned
                STA [ZP.IDX], Y
            }
            CLC
            return;
        }
        CMP #AST.BinOpType.Mul
        if (NC) { return; }
        CMP #(AST.BinOpType.Mod + 1)
        if (C) { CLC return; }
        AST.PushIdx();
        both();
        AST.PopIdx();
        if (C)
        {
            LDA #1
            LDY #AST.iUnsigned
            STA [ZP.IDX], Y
        }
        CLC
    }

    // The expression in IDX (or 0), whose value is not used: if it is f++ or f-- on a float
    // variable, the PostfixOp becomes the Assign that f += 1.0 (f -= 1.0) makes: f = f + 1.0,
    // which cc2 writes as for any float. Munts: IDX
    floatStep()
    {
        isNull();
        if (Z) { return; }
        nodeType();
        CMP #AST.NodeType.PostfixOp
        if (NZ) { return; }
        AST.PushIdx();                  // the PostfixOp
        child();
        LDA ZP.IDXL
        STA sVarL                       // f
        LDA ZP.IDXH
        STA sVarH
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.STRL
        INY
        LDA [ZP.IDX], Y
        STA ZP.STRH
        AST.FindVariable();
        if (C)
        {
            LDY #AST.iVarType
            LDA [ZP.IDX], Y
            CMP #Token.Float
            if (Z)
            {
                // the BinOp: a copy of f, then 1.0
                LDA #AST.NodeType.BinOp
                AST.CreateNode();
                if (NC) { PLA PLA return; }
                LDA ZP.IDXL
                STA sForL
                LDA ZP.IDXH
                STA sForH
                LDA sVarL
                STA ZP.IDYL
                LDA sVarH
                STA ZP.IDYH
                AST.CloneNode();        // IDY
                if (NC) { PLA PLA return; }
                forNode();              // the BinOp
                AST.AddChild();
                LDA #AST.NodeType.FloatLit
                AST.CreateNode();
                if (NC) { PLA PLA return; }
                AST.PushIdx();
                LDA #4
                STA ZP.ACCL
                STZ ZP.ACCH
                Memory.Allocate();
                if (NC) { PLA PLA PLA PLA Errors.OutOfMemory(); return; }
                LDA #0
                STA [ZP.IDX]
                LDY #1
                STA [ZP.IDX], Y
                INY
                LDA #0x80               // 1.0: 0x3F800000
                STA [ZP.IDX], Y
                INY
                LDA #0x3F
                STA [ZP.IDX], Y
                LDA ZP.IDXL
                STA ZP.ACCL
                LDA ZP.IDXH
                STA ZP.ACCH
                AST.PopIdx();
                AST.SetData();
                LDA ZP.IDXL
                STA ZP.IDYL
                LDA ZP.IDXH
                STA ZP.IDYH
                forNode();
                AST.AddChild();
                // the PostfixOp becomes the Assign, its operator the BinOp's (++: Add, --: Sub)
                AST.PeekIdx();
                LDY #AST.iPostfixOp
                LDA [ZP.IDX], Y
                INC A
                LDY #AST.iBinOp
                STA [sForL], Y
                LDA #AST.NodeType.Assign
                STA [ZP.IDX]
                LDA sForL
                STA ZP.IDYL
                LDA sForH
                STA ZP.IDYH
                AST.AddChild();
            }
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Are both sides of the BinOp in IDX known not negative? C set if so. Munts: IDX
    both()
    {
        child();
        AST.PushIdx();
        nonNeg();
        if (C)
        {
            AST.PeekIdx();
            next();
            nonNeg();
        }
        PLA
        PLA
    }

    // Is the expression in IDX known not negative? C set if so. Munts: IDX
    nonNeg()
    {
        nodeType();
        CMP #AST.NodeType.IntLit
        if (Z)
        {
            // 0..32767
            literal();
            if (NZ) { CLC return; }
            LDY #1
            LDA [ZP.IDY], Y
            ASL A                       // C: negative
            if (C) { CLC return; }
            SEC
            return;
        }
        CMP #AST.NodeType.BinOp
        if (Z)
        {
            LDY #AST.iBinOp
            LDA [ZP.IDX], Y
            CMP #AST.BinOpType.Div
            if (NZ)
            {
                CMP #AST.BinOpType.Mod
                if (NZ) { CLC return; }
            }
            both();
            return;
        }
        variable();
        if (NC) { return; }
        LDY #AST.iVarType
        LDA [ZP.IDX], Y
        CMP #Token.Char
        if (Z) { SEC return; }
        LDY #iNonNeg                    // (0 but for an int local still a candidate)
        LDA [ZP.IDX], Y
        CMP #1
    }

    // Does the expression in IDX name a candidate? C set if so, IDX = its VarDecl. Munts: IDX
    candidate()
    {
        variable();
        if (NC) { return; }
        LDY #iNonNeg
        LDA [ZP.IDX], Y
        CMP #1
    }

    // The expression in IDX is stored to: a candidate it names is one no longer. Munts: IDX
    drop()
    {
        candidate();
        if (C)
        {
            LDA #0
            LDY #iNonNeg
            STA [ZP.IDX], Y
            INC sChanged
        }
    }

    // Does the expression in IDX name the variable sVar? C set if so. Munts: IDX
    isVar()
    {
        variable();
        if (NC) { return; }
        LDA ZP.IDXL
        CMP sVarL
        if (NZ) { CLC return; }
        LDA ZP.IDXH
        CMP sVarH
        if (NZ) { CLC return; }
        SEC
    }

    // wSigns: a store drops its variable unless what it stores is known not negative; a for
    // whose next is a candidate's v++ and whose condition bounds v is walked without its next,
    // unless its condition or body stores v.
    visitSigns()
    {
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            AST.PushIdx();
            signsFor();
            PLA
            STA ZP.IDXH
            PLA
            STA ZP.IDXL
            return;
        }
        CMP #AST.NodeType.PostfixOp
        if (Z)
        {
            AST.PushIdx();
            child();
            drop();
            AST.PopIdx();
            CLC
            return;
        }
        CMP #AST.NodeType.Assign
        if (NZ) { CLC return; }
        AST.PushIdx();
        child();
        candidate();
        if (C)
        {
            AST.PeekIdx();
            child();
            next();
            nonNeg();
            if (NC)
            {
                AST.PeekIdx();
                child();
                drop();
            }
        }
        AST.PopIdx();
        CLC
    }

    // The For in IDX (wSigns). C set if it was walked here (its next a candidate's bounded v++).
    // Munts: IDX
    signsFor()
    {
        LDA ZP.IDXL
        STA sForL
        LDA ZP.IDXH
        STA sForH
        LDY #AST.iForNext
        AST.FollowIDX();
        isNull();
        if (Z) { CLC return; }
        nodeType();
        CMP #AST.NodeType.PostfixOp
        if (NZ) { CLC return; }
        LDY #AST.iPostfixOp
        LDA [ZP.IDX], Y
        CMP #AST.PostfixOpType.Increment
        if (NZ) { CLC return; }
        child();
        candidate();
        if (NC) { return; }
        LDA ZP.IDXL
        STA sVarL
        LDA ZP.IDXH
        STA sVarH
        forNode();
        LDY #AST.iForExit
        AST.FollowIDX();
        bounded();
        if (NC) { return; }
        // its condition and body do not store v?
        LDA #wStores
        STA sMode
        forNode();
        LDY #AST.iForExit
        field();
        children();
        STZ sMode                       // wSigns
        LDA sStop
        STZ sStop
        if (NZ) { CLC return; }
        // v++ keeps v not negative: the rest
        forNode();
        LDY #AST.iForInit
        field();
        LDY #AST.iForExit
        field();
        children();
        SEC
    }

    // IDX = sFor
    forNode()
    {
        LDA sForL
        STA ZP.IDXL
        LDA sForH
        STA ZP.IDXH
    }

    // Is the condition in IDX (or 0) sVar < an int literal or an int or char local, or
    // sVar <= a literal under 32512? C set if so. Munts: IDX
    bounded()
    {
        isNull();
        if (Z) { CLC return; }
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        PHA
        child();
        AST.PushIdx();
        isVar();
        AST.PopIdx();
        if (NC) { PLA return; }
        next();                         // the bound
        PLX                             // the operator
        nodeType();
        CMP #AST.NodeType.IntLit
        if (Z)
        {
            literal();
            if (NZ) { CLC return; }     // a long
            CPX #AST.BinOpType.LT
            if (Z) { SEC return; }      // v < it is under 32767
            CPX #AST.BinOpType.LE
            if (NZ) { CLC return; }
            LDA #0x7E
            LDY #1
            CMP [ZP.IDY], Y             // C: its high byte is 0x7E or less
            return;
        }
        CPX #AST.BinOpType.LT
        if (NZ) { CLC return; }
        variable();
        if (NC) { return; }
        LDY #AST.iVarType
        LDA [ZP.IDX], Y
        CMP #Token.Int
        if (Z) { SEC return; }
        CMP #Token.Char
        if (Z) { SEC return; }
        CLC
    }

    // wStores: a store to sVar: sStop
    visitStores()
    {
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ)
        {
            CMP #AST.NodeType.PostfixOp
            if (NZ) { CLC return; }
        }
        AST.PushIdx();
        child();
        isVar();
        if (C) { INC sStop }
        AST.PopIdx();
        CLC
    }
}

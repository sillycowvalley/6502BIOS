unit Parse
{
    // hc2's reading of a method's body (src/Hopper6502.Hopper/Compiler/Parser.cs: Block, Statement,
    // Simple, If, For, Switch, Type, IsDeclaration, Expression and below) from the tokens hc made
    // (Tokens.asm) into syntax trees (Ast.asm). Each reading answers its node in ACC; a node being
    // made waits on a stack of nodes (push, pop, setTop). The binary operators are read by
    // precedence climbing, which makes the trees Parser.Binary makes without its ten levels of
    // recursion (the 6502's stack is 256 bytes).

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte parseSlots = 0x60;           // 0x60-0x6F
    const uint cur        = parseSlots+0;   // the token being read
    const byte curL       = parseSlots+0;
    const byte curH       = parseSlots+1;
    const byte LineL      = parseSlots+2;   // its line
    const byte LineH      = parseSlots+3;
    const byte catchSP    = parseSlots+4;   // not 0: IsDeclaration's catch point (an error goes back to it)
    const byte nsp        = parseSlots+5;   // the node stack's top (bytes used)
    const byte n          = parseSlots+6;
    const byte prec       = parseSlots+7;
    const byte ErrorL     = parseSlots+8;   // why a body could not be read; its line in Line
    const byte ErrorH     = parseSlots+9;
    const byte FailSP     = parseSlots+10;  // the stack to go back to on an error (hc2 sets it)
    const byte catchNsp   = parseSlots+11;
    const byte catchFreeL = parseSlots+12;
    const byte catchFreeH = parseSlots+13;
    const byte field      = parseSlots+14;

    const byte[] nodes = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                           0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const string errSemi       = "';' expected";
    const string errParen      = "'(' expected";
    const string errParenEnd   = "')' expected";
    const string errBrace      = "'{' expected";
    const string errBraceEnd   = "'}' expected";
    const string errBracket    = "']' expected";
    const string errColon      = "':' expected";
    const string errGreater    = "'>' expected";
    const string errIn         = "'in' expected";
    const string errName       = "a name expected";
    const string errType       = "a type expected";
    const string errExpression = "an expression expected";
    const string errStatement  = "a statement is an assignment, ++, --, a call or a declaration";
    const string errForeach    = "foreach takes 'var' and a name";
    const string errFor        = "a for loop's condition is required (loop is the endless loop)";
    const string errDefault2   = "a second default";
    const string errDefaultEnd = "default comes last";
    const string errCase       = "'case' or 'default' expected";
    const string errShift      = "a shift's operand may not be an unparenthesised + or -";
    const string errDict       = "dictionaries are not supported yet";
    const string errNodes      = "a method too big for memory";
    const string errDeep       = "nested too deep";

    // The cursor at the token at A (low), Y (high), on line ACC; the node stack empty.
    At()
    {
        STA curL
        STY curH
        LDA ZP.ACCL
        STA LineL
        LDA ZP.ACCH
        STA LineH
        STZ catchSP
        STZ nsp
    }

    // An error: the message at A, Y, on the current token's line. Back to IsDeclaration's catch
    // point (which answers "not a declaration") or to FailSP (C clear).
    fail()
    {
        LDX catchSP
        if (NZ)
        {
            STZ catchSP
            TXS
            LDA catchNsp
            STA nsp
            LDA catchFreeL
            STA Ast.freeL
            LDA catchFreeH
            STA Ast.freeH
            CLC
            return;                 // from isDeclaration's try: not a declaration
        }
        STA ErrorL
        STY ErrorH
        kind();
        LDX FailSP
        TXS
        CLC
    }

    // ---- the tokens ----

    // A = the token at cur, line marks stepped over (Line kept); Z set at the end
    kind()
    {
        loop
        {
            LDA [cur]
            CMP #Tokens.TLine
            if (NZ) { ORA #0 return; }
            LDY #1
            LDA [cur], Y
            CLC
            ADC LineL
            STA LineL
            if (C) { INC LineH }
            CLC
            LDA curL
            ADC #2
            STA curL
            if (C) { INC curH }
        }
    }

    // cur past the token there
    skip()
    {
        kind();
        LDX #1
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
            LDA [cur], Y
            CLC
            ADC #2
            TAX
            if (C) { INC curH }
        }
        TXA
        CLC
        ADC curL
        STA curL
        if (C) { INC curH }
    }

    // A = the token after the one at cur (cur and Line kept)
    after()
    {
        LDA curL
        PHA
        LDA curH
        PHA
        LDA LineL
        PHA
        LDA LineH
        PHA
        skip();
        kind();
        STA n
        PLA
        STA LineH
        PLA
        STA LineL
        PLA
        STA curH
        PLA
        STA curL
        LDA n
    }

    // C set (and the token taken) if the token at cur is A
    accept()
    {
        STA n
        kind();
        CMP n
        if (NZ) { CLC return; }
        skip();
        SEC
    }

    // the token at cur must be A (else the message at X, Y): taken
    expect()
    {
        STA n
        kind();
        CMP n
        if (NZ)
        {
            TXA
            fail();
        }
        skip();
    }

    semicolon()
    {
        LDA #(Tokens.TSymbol + Tokens.SSemicolon)
        LDX #(errSemi % 256)
        LDY #(errSemi / 256)
        expect();
    }

    openParen()
    {
        LDA #(Tokens.TSymbol + Tokens.SLParen)
        LDX #(errParen % 256)
        LDY #(errParen / 256)
        expect();
    }

    closeParen()
    {
        LDA #(Tokens.TSymbol + Tokens.SRParen)
        LDX #(errParenEnd % 256)
        LDY #(errParenEnd / 256)
        expect();
    }

    // C set if the token at cur is A
    isToken()
    {
        STA n
        kind();
        CMP n
        if (Z) { SEC return; }
        CLC
    }

    // a name: ACC its number, taken
    expectName()
    {
        kind();
        CMP #Tokens.TName
        if (NZ) { LDA #(errName % 256) LDY #(errName / 256) fail(); }
        LDY #1
        LDA [cur], Y
        STA ZP.ACCL
        INY
        LDA [cur], Y
        STA ZP.ACCH
        skip();
    }

    // ---- the nodes ----

    // a new node of kind A on the current token's line: ACC (and Ast.Node)
    node()
    {
        PHA
        kind();
        LDA LineL
        STA ZP.TOP0
        LDA LineH
        STA ZP.TOP1
        PLA
        Ast.New();
        if (NC) { LDA #(errNodes % 256) LDY #(errNodes / 256) fail(); }
        LDA Ast.NodeL
        STA ZP.ACCL
        LDA Ast.NodeH
        STA ZP.ACCH
    }

    // ACC onto the node stack
    push()
    {
        LDX nsp
        CPX #254
        if (C) { LDA #(errDeep % 256) LDY #(errDeep / 256) fail(); }
        LDA ZP.ACCL
        STA nodes, X
        LDA ZP.ACCH
        STA nodes+1, X
        INX
        INX
        STX nsp
    }

    // ACC = the node stack's top, taken off
    pop()
    {
        DEC nsp
        DEC nsp
        LDX nsp
        LDA nodes, X
        STA ZP.ACCL
        LDA nodes+1, X
        STA ZP.ACCH
    }

    // IDX = the node X bytes below the top (0: the top)
    under()
    {
        STX n
        LDA nsp
        SEC
        SBC #2
        SEC
        SBC n
        TAX
        LDA nodes, X
        STA ZP.IDXL
        LDA nodes+1, X
        STA ZP.IDXH
    }

    // the top node's field Y (2 bytes) = ACC
    setTop()
    {
        PHY
        LDX #0
        under();
        PLY
        LDA ZP.ACCL
        STA [ZP.IDX], Y
        INY
        LDA ZP.ACCH
        STA [ZP.IDX], Y
    }

    // the top node's byte field E = A
    setTopE()
    {
        PHA
        LDX #0
        under();
        PLA
        LDY #Ast.E
        STA [ZP.IDX], Y
    }

    // ACC onto a list: the stack holds the list's owner, then its last item (0 when none yet); the
    // first goes in the owner's field Y, the others after the last. The last becomes ACC.
    link()
    {
        STY field
        LDX #0
        under();                    // the last
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (Z)
        {
            LDX #2
            under();                // the owner
            LDY field
        }
        else
        {
            LDY #Ast.Next
        }
        LDA ZP.ACCL
        STA [ZP.IDX], Y
        INY
        LDA ZP.ACCH
        STA [ZP.IDX], Y
        // the last = ACC
        LDX nsp
        LDA ZP.ACCL
        STA nodes-2, X
        LDA ZP.ACCH
        STA nodes-1, X
    }

    // ---- statements ----

    // { statements }: ACC the block
    Block()
    {
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        isToken();
        if (NC) { LDA #(errBrace % 256) LDY #(errBrace / 256) fail(); }
        LDA #Ast.SBlock
        node();
        skip();
        push();                     // the block
        STZ ZP.ACCL
        STZ ZP.ACCH
        push();                     // the last statement: none
        loop
        {
            LDA #(Tokens.TSymbol + Tokens.SRBrace)
            isToken();
            if (C) { break; }
            kind();
            if (Z) { LDA #(errBraceEnd % 256) LDY #(errBraceEnd / 256) fail(); }
            Statement();
            LDY #Ast.A
            link();
        }
        skip();
        pop();
        pop();
    }

    // a statement: ACC
    Statement()
    {
        kind();
        CMP #(Tokens.TSymbol + Tokens.SLBrace)
        if (Z) { Block(); return; }
        CMP #(Tokens.TKeyword + Tokens.KIf)
        if (Z) { ifStatement(); return; }
        CMP #(Tokens.TKeyword + Tokens.KWhile)
        if (Z) { whileStatement(); return; }
        CMP #(Tokens.TKeyword + Tokens.KLoop)
        if (Z)
        {
            LDA #Ast.SLoop
            node();
            skip();
            push();
            Block();
            LDY #Ast.B
            setTop();
            pop();
            return;
        }
        CMP #(Tokens.TKeyword + Tokens.KFor)
        if (Z) { forStatement(); return; }
        CMP #(Tokens.TKeyword + Tokens.KSwitch)
        if (Z) { switchStatement(); return; }
        CMP #(Tokens.TKeyword + Tokens.KForeach)
        if (Z) { foreachStatement(); return; }
        CMP #(Tokens.TKeyword + Tokens.KBreak)
        if (Z) { LDA #Ast.SBreak bare(); return; }
        CMP #(Tokens.TKeyword + Tokens.KContinue)
        if (Z) { LDA #Ast.SContinue bare(); return; }
        CMP #(Tokens.TKeyword + Tokens.KReturn)
        if (Z)
        {
            LDA #Ast.SReturn
            node();
            skip();
            push();
            LDA #(Tokens.TSymbol + Tokens.SSemicolon)
            isToken();
            if (NC)
            {
                Expression();
                LDY #Ast.A
                setTop();
            }
            semicolon();
            pop();
            return;
        }
        simple();
        push();
        semicolon();
        pop();
    }

    // break; or continue;: a node of kind A
    bare()
    {
        node();
        push();
        skip();
        semicolon();
        pop();
    }

    // if ( condition ) block [else (if | block)]
    ifStatement()
    {
        LDA #Ast.SIf
        node();
        skip();
        push();
        openParen();
        Expression();
        LDY #Ast.A
        setTop();
        closeParen();
        Block();
        LDY #Ast.B
        setTop();
        LDA #(Tokens.TKeyword + Tokens.KElse)
        accept();
        if (C)
        {
            LDA #(Tokens.TKeyword + Tokens.KIf)
            isToken();
            if (C) { ifStatement(); } else { Block(); }
            LDY #Ast.C
            setTop();
        }
        pop();
    }

    // while ( condition ) block
    whileStatement()
    {
        LDA #Ast.SWhile
        node();
        skip();
        push();
        openParen();
        Expression();
        LDY #Ast.A
        setTop();
        closeParen();
        Block();
        LDY #Ast.B
        setTop();
        pop();
    }

    // for ( [simple] ; condition ; [simple] ) block
    forStatement()
    {
        LDA #Ast.SFor
        node();
        skip();
        push();
        openParen();
        LDA #(Tokens.TSymbol + Tokens.SSemicolon)
        isToken();
        if (NC)
        {
            simple();
            LDY #Ast.C
            setTop();
        }
        semicolon();
        LDA #(Tokens.TSymbol + Tokens.SSemicolon)
        isToken();
        if (C) { LDA #(errFor % 256) LDY #(errFor / 256) fail(); }
        Expression();
        LDY #Ast.A
        setTop();
        semicolon();
        LDA #(Tokens.TSymbol + Tokens.SRParen)
        isToken();
        if (NC)
        {
            simple();
            LDY #Ast.D
            setTop();
        }
        closeParen();
        Block();
        LDY #Ast.B
        setTop();
        pop();
    }

    // foreach ( var name in collection ) block
    foreachStatement()
    {
        LDA #Ast.SForeach
        node();
        skip();
        push();
        openParen();
        LDA #(Tokens.TKeyword + Tokens.KVar)
        accept();
        if (NC) { LDA #(errForeach % 256) LDY #(errForeach / 256) fail(); }
        expectName();
        LDY #Ast.A
        setTop();
        LDA #(Tokens.TKeyword + Tokens.KIn)
        LDX #(errIn % 256)
        LDY #(errIn / 256)
        expect();
        Expression();
        LDY #Ast.C
        setTop();
        closeParen();
        Block();
        LDY #Ast.B
        setTop();
        pop();
    }

    // switch ( value ) { case labels: block ... default: block }
    switchStatement()
    {
        LDA #Ast.SSwitch
        node();
        skip();
        push();
        openParen();
        Expression();
        LDY #Ast.A
        setTop();
        closeParen();
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        LDX #(errBrace % 256)
        LDY #(errBrace / 256)
        expect();
        STZ ZP.ACCL
        STZ ZP.ACCH
        push();                     // the last case
        loop
        {
            LDA #(Tokens.TSymbol + Tokens.SRBrace)
            isToken();
            if (C) { break; }
            LDA #(Tokens.TKeyword + Tokens.KDefault)
            isToken();
            if (C)
            {
                LDX #2
                under();            // the switch
                LDY #Ast.C
                LDA [ZP.IDX], Y
                INY
                ORA [ZP.IDX], Y
                if (NZ) { LDA #(errDefault2 % 256) LDY #(errDefault2 / 256) fail(); }
                skip();
                LDA #(Tokens.TSymbol + Tokens.SColon)
                LDX #(errColon % 256)
                LDY #(errColon / 256)
                expect();
                Block();
                // the switch's default
                LDX #2
                under();
                LDY #Ast.C
                LDA ZP.ACCL
                STA [ZP.IDX], Y
                INY
                LDA ZP.ACCH
                STA [ZP.IDX], Y
                continue;
            }
            // after a default, only the end
            LDX #2
            under();
            LDY #Ast.C
            LDA [ZP.IDX], Y
            INY
            ORA [ZP.IDX], Y
            if (NZ) { LDA #(errDefaultEnd % 256) LDY #(errDefaultEnd / 256) fail(); }
            switchCase();
            LDY #Ast.B
            link();
        }
        skip();
        pop();
        pop();
    }

    // case labels (each low [.. high], separated by ','): block: ACC the case
    switchCase()
    {
        LDA #Ast.SCase
        node();
        push();                     // the case
        STZ ZP.ACCL
        STZ ZP.ACCH
        push();                     // its last label
        loop
        {
            LDA #(Tokens.TKeyword + Tokens.KCase)
            accept();
            if (NC) { break; }
            loop
            {
                LDA #Ast.SLabel
                node();
                push();
                Expression();
                LDY #Ast.A
                setTop();
                // a range: low .. high
                LDA #(Tokens.TSymbol + Tokens.SDot)
                isToken();
                if (C)
                {
                    after();
                    CMP #(Tokens.TSymbol + Tokens.SDot)
                    if (Z)
                    {
                        skip();
                        skip();
                        Expression();
                        LDY #Ast.B
                        setTop();
                    }
                }
                pop();
                LDY #Ast.A
                link();
                LDA #(Tokens.TSymbol + Tokens.SComma)
                accept();
                if (NC) { break; }
            }
            LDA #(Tokens.TSymbol + Tokens.SColon)
            LDX #(errColon % 256)
            LDY #(errColon / 256)
            expect();
        }
        // no label: neither case nor default
        LDX #0
        under();
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (Z) { LDA #(errCase % 256) LDY #(errCase / 256) fail(); }
        pop();                      // the last label
        Block();
        LDY #Ast.B
        setTop();
        pop();
    }

    // _ = value | Type name [= init] | target (= | op= ) value | target ++/-- | call  (no ';')
    simple()
    {
        // _ = : a discard
        kind();
        CMP #Tokens.TName
        if (Z)
        {
            isUnderscore();
            if (C)
            {
                after();
                CMP #(Tokens.TSymbol + Tokens.SAssign)
                if (Z)
                {
                    LDA #Ast.SDiscard
                    node();
                    push();
                    skip();
                    skip();
                    Expression();
                    LDY #Ast.A
                    setTop();
                    pop();
                    return;
                }
            }
        }
        isDeclaration();
        if (C)
        {
            Type();
            push();                 // the type, until the node is made
            kind();
            LDA #Ast.SLocal
            node();                 // its line: the name's
            push();
            expectName();
            LDY #Ast.A
            setTop();
            LDX #2
            under();                // the type
            LDA ZP.IDXL
            STA ZP.ACCL
            LDA ZP.IDXH
            STA ZP.ACCH
            LDY #Ast.B
            setTop();
            LDA #(Tokens.TSymbol + Tokens.SAssign)
            accept();
            if (C)
            {
                Expression();
                LDY #Ast.C
                setTop();
            }
            pop();
            LDA ZP.ACCL             // (the local: kept while the type is dropped)
            PHA
            LDA ZP.ACCH
            PHA
            pop();
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            return;
        }
        postfix();
        push();                     // the target
        kind();
        STA n
        isAssignOp();
        if (C)
        {
            LDA #Ast.SAssign
            node();
            LDA n
            STA prec
            skip();
            pop();                  // the target
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            LDA Ast.NodeL
            STA ZP.ACCL
            LDA Ast.NodeH
            STA ZP.ACCH
            push();                 // the assignment
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            LDY #Ast.A
            setTop();
            LDA prec
            setTopE();
            Expression();
            LDY #Ast.B
            setTop();
            pop();
            return;
        }
        LDA n
        CMP #(Tokens.TSymbol + Tokens.SPlusPlus)
        if (Z) { LDA #1 incDec(); return; }
        CMP #(Tokens.TSymbol + Tokens.SMinusMinus)
        if (Z) { LDA #0 incDec(); return; }
        // a call
        LDX #0
        under();
        LDA [ZP.IDX]
        CMP #Ast.XCall
        if (NZ) { LDA #(errStatement % 256) LDY #(errStatement / 256) fail(); }
        LDA #Ast.SCall
        node();
        pop();                      // the call
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDA Ast.NodeL
        STA ZP.ACCL
        LDA Ast.NodeH
        STA ZP.ACCH
        push();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        LDY #Ast.A
        setTop();
        pop();
    }

    // target ++ (A 1) or -- (A 0): the target is on the node stack
    incDec()
    {
        PHA
        LDA #Ast.SIncDec
        node();
        skip();
        pop();                      // the target
        LDY #Ast.A
        LDA ZP.ACCL
        STA [Ast.Node], Y
        INY
        LDA ZP.ACCH
        STA [Ast.Node], Y
        PLA
        LDY #Ast.E
        STA [Ast.Node], Y
        LDA Ast.NodeL
        STA ZP.ACCL
        LDA Ast.NodeH
        STA ZP.ACCH
    }

    // C set if A (a token) is =, +=, -=, *=, /=, %=, &= or |=
    isAssignOp()
    {
        CMP #(Tokens.TSymbol + Tokens.SAssign)
        if (Z) { SEC return; }
        CMP #(Tokens.TSymbol + Tokens.SPlusEq)
        if (NC) { return; }
        CMP #(Tokens.TSymbol + Tokens.SOrEq + 1)
        if (C) { CLC return; }
        SEC
    }

    // C set if the name at cur is "_"
    isUnderscore()
    {
        LDY #1
        LDA [cur], Y
        STA ZP.ACCL
        INY
        LDA [cur], Y
        STA ZP.ACCH
        HC2.IsUnderscore();
    }

    // C set if a local's declaration starts here: a type, then a name (Parser.IsDeclaration)
    isDeclaration()
    {
        kind();
        CMP #(Tokens.TSymbol + Tokens.SLess)
        if (Z) { SEC return; }
        isSimpleType();
        if (C)
        {
            after();
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z) { CLC return; }
            SEC
            return;
        }
        kind();
        CMP #Tokens.TName
        if (NZ) { CLC return; }
        // try the type: back where it started either way, its nodes let go
        LDA curL
        PHA
        LDA curH
        PHA
        LDA LineL
        PHA
        LDA LineH
        PHA
        LDA nsp
        STA catchNsp
        LDA Ast.freeL
        STA catchFreeL
        LDA Ast.freeH
        STA catchFreeH
        tryType();                  // C: a type then a name
        STZ catchSP
        LDA catchFreeL
        STA Ast.freeL
        LDA catchFreeH
        STA Ast.freeH
        PLA
        STA LineH
        PLA
        STA LineL
        PLA
        STA curH
        PLA
        STA curL
    }

    // a type then a name: C set; an error inside comes back here with C clear (fail)
    tryType()
    {
        TSX
        STX catchSP
        Type();
        kind();
        CMP #Tokens.TName
        if (Z) { SEC return; }
        CLC
    }

    // C set if A is a keyword that names a type (Parser.SimpleTypes)
    isSimpleType()
    {
        LDX #0
        loop
        {
            LDY simpleTypes, X
            if (Z) { CLC return; }
            STY n
            CMP n
            if (Z) { SEC return; }
            INX
        }
    }

    const byte[] simpleTypes = {
        Tokens.TKeyword + Tokens.KBool, Tokens.TKeyword + Tokens.KByte, Tokens.TKeyword + Tokens.KChar,
        Tokens.TKeyword + Tokens.KUint, Tokens.TKeyword + Tokens.KInt, Tokens.TKeyword + Tokens.KLong,
        Tokens.TKeyword + Tokens.KFloat, Tokens.TKeyword + Tokens.KString, Tokens.TKeyword + Tokens.KType,
        Tokens.TKeyword + Tokens.KVariant, Tokens.TKeyword + Tokens.KFile, Tokens.TKeyword + Tokens.KDirectory,
        Tokens.TKeyword + Tokens.KDelegate, 0 };

    // ---- types ----

    // keyword | name(.name)* | < Type > , then [ size? ] unless a list: ACC a TType node
    //   E the keyword (0 for a name); A the name (B the unit's name for Unit.Name, A then the
    //   type's); C the size (an expression), D the list's element; bit 0 of byte E+... see Ast
    Type()
    {
        LDA #Ast.TType
        node();
        push();
        kind();
        CMP #(Tokens.TSymbol + Tokens.SLess)
        if (Z)
        {
            skip();
            Type();
            LDY #Ast.D
            setTop();
            LDA #(Tokens.TSymbol + Tokens.SComma)
            isToken();
            if (C) { LDA #(errDict % 256) LDY #(errDict / 256) fail(); }
            LDA #(Tokens.TSymbol + Tokens.SGreater)
            LDX #(errGreater % 256)
            LDY #(errGreater / 256)
            expect();
            pop();
            return;
        }
        CMP #Tokens.TName
        if (Z)
        {
            expectName();
            LDY #Ast.A
            setTop();
            // Unit.Name: only one dot is meaningful (Unit.Type)
            loop
            {
                LDA #(Tokens.TSymbol + Tokens.SDot)
                isToken();
                if (NC) { break; }
                after();
                CMP #Tokens.TName
                if (NZ) { break; }
                skip();
                // the name so far is the unit's
                LDX #0
                under();
                LDY #Ast.A
                LDA [ZP.IDX], Y
                PHA
                INY
                LDA [ZP.IDX], Y
                LDY #(Ast.B + 1)
                STA [ZP.IDX], Y
                DEY
                PLA
                STA [ZP.IDX], Y
                expectName();
                LDY #Ast.A
                setTop();
            }
        }
        else
        {
            isSimpleType();
            if (NC) { LDA #(errType % 256) LDY #(errType / 256) fail(); }
            kind();
            setTopE();
            skip();
        }
        // an array: [ size? ]
        LDA #(Tokens.TSymbol + Tokens.SLBracket)
        accept();
        if (C)
        {
            // the array mark: the line's high bit... kept in byte E's bit 7 for an array
            LDX #0
            under();
            LDY #Ast.E
            LDA [ZP.IDX], Y
            ORA #0x80
            STA [ZP.IDX], Y
            LDA #(Tokens.TSymbol + Tokens.SRBracket)
            isToken();
            if (NC)
            {
                Expression();
                LDY #Ast.C
                setTop();
            }
            LDA #(Tokens.TSymbol + Tokens.SRBracket)
            LDX #(errBracket % 256)
            LDY #(errBracket / 256)
            expect();
        }
        pop();
    }

    // ---- expressions ----

    // Expression: condition [? a : b]
    Expression()
    {
        binary0();
        LDA #(Tokens.TSymbol + Tokens.SQuestion)
        isToken();
        if (NC) { return; }
        push();                     // the condition
        LDA #Ast.XCond
        node();
        skip();
        pop();
        LDY #Ast.A
        LDA ZP.ACCL
        STA [Ast.Node], Y
        INY
        LDA ZP.ACCH
        STA [Ast.Node], Y
        LDA Ast.NodeL
        STA ZP.ACCL
        LDA Ast.NodeH
        STA ZP.ACCH
        push();
        Expression();
        LDY #Ast.B
        setTop();
        LDA #(Tokens.TSymbol + Tokens.SColon)
        LDX #(errColon % 256)
        LDY #(errColon / 256)
        expect();
        Expression();
        LDY #Ast.C
        setTop();
        pop();
    }

    binary0()
    {
        LDA #1
        binary();
    }

    // A = the binary operator at cur's precedence (1 ||, 2 &&, 3 |, 4 ^, 5 &, 6 == !=,
    // 7 < <= > >=, 8 << >>, 9 + -, 10 * / %), 0 if it is not one
    precedence()
    {
        kind();
        SEC
        SBC #Tokens.TSymbol
        if (NC) { LDA #0 return; }
        CMP #Tokens.SymbolCount
        if (C) { LDA #0 return; }
        TAX
        LDA precedences, X
    }

    // each symbol's precedence as a binary operator (Tokens' order)
    const byte[] precedences = {
        0, 0, 0, 0, 0, 0, 0, 0, 0,          // ++ -- += -= *= /= %= &= |=
        6, 6, 7, 7, 8, 8, 2, 1,             // == != <= >= << >> && ||
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,    // { } ( ) [ ] ; , : . ?
        9, 9, 10, 10, 10, 0, 7, 7, 0,       // + - * / % = < > !
        5, 3, 4, 0 };                       // & | ^ ~

    // operators of precedence A and above, left to right: ACC
    binary()
    {
        PHA                         // the least precedence
        unary();
        loop
        {
            precedence();
            if (Z) { break; }
            STA prec
            PLA
            PHA
            CMP prec
            if (Z) { } else { if (C) { break; } }  // below the least: not ours
            // take it: left (ACC) op right
            push();                 // the left
            kind();
            SEC
            SBC #Tokens.TSymbol
            PHA                     // the operator
            LDA #Ast.XBinary
            node();
            skip();
            PLA
            PHA
            LDY #Ast.E
            STA [Ast.Node], Y
            pop();                  // the left
            LDY #Ast.A
            LDA ZP.ACCL
            STA [Ast.Node], Y
            INY
            LDA ZP.ACCH
            STA [Ast.Node], Y
            LDA Ast.NodeL
            STA ZP.ACCL
            LDA Ast.NodeH
            STA ZP.ACCH
            push();                 // the binary
            PLA                     // the operator
            PHA
            TAX
            LDA precedences, X
            INC A
            binary();               // the right: tighter operators
            LDY #Ast.B
            setTop();
            PLA
            // a shift: neither side an unparenthesised + or -
            CMP #Tokens.SShiftLeft
            if (Z) { shiftCheck(); }
            CMP #Tokens.SShiftRight
            if (Z) { shiftCheck(); }
            pop();
        }
        PLA
    }

    // the binary on the node stack: a side that is a + or - not in parentheses is an error
    shiftCheck()
    {
        LDY #Ast.A
        shiftSide();
        LDY #Ast.B
        shiftSide();
        LDA #Tokens.SShiftLeft      // (the caller compares A again)
    }

    shiftSide()
    {
        PHY
        LDX #0
        under();
        PLY
        LDA [ZP.IDX], Y
        PHA
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        LDA [ZP.IDX]
        CMP #Ast.XBinary
        if (NZ) { return; }
        LDY #Ast.E
        LDA [ZP.IDX], Y
        BIT #Ast.Parenthesised
        if (NZ) { return; }
        CMP #Tokens.SPlus
        if (Z) { LDA #(errShift % 256) LDY #(errShift / 256) fail(); }
        CMP #Tokens.SMinus
        if (Z) { LDA #(errShift % 256) LDY #(errShift / 256) fail(); }
    }

    // - + ! ~ unary, or postfix
    unary()
    {
        kind();
        CMP #(Tokens.TSymbol + Tokens.SMinus)
        if (Z) { unaryOp(); return; }
        CMP #(Tokens.TSymbol + Tokens.SPlus)
        if (Z) { unaryOp(); return; }
        CMP #(Tokens.TSymbol + Tokens.SNot)
        if (Z) { unaryOp(); return; }
        CMP #(Tokens.TSymbol + Tokens.STilde)
        if (Z) { unaryOp(); return; }
        postfix();
    }

    unaryOp()
    {
        SEC
        SBC #Tokens.TSymbol
        PHA
        LDA #Ast.XUnary
        node();
        skip();
        push();
        PLA
        setTopE();
        unary();
        LDY #Ast.A
        setTop();
        pop();
    }

    // primary, then .name, (args), [index]
    postfix()
    {
        primary();
        loop
        {
            kind();
            CMP #(Tokens.TSymbol + Tokens.SDot)
            if (Z)
            {
                after();
                CMP #(Tokens.TSymbol + Tokens.SDot)
                if (Z) { return; }  // ".." of a case's range
                push();             // the target
                skip();
                kind();
                LDA #Ast.XMember
                node();             // its line: the name's
                pop();
                LDY #Ast.A
                LDA ZP.ACCL
                STA [Ast.Node], Y
                INY
                LDA ZP.ACCH
                STA [Ast.Node], Y
                LDA Ast.NodeL
                STA ZP.ACCL
                LDA Ast.NodeH
                STA ZP.ACCH
                push();
                expectName();
                LDY #Ast.B
                setTop();
                pop();
                continue;
            }
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z)
            {
                LDA #Ast.XCall
                wrap();             // the call, the callee in A
                arguments();
                pop();
                continue;
            }
            CMP #(Tokens.TSymbol + Tokens.SLBracket)
            if (Z)
            {
                LDA #Ast.XIndex
                wrap();
                skip();
                Expression();
                LDY #Ast.B
                setTop();
                LDA #(Tokens.TSymbol + Tokens.SRBracket)
                LDX #(errBracket % 256)
                LDY #(errBracket / 256)
                expect();
                pop();
                continue;
            }
            return;
        }
    }

    // a node of kind A with ACC in its A, pushed
    wrap()
    {
        PHA
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        PLA
        STA ZP.TOP2                 // (kept: node uses TOP0/1)
        PLA
        STA ZP.TOP3
        PLA
        node();
        LDY #Ast.A
        LDA ZP.TOP3
        STA [Ast.Node], Y
        INY
        LDA ZP.TOP2
        STA [Ast.Node], Y
        LDA Ast.NodeL
        STA ZP.ACCL
        LDA Ast.NodeH
        STA ZP.ACCH
        push();
    }

    // ( [ref] expression, ... ): onto the call on the node stack (its B)
    arguments()
    {
        openParen();
        STZ ZP.ACCL
        STZ ZP.ACCH
        push();                     // the last argument
        LDA #(Tokens.TSymbol + Tokens.SRParen)
        isToken();
        if (NC)
        {
            loop
            {
                LDA #Ast.XArg
                node();
                push();
                LDA #(Tokens.TKeyword + Tokens.KRef)
                accept();
                LDA #0
                ROL A
                setTopE();
                Expression();
                LDY #Ast.A
                setTop();
                pop();
                LDY #Ast.B
                link();
                LDA #(Tokens.TSymbol + Tokens.SComma)
                accept();
                if (NC) { break; }
            }
        }
        pop();
        closeParen();
    }

    // a literal, a name, true/false, ( expression ), or a cast: keyword ( expression )
    primary()
    {
        kind();
        CMP #Tokens.TInteger
        if (Z) { LDA #Ast.XInt literal4(); return; }
        CMP #Tokens.TFloat
        if (Z) { LDA #Ast.XFloat literal4(); return; }
        CMP #Tokens.TChar
        if (Z)
        {
            LDA #Ast.XChar
            node();
            LDY #1
            LDA [cur], Y
            LDY #Ast.A
            STA [Ast.Node], Y
            skip();
            return;
        }
        CMP #Tokens.TString
        if (Z)
        {
            LDA #Ast.XString
            node();
            push();
            // the string copied into the trees' area (hc3 has no tokens): its length, its characters
            LDY #1
            LDA [cur], Y
            CLC
            ADC #1
            LDY #0
            Ast.Bytes();            // IDX
            if (NC) { LDA #(errNodes % 256) LDY #(errNodes / 256) fail(); }
            LDY #1
            LDA [cur], Y
            TAX                     // its length
            INX                     // and the length byte
            LDY #1
            loop
            {
                LDA [cur], Y
                DEY
                STA [ZP.IDX], Y
                INY
                INY
                DEX
                if (Z) { break; }
            }
            LDA ZP.IDXL
            STA ZP.ACCL
            LDA ZP.IDXH
            STA ZP.ACCH
            LDY #Ast.A
            setTop();
            skip();
            pop();
            return;
        }
        CMP #Tokens.TName
        if (Z)
        {
            LDA #Ast.XName
            node();
            push();
            expectName();
            LDY #Ast.A
            setTop();
            pop();
            return;
        }
        CMP #(Tokens.TKeyword + Tokens.KTrue)
        if (Z) { LDA #1 boolean(); return; }
        CMP #(Tokens.TKeyword + Tokens.KFalse)
        if (Z) { LDA #0 boolean(); return; }
        CMP #(Tokens.TSymbol + Tokens.SLParen)
        if (Z)
        {
            skip();
            Expression();
            // parenthesised
            LDY #Ast.E
            LDA ZP.ACCL
            STA ZP.IDXL
            LDA ZP.ACCH
            STA ZP.IDXH
            LDA [ZP.IDX], Y
            ORA #Ast.Parenthesised
            STA [ZP.IDX], Y
            push();
            closeParen();
            pop();
            return;
        }
        isSimpleType();
        if (C)
        {
            after();
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z)
            {
                kind();
                PHA
                LDA #Ast.XCast
                node();
                push();
                PLA
                setTopE();
                skip();
                skip();
                Expression();
                LDY #Ast.A
                setTop();
                closeParen();
                pop();
                return;
            }
        }
        LDA #(errExpression % 256)
        LDY #(errExpression / 256)
        fail();
    }

    // an integer or float literal (A its node kind): the 4 bytes into A and B
    literal4()
    {
        node();
        LDY #1
        loop
        {
            LDA [cur], Y
            PHY
            INY
            INY
            INY
            INY
            STA [Ast.Node], Y       // A = 5..8
            PLY
            INY
            CPY #5
            if (Z) { break; }
        }
        skip();
    }

    // true (A 1) or false (A 0)
    boolean()
    {
        PHA
        LDA #Ast.XBool
        node();
        PLA
        LDY #Ast.A
        STA [Ast.Node], Y
        skip();
    }
}

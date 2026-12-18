unit Flow
{
    // Conditions, branches and the statements that branch: if, while, repeat, forever, for and
    // break. A function is one page, so every branch reaches (a function too big for its page
    // is refused as a whole). A comparison is held (CmpKind 1: L* CmpOp V*, CmpNeg for its
    // opposite) until the branch is known, so it can be one instruction: BGTLF or BLELR on two
    // local words, BGTWF or BLEWR on two words, BEQWF or BNEWF for = and <> on two words forward,
    // BZF or BNZF against 0. Loops test at the bottom.

    enum Cmp
    {
        Eq = 0,
        Lt = 1,
        Le = 2,
    }

    // A loop's state in LoopBuf (32 bytes at (LoopDepth - 1) x 32)
    enum Slot
    {
        Top      = 0,     // where the body starts
        Breaks   = 1,     // BreakCount when the loop started
        CondL    = 2,     // while: where its condition is in the source, and its line
        CondH    = 3,
        CondLine = 4,
        EndFix   = 5,     // a forward branch to the end (HasEnd 1), or while's to its test
        HasEnd   = 6,
        Var      = 7,     // for: the variable, the bound, the step (5-byte descriptions)
        Bound    = 12,
        Step     = 17,
        Counter  = 22,    // repeat: its hidden counter, and the count (or the hidden limit)
        Count    = 23,
        Flags    = 24,    // for: bit 0 the start is a constant (StartL/H), bit 1 the bound (BoundL/H)
        StartL   = 25,
        StartH   = 26,
        BoundL   = 27,
        BoundH   = 28,
    }

    // A comparison's operator and whether it is the opposite, as Cmp + 4 x neg, by token
    const byte[] relations = { '=', 0, Token.NotEq, 4, '<', 1, Token.LessEq, 2, '>', 6, Token.MoreEq, 5, 0 };

    // ---- Conditions ----------------------------------------------------------------------------

    // c: a { or a }   a: n { and n }   n: not n | ( c ) | r   r: e [op e]
    Condition()
    {
        andCond();
        loop
        {
            LDA TokKw
            CMP # Kw.Or
            if (NZ) { break; }
            ToBool();
            Lexer.Next();
            andCond();
            ToBool();
            LDA # OpCode.ORB
            EmitByte();
        }
    }

    andCond()
    {
        notCond();
        loop
        {
            LDA TokKw
            CMP # Kw.And
            if (NZ) { break; }
            ToBool();
            Lexer.Next();
            notCond();
            ToBool();
            LDA # OpCode.ANDB
            EmitByte();
        }
    }

    notCond()
    {
        LDA TokKw
        CMP # Kw.Not
        if (Z)
        {
            Lexer.Next();
            notCond();
            LDA CmpKind
            if (NZ)
            {
                LDA CmpNeg
                EOR #1
                STA CmpNeg
                return;
            }
            LDA # OpCode.PUSHB1       // a 0 or 1 on the stack
            EmitByte();
            LDA # OpCode.XORB
            EmitByte();
            return;
        }
        LDA TokType                   // ( c ), or ( e ) that starts an expression
        CMP #'('
        if (Z)
        {
            LDA #1
            IsCondition();
            if (C)
            {
                Lexer.Next();
                Condition();
                LDA #')'
                Lexer.Expect();
                return;
            }
        }
        relation();
    }

    // e op e, or e alone (e <> 0)
    relation()
    {
        LDA Ctx
        PHA
        LDA #2
        STA Ctx
        Expression();
        LDX #0
        loop
        {
            LDA relations, X
            if (Z) { break; }
            CMP TokType
            if (Z) { break; }
            INX
            INX
        }
        LDA relations, X
        if (Z)                        // no operator: e <> 0
        {
            Swap();
            LDA # Desc.Const
            STA VKind
            STZ ConstL
            STZ ConstH
            LDA # Kw.Word
            STA VType
            STZ CmpOp
            LDA #1
            STA CmpNeg
        }
        else
        {
            LDA CodeLenL              // where the right starts: a byte left may need widening there
            STA MarkL
            STZ Push2On               // (code may go in here)
            LDA relations + 1, X
            PHA
            LDX #0
            loop
            {
                LDA VKind, X
                PHA
                INX
                CPX #5
                if (Z) { break; }
            }
            Lexer.Next();
            Expression();
            LDX #4
            loop
            {
                PLA
                STA LKind, X
                DEX
                if (MI) { break; }
            }
            PLA
            PHA
            AND #3
            STA CmpOp
            PLA
            LSR A
            LSR A
            STA CmpNeg
            widenLeft();
            LDA LKind                 // the left still to push, the right on the stack: swap
            if (NZ)
            {
                LDA VKind
                if (Z)
                {
                    Swap();
                    LDA CmpOp         // a < b is not (b <= a); a <= b is not (b < a)
                    if (NZ)
                    {
                        EOR #3
                        STA CmpOp
                        LDA CmpNeg
                        EOR #1
                        STA CmpNeg
                    }
                }
            }
        }
        LDA #1
        STA CmpKind
        PLA
        STA Ctx
    }


    // The depth of brackets, the depth the scan ends below, and whether it found a condition
    const byte[] scan = { 0, 0, 0 };

    // C set when the tokens from here hold a comparison, and, or or not: up to the end of the
    // line, or to the ')' that closes the A brackets the scan starts in (A 1 at a '('). The
    // tokens are read again after, from this one.
    IsCondition()
    {
        INC A
        STA scan + 1
        LDA #1
        STA scan
        STZ scan + 2
        LDA TokStartL
        PHA
        LDA TokStartH
        PHA
        loop
        {
            LDA TokType
            if (Z) { break; }
            CMP # Token.EOL
            if (Z) { break; }
            CMP #'('
            if (Z)
            {
                INC scan
            }
            else
            {
                CMP #')'
                if (Z)
                {
                    DEC scan
                    LDA scan
                    CMP scan + 1
                    if (NC) { break; }
                }
                else
                {
                    LDX #0
                    loop
                    {
                        LDA relations, X
                        if (Z) { break; }
                        CMP TokType
                        if (Z) { break; }
                        INX
                        INX
                    }
                    LDA relations, X
                    if (NZ) { INC scan + 2 break; }
                    LDA TokKw
                    CMP # Kw.And
                    if (C)
                    {
                        CMP #(Kw.Not + 1)
                        if (NC) { INC scan + 2 break; }
                    }
                }
            }
            Lexer.Next();
        }
        PLA
        STA PosH
        PLA
        STA PosL
        STZ TokType
        Lexer.Next();
        LDA scan + 2
        CMP #1
    }

    // x := c: a condition as 0 or 1, else the expression
    Value()
    {
        mayCompare();
        if (C)
        {
            LDA #0
            IsCondition();
            if (C)
            {
                Condition();
                ToBool();
                STZ VKind
                LDA # Kw.Byte
                STA VType
                return;
            }
        }
        Expression();
    }

    // C when the line from here may hold a condition (the tokens decide): not, or <, = or >,
    // "or", "nd" or "no" in the text after this token
    mayCompare()
    {
        LDA TokKw
        CMP # Kw.Not
        if (Z) { return; }
        LDY #0
        loop
        {
            LDA [Pos], Y
            if (Z) { CLC return; }
            CMP #0x0A
            if (Z) { CLC return; }
            INY
            CMP #'<'
            if (C)
            {
                CMP #('>' + 1)
                if (NC) { SEC return; }
            }
            CMP #'o'
            if (Z)
            {
                LDA [Pos], Y
                CMP #'r'
                if (Z) { return; }
                continue;
            }
            CMP #'n'
            if (Z)
            {
                LDA [Pos], Y
                CMP #'d'
                if (Z) { return; }
                CMP #'o'
                if (Z) { return; }
            }
        }
    }

    // A byte on the stack (L*) under a word (V*): the byte is widened where the right starts
    widenLeft()
    {
        LDA LKind
        ORA VKind
        if (NZ) { return; }           // not both on the stack
        LDX # Expr.Other
        WidthX();
        CMP #1
        if (NZ) { return; }
        LDX #0
        WidthX();
        CMP #2
        if (NZ) { return; }
        LDA LType
        LDX # Kw.Word
        LDY # OpCode.PUSHB0
        CMP # Kw.Char
        if (Z)
        {
            LDX # Kw.Int
            LDY # OpCode.CHARW
        }
        STX LType
        TYA
        LDX CodeLenH
        if (NZ) { EmitByte(); return; }   // too big: only counted
        PHA
        LDY CodeLenL                  // the right's code moves up a byte
        loop
        {
            CPY MarkL
            if (Z) { break; }
            DEY
            LDA [CodeBuf], Y
            INY
            STA [CodeBuf], Y
            DEY
        }
        PLA
        STA [CodeBuf], Y
        INC CodeLenL
        if (Z) { INC CodeLenH }
        LDY FixCount                  // and the places of its strings
        loop
        {
            DEY
            if (MI) { break; }
            LDA [FixBuf], Y
            CMP MarkL
            if (C)
            {
                INC A
                STA [FixBuf], Y
            }
        }
    }

    // A comparison still to make becomes a 0 or 1 byte on the stack
    ToBool()
    {
        LDA CmpKind
        if (Z) { return; }
        compareValue();
        LDA CmpNeg
        if (NZ)
        {
            LDA # OpCode.PUSHB1
            EmitByte();
            LDA # OpCode.XORB
            EmitByte();
        }
        STZ CmpKind
    }

    // A = how to compare L* and V*: 1 bytes, 2 unsigned words, 3 signed words
    mode()
    {
        LDX #0
        SignedX();
        if (C) { LDA #3 return; }
        LDX # Expr.Other
        SignedX();
        if (C) { LDA #3 return; }
        LDX #0
        WidthX();
        CMP #2
        if (Z) { return; }
        LDX # Expr.Other
        WidthX();
    }

    // Pushes L* then V*, A bytes each
    loadBoth()
    {
        PHA
        LDX VKind                     // the right not pushed yet: the left is pushed, or widened, now
        if (NZ)
        {
            Swap();
            PLA
            PHA
            Push();
            Swap();
        }
        PLA
        Push();
    }

    // L* CmpOp V* as a 0 or 1 byte (before CmpNeg)
    compareValue()
    {
        mode();
        PHA
        CMP #3
        if (Z) { LDA #2 }
        loadBoth();
        PLA
        TAX                           // 1, 2, 3
        LDA CmpOp
        if (Z)
        {
            LDA # OpCode.EQB
            CPX #1
            if (NZ) { LDA # OpCode.EQW }
        }
        else
        {
            CMP # Cmp.Lt
            if (Z)
            {
                LDA # OpCode.LTB
                CPX #2
                if (Z) { LDA # OpCode.LTW }
                CPX #3
                if (Z) { LDA # OpCode.LTI }
            }
            else
            {
                LDA # OpCode.LEB
                CPX #2
                if (Z) { LDA # OpCode.LEW }
                CPX #3
                if (Z) { LDA # OpCode.LEI }
            }
        }
        EmitByte();
    }

    // The branch taken when the condition is When (1 true): forward (Dir 0) with A = the place of
    // its offset, to fill in with Patch; or back (Dir 1) to Target.
    CondJump()
    {
        LDA CmpKind
        if (Z)                        // a 0 or 1 on the stack
        {
            LDA When
            branchZ();
            return;
        }
        LDA When
        EOR CmpNeg
        STA Tmp3                      // taken when L CmpOp V is this
        LDA CmpOp
        if (Z)
        {
            LDA VKind
            CMP # Desc.Const
            if (Z)
            {
                LDA ConstL
                ORA ConstH
                if (Z)                // x = 0: x itself (a word's two bytes ORed)
                {
                    Swap();
                    LDX #0
                    WidthX();
                    PHA
                    Push();
                    PLA
                    CMP #2
                    if (Z)
                    {
                        LDA # OpCode.ORB
                        EmitByte();
                    }
                    LDA Tmp3
                    EOR #1
                    branchZ();
                    return;
                }
            }
            LDA Dir
            if (Z)                    // forward on two words: BEQWF or BNEWF
            {
                mode();
                CMP #2
                if (C)
                {
                    LDA #2
                    loadBoth();
                    LDA # OpCode.BNEWF
                    LDX Tmp3
                    if (NZ) { LDA # OpCode.BEQWF }
                    EmitByte();
                    offset();
                    return;
                }
            }
        }
        else
        {
            mode();
            CMP #2
            if (Z)
            {
                fused();
                if (C) { return; }
            }
        }
        compareValue();
        LDA Tmp3
        branchZ();
    }

    // Unsigned words: x > y forward (BGTLF, BGTWF), x <= y back (BLELR, BLEWR). C clear if the
    // comparison has no such form here.
    fused()
    {
        // the form: a <= b is Le (a, b), its opposite Gt (a, b); a < b is Gt (b, a), its opposite Le (b, a)
        LDA CmpOp
        CMP # Cmp.Le
        if (Z)
        {
            LDA Tmp3                  // 1: Le, 0: Gt
            LDX #0                    // in order
        }
        else
        {
            LDA Tmp3
            EOR #1
            LDX #1                    // the other way round
        }
        EOR Dir                       // forward wants Gt (0), back wants Le (1): 1 here means it does not fit
        if (NZ) { CLC return; }
        CPX #1
        if (Z)
        {
            LDA LKind
            if (Z) { CLC return; }    // the left is already pushed
            Swap();
        }
        LDA LKind
        CMP # Desc.Local
        if (Z)
        {
            LDA VKind
            CMP # Desc.Local
            if (Z)
            {
                LDA LType
                CMP # Kw.Word
                if (C)
                {
                    LDA VType
                    CMP # Kw.Word
                    if (C)            // two local words
                    {
                        LDA Dir
                        if (NZ)
                        {
                            takeStep();
                            if (C)            // NEXTLW or STEPLL: the step and this test in one
                            {
                                LDA VOff
                                EmitByte();
                                offset();
                                SEC
                                return;
                            }
                        }
                        LDA # OpCode.BGTLF
                        LDX Dir
                        if (NZ) { LDA # OpCode.BLELR }
                        LDX LOff
                        Emit2();
                        LDA VOff
                        EmitByte();
                        offset();
                        SEC
                        return;
                    }
                }
            }
        }
        LDA #2
        loadBoth();
        LDA # OpCode.BGTWF
        LDX Dir
        if (NZ) { LDA # OpCode.BLEWR }
        EmitByte();
        offset();
        SEC
    }

    // A for's step was just emitted, A bytes: StepLen and StepEnd for takeStep
    stepped()
    {
        STA StepLen
        LDA CodeLenL
        STA StepEnd
    }

    // C set if the code ends with the step of LOff (StepLen): it becomes NEXTLW (INCLW) or STEPLL
    // (ADDLL), with its operands, for the test to add its bound and offset to
    takeStep()
    {
        LDA StepLen
        if (Z) { CLC return; }
        LDA StepEnd
        CMP CodeLenL
        if (NZ) { CLC return; }
        SEC
        SBC StepLen
        TAY
        INY
        LDA [CodeBuf], Y              // its local
        CMP LOff
        if (NZ) { CLC return; }
        DEY
        LDA # OpCode.NEXTLW
        LDX StepLen
        CPX #3
        if (Z) { LDA # OpCode.STEPLL }
        STA [CodeBuf], Y
        STZ StepLen
        SEC
    }

    // BNZF (A 1) or BZF (A 0), or BNZR, BZR back
    branchZ()
    {
        CMP #0
        if (Z) { LDA # OpCode.BZF } else { LDA # OpCode.BNZF }
        LDX Dir
        if (NZ) { INC A INC A }       // BZR, BNZR
        EmitByte();
        offset();
    }

    // The branch's offset: back to Target, or a 0 to fill in (A = its place)
    offset()
    {
        LDA Dir
        if (NZ)
        {
            SEC                       // from the byte after it, back
            LDA CodeLenL
            SBC Target
            INC A
            EmitByte();
            return;
        }
        LDA CodeLenL
        PHA
        LDA #0
        EmitByte();
        PLA
    }

    // BRAF to fill in: A = the place of its offset
    Forward()
    {
        LDA # OpCode.BRAF
        EmitByte();
        STZ Dir
        offset();
    }

    // The forward branch whose offset is at A goes here
    Patch()
    {
        STZ StoreOn                   // a branch comes here: no STLW or PUSH2LW across it
        STZ Push2On
        LDX CodeLenH
        if (NZ) { return; }           // too big: refused at the end
        TAY
        STA Tmp3
        CLC
        LDA CodeLenL
        SBC Tmp3
        STA [CodeBuf], Y
    }

    // ---- Statements ----------------------------------------------------------------------------

    // if c [then] ... [else if c [then] ...] [else ...] end: an else if is an if nested in the
    // else, with the one end
    If()
    {
        Lexer.Next();
        ifTail();
        Lexer.Next();
        STZ EndedRet
    }

    // From the condition to the end (not passed)
    ifTail()
    {
        Condition();
        LDA TokKw
        CMP # Kw.Then
        if (Z) { Lexer.Next(); }
        Lexer.ExpectEOL();
        STZ When
        STZ Dir
        CondJump();
        PHA
        Compile.Block();
        CMP # Kw.Else
        if (Z)
        {
            Lexer.Next();
            Forward();
            TAY
            PLA
            PHY
            Patch();
            LDA TokKw
            CMP # Kw.If
            if (Z)
            {
                Lexer.Next();
                ifTail();
            }
            else
            {
                Lexer.ExpectEOL();
                Compile.Block();
                CMP # Kw.End
                if (NZ) { ErrorSyntax(); }
            }
        }
        PLA
        Patch();
    }

    // while c ... end: a branch to the test at the bottom, which is compiled after the body
    While()
    {
        enter();
        LDY # Slot.CondL
        LDA PosL
        slotStore();
        INY
        LDA PosH
        STA [LoopBuf], Y
        INY
        LDA LineNo
        STA [LoopBuf], Y
        loop                          // the condition: later
        {
            Lexer.Next();
            LDA TokType
            CMP # Token.EOL
            if (Z) { break; }
            CMP # Token.EOF
            if (Z) { break; }
        }
        Forward();
        LDY # Slot.EndFix
        slotStore();
        setTop();
        blockToEnd();
        LDY # Slot.EndFix
        slotLoad();
        Patch();
        LDA PosL                      // the condition now, from its own line
        PHA
        LDA PosH
        PHA
        LDA LineNo
        PHA
        LDA TokType
        PHA
        LDY # Slot.CondL
        slotLoad();
        STA PosL
        INY
        LDA [LoopBuf], Y
        STA PosH
        INY
        LDA [LoopBuf], Y
        STA LineNo
        STZ TokType
        Lexer.Next();
        Condition();
        Lexer.ExpectEOL();
        LDA #1
        STA When
        backToTop();
        CondJump();
        PLA
        STA TokType
        PLA
        STA LineNo
        PLA
        STA PosH
        PLA
        STA PosL
        leave();
    }

    // repeat n ... end: a hidden counter from 1 (a byte for a constant count under 256)
    Repeat()
    {
        Lexer.Next();
        LDA #2
        STA Ctx
        Expression();
        Lexer.ExpectEOL();
        enter();
        LDA IsTask
        if (NZ)
        {
            taskRepeat();
            return;
        }
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            LDA ConstH
            if (Z)
            {
                LDA ConstL
                if (NZ)
                {
                    LDY # Slot.Count
                    slotStore();
                    LDA #1
                    AllocLocal();
                    LDY # Slot.Counter
                    slotStore();
                    TAX
                    LDA # OpCode.PUSHB1
                    EmitByte();
                    LDA # OpCode.POPLB
                    Emit2();
                    setTop();
                    blockToEnd();
                    LDY # Slot.Counter
                    slotLoad();
                    TAX
                    LDA # OpCode.INCLB
                    Emit2();
                    LDA # OpCode.PUSHLB
                    Emit2();
                    LDY # Slot.Count
                    slotLoad();
                    EmitByteConst();
                    LDA # OpCode.LEB
                    EmitByte();
                    backToTop();
                    LDA #1
                    branchZ();
                    leave();
                    return;
                }
            }
        }
        LDA #2                        // the limit and the counter: words
        Push();
        LDA #2
        AllocLocal();
        LDY # Slot.Count
        slotStore();
        TAX
        LDA # OpCode.POPLW
        Emit2();
        LDA #2
        AllocLocal();
        LDY # Slot.Counter
        slotStore();
        TAX
        LDA # OpCode.PUSHW1
        EmitByte();
        LDA # OpCode.POPLW
        Emit2();
        LDA # OpCode.BGTLF            // none: to the end
        Emit2();
        LDY # Slot.Count
        slotLoad();
        EmitByte();
        STZ Dir
        offset();
        endFix();
        setTop();
        blockToEnd();
        LDY # Slot.Counter
        slotLoad();
        TAX
        LDA # OpCode.NEXTLW           // INCLW and BLELR in one
        Emit2();
        LDY # Slot.Count
        slotLoad();
        EmitByte();
        backToTop();
        offset();
        leave();
    }

    // repeat n in a task: as "for c in 1 .. n", c (and n, unless it is a constant) in the task's
    // bytes of the globals page, since a task keeps nothing on the stack
    taskRepeat()
    {
        LDY # Slot.Flags
        LDA #0
        slotStore();
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            LDA #2
            LDY # Slot.BoundL
            constAt();
        }
        else
        {
            hidden();
        }
        LDA # Slot.Bound
        putV();
        LDA #2
        AllocLocal();
        STA VOff
        TAX
        LDA # OpCode.PUSHW1
        EmitByte();
        LDA # OpCode.POPGW
        Emit2();
        LDA # Desc.Global
        STA VKind
        LDA # Kw.Word
        STA VType
        LDA # Slot.Var
        putV();
        LDA #1
        STA ConstL
        STZ ConstH
        LDY # Slot.StartL
        constAt();
        LDA # Desc.Const
        STA VKind
        LDA # Slot.Step
        putV();
        forTail();
    }

    // forever ... end
    Forever()
    {
        Lexer.Next();
        Lexer.ExpectEOL();
        enter();
        setTop();
        blockToEnd();
        LDA # OpCode.BRAR
        EmitByte();
        backToTop();
        offset();
        leave();
    }

    // for v in a .. b [by s] ... end: v from a to b (inclusive), s (1 if none) at a time,
    // skipped when a > b. A bound or step that is not a constant or a local word is kept in a
    // hidden local; so is a constant bound for a local word, which makes the test BLELR.
    For()
    {
        Lexer.Next();
        Lexer.NameToken();
        Names.Lookup();
        if (NC) { Compile.Unknown(); }
        LDA Kind
        CMP # Found.Function
        if (Z) { ErrorSyntax(); }
        Variable();
        enter();
        LDA # Slot.Var
        putV();
        LDY # Slot.Flags
        LDA #0
        slotStore();
        Lexer.Next();
        LDA TokKw
        CMP # Kw.In
        if (NZ) { ErrorSyntax(); }
        Lexer.Next();
        LDX #0                        // v := a
        WidthX();
        STA Ctx
        Expression();
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            LDA #1
            LDY # Slot.StartL
            constAt();
        }
        LDA Ctx
        Push();
        LDA # Slot.Var
        getL();
        LDA # OpCode.POPLB
        storeL();
        LDA # Token.DotDot
        Lexer.Expect();
        LDA #2
        STA Ctx
        Expression();
        LDA VKind
        CMP # Desc.Const
        if (Z)
        {
            LDA #2
            LDY # Slot.BoundL
            constAt();
            LDA # Slot.Var            // a local word counts up to a hidden local: BLELR
            getL();
            LDA LKind
            CMP # Desc.Local
            if (Z)
            {
                LDX # Expr.Other
                SignedX();
                if (NC)
                {
                    LDA LType
                    CMP # Kw.Word
                    if (C) { hidden(); }
                }
            }
        }
        else
        {
            wordOrHidden();
        }
        LDA # Slot.Bound
        putV();
        LDA TokKw                     // the step
        CMP # Kw.By
        if (Z)
        {
            Lexer.Next();
            Expression();
            LDA VKind
            CMP # Desc.Const
            if (NZ) { wordOrHidden(); }
        }
        else
        {
            LDA # Desc.Const
            STA VKind
            LDA #1
            STA ConstL
            STZ ConstH
        }
        LDA # Slot.Step
        putV();
        Lexer.ExpectEOL();
        forTail();
    }

    // for's test that it runs at all, its body, its step and its test (the slot filled in)
    forTail()
    {
        // none at all: a > b (unless both are constants, a <= b)
        LDY # Slot.Flags
        slotLoad();
        CMP #3
        if (Z)
        {
            LDA # Slot.Var
            getL();
            LDX # Expr.Other
            SignedX();
            LDA #0
            ROR A
            STA Tmp2                  // 0x80: signed, the sign bits flipped
            LDY # Slot.StartL
            slotLoad();
            STA ConstL
            INY
            LDA [LoopBuf], Y
            EOR Tmp2
            STA ConstH
            LDY # Slot.BoundL
            slotLoad();
            STA CntL
            INY
            LDA [LoopBuf], Y
            EOR Tmp2
            STA CntH
            LDA CntL
            CMP ConstL
            LDA CntH
            SBC ConstH                // C: bound >= start
            if (C)
            {
                setTop();
                body();
                return;
            }
        }
        compareVarBound();
        STZ When
        STZ Dir
        CondJump();
        endFix();
        setTop();
        body();
    }

    // for's body, its step and its test
    body()
    {
        blockToEnd();
        LDA # Slot.Var
        getL();
        LDA # Slot.Step
        getV();
        LDA LKind
        CMP # Desc.Local
        if (Z)
        {
            LDX # Expr.Other
            WidthX();
            CMP #2
            if (Z)                    // a local word
            {
                IsOne();
                if (C)
                {
                    LDA # OpCode.INCLW
                    LDX LOff
                    Emit2();
                    LDA #2
                    stepped();
                    test();
                    STZ StepLen
                    return;
                }
                LDA VKind
                CMP # Desc.Local
                if (Z)
                {
                    LDA # OpCode.ADDLL
                    LDX LOff
                    Emit2();
                    LDA VOff
                    EmitByte();
                    LDA #3
                    stepped();
                    test();
                    STZ StepLen
                    return;
                }
                LDA #2
                Push();
                LDA # OpCode.ADDLW
                LDX LOff
                Emit2();
                test();
                return;
            }
            IsOne();
            if (C)
            {
                LDA # OpCode.INCLB
                LDX LOff
                Emit2();
                test();
                return;
            }
        }
        LDX # Expr.Other              // v := v + s
        WidthX();
        PHA
        Swap();
        PLA
        PHA
        Push();
        Swap();
        PLA
        PHA
        Push();
        PLA
        CMP #1
        if (Z) { LDA # OpCode.ADDB } else { LDA # OpCode.ADDW }
        EmitByte();
        LDA # Slot.Var
        getL();
        LDA # OpCode.POPLB
        storeL();
        test();
    }

    // v <= b: back to the top
    test()
    {
        compareVarBound();
        LDA #1
        STA When
        backToTop();
        CondJump();
        leave();
    }

    compareVarBound()
    {
        LDA # Slot.Var
        getL();
        LDA # Slot.Bound
        getV();
        LDA # Cmp.Le
        STA CmpOp
        STZ CmpNeg
        LDA #1
        STA CmpKind
    }

    // V* as it is if it is a constant or a local word, else into a hidden local word
    wordOrHidden()
    {
        LDA VKind
        CMP # Desc.Local
        if (Z)
        {
            LDA VType
            CMP # Kw.Word
            if (C) { return; }
        }
        hidden();
    }

    hidden()
    {
        LDA #2
        Push();
        LDA #2
        AllocLocal();
        STA VOff
        TAX
        LDA HidKind
        STA VKind
        LDA # OpCode.POPLW
        LDY HidKind
        CPY # Desc.Global
        if (Z) { LDA # OpCode.POPGW }
        Emit2();
    }

    // The constant V* at slot field Y, and flag A set
    constAt()
    {
        PHA
        LDA ConstL
        slotStore();
        INY
        LDA ConstH
        STA [LoopBuf], Y
        LDY # Slot.Flags
        slotY();
        PLA
        ORA [LoopBuf], Y
        STA [LoopBuf], Y
    }

    // POPLB (A) or the like into the variable L*: POPLW for a word, POPGB, POPGW for a global
    storeL()
    {
        PHA
        LDX # Expr.Other
        WidthX();
        TAX
        PLA
        CPX #2
        if (Z) { INC A INC A }        // POPLW
        LDX LKind
        CPX # Desc.Global
        if (Z) { CLC ADC #(OpCode.POPGB - OpCode.POPLB) }
        LDX LOff
        Emit2();
    }

    // break: to the end of the loop it is in
    Break()
    {
        LDA LoopDepth
        if (Z) { ErrorSyntax(); }
        LDA BreakCount
        CMP #32
        if (C) { Names.tooMany(); }
        Forward();
        PHA
        LDA BreakCount
        CLC
        ADC #64
        TAY
        PLA
        STA [FixBuf], Y
        INC BreakCount
        Lexer.Next();
    }

    // ---- Loops ---------------------------------------------------------------------------------

    // A new loop's slot (at most 8 at once)
    enter()
    {
        LDA LoopDepth
        CMP #8
        if (C) { Names.tooMany(); }
        INC LoopDepth
        LDY # Slot.Breaks
        LDA BreakCount
        slotStore();
        LDY # Slot.HasEnd
        LDA #0
        slotStore();
    }

    // The loop's breaks and its forward branch to the end come here; Next past its "end"
    leave()
    {
        LDY # Slot.Breaks
        slotLoad();
        STA Tmp2
        loop
        {
            LDA BreakCount
            CMP Tmp2
            if (Z) { break; }
            DEC BreakCount
            CLC
            ADC #63
            TAY
            LDA [FixBuf], Y
            Patch();
        }
        LDY # Slot.HasEnd
        slotLoad();
        if (NZ)
        {
            LDY # Slot.EndFix
            slotLoad();
            Patch();
        }
        DEC LoopDepth
        Lexer.Next();
        STZ EndedRet
    }

    // The forward branch at A goes to the loop's end
    endFix()
    {
        LDY # Slot.EndFix
        slotStore();
        LDY # Slot.HasEnd
        LDA #1
        slotStore();
    }

    setTop()
    {
        STZ StoreOn                   // a branch comes here: no STLW or PUSH2LW across it
        STZ Push2On
        LDY # Slot.Top
        LDA CodeLenL
        slotStore();
    }

    // A branch back to the loop's top
    backToTop()
    {
        LDY # Slot.Top
        slotLoad();
        STA Target
        LDA #1
        STA Dir
    }

    blockToEnd()
    {
        Compile.Block();
        CMP # Kw.End
        if (NZ) { ErrorSyntax(); }
    }

    // A = the slot's field Y; Y is its place in LoopBuf. Preserves X.
    slotLoad()
    {
        slotY();
        LDA [LoopBuf], Y
    }

    // The slot's field Y = A. Preserves A, X.
    slotStore()
    {
        PHA
        slotY();
        PLA
        STA [LoopBuf], Y
    }

    // Y += (LoopDepth - 1) x 32. Preserves X.
    slotY()
    {
        STY Tmp3
        LDA LoopDepth
        DEC A
        ASL A
        ASL A
        ASL A
        ASL A
        ASL A
        CLC
        ADC Tmp3
        TAY
    }

    // V* into the slot at field A
    putV()
    {
        TAY
        slotY();
        LDX #0
        loop
        {
            LDA VKind, X
            STA [LoopBuf], Y
            INY
            INX
            CPX #5
            if (Z) { break; }
        }
    }

    // V* from the slot at field A
    getV()
    {
        LDX #0
        getAt();
    }

    // L* from the slot at field A
    getL()
    {
        LDX # Expr.Other
        getAt();
    }

    getAt()
    {
        TAY
        slotY();
        LDA #5
        STA Tmp2
        loop
        {
            LDA [LoopBuf], Y
            STA VKind, X
            INY
            INX
            DEC Tmp2
            if (Z) { break; }
        }
    }

    // A = a new local's offset, A bytes (a hidden one)
    AllocLocal()
    {
        STA Tmp3
        LDA IsTask
        if (NZ)                       // a task's: in the globals page
        {
            LDA # Desc.Global
            STA HidKind
            LDA TaskNext
            PHA
            CLC
            ADC Tmp3
            STA TaskNext
            if (C) { Names.tooMany(); }
            PLA
            return;
        }
        LDA # Desc.Local
        STA HidKind
        LDA NextLocal
        PHA
        SEC
        SBC Tmp3
        STA NextLocal
        CMP #(256 - 120)
        if (NC) { Names.tooMany(); }
        PLA
    }
}

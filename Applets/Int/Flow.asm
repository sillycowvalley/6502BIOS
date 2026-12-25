unit Flow
{
    // The statements that move the run: GOTO, GOSUB, RETURN, POP, IF, FOR, NEXT, RUN, CON; and
    // INPUT, which Ctrl+C can stop.
    // A place is a record and an index in it, kept in Basic.PlaceL, PlaceH and PlaceY: FOR's (1
    // to 16) and GOSUB's (17 to 32) are always at the ':' or EOL after the statement.

    // RUN: no variables, nothing for CON, the first line. RUN line: from that line.
    Run()
    {
        Vars.Clear();
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (C) { Goto(); return; }
        First();
    }

    First()
    {
        Store.First();
        LDY #2
        Trace();
    }

    // GOTO: to the line whose number is at Y: *** BAD BRANCH ERR if there is none. From the prompt it
    // runs the program from there, keeping the variables.
    // The first time, a number that stands alone is replaced in the line by the line's address, moved up by
    // Basic.shift pages. Its bit 15 is set then, and no line number's is. (A line more than 32K below HIMEM is
    // found by its number every time.) Store.Unlink puts the numbers back.
    // Output: Y at the high byte of its number, which is never 0: the run loop goes on after it
    Goto() fast
    {
        LDA [Basic.lp], Y
        CMP # Basic.Token.Num
        if (NZ)
        {
            STZ Basic.from
            find();
            return;
        }
        INY
        GotoNumber();
    }

    // Goto, from past the number's token
    GotoNumber() fast
    {
        INY
        LDA [Basic.lp], Y
        if (MI)
        {
            SEC
            SBC Basic.shift
            TAX
            DEY
            LDA [Basic.lp], Y
            STA Basic.lpL
            STX Basic.lpH
            there();
            return;
        }
        STY Basic.from
        DEY
        DEY
        find();
    }

    // Input: Basic.from = where the number's high byte is, or 0 if it is not a number; Y at the expression
    find()
    {
        Eval.Expression();
        DEY
        CPY Basic.from
        if (NZ) { STZ Basic.from }          // there is more than the number
        LDA Basic.lpL
        STA Basic.dstL
        LDA Basic.lpH
        STA Basic.dstH
        LDX # Basic.lineNoL
        Store.SetLine();
        Store.Find();                       // (GOTO 32767 finds the last record: *** NO END ERR)
        if (NZ) { badBranch(); return; }
        LDY Basic.from
        if (NZ)
        {
            CLC
            LDA Basic.lpH
            ADC Basic.shift
            if (MI)
            {
                STA [Basic.dst], Y
                DEY
                LDA Basic.lpL
                STA [Basic.dst], Y
            }
        }
        there();
    }

    there() fast
    {
        LDY #2
        Trace();
    }

    badBranch()
    {
        LDX Basic.dstL                      // the line that has the GOTO
        STX Basic.lpL
        LDX Basic.dstH
        STX Basic.lpH
        LDX # Basic.Message.Branch
        Console.Bad();
    }

    // TRACE: "#<line> " for the line the run has come to (nothing for a typed line).
    Trace() fast
    {
        if (BBR7, Basic.tracing) { return; }
        LDA [Basic.lp]
        if (Z) { return; }
        LineTag();
    }

    // "#<line> "
    LineTag()
    {
        LDA #'#'
        Console.Char();
        Console.LineNumber();
        Console.Space();
    }

    // GOSUB: as GOTO, keeping the place after it for RETURN (16 deep).
    Gosub()
    {
        LDX Basic.gosubSp
        CPX # Basic.maxGosubs
        if (C)
        {
            LDX # Basic.Message.Gosubs
            Console.Error();
            return;
        }
        INX
        STX Basic.gosubSp
        savePlace();
        Goto();
    }

    // Input: X = which place
    savePlace()
    {
        SEC
        LDA Basic.lpL
        SBC Basic.nmL
        STA Basic.PlaceL, X
        LDA Basic.lpH
        SBC Basic.nmH
        STA Basic.PlaceH, X
        TYA
        STA Basic.PlaceY, X
    }

    // RETURN: back to after the last GOSUB. *** BAD RETURN ERR if there is none.
    Return()
    {
        Pop();
        LDA Basic.PlaceY, X
        if (Z) { badReturn(); return; }
        goBack();
        SkipStatement();
    }

    // Input: X = which place
    goBack() fast
    {
        CLC
        LDA Basic.PlaceL, X
        ADC Basic.nmL
        STA Basic.lpL
        LDA Basic.PlaceH, X
        ADC Basic.nmH
        STA Basic.lpH
        LDY Basic.PlaceY, X
        Trace();
    }

    badReturn()
    {
        LDX # Basic.Message.Return
        Console.Bad();
    }

    // POP: forgets the last GOSUB, so its RETURN will not come back to it. Output: X = its place
    Pop()
    {
        LDX Basic.gosubSp
        CPX # Basic.noGosubs
        if (Z) { badReturn(); return; }
        DEC Basic.gosubSp
    }

    // CON: carries on from where Ctrl+C stopped.
    Con()
    {
        LDX # Basic.cont
        LDA Basic.PlaceY, X
        if (Z) { return; }
        goBack();
    }

    // IF expression THEN ...: when it is 0, the statement after THEN is skipped (only that
    // statement: a ':' after it ends the IF).
    If() fast
    {
        INY                                 // THEN
        LDA Basic.opAL
        ORA Basic.opAH
        if (NZ)
        {
            Interp.Again();
            return;
        }
        SkipStatement();
    }

    // Skips the rest of the statement: to the next ':' or the end.
    SkipStatement() fast
    {
        loop
        {
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { break; }
            INY
            CMP # Basic.Token.Num
            if (Z)
            {
                INY
                INY
                if (Z) { break; }           // (never)
            }
        }
    }

    // FOR name = start TO limit [STEP step]: opens a loop (16 deep). The body always runs once.
    For()
    {
        LDA [Basic.lp], Y
        PHA
        LDX Basic.forSp
        loop                                // the loop open for it goes: it was left with a GOTO
        {
            if (Z) { break; }
            CMP Basic.ForVar, X
            if (Z) { shut(); break; }
            DEX
        }
        Interp.SetPlace();                  // name = start
        Eval.Next();                        // TO
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        LDA #1                              // STEP 1 unless one is given
        Eval.Byte();
        LDA [Basic.lp], Y
        CMP # Basic.Token.Step
        if (Z)
        {
            Eval.Next();
        }
        LDX Basic.forSp
        CPX # Basic.maxFors
        if (C)
        {
            LDX # Basic.Message.Fors
            Console.Error();
            return;
        }
        INX
        STX Basic.forSp
        PLA
        STA Basic.LimitH, X
        PLA
        STA Basic.LimitL, X
        PLA
        STA Basic.ForVar, X
        LDA Basic.opAL
        STA Basic.StepL, X
        LDA Basic.opAH
        STA Basic.StepH, X
        savePlace();
    }

    // Takes loop X out of the open ones: those after it move down. Preserves: Y
    shut()
    {
        loop
        {
            CPX Basic.forSp
            if (Z) { break; }
            PHX
            loop                            // the next one's byte of each table, into X's
            {
                LDA Basic.LimitL + 1, X
                STA Basic.LimitL, X
                TXA
                CMP #(Basic.PlaceL - Basic.LimitL + 1)
                if (C) { ADC #(Basic.cont - Basic.maxFors - 1) }    // C is set, and then clear
                ADC # Basic.maxFors
                TAX
                CMP #(Basic.PlaceY - Basic.LimitL + Basic.cont + 1)
                if (C) { break; }
            }
            PLX
            INX
        }
        DEC Basic.forSp
    }

    // NEXT name [, name]...: adds the step to the variable of the innermost loop for it (loops opened
    // inside that one are forgotten) and goes round again while it has not passed the limit.
    // *** BAD NEXT ERR if there is no loop for it.
    Next() fast
    {
        LDA [Basic.lp], Y
        STY Basic.tp
        LDX Basic.forSp
        loop
        {
            if (Z) { badNext(); return; }
            CMP Basic.ForVar, X
            if (Z) { break; }
            DEX
        }
        STX Basic.forSp
        LDY Basic.PlaceY, X
        if (Z) { badNext(); return; }
        ASL A
        TAY
        CLC
        LDA [Basic.values], Y
        ADC Basic.StepL, X
        STA Basic.opAL
        INY
        LDA [Basic.values], Y
        ADC Basic.StepH, X
        Eval.Checked();
        LDA Basic.opAH
        STA [Basic.values], Y
        DEY
        LDA Basic.opAL
        STA [Basic.values], Y
        LDA Basic.StepH, X                  // up: is value - limit - 1 below 0?
        ASL A                               // down: is value - limit not?
        LDA Basic.opAL
        SBC Basic.LimitL, X
        LDA Basic.opAH
        SBC Basic.LimitH, X
        if (V) { EOR #0x80 }
        EOR Basic.StepH, X
        if (MI) { goBack(); return; }
        DEC Basic.forSp                     // past it: the loop is done
        LDY Basic.tp
        INY
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (NZ) { return; }
        INY
        Next();
    }

    badNext()
    {
        LDX # Basic.Message.Next
        Console.Bad();
    }

    // ---- Ctrl+C --------------------------------------------------------------------------------

    // Ctrl+C, at a statement: a new line, and as StoppedAt. CON can go on with the statement, if it is
    // the program's. Input: Y = the statement
    Stopped()
    {
        LDA [Basic.lp]
        if (NZ)
        {
            DEY
            LDX # Basic.cont
            savePlace();
        }
        Console.NewLine();
        StoppedAt();
    }

    // "STOPPED AT <line>", if a program is running, then the prompt.
    StoppedAt()
    {
        ASL Basic.loading
        if (C)                              // LOAD: tokLen and lineNo are a record's start
        {
            LDX # Basic.tokLen
            STX Basic.lpL
            STZ Basic.lpH
        }
        LDA [Basic.lp]
        if (NZ)                             // (0: the typed line, or the program's end)
        {
            LDX # Basic.Message.Stopped
            Console.Word();
            Console.LineNumber();
            Console.NewLine();
        }
        Interp.Ready();
    }

    // The program changed, or CLR: no loops or GOSUBs are open, and CON has nowhere to go.
    Forget()
    {
        STZ Basic.forSp
        STZ Basic.PlaceY + Basic.cont
        LDA # Basic.noGosubs
        STA Basic.gosubSp
        LDA ZP.TICK0                        // RND starts anywhere
        ORA #1                              // (but not at 0)
        STA Basic.rndL
    }

    // A new typed line goes where the one before was: places in that are nowhere now, so NEXT K typed
    // after FOR K = 1 TO 2 is *** BAD NEXT ERR. (The program is below nm, and the typed line above.)
    ForgetTyped()
    {
        LDX # Basic.maxGosubs
        loop
        {
            CLC
            LDA Basic.PlaceH, X
            ADC Basic.nmH
            if (NC) { STZ Basic.PlaceY, X }
            DEX
            if (Z) { break; }
        }
    }

    // ---- INPUT -----------------------------------------------------------------------------------

    // INPUT ["prompt",] variable [, variable]...: a number takes the next reply on the line,
    // or a new line after '?'; replies are separated by commas. A reply that is not a number is
    // *** SYNTAX ERR and RETYPE LINE, and that line again. A
    // string takes a line of its own, with no '?'.
    Input()
    {
        STY Basic.inputY
        STZ Basic.replies
        loop
        {
            LDA [Basic.lp], Y
            CMP # Basic.Token.Quote
            if (Z)
            {
                Strings.Print();
                INY                         // ','
            }
            LDA [Basic.lp], Y
            INY
            CMP # Basic.Token.Str
            if (Z)
            {
                Strings.Input();
                STZ Basic.replies
            }
            else
            {
                DEY
                LDA Basic.replies
                if (Z) { STY Basic.replyY }
                Vars.Where();
                LDA Basic.replies
                if (Z)
                {
                    LDA #'?'
                    Console.Char();
                    ReadReply();
                }
                reply();
                if (NZ)                     // from the first variable on that line
                {
                    LDX # Basic.Message.Syntax
                    Tokens.IsDigit();       // (the digit that takes it past 32767)
                    if (NC) { INX }         // Range32
                    Console.Report();
                    LDX # Basic.Message.Retype
                    Console.Word();
                    LDY Basic.replyY
                    STZ Basic.replies
                    continue;
                }
                Interp.Set();
            }
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { break; }
            INY
        }
    }

    // The next number: [blanks][+ or -]digits[blanks], then ',' or the end of the line.
    // Output: Z set and Basic.opA; or Z clear: it is not that, and A = the character that is wrong
    reply()
    {
        Tokens.Peek();
        STA Basic.sign
        loop
        {
            CMP #'+'
            if (NZ)
            {
                CMP #'-'
                if (NZ) { break; }
                ROR Basic.sign              // (C is set)
            }
            INC Basic.scan
            break;
        }
        Tokens.Digit();
        if (C)
        {
            LDA #1                          // (no digit)
            return;
        }
        Tokens.Number();
        Eval.Signed();
        Tokens.Peek();                      // (a digit, past 32767)
        STA Basic.replies
        if (Z) { return; }
        INC Basic.scan
        CMP #','
    }

    // A line for INPUT: Ctrl+C stops the run, and CON comes back to the INPUT.
    // Output: X = its length
    ReadReply()
    {
        Console.ReadLine();
        if (NZ) { return; }
        LDY Basic.inputY
        DEY
        Stopped();
    }
}

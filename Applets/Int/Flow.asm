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
        STZ Basic.PlaceH + Basic.cont
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (C)
        {
            Eval.Expression();
            Goto();
            return;
        }
        First();
    }

    First()
    {
        Store.First();
        LDY #2
        Trace();
    }

    // GOTO: to the line numbered Basic.opA, through the line cache, by its low byte. *** BAD
    // BRANCH ERR if there is no such line. From the prompt it runs the program from there,
    // keeping the variables.
    // Output: Y at the high byte of its number, which is never 0: the run loop goes on after it
    Goto()
    {
        LDX Basic.opAL
        LDA Basic.opAH
        if (MI) { badBranch(); return; }
        ORA #0x80
        CMP Basic.LineCacheH, X
        if (Z)
        {
            LDA Basic.LineCacheL, X
            STA Basic.lpL
            LDA Basic.LineCacheP, X
            STA Basic.lpH
        }
        else
        {
            STX Basic.lineNoL
            STA Basic.lineNoH
            Store.Find();
            if (NZ) { badBranch(); return; }
            LDA [Basic.lp]                  // (the last record's number is 32767's)
            if (Z) { badBranch(); return; }
            LDX Basic.lineNoL               // remember it
            LDA Basic.lineNoH
            STA Basic.LineCacheH, X
            LDA Basic.lpL
            STA Basic.LineCacheL, X
            LDA Basic.lpH
            STA Basic.LineCacheP, X
        }
        LDY #2
        Trace();
    }

    badBranch()
    {
        LDX # Basic.Message.BadBranch
        Console.Error();
    }

    // TRACE: "#<line> " for the line the run has come to (nothing for a typed line).
    Trace()
    {
        if (BBR4, Basic.flags) { return; }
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
        LDA Basic.lpL
        STA Basic.PlaceL, X
        LDA Basic.lpH
        STA Basic.PlaceH, X
        TYA
        STA Basic.PlaceY, X
    }

    // RETURN: back to after the last GOSUB. *** BAD RETURN ERR if there is none.
    Return()
    {
        Pop();
        goBack();
    }

    // Input: X = which place
    goBack()
    {
        LDA Basic.PlaceL, X
        STA Basic.lpL
        LDA Basic.PlaceH, X
        STA Basic.lpH
        LDA Basic.PlaceY, X
        TAY
        Trace();
    }

    // POP: forgets the last GOSUB, so its RETURN will not come back to it. Output: X = its place
    Pop()
    {
        LDX Basic.gosubSp
        CPX # Basic.maxFors
        if (Z)
        {
            LDX # Basic.Message.BadReturn
            Console.Error();
            return;
        }
        DEC Basic.gosubSp
    }

    // CON: carries on from where Ctrl+C stopped.
    Con()
    {
        LDX # Basic.cont
        LDA Basic.PlaceH, X
        if (Z) { return; }
        goBack();
    }

    // IF expression THEN ...: when it is 0, the statement after THEN is skipped (only that
    // statement: a ':' after it ends the IF).
    If()
    {
        LDA Basic.opAL
        ORA Basic.opAH
        if (NZ)
        {
            INY                             // THEN
            Interp.Statement();
            return;
        }
        SkipStatement();
    }

    // Skips the rest of the statement: to the next ':' or the end.
    SkipStatement()
    {
        loop
        {
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { break; }
            INY
            CMP # Basic.Token.Num
            if (Z) { INY INY }
        }
    }

    // FOR name = start TO limit [STEP step]: opens a loop (16 deep). The body always runs once.
    For()
    {
        LDA [Basic.lp], Y
        PHA
        Interp.Statement();                 // name = start
        INY                                 // TO
        Eval.Expression();
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        LDA #1                              // STEP 1 unless one is given
        Eval.Byte();
        CPX # Basic.Token.Step
        if (Z)
        {
            INY
            Eval.Expression();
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

    // NEXT name: adds the step to the variable of the innermost loop for it (loops opened
    // inside that one are forgotten) and goes round again while it has not passed the limit.
    // *** BAD NEXT ERR if there is no loop for it.
    Next()
    {
        LDA [Basic.lp], Y
        INY
        STY Basic.tp
        LDX Basic.forSp
        loop
        {
            if (Z)
            {
                LDX # Basic.Message.BadNext
                Console.Error();
                return;
            }
            CMP Basic.ForVar, X
            if (Z) { break; }
            DEX
        }
        STX Basic.forSp
        TAY                                 // the variable
        CLC
        LDA Basic.ValuesL, Y
        ADC Basic.StepL, X
        STA Basic.opAL
        LDA Basic.ValuesH, Y
        ADC Basic.StepH, X
        Eval.Checked();
        LDA Basic.opAL
        STA Basic.ValuesL, Y
        LDA Basic.opAH
        STA Basic.ValuesH, Y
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
    }

    // ---- Ctrl+C --------------------------------------------------------------------------------

    // Ctrl+C, at a statement: "STOPPED AT <line>" (or "STOPPED" for the typed line), then the
    // prompt. CON can go on with the statement. The typed line stays in its buffer: the prompt
    // takes the other one.
    // Input: Y = the statement
    Stopped()
    {
        DEY
        LDX # Basic.cont
        savePlace();
        RMB0 ZP.FLAGS
        Console.NewLine();
        LDX # Basic.Message.Stopped
        Console.Word();
        LDA [Basic.lp]
        if (NZ)
        {
            LDX # Basic.Message.At
            Console.Word();
            Console.LineNumber();
        }
        Console.NewLine();
        Interp.Ready();
    }

    // A new typed line goes where an earlier one was: the loops and GOSUBs that one opened go
    // (with any opened after them), so NEXT K typed after FOR K = 1 TO 2 is *** BAD NEXT ERR.
    ForgetTyped()
    {
        LDY #0
        LDX #0
        forget();
        INY
        LDX # Basic.maxFors
        forget();
    }

    // Input: Y = 0: FOR's places, 1: GOSUB's; X = how many are before them
    forget()
    {
        loop
        {
            TXA
            CMP Basic.forSp, Y
            if (Z) { return; }
            INX
            LDA Basic.PlaceH, X
            CMP Basic.tokH
            if (Z) { break; }
        }
        DEX
        TXA
        STA Basic.forSp, Y
    }

    // ---- INPUT -----------------------------------------------------------------------------------

    // INPUT ["prompt",] variable [, variable]...: a number takes the next reply on the line,
    // or a new line after '?' (a prompt stands for the first '?'); replies are separated by
    // commas. A reply that is not a number is RETYPE LINE, and a new line. A string takes a
    // line of its own, with no '?'.
    Input()
    {
        STY Basic.inputY
        STZ Basic.replies
        LDA #'?'
        STA Basic.question
        LDA [Basic.lp], Y
        CMP # Basic.Token.Quote
        if (Z)
        {
            Strings.Print();
            INY                             // ','
            STZ Basic.question
        }
        loop
        {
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
                CMP # Basic.Token.Arr
                if (Z)
                {
                    Eval.Element();
                    reply();
                    Interp.SetElement();
                }
                else
                {
                    PHA
                    reply();
                    PLX
                    Interp.Set();
                }
            }
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { break; }
            INY
        }
    }

    // The next number: [blanks][+ or -]digits[blanks], then ',' or the end of the line.
    // Output: Basic.opA
    reply()
    {
        loop
        {
            LDA Basic.replies
            if (Z)
            {
                LDA Basic.question
                if (NZ) { Console.Char(); }
                ReadReply();
                STZ Basic.scan
            }
            Tokens.Peek();
            STA Basic.sign
            CMP #'-'
            if (Z) { INC Basic.scan }
            CMP #'+'
            if (Z) { INC Basic.scan }
            LDA Basic.scan
            PHA
            Tokens.Number();
            PLA
            if (NC)
            {
                CMP Basic.scan
                if (NZ)                     // there are digits
                {
                    Tokens.Peek();
                    STA Basic.replies
                    if (Z) { break; }
                    INC Basic.scan
                    CMP #','
                    if (Z) { break; }
                }
            }
            LDX # Basic.Message.Retype
            Console.Word();
            STZ Basic.replies
        }
        LDA Basic.sign
        CMP #'-'
        if (NZ) { return; }
        Eval.Negate();
    }

    // A line for INPUT: Ctrl+C stops the run, and CON comes back to the INPUT; Ctrl+D is only
    // an empty line. Output: X = its length
    ReadReply()
    {
        LDA #'?'
        STA Basic.question
        Console.ReadLine();
        LDA Basic.lastKey
        CMP #0x03
        if (NZ) { return; }
        LDY Basic.inputY
        DEY
        Stopped();
    }
}

unit Flow
{
    // The statements that move the run: GOTO, GOSUB, RETURN, POP, IF, FOR, NEXT, RUN, CON; and
    // INPUT, which Ctrl+C can stop.
    // A place is a record and an index in it. FOR and GOSUB keep theirs in Basic.PlaceL, PlaceH
    // and PlaceY (1 to 16 and 17 to 32), always at the ':' or EOL after the statement.

    // RUN: no variables, nothing for CON, the first line. RUN line: from that line.
    Run()
    {
        Vars.Clear();
        STZ Basic.contLpH
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (C) { Goto(); return; }
        First();
    }

    First()
    {
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        LDY #2
        Trace();
    }

    // GOTO expression: *** BAD BRANCH ERR if there is no such line. From the prompt it runs
    // the program from there, keeping the variables.
    Goto()
    {
        Eval.Expression();
        jump();
    }

    // Goes to the line numbered Basic.opA: through the line cache, by its low byte.
    // Output: Y at the high byte of its number, which is never 0: the run loop goes on after it
    jump()
    {
        LDX Basic.opAL
        LDA Basic.opAH
        if (MI) { badBranch(); }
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
            if (NC) { badBranch(); }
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

    // GOSUB expression: as GOTO, keeping the place after it for RETURN (16 deep).
    Gosub()
    {
        Eval.Expression();
        LDX Basic.gosubSp
        CPX # Basic.maxGosubs
        if (C)
        {
            LDX # Basic.Message.Gosubs
            Console.Error();
        }
        INX
        STX Basic.gosubSp
        savePlace();
        jump();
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
        }
        DEC Basic.gosubSp
    }

    // IF expression THEN ...: when it is 0, the statement after THEN is skipped (only that
    // statement: a ':' after it ends the IF).
    If()
    {
        Eval.Expression();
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
        INY
        INY                                 // '='
        Eval.Expression();
        PLX
        PHX
        LDA Basic.opAL
        STA Basic.ValuesL, X
        LDA Basic.opAH
        STA Basic.ValuesH, X
        INY                                 // TO
        Eval.Expression();
        LDA Basic.opAL
        PHA
        LDA Basic.opAH
        PHA
        LDA #1                              // STEP 1 unless one is given
        STA Basic.opAL
        STZ Basic.opAH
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
        if (V) { Console.Range32Error(); }
        STA Basic.opAH
        STA Basic.ValuesH, Y
        LDA Basic.opAL
        STA Basic.ValuesL, Y
        LDA Basic.StepH, X
        if (MI)                             // counting down: is value - limit below 0?
        {
            LDA Basic.opAL
            CMP Basic.LimitL, X
            LDA Basic.opAH
            SBC Basic.LimitH, X
        }
        else                                // counting up: is limit - value?
        {
            LDA Basic.LimitL, X
            CMP Basic.opAL
            LDA Basic.LimitH, X
            SBC Basic.opAH
        }
        if (V) { EOR #0x80 }
        if (PL) { goBack(); return; }
        DEC Basic.forSp                     // past it: the loop is done
        LDY Basic.tp
    }

    // ---- Ctrl+C and CON ------------------------------------------------------------------------

    // Ctrl+C, at a statement: "STOPPED AT <line>" (or "STOPPED" for the typed line), then the
    // prompt. CON can go on with the statement. The typed line stays in its buffer: the prompt
    // takes the other one.
    // Input: Y = before the statement
    Stopped()
    {
        STY Basic.contY
        LDA Basic.lpL
        STA Basic.contLpL
        LDA Basic.lpH
        STA Basic.contLpH
        Serial.IsBreak();                   // clears it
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

    // CON: carries on from where Ctrl+C stopped.
    Con()
    {
        LDA Basic.contLpH
        if (Z) { return; }
        STA Basic.lpH
        LDA Basic.contLpL
        STA Basic.lpL
        LDY Basic.contY
        Trace();
    }

    // A new typed line goes where an earlier one was: the loops and GOSUBs that one opened go
    // (with any opened after them), so NEXT K typed after FOR K = 1 TO 2 is *** BAD NEXT ERR.
    ForgetTyped()
    {
        LDX #0
        loop
        {
            CPX Basic.forSp
            if (Z) { break; }
            LDA Basic.PlaceH + 1, X
            CMP Basic.tokH
            if (Z) { STX Basic.forSp break; }
            INX
        }
        LDX # Basic.maxFors
        loop
        {
            CPX Basic.gosubSp
            if (Z) { break; }
            LDA Basic.PlaceH + 1, X
            CMP Basic.tokH
            if (Z) { STX Basic.gosubSp break; }
            INX
        }
    }

    // ---- INPUT -----------------------------------------------------------------------------------

    // INPUT ["prompt",] variable [, variable]...: a number takes the next reply on the line,
    // or a new line after '?' (a prompt stands for the first '?'); replies are separated by
    // commas. A reply that is not a number is RETYPE LINE, and a new line. A string takes a
    // line of its own, with no '?'.
    Input()
    {
        STY Basic.inputY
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
        STZ Basic.replies
        loop
        {
            LDA [Basic.lp], Y
            INY
            CMP # Basic.Token.Str
            if (Z)
            {
                Strings.Input();
                LDA #'?'
                STA Basic.question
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
                LDA #'?'
                STA Basic.question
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
            Console.NewLine();
            STZ Basic.replies
        }
        LDA Basic.sign
        CMP #'-'
        if (Z) { Eval.Negate(); }
    }

    // A line for INPUT: Ctrl+C stops the run, and CON comes back to the INPUT; Ctrl+D is only
    // an empty line. Output: X = its length
    ReadReply()
    {
        Console.ReadLine();
        LDA Basic.lastKey
        CMP #0x03
        if (NZ) { return; }
        LDY Basic.inputY
        DEY
        DEY
        Stopped();
    }
}

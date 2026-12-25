unit Interp
{
    // The prompt and the run loop. A run is a place: Basic.lp, the record of a line, and Y, the
    // next token in it, kept in Y all through. The typed line is a record too, of length 0.

    // Where everything ends up: the prompt. Drops whatever was running.
    //   >        a numbered line is entered, any other is run
    //   under AUTO the prompt is the next line's number, and what is typed is that line
    // It leaves int after SYSTEM, Ctrl+D or int NAME: the stack is as int started, so it
    // returns to the shell.
    Ready()
    {
        LDX Basic.savedSP
        TXS
        STZ Basic.min
        STZ Basic.pad
        LDA Basic.flags
        AND # Basic.KeepFlags
        STA Basic.flags
        if (BBS3, Basic.flags)
        {
            STZ ZP.LastError
            return;
        }
        LDA Basic.tokH                      // the other buffer, if CON would go on in this one
        CMP Basic.PlaceH + Basic.cont
        if (Z)
        {
            EOR #1
            STA Basic.tokH
        }
        LDA Basic.autoStepL
        ORA Basic.autoStepH
        if (Z)
        {
            LDA #'>'
            Console.Char();
        }
        else
        {
            LDX Basic.autoLineL
            STX Basic.lineNoL
            LDA Basic.autoLineH
            STA Basic.lineNoH
            Console.Number();
            Console.Space();
        }
        Console.ReadLine();
        LDA Basic.lastKey
        CMP #0x03
        if (Z) { Man(); }                   // Ctrl+C ends AUTO
        Tokens.Tokenize();
        LDA Basic.autoStepL
        ORA Basic.autoStepH
        if (Z)
        {
            LDA Basic.lastKey
            CMP #0x04
            if (Z) { system(); return; }    // Ctrl+D
        }
        else
        {
            LDY #3
            LDA [Basic.tok], Y
            if (Z) { Ready(); return; }     // nothing on it
            CMP # Basic.Token.Man
            if (NZ) { SMB5 Basic.flags }
        }
        if (BBS5, Basic.flags)
        {
            Store.Enter();
            CLC                             // AUTO's next number; past 32767, it ends
            LDA Basic.autoLineL
            ADC Basic.autoStepL
            STA Basic.autoLineL
            LDA Basic.autoLineH
            ADC Basic.autoStepH
            STA Basic.autoLineH
            if (MI) { Man(); }
            Ready();
            return;
        }
        Flow.ForgetTyped();                 // run it, as a record of length 0
        STZ Basic.lpL
        LDA Basic.tokH
        STA Basic.lpH
        LDY #2
        TYA                                 // (not 0: Run goes on after it)
        STA [Basic.lp], Y
        LDA #0
        STA [Basic.lp]
        Run();
    }

    // Runs from the byte after Y (a ':', or the high byte of the line's number) until the
    // typed line ends, or something goes to Ready.
    Run()
    {
        loop
        {
            INY
            if (BBS0, ZP.FLAGS) { Flow.Stopped(); return; }     // Ctrl+C
            Statement();
            LDA [Basic.lp], Y
            if (NZ) { continue; }
            LDA [Basic.lp]                  // the next line
            if (Z) { Ready(); return; }
            CLC
            ADC Basic.lpL
            STA Basic.lpL
            if (C) { INC Basic.lpH }
            LDY #2
            if (BBS4, Basic.flags) { Flow.Trace(); }
        }
    }

    // Runs the statement at Y. Output: Y at the ':' or EOL after it (IF's, FOR's: at THEN, TO)
    Statement()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        if (PL)
        {
            ASL A
            CMP #(2 * Basic.Token.Comma)
            if (NC) { DEY return; }         // nothing
            CMP #(2 * Basic.Token.List)
            if (NC)                         // its number comes first
            {
                PHA
                Eval.Expression();
                PLA
            }
            TAX
            JMP [Handlers - 2 * Basic.Token.LParen, X]
        }
        PHX                                 // variable = expression
        INY
        Eval.Expression();
        PLX
        Set();
    }

    // Each token's method from LParen on: for LParen to Not, Eval's (Y past the token, or past
    // the ')' of a number, which is in Basic.opA), then the statements' (Y past the token, or
    // for Goto to Sleep past the number after it, which is in Basic.opA).
    const uint[] Handlers = {
        Eval.Bracket, Eval.Abs, Eval.Sgn, Eval.Rnd, Eval.Peek, Eval.Pins, Eval.Len, Eval.Asc, Eval.Not,
        Flow.Goto, Flow.Gosub, Flow.If, tab, Board.Poke, Board.Call, Board.Pins, Board.PinMode,
        Board.Auto, Store.Del, Store.Himem, Store.Lomem, Board.Sleep,
        Store.ListStatement, Flow.Run, Store.NewStatement, Disk.Save, Disk.Load, system,
        print, Vars.Clear, Flow.Return, Flow.Pop, Flow.For, Flow.Next, Flow.Con, trace, noTrace,
        Vars.Dim, Flow.Input, dsp, noDsp, Man, Flow.SkipStatement, Ready, Statement,
        thenLine, 0, 0, setElement, Strings.Assign, noEnd
    };

    // IF ... THEN line
    thenLine()
    {
        DEY
        Eval.Expression();
        Flow.Goto();
    }

    noEnd()
    {
        LDX # Basic.Message.NoEnd
        Console.Error();
    }

    system()
    {
        SMB3 Basic.flags
        Ready();
    }

    trace()
    {
        SMB4 Basic.flags
    }

    noTrace()
    {
        RMB4 Basic.flags
    }

    // MAN: AUTO ends. Preserves: A, X, Y
    Man()
    {
        STZ Basic.autoStepL
        STZ Basic.autoStepH
    }

    // name(i) = expression
    setElement()
    {
        Eval.Element();
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        INY
        Eval.Expression();
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        SetElement();
    }

    // The element Eval.Element found = Basic.opA.
    SetElement()
    {
        LDA Basic.opAH
        STA [Basic.vp]
        RMB0 Basic.vpL
        LDA Basic.opAL
        STA [Basic.vp]
    }

    // The number variable X = Basic.opA; if DSP watches it, and a program line sets it, its
    // report: #line NAME=value
    Set()
    {
        LDA Basic.opAL
        STA Basic.ValuesL, X
        LDA Basic.opAH
        STA Basic.ValuesH, X
        LDA Basic.Watched, X
        if (Z) { return; }
        LDA [Basic.lp]
        if (Z) { return; }
        PHX
        Flow.LineTag();
        PLX
        PHX
        Vars.SeekName();
        Console.Rest();
        LDA #'='
        Console.Char();
        PLX
        LDA Basic.ValuesL, X
        STA Basic.opAL
        LDA Basic.ValuesH, X
        STA Basic.opAH
        Console.SignedNumber();
        Console.NewLine();
    }

    // DSP name: report every change to it while a program runs.
    dsp()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        STA Basic.Watched, X
    }

    // NODSP name
    noDsp()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        STZ Basic.Watched, X
    }

    // TAB n: blanks up to column n (1 to 255; nothing if the line is there already).
    tab()
    {
        LDA Basic.opAH
        if (MI) { Console.RangeError(); return; }
        Strings.AsByte();
        if (Z) { Console.RangeError(); return; }
        loop
        {
            LDA Basic.column
            INC A
            CMP Basic.opAL
            if (C) { break; }
            Console.Space();
        }
    }

    // PRINT: strings and numbers; ',' tabs to the next column of 8; a ';' or ',' at the end
    // keeps the line going, else a new line ends it.
    print()
    {
        loop
        {
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { break; }
            CMP # Basic.Token.RParen
            if (C)
            {
                item();
                LDA [Basic.lp], Y
                CMP # Basic.Token.Comma
                if (NC) { break; }
            }
            INY
            CMP # Basic.Token.Comma
            if (Z)
            {
                loop
                {
                    Console.Space();
                    LDA Basic.column
                    AND #7
                    if (Z) { break; }
                }
            }
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { return; }
        }
        Console.NewLine();
    }

    // Input: A = PRINT's item's first token
    item()
    {
        CMP # Basic.Token.Quote
        if (NZ)
        {
            CMP # Basic.Token.Str
            if (NZ)
            {
                Eval.Expression();
                Console.SignedNumber();
                return;
            }
        }
        Strings.Print();
    }
}

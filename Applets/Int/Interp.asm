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
        CMP Basic.contLpH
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
            readLine();
            if (BBS5, Basic.flags)
            {
                Store.Enter();
                Ready();
            }
        }
        else
        {
            LDX Basic.autoLineL
            STX Basic.lineNoL
            LDA Basic.autoLineH
            STA Basic.lineNoH
            Console.Number();
            Console.Space();
            readLine();
            LDY #3
            LDA [Basic.tok], Y
            if (Z) { Ready(); }             // nothing on it
            CMP # Basic.Token.Man
            if (NZ)
            {
                Store.Enter();
                CLC                         // the next number; past 32767, AUTO ends
                LDA Basic.autoLineL
                ADC Basic.autoStepL
                STA Basic.autoLineL
                LDA Basic.autoLineH
                ADC Basic.autoStepH
                STA Basic.autoLineH
                if (MI) { Man(); }
                Ready();
            }
        }
        Flow.ForgetTyped();                 // run it, as a record of length 0
        LDA Basic.tokL
        STA Basic.lpL
        LDA Basic.tokH
        STA Basic.lpH
        LDA #0
        STA [Basic.lp]
        LDY #2
        DEC A
        STA [Basic.lp], Y
        Run();
    }

    // Reads a line and tokenizes it; back to the prompt if it is empty.
    readLine()
    {
        Console.ReadLine();
        LDX Basic.lastKey
        CPX #0x03
        if (Z) { Man(); }                   // Ctrl+C ends AUTO
        LDA Basic.InBuf
        if (Z)
        {
            CPX #0x04                       // Ctrl+D leaves; under AUTO it is only an empty line
            if (Z)
            {
                LDA Basic.autoStepL
                ORA Basic.autoStepH
                if (Z) { SMB3 Basic.flags }
            }
            Ready();
        }
        Tokens.Tokenize();
    }

    // Runs from the byte after Y (a ':', or the high byte of the line's number) until the
    // typed line ends, or something goes to Ready.
    Run()
    {
        loop
        {
            INY
            if (BBS0, ZP.FLAGS)             // Ctrl+C
            {
                DEY
                Flow.Stopped();
            }
            Statement();
            LDA [Basic.lp], Y
            if (NZ) { continue; }
            LDA [Basic.lp]                  // the next line
            if (Z) { Ready(); }
            CLC
            ADC Basic.lpL
            STA Basic.lpL
            if (C) { INC Basic.lpH }
            LDY #2
            Flow.Trace();
        }
    }

    // Runs the statement at Y. Output: Y at the ':' or EOL after it
    Statement()
    {
        LDA [Basic.lp], Y
        INY
        TAX
        if (PL)
        {
            CMP # Basic.Token.Rem
            if (NC) { DEY return; }         // nothing
            ASL A
            TAX
            JMP [Handlers - 2 * Basic.Token.Rem, X]
        }
        PHX                                 // variable = expression
        INY
        Eval.Expression();
        PLX
        Set();
    }

    // Each token's method from Rem on: a statement's, or for Not to Asc, Eval's.
    // Input: Y past the token
    const uint[] Handlers = {
        Flow.SkipStatement, Ready, Statement,
        Eval.Not, Eval.Bracket, Eval.Abs, Eval.Sgn, Eval.Rnd, Eval.Peek, Eval.Pins, Eval.Len, Eval.Asc,
        Store.ListStatement, Flow.Run, Store.NewStatement, Disk.Save, Disk.Load, system,
        print, Vars.Clear, Flow.Goto, Flow.Gosub, Flow.Return, Flow.Pop, Flow.If, Flow.For, Flow.Next,
        Flow.Con, trace, noTrace, Vars.Dim, Flow.Input, tab, dsp, noDsp,
        Board.Poke, Board.Call, Board.Pins, Board.PinMode, Board.Auto, Man,
        Store.Del, Store.Himem, Store.Lomem, Board.Sleep,
        thenLine, 0, 0, setElement, Strings.Assign, noEnd
    };

    // IF ... THEN line
    thenLine()
    {
        DEY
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

    // MAN: AUTO ends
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
        Eval.Expression();
        LDA Basic.opAH
        if (MI) { Console.RangeError(); }
        if (NZ) { Console.Over255Error(); }
        LDA Basic.opAL
        if (Z) { Console.RangeError(); }
        DEC Basic.opAL
        loop
        {
            LDA Basic.column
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

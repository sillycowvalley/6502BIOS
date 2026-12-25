unit Interp
{
    // The prompt and the run loop. A run is a place: Basic.lp, the record of a line, and Y, the
    // next token in it, kept in Y all through. The typed line is a record too, of length 0.

    // Where int starts, and what SYSTEM returns from.
    Start()
    {
        LDX #(Basic.lastZP - Basic.firstZP + 1)     // the zero page holds what the last program left
        loop
        {
            STZ Basic.firstZP - 1, X
            DEX
            if (Z) { break; }
        }
        TSX
        STX Basic.savedSP
        LDA ZP.HEAPSTART                    // the workspace: the page after the program, and up
        STA Basic.lomemH
        LDA #(Basic.Top / 256 - 1)
        STA Basic.valuesH
        Store.New();
        Store.First();                      // (the end: *** NO FILE ERR is not STOPPED AT)
        LDA #1
        LDX # SysCall.ArgGet
        Console.System();
        if (C)                              // int NAME
        {
            ROR Basic.leaving               // (C is set)
            Disk.LoadNamed();
            Flow.First();
            Interp.Run();
            return;
        }
        Interp.Ready();
    }

    // Where everything ends up: the prompt. Drops whatever was running.
    //   >        a numbered line is entered, any other is run
    //   under AUTO the prompt is the next line's number, and what is typed is that line
    // After int NAME it leaves int.
    Ready()
    {
        if (BBS7, Basic.leaving) { Leave(); return; }
        LDX Basic.savedSP
        TXS
        Store.Unlink();                     // (Basic.lp is the end: an error in a typed line is not STOPPED AT)
        LDA Basic.autoLineH                 // the number of a line without one; not under AUTO: none
        STA Basic.lineNoH
        if (PL)
        {
            LDA #'>'
            Console.Char();
        }
        else
        {
            LDX Basic.autoLineL
            STX Basic.lineNoL
            Console.Number();
            Console.Space();
        }
        Console.ReadLine();
        if (Z) { Man(); Ready(); return; }  // Ctrl+C ends AUTO
        PHA                                 // as deep as LOAD calls it: what can be typed can be loaded
        PHA
        PHA
        PHA
        PHA
        Tokens.Tokenize();
        loop
        {
            LDA Basic.lineNoH
            if (PL) { break; }              // no number
            LDA Basic.autoLineH
            if (PL) { Store.Enter(); Ready(); return; }
            LDA Basic.Line + 3
            if (Z) { Ready(); return; }     // nothing on it
            CMP # Basic.Token.Man
            if (Z) { break; }
            Store.Enter();
            CLC                             // AUTO's next number; past 32767, it ends
            LDA Basic.autoLineL
            ADC Basic.autoStepL
            STA Basic.autoLineL
            LDA Basic.autoLineH
            ADC Basic.autoStepH
            STA Basic.autoLineH
            Ready();
            return;
        }
        Flow.ForgetTyped();                 // run it, as a record of length 0
        LDA Basic.tokLen
        CMP #(Basic.InBuf % 256 + 1)        // (INPUT's replies go after it)
        if (C) { Console.TooLongError(); return; }
        LDY #2
        STZ Basic.Line
        LDA #(Basic.Line / 256)
        STA Basic.lpH
        STZ Basic.lpL
        Run();
    }

    // Runs from the byte after Y (a ':', or the high byte of the line's number) until the
    // typed line ends, or something goes to Ready.
    Run() fast
    {
        INY
        if (BBS0, ZP.FLAGS)                 // Ctrl+C
        {
            DEC ZP.FLAGS                    // (it is bit 0)
            Flow.Stopped();
            return;
        }
        statement();
    }

    // Runs from the statement at Y.
    statement() fast
    {
        LDA [Basic.lp], Y
        if (MI)                             // name = expression
        {
            if (BBS7, Basic.watching) { SetPlace(); }
            else
            {
                ASL A
                PHA
                INY
                Eval.Next();
                STY Basic.tp
                PLY
                LDA Basic.opAL
                STA [Basic.values], Y
                INY
                LDA Basic.opAH
                STA [Basic.values], Y
                LDY Basic.tp
            }
        }
        else { do(); }
        LDA [Basic.lp], Y                   // the ':' or EOL after it
        if (NZ) { Run(); return; }
        LDA [Basic.lp]                      // the next line
        if (Z) { Ready(); return; }
        CLC
        ADC Basic.lpL
        STA Basic.lpL
        if (C) { INC Basic.lpH }
        if (BBS7, Basic.tracing) { Flow.Trace(); }
        LDY #2
        Run();
    }

    // IF's statement, or LET's: at Y. (Statements return to where statement called do.)
    Again() fast
    {
        PLA
        PLA
        statement();
    }

    // Runs the statement at Y, not an assignment. Output: Y at the ':' or EOL after it
    do() fast
    {
        CMP # Basic.Token.Comma
        if (NC) { return; }                 // nothing
        INY
        Do();
    }

    // The method of a token from LParen on, that starts an operand or is a statement; up to Sleep, the
    // number after it is worked out first, into Basic.opA. Input: A = the token, Y past it
    Do() fast
    {
        CMP # Basic.Token.Goto
        if (NC)
        {
            PHA
            Eval.Expression();
            PLA
            CMP # Basic.Token.If
            if (Z) { Flow.If(); return; }   // (the most used)
            if (NC)
            {
                INY                         // ')'
                CMP # Basic.Token.LParen
                if (Z) { return; }          // (a number in brackets)
            }
        }
        Go();
    }

    // The method of token A, from Mul on. X = 2 * the token
    Go() fast
    {
        ASL A
        TAX
        JMP [Handlers - 2 * Basic.Token.Mul, X]
    }

    // Each token's method from Mul on: the operators, Eval's from Len to PinsFn (Y past the token, or at
    // the ')' of a number, which is in Basic.opA), then the statements' (Y past the token, or
    // for If to Sleep past the number after it, which is in Basic.opA). Do needs none for LParen: Abs is in its place.
    const uint[] Handlers = {
        Eval.Multiply, Eval.Quotient, Eval.Modulo, Eval.Power,
        Eval.Len, Eval.Asc, Eval.Not, Eval.Abs, Eval.Abs, Eval.Sgn, Eval.Rnd, Eval.Peek, Eval.Pins,
        Flow.If, tab, Board.Poke, Board.Call, Store.Himem, Store.Lomem, Board.Pins, Board.Auto,
        Board.Pins, Store.Del, vtab, Board.Sleep, Flow.Goto, Flow.Gosub,
        Store.ListStatement, Flow.Run, Store.NewStatement, Disk.Save, Disk.Load, Leave,
        print, Vars.Clear, Flow.Return, Flow.Pop, Flow.Con, Man, Vars.Dim, trace, dsp, Flow.Next, dsp, Flow.Input, trace, Flow.For,
        rem, Ready, Again, text,
        Flow.GotoNumber, setElement, Strings.Assign, noEnd
    };

    // REM: to the line's end
    rem()
    {
        LDA [Basic.lp]
        if (Z) { Ready(); return; }         // (the typed line's)
        TAY
        DEY
    }

    noEnd()
    {
        LDX # Basic.Message.NoEnd
        Console.Error();
    }

    // Back to the shell, for SYSTEM, Ctrl+D on an empty line and the end of int NAME: the stack is
    // as int started, so this returns there.
    Leave()
    {
        LDX Basic.savedSP
        TXS
        STZ ZP.LastError
    }

    // TRACE and NOTRACE. Input: X = 2 * the token: 128 for TRACE, which is bit 7
    trace()
    {
        STX Basic.tracing
    }

    // MAN: AUTO ends. Preserves: A, X, Y
    Man()
    {
        LSR Basic.autoLineH
    }

    // name(i) = expression
    setElement()
    {
        Vars.Element();
        setAt();
    }

    // name(i) = expression, or name = expression with DSP or in FOR. Input: Y at the variable
    SetPlace() fast
    {
        Vars.Where();
        setAt();
    }

    // The place at Basic.vp = expression. Input: Basic.tp = the '='
    setAt() fast
    {
        LDY Basic.tp
        LDA Basic.vpL
        PHA
        LDA Basic.vpH
        PHA
        Eval.Next();
        STY Basic.tp
        PLA
        STA Basic.vpH
        PLA
        STA Basic.vpL
        Set();
    }

    // The value at Basic.vp = Basic.opA; if DSP watches it, and a program line sets it, its
    // report: #line NAME=value. Output: Y = Basic.tp
    Set() fast
    {
        LDY #0
        LDA Basic.opAL
        STA [Basic.vp], Y
        INY
        LDA Basic.opAH
        STA [Basic.vp], Y
        LDY Basic.tp
        if (BBR7, Basic.watching) { return; }
        LDA Basic.nmL                       // an element of an array: it is before the names
        CMP Basic.vpL
        LDA Basic.nmH
        SBC Basic.vpH
        if (C) { return; }
        LDA [Basic.lp]
        if (Z) { return; }
        LDA Basic.vpL
        SEC
        ROR A
        TAX
        Vars.SeekName();
        LDY Basic.tp
        TAX
        if (Z) { return; }
        Flow.LineTag();
        Console.Name();
        LDA #'='
        Console.Char();
        Eval.Fetch();
        Console.SignedNumber();
        Console.NewLine();
    }

    // DSP name: report every change to it while a program runs. NODSP name: no more.
    // Input: X = 2 * the token
    dsp()
    {
        TXA
        AND #4                              // (set in twice Dsp, and clear in twice NoDsp)
        PHA
        LDA [Basic.lp], Y
        TAX
        INY
        STY Basic.tp
        Vars.SeekName();
        PLA
        STA [Basic.kw]
        LDY Basic.tp
        SEC
        ROR Basic.watching                  // (or NODSP: it is only slower)
    }

    // TEXT: the terminal shows nothing else.
    text()
    {
    }

    // TAB n: to column n (1 to 255) of the line, over what is there. (ESC [ n G)
    tab()
    {
        Strings.AsByte();
        SEC
        SBC #1
        LDX #'G'
        moveTo();
    }

    // VTAB n: to line n (1 to 24) of the screen, in the same column. (ESC [ n d)
    vtab()
    {
        Strings.AsByte();
        CMP #25
        if (C) { Console.RangeError(); return; }
        LDA Basic.column
        LDX #'d'
        moveTo();
    }

    // Moves the terminal's cursor. Input: Basic.opA = where (0 is *** RANGE ERR), X = the letter that says how,
    // A = the column it is in then
    moveTo()
    {
        PHA
        PHX
        LDA Basic.opAL
        if (Z) { Console.RangeError(); return; }
        LDA #0x1B
        Console.Char();
        LDA #'['
        Console.Char();
        LDX Basic.opAL
        LDA #0
        Console.Number();
        PLA
        Console.Char();
        PLA
        STA Basic.column
    }

    // PRINT: strings and numbers; ',' tabs to the next column of 8; a ';' or ',' at the end
    // keeps the line going, else a new line ends it.
    print()
    {
        loop
        {
            LDA [Basic.lp], Y
            if (MI)
            {
                number();
            }
            else
            {
                CMP # Basic.Token.RParen
                if (C) { item(); }
            }
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { break; }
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
            INY
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NC) { return; }
        }
        Console.NewLine();
    }

    // Input: A = PRINT's item's first token
    item()
    {
        CMP # Basic.Token.Str
        if (C) { Strings.Print(); return; }
        number();
    }

    number()
    {
        Eval.Expression();
        Console.SignedNumber();
    }
}

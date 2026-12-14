unit Interp
{
    // The run loop: statements of the typed line, or of the program from a line on.
    // Basic.lp is the record and Basic.tp the offset of the next token in it.

    // Runs the typed line (Basic.tokBuf).
    Immediate()
    {
        Flow.ForgetTypedLine();
        LDA Basic.tokBufL
        STA Basic.lpL
        LDA Basic.tokBufH
        STA Basic.lpH
        LDA #3
        STA Basic.tp
        LDA Basic.flags
        AND #(~Basic.Flags.Running & 0xFF)
        STA Basic.flags
        Execute();
    }

    // RUN: forgets the variables and runs the program from its first line.
    Run()
    {
        runFromStart();
        Execute();
    }

    // RUN's start: no variables, no loops, nothing for CON, the first line.
    runFromStart()
    {
        Vars.Clear();
        STZ Basic.contValid
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        LDA Basic.flags
        ORA # Basic.Flags.Running
        STA Basic.flags
        StartLine();
    }

    // Runs statements from Basic.lp, Basic.tp until the typed line ends, END, an error or
    // Ctrl+C. Running off the program's last line is *** NO END ERR.
    Execute()
    {
        loop
        {
            if (BBS0, ZP.FLAGS) { stopped(); }
            LDY Basic.tp
            LDA [Basic.lp], Y
            if (MI)                         // a name: an assignment
            {
                assign();
                continue;
            }
            INC Basic.tp
            switch (A)
            {
                case Basic.Token.EOL:
                case Basic.Token.Rem:
                {
                    LDA Basic.flags
                    AND # Basic.Flags.Running
                    if (Z) { return; }      // the typed line is done
                    Store.Next();
                    StartLine();
                }
                case Basic.Token.Colon:
                {
                }
                case Basic.Token.End:
                {
                    Console.Stop();
                }
                case Basic.Token.List:
                {
                    list();
                }
                case Basic.Token.Let:
                {
                    assign();
                }
                case Basic.Token.Print:
                {
                    print();
                }
                case Basic.Token.Clr:
                {
                    Vars.Clear();
                }
                case Basic.Token.Run:
                {
                    LDY Basic.tp
                    LDA [Basic.lp], Y
                    CMP # Basic.Token.EOL
                    if (Z) { runFromStart(); continue; }
                    CMP # Basic.Token.Colon
                    if (Z) { runFromStart(); continue; }
                    Vars.Clear();           // RUN line
                    STZ Basic.contValid
                    Flow.Goto();
                }
                case Basic.Token.Goto:    { Flow.Goto(); }
                case Basic.Token.Gosub:   { Flow.Gosub(); }
                case Basic.Token.Return:  { Flow.Return(); }
                case Basic.Token.Pop:     { Flow.Pop(); }
                case Basic.Token.If:      { Flow.If(); }
                case Basic.Token.For:     { Flow.For(); }
                case Basic.Token.Next:    { Flow.Next(); }
                case Basic.Token.Con:     { Flow.Con(); }
                case Basic.Token.Trace:   { LDA #1 STA Basic.traceOn }
                case Basic.Token.NoTrace: { STZ Basic.traceOn }
                case Basic.Token.New:
                {
                    Store.New();
                    Console.Stop();
                }
                case Basic.Token.Save:
                {
                    Disk.Save();
                }
                case Basic.Token.Load:
                {
                    Disk.Load();
                    Console.Stop();
                }
                case Basic.Token.System:
                {
                    LDA Basic.flags
                    ORA # Basic.Flags.Exit
                    STA Basic.flags
                    Console.Stop();
                }
                default:
                {
                    Console.SyntaxError();  // never in a record
                }
            }
        }
    }

    // name = expression
    assign()
    {
        Vars.Find();
        LDA Basic.vpL
        STA Basic.letPtrL
        LDA Basic.vpH
        STA Basic.letPtrH
        INC Basic.tp                        // the '='
        Eval.Expression();
        LDA Basic.opAL
        STA [Basic.letPtr]
        LDY #1
        LDA Basic.opAH
        STA [Basic.letPtr], Y
    }

    // PRINT: strings and numbers; ',' tabs to the next column of 8; a ';' or ',' at the end
    // keeps the line going, else a new line ends it.
    print()
    {
        STZ Basic.lastSep
        loop
        {
            LDY Basic.tp
            LDA [Basic.lp], Y
            CMP # Basic.Token.EOL
            if (Z) { break; }
            CMP # Basic.Token.Colon
            if (Z) { break; }
            CMP # Basic.Token.Semi
            if (Z)
            {
                INC Basic.tp
                LDA #1
                STA Basic.lastSep
                continue;
            }
            CMP # Basic.Token.Comma
            if (Z)
            {
                INC Basic.tp
                Console.Tab();
                LDA #1
                STA Basic.lastSep
                continue;
            }
            STZ Basic.lastSep
            CMP # Basic.Token.Quote
            if (Z)
            {
                INC Basic.tp
                loop
                {
                    LDY Basic.tp
                    LDA [Basic.lp], Y
                    INC Basic.tp
                    CMP # Basic.Token.Quote
                    if (Z) { break; }
                    AND #0x7F
                    Console.Char();
                }
                continue;
            }
            Eval.Expression();
            Console.SignedNumber();
        }
        LDA Basic.lastSep
        if (Z) { Console.NewLine(); }
    }

    // LIST, LIST n (that line), LIST n,m (n to m)
    list()
    {
        STZ Basic.listFromL
        STZ Basic.listFromH
        LDA #0xFF
        STA Basic.listToL
        LDA #0x7F
        STA Basic.listToH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.EOL
        if (Z) { Store.List(); return; }
        CMP # Basic.Token.Colon
        if (Z) { Store.List(); return; }
        Eval.Expression();
        LDA Basic.opAL
        STA Basic.listFromL
        STA Basic.listToL
        LDA Basic.opAH
        STA Basic.listFromH
        STA Basic.listToH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INC Basic.tp
            Eval.Expression();
            LDA Basic.opAL
            STA Basic.listToL
            LDA Basic.opAH
            STA Basic.listToH
        }
        Store.List();
    }

    // TRACE: "#<line> " for the line the run has come to.
    Trace()
    {
        LDA Basic.traceOn
        if (Z) { return; }
        LDA #'#'
        Console.Char();
        LDA Basic.curLineL
        STA Basic.numL
        LDA Basic.curLineH
        STA Basic.numH
        Console.Number();
        Console.Space();
    }

    // Starts the record at Basic.lp: *** NO END ERR at HIMEM.
    StartLine()
    {
        Store.AtEnd();
        if (Z)
        {
            LDA #(Basic.msgNoEnd % 256)
            LDY #(Basic.msgNoEnd / 256)
            Console.Error();
        }
        LDY #1
        LDA [Basic.lp], Y
        STA Basic.curLineL
        INY
        LDA [Basic.lp], Y
        STA Basic.curLineH
        LDA #3
        STA Basic.tp
        Trace();
    }

    // Ctrl+C: "STOPPED AT <line>" (or "STOPPED" for the typed line), then back to the prompt.
    stopped()
    {
        Serial.IsBreak();                   // clears it
        Flow.Stopped();
        Console.NewLine();
        LDA #(Basic.msgStopped % 256)
        LDY #(Basic.msgStopped / 256)
        Console.String();
        LDA Basic.flags
        AND # Basic.Flags.Running
        if (NZ)
        {
            LDA #(Basic.msgAt % 256)
            LDY #(Basic.msgAt / 256)
            Console.String();
            LDA Basic.curLineL
            STA Basic.numL
            LDA Basic.curLineH
            STA Basic.numH
            Console.Number();
        }
        Console.NewLine();
        Console.Stop();
    }
}

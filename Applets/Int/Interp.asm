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
            CMP # Basic.Token.Colon
            if (Z) { continue; }
            CMP # Basic.Token.Rem
            if (Z) { LDA # Basic.Token.EOL }   // a remark ends the line
            CMP # Basic.Token.EOL
            if (Z)
            {
                LDA Basic.flags
                AND # Basic.Flags.Running
                if (Z) { return; }          // the typed line is done
                Store.Next();
                StartLine();
                continue;
            }
            SEC                             // a statement: through the table
            SBC # Basic.Token.Rem
            if (NC) { Console.SyntaxError(); }  // never in a record
            TAX
            statement();
        }
    }

    // One statement, by its token less Token.Rem (a jump table).
    // Input: X
    statement()
    {
        switch (X)
        {
            case (Basic.Token.End - 0x40):     { Console.Stop(); }
            case (Basic.Token.List - 0x40):    { list(); }
            case (Basic.Token.Run - 0x40):     { runStatement(); }
            case (Basic.Token.New - 0x40):     { newStatement(); }
            case (Basic.Token.Save - 0x40):    { Disk.Save(); }
            case (Basic.Token.Load - 0x40):    { loadStatement(); }
            case (Basic.Token.System - 0x40):  { systemStatement(); }
            case (Basic.Token.Let - 0x40):     { assign(); }
            case (Basic.Token.Print - 0x40):   { print(); }
            case (Basic.Token.Clr - 0x40):     { Vars.Clear(); }
            case (Basic.Token.Goto - 0x40):    { Flow.Goto(); }
            case (Basic.Token.Gosub - 0x40):   { Flow.Gosub(); }
            case (Basic.Token.Return - 0x40):  { Flow.Return(); }
            case (Basic.Token.Pop - 0x40):     { Flow.Pop(); }
            case (Basic.Token.If - 0x40):      { Flow.If(); }
            case (Basic.Token.For - 0x40):     { Flow.For(); }
            case (Basic.Token.Next - 0x40):    { Flow.Next(); }
            case (Basic.Token.Con - 0x40):     { Flow.Con(); }
            case (Basic.Token.Trace - 0x40):   { traceStatement(); }
            case (Basic.Token.NoTrace - 0x40): { noTraceStatement(); }
            case (Basic.Token.Dim - 0x40):     { dim(); }
            case (Basic.Token.Input - 0x40):   { input(); }
            case (Basic.Token.Tab - 0x40):     { tab(); }
            case (Basic.Token.Dsp - 0x40):     { dsp(); }
            case (Basic.Token.NoDsp - 0x40):   { noDsp(); }
            case (Basic.Token.Poke - 0x40):    { Board.Poke(); }
            case (Basic.Token.Call - 0x40):    { Board.Call(); }
            case (Basic.Token.Pins - 0x40):    { Board.Pins(); }
            case (Basic.Token.PinMode - 0x40): { Board.PinMode(); }
            case (Basic.Token.Auto - 0x40):    { Board.Auto(); }
            case (Basic.Token.Man - 0x40):     { Board.Man(); }
            case (Basic.Token.Del - 0x40):     { Board.Del(); }
            case (Basic.Token.Himem - 0x40):   { Board.Himem(); }
            case (Basic.Token.Lomem - 0x40):   { Board.Lomem(); }
            case (Basic.Token.Sleep - 0x40):   { Board.Sleep(); }
            default:                           { Console.SyntaxError(); }
        }
    }

    // RUN, or RUN line
    runStatement()
    {
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.EOL
        if (Z) { runFromStart(); return; }
        CMP # Basic.Token.Colon
        if (Z) { runFromStart(); return; }
        Vars.Clear();                       // RUN line
        STZ Basic.contValid
        Flow.Goto();
    }

    newStatement()
    {
        Store.New();
        Console.Stop();
    }

    loadStatement()
    {
        Disk.Load();
        Console.Stop();
    }

    systemStatement()
    {
        LDA Basic.flags
        ORA # Basic.Flags.Exit
        STA Basic.flags
        Console.Stop();
    }

    traceStatement()
    {
        LDA #1
        STA Basic.traceOn
    }

    noTraceStatement()
    {
        STZ Basic.traceOn
    }

    // name = expression, name(i) = expression, name$ = string, name$(i) = string
    assign()
    {
        LDA Basic.tp
        PHA
        Vars.Scan();
        CMP #('$' | 0x80)
        if (Z)
        {
            PLA
            STA Basic.tp
            Strings.Assign();
            return;
        }
        CMP #('(' | 0x80)
        if (Z)
        {
            PLA
            STA Basic.tp
            Vars.Element();
        }
        else
        {
            PLA
            Vars.FindScanned();             // a number: the name read once
        }
        LDA Basic.vpL
        STA Basic.letPtrL
        LDA Basic.vpH
        STA Basic.letPtrH
        INC Basic.tp                        // the '='
        Eval.Expression();
        Store();
    }

    // The number variable or array element named at Basic.lp, Basic.tp: Basic.letPtr.
    numberTarget()
    {
        Vars.Kind();
        CMP #('(' | 0x80)
        if (Z)
        {
            Vars.Element();
        }
        else
        {
            Vars.Find();
        }
        LDA Basic.vpL
        STA Basic.letPtrL
        LDA Basic.vpH
        STA Basic.letPtrH
    }

    // Writes Basic.opA to the number at Basic.letPtr, and DSP reports it.
    Store()
    {
        LDA Basic.opAL
        STA [Basic.letPtr]
        LDY #1
        LDA Basic.opAH
        STA [Basic.letPtr], Y
        LDA Basic.dspAny
        if (Z) { return; }
        LDA Basic.flags
        AND # Basic.Flags.Running
        if (Z) { return; }
        LDX #6
        loop
        {
            LDA Basic.dspValues, X
            CMP Basic.letPtrL
            if (Z)
            {
                LDA Basic.dspValues + 1, X
                CMP Basic.letPtrH
                if (Z)
                {
                    watched();
                    return;
                }
            }
            DEX
            DEX
            if (MI) { break; }
        }
    }

    // DSP's report: #line NAME=value
    // Input: X = the watch
    watched()
    {
        LDA Basic.dspRecords, X
        STA Basic.recL
        LDA Basic.dspRecords + 1, X
        STA Basic.recH
        LDA #'#'
        Console.Char();
        LDA Basic.curLineL
        STA Basic.numL
        LDA Basic.curLineH
        STA Basic.numH
        Console.Number();
        Console.Space();
        LDA [Basic.rec]
        STA Basic.temp
        LDY #1
        loop
        {
            LDA [Basic.rec], Y
            AND #0x7F
            Console.Char();
            CPY Basic.temp
            if (Z) { break; }
            INY
        }
        LDA #'='
        Console.Char();
        Console.SignedNumber();
        Console.NewLine();
    }

    // DSP name: report every change to it while a program runs (4 at a time).
    dsp()
    {
        Vars.Find();
        LDX #6
        loop                                // there already, or a free watch
        {
            LDA Basic.dspValues, X
            CMP Basic.vpL
            if (Z)
            {
                LDA Basic.dspValues + 1, X
                CMP Basic.vpH
                if (Z) { return; }
            }
            DEX
            DEX
            if (MI) { break; }
        }
        LDX #6
        loop
        {
            LDA Basic.dspValues, X
            ORA Basic.dspValues + 1, X
            if (Z)
            {
                LDA Basic.vpL
                STA Basic.dspValues, X
                LDA Basic.vpH
                STA Basic.dspValues + 1, X
                LDA Basic.recL
                STA Basic.dspRecords, X
                LDA Basic.recH
                STA Basic.dspRecords + 1, X
                LDA #1
                STA Basic.dspAny
                return;
            }
            DEX
            DEX
            if (MI) { break; }
        }
    }

    // NODSP name
    noDsp()
    {
        Vars.Find();
        LDX #6
        loop
        {
            LDA Basic.dspValues, X
            CMP Basic.vpL
            if (Z)
            {
                LDA Basic.dspValues + 1, X
                CMP Basic.vpH
                if (Z)
                {
                    STZ Basic.dspValues, X
                    STZ Basic.dspValues + 1, X
                }
            }
            DEX
            DEX
            if (MI) { break; }
        }
    }

    // TAB n: blanks up to column n (1 to 255; nothing if the line is there already).
    tab()
    {
        Eval.Expression();
        LDA Basic.opAH
        if (MI) { rangeError(); }
        if (NZ) { Strings.Error255(); }
        LDA Basic.opAL
        if (Z) { rangeError(); }
        DEC A
        STA Basic.temp
        loop
        {
            LDA Basic.column
            CMP Basic.temp
            if (C) { break; }
            Console.Space();
        }
    }

    // INPUT ["prompt",] variable [, variable]...: a number takes the next reply on the line,
    // or a new line after '?' (a prompt stands for the first '?'); replies are separated by
    // commas. A reply that is not a number is RETYPE LINE, and a new line. A string takes a
    // line of its own, with no '?'.
    input()
    {
        STZ Basic.prompted
        LDA #0xFF
        STA Basic.inputAt
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Quote
        if (Z)
        {
            Strings.Print();
            INC Basic.tp                    // ','
            LDA #1
            STA Basic.prompted
        }
        loop
        {
            Vars.Kind();
            CMP #('$' | 0x80)
            if (Z)
            {
                Strings.Input();
                STZ Basic.prompted
                LDA #0xFF
                STA Basic.inputAt
            }
            else
            {
                numberTarget();
                LDA Basic.letPtrL
                PHA
                LDA Basic.letPtrH
                PHA
                inputNumber();
                PLA
                STA Basic.letPtrH
                PLA
                STA Basic.letPtrL
                Store();
            }
            LDY Basic.tp
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { break; }
            INC Basic.tp
        }
    }

    // The next number reply: Basic.opA.
    inputNumber()
    {
        loop
        {
            LDA Basic.inputAt
            CMP #0xFF
            if (Z)
            {
                LDA Basic.prompted
                if (Z)
                {
                    LDA #'?'
                    Console.Char();
                }
                STZ Basic.prompted
                Console.ReadLine();
                AfterRead();
                STZ Basic.inputAt
            }
            reply();
            if (C) { return; }
            LDA #(Basic.msgRetype % 256)
            LDY #(Basic.msgRetype / 256)
            Console.String();
            Console.NewLine();
            LDA #0xFF
            STA Basic.inputAt
        }
    }

    // Reads [blanks][+ or -]digits[blanks] then ',' or the end, from inBuf at Basic.inputAt.
    // Output: C set with Basic.opA, Basic.inputAt the next reply (0xFF: none); C clear: not one
    reply()
    {
        STZ Basic.sign
        skipBlanks();
        CMP #'-'
        if (Z)
        {
            LDA #0x80
            STA Basic.sign
            INC Basic.inputAt
        }
        else
        {
            CMP #'+'
            if (Z) { INC Basic.inputAt }
        }
        STZ Basic.opAL
        STZ Basic.opAH
        STZ Basic.temp2                     // digits
        loop
        {
            replyChar();
            CMP #'0'
            if (NC) { break; }
            CMP #('9' + 1)
            if (C) { break; }
            AND #0x0F
            PHA
            ASL Basic.opAL                  // a * 10 + digit, under 32768
            ROL Basic.opAH                  // a * 2
            LDA Basic.opAL
            STA Basic.opBL
            LDA Basic.opAH
            STA Basic.opBH
            ASL Basic.opAL                  // a * 8
            ROL Basic.opAH
            ASL Basic.opAL
            ROL Basic.opAH
            if (C) { PLA CLC return; }
            CLC
            LDA Basic.opAL
            ADC Basic.opBL
            STA Basic.opAL
            LDA Basic.opAH
            ADC Basic.opBH
            STA Basic.opAH
            if (C) { PLA CLC return; }
            PLA
            CLC
            ADC Basic.opAL
            STA Basic.opAL
            LDA Basic.opAH
            ADC #0
            STA Basic.opAH
            if (MI) { CLC return; }
            INC Basic.temp2
            INC Basic.inputAt
        }
        LDA Basic.temp2
        if (Z) { CLC return; }
        skipBlanks();
        if (Z)
        {
            LDA #0xFF                       // the line is used up
            STA Basic.inputAt
        }
        else
        {
            CMP #','
            if (NZ) { CLC return; }
            INC Basic.inputAt
        }
        LDA Basic.sign
        if (MI)
        {
            SEC
            LDA #0
            SBC Basic.opAL
            STA Basic.opAL
            LDA #0
            SBC Basic.opAH
            STA Basic.opAH
        }
        SEC
    }

    // Output: A = the reply's character at inputAt, 0 past the end (Z then)
    replyChar()
    {
        LDY Basic.inputAt
        CPY Basic.inLen
        if (C)
        {
            LDA #0
            return;
        }
        LDA [Basic.inBuf], Y
    }

    skipBlanks()
    {
        loop
        {
            replyChar();
            CMP #' '
            if (NZ) { break; }
            INC Basic.inputAt
        }
        CMP #0
    }

    // After the line reader, for INPUT: Ctrl+C stops the run (CON comes back to the INPUT),
    // and Ctrl+D is only an empty line.
    AfterRead()
    {
        LDA Basic.flags
        AND #(~Basic.Flags.Exit & 0xFF)
        STA Basic.flags
        AND # Basic.Flags.Break
        if (NZ) { stopped(); }
    }

    rangeError()
    {
        LDA #(Basic.msgRangeE % 256)
        LDY #(Basic.msgRangeE / 256)
        Console.Error();
    }

    // DIM item [, item]...
    dim()
    {
        loop
        {
            Vars.Dim();
            LDY Basic.tp
            LDA [Basic.lp], Y
            CMP # Basic.Token.Comma
            if (NZ) { break; }
            INC Basic.tp
        }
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
                Strings.Print();
                continue;
            }
            if (MI)
            {
                Vars.Kind();
                CMP #('$' | 0x80)
                if (Z)
                {
                    Strings.Print();
                    continue;
                }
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

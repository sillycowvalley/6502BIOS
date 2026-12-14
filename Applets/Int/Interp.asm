unit Interp
{
    // The run loop: statements of the typed line, or of the program from a line on.
    // Basic.lp is the record and Basic.tp the offset of the next token in it.

    // Runs the typed line (Basic.tokBuf).
    Immediate()
    {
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
        LDA Basic.lomemL
        STA Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        LDA Basic.flags
        ORA # Basic.Flags.Running
        STA Basic.flags
        startLine();
        Execute();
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
                    startLine();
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
                    Store.List();
                }
                case Basic.Token.Run:
                {
                    LDA Basic.lomemL
                    STA Basic.varEndL
                    LDA Basic.lomemH
                    STA Basic.varEndH
                    LDA Basic.ppL
                    STA Basic.lpL
                    LDA Basic.ppH
                    STA Basic.lpH
                    LDA Basic.flags
                    ORA # Basic.Flags.Running
                    STA Basic.flags
                    startLine();
                }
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

    // Starts the record at Basic.lp: *** NO END ERR at HIMEM.
    startLine()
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
    }

    // Ctrl+C: "STOPPED AT <line>" (or "STOPPED" for the typed line), then back to the prompt.
    stopped()
    {
        Serial.IsBreak();                   // clears it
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

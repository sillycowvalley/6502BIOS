unit Tasks
{
    // The statements of tasks and pins: start, wait, yield (VMOverview.md, Tasks) and pin. A
    // task is compiled as a function with no frame: its variables (and its loops' hidden ones)
    // are in its own bytes of the globals page, so between its statements it has nothing on the
    // stack, and it may wait there. Its body ends with STOP.

    const byte MaxTasks = 7;          // and main: vm runs 8 at once

    // A = the tasks defined (not the one being compiled)
    Count()
    {
        STZ CntH
        LDA FCount
        STA CntL
        loop
        {
            LDA CntL
            if (Z) { break; }
            DEC CntL
            LDA CntL
            LDX # FTab
            Names.Point();
            LDY # Field.Task
            LDA [Rec], Y
            if (NZ) { INC CntH }
        }
        LDA CntH
    }

    // "start name": START the task
    Start()
    {
        Lexer.Next();
        Lexer.NameToken();
        Names.Lookup();
        if (NC) { Compile.Unknown(); }
        LDA Kind
        CMP # Found.Function
        if (Z)
        {
            LDY # Field.Task
            LDA [Rec], Y
            if (NZ)
            {
                LDA FnIdx
                ASL A
                CLC
                ADC #4
                TAX
                LDA # OpCode.START
                Emit2();
                Lexer.Next();
                return;
            }
        }
        LDA #(MsgNotTask % 256)
        LDY #(MsgNotTask / 256)
        ErrorName();
    }

    // "wait N ms", "wait key", "wait pin P = L": only in a task
    Wait()
    {
        taskOnly();
        Lexer.Next();
        LDA TokKw
        CMP # Kw.Key
        if (Z)
        {
            LDA # OpCode.WAITKEY
            EmitByte();
            Lexer.Next();
            return;
        }
        CMP # Kw.Pin
        if (Z)
        {
            Lexer.Next();
            number();
            PHA
            LDA #'='
            Lexer.Expect();
            number();
            TAY
            PLX
            LDA # OpCode.WAITPIN
            Emit2();
            TYA
            EmitByte();
            return;
        }
        LDA #2
        STA Ctx
        Expression();
        LDA #2
        Push();
        LDA TokKw
        CMP # Kw.Ms
        if (NZ) { ErrorSyntax(); }
        LDA # OpCode.WAITMS
        EmitByte();
        Lexer.Next();
    }

    // A = a number token under 256 (a pin or a level), then the next token
    number()
    {
        LDA TokType
        CMP # Token.Number
        if (NZ) { ErrorSyntax(); }
        LDA TokValH
        if (NZ) { ErrorSyntax(); }
        LDA TokValL
        PHA
        Lexer.Next();
        PLA
    }

    // "yield": only in a task
    Yield()
    {
        taskOnly();
        LDA # OpCode.YIELD
        EmitByte();
        Lexer.Next();
    }

    taskOnly()
    {
        LDA IsTask
        if (Z)
        {
            LDA #(MsgTaskOnly % 256)
            LDY #(MsgTaskOnly / 256)
            Error();
        }
    }

    // "pin P out", "pin P in" (PinMode), "pin P := e" (PinWrite): A the pin, Y the mode or level
    Pin()
    {
        Lexer.Next();
        LDA #1
        STA Ctx
        Expression();
        LDA #1
        Push();
        LDA TokKw
        CMP # Kw.Out
        if (Z)
        {
            LDA # OpCode.PUSHB1
            LDX # SysCall.PinMode
            pinCall();
            return;
        }
        CMP # Kw.In
        if (Z)
        {
            LDA # OpCode.PUSHB0
            LDX # SysCall.PinMode
            pinCall();
            return;
        }
        LDA # Token.Assign
        CMP TokType
        if (NZ) { ErrorSyntax(); }
        Lexer.Next();
        Expression();
        LDA #1
        Push();
        LDA #0                        // nothing more to push
        LDX # SysCall.PinWrite
        pinCall();
    }

    // Pushes A (an instruction, 0 for none), then POPY, POPA, SYSCALL X; the next token
    pinCall()
    {
        PHX
        CMP #0
        if (NZ)
        {
            EmitByte();
            Lexer.Next();
        }
        LDA # OpCode.POPY
        EmitByte();
        LDA # OpCode.POPA
        EmitByte();
        LDA # OpCode.SYSCALL
        PLX
        Emit2();
    }
}

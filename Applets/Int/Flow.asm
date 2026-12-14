unit Flow
{
    // The statements that move the run: GOTO, GOSUB, RETURN, POP, IF, FOR, NEXT, CON, TRACE.
    // A place in a program is a record (Basic.lp), a token in it (Basic.tp) and whether it is
    // the program or the typed line (Flags.Running).

    // GOTO expression: *** BAD BRANCH ERR if there is no such line. From the prompt it runs
    // the program from there, keeping the variables.
    Goto()
    {
        Eval.Expression();
        jumpToLine();
    }

    // GOSUB expression: as GOTO, keeping the place after it for RETURN (16 deep).
    Gosub()
    {
        Eval.Expression();
        LDA Basic.gosubSp
        CMP # Basic.maxGosubs
        if (C)
        {
            LDA #(Basic.msgGosubs % 256)
            LDY #(Basic.msgGosubs / 256)
            Console.Error();
        }
        gosubFrame();
        INC Basic.gosubSp
        savePlace();
        jumpToLine();
    }

    // RETURN: back to after the last GOSUB. *** BAD RETURN ERR if there is none.
    Return()
    {
        popGosub();
        restorePlace();
        landed();
    }

    // POP: forgets the last GOSUB, so its RETURN will not come back to it.
    Pop()
    {
        popGosub();
    }

    // IF expression THEN ...: when it is 0, the rest of the statement after THEN is skipped
    // (only that statement: a ':' after it ends the IF).
    If()
    {
        Eval.Expression();
        LDY Basic.tp
        LDA [Basic.lp], Y
        INC Basic.tp
        PHA
        LDA Basic.opAL
        ORA Basic.opAH
        if (Z)
        {
            PLA
            skipStatement();
            return;
        }
        PLA
        CMP # Basic.Token.ThenLine
        if (Z) { Goto(); }
    }

    // FOR name = start TO limit [STEP step]: opens a loop (16 deep). The body always runs once.
    For()
    {
        Vars.Find();
        INC Basic.tp                        // '='
        LDA Basic.vpL                       // keep the variable while the expressions run
        PHA
        LDA Basic.vpH
        PHA
        Eval.Expression();
        PLA
        STA Basic.letPtrH
        PLA
        STA Basic.letPtrL
        LDA Basic.opAL                      // the start
        STA [Basic.letPtr]
        LDY #1
        LDA Basic.opAH
        STA [Basic.letPtr], Y
        LDA Basic.letPtrL
        PHA
        LDA Basic.letPtrH
        PHA
        INC Basic.tp                        // TO
        Eval.Expression();
        LDA Basic.opAL
        STA Basic.forLimitL
        LDA Basic.opAH
        STA Basic.forLimitH
        LDA #1                              // STEP 1 unless one is given
        STA Basic.opAL
        STZ Basic.opAH
        LDY Basic.tp
        LDA [Basic.lp], Y
        CMP # Basic.Token.Step
        if (Z)
        {
            INC Basic.tp
            LDA Basic.forLimitL
            PHA
            LDA Basic.forLimitH
            PHA
            Eval.Expression();
            PLA
            STA Basic.forLimitH
            PLA
            STA Basic.forLimitL
        }
        LDA Basic.forSp
        CMP # Basic.maxFors
        if (C)
        {
            LDA #(Basic.msgFors % 256)
            LDY #(Basic.msgFors / 256)
            Console.Error();
        }
        INC Basic.forSp
        forFrame();
        PLA                                 // the variable
        LDY #1
        STA [Basic.fp], Y
        PLA
        STA [Basic.fp]
        INY
        LDA Basic.forLimitL
        STA [Basic.fp], Y
        INY
        LDA Basic.forLimitH
        STA [Basic.fp], Y
        INY
        LDA Basic.opAL                      // the step
        STA [Basic.fp], Y
        INY
        LDA Basic.opAH
        STA [Basic.fp], Y
        LDA Basic.fpL                       // the place: frame + 6
        CLC
        ADC #6
        STA Basic.fpL
        if (C) { INC Basic.fpH }
        savePlace();
    }

    // NEXT name: adds the step to the variable of the innermost loop for it (loops opened
    // inside that one are forgotten) and goes round again while it has not passed the limit.
    // *** BAD NEXT ERR if there is no loop for it.
    Next()
    {
        Vars.Find();
        loop                                // the frame for this variable
        {
            LDA Basic.forSp
            if (Z)
            {
                LDA #(Basic.msgBadNext % 256)
                LDY #(Basic.msgBadNext / 256)
                Console.Error();
            }
            forFrame();
            LDA [Basic.fp]
            CMP Basic.vpL
            if (Z)
            {
                LDY #1
                LDA [Basic.fp], Y
                CMP Basic.vpH
                if (Z) { break; }
            }
            DEC Basic.forSp
        }
        LDA [Basic.vp]                      // value + step, in range
        STA Basic.opAL
        LDY #1
        LDA [Basic.vp], Y
        STA Basic.opAH
        LDY #4
        LDA [Basic.fp], Y
        STA Basic.opBL
        INY
        LDA [Basic.fp], Y
        STA Basic.opBH
        Eval.Add();
        LDA Basic.opAL
        STA [Basic.vp]
        LDY #1
        LDA Basic.opAH
        STA [Basic.vp], Y
        LDY #2                              // the limit
        LDA [Basic.fp], Y
        STA Basic.opBL
        INY
        LDA [Basic.fp], Y
        STA Basic.opBH
        LDY #5
        LDA [Basic.fp], Y
        if (MI)                             // counting down: on while value >= limit
        {
            LDA Basic.opAL
            CMP Basic.opBL
            LDA Basic.opAH
            SBC Basic.opBH
            if (V) { EOR #0x80 }
            if (MI) { DEC Basic.forSp return; } // below: done
        }
        else                                // counting up: on while value <= limit
        {
            LDA Basic.opBL
            CMP Basic.opAL
            LDA Basic.opBH
            SBC Basic.opAH
            if (V) { EOR #0x80 }
            if (MI) { DEC Basic.forSp return; } // above: done
        }
        LDA Basic.fpL                       // round again: the place in the frame
        CLC
        ADC #6
        STA Basic.fpL
        if (C) { INC Basic.fpH }
        restorePlace();
        landed();
    }

    // CON: carries on from where Ctrl+C stopped.
    Con()
    {
        LDA Basic.contValid
        if (Z) { return; }
        LDA Basic.contLpL
        STA Basic.lpL
        LDA Basic.contLpH
        STA Basic.lpH
        LDA Basic.contTp
        STA Basic.tp
        LDA Basic.flags
        AND #(~Basic.Flags.Running & 0xFF)
        ORA Basic.contFlags
        STA Basic.flags
        landed();
    }

    // Ctrl+C stopped the run here: CON can carry on. A typed line is copied to contBuf (the
    // prompt will need tokBuf), and the loops and GOSUBs that come back to it are moved too.
    Stopped()
    {
        LDA Basic.flags
        AND # Basic.Flags.Running
        STA Basic.contFlags
        LDA Basic.tp
        STA Basic.contTp
        LDA Basic.lpL
        STA Basic.contLpL
        LDA Basic.lpH
        STA Basic.contLpH
        LDA #1
        STA Basic.contValid
        LDA Basic.lpL
        CMP Basic.tokBufL
        if (NZ) { return; }
        LDA Basic.lpH
        CMP Basic.tokBufH
        if (NZ) { return; }
        LDY #0                              // the typed line to contBuf
        loop
        {
            LDA [Basic.tokBuf], Y
            STA [Basic.contBuf], Y
            INY
            if (Z) { break; }
        }
        LDA Basic.contBufL
        STA Basic.contLpL
        LDA Basic.contBufH
        STA Basic.contLpH
        LDX Basic.forSp                     // FOR frames: the record at 6
        loop
        {
            CPX #0
            if (Z) { break; }
            DEX
            PHX
            STX Basic.temp
            forFrameAt();
            LDA #6
            moveFrame();
            PLX
        }
        LDX Basic.gosubSp                   // GOSUB frames: the record at 0
        loop
        {
            CPX #0
            if (Z) { break; }
            DEX
            PHX
            STX Basic.temp
            gosubFrameAt();
            LDA #0
            moveFrame();
            PLX
        }
    }

    // A frame's record at offset A: tokBuf becomes contBuf.
    moveFrame()
    {
        TAY
        LDA [Basic.fp], Y
        CMP Basic.tokBufL
        if (NZ) { return; }
        INY
        LDA [Basic.fp], Y
        CMP Basic.tokBufH
        if (NZ) { return; }
        LDA Basic.contBufH
        STA [Basic.fp], Y
        DEY
        LDA Basic.contBufL
        STA [Basic.fp], Y
    }

    // A new typed line: the loops and GOSUBs an earlier typed line opened go (with any opened
    // after them), so NEXT K typed after FOR K = 1 TO 2 is *** BAD NEXT ERR.
    ForgetTypedLine()
    {
        LDX #0
        loop
        {
            CPX Basic.forSp
            if (Z) { break; }
            PHX
            STX Basic.temp
            forFrameAt();
            LDA #6
            isTyped();
            PLX
            if (C)
            {
                STX Basic.forSp
                break;
            }
            INX
        }
        LDX #0
        loop
        {
            CPX Basic.gosubSp
            if (Z) { break; }
            PHX
            STX Basic.temp
            gosubFrameAt();
            LDA #0
            isTyped();
            PLX
            if (C)
            {
                STX Basic.gosubSp
                break;
            }
            INX
        }
    }

    // Output: C set if the frame's record at offset A is tokBuf
    isTyped()
    {
        TAY
        LDA [Basic.fp], Y
        CMP Basic.tokBufL
        if (NZ) { CLC return; }
        INY
        LDA [Basic.fp], Y
        CMP Basic.tokBufH
        if (NZ) { CLC return; }
        SEC
    }

    // Empties the branch cache: the program changed.
    ForgetBranches()
    {
        LDX #15
        LDA #0xFF
        loop
        {
            STA Basic.branchLineH, X
            DEX
            if (MI) { break; }
        }
    }

    // RUN, CLR: no loops, no GOSUBs.
    ClearStacks()
    {
        STZ Basic.forSp
        STZ Basic.gosubSp
    }

    // ---- Places -------------------------------------------------------------------------------

    // Goes to the line numbered Basic.opA, running the program.
    jumpToLine()
    {
        LDA Basic.opAL
        STA Basic.lineNoL
        AND #15                             // the branch cache first
        TAX
        LDA Basic.opAH
        STA Basic.lineNoH
        CMP Basic.branchLineH, X
        if (Z)
        {
            LDA Basic.lineNoL
            CMP Basic.branchLineL, X
            if (Z)
            {
                LDA Basic.branchRecL, X
                STA Basic.lpL
                LDA Basic.branchRecH, X
                STA Basic.lpH
                running();
                return;
            }
        }
        Store.Find();
        if (NC)
        {
            LDA #(Basic.msgBadBranch % 256)
            LDY #(Basic.msgBadBranch / 256)
            Console.Error();
        }
        LDA Basic.lineNoL                   // remember it
        AND #15
        TAX
        LDA Basic.lineNoL
        STA Basic.branchLineL, X
        LDA Basic.lineNoH
        STA Basic.branchLineH, X
        LDA Basic.lpL
        STA Basic.branchRecL, X
        LDA Basic.lpH
        STA Basic.branchRecH, X
        running();
    }

    // The program is running, from the start of the record at Basic.lp.
    running()
    {
        LDA Basic.flags
        ORA # Basic.Flags.Running
        STA Basic.flags
        Interp.StartLine();
    }

    // Writes the place (lp, tp, Flags.Running) at Basic.fp.
    savePlace()
    {
        LDA Basic.lpL
        STA [Basic.fp]
        LDY #1
        LDA Basic.lpH
        STA [Basic.fp], Y
        INY
        LDA Basic.tp
        STA [Basic.fp], Y
        INY
        LDA Basic.flags
        AND # Basic.Flags.Running
        STA [Basic.fp], Y
    }

    // Goes to the place at Basic.fp.
    restorePlace()
    {
        LDA [Basic.fp]
        STA Basic.lpL
        LDY #1
        LDA [Basic.fp], Y
        STA Basic.lpH
        INY
        LDA [Basic.fp], Y
        STA Basic.tp
        INY
        LDA Basic.flags
        AND #(~Basic.Flags.Running & 0xFF)
        ORA [Basic.fp], Y
        STA Basic.flags
    }

    // Arrived somewhere in a program line: TRACE shows its number.
    landed()
    {
        LDA Basic.flags
        AND # Basic.Flags.Running
        if (Z) { return; }
        LDY #1
        LDA [Basic.lp], Y
        STA Basic.curLineL
        INY
        LDA [Basic.lp], Y
        STA Basic.curLineH
        Interp.Trace();
    }

    popGosub()
    {
        LDA Basic.gosubSp
        if (Z)
        {
            LDA #(Basic.msgBadReturn % 256)
            LDY #(Basic.msgBadReturn / 256)
            Console.Error();
        }
        DEC Basic.gosubSp
        gosubFrame();
    }

    // Basic.fp = the GOSUB frame at gosubSp (the next free one; popGosub: the top one).
    gosubFrame()
    {
        LDA Basic.gosubSp
        STA Basic.temp
        gosubFrameAt();
    }

    // Basic.fp = GOSUB frame number Basic.temp: gosubBase + 4 * temp.
    gosubFrameAt()
    {
        LDA Basic.temp
        ASL A
        ASL A
        CLC
        ADC Basic.gosubBaseL
        STA Basic.fpL
        LDA Basic.gosubBaseH
        ADC #0
        STA Basic.fpH
    }

    // Basic.fp = the FOR frame on top (forSp - 1); For: before forSp moves, the next one.
    forFrame()
    {
        LDA Basic.forSp
        DEC A
        STA Basic.temp
        forFrameAt();
    }

    // Basic.fp = FOR frame number Basic.temp: forBase + 10 * temp.
    forFrameAt()
    {
        LDA Basic.temp
        ASL A                               // 2 t
        STA Basic.fpL
        ASL A
        ASL A                               // 8 t
        CLC
        ADC Basic.fpL
        CLC
        ADC Basic.forBaseL
        STA Basic.fpL
        LDA Basic.forBaseH
        ADC #0
        STA Basic.fpH
    }

    // Skips the rest of the statement (IF's when it is 0): to the next ':' or the end.
    skipStatement()
    {
        loop
        {
            LDY Basic.tp
            LDA [Basic.lp], Y
            CMP # Basic.Token.EOL
            if (Z) { return; }
            CMP # Basic.Token.Colon
            if (Z) { return; }
            INC Basic.tp
            CMP # Basic.Token.Num
            if (Z)
            {
                INC Basic.tp
                INC Basic.tp
            }
        }
    }
}

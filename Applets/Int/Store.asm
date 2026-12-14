unit Store
{
    // The program store, as Integer BASIC kept it: one block of line records growing down
    // from HIMEM to PP, in line-number order by position, with no links. Entering a line is a
    // memory move. Records are [length][line low][line high][tokens][EOL].

    // Empties the program and forgets the variables.
    New()
    {
        STZ Basic.contValid
        Flow.ClearStacks();
        LDA Basic.himemL
        STA Basic.ppL
        LDA Basic.himemH
        STA Basic.ppH
        LDA Basic.lomemL
        STA Basic.varEndL
        LDA Basic.lomemH
        STA Basic.varEndH
    }

    // Finds the line Basic.lineNo.
    // Output: C set: found at Basic.lp; C clear: Basic.lp = where it would go (the first
    //         record with a higher number, or HIMEM)
    Find()
    {
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        loop
        {
            LDA Basic.lpL
            CMP Basic.himemL
            if (Z)
            {
                LDA Basic.lpH
                CMP Basic.himemH
                if (Z) { CLC return; }      // the end
            }
            LDY #2
            LDA [Basic.lp], Y
            CMP Basic.lineNoH
            if (C)
            {
                if (NZ) { CLC return; }     // higher
                DEY
                LDA [Basic.lp], Y
                CMP Basic.lineNoL
                if (Z) { SEC return; }
                if (C) { CLC return; }      // higher
            }
            Next();
        }
    }

    // Moves Basic.lp to the next record.
    Next()
    {
        LDA [Basic.lp]
        CLC
        ADC Basic.lpL
        STA Basic.lpL
        if (C) { INC Basic.lpH }
    }

    // True when Basic.lp is HIMEM: past the last line.
    // Output: Z set at the end
    AtEnd()
    {
        LDA Basic.lpL
        CMP Basic.himemL
        if (Z)
        {
            LDA Basic.lpH
            CMP Basic.himemH
        }
    }

    // Enters the typed line (Basic.tokBuf, numbered): a line number alone deletes that line,
    // otherwise the line replaces one of the same number or is inserted in order.
    // *** MEM FULL ERR (and nothing changed) if it does not fit.
    Enter()
    {
        LDA Basic.contLpL                   // a changed program: CON cannot carry on in it
        CMP Basic.contBufL
        if (NZ) { STZ Basic.contValid }
        LDA Basic.contLpH
        CMP Basic.contBufH
        if (NZ) { STZ Basic.contValid }
        LDA [Basic.tokBuf]
        CMP #4
        if (Z)                              // the number alone
        {
            Find();
            if (C) { deleteAt(); }
            return;
        }
        SEC                                 // room = PP - VAREND
        LDA Basic.ppL
        SBC Basic.varEndL
        STA Basic.countL
        LDA Basic.ppH
        SBC Basic.varEndH
        STA Basic.countH
        Find();
        if (C)                              // + the line it replaces
        {
            LDA [Basic.lp]
            CLC
            ADC Basic.countL
            STA Basic.countL
            if (C) { INC Basic.countH }
        }
        LDA Basic.countH
        if (Z)
        {
            LDA Basic.countL
            CMP [Basic.tokBuf]
            if (NC) { Console.MemFullError(); }
        }
        Find();
        if (C)
        {
            deleteAt();
            Find();
        }
        insertAt();
    }

    // Deletes the record at Basic.lp: the records below it move up over it.
    deleteAt()
    {
        LDA [Basic.lp]
        STA Basic.recLen
        LDA Basic.ppL                       // src = PP, count = lp - PP
        STA Basic.srcL
        LDA Basic.ppH
        STA Basic.srcH
        SEC
        LDA Basic.lpL
        SBC Basic.ppL
        STA Basic.countL
        LDA Basic.lpH
        SBC Basic.ppH
        STA Basic.countH
        CLC                                 // dst = PP + length, the new PP
        LDA Basic.ppL
        ADC Basic.recLen
        STA Basic.dstL
        STA Basic.ppL
        LDA Basic.ppH
        ADC #0
        STA Basic.dstH
        STA Basic.ppH
        moveUp();
    }

    // Inserts the typed line's record before Basic.lp: the records below move down.
    insertAt()
    {
        LDA [Basic.tokBuf]
        STA Basic.recLen
        LDA Basic.ppL                       // src = PP, count = lp - PP
        STA Basic.srcL
        LDA Basic.ppH
        STA Basic.srcH
        SEC
        LDA Basic.lpL
        SBC Basic.ppL
        STA Basic.countL
        LDA Basic.lpH
        SBC Basic.ppH
        STA Basic.countH
        SEC                                 // dst = PP - length, the new PP
        LDA Basic.ppL
        SBC Basic.recLen
        STA Basic.dstL
        STA Basic.ppL
        LDA Basic.ppH
        SBC #0
        STA Basic.dstH
        STA Basic.ppH
        moveDown();
        SEC                                 // the record goes at lp - length
        LDA Basic.lpL
        SBC Basic.recLen
        STA Basic.dstL
        LDA Basic.lpH
        SBC #0
        STA Basic.dstH
        LDA Basic.tokBufL
        STA Basic.srcL
        LDA Basic.tokBufH
        STA Basic.srcH
        LDA Basic.recLen
        STA Basic.countL
        STZ Basic.countH
        moveDown();
    }

    // Copies count bytes from src to dst, lowest first (safe when dst is below src).
    moveDown()
    {
        LDX Basic.countH
        loop
        {
            CPX #0
            if (Z) { break; }
            LDY #0
            loop
            {
                LDA [Basic.src], Y
                STA [Basic.dst], Y
                INY
                if (Z) { break; }
            }
            INC Basic.srcH
            INC Basic.dstH
            DEX
        }
        LDY #0
        loop
        {
            CPY Basic.countL
            if (Z) { break; }
            LDA [Basic.src], Y
            STA [Basic.dst], Y
            INY
        }
    }

    // Copies count bytes from src to dst, highest first (safe when dst is above src).
    moveUp()
    {
        CLC
        LDA Basic.srcH
        ADC Basic.countH
        STA Basic.srcH
        CLC
        LDA Basic.dstH
        ADC Basic.countH
        STA Basic.dstH
        LDY Basic.countL
        loop                                // the part page first
        {
            CPY #0
            if (Z) { break; }
            DEY
            LDA [Basic.src], Y
            STA [Basic.dst], Y
        }
        LDX Basic.countH
        loop                                // then whole pages, downwards
        {
            CPX #0
            if (Z) { break; }
            DEC Basic.srcH
            DEC Basic.dstH
            LDY #0xFF
            loop
            {
                LDA [Basic.src], Y
                STA [Basic.dst], Y
                TYA
                if (Z) { break; }
                DEY
            }
            DEX
        }
    }

    // ---- LIST --------------------------------------------------------------------------------

    // Lists the program: to the console, or to the file SAVE is writing. Ctrl+C stops a
    // listing on the console.
    List()
    {
        LDA Basic.lpL                       // the running record and token: LIST is a statement
        PHA
        LDA Basic.lpH
        PHA
        LDA Basic.tp
        PHA
        list();
        PLA
        STA Basic.tp
        PLA
        STA Basic.lpH
        PLA
        STA Basic.lpL
    }

    list()
    {
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        loop
        {
            AtEnd();
            if (Z) { break; }
            LDY #1                          // below the range: on; above it: done
            LDA [Basic.lp], Y
            CMP Basic.listFromL
            INY
            LDA [Basic.lp], Y
            SBC Basic.listFromH
            if (NC)
            {
                Next();
                continue;
            }
            LDA Basic.listToL
            DEY
            CMP [Basic.lp], Y
            LDA Basic.listToH
            INY
            SBC [Basic.lp], Y
            if (NC) { break; }
            ListLine();
            Next();
            LDA Basic.flags
            AND # Basic.Flags.ToFile
            if (Z)
            {
                if (BBS0, ZP.FLAGS)
                {
                    Serial.IsBreak();       // clears it
                    break;
                }
            }
        }
    }

    // Lists the record at Basic.lp: the number right-aligned in five columns, then the
    // tokens. A keyword has a blank before it if it starts with a letter and after it if it
    // ends with one; there is never a blank at the end of the line.
    ListLine()
    {
        LDY #1
        LDA [Basic.lp], Y
        STA Basic.numL
        INY
        LDA [Basic.lp], Y
        STA Basic.numH
        Console.PaddedNumber();
        LDA #1
        STA Basic.pending
        STZ Basic.afterColon
        LDA #3
        STA Basic.tp
        loop
        {
            LDY Basic.tp
            LDA [Basic.lp], Y
            INC Basic.tp
            CMP # Basic.Token.EOL
            if (Z) { break; }
            if (MI)                         // a character
            {
                PHA
                flushPending();
                PLA
                AND #0x7F
                Console.Char();
                continue;
            }
            CMP # Basic.Token.Colon
            if (Z)
            {
                STZ Basic.pending
                LDA #':'
                Console.Char();
                LDA #1
                STA Basic.afterColon
                continue;
            }
            CMP # Basic.Token.Num
            if (Z)
            {
                flushPending();
                LDY Basic.tp
                LDA [Basic.lp], Y
                STA Basic.numL
                INY
                LDA [Basic.lp], Y
                STA Basic.numH
                INC Basic.tp
                INC Basic.tp
                Console.Number();
                continue;
            }
            listKeyword();
        }
        Console.NewLine();
    }

    flushPending()
    {
        STZ Basic.afterColon
        LDA Basic.pending
        if (NZ)
        {
            STZ Basic.pending
            Console.Space();
        }
    }

    // Input: A = a keyword's token
    listKeyword()
    {
        STA Basic.temp
        LDX #0
        loop                                // find its entry
        {
            LDA Basic.Keywords, X
            if (Z)
            {
                LDA #'?'                    // not a keyword: never in a record
                Console.Char();
                return;
            }
            CMP Basic.temp
            if (Z) { break; }
            LDA Basic.Keywords + 1, X
            AND # Basic.KeywordLength
            CLC
            ADC #2
            STA Basic.recLen
            TXA
            CLC
            ADC Basic.recLen
            TAX
        }
        LDA Basic.Keywords + 1, X
        AND # Basic.KeywordLength
        STA Basic.recLen
        INX
        INX
        LDA Basic.Keywords, X
        Tokens.IsLetter();
        if (C)                              // starts with a letter: a blank before it,
        {
            LDA Basic.afterColon            // unless it follows a ':'
            if (Z)
            {
                LDA #1
                STA Basic.pending
            }
        }
        flushPending();
        loop
        {
            LDA Basic.Keywords, X
            Console.Char();
            INX
            DEC Basic.recLen
            if (Z) { break; }
        }
        DEX
        LDA Basic.Keywords, X
        Tokens.IsLetter();
        if (C)                              // ends with a letter: a blank after it
        {
            LDA #1
            STA Basic.pending
        }
    }
}

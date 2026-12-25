unit Store
{
    // The program store, as Integer BASIC kept it: one block of line records at the top of the
    // workspace, in line-number order by position, with no links. Entering a line is a memory
    // move. The names of the variables lie just below the first line and move with it.

    // Empties the program, and forgets the variables and their names.
    New()
    {
        STZ Basic.names
        end();
        STA Basic.npH
        STX Basic.npL
        changed();
        Vars.Clear();
    }

    // Puts the record that ends the program at HIMEM: the program is empty.
    // Output: Basic.pp and X (low), A (high) = the record
    end()
    {
        SEC
        LDA Basic.himemL
        SBC #4
        STA Basic.ppL
        TAX
        LDA Basic.himemH
        SBC #0
        STA Basic.ppH
        PHA
        LDY #3
        loop
        {
            LDA lastRecord, Y
            STA [Basic.pp], Y
            DEY
            if (MI) { break; }
        }
        PLA
    }

    const byte[] lastRecord = { 0, 0xFF, 0xFF, Basic.Token.NoEnd };

    // *** MEM FULL ERR unless there are 256 bytes between the variables and the names: room for
    // any line, or any name.
    Room()
    {
        SEC
        LDA Basic.npH
        SBC Basic.varEndH
        CMP #2
        if (NC) { Console.MemFullError(); }
    }

    // Finds the line Basic.lineNo.
    // Output: C set: found at Basic.lp; C clear: Basic.lp = where it would go (the first record
    //         with a higher number, or the last record). Munts: Y
    Find()
    {
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        loop
        {
            LDY #1
            LDA [Basic.lp], Y
            CMP Basic.lineNoL
            INY
            LDA [Basic.lp], Y
            SBC Basic.lineNoH
            if (C) { break; }
            Step();
        }
        LDA [Basic.lp]
        CMP #1
        if (NC) { return; }                 // the last record
        LDA Basic.lineNoL                   // not lower: the same when it is not higher
        DEY
        CMP [Basic.lp], Y
        LDA Basic.lineNoH
        INY
        SBC [Basic.lp], Y
    }

    // Moves Basic.lp to the next record.
    Step()
    {
        LDA [Basic.lp]
        CLC
        ADC Basic.lpL
        STA Basic.lpL
        if (C) { INC Basic.lpH }
    }

    // The program changes: the line cache empties, and CON cannot carry on in it.
    changed()
    {
        LDX #0
        loop
        {
            STZ Basic.LineCacheH, X
            INX
            if (Z) { break; }
        }
        LDA Basic.contLpH
        CMP #(Basic.Top / 256)
        if (NC) { STZ Basic.contLpH }
    }

    // Enters the line tokenized as Basic.lineNo: a number alone deletes that line, otherwise the
    // line replaces one of the same number or goes in in order. *** MEM FULL ERR (and nothing
    // changed) if it does not fit.
    Enter()
    {
        LDA Basic.tokLen
        CMP #4
        if (NZ) { Room(); }
        SMB7 Basic.lineNoH
        Find();
        if (C) { Delete(); }
        changed();
        LDA Basic.tokLen
        CMP #4
        if (Z) { return; }
        STA [Basic.tok]                     // the record's length and number
        LDY #1
        LDX Basic.lineNoL
        TXA
        STA [Basic.tok], Y
        INY
        LDA Basic.lineNoH
        STA [Basic.tok], Y
        SEC                                 // what is below moves down
        LDA #0
        SBC Basic.tokLen
        LDX #0xFF
        move();
        CLC                                 // and the record goes there
        LDA Basic.lpL
        ADC Basic.distL
        STA Basic.lpL
        LDA Basic.lpH
        ADC Basic.distH
        STA Basic.lpH
        LDY Basic.tokLen
        loop
        {
            DEY
            LDA [Basic.tok], Y
            STA [Basic.lp], Y
            TYA
            if (Z) { break; }
        }
    }

    // Deletes the line at Basic.lp: what is below it moves up over it. Output: Basic.lp = the
    // line after it
    Delete()
    {
        LDA [Basic.lp]
        PHA
        LDX #0
        move();
        changed();
        PLA
        CLC
        ADC Basic.lpL
        STA Basic.lpL
        if (C) { INC Basic.lpH }
    }

    // Moves the names and the lines below Basic.lp by a distance up or down, with NP and PP.
    // Input: A = the distance's low byte, X = its high byte (0xFF: down)
    move()
    {
        STA Basic.distL
        STX Basic.distH
        STZ Basic.srcL                      // src = a page, Y = the place in it
        CLC                                 // dst = src + distance
        STA Basic.dstL
        TXA
        if (MI)                             // down: lowest first
        {
            ADC Basic.npH
            STA Basic.dstH
            LDA Basic.npH
            STA Basic.srcH
            LDY Basic.npL
            loop
            {
                CPY Basic.lpL
                if (Z)
                {
                    LDA Basic.srcH
                    CMP Basic.lpH
                    if (Z) { break; }
                }
                LDA [Basic.src], Y
                STA [Basic.dst], Y
                INY
                if (Z)
                {
                    INC Basic.srcH
                    INC Basic.dstH
                }
            }
        }
        else                                // up: highest first
        {
            ADC Basic.lpH
            STA Basic.dstH
            LDA Basic.lpH
            STA Basic.srcH
            LDY Basic.lpL
            loop
            {
                CPY Basic.npL
                if (Z)
                {
                    LDA Basic.srcH
                    CMP Basic.npH
                    if (Z) { break; }
                }
                TYA
                if (Z)
                {
                    DEC Basic.srcH
                    DEC Basic.dstH
                }
                DEY
                LDA [Basic.src], Y
                STA [Basic.dst], Y
            }
        }
        LDX #(Basic.np - Basic.pp)          // NP and PP move too
        loop
        {
            CLC
            LDA Basic.ppL, X
            ADC Basic.distL
            STA Basic.ppL, X
            LDA Basic.ppH, X
            ADC Basic.distH
            STA Basic.ppH, X
            TXA
            if (Z) { break; }
            LDX #0
        }
    }

    NewStatement()
    {
        New();
        Interp.Ready();
    }

    // HIMEM: address: the program's end. The program is emptied; the variables stay. *** MEM
    // FULL ERR past the workspace's top, or where the names would come down to the variables.
    Himem()
    {
        Eval.Expression();
        LDA #(Basic.Top % 256)              // top >= address
        CMP Basic.opAL
        LDA #(Basic.Top / 256)
        SBC Basic.opAH
        if (NC) { Console.MemFullError(); }
        LDA Basic.opAL                      // PP will be address - 4
        SBC #4
        TAX
        LDA Basic.opAH
        SBC #0
        if (NC) { Console.MemFullError(); }
        PHA
        TXA                                 // how far the names move
        SEC
        SBC Basic.ppL
        STA Basic.distL
        PLA
        SBC Basic.ppH
        TAX
        if (NC)                             // down: is there room?
        {
            LDA Basic.npL
            ADC Basic.distL
            TXA
            ADC Basic.npH
            if (NC) { Console.MemFullError(); }
            SBC Basic.varEndH
            CMP #1
            if (NC) { Console.MemFullError(); }
        }
        LDA Basic.opAL
        STA Basic.himemL
        LDA Basic.opAH
        STA Basic.himemH
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
        LDA Basic.distL
        move();
        end();
        changed();
        Interp.Ready();
    }

    // LOMEM: address: the variables' start. The variables are forgotten. *** MEM FULL ERR
    // below the workspace's bottom, or at or above the names.
    Lomem()
    {
        Eval.Expression();
        LDA Basic.opAL                      // address >= bottom
        CMP Basic.claimL
        LDA Basic.opAH
        SBC Basic.claimH
        if (NC) { Console.MemFullError(); }
        LDA Basic.opAL                      // address < NP
        CMP Basic.npL
        LDA Basic.opAH
        SBC Basic.npH
        if (C) { Console.MemFullError(); }
        LDA Basic.opAL                      // arrays and strings are at even addresses
        ADC #1
        AND #0xFE
        STA Basic.lomemL
        LDA Basic.opAH
        ADC #0
        STA Basic.lomemH
        Vars.Clear();
        Interp.Ready();
    }

    // ---- LIST --------------------------------------------------------------------------------

    // LIST's and DEL's lines: n, or n,m. Output: Basic.lineNo, Basic.lastNo
    Range()
    {
        Eval.Expression();
        first();
        CPX # Basic.Token.Comma
        if (NZ) { return; }
        INY
        Eval.Expression();
        last();
    }

    // Basic.lineNo and Basic.lastNo = Basic.opA
    first()
    {
        LDA Basic.opAL
        STA Basic.lineNoL
        LDA Basic.opAH
        ORA #0x80
        STA Basic.lineNoH
        last();
    }

    last()
    {
        LDA Basic.opAL
        STA Basic.lastNoL
        LDA Basic.opAH
        ORA #0x80
        STA Basic.lastNoH
    }

    // Output: C set if Basic.lp is a line, and not after Basic.lastNo
    InRange()
    {
        LDA [Basic.lp]
        CMP #1
        if (NC) { return; }
        LDA Basic.lastNoL
        LDY #1
        CMP [Basic.lp], Y
        LDA Basic.lastNoH
        INY
        SBC [Basic.lp], Y
    }

    // LIST, LIST n (that line), LIST n,m (n to m)
    ListStatement()
    {
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma             // the statement's end?
        if (NC) { ListAll(); return; }
        Range();
        List();
    }

    ListAll()
    {
        STZ Basic.lineNoL
        STZ Basic.lineNoH
        LDA #0xFF
        STA Basic.lastNoL
        STA Basic.lastNoH
        List();
    }

    // Lists the lines from Basic.lineNo to Basic.lastNo: to the console, or to the file SAVE is
    // writing. Ctrl+C stops a listing on the console. Preserves: Basic.lp, Y
    List()
    {
        LDA #0
        each();
    }

    // DEL n [, m]: deletes line n, or lines n to m. A program that does it stops there.
    Del()
    {
        Range();
        LDA #1
        each();
        LDA Basic.lpH
        CMP #(Basic.Top / 256)
        if (NC) { Interp.Ready(); }
    }

    // Lists (A = 0) or deletes (A = 1) those lines.
    each()
    {
        STA Basic.quote
        PHY
        LDA Basic.lpL                       // the running line: LIST is a statement
        PHA
        LDA Basic.lpH
        PHA
        Find();
        loop
        {
            InRange();
            if (NC) { break; }
            LDA Basic.quote
            if (NZ) { Delete(); continue; }
            line();
            Step();
            if (BBS0, Basic.flags) { continue; }
            if (BBS0, ZP.FLAGS)
            {
                Serial.IsBreak();           // clears it
                break;
            }
        }
        PLA
        STA Basic.lpH
        PLA
        STA Basic.lpL
        PLY
    }

    // Lists the line at Basic.lp: the number right-aligned in five columns, then the tokens. A
    // word has a blank before it if it starts with a letter (not after a ':') and after it if
    // it ends with one; there is never a blank at the end of the line.
    line()
    {
        LDA #5
        STA Basic.pad
        Console.LineNumber();
        STZ Basic.pad
        LDA #1
        STA Basic.pending
        LDY #3
        loop
        {
            LDA [Basic.lp], Y
            if (Z) { break; }
            INY
            TAX
            if (MI)                         // a variable
            {
                Vars.SeekName();
                blank();
                Console.Rest();
                continue;
            }
            switch (A)
            {
                case Basic.Token.Arr:       // in the name that follows
                case Basic.Token.Str:
                {
                    continue;
                }
                case Basic.Token.Colon:
                {
                    LDA #0x80
                    STA Basic.pending
                    LDA #':'
                    Console.Char();
                }
                case Basic.Token.Num:
                {
                    blank();
                    LDA [Basic.lp], Y
                    TAX
                    INY
                    LDA [Basic.lp], Y
                    INY
                    Console.Number();
                }
                case Basic.Token.Text:
                {
                    blank();
                    text();
                }
                case Basic.Token.Quote:
                {
                    blank();
                    LDA #'"'
                    Console.Char();
                    text();
                    LDA #'"'
                    Console.Char();
                }
                default:
                {
                    word();
                }
            }
        }
        Console.NewLine();
    }

    // Prints word X, with its blanks.
    word()
    {
        Tokens.First();
        Console.Seek();
        PHA
        Tokens.IsLetter();
        if (NC)
        {
            LDA Basic.pending
            if (PL) { LDA #1 STA Basic.pending }
        }
        PLA
        blank();
        Console.Rest();
        AND #0x7F
        Tokens.IsLetter();
        if (NC) { INC Basic.pending }
    }

    // The blank that is owed. Preserves: A
    blank()
    {
        PHA
        LDA Basic.pending
        CMP #1
        if (Z) { Console.Space(); }
        STZ Basic.pending
        PLA
    }

    // Prints the characters from the token at Y on: the ones with bit 7 set.
    text()
    {
        loop
        {
            LDA [Basic.lp], Y
            if (PL) { break; }
            INY
            AND #0x7F
            Console.Char();
        }
    }
}

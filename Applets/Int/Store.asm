unit Store
{
    // The program store, as Integer BASIC kept it: one block of line records at the top of the
    // workspace, in line-number order by position, with no links. Entering a line is a memory
    // move.

    // Empties the program, and forgets the variables and their names.
    New()
    {
        LDA #0x80
        STA Basic.names
        STA Basic.oldNames
        empty();
        Vars.Clear();
    }

    // Empties the program: PP is the record that ends it, just below HIMEM.
    empty()
    {
        SEC
        LDA Basic.himemL
        SBC #4
        STA Basic.ppL
        LDA Basic.himemH
        SBC #0
        STA Basic.ppH
        LDY #3
        loop
        {
            LDA lastRecord, Y
            STA [Basic.pp], Y
            DEY
            if (MI) { break; }
        }
        changed();
    }

    const byte[] lastRecord = { 0, 0xFF, 0xFF, Basic.Token.NoEnd };

    // Basic.lp = the first line.
    First()
    {
        LDA Basic.ppL
        STA Basic.lpL
        LDA Basic.ppH
        STA Basic.lpH
    }

    // Finds the line Basic.lineNo.
    // Output: Z set: found at Basic.lp; Z clear: Basic.lp = where it would go (the first record
    //         with a higher number, or the last record). Munts: Y
    Find()
    {
        First();
        loop
        {
            LDY #1
            LDA [Basic.lp], Y
            CMP Basic.lineNoL
            INY
            LDA [Basic.lp], Y
            SBC Basic.lineNoH
            if (C) { break; }
            step();
        }
        if (NZ) { return; }
        DEY
        LDA [Basic.lp], Y
        EOR Basic.lineNoL
    }

    // Moves Basic.lp to the next record.
    step()
    {
        LDA [Basic.lp]
        LDX # Basic.lp
        add();
    }

    // Adds A to the pointer at X.
    add()
    {
        CLC
        ADC 0x00, X
        STA 0x00, X
        if (NC) { return; }
        INC 0x01, X
    }

    // Subtracts Basic.tokLen from the pointer at X.
    subtract()
    {
        SEC
        LDA 0x00, X
        SBC Basic.tokLen
        STA 0x00, X
        if (C) { return; }
        DEC 0x01, X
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
        LDA Basic.PlaceH + Basic.cont
        CMP #(Basic.Top / 256)
        if (C) { return; }                  // (it was in a typed line)
        STZ Basic.PlaceH + Basic.cont
    }

    // Enters the line tokenized as Basic.lineNo: a number alone deletes that line, otherwise the
    // line replaces one of the same number or goes in in order. *** MEM FULL ERR (and nothing
    // changed) if there are not 256 bytes for it.
    Enter()
    {
        LDX Basic.tokLen
        CPX #4
        if (NZ)
        {
            SEC
            LDA Basic.ppH
            SBC Basic.varEndH
            CMP #2
            if (NC) { Console.MemFullError(); return; }
        }
        SMB7 Basic.lineNoH
        PHX
        Find();
        if (Z) { delete(); }
        changed();
        PLA
        CMP #4
        if (Z) { return; }
        STA [Basic.tok]                     // the record's length and number
        LDY #1
        LDA Basic.lineNoL
        STA [Basic.tok], Y
        INY
        LDA Basic.lineNoH
        STA [Basic.tok], Y

        LDX # Basic.dst                     // the lines below it move down by its length
        STZ Basic.dstL                      // (src and dst are pages, and Y the place in them)
        LDA Basic.ppH
        STA Basic.srcH
        STA Basic.dstH
        subtract();
        LDY Basic.ppL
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
        LDX # Basic.pp
        subtract();
        LDX # Basic.lp
        subtract();
        LDY Basic.tokLen                    // and it goes there
        loop
        {
            DEY
            LDA [Basic.tok], Y
            STA [Basic.lp], Y
            TYA
            if (Z) { break; }
        }
    }

    // Deletes the line at Basic.lp: the lines below it move up over it. Output: Basic.lp = the
    // line after it
    delete()
    {
        LDA [Basic.lp]
        PHA
        STA Basic.dstL
        LDA Basic.lpH
        STA Basic.srcH
        STA Basic.dstH
        LDY Basic.lpL
        loop
        {
            CPY Basic.ppL
            if (Z)
            {
                LDA Basic.srcH
                CMP Basic.ppH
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
        PLA
        PHA
        LDX # Basic.lp
        add();
        PLA
        LDX # Basic.pp
        add();
    }

    NewStatement()
    {
        New();
        Interp.Ready();
    }

    // HIMEM: address: the program's end. The program is emptied; the variables stay. *** MEM
    // FULL ERR past the workspace's top, or where the program would come down to the variables.
    // Input: Basic.opA
    Himem()
    {
        LDA #(Basic.Top % 256)              // top >= address
        CMP Basic.opAL
        LDA #(Basic.Top / 256)
        SBC Basic.opAH
        if (NC) { Console.MemFullError(); return; }
        LDA Basic.varEndH                   // and its page is above VAREND's
        CMP Basic.opAH
        if (C) { Console.MemFullError(); return; }
        LDA Basic.opAL
        STA Basic.himemL
        LDA Basic.opAH
        STA Basic.himemH
        empty();
        Interp.Ready();
    }

    // LOMEM: address: the variables' start. The variables are forgotten. *** MEM FULL ERR
    // below the workspace's bottom, or in the program. Input: Basic.opA
    Lomem()
    {
        LDA Basic.opAH
        CMP ZP.HEAPSTART
        if (NC) { Console.MemFullError(); return; }
        LDX Basic.opAL                      // address < PP
        CPX Basic.ppL
        SBC Basic.ppH
        if (C) { Console.MemFullError(); return; }
        INX                                 // arrays and strings are at even addresses
        TXA
        AND #0xFE
        STA Basic.lomemL
        LDA Basic.opAH
        CPX #0
        if (Z) { INC A }
        STA Basic.lomemH
        Vars.Clear();
        Interp.Ready();
    }

    // ---- LIST --------------------------------------------------------------------------------

    // LIST, LIST n (that line), LIST n,m (n to m)
    ListStatement()
    {
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma             // the statement's end?
        if (NC) { ListAll(); return; }
        Eval.Expression();
        range();
        LDA #0
        each();
    }

    ListAll()
    {
        STZ Basic.lineNoL
        STZ Basic.lineNoH
        LDA #0xFF
        STA Basic.lastNoL
        STA Basic.lastNoH
        LDA #0
        each();
    }

    // DEL n [, m]: deletes line n, or lines n to m. A program that does it stops there.
    // Input: Basic.opA = n
    Del()
    {
        range();
        LDA #1
        each();
        LDA Basic.lpH
        CMP #(Basic.Top / 256)
        if (C) { return; }
        Interp.Ready();
    }

    // n is in Basic.opA, and there may be a ', m'. Output: Basic.lineNo = n, Basic.lastNo = m or n
    range()
    {
        LDX #0
        bound();
        LDA [Basic.lp], Y
        CMP # Basic.Token.Comma
        if (Z)
        {
            INY
            Eval.Expression();
        }
        LDX #(Basic.lastNoL - Basic.lineNoL)
        bound();
    }

    // Basic.lineNo (X = 0) or Basic.lastNo = Basic.opA, with bit 15 set as in a record.
    bound()
    {
        LDA Basic.opAL
        STA Basic.lineNoL, X
        LDA Basic.opAH
        ORA #0x80
        STA Basic.lineNoH, X
    }

    // Lists the lines from Basic.lineNo to Basic.lastNo (A = 0), to the console or to the file
    // SAVE is writing, or deletes them (A = 1). Ctrl+C stops a listing on the console.
    // Preserves: Basic.lp, Y
    each()
    {
        STA Basic.deleting
        PHY
        LDA Basic.lpL                       // the running line: LIST is a statement
        PHA
        LDA Basic.lpH
        PHA
        Find();
        loop
        {
            LDA [Basic.lp]                  // the end
            if (Z) { break; }
            LDA Basic.lastNoL               // or a line after the last
            LDY #1
            CMP [Basic.lp], Y
            LDA Basic.lastNoH
            INY
            SBC [Basic.lp], Y
            if (NC) { break; }
            LDA Basic.deleting
            if (NZ)
            {
                delete();
                changed();
                continue;
            }
            line();
            step();
            if (BBS0, Basic.flags) { continue; }
            if (BBS0, ZP.FLAGS)
            {
                RMB0 ZP.FLAGS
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
    // it ends with one.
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
                    quoteMark();
                    text();
                    quoteMark();
                }
                default:
                {
                    word();
                }
            }
        }
        Console.NewLine();
    }

    quoteMark()
    {
        LDA #'"'
        Console.Char();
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
            if (Z) { INC Basic.pending }
        }
        PLA
        blank();
        Console.Rest();
        AND #0x7F
        Tokens.IsLetter();
        if (C) { return; }
        INC Basic.pending
    }

    // The blank that is owed. Preserves: A
    blank()
    {
        LSR Basic.pending
        if (NC) { STZ Basic.pending return; }
        PHA
        Console.Space();
        PLA
    }

    // Prints the characters from the token at Y on: the ones with bit 7 set.
    text()
    {
        loop
        {
            LDA [Basic.lp], Y
            if (PL) { return; }
            INY
            Console.Char();
        }
    }
}

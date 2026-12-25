unit Store
{
    // The program store, as Integer BASIC kept it: one block of line records at the top of the
    // workspace, in line-number order by position, with no links. Entering a line is a memory
    // move. The variables' names and values lie after the last record.

    // Empties the program, and forgets the variables and their names.
    New()
    {
        LDA Basic.valuesH                   // the last record, and an unused value after it
        STA Basic.ppH
        STA Basic.nmH
        EOR #0xFF                           // it would be page 0xFF
        STA Basic.shift
        LDY #0xFE
        STY Basic.names
        DEY
        STY Basic.nmL
        loop
        {
            LDA lastRecord - 0xFA, Y
            STA [Basic.values], Y
            STY Basic.ppL                   // 0xFA in the end
            DEY
            CPY #0xF9
            if (Z) { break; }
        }
        Vars.Clear();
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
            Step();
        }
        if (NZ) { return; }
        DEY
        LDA [Basic.lp], Y
        EOR Basic.lineNoL
    }

    // Moves Basic.lp to the next record.
    Step() fast
    {
        LDA [Basic.lp]
        LDX # Basic.lp
        add();
    }

    // Adds A to the pointer at X.
    add() fast
    {
        CLC
        ADC 0x00, X
        STA 0x00, X
        if (NC) { return; }
        INC 0x01, X
    }

    // Subtracts Basic.distL from the pointer at X.
    Subtract()
    {
        SEC
        LDA 0x00, X
        SBC Basic.distL
        STA 0x00, X
        if (C) { return; }
        DEC 0x01, X
    }

    // *** MEM FULL ERR if there are not A bytes for a line or a name. Preserves: A
    Room()
    {
        STA Basic.distL
        CLC
        ADC Basic.varEndL                   // VAREND + A <= PP
        TAX
        LDA #0
        ADC Basic.varEndH
        CPX Basic.ppL                       // (C set is one too many: it may just fit)
        SBC Basic.ppH
        LDA Basic.distL
        if (NC) { return; }
        Unlink();                           // (Basic.lp is the end: no STOPPED AT)
        Console.MemFullError();
    }

    // Enters the line tokenized as Basic.lineNo: a number alone deletes that line, otherwise the
    // line replaces one of the same number or goes in in order. *** MEM FULL ERR if there is no
    // room for it: the line of that number is gone then, as in Integer BASIC.
    Enter()
    {
        Find();
        if (Z) { delete(); }
        Flow.Forget();
        LDA Basic.Line + 3
        if (Z) { return; }
        LDA Basic.tokLen
        Room();
        Open();
        LDY Basic.tokLen                    // it goes there: the tokens,
        loop
        {
            DEY
            LDA Basic.Line, Y
            STA [Basic.lp], Y
            CPY #3
            if (Z) { break; }
        }
        loop                                // and the record's number and length
        {
            DEY
            LDA Basic.tokLen, Y
            STA [Basic.lp], Y
            TYA
            if (Z) { break; }
        }
    }

    // Makes room for A bytes (1 to 255) at Basic.lp: what is before it moves down. Output:
    // Basic.lp = the room
    Open()
    {
        STA Basic.distL
        EOR #0xFF                           // src is a page, dst that less A, and Y the place in them
        TAY
        INY
        STY Basic.dstL
        LDX Basic.ppH
        STX Basic.srcH
        DEX
        STX Basic.dstH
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
            if (NZ) { continue; }
            INC Basic.srcH
            INC Basic.dstH
            if (Z) { break; }               // (never)
        }
        LDX # Basic.pp
        Subtract();
        LDX # Basic.lp
        Subtract();
    }

    // Deletes the line at Basic.lp: the lines below it move up over it. Output: Basic.lp = the
    // line after it
    delete()
    {
        LDY Basic.lpL
        LDA Basic.lpH
        STA Basic.srcH
        STA Basic.dstH
        LDA [Basic.lp]
        STA Basic.dstL
        LDX # Basic.lp
        add();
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
        LDA Basic.dstL
        LDX # Basic.pp
        add();
    }

    // Every address Goto put in a line is that line's number again: before the program is
    // listed, or anything in it moves. Munts: Basic.lp
    Unlink()
    {
        First();
        loop
        {
            LDA [Basic.lp]
            if (Z) { return; }
            LDY #2
            loop
            {
                INY
                LDA [Basic.lp], Y
                if (Z) { break; }
                CMP # Basic.Token.Num
                if (NZ) { continue; }
                INY
                INY
                LDA [Basic.lp], Y
                if (PL) { continue; }
                SBC Basic.shift             // (C is set)
                STA Basic.dstH
                STY Basic.tp
                DEY
                LDA [Basic.lp], Y
                STA Basic.dstL
                LDY #1
                LDA [Basic.dst], Y
                TAX
                INY
                LDA [Basic.dst], Y
                AND #0x7F
                LDY Basic.tp
                STA [Basic.lp], Y
                DEY
                TXA
                STA [Basic.lp], Y
                INY
            }
            Step();
        }
    }

    NewStatement()
    {
        New();
        Interp.Ready();
    }

    // HIMEM: address: the program's end, or the start of its page. The variables are forgotten.
    // *** MEM FULL ERR past the workspace's top, without a page above LOMEM, or with a program in the way
    // (NEW first). Input: Basic.opA
    Himem()
    {
        LDA [Basic.pp]
        if (NZ) { Console.MemFullError(); return; }
        LDX Basic.opAH
        DEX
        CPX #(Basic.Top / 256)
        if (C) { Console.MemFullError(); return; }
        CPX Basic.lomemH
        if (NC) { Console.MemFullError(); return; }
        STX Basic.valuesH
        NewStatement();
    }

    // LOMEM: address: the variables' start, or the start of its page. The variables are forgotten.
    // *** MEM FULL ERR below the workspace's bottom, or in the program. Input: Basic.opA
    Lomem()
    {
        LDA Basic.opAH
        CMP ZP.HEAPSTART
        if (NC) { Console.MemFullError(); return; }
        CMP Basic.ppH
        if (C) { Console.MemFullError(); return; }
        STA Basic.lomemH
        Vars.Clear();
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
        each();
    }

    ListAll()
    {
        STZ Basic.lineNoH                   // before every line, whatever its low byte is
        LDA #0xFF
        STA Basic.lastNoL
        STA Basic.lastNoH
        each();
    }

    // DEL n [, m]: deletes line n, or lines n to m. A program that does it stops there.
    // Input: Basic.opA = n
    Del()
    {
        range();
        STA Basic.deleting                  // bit 7: on (off, m is below 0: there are no such lines)
        each();
        Flow.Forget();
        Interp.Ready();
    }

    // n is in Basic.opA, and there may be a ', m'. Output: Basic.lineNo = n, Basic.lastNo = m or n
    range()
    {
        LDX # Basic.lineNoL
        SetLine();
        Eval.Another();
        LDX # Basic.lastNoL
        SetLine();
    }

    // The line number at X = Basic.opA, as in a record: its high byte with bit 7 set. One below 0 is
    // before every line then. Output: N clear if it is below 0
    SetLine()
    {
        Set();
        EOR #0x80
        STA 0x01, X
    }

    // The two bytes at X = Basic.opA. Output: A = its high byte, and the flags for it
    Set()
    {
        LDA Basic.opAL
        STA 0x00, X
        LDA Basic.opAH
        STA 0x01, X
    }

    // Lists the lines from Basic.lineNo to Basic.lastNo, to the console or to the file SAVE is
    // writing, or deletes them (Basic.deleting). Ctrl+C stops a listing on the console.
    // Preserves: Basic.lp, Y
    each()
    {
        PHY
        LDA Basic.lpL                       // the running line: LIST is a statement
        PHA
        LDA Basic.lpH
        PHA
        Unlink();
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
            if (BBS7, Basic.deleting)
            {
                delete();
                continue;
            }
            line();
            Step();
            if (BBS7, Basic.saving) { continue; }
            if (BBS0, ZP.FLAGS) { break; }  // Ctrl+C: Interp.Run sees it too
        }
        LSR Basic.deleting
        PLA
        STA Basic.lpH
        PLA
        STA Basic.lpL
        PLY
    }

    // Lists the line at Basic.lp: the number right-aligned in five columns, then the tokens. A
    // word has a blank before it if it starts with a letter and after it if it ends with one.
    line()
    {
        LDA #5
        STA Basic.pad
        Console.LineNumber();
        Console.Space();
        LDY #3
        loop
        {
            LDA [Basic.lp], Y
            if (Z) { break; }
            INY
            TAX
            if (PL)
            {
                CMP # Basic.Token.Num
                if (C)
                {
                    if (Z) { Console.NumberAt(); continue; }
                    CMP # Basic.Token.Quote
                    if (NC) { continue; }   // Arr, Str: in the name that follows
                    PHP
                    quoteMark();
                    DEY
                    Strings.Print();
                    PLP
                    quoteMark();
                    continue;
                }
            }
            PHY
            TXA
            if (MI)                         // a variable
            {
                Vars.SeekName();
                Console.Name();
            }
            else
            {
                word();
            }
            PLY
        }
        Console.NewLine();
    }

    // A '"', if Z is set
    quoteMark()
    {
        if (NZ) { return; }
        LDA #'"'
        Console.Char();
    }

    // Prints word X, with its blanks.
    word()
    {
        Console.Seek();
        PHA
        blank();
        PLA
        Console.Rest();
        AND #0x7F
        blank();
    }

    // A blank, if A is a letter or a digit and the last character printed is not a blank.
    blank()
    {
        Tokens.IsAlphaNumeric();
        if (C) { return; }
        LDA Basic.ch
        CMP #' '
        if (Z) { return; }
        Console.Space();
    }

}

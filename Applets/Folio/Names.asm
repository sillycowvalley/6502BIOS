unit Names
{
    friend Compile, Expr, Flow;

    // The names: three tables of 32-byte records (GTab the globals, FTab the functions, LTab the
    // arguments and locals of the function being compiled). The globals' and the functions'
    // records are saved in the image as they are (Image.asm).

    // A record's fields
    enum Field
    {
        Name    = 0,     // 16 bytes: the name (at most 15 characters), zero padded
        Type    = 16,    // a variable's type (Kw.Byte ... Kw.Ptr); a function's (0: none)
        Offset  = 17,    // a variable's: its byte in the globals page, or its BP offset
        Args    = 18,    // a function's: its arguments
        Mask    = 19,    // bit n set: argument n is one byte
        Code    = 20,    // its code in memory (2; no meaning in the file)
        Size    = 22,    // its code's size
        Src     = 23,    // its source in memory (2; no meaning in the file)
        SrcLen  = 25,    // its source's length (2)
        ArgBytes = 27,   // the bytes of its arguments on the stack
        Task     = 28,   // 1: a task (its variables are in the globals page:)
        TaskBase = 29,   // the first byte of them
        TaskSize = 30,   // and how many
        Declared = 31,   // 1: declared, no body yet (its code a HALT, which stops if it is called)
    }

    // What Lookup found
    enum Found
    {
        Local    = 1,
        Global   = 2,
        Function = 3,
    }

    // Rec = record A of the table whose pointer is at zero page X. Preserves X, Y.
    Point()
    {
        STZ RecH
        ASL A ROL RecH
        ASL A ROL RecH
        ASL A ROL RecH
        ASL A ROL RecH
        ASL A ROL RecH
        CLC
        ADC 0x00, X
        STA RecL
        LDA RecH
        ADC 0x01, X
        STA RecH
    }

    // NameBuf among the first A records of the table at zero page X: C set if found, with
    // A = its number and Rec pointing at it.
    Find()
    {
        STA CntL
        LDA #0
        loop
        {
            CMP CntL
            if (Z) { CLC return; }
            PHA
            Point();
            LDY #0                    // from the first character: most names differ there
            loop
            {
                LDA [Rec], Y
                CMP NameBuf, Y
                if (NZ) { break; }
                CMP #0
                if (Z) { LDY #0xFF break; }   // both end here: the same (both are zero padded)
                INY
                CPY #16
                if (Z) { LDY #0xFF break; }
            }
            PLA
            CPY #0xFF
            if (Z) { SEC return; }
            INC A
        }
    }

    // NameBuf among the locals, the globals and the functions (with the one being compiled):
    // C set if found, with Kind, Rec and (a function) FnIdx.
    Lookup()
    {
        LDA LCount
        LDX # LTab
        Find();
        if (C)
        {
            LDY # Field.Args          // 1: a task's variable, in the globals page
            LDA [Rec], Y
            INC A
            STA Kind                  // Found.Local or Found.Global
            return;
        }
        LDA GCount
        LDX # GTab
        Find();
        if (C)
        {
            STA FnIdx                 // (its number)
            LDA # Found.Global
            STA Kind
            return;
        }
        LDA FCount
        CLC
        ADC NewFn
        LDX # FTab
        Find();
        if (C)
        {
            STA FnIdx
            LDA # Found.Function
            STA Kind
        }
    }

    // NameBuf into the record at Rec (the rest of it cleared)
    NameInto()
    {
        LDY #31
        loop
        {
            LDA #0
            CPY #16
            if (NC) { LDA NameBuf, Y }
            STA [Rec], Y
            DEY
            if (MI) { break; }
        }
    }

    // A = the bytes of type A (byte and char 1, the others 2)
    Size()
    {
        CMP #(Kw.Char + 1)
        if (C) { LDA #2 return; }
        LDA #1
    }

    // "var a, b : type" at the prompt: globals, each at the next free bytes of the globals page.
    // The token is "var".
    Globals()
    {
        LDA GCount
        STA NewCount                  // the names are counted in at the end, if all is well
        loop
        {
            Lexer.Next();
            Lexer.NameToken();
            LDA FeedOn
            if (NZ)                   // from a file: an error names the first variable, line 1
            {
                LDA NewCount
                CMP GCount
                if (Z)
                {
                    LDY #15
                    loop
                    {
                        LDA NameBuf, Y
                        STA Backup, Y
                        DEY
                        if (MI) { break; }
                    }
                    LDA #(Backup % 256)
                    STA FRecL
                    LDA #(Backup / 256)
                    STA FRecH
                    LDA #1
                    STA LineNo
                    STA HaveName
                }
            }
            Lookup();
            if (C) { defined(); }
            LDA NewCount
            CMP # MaxGlobals
            if (C) { tooMany(); }
            LDX # GTab
            Point();
            NameInto();
            INC NewCount
            Lexer.Next();
            LDA TokType
            CMP #','
            if (Z) { continue; }
            LDA #':'
            Lexer.Expect();
            break;
        }
        Lexer.TypeToken();
        STA Tmp
        Lexer.ExpectEOL();
        LDA GUsed
        STA Tmp2                      // the next free byte
        LDA GCount
        STA Op
        loop
        {
            LDA Op
            CMP NewCount
            if (Z) { break; }
            LDX # GTab
            Point();
            LDY # Field.Type
            LDA Tmp
            STA [Rec], Y
            INY
            LDA Tmp2
            STA [Rec], Y
            LDA Tmp
            Size();
            CLC
            ADC Tmp2
            if (C) { tooMany(); }     // the page is full
            STA Tmp2
            INC Op
        }
        LDA FeedOn
        if (NZ)                       // from a file: "name: var" for each
        {
            LDA GCount
            STA Op
            loop
            {
                LDA Op
                CMP NewCount
                if (Z) { break; }
                LDX # GTab
                Point();
                LDA RecL
                LDY RecH
                Text();
                LDA #(MsgVar % 256)
                LDY #(MsgVar / 256)
                Text();
                INC Op
            }
        }
        LDX GUsed                     // the new ones' bytes start at 0 (vm -k keeps the page)
        loop
        {
            CPX Tmp2
            if (Z) { break; }
            STZ Address.FolioGlobals, X
            INX
        }
        LDA Tmp2
        STA GUsed
        LDA NewCount
        STA GCount
    }

    // "var a, b : type" in a function: locals in its frame (BP + 0, then down), or in a task the
    // globals page (its own bytes). The token is "var".
    Locals()
    {
        LDA LCount
        STA Tmp2
        loop
        {
            Lexer.Next();
            Lexer.NameToken();
            LDA LCount
            LDX # LTab
            Find();
            if (C) { defined(); }
            AddLocal();
            Lexer.Next();
            LDA TokType
            CMP #','
            if (Z) { continue; }
            LDA #':'
            Lexer.Expect();
            break;
        }
        Lexer.TypeToken();
        STA Tmp
        loop
        {
            LDA Tmp2
            CMP LCount
            if (Z) { break; }
            LDX # LTab
            Point();
            LDY # Field.Type
            LDA Tmp
            STA [Rec], Y
            Size();
            Flow.AllocLocal();        // in the frame, or a task's in the globals page
            LDY # Field.Offset
            STA [Rec], Y
            LDA HidKind
            CMP # Desc.Global
            if (Z)
            {
                LDY # Field.Args
                LDA #1
                STA [Rec], Y
            }
            INC Tmp2
        }
    }

    // NameBuf as the next record of LTab (Rec points at it)
    AddLocal()
    {
        LDA LCount
        CMP # MaxLocals
        if (C) { tooMany(); }
        LDX # LTab
        Point();
        NameInto();
        INC LCount
    }

    defined()
    {
        LDA #(MsgDefined % 256)
        LDY #(MsgDefined / 256)
        ErrorName();
    }

    tooMany()
    {
        LDA #(MsgTooMany % 256)
        LDY #(MsgTooMany / 256)
        Error();
    }
}

unit Store
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // The arena and the token store.
    //
    // A token is a kind byte (Tk) and what follows it:
    //   Eof                    the end of a file's tokens
    //   NL                     a new line
    //   NLs n                  n new lines
    //   File i                 a file's tokens start (file i, line 1)
    //   Resume i lineL lineH   back in file i at a line, after a unit it used
    //   a name of n parts ("ZP.ACCL": 2): each part its name entry's address, high byte first,
    //   then the low byte with bit 0 set when another part follows (name entries are at even
    //   addresses from 0x4000 up, so a name's first byte is Id or more)
    //   Num b0 b1 b2 b3        a number (32-bit)
    //   Byte b                 a number 0-255
    //   Str n c1 .. cn         a string's characters (escapes done)
    //   StrBack o0 o1 o2       big mode: a const string's value that is not kept: where the
    //                          line with its first string starts (as Body; Source.StrBack)
    //   Body o0 o1 o2          big mode: a method's body that is not kept, after its '{': where
    //                          the line with the '{' starts in its declaration's file (o0 its
    //                          place in chunk o1-o2; bit 7 of o2: it starts in a comment)
    //                          (Source.BodyBack reads it back)
    //   Image f eL eH data     a pre-built unit (file f): its block, then the tokens of the units
    //                          it uses, up to e (Source.image, Decls.parseImage)
    //   the symbols, one byte each

    enum Tk
    {
        Eof = 0, NL = 1, NLs = 2, File = 3, Resume = 4, Body = 5, Num = 6, Byte = 7, Str = 8, StrBack = 9, Image = 10,
        LBrace = 0x10, RBrace = 0x11, LParen = 0x12, RParen = 0x13, LBracket = 0x14, RBracket = 0x15,
        Semi = 0x16, Comma = 0x17, Colon = 0x18, Hash = 0x19, Assign = 0x1A, Dot = 0x1B, Other = 0x1F,
        OrOr = 0x20, AndAnd = 0x21, Or = 0x22, Xor = 0x23, And = 0x24, Eq = 0x25, Ne = 0x26,
        Lt = 0x27, Gt = 0x28, Le = 0x29, Ge = 0x2A, Shl = 0x2B, Shr = 0x2C,
        Plus = 0x2D, Minus = 0x2E, Star = 0x2F, Slash = 0x30, Percent = 0x31, Tilde = 0x32, Bang = 0x33,
        Id = 0x40,
    }

    const string msgNoRoom = "out of memory\n";

    // Takes every free byte from the heap. Out: C clear if there is too little.
    Initialize()
    {
        Memory.Maximum();                     // ZP.ACC = the largest block
        SEC
        LDA ZP.ACCL
        SBC #8
        STA ZP.ACCL
        LDA ZP.ACCH
        SBC #0
        STA ZP.ACCH
        Memory.AllocateRaw();                 // ZP.IDX = its start
        if (NC) { return; }
        // it must reach the fixed RAM at 0xCA00-0xD9FF
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        LDA ZP.IDXH
        ADC ZP.ACCH
        CMP #(AZ.ramStart / 256 + 0x0F)       // to 0xD9xx, where the fixed RAM ends, or past it
        if (NC) { CLC return; }
#ifdef MKU
        LDA ZP.IDXL
        STA AZ.baseL
        LDA ZP.IDXH
        STA AZ.baseH
#else
        LDA #(Driver.areaEnd % 256)           // past the area of asm's overlays, the block's start
        STA AZ.baseL
        LDA #(Driver.areaEnd / 256)
        STA AZ.baseH
#endif
        SEC
    }

    // A = bytes: takes them from below AZ.symTop. Out: AZ.p = their address. Stops the program
    // if the arena is full.
    AllocSym()
    {
        STA AZ.t3
        SEC
        LDA AZ.symTopL
        SBC AZ.t3
        STA AZ.symTopL
        STA AZ.pL
        LDA AZ.symTopH
        SBC #0
        STA AZ.symTopH
        STA AZ.pH
        CMP # Tk.Id                           // names stay at 0x4000 and up
        if (NC) { noRoom(); }
        checkRoom();
    }

    checkRoom()
    {
        // tokW + 16 must stay below symTop: it does while tokW's page is 2 or more below
        LDA AZ.tokWH
        INC A
        CMP AZ.symTopH
        if (NC) { return; }
        CLC
        LDA AZ.tokWL
        ADC #16
        STA AZ.t3
        LDA AZ.tokWH
        ADC #0
        CMP AZ.symTopH
        if (Z)
        {
            LDA AZ.t3
            CMP AZ.symTopL
        }
        if (C) { noRoom(); }
    }

    noRoom()
    {
        LDA AZ.fMode
        if (Z) { Driver.Retry(); }               // one pass did not fit: two
#ifndef MKU
        CMP #3
        if (NZ) { Driver.BigRetry(); }           // two did not: big (Big)
        LDA AZ.noImg
        if (Z) { Driver.BigNoImages(); }         // big did not, with pre-built units: big from their sources
#endif
        LDA #(msgNoRoom % 256)
        LDY #(msgNoRoom / 256)
        Driver.FailAY();
    }

    // Appends A to the token store.
    Put()
    {
        STA [AZ.tokW]
        INC AZ.tokWL
        if (Z) { INC AZ.tokWH }
        LDA AZ.tokWH                          // checkRoom's quick test
        INC A
        CMP AZ.symTopH
        if (NC) { return; }
        checkRoom();
    }

    // Appends the name entry AZ.name (2 bytes).
    PutName()
    {
        LDA AZ.nameL
        Put();
        LDA AZ.nameH
        Put();
    }

    IncQ()
    {
        INC AZ.qL
        if (Z) { INC AZ.qH }
    }

    // ---- reading tokens ----

    // AZ.tok = the first token in the store.
    Start()
    {
        LDA AZ.baseL
        STA AZ.tokL
        LDA AZ.baseH
        STA AZ.tokH
    }

    // Each token kind's size, Eof ... StrBack (0: from the count after it); a symbol's is 1.
    const byte[] sizes = { 1, 1, 2, 2, 4, 4, 5, 2, 0, 4 };

    // Moves past line marks (counting lines) and file marks at AZ.tok.
    Skip()
    {
        loop
        {
            LDA [AZ.tok]
            CMP #(Tk.Resume + 1)
            if (C) { break; }                 // not a mark
            CMP # Tk.NL
            if (Z)
            {
                INC AZ.lineL
                if (Z) { INC AZ.lineH }
                INC AZ.tokL
                if (Z) { INC AZ.tokH }
                continue;
            }
            CMP # Tk.NLs
            if (Z)
            {
                LDY #1
                CLC
                LDA [AZ.tok], Y
                ADC AZ.lineL
                STA AZ.lineL
                if (C) { INC AZ.lineH }
                LDA #2
                addTok();
                continue;
            }
            CMP # Tk.Resume
            if (Z)
            {
                LDY #1
                LDA [AZ.tok], Y
                STA AZ.file
                INY
                LDA [AZ.tok], Y
                STA AZ.lineL
                INY
                LDA [AZ.tok], Y
                STA AZ.lineH
                LDA #4
                addTok();
                continue;
            }
            break;
        }
    }

    // AZ.tok += A
    addTok()
    {
        CLC
        ADC AZ.tokL
        STA AZ.tokL
        if (C) { INC AZ.tokH }
    }

    // Out: A = the current token's kind (Tk), Z set at Eof.
    Kind()
    {
        LDA [AZ.tok]
    }

    // Moves past the current token (and the line marks after it).
    Advance()
    {
        Size();
        CLC
        ADC AZ.tokL
        STA AZ.tokL
        if (C) { INC AZ.tokH }
        Skip();
    }

    // Out: A = the size of the current token.
    Size()
    {
        LDA [AZ.tok]
        CMP # Tk.Id
        if (C)
        {
            LDY #1                            // a name: 2 bytes a part
            loop
            {
                LDA [AZ.tok], Y
                INY
                INY
                LSR A
                if (NC) { break; }
            }
            DEY
            TYA
            return;
        }
        CMP #(Tk.StrBack + 1)
        if (C) { LDA #1 return; }
        TAX
        LDA sizes, X
        if (NZ) { return; }
        LDY #1
        LDA [AZ.tok], Y                       // Str: 2 + characters
        INC A
        INC A
    }

    // A = n (1, 2 ...): Out: A = the kind of the nth token after the current one.
    // AZ.tok and the line are kept.
    PeekKind()
    {
        STA AZ.t2
        LDX AZ.tokL
        STX AZ.pkL
        LDX AZ.tokH
        STX AZ.pkH
        loop
        {
            Size();
            loop                              // A = bytes to the next token
            {
                CLC
                ADC AZ.tokL
                STA AZ.tokL
                if (C) { INC AZ.tokH }
                LDA [AZ.tok]                  // past the line marks (not counted)
                CMP # Tk.NL
                if (NC) { break; }            // Eof
                CMP # Tk.File
                if (Z) { break; }
                CMP #(Tk.Resume + 1)
                if (C) { break; }
                TAX
                LDA sizes, X
            }
            DEC AZ.t2
            if (Z) { break; }
        }
        LDA [AZ.tok]
        LDX AZ.pkL
        STX AZ.tokL
        LDX AZ.pkH
        STX AZ.tokH
    }

    // The current token is an Id: Out: A = its parts, AZ.name = its first part's entry.
    IdFirst()
    {
        LDA [AZ.tok]
        STA AZ.nameH
        LDY #1
        LDA [AZ.tok], Y
        AND #0xFE
        STA AZ.nameL
        LDX #1
        loop
        {
            LDA [AZ.tok], Y
            LSR A
            if (NC) { break; }
            INX
            INY
            INY
        }
        TXA
    }

    // The current token is an Id: A = part (0, 1, 2): Out: AZ.name = that part's entry.
    IdPart()
    {
        ASL A
        TAY
        LDA [AZ.tok], Y
        STA AZ.nameH
        INY
        LDA [AZ.tok], Y
        AND #0xFE
        STA AZ.nameL
    }

    // Out: C set if the current token is a one-part Id, with AZ.name = its entry.
    oneName()
    {
        LDA [AZ.tok]
        CMP # Tk.Id
        if (NC) { return; }
        STA AZ.nameH
        LDY #1
        LDA [AZ.tok], Y
        STA AZ.nameL
        LSR A                                 // C: another part follows
        if (C) { CLC return; }
        SEC
    }

    // Out: Z set if the current token is a one-part Id that is keyword A (Names.Kw); for a
    // one-part Id, AZ.name = its entry.
    IsKw()
    {
        ASL A
        TAX
        oneName();
        if (NC) { LDA #1 return; }            // NZ
        LDA AZ.nameH
        CMP AZ.keywords+1, X
        if (NZ) { return; }
        LDA AZ.nameL
        CMP AZ.keywords, X
    }

    // Out: Z clear if the current token is a one-part Id that is a keyword starting a
    // statement (if ... continue); for a one-part Id, AZ.name = its entry.
    IsStatementKw()
    {
        oneName();
        if (NC) { LDA #0 return; }
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND # Names.Statement
    }

    // Expects symbol A at the current token and moves past it; stops with an error otherwise.
    Expect()
    {
        CMP [AZ.tok]
        if (NZ)
        {
            Driver.Syntax();
        }
        Advance();
    }

    // Past the current token, then "( )".
    Parens()
    {
        Advance();
        LDA # Tk.LParen
        Expect();
        LDA # Tk.RParen
        Expect();
    }

    // Moves past symbol A if it is the current token. Out: C set if it was.
    Accept()
    {
        CMP [AZ.tok]
        if (NZ) { CLC return; }
        Advance();
        SEC
    }
}

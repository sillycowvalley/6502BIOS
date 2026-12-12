unit Store
{
    friend Asm, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen;

    // The arena and the token store.
    //
    // A token is a kind byte (Tk) and what follows it:
    //   Eof                    the end of a file's tokens
    //   NL                     a new line
    //   NLs n                  n new lines
    //   File i                 a file's tokens start (file i, line 1)
    //   Resume i lineL lineH   back in file i at a line, after a unit it used
    //   Id n e1 .. en          a name of n parts ("ZP.ACCL": 2), each a name entry (2 bytes)
    //   Num b0 b1 b2 b3        a number (32-bit)
    //   Byte b                 a number 0-255
    //   Str n c1 .. cn         a string's characters (escapes done)
    //   the symbols, one byte each

    enum Tk
    {
        Eof = 0, NL = 1, NLs = 2, File = 3, Resume = 4, Id = 5, Num = 6, Byte = 7, Str = 8,
        LBrace = 0x10, RBrace = 0x11, LParen = 0x12, RParen = 0x13, LBracket = 0x14, RBracket = 0x15,
        Semi = 0x16, Comma = 0x17, Colon = 0x18, Hash = 0x19, Assign = 0x1A, Dot = 0x1B, Other = 0x1F,
        OrOr = 0x20, AndAnd = 0x21, Or = 0x22, Xor = 0x23, And = 0x24, Eq = 0x25, Ne = 0x26,
        Lt = 0x27, Gt = 0x28, Le = 0x29, Ge = 0x2A, Shl = 0x2B, Shr = 0x2C,
        Plus = 0x2D, Minus = 0x2E, Star = 0x2F, Slash = 0x30, Percent = 0x31, Tilde = 0x32, Bang = 0x33,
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
        // it must reach the fixed RAM at 0xD000-0xDFFF
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        LDA ZP.IDXH
        ADC ZP.ACCH
        CMP #(AZ.ramStart / 256 + 0x0F)       // to 0xDFxx: the fixed RAM ends at 0xDF67
        if (NC) { CLC return; }
        LDA ZP.IDXL
        STA AZ.tokWL
        STA AZ.baseL
        LDA ZP.IDXH
        STA AZ.tokWH
        STA AZ.baseH
        LDA #(AZ.ramStart % 256)
        STA AZ.symTopL
        LDA #(AZ.ramStart / 256)
        STA AZ.symTopH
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
        checkRoom();
    }

    checkRoom()
    {
        // tokW + 16 must stay below symTop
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
        if (C)
        {
            LDA #(msgNoRoom % 256)
            STA ZP.STRL
            LDA #(msgNoRoom / 256)
            STA ZP.STRH
            Asm.Fail();
        }
    }

    // Appends A to the token store.
    Put()
    {
        STA [AZ.tokW]
        INC AZ.tokWL
        if (Z) { INC AZ.tokWH }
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

    // Moves past line marks (counting lines) and file marks at AZ.tok.
    Skip()
    {
        loop
        {
            LDA [AZ.tok]
            CMP # Tk.NL
            if (Z)
            {
                INC AZ.lineL
                if (Z) { INC AZ.lineH }
                LDA #1
                addTok();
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
        addTok();
        Skip();
    }

    // Out: A = the size of the current token.
    Size()
    {
        LDA [AZ.tok]
        CMP # Tk.Id
        if (Z)
        {
            LDY #1
            LDA [AZ.tok], Y
            ASL A
            INC A
            INC A
            return;
        }
        CMP # Tk.Num
        if (Z) { LDA #5 return; }
        CMP # Tk.Str
        if (Z)
        {
            LDY #1
            LDA [AZ.tok], Y
            INC A
            INC A
            return;
        }
        CMP # Tk.Byte
        if (Z) { LDA #2 return; }
        CMP # Tk.File
        if (Z) { LDA #2 return; }
        LDA #1
    }

    // A = n (1, 2 ...): Out: A = the kind of the nth token after the current one.
    // AZ.tok and the line are kept.
    PeekKind()
    {
        STA AZ.t2
        LDA AZ.tokL
        PHA
        LDA AZ.tokH
        PHA
        LDA AZ.lineL
        PHA
        LDA AZ.lineH
        PHA
        LDA AZ.file
        PHA
        loop
        {
            Advance();
            DEC AZ.t2
            if (Z) { break; }
        }
        LDA [AZ.tok]
        STA AZ.t2
        PLA
        STA AZ.file
        PLA
        STA AZ.lineH
        PLA
        STA AZ.lineL
        PLA
        STA AZ.tokH
        PLA
        STA AZ.tokL
        LDA AZ.t2
    }

    // The current token is an Id: Out: A = its parts, AZ.name = its first part's entry.
    IdFirst()
    {
        LDY #2
        LDA [AZ.tok], Y
        STA AZ.nameL
        INY
        LDA [AZ.tok], Y
        STA AZ.nameH
        LDY #1
        LDA [AZ.tok], Y
    }

    // The current token is an Id: A = part (0, 1, 2): Out: AZ.name = that part's entry.
    IdPart()
    {
        ASL A
        CLC
        ADC #2
        TAY
        LDA [AZ.tok], Y
        STA AZ.nameL
        INY
        LDA [AZ.tok], Y
        STA AZ.nameH
    }

    // Out: Z set if the current token is a one-part Id that is keyword A (Names.Kw).
    IsKw()
    {
        PHA
        LDA [AZ.tok]
        CMP # Tk.Id
        if (NZ) { PLA LDA #1 return; }        // NZ
        LDY #1
        LDA [AZ.tok], Y
        CMP #1
        if (NZ) { PLA LDA #1 return; }
        IdFirst();
        PLA
        Names.Is();
    }

    // Expects symbol A at the current token and moves past it; stops with an error otherwise.
    Expect()
    {
        CMP [AZ.tok]
        if (NZ)
        {
            Asm.Syntax();
        }
        Advance();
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

unit Decls2
{
    // hc2's view of name.hsy (hc.asm describes it): the names, the files' tokens and each unit's
    // declarations, read into tables once (Load), and the memory after them shared out: the trees
    // (Ast), what is worked out about the declarations as they are used (Info), and the items (Emit).
    //
    // A declaration's information, 16 bytes (Info):
    //   0  its kind (Decls.KConst ...)          1  its unit
    //   2  its name (2 bytes)                    4  its table in name.hsy (2 bytes: its kind byte)
    //   6  flags: Busy 1, Done 2, Used 4, Queued 8, Built 16 (its constructor queued)
    //   7  a type: a const's, a global's, a method's result, an enum's, record's or delegate's own
    //   8  4 bytes: a const's value; a record's slots (8); a method's parameter count (8)
    //   12 2 bytes: a const's text (a string's length byte); a method's or delegate's parameters,
    //      a record's members, an enum's members (in Info's area)
    //   14 a method's overload number (1: none, k: ".k" after its name)
    //   15 a method's argument slots

    friend HC2, Compile, Output, Expr, Emit, Parse, Types, Ast;

    const byte FBusy   = 1;
    const byte FDone   = 2;
    const byte FUsed   = 4;
    const byte FQueued = 8;
    const byte FBuilt  = 16;

    const byte OKind     = 0;
    const byte OUnit     = 1;
    const byte OName     = 2;
    const byte OTable    = 4;
    const byte OFlags    = 6;
    const byte OType     = 7;
    const byte OValue    = 8;
    const byte OPointer  = 12;
    const byte OOverload = 14;
    const byte OArgSlots = 15;
    const byte InfoSize  = 16;

    const byte d2Slots  = 0x70;             // 0x70-0x7F
    const uint p        = d2Slots+0;        // reading name.hsy
    const byte pL       = d2Slots+0;
    const byte pH       = d2Slots+1;
    const uint free     = d2Slots+2;        // the memory after the tables
    const byte freeL    = d2Slots+2;
    const byte freeH    = d2Slots+3;
    const byte NamesL   = d2Slots+4;        // the name index: a pointer to each name's length byte
    const byte NamesH   = d2Slots+5;
    const byte NameCountL = d2Slots+6;
    const byte NameCountH = d2Slots+7;
    const byte InfoL    = d2Slots+8;        // the declarations' information
    const byte InfoH    = d2Slots+9;
    const byte DeclCountL = d2Slots+10;
    const byte DeclCountH = d2Slots+11;
    const byte FileCount  = d2Slots+12;
    const byte u        = d2Slots+13;
    const byte k        = d2Slots+14;
    const byte n        = d2Slots+15;

    const byte maxFiles = 32;
    const byte[] fileTokL   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileTokH   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] filePathL  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] filePathH  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    // each unit (a file's): its name, 1 if the program, its first declaration's number, how many
    const byte[] UnitNameL  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitNameH  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitProgram = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitFirstL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitFirstH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitCountL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] UnitCountH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    // the units in the order the IDE declares them (its globals in that order)
    const byte[] DeclareOrder = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] tables     = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const uint astSize  = 4096;             // a method's trees
    const uint infoSize = 2048;             // what is worked out about declarations

    // the next byte of name.hsy: A (p on)
    byte()
    {
        LDA [p]
        INC pL
        if (Z) { INC pH }
    }

    // ACC = the next 2 bytes
    word()
    {
        byte();
        STA ZP.ACCL
        byte();
        STA ZP.ACCH
    }

    // p += ACC
    skipACC()
    {
        CLC
        LDA pL
        ADC ZP.ACCL
        STA pL
        LDA pH
        ADC ZP.ACCH
        STA pH
    }

    // free: A (low), Y (high) bytes taken, IDX where they start; out of memory if past the block
    take()
    {
        PHA
        LDA freeL
        STA ZP.IDXL
        LDA freeH
        STA ZP.IDXH
        PLA
        CLC
        ADC freeL
        STA freeL
        TYA
        ADC freeH
        STA freeH
        CMP HC2.blockEndH
        if (Z)
        {
            LDA freeL
            CMP HC2.blockEndL
        }
        if (C)
        {
            if (NZ) { HC2.OutOfMemory(); }
        }
    }

    // name.hsy at HC2.ptr, free memory from IDX: its tables read. C clear if it is not an .hsy.
    Load()
    {
        LDA ZP.IDXL
        STA freeL
        LDA ZP.IDXH
        STA freeH
        LDA HC2.ptrL
        STA pL
        LDA HC2.ptrH
        STA pH
        byte();
        CMP #'H'
        if (NZ) { CLC return; }
        byte();
        CMP #'S'
        if (NZ) { CLC return; }
        byte();
        CMP #'Y'
        if (NZ) { CLC return; }
        byte();
        CMP #1
        if (NZ) { CLC return; }
        // the names: an index of them
        word();
        LDA ZP.ACCL
        STA NameCountL
        LDA ZP.ACCH
        STA NameCountH
        ASL ZP.ACCL
        ROL ZP.ACCH
        LDA ZP.ACCL
        LDY ZP.ACCH
        take();
        LDA ZP.IDXL
        STA NamesL
        LDA ZP.IDXH
        STA NamesH
        LDA NameCountL
        STA ZP.TOP0
        LDA NameCountH
        STA ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDA pL
            STA [ZP.IDX]
            LDY #1
            LDA pH
            STA [ZP.IDX], Y
            CLC
            LDA ZP.IDXL
            ADC #2
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
            byte();                 // its length
            STA ZP.ACCL
            STZ ZP.ACCH
            skipACC();
            LDA ZP.TOP0
            if (Z) { DEC ZP.TOP1 }
            DEC ZP.TOP0
        }
        // the files
        byte();
        STA FileCount
        LDX #0
        loop
        {
            CPX FileCount
            if (Z) { break; }
            LDA pL
            STA filePathL, X
            LDA pH
            STA filePathH, X
            PHX
            byte();
            STA ZP.ACCL
            STZ ZP.ACCH
            skipACC();
            word();                 // the tokens' length
            PLX
            LDA pL
            STA fileTokL, X
            LDA pH
            STA fileTokH, X
            PHX
            skipACC();
            PLX
            INX
        }
        // the units: each one's declarations become information records
        STZ DeclCountL
        STZ DeclCountH
        LDA freeL
        STA InfoL
        LDA freeH
        STA InfoH
        STZ u
        loop
        {
            LDX u
            CPX FileCount
            if (Z) { break; }
            word();
            LDX u
            LDA ZP.ACCL
            STA UnitNameL, X
            LDA ZP.ACCH
            STA UnitNameH, X
            byte();
            LDX u
            STA UnitProgram, X
            word();                 // its declarations
            LDX u
            LDA ZP.ACCL
            STA UnitCountL, X
            LDA ZP.ACCH
            STA UnitCountH, X
            LDA DeclCountL
            STA UnitFirstL, X
            LDA DeclCountH
            STA UnitFirstH, X
            word();                 // the tables' length: read them one by one instead
            unitDecls();
            INC u
        }
        // the declare order
        LDX #0
        loop
        {
            CPX FileCount
            if (Z) { break; }
            PHX
            byte();
            PLX
            STA DeclareOrder, X
            INX
        }
        // the rest: the trees, the information area, then the items
        LDA freeL
        STA ZP.IDXL
        LDA freeH
        STA ZP.IDXH
        LDA #(astSize % 256)
        STA ZP.ACCL
        LDA #(astSize / 256)
        STA ZP.ACCH
        Ast.Init();
        LDA #(astSize % 256)
        LDY #(astSize / 256)
        take();
        LDA #(infoSize % 256)
        LDY #(infoSize / 256)
        take();
        LDA ZP.IDXL
        STA Expr.InfoFreeL
        LDA ZP.IDXH
        STA Expr.InfoFreeH
        LDA freeL
        STA Expr.InfoEndL
        LDA freeH
        STA Expr.InfoEndH
        // the items: the rest of the block
        LDA freeL
        STA ZP.IDXL
        LDA freeH
        STA ZP.IDXH
        SEC
        LDA HC2.blockEndL
        SBC freeL
        STA ZP.ACCL
        LDA HC2.blockEndH
        SBC freeH
        STA ZP.ACCH
        Emit.Init();
        SEC
    }

    // the unit u's declarations (count UnitCount[u]) at p: an information record each
    unitDecls()
    {
        LDX u
        LDA UnitCountL, X
        STA ZP.TOP0
        LDA UnitCountH, X
        STA ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            // a record: 16 bytes of 0, then kind, unit, name, table
            LDA #InfoSize
            LDY #0
            take();
            LDY #(InfoSize - 1)
            LDA #0
            loop
            {
                STA [ZP.IDX], Y
                DEY
                if (MI) { break; }
            }
            LDY #OTable
            LDA pL
            STA [ZP.IDX], Y
            INY
            LDA pH
            STA [ZP.IDX], Y
            byte();
            STA [ZP.IDX]            // its kind
            LDY #OUnit
            LDA u
            STA [ZP.IDX], Y
            word();                 // its name (0xFFFF: the entry's "Hopper")
            LDY #OName
            LDA ZP.ACCL
            STA [ZP.IDX], Y
            INY
            LDA ZP.ACCH
            STA [ZP.IDX], Y
            LDA #1
            LDY #OOverload
            STA [ZP.IDX], Y
            // on past the rest of its table
            LDA [ZP.IDX]
            skipDecl();
            INC DeclCountL
            if (Z) { INC DeclCountH }
            LDA ZP.TOP0
            if (Z) { DEC ZP.TOP1 }
            DEC ZP.TOP0
        }
        overloads();
    }

    // p past the rest of a declaration of kind A (its name already read)
    skipDecl()
    {
        switch (A)
        {
            case Decls.KConst:    { LDA #6 skipBytes(); }           // place, type, value
            case Decls.KEnum:
            case Decls.KFlags:
            {
                LDA #2
                skipBytes();                                         // place
                byte();
                STA n
                loop
                {
                    LDA n
                    if (Z) { break; }
                    LDA #6
                    skipBytes();                                     // name, place, value
                    DEC n
                }
            }
            case Decls.KRecord:
            {
                LDA #2
                skipBytes();
                byte();
                STA n
                loop
                {
                    LDA n
                    if (Z) { break; }
                    LDA #6
                    skipBytes();                                     // type, name, place
                    DEC n
                }
            }
            case Decls.KDelegate: { LDA #4 skipBytes(); skipParams(); }       // place, result
            case Decls.KGlobal:   { LDA #6 skipBytes(); }                     // place, type, init
            case Decls.KMethod:   { LDA #5 skipBytes(); skipParams(); LDA #2 skipBytes(); }
        }
    }

    // a parameter list: its count, then each 7 bytes (ref, type, name, place)
    skipParams()
    {
        byte();
        STA n
        loop
        {
            LDA n
            if (Z) { break; }
            LDA #7
            skipBytes();
            DEC n
        }
    }

    skipBytes()
    {
        CLC
        ADC pL
        STA pL
        if (C) { INC pH }
    }

    // each method of unit u: its overload number (the k-th of its name in its unit: ".k" for k > 1)
    overloads()
    {
        LDX u
        LDA UnitFirstL, X
        STA ZP.ACCL
        LDA UnitFirstH, X
        STA ZP.ACCH
        LDA UnitCountL, X
        STA ZP.TOP2
        LDA UnitCountH, X
        STA ZP.TOP3
        loop
        {
            LDA ZP.TOP2
            ORA ZP.TOP3
            if (Z) { break; }
            InfoOf();               // IDX
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z) { countBefore(); }
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            LDA ZP.TOP2
            if (Z) { DEC ZP.TOP3 }
            DEC ZP.TOP2
        }
    }

    // the method at IDX (declaration ACC, in unit u): 1 + the methods of its name before it in its unit
    countBefore()
    {
        LDA ZP.IDXL
        STA ZP.IDYL
        LDA ZP.IDXH
        STA ZP.IDYH
        LDA #1
        STA k
        LDY #OName
        LDA [ZP.IDY], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP1
        // from the unit's first record up to this one
        LDX u
        LDA UnitFirstL, X
        PHA
        LDA UnitFirstH, X
        PHA
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        LDX u
        LDA UnitFirstL, X
        STA ZP.ACCL
        LDA UnitFirstH, X
        STA ZP.ACCH
        InfoOf();
        loop
        {
            LDA ZP.IDXL
            CMP ZP.IDYL
            if (Z)
            {
                LDA ZP.IDXH
                CMP ZP.IDYH
                if (Z) { break; }
            }
            LDA [ZP.IDX]
            CMP #Decls.KMethod
            if (Z)
            {
                LDY #OName
                LDA [ZP.IDX], Y
                CMP ZP.TOP0
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP ZP.TOP1
                    if (Z) { INC k }
                }
            }
            CLC
            LDA ZP.IDXL
            ADC #InfoSize
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
        LDY #OOverload
        LDA k
        STA [ZP.IDY], Y
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        PLA
        PLA
        LDA ZP.IDYL
        STA ZP.IDXL
        LDA ZP.IDYH
        STA ZP.IDXH
    }

    // IDX = the information record of declaration ACC
    InfoOf()
    {
        // IDX = Info + ACC * 16
        LDA ZP.ACCL
        STA ZP.IDXL
        LDA ZP.ACCH
        STA ZP.IDXH
        ASL ZP.IDXL
        ROL ZP.IDXH
        ASL ZP.IDXL
        ROL ZP.IDXH
        ASL ZP.IDXL
        ROL ZP.IDXH
        ASL ZP.IDXL
        ROL ZP.IDXH
        CLC
        LDA ZP.IDXL
        ADC InfoL
        STA ZP.IDXL
        LDA ZP.IDXH
        ADC InfoH
        STA ZP.IDXH
    }

    // IDX = the name numbered ACC: its length byte, then its letters
    NameAt()
    {
        LDA ZP.ACCL
        STA ZP.IDXL
        LDA ZP.ACCH
        STA ZP.IDXH
        ASL ZP.IDXL
        ROL ZP.IDXH
        CLC
        LDA ZP.IDXL
        ADC NamesL
        STA ZP.IDXL
        LDA ZP.IDXH
        ADC NamesH
        STA ZP.IDXH
        LDY #1
        LDA [ZP.IDX], Y
        TAX
        LDA [ZP.IDX]
        STA ZP.IDXL
        STX ZP.IDXH
    }

    // A, Y = file X's path, ending in 0 (in path)
    FilePath()
    {
        LDA filePathL, X
        STA ZP.IDXL
        LDA filePathH, X
        STA ZP.IDXH
        LDA [ZP.IDX]
        STA n
        LDY #0
        loop
        {
            CPY n
            if (Z) { break; }
            INY
            LDA [ZP.IDX], Y
            DEY
            STA path, Y
            INY
        }
        LDA #0
        STA path, Y
        LDA #(path % 256)
        LDY #(path / 256)
    }

    // A, Y = the tokens of file X
    Tokens()
    {
        LDA fileTokL, X
        LDY fileTokH, X
    }
}

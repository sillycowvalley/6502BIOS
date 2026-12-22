unit Names
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // Names and declarations, in the arena's upper part (growing down from AZ.symStart).
    //
    // A name entry (one per distinct identifier part, "ZP.ACCL" is two), at an even address
    // from 0x4000 up (a token holds its address, Store.Tk):
    //   +0 next (2)    the next entry in its hash bucket
    //   +2 decls (2)   its first declaration (0: none)
    //   +4 flags (1)   bit 0: #define'd, bit 1: a file read already, bit 2: Statement,
    //                  bit 3: IsMnemonic, bits 4-6: BBRn ... SMBn's n (a path's bit 6:
    //                  HasImage), bit 7: Reached
    //   +5 len (1)
    //   +6 the characters
    //   then, for a mnemonic, its opcode record (2)
    //
    // A declaration (13 bytes, a member's 17; in mku 15, a member's 17),
    // chained from its name entry in the order they were declared:
    //   +0 next (2)    the next declaration of the same name
    //   +2 kind (1)    Kind
    //   +3 file (1)    the file it is in; its unit is that file's (AZ.fileUnitLo/Hi: a unit
    //                  belongs to itself)
    //   +4 line (2)    its line
    //   +6 tok (2)     Const, Member: its expression (0: a member without one); Method: its
    //                  body's '{'; String: its first string; Array: its '{'
    //   +8 value (4)   Const, Member: the value once known; Method, String, Array: the address (2)
    //                  then the size (2)
    //   +12 state (1)  Const, Member: State; Method: Flag; String, Array: Flag
    //   +13 name (2)   Member: its enum's name entry (mku: every declaration's name entry,
    //                  a member's its enum's)
    //   +15 extra (2)  Member only: the member before it (0: the first)

    enum Kind
    {
        Unit   = 1,
        Const  = 2,
        Member = 3,
        Method = 4,
        String = 5,
        Array  = 6,
    }

    enum State
    {
        New        = 0,
        Evaluating = 1,
        Known      = 2,
    }

    flags Flag
    {
        Inline  = 0x01,     // Method: copied into its callers
        Used    = 0x02,     // Method, data: in the used lists
        NoOpt   = 0x04,     // Method
        Words   = 0x08,     // Array: 2-byte elements
        Prebuilt = 0x10,    // Method, data: from a pre-built unit (dTok: its body, Gen.prebuilt)
    }

    const byte oNext  = 0;
    const byte oDecls = 2;
    const byte oFlags = 4;
    const byte oLen   = 5;
    const byte oChars = 6;

    // a name entry's flag: a keyword that starts a statement (if ... continue)
    const byte Statement = 0x04;
    // and one that is a mnemonic (its opcode record follows its characters)
    const byte IsMnemonic = 0x08;
    // and one reached from Hopper() (Decls.Reach: pass 2 keeps the bodies of methods so named)
    const byte Reached = 0x80;
    // a unit's path (in lower case): /usr/lib/images lists it, it has a pre-built image (Source.image)
    const byte HasImage = 0x40;

    const byte dNext  = 0;
    const byte dKind  = 2;
    const byte dFile  = 3;
    const byte dLine  = 4;
    const byte dTok   = 6;
    const byte dValue = 8;
    const byte dState = 12;
    const byte dName  = 13;
    const byte dExtra = 15;
    const byte declSize = 13;     // a member's is 17 (mku: 15, a member's 17)

    // Keyword numbers: Names.Is(k) compares the name entry in AZ.name with keyword k.
    enum Kw
    {
        Program = 0, Unit, Const, Enum, Flags, Friend, Uses, Reserve, Bank, Inline, NoOpt,
        If, Else, Loop, Switch, Case, Default, Return, Break, Continue,
        A, X, Y, Z, NZ, C, NC, MI, PL, V, NV,
        String, Uint, Int, Word, Hopper, Defined, True, False,
        Define, Undef, Ifdef, Ifndef, Endif, Error, Applet, Release, EmulatorPCL, ZP,
        Overlay,
    }

    // the keywords, in Kw order: length, characters
    const byte[] keywordText = {
        7, "program", 4, "unit", 5, "const", 4, "enum", 5, "flags", 6, "friend", 4, "uses",
        7, "reserve", 4, "bank", 6, "inline", 5, "noopt",
        2, "if", 4, "else", 4, "loop", 6, "switch", 4, "case", 7, "default", 6, "return",
        5, "break", 8, "continue",
        1, "A", 1, "X", 1, "Y", 1, "Z", 2, "NZ", 1, "C", 2, "NC", 2, "MI", 2, "PL", 1, "V", 2, "NV",
        6, "string", 4, "uint", 3, "int", 4, "word", 6, "Hopper", 7, "defined", 4, "true", 5, "false",
        6, "define", 5, "undef", 5, "ifdef", 6, "ifndef", 5, "endif", 5, "error",
        18, "HOPPER_BIOS_APPLET", 7, "RELEASE", 11, "EmulatorPCL", 2, "ZP",
        7, "overlay",
        0
    };

    // The board's symbols, as the IDE defines them for the v2 board at 14 MHz.
    const byte[] boardDefines = {
        9, "CPU_14MHZ", 10, "W65C22_VIA", 11, "UART_16C550", 0
    };

#ifndef MKU
    overlay 1;
#endif
    // Clears the hash buckets and makes the keyword entries and the board's #defines.
    Initialize()
    {
        LDX #0
        loop
        {
            STZ AZ.bucketLo, X
            STZ AZ.bucketHi, X
            INX
            if (Z) { break; }
        }
        LDA #(keywordText % 256)
        STA AZ.qL
        LDA #(keywordText / 256)
        STA AZ.qH
        LDX #0
        loop
        {
            LDA [AZ.q]
            if (Z) { break; }
            PHX
            internCounted();
            PLX
            // the keywords that start a statement (if ... continue) are flagged
            CPX #(Kw.If * 2)
            if (C)
            {
                CPX #(Kw.Continue * 2 + 1)
                if (NC)
                {
                    LDY # oFlags
                    LDA # Statement
                    STA [AZ.name], Y
                }
            }
            LDA AZ.nameL
            STA AZ.keywords, X
            LDA AZ.nameH
            STA AZ.keywords+1, X
            INX
            INX
        }
        defineBoard();
    }

    // #defines the board's symbols.
    defineBoard()
    {
        LDA #(boardDefines % 256)
        STA AZ.qL
        LDA #(boardDefines / 256)
        STA AZ.qH
        loop
        {
            LDA [AZ.q]
            if (Z) { break; }
            internCounted();
            LDY # oFlags
            LDA [AZ.name], Y
            ORA #1
            STA [AZ.name], Y
        }
    }

    // For pass 2: every name loses its declarations, #define and 'read already' (the board's
    // symbols are #defined again); what Reach found is kept.
    Restart()
    {
        LDA #0
        EachName();
        defineBoard();
    }

    // For each name entry (AZ.r): A = 0 clears its declarations, #define and 'read already'
    // (Restart); A = 1 looks at a reached one's declarations (Decls.Reach).
    EachName()
    {
        STA AZ.kind
        LDX #0
        loop
        {
            PHX
            LDA AZ.bucketLo, X
            STA AZ.rL
            LDA AZ.bucketHi, X
            STA AZ.rH
            loop
            {
                LDA AZ.rH
                if (Z) { break; }
                LDA AZ.kind
                if (Z)
                {
                    LDY # oDecls
                    STA [AZ.r], Y
                    INY
                    STA [AZ.r], Y
                    INY                       // oFlags
                    LDA [AZ.r], Y
                    AND #0xFC
                    STA [AZ.r], Y
                }
                else
                {
                    LDY # oFlags
                    LDA [AZ.r], Y
                    if (MI)
                    {
                        LDA AZ.rL                 // (a pre-built body's names use AZ.r)
                        PHA
                        LDA AZ.rH
                        PHA
                        Decls.scanDecls();
                        PLA
                        STA AZ.rH
                        PLA
                        STA AZ.rL
                    }
                }
                LDY #1                        // oNext
                LDA [AZ.r], Y
                PHA
                LDA [AZ.r]
                STA AZ.rL
                PLA
                STA AZ.rH
            }
            PLX
            INX
            if (Z) { break; }
        }
    }

    // AZ.q points at a length byte and the characters: interns them, leaving AZ.q after them.
    internCounted()
    {
        LDA [AZ.q]
        STA AZ.len
        Store.IncQ();
        Intern();
        CLC
        LDA AZ.qL
        ADC AZ.len
        STA AZ.qL
        if (C) { INC AZ.qH }
    }

#ifndef MKU
    overlay 0;
#endif
    // A = keyword (Kw). Out: AZ.name = its entry.
    KwName()
    {
        ASL A
        TAX
        LDA AZ.keywords, X
        STA AZ.nameL
        LDA AZ.keywords+1, X
        STA AZ.nameH
    }

    // A = keyword (Kw). Out: Z set if AZ.name is that keyword's entry.
    Is()
    {
        ASL A
        TAX
        LDA AZ.nameL
        CMP AZ.keywords, X
        if (NZ) { return; }
        LDA AZ.nameH
        CMP AZ.keywords+1, X
    }

    // AZ.q = the characters, AZ.len = how many (1-255). Out: AZ.name = its entry (made if new).
    // Munts: A, X, Y, AZ.p, AZ.hash
    Intern()
    {
        // hash: rotate and add each character
        LDA #0
        TAY
        loop
        {
            CPY AZ.len
            if (Z) { break; }
            ASL A
            ADC #0
            CLC
            ADC [AZ.q], Y
            INY
        }
        STA AZ.hash
        LDX AZ.hash
        LDA AZ.bucketLo, X
        STA AZ.pL
        LDA AZ.bucketHi, X
        STA AZ.pH
        loop
        {
            LDA AZ.pH
            if (Z) { break; }               // not there
            LDY # oLen
            LDA [AZ.p], Y
            CMP AZ.len
            if (Z)
            {
                // compare the characters: entry chars at p+8, source at q
                LDA AZ.pL
                STA AZ.rL
                LDA AZ.pH
                STA AZ.rH
                CLC
                LDA AZ.rL
                ADC # oChars
                STA AZ.rL
                if (C) { INC AZ.rH }
                LDY #0
                loop
                {
                    CPY AZ.len
                    if (Z) { break; }
                    LDA [AZ.q], Y
                    CMP [AZ.r], Y
                    if (NZ) { break; }
                    INY
                }
                CPY AZ.len
                if (Z)
                {
                    LDA AZ.pL
                    STA AZ.nameL
                    LDA AZ.pH
                    STA AZ.nameH
                    return;
                }
            }
            LDY # oNext
            LDA [AZ.p], Y
            TAX
            INY
            LDA [AZ.p], Y
            STA AZ.pH
            STX AZ.pL
        }
        // a new entry: 6 + len bytes below symTop, 2 more for a mnemonic
        LDA AZ.qL
        STA AZ.rL
        LDA AZ.qH
        STA AZ.rH
        OpTable.Find();                       // AZ.r = the characters, AZ.len: A = flags
        STA AZ.t2
        CLC
        LDA AZ.len
        ADC # oChars
        LDX AZ.t2
        if (NZ)
        {
            INC A
            INC A
#ifndef MKU
            STX Source.bgKeep                 // (a line that makes a mnemonic keeps its names)
#endif
        }
        Store.AllocSym();                    // AZ.p = the new bytes
        LDA AZ.pL
        LSR A
        if (C)
        {
            LDA #1                           // entries are at even addresses (Store.Tk)
            Store.AllocSym();
        }
        LDX AZ.hash
        LDY # oNext
        LDA AZ.bucketLo, X
        STA [AZ.p], Y
        INY
        LDA AZ.bucketHi, X
        STA [AZ.p], Y
        LDA AZ.pL
        STA AZ.bucketLo, X
        STA AZ.nameL
        LDA AZ.pH
        STA AZ.bucketHi, X
        STA AZ.nameH
        LDA #0
        LDY # oDecls
        STA [AZ.name], Y
        INY
        STA [AZ.name], Y
        INY
        LDA AZ.t2
        STA [AZ.name], Y                     // flags
        INY
        LDA AZ.len
        STA [AZ.name], Y                     // len
        // the characters
        CLC
        LDA AZ.nameL
        ADC # oChars
        STA AZ.rL
        LDA AZ.nameH
        ADC #0
        STA AZ.rH
        LDY #0
        loop
        {
            CPY AZ.len
            if (Z) { break; }
            LDA [AZ.q], Y
            STA [AZ.r], Y
            INY
        }
        // then a mnemonic's opcode record
        LDA AZ.t2
        if (NZ)
        {
            LDA AZ.opRecL
            STA [AZ.r], Y
            INY
            LDA AZ.opRecH
            STA [AZ.r], Y
        }
    }

    // AZ.name: Out: Z clear, AZ.opRec = its opcode record and AZ.opDig = n x 16 (BBRn ... SMBn) if
    // it is a mnemonic, Z set if not.
    Mnemonic()
    {
        LDY # oFlags
        LDA [AZ.name], Y
        AND # IsMnemonic
        if (Z) { return; }
        LDA [AZ.name], Y
        AND #0x70
        STA AZ.opDig
        INY                                   // oLen
        LDA [AZ.name], Y
        CLC
        ADC # oChars
        TAY
        LDA [AZ.name], Y
        STA AZ.opRecL
        INY
        LDA [AZ.name], Y
        STA AZ.opRecH                         // not 0: Z clear
    }

#ifndef MKU
    overlay 1;
#endif
    // Makes a declaration of kind A for the name entry AZ.name, in file AZ.file (so in its
    // unit), at the end of the name's chain. Out: AZ.decl = it (zeroed but for kind, file and
    // line; mku's has its name).
    NewDecl()
    {
        STA AZ.kind
#ifdef MKU
        LDX #(declSize + 2)
#else
        LDX # declSize
#endif
        CMP # Kind.Member
        if (Z) { LDX #(declSize + 4) }
        TXA
        Store.AllocSym();                    // (X kept)
        LDA AZ.pL
        STA AZ.declL
        LDA AZ.pH
        STA AZ.declH
        TXA
        TAY
        DEY
        LDA #0
        loop
        {
            STA [AZ.decl], Y
            DEY
            if (MI) { break; }
        }
        LDY # dKind
        LDA AZ.kind
        STA [AZ.decl], Y
        INY                                  // dFile
        LDA AZ.file
        STA [AZ.decl], Y
        INY                                  // dLine
        LDA AZ.lineL
        STA [AZ.decl], Y
        INY
        LDA AZ.lineH
        STA [AZ.decl], Y
#ifdef MKU
        LDY # dName                          // (Writer: a declaration's name)
        LDA AZ.nameL
        STA [AZ.decl], Y
        INY
        LDA AZ.nameH
        STA [AZ.decl], Y
#endif
        // append to the name's chain: AZ.p walks its links (the name's decls, then each next;
        // a declaration is never below 0x4000, so a link is 0 when its high byte is)
        CLC
        LDA AZ.nameL
        ADC # oDecls
        STA AZ.pL
        LDA AZ.nameH
        ADC #0
        STA AZ.pH
        loop
        {
            LDY #1
            LDA [AZ.p], Y
            if (Z) { break; }
            TAX
            LDA [AZ.p]
            STA AZ.pL
            STX AZ.pH
        }
        LDA AZ.declH
        STA [AZ.p], Y
        LDA AZ.declL
        STA [AZ.p]
#ifdef MKU
        Writer.NewDecl();                    // the unit mku builds: its declarations, in order
#endif
    }

#ifndef MKU
    overlay 0;
#endif
    // Prints the name entry AZ.name's characters.
    PrintName()
    {
        LDY # oLen
        LDA [AZ.name], Y
        STA AZ.t0
        LDY # oChars
        loop
        {
            LDA AZ.t0
            if (Z) { break; }
            LDA [AZ.name], Y
            PHY
            Print.Char();
            PLY
            INY
            DEC AZ.t0
        }
    }
}

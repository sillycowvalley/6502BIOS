unit Writer
{
    friend Mku, Driver, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // mku's image writer: a unit's pre-built image (Docs/AsmUnits.md), as the IDE's
    // UnitImage.Build makes it, from asm's own reading, declarations and code. mku (mku.asm) is
    // asm's units with MKU defined: their #ifdef MKU parts call this unit.
    //
    // mku reads Definitions (or, in a folder named c, its czp.asm), then the unit, as a
    // program would use them. While it reads, it notes what the unit's #if lines look at, its
    // uses lines, every #define and which file uses which. Then it works out each constant
    // and member of the unit, and compiles every method, string and array into the token store
    // with asm's own code (Gen) at address 0, noting each place that takes an address (a
    // relocation) and what each body uses. Last it numbers the targets and names and writes
    // the image: the header, the symbols looked at, the names, the block and its fixes.
    //
    // It refuses (writes nothing and says why) what the IDE refuses: a program or bank unit, a
    // unit that #defines or #undefs, or looks at a symbol that a unit it uses changes, a name of
    // another unit without its unit, a constant that depends on an address, an operand that is
    // not an address plus a constant (or its low or high byte), BIT ZP.EmulatorPCL, a long
    // branch in an inline method; and asm's own errors (switch jump tables, label tables).

    const string msgNo       = ": no image: ";
    const string msgProgram  = "a program\n";
    const string msgBank     = "a bank unit\n";
    const string msgNoUnit   = "no unit\n";
    const string msgDefines  = "it #defines or #undefs a symbol\n";
    const string msgChanged  = "it looks at a symbol that a unit it uses changes\n";
    const string msgForeign  = "a name of another unit without its unit\n";
    const string msgConst    = "a constant that depends on an address\n";
    const string msgOperand  = "an operand that is not an address plus a constant\n";
    const string msgZeroPage = "a zero page operand that is an address\n";
    const string msgPcl      = "BIT ZP.EmulatorPCL\n";
    const string msgLong     = "an inline method with a long branch\n";
    const string msgReturn   = "an inline method with 'return'\n";
    const string msgMany     = "too many names, references or uses\n";
    const string msgTooBig   = "too big\n";
    const string msgNotFound = "file not found: ";
    const string msgWhere    = "not a unit in /usr/include\n";

    // CPU_65C02S, as a program defines it
    const byte[] cpuDefine = { 10, "CPU_65C02S" };
    // the unit read first: Definitions, or a C runtime unit's CZP
    const string definitions = "/usr/include/system/definitions.asm";
    const string czp = "czp.asm";

    // ---- RAM: 0xC000-0xCFFF (AZ.symStart is 0xC000 in mku) ----
    const uint mode       = 0xC000; // 1 while the unit's code and data go into the token store
    const uint targetFile = 0xC001; // the unit's file (0xFF: not opened yet)
    const uint targetName = 0xC002; // its path's name entry (2)
    const uint unitDecl   = 0xC004; // its unit declaration (2)
    const uint top        = 0xC006; // 1 while mku opens a file itself (no file uses it)
    const uint addrDecl   = 0xC007; // the method or data an operand's value used (2)
    const uint addrMany   = 0xC009; // not 0: it used more than one
    const uint exprTok    = 0xC00A; // where the operand's expression starts (2)
    const uint inlineBody = 0xC00C; // 1 while an inline method is compiled on its own
    const uint bodyStart  = 0xC00D; // the body being compiled: its record (2)
    const uint nRel       = 0xC00F; // its relocations
    const uint nUse       = 0xC010; // what it uses
    const uint usesEnd    = 0xC011; // bytes in usesEv
    const uint nTests     = 0xC012;
    const uint nDefs      = 0xC013;
    const uint nEdges     = 0xC014;
    const uint declStart  = 0xC015; // the unit's declarations in the token store (2)
    const uint declEnd    = 0xC017; // (2)
    const uint bodies     = 0xC019; // the first body record (2)
    const uint bodiesEnd  = 0xC01B; // (2)
    const uint nTargets   = 0xC01D;
    const uint names      = 0xC01E; // the names, in the token store (2)
    const uint nNames     = 0xC020; // (2)
    const uint evSize     = 0xC022; // the events' bytes (2)
    const uint pos        = 0xC024; // where the block is (2)
    const uint nextBody   = 0xC026; // the next body's place in the block (2)
    const uint bodyRec    = 0xC028; // the next body record (2)
    const uint phase      = 0xC02A; // 0: sizes and names, 1: the block, 2: its fixes
    const uint wsz        = 0xC02B; // a relocation's bytes (1 or 2)
    const uint vform      = 0xC02C; // its form: 0 both bytes, 1 the low byte, 2 the high byte
    const uint vk         = 0xC02D; // its addend (2)
    const uint wtgt       = 0xC02F; // its target (2)
    const uint va         = 0xC031; // a probe's address (2)
    const uint vv         = 0xC033; // the value there (2)
    const uint v0         = 0xC035; // the high byte's value at 0x4000
    const uint lo         = 0xC036; // the step search (2 each)
    const uint hi         = 0xC038;
    const uint nodes0     = 0xC03A;
    const uint declPtr    = 0xC03B; // (2)
    const uint evIndex    = 0xC03D;
    const uint fixCount   = 0xC03E; // (2)
    const uint blockLen   = 0xC040; // (2)
    const uint total      = 0xC042; // bytes written (2)
    const uint done       = 0xC044; // a body's bytes before the next relocation (2)
    const uint rsize      = 0xC046; // a body record's code bytes (2)
    const uint rn         = 0xC048; // its relocations
    const uint ru         = 0xC049; // what it uses
    const uint sweep      = 0xC04A; // uses: 0 the methods, 1 the data
    const uint closure    = 0xC04C; // the files the unit reaches through uses (4: a bit each)
    const uint changed    = 0xC050;
    const uint tmp        = 0xC051; // (2)
    const uint folded     = 0xC053; // the files whose constants, members or inline methods the
                                    // unit's values and code took (4: a bit each)
    const uint zpSave     = 0xC080; // zero page 0x60-0xDF while an operand is probed (128)
    const uint usesEv     = 0xC100; // the unit's uses: line (2), length, the path as written
    const uint tstF       = 0xBE00; // the symbols each file's #if lines look at (128): the file,
    const uint tstL       = 0xBE80; // its name entry,
    const uint tstH       = 0xBF00;
    const uint tstS       = 0xBF80; // and 1 if it was defined
    const uint depF       = 0xC200; // the units the image depends on (8): file,
    const uint depSum     = 0xC208; // and its size, A and B (6 each)
    const uint nDeps      = 0xC238;
    const uint outT       = 0xC240; // the symbols written: their numbers in tstF ... (128)
    const uint nOutT      = 0xC2C0;
    const uint goodDeps   = 0xC300; // good(): an image's units: path, 0, size, A, B (256)
    const uint defF       = 0xC2C0; // each #define or #undef (48): its file, the name entry
    const uint defL       = 0xC2F0;
    const uint defH       = 0xC320;
    const uint edgeF      = 0xC350; // each uses (88): the file, the file it uses
    const uint edgeT      = 0xC3A8;
    const uint relOffL    = 0xC400; // the body's relocations (255): offset, form, addend,
    const uint relOffH    = 0xC500; // target
    const uint relForm    = 0xC600;
    const uint relAddL    = 0xC700;
    const uint relAddH    = 0xC800;
    const uint relTgtL    = 0xC900;
    const uint relTgtH    = 0xCA00;
    const uint useL       = 0xCB00; // what the body uses (255), in the order it is used
    const uint useH       = 0xCC00;
    const uint tpath      = 0xCD00; // the unit's path (128)
    const uint tgtL       = 0xC400; // after the bodies: the targets (255)
    const uint tgtH       = 0xC500;
    // what lasts from one unit to the next (mku with no unit)
    const uint batch      = 0xCD80; // 1: every unit in /usr/include
    const uint made       = 0xCD81; // 1 once the unit's image is written
    const uint nCand      = 0xCD82; // the units to look at
    const uint candEnd    = 0xCD83; // the end of their list (2)
    const uint entryNo    = 0xCD85; // a folder's next entry (2)
    const uint folderAt   = 0xCD87; // the folder being listed (2)
    const uint hdr        = 0xCD89; // an image's header (9)
    const uint cSize      = 0xCD92; // not zero: the folder is the C runtime's (5,000 bytes, UnitImage.MinCSource)
    const uint candBuf    = 0xCDA0; // each unit: 1 if its image is good, then its path, 0
    const uint candTop    = 0xCFF0;

    // zero page (free for applets, below asm's)
    const byte wp  = 0x5A;
    const byte wpL = 0x5A;
    const byte wpH = 0x5B;

    // the addresses an operand is tried at (as UnitImage's probes)
    const uint[] probes = { 0x2000, 0x2001, 0x20FF, 0x2100, 0x37C5, 0x4E00, 0x6A13, 0xBFFF };
    const byte[] bits = { 1, 2, 4, 8, 16, 32, 64, 128 };

    // ---- the build ----

    // Reads the unit (AZ.argPath) after Definitions or CZP, makes its declarations and writes
    // its image. (Driver.Build: again from here without images, Driver.NoImages.)
    Build()
    {
        STZ AZ.vsp
        STZ AZ.eval
        STZ AZ.nodes
        STZ AZ.lastCall
        LDA AZ.baseL
        STA AZ.tokWL
        LDA AZ.baseH
        STA AZ.tokWH
        STZ AZ.symTopL
        LDA #(AZ.symStart / 256)
        STA AZ.symTopH
        Names.Initialize();
        LDA AZ.noImg
        if (Z) { Source.ImageIndex(); }
        LDX #0x7F
        loop
        {
            STZ mode, X
            DEX
            if (MI) { break; }
        }
        LDA #0xFF
        STA targetFile
        LDA #(cpuDefine % 256)
        STA AZ.qL
        LDA #(cpuDefine / 256)
        STA AZ.qH
        Names.internCounted();
        LDY # Names.oFlags
        LDA [AZ.name], Y
        ORA #1
        STA [AZ.name], Y
        unitPath();
        where();
        // reading, as Source.ReadProgram starts it
        STZ AZ.fDepth
        STZ AZ.fBody
        STZ AZ.fDrop
        STZ AZ.fParen
        STZ AZ.nFiles
        STZ AZ.inComment
        STZ AZ.condSP
        LDA #1
        STA AZ.active
        contextPath();
        LDA #1
        STA top
        Source.processFile();
        LDX #0                                // the unit
        loop
        {
            LDA tpath, X
            STA AZ.pathBuf, X
            if (Z) { break; }
            INX
        }
        LDA #1
        STA top
        Source.processFile();
        LDA # Store.Tk.Eof
        Store.Put();
        LDA AZ.tokWL                          // (no declarations yet)
        STA declStart
        STA declEnd
        LDA AZ.tokWH
        STA declStart+1
        STA declEnd+1
        // the declarations: each file's
        STZ AZ.progUnitL
        STZ AZ.progUnitH
        Store.Start();
        loop
        {
            Store.Kind();
            CMP # Store.Tk.File
            if (Z) { Decls.parseFile(); continue; }
            CMP # Store.Tk.Image
            if (Z) { Decls.usedImage(); continue; }
            break;
        }
        write();
    }

    // pathBuf = the unit's full path (as asm finds a program), as it opens; targetName = its
    // name entry, tpath a copy.
    unitPath()
    {
        STZ AZ.t0
        LDA [AZ.argPath]
        CMP #'/'
        if (NZ)
        {
            LDA #(AZ.pathBuf % 256)
            STA ZP.IDXL
            LDA #(AZ.pathBuf / 256)
            STA ZP.IDXH
            LDA #120
            File.DirName();
            Source.pathLen();
            LDA #'/'
            STA AZ.pathBuf, X
            INX
            STX AZ.t0
        }
        LDA AZ.argPathL
        STA AZ.pL
        LDA AZ.argPathH
        STA AZ.pH
        LDX AZ.t0
        Source.AppendPath();
        Source.addExtension();
        Source.normalise();
        Source.openAny();
        if (NC)
        {
            LDA #(msgNotFound % 256)
            LDY #(msgNotFound / 256)
            Driver.PrintAY();
            LDA #(AZ.pathBuf % 256)
            LDY #(AZ.pathBuf / 256)
            Driver.PrintAY();
            Print.NewLine();
            STZ ZP.LastError
            Driver.Stop();
        }
        Source.pathLen();
        STX AZ.len
        LDX #0
        loop
        {
            LDA AZ.pathBuf, X
            STA tpath, X
            if (Z) { break; }
            INX
        }
        LDA #(AZ.pathBuf % 256)
        STA AZ.qL
        LDA #(AZ.pathBuf / 256)
        STA AZ.qH
        Names.Intern();
        LDA AZ.nameL
        STA targetName
        LDA AZ.nameH
        STA targetName+1
    }

    // Refuses a unit that is not a .asm file in /usr/include (its image goes where that path
    // leads in /usr/lib: imagePath). pathBuf = the unit's path.
    where()
    {
        Source.endsAsm();
        if (C)
        {
            LDX #12
            loop
            {
                LDA AZ.pathBuf, X
                Source.lower();
                CMP Source.includeRoot, X
                if (NZ) { break; }
                DEX
                if (MI) { return; }
            }
        }
        LDA #(msgWhere % 256)
        LDY #(msgWhere / 256)
        refuse();
    }

    // pathBuf = the unit read first: czp.asm beside a unit in a folder named c, else
    // /usr/include/system/definitions.asm (pathBuf holds the unit's path).
    contextPath()
    {
        Source.pathLen();
        loop
        {
            DEX
            LDA AZ.pathBuf, X
            CMP #'/'
            if (Z) { break; }
        }
        CPX #2
        if (C)
        {
            LDA AZ.pathBuf-1, X
            ORA #0x20
            CMP #'c'
            if (Z)
            {
                LDA AZ.pathBuf-2, X
                CMP #'/'
                if (Z)
                {
                    LDY #0
                    loop
                    {
                        INX
                        LDA czp, Y
                        STA AZ.pathBuf, X
                        if (Z) { return; }
                        INY
                    }
                }
            }
        }
        LDX #0
        loop
        {
            LDA definitions, X
            STA AZ.pathBuf, X
            if (Z) { return; }
            INX
        }
    }

    // ---- while files are read (Source) ----

    // AZ.name = a file's path as it opened (processFile): is it the unit, and the file that
    // uses it (AZ.file) uses it.
    Opened()
    {
        LDX #0                                // its number: one read before has one
        loop
        {
            CPX AZ.nFiles
            if (Z) { break; }
            LDA AZ.fileLo, X
            CMP AZ.nameL
            if (Z)
            {
                LDA AZ.fileHi, X
                CMP AZ.nameH
                if (Z) { break; }
            }
            INX
        }
        LDA AZ.nameL
        CMP targetName
        if (Z)
        {
            LDA AZ.nameH
            CMP targetName+1
            if (Z) { STX targetFile }
        }
        LDA top
        if (NZ)
        {
            STZ top
            return;
        }
        LDY nEdges
        CPY #88
        if (Z) { many(); }
        LDA AZ.file
        STA edgeF, Y
        TXA
        STA edgeT, Y
        INC nEdges
    }

    // Y = where a uses line's path starts in lineBuf: the unit's uses, as written (Y kept).
    UsesLine()
    {
        LDA AZ.file
        CMP targetFile
        if (NZ) { return; }
        PHY
        STY AZ.t0
        loop                                  // its length
        {
            LDA AZ.lineBuf, Y
            if (Z) { break; }
            CMP #'"'
            if (Z) { break; }
            INY
        }
        TYA
        SEC
        SBC AZ.t0
        STA AZ.t1
        CMP #121                              // as UnitImage: a long uses path
        if (C) { many(); }
        CLC
        ADC #3
        ADC usesEnd
        if (C) { many(); }                    // more than 255 bytes of uses
        LDX usesEnd
        LDA AZ.lineL
        STA usesEv, X
        LDA AZ.lineH
        STA usesEv+1, X
        LDA AZ.t1
        STA usesEv+2, X
        INX
        INX
        INX
        LDY AZ.t0
        loop
        {
            LDA AZ.t1
            if (Z) { break; }
            LDA AZ.lineBuf, Y
            STA usesEv, X
            INX
            INY
            DEC AZ.t1
        }
        STX usesEnd
        PLY
    }

    // A = 1 if the name AZ.name is defined (an #if line of file AZ.file looked at it): each file's
    // first look at each symbol is kept. A is kept.
    Tested()
    {
        PHA
        LDX #0
        loop
        {
            CPX nTests
            if (Z) { break; }
            LDA tstL, X
            CMP AZ.nameL
            if (Z)
            {
                LDA tstH, X
                CMP AZ.nameH
                if (Z)
                {
                    LDA tstF, X
                    CMP AZ.file
                    if (Z) { PLA return; }
                }
            }
            INX
        }
        CPX #128
        if (Z) { many(); }
        LDA AZ.file
        STA tstF, X
        LDA AZ.nameL
        STA tstL, X
        LDA AZ.nameH
        STA tstH, X
        PLA
        STA tstS, X
        INC nTests
    }

    // AZ.name was #defined or #undefined in file AZ.file.
    Defined()
    {
        LDX nDefs
        CPX #48
        if (Z) { many(); }
        LDA AZ.file
        STA defF, X
        LDA AZ.nameL
        STA defL, X
        LDA AZ.nameH
        STA defH, X
        INC nDefs
    }

    // ---- while declarations are made (Decls, Names) ----

    // AZ.decl = a new declaration of AZ.name: the unit's go in a list, in order (with the name).
    NewDecl()
    {
        LDA AZ.file
        CMP targetFile
        if (NZ) { return; }
        LDA AZ.kind
        CMP # Names.Kind.Unit
        if (Z)
        {
            LDA AZ.declL
            STA unitDecl
            LDA AZ.declH
            STA unitDecl+1
        }
        LDA AZ.declL
        Store.Put();
        LDA AZ.declH
        Store.Put();
        Store.PutName();
        LDA AZ.tokWL
        STA declEnd
        LDA AZ.tokWH
        STA declEnd+1
    }

    // 'bank' after a unit's name
    Bank()
    {
        LDA AZ.file
        CMP targetFile
        if (Z)
        {
            LDA #(msgBank % 256)
            LDY #(msgBank / 256)
            refuse();
        }
    }

    // ---- while the unit's code is compiled (Gen, Expr) ----

    // AZ.decl = a method or data the body uses (Gen.MethodUsed, DataUsed): noted once, in order.
    Use()
    {
        LDA mode
        if (Z) { return; }
        LDX #0
        loop
        {
            CPX nUse
            if (Z) { break; }
            LDA useL, X
            CMP AZ.declL
            if (Z)
            {
                LDA useH, X
                CMP AZ.declH
                if (Z) { return; }
            }
            INX
        }
        CPX #255
        if (Z) { many(); }
        LDA AZ.declL
        STA useL, X
        LDA AZ.declH
        STA useH, X
        INC nUse
    }

    // Out: Z clear if a body's bytes are being written now (not sized).
    emitting()
    {
        LDA mode
        if (Z) { return; }
        LDA AZ.pass
    }

    // After a JSR's address (AZ.decl the method): a relocation.
    Call()
    {
        emitting();
        if (Z) { return; }
        STZ vform
        STZ vk
        STZ vk+1
        LDA AZ.declL
        STA wtgt
        LDA AZ.declH
        STA wtgt+1
        LDA #2
        addReloc();
    }

    // After a long branch's or jump's address (the label's offset, at address 0): a
    // relocation to the method itself, plus the offset.
    Jump()
    {
        emitting();
        if (Z) { return; }
        LDA inlineBody
        if (NZ)
        {
            LDA #(msgLong % 256)
            LDY #(msgLong / 256)
            refuse();
        }
        lastTwo();
        LDA [wp]
        STA vk
        LDY #1
        LDA [wp], Y
        STA vk+1
        STZ vform
        LDA AZ.methodL
        STA wtgt
        LDA AZ.methodH
        STA wtgt+1
        LDA #2
        addReloc();
    }

    // wp = the last two bytes written
    lastTwo()
    {
        SEC
        LDA AZ.tokWL
        SBC #2
        STA wpL
        LDA AZ.tokWH
        SBC #0
        STA wpH
    }

    // After a pre-built inline body's relocation (Gen.patch; AZ.q at it, AZ.decl its target):
    // the same relocation here.
    Patch()
    {
        emitting();
        if (Z) { return; }
        LDY #2
        LDA [AZ.q], Y
        STA vform
        INY
        LDA [AZ.q], Y
        STA vk
        INY
        LDA [AZ.q], Y
        STA vk+1
        LDA AZ.declL
        STA wtgt
        LDA AZ.declH
        STA wtgt+1
        LDA vform
        if (Z) { LDA #2 } else { LDA #1 }
        addReloc();
    }

    // After an array element (Gen.arrayElements; AZ.t3: Flag.Words for two bytes).
    Element()
    {
        LDX #1
        LDA AZ.t3
        AND # Names.Flag.Words
        if (NZ) { LDX #2 }
        Operand();
    }

    // X = the bytes of an operand just written (AZ.vflags bit 0: its value used an address):
    // a relocation, if it is an address plus a constant (2 bytes), or the low or high byte of
    // one (1 byte). It is evaluated again at other addresses (as UnitImage does).
    Operand()
    {
        emitting();
        if (Z) { return; }
        LDA AZ.vflags
        AND #1
        if (Z) { return; }
        STX wsz
        LDA addrMany
        if (NZ) { badOperand(); }
        LDA addrDecl
        STA wtgt
        STA wpL
        LDA addrDecl+1
        STA wtgt+1
        STA wpH
        // the target's address, kept while it is moved
        LDY # Names.dValue
        LDA [wp], Y
        PHA
        INY
        LDA [wp], Y
        PHA
        LDX #0x7F                             // asm's zero page, kept
        loop
        {
            LDA 0x60, X
            STA zpSave, X
            DEX
            if (MI) { break; }
        }
        form();
        LDX #0x7F
        loop
        {
            LDA zpSave, X
            STA 0x60, X
            DEX
            if (MI) { break; }
        }
        LDA addrDecl
        STA wpL
        LDA addrDecl+1
        STA wpH
        LDY #(Names.dValue + 1)
        PLA
        STA [wp], Y
        DEY
        PLA
        STA [wp], Y
        LDA wsz
        addReloc();
    }

    // vform and vk for the operand (wsz bytes), or a refusal.
    form()
    {
        LDA #0x30                             // at 0x3000: the addend
        STZ va
        STA va+1
        probe();
        LDA vv
        STA vk
        SEC
        LDA vv+1
        SBC #0x30
        STA vk+1
        LDA wsz
        CMP #2
        if (Z)
        {
            STZ vform                         // an address plus vk, wherever it is?
            LDX #0
            loop
            {
                probeX();
                SEC
                LDA vv
                SBC va
                STA tmp
                LDA vv+1
                SBC va+1
                CMP vk+1
                if (NZ) { badOperand(); }
                LDA tmp
                CMP vk
                if (NZ) { badOperand(); }
                INX
                INX
                CPX #16
                if (Z) { return; }
            }
        }
        STZ vk+1                              // its low byte?
        LDA #1
        STA vform
        LDX #0
        loop
        {
            probeX();
            SEC
            LDA vv
            SBC va
            CMP vk
            if (NZ) { break; }
            INX
            INX
            CPX #16
            if (Z) { return; }
        }
        // its high byte: (address + k) / 256. k's low byte from where the value steps up
        // after 0x4000 (the first of 1-255, found by halves), then its high byte
        LDA #2
        STA vform
        STZ va
        LDA #0x40
        STA va+1
        probe();
        LDA vv
        STA v0
        LDA #1
        STA lo
        STZ lo+1
        STZ hi
        LDA #1
        STA hi+1                              // 256: no step
        loop
        {
            LDA lo
            CMP hi
            LDA lo+1
            SBC hi+1
            if (C) { break; }                 // lo >= hi
            CLC                               // va = 0x4000 + (lo + hi) / 2
            LDA lo
            ADC hi
            STA va
            LDA lo+1
            ADC hi+1
            LSR A
            ROR va
            CLC
            ADC #0x40
            STA va+1
            probe();
            LDA vv
            CMP v0
            if (NZ)
            {
                LDA va
                STA hi
                LDA va+1
                SEC
                SBC #0x40
                STA hi+1
            }
            else
            {
                CLC
                LDA va
                ADC #1
                STA lo
                LDA va+1
                ADC #0
                SEC
                SBC #0x40
                STA lo+1
            }
        }
        // kLow = (256 - step) & 0xFF (0 if none); m = v0 - 0x40 (0x4000 + kLow < 0x4100)
        SEC
        LDA #0
        SBC lo
        STA vk
        SEC
        LDA v0
        SBC #0x40
        STA vk+1
        LDX #0                                // (address + k) / 256 everywhere?
        loop
        {
            probeX();
            CLC
            LDA va
            ADC vk
            LDA va+1
            ADC vk+1
            CMP vv
            if (NZ) { badOperand(); }
            INX
            INX
            CPX #16
            if (Z) { return; }
        }
    }

    badOperand()
    {
        LDA #(msgOperand % 256)
        LDY #(msgOperand / 256)
        refuse();
    }

    // X = 2 x a probe's number: va = it, vv = the operand's value there (X kept).
    probeX()
    {
        LDA probes, X
        STA va
        LDA probes+1, X
        STA va+1
        PHX
        probe();
        PLX
    }

    // vv = the operand's value (16 bits) with its target at va.
    probe()
    {
        LDA addrDecl
        STA wpL
        LDA addrDecl+1
        STA wpH
        LDY # Names.dValue
        LDA va
        STA [wp], Y
        INY
        LDA va+1
        STA [wp], Y
        LDA exprTok
        STA AZ.tokL
        LDA exprTok+1
        STA AZ.tokH
        STZ AZ.eval
        STZ AZ.vflags
        Expr.level0();
        Expr.pop();
        LDA AZ.val0
        STA vv
        LDA AZ.val1
        STA vv+1
    }

    // A = the bytes just written that take an address (wsz): they become 0, and the body has a
    // relocation there (vform, vk, wtgt).
    addReloc()
    {
        STA wsz
        LDY nRel
        CPY #255
        if (Z) { many(); }
        SEC
        LDA AZ.tokWL
        SBC wsz
        STA wpL
        LDA AZ.tokWH
        SBC #0
        STA wpH
        LDA #0
        STA [wp]
        LDX wsz
        CPX #2
        if (Z)
        {
            LDY #1
            STA [wp], Y
            LDY nRel
        }
        SEC                                   // its offset: - the record's start - 3
        LDA wpL
        SBC bodyStart
        STA tmp
        LDA wpH
        SBC bodyStart+1
        STA tmp+1
        SEC
        LDA tmp
        SBC #3
        STA relOffL, Y
        LDA tmp+1
        SBC #0
        STA relOffH, Y
        LDA vform
        STA relForm, Y
        LDA vk
        STA relAddL, Y
        LDA vk+1
        STA relAddH, Y
        LDA wtgt
        STA relTgtL, Y
        LDA wtgt+1
        STA relTgtH, Y
        INC nRel
    }

    // After an expression that must not use an address (a bit branch's zero page byte, a case).
    NoAddress()
    {
        LDA mode
        if (Z) { return; }
        LDA AZ.vflags
        AND #1
        if (Z) { return; }
        LDA #(msgZeroPage % 256)
        LDY #(msgZeroPage / 256)
        refuse();
    }

    // 'return': not in an inline method
    Return()
    {
        LDA mode
        if (Z) { return; }
        LDA AZ.inlineD
        if (Z) { return; }
        LDA #(msgReturn % 256)
        LDY #(msgReturn / 256)
        refuse();
    }

    // Expr.Eval starts: where, and no address used yet.
    Eval()
    {
        LDA AZ.tokL
        STA exprTok
        LDA AZ.tokH
        STA exprTok+1
        STZ addrDecl
        STZ addrDecl+1
        STZ addrMany
    }

    // Expr.address: AZ.decl's address is used.
    Address()
    {
        LDA addrDecl+1
        if (Z)
        {
            LDA AZ.declL
            STA addrDecl
            LDA AZ.declH
            STA addrDecl+1
            return;
        }
        LDA AZ.declL
        CMP addrDecl
        if (Z)
        {
            LDA AZ.declH
            CMP addrDecl+1
            if (Z) { return; }
        }
        INC addrMany
    }

    // Expr.Find found a one-part name in another unit than the current one: not in the unit's
    // code. Out: C set.
    Foreign()
    {
        LDA mode
        if (NZ)
        {
            LDA #(msgForeign % 256)
            LDY #(msgForeign / 256)
            refuse();
        }
        SEC
    }

    // Expr.Find starts (the current token is a name): ZP.EmulatorPCL in the unit's code is
    // refused (RELEASE drops it).
    Pcl()
    {
        LDA mode
        if (Z) { return; }
        LDA AZ.unitL
        CMP unitDecl
        if (NZ) { return; }
        LDA AZ.unitH
        CMP unitDecl+1
        if (NZ) { return; }
        Store.IdFirst();                      // A = parts: the last one
        DEC A
        Store.IdPart();
        LDA AZ.nameL
        CMP AZ.keywords + Names.Kw.EmulatorPCL * 2
        if (NZ) { return; }
        LDA AZ.nameH
        CMP AZ.keywords + Names.Kw.EmulatorPCL * 2 + 1
        if (NZ) { return; }
        LDA #(msgPcl % 256)
        LDY #(msgPcl / 256)
        refuse();
    }

    // ---- writing the image ----

    // The unit is read and declared: its image, or why not.
    write()
    {
        LDA unitDecl+1
        if (Z)
        {
            LDA #(msgNoUnit % 256)
            LDY #(msgNoUnit / 256)
            refuse();
        }
        LDA unitDecl
        CMP AZ.progUnitL
        if (Z)
        {
            LDA unitDecl+1
            CMP AZ.progUnitH
            if (Z)
            {
                LDA #(msgProgram % 256)
                LDY #(msgProgram / 256)
                refuse();
            }
        }
        symbols();
        // each declaration's value, or its body
        LDA #1
        STA mode
        LDA AZ.tokWL
        STA bodies
        LDA AZ.tokWH
        STA bodies+1
        LDA declStart
        STA declPtr
        LDA declStart+1
        STA declPtr+1
        loop
        {
            nextDecl();
            if (NC) { break; }
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Const
            if (Z)
            {
                STZ AZ.vflags
                Expr.ValueOf();
                LDA AZ.vflags
                AND #1
                if (NZ)
                {
                    LDA #(msgConst % 256)
                    LDY #(msgConst / 256)
                    refuse();
                }
                continue;
            }
            CMP # Names.Kind.Member
            if (Z) { Expr.ValueOf(); continue; }
            CMP # Names.Kind.Method
            if (Z) { method(); continue; }
            if (C) { data(); }
        }
        STZ mode
        LDA AZ.tokWL
        STA bodiesEnd
        LDA AZ.tokWH
        STA bodiesEnd+1
        dependsOn();
        collect();
        // names: the declarations', then the target table's
        LDA AZ.tokWL
        STA names
        LDA AZ.tokWH
        STA names+1
        STZ nNames
        STZ nNames+1
        STZ fixCount
        STZ fixCount+1
        STZ phase
        events();
        table();
        LDA nNames+1                          // at most 512 names (asm's table)
        CMP #2
        if (C)
        {
            if (NZ) { many(); }
            LDA nNames
            if (NZ) { many(); }
        }
        // the block: the events, the table (4 a target), the bodies
        LDA nTargets
        STZ tmp+1
        ASL A
        ROL tmp+1
        ASL A
        ROL tmp+1
        CLC
        ADC evSize
        STA tmp
        LDA tmp+1
        ADC evSize+1
        STA tmp+1
        CLC
        LDA tmp
        ADC blockLen
        STA blockLen
        LDA tmp+1
        ADC blockLen+1
        STA blockLen+1
        if (MI)
        {
            LDA #(msgTooBig % 256)
            LDY #(msgTooBig / 256)
            refuse();
        }
        checksum();
        open();
        // the header: "HU", 1, the source's size, A and B
        LDA #'H'
        out();
        LDA #'U'
        out();
        LDA #3                                // UnitImage.Version
        out();
        LDX #0
        loop
        {
            LDA AZ.w8, X
            out();
            INX
            CPX #4
            if (Z) { break; }
        }
        LDA AZ.w12
        out();
        LDA AZ.w12+1
        out();
        // the symbols looked at (the unit's, then those of the units it depends on): 1 if it
        // was defined, the name
        LDA nOutT
        out();
        LDY #0
        loop
        {
            CPY nOutT
            if (Z) { break; }
            LDX outT, Y
            LDA tstS, X
            out();
            LDA tstL, X
            STA AZ.nameL
            LDA tstH, X
            STA AZ.nameH
            PHY
            outName();
            PLY
            INY
        }
        // the units it depends on: each one's path, size, A and B
        LDA nDeps
        out();
        LDY #0
        loop
        {
            CPY nDeps
            if (Z) { break; }
            LDX depF, Y
            LDA AZ.fileLo, X
            STA AZ.nameL
            LDA AZ.fileHi, X
            STA AZ.nameH
            PHY
            outName();
            PLY
            TYA                               // 6 x Y
            ASL A
            STA tmp
            ASL A
            CLC
            ADC tmp
            TAX
            LDA #6
            STA tmp
            loop
            {
                LDA depSum, X
                out();
                INX
                DEC tmp
                if (Z) { break; }
            }
            INY
        }
        // the names
        LDA nNames
        out();
        LDA nNames+1
        out();
        LDA names
        STA AZ.sL
        LDA names+1
        STA AZ.sH
        LDA nNames
        STA AZ.w0
        LDA nNames+1
        STA AZ.w0+1
        loop
        {
            LDA AZ.w0
            ORA AZ.w0+1
            if (Z) { break; }
            LDA AZ.w0
            if (Z) { DEC AZ.w0+1 }
            DEC AZ.w0
            LDA [AZ.s]
            STA AZ.nameL
            LDY #1
            LDA [AZ.s], Y
            STA AZ.nameH
            outName();
            CLC                                 // the next entry (the list may start at an odd address)
            LDA AZ.sL
            ADC #2
            STA AZ.sL
            if (C) { INC AZ.sH }
        }
        // the block
        LDA blockLen
        out();
        LDA blockLen+1
        out();
        LDA #1
        STA phase
        events();
        table();
        bodiesOut();
        // its fixes
        LDA fixCount
        out();
        LDA fixCount+1
        out();
        LDA #2
        STA phase
        events();
        table();
        bodiesOut();
        close();
        LDA #1
        STA made
        LDA batch
        if (Z) { listAdd(); }               // one unit: it is listed
    }

    // AZ.decl = the next of the unit's declarations (AZ.name its name). Out: C clear at the end.
    nextDecl()
    {
        LDA declPtr
        CMP declEnd
        LDA declPtr+1
        SBC declEnd+1
        if (C) { CLC return; }
        LDA declPtr
        STA wpL
        LDA declPtr+1
        STA wpH
        LDY #0
        LDA [wp], Y
        STA AZ.declL
        INY
        LDA [wp], Y
        STA AZ.declH
        INY
        LDA [wp], Y
        STA AZ.nameL
        INY
        LDA [wp], Y
        STA AZ.nameH
        CLC
        LDA declPtr
        ADC #4
        STA declPtr
        if (C) { INC declPtr+1 }
        SEC
    }

    // The unit must not #define or #undef, nor look at a symbol that a unit it reaches through
    // uses does (as UnitImage).
    symbols()
    {
        STZ closure
        STZ closure+1
        STZ closure+2
        STZ closure+3
        LDX targetFile
        setBit();
        loop
        {
            STZ changed
            LDY #0
            loop
            {
                CPY nEdges
                if (Z) { break; }
                LDX edgeF, Y
                isBit();
                if (NZ)
                {
                    LDX edgeT, Y
                    isBit();
                    if (Z)
                    {
                        LDX edgeT, Y
                        setBit();
                        INC changed
                    }
                }
                INY
            }
            LDA changed
            if (Z) { break; }
        }
        LDY #0
        loop
        {
            CPY nDefs
            if (Z) { return; }
            LDA defF, Y
            CMP targetFile
            if (Z)
            {
                LDA #(msgDefines % 256)
                LDY #(msgDefines / 256)
                refuse();
            }
            TAX
            isBit();
            if (NZ)
            {
                LDX #0
                loop
                {
                    CPX nTests
                    if (Z) { break; }
                    LDA tstF, X                   // the unit's own
                    CMP targetFile
                    if (NZ) { INX continue; }
                    LDA tstL, X
                    CMP defL, Y
                    if (Z)
                    {
                        LDA tstH, X
                        CMP defH, Y
                        if (Z)
                        {
                            LDA #(msgChanged % 256)
                            LDY #(msgChanged / 256)
                            refuse();
                        }
                    }
                    INX
                }
            }
            INY
        }
    }

    // X = a file: Out: Z clear if it is in the closure (Y kept).
    isBit()
    {
        PHY
        TXA
        AND #7
        TAY
        TXA
        LSR A
        LSR A
        LSR A
        TAX
        LDA closure, X
        AND bits, Y
        PLY
        CMP #0
    }

    // X = a file: it is in the closure (Y kept).
    setBit()
    {
        PHY
        TXA
        AND #7
        TAY
        TXA
        LSR A
        LSR A
        LSR A
        TAX
        LDA closure, X
        ORA bits, Y
        STA closure, X
        PLY
    }

    // AZ.decl = a method: its body.
    method()
    {
        startBody();
        LDY # Names.dState
        LDA [AZ.decl], Y
        AND # Names.Flag.Inline
        STA inlineBody
        LDA AZ.declL
        STA AZ.methodL
        LDA AZ.declH
        STA AZ.methodH
        Gen.size();
        STZ AZ.addrL
        STZ AZ.addrH
        LDA AZ.nodes
        STA nodes0
        LDA # Gen.Pass.Emitting
        STA AZ.pass
        Gen.body();
        Opt.Done();
        STZ inlineBody
        SEC
        LDA AZ.nodes
        SBC nodes0
        finishBody();
    }

    // AZ.decl = a string or an array: its bytes.
    data()
    {
        startBody();
        LDY # Names.dKind
        LDA [AZ.decl], Y
        CMP # Names.Kind.String
        if (Z) { Gen.stringBytes(); }
        else
        {
            LDA # Gen.Pass.Emitting
            STA AZ.pass
            Gen.arrayElements();
        }
        LDA #0
        finishBody();
    }

    // A body's record starts: its size and instructions (filled in by finishBody).
    startBody()
    {
        LDA AZ.tokWL
        STA bodyStart
        LDA AZ.tokWH
        STA bodyStart+1
        LDA #0
        Store.Put();
        Store.Put();
        Store.Put();
        STZ nRel
        STZ nUse
    }

    // A = the body's instructions: its size and them at its start, then its relocations and
    // what it uses.
    finishBody()
    {
        PHA
        LDA bodyStart
        STA wpL
        LDA bodyStart+1
        STA wpH
        CLC                                   // size = tokW - (start + 3)
        LDA wpL
        ADC #3
        STA tmp
        LDA wpH
        ADC #0
        STA tmp+1
        SEC
        LDA AZ.tokWL
        SBC tmp
        STA [wp]
        LDA AZ.tokWH
        SBC tmp+1
        LDY #1
        STA [wp], Y
        INY
        PLA
        STA [wp], Y
        LDA nRel
        Store.Put();
        LDX #0
        loop
        {
            CPX nRel
            if (Z) { break; }
            LDA relOffL, X
            Store.Put();
            LDA relOffH, X
            Store.Put();
            LDA relForm, X
            Store.Put();
            LDA relAddL, X
            Store.Put();
            LDA relAddH, X
            Store.Put();
            LDA relTgtL, X
            Store.Put();
            LDA relTgtH, X
            Store.Put();
            INX
        }
        LDA nUse
        Store.Put();
        LDX #0
        loop
        {
            CPX nUse
            if (Z) { break; }
            LDA useL, X
            Store.Put();
            LDA useH, X
            Store.Put();
            INX
        }
    }

    // ---- body records: size (2), instructions, code, relocations (n, 7 each: offset, form,
    // addend, target), uses (n, 2 each) ----

    // AZ.p = a record: rsize, rn, ru; AZ.q = its relocations' count, AZ.r = its uses' count;
    // tmp = its size in the block (9 + code + 1 + 6 relocations + 2 + 1 + uses).
    record()
    {
        LDA [AZ.p]
        STA rsize
        LDY #1
        LDA [AZ.p], Y
        STA rsize+1
        CLC
        LDA AZ.pL
        ADC #3
        STA AZ.qL
        LDA AZ.pH
        ADC #0
        STA AZ.qH
        CLC
        LDA AZ.qL
        ADC rsize
        STA AZ.qL
        LDA AZ.qH
        ADC rsize+1
        STA AZ.qH
        LDA [AZ.q]
        STA rn
        STA tmp                               // r = q + 1 + 7 n
        STZ tmp+1
        ASL A
        ROL tmp+1
        ASL A
        ROL tmp+1
        ASL A
        ROL tmp+1                             // 8 n
        SEC
        SBC rn
        STA tmp
        LDA tmp+1
        SBC #0
        STA tmp+1                             // 7 n
        SEC
        LDA AZ.qL
        ADC tmp
        STA AZ.rL
        LDA AZ.qH
        ADC tmp+1
        STA AZ.rH
        LDA [AZ.r]
        STA ru
        // its size in the block: 13 + code + 6 n + uses
        sixN();
        CLC
        LDA tmp
        ADC rsize
        STA tmp
        LDA tmp+1
        ADC rsize+1
        STA tmp+1
        CLC
        LDA tmp
        ADC ru
        STA tmp
        LDA tmp+1
        ADC #0
        STA tmp+1
        CLC
        LDA tmp
        ADC #13
        STA tmp
        if (C) { INC tmp+1 }
    }

    // tmp = 6 x rn (a record's relocations' bytes in the block)
    sixN()
    {
        STZ tmp+1
        LDA rn
        ASL A
        ROL tmp+1                             // 2 n
        CLC
        ADC rn
        STA tmp
        LDA tmp+1
        ADC #0
        STA tmp+1                             // 3 n
        ASL tmp
        ROL tmp+1                             // 6 n
    }

    // AZ.p = a record: AZ.p = the next one.
    nextRecord()
    {
        LDA ru                                // r + 1 + 2 uses
        ASL A
        STA AZ.pL
        LDA #0
        ROL A
        STA AZ.pH
        SEC
        LDA AZ.pL
        ADC AZ.rL
        STA AZ.pL
        LDA AZ.pH
        ADC AZ.rH
        STA AZ.pH
    }

    // Out: C clear when AZ.p is past the last record.
    moreRecords()
    {
        LDA AZ.pL
        CMP bodiesEnd
        LDA AZ.pH
        SBC bodiesEnd+1
        if (C) { CLC return; }
        SEC
    }

    // The targets: each body's relocations', then its methods and data, numbered as they come;
    // blockLen = the bodies' bytes in the block.
    collect()
    {
        STZ nTargets
        STZ blockLen
        STZ blockLen+1
        LDA bodies
        STA AZ.pL
        LDA bodies+1
        STA AZ.pH
        loop
        {
            moreRecords();
            if (NC) { return; }
            record();
            CLC
            LDA blockLen
            ADC tmp
            STA blockLen
            LDA blockLen+1
            ADC tmp+1
            STA blockLen+1
            LDA AZ.qL                         // its relocations' targets
            STA AZ.sL
            LDA AZ.qH
            STA AZ.sH
            LDX rn
            loop
            {
                CPX #0
                if (Z) { break; }
                PHX
                LDY #6
                LDA [AZ.s], Y
                STA AZ.declL
                INY
                LDA [AZ.s], Y
                STA AZ.declH
                target();
                CLC
                LDA AZ.sL
                ADC #7
                STA AZ.sL
                if (C) { INC AZ.sH }
                PLX
                DEX
            }
            STZ sweep
            loop
            {
                eachUse();
                if (NC) { break; }
                target();
            }
            nextRecord();
        }
    }

    // AZ.r = a record's uses: the next one (methods first, then data; sweep and AZ.s keep
    // the place; start with sweep 0). Out: C set and AZ.decl, or C clear at the end.
    eachUse()
    {
        LDA sweep
        AND #1
        if (Z)
        {
            LDA sweep
            if (Z)                            // a new walk: from the first
            {
                LDA #2
                STA sweep
                LDA ru
                STA AZ.t1
                CLC
                LDA AZ.rL
                ADC #1
                STA AZ.sL
                LDA AZ.rH
                ADC #0
                STA AZ.sH
            }
        }
        loop
        {
            LDA AZ.t1
            if (Z)
            {
                LDA sweep
                CMP #3
                if (Z) { CLC return; }        // both walks done
                LDA #3
                STA sweep
                LDA ru
                STA AZ.t1
                CLC
                LDA AZ.rL
                ADC #1
                STA AZ.sL
                LDA AZ.rH
                ADC #0
                STA AZ.sH
                continue;
            }
            DEC AZ.t1
            LDA [AZ.s]
            STA AZ.declL
            LDY #1
            LDA [AZ.s], Y
            STA AZ.declH
            CLC
            LDA AZ.sL
            ADC #2
            STA AZ.sL
            if (C) { INC AZ.sH }
            LDY # Names.dKind
            LDA [AZ.decl], Y
            CMP # Names.Kind.Method
            if (Z)
            {
                LDA sweep
                CMP #2
                if (Z) { SEC return; }        // a method, in the first walk
            }
            else
            {
                LDA sweep
                CMP #3
                if (Z) { SEC return; }        // data, in the second
            }
        }
    }

    // AZ.decl = a method or data a body refers to: Out: X = its number in the target table
    // (added if new).
    target()
    {
        LDX #0
        loop
        {
            CPX nTargets
            if (Z) { break; }
            LDA tgtL, X
            CMP AZ.declL
            if (Z)
            {
                LDA tgtH, X
                CMP AZ.declH
                if (Z) { return; }
            }
            INX
        }
        CPX #255
        if (Z) { many(); }
        LDA AZ.declL
        STA tgtL, X
        LDA AZ.declH
        STA tgtH, X
        INC nTargets
    }

    // ---- the block, in three walks (phase): 0 sizes and names, 1 its bytes, 2 its fixes ----

    // The events: the unit, then its declarations with its uses between them (by line), then
    // the end.
    events()
    {
        STZ pos
        STZ pos+1
        LDA bodies
        STA bodyRec
        LDA bodies+1
        STA bodyRec+1
        CLC                                   // the first body: after the events and the table
        LDA nTargets
        STZ nextBody+1
        ASL A
        ROL nextBody+1
        ASL A
        ROL nextBody+1
        ADC evSize
        STA nextBody
        LDA nextBody+1
        ADC evSize+1
        STA nextBody+1
        LDA declStart
        STA declPtr
        LDA declStart+1
        STA declPtr+1
        STZ evIndex
        nextDecl();
        declEvent();                          // the unit
        loop
        {
            LDA evIndex
            CMP usesEnd
            if (Z) { break; }
            loop                              // the declarations before the uses line
            {
                LDA declPtr
                CMP declEnd
                LDA declPtr+1
                SBC declEnd+1
                if (C) { break; }
                LDA declPtr
                STA wpL
                LDA declPtr+1
                STA wpH
                LDA [wp]
                STA AZ.declL
                LDY #1
                LDA [wp], Y
                STA AZ.declH
                LDX evIndex
                LDY # Names.dLine
                LDA [AZ.decl], Y
                CMP usesEv, X
                INY
                LDA [AZ.decl], Y
                SBC usesEv+1, X
                if (C) { break; }             // its line >= the uses line
                nextDecl();
                declEvent();
            }
            usesEvent();
        }
        loop
        {
            nextDecl();
            if (NC) { break; }
            declEvent();
        }
        LDA phase
        CMP #1
        if (Z)
        {
            LDA #0xF4
            out();
        }
        LDA #1
        addPos();
        LDA phase
        if (Z)
        {
            LDA pos
            STA evSize
            LDA pos+1
            STA evSize+1
        }
    }

    // AZ.decl, AZ.name = a declaration: its event (0xF0, kind, name, body, value, state,
    // its dName), 13 bytes.
    declEvent()
    {
        LDY # Names.dKind
        LDA [AZ.decl], Y
        STA AZ.kind
        LDA AZ.nameL                          // its dName: a member's enum, else its name
        STA AZ.sL
        LDA AZ.nameH
        STA AZ.sH
        LDA AZ.kind
        CMP # Names.Kind.Member
        if (Z)
        {
            LDY # Names.dName
            LDA [AZ.decl], Y
            STA AZ.sL
            INY
            LDA [AZ.decl], Y
            STA AZ.sH
        }
        LDA phase
        if (Z)
        {
            nameAdd();
            LDA AZ.sL
            STA AZ.nameL
            LDA AZ.sH
            STA AZ.nameH
            nameAdd();
            LDA #2
            addFixes();
            LDA AZ.kind
            CMP # Names.Kind.Method
            if (C)
            {
                LDA #4                        // its body pointer, and the body's three
                addFixes();
            }
        }
        else
        {
            CMP #1
            if (Z) { declBytes(); }
            else
            {
                LDA #2                        // its name
                nameFix();
                LDA AZ.kind
                CMP # Names.Kind.Method
                if (C)
                {
                    LDA #4                    // its body
                    posFix();
                }
                LDA #11                       // its dName
                nameFix();
            }
        }
        LDA AZ.kind
        CMP # Names.Kind.Method
        if (C)
        {
            LDA bodyRec                       // the next body
            STA AZ.pL
            LDA bodyRec+1
            STA AZ.pH
            record();
            CLC
            LDA nextBody
            ADC tmp
            STA nextBody
            LDA nextBody+1
            ADC tmp+1
            STA nextBody+1
            nextRecord();
            LDA AZ.pL
            STA bodyRec
            LDA AZ.pH
            STA bodyRec+1
        }
        LDA #13
        addPos();
    }

    // its event's bytes (phase 1)
    declBytes()
    {
        LDA #0xF0
        out();
        LDA AZ.kind
        out();
        nameIndex();                          // AZ.name
        LDA AZ.kind
        CMP # Names.Kind.Method
        if (C)
        {
            LDA nextBody                      // its body (before this one's size is added)
            out();
            LDA nextBody+1
            out();
            LDA #0                            // the value: 0, 0, its size
            out();
            out();
            LDA bodyRec
            STA AZ.pL
            LDA bodyRec+1
            STA AZ.pH
            LDA [AZ.p]
            out();
            LDY #1
            LDA [AZ.p], Y
            out();
            LDY # Names.dState                // its flags: Inline, NoOpt, Words; Prebuilt
            LDA [AZ.decl], Y
            AND #(Names.Flag.Inline | Names.Flag.NoOpt | Names.Flag.Words)
            ORA # Names.Flag.Prebuilt
            out();
        }
        else
        {
            LDA #0
            out();
            out();
            LDA AZ.kind
            CMP # Names.Kind.Unit
            if (Z)
            {
                LDA #0
                out();
                out();
                out();
                out();
                out();                        // its state
            }
            else
            {
                LDY # Names.dValue            // a constant's or member's value, Known
                loop
                {
                    LDA [AZ.decl], Y
                    out();
                    INY
                    CPY #(Names.dValue + 4)
                    if (Z) { break; }
                }
                LDA # Names.State.Known
                out();
            }
        }
        LDA AZ.sL
        STA AZ.nameL
        LDA AZ.sH
        STA AZ.nameH
        nameIndex();
    }

    // evIndex at the unit's next uses: its event (0xF1, length, the path, 0, 0).
    usesEvent()
    {
        LDX evIndex
        LDA usesEv+2, X
        STA AZ.t1
        LDA phase
        CMP #1
        if (Z)
        {
            LDA #0xF1
            out();
            LDA AZ.t1
            out();
            LDY AZ.t1
            loop
            {
                CPY #0
                if (Z) { break; }
                LDA usesEv+3, X
                out();
                INX
                DEY
            }
            LDA #0
            out();
            out();
        }
        CLC
        LDA AZ.t1
        ADC #4
        addPos();
        CLC
        LDA evIndex
        ADC AZ.t1
        ADC #3
        STA evIndex
    }

    // The target table: each target's unit's name and its name (2 + 2).
    table()
    {
        LDX #0
        loop
        {
            CPX nTargets
            if (Z) { return; }
            PHX
            LDA tgtL, X
            STA AZ.rL
            LDA tgtH, X
            STA AZ.rH
            LDA phase
            CMP #2
            if (Z)
            {
                LDA #0
                nameFix();
                LDA #2
                nameFix();
            }
            else
            {
                LDY # Names.dFile             // its unit's name (its file's unit)
                LDA [AZ.r], Y
                TAX
                LDA AZ.fileUnitLo, X
                STA AZ.pL
                LDA AZ.fileUnitHi, X
                STA AZ.pH
                LDY # Names.dName
                LDA [AZ.p], Y
                STA AZ.nameL
                INY
                LDA [AZ.p], Y
                STA AZ.nameH
                nameUse();
                LDY # Names.dName             // its name
                LDA [AZ.r], Y
                STA AZ.nameL
                INY
                LDA [AZ.r], Y
                STA AZ.nameH
                nameUse();
                LDA phase
                if (Z)
                {
                    LDA #2
                    addFixes();
                }
            }
            LDA #4
            addPos();
            PLX
            INX
        }
    }

    // AZ.name: added to the names (phase 0) or its number written (phase 1)
    nameUse()
    {
        LDA phase
        if (Z) { nameAdd(); return; }
        nameIndex();
    }

    // The bodies (phases 1 and 2).
    bodiesOut()
    {
        LDA bodies
        STA AZ.pL
        LDA bodies+1
        STA AZ.pH
        loop
        {
            moreRecords();
            if (NC) { return; }
            record();
            LDA tmp                           // its size in the block, for after
            PHA
            LDA tmp+1
            PHA
            LDA phase
            CMP #2
            if (Z)
            {
                LDA #3
                posFix();
                LDA #5
                posFix();
                LDA #7
                posFix();
            }
            else
            {
                bodyBytes();
            }
            PLA
            STA tmp+1
            PLA
            STA tmp
            LDA tmp
            STA AZ.w0
            LDA tmp+1
            STA AZ.w0+1
            CLC
            LDA pos
            ADC AZ.w0
            STA pos
            LDA pos+1
            ADC AZ.w0+1
            STA pos+1
            nextRecord();
        }
    }

    // AZ.p = a record (record() done): its bytes in the block.
    bodyBytes()
    {
        LDA rsize
        out();
        LDA rsize+1
        out();
        LDY #2
        LDA [AZ.p], Y
        out();                                // its instructions
        LDA evSize                            // the target table
        out();
        LDA evSize+1
        out();
        CLC                                   // its relocations: pos + 9 + size
        LDA pos
        ADC #9
        STA AZ.w0
        LDA pos+1
        ADC #0
        STA AZ.w0+1
        CLC
        LDA AZ.w0
        ADC rsize
        STA AZ.w0
        LDA AZ.w0+1
        ADC rsize+1
        STA AZ.w0+1
        LDA AZ.w0
        out();
        LDA AZ.w0+1
        out();
        sixN();                               // its uses: + 1 + 6 n + 2
        CLC
        LDA AZ.w0
        ADC tmp
        STA AZ.w0
        LDA AZ.w0+1
        ADC tmp+1
        STA AZ.w0+1
        CLC
        LDA AZ.w0
        ADC #3
        PHP
        out();
        PLP
        LDA AZ.w0+1
        ADC #0
        out();
        // the code
        CLC
        LDA AZ.pL
        ADC #3
        STA AZ.sL
        LDA AZ.pH
        ADC #0
        STA AZ.sH
        LDA rsize
        STA AZ.w0
        LDA rsize+1
        STA AZ.w0+1
        loop
        {
            LDA AZ.w0
            ORA AZ.w0+1
            if (Z) { break; }
            LDA AZ.w0
            if (Z) { DEC AZ.w0+1 }
            DEC AZ.w0
            LDA [AZ.s]
            out();
            INC AZ.sL
            if (Z) { INC AZ.sH }
        }
        // the relocations: the bytes before each, its form, addend and target; the bytes after
        LDA rn
        out();
        STZ done
        STZ done+1
        LDA AZ.qL
        STA AZ.sL
        LDA AZ.qH
        STA AZ.sH
        INC AZ.sL
        if (Z) { INC AZ.sH }
        LDA rn
        STA AZ.t2
        loop
        {
            LDA AZ.t2
            if (Z) { break; }
            DEC AZ.t2
            SEC
            LDA [AZ.s]                        // offset - done
            SBC done
            out();
            LDY #1
            LDA [AZ.s], Y
            SBC done+1
            out();
            LDY #2
            LDA [AZ.s], Y
            out();                            // form
            INY
            LDA [AZ.s], Y
            out();
            INY
            LDA [AZ.s], Y
            out();                            // addend
            INY
            LDA [AZ.s], Y
            STA AZ.declL
            INY
            LDA [AZ.s], Y
            STA AZ.declH
            target();
            TXA
            out();
            LDY #2                            // done = offset + 2 (both bytes) or 1
            LDA [AZ.s], Y
            if (Z) { LDA #2 } else { LDA #1 }
            CLC
            ADC [AZ.s]
            STA done
            LDY #1
            LDA [AZ.s], Y
            ADC #0
            STA done+1
            CLC
            LDA AZ.sL
            ADC #7
            STA AZ.sL
            if (C) { INC AZ.sH }
        }
        SEC                                   // the bytes after the last
        LDA rsize
        SBC done
        out();
        LDA rsize+1
        SBC done+1
        out();
        // what it uses, methods then data
        LDA ru
        out();
        STZ sweep
        loop
        {
            eachUse();
            if (NC) { break; }
            target();
            TXA
            out();
        }
    }

    // A = bytes: pos += A
    addPos()
    {
        CLC
        ADC pos
        STA pos
        if (C) { INC pos+1 }
    }

    // A = fixes: fixCount += A
    addFixes()
    {
        CLC
        ADC fixCount
        STA fixCount
        if (C) { INC fixCount+1 }
    }

    // A = an offset from pos: the fix for a name's number there (0x8000 + where)
    nameFix()
    {
        CLC
        ADC pos
        PHP
        out();
        PLP
        LDA pos+1
        ADC #0
        ORA #0x80
        out();
    }

    // A = an offset from pos: the fix for a place in the block there
    posFix()
    {
        CLC
        ADC pos
        PHP
        out();
        PLP
        LDA pos+1
        ADC #0
        out();
    }

    // AZ.name: Out: C set and AZ.w12 = its number if it is among the names, else C clear.
    nameFind()
    {
        LDA names
        STA AZ.qL
        LDA names+1
        STA AZ.qH
        STZ AZ.w12
        STZ AZ.w12+1
        loop
        {
            LDA AZ.w12
            CMP nNames
            if (Z)
            {
                LDA AZ.w12+1
                CMP nNames+1
                if (Z) { CLC return; }
            }
            LDA [AZ.q]
            CMP AZ.nameL
            if (Z)
            {
                LDY #1
                LDA [AZ.q], Y
                CMP AZ.nameH
                if (Z) { SEC return; }
            }
            CLC
            LDA AZ.qL
            ADC #2
            STA AZ.qL
            if (C) { INC AZ.qH }
            INC AZ.w12
            if (Z) { INC AZ.w12+1 }
        }
    }

    // AZ.name is one of the names (numbered as it first comes).
    nameAdd()
    {
        nameFind();
        if (C) { return; }
        Store.PutName();
        INC nNames
        if (Z) { INC nNames+1 }
    }

    // AZ.name's number, written (2 bytes)
    nameIndex()
    {
        nameFind();
        LDA AZ.w12
        out();
        LDA AZ.w12+1
        out();
    }

    // ---- the file ----

    // AZ.w8 = the source's size and A, AZ.w12 its B (as Source.image works them out).
    checksum()
    {
        LDA targetFile
        STA AZ.file
        Source.filePath();
        sumFile();
    }

    // AZ.w8 = the size and A of the file in pathBuf, AZ.w12 its B.
    sumFile()
    {
        Source.open();
        STZ AZ.w8
        STZ AZ.w8+1
        STZ AZ.w8+2
        STZ AZ.w8+3
        STZ AZ.w12
        STZ AZ.w12+1
        loop
        {
            Source.nextChunk();
            if (NC) { break; }
            LDY #0
            loop
            {
                LDA File.FileDataBuffer, Y
                CLC
                ADC AZ.w8+2
                STA AZ.w8+2
                if (C) { INC AZ.w8+3 }
                CLC
                ADC AZ.w12
                STA AZ.w12
                LDA AZ.w8+3
                ADC AZ.w12+1
                STA AZ.w12+1
                INC AZ.w8
                if (Z) { INC AZ.w8+1 }
                INY
                CPY AZ.rdEnd
                if (Z) { break; }
            }
        }
    }

    // Starts saving the image (pathBuf holds the unit's path).
    open()
    {
        imagePath();
        folders();
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { Driver.cannotWrite(); }
        STZ AZ.outLen
        STZ total
        STZ total+1
    }

    // pathBuf2 = the image's path: pathBuf (a unit's in /usr/include) in lower case, in /usr/lib
    // without ".asm", then ".u" (where asm looks for it): /usr/include/system/float.asm gives
    // /usr/lib/system/float.u.
    imagePath()
    {
        unitLower();                          // X = the length
        LDA #'u'
        STA AZ.pathBuf2-3, X
        LDA #0
        STA AZ.pathBuf2-2, X
        LDX #7                                // "/usr/include/..." gives "/usr/usr/lib/..."
        loop
        {
            LDA Source.usrLib, X
            STA AZ.pathBuf2+4, X
            DEX
            if (MI) { break; }
        }
        LDX #0                                // and then "/usr/lib/..."
        loop
        {
            LDA AZ.pathBuf2+4, X
            STA AZ.pathBuf2, X
            if (Z) { break; }
            INX
        }
    }

    // pathBuf2 = pathBuf (a unit's path) in lower case, as /usr/lib/images lists it. Out: X = its length.
    unitLower()
    {
        Source.pathLen();
        PHX
        loop
        {
            LDA AZ.pathBuf, X
            Source.lower();
            STA AZ.pathBuf2, X
            DEX
            if (MI) { break; }
        }
        PLX
    }

    // Makes each folder on pathBuf2's way that is not there yet (/usr/lib, /usr/lib/system).
    folders()
    {
        LDY #1
        loop
        {
            LDA AZ.pathBuf2, Y
            if (Z) { break; }
            CMP #'/'
            if (Z)
            {
                PHY
                LDA #0                        // the path up to this '/'
                STA AZ.pathBuf2, Y
                LDA #(AZ.pathBuf2 % 256)
                STA ZP.STRL
                LDA #(AZ.pathBuf2 / 256)
                STA ZP.STRH
                LDA # File.FileType.Folder
                File.Exists();
                if (NC)
                {
                    File.StartSave();
                    if (C)
                    {
                        LDA # File.Flags.Folder
                        File.EndSave();
                    }
                }
                STZ ZP.LastError              // (if it cannot be made, the save says so)
                PLY
                LDA #'/'
                STA AZ.pathBuf2, Y
            }
            INY
        }
    }

    // A = the image's next byte (A, X and Y kept)
    out()
    {
        PHX
        PHY
        PHA
        Driver.OutByte();
        INC total
        if (Z) { INC total+1 }
        PLA
        PLY
        PLX
    }

    // AZ.name: its length and characters
    outName()
    {
        PHX
        LDY # Names.oLen
        LDA [AZ.name], Y
        PHA
        out();
        PLX
        LDY # Names.oChars
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [AZ.name], Y
            out();
            INY
            DEX
        }
        PLX
    }

    // Ends the image's file (a data file) and says how big it is.
    close()
    {
        LDA AZ.outLen
        if (NZ)
        {
            LDA #0
            Driver.flush();
        }
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { Driver.cannotWrite(); }
        LDA #(AZ.pathBuf2 % 256)
        LDY #(AZ.pathBuf2 / 256)
        Driver.PrintAY();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        LDA total
        STA ZP.TOP0
        LDA total+1
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(Driver.msgBytes % 256)
        LDY #(Driver.msgBytes / 256)
        Driver.PrintAY();
    }

    // ---- what the image depends on (format 2) ----

    // AZ.decl's value or code is taken into the unit's (Expr.constant, Expr.member, an inline
    // method's body): its file is one the image depends on (UnitImage marks the same).
    Folded()
    {
        LDA mode
        if (Z) { return; }
        LDY # Names.dFile
        LDA [AZ.decl], Y
        TAX
        bitOf();                              // Y = its byte, A = its bit
        ORA folded, Y
        STA folded, Y
    }

    // X = a file: Out: Y = its byte in a set of files, A = its bit (X kept).
    bitOf()
    {
        TXA
        LSR A
        LSR A
        LSR A
        TAY
        TXA
        AND #7
        PHX
        TAX
        LDA bits, X
        PLX
    }

    // The units the image depends on: the files it took values or code from (but its own), in
    // the order they were read, with their sources' size, A and B; and the symbols it writes: the
    // unit's own, then theirs, each name once.
    dependsOn()
    {
        STZ nDeps
        LDX #0
        loop
        {
            CPX AZ.nFiles
            if (Z) { break; }
            CPX targetFile
            if (NZ)
            {
                bitOf();
                AND folded, Y
                if (NZ)
                {
                    LDY nDeps
                    CPY #8                    // UnitImage.MaxDeps
                    if (Z) { many(); }
                    TXA
                    STA depF, Y
                    INC nDeps
                }
            }
            INX
        }
        LDY #0
        loop
        {
            CPY nDeps
            if (Z) { break; }
            PHY
            LDX depF, Y
            STX AZ.file
            Source.filePath();
            sumFile();
            PLY
            TYA                               // 6 x Y
            ASL A
            STA tmp
            ASL A
            CLC
            ADC tmp
            TAX
            LDA AZ.w8
            STA depSum, X
            LDA AZ.w8+1
            STA depSum+1, X
            LDA AZ.w8+2
            STA depSum+2, X
            LDA AZ.w8+3
            STA depSum+3, X
            LDA AZ.w12
            STA depSum+4, X
            LDA AZ.w12+1
            STA depSum+5, X
            INY
        }
        STZ nOutT
        LDA targetFile
        testsOf();
        LDY #0
        loop
        {
            CPY nDeps
            if (Z) { break; }
            LDA depF, Y
            PHY
            testsOf();
            PLY
            INY
        }
    }

    // A = a file: its symbols looked at go in outT, but for a name there already.
    testsOf()
    {
        STA tmp
        LDX #0
        loop
        {
            CPX nTests
            if (Z) { return; }
            LDA tstF, X
            CMP tmp
            if (Z)
            {
                LDY #0
                loop
                {
                    CPY nOutT
                    if (Z)
                    {
                        TXA                   // a new name
                        STA outT, Y
                        INC nOutT
                        break;
                    }
                    PHX
                    LDA outT, Y
                    TAX
                    LDA tstL, X
                    STA tmp+1
                    LDA tstH, X
                    PLX
                    CMP tstH, X
                    if (Z)
                    {
                        LDA tmp+1
                        CMP tstL, X
                        if (Z) { break; }     // there already
                    }
                    INY
                }
            }
            INX
        }
    }

    // ---- /usr/lib/images (Source.ImageIndex reads it) ----

    // pathBuf = a unit's path: /usr/lib/images lists it (added if it did not).
    listAdd()
    {
        unitLower();
        listRead();
        listHas();
        if (C) { return; }
        LDA [AZ.base]
        CMP #255
        if (Z) { return; }
        listAppend();
        listWrite();
    }

    // The list into the arena: its count at AZ.base, its paths after it; AZ.p = its end.
    listRead()
    {
        LDA #0
        STA [AZ.base]
        CLC
        LDA AZ.baseL
        ADC #1
        STA AZ.pL
        LDA AZ.baseH
        ADC #0
        STA AZ.pH
        LDA #(Source.imagesIndex % 256)
        LDY #(Source.imagesIndex / 256)
        Source.openAY();
        if (C)
        {
            Source.ReadByte();
            if (C)
            {
                STA [AZ.base]
                loop
                {
                    Source.ReadByte();
                    if (NC) { break; }
                    STA [AZ.p]
                    INC AZ.pL
                    if (Z) { INC AZ.pH }
                }
            }
        }
        STZ ZP.LastError                     // (no list yet)
    }

    // Out: C set if the list holds pathBuf2.
    listHas()
    {
        CLC
        LDA AZ.baseL
        ADC #1
        STA AZ.qL
        LDA AZ.baseH
        ADC #0
        STA AZ.qH
        LDA [AZ.base]
        STA AZ.t1
        loop
        {
            LDA AZ.t1
            if (Z) { CLC return; }
            DEC AZ.t1
            LDA [AZ.q]                        // its length
            STA AZ.t0
            LDY #0
            loop
            {
                CPY AZ.t0
                if (Z)
                {
                    LDA AZ.pathBuf2, Y
                    if (Z) { SEC return; }    // the same, and as long
                    break;
                }
                LDA AZ.pathBuf2, Y
                INY
                CMP [AZ.q], Y
                if (NZ) { break; }
            }
            SEC                               // past it
            LDA AZ.qL
            ADC AZ.t0
            STA AZ.qL
            if (C) { INC AZ.qH }
        }
    }

    // pathBuf2 goes at the list's end (AZ.p), and the count up.
    listAppend()
    {
        LDY #0
        loop
        {
            LDA AZ.pathBuf2, Y
            if (Z) { break; }
            INY
            STA [AZ.p], Y
        }
        TYA
        STA [AZ.p]
        SEC
        ADC AZ.pL
        STA AZ.pL
        if (C) { INC AZ.pH }
        LDA [AZ.base]
        INC A
        STA [AZ.base]
    }

    // Writes the list (AZ.base to AZ.p) as /usr/lib/images.
    listWrite()
    {
        LDX #0
        loop
        {
            LDA Source.imagesIndex, X
            STA AZ.pathBuf2, X
            if (Z) { break; }
            INX
        }
        folders();
        LDA #(AZ.pathBuf2 % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf2 / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { Driver.cannotWrite(); }
        STZ AZ.outLen
        STZ total
        STZ total+1
        LDA AZ.baseL
        STA AZ.qL
        LDA AZ.baseH
        STA AZ.qH
        loop
        {
            LDA AZ.qL
            CMP AZ.pL
            if (Z)
            {
                LDA AZ.qH
                CMP AZ.pH
                if (Z) { break; }
            }
            LDA [AZ.q]
            out();
            INC AZ.qL
            if (Z) { INC AZ.qH }
        }
        close();
    }

    // ---- mku with no unit: every large unit in /usr/include, its image in /usr/lib ----

    const string sysFolder = "/usr/include/system";
    const string intFolder = "/usr/include/interface";
    const string cFolder   = "/usr/include/c";
    const string msgGood   = ": up to date\n";

    // Each unit of at least 10,000 bytes in /usr/include's system and interface folders, and of at
    // least 5,000 in its c folder (UnitImage.WantsImage), gets an image in /usr/lib if it has none that matches its source (one it cannot have goes, if
    // there was one); then /usr/lib/images lists the units with images.
    Batch()
    {
        LDA #1
        STA batch
        STZ nCand
        STZ cSize
        LDA #(candBuf % 256)
        STA candEnd
        LDA #(candBuf / 256)
        STA candEnd+1
        LDA #(sysFolder % 256)
        LDY #(sysFolder / 256)
        folder();
        LDA #(intFolder % 256)
        LDY #(intFolder / 256)
        folder();
        INC cSize
        LDA #(cFolder % 256)
        LDY #(cFolder / 256)
        folder();
        // each one
        LDA #(candBuf % 256)
        STA folderAt
        LDA #(candBuf / 256)
        STA folderAt+1
        LDX nCand
        loop
        {
            CPX #0
            if (Z) { break; }
            PHX
            candPath();                       // pathBuf = its path
            good();
            if (C)
            {
                LDA #(AZ.pathBuf2 % 256)
                LDY #(AZ.pathBuf2 / 256)
                Driver.PrintAY();
                LDA #(msgGood % 256)
                LDY #(msgGood / 256)
                Driver.PrintAY();
                LDA #1
            }
            else
            {
                CLC                           // AZ.argPath = its path
                LDA folderAt
                ADC #1
                STA AZ.argPathL
                LDA folderAt+1
                ADC #0
                STA AZ.argPathH
                oneUnit();
                LDA made
                if (Z)
                {
                    candPath();               // an old image goes (not listed)
                    imagePath();
                    LDA #(AZ.pathBuf2 % 256)
                    STA ZP.STRL
                    LDA #(AZ.pathBuf2 / 256)
                    STA ZP.STRH
                    File.Delete();
                    STZ ZP.LastError
                    LDA #0
                }
            }
            PHA
            folderWp();
            PLA
            STA [wp]
            nextCand();
            PLX
            DEX
        }
        // the list: every good image
        LDA #0
        STA [AZ.base]
        CLC
        LDA AZ.baseL
        ADC #1
        STA AZ.pL
        LDA AZ.baseH
        ADC #0
        STA AZ.pH
        LDA #(candBuf % 256)
        STA folderAt
        LDA #(candBuf / 256)
        STA folderAt+1
        LDX nCand
        loop
        {
            CPX #0
            if (Z) { break; }
            PHX
            folderWp();
            LDA [wp]
            if (NZ)
            {
                candPath();
                unitLower();
                listAppend();
            }
            nextCand();
            PLX
            DEX
        }
        listWrite();
    }

    // One unit's image (AZ.argPath): mku's build, back here when it stops (made: written).
    oneUnit()
    {
        TSX
        STX AZ.savedSP
        STZ made
        STZ AZ.fMode
        LDA #1
        STA AZ.noImg
        Driver.Build();
    }

    // folderAt = a unit in the list: pathBuf = its path.
    candPath()
    {
        folderWp();
        LDY #0
        loop
        {
            INY
            LDA [wp], Y
            STA AZ.pathBuf-1, Y
            if (Z) { break; }
        }
    }

    // wp = folderAt
    folderWp()
    {
        LDA folderAt
        STA wpL
        LDA folderAt+1
        STA wpH
    }

    // folderAt = the next unit in the list
    nextCand()
    {
        folderWp();
        LDY #0
        loop
        {
            INY
            LDA [wp], Y
            if (Z) { break; }
        }
        INY
        TYA
        CLC
        ADC folderAt
        STA folderAt
        if (C) { INC folderAt+1 }
    }

    // pathBuf = a unit's source: Out: C set if its image matches it (pathBuf2 = the image's path).
    good()
    {
        imagePath();
        LDA #(AZ.pathBuf2 % 256)
        LDY #(AZ.pathBuf2 / 256)
        Source.openAY();
        if (NC) { STZ ZP.LastError CLC return; }
        LDX #0
        loop
        {
            PHX
            Source.ReadByte();
            PLX
            if (NC) { return; }               // too short
            STA hdr, X
            INX
            CPX #9
            if (Z) { break; }
        }
        LDA hdr
        CMP #'H'
        if (NZ) { CLC return; }
        LDA hdr+1
        CMP #'U'
        if (NZ) { CLC return; }
        LDA hdr+2
        CMP #3                                // UnitImage.Version (an older one is made again)
        if (NZ) { CLC return; }
        Source.ReadByte();                    // past the symbols looked at
        STA AZ.t1
        loop
        {
            LDA AZ.t1
            if (Z) { break; }
            DEC AZ.t1
            Source.ReadByte();                // its state
            Source.ReadByte();                // its length
            STA AZ.t2
            loop
            {
                LDA AZ.t2
                if (Z) { break; }
                DEC AZ.t2
                Source.ReadByte();
            }
        }
        // the units it depends on: path, 0, size, A, B each (an empty path ends them)
        LDA #(goodDeps % 256)
        STA AZ.sL
        LDA #(goodDeps / 256)
        STA AZ.sH
        Source.ReadByte();
        STA AZ.t1
        loop
        {
            LDA AZ.t1
            if (Z) { break; }
            DEC AZ.t1
            Source.ReadByte();
            STA AZ.t2
            loop
            {
                LDA AZ.t2
                if (Z) { break; }
                DEC AZ.t2
                Source.ReadByte();
                Source.putS();
            }
            LDA #0
            Source.putS();
            LDA #6
            STA AZ.t2
            loop
            {
                Source.ReadByte();
                Source.putS();
                DEC AZ.t2
                if (Z) { break; }
            }
            LDA AZ.sH
            CMP #(goodDeps / 256 + 1)
            if (C) { CLC return; }            // too many
        }
        LDA #0
        STA [AZ.s]
        // the source as it was, then each unit
        sumFile();
        LDX #5
        loop
        {
            LDA AZ.w8, X
            CMP hdr+3, X
            if (NZ) { CLC return; }
            DEX
            if (MI) { break; }
        }
        LDA #(goodDeps % 256)
        STA AZ.sL
        LDA #(goodDeps / 256)
        STA AZ.sH
        loop
        {
            LDA [AZ.s]
            if (Z) { SEC return; }
            LDY #0                            // pathBuf = its path
            loop
            {
                LDA [AZ.s], Y
                STA AZ.pathBuf, Y
                INY
                CMP #0
                if (Z) { break; }
            }
            TYA
            Source.addS();                    // AZ.s at its size, A and B
            sumFile();
            LDY #5
            loop
            {
                LDA [AZ.s], Y
                CMP AZ.w8, Y
                if (NZ) { CLC return; }
                DEY
                if (MI) { break; }
            }
            LDA #6
            Source.addS();
        }
    }

    // A, Y = a folder: each file in it ending in ".asm" of at least 10,000 bytes (UnitImage.
    // MinSource), or 5,000 with cSize, goes in the list (0, its path, 0).
    folder()
    {
        STA folderAt
        STY folderAt+1
        STZ entryNo
        STZ entryNo+1
        loop
        {
            LDA folderAt
            STA ZP.STRL
            LDA folderAt+1
            STA ZP.STRH
            LDA entryNo
            STA ZP.ACCL
            LDA entryNo+1
            STA ZP.ACCH
            File.Entry();
            if (NC) { STZ ZP.LastError return; }
            STA AZ.t3                         // its flags
            CLC
            LDA ZP.ACCL
            ADC #1
            STA entryNo
            LDA ZP.ACCH
            ADC #0
            STA entryNo+1
            LDA AZ.t3
            AND # File.Flags.Folder
            if (NZ) { continue; }
            LDA ZP.TOP2
            ORA ZP.TOP3
            if (Z)
            {
                LDA cSize
                if (Z)
                {
                    LDA ZP.TOP0
                    CMP #(10000 % 256)
                    LDA ZP.TOP1
                    SBC #(10000 / 256)
                }
                else
                {
                    LDA ZP.TOP0
                    CMP #(5000 % 256)
                    LDA ZP.TOP1
                    SBC #(5000 / 256)
                }
                if (NC) { continue; }         // below 10,000 bytes (5,000)
            }
            // its name ends in ".asm"?
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                INY
            }
            CPY #5
            if (NC) { continue; }
            LDX #3
            loop
            {
                DEY
                LDA [ZP.STR], Y
                ORA #0x20
                CMP Source.asmExt, X
                if (NZ) { break; }
                DEX
                if (MI) { break; }
            }
            CPX #0xFF
            if (NZ) { continue; }
            // it goes in: 0, the folder, '/', the name, 0
            LDA candEnd
            STA AZ.pL
            LDA candEnd+1
            STA AZ.pH
            CMP #(candTop / 256)
            if (C) { many(); }
            LDA #0
            STA [AZ.p]
            folderWp();
            LDY #0
            loop
            {
                LDA [wp], Y
                if (Z) { break; }
                INY
                STA [AZ.p], Y
            }
            INY
            LDA #'/'
            STA [AZ.p], Y
            TYA
            CLC                               // AZ.p at the '/': the name after it
            ADC AZ.pL
            STA AZ.pL
            if (C) { INC AZ.pH }
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                INY
                STA [AZ.p], Y
                CMP #0
                if (Z) { break; }
            }
            TYA
            SEC
            ADC AZ.pL
            STA candEnd
            LDA AZ.pH
            ADC #0
            STA candEnd+1
            INC nCand
        }
    }

    // ---- no image ----

    many()
    {
        LDA #(msgMany % 256)
        LDY #(msgMany / 256)
        refuse();
    }

    // A, Y = why: "<unit>: no image: why", and stops.
    refuse()
    {
        PHA
        PHY
        LDA #(tpath % 256)
        LDY #(tpath / 256)
        Driver.PrintAY();
        LDA #(msgNo % 256)
        LDY #(msgNo / 256)
        Driver.PrintAY();
        PLY
        PLA
        Driver.PrintAY();
        Driver.Stop();
    }
}

unit Debugger
{
    // hd's front end (Docs/Man/man1/hd.1): a Hopper program run by hvm's own handlers (hd.asm
    // assembles the loader and runtime with DEBUG and FLOAT), stopping at source lines from the
    // program's line map name.hsm (hc -g; Map.asm has its format).
    //
    // How it stops: every entry of the dispatch table (Runtime.jumpTable) is Hook, which looks at
    // the instruction about to run and then jumps to its handler (Runtime.opCodeJumps). A bitmap
    // has a bit for each image offset where a line's code starts; only there may it stop: at a
    // breakpoint, or as a step asks (into: any line; over: at the same depth or shallower; out:
    // shallower). A method's ENTER runs without a dispatch (CALL runs it), so a step into stops at
    // its first statement.
    //
    // hd -l name offset prints the line of an instruction (Lookup): hvm chains it after a fault.

    const byte dbgSlots = 0xC0;             // 0xC0..0xDF
    const byte hx       = dbgSlots+0;       // the VM's X and Y at the hook
    const byte hy       = dbgSlots+1;
    const byte mode     = dbgSlots+2;       // mRun, mInto, mOver, mOut, mBreak
    const byte depth    = dbgSlots+3;       // CSP as a step began
    const uint djv      = dbgSlots+4;       // the handler
    const byte djvL     = dbgSlots+4;
    const byte djvH     = dbgSlots+5;
    const byte oL       = dbgSlots+6;       // an image offset
    const byte oH       = dbgSlots+7;
    const uint map      = dbgSlots+8;       // the map, loaded whole
    const byte mapL     = dbgSlots+8;
    const byte mapH     = dbgSlots+9;
    const byte entL     = dbgSlots+10;      // its entries
    const byte entH     = dbgSlots+11;
    const byte cntL     = dbgSlots+12;      // their count
    const byte cntH     = dbgSlots+13;
    const uint bits     = dbgSlots+14;      // the line starts' bitmap
    const byte bitsL    = dbgSlots+14;
    const byte bitsH    = dbgSlots+15;
    const uint p        = dbgSlots+16;
    const byte pL       = dbgSlots+16;
    const byte pH       = dbgSlots+17;
    const byte fileNo   = dbgSlots+18;      // a line: its file and number (lineAt)
    const byte lineL    = dbgSlots+19;
    const byte lineH    = dbgSlots+20;
    const byte k        = dbgSlots+21;
    const byte nL       = dbgSlots+22;      // a number typed
    const byte nH       = dbgSlots+23;
    const byte GlobalsL = dbgSlots+24;      // the globals (Loader sets them)
    const byte GlobalsH = dbgSlots+25;
    const byte GSizeL   = dbgSlots+26;      // their size in bytes
    const byte GSizeH   = dbgSlots+27;
    const byte ImageL   = dbgSlots+28;      // the image's size
    const byte ImageH   = dbgSlots+29;
    const byte curFile  = dbgSlots+30;      // where it stopped: its file and line
    const byte t        = dbgSlots+31;

    const byte mRun   = 0;                  // no checks
    const byte mInto  = 1;
    const byte mOver  = 2;
    const byte mOut   = 3;
    const byte mBreak = 4;                  // only the breakpoints

    const byte maxBreaks = 8;
    const byte[] breakL  = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] breakH  = { 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] breaks  = { 0 };
    const byte[] curL    = { 0 };           // where it stopped: its line
    const byte[] curH    = { 0 };

    const byte[] masks = { 1, 2, 4, 8, 16, 32, 64, 128 };

    const byte[] names  = { 0, 0 };         // the map's names (Map.asm): their start
    const byte[] namesE = { 0, 0 };         // their end
    const byte[] here   = { 0, 0 };         // the offset it stopped at
    const byte[] vp     = { 0, 0 };         // g: the next global's place
    const string sTrue  = "true";
    const string sFalse = "false";

    const string msgUsage  = "usage: hd name\n";
    const string msgUsage2 = "usage: hd -l name offset\n";
    const string msgNoMap  = "no line map: hc -g ";
    const string msgHelp   = "s step, n next, o out, c go, b/d line, l list, w where, g, f, q quit\n";
    const string msgPrompt = "hd> ";
    const string msgNoCode = "no code on line ";
    const string msgFull   = "8 breakpoints already\n";
    const string msgOpen   = "(a file is open)\n";
    const string extHsm    = ".hsm";

    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0 };
    const byte[] input = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // ---- arguments ----

    // "hd -l name offset": the line printed, C set (done). "hd name": C clear (Loader runs it).
    // Anything else: the usage, C set.
    Arguments()
    {
        Args.Count();
        CMP #2
        if (Z) { CLC return; }
        CMP #4
        if (Z)
        {
            LDA #1
            Args.GetArg();
            LDY #0
            LDA [ZP.STR], Y
            CMP #'-'
            if (Z)
            {
                INY
                LDA [ZP.STR], Y
                CMP #'l'
                if (Z)
                {
                    INY
                    LDA [ZP.STR], Y
                    if (Z)
                    {
                        LDA #3
                        Args.GetArg();
                        hexArgument();
                        if (C)
                        {
                            Lookup();
                            SEC
                            return;
                        }
                    }
                }
            }
        }
        LDA #(msgUsage % 256)
        LDY #(msgUsage / 256)
        say();
        LDA #(msgUsage2 % 256)
        LDY #(msgUsage2 / 256)
        say();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        SEC
    }

    // o = the hex number at STR (with or without "0x"); C clear if it is not one
    hexArgument()
    {
        STZ oL
        STZ oH
        LDY #0
        LDA [ZP.STR], Y
        CMP #'0'
        if (Z)
        {
            INY
            LDA [ZP.STR], Y
            ORA #0x20
            CMP #'x'
            if (Z) { INY } else { LDY #0 }
        }
        LDA [ZP.STR], Y
        if (Z) { CLC return; }
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { SEC return; }
            ORA #0x20
            SEC
            SBC #'0'
            CMP #10
            if (C)
            {
                SBC #('a' - '0' - 10)
                CMP #10
                if (NC) { CLC return; }
                CMP #16
                if (C) { CLC return; }
            }
            LDX #4
            loop
            {
                ASL oL
                ROL oH
                DEX
                if (Z) { break; }
            }
            ORA oL
            STA oL
            INY
        }
    }

    // hd -l: the line of the instruction at or before o - 1 (a fault's offset is past its opcode)
    Lookup()
    {
        LDA #2
        Args.GetArg();
        loadMap();
        if (NC) { STZ ZP.LastError return; }    // no map: nothing to say
        LDA oL
        if (Z) { DEC oH }
        DEC oL
        lineAt();
        if (NC) { return; }
        place();
        Print.NewLine();
    }

    // ---- the map ----

    // STR = the program's name: name.hsm loaded, entL/H and cntL/H set. C clear if it is not there.
    loadMap()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA path, Y
            if (Z) { break; }
            INY
            CPY #64
            if (Z) { CLC return; }
        }
        LDX #0
        loop
        {
            LDA extHsm, X
            STA path, Y
            if (Z) { break; }
            INX
            INY
        }
        pathSTR();
        LDA # File.FileType.Any
        File.Size();
        if (NC) { return; }
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA mapL
        LDA ZP.IDXH
        STA mapH
        pathSTR();
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { return; }
        LDA [map]
        CMP #'H'
        if (NZ) { CLC return; }
        // past the files to the entries
        LDA #0xFF
        fileStart();                // p = after the files
        LDA [p]
        STA cntL
        LDY #1
        LDA [p], Y
        STA cntH
        CLC
        LDA pL
        ADC #2
        STA entL
        LDA pH
        ADC #0
        STA entH
        // the names past the entries (5 bytes each): version 2's
        LDA cntL
        STA nL
        LDA cntH
        STA nH
        ASL nL
        ROL nH
        ASL nL
        ROL nH                      // 4 each
        CLC
        LDA nL
        ADC cntL
        STA nL
        LDA nH
        ADC cntH
        STA nH                      // 5 each
        CLC
        LDA entL
        ADC nL
        STA pL
        LDA entH
        ADC nH
        STA pH
        CLC
        LDA pL
        ADC #2
        STA names
        STA namesE
        LDA pH
        ADC #0
        STA names+1
        STA namesE+1
        LDY #2
        LDA [map], Y
        CMP #2
        if (C)
        {
            CLC
            LDA names
            ADC [p]
            STA namesE
            LDY #1
            LDA names+1
            ADC [p], Y
            STA namesE+1
        }
        SEC
    }

    pathSTR()
    {
        LDA #(path % 256)
        STA ZP.STRL
        LDA #(path / 256)
        STA ZP.STRH
    }

    // p = the length byte of file A in the map (0xFF: just after the last file)
    fileStart()
    {
        STA t
        LDY #3
        LDA [map], Y
        TAX                         // the files
        CLC
        LDA mapL
        ADC #4
        STA pL
        LDA mapH
        ADC #0
        STA pH
        loop
        {
            CPX #0
            if (Z) { return; }
            LDA t
            if (Z) { return; }
            DEC t
            LDA [p]
            SEC                     // past its length and characters
            ADC pL
            STA pL
            if (C) { INC pH }
            DEX
        }
    }

    // fileNo, line = the line of offset o (the entry at or before it). C clear if none.
    lineAt()
    {
        LDA entL
        STA pL
        LDA entH
        STA pH
        LDA cntL
        STA nL
        LDA cntH
        STA nH
        LDA #0xFF
        STA fileNo
        loop
        {
            LDA nL
            ORA nH
            if (Z) { break; }
            LDY #1                  // past o: stop
            LDA [p], Y
            CMP oH
            if (Z)
            {
                LDA [p]
                CMP oL
                if (Z) { CLC }
                else { if (C) { break; } }
            }
            else
            {
                if (C) { break; }
            }
            LDY #2
            LDA [p], Y
            STA fileNo
            INY
            LDA [p], Y
            STA lineL
            INY
            LDA [p], Y
            STA lineH
            LDA #5
            stepP();
            LDA nL
            if (Z) { DEC nH }
            DEC nL
        }
        LDA fileNo
        CMP #0xFF
        if (Z) { CLC return; }
        SEC
    }

    stepP()
    {
        CLC
        ADC pL
        STA pL
        if (C) { INC pH }
    }

    // path = the path of file fileNo
    filePath()
    {
        LDA fileNo
        fileStart();
        LDA [p]
        TAX
        LDY #1
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [p], Y
            DEY
            STA path, Y
            INY
            INY
            DEX
        }
        DEY
        LDA #0
        STA path, Y
    }

    // "path(line)"
    place()
    {
        filePath();
        pathSTR();
        Print.String();
        LDA #'('
        Print.Char();
        lineNumber();
        LDA #')'
        Print.Char();
    }

    lineNumber()
    {
        LDA lineL
        STA ZP.TOP0
        LDA lineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
    }

    // ---- starting ----

    // STR = the program's name, the program loaded (Loader set Globals, GSize and Image): its map
    // and the line starts read, every dispatch made the hook's, and a stop at the first line. C
    // clear (said why) when there is no map.
    Start()
    {
        LDA ZP.STRL
        PHA
        LDA ZP.STRH
        PHA
        loadMap();
        PLA
        STA ZP.STRH
        PLA
        STA ZP.STRL
        if (NC)
        {
            LDA #(msgNoMap % 256)
            LDY #(msgNoMap / 256)
            say();
            Print.String();
            Print.NewLine();
            LDA # BIOSInterface.Failed
            STA ZP.LastError
            CLC
            return;
        }
        // the bitmap: a bit for each image byte where a line starts
        LDA ImageL
        STA ZP.ACCL
        LDA ImageH
        STA ZP.ACCH
        LDX #3
        loop
        {
            LSR ZP.ACCH
            ROR ZP.ACCL
            DEX
            if (Z) { break; }
        }
        INC ZP.ACCL
        if (Z) { INC ZP.ACCH }
        Memory.Allocate();          // cleared
        if (NC) { return; }
        LDA ZP.IDXL
        STA bitsL
        LDA ZP.IDXH
        STA bitsH
        LDA entL
        STA pL
        LDA entH
        STA pH
        LDA cntL
        STA nL
        LDA cntH
        STA nH
        loop
        {
            LDA nL
            ORA nH
            if (Z) { break; }
            LDY #2
            LDA [p], Y
            CMP #0xFF
            if (NZ)
            {
                LDA [p]
                STA oL
                LDY #1
                LDA [p], Y
                STA oH
                bitAt();
                LDA [ZP.IDX]
                ORA t
                STA [ZP.IDX]
            }
            LDA #5
            stepP();
            LDA nL
            if (Z) { DEC nH }
            DEC nL
        }
        // every opcode through the hook
        LDY #0
        loop
        {
            LDA #(Hook % 256)
            STA Runtime.jumpTable, Y
            INY
            LDA #(Hook / 256)
            STA Runtime.jumpTable, Y
            INY
            if (Z) { break; }
        }
        STZ breaks
        LDA #mInto
        STA mode
        LDA #(msgHelp % 256)
        LDY #(msgHelp / 256)
        say();
        SEC
    }

    // IDX = the bitmap's byte for offset o, t = its bit's mask (offsets past the image: its last)
    bitAt()
    {
        LDA oL
        AND #7
        TAX
        LDA masks, X
        STA t
        LDA oH
        STA ZP.IDXH
        LDA oL
        LSR ZP.IDXH
        ROR A
        LSR ZP.IDXH
        ROR A
        LSR ZP.IDXH
        ROR A
        CLC
        ADC bitsL
        STA ZP.IDXL
        LDA ZP.IDXH
        ADC bitsH
        STA ZP.IDXH
    }

    // ---- the hook ----

    // Every dispatch comes here (JMP [jumpTable + opcode]): X and Y the VM's, JVL the opcode.
    Hook() noopt
    {
        STX hx
        STY hy
        LDA mode
        if (NZ) { check(); }
        LDX Runtime.JVL
        LDA Runtime.opCodeJumps, X
        STA djvL
        LDA Runtime.opCodeJumps+1, X
        STA djvH
        LDX hx
        LDY hy
        LDA Runtime.JVL
        JMP [djv]
    }

    // The instruction about to run (its opcode at CODEH:hy - 1): a stop when a line starts there
    // and a breakpoint or the step says so
    check()
    {
        SEC
        LDA hy
        SBC #1
        STA oL
        LDA Runtime.CODEH
        SBC #0
        STA oH
        SEC
        LDA oL
        SBC Runtime.BaseL
        STA oL
        LDA oH
        SBC Runtime.BaseH
        STA oH
        CMP ImageH                  // past the image (it cannot be): no
        if (Z)
        {
            LDA oL
            CMP ImageL
        }
        if (C) { return; }
        bitAt();
        LDA [ZP.IDX]
        AND t
        if (Z) { return; }          // not a line's start
        // a breakpoint?
        LDX breaks
        loop
        {
            CPX #0
            if (Z) { break; }
            DEX
            LDA breakL, X
            CMP oL
            if (Z)
            {
                LDA breakH, X
                CMP oH
                if (Z) { stop(); return; }
            }
        }
        LDA mode
        CMP #mInto
        if (Z)
        {
            LDA Runtime.JVL
            CMP # OpCode.ENTER      // a method's header: its first statement comes next
            if (NZ) { stop(); }
            return;
        }
        CMP #mOver
        if (Z)
        {
            LDA depth
            CMP Runtime.CSP         // CSP <= depth
            if (C) { stop(); }
            return;
        }
        CMP #mOut
        if (Z)
        {
            LDA Runtime.CSP
            CMP depth               // CSP < depth
            if (NC) { stop(); }
        }
    }

    // ---- stopped ----

    // At the line starting at o: shown, then commands until one goes on
    stop()
    {
        LDA oL
        STA here
        PHA
        LDA oH
        STA here+1
        PHA
        lineAt();
        PLA
        STA oH
        PLA
        STA oL
        LDA fileNo
        STA curFile
        LDA lineL
        STA curL
        LDA lineH
        STA curH
        show();
        loop
        {
            LDA #(msgPrompt % 256)
            LDY #(msgPrompt / 256)
            say();
            readLine();
            LDA input
            CMP #'s'
            if (Z) { LDA #mInto STA mode return; }
            CMP #'n'
            if (Z) { LDA #mOver step(); return; }
            CMP #'o'
            if (Z) { LDA #mOut step(); return; }
            CMP #'c'
            if (Z)
            {
                LDA #mBreak
                LDX breaks
                if (Z) { LDA #mRun }
                STA mode
                return;
            }
            CMP #'q'
            if (Z) { Runtime.Exit(); }
            CMP #'b'
            if (Z) { breakCommand(); continue; }
            CMP #'d'
            if (Z) { deleteCommand(); continue; }
            CMP #'l'
            if (Z) { list(); continue; }
            CMP #'w'
            if (Z) { where(); continue; }
            CMP #'g'
            if (Z) { named(); if (NC) { globals(); } continue; }
            CMP #'f'
            if (Z) { variables(); if (NC) { frame(); } continue; }
            LDA #(msgHelp % 256)
            LDY #(msgHelp / 256)
            say();
        }
    }

    step()
    {
        STA mode
        LDA Runtime.CSP
        STA depth
    }

    // "path(line): its text"
    show()
    {
        LDA curFile
        STA fileNo
        LDA curL
        STA lineL
        LDA curH
        STA lineH
        place();
        LDA #':'
        Print.Char();
        Print.Space();
        LDA curL
        STA nL
        LDA curH
        STA nH
        LDA #0
        source();
    }

    // ---- commands ----

    // "b": the breakpoints; "b N": one at line N of the file it stopped in
    breakCommand()
    {
        number();
        if (NC)
        {
            LDX #0
            loop
            {
                CPX breaks
                if (Z) { return; }
                PHX
                LDA breakL, X
                STA oL
                LDA breakH, X
                STA oH
                lineAt();
                place();
                Print.NewLine();
                PLX
                INX
            }
        }
        codeOf();
        if (NC) { return; }
        LDX breaks
        CPX #maxBreaks
        if (C)
        {
            LDA #(msgFull % 256)
            LDY #(msgFull / 256)
            say();
            return;
        }
        LDA oL
        STA breakL, X
        LDA oH
        STA breakH, X
        INC breaks
        LDA curFile
        STA fileNo
        LDA nL
        STA lineL
        LDA nH
        STA lineH
        place();
        Print.NewLine();
    }

    // "d N": the breakpoint at line N goes
    deleteCommand()
    {
        number();
        if (NC) { return; }
        codeOf();
        if (NC) { return; }
        LDX #0
        loop
        {
            CPX breaks
            if (Z) { return; }
            LDA breakL, X
            CMP oL
            if (Z)
            {
                LDA breakH, X
                CMP oH
                if (Z) { break; }
            }
            INX
        }
        DEC breaks                  // the last takes its place
        LDY breaks
        LDA breakL, Y
        STA breakL, X
        LDA breakH, Y
        STA breakH, X
    }

    // o = where line n of the file it stopped in starts; C clear (said) when no code is there
    codeOf()
    {
        LDA entL
        STA pL
        LDA entH
        STA pH
        LDA cntL
        STA ZP.TOP0
        LDA cntH
        STA ZP.TOP1
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
            LDY #2
            LDA [p], Y
            CMP curFile
            if (Z)
            {
                INY
                LDA [p], Y
                CMP nL
                if (Z)
                {
                    INY
                    LDA [p], Y
                    CMP nH
                    if (Z)
                    {
                        LDA [p]
                        STA oL
                        LDY #1
                        LDA [p], Y
                        STA oH
                        SEC
                        return;
                    }
                }
            }
            LDA #5
            stepP();
            LDA ZP.TOP0
            if (Z) { DEC ZP.TOP1 }
            DEC ZP.TOP0
        }
        LDA #(msgNoCode % 256)
        LDY #(msgNoCode / 256)
        say();
        LDA nL
        STA lineL
        LDA nH
        STA lineH
        lineNumber();
        Print.NewLine();
        CLC
    }

    // "l": the lines around the one it stopped at, that one marked
    list()
    {
        LDA curFile
        STA fileNo
        SEC
        LDA curL
        SBC #(Limits.ScreenRows / 2 - 2)
        STA nL
        LDA curH
        SBC #0
        STA nH
        if (MI) { LDA #1 STA nL STZ nH }
        LDA nL
        ORA nH
        if (Z) { LDA #1 STA nL }
        LDA #(Limits.ScreenRows - 4)
        source();
    }

    // "w": where it is, then each caller's line
    where()
    {
        LDA curFile
        STA fileNo
        LDA curL
        STA lineL
        LDA curH
        STA lineH
        place();
        Print.NewLine();
        LDX Runtime.CSP
        loop
        {
            CPX #0
            if (Z) { return; }
            DEX
            PHX
            SEC                     // the return address less one: inside the CALL
            LDA Runtime.CSLO, X
            SBC #1
            STA oL
            LDA Runtime.CSHI, X
            SBC #0
            STA oH
            SEC
            LDA oL
            SBC Runtime.BaseL
            STA oL
            LDA oH
            SBC Runtime.BaseH
            STA oH
            lineAt();
            if (C) { place(); Print.NewLine(); }
            PLX
        }
    }

    // ---- by name (the map's names, version 2) ----

    // p = the names' start; C clear at their end (else A the record: 'G', 'F' or 'V')
    namesStart()
    {
        LDA names
        STA pL
        LDA names+1
        STA pH
    }
    record()
    {
        LDA pH
        CMP namesE+1
        if (Z)
        {
            LDA pL
            CMP namesE
        }
        if (C) { CLC return; }
        LDA [p]
        SEC
    }

    // p past the record at p
    nextRecord()
    {
        LDA [p]
        CMP #'F'
        if (Z) { LDA #3 stepP(); return; }
        LDY #2                      // 'G' K name, 'V' S K name
        CMP #'V'
        if (Z) { INY }
        TYA
        stepP();
        LDA [p]
        SEC
        ADC pL
        STA pL
        if (C) { INC pH }
    }

    // "g" by name: "name=value" each global. C clear if the map has no globals' names.
    named()
    {
        STZ k
        LDA GlobalsL
        STA vp
        LDA GlobalsH
        STA vp+1
        namesStart();
        loop
        {
            record();
            if (NC) { break; }
            CMP #'G'
            if (Z)
            {
                INC k
                LDY #1
                LDA [p], Y
                STA t                   // its kind
                LDA vp
                STA ZP.IDXL
                LDA vp+1
                STA ZP.IDXH
                LDY #3
                loop
                {
                    LDA [ZP.IDX], Y
                    STA ZP.TOP0, Y
                    DEY
                    if (MI) { break; }
                }
                LDA #2
                stepP();
                showValue();
                LDA t                   // the next global: past 2 bytes, 4 for a long or float
                AND #0x7F
                LDX #2
                CMP #6
                if (Z) { LDX #4 }
                CMP #16
                if (Z) { LDX #4 }
                TXA
                CLC
                ADC vp
                STA vp
                if (C) { INC vp+1 }
                continue;
            }
            nextRecord();
        }
        LDA k
        CMP #1                      // C: some
    }

    // "f" by name: the variables of the function it stopped in, "name=value" each. C clear if
    // the map has none for it.
    variables()
    {
        // the last function starting at or before here: its first record
        STZ ZP.ACCH                 // none yet
        namesStart();
        loop
        {
            record();
            if (NC) { break; }
            CMP #'F'
            if (Z)
            {
                LDY #2
                LDA here+1
                CMP [p], Y
                if (Z)
                {
                    DEY
                    LDA here
                    CMP [p], Y
                }
                if (NC) { break; }      // it starts past here
                LDA #3
                stepP();
                LDA pL
                STA ZP.ACCL
                LDA pH
                STA ZP.ACCH
                continue;
            }
            nextRecord();
        }
        LDA ZP.ACCH
        if (Z) { CLC return; }
        STA pH
        LDA ZP.ACCL
        STA pL
        STZ k
        loop
        {
            record();
            if (NC) { break; }
            CMP #'V'
            if (NZ) { break; }
            INC k
            LDY #2
            LDA [p], Y
            STA t                   // its kind
            DEY
            LDA [p], Y              // its slot
            CLC
            ADC Runtime.BP
            TAX
            LDA Runtime.VSLO, X
            STA ZP.TOP0
            LDA Runtime.VSHI, X
            STA ZP.TOP1
            LDA Runtime.VSLO1, X
            STA ZP.TOP2
            LDA Runtime.VSHI1, X
            STA ZP.TOP3
            LDA #3
            stepP();
            showValue();
        }
        LDA k
        CMP #1
    }

    // "name=value" and a new line: the name at p (p past it), the value in TOP by kind t
    showValue()
    {
        LDA [p]
        TAX
        LDY #1
        loop
        {
            CPX #0
            if (Z) { break; }
            LDA [p], Y
            PHY
            PHX
            Print.Char();
            PLX
            PLY
            INY
            DEX
        }
        TYA
        stepP();
        LDA t
        CMP #1                      // bool
        if (Z)
        {
            LDA #'='
            Print.Char();
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { LDA #(sFalse % 256) LDY #(sFalse / 256) }
            else   { LDA #(sTrue % 256) LDY #(sTrue / 256) }
            say();
            Print.NewLine();
            return;
        }
        CMP #3                      // char
        if (Z)
        {
            LDA #'='
            Print.Char();
            LDA #0x27
            Print.Char();
            LDA ZP.TOP0
            Print.Char();
            LDA #0x27
            Print.Char();
            Print.NewLine();
            return;
        }
        CMP #7                      // a string: its text (20 characters at most)
        if (Z)
        {
            LDA ZP.TOP1
            if (NZ)
            {
                LDA #'='
                Print.Char();
                LDA #'"'
                Print.Char();
                LDY #Objects.offsetLength
                LDA [ZP.TOP0], Y
                TAX
                INY
                LDA [ZP.TOP0], Y
                if (NZ) { LDX #20 }
                CPX #21
                if (C) { LDX #20 }
                LDY #Objects.offsetChars
                loop
                {
                    CPX #0
                    if (Z) { break; }
                    LDA [ZP.TOP0], Y
                    PHY
                    PHX
                    Print.Char();
                    PLX
                    PLY
                    INY
                    DEX
                }
                LDA #'"'
                Print.Char();
                Print.NewLine();
                return;
            }
        }
        CMP #16                     // a float
        if (Z)
        {
            LDA #'='
            Print.Char();
            LDA #6
            Float.Print();
            Print.NewLine();
            return;
        }
        CMP #5                      // int: its sign
        if (Z)
        {
            LDA ZP.TOP1
            ASL A
            LDA #0
            if (C) { LDA #0xFF }
            STA ZP.TOP2
            STA ZP.TOP3
            decimal();
            return;
        }
        CMP #6                      // long
        if (Z) { decimal(); return; }
        CMP #2                      // byte, uint, enum, flags
        if (Z) { unsignedWord(); return; }
        CMP #4
        if (Z) { unsignedWord(); return; }
        CMP #9
        if (Z) { unsignedWord(); return; }
        CMP #10
        if (Z) { unsignedWord(); return; }
        LDA ZP.TOP0                 // anything else (an object, a ref): its word
        LDX ZP.TOP1
        word();
        Print.NewLine();
    }
    unsignedWord()
    {
        STZ ZP.TOP2
        STZ ZP.TOP3
        decimal();
    }
    decimal()
    {
        LDA #'='
        Print.Char();
        Long.Print();
        Print.NewLine();
    }

    // "g": each global's word, "G0=0x0005" (a long or float takes two)
    globals()
    {
        LDA GlobalsL
        STA pL
        LDA GlobalsH
        STA pH
        LDA GSizeL
        STA nL
        LDA GSizeH
        STA nH
        LSR nH
        ROR nL                      // the words
        STZ k
        loop
        {
            LDA nL
            ORA nH
            if (Z) { break; }
            LDA #'G'
            Print.Char();
            LDA k
            STA lineL
            STZ lineH
            lineNumber();
            LDY #1
            LDA [p], Y
            TAX
            LDA [p]
            word();
            LDA #2
            stepP();
            INC k
            LDA nL
            if (Z) { DEC nH }
            DEC nL
            LDA k
            AND #7
            if (Z) { Print.NewLine(); }
        }
        LDA k
        AND #7
        if (NZ) { Print.NewLine(); }
    }

    // "f": the frame's first 8 slots, "L0=0x0005" (its locals, then its arguments)
    frame()
    {
        STZ k
        loop
        {
            CLC
            LDA Runtime.BP
            ADC k
            if (C) { break; }       // past the value stack's bottom
            CMP #0xFF
            if (Z) { break; }
            TAX
            PHX
            LDA #'L'
            Print.Char();
            LDA k
            STA lineL
            STZ lineH
            lineNumber();
            PLX
            LDA Runtime.VSLO, X
            PHA
            LDA Runtime.VSHI, X
            TAX
            PLA
            word();
            INC k
            LDA k
            CMP #8
            if (Z) { break; }
        }
        Print.NewLine();
    }

    // "=0xHHLL " for the word A (low), X (high)
    word()
    {
        PHA
        PHX
        LDA #'='
        Print.Char();
        LDA #'0'
        Print.Char();
        LDA #'x'
        Print.Char();
        PLA
        Print.Hex();
        PLA
        Print.Hex();
        Print.Space();
    }

    // ---- the source ----

    // Lines n on of file fileNo, A of them (0: line n alone, its text only), each "  12 text"
    // with '>' for the line it stopped at. Nothing when a file is open (the program's).
    source()
    {
        STA k
        LDA Services.FileState
        if (NZ)
        {
            LDA #(msgOpen % 256)
            LDY #(msgOpen / 256)
            say();
            return;
        }
        filePath();
        pathSTR();
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC) { STZ ZP.LastError Print.NewLine(); return; }
        LDA #1
        STA lineL
        STZ lineH
        LDA #1
        STA t                       // at a line's start
        loop
        {
            File.NextStream();
            if (NC) { break; }
            LDY #0
            loop
            {
                CPY File.TransferLengthL
                if (Z)
                {
                    LDA File.TransferLengthH
                    if (Z) { break; }
                }
                LDA File.FileDataBuffer, Y
                PHY
                sourceChar();
                PLY
                INY
                if (Z) { break; }
            }
        }
        STZ ZP.LastError
    }

    // a character of the source: printed when its line is wanted
    sourceChar()
    {
        PHA
        wanted();
        if (NC) { PLA countLine(); return; }
        LDA t
        if (NZ)
        {
            STZ t
            LDA k
            if (NZ)                 // a listing: the mark and the number
            {
                LDA lineL
                CMP curL
                if (Z) { LDA lineH CMP curH }
                if (Z) { LDA #'>' } else { LDA #' ' }
                Print.Char();
                lineNumber();
                Print.Space();
            }
        }
        PLA
        CMP #0x0D
        if (Z) { return; }
        CMP #0x0A
        if (Z) { Print.NewLine(); LDA #0x0A countLine(); return; }
        Print.Char();
    }

    countLine()
    {
        CMP #0x0A
        if (NZ) { return; }
        INC lineL
        if (Z) { INC lineH }
        LDA #1
        STA t
    }

    // C set if line is one wanted: n .. n + k - 1 (k 0: n alone)
    wanted()
    {
        SEC                         // line - n
        LDA lineL
        SBC nL
        TAX
        LDA lineH
        SBC nH
        if (NC) { return; }         // line < n
        if (NZ) { CLC return; }     // far past
        LDA k
        if (Z) { LDA #1 }
        STA ZP.TOP0
        CPX ZP.TOP0
        if (C) { CLC return; }      // past the last wanted
        SEC
    }

    // ---- input ----

    // n = the number after the command letter; C clear if there is none
    number()
    {
        STZ nL
        STZ nH
        LDX #1
        loop
        {
            LDA input, X
            CMP #' '
            if (NZ) { break; }
            INX
        }
        LDA input, X
        SEC
        SBC #'0'
        CMP #10
        if (C) { CLC return; }
        loop
        {
            LDA input, X
            SEC
            SBC #'0'
            CMP #10
            if (C) { SEC return; }
            PHA
            LDA nL                  // n = n * 10 + the digit
            STA ZP.TOP0
            LDA nH
            STA ZP.TOP1
            ASL nL
            ROL nH
            ASL nL
            ROL nH
            CLC
            LDA nL
            ADC ZP.TOP0
            STA nL
            LDA nH
            ADC ZP.TOP1
            STA nH
            ASL nL
            ROL nH
            PLA
            CLC
            ADC nL
            STA nL
            if (C) { INC nH }
            INX
        }
    }

    // input = a line typed (echoed; Backspace erases), ending in 0
    readLine()
    {
        LDX #0
        loop
        {
            PHX
            Serial.WaitForChar();
            PLX
            CMP #0x0D
            if (Z) { break; }
            CMP #0x0A
            if (Z) { break; }
            CMP #0x08
            if (NZ) { CMP #0x7F }
            if (Z)
            {
                CPX #0
                if (NZ)
                {
                    DEX
                    PHX
                    LDA #0x08
                    Print.Char();
                    Print.Space();
                    LDA #0x08
                    Print.Char();
                    PLX
                }
                continue;
            }
            CMP #' '
            if (NC) { continue; }
            CPX #31
            if (Z) { continue; }
            STA input, X
            INX
            PHX
            Print.Char();
            PLX
        }
        STZ input, X
        Print.NewLine();
    }

    // the text at A, Y
    say()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }
}

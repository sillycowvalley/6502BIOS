unit Stub
{
    friend Runtime;
    friend Loader;

    // hvmd's side of the debugger (Applets/Hopper/VM/Docs/HVM.md, "hvmd"): Reggie-16's machine-mode
    // line protocol over the serial port. A debug build has a LINE before each source line's code;
    // at each one hvmd reads what the debugger sent and stops when a breakpoint or a step says so.
    //
    // The debugger's lines: "c" go on, "s" step into, "n" step over, "o" step out, "!" stop at the
    // next line, "b W" and "d W" a breakpoint on LINE W set and cleared, "D" every one cleared,
    // "r" the VM's registers, "m A N" N bytes from address A, "k HH.." keys for the program, "q"
    // the end. Numbers are hex. hvmd answers in APC frames (ESC _ text ESC \), which a terminal
    // does not show, so they and the program's own output share the line: "stop W" when the
    // program stops at LINE W, "ok", "r P B C S F G" (the program counter's image offset, the
    // image's address, the call stack's depth, the value stack's pointer, the frame's base, the
    // globals' address),
    // "m A HH..", "?" for a line it does not know, and "end" when the program ends. c, s, n, o,
    // ! and k have no answer. While hvmd debugs, every key comes from "k": the program's ReadChar
    // and IsAvailable take them from its buffer.

    const byte stubSlots  = 0x88;          // 0x88..0x9A
    const byte mode       = stubSlots+0;   // 0 go, 1 into, 2 over, 3 out, 4 stop at the next line
    const byte stepL      = stubSlots+1;   // the line a step started from
    const byte stepH      = stubSlots+2;
    const byte stepDepth  = stubSlots+3;   // CSP as it started
    const byte lineL      = stubSlots+4;   // the LINE being run
    const byte lineH      = stubSlots+5;
    const byte keyHead    = stubSlots+6;   // the keys: taken from Head, put at Tail
    const byte keyTail    = stubSlots+7;
    const byte bpCount    = stubSlots+8;   // the breakpoints set
    const byte cmdLen     = stubSlots+9;   // the line read
    const byte at         = stubSlots+10;  // where the line is read
    const byte numL       = stubSlots+11;  // a number read
    const byte numH       = stubSlots+12;
    const byte addrL      = stubSlots+13;  // m's address
    const byte addrH      = stubSlots+14;
    const byte resume     = stubSlots+15;  // a line that sets the program going was read
    const byte globalsL   = stubSlots+16;  // the globals' block (the loader's), for r
    const byte globalsH   = stubSlots+17;
    const byte pollCount  = stubSlots+18;  // the lines until the next look at what the debugger sent

    // A running program looks at what the debugger sent every pollEvery lines, not at every line:
    // breakpoints and steps are tested at every line all the same, so they stay exact; a pause
    // (!) or a breakpoint set while it runs takes effect within pollEvery lines
    const byte pollEvery  = 32;

    // Above the call stack's 224 entries in its three pages (Runtime.callDepth: hvmd's calls stop
    // there), so the EXT handlers have page 0xD9 to themselves
    const uint bpTable    = 0xDCE0;        // 16 breakpoints: LINE operands, low byte first
    const byte bpMax      = 16;
    const uint keyBuffer  = 0xDDE0;        // 16 keys, a ring
    const uint cmdBuffer  = 0xDEE0;        // the line read (31 characters and a 0)
    const byte cmdMax     = 31;

    const string sStop    = "stop ";
    const string sEnd     = "end";
    const string sOk      = "ok";
    const string sWhat    = "?";

    // Before the program starts: no breakpoints, no keys, and a stop at its first line
    Initialize()
    {
        LDA #4
        STA mode
        STZ bpCount
        STZ keyHead
        STZ keyTail
        LDA #1
        STA pollCount
    }

    // LINE: lineL/H = its operand. Reads what the debugger sent and stops when the program should.
    // Uses A, X, Y (Runtime keeps its own).
    Line()
    {
        DEC pollCount
        if (Z)
        {
            LDA # pollEvery
            STA pollCount
            Poll();
        }
        LDA mode
        if (NZ)
        {
            CMP #4
            if (Z) { stopped(); return; }
            CMP #3
            if (Z)                       // out: once CSP is less
            {
                LDA Runtime.CSP
                CMP stepDepth
                if (C) { return; }       // as deep or deeper
                stopped();
                return;
            }
            CMP #2
            if (Z)                       // over: CSP less, or the same and a new line
            {
                LDA Runtime.CSP
                CMP stepDepth
                if (C)
                {
                    if (NZ) { return; }  // deeper
                    sameLine();
                    if (C) { return; }
                }
                stopped();
                return;
            }
            LDA Runtime.CSP              // into: a new line, or another depth
            CMP stepDepth
            if (Z)
            {
                sameLine();
                if (C) { return; }
            }
            stopped();
            return;
        }
        LDX bpCount                      // going: a breakpoint on this line
        loop
        {
            DEX
            if (MI) { break; }
            TXA
            ASL A
            TAY
            LDA bpTable, Y
            CMP lineL
            if (Z)
            {
                LDA bpTable+1, Y
                CMP lineH
                if (Z)
                {
                    stopped();
                    return;
                }
            }
        }
    }

    // C set when the line is the one the step started from
    sameLine()
    {
        LDA lineL
        CMP stepL
        if (Z)
        {
            LDA lineH
            CMP stepH
            if (Z) { SEC return; }
        }
        CLC
    }

    // The program stops at lineL/H: says so, then does what the debugger says until it goes on
    stopped()
    {
        frameStart();
        LDA #(sStop % 256)
        STA ZP.STRL
        LDA #(sStop / 256)
        STA ZP.STRH
        Print.String();
        LDA lineH
        Print.Hex();
        LDA lineL
        Print.Hex();
        frameEnd();
        loop
        {
            command();
            LDA resume
            if (NZ) { break; }
        }
        LDA lineL                        // a step starts here
        STA stepL
        LDA lineH
        STA stepH
        LDA Runtime.CSP
        STA stepDepth
    }

    // Does each line the debugger has sent, without waiting for one
    Poll()
    {
        loop
        {
            Serial.IsAvailable();
            if (NC) { break; }
            command();
        }
    }

    // ReadChar's key: waits for one, doing the debugger's lines meanwhile
    ReadKey()
    {
        loop
        {
            LDA keyHead
            CMP keyTail
            if (NZ) { break; }
            command();
        }
        LDX keyHead
        LDA keyBuffer, X
        PHA
        INX
        TXA
        AND #0x0F
        STA keyHead
        PLA
    }

    // IsAvailable's answer: C set when a key is waiting (the debugger's lines done first)
    HasKey()
    {
        Poll();
        LDA keyHead
        CMP keyTail
        CLC
        if (NZ) { SEC }
    }

    // The program has ended: says so
    End()
    {
        frameStart();
        LDA #(sEnd % 256)
        STA ZP.STRL
        LDA #(sEnd / 256)
        STA ZP.STRH
        Print.String();
        frameEnd();
    }

    // Reads a line from the debugger and does it; resume says whether it sets the program going
    command()
    {
        STZ resume
        STZ cmdLen
        loop
        {
            Serial.WaitForChar();
            CMP #0x0D
            if (Z) { break; }
            CMP #0x0A
            if (Z) { break; }
            LDX cmdLen
            CPX # cmdMax
            if (NC)
            {
                STA cmdBuffer, X
                INC cmdLen
            }
        }
        LDX cmdLen
        if (Z) { return; }               // an empty line (the LF after a CR)
        STZ cmdBuffer, X
        LDA #1
        STA at
        LDA cmdBuffer
        CMP #'c'
        if (Z) { LDA #0 goOn(); return; }
        CMP #'s'
        if (Z) { LDA #1 goOn(); return; }
        CMP #'n'
        if (Z) { LDA #2 goOn(); return; }
        CMP #'o'
        if (Z) { LDA #3 goOn(); return; }
        CMP #'!'
        if (Z)
        {
            LDA #4
            STA mode
            return;
        }
        CMP #'k'
        if (Z) { keys(); return; }
        CMP #'b'
        if (Z) { setBreakpoint(); return; }
        CMP #'d'
        if (Z) { clearBreakpoint(); answer(); return; }
        CMP #'D'
        if (Z) { STZ bpCount answer(); return; }
        CMP #'r'
        if (Z) { registers(); return; }
        CMP #'m'
        if (Z) { memory(); return; }
        CMP #'q'
        if (Z) { Runtime.Exit(); }
        LDA #(sWhat % 256)
        STA ZP.STRL
        LDA #(sWhat / 256)
        STA ZP.STRH
        say();
    }

    // c, s, n, o: A = the mode
    goOn()
    {
        STA mode
        LDA #1
        STA resume
    }

    // "ok"
    answer()
    {
        LDA #(sOk % 256)
        STA ZP.STRL
        LDA #(sOk / 256)
        STA ZP.STRH
        say();
    }

    // A frame holding the string at STR
    say()
    {
        frameStart();
        Print.String();
        frameEnd();
    }

    frameStart()
    {
        LDA #0x1B
        Print.Char();
        LDA #'_'
        Print.Char();
    }

    frameEnd()
    {
        LDA #0x1B
        Print.Char();
        LDA #'\\'
        Print.Char();
    }

    // b W: the breakpoint, unless it is set already or there are bpMax
    setBreakpoint()
    {
        number();
        clearBreakpoint();
        LDA bpCount
        CMP # bpMax
        if (NC)
        {
            ASL A
            TAY
            LDA numL
            STA bpTable, Y
            LDA numH
            STA bpTable+1, Y
            INC bpCount
        }
        answer();
    }

    // d W (and b W first): the breakpoint on numL/H taken out, the last moved into its place
    clearBreakpoint()
    {
        LDA cmdBuffer
        CMP #'d'
        if (Z) { number(); }
        LDX bpCount
        loop
        {
            DEX
            if (MI) { break; }
            TXA
            ASL A
            TAY
            LDA bpTable, Y
            CMP numL
            if (Z)
            {
                LDA bpTable+1, Y
                CMP numH
                if (Z)
                {
                    DEC bpCount          // the last one into this one's place
                    LDA bpCount
                    ASL A
                    TAX
                    LDA bpTable, X
                    STA bpTable, Y
                    LDA bpTable+1, X
                    STA bpTable+1, Y
                    break;
                }
            }
        }
    }

    // k HH..: each key into the ring (a full ring drops it)
    keys()
    {
        loop
        {
            number();
            if (NC) { break; }
            LDA keyTail
            INC A
            AND #0x0F
            CMP keyHead
            if (NZ)                      // room
            {
                LDX keyTail
                STA keyTail
                LDA numL
                STA keyBuffer, X
            }
        }
    }

    // r: "r P B C S F G"
    registers()
    {
        frameStart();
        LDA #'r'
        Print.Char();
        Print.Space();
        SEC                              // the program counter's offset in the image
        LDA Runtime.PCY
        SBC Runtime.BaseL
        STA numL
        LDA Runtime.CODEH
        SBC Runtime.BaseH
        Print.Hex();
        LDA numL
        hexSpace();
        LDA Runtime.BaseH
        Print.Hex();
        LDA Runtime.BaseL
        hexSpace();
        LDA Runtime.CSP
        hexSpace();
        LDA Runtime.SPX
        hexSpace();
        LDA Runtime.BP
        hexSpace();
        LDA globalsH
        Print.Hex();
        LDA globalsL
        Print.Hex();
        frameEnd();
    }

    // A in hex, then a space
    hexSpace()
    {
        Print.Hex();
        Print.Space();
    }

    // m A N: "m A HH.." (N up to 64)
    memory()
    {
        number();
        LDA numL
        STA addrL
        LDA numH
        STA addrH
        number();
        LDA numL
        CMP #65
        if (C) { LDA #64 }
        STA numL
        frameStart();
        LDA #'m'
        Print.Char();
        Print.Space();
        LDA addrH
        Print.Hex();
        LDA addrL
        hexSpace();
        LDY #0
        loop
        {
            CPY numL
            if (Z) { break; }
            LDA [addrL], Y
            PHY
            Print.Hex();
            PLY
            INY
        }
        frameEnd();
    }

    // numL/H = the hex number at cmdBuffer[at] (spaces before it passed over), at past it.
    // C set when there was one.
    number()
    {
        STZ numL
        STZ numH
        LDX at
        loop
        {
            LDA cmdBuffer, X
            CMP #' '
            if (NZ) { break; }
            INX
        }
        LDY #0                           // digits read
        loop
        {
            LDA cmdBuffer, X
            CMP #'0'
            if (NC) { break; }
            CMP #('9' + 1)
            if (C)
            {
                ORA #0x20                // a-f or A-F
                CMP #'a'
                if (NC) { break; }
                CMP #('f' + 1)
                if (C) { break; }
                SBC #('a' - 10 - 1)      // C clear: one less
            }
            else
            {
                SBC #('0' - 1)           // C clear
            }
            AND #0x0F
            PHA
            ASL numL                     // num * 16
            ROL numH
            ASL numL
            ROL numH
            ASL numL
            ROL numH
            ASL numL
            ROL numH
            PLA
            ORA numL
            STA numL
            INX
            INY
        }
        STX at
        CPY #1                           // C: a digit was read
    }
}

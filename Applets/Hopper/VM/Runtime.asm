unit Runtime
{
    // The Hopper VM's registers, its fixed pages and its instructions (Applets/Hopper/VM/Docs/HVM.md).
    //
    // Y is the low byte of the program counter and CODEH its page (CODEL is always 0), so the next
    // byte is [CODE], Y. X is the value stack's pointer: the top value is VSLO, X / VSHI, X and the
    // stack grows down (X = 0 when it is empty). Every handler ends with Next(): the next opcode,
    // an even number, becomes the low byte of JV, whose high byte is the page of handler addresses
    // (jumpTable), and the JMP [jumpTable + opcode] at TRAMP goes to its handler.

    uses "OpCodes"

    friend HVM;
    friend Loader;
    friend Objects;
    friend Services;
    friend IntMath;
    friend LongMath;
    friend Lists;
    friend Stub;
    friend Dicts;

    const byte vmSlots  = 0x59;          // 0x59..0x74 (Services: 0x75..0x7F)

    const byte CODE     = vmSlots+0;     // the program counter's page (CODEL = 0)
    const byte CODEL    = vmSlots+0;
    const byte CODEH    = vmSlots+1;
    const byte TRAMP    = vmSlots+2;     // JMP [jumpTable + opcode]: 0x6C, JVL, JVH
    const byte JVL      = vmSlots+3;
    const byte JVH      = vmSlots+4;
    const byte BP       = vmSlots+5;     // the frame's base: an index into the value stack
    const byte CSP      = vmSlots+6;     // the call stack's pointer (0: no call to return from)
    const byte PCY      = vmSlots+7;     // Y kept while a handler uses Y
    const byte SPX      = vmSlots+8;     // X kept across BIOS calls
    const byte T0       = vmSlots+9;     // handlers' scratch
    const byte T1       = vmSlots+10;
    const byte T2       = vmSlots+11;
    const byte T3       = vmSlots+12;
    const byte T4       = vmSlots+13;
    const byte T5       = vmSlots+14;
    const byte BreakSP  = vmSlots+15;    // the 6502 stack as Hopper() started
    const byte BaseL    = vmSlots+16;    // the image's address (for a fault's report)
    const byte BaseH    = vmSlots+17;
    const byte O0       = vmSlots+18;    // Objects' pointers
    const byte O0L      = vmSlots+18;
    const byte O0H      = vmSlots+19;
    const byte O1       = vmSlots+20;
    const byte O1L      = vmSlots+20;
    const byte O1H      = vmSlots+21;
    const byte O2       = vmSlots+22;
    const byte O2L      = vmSlots+22;
    const byte O2H      = vmSlots+23;
    const byte G0       = vmSlots+24;    // a variable's address (globals) or slot (locals)
    const byte G0L      = vmSlots+24;
    const byte G0H      = vmSlots+25;
    const byte LEN      = vmSlots+26;    // a length or a count
    const byte LENL     = vmSlots+26;
    const byte LENH     = vmSlots+27;

    // The fixed pages, at the top of RAM: VM.claimPages() takes them from the heap before
    // anything else, so their addresses are constants.
    const uint pagesStart = 0xD900;      // the heap block's header, then pagesStart+2 .. 0xD9FF unused
    const uint VSLO       = 0xDA00;      // the value stack: low bytes
    const uint VSHI       = 0xDB00;      // and high bytes
    const uint VSLOM1     = 0xD9FF;      // the value just popped (after INX)
    const uint VSHIM1     = 0xDAFF;
    const uint VSLO1      = 0xDA01;      // the second value
    const uint VSHI1      = 0xDB01;
    const uint VSLO2      = 0xDA02;
    const uint VSHI2      = 0xDB02;
    const uint VSLO3      = 0xDA03;
    const uint VSHI3      = 0xDB03;
    const uint CSLO       = 0xDC00;      // the call stack: the return address's low byte
    const uint CSHI       = 0xDD00;      // its page
    const uint CSBP       = 0xDE00;      // the caller's BP
    const uint jumpTable  = 0xDF00;      // the handlers, at each opcode's offset
    const byte jumpPage   = 0xDF;

    const byte headroom   = 32;          // values a method may push above its frame
    const byte callDepth  = 0xE0;        // hvmd's calls stop at 224: its stub's buffers are above them

    // The instructions behind EXT: their handlers in the page under the value stack, past the
    // heap block's header (pagesStart), reached through a second trampoline in the loader's zero
    // page, free once the program is loaded
    const uint extTable   = 0xD900;
    const byte extPage    = 0xD9;
    const byte ETRAMP     = 0x85;        // JMP [extTable + sub-opcode]: 0x6C, EJVL, EJVH
    const byte EJVL       = 0x86;
    const byte EJVH       = 0x87;

    const OpCode[] opCodeJumps;
    const ExtOpCode[] extJumps;

    // A = the next byte of code
    Fetch() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
    }

    // Dispatches the next instruction
    Next() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STA JVL
        JMP TRAMP
    }

    // Copies opCodeJumps to jumpTable, extJumps to extTable, and points JV at the first
    Initialize()
    {
        LDY #0
        loop
        {
            LDA opCodeJumps, Y
            STA jumpTable, Y
            INY
            if (Z) { break; }
        }
        LDY #2                   // past the heap block's header
        loop
        {
            LDA extJumps, Y
            STA extTable, Y
            INY
            CPY # (ExtOpCode.PSUBI + 2)
            if (Z) { break; }
        }
        LDA #0x6C                // JMP [abs]
        STA TRAMP
        LDA # jumpPage
        STA JVH
        STZ CODEL
        STZ BP
        STZ CSP
    }

    // Faults: A = the code. Never returns.
    Overflow()
    {
        LDA # 0x0D
        Fault();
    }
    Conversion()
    {
        LDA # 0x08
        Fault();
    }
    NoDelegate()
    {
        LDA # 0x0F
        Fault();
    }
    KeyNotFound()
    {
        LDA # 0x03
        Fault();
    }
    ListIndex()
    {
        LDA # 0x01
        Fault();
    }
    ArrayIndex()
    {
        LDA # 0x02
        Fault();
    }
    StringIndex()
    {
        LDA # 0x05
        Fault();
    }
    DivisionByZero()
    {
        LDA # 0x04
        Fault();
    }
    StackOverflow()
    {
        LDA # 0x07
        Fault();
    }
    // Y = the call stack's next depth: fault 0x06 past the last (255 calls; hvmd's 224, the stub's
    // buffers above them in the call stack's pages)
    callLimit() inline
    {
#ifdef DEBUGGER
        CPY # callDepth
#endif
        if (Z) { CallOverflow(); }
    }

    CallOverflow()
    {
        LDA # 0x06
        Fault();
    }

    // X = the slot of the local operand (the value stack's pointer kept in SPX); Y at the byte
    // after the operand
    localX() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STX SPX
        CLC
        ADC BP
        TAX
    }

    // The program counter one on (C and V kept)
    stepY() inline
    {
        INY
        if (Z) { INC CODEH }
    }

    // The array O0 in the global at T0/T1 gets its own copy if anything else holds it
    arrayOwnGlobal() inline
    {
        LDY #1
        LDA [O0], Y
        if (Z)
        {
            LDA [O0]
            CMP #1
        }
        if (NZ)
        {
            LDA T0
            STA G0L
            LDA T1
            STA G0H
            LDA T2               // the index's slot (ArrayCopy uses T2)
            PHA
            Objects.ArrayCopy();
            PLA
            STA T2
        }
    }

    // The array O0 in the variable G0 gets its own copy if anything else holds it; T2 kept
    arrayOwnKeep() inline
    {
        LDY #1
        LDA [O0], Y
        if (Z)
        {
            LDA [O0]
            CMP #1
        }
        if (NZ)
        {
            LDA T2
            PHA
            Objects.ArrayCopy();
            PLA
            STA T2
        }
    }

    // T2 = the slot of the first local operand, Y = the slot of the second; PCY keeps the
    // program counter's byte
    twoLocals() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        CLC
        ADC BP
        STA T2
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STY PCY
        CLC
        ADC BP
        TAY
    }

    // The array O0, the index in the local at slot T2: O1 = O0 + the index (twice it for words),
    // so the element is at O1 + 6; Z set for words. Faults 0x02 outside the array.
    slotElement() inline
    {
        STX SPX
        LDX T2
        LDY #5
        LDA VSHI, X
        CMP [O0], Y
        if (Z)
        {
            DEY
            LDA VSLO, X
            CMP [O0], Y
        }
        if (C) { ArrayIndex(); }
        LDY #3
        LDA [O0], Y
        CMP #2
        if (Z)
        {
            LDA VSLO, X
            ASL A
            STA O1L
            LDA VSHI, X
            ROL A
            STA O1H
            CLC
            LDA O1L
            ADC O0L
            STA O1L
            LDA O1H
            ADC O0H
            STA O1H
            LDX SPX
            LDA #0
        }
        else
        {
            CLC
            LDA VSLO, X
            ADC O0L
            STA O1L
            LDA VSHI, X
            ADC O0H
            STA O1H
            LDX SPX
            LDA #1
        }
    }

    // ADDLW's work: the long local at slot T2 += the int local at slot Y (twoLocals'); fault 0x0D past a long
    addLongWord() inline
    {
        STZ T3               // the int's sign: the long's high word gets it
        LDA VSHI, Y
        if (MI) { DEC T3 }
        STX SPX
        LDX T2
        CLC
        LDA VSLO, X
        ADC VSLO, Y
        STA VSLO, X
        LDA VSHI, X
        ADC VSHI, Y
        STA VSHI, X
        LDA VSLO1, X
        ADC T3
        STA VSLO1, X
        LDA VSHI1, X
        ADC T3
        STA VSHI1, X
        LDX SPX
        if (V) { Overflow(); }
    }

    // The byte array O0, the index in the local at slot T2: O1 = O0 + the index, so the element is
    // at O1 + 6 (the typed forms: no test of the element's size). Faults 0x02 outside the array.
    slotByte() inline
    {
        STX SPX
        LDX T2
        LDY #5
        LDA VSHI, X
        CMP [O0], Y
        if (Z)
        {
            DEY
            LDA VSLO, X
            CMP [O0], Y
        }
        if (C) { ArrayIndex(); }
        CLC
        LDA VSLO, X
        ADC O0L
        STA O1L
        LDA VSHI, X
        ADC O0H
        STA O1H
        LDX SPX
    }

    // slotByte without the bounds test: the compiler proved the index in range (the U forms)
    slotByteInRange() inline
    {
        LDY T2
        CLC
        LDA VSLO, Y
        ADC O0L
        STA O1L
        LDA VSHI, Y
        ADC O0H
        STA O1H
    }

    // The element at O1 + 6 (Z set: a word) pushed
    pushElement() inline
    {
        if (Z)
        {
            LDY #6
            DEX
            LDA [O1], Y
            STA VSLO, X
            INY
            LDA [O1], Y
            STA VSHI, X
        }
        else
        {
            LDY #6
            DEX
            LDA [O1], Y
            STA VSLO, X
            STZ VSHI, X
        }
    }

    // The value on top popped into the element at O1 + 6 (Z set: a word)
    popElement() inline
    {
        if (Z)
        {
            LDY #6
            LDA VSLO, X
            STA [O1], Y
            INY
            LDA VSHI, X
            STA [O1], Y
        }
        else
        {
            LDY #6
            LDA VSLO, X
            STA [O1], Y
        }
        INX
    }

    // Y = BP + the operand: the slot of a local. PCY keeps the program counter's byte.
    localSlot() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STY PCY
        CLC
        ADC BP
        TAY
    }

    // T0/T1 = the operand word (an address)
    fetchAddress() inline
    {
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STA T0
        LDA [CODE], Y
        INY
        if (Z) { INC CODEH }
        STA T1
    }

    // The array O0, the index on top: O1 = O0 + the index (twice it for words), so the element is
    // at [O1] + 6. Z: a word element. Out of range (the index unsigned): fault 0x02.
    arrayElement() inline
    {
        LDY #5
        LDA VSHI, X
        CMP [O0], Y
        if (Z)
        {
            DEY
            LDA VSLO, X
            CMP [O0], Y
        }
        if (C) { ArrayIndex(); }
        LDY #3
        LDA [O0], Y
        CMP #2
        if (Z)
        {
            LDA VSLO, X
            ASL A
            STA O1L
            LDA VSHI, X
            ROL A
            STA O1H
            CLC
            LDA O1L
            ADC O0L
            STA O1L
            LDA O1H
            ADC O0H
            STA O1H
            LDA #0
        }
        else
        {
            CLC
            LDA VSLO, X
            ADC O0L
            STA O1L
            LDA VSHI, X
            ADC O0H
            STA O1H
            LDA #1
        }
    }

    // The array O0 on top is read: the element in the index's place
    arrayGet() inline
    {
        arrayElement();
        if (Z)
        {
            LDY #6
            LDA [O1], Y
            STA VSLO, X
            INY
            LDA [O1], Y
            STA VSHI, X
        }
        else
        {
            LDY #6
            LDA [O1], Y
            STA VSLO, X
            STZ VSHI, X
        }
    }

    // The array O0 (one holder: the variable) is written: the value on top, the index under it
    arraySet() inline
    {
        INX
        arrayElement();
        if (Z)
        {
            LDY #6
            LDA VSLOM1, X
            STA [O1], Y
            INY
            LDA VSHIM1, X
            STA [O1], Y
        }
        else
        {
            LDY #6
            LDA VSLOM1, X
            STA [O1], Y
        }
        INX
    }

    // O0 has another holder than the variable G0: the variable gets its own copy (O0)
    arrayOwn() inline
    {
        LDY #1
        LDA [O0], Y
        if (Z)
        {
            LDA [O0]
            CMP #1
        }
        if (NZ) { Objects.ArrayCopy(); }
    }

    // A = 1 if C, else 0, as the second value, which becomes the top (a comparison's bool)
    boolFromC() inline
    {
        LDA #0
        ROL A
        INX
        STA VSLO, X
        STZ VSHI, X
    }

    // Runs the program from CODEH:Y with an empty value stack. Never returns: HALT, the entry's
    // return, a fault or a break goes back to the BIOS through VM.Exit().
    Execute() noopt
    {
        LDA #0x6C                // JMP [abs]: EXT's trampoline (the loader is done with 0x85..0x87)
        STA ETRAMP
        LDA # extPage
        STA EJVH
        LDX #0xFF                // empty: 255 free values
        STX BP
        loop
        {
            Next();

// ---- constants
PUSHI:
PUSHA:
            DEX
            Fetch();
            STA VSLO, X
            Fetch();
            STA VSHI, X
            Next();
PUSHC:
            // a constant object: the value stack is one more holder
            DEX
            Fetch();
            STA VSLO, X
            STA O0L
            Fetch();
            STA VSHI, X
            STA O0H
            STY PCY
            Objects.AddRef();
            LDY PCY
            Next();
PUSHIB:
            DEX
            Fetch();
            STA VSLO, X
            STZ VSHI, X
            Next();
PUSHI0:
            DEX
            STZ VSLO, X
            STZ VSHI, X
            Next();
PUSHI1:
            DEX
            LDA #1
            STA VSLO, X
            STZ VSHI, X
            Next();
PUSHIM1:
            DEX
            LDA #0xFF
            STA VSLO, X
            STA VSHI, X
            JMP nextShared

// ---- locals: the operand is the slot's offset from BP
PUSHL:
            localSlot();
            DEX
            LDA VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            STA VSHI, X
            LDY PCY
            Next();
STL:
            localSlot();
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            INX
            LDY PCY
            Next();
PUSHLL:
            // a long: its low word in the slot, its high word in the next; the low word on top
            localSlot();
            DEX
            LDA VSLO1, Y
            STA VSLO, X
            LDA VSHI1, Y
            STA VSHI, X
            DEX
            LDA VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            STA VSHI, X
            LDY PCY
            Next();
STLL:
            localSlot();
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            LDA VSLO1, X
            STA VSLO1, Y
            LDA VSHI1, X
            STA VSHI1, Y
            INX
            INX
            LDY PCY
            Next();
INCL:
            localSlot();
            CLC
            LDA VSLO, Y
            ADC #1
            STA VSLO, Y
            LDA VSHI, Y
            ADC #0
            STA VSHI, Y
            if (V) { Overflow(); }
            LDY PCY
            Next();
INCLU:
            localSlot();
            CLC
            LDA VSLO, Y
            ADC #1
            STA VSLO, Y
            LDA VSHI, Y
            ADC #0
            STA VSHI, Y
            if (C) { Overflow(); }
            LDY PCY
            Next();
DECL:
            localSlot();
            SEC
            LDA VSLO, Y
            SBC #1
            STA VSLO, Y
            LDA VSHI, Y
            SBC #0
            STA VSHI, Y
            if (V) { Overflow(); }
            LDY PCY
            Next();
DECLU:
            localSlot();
            SEC
            LDA VSLO, Y
            SBC #1
            STA VSLO, Y
            LDA VSHI, Y
            SBC #0
            STA VSHI, Y
            if (NC) { Overflow(); }
            LDY PCY
            Next();

// ---- globals: the operand is the global's address
PUSHG:
            fetchAddress();
            STY PCY
            DEX
            LDA [T0]
            STA VSLO, X
            LDY #1
            LDA [T0], Y
            STA VSHI, X
            LDY PCY
            Next();
STG:
            fetchAddress();
            LDA VSLO, X
            STA [T0]
            STY PCY
            LDY #1
            LDA VSHI, X
            STA [T0], Y
            INX
            LDY PCY
            Next();
PUSHGL:
            fetchAddress();
            STY PCY
            DEX
            LDY #2
            LDA [T0], Y
            STA VSLO, X
            INY
            LDA [T0], Y
            STA VSHI, X
            DEX
            LDA [T0]
            STA VSLO, X
            LDY #1
            LDA [T0], Y
            STA VSHI, X
            LDY PCY
            Next();
STGL:
            fetchAddress();
            STY PCY
            LDA VSLO, X
            STA [T0]
            LDY #1
            LDA VSHI, X
            STA [T0], Y
            INY
            LDA VSLO1, X
            STA [T0], Y
            INY
            LDA VSHI1, X
            STA [T0], Y
            INX
            INX
            LDY PCY
            Next();

// ---- references: a slot or a global that holds an object is one of its holders
PUSHLR:
            localSlot();
            DEX
            LDA VSLO, Y
            STA VSLO, X
            STA O0L
            LDA VSHI, Y
            STA VSHI, X
            STA O0H
            Objects.AddRef();
            LDY PCY
            Next();
STLR:
            localSlot();
            LDA VSLO, Y          // the old object
            STA O0L
            LDA VSHI, Y
            STA O0H
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            INX
            Objects.Release();
            LDY PCY
            Next();
PUSHGR:
            fetchAddress();
            STY PCY
            DEX
            LDA [T0]
            STA VSLO, X
            STA O0L
            LDY #1
            LDA [T0], Y
            STA VSHI, X
            STA O0H
            Objects.AddRef();
            LDY PCY
            Next();
STGR:
            fetchAddress();
            STY PCY
            LDA [T0]
            STA O0L
            LDA VSLO, X
            STA [T0]
            LDY #1
            LDA [T0], Y
            STA O0H
            LDA VSHI, X
            STA [T0], Y
            INX
            Objects.Release();
            LDY PCY
            Next();
DROPR:
            STY PCY
            LDA VSLO, X
            STA O0L
            LDA VSHI, X
            STA O0H
            INX
            Objects.Release();
            LDY PCY
            JMP nextShared
RELL:
            localSlot();
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            LDA #0
            STA VSLO, Y
            STA VSHI, Y
            Objects.Release();
            LDY PCY
            Next();

// ---- ref arguments: a slot's index (high byte 0) or a global's address
PUSHLA:
            Fetch();
            CLC
            ADC BP
            DEX
            STA VSLO, X
            STZ VSHI, X
            Next();
PUSHRL:
            localSlot();
            DEX
            LDA VSLO, Y
            STA T0
            LDA VSHI, Y
            STA T1
            if (Z)               // a slot
            {
                LDY T0
                LDA VSLO, Y
                STA VSLO, X
                LDA VSHI, Y
                STA VSHI, X
            }
            else
            {
                LDA [T0]
                STA VSLO, X
                LDY #1
                LDA [T0], Y
                STA VSHI, X
            }
            LDY PCY
            JMP nextShared
STRL:
            localSlot();
            LDA VSLO, Y
            STA T0
            LDA VSHI, Y
            STA T1
            if (Z)               // a slot
            {
                LDY T0
                LDA VSLO, X
                STA VSLO, Y
                LDA VSHI, X
                STA VSHI, Y
            }
            else
            {
                LDA VSLO, X
                STA [T0]
                LDY #1
                LDA VSHI, X
                STA [T0], Y
            }
            INX
            LDY PCY
            Next();

// ---- the stack
DROP:
            INX
            Next();
DROP2:
            INX
            INX
            JMP nextShared
DUP:
            DEX
            LDA VSLO1, X
            STA VSLO, X
            LDA VSHI1, X
            STA VSHI, X
            JMP nextShared
SWAP:
            LDA VSLO, X
            STA T0
            LDA VSHI, X
            STA T1
            LDA VSLO1, X
            STA VSLO, X
            LDA VSHI1, X
            STA VSHI, X
            LDA T0
            STA VSLO1, X
            LDA T1
            STA VSHI1, X
            JMP nextShared

// ---- arithmetic on the two top values: the second op the top, checked
ADD:
            CLC
            LDA VSLO1, X
            ADC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            ADC VSHI, X
            STA VSHI1, X
            if (V) { STY PCY Overflow(); }
            INX
            Next();
ADDSTL:
            // fused: ADD and STL l: s + t, checked int, into local l
            localSlot();
            CLC
            LDA VSLO1, X
            ADC VSLO, X
            STA VSLO, Y
            LDA VSHI1, X
            ADC VSHI, X
            STA VSHI, Y
            if (V) { Overflow(); }
            INX
            INX
            LDY PCY
            Next();
SUB:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            SBC VSHI, X
            STA VSHI1, X
            if (V) { STY PCY Overflow(); }
            INX
            Next();
ADDU:
            CLC
            LDA VSLO1, X
            ADC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            ADC VSHI, X
            STA VSHI1, X
            if (C) { STY PCY Overflow(); }
            INX
            Next();
SUBU:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            SBC VSHI, X
            STA VSHI1, X
            if (NC) { STY PCY Overflow(); }
            INX
            Next();
NEG:
            SEC
            LDA #0
            SBC VSLO, X
            STA VSLO, X
            LDA #0
            SBC VSHI, X
            STA VSHI, X
            if (V) { STY PCY Overflow(); }
            JMP nextShared
MUL:
            STY PCY
            IntMath.MulSigned();
            LDY PCY
            Next();
MULLL:
            // PUSHL2 and MUL: the first local times the second, pushed
            twoLocals();
            DEX
            LDA VSLO, Y
            STA ZP.TOP0
            LDA VSHI, Y
            STA ZP.TOP1
            LDY T2
            LDA VSLO, Y
            STA ZP.NEXT0
            LDA VSHI, Y
            STA ZP.NEXT1
            IntMath.mulSigned();
            LDY PCY
            Next();
DIVLL:
            // PUSHL2 and DIV: the first local over the second, pushed
            twoLocals();
            DEX
            LDA VSLO, Y
            STA ZP.TOP0
            LDA VSHI, Y
            STA ZP.TOP1
            LDY T2
            LDA VSLO, Y
            STA ZP.NEXT0
            LDA VSHI, Y
            STA ZP.NEXT1
            BRA divideLoaded
DIVIB:
            // PUSHIB and DIV: the top over a byte
            Fetch();
            STY PCY
            STA ZP.TOP0
            STZ ZP.TOP1
            LDA VSLO, X
            STA ZP.NEXT0
            LDA VSHI, X
            STA ZP.NEXT1
divideLoaded:
            LDA #0b00000010
            STA T3
            IntMath.divide();
            LDY PCY
            Next();
MULU:
            STY PCY
            IntMath.MulUnsigned();
            LDY PCY
            Next();
DIV:
            STY PCY
            LDA #0b00000010
            IntMath.Divide();
            LDY PCY
            JMP nextShared
MOD:
            STY PCY
            LDA #0b00000011
            IntMath.Divide();
            LDY PCY
            Next();
DIVU:
            STY PCY
            LDA #0b00000000
            IntMath.Divide();
            LDY PCY
            Next();
MODU:
            STY PCY
            LDA #0b00000001
            IntMath.Divide();
            LDY PCY
            Next();
AND:
            LDA VSLO1, X
            AND VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            AND VSHI, X
            STA VSHI1, X
            INX
            Next();
OR:
            LDA VSLO1, X
            ORA VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            ORA VSHI, X
            STA VSHI1, X
            INX
            Next();
XOR:
            LDA VSLO1, X
            EOR VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            EOR VSHI, X
            STA VSHI1, X
            INX
            Next();
COM:
            LDA VSLO, X
            EOR #0xFF
            STA VSLO, X
            LDA VSHI, X
            EOR #0xFF
            STA VSHI, X
            JMP nextShared
NOT:
            LDA VSLO, X
            EOR #1
            STA VSLO, X
            Next();
SHL:
            // the count on top: 0..15
            LDA VSHI, X
            if (NZ) { STY PCY Overflow(); }
            LDA VSLO, X
            CMP #16
            if (C) { STY PCY Overflow(); }
            INX
            STA T0
            loop
            {
                LDA T0
                if (Z) { break; }
                ASL VSLO, X
                ROL VSHI, X
                DEC T0
            }
            Next();
SHR:
            LDA VSHI, X
            if (NZ) { STY PCY Overflow(); }
            LDA VSLO, X
            CMP #16
            if (C) { STY PCY Overflow(); }
            INX
            STA T0
            loop
            {
                LDA T0
                if (Z) { break; }
                LSR VSHI, X
                ROR VSLO, X
                DEC T0
            }
            Next();
ADDI:
            Fetch();
            CLC
            ADC VSLO, X
            STA VSLO, X
            LDA VSHI, X
            ADC #0
            STA VSHI, X
            if (V) { STY PCY Overflow(); }
            Next();
ADDUI:
            Fetch();
            CLC
            ADC VSLO, X
            STA VSLO, X
            LDA VSHI, X
            ADC #0
            STA VSHI, X
            if (C) { STY PCY Overflow(); }
            Next();
CHKB:
            LDA VSHI, X
            if (NZ) { STY PCY Overflow(); }
            Next();
CHK15:
            // a conversion between int and uint: 0..32767
            LDA VSHI, X
            if (MI) { STY PCY Conversion(); }
            Next();
CNVB:
            // a conversion to byte or char: 0..255
            LDA VSHI, X
            if (NZ) { STY PCY Conversion(); }
            Next();

// ---- comparisons: the second value against the top, a bool in their place
EQ:
            LDA VSLO1, X
            CMP VSLO, X
            if (Z)
            {
                LDA VSHI1, X
                CMP VSHI, X
            }
            CLC
            if (Z) { SEC }
            boolFromC();
            Next();
NE:
            LDA VSLO1, X
            CMP VSLO, X
            if (Z)
            {
                LDA VSHI1, X
                CMP VSHI, X
            }
            CLC
            if (NZ) { SEC }
            boolFromC();
            Next();
LT:
            // signed: N of second - top, corrected by V
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            if (V) { EOR #0x80 }
            ASL A                // C = less
            boolFromC();
            Next();
GE:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            if (V) { EOR #0x80 }
            EOR #0x80
            ASL A
            boolFromC();
            JMP nextShared
GT:
            // top < second
            SEC
            LDA VSLO, X
            SBC VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            if (V) { EOR #0x80 }
            ASL A
            boolFromC();
            JMP nextShared
LE:
            SEC
            LDA VSLO, X
            SBC VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            if (V) { EOR #0x80 }
            EOR #0x80
            ASL A
            boolFromC();
            JMP nextShared
LTU:
            // second - top borrows: second < top
            LDA VSLO1, X
            CMP VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            ROL A                // C into bit 0 ...
            EOR #1               // ... less is no carry
            LSR A
            boolFromC();
            JMP nextShared
GEU:
            LDA VSLO1, X
            CMP VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            boolFromC();
            JMP nextShared
GTU:
            LDA VSLO, X
            CMP VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            ROL A
            EOR #1
            LSR A
            boolFromC();
            JMP nextShared
LEU:
            LDA VSLO, X
            CMP VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            boolFromC();
            JMP nextShared

// ---- jumps: an address, or a signed byte from the byte after it
JMP:
            Fetch();
            STA T0
            LDA [CODE], Y
            STA CODEH
            LDY T0
            Next();
JZ:
            INX
            LDA VSLOM1, X
            ORA VSHIM1, X
            if (Z)
            {
                Fetch();
                STA T0
                LDA [CODE], Y
                STA CODEH
                LDY T0
                Next();
            }
            INY
            if (Z) { INC CODEH }
            INY
            if (Z) { INC CODEH }
            Next();
JNZ:
            INX
            LDA VSLOM1, X
            ORA VSHIM1, X
            if (NZ)
            {
                Fetch();
                STA T0
                LDA [CODE], Y
                STA CODEH
                LDY T0
                JMP nextShared
            }
            INY
            if (Z) { INC CODEH }
            INY
            if (Z) { INC CODEH }
            JMP nextShared
STLJMPB:
            // fused: STL l and JMPB r: the top popped into local l, then JMPB's jump (its own copy:
            // JNZB falls into JMPB)
            localSlot();
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            INX
            LDY PCY
            LDA [CODE], Y
            if (MI)
            {
                TYA
                SEC
                ADC [CODE], Y
                TAY
                if (NC) { DEC CODEH }
                Next();
            }
            TYA
            SEC
            ADC [CODE], Y
            TAY
            if (C) { INC CODEH }
            Next();
JZB:
            INX
            LDA VSLOM1, X
            ORA VSHIM1, X
            if (Z) { BRA JMPB }
            INY
            if (Z) { INC CODEH }
            Next();
JNZB:
            INX
            LDA VSLOM1, X
            ORA VSHIM1, X
            if (Z)
            {
                INY
                if (Z) { INC CODEH }
                Next();
            }
JMPB:
            // Y = Y + 1 + the signed byte at Y
            LDA [CODE], Y
            if (MI)
            {
                TYA
                SEC
                ADC [CODE], Y
                TAY
                if (NC) { DEC CODEH }
                Next();
            }
            TYA
            SEC
            ADC [CODE], Y
            TAY
            if (C) { INC CODEH }
            Next();

// ---- calls
PUSHLCALL:
            // fused: PUSHL l and CALL a: local l pushed (the argument), then the call (into CALL)
            localSlot();
            DEX
            LDA VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            STA VSHI, X
            LDY PCY
CALL:
            // the method's address in T0/T1; Y, CODEH the return address
            fetchAddress();
            TYA
            LDY CSP
            STA CSLO, Y
            LDA CODEH
            STA CSHI, Y
            LDA BP
            STA CSBP, Y
            INY
            callLimit();
            STY CSP
            LDA T1
            STA CODEH
            LDY T0
            // every method starts with ENTER: run it without a dispatch, and ENTER 0 (no locals)
            // here: BP = X once the stack's headroom is checked
callEnter:
            INY
            if (Z) { INC CODEH }
            LDA [CODE], Y
            if (NZ) { JMP ENTER }
            INY
            if (Z) { INC CODEH }
            CPX # headroom
            if (NC) { STY PCY StackOverflow(); }
            STX BP
            Next();
            // the bytes this saved, kept: the handlers after it stay where they were
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
            NOP
ENTER:
            // the operand: the locals, zeroed; BP = X after them
            Fetch();
            STA T0
            TXA
            SEC
            SBC T0
            if (NC) { STY PCY StackOverflow(); }
            CMP # headroom
            if (NC) { STY PCY StackOverflow(); }
            LDA T0
            if (NZ)
            {
                loop
                {
                    DEX
                    STZ VSLO, X
                    STZ VSHI, X
                    DEC T0
                    if (Z) { break; }
                }
            }
            STX BP
            Next();
RET:
            // the operand: the frame's locals and arguments, dropped (the program counter is
            // about to be replaced, so the operand is read without moving it)
            LDA [CODE], Y
            CLC
            ADC BP
            TAX
            BRA doReturn
RET1:
            // the top value, then the frame dropped under it
            LDA [CODE], Y
            CLC
            ADC BP
            TAY
            DEY
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            TYA
            TAX
            BRA doReturn
RETL:
            // fused: PUSHL x and RET1 n: the local x, then the frame dropped under it
            LDA [CODE], Y
            CLC
            ADC BP
            TAX                 // the local's slot (the stack's pointer is about to be replaced)
            stepY();
            LDA [CODE], Y
            CLC
            ADC BP
            TAY
            DEY
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            TYA
            TAX
            BRA doReturn
RET0:
            // fused: PUSHI0 and RET1 n: 0 returned, the frame dropped under it
            LDA [CODE], Y
            CLC
            ADC BP
            TAX
            DEX
            STZ VSLO, X
            STZ VSHI, X
            BRA doReturn
RET2:
            LDA [CODE], Y
            CLC
            ADC BP
            TAY
            DEY
            LDA VSLO1, X
            STA VSLO, Y
            LDA VSHI1, X
            STA VSHI, Y
            DEY
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            TYA
            TAX
doReturn:
            LDY CSP
            if (Z) { Exit(); }    // the entry returned
            DEY
            STY CSP
            LDA CSHI, Y
            STA CODEH
            LDA CSBP, Y
            STA BP
            LDA CSLO, Y
            TAY
            Next();

// ---- long: the low word on top, the high word under it
ADDL:
            CLC
            LDA VSLO2, X
            ADC VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            ADC VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            ADC VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            ADC VSHI1, X
            STA VSHI3, X
            if (V) { STY PCY Overflow(); }
            INX
            INX
            Next();
SUBL:
            SEC
            LDA VSLO2, X
            SBC VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            SBC VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            SBC VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            SBC VSHI1, X
            STA VSHI3, X
            if (V) { STY PCY Overflow(); }
            INX
            INX
            Next();
NEGL:
            SEC
            LDA #0
            SBC VSLO, X
            STA VSLO, X
            LDA #0
            SBC VSHI, X
            STA VSHI, X
            LDA #0
            SBC VSLO1, X
            STA VSLO1, X
            LDA #0
            SBC VSHI1, X
            STA VSHI1, X
            if (V) { STY PCY Overflow(); }
            JMP nextShared
MULL:
            STY PCY
            LongMath.Load();
            Long.Mul();
            LongMath.Store();
            LDY PCY
            Next();
DIVL:
            STY PCY
            LongMath.Load();
            Long.Div();
            if (NC) { DivisionByZero(); }
            LongMath.Store();
            LDY PCY
            Next();
MODL:
            STY PCY
            LongMath.Load();
            Long.Mod();
            if (NC) { DivisionByZero(); }
            LongMath.Store();
            LDY PCY
            Next();
EQL:
            STY PCY
            LongMath.Load();
            Long.EQ();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
NEL:
            STY PCY
            LongMath.Load();
            Long.NE();
            LongMath.Bool();
            LDY PCY
            Next();
LTL:
            STY PCY
            LongMath.Load();
            Long.LT();
            LongMath.Bool();
            LDY PCY
            Next();
LEL:
            STY PCY
            LongMath.Load();
            Long.LE();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
GTL:
            STY PCY
            LongMath.Load();
            Long.GT();
            LongMath.Bool();
            LDY PCY
            Next();
GEL:
            STY PCY
            LongMath.Load();
            Long.GE();
            LongMath.Bool();
            LDY PCY
            Next();
ANDL:
            LDA VSLO2, X
            AND VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            AND VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            AND VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            AND VSHI1, X
            STA VSHI3, X
            INX
            INX
            Next();
ORL:
            LDA VSLO2, X
            ORA VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            ORA VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            ORA VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            ORA VSHI1, X
            STA VSHI3, X
            INX
            INX
            JMP nextShared
XORL:
            LDA VSLO2, X
            EOR VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            EOR VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            EOR VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            EOR VSHI1, X
            STA VSHI3, X
            INX
            INX
            JMP nextShared
COML:
            LDA VSLO, X
            EOR #0xFF
            STA VSLO, X
            LDA VSHI, X
            EOR #0xFF
            STA VSHI, X
            LDA VSLO1, X
            EOR #0xFF
            STA VSLO1, X
            LDA VSHI1, X
            EOR #0xFF
            STA VSHI1, X
            JMP nextShared
SHLL:
            // the count on top: 0..31; the long under it
            longShiftCount();
            loop
            {
                LDA T0
                if (Z) { break; }
                ASL VSLO, X
                ROL VSHI, X
                ROL VSLO1, X
                ROL VSHI1, X
                DEC T0
            }
            JMP nextShared
SHRL:
            longShiftCount();
            loop
            {
                LDA T0
                if (Z) { break; }
                LSR VSHI1, X
                ROR VSLO1, X
                ROR VSHI, X
                ROR VSLO, X
                DEC T0
            }
            JMP nextShared
SCMP:
            STY PCY
            Objects.Compare();
            LDY PCY
            JMP nextShared
PUSHRLL:
            // a ref to a long or float: its two slots (the low word's index), or its four bytes
            localSlot();
            LDA VSLO, Y
            STA T0
            LDA VSHI, Y
            STA T1
            DEX
            DEX
            LDA T1
            if (Z)               // a slot
            {
                LDY T0
                LDA VSLO, Y
                STA VSLO, X
                LDA VSHI, Y
                STA VSHI, X
                LDA VSLO1, Y
                STA VSLO1, X
                LDA VSHI1, Y
                STA VSHI1, X
            }
            else
            {
                LDA [T0]
                STA VSLO, X
                LDY #1
                LDA [T0], Y
                STA VSHI, X
                INY
                LDA [T0], Y
                STA VSLO1, X
                INY
                LDA [T0], Y
                STA VSHI1, X
            }
            LDY PCY
            JMP nextShared
STRLL:
            localSlot();
            LDA VSLO, Y
            STA T0
            LDA VSHI, Y
            STA T1
            if (Z)               // a slot
            {
                LDY T0
                LDA VSLO, X
                STA VSLO, Y
                LDA VSHI, X
                STA VSHI, Y
                LDA VSLO1, X
                STA VSLO1, Y
                LDA VSHI1, X
                STA VSHI1, Y
            }
            else
            {
                LDA VSLO, X
                STA [T0]
                LDY #1
                LDA VSHI, X
                STA [T0], Y
                INY
                LDA VSLO1, X
                STA [T0], Y
                INY
                LDA VSHI1, X
                STA [T0], Y
            }
            INX
            INX
            LDY PCY
            JMP nextShared
WIDEN:
            // an int to a long: its sign under it
            DEX
            LDA VSLO1, X
            STA VSLO, X
            LDA VSHI1, X
            STA VSHI, X
            LDA #0
            BIT VSHI, X
            if (MI) { LDA #0xFF }
            STA VSLO1, X
            STA VSHI1, X
            Next();
WIDENU:
            DEX
            LDA VSLO1, X
            STA VSLO, X
            LDA VSHI1, X
            STA VSHI, X
            STZ VSLO1, X
            STZ VSHI1, X
            Next();
NARROWI:
            // the high word must be the low word's sign
            LDA #0
            BIT VSHI, X
            if (MI) { LDA #0xFF }
            CMP VSLO1, X
            if (NZ) { STY PCY Overflow(); }
            CMP VSHI1, X
            if (NZ) { STY PCY Overflow(); }
            bring();
            JMP nextShared
NARROWU:
            LDA VSLO1, X
            ORA VSHI1, X
            if (NZ) { STY PCY Overflow(); }
            bring();
            Next();

// ---- strings and arrays (Objects)
SLEN:
            STY PCY
            Objects.Length();
            LDY PCY
            Next();
SGET:
            STY PCY
            Objects.StringGet();
            LDY PCY
            Next();
SCAT:
            STY PCY
            Objects.Concat();
            LDY PCY
            Next();
SCATC:
            STY PCY
            Objects.ConcatChar();
            LDY PCY
            Next();
SEQ:
            STY PCY
            Objects.Equal();
            LDY PCY
            Next();
ANEW:
            Fetch();
            STY PCY
            Objects.NewArray();
            LDY PCY
            Next();
ACNT:
            STY PCY
            Objects.Length();
            LDY PCY
            Next();
AGETL:
            localSlot();
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            arrayGet();
            LDY PCY
            Next();
AGETG:
            fetchAddress();
            STY PCY
agetgIndexed:
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayGet();
            LDY PCY
            Next();
ASETL:
            // the array in a local: the value on top, the index under it
            localSlot();
            STY G0L              // the slot
            STZ G0H
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            arrayOwn();
            arraySet();
            LDY PCY
            JMP nextShared
ASETG:
            fetchAddress();
            STY PCY
            LDA T0
            STA G0L
            LDA T1
            STA G0H
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwn();
            arraySet();
            LDY PCY
            Next();

// ---- compare and jump: the second value against the top, both dropped; a short jump
JEQ:
            LDA VSLO1, X
            CMP VSLO, X
            if (Z)
            {
                LDA VSHI1, X
                CMP VSHI, X
                if (Z)
                {
                    INX
                    INX
                    JMP JMPB
                }
            }
            INX
            INX
            JMP skipB
JNE:
            LDA VSLO1, X
            CMP VSLO, X
            if (Z)
            {
                LDA VSHI1, X
                CMP VSHI, X
                if (Z)
                {
                    INX
                    INX
                    JMP skipB
                }
            }
            INX
            INX
            JMP JMPB
JLT:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            if (V) { EOR #0x80 }
            ASL A                // C: second < top
            INX
            INX
            if (C) { JMP JMPB }
            JMP skipB
JGE:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            if (V) { EOR #0x80 }
            ASL A
            INX
            INX
            if (NC) { JMP JMPB }
            JMP skipB
JGT:
            SEC
            LDA VSLO, X
            SBC VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            if (V) { EOR #0x80 }
            ASL A                // C: top < second
            INX
            INX
            if (C) { JMP JMPB }
            JMP skipB
JLE:
            SEC
            LDA VSLO, X
            SBC VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            if (V) { EOR #0x80 }
            ASL A
            INX
            INX
            if (NC) { JMP JMPB }
            JMP skipB
JLTU:
            LDA VSLO1, X
            CMP VSLO, X
            LDA VSHI1, X
            SBC VSHI, X          // C: second >= top
            INX
            INX
            if (NC) { JMP JMPB }
            JMP skipB
JGEU:
            LDA VSLO1, X
            CMP VSLO, X
            LDA VSHI1, X
            SBC VSHI, X
            INX
            INX
            if (C) { JMP JMPB }
            JMP skipB
JGTU:
            LDA VSLO, X
            CMP VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X         // C: top >= second
            INX
            INX
            if (NC) { JMP JMPB }
            JMP skipB
JLEU:
            LDA VSLO, X
            CMP VSLO1, X
            LDA VSHI, X
            SBC VSHI1, X
            INX
            INX
            if (C) { JMP JMPB }
skipB:
            INY
            if (Z) { INC CODEH }
            Next();

// ---- fused forms: a local with a constant, two locals, an element by a local index
// a local (T: X while it is read) against the constant after it; the jump's byte last
JEQLI:
            localX();
            LDA VSLO, X
            EOR [CODE], Y
            STA T0
            stepY();
            LDA VSHI, X
            EOR [CODE], Y
            ORA T0
            CMP #1               // C: not equal
            stepY();
            LDX SPX
            if (NC) { JMP JMPB }
            JMP skipB
JNELI:
            localX();
            LDA VSLO, X
            EOR [CODE], Y
            STA T0
            stepY();
            LDA VSHI, X
            EOR [CODE], Y
            ORA T0
            CMP #1               // C: not equal
            stepY();
            LDX SPX
            if (C) { JMP JMPB }
            JMP skipB
JLTLI:
            localX();
            SEC
            LDA VSLO, X
            SBC [CODE], Y
            stepY();
            LDA VSHI, X
            SBC [CODE], Y
            if (V) { EOR #0x80 }
            ASL A                // C: the local < the constant
            stepY();
            LDX SPX
            if (C) { JMP JMPB }
            JMP skipB
JGELI:
            localX();
            SEC
            LDA VSLO, X
            SBC [CODE], Y
            stepY();
            LDA VSHI, X
            SBC [CODE], Y
            if (V) { EOR #0x80 }
            ASL A                // C: the local < the constant
            stepY();
            LDX SPX
            if (NC) { JMP JMPB }
            JMP skipB
JGTLI:
            localX();
            SEC
            LDA [CODE], Y
            SBC VSLO, X
            stepY();
            LDA [CODE], Y
            SBC VSHI, X
            if (V) { EOR #0x80 }
            ASL A                // C: the constant < the local
            stepY();
            LDX SPX
            if (C) { JMP JMPB }
            JMP skipB
JLELI:
            localX();
            BRA jleTest
ADDLWINCJLELI:
            // ADDLW, then INCJLELI: NRL's loop, a sum and its step and test (falls into INCJLELI)
            twoLocals();
            addLongWord();
            LDY PCY
INCJLELI:
            // INCL and JLELI on the same local: the for loop's step and test (falls into the test)
            localX();
            INC VSLO, X
            if (Z)
            {
                INC VSHI, X
                LDA VSHI, X
                CMP #0x80
                if (Z) { STY PCY Overflow(); }
            }
jleTest:
            SEC
            LDA [CODE], Y
            SBC VSLO, X
            stepY();
            LDA [CODE], Y
            SBC VSHI, X
            if (V) { EOR #0x80 }
            ASL A                // C: the constant < the local
            stepY();
            LDX SPX
            if (C) { JMP skipB }
            // the loop again: its jump is back (JMPB's, here without the JMP to it)
            LDA [CODE], Y
            if (MI)
            {
                TYA
                SEC
                ADC [CODE], Y
                TAY
                if (NC) { DEC CODEH }
                Next();
            }
            JMP JMPB
JLTULI:
            localX();
            LDA VSLO, X
            CMP [CODE], Y
            stepY();
            LDA VSHI, X
            SBC [CODE], Y        // C: the local >= the constant
            stepY();
            LDX SPX
            if (NC) { JMP JMPB }
            JMP skipB
JGEULI:
            localX();
            LDA VSLO, X
            CMP [CODE], Y
            stepY();
            LDA VSHI, X
            SBC [CODE], Y        // C: the local >= the constant
            stepY();
            LDX SPX
            if (C) { JMP JMPB }
            JMP skipB
JLEULI:
            localX();
            LDA [CODE], Y
            CMP VSLO, X
            stepY();
            LDA [CODE], Y
            SBC VSHI, X          // C: the constant >= the local
            stepY();
            LDX SPX
            if (C) { JMP JMPB }
            JMP skipB
JGTULI:
            localX();
            LDA [CODE], Y
            CMP VSLO, X
            stepY();
            LDA [CODE], Y
            SBC VSHI, X          // C: the constant >= the local
            stepY();
            LDX SPX
            if (NC) { JMP JMPB }
            JMP skipB
ADDLL:
            // the first local += the second, checked int
            twoLocals();
            STX SPX
            LDX T2
            CLC
            LDA VSLO, X
            ADC VSLO, Y
            STA VSLO, X
            LDA VSHI, X
            ADC VSHI, Y
            STA VSHI, X
            LDX SPX
            if (V) { Overflow(); }
            LDY PCY
            Next();
ADDLLJLELI:
            // ADDLL and JLELI on the first local: a while loop's step and test (the compiler's loop rotation)
            twoLocals();
            STX SPX
            LDX T2
            CLC
            LDA VSLO, X
            ADC VSLO, Y
            STA VSLO, X
            LDA VSHI, X
            ADC VSHI, Y
            STA VSHI, X
            if (V) { Overflow(); }
            LDY PCY
            JMP jleTest
ADDW:
            // UNCHECKED: + that wraps (the same bits for int and uint)
            CLC
            LDA VSLO1, X
            ADC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            ADC VSHI, X
            STA VSHI1, X
            INX
            JMP nextShared
SUBW:
            SEC
            LDA VSLO1, X
            SBC VSLO, X
            STA VSLO1, X
            LDA VSHI1, X
            SBC VSHI, X
            STA VSHI1, X
            INX
            JMP nextShared
MULW:
            STY PCY
            IntMath.MulWrap();
            LDY PCY
            JMP nextShared
NEGW:
            SEC
            LDA #0
            SBC VSLO, X
            STA VSLO, X
            LDA #0
            SBC VSHI, X
            STA VSHI, X
            JMP nextShared
WADDL:
            CLC
            LDA VSLO2, X
            ADC VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            ADC VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            ADC VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            ADC VSHI1, X
            STA VSHI3, X
            INX
            INX
            JMP nextShared
WSUBL:
            SEC
            LDA VSLO2, X
            SBC VSLO, X
            STA VSLO2, X
            LDA VSHI2, X
            SBC VSHI, X
            STA VSHI2, X
            LDA VSLO3, X
            SBC VSLO1, X
            STA VSLO3, X
            LDA VSHI3, X
            SBC VSHI1, X
            STA VSHI3, X
            INX
            INX
            JMP nextShared
WNEGL:
            SEC
            LDA #0
            SBC VSLO, X
            STA VSLO, X
            LDA #0
            SBC VSHI, X
            STA VSHI, X
            LDA #0
            SBC VSLO1, X
            STA VSLO1, X
            LDA #0
            SBC VSHI1, X
            STA VSHI1, X
            JMP nextShared
DNEW:
            Fetch();
            STY PCY
            Dicts.New();
            LDY PCY
            JMP nextShared
DGET:
            Fetch();
            STY PCY
            Dicts.Get();
            LDY PCY
            JMP nextShared
DSET:
            Fetch();
            STY PCY
            Dicts.Set();
            LDY PCY
            JMP nextShared
DHAS:
            Fetch();
            STY PCY
            Dicts.Contains();
            LDY PCY
            JMP nextShared
DREM:
            Fetch();
            STY PCY
            Dicts.Remove();
            LDY PCY
            JMP nextShared
BOX:
            // a value boxed: its type number, then its exact type's id
            Fetch();
            STA T3
            fetchAddress();
            STY PCY
            Objects.Box();
            LDY PCY
            JMP nextShared
UNBOX:
            fetchAddress();
            STY PCY
            Objects.Unbox();
            LDY PCY
            JMP nextShared
TYPEV:
            STY PCY
            Objects.TypeOf();
            LDY PCY
            JMP nextShared
ADDLW:
            // the long local += the int local, widened: PUSHLL, PUSHL, WIDEN, ADDL, STLL in one
            twoLocals();
            addLongWord();
            LDY PCY
            JMP nextShared
ADDULL:
            twoLocals();
            STX SPX
            LDX T2
            CLC
            LDA VSLO, X
            ADC VSLO, Y
            STA VSLO, X
            LDA VSHI, X
            ADC VSHI, Y
            STA VSHI, X
            LDX SPX
            if (C) { Overflow(); }
            LDY PCY
            Next();
STLPUSHL2:
            // fused: STL l and PUSHL2 a b: the top popped into local l, then the two locals pushed (into PUSHL2)
            localSlot();
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            INX
            LDY PCY
PUSHL2:
            // the first local, then the second on top
            twoLocals();
            DEX
            DEX
            LDA VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            STA VSHI, X
            LDY T2
            LDA VSLO, Y
            STA VSLO1, X
            LDA VSHI, Y
            STA VSHI1, X
            LDY PCY
            Next();
PADDI:
            // a local + a byte pushed, checked int
            localSlot();
            STY T2
            LDY PCY
            Fetch();
            STY PCY
            LDY T2
            DEX
            CLC
            ADC VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            ADC #0
            STA VSHI, X
            if (V) { Overflow(); }
            LDY PCY
            Next();
PADDUI:
            localSlot();
            STY T2
            LDY PCY
            Fetch();
            STY PCY
            LDY T2
            DEX
            CLC
            ADC VSLO, Y
            STA VSLO, X
            LDA VSHI, Y
            ADC #0
            STA VSHI, X
            if (C) { Overflow(); }
            LDY PCY
            Next();
PSUBI:
            localSlot();
            STY T2
            LDY PCY
            Fetch();
            STY PCY
            STA T0
            LDY T2
            DEX
            SEC
            LDA VSLO, Y
            SBC T0
            STA VSLO, X
            LDA VSHI, Y
            SBC #0
            STA VSHI, X
            if (V) { Overflow(); }
            LDY PCY
            Next();
PSUBUI:
            localSlot();
            STY T2
            LDY PCY
            Fetch();
            STY PCY
            STA T0
            LDY T2
            DEX
            SEC
            LDA VSLO, Y
            SBC T0
            STA VSLO, X
            LDA VSHI, Y
            SBC #0
            STA VSHI, X
            if (NC) { Overflow(); }
            LDY PCY
            Next();
SUBI:
            Fetch();
            STA T0
            SEC
            LDA VSLO, X
            SBC T0
            STA VSLO, X
            LDA VSHI, X
            SBC #0
            STA VSHI, X
            if (V) { STY PCY Overflow(); }
            Next();
SUBUI:
            Fetch();
            STA T0
            SEC
            LDA VSLO, X
            SBC T0
            STA VSLO, X
            LDA VSHI, X
            SBC #0
            STA VSHI, X
            if (NC) { STY PCY Overflow(); }
            Next();
AGETGL:
            // the global array's element at the local index
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            slotElement();
            pushElement();
            LDY PCY
            Next();
ASETGL:
            // the global array's element at the local index = the value on top
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwnGlobal();
            slotElement();
            popElement();
            LDY PCY
            Next();
ASETGLI:
            // a byte constant into the global array's element at the local index: ASETGL's work,
            // the constant held on the 6502 stack rather than pushed and popped
            Fetch();
            PHA
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwnGlobal();
            slotElement();
            if (Z)
            {
                LDY #7               // a word: its high byte 0
                LDA #0
                STA [O1], Y
                DEY
            }
            else
            {
                LDY #6
            }
            PLA
            STA [O1], Y
            LDY PCY
            Next();
AGETLL:
            // the array in the first local, its element at the second local's index
            twoLocals();
            LDA T2
            STY T2               // the index's slot
            TAY
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            slotElement();
            pushElement();
            LDY PCY
            JMP nextShared
ASETLL:
            twoLocals();
            LDA T2
            STY T2
            TAY
            STY G0L              // the array's slot
            STZ G0H
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            arrayOwnKeep();
            slotElement();
            popElement();
            LDY PCY
            Next();
// ---- the typed forms: a byte array's element (bool, byte, char), no test of the element's size
AGETGLB:
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            slotByte();
            LDY #6
            DEX
            LDA [O1], Y
            STA VSLO, X
            STZ VSHI, X
            LDY PCY
            Next();
AGETGLBJZB:
            // AGETGLB and JZB: the byte element tested and jumped on, never pushed (the sieve's scan)
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            slotByte();
            LDY #6
            LDA [O1], Y
            LDY PCY
            CMP #0               // (LDY set the flags)
            if (Z) { JMP JMPB }
            JMP skipB
AGETGLBJZBU:
            // AGETGLBJZB, the index proved in range: no bounds test
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            slotByteInRange();
            LDY #6
            LDA [O1], Y
            LDY PCY
            CMP #0               // (LDY set the flags)
            if (Z) { JMP JMPB }
            JMP skipB
ASETGLIBU:
            // ASETGLIB, the index proved in range: no bounds test (the array's holders still tested)
            Fetch();
            PHA
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwnGlobal();
            slotByteInRange();
            LDY #6
            PLA
            STA [O1], Y
            LDY PCY
            Next();
MOVL:
            // PUSHL and STL: a local copied into a local
            twoLocals();
            STX SPX
            LDX T2
            LDA VSLO, X
            STA VSLO, Y
            LDA VSHI, X
            STA VSHI, Y
            LDX SPX
            LDY PCY
            Next();
ASETGLB:
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwnGlobal();
            slotByte();
            LDY #6
            LDA VSLO, X
            STA [O1], Y
            INX
            LDY PCY
            Next();
ASETGLIB:
            Fetch();
            PHA
            fetchAddress();
            Fetch();
            STY PCY
            CLC
            ADC BP
            STA T2
            LDA [T0]
            STA O0L
            LDY #1
            LDA [T0], Y
            STA O0H
            arrayOwnGlobal();
            slotByte();
            LDY #6
            PLA
            STA [O1], Y
            LDY PCY
            Next();
AGETLLB:
            twoLocals();
            LDA T2
            STY T2
            TAY
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            slotByte();
            LDY #6
            DEX
            LDA [O1], Y
            STA VSLO, X
            STZ VSHI, X
            LDY PCY
            Next();
ASETLLB:
            twoLocals();
            LDA T2
            STY T2
            TAY
            STY G0L
            STZ G0H
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            arrayOwnKeep();
            slotByte();
            LDY #6
            LDA VSLO, X
            STA [O1], Y
            INX
            LDY PCY
            Next();
EXT:
            Fetch();
            STA EJVL
            JMP ETRAMP
#ifdef DEBUGGER
LINE:
            // a debug build's statement (hvmd): the debugger's turn (Stub.asm)
            Fetch();
            STA Stub.lineL
            Fetch();
            STA Stub.lineH
            STY PCY
            STX SPX
            Stub.Line();
            LDX SPX
            LDY PCY
            JMP nextShared
#endif

// ---- services, the BIOS, memory
SYS:
            Fetch();
            STY PCY
            Services.Dispatch();
            LDY PCY
            Next();
BIOS:
            // A from the top, the BIOS call, then A and C (a bool) on the stack
            Fetch();
            STA T0
            STY PCY
            STX SPX
            LDA VSLO, X
            LDX T0
            biosCall();
            PHP
            LDX SPX
            STA VSLO, X
            STZ VSHI, X
            DEX
            PLP
            LDA #0
            ROL A
            STA VSLO, X
            STZ VSHI, X
            LDY PCY
            JMP nextShared
PUSHZP:
            Fetch();
            STY PCY
            TAY
            DEX
            LDA 0x0000, Y
            STA VSLO, X
            LDA 0x0001, Y
            STA VSHI, X
            LDY PCY
            JMP nextShared
STZP:
            Fetch();
            STY PCY
            TAY
            LDA VSLO, X
            STA 0x0000, Y
            LDA VSHI, X
            STA 0x0001, Y
            INX
            LDY PCY
            JMP nextShared
READB:
            LDA VSLO, X
            STA T0
            LDA VSHI, X
            STA T1
            LDA [T0]
            STA VSLO, X
            STZ VSHI, X
            JMP nextShared
WRITEB:
            // the byte on top, the address under it
            LDA VSLO1, X
            STA T0
            LDA VSHI1, X
            STA T1
            LDA VSLO, X
            STA [T0]
            INX
            INX
            Next();
READW:
            STY PCY
            LDA VSLO, X
            STA T0
            LDA VSHI, X
            STA T1
            LDA [T0]
            STA VSLO, X
            LDY #1
            LDA [T0], Y
            STA VSHI, X
            LDY PCY
            JMP nextShared
WRITEW:
            STY PCY
            LDA VSLO1, X
            STA T0
            LDA VSHI1, X
            STA T1
            LDA VSLO, X
            STA [T0]
            LDY #1
            LDA VSHI, X
            STA [T0], Y
            INX
            INX
            LDY PCY
            JMP nextShared
RNEW:
            // a new record, its members 0 (T0/T1: its descriptor)
            fetchAddress();
            STY PCY
            Objects.NewRecord();
            DEX
            LDA O1L
            STA VSLO, X
            LDA O1H
            STA VSHI, X
            LDY PCY
            Next();
RGET:
            // the member at the operand's slot of the record on top, in its place; the record let go
            Fetch();
            STA T2
            STY PCY
            LDA VSLO, X
            STA O0L
            LDA VSHI, X
            STA O0H
            recordMember();
            LDA T3
            CMP #1
            if (Z)
            {
                // a long: its high word in the record's place, its low word on top
                LDA [O0], Y
                STA T4
                INY
                LDA [O0], Y
                STA T5
                INY
                LDA [O0], Y
                STA VSLO, X
                INY
                LDA [O0], Y
                STA VSHI, X
                DEX
                LDA T4
                STA VSLO, X
                LDA T5
                STA VSHI, X
            }
            else
            {
                LDA [O0], Y
                STA VSLO, X
                INY
                LDA [O0], Y
                STA VSHI, X
            }
            LDA T3
            CMP #3
            if (Z)
            {
                // an object: the stack is one more of its holders
                LDA O0L
                PHA
                LDA O0H
                PHA
                LDA VSLO, X
                STA O0L
                LDA VSHI, X
                STA O0H
                Objects.AddRef();
                PLA
                STA O0H
                PLA
                STA O0L
            }
            Objects.Release();
            LDY PCY
            Next();
RSETL:
            // the record in the local; the value on top into the member at the second operand's slot
            Fetch();
            CLC
            ADC BP
            STA G0L
            STZ G0H
            Fetch();
            STA T2
            STY PCY
            LDY G0L
            LDA VSLO, Y
            STA O0L
            LDA VSHI, Y
            STA O0H
            recordSet();
            LDY PCY
            Next();
RSETG:
            fetchAddress();
            LDA T0
            STA G0L
            LDA T1
            STA G0H
            Fetch();
            STA T2
            STY PCY
            LDA [G0]
            STA O0L
            LDY #1
            LDA [G0], Y
            STA O0H
            recordSet();
            LDY PCY
            JMP nextShared
LNEW:
            // a new empty list of the operand's kind
            Fetch();
            STA T3
            STY PCY
            Lists.New();
            DEX
            LDA O1L
            STA VSLO, X
            LDA O1H
            STA VSHI, X
            LDY PCY
            Next();
LGET:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Get();
            LDY PCY
            Next();
LSET:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Set();
            LDY PCY
            Next();
LAPP:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Append();
            LDY PCY
            Next();
LINS:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Insert();
            LDY PCY
            JMP nextShared
LREM:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Remove();
            LDY PCY
            JMP nextShared
LCLR:
            Fetch();
            STA T3
            STY PCY
            Lists.Slots();
            Lists.Clear();
            LDY PCY
            JMP nextShared
CALLI:
            // a call through the delegate on top (a method's address); 0 holds none: fault 0x0F
            LDA VSLO, X
            STA T0
            LDA VSHI, X
            STA T1
            INX
            ORA T0
            if (Z) { STY PCY NoDelegate(); }
            TYA
            LDY CSP
            STA CSLO, Y
            LDA CODEH
            STA CSHI, Y
            LDA BP
            STA CSBP, Y
            INY
            callLimit();
            STY CSP
            LDA T1
            STA CODEH
            LDY T0
            JMP callEnter         // every method starts with ENTER
            // one byte kept: with the for loop's handlers (jleTest), the handlers after it stay where
            // they were (moved, their branches cross pages differently)
            NOP
#ifdef FLOAT
// ---- float (hvmf only): two values like a long, the low word on top; System/Float.asm's
// IEEE single, through NEXT and TOP as the long handlers use them
FADD:
            STY PCY
            LongMath.load();
            FloatAdd.Add();
            JMP floatStore
FSUB:
            STY PCY
            LongMath.load();
            FloatAdd.Sub();
            JMP floatStore
FMUL:
            STY PCY
            LongMath.load();
            FloatMul.Mul();
            JMP floatStore
FADDL:
            // PUSHLL and FADD: the top + a long local
            localSlot();
            floatLocal();
            FloatAdd.Add();
            JMP floatStore
FSUBL:
            localSlot();
            floatLocal();
            FloatAdd.Sub();
            JMP floatStore
FMULL:
            localSlot();
            floatLocal();
            FloatMul.Mul();
            JMP floatStore
FDIV:
            STY PCY
            LongMath.Load();
            Float.Div();
floatStore:
            // LongMath.Store's work, shared by the four (no call and return)
            LDX SPX
            INX
            INX
            LDA ZP.NEXT0
            STA VSLO, X
            LDA ZP.NEXT1
            STA VSHI, X
            LDA ZP.NEXT2
            STA VSLO1, X
            LDA ZP.NEXT3
            STA VSHI1, X
            LDY PCY
            Next();
FNEG:
            LDA VSHI1, X
            EOR #0x80
            STA VSHI1, X
            JMP nextShared
FEQ:
            STY PCY
            LongMath.Load();
            Float.EQ();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
FNE:
            STY PCY
            LongMath.Load();
            Float.NE();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
FLT:
            STY PCY
            LongMath.Load();
            Float.LT();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
FLE:
            STY PCY
            LongMath.Load();
            Float.LE();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
FGT:
            STY PCY
            LongMath.Load();
            Float.GT();
            LongMath.Bool();
            LDY PCY
            Next();
FGE:
            STY PCY
            LongMath.Load();
            Float.GE();
            LongMath.Bool();
            LDY PCY
            JMP nextShared
FFROML:
            STY PCY
            floatOperand();
            Float.FromLong();
            floatResult();
            LDY PCY
            Next();
FTOL:
            // toward zero; a value past a long faults 0x08
            STY PCY
            floatOperand();
            Float.ToLong();
            if (NC) { Conversion(); }
            floatResult();
            LDY PCY
            JMP nextShared
#endif
HALT:
            Exit();
// ---- the forms added since the handlers above were laid out, here so that those stay where they are
INCG:
            // a global int ++: its address the operand; fault 0x0D past 32,767
            fetchAddress();
            LDA [T0]
            INC A
            STA [T0]
            if (Z)
            {
                STY PCY
                LDY #1
                LDA [T0], Y
                INC A
                STA [T0], Y
                CMP #0x80
                if (Z) { Overflow(); }
                LDY PCY
            }
            Next();
INCGU:
            // a global uint ++: fault 0x0D past 65,535
            fetchAddress();
            LDA [T0]
            INC A
            STA [T0]
            if (Z)
            {
                STY PCY
                LDY #1
                LDA [T0], Y
                INC A
                if (Z) { Overflow(); }
                STA [T0], Y
                LDY PCY
            }
            Next();
DECG:
            // a global int --: fault 0x0D past -32,768
            fetchAddress();
            LDA [T0]
            if (Z)
            {
                STY PCY
                LDY #1
                LDA [T0], Y
                CMP #0x80
                if (Z) { Overflow(); }
                DEC A
                STA [T0], Y
                LDY PCY
                LDA #0
            }
            DEC A
            STA [T0]
            Next();
DECGU:
            // a global uint --: fault 0x0D past 0
            fetchAddress();
            LDA [T0]
            if (Z)
            {
                STY PCY
                LDY #1
                LDA [T0], Y
                if (Z) { Overflow(); }
                DEC A
                STA [T0], Y
                LDY PCY
                LDA #0
            }
            DEC A
            STA [T0]
            Next();
PANDI:
            // PUSHL l, PUSHI k and AND: the local and the constant, pushed
            localX();
            LDA VSLO, X
            AND [CODE], Y
            STA T0
            stepY();
            LDA VSHI, X
            AND [CODE], Y
            stepY();
            LDX SPX
            DEX
            STA VSHI, X
            LDA T0
            STA VSLO, X
            Next();
AGETGG:
            // PUSHG x and AGETG a: the global array a's element at the global x (operands a, then x)
            fetchAddress();
            LDA [CODE], Y
            STA T2
            stepY();
            LDA [CODE], Y
            STA T3
            stepY();
            STY PCY
            DEX
            LDA [T2]
            STA VSLO, X
            LDY #1
            LDA [T2], Y
            STA VSHI, X
            JMP agetgIndexed
DIVLLSTL:
            // DIVLL a b and STL x: the first local over the second, into the local x
            twoLocals();
            DEX
            LDA VSLO, Y
            STA ZP.TOP0
            LDA VSHI, Y
            STA ZP.TOP1
            LDY T2
            LDA VSLO, Y
            STA ZP.NEXT0
            LDA VSHI, Y
            STA ZP.NEXT1
            BRA divideStore
DIVIBSTL:
            // DIVIB b and STL x: the top over a byte, into the local x
            Fetch();
            STY PCY
            STA ZP.TOP0
            STZ ZP.TOP1
            LDA VSLO, X
            STA ZP.NEXT0
            LDA VSHI, X
            STA ZP.NEXT1
divideStore:
            LDA #0b00000010
            STA T3
            IntMath.divide();
            LDY PCY
            JMP STL              // the quotient on top: STL x takes it
nextShared:
            // the cold handlers' dispatch (the hot ones keep their own copy of Next)
            Next();
        }
    }

#ifdef FLOAT
    // FADDL, FSUBL, FMULL: TOP = the long local at slot Y, NEXT = the top long; SPX two under X
    // (floatStore puts the result where the top is)
    floatLocal()
    {
        LDA VSLO, Y
        STA ZP.TOP0
        LDA VSHI, Y
        STA ZP.TOP1
        LDA VSLO1, Y
        STA ZP.TOP2
        LDA VSHI1, Y
        STA ZP.TOP3
        LDA VSLO, X
        STA ZP.NEXT0
        LDA VSHI, X
        STA ZP.NEXT1
        LDA VSLO1, X
        STA ZP.NEXT2
        LDA VSHI1, X
        STA ZP.NEXT3
        DEX
        DEX
        STX SPX
    }
#endif

    // The record O0, slot T2: T0/T1 its descriptor, T3 the member's kind, Y its offset
    recordMember()
    {
        LDY # 4
        LDA [O0], Y
        STA T0
        INY
        LDA [O0], Y
        STA T1
        LDY T2
        INY
        LDA [T0], Y
        STA T3
        LDA T2
        ASL A
        CLC
        ADC # 6
        TAY
    }

    // The record O0 in the variable G0, slot T2: the value on top (a long: two) into the member;
    // the record copied first if anything else holds it; an object member lets the old one go
    recordSet()
    {
        LDY #1
        LDA [O0], Y
        if (Z)
        {
            LDA [O0]
            CMP #1
        }
        if (NZ)
        {
            LDA T2
            PHA
            Objects.RecordCopy();
            PLA
            STA T2
        }
        recordMember();
        LDA T3
        CMP #1
        if (Z)
        {
            LDA VSLO, X
            STA [O0], Y
            INY
            LDA VSHI, X
            STA [O0], Y
            INY
            LDA VSLO1, X
            STA [O0], Y
            INY
            LDA VSHI1, X
            STA [O0], Y
            INX
            INX
            return;
        }
        CMP #3
        if (Z)
        {
            LDA [O0], Y
            PHA
            INY
            LDA [O0], Y
            PHA
            DEY
            LDA VSLO, X
            STA [O0], Y
            INY
            LDA VSHI, X
            STA [O0], Y
            INX
            PLA
            STA O0H
            PLA
            STA O0L
            Objects.Release();
            return;
        }
        LDA VSLO, X
        STA [O0], Y
        INY
        LDA VSHI, X
        STA [O0], Y
        INX
    }

    // A BIOS call: X = its ID
    // SHLL, SHRL: T0 = the count on top (0..31, or fault 0x0D), dropped; the long now on top
    longShiftCount()
    {
        LDA VSHI, X
        if (NZ) { STY PCY Overflow(); }
        LDA VSLO, X
        CMP #32
        if (C) { STY PCY Overflow(); }
        STA T0
        INX
    }

    biosCall()
    {
        JMP [ZP.BIOSDISPATCH]
    }

#ifdef FLOAT
    // NEXT = the two values on top; SPX = X
    floatOperand()
    {
        STX SPX
        LDA VSLO, X
        STA ZP.NEXT0
        LDA VSHI, X
        STA ZP.NEXT1
        LDA VSLO1, X
        STA ZP.NEXT2
        LDA VSHI1, X
        STA ZP.NEXT3
    }

    // NEXT in the two values on top
    floatResult()
    {
        LDX SPX
        LDA ZP.NEXT0
        STA VSLO, X
        LDA ZP.NEXT1
        STA VSHI, X
        LDA ZP.NEXT2
        STA VSLO1, X
        LDA ZP.NEXT3
        STA VSHI1, X
    }
#endif

    // Ends the program: back to the BIOS from VM's Hopper(), with LastError as it is
    Exit()
    {
#ifdef DEBUGGER
        Stub.End();
#endif
        LDA Services.FileState            // a file left open is closed: no byte written is lost
        if (NZ)
        {
            LDA ZP.LastError
            PHA
            Services.Close();
            PLA
            STA ZP.LastError
        }
        LDX BreakSP
        TXS
    }

    // A fault: A = its code; PCY with CODEH the program counter. Prints "fault 0xNN at 0xOOOO" (the
    // offset in the image just past the instruction's opcode or operand), and ends the program
    // with LastError = Failed. A handler that faults with Y the program counter keeps it in PCY
    // first; the methods it calls are called with PCY kept.
    Fault()
    {
        PHA
        LDA #(msgFault % 256)
        STA ZP.STRL
        LDA #(msgFault / 256)
        STA ZP.STRH
        Print.String();
        PLA
        Print.Hex();
        LDA #(msgAt % 256)
        STA ZP.STRL
        LDA #(msgAt / 256)
        STA ZP.STRH
        Print.String();
        SEC
        LDA PCY
        SBC BaseL
        STA T0
        LDA CODEH
        SBC BaseH
        STA T1
        Print.Hex();
        LDA T0
        Print.Hex();
        Print.NewLine();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        Exit();
    }

    const string msgFault = "\nfault 0x";
    const string msgAt    = " at 0x";

    // NARROWI, NARROWU: the low word takes the high word's place
    bring()
    {
        LDA VSLO, X
        STA VSLO1, X
        LDA VSHI, X
        STA VSHI1, X
        INX
    }
}

unit AsmGen
{
    // cc's code generator: walks the AST that the parser built and writes the program as
    // Hopper Assembly (AsmOut), for asm to assemble. Docs/CC.md describes what it writes.
    //
    // Every generate method takes the node in IDX and may munt A, X, Y, IDX, IDY and STR.
    // An error is shown once (the first) and sets genFailed; generation goes on to the end
    // so that the methods need not check, and CC deletes the unfinished file.

    uses "AST"
    uses "Errors"
    uses "AsmOut"
    uses "Utilities"

    friend CC, CC2;

    const byte genSlots    = 0x90;
    const byte frameLocals = genSlots+0;    // L: the current function's locals' bytes
    const byte frameAll    = genSlots+1;    // L + its arguments' bytes
    const byte retType     = genSlots+2;    // its return type (CType)
    const byte loopKinds   = genSlots+3;    // bit 0: the innermost loop is a for
    const byte loopDepth   = genSlots+4;
    const byte strNextL    = genSlots+5;    // the next string's label number
    const byte strNextH    = genSlots+6;
    const byte globalNext  = genSlots+7;    // the next global's zero page address
    const byte srcKind     = genSlots+8;    // Src: the simple operand
    const byte srcOffset   = genSlots+9;    // its frame offset (Local) or address (Global)
    const byte srcValue0   = genSlots+10;   // its value (Imm)
    const byte srcValue1   = genSlots+11;
    const byte srcValue2   = genSlots+12;
    const byte srcValue3   = genSlots+13;
    const byte gT          = genSlots+14;   // a type
    const byte gW          = genSlots+15;   // its width
    const byte gK          = genSlots+16;   // a byte's index
    const byte gOp         = genSlots+17;   // a mnemonic (Op)
    const byte gLeft       = genSlots+18;   // the left side of a binary operation (Src)
    const byte gRight      = genSlots+19;   // the right side
    const byte gTemp       = genSlots+20;
    const byte gTemp2      = genSlots+21;
    const byte genFailed   = genSlots+22;   // not zero once an error was shown
    const byte mainArgs    = genSlots+23;   // main's parameters' bytes (0xFF while it is generated)
    const byte mainSeen    = 0xAF;          // not zero once main was generated
    // 0xA8-0xA9: AST.functionNode
    const byte functionNode  = AST.functionNode;
    const byte functionNodeL = AST.functionNodeL;
    const byte functionNodeH = AST.functionNodeH;
    const byte strList     = genSlots+26;   // the strings to write after the function: 3 bytes each
    const byte strListL    = genSlots+26;
    const byte strListH    = genSlots+27;
    const byte strCount    = genSlots+28;   // bytes used in strList
    const byte gPtr        = genSlots+29;   // printf's place in its format
    const byte gPtrL       = genSlots+29;
    const byte gPtrH       = genSlots+30;
    const byte gNameL      = 0xC0;          // a label's name (Name labels)
    const byte gNameH      = 0xC1;
    const byte gLabelKind  = 0xC2;          // 0: the string label in gLabelL/H, 1: "c" + the name at gName
    const byte gLabelL     = 0xC3;
    const byte gLabelH     = 0xC4;
    const byte gWidth      = 0xC5;          // printf: the width, 'l'
    const byte gLong       = 0xC6;
    const byte parOffsets  = 0xC8;          // a call's parameters' offsets (8)
    const byte parWidths   = 0xD0;          // and widths (8)

    const byte maxParams   = 8;

    // A recursive function keeps its variables in zero page if they are at most saveMax bytes:
    // a call in its cycle pushes those it still needs (callSave).
    const byte saveMax     = 8;
    const byte stmtL       = 0x72;          // the statement being written
    const byte stmtH       = 0x75;
    const byte callNodeL   = parOffsets+0;  // callSave's (before and after a call's parameters)
    const byte callNodeH   = parOffsets+1;
    const byte saveMask    = parOffsets+2;
    const byte savePassed  = parOffsets+3;
    const byte saveBase    = parOffsets+4;
    const byte saveSize    = parOffsets+5;

    // The frame planner (planFrames): a function that can never be active twice at once (it is
    // not recursive) keeps its locals and parameters at fixed zero page addresses after the
    // globals; functions that can be active together get places that do not overlap.
    const byte planL       = 0xD8;          // its block, for n functions: reach bits (n x 16; then the taken and
                                            // pointer callers rows), their nodes (n x 2), places (n)
    const byte planH       = 0xD9;
    const byte fnCount     = 0xDA;
    const byte fI          = 0xDB;
    const byte fJ          = 0xDC;
    const byte changed     = 0xDD;
    const byte pBase       = 0xDE;          // placeFunction's zero page base (0: the frame)
    const byte pNeed       = 0xDF;
    const byte rowA        = 0x64;          // a function's reach bits
    const byte rowAL       = 0x64;
    const byte rowAH       = 0x65;
    const byte rowB        = 0x66;
    const byte rowBL       = 0x66;
    const byte rowBH       = 0x67;
    const byte maxFunctions = 126;
    const byte[] planTable = { 0, 0 };      // the functions' nodes (planL/H + (n + 2) x 16)
    const byte[] planPlaces = { 0, 0 };     // their zero page places (planTable + n x 2)
    const byte zpEnd       = 0xE0;          // 0xE0-0xFF: the board's I/O

    // a Function node's bytes
    const byte fnIndex     = 8;             // its number
    const byte fnBase      = 9;             // its zero page base, 0 if it uses the frame
    const byte fnSize      = 10;            // its locals' and parameters' bytes
    const byte fnLocals    = 11;            // its locals' bytes

    const byte[] bitMasks  = { 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80 };

    enum CType
    {
        Void = 0,
        Char = 1,     // 8 bits, unsigned
        Int  = 2,     // 16 bits, signed
        Ptr  = 3,     // 16 bits, unsigned (char*, FILE*)
        Long = 4,     // 32 bits, signed
        Float = 5,    // 32 bits, IEEE single (System/Float.asm)
    }

    enum Src
    {
        Top    = 0,   // ZP.TOPk
        Next   = 1,   // ZP.NEXTk
        Imm    = 2,   // #srcValuek
        Local  = 3,   // [CRuntime.FP], Y with Y = srcOffset + k
        Global = 4,   // srcOffset + k
        GlobalL = 5,  // lOffset + k (a binary operation's left side)
        LocalL = 6,   // [CRuntime.FP], Y with Y = lOffset + k
        GlobalD = 7,  // dOffset + k (where an assignment's result goes)
        Stack  = 8,   // the 6502 stack, lowest byte first (a binary operation's left side: PLA)
    }

    enum Cond
    {
        IsZ  = 0,
        IsNZ = 1,
        IsC  = 2,
        IsNC = 3,
        IsMI = 4,
        IsPL = 5,
    }

    enum Op
    {
        Lda = 0,
        Sta = 3,
        Ldy = 6,
        Iny = 9,
        Clc = 12,
        Sec = 15,
        Adc = 18,
        Sbc = 21,
        Cmp = 24,
        Ora = 27,
        And = 30,
        Eor = 33,
        Pha = 36,
        Pla = 39,
        Stz = 42,
        Inc = 45,
        Dec = 48,
        Asl = 51,
        Rol = 54,
        Bne = 57,
        Beq = 60,
        Bcs = 63,
        Bcc = 66,
        Cpy = 69,
        Jmp = 72,
        Tya = 75,
        Bmi = 78,
        Bpl = 81,
        Bra = 84,
        Ror = 87,
        Lsr = 90,
    }
    const string mnemonics = "LDASTALDYINYCLCSECADCSBCCMPORAANDEORPHAPLASTZINCDECASLROLBNEBEQBCSBCCCPYJMPTYABMIBPLBRARORLSR";   // 3 letters each: Op

    const byte[] widths   = { 0, 1, 2, 2, 4, 4 };
    const byte[] condText = { 'Z', 0, 0, 'N', 'Z', 0, 'C', 0, 0, 'N', 'C', 0, 'M', 'I', 0, 'P', 'L', 0 };

    const string tTop      = "ZP.TOP";
    const string tNext     = "ZP.NEXT";
    const string tFrame    = "[CRuntime.FP], Y";
    const string tIndTop   = "[ZP.TOP]";
    const string tIndNext  = "[ZP.NEXT]";
    const string tIf       = "if (";
    const string tElse     = "else";
    const string tLoop     = "loop";
    const string tBreak    = "break;";
    const string tContinue = "continue;";
    const string tReturn   = "return;";
    const string tCall     = "();";
    const string tIncA     = "INC A";
    const string tBvc      = "BVC +2";
    const string tLow      = " % 256)";
    const string tHigh     = " / 256)";
    // FP's move, inline (13 cycles, not a call's 25 to 31): CLC, LDA 0x5A (CRuntime.FPL), ADC #n,
    // STA 0x5A, then INC 0x5B (FPH) on a carry (up n bytes) or DEC on none (down 256 - n)
    const string tFrameA   = "CLC\nLDA 0x5A\nADC #";
    const string tFrameB   = "\nSTA 0x5A\nif (";
    const string tFrameUp  = "C) { INC 0x5B }";
    const string tFrameDown= "NC) { DEC 0x5B }";
    const string tLoad16   = "CRuntime.Load16";
    const string tCallTop  = "CRuntime.CallTop";
    const string tLoad32   = "CRuntime.Load32";
    const string tStore16  = "CRuntime.Store16";
    const string tStore32  = "CRuntime.Store32";
    const string tSignFill = "ASL A\nLDA #0\nif (C) { LDA #0xFF }\n";   // A = 0, or 0xFF if its top bit was set
    const string tShl8     = "LDA ZP.TOP0\nSTZ ZP.TOP0\n";               // shiftTo: << 8 (TOP1 in A)
    const string tShr8     = "LDA ZP.TOP1\nSTA ZP.TOP0\n";               // >> 8 (then the fill)
    const string tMathOps  = "ShlShrMulDivMod"; // their names, by BinOpType (from Shl)
    const byte opUnsigned  = 0x40;          // genBinOp: an int * / % cc marked (AST.iUnsigned)
    const byte opSame      = 0x10;          // genBinOp: x * x, the same variable on both sides
    const byte opInTop     = 0x20;          // genBinOp: an int / or % whose left side is worked out in TOP
    const byte opT         = 0x80;          // genBinOp: and its divisor is in A and Y (divArgs)
    const byte opMask      = 0x0F;          // genBinOp: the operator itself
    const string tText     = "CPrint.Text";
    const string tPrintInt = "CPrint.PrintInt";
    const string tPrintLong= "CPrint.PrintLong";
    const string tPrintUns = "CPrint.PrintUnsigned";
    const string tPrintHex = "CPrint.PrintHex";
    const string tPrintStr = "CPrint.PrintString";
    const string tPrintChar= "CPrint.Char";
    const string tGetCh    = "GetCh";
    const string tKbHit    = "KbHit";
    const string tMillis   = "Millis";
    const string tSeconds  = "Seconds";
    const string tDelay    = "Delay";
    const string tPinMode  = "PinMode";
    const string tPinWrite = "PinWrite";
    const string tMalloc   = "Malloc";
    const string tFree     = "Free";
    const string tFOpen    = "FOpen";
    const string tDirEntry = "DirEntry";
    const string tFromLong = "CFloat.FromLong";
    const string tToLong   = "CFloat.ToLong";
    const string tFAdd     = "CFloat.Add";
    const string tFSub     = "CFloat.Sub";
    const string tFMul     = "CFloat.Mul";
    const string tFDiv     = "CFloat.Div";
    const string tFPrint   = "CFloat.Print";
    const string tFLT      = "Float.LT";
    const string tFGT      = "Float.GT";
    const string tFLE      = "Float.LE";
    const string tFGE      = "Float.GE";
    const string tFEQ      = "Float.EQ";
    const string tFNE      = "Float.NE";
    const string tOBegin   = "Begin";
    const string tOClear   = "Clear";
    const string tOShow    = "Show";
    const string tOPixel   = "Pixel";
    const string tORect    = "Rect";
    const string tOChar    = "Char";
    const string tOText    = "Text";
    const string tFClose   = "FClose";
    const string tFGetC    = "FGetC";
    const string tFPutC    = "FPutC";
    const string tFRead    = "FRead";
    const string tFWrite   = "FWrite";
    const string tLdyTop0  = "LDY ZP.TOP0";
    const string tEquals   = " = ";
    const string tConstStr = "const string ";
    const string tConstBytes = "const byte[] ";
    const string tProgram  = "program CProgram\n{\n    #define CPU_65C02S\n\n";
    const string tHopper   = "Hopper()\n{\n    CRuntime.Start();\n    if (C)\n    {\n";
    const string tHopperNoFrames = "Hopper()\n{\n    cmain();\n}\n}\n";
    const string tMainArgs = "        CRuntime.MainArgs();\n";
    const string tMain     = "        cmain();\n        CRuntime.Stop();\n    }\n}\n}\n";
    // a break (Applets/C/Docs/CC.md): cmain() keeps the stack it starts with in 0x66 and makes
    // cbreak() the BIOS's break handler (Address.BreakVector, 0x0643); on Ctrl+C or NMI the BIOS
    // sends the program there, wherever it is, and cbreak() returns from cmain() with that stack
    // a recursive function in zero page starts with this: with at most 0x30 bytes left on the
    // 6502 stack, it says "stack full" and returns from cmain() as failed (CRuntime.StackFull)
    const string tStackCheck = "TSX\nCPX #0x30\nif (NC) { CRuntime.StackFull(); }";
    const string tSaveSP   = "TSX\nSTX 0x66\nLDA #(cbreak % 256)\nSTA 0x0643\nLDA #(cbreak / 256)\nSTA 0x0644";
    const string tCBreak   = "cbreak()\n{\n    LDX 0x66\n    TXS\n}\n";
    const string msgMain   = "main";

    // The built-in functions: their names, in Builtin's order
    enum Builtin
    {
        Printf, Putchar, Getch, Kbhit, Millis, Seconds, Delay, PinMode, DigitalWrite, Malloc, Free,
        // files and the OLED
        Fopen, Fclose, Fgetc, Fputc, Fread, Fwrite, DirEntry,
        OledBegin, OledClear, OledPixel, OledRect, OledChar, OledText, OledShow,
        None
    }
    const byte[] builtinNames = {   // each name: its length, then its letters (Builtin order); 0 ends them
        6, "printf", 7, "putchar", 5, "getch", 5, "kbhit", 6, "millis", 7, "seconds", 5, "delay",
        7, "pinMode", 12, "digitalWrite", 6, "malloc", 4, "free", 5, "fopen", 6, "fclose",
        5, "fgetc", 5, "fputc", 5, "fread", 6, "fwrite", 8, "dirEntry", 9, "oledBegin", 9, "oledClear",
        9, "oledPixel", 8, "oledRect", 8, "oledChar", 8, "oledText", 8, "oledShow", 0
    };

    // ---------------------------------------------------------------- errors

    // Shows error A at the node in IDX, the first time only.
    fail()
    {
        LDX genFailed
        if (NZ) { return; }
        INC genFailed
        Errors.ShowIDX();
    }

    // ---------------------------------------------------------------- writing

    // Writes the mnemonic X and a space. Preserves: X
    mnem()
    {
        letters();
        LDA #' '
        AsmOut.Char();
    }

    // Writes the mnemonic X on a line of its own.
    opLine()
    {
        letters();
        AsmOut.NewLine();
    }

    // Writes the mnemonic X's three letters. Preserves: X
    letters()
    {
        PHX
        LDY #3
        loop
        {
            LDA mnemonics, X
            AsmOut.Char();
            INX
            DEY
            if (Z) { break; }
        }
        PLX
    }

    // Writes the text at A (low), Y (high) and ends the line.
    line()
    {
        AsmOut.Text();
        AsmOut.NewLine();
    }

    // Writes a call: the name at A (low), Y (high) and "();".
    callLine()
    {
        AsmOut.Text();
        LDA #(tCall % 256)
        LDY #(tCall / 256)
        line();
    }

    const byte[] unitBits    = { 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x01, 0x02 };   // the last two: in unitsMore
    const byte[] unitsMore   = { 0 };       // more units the program calls: bit 0 CShift, bit 1 CZP (none other)
    const byte unitFloat     = 0x40;
    // each Builtin's unit (in Builtin's order; None: none)
    const byte[] builtinUnits = {
        0x04, 0x04,                                     // printf, putchar: CPrint
        0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08, 0x08,   // getch .. free: CIo
        0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x10,       // fopen .. dirEntry: CFile
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,       // oled ..: COled
        0x00 };
    // the units' names (unitBits' order), in lower case in their uses lines; a built-in's call
    // in CIo, CFile or COled is its unit's name, '.' and its own (genBuiltin); genBinOp's
    // CMath and CShift are at + 9 and + 53
    const string tUnitPaths  = "CRuntime\0CMath\0CPrint\0CIo\0CFile\0COled\0CFloat\0CMath32\0CShift\0CZP\0";
    const string tUsesPrefix = "uses \"/usr/include/c/";

    // Writes the uses lines for the runtime units the program called (unitsUsed, unitsMore); for
    // one that calls none, CZP (the zero page names and HOPPER_BIOS_APPLET, which every unit uses).
    writeUses()
    {
        LDA unitsUsed
        ORA unitsMore
        if (Z)
        {
            LDA #0x02
            STA unitsMore           // the bit after CShift's: CZP
        }
        LDA #(tUnitPaths % 256)
        STA gNameL
        LDA #(tUnitPaths / 256)
        STA gNameH
        LDX #0
        loop
        {
            LDA unitBits, X
            CPX #8
            if (C) { AND unitsMore } else { AND unitsUsed }
            if (NZ)
            {
                PHX
                LDA #(tUsesPrefix % 256)
                LDY #(tUsesPrefix / 256)
                AsmOut.Text();
                LDY #0
                loop
                {
                    LDA [gNameL], Y
                    if (Z) { break; }
                    ORA #0x20           // in lower case (digits stay)
                    AsmOut.Char();
                    INY
                }
                LDA #'"'
                charLine();
                PLX
            }
            pastName();
            INX
            CPX #10
            if (Z) { break; }
        }
        AsmOut.NewLine();
    }

    // gName past the name it is at (and its 0)
    pastName()
    {
        loop
        {
            LDA [gNameL]
            PHA
            INC gNameL
            if (Z) { INC gNameH }
            PLA
            if (Z) { break; }
        }
    }

    // the names of CIo, CFile and COled in tUnitPaths, by their bits / 8
    const byte[] dotUnits = { 0, 22, 26, 0, 32 };

    // Writes the name of CIo, CFile or COled (its bit in A) and a '.'
    unitDot()
    {
        LSR A
        LSR A
        LSR A
        TAX
        CLC
        LDA dotUnits, X
        ADC #(tUnitPaths % 256)
        PHA
        LDA #(tUnitPaths / 256)
        ADC #0
        TAY
        PLA
        AsmOut.Text();
        LDA #'.'
        AsmOut.Char();
    }

    // Writes "c" and the name at STR (a function's or a global's label)
    cName()
    {
        LDA #'c'
        AsmOut.Char();
        AsmOut.String();
    }

    // Writes "ZP.TOP" and the digit A.
    topK()
    {
        PHA
        LDA #(tTop % 256)
        LDY #(tTop / 256)
        AsmOut.Text();
        PLA
        ORA #'0'
        AsmOut.Char();
    }

    // Writes "ZP.NEXT" and the digit A.
    nextK()
    {
        PHA
        LDA #(tNext % 256)
        LDY #(tNext / 256)
        AsmOut.Text();
        PLA
        ORA #'0'
        AsmOut.Char();
    }

    // Writes the operand Src X for byte A.
    operand()
    {
        CPX #Src.Top
        if (Z) { topK(); return; }
        CPX #Src.Next
        if (Z) { nextK(); return; }
        CPX #Src.Local
        if (NZ) { CPX #Src.LocalL }
        if (Z)
        {
            LDA #(tFrame % 256)
            LDY #(tFrame / 256)
            AsmOut.Text();
            return;
        }
        CPX #Src.GlobalL
        if (Z)
        {
            CLC
            ADC lOffset
            AsmOut.Byte();
            return;
        }
        CPX #Src.GlobalD
        if (Z)
        {
            CLC
            ADC dOffset
            AsmOut.Byte();
            return;
        }
        CPX #Src.Imm
        if (Z)
        {
            TAX
            LDA #'#'
            AsmOut.Char();
            LDA srcValue0, X
            AsmOut.Byte();
            return;
        }
        // Global
        CLC
        ADC srcOffset
        AsmOut.Byte();
    }

    // Before byte A of Src X: Y for a Local ("LDY #offset" for byte 0, else "INY").
    prep()
    {
        CPX #Src.LocalL
        if (Z)
        {
            CMP #0
            if (Z)
            {
                LDA lOffset
                ldy();
                return;
            }
        }
        else
        {
            CPX #Src.Local
            if (NZ) { return; }
            CMP #0
            if (Z)
            {
                LDA srcOffset
                ldy();
                return;
            }
        }
        LDX #Op.Iny
        opLine();
    }

    // Writes "LDY #A" (decimal).
    ldy()
    {
        PHA
        LDX #Op.Ldy
        mnem();
        LDA #'#'
        AsmOut.Char();
        PLA
        AsmOut.Decimal();
        AsmOut.NewLine();
    }

    // Writes "LDA #A" (hexadecimal).
    ldaImm()
    {
        LDX #Op.Lda
        opImm();
    }

    // Writes "LDA #A" (decimal).
    ldaDec()
    {
        PHA
        LDX #Op.Lda
        mnem();
        LDA #'#'
        AsmOut.Char();
        PLA
        AsmOut.Decimal();
        AsmOut.NewLine();
    }

    // Writes the instruction gOp with the operand Src X, byte A.
    opSide()
    {
        PHA
        PHX
        LDX gOp
        mnem();
        PLX
        PLA
        operand();
        AsmOut.NewLine();
    }

    // Writes the instruction X with ZP.TOPk for byte A (gOp = X).
    opTopX()
    {
        STX gOp
        opTop();
    }

    // Writes the instruction Y with the operand Src X, byte A (gOp = Y).
    opSideY()
    {
        STY gOp
        opSide();
    }

    // The next byte: gK + 1, Z set if it is gW.
    stepK()
    {
        INC gK
        LDA gK
        CMP gW
    }

    // Writes byte gK of the simple operand srcKind: LDA (after LDY for a Local)
    ldaSrcK()
    {
        LDA gK
        LDX srcKind
        prep();
        LDY #Op.Lda
        LDA gK
        LDX srcKind
        opSideY();
    }

    // Writes byte gK of the left side gLeft: LDA (after the LDY gLeft and gRight need)
    ldaLeftK()
    {
        LDA gK
        LDX gLeft
        prep();
        LDA gK
        LDX gRight
        prep();
        LDY #Op.Lda
        LDA gK
        LDX gLeft
        opSideY();
    }

    // Writes LDA ZP.TOPk (STA) for byte A.
    ldaTop()
    {
        LDX #Op.Lda
        opTopX();
    }
    staTop()
    {
        LDX #Op.Sta
        opTopX();
    }
    // LDX #Op.x and the writer, shared by their callers
    piSta()
    {
        LDX #Op.Sta
        piSlotOp();
    }
    secLine()
    {
        LDX #Op.Sec
        opLine();
    }
    staMnem()
    {
        LDX #Op.Sta
        mnem();
    }
    stzTop()
    {
        LDX #Op.Stz
        opTopX();
    }
    ldaZp()
    {
        LDX #Op.Lda
        opZp();
    }
    staZp()
    {
        LDX #Op.Sta
        opZp();
    }
    piDec()
    {
        LDX #Op.Dec
        piSlotOp();
    }
    // Writes PLA on a line of its own.
    ldaTop0()
    {
        LDA #0
        ldaTop();
    }
    staTop0()
    {
        LDA #0
        staTop();
    }
    plaLine()
    {
        LDX #Op.Pla
        opLine();
    }


    // Writes gOp ZP.TOPk for byte A.
    opTop()
    {
        LDX #Src.Top
        opSide();
    }

    // Writes "if (" condition A ")" and opens its block.
    openIf()
    {
        PHA
        LDA #(tIf % 256)
        LDY #(tIf / 256)
        AsmOut.Text();
        PLA
        STA gTemp
        ASL A
        ADC gTemp          // * 3
        TAX
        loop
        {
            LDA condText, X
            if (Z) { break; }
            AsmOut.Char();
            INX
        }
        LDA #')'
        charLine();
        openBlock();
    }

    // Writes "{" and goes in a level.
    openBlock()
    {
        LDA #'{'
        charLine();
        INC AsmOut.depth
    }

    // Comes out a level and writes "}".
    closeBlock()
    {
        DEC AsmOut.depth
        LDA #'}'
        charLine();
    }

    // Closes a block and opens its else.
    elseBlock()
    {
        closeBlock();
        LDA #(tElse % 256)
        LDY #(tElse / 256)
        line();
        openBlock();
    }

    // Writes the label: "s" and gLabel in hexadecimal, or "c" and the name at gName.
    label()
    {
        LDA gLabelKind
        if (Z)
        {
            LDA #'s'
            AsmOut.Char();
            LDA gLabelH
            AsmOut.Hex();
            LDA gLabelL
            AsmOut.Hex();
            return;
        }
        LDA #'c'
        AsmOut.Char();
        LDA gNameL
        LDY gNameH
        AsmOut.Text();
    }

    // Writes "LDA #(label % 256)" (A = 0) or "LDA #(label / 256)" (A = 1) and the line's end.
    ldaLabel()
    {
        PHA
        LDX #Op.Lda
        mnem();
        LDA #'#'
        AsmOut.Char();
        LDA #'('
        AsmOut.Char();
        label();
        PLA
        if (Z)
        {
            LDA #(tLow % 256)
            LDY #(tLow / 256)
        }
        else
        {
            LDA #(tHigh % 256)
            LDY #(tHigh / 256)
        }
        line();
    }

    // TOP0-1 = the label's address.
    loadLabel()
    {
        LDA #0
        ldaLabel();
        staTop0();
        LDA #1
        ldaLabel();
        LDA #1
        opTop();
    }

    // Writes the string at STR, A bytes (0: to its end), as a quoted string with escapes.
    quoted()
    {
        STA gTemp2
        LDA #'"'
        AsmOut.Char();
        LDY #0
        loop
        {
            LDA gTemp2
            if (NZ)
            {
                CPY gTemp2
                if (Z) { break; }
            }
            LDA [ZP.STR], Y
            if (Z) { break; }
            CMP #'"'
            if (Z) { escaped(); INY continue; }
            CMP #'\\'
            if (Z) { escaped(); INY continue; }
            CMP #0x0A
            if (Z) { LDA #'n' escaped(); INY continue; }
            CMP #0x20
            if (NC) { hexEscape(); INY continue; }
            CMP #0x7F
            if (C) { hexEscape(); INY continue; }
            AsmOut.Char();
            INY
        }
        LDA #'"'
        AsmOut.Char();
    }
    escaped()
    {
        PHA
        LDA #'\\'
        AsmOut.Char();
        PLA
        AsmOut.Char();
    }
    hexEscape()
    {
        PHA
        LDA #'\\'
        AsmOut.Char();
        LDA #'x'
        AsmOut.Char();
        PLA
        AsmOut.Hex();
    }

    // ---------------------------------------------------------------- nodes

    // IDX = IDX's second child
    second()
    {
        child();
        next();
    }
    // Writes A and ends the line
    charLine()
    {
        AsmOut.Char();
        AsmOut.NewLine();
    }
    // opSideY, then stepK
    opSideStep()
    {
        opSideY();
        stepK();
    }
    // IDX = what byte Y of IDX points to; Z set if 0
    followNull()
    {
        AST.FollowIDX();
        isNull();
    }
    // STR = the name of IDX's first child (IDX = it)
    childName()
    {
        child();
        idName();
    }
    failNI()
    {
        LDA #Error.NotImplemented
        fail();
    }
    // Writes "if (Z)" and opens its block
    ifZ()
    {
        LDA #Cond.IsZ
        openIf();
    }
    argPushInt()
    {
        LDA #CType.Int
        argPush();
    }
    nodeType()  // A = IDX's node type
    {
        LDA [ZP.IDX]
    }
    child()     // IDX = IDX's first child
    {
        LDY #AST.iChild
        AST.FollowIDX();
    }
    // AST.PushIdx, then child. It moves the return address as AST.PushIdx does: a call to it must
    // not end a method (CcTests.IdxHelpersAreNotTailCalls).
    pushChild()
    {
        PHA
        PHA
        PHX
        TSX                         // 0x0101: X, 0x0102-3: room, 0x0104-5: the return address
        LDA 0x0104, X
        STA 0x0102, X
        LDA 0x0105, X
        STA 0x0103, X
        LDA ZP.IDXL
        STA 0x0105, X
        LDA ZP.IDXH
        STA 0x0104, X
        PLX
        child();
    }
    next()      // IDX = IDX's next sibling
    {
        LDY #AST.iNext
        AST.FollowIDX();
    }
    nodeByte()  // A = byte Y of IDX's node
    {
        LDA [ZP.IDX], Y
    }
    // STR = the name of the Identifier node in IDX
    idName()
    {
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.STRL
        INY
        LDA [ZP.IDX], Y
        STA ZP.STRH
    }
    // IDY = the data of the node in IDX
    idDataIdy()
    {
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDYH
    }
    // IDY = the function being written
    fnToIdy()
    {
        LDA functionNodeL
        STA ZP.IDYL
        LDA functionNodeH
        STA ZP.IDYH
    }
    isNull()    // Z set if IDX is 0
    {
        LDA ZP.IDXL
        ORA ZP.IDXH
    }

    // ---------------------------------------------------------------- types

    // A = the CType of the type token A
    tokenType()
    {
        PHX
        SEC
        SBC #Token.Char
        TAX
        LDA #CType.Void
        CPX #7
        if (NC) { LDA tokenTypes, X }
        PLX
    }
    // Token.Char .. Token.Float's CType
    const byte[] tokenTypes = { CType.Char, CType.Int, CType.Long, CType.Void, CType.Ptr, CType.Ptr, CType.Float };

    // A = the CType of the VarDecl in IDX
    varType()
    {
        LDY #AST.iVarType
        LDA [ZP.IDX], Y
        tokenType();
    }

    // A = the width of CType A. Preserves: X, Y
    width()
    {
        PHX
        TAX
        LDA widths, X
        PLX
    }

    // gW (and A) = the width of CType A. Preserves: X, Y
    widthW()
    {
        width();
        STA gW
    }

    // A = the wider of A and X (Char < Int < Ptr < Long)
    maxType()
    {
        STX gTemp
        CMP gTemp
        if (NC) { LDA gTemp }
    }

    // A = the type of the expression in IDX. Preserves: IDX
    typeOf()
    {
        AST.PushIdx();
        typeOfNode();
        TAX
        AST.PopIdx();
        TXA
    }

    typeOfNode()
    {
        nodeType();
        switch (A)
        {
            case AST.NodeType.IntLit:
            {
                // up to 0xFFFF: an int
                idDataIdy();
                LDY #2
                LDA [ZP.IDY], Y
                INY
                ORA [ZP.IDY], Y
                if (Z) { LDA #CType.Int return; }
                LDA #CType.Long
            }
            case AST.NodeType.CharLit:
            {
                LDA #CType.Char
            }
            case AST.NodeType.FloatLit:
            {
                LDA #CType.Float
            }
            case AST.NodeType.StringLit:
            {
                LDA #CType.Ptr
            }
            case AST.NodeType.Identifier:
            {
                findName();
                CMP #1
                if (Z)
                {
                    varType();
                    return;
                }
                CMP #2
                if (Z)
                {
                    LDY #AST.iConstType
                    LDA [ZP.IDX], Y
                    tokenType();
                    return;
                }
                AST.PushIdx();
                AST.FindFunction();         // a function's name: its address
                AST.PopIdx();
                LDA #CType.Int
                if (C) { LDA #CType.Ptr }
            }
            case AST.NodeType.BinOp:
            {
                LDY #AST.iBinOp
                LDA [ZP.IDX], Y
                CMP #AST.BinOpType.LT
                if (C) { LDA #CType.Int return; }   // a comparison, && or ||
                PHA                         // the operator
                child();
                typeOf();
                PLY
                PHA                         // the left side's type
                TYA
                SEC
                SBC #AST.BinOpType.Shl
                CMP #2
                if (C)
                {
                    // not << or >> (their type is the left side's): the wider side's
                    next();
                    typeOf();
                    PLX
                    maxType();
                    PHA
                }
                PLA
                CMP #CType.Char
                if (Z) { LDA #CType.Int }
            }
            case AST.NodeType.UnaryOp:
            {
                LDY #AST.iUnaryOp
                LDA [ZP.IDX], Y
                CMP #AST.UnaryOpType.Dereference
                if (Z) { LDA #CType.Char return; }
                CMP #AST.UnaryOpType.Not
                if (Z) { LDA #CType.Int return; }
                child();
                typeOf();
                LDX #CType.Int
                maxType();
            }
            case AST.NodeType.PostfixOp:
            {
                child();
                typeOfNode();
            }
            case AST.NodeType.Assign:
            {
                child();
                typeOfNode();
            }
            case AST.NodeType.CallExpr:
            {
                childName();
                builtinId();
                switch (A)
                {
                    case Builtin.Getch:
                    {
                        LDA #CType.Char
                    }
                    case Builtin.Kbhit:
                    {
                        LDA #CType.Char
                    }
                    case Builtin.Millis:
                    {
                        LDA #CType.Long
                    }
                    case Builtin.Seconds:
                    {
                        LDA #CType.Long
                    }
                    case Builtin.Malloc:
                    {
                        LDA #CType.Ptr
                    }
                    case Builtin.Fopen:
                    {
                        LDA #CType.Ptr
                    }
                    case Builtin.Fclose:
                    {
                        LDA #CType.Int
                    }
                    case Builtin.Fgetc:
                    {
                        LDA #CType.Int
                    }
                    case Builtin.Fputc:
                    {
                        LDA #CType.Int
                    }
                    case Builtin.Fread:
                    {
                        LDA #CType.Int
                    }
                    case Builtin.Fwrite:
                    {
                        LDA #CType.Int
                    }
                    case Builtin.DirEntry:
                    {
                        LDA #CType.Ptr
                    }
                    case Builtin.OledBegin:
                    {
                        LDA #CType.Char
                    }
                    case Builtin.None:
                    {
                        AST.FindFunction();
                        if (NC) { LDA #CType.Int return; }
                        LDY #AST.iReturnType
                        LDA [ZP.IDX], Y
                        tokenType();
                    }
                    default:
                    {
                        LDA #CType.Void
                    }
                }
            }
            default:
            {
                LDA #CType.Int
            }
        }
    }

    // Looks up the Identifier node in IDX: A = 1 and IDX = its VarDecl, A = 2 and IDX = its
    // ConstDecl, or A = 0 (not found; IDX unchanged). STR = the name.
    findName()
    {
        idName();
        AST.PushIdx();
        AST.FindVariable();
        if (C)
        {
            PLA
            PLA
            LDA #1
            return;
        }
        AST.FindConstant();
        if (C)
        {
            PLA
            PLA
            LDA #2
            return;
        }
        AST.PopIdx();
        LDA #0
    }

    // A = the Builtin named STR (Builtin.None if it is not one). Munts: IDY
    builtinId()
    {
        LDX #0                          // the place of a name's length in builtinNames
        STZ ZP.IDYL                     // its Builtin
        loop
        {
            LDA builtinNames, X
            if (Z) { break; }           // none of them
            STA ZP.IDYH
            PHX
            LDY #0
            loop
            {
                LDA builtinNames+1, X
                CMP [ZP.STR], Y
                if (NZ) { break; }
                INX
                INY
                CPY ZP.IDYH
                if (Z)
                {
                    LDA [ZP.STR], Y     // and the name ends there too
                    if (Z) { PLX LDA ZP.IDYL return; }
                    break;
                }
            }
            PLA                         // past this one: its place + its length + 1
            SEC
            ADC ZP.IDYH
            TAX
            INC ZP.IDYL
        }
        LDA ZP.IDYL
    }

    // ---------------------------------------------------------------- operands

    // Is the expression in IDX a simple operand for type A (a literal, or a variable at least
    // that wide)? C set if it is, with srcKind and its srcOffset or srcValue set.
    // Preserves: IDX
    simpleSource()
    {
        STA gT
        AST.PushIdx();
        simpleNode();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    simpleNode()
    {
        nodeType();
        switch (A)
        {
            case AST.NodeType.IntLit:
            {
                literalValue();
                asWanted();
                srcImm();
            }
            case AST.NodeType.CharLit:
            {
                literalValue();
                STZ srcValue1
                STZ srcValue2
                STZ srcValue3
                asWanted();
                srcImm();
            }
            case AST.NodeType.FloatLit:
            {
                literalValue();
                floatImm();
            }
            case AST.NodeType.UnaryOp:
            {
                // -literal
                LDY #AST.iUnaryOp
                LDA [ZP.IDX], Y
                CMP #AST.UnaryOpType.Minus
                if (NZ) { CLC return; }
                child();
                nodeType();
                CMP #AST.NodeType.FloatLit
                if (Z)
                {
                    literalValue();
                    LDA srcValue3
                    EOR #0x80           // -x: the sign bit
                    STA srcValue3
                    floatImm();
                    return;
                }
                CMP #AST.NodeType.IntLit
                if (NZ) { CLC return; }
                literalValue();
                LDA gT
                CMP #CType.Float
                if (Z)
                {
                    asWanted();
                    LDA srcValue3
                    EOR #0x80
                    STA srcValue3
                    srcImm();
                    return;
                }
                SEC
                LDA #0
                SBC srcValue0
                STA srcValue0
                LDA #0
                SBC srcValue1
                STA srcValue1
                LDA #0
                SBC srcValue2
                STA srcValue2
                LDA #0
                SBC srcValue3
                STA srcValue3
                srcImm();
            }
            case AST.NodeType.BinOp:
            {
                foldBinOp();
            }
            case AST.NodeType.Identifier:
            {
                findName();
                CMP #2
                if (Z)
                {
                    // a constant: its literal (not a string)
                    second();
                    simpleNode();
                    return;
                }
                CMP #1
                if (NZ) { CLC return; }
                // a variable as wide as gT, or wider (and a float only as a float)
                varType();
                CMP #CType.Float
                if (Z)
                {
                    LDX gT
                    CPX #CType.Float
                    if (NZ) { CLC return; }
                }
                else
                {
                    LDX gT
                    CPX #CType.Float
                    if (Z) { CLC return; }
                }
                width();
                STA gTemp
                LDA gT
                width();
                CMP gTemp
                if (Z) { varSource(); SEC return; }
                if (NC) { varSource(); SEC return; }
                CLC
            }
            default:
            {
                CLC
            }
        }
    }

    // A float literal's srcValue as an integer, unless gT is Float (made one now); then srcImm
    floatImm()
    {
        LDA gT
        CMP #CType.Float
        if (NZ)
        {
            srcToNext();
            Float.ToLong();
            nextToSrc();
        }
        srcImm();
    }

    // srcKind = Imm, C set: simpleNode's literal
    srcImm()
    {
        LDA #Src.Imm
        STA srcKind
        SEC
    }

    // A BinOp of + - * / % & | on constants: C set, srcKind Imm and srcValue its value (32 bits).
    // / and % only on 0..32767 (an int's sign is not known here) and not by 0.
    foldBinOp()
    {
        LDA gT
        CMP #CType.Float
        if (Z) { CLC return; }
        typeOf();
        CMP #CType.Float
        if (Z) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.Shr
        if (Z) { CLC return; }      // (its sign would need the type)
        CMP #(AST.BinOpType.BitwiseXor+1)
        if (C) { CLC return; }
        PHA                         // the operator
        pushChild();
        immediate();
        if (NC)
        {
            PLA
            PLA
            PLA
            CLC
            return;
        }
        LDX #3
        loop
        {
            LDA srcValue0, X
            PHA
            DEX
            if (MI) { break; }
        }
        TSX
        LDA 0x0105, X
        STA ZP.IDXH
        LDA 0x0106, X
        STA ZP.IDXL
        second();
        immediate();
        LDX #0xFC                   // (C: immediate's)
        loop
        {
            PLA
            STA (ZP.NEXT0 + 4), X
            INX
            if (Z) { break; }
        }
        AST.PopIdx();
        PLA                         // the operator
        if (NC) { return; }
        TAY
        LDX #3
        loop
        {
            LDA srcValue0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        TYA
        switch (A)
        {
            case AST.BinOpType.Add:
            {
                Long.Add();
            }
            case AST.BinOpType.Sub:
            {
                Long.Sub();
            }
            case AST.BinOpType.Mul:
            {
                Long.Mul();
            }
            case AST.BinOpType.BitwiseAnd:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    AND ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case AST.BinOpType.BitwiseOr:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    ORA ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case AST.BinOpType.BitwiseXor:
            {
                LDX #3
                loop
                {
                    LDA ZP.NEXT0, X
                    EOR ZP.TOP0, X
                    STA ZP.NEXT0, X
                    DEX
                    if (MI) { break; }
                }
            }
            case AST.BinOpType.Shl:
            {
                // by 0..255 (not a negative count)
                LDA ZP.TOP1
                ORA ZP.TOP2
                ORA ZP.TOP3
                if (NZ) { CLC return; }
                LDX ZP.TOP0
                loop
                {
                    CPX #0
                    if (Z) { break; }
                    ASL ZP.NEXT0
                    ROL ZP.NEXT1
                    ROL ZP.NEXT2
                    ROL ZP.NEXT3
                    DEX
                }
            }
            default:
            {
                // / or %: both 0..32767, not by 0
                PHY
                LDA ZP.NEXT3
                ORA ZP.NEXT2
                ORA ZP.TOP3
                ORA ZP.TOP2
                if (NZ) { PLY CLC return; }
                LDA ZP.NEXT1
                ORA ZP.TOP1
                if (MI) { PLY CLC return; }
                LDA ZP.TOP0
                ORA ZP.TOP1
                if (Z) { PLY CLC return; }
                PLA
                CMP #AST.BinOpType.Div
                if (Z) { Long.Div(); } else { Long.Mod(); }
            }
        }
        nextToSrc();
        srcImm();
    }

    // The expression in IDX is a constant: C set and srcValue its value. Preserves: IDX
    immediate()
    {
        AST.PushIdx();
        simpleNode();
        AST.PopIdx();
        if (NC) { return; }
        LDA srcKind
        CMP #Src.Imm
        if (Z) { SEC return; }
        CLC
    }

    // srcValue0-3 = the IntLit or CharLit node's value (a CharLit's: srcValue0)
    literalValue()
    {
        idDataIdy();
        LDY #0
        LDA [ZP.IDY], Y
        STA srcValue0
        nodeType();
        CMP #AST.NodeType.CharLit
        if (Z) { return; }
        LDY #1
        LDA [ZP.IDY], Y
        STA srcValue1
        INY
        LDA [ZP.IDY], Y
        STA srcValue2
        INY
        LDA [ZP.IDY], Y
        STA srcValue3
    }

    // An integer literal's srcValue as a float when gT is Float (made now, by Float.FromLong)
    asWanted()
    {
        LDA gT
        CMP #CType.Float
        if (NZ) { return; }
        srcToNext();
        Float.FromLong();
        nextToSrc();
    }

    srcToNext()
    {
        LDX #3
        loop
        {
            LDA srcValue0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
    }

    nextToSrc()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA srcValue0, X
            DEX
            if (MI) { break; }
        }
    }

    // srcKind and srcOffset = the VarDecl in IDX's place
    varSource()
    {
        LDY #AST.iVarScope
        LDA [ZP.IDX], Y
        CMP #AST.VarScope.Global
        if (Z) { LDA #Src.Global } else { LDA #Src.Local }
        STA srcKind
        LDY #AST.iOffset
        LDA [ZP.IDX], Y
        STA srcOffset
    }

    // TOP = the simple operand, as type A
    loadTop()
    {
        widthW();
        LDX srcKind
        CPX #Src.Local
        if (Z)
        {
            LDA gW
            CMP #2
            if (Z)
            {
                LDA srcOffset
                ldy();
                LDA #(tLoad16 % 256)
                LDY #(tLoad16 / 256)
                callLine();
                return;
            }
            CMP #4
            if (Z)
            {
                LDA srcOffset
                ldy();
                LDA #(tLoad32 % 256)
                LDY #(tLoad32 / 256)
                callLine();
                return;
            }
        }
        STZ gK
        loop
        {
            LDX srcKind
            CPX #Src.Imm
            if (Z)
            {
                LDX gK
                LDA srcValue0, X
                if (Z)
                {
                    LDA gK
                    stzTop();
                    stepK();
                    if (Z) { break; }
                    continue;
                }
            }
            ldaSrcK();
            LDA gK
            staTop();
            LDA srcKind
            if (MI)
            {
                // x * x (genBinOp): NEXT too
                LDY #Op.Sta
                LDA gK
                LDX #Src.Next
                opSideY();
            }
            stepK();
            if (Z) { break; }
        }
    }

    // A signed / or % (opInTop) of TOP by a constant or zero page variable (srcKind): the divisor
    // in A and Y for CMath's Div16T or Mod16T (opT). C set if so.
    divArgs()
    {
        TSX
        LDA 0x0103, X               // the operator
        AND #(opInTop + opUnsigned)
        CMP #opInTop
        if (NZ) { CLC return; }     // (not an unsigned one)
        LDA srcKind
        CMP #Src.Local
        if (Z) { CLC return; }
        LDA 0x0103, X
        ORA #opT
        STA 0x0103, X
        LDY #Op.Lda
        LDA #0
        LDX srcKind
        opSideY();
        LDY #Op.Ldy
        LDA #1
        LDX srcKind
        opSideY();
        SEC
    }

    // Stores TOP (type A) in the variable srcKind / srcOffset
    storeTop()
    {
        widthW();
        LDX srcKind
        CPX #Src.Local
        if (Z)
        {
            LDA srcOffset
            ldy();
            LDA gW
            CMP #2
            if (Z)
            {
                LDA #(tStore16 % 256)
                LDY #(tStore16 / 256)
                callLine();
                return;
            }
            CMP #4
            if (Z)
            {
                LDA #(tStore32 % 256)
                LDY #(tStore32 / 256)
                callLine();
                return;
            }
            ldaTop0();
            LDY #Op.Sta
            LDA #0
            LDX #Src.Local
            opSideY();
            return;
        }
        STZ gK
        loop
        {
            LDA gK
            ldaTop();
            LDY #Op.Sta
            LDA gK
            LDX #Src.Global
            opSideStep();
            if (Z) { break; }
        }
    }

    // Pushes TOP's A bytes (highest first)
    pushTop()
    {
        STA gK
        loop
        {
            DEC gK
            LDA gK
            ldaTop();
            LDX #Op.Pha
            opLine();
            LDA gK
            if (Z) { break; }
        }
    }

    // Pulls A bytes into NEXT (pushed by pushTop)
    pullNext()
    {
        STA gW
        STZ gK
        loop
        {
            plaLine();
            LDY #Op.Sta
            LDA gK
            LDX #Src.Next
            opSideStep();
            if (Z) { break; }
        }
    }

    // NEXT = TOP, A bytes
    topToNext()
    {
        STA gW
        STZ gK
        loop
        {
            LDA gK
            ldaTop();
            LDY #Op.Sta
            LDA gK
            LDX #Src.Next
            opSideStep();
            if (Z) { break; }
        }
    }

    // Converts TOP from type X to type A.
    convert()
    {
        STA gTemp
        CPX gTemp
        if (Z) { return; }
        CMP #CType.Void
        if (Z) { return; }
        CMP #CType.Float
        if (Z)
        {
            // to a float: to a long first, then CFloat.FromLong
            LDA #CType.Long
            convert();
            LDA #(tFromLong % 256)
            LDY #(tFromLong / 256)
            callLine();
            return;
        }
        CPX #CType.Float
        if (Z)
        {
            // from a float: CFloat.ToLong (toward zero), then its low bytes
            LDA #(tToLong % 256)
            LDY #(tToLong / 256)
            callLine();
            return;
        }
        CMP #CType.Char
        if (Z) { return; }
        CMP #CType.Void
        if (Z) { return; }
        CPX #CType.Long
        if (Z) { return; }                     // narrower: the low bytes
        CPX #CType.Char
        if (Z)
        {
            LDA #1
            stzTop();
            LDA gTemp
            CMP #CType.Long
            if (Z) { stzHigh(); }
            return;
        }
        // Int or Ptr to ...
        CMP #CType.Long
        if (NZ) { return; }                    // Int <-> Ptr
        CPX #CType.Int
        if (Z)
        {
            LDA #1                  // TOP2-3 = TOP1's sign
            ldaTop();
            LDA #(tSignFill % 256)
            LDY #(tSignFill / 256)
            AsmOut.Text();
            LDA #2
            staTop();
            LDA #3
            staTop();
            return;
        }
        stzHigh();
    }

    // STZ ZP.TOP2, STZ ZP.TOP3
    stzHigh()
    {
        LDA #2
        stzTop();
        LDA #3
        opTop();
    }

    // ---------------------------------------------------------------- expressions

    // TOP = the expression in IDX as type A. Out: A = the type
    genAs()
    {
        PHA
        simpleSource();
        if (C)
        {
            PLA
            PHA
            loadTop();
            PLA
            return;
        }
        genExpr();
        TAX
        PLA
        PHA
        convert();
        PLA
    }

    // TOP = the expression in IDX. Out: A = its type
    genExpr()
    {
        nodeType();
        switch (A)
        {
            case AST.NodeType.IntLit:
            {
                genLiteral();
            }
            case AST.NodeType.CharLit:
            {
                genLiteral();
            }
            case AST.NodeType.StringLit:
            {
                stringLabel();
                loadLabel();
                LDA #CType.Ptr
            }
            case AST.NodeType.Identifier:
            {
                genIdentifier();
            }
            case AST.NodeType.BinOp:
            {
                genBinOp();
            }
            case AST.NodeType.UnaryOp:
            {
                genUnary();
            }
            case AST.NodeType.PostfixOp:
            {
                LDA #1
                genPostfix();
            }
            case AST.NodeType.Assign:
            {
                LDA #1
                genAssign();
            }
            case AST.NodeType.CallExpr:
            {
                genCall();
            }
            default:
            {
                failNI();
                LDA #CType.Int
            }
        }
    }

    // TOP = the literal in IDX. Out: A = its type
    genLiteral()
    {
        typeOf();
        PHA
        simpleSource();
        PLA
        PHA
        loadTop();
        PLA
    }

    genIdentifier()
    {
        typeOf();
        STA gTemp
        AST.PushIdx();
        findName();
        CMP #2
        if (Z)
        {
            LDY #AST.iConstType
            LDA [ZP.IDX], Y
            tokenType();
            CMP #CType.Ptr
            if (Z)
            {
                // a const char*: its label
                PLA
                PLA
                LDA ZP.STRL
                STA gNameL
                LDA ZP.STRH
                STA gNameH
                LDA #1
                STA gLabelKind
                loadLabel();
                LDA #CType.Ptr
                return;
            }
        }
        CMP #0
        if (Z)
        {
            AST.FindFunction();
            AST.PopIdx();
            if (C)
            {
                // a function: its address (its method's label; STR is its name)
                LDA ZP.STRL
                STA gNameL
                LDA ZP.STRH
                STA gNameH
                LDA #1
                STA gLabelKind
                loadLabel();
                LDA #CType.Ptr
                return;
            }
            LDA #Error.UndefinedIdentifier
            fail();
            LDA #CType.Int
            return;
        }
        AST.PopIdx();
        typeOf();
        PHA
        simpleSource();
        PLA
        PHA
        loadTop();
        PLA
    }

    // Adds the string at STR (A bytes, 0: all of it) to the function's list: gLabel = its label.
    addString()
    {
        PHA
        LDA #0
        STA gLabelKind
        LDA strNextL
        STA gLabelL
        LDA strNextH
        STA gLabelH
        INC strNextL
        if (Z) { INC strNextH }
        LDY strCount
        CPY #252
        if (C)
        {
            PLA
            LDA #Error.OutOfMemory
            fail();
            return;
        }
        LDA ZP.STRL
        STA [strList], Y
        INY
        LDA ZP.STRH
        STA [strList], Y
        INY
        PLA
        STA [strList], Y
        INY
        STY strCount
    }

    // The StringLit in IDX gets a label (gLabel).
    stringLabel()
    {
        idName();
        LDA #0
        addString();
    }

    // Writes the function's strings ("const string sXXXX = "...";"), and empties the list.
    writeStrings()
    {
        LDY #0
        loop
        {
            CPY strCount
            if (Z) { break; }
            PHY
            LDA #(tConstStr % 256)
            LDY #(tConstStr / 256)
            AsmOut.Text();
            STZ gLabelKind
            LDA strNextL      // the labels were given in order: count back
            STA gLabelL
            LDA strNextH
            STA gLabelH
            PLY
            PHY
            // gLabel = strNext - (strCount - Y) / 3
            TYA
            STA gTemp
            LDA strCount
            SEC
            SBC gTemp
            LDX #0
            loop
            {
                CMP #3
                if (NC) { break; }
                SBC #3
                INX
            }
            loop
            {
                LDA gLabelL
                if (Z) { DEC gLabelH }
                DEC gLabelL
                DEX
                if (Z) { break; }
            }
            label();
            LDA #(tEquals % 256)
            LDY #(tEquals / 256)
            AsmOut.Text();
            PLY
            LDA [strList], Y
            STA ZP.STRL
            INY
            LDA [strList], Y
            STA ZP.STRH
            INY
            LDA [strList], Y
            INY
            PHY
            quoted();
            LDA #';'
            charLine();
            PLY
        }
        STZ strCount
    }

    // A binary operation: TOP = left op right. Out: A = its type
    genBinOp()
    {
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.LT
        if (C)
        {
            // a comparison, && or ||: 0 or 1
            genBool();
            return;
        }
        PHA                         // the operator
        typeOf();
        PHA                         // the type
        CMP #CType.Float
        if (Z)
        {
            PLA
            PLA
            genFloatOp();
            LDA #CType.Float
            return;
        }
        TSX
        LDA 0x0102, X
        CMP #AST.BinOpType.Mul
        if (Z)
        {
            PLA
            PHA
            shiftMul();
            if (C)
            {
                PLA                 // the type
                PLX
                return;
            }
            TSX
            LDA 0x0102, X
        }
        CMP #AST.BinOpType.Mul
        if (NC)
        {
            CMP #AST.BinOpType.Shl
            if (C)
            {
                // << or >> by a constant: shifts here
                PLA
                PHA
                shiftBy();
                if (C)
                {
                    PLA             // the type
                    PLX
                    return;
                }
                TSX
                LDA 0x0102, X
            }
        }
        CMP #AST.BinOpType.Shl
        if (NC) { LDX #0 } else { CMP #AST.BinOpType.Mod+1 if (C) { LDX #0 } else { LDX #1 } }
        if (Z)
        {
            // + - & | ^ on two simple operands: no need to load the left one first
            PLA
            PHA
            bothSimple();
            if (C)
            {
                PLX                 // the type
                PLA                 // the operator
                PHX
                emitOp();
                PLA
                return;
            }
        }
        else
        {
            // * / %: x * x loads x once, into TOP and NEXT (opSame); an int / or % whose left
            // side is not simple leaves that side in TOP for CMath's ...T entry (opInTop)
            PLA
            PHA
            bothSimple();
            LDX #0
            if (C)
            {
                LDA lKind
                CMP #Src.GlobalL
                if (Z)
                {
                    LDA lOffset
                    CMP srcOffset
                    if (Z)
                    {
                        LDA srcKind
                        CMP #Src.Global
                        if (Z) { LDX #opSame }
                    }
                }
            }
            else
            {
                TSX
                LDY 0x0102, X       // the operator
                LDA 0x0101, X       // the type
                LDX #0
                CPY #AST.BinOpType.Div
                if (C)
                {
                    width();
                    CMP #2
                    if (Z) { LDX #opInTop }
                }
            }
            TXA
            TSX
            ORA 0x0102, X
            STA 0x0102, X
        }
        LDY #AST.iUnsigned
        LDA [ZP.IDX], Y
        if (NZ)
        {
            // an int * / % cc marked: both sides known not negative (the operator + opUnsigned)
            PLX                     // the type
            PLA
            ORA #opUnsigned
            PHA
            PHX
        }
        pushChild();
        TSX
        LDA 0x0104, X               // the operator
        AND #opSame
        if (NZ)
        {
            // x * x: TOP and NEXT = x (loadTop)
            LDA #(Src.Global + 0x80)
            STA srcKind
            LDA 0x0103, X
            loadTop();
        }
        else
        {
            LDA 0x0103, X           // the type
            genAs();
        }
        AST.PopIdx();
        second();    // the right side
        PLA
        STA gT
        PLA
        STA gOp                     // the operator for now
        LDA gT
        PHA
        LDA gOp
        PHA

        AND #opMask
        CMP #AST.BinOpType.Shl
        if (C)
        {
            CMP #AST.BinOpType.Mod+1
            if (NC)
            {
                // << >> by a variable, *, /, %: NEXT op TOP by the runtime
                LDA gT
                simpleSource();
                if (C)
                {
                    TSX
                    LDA 0x0101, X       // the operator
                    AND #opSame
                    if (Z)              // (x * x: loaded)
                    {
                        divArgs();
                        if (NC)
                        {
                            TSX
                            LDA 0x0102, X
                            width();
                            topToNext();
                            TSX
                            LDA 0x0102, X
                            loadTop();
                        }
                    }
                }
                else
                {
                    TSX
                    LDA 0x0102, X
                    width();
                    pushTop();
                    TSX
                    LDA 0x0102, X
                    genAs();
                    width();
                    pullNext();
                }
                // CMath.Mul16 (Div16 ...), CMath32.Mul (Div ...), CShift.Shl16 (Shr16 ...), CShift.Shl (Shr)
                PLA                     // the operator
                PLX                     // the type
                PHX
                PHA
                STX gTemp2
                AND #opMask
                SEC
                SBC #AST.BinOpType.Shl
                STA gTemp
                ASL A
                ADC gTemp
                STA gTemp               // its name in tMathOps
                LDA #((tUnitPaths + 9) % 256)     // CMath: CMath.Mul16 ... CMath32.Mul ...
                LDY #((tUnitPaths + 9) / 256)
                LDX gTemp
                CPX #6
                if (NC)
                {
                    LDA #((tUnitPaths + 53) % 256)  // CShift: << >>: CShift.Shl16 (int), CShift.Shl (long) ...
                    LDY #((tUnitPaths + 53) / 256)
                }
                AsmOut.Text();
                LDA gTemp2
                CMP #CType.Long
                if (Z)
                {
                    LDX gTemp
                    CPX #6
                    if (C)
                    {
                        LDA #'3'
                        AsmOut.Char();
                        LDA #'2'
                        AsmOut.Char();
                    }
                }
                LDA #'.'
                AsmOut.Char();
                LDX gTemp
                LDY #3
                loop
                {
                    LDA tMathOps, X
                    AsmOut.Char();
                    INX
                    DEY
                    if (Z) { break; }
                }
                LDA gTemp2
                CMP #CType.Long
                if (NZ)
                {
                    LDA #'1'
                    AsmOut.Char();
                    LDA #'6'
                    AsmOut.Char();
                }
                PLA
                PHA
                AND #opUnsigned
                if (NZ)
                {
                    LDA #'U'                // Mul16U, Div16U, Mod16U: unsigned
                    AsmOut.Char();
                }
                PLA
                if (MI)
                {
                    LDA #'T'                // Div16T, Mod16T: the dividend in TOP
                    AsmOut.Char();
                }
                LDA #(tCall % 256)
                LDY #(tCall / 256)
                line();
                PLA
                return;
            }
        }

        // +, -, &, |
        LDA gT
        simpleSource();
        if (C)
        {
            LDA #Src.Top
            STA gLeft
            LDA srcKind
            STA gRight
        }
        else
        {
            TSX
            LDA 0x0102, X
            width();
            pushTop();
            TSX
            LDA 0x0102, X
            genAs();
            LDA #Src.Stack          // the left side comes back byte by byte (PLA)
            STA gLeft
            LDA #Src.Top
            STA gRight
        }
        PLA                         // the operator
        PLX                         // the type
        PHX
        emitOp();
        PLA                         // the type
    }

    // TOP = gLeft op gRight: A = the operator (+ - & | ^), X = the type
    emitOp()
    {
        PHA
        TXA
        widthW();
        PLA
        switch (A)
        {
            case AST.BinOpType.Add:
            {
                LDX #Op.Clc
                opLine();
                LDA #Op.Adc
            }
            case AST.BinOpType.Sub:
            {
                secLine();
                LDA #Op.Sbc
            }
            case AST.BinOpType.BitwiseAnd:
            {
                LDA #Op.And
            }
            case AST.BinOpType.BitwiseXor:
            {
                LDA #Op.Eor
            }
            default:
            {
                LDA #Op.Ora
            }
        }
        STA gTemp2                  // the operation
        STZ gK
        loop
        {
            LDA gDst
            CMP #Src.GlobalD
            if (Z)
            {
                carryTail();
                if (C) { break; }
            }
            LDA gK
            LDX gLeft
            CPX #Src.Stack
            if (Z)
            {
                plaLine();
            }
            else
            {
                prep();
                LDY #Op.Lda
                LDA gK
                LDX gLeft
                opSideY();
            }
            LDA gK
            LDX gRight
            prep();
            LDA gTemp2
            STA gOp
            LDA gK
            LDX gRight
            opSide();
            LDY #Op.Sta
            LDA gK
            LDX gDst
            opSideStep();
            if (Z) { break; }
        }
    }

    // x = x + c or x - c (assignOp's: its value, A and the flags are not needed after it), at
    // x's last byte with c's 0: if (C) { INC x+k } for LDA, ADC #0x00, STA (if (NC) { DEC }).
    // C set if written.
    carryTail()
    {
        LDA gK
        if (Z) { CLC return; }
        INC A
        CMP gW
        if (NZ) { CLC return; }     // not the last byte
        LDA gLeft
        CMP #Src.GlobalL
        if (NZ) { CLC return; }
        LDA lOffset
        CMP dOffset
        if (NZ) { CLC return; }
        LDA gRight
        CMP #Src.Imm
        if (NZ) { CLC return; }
        LDX gK
        LDA srcValue0, X
        if (NZ) { CLC return; }
        LDX #Cond.IsC
        LDY #Op.Inc
        LDA gTemp2
        CMP #Op.Adc
        if (NZ)
        {
            CMP #Op.Sbc
            if (NZ) { CLC return; }
            LDX #Cond.IsNC
            LDY #Op.Dec
        }
        PHY
        TXA
        openIf();
        PLY
        LDA gK
        LDX gDst
        opSideY();
        closeBlock();
        SEC
    }

    // Are both sides of the binary operation in IDX simple operands of type A, so that it can
    // work on them where they are? C set: gLeft and gRight are their kinds. Not two in the frame
    // (they would share Y), not two constants. Preserves: IDX
    bothSimple()
    {
        STA bsType
        AST.PushIdx();
        loop
        {
            child();
            LDA bsType
            simpleSource();
            if (NC) { break; }
            LDA srcOffset
            STA lOffset
            LDX srcKind
            CPX #Src.Global
            if (Z) { LDX #Src.GlobalL }
            CPX #Src.Local
            if (Z) { LDX #Src.LocalL }
            STX lKind
            next();
            LDA bsType
            simpleSource();
            if (NC) { break; }
            LDA srcKind
            CMP #Src.Imm
            if (Z)
            {
                LDX lKind
                CPX #Src.Imm
                if (Z) { CLC break; }
            }
            CMP #Src.Local
            if (Z)
            {
                LDX lKind
                CPX #Src.LocalL
                if (Z) { CLC break; }
            }
            STA gRight
            LDA lKind
            STA gLeft
            SEC
            break;
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // A float + - * / (the BinOp in IDX): NEXT = the left side, TOP = the right, then CFloat's
    // call leaves the result in TOP.
    genFloatOp()
    {
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        LDX #0
        CMP #AST.BinOpType.Add
        if (Z) { LDX #1 }
        CMP #AST.BinOpType.Sub
        if (Z) { LDX #2 }
        CMP #AST.BinOpType.Mul
        if (Z) { LDX #3 }
        CMP #AST.BinOpType.Div
        if (Z) { LDX #4 }
        CPX #0
        if (Z)
        {
            failNI();    // % & | on floats
            return;
        }
        PHX
        floatOperands();
        PLX
        LDA floatOpsL-1, X
        LDY floatOpsH-1, X
        callLine();
    }
    const byte[] floatOpsL = { tFAdd % 256, tFSub % 256, tFMul % 256, tFDiv % 256 };
    const byte[] floatOpsH = { tFAdd / 256, tFSub / 256, tFMul / 256, tFDiv / 256 };

    // NEXT = the BinOp in IDX's left side as a float, TOP = its right side as a float
    floatOperands()
    {
        pushChild();
        LDA #CType.Float
        genAs();
        AST.PopIdx();
        second();
        LDA #CType.Float
        simpleSource();
        if (C)
        {
            LDA #4
            topToNext();
            LDA #CType.Float
            loadTop();
            return;
        }
        LDA #4
        pushTop();
        LDA #CType.Float
        genAs();
        LDA #4
        pullNext();
    }

    // TOP = 1 if the condition in IDX holds, else 0. Out: A = CType.Int
    genBool()
    {
        genLogic();
        staTop0();
        LDA #1
        stzTop();
        LDA #CType.Int
    }

    // -x or *p. Out: A = the type
    genUnary()
    {
        LDY #AST.iUnaryOp
        LDA [ZP.IDX], Y
        CMP #AST.UnaryOpType.Dereference
        if (Z)
        {
            child();
            genLoad();
            staTop0();
            LDA #CType.Char
            return;
        }
        CMP #AST.UnaryOpType.Not
        if (Z) { genBool(); return; }
        CMP #AST.UnaryOpType.Minus
        if (NZ)
        {
            failNI();
            LDA #CType.Int
            return;
        }
        typeOf();
        PHA
        simpleSource();
        if (C)
        {
            PLA
            PHA
            loadTop();
            PLA
            return;
        }
        child();
        PLA
        PHA
        genAs();
        CMP #CType.Float
        if (Z)
        {
            // -x: flip the sign bit
            LDA #3
            ldaTop();
            LDX #Op.Eor
            LDA #0x80
            opImm();
            LDA #3
            staTop();
            PLA
            return;
        }
        widthW();
        secLine();
        STZ gK
        loop
        {
            LDA #0
            ldaImm();
            LDX #Op.Sbc
            LDA gK
            opTopX();
            LDA gK
            staTop();
            stepK();
            if (Z) { break; }
        }
        PLA
    }

    // A = the byte at the address in IDX (LDA)
    genLoad()
    {
        indexForm();
        if (C)
        {
            ldyIndex();
            LDX #Op.Lda
            indY();
            return;
        }
        LDA #CType.Ptr
        genAs();
        LDX #Op.Lda
        mnem();
        LDA #(tIndTop % 256)
        LDY #(tIndTop / 256)
        line();
    }

    // x++ or x--, its value (the old one) in TOP if A is not 0. Out: A = the type
    genPostfix()
    {
        PHA
        LDY #AST.iPostfixOp
        LDA [ZP.IDX], Y
        PHA
        child();
        nodeType();
        CMP #AST.NodeType.Identifier
        if (Z)
        {
            findName();
            CMP #1
        }
        if (NZ)
        {
            PLA
            PLA
            LDA #Error.UnsupportedLValue
            fail();
            LDA #CType.Int
            return;
        }
        varSource();
        varType();
        STA gT
        CMP #CType.Float
        if (Z)
        {
            PLA
            PLA
            failNI();    // ++ / -- on a float
            LDA #CType.Float
            return;
        }
        PLA
        STA gTemp2              // the operator
        PLA
        if (NZ)
        {
            LDA gT
            loadTop();
        }
        LDA gT
        PHA
        widthW();
        LDA gTemp2
        CMP #AST.PostfixOpType.Increment
        if (Z)
        {
            increment();
        }
        else
        {
            decrement();
        }
        PLA
    }

    // The variable srcKind / srcOffset (gW bytes) + 1
    increment()
    {
        LDA srcKind
        CMP #Src.Global
        if (Z)
        {
            STZ gK
            loop
            {
                LDY #Op.Inc
                LDA gK
                LDX #Src.Global
                opSideStep();
                if (Z) { break; }
                ifZ();
            }
        }
        else
        {
            STZ gK
            loop
            {
                LDA gK
                LDX #Src.Local
                prep();
                LDY #Op.Lda
                LDA gK
                LDX #Src.Local
                opSideY();
                LDA #(tIncA % 256)
                LDY #(tIncA / 256)
                line();
                LDY #Op.Sta
                LDA gK
                LDX #Src.Local
                opSideStep();
                if (Z) { break; }
                ifZ();
            }
        }
        // close the ifs
        loop
        {
            DEC gK
            if (Z) { break; }
            closeBlock();
        }
    }

    // The variable srcKind / srcOffset (gW bytes) - 1
    decrement()
    {
        secLine();
        STZ gK
        loop
        {
            ldaSrcK();
            LDX #Op.Sbc
            LDA gK
            if (Z) { LDA #1 } else { LDA #0 }
            opImm();
            LDY #Op.Sta
            LDA gK
            LDX srcKind
            opSideStep();
            if (Z) { break; }
        }
    }

    // lhs = rhs, its value in TOP if A is not 0. Out: A = the type
    genAssign()
    {
        PHA                         // value wanted
        child();                    // the left side
        nodeType();
        CMP #AST.NodeType.Identifier
        if (Z)
        {
            AST.PushIdx();
            findName();
            CMP #1
            if (NZ)
            {
                AST.PopIdx();
                PLA
                LDA #Error.UnsupportedLValue
                fail();
                LDA #CType.Int
                return;
            }
            varType();
            STA gT
            varSource();
            AST.PopIdx();
            next();                 // the right side
            PLA                     // value wanted
            if (Z)
            {
                copySimple();
                if (C) { LDA gT return; }
                assignOp();
                if (C) { LDA gT return; }
            }
            LDA srcOffset
            PHA
            LDA srcKind
            PHA
            LDA gT
            PHA
            LDA gT
            genAs();
            PLA
            STA gT
            PLA
            STA srcKind
            PLA
            STA srcOffset
            LDA gT
            storeTop();
            LDA gT
            return;
        }
        CMP #AST.NodeType.UnaryOp
        if (Z)
        {
            LDY #AST.iUnaryOp
            LDA [ZP.IDX], Y
            CMP #AST.UnaryOpType.Dereference
        }
        if (NZ)
        {
            PLA
            LDA #Error.UnsupportedLValue
            fail();
            LDA #CType.Int
            return;
        }
        // *p = rhs
        AST.PushIdx();
        child();                    // the address
        indexForm();
        if (C)
        {
            // p[i] = rhs: the value in A, then LDY i, STA [p], Y
            TSX
            LDA 0x0101, X
            STA ZP.IDXH
            LDA 0x0102, X
            STA ZP.IDXL             // the left side (*)
            LDA pOffset
            PHA
            LDA iKind
            PHA
            LDA iOffset
            PHA
            LDA srcValue0
            PHA
            next();
            LDA #CType.Char
            simpleSource();
            if (C)
            {
                LDA #0
                LDX srcKind
                prep();
                LDY #Op.Lda
                LDA #0
                LDX srcKind
                opSideY();
            }
            else
            {
                LDA #CType.Char
                genAs();
                ldaTop0();
            }
            PLA
            STA srcValue0
            PLA
            STA iOffset
            PLA
            STA iKind
            PLA
            STA pOffset
            LDA iKind
            CMP #(Src.Next + 1)
            if (C)
            {
                LDX #Op.Pha
                opLine();
                ldyIndex();
                plaLine();
            }
            LDX #Op.Sta
            indY();
            AST.PopIdx();
            PLA                     // value wanted
            if (NZ)
            {
                staTop0();
            }
            LDA #CType.Char
            return;
        }
        LDA #CType.Ptr
        genAs();
        AST.PopIdx();
        next();                     // the right side
        LDA #CType.Char
        simpleSource();
        if (C)
        {
            LDA #0
            LDX srcKind
            prep();
            LDY #Op.Lda
            LDA #0
            LDX srcKind
            opSideY();
            staMnem();
            LDA #(tIndTop % 256)
            LDY #(tIndTop / 256)
            line();
            PLA
            if (NZ)
            {
                staTop0();
            }
            LDA #CType.Char
            return;
        }
        LDA #2
        pushTop();
        LDA #CType.Char
        genAs();
        LDA #2
        pullNext();
        ldaTop0();
        staMnem();
        LDA #(tIndNext % 256)
        LDY #(tIndNext / 256)
        line();
        PLA
        LDA #CType.Char
    }

    // Is the address in IDX p + i, with p a pointer variable in zero page and i a constant
    // 0..255 or a char variable? C set: pOffset, and iKind with srcValue0 or iOffset.
    // Preserves: IDX
    indexForm()
    {
        LDA piDepth
        if (NZ)
        {
            piIndexForm();
            if (C) { return; }
        }
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.Add
        if (NZ) { CLC return; }
        AST.PushIdx();
        loop
        {
            child();
            nodeType();
            CMP #AST.NodeType.Identifier
            if (NZ) { CLC break; }
            typeOf();
            CMP #CType.Ptr
            if (NZ) { CLC break; }
            LDA #CType.Ptr
            simpleSource();
            if (NC) { break; }
            LDA srcKind
            CMP #Src.Global
            if (NZ) { CLC break; }
            LDA srcOffset
            STA pOffset
            next();
            typeOf();
            CMP #CType.Char
            if (Z)
            {
                LDA #CType.Char
                simpleSource();
                if (NC) { break; }
                LDA srcKind
                STA iKind
                LDA srcOffset
                STA iOffset
                SEC
                break;
            }
            LDA #CType.Int
            simpleSource();
            if (NC) { break; }
            LDA srcKind
            CMP #Src.Imm
            if (NZ) { CLC break; }
            STA iKind
            LDA srcValue1
            ORA srcValue2
            ORA srcValue3
            if (NZ) { CLC break; }
            SEC
            break;
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Y = indexForm's index
    ldyIndex()
    {
        LDA iKind
        CMP #(Src.Next + 1)
        if (NC) { return; }         // a pointer loop's [p] or [p], Y
        CMP #Src.Imm
        if (Z)
        {
            LDX #Op.Ldy
            LDA srcValue0
            opImm();
            return;
        }
        CMP #Src.Global
        if (Z)
        {
            LDX #Op.Ldy
            mnem();
            LDA iOffset
            AsmOut.Byte();
            AsmOut.NewLine();
            return;
        }
        // in the frame
        LDA iOffset
        ldy();
        LDX #Op.Lda
        mnem();
        LDA #(tFrame % 256)
        LDY #(tFrame / 256)
        line();
        LDA #(tTay % 256)
        LDY #(tTay / 256)
        line();
    }
    const string tTay = "TAY";

    // Writes the mnemonic X with "[pOffset], Y"
    indY()
    {
        mnem();
        LDA #'['
        AsmOut.Char();
        LDA pOffset
        AsmOut.Byte();
        LDA iKind
        CMP #Src.Top
        if (Z)
        {
            LDA #']'
            charLine();
            return;
        }
        LDA #(tIndY % 256)
        LDY #(tIndY / 256)
        line();
    }
    const string tIndY = "], Y";

    // x * c, c a constant made of at most 3 signed powers of 2 (its non-adjacent form: 10 is
    // 8 + 2, 7 is 8 - 1, 100 is 128 - 32 + 4), the highest 2^7 for an int (2^4 for a long):
    // shifts, adds and subtracts, from the highest digit down (r = x; r = 2r, + or - x ...),
    // x kept in NEXT. A power of 2 is shifts only. IDX = the BinOp, A = the type. C set if done
    // (TOP = the product, wrapped as C's); else nothing written. Preserves: IDX
    shiftMul()
    {
        STA bsType
        AST.PushIdx();
        LDA bsType
        mulSide();
        if (C)
        {
            LDA nafP
            PHA
            LDA nafN
            PHA
            LDA nafTop
            PHA
            LDA bsType
            PHA
            genAs();
            PLA
            STA bsType
            widthW();
            PLA
            STA nafTop
            PLA
            STA nafN
            PLA
            STA nafP
            ORA nafN
            LDX nafTop
            CMP bitMasks, X
            if (NZ)
            {
                // more than one digit: x in NEXT too
                STZ gK
                loop
                {
                    LDA gK
                    ldaTop();
                    LDX #Op.Sta
                    STX gOp
                    LDA gK
                    LDX #Src.Next
                    opSide();
                    stepK();
                    if (Z) { break; }
                }
            }
            loop
            {
                DEC nafTop
                if (MI) { break; }
                // r = 2r
                LDX #Op.Asl
                LDA #0
                loop
                {
                    PHA
                    opTopX();
                    PLA
                    INC A
                    CMP gW
                    if (Z) { break; }
                    LDX #Op.Rol
                }
                // + or - x
                LDX nafTop
                LDA bitMasks, X
                AND nafP
                if (NZ) { LDA #AST.BinOpType.Add }
                else
                {
                    LDA bitMasks, X
                    AND nafN
                    if (Z) { continue; }
                    LDA #AST.BinOpType.Sub
                }
                LDX #Src.Top
                STX gLeft
                LDX #Src.Next
                STX gRight
                LDX bsType
                emitOp();
            }
            SEC
        }
        else
        {
            AST.PeekIdx();
            LDA bsType
            mulPower();
        }
        AST.PopIdx();
    }

    // IDX = x << c or x >> c: C set if c is a constant 0..255 (srcValue0), which shiftBy makes
    // inline; else the runtime does it (CShift.Shl16 ...). Munts: IDX
    shiftCount()
    {
        child();
        next();
        LDA #CType.Int
        STA gT
        immediate();
        if (NC) { return; }
        LDA srcValue1
        ORA srcValue2
        ORA srcValue3
        if (NZ) { CLC return; }
        SEC
    }

    // IDX = x << c or x >> c, A = the type (int or long, or a pointer): if c is a constant, TOP =
    // x shifted, inline (shiftTo). C set if written; else nothing written. Preserves: IDX
    shiftBy()
    {
        PHA                         // the type
        AST.PushIdx();
        shiftCount();
        if (C)
        {
            AST.PeekIdx();
            LDY #AST.iBinOp
            LDA [ZP.IDX], Y
            PHA                     // the operator
            LDA srcValue0
            AND #0x1F
            PHA                     // the count
            child();
            TSX
            LDA 0x0105, X           // the type
            shiftTo();
            PLA
            PLA
            SEC
        }
        AST.PopIdx();
        PLA
    }

    // IDX = x, A = its type (int or long, or a pointer), the operator and the count (0-31) on the
    // stack under the return: TOP = x shifted, inline, with its top byte in A. An int's or a
    // pointer's by 8 to 15 moves a byte first (tShl8: LDA ZP.TOP0, STZ ZP.TOP0; tShr8: LDA
    // ZP.TOP1, STA ZP.TOP0, then LDA #0 for a pointer, else its sign, tSignFill), and the rest a
    // bit at a time: << is ASL, ROL; >> is CMP #0x80, ROR A (its sign) for an int or a long, LSR
    // A for a pointer; then ROR the rest. (A count over 31, not defined in C, is taken as its low
    // 5 bits.)
    shiftTo()
    {
        PHA
        genAs();
        PLA
        STA bsType
        widthW();
        DEC A
        STA gTemp2                  // the top byte's index
        TSX
        LDA 0x0104, X               // the operator
        CMP #AST.BinOpType.Shl
        if (Z) { STZ bsType }       // 0: <<
        LDA 0x0103, X               // the count
        STA gTemp
        AND #0xF8
        CMP #8
        if (Z)
        {
            LDX gTemp2
            DEX
            if (Z)                  // 2 bytes, by 8 to 15: a byte moved
            {
                LDA bsType
                if (Z)
                {
                    LDA #(tShl8 % 256)
                    LDY #(tShl8 / 256)
                    AsmOut.Text();
                }
                else
                {
                    PHA
                    LDA #(tShr8 % 256)
                    LDY #(tShr8 / 256)
                    AsmOut.Text();
                    PLA
                    CMP #CType.Ptr
                    if (Z)
                    {
                        LDA #0
                        ldaDec();
                    }
                    else
                    {
                        LDA #(tSignFill % 256)
                        LDY #(tSignFill / 256)
                        AsmOut.Text();
                    }
                }
                LDA gTemp
                AND #7
                STA gTemp           // the bits left
                BRA shiftBits
            }
        }
        LDA gTemp2
        ldaTop();
shiftBits:
        loop
        {
            DEC gTemp
            if (MI) { break; }
            LDA bsType
            if (Z)
            {
                // ASL ZP.TOP0, ROL ZP.TOP1 .., ROL A
                STZ gK
                LDX #Op.Asl
                loop
                {
                    LDA gK
                    CMP gTemp2
                    if (Z) { break; }
                    opTopX();
                    INC gK
                    LDX #Op.Rol
                }
                opA();
                continue;
            }
            CMP #CType.Ptr
            if (Z)
            {
                LDX #Op.Lsr
            }
            else
            {
                LDX #Op.Cmp
                LDA #0x80
                opImm();
                LDX #Op.Ror
            }
            opA();
            LDA gTemp2
            STA gK
            loop
            {
                DEC gK
                if (MI) { break; }
                LDX #Op.Ror
                LDA gK
                opTopX();
            }
        }
        LDA gTemp2
        staTop();
    }


    // Writes the instruction X with the operand A ("ROL A").
    opA()
    {
        mnem();
        LDA #'A'
        charLine();
    }

    // IDX = x * c or c * x, A = the type: C set if c is a constant shiftMul takes (mulConst),
    // and IDX = x
    mulSide()
    {
        STA bsType
        LDA ZP.IDXL
        STA mulNodeL
        LDA ZP.IDXH
        STA mulNodeH
        child();
        LDA bsType
        mulConst();
        if (C) { next(); SEC return; }
        next();
        LDA bsType
        mulConst();
        if (NC) { return; }
        LDA mulNodeL
        STA ZP.IDXL
        LDA mulNodeH
        STA ZP.IDXH
        child();
        SEC
    }

    // IDX = x * c or c * x, A = the type (an int), c a constant 2^n, n 8 to 15 (shiftMul takes
    // those below): TOP = x << n (shiftTo: a byte moved). C set if written; else nothing written.
    // Preserves: IDX
    mulPower()
    {
        STA bsType
        CMP #CType.Int
        if (NZ) { CLC return; }
        AST.PushIdx();
        child();
        powerOf2();
        if (C)
        {
            next();                 // c x: x
        }
        else
        {
            next();
            powerOf2();
            if (NC)
            {
                AST.PopIdx();
                CLC
                return;
            }
            AST.PeekIdx();
            child();                // x c: x
        }
        LDA #AST.BinOpType.Shl
        PHA
        LDA gTemp                   // n
        PHA
        LDA bsType
        shiftTo();
        PLA
        PLA
        AST.PopIdx();
        SEC
    }

    // Is the expression in IDX a constant 2^n, n 8 to 15, for the type bsType? C set if so,
    // gTemp = n. Preserves: IDX
    powerOf2()
    {
        LDA bsType
        simpleSource();
        if (NC) { return; }
        LDA srcKind
        CMP #Src.Imm
        if (NZ) { CLC return; }
        LDA srcValue0
        ORA srcValue2
        ORA srcValue3
        if (NZ) { CLC return; }     // under 256 (shiftMul's), or over 0xFFFF
        LDA srcValue1
        if (Z) { CLC return; }      // 0
        LDX #8
        STX gTemp
        loop
        {
            LSR A
            if (C) { break; }
            INC gTemp
        }
        CMP #0                      // nothing more: one bit
        if (NZ) { CLC return; }
        SEC
    }

    // Is the expression in IDX a constant shiftMul can multiply by, for the type A? C set if so:
    // nafP and nafN its + and - digits (bit n: 2^n), X = nafTop the highest's place.
    // Preserves: IDX
    mulConst()
    {
        width();
        LSR A                       // 1: an int, 2: a long
        TAX
        LDA nafMax-1, X
        STA gTemp2                  // the highest place it may have
        simpleSource();
        if (NC) { return; }
        LDA srcKind
        CMP #Src.Imm
        if (NZ) { CLC return; }
        LDA srcValue1
        ORA srcValue2
        ORA srcValue3
        if (NZ) { CLC return; }     // over 255
        LDA srcValue0
        STA gTemp
        STZ nafP
        STZ nafN
        LDX #0                      // the place
        LDY #0                      // the digits
        loop
        {
            LDA gTemp
            if (Z) { break; }
            LSR A
            if (C)
            {
                INY
                STX nafTop
                LSR A
                if (C)
                {
                    LDA bitMasks, X     // ..11: -1, and the rest goes up
                    ORA nafN
                    STA nafN
                    INC gTemp
                    if (Z) { CLC return; }  // 256: a digit past 2^7
                }
                else
                {
                    LDA bitMasks, X     // ..01: +1
                    ORA nafP
                    STA nafP
                    DEC gTemp
                }
            }
            LSR gTemp
            INX
        }
        CPY #1
        if (NC) { CLC return; }     // 0
        CPY #4
        if (C) { CLC return; }      // more than 3 digits
        LDX nafTop
        CPX gTemp2
        if (Z) { SEC return; }
        if (C) { CLC return; }      // too high
        SEC
    }
    const byte[] nafMax = { 7, 4 };

    // variable = left op right for + - & |, into the variable without TOP: x += 1 and x = x + 1
    // are INC (x -= 1 DEC); a = b + c works where they are; a = e + c gets e in TOP. The
    // variable is srcKind / srcOffset (zero page only), the right side in IDX, gT the type.
    // C set if done; else nothing written. Preserves: IDX
    assignOp()
    {
        LDA srcKind
        PHA
        LDA srcOffset
        PHA
        assignOpTry();
        PLX
        PLY
        if (NC)
        {
            STX srcOffset           // as they were (simpleSource changed them)
            STY srcKind
        }
    }
    assignOpTry()
    {
        LDA gT
        CMP #CType.Float
        if (Z) { CLC return; }
        LDA srcKind
        CMP #Src.Global
        if (NZ) { CLC return; }
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #(AST.BinOpType.Sub+1)
        if (C)
        {
            // & | ^
            CMP #AST.BinOpType.BitwiseOr
            if (NC) { CLC return; }
            CMP #(AST.BinOpType.BitwiseXor+1)
            if (C) { CLC return; }
        }
        STA aOp
        LDA srcOffset
        STA dOffset
        LDA gT
        widthW();
        LDA gT
        bothSimple();
        if (C)
        {
            // x = x + 1 or x = x - 1?
            LDA gLeft
            CMP #Src.GlobalL
            if (Z)
            {
                LDA lOffset
                CMP dOffset
                if (Z)
                {
                    LDA gRight
                    CMP #Src.Imm
                    if (Z)
                    {
                        LDA srcValue0
                        CMP #1
                        if (Z)
                        {
                            LDA srcValue1
                            ORA srcValue2
                            ORA srcValue3
                            if (Z)
                            {
                                LDA aOp
                                CMP #AST.BinOpType.Add
                                if (Z)
                                {
                                    plusMinusOne();
                                    if (C) { return; }
                                }
                                LDA aOp
                                CMP #AST.BinOpType.Sub
                                if (Z)
                                {
                                    plusMinusOne();
                                    if (C) { return; }
                                }
                            }
                        }
                    }
                }
            }
            LDA #Src.GlobalD
            STA gDst
            LDA aOp
            LDX gT
            emitOp();
            LDA #Src.Top
            STA gDst
            SEC
            return;
        }
        // the right side simple, the left anything
        AST.PushIdx();
        second();
        LDA gT
        simpleSource();
        if (NC)
        {
            AST.PopIdx();
            CLC
            return;
        }
        AST.PeekIdx();
        LDA dOffset
        PHA
        LDA aOp
        PHA
        LDA gT
        PHA
        child();
        LDA gT
        genAs();                    // the left side
        PLA
        STA gT
        PLA
        STA aOp
        PLA
        STA dOffset
        AST.PeekIdx();
        second();
        LDA gT
        simpleSource();             // the right side again
        LDA #Src.Top
        STA gLeft
        LDA srcKind
        STA gRight
        LDA #Src.GlobalD
        STA gDst
        LDA aOp
        LDX gT
        emitOp();
        LDA #Src.Top
        STA gDst
        AST.PopIdx();
        SEC
    }

    // INC (aOp Add) or DEC (aOp Sub) the variable at dOffset, gW bytes. C set.
    plusMinusOne()
    {
        LDA dOffset
        STA srcOffset
        LDA #Src.Global
        STA srcKind
        LDA aOp
        CMP #AST.BinOpType.Add
        if (Z) { increment(); SEC return; }
        decrementZp();
        SEC
    }

    // The zero page variable srcOffset (gW bytes) - 1: LDA x0, if (Z) { DEC x1 .. }, DEC x0
    decrementZp()
    {
        STZ gK
        loop
        {
            LDA gK
            INC A
            CMP gW
            if (Z) { break; }       // the last byte: just DEC it
            LDY #Op.Lda
            LDA gK
            LDX #Src.Global
            opSideY();
            ifZ();
            INC gK
        }
        // DEC the bytes from the highest reached down to 0
        loop
        {
            LDY #Op.Dec
            LDA gK
            LDX #Src.Global
            opSideY();
            LDA gK
            if (Z) { break; }
            closeBlock();
            DEC gK
        }
    }

    // variable = simple operand, without TOP: the variable is srcKind / srcOffset, the right
    // side is in IDX, gT the type. C set if done; else C clear and srcKind / srcOffset as they were.
    // Preserves: IDX
    copySimple()
    {
        LDA srcOffset
        STA lOffset
        LDX srcKind
        CPX #Src.Global
        if (Z) { LDX #Src.GlobalL } else { LDX #Src.LocalL }
        STX lKind
        LDA gT
        simpleSource();
        if (C)
        {
            LDA srcKind
            CMP #Src.Local
            if (Z)
            {
                LDX lKind
                CPX #Src.LocalL
                if (Z) { CLC } else { SEC }
            }
            else
            {
                SEC
            }
        }
        if (NC)
        {
            // a string to a char* in zero page: its label's bytes stored there, not through TOP
            nodeType();
            CMP #AST.NodeType.StringLit
            if (Z)
            {
                LDA gT
                CMP #CType.Ptr
                if (Z)
                {
                    LDA lKind
                    CMP #Src.GlobalL
                    if (Z)
                    {
                        stringLabel();
                        LDA #0
                        labelTo();
                        LDA #1
                        labelTo();
                        SEC
                        return;
                    }
                }
            }
            LDA lOffset
            STA srcOffset
            LDX lKind
            CPX #Src.GlobalL
            if (Z) { LDX #Src.Global } else { LDX #Src.Local }
            STX srcKind
            CLC
            return;
        }
        LDA gT
        widthW();
        STZ gK
        loop
        {
            LDX srcKind
            CPX #Src.Imm
            if (Z)
            {
                LDX gK
                LDA srcValue0, X
                if (Z)
                {
                    LDX lKind
                    CPX #Src.GlobalL
                    if (Z)
                    {
                        LDY #Op.Stz
                        LDA gK
                        LDX #Src.GlobalL
                        opSideStep();
                        if (Z) { break; }
                        continue;
                    }
                }
            }
            ldaSrcK();
            LDA gK
            LDX lKind
            prep();
            LDY #Op.Sta
            LDA gK
            LDX lKind
            opSideStep();
            if (Z) { break; }
        }
        SEC
    }

    // Writes the label's byte A (ldaLabel) and its store to the variable GlobalL.
    labelTo()
    {
        PHA
        ldaLabel();
        LDY #Op.Sta
        PLA
        LDX #Src.GlobalL
        opSideY();
    }

    // ---------------------------------------------------------------- conditions

    // Writes code that leaves condition A (Cond) true when the expression in IDX is not 0
    // (&&, || and ! are genBranch's: here they are values).
    genCond()
    {
        nodeType();
        CMP #AST.NodeType.BinOp
        if (Z)
        {
            LDY #AST.iBinOp
            LDA [ZP.IDX], Y
            CMP #AST.BinOpType.LT
            if (C)
            {
                CMP #AST.BinOpType.NE+1
                if (NC) { genCompare(); return; }
            }
        }
        // a value: not zero?
        nodeType();
        CMP #AST.NodeType.UnaryOp
        if (Z)
        {
            LDY #AST.iUnaryOp
            LDA [ZP.IDX], Y
            CMP #AST.UnaryOpType.Dereference
            if (Z)
            {
                child();
                genLoad();             // LDA: Z if it is 0
                LDA #Cond.IsNZ
                return;
            }
        }
        typeOf();
        PHA
        simpleSource();
        if (C)
        {
            PLA
            widthW();
            LDA srcKind
            STA gLeft
            testBytes();
            LDA #Cond.IsNZ
            return;
        }
        genExpr();
        widthW();
        PLA
        LDA #Src.Top
        STA gLeft
        testBytes();
        LDA #Cond.IsNZ
    }

    // LDA side0, ORA side1 .. for gW bytes of Src gLeft: Z if they are all 0
    testBytes()
    {
        STZ gK
        LDA #Op.Lda
        STA gOp
        loop
        {
            LDA gK
            LDX gLeft
            prep();
            LDA gK
            LDX gLeft
            opSide();
            LDA #Op.Ora
            STA gOp
            stepK();
            if (Z) { break; }
        }
    }

    // The condition in IDX as a value: A = 1 if it holds, else 0
    // (genBranch to Lnn, LDA #1, BRA Lnn+1, Lnn: LDA #0, Lnn+1:)
    genLogic()
    {
        newLabels();
        PHA
        LDX #0
        genBranch();
        LDA #1
        ldaImm();
        PLA
        PHA
        elseLabels();
        LDA #0
        ldaImm();
        PLA
        INC A
        labelLine();
    }

    // BRA Lnn+1, Lnn: for A = nn
    elseLabels()
    {
        PHA
        INC A
        LDX #Op.Bra
        opLabel();
        PLA
        labelLine();
    }

    // Branches to the label A when the condition in IDX is X (1: true, 0: false), and falls
    // through when it is not. && and || go side by side, the right side only if the left did not
    // decide (a && b: a false goes; a || b: a true goes), and ! turns the sense, so no 0 or 1 is
    // made: a comparison branches on its flags.
    genBranch()
    {
        PHA                         // the label
        PHX                         // the sense
        nodeType();
        CMP #AST.NodeType.UnaryOp
        if (Z)
        {
            LDY #AST.iUnaryOp
            LDA [ZP.IDX], Y
            CMP #AST.UnaryOpType.Not
            if (Z)
            {
                child();
                PLA
                EOR #1
                TAX
                PLA
                genBranch();
                return;
            }
        }
        logicK();
        if (C)
        {
            // && (A = 0) or || (A = 1): its left side branches on A, to the label if that is the
            // sense, else past the right side (a new label)
            STA gTemp
            TSX
            LDA 0x0102, X           // the label
            LDY 0x0101, X           // the sense
            CPY gTemp
            if (NZ) { newLabels(); }
            PHA                     // the left side's label
            pushChild();
            TSX
            LDA 0x0103, X
            LDX gTemp
            genBranch();
            AST.PopIdx();
            second();
            TSX
            LDY 0x0102, X           // the sense
            LDA 0x0103, X           // the label
            PHY
            PLX
            genBranch();
            PLA                     // the left side's label
            PLX
            PLY
            STA gTemp
            CPY gTemp
            if (NZ) { labelLine(); }
            return;
        }
        genCond();
        PLX                         // the sense
        if (Z) { EOR #1 }
        TAX
        LDA condBranch, X
        TAX
        PLA                         // the label
        opLabel();
    }
    // the branch taken when each Cond holds
    const byte[] condBranch = { Op.Beq, Op.Bne, Op.Bcs, Op.Bcc, Op.Bmi, Op.Bpl };

    // For the node in IDX: && (A = 0) or || (A = 1) and C set, else C clear
    logicK()
    {
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.LogicalOr
        if (Z) { LDA #1 SEC return; }
        CMP #AST.BinOpType.LogicalAnd
        if (Z) { LDA #0 SEC return; }
        CLC
    }

    // A = the next two labels, Lnn and Lnn+1 (never LDA, which asm would take for the instruction)
    newLabels()
    {
        LDA piLabel
        CMP #0xDA
        if (Z) { INC A INC A }
        PHA
        INC A
        INC A
        STA piLabel
        PLA
    }

    // left op right for the comparison operator A. Out: A = the condition that is true when it holds
    genCompare()
    {
        PHA                         // the operator
        pushChild();
        typeOf();
        PHA
        next();
        typeOf();
        PLX
        maxType();
        STA gT
        AST.PopIdx();
        PLA                         // the operator
        LDX gT
        CPX #CType.Float
        if (Z)
        {
            // floats: NEXT op TOP by Float's compare, C set if it holds
            SEC
            SBC #AST.BinOpType.LT
            TAX
            PHX
            floatOperands();
            PLX
            LDA floatCmpL, X
            LDY floatCmpH, X
            callLine();
            LDA #Cond.IsC
            return;
        }
        PHA
        LDX gT
        PHX                         // the type
        CMP #AST.BinOpType.EQ
        if (Z) { zeroTest(); if (C) { return; } }
        TSX
        LDA 0x0102, X
        CMP #AST.BinOpType.NE
        if (Z) { zeroTest(); if (C) { return; } }

        // both simple: compared where they are
        TSX
        LDA 0x0101, X               // the type
        bothSimple();
        if (NC)
        {
        // left
        pushChild();
        TSX
        LDA 0x0103, X               // the type
        genAs();
        AST.PopIdx();
        second();    // the right side
        TSX
        LDA 0x0101, X               // the type
        simpleSource();
        if (C)
        {
            LDA #Src.Top
            STA gLeft
            LDA srcKind
            STA gRight
        }
        else
        {
            TSX
            LDA 0x0101, X
            width();
            pushTop();
            TSX
            LDA 0x0101, X
            genAs();
            width();
            pullNext();
            LDA #Src.Next
            STA gLeft
            LDA #Src.Top
            STA gRight
        }
        }
        PLA                         // the type
        STA gT
        widthW();
        PLA                         // the operator
        STA gTemp2
        CMP #AST.BinOpType.GT
        if (Z) { swapSides(); }
        LDA gTemp2
        CMP #AST.BinOpType.LE
        if (Z) { swapSides(); }

        LDA gTemp2
        CMP #AST.BinOpType.EQ
        if (Z) { equalBytes(); LDA #Cond.IsZ return; }
        CMP #AST.BinOpType.NE
        if (Z) { equalBytes(); LDA #Cond.IsNZ return; }

        // <, >=, > or <=: a - b
        STZ gK
        LDA #Op.Lda
        loop
        {
            ldaLeftK();
            LDA gK
            if (Z) { LDA #Op.Cmp } else { LDA #Op.Sbc }
            STA gOp
            LDA gK
            LDX gRight
            opSide();
            stepK();
            if (Z) { break; }
        }
        LDA gT
        CMP #CType.Int
        if (Z) { signFix(); }
        LDA gT
        CMP #CType.Long
        if (Z) { signFix(); }
        // a < b: unsigned NC, signed MI
        LDX #0                      // 0: a < b means the operator holds
        LDA gTemp2
        CMP #AST.BinOpType.GE
        if (Z) { INX }
        CMP #AST.BinOpType.LE
        if (Z) { INX }
        LDA gT
        CMP #CType.Int
        if (Z) { INX INX }
        CMP #CType.Long
        if (Z) { INX INX }
        LDA compareConds, X
    }
    const byte[] compareConds = { Cond.IsNC, Cond.IsC, Cond.IsMI, Cond.IsPL };

    // Float's compares, in BinOpType order from LT: LT GT LE GE EQ NE
    const byte[] floatCmpL = { tFLT % 256, tFGT % 256, tFLE % 256, tFGE % 256, tFEQ % 256, tFNE % 256 };
    const byte[] floatCmpH = { tFLT / 256, tFGT / 256, tFLE / 256, tFGE / 256, tFEQ / 256, tFNE / 256 };

    // BVC +2, EOR #0x80: N = (a < b) for signed values
    signFix()
    {
        LDA #(tBvc % 256)
        LDY #(tBvc / 256)
        line();
        LDX #Op.Eor
        LDA #0x80
        opImm();
    }

    swapSides()
    {
        LDA gLeft
        LDX gRight
        STA gRight
        STX gLeft
    }

    // LDA a0, CMP b0, if (Z) { LDA a1, CMP b1 .. }: Z if a == b
    equalBytes()
    {
        STZ gK
        loop
        {
            ldaLeftK();
            LDY #Op.Cmp
            LDA gK
            LDX gRight
            opSideStep();
            if (Z) { break; }
            ifZ();
        }
        loop
        {
            DEC gK
            if (Z) { break; }
            closeBlock();
        }
    }

    // == 0 or != 0 (the operator and type are on the stack under the return address):
    // C set if done (A = the condition, the two pulled), else C clear and nothing written.
    zeroTest()
    {
        AST.PushIdx();
        second();
        nodeType();
        CMP #AST.NodeType.IntLit
        if (Z)
        {
            literalValue();
            LDA srcValue0
            ORA srcValue1
            ORA srcValue2
            ORA srcValue3
        }
        STA gTemp
        AST.PopIdx();
        LDA gTemp
        if (NZ) { CLC return; }
        // compared with 0
        child();
        TSX
        LDA 0x0103, X               // the type
        PHA
        simpleSource();
        if (C)
        {
            PLA
            widthW();
            LDA srcKind
            STA gLeft
        }
        else
        {
            PLA
            genAs();
            widthW();
            LDA #Src.Top
            STA gLeft
        }
        testBytes();
        PLX                         // the return address
        PLY
        PLA                         // the type
        PLA                         // the operator
        PHY
        PHX
        CMP #AST.BinOpType.EQ
        if (Z) { LDA #Cond.IsZ } else { LDA #Cond.IsNZ }
        SEC
    }

    // ---------------------------------------------------------------- calls

    // A call. Out: A = its type
    // A call (CallExpr in IDX). Out: A = its type.
    // A call to a function in a cycle with the function being written (fibo calling fibo, or f
    // and g calling each other), from a function whose variables are in zero page, uses the same
    // zero page: the variables it reads after the call are pushed before the call's arguments
    // and pulled back after it (callSave, callRestore).
    genCall()
    {
        STZ tailDone
        tailSelf();
        LDA #0                      // a tail call keeps nothing
        if (NC) { callSave(); }     // A = the bytes pushed
        PHA
        oneArg();
        if (NC) { genCallTo(); }
        TAX
        PLA
        PHX
        callRestore();
        PLA
    }

    // Pushes the variables of the function being written that the call in IDX must keep
    // (bit k: fnBase + k), if it calls a function in a cycle with it. Out: A = those bits.
    // Preserves: IDX
    callSave()
    {
        fnToIdy();
        LDY #fnBase
        LDA [ZP.IDY], Y
        if (Z) { return; }          // in a frame
        STA saveBase
        LDY #fnSize
        LDA [ZP.IDY], Y
        STA saveSize
        AST.PushIdx();
        LDA ZP.IDXL
        STA callNodeL
        LDA ZP.IDXH
        STA callNodeH
        child();
        idName();
        builtinId();
        CMP #Builtin.None
        if (NZ) { AST.PopIdx(); LDA #0 return; }
        AST.FindFunction();
        if (NC) { AST.FnToIdx(); }  // through a pointer: if this function reaches itself
        LDY #fnIndex
        LDA [ZP.IDX], Y
        reachRow();                 // the callee's
        fnToIdy();
        LDY #fnIndex
        LDA [ZP.IDY], Y
        testBit();                  // does it reach this function?
        if (Z) { AST.PopIdx(); LDA #0 return; }
        LDA loopDepth
        if (NZ)
        {
            // in a loop: all of them
            LDX saveSize
            LDA #0
            loop
            {
                CPX #0
                if (Z) { break; }
                SEC
                ROL A
                DEX
            }
            STA saveMask
        }
        else
        {
            // those read in its statement (but not in the call), or after the call
            STZ saveMask
            LDA stmtL
            STA ZP.IDXL
            LDA stmtH
            STA ZP.IDXH
            LDA #wSaveIn
            STA walkMode
            STZ walkStop
            walk();
            AST.FnToIdx();
            bodyOf();
            STZ savePassed
            LDA #wSaveAfter
            STA walkMode
            walk();
        }
        AST.PopIdx();
        LDA saveMask
        PHA
        CLC
        saveLines();
        PLA
    }

    // Pulls back what callSave pushed (bits A).
    callRestore()
    {
        SEC
        saveLines();
    }

    // Writes LDA v, PHA for each byte in A (bit k: saveBase + k), lowest first (C clear), or
    // PLA, STA v, highest first (C set).
    saveLines()
    {
        STA saveMask
        ROR savePassed              // bit 7: C
        LDX #0
        loop
        {
            TXA
            BIT savePassed
            if (MI) { EOR #7 }      // k
            TAY
            LDA saveMask
            AND bitMasks, Y
            if (NZ)
            {
                PHX
                TYA
                CLC
                ADC saveBase
                PHA                 // v
                BIT savePassed
                if (MI)
                {
                    LDX #Op.Pla
                    opLine();
                    LDX #Op.Sta
                }
                else
                {
                    LDX #Op.Lda
                }
                PLA
                opZp();
                BIT savePassed
                if (PL)
                {
                    LDX #Op.Pha
                    opLine();
                }
                PLX
            }
            INX
            CPX #8
            if (Z) { break; }
        }
    }

    // callSave's walks: the call (callNode) is passed over; a variable of the function in zero
    // page (wSaveIn: any, wSaveAfter: after the call) goes in saveMask.
    visitSave()
    {
        LDA ZP.IDXL
        CMP callNodeL
        if (Z)
        {
            LDA ZP.IDXH
            CMP callNodeH
            if (Z)
            {
                STA savePassed      // (not 0)
                SEC
                return;
            }
        }
        nodeType();
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        LDA walkMode
        CMP #wSaveAfter
        if (Z)
        {
            LDA savePassed
            if (Z) { SEC return; }
        }
        findName();
        CMP #1
        if (NZ) { SEC return; }
        LDY #AST.iVarScope
        LDA [ZP.IDX], Y
        CMP #AST.VarScope.Global
        if (NZ) { SEC return; }
        LDY #AST.iOffset
        LDA [ZP.IDX], Y
        SEC
        SBC saveBase
        if (NC) { SEC return; }     // below it: a C global
        CMP saveSize
        if (C) { return; }          // after it: another function's
        TAX                         // its first byte
        varType();
        width();
        TAY
        LDA saveMask
        loop
        {
            ORA bitMasks, X
            INX
            DEY
            if (Z) { break; }
        }
        STA saveMask
        SEC
    }

    // A call (IDX) of the function being written to itself, when its one parameter is in zero
    // page: the argument is worked out straight into the parameter, as an assignment would
    // (copySimple, assignOp). C set if it was written (A = its type).
    oneArg()
    {
        isSelf();
        if (NC) { return; }
        fnToIdy();
        LDY #fnBase
        LDA [ZP.IDY], Y
        if (Z) { CLC return; }
        pushChild();
        next();
        isNull();
        if (Z) { AST.PopIdx(); CLC return; }     // (no argument: genCallTo shows the error)
        next();
        isNull();
        if (NZ) { AST.PopIdx(); CLC return; }    // more than one
        AST.FnToIdx();
        child();
        next();                     // its first parameter
        LDY #AST.iOffset
        LDA [ZP.IDX], Y
        STA srcOffset
        varType();
        STA gT
        next();
        nodeType();
        CMP #AST.NodeType.VarDecl
        if (Z) { AST.PopIdx(); CLC return; }
        LDA #Src.Global
        STA srcKind
        AST.PeekIdx();
        child();
        next();                     // the argument
        copySimple();
        if (NC)
        {
            assignOp();
            if (NC)
            {
                LDA srcOffset
                PHA
                LDA gT
                PHA
                genAs();
                PLA
                STA gT
                PLA
                STA srcOffset
                LDA #Src.Global
                STA srcKind
                LDA gT
                storeTop();
            }
        }
        AST.PopIdx();               // the call
        tailSelf();
        if (C)
        {
            INC tailDone
            LDX #Op.Jmp             // a tail call: back to the start
            LDA tailLabel
            opLabel();
        }
        else
        {
            pushChild();
            callName();
            AST.PopIdx();
        }
        LDA retType
        SEC
    }

    // Is the call in IDX one of the function being written? C set if so. Preserves: IDX
    isSelf()
    {
        pushChild();
        idName();
        AST.FindFunction();
        LDX #0
        LDA ZP.IDXL
        CMP functionNodeL
        if (Z)
        {
            LDA ZP.IDXH
            CMP functionNodeH
            if (Z) { INX }
        }
        AST.PopIdx();
        CPX #1
    }

    // Is the call in IDX a tail call of the function being written to itself (the expression of
    // a return or of the function's last statement)? C set if so. Preserves: IDX
    tailSelf()
    {
        LDA tailLabel
        CMP #0xFF
        if (Z) { CLC return; }
        LDA ZP.IDXL
        LDY ZP.IDXH
        CMP tailRetL
        if (Z) { CPY tailRetH }
        if (NZ)
        {
            CMP tailEndL
            if (Z) { CPY tailEndH }
            if (NZ) { CLC return; }
        }
        isSelf();
    }

    // Writes the call to the function named by the Identifier in IDX: "cname();"
    callName()
    {
        idName();
        LDA #'c'
        AsmOut.Char();
        LDA ZP.STRL
        LDY ZP.STRH
        callLine();
    }

    // A call through a variable (the call is pushed, its caller's caller's): "f()" with f a
    // variable that holds a function's address. No arguments; its value is an int in ZP.TOP.
    callPointer()
    {
        TSX
        LDA 0x0103, X
        STA ZP.IDXH
        LDA 0x0104, X
        STA ZP.IDXL                 // the call
        second();
        isNull();
        if (NZ)
        {
            LDA #Error.TooFewArguments  // a pointer's call takes none
            fail();
            return;
        }
        TSX
        LDA 0x0103, X
        STA ZP.IDXH
        LDA 0x0104, X
        STA ZP.IDXL
        child();
        AST.PushIdx();
        findName();
        CMP #1
        if (NZ)
        {
            AST.PopIdx();
            LDA #Error.UndefinedIdentifier
            fail();
            return;
        }
        AST.PopIdx();
        genIdentifier();            // ZP.TOP = the address
        LDA #(tCallTop % 256)
        LDY #(tCallTop / 256)
        callLine();
    }

    // A = the type of the node at IDY: a function's parameter, or what follows its parameters,
    // its body. A body past the persistent part's end is in a batch (Tree.asm) that may not be
    // in memory, so it is not looked at: A = 0.
    paramY()
    {
        LDA ZP.IDYL
        CMP (Tree.base + Tree.rbEnd)
        LDA ZP.IDYH
        SBC (Tree.base + Tree.rbEnd + 1)
        LDA #0
        if (NC) { LDA [ZP.IDY] }
    }

    // As paramY, for IDX
    paramX()
    {
        LDA ZP.IDXL
        CMP (Tree.base + Tree.rbEnd)
        LDA ZP.IDXH
        SBC (Tree.base + Tree.rbEnd + 1)
        LDA #0
        if (NC) { LDA [ZP.IDX] }
    }

    // A call to one of the program's functions or a built-in one (IDX). Out: A = its type
    genCallTo()
    {
        AST.PushIdx();
        childName();
        builtinId();
        CMP #Builtin.None
        if (NZ)
        {
            TAX
            AST.PopIdx();
            PHX
            second();    // the first argument
            PLA
            genBuiltin();
            return;
        }
        AST.FindFunction();
        if (NC)
        {
            callPointer();
            AST.PopIdx();
            LDA #CType.Int
            return;
        }
        // stack: the call
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA                         // the function
        second();    // its first parameter (or body)
        AST.PushIdx();
        // the first argument
        TSX
        LDA 0x0105, X
        STA ZP.IDXH
        LDA 0x0106, X
        STA ZP.IDXL
        second();
        loop
        {
            // stack: call, function, parameter; IDX = argument
            TSX
            LDA 0x0101, X
            STA ZP.IDYH
            LDA 0x0102, X
            STA ZP.IDYL
            paramY();
            CMP #AST.NodeType.VarDecl
            if (NZ)
            {
                isNull();
                if (NZ)
                {
                    LDA #Error.TooFewArguments    // too many
                    fail();
                }
                break;
            }
            isNull();
            if (Z)
            {
                // too few: the call's line
                TSX
                LDA 0x0105, X
                STA ZP.IDXH
                LDA 0x0106, X
                STA ZP.IDXL
                LDA #Error.TooFewArguments
                fail();
                break;
            }
            LDY #AST.iVarType
            LDA [ZP.IDY], Y
            tokenType();
            PHA
            AST.PushIdx();
            TSX
            LDA 0x0103, X
            genAs();
            AST.PopIdx();
            next();                 // the next argument
            PLA
            width();
            STA gTemp               // this argument's width
            // the next parameter
            TSX
            LDA 0x0101, X
            STA ZP.IDYH
            LDA 0x0102, X
            STA ZP.IDYL
            LDY #AST.iNext
            LDA [ZP.IDY], Y
            PHA
            INY
            LDA [ZP.IDY], Y
            STA ZP.IDYH
            PLA
            STA ZP.IDYL
            TSX
            LDA ZP.IDYH
            STA 0x0101, X
            LDA ZP.IDYL
            STA 0x0102, X
            paramY();
            CMP #AST.NodeType.VarDecl
            if (NZ) { break; }      // that was the last: it stays in TOP
            LDA gTemp
            pushTop();
        }
        PLA
        PLA
        // the parameters' places and widths
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL                 // the function
        AST.PushIdx();
        tailCheck();
        LDY #fnLocals
        LDA [ZP.IDX], Y
        STA pNeed                   // its locals' bytes (the frame's parameters follow them)
        LDY #fnBase
        LDA [ZP.IDX], Y
        STA pBase                   // not 0: its parameters are in zero page
        second();
        LDX #0
        STZ gTemp                   // P: the parameters' bytes
        loop
        {
            paramX();
            CMP #AST.NodeType.VarDecl
            if (NZ) { break; }
            CPX #maxParams
            if (Z) { LDA #Error.NotImplemented fail(); break; }
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            LDY pBase
            if (Z)
            {
                LDY tailDone
                CPY #1
                if (NZ)
                {
                    SEC
                    SBC pNeed       // its place in the frame the caller makes
                }                   // (a tail call: in the current frame)
            }
            STA parOffsets, X
            varType();
            width();
            STA parWidths, X
            CLC
            ADC gTemp
            STA gTemp
            INX
            PHX
            next();
            PLX
        }
        STX gTemp2                  // the count
        LDA tailDone
        CMP #2
        if (Z) { tailFrame(); LDX gTemp2 }
        CPX #0
        if (NZ)
        {
            LDA pBase
            if (Z)
            {
                LDA tailDone
                if (Z)
                {
                    LDA gTemp
                    enter();
                }
                LDA #Src.Local
            }
            else
            {
                LDA #Src.Global
            }
            STA gRight              // where the parameters go
            // the last argument, from TOP
            LDX gTemp2
            DEX
            LDA parOffsets, X
            STA srcOffset
            LDA gRight
            STA srcKind
            LDA parWidths, X
            CMP #1
            if (Z) { LDA #CType.Char }
            else
            {
                CMP #2
                if (Z) { LDA #CType.Int } else { LDA #CType.Long }
            }
            storeTop();
            // the others, from the stack
            loop
            {
                DEC gTemp2
                LDX gTemp2
                if (Z) { break; }
                DEX
                LDA parOffsets, X
                STA srcOffset
                LDA parWidths, X
                STA gW
                LDA gRight
                CMP #Src.Local
                if (Z)
                {
                    LDA srcOffset
                    ldy();
                }
                STZ gK
                loop
                {
                    LDA gRight
                    CMP #Src.Local
                    if (Z)
                    {
                        LDA gK
                        if (NZ)
                        {
                            LDX #Op.Iny
                            opLine();
                        }
                    }
                    plaLine();
                    LDX #Op.Sta
                    STX gOp
                    LDA gRight
                    CMP #Src.Local
                    if (Z) { LDA #0 } else { LDA gK }
                    LDX gRight
                    opSide();
                    stepK();
                    if (Z) { break; }
                }
            }
        }
        // the call
        AST.PopIdx();
        LDY #AST.iReturnType
        LDA [ZP.IDX], Y
        PHA
        LDA tailDone
        CMP #1
        if (Z)
        {
            LDX #Op.Jmp             // a tail call: back to the start, in the same frame
            LDA tailLabel
            opLabel();
        }
        else
        {
            child();
            callName();
        }
        PLA
        tokenType();
        PLX
        PLX                         // the call
    }

    // A tail call: the call (on the stack under the function in IDX) is the expression of a
    // return, of a statement a return follows, or of the function's last statement (tailRet), in a function
    // that keeps a frame (not main). Sets tailDone: 1 a call to itself, 2 to another function
    tailCheck()
    {
        LDA tailLabel
        CMP #0xFF
        if (Z) { return; }
        TSX                         // 0x0101-2: the return address, 0x0103-4: the function, 0x0105-6: the call
        LDA 0x0106, X
        LDY 0x0105, X
        CMP tailRetL
        if (NZ) { return; }
        CPY tailRetH
        if (NZ) { return; }
        LDA #2
        STA tailDone
        LDA ZP.IDXL
        CMP functionNodeL
        if (NZ) { return; }
        LDA ZP.IDXH
        CMP functionNodeH
        if (NZ) { return; }
        DEC tailDone
    }

    // A tail call to another function: its caller's frame goes before the callee's arguments are
    // stored (FP moves once by the frame's bytes less the callee's parameters', gTemp, if it keeps a frame)
    tailFrame()
    {
        LDA #0
        LDY pBase
        if (Z) { LDA gTemp }
        EOR #0xFF
        SEC
        ADC frameAll                // frameAll - the parameters (C clear: less, A = 256 - n)
        if (Z) { return; }
        if (C) { CLC } else { SEC } // up, or down
        frameMove();
    }

    // Each built-in's call (Builtin order; printf writes its own) and its type
    const uint[] builtinCalls = {
        0, tPrintChar, tGetCh, tKbHit, tMillis, tSeconds, tDelay, tPinMode, tPinWrite, tMalloc, tFree,
        tFOpen, tFClose, tFGetC, tFPutC, tFRead, tFWrite, tDirEntry,
        tOBegin, tOClear, tOPixel, tORect, tOChar, tOText, tOShow };
    const byte[] builtinTypes = {
        0, CType.Void, CType.Char, CType.Char, CType.Long, CType.Long, CType.Void, CType.Void, CType.Void,
        CType.Ptr, CType.Void,
        CType.Ptr, CType.Int, CType.Int, CType.Int, CType.Int, CType.Int, CType.Ptr,
        CType.Char, CType.Void, CType.Void, CType.Void, CType.Void, CType.Void, CType.Void };

    // The built-in function A with its first argument in IDX: its arguments, then its call
    // (builtinCalls). Out: A = its type (builtinTypes)
    genBuiltin()
    {
        PHA                         // (an argument may call a built-in too)
        switch (A)
        {
            case Builtin.Printf:
            {
                PLA
                genPrintf();
                LDA #CType.Void
                return;
            }
            case Builtin.Putchar:
            {
                LDA #CType.Char
                genAs();
                ldaTop0();
            }
            case Builtin.Delay:
            {
                LDA #CType.Long
                genAs();
            }
            case Builtin.PinMode:
            case Builtin.DigitalWrite:
            {
                genPin();
            }
            case Builtin.Fopen:
            {
                LDA #CType.Ptr
                argPush();          // the name
                LDA #CType.Ptr
                argTop();           // the mode
                LDA #2
                pullNext();
            }
            case Builtin.Fclose:
            case Builtin.Fgetc:
            {
                LDA #CType.Ptr
                argTop();
            }
            case Builtin.Fputc:
            {
                argPushInt();       // the character
                LDA #CType.Ptr
                argTop();           // the file
                LDA #2
                pullNext();
            }
            case Builtin.Fread:
            case Builtin.Fwrite:
            {
                genReadWrite();
            }
            case Builtin.DirEntry:
            {
                LDA #CType.Ptr
                argPush();          // the folder
                LDA #CType.Int
                argTop();           // n
                LDA #2
                pullNext();
            }
            case Builtin.OledPixel:
            {
                oledXY();
                LDA #CType.Char
                argTop();           // on
                LDA #8
                topToM();
                oledPullXY();
            }
            case Builtin.OledRect:
            {
                oledXY();
                argPushInt();       // w
                argPushInt();       // h
                LDA #CType.Char
                argTop();           // on
                LDA #8
                topToM();
                LDA #6
                pullM();            // h
                LDA #4
                pullM();            // w
                oledPullXY();
            }
            case Builtin.OledChar:
            {
                oledXY();
                LDA #CType.Char
                argTop();           // c
                oledPullXY();
                ldaTop0();
            }
            case Builtin.OledText:
            {
                oledXY();
                LDA #CType.Ptr
                argTop();           // s
                LDA #(tTopToStr % 256)
                LDY #(tTopToStr / 256)
                AsmOut.Text();
                oledPullXY();
            }
            case Builtin.Malloc:
            {
                LDA #CType.Int
                genAs();
            }
            case Builtin.Free:
            {
                LDA #CType.Ptr
                genAs();
            }
        }
        PLA
        PHA
        TAX
        LDA builtinUnits, X
        CMP #0x08
        if (C) { unitDot(); }       // CIo, CFile, COled: the unit's name first
        PLA
        PHA
        ASL A
        TAX
        LDA builtinCalls, X
        LDY (builtinCalls + 1), X
        callLine();
        PLX
        CPX #Builtin.Getch
        if (Z)
        {
            PHX
            staTop0();              // (a char)
            PLX
        }
        LDA builtinTypes, X
    }

    // TOP = the argument in IDX as type A; IDX = the next argument
    argTop()
    {
        PHA
        isNull();
        if (Z)
        {
            PLA
            AST.GetRoot();
            LDA #Error.TooFewArguments
            fail();
            STZ ZP.IDXL
            STZ ZP.IDXH
            return;
        }
        AST.PushIdx();
        TSX
        LDA 0x0103, X
        genAs();
        AST.PopIdx();
        PLA
        next();
    }

    // argTop, then pushed (its width in bytes)
    argPush()
    {
        PHA
        argTop();
        PLA
        width();
        pushTop();
    }

    // fread or fwrite(buffer, size, count, file): the arguments for the runtime's call, with
    // IDX = buffer, IDY = size, ACC = count, TOP = file (genBuiltin writes the call)
    genReadWrite()
    {
        LDA #CType.Ptr
        argPush();
        argPushInt();
        argPushInt();
        LDA #CType.Ptr
        argTop();
        LDA #(tAcc % 256)
        LDY #(tAcc / 256)
        pullPair();
        LDA #(tIdy % 256)
        LDY #(tIdy / 256)
        pullPair();
        LDA #(tIdx % 256)
        LDY #(tIdx / 256)
        pullPair();
    }
    const string tAcc = "ZP.ACC";
    const string tIdx = "ZP.IDX";
    const string tIdy = "ZP.IDY";

    // PLA, STA nameL, PLA, STA nameH for the register named at A (low), Y (high)
    pullPair()
    {
        STA gNameL
        STY gNameH
        plaLine();
        staMnem();
        LDA gNameL
        LDY gNameH
        AsmOut.Text();
        LDA #'L'
        charLine();
        plaLine();
        staMnem();
        LDA gNameL
        LDY gNameH
        AsmOut.Text();
        LDA #'H'
        charLine();
    }

    // The OLED calls' x and y: pushed (ints)
    oledXY()
    {
        argPushInt();
        argPushInt();
    }

    // y then x from the stack into M2-M3 and M0-M1
    oledPullXY()
    {
        LDA #2
        pullM();
        LDA #0
        pullM();
    }

    // PLA, STA ZP.Mn, PLA, STA ZP.Mn+1 for n = A
    pullM()
    {
        PHA
        plaLine();
        PLA
        PHA
        staM();
        plaLine();
        PLA
        INC A
        staM();
    }

    // LDA ZP.TOP0, STA ZP.Mn for n = A
    topToM()
    {
        PHA
        ldaTop0();
        PLA
        staM();
    }

    // STA ZP.Mn for n = A
    staM()
    {
        PHA
        staMnem();
        LDA #(tZpM % 256)
        LDY #(tZpM / 256)
        AsmOut.Text();
        PLA
        AsmOut.Decimal();
        AsmOut.NewLine();
    }
    const string tZpM      = "ZP.M";
    const string tTopToStr = "LDA ZP.TOP0\nSTA ZP.STRL\nLDA ZP.TOP1\nSTA ZP.STRH\n";

    // pinMode(pin, mode) or digitalWrite(pin, value): the arguments for the call, A = pin, Y = the
    // other (genBuiltin writes the call)
    genPin()
    {
        AST.PushIdx();
        LDA #CType.Char
        genAs();
        ldaTop0();
        LDX #Op.Pha
        opLine();
        AST.PopIdx();
        next();
        LDA #CType.Char
        genAs();
        LDA #(tLdyTop0 % 256)
        LDY #(tLdyTop0 / 256)
        line();
        plaLine();
    }

    // printf(format, ...) with the format in IDX
    genPrintf()
    {
        nodeType();
        CMP #AST.NodeType.StringLit
        if (NZ)
        {
            LDA #Error.ExpressionExpected
            fail();
            return;
        }
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA gPtrL
        INY
        LDA [ZP.IDX], Y
        STA gPtrH
        next();                     // IDX = the next argument
        loop
        {
            // the text up to a '%' or the end
            LDY #0
            loop
            {
                LDA [gPtr], Y
                if (Z) { break; }
                CMP #'%'
                if (Z) { break; }
                INY
                CPY #250
                if (Z) { break; }
            }
            CPY #0
            if (NZ)
            {
                CPY #1
                if (Z)
                {
                    LDA [gPtr]
                    ldaImm();
                    LDA #(tPrintChar % 256)
                    LDY #(tPrintChar / 256)
                    callLine();
                    LDY #1
                }
                else
                {
                    PHY
                    LDA gPtrL
                    STA ZP.STRL
                    LDA gPtrH
                    STA ZP.STRH
                    TYA
                    addString();
                    LDA #0
                    ldaLabel();
                    LDA #(tLdyLabel % 256)
                    LDY #(tLdyLabel / 256)
                    AsmOut.Text();
                    label();
                    LDA #(tHigh % 256)
                    LDY #(tHigh / 256)
                    line();
                    LDA #(tText % 256)
                    LDY #(tText / 256)
                    callLine();
                    PLY
                }
                TYA
                CLC
                ADC gPtrL
                STA gPtrL
                if (C) { INC gPtrH }
            }
            LDA [gPtr]
            if (Z) { break; }
            CMP #'%'
            if (NZ) { continue; }   // (a long piece was split)
            nextChar();
            // the width: digits after an optional '0'
            STZ gWidth
            loop
            {
                LDA [gPtr]
                CMP #'0'
                if (NC) { break; }
                CMP #('9'+1)
                if (C) { break; }
                SBC #('0'-1)        // C was clear: - '0'
                STA gWidth
                nextChar();
            }
            // %.nf: n digits after the point (6 if not given)
            LDA #6
            STA gPrec
            LDA [gPtr]
            CMP #'.'
            if (Z)
            {
                nextChar();
                STZ gPrec
                loop
                {
                    LDA [gPtr]
                    CMP #'0'
                    if (NC) { break; }
                    CMP #('9'+1)
                    if (C) { break; }
                    SBC #('0'-1)    // C was clear: - '0'
                    STA gPrec
                    nextChar();
                }
            }
            STZ gLong
            LDA [gPtr]
            CMP #'l'
            if (Z)
            {
                INC gLong
                nextChar();
            }
            LDA [gPtr]
            if (Z) { break; }
            PHA
            nextChar();
            PLA
            CMP #'%'
            if (Z)
            {
                ldaImm();
                LDA #(tPrintChar % 256)
                LDY #(tPrintChar / 256)
                callLine();
                continue;
            }
            PHA
            isNull();
            if (Z)
            {
                PLA
                LDA #Error.TooFewArguments
                fail();
                break;
            }
            PLA
            PHA
            LDA gPtrL
            PHA
            LDA gPtrH
            PHA
            LDA gWidth
            PHA
            AST.PushIdx();
            TSX
            LDA 0x0106, X           // the conversion
            formatter();
            AST.PopIdx();
            PLA
            PLA
            STA gPtrH
            PLA
            STA gPtrL
            PLA
            next();
        }
    }
    const string tLdyLabel = "LDY #(";

    // gPtr + 1
    nextChar()
    {
        INC gPtrL
        if (Z) { INC gPtrH }
    }

    // printf's conversions: the letters, then each one's type and call; a long's (%ld, %lu,
    // %lx) are 6, 7 and 8 (fmtLong)
    const byte[] fmtLetters = { 'd', 'u', 'f', 's', 'c', 'x' };
    const byte[] fmtLong    = { 6, 7, 2, 3, 4, 8 };
    const byte[] fmtTypes   = { CType.Int, CType.Ptr, CType.Float, CType.Ptr, CType.Char, CType.Ptr,
                                CType.Long, CType.Long, CType.Long };
    const byte[] fmtCallsL  = { tPrintInt % 256, tPrintUns % 256, tFPrint % 256, tPrintStr % 256,
                                tPrintChar % 256, tPrintHex % 256, tPrintLong % 256, tPrintUns % 256,
                                tPrintHex % 256 };
    const byte[] fmtCallsH  = { tPrintInt / 256, tPrintUns / 256, tFPrint / 256, tPrintStr / 256,
                                tPrintChar / 256, tPrintHex / 256, tPrintLong / 256, tPrintUns / 256,
                                tPrintHex / 256 };

    // One of printf's conversions: A = its letter, IDX = its argument (gLong, gWidth): %f
    // passes its precision, %c its byte, %x its width (an int's high bytes cleared)
    formatter()
    {
        CMP #'X'
        if (Z) { LDA #'x' }
        LDX #5
        loop
        {
            CMP fmtLetters, X
            if (Z) { break; }
            DEX
            if (MI)
            {
                LDA #Error.UnsupportedFormatter
                fail();
                return;
            }
        }
        LDA gLong
        if (NZ)
        {
            LDA fmtLong, X
            TAX
        }
        PHX
        LDA fmtTypes, X
        genAs();
        PLA
        PHA
        CMP #2
        if (Z)
        {
            LDA gPrec
            ldaDec();
        }
        else
        {
            CMP #4
            if (Z) { ldaTop0(); }
            else
            {
                CMP #5
                if (Z)
                {
                    stzHigh();
                    LDA #8
                }
                CMP #8
                if (Z)
                {
                    TSX
                    LDA 0x0106, X   // the width (formatter's caller's stack)
                    ldaDec();
                }
            }
        }
        PLX
        LDA fmtCallsL, X
        LDY fmtCallsH, X
        callLine();
    }

    // ---------------------------------------------------------------- statements

    genStatement()
    {
        LDA ZP.IDXL
        STA stmtL                   // (callSave)
        LDA ZP.IDXH
        STA stmtH
        STZ piArmed
        piBefore();
        nodeType();
        switch (A)
        {
            case AST.NodeType.CompoundStmt:
            {
                child();
                loop
                {
                    isNull();
                    if (Z) { break; }
                    AST.PushIdx();
                    genStatement();
                    AST.PopIdx();
                    next();
                }
            }
            case AST.NodeType.ExprStmt:
            {
                STZ tailDone
                nextIsReturn();
                PHP
                child();
                PLP
                if (C)
                {
                    // a call the function's end or a return follows may be a tail call
                    LDA ZP.IDXL
                    STA tailRetL
                    LDA ZP.IDXH
                    STA tailRetH
                }
                isNull();
                if (NZ) { genEffect(); }
                STZ tailRetH
                LDA tailDone
                if (NZ) { ORA #0x80 STA tailDone }   // it was: that return adds nothing
            }
            case AST.NodeType.If:
            {
                genIf();
            }
            case AST.NodeType.While:
            {
                genWhile();
            }
            case AST.NodeType.For:
            {
                genFor();
            }
            case AST.NodeType.Return:
            {
                genReturn();
            }
            case AST.NodeType.Break:
            {
                LDA loopDepth
                if (Z)
                {
                    LDA #Error.BreakOutsideLoop
                    fail();
                    return;
                }
                piInnermost();
                if (C)
                {
                    LDX #Op.Jmp
                    piExit();
                    return;
                }
                LDA #(tBreak % 256)
                LDY #(tBreak / 256)
                line();
            }
            case AST.NodeType.Continue:
            {
                LDA loopDepth
                if (NZ)
                {
                    LDA loopKinds
                    AND #1
                    if (NZ)
                    {
                        // in a for: its next expression, then back to its condition
                        LDA forNodeL
                        STA ZP.IDXL
                        LDA forNodeH
                        STA ZP.IDXH
                        LDY #AST.iForNext
                        followNull();
                        if (NZ) { genEffect(); }
                    }
                }
                LDA loopDepth
                if (Z)
                {
                    LDA #Error.ContinueOutsideForLoop
                    fail();
                    return;
                }
                // in a pointer loop: its test at the bottom
                piInnermost();
                if (C)
                {
                    piBottom();
                    LDX #Op.Jmp
                    piExit();
                    return;
                }
                LDA #(tContinue % 256)
                LDY #(tContinue / 256)
                line();
            }
            case AST.NodeType.VarDecl:
            {
            }
            case AST.NodeType.Empty:
            {
            }
            default:
            {
                failNI();
            }
        }
    }

    // An expression whose value is not used
    genEffect()
    {
        LDA piDepth
        if (NZ)
        {
            piStepOf();
            if (C) { return; }
        }
        nodeType();
        CMP #AST.NodeType.Assign
        if (Z) { LDA #0 genAssign(); return; }
        CMP #AST.NodeType.PostfixOp
        if (Z) { LDA #0 genPostfix(); return; }
        genExpr();
    }

    // The condition branches to Lnn when it does not hold (genBranch): then, Lnn: or then,
    // BRA Lnn+1, Lnn: else, Lnn+1:
    genIf()
    {
        LDA piValid                 // what the branches start from
        PHA
        newLabels();
        PHA                         // Lnn
        pushChild();
        TSX
        LDA 0x0103, X
        LDX #0
        genBranch();
        AST.PopIdx();
        second();    // then
        AST.PushIdx();
        genStatement();
        AST.PopIdx();
        next();                     // else
        isNull();
        if (NZ)
        {
            PLA                     // Lnn
            PHA
            elseLabels();
            TSX
            LDA 0x0102, X
            STA piValid
            genStatement();
            PLA
            INC A
            PHA                     // Lnn+1
        }
        PLA
        labelLine();
        PLA
        STA piValid
    }

    // Opens a loop: A = 1 for a for loop
    enterLoop()
    {
        loopKind();
        LDA #(tLoop % 256)
        LDY #(tLoop / 256)
        line();
        openBlock();
    }
    // A loop's bookkeeping: A = 1 for a for loop
    loopKind()
    {
        ASL loopKinds
        ORA loopKinds
        STA loopKinds
        INC loopDepth
    }
    exitLoop()
    {
        closeBlock();
        LSR loopKinds
        DEC loopDepth
    }

    // A loop's test at its top: a branch to the label A (the place after the loop) unless the
    // condition in IDX holds (nothing for a literal that is not 0)
    exitUnless()
    {
        PHA
        nodeType();
        CMP #AST.NodeType.IntLit
        if (Z)
        {
            literalValue();
            LDA srcValue0
            ORA srcValue1
            ORA srcValue2
            ORA srcValue3
            if (NZ) { PLA return; }
        }
        PLA
        LDX #0
        genBranch();
    }

    // loop { test, body } Lnn: (the test branches to Lnn when the condition does not hold)
    genWhile()
    {
        piTry();
        if (C) { return; }
        LDA piValid
        PHA
        newLabels();
        PHA                         // Lnn: after the loop
        AST.PushIdx();
        LDA #0
        enterLoop();
        child();
        TSX
        LDA 0x0103, X
        exitUnless();
        AST.PopIdx();
        second();
        genStatement();
        exitLoop();
        PLA
        labelLine();
        PLA
        STA piValid
    }

    genFor()
    {
        LDA forNodeL
        PHA
        LDA forNodeH
        PHA
        LDA ZP.IDXL
        STA forNodeL
        LDA ZP.IDXH
        STA forNodeH
        genForLoop();
        PLA
        STA forNodeH
        PLA
        STA forNodeL
    }

    // init, loop { test, body, next } Lnn: (as genWhile)
    genForLoop()
    {
        LDA piValid
        PHA
        piTry();
        if (C)
        {
            PLA
            STA piValid
            return;
        }
        newLabels();
        PHA                         // Lnn: after the loop
        AST.PushIdx();
        LDY #AST.iForInit
        followNull();
        if (NZ) { genEffect(); }
        LDA #1
        enterLoop();
        AST.PeekIdx();
        LDY #AST.iForExit
        followNull();
        if (NZ)
        {
            TSX
            LDA 0x0103, X
            exitUnless();
        }
        AST.PeekIdx();
        child();
        genStatement();
        AST.PopIdx();
        LDY #AST.iForNext
        followNull();
        if (NZ) { genEffect(); }
        exitLoop();
        PLA
        labelLine();
        PLA
        STA piValid
    }

    // C set if the statement in IDX is the function's last, or a return without a value follows
    // it. Preserves: IDX
    nextIsReturn()
    {
        LDA ZP.IDXL
        CMP tailEndL
        if (Z)
        {
            LDA ZP.IDXH
            CMP tailEndH
            if (Z) { SEC return; }
        }
        AST.PushIdx();
        next();
        isNull();
        if (NZ)
        {
            nodeType();
            CMP #AST.NodeType.Return
            if (Z)
            {
                child();
                isNull();
                if (Z) { AST.PopIdx(); SEC return; }
            }
        }
        AST.PopIdx();
        CLC
    }

    genReturn()
    {
        LDA tailDone
        STZ tailDone
        if (MI)                     // after a tail call: 0x81 its JMP, 0x82 its frame is gone
        {
            CMP #0x81
            if (Z) { return; }
            LDA #(tReturn % 256)
            LDY #(tReturn / 256)
            line();
            return;
        }
        child();
        isNull();
        if (NZ)
        {
            LDA ZP.IDXL
            STA tailRetL
            LDA ZP.IDXH
            STA tailRetH
            LDA retType
            genAs();
            STZ tailRetH
            LDA tailDone
            CMP #1
            if (Z) { return; }      // a tail call to itself: a JMP, no return
        }
        LDA tailDone
        if (Z) { leave(); }         // (a tail call to another: its frame is gone; asm makes JSR, RTS a JMP)
        LDA #(tReturn % 256)
        LDY #(tReturn / 256)
        line();
    }

    // FP up by frameAll (if there is a frame), inline
    leave()
    {
        LDA frameAll
        if (Z) { return; }
        CLC
        frameMove();
    }

    // FP down by A bytes (1..255), inline
    enter()
    {
        EOR #0xFF
        INC A
        SEC
        frameMove();
    }

    // Writes FP's move: ADC #A, then DEC FPH on no carry if C (down), else INC FPH on a carry
    frameMove()
    {
        PHP
        PHA
        LDA #(tFrameA % 256)
        LDY #(tFrameA / 256)
        AsmOut.Text();
        PLA
        AsmOut.Decimal();
        LDA #(tFrameB % 256)
        LDY #(tFrameB / 256)
        AsmOut.Text();
        PLP
        if (C) { LDA #(tFrameDown % 256) LDY #(tFrameDown / 256) }
        else   { LDA #(tFrameUp % 256) LDY #(tFrameUp / 256) }
        line();
    }

    // ---------------------------------------------------------------- pointer loops
    //
    // A for or while loop whose condition is v < <= > >= or != a bound (a constant 0..32767, or
    // an int or char variable the loop does not change), where v is an int the loop changes
    // only by steps at its top (its for's next, or statements of its body: v++, v--, v += s,
    // v -= s, s a constant or a variable the loop does not change) and uses as an index a[v]
    // (a a char* the loop does not change), keeps p = a + v and the end (a + the bound) in four
    // zero page bytes after the function's variables. a[v] is [p], a step moves p, and the loop
    // is tested at its bottom: p != end when its one step is 1 or -1 (the start tested before
    // the loop, unless a for's start is a constant that meets the condition), else p against
    // the end in order (then the loop's first statement must index a[v], so that p cannot pass
    // 0xFFFF inside the loop, and a step that carries ends it). v itself is worked out
    // (v = p - a) before a statement that reads it, and after the loop if code after it may.
    //
    // planFrames counts the pointer loops that nest in each function (piPlanFn) and gives the
    // function 4 bytes for each level (fnPiNeed), at fnPiBase.

    const byte vNode     = 0xB0;    // the loop's variable (its VarDecl)
    const byte vNodeL    = 0xB0;
    const byte vNodeH    = 0xB1;
    const byte aNode     = 0xB2;    // the array (its VarDecl)
    const byte aNodeL    = 0xB2;
    const byte aNodeH    = 0xB3;
    const byte bNode     = 0xB4;    // the bound, if it is a variable
    const byte bNodeL    = 0xB4;
    const byte bNodeH    = 0xB5;
    const byte sNode     = 0xB6;    // the step, if it is a variable
    const byte sNodeL    = 0xB6;
    const byte sNodeH    = 0xB7;
    const byte piFlags   = 0xB8;
    const byte piSteps   = 0xB9;    // bits 0-3: the steps; sUp, sDn, sNotUnit
    const byte piDepth   = 0xBA;    // the pointer loops the code is in (0x80 while planning)
    const byte piValid   = 0xBB;    // bit n: level n's variable holds p - a
    const byte piLabel   = 0x76;    // the next label (Lnn)
    const byte loopNode  = 0x77;    // the loop piCheck looks at; piLive: the loop
    const byte loopNodeL = 0x77;
    const byte loopNodeH = 0x78;
    const byte walkMode  = 0x79;
    const byte walkStop  = 0x7A;
    const byte piCur     = 0xC5;    // the level worked on (gWidth: printf's only)
    const byte piTmp     = 0xC6;    // (gLong: printf's only)
    const byte planDepth = 0xC6;    // while planning
    const byte planMax   = 0xC8;    // while planning (parOffsets: calls' only)
    const byte xNodeL    = 0xA2;    // piAddForm's array (gLeft, gRight)
    const byte xNodeH    = 0xA3;

    const byte fStrict   = 0x01;    // < or >
    const byte fDown     = 0x02;    // > or >=, or a step down for !=
    const byte fNe       = 0x04;    // !=
    const byte fEq       = 0x08;    // tested p != end
    const byte fGlobal   = 0x10;    // a C global is one of the loop's variables
    const byte fCall     = 0x20;    // the loop calls one of the program's functions
    const byte fAccess   = 0x40;    // the body's first statement indexes a[v]
    const byte fY        = 0x80;    // p's low byte is in Y (p != end, up by 1; nothing in the loop uses Y)
    const byte[] opFlags = { 0x01, 0x03, 0x00, 0x02, 0xFF, 0x04 };    // LT GT LE GE EQ NE
    const byte sUp       = 0x10;
    const byte sDn       = 0x20;
    const byte sNotUnit  = 0x40;

    const byte wIndex    = 0;       // walk modes
    const byte wWrites   = 1;
    const byte wReads    = 2;
    const byte wLive     = 3;
    const byte wPlan     = 4;
    const byte wFind     = 5;
    const byte wSteps    = 6;
    const byte wYSafe    = 7;
    const byte wSaveIn   = 8;
    const byte wSaveAfter = 9;

    const byte fnPiNeed  = 12;      // a Function node's bytes: its pointer loops' bytes
    const byte fnPiBase  = 13;      // and where they start

    // the levels: byte n of each field is level n's
    const byte maxLevels = 4;
    const byte rV        = 0;       // v's address
    const byte rA        = 4;       // a's address
    const byte rSlot     = 8;       // p's address (the end's is + 2)
    const byte rFlags    = 12;
    const byte rLabel    = 16;      // the loop's top is Lnn, the place after it Lnn+1
    const byte rVNodeL   = 20;
    const byte rVNodeH   = 24;
    const byte rANodeL   = 28;
    const byte rANodeH   = 32;
    const byte rDepth    = 36;      // its loopDepth
    const byte rPre      = 40;      // not zero if there is a test before it
    const byte rNodeL    = 44;      // the loop
    const byte rNodeH    = 48;
    const byte rYb       = 52;      // the Y loop's byte: -(a's high + borrow), for v = Y + q (one Y loop at a time)
    const byte rFuse     = 53;      // 1: a for's next is being written; 2: it wrote only INY (piBottom finishes it)
    const byte[] piCarry = { 0 };   // an in-order loop's level + 1: C at its top is what its steps' CLC or SEC sets
    const byte[] piArmed = { 0 };   // a step's level + 1 when nothing has been written after it (A holds p's high byte)
    const byte[] piRec   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // ---- what a loop is

    // Can the loop in IDX (For or While) keep a pointer? C set if so: vNode, aNode, piFlags.
    // Preserves: IDX
    piCheck()
    {
        AST.PushIdx();
        piCheckTry();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }
    piCheckTry()
    {
        LDA ZP.IDXL
        STA loopNodeL
        LDA ZP.IDXH
        STA loopNodeH
        LDX #7
        loop
        {
            STZ vNode, X
            DEX
            if (MI) { break; }
        }
        STZ piFlags
        STZ piSteps
        // the condition: v op bound
        piCond();
        isNull();
        if (Z) { CLC return; }
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        SEC
        SBC #AST.BinOpType.LT
        CMP #6
        if (C) { CLC return; }
        TAX
        LDA opFlags, X
        if (MI) { CLC return; }
        STA piFlags
        child();
        AST.PushIdx();
        piVarOf();
        if (C)
        {
            CMP #CType.Int
            if (NZ) { CLC }
        }
        if (NC)
        {
            PLA
            PLA
            CLC
            return;
        }
        LDA ZP.IDXL
        STA vNodeL
        LDA ZP.IDXH
        STA vNodeH
        piGlobal();
        AST.PopIdx();
        next();
        piBound();
        if (NC) { return; }

        // the steps
        LDA loopNodeL
        STA ZP.IDXL
        LDA loopNodeH
        STA ZP.IDXH
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            LDY #AST.iForNext
            followNull();
            if (NZ)
            {
                piIsWrite();
                if (NC) { return; }
                piStep();
                if (NC) { return; }
            }
        }
        LDA #wSteps
        piBody();
        if (NC) { return; }
        LDA piSteps
        AND #0x0F
        if (Z) { CLC return; }
        CMP #1
        if (Z)
        {
            LDA piSteps
            AND #sNotUnit
            if (Z)
            {
                LDA piFlags
                ORA #fEq
                STA piFlags
            }
        }
        LDA piSteps
        AND #(sUp | sDn)
        CMP #(sUp | sDn)
        if (Z) { CLC return; }          // both ways
        LDX #0
        AND #sDn
        if (NZ) { LDX #fDown }
        LDA piFlags
        AND #fNe
        if (NZ)
        {
            // != only with p != end, the way of its step
            LDA piFlags
            AND #fEq
            if (Z) { CLC return; }
            TXA
            ORA piFlags
            STA piFlags
        }
        else
        {
            TXA
            EOR piFlags
            AND #fDown
            if (NZ) { CLC return; }     // the steps go the other way
        }

        // the array, then nothing writes v, a, the bound or the step
        LDA #wIndex
        piBody();
        LDA aNodeL
        ORA aNodeH
        if (Z) { CLC return; }
        LDA aNodeL
        STA ZP.IDXL
        LDA aNodeH
        STA ZP.IDXH
        piGlobal();
        LDA #wWrites
        piBody();
        LDA walkStop
        if (NZ) { CLC return; }
        LDA piFlags
        AND #(fCall | fGlobal)
        CMP #(fCall | fGlobal)
        if (Z) { CLC return; }          // a function it calls could change one
        LDA piFlags
        AND #fEq
        if (Z)
        {
            // in order: the first statement indexes a[v]; down only to a constant
            LDA piFlags
            AND #fAccess
            if (Z) { CLC return; }
            LDA piFlags
            AND #fDown
            if (NZ)
            {
                LDA bNodeL
                ORA bNodeH
                if (NZ) { CLC return; }
            }
        }
        SEC
    }

    // IDX = the condition of the loop in IDX (For or While; it may be 0)
    piCond()
    {
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            LDY #AST.iForExit
            AST.FollowIDX();
            return;
        }
        child();
    }

    // The bound in IDX: an int or char variable (bNode) or a constant 0..32767. C set if so.
    piBound()
    {
        nodeType();
        CMP #AST.NodeType.Identifier
        if (Z)
        {
            AST.PushIdx();
            findName();
            TAX
            AST.PopIdx();
            CPX #1
            if (Z)
            {
                piVarOf();
                if (NC) { return; }
                CMP #CType.Char
                if (NZ)
                {
                    CMP #CType.Int
                    if (NZ) { CLC return; }
                }
                LDA ZP.IDXL
                STA bNodeL
                LDA ZP.IDXH
                STA bNodeH
                piGlobal();
                SEC
                return;
            }
        }
        LDA #CType.Int
        simpleSource();
        if (NC) { return; }
        LDA srcKind
        CMP #Src.Imm
        if (NZ) { CLC return; }
        LDA srcValue2
        ORA srcValue3
        if (NZ) { CLC return; }
        LDA srcValue1
        if (MI) { CLC return; }
        SEC
    }

    // The expression in IDX names a variable the loop code can use (in zero page; while
    // planning, in the frame too): C set, IDX = its VarDecl and A = its CType.
    piVarOf()
    {
        nodeType();
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        findName();
        CMP #1
        if (NZ) { CLC return; }
        BIT piDepth
        if (PL)
        {
            LDY #AST.iVarScope
            LDA [ZP.IDX], Y
            CMP #AST.VarScope.Global
            if (NZ) { CLC return; }
        }
        varType();
        SEC
    }

    // The VarDecl in IDX is a C global: fGlobal. (A function's own zero page variables are at
    // its fnBase or above; while planning they are in the frame.) Preserves: IDX
    piGlobal()
    {
        LDY #AST.iVarScope
        LDA [ZP.IDX], Y
        CMP #AST.VarScope.Global
        if (NZ) { return; }
        BIT piDepth
        if (PL)
        {
            fnToIdy();
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            LDY #fnBase
            CMP [ZP.IDY], Y
            if (C) { return; }
        }
        LDA piFlags
        ORA #fGlobal
        STA piFlags
    }

    // Z set if IDX is the node at zero page X, X+1
    piSame()
    {
        LDA ZP.IDXL
        CMP 0x00, X
        if (NZ) { return; }
        LDA ZP.IDXH
        CMP 0x01, X
    }

    // Is the expression in IDX the variable vNode? C set if so. Munts: IDX
    piIsV()
    {
        piVarOf();
        if (NC) { return; }
        LDX #vNode
        piSame();
        if (Z) { SEC return; }
        CLC
    }

    // Is the expression in IDX an assignment to v or v++ / v--? C set if so. Preserves: IDX
    piIsWrite()
    {
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ)
        {
            CMP #AST.NodeType.PostfixOp
            if (NZ) { CLC return; }
        }
        pushChild();
        piIsV();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // The step in IDX (v++, v--, v = v + s, v = v - s): C set, A = sUp or sDn and gW = what s
    // is: 0 an int variable at gRight, 1 the constant srcValue0-1 (its size), 2 a char variable
    // at gRight (IDX = its VarDecl).
    piStepKind()
    {
        nodeType();
        CMP #AST.NodeType.PostfixOp
        if (Z)
        {
            LDA #1
            STA srcValue0
            STA gW
            STZ srcValue1
            LDY #AST.iPostfixOp
            LDA [ZP.IDX], Y
            CMP #AST.PostfixOpType.Increment
            if (Z) { LDA #sUp } else { LDA #sDn }
            SEC
            return;
        }
        second();    // v + s or v - s
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        LDX #sUp
        CMP #AST.BinOpType.Add
        if (NZ)
        {
            LDX #sDn
            CMP #AST.BinOpType.Sub
            if (NZ) { CLC return; }
        }
        PHX
        child();
        AST.PushIdx();
        piIsV();
        AST.PopIdx();
        if (NC) { PLA return; }
        next();                         // s
        AST.PushIdx();
        piVarOf();
        if (C)
        {
            PLX
            PLX
            LDX #0
            CMP #CType.Int
            if (NZ)
            {
                LDX #2
                CMP #CType.Char
                if (NZ) { PLA CLC return; }
            }
            STX gW
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            STA gRight
            PLA
            SEC
            return;
        }
        AST.PopIdx();
        LDA #CType.Int
        simpleSource();
        if (NC) { PLA return; }
        LDA srcKind
        CMP #Src.Imm
        if (NZ) { PLA CLC return; }
        LDA #1
        STA gW
        LDA srcValue1
        if (MI)
        {
            // a negative constant: its size, the other way
            LDA srcValue2
            AND srcValue3
            CMP #0xFF
            if (NZ) { PLA CLC return; }
            SEC
            LDA #0
            SBC srcValue0
            STA srcValue0
            LDA #0
            SBC srcValue1
            STA srcValue1
            if (MI) { PLA CLC return; }
            PLA
            EOR #(sUp | sDn)
            PHA
        }
        else
        {
            LDA srcValue2
            ORA srcValue3
            if (NZ) { PLA CLC return; }
        }
        LDA srcValue0
        ORA srcValue1
        if (Z) { PLA CLC return; }
        PLA
        SEC
    }

    // A step of v (IDX) while checking a loop: counted, its way and size noted. C clear if it
    // is not one the loop can take.
    piStep()
    {
        LDA piSteps
        AND #0x0F
        CMP #0x0F
        if (Z) { CLC return; }
        INC piSteps
        piStepKind();
        if (NC) { return; }
        ORA piSteps
        STA piSteps
        LDA gW
        CMP #1
        if (Z)
        {
            LDA srcValue1
            if (Z)
            {
                LDA srcValue0
                CMP #1
                if (Z) { SEC return; }
            }
        }
        else
        {
            // a variable: the loop's one step variable
            LDA sNodeL
            ORA sNodeH
            if (NZ)
            {
                LDX #sNode
                piSame();
                if (NZ) { CLC return; }
            }
            LDA ZP.IDXL
            STA sNodeL
            LDA ZP.IDXH
            STA sNodeH
            piGlobal();
        }
        LDA piSteps
        ORA #sNotUnit
        STA piSteps
        SEC
    }

    // The statements at the top of the loopNode's body, in walk mode A: steps of v (wSteps:
    // piStep; else passed over), the others walked (not for wSteps). wIndex: fAccess if the
    // first indexes a[v]. C clear if a step is not one the loop can take.
    piBody()
    {
        STA walkMode
        STZ walkStop
        LDA loopNodeL
        STA ZP.IDXL
        LDA loopNodeH
        STA ZP.IDXH
        nodeType();
        PHA
        child();
        PLA
        CMP #AST.NodeType.For
        if (NZ) { next(); }             // a while's: after its condition
        nodeType();
        CMP #AST.NodeType.CompoundStmt
        if (NZ)
        {
            piTop();
            if (NC) { return; }
            piAccess();
            return;
        }
        child();
        isNull();
        if (Z) { SEC return; }
        piTop();
        if (NC) { return; }
        piAccess();
        loop
        {
            next();
            isNull();
            if (Z) { SEC break; }
            piTop();
            if (NC) { break; }
        }
    }

    // after the first statement: fAccess if it indexed a[v] (wIndex). C set
    piAccess()
    {
        LDA walkMode
        CMP #wIndex
        if (Z)
        {
            LDA aNodeL
            ORA aNodeH
            if (NZ)
            {
                LDA piFlags
                ORA #fAccess
                STA piFlags
            }
        }
        SEC
    }

    // One statement at the top of the body (IDX). Preserves: IDX
    piTop()
    {
        AST.PushIdx();
        piTopTry();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }
    piTopTry()
    {
        nodeType();
        CMP #AST.NodeType.ExprStmt
        if (Z)
        {
            child();
            piIsWrite();
            if (C)
            {
                LDA walkMode
                CMP #wSteps
                if (Z) { piStep(); return; }
                SEC
                return;
            }
        }
        LDA walkMode
        CMP #wSteps
        if (NZ) { walk(); }
        SEC
    }

    // ---- walking the tree

    // Visits the node in IDX and what is under it (visit() decides), until walkStop.
    // Preserves: IDX
    walk()
    {
        AST.PushIdx();
        nodeType();
        CMP #AST.NodeType.VarDecl
        if (NZ)
        {
            visit();                    // C set: not what is under it
            if (NC) { walkUnder(); }
        }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Walks what is under the node in IDX: a for's init, condition and next, then its children.
    walkUnder()
    {
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            LDY #AST.iForInit
            walkField();
            LDY #AST.iForExit
            walkField();
            LDY #AST.iForNext
            walkField();
        }
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            LDA walkStop
            if (NZ) { break; }
            walk();
            next();
        }
    }

    // Walks the node that byte Y of IDX points to. Preserves: IDX
    walkField()
    {
        AST.PushIdx();
        followNull();
        if (NZ) { walk(); }
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // The node in IDX, for walkMode. C set: not what is under it.
    visit()
    {
        LDA walkMode
        switch (A)
        {
            case wIndex:  { visitIndex(); }
            case wWrites: { visitWrites(); }
            case wReads:  { visitReads(); }
            case wLive:   { visitLive(); }
            case wPlan:   { visitPlan(); }
            case wYSafe:  { visitYSafe(); }
            case wFind:   { visitFind(); }
            default:      { visitSave(); }
        }
    }

    // the array (aNode: the first a in a[v]); calls to the program's functions (fCall)
    visitIndex()
    {
        nodeType();
        CMP #AST.NodeType.CallExpr
        if (Z)
        {
            AST.PushIdx();
            childName();
            builtinId();
            CMP #Builtin.None
            if (Z)
            {
                LDA piFlags
                ORA #fCall
                STA piFlags
            }
            AST.PopIdx();
            CLC
            return;
        }
        piDeref();
        if (NC) { return; }
        LDA aNodeL
        ORA aNodeH
        if (Z)
        {
            LDA xNodeL
            STA aNodeL
            LDA xNodeH
            STA aNodeH
        }
        SEC
    }

    // a write to v, a, the bound or the step: walkStop
    visitWrites()
    {
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ)
        {
            CMP #AST.NodeType.PostfixOp
            if (NZ) { CLC return; }
        }
        pushChild();
        piVarOf();
        if (C)
        {
            LDX #vNode
            piSame();
            if (NZ)
            {
                LDX #aNode
                piSame();
                if (NZ)
                {
                    LDX #bNode
                    piSame();
                    if (NZ)
                    {
                        LDX #sNode
                        piSame();
                    }
                }
            }
            if (Z) { INC walkStop }
        }
        AST.PopIdx();
        CLC
    }

    // a read of v, other than in aNode[v]: walkStop
    visitReads()
    {
        piDeref();
        if (C)
        {
            LDA xNodeL
            CMP aNodeL
            if (Z)
            {
                LDA xNodeH
                CMP aNodeH
                if (Z) { SEC return; }
            }
            CLC
            return;
        }
        nodeType();
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        piIsV();
        if (C) { INC walkStop }
        SEC
    }

    // a read of v outside the loop (loopNode) that is not after a for that sets it first: walkStop
    visitLive()
    {
        LDX #loopNode
        piSame();
        if (Z) { SEC return; }
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            AST.PushIdx();
            LDY #AST.iForInit
            AST.FollowIDX();
            piSetsV();
            AST.PopIdx();
            if (NC) { return; }
            // passed over if the loop is not in it
            LDA #wFind
            STA walkMode
            AST.PushIdx();
            walkUnder();
            AST.PopIdx();
            LDA #wLive
            STA walkMode
            LDA walkStop
            STZ walkStop
            CMP #1
            if (C) { CLC return; }      // it holds the loop: its reads are after it
            SEC
            return;
        }
        CMP #AST.NodeType.Assign
        if (Z)
        {
            // v = e: only e reads
            pushChild();
            piIsV();
            AST.PopIdx();
            if (NC) { return; }
            second();
            walk();
            SEC
            return;
        }
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        piIsV();
        if (C) { INC walkStop }
        SEC
    }

    // the loop (loopNode): walkStop
    visitFind()
    {
        LDX #loopNode
        piSame();
        if (Z) { INC walkStop }
        CLC
    }

    // what would use Y: calls (the program's, the runtime's: * / %, floats), p[i] with i a char
    // or a constant: walkStop
    visitYSafe()
    {
        nodeType();
        CMP #AST.NodeType.CallExpr
        if (Z) { INC walkStop SEC return; }
        CMP #AST.NodeType.FloatLit
        if (Z) { INC walkStop SEC return; }
        CMP #AST.NodeType.BinOp
        if (Z)
        {
            LDY #AST.iBinOp
            LDA [ZP.IDX], Y
            CMP #AST.BinOpType.Shl
            if (C)
            {
                CMP #AST.BinOpType.Mod+1
                if (NC) { INC walkStop SEC return; }
            }
            CLC
            return;
        }
        CMP #AST.NodeType.Identifier
        if (Z)
        {
            piVarOf();
            if (C)
            {
                CMP #CType.Float
                if (Z) { INC walkStop }
            }
            SEC
            return;
        }
        piDeref();
        if (NC) { return; }
        LDA xNodeL
        CMP aNodeL
        if (Z)
        {
            LDA xNodeH
            CMP aNodeH
            if (Z) { SEC return; }      // this loop's a[v]
        }
        // LDY i?
        LDA vNodeL
        PHA
        LDA vNodeH
        PHA
        child();
        indexForm();
        PLA
        STA vNodeH
        PLA
        STA vNodeL
        if (C)
        {
            LDA iKind
            CMP #(Src.Next + 1)
            if (C) { INC walkStop }     // not Top or Next: LDY
        }
        SEC
    }

    // pointer loops in pointer loops: planMax
    visitPlan()
    {
        nodeType();
        CMP #AST.NodeType.For
        if (NZ)
        {
            CMP #AST.NodeType.While
            if (NZ) { CLC return; }
        }
        piCheck();
        LDA #wPlan
        STA walkMode
        STZ walkStop
        if (NC) { return; }
        INC planDepth
        LDA planDepth
        CMP planMax
        if (C) { STA planMax }
        walkUnder();
        DEC planDepth
        SEC
    }

    // Is the expression in IDX (or 0) v = a constant or another variable? C set if so.
    piSetsV()
    {
        isNull();
        if (Z) { CLC return; }
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ) { CLC return; }
        child();
        AST.PushIdx();
        piIsV();
        AST.PopIdx();
        if (NC) { return; }
        next();
        nodeType();
        CMP #AST.NodeType.IntLit
        if (Z) { SEC return; }
        CMP #AST.NodeType.CharLit
        if (Z) { SEC return; }
        CMP #AST.NodeType.Identifier
        if (NZ) { CLC return; }
        piIsV();
        if (C) { CLC return; }
        SEC
    }

    // Is IDX *(a + v)? C set and xNode = a. Preserves: IDX
    piDeref()
    {
        nodeType();
        CMP #AST.NodeType.UnaryOp
        if (NZ) { CLC return; }
        LDY #AST.iUnaryOp
        LDA [ZP.IDX], Y
        CMP #AST.UnaryOpType.Dereference
        if (NZ) { CLC return; }
        pushChild();
        piAddForm();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Is IDX a + v, a a char* variable? C set and xNode = a. Preserves: IDX
    piAddForm()
    {
        AST.PushIdx();
        piAddTry();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }
    piAddTry()
    {
        nodeType();
        CMP #AST.NodeType.BinOp
        if (NZ) { CLC return; }
        LDY #AST.iBinOp
        LDA [ZP.IDX], Y
        CMP #AST.BinOpType.Add
        if (NZ) { CLC return; }
        child();
        AST.PushIdx();
        next();
        piIsV();
        AST.PopIdx();
        if (NC) { return; }
        piVarOf();
        if (NC) { return; }
        CMP #CType.Ptr
        if (NZ) { CLC return; }
        LDA ZP.IDXL
        STA xNodeL
        LDA ZP.IDXH
        STA xNodeH
        SEC
    }

    // ---- planning

    // The Function node in IDX: fnPiNeed = 4 bytes for each level of pointer loops in it.
    // Preserves: IDX
    piPlanFn()
    {
        LDA ZP.IDXL
        STA functionNodeL
        PHA
        LDA ZP.IDXH
        STA functionNodeH
        PHA
        STZ planDepth
        STZ planMax
        STZ walkStop
        LDA #wPlan
        STA walkMode
        bodyOf();
        walk();
        AST.PopIdx();
        LDA planMax
        CMP #(maxLevels + 1)
        if (C) { LDA #maxLevels }
        ASL A
        ASL A
        if (NZ) { INC A }               // and the Y loop's byte (piYAdjust)
        LDY #fnPiNeed
        STA [ZP.IDX], Y
        STZ functionNodeL
        STZ functionNodeH
    }

    // ---- writing

    // Writes the instruction X with the zero page operand A
    opZp()
    {
        PHA
        mnem();
        PLA
        AsmOut.Byte();
        AsmOut.NewLine();
    }

    // Writes the instruction X with the operand #A
    opImm()
    {
        PHA
        mnem();
        LDA #'#'
        AsmOut.Char();
        PLA
        AsmOut.Byte();
        AsmOut.NewLine();
    }

    // Writes the branch X to the label A
    opLabel()
    {
        PHA
        mnem();
        PLA
        labelName();
        AsmOut.NewLine();
    }

    // Writes "Lnn" for A
    labelName()
    {
        PHA
        LDA #'L'
        AsmOut.Char();
        PLA
        AsmOut.Hex();
    }

    // Writes the label A: "Lnn:"
    labelLine()
    {
        labelName();
        LDA #':'
        charLine();
    }

    // gK (CLC or SEC), then gTemp = gLeft gOp the right side, 16 bits: gW 0 the variable at
    // gRight, 1 #srcValue0-1, 2 the char variable at gRight
    ar16()
    {
        LDX gK
        opLine();
        ar16Bytes();
    }
    ar16Bytes()
    {
        LDA #0
        ar16Byte();
        LDA #1
        ar16Byte();
    }
    ar16Byte()
    {
        PHA
        CLC
        ADC gLeft
        ldaZp();
        PLA
        ar16Rest();
    }
    ar16Rest()
    {
        PHA
        LDX gW
        CPX #1
        if (Z)
        {
            TAX
            LDA srcValue0, X
            LDX gOp
            opImm();
        }
        else
        {
            CPX #2
            if (Z)
            {
                CMP #0
                if (NZ)
                {
                    LDA #0
                    LDX gOp
                    opImm();
                }
                else
                {
                    LDA gRight
                    LDX gOp
                    opZp();
                }
            }
            else
            {
                CLC
                ADC gRight
                LDX gOp
                opZp();
            }
        }
        PLA
        CLC
        ADC gTemp
        staZp();
    }

    // vNode = level X's variable. Preserves: X
    piVNode()
    {
        LDA piRec+rVNodeL, X
        STA vNodeL
        LDA piRec+rVNodeH, X
        STA vNodeH
    }

    // IDX = level piCur's loop
    piNode()
    {
        LDX piCur
        LDA piRec+rNodeL, X
        STA ZP.IDXL
        LDA piRec+rNodeH, X
        STA ZP.IDXH
    }

    // v = p - a for level X; it holds it now
    piMaterialize()
    {
        LDA bitMasks, X
        ORA piValid
        STA piValid
        LDA piRec+rFlags, X
        AND #fY
        if (NZ)
        {
            // a Y loop (piYAdjust): v = Y + q, q the end's low byte and the Y byte's high
            STX piCur
            LDX #Op.Clc
            opLine();
            LDX #Op.Tya
            opLine();
            LDX #Op.Adc
            LDA #2
            piSlotOp();
            LDA #0
            piVSta();
            LDA #1
            piLda();
            LDX #Op.Adc
            LDA piRec+rYb
            opZp();
            LDA #1
            piVSta();
            return;
        }
        LDA piRec+rSlot, X
        STA gLeft
        LDA piRec+rA, X
        STA gRight
        LDA piRec+rV, X
        STA gTemp
        STZ gW
        LDA #Op.Sec
        STA gK
        LDA #Op.Sbc
        STA gOp
        ar16();
    }

    // STA v + A (level piCur)
    piVSta()
    {
        LDY piCur
        CLC
        ADC piRec+rV, Y
        staZp();
    }

    // A Y loop (level piCur), gRight = where p = a + v is (p, or a): the base moves so that its page ends at the end.
    // p's low byte becomes the end's, p's high byte and Y the rest of p - that ([p], Y is still
    // a[v]), so the loop ends where Y wraps to 0 on the end's page; the end's low byte becomes
    // q = it - a's low byte and the Y byte -(a's high byte + q's borrow), so v = Y + q.
    piYAdjust()
    {
        secLine();
        LDA gRight
        ldaZp();
        LDX #Op.Sbc
        LDA #2
        piSlotOp();
        LDA #(tTay % 256)
        LDY #(tTay / 256)
        line();
        LDX #Op.Lda
        LDA gRight
        INC A
        opZp();
        LDX #Op.Sbc
        LDA #0
        opImm();
        LDA #1
        piSta();
        LDA #2
        piLda();
        LDA #0
        piSta();
        secLine();
        LDY piCur
        LDA piRec+rA, Y
        LDX #Op.Sbc
        opZp();
        LDA #2
        piSta();
        LDA #0
        ldaImm();
        LDY piCur
        LDA piRec+rA, Y
        INC A
        LDX #Op.Sbc
        opZp();
        // the function's last pointer loop byte (piPlanFn)
        LDY #fnPiBase
        LDA [ZP.IDY], Y
        LDY #fnPiNeed
        CLC
        ADC [ZP.IDY], Y
        DEC A
        STA piRec+rYb
        staZp();
    }

    // ---- the loop

    // The loop in IDX (For or While) as a pointer loop, if it can be one.
    // C set if it was written.
    piTry()
    {
        fnToIdy();
        LDY #fnBase
        LDA [ZP.IDY], Y
        if (Z) { CLC return; }          // in the frame
        LDA piDepth
        ASL A
        ASL A
        INC A                           // (and the Y loop's byte)
        LDY #fnPiNeed
        CMP [ZP.IDY], Y
        if (C) { CLC return; }          // no room
        piCheck();
        if (NC) { return; }
        genPiLoop();
        SEC
    }

    // The loop in IDX, piCheck's: its record (level piDepth), the test before it (or the for's
    // init), the end and p, Lnn: the body, the for's next, the test at the bottom, Lnn+1: v if
    // code after it may read it.
    genPiLoop()
    {
        LDA piValid
        PHA
        LDX piDepth
        STX piCur
        LDA ZP.IDXL
        STA piRec+rNodeL, X
        STA loopNodeL
        LDA ZP.IDXH
        STA piRec+rNodeH, X
        STA loopNodeH
        LDA piFlags
        STA piRec+rFlags, X
        LDA vNodeL
        STA piRec+rVNodeL, X
        STA ZP.IDXL
        LDA vNodeH
        STA piRec+rVNodeH, X
        STA ZP.IDXH
        LDY #AST.iOffset
        LDA [ZP.IDX], Y
        STA piRec+rV, X
        LDA aNodeL
        STA piRec+rANodeL, X
        STA ZP.IDXL
        LDA aNodeH
        STA piRec+rANodeH, X
        STA ZP.IDXH
        LDA [ZP.IDX], Y
        STA piRec+rA, X
        fnToIdy();
        TXA
        ASL A
        ASL A
        LDY #fnPiBase
        CLC
        ADC [ZP.IDY], Y
        STA piRec+rSlot, X
        PHX
        newLabels();
        PLX
        STA piRec+rLabel, X
        LDA loopDepth
        INC A
        STA piRec+rDepth, X
        LDA bitMasks, X
        EOR #0xFF
        AND piValid
        STA piValid

        // Y for p's low byte: up by 1 tested with !=, in no other such loop, nothing using Y
        LDA piFlags
        AND #(fEq | fDown)
        CMP #fEq
        if (Z)
        {
            LDX piDepth
            loop
            {
                DEX
                if (MI) { SEC break; }
                LDA piRec+rFlags, X
                AND #fY
                if (NZ) { CLC break; }
            }
            if (C)
            {
                piNode();
                LDA #wYSafe
                STA walkMode
                STZ walkStop
                walk();
                LDA walkStop
                if (Z)
                {
                    LDX piCur
                    LDA piRec+rFlags, X
                    ORA #fY
                    STA piRec+rFlags, X
                }
            }
        }

        // may code after it read v? (rPre bit 1)
        piLive();
        LDA #0
        ROL A
        ASL A
        LDX piCur
        STA piRec+rPre, X
        STZ walkStop

        // a for's start that meets the condition (rPre bit 7): its init only if v is read
        // after; else the init and the test before it (rPre bit 0)
        piNode();
        piFold();
        if (C)
        {
            LDX piCur
            LDA piRec+rPre, X
            ORA #0x80
            STA piRec+rPre, X
            AND #2
            if (NZ) { piInit(); }
        }
        else
        {
            piInit();
            piNode();
            piCond();
            genCond();
            openIf();
            LDX piCur
            LDA piRec+rPre, X
            ORA #1
            STA piRec+rPre, X
        }
        LDX piDepth
        STX piCur
        piNode();
        piSetup();
        INC piDepth

        // Lnn: the body, the for's next, the test
        piNode();
        nodeType();
        LDX #0
        CMP #AST.NodeType.For
        if (Z) { INX }
        TXA
        loopKind();
        openBlock();
        STZ piCarry
        LDX piCur
        LDA piRec+rFlags, X
        AND #fEq
        if (Z)
        {
            // in order: C as a step's CLC (up) or SEC (down) leaves it, so a step that
            // nothing touching C comes before needs neither (piStepOf)
            LDA piRec+rFlags, X
            LDX #Op.Clc
            AND #fDown
            if (NZ) { LDX #Op.Sec }
            opLine();
            LDX piCur
            INX
            STX piCarry
        }
        LDX piCur
        LDA piRec+rLabel, X
        labelLine();
        STZ AsmOut.Touched
        piNode();
        nodeType();
        PHA
        child();
        PLA
        CMP #AST.NodeType.For
        if (NZ) { next(); }
        genStatement();
        LDX piDepth
        DEX
        STX piCur
        piNode();
        nodeType();
        CMP #AST.NodeType.For
        if (Z)
        {
            LDY #AST.iForNext
            followNull();
            if (NZ)
            {
                STZ piArmed
                INC piRec+rFuse
                genEffect();
            }
        }
        piBottom();
        STZ piRec+rFuse
        exitLoop();
        DEC piDepth
        LDX piDepth
        STX piCur
        LDA piRec+rLabel, X
        INC A
        labelLine();                    // where break and a step that carries go

        // v, if code after the loop may read it
        LDX piCur
        LDA piRec+rPre, X
        AND #2
        if (NZ) { piMaterialize(); }
        LDX piCur
        LDA piRec+rPre, X
        AND #1
        if (NZ) { closeBlock(); }
        PLA
        STA piValid
    }

    // A for's init (level piCur), if it has one
    piInit()
    {
        piNode();
        nodeType();
        CMP #AST.NodeType.For
        if (NZ) { return; }
        LDY #AST.iForInit
        followNull();
        if (NZ) { genEffect(); }
    }

    // A for (IDX) whose init sets v to a constant that meets the condition (a constant bound)
    // needs no test before the loop: C set.
    piFold()
    {
        nodeType();
        CMP #AST.NodeType.For
        if (NZ) { CLC return; }
        LDA bNodeL
        ORA bNodeH
        if (NZ) { CLC return; }
        AST.PushIdx();
        LDY #AST.iForInit
        AST.FollowIDX();
        piSetsConst();
        AST.PopIdx();
        if (NC) { return; }
        LDA srcValue1
        PHA
        LDA srcValue0
        PHA
        piCond();
        second();
        LDA #CType.Int
        simpleSource();                 // the bound
        PLA
        STA gTemp
        PLA
        STA gTemp2                      // the start
        LDX #0
        LDA gTemp
        CMP srcValue0
        LDA gTemp2
        SBC srcValue1
        BVC +2
        EOR #0x80
        if (MI) { INX }                 // start < bound
        LDY #0
        LDA gTemp
        CMP srcValue0
        if (Z)
        {
            LDA gTemp2
            CMP srcValue1
            if (Z) { INY }              // start == bound
        }
        LDA piFlags
        AND #fNe
        if (NZ)
        {
            TYA
            EOR #1
            LSR A
            return;
        }
        STX gTemp
        STY gTemp2
        LDA piFlags
        LSR A                           // C = strict
        AND #1                          // down
        ADC #0
        CMP #1
        if (Z) { LDA gTemp } else { LDA gTemp ORA gTemp2 }
        TAX                             // < (<= for > >=)
        LDA piFlags
        AND #fDown
        if (NZ)
        {
            TXA
            EOR #1
            TAX
        }
        TXA
        LSR A
    }

    // The for init in IDX (or 0) is v = a constant: C set, srcValue0-1 = it.
    piSetsConst()
    {
        isNull();
        if (Z) { CLC return; }
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ) { CLC return; }
        child();
        AST.PushIdx();
        piIsV();
        AST.PopIdx();
        if (NC) { return; }
        next();
        LDA #CType.Int
        simpleSource();
        if (NC) { return; }
        LDA srcKind
        CMP #Src.Imm
        if (NZ) { CLC return; }
        SEC
    }

    // The end = a + the bound (+ 1 for <= and - 1 for >= tested with !=; in order upwards
    // 0xFFFF if it passed it), then p = a + v: level piCur, IDX = its loop.
    piSetup()
    {
        piCond();
        second();    // the bound
        piVarOf();
        if (C)
        {
            LDX #0
            CMP #CType.Char
            if (Z) { LDX #2 }
            STX gW
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            STA gRight
        }
        else
        {
            LDA #CType.Int
            simpleSource();
            LDA #1
            STA gW
        }
        LDA #Op.Clc
        STA gK
        STZ piTmp
        LDX piCur
        LDA piRec+rFlags, X
        AND #(fEq | fStrict | fNe)
        CMP #fEq
        if (Z)
        {
            LDA piRec+rFlags, X
            AND #fDown
            if (Z)
            {
                // <= tested with !=: + 1
                LDA gW
                CMP #1
                if (Z)
                {
                    INC srcValue0
                    if (Z) { INC srcValue1 }
                }
                else
                {
                    LDA #Op.Sec
                    STA gK
                }
            }
            else
            {
                // >=: - 1
                LDA gW
                CMP #1
                if (Z)
                {
                    LDA srcValue0
                    if (Z) { DEC srcValue1 }
                    DEC srcValue0
                }
                else
                {
                    INC piTmp
                }
            }
        }
        LDA piRec+rA, X
        STA gLeft
        LDA piRec+rSlot, X
        INC A
        INC A
        STA gTemp
        LDA #Op.Adc
        STA gOp
        ar16();
        LDA piTmp
        if (NZ)
        {
            LDA #2
            piLda();
            ifZ();
            LDA #3
            piDec();
            closeBlock();
            LDA #2
            piDec();
        }
        LDX piCur
        LDA piRec+rFlags, X
        AND #(fEq | fDown)
        if (Z)
        {
            // past 0xFFFF (a bound that is not negative): 0xFFFF
            LDA #Cond.IsC
            openIf();
            LDA gW
            if (Z)
            {
                LDX #Op.Lda
                LDA gRight
                INC A
                opZp();
                LDA #Cond.IsPL
                openIf();
            }
            LDA #0xFF
            ldaImm();
            LDA #2
            piSta();
            LDA #3
            piSta();
            LDA gW
            if (Z) { closeBlock(); }
            closeBlock();
        }
        // p = a + v, or a + the for's start
        LDX piCur
        LDA piRec+rA, X
        STA gLeft
        LDA piRec+rV, X
        STA gRight
        LDA piRec+rSlot, X
        STA gTemp
        STZ gW
        LDA #Op.Clc
        STA gK
        LDA piRec+rPre, X
        if (MI)
        {
            piVNode();
            piNode();
            LDY #AST.iForInit
            AST.FollowIDX();
            piSetsConst();
            LDA srcValue0
            ORA srcValue1
            if (Z)
            {
                // a + 0: p = a
                piYFlag();
                if (NZ)
                {
                    LDA gLeft
                    STA gRight
                    piYSetup();
                    return;
                }
                LDA gLeft
                ldaZp();
                LDA gTemp
                staZp();
                LDX #Op.Lda
                LDA gLeft
                INC A
                opZp();
                LDX #Op.Sta
                LDA gTemp
                INC A
                opZp();
                return;
            }
            LDA #1
            STA gW
        }
        ar16();
        piYFlag();
        if (NZ)
        {
            LDA gTemp
            STA gRight
            piYSetup();
        }
    }
    piYSetup()
    {
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        fnToIdy();
        piYAdjust();
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
    }

    // Z clear if level piCur keeps p's low byte in Y
    piYFlag()
    {
        LDX piCur
        LDA piRec+rFlags, X
        AND #fY
    }

    // C set if the innermost loop is a pointer loop (piCur)
    piInnermost()
    {
        LDX piDepth
        if (Z) { CLC return; }
        DEX
        STX piCur
        LDA piRec+rDepth, X
        CMP loopDepth
        if (Z) { SEC return; }
        CLC
    }

    // The test at the bottom of the innermost pointer loop
    piBottom()
    {
        LDX piDepth
        DEX
        STX piCur
        LDA piRec+rFlags, X
        AND #fY
        if (NZ)
        {
            // a Y loop (piYAdjust): on until Y wraps, then the page after it, until the end's
            LDA piRec+rFuse
            CMP #2
            if (NZ)
            {
                LDX #Op.Tya                 // the step was written in full
                opLine();
            }
            piEqBne();
            LDA piRec+rFuse
            CMP #2
            if (Z)
            {
                LDX #Op.Inc                 // INY then BNE: its carry into p's high byte
                LDA #1
                piSlotOp();
            }
            LDA #1
            piEqByte();
            return;
        }
        LDA piRec+rFlags, X
        AND #fEq
        if (NZ)
        {
            // p != end
            LDA #0
            piEqByte();
            LDA #1
            piEqByte();
        }
        else
        {
            // in order, the high bytes first (A holds p's after a step written last):
            // up BCC Lnn, BNE Lnn+1, LDA p, CMP end, BCC Lnn, (<=) BNE Lnn+1, CLC, BCC Lnn;
            // down BCC Lnn+1, BNE Lnn, LDA p, CMP end, (>) BEQ Lnn+1, BCS Lnn
            LDX piArmed
            DEX
            CPX piCur
            if (NZ)
            {
                LDA #1
                piLda();
            }
            LDX #Op.Cmp
            LDA #3
            piSlotOp();
            LDY piCur
            LDA piRec+rFlags, Y
            AND #fDown
            LSR A
            STA piTmp                   // 1: down
            LDX #Op.Bcc
            piBr();
            LDA piTmp
            EOR #1
            LDX #Op.Bne
            piBr();
            LDA #0
            piLda();
            LDX #Op.Cmp
            LDA #2
            piSlotOp();
            LDY piCur
            LDA piRec+rFlags, Y
            AND #fStrict
            LDX piTmp
            if (NZ)
            {
                // down: (>) BEQ Lnn+1, BCS Lnn
                TAX
                if (NZ)
                {
                    LDX #Op.Beq
                    piExit();
                }
                LDX #Op.Bcs
                LDA #0
                piBr();
                return;
            }
            // up: BCC Lnn; <= then BNE Lnn+1, CLC, BCC Lnn (C clear at the top)
            PHA
            LDX #Op.Bcc
            LDA #0
            piBr();
            PLA
            if (Z)
            {
                LDX #Op.Bne
                piExit();
                LDX #Op.Clc
                opLine();
                LDX #Op.Bcc
                LDA #0
                piBr();
            }
        }
    }
    // LDA p+A, CMP end+A, BNE Lnn (CPY end for the low byte in Y)
    piEqByte()
    {
        LDX piCur
        CLC
        ADC piRec+rSlot, X
        STA gTemp
        LDA gTemp
        ldaZp();
        LDA gTemp
        INC A
        INC A
        LDX #Op.Cmp
        opZp();
        piEqBne();
    }
    piEqBne()
    {
        LDX #Op.Bne
        LDA #0
        piBr();
    }

    // The expression in IDX steps a pointer loop's variable? Writes the step of p: C set.
    piStepOf()
    {
        nodeType();
        CMP #AST.NodeType.Assign
        if (NZ)
        {
            CMP #AST.NodeType.PostfixOp
            if (NZ) { CLC return; }
        }
        LDX piDepth
        loop
        {
            DEX
            if (MI) { CLC return; }
            STX piCur
            piVNode();
            piIsWrite();
            if (C) { break; }
            LDX piCur
        }
        piStepKind();
        STA piTmp                       // its way
        LDX piCur
        LDA bitMasks, X
        EOR #0xFF
        AND piValid
        STA piValid
        LDA piRec+rSlot, X
        STA gTemp
        STA gLeft
        LDA piRec+rFlags, X
        AND #fEq
        STA gK                          // 0: in order (a carry ends the loop)
        LDA gW
        CMP #1
        if (Z)
        {
            LDA srcValue1
            if (Z)
            {
                LDA srcValue0
                CMP #1
                if (Z)
                {
                    piUnitStep();
                    SEC
                    return;
                }
            }
        }
        LDA piTmp
        CMP #sUp
        if (Z)
        {
            LDA #Op.Clc
            STA gK
            LDA #Op.Adc
            LDX #Op.Bcs
        }
        else
        {
            LDA #Op.Sec
            STA gK
            LDA #Op.Sbc
            LDX #Op.Bcc
        }
        STA gOp
        PHX
        LDX piCur
        INX
        CPX piCarry                 // (piCheck: every step goes the loop's way)
        if (Z) { LDA AsmOut.Touched }
        if (Z) { ar16Bytes(); } else { ar16(); }
        PLX
        piExit();
        LDX piCur
        INX
        STX piArmed
        SEC
    }

    // p + 1 or p - 1 (piTmp the way, level piCur; gK 0: a carry ends the loop)
    piUnitStep()
    {
        LDA piTmp
        CMP #sUp
        if (Z)
        {
            LDX piCur
            LDA piRec+rFlags, X
            AND #fY
            if (NZ)
            {
                LDX #Op.Iny
                opLine();
                LDA piRec+rFuse
                if (NZ)
                {
                    LDA piCur
                    INC A
                    CMP piDepth
                    if (Z)                  // the loop's own next, last before its test
                    {
                        INC piRec+rFuse
                        return;
                    }
                }
            }
            else
            {
                LDX #Op.Inc
                LDA #0
                piSlotOp();
            }
            ifZ();
            LDX #Op.Inc
            LDA #1
            piSlotOp();
            LDA gK
            if (Z)
            {
                LDX #Op.Beq
                piExit();
            }
            closeBlock();
            return;
        }
        LDA #0
        piLda();
        ifZ();
        LDA gK
        if (Z)
        {
            LDA #1
            piLda();
            LDX #Op.Beq
            piExit();
        }
        LDA #1
        piDec();
        closeBlock();
        LDA #0
        piDec();
    }

    // Writes LDA p + A (level piCur)
    piLda()
    {
        LDX #Op.Lda
        piSlotOp();
    }
    // Writes the instruction X with level piCur's p + A (0..3: 2 and 3 are the end's)
    piSlotOp()
    {
        LDY piCur
        CLC
        ADC piRec+rSlot, Y
        opZp();
    }

    // The branch X to the place after level piCur's loop (Lnn+1)
    piExit()
    {
        LDA #1
        piBr();
    }
    // The branch X to level piCur's Lnn + A (A 0: its top, 1: the place after it)
    piBr()
    {
        LDY piCur
        CLC
        ADC piRec+rLabel, Y
        opLabel();
    }

    // The address in IDX is a[v] of a pointer loop: C set, pOffset = p, iKind = Src.Top.
    // Preserves: IDX
    piIndexForm()
    {
        LDX piDepth
        loop
        {
            DEX
            if (MI) { CLC return; }
            STX piCur
            piVNode();
            piAddForm();
            if (C)
            {
                LDX piCur
                LDA xNodeL
                CMP piRec+rANodeL, X
                if (Z)
                {
                    LDA xNodeH
                    CMP piRec+rANodeH, X
                    if (Z)
                    {
                        LDA piRec+rSlot, X
                        STA pOffset
                        LDA piRec+rFlags, X
                        AND #fY
                        if (Z) { LDA #Src.Top } else { LDA #Src.Next }
                        STA iKind       // [p] or [p], Y
                        SEC
                        return;
                    }
                }
            }
            LDX piCur
        }
    }

    // Before the statement in IDX: v = p - a for each pointer loop whose v it reads and that
    // does not hold it. Preserves: IDX
    piBefore()
    {
        LDA piDepth
        if (Z) { return; }
        LDX #0
        loop
        {
            STX piCur
            LDA piValid
            AND bitMasks, X
            if (Z)
            {
                piVNode();
                LDA piRec+rANodeL, X
                STA aNodeL
                LDA piRec+rANodeH, X
                STA aNodeH
                piReads();
                if (C)
                {
                    LDX piCur
                    piMaterialize();
                }
            }
            LDX piCur
            INX
            CPX piDepth
            if (Z) { break; }
        }
    }

    // Does the statement in IDX read vNode (other than in aNode[v], and not as its step)?
    // C set if so. Preserves: IDX
    piReads()
    {
        AST.PushIdx();
        LDA #wReads
        STA walkMode
        STZ walkStop
        nodeType();
        switch (A)
        {
            case AST.NodeType.ExprStmt:
            {
                child();
                piIsWrite();
                if (NC) { walk(); }
            }
            case AST.NodeType.If:
            {
                child();
                walk();                 // its condition
            }
            case AST.NodeType.Return:
            {
                child();
                isNull();
                if (NZ) { walk(); }
            }
            case AST.NodeType.While:
            {
                walk();
            }
            case AST.NodeType.For:
            {
                walk();
            }
        }
        AST.PopIdx();
        LDA walkStop
        CMP #1
    }

    // May code after the loop (loopNode) read vNode? C set if so.
    piLive()
    {
        AST.FnToIdx();
        bodyOf();
        LDA #wLive
        STA walkMode
        STZ walkStop
        walk();
        LDA walkStop
        CMP #1
    }

    // ---------------------------------------------------------------- functions

    // The Function node in IDX
    genFunction()
    {
        LDY #fnIndex
        LDA [ZP.IDX], Y
        Tree.Body();                // its body in memory (a batch)
        LDY #fnBase
        LDA [ZP.IDX], Y
        STA pBase
        placeFunction();            // its variables where planFrames put them
        STZ pBase
        LDA ZP.IDXL
        STA functionNodeL
        LDA ZP.IDXH
        STA functionNodeH
        LDY #AST.iReturnType
        LDA [ZP.IDX], Y
        tokenType();
        STA retType
        STZ loopKinds
        STZ loopDepth
        STZ piDepth
        STZ piValid

        // the frame (planFrames placed the variables)
        STZ frameLocals
        STZ frameAll
        LDA #0xFF
        STA tailLabel
        STZ tailDone
        LDY #fnBase
        LDA [ZP.IDX], Y
        if (Z)
        {
            if (BBR7, mainArgs)     // not main: a tail call jumps to a label after its Enter
            {
                newLabels();
                STA tailLabel
            }
            LDY #fnLocals
            LDA [ZP.IDX], Y
            STA frameLocals
            LDY #fnSize
            LDA [ZP.IDX], Y
            STA frameAll
        }
        else
        {
            // in zero page and recursive: a tail call jumps to a label at its start
            LDY #fnIndex
            LDA [ZP.IDX], Y
            PHA
            reachRow();
            PLA
            testBit();
            if (NZ)
            {
                newLabels();
                STA tailLabel
            }
        }
        bodyOf();
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA                         // the body

        // cname()
        AST.FnToIdx();
        childName();
        cName();
        LDA #'('
        AsmOut.Char();
        LDA #')'
        charLine();
        openBlock();
        if (BBS7, mainArgs)         // main: the stack cbreak() returns with, and cbreak() the break handler
        {
            LDA #(tSaveSP % 256)
            LDY #(tSaveSP / 256)
            line();
        }
        LDA frameLocals
        if (NZ) { enter(); }
        LDA tailLabel
        CMP #0xFF
        if (NZ)
        {
            LDX frameAll
            if (Z)
            {
                // recursive in zero page: room on the 6502 stack for another level?
                PHA
                LDA #(tStackCheck % 256)
                LDY #(tStackCheck / 256)
                line();
                PLA
            }
            labelLine();
        }
        // the last statement (a call there may be a tail call)
        AST.PeekIdx();
        child();
        STZ tailEndH
        loop
        {
            isNull();
            if (Z) { break; }
            LDA ZP.IDXL
            STA tailEndL
            LDA ZP.IDXH
            STA tailEndH
            next();
        }
        AST.PopIdx();
        genStatement();
        // the end: unless the last statement returned or was a tail call
        LDA tailEndL
        STA ZP.IDXL
        LDA tailEndH
        STA ZP.IDXH
        if (NZ) { nodeType(); }
        CMP #AST.NodeType.Return
        if (NZ)
        {
            LDA tailDone
            if (PL) { leave(); }
        }
        closeBlock();
        writeStrings();
        AsmOut.NewLine();
    }

    // IDX = the body (CompoundStmt) of the Function node in IDX
    bodyOf()
    {
        child();
        loop
        {
            next();
            nodeType();
            CMP #AST.NodeType.CompoundStmt
            if (Z) { break; }
        }
    }

    // Places the variables of the Function node in IDX: locals first, then parameters, at frame
    // offsets from 0 (pBase 0) or at zero page addresses from pBase (they are then global to
    // the code). Sets its fnBase, fnSize and fnLocals. Preserves: IDX
    placeFunction()
    {
        AST.PushIdx();
        bodyOf();
        child();
        STZ gTemp
        loop
        {
            isNull();
            if (Z) { break; }
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (Z) { placeVar(); }
            next();
        }
        AST.PeekIdx();
        LDA gTemp
        LDY #fnLocals
        STA [ZP.IDX], Y
        child();
        loop
        {
            next();
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (NZ) { break; }
            placeVar();
        }
        AST.PopIdx();
        LDA pBase
        if (NZ)
        {
            // in zero page: its pointer loops' bytes after its variables
            CLC
            ADC gTemp
            LDY #fnPiBase
            STA [ZP.IDX], Y
            LDY #fnPiNeed
            LDA [ZP.IDX], Y
            CLC
            ADC gTemp
            STA gTemp
        }
        LDA gTemp
        LDY #fnSize
        STA [ZP.IDX], Y
        LDA pBase
        LDY #fnBase
        STA [ZP.IDX], Y
    }

    // Places the parameters of the Function node in IDX after its locals (fnLocals), as
    // placeFunction does, with pBase. Preserves: IDX
    placeParams()
    {
        AST.PushIdx();
        LDY #fnLocals
        LDA [ZP.IDX], Y
        STA gTemp
        child();
        loop
        {
            next();
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (NZ) { break; }
            placeVar();
        }
        AST.PopIdx();
    }

    // The VarDecl in IDX goes at frame offset gTemp, or at pBase + gTemp in zero page (and gTemp
    // moves past it).
    placeVar()
    {
        LDA pBase
        if (Z)
        {
            LDA gTemp
            LDY #AST.iOffset
            STA [ZP.IDX], Y
            LDA #AST.VarScope.Local
        }
        else
        {
            CLC
            ADC gTemp
            LDY #AST.iOffset
            STA [ZP.IDX], Y
            LDA #AST.VarScope.Global
        }
        LDY #AST.iVarScope
        STA [ZP.IDX], Y
        varType();
        width();
        CLC
        ADC gTemp
        STA gTemp
        if (C)
        {
            LDA #Error.OutOfMemory
            fail();
        }
    }

    // ---------------------------------------------------------------- the program

    // Writes the program. Out: C set if there was no error.
    Generate()
    {
        STZ genFailed
        STZ unitsUsed
        STZ unitsMore
        LDA #Src.Top
        STA gDst
        STZ strNextL
        STZ strNextH
        STZ strCount
        STZ mainArgs
        LDA #0x70
        STA globalNext
        STZ functionNodeL
        STZ functionNodeH
        LDA #255
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            Errors.OutOfMemory();
            CLC
            return;
        }
        LDA ZP.IDXL
        STA strListL
        LDA ZP.IDXH
        STA strListH

        LDA #(tProgram % 256)
        LDY #(tProgram / 256)
        AsmOut.Text();
        INC AsmOut.depth

        // the globals and constant strings
        AST.GetRoot();
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            AST.PushIdx();
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (Z)
            {
                LDY #AST.iVarType
                LDA [ZP.IDX], Y
                CMP #Token.Float
                if (Z) { useFloat(); }
                placeGlobal();
            }
            else
            {
                CMP #AST.NodeType.ConstDecl
                if (Z) { constString(); }
            }
            AST.PopIdx();
            next();
        }
        AsmOut.NewLine();

        STZ needFrames
        STZ piLabel
        LDA #0x80                   // planning
        STA piDepth
        planFrames();
        STZ piDepth
        LDA needFrames
        if (NZ)
        {
            LDA #0x01
            ORA unitsUsed
            STA unitsUsed
        }
        writeUses();

        // the functions
        STZ mainSeen
        AST.GetRoot();
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            AST.PushIdx();
            nodeType();
            CMP #AST.NodeType.Function
            if (Z)
            {
                isMain();
                if (C)
                {
                    INC mainSeen
                    DEC mainArgs    // 0xFF: genFunction's main
                    genFunction();
                    LDA frameAll
                    SEC
                    SBC frameLocals
                    STA mainArgs    // its parameters' bytes
                }
                else
                {
                    genFunction();
                }
            }
            AST.PopIdx();
            next();
        }
        LDA mainSeen
        if (Z)
        {
            AST.GetRoot();
            LDA #Error.NoEntryPoint
            fail();
        }

        // cbreak(), the break handler: back to cmain()'s caller, Hopper(), with the stack cmain()
        // started with (0x66), as main's return
        STZ AsmOut.depth
        LDA #(tCBreak % 256)
        LDY #(tCBreak / 256)
        AsmOut.Text();

        // Hopper(): without the frames' block if no function uses a frame
        LDA needFrames
        if (Z)
        {
            LDA #(tHopperNoFrames % 256)
            LDY #(tHopperNoFrames / 256)
            AsmOut.Text();
        }
        else
        {
        LDA #(tHopper % 256)
        LDY #(tHopper / 256)
        AsmOut.Text();
        LDA mainArgs
        if (NZ)
        {
            LDA #(tMainArgs % 256)
            LDY #(tMainArgs / 256)
            AsmOut.Text();
        }
        LDA #(tMain % 256)
        LDY #(tMain / 256)
        AsmOut.Text();
        }

        LDA strListL
        STA ZP.IDXL
        LDA strListH
        STA ZP.IDXH
        Memory.Free();
        LDA planL
        ORA planH
        if (NZ)
        {
            LDA planL
            STA ZP.IDXL
            LDA planH
            STA ZP.IDXH
            Memory.Free();
        }

        LDA genFailed
        if (NZ) { CLC return; }
        SEC
    }


    // ---------------------------------------------------------------- frames

    // Decides where each function's variables go (placeFunction): in zero page from globalNext
    // for a function that is not recursive (and is not a main with parameters), each at a place
    // that does not overlap those of the functions that can be active with it; in the frame
    // ([CRuntime.FP], Y) for the others and for any that would not fit below zpEnd.
    planFrames()
    {
        STZ planL
        STZ planH
        // n, the functions
        STZ fnCount
        AST.GetRoot();
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            nodeType();
            CMP #AST.NodeType.Function
            if (Z) { INC fnCount }
            next();
        }
        LDA fnCount
        CMP #(maxFunctions + 1)
        if (C)
        {
            AST.GetRoot();
            failNI();               // too many functions
            return;
        }
        INC A
        INC A
        reachRow();                 // rowA = (n + 2) x 16 (planL/H are 0): the rows, then taken and
                                    // pointer callers
        LDX #3
        loop
        {
            CLC
            LDA rowAL
            ADC fnCount
            STA rowAL
            if (C) { INC rowAH }
            DEX
            if (Z) { break; }
        }
        LDA rowAL
        STA ZP.ACCL
        LDA rowAH
        STA ZP.ACCH
        INC ZP.ACCL                 // (never 0 bytes)
        Memory.Allocate();          // zeroed
        if (NC)
        {
            AST.GetRoot();
            LDA #Error.OutOfMemory
            fail();
            return;
        }
        LDA ZP.IDXL
        STA planL
        LDA ZP.IDXH
        STA planH
        LDA fnCount
        INC A
        INC A
        reachRow();
        LDA rowAL
        STA planTable
        LDA rowAH
        STA planTable+1
        CLC
        LDA fnCount
        ADC fnCount
        PHP
        ADC rowAL
        STA planPlaces
        LDA rowAH
        ADC #0
        PLP
        ADC #0
        STA planPlaces+1

        // number the functions, each placed in the frame for now
        STZ fnCount
        STZ pBase
        AST.GetRoot();
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            nodeType();
            CMP #AST.NodeType.Function
            if (Z)
            {
                LDA fnCount
                LDY #fnIndex
                STA [ZP.IDX], Y
                tableEntry();
                LDA ZP.IDXL
                STA [rowB]
                LDY #1
                LDA ZP.IDXH
                STA [rowB], Y
                INC fnCount
            }
            next();
        }

        // each one's calls
        STZ fI
        loop
        {
            LDA fI
            CMP fnCount
            if (Z) { break; }
            fnNode();
            LDA fI
            Tree.Body();                // its body in memory (a batch)
            placeFunction();            // in the frame for now (pBase 0)
            piPlanFn();
            LDA ZP.IDXL
            STA functionNodeL           // (typeOf finds its variables)
            LDA ZP.IDXH
            STA functionNodeH
            LDY #AST.iReturnType
            LDA [ZP.IDX], Y
            CMP #Token.Float
            if (Z) { useFloat(); }
            LDA fI
            reachRow();
            child();
            scanCalls();
            INC fI
        }
        STZ functionNodeL
        STZ functionNodeH
        pointerCalls();

        // what each can reach (Warshall): if i reaches k, i reaches what k reaches
        STZ fJ                      // k
        loop
        {
            LDA fJ
            CMP fnCount
            if (Z) { break; }
            LDA fJ
            reachRow();             // rowA = k's
            LDA rowAL
            STA rowBL
            LDA rowAH
            STA rowBH
            STZ fI
            loop
            {
                LDA fI
                CMP fnCount
                if (Z) { break; }
                LDA fI
                reachRow();
                LDA fJ
                testBit();
                if (NZ)
                {
                    LDY #15
                    loop
                    {
                        LDA [rowA], Y
                        ORA [rowB], Y
                        STA [rowA], Y
                        DEY
                        if (MI) { break; }
                    }
                }
                INC fI
            }
            INC fJ
        }

        // candidates for zero page (fnBase 1 for now): not recursive, not main with parameters
        STZ fI
        loop
        {
            LDA fI
            CMP fnCount
            if (Z) { break; }
            fnNode();
            LDA fI
            reachRow();
            LDA fI
            testBit();
            if (Z)
            {
                LDA #1
                isMain();
                if (C)
                {
                    LDY #fnSize
                    LDA [ZP.IDX], Y
                    LDY #fnLocals
                    CMP [ZP.IDX], Y
                    if (NZ) { LDA #0 } else { LDA #1 }
                }
                else
                {
                    LDA #1
                }
            }
            else
            {
                // recursive: in zero page too if its bytes (with its pointer loops') are few
                // enough for a call to save on the 6502 stack (saveMax), and it is not main
                // (CRuntime for its check of the stack, or its frame)
                LDA #0x01
                TSB unitsUsed
                isMain();
                if (C)
                {
                    LDA #0
                }
                else
                {
                    LDY #fnPiNeed
                    LDA [ZP.IDX], Y
                    CLC
                    LDY #fnSize
                    ADC [ZP.IDX], Y
                    CMP #(saveMax+1)
                    if (C) { LDA #0 } else { LDA #1 }
                }
            }
            LDY #fnBase
            STA [ZP.IDX], Y
            CMP #0
            if (NZ)
            {
                // a candidate: its pointer loops' bytes too (over 255: not a candidate)
                LDY #fnPiNeed
                LDA [ZP.IDX], Y
                CLC
                LDY #fnSize
                ADC [ZP.IDX], Y
                if (C)
                {
                    LDA #0
                    LDY #fnBase
                }
                STA [ZP.IDX], Y
            }
            // its place: after the globals for now
            LDA fI
            TAY
            LDA globalNext
            STA [placesPtr], Y
            INC fI
        }

        // places: a function a candidate reaches goes after the candidate's variables
        loop
        {
            STZ changed
            STZ fI
            loop
            {
                LDA fI
                CMP fnCount
                if (Z) { break; }
                fnNode();
                LDY fI
                LDA [placesPtr], Y
                STA pNeed
                LDY #fnBase
                LDA [ZP.IDX], Y
                if (NZ)
                {
                    LDY #fnSize
                    LDA [ZP.IDX], Y
                    CLC
                    ADC pNeed
                    if (C) { LDA #0xFF }
                    STA pNeed
                }
                LDA fI
                reachRow();
                STZ fJ
                loop
                {
                    LDA fJ
                    CMP fnCount
                    if (Z) { break; }
                    testBit();      // A = fJ
                    if (NZ)
                    {
                        // not if fJ reaches fI too (one cycle: a call in it saves what it needs)
                        LDA fJ
                        reachRow();
                        LDA fI
                        testBit();
                        PHP
                        LDA fI
                        reachRow();
                        PLP
                        if (Z)
                        {
                            LDY fJ
                            LDA [placesPtr], Y
                            CMP pNeed
                            if (NC)
                            {
                                LDA pNeed
                                STA [placesPtr], Y
                                INC changed
                            }
                        }
                    }
                    INC fJ
                    LDA fJ
                }
                INC fI
            }
            LDA changed
            if (Z) { break; }
        }

        // place the candidates that fit
        STZ fI
        loop
        {
            LDA fI
            CMP fnCount
            if (Z) { break; }
            fnNode();
            LDY #fnBase
            LDA [ZP.IDX], Y
            if (NZ)
            {
                LDY fI
                LDA [placesPtr], Y
                STA pBase
                LDY #fnSize
                CLC
                ADC [ZP.IDX], Y
                if (C) { STZ pBase }
                CMP #(zpEnd+1)
                if (C) { STZ pBase }
                // fnBase = pBase: 0 back to the frame (fnSize less its pointer loops' bytes);
                // its parameters placed (its locals are placed when it is written)
                LDY #fnSize
                LDA [ZP.IDX], Y
                SEC
                LDY #fnPiNeed
                SBC [ZP.IDX], Y         // its variables' bytes
                LDX pBase
                if (NZ)
                {
                    CLC
                    ADC pBase
                    LDY #fnPiBase
                    STA [ZP.IDX], Y
                }
                else
                {
                    LDY #fnSize
                    STA [ZP.IDX], Y
                }
                TXA
                LDY #fnBase
                STA [ZP.IDX], Y
                placeParams();
            }
            LDY #fnBase
            LDA [ZP.IDX], Y
            if (Z)
            {
                LDY #fnSize
                LDA [ZP.IDX], Y
                if (NZ) { STA needFrames }  // a function with a frame
            }
            INC fI
        }
        STZ pBase
    }
    // A call through a pointer can call any function whose name is used as a value: those
    // (row fnCount) are added to the row of each function that makes one (row fnCount + 1).
    pointerCalls()
    {
        LDA fnCount
        INC A
        reachRow();
        LDY #15
        LDA #0
        loop
        {
            ORA [rowA], Y
            DEY
            if (MI) { break; }
        }
        TAX
        if (Z) { return; }          // none
        LDA fnCount
        reachRow();                 // rowA: the taken row
        AST.GetRoot();              // the names in the constants' byte arrays
        child();
        loop
        {
            isNull();
            if (Z) { break; }
            AST.PushIdx();
            nodeType();
            CMP #AST.NodeType.ConstDecl
            if (Z)
            {
                second();
                scanTaken();
            }
            AST.PopIdx();
            next();
        }
        STZ fI
        loop
        {
            LDA fI
            CMP fnCount
            if (Z) { break; }
            fnNode();
            LDA fI
            Tree.Body();
            second();               // past its name
            scanTaken();
            INC fI
        }
        LDA fnCount
        reachRow();
        LDA rowAL
        STA rowBL
        LDA rowAH
        STA rowBH                   // rowB: taken
        STZ fI
        loop
        {
            LDA fI
            CMP fnCount
            if (Z) { break; }
            LDA fnCount
            INC A
            reachRow();
            LDA fI
            testBit();
            if (NZ)
            {
                LDA fI
                reachRow();
                LDY #15
                loop
                {
                    LDA [rowA], Y
                    ORA [rowB], Y
                    STA [rowA], Y
                    DEY
                    if (MI) { break; }
                }
            }
            INC fI
        }
    }

    const byte placesPtr = 0x68;    // 0x68-0x69: the places (planPlaces)

    // rowB = the table entry for function A
    tableEntry()
    {
        ASL A
        CLC
        ADC planTable
        STA rowBL
        LDA planTable+1
        ADC #0
        STA rowBH
        // placesPtr too
        LDA planPlaces
        STA placesPtr
        LDA planPlaces+1
        STA placesPtr+1
    }

    // IDX = function fI's node
    fnNode()
    {
        LDA fI
        tableEntry();
        LDA [rowB]
        STA ZP.IDXL
        LDY #1
        LDA [rowB], Y
        STA ZP.IDXH
    }

    // rowA = function A's reach bits. Preserves: X
    reachRow()
    {
        STZ rowAH
        ASL A
        ASL A
        ROL rowAH
        ASL A
        ROL rowAH
        ASL A
        ROL rowAH                   // A * 16 (A < 128: three bits over)
        CLC
        ADC planL
        STA rowAL
        LDA rowAH
        ADC planH
        STA rowAH
    }

    // Z clear if bit A of rowA is set. Preserves: X
    testBit()
    {
        PHA
        AND #7
        TAY
        LDA bitMasks, Y
        STA bitMask
        PLA
        LSR A
        LSR A
        LSR A
        TAY
        LDA [rowA], Y
        AND bitMask
    }
    const byte bitMask = 0x6A;
    const byte lOffset = 0x6B;      // the left side's srcOffset (GlobalL, LocalL)
    const byte lKind   = 0x6C;
    const byte bsType  = 0x6D;
    const byte dOffset = 0x6E;      // GlobalD's address
    const byte gDst    = 0x6F;      // where emitOp stores (Src.Top or Src.GlobalD)
    const byte aOp     = 0x7D;      // assignOp's operator
    const byte pOffset = 0x7E;      // indexForm's pointer variable (zero page)
    const byte iKind   = 0x7F;      // indexForm's index: Src.Imm (srcValue0), Global or Local (iOffset)
    const byte iOffset = 0x7C;
    const byte nafTop  = 0x7B;      // shiftMul's constant: its highest digit's place,
    const byte nafP    = 0x73;      // its + digits (bit n: 2^n)
    const byte nafN    = 0x74;      // and its - digits
    const byte mulNodeL = 0x70;     // mulSide's BinOp
    const byte mulNodeH = 0x71;
    const byte needFrames = 0xC7;   // not zero if a function keeps its variables in a frame
    const byte gPrec     = 0xBC;    // printf's %.nf digits
    const byte unitsUsed = 0xBD;    // the runtime units the program calls: bit 0 CRuntime, 1 CMath, 2 CPrint, 3 CIo, 4 CFile, 5 COled, 6 CFloat, 7 CMath32
    const byte forNodeL = 0xBE;     // the innermost for loop (for continue)
    const byte forNodeH = 0xBF;
    // tail calls: a call that is the last action of a function with a frame (CC.md, Speed)
    const byte tailLabel = 0x5B;    // the label after its Enter (0xFF: none, not a frame function)
    const byte tailDone  = 0x5C;    // the call just written was a tail call: 1 to itself (a JMP), 2 to another; bit 7: its return is written
    const byte tailRetL  = 0x5D;    // the call that may be a tail call (a return's, or a statement's a return or the end follows)
    const byte tailRetH  = 0x5E;
    const byte tailEndL  = 0x5F;    // the function's last statement
    const byte tailEndH  = 0x8F;

    // Sets bit fI of row A (fnCount: the functions whose address is taken; fnCount + 1: those
    // that call through a pointer). rowA is kept.
    markRow()
    {
        LDX rowAL
        PHX
        LDX rowAH
        PHX
        reachRow();
        LDA fI
        setBit();
        PLA
        STA rowAH
        PLA
        STA rowAL
    }

    // The functions whose names the list in IDX (and all under it) uses as values, not
    // calls: marked in their row (fnCount) by markRow's caller's way, with fI = each one.
    scanTaken()
    {
        loop
        {
            isNull();
            if (Z) { break; }
            AST.PushIdx();
            nodeType();
            CMP #AST.NodeType.Identifier
            if (Z)
            {
                idName();
                AST.FindFunction();
                if (C)
                {
                    LDY #fnIndex
                    LDA [ZP.IDX], Y
                    setBit();       // rowA: the taken row
                }
                AST.PeekIdx();
            }
            nodeType();
            CMP #AST.NodeType.For
            if (Z)
            {
                LDY #AST.iForInit
                AST.FollowIDX();
                scanTaken();
                AST.PeekIdx();
                LDY #AST.iForExit
                AST.FollowIDX();
                scanTaken();
                AST.PeekIdx();
                LDY #AST.iForNext
                AST.FollowIDX();
                scanTaken();
                AST.PeekIdx();
            }
            nodeType();
            CMP #AST.NodeType.CallExpr
            PHP
            child();
            PLP
            if (Z) { next(); }      // not the name it calls
            scanTaken();
            AST.PopIdx();
            next();
        }
    }

    // Sets bit A of rowA. Munts: Y
    setBit()
    {
        PHA
        AND #7
        TAY
        LDA bitMasks, Y
        STA bitMask
        PLA
        LSR A
        LSR A
        LSR A
        TAY
        LDA [rowA], Y
        ORA bitMask
        STA [rowA], Y
    }

    // The program uses floats: CFloat (and so System/Float)
    useFloat()
    {
        LDA #unitFloat
        ORA unitsUsed
        STA unitsUsed
    }

    // A printf (IDX = its name's Identifier) with %f in its format needs CFloat
    printfFloats()
    {
        AST.PushIdx();
        next();
        nodeType();
        CMP #AST.NodeType.StringLit
        if (Z)
        {
            idDataIdy();
            LDY #0
            LDX #0                  // in a conversion
            loop
            {
                LDA [ZP.IDY], Y
                if (Z) { break; }
                CPX #0
                if (Z)
                {
                    CMP #'%'
                    if (Z) { LDX #1 }
                }
                else
                {
                    CMP #'f'
                    if (Z) { useFloat(); LDX #0 }
                    else
                    {
                        // digits, '.' and 'l' go on; anything else ends it
                        CMP #'.'
                        if (NZ)
                        {
                            CMP #'l'
                            if (NZ)
                            {
                                CMP #'0'
                                if (NC) { LDX #0 }
                                else
                                {
                                    CMP #('9'+1)
                                    if (C) { LDX #0 }
                                }
                            }
                        }
                    }
                }
                INY
            }
        }
        AST.PopIdx();
    }

    // The calls to user functions in the node list at IDX (and under it) set their bits in rowA.
    scanCalls()
    {
        loop
        {
            isNull();
            if (Z) { break; }
            AST.PushIdx();
            nodeType();
            CMP #AST.NodeType.CallExpr
            if (Z)
            {
                childName();
                builtinId();
                PHA
                TAX
                LDA builtinUnits, X
                ORA unitsUsed
                STA unitsUsed
                PLA
                PHA
                CMP #Builtin.Printf
                if (Z) { printfFloats(); }
                PLA
                CMP #Builtin.None
                if (Z)
                {
                    AST.FindFunction();
                    if (C)
                    {
                        LDY #fnIndex
                        LDA [ZP.IDX], Y
                        setBit();
                    }
                    else
                    {
                        // through a pointer (CRuntime.CallTop): fI is one of the callers
                        LDA #0x01
                        TSB unitsUsed
                        LDA fnCount
                        INC A
                        markRow();
                    }
                }
                AST.PeekIdx();
            }
            nodeType();
            CMP #AST.NodeType.FloatLit
            if (Z) { useFloat(); }
            nodeType();
            CMP #AST.NodeType.VarDecl
            if (Z)
            {
                LDY #AST.iVarType
                LDA [ZP.IDX], Y
                CMP #Token.Float
                if (Z) { useFloat(); }
            }
            nodeType();
            CMP #AST.NodeType.BinOp
            if (Z)
            {
                // * / %: CMath (CMath32 for a long's), but not for a float's or a * shiftMul
                // makes; << >> not made inline: CShift
                LDY #AST.iBinOp
                LDA [ZP.IDX], Y
                CMP #AST.BinOpType.Shl
                if (C)
                {
                    CMP #(AST.BinOpType.Mod+1)
                    if (NC)
                    {
                        PHA                     // the operator
                        typeOf();
                        TAY                     // the type
                        PLA
                        CPY #CType.Float
                        if (Z) { SEC }
                        else
                        {
                            CMP #AST.BinOpType.Mul
                            if (Z)
                            {
                                PHY
                                TYA                 // the type
                                mulSide();
                                PLY
                                AST.PeekIdx();
                            }
                            else
                            {
                                if (NC)
                                {
                                    // << >> not inline: CShift
                                    shiftCount();
                                    AST.PeekIdx();
                                    if (NC)
                                    {
                                        LDA #0x01
                                        TSB unitsMore
                                    }
                                    SEC
                                }
                                else
                                {
                                    CLC
                                }
                            }
                        }
                        if (NC)
                        {
                            LDA #0x02
                            CPY #CType.Long
                            if (Z) { LDA #0x80 }
                            TSB unitsUsed
                        }
                    }
                }
            }
            nodeType();
            CMP #AST.NodeType.For
            if (Z)
            {
                LDY #AST.iForInit
                AST.FollowIDX();
                scanCalls();
                AST.PeekIdx();
                LDY #AST.iForExit
                AST.FollowIDX();
                scanCalls();
                AST.PeekIdx();
                LDY #AST.iForNext
                AST.FollowIDX();
                scanCalls();
                AST.PeekIdx();
            }
            child();
            scanCalls();
            AST.PopIdx();
            next();
        }
    }

    // C set if the Function node in IDX is main. Preserves: IDX
    isMain()
    {
        AST.PushIdx();
        childName();
        LDA #(msgMain % 256)
        STA ZP.IDYL
        LDA #(msgMain / 256)
        STA ZP.IDYH
        Utilities.CompareStrings();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // The global VarDecl in IDX gets its zero page bytes.
    placeGlobal()
    {
        LDA globalNext
        LDY #AST.iOffset
        STA [ZP.IDX], Y
        varType();
        width();
        CLC
        ADC globalNext
        STA globalNext
        CMP #0xE1
        if (C)
        {
            LDA #Error.OutOfMemory
            fail();
        }
    }

    // A const char* in IDX: "const string cname = "...";", or from bytes ({ 1, 0, 2 }) a byte array,
    // 0s and all, 16 to a line: "const byte[] cname = {", "1,0,2", "};"
    constString()
    {
        LDY #AST.iConstType
        LDA [ZP.IDX], Y
        tokenType();
        CMP #CType.Ptr
        if (NZ) { return; }
        AST.PushIdx();
        child();
        next();
        nodeType();
        CMP #AST.NodeType.StringLit
        if (NZ)
        {
            AST.PopIdx();
            LDA #Error.ExpressionExpected
            fail();
            return;
        }
        LDY #AST.iStrFlags
        LDA [ZP.IDX], Y
        STA gTemp
        AST.PopIdx();
        LDA gTemp
        CMP #StringType.Hex
        if (Z)
        {
            LDA #(tConstBytes % 256)
            LDY #(tConstBytes / 256)
        }
        else
        {
            LDA #(tConstStr % 256)
            LDY #(tConstStr / 256)
        }
        AsmOut.Text();
        childName();
        cName();
        LDA #(tEquals % 256)
        LDY #(tEquals / 256)
        AsmOut.Text();
        next();
        idName();
        LDA gTemp
        CMP #StringType.Hex
        if (NZ)
        {
            LDA #0
            quoted();
            LDA #';'
            charLine();
            return;
        }
        LDA #'{'
        charLine();
        LDA ZP.STRL
        STA gPtrL
        CLC
        LDY #AST.iOffset
        ADC [ZP.IDX], Y
        STA gTemp
        LDA ZP.STRH
        STA gPtrH
        INY
        ADC [ZP.IDX], Y
        STA gTemp2                  // gTemp, gTemp2: the end
        child();                    // the functions' names in it: their places made addresses
        AST.PushIdx();
        loop
        {
            isNull();
            if (Z) { break; }
            CLC
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            ADC gPtrL
            STA [ZP.IDX], Y
            INY
            LDA [ZP.IDX], Y
            ADC gPtrH
            STA [ZP.IDX], Y
            next();
        }
        AST.PopIdx();
        LDX #0
        loop
        {
            LDA gPtrL
            CMP gTemp
            if (Z)
            {
                LDA gPtrH
                CMP gTemp2
                if (Z) { break; }
            }
            CPX #0
            if (NZ)
            {
                LDA #','
                AsmOut.Char();
                CPX #16
                if (C)
                {
                    AsmOut.NewLine();
                    LDX #0
                }
            }
            isNull();
            if (NZ)
            {
                LDY #AST.iOffset
                LDA [ZP.IDX], Y
                CMP gPtrL
                if (Z)
                {
                    INY
                    LDA [ZP.IDX], Y
                    CMP gPtrH
                    if (Z)
                    {
                        // a function's address: "(cname % 256),(cname / 256)"
                        idName();
                        LDA #'('
                        AsmOut.Char();
                        cName();
                        LDA #(tLow % 256)
                        LDY #(tLow / 256)
                        AsmOut.Text();
                        LDA #','
                        AsmOut.Char();
                        LDA #'('
                        AsmOut.Char();
                        cName();
                        LDA #(tHigh % 256)
                        LDY #(tHigh / 256)
                        AsmOut.Text();
                        PHX
                        next();
                        PLX
                        nextChar();
                        nextChar();
                        INX
                        INX
                        INX
                        INX
                        continue;
                    }
                }
            }
            LDA [gPtr]
            AsmOut.Decimal();
            INX
            nextChar();
        }
        CPX #0
        if (NZ) { AsmOut.NewLine(); }
        LDA #'}'
        AsmOut.Char();
        LDA #';'
        charLine();
    }
}

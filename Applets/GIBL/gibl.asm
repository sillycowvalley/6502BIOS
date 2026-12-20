program GIBL
{
    //********************************************************************************
    //* This file is part of gibl:
    //*	Gordons Interactive Basic Language
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP
    //*    system.
    //*
    //*    gibl is distributed under a "Source Available" license.
    //*	It is NOT Open source and must not be treated as such.
    //*
    //*    See the file LICENSE for details.
    //*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson
    //********************************************************************************
    //
    // GIBL release 4 (November 2023), Gordon Henderson's ca65 source, ported to Hopper Assembly
    // to run as an applet on the Hopper 6502 BIOS. Each of his files is a section below, in the
    // order of his Makefile, with his comments. Changes are marked "port:", and only these:
    //
    //   - the system file (his system-ruby.s) is new: the BIOS's console, break, memory and files;
    //   - the data (his data-ruby.s) sits in the applet's zero page 0x59-0xDE and at 0x0400;
    //   - the IL table is one byte array with labels (Hopper Assembly has no macros), and each
    //     IL line keeps his line as a comment;
    //   - Hopper Assembly has no fall-through between methods: where his code falls into the next
    //     .proc, it jumps or repeats the few instructions; a branch to another .proc becomes a
    //     branch to a local copy or a jump;
    //   - in-line strings after "jsr putStr" become string constants;
    //   - LD, SV and CH take a file name instead of a number (".bas" added to a name with no
    //     dot), and the file is text: SV writes the lines, LD types them in (no OLD after it)
    //     and CH types them in, then RUN;
    //   - !160, Ruby OS's centisecond timer, is the BIOS's clock (port: timer);
    //   - names that Hopper Assembly does not allow: oHex8 and oHex4 lose the underscore, and
    //     the local labels "loop", "continue", "true" and "false" are renamed; his anonymous
    //     labels (":" with ":+" and ":-") are anon1, anon2, ... in the order of his file.
    //
    // Applets/GIBL/Docs/GIBL.md says how to use it; MANUAL.TXT is his manual.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"

    //********************************************************************************
    //* Tuning, from his sources (arith.s, relationals.s, print.s, gibl.s)
    //********************************************************************************

    #define USE_MUL_MB
    #define OPTIMISE_EQ_TEST
    #define cunningPlan
    #define TINY_BANNER

    //********************************************************************************
    //* release.h
    //********************************************************************************

    const byte release = 4;

    //********************************************************************************
    //* data.h / data.s: (port) the applet's zero page is 0x59-0xDE (Docs/MemoryMap.md),
    //*	too small for all of his 143 bytes, so the stacks go to 0x0400 as in his
    //*	SXB ports. 0xA0-0xA1 (160) is kept for the timer (!160).
    //********************************************************************************

    //********************************************************************************
    //* maxLen
    //*	Maximum size of input line.
    //*	This is determined by where you can find some spare RAM - the bottom
    //*	of the stack at $0100 is often handy. It mus be < 127 bytes though.
    //********************************************************************************

    const byte maxLen         = 120;

    //********************************************************************************
    //* Sizes of the various static data areas
    //********************************************************************************

    const byte varSize0       = 27;         // 27 variables - @ - Z
    const byte varSize        = 27 * 2;     // 27 x 2-byte variables
    const byte arithStackSize = 13 * 2;
    const byte sbrStackSize   =  8 * 2;     // 8 nested GOSUBs, DO and FORs
    const byte doStackSize    =  8 * 2;     // should be enough ...
    const byte forStackSize   =  8 * 7;     // Each FOR loop  needs 7 bytes.
    const byte pcStackSize    = 14 * 2;     // The I.L. progam stack

    //********************************************************************************
    //* This data MUST be in Zero Page. You have no choice. It's used for
    //*	pointers, and other variables that need to be quickly
    //*	accessed.
    //********************************************************************************

    const byte doPtr      = 0x59;           // DO stack pointer
    const byte forPtr     = 0x5A;           // FOR stack pointer
    const byte arithPtr   = 0x5B;           // Arithmetic stack pointer
    const byte sbrPtr     = 0x5C;           // GOSUB stack pointer
    const byte pcPtr      = 0x5D;           // I.L. Call stack pointer
    const byte pc         = 0x5E;           // I.L. Program counter
    const byte  pcL       = 0x5E;
    const byte  pcH       = 0x5F;
    const byte loLine     = 0x60;           // Current line number
    const byte hiLine     = 0x61;
    const byte runMod     = 0x62;           // Run/Edit flag
    const byte pStr       = 0x63;           // Print String pointer
    const byte  pStrL     = 0x63;
    const byte  pStrH     = 0x64;
    const byte findlFlag  = 0x65;           // Flag used in findLine
    const byte cursor     = 0x66;
    const byte  cursorL   = 0x66;
    const byte  cursorH   = 0x67;
    const byte svCursor   = 0x68;
    const byte  svCursorL = 0x68;
    const byte  svCursorH = 0x69;
    const byte regA       = 0x6A;
    const byte  regAL     = 0x6A;
    const byte  regAH     = 0x6B;
    const byte regB       = 0x6C;           // GP - Also used to hold target/fail in the IL
    const byte  regBL     = 0x6C;
    const byte  regBH     = 0x6D;
    const byte regC       = 0x6E;           // GP - Also used to hold target/fail in the IL
    const byte  regCL     = 0x6E;
    const byte  regCH     = 0x6F;
    const byte top        = 0x70;           // Keeps track of the 'top' or end of the program text
    const byte  topL      = 0x70;
    const byte  topH      = 0x71;
    const byte num        = 0x72;           // Used in ERR and compares
    const byte temp0      = 0x73;           // Temporary byte store
    const byte rndX       = 0x74;           // Used in the PRNG
    const byte rndY       = 0x75;
    const byte osPageL    = 0x76;           // Value of the start of usable program RAM.
    const byte osPageH    = 0x77;
    const byte iLen       = 0x78;           // Current input line length and...
    const byte cPos       = 0x79;           // ... position of input line cursor
    const byte saveX      = 0x7A;
    const byte saveY      = 0x7B;

    // port: the system code's own
    const byte exitSP     = 0x7C;           // the stack pointer the BIOS started us with
    const byte feeding    = 0x7D;           // 1: a file's lines are being typed in (LD, CH, "gibl NAME")
    const byte feedPtr    = 0x7E;           // the next character of the file being fed in
    const byte  feedPtrL  = 0x7E;
    const byte  feedPtrH  = 0x7F;
    const byte memEndL    = 0x9A;           // one past the end of the program RAM
    const byte memEndH    = 0x9B;
    const byte feedRun    = 0x9C;           // 1: RUN after the file (CH, "gibl NAME")
    const byte feedExit   = 0x9D;           // "gibl NAME": 1, then 2 once RUN is typed in
    const byte saving     = 0x9E;           // 1: SV is writing (putChar to the file)
    const byte outCount   = 0x9F;           // bytes in SV's buffer
    const byte timer      = 0xA0;           // 160: !160 reads the BIOS's clock in centiseconds
    const byte  timerL    = 0xA0;           //   (this holds the clock's reading at !160 = 0)
    const byte  timerH    = 0xA1;

    const byte arithStack = 0x80;           // Arithmetic stack for variable evaluation (26 bytes)

    const byte variables  = 0xA2;           // Variables; @ - Z (27 low bytes, then 27 high)
    const byte variablesL = 0xA2;
    const byte variablesH = 0xA2 + varSize0;

    const byte saveBuf    = 0xD8;           // port: SV's 256-byte buffer (in the heap)
    const byte  saveBufL  = 0xD8;
    const byte  saveBufH  = 0xD9;
    const byte nameBuf    = 0xDA;           // port: the file name for the BIOS (in the heap)
    const byte  nameBufL  = 0xDA;
    const byte  nameBufH  = 0xDB;
    const byte svSP       = 0xDC;           // port: the stack pointer when SV started
    const byte nameMax    = 64;             // the name buffer's size

    //********************************************************************************
    //* This data can live in ZP or in other RAM.
    //*	(port: 0x0400-0x04FF, which the BIOS leaves alone)
    //********************************************************************************

    const uint pcStack    = 0x0400;                         // The I.L. program counter stack.
    const uint sbrStack   = pcStack + pcStackSize;
    const uint doStack    = sbrStack + sbrStackSize;
    const uint forStack   = doStack + doStackSize;
    const uint lineInput  = forStack + forStackSize;        // the line input buffer (maxLen)

    //********************************************************************************
    //* il.h: the bits of an IL word.
    //*	The bits defined here allow for a 12-bit or 4KB address space, although
    //*	we can got to 8KB if needed.
    //*	(port: the applet is at 0x0B00, and all of it is below 0x2000, so the
    //*	13 address bits are the address itself: addrBits is 0.)
    //********************************************************************************

    const byte testBit    = 0x20;           // String test
    const byte jmpBit     = 0x40;           // Do an IL jump
    const byte callBit    = 0x80;           // Do an IL call

    const uint codeStart  = 0x0B00;         // port: where the BIOS loads applets
    const uint codeMask   = 0x1FFF;         // Mask for 12-bit I.L. code in an 8K system
    const uint addrBits   = codeStart & 0xE000;

    //********************************************************************************
    //* keys.h:
    //*	Standard keyboard key definitions.
    //********************************************************************************

    const byte KEY_CTRL_C = 3;              // Abandon line
    const byte KEY_CTRL_D = 4;              // port: on an empty line, back to the shell
    const byte KEY_BS     = 8;              // Ctrl-H
    const byte KEY_SPACE  = 32;
    const byte KEY_DEL    = 127;
    const byte KEY_ESC    = 27;               // port: an escape sequence (an arrow key, Delete)
    const byte LF         = 10;
    const byte CR         = 13;

    //********************************************************************************
    //* error.h: Error codes
    //********************************************************************************

    const byte eSTMT = 0;
    const byte eCHAR = 1;
    const byte eSNTX = 2;
    const byte eVALU = 3;
    const byte eEND  = 4;
    const byte eNOGO = 5;
    const byte eRTRN = 6;
    const byte eNEST = 7;
    const byte eNEXT = 8;
    const byte eFOR  = 9;
    const byte eDIV0 = 10;
    const byte eBRK  = 11;
    const byte eUNTL = 12;
    const byte eBAD  = 13;
    const byte eFILE = 14;                  // port: a file could not be loaded or saved

    //*********************************************************************************
    //* ilMacros.h:
    //*	These are the IL macros. (port: inline methods; strTop is written out in
    //*	the tables.)
    //*********************************************************************************

    //*********************************************************************************
    //* incCursor
    //*	Increment the Cursor pointer
    //*********************************************************************************

    incCursor() inline
    {
        INC cursorL
        if (Z)
        {
            INC cursorH
        }
    }

    //*********************************************************************************
    //* bumpCursor
    //*	Add a value to the Cursor pointer (port: one for each N used)
    //*********************************************************************************

    bumpCursor3() inline
    {
        CLC
        LDA cursorL
        ADC #3
        STA cursorL
        if (C)
        {
            INC cursorH
        }
    }

    bumpCursor4() inline
    {
        CLC
        LDA cursorL
        ADC #4
        STA cursorL
        if (C)
        {
            INC cursorH
        }
    }

    //*********************************************************************************
    //* skipSpaces:
    //*	Skips over any spaces at the cursor.
    //*	Leaves first non-space character in Acc
    //*********************************************************************************

    skipSpaces() inline
    {
        LDY #0
        loop
        {
            LDA [cursor], Y
            CMP #' '
            if (NZ) { break; }
            incCursor();
        }
    }

    //*********************************************************************************
    //* incPc2:
    //*	Add 2 to the IL PC.
    //*	May replace with jsr to save space if needed.
    //*********************************************************************************

    incPc2() inline
    {
        CLC
        LDA pcL
        ADC #2
        STA pcL
        if (C)
        {
            INC pcH
        }
    }

    //********************************************************************************
    //* system-hopper (port: in place of his system-ruby.s)
    //*	System specific startup and library code for GIBL running as an applet
    //*	under the Hopper 6502 BIOS.
    //*
    //*	putChar  - Print character in A.
    //*	newLine  - Output a newline
    //*	putStr	 - Output a string (port: A = low, Y = high of a string constant)
    //*	getChar	 - Return character in A.
    //*	getLine	 - Read in a line of text
    //*			Line is CR terminated and located at lineInput.
    //*	checkInt - Check for Ctrl-C. Does not return if there was one.
    //*
    //*	In-General you need to preserve X and Y with data passed in/out in A.
    //*
    //* Memory: the program text starts at PAGE, the start of the largest block
    //*	the BIOS's heap has, and may grow to its end (memEnd). As in his port,
    //*	there is no check that RAM is exceeded.
    //********************************************************************************

    const string banner        = "GIBL: [v04]\n";
    const string noRoom        = "No room\n";
    const string fileFailed    = "FILE ERROR\n";
    const string ctrlCLine     = "\\\n";
    const string backSpace     = "\x08 \x08";
    const string errorText     = " ERROR";
    const string atText        = " AT ";
    const string thisFolder    = "";
    const string basExtension  = ".bas";

    //********************************************************************************
    //* Start here (the BIOS jumps to 0x0B00 with its return address on the stack).
    //*	"gibl" starts with the > prompt; "gibl NAME" types the text file NAME in,
    //*	as his terminal file-send would, then RUN, and returns to the shell when
    //*	the program ends.
    //********************************************************************************

    Hopper()
    {
        CLD                         // Paranoia
        LDX #0x59                   // an applet's zero page (0x59-0xDE) cleared: the last program's
        loop                        // bytes stay there (RND's state among them, so the sequence
        {                           // is the same each run, as the Hopper port's); 0xDF, the v3
            STZ 0x00, X             // bank register, is left alone
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        TSX
        STX exitSP

        // SV's buffer and the file name: 256 + 64 bytes of the heap

        LDA # nameMax
        STA ZP.ACCL
        LDA #1
        STA ZP.ACCH
        Memory.AllocateRaw();
        BCC noMemory
        LDA ZP.IDXL
        STA saveBufL
        STA nameBufL
        LDA ZP.IDXH
        STA saveBufH
        INC A
        STA nameBufH

        // Program text start location: the largest block of the heap

        Memory.Maximum();
        LDA ZP.ACCL
        STA memEndL
        LDA ZP.ACCH
        STA memEndH
        Memory.AllocateRaw();
        BCC noMemory
        LDA ZP.IDXL
        STA osPageL
        CLC
        ADC memEndL
        STA memEndL
        LDA ZP.IDXH
        STA osPageH
        ADC memEndH
        STA memEndH
        LDA osPageL                 // nothing typed in yet: TOP is PAGE
        STA topL
        LDA osPageH
        STA topH

        // "gibl NAME": its lines are typed in, then RUN, then back to the shell

        Args.Count();
        CMP #2
        BCC noName
        LDA #1
        Args.GetArg();
        LDY #0
    copyName:
        LDA [ZP.STR], Y
        BEQ nameCopied
        STA [nameBuf], Y
        INY
        CPY # nameMax
        BNE copyName
        BEQ feedFailed              // too long
    nameCopied:
        TYA
        TAX
        addBas();
        BCC feedFailed
        loadText();
        BCC feedFailed
        LDA #1
        STA feedRun
        STA feedExit
    noName:

        // Local system setup is complete - lets jump to the main thing.

        JMP gibl

    noMemory:
        LDA #(noRoom % 256)
        LDY #(noRoom / 256)
        putStr();
        RTS

    feedFailed:
        LDA #(fileFailed % 256)
        LDY #(fileFailed / 256)
        putStr();
        LDA # BIOSInterface.Failed      // said why: the shell says nothing more
        STA ZP.LastError
        RTS
    }

    // Leaves GIBL for the shell, from anywhere, as a success: a file GIBL could not find, say,
    //	is not the shell's business.
    exitGibl() noopt
    {
        STZ ZP.LastError
        LDX exitSP
        TXS
        RTS
    }

    //********************************************************************************
    //* putChar:
    //*	Print a single character in A. Preserve X & Y. (port: and A, with its flags;
    //*	while SV is writing, the character goes to the file)
    //********************************************************************************

    putChar()
    {
        PHA
        STX saveX
        STY saveY
        LDX saving
        BNE toFile
        Serial.WriteChar();
    putDone:
        LDY saveY
        LDX saveX
        PLA
        RTS
    toFile:
        saveChar();
        JMP putDone
    }

    //********************************************************************************
    //* newLine:
    //*	Output a newline to the terminal. Preserve X & Y.
    //*	(port: the BIOS's new line is a line feed)
    //********************************************************************************

    newLine()
    {
        LDA #LF
        JMP putChar
    }

    //********************************************************************************
    //* getchar:
    //*	Wait-for and read a single character back into A.
    //********************************************************************************

    getChar()
    {
        STX saveX
        STY saveY
        Serial.WaitForChar();
        LDY saveY
        LDX saveX
        CMP #0
    }

    //********************************************************************************
    //* putStr:
    //*	Print a zero-terminated string.
    //*	(port: A = low, Y = high of a string constant, not in-line with the code)
    //********************************************************************************

    putStr()
    {
        STA pStrL
        STY pStrH
        LDY #0
    strout2:
        LDA [pStr], Y
        BEQ stroutEnd
        putChar();                  // Should preserve Y
        INY
        BNE strout2
    stroutEnd:
        RTS
    }

    //********************************************************************************
    //* checkInt:
    //*	Check for a keyboard interrupt. This routine will be called
    //*	regularly during program execution and listing.
    //*	(port: the BIOS's break flag, bit 0 of ZP.FLAGS, set by Ctrl-C)
    //********************************************************************************

    checkInt()
    {
        if (BBS0, ZP.FLAGS)
        {
            Serial.IsBreak();       // clears it
            PLA                     // Remove JSR
            PLA
            LDA #eBRK
            JMP progErr
        }
    }

    //********************************************************************************
    //* cheapGetLine:
    //*	Read in a line of text with simple editing
    //*
    //* (Simple) Editing:
    //*	Backspace or DEL: Delete char to left of cursor
    //*	Ctrl-C:           Delete whole line
    //*	Ctrl-D:           (port) on an empty line, back to the shell
    //*
    //* Entry:
    //*	Acc has the prompt character.
    //*
    //* Exit:
    //*	Data stored at lineInput with a terminating CR.
    //********************************************************************************

    getLine()
    {
        STA temp0                   // Save prompt

        // port: LD, CH and "gibl NAME" type a file in; "gibl NAME" leaves at the > prompt
        // after its RUN

        LDA feeding
        BEQ notFeeding
        feedLine();
        BCC getLine0                // the end of the file: the keyboard again
        RTS
    notFeeding:
        LDA feedExit
        CMP #2
        BNE getLine0
        LDA runMod                  // INPUT in the program: the keyboard
        BNE getLine0
        JMP exitGibl

    getLine0:
        LDA temp0                   // Output prompt:
        putChar();
        LDA #0                      // Zero length
        STA iLen

    getLineLoop:
        getChar();
        CMP #KEY_CTRL_C             // Or Ctrl-C
        BNE notCtrlC

        // Cancel the line

        LDA #(ctrlCLine % 256)
        LDY #(ctrlCLine / 256)
        putStr();
        JMP getLine0

    notCtrlC:
        CMP #KEY_CTRL_D             // port: Ctrl-D on an empty line leaves
        BNE notCtrlD
        LDA iLen
        BNE getLineLoop
        JMP exitGibl

        // Other control character?

    notCtrlD:
        CMP #KEY_ESC                // port: an escape sequence is left out, as int does
        BNE notEsc
        skipEscape();
        JMP getLineLoop
    notEsc:
        CMP #KEY_BS                 // Backspace?
        BNE notBackSp

    doBackSp:
        LDA iLen
        BEQ getLineLoop             // Already at the start?
        LDA #(backSpace % 256)      // Backspace, space, backspace..
        LDY #(backSpace / 256)
        putStr();
        DEC iLen
        JMP getLineLoop

    notBackSp:
        CMP #KEY_DEL                // DELete?
        BEQ doBackSp
        BCS getLineLoop             // Ignore characters > 127

        CMP #CR
        BEQ lineDone

        CMP #LF
        BEQ lineDone

        CMP #KEY_SPACE
        BCC getLineLoop             // Ignore all other control characters

        JMP printable

    //********************************************************************************
    //* return: (port: lineDone)
    //*	Ctrl-M, or Ctrl-J
    //*	Terminate and return the line
    //********************************************************************************

    lineDone:
        LDY iLen                    // Store CR
        LDA #CR                     // In-case we got here from a newline
        STA lineInput, Y
        newLine();                  // Take a newline
        RTS

    //********************************************************************************
    // Ordinary printable character
    //********************************************************************************

    printable:
        LDY iLen                    // Buffer full?
        CPY #(maxLen-1)
        BNE store
        BEQ getLineLoop
    store:

        // Print and store key

        STA lineInput, Y
        putChar();
        INC iLen
        JMP getLineLoop
    }

    //********************************************************************************
    //* skipEscape (port): after ESC, the rest of an escape sequence: ESC [ ... final
    //*	or ESC O final (the final character is 0x40 or above)
    //********************************************************************************

    skipEscape()
    {
        getChar();
        CMP #'['
        BEQ escLoop
        CMP #'O'
        BNE escDone
    escLoop:
        getChar();
        CMP #0x40
        BCC escLoop
    escDone:
    }

    //********************************************************************************
    //* foldLine (port): the line at lineInput in upper case, as int takes it, but for
    //*	text in quotes and the file name after LD, SV or CH (names keep their case).
    //*	X: 0 folding, 1 in quotes, 2 in a file name (to a colon)
    //********************************************************************************

    foldLine()
    {
        PHX
        LDX #0
        LDY #0
    foldLoop:
        LDA lineInput, Y
        CMP #CR
        BEQ foldDone
        CPX #1
        BEQ foldQuote
        CPX #2
        BEQ foldName
        CMP #'"'
        BNE foldLetter
        LDX #1
        BRA foldNext
    foldLetter:
        CMP #'a'
        BCC foldSpace
        CMP #('z'+1)
        BCS foldSpace
        AND #0xDF
        STA lineInput, Y
        BRA foldNext
    foldSpace:
        CMP #' '
        BNE foldNext
        CPY #2                      // a space after LD, SV or CH, not the end of a longer word
        BCC foldNext
        CPY #2
        BEQ foldWord
        LDA lineInput-3, Y
        CMP #'A'
        BCC foldWord
        CMP #('Z'+1)
        BCC foldNext
    foldWord:
        LDA lineInput-2, Y
        CMP #'L'
        BEQ foldL
        CMP #'S'
        BEQ foldS
        CMP #'C'
        BNE foldNext
        LDA lineInput-1, Y
        CMP #'H'
        BRA foldIsName
    foldL:
        LDA lineInput-1, Y
        CMP #'D'
        BRA foldIsName
    foldS:
        LDA lineInput-1, Y
        CMP #'V'
    foldIsName:
        BNE foldNext
        LDX #2
        BRA foldNext
    foldQuote:
        CMP #'"'
        BNE foldNext
        LDX #0
        BRA foldNext
    foldName:
        CMP #':'
        BNE foldNext
        LDX #0
    foldNext:
        INY
        BRA foldLoop
    foldDone:
        PLX
    }

    //********************************************************************************
    //* Files (port). A program file is text, a line to a line, as SV writes it and as
    //*	a terminal would type it: LD and CH type it in, without the echo, as his
    //*	PORTING.TXT suggests ("feed input into the editor routines"); its lines may
    //*	hold commands too (his examples start with NEW).
    //********************************************************************************

    //********************************************************************************
    //* loadText: the file nameBuf names, loaded at the top of the program RAM,
    //*	to be typed in from there. C set if it was, clear if not.
    //********************************************************************************

    loadText()
    {
        LDA nameBufL
        STA ZP.STRL
        LDA nameBufH
        STA ZP.STRH
        LDA # FileType.Any
        File.Size();
        BCC loadFailed
        LDA ZP.TOP2
        ORA ZP.TOP3
        BNE loadFailed

        SEC                         // load it at memEnd - length, above TOP
        LDA memEndL
        SBC ZP.TOP0
        STA ZP.IDXL
        STA feedPtrL
        LDA memEndH
        SBC ZP.TOP1
        STA ZP.IDXH
        STA feedPtrH
        LDA ZP.IDXL
        CMP topL
        LDA ZP.IDXH
        SBC topH
        BCC loadFailed              // no room
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        LDA nameBufL
        STA ZP.STRL
        LDA nameBufH
        STA ZP.STRH
        LDA # FileType.Any
        File.Load();
        BCC loadFailed
        LDA #1
        STA feeding
        SEC
        RTS
    loadFailed:
        CLC
    }

    //********************************************************************************
    //* feedLine:
    //*	The next line of the file, as if typed (without the echo). Control
    //*	characters are left out, as getLine leaves them out. C clear at the end
    //*	of the file: then RUN, for CH and "gibl NAME", else the keyboard again.
    //********************************************************************************

    feedLine()
    {
        LDY #0
        STY iLen
    feedNext:
        LDA feedPtrL                // the end of the file?
        CMP memEndL
        LDA feedPtrH
        SBC memEndH
        BCS feedEnd
        LDA [feedPtr], Y
        INC feedPtrL
        BNE feedGot
        INC feedPtrH
    feedGot:
        CMP #LF
        BEQ feedDone
        CMP #CR
        BEQ feedCR
        CMP #KEY_SPACE
        BCC feedNext
        CMP #KEY_DEL
        BCS feedNext
        LDX iLen
        CPX #(maxLen-1)
        BEQ feedNext
        STA lineInput, X
        INC iLen
        JMP feedNext
    feedCR:
        LDA feedPtrL                // CR LF: one line end
        CMP memEndL
        LDA feedPtrH
        SBC memEndH
        BCS feedDone
        LDA [feedPtr], Y
        CMP #LF
        BNE feedDone
        INC feedPtrL
        BNE feedDone
        INC feedPtrH
    feedDone:
        LDX iLen
        LDA #CR
        STA lineInput, X
        SEC
        RTS
    feedEnd:
        LDA iLen                    // a last line with no line end
        BNE feedDone
        STZ feeding
        LDA feedRun
        BEQ feedOver
        STZ feedRun
        LDA feedExit                // "gibl NAME": leave at the prompt after the RUN
        BEQ feedRunLine
        LDA #2
        STA feedExit
    feedRunLine:
        LDX #0
    feedRun1:
        LDA runLine, X
        STA lineInput, X
        INX
        CMP #CR
        BNE feedRun1
        SEC
        RTS
    feedOver:
        CLC
    }

    const byte[] runLine = { 'R', 'U', 'N', 13 };

    //********************************************************************************
    //* getName:
    //*	LD, SV and CH take a file name (Ruby OS took a number). The name runs to a
    //*	space, a colon or the end of the line; ".bas" is added to a name with no
    //*	dot. It goes to nameBuf.
    //********************************************************************************

    getName()
    {
        skipSpaces();
        LDX #0
    nameNext:
        LDY #0
        LDA [cursor], Y
        CMP #' '
        BEQ nameEnd
        CMP #':'
        BEQ nameEnd
        CMP #CR
        BEQ nameEnd
        CPX # (nameMax - 1)
        BEQ noName                  // too long
        PHA
        TXA
        TAY
        PLA
        STA [nameBuf], Y
        INX
        incCursor();
        JMP nameNext
    nameEnd:
        CPX #0
        BEQ noName
        addBas();
        BCC noName
        RTS
    noName:
        JMP syntaxErr
    }

    // X = the length of the name at nameBuf: adds ".bas" if it has no dot, and the zero.
    //	C set, or clear if that would not fit.
    addBas()
    {
        STX temp0
        LDY #0
    findDot:
        CPY temp0
        BEQ noDot
        LDA [nameBuf], Y
        CMP #'.'
        BEQ terminate
        INY
        BNE findDot
    noDot:
        CPX # (nameMax - 4)
        BCS tooLong
        LDX #0
    addExtension:
        LDA basExtension, X
        STA [nameBuf], Y
        INY
        INX
        CPX #4
        BNE addExtension
        TYA
        STA temp0
    terminate:
        LDY temp0
        LDA #0
        STA [nameBuf], Y
        SEC
        RTS
    tooLong:
        CLC
    }

    //********************************************************************************
    //* doLd: LD name: types the file in (port: then the prompt; his loaded a memory
    //*	image and then ran OLD's check)
    //* doCh: CH name: the same, then RUN
    //********************************************************************************

    doLd()
    {
        loadText();
        BCC ldFailed
        RTS
    ldFailed:
        LDA #eFILE
        JMP progErr
    }

    doCh()
    {
        doLd();
        LDA #1
        STA feedRun
    }

    //********************************************************************************
    //* doSv: SV name: the program as text, each line its number and then the line
    //*	as stored (so LD brings it back exactly)
    //********************************************************************************

    doSv()
    {
        TSX                         // for svFailed
        STX svSP
        LDA nameBufL
        STA ZP.STRL
        LDA nameBufH
        STA ZP.STRH
        File.StartSave();
        BCC svFailed
        LDA cursorH                 // the cursor is in the input line
        PHA
        LDA cursorL
        PHA
        LDA variablesL+0            // pDec's width, @: 0 here
        PHA
        LDA #0
        STA variablesL+0
        STZ outCount
        LDA #1
        STA saving

        resetCursor();
    svLine:
        LDY #0
        LDA [cursor], Y             // Get high byte of line number
        BMI svEnd                   // Top bit set: the end of the text
        STA regAH
        INY
        LDA [cursor], Y             // Get low byte
        STA regAL
        pDec();
        LDY #3                      // the first byte of the line
    svChar:
        LDA [cursor], Y
        CMP #CR
        BEQ svEol
        putChar();
        INY
        BNE svChar
    svEol:
        newLine();
        INY                         // Jump over the CR
        CLC
        TYA
        ADC cursorL
        STA cursorL
        BCC svLine
        INC cursorH
        JMP svLine

    svEnd:
        STZ saving
        PLA
        STA variablesL+0
        PLA
        STA cursorL
        PLA
        STA cursorH
        LDA outCount
        BEQ svFlushed
        flushSave();
    svFlushed:
        LDA # Flags.Data
        File.EndSave();
        BCC svFailed
        RTS

    svFailed:
        STZ saving
        LDX svSP
        TXS
        LDA #eFILE
        JMP progErr
    }

    // putChar while SV writes: A into the buffer; a full buffer goes to the file
    saveChar()
    {
        LDY outCount
        STA [saveBuf], Y
        INC outCount
        BNE saved
        flushSave();
    saved:
        RTS
    }

    // the buffer's outCount bytes (0: 256) to the file
    flushSave()
    {
        LDA saveBufL
        STA File.SectorSourceL
        LDA saveBufH
        STA File.SectorSourceH
        LDA outCount
        STA File.TransferLengthL
        LDA #0
        STA File.TransferLengthH
        LDA outCount
        BNE flushLength
        INC File.TransferLengthH    // 256
    flushLength:
        File.AppendStream();
        BCC flushFailed
        STZ outCount
        RTS
    flushFailed:
        STZ saving
        LDX svSP
        TXS
        LDA #eFILE
        JMP progErr
    }

    //********************************************************************************
    //* doDir: DIR (port: the names in the current folder, one a line)
    //********************************************************************************

    doDir()
    {
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA #(thisFolder % 256)
            STA ZP.STRL
            LDA #(thisFolder / 256)
            STA ZP.STRH
            File.Entry();
            if (NC) { break; }
            AND # Flags.Folder
            PHA
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                putChar();
                INY
            }
            PLA
            if (NZ)
            {
                LDA #'/'
                putChar();
            }
            newLine();
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
    }

    //********************************************************************************
    //* The timer (port): Ruby OS counts centiseconds in the word at 160 ($A0);
    //*	programs time themselves with !160=0 ... T=!160. Here a write of the
    //*	word at 160 starts the count from that value and a read gives the BIOS's
    //*	clock in centiseconds since then (modulo 65536).
    //********************************************************************************

    // ZP.TOP0-1 = the BIOS's milliseconds / 10 (the low 16 bits)
    centiSeconds()
    {
        Time.Millis();
        LDX #32
        LDA #0
        loop
        {
            ASL ZP.TOP0
            ROL ZP.TOP1
            ROL ZP.TOP2
            ROL ZP.TOP3
            ROL A
            CMP #10
            if (C)
            {
                SBC #10
                INC ZP.TOP0
            }
            DEX
            if (Z) { break; }
        }
    }

    // !160 = regB
    setTimer()
    {
        centiSeconds();
        SEC
        LDA ZP.TOP0
        SBC regBL
        STA timerL
        LDA ZP.TOP1
        SBC regBH
        STA timerH
    }

    // !160 onto the arithmetic stack, in place of the address
    readTimer()
    {
        centiSeconds();
        LDX arithPtr
        SEC
        LDA ZP.TOP0
        SBC timerL
        STA arithStack-2, X
        LDA ZP.TOP1
        SBC timerH
        STA arithStack-1, X
    }

    //*********************************************************************************
    //* gibl.s:
    //*	Generic startup after doing all the system specific stuff.
    //*********************************************************************************

    //********************************************************************************
    //* gibl:
    //*	Main GIBL entry point - announce and start the IL.
    //********************************************************************************

    gibl()
    {
        // Setup screen and say hello.
        //	... possibly a bit too verbose when the aim
        //	 is under 4K but we're well on-track there. For now.

#ifdef TINY_BANNER
        LDA feeding                 // port: not when "gibl NAME" runs a program
        BNE noBanner
        LDA #(banner % 256)
        LDY #(banner / 256)
        putStr();
    noBanner:
#endif

        // Initialise the IL PC so it can take over from here:

        LDA #(ilBegin % 256)
        STA pcL
        LDA #(ilBegin / 256)
        STA pcH

        JMP ilExec
    }

    //*********************************************************************************
    //* il.s:
    //*	The IL - Intemediate Language is a sort of virtual machine that enabled
    //*	the original Tiny Basic to save a lot of space. It's implemented by a
    //*	small execution module and a set of macros to define the actual commands.
    //*	(port: one byte array; each IL word is written as its two bytes, low first:
    //*	  do x       x % 256, x / 256
    //*	  tStr f,s   f % 256, (f / 256) | testBit, then the string, top bit set on its last character
    //*	  jump x     x % 256, (x / 256) | jmpBit
    //*	  call x     x % 256, (x / 256) | callBit
    //*	  tVar f     testVar, then f;  tNum f: testNum, then f)
    //*********************************************************************************

    const byte[] il = {
        //********************************************************************************
        //* The I.L. program.
        //*	Based on the NIBL one with many tweaks by me.
        //********************************************************************************

        // ilBegin: do clear,newProg ; And fall into ...
        ilBegin:
            clear % 256, clear / 256, newProg % 256, newProg / 256,


        // Start of the interpreter loop. This is interactive mode

        // ilStart: do newLine
        ilStart:
            newLine % 256, newLine / 256,
        // prompt: do doGetLine
        prompt:
            doGetLine % 256, doGetLine / 256,
        // testCR prmpt1 ; Empty line?
            prmpt1 % 256, (prmpt1 / 256) | 0x20, 0x8D,
        // jump prompt ; ... loop back if-so.
            prompt % 256, (prompt / 256) | 0x40,

        // prmpt1: tNum tryList ; Start with a number?
        prmpt1:
            testNum % 256, testNum / 256, tryList % 256, tryList / 256,
        // do saveCursor,popAE,findLine,editor ; ... Insert the line
            saveCursor % 256, saveCursor / 256, popAE % 256, popAE / 256, findLine % 256, findLine / 256, editor % 256, editor / 256,
        // jump prompt
            prompt % 256, (prompt / 256) | 0x40,

        // Now check for interactive commands

        // tryList: tStr tryRun, "LIST" ; List entire program.
        tryList:
            tryRun % 256, (tryRun / 256) | 0x20, 'L', 'I', 'S', 'T' | 0x80,
        // do resetCursor
            resetCursor % 256, resetCursor / 256,
        // do listProg
            listProg % 256, listProg / 256,
        // jump ilStart
            ilStart % 256, (ilStart / 256) | 0x40,

        // tryClear: tStr tryNew, "CLEAR" ; Clear variables, etc.
        tryClear:
            tryNew % 256, (tryNew / 256) | 0x20, 'C', 'L', 'E', 'A', 'R' | 0x80,
        // do stmtDone,clear,stmtNext
            stmtDone % 256, stmtDone / 256, clear % 256, clear / 256, stmtNext % 256, stmtNext / 256,

        // tryNew: tStr tryOld, "NEW" ; Newk it all
        tryNew:
            tryOld % 256, (tryOld / 256) | 0x20, 'N', 'E', 'W' | 0x80,
        // do newProg,stmtNext
            newProg % 256, newProg / 256, stmtNext % 256, stmtNext / 256,

        // tryOld: tStr tryDir, "OLD" ; What's old is new again...
        tryOld:
            tryDir % 256, (tryDir / 256) | 0x20, 'O', 'L', 'D' | 0x80,
        // do oldProg,stmtNext
            oldProg % 256, oldProg / 256, stmtNext % 256, stmtNext / 256,

        // tryDir: tStr tryLoad, "DIR" ; Directory
        tryDir:
            tryLoad % 256, (tryLoad / 256) | 0x20, 'D', 'I', 'R' | 0x80,
        // do doDir,stmtNext
            doDir % 256, doDir / 256, stmtNext % 256, stmtNext / 256,

        // tryLoad: tStr trySave, "LD" ; LoaD
        tryLoad:
            trySave % 256, (trySave / 256) | 0x20, 'L', 'D' | 0x80,
        // tNum synErr
            getName % 256, getName / 256,   // port: a file name (Gordon: tNum synErr, a number)
        // do doLd,stmtDone,oldProg,stmtNext
        // (port: no oldProg: LD types the file in, as text, so there is nothing for OLD to check)
            doLd % 256, doLd / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // trySave: tStr ilStatement, "SV" ; SaVe
        trySave:
            ilStatement % 256, (ilStatement / 256) | 0x20, 'S', 'V' | 0x80,
        // tNum synErr
            getName % 256, getName / 256,   // port: a file name (Gordon: tNum synErr, a number)
        // do doSv,stmtDone,stmtNext
            doSv % 256, doSv / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryRun: tStr tryClear, "RUN" ; Run a program
        tryRun:
            tryClear % 256, (tryClear / 256) | 0x20, 'R', 'U', 'N' | 0x80,
        // do clear,progStart
            clear % 256, clear / 256, progStart % 256, progStart / 256,
        //jump	ilStatement			; Fall into ...

        // ilStatement:
        //	Program statements - interactive or command

        // ilStatement: tStr tryLet, "LET" ; Optional LET
        ilStatement:
            tryLet % 256, (tryLet / 256) | 0x20, 'L', 'E', 'T' | 0x80,
        // tryLet: tVar tryPokeByte ; If not a variable then carry on
        tryLet:
            testVar % 256, testVar / 256, tryPokeByte % 256, tryPokeByte / 256,
        // tStr synErr, "=" ; ... else variable assignment.
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do storeV,stmtDone,stmtNext
            storeV % 256, storeV / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryPokeByte: tStr tryPokeWord, "?"
        tryPokeByte:
            tryPokeWord % 256, (tryPokeWord / 256) | 0x20, '?' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // tStr synErr, "="
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do pokeByte,stmtDone,stmtNext
            pokeByte % 256, pokeByte / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryPokeWord: tStr tryIF, "!"
        tryPokeWord:
            tryIF % 256, (tryIF / 256) | 0x20, '!' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // tStr synErr, "="
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do pokeWord,stmtDone,stmtNext
            pokeWord % 256, pokeWord / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryIF: tStr tryUntil, "IF"
        tryIF:
            tryUntil % 256, (tryUntil / 256) | 0x20, 'I', 'F' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // tStr tryIf1, "THEN" ; Optional THEN
            tryIf1 % 256, (tryIf1 / 256) | 0x20, 'T', 'H', 'E', 'N' | 0x80,
        // tryIf1: do popAE,doIF
        tryIf1:
            popAE % 256, popAE / 256, doIF % 256, doIF / 256,
        // jump ilStatement
            ilStatement % 256, (ilStatement / 256) | 0x40,

        // tryUntil: tStr tryDo, "UNTIL"
        tryUntil:
            tryDo % 256, (tryDo / 256) | 0x20, 'U', 'N', 'T', 'I', 'L' | 0x80,
        // do runMode ; Run-time only
            runMode % 256, runMode / 256,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do stmtDone,popAE,until,stmtNext
            stmtDone % 256, stmtDone / 256, popAE % 256, popAE / 256, until % 256, until / 256, stmtNext % 256, stmtNext / 256,

        // tryDo: tStr tryGoto, "DO"
        tryDo:
            tryGoto % 256, (tryGoto / 256) | 0x20, 'D', 'O' | 0x80,
        // do runMode,stmtDone,saveDo,stmtNext
            runMode % 256, runMode / 256, stmtDone % 256, stmtDone / 256, saveDo % 256, saveDo / 256, stmtNext % 256, stmtNext / 256,

        // tryGoto: tStr tryReturn, "GO" ; Start looking for GO
        tryGoto:
            tryReturn % 256, (tryReturn / 256) | 0x20, 'G', 'O' | 0x80,
        // tStr tryGosub, "TO" ; ... then TO or
            tryGosub % 256, (tryGosub / 256) | 0x20, 'T', 'O' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do stmtDone
            stmtDone % 256, stmtDone / 256,
        // jump gosCmn
            gosCmn % 256, (gosCmn / 256) | 0x40,

        // tryGosub: tStr synErr, "SUB" ; ... SUB
        tryGosub:
            synErr % 256, (synErr / 256) | 0x20, 'S', 'U', 'B' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do stmtDone,saveSub
            stmtDone % 256, stmtDone / 256, saveSub % 256, saveSub / 256,

        // gosCmn: do popAE,findLine,doGoto,stmtNext ; Common code for GOTO and GOSUB
        gosCmn:
            popAE % 256, popAE / 256, findLine % 256, findLine / 256, doGoto % 256, doGoto / 256, stmtNext % 256, stmtNext / 256,

        // tryReturn: tStr tryNext, "RETURN" ; Return from subroutine
        tryReturn:
            tryNext % 256, (tryNext / 256) | 0x20, 'R', 'E', 'T', 'U', 'R', 'N' | 0x80,
        // do stmtDone,returnSub,stmtNext
            stmtDone % 256, stmtDone / 256, returnSub % 256, returnSub / 256, stmtNext % 256, stmtNext / 256,

        // tryNext: tStr tryFor, "NEXT" ; Setup NEXT statement
        tryNext:
            tryFor % 256, (tryFor / 256) | 0x20, 'N', 'E', 'X', 'T' | 0x80,
        // do runMode ; ... Only when running
            runMode % 256, runMode / 256,
        // tVar synErr ; Need a variable: NEXT I
            testVar % 256, testVar / 256, synErr % 256, synErr / 256,
        // do stmtDone,nextV ; First part of NEXT
            stmtDone % 256, stmtDone / 256, nextV % 256, nextV / 256,
        // call gtrOP ; Test greater than
            gtrOP % 256, (gtrOP / 256) | 0x80,
        // do popAE, nextV1,stmtNext ; 2nd part of NEXT
            popAE % 256, popAE / 256, nextV1 % 256, nextV1 / 256, stmtNext % 256, stmtNext / 256,

        // tryFor: tStr trySetRnd, "FOR" ; Setup for the FOR loop
        tryFor:
            trySetRnd % 256, (trySetRnd / 256) | 0x20, 'F', 'O', 'R' | 0x80,
        // do runMode ; ... Only when running
            runMode % 256, runMode / 256,
        // tVar synErr ; Start
            testVar % 256, testVar / 256, synErr % 256, synErr / 256,
        // tStr synErr, "=" ; =
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // call relExp ; Value
            relExp % 256, (relExp / 256) | 0x80,
        // tStr synErr, "TO" ; TO
            synErr % 256, (synErr / 256) | 0x20, 'T', 'O' | 0x80,
        // call relExp ; Limit
            relExp % 256, (relExp / 256) | 0x80,
        // tStr forStep1, "STEP" ; STEP - if not preset then ...
            forStep1 % 256, (forStep1 / 256) | 0x20, 'S', 'T', 'E', 'P' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // jump tryFor2
            tryFor2 % 256, (tryFor2 / 256) | 0x40,
        // forStep1: do push1 ; ... load 1
        forStep1:
            push1 % 256, push1 / 256,
        // tryFor2: do stmtDone,saveFor,storeV,stmtNext
        tryFor2:
            stmtDone % 256, stmtDone / 256, saveFor % 256, saveFor / 256, storeV % 256, storeV / 256, stmtNext % 256, stmtNext / 256,

        // trySetRnd: tStr tryDollar, "RND" ; RND = ... Seed the PRNG
        trySetRnd:
            tryDollar % 256, (tryDollar / 256) | 0x20, 'R', 'N', 'D' | 0x80,
        // tStr synErr, "="
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do stmtDone,popAE,seedRnd,stmtNext
            stmtDone % 256, stmtDone / 256, popAE % 256, popAE / 256, seedRnd % 256, seedRnd / 256, stmtNext % 256, stmtNext / 256,

        // tryDollar: tStr tryPrint, "$" ; $ factor = "string" ...
        tryDollar:
            tryPrint % 256, (tryPrint / 256) | 0x20, '$' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // tStr synErr, "="
            synErr % 256, (synErr / 256) | 0x20, '=' | 0x80,
        // tStr tryDollar1, "\""
            tryDollar1 % 256, (tryDollar1 / 256) | 0x20, 0xA2,
        // do popAE,putString
            popAE % 256, popAE / 256, putString % 256, putString / 256,
        // jump tryDollar2
            tryDollar2 % 256, (tryDollar2 / 256) | 0x40,
        // tryDollar1: tStr synErr, "$" ; ... or = $ factor
        tryDollar1:
            synErr % 256, (synErr / 256) | 0x20, '$' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do moveString
            moveString % 256, moveString / 256,
        // tryDollar2: do stmtDone,stmtNext
        tryDollar2:
            stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // Printing stuff

        // tryPrint: tStr tryVDU, "PR" ; PRINT can be shortened to PR
        tryPrint:
            tryVDU % 256, (tryVDU / 256) | 0x20, 'P', 'R' | 0x80,
        // tStr tryPrint1, "INT"
            tryPrint1 % 256, (tryPrint1 / 256) | 0x20, 'I', 'N', 'T' | 0x80,
        // tryPrint1: tStr tryPrint2, "\"" ; String?
        tryPrint1:
            tryPrint2 % 256, (tryPrint2 / 256) | 0x20, 0xA2,
        // do pStringP
            pStringP % 256, pStringP / 256,
        // jump prComma
            prComma % 256, (prComma / 256) | 0x40,

        // tryPrint2: tStr tryPrint3, "$" ; $ factor?
        tryPrint2:
            tryPrint3 % 256, (tryPrint3 / 256) | 0x20, '$' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do popAE,pStringV
            popAE % 256, popAE / 256, pStringV % 256, pStringV / 256,
        // jump prComma
            prComma % 256, (prComma / 256) | 0x40,

        // tryPrint3: tStr tryPrint3a, "~" ; Print as Hex?
        tryPrint3:
            tryPrint3a % 256, (tryPrint3a / 256) | 0x20, '~' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // do popAE,pHex
            popAE % 256, popAE / 256, pHex % 256, pHex / 256,
        // jump prComma
            prComma % 256, (prComma / 256) | 0x40,

        //tryPrint3a:	tStr	tryPrint4,	"@"			; VDU?
        //		call	relExp
        //		do	popAE,vdu
        //		jump	prComma

        // tryPrint3a:
        tryPrint3a:
        // tryPrint4: call relExp ; Printing as decimal
        tryPrint4:
            relExp % 256, (relExp / 256) | 0x80,
        // do popAE,pDec
            popAE % 256, popAE / 256, pDec % 256, pDec / 256,

        // prComma: tStr tryPrint5, "," ; Comma separates items
        prComma:
            tryPrint5 % 256, (tryPrint5 / 256) | 0x20, ',' | 0x80,
        // jump tryPrint1 ; Keep going
            tryPrint1 % 256, (tryPrint1 / 256) | 0x40,

        // tryPrint5: tStr tryPrint6, ";" ; Semicolon only at end
        tryPrint5:
            tryPrint6 % 256, (tryPrint6 / 256) | 0x20, ';' | 0x80,
        // jump printDone
            printDone % 256, (printDone / 256) | 0x40,

        // tryPrint6: do newLine
        tryPrint6:
            newLine % 256, newLine / 256,
        // printDone: do stmtDone,stmtNext
        printDone:
            stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryVDU: tStr tryInput, "VDU" ; VDU expr [, expr ...]
        tryVDU:
            tryInput % 256, (tryInput / 256) | 0x20, 'V', 'D', 'U' | 0x80,
        // tryVDU1: call relExp
        tryVDU1:
            relExp % 256, (relExp / 256) | 0x80,
        // do popAE,vdu
            popAE % 256, popAE / 256, vdu % 256, vdu / 256,
        // vduComma: tStr vduDone, ","
        vduComma:
            vduDone % 256, (vduDone / 256) | 0x20, ',' | 0x80,
        // jump tryVDU1
            tryVDU1 % 256, (tryVDU1 / 256) | 0x40,
        // vduDone: do stmtDone,stmtNext
        vduDone:
            stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // Input stuff
        //	Single variable at a time input

        // tryInput: tStr tryEnd, "INPUT"
        tryInput:
            tryEnd % 256, (tryEnd / 256) | 0x20, 'I', 'N', 'P', 'U', 'T' | 0x80,
        // do runMode ; Only in run mode.
            runMode % 256, runMode / 256,
        // tVar tryInput2 ; Ordinary variable?
            testVar % 256, testVar / 256, tryInput2 % 256, tryInput2 / 256,
        // do saveCursor
            saveCursor % 256, saveCursor / 256,
        // tryInput0: do doGetLine
        tryInput0:
            doGetLine % 256, doGetLine / 256,
        // testCR tryInput1
            tryInput1 % 256, (tryInput1 / 256) | 0x20, 0x8D,
        // jump tryInput0
            tryInput0 % 256, (tryInput0 / 256) | 0x40,

        // tryInput1: call relExp
        tryInput1:
            relExp % 256, (relExp / 256) | 0x80,
        // do storeV,restoreCursor,stmtDone,stmtNext
            storeV % 256, storeV / 256, restoreCursor % 256, restoreCursor / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,
        // tryInput2: tStr synErr, "$" ; String variable?
        tryInput2:
            synErr % 256, (synErr / 256) | 0x20, '$' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do saveCursor,doGetLine,popAE,iString,restoreCursor,stmtDone,stmtNext
            saveCursor % 256, saveCursor / 256, doGetLine % 256, doGetLine / 256, popAE % 256, popAE / 256, iString % 256, iString / 256, restoreCursor % 256, restoreCursor / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryEnd: tStr tryCall, "END"
        tryEnd:
            tryCall % 256, (tryCall / 256) | 0x20, 'E', 'N', 'D' | 0x80,
        // do stmtDone,progFin
            stmtDone % 256, stmtDone / 256, progFin % 256, progFin / 256,

        // tryCall: tStr tryRem, "CALL"
        tryCall:
            tryRem % 256, (tryRem / 256) | 0x20, 'C', 'A', 'L', 'L' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do popAE,callML,stmtDone,stmtNext
            popAE % 256, popAE / 256, callML % 256, callML / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,

        // tryRem: tStr :+, "REM" ; Remarkable
        tryRem:
            tryChain % 256, (tryChain / 256) | 0x20, 'R', 'E', 'M' | 0x80,
        // do comment,stmtNext
            comment % 256, comment / 256, stmtNext % 256, stmtNext / 256,


        // tryChain: tStr :+, "CH" ; Load and Run ...
        tryChain:
            synErr % 256, (synErr / 256) | 0x20, 'C', 'H' | 0x80,
        // tNum synErr
            getName % 256, getName / 256,   // port: a file name (Gordon: tNum synErr, a number)
        // do doLd,stmtDone
        // (port: doCh types the file in, then RUN; stmtNext goes back to the prompt for that,
        //	so ilDoRun below, his SXB's auto-run entry, is not reached)
            doCh % 256, doCh / 256, stmtDone % 256, stmtDone / 256, stmtNext % 256, stmtNext / 256,
        // ilDoRun: do oldProg ; Auto-Run entry
        ilDoRun:
            oldProg % 256, oldProg / 256,
        // do progStart
            progStart % 256, progStart / 256,
        // jump ilStatement
            ilStatement % 256, (ilStatement / 256) | 0x40,



        // synErr: do syntaxErr ; Doesn't return
        synErr:
            syntaxErr % 256, syntaxErr / 256,

        // relExp:
        //	Relational operators - compares.
        //	Note that each one does an automatic ilReturn to save space/time...

        // relExp: call expr ; Evaluate expression
        relExp:
            expr % 256, (expr / 256) | 0x80,
        // tStr rel1, "="
            rel1 % 256, (rel1 / 256) | 0x20, '=' | 0x80,
        // call expr
            expr % 256, (expr / 256) | 0x80,
        // do EQ ; ... with auto-return
            EQ % 256, EQ / 256,

        // rel1: tStr rel4, "<"
        rel1:
            rel4 % 256, (rel4 / 256) | 0x20, '<' | 0x80,
        // tStr rel2, "="
            rel2 % 256, (rel2 / 256) | 0x20, '=' | 0x80,
        // call expr
            expr % 256, (expr / 256) | 0x80,
        // do LEQ
            LEQ % 256, LEQ / 256,

        // rel2: tStr rel3, ">"
        rel2:
            rel3 % 256, (rel3 / 256) | 0x20, '>' | 0x80,
        // call expr
            expr % 256, (expr / 256) | 0x80,
        // do NEQ
            NEQ % 256, NEQ / 256,

        // rel3: call expr
        rel3:
            expr % 256, (expr / 256) | 0x80,
        // do LSS
            LSS % 256, LSS / 256,

        // rel4: tStr retExp, ">"
        rel4:
            retExp % 256, (retExp / 256) | 0x20, '>' | 0x80,
        // tStr rel5, "="
            rel5 % 256, (rel5 / 256) | 0x20, '=' | 0x80,
        // call expr
            expr % 256, (expr / 256) | 0x80,
        // do GEQ
            GEQ % 256, GEQ / 256,

        // rel5: call expr
        rel5:
            expr % 256, (expr / 256) | 0x80,
        // gtrOP: do GTR ; Auto-return - Enter here in FOR processing
        gtrOP:
            GTR % 256, GTR / 256,

        // expr:
        //	Arithmetic expressions

        // expr: tStr EX1, "-"
        expr:
            EX1 % 256, (EX1 / 256) | 0x20, '-' | 0x80,
        // call term
            term % 256, (term / 256) | 0x80,
        // do NEG
            NEG % 256, NEG / 256,
        // jump EX3
            EX3 % 256, (EX3 / 256) | 0x40,
        // EX1: tStr EX2, "+"
        EX1:
            EX2 % 256, (EX2 / 256) | 0x20, '+' | 0x80,
        // EX2: call term
        EX2:
            term % 256, (term / 256) | 0x80,
        // EX3: tStr EX4, "+"
        EX3:
            EX4 % 256, (EX4 / 256) | 0x20, '+' | 0x80,
        // call term
            term % 256, (term / 256) | 0x80,
        // do ADD
            ADD % 256, ADD / 256,
        // jump EX3
            EX3 % 256, (EX3 / 256) | 0x40,

        // EX4: tStr tryOR, "-"
        EX4:
            tryOR % 256, (tryOR / 256) | 0x20, '-' | 0x80,
        // call term
            term % 256, (term / 256) | 0x80,
        // do SUB
            SUB % 256, SUB / 256,
        // jump EX3
            EX3 % 256, (EX3 / 256) | 0x40,

        // tryOR: tStr tryEOR, "OR"
        tryOR:
            tryEOR % 256, (tryEOR / 256) | 0x20, 'O', 'R' | 0x80,
        // call term
            term % 256, (term / 256) | 0x80,
        // do orOP
            orOP % 256, orOP / 256,
        // jump EX3
            EX3 % 256, (EX3 / 256) | 0x40,

        // tryEOR: tStr retExp, "EOR"
        tryEOR:
            retExp % 256, (retExp / 256) | 0x20, 'E', 'O', 'R' | 0x80,
        // call term
            term % 256, (term / 256) | 0x80,
        // do eorOP
            eorOP % 256, eorOP / 256,
        // jump EX3
            EX3 % 256, (EX3 / 256) | 0x40,

        // retExp: do ilReturn
        retExp:
            ilReturn % 256, ilReturn / 256,

        // term:
        //	? higher precidence expressions

        // term: call factor
        term:
            factor % 256, (factor / 256) | 0x80,
        // t1: tStr tryDiv, "*"
        t1:
            tryDiv % 256, (tryDiv / 256) | 0x20, '*' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do MUL
            MUL % 256, MUL / 256,
        // jump t1
            t1 % 256, (t1 / 256) | 0x40,

        // tryDiv: tStr tryMod, "/"
        tryDiv:
            tryMod % 256, (tryMod / 256) | 0x20, '/' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do DIV
            DIV % 256, DIV / 256,
        // jump t1
            t1 % 256, (t1 / 256) | 0x40,

        // tryMod: tStr tryAND, "%"
        tryMod:
            tryAND % 256, (tryAND / 256) | 0x20, '%' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do MOD
            MOD % 256, MOD / 256,
        // jump t1
            t1 % 256, (t1 / 256) | 0x40,

        // tryAND: tStr retExp, "AND"
        tryAND:
            retExp % 256, (retExp / 256) | 0x20, 'A', 'N', 'D' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do andOP
            andOP % 256, andOP / 256,
        // jump t1
            t1 % 256, (t1 / 256) | 0x40,

        // factor:
        //	Moves a value to the stack - variable, constant, system variable, etc.
        //	May call itself recursively.

        // factor: tVar tryNum ; See if its a variable
        factor:
            testVar % 256, testVar / 256, tryNum % 256, tryNum / 256,
        // do loadV,ilReturn
            loadV % 256, loadV / 256, ilReturn % 256, ilReturn / 256,
        // tryNum: tNum tryHexNum
        tryNum:
            testNum % 256, testNum / 256, tryHexNum % 256, tryHexNum / 256,
        // do ilReturn
            ilReturn % 256, ilReturn / 256,
        // tryHexNum: tStr tryBraCet, "&" ; Hex?
        tryHexNum:
            tryBraCet % 256, (tryBraCet / 256) | 0x20, '&' | 0x80,
        // do getHex,ilReturn
            getHex % 256, getHex / 256, ilReturn % 256, ilReturn / 256,

        // tryBraCet: tStr tryPeekB, "(" ; Brackets?
        tryBraCet:
            tryPeekB % 256, (tryPeekB / 256) | 0x20, '(' | 0x80,
        // call relExp
            relExp % 256, (relExp / 256) | 0x80,
        // tStr synErr, ")" ; Must match...
            synErr % 256, (synErr / 256) | 0x20, ')' | 0x80,
        // do ilReturn
            ilReturn % 256, ilReturn / 256,

        // tryPeekB: tStr tryPeekW, "?"
        tryPeekB:
            tryPeekW % 256, (tryPeekW / 256) | 0x20, '?' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do peekByte,ilReturn
            peekByte % 256, peekByte / 256, ilReturn % 256, ilReturn / 256,
        // tryPeekW: tStr tryNot, "!"
        tryPeekW:
            tryNot % 256, (tryNot / 256) | 0x20, '!' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do peekWord,ilReturn
            peekWord % 256, peekWord / 256, ilReturn % 256, ilReturn / 256,

        // tryNot: tStr tryGetChar, "NOT"
        tryNot:
            tryGetChar % 256, (tryGetChar / 256) | 0x20, 'N', 'O', 'T' | 0x80,
        // call factor
            factor % 256, (factor / 256) | 0x80,
        // do notOP,ilReturn
            notOP % 256, notOP / 256, ilReturn % 256, ilReturn / 256,

        // tryGetChar: tStr tryGetTop, "GET" ; Get single character from keyboard
        tryGetChar:
            tryGetTop % 256, (tryGetTop / 256) | 0x20, 'G', 'E', 'T' | 0x80,
        // do doGetChar,ilReturn
            doGetChar % 256, doGetChar / 256, ilReturn % 256, ilReturn / 256,

        // tryGetTop: tStr tryGetPage, "TOP" ; Get start of free RAM
        tryGetTop:
            tryGetPage % 256, (tryGetPage / 256) | 0x20, 'T', 'O', 'P' | 0x80,
        // do getTop,ilReturn
            getTop % 256, getTop / 256, ilReturn % 256, ilReturn / 256,

        // tryGetPage: tStr tryGetRnd, "PAGE" ; Get start of program RAM
        tryGetPage:
            tryGetRnd % 256, (tryGetRnd / 256) | 0x20, 'P', 'A', 'G', 'E' | 0x80,
        // do getPage,ilReturn
            getPage % 256, getPage / 256, ilReturn % 256, ilReturn / 256,

        // tryGetRnd: tStr :+, "RND" ; Get random number
        tryGetRnd:
            noFactor % 256, (noFactor / 256) | 0x20, 'R', 'N', 'D' | 0x80,
        // do getRnd,ilReturn
            getRnd % 256, getRnd / 256, ilReturn % 256, ilReturn / 256,


        noFactor:
        // jump synErr
            synErr % 256, (synErr / 256) | 0x40,

    };


    //*********************************************************************************
    //* ilExec.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************





    //********************************************************************************
    //* ilExec:
    //*	This is the heart of the I.L. execution interpreter thingy.
    //*
    //* The IL reads in a word at the PC, then decodes it. The Word is a 16-bit
    //*	value with the top 3 bits representing the op-code (as such it is).
    //*	That gives us just 4 instructions - each instruction is a single bit,
    //*	with the bottom 12 bits representing an address.
    //*
    //* TEST: This is a string compare. The word is the fail address and immediately
    //*		after the word is the string to compare against, top-bit set
    //*		on the last character.
    //*
    //* regC always contains the decoded word, changed back into a 16-bit word in
    //*	the address map of the 6502.
    //*
    //* JUMP: The word is the address of the next IL instruction.
    //*
    //* CALL: The word is the address of the next IL instruction, the routine
    //*	can 'return'
    //*
    //* Otherwise (top 3 bits zero) it's a machine language subroutine (CALLML)
    //*	which can return by RTS.
    //*
    //* PC is incremented by 2 for the next IL word - for string tests, the test
    //*	code needs to re-adjust PC for the length of the string.
    //*
    //********************************************************************************
    //* NOTE: See the PORTING section in the README.TXT file for some important
    //*	information regarding adjustment of regC in the lines below.
    //********************************************************************************


    // port: ilExec, ilJump, mlCall, ilCall and testStr are one method, as they share
    //	labels and branches in his code; ilReturn is its own (the IL calls it).

    ilExec()
    {
    ilNext:

        // Fetch instruction @ PC into regC
        //	Adjust regC to be a proper 6502 address, saving the flags in X.

        LDY #0
        LDA [pc], Y                 // Fetch low
        STA regCL
        INY
        LDA [pc], Y                 // Fetch high
        TAX                         // Temp save for later to get flags/opcode.
        AND #(codeMask / 256)       // See PORTING.TXT
        ORA #(addrBits / 256)       // See PORTING.TXT
        STA regCH                   // regC now has 16-bit address

        incPc2();

        // Test for various "opcodes". Test order based on their
        //	frequency in the IL:
        //	  -> ML Call -> String Cmp -> IL Call -> IL Jump

        //	Call Machine Language?
        //		Which is the default with none of the 3 test bits set.

        TXA
        AND #(jmpBit | testBit | callBit)
        BEQ mlCall

        //	String compare?

        TXA
        AND #testBit
        BNE testStr

        //	Call another IL routine

        TXA
        AND #callBit
        BNE ilCall

        // Default must be an IL jump...

    ilJump:
        LDA regCL
        STA pcL
        LDA regCH
        STA pcH
        JMP ilNext

        //********************************************************************************
        // mlCall:
        //	Call machine code instruction at regC
        //********************************************************************************

    mlCall:
        mlJump();
        JMP ilNext

        //********************************************************************************
        //* ilCall:
        //*	Call an IL subroutine which can return via ilReturn
        //********************************************************************************

    ilCall:
        LDX pcPtr                   // Check for stack overflow
        CPX #pcStackSize
        BEQ tooDeep

        // Get PC and push it into the stack, low byte first

        LDA pcL
        STA pcStack, X
        INX
        LDA pcH
        STA pcStack, X
        INX
        STX pcPtr

        JMP ilJump

    tooDeep:
        LDA #eNEST
        JMP progErr

        //********************************************************************************
        //* testStr:
        //*	Does a string compare. String to be compared against is in-line
        //*	with the IL code and the cursor ...
        //*	It's the text FAIL address with test flag followed by a high-bit
        //*	terminated string.
        //*	regC has the Fail address, (pc) points to the string.
        //********************************************************************************

    testStr:
        skipSpaces();

        // Now do the compare

        LDY #0
    cmpLoop:
        LDA [pc], Y
        TAX                         // For temp. store
        AND #0x7F                   // Clear any top-bit
        CMP [cursor], Y
        BNE ilJump                  // Match failed - copy regC to PC and return
        INY
        TXA                         // Last char?
        BPL cmpLoop                 // No - check the next one

        // Match!
        //	Means we fall-through to the next instruction which
        //	is after the string @ PC.

        // Adjust cursor

        CLC
        TYA
        ADC cursorL
        STA cursorL
        BCC cursorDone
        INC cursorH
    cursorDone:

        // And the PC

        CLC
        TYA
        ADC pcL
        STA pcL
        BCC pcDone
        INC pcH
    pcDone:

        JMP ilNext
    }

    // mlCall's "jsr :+ ... : jmp (regC)" (port: noopt, so it is never copied in place of the call)
    mlJump() noopt
    {
        JMP [regC]
    }


    //********************************************************************************
    //* ilReturn:
    //*	Return from an IL subroutine
    //********************************************************************************

    ilReturn()
    {
        LDX pcPtr                   // Get index
        DEX
        LDA pcStack, X              // Recover high byte
        STA pcH
        DEX
        LDA pcStack, X              // Low byte
        STA pcL
        STX pcPtr
        RTS
    }


    //********************************************************************************
    //* testVar:
    //*	Test for a variable in the text @ the cursor.
    //*	If found, then put the index (0-25) on the arith stack,
    //*	else change PC to the next word. (fail).
    //********************************************************************************

    testVar()
    {
        skipSpaces(); // Leaves last char in A
        TAX // Temp. store in X

        // Test for a Letter @-Z:

        CMP #'@'
        BCC fail                    // port: testFail is copied in below
        CMP #'Z'+1
        BCS fail

        // OK, we may have a variable...
        //	but the next character must not be a letter, else it might be a keyword...

        LDY #1
        LDA [cursor], Y
        CMP #'@'
        BCC tvOK
        CMP #'Z'
        BCS tvOK
        JMP fail

        // We have a variable.

    tvOK:
        incCursor(); // Skip over the variable letter

        TXA // Recover saved variable letter
        AND #0x1F // We know the range so this is fine.
        //	sec
        //	sbc	#'A'			; To yield 0-25.

        // Store in the stack
        //	and increment stack pointer

        LDX arithPtr
        STA arithStack, X
        INC arithPtr

        // Add 2 to IL PC to jump over fail address
        //	and return

        incPc2();
        RTS

    fail:
        testFail();
        RTS
    }


    //********************************************************************************
    //* testFail:
    //*	Common code for testNum and testVar ML subroutines
    //********************************************************************************

    // port: inline, copied in at testVar's and testNum's "fail", where their branches to
    //	it go (the RTS follows each copy)
    testFail() inline
    {

        // Copy the word at the PC to the PC..
        //	(It's the FAIL go-to)

        LDY #0
        LDA [pc], Y // Low
        TAX // Temp. save
        INY
        LDA [pc], Y // High
        STA pcH
        //	txa
        STX pcL
    }


    //********************************************************************************
    //* testNum:
    //*	ML Subroutine.
    //*	This routine tests for a number in the text @ the cursor.
    //*	If  no number is found, I.L. control passes to the fail address.
    //*	Otherwise, the number is scanned and put on the arithmetic
    //*	stack, with I.L. control passing to the next instruction.
    //********************************************************************************

    testNum()
    {
        skipSpaces(); // Leaves last char in A

        // Test for a digit 0-9

        CMP #'0'
        BCC fail                    // port: testFail is copied in below
        CMP #'9'+1
        BCS fail

        // OK, we have a leading digit...

        LDX #0
        STX regAH
        STX regAL

    nextDigit:
        AND #0x0F // We know it's ASCII digit

        // Multiply regA by 10 and add it in:

        TAX // Temp. save

        // Copy original to regC

        LDA regAL
        STA regCL
        LDA regAH
        STA regCH

        // Multiply by 10

        ASL regAL
        ROL regAH // * 2
        BMI overflow
        ASL regAL
        ROL regAH // * 4
        BMI overflow

        CLC // Add original back in
        LDA regAL
        ADC regCL
        STA regAL
        LDA regAH
        ADC regCH
        STA regAH // * 5
        BMI overflow

        ASL regAL // Then double again to get ...
        ROL regAH // * 10
        BMI overflow

        // Add new number in:

        CLC
        TXA
        ADC regAL
        STA regAL
        BCC anon4
        INC regAH
        BMI overflow

    anon4:
        incCursor(); // Skip over digit just processed
        LDY #0
        LDA [cursor], Y
        CMP #'0'
        BCC tnDone
        CMP #'9'+1
        BCC nextDigit

        // Store in stack

    tnDone:
        LDX arithPtr
        LDA regAL
        STA arithStack, X
        INX
        LDA regAH
        STA arithStack, X
        INX
        STX arithPtr

        // Add 2 to the IL PC to skip the 'fail' code...

        incPc2();
        RTS

    overflow:
        LDA #eVALU // Overflow
        JMP progErr

    fail:
        testFail();
        RTS
    }



    //*********************************************************************************
    //* ilUtils.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************






    //********************************************************************************
    //* clear:
    //*	clear all variables to zero and initialise the stacks
    //********************************************************************************

    clear()
    {
        LDA #0
        LDX #(varSize-1)
    anon1:
        STA variables, X
        DEX
        BPL anon1

        STA arithPtr // Arithmetic stack
        STA doPtr // DO stack
        STA sbrPtr // GOSUB stack
        STA forPtr // FOR stack
        STA runMod // Running or not.
        STA pcPtr // I.L. call stack
        RTS
    }


    //********************************************************************************
    //* storeV:
    //*	Store variable from stack to RAM.
    //********************************************************************************

    storeV()
    {
        LDX arithPtr
        LDY arithStack-3, X // Get variable index
        LDA arithStack-2, X // Low byte
        STA variablesL, Y
        LDA arithStack-1, X // High byte
        STA variablesH, Y
        DEX // Fix arith. stack pointer
        DEX
        DEX
        STX arithPtr // ... as it's the new stack pointer
        RTS
    }


    //********************************************************************************
    //* loadV:
    //*	Pops variable name (index) off stack, then fetches that variable and
    //*	puts it on the stack.
    //********************************************************************************

    loadV()
    {
        LDX arithPtr
        LDY arithStack-1, X // Get variable index
        LDA variablesL, Y
        STA arithStack-1, X
        LDA variablesH, Y
        STA arithStack-0, X
        INC arithPtr
        RTS
    }


    //********************************************************************************
    //* resetCursor:
    //*	Move cursor (text pointer) to the start of the stored program
    //********************************************************************************

    resetCursor()
    {
        LDA osPageL
        STA cursorL
        LDA osPageH
        STA cursorH
        RTS
    }


    //********************************************************************************
    //* saveCursor: restoreCursor:
    //*	Save the cursor (text pointer) and restore it.
    //********************************************************************************

    saveCursor()
    {
        LDA cursorL
        STA svCursorL
        LDA cursorH
        STA svCursorH
        RTS
    }

    restoreCursor()
    {
        LDA svCursorL
        STA cursorL
        LDA svCursorH
        STA cursorH
        RTS
    }


    //********************************************************************************
    //* popAE:
    //*	Pop arithmetic expression stack into lo, hi
    //********************************************************************************

    popAE()
    {
        LDX arithPtr
        DEX // Points to hi
        LDA arithStack, X
        STA regAH
        DEX
        LDA arithStack, X
        STA regAL
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* push1:
    //*	Push 1 into the arithmetic stack
    //*	(Used in FOR without a step)
    //********************************************************************************

    push1()
    {
        LDX arithPtr
        LDA #1 //ldy	#1
        STA arithStack, X // Push low byte first
        INX
        LDA #0 //dey			; To zero - high byte
        STA arithStack, X
        INX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* newProg:
    //*	Clear current program
    //*	Reset cursor and store $FF at the start of the program area
    //********************************************************************************

    newProg()
    {
        resetCursor();

        LDA #0xFF
        LDY #0
        STA [cursor], Y

        // Set TOP to cursor

        LDA cursorL
        STA topL
        LDA cursorH
        STA topH

        RTS
    }


    //********************************************************************************
    //* oldProg
    //*	See if we can recover an old program in RAM
    //********************************************************************************

    oldProg()
    {

        // See if first line is vaguely valid:

        resetCursor();
        LDY #2 // Length byte offset
        LDA [cursor], Y // Get line length
        TAY
        DEY // to get end of first line
        LDA [cursor], Y
        CMP #0x0D // Should be a CR
        BEQ anon2

        LDA #eBAD
        JMP progErr

        // OK. At this point, it's as good a check for a valid program as it'll get...

    anon2:
        LDA #0
        TAY
        STA [cursor], Y // Zero first byte - high byte of line number

        // but we also need to find the end of the program to set TOP...

        DEY // Set regA to $FFFF which is a line number
        STY regAL // ... we can never have
        STY regAH

        findLine(); // ... then try to find it

        LDA cursorL // Copy end address into TOP
        STA topL
        LDA cursorH
        STA topH

        RTS
    }


    //********************************************************************************
    //* pokeByte: pokeWord:
    //*	Move a byte to RAM/IO/etc. used in the ? and ! commands
    //*	@stack [1] := stack [0]
    //********************************************************************************

    pokeCommon()
    {
        LDX arithPtr
        LDA arithStack-1, X // High byte of value
        STA regBH
        LDA arithStack-2, X // Low byte
        STA regBL
        LDA arithStack-3, X // High byte of address
        STA regCH
        LDA arithStack-4, X // Low byte
        STA regCL
        DEX // Fix arith stack
        DEX
        DEX
        DEX
        STX arithPtr

        LDY #0 // Poke low byte
        LDA regBL
        STA [regC], Y
        RTS
    }

    const uint pokeByte = pokeCommon;

    pokeWord()
    {
        pokeCommon();
        INY
        LDA regBH
        STA [regC], Y

        // port: !160 = n starts the timer at n
        LDA regCL
        CMP #timer
        BNE pwDone
        LDA regCH
        BNE pwDone
        JMP setTimer
    pwDone:
        RTS
    }


    //********************************************************************************
    //* peekByte: peekWord:
    //*	Peek RAM - used in the ? and ! commands
    //*	stack [0] := @ stack [0]
    //********************************************************************************

    peekCommon()
    {
        LDX arithPtr
        LDA arithStack-1, X // Get H
        STA regCH
        LDA arithStack-2, X // Get L
        STA regCL
        LDY #0
        LDA [regC], Y
        STA arithStack-2, X // Store L
        RTS
    }

    peekByte()
    {
        peekCommon();
        LDA #0
        STA arithStack-1, X
        RTS
    }

    peekWord()
    {
        peekCommon();

        // port: !160 is the timer
        LDA regCL
        CMP #timer
        BNE notTimer
        LDA regCH
        BNE notTimer
        JMP readTimer
    notTimer:

        INY
        LDA [regC], Y
        STA arithStack-1, X
        RTS
    }


    //********************************************************************************
    //* comment:
    //*	REMarkable
    //*	Note: Leave cursor at char immediately before the CR as DONE/NXT will
    //*	cater for that.
    //********************************************************************************

    comment()
    {
        LDY #0
    rem0:
        LDA [cursor], Y
        CMP #0x0D
        BEQ anon3
        incCursor();
        BNE rem0
    anon3:
        RTS
    }


    //********************************************************************************
    //* getTop:
    //*	Return TOP of RAM for the TOP keyword.
    //*	However, the system TOP represents the last byte of the program, a $FF
    //*	so we'll add 1 to it for BASIC programs so storing strings won't
    //*	overwrite the $FF marker...
    //********************************************************************************

    getTop()
    {
        LDX arithPtr
        CLC
        LDA topL
        ADC #1
        STA arithStack, X
        INX
        LDA topH
        ADC #0
        STA arithStack, X
        INX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* getPage:
    //*	Return PAGE - the start of program memory
    //********************************************************************************

    getPage()
    {
        LDX arithPtr
        LDA osPageL
        STA arithStack, X
        INX
        LDA osPageH
        STA arithStack, X
        INX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* getHex:
    //*	Get hexadecimal number
    //********************************************************************************

    getHex()
    {
        LDA #0
        TAY
        STA regBL
        STA regBH
        STA num // Count number of digits
        BEQ nextDigit0

        // Get digit

    nextHex:
        incCursor();

    nextDigit0:
        LDA [cursor], Y

        CMP #'A'
        BCC notLetter
        CMP #'F'+1
        BCC doLetter

    notLetter:
        CMP #'0'
        BCC notDigit
        CMP #'9'+1
        BCC doDigit

    notDigit:
        LDA num // See how many digits
        BEQ hexErr

    pushHex:
        LDX arithPtr
        LDA regBL
        STA arithStack, X
        INX
        LDA regBH
        STA arithStack, X
        INX
        STX arithPtr
        RTS

    hexErr:
        LDA #eSNTX
        JMP progErr

    doDigit:
        AND #0x0F

    shiftIn:
        LDY #4
    anon4:
        ASL regBL
        ROL regBH
        DEY
        BNE anon4

        ORA regBL
        STA regBL

        INC num
        BNE nextHex // Note: Leaves Y at 0 for sta above.

    doLetter:
        SEC
        SBC #55
        BNE shiftIn
    }


    //********************************************************************************
    //* runMode:
    //*	Cause an error if not in RUN mode
    //********************************************************************************

    runMode()
    {
        LDA runMod
        BEQ notRunning
        RTS
    notRunning:
        LDA #eSTMT
        JMP progErr
    }



    //********************************************************************************
    //* callML:
    //*	CALL factor
    //*	Calls a machine language routine - address in hi/lo
    //********************************************************************************

    callML()
    {
        doCall(); // And hope we return...
        RTS
    }

    // port: callML's doCall label, a method so that it can be called; noopt, so it is never
    //	copied in place of the call
    doCall() noopt
    {
        JMP [regA]
    }



    //*********************************************************************************
    //* flow.s:
    //*	Statement flow.
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************






    //********************************************************************************
    //* stmtDone:
    //*	Check current statement finished.
    //*	Moves the cursor over any trailing spaces and stops at a colon or CR.
    //*	Error if no colon or CR.
    //********************************************************************************

    stmtDone()
    {
        skipSpaces();
        CMP #0x0D // CR?
        BEQ doneCR
        CMP #':' // Colon?
        BEQ doneCLN

        //	pha
        //	jsr	putStr
        //	.byte	"Really char error",13,10,0
        //	pla
        //	jsr	oHex8
        //	jsr	newLine

        LDA #eCHAR
        JMP progErr


    doneCLN:
        incCursor(); // Skip over the colon
    doneCR:
        RTS // ... but we leave the cursor on the CR for stmtNext
    }


    //********************************************************************************
    //* stmtNext:
    //*	Next statement
    //*	(Not FOR/NEXT)
    //********************************************************************************

    stmtNext()
    {
        LDA runMod
        BEQ fin

        // See if we've landed on a CR

        LDY #0
        LDA [cursor], Y
        CMP #0x0D
        BNE anon1

        INY // Skip over the CR
        LDA [cursor], Y // Get next byte from the program - Line number High
        BMI fin // Top bit set - end

        // Store in the line number

        STA hiLine
        INY
        LDA [cursor], Y // Get line number low
        STA loLine

        // Add 4 to the cursor - skips over the CR/lineNum/Len

        bumpCursor4();

    anon1:
        LDA #(ilStatement / 256) // Point I.L. to the next statement handler
        STA pcH
        LDA #(ilStatement % 256)
        STA pcL

        RTS

    fin:
        JMP progFin                 // port: his branches go to progFin itself
    }


    //********************************************************************************
    //* progFin:
    //*	Finish execution
    //********************************************************************************

    progFin()
    {
        LDA #0
        STA runMod // Not running

        LDA #(ilStart % 256) // Set I.L. PC to ilStart
        STA pcL
        LDA #(ilStart / 256)
        STA pcH
        RTS
    }


    //********************************************************************************
    //* progStart:
    //*	Start execution
    //********************************************************************************

    progStart()
    {
        resetCursor();

        // Store first line number
        //	Remember, it's stored high byte first as the top-bit set indicates
        //	end of program text.

        LDY #0
        LDA [cursor], Y // Get first byte of program
        BMI fin // Top bit set is end, so no program
        STA hiLine
        INY
        LDA [cursor], Y
        STA loLine

        bumpCursor3(); // Line number + length byte

        INY
        STY runMod // Run mode = 1

        RTS

    fin:
        JMP progFin                 // port: his branch goes to progFin itself
    }



    //*********************************************************************************
    //* goto.s:
    //*	Code for GOTO, GOSUB, DO...UNTIL and FOR...NEXT, IF
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************





    //********************************************************************************
    //* doGoto:
    //*	Is GOTO. also used for GOSUB.
    //*    We enter here with the cursor pointing at the start of the stored
    //*    line-number of the target - high byte first.
    //********************************************************************************

    doGoto()
    {
        checkInt();

        LDA findlFlag // Did we find the line?
        BMI noGo

        // Emulate a bit of stmtNext here - move the line number into hiLine and loLine
        //	and bump the cursor

        LDY #0
        LDA [cursor], Y
        STA hiLine
        INY
        STY runMod // Set runMod to 1 -> running
        LDA [cursor], Y
        STA loLine

        bumpCursor3(); // Line number + length byte

        // Point I.L. to the next ilStatement handler

        LDA #(ilStatement / 256)
        STA pcH
        LDA #(ilStatement % 256)
        STA pcL

        RTS

    noGo:
        LDA #eNOGO
        JMP progErr
    }


    //********************************************************************************
    //* saveDo:
    //*	Save the cursor into the DO stack
    //********************************************************************************

    saveDo()
    {
        LDX doPtr
        CPX #doStackSize
        BEQ tooDeep

        LDA cursorL // Push low first
        STA doStack, X
        INX
        LDA cursorH
        STA doStack, X
        INX
        STX doPtr
        RTS

    tooDeep:
        LDA #eNEST
        JMP progErr
    }


    //********************************************************************************
    //* until:
    //*	The working part of the DO loop construct
    //********************************************************************************

    until()
    {
        checkInt();

        LDX doPtr // Get and check the do stack pointer
        BEQ noUntil

        LDA regAL // Check expression for zero.
        ORA regAH
        BEQ doContinue // 0 = FALSE => Re-Do the loop

        DEX // Not zero - pop the stack and return
        DEX
        STX doPtr
        RTS

    doContinue:                     // port: "continue" is a keyword
        LDA doStack-1, X // Get top of stack into Cursor, but don't pop it
        STA cursorH
        LDA doStack-2, X
        STA cursorL
        RTS

    noUntil:
        LDA #eUNTL
        JMP progErr
    }


    //********************************************************************************
    //* saveSub:
    //*	Save return address for GOSUB
    //********************************************************************************

    saveSub()
    {
        LDX sbrPtr
        CPX #sbrStackSize // Don't overflow...
        BEQ tooDeep

        LDA cursorL // Push low first
        STA sbrStack, X
        INX

        LDA runMod // Check run/edit
        BEQ intSub

        LDA cursorH
    saveSub3:
        STA sbrStack, X
        INX
        STX sbrPtr
        RTS

    intSub:
        LDA #0xFF // Push $FF if in immediate mode for return can cater for it
        BNE saveSub3

    tooDeep:
        LDA #eNEST
        JMP progErr
    }


    //********************************************************************************
    //* returnSub:
    //*	Return from subrutine
    //********************************************************************************

    returnSub()
    {
        LDX sbrPtr // Get and check the gosub stack pointer
        BEQ noSub

        DEX
        LDA sbrStack, X // Get top of stack into Cursor
        STA cursorH
        DEX
        LDA sbrStack, X
        STA cursorL
        STX sbrPtr

        // Test for negative

        LDA cursorH
        BMI retInt // Return in interactive mode...
        RTS

    retInt:
        LDA #0
        STA runMod // Make sure we're in interactive mode
        RTS

    noSub:
        LDA #eRTRN
        JMP progErr

    }


    //********************************************************************************
    //* saveFor:
    //*	Save a new FOR instance
    //********************************************************************************

    saveFor()
    {
        LDX forPtr
        CPX #forStackSize // Don't overflow...
        BEQ tooDeep

        // Pull data off the arithmetic stack and push it into the FOR stack.
        //	Var index, Limit-L, Linit-H, Step-L, Step-H, Cursor-L, Cursor-H

        LDY arithPtr

        LDA arithStack-7, Y // Variable index
        STA forStack, X
        INX

        LDA arithStack-4, Y // Limit L
        STA forStack, X
        INX

        LDA arithStack-3, Y // Limit H
        STA forStack, X
        INX

        LDA arithStack-2, Y // Step L
        STA forStack, X
        INX

        LDA arithStack-1, Y // Step H
        STA forStack, X
        INX

        LDA cursorL // Cursor location
        STA forStack, X
        INX
        LDA cursorH
        STA forStack, X
        INX

        STX forPtr

        // We leave the variable index and value on the ArithStack so it can be used by the > op.

        TYA
        SEC
        SBC #4
        STA arithPtr

        RTS

    tooDeep:
        LDA #eNEST
        JMP progErr
    }


    //********************************************************************************
    //* nextV:
    //*	Update the variable in RAM and on the forStack with the step value
    //*	and push the variable and end value onto the arithStack for a later
    //*	test ...
    //********************************************************************************

    nextV()
    {
        LDX forPtr
        BEQ noNext

        LDY arithPtr
        LDA arithStack-1, Y // Get variable index
        CMP forStack-7, X // Make sure the same as in the forStack
        BNE noFor

        DEC arithPtr

        // Add step to variable and store back into variable

        TAY // Variable index into Y
        CLC

        LDA forStack-4, X // Low byte of step
        ADC variablesL, Y // Add to variable
        STA variablesL, Y // And back in the variable

        LDA forStack-3, X // High
        PHA // ... tmp. store
        ADC variablesH, Y // Add to variable
        STA variablesH, Y

        // Push variable then limit into arith stack for a subsequent call to GTR

        LDX arithPtr

        // Push Variable

        LDA variablesL, Y
        STA arithStack, X
        INX

        LDA variablesH, Y
        STA arithStack, X
        INX

        // Push Limit

        LDY forPtr
        LDA forStack-6, Y
        STA arithStack, X
        INX
        LDA forStack-5, Y
        STA arithStack, X
        INX

        STX arithPtr

        // If the step is negative then invert the items on the stack

        PLA // Recover high byte of step
        BPL done

        LDY #4
    anon1:
        DEX
        LDA arithStack, X
        EOR #0xFF
        STA arithStack, X
        DEY
        BNE anon1

    done:
        RTS

    noNext:
        LDA #eNEXT
        JMP progErr

    noFor:
        LDA #eFOR
        JMP progErr
    }


    //********************************************************************************
    //* nextV1:
    //*	Update the variable in RAM and on the forStack with the step value
    //*	and push the variable and end value onto the arithStack for a later
    //*	test ...
    //********************************************************************************

    nextV1()
    {
        checkInt();

        LDA regAL // Get result of cmp...
        BEQ nextRedo // Not zero - look again.
        LDA forPtr
        SEC
        SBC #7 // Pop FOR stack
        STA forPtr

        RTS

    nextRedo:
        LDX forPtr // Get old Cursor off FOR stack

        LDA forStack-1, X
        STA cursorH
        LDA forStack-2, X
        STA cursorL
        RTS
    }


    //********************************************************************************
    //* doIF:
    //*	The test part of the IF statement - test for zero
    //********************************************************************************

    doIF()
    {
        LDA regAL
        ORA regAH
        TAY
        BEQ fail // Zero is false...
        RTS

        // Fail: Skip to the end of the line, but ...
        //	... note that we stop short and leave the CR to
        //	    stmtDone/stmtNext to deal with

    fail0:
        incCursor();
    fail:
        LDA [cursor], Y
        CMP #0x0D
        BNE fail0

        JMP stmtNext // return via stmtNxt
    }



    //*********************************************************************************
    //* findLine.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* findLine:
    //*	Search the program space for a line number stored in regA.
    //*	Set the cursor to the address in the program whos line is > or = to
    //*	the one we're searching for.
    //*	Set the top-bit of findFlag if exact line is NOT found.
    //*
    //* Note: Program line numbers are stored High byte first!
    //********************************************************************************

    findLine()
    {

        // Set cursor to start of text

        resetCursor();

    findLineLoop:
        LDY #0
        LDA [cursor], Y // Check high byte of line number...
        BMI inexact // Line numbers are positive and last byte of program is $FF

        // Test for exact

        CMP regAH
        BNE testGT
        INY
        LDA [cursor], Y // Low
        CMP regAL
        BNE testGT

        // We have an exact match,
        //	Set exact match flag and return

        LDA #0

    saveFlag:
        STA findlFlag
        RTS

    testGT:
        LDA regAH // Get high byte
        LDY #0
        CMP [cursor], Y
        BCC inexact
        BNE lower
        LDA regAL // Get low byte
        INY
        CMP [cursor], Y
        BCC inexact // if >=

        // Lower - move to the next line

    lower:
        LDY #2
        LDA [cursor], Y // Get line length byte
        CLC
        ADC cursorL
        STA cursorL
        BCC findLineLoop
        INC cursorH
        JMP findLineLoop

        // Inexact match:
        //	Set flag bit and return

    inexact:
        LDA #0x80
        JMP saveFlag

    }



    //*********************************************************************************
    //* error.s:
    //*	Error messages
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************



    //********************************************************************************
    //* errorMsgs:
    //********************************************************************************

    const byte[] errorMsgs = {
        "STM", 'T' | 0x80,          //   0
        "CHA", 'R' | 0x80,          //   1
        "SNT", 'X' | 0x80,          //   2
        "VAL", 'U' | 0x80,          //   3
        "EN", 'D' | 0x80,           //   4
        "NOG", 'O' | 0x80,          //   5
        "RTR", 'N' | 0x80,          //   6
        "NES", 'T' | 0x80,          //   7
        "NEX", 'T' | 0x80,          //   8
        "FO", 'R' | 0x80,           //   9
        "DIV", '0' | 0x80,          //  10
        "BR", 'K' | 0x80,           //  11
        "UNT", 'L' | 0x80,          //  12
        "BA", 'D' | 0x80,           //  13 - Bad program
        "FIL", 'E' | 0x80,          //  14 - port: LD, SV or CH could not do it
    };


    //********************************************************************************
    //* Error routine - first entry point is for syntax error.
    //*	else enter at progErr with code in A
    //*	Note: Error numbers are 0 through 13. (port: and 14)
    //*	(port: syntaxErr falls into progErr in his code; here it jumps.)
    //********************************************************************************

    syntaxErr()
    {
        LDA #eSNTX
        JMP progErr
    }

    progErr()
    {
        PHA                         // Temp. save
        TAY
        newLine();

        // Search the messages

        LDX #0
    next0:
        DEY
        BMI prError

        // Scan to the next one

    scanNext:
        LDA errorMsgs, X
        BMI next1
        INX
        BNE scanNext
    next1:
        INX                         // Skip over the last char of the last message
        BNE next0

        // Print

    prError:
        LDA errorMsgs, X
        BMI done
        putChar();
        INX
        BNE prError
    done:
        AND #0x7F                   // Strip top bit on last character
        putChar();

        // Print " ERROR" unless BRK...

        PLA
        CMP #eBRK
        BEQ skipErr

        LDA #(errorText % 256)
        LDY #(errorText / 256)
        putStr();

        // Test run/immediate mode

    skipErr:
        LDA runMod
        BEQ tidyUp                  // If immediate mode we end here.

        LDA #(atText % 256)
        LDY #(atText / 256)
        putStr();

        LDA loLine
        STA regAL
        LDA hiLine
        STA regAH
        pDec();

        // Jump to progFin to tidy up

    tidyUp:
        JMP progFin
    }



    //*********************************************************************************
    //* arith.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    // Tuning?

    // Makes MUL fractionally faster at the expense of code space.
    //	Adds 8 bytes.

    // FASTER_MUL	:= 1

    // Makes DIV fractionally faster at the expense of code space
    //	Adds 24 bytes.

    // FASTER_DIV	:= 1


    //********************************************************************************
    //* ADD:
    //*	Take top 2 items off the stack, add them, put the result back. Simples
    //*		s[1] := s[1] + s[0] ; sp--
    //********************************************************************************

    ADD()
    {
        LDX arithPtr

        CLC
        LDA arithStack-4, X
        ADC arithStack-2, X
        STA arithStack-4, X

        LDA arithStack-3, X
        ADC arithStack-1, X
        STA arithStack-3, X
        BVS ovf                     // port: overflow is copied in below

        DEX
        DEX
        STX arithPtr

        RTS

    ovf:
        overflow();
    }

    // port: inline, copied in where ADD, SUB and MUL branch to it
    overflow() inline
    {
        LDA #eVALU
        JMP progErr
    }


    //********************************************************************************
    //* SUB:
    //*	Take top 2 items off the stack, subtract them, put the result back.
    //*		s[1] := s[1] - s[0] ; sp--
    //********************************************************************************

    SUB()
    {
        LDX arithPtr

        SEC
        LDA arithStack-4, X // s[1] low
        SBC arithStack-2, X // s[0] low
        STA arithStack-4, X

        LDA arithStack-3, X // s[1] high
        SBC arithStack-1, X // s[0] high
        STA arithStack-3, X
        BVS ovf                     // port: overflow is copied in below

        DEX
        DEX
        STX arithPtr

        RTS

    ovf:
        overflow();
    }


    //********************************************************************************
    //* fixSigns:
    //*	Record and fix (make positive) the signs of the top 2 numbers
    //*	on the arith stack.
    //*	This is used in MUL and DIV/REM to (hopefully) make their code
    //*	easier to work as they then only have to work with positive numbers.
    //********************************************************************************

    fixSigns()
    {
        LDY #0 // Negative counter

        LDX arithPtr
        LDA arithStack-1, X // High
        BPL anon1 // ... is positive
        flipSign();
        INY

    anon1:
        DEX
        DEX
        LDA arithStack-1, X // High
        BPL anon2
        flipSign();
        INY

    anon2:
        STY num

        LDX arithPtr // Restore
        RTS
    }


    //********************************************************************************
    //* MUL
    //*	Take top 2 items off the stack, multiply them, put the result back.
    //*		s[1] := s[1] * s[0] ; sp--
    //********************************************************************************

    //* MUL_MB is an adaption of the multiply code written by Michael T. Barry
    //*	for his porting of VTL from the original 6800 version.


#ifdef USE_MUL_MB

    MUL()
    {

        fixSigns();

        // Copy stack items into regB and regC
        //	We do: TopOfStack := regB * regC

        LDA arithStack-4, X // Low
        STA regBL
        LDA arithStack-3, X // High
        STA regBH

        LDA arithStack-2, X // Low
        STA regCL
        LDA arithStack-1, X // High
        STA regCH

        LDA #0 // Zero the Product accumulator
#ifdef FASTER_MUL
        STA regAL
        STA regAH
#else 
        STA arithStack-4, X
        STA arithStack-3, X
#endif 

    mulLoop:
        LDA regCL // Exit early if regC = 0
        ORA regCH
        BEQ mulDone

        LSR regCH
        ROR regCL // regC /= 2
        BCC mul3

#ifdef FASTER_MUL
        CLC
        LDA regAL // product += regB
        ADC regBL
        STA regAL
        LDA regAH
        ADC regBH
        STA regAH
#else 
        CLC
        LDA arithStack-4, X // product += regB
        ADC regBL
        STA arithStack-4, X
        LDA arithStack-3, X
        ADC regBH
        STA arithStack-3, X
#endif 

        BCS ovf // Overflow?

    mul3:
        ASL regBL // regB *= 2
        ROL regBH
        BNE mulLoop
        LDA regBL // Loop until done
        BNE mulLoop
    mulDone:

        DEX // Drop old top of stack
        DEX
        STX arithPtr

#ifdef FASTER_MUL
        LDA regAL
        STA arithStack-2, X
        LDA regAH
        STA arithStack-1, X
#endif 

        LDA num
        AND #1
        BNE negate                  // port: flipSign is copied in below
        RTS

    ovf:
        overflow();
    negate:
        flipSignCode();
        RTS
    }

#else 


    //********************************************************************************
    //* MUL
    //*	Take top 2 items off the stack, multiply them, put the result back.
    //*		s[1] := s[1] * s[0] ; sp--
    //*
    //* Notes:
    //*	Assumes regB and regC are consecutive in RAM. These are used to hold the
    //*	32-bit result.
    //*	Result is calculated directly on the stack.
    //*	Algorithm is naive, but works well. Faster ones are out there...
    //********************************************************************************

    MUL()
    {

        // Check signs and make positive if needed

        fixSigns();

        // Zero the 32-bit result in regB, regC:
        //	Note: regB, regC must be consecutive in zero page.

        LDA #0 // Holds high byte of result
        STA regB+0
        STA regB+1
        STA regB+2
        STA regB+3

        LDY #15 // Loop counter

    mulLoop:
        LSR arithStack-1, X // regB+1		; 7	Rotate right from the top byte down
        ROR arithStack-2, X // regB+0		; 7	Bottom bit now in Carry
        BCC mul2 // 2.5	No carry
        // 	... else add regA into the result
        PHA // 2	Temp save
        CLC // 2
        LDA arithStack-4, X // regA+0		; 4
        ADC regB+2 // 4
        STA regB+2 // 4

        PLA // 2	Restore top byte
        ADC arithStack-3, X // regA+1		; 4

        // Ripple A (top word) and regB/2,1,0 down to the right

    mul2:
        ROR A // 2
        ROR regB+2 // 7
        ROR regB+1 // 7
        ROR regB+0 // 7

        // Multply step...

        DEY
        BNE mulLoop

        // Last iteration

        ROR A // 2
        ROR regB+2 // 7
        ROR regB+1 // 7
        ROR regB+0 // 7
        STA regB+3 // Store top byte

        // 32-bit result now in regB,regC
        // .... copy bottom 16-bits to top of stack, discarding overflow
        //	fixup the sign of the result and we're done.

        LDA regB+0 // Low byte
        STA arithStack-4, X
        LDA regB+1 // High byte
        STA arithStack-3, X

        // Lets check for overflow ...

        LDA regB+2
        ORA regB+3
        BNE overflow

        DEX
        DEX
        STX arithPtr

        LDA num
        AND #1
        BNE negate                  // port: flipSign is copied in below
        RTS
    negate:
        flipSignCode();
        RTS
    }
#endif 


    //********************************************************************************
    //* NEG:
    //*	Negate the top item on the stack
    //*		s[0] := - s[0]
    //********************************************************************************

    NEG()
    {
        LDX arithPtr // And simply fall into ... (port: a copy of flipSign)
        flipSignCode();
        RTS
    }


    //********************************************************************************
    //* flipSign:
    //*	change the sign of the value at the top of the stack from positive
    //*	to negative or vice versa.
    //********************************************************************************

    flipSign()
    {
        flipSignCode();
        RTS
    }

    // port: flipSign's code, copied where his code falls or branches into flipSign
    flipSignCode() inline
    {

        // 6502 Optimised way:
        //	= 2^N - X
        //	Where N is the number of bits we're using and X is the input number
        //	So we need 17 bits - which in the 6502 world the carry flag efectively
        //	gives us while subtract is defned as invert and add, so ...

        SEC
        LDA #0
        SBC arithStack-2, X // Low
        STA arithStack-2, X

        LDA #0
        SBC arithStack-1, X // High
        STA arithStack-1, X

        // Classic way:
        //	= Flip the bits and add 1:

        //	clc
        //	lda	arithStack-2,x	; s[0] low
        //	eor	#$FF		; ... invert
        //	adc	#1		; ... add 1
        //	sta	arithStack-2,x
        //
        //	lda	arithStack-1,x	; s[0] high
        //	eor	#$FF		; ... Invert
        //	adc	#0		; ... add carry
        //	sta	arithStack-1,x

    }



    //********************************************************************************
    //* DIV
    //*	Take top 2 items off the stack, divide them, put the result back.
    //*		s[1] := s[1] / s[0] ; sp--
    //*
    //* Notes:
    //*	Assumes regB and regC are consecutive in RAM. These are used to hold the
    //*	32-bit result.
    //*	Result is calculated directly on the stack.
    //*	Algorithm is naive, but works well. Faster ones are out there...
    //********************************************************************************

    // port: inline, copied in at remDiv's branch to it
    div0() inline
    {
        LDA #eDIV0
        JMP progErr
    }


    //********************************************************************************
    // remDiv:
    //	Common code for both the REM and DIV opcodes
    //********************************************************************************

    // port: an inline method (div2 is the end of the if)
    divStep() inline
    {

#ifdef FASTER_DIV
        ASL regB+0 // arithStack-4,x	; regB+0		; Shift high bit of B into remainder
        ROL regB+1 // arithStack-3,x	; regB+1
        ROL regC+0
        ROL regC+1

        LDA regC+0
        SEC
        SBC regA+0 // arithStack-2,x	; regA+0
        STA temp0
        LDA regC+1
        SBC regA+1 // arithStack-1,x	; regA+1
        if (C)
        {
            STA regC+1
            LDA temp0
            STA regC+0
            INC regB+0 // arithStack-4,x	; regB+0
        }
#else 
        ASL arithStack-4, X // regB+0		; Shift high bit of B into remainder
        ROL arithStack-3, X // regB+1
        ROL regC+0
        ROL regC+1

        LDA regC+0
        SEC
        SBC arithStack-2, X // regA+0
        STA temp0
        LDA regC+1
        SBC arithStack-1, X // regA+1
        if (C)
        {
            STA regC+1
            LDA temp0
            STA regC+0
            INC arithStack-4, X // regB+0
        }
#endif 

    }

    remDiv()
    {

        // Check signs and make positive if needed

        fixSigns();

        // Check for div0

        LDA arithStack-2, X
        ORA arithStack-1, X
        BEQ divZero

        // regC is used to hold the remainder

        LDA #0
        STA regC+0
        STA regC+1

        // Move stack into regA and regB for speed

#ifdef FASTER_DIV
        LDA arithStack-4, X
        STA regB+0
        LDA arithStack-3, X
        STA regB+1
        LDA arithStack-2, X
        STA regA+0
        LDA arithStack-1, X
        STA regA+1
#endif 

        // Perform the division steps

        LDY #16
    anon3:
        divStep();
        DEY
        BNE anon3

        // Result of division is in regB, the remainder in regC

        DEX
        DEX
        STX arithPtr

        RTS

    divZero:
        div0();
    }


    //********************************************************************************
    // DIV
    //	A := B / A
    //********************************************************************************


    DIV()
    {
        remDiv();

        // Result in regB, so ...

#ifdef FASTER_DIV
        LDA regBL
        STA arithStack-2, X
        LDA regBH
        STA arithStack-1, X
#endif 

        // Check/Fix sign

        LDA num
        AND #1
        BNE negate                  // port: flipSign is copied in below
        RTS
    negate:
        flipSignCode();
        RTS
    }


    //********************************************************************************
    // MOD:
    //	A := B % A (remainder)
    //********************************************************************************

    MOD()
    {
        remDiv();

        // Remainder in regC, so

        LDA regCL
        STA arithStack-2, X
        LDA regCH
        STA arithStack-1, X

        // Check/Fix sign

        LDA num
        AND #1
        BNE negate                  // port: flipSign is copied in below
        RTS
    negate:
        flipSignCode();
        RTS
    }


    //********************************************************************************
    //* getRnd
    //*	Return the next pseudo random number
    //********************************************************************************

    getRnd()
    {
        CLC
        LDA #17 // Any odd value
        ADC rndX
        STA rndX
        ADC rndY
        STA rndY
        ASL A
        ADC rndX
        TAY
        EOR rndX

        // Push into stack

        LDX arithPtr
        STA arithStack+0, X
        TYA
        AND #0x7F
        STA arithStack+1, X
        INX
        INX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* seedRnd
    //*	Seed the PRNG..
    //********************************************************************************

    seedRnd()
    {
        LDA regAL
        STA rndX
        LDA regAH
        STA rndY
        RTS
    }



    //*********************************************************************************
    //* relationals.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* Relational operators.
    //*	EQ, NEQ, LSS, LEQ, GTR, GEQ
    //********************************************************************************

    // Some local flag bits..

    const byte fEQ = 0x01;
    const byte fLT = 0x02;
    const byte fGT = 0x04; // Not used at present


    //********************************************************************************
    //* This optimises the = and <> tests at the expensse of 7 bytes of RAM.
    //*	Is it worth those 7 bytes? Hm...
    //********************************************************************************


#ifdef OPTIMISE_EQ_TEST
    testEq()
    {

        LDX arithPtr // Get arith stack pointer

        LDA arithStack-4, X
        CMP arithStack-2, X
        BNE ret
        LDA arithStack-3, X
        CMP arithStack-1, X
    ret:
        RTS
    }
#endif 


    //********************************************************************************
    //* NEQ:
    //*	Not equal
    //********************************************************************************

    NEQ()
    {

#ifdef OPTIMISE_EQ_TEST
        testEq();
        BNE isTrue
        BEQ isFalse
#else 
        multiCmp();
        AND #fEQ
        BEQ isTrue
        BNE isFalse
#endif 

        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }

    //********************************************************************************
    //* EQ:
    //*	Equal to
    //********************************************************************************

    EQ()
    {

#ifdef OPTIMISE_EQ_TEST
        testEq();
        BEQ isTrue
        //	bne	false			; Fall into false
#else 
        multiCmp();
        AND #fEQ
        BNE isTrue // Zero flag is set
        BEQ isFalse
#endif 

        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }


    //********************************************************************************
    //* The return shenanigans.
    //********************************************************************************

    // port: "false", "true" and "pushResult" are labels in each test (see NEQ); this is
    //	pushResult's code
    pushResultCode() inline
    {
        STA arithStack-4, X // low byte
        LDA #0
        STA arithStack-3, X // High

        DEX // Adjust arith stack pointer
        DEX
        STX arithPtr

        // Return via ilReturn

        JMP ilReturn
    }


    //********************************************************************************
    //* LSS:
    //*	Less than
    //********************************************************************************

    LSS()
    {
        multiCmp();
        AND #(fLT | fEQ)
        CMP #fLT
        BEQ isTrue
        BNE isFalse
        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }


    //********************************************************************************
    //* LEQ:
    //*	Less than or equal to.
    //********************************************************************************

    LEQ()
    {
        multiCmp();
        AND #(fLT | fEQ)
        BNE isTrue
        BEQ isFalse
        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }


    //********************************************************************************
    //* GTR:
    //*	Greater than
    //********************************************************************************

    GTR()
    {
        multiCmp();
        AND #(fLT | fEQ)
        BEQ isTrue
        BNE isFalse
        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }


    //********************************************************************************
    //* GEQ:
    //*	Greater than or equal
    //********************************************************************************

    GEQ()
    {
        multiCmp();
        AND #fLT
        BEQ isTrue
        BNE isFalse
        // port: the return shenanigans (below), copied into each test
    isFalse:
        LDA #0
        BEQ pushResult
    isTrue:
        LDA #1
    pushResult:
        pushResultCode();
    }


    //********************************************************************************
    //* multiCmp:
    //*	Routime to do all the tests at once and set bits in
    //*	a register.
    //*	Return the result in A.
    //********************************************************************************

    multiCmp()
    {

        LDX arithPtr // Get arith stack pointer

        // Now, run a series of compares to set various flags...

        LDA #0
        STA num

        //  Start by subtracting

        SEC
        LDA arithStack-4, X
        SBC arithStack-2, X
        STA regAL
        LDA arithStack-3, X
        SBC arithStack-1, X
        STA regAH

        // Test for zero

        ORA regAL
        BNE notZero
        LDA #fEQ
        STA num
    notZero:

        // Test for <

        LDA num
        LDY regAH
        BPL notLt

        // The result was negative, so LT, ...

        ORA #fLT
        STA num
    notLt:
        RTS
    }



    //*********************************************************************************
    //* logic.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* Logical operators.
    //*	AND, OR and NOT
    //********************************************************************************


    //********************************************************************************
    //* AND:
    //*	Also has all the return shenanigans.
    //********************************************************************************

    andOP()
    {
        LDX arithPtr
        LDA arithStack-2, X // Low
        AND arithStack-4, X // Low
        STA arithStack-4, X

        LDA arithStack-1, X // Low
        AND arithStack-2, X // Low
        STA arithStack-2, X // ... and fall into (port: a copy of aoRet)
        aoRetCode();
        RTS
    }

    aoRet()
    {
        aoRetCode();
        RTS
    }

    // port: aoRet's code, copied where andOP falls into it
    aoRetCode() inline
    {
        DEX
        DEX
        STX arithPtr
    }


    //********************************************************************************
    //* OR:
    //********************************************************************************

    orOP()
    {
        LDX arithPtr
        LDA arithStack-2, X // Low
        ORA arithStack-4, X // Low
        STA arithStack-4, X

        LDA arithStack-1, X // Low
        ORA arithStack-2, X // Low
        STA arithStack-2, X

        JMP aoRet
    }


    //********************************************************************************
    //* EOR:
    //********************************************************************************

    eorOP()
    {
        LDX arithPtr
        LDA arithStack-2, X // Low
        EOR arithStack-4, X // Low
        STA arithStack-4, X

        LDA arithStack-1, X // Low
        EOR arithStack-2, X // Low
        STA arithStack-2, X

        JMP aoRet
    }


    //********************************************************************************
    //* NOT:
    //*	Logical NOT - 0 -> 1 and anything non-zero -> 0
    //* NOTE:
    //*	This used to be a Ones compliment operation...
    //********************************************************************************

    notOP()
    {
        LDX arithPtr

        LDA arithStack-2, X // Low
        ORA arithStack-1, X // High
        BEQ ret1

        // Non-zero (true), so return 0 (false)

        LDA #0
        STA arithStack-1, X // High
    notOP1:
        STA arithStack-2, X // Low
        RTS

        // Zero (false), so return 1 (true)

    ret1:
        STA arithStack-1, X // High
        LDA #1
        BNE notOP1
    }



    //*********************************************************************************
    //* string.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* putString:
    //*	String constant assignment.
    //*	Handles:
    //*	  $ factor = "string"
    //********************************************************************************

    putString()
    {
        LDY #0
    putLoop:
        LDA [cursor], Y // Get character from program text
        incCursor();
        CMP #'"' // end?
        BEQ stringEnd
        CMP #0x0D // Make sure it's not a CR (end of prog. line)
        BEQ strOops

        STA [regA], Y
        INC regAL
        BNE putLoop
        INC regAH
        BNE putLoop

    stringEnd:
        LDA #0x0D // Append CR to string and return
        STA [regA], Y
        RTS

    strOops:
        LDA #eEND
        JMP progErr
    }


    //********************************************************************************
    //* moveString:
    //*	Move String
    //*	Handles:
    //*	  $ factor = $ factor
    //*	Uses regB and regC.
    //********************************************************************************

    moveString()
    {
        LDX arithPtr
        LDA arithStack-4, X
        STA regBL
        LDA arithStack-3, X
        STA regBH
        LDA arithStack-2, X
        STA regCL
        LDA arithStack-1, X
        STA regCH

        LDY #0
    nextByte:                       // port: "loop" is a keyword
        LDA [regC], Y
        STA [regB], Y
        CMP #0x0D
        BEQ done
        INY
        BNE nextByte

    done:
        DEX
        DEX
        DEX
        DEX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* iString:
    //*	Input a string
    //*	Handles:
    //*	  INPUT $ factor
    //*	Input buffer in Cursor, destination in regA, CR terminated.
    //********************************************************************************


    iString()
    {
        LDY #0xFF
    nextByte:                       // port: "loop" is a keyword
        INY
        LDA [cursor], Y
        STA [regA], Y
        CMP #0x0D
        BNE nextByte
        RTS
    }



    //*********************************************************************************
    //* input.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************



    //********************************************************************************
    //* doGetChar:
    //*	Get a single character from the keyboard and push it into the stack
    //*	... GET A
    //********************************************************************************

    doGetChar()
    {
        getChar();

        LDX arithPtr
        STA arithStack, X // Low byte
        INX
        LDA #0
        STA arithStack, X // High
        INX
        STX arithPtr
        RTS
    }


    //********************************************************************************
    //* doGetLine:
    //*	Prompt and read in a line of text.
    //*	Returns with the cursor set to the start address.
    //********************************************************************************

    doGetLine()
    {
        LDA runMod // Check run/interactive mode:
        BEQ interactive
        LDA #'?' // Running, so INPUT statement, so ? prompt
        BNE anon1
    interactive:
        LDA #'>' // Interactive prompt
    anon1:
        getLine(); // Call system getLine with prompt
        LDA runMod                  // port: a line typed at the prompt (or LD) in upper case
        BNE noFold
        foldLine();
    noFold:

        LDA #(lineInput % 256) // Set cursor to start of input buffer
        STA cursorL
        LDA #(lineInput / 256)
        STA cursorH

        RTS
    }



    //*********************************************************************************
    //* print.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* pDec:
    //*	Print signed decimal number in regA
    //*	See: Mike B's code at:
    //*	   http://forum.6502.org/viewtopic.php?f=2&t=4894&start=15#p87300
    //********************************************************************************

    pDec()
    {

        // Make +ve if it's -ve

        LDA regAH
        BPL anon1

        SEC // Subtract from 0. See flipSign in arith.s
        LDA #0
        SBC regAL
        STA regAL
        LDA #0
        SBC regAH
        STA regAH

        LDA #'-'
        putChar();

    anon1:
        LDA variablesL+0 // Get width from the @ variable
        AND #0x7F // Sanity/Stupidty
        STA num

        LDA #0 // stack sentinel
        PHA // push sentinel
    pDec2:
        LDA #0 // init remainder
        CLV // init "not done" flag
        LDY #16 // bit width of argument
    pDec3:
        CMP #(10/2) // divide argument by 10
        BCC pDec4
        SBC #(10/2+128) // set "not done" flag for
        SEC //   quotient > 0
    pDec4:
        ROL regAL // when inner loop is done,
        ROL regAH //   argument /= 10 ...
        ROL A //   ... and A = remainder
        DEY
        BNE pDec3 // loop until done dividing
        ORA #'0' // xlate remainder to ascii
        BRA pushDigit // naked cmp abs opcode (port: a BRA over the LDA, as the CMP skipped it)
    pDecPad:
        LDA #' ' // Pad character
    pushDigit:
        PHA // push digit or pad char
        DEC num // update output char count
        BVS pDec2 // loop until quotient == 0
        BPL pDecPad // pad any remaining width
        PLA
    pDecOut:
        putChar(); // output reversed digits
        PLA
        BNE pDecOut // until sentinel is popped

        RTS
    }


    //********************************************************************************
    //* pHex:
    //*	Print hex number in regA
    //********************************************************************************

    // The cunningPlan saves 13 bytes....


    pHex()
    {
        LDA regAH
        oHex8();
        LDA regAL // Fall into... (port: jumps)
        JMP oHex8
    }

    oHex8()
    {
        PHA // Temp. save
        LSR A // A := A >> 4
        LSR A
        LSR A
        LSR A
        oHex4(); // Print top 4 bits as hex
        PLA // Restore A and fall into ... (port: jumps)
        JMP oHex4
    }

    oHex4()
    {
        AND #0x0F

#ifdef cunningPlan
        SED
        CLC
        ADC #0x90 // Yields $90-$99 or $00-$05
        ADC #0x40 // Yields $30-$39 or $41-$46
        CLD
        JMP putChar
#else 
        TAY
        LDA hexTable, Y
        JMP putChar // and return
#endif 
    }

#ifndef cunningPlan
    const byte[] hexTable = { "0123456789ABCDEF" };
#endif


    //********************************************************************************
    //* pStringV:
    //*	Print memory as a string.
    //*	  PRINT $ factor
    //*	Note: Strings are zero or CR terminated.
    //********************************************************************************

    pStringV()
    {
        LDY #0
    nextByte:                       // port: "loop" is a keyword
        LDA [regA], Y
        BEQ done
        CMP #0x0D
        BEQ done
        putChar();
        INY
        BNE nextByte
    done:
        RTS
    }


    //********************************************************************************
    //* pStringP:
    //*	Print string in program text
    //*	  PRINT "string"
    //********************************************************************************

    pStringP()
    {
        LDY #0
    pStringP1:
        LDA [cursor], Y // Fetch the character
        CMP #'"' // Terminating quote?
        BEQ anon2
        CMP #0x0D // CR is error - ran off the end of the line
        BEQ error
        putChar();
        incCursor(); // Next character
        JMP pStringP1

    anon2:
        incCursor(); // Skips the trailing "
        RTS

    error:
        LDA #eEND
        JMP progErr
    }


    //********************************************************************************
    //* vdu:
    //*	Output a character
    //********************************************************************************

    vdu()
    {
        LDA regAL
        JMP putChar
    }



    //*********************************************************************************
    //* list.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* listProg:
    //*	List a program.
    //*	Lists the entire program - no way to just list a line or 2 yet.
    //********************************************************************************

    listProg()
    {
        resetCursor();

        // Force print width to 5 (Store 4 in the @ variable)

        LDA #4
        STA variablesL+0

        // Check for end..

    listLoop:
        LDY #0
        LDA [cursor], Y // Get high byte of line number
        BPL anon1 // Top bit set is probably $FF which is end of text market

        RTS

        // Store line number in regA and call pDec directly

    anon1:
        STA regAH
        INY
        LDA [cursor], Y // Get low byte
        STA regAL

        pDec();
        LDA #' ' // Followed by a space
        putChar();

        LDY #3 // pDec corrupts X & Y. This takes to first byte of line.

    printLine:
        LDA [cursor], Y
        CMP #0x0D // CR, end of line?
        BEQ eol
        putChar();
        INY
        BNE printLine

    eol:
        newLine();
        INY // Jump over the CR

        // Set the cursor to the current (cursor),y location:

        CLC
        TYA
        ADC cursorL
        STA cursorL
        BCC anon2
        INC cursorH
    anon2:

        JMP listLoop
    }



    //*********************************************************************************
    //* editor.s:
    //*********************************************************************************

    //********************************************************************************
    //* This file is part of gibl:							*
    //*	Gordons Interactive Basic Language                                      *
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;	*
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP	*
    //*    system.									*
    //*										*
    //*    gibl is distributed under a "Source Available" license.			*
    //*	It is NOT Open source and must not be treated as such.			*
    //*										*
    //*    See the file LICENSE for details.						*
    //*										*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson				*
    //********************************************************************************




    //********************************************************************************
    //* editor:
    //*	Insert/Replace/Delete a line in the program text.
    //********************************************************************************
    //* Pointer to line buffer is in svCursor.
    //* Cursor points to the insertion point in the text.
    //*
    //* Each line is stored in the following format:
    //*    Two bytes containing the line number (in binary, high byte first)
    //*    One byte containing the length.
    //*    The line text itself terminated by a CR.
    //*    The last line is followed by $FF
    //********************************************************************************

    editor()
    {

        // Copy line number out of regA into hiLine/loLine

        LDA regAL
        STA loLine
        LDA regAH
        STA hiLine

        // Get line length

        LDX #4 // Start at 4 - line number, len, CR
        LDY #0
    anon1:
        LDA [svCursor], Y
        CMP #0x0D
        BEQ anon2
        INX
        INY
        BNE anon1
    anon2:

        // If length is 4 and not an exact match from FLBL above, then we can return
        //	(Trying to delete a non-existant line)

        CPX #4
        BNE notEmptyLine

        // OK. Length is 4. Was it an exact match?

        LDA findlFlag
        BPL exact4

        // Not an exact match, so trying to delete a non-existant line, so...

        RTS

        // It's a zero length line that exists, so ...

    exact4:
        deleteLine();
        RTS

        // Line length not 4, so...

    notEmptyLine:
        LDA findlFlag // If line does not exists then we insert new, else ...
        BMI doInsert
        deleteLine(); // ... and fall into insert
    doInsert:
        JMP insertNew               // port: the fall into insertNew
    }


    //********************************************************************************
    //* insertNew:
    //*	Insert a new line
    //********************************************************************************

    insertNew()
    {

        // Make space for the new line

        // cursor points to the first byte of RAM to use,
        //	'top' is stored in topL/topH

        // Copy top to regB

        LDA topL
        STA regBL
        LDA topH
        STA regBH

        // regC = Line length + regB

        CLC
        TXA
        ADC regBL
        STA regCL
        LDA regBH
        ADC #0
        STA regCH

        // New Top is regC

        LDA regCL
        STA topL
        LDA regCH
        STA topH

        // Move upwards in reverse from regB to regC until regB = the cursor position.

        LDY #0
    nextByte:
        LDA [regB], Y
        STA [regC], Y

        LDA regBL
        CMP cursorL
        BEQ testHi
    decs:
        LDA regBL
        BNE anon3
        DEC regBH
    anon3:
        DEC regBL

        LDA regCL
        BNE anon4
        DEC regCH
    anon4:
        DEC regCL

        JMP nextByte

    testHi:
        LDA regBH
        CMP cursorH
        BNE decs

        // Now, copy the line into @cursor ...
        // Copy line number and length
        //	Remember - line number is stored HIGH byte first.

        LDY #0
        LDA hiLine
        STA [cursor], Y
        INY
        LDA loLine
        STA [cursor], Y
        INY
        TXA // Length
        STA [cursor], Y

        //; Optimise - copy until CR?
        DEX // Remove the +4 we started with
        DEX
        DEX
        DEX

        // Adjust cursor so we have a zero index

        CLC
        LDA cursorL
        ADC #3
        STA cursorL
        BCC anon5
        INC cursorH
    anon5:

        LDY #0
    anon6:
        LDA [svCursor], Y // Input
        STA [cursor], Y // Store
        INY
        DEX
        BPL anon6

        RTS
    }


    //********************************************************************************
    // deleteLine:
    //	Delete the line at the cursor...
    //********************************************************************************

    deleteLine()
    {

        // Move from cursor+len to cursor until we hit the FF
        //	subract len from top

        LDY #2
        LDA [cursor], Y // Get len
        TAY

        // Copy cursor to regB and cursor+len into regC

        LDA cursorL
        STA regBL
        LDA cursorH
        STA regBH

        TYA
        CLC
        ADC cursorL
        STA regCL
        LDA cursorH
        ADC #0
        STA regCH

        LDY #0
    copyLoop:
        LDA [regC], Y
        STA [regB], Y
        CMP #0xFF
        BEQ copyDone

        INC regCL
        BNE anon7
        INC regCH
    anon7:
        INC regBL
        BNE anon8
        INC regBH
    anon8:
        BNE copyLoop

        // regB is the new top

    copyDone:
        LDA regBL
        STA topL
        LDA regBH
        STA topH

        // and we're done

        RTS
    }


}

program Folio
{
    // folio: the Folio language at the board's prompt (Applets/Folio/Docs/Folio.md).
    //
    //   folio name     opens the image "name" (made if it is missing), then the "> " prompt
    //
    // At the prompt: "var name : type" (a global), "def name(a : type, ...) : type" ... "end"
    // (compiled into its own page at once, and the image saved), "list [name]", "run" (saves,
    // then the shell runs "vm name" and "folio name" again) and "quit". The image is an ordinary
    // VM program that vm runs; the source, the names and the globals follow its code (Image.asm).

    #define CPU_65C02S
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Serial"
    uses "../VM/OpCodes"

    uses "Lexer"
    uses "Names"
    uses "Image"
    uses "Expr"
    uses "Flow"
    uses "Tasks"
    uses "Files"
    uses "Compile"

    // ---- Zero page (0x60-0xD5) -----------------------------------------------------------------

    // The heap blocks (setUp): seven pointers in this order
    const byte SrcBuf    = 0x60;   // a line typed, or a function's source (SrcMax bytes)
    const byte SrcBufL   = 0x60;
    const byte SrcBufH   = 0x61;
    const byte CodeBuf   = 0x62;   // the code of the function being compiled (256 bytes)
    const byte CodeBufL  = 0x62;
    const byte CodeBufH  = 0x63;
    const byte StrBuf    = 0x64;   // its strings, placed after its code at the end (256 bytes)
    const byte StrBufL   = 0x64;
    const byte StrBufH   = 0x65;
    const byte FixBuf    = 0x66;   // the places to fill in: strings (32), returns (32), breaks (32); then LoopBuf
    const byte FixBufL   = 0x66;
    const byte FixBufH   = 0x67;
    const byte GTab      = 0x68;   // the globals' records (MaxGlobals x 32 bytes)
    const byte GTabL     = 0x68;
    const byte GTabH     = 0x69;
    const byte FTab      = 0x6A;   // the functions' records (MaxFunctions x 32 bytes)
    const byte FTabL     = 0x6A;
    const byte FTabH     = 0x6B;
    const byte LTab      = 0x6C;   // the arguments and locals of the function being compiled
    const byte LTabL     = 0x6C;
    const byte LTabH     = 0x6D;

    const byte Rec       = 0x6E;   // a record (Names.Point, Names.Find)
    const byte RecL      = 0x6E;
    const byte RecH      = 0x6F;
    const byte FRec      = 0x70;   // the record of the function being compiled
    const byte FRecL     = 0x70;
    const byte FRecH     = 0x71;
    const byte Ptr       = 0x72;   // scratch pointer
    const byte PtrL      = 0x72;
    const byte PtrH      = 0x73;
    const byte SrcLenL   = 0x74;   // bytes in SrcBuf
    const byte SrcLenH   = 0x75;
    const byte Pos       = 0x76;   // the lexer's place
    const byte PosL      = 0x76;
    const byte PosH      = 0x77;
    const byte TokValL   = 0x78;   // a number's value, or where a string starts (after its quote)
    const byte TokValH   = 0x79;
    const byte CodeLenL  = 0x7A;   // bytes of code so far (more than 255: too big, still counted)
    const byte CodeLenH  = 0x7B;
    const byte StrLenL   = 0x7C;   // bytes of strings so far
    const byte StrLenH   = 0x7D;
    const byte CntL      = 0x80;   // scratch count
    const byte CntH      = 0x81;
    const byte ReadL     = 0x82;   // the load's place in FileDataBuffer
    const byte ReadH     = 0x83;
    const byte GCount    = 0x84;   // globals
    const byte GUsed     = 0x85;   // bytes of the globals page in use
    const byte FCount    = 0x86;   // functions
    const byte LCount    = 0x87;   // arguments and locals of the function being compiled
    const byte TokType   = 0x88;   // Token
    const byte TokKw     = 0x89;   // Kw: the keyword a name is, or 0
    const byte LineNo    = 0x8A;   // the line of the function's source (0 at the prompt)
    const byte SavedSP   = 0x8B;   // the stack at the start of a command: an error goes back to it
    const byte NextLocal = 0x8D;   // the offset of the next local (0, then down)
    const byte FixCount  = 0x8E;
    const byte Slot      = 0x8F;   // the function being compiled
    const byte NewFn     = 0x90;   // 1 while a new function is compiled (it is not counted yet)
    const byte Restore   = 0x91;   // 1: an error puts Backup back into FRec (a redefinition)
    const byte Kind      = 0x92;   // what Names.Lookup found: Found
    const byte FnIdx     = 0x93;   // the function it found
    const byte Tmp       = 0x94;
    const byte Tmp2      = 0x95;
    const byte LastKey   = 0x96;
    const byte LineLen   = 0x97;
    const byte Depth     = 0x98;
    const byte EndedRet  = 0x99;   // the last statement was a return
    const byte Op        = 0x9D;
    const byte AsgType   = 0x9E;   // the variable an assignment stores to
    const byte AsgOff    = 0x9F;
    const byte AsgKind   = 0xA0;
    const byte AsgOp     = 0xA1;
    const byte CId       = 0xA2;   // a call: the function's ID, its type, its argument bytes,
    const byte CRet      = 0xA3;   // the sizes of the arguments still to come (bit 0 next: a byte)
    const byte CBytes    = 0xA4;   // and how many there are
    const byte CMask     = 0xA5;
    const byte CLeft     = 0xA6;
    const byte RetCount  = 0xA9;   // returns that branch to the epilogue (their operands at FixBuf + 32)
    const byte NewCount  = 0xAA;   // globals being declared (Names.Globals)

    // A value (Expr.asm): its Desc, its type (Kw.Byte ... Kw.Ptr), its offset (a variable) or the
    // constant. The left of an operator, or of a comparison, the same way in LKind ... LeftH.
    const byte VKind     = 0xAB;
    const byte VType     = 0xAC;
    const byte VOff      = 0xAD;
    const byte ConstL    = 0xAE;
    const byte ConstH    = 0xAF;
    const byte LKind     = 0xB0;
    const byte LType     = 0xB1;
    const byte LOff      = 0xB2;
    const byte Left      = 0xB3;
    const byte LeftL     = 0xB3;
    const byte LeftH     = 0xB4;
    const byte Ctx       = 0xB5;   // 1: the value goes into a byte (+ and - can be byte sums), 2: a word
    const byte CmpOp     = 0xB6;   // a comparison (Flow.asm): Cmp, CmpNeg 1 for its opposite,
    const byte CmpNeg    = 0xB7;
    const byte CmpKind   = 0xB8;   // 1 while it is still to be made (L* and V*), 0: a 0 or 1 on the stack
    const byte BreakCount = 0xB9;
    const byte LoopDepth = 0xBA;   // the loops the statement is in (their state in LoopBuf)
    const byte Dir       = 0xBB;   // a branch: 0 forward (filled in later), 1 back to Target
    const byte Target    = 0xBC;
    const byte When      = 0xBD;   // a conditional branch is taken when the condition is this (1 true)
    const byte LoopBuf   = 0xBE;   // FixBuf + 96: 8 loops x 32 bytes
    const byte LoopBufL  = 0xBE;
    const byte LoopBufH  = 0xBF;
    const byte Want      = 0xC0;
    const byte ResType   = 0xC1;
    const byte Tmp3      = 0xC2;
    const byte IsTask    = 0xC3;   // 1 while a task is compiled
    const byte TaskBase  = 0xC4;   // its variables' first byte in the globals page
    const byte TaskNext  = 0xC5;   // and the next free one
    const byte HidKind   = 0xC6;   // Desc.Local, or Desc.Global in a task: where AllocLocal put it
    const byte Feed      = 0xC7;
    const byte FeedL     = 0xC7;   // load: the next line of the file in memory, and its end
    const byte FeedH     = 0xC8;
    const byte FeedEndL  = 0xC9;
    const byte FeedEndH  = 0xCA;
    const byte FeedOn    = 0xCB;   // 1: lines come from the file, not the console
    const byte Batch     = 0xCC;   // 1: the image is saved at the end, not after each change
    const byte BlockL    = 0xCD;   // the file's block
    const byte BlockH    = 0xCE;
    const byte HaveName  = 0xCF;   // 1: FRec is the function being compiled (errors name it)
    const byte TokStart  = 0xD0;
    const byte TokStartL = 0xD0;   // where the token starts
    const byte TokStartH = 0xD1;
    const byte What      = 0xD2;   // an error's thing: the string it names
    const byte WhatL     = 0xD2;
    const byte WhatH     = 0xD3;
    const byte CName     = 0xD4;   // the name of the function a call is to
    const byte CNameL    = 0xD4;
    const byte CNameH    = 0xD5;
    const byte RenameOf  = 0xD6;   // 1 + the function the next new name takes over (a rename in EDIT)
    const byte OldIdx    = 0xD7;   // the function edited, when renamed
    const byte FirstKw   = 0xD8;   // folio.tmp's first word
    const byte StepLen   = 0xD9;   // a for's step (INCLW 2, ADDLL 3 bytes) just emitted, which its BLELR test can take in
    const byte StepEnd   = 0xDA;   // CodeLenL after it
    const byte StoreOn   = 0xDB;   // 1: the code ends with an assignment's POPLW, which a PUSHLW of it can make STLW
    const byte StoreEnd  = 0xDC;   // CodeLenL after it
    const byte Push2On   = 0xDD;   // 1: the code ends with a PUSHLW, which a second PUSHLW can make PUSH2LW
    const byte Push2End  = 0xDE;   // CodeLenL after it

    // ---- Limits --------------------------------------------------------------------------------

    const uint SrcMax       = 2048;   // a function's source
    const byte MaxGlobals   = 64;
    const byte MaxFunctions = 100;
    const byte MaxLocals    = 32;
    const byte MaxArgs      = 8;

    const byte[] blockSizes = { SrcMax % 256, SrcMax / 256, 0, 1, 0, 1, 0x60, 1,
                                (MaxGlobals * 32) % 256, (MaxGlobals * 32) / 256,
                                (MaxFunctions * 32) % 256, (MaxFunctions * 32) / 256,
                                (MaxLocals * 32) % 256, (MaxLocals * 32) / 256 };

    // ---- Buffers in the program ----------------------------------------------------------------

    const byte[] NameBuf   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] Backup    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] ImageName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // ---- Messages ------------------------------------------------------------------------------

    const string msgUsage     = "usage: folio name\n";
    const string msgFolio     = "folio: ";
    const string msgFunctions = " functions\n";
    const string msgFunction  = " function\n";
    const string MsgBytes     = " bytes\n";
    const string MsgVar       = ": var\n";
    const string MsgTooBig    = " bytes, too big for a page\n";
    const string msgPrompt    = "> ";
    const string msgMore      = ". ";
    const string msgLine      = "line ";
    const string msgColonSp   = ": ";
    const string msgCommaSp   = ", ";
    const string msgVar       = "var ";
    const string msgTypeSep   = " : ";
    const string chainVm      = "@vm ";
    const string chainFolio   = "!folio ";
    const string MsgSyntax    = "did not expect ";
    const string msgEndOfLine = "the end of the line";
    const string MsgNoEnd     = "missing end";
    const string MsgUnknown   = "no such name: ";
    const string MsgDefined   = "name taken: ";
    const string MsgTooMany   = "too many names";
    const string MsgNameLong  = "name too long: ";
    const string MsgArgs      = "wrong number of arguments for ";
    const string MsgNoValue   = "gives no value: ";
    const string MsgMemory    = "out of memory";
    const string MsgTooLong   = "function too long";
    const string MsgNoFile    = "no such file: ";
    const string MsgNoSave    = "cannot save ";
    const string MsgNotImage  = "not a Folio image: ";
    const string MsgRun       = "cannot run ";
    const string MsgTaskOnly  = "only in a task";
    const string MsgNotTask   = "not a task: ";
    const string msgNotDefined = "not defined: ";
    const string MsgIsTask    = "a task, not a function: ";
    const string MsgTasks     = "too many tasks";
    const string MsgTaskArgs  = "a task takes no arguments and has no type";

    Hopper()
    {
        LDX #0x59                     // an applet's zero page (0x59-0xDE) cleared: the last program's
        loop                          // bytes stay there (Batch set would skip every save); 0xDF
        {                             // is left alone
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        Lexer.Keywords();
        setUp();
        if (NC)
        {
            LDA #(MsgMemory % 256)
            LDY #(MsgMemory / 256)
            text();
            Print.NewLine();
            return;
        }
        Args.Count();
        CMP #2
        if (NC)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            text();
            return;
        }
        open();
        if (C)
        {
            LDA #2
            Args.GetArg();
            if (NC)
            {
                ZeroGlobals();            // "folio name": a fresh start, the globals from 0
            }
            else
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'e'
                if (Z) { Files.TakeBack(); }   // "folio name -e f": back from EDIT
            }                                  // ("folio name -k": back from vm, kept)
            loop
            {
                command();
                if (C) { break; }
            }
        }
        STZ ZP.LastError
    }

    // Folio's globals page (Address.FolioGlobals), which vm -k keeps from one run to the next:
    // 0 on a fresh start, on load and before run
    ZeroGlobals()
    {
        LDA #0
        TAX
        loop
        {
            STA Address.FolioGlobals, X
            INX
            if (Z) { break; }
        }
    }

    // The heap blocks: SrcBuf ... LTab (cleared). C clear if there is not the room.
    setUp()
    {
        LDX #0
        loop
        {
            LDA blockSizes, X
            STA ZP.ACCL
            LDA blockSizes + 1, X
            STA ZP.ACCH
            PHX
            Memory.Allocate();
            PLX
            if (NC) { return; }
            LDA ZP.IDXL
            STA SrcBufL, X
            LDA ZP.IDXH
            STA SrcBufH, X
            INX
            INX
            CPX #14
            if (Z) { break; }
        }
        CLC                           // LoopBuf: after FixBuf's 96 bytes
        LDA FixBufL
        ADC #96
        STA LoopBufL
        LDA FixBufH
        ADC #0
        STA LoopBufH
        STZ GCount
        STZ GUsed
        STZ FCount
        STZ LastKey
        STZ RenameOf
        SEC
    }

    // The image named by the first argument: loaded, or made and saved. Prints
    // "folio: name, N functions". C clear if it failed (and said why).
    open()
    {
        TSX
        STX SavedSP
        STZ LineNo
        STZ Restore
        STZ NewFn
        STZ LCount
        LDA #1
        Args.GetArg();
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA ImageName, Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                LDA #0
                STA ImageName, Y
                break;
            }
        }
        Image.Load();
        LDA #(msgFolio % 256)
        LDY #(msgFolio / 256)
        text();
        imageName();
        LDA #(msgCommaSp % 256)
        LDY #(msgCommaSp / 256)
        text();
        STZ Tmp2                      // the functions, not the holes
        STZ Tmp3
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDA [Rec]
            if (NZ) { INC Tmp3 }
            INC Tmp2
        }
        LDA Tmp3
        LDX #0
        PrintWord();
        LDA Tmp3
        CMP #1
        if (Z)
        {
            LDA #(msgFunction % 256)
            LDY #(msgFunction / 256)
        }
        else
        {
            LDA #(msgFunctions % 256)
            LDY #(msgFunctions / 256)
        }
        text();
        SEC
    }

    // One line at the prompt. C set: leave folio.
    command()
    {
        TSX
        STX SavedSP
        LDA Image.Hidden + 2          // a statement's code not run (its save failed) goes
        if (NZ)
        {
            LDA Image.Hidden
            STA ZP.IDXL
            LDA Image.Hidden + 1
            STA ZP.IDXH
            Memory.Free();
            STZ Image.Hidden + 2
        }
        LDA #(msgPrompt % 256)
        LDY #(msgPrompt / 256)
        text();
        StartLine();
        ReadLine();
        if (NC) { CLC return; }          // Ctrl+C
        DoLine();
    }

    // A fresh line in SrcBuf, nothing being compiled
    StartLine()
    {
        STZ LineNo
        STZ Restore
        STZ NewFn
        STZ LCount
        STZ TokType
        STZ IsTask
        STZ HaveName
        STZ SrcLenL
        STZ SrcLenH
        LDA SrcBufL
        STA PtrL
        LDA SrcBufH
        STA PtrH
    }

    // The line in SrcBuf: a command (from a file: only var, def and task). C set: leave folio.
    DoLine()
    {
        LDA SrcBufL
        STA PosL
        LDA SrcBufH
        STA PosH
        Lexer.Next();
        LDA TokType
        CMP # Token.EOL
        if (Z) { CLC return; }           // an empty line
        CMP # Token.EOF
        if (Z) { CLC return; }
        CMP # Token.Name
        if (NZ)
        {
            LDX FeedOn
            if (Z)
            {
                CMP #'['              // [p] := e at the prompt
                if (Z) { statement(); return; }
            }
            ErrorSyntax();
        }
        LDA TokKw
        LDX FeedOn
        if (NZ)
        {
            CMP # Kw.Var
            if (Z) { Names.Globals(); CLC return; }
            CMP # Kw.Def
            if (Z) { define(); CLC return; }
            CMP # Kw.Task
            if (Z) { define(); CLC return; }
            CMP # Kw.Declare
            if (Z) { Compile.Function(); CLC return; }
            CMP # Kw.Forget
            if (Z) { Files.Forget(); CLC return; }
            ErrorSyntax();
        }
        switch (A)
        {
            case Kw.Var:
            {
                Names.Globals();
                Image.Save();
            }
            case Kw.Def:
            case Kw.Task:
            {
                define();
            }
            case Kw.Declare:
            {
                Compile.Function();   // one line: its header
            }
            case Kw.List:
            {
                list();
            }
            case Kw.Forget:
            {
                Files.Forget();
            }
            case Kw.Load:
            {
                Files.Load();
            }
            case Kw.Edit:
            {
                Files.Edit();
                SEC
                return;
            }
            case Kw.Run:
            {
                run();                // C: to vm; clear: refused, stays
                return;
            }
            case Kw.Quit:
            {
                SEC
                return;
            }
            default:
            {
                statement();  // any other line: a statement, run at once
                return;
            }
        }
        CLC
    }

    // A def's body (or a block statement's) read up to its "end" with the ". " prompt. C clear
    // on Ctrl+C: dropped.
    collect()
    {
        LDA #1
        STA Depth
        loop
        {
            LDA SrcLenH
            CMP #((SrcMax / 256) - 1)
            if (C)
            {
                LDA #(MsgTooLong % 256)
                LDY #(MsgTooLong / 256)
                Error();
            }
            LDA FeedOn
            if (Z)
            {
                LDA #(msgMore % 256)
                LDY #(msgMore / 256)
                text();
            }
            LDA PtrL
            STA PosL
            LDA PtrH
            STA PosH
            ReadLine();
            if (NC)                      // Ctrl+C: the function is dropped
            {
                LDA FeedOn
                if (Z) { CLC return; }
                LDA #(MsgNoEnd % 256)    // the end of the file came first
                LDY #(MsgNoEnd / 256)
                Error();
            }
            STZ TokType
            Lexer.Next();
            LDA TokType
            CMP # Token.Name
            if (Z)
            {
                LDA TokKw
                CMP # Kw.End
                if (Z)
                {
                    DEC Depth
                    if (Z) { break; }
                }
                CMP # Kw.If
                if (C)
                {
                    INC Depth           // if, for, while, repeat, forever
                }
            }
        }
        SEC
    }

    // "def ...", "task ...": read, then compiled
    define()
    {
        collect();
        if (NC) { return; }
        Compile.Function();
    }

    // "list": every global and the first line of every function. "list name": its source.
    list()
    {
        Lexer.Next();
        LDA TokType
        CMP # Token.EOL
        if (Z)
        {
            listAll();
            return;
        }
        Lexer.NameToken();
        Names.Lookup();
        if (C)
        {
            LDA Kind
            CMP # Found.Function
            if (Z)
            {
                LDY # Field.Src
                LDA [Rec], Y
                STA PtrL
                INY
                LDA [Rec], Y
                STA PtrH
                INY
                LDA [Rec], Y
                STA CntL
                INY
                LDA [Rec], Y
                STA CntH
                loop
                {
                    LDA CntL
                    ORA CntH
                    if (Z) { break; }
                    LDA [Ptr]
                    PrintSource();
                    INC PtrL
                    if (Z) { INC PtrH }
                    LDA CntL
                    if (Z) { DEC CntH }
                    DEC CntL
                }
                return;
            }
        }
        LDA #(MsgUnknown % 256)
        LDY #(MsgUnknown / 256)
        ErrorName();
    }

    listAll()
    {
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP GCount
            if (Z) { break; }
            LDX # GTab
            Names.Point();
            LDA #(msgVar % 256)
            LDY #(msgVar / 256)
            text();
            LDA RecL
            LDY RecH
            text();
            LDA #(msgTypeSep % 256)
            LDY #(msgTypeSep / 256)
            text();
            LDY # Field.Type
            LDA [Rec], Y
            Lexer.PrintKeyword();
            Print.NewLine();
            INC Tmp2
        }
        STZ Tmp2
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDA [Rec]                 // not a hole
            if (NZ)
            {
                LDY # Field.Src
                LDA [Rec], Y
                STA PtrL
                INY
                LDA [Rec], Y
                STA PtrH
                loop
                {
                    LDA [Ptr]
                    PHA
                    PrintSource();
                    PLA
                    CMP #0x0A
                    if (Z) { break; }
                    INC PtrL
                    if (Z) { INC PtrH }
                }
            }
            INC Tmp2
        }
    }

    // Saves (when a change is not in the file yet: each is saved as it is made), then has the
    // shell run "vm name" and, after it (or after Ctrl+C), "folio name".
    run()
    {
        undefined();
        if (C) { CLC return; }
        LDA Image.Unsaved
        if (NZ) { Image.Save(); }
        ZeroGlobals();                // run starts from 0; what it leaves is kept
        LDA #(chainVm % 256)
        LDY #(chainVm / 256)
        chainWith();
        LDA #(chainFolio % 256)
        LDY #(chainFolio / 256)
        chainWith();
        SEC
    }

    // C set if a function is declared but has no body yet: "not defined: f, g" said
    undefined()
    {
        STZ Tmp2
        STZ Tmp3                      // how many
        loop
        {
            LDA Tmp2
            CMP FCount
            if (Z) { break; }
            LDX # FTab
            Names.Point();
            LDY # Field.Declared
            LDA [Rec], Y
            if (NZ)
            {
                LDA #(msgNotDefined % 256)
                LDY #(msgNotDefined / 256)
                LDX Tmp3
                if (NZ)
                {
                    LDA #(msgCommaSp % 256)
                    LDY #(msgCommaSp / 256)
                }
                text();
                LDA RecL
                LDY RecH
                text();
                INC Tmp3
            }
            INC Tmp2
        }
        LDA Tmp3
        if (Z) { CLC return; }
        Print.NewLine();
        SEC
    }

    // Chains the string at A (low), Y (high) followed by the image's name (built in SrcBuf).
    const string endLine = "end\n";
    const string runFlag = " -f ";
    const string keepFlag = " -k";
    const byte[] runAt = { 0 };       // chainWith: " -f N" after the image's name (then 0)

    // A statement typed at the prompt (with the lines of a block it opens, to its end): the body
    // of a hidden function, saved in the image after the others (ID FCount, so the next def
    // takes it; Image.Load leaves it out). vm runs it alone (-f), then folio comes back.
    statement()
    {
        LDA FCount
        CMP # MaxFunctions
        if (C)
        {
            LDA #(MsgTooMany % 256)
            LDY #(MsgTooMany / 256)
            Error();
        }
        STZ Tmp3                      // one line: no line numbers
        LDA TokKw
        CMP # Kw.If
        if (C)                        // if, for, while, repeat, forever: to its end
        {
            collect();
            if (NC) { return; }       // Ctrl+C
            INC Tmp3
        }
        LDY #0
        loop
        {
            LDA endLine, Y
            STA [Ptr], Y
            if (Z) { break; }
            INY
        }
        LDA Tmp3
        Compile.Statement();
        LDA CodeLenL                  // its code, kept for the save
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            LDA #(MsgMemory % 256)
            LDY #(MsgMemory / 256)
            Error();
        }
        LDA ZP.IDXL
        STA Image.Hidden
        LDA ZP.IDXH
        STA Image.Hidden + 1
        LDY #0
        loop
        {
            LDA [CodeBuf], Y
            STA [ZP.IDX], Y
            INY
            CPY CodeLenL
            if (Z) { break; }
        }
        LDA CodeLenL
        STA Image.Hidden + 2
        Image.Save();
        LDA FCount
        INC A
        STA runAt
        LDA #(chainVm % 256)
        LDY #(chainVm / 256)
        chainWith();
        LDA #(chainFolio % 256)
        LDY #(chainFolio / 256)
        chainWith();
        SEC
    }

    chainWith()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            STA [SrcBuf], Y
            INY
        }
        LDX #0
        loop
        {
            LDA ImageName, X
            STA [SrcBuf], Y
            if (Z) { break; }
            INY
            INX
        }
        LDA runAt
        if (NZ)                       // " -f N", N in three digits
        {
            LDX #0
            loop
            {
                LDA runFlag, X
                if (Z) { break; }
                STA [SrcBuf], Y
                INY
                INX
            }
            LDA runAt
            LDX #('0' - 1)
            SEC
            loop
            {
                INX
                SBC #100
                if (NC) { break; }
            }
            ADC #100
            PHA
            TXA
            STA [SrcBuf], Y
            INY
            PLA
            LDX #('0' - 1)
            SEC
            loop
            {
                INX
                SBC #10
                if (NC) { break; }
            }
            ADC #10
            PHA
            TXA
            STA [SrcBuf], Y
            INY
            PLA
            ORA #'0'
            STA [SrcBuf], Y
            INY
            STZ runAt
        }
        LDX #0                        // " -k": vm keeps the globals in Folio's page; folio, back,
        loop                          // leaves the page as it is
        {
            LDA keepFlag, X
            STA [SrcBuf], Y
            if (Z) { break; }
            INY
            INX
        }
        LDA SrcBufL
        STA ZP.STRL
        LDA SrcBufH
        STA ZP.STRH
        Args.Chain();
        if (NC)
        {
            LDA #(MsgRun % 256)
            LDY #(MsgRun / 256)
            text();
            imageName();
            Print.NewLine();
        }
    }

    // ---- The console ---------------------------------------------------------------------------

    // Reads a line into [Ptr] (SrcLen counts it), echoing it; Backspace or Delete takes a
    // character back, Ctrl+C abandons it (C clear). The line ends with '\n' (counted) and a 0.
    ReadLine()
    {
        LDA FeedOn
        if (NZ)
        {
            feedLine();
            return;
        }
        STZ LineLen
        loop
        {
            Serial.WaitForChar();
            LDX LastKey
            STA LastKey
            CMP #0x0D
            if (Z) { break; }
            CMP #0x0A
            if (Z)
            {
                CPX #0x0D
                if (Z) { continue; }     // the LF of a CR LF
                break;
            }
            CMP #0x03
            if (Z)
            {
                Serial.IsBreak();        // clears it
                Print.NewLine();
                CLC
                return;
            }
            CMP #0x08
            if (Z) { backspace(); continue; }
            CMP #0x7F
            if (Z) { backspace(); continue; }
            CMP #' '
            if (NC) { continue; }        // other control characters
            CMP #0x7F
            if (C) { continue; }
            LDX LineLen
            CPX #127
            if (C) { continue; }         // full
            STA [Ptr]
            Print.Char();
            INC LineLen
            incPtr();
        }
        Print.NewLine();
        LDA #0x0A
        STA [Ptr]
        incPtr();
        LDA #0
        STA [Ptr]
        SEC
    }

    // The next line of the file being loaded into [Ptr], as ReadLine (no echo): C clear at its end
    // (the 0 after the file: Files.readFile). Y counts the line's bytes; Ptr and SrcLen move once.
    feedLine()
    {
        LDA [Feed]
        if (Z) { CLC return; }
        LDY #0
        loop
        {
            LDA [Feed]
            if (Z) { break; }            // the end of the file
            INC FeedL
            if (Z) { INC FeedH }
            CMP #' '
            if (C)
            {
                CPY #127
                if (NC)
                {
                    STA [Ptr], Y
                    INY
                }
                continue;
            }
            CMP #0x0A
            if (Z) { break; }
            CMP #0x09
            if (NZ) { continue; }        // CR and the other control characters
            LDA #' '
            CPY #127
            if (NC)
            {
                STA [Ptr], Y
                INY
            }
        }
        STY LineLen
        LDA #0x0A
        STA [Ptr], Y
        INY
        LDA #0
        STA [Ptr], Y
        TYA
        CLC
        ADC PtrL
        STA PtrL
        if (C) { INC PtrH }
        TYA
        CLC
        ADC SrcLenL
        STA SrcLenL
        if (C) { INC SrcLenH }
        SEC
    }

    incPtr()
    {
        INC PtrL
        if (Z) { INC PtrH }
        INC SrcLenL
        if (Z) { INC SrcLenH }
    }

    backspace()
    {
        LDA LineLen
        if (Z) { return; }
        DEC LineLen
        LDA PtrL
        if (Z) { DEC PtrH }
        DEC PtrL
        LDA SrcLenL
        if (Z) { DEC SrcLenH }
        DEC SrcLenL
        LDA #0x08
        Print.Char();
        Print.Space();
        LDA #0x08
        Print.Char();
    }

    // A character of source: '\n' as a new line
    PrintSource()
    {
        CMP #0x0A
        if (Z)
        {
            Print.NewLine();
            return;
        }
        Print.Char();
    }

    // Prints the string at A (low), Y (high)
    text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    // Public: the same, for the units
    Text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    imageName()
    {
        LDA #(ImageName % 256)
        LDY #(ImageName / 256)
        text();
    }

    // Prints A (low), X (high) in decimal
    PrintWord()
    {
        STA ZP.TOP0
        STX ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDX # SysCall.LongPrint
        JMP [ZP.BIOSDISPATCH]
    }

    // ---- Errors --------------------------------------------------------------------------------

    // "did not expect" and the token: its text, or "the end of the line"
    ErrorSyntax()
    {
        LDA #(MsgSyntax % 256)
        LDY #(MsgSyntax / 256)
        LDX #2
        report();
    }

    // The message at A (low), Y (high), then the name in NameBuf
    ErrorName()
    {
        LDX #(NameBuf % 256)
        STX WhatL
        LDX #(NameBuf / 256)
        STX WhatH
        LDX #1
        report();
    }

    // The message at A (low), Y (high), then the string at What
    ErrorWhat()
    {
        LDX #1
        report();
    }

    // The message at A (low), Y (high). Then back to the prompt (Fail).
    Error()
    {
        LDX #0
        report();
    }

    // While compiling, "name, line N: " first (or "line N: " before the name is known); then the
    // message, and X: 1 the string at What, 2 the token
    report()
    {
        PHX
        PHY
        PHA
        LDA LineNo
        if (NZ)
        {
            LDA HaveName
            if (NZ)
            {
                LDA FRecL
                LDY FRecH
                text();
                LDA #(msgCommaSp % 256)
                LDY #(msgCommaSp / 256)
                text();
            }
            LDA #(msgLine % 256)
            LDY #(msgLine / 256)
            text();
            LDA LineNo
            LDX #0
            PrintWord();
            LDA #(msgColonSp % 256)
            LDY #(msgColonSp / 256)
            text();
        }
        PLA
        PLY
        text();
        PLX
        CPX #1
        if (Z)
        {
            LDA WhatL
            LDY WhatH
            text();
        }
        else
        {
            CPX #2
            if (Z) { printToken(); }
        }
        Print.NewLine();
        Fail();
    }

    // The token's text, from where it starts to Pos
    printToken()
    {
        LDA TokType
        CMP # Token.EOL
        if (Z)
        {
            LDA #(msgEndOfLine % 256)
            LDY #(msgEndOfLine / 256)
            text();
            return;
        }
        CMP # Token.EOF
        if (Z)
        {
            LDA #(msgEndOfLine % 256)
            LDY #(msgEndOfLine / 256)
            text();
            return;
        }
        loop
        {
            LDA TokStartL
            CMP PosL
            if (Z)
            {
                LDA TokStartH
                CMP PosH
                if (Z) { break; }
            }
            LDA [TokStart]
            Print.Char();
            INC TokStartL
            if (Z) { INC TokStartH }
        }
    }

    // Back to the stack as the command found it (the command returns, C clear); a function
    // being redefined gets its record back.
    Fail() noopt
    {
        LDA Restore
        if (NZ)
        {
            LDY #31
            loop
            {
                LDA Backup, Y
                STA [FRec], Y
                DEY
                if (MI) { break; }
            }
            STZ Restore
        }
        LDX SavedSP
        TXS
        CLC
        RTS
    }
}

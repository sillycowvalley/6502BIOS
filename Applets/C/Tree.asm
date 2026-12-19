unit Tree
{
    // cc's two halves meet here (Docs/CC.md, "Two programs"). cc (Lexer, Parser, AST) builds the
    // tree in one block from page treePage to the top of RAM, from treePage * 256 + 2 up, and
    // never frees any of it (a node is 14 bytes, with no heap header). If it all fits, with
    // cc2's room (reserve) left above it (the Keep pass), NAME.ast is that memory and cc2 loads
    // it back to the same address, so every pointer holds. If not, cc starts again: what every
    // function needs (globals, constants, the functions' nodes and parameters, the names: the
    // persistent part) grows up from there and each function's body grows down from the top
    // (the arena), each starting at the top, to measure them (the Measure pass); then again,
    // writing the bodies that fit together, a batch at a time, as NAME.ba, NAME.bb ... (the
    // Batch pass). NAME.ast is then the persistent part; cc2 loads it, and each batch to its own
    // address when a function in it is wanted.
    //
    // The tree starts with the root block (rb*): the root, the persistent part's end, the name
    // table (names), the batches and, for each, its low address (the top: none) and the number
    // of functions up to its end.

    uses "../System/File"
    uses "../System/Memory"

    friend CC, CC2, Parser, AST, AsmGen;

    const byte treePage = 0x61;           // both programs end below it (CcTests.TreePage checks)
    const uint base     = treePage * 256 + 2;   // the root block (the block's data starts here)

    // The name table: each name the program uses is kept once, and every Identifier node's iData
    // points to its letters, so two names are the same if their addresses are. 32 lists, chosen
    // by the sum of the name's letters (Parser.internName); a list's entry is the next entry's
    // address (0 at the end), then the letters and a 0.
    const uint names     = base + 4;
    const byte nameLists = 32;

    const byte rbRoot    = 0;             // the root block: the tree's root
    const byte rbEnd     = 2;             // the persistent part's end
    const byte rbBatches = 68;            // the batches (after names)
    const byte rbTable   = 69;            // each: its low address, the functions up to its end
    const byte maxBatches = 26;
    const byte rootBlock = rbTable + maxBatches * 3;

    const byte sourceName  = 0x60;        // the source's path (CC's and CC2's)
    const byte sourceNameL = 0x60;
    const byte sourceNameH = 0x61;
    // kept across BIOS calls (which use M0-M17)
    const byte[] tBelow  = { 0, 0 };      // the pages below treePage's block
    const byte[] tRoom   = { 0, 0 };      // the room's block
    const byte[] tBatch  = { 0, 0 };      // the batches' block's header
    const byte[] tCount  = { 0, 0 };      // chunks to read again

    const string extensions = "asm\0ast\0ba\0";
    const byte extAsm      = 0;
    const byte extAst      = 4;
    const byte extBatch    = 8;

    // NAME.ast, made by Name()
    const byte[] treeName  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0 };

    // ---------------------------------------------------------------- cc

    // cc's zero page (the parser's ends at 0xBF)
    const byte pTop    = 0xC0;            // the persistent part's end: the next byte it gives
    const byte pTopL   = 0xC0;
    const byte pTopH   = 0xC1;
    const byte aLow    = 0xC2;            // the arena's last byte given (it grows down)
    const byte aLowL   = 0xC2;
    const byte aLowH   = 0xC3;
    const byte aMode   = 0xC4;            // not 0: in a body (the arena)
    const byte pass    = 0xC5;            // passKeep, passMeasure or passBatch
    const byte fnDone  = 0xC6;            // the functions finished in this pass
    const byte batch   = 0xC7;            // the batches written (passBatch)

    const byte passKeep    = 0;
    const byte passMeasure = 1;
    const byte passBatch   = 2;

    const byte[] aMin    = { 0, 0 };      // the arena's lowest byte (in Measure: this body's)
    const byte[] reserve = { 0, 0 };      // cc2's room: between the two parts, kept free
    const byte[] floor   = { 0, 0 };      // passBatch: the lowest a batch may reach
    const byte[] aStart  = { 0, 0 };      // the arena where this body started
    const byte[] maxBody = { 0, 0 };      // passMeasure: the largest body
    const byte[] sizes   = { 0, 0 };      // passMeasure: each body's bytes (a heap block)
    const byte[] savedSP = { 0 };         // pass(): the stack to start again from
    const byte[] restart = { 0 };         // not 0: pass() stopped to start again

    // cc2's heap: its buffers (1 KB), then 20 bytes a function. (CcTests.Batches makes it larger,
    // in the image, to try the Measure and Batch passes on small programs.)
    const byte[] reserveFirst = { 0x00, 0x04 };

    // The program's first allocations: the pages below treePage, then the block of the tree,
    // from treePage to the top of RAM; then the pages below go back to the heap (the lexer's and
    // the parser's buffers). C clear if the heap is not where it should be (shown).
    Reserve()
    {
        LDA ZP.HEAPSTART
        CMP #treePage
        if (C)
        {
            if (NZ)
            {
                LDA # Error.OutOfMemory
                Errors.Show();
                return;
            }
            LDA #0
            PHA                         // no pages below
            PHA
        }
        else
        {
            belowPages();
            allocate();
            if (NC) { return; }
            LDA ZP.IDXL
            PHA
            LDA ZP.IDXH
            PHA
        }
        topPage();
        SEC
        SBC #treePage
        STA ZP.ACCH
        LDA #0xFE
        STA ZP.ACCL
        DEC ZP.ACCH                     // to the top, its header included
        Memory.AllocateRaw();
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (NC) { Errors.OutOfMemory(); return; }
        LDA ZP.IDXH
        if (NZ) { Memory.Free(); }
        STZ pass
        SEC
    }

    // ACC = the pages below treePage, less the 2-byte header
    belowPages()
    {
        SEC
        LDA #treePage
        SBC ZP.HEAPSTART
        STA ZP.ACCH
        LDA #0xFE
        STA ZP.ACCL
        DEC ZP.ACCH
    }

    // A = the top of RAM's page
    topPage()
    {
        CLC
        LDA ZP.HEAPSTART
        ADC ZP.HEAPSIZE
    }

    // A pass starts: both parts empty, the root block made. C set.
    Begin()
    {
        LDA #(base % 256)
        STA pTopL
        LDA #(base / 256)
        STA pTopH
        STZ aLowL
        topPage();
        STA aLowH
        STZ aMin
        STA aMin+1
        STZ aMode
        STZ fnDone
        STZ batch
        LDA reserveFirst
        STA reserve
        LDA reserveFirst+1
        STA reserve+1
        LDA #rootBlock
        STA ZP.ACCL
        STZ ZP.ACCH
        Alloc();                        // at base
    }

    // ACC = bytes. Out: IDX = them (cleared) and C set; or C clear (not shown: the caller shows
    // OutOfMemory) when they would leave cc2 less than its reserve, in the Measure and Batch
    // passes; in the Keep pass cc starts again (pass() returns, restart set). Preserves: ACC,
    // IDY, X, Y
    Alloc()
    {
        PHX
        PHY
        LDA aMode
        if (Z)
        {
            // persistent: up from pTop, below aMin less the reserve
            CLC
            LDA pTopL
            STA ZP.IDXL
            ADC ZP.ACCL
            STA ZP.M0
            LDA pTopH
            STA ZP.IDXH
            ADC ZP.ACCH
            STA ZP.M1
            if (C) { collide(); PLY PLX return; }
            SEC
            LDA aMin
            SBC ZP.M0
            STA ZP.M2
            LDA aMin+1
            SBC ZP.M1
            STA ZP.M3
            roomLeft();
            if (NC) { PLY PLX return; }
            LDA ZP.M0
            STA pTopL
            LDA ZP.M1
            STA pTopH
        }
        else
        {
            // a body: down from aLow, above pTop and the reserve
            SEC
            LDA aLowL
            SBC ZP.ACCL
            STA ZP.M0
            STA ZP.IDXL
            LDA aLowH
            SBC ZP.ACCH
            STA ZP.M1
            STA ZP.IDXH
            if (NC) { collide(); PLY PLX return; }
            SEC
            LDA ZP.M0
            SBC pTopL
            STA ZP.M2
            LDA ZP.M1
            SBC pTopH
            STA ZP.M3
            roomLeft();
            if (NC) { PLY PLX return; }
            LDA ZP.M0
            STA aLowL
            LDA ZP.M1
            STA aLowH
            CMP aMin+1
            if (Z)
            {
                LDA ZP.M0
                CMP aMin
            }
            if (NC)
            {
                LDA ZP.M0
                STA aMin
                LDA ZP.M1
                STA aMin+1
            }
        }
        // clear them
        LDA ZP.IDXL
        STA ZP.M0
        LDA ZP.IDXH
        STA ZP.M1
        LDX ZP.ACCH
        LDY #0
        TYA
        loop
        {
            CPX #0
            if (Z) { break; }
            loop
            {
                STA [ZP.M0], Y
                INY
                if (Z) { break; }
            }
            INC ZP.M1
            DEX
        }
        loop
        {
            CPY ZP.ACCL
            if (Z) { break; }
            STA [ZP.M0], Y
            INY
        }
        PLY
        PLX
        SEC
    }

    // As Alloc, always in the persistent part (a name, met in a body or not)
    AllocP()
    {
        LDA aMode
        PHA
        STZ aMode
        Alloc();
        PLA
        STA aMode
    }

    // C set if M2-M3 (the room, which did not borrow) is at least the reserve; else collide()
    roomLeft()
    {
        if (NC) { collide(); return; }
        LDA ZP.M2
        CMP reserve
        LDA ZP.M3
        SBC reserve+1
        if (NC) { collide(); return; }
        SEC
    }

    // Out of room: in the Keep pass, pass() returns at once (restart set) to start again
    // measuring; in the others, C clear (IDX = 0)
    collide()
    {
        STZ ZP.IDXL
        STZ ZP.IDXH
        LDA pass
        if (Z)
        {
            INC pass                    // passMeasure
            INC restart
            LDX savedSP
            TXS
        }
        CLC
    }

    // pass(): its first instruction is to call this, so that collide() can return from it
    Mark() noopt
    {
        TSX
        INX
        INX                             // the stack in pass(), past this call's return address
        STX savedSP
    }

    // A function's body starts (the current token is its '{'). In the Measure pass each body
    // starts at the top; in the Batch pass the batch is written first if this body would go
    // below floor. C clear on an error (shown).
    BodyStart()
    {
        LDA pass
        CMP #passMeasure
        if (Z)
        {
            STZ aLowL
            topPage();
            STA aLowH
            STZ aMin
            STA aMin+1
        }
        CMP #passBatch
        if (Z)
        {
            sizeTo();                   // M0-M1: this body's bytes
            SEC
            LDA aLowL
            SBC ZP.M0
            STA ZP.M0
            LDA aLowH
            SBC ZP.M1
            STA ZP.M1
            LDA ZP.M0
            CMP floor
            LDA ZP.M1
            SBC floor+1
            if (NC)
            {
                LDA aLowL
                if (Z)
                {
                    topPage();
                    CMP aLowH
                }
                if (NZ)
                {
                    flushAndRead();     // the batch so far
                    if (NC) { return; }
                }
                STZ aLowL
                topPage();
                STA aLowH
            }
        }
        LDA aLowL
        STA aStart
        LDA aLowH
        STA aStart+1
        LDA pass
        if (NZ) { INC aMode }           // (the Keep pass: all in one)
        SEC
    }

    // M0-M1 = sizes[fnDone]; Y = its place
    sizeTo()
    {
        LDA sizes
        STA ZP.M2
        LDA sizes+1
        STA ZP.M3
        LDA fnDone
        ASL A
        TAY
        if (C) { INC ZP.M3 }
        LDA [ZP.M2], Y
        STA ZP.M0
        INY
        LDA [ZP.M2], Y
        STA ZP.M1
        DEY
    }

    // The Function node in IDY is in the root's list, its body done: Signs marks it (the
    // parser's zero page that Signs uses kept), and the next allocations are persistent again.
    BodyEnd()
    {
        LDX #6
        loop
        {
            LDA 0xB0, X
            PHA
            DEX
            if (MI) { break; }
        }
        LDA ZP.IDYL
        STA ZP.IDXL
        LDA ZP.IDYH
        STA ZP.IDXH
        Signs.PlanFunction();
        LDX #0
        loop
        {
            PLA
            STA 0xB0, X
            INX
            CPX #7
            if (Z) { break; }
        }
        STZ aMode
        LDA pass
        CMP #passMeasure
        if (Z)
        {
            sizeTo();
            SEC
            LDA aStart
            SBC aLowL
            STA [ZP.M2], Y
            STA ZP.M0
            INY
            LDA aStart+1
            SBC aLowH
            STA [ZP.M2], Y
            STA ZP.M1
            LDA maxBody
            CMP ZP.M0
            LDA maxBody+1
            SBC ZP.M1
            if (NC)
            {
                LDA ZP.M0
                STA maxBody
                LDA ZP.M1
                STA maxBody+1
            }
        }
        INC fnDone
        CLC
        LDA reserve
        ADC #20
        STA reserve
        if (C) { INC reserve+1 }        SEC
    }

    // The Measure pass is done: C set if every body fits above the persistent part and the
    // reserve (the Batch pass next, with floor = them); else C clear (shown)
    Measured()
    {
        CLC
        LDA pTopL
        ADC reserve
        STA floor
        LDA pTopH
        ADC reserve+1
        STA floor+1
        if (C) { Errors.OutOfMemory(); return; }
        CLC
        LDA floor
        ADC maxBody
        LDA floor+1
        ADC maxBody+1
        if (C) { Errors.OutOfMemory(); return; }
        STA ZP.M0
        topPage();
        CMP ZP.M0
        if (NC) { Errors.OutOfMemory(); return; }
        LDA #passBatch
        STA pass
        SEC
    }

    // The Measure pass starts: a block for each function's body's size
    StartMeasure()
    {
        LDA #0
        STA ZP.ACCL
        LDA #1
        STA ZP.ACCH                     // 128 functions, 2 bytes each
        Memory.Allocate();
        if (NC) { Errors.OutOfMemory(); return; }
        LDA ZP.IDXL
        STA sizes
        LDA ZP.IDXH
        STA sizes+1
        STZ maxBody
        STZ maxBody+1
        SEC
    }

    // Writes the batch, from aLow to the top, as NAME.ba (bb, ...) and notes it in the root
    // block. C clear on an error (shown).
    flush()
    {
        LDA batch
        CMP #(maxBatches - 1)
        if (C) { Errors.OutOfMemory(); return; }
        batchName();
        File.StartSave();
        if (NC) { saveError(); return; }
        LDA aLowL
        STA File.SectorSourceL
        LDA aLowH
        STA File.SectorSourceH
        SEC
        LDA #0
        SBC aLowL
        STA File.TransferLengthL
        topPage();
        SBC aLowH
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { saveError(); return; }
        LDA #File.Flags.Data
        File.EndSave();
        if (NC) { saveError(); return; }
        note();
        INC batch
        SEC
    }

    // flush(), then the source opened again, read up to the lexer's chunk. C clear on an error
    // (shown).
    flushAndRead()
    {
        flush();
        if (NC) { return; }
        LDA sourceNameL
        STA ZP.STRL
        LDA sourceNameH
        STA ZP.STRH
        LDA # FileType.Any
        File.StartLoad();
        if (NC) { saveError(); return; }
        LDA Lexer.refills
        STA tCount
        LDA Lexer.refills+1
        STA tCount+1
        loop
        {
            LDA tCount
            ORA tCount+1
            if (Z) { break; }
            File.NextStream();
            LDA tCount
            if (Z) { DEC tCount+1 }
            DEC tCount
        }
        SEC
    }

    // STR = NAME.b + 'a' + batch (in treeName)
    batchName()
    {
        LDA #(treeName % 256)
        STA ZP.IDXL
        LDA #(treeName / 256)
        STA ZP.IDXH
        LDX #extBatch
        Name();                         // Y: its 0
        DEY
        LDA #'a'
        CLC
        ADC batch
        STA [ZP.IDX], Y
    }

    // The root block's entry for this batch: aLow, fnDone; and its count
    note()
    {
        LDA batch
        ASL A
        ADC batch
        ADC #rbTable
        TAY
        LDA aLowL
        STA base, Y
        LDA aLowH
        STA (base + 1), Y
        LDA fnDone
        STA (base + 2), Y
        LDX batch
        INX
        STX (base + rbBatches)
    }

    // Saves the tree as NAME.ast: all of it (the Keep pass, its one batch empty), or the
    // persistent part (the Batch pass: the last batch written as NAME.b? first). C clear on an
    // error (shown).
    Save()
    {
        LDA pass
        if (NZ)
        {
            flush();                    // the last batch
            if (NC) { return; }
            DEC batch
        }
        else
        {
            STZ aLowL                   // no batch: its low address the top
            topPage();
            STA aLowH
        }
        note();
        LDA AST.astRootL
        STA (base + rbRoot)
        LDA AST.astRootH
        STA (base + rbRoot + 1)
        LDA pTopL
        STA (base + rbEnd)
        LDA pTopH
        STA (base + rbEnd + 1)
        TreeName();
        File.StartSave();
        if (NC) { saveError(); return; }
        LDA #(base % 256)
        STA File.SectorSourceL
        LDA #(base / 256)
        STA File.SectorSourceH
        SEC
        LDA pTopL
        SBC #(base % 256)
        STA File.TransferLengthL
        LDA pTopH
        SBC #(base / 256)
        STA File.TransferLengthH
        File.AppendStream();
        if (NC) { saveError(); return; }
        LDA #File.Flags.Data
        File.EndSave();
        if (NC) { saveError(); return; }
        SEC
    }
    saveError()
    {
        LDA # Error.FileSaveError
        Errors.Show();
    }

    // ---------------------------------------------------------------- cc2

    const byte[] loaded  = { 0 };         // the batch in the arena
    const byte[] lowest  = { 0, 0 };      // the lowest batch's low address

    // Loads the tree from NAME.ast (STR) to base, before anything else uses the heap, and keeps
    // the heap off it and off the batches (lowest to the top; loaded when wanted, Body). C clear
    // on an error (shown).
    Load()
    {
        LDA #(base % 256)
        STA ZP.IDXL
        LDA #(base / 256)
        STA ZP.IDXH
        SEC
        LDA #0
        SBC #(base % 256)
        STA ZP.ACCL
        topPage();
        SBC #(base / 256)
        STA ZP.ACCH
        LDA # FileType.Any
        File.Load();
        if (NC)
        {
            LDA # Error.SourceLoadingError
            Errors.Show();
            return;
        }
        LDA (base + rbRoot)
        STA AST.astRootL
        LDA (base + rbRoot + 1)
        STA AST.astRootH
        STZ (base + rbRoot)             // (the heap's free block's next, if it starts at treePage)
        STZ (base + rbRoot + 1)
        LDA #0xFF
        STA loaded                      // none yet
        // the lowest batch
        topPage();
        STA lowest+1
        STZ lowest
        LDX (base + rbBatches)
        LDY #rbTable
        loop
        {
            LDA base, Y
            CMP lowest
            LDA (base + 1), Y
            SBC lowest+1
            if (NC)
            {
                LDA base, Y
                STA lowest
                LDA (base + 1), Y
                STA lowest+1
            }
            INY
            INY
            INY
            DEX
            if (Z) { break; }
        }
        reserveBlocks();
    }

    // ACC = the persistent part's bytes
    persistentBytes()
    {
        SEC
        LDA (base + rbEnd)
        SBC #(base % 256)
        STA ZP.ACCL
        LDA (base + rbEnd + 1)
        SBC #(base / 256)
        STA ZP.ACCH
    }

    // IDX = batch X's low address, ACC = its bytes to the top
    batchTo()
    {
        TXA
        ASL A
        STX ZP.M6
        ADC ZP.M6
        TAY
        LDA (base + rbTable), Y
        STA ZP.IDXL
        LDA (base + rbTable + 1), Y
        STA ZP.IDXH
        SEC
        LDA #0
        SBC ZP.IDXL
        STA ZP.ACCL
        topPage();
        SBC ZP.IDXH
        STA ZP.ACCH
    }

    // The heap kept off the persistent part (base to its end) and the batches (lowest to the
    // top): the pages below treePage, those two, and the room between as blocks, then the first
    // and the room freed. C clear if the room is too small (shown).
    reserveBlocks()
    {
        STZ tBelow+1
        LDA ZP.HEAPSTART
        CMP #treePage
        if (NC)
        {
            belowPages();
            allocate();
            if (NC) { return; }
            LDA ZP.IDXL
            STA tBelow
            LDA ZP.IDXH
            STA tBelow+1
        }
        persistentBytes();
        allocate();                     // at base
        if (NC) { return; }
        LDA lowest
        if (Z)
        {
            topPage();
            CMP lowest+1
            if (Z)
            {
                freeBelow();            // no batches: the rest is the heap's
                SEC
                return;
            }
        }
        // the batches' block: its header on the 8-byte boundary below lowest - 2
        SEC
        LDA lowest
        SBC #2
        AND #0xF8
        STA tBatch
        LDA lowest+1
        SBC #0
        STA tBatch+1
        // the room: from the persistent part's block's end (its header + its size) to tBatch
        LDA #((base - 2) % 256)
        STA ZP.IDYL
        LDA #((base - 2) / 256)
        STA ZP.IDYH                     // its header
        CLC
        LDA ZP.IDYL
        LDY #0
        ADC [ZP.IDY], Y
        STA ZP.M2
        LDA ZP.IDYH
        INY
        ADC [ZP.IDY], Y
        STA ZP.M3                       // its end
        SEC
        LDA tBatch
        SBC ZP.M2
        STA ZP.ACCL
        LDA tBatch+1
        SBC ZP.M3
        STA ZP.ACCH
        if (NC) { Errors.OutOfMemory(); return; }
        LDA ZP.ACCL
        CMP #16
        LDA ZP.ACCH
        SBC #0
        if (NC) { Errors.OutOfMemory(); return; }
        allocLess2();                   // the room
        if (NC) { return; }
        LDA ZP.IDXL
        STA tRoom
        LDA ZP.IDXH
        STA tRoom+1
        SEC
        LDA #0
        SBC tBatch
        STA ZP.ACCL
        topPage();
        SBC tBatch+1
        STA ZP.ACCH
        allocLess2();                   // the batches
        if (NC) { return; }
        LDA tRoom
        STA ZP.IDXL
        LDA tRoom+1
        STA ZP.IDXH
        Memory.Free();
        freeBelow();
        SEC
    }

    // ACC less 2 (a block's header): allocate
    allocLess2()
    {
        SEC
        LDA ZP.ACCL
        SBC #2
        STA ZP.ACCL
        if (NC) { DEC ZP.ACCH }
        allocate();
    }

    // ACC bytes from the heap (IDX), or C clear (out of memory, shown)
    allocate()
    {
        Memory.AllocateRaw();
        if (NC) { Errors.OutOfMemory(); }
    }

    // The pages below treePage's block (if any) back to the heap
    freeBelow()
    {
        LDA tBelow+1
        if (NZ)
        {
            STA ZP.IDXH
            LDA tBelow
            STA ZP.IDXL
            Memory.Free();
        }
    }

    // The batch that holds function A (by the planning's number) in the arena: loaded from
    // NAME.b? if it is not there. Preserves: IDX, IDY. C clear on an error (shown).
    Body()
    {
        STA ZP.M6
        LDA (base + rbBatches)
        CMP #2
        if (NC) { SEC return; }         // one batch: always there
        LDX #0
        LDY #(rbTable + 2)
        loop
        {
            LDA ZP.M6
            CMP base, Y
            if (NC) { break; }          // A < the functions up to this one's end
            INY
            INY
            INY
            INX
        }
        CPX loaded
        if (Z) { SEC return; }
        STX loaded
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        LDA ZP.IDYL
        PHA
        LDA ZP.IDYH
        PHA
        TXA
        CLC
        ADC #'a'
        PHX
        extTo();                        // STR = NAME.b?
        PLX
        batchTo();
        LDA # FileType.Any
        File.Load();
        if (NC)
        {
            LDA # Error.SourceLoadingError
            Errors.Show();
        }
        PLA
        STA ZP.IDYH
        PLA
        STA ZP.IDYL
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }

    // Deletes NAME.ast and the batch files (treeName, as TreeName made it, with its extension
    // changed: cc2's zero page has its own use for sourceName by now)
    Delete()
    {
        LDA #0
        extTo();
        File.Delete();
        LDX (base + rbBatches)
        CPX #2
        if (NC) { return; }
        CPX #(maxBatches + 1)
        if (C) { return; }
        loop
        {
            DEX
            PHX
            TXA
            CLC
            ADC #'a'
            extTo();
            File.Delete();
            PLX
            CPX #0
            if (Z) { break; }
        }
    }

    // treeName's extension (after its last '.') made "ast" (A = 0) or "b" and A. STR = treeName.
    extTo()
    {
        PHA
        LDY #0
        loop
        {
            LDA treeName, Y
            if (Z) { break; }
            INY
        }
        loop
        {
            DEY
            LDA treeName, Y
            CMP #'.'
            if (Z) { break; }
        }
        PLA
        if (Z)
        {
            LDA #'a'
            STA (treeName + 1), Y
            LDA #'s'
            STA (treeName + 2), Y
            LDA #'t'
            STA (treeName + 3), Y
            LDA #0
            STA (treeName + 4), Y
        }
        else
        {
            STA (treeName + 2), Y
            LDA #'b'
            STA (treeName + 1), Y
            LDA #0
            STA (treeName + 3), Y
        }
        LDA #(treeName % 256)
        STA ZP.STRL
        LDA #(treeName / 256)
        STA ZP.STRH
    }

    // The source's path (sourceName) with extension X (extAsm, extAst) for its ".c" into the
    // 68 bytes at IDX. Out: C set and STR = it; C clear on an error (shown).
    Name()
    {
        STX ZP.ACCL
        LDY #0
        loop
        {
            LDA [sourceName], Y
            STA [ZP.IDX], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                LDA # Error.FilenameTooLong
                Errors.Show();
                CLC
                return;
            }
        }
        // drop a ".c" at its end
        CPY #3
        if (C)
        {
            DEY
            LDA [ZP.IDX], Y
            CMP #'c'
            if (Z)
            {
                DEY
                LDA [ZP.IDX], Y
                CMP #'.'
                if (NZ) { INY INY }
            }
            else
            {
                INY
            }
        }
        LDA #'.'
        STA [ZP.IDX], Y
        LDX ZP.ACCL
        loop
        {
            INY
            LDA extensions, X
            STA [ZP.IDX], Y
            if (Z) { break; }
            INX
        }
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        SEC
    }

    // STR = NAME.ast (in treeName)
    TreeName()
    {
        LDA #(treeName % 256)
        STA ZP.IDXL
        LDA #(treeName / 256)
        STA ZP.IDXH
        LDX #extAst
        Name();
    }

    const byte run = 0x59;                // bit 0 with -r: compile, assemble and run; bit 1 with -k: keep the .asm

    // The options first ("-r", "-k", or both as "-rk"): run. Then the source's path: C clear if
    // there is none (shown), else sourceName = STR = it, ".c" added when its last part has no '.'.
    Arguments()
    {
        STZ run
        LDX #1
        loop
        {
            PHX
            TXA
            Args.GetArg();
            PLX                             // (the BIOS's ArgGet does not keep X)
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'-'
            if (NZ) { break; }
            LDY #1
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                CMP #'r'
                if (Z) { LDA #1 }
                else
                {
                    CMP #'k'
                    if (Z) { LDA #2 } else { LDA #0 }
                }
                TSB run
                INY
            }
            INX
        }
        PHX
        Args.Count();
        PLX
        STX ZP.TEMP
        CLC
        SBC ZP.TEMP                     // the count less 1 is below the source's argument: none
        if (NC)
        {
            LDA # Error.SourceNotFound
            Errors.Show();
            return;
        }
        LDA ZP.TEMP
        Args.GetArg();

        LDX #0          // not 0 once a '.' is seen in the last part
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { LDX #1 }
            CMP #'/'
            if (Z) { LDX #0 }
            INY
        }
        CPX #0
        if (Z)
        {
            LDA #'.'
            STA [ZP.STR], Y
            INY
            LDA #'c'
            STA [ZP.STR], Y
            INY
            LDA #0
            STA [ZP.STR], Y
        }
        LDA ZP.STRL
        STA sourceNameL
        LDA ZP.STRH
        STA sourceNameH
        SEC
    }
}

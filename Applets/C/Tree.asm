unit Tree
{
    // cc's two halves meet here. cc (Lexer, Parser, AST) builds the tree in the heap from page
    // treePage up and saves that memory as NAME.ast; cc2 (AsmGen, AsmOut) loads it back to the
    // same address, so every pointer in the tree holds as it is.
    //
    // The file is the memory from treePage * 256 to the end of the tree: past the header of the
    // heap's last free block (or to the top of RAM if the top is in use). Its first block (at
    // treePage * 256 + 2, allocated first) holds the tree's root and the heap's free list, then
    // the name table (names).
    // cc2 takes both back, and gives the pages below treePage that its code does not use to the
    // heap as one free block.

    uses "../System/File"
    uses "../System/Memory"

    friend CC, CC2, Parser;

    const byte treePage = 0x58;           // both programs end below it (CcTests.TreePage checks)

    // The name table: each name the program uses is kept once, and every Identifier node's iData
    // points to its letters, so two names are the same if their addresses are. 32 lists, chosen
    // by the sum of the name's letters (Parser.internName); a list's entry is a heap block of the
    // next entry's address (0 at the end), then the letters and a 0.
    const uint names     = treePage * 256 + 6;
    const byte nameLists = 32;

    const byte sourceName  = 0x60;        // the source's path (CC's and CC2's)
    const byte sourceNameL = 0x60;
    const byte sourceNameH = 0x61;
    const byte tP          = ZP.M0;       // a heap block
    const byte tPL         = ZP.M0;
    const byte tPH         = ZP.M1;

    const string extensions = "asm\0ast\0";
    const byte extAsm      = 0;
    const byte extAst      = 4;

    // NAME.ast, made by Name()
    const byte[] treeName  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                               0, 0, 0, 0 };

    // The program's first allocations: the pages below treePage, then the tree's own block at
    // treePage * 256 + 2 (with names). C clear if the heap is not where it should be (shown).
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
        }
        else
        {
            // (treePage - HEAPSTART) pages, the 2-byte header included
            SEC
            LDA #treePage
            SBC ZP.HEAPSTART
            STA ZP.ACCH
            LDA #0xFE
            STA ZP.ACCL
            DEC ZP.ACCH
            Memory.AllocateRaw();
            if (NC) { Errors.OutOfMemory(); return; }
        }
        LDA #(4 + nameLists * 2)          // the root, the free list, then names (cleared)
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC) { Errors.OutOfMemory(); return; }
        SEC
    }

    // Saves the tree as the file at STR. C clear on an error (shown).
    Save()
    {
        File.StartSave();
        if (NC) { saveError(); return; }
        // its block: the root and the free list
        LDA #2
        STA tPL
        LDA #treePage
        STA tPH
        LDY #0
        LDA AST.astRootL
        STA [tP], Y
        INY
        LDA AST.astRootH
        STA [tP], Y
        INY
        LDA ZP.FREELISTL
        STA [tP], Y
        INY
        LDA ZP.FREELISTH
        STA [tP], Y
        // the end: the last free block's header, if the block runs to the top of RAM
        CLC
        LDA ZP.HEAPSTART
        ADC ZP.HEAPSIZE
        STA ZP.ACCH                     // the top
        STZ ZP.ACCL
        LDA ZP.FREELISTL
        STA tPL
        LDA ZP.FREELISTH
        STA tPH
        ORA tPL
        if (NZ)
        {
            loop
            {
                LDY #3
                LDA [tP], Y
                if (Z)
                {
                    DEY
                    LDA [tP], Y
                    if (Z) { break; }
                    DEY
                }
                LDY #2
                LDA [tP], Y
                TAX
                INY
                LDA [tP], Y
                STA tPH
                STX tPL
            }
            // its end: tP + its size
            CLC
            LDA tPL
            LDY #0
            ADC [tP], Y
            TAX
            LDA tPH
            INY
            ADC [tP], Y
            CMP ZP.ACCH
            if (Z)
            {
                CPX #0
                if (Z)
                {
                    CLC
                    LDA tPL
                    ADC #4
                    STA ZP.ACCL
                    LDA tPH
                    ADC #0
                    STA ZP.ACCH
                }
            }
        }
        // treePage * 256 up to ACC
        STZ File.SectorSourceL
        LDA #treePage
        STA File.SectorSourceH
        LDA ZP.ACCL
        STA File.TransferLengthL
        SEC
        LDA ZP.ACCH
        SBC #treePage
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

    // Loads the tree from the file at STR, before anything else uses the heap. C clear on an
    // error (shown).
    Load()
    {
        STZ ZP.IDXL
        LDA #treePage
        STA ZP.IDXH
        STZ ZP.ACCL
        CLC
        LDA ZP.HEAPSTART
        ADC ZP.HEAPSIZE
        SEC
        SBC #treePage
        STA ZP.ACCH
        LDA # FileType.Any
        File.Load();
        if (NC)
        {
            LDA # Error.SourceLoadingError
            Errors.Show();
            return;
        }
        LDY #2
        LDA [ZP.IDX], Y
        STA AST.astRootL
        INY
        LDA [ZP.IDX], Y
        STA AST.astRootH
        INY
        LDA [ZP.IDX], Y
        STA ZP.FREELISTL
        INY
        LDA [ZP.IDX], Y
        STA ZP.FREELISTH
        // the pages below treePage: one free block before the others
        SEC
        LDA #treePage
        SBC ZP.HEAPSTART
        if (NZ)
        {
            STZ tPL
            LDX ZP.HEAPSTART
            STX tPH
            LDY #1
            STA [tP], Y                 // its size: those pages
            DEY
            TYA
            STA [tP], Y
            LDY #2
            LDA ZP.FREELISTL
            STA [tP], Y
            INY
            LDA ZP.FREELISTH
            STA [tP], Y
            STZ ZP.FREELISTL
            STX ZP.FREELISTH
        }
        SEC
    }

    // Deletes the file at STR (the tree, once used)
    Delete()
    {
        File.Delete();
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

    const byte run = 0x59;                // 1 with -r: compile, assemble and run

    // "-r" first on the command line: run = 1. Then the source's path: C clear if there is none
    // (shown), else sourceName = STR = it, ".c" added when its last part has no '.'.
    Arguments()
    {
        STZ run
        LDA #1
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z) { INC run }
            }
        }
        Args.Count();
        SEC
        SBC run
        CMP #2
        if (NC)
        {
            LDA # Error.SourceNotFound
            Errors.Show();
            return;
        }
        LDA run
        INC A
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

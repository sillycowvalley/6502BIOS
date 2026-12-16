unit HstIn
{
    // hc3's view of name.hst (HstOut wrote it; Docs/Hopper.md section 4): the file read whole, its
    // types put back into Types' tables, each declaration's record found by its number, each
    // method's trees put back at Ast.Area when hc3 compiles it.
    //
    // A declaration's record (as HstOut wrote it):
    //   0 its kind (Decls' K...), 1 its flags (FSystem 1, FEntry 2, FProperty 4; FWorked 0x80 when
    //   hc2 worked it out), 2 its type, 3 its parameters' count, 4 a system method's opcode, 5 its
    //   operand, 6 its label's length and then its characters; then a worked-out method's
    //   parameters, 2 bytes each: its type, 1 for ref

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte RKind      = 0;
    const byte RFlags     = 1;
    const byte RType      = 2;
    const byte RCount     = 3;
    const byte RSysOp     = 4;
    const byte RSysOperand = 5;
    const byte RLabel     = 6;

    const byte FSystem   = 1;
    const byte FEntry    = 2;
    const byte FProperty = 4;
    const byte FWorked   = 0x80;

    const byte KMethod   = 7;               // (Decls.KMethod)
    const byte KDelegate = 5;               // (Decls.KDelegate)

    const byte hstSlots  = 0x70;            // 0x70-0x7F
    const byte CountL    = hstSlots+0;      // the declarations
    const byte CountH    = hstSlots+1;
    const byte indexL    = hstSlots+2;      // each declaration's record (2 bytes each)
    const byte indexH    = hstSlots+3;
    const byte treesL    = hstSlots+4;      // each declaration's trees in the file (2 bytes each; 0 none)
    const byte treesH    = hstSlots+5;
    const byte marksL    = hstSlots+6;      // a byte for each declaration (Mark)
    const byte marksH    = hstSlots+7;
    const uint p         = hstSlots+8;
    const byte pL        = hstSlots+8;
    const byte pH        = hstSlots+9;
    const byte methodsL  = hstSlots+10;     // the first method's trees in the file
    const byte methodsH  = hstSlots+11;
    const byte FreeL     = hstSlots+12;     // the memory after the indexes
    const byte FreeH     = hstSlots+13;

    // name.hst at the block's start, IDX just after it: its types and declarations indexed. C clear
    // if it is not an .hst.
    Load()
    {
        // name.hst streamed (FileStartLoad, FileNextStream): every method's trees left in the
        // file, each found from a list of entries at the block's start (its declaration, its
        // body's node, its trees' length, their place in the file: 8 bytes each), then the rest
        // of the file read whole after the list
        Pass.FileNameIn();
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC) { Pass.CannotRead(); }
        STZ posL
        STZ posH
        STZ bufPos
        STZ bufLen
        STZ bufLenH
        LDA #1
        STA opened
        LDA Pass.blockL
        STA pL
        STA ZP.IDYL
        LDA Pass.blockH
        STA pH
        STA ZP.IDYH
        LDA #4
        STA ZP.ACCL
        STZ ZP.ACCH
        readBytes();                // the header, at the block's start for now
        LDY #0
        loop
        {
            LDA [p], Y
            CMP header, Y
            if (NZ) { CLC return; }
            INY
            CPY #4
            if (Z) { break; }
        }
        LDA pL
        STA methodsL
        LDA pH
        STA methodsH
        loop
        {
            LDA pL
            STA ZP.IDYL
            LDA pH
            STA ZP.IDYH
            LDA #2
            STA ZP.ACCL
            STZ ZP.ACCH
            readBytes();            // its declaration (0xFFFF after the last)
            LDY #1
            LDA [p]
            AND [p], Y
            CMP #0xFF
            if (Z) { break; }
            LDA #4
            STA ZP.ACCL
            STZ ZP.ACCH
            readBytes();            // its body's node and its trees' length
            LDY #6
            LDA posL
            STA [p], Y
            INY
            LDA posH
            STA [p], Y              // where its trees are
            LDY #4
            LDA [p], Y
            STA ZP.ACCL
            INY
            LDA [p], Y
            STA ZP.ACCH
            skipBytes();
            LDA #8
            skip();
        }
        LDA #2                      // the 0xFFFF kept as the list's end
        skip();
        LDA pL                      // the rest of the file after the list
        STA ZP.IDYL
        LDA pH
        STA ZP.IDYH
        SEC
        LDA Pass.blockEndL
        SBC pL
        STA ZP.ACCL
        LDA Pass.blockEndH
        SBC pH
        STA ZP.ACCH
        readBytes();
        if (C) { Pass.OutOfMemory(); }      // (the room filled before the file ended)
        LDA ZP.IDYL
        STA FreeL
        LDA ZP.IDYH
        STA FreeH
        // the types
        LDA [p]
        STA Types.count
        LDA #1
        skip();
        LDX #Types.simpleCount
        loop
        {
            CPX Types.count
            if (Z) { break; }
            LDA [p]
            STA Types.kinds, X
            LDY #1
            LDA [p], Y
            STA Types.elements, X
            INY
            LDA [p], Y
            STA Types.extrasL, X
            INY
            LDA [p], Y
            STA Types.extrasH, X
            LDA #4
            skip();
            INX
        }
        // the declarations: the indexes, then each record found
        LDA [p]
        STA CountL
        LDY #1
        LDA [p], Y
        STA CountH
        LDA #2
        skip();
        take();
        STA indexL
        STY indexH
        take();
        STA treesL
        STY treesH
        take();
        STA marksL
        STY marksH
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA ZP.ACCL
            CMP CountL
            if (Z)
            {
                LDA ZP.ACCH
                CMP CountH
                if (Z) { break; }
            }
            entryOf();              // IDX: the declaration's 2 bytes in indexL
            LDA pL
            STA [ZP.IDX]
            LDY #1
            LDA pH
            STA [ZP.IDX], Y
            // none of its trees yet, not marked
            treeEntryOf();
            LDA #0
            STA [ZP.IDX]
            LDY #1
            STA [ZP.IDX], Y
            markOf();
            LDA #0
            STA [ZP.IDX]
            // past it: 7 and its label, then a worked-out method's parameters
            LDY #RLabel
            LDA [p], Y
            CLC
            ADC #7
            STA ZP.TOP0
            LDA [p]
            CMP #KDelegate
            if (Z) { LDA #KMethod }
            CMP #KMethod
            if (Z)
            {
                LDY #RFlags
                LDA [p], Y
                AND #FWorked
                if (NZ)
                {
                    LDY #RCount
                    LDA [p], Y
                    ASL A
                    CLC
                    ADC ZP.TOP0
                    STA ZP.TOP0
                }
            }
            LDA ZP.TOP0
            skip();
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
        }
        // the globals: how many, then each its declaration and its starting value's tree
        LDA [p]
        STA GlobalCount
        LDA #2
        skip();
        LDA pL
        STA GlobalsL
        LDA pH
        STA GlobalsH
        // the records used: after the globals (4 bytes each)
        LDA GlobalCount
        ASL A
        ASL A
        skip();
        LDA pL
        STA RecordsL
        LDA pH
        STA RecordsH
        // each method's trees: found from its declaration
        LDA methodsL
        STA pL
        LDA methodsH
        STA pH
        loop
        {
            LDY #1
            LDA [p]
            AND [p], Y
            CMP #0xFF
            if (Z) { break; }
            LDA [p]
            STA ZP.ACCL
            LDA [p], Y
            STA ZP.ACCH
            treeEntryOf();
            LDA pL
            STA [ZP.IDX]
            LDY #1
            LDA pH
            STA [ZP.IDX], Y
            LDA #8
            skip();
        }
        SEC
    }

    // ---- name.hst as a stream ----

    const byte[] opened = { 0 };            // 1 while the stream is name.hst's
    const byte[] posL   = { 0 };            // the bytes read from it so far
    const byte[] posH   = { 0 };
    const byte[] bufPos = { 0 };            // the next byte in File.FileDataBuffer
    const byte[] bufLen = { 0 };            // the bytes there (bufLenH 1: 256)
    const byte[] bufLenH = { 0 };
    const byte[] toSkip = { 0 };            // skipBytes: just count them
    const byte[] n      = { 0 };            // stream: the bytes taken from the chunk this time (0: 256)

    // ACC bytes of the stream to IDY on (IDY after them); C clear if it ended first
    readBytes()
    {
        STZ toSkip
        stream();
    }

    // ACC bytes of the stream passed over
    skipBytes()
    {
        LDA #1
        STA toSkip
        stream();
    }

    stream()
    {
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { SEC return; }
            LDA bufLenH             // the chunk used up?
            if (Z)
            {
                LDA bufPos
                CMP bufLen
                if (Z)
                {
                    LDA ZP.IDYL
                    PHA
                    LDA ZP.IDYH
                    PHA
                    LDA ZP.ACCL
                    PHA
                    LDA ZP.ACCH
                    PHA
                    File.NextStream();
                    PLA
                    STA ZP.ACCH
                    PLA
                    STA ZP.ACCL
                    PLA
                    STA ZP.IDYH
                    PLA
                    STA ZP.IDYL
                    if (NC) { CLC return; }
                    LDA File.TransferLengthL
                    STA bufLen
                    LDA File.TransferLengthH
                    STA bufLenH
                    ORA bufLen
                    if (Z) { CLC return; }
                    STZ bufPos
                }
            }
            // n = what the chunk has left (bufLen - bufPos, 256 when bufLenH), at most ACC
            SEC
            LDA bufLen
            SBC bufPos
            STA n                   // 0 here: 256
            LDA ZP.ACCH
            if (Z)
            {
                LDA n
                if (Z) { LDA ZP.ACCL STA n }
                else
                {
                    LDA ZP.ACCL
                    CMP n
                    if (NC) { STA n }
                }
            }
            LDX bufPos
            LDA toSkip
            if (Z)
            {
                LDY #0
                loop
                {
                    LDA File.FileDataBuffer, X
                    STA [ZP.IDY], Y
                    INX
                    INY
                    CPY n
                    if (Z) { break; }
                }
                // (n 0 is 256: Y wraps to 0 again)
                CLC
                LDA ZP.IDYL
                ADC n
                STA ZP.IDYL
                if (C) { INC ZP.IDYH }
                LDA n
                if (Z) { INC ZP.IDYH }
            }
            else
            {
                TXA
                CLC
                ADC n
                TAX
            }
            STX bufPos
            LDA n                   // 256 taken: the chunk is used up
            if (Z) { STZ bufLenH }
            else
            {
                CPX #0
                if (Z) { STZ bufLenH }
            }
            CLC                     // pos += n, ACC -= n (n 0: 256)
            LDA posL
            ADC n
            STA posL
            LDA posH
            ADC #0
            STA posH
            SEC
            LDA ZP.ACCL
            SBC n
            STA ZP.ACCL
            LDA ZP.ACCH
            SBC #0
            STA ZP.ACCH
            LDA n
            if (Z)
            {
                INC posH
                DEC ZP.ACCH
            }
        }
    }

    const byte[] header = { 'H', 'S', 'T', 1 };
    const byte[] GlobalCount = { 0 };
    const byte[] GlobalsL = { 0 };          // the globals' list in the file: 4 bytes each
    const byte[] GlobalsH = { 0 };

    const byte[] RecordsL = { 0 };          // the records used: each its declaration (2), its
    const byte[] RecordsH = { 0 };          // slots, its members' count, each member's type and slot

    const byte[] DebugL = { 0 };            // -g: the files after the records (0: not found yet)
    const byte[] DebugH = { 0 };

    // IDY = the debug section's files (-g: after the records' 0xFFFF): a count, then each its
    // length and characters
    Files()
    {
        LDA DebugH
        if (Z)
        {
            FirstRecord();
            loop
            {
                RecordsEnd();
                if (C) { break; }
                NextRecord();
            }
            CLC
            LDA ZP.IDYL
            ADC #2
            STA DebugL
            LDA ZP.IDYH
            ADC #0
            STA DebugH
        }
        LDA DebugL
        STA ZP.IDYL
        LDA DebugH
        STA ZP.IDYH
    }

    // IDY = the entry after the files: each declaration (2), its file, its line (2)
    entries()
    {
        Files();
        LDA [ZP.IDY]
        TAX                         // the files
        INC ZP.IDYL
        if (Z) { INC ZP.IDYH }
        loop
        {
            CPX #0
            if (Z) { return; }
            LDA [ZP.IDY]
            SEC                     // past its length and characters
            ADC ZP.IDYL
            STA ZP.IDYL
            if (C) { INC ZP.IDYH }
            DEX
        }
    }

    // Declaration ACC's place (-g): A its file, X and Y its line (low, high); C clear if hc2 gave none
    Where()
    {
        entries();
        loop
        {
            LDY #1
            LDA [ZP.IDY]
            AND [ZP.IDY], Y
            CMP #0xFF
            if (Z) { CLC return; }
            LDA [ZP.IDY]
            CMP ZP.ACCL
            if (Z)
            {
                LDA [ZP.IDY], Y
                CMP ZP.ACCH
                if (Z)
                {
                    LDY #3
                    LDA [ZP.IDY], Y
                    TAX
                    INY
                    LDA [ZP.IDY], Y
                    PHA
                    LDY #2
                    LDA [ZP.IDY], Y
                    PLY
                    SEC
                    return;
                }
            }
            CLC
            LDA ZP.IDYL
            ADC #5
            STA ZP.IDYL
            if (C) { INC ZP.IDYH }
        }
    }

    // IDY = the first record's entry (its declaration 0xFFFF: none)
    FirstRecord()
    {
        LDA RecordsL
        STA ZP.IDYL
        LDA RecordsH
        STA ZP.IDYH
    }

    // IDY = the entry after the one at IDY
    NextRecord()
    {
        LDY #3
        LDA [ZP.IDY], Y
        ASL A
        CLC
        ADC #4
        ADC ZP.IDYL
        STA ZP.IDYL
        if (C) { INC ZP.IDYH }
    }

    // C set if IDY is past the last record
    RecordsEnd()
    {
        LDY #1
        LDA [ZP.IDY]
        AND [ZP.IDY], Y
        CMP #0xFF
        if (Z) { SEC return; }
        CLC
    }

    // IDY = the entry of the record ACC
    RecordOf()
    {
        FirstRecord();
        loop
        {
            RecordsEnd();
            if (C) { return; }
            LDA [ZP.IDY]
            CMP ZP.ACCL
            if (Z)
            {
                LDY #1
                LDA [ZP.IDY], Y
                CMP ZP.ACCH
                if (Z) { return; }
            }
            NextRecord();
        }
    }

    // ACC = global X's declaration, TOP0/1 its starting value's tree (0: none)
    Global()
    {
        TXA
        ASL A
        ASL A
        CLC
        ADC GlobalsL
        STA ZP.IDXL
        LDA GlobalsH
        ADC #0
        STA ZP.IDXH
        LDA [ZP.IDX]
        STA ZP.ACCL
        LDY #1
        LDA [ZP.IDX], Y
        STA ZP.ACCH
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDX], Y
        STA ZP.TOP1
    }

    // p += A
    skip()
    {
        CLC
        ADC pL
        STA pL
        if (C) { INC pH }
    }

    // A, Y = 2 bytes for each declaration taken from Free
    take()
    {
        LDA FreeL
        PHA
        LDA FreeH
        PHA
        LDA CountL
        ASL A
        STA ZP.TOP0
        LDA CountH
        ROL A
        STA ZP.TOP1
        CLC
        LDA FreeL
        ADC ZP.TOP0
        STA FreeL
        LDA FreeH
        ADC ZP.TOP1
        STA FreeH
        CMP #(Ast.Area / 256)
        if (C) { Pass.OutOfMemory(); }
        PLY
        PLA
    }

    // IDX = the place of declaration ACC's entry in the table at A (low), Y (high): 2 bytes each
    entryAt()
    {
        STA ZP.IDXL
        STY ZP.IDXH
        LDA ZP.ACCL
        ASL A
        STA ZP.TOP2
        LDA ZP.ACCH
        ROL A
        STA ZP.TOP3
        CLC
        LDA ZP.IDXL
        ADC ZP.TOP2
        STA ZP.IDXL
        LDA ZP.IDXH
        ADC ZP.TOP3
        STA ZP.IDXH
    }

    entryOf()
    {
        LDA indexL
        LDY indexH
        entryAt();
    }

    treeEntryOf()
    {
        LDA treesL
        LDY treesH
        entryAt();
    }

    // IDX = declaration ACC's mark (a byte)
    markOf()
    {
        CLC
        LDA marksL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA marksH
        ADC ZP.ACCH
        STA ZP.IDXH
    }

    // IDX = the record of declaration ACC
    Record()
    {
        entryOf();
        LDY #1
        LDA [ZP.IDX], Y
        TAX
        LDA [ZP.IDX]
        STA ZP.IDXL
        STX ZP.IDXH
    }

    // IDY = the parameters (type, ref: 2 bytes each) of the method whose record is at IDX
    Params()
    {
        LDY #RLabel
        LDA [ZP.IDX], Y
        CLC
        ADC #7
        ADC ZP.IDXL
        STA ZP.IDYL
        LDA ZP.IDXH
        ADC #0
        STA ZP.IDYH
    }

    // Declaration ACC marked (hc3's queue): C set if it was already
    Mark()
    {
        markOf();
        LDA [ZP.IDX]
        if (NZ) { SEC return; }
        LDA #1
        STA [ZP.IDX]
        CLC
    }

    // ACC = the first method's declaration (the entry: hc2 binds it first)
    Entry()
    {
        LDA methodsL
        STA ZP.IDXL
        LDA methodsH
        STA ZP.IDXH
        LDA [ZP.IDX]
        STA ZP.ACCL
        LDY #1
        LDA [ZP.IDX], Y
        STA ZP.ACCH
    }

    // Method ACC's trees put back at Ast.Area from the file: ACC its body's node. Read on from
    // where the stream is when they are after it (hc3 asks in about the order hc2 wrote them),
    // else name.hst opened again and read from its start.
    Trees()
    {
        treeEntryOf();
        LDY #1
        LDA [ZP.IDX], Y
        STA pH
        LDA [ZP.IDX]
        STA pL
        LDA opened
        if (NZ)
        {
            LDY #7                  // its place before the stream's: from the start again
            LDA [p], Y
            CMP posH
            if (Z)
            {
                DEY
                LDA [p], Y
                CMP posL
            }
            if (NC) { STZ opened }
        }
        LDA opened
        if (Z)
        {
            Pass.FileNameIn();
            LDA # File.FileType.Any
            File.StartLoad();
            if (NC) { Pass.CannotRead(); }
            STZ posL
            STZ posH
            STZ bufPos
            STZ bufLen
            STZ bufLenH
            LDA #1
            STA opened
        }
        SEC                         // up to its trees
        LDY #6
        LDA [p], Y
        SBC posL
        STA ZP.ACCL
        INY
        LDA [p], Y
        SBC posH
        STA ZP.ACCH
        skipBytes();
        LDA #(Ast.Area % 256)       // its trees
        STA ZP.IDYL
        LDA #(Ast.Area / 256)
        STA ZP.IDYH
        LDY #4
        LDA [p], Y
        STA ZP.ACCL
        INY
        LDA [p], Y
        STA ZP.ACCH
        readBytes();
        LDA ZP.IDYL
        STA Ast.freeL
        LDA ZP.IDYH
        STA Ast.freeH
        LDY #2
        LDA [p], Y
        STA ZP.ACCL
        INY
        LDA [p], Y
        STA ZP.ACCH                 // its body
    }

}

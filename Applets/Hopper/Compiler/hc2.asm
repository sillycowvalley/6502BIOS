// hc2 name: the second pass of the board's Hopper compiler (Docs/Hopper.md section 4). Reads
// name.hsy (hc's), compiles the program's entry and each method a call reaches, in the IDE's order,
// and writes name.hsa: the instructions the IDE's compiler writes (src/Hopper6502.Hopper/Compiler),
// which hasm (chained: "@hasm name") makes into the program.
program HC2
{
    #define CPU_65C02S

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Print"
    uses "../../System/Long"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/ErrorFile"

    uses "../VM/OpCodes"
    uses "Tokens"
    uses "Names"
    uses "Decls"
    uses "Ast"
    uses "Parse"
    uses "Types"
    uses "Emit"
    uses "Decls2"
    uses "Expr"
    uses "Compile"
    uses "Output"

    friend Decls2, Output, Expr, Compile, Emit, Parse, Types, Ast;

    // zero page: hc2 0x59-0x5F and 0xD0-0xDF; Parse 0x60-0x6F; Decls2 0x70-0x7F; Emit 0x80-0x9F;
    // Compile and Expr 0xA0-0xBF; Ast 0xC0-0xC7; Types 0xC8-0xCF
    const byte savedSP   = 0x59;
    const byte blockL    = 0x5A;            // the memory hc2 works in
    const byte blockH    = 0x5B;
    const byte blockEndL = 0x5C;
    const byte blockEndH = 0x5D;
    const uint ptr       = 0xD0;
    const byte ptrL      = 0xD0;
    const byte ptrH      = 0xD1;
    const byte i         = 0xD2;
    const byte FileNumber = 0xD3;           // the file the error is in (its unit's)
    const byte ErrLineL  = 0xD4;
    const byte ErrLineH  = 0xD5;

    const byte[] baseName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const string extHsy    = ".hsy";
    const string extHsa    = ".hsa";
    const string chainHasm = "@hasm ";
    const string msgUsage  = "usage: hc2 name\n";
    const string msgRead   = "cannot read ";
    const string msgWrite  = "cannot write ";
    const string msgMemory = "out of memory\n";
    const string msgBadHsy = "not hc's: ";

    Hopper()
    {
        TSX
        STX savedSP
        STX Parse.FailSP
        compile();
    }

    // Prints the string at A (low), Y (high)
    Text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    // An error printed: back to the shell with the exit status Failed
    stop()
    {
        LDA # BIOSInterface.Failed
        STA ZP.LastError
        LDX savedSP
        TXS
        CLC
    }

    failWith()
    {
        ErrorFile.Start();
        Text();
        stop();
    }

    OutOfMemory()
    {
        LDA #(msgMemory % 256)
        LDY #(msgMemory / 256)
        failWith();
    }

    // A compile error: "path(line): message" (A, Y the message; the line Parse.Line of the file
    // FileNumber) then stop
    Fail()
    {
        PHA
        PHY
        ErrorFile.Start();
        LDX FileNumber
        Decls2.FilePath();
        Text();
        LDA #'('
        Print.Char();
        LDA Parse.LineL
        STA ZP.TOP0
        LDA Parse.LineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #')'
        Print.Char();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        PLY
        PLA
        Text();
        Print.NewLine();
        stop();
    }

    compile()
    {
        arguments();
        load();
        Compile.Program();          // compiles the entry and every method it reaches
        Output.Write();             // name.hsa
        // name.hsy is hc's: let it go, and chain hasm
        LDA #(extHsy % 256)
        LDY #(extHsy / 256)
        NameWith();
        LDA #(fileName % 256)
        STA ZP.STRL
        LDA #(fileName / 256)
        STA ZP.STRH
        File.Delete();
        chain();
    }

    // baseName = the argument; fileName = it with ".hsy"
    arguments()
    {
        Args.Count();
        CMP #2
        if (NZ)
        {
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            failWith();
        }
        LDA #1
        Args.GetArg();
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA baseName, Y
            if (Z) { break; }
            INY
            CPY #56
            if (Z) { LDA #0 STA baseName, Y break; }
        }
        LDA #(extHsy % 256)
        LDY #(extHsy / 256)
        NameWith();
    }

    // fileName = baseName and the extension at A, Y
    NameWith()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #0
        loop
        {
            LDA baseName, X
            STA fileName, X
            if (Z) { break; }
            INX
        }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA fileName, X
            if (Z) { break; }
            INX
            INY
        }
    }

    // name.hsy into memory (the block's start), then its tables read (Decls2.Load)
    load()
    {
        // the block: all the heap but 512 bytes
        Memory.Maximum();
        SEC
        LDA ZP.ACCH
        SBC #2
        STA ZP.ACCH
        if (NC) { OutOfMemory(); }
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Memory.AllocateRaw();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        if (NC) { OutOfMemory(); }
        LDA ZP.IDXL
        STA blockL
        LDA ZP.IDXH
        STA blockH
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        STA blockEndL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA blockEndH
        // the file, whole
        LDA #(fileName % 256)
        STA ZP.STRL
        LDA #(fileName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Load();                // IDX the block, ACC its size
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgRead % 256)
            LDY #(msgRead / 256)
            Text();
            LDA #(fileName % 256)
            LDY #(fileName / 256)
            Text();
            Print.NewLine();
            stop();
        }
        // the rest of the block after it: the tables, the trees, the items
        CLC
        LDA blockL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA blockH
        ADC ZP.ACCH
        STA ZP.IDXH
        LDA blockL
        STA ptrL
        LDA blockH
        STA ptrH
        Decls2.Load();              // C clear: not an .hsy
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgBadHsy % 256)
            LDY #(msgBadHsy / 256)
            Text();
            LDA #(fileName % 256)
            LDY #(fileName / 256)
            Text();
            Print.NewLine();
            stop();
        }
    }

    // "@hasm name"
    chain()
    {
        LDX #0
        loop
        {
            LDA chainHasm, X
            if (Z) { break; }
            STA fileName, X
            INX
        }
        LDY #0
        loop
        {
            LDA baseName, Y
            STA fileName, X
            if (Z) { break; }
            INX
            INY
        }
        LDA #(fileName % 256)
        STA ZP.STRL
        LDA #(fileName / 256)
        STA ZP.STRH
        Args.Chain();
    }

    // C set if the name numbered ACC is "_" (Parse)
    IsUnderscore()
    {
        Decls2.NameAt();            // IDX: its length, then its letters
        LDA [ZP.IDX]
        CMP #1
        if (NZ) { CLC return; }
        LDY #1
        LDA [ZP.IDX], Y
        CMP #'_'
        if (NZ) { CLC return; }
        SEC
    }

    // A = the size of the instruction A (its byte), X (1: EXT) (OpCodes.opCodes' Arguments)
    OpSize()
    {
        OpArguments();              // A = its Arguments
        PHA
        AND #0x80
        if (NZ) { LDA #2 } else { LDA #1 }
        STA i                       // the opcode (and EXT)
        PLA
        AND #0x7F
        // each part: Byte and Relative 1, Word and Address 2
        STA ptrL
        ASL A
        CLC
        ADC ptrL                    // * 3
        TAX
        loop
        {
            LDA OpCodes.ArgumentParts, X
            if (Z) { break; }
            CMP # OpCodes.Arguments.Word
            if (C) { INC i }        // Word, Address: 2
            INC i
            INX
        }
        LDA i
    }

    // A = the Arguments (with 0x80 for EXT) of the instruction A, X; ptr at its name's length
    OpArguments()
    {
        STA i
        CPX #0
        if (NZ) { LDA #0x80 } else { LDA #0 }
        STA ptrH                    // the EXT bit wanted
        LDA #(OpCodes.opCodes % 256)
        STA ZP.IDXL
        LDA #(OpCodes.opCodes / 256)
        STA ZP.IDXH
        loop
        {
            LDA [ZP.IDX]
            CMP i
            if (Z)
            {
                LDY #1
                LDA [ZP.IDX], Y
                AND #0x80
                CMP ptrH
                if (Z)
                {
                    LDA [ZP.IDX], Y
                    PHA
                    CLC
                    LDA ZP.IDXL
                    ADC #2
                    STA ptrL
                    LDA ZP.IDXH
                    ADC #0
                    STA ptrH
                    PLA
                    return;
                }
            }
            LDY #2
            LDA [ZP.IDX], Y
            CLC
            ADC #3
            ADC ZP.IDXL
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
        }
    }
}

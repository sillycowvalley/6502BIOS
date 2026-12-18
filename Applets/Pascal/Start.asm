unit Start
{
    // pas's start and end (Applets/Pascal/Docs/Pas.md): the arguments, the source and its
    // includes, the tables and the output (Begin, in pas.003: run once), then after Parse.Program
    // the chain to asm (Finish, in pas.001). Not in pas: pas keeps that memory for the names.

    friend Pas;

    const byte run     = 0x5B;            // 1 with -r: compile, assemble and run

    const string extPas      = ".pas";
    const string extAsm      = ".asm";
    const string chainAsm    = "@asm ";       // '@': a quiet line (Docs/Shell.md)
    const string chainAsmRun = "@asm -r ";
    const string msgUsage    = "usage: pas [-r] name\n";
    const string msgCompiling = "Compiling ";
    const string msgWrote    = "Wrote ";
    const string msgNotFound = "file not found: ";
    const string msgMemory   = "out of memory\n";
    const string msgNoWrite  = "cannot write ";

    // The start (pas.003, pas's stub Begin): the arguments, the source, the tables, the output
    // open and the first token. C clear if it failed (and said why).
    Begin()
    {
        arguments();
        if (NC) { return; }
        LDA #(msgCompiling % 256)
        LDY #(msgCompiling / 256)
        text();
        LDA #(Fail.srcName % 256)
        LDY #(Fail.srcName / 256)
        text();
        Print.NewLine();
        load();
        if (NC) { return; }
        Types.Init();
        if (NC) { outOfMemory(); CLC return; }
        Gen.Init();
        if (NC) { outOfMemory(); CLC return; }
        Symbols.Init();
        if (NC) { outOfMemory(); CLC return; }
        LDA #(Fail.outName % 256)
        STA ZP.STRL
        LDA #(Fail.outName / 256)
        STA ZP.STRH
        AsmOut.Open();
        if (NC) { noWrite(); return; }
        INC Fail.outOpen
        Scanner.Next();
        SEC
    }

    // The end (pas.001, after Parse.Program: pas's stub Finish): the output closed, and the chain
    // to asm. C clear if it failed (and said why).
    Finish()
    {
        STZ Fail.outOpen
        AsmOut.Close();
        if (NC) { noWrite(); return; }
        LDA #(msgWrote % 256)
        LDY #(msgWrote / 256)
        text();
        LDA #(Fail.outName % 256)
        LDY #(Fail.outName / 256)
        text();
        Print.NewLine();
        LDA #(Fail.chainLine % 256)
        STA ZP.STRL
        LDA #(Fail.chainLine / 256)
        STA ZP.STRH
        Args.Chain();
        SEC
    }

    // "cannot write" the output, C clear
    noWrite()
    {
        ErrorFile.Start();
        LDA #(msgNoWrite % 256)
        LDY #(msgNoWrite / 256)
        text();
        LDA #(Fail.outName % 256)
        LDY #(Fail.outName / 256)
        text();
        Print.NewLine();
        CLC
    }

    // Prints the string at A (low), Y (high)
    text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    outOfMemory()
    {
        ErrorFile.Start();
        LDA #(msgMemory % 256)
        LDY #(msgMemory / 256)
        text();
    }

    // "-r" first: run = 1. Then the source: Fail.srcName (".pas" added when its last part has no
    // '.'), Fail.outName (it with ".asm" for its extension) and Fail.chainLine ("asm [-r] Fail.outName").
    // C clear if there is no source (the usage shown).
    arguments()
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
            ErrorFile.Start();
            LDA #(msgUsage % 256)
            LDY #(msgUsage / 256)
            text();
            CLC
            return;
        }
        LDA run
        INC A
        Args.GetArg();
        LDX #0xFF                           // the '.' of the last part
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA Fail.srcName, Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { TYA TAX }
            CMP #'/'
            if (Z) { LDX #0xFF }
            INY
            CPY #56
            if (Z) { LDA #0 STA Fail.srcName, Y break; }
        }
        CPX #0xFF
        if (Z)
        {
            // no extension: ".pas" (the '.' is where the base ended)
            STY ZP.TEMP
            LDX #0
            loop
            {
                LDA extPas, X
                STA Fail.srcName, Y
                if (Z) { break; }
                INX
                INY
            }
            LDX ZP.TEMP
        }
        // Fail.outName = the base and ".asm"
        STX ZP.TEMP
        LDY #0
        loop
        {
            CPY ZP.TEMP
            if (Z) { break; }
            LDA Fail.srcName, Y
            STA Fail.outName, Y
            INY
        }
        LDX #0
        loop
        {
            LDA extAsm, X
            STA Fail.outName, Y
            if (Z) { break; }
            INX
            INY
        }
        // Fail.chainLine = "asm " or "asm -r ", and Fail.outName
        LDX #0
        LDY #0
        loop
        {
            LDA run
            if (Z) { LDA chainAsm, X }
            else   { LDA chainAsmRun, X }
            if (Z) { break; }
            STA Fail.chainLine, Y
            INX
            INY
        }
        LDX #0
        loop
        {
            LDA Fail.outName, X
            STA Fail.chainLine, Y
            if (Z) { break; }
            INX
            INY
        }
        SEC
    }

    // The source into the heap, a 0 after it: Scanner.sPos at its start. C clear if it could not be.
    load()
    {
        LDA #(Fail.srcName % 256)
        STA ZP.STRL
        LDA #(Fail.srcName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Size();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNotFound % 256)
            LDY #(msgNotFound / 256)
            text();
            LDA #(Fail.srcName % 256)
            LDY #(Fail.srcName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        LDA ZP.TOP0
        CLC
        ADC #1
        STA ZP.ACCL
        LDA ZP.TOP1
        ADC #0
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { outOfMemory(); CLC return; }
        LDA ZP.IDXL
        STA Scanner.sPosL
        LDA ZP.IDXH
        STA Scanner.sPosH
        LDA ZP.TOP0
        STA ZP.ACCL
        LDA ZP.TOP1
        STA ZP.ACCH
        LDA #(Fail.srcName % 256)
        STA ZP.STRL
        LDA #(Fail.srcName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { outOfMemory(); CLC return; }
        // a 0 after the bytes loaded
        CLC
        LDA Scanner.sPosL
        ADC ZP.ACCL
        STA ZP.IDXL
        LDA Scanner.sPosH
        ADC ZP.ACCH
        STA ZP.IDXH
        LDA #0
        STA [ZP.IDX]
        LDA #1
        STA Scanner.sLineL
        STZ Scanner.sLineH
        LDA #(Fail.srcName % 256)
        LDY #(Fail.srcName / 256)
        Scanner.Includes();                 // {$I name}: a buffer for the largest
        if (NC) { outOfMemory(); CLC return; }
    }
}

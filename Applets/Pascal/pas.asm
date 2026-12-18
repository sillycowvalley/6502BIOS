program Pas
{
    // pas: compiles a Pascal program (Applets/Pascal/Docs/Pas.md) to Hopper Assembly in one
    // pass. "pas sieve" reads sieve.pas, writes sieve.asm and asks the shell to run
    // "@asm sieve.asm" (the BIOS's Chain call, a quiet line), which makes the program sieve;
    // "pas -r sieve" chains "@asm -r sieve.asm", which also runs it. A failure leaves the exit
    // status Failed (Docs/Shell.md), and with /.turbo.err there the error line goes there too
    // (System/ErrorFile, for turbo). The source is loaded whole first: the
    // BIOS has one file open at a time, and the output is written as it is made.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Char"
    uses "../System/ErrorFile"
    uses "../C/AsmOut"

    uses "Scanner"
    uses "Symbols"
    uses "Gen"
    uses "Expr"
    uses "Parse"
    uses "Loops"
    uses "Types"
    uses "Desig"

    friend Scanner, Symbols, Gen, Expr, Parse, Loops, Types, Desig;

    const byte run     = 0x5B;            // 1 with -r: compile, assemble and run
    const byte savedSP = 0x5C;            // the stack as Hopper() found it: an error goes back to it
    const byte outOpen = 0x5D;            // not 0 once the output is open

    const byte[] IdBuf     = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] StrBuf    = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] srcName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] outName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] chainLine = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0 };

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
    const string msgLine     = "line ";
    const string msgColon    = ": ";

    Hopper()
    {
        TSX
        STX savedSP
        STZ outOpen
        compile();
        if (NC) { failed(); }
    }

    // LastError = Failed (the exit status), unless a BIOS error is already there.
    failed()
    {
        LDA ZP.LastError
        if (Z)
        {
            LDA # BIOSInterface.Failed
            STA ZP.LastError
        }
    }

    // Compiles and chains asm. C clear if it failed (and said why).
    compile()
    {
        arguments();
        if (NC) { return; }
        LDA #(msgCompiling % 256)
        LDY #(msgCompiling / 256)
        text();
        LDA #(srcName % 256)
        LDY #(srcName / 256)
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
        LDA #(outName % 256)
        STA ZP.STRL
        LDA #(outName / 256)
        STA ZP.STRH
        AsmOut.Open();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNoWrite % 256)
            LDY #(msgNoWrite / 256)
            text();
            LDA #(outName % 256)
            LDY #(outName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        INC outOpen
        Scanner.Next();
        Parse.Program();
        STZ outOpen
        AsmOut.Close();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNoWrite % 256)
            LDY #(msgNoWrite / 256)
            text();
            LDA #(outName % 256)
            LDY #(outName / 256)
            text();
            Print.NewLine();
            CLC
            return;
        }
        LDA #(msgWrote % 256)
        LDY #(msgWrote / 256)
        text();
        LDA #(outName % 256)
        LDY #(outName / 256)
        text();
        Print.NewLine();
        LDA #(chainLine % 256)
        STA ZP.STRL
        LDA #(chainLine / 256)
        STA ZP.STRH
        Args.Chain();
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

    // "-r" first: run = 1. Then the source: srcName (".pas" added when its last part has no
    // '.'), outName (it with ".asm" for its extension) and chainLine ("asm [-r] outName").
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
            STA srcName, Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { TYA TAX }
            CMP #'/'
            if (Z) { LDX #0xFF }
            INY
            CPY #56
            if (Z) { LDA #0 STA srcName, Y break; }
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
                STA srcName, Y
                if (Z) { break; }
                INX
                INY
            }
            LDX ZP.TEMP
        }
        // outName = the base and ".asm"
        STX ZP.TEMP
        LDY #0
        loop
        {
            CPY ZP.TEMP
            if (Z) { break; }
            LDA srcName, Y
            STA outName, Y
            INY
        }
        LDX #0
        loop
        {
            LDA extAsm, X
            STA outName, Y
            if (Z) { break; }
            INX
            INY
        }
        // chainLine = "asm " or "asm -r ", and outName
        LDX #0
        LDY #0
        loop
        {
            LDA run
            if (Z) { LDA chainAsm, X }
            else   { LDA chainAsmRun, X }
            if (Z) { break; }
            STA chainLine, Y
            INX
            INY
        }
        LDX #0
        loop
        {
            LDA outName, X
            STA chainLine, Y
            if (Z) { break; }
            INX
            INY
        }
        SEC
    }

    // The source into the heap, a 0 after it: Scanner.sPos at its start. C clear if it could not be.
    load()
    {
        LDA #(srcName % 256)
        STA ZP.STRL
        LDA #(srcName / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Size();
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgNotFound % 256)
            LDY #(msgNotFound / 256)
            text();
            LDA #(srcName % 256)
            LDY #(srcName / 256)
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
        LDA #(srcName % 256)
        STA ZP.STRL
        LDA #(srcName / 256)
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
        SEC
    }

    // ---- errors: "line N: message", and the compile stops ---------

    const string eComment   = "comment not closed";
    const string eChar      = "unexpected character";
    const string eString    = "string not closed";
    const string eReal      = "real numbers are not taken yet";
    const string eDuplicate = "name declared twice: ";
    const string eTooMany   = "too many names or too much data";
    const string eInternal  = "internal error";
    const string eExpression = "expression expected";
    const string eUnknown   = "unknown name: ";
    const string eIndex     = "[ expected";
    const string eExpected  = "syntax error";
    const string eType      = "type mismatch";
    const string eOuter     = "an outer routine's variable is not reached yet";
    const string eArguments = "wrong arguments";
    const string eDivZero   = "division by zero";
    const string eRParen    = ") expected";
    const string eUnsupported = "not taken yet";
    const string eConstant  = "constant expected";
    const string eFor       = "a for variable must be a global integer, char or boolean";

    ErrorComment()   { LDA #(eComment % 256)     LDY #(eComment / 256)     fail(); }
    ErrorChar()      { LDA #(eChar % 256)        LDY #(eChar / 256)        fail(); }
    ErrorString()    { LDA #(eString % 256)      LDY #(eString / 256)      fail(); }
    ErrorReal()      { LDA #(eReal % 256)        LDY #(eReal / 256)        fail(); }
    ErrorTooMany()   { LDA #(eTooMany % 256)     LDY #(eTooMany / 256)     fail(); }
    ErrorInternal()  { LDA #(eInternal % 256)    LDY #(eInternal / 256)    fail(); }
    ErrorExpression() { LDA #(eExpression % 256) LDY #(eExpression / 256)  fail(); }
    ErrorIndex()     { LDA #(eIndex % 256)       LDY #(eIndex / 256)       fail(); }
    ErrorExpected()  { LDA #(eExpected % 256)    LDY #(eExpected / 256)    fail(); }
    ErrorType()      { LDA #(eType % 256)        LDY #(eType / 256)        fail(); }
    ErrorOuter()     { LDA #(eOuter % 256)       LDY #(eOuter / 256)       fail(); }
    ErrorArguments() { LDA #(eArguments % 256)   LDY #(eArguments / 256)   fail(); }
    ErrorDivZero()   { LDA #(eDivZero % 256)     LDY #(eDivZero / 256)     fail(); }
    ErrorUnsupported() { LDA #(eUnsupported % 256) LDY #(eUnsupported / 256) fail(); }
    ErrorConstant()  { LDA #(eConstant % 256)    LDY #(eConstant / 256)    fail(); }
    ErrorFor()       { LDA #(eFor % 256)         LDY #(eFor / 256)         fail(); }
    ErrorDuplicate() { LDA #(eDuplicate % 256)   LDY #(eDuplicate / 256)   failName(); }
    ErrorUnknown()   { LDA #(eUnknown % 256)     LDY #(eUnknown / 256)     failName(); }

    // ')' and past it
    ExpectRParen()
    {
        LDA Scanner.Tok
        CMP #Scanner.tRParen
        if (NZ)
        {
            LDA #(eRParen % 256)
            LDY #(eRParen / 256)
            fail();
        }
        Scanner.Next();
    }

    // "line N: " and the message A, Y, then the name in IdBuf
    failName()
    {
        PHA
        PHY
        lineIs();
        PLY
        PLA
        text();
        LDA #(IdBuf % 256)
        LDY #(IdBuf / 256)
        text();
        Print.NewLine();
        abort();
    }

    // "line N: " and the message A, Y
    fail()
    {
        PHA
        PHY
        lineIs();
        PLY
        PLA
        text();
        Print.NewLine();
        abort();
    }

    // "line N: "
    lineIs()
    {
        ErrorFile.Start();              // turbo's error file: this line
        LDA #(msgLine % 256)
        LDY #(msgLine / 256)
        text();
        LDA Scanner.sLineL
        STA ZP.TOP0
        LDA Scanner.sLineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #(msgColon % 256)
        LDY #(msgColon / 256)
        text();
    }

    // Back to the stack Hopper() found, the output closed and deleted, and back to the shell, failed
    abort()
    {
        LDX savedSP
        TXS
        LDA outOpen
        if (NZ)
        {
            AsmOut.Close();
            LDA #(outName % 256)
            STA ZP.STRL
            LDA #(outName / 256)
            STA ZP.STRH
            File.Delete();
            STZ ZP.LastError
        }
        failed();
    }
}

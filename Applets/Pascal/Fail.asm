unit Fail
{
    // pas's errors (Applets/Pascal/Docs/Pas.md): "line N: message", then the compile stops, the
    // output is closed and deleted, and pas returns to the shell with the exit status Failed.
    // With the names' and strings' buffers: in a unit of their own (not pas.asm, a program) so
    // that pas's overlays (pas.001, pas.002) reach them too.

    friend Pas, Start;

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
    const byte[] outName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // the source's name (Start.arguments) and the chain to asm: pas's, kept while the overlays come and go
    const byte[] srcName   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] chainLine = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0 };
    const string msgLine     = "line ";
    const string msgColon    = ": ";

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

    // Prints the string at A (low), Y (high)
    text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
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

    const string eInclude   = "cannot read include ";

    // an include that is not there (Scanner.incName)
    ErrorInclude()
    {
        LDX #0
        loop
        {
            LDA Scanner.incName, X
            STA IdBuf, X
            if (Z) { break; }
            INX
        }
        LDA #(eInclude % 256)
        LDY #(eInclude / 256)
        failName();
    }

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
        LDA Scanner.incVars+Scanner.incActive
        if (NZ)
        {
            LDA #(Scanner.incName % 256)    // in an include: "name line N: "
            LDY #(Scanner.incName / 256)
            text();
            Print.Space();
        }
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

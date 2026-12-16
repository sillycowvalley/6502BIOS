// hc2 name: the second pass of the board's Hopper compiler (Docs/Hopper.md section 4). Reads
// name.hsy (hc's); for the program's entry and each method it reaches, reads the body into trees
// and works out what each part means, as the IDE's compiler does (src/Hopper6502.Hopper/Compiler:
// its names and calls resolved, its types, its constants folded); writes the trees as name.hst
// and chains "@hc3 name", which makes the code.
program HC2
{
    #define CPU_65C02S

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Print"
    uses "../../System/Long"
    uses "../../System/Float"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/ErrorFile"

    uses "../VM/OpCodes"
    uses "Pass"
    uses "Tokens"
    uses "Names"
    uses "Decls"
    uses "Ast"
    uses "Parse"
    uses "Types"
    uses "Decls2"
    uses "Expr"
    uses "Spell"
    uses "Bind"
    uses "HstOut"

    friend Pass, Decls2, Expr, Parse, Types, Ast, Spell, Bind, HstOut;

    // zero page: Pass 0x59-0x5D and 0xD0-0xD2; hc2 0xD3-0xD5; Parse 0x60-0x6F; Decls2 0x70-0x7F;
    // Expr 0xA0-0xBF and 0xD8-0xD9; Ast 0xC0-0xC7; Types 0xC8-0xCF; Bind 0xD6-0xD7; Spell 0xDD-0xDF
    const byte FileNumber = 0xD3;           // the file the error is in (its unit's)

    const string extHsy    = ".hsy";
    const string chainHc3  = "@hc3 ";
    const string msgUsage  = "usage: hc2 [-r] [-g] name\n";
    const string msgBadHsy = "not hc's: ";

    Hopper()
    {
        Pass.Start();
        guarded();
        if (NC)
        {
            // a syntax error in a body: Parse's message, on its line
            LDA Parse.ErrorL
            LDY Parse.ErrorH
            Fail();
        }
    }

    // compile, Parse's errors coming back here (C clear)
    guarded()
    {
        TSX
        STX Parse.FailSP
        compile();
        SEC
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
        Pass.Text();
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
        Pass.Text();
        Print.NewLine();
        Pass.Stop();
    }

    compile()
    {
        LDA #(extHsy % 256)
        STA ZP.TOP0
        LDA #(extHsy / 256)
        STA ZP.TOP1
        LDA #(msgUsage % 256)
        LDY #(msgUsage / 256)
        Pass.Arguments();
        load();
        HstOut.Open();
        Bind.Program();             // the entry and every method it reaches, into name.hst
        HstOut.Close();
        // name.hsy is hc's: let it go, and chain hc3
        LDA #(extHsy % 256)
        LDY #(extHsy / 256)
        Pass.NameWith();
        Pass.Delete();
        LDA #(chainHc3 % 256)
        LDY #(chainHc3 / 256)
        Pass.Chain();
    }

    // name.hsy into memory (the block's start), then its tables read (Decls2.Load)
    load()
    {
        Pass.Load();                // IDX after it
        LDA Pass.blockL
        STA Pass.ptrL
        LDA Pass.blockH
        STA Pass.ptrH
        Decls2.Load();              // C clear: not an .hsy
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgBadHsy % 256)
            LDY #(msgBadHsy / 256)
            Pass.Text();
            LDA #(Pass.FileName % 256)
            LDY #(Pass.FileName / 256)
            Pass.Message();
        }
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
}

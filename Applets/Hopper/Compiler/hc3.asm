// hc3 name: the third pass of the board's Hopper compiler (Docs/Hopper.md section 4). Reads
// name.hst (hc2's: each method's trees, with what each part means worked out, and the program's
// declarations); compiles the entry and each method it calls, in the order the IDE's compiler
// does (src/Hopper6502.Hopper/Compiler); writes the code as name.hsa and chains "@hasm name",
// which makes the program.
program HC3
{
    #define CPU_65C02S

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Print"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/ErrorFile"

    uses "../VM/OpCodes"
    uses "Pass"
    uses "Tokens"
    uses "Ast"
    uses "Types"
    uses "HstIn"
    uses "Emit"
    uses "Gen"
    uses "Stmt"
    uses "Output"

    friend Pass, Ast, Types, HstIn, Emit, Gen, Stmt, Output;

    // zero page: Pass 0x59-0x5D and 0xD0-0xD2; HstIn 0x70-0x7F; Emit 0x80-0x9F; Gen 0xA0-0xBF;
    // Ast 0xC0-0xC7; Types 0xC8-0xCF; Stmt 0xDA-0xDB; Output 0xDD-0xDF

    const string extHst    = ".hst";
    const string chainHasm = "@hasm ";
    const string msgUsage  = "usage: hc3 [-r] [-g] name\n";
    const string msgBadHst = "not hc2's: ";

    Hopper()
    {
        Pass.Start();
        compile();
    }

    compile()
    {
        LDA #(extHst % 256)
        STA ZP.TOP0
        LDA #(extHst / 256)
        STA ZP.TOP1
        LDA #(msgUsage % 256)
        LDY #(msgUsage / 256)
        Pass.Arguments();
        Pass.Block();
        HstIn.Load();               // C clear: not an .hst (its trees stay in the file)
        if (NC)
        {
            ErrorFile.Start();
            LDA #(msgBadHst % 256)
            LDY #(msgBadHst / 256)
            Pass.Text();
            LDA #(Pass.FileName % 256)
            LDY #(Pass.FileName / 256)
            Pass.Message();
        }
        // the strings' pool, then the items: from the indexes' end up to the trees' area
        LDA HstIn.FreeL
        STA Gen.PoolL
        CLC
        ADC #(Gen.PoolSize % 256)
        STA ZP.IDXL
        STA Gen.PoolEndL
        LDA HstIn.FreeH
        STA Gen.PoolH
        ADC #(Gen.PoolSize / 256)
        STA ZP.IDXH
        STA Gen.PoolEndH
        SEC
        LDA #(Ast.Area % 256)
        SBC ZP.IDXL
        STA ZP.ACCL
        LDA #(Ast.Area / 256)
        SBC ZP.IDXH
        STA ZP.ACCH
        Emit.Init();
        Stmt.Program();             // the entry and every method it calls
        Output.Write();             // name.hsa
        // name.hst is hc2's: let it go, and chain hasm
        LDA #(extHst % 256)
        LDY #(extHst / 256)
        Pass.NameWith();
        Pass.Delete();
        LDA #(chainHasm % 256)
        LDY #(chainHasm / 256)
        Pass.Chain();
    }
}

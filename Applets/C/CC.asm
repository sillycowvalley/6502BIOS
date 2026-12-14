program CC
{
    // cc: compiles a C program (Docs/CProject.md) to Hopper Assembly. "cc sieve" reads sieve.c
    // and builds its tree (Lexer, Parser, AST), saves the tree as sieve.ast (Tree) and chains to
    // "cc2 sieve.c", which writes sieve.asm (AsmGen, AsmOut) and chains to "asm sieve.asm"
    // (Docs/CC.md). Two programs, so that each has the memory the other's code would take.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Shared"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"

    uses "Errors"
    uses "Tokens"
    uses "Lexer"
    uses "AST"
    uses "Parser"
    uses "Tree"
    uses "Utilities"

    const string messageCompiling = "Compiling ";
    const string chainPrefix      = "cc2 ";

    // Asks the shell to run "cc2 <source>" when cc exits (in treeName, free once the tree is
    // saved; the BIOS copies the line).
    chainBackEnd()
    {
        LDX #0
        loop
        {
            LDA chainPrefix, X
            if (Z) { break; }
            STA Tree.treeName, X
            INX
        }
        LDY #0
        loop
        {
            LDA [Tree.sourceName], Y
            STA Tree.treeName, X
            if (Z) { break; }
            INX
            INY
            CPX #67
            if (Z) { break; }
        }
        LDA #0
        STA Tree.treeName, X
        LDA #(Tree.treeName % 256)
        STA ZP.STRL
        LDA #(Tree.treeName / 256)
        STA ZP.STRH
        Args.Chain();
    }

    Hopper()
    {
        Tree.Reserve();
        if (NC) { return; }
        Args.HasFilename();
        if (NC)
        {
            LDA # Error.SourceNotFound
            Errors.Show();
            return;
        }
        Tree.SourcePath();              // appends .c if missing

        LDA # FileType.Any
        File.StartLoad();
        if (NC)
        {
            LDA # Error.SourceLoadingError
            Errors.Show();
            return;
        }

        LDA # (messageCompiling % 256)
        STA ZP.STRL
        LDA # (messageCompiling / 256)
        STA ZP.STRH
        Print.String();
        LDA Tree.sourceNameL
        STA ZP.STRL
        LDA Tree.sourceNameH
        STA ZP.STRH
        Print.String();
        Print.NewLine();

        AST.Initialize();
        if (NC)
        {
            Errors.OutOfMemory();
            return;
        }
        Lexer.Initialize();
        if (NC)
        {
            Errors.OutOfMemory();
            return;
        }
        Parser.Parse();
        PHP
        Lexer.Dispose();
        PLP
        if (NC) { return; }
        Tree.TreeName();
        if (NC) { return; }
        Tree.Save();
        if (NC) { return; }
        chainBackEnd();
    }
}

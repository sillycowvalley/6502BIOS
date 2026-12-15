program CC
{
    // cc: compiles a C program (Docs/CProject.md) to Hopper Assembly. "cc sieve" reads sieve.c
    // and builds its tree (Lexer, Parser, AST), saves the tree as sieve.ast (Tree) and chains to
    // "cc2 sieve.c", which writes sieve.asm (AsmGen, AsmOut) and chains to "asm sieve.asm"
    // (Docs/CC.md). Two programs, so that each has the memory the other's code would take.
    // "cc -r sieve" passes -r on: cc2 then chains to "asm -r sieve.asm", which also runs it.

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Shared"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/ErrorFile"

    uses "Errors"
    uses "Tokens"
    uses "Lexer"
    uses "AST"
    uses "Parser"
    uses "Tree"
    uses "Utilities"
    uses "Signs"

    const string messageCompiling = "Compiling ";
    const string chainPrefix      = "@cc2 -r ";   // '@': a quiet line (Docs/Shell.md)

    // Asks the shell to run "cc2 <source>" ("cc2 -r <source>" with -r) when cc exits, quietly (in
    // treeName, free once the tree is saved; the BIOS copies the line). Out: C set if chained.
    chainBackEnd()
    {
        LDX #0
        loop
        {
            LDA chainPrefix, X
            STA Tree.treeName, X
            INX
            CPX #5
            if (Z)
            {
                LDA Tree.run
                if (Z) { break; }       // without "-r "
            }
            CPX #8
            if (Z) { break; }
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

    // A failure leaves LastError not 0: the exit status (Docs/Shell.md).
    Hopper()
    {
        compile();
        if (NC) { Errors.Fail(); }
    }

    // Out: C set if it compiled and chained cc2.
    compile()
    {
        Tree.Reserve();
        if (NC) { return; }
        Tree.Arguments();               // -r, and the source (.c added if missing)
        if (NC) { return; }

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
        Signs.Plan();                   // the * / % that can be unsigned
        Tree.TreeName();
        if (NC) { return; }
        Tree.Save();
        if (NC) { return; }
        chainBackEnd();
    }
}

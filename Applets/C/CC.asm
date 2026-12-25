program CC
{
    // cc: compiles a C program (Docs/CProject.md) to Hopper Assembly. "cc sieve" reads sieve.c
    // and builds its tree (Lexer, Parser, AST), saves the tree as sieve.ast (Tree) and chains to
    // "cc2 sieve.c", which writes sieve.asm (AsmGen, AsmOut) and chains to "asm sieve.asm"
    // (Docs/CC.md). Two programs, so that each has the memory the other's code would take.
    // "cc -r sieve" passes -r on: cc2 then chains to "asm -r -d sieve.asm" ("-rd"), which also runs it.
    // cc2 chains asm with -d, so the .asm is deleted once the program is made; "cc -k" keeps it.

    #define CPU_65C02S
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code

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
    const string chainPrefix      = "@cc2 ";      // '@': a quiet line (Docs/Shell.md)

    // Asks the shell to run "cc2 <source>" ("cc2 -r <source>" with -r, "-k" with -k, "-rk" with
    // both) when cc exits, quietly (in treeName, free once the tree is saved; the BIOS copies the
    // line). Out: C set if chained.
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
        LDA Tree.run
        if (NZ)                         // the options, as they were given
        {
            LDA #'-'
            STA Tree.treeName, X
            INX
            LDA Tree.run
            LSR A
            if (C)
            {
                LDA #'r'
                STA Tree.treeName, X
                INX
            }
            LDA Tree.run
            AND #2
            if (NZ)
            {
                LDA #'k'
                STA Tree.treeName, X
                INX
            }
            LDA #' '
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

        // the Keep pass; if the bodies do not all fit, the Measure pass, then the Batch pass
        // (Tree, Docs/CC.md)
        loop
        {
            STZ Tree.restart
            pass();
            LDA Tree.restart
            if (NZ)
            {
                Lexer.Dispose();        // (the pass stopped in the middle)
                Tree.StartMeasure();
                if (NC) { return; }
                continue;
            }
            if (NC) { return; }
            LDA Tree.pass
            CMP #Tree.passMeasure
            if (NZ) { break; }
            Tree.Measured();            // the Batch pass next
            if (NC) { return; }
        }
        Tree.Save();
        if (NC) { return; }
        chainBackEnd();
    }

    // Parses the source once: the tree in Tree's block, as Tree.pass says. Out: C set if it
    // parsed (errors shown); in the Keep pass, C clear and Tree.restart set if it did not fit.
    pass() noopt                        // (a real call: Tree.collide returns from it)
    {
        Tree.Mark();                    // (first: a pass that does not fit returns from here)
        Tree.Begin();
        LDA Tree.sourceNameL
        STA ZP.STRL
        LDA Tree.sourceNameH
        STA ZP.STRH
        LDA # FileType.Any
        File.StartLoad();
        if (NC)
        {
            LDA #Error.SourceLoadingError
            Errors.Show();
            return;
        }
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
    }
}

program CC2
{
    // cc2: the second half of cc (Docs/CC.md). "cc2 sieve.c" loads the tree cc saved as
    // sieve.ast (Tree), writes sieve.asm (AsmGen through AsmOut), deletes sieve.ast and chains to
    // "asm sieve.asm", so one command makes the program. cc chains to it; it is not typed.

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
    uses "Tree"
    uses "Utilities"
    uses "AsmOut"
    uses "AsmGen"

    const string messageWrote     = "Wrote ";
    const string messageFailed    = "No output: ";

    const byte outputName  = 0x62;
    const byte outputNameL = 0x62;
    const byte outputNameH = 0x63;

    printOutputName()
    {
        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        Print.String();
        Print.NewLine();
    }

    // Asks the shell to run "asm <output>" when cc2 exits, so one command makes the program.
    // The line is built over the start of the output name's block (its 68 bytes hold
    // "asm " and a name of up to 63 characters; the BIOS copies the line).
    chainAsm()
    {
        // move the name 4 bytes up, then put "asm " in front
        LDY #0
        loop
        {
            LDA [outputName], Y
            if (Z) { break; }
            INY
        }
        loop
        {
            LDA [outputName], Y
            INY
            INY
            INY
            INY
            STA [outputName], Y
            DEY
            DEY
            DEY
            DEY
            CPY #0
            if (Z) { break; }
            DEY
        }
        LDY #0
        LDA #'a'
        STA [outputName], Y
        INY
        LDA #'s'
        STA [outputName], Y
        INY
        LDA #'m'
        STA [outputName], Y
        INY
        LDA #' '
        STA [outputName], Y
        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        Args.Chain();
    }

    // Writes the output from the tree
    compile()
    {
        LDA #68
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            Errors.OutOfMemory();
            return;
        }
        LDA ZP.IDXL
        STA outputNameL
        LDA ZP.IDXH
        STA outputNameH
        LDX #Tree.extAsm
        Tree.Name();                    // -> STR
        if (NC) { return; }
        AsmOut.Open();
        if (NC)
        {
            LDA #Error.FileSaveError
            Errors.Show();
            return;
        }
        AsmGen.Generate();
        PHP
        AsmOut.Close();
        if (NC)
        {
            PLP
            CLC
            PHP
        }
        PLP
        if (C)
        {
            LDA #(messageWrote % 256)
            STA ZP.STRL
            LDA #(messageWrote / 256)
            STA ZP.STRH
            Print.String();
            printOutputName();
            chainAsm();
            return;
        }
        // unfinished: delete it
        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        File.Delete();
        LDA #(messageFailed % 256)
        STA ZP.STRL
        LDA #(messageFailed / 256)
        STA ZP.STRH
        Print.String();
        printOutputName();
    }

    Hopper()
    {
        Args.HasFilename();
        if (NC)
        {
            LDA # Error.SourceNotFound
            Errors.Show();
            return;
        }
        Tree.SourcePath();
        Tree.TreeName();
        if (NC) { return; }
        Tree.Load();                    // before anything else takes from the heap
        if (NC) { return; }
        compile();
        LDA #(Tree.treeName % 256)
        STA ZP.STRL
        LDA #(Tree.treeName / 256)
        STA ZP.STRH
        Tree.Delete();
    }
}

program CC2
{
    // cc2: the second half of cc (Docs/CC.md). "cc2 sieve.c" loads the tree cc saved as
    // sieve.ast (Tree), writes sieve.asm (AsmGen through AsmOut), deletes sieve.ast and chains to
    // "asm sieve.asm" ("asm -r sieve.asm" for "cc2 -r"), so one command makes the program. cc
    // chains to it; it is not typed.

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

    const byte shift       = 0x5A;      // chainAsm: the prefix's length
    const string asmPrefix = "@asm -r ";   // '@': a quiet line (Docs/Shell.md)

    // Asks the shell to run "asm <output>" ("asm -r <output>" with -r) when cc2 exits, quietly,
    // so one command makes the program. The line is built over the start of the output name's
    // block (its 72 bytes hold "@asm -r " and a name of up to 63 characters; the BIOS copies the
    // line). Out: C set if chained.
    chainAsm()
    {
        LDX #5
        LDA Tree.run
        if (NZ) { LDX #8 }
        STX shift
        LDY #0
        loop
        {
            LDA [outputName], Y
            if (Z) { break; }
            INY
        }
        loop                            // move the name up by shift, its null first
        {
            LDA [outputName], Y
            PHA
            TYA
            CLC
            ADC shift
            TAY
            PLA
            STA [outputName], Y
            TYA
            SEC
            SBC shift
            TAY
            if (Z) { break; }
            DEY
        }
        loop                            // then the prefix in front
        {
            LDA asmPrefix, Y
            STA [outputName], Y
            INY
            CPY shift
            if (Z) { break; }
        }
        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        Args.Chain();
    }

    // Writes the output from the tree
    compile()
    {
        LDA #72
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
        CLC
    }

    // A failure leaves LastError not 0: the exit status (Docs/Shell.md).
    Hopper()
    {
        run();
        if (NC) { Errors.Fail(); }
    }

    // Out: C set if it wrote the output and chained asm.
    run()
    {
        Tree.Arguments();
        if (NC) { return; }
        Tree.TreeName();
        if (NC) { return; }
        Tree.Load();                    // before anything else takes from the heap
        if (NC) { return; }
        compile();
        PHP
        LDA #(Tree.treeName % 256)
        STA ZP.STRL
        LDA #(Tree.treeName / 256)
        STA ZP.STRH
        Tree.Delete();
        PLP
    }
}

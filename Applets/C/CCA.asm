program CCA
{
    // cca: compiles a C program (cc's language, Docs/CProject.md) to Hopper Assembly for asm:
    // "cca sieve" reads sieve.c and writes sieve.asm; "asm sieve" then makes the program.
    // The front end (Lexer, Parser, AST) is cc's; the code generator is AsmGen (Docs/CAsm.md).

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

    uses "AsmOut"
    uses "AsmGen"

    const string messageCompiling = "Compiling ";
    const string messageWrote     = "Wrote ";
    const string messageFailed    = "No output: ";

    const byte ccSlots     = 0x60;
    const byte sourceName  = ccSlots+0;
    const byte sourceNameL = ccSlots+0;
    const byte sourceNameH = ccSlots+1;
    const byte outputName  = ccSlots+2;
    const byte outputNameL = ccSlots+2;
    const byte outputNameH = ccSlots+3;

    // The output's name: the source's path with ".asm" for its ".c" ("sieve.c" -> "sieve.asm").
    // Out: C set and STR = it; C clear on an error (shown).
    makeOutputName()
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

        LDY #0
        loop
        {
            LDA [sourceName], Y
            STA [ZP.IDX], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                LDA # Error.FilenameTooLong
                Errors.Show();
                CLC
                return;
            }
        }
        // drop a ".c" at its end
        CPY #3
        if (C)
        {
            DEY
            LDA [ZP.IDX], Y
            CMP #'c'
            if (Z)
            {
                DEY
                LDA [ZP.IDX], Y
                CMP #'.'
                if (NZ) { INY INY }
            }
            else
            {
                INY
            }
        }
        LDA #'.'
        STA [ZP.IDX], Y
        INY
        LDA #'a'
        STA [ZP.IDX], Y
        INY
        LDA #'s'
        STA [ZP.IDX], Y
        INY
        LDA #'m'
        STA [ZP.IDX], Y
        INY
        LDA #0
        STA [ZP.IDX], Y

        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        SEC
    }

    getFilename() // appends ".c" when the last part of the path has no '.'
    {
        LDA #1
        Args.GetArg();  // ZP.STR points to filename

        LDX #0          // not 0 once a '.' is seen in the last part
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { LDX #1 }
            CMP #'/'
            if (Z) { LDX #0 }
            INY
        }
        CPX #0
        if (NZ) { return; }  // it has an extension

        LDA #'.'
        STA [ZP.STR], Y
        INY
        LDA #'c'
        STA [ZP.STR], Y
        INY
        LDA #0
        STA [ZP.STR], Y
    }

    printOutputName()
    {
        LDA outputNameL
        STA ZP.STRL
        LDA outputNameH
        STA ZP.STRH
        Print.String();
        Print.NewLine();
    }

    // Asks the shell to run "asm <output>" when cca exits, so one command makes the program.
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

    // Parses the source and writes the output
    compile()
    {
        Parser.Parse();
        if (NC) { return; }
        makeOutputName(); // -> STR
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
        getFilename(); // appends .c if missing
        LDA ZP.STRL
        STA sourceNameL
        LDA ZP.STRH
        STA sourceNameH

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
        LDA sourceNameL
        STA ZP.STRL
        LDA sourceNameH
        STA ZP.STRH
        Print.String();
        Print.NewLine();

        STZ outputNameL
        STZ outputNameH

        AST.Initialize();
        if (NC)
        {
            Errors.OutOfMemory();
            return;
        }
        Lexer.Initialize();
        if (NC)
        {
            AST.Dispose();
            Errors.OutOfMemory();
            return;
        }

        compile();

        LDA outputNameL
        ORA outputNameH
        if (NZ)
        {
            LDA outputNameL
            STA ZP.IDXL
            LDA outputNameH
            STA ZP.IDXH
            Memory.Free();
        }
        Lexer.Dispose();
        AST.Dispose();
    }
}

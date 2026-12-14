program CC
{
    // cc: compiles a C program (Docs/CProject.md) to Hopper Assembly: "cc sieve" reads sieve.c,
    // writes sieve.asm and chains to "asm sieve.asm", which makes the program (Docs/CC.md).
    // "cc -r sieve" chains to "asm -r sieve.asm", which also runs it if it assembles.
    // Lexer, Parser and AST build the tree; AsmGen writes the assembly through AsmOut.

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
    const byte run         = 0x59;      // 1 with -r: compile, assemble and run
    const byte shift       = 0x5A;      // chainAsm: the prefix's length

    const string asmPrefix = "asm -r ";

    // The output's name: the source's path with ".asm" for its ".c" ("sieve.c" -> "sieve.asm").
    // Out: C set and STR = it; C clear on an error (shown).
    makeOutputName()
    {
        LDA #71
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
        LDA run
        INC A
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

    // Asks the shell to run "asm <output>" ("asm -r <output>" with -r) when cc exits, so one
    // command makes the program. The line is built over the start of the output name's block
    // (its 71 bytes hold "asm -r " and a name of up to 63 characters; the BIOS copies the line).
    chainAsm()
    {
        LDX #4
        LDA run
        if (NZ) { LDX #7 }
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

program CC
{
    
    #define UNIVERSAL
    
#ifdef UNIVERSAL        
    #define CPU_65C02
#else
    #define CPU_65C02S
#endif    
    
    //#define DEBUG
    #define PEEPHOLE
    
    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Shared"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    
    uses "Errors"
    uses "Tokens"
    uses "Lexer"
    uses "AST"
    uses "Parser"
    
    uses "VCode"
    uses "Gen6502"
    uses "Library"
    uses "CodeGen"
    
    
    
    const string messageCompiling = "Compiling ";
    
//#if defined(DEBUG)    
    const string msgStart = "Memory: ";
    const string msgCompiled = "Memory after compile: ";
    const string msgCleaned = "Memory after cleanup: ";
//#endif    
    
    const byte ccSlots = 0x60;
    const byte sourceName  = ccSlots+0;
    const byte sourceNameL = ccSlots+0;
    const byte sourceNameH = ccSlots+1;
    const uint outputName  = ccSlots+2;
    const byte outputNameL = ccSlots+2;
    const byte outputNameH = ccSlots+3;
    
    // The program's name: the source's path without its ".c" ("hello.c" -> "hello",
    // "src/fibo.c" -> "src/fibo"). Out: C set, STR = it; C clear on an error (shown).
    makeOutputName()
    {
        LDA #64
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
        
        // copy the source's path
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
                if (Z)
                {
                    LDA #0
                    STA [ZP.IDX], Y
                }
            }
        }
        
        LDA outputNameL
        STA STRL
        LDA outputNameH
        STA STRH
        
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
        
        // Y points to the null terminator: append ".c"
        LDA #'.'
        STA [ZP.STR], Y
        INY
        LDA #'c'
        STA [ZP.STR], Y
        INY
        LDA #0               // New null terminator
        STA [ZP.STR], Y
    }
    
    Hopper()
    {
//#if defined(DEBUG) 
        LDA #(msgStart % 256)
        STA ZP.STRL
        LDA #(msgStart / 256)
        STA ZP.STRH
        Print.String();
        Memory.Available();  // Returns in ZP.ACC
        Shared.MoveAccToTop();
        Long.Print();
        Print.NewLine();
//#endif        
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
        CodeGen.Initialize();
        if (NC)
        {
            AST.Dispose();
            Lexer.Dispose();
            Errors.OutOfMemory();
            return;
        }
        
        // Parse the program
        Parser.Parse();

#if defined(DEBUG)                
if (NC)
{
    LDA #'a' Print.Char();
    CLC
}        
        

        PHP
        LDA AST.astRootL
        ORA AST.astRootH
        if (NZ)  // Have an AST?
        {
            AST.PrintTree(); 
        }
        PLP
#endif        
        if (C)
        {
            CodeGen.Compile();
            if (C)
            {
                // the program's name: the source's without ".c"
                makeOutputName(); // -> STR
                if (C)
                {
                    Gen6502.Save();
                }
            }
        
//#if defined(DEBUG) 
            LDA #(msgCompiled % 256)
            STA ZP.STRL
            LDA #(msgCompiled / 256)
            STA ZP.STRH
            Print.String();
            Memory.Available();
            Shared.MoveAccToTop();
            Long.Print();
            Print.NewLine();
//#endif      
        }  
        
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
        
        CodeGen.Dispose();
        Lexer.Dispose();
        AST.Dispose();
        
//#if defined(DEBUG) 
        LDA #(msgCleaned % 256)
        STA ZP.STRL
        LDA #(msgCleaned / 256)
        STA ZP.STRH
        Print.String();
        Memory.Available();
        Shared.MoveAccToTop();
        Long.Print();
        Print.NewLine();
//#endif        
    }
}

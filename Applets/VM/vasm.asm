// Assembles VM bytecode from .vma files to VM programs (the VM flag, no extension)
program VASM
{
    //#define UNIVERSAL
    //#define DEBUG
    
#ifdef UNIVERSAL        
    #define CPU_65C02
#else
    #define CPU_65C02S    
#endif
    
    
    const byte vasmSlots = 0x90; // 0x90..0x9F
    
    const byte filenameL    = vasmSlots+0;
    const byte filenameH    = vasmSlots+1;
    
    const byte outFilenameL = vasmSlots+2;
    const byte outFilenameH = vasmSlots+3;
    
    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Shared"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Char"
    
    uses "Buffer"
    uses "Symbols"
    uses "Parser"
    
    const string msgStart = "Memory: ";
    const string msgCompiled = "Memory after compile: ";
    const string msgCleaned = "Memory after cleanup: ";
    
    const string msgBanner         = "VM Assembler v1.0\n";
    const string msgOutOfMemory    = "Out of memory\n";
    const string msgAssembled      = "Assembled\n0x";
    const string msgBytes          = " bytes\n";
    const string msgSourceNotFound = "Source Not Found\n";
    const string msgFailedLoading  = "Failed Loading Source\n";
    const string msgFailedSaving   = "Failed Writing Output\n";
    const string msgSuccess        = " Created\n";
    
    getFilename() // appends ".vma" when the last part of the path has no '.'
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
        
        // Y points to the null terminator: append ".vma"
        LDA #'.'
        STA [ZP.STR], Y
        INY
        LDA #'v'
        STA [ZP.STR], Y
        INY
        LDA #'m'
        STA [ZP.STR], Y
        INY
        LDA #'a'
        STA [ZP.STR], Y
        INY
        LDA #0               // New null terminator
        STA [ZP.STR], Y
    }
    
    // The program's name: the source's path without its ".vma" ("hello.vma" -> "hello").
    // STR -> STR; C clear if there is no memory or the path is too long.
    makeOutputName()
    {
        LDA #64
        STA ZP.ACCL
        STZ ZP.ACCH
        Memory.Allocate();
        if (NC)
        {
            return;
        }
        
        // copy the source's path
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA [ZP.IDX], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                CLC
                return;
            }
        }
        // drop a ".vma" at its end
        CPY #5
        if (C)
        {
            PHY
            DEY
            LDA [ZP.IDX], Y
            CMP #'a'
            if (Z)
            {
                DEY
                LDA [ZP.IDX], Y
                CMP #'m'
                if (Z)
                {
                    DEY
                    LDA [ZP.IDX], Y
                    CMP #'v'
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
            }
            PLY
        }
        
        LDA ZP.IDXL
        STA ZP.STRL
        LDA ZP.IDXH
        STA ZP.STRH
        
        SEC
    }
    freeOutputName()
    {
        LDA outFilenameL
        STA ZP.IDXL
        LDA outFilenameH
        STA ZP.IDXH
        Memory.Free();
    }
    
    Error()
    {
        Print.String();
        CLC
    }
    
    Hopper()
    {
        LDA #(msgBanner / 256) STA ZP.STRH LDA #(msgBanner % 256) STA ZP.STRL
        Print.String();
        
        STZ outFilenameL
        STZ outFilenameH
        
        LDA #(msgStart % 256)
        STA ZP.STRL
        LDA #(msgStart / 256)
        STA ZP.STRH
        Print.String();
        Memory.Available();  // Returns in ZP.ACC
        Shared.MoveAccToTop();
        Long.Print();
        Print.NewLine();
        
        loop
        {
            Args.HasFilename();
            if (NC)
            {
                LDA #(msgSourceNotFound / 256) STA ZP.STRH LDA #(msgSourceNotFound % 256) STA ZP.STRL
                Error();
                break;
            }
            // "<source>.vma" -> STR
            getFilename();
            
            Buffer.Initialize();
            if (NC)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            
            // open source
            LDA # FileType.Any // all files
            File.Exists();
            if (NC)
            {
                LDA #(msgSourceNotFound / 256) STA ZP.STRH LDA #(msgSourceNotFound % 256) STA ZP.STRL
                Error();
                break;
            }
            
            // Open file for reading
            LDA # FileType.Any
            File.StartLoad();
            if (NC)
            {
                LDA #(msgSourceNotFound / 256) STA ZP.STRH LDA #(msgSourceNotFound % 256) STA ZP.STRL
                Error();
                break;
            }
            
            Parser.Initialize();
            if (NC)
            {
                LDA #(msgOutOfMemory / 256) STA ZP.STRH LDA #(msgOutOfMemory % 256) STA ZP.STRL
                Error();
                break;
            }
            
            // reserve space for the function table (256 bytes)
            LDY #128
            LDA #0
            loop {
                Buffer.Reserve();
                Buffer.Reserve();
                DEY
                if (Z) { break; }
            }
            
            // reserve space for the globals (256 bytes)
            LDY #128
            LDA #0
            loop {
                Buffer.Reserve();
                Buffer.Reserve();
                DEY
                if (Z) { break; }
            }
            LDA STRL
            STA filenameL
            LDA STRH
            STA filenameH
            
            // assemble source
            Parser.Parse();
            if (C)
            {
                LDA filenameL
                STA STRL
                LDA filenameH
                STA STRH
                // save output: STR -> STR
                makeOutputName();
                if (C)
                {
                    LDA STRL
                    STA outFilenameL
                    LDA STRH
                    STA outFilenameH
                    Buffer.Save();
                    if (NC)
                    {
                        LDA #(msgFailedSaving / 256) STA ZP.STRH LDA #(msgFailedSaving % 256) STA ZP.STRL
                        Error();
                        break;
                    }
                    
                    LDA #(msgCompiled % 256)
                    STA ZP.STRL
                    LDA #(msgCompiled / 256)
                    STA ZP.STRH
                    Print.String();
                    Memory.Available();
                    Shared.MoveAccToTop();
                    Long.Print();
                    Print.NewLine();
                    
                    LDA outFilenameL
                    STA ZP.STRL
                    LDA outFilenameH
                    STA ZP.STRH
                    
                    Print.String();
                    LDA #(msgSuccess / 256) STA ZP.STRH LDA #(msgSuccess % 256) STA ZP.STRL
                    Print.String();
                    
                    SEC
                }
            }
            break;
        } // single exit
        
        if (C)
        {
            Buffer.Dispose();
            freeOutputName();
            Parser.Dispose();
            
            LDA #(msgCleaned % 256)
            STA ZP.STRL
            LDA #(msgCleaned / 256)
            STA ZP.STRH
            Print.String();
            Memory.Available();
            Shared.MoveAccToTop();
            Long.Print();
            Print.NewLine();
        }
    }
}

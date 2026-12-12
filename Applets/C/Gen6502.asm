unit Gen6502
{
    uses "AST"
    uses "Library"
    
    uses "VCode"
    
    friend CodeGen, Library, VCode;
    
    // Code generation state
    const byte g65Slots = 0x90;
    
    const byte codeBuffer     = g65Slots+0;   // Pointer to allocated buffer
    const byte codeBufferL    = g65Slots+0;
    const byte codeBufferH    = g65Slots+1;
    const byte codeOffset     = g65Slots+2;   // RELATIVE offset in buffer (0-based)
    const byte codeOffsetL    = g65Slots+2;
    const byte codeOffsetH    = g65Slots+3;
    const byte codeSize       = g65Slots+4;   // Current allocated size
    const byte codeSizeL      = g65Slots+4;   
    const byte codeSizeH      = g65Slots+5;   
    const byte runPtr         = g65Slots+6;  // emitRun's table
    const byte runPtrL        = g65Slots+6;
    const byte runPtrH        = g65Slots+7;
    const byte codePtr        = g65Slots+8;  // ABSOLUTE write position: codeBuffer + codeOffset
    const byte codePtrL       = g65Slots+8;
    const byte codePtrH       = g65Slots+9;
    const byte emitFailed     = g65Slots+10; // not zero once the code buffer could not grow
    
    const byte codeSlack      = 8;           // bytes allocated past codeSize
    
    // 0x90 + 14..15 used by CodeGen:
    const byte usedSlot14  = g65Slots+14;
    const byte usedSlot15  = g65Slots+15;
    
    
    const string msgSaved = "Saved ";
    const string msgBytes = " bytes\n";
    
    const byte runtimeZeroPageSlots = 0x60;
    const byte runtimeBP            = runtimeZeroPageSlots+0; // Base pointer for stack frame
    
    // our one and only FILE struct:
    
    const byte runtimeFileFlags     = runtimeZeroPageSlots+1;
    // Bit 0 - open state 
    // Bit 1 - read "r" (0) or write "w" (1) 1 byte
    // Bit 2 - eof indicator
    
    // position in FileDataBuffer (TransferLengthL/H tells us how much valid data is in the current FileDataBufferL/H)
    const byte runtimeFileBufPos    = runtimeZeroPageSlots+2;
    const byte runtimeFileBufPosL   = runtimeZeroPageSlots+3;
    const byte runtimeFileBufPosH   = runtimeZeroPageSlots+4;
    
    // WARNING: global variable slots start at 0x70 (runtimeZeroPageSlots + 0x10)
    
    // 65C02S opcodes
    enum OpCode
    {
        ORA_ZP  = 0x05,
        RMB0_ZP = 0x07,
        BBR0_ZP = 0x0F,
        RMB1_ZP = 0x17,
        CLC     = 0x18,
        INC_A   = 0x1A,
        BBR1_XP = 0x1F,
        JSR     = 0x20,
        AND_ZP  = 0x25,
        RMB2_ZP = 0x27,
        BBR2_XP = 0x2F,
        SEC     = 0x38, 
        PHA     = 0x48,
        JMP_ABS = 0x4C,
        PHY     = 0x5A,
        RTS     = 0x60,
        STZ_ZP  = 0x64,
        ADC_ZP  = 0x65,
        PLA     = 0x68,
        ADC_IMM = 0x69,
        JMP_IND = 0x6C,
        PLY     = 0x7A, 
        BRA     = 0x80,
        STA_ZP  = 0x85,
        STX_ZP  = 0x86, 
        SMB0_ZP = 0x87,
        TXA     = 0x8A,
        BBS0_ZP = 0x8F,
        BCC     = 0x90,
        STA_IND_Y = 0x91,
        STA_IND = 0x92,
        SMB1_ZP = 0x97,
        TYA     = 0x98,
        STA_ABS_Y = 0x99,
        TXS     = 0x9A,
        STA_ABS_X = 0x9D,
        STZ_ABS_X = 0x9E,
        BBS1_ZP = 0x9F,
        LDY_IMM = 0xA0,
        LDX_IMM = 0xA2,
        LDY_ZP  = 0xA4,
        LDA_ZP  = 0xA5, 
        LDX_ZP  = 0xA6,
        SMB2_ZP = 0xA7,
        TAY     = 0xA8,
        LDA_IMM = 0xA9,
        TAX     = 0xAA,
        BBS2_ZP = 0xAF,
        BCS     = 0xB0,  
        LDA_IND_Y = 0xB1,
        LDA_IND  = 0xB2,
        LDA_ABS_Y = 0xB9,
        TSX     = 0xBA,
        LDA_ABS_X = 0xBD,
        CPY_IMM = 0xC0,
        CMP_IMM = 0xC9,
        INY     = 0xC8,
        DEX     = 0xCA,
        BNE     = 0xD0,
        PHX     = 0xDA, 
        SBC_ZP  = 0xE5,
        INC_ZP  = 0xE6, 
        INX     = 0xE8,
        SBC_IMM = 0xE9, 
        NOP     = 0xEA, 
        BEQ     = 0xF0,
        PLX     = 0xFA,
    } 
    
    
    // Initialize code generation buffers and state
    // Allocates the initial 1 KB code buffer (it doubles when full)
    // Output: C set on success, clear on failure
    Initialize()
    {
        STZ codeOffsetL   // Start at offset 0
        STZ codeOffsetH
        STZ emitFailed
        
        LDA #4
        STA codeSizeH     // 1 KB (codeSize is always whole pages)
        allocateCode();   // -> IDX
        if (NC) { return; }
        
        LDA ZP.IDXL
        STA codeBufferL
        STA codePtrL
        LDA ZP.IDXH
        STA codeBufferH
        STA codePtrH
        
        VCode.Initialize();
    }
    
    // Allocate a code buffer of codeSizeH pages, not cleared (the code is written before it is read),
    // plus a few bytes of slack: after a failed grow, a patch at the last offset stays in the block
    // Output: IDX = buffer, C set on success
    allocateCode()
    {
        LDA #codeSlack
        STA ZP.ACCL
        LDA codeSizeH
        STA ZP.ACCH
        Memory.AllocateRaw();
    }
    
    // Clean up and free allocated code generation buffers
    Dispose()
    {
        // Free code buffer
        LDA codeBufferL
        ORA codeBufferH
        if (NZ)
        {
            LDA codeBufferL
            STA ZP.IDXL
            LDA codeBufferH
            STA ZP.IDXH
            Memory.Free();
            
            STZ codeBufferL
            STZ codeBufferH
        }
        VCode.Dispose();
    }
    
    // Emit a single byte to the code buffer, flushing pending VCode first
    // Input: A = byte to emit
    // Output: C set; A preserved (X and Y are munted by a flush)
    EmitByte()  // A = byte to emit
    {
        LDX VCode.vcodeOffset
        if (NZ)
        {
            PHA
            VCode.Flush();
            PLA
        }
        emitByte();
    }
    
    // Emit a single byte to the code buffer (no VCode flush)
    // Input: A = byte to emit
    // Output: C set; A, X and Y preserved
    // Note: grows the buffer when it fills up. If it cannot grow, emitFailed is set and later
    //       bytes are dropped onto the last page; CheckEmitted reports it at the end.
    emitByte()
    {
        STA [codePtr]
        INC codePtrL
        if (Z) { INC codePtrH }
        INC codeOffsetL
        if (Z)
        {
            INC codeOffsetH
            PHA
            LDA codeOffsetH
            CMP codeSizeH
            if (Z)
            {
                growBuffer();  // Double the size
            }
            PLA
        }
        SEC
    }
    
    // Emit a run of constant bytes from a table
    // Input: A = low, X = high byte of a length-prefixed constant byte array
    // Output: C set; A and X munted (and Y by a VCode flush)
    EmitRun()
    {
        PHA
        LDA VCode.vcodeOffset
        if (NZ)
        {
            PHX
            VCode.Flush();
            PLX
        }
        PLA
        emitRun();
    }
    
    // Emit a run of constant bytes from a table (no VCode flush)
    // Input: A = low, X = high byte of a length-prefixed constant byte array
    // Output: C set; Y preserved, A and X munted
    emitRun()
    {
        STA runPtrL
        STX runPtrH
        PHY
        LDA [runPtr]
        TAX
        LDY #1
        loop
        {
            LDA [runPtr], Y
            emitByte();
            INY
            DEX
            if (Z) { break; }
        }
        PLY
        SEC
    }
    
    // Report a code buffer that could not grow (Errors.OutOfMemory)
    // Output: C set if every byte was emitted, clear (error shown) if not
    CheckEmitted()
    {
        LDA emitFailed
        if (NZ)
        {
            Errors.OutOfMemory();
            return;
        }
        SEC
    }
    
    // Double the size of the code buffer when it fills up
    // Internal helper for emitByte: codeOffset = codeSize
    // Preserves: X, Y, ACC, IDX, TEMP (munts IDY)
    growBuffer()
    {
        PHX
        PHY
        
        LDA emitFailed
        if (Z)
        {
            LDA ZP.TEMP
            PHA
            LDA ZP.IDXL
            PHA
            LDA ZP.IDXH
            PHA
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            
            // new size: double (up to 32 KB)
            LDA codeSizeH
            ASL A
            if (PL)
            {
                STA codeSizeH
                allocateCode();  // New buffer in IDX
                if (C)
                {
                    // Copy the old buffer, whole pages: IDY = old (source), IDX = new (dest)
                    LDA codeBufferL
                    STA ZP.IDYL
                    LDA codeBufferH
                    STA ZP.IDYH
                    LDA ZP.IDXL
                    STA codeBufferL
                    LDA ZP.IDXH
                    STA codeBufferH
                    PHA
                    
                    LDX codeOffsetH   // pages to copy
                    LDY #0
                    loop
                    {
                        LDA [ZP.IDY], Y
                        STA [ZP.IDX], Y
                        INY
                        if (Z)
                        {
                            INC ZP.IDYH
                            INC ZP.IDXH
                            DEX
                            if (Z) { break; }
                        }
                    }
                    // codePtr = new buffer + codeOffset
                    PLA
                    CLC
                    ADC codeOffsetH
                    STA codePtrH
                    LDA codeBufferL
                    STA codePtrL
                    
                    // Free old buffer
                    LDA ZP.IDYL
                    STA ZP.IDXL
                    SEC
                    LDA ZP.IDYH
                    SBC codeOffsetH
                    STA ZP.IDXH
                    Memory.Free();
                }
                else
                {
                    LSR codeSizeH
                    INC emitFailed
                }
            }
            else
            {
                INC emitFailed
            }
            
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            PLA
            STA ZP.IDXH
            PLA
            STA ZP.IDXL
            PLA
            STA ZP.TEMP
        }
        LDA emitFailed
        if (NZ)
        {
            // keep writing over the last page: the code is not saved
            DEC codeOffsetH
            DEC codePtrH
        }
        
        PLY
        PLX
    }
    
    // Patch the initial JMP instruction to point to main
    // Note: Called after main's address is known
    PatchEntryJump()
    {
        // Calculate absolute address
        LDA codeOffsetL
        STA ZP.ACCL
        LDA codeOffsetH
        STA ZP.ACCH
        AddEntryPoint();
        
        // Write to offset 1-2
        LDY #1
        LDA ZP.ACCL
        STA [codeBuffer], Y
        INY
        LDA ZP.ACCH
        STA [codeBuffer], Y
        SEC
    }
    
    CreateCLIArguments()
    {
        // Generate: Get exe name (argument 0)
        LDA #OpCode.LDA_IMM
        EmitByte();
        LDA #0              // Argument index 0 = exe name
        EmitByte();
        
        LDA # OpCode.LDX_IMM
        EmitByte();
        LDA # SysCall.ArgGet
        EmitByte();
        
        EmitDispatchCall(); if (NC) { return; }
        
        // Generate: Move ZP.STR to ZP.NEXT
        LDA #OpCode.LDA_ZP
        EmitByte();
        LDA #ZP.STRL
        EmitByte();
        
        LDA #OpCode.STA_ZP
        EmitByte();
        LDA #ZP.NEXT0
        EmitByte();
        
        LDA #OpCode.LDA_ZP
        EmitByte();
        LDA #ZP.STRH
        EmitByte();
        
        LDA #OpCode.STA_ZP
        EmitByte();
        LDA #ZP.NEXT1
        EmitByte();
        
        // Clear upper bytes
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.NEXT2
        EmitByte();
        
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.NEXT3
        EmitByte();
        
        // Push exe pointer using VCode.PushNEXT()
        VCode.PushNEXT(); if (NC) { return; }
        
        // Generate: Check if we have argument 1
        LDA #OpCode.LDX_IMM
        EmitByte();
        LDA #SysCall.ArgCount
        EmitByte();
        
        EmitDispatchCall(); if (NC) { return; }
        
        // Generate: CMP #2 (do we have at least 2 arguments?)
        LDA #OpCode.CMP_IMM
        EmitByte();
        LDA #2
        EmitByte();
        
        // Generate: BCC no_arg (branch if < 2 arguments)
        LDA #OpCode.BCC
        EmitByte();
        LDA #9  // Skip ahead to no_arg section
        EmitByte();
        
        // Generate: Get argument 1
        LDA #OpCode.LDA_IMM
        EmitByte();
        LDA #1              // Argument index 1 = first arg
        EmitByte();
        
        LDA #OpCode.LDX_IMM
        EmitByte();
        LDA #SysCall.ArgGet
        EmitByte();
        
        EmitDispatchCall(); if (NC) { return; }
        
        // Generate: BRA done
        LDA #OpCode.BRA
        EmitByte();
        LDA #4  // Skip no_arg section
        EmitByte();
        
    // no_arg: set null pointer
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.STRL
        EmitByte();
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.STRH
        EmitByte();
        
    // done: Generate: Push STR contents (arg pointer)
        // Generate: Move ZP.STR to ZP.NEXT again
        LDA #OpCode.LDA_ZP
        EmitByte();
        LDA #ZP.STRL
        EmitByte();
        
        LDA #OpCode.STA_ZP
        EmitByte();
        LDA #ZP.NEXT0
        EmitByte();
        
        LDA #OpCode.LDA_ZP
        EmitByte();
        LDA #ZP.STRH
        EmitByte();
        
        LDA #OpCode.STA_ZP
        EmitByte();
        LDA #ZP.NEXT1
        EmitByte();
        
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.NEXT2
        EmitByte();
        
        LDA #OpCode.STZ_ZP
        EmitByte();
        LDA #ZP.NEXT3
        EmitByte();
        
        // Push arg pointer using VCode.PushNEXT()
        VCode.PushNEXT(); if (NC) { return; }
        
        
    // past_push:
        // CRITICAL: Create fake RTS slots (as in original)
        VCode.Reserve(); if (NC) { return; }
        VCode.Reserve(); if (NC) { return; }
        VCode.Flush();
    }
    
    // Recursively walk AST and emit all string literals
    // Input: IDX = AST node to start from
    // Output: C set on success, clear on failure
    // Note: Updates iOffset field of StringLit nodes with code offset
    EmitStrings()  // Input: IDX = node
    {
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (Z) { SEC return; }  // Null node
        
        // Check if this is a StringLit
        LDY # AST.iNodeType
        LDA [ZP.IDX], Y
        CMP # AST.NodeType.StringLit
        if (Z)
        {
            // Store current offset in the node
            LDY # AST.iOffset
            LDA codeOffsetL
            STA [ZP.IDX], Y
            INY
            LDA codeOffsetH
            STA [ZP.IDX], Y
            
            // Get string pointer
            LDY # AST.iData
            LDA [ZP.IDX], Y
            STA ZP.STRL
            INY
            LDA [ZP.IDX], Y
            STA ZP.STRH
            
            // Emit the string
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                emitByte();        // (no VCode is pending here)
                CMP #0
                if (Z) { break; }  // Including null
                INY
            }
        }
        
        // Save current node
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        
        // Recurse on first child
        LDY # AST.iChild
        LDA [ZP.IDX], Y
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
        EmitStrings();
        
        // Restore and recurse on sibling
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (NC) { return; } 
        
        LDY #AST.iNext
        LDA [ZP.IDX], Y
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
        EmitStrings();
    }
    

    // Save generated code to an executable file
    // Input: ZP.STR = output filename
    // Output: C set on success, clear on failure
    // Note: Deletes existing file, marks output as executable
    Save()
    {
        LDA # FileType.Any // all files
        File.Exists();
        if (C)
        {
            File.Delete();
        }
        
        // Open file for writing
        File.StartSave();
        if (NC)
        {
            LDA #Error.FileSaveError
            Errors.Show();
            return;
        }
        
        // Set source to our code buffer
        LDA codeBufferL
        STA File.SectorSourceL
        LDA codeBufferH
        STA File.SectorSourceH
        
        // Set transfer length to amount of code generated
        LDA codeOffsetL
        STA File.TransferLengthL
        LDA codeOffsetH
        STA File.TransferLengthH
        
        // Write the code buffer
        File.AppendStream();
        if (NC)
        {
            LDA # Error.FileSaveError
            Errors.Show();
            return;
        }
        
        // Mark as executable and close
        LDA #0x80  // Executable flag
        File.EndSave();
        if (NC)
        {
            LDA # Error.FileSaveError
            Errors.Show();
            return;
        }
        
        LDA #(msgSaved % 256)
        STA ZP.STRL
        LDA #(msgSaved / 256)
        STA ZP.STRH
        Print.String();
        
        // Print byte count
        LDA codeOffsetL
        STA ZP.ACCL
        LDA codeOffsetH
        STA ZP.ACCH
        Shared.MoveAccToTop();
        Long.Print();
        
        LDA #(msgBytes % 256)
        STA ZP.STRL
        LDA #(msgBytes / 256)
        STA ZP.STRH
        Print.String();
        
#if defined(DEBUG)        
        // Add diagnostic hex dump
        Print.NewLine();
        dumpCodeBuffer();
        Print.NewLine();
#endif        
        
        SEC
    }
    
    // Diagnostic hex dump of generated code
    // Shows 16 bytes per row with addresses starting at 0x0800
    // Note: Debug function only, included when DEBUG defined
    dumpCodeBuffer()
    {
        PHY
        PHX
        
        // Start at beginning of code buffer
        LDA codeBufferL
        STA ZP.IDYL
        LDA codeBufferH
        STA ZP.IDYH
        
        // Track virtual address (starts at 0x0B00)
        LDA #0x00
        STA ZP.ACCL
        LDA #0x0B
        STA ZP.ACCH
        
        // Track bytes remaining
        LDA codeOffsetL
        STA ZP.IDXL
        LDA codeOffsetH
        STA ZP.IDXH
        
        loop
        {
            // Check if we have bytes left
            LDA ZP.IDXL
            ORA ZP.IDXH
            if (Z) { break; }
            
            // Print address
            LDA ZP.ACCH
            Print.Hex();
            LDA ZP.ACCL
            Print.Hex();
            LDA #':'
            Print.Char();
            Print.Space();
            
            // Print up to 32 bytes on this row
            LDX #32
            loop
            {
                // Check if we have bytes left
                LDA ZP.IDXL
                ORA ZP.IDXH
                if (Z) 
                { 
                    // Pad with spaces if less than 16 bytes on last row
                    loop
                    {
                        PHX
                        Print.Space();
                        Print.Space();
                        Print.Space();
                        PLX
                        DEX
                        if (Z) { break; }
                    }
                    break; 
                }
                
                PHX
                // Print byte
                LDA [ZP.IDY]
                Print.Hex();
                Print.Space();
                PLX
                
                // Advance buffer pointer
                INC ZP.IDYL
                if (Z) { INC ZP.IDYH }
                
                // Decrement bytes remaining
                LDA ZP.IDXL
                if (Z)
                {
                    DEC ZP.IDXH
                }
                DEC ZP.IDXL
                
                // Decrement column counter
                DEX
                if (Z) { break; }
            }
            
            Print.NewLine();
            
            // Advance virtual address by 16
            CLC
            LDA ZP.ACCL
            ADC #32
            STA ZP.ACCL
            LDA ZP.ACCH
            ADC #0
            STA ZP.ACCH
        }
        
        PLX
        PLY
    }   
    
    
    // Generate function prologue
    //    LDA #runtimeBP
    //    PHA
    //    TSX            // Get current stack pointer
    //    STX runtimeBP  // Save as base pointer
    Prologue()
    {
        loop
        {
            // push BP
            LDA # OpCode.LDA_ZP
            EmitByte();
            LDA # runtimeBP
            EmitByte();
            LDA #OpCode.PHA
            EmitByte();
            
            // BP = SP
            LDA # OpCode.TSX
            EmitByte();
            LDA # OpCode.STX_ZP
            EmitByte();
            LDA # runtimeBP
            EmitByte();
            
            SEC
            break;
        }
    }
    
    // Generate function epilogue
    // Restore stack pointer
    //
    //    LDX #runtimeBP
    //    TXS
    //    PLA
    //    STA #runtimeBP
    // 
    Epilogue()
    {
        loop
        {
            // SP = BP     
            LDA # OpCode.LDX_ZP
            EmitByte();
            LDA # runtimeBP
            EmitByte();
            LDA #OpCode.TXS
            EmitByte();
            
            // pop BP
            LDA # OpCode.PLA
            EmitByte();
            LDA # OpCode.STA_ZP
            EmitByte();
            LDA # runtimeBP
            EmitByte();
            
#ifdef UNIVERSAL
            LDA #0b00000001
            AND CodeGen.functionFlags
            if (NZ) // Bit 0 - we're in "main"
            {
                LDA #0b00000010
                AND CodeGen.functionFlags
                if (NZ) // Bit 1 - "main" had arguments
                {
                    VCode.Discard(); if (NC) { break; } // fake return
                    VCode.Discard(); if (NC) { break; } // fake return
                    VCode.Discard(); if (NC) { break; } // arg*
                    VCode.Discard(); if (NC) { break; } // exe*
                }
            }
#else            
            if (BBS0, CodeGen.functionFlags) // Bit 0 - we're in "main"
            {
                if (BBS1, CodeGen.functionFlags) // Bit 1 - "main" had arguments
                {
                    VCode.Discard(); if (NC) { break; } // fake return
                    VCode.Discard(); if (NC) { break; } // fake return
                    VCode.Discard(); if (NC) { break; } // arg*
                    VCode.Discard(); if (NC) { break; } // exe*
                }
            }
#endif
            
            LDA # OpCode.RTS
            EmitByte();
            
            SEC
            break;
        }
    }
    
    // Generate code for an integer literal
    // Input: IDX = IntLit or LongLit node
    // Output: Code emitted to load value into ZP.NEXT0-3 at runtime and then pushed to stack
    //         C set on success, clear on failure
    LongPushNEXT()  // Input: IDX = literal node
    {
        // Get pointer to 32-bit value in heap
        LDY #AST.iData
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDYH
        
        // Read the 4 bytes from heap into temp storage
        LDY #0
        LDA [ZP.IDY], Y
        STA ZP.NEXT0
        INY
        LDA [ZP.IDY], Y
        STA ZP.NEXT1
        INY
        LDA [ZP.IDY], Y
        STA ZP.NEXT2
        INY
        LDA [ZP.IDY], Y
        STA ZP.NEXT3
        
        LDA ZP.NEXT1
        ORA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z)
        {
            LDA ZP.NEXT0
            VCode.PushBYTE();
            SEC
            return;
        }
        
        LDA ZP.NEXT2
        ORA ZP.NEXT3
        if (Z)
        {
            LDA ZP.NEXT0
            LDX ZP.NEXT1
            VCode.PushWORD();
            SEC
            return;
        }
        
        // Now emit code to load these values at runtime
        // TODO: VOp - LongPushNEXT()
        
        // Emit code for NEXT0
        LDA ZP.NEXT0
        if (Z)  // Optimize: use STZ for zero
        {
            LDA #OpCode.STZ_ZP
            EmitByte();
            LDA # ZP.NEXT0 // LongPushNEXT()
            EmitByte();
        }
        else
        {
            LDA #OpCode.LDA_IMM
            EmitByte();
            LDA ZP.NEXT0
            EmitByte();
            LDA #OpCode.STA_ZP
            EmitByte();
            LDA # ZP.NEXT0 // LongPushNEXT()
            EmitByte();
        }
        
        // Emit code for NEXT1
        LDA ZP.NEXT1
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            EmitByte();
            LDA #ZP.NEXT1
            EmitByte();
        }
        else
        {
            LDA #OpCode.LDA_IMM
            EmitByte();
            LDA ZP.NEXT1
            EmitByte();
            LDA #OpCode.STA_ZP
            EmitByte();
            LDA #ZP.NEXT1
            EmitByte();
        }
        
        // Emit code for NEXT2
        LDA ZP.NEXT2
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            EmitByte();
            LDA #ZP.NEXT2
            EmitByte();
        }
        else
        {
            LDA #OpCode.LDA_IMM
            EmitByte();
            LDA ZP.NEXT2
            EmitByte();
            LDA #OpCode.STA_ZP
            EmitByte();
            LDA #ZP.NEXT2
            EmitByte();
        }
        
        // Emit code for NEXT3
        LDA ZP.NEXT3
        if (Z)
        {
            LDA #OpCode.STZ_ZP
            EmitByte();
            LDA #ZP.NEXT3
            EmitByte();
        }
        else
        {
            LDA #OpCode.LDA_IMM
            EmitByte();
            LDA ZP.NEXT3
            EmitByte();
            LDA #OpCode.STA_ZP
            EmitByte();
            LDA #ZP.NEXT3
            EmitByte();
        }
        PushNEXT();
        SEC
    }  
    
}

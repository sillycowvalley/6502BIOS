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
    const byte oledUsed       = g65Slots+11; // not zero if the program calls an oled function
    
    // The OLED driver (Oled.asm), assembled to run at 0x0B06, after its length (2 bytes).
    // A program that calls an oled function gets it just after its 6-byte header.
    const byte[] oledDriver = embed "Oled" at 0x0B06;
    
    const byte codeSlack      = 8;           // bytes allocated past codeSize
    
    // The code of the functions already generated is moved out of the buffer into blocks of
    // its own (SpillCode), so the buffer holds one function and need not hold the program.
    // codeBuffer is then realBuffer less the offset of the buffer's first byte, so that
    // codeBuffer + an offset is still where that offset's byte is (while it is in the buffer).
    const byte realBuffer     = 0x86;        // 0x86-0x87: the buffer's block
    const byte realBufferL    = 0x86;
    const byte realBufferH    = 0x87;
    const byte used           = 0x88;        // 0x88-0x89: bytes in the buffer
    const byte usedL          = 0x88;
    const byte usedH          = 0x89;
    const byte chunkHead      = 0x8A;        // 0x8A-0x8B: the first block of moved code (0: none)
    const byte chunkHeadL     = 0x8A;
    const byte chunkHeadH     = 0x8B;
    const byte chunkTail      = 0x8C;        // 0x8C-0x8D: the last
    const byte chunkTailL     = 0x8C;
    const byte chunkTailH     = 0x8D;
    const byte saveChunk      = 0x8E;        // 0x8E-0x8F: Save's place in the blocks
    const byte saveChunkL     = 0x8E;
    const byte saveChunkH     = 0x8F;
    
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
        BPL     = 0x10,
        ASL_A   = 0x0A,
        RMB0_ZP = 0x07,
        BBR0_ZP = 0x0F,
        RMB1_ZP = 0x17,
        CLC     = 0x18,
        INC_A   = 0x1A,
        BBR1_XP = 0x1F,
        JSR     = 0x20,
        AND_ZP  = 0x25,
        AND_IMM = 0x29,
        RMB2_ZP = 0x27,
        BBR2_XP = 0x2F,
        SEC     = 0x38, 
        PHA     = 0x48,
        EOR_IMM = 0x49,
        JMP_ABS = 0x4C,
        BVC     = 0x50,
        PHY     = 0x5A,
        RTS     = 0x60,
        STZ_ZP  = 0x64,
        ADC_ZP  = 0x65,
        PLA     = 0x68,
        ADC_IMM = 0x69,
        JMP_IND = 0x6C,
        BVS     = 0x70,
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
        CMP_ZP  = 0xC5,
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
    // Allocates the initial 1 KB code buffer (it grows by 2 KB when full)
    // Output: C set on success, clear on failure
    Initialize()
    {
        STZ codeOffsetL   // Start at offset 0
        STZ codeOffsetH
        STZ usedL
        STZ usedH
        STZ emitFailed
        STZ chunkHeadL
        STZ chunkHeadH
        STZ chunkTailL
        STZ chunkTailH
        
        LDA #4
        STA codeSizeH     // 1 KB (codeSize is always whole pages)
        allocateCode();   // -> IDX
        if (NC) { return; }
        
        LDA ZP.IDXL
        STA realBufferL
        STA codeBufferL
        STA codePtrL
        LDA ZP.IDXH
        STA realBufferH
        STA codeBufferH
        STA codePtrH
        
        VCode.Initialize();
    }
    
    // codeBuffer = realBuffer - (codeOffset - used): codeBuffer + offset is that offset's byte
    setVirtual()
    {
        SEC
        LDA realBufferL
        SBC codeOffsetL
        STA codeBufferL
        LDA realBufferH
        SBC codeOffsetH
        STA codeBufferH
        CLC
        LDA codeBufferL
        ADC usedL
        STA codeBufferL
        LDA codeBufferH
        ADC usedH
        STA codeBufferH
    }
    
    // At the end of a function: move the code in the buffer to a block of its own (next, length,
    // then the bytes), the last in the chain from chunkHead. Nothing patches it after this but
    // PatchEntryJump. If there is no room for the block, the code stays in the buffer.
    // Munts: A, Y, IDX, IDY, ACC
    SpillCode()
    {
        LDA usedL
        ORA usedH
        if (Z) { SEC return; }
        CLC
        LDA usedL
        ADC #4
        STA ZP.ACCL
        LDA usedH
        ADC #0
        STA ZP.ACCH
        Memory.AllocateRaw();   // -> IDX
        if (NC) { SEC return; }
        
        LDA #0
        LDY #0
        STA [ZP.IDX], Y         // next: none
        INY
        STA [ZP.IDX], Y
        INY
        LDA usedL
        STA [ZP.IDX], Y         // length
        INY
        LDA usedH
        STA [ZP.IDX], Y
        
        LDA chunkTailL
        ORA chunkTailH
        if (Z)
        {
            LDA ZP.IDXL
            STA chunkHeadL
            LDA ZP.IDXH
            STA chunkHeadH
        }
        else
        {
            LDY #0
            LDA ZP.IDXL
            STA [chunkTail], Y
            INY
            LDA ZP.IDXH
            STA [chunkTail], Y
        }
        LDA ZP.IDXL
        STA chunkTailL
        LDA ZP.IDXH
        STA chunkTailH
        
        // copy: IDY = the buffer, IDX = the block's bytes, ACC = how many
        CLC
        LDA ZP.IDXL
        ADC #4
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
        LDA realBufferL
        STA ZP.IDYL
        LDA realBufferH
        STA ZP.IDYH
        LDA usedL
        STA ZP.ACCL
        LDA usedH
        STA ZP.ACCH
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA [ZP.IDY]
            STA [ZP.IDX]
            INC ZP.IDYL
            if (Z) { INC ZP.IDYH }
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        
        STZ usedL
        STZ usedH
        LDA realBufferL
        STA codePtrL
        LDA realBufferH
        STA codePtrH
        setVirtual();
        SEC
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
        LDA realBufferL
        ORA realBufferH
        if (NZ)
        {
            LDA realBufferL
            STA ZP.IDXL
            LDA realBufferH
            STA ZP.IDXH
            Memory.Free();
            
            STZ realBufferL
            STZ realBufferH
            STZ codeBufferL
            STZ codeBufferH
        }
        // and the blocks of moved code
        loop
        {
            LDA chunkHeadL
            ORA chunkHeadH
            if (Z) { break; }
            LDA chunkHeadL
            STA ZP.IDXL
            LDA chunkHeadH
            STA ZP.IDXH
            LDY #0
            LDA [ZP.IDX], Y
            STA chunkHeadL
            INY
            LDA [ZP.IDX], Y
            STA chunkHeadH
            Memory.Free();
        }
        STZ chunkTailL
        STZ chunkTailH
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
        if (Z) { INC codeOffsetH }
        INC usedL
        if (Z)
        {
            INC usedH
            PHA
            LDA usedH
            CMP codeSizeH
            if (Z)
            {
                growBuffer();  // a bigger buffer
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
    // Input: A = low, X = high byte of a length-prefixed constant byte array (length 1..255)
    // Output: C set; A = the run's last byte; Y preserved, X munted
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
    
    // Move the code buffer to a block 2 KB bigger when it fills up
    // Internal helper for emitByte: used = codeSize
    // Preserves: X, Y, ACC, IDX, TEMP (munts IDY)
    growBuffer()
    {
        PHX
        PHY
        
        LDA emitFailed
        if (Z)
        {
            LDA ZP.IDXL
            PHA
            LDA ZP.IDXH
            PHA
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            
            // new size: 2 KB more (up to 32 KB)
            LDA codeSizeH
            CLC
            ADC #8
            if (PL)
            {
                STA codeSizeH
                allocateCode();  // New buffer in IDX
                if (C)
                {
                    // Copy the old buffer, whole pages (it is full): IDY = old, IDX = new
                    LDA realBufferL
                    STA ZP.IDYL
                    LDA realBufferH
                    STA ZP.IDYH
                    LDA ZP.IDXL
                    STA realBufferL
                    STA codePtrL
                    LDA ZP.IDXH
                    STA realBufferH
                    CLC
                    ADC usedH
                    STA codePtrH        // codePtr = new buffer + used
                    
                    LDX usedH           // pages to copy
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
                    
                    // Free old buffer
                    LDA ZP.IDYL
                    STA ZP.IDXL
                    SEC
                    LDA ZP.IDYH
                    SBC usedH
                    STA ZP.IDXH
                    Memory.Free();
                    setVirtual();
                }
                else
                {
                    SEC
                    LDA codeSizeH
                    SBC #8
                    STA codeSizeH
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
        }
        LDA emitFailed
        if (NZ)
        {
            // keep writing over the last page: the code is not saved
            DEC usedH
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
        
        // Write to offset 1-2: in the buffer, or in the first block of moved code
        LDA chunkHeadL
        ORA chunkHeadH
        if (Z)
        {
            LDY #1
            LDA ZP.ACCL
            STA [codeBuffer], Y
            INY
            LDA ZP.ACCH
            STA [codeBuffer], Y
        }
        else
        {
            LDY #5              // after the block's next and length
            LDA ZP.ACCL
            STA [chunkHead], Y
            INY
            LDA ZP.ACCH
            STA [chunkHead], Y
        }
        SEC
    }
    
    const byte[] CreateCLIArgumentsRun1 = {
        12,  // length
        OpCode.LDA_ZP,
        ZP.STRL,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ZP,
        ZP.STRH,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,  // Clear upper bytes
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    const byte[] CreateCLIArgumentsRun2 = {
        6,  // length
        OpCode.CMP_IMM,
        2,
        OpCode.BCC,  // Generate: BCC no_arg (branch if < 2 arguments)
        9,  // Skip ahead to no_arg section
        OpCode.LDA_IMM,  // Generate: Get argument 1
        1  // Argument index 1 = first arg
    };
    const byte[] CreateCLIArgumentsRun3 = {
        18,  // length
        OpCode.BRA,
        4,  // Skip no_arg section
        OpCode.STZ_ZP,  // no_arg: set null pointer
        ZP.STRL,
        OpCode.STZ_ZP,
        ZP.STRH,
        OpCode.LDA_ZP,  // done: Generate: Push STR contents (arg pointer) // Generate: Move ZP.STR to ZP.NEXT again
        ZP.STRL,
        OpCode.STA_ZP,
        ZP.NEXT0,
        OpCode.LDA_ZP,
        ZP.STRH,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    CreateCLIArguments()
    {
        // Generate: Get exe name (argument 0)
        LDA #OpCode.LDA_IMM
        EmitByte();
        LDA #0              // Argument index 0 = exe name
        EmitByte();
        
        LDA # SysCall.ArgGet
        Library.EmitSysCall();
        
        // Generate: Move ZP.STR to ZP.NEXT
        LDA #(CreateCLIArgumentsRun1 % 256)
        LDX #(CreateCLIArgumentsRun1 / 256)
        EmitRun();
        
        // Push exe pointer using VCode.PushNEXT()
        VCode.PushNEXT(); if (NC) { return; }
        
        // Generate: Check if we have argument 1
        LDA # SysCall.ArgCount
        Library.EmitSysCall();
        
        // Generate: CMP #2 (do we have at least 2 arguments?)
        LDA #(CreateCLIArgumentsRun2 % 256)
        LDX #(CreateCLIArgumentsRun2 / 256)
        EmitRun();
        
        LDA # SysCall.ArgGet
        Library.EmitSysCall();
        
        // Generate: BRA done
        LDA #(CreateCLIArgumentsRun3 % 256)
        LDX #(CreateCLIArgumentsRun3 / 256)
        EmitRun();
        
        // Push arg pointer using VCode.PushNEXT()
        VCode.PushNEXT(); if (NC) { return; }
        
        
    // past_push:
        // CRITICAL: Create fake RTS slots (as in original)
        VCode.Reserve(); if (NC) { return; }
        VCode.Reserve(); if (NC) { return; }
        VCode.Flush();
    }
    
    // Walk the AST from IDX: oledUsed is not 0 if a call names a function starting "oled"
    // Munts: A, Y, IDX, IDY, STR
    FindOled()
    {
        loop
        {
            LDA ZP.IDXL
            ORA ZP.IDXH
            if (Z) { break; }
            
            LDY # AST.iNodeType
            LDA [ZP.IDX], Y
            CMP # AST.NodeType.CallExpr
            if (Z)
            {
                // the name of the function: the first child's data
                LDY # AST.iChild
                LDA [ZP.IDX], Y
                STA ZP.IDYL
                INY
                LDA [ZP.IDX], Y
                STA ZP.IDYH
                LDY # AST.iData
                LDA [ZP.IDY], Y
                STA ZP.STRL
                INY
                LDA [ZP.IDY], Y
                STA ZP.STRH
                LDY #0
                loop
                {
                    LDA [ZP.STR], Y
                    CMP oledPrefix, Y
                    if (NZ) { break; }
                    INY
                    CPY #4
                    if (Z) { INC oledUsed break; }
                }
            }
            
            // the children, then the next sibling
            LDA ZP.IDXL
            PHA
            LDA ZP.IDXH
            PHA
            LDY # AST.iChild
            AST.FollowIDX();
            FindOled();
            PLA
            STA ZP.IDXH
            PLA
            STA ZP.IDXL
            LDY # AST.iNext
            AST.FollowIDX();
        }
    }
    const string oledPrefix = "oled";
    
    // Emit the OLED driver (at 0x0B06: just after the header)
    EmitOledDriver()
    {
        LDA #(oledDriver % 256)
        STA ZP.IDXL
        LDA #(oledDriver / 256)
        STA ZP.IDXH
        LDA [ZP.IDX]
        STA ZP.ACCL
        LDY #1
        LDA [ZP.IDX], Y
        STA ZP.ACCH
        CLC
        LDA ZP.IDXL
        ADC #2
        STA ZP.IDXL
        if (C) { INC ZP.IDXH }
        loop
        {
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (Z) { break; }
            LDA [ZP.IDX]
            emitByte();                 // keeps ACC and IDX
            INC ZP.IDXL
            if (Z) { INC ZP.IDXH }
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        SEC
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
        AST.FollowIDX();
        EmitStrings();
        
        // Restore and recurse on sibling
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        if (NC) { return; } 
        
        LDY #AST.iNext
        AST.FollowIDX();
        EmitStrings();
    }
    

    // Save generated code to an executable file
    // Input: ZP.STR = output filename
    // Output: C set on success, clear on failure
    // Note: Replaces an existing file, marks output as executable
    Save()
    {
        // Open file for writing (EndSave replaces an existing file)
        File.StartSave();
        if (NC)
        {
            LDA #Error.FileSaveError
            Errors.Show();
            return;
        }
        
        // The blocks of moved code, in order
        LDA chunkHeadL
        STA saveChunkL
        LDA chunkHeadH
        STA saveChunkH
        loop
        {
            LDA saveChunkL
            ORA saveChunkH
            if (Z) { break; }
            CLC
            LDA saveChunkL
            ADC #4
            STA File.SectorSourceL
            LDA saveChunkH
            ADC #0
            STA File.SectorSourceH
            LDY #2
            LDA [saveChunk], Y
            STA File.TransferLengthL
            INY
            LDA [saveChunk], Y
            STA File.TransferLengthH
            File.AppendStream();
            if (NC)
            {
                LDA # Error.FileSaveError
                Errors.Show();
                return;
            }
            LDY #0
            LDA [saveChunk], Y
            TAX
            INY
            LDA [saveChunk], Y
            STA saveChunkH
            STX saveChunkL
        }
        
        // Then the buffer
        LDA usedL
        ORA usedH
        if (NZ)
        {
            LDA realBufferL
            STA File.SectorSourceL
            LDA realBufferH
            STA File.SectorSourceH
            LDA usedL
            STA File.TransferLengthL
            LDA usedH
            STA File.TransferLengthH
            File.AppendStream();
            if (NC)
            {
                LDA # Error.FileSaveError
                Errors.Show();
                return;
            }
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
    
    
    const byte[] PrologueRun1 = {
        6,  // length
        OpCode.LDA_ZP,
        runtimeBP,
        OpCode.PHA,
        OpCode.TSX,  // BP = SP
        OpCode.STX_ZP,
        runtimeBP
    };
    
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
            LDA #(PrologueRun1 % 256)
            LDX #(PrologueRun1 / 256)
            EmitRun();
            
            SEC
            break;
        }
    }
    
    const byte[] EpilogueRun1 = {
        6,  // length
        OpCode.LDX_ZP,
        runtimeBP,
        OpCode.TXS,
        OpCode.PLA,  // pop BP
        OpCode.STA_ZP,
        runtimeBP
    };
    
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
            LDA #(EpilogueRun1 % 256)
            LDX #(EpilogueRun1 / 256)
            EmitRun();
            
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

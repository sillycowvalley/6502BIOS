unit Library
{
    uses "AST"
    uses "Errors"
    
    const byte libSlots    = 0xC0;
    const byte libArg     = libSlots+0;
    const byte libArgL    = libSlots+0;
    const byte libArgH    = libSlots+1;
    
    const byte libStr     = libSlots+2;
    const byte libStrL    = libSlots+2;
    const byte libStrH    = libSlots+3;
    
    const byte libPadding = libSlots+4;
    
    
    
    const string sysprintf  = "printf";
    const string sysmillis  = "millis";
    const string sysseconds = "seconds";
    const string sysputchar = "putchar";
    
    const string sysgetch   = "getch";
    const string syskbhit   = "kbhit";
    
    // Memory management
    const string sysmalloc  = "malloc";
    const string sysfree    = "free";
    
    // File I/O
    const string sysfopen   = "fopen";
    const string sysfclose  = "fclose";
    const string sysfgetc   = "fgetc";
    const string sysfputc   = "fputc";
    const string sysfread   = "fread";
    const string sysfwrite  = "fwrite";
    
    enum FileFunction
    {
        // starting at 0xF0 so they don't collide with BIOS calls
        FOpen   = 0xF0,
        FClose  = 0xF1,
        FGetC   = 0xF2,
        FPutC   = 0xF3,
        FRead   = 0xF4,
        FWrite  = 0xF5,
    }
    
    // Emit LDX #id and a JSR to the BIOS dispatch function
    // Input: A = system call ID
    // Output: C set
    EmitSysCall()
    {
        PHA
        LDA # OpCode.LDX_IMM
        EmitByte();
        PLA
        EmitByte();
        EmitDispatchCall();
    }
    
    const byte[] EmitDispatchCallRun1 = {
        3,  // length
        OpCode.JSR,
        ((BIOSInterface.EntryPoint + 3) % 256),
        ((BIOSInterface.EntryPoint + 3) / 256)
    };
    
    // Emit a JSR to the BIOS dispatch function
    // (the JMP [ZP.BIOSDISPATCH] 3 bytes into our code, after the entry point JMP)
    // Output: C set
    // Note: Assumes X register contains syscall number
    EmitDispatchCall()
    {
        LDA #(EmitDispatchCallRun1 % 256)
        LDX #(EmitDispatchCallRun1 / 256)
        Gen6502.EmitRun();
    }
    
    // Emit JSR Print.Char
    EmitPrintChar()
    {
        // LDX #SysCall.PrintChar
        LDA # BIOSInterface.SysCall.PrintChar
        EmitSysCall();
    }
    
    // Check if a function name corresponds to a system function
    // Input: ZP.STR = function name to check
    // Output: A = syscall number if system function
    //         C set if system function, clear if user function
    IsSystemFunction()
    {
        // Check for "printf"
        LDA #(sysprintf % 256)
        STA ZP.IDYL
        LDA #(sysprintf / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.PrintString
            SEC
            return;
        }
         
        // Check for "millis"
        LDA #(sysmillis % 256)
        STA ZP.IDYL
        LDA #(sysmillis / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.TimeMillis
            SEC
            return;
        }    
        
        // Check for "seconds"
        LDA #(sysseconds % 256)
        STA ZP.IDYL
        LDA #(sysseconds / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.TimeSeconds
            SEC
            return;
        }   
        
        // Check for "putchar"
        LDA #(sysputchar % 256)
        STA ZP.IDYL
        LDA #(sysputchar / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.PrintChar
            SEC
            return;
        } 
        
        // Check for "getch"
        LDA #(sysgetch % 256)
        STA ZP.IDYL
        LDA #(sysgetch / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.SerialWaitForChar
            SEC
            return;
        } 
        
        // Check for "kbhit"
        LDA #(syskbhit % 256)
        STA ZP.IDYL
        LDA #(syskbhit / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.SerialIsAvailable
            SEC
            return;
        } 
        
        // Check for "malloc"
        LDA #(sysmalloc % 256)
        STA ZP.IDYL
        LDA #(sysmalloc / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.MemAllocate
            SEC
            return;
        } 
        
         // Check for "free"
        LDA #(sysfree % 256)
        STA ZP.IDYL
        LDA #(sysfree / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA # BIOSInterface.SysCall.MemFree
            SEC
            return;
        }  
        
        
        // TODO: add more system functions here...
        
        CLC  // Not a system function
    }
    
    
    // Check if a function name is a file function
    // Input: ZP.STR = function name to check
    // Output: A = FileFunction enum value if file function
    //         C set if file function, clear if not
    IsFileFunction()
    {
        // Check for "fopen"
        LDA #(sysfopen % 256)
        STA ZP.IDYL
        LDA #(sysfopen / 256)
        STA ZP.IDYH
        CompareStrings();  // Compare [STR] with [IDY]
        if (C)
        {
            LDA #FileFunction.FOpen
            SEC
            return;
        }
        
        // Check for "fclose"
        LDA #(sysfclose % 256)
        STA ZP.IDYL
        LDA #(sysfclose / 256)
        STA ZP.IDYH
        CompareStrings();
        if (C)
        {
            LDA #FileFunction.FClose
            SEC
            return;
        }
        
        // Check for "fgetc"
        LDA #(sysfgetc % 256)
        STA ZP.IDYL
        LDA #(sysfgetc / 256)
        STA ZP.IDYH
        CompareStrings();
        if (C)
        {
            LDA #FileFunction.FGetC
            SEC
            return;
        }
        
        // Check for "fputc"
        LDA #(sysfputc % 256)
        STA ZP.IDYL
        LDA #(sysfputc / 256)
        STA ZP.IDYH
        CompareStrings();
        if (C)
        {
            LDA #FileFunction.FPutC
            SEC
            return;
        }
        
        // Check for "fread"
        LDA #(sysfread % 256)
        STA ZP.IDYL
        LDA #(sysfread / 256)
        STA ZP.IDYH
        CompareStrings();
        if (C)
        {
            LDA #FileFunction.FRead
            SEC
            return;
        }
        
        // Check for "fwrite"
        LDA #(sysfwrite % 256)
        STA ZP.IDYL
        LDA #(sysfwrite / 256)
        STA ZP.IDYH
        CompareStrings();
        if (C)
        {
            LDA #FileFunction.FWrite
            SEC
            return;
        }
        
        CLC  // Not a file function
    }
    
    
    
    const byte[] emitLiteralRunRun1 = {
        3,  // length
        OpCode.INY,
        OpCode.BRA,  // Emit: BRA loop
        0xF2  // CPY(2) + BEQ(2) + LDX(2) + JSR(3) + INY(1) + LDA(2) + 2 more = 14
    };
    
    // Emit runtime loop to print literal characters until % or \0
    // Input:  Y = current position in format string
    // Output: Y = position after literal run (at % or \0)
    //         C set on success, clear on failure
    emitLiteralRun()
    {
        // Check if we have any literals to print
        LDA [ZP.STR], Y
        if (Z) { SEC return; }  // End of string
        CMP #'%'
        if (Z)
        {
            PHY
            INY
            LDA [ZP.STR], Y
            CMP #'%'  // Check for %%
            PLY
            if (NZ) { SEC return; }  // Not %%, stop run
        }
        
        // Emit: LDY #offset
        LDA # OpCode.LDY_IMM
        EmitByte();
        TYA  // Current offset into string
        EmitByte();
        
// loopStart:
        // Emit: LDA [ZP.STR],Y
        LDA # OpCode.LDA_IND_Y
        EmitByte();
        LDA # ZP.STR
        EmitByte();
        
        // find the Y value for the end of this run
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }  // End of string
            
            CMP #'%'
            if (Z)
            {
                INY
                LDA [ZP.STR], Y
                DEY
                CMP #'%'
                if (NZ) { break; }  // Not %%, end run
                INY  // Skip first %
            }
            
            INY
        }
        
        // Emit: CMP #end_offset
        LDA # OpCode.CPY_IMM
        EmitByte();
        TYA  // End offset
        EmitByte();
        
        // Emit: BEQ done
        LDA # OpCode.BEQ
        EmitByte();
        LDA # 8  // Skip next 8 bytes
        EmitByte();
        
        // Generate: Call Print.Char() (expects character in A)
        EmitPrintChar(); if (NC) { return; }
        
        // Emit: INY
        LDA #(emitLiteralRunRun1 % 256)
        LDX #(emitLiteralRunRun1 / 256)
        Gen6502.EmitRun();
        
        // done:
        SEC
    }
    
    generateFirstArgExpression()
    {
        // Get first argument node (skip identifier, get its sibling)
        LDY #AST.iChild
        LDA [ZP.IDX], Y
        TAX
        INY
        LDA [ZP.IDX], Y
        STA ZP.IDXH
        STX ZP.IDXL
        
        LDY #AST.iNext
        LDA [ZP.IDX], Y
        PHA
        TAX
        INY
        LDA [ZP.IDX], Y
        PHA
        STA ZP.IDXH
        STX ZP.IDXL

        CodeGen.generateExpression();

        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }
    
    generateNextArgExpression()
    {
        LDY #AST.iNext
        LDA [ZP.IDX], Y
        PHA
        TAX
        INY
        LDA [ZP.IDX], Y
        PHA
        STA ZP.IDXH
        STX ZP.IDXL
        
        CodeGen.generateExpression();
        
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
    }
       
    PutcharCall()
    {
        // TODO: VOp - PutcharCall()
        
        generateFirstArgExpression();
        if (NC) { return; }
        
        // Pop value from stack into A
        VCode.PopBYTE(); if (NC) { return; }
        
        // Generate: Call Print.Char() (expects character in A)
        EmitPrintChar(); if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard();  if (NC) { return; }
        // Push character back as return value (already in NEXT0, rest is zero)
        VCode.PushNEXT();
    }
    const byte[] GetChCallRun1 = {
        8,  // length
        OpCode.STA_ZP,
        ZP.NEXT0,  // GetChCall()
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    GetChCall()
    {
        // TODO: VOp - GetChCall()
    
        LDA # BIOSInterface.SysCall.SerialWaitForChar
        EmitSysCall();
        
        LDA #(GetChCallRun1 % 256)
        LDX #(GetChCallRun1 / 256)
        Gen6502.EmitRun();
        
        // replace the slot reserved for "return"
        VCode.Discard();  if (NC) { return; }
        VCode.PushNEXT();
    }
    const byte[] KbHitCallRun1 = {
        12,  // length
        OpCode.LDA_IMM,
        0,
        OpCode.ADC_IMM,
        0,
        OpCode.STA_ZP,
        ZP.NEXT0,  // KbHitCall()
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    KbHitCall()
    {
        // TODO: VOp - KbHitCall()
        
        LDA # BIOSInterface.SysCall.SerialIsAvailable
        EmitSysCall();
        
        LDA #(KbHitCallRun1 % 256)
        LDX #(KbHitCallRun1 / 256)
        Gen6502.EmitRun();
        
        // replace the slot reserved for "return"
        VCode.Discard();  if (NC) { return; }
        VCode.PushNEXT();
    }
    
    
    const byte[] AllocCallRun1 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,  // AllocCall()
        OpCode.STA_ZP,
        ZP.ACCL,
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.STA_ZP,
        ZP.ACCH
    };
    const byte[] AllocCallRun2 = {
        20,  // length
        OpCode.BCC,
        10,  // Skip ahead to null return
        OpCode.LDA_ZP,  // Success: Move result from ZP.IDX to ZP.NEXT // Result is 16-bit pointer, extend to 32-bit
        ZP.IDXL,
        OpCode.STA_ZP,
        ZP.NEXT0,  // AllocCall()
        OpCode.LDA_ZP,
        ZP.IDXH,
        OpCode.STA_ZP,
        ZP.NEXT1,
        OpCode.BRA,  // BRA skip_null (skip the null return)
        4,  // Skip null assignment
        OpCode.STZ_ZP,  // Failed: Return NULL (0x0000)
        ZP.NEXT0,  // AllocCall()
        OpCode.STZ_ZP,
        ZP.NEXT1,
        OpCode.STZ_ZP,
        ZP.NEXT2,
        OpCode.STZ_ZP,
        ZP.NEXT3
    };
    
    // Generate code for malloc() call
    // Stack in: size (32-bit, but only low 16 bits used)
    // Stack out: pointer (32-bit, 0x0000 if failed)
    AllocCall()
    {
        // TODO: VOp - AllocCall()
        
        generateFirstArgExpression();
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; }
        
        // Move low 16 bits to ZP.ACC for BIOS call
        // malloc takes size_t which is 16-bit on 6502
        LDA #(AllocCallRun1 % 256)
        LDX #(AllocCallRun1 / 256)
        Gen6502.EmitRun();
        
        // LDX #SysCall.MemAllocate
        LDA # BIOSInterface.SysCall.MemAllocate
        EmitSysCall();
        if (NC) { return; }
        
        // Check success and handle result
        // BCC failed (jump to return null)
        LDA #(AllocCallRun2 % 256)
        LDX #(AllocCallRun2 / 256)
        Gen6502.EmitRun();
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Push result back on stack
        VCode.PushNEXT();
    }
    
    const byte[] FreeCallRun1 = {
        14,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,  // FreeCall()
        OpCode.ORA_ZP,
        ZP.NEXT1,
        OpCode.BEQ,  // BEQ skip_free (if NULL, skip the free call)
        13,  // Skip the free call
        OpCode.LDA_ZP,  // Move pointer to ZP.IDX for BIOS call
        ZP.NEXT0,  // FreeCall()
        OpCode.STA_ZP,
        ZP.IDXL,
        OpCode.LDA_ZP,
        ZP.NEXT1,
        OpCode.STA_ZP,
        ZP.IDXH
    };
    
    // Generate code for free() call
    // Stack in: pointer (32-bit, but only low 16 bits used)
    // Stack out: nothing (void function)
    FreeCall()
    {
        // TODO: VOp - FreeCall()
        
        generateFirstArgExpression();
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; }
        
        // Check for NULL pointer (free(NULL) is a no-op in C)
        // LDA ZP.NEXT0 | ORA ZP.NEXT1
        LDA #(FreeCallRun1 % 256)
        LDX #(FreeCallRun1 / 256)
        Gen6502.EmitRun();
        
        // LDX #SysCall.MemFree
        LDA # BIOSInterface.SysCall.MemFree
        EmitSysCall();
        if (NC) { return; }
        
// skip_free:
        // No return value for void function
        // "return" slot exists but is not set
        SEC
    }
    
    
    
    
    MillisCall()
    {
        LDA # BIOSInterface.SysCall.TimeMillis
        EmitSysCall();
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        VCode.PushTOP();
    }
    
    SecondsCall()
    {
        LDA # BIOSInterface.SysCall.TimeSeconds
        EmitSysCall();
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        VCode.PushTOP();
    }
    
    // Generate code to print character argument
    // Uses current argument node in libArgL/H
    // Output: C set on success, clear on failure
    emitCharFormatter()
    {
        // TODO: VOp - emitCharFormatter()
    
        // Check we have an argument
        LDA libArgL
        ORA libArgH
        if (Z)
        {
            LDA # Error.TooFewArguments
            Errors.ShowIDX();
            CLC
            return;
        }
        
        // Generate code to evaluate the expression (pushes value on stack)
        LDA libArgL
        STA ZP.IDXL
        LDA libArgH
        STA ZP.IDXH
        CodeGen.generateExpression(); if (NC) { return; } // emit arg
        
        // Pop value from stack into A
        VCode.PopBYTE(); if (NC) { return; }
        
        // Generate: Call Print.Char() (expects character in A)
        EmitPrintChar(); if (NC) { return; }
        
        // Move to next argument
        LDY #AST.iNext
        LDA [libArg], Y
        TAX
        INY
        LDA [libArg], Y
        STA libArgH
        STX libArgL
        
        SEC
    }
    
    
    // Emit code to format and print a hex value
    // Input: libArgL/H = current argument node
    // Output: C set on success, clear on failure
    emitHexFormatter()
    {
        // Check we have an argument
        LDA libArgL
        ORA libArgH
        if (Z)
        {
            LDA # Error.TooFewArguments
            Errors.ShowIDX();
            CLC
            return;
        }
        
        // Generate code to evaluate the expression
        // This will push result onto runtime stack
        LDA libArgL
        STA ZP.IDXL
        LDA libArgH
        STA ZP.IDXH
        CodeGen.generateExpression(); if (NC) { return; } // emit arg
        
        // Pop from stack into ZP.TOP
        PopTOP(); if (NC) { return; }
        
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP3
        EmitByte();
        
        LDA libPadding
        CMP #8
        if (NC) // < 8
        {
            LDA # OpCode.BEQ // -> TOP3 == 0
            EmitByte();
            LDA # 5
            EmitByte();
        }
        // Call Print.Hex
        LDA # BIOSInterface.SysCall.PrintHex
        EmitSysCall();
// TOP3 == 0: 
        
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP2
        EmitByte();
        
        LDA libPadding
        CMP #6
        if (NC) // < 6
        {
            LDA # OpCode.BEQ // -> TOP2 == 0
            EmitByte();
            LDA # 5
            EmitByte();
        }
        // Call Print.Hex
        LDA # BIOSInterface.SysCall.PrintHex
        EmitSysCall();
// TOP2 == 0:      
      
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP1
        EmitByte();
        
        LDA libPadding
        CMP #4
        if (NC) // < 4
        {
            LDA # OpCode.BEQ // -> TOP1 == 0
            EmitByte();
            LDA # 5
            EmitByte();
        }

        // Call Print.Hex
        LDA # BIOSInterface.SysCall.PrintHex
        EmitSysCall();
// TOP1 == 0:

                    
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP0 // emitHexFormatter()
        EmitByte();
        
        // Call Print.Hex
        LDA # BIOSInterface.SysCall.PrintHex
        EmitSysCall();
        
        // Move to next argument
        LDY #AST.iNext
        LDA [libArg], Y
        TAX
        INY
        LDA [libArg], Y
        STA libArgH
        STX libArgL
        
        SEC
    }
    
    // Generate code to print int/long argument
    // Uses current argument node in ZP.NEXT
    // Output: C set on success, clear on failure
    emitIntFormatter()
    {
        // Check we have an argument
        LDA libArgL
        ORA libArgH
        if (Z)
        {
            LDA # Error.TooFewArguments
            Errors.ShowIDX();
            CLC
            return;
        }
        
        // Generate code to evaluate the expression
        // This will push result onto runtime stack
        LDA libArgL
        STA ZP.IDXL
        LDA libArgH
        STA ZP.IDXH
        CodeGen.generateExpression(); if (NC) { return; } // emit arg
        
        // Pop from stack into ZP.TOP
        PopTOP(); if (NC) { return; }
        
        // Call Long.Print
        LDA # BIOSInterface.SysCall.LongPrint
        EmitSysCall();
        
        // Move to next argument
        LDY #AST.iNext
        LDA [libArg], Y
        TAX
        INY
        LDA [libArg], Y
        STA libArgH
        STX libArgL
        
        SEC
    }
    
    
    
    
    
    
    const byte[] emitStringFormatterRun1 = {
        14,  // length
        OpCode.LDA_ZP,
        ZP.STRL,
        OpCode.PHA,
        OpCode.LDA_ZP,  // Generate: LDA ZP.STRH PHA
        ZP.STRH,
        OpCode.PHA,
        OpCode.LDA_ZP,  // TODO: VCode.NEXTtoSTR() // Generate: LDA NEXT0
        ZP.NEXT0,  // emitStringFormatter()
        OpCode.STA_ZP,  // Generate: STA STRL
        ZP.STRL,
        OpCode.LDA_ZP,  // Generate: LDA NEXT1
        ZP.NEXT1,
        OpCode.STA_ZP,  // Generate: STA STRH
        ZP.STRH
    };
    const byte[] emitStringFormatterRun2 = {
        6,  // length
        OpCode.PLA,
        OpCode.STA_ZP,
        ZP.STRH,
        OpCode.PLA,  // Generate: PLA STA ZP.STRL
        OpCode.STA_ZP,
        ZP.STRL
    };
    
    // Generate code to print string argument (char* pointer)
    // Uses current argument node in libArgL/H
    // Output: C set on success, clear on failure
    emitStringFormatter()
    {
        // TODO: VOp - emitStringFormatter()
        
        // Check we have an argument
        LDA libArgL
        ORA libArgH
        if (Z)
        {
            LDA # Error.TooFewArguments
            Errors.ShowIDX();
            CLC
            return;
        }
        
        // Generate code to evaluate the expression (should push char* on stack)
        LDA libArgL
        STA ZP.IDXL
        LDA libArgH
        STA ZP.IDXH
        CodeGen.generateExpression(); if (NC) { return; } // emit arg
        
        // Pop pointer from stack into NEXT (32-bit value)
        PopNEXT(); if (NC) { return; }
        
        // Generate call to a runtime string print function
        
        // Generate: LDA ZP.STRL PHA
        LDA #(emitStringFormatterRun1 % 256)
        LDX #(emitStringFormatterRun1 / 256)
        Gen6502.EmitRun();
        
        // Generate: Call Print.String()
        LDA # BIOSInterface.SysCall.PrintString
        EmitSysCall();
        
        // Generate: PLA STA ZP.STRH
        LDA #(emitStringFormatterRun2 % 256)
        LDX #(emitStringFormatterRun2 / 256)
        Gen6502.EmitRun();
    
        // Move to next argument
        LDY #AST.iNext
        LDA [libArg], Y
        TAX
        INY
        LDA [libArg], Y
        STA libArgH
        STX libArgL
        SEC
    }
    
    const byte[] PrintfCallRun1 = {
        3,  // length
        OpCode.STA_ZP,
        ZP.STRL,
        OpCode.LDA_IMM  // Generate: LDA #high(string)
    };
    
    // Generate code for a printf system call
    // Input: IDX = CallExpr node for printf
    // Output: C set on success, clear on failure
    PrintfCall()
    {
        
        loop
        {
            // first child is identifier (which we already know is "printf")
            LDY #AST.iChild
            LDA [ZP.IDX], Y
            TAX
            INY
            LDA [ZP.IDX], Y
            STA ZP.IDXH
            STX ZP.IDXL
            
            // Move to first argument (sibling of identifier)
            LDY #AST.iNext
            LDA [ZP.IDX], Y
            TAX
            INY
            LDA [ZP.IDX], Y
            STA ZP.IDXH
            STX ZP.IDXL
            
            // Should be a StringLit node
            LDY #AST.iNodeType
            LDA [ZP.IDX], Y
            CMP #AST.NodeType.StringLit
            if (NZ) 
            {
                LDA # Token.StringLiteral
                Errors.Expected();
                break;
            }
            
            // Get string's offset (stored during emitStrings)
            LDY #AST.iOffset
            LDA [ZP.IDX], Y
            STA ZP.ACCL
            INY
            LDA [ZP.IDX], Y
            STA ZP.ACCH
            
            CodeGen.AddEntryPoint();
            
            // Generate: LDA #low(string)
            LDA # OpCode.LDA_IMM
            EmitByte();
            LDA ZP.ACCL
            EmitByte();
            
            // Generate: STA ZP.STRL
            LDA #(PrintfCallRun1 % 256)
            LDX #(PrintfCallRun1 / 256)
            Gen6502.EmitRun();
            LDA ZP.ACCH
            EmitByte();
            
            // Generate: STA ZP.STRH
            LDA # OpCode.STA_ZP
            EmitByte();
            LDA # ZP.STRH
            EmitByte();
            
            // Get pointer to actual string data in heap
            LDY #AST.iData
            LDA [ZP.IDX], Y
            STA libStrL
            INY
            LDA [ZP.IDX], Y
            STA libStrH
                        
            // Get first value argument (sibling of format string)
            LDY #AST.iNext
            LDA [ZP.IDX], Y
            STA libArgL
            INY
            LDA [ZP.IDX], Y
            STA libArgH
            
            // Walk format string at compile time
            LDY #0
            loop
            {
                LDA libStrL
                STA ZP.STRL
                LDA libStrH
                STA ZP.STRH
                
                // Start a literal run - emit runtime loop to print chars
                emitLiteralRun(); if (NC) { break; }
                
                // Check what stopped the run
                LDA [ZP.STR], Y
                if (Z) { SEC break; }  // End of string
                
                // Must be a % formatter
                INY  // Skip '%'
                LDA [ZP.STR], Y
                
                // Check for zero-padding prefix
                STZ libPadding  // Default: no padding
                
                LDA [ZP.STR], Y
                CMP #'0'
                if (Z)
                {
                    INY
                    LDA [ZP.STR], Y
                    
                    // Check if next char is a digit
                    Char.IsDigit();
                    if (C)
                    {
                        // Store padding width
                        SEC
                        SBC #'0'  // Convert ASCII to numeric
                        STA libPadding
                        INY  // Move to format character
                        LDA [ZP.STR], Y
                    }
                    else
                    {
                        // Just '0' without digit, back up
                        DEY
                        LDA [ZP.STR], Y
                    }
                }
                               
                CMP #'d'  // %d - int
                if (Z)
                {
                    PHY
                    emitIntFormatter();
                    PLY
                    if (NC) { break; }
                    INY
                    continue;
                }
                CMP #'x'  // %x - int
                if (Z)
                {
                    PHY
                    emitHexFormatter();
                    PLY
                    if (NC) { break; }
                    INY
                    continue;
                }
                CMP #'s'  // %s - char*
                if (Z)
                {
                    PHY
                    emitStringFormatter();
                    PLY
                    if (NC) { break; }
                    INY
                    continue;
                }
                CMP #'c'  // %c - character
                if (Z)
                {
                    PHY
                    emitCharFormatter();
                    PLY
                    if (NC) { break; }
                    INY
                    continue;
                }
                
                CMP #'l'  // %ld - long
                if (Z)
                {
                    INY
                    LDA [ZP.STR], Y
                    CMP #'d'
                    if (Z)
                    {
                        PHY
                        emitIntFormatter(); 
                        PLY
                        if (NC) { break; }  // Same as %d
                        INY
                        continue;
                    }
                    CMP #'x'  // %x - long
                    if (Z)
                    {
                        PHY
                        emitHexFormatter(); // same as %x
                        PLY
                        if (NC) { break; }
                        INY
                        continue;
                    }
                    DEY  // Not %ld
                }
                
                // Unknown formatter - treat % as error
                LDA # Error.UnsupportedFormatter
                Errors.ShowIDX();
                break;
            } // run loop
            if (NC) { break; }
            
            // TODO: "return" slot exists but is not set
            SEC  // Success
            break;
        } // single exit
    }
    
    const byte[] FOpenCallRun1 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,  // FOpenCall()
        OpCode.STA_ZP,
        ZP.STRL,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.STRH
    };
    
    FOpenCall()
    {
        // FILE* fopen(char* filename, char* mode)
        // Stack on entry: [return slots] [filename] [mode]
        // BIOS expects: ZP.STR = filename, ZP.NEXT = mode
        
        generateFirstArgExpression(); // filename
        if (NC) { return; }
        
        generateNextArgExpression(); // mode
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; } // mode
        VCode.PopTOP();  if (NC) { return; } // filename
        if (NC) { return; }
        
        LDA #(FOpenCallRun1 % 256)
        LDX #(FOpenCallRun1 / 256)
        Gen6502.EmitRun();
        
        // LDX #SysCall.FOpen
        LDA # SysCall.FOpen
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }
    
    FGetCCall()
    {
        // int fgetc(FILE* fp)
        // Stack on entry: [return slots] [FILE*]
        // BIOS expects: ZP.NEXT = FILE*
        
        generateFirstArgExpression();
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; }
        
        // LDX #SysCall.FGetC
        LDA # SysCall.FGetC
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }
    
    const byte[] FPutCCallRun1 = {
        4,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,  // FPutCCall()
        OpCode.STA_ZP,
        ZP.ACCL
    };
    
    FPutCCall()
    {
        // int fputc(char c, FILE* fp)
        
        generateFirstArgExpression(); // char
        if (NC) { return; }
        
        generateNextArgExpression();  // FILE*
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; } // FILE*
        VCode.PopTOP();  if (NC) { return; } // char
        LDA #(FPutCCallRun1 % 256)
        LDX #(FPutCCallRun1 / 256)
        Gen6502.EmitRun();
        
        // LDX #SysCall.FPutC
        LDA # SysCall.FPutC
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }
    
    const byte[] FReadCallRun1 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,  // FReadCall()
        OpCode.STA_ZP,
        ZP.ACCL,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.ACCH
    };
    const byte[] FReadCallRun2 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,  // FReadCall()
        OpCode.STA_ZP,
        ZP.IDYL,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.IDYH
    };
    const byte[] FReadCallRun3 = {
        8,  // length
        OpCode.LDA_ZP,
        ZP.TOP0,  // FReadCall()
        OpCode.STA_ZP,
        ZP.IDXL,
        OpCode.LDA_ZP,
        ZP.TOP1,
        OpCode.STA_ZP,
        ZP.IDXH
    };
    
    FReadCall()
    {
        
        generateFirstArgExpression(); // buffer
        if (NC) { return; }
        
        generateNextArgExpression();  // size of each element
        if (NC) { return; }
        
        generateNextArgExpression();  // number of elements
        if (NC) { return; }
        
        generateNextArgExpression();  // FILE*
        if (NC) { return; }
        
        // FILE* -> NEXT
        VCode.PopNEXT(); if (NC) { return; }
        
        // number of elements -> ACC
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun1 % 256)
        LDX #(FReadCallRun1 / 256)
        Gen6502.EmitRun();
        
        // size of each element -> IDY
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun2 % 256)
        LDX #(FReadCallRun2 / 256)
        Gen6502.EmitRun();
             
        // buffer -> IDX
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun3 % 256)
        LDX #(FReadCallRun3 / 256)
        Gen6502.EmitRun();
        
                
        // LDX #SysCall.FRead
        LDA # SysCall.FRead
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }
    
    FWriteCall()
    {
        
        generateFirstArgExpression(); // buffer
        if (NC) { return; }
        
        generateNextArgExpression();  // size of each element
        if (NC) { return; }
        
        generateNextArgExpression();  // number of elements
        if (NC) { return; }
        
        generateNextArgExpression();  // FILE*
        if (NC) { return; }
        
        // FILE* -> NEXT
        VCode.PopNEXT(); if (NC) { return; }
        
        // number of elements -> ACC
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun1 % 256)
        LDX #(FReadCallRun1 / 256)
        Gen6502.EmitRun();
        
        // size of each element -> IDY
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun2 % 256)
        LDX #(FReadCallRun2 / 256)
        Gen6502.EmitRun();
             
        // buffer -> IDX
        VCode.PopTOP(); if (NC) { return; }
        LDA #(FReadCallRun3 % 256)
        LDX #(FReadCallRun3 / 256)
        Gen6502.EmitRun();
        
                
        // LDX #SysCall.FWrite
        LDA # SysCall.FWrite
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }
    
    FCloseCall()
    {
        // int fclose(FILE* fp)
        // Stack on entry: [return slots] [FILE*]
        // BIOS expects: ZP.NEXT = FILE*
        
        generateFirstArgExpression();
        if (NC) { return; }
        
        VCode.PopNEXT(); if (NC) { return; }
        
        // LDX #SysCall.FClose
        LDA # SysCall.FClose
        EmitSysCall();
        if (NC) { return; }
        
        // replace the slot reserved for "return"
        VCode.Discard(); if (NC) { return; }
        // Result is in TOP, push it
        VCode.PushTOP();
    }  
}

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
    
    // The OLED driver's entries, in the order of its jump table (Oled.asm)
    enum OledFunction
    {
        Begin = 0,
        Clear = 1,
        Show  = 2,
        Pixel = 3,
        Rect  = 4,
        Char  = 5,
        Text  = 6,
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
    
    // Library function names: the name, 0, its ID; an empty name ends the table
    const byte[] systemFunctions = {
        'p', 'r', 'i', 'n', 't', 'f', 0, BIOSInterface.SysCall.PrintString,
        'm', 'i', 'l', 'l', 'i', 's', 0, BIOSInterface.SysCall.TimeMillis,
        's', 'e', 'c', 'o', 'n', 'd', 's', 0, BIOSInterface.SysCall.TimeSeconds,
        'p', 'u', 't', 'c', 'h', 'a', 'r', 0, BIOSInterface.SysCall.PrintChar,
        'g', 'e', 't', 'c', 'h', 0, BIOSInterface.SysCall.SerialWaitForChar,
        'k', 'b', 'h', 'i', 't', 0, BIOSInterface.SysCall.SerialIsAvailable,
        'm', 'a', 'l', 'l', 'o', 'c', 0, BIOSInterface.SysCall.MemAllocate,
        'f', 'r', 'e', 'e', 0, BIOSInterface.SysCall.MemFree,
        'p', 'i', 'n', 'M', 'o', 'd', 'e', 0, BIOSInterface.SysCall.PinMode,
        'd', 'i', 'g', 'i', 't', 'a', 'l', 'W', 'r', 'i', 't', 'e', 0, BIOSInterface.SysCall.PinWrite,
        'd', 'e', 'l', 'a', 'y', 0, BIOSInterface.SysCall.TimeDelay,
        0
    };
    const byte[] fileFunctions = {
        'f', 'o', 'p', 'e', 'n', 0, FileFunction.FOpen,
        'f', 'c', 'l', 'o', 's', 'e', 0, FileFunction.FClose,
        'f', 'g', 'e', 't', 'c', 0, FileFunction.FGetC,
        'f', 'p', 'u', 't', 'c', 0, FileFunction.FPutC,
        'f', 'r', 'e', 'a', 'd', 0, FileFunction.FRead,
        'f', 'w', 'r', 'i', 't', 'e', 0, FileFunction.FWrite,
        0
    };
    
    // Check if a function name corresponds to a system function
    // Input: ZP.STR = function name to check
    // Output: A = syscall number if system function
    //         C set if system function, clear if user function
    // Munts: Y, IDY
    IsSystemFunction()
    {
        LDA #(systemFunctions % 256)
        STA ZP.IDYL
        LDA #(systemFunctions / 256)
        STA ZP.IDYH
        lookupName();
    }
    
    // The OLED functions: the ID is the driver's entry (Oled.asm: 0x0B06 + 3 * ID)
    const byte[] oledFunctions = {
        'o', 'l', 'e', 'd', 'B', 'e', 'g', 'i', 'n', 0, OledFunction.Begin,
        'o', 'l', 'e', 'd', 'C', 'l', 'e', 'a', 'r', 0, OledFunction.Clear,
        'o', 'l', 'e', 'd', 'S', 'h', 'o', 'w', 0, OledFunction.Show,
        'o', 'l', 'e', 'd', 'P', 'i', 'x', 'e', 'l', 0, OledFunction.Pixel,
        'o', 'l', 'e', 'd', 'R', 'e', 'c', 't', 0, OledFunction.Rect,
        'o', 'l', 'e', 'd', 'C', 'h', 'a', 'r', 0, OledFunction.Char,
        'o', 'l', 'e', 'd', 'T', 'e', 'x', 't', 0, OledFunction.Text,
        0
    };
    
    // Check if a function name is an OLED function
    // Input: ZP.STR = function name to check
    // Output: A = OledFunction if it is (C set), C clear if not
    // Munts: Y, IDY
    IsOledFunction()
    {
        LDA #(oledFunctions % 256)
        STA ZP.IDYL
        LDA #(oledFunctions / 256)
        STA ZP.IDYH
        lookupName();
    }
    
    // Check if a function name is a file function
    // Input: ZP.STR = function name to check
    // Output: A = FileFunction enum value if file function
    //         C set if file function, clear if not
    // Munts: Y, IDY
    IsFileFunction()
    {
        LDA #(fileFunctions % 256)
        STA ZP.IDYL
        LDA #(fileFunctions / 256)
        STA ZP.IDYH
        lookupName();
    }
    
    // Look a name up in a table of names (see systemFunctions)
    // Input: ZP.STR = name, ZP.IDY = table
    // Output: C set and A = the name's ID if found, C clear if not
    // Munts: Y, IDY
    lookupName()
    {
        loop
        {
            LDA [ZP.IDY]
            if (Z) { CLC return; }   // end of the table
            
            LDY #0
            loop
            {
                LDA [ZP.IDY], Y
                CMP [ZP.STR], Y
                if (NZ) { break; }
                INY
                CMP #0
                if (Z)
                {
                    LDA [ZP.IDY], Y  // the ID
                    SEC
                    return;
                }
            }
            // skip the rest of the name, its 0 and its ID
            loop
            {
                LDA [ZP.IDY], Y
                INY
                CMP #0
                if (Z) { break; }
            }
            INY
            TYA
            CLC
            ADC ZP.IDYL
            STA ZP.IDYL
            if (C) { INC ZP.IDYH }
        }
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
        AST.FollowIDX();
        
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
    
    
    
    
    const byte[] PinCallRun1 = {
        4,  // length
        OpCode.LDA_ZP,
        ZP.NEXT0,  // A = pin
        OpCode.LDY_ZP,
        ZP.TOP0    // Y = mode or value
    };
    
    // Generate code for pinMode(pin, mode) and digitalWrite(pin, value)
    // Input: A = BIOSInterface.SysCall.PinMode or PinWrite
    // Stack out: nothing (void function)
    PinCall()
    {
        PHA
        loop
        {
            generateFirstArgExpression(); // pin
            if (NC) { break; }
            generateNextArgExpression();  // mode or value
            if (NC) { break; }
            VCode.PopTOP();  if (NC) { break; } // mode or value
            VCode.PopNEXT(); if (NC) { break; } // pin
            LDA #(PinCallRun1 % 256)
            LDX #(PinCallRun1 / 256)
            Gen6502.EmitRun();
            PLA
            EmitSysCall();
            // "return" slot exists but is not set
            return;
        }
        PLA
        CLC
    }
    
    // Generate code for delay(ms)
    // Stack out: nothing (void function)
    DelayCall()
    {
        generateFirstArgExpression(); // milliseconds
        if (NC) { return; }
        VCode.PopTOP(); if (NC) { return; }
        LDA # BIOSInterface.SysCall.TimeDelay
        EmitSysCall();
        // "return" slot exists but is not set
    }
    
    // Emit: pop an argument and keep its low 16 bits in zero page A, A+1
    popArgTo()
    {
        PHA
        VCode.PopTOP(); if (NC) { PLA return; }
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP0
        EmitByte();
        LDA # OpCode.STA_ZP
        EmitByte();
        PLA
        PHA
        EmitByte();
        LDA # OpCode.LDA_ZP
        EmitByte();
        LDA # ZP.TOP1
        EmitByte();
        LDA # OpCode.STA_ZP
        EmitByte();
        PLA
        INC A
        EmitByte();
    }
    
    // Generate code for the OLED functions (Oled.asm has what each takes in zero page):
    //     int oledBegin(), oledClear(), oledShow(), oledPixel(x, y, on),
    //     oledRect(x, y, w, h, on), oledChar(x, y, c), oledText(x, y, s)
    // Input: A = OledFunction
    OledCall()
    {
        PHA
        loop
        {
            CMP # OledFunction.Pixel
            if (C) // the ones with arguments: x and y first
            {
                generateFirstArgExpression(); // x
                if (NC) { break; }
                generateNextArgExpression();  // y
                if (NC) { break; }
                PLA
                PHA
                switch (A)
                {
                    case OledFunction.Pixel:
                    {
                        generateNextArgExpression(); // on
                        if (NC) { break; }
                        LDA # ZP.M8
                        popArgTo(); if (NC) { break; }
                    }
                    case OledFunction.Rect:
                    {
                        generateNextArgExpression(); // w
                        if (NC) { break; }
                        generateNextArgExpression(); // h
                        if (NC) { break; }
                        generateNextArgExpression(); // on
                        if (NC) { break; }
                        LDA # ZP.M8
                        popArgTo(); if (NC) { break; }
                        LDA # ZP.M6
                        popArgTo(); if (NC) { break; }
                        LDA # ZP.M4
                        popArgTo(); if (NC) { break; }
                    }
                    case OledFunction.Char:
                    {
                        generateNextArgExpression(); // c
                        if (NC) { break; }
                        LDA # ZP.M9
                        popArgTo(); if (NC) { break; }
                    }
                    default: // Text
                    {
                        generateNextArgExpression(); // s
                        if (NC) { break; }
                        LDA # ZP.STRL
                        popArgTo(); if (NC) { break; }
                    }
                }
                if (NC) { break; }
                LDA # ZP.M2
                popArgTo(); if (NC) { break; } // y
                LDA # ZP.M0
                popArgTo(); if (NC) { break; } // x
                PLA
                PHA
                CMP # OledFunction.Char
                if (Z)
                {
                    LDA # OpCode.LDA_ZP
                    EmitByte();
                    LDA # ZP.M9
                    EmitByte();
                }
            }
            
            // JSR 0x0B06 + 3 * ID
            LDA # OpCode.JSR
            EmitByte();
            PLA
            PHA
            STA ZP.TEMP
            ASL A
            CLC
            ADC ZP.TEMP
            ADC #0x06
            Gen6502.emitByte();
            LDA #0x0B
            Gen6502.emitByte();
            
            PLA
            PHA
            CMP # OledFunction.Begin
            if (Z)
            {
                // A = 1 if the OLED answered, 0 if not: the return value
                LDA #(GetChCallRun1 % 256)
                LDX #(GetChCallRun1 / 256)
                Gen6502.EmitRun();
                VCode.Discard(); if (NC) { break; }
                VCode.PushNEXT(); if (NC) { break; }
            }
            // the others: "return" slot exists but is not set
            SEC
            break;
        }
        PLA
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
            AST.FollowIDX();
            
            // Move to first argument (sibling of identifier)
            LDY #AST.iNext
            AST.FollowIDX();
            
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

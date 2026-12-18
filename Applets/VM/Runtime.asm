unit Runtime
{
    uses "OpCodes"
    
    const byte runtimeSlots = 0x60; // 0x60..0x6F
    
    // same slot as programMemory : read-only!
    const byte functionTable    = runtimeSlots+0;
    const byte functionTableL   = runtimeSlots+0;
    const uint functionTableH   = runtimeSlots+1;
    
    const byte currentTask      = runtimeSlots+2;  // the running task's slot (0, 8 ... 56) in taskSlots
    const byte BP               = runtimeSlots+3;
    
    const byte globals          = runtimeSlots+4;
    const byte globalsL         = runtimeSlots+4;
    const byte globalsH         = runtimeSlots+5;
    
    const byte constants        = runtimeSlots+6;
    const byte constantsL       = runtimeSlots+6;
    const byte constantsH       = runtimeSlots+7;
    
    const byte codePage         = runtimeSlots+8;
    const byte codePageL        = runtimeSlots+8;
    const byte codePageH        = runtimeSlots+9;
    
    const byte operand          = runtimeSlots+10;
    const byte operandL         = runtimeSlots+10;
    const byte operandH         = runtimeSlots+11;
    
    const byte currentSP        = operand;
    
    const byte vmFlags          = runtimeSlots+12;
    // Bit 6 - BIOS call Z return
    // Bit 7 - BIOS call C return
    
    const byte stackStore       = runtimeSlots+13;
    const byte yStore           = runtimeSlots+14;
    const byte aStore           = runtimeSlots+15;
    
    const OpCode[] opCodeJumps;
    
    // Tasks: 8 slots of 8 bytes: state, Y, the function's page (2), then the wake time (TICK0-1)
    // or the pin and its level. Slot 0 is .MAIN's.
    enum TaskState
    {
        Free  = 0,
        Ready = 1,
        Time  = 2,
        Key   = 3,
        Pin   = 4,
    }
    const byte taskSize  = 8;
    const byte taskCount = 8;
    const uint taskEnd   = taskSlots + 6;   // slot 0's spare byte: one past the last slot used
    const byte[] taskSlots = {
        0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0
    };
    const string msgTaskStack = "A task paused with the stack in use\n";

#ifdef DEMAND
    // A program too big for memory (vmd: Loader.demand): its functions are read from the file when called,
    // one a page, into a cache of slots. Slot n starts at page CacheFirst + n, + 2; owners[n] is the ID
    // of the function in it (0: none; bit 0 set: pinned, .MAIN's or a task's, never reused).
    // SizesH and OffsetsH are pages of two bytes for each ID: its size and where it is in the file.
    const byte MaxSlots = 64;
    // A string's address (PUSHF) must stay good after its page is reused, so PUSHFD keeps a copy
    // of each string once, in a list (the newest first) of blocks: next, ID, offset, characters.
    const byte[] demand = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const uint CacheFirst = demand + 0;
    const uint SlotCount  = demand + 1;
    const uint victim     = demand + 2;
    const uint SizesH     = demand + 3;
    const uint OffsetsH   = demand + 4;
    const uint NameH      = demand + 5;
    const uint NameL      = demand + 6;
    const uint StringsL   = demand + 7;   // the first string kept (0: none)
    const uint StringsH   = demand + 8;
    const uint StringID   = demand + 9;   // the string looked for: its function's ID and offset
    const uint StringAt   = demand + 10;
    const byte[] owners = {
        0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0,  0, 0, 0, 0, 0, 0, 0, 0
    };
    const string msgReadError = "Cannot read the program\n";

    // The program is read when called: CALL, RET and START become CALLD, RETD and STARTD, which
    // keep a function's ID on the stack (not its page, which may be reused) and read it if it
    // is not in the cache. A program that fits never comes here, so it runs as fast as ever.
    Demand()
    {
        STZ codePageH                 // no function is running yet
        LDA #2                        // .MAIN (task 0): read now, and pinned
        Fetch();
        if (NC) { return; }
        LDA owners
        ORA #1
        STA owners
        LDA opCodeJumps + OpCode.CALLD
        STA opCodeJumps + OpCode.CALL
        LDA opCodeJumps + OpCode.CALLD + 1
        STA opCodeJumps + OpCode.CALL + 1
        LDA opCodeJumps + OpCode.RETD
        STA opCodeJumps + OpCode.RET
        LDA opCodeJumps + OpCode.RETD + 1
        STA opCodeJumps + OpCode.RET + 1
        LDA opCodeJumps + OpCode.STARTD
        STA opCodeJumps + OpCode.START
        LDA opCodeJumps + OpCode.STARTD + 1
        STA opCodeJumps + OpCode.START + 1
        LDA opCodeJumps + OpCode.PUSHFD
        STA opCodeJumps + OpCode.PUSHF
        LDA opCodeJumps + OpCode.PUSHFD + 1
        STA opCodeJumps + OpCode.PUSHF + 1
        SEC
    }

    // A new copy of the string at StringAt in the running function's page, put first in the
    // list: operand = its block. The BIOS's parameters (ACC to STR) are kept for the program.
    // C clear if there was no room (LastError says so).
    keepString()
    {
        LDX #(ZP.STRH - ZP.ACCL)
        loop
        {
            LDA ZP.ACCL, X
            PHA
            DEX
            if (MI) { break; }
        }
        CLC                           // IDY: the string in the page
        LDA codePageL
        ADC StringAt
        STA ZP.IDYL
        LDA codePageH
        ADC #0
        STA ZP.IDYH
        LDY #0
        loop
        {
            LDA [ZP.IDY], Y
            if (Z) { break; }
            INY
        }
        TYA                           // its length + 0 + next, ID, offset
        CLC
        ADC #5
        STA ZP.ACCL
        LDA #0
        ADC #0
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (C)
        {
            LDA ZP.IDXL
            STA operandL
            LDA ZP.IDXH
            STA operandH
            LDY #0
            LDA StringsL
            STA [operand], Y
            INY
            LDA StringsH
            STA [operand], Y
            INY
            LDA StringID
            STA [operand], Y
            INY
            LDA StringAt
            STA [operand], Y
            LDA operandL
            STA StringsL
            LDA operandH
            STA StringsH
            CLC                       // IDX: where the characters go
            LDA ZP.IDXL
            ADC #4
            STA ZP.IDXL
            if (C) { INC ZP.IDXH }
            LDY #0
            loop
            {
                LDA [ZP.IDY], Y
                STA [ZP.IDX], Y
                if (Z) { break; }
                INY
            }
            SEC
        }
        PHP
        PLA
        STA StringID                  // the flags (C) while the registers come back
        LDX #0
        loop
        {
            PLA
            STA ZP.ACCL, X
            INX
            CPX #(ZP.STRH - ZP.ACCL + 1)
            if (Z) { break; }
        }
        LDA StringID
        PHA
        PLP
    }

    // A = a function's ID: A = its page, read from the file into a slot if it is not in one (the
    // next slot in turn that is not pinned or the running function's). The BIOS's parameters
    // (ACC to STR) are kept for the program. C clear if it could not be read (said). Uses X, Y,
    // operand.
    Fetch()
    {
        TAY
        INY
        LDA [functionTable], Y
        if (NZ) { SEC return; }       // there
        DEY
        STY operandL
        LDX #(ZP.STRH - ZP.ACCL)
        loop
        {
            LDA ZP.ACCL, X
            PHA
            DEX
            if (MI) { break; }
        }
        SEC                           // the running function's slot
        LDA codePageH
        SBC CacheFirst
        STA operandH
        LDX victim
        loop
        {
            INX
            CPX SlotCount
            if (C) { LDX #0 }
            CPX operandH
            if (Z) { continue; }
            LDA owners, X
            LSR A
            if (C) { continue; }      // pinned
            break;
        }
        STX victim
        LDA owners, X                 // the function there is not any more
        if (NZ)
        {
            TAY
            LDA #0
            STA [functionTable], Y
            INY
            STA [functionTable], Y
        }
        LDA operandL
        STA owners, X
        TXA
        CLC
        ADC CacheFirst
        STA operandH                  // its page
        LDY operandL
        LDA #2                        // a slot starts at its page + 2 (the cache block's size word
        STA [functionTable], Y        // is at the first page + 0)
        STA ZP.IDXL                   // FileReadAt: IDX the slot, STR the file, TOP where, ACC how much
        INY
        LDA operandH
        STA [functionTable], Y
        STA ZP.IDXH
        LDA NameL
        STA ZP.STRL
        LDA NameH
        STA ZP.STRH
        STZ ZP.IDYL
        LDA OffsetsH
        STA ZP.IDYH
        LDY operandL
        LDA [ZP.IDY], Y
        STA ZP.TOP0
        INY
        LDA [ZP.IDY], Y
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDA SizesH
        STA ZP.IDYH
        DEY
        LDA [ZP.IDY], Y
        STA ZP.ACCL
        INY
        LDA [ZP.IDY], Y
        STA ZP.ACCH
        LDA # FileType.Any
        File.ReadAt();
        LDA #0
        ROL A
        STA operandL                  // 1: read
        LSR A
        if (NC)
        {
            LDA #(msgReadError % 256)
            STA ZP.STRL
            LDA #(msgReadError / 256)
            STA ZP.STRH
            Print.String();
        }
        LDX #0
        loop
        {
            PLA
            STA ZP.ACCL, X
            INX
            CPX #(ZP.STRH - ZP.ACCL + 1)
            if (Z) { break; }
        }
        LDA operandL
        LSR A                         // C: read
        LDA operandH
    }
#endif

    const string msgBadOpCode    = "Bad OpCode: 0x";
    
    const string msgBadOpCodeAt  = " at 0x";
    
    const string debugHeader = "\n=== STACK DUMP ===\n";
    
    debugStack()
    {
        // Preserve all registers
        PHA
        PHX  
        PHY
        
        // Capture current stack pointer and adjust for call overhead
        TSX
        TXA
        CLC
        ADC #5              // Adjust for return address (2) + PHA/PHX/PHY (3)
        STA currentSP
        
        // Print header
        LDA #(debugHeader % 256)
        STA ZP.STRL
        LDA #(debugHeader / 256)
        STA ZP.STRH
        Print.String();
        
        // Start from BP+8 down to BP-8
        LDX BP
        INX INX INX INX INX INX INX INX  INX INX // BP+10
        
        LDY #21  // 21 bytes total (BP+10 to BP-10)
        loop
        {
            // Print address
            LDA #'0' PHX Print.Char(); PLX
            LDA #'1' PHX Print.Char(); PLX
            TXA
            PHX Print.Hex(); PLX
            LDA #':' PHX Print.Char(); PLX
            LDA #' ' PHX Print.Char(); PLX
            
            // Check if this is SP
            CPX currentSP
            if (Z)
            {
                LDA #' ' PHX Print.Char(); Print.Char(); Print.Char(); PLX
                LDA #'<' PHX Print.Char(); PLX
                LDA #'-' PHX Print.Char(); PLX
                LDA #'S' PHX Print.Char(); PLX
                LDA #'P' PHX Print.Char(); PLX
                
                // Check if this is BP
                CPX BP
                if (Z)
                {
                    LDA #'/' PHX Print.Char(); PLX
                    LDA #'B' PHX Print.Char(); PLX
                    LDA #'P' PHX Print.Char(); PLX
                }
                break;
            }
            
            // Print hex value
            LDA 0x0100, X
            PHX Print.Hex(); PLX
            
            // Check if this is BP
            CPX BP
            if (Z)
            {
                LDA #' ' PHX Print.Char(); PLX
                LDA #'<' PHX Print.Char(); PLX
                LDA #'-' PHX Print.Char(); PLX
                LDA #'B' PHX Print.Char(); PLX
                LDA #'P' PHX Print.Char(); PLX
            }
            
                      
            PHX Print.NewLine(); PLX
            
            DEX  // Move down stack
            DEY
            if (Z) { break; }
        }
        
        Print.NewLine();
        
        // Restore all registers
        PLY
        PLX
        PLA
    }
    
    
    Initialize()
    {
        STZ globalsL
        STZ constantsL
        STZ BP
        STZ vmFlags
        LDA functionTableH
        INC A
        STA globalsH
        INC A
        STA constantsH
        
        // the globals page starts at zero (vm allocates the program block without clearing it)
        LDA #0
        TAY
        loop
        {
            STA [globals], Y
            INY
            STA [globals], Y
            INY
            STA [globals], Y
            INY
            STA [globals], Y
            INY
            if (Z) { break; }
        }
        
        LDY #2 // slot of .MAIN in function table
        LDA [functionTable], Y
        STA codePageL
        INY
        LDA [functionTable], Y
        STA codePageH
        
        // the tasks: only .MAIN's, slot 0, ready
        LDX #(taskSize * taskCount - 1)
        loop
        {
            STZ taskSlots, X
            DEX
            if (MI) { break; }
        }
        STZ currentTask
        LDA # TaskState.Ready
        STA taskSlots
        LDA codePageL
        STA taskSlots + 2
        LDA codePageH
        STA taskSlots + 3
        LDA #taskSize
        STA taskEnd
        
        LDY #0 // PC
        
    }
    
    badOpCode()
    {
        PHX
        LDA #(msgBadOpCode % 256)
        STA ZP.STRL
        LDA #(msgBadOpCode / 256)
        STA ZP.STRH
        Print.String();
        PLX
        TXA
        PHX
        Print.Hex();
        
        LDA #(msgBadOpCodeAt % 256)
        STA ZP.STRL
        LDA #(msgBadOpCodeAt / 256)
        STA ZP.STRH
        Print.String();
        
        CLC
        LDA codePageL
        ADC PC
        STA ZP.ACCL
        LDA codePageH
        ADC # 0
        Print.Hex();
        LDA ZP.ACCL
        Print.Hex();
        
        PLX
    }
    
    // NEXT / TOP: the quotient in NEXT, the remainder in ACC (ZP words). operandH bit 1 set:
    // signed (truncated toward zero, the remainder has the sign of NEXT), else unsigned.
    // Uses A, X and Y (the caller keeps the VM's PC). By 0: the quotient is 0xFFFF.
    divideOperands()
    {
        LDA ZP.TOP0
        ORA ZP.TOP1
        if (Z)
        {
            LDA ZP.NEXT0      // by 0: the remainder is the dividend, the quotient 0xFFFF
            STA ZP.ACCL
            LDA ZP.NEXT1
            STA ZP.ACCH
            LDA #0xFF
            STA ZP.NEXT0
            STA ZP.NEXT1
            return;
        }
        LDA operandH
        AND #0b00000010
        if (NZ)
        {
            LDA ZP.NEXT1
            if (MI)
            {
                LDA operandH      // the remainder and the quotient are negative
                ORA #0b11000000
                STA operandH
                SEC               // NEXT = -NEXT
                LDA #0
                SBC ZP.NEXT0
                STA ZP.NEXT0
                LDA #0
                SBC ZP.NEXT1
                STA ZP.NEXT1
            }
            LDA ZP.TOP1
            if (MI)
            {
                LDA operandH      // the quotient's sign flips
                EOR #0b01000000
                STA operandH
                SEC               // TOP = -TOP
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
            }
        }

        divide16U();

        LDA operandH
        AND #0b01000000
        if (NZ)
        {
            SEC                   // quotient = -quotient
            LDA #0
            SBC ZP.NEXT0
            STA ZP.NEXT0
            LDA #0
            SBC ZP.NEXT1
            STA ZP.NEXT1
        }
        LDA operandH
        if (MI)
        {
            SEC                   // remainder = -remainder
            LDA #0
            SBC ZP.ACCL
            STA ZP.ACCL
            LDA #0
            SBC ZP.ACCH
            STA ZP.ACCH
        }
    }

    // NEXT = NEXT / TOP, ACC = the remainder, unsigned, TOP not 0 (cc's Div16U, CMath.asm):
    // shift and subtract, a pass for each quotient bit that can be set, the quotient shifted into
    // NEXT as the dividend shifts out. Uses A, X, Y.
    divide16U()
    {
        LDA ZP.TOP1
        if (NZ)
        {
            // a divisor of 256 or more: a quotient under 256, 8 passes with the remainder starting
            // as the dividend's high byte. While the remainder is under 128, a pass cannot reach the
            // divisor (the shift keeps it under 256): only the shift.
            LDA ZP.NEXT1
            STZ ZP.NEXT1
            STZ ZP.ACCH
            if (Z)
            {
                // a dividend under 256: the quotient is 0
                LDA ZP.NEXT0
                STA ZP.ACCL
                STZ ZP.NEXT0
                return;
            }
            LDX #8
            loop
            {
                CMP #0x80
                if (C) { break; }
                ASL ZP.NEXT0
                ROL A
                DEX
                if (Z) { break; }
            }
            STA ZP.ACCL
            CPX #0
            if (NZ)
            {
                loop
                {
                    ASL ZP.NEXT0
                    ROL ZP.ACCL
                    ROL ZP.ACCH
                    LDA ZP.ACCH
                    CMP ZP.TOP1
                    if (C)
                    {
                        // the high bytes do not rule it out
                        LDA ZP.ACCL
                        SBC ZP.TOP0             // (C set)
                        TAY
                        LDA ZP.ACCH
                        SBC ZP.TOP1
                        if (C)
                        {
                            STA ZP.ACCH
                            STY ZP.ACCL
                            INC ZP.NEXT0
                        }
                    }
                    DEX
                    if (Z) { break; }
                }
            }
            return;
        }
        // a divisor under 256: the high byte's passes if it is not under the divisor (else
        // it starts the remainder), then the low byte's, the remainder in A
        LDA ZP.NEXT1
        if (NZ)
        {
            CMP ZP.TOP0
            if (C)
            {
                LDA #0
                LDX #1
                dividePasses();
            }
            else
            {
                STZ ZP.NEXT1
            }
        }
        BIT ZP.TOP0
        if (MI)
        {
            LDX #0
            dividePasses();
            STA ZP.ACCL
            STZ ZP.ACCH
            return;
        }
        // a divisor under 128: the low byte's passes unrolled (see dividePasses)
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        ROL A
        CMP ZP.TOP0
        if (C) { SBC ZP.TOP0 }
        ROL ZP.NEXT0
        STA ZP.ACCL
        STZ ZP.ACCH
    }

    // NEXT's byte X = itself / TOP0 (a divisor under 256), with the remainder A (under TOP0)
    // coming in and going out: 8 passes, each quotient bit shifted in as a dividend bit shifts
    // out (the first shifts in C, which the last shifts out), the remainder 9 bits at most.
    // Uses Y.
    dividePasses()
    {
        LDY #8
        loop
        {
            ROL ZP.NEXT0, X
            ROL A
            if (C)
            {
                SBC ZP.TOP0             // (C set: no borrow in) 9 bits: past the divisor
                SEC                     // a quotient bit
            }
            else
            {
                CMP ZP.TOP0
                if (C) { SBC ZP.TOP0 }  // C stays set: a quotient bit
            }
            DEY
            if (Z) { break; }
        }
        ROL ZP.NEXT0, X
    }

    // TOP = NEXT * TOP, the low 16 bits (cc's Mul16U, CMath.asm). Two bytes: 8 x 8 bits,
    // unrolled; else the smaller one as the multiplier, so its loop runs once for each of that
    // one's bits. Uses A, X, Y and ACC.
    multiply16U()
    {
        LDA ZP.TOP1
        ORA ZP.NEXT1
        if (Z)
        {
            // 8 x 8 bits: the product's low byte shifted into TOP0 as its bits shift out
            LSR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }     // (A = 0)
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            if (C) { CLC ADC ZP.NEXT0 }
            ROR A
            ROR ZP.TOP0
            STA ZP.TOP1
            return;
        }
        LDA ZP.TOP1
        CMP ZP.NEXT1
        if (Z)
        {
            LDA ZP.TOP0
            CMP ZP.NEXT0
        }
        if (C)
        {
            // TOP >= NEXT: swap them
            LDX ZP.TOP0
            LDY ZP.TOP1
            LDA ZP.NEXT0
            STA ZP.TOP0
            LDA ZP.NEXT1
            STA ZP.TOP1
            STX ZP.NEXT0
            STY ZP.NEXT1
        }
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }       // no more bits
            LSR ZP.TOP1
            ROR ZP.TOP0
            if (C)
            {
                CLC
                LDA ZP.ACCL
                ADC ZP.NEXT0
                STA ZP.ACCL
                LDA ZP.ACCH
                ADC ZP.NEXT1
                STA ZP.ACCH
            }
            ASL ZP.NEXT0
            ROL ZP.NEXT1
        }
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
    }

    // The BIOS has no integer maths calls but LongPrint: SYSCALL with one of the other Long IDs
    // (0x34..0x4A) runs System/Long's native code here, so VM programs call them as before.
    const uint[] longCalls = {
        Long.Add, Long.Sub, Long.Mul, Long.Div, Long.Mod, Long.Print,   // 0x34
        Long.LT, Long.GT, Long.EQ, Long.NE, Long.LE, Long.GE            // 0x40
    };

    dispatchBIOS() noopt
    {
        CPX # SysCall.LongAdd
        if (C)
        {
            CPX # SysCall.PinMode       // the first ID after the Long calls
            if (NC)
            {
                TXA
                SEC
                SBC # SysCall.LongAdd
                TAX
                JMP [longCalls, X]
            }
        }
        JMP [ZP.BIOSDISPATCH]
    }

    
    
    
    
    
    
    
    
    Execute() noopt
    {
        TSX
        STX stackStore
        
        loop
        {
NOP:        // NOP must be first to get the ball rolling ..
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
// Stack Operations

PUSHA:
            LDA aStore       // aStore now has the value for SYSCALL
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

POPA:
            PLA              // Pop byte from stack
            STA aStore       // aStore now has the value for SYSCALL
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
POPY:
            PLA              // Pop byte from stack
            STA yStore       // yStore now has the value for SYSCALL
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]  
            
PUSHC:
            LDA #0               // Default to 0
#ifdef UNIVERSAL
            BIT vmFlags
            if (MI)              // If carry set from last BIOS call
            {
                LDA #1           // Change to 1
            }
#else
            if (BBS7, vmFlags)   // If carry set from last BIOS call
            {
                LDA #1           // Change to 1
            }
#endif            
            PHA                  // Push result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PUSHZ:
            LDA #0               // Default to 0
#ifdef UNIVERSAL
            BIT vmFlags
            if (V)               // If zero set from last BIOS call
            {
                LDA #1           // Change to 1
            }
#else            
            if (BBS6, vmFlags)   // If zero set from last BIOS call
            {
                LDA #1           // Change to 1
            }
#endif
            PHA                  // Push result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]                                                                         

PUSHW:                    
            LDA [codePage], Y
            INY
            PHA
            // fall through to PUSHB
PUSHB:                    
            LDA [codePage], Y
            INY
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHB0:
            LDA #0
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
PUSHW0:
            LDA #0
            PHA
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHB1:                    
            LDA #1
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PUSHW1:                    
            LDA #1
            PHA
            LDA #0
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

DUPB:
            TSX
            LDA 0x0101, X     
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

DUPW:                    
            TSX
              
            // Read the word from stack (without popping)
            // TOP: SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            LDA 0x0101, X     // Load TOP1 (MSB at SP+1)
            STA operand       // Save in temp
            LDA 0x0102, X     // Load TOP0 (LSB at SP+2)
            
            // Push the duplicate (LSB first, then MSB)
            PHA               // Push TOP0 (LSB)
            LDA operand       // Get TOP1 back
            PHA               // Push TOP1 (MSB)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            


DROPW:                        
            PLA
DROPB:                    
            PLA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
SWAPB:
            TSX               // Get stack pointer
            
            // Stack: SP+1=TOP, SP+2=NEXT
            LDA 0x0101, X     // Load TOP (at SP+1)
            STA operand       // Save in temp
            LDA 0x0102, X     // Load NEXT (at SP+2)
            STA 0x0101, X     // Store NEXT at TOP position
            LDA operand       // Get TOP back
            STA 0x0102, X     // Store TOP at NEXT position
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
                
SWAPW:                    
            TSX               // Get stack pointer to X
        
            // Swap TOP and NEXT
            // TOP: SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            
            // Swap the low bytes (TOP0 <-> NEXT0)
            LDA 0x0102, X     // Load TOP0 (LSB at SP+2)
            STA operand
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            STA 0x0102, X     // Store TOP0 to NEXT0 position
            LDA operand
            STA 0x0104, X     // Store NEXT0 to TOP0 position
            
            // Swap the high bytes (TOP1 <-> NEXT1)
            LDA 0x0101, X     // Load TOP1 (MSB at SP+1)
            STA operand
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            STA 0x0101, X     // Store TOP1 to NEXT1 position
            LDA operand
            STA 0x0103, X     // Store NEXT1 to TOP1 position
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
OVERW:
            TSX               // Get stack pointer
            
            // Duplicate second word on stack
            // Stack: TOP(SP+1,SP+2), NEXT(SP+3,SP+4)
            // Result: TOP, NEXT, NEXT (duplicate NEXT)
            
            LDA 0x0103, X     // Load NEXT MSB (SP+3)
            PHA               // Push duplicate
            LDA 0x0104, X     // Load NEXT LSB (SP+4)  
            PHA               // Push duplicate
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
ROTB:
            TSX               // Get stack pointer
            
            // Rotate top 3 bytes: A B C -> C A B
            // Stack positions: A(SP+1), B(SP+2), C(SP+3)
            
            // Save C
            LDA 0x0103, X     // C
            STA operand
            
            // Move B to C position
            LDA 0x0102, X     // B
            STA 0x0103, X
            
            // Move A to B position
            LDA 0x0101, X     // A
            STA 0x0102, X
            
            // Move saved C to A position
            LDA operand       // C
            STA 0x0101, X
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
ROTW:
            TSX               // Get stack pointer
            
            // Rotate top 3 words: A B C -> C A B
            // Stack positions: A(SP+1,SP+2), B(SP+3,SP+4), C(SP+5,SP+6)
            
            // Save C
            LDA 0x0105, X     // C MSB
            STA ZP.TOP0
            LDA 0x0106, X     // C LSB
            STA ZP.TOP1
            
            // Move B to C position
            LDA 0x0103, X     // B MSB
            STA 0x0105, X
            LDA 0x0104, X     // B LSB
            STA 0x0106, X
            
            // Move A to B position
            LDA 0x0101, X     // A MSB
            STA 0x0103, X
            LDA 0x0102, X     // A LSB
            STA 0x0104, X
            
            // Move saved C to A position
            LDA ZP.TOP0       // C MSB
            STA 0x0101, X
            LDA ZP.TOP1       // C LSB
            STA 0x0102, X
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PICKW:
            // Get byte operand (index)
            LDA [codePage], Y
            INY
            
            // Index * 2 (words are 2 bytes)
            ASL A
            
            // Calculate stack address
            TSX               // X = SP
            PHA               // Save doubled index
            STX operandL      // operandL = SP
            
            // Calculate final address
            CLC
            PLA               // doubled index
            ADC operandL      // X = SP + (N*2)
            TAX
            
            // Read word at calculated position
            LDA 0x0102, X     // LSB at SP+2+(N*2)
            PHA
            LDA 0x0101, X     // MSB at SP+1+(N*2)
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
ADDW:                    
            TSX               // Get stack pointer to X
            
            // Add low bytes with carry propagation
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            CLC               // Clear carry for addition
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            ADC 0x0102, X     // Add TOP0 (LSB at SP+2)
            STA 0x0104, X     // Store result to NEXT0
            
            // Add high bytes with carry
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            ADC 0x0101, X     // Add TOP1 (MSB at SP+1) with carry
            STA 0x0103, X     // Store result to NEXT1
            
            INX INX TXS       // Remove TOP from stack
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
SUBW:                    
            TSX               // Get stack pointer to X
            
            // Add low bytes with carry propagation
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            SEC               // Set carry for subtraction
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            SBC 0x0102, X     // Subtract TOP0 (LSB at SP+2)
            STA 0x0104, X     // Store result to NEXT0
            
            // Add high bytes with carry
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            SBC 0x0101, X     // Subtract TOP1 (MSB at SP+1) with carry
            STA 0x0103, X     // Store result to NEXT1
            
            INX INX TXS       // Remove TOP from stack
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]  
            
MULI:
            // NEXT * TOP, signed: the product of the sizes, negated if the signs differ (the
            // low 16 bits, as MULW gives, but a small negative number is a small multiplier)
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
multiplyByTop:
            PLA
            STA ZP.NEXT1
            PLA
            STA ZP.NEXT0
            STZ operandH      // bit 7: negate the product
            LDA ZP.NEXT1
            if (MI)
            {
                SEC           // NEXT = -NEXT
                LDA #0
                SBC ZP.NEXT0
                STA ZP.NEXT0
                LDA #0
                SBC ZP.NEXT1
                STA ZP.NEXT1
                LDA #0b10000000
                STA operandH
            }
            LDA ZP.TOP1
            if (MI)
            {
                SEC           // TOP = -TOP
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
                LDA operandH
                EOR #0b10000000
                STA operandH
            }
            BRA multiply
MULIB:
            // NEXT * the byte operand (0-255), signed: pop 2, push 2 (PUSHW n, MULI in one)
            LDA [codePage], Y
            INY
            STA ZP.TOP0
            STZ ZP.TOP1
            BRA multiplyByTop
            
DIVIB:
            // NEXT / the byte operand (1-255), signed, truncated toward zero: pop 2, push 2
            // (PUSHW n, DIVI in one)
            LDA [codePage], Y
            INY
            STA ZP.TOP0
            STZ ZP.TOP1
            LDA #0b00000010   // bit 1: signed
            STA operandH
            BRA divideByTop

MULW:
            // NEXT * TOP (low 16 bits): pop 4, push 2
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            PLA
            STA ZP.NEXT1
            PLA
            STA ZP.NEXT0
            STZ operandH
multiply:
            PHY
            multiply16U();    // TOP = NEXT * TOP
            PLY
            LDA operandH
            if (MI)
            {
                SEC           // product = -product
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
            }
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
            // The divisions. operandH: bit 0 set = push the remainder (else the quotient),
            // bit 6 = the quotient is negative, bit 7 = the remainder (the dividend) is negative.
DIVW:
            // NEXT / TOP, unsigned: pop 4, push 2
            STZ operandH
            BRA divide
MODW:
            // NEXT % TOP, unsigned: pop 4, push 2
            LDA #0b00000001
            STA operandH
            BRA divide
DIVI:
            // NEXT / TOP, signed, truncated toward zero: pop 4, push 2
            LDA #0b00000010   // bit 1: signed
            STA operandH
            BRA divide
MODI:
            // NEXT % TOP, signed, with the sign of NEXT: pop 4, push 2
            LDA #0b00000011
            STA operandH
divide:
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
divideByTop:
            PLA
            STA ZP.NEXT1
            PLA
            STA ZP.NEXT0
            PHY
            divideOperands();
            PLY
            
            LDA operandH
            AND #0b00000001
            if (Z)
            {
                LDA ZP.NEXT0  // the quotient
                PHA
                LDA ZP.NEXT1
                PHA
            }
            else
            {
                LDA ZP.ACCL   // the remainder
                PHA
                LDA ZP.ACCH
                PHA
            }
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
XORB:                    
            TSX               // Get stack pointer to X
            
            // Bitwise XOR two bytes
            // TOP:  SP+1 (single byte)
            // NEXT: SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT (at SP+2)
            EOR 0x0101, X     // XOR with TOP (at SP+1)
            STA 0x0102, X     // Store result to NEXT position
            
            INX TXS           // Remove TOP from stack (1 byte)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
SHLW:
            LDA [codePage], Y // Get shift count
            INY
            STA operand       // Save count
            
            if (NZ)           // If count > 0
            {
                TSX           // NOW get stack pointer
                loop
                {
                    ASL 0x0102, X // Shift LSB left
                    ROL 0x0101, X // Rotate MSB left (with carry from LSB)
                    DEC operand
                    if (Z) { break; }
                }
            }
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

SHRW:
            LDA [codePage], Y // Get shift count
            INY
            STA operand       // Save count
            
            if (NZ)           // If count > 0
            {
                TSX           // NOW get stack pointer
                loop
                {
                    LSR 0x0101, X // Shift MSB right
                    ROR 0x0102, X // Rotate LSB right (with carry from MSB)
                    DEC operand
                    if (Z) { break; }
                }
            }
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
            
XORW:                    
            TSX               // Get stack pointer to X
            
            // Bitwise XOR two words
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            EOR 0x0102, X     // XOR with TOP0 (LSB at SP+2)
            STA 0x0104, X     // Store result to NEXT0
            
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            EOR 0x0101, X     // XOR with TOP1 (MSB at SP+1)
            STA 0x0103, X     // Store result to NEXT1
            
            INX INX TXS       // Remove TOP from stack
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X] 
            
ANDB:                    
            TSX               // Get stack pointer to X
            
            // Bitwise AND two bytes
            // TOP:  SP+1 (single byte)
            // NEXT: SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT (at SP+2)
            AND 0x0101, X     // AND with TOP (at SP+1)
            STA 0x0102, X     // Store result to NEXT position
            
            INX TXS           // Remove TOP from stack (1 byte)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

ANDW:                    
            TSX               // Get stack pointer to X
            
            // Bitwise AND two words
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            AND 0x0102, X     // AND with TOP0 (LSB at SP+2)
            STA 0x0104, X     // Store result to NEXT0
            
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            AND 0x0101, X     // AND with TOP1 (MSB at SP+1)
            STA 0x0103, X     // Store result to NEXT1
            
            INX INX TXS       // Remove TOP from stack
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
ORB:                    
            TSX               // Get stack pointer to X
            
            // Bitwise OR two bytes
            // TOP:  SP+1 (single byte)
            // NEXT: SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT (at SP+2)
            ORA 0x0101, X     // OR with TOP (at SP+1)
            STA 0x0102, X     // Store result to NEXT position
            
            INX TXS           // Remove TOP from stack (1 byte)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

ORW:                    
            TSX               // Get stack pointer to X
            
            // Bitwise OR two words
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            LDA 0x0104, X     // Load NEXT0 (LSB at SP+4)
            ORA 0x0102, X     // OR with TOP0 (LSB at SP+2)
            STA 0x0104, X     // Store result to NEXT0
            
            LDA 0x0103, X     // Load NEXT1 (MSB at SP+3)
            ORA 0x0101, X     // OR with TOP1 (MSB at SP+1)
            STA 0x0103, X     // Store result to NEXT1
            
            INX INX TXS       // Remove TOP from stack
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
NOTB:                    
            TSX               // Get stack pointer to X
            
            // Bitwise NOT on byte
            // TOP: SP+1 (single byte)
            LDA 0x0101, X     // Load TOP (at SP+1)
            EOR #0xFF         // XOR with 0xFF to flip all bits
            STA 0x0101, X     // Store result back
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
            
NOTW:
            TSX               // Get stack pointer
            
            // Bitwise NOT on word
            // TOP: SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            LDA 0x0101, X     // Load TOP1 (MSB)
            EOR #0xFF         // Flip all bits
            STA 0x0101, X     // Store back
            
            LDA 0x0102, X     // Load TOP0 (LSB)
            EOR #0xFF         // Flip all bits
            STA 0x0102, X     // Store back
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
ADDB:                    
            TSX               // Get stack pointer to X
            
            // Add two bytes
            // TOP:  SP+1 (single byte)
            // NEXT: SP+2 (single byte)
            CLC               // Clear carry for addition
            LDA 0x0102, X     // Load NEXT (at SP+2)
            ADC 0x0101, X     // Add TOP (at SP+1)
            STA 0x0102, X     // Store result to NEXT position
            
            INX TXS           // Remove TOP from stack (1 byte)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
SUBB:                    
            TSX               // Get stack pointer to X
            
            // Subtract two bytes (NEXT - TOP)
            // TOP:  SP+1 (single byte)
            // NEXT: SP+2 (single byte)
            SEC               // Set carry for subtraction
            LDA 0x0102, X     // Load NEXT (at SP+2)
            SBC 0x0101, X     // Subtract TOP (at SP+1)
            STA 0x0102, X     // Store result to NEXT position
            
            INX TXS           // Remove TOP from stack (1 byte)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]    
            
NEGW:                     
            TSX               // Get stack pointer to X
            
            // Negate 16-bit value (2's complement)
            // TOP: SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            SEC               // Set carry for subtraction
            LDA #0          
            SBC 0x0102, X     // 0 - TOP0 (LSB at SP+2)
            STA 0x0102, X     // Store result back
            
            LDA #0
            SBC 0x0101, X     // 0 - TOP1 (MSB at SP+1) with borrow
            STA 0x0101, X     // Store result back
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
NEGB:                    
            TSX               // Get stack pointer to X
            
            // Negate 8-bit value (2's complement)
            // TOP: SP+1 (single byte)
            SEC               // Set carry for subtraction
            LDA #0
            SBC 0x0101, X     // 0 - TOP (at SP+1)
            STA 0x0101, X     // Store result back
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
                   
                                                                                          
LEB:
            TSX               // Get stack pointer to X
            
            LDA #1            // Default to 1 (NEXT <= TOP)
            STA operand
                    
            // Compare NEXT <= TOP
            // TOP is at SP+1 (single byte)
            // NEXT is at SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT
            CMP 0x0101, X     // Compare with TOP
            if (NZ)           // If NEXT != TOP
            {
                if (C)        // If NEXT >= TOP (carry set)
                {
                    STZ operand   // NEXT > TOP, so not <=
                }
            }
            
            INX               // Adjust stack by 1
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

LTB:
            TSX               // Get stack pointer to X
            
            STZ operand       // Default to 0 (NEXT >= TOP)
                    
            // Compare NEXT < TOP
            // TOP is at SP+1 (single byte)
            // NEXT is at SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT
            CMP 0x0101, X     // Compare with TOP
            if (NC)           // If NEXT < TOP (carry clear)
            {
                INC operand   // Set to 1 (NEXT < TOP)
            }
            
            INX               // Adjust stack by 1
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]                                                                       
                      
LTI:
            // NEXT < TOP, signed: the sign bits flipped (in place), then as LTW
            TSX
            LDA 0x0101, X
            EOR #0x80
            STA 0x0101, X
            LDA 0x0103, X
            EOR #0x80
            STA 0x0103, X
            JMP LTW
            
LEI:
            // NEXT <= TOP, signed: the sign bits flipped (in place), then as LEW
            TSX
            LDA 0x0101, X
            EOR #0x80
            STA 0x0101, X
            LDA 0x0103, X
            EOR #0x80
            STA 0x0103, X
            JMP LEW
            
CHARW:
            // the char on top becomes an int: its high byte 0xFF if it is negative, else 0
            TSX
            LDA 0x0101, X
            ASL A
            LDA #0
            if (C) { LDA #0xFF }
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHF:
            // PUSHF offset: the running function's address + offset (a string after its code)
            CLC
            LDA [codePage], Y
            INY
            ADC codePageL
            PHA
            LDA codePageH
            ADC #0
            PHA

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

LEW:
            TSX               // Get stack pointer to X
            
            LDA #1 // NEXT <= TOP
            STA operand
                    
            // Compare NEXT <= TOP
            // TOP is at SP+1/SP+2 (top)
            // NEXT is at SP+3/SP+4
            // First compare high bytes
            LDA 0x0103, X     // Load NEXT1
            CMP 0x0101, X     // Compare with TOP1
            if (Z)            // If NEXT1 == TOP1
            {
                LDA 0x0104, X // Load NEXT0 Low
                CMP 0x0102, X // Compare with TOP0 Low
            }
            if (NZ) // NEXT != TOP
            {
                if (C)        // NEXT >= TOP?
                {
                    STZ operand   // NEXT > TOP
                }
            }
            INX               // Adjust stack by 3
            INX
            INX
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
LTW:
            TSX               // Get stack pointer to X
            
            STZ operand       // Default to 0 (NEXT >= TOP)
                    
            // Compare NEXT < TOP
            // TOP is at SP+1/SP+2 (top)
            // NEXT is at SP+3/SP+4
            // First compare high bytes
            LDA 0x0103, X     // Load NEXT1 (MSB)
            CMP 0x0101, X     // Compare with TOP1 (MSB)
            if (NC)           // If NEXT1 < TOP1 (carry clear)
            {
                INC operand   // Set to 1 (NEXT < TOP)
            }
            else
            {
                if (Z)        // If NEXT1 == TOP1
                {
                    LDA 0x0104, X     // Load NEXT0 (LSB)
                    CMP 0x0102, X     // Compare with TOP0 (LSB)
                    if (NC)           // If NEXT0 < TOP0
                    {
                        INC operand   // Set to 1 (NEXT < TOP)
                    }
                }
            }
            
            INX               // Adjust stack by 3
            INX
            INX
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
EQB:
            TSX               // Get stack pointer to X
            
            STZ operand       // Default to 0 (not equal)
                    
            // Compare NEXT == TOP
            // TOP is at SP+1 (single byte)
            // NEXT is at SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT
            CMP 0x0101, X     // Compare with TOP
            if (Z)            // If NEXT == TOP
            {
                INC operand   // Set to 1 (equal)
            }
            
            INX               // Adjust stack by 1
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

NEB:
            TSX               // Get stack pointer to X
            
            STZ operand       // Default to 0 (equal)       
                    
            // Compare NEXT != TOP
            // TOP is at SP+1 (single byte)
            // NEXT is at SP+2 (single byte)
            LDA 0x0102, X     // Load NEXT
            CMP 0x0101, X     // Compare with TOP
            if (NZ)           // If NEXT != TOP
            {
                INC operand   // Set to 1 (they're not equal)
            }
            
            INX               // Adjust stack by 1
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
                      
EQW:
            TSX               // Get stack pointer to X
            
            STZ operand       // Default to 0 (not equal)
                    
            // Compare NEXT == TOP
            // TOP is at SP+1/SP+2 (top)
            // NEXT is at SP+3/SP+4
            // First compare high bytes
            LDA 0x0103, X     // Load NEXT1 (MSB)
            CMP 0x0101, X     // Compare with TOP1 (MSB)
            if (Z)            // If NEXT1 == TOP1
            {
                LDA 0x0104, X // Load NEXT0 (LSB)
                CMP 0x0102, X // Compare with TOP0 (LSB)
                if (Z)        // If NEXT0 == TOP0
                {
                    INC operand   // Set to 1 (equal)
                }
            }
            
            INX               // Adjust stack by 3
            INX
            INX
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]  
            
NEW:
            TSX               // Get stack pointer to X
            
            LDA #1            // Default to 1 (not equal)
            STA operand       
                    
            // Compare NEXT != TOP
            // TOP is at SP+1/SP+2 (top)
            // NEXT is at SP+3/SP+4
            // First compare high bytes
            LDA 0x0103, X     // Load NEXT1 (MSB)
            CMP 0x0101, X     // Compare with TOP1 (MSB)
            if (Z)            // If NEXT1 == TOP1
            {
                LDA 0x0104, X // Load NEXT0 (LSB)
                CMP 0x0102, X // Compare with TOP0 (LSB)
                if (Z)        // If NEXT0 == TOP0
                {
                    STZ operand   // Set to 0 (they're equal)
                }
            }
            
            INX               // Adjust stack by 3
            INX
            INX
            TXS
            LDA operand
            STA 0x0101, X     // store the boolean result
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
STRC:
            // Stack: SP+1 index (byte), SP+2 address MSB, SP+3 address LSB
            // Push string[index]; Y (the PC) is kept
            TSX
            CLC
            LDA 0x0103, X     // address + index
            ADC 0x0101, X
            STA operandL
            LDA 0x0102, X
            ADC #0
            STA operandH
            LDA [operand]     // the character
            INX INX           // pop 3 bytes, push 1: it goes where the address LSB was
            TXS
            STA 0x0101, X

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

STRCMP:
            // Pop TOP and NEXT (string addresses); push 0xFF if NEXT < TOP, 0 if equal, 1 if
            // NEXT > TOP, comparing bytes as unsigned (the first 256 bytes at most)
            TSX
            LDA 0x0104, X     // NEXT LSB
            STA operandL
            LDA 0x0103, X     // NEXT MSB
            STA operandH
            LDA 0x0102, X     // TOP LSB
            STA ZP.TOP0
            LDA 0x0101, X     // TOP MSB
            STA ZP.TOP1
            INX INX INX       // pop 4 bytes, push 1: the result goes at 0x0101, X
            TXS
            PHY
            LDY #0
            loop
            {
                LDA [operand], Y
                CMP [ZP.TOP0], Y
                if (NZ) { break; }      // they differ: C tells which is larger
                CMP #0
                if (Z) { break; }       // both ended: equal
                INY
                if (Z) { break; }       // 256 equal bytes
            }
            if (Z)
            {
                LDA #0
            }
            else
            {
                if (C)
                {
                    LDA #1
                }
                else
                {
                    LDA #0xFF
                }
            }
            PLY
            STA 0x0101, X

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHD:
            LDA [codePage], Y // byte offset    
            INY
            CLC
            ADC constantsL
            PHA               // LSB
            LDA constantsH
            ADC #0            // MSB
            PHA  
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PUSHD2:                    
            LDA [codePage], Y // Low byte of word offset    
            INY
            CLC
            ADC constantsL
            PHA               // Push result LSB
            LDA [codePage], Y // High byte of word offset
            INY
            ADC constantsH    // Add with carry from low byte
            PHA               // Push result MSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
BLEWR:
            // Pop TOP and NEXT (words); branch backward if NEXT <= TOP (unsigned)
            // TOP:  SP+1=TOP1(MSB), SP+2=TOP0(LSB)
            // NEXT: SP+3=NEXT1(MSB), SP+4=NEXT0(LSB)
            TSX
            LDA 0x0102, X     // TOP - NEXT: C set if TOP >= NEXT
            CMP 0x0104, X
            LDA 0x0101, X
            SBC 0x0103, X
            INX INX INX INX TXS
            if (C)
            {
                TYA               // Branch backward by the offset
                SBC [codePage], Y // C is set
                TAY
            }
            INY

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

BGTWF:
            // Pop TOP and NEXT (words); branch forward if NEXT > TOP (unsigned)
            TSX
            LDA 0x0102, X     // TOP - NEXT: C clear if TOP < NEXT
            CMP 0x0104, X
            LDA 0x0101, X
            SBC 0x0103, X
            INX INX INX INX TXS
            if (NC)
            {
                TYA               // Branch forward by the offset
                ADC [codePage], Y // C is clear
                TAY
            }
            INY

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

BNZR:
            PLX                   // pop the boolean
            if (NZ)
            {
                SEC               // Branch backward by offset in A
                TYA
                SBC [codePage], Y // Subtract offset from PC
                TAY
            }
            INY
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
BNZF:
            PLA                   // Pop the boolean
            if (NZ)               // If not zero
            {
                CLC               // Clear carry for addition
                TYA               // Current PC to A
                ADC [codePage], Y // Add branch offset
                TAY               // New PC back to Y
            }
            INY                   // Skip offset byte (whether branching or not)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
BZR:       
            PLX                   // pop the boolean
            if (Z)
            {
                SEC               // Branch backward by offset in A
                TYA
                SBC [codePage], Y // Subtract offset from PC
                TAY
            }
            INY
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
BZF:
            PLA                   // Pop the boolean
            if (Z)                // If zero
            {
                CLC               // Clear carry for addition
                TYA               // Current PC to A
                ADC [codePage], Y // Add branch offset
                TAY               // New PC back to Y
            }
bzNext:
            INY                   // Skip offset byte (whether branching or not)
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
BRAF:
            CLC               // Clear carry for addition
            TYA               // Current PC to A
            ADC [codePage], Y // Add branch offset
            TAY               // New PC back to Y
            INY               // Skip offset byte
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]  
            
BRAR:
            SEC               // Set carry for subtraction
            TYA               // Current PC to A
            SBC [codePage], Y // Subtract branch offset
            TAY               // New PC back to Y
            INY               // Skip the offset byte
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHGB:
            LDA [codePage], Y // byte offset  
            INY
            STY operand       // Save Y
            TAY
            LDA [globals], Y  // Load byte from globals[offset]
            LDY operand       // Restore Y
            PHA               // Push it
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

POPGB:
            LDA [codePage], Y // byte offset  
            INY
            STY operand       // Save Y
            TAY
            PLA               // Pop byte from stack
            STA [globals], Y  // Store to globals[offset]
            LDY operand       // Restore Y
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHGW:
            LDA [codePage], Y // byte offset  
            INY
            STY operand       // Save Y
            TAY
            LDA [globals], Y  // Load LSB from globals[offset]
            PHA               // Push LSB
            INY
            LDA [globals], Y  // Load MSB from globals[offset+1]
            PHA               // Push MSB
            LDY operand       // Restore Y
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

POPGW:
            LDA [codePage], Y // byte offset  
            INY
            STY operand       // Save Y
            TAY
            INY               // Point to MSB position
            PLA               // Pop MSB
            STA [globals], Y  // Store MSB to globals[offset+1]
            DEY               // Back to LSB position
            PLA               // Pop LSB
            STA [globals], Y  // Store LSB to globals[offset]
            LDY operand       // Restore Y
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
                              
PUSHZB:
            LDA [codePage], Y // byte offset  
            INY
            TAX
            LDA 0x00, X       // Load byte from ZP[offset]
            PHA               // Push it
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]  

PUSHZW:                    
            LDA [codePage], Y // byte offset  
            INY
            TAX
            LDA 0x00, X 
            PHA               // LSB
            INX
            LDA 0x00, X 
            PHA               // MSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PUSHZQ:                    
            LDA [codePage], Y // byte offset  
            INY
            TAX
            LDA 0x00, X 
            PHA               // Push byte 0 (LSB)
            INX
            LDA 0x00, X 
            PHA               // Push byte 1
            INX               
            LDA 0x00, X 
            PHA               // Push byte 2
            INX
            LDA 0x00, X 
            PHA               // Push byte 3 (MSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
POPZB:
            LDA [codePage], Y // byte offset  
            INY
            TAX
            PLA               // Pop byte
            STA 0x00, X       // Store at ZP[offset]
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
POPZW:
            LDA [codePage], Y // byte offset  
            INY

            TAX
            INX
            PLA               // MSB
            STA 0x00, X 
            DEX
            PLA               // LSB
            STA 0x00, X 
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
POPZQ:
            LDA [codePage], Y // byte offset  
            INY
            
            TAX
            INX INX INX       // Start at byte 3 position
            PLA               // Pop byte 3 (MSB)
            STA 0x00, X 
            DEX
            PLA               // Pop byte 2
            STA 0x00, X 
            DEX
            PLA               // Pop byte 1
            STA 0x00, X 
            DEX
            PLA               // Pop byte 0 (LSB)
            STA 0x00, X  
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
          
ADDLW:
            // Pop a word and add it to the local word at BP+offset
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            PLA               // MSB
            STA operandH
            PLA               // LSB
            CLC
            ADC 0x0100, X
            STA 0x0100, X
            DEX               // BP + offset - 1 (MSB address)
            LDA operandH
            ADC 0x0100, X
            STA 0x0100, X

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

READBL:
            // Push the byte at the address held in the local word at BP+offset
            CLC
            LDA BP
            ADC [codePage], Y // offset
            INY
            TAX
            LDA 0x0100, X     // address LSB
            STA operandL
            DEX
            LDA 0x0100, X     // address MSB
            STA operandH
            LDA [operand]
            PHA

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

WRITEBL:
            // Write the immediate byte to the address held in the local word at BP+offset
            CLC
            LDA BP
            ADC [codePage], Y // offset
            INY
            TAX
            LDA 0x0100, X     // address LSB
            STA operandL
            DEX
            LDA 0x0100, X     // address MSB
            STA operandH
            LDA [codePage], Y // the byte
            INY
            STA [operand]

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

ADDLL:
            // local[dst] += local[src] (words); operands dst, src
            CLC
            LDA BP
            ADC [codePage], Y // dst
            INY
            STA operandL      // dst LSB slot
            CLC
            LDA BP
            ADC [codePage], Y // src
            INY
            TAX
            LDA 0x0100, X     // src LSB
            STA operandH
            DEX
            LDA 0x0100, X     // src MSB
            PHA
            LDX operandL
            CLC
            LDA 0x0100, X
            ADC operandH
            STA 0x0100, X
            DEX
            PLA               // keeps C
            ADC 0x0100, X
            STA 0x0100, X

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

BLELR:
            // Branch backward if local[a] <= local[b] (words, unsigned); operands a, b, offset
            CLC
            LDA BP
            ADC [codePage], Y // a
            INY
            TAX
            LDA 0x0100, X     // a LSB
            STA operandL
            DEX
            LDA 0x0100, X     // a MSB
            STA operandH
bleTail:
            // operand <= local[b]: branch back (NEXTLW and STEPLL come here with operand set)
            CLC
            LDA BP
            ADC [codePage], Y // b
            INY
            TAX
            LDA 0x0100, X     // b - a: C set if b >= a
            CMP operandL
            DEX
            LDA 0x0100, X
            SBC operandH
            if (C)
            {
                TYA               // Branch backward by the offset
                SBC [codePage], Y // C is set
                TAY
            }
            INY

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

BGTLF:
            // Branch forward if local[a] > local[b] (words, unsigned); operands a, b, offset
            CLC
            LDA BP
            ADC [codePage], Y // a
            INY
            TAX
            LDA 0x0100, X     // a LSB
            STA operandL
            DEX
            LDA 0x0100, X     // a MSB
            STA operandH
            CLC
            LDA BP
            ADC [codePage], Y // b
            INY
            TAX
            LDA 0x0100, X     // b - a: C clear if b < a
            CMP operandL
            DEX
            LDA 0x0100, X
            SBC operandH
            if (NC)
            {
                TYA               // Branch forward by the offset
                ADC [codePage], Y // C is clear
                TAY
            }
            INY

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

INCLW:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            INC 0x0100, X     // Increment LSB
            if (Z)            // If LSB wrapped to 0
            {
                DEX           // BP + offset - 1 (MSB address)
                INC 0x0100, X // Increment MSB
            }
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]     
            
INCLB:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            INC 0x0100, X     // Increment LSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]                      
            
PUSHLB:
            CLC
            LDA BP            // BP + offset
            ADC [codePage], Y // byte offset
            INY
            TAX
            LDA 0x0100, X     // Load byte at BP+offset
            PHA               // Push it
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
PUSHLW:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            LDA 0x0100, X     // Load LSB
            PHA
            DEX               // BP + offset - 1 (MSB address)  
            LDA 0x0100, X     // Load MSB
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
PUSHLQ:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            LDA 0x0100, X     // Load byte 0 (LSB)
            PHA
            DEX               
            LDA 0x0100, X     // Load byte 1
            PHA
            DEX               
            LDA 0x0100, X     // Load byte 2
            PHA
            DEX               
            LDA 0x0100, X     // Load byte 3 (MSB)
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]    
            
POPLB:
            CLC
            LDA BP            // BP + offset
            ADC [codePage], Y // byte offset
            INY
            TAX
            PLA               // Pop byte from stack
            STA 0x0100, X     // Store at BP+offset
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]        

POPLW:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            DEX               // BP + offset - 1 (MSB address)
            PLA               // MSB
            STA 0x0100, X
            INX               // Back to LSB address
            PLA               // LSB
            STA 0x0100, X         
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
POPLQ:
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y // byte offset
            INY
            TAX
            DEX DEX DEX       // Start at byte 3 position
            PLA               // Pop byte 3 (MSB)
            STA 0x0100, X
            INX
            PLA               // Pop byte 2
            STA 0x0100, X
            INX
            PLA               // Pop byte 1
            STA 0x0100, X
            INX
            PLA               // Pop byte 0 (LSB)
            STA 0x0100, X
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]            
            
                
SYSCALLX:
            LDA [codePage], Y // byte BIOS call index
            INY
            TAX
            PHY
            dispatchBIOS();
            PLY
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
SYSCALL:
            LDA [codePage], Y // byte BIOS call index
            INY
            TAX
            PHY
            LDY yStore
            LDA aStore
            dispatchBIOS();
            STA aStore
#ifdef UNIVERSAL            
            if (Z)
            {
                LDA #0b01000000
            }
            else
            {
                LDA #0b00000000
            }
            if (C)
            {
                ORA #0b10000000
            }
            STA vmFlags
#else
            if (Z) { SMB6 vmFlags } else { RMB6 vmFlags }
            if (C) { SMB7 vmFlags } else { RMB7 vmFlags }
#endif            
            PLY
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]    
            
READB:
            PLA
            STA operandH
            PLA
            STA operandL
            
            LDA [operand]
            PHA

            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]        
            
READW:
            // Pop address word (MSB first, then LSB)
            PLA               // Pop address MSB
            STA operandH
            PLA               // Pop address LSB
            STA operandL
            
            // Read word from memory at operand address
            PHY
            LDY #0
            LDA [operand], Y  // Read LSB
            STA ZP.TOP0
            INY
            LDA [operand], Y  // Read MSB
            STA ZP.TOP1
            PLY
            LDA ZP.TOP0
            PHA
            LDA ZP.TOP1
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]         
            
WRITEB:
            PLX
            PLA
            STA operandH
            PLA
            STA operandL
            
            TXA
            STA [operand]
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X] 
            
            
WRITEW:
            // Stack: value MSB (top), value LSB, address MSB, address LSB
            PLX               // value MSB
            PLA               // value LSB
            STA ZP.TOP0
            PLA               // address MSB
            STA operandH
            PLA               // address LSB
            STA operandL
            
            LDA ZP.TOP0       // write the LSB, then the MSB
            STA [operand]
            INC operandL
            if (Z) { INC operandH }
            TXA
            STA [operand]
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
            

            
PUSHDAX:
            // Fetch the word offset operand
            LDA [codePage], Y
            INY
            STA operandL      // Save offset LSB
            LDA [codePage], Y
            INY
            STA operandH      // Save offset MSB
            
            // Pop index word (MSB first, then LSB)
            PLA               // Pop index MSB
            TAX               // Save in X
            PLA               // Pop index LSB (now in A)
            
            // Add index + offset -> operand
            CLC
            ADC operandL      // A = indexLSB + offsetLSB
            STA operandL      // Store result LSB
            TXA               // Get index MSB
            ADC operandH      // A = indexMSB + offsetMSB + carry
            STA operandH      // Store result MSB
            
            // Add (index+offset) + constants -> push result
            CLC
            LDA operandL
            ADC constantsL
            PHA               // Push final LSB
            LDA operandH
            ADC constantsH
            PHA               // Push final MSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSHDAX2:
            // Fetch the word offset operand
            LDA [codePage], Y
            INY
            STA operandL      // Save offset LSB
            LDA [codePage], Y
            INY
            STA operandH      // Save offset MSB
            
            // Pop index word (MSB first, then LSB)
            PLA               // Pop index MSB
            TAX               // Save in X
            PLA               // Pop index LSB (now in A)
            
            // Multiply index by 2
            ASL A             // indexLSB << 1
            PHA               // Push doubled LSB to stack temporarily
            TXA               // Get index MSB
            ROL A             // indexMSB << 1 with carry
            TAX               // Save doubled MSB in X
            PLA               // Pop doubled LSB back to A
            
            // Add (index*2) + offset -> operand
            CLC
            ADC operandL      // Add offset LSB
            STA operandL      // Store result LSB
            TXA               // Get doubled index MSB
            ADC operandH      // Add offset MSB + carry
            STA operandH      // Store result MSB
            
            // Add ((index*2)+offset) + constants -> push result
            CLC
            LDA operandL
            ADC constantsL
            PHA               // Push final LSB
            LDA operandH
            ADC constantsH
            PHA               // Push final MSB
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
       
PUSHBP:
            LDA BP
            PHA
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
               
ENTER:
            LDA BP
            PHA
            TSX
            STX BP
            
            LDA [codePage], Y // number of zero bytes to push
            INY
            TAX
            LDA #0
            loop
            {
                CPX #0
                if (Z) { break; }
                PHA
                DEX
            }
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

LEAVE:
            PLA
            STA BP
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
            
CALL:
            LDA [codePage], Y  // function ID
            INY
            STA operand
            
            // return address PC (Y)
            PHY 
            // return address codePage
            LDA codePageL
            PHA
            LDA codePageH
            PHA
            
            // switch to new codePage
            LDY operand
            LDA [functionTable], Y
            STA codePageL
            INY
            LDA [functionTable], Y
            STA codePageH
            // Y = 0 (PC)
            LDY #0
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X] 
            
RET:
            // restore codePage
            PLA
            STA codePageH
            PLA
            STA codePageL
            // restore PC (Y)
            PLY
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X] 
              
DUMP:
            debugStack();
            
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]                                                                 
            // Tasks (Docs: VMOverview.md, Tasks): up to 8, each a function run from its start;
            // a task pauses only at YIELD, WAITMS, WAITKEY, WAITPIN or STOP, with nothing of its
            // own on the stack, so a switch is its Y and page saved and the next one's loaded.
START:
            // START id: a task at the function's start, ready (no room: nothing happens)
            LDA [codePage], Y
            INY
            STA operandL      // the function's ID
            LDX #0
            loop
            {
                LDA taskSlots, X
                if (Z) { break; }
                TXA
                CLC
                ADC #taskSize
                TAX
                CPX #(taskSize * taskCount)
                if (Z) { break; }
            }
            CPX #(taskSize * taskCount)
            if (NZ)
            {
                PHY
                LDY operandL
                LDA [functionTable], Y
                STA taskSlots + 2, X
                INY
                LDA [functionTable], Y
                STA taskSlots + 3, X
                PLY
                STZ taskSlots + 1, X
                LDA # TaskState.Ready
                STA taskSlots, X
                TXA
                CLC
                ADC #taskSize
                CMP taskEnd
                if (C) { STA taskEnd }
            }
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

WAITMS:
            // pop ms (a word, at most 32767): this task waits until that many have passed
            LDX currentTask
            PLA
            STA operandH
            PLA
            PHP
            SEI               // the tick's two bytes from the same millisecond
            CLC
            ADC ZP.TICK0
            STA taskSlots + 4, X
            LDA operandH
            ADC ZP.TICK1
            PLP
            STA taskSlots + 5, X
            LDA # TaskState.Time
            BRA pause
WAITKEY:
            // this task waits until a key is waiting (SerialIsAvailable)
            LDX currentTask
            LDA # TaskState.Key
            BRA pause
WAITPIN:
            // WAITPIN pin level: this task waits until the pin reads the level (0 or 1)
            LDX currentTask
            LDA [codePage], Y
            INY
            STA taskSlots + 4, X
            LDA [codePage], Y
            INY
            STA taskSlots + 5, X
            LDA # TaskState.Pin
            BRA pause
STOP:
            // this task ends; when none is left, the program ends
            LDX currentTask
            LDA # TaskState.Free
            STA taskSlots, X
            LDX #0
            loop
            {
                LDA taskSlots, X
                if (NZ) { break; }
                TXA
                CLC
                ADC #taskSize
                TAX
                CPX #(taskSize * taskCount)
                if (Z) { JMP HALT }
            }
            LDX currentTask
            BRA nextTask
YIELD:
            // the next task that can run runs; this one stays ready
            LDX currentTask
            LDA # TaskState.Ready
pause:
            STA taskSlots, X
            TYA
            STA taskSlots + 1, X
nextTask:
            // X = this task's slot: on round from it to the first that can run (each waiting
            // task's condition is looked at as it comes); a break (Ctrl+C, NMI) ends vm
            STX operandL      // a task pauses with nothing of its own on the stack
            TSX
            CPX stackStore
            if (NZ)
            {
                LDA #(msgTaskStack % 256)
                STA ZP.STRL
                LDA #(msgTaskStack / 256)
                STA ZP.STRH
                Print.String();
                JMP HALT
            }
            LDX operandL
            loop
            {
                TXA
                CLC
                ADC #taskSize
                CMP taskEnd
                if (C) { LDA #0 }
                TAX
                LDA ZP.FLAGS                             // Flag.Break (bit 0): Ctrl+C or NMI
                LSR A
                if (C)
                {
                    Serial.IsBreak();                    // taken
                    JMP HALT
                }
                LDA taskSlots, X
                if (Z) { continue; }                     // free
                CMP # TaskState.Ready
                if (Z) { break; }
                CMP # TaskState.Time
                if (Z)
                {
                    PHP
                    SEI
                    SEC
                    LDA ZP.TICK0
                    SBC taskSlots + 4, X
                    LDA ZP.TICK1
                    SBC taskSlots + 5, X
                    STA operandH
                    PLP
                    LDA operandH
                    if (PL) { break; }                   // the time has come
                    continue;
                }
                CMP # TaskState.Key
                if (Z)
                {
                    PHX
                    Serial.IsAvailable();
                    PLX
                    if (C)
                    {
                        LDA ZP.FLAGS                     // a break counts as available too: it
                        LSR A                            // may have come since the test above
                        if (NC) { break; }
                        Serial.IsBreak();
                        JMP HALT
                    }
                    continue;
                }
                PHX                                      // TaskState.Pin
                LDA taskSlots + 4, X
                GPIO.PinRead();
                PLX
                CMP taskSlots + 5, X
                if (Z) { break; }
            }
            STX currentTask
            LDA # TaskState.Ready
            STA taskSlots, X
            LDA taskSlots + 2, X
            STA codePageL
            LDA taskSlots + 3, X
            STA codePageH
            LDY taskSlots + 1, X
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

BEQWF:
            // Branch forward if NEXT == TOP (words; both popped): EQW and BNZF in one. The
            // words are read (A = 0 when they are the same) before the stack moves past them,
            // so an interrupt cannot overwrite them first.
            TSX
            LDA 0x0101, X     // TOP MSB
            EOR 0x0103, X     // NEXT MSB
            STA operand
            LDA 0x0102, X     // TOP LSB
            EOR 0x0104, X     // NEXT LSB
            ORA operand
            INX
            INX
            INX
            INX
            TXS
            TAX               // Z: the same
            if (Z) { JMP BRAF }
            JMP bzNext

BNEWF:
            // Branch forward if NEXT != TOP (words; both popped): EQW and BZF in one (as BEQWF)
            TSX
            LDA 0x0101, X     // TOP MSB
            EOR 0x0103, X     // NEXT MSB
            STA operand
            LDA 0x0102, X     // TOP LSB
            EOR 0x0104, X     // NEXT LSB
            ORA operand
            INX
            INX
            INX
            INX
            TXS
            TAX               // Z: the same
            if (NZ) { JMP BRAF }
            JMP bzNext

NEXTLW:
            // local[i]++, then branch back if local[i] <= local[n] (words): INCLW and BLELR in
            // one; operands i, n, offset
            CLC
            LDA BP
            ADC [codePage], Y // i
            INY
            TAX
            LDA 0x0100, X     // i LSB + 1
            INC A
            STA 0x0100, X
            STA operandL
            if (Z)            // it wrapped: the MSB too (the stores keep Z)
            {
                DEX
                INC 0x0100, X
                INX
            }
            DEX
            LDA 0x0100, X     // i MSB
            STA operandH
            JMP bleTail

STEPLL:
            // local[i] += local[s], then branch back if local[i] <= local[n] (words): ADDLL and
            // BLELR in one; operands i, s, n, offset
            CLC
            LDA BP
            ADC [codePage], Y // i
            INY
            STA operandL      // i LSB slot
            CLC
            LDA BP
            ADC [codePage], Y // s
            INY
            TAX
            LDA 0x0100, X     // s LSB
            STA operandH
            DEX
            LDA 0x0100, X     // s MSB
            PHA
            LDX operandL
            CLC
            LDA 0x0100, X
            ADC operandH
            STA 0x0100, X
            STA operandL      // the sum's LSB
            DEX
            PLA               // keeps C
            ADC 0x0100, X
            STA 0x0100, X
            STA operandH
            JMP bleTail

STLW:
            // local[offset] = the word on top, which stays on the stack: POPLW and PUSHLW of the
            // same local in one
            TSX
            LDA 0x0102, X     // LSB
            STA operandL
            LDA 0x0101, X     // MSB
            STA operandH
            CLC
            LDA BP            // BP + offset (LSB address)
            ADC [codePage], Y
            INY
            TAX
            LDA operandL
            STA 0x0100, X
            DEX               // BP + offset - 1 (MSB address)
            LDA operandH
            STA 0x0100, X
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

PUSH2LW:
            // Push local[a], then local[b] (words): two PUSHLW in one; operands a, b
            CLC
            LDA BP            // BP + a (LSB address)
            ADC [codePage], Y
            INY
            TAX
            LDA 0x0100, X     // LSB
            PHA
            DEX
            LDA 0x0100, X     // MSB
            PHA
            CLC
            LDA BP            // BP + b
            ADC [codePage], Y
            INY
            TAX
            LDA 0x0100, X
            PHA
            DEX
            LDA 0x0100, X
            PHA
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

SQRW:
            // The word on top squared, the low 16 bits (the same signed or not): DUPW and MULI
            // in one, with one sign to take off and none to put back
            PLA
            STA ZP.TOP1
            PLA
            STA ZP.TOP0
            LDA ZP.TOP1
            if (MI)
            {
                SEC           // TOP = -TOP
                LDA #0
                SBC ZP.TOP0
                STA ZP.TOP0
                LDA #0
                SBC ZP.TOP1
                STA ZP.TOP1
            }
            LDA ZP.TOP0
            STA ZP.NEXT0
            LDA ZP.TOP1
            STA ZP.NEXT1
            STZ operandH      // positive
            JMP multiply

#ifdef DEMAND
            // The program too big for memory (Demand): its functions are read when called
CALLD:
            LDA [codePage], Y // the function's ID
            INY
            STA operand
            PHY               // the return PC, as CALL
            SEC               // then the caller's ID (its slot's owner) where CALL has the page
            LDA codePageH
            SBC CacheFirst
            TAX
            LDA owners, X
            AND #0xFE
            PHA
            PHA
            LDA operand
            Fetch();
            if (NC) { JMP HALT }
            STA codePageH
            LDA #2            // a slot starts after the heap's size word
            STA codePageL
            LDY #0
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

RETD:
            PLA
            PLA               // the caller's ID: read again if its page was reused
            Fetch();
            if (NC) { JMP HALT }
            STA codePageH
            LDA #2            // a slot starts after the heap's size word
            STA codePageL
            PLY
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]

STARTD:
            LDA [codePage], Y // the task's function: read, and its page pinned
            PHY
            Fetch();
            if (NC) { JMP HALT }
            SEC
            SBC CacheFirst
            TAX
            LDA owners, X
            ORA #1
            STA owners, X
            PLY
            JMP START

PUSHFD:
            LDA [codePage], Y // the string's offset
            STA StringAt
            INY
            LDA [codePage], Y // print's "POPZW STR" next: used at once, so the page will do
            CMP # OpCode.POPZW
            if (Z)
            {
                INY
                LDA [codePage], Y
                DEY
                CMP # ZP.STR
                if (Z)
                {
                    DEY
                    JMP PUSHF
                }
            }
            PHY
            SEC               // the running function's ID
            LDA codePageH
            SBC CacheFirst
            TAX
            LDA owners, X
            AND #0xFE
            STA StringID
            LDA StringsL      // kept already?
            STA operandL
            LDA StringsH
            STA operandH
            loop
            {
                if (Z)
                {
                    keepString();
                    if (NC) { PLY JMP HALT }
                    break;
                }
                LDY #2
                LDA [operand], Y
                CMP StringID
                if (Z)
                {
                    INY
                    LDA [operand], Y
                    CMP StringAt
                    if (Z) { break; }
                }
                LDY #0
                LDA [operand], Y
                TAX
                INY
                LDA [operand], Y
                STX operandL
                STA operandH
            }
            CLC               // its characters, after next, ID and offset
            LDA operandL
            ADC #4
            TAX
            LDA operandH
            ADC #0
            PLY
            PHX
            PHA
            LDA [codePage], Y
            INY
            TAX
            JMP [opCodeJumps, X]
#endif

HALT:         
            break;
            
        } // loop
        
        LDX stackStore
        TXS
    }
}

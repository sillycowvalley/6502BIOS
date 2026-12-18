unit ForwardRefs
{
    uses "Buffer"
    
    const byte forwardSlots = 0xB0; // 0xB0..0xBF
    
    const byte refsHead = forwardSlots+0;
    const byte refsHeadL = forwardSlots+0; 
    const byte refsHeadH = forwardSlots+1;
    
    const byte refsCurrent = forwardSlots+2;
    const byte refsCurrentL = forwardSlots+2;
    const byte refsCurrentH = forwardSlots+3;
    
    // the calls: names a function used that no label in it resolved, for a later .FUNC
    const byte callsHead = forwardSlots+4;
    const byte callsHeadL = forwardSlots+4;
    const byte callsHeadH = forwardSlots+5;
    
    const byte patchKind = forwardSlots+6;  // patchList: 0 a label, 0xFF a function
    
    // Node structure:
    // +0: next pointer (16-bit)
    // +2: patch address in code buffer (16-bit) 
    // +4: resolved flag (1 byte) - 0xFF if resolved, 0x00 if unresolved
    // +5: label name string (null-terminated, inline)
    
    const byte iNext = 0;
    const byte iPatchAddr = 2;
    const byte iResolved = 4;
    const byte iLabelName = 5;
    
    const string errUnresolvedLabel = "Unresolved label: ";
    
    Initialize()
    {
        STZ refsHeadL
        STZ refsHeadH
        STZ callsHeadL
        STZ callsHeadH
        SEC
    }
    
    // The end of a function: its resolved references are freed; an unresolved one names a
    // function, maybe one declared later, so it moves to the calls (Finish reports it if not)
    Dispose()
    {
        loop
        {
            LDA refsHeadL
            ORA refsHeadH
            if (Z) { break; }  // Empty list
            
            // Point to current node
            LDA refsHeadL
            STA ZP.IDXL
            LDA refsHeadH
            STA ZP.IDXH
            
            // Save next pointer
            LDY # iNext
            LDA [ZP.IDX], Y  // Next low
            STA refsCurrentL
            INY
            LDA [ZP.IDX], Y  // Next high
            STA refsCurrentH
            
            LDY # iResolved
            LDA [ZP.IDX], Y
            if (Z)  // Unresolved: onto the calls
            {
                LDY # iNext
                LDA callsHeadL
                STA [ZP.IDX], Y
                INY
                LDA callsHeadH
                STA [ZP.IDX], Y
                LDA ZP.IDXL
                STA callsHeadL
                LDA ZP.IDXH
                STA callsHeadH
            }
            else
            {
                Memory.Free();
            }
            
            // Move to next
            LDA refsCurrentL
            STA refsHeadL
            LDA refsCurrentH
            STA refsHeadH
        }
        SEC
    }
    
    // The end of the source: frees the calls; NC, with the first unresolved name reported,
    // if a call names no function
    Finish()
    {
        LDX #0   // 1 once an unresolved name is reported
        loop
        {
            LDA callsHeadL
            ORA callsHeadH
            if (Z) { break; }
            
            LDA callsHeadL
            STA ZP.IDXL
            LDA callsHeadH
            STA ZP.IDXH
            
            LDY # iResolved
            LDA [ZP.IDX], Y
            if (Z)
            {
                CPX #0
                if (Z)
                {
                    LDA #(errUnresolvedLabel % 256)
                    STA ZP.STRL
                    LDA #(errUnresolvedLabel / 256)
                    STA ZP.STRH
                    Print.String();
                    
                    CLC
                    LDA ZP.IDXL
                    ADC # iLabelName
                    STA ZP.STRL
                    LDA ZP.IDXH
                    ADC #0
                    STA ZP.STRH
                    Print.String();
                    Print.NewLine();
                    LDX #1
                }
            }
            
            LDY # iNext
            LDA [ZP.IDX], Y
            STA callsHeadL
            INY
            LDA [ZP.IDX], Y
            STA callsHeadH
            
            PHX
            Memory.Free();
            PLX
        }
        CPX #0
        if (NZ) { CLC return; }
        SEC
    }
    
    // IDY = the byte in the code buffer that the reference at IDX patches
    patchAddress()
    {
        // code offset + 2 pages (the function tables) + the buffer - Memory.Allocate's header
        LDY # iPatchAddr
        LDA [ZP.IDX], Y
        STA ZP.IDYL
        INY
        LDA [ZP.IDX], Y
        CLC
        ADC #2
        STA ZP.IDYH
        
        CLC
        LDA ZP.IDYL
        ADC Buffer.codeBufferL
        STA ZP.IDYL
        LDA ZP.IDYH
        ADC Buffer.codeBufferH
        STA ZP.IDYH
        
        SEC
        LDA ZP.IDYL
        SBC #2
        STA ZP.IDYL
        LDA ZP.IDYH
        SBC #0
        STA ZP.IDYH
    }
    
    // Add forward reference
    // labelName in STR, patch address in TOP
    Add()
    {
        String.Length();
        INC  // Include null terminator
        CLC
        ADC # 5  // Header size (next + patch address + resolved flag)
        STA ZP.ACCL
        STZ ZP.ACCH
        
        Memory.Allocate();
        if (NC) { return; }
        
        // Fill node
        LDY # iNext
        LDA refsHeadL
        STA [ZP.IDX], Y
        INY
        LDA refsHeadH
        STA [ZP.IDX], Y
        
        // Patch address
        LDY # iPatchAddr
        LDA ZP.TOP0
        STA [ZP.IDX], Y
        INY
        LDA ZP.TOP1
        STA [ZP.IDX], Y
        
        // Mark as unresolved
        LDY # iResolved
        LDA #0
        STA [ZP.IDX], Y
        
        // Copy string inline
        LDA ZP.STRL
        STA ZP.IDYL
        LDA ZP.STRH
        STA ZP.IDYH
        
        LDY # iLabelName
        loop
        {
            LDA [ZP.IDY]
            STA [ZP.IDX], Y
            if (Z) { break; }
            IncIDY();
            INY
        }
        
        // Update head
        LDA ZP.IDXL
        STA refsHeadL
        LDA ZP.IDXH
        STA refsHeadH
        
        SEC
    }
    
    // A .FUNC: its ID patched into the calls that name it
    // function name in STR, ID in TOP0
    PatchCalls()
    {
        LDA callsHeadL
        STA refsCurrentL
        LDA callsHeadH
        STA refsCurrentH
        LDA #0xFF
        STA patchKind
        patchList();
    }
    
    // Patch all forward references to labelName
    // labelName pointer in STR, label address in TOP
    Patch()
    {
        LDA refsHeadL
        STA refsCurrentL
        LDA refsHeadH
        STA refsCurrentH
        STZ patchKind
        patchList();
    }
    
    // The references from refsCurrent on that name STR: patchKind 0, a branch to the label at
    // TOP; 0xFF, the function ID in TOP0
    patchList()
    {
        loop
        {
            LDA refsCurrentL
            ORA refsCurrentH
            if (Z) { break; }  // End of list
            
            // Point to current node
            LDA refsCurrentL
            STA ZP.IDXL
            LDA refsCurrentH
            STA ZP.IDXH
            
            // Get label name and compare
            CLC
            LDA ZP.IDXL
            ADC # iLabelName
            STA ZP.NEXT0
            LDA ZP.IDXH
            ADC #0
            STA ZP.NEXT1
            String.Compare(); // STR == NEXT -> C or NC
            if (C)  // Found match
            {
                // Mark as resolved
                LDY # iResolved
                LDA #0xFF
                STA [ZP.IDX], Y
                
                LDA ZP.TOP0          // a function's ID
                BIT patchKind
                if (PL)              // a label: the offset from the byte after the operand
                {
                    LDY # iPatchAddr
                    LDA [ZP.IDX], Y
                    SEC              // + 1
                    SBC ZP.TOP0
                    EOR #0xFF        // TOP0 - (patch + 1)
                }
                PHA
                patchAddress(); // -> IDY
                PLA
                STA [ZP.IDY]
            }
            
            // Move to next
            LDY # iNext
            LDA [ZP.IDX], Y
            STA refsCurrentL
            INY
            LDA [ZP.IDX], Y
            STA refsCurrentH
        }
        SEC
    }
    
}

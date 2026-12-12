unit ScreenBuffer
{
    uses "Definitions"
    uses "Memory"
    uses "Serial"
    uses "Screen"
    uses "Shared"
    
    friend View;
    
    // Attribute bit flags
    enum Attribute
    {
        Normal  = 0b00000000,
        Bold    = 0b01000000,
        Inverse = 0b10000000,
    }
    // Attributes are:
    // Bit 0-2 : foreground colour
    // Bit 3-5 : background colour
    // Bit 6-7 : Attr
    
        
    // Internal Constants:
    const byte dirtyBit = 0b10000000;
    const byte charMask = 0b01111111;
    
    // Public zero page properties
    const byte zeroPageSlots = 0x70;
    
    const byte CursorCol  = zeroPageSlots+0;
    const byte CursorRow  = zeroPageSlots+1;
    const byte Foreground = zeroPageSlots+2;      // Current foreground color (0-7)
    const byte Background = zeroPageSlots+3;      // Current background color (0-7)
    const byte Attributes = zeroPageSlots+4;      // Current attributes (bit 0 = bold, bit 1 = inverse)
    
    
    // Private Workspace
    const byte sbWidth  = zeroPageSlots+5;
    const byte sbHeight = zeroPageSlots+6;
    
    const uint sbBuffer  = zeroPageSlots+7; 
    const uint sbBufferL = zeroPageSlots+7;
    const uint sbBufferH = zeroPageSlots+8;
    
    const byte sbSuspendCount  = zeroPageSlots+9;
    const byte sbCursorVisible = zeroPageSlots+10;
    
    const byte sbOffsetL       = zeroPageSlots+11; // most recent offset calculated by calculateOffset()
    const byte sbOffsetH       = zeroPageSlots+12;
    const byte sbLastOffsetCol = zeroPageSlots+13;
    const byte sbLastOffsetRow = zeroPageSlots+14;

    // More private workspace (0xD0-0xD5)
    const byte sbMoreSlots  = 0xD0;
    const byte sbDirtyFirst = sbMoreSlots+0;   // first row with dirty cells (0xFF and sbDirtyLast 0: none)
    const byte sbDirtyLast  = sbMoreSlots+1;   // last row with dirty cells
    const byte sbPrepRow    = sbMoreSlots+2;   // the row CharFastPrep() set up
    const byte sbTermCol    = sbMoreSlots+3;   // where the terminal's cursor is (sbWidth: after the last column)
    const byte sbTermRow    = sbMoreSlots+4;   //     unknownRow: not known
    const byte sbRowBytes   = sbMoreSlots+5;   // sbWidth * 2 (sbWidth is at most 127)

    const byte unknownRow   = 0x80;

    // Leaf node workspace slots
    const uint msbSize    = ZP.M0;        // Total buffer size (2 bytes)
    const uint msbSizeL   = ZP.M0;
    const uint msbSizeH   = ZP.M1;

    const byte msbRow     = ZP.M2;
    const byte msbCol     = ZP.M3;

    const byte msbCharacter = ZP.M4;
    const byte msbAttribute = ZP.M5;      // CharFastPrep() to CharFast(): the packed attributes

    const byte msbY         = ZP.M6;      // Update(): the cell's offset in its row
    const byte msbTargetRow = ZP.M7;      // moveTo()
    const byte msbGap       = ZP.M8;      // moveTo(): columns to move or rows to go down
    const byte msbResend    = ZP.M9;      // moveTo(): nonzero if clean cells on this row may be sent again
    const byte msbChanged   = ZP.M9;      // Clear(): nonzero if this row changed

    
    // Helper: calculate buffer offset for A = col, Y = row
    calculateOffset() // Returns offset in sbOffset, munts X
    {
        PHX
        loop
        {
            CPY sbLastOffsetRow
            if (Z)
            {
                CMP sbLastOffsetCol
                if (Z)
                {
                    break;
                } 
                INC sbLastOffsetCol
                CMP sbLastOffsetCol
                if (Z)
                {
                    CLC
                    LDA sbOffsetL
                    ADC #2
                    STA sbOffsetL
                    if (C)
                    {
                        INC sbOffsetH
                    }
                    break;
                }
            }
            
            // save arguments
            STA msbCol
            STA sbLastOffsetCol
            STY msbRow
            STY sbLastOffsetRow
            
            // offset = (sbRow * sbWidth + sbCol) * 2
            STZ sbOffsetL
            STZ sbOffsetH
            
            // Add sbWidth to offset sbRow times
            LDX msbRow
            if (NZ)
            {
                loop
                {
                    CLC
                    LDA sbOffsetL
                    ADC sbWidth
                    STA sbOffsetL
                    LDA sbOffsetH
                    ADC #0
                    STA sbOffsetH
                    DEX
                    if (Z) { break; }
                }
            }
            
            // Add sbCol
            CLC
            LDA sbOffsetL
            ADC msbCol
            STA sbOffsetL
            LDA sbOffsetH
            ADC #0
            STA sbOffsetH
            
            // Double for 2 bytes per cell
            ASL sbOffsetL
            ROL sbOffsetH
            
            break;
        } // single exit
        
        PLX
    }
    
    calculateBufferSize()
    {
        LDA #0
        LDY sbHeight
        calculateOffset();
    }
    
    
    // Helper: pack current attributes into byte
    packAttributes() // Returns packed byte in A
    {
        LDA Background      // Bits 3-5
        ASL A ASL A ASL A
        
        ORA Foreground      // Bits 0-2
              
        ORA Attributes      // Bits 6-7
        // return A
    }
    
    
    // Initialize buffer system
    Initialize() // Input: A = width, Y = height
    {
        // Save arguments
        STA sbWidth
        STY sbHeight
        
        LDA #0xFF
        STA sbLastOffsetCol
        STA sbLastOffsetRow
        
        // Calculate total size = width (A) * height (Y) * 2
        calculateBufferSize();
        LDA sbOffsetL
        STA ZP.ACCL
        LDA sbOffsetH
        STA ZP.ACCH
        
        // Allocate current buffer
        Memory.Allocate();
        LDA ZP.IDXL
        ORA ZP.IDXH
        if (Z)
        {
            STZ sbBufferL
            STZ sbBufferH
            CLC  // Allocation failed
            return;
        }
        LDA ZP.IDXL
        STA sbBufferL
        LDA ZP.IDXH
        STA sbBufferH

        LDA sbWidth
        ASL A
        STA sbRowBytes

        // Clear the terminal: every cell a space in the default attributes, the cursor home
        Screen.Reset();
        Screen.Clear();
        STZ sbTermCol
        STZ sbTermRow

        // Set defaults
        ScreenBuffer.Reset();
        STZ sbSuspendCount

        // The buffer matches the cleared terminal, so nothing needs sending
        packAttributes();
        STA ZP.TEMP
        LDA sbBufferL
        STA ZP.IDXL
        LDA sbBufferH
        STA ZP.IDXH
        LDX sbHeight
        loop
        {
            LDY #0
            loop
            {
                LDA #' '
                STA [ZP.IDX], Y
                INY
                LDA ZP.TEMP
                STA [ZP.IDX], Y
                INY
                CPY sbRowBytes
                if (Z) { break; }
            }
            nextRow();
            DEX
            if (Z) { break; }
        }
        LDA #0xFF
        STA sbDirtyFirst
        STZ sbDirtyLast

        SEC  // Success
    }

    // Helper: IDX = IDX + sbRowBytes (the next row's cells)
    nextRow()
    {
        CLC
        LDA ZP.IDXL
        ADC sbRowBytes
        STA ZP.IDXL
        if (C)
        {
            INC ZP.IDXH
        }
    }

    // Helper: remember that row Y has dirty cells. Preserves A, X and Y.
    markRow()
    {
        CPY sbDirtyFirst
        if (NC)
        {
            STY sbDirtyFirst
        }
        CPY sbDirtyLast
        if (C)
        {
            STY sbDirtyLast
        }
    }
    
    // Free allocated memory
    Dispose()
    {
        // Free current buffer
        LDA sbBufferL
        ORA sbBufferH
        if (NZ)
        {
            LDA sbBufferL
            STA ZP.IDXL
            LDA sbBufferH
            STA ZP.IDXH
            Memory.Free();
            
            STZ sbBufferL
            STZ sbBufferH
        }
    }
    
    // Reset to white on black, normal, home cursor visible
    Reset()
    {
        // Set defaults
        LDA # Screen.Color.White
        STA Foreground
        LDA # Screen.Color.Black
        STA Background
        STZ Attributes
        STZ CursorCol
        STZ CursorRow
        
        LDA #0xFF
        STA sbLastOffsetCol
        STA sbLastOffsetRow
               
        ScreenBuffer.ShowCursor();
    }
    
       
    // Set foreground color
    SetForeground() inline // Input: A = color (0-7)
    {
        STA Foreground
    }
    
    // Set background color
    SetBackground() inline // Input: A = color (0-7)
    {
        STA Background
    }
       
    // Enable bold
    SetBold() inline
    {
#ifdef UNIVERSAL
        PHA
        LDA Attributes
        ORA #0b01000000
        STA Attributes
        PLA
#else        
        SMB6 Attributes
#endif
    }
    SetNotBold() inline
    {
#ifdef UNIVERSAL
        PHA
        LDA Attributes
        AND #0b10111111
        STA Attributes
        PLA
#else        
        RMB6 Attributes
#endif        
    }
    
    // Enable inverse
    SetInverse() inline
    {
#ifdef UNIVERSAL
        PHA
        LDA Attributes
        ORA #0b10000000
        STA Attributes
        PLA
#else        
        SMB7 Attributes
#endif
    }
    SetNotInverse() inline
    {
#ifdef UNIVERSAL
        PHA
        LDA Attributes
        AND #0b01111111
        STA Attributes
        PLA
#else        
        RMB7 Attributes
#endif
    }
    
    // Clear all special attributes
    SetNormal() inline
    {
        STZ Attributes
    }
    
    // Suspend updates
    Suspend() inline
    {
        INC sbSuspendCount
    }
    
    // Resume updates
    Resume()
    {
        DEC sbSuspendCount
        if (Z)
        {
            ScreenBuffer.Update();
        }
    }
    
    // Show cursor after updates
    ShowCursor()
    {
#ifdef UNIVERSAL
        PHA
        LDA #0b00000001
        ORA sbCursorVisible
        STA sbCursorVisible
        PLA
#else        
        SMB0 sbCursorVisible
#endif
        Screen.ShowCursor();
    }
    
    // Hide cursor after updates
    HideCursor() inline
    {
        STZ sbCursorVisible
        Screen.HideCursor();
    }
    
    // Position cursor
    GotoXY() // Input: A = col, Y = row
    {
        STA CursorCol
        STY CursorRow
    }
    
    // Clear buffer with current background color
    Clear()
    {
        LDA #0
        ClearFrom();
    }
    
    // Clear the rows from row A to the end with the current background color (for a caller
    // that redraws all the rows above), and home the cursor
    ClearFrom()
    {
        Suspend();
        
        PHA
        TAY
        LDA #0
        calculateOffset(); // A = col, Y = row
        
        packAttributes(); // current background, foreground and attributes
        STA ZP.TEMP       // Save packed attributes

        // Start at the row
        CLC
        LDA sbOffsetL
        ADC sbBufferL
        STA ZP.IDXL
        LDA sbOffsetH
        ADC sbBufferH
        STA ZP.IDXH
        
        PLX // row
        CPX sbHeight
        if (C) // no rows
        {
            STZ CursorCol
            STZ CursorRow
            Resume();
            return;
        }

        // Every cell becomes a space: only cells that are not one already (in these attributes)
        // are marked dirty, so the terminal is sent only what changes
        loop
        {
            STZ msbChanged
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                CMP #' '
                if (Z) // a clean space
                {
                    INY
                    LDA [ZP.IDX], Y
                    DEY
                    CMP ZP.TEMP
                    if (Z) // in these attributes: no change
                    {
                        INY
                        INY
                        CPY sbRowBytes
                        if (Z) { break; }
                        continue;
                    }
                }
                LDA #(' ' | dirtyBit)
                STA [ZP.IDX], Y
                INY
                LDA ZP.TEMP
                STA [ZP.IDX], Y
                INY
                INC msbChanged
                CPY sbRowBytes
                if (Z) { break; }
            }
            LDA msbChanged
            if (NZ)
            {
                TXA
                TAY
                markRow();
            }
            nextRow();
            INX
            CPX sbHeight
            if (Z) { break; }
        }

        STZ CursorCol
        STZ CursorRow
        
        Resume();
    }    
    
    // to be called from renderLine
    CharFastPrep()
    {
        packAttributes();
        STA msbAttribute

        LDA CursorCol
        LDY CursorRow
        STY sbPrepRow
        calculateOffset();
        
        // Add base address to offset
        CLC
        LDA sbOffsetL
        ADC sbBufferL
        STA ZP.IDXL
        LDA sbOffsetH
        ADC sbBufferH
        STA ZP.IDXH
    }
    
    // to be called from renderLine
    CharFast() // Input: A = character
    {
        CMP [ZP.IDX]
        if (NZ) // character has changed
        {
            // Store character with dirty bit
            ORA #dirtyBit
            STA [ZP.IDX]
            
            // Store packed attributes
            LDA msbAttribute
            LDY #1
            STA [ZP.IDX], Y

            LDY sbPrepRow
            markRow();
        }
        else
        {
            LDY #1
            LDA msbAttribute
            CMP [ZP.IDX], Y
            if (NZ) // attributes have changed
            {
                STA [ZP.IDX], Y

                // mark cell as dirty
                LDA [ZP.IDX]
                ORA #dirtyBit
                STA [ZP.IDX]

                LDY sbPrepRow
                markRow();
            }
        }
        // advance cursor
        INC CursorCol
        
        // prepare IDXL for the next call to CharFast()
        CLC
        LDA ZP.IDXL
        ADC #2
        STA ZP.IDXL
        if (C)
        {
            INC ZP.IDXH
        }
    }
    
    // to be called from renderLine, instead of CharFast() for each remaining column:
    // fills the row from column X to the end with spaces in msbAttribute
    // Output: X = sbWidth, CursorCol = sbWidth
    CharFastFill()
    {
        TXA
        CMP sbWidth
        if (C) { return; }
        STZ msbChanged
        LDY #0
        loop
        {
            LDA [ZP.IDX], Y
            CMP #' '
            if (Z) // a clean space
            {
                INY
                LDA [ZP.IDX], Y
                DEY
                CMP msbAttribute
                if (Z) // in these attributes: no change
                {
                    INY
                    INY
                    INX
                    CPX sbWidth
                    if (Z) { break; }
                    continue;
                }
            }
            LDA #(' ' | dirtyBit)
            STA [ZP.IDX], Y
            INY
            LDA msbAttribute
            STA [ZP.IDX], Y
            INY
            INC msbChanged
            INX
            CPX sbWidth
            if (Z) { break; }
        }
        STX CursorCol
        LDA msbChanged
        if (NZ)
        {
            LDY sbPrepRow
            markRow();
        }
    }
    
    // Write character at cursor position
    Char() // Input: A = character
    {
        PHY
        Suspend();
        
        STA ZP.TEMP
        
        LDA CursorRow
        CMP sbHeight
        if (NC) // CursorRow < sbHeight
        {
            LDA CursorCol
            CMP sbWidth
            if (NC) // CursorCol < sbWidth
            {
                LDY CursorRow
                calculateOffset();
                
                // Add base address to offset
                CLC
                LDA sbOffsetL
                ADC sbBufferL
                STA ZP.IDXL
                LDA sbOffsetH
                ADC sbBufferH
                STA ZP.IDXH
                
                LDA ZP.TEMP
                CMP [ZP.IDX]
                if (NZ) // character has changed
                {
                    // Store character with dirty bit
                    ORA #dirtyBit
                    STA [ZP.IDX]
                    
                    // Store packed attributes
                    packAttributes();
                    LDY #1
                    STA [ZP.IDX], Y

                    LDY CursorRow
                    markRow();
                }
                else
                {
                    LDY #1
                    packAttributes();
                    CMP [ZP.IDX], Y
                    if (NZ) // attributes have changed
                    {
                        STA [ZP.IDX], Y

                        // mark cell as dirty
                        LDA ZP.TEMP
                        ORA #dirtyBit
                        STA [ZP.IDX]

                        LDY CursorRow
                        markRow();
                    }
                }
            }
        }
        
        // Advance cursor
        INC CursorCol
        Resume();
        PLY
    }
    
    // Write string at cursor position
    String() // Input : STR = string
    {
        Suspend();
        LDY #0
        loop
        {
            LDA [STR], Y
            if (Z) { break; }
            Char();
            INY
        }   
        Resume();
    }
    
    
    // Print decimal number (up to 9999)
    Decimal()  // Input: ZP.ACC = value (0-9999)
    {
        Suspend();
        
        // Check for 1000s
        LDX #0          // Thousands counter
        loop
        {
            LDA ZP.ACCH
            CMP #(1000 / 256)
            if (C)      // ACCH >= high byte of 1000
            {
                if (Z)  // ACCH == high byte of 1000
                {
                    LDA ZP.ACCL
                    CMP #(1000 % 256)
                    if (NC) { break; }  // ACC < 1000
                }
                // else ACCH > high byte of 1000
            }
            else
            {
                break;  // ACC < 1000
            }
            
            // Subtract 1000
            SEC
            LDA ZP.ACCL
            SBC #(1000 % 256)
            STA ZP.ACCL
            LDA ZP.ACCH
            SBC #(1000 / 256)
            STA ZP.ACCH
            INX
        }
        CPX #0
        if (NZ)         // Print thousands if non-zero
        {
            TXA
            ORA #'0'
            ScreenBuffer.Char();
        }
        
        // Check for 100s
        LDX #0          // Hundreds counter
        loop
        {
            LDA ZP.ACCH
            if (NZ) { break; }  // >= 256, so >= 100
            LDA ZP.ACCL
            CMP #100
            if (NC) { break; }  // < 100
            
            // Subtract 100
            SEC
            SBC #100
            STA ZP.ACCL
            INX
        }
        CPX #0
        if (NZ)         // Print hundreds
        {
            TXA
            ORA #'0'
            ScreenBuffer.Char();
        }
        
        // Check for 10s
        LDX #0          // Tens counter
        loop
        {
            LDA ZP.ACCL
            CMP #10
            if (NC) { break; }  // < 10
            
            // Subtract 10
            SEC
            SBC #10
            STA ZP.ACCL
            INX
        }
        CPX #0
        if (NZ)         // Print tens
        {
            TXA
            ORA #'0'
            ScreenBuffer.Char();
        }
        
        // Always print ones digit
        LDA ZP.ACCL
        ORA #'0'
        ScreenBuffer.Char();
        
        Resume();
    }
    
    
    // Force redraw everything (after something else drew on the terminal)
    Redraw()
    {
        // Start at beginning of buffer
        LDA sbBufferL
        STA ZP.IDXL
        LDA sbBufferH
        STA ZP.IDXH
        
        // Mark every cell dirty
        LDX sbHeight
        loop
        {
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                ORA # dirtyBit
                STA [ZP.IDX], Y
                INY
                INY
                CPY sbRowBytes
                if (Z) { break; }
            }
            nextRow();
            DEX
            if (Z) { break; }
        }
        STZ sbDirtyFirst
        LDX sbHeight
        DEX
        STX sbDirtyLast
        
        // the terminal's cursor and attributes are not known
        LDA # unknownRow
        STA sbTermRow
        LDA #0xFF
        STA Screen.currentAttributes
                
        // Now update
        ScreenBuffer.Update();
    }
    
    // Send the dirty cells to the terminal, then place its cursor
    Update()
    {
        // Check suspend count
        LDA sbSuspendCount
        if (NZ) { return; }
        
        LDA sbDirtyLast
        CMP sbDirtyFirst
        if (NC) // nothing dirty: only the cursor may have moved
        {
            LDA sbCursorVisible
            if (NZ)
            {
                STZ msbResend
                LDA CursorCol
                LDY CursorRow
                moveTo();
            }
            return;
        }
        
        LDA sbCursorVisible
        if (NZ)
        {
            // Hide cursor during update
            Screen.HideCursor();
        }
        
        // attributes not known (something else changed them): set them to normal
        LDA Screen.currentAttributes
        CMP #0xFF
        if (Z)
        {
            Screen.Reset(); 
        }
        
        // Start at the first dirty row
        LDA #0
        LDY sbDirtyFirst
        calculateOffset();
        LDA sbDirtyFirst
        STA msbRow
        CLC
        LDA sbOffsetL
        ADC sbBufferL
        STA ZP.IDXL
        LDA sbOffsetH
        ADC sbBufferH
        STA ZP.IDXH
        
        LDA #1
        STA msbResend
        
        // Loop through the dirty rows
        loop
        {
            LDY #0
            loop
            {
                LDA [ZP.IDX], Y
                if (MI) // dirty?
                {
                    AND # charMask
                    STA [ZP.IDX], Y // clear dirty
                    if (NZ) // not a 0 (a terminal draws nothing for a 0, and stays where it is)
                    {
                        STA msbCharacter
                        STY msbY
                    
                        // move the terminal's cursor to the cell
                        TYA
                        LSR A
                        LDY msbRow
                        moveTo();
                    
                        // its attributes
                        LDY msbY
                        INY
                        LDA [ZP.IDX], Y
                        Screen.SetAttributes();
                    
                        LDA msbCharacter
                        Screen.Char(); // SysCalls : munt A, X
                    
                        LDA msbCharacter
                        SEC
                        SBC #' '
                        CMP #(0x7F - ' ')
                        if (C) // a control character: where the terminal's cursor went is not known
                        {
                            LDA # unknownRow
                            STA sbTermRow
                        }
                        else
                        {
                            INC sbTermCol // drawing Char advanced column
                        }
                        LDY msbY
                    }
                } // dirty
                INY
                INY
                CPY sbRowBytes
                if (Z) { break; }
            }
            LDA msbRow
            CMP sbDirtyLast
            if (Z) { break; }
            INC msbRow
            nextRow();
        } // row loop
        
        LDA #0xFF
        STA sbDirtyFirst
        STZ sbDirtyLast
        
        // Position hardware cursor if visible
        LDA sbCursorVisible
        if (NZ)
        {
            STZ msbResend
            LDA CursorCol
            LDY CursorRow
            moveTo();
            Screen.ShowCursor();
        }
    }
    
    // Move the terminal's cursor to A = column, Y = row, with as few characters as it can:
    // nothing if it is there, CR and LFs to the start of a row just below, ESC[nC (or the
    // cells again) to the right on the same row, ESC[row;colH otherwise.
    // Input: msbResend nonzero: IDX is this row's cells, and up to 3 clean cells in the way
    //        may be sent again (when they are in the current attributes)
    // Munts: A, X, Y, msbCol, msbTargetRow, msbGap
    moveTo()
    {
        STA msbCol
        STY msbTargetRow
        loop
        {
            CMP sbWidth
            if (NC) // a column on the screen
            {
                CPY sbTermRow
                if (Z) // on this row
                {
                    SEC
                    SBC sbTermCol
                    if (Z) { break; } // already there
                    if (C) // A = columns to the right
                    {
                        STA msbGap
                        CMP #4
                        if (NC)
                        {
                            LDA msbResend
                            if (NZ)
                            {
                                resendGap();
                                if (C) { break; }
                            }
                        }
                        LDA msbGap
                        Screen.Right(); // ESC[nC
                        break;
                    }
                }
                else
                {
                    LDA msbCol
                    if (Z) // to the start of a row
                    {
                        TYA
                        SEC
                        SBC sbTermRow
                        if (C) // below (an unknown row is never above)
                        {
                            CMP #5
                            if (NC) // 1 to 4 rows down
                            {
                                STA msbGap
                                LDA #0x0D
                                Serial.WriteChar();
                                loop
                                {
                                    LDA #0x0A
                                    Serial.WriteChar();
                                    DEC msbGap
                                    if (Z) { break; }
                                }
                                break;
                            }
                        }
                    }
                }
            }
            LDA msbCol
            LDY msbTargetRow
            Screen.GotoXY();
            break;
        } // single exit
        LDA msbCol
        STA sbTermCol
        LDA msbTargetRow
        STA sbTermRow
    }
    
    // Helper for moveTo(): send the msbGap cells from sbTermCol again, if they are all
    // printable characters in the current attributes.
    // Output: C set if sent
    resendGap()
    {
        LDA sbTermCol
        ASL A
        TAY
        LDX msbGap
        loop
        {
            LDA [ZP.IDX], Y
            CMP #' '
            if (NC) { return; } // control character (C clear)
            CMP #0x7F
            if (C) { CLC return; }
            INY
            LDA [ZP.IDX], Y
            CMP Screen.currentAttributes
            if (NZ) { CLC return; }
            INY
            DEX
            if (Z) { break; }
        }
        LDA sbTermCol
        ASL A
        TAY
        LDX msbGap
        loop
        {
            LDA [ZP.IDX], Y
            PHX
            Serial.WriteChar(); // munts X
            PLX
            INY
            INY
            DEX
            if (Z) { break; }
        }
        SEC
    }
    
    // ScrollUp should only be called if there are no dirty bits in the buffer!
    // A = background colour for last row
    ScrollUp()
    {
        ASL A ASL A ASL A
        STA ZP.TEMP
        
        Suspend();
        
        // Start at beginning of buffer
        LDA sbBufferL
        STA ZP.IDXL
        LDA sbBufferH
        STA ZP.IDXH
        
        // Calculate total cells = width * height into IDY
        calculateBufferSize();
        LDA sbOffsetL
        STA ZP.IDYL
        LDA sbOffsetH
        STA ZP.IDYH
        // byte size / 2 -> cell size 
        LSR ZP.IDYH
        ROR ZP.IDYL
        
        // Substract last row
        SEC
        LDA ZP.IDYL
        SBC sbWidth
        STA ZP.IDYL
        LDA ZP.IDYH
        SBC #0
        STA ZP.IDYH
        
        loop
        {
            LDA sbWidth
            ASL // sbWidth x2
            TAY
            
            // source cell
            LDA [ZP.IDX], Y
            AND # charMask
            STA sbCharacter
            INY 
            LDA [ZP.IDX], Y
            STA sbAttribute
            
            // destination cell
            LDX #1
            LDA [ZP.IDX]
            AND # charMask
            CMP sbCharacter
            if (Z)
            {
                LDY #1
                LDA [IDX], Y
                CMP sbAttribute
                if (Z)
                {
                    // no change
                    LDX #0
                }
            }
            CPX #0
            if (NZ)
            {
                LDA sbCharacter
                ORA # dirtyBit
                STA [ZP.IDX]
                LDA sbAttribute
                LDY #1
                STA [ZP.IDX], Y
            }
            
            Shared.IncIDX();
            Shared.IncIDX();
            Shared.DecIDY();
            LDA ZP.IDYH
            ORA ZP.IDYL
            if (Z) { break; }
        } // loop
        
        // last row
        LDX sbWidth
        loop
        {
            LDA #' '
            ORA # dirtyBit
            STA [ZP.IDX]
            
            LDY #1
            LDA ZP.TEMP
            STA [ZP.IDX], Y
        
            
            Shared.IncIDX();
            Shared.IncIDX();
            DEX
            if (Z) { break; }
        }
        
        Resume();
    }
    
    // ScrollDown should only be called if there are no dirty bits in the buffer!
    // A = background colour for first row
    ScrollDown()
    {
        ASL A ASL A ASL A
        STA ZP.TEMP
        
        Suspend();
        
        LDA #0
        LDY sbHeight
        DEY
        calculateOffset();
        LDA sbOffsetL
        STA ZP.IDYL
        LDA sbOffsetH
        STA ZP.IDYH
        CLC
        LDA sbBufferL
        ADC sbOffsetL
        STA ZP.IDXL
        LDA sbBufferH
        ADC sbOffsetH
        STA ZP.IDXH
        
        // Back up by 2 bytes to point to last cell(on the 2nd last row)
        Shared.DecIDX();
        Shared.DecIDX();
        
        // Calculate cells to process = (height-1) * width
        // byte size / 2 -> cell size 
        LSR ZP.IDYH
        ROR ZP.IDYL
        
        loop
        {
            // source cell
            LDA [ZP.IDX]
            AND # charMask
            STA sbCharacter
            LDY #1 
            LDA [ZP.IDX], Y
            STA sbAttribute
            
            // destination cell (next row down)
            LDA sbWidth
            ASL // sbWidth x2
            TAY
            
            LDX #1
            LDA [ZP.IDX], Y
            AND # charMask
            CMP sbCharacter
            if (Z)
            {
                INY
                LDA [ZP.IDX], Y
                CMP sbAttribute
                if (Z)
                {
                    // no change
                    LDX #0
                }
            }
            CPX #0
            if (NZ)
            {
                LDA sbWidth
                ASL // sbWidth x2
                TAY
                LDA sbCharacter
                ORA # dirtyBit
                STA [ZP.IDX], Y
                LDA sbAttribute
                INY
                STA [ZP.IDX], Y
            }
            
            // Move backwards by one cell
            Shared.DecIDX();
            Shared.DecIDX();
            
            Shared.DecIDY();
            LDA ZP.IDYH
            ORA ZP.IDYL
            if (Z) { break; }
        } // loop
        
        // Clear first row
        LDX sbWidth
        LDY #0
        loop
        {
            LDA #' '
            ORA # dirtyBit
            STA [sbBuffer], Y
            
            INY
            LDA ZP.TEMP
            STA [sbBuffer], Y
            INY
            
            DEX
            if (Z) { break; }
        }
        
        Resume();
    }
    
    DumpBuffer()  // Debug routine - hex dump of buffer
    {
        // Save cursor position
        LDA CursorCol
        PHA
        LDA CursorRow
        PHA
        
        Screen.Reset();
        // Start at screen position 0,15
        LDA #0
        LDY #15
        Screen.GotoXY();
        
        // Start at beginning of buffer
        LDA sbBufferL
        STA ZP.IDXL
        LDA sbBufferH
        STA ZP.IDXH
        
        // Row counter
        STZ sbRow
        
        loop
        {
            // Print row number
            LDA sbRow
            Print.Hex();
            LDA #':'
            Print.Char();
            LDA ZP.IDXH
            Print.Hex();
            LDA ZP.IDXL
            Print.Hex();
            Print.Space();
            
            // Column counter
            STZ sbCol
            
            loop
            {
                // Read and print character byte (with dirty bit)
                LDA [ZP.IDX]
                Print.Hex();
                Print.Space();
                
                // Read and print attribute byte
                LDY #1
                LDA [ZP.IDX], Y
                STA ZP.TEMP
                AND #0b11000000
                LSR A LSR A LSR A LSR A LSR A LSR A 
                ADC #'0'
                Print.Char();                
                Print.Space();
                
                LDA ZP.TEMP
                AND #0b00111000
                LSR A LSR A LSR A
                ADC #'0'
                Print.Char();                
                Print.Space();
                
                LDA ZP.TEMP
                AND #0b00000111
                ADC #'0'
                Print.Char();
                Print.Space();                
                
                
                // Move to next cell
                Shared.IncIDX();
                Shared.IncIDX();
                
                // Next column
                INC sbCol
                LDA sbCol
                CMP sbWidth
                if (Z) { break; }
            }
            
            // New line
            Print.NewLine();
            
            // Next row
            INC sbRow
            LDA sbRow
            CMP sbHeight
            if (Z) { break; }
        }
        
        // Restore cursor
        PLY
        PLA
        Screen.GotoXY();
    }
}


unit View
{
    
    // Zero page allocation
    const byte vwSlots = 0xA0;
    
    // View state
    const byte vwScreenCols = vwSlots+0;     // Screen width (80)
    const byte vwScreenRows = vwSlots+1;     // Screen height, less the status line (29)
    const byte vwCurrentRow = vwSlots+2;     // Current cursor row on screen (0-28)
    const byte vwCurrentCol = vwSlots+3;     // Current cursor column in the line (on screen: minus vwLeftCol)
    const uint vwTopLine = vwSlots+4;        // First visible line number
    const byte vwTopLineL = vwSlots+5;
    const byte vwTopLineH = vwSlots+6;
    const uint vwLineCount = vwSlots+7;      // Total lines in document
    const byte vwLineCountL = vwSlots+8;
    const byte vwLineCountH = vwSlots+9;
    
    // Temporary workspace
    const uint vwPos = vwSlots+10;            // Current position in text
    const byte vwPosL = vwSlots+10;
    const byte vwPosH = vwSlots+11;
    
    const uint vwLeafTemp  = vwSlots+12;     // used only in leaf methods
    const byte vwLeafTempL = vwSlots+12;
    const byte vwLeafTempH = vwSlots+13;
        
    const uint vwSkipCount  = vwSlots+14;     // used only in Render
    const byte vwSkipCountL = vwSlots+14;
    const byte vwSkipCountH = vwSlots+15;
    
    const byte vwLeftCol   = 0xD7;            // First text column shown: long lines scroll sideways

    const byte vwCurCol    = vwLeafTempL;
    const byte vwCurRowL   = vwLeafTempH;
    const byte vwCurRowH   = vwSkipCount;
    
    
    const string memoryMsg = "Out of memory in View!\n";
    const string rowLabel  = "Ln:";
    const string colLabel  = "  Ch:";
    
    const byte viewWidth              = 80;
    const byte viewHeight             = Limits.ScreenRows;
    const byte statusAreaHeight       = 1;
    const byte positionIndicatorWidth = 20;
    
    // Initialize View
    Initialize()
    {
        // Save screen dimensions
        LDA # viewWidth
        STA vwScreenCols
        LDA # (viewHeight - statusAreaHeight)
        STA vwScreenRows
        
        // Initialize ScreenBuffer
        LDA # viewWidth
        LDY # viewHeight  // Full screen including status line
        ScreenBuffer.Initialize();
        if (NC)
        {
            LDA #(memoryMsg % 256)
            STA ZP.STRL
            LDA #(memoryMsg / 256)
            STA ZP.STRH
            Print.String();
            CLC
            return;
        }
                
        // Initialize view state
        STZ vwCurrentRow
        STZ vwCurrentCol
        STZ vwLeftCol
        STZ vwTopLineL
        STZ vwTopLineH
        STZ vwLineCountL
        STZ vwLineCountH
        
        SEC  // Success
    }
    ApplyGapBuffer()
    {
        // Initialize view state
        STZ vwCurrentRow
        STZ vwCurrentCol
        STZ vwLeftCol
        STZ vwTopLineL
        STZ vwTopLineH
        
        // Count lines in the loaded text
        CountLines();
        
        // Initial render: Render() draws every cell of the text rows, so only the
        // status row needs clearing (cells that do not change are not sent again)
        ScreenBuffer.Suspend();
        LDA vwScreenRows
        ScreenBuffer.ClearFrom();
        Render();
        ScreenBuffer.Resume();
    }
    
    // Cleanup
    Dispose()
    {
        GapBuffer.Dispose();
        ScreenBuffer.Dispose();
    }
    
    
    // Count lines in the document
    CountLines()
    {
        LDA GapBuffer.GapValueL
        PHA
        LDA GapBuffer.GapValueH
        PHA
        
        STZ vwLineCountL
        STZ vwLineCountH
        INC vwLineCountL  // Start with 1 line
        
        GapBuffer.GetCharAtFastPrep();
        
        // Scan for newlines
        STZ vwPosL
        STZ vwPosH
        
        loop
        {
            // Check if at end
            LDA vwPosH
            CMP FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP FastLengthL
            }
            if (C) { break; }  // pos >= length
            
            // Get character
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Check for newline
            CMP #'\n'
            if (Z)
            {
                INC vwLineCountL
                if (Z) { INC vwLineCountH }
            }
            
            // Next position
            INC vwPosL
            if (Z) { INC vwPosH }
        }
        
        PLA
        STA GapBuffer.GapValueH
        PLA
        STA GapBuffer.GapValueL
    }
    
    // Get cursor's logical position in GapBuffer
    // Output: GapBuffer.GapValue = logical cursor position in document stream
    GetCursorPosition()
    {
        // Calculate target row (absolute in document)
        CLC
        LDA vwTopLineL
        ADC vwCurrentRow
        STA ZP.ACCL
        LDA vwTopLineH
        ADC #0
        STA ZP.ACCH
        
        GapBuffer.GetCharAtFastPrep();
        
        // Start at beginning of document
        STZ vwPosL
        STZ vwPosH
        STZ vwCurCol
        STZ vwCurRowL
        STZ vwCurRowH
        
        // Walk through document
        loop
        {
            // Check if we're at target position
            LDA vwCurRowL
            CMP ZP.ACCL // absolute target row L
            if (Z)
            {
                LDA vwCurRowH
                CMP ZP.ACCH // absolute target row H
                if (Z)
                {
                    LDA vwCurCol
                    CMP vwCurrentCol // col target
                    if (Z)
                    {
                        // Found it (0-based : don't count the last character)
                        break;
                    }
                }
            }
            
            // Check if at end of document
            LDA vwPosH
            CMP FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP FastLengthL
            }
            if (C)
            {
                // At EOF
                break;
            }
            
            // Get character at current position
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Update row/column based on character
            CMP #'\n'
            if (Z)
            {
                // Newline - next row, column 0
                INC vwCurRowL
                if (Z) { INC vwCurRowH }
                STZ vwCurCol
            }
            else
            {
                // Regular character - next column
                INC vwCurCol
            }
            
            // Always advance position
            INC vwPosL
            if (Z) { INC vwPosH }
        }
        
        // Return position in GapBuffer.GapValue
        LDA vwPosL
        STA GapBuffer.GapValueL
        LDA vwPosH
        STA GapBuffer.GapValueH
    }
    
    
    // Set cursor position from logical position in GapBuffer
    // Input: GapBuffer.GapValue = target position in document
    // Output: Updates vwCurrentRow, vwCurrentCol, and vwTopLine if needed
    SetCursorPosition()
    {
        PHX // X=1 means render
        
        // Save target position
        LDA GapBuffer.GapValueL
        STA ZP.ACCL
        LDA GapBuffer.GapValueH
        STA ZP.ACCH
        
        GapBuffer.GetCharAtFastPrep();
     
        // Clamp target to text length if beyond EOF
        LDA ZP.ACCH
        CMP FastLengthH
        if (Z)  // target.H == length.H
        {
            LDA ZP.ACCL
            CMP FastLengthL
        }
        if (C)  // target.L >= length.L
        {
            LDA FastLengthL
            STA ZP.ACCL
            LDA FastLengthH
            STA ZP.ACCH
        }
        
        // Start at beginning of document
        STZ vwPosL
        STZ vwPosH
        STZ vwCurCol
        STZ vwCurRowL
        STZ vwCurRowH
        
        // Walk through document to find target position
        loop
        {
            // Check if we've reached target position
            LDA vwPosH
            CMP ZP.ACCH
            if (Z)
            {
                LDA vwPosL
                CMP ZP.ACCL
            }
            if (C)  // pos >= target
            {
                // Found it
                break;
            }
            
            // Check if at end of document (shouldn't happen due to clamping)
            LDA vwPosH
            CMP FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP FastLengthL
            }
            if (C)
            {
                // At EOF
                break;
            }
            
            // Get character at current position
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Update row/column based on character
            CMP #'\n'
            if (Z)
            {
                // Newline - next row, column 0
                INC vwCurRowL
                if (Z) { INC vwCurRowH }  // Fixed: check Z not C
                STZ vwCurCol
            }
            else
            {
                // Regular character - next column
                INC vwCurCol
            }
            
            // Advance position
            INC vwPosL
            if (Z) { INC vwPosH }
        }
        
        // Now vwCurRow contains absolute row, vwCurCol contains column
        // Check if row is visible on screen
        
        loop
        {
            // Check if row < vwTopLine (scrolled off top)
            LDA vwCurRowH
            CMP vwTopLineH
            if (C)  // row.H >= topLine.H
            {
                if (Z)  // row.H == topLine.H
                {
                    LDA vwCurRowL
                    CMP vwTopLineL
                    if (NC)  // row.L < topLine.L
                    {
                        // Row is above viewport - scroll up
                        LDA vwCurRowL
                        STA vwTopLineL
                        LDA vwCurRowH
                        STA vwTopLineH
                        STZ vwCurrentRow
                        
                        LDX #1 // Render
                        break;
                    }
                }
                // else row.H > topLine.H, so row is below topLine
            }
            else  // row.H < topLine.H
            {
                // Row is above viewport - scroll up
                LDA vwCurRowL
                STA vwTopLineL
                LDA vwCurRowH
                STA vwTopLineH
                STZ vwCurrentRow
                
                LDX #1  // Render
                break;
            }
            
            // Check if row >= vwTopLine + vwScreenRows (scrolled off bottom)
            CLC
            LDA vwTopLineL
            ADC vwScreenRows
            STA ZP.IDYL  // Reuse IDY for bottom limit
            LDA vwTopLineH
            ADC #0
            STA ZP.IDYH
            
            LDA vwCurRowH
            CMP ZP.IDYH
            if (C)  // row.H >= bottom.H
            {
                if (Z)  // row.H == bottom.H
                {
                    LDA vwCurRowL
                    CMP ZP.IDYL
                    if (NC)  // row.L < bottom.L
                    {
                        // Row is visible - calculate screen row
                        SEC
                        LDA vwCurRowL
                        SBC vwTopLineL
                        STA vwCurrentRow
                        
                        LDX #0  // Update
                        break;
                    }
                }
                // Row is below viewport - scroll down
                
                // New topLine = row - (screenRows - 1)
                SEC
                LDA vwCurRowL
                SBC vwScreenRows
                STA vwTopLineL
                LDA vwCurRowH
                SBC #0
                STA vwTopLineH
                
                INC vwTopLineL  // +1 because we subtracted screenRows but want row visible
                if (Z) { INC vwTopLineH }
                
                // Cursor at bottom of screen
                LDA vwScreenRows
                DEC A
                STA vwCurrentRow
                
                LDX #1 // Render
            }
            else  // row.H < bottom.H, so row is visible
            {
                // Row is visible - calculate screen row
                SEC
                LDA vwCurRowL
                SBC vwTopLineL
                STA vwCurrentRow
                
                LDX #0  // Update
            }
            break;
        } // loop
        
        // force Render?
        PLY
        CPY #1
        if (Z)
        {
            LDX #1
        }
        
        // Set column
        LDA vwCurCol
        STA vwCurrentCol
        CPX #1
        if (Z)
        {
            View.Render();
        }
        else
        {
            View.Update();
        }
    }
    
    // Helper: Get length of current line (topLine + currentRow)
    getCurrentLineLength()  // Returns length in A (capped at 255)
    {
        // Calculate which document line we're on
        CLC
        LDA vwTopLineL
        ADC vwCurrentRow
        STA ZP.ACCL
        LDA vwTopLineH
        ADC #0
        STA ZP.ACCH
        
        // Find start of current line
        STZ vwPosL
        STZ vwPosH
        
        // Skip to current line if not first
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (NZ)
        {
            STZ vwSkipCountL
            STZ vwSkipCountH
            
            loop
            {
                LDA vwSkipCountH
                CMP ZP.ACCH
                if (Z)
                {
                    LDA vwSkipCountL
                    CMP ZP.ACCL
                }
                if (C) { break; }
                
                findNextNewline();// uses vwLeafTemp
                
                INC vwSkipCountL
                if (Z) { INC vwSkipCountH }
            }
        }
        
        // Now count characters on this line
        GapBuffer.GetCharAtFastPrep();
        
        LDX #0  // Character counter
        loop
        {
            // Check if at end of text
            LDA vwPosH
            CMP FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP FastLengthL
            }
            if (C) { break; }
            
            // Get character
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Check for newline
            CMP #'\n'
            if (Z) { break; }
            
            INX
            
            // Advance position
            INC vwPosL
            if (Z) { INC vwPosH }
            
            // Cap at the most a column can be
            CPX #255
            if (Z) { break; }
        }
        
        TXA  // Return length in A
    }
    
    Redraw()
    {
        ScreenBuffer.Redraw();
    }
    
    // Render the current view
    Render()
    {
        scrollToCursor();
        ScreenBuffer.Suspend();
        
        // Start at top of viewport
        STZ vwPosL
        STZ vwPosH
        
        STZ vwSkipCountL
        STZ vwSkipCountH
        
#ifdef HOPPER_EDIT
        STZ Highlight.Flags   // the top of the text is not in a comment
        hlSetLang();
#endif

        // Find start of top visible line
        LDA vwTopLineL
        ORA vwTopLineH
        if (NZ)
        {
            // Skip to start of top line
            loop
            {
                // Check if reached target line
                LDA vwSkipCountH
                CMP vwTopLineH
                if (Z)
                {
                    LDA vwSkipCountL
                    CMP vwTopLineL
                }
                if (C)
                {
                    break;  // temp >= topLine
                }
                
                // Find next newline
#ifdef HOPPER_EDIT
                hlSkipLine();      // vwPos = just past the newline, block comments followed
#else
                findNextNewline(); // vwPos = just past the newline
#endif
                
                // Count the line
                INC vwSkipCountL
                if (Z) { INC vwSkipCountH }
            }
        }
                
        GapBuffer.GetCharAtFastPrep();
        
#ifdef HOPPER_EDIT
        // Render visible lines, in colour (and the block inverse)
        LDY #0  // Screen row
        loop
        {
            PHY
            LDA #0
            ScreenBuffer.GotoXY();
            hlRenderLine();
            PLY
            INY
            CPY vwScreenRows
            if (C) { break; }  // row >= screenRows
        }
#else
#ifdef UNIVERSAL
        LDA #0b00000100
        AND Edit.EditorFlags
        if (Z)
        {
            // Render visible lines (no block active)
            LDY #0  // Screen row
            loop
            {
                PHY
                
                // Position cursor at start of line
                LDA #0
                ScreenBuffer.GotoXY();
                
                // Render one line
                renderLine();
                
                PLY
                INY
                CPY vwScreenRows
                if (C) { break; }  // row >= screenRows
            }
        }
        else
        {
            // Render visible lines (block active)
            LDY #0  // Screen row
            loop
            {
                PHY
                
                // Position cursor at start of line
                LDA #0
                ScreenBuffer.GotoXY();
                
                // Render one line
                renderLineWithBlock();
                
                PLY
                INY
                CPY vwScreenRows
                if (C) { break; }  // row >= screenRows
            }
        }
#else        
        if (BBR2, Edit.EditorFlags) 
        {
            // Render visible lines (no block active)
            LDY #0  // Screen row
            loop
            {
                PHY
                
                // Position cursor at start of line
                LDA #0
                ScreenBuffer.GotoXY();
                
                // Render one line
                renderLine();
                
                PLY
                INY
                CPY vwScreenRows
                if (C) { break; }  // row >= screenRows
            }
        }
        else
        {
            // Render visible lines (block active)
            LDY #0  // Screen row
            loop
            {
                PHY
                
                // Position cursor at start of line
                LDA #0
                ScreenBuffer.GotoXY();
                
                // Render one line
                renderLineWithBlock();
                
                PLY
                INY
                CPY vwScreenRows
                if (C) { break; }  // row >= screenRows
            }
        }
#endif        
#endif
        
        ScreenBuffer.Resume();
        
        // Position cursor
        View.UpdatePosition(); // render position change
    }
    
    Update()
    {
        UpdatePosition();  // the status, then the cursor
    }
    
    // The terminal's cursor to the text cursor (its column less the columns scrolled off the left).
    gotoCursor()
    {
        LDA vwCurrentCol
        SEC
        SBC vwLeftCol
        LDY vwCurrentRow
        ScreenBuffer.GotoXY();
    }
    
    // Skips the first vwLeftCol characters of the line at vwPos (not past its newline).
    skipLeftColumns()
    {
        LDY vwLeftCol
        loop
        {
            CPY #0
            if (Z) { break; }
            LDA vwPosH
            CMP GapBuffer.FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP GapBuffer.FastLengthL
            }
            if (C) { break; }  // pos >= length
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            CMP #'\n'
            if (Z) { break; }  // the line ends left of the view
            INC vwPosL
            if (Z) { INC vwPosH }
            DEY
        }
    }
    
    // Keeps the cursor's column on screen: scrolls sideways when it goes past either edge.
    // C set when vwLeftCol changed (the text must be rendered again).
    scrollToCursor()
    {
        LDA vwCurrentCol
        CMP vwLeftCol
        if (NC)  // col < leftCol: back to the left edge when it fits, else 20 columns to its left
        {
            CMP vwScreenCols
            if (C)
            {
                SEC
                SBC #20
            }
            else
            {
                LDA #0
            }
            STA vwLeftCol
            SEC
            return;
        }
        SEC
        SBC vwLeftCol
        CMP vwScreenCols
        if (C)  // col >= leftCol + screenCols: put it at screen column 59
        {
            LDA vwCurrentCol
            SEC
            SBC #59
            STA vwLeftCol
            SEC
            return;
        }
        CLC
    }
    
    // Find next newline from current vwPos position
    // Input:  vwPos = starting position to search from
    // Output: vwPos = position of the newline character (NOT past it!)
    //         A = '\n' if newline found, or last char if EOF reached
    // Note:   Scans forward from vwPos until '\n' or EOF is found
    //         Leaves vwPos pointing AT the newline, not AFTER it
    findNextNewline()
    {
        GapBuffer.GetCharAtFastPrep();
        
        loop
        {
            // Check if at end
            LDA vwPosH
            CMP FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP FastLengthL
            }
            if (C) { break; }  // pos >= length
            
            // Get character
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Advance position
            INC vwPosL
            if (Z) { INC vwPosH }
            
            // Check for newline
            CMP #'\n'
            if (Z) { break; }
        }
    }
    
    
    // Helper: Check if current vwPos is within block
    // Input: vwPos = current position
    // Output: C set if within block, clear if not
    isPositionInBlock()
    {
        // Check vwPos >= BlockStart
        LDA vwPosH
        CMP Edit.BlockStartH
        if (Z)  // vwPos.H == BlockStart.H
        {
            LDA vwPosL
            CMP Edit.BlockStartL
        }
        if (NC) { CLC return; }  // vwPos < BlockStart
        
        // vwPos >= BlockStart, now check upper bound
        
        // Check vwPos < BlockEnd
        LDA vwPosH
        CMP Edit.BlockEndH
        if (Z)  // High bytes equal
        {
            LDA vwPosL
            CMP Edit.BlockEndL
        }
        if (NC)  // vwPos < BlockEnd
        {
            SEC  // In block
            return;
        }
        CLC  // Not in block
    }
    
    // Render one line with block highlighting
    // Warning: assumes GapBuffer.GetCharAtFastPrep() has been called before entering
    renderLineWithBlock()
    {
        ScreenBuffer.CharFastPrep();  // Sets up msbAttribute
        skipLeftColumns();
        
        LDX #0  // Column counter
        loop
        {
            // Check if at end of document
            LDA vwPosH
            CMP GapBuffer.FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP GapBuffer.FastLengthL
            }
            if (C) { break; }  // pos >= length
            
            // Check if position is in block
            isPositionInBlock();
            if (C)  // In block
            {
                // Inverse On
                LDA ScreenBuffer.msbAttribute
                ORA # Attribute.Inverse
                STA ScreenBuffer.msbAttribute
            }
            else
            {
                // Inverse Off
                LDA ScreenBuffer.msbAttribute
                AND # 0b01111111
                STA ScreenBuffer.msbAttribute
            }
            
            // Get character
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast(); // -> A
            
            // Advance position
            INC vwPosL
            if (Z) { INC vwPosH }
            
            // Check for newline
            CMP #'\n'
            if (Z) { break; }
            
            // Check if at right edge
            CPX vwScreenCols
            if (C)  // col >= screenCols: the rest of a long line is not shown
            {
                findNextNewline();
                break;
            }
                       
            // Display character
            ScreenBuffer.CharFast();
            INX
        }
        
        // Inverse Off
        LDA ScreenBuffer.msbAttribute
        AND # 0b01111111
        STA ScreenBuffer.msbAttribute
        
        // Fill the remainder of the line with spaces
        ScreenBuffer.CharFastFill();
    }
    
    // Render one line from current vwPos
    // Warning: assumes GapBuffer.GetCharAtFastPrep() has been called before entering
    renderLine()
    {
        ScreenBuffer.CharFastPrep();
        skipLeftColumns();
        
        LDX #0  // Column counter
        loop
        {
            // Check if at end of document
            LDA vwPosH
            CMP GapBuffer.FastLengthH
            if (Z)
            {
                LDA vwPosL
                CMP GapBuffer.FastLengthL
            }
            if (C)
            {
                break;   // pos >= length
            }
            
            // Get character
            LDA vwPosL
            STA GapBuffer.GapValueL
            LDA vwPosH
            STA GapBuffer.GapValueH
            GapBuffer.GetCharAtFast();
            
            // Advance position
            INC vwPosL
            if (Z) { INC vwPosH }
            
            // Check for newline
            CMP #'\n'
            if (Z)
            {
                break;
            }
            
            // Check if at right edge
            CPX vwScreenCols
            if (C)  // col >= screenCols: the rest of a long line is not shown
            {
                findNextNewline();
                break;
            }
            
            // Display character
            ScreenBuffer.CharFast();
            INX
        }
        
        // fill the remainder of the line with ' '
        ScreenBuffer.CharFastFill();
    }
    
    // Helper: Constrain cursor column to current line length
    constrainCursorColumn()
    {
        // Get current line length
        getCurrentLineLength();  // Returns length in A
        
        // If cursor is beyond line length, move it to end of line
        CMP vwCurrentCol
        if (NC)  // length < currentCol
        {
            // Set cursor to end of line (length)
            STA vwCurrentCol
        }
        // else currentCol is valid, leave it alone
    }
    
    CursorUp()
    {
        loop
        {
            LDA vwCurrentRow
            if (NZ)
            {
                // Move up on screen
                DEC vwCurrentRow
                constrainCursorColumn();
            }
            else
            {
                // At top of screen, scroll up if possible
                LDA vwTopLineL
                ORA vwTopLineH
                if (NZ)
                {
                    // Scroll up
                    LDA vwTopLineL
                    if (Z) { DEC vwTopLineH }
                    DEC vwTopLineL
                    constrainCursorColumn();
                    
                    View.Render();
                    break;
                }
            }
            
            View.UpdatePosition(); // render position change
            
            break;
        } // loop
    }
    
    CursorDown()
    {
        loop
        {
            // Check if at last line of document
            CLC
            LDA vwTopLineL
            ADC vwCurrentRow
            STA ZP.ACCL
            LDA vwTopLineH
            ADC #0
            STA ZP.ACCH
            
            // Increment to get next line
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            
            // Check if next line exists
            LDA ZP.ACCH
            CMP vwLineCountH
            if (Z)
            {
                LDA ZP.ACCL
                CMP vwLineCountL
            }
            if (C) 
            {
                break;  // nextLine >= lineCount
            }
            
            // Move down
            INC vwCurrentRow
            LDA vwCurrentRow
            CMP vwScreenRows
            if (C)  // row >= screenRows
            {
                // At bottom of screen, scroll down
                DEC vwCurrentRow
                INC vwTopLineL
                if (Z) { INC vwTopLineH }
                
                constrainCursorColumn();
                View.Render();
                break;
            }
            
            constrainCursorColumn();
            View.UpdatePosition(); // render position change
            
            break;
        } // loop
    }
    
    CursorLeft()
    {
        loop
        {
            LDA vwCurrentCol
            if (Z)
            {
                // Already at column 0
                break;
            }
            
            DEC vwCurrentCol
            break;
        }
        
        View.UpdatePosition(); // render position change
    }
    
    CursorRight()
    {
        loop
        {
            // Get current line length -> A
            getCurrentLineLength();
            
            // Check if can move right
            CMP vwCurrentCol
            if (NC)     // lineLength < currentCol (includes equal due to 0-indexing)
            {
                break;  // Can't move right
            }
            if (Z)      // lineLength == currentCol  
            {
                break;  // At end of line
            }
            
            INC vwCurrentCol
            break;
        }
        
        View.UpdatePosition(); // render position change
    }
    
    // Move cursor to beginning of current line
    CursorHome()
    {
        STZ vwCurrentCol
        View.UpdatePosition(); // render position change
    }
    
    // Move cursor to end of current line
    CursorEnd()
    {
        // Get current line length
        getCurrentLineLength();  // Returns length in A
        
        STA vwCurrentCol
        
        View.UpdatePosition(); // render position change
    }
    
        

    // Move up one page
    PageUp()
    {
        loop
        {
            // Can scroll a full page
            SEC
            LDA vwTopLineL
            SBC vwScreenRows
            STA vwTopLineL
            LDA vwTopLineH
            SBC #0
            STA vwTopLineH
            if (MI)
            {
                STZ vwTopLineL
                STZ vwTopLineH
            }
            
            constrainCursorColumn();
            View.Render();
            break;
        }
        
        View.UpdatePosition(); // render position change
    }
    
    // Move down one page
    PageDown()
    {
        loop
        {
            // Calculate maximum valid TopLine (LineCount - screenRows)
            SEC
            LDA vwLineCountL
            SBC vwScreenRows
            STA ZP.ACCL
            LDA vwLineCountH
            SBC #0
            STA ZP.ACCH
            if (MI)  // Document shorter than screen
            {
                STZ ZP.ACCL
                STZ ZP.ACCH
            }
            
            // Add screenRows to TopLine
            CLC
            LDA vwTopLineL
            ADC vwScreenRows
            STA vwTopLineL
            LDA vwTopLineH
            ADC #0
            STA vwTopLineH
            
            // Clamp to maximum if exceeded
            LDA vwTopLineH
            CMP ZP.ACCH
            if (Z)
            {
                LDA vwTopLineL
                CMP ZP.ACCL
            }
            if (C)  // TopLine >= maximum
            {
                LDA ZP.ACCL
                STA vwTopLineL
                LDA ZP.ACCH
                STA vwTopLineH
            }
            
            constrainCursorColumn();
            View.Render();
            break;
        }
        
        View.UpdatePosition(); // render position change
    }
    
    // Move cursor to block start position
    CursorBlockStart()
    {
        // Check if block is active (defensive)
#ifdef UNIVERSAL
        LDA #0b00000100
        AND Edit.EditorFlags
        if (Z) { return; }
#else        
        if (BBR2, Edit.EditorFlags) { return; }
#endif        
        
        // Load block start position into GapValue
        LDA Edit.BlockStartL
        STA GapBuffer.GapValueL
        LDA Edit.BlockStartH
        STA GapBuffer.GapValueH
        
        // Move cursor to that position (handles scrolling if needed)
        LDX #1  // Force render
        SetCursorPosition();
    }
    
    // Move cursor to block end position
    CursorBlockEnd()
    {
        // Check if block is active (defensive)
#ifdef UNIVERSAL
        LDA #0b00000100
        AND Edit.EditorFlags
        if (Z) { return; }
#else        
        if (BBR2, Edit.EditorFlags) { return; }
#endif
        
        // Load block end position into GapValue
        LDA Edit.BlockEndL
        STA GapBuffer.GapValueL
        LDA Edit.BlockEndH
        STA GapBuffer.GapValueH
        
        // Move cursor to that position (handles scrolling if needed)
        LDX #1  // Force render
        SetCursorPosition();
    }
    
    // Move cursor to top of file (first line, first column)
    CursorTop()
    {
        // Set viewport to top of document
        STZ vwTopLineL
        STZ vwTopLineH
        
        // Position cursor at top-left
        STZ vwCurrentRow
        STZ vwCurrentCol
        
        // Redraw screen from the top
        Render();
    }
    
    // Move the cursor to the start of a line (for "edit file line")
    // Input: ZP.ACC = the line, 1 based (past the end: the last line)
    CursorLine()
    {
        LDA ZP.ACCL                     // 0 based
        ORA ZP.ACCH
        if (NZ)
        {
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        LDA ZP.ACCH                     // past the last line: the last line
        CMP vwLineCountH
        if (Z)
        {
            LDA ZP.ACCL
            CMP vwLineCountL
        }
        if (C)
        {
            LDA vwLineCountL
            STA ZP.ACCL
            LDA vwLineCountH
            STA ZP.ACCH
            LDA ZP.ACCL
            ORA ZP.ACCH
            if (NZ)
            {
                LDA ZP.ACCL
                if (Z) { DEC ZP.ACCH }
                DEC ZP.ACCL
            }
        }
        STZ vwCurrentCol
        LDA ZP.ACCH                     // on the first screen: from the top
        if (Z)
        {
            LDA ZP.ACCL
            CMP vwScreenRows
            if (NC)
            {
                STA vwCurrentRow
                STZ vwTopLineL
                STZ vwTopLineH
                Render();
                return;
            }
        }
        LDA vwScreenRows                // otherwise in the middle of the screen
        LSR A
        STA vwCurrentRow
        SEC
        LDA ZP.ACCL
        SBC vwCurrentRow
        STA vwTopLineL
        LDA ZP.ACCH
        SBC #0
        STA vwTopLineH
        Render();
    }

    // Move cursor to bottom of file (last line)
    CursorBottom()
    {
        loop
        {
            // Check if document fits entirely on screen
            LDA vwLineCountH
            if (Z)  // High byte is 0
            {
                LDA vwLineCountL
                CMP vwScreenRows
                if (NC)  // lineCount < screenRows
                {
                    // Document fits on screen
                    // Keep vwTopLine at 0
                    STZ vwTopLineL
                    STZ vwTopLineH
                    
                    // Position cursor at last line
                    LDA vwLineCountL
                    if (NZ)  // If not empty document
                    {
                        DEC A  // Convert to 0-based
                    }
                    STA vwCurrentRow
                    
                    // Position at beginning of last line (could change to end)
                    STZ vwCurrentCol
                    
                    Render();
                    break;
                }
            }
            
            // Document is longer than screen
            // Calculate topLine = lineCount - screenRows
            SEC
            LDA vwLineCountL
            SBC vwScreenRows
            STA vwTopLineL
            LDA vwLineCountH
            SBC #0
            STA vwTopLineH
            
            // Check for underflow (shouldn't happen but be safe)
            if (MI)
            {
                STZ vwTopLineL
                STZ vwTopLineH
            }
            
            // Position cursor at bottom of screen
            LDA vwScreenRows
            DEC A  // Last visible row (0-based)
            STA vwCurrentRow
            
            // Position at beginning of last line
            STZ vwCurrentCol
            
            // Could alternatively position at end of last line:
            // getCurrentLineLength();  // Get length of last line
            // STA vwCurrentCol        // Position at end
            
            Render();
            break;
        }
    }
    
    // Internal: Update line/col display (right side of status)
    UpdatePosition()
    {
        scrollToCursor();
        if (C)
        {
            Render();  // which comes back here with the cursor on screen
            return;
        }
        ScreenBuffer.Suspend();
        
        LDA # (viewWidth - positionIndicatorWidth)
        LDY # (viewHeight - statusAreaHeight)
        ScreenBuffer.GotoXY();
        ScreenBuffer.SetBold();
        
         // Show modified indicator if bit 0 of EditorFlags is set
#ifdef UNIVERSAL
        LDA #0b00000001
        AND Edit.EditorFlags
        if (NZ)
        {
            LDA #'*'
            ScreenBuffer.Char();
        }
        else
        {
            LDA #' '
            ScreenBuffer.Char();
        }
#else         
        if (BBS0, Edit.EditorFlags)  // Modified?
        {
            LDA #'*'
            ScreenBuffer.Char();
        }
        else
        {
            LDA #' '
            ScreenBuffer.Char();
        }
#endif
        
        // Print line
        LDA #(rowLabel / 256)
        STA ZP.STRH
        LDA #(rowLabel % 256)
        STA ZP.STRL
        ScreenBuffer.String();
        
        // Calculate document line (topLine + currentRow + 1)
        CLC
        LDA vwTopLineL
        ADC vwCurrentRow
        STA ZP.ACCL
        LDA vwTopLineH
        ADC #0
        STA ZP.ACCH
        INC ZP.ACCL
        if (Z) { INC ZP.ACCH }
        ScreenBuffer.Decimal();
        
        LDA #'/'
        ScreenBuffer.Char();
        
        // Print total lines (assumes < 256)
        LDA vwLineCountL
        STA ZP.ACCL
        LDA vwLineCountH
        STA ZP.ACCH
        ScreenBuffer.Decimal();
        
        // Print column
        LDA #(colLabel / 256)
        STA ZP.STRH
        LDA #(colLabel % 256)
        STA ZP.STRL
        ScreenBuffer.String();
        
        LDA vwCurrentCol
        INC A           // Make 1-based
        STA ZP.ACCL
        STZ ZP.ACCH
        ScreenBuffer.Decimal();
        
        ScreenBuffer.SetNotBold();
        
        // Clear to end of line
        loop
        {
            LDA ScreenBuffer.CursorCol
            CMP # viewWidth
            if (C) { break; }
            LDA #' '
            ScreenBuffer.Char();
        }
        
        // Position cursor
        gotoCursor();
        
        ScreenBuffer.Resume();
    }
    
    // Public: Clear user portion of status line (columns 0-64)
    StatusClear()
    {
        ScreenBuffer.Suspend();
        
        LDA #0
        LDY # (viewHeight - statusAreaHeight)
        ScreenBuffer.GotoXY();
        
        LDX # (viewWidth - positionIndicatorWidth)
        loop
        {
            PHX
            LDA #' '
            ScreenBuffer.Char();
            PLX
            DEX
            if (Z) { break; }
        }
        
        // Position cursor
        gotoCursor();
        
        ScreenBuffer.Resume();
    }
    StatusStringPause()  // Input: ZP.STR = string, Y = start column (0-64)
    {
        StatusString();
        LDA # 255 // 255 ms 
        Shared.LoadTopByte();
        Time.Delay();
    }
    
    // Public: Write string to status line
    StatusString()  // Input: ZP.STR = string, Y = start column (0-64)
    {
        ScreenBuffer.Suspend();
        
        TYA
        LDY # (viewHeight - statusAreaHeight)
        ScreenBuffer.GotoXY();
        ScreenBuffer.SetBold();
        
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            
            // Stop at column 65 to protect line/col area
            LDA ScreenBuffer.CursorCol
            CMP # (viewWidth - positionIndicatorWidth)
            if (C) { break; }
            
            LDA [ZP.STR], Y
            ScreenBuffer.Char();
            INY
        }
        
#ifdef UNIVERSAL
        LDA #0b00001000
        AND Edit.EditorFlags
        if (Z) // prompt mode?
        {
            // Position cursor
            gotoCursor();
        }
#else        
        if (BBR3, Edit.EditorFlags) // prompt mode?
        {
            // Position cursor
            gotoCursor();
        }
#endif
        
        ScreenBuffer.SetNotBold();
        ScreenBuffer.Resume();
    }
    
    StatusCharPause()  // Input: A = character, Y = column (0-64)
    {
        PHA
        ScreenBuffer.Suspend();
        
        TYA
        LDY # (viewHeight - statusAreaHeight)
        ScreenBuffer.GotoXY();
        
        ScreenBuffer.SetBold();
        PLA
        ScreenBuffer.Char();
        ScreenBuffer.SetNotBold();
        
        ScreenBuffer.Resume();
        
        LDA # 255 // 255 ms 
        Shared.LoadTopByte();
        Time.Delay();
    }
    
    // Public: Write character to status line
    StatusChar()  // Input: A = character, Y = column (0-64)
    {
        CPY # (viewWidth - positionIndicatorWidth)
        if (C) { return; }  // Protect line/col area
        
        ScreenBuffer.Suspend();
        
        CMP # Key.Backspace
        if (Z)
        {
            TYA
            PHA
            LDY # (viewHeight - statusAreaHeight)
            ScreenBuffer.GotoXY();
            LDA #' '
            ScreenBuffer.Char();
            
            PLA
            LDY # (viewHeight - statusAreaHeight)
            ScreenBuffer.GotoXY();
        }
        else
        {
            PHA
            TYA
            LDY # (viewHeight - statusAreaHeight)
            ScreenBuffer.GotoXY();
            PLA
            ScreenBuffer.Char();
        }
        
#ifdef UNIVERSAL
        LDA #0b00001000
        AND Edit.EditorFlags
        if (Z)
        {
            gotoCursor();
        }
#else        
        if (BBR3, Edit.EditorFlags) // prompt mode?
        {
            // Position cursor
            gotoCursor();
        }
#endif
        ScreenBuffer.Resume();
    }
    
       
#ifdef DEBUG
    // Debug helper: Dump view state
    const string viewDumpLabel = "= VIEW STATE DUMP =";
    const string cursorRowLabel = "CursRow:";
    const string cursorColLabel = "CursCol:";
    const string topLineLabel = "TopLine:";
    const string lineCountLabel = "Lines:";
    const string viewportLabel = "Viewport:";
    
    Dump()
    {
        PHX
        PHY
        
        // Save ZP.IDX
        LDA ZP.IDXL
        PHA
        LDA ZP.IDXH
        PHA
        
        Debug.Clear();
        
        // Header
        LDA #(viewDumpLabel % 256)
        STA ZP.STRL
        LDA #(viewDumpLabel / 256)
        STA ZP.STRH
        Debug.String();
        
        // Current cursor row on screen
        LDA #(cursorRowLabel % 256)
        STA ZP.STRL
        LDA #(cursorRowLabel / 256)
        STA ZP.STRH
        LDA vwCurrentRow
        Debug.LabeledByte();
        
        // Current cursor row on screen
        LDA #(cursorColLabel % 256)
        STA ZP.STRL
        LDA #(cursorColLabel / 256)
        STA ZP.STRH
        LDA vwCurrentCol
        Debug.LabeledByte();
        
        // Top visible line number
        LDA #(topLineLabel % 256)
        STA ZP.STRL
        LDA #(topLineLabel / 256)
        STA ZP.STRH
        LDA vwTopLineL
        STA ZP.ACCL
        LDA vwTopLineH
        STA ZP.ACCH
        Debug.LabeledWord();
        
        // Total line count
        LDA #(lineCountLabel % 256)
        STA ZP.STRL
        LDA #(lineCountLabel / 256)
        STA ZP.STRH
        LDA vwLineCountL
        STA ZP.ACCL
        LDA vwLineCountH
        STA ZP.ACCH
        Debug.LabeledWord();
        
        // Calculate and show viewport range (first to last visible line)
        LDA #(viewportLabel % 256)
        STA ZP.STRL
        LDA #(viewportLabel / 256)
        STA ZP.STRH
        Debug.String();
        
        // First visible line
        LDA vwTopLineL
        STA ZP.ACCL
        LDA vwTopLineH
        STA ZP.ACCH
        Debug.Word();
        
        // Calculate last visible line (topLine + screenRows - 1)
        CLC
        LDA vwTopLineL
        ADC vwScreenRows
        STA ZP.ACCL
        LDA vwTopLineH
        ADC #0
        STA ZP.ACCH
        
        // Subtract 1
        LDA ZP.ACCL
        if (Z) { DEC ZP.ACCH }
        DEC ZP.ACCL
        
        // But don't exceed lineCount - 1
        LDA ZP.ACCH
        CMP vwLineCountH
        if (Z)
        {
            LDA ZP.ACCL
            CMP vwLineCountL
        }
        if (C)  // lastVisible >= lineCount
        {
            // Use lineCount - 1
            LDA vwLineCountL
            STA ZP.ACCL
            LDA vwLineCountH
            STA ZP.ACCH
            
            LDA ZP.ACCL
            if (Z) { DEC ZP.ACCH }
            DEC ZP.ACCL
        }
        
        Debug.Word();
        
        // Restore ZP.IDX
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        
        PLY
        PLX
    }
#endif
    
    
#ifdef HOPPER_EDIT
    // he: the Hopper editor's view (Docs/HopperEditor.md). Lines are drawn in colour by the
    // pieces of Hopper they hold; the mouse places the cursor and the wheel scrolls.

    // A = the character at vwPos + Y ('\n' past the end of the text). X and Y kept.
    hlPeekY()
    {
        TYA
        CLC
        ADC vwPosL
        STA GapBuffer.GapValueL
        LDA vwPosH
        ADC #0
        STA GapBuffer.GapValueH
        GapBuffer.GetCharAtFast();
        if (Z) { LDA #'\n' }
    }

    // vwPos moves on by A characters
    hlAdvance()
    {
        CLC
        ADC vwPosL
        STA vwPosL
        if (C) { INC vwPosH }
    }

    // C set when A is a letter, a digit or '_'
    hlIsWordChar()
    {
        CMP #'_'
        if (Z) { SEC return; }
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC return; }
        hlIsLetter();
    }

    // C set when A is a letter
    hlIsLetter()
    {
        PHA
        ORA #0x20
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC) { PLA SEC return; }
        }
        PLA
        CLC
    }

    // The piece of Hopper at vwPos: its length in Highlight.TokLen (1 to 255) and its colour in
    // Highlight.TokAttr (Ident for a word not yet looked up), C clear. C set at the end of the
    // line (a newline, or the end of the text), with vwPos not moved.
    hlToken()
    {
        LDY #0
        hlPeekY();
        CMP #'\n'
        if (Z) { SEC return; }
        loop
        {
            LDA Highlight.Flags
            if (NZ)  // inside a block comment: to its */ or the end of the line
            {
                hlBlockComment();
                break;
            }
            hlPeekY();
            CMP #'/'
            if (Z)
            {
                INY
                hlPeekY();
                CMP #'/'
                if (Z)  // a comment to the end of the line
                {
                    loop
                    {
                        INY
                        if (Z) { DEY break; }
                        hlPeekY();
                        CMP #'\n'
                        if (Z) { break; }
                    }
                    LDA #Highlight.Comment
                    STA Highlight.TokAttr
                    break;
                }
                CMP #'*'
                if (Z)
                {
                    INC Highlight.Flags
                    INY
                    hlBlockComment();
                    break;
                }
                LDA #Highlight.Plain
                STA Highlight.TokAttr
                break;
            }
            CMP #'"'
            if (NZ)
            {
                CMP #0x27  // '
            }
            if (Z)  // a string or a character: to its closing quote
            {
                STA Highlight.Scratch
                loop
                {
                    INY
                    if (Z) { DEY break; }
                    hlPeekY();
                    CMP #'\n'
                    if (Z) { break; }
                    CMP Highlight.Scratch
                    if (Z) { INY break; }
                    CMP #0x5C  // backslash: the next character is part of the string
                    if (Z)
                    {
                        INY
                        if (Z) { DEY break; }
                        hlPeekY();
                        CMP #'\n'
                        if (Z) { break; }
                    }
                }
                LDA #Highlight.Str
                STA Highlight.TokAttr
                break;
            }
            CMP #'#'
            if (Z)
            {
                INY
                hlPeekY();
                hlIsLetter();
                if (C)  // #define, #ifdef, ...: looked up when it is drawn
                {
                    loop
                    {
                        INY
                        if (Z) { DEY break; }
                        hlPeekY();
                        hlIsLetter();
                        if (NC) { break; }
                    }
                    LDA #Highlight.Ident
                }
                else
                {
                    LDA #Highlight.Plain
                }
                STA Highlight.TokAttr
                break;
            }
            CMP #'0'
            if (C)
            {
                CMP #('9' + 1)
                if (NC)  // a number: 42, 0x2A, 0b101010, 1.5
                {
                    loop
                    {
                        INY
                        if (Z) { DEY break; }
                        hlPeekY();
                        CMP #'.'
                        if (Z) { continue; }
                        hlIsWordChar();
                        if (NC) { break; }
                    }
                    LDA #Highlight.Number
                    STA Highlight.TokAttr
                    break;
                }
            }
            hlIsWordChar();
            if (C)  // a word: looked up when it is drawn
            {
                loop
                {
                    INY
                    if (Z) { DEY break; }
                    hlPeekY();
                    CMP #'.'
                    if (Z)  // Hopper Assembly: a dotted name (Screen.Clear) is one word, and plain
                    {
                        LDA Highlight.Lang  // (X is the screen column)
                        if (NZ) { continue; }
                    }
                    hlIsWordChar();
                    if (NC) { break; }
                }
                LDA #Highlight.Ident
                STA Highlight.TokAttr
                break;
            }
            INY  // anything else: one character
            LDA #Highlight.Plain
            STA Highlight.TokAttr
            break;
        } // single exit
        STY Highlight.TokLen
        CLC
    }

    // A block comment from vwPos + Y: to just past its */ (which ends it) or the end of the line
    hlBlockComment()
    {
        loop
        {
            hlPeekY();
            CMP #'\n'
            if (Z) { break; }
            INY
            if (Z) { DEY break; }
            CMP #'*'
            if (Z)
            {
                hlPeekY();
                CMP #'/'
                if (Z)
                {
                    INY
                    STZ Highlight.Flags
                    break;
                }
            }
        }
        LDA #Highlight.Comment
        STA Highlight.TokAttr
    }

    // The colour of the word at vwPos (Highlight.TokLen characters) in Highlight.TokAttr, by the
    // file's language: a keyword, a type or a directive (and in .asm a condition, a register or
    // a mnemonic), else Plain. X kept.
    hlClassify()
    {
        PHX
        LDA ZP.IDXL  // ScreenBuffer's place in the row
        PHA
        LDA ZP.IDXH
        PHA
        loop
        {
            LDA Highlight.TokLen
            CMP #11
            if (C) { LDA #Highlight.Plain break; }  // longer words are none of these
            LDX #Highlight.Directive
            LDA #(Highlight.DirectiveList % 256)
            LDY #(Highlight.DirectiveList / 256)
            hlTry(); if (C) { break; }
            LDA Highlight.Lang
            if (Z)  // Hopper
            {
                LDX #Highlight.Keyword
                LDA #(Highlight.KeywordList % 256)
                LDY #(Highlight.KeywordList / 256)
                hlTry(); if (C) { break; }
                LDX #Highlight.Type
                LDA #(Highlight.TypeList % 256)
                LDY #(Highlight.TypeList / 256)
                hlTry(); if (C) { break; }
                LDA #Highlight.Plain
                break;
            }
            LDX #Highlight.Mnemonic
            LDA #(Highlight.MnemonicList % 256)
            LDY #(Highlight.MnemonicList / 256)
            hlTry(); if (C) { break; }
            LDX #Highlight.Keyword
            LDA #(Highlight.AsmKeywordList % 256)
            LDY #(Highlight.AsmKeywordList / 256)
            hlTry(); if (C) { break; }
            LDX #Highlight.Type
            LDA #(Highlight.AsmTypeList % 256)
            LDY #(Highlight.AsmTypeList / 256)
            hlTry(); if (C) { break; }
            LDX #Highlight.Register
            LDA #(Highlight.AsmRegisterList % 256)
            LDY #(Highlight.AsmRegisterList / 256)
            hlTry(); if (C) { break; }
            LDX #Highlight.Condition
            LDA #(Highlight.AsmConditionList % 256)
            LDY #(Highlight.AsmConditionList / 256)
            hlTry(); if (C) { break; }
            LDA #Highlight.Plain
            break;
        }
        STA Highlight.TokAttr
        PLA
        STA ZP.IDXH
        PLA
        STA ZP.IDXL
        PLX
    }

    // A, Y = a list, X = its colour: C set and A = X when the word at vwPos is in it
    hlTry()
    {
        STA ZP.IDXL
        STY ZP.IDXH
        PHX
        hlLookup();
        PLA
    }

    // Highlight.Lang from the file's name: 1 for a name ending .asm, else 0 (Hopper)
    hlSetLang()
    {
        STZ Highlight.Lang
        LDA Edit.currentFilenameL
        STA ZP.IDXL
        LDA Edit.currentFilenameH
        STA ZP.IDXH
        ORA ZP.IDXL
        if (Z) { return; }  // no name yet
        LDY #0
        loop
        {
            LDA [ZP.IDX], Y
            if (Z) { break; }
            INY
        }
        CPY #4
        if (NC) { return; }
        LDX #3
        loop
        {
            DEY
            LDA [ZP.IDX], Y
            ORA #0x20  // either case ('.' stays '.')
            CMP Highlight.AsmExtension, X
            if (NZ) { return; }
            DEX
            if (MI) { break; }
        }
        INC Highlight.Lang
    }

    // C set when the word at vwPos is in the list at IDX (words each followed by a space, then 0)
    hlLookup()
    {
        loop
        {
            LDA [ZP.IDX]
            if (Z) { CLC return; }
            LDY #0
            loop
            {
                hlPeekY();
                STA Highlight.Scratch
                LDA [ZP.IDX]
                CMP Highlight.Scratch
                if (NZ) { break; }
                INC ZP.IDXL
                if (Z) { INC ZP.IDXH }
                INY
                CPY Highlight.TokLen
                if (Z)
                {
                    LDA [ZP.IDX]
                    CMP #' '
                    if (Z) { SEC return; }
                    break;
                }
            }
            loop  // on to the next word
            {
                LDA [ZP.IDX]
                if (Z) { CLC return; }
                INC ZP.IDXL
                if (Z) { INC ZP.IDXH }
                CMP #' '
                if (Z) { break; }
            }
        }
    }

    // Moves vwPos past the line it is on, keeping track of block comments
    hlSkipLine()
    {
        loop
        {
            hlToken();
            if (C) { break; }
            LDA Highlight.TokLen
            hlAdvance();
        }
        LDA #1
        hlAdvance();
    }

    // Draws the line at vwPos in colour (and inverse where it is in the block), as renderLine
    // does; vwPos ends past the line. Assumes GapBuffer.GetCharAtFastPrep().
    hlRenderLine()
    {
        ScreenBuffer.CharFastPrep();
        STZ Highlight.LineCol
        LDX #0  // screen column
        loop
        {
            hlToken();
            if (C) { break; }
            LDA Highlight.TokAttr
            CMP #Highlight.Ident
            if (Z)  // a word: look it up
            {
                hlClassify();
            }
            loop  // each character of the piece
            {
                LDA Highlight.LineCol
                CMP vwLeftCol
                if (C)  // not scrolled off the left
                {
                    CPX vwScreenCols
                    if (NC)  // nor off the right
                    {
                        LDA Highlight.TokAttr
                        STA Highlight.Scratch
#ifdef UNIVERSAL
                        LDA #0b00000100
                        AND Edit.EditorFlags
                        if (NZ)
#else
                        if (BBS2, Edit.EditorFlags)
#endif
                        {
                            isPositionInBlock();
                            if (C)
                            {
                                LDA Highlight.Scratch
                                ORA # Attribute.Inverse
                                STA Highlight.Scratch
                            }
                        }
                        LDA Highlight.Scratch
                        STA ScreenBuffer.msbAttribute
                        LDY #0
                        hlPeekY();
                        ScreenBuffer.CharFast();
                        INX
                    }
                }
                INC Highlight.LineCol
                if (Z) { DEC Highlight.LineCol }  // columns past 255 count as 255
                LDA #1
                hlAdvance();
                DEC Highlight.TokLen
                if (Z) { break; }
            }
        }
        LDA #1
        hlAdvance();  // past the newline
        LDA #Highlight.Plain
        STA ScreenBuffer.msbAttribute
        ScreenBuffer.CharFastFill();
    }

    // The wheel: the text moves three lines down (up the file), the cursor staying on its line
    // while that line is on screen
    WheelUp()
    {
        LDX #3
        loop
        {
            LDA vwTopLineL
            ORA vwTopLineH
            if (Z) { break; }
            LDA vwTopLineL
            if (Z) { DEC vwTopLineH }
            DEC vwTopLineL
            INC vwCurrentRow
            LDA vwCurrentRow
            CMP vwScreenRows
            if (C) { DEC vwCurrentRow }
            DEX
            if (Z) { break; }
        }
        constrainCursorColumn();
        View.Render();
    }

    // The wheel: three lines up (down the file), while the last line is not on screen
    WheelDown()
    {
        LDX #3
        loop
        {
            CLC
            LDA vwTopLineL
            ADC vwScreenRows
            STA ZP.ACCL
            LDA vwTopLineH
            ADC #0
            CMP vwLineCountH
            if (Z)
            {
                LDA ZP.ACCL
                CMP vwLineCountL
            }
            if (C) { break; }  // top + rows >= lines: the last line is on screen
            INC vwTopLineL
            if (Z) { INC vwTopLineH }
            LDA vwCurrentRow
            if (NZ) { DEC vwCurrentRow }
            DEX
            if (Z) { break; }
        }
        constrainCursorColumn();
        View.Render();
    }

    // The cursor to the text cell the mouse is on (Highlight.MouseX, MouseY: a text row), or to
    // the end of its line, or to the last line. C clear (and nothing done) for the status line.
    PlaceCursor()
    {
        LDA Highlight.MouseY
        CMP vwScreenRows
        if (C) { CLC return; }
        STA vwCurrentRow
        CLC
        ADC vwTopLineL
        STA ZP.ACCL
        LDA vwTopLineH
        ADC #0
        CMP vwLineCountH
        if (Z)
        {
            LDA ZP.ACCL
            CMP vwLineCountL
        }
        if (C)  // past the last line: the last line
        {
            LDA vwLineCountL
            SEC
            SBC vwTopLineL
            DEC A
            STA vwCurrentRow
        }
        LDA Highlight.MouseX
        CLC
        ADC vwLeftCol
        if (C) { LDA #0xFF }
        STA vwCurrentCol
        constrainCursorColumn();
        View.UpdatePosition();
        SEC
    }
#endif
}

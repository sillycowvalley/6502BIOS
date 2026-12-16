unit Keyboard
{
    uses "../System/Shared"   // Shared.LoadTopByte
    uses "../System/Time"     // Time.Delay
    uses "../System/Serial"   // Serial.IsAvailable, Serial.WaitForChar
    
    // Zero page allocation
    const byte kbSlots = 0x7F;
    
    // Escape sequence state machine
    const byte kbEscState = kbSlots+0;  // 0=normal, 1=got ESC, 2=got ESC[, 3=got ESC O
    const byte kbEscStart = 0xD6;       // low byte of Time.Millis() when the ESC arrived
    
    // Key codes for special keys
    enum Key
    {
        // ASCII control codes
        Backspace = 0x08,
        Tab       = 0x09,
        Linefeed  = 0x0A,
        Enter     = 0x0D,
        Escape    = 0x1B,
        
         // Control key combinations (in ASCII order)
        CtrlA     = 0x01,  // Word left
        CtrlB     = 0x02,  // (unused - available)
        CtrlC     = 0x03,  // Page down (or modern Copy)
        CtrlD     = 0x04,  // Character right
        CtrlE     = 0x05,  // Line up
        CtrlF     = 0x06,  // Word right (or modern Find)
        CtrlG     = 0x07,  // Delete character
        CtrlH     = 0x08,  // Delete left (same as Backspace)
        CtrlI     = 0x09,  // (same as Tab)
        CtrlJ     = 0x0A,  // (same as Linefeed)
        CtrlK     = 0x0B,  // Block operations prefix
        CtrlL     = 0x0C,  // Repeat last find
        CtrlM     = 0x0D,  // (same as Enter)
        CtrlN     = 0x0E,  // New file (modern)
        CtrlO     = 0x0F,  // Open file (modern)
        CtrlP     = 0x10,  // Insert control character
        CtrlQ     = 0x11,  // Quick movement prefix
        CtrlR     = 0x12,  // Page up
        CtrlS     = 0x13,  // Character left (or modern Save)
        CtrlT     = 0x14,  // Delete word right
        CtrlU     = 0x15,  // (unused - available)
        CtrlV     = 0x16,  // Paste (modern)
        CtrlW     = 0x17,  // (unused - available)
        CtrlX     = 0x18,  // Line down (or modern Cut)
        CtrlY     = 0x19,  // Delete entire line
        CtrlZ     = 0x1A,  // Undo/Redo (modern)
        
        CtrlQuest = 0x1F,  // alternative to <F1> for help
        
        // Extended keys (non-ASCII)
        Up        = 128,
        Down      = 129,
        Right     = 130,
        Left      = 131,
        Home      = 132,
        End       = 133,
        PageUp    = 134,
        PageDown  = 135,
        Delete    = 136,
        Insert    = 137,
        
        F1        = 138,
        F2        = 139,
        F3        = 140,
        F4        = 141,
        F5        = 142,
        F6        = 143,
        F7        = 144,
        F8        = 145,
        F9        = 146,
        F10       = 147,
        F11       = 148,
        F12       = 149,
        
        Mouse     = 150,  // he: a mouse report (Highlight.MouseB, MouseX, MouseY, MouseUp)
    }
    
    // Initialize keyboard
    Initialize()
    {
        STZ kbEscState
    }
    
    // Get next key with escape sequence processing
    // Output: A = key code (may be extended code)
    GetKey()
    {
        loop
        {
            // Check current state
            LDA kbEscState
            if (Z)
            {
                // State 0: Normal - get character
                Serial.WaitForChar();
                
                // Check for escape
                CMP #Key.Escape
                if (Z)
                {
                    // Start escape sequence
                    LDA #1
                    STA kbEscState
                    continue;
                }
                
                // Check for delete (often sent as 0x7F)
                CMP #0x7F
                if (Z)
                {
                    LDA #Key.Delete
                }
                
                // Regular character - exit with it in A
                break;
            }
            
            // We're in an escape sequence
            switch (A)
            {
                case 1:
                {
                    // State 1: Got ESC, waiting for next char
                    processEscState();
                    if (NC)  // Carry clear means continue processing
                    {
                        continue;
                    }
                }
                case 2:
                {
                    // State 2: Got ESC[, parse VT100 sequence
                    processEscBracketState();
                    if (NC)  // Carry clear means continue processing
                    {
                        continue;
                    }
                }
                case 3:
                {
                    // State 3: Got ESC O, check for function keys
                    processEscOState();
                    if (NC)  // Carry clear means continue processing
                    {
                        continue;
                    }
                }
                default:
                {
                    // Invalid state, reset
                    STZ kbEscState
                    continue;
                }
            } // switch
            break;
        } // single exit
        
        // A contains the key code
    }

    // Process ESC state
    // Output: C set if result ready in A, clear to continue
    processEscState()
    {
        // Wait up to 10 ms to see if this is part of an escape sequence
        // Escape sequences arrive quickly (<5ms), human typing is slower
        Serial.IsAvailable();
        if (NC)
        {
            Time.Millis();
            LDA ZP.TOP0
            STA kbEscStart
            loop
            {
                Serial.IsAvailable();
                if (C) { break; }
                Time.Millis();
                LDA ZP.TOP0
                SEC
                SBC kbEscStart
                CMP #11     // 11 ticks: at least 10 ms
                if (C) { break; }
            }
        }
        
        // Check if another character arrived
        Serial.IsAvailable();
        if (NC)  // No character available
        {
            // Standalone ESC key - return it immediately
            STZ kbEscState
            LDA #Key.Escape
            SEC  // Result ready
            return;
        }
        
        // Character available - part of escape sequence
        Serial.WaitForChar();  // Get the character
        
        loop
        {
            // Check for [
            CMP #'['
            if (Z)
            {
                LDA #2
                STA kbEscState
                CLC  // Continue processing
                break;
            }
            
            // Check for O (function keys)
            CMP #'O'
            if (Z)
            {
                LDA #3
                STA kbEscState
                CLC  // Continue processing
                break;
            }
            
            // Not a recognized sequence, return ESC
            STZ kbEscState
            LDA #Key.Escape
            SEC  // Result ready
            break;
        } // single exit
    }
    
    processEscUp()
    {
        LDA # Key.Up
        SEC
    }
    processEscDown()
    {
        LDA # Key.Down
        SEC
    }
    processEscLeft()
    {
        LDA # Key.Left
        SEC
    }
    processEscRight()
    {
        LDA # Key.Right
        SEC
    }
    processEscHome()
    {
        LDA # Key.Home
        SEC
    }
    processEscEnd()
    {
        LDA # Key.End
        SEC
    }
    processEsc1()
    {
        processNumericEscape();
        if (C)  // Valid sequence
        {
            // A contains either '~' (single digit) or the second digit
            CMP #'~'
            if (Z)
            {
                // ESC[1~ = Home
                LDA # Key.Home
                SEC
            }
            else
            {
                // Two-digit sequence, check which one
                switch (A)
                {
                    case '1': { LDA #Key.F1 SEC }   // ESC[11~
                    case '2': { LDA #Key.F2 SEC }   // ESC[12~
                    case '3': { LDA #Key.F3 SEC }   // ESC[13~
                    case '4': { LDA #Key.F4 SEC }   // ESC[14~
                    case '5': { LDA #Key.F5 SEC }   // ESC[15~
                    // Note: ESC[16~ is skipped!
                    case '7': { LDA #Key.F6 SEC }   // ESC[17~
                    case '8': { LDA #Key.F7 SEC }   // ESC[18~
                    case '9': { LDA #Key.F8 SEC }   // ESC[19~
                    default:  { CLC             }
                }
            }
        }
        else
        {
            CLC  // Continue processing
        }
    }
    processEsc2()
    {
        processNumericEscape();
        if (C)  // Valid sequence
        {
            // A contains either '~' (single digit) or the second digit
            CMP #'~'
            if (Z)
            {
                // ESC[2~ = Home
                LDA # Key.Insert
                SEC
            }
            else
            {
                // Two-digit sequence, check which one
                switch (A)
                {
                    case '0': { LDA #Key.F9  SEC }    // ESC[20~
                    case '1': { LDA #Key.F10 SEC }   // ESC[21~
                    // Note: ESC[22~ is skipped!
                    case '3': { LDA #Key.F11 SEC }   // ESC[23~
                    case '4': { LDA #Key.F12 SEC }   // ESC[24~
                    default:  { CLC              }
                }
            }
        }
        else
        {
            CLC  // Continue processing
        }
    }
    
    processEscUnknown()
    {
        CLC  // Continue processing
    }
    processEsc3()
    {
        processNumericEscape();
        if (C)
        {
            LDA #Key.Delete
        }
    }
    processEsc4()
    {
        processNumericEscape();
        if (C)
        {
            LDA #Key.End
        }
    }
    processEsc5()
    {
        processNumericEscape();
        if (C)
        {
            LDA #Key.PageUp
        }
    }
    processEsc6()
    {
        processNumericEscape();
        if (C)
        {
            LDA #Key.PageDown
        }
    }
    
    // Process ESC[ state
    // Output: C set if result ready in A, clear to continue
    processEscBracketState()
    {
        Serial.WaitForChar();
        
        // Reset state
        STZ kbEscState
        
        // Check for arrow keys and special keys
        TAX
        switch (X)
        {
            case 'A':  // Up arrow
            {
                processEscUp();
            }
            case 'B':  // Down arrow
            {
                processEscDown();
            }
            case 'C':  // Right arrow
            {
                processEscRight();
            }
            case 'D':  // Left arrow
            {
                processEscLeft();
            }
            case 'H':  // Home
            {
                processEscHome();
            }
            case 'F':  // End
            {
                processEscEnd();
            }
            case '1':  // Could be Home or function key
            {
                processEsc1();
            }
            case '2':  // Could be Insert or function key
            {
                processEsc2();
            }
            case '3':  // Delete
            {
                processEsc3();
            }
            case '4':  // End
            {
                processEsc4();
            }
            case '5':  // Page Up
            {
                processEsc5();
            }
            case '6':  // Page Down
            {
                processEsc6();
            }
#ifdef HOPPER_EDIT
            case '<':  // ESC[<b;x;yM or m: a mouse report (SGR, xterm's 1006)
            {
                processEscMouse();
            }
            case '=':  // ESC[=...: the Reggie terminal's keys and mouse
            {
                processEscReggie();
            }
#endif
            default:
            {
                // Unknown sequence, continue
                processEscUnknown();
            }
        }
    }

    // Process numeric escape sequences (ESC[n~)
    // Output: C set if ~ found, clear otherwise
    processNumericEscape()
    {
        Serial.WaitForChar();
        CMP #'~'
        if (Z)
        {
            // Single digit sequence (ESC[n~)
            SEC  // Valid but we don't know which key
            return;
        }
        // Check for second digit
        CMP #'0'
        if (C)  // >= '0'
        {
            CMP # ('9'+1)
            if (NC)  // < '9'+1, so it's a digit
            {
                // Save second digit and check for ~
                PHA
                Serial.WaitForChar();
                CMP #'~'
                if (Z)
                {
                    PLA  // Get second digit back
                    SEC  // Valid two-digit sequence
                    return;
                }
                PLA
            }
        }
        
    }

    // Process ESC O state
    // Output: C set if result ready in A, clear to continue
    processEscOState()
    {
        Serial.WaitForChar();
        
        // Reset state
        STZ kbEscState
        
        loop
        {
            switch (A)
            {
                case 'H':  // Home (alternate)
                {
                    LDA #Key.Home
                }
                case 'F':  // End (alternate)
                {
                    LDA #Key.End
                }
                default:
                {
                    // Unknown, continue
                    CLC  // Continue processing
                    break;
                }
            }
            SEC
            break;
        } // single exit
    }
    
#ifdef HOPPER_EDIT
    // The rest of ESC[<b;x;yM (a press or a drag) or ...m (a release): Key.Mouse, C set
    processEscMouse()
    {
        readMouseNumber();
        STA Highlight.MouseB
        readMouseNumber();
        DEC A
        STA Highlight.MouseX
        readMouseNumber();
        DEC A
        STA Highlight.MouseY
        STZ Highlight.MouseUp
        CPX #'m'
        if (Z) { INC Highlight.MouseUp }
        LDA #Key.Mouse
        SEC
    }
    
    // A decimal number (in A, low byte) up to the character after it (in X)
    readMouseNumber()
    {
        STZ Highlight.MouseUp
        loop
        {
            Serial.WaitForChar();
            TAX
            SEC
            SBC #'0'
            CMP #10
            if (C) { break; }  // not a digit
            PHA
            LDA Highlight.MouseUp  // n * 10 + digit
            ASL A
            ASL A
            ADC Highlight.MouseUp
            ASL A
            STA Highlight.MouseUp
            PLA
            CLC
            ADC Highlight.MouseUp
            STA Highlight.MouseUp
        }
        LDA Highlight.MouseUp
    }

    // The Reggie terminal (Docs/IDE.md, "The Reggie terminal"), after ESC[=: a key, CSI = n k,
    // as edit's key; a key's release, CSI = n u, skipped; the mouse, CSI = n;x;y;u;d;s p, as
    // Key.Mouse the way processEscMouse() leaves it. C set with the key in A, else clear.
    processEscReggie()
    {
        readReggieNumber();
        CPX #'k'
        if (Z) { reggieKey(); return; }
        CPX #';'
        if (NZ) { CLC return; }  // a release, or not known
        LDA Highlight.NumL
        PHA                       // the pointer key, low byte
        readReggieNumber();
        LDA Highlight.NumL
        STA Highlight.MouseX
        readReggieNumber();
        LDA Highlight.NumL
        STA Highlight.MouseY
        readReggieNumber();
        LDA Highlight.NumL
        STA Highlight.MouseUp
        readReggieNumber();       // d: a double click (not used)
        readReggieNumber();
        LDY Highlight.NumL        // s: the wheel's notches + 128
        PLA
        STZ Highlight.MouseB
        CMP #0xFF                 // Click
        if (Z)
        {
            LDA Highlight.MouseUp
            EOR #1
            STA Highlight.Down
            LDA #Key.Mouse
            SEC
            return;
        }
        CMP #0xFE                 // the wheel
        if (Z)
        {
            LDA #64               // up: away from you
            CPY #129
            if (NC)
            {
                CPY #128
                if (Z) { CLC return; }
                LDA #65
            }
            STA Highlight.MouseB
            LDA #Key.Mouse
            SEC
            return;
        }
        CMP #0xFC                 // a move: a drag while the button is down
        if (Z)
        {
            LDA Highlight.Down
            if (NZ)
            {
                LDA #32
                STA Highlight.MouseB
                STZ Highlight.MouseUp
                LDA #Key.Mouse
                SEC
                return;
            }
        }
        CLC
    }

    // Hopper's key values' low bytes (with 0xE0 above) and edit's keys for them
    const byte[] reggieKeys = { 0x66, Key.Backspace, 0x0D, Key.Tab, 0x5A, Key.Enter, 0x76, Key.Escape,
                                0x71, Key.Delete, 0x70, Key.Insert, 0x69, Key.End, 0x6C, Key.Home,
                                0x6B, Key.Left, 0x74, Key.Right, 0x75, Key.Up, 0x72, Key.Down,
                                0x7D, Key.PageUp, 0x7A, Key.PageDown,
                                0x05, Key.F1, 0x06, Key.F2, 0x04, Key.F3, 0x0C, Key.F4, 0x03, Key.F5, 0x0B, Key.F6,
                                0x83, Key.F7, 0x0A, Key.F8, 0x01, Key.F9, 0x09, Key.F10, 0x78, Key.F11, 0x07, Key.F12, 0 };
    // A to Z's low bytes: with Control, Ctrl+A to Ctrl+Z (1 to 26)
    const byte[] reggieLetters = { 0x1C, 0x32, 0x21, 0x23, 0x24, 0x2B, 0x34, 0x33, 0x43, 0x3B, 0x42, 0x4B, 0x3A,
                                   0x31, 0x44, 0x4D, 0x15, 0x2D, 0x1B, 0x2C, 0x3C, 0x2A, 0x1D, 0x22, 0x35, 0x1A };

    // NumL, NumH = a Hopper key value with its modifiers (Shift 0x0400, Control 0x0200, Alt 0x0100):
    // edit's key in A, C set; C clear for one edit has no use for
    reggieKey()
    {
        LDA Highlight.NumH
        if (Z) { LDA Highlight.NumL SEC return; }  // Enter, Backspace, Escape alone: as themselves
        AND #0x02
        if (NZ)  // with Control
        {
            LDA Highlight.NumL
            LDX #0
            loop
            {
                CMP reggieLetters, X
                if (Z) { INX TXA SEC return; }
                INX
                CPX #26
                if (Z) { break; }
            }
            CMP #0x6B
            if (Z) { LDA #Key.CtrlA SEC return; }  // Ctrl+Left: a word left
            CMP #0x74
            if (Z) { LDA #Key.CtrlF SEC return; }  // Ctrl+Right: a word right
        }
        LDA Highlight.NumL
        LDX #0
        loop
        {
            LDY reggieKeys, X
            if (Z) { CLC return; }
            CMP reggieKeys, X
            if (Z) { LDA reggieKeys + 1, X SEC return; }
            INX
            INX
        }
    }

    // A decimal number into NumL, NumH up to the character after it (in X)
    readReggieNumber()
    {
        STZ Highlight.NumL
        STZ Highlight.NumH
        loop
        {
            Serial.WaitForChar();
            TAX
            SEC
            SBC #'0'
            CMP #10
            if (C) { break; }  // not a digit
            PHA
            // NumH:NumL * 10 = (n * 4 + n) * 2
            LDA Highlight.NumL
            STA ZP.TEMP
            LDA Highlight.NumH
            PHA
            ASL Highlight.NumL
            ROL Highlight.NumH
            ASL Highlight.NumL
            ROL Highlight.NumH
            CLC
            LDA Highlight.NumL
            ADC ZP.TEMP
            STA Highlight.NumL
            PLA
            ADC Highlight.NumH
            STA Highlight.NumH
            ASL Highlight.NumL
            ROL Highlight.NumH
            PLA
            CLC
            ADC Highlight.NumL
            STA Highlight.NumL
            if (C) { INC Highlight.NumH }
        }
    }
#endif
}

unit PStr
{
    // Strings for pas's programs (Applets/Pascal/Docs/Pas.md#strings). A string variable is
    // its length, then its characters, with its n (string[n]) in the byte before it. A literal is
    // a C string. Expressions are worked out in Sb (its length, then up to 255 characters); a
    // left side waits in Sb2. Uses no unit (ZP is CZP's). Scratch: M0-M7.

    const byte sysPrintChar = 0x24;

    const byte src    = 0x30; // ZP.M0-M1: the other string
    const byte srcL   = 0x30;
    const byte srcH   = 0x31;
    const byte n      = 0x32; // ZP.M2: characters to go
    const byte j      = 0x33; // ZP.M3
    const byte k      = 0x34; // ZP.M4
    const byte width  = 0x35; // ZP.M5
    const byte Index  = 0x36; // ZP.M6: Copy's first character (1 ..)
    const byte Count  = 0x37; // ZP.M7: and how many

    const string Sb = "                                                            " +
                       "                                                            " +
                       "                                                            " +
                       "                                                            " +
                       "               ";
    const string Sb2 = "                                                            " +
                       "                                                            " +
                       "                                                            " +
                       "                                                            " +
                       "               ";

    // Sb = the string at A (low), Y (high)
    Load()
    {
        STZ Sb
        Append();
    }

    // Sb = the C string at A, Y
    Lit()
    {
        STZ Sb
        AppendLit();
    }

    // Sb = the character A
    LoadChar()
    {
        STZ Sb
        AppendChar();
    }

    // Sb = Sb + the string at A, Y (what does not fit in 255 is left out)
    Append()
    {
        STA srcL
        STY srcH
        LDA [src]
        STA n
        LDY #1
        loop
        {
            LDA n
            if (Z) { break; }
            LDA [src], Y
            put();
            if (NC) { break; }
            INY
            DEC n
        }
    }

    // Sb = Sb + the C string at A, Y
    AppendLit()
    {
        STA srcL
        STY srcH
        LDY #0
        loop
        {
            LDA [src], Y
            if (Z) { break; }
            put();
            if (NC) { break; }
            INY
        }
    }

    // Sb = Sb + the character A
    AppendChar()
    {
        put();
    }

    // Sb gets A at its end. C clear if it is full. Preserves: Y
    put()
    {
        LDX Sb
        CPX #255
        if (C) { CLC return; }
        INX
        STA Sb, X
        STX Sb
        SEC
    }

    // The string variable at A, Y = Sb, as much as fits (its n is the byte before it)
    Store()
    {
        STA srcL
        STY srcH
        // n: the byte before it
        LDA srcL
        if (Z) { DEC srcH }
        DEC srcL
        LDA [src]
        STA n
        INC srcL
        if (Z) { INC srcH }
        LDA Sb
        CMP n
        if (C) { LDA n } // longer than n: the first n
        STA [src]
        TAY
        loop
        {
            CPY #0
            if (Z) { break; }
            LDA Sb, Y
            STA [src], Y
            DEY
        }
    }

    // Sb against the string at A, Y: Z set if equal, C set if Sb is after it or equal (as CMP)
    Compare()
    {
        STA srcL
        STY srcH
        LDA [src]
        STA n // its length
        LDY #0
        loop
        {
            CPY Sb
            if (Z)
            {
                // Sb ends: equal if it ends too, else before
                CPY n
                if (Z) { SEC return; } // Z set, C set
                CLC // Z clear
                return;
            }
            CPY n
            if (Z)
            {
                // it ends first: Sb is after it
                LDA #1 // Z clear
                SEC
                return;
            }
            INY
            LDA Sb, Y
            CMP [src], Y
            if (NZ) { return; }
        }
    }

    // Sb against the C string at A, Y: as Compare
    CompareLit()
    {
        STA srcL
        STY srcH
        LDY #0
        loop
        {
            CPY Sb
            if (Z)
            {
                LDA [src], Y
                if (Z) { SEC return; } // both end: equal
                CLC
                LDA #1 // Z clear
                CLC
                return;
            }
            LDA [src], Y
            if (Z)
            {
                LDA #1
                SEC
                return;
            }
            INY
            LDA Sb, Y
            DEY
            CMP [src], Y
            if (NZ) { return; }
            INY
        }
    }

    // Writes the string at A, Y, right-aligned in X characters
    Write()
    {
        STA srcL
        STY srcH
        STX width
        LDA [src]
        STA n
        pad();
        LDY #1
        loop
        {
            LDA n
            if (Z) { break; }
            LDA [src], Y
            PHY
            LDX #sysPrintChar
            bios();
            PLY
            INY
            DEC n
        }
    }

    // Writes Sb, right-aligned in X characters
    WriteSb()
    {
        LDA #(Sb % 256)
        LDY #(Sb / 256)
        Write();
    }

    // width - n spaces, if more than 0
    pad()
    {
        LDA width
        SEC
        SBC n
        if (NC) { return; }
        TAY
        loop
        {
            CPY #0
            if (Z) { break; }
            PHY
            LDA #' '
            LDX #sysPrintChar
            bios();
            PLY
            DEY
        }
    }

    // Sb = Copy(Sb, Index, Count): the characters from Index (1 ..), Count of them, as many as
    // there are
    Copy()
    {
        LDA Index
        if (Z) { LDA #1 STA Index }
        // from Index: Sb[Index ..] down to Sb[1 ..]
        LDA Sb
        CMP Index
        if (NC) { STZ Sb return; } // Index past the end
        SEC
        SBC Index
        INC A // the characters from Index on
        CMP Count
        if (C) { LDA Count }
        STA n
        LDY Index
        LDX #1
        loop
        {
            CPX n
            if (Z) { break; }
            if (C) { break; }
            LDA Sb, Y
            STA Sb, X
            INY
            INX
        }
        // the last one
        LDA n
        if (NZ)
        {
            LDA Sb, Y
            STA Sb, X
        }
        LDA n
        STA Sb
    }

    // TOP0-1 = the place of the string at A, Y in Sb (1 ..), or 0
    Pos()
    {
        STA srcL
        STY srcH
        LDA [src]
        STA n
        posFind();
    }

    // TOP0-1 = the place of the C string at A, Y in Sb, or 0
    PosLit()
    {
        STA srcL
        STY srcH
        // its length; then as a string: src - 1 would be its length byte, so the C string
        // is compared from src, the index shifted by one
        LDY #0
        loop
        {
            LDA [src], Y
            if (Z) { break; }
            INY
        }
        STY n
        LDA srcL
        if (Z) { DEC srcH }
        DEC srcL // src[1 ..] are its characters, as for a string
        posFind();
    }

    // TOP0-1 = the place of the character A in Sb, or 0
    PosChar()
    {
        LDX #0
        loop
        {
            CPX Sb
            if (Z) { break; } // all looked at
            INX
            CMP Sb, X
            if (Z)
            {
                STX ZP.TOP0
                STZ ZP.TOP1
                return;
            }
        }
        STZ ZP.TOP0
        STZ ZP.TOP1
    }

    // the place of src[1 .. n] in Sb into TOP0-1, or 0 (an empty one too, as Turbo Pascal's)
    posFind()
    {
        LDA n
        BEQ none
        LDA #1
        STA j // where it might start in Sb
    next:
        LDA j
        CLC
        ADC n
        BCS none
        SBC #0 // (C clear) j + n - 1: its last character
        CMP Sb
        BEQ fits
        BCS none // past Sb's end
    fits:
        LDX j
        LDY #1
    compare:
        LDA Sb, X
        CMP [src], Y
        BNE miss
        CPY n
        BEQ found
        INX
        INY
        BRA compare
    miss:
        INC j
        BRA next
    none:
        STZ ZP.TOP0
        STZ ZP.TOP1
        return;
    found:
        LDA j
        STA ZP.TOP0
        STZ ZP.TOP1
    }

    // Sb2 = Sb: the left side waits while the right side is worked out in Sb
    Push()
    {
        LDX Sb
        loop
        {
            LDA Sb, X
            STA Sb2, X
            DEX
            CPX #0xFF
            if (Z) { break; }
        }
    }

    // Sb = Sb2 + Sb
    PopAppend()
    {
        // Sb to Sb2's end, then Sb2 back to Sb
        LDA Sb
        STA n
        LDY #1
        loop
        {
            LDA n
            if (Z) { break; }
            LDX Sb2
            CPX #255
            if (C) { break; }
            INX
            LDA Sb, Y
            STA Sb2, X
            STX Sb2
            INY
            DEC n
        }
        LDX Sb2
        loop
        {
            LDA Sb2, X
            STA Sb, X
            DEX
            CPX #0xFF
            if (Z) { break; }
        }
    }

    // Sb = Sb + Sb2
    AppendSb2()
    {
        LDA #(Sb2 % 256)
        LDY #(Sb2 / 256)
        Append();
    }

    // Sb2 (the left side) against Sb: as Compare. Sb is Sb2 after it.
    CompareSb2()
    {
        // Sb and Sb2 change places, then Sb against Sb2
        LDX #0
        loop
        {
            LDA Sb, X
            LDY Sb2, X
            STA Sb2, X
            TYA
            STA Sb, X
            INX
            if (Z) { break; }
        }
        LDA #(Sb2 % 256)
        LDY #(Sb2 / 256)
        Compare();
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

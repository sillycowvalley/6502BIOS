program Man
{
    // man [section] name...: finds each page, /usr/man/manN/name.N, and runs it off on the
    // console, as Ken's man: the page is source in a subset of the Seventh Edition's -man
    // macros, and this program is its formatter. It fills each line to 78 columns (ragged
    // right), sets literals in bold, arguments underlined and headings in bold, and pages:
    // after a screen less two lines (28 of 30, Limits.ScreenRows) --More-- (reverse video) waits on the next line; space shows the next
    // screen, Enter one more line, q or Ctrl-C stops.
    //
    // The macros:
    //   .TH name section    the header: NAME(1) at both ends
    //   .SH heading         a heading at the margin, the body indented 5
    //   .SS heading         a subheading at 3
    //   .PP .LP .P          a paragraph
    //   .TP [n]             a tagged paragraph: the next line is the tag, the body n past it
    //   .IP tag [n]         the same, the tag on the macro's line
    //   .RS [n] / .RE       the body's indent right n (the prevailing indent), and back
    //   .B .I [words]       bold or underlined; with none, the next line
    //   .BR .RB .BI .IB .IR .RI   alternating fonts, no space between
    //   .nf / .fi           no fill (copied as typed) / fill
    //   .br / .sp [n]       break / break and n (1) blank lines
    // Any other line that starts with a dot or a ' is ignored. In the text: \fB \fI \fR \fP
    // change the font, \- is a hyphen, \e and \\ a backslash, \& nothing, and backslash space
    // a space that is not broken at.

    #define CPU_65C02
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"

    const string folder   = "/usr/man/man";
    const string noEntry  = "No manual entry for ";
    const byte[] moreOn   = { 0x1B, '[', '7', 'm', '-', '-', 'M', 'o', 'r', 'e', '-', '-', 0x1B, '[', '0', 'm', 0 };
    const byte[] moreOff  = { 0x0D, 0x1B, '[', 'K', 0 };
    // the macros, two letters each (0 after a one-letter name), in the order of macro()'s switch
    const byte[] macros   = { 'T', 'H', 'S', 'H', 'S', 'S', 'P', 'P', 'L', 'P', 'P', 0, 'T', 'P',
                              'I', 'P', 'R', 'S', 'R', 'E', 'n', 'f', 'f', 'i', 'b', 'r', 's', 'p' };

    const byte width     = 78;          // the longest line
    const byte screen    = Limits.ScreenRows - 2;   // lines to a screen: --More-- waits on the line below
    const byte hardSpace = 0x01;        // in a word: a space that is not broken at
    const byte fontCode  = 0x10;        // in a word: 0x10 roman, 0x11 bold, 0x12 underlined
    const byte wordMax   = 156;         // the word's bytes: the path follows
    const byte pathAt    = 160;

    const byte argIndex = 0x59;         // the next command line argument
    const byte section  = 0x5A;         // the section asked for ('1'-'9'), or 0
    const byte sect     = 0x5B;         // the section being tried
    const byte nameL    = 0x5C;
    const byte nameH    = 0x5D;
    const byte buf      = 0x5E;         // the word (0-155) and the path (160-)
    const byte bufL     = 0x5E;
    const byte bufH     = 0x5F;
    const byte pageL    = 0x60;         // the page, loaded whole, a zero after it
    const byte pageH    = 0x61;
    const byte p        = 0x62;         // the next line of the page
    const byte pL       = 0x62;
    const byte pH       = 0x63;
    const byte ln       = 0x64;         // the line
    const byte lnL      = 0x64;
    const byte lnH      = 0x65;
    const byte t        = 0x66;         // the text going into words
    const byte tL       = 0x66;
    const byte tH       = 0x67;
    const byte wlen     = 0x68;         // bytes in the word
    const byte wwidth   = 0x69;         // characters in the word
    const byte col      = 0x6A;         // the console's column
    const byte indent   = 0x6B;         // where text starts on a line
    const byte base     = 0x6C;         // the paragraph's indent
    const byte pind     = 0x6D;         // the prevailing indent of .TP and .IP
    const byte atStart  = 0x6E;         // no word on the line yet
    const byte fill     = 0x6F;         // filling (.fi), else copying (.nf)
    const byte font     = 0x70;         // 0 roman, 1 bold, 2 underlined
    const byte prevFont = 0x71;         // for \fP
    const byte oFont    = 0x72;         // the font the console is in
    const byte nextFont = 0x73;         // .B or .I alone: the next line's font + 1, else 0
    const byte tagNext  = 0x74;         // this line is a tag
    const byte blanked  = 0x75;         // the last line out was blank
    const byte lines    = 0x76;         // lines on the screen since the last key
    const byte quit     = 0x77;         // q or Ctrl-C
    const byte nargs    = 0x78;         // the macro's arguments
    const byte argsL    = 0x79;         // 0x79-0x80
    const byte argsH    = 0x81;         // 0x81-0x88
    const byte c1       = 0x89;         // the macro's name
    const byte c2       = 0x8A;
    const byte f1       = 0x8B;         // a font macro's two fonts
    const byte f2       = 0x8C;
    const byte glue     = 0x8D;         // no space between its arguments
    const byte tmp      = 0x8E;
    const byte rsDepth  = 0x8F;
    const byte rsStack  = 0x90;         // 0x90-0x93

    Hopper()
    {
        STZ ZP.ACCL                     // 256 bytes for the word and the path
        LDA #1
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA bufL
        LDA ZP.IDXH
        STA bufH
        STZ ZP.ACCL                     // the page: up to 12K
        LDA #0x30
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA pageL
        LDA ZP.IDXH
        STA pageH

        STZ section
        STZ lines
        STZ quit
        LDA #1
        STA argIndex
        Args.GetArg();
        if (NC)
        {
            LDA #0x11                   // ErrorID.FilenameExpected
            STA ZP.LastError
            return;
        }
        LDY #1                          // a digit alone: the section
        LDA [ZP.STR], Y
        if (Z)
        {
            LDA [ZP.STR]
            CMP #'1'
            if (C)
            {
                CMP #('9' + 1)
                if (NC)
                {
                    STA section
                    INC argIndex
                }
            }
        }
        loop
        {
            LDA argIndex
            Args.GetArg();
            if (NC) { break; }
            LDA ZP.STRL
            STA nameL
            LDA ZP.STRH
            STA nameH
            find();
            if (C)
            {
                format();
            }
            else
            {
                LDA ZP.LastError
                CMP #0x10               // ErrorID.FileNotFound: no page
                if (NZ) { return; }     // anything else the shell reports
                STZ ZP.LastError
                LDA #(noEntry % 256)
                STA ZP.STRL
                LDA #(noEntry / 256)
                STA ZP.STRH
                Print.String();
                LDA nameL
                STA ZP.STRL
                LDA nameH
                STA ZP.STRH
                Print.String();
                LDA #'.'
                Print.Char();
                Print.NewLine();
            }
            LDA quit
            if (NZ) { break; }
            INC argIndex
        }
        Serial.IsBreak();               // a Ctrl-C that stopped it is spent
    }

    // Loads the name's page from the section asked for, else from the first of 1-9 that has
    // one. C set if loaded; else C clear with LastError.
    find()
    {
        LDA section
        if (NZ)
        {
            STA sect
            load();
            return;
        }
        LDA #'1'
        STA sect
        loop
        {
            load();
            if (C) { return; }
            LDA ZP.LastError
            CMP #0x10                   // ErrorID.FileNotFound
            if (NZ) { CLC return; }
            INC sect
            LDA sect
            CMP #('9' + 1)
            if (Z) { CLC return; }
            STZ ZP.LastError
        }
    }

    // Loads /usr/man/man<sect>/<name>.<sect>, a zero after it. C set if loaded.
    load()
    {
        LDY #pathAt
        LDX #0
        loop
        {
            LDA folder, X
            if (Z) { break; }
            STA [buf], Y
            INX
            INY
        }
        LDA sect
        STA [buf], Y
        INY
        LDA #'/'
        STA [buf], Y
        INY
        LDA nameL
        STA tL
        LDA nameH
        STA tH
        loop
        {
            LDA [t]
            if (Z) { break; }
            STA [buf], Y
            INY
            if (Z) { break; }           // too long: not found
            incT();
        }
        LDA #'.'
        STA [buf], Y
        INY
        LDA sect
        STA [buf], Y
        INY
        LDA #0
        STA [buf], Y
        CLC
        LDA bufL
        ADC #pathAt
        STA ZP.STRL
        LDA bufH
        ADC #0
        STA ZP.STRH
        LDA pageL
        STA ZP.IDXL
        LDA pageH
        STA ZP.IDXH
        LDA #0xFF                       // most bytes: room for the zero after it
        STA ZP.ACCL
        LDA #0x2F
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { return; }
        CLC
        LDA pageL
        ADC ZP.ACCL
        STA tL
        LDA pageH
        ADC ZP.ACCH
        STA tH
        LDA #0
        STA [t]
        SEC
    }

    // Runs off the page, a line at a time.
    format()
    {
        LDA pageL
        STA pL
        LDA pageH
        STA pH
        STZ font
        STZ prevFont
        STZ oFont
        STZ nextFont
        STZ tagNext
        STZ col
        STZ indent
        STZ rsDepth
        STZ wlen
        STZ wwidth
        LDA #1
        STA fill
        STA atStart
        STA blanked
        LDA #5
        STA base
        STA pind
        loop
        {
            Serial.IsBreak();
            if (C) { INC quit }
            LDA quit
            if (NZ) { break; }
            LDA [p]
            if (Z) { break; }
            LDA pL                      // the line: up to its LF, which becomes a zero
            STA lnL
            LDA pH
            STA lnH
            loop
            {
                LDA [p]
                if (Z) { break; }
                CMP #0x0A
                if (Z)
                {
                    LDA #0
                    STA [p]
                    incP();
                    break;
                }
                incP();
            }
            LDA [ln]
            CMP #'.'
            if (Z) { macro(); continue; }
            CMP #0x27                   // '
            if (Z) { continue; }
            textLine();
        }
        breakLine();
    }

    incP()
    {
        INC pL
        if (Z) { INC pH }
    }

    incT()
    {
        INC tL
        if (Z) { INC tH }
    }

    // A line of text. An empty one is a blank line.
    textLine()
    {
        LDA [ln]
        if (Z)
        {
            breakLine();
            newLine();
            return;
        }
        LDA lnL
        STA tL
        LDA lnH
        STA tH
        LDA nextFont
        if (Z)
        {
            text();
        }
        else
        {
            LDX font
            PHX
            DEC A
            changeFont();
            STZ nextFont
            text();
            PLA
            STA font
        }
        lineDone();
    }

    // The end of a line of text: copying, it ends the line; after a tag, the body's indent.
    lineDone()
    {
        LDA fill
        if (Z)
        {
            breakLine();
        }
        else
        {
            endWord();
        }
        LDA tagNext
        if (NZ)
        {
            STZ tagNext
            CLC
            LDA base
            ADC pind
            STA indent
            LDA col
            CMP indent
            if (C)
            {
                newLine();              // the tag is too wide: the body under it
            }
            else
            {
                LDA #1
                STA atStart
            }
        }
    }

    // The text at t, into words.
    text()
    {
        loop
        {
            LDA [t]
            if (Z) { break; }
            incT();
            CMP #' '
            if (Z)
            {
                LDA fill
                if (NZ) { endWord(); continue; }
                LDA #hardSpace
            }
            else
            {
                CMP #'\\'
                if (Z)
                {
                    LDA [t]
                    if (Z) { break; }
                    incT();
                    CMP #'f'
                    if (Z)
                    {
                        LDA [t]
                        if (Z) { break; }
                        incT();
                        CMP #'P'
                        if (Z)
                        {
                            LDA prevFont
                        }
                        else
                        {
                            fontLetter();
                            if (NC) { continue; }
                        }
                        LDX font
                        STX prevFont
                        changeFont();
                        continue;
                    }
                    CMP #'&'
                    if (Z) { continue; }
                    CMP #'-'
                    if (Z) { LDA #'-' }
                    CMP #'e'
                    if (Z) { LDA #'\\' }
                    CMP #' '
                    if (Z) { LDA #hardSpace }
                }
            }
            addChar();
        }
    }

    // A = 'B', 'I' or 'R': C set and A = the font (1, 2, 0); C clear for any other.
    fontLetter()
    {
        LDX #1
        CMP #'B'
        if (Z) { TXA SEC return; }
        INX
        CMP #'I'
        if (Z) { TXA SEC return; }
        CMP #'R'
        if (Z) { LDA #0 SEC return; }
        CLC
    }

    // A = the font: the text from here on is in it.
    changeFont()
    {
        STA font
        ORA #fontCode
        addByte();
    }

    // A = a character (or hardSpace) for the word.
    addChar()
    {
        PHA
        LDA wlen
        if (Z)
        {
            LDA font                    // a word starts in the font
            ORA #fontCode
            addByte();
        }
        PLA
        LDY wlen
        CPY #wordMax
        if (C) { return; }
        INC wwidth
        addByte();
    }

    addByte()
    {
        LDY wlen
        CPY #wordMax
        if (C) { return; }
        STA [buf], Y
        INC wlen
    }

    // The word onto the line: on the next line if filling and it does not fit, after a space
    // if it is not the line's first, at the indent if it is.
    endWord()
    {
        LDA wwidth
        if (Z)
        {
            STZ wlen
            return;
        }
        LDA fill
        if (NZ)
        {
            LDA atStart
            if (Z)
            {
                CLC
                LDA col
                ADC wwidth
                CMP #width
                if (C)
                {
                    newLine();
                }
                else
                {
                    space();
                }
            }
        }
        loop                            // to the indent
        {
            LDA col
            CMP indent
            if (C) { break; }
            space();
        }
        LDY #0
        loop
        {
            CPY wlen
            if (Z) { break; }
            LDA [buf], Y
            PHY
            CMP #' '
            if (C)
            {
                outCol();
            }
            else
            {
                CMP #hardSpace
                if (Z)
                {
                    LDA #' '
                    outCol();
                }
                else
                {
                    AND #0x03
                    setFont();
                }
            }
            PLY
            INY
        }
        STZ wlen
        STZ wwidth
        STZ atStart
    }

    // A space between words, not underlined.
    space()
    {
        LDA oFont
        CMP #2
        if (Z)
        {
            LDA #0
            setFont();
        }
        LDA #' '
        outCol();
    }

    // Ends the line if anything is on it.
    breakLine()
    {
        endWord();
        LDA col
        if (NZ) { newLine(); }
    }

    // A blank line, unless the last was one.
    blankLine()
    {
        breakLine();
        LDA blanked
        if (Z) { newLine(); }
    }

    newLine()
    {
        LDA #0
        setFont();
        STZ blanked
        LDA col
        if (Z) { INC blanked }
        LDA #0x0A
        out();
        STZ col
        LDA #1
        STA atStart
    }

    // A = the font (0 roman, 1 bold, 2 underlined): the console's, by SGR.
    setFont()
    {
        CMP oFont
        if (Z) { return; }
        STA oFont
        PHA
        LDA #0x1B
        out();
        LDA #'['
        out();
        LDA #'0'
        out();
        PLA
        if (NZ)
        {
            CMP #1
            if (Z) { LDA #'1' } else { LDA #'4' }
            PHA
            LDA #';'
            out();
            PLA
            out();
        }
        LDA #'m'
        out();
    }

    // A = a character that takes a column.
    outCol()
    {
        INC col
        out();
    }

    // A = a byte for the console: --More-- first when a screen is full; nothing once stopped.
    out()
    {
        LDX quit
        if (NZ) { return; }
        LDX lines
        CPX #screen
        if (C)
        {
            PHA
            moreKey();
            PLA
            LDX quit
            if (NZ) { return; }
        }
        PHA
        Print.Char();
        PLA
        CMP #0x0A
        if (Z) { INC lines }
    }

    // --More--, then a key: space a screen, Enter a line, q or Ctrl-C stops.
    moreKey()
    {
        LDA #(moreOn % 256)
        STA ZP.STRL
        LDA #(moreOn / 256)
        STA ZP.STRH
        Print.String();
        loop
        {
            Serial.WaitForChar();
            CMP #' '
            if (Z) { STZ lines break; }
            CMP #0x0D
            if (Z) { LDA #(screen - 1) STA lines break; }
            CMP #'q'
            if (Z) { INC quit break; }
            CMP #0x03
            if (Z) { INC quit break; }
        }
        LDA #(moreOff % 256)
        STA ZP.STRL
        LDA #(moreOff / 256)
        STA ZP.STRH
        Print.String();
    }

    // A line that starts with a dot.
    macro()
    {
        LDY #1
        LDA [ln], Y
        STA c1
        INY
        LDA [ln], Y
        CMP #' '
        if (Z) { LDA #0 }
        STA c2
        CMP #0                          // STA sets no flags: a two-letter name
        if (NZ) { INY }
        args();
        LDA c1                          // B, I, BR, RI ...: fonts
        fontLetter();
        if (C)
        {
            STA f1
            STA f2
            STZ glue
            LDA c2
            if (Z)
            {
                fontMacro();
                return;
            }
            fontLetter();
            if (C)
            {
                STA f2
                INC glue
                fontMacro();
                return;
            }
        }
        LDX #0
        loop
        {
            LDA macros, X
            CMP c1
            if (Z)
            {
                LDA (macros + 1), X
                CMP c2
                if (Z) { break; }
            }
            INX
            INX
            CPX #28
            if (Z) { return; }          // not one of them: ignored
        }
        switch (X)
        {
            case 0:  { th(); }
            case 2:  { LDA #0 heading(); }
            case 4:  { LDA #3 heading(); }
            case 6:
            case 8:
            case 10: { paragraph(); }
            case 12: { tp(); }
            case 14: { ip(); }
            case 16: { rs(); }
            case 18: { re(); }
            case 20: { breakLine(); STZ fill }
            case 22: { breakLine(); LDA #1 STA fill }
            case 24: { breakLine(); }
            default: { sp(); }
        }
    }

    // The macro's arguments, from Y in the line: words, or "quoted" with their spaces.
    args()
    {
        STZ nargs
        loop
        {
            LDA [ln], Y
            if (Z) { break; }
            CMP #' '
            if (Z) { INY continue; }
            LDX nargs
            CPX #8
            if (C) { break; }
            STZ tmp
            CMP #'"'
            if (Z) { INC tmp INY }
            TYA
            CLC
            ADC lnL
            STA argsL, X
            LDA lnH
            ADC #0
            STA argsH, X
            INC nargs
            loop
            {
                LDA [ln], Y
                if (Z) { break; }
                LDX tmp
                if (NZ)
                {
                    CMP #'"'
                }
                else
                {
                    CMP #' '
                }
                if (Z)
                {
                    LDA #0
                    STA [ln], Y
                    INY
                    break;
                }
                INY
            }
        }
    }

    // X = an argument: t points at it.
    argT()
    {
        LDA argsL, X
        STA tL
        LDA argsH, X
        STA tH
    }

    // X = an argument, A = the number if there is none: A = its number.
    number()
    {
        CPX nargs
        if (C) { return; }
        argT();
        STZ tmp
        loop
        {
            LDA [t]
            SEC
            SBC #'0'
            CMP #10
            if (C) { break; }
            PHA
            LDA tmp
            ASL
            ASL
            ADC tmp
            ASL
            STA tmp
            PLA
            CLC
            ADC tmp
            STA tmp
            incT();
        }
        LDA tmp
    }

    // .B .I .BR ...: each argument in turn in f1 and f2, a space between unless glued.
    fontMacro()
    {
        LDA nargs
        if (Z)
        {
            LDA f1                      // alone: the next line
            INC A
            STA nextFont
            return;
        }
        LDA font
        PHA
        LDX #0
        loop
        {
            CPX nargs
            if (Z) { break; }
            PHX
            TXA
            AND #1
            if (Z) { LDA f1 } else { LDA f2 }
            changeFont();
            PLX
            PHX
            argT();
            text();
            LDA glue
            if (Z) { endWord(); }
            PLX
            INX
        }
        PLA
        STA font
        lineDone();
    }

    // .TH name section: NAME(1) at both ends of the first line.
    th()
    {
        title();
        LDA col
        ASL
        STA tmp
        SEC
        LDA #width
        SBC tmp
        if (C)
        {
            TAX
            loop
            {
                CPX #0
                if (Z) { break; }
                PHX
                LDA #' '
                outCol();
                PLX
                DEX
            }
        }
        title();
        newLine();
        newLine();
    }

    title()
    {
        LDX #0
        argT();
        loop
        {
            LDA [t]
            if (Z) { break; }
            outCol();
            incT();
        }
        LDA #'('
        outCol();
        LDX #1
        argT();
        LDA [t]
        outCol();
        LDA #')'
        outCol();
    }

    // .SH and .SS: A = the heading's indent; the heading in bold, then the body's indent.
    heading()
    {
        PHA
        blankLine();
        PLA
        STA indent
        LDA #1
        STA font
        LDX #0
        loop
        {
            CPX nargs
            if (Z) { break; }
            PHX
            argT();
            text();
            endWord();
            PLX
            INX
        }
        breakLine();
        STZ font
        STZ rsDepth
        LDA #5
        STA base
        STA indent
        STA pind
    }

    paragraph()
    {
        blankLine();
        LDA base
        STA indent
        LDA #5
        STA pind
    }

    // .TP [n]: the next line is the tag.
    tp()
    {
        blankLine();
        LDX #0
        LDA pind
        number();
        STA pind
        tag();
    }

    tag()
    {
        LDA base
        STA indent
        LDA #1
        STA tagNext
    }

    // .IP tag [n]
    ip()
    {
        blankLine();
        LDX #1
        LDA pind
        number();
        STA pind
        tag();
        LDA nargs
        if (NZ)
        {
            LDX #0
            argT();
            text();
        }
        lineDone();
    }

    // .RS [n]: the body n further right.
    rs()
    {
        breakLine();
        LDX rsDepth
        CPX #4
        if (C) { return; }
        LDA base
        STA rsStack, X
        INC rsDepth
        LDX #0
        LDA pind
        number();
        CLC
        ADC base
        STA base
        STA indent
    }

    // .RE: back.
    re()
    {
        breakLine();
        LDX rsDepth
        if (Z) { return; }
        DEX
        STX rsDepth
        LDA rsStack, X
        STA base
        STA indent
    }

    // .sp [n]: n blank lines (1).
    sp()
    {
        breakLine();
        LDX #0
        LDA #1
        number();
        TAX
        loop
        {
            CPX #0
            if (Z) { break; }
            PHX
            newLine();
            PLX
            DEX
        }
    }
}

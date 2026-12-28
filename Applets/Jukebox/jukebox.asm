program Jukebox
{
    // jukebox [file]: plays a sound file on the sound card, as play does, and shows on the v3 board's
    // video card what the chip is doing (Show.asm). With no file it lists the current folder's folders and tunes, to
    // choose from with the keys or the mouse. It is Ken's jukebox (TTLSim's Ida/Samples/stage_g_user/jukebox.c).
    //
    // Everything is drawn on the card's page 1, with characters of its own (Glyphs.asm) in place of 46 of the
    // font's. The console's text stays on page 0, and is there again at the end with the font as it was.

    #define CPU_65C02
    #define SMALLCODE

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../Screen/Card"
    uses "../Screen/Font"
    uses "../Screen/Mouse"
    uses "Cells"
    uses "Glyphs"
    uses "Tune"
    uses "Show"

    const string usage   = "usage: jukebox [file]\n";
    const string noCard  = "jukebox: no video card\n";
    const string notOne  = "jukebox: not a sound file\n";
    const string noTunes = "jukebox: no sound files here\n";
    const string of      = " of ";
    const string current = "";
    const string parent  = "..";

    const string upText     = "up a folder";
    const string folderText = "folder";
    const string oneTune    = " tune";
    const string someTunes  = " tunes";
    const string reading    = "reading ";
    const string listBack   = "Up Down choose   Enter play or open   Left up   Esc back";
    const string listQuit   = "Up Down choose   Enter play or open   Left up   Esc quit";

    // Memory above the program, before Tune's and Show's
    const uint names  = 0x5C00;         // 16 for each entry
    const uint titles = 0x6000;         // 56
    const uint kinds  = 0x6E00;
    const uint order  = 0x6E40;         // the entries in the order they are listed
    const uint left   = 0x6EF0;         // the folder .. has just left: 16 bytes
    const uint here   = 0x6F00;         // the current folder's path: 128
    const uint start  = 0x6F80;         // and as it was at the start

    const byte most     = 64;           // entries
    const byte wide     = 55;           // a title's characters in the list
    const byte listTop  = 4;            // the list's first row
    const byte listRows = 23;

    enum Kind { Up = 0, Folder = 1, Tune = 2, }

    // A key: what the terminal sends, or these for the arrows
    const byte KeyUp   = 0x80;
    const byte KeyDown = 0x81;
    const byte KeyLeft = 0x82;

    // The list's own, kept while a tune plays
    const uint state    = 0x724C;
    const uint entries  = state;
    const uint tunes    = state + 1;
    const uint chosen   = state + 2;    // the entry chosen, in the list's order
    const uint first    = state + 3;    // the one on its first row
    const uint picked   = state + 4;    // not 0: play it, or open it
    const uint depth    = state + 5;    // folders below the one jukebox began in
    const uint quitting = state + 6;    // back to the list, or out of it
    const uint leaving  = state + 7;    // out, whatever is on the screen
    const uint listing  = state + 8;    // run with no file
    const uint playing  = state + 9;    // a tune's screen, not the list's
    const uint mouse    = state + 10;   // there is one
    const uint held     = state + 11;   // its buttons, as they were
    const uint dragging = state + 12;   // the left one went down on the progress line
    const uint sought   = state + 13;   // and the mark it was last over
    const uint ending   = state + 14;   // the music is over, the screen falls still
    const uint next     = state + 15;   // 3 bytes: when the screen is next drawn
    const uint endAt    = state + 18;   // 3 bytes: when the tune's screen goes
    const uint entryL   = state + 21;   // FileEntry's next
    const uint entryH   = state + 22;
    const uint seen     = state + 23;   // the mouse has moved: its pointer is shown

    // Zero page: Show works these out afresh for each update
    const byte ptr   = 0xB0;            // 2 bytes
    const byte other = 0xB2;            // 2 bytes
    const byte place = 0xB4;            // an entry's in the list's order
    const byte kind  = 0xB5;
    const byte new   = 0xB6;            // the entry scan is adding
    const byte x     = 0xB8;
    const byte y     = 0xB9;
    const byte since = 0xBA;
    const byte lit   = 0xBB;            // listRow's: not 0 for the entry chosen

    Hopper()
    {
        LDX #23
        loop
        {
            STZ state, X
            DEX
            if (MI) { break; }
        }
        LDA #1
        STA Tune.Ended                  // nothing to pump yet
        STZ Tune.Paused
        LDA #(start % 256)
        LDX #(start / 256)
        folderName();
        Args.Count();
        CMP #2
        if (NC) { INC listing }
        if (Z)
        {
            named();
            if (NC) { return; }
        }
        else
        {
            if (C)
            {
                LDA #(usage % 256)
                LDX #(usage / 256)
                JMP fail
            }
            scan();
            isUp();                     // is there more than the way up?
            if (Z) { LDA entries  DEC A } else { LDA entries }
            if (Z)
            {
                LDA #(noTunes % 256)
                LDX #(noTunes / 256)
                JMP fail
            }
            chooseFirst();
        }
        LDA ZP.FLAGS
        AND # Card.ScreenBit
        if (Z)
        {
            goBack();
            LDA #(noCard % 256)
            LDX #(noCard / 256)
            JMP fail
        }
        LDA #(Glyphs.Rows % 256)
        LDY #(Glyphs.Rows / 256)
        Cells.Font();
        Cells.Open();
        LDA ZP.FLAGS
        AND # Card.InputBit
        STA mouse
        if (NZ) { Mouse.Start(); }
        LDA listing
        if (NZ) { list(); } else { play(); }
        Tune.Hush();
        LDA mouse
        if (NZ) { Mouse.Stop(); }
        LDA #((Font.Glyphs + Glyphs.First * 16) % 256)
        LDY #((Font.Glyphs + Glyphs.First * 16) / 256)
        Cells.Font();
        Cells.Close();
        LDA listing
        if (Z) { played(); }
        goBack();
        STZ ZP.LastError
    }

    // Prints the message at X:A; the command has failed.
    fail()
    {
        print();
        LDA # BIOSInterface.Failed
        STA ZP.LastError
    }

    print()
    {
        STA ZP.STRL
        STX ZP.STRH
        JMP Print.String
    }

    // The tune's title, and the time played of its length.
    played()
    {
        LDA #(Tune.Title % 256)
        LDX #(Tune.Title / 256)
        print();
        Print.NewLine();
        LDA Tune.Seconds
        LDX Tune.Seconds+1
        time();
        LDA #(of % 256)
        LDX #(of / 256)
        print();
        LDA Tune.Length
        LDX Tune.Length+1
        time();
        JMP Print.NewLine
    }

    time()
    {
        Show.Minutes();
        LDA #(Show.Digits % 256)
        LDX #(Show.Digits / 256)
        JMP print
    }

    // ---- folders and names ----

    // The current folder's path to X:A.
    folderName()
    {
        STA ZP.IDXL
        STX ZP.IDXH
        LDA #128
        JMP File.DirName
    }

    goBack()
    {
        LDA #(start % 256)
        LDX #(start / 256)
        JMP go
    }

    // Into the folder X:A. C clear if it cannot be.
    go()
    {
        STA ZP.STRL
        STX ZP.STRH
        JMP File.DirChange
    }

    // The file the command names, loaded, in its own folder: File.ReadAt keeps a name's place only when it is short. C clear
    // if it cannot be played, which is said, or the shell says from LastError.
    named()
    {
        LDA #1
        Args.GetArg();
        LDA # File.FileType.Any
        File.StartLoad();
        if (NC) { return; }
        Tune.Heading();
        if (NC)
        {
            LDA ZP.LastError
            if (Z)
            {
                LDA #(notOne % 256)
                LDX #(notOne / 256)
                fail();
            }
            CLC
            return;
        }
        LDA #1
        Args.GetArg();
        LDY #0
        LDX #0                          // X = where the name starts
        loop
        {
            LDA [ZP.STR], Y
            STA names, Y
            if (Z) { break; }
            INY
            CMP #'/'
            if (Z) { TYA  TAX }
        }
        LDY #0
        PHX
        loop
        {
            LDA names, X
            STA Tune.Name, Y
            if (Z) { break; }
            INX
            INY
        }
        PLX
        if (NZ)
        {
            DEX
            if (Z) { INX }              // "/name"
            STZ names, X
            LDA #(names % 256)
            LDX #(names / 256)
            go();
            if (NC) { return; }
        }
        JMP Tune.Load
    }

    // ptr = entry A's name, or with X = 2 other.
    nameOf()
    {
        STZ ptr+1, X
        ASL
        ASL
        ASL
        ROL ptr+1, X
        ASL
        ROL ptr+1, X
        STA ptr, X
        LDA ptr+1, X
        CLC
        ADC #(names / 256)
        STA ptr+1, X
    }

    // ptr = entry A's title: 56 x A on.
    titleOf()
    {
        STZ ptr+1
        ASL
        ASL
        ASL
        ROL ptr+1
        STA ptr
        STA other
        LDA ptr+1
        STA other+1
        LDX #3
        loop
        {
            ASL other
            ROL other+1
            DEX
            if (Z) { break; }
        }
        SEC
        LDA other
        SBC ptr
        STA ptr
        LDA other+1
        SBC ptr+1
        CLC
        ADC #(titles / 256)
        STA ptr+1
    }

    // Z set if the list starts with the way up.
    isUp()
    {
        LDA entries
        if (Z) { INC A return; }
        LDX order
        LDA kinds, X
    }

    chooseFirst()
    {
        STZ chosen
        STZ first
        isUp();
        if (NZ) { return; }
        LDA entries
        DEC A
        if (NZ) { INC chosen }
    }

    // The current folder's folders and sound files: .. first, below the root, then the folders, then the tunes, each in
    // order of name.
    scan()
    {
        LDA #(here % 256)
        LDX #(here / 256)
        folderName();
        STZ entries
        STZ tunes
        STZ entryL
        STZ entryH
        LDA here+1
        if (NZ)
        {
            LDX #2
            loop
            {
                LDA parent, X
                STA Tune.Name, X
                DEX
                if (MI) { break; }
            }
            LDA # Kind.Up
            add();
        }
        loop
        {
            LDA entries
            CMP # most
            if (Z) { break; }
            LDA #(current % 256)
            STA ZP.STRL
            LDA #(current / 256)
            STA ZP.STRH
            LDA entryL
            STA ZP.ACCL
            LDA entryH
            STA ZP.ACCH
            File.Entry();
            if (NC) { break; }
            STA kind
            LDA ZP.ACCL
            STA entryL
            LDA ZP.ACCH
            STA entryH
            INC entryL
            if (Z) { INC entryH }
            LDY #15
            loop
            {
                LDA [ZP.STR], Y
                STA Tune.Name, Y
                DEY
                if (MI) { break; }
            }
            STZ Tune.Name+15
            LDA kind
            AND # File.Flags.Folder
            if (NZ) { LDA # Kind.Folder  add();  continue; }
            LDA kind
            AND #(File.Flags.Executable | File.Flags.VM)
            if (NZ) { continue; }
            Tune.Load();
            if (NC) { continue; }
            INC tunes
            LDA # Kind.Tune
            add();
        }
        STZ ZP.LastError
    }

    // An entry of kind A with Tune's name and title, put where it goes in the order.
    add()
    {
        STA kind
        LDX entries
        STX new
        STA kinds, X
        TXA
        PHA
        LDX #0
        nameOf();
        LDY #15
        loop
        {
            LDA Tune.Name, Y
            STA [ptr], Y
            DEY
            if (MI) { break; }
        }
        PLA
        titleOf();
        LDY #0
        LDA kind
        CMP # Kind.Tune
        if (Z)
        {
            loop
            {
                LDA Tune.Title, Y
                STA [ptr], Y
                if (Z) { break; }
                INY
                CPY # wide
                if (Z) { break; }
            }
        }
        LDA #0
        STA [ptr], Y
        LDA entries
        STA place
        INC entries
        loop
        {
            LDX place
            if (Z) { break; }
            before();
            if (NC) { break; }
            LDX place
            LDA order-1, X
            STA order, X
            DEC place
        }
        LDX place
        LDA new
        STA order, X
    }

    // C set if the entry new goes before the one listed at X - 1.
    before()
    {
        LDA order-1, X
        TAX
        LDA kinds, X
        CMP kind
        if (NZ) { return; }             // C: its kind is the later one
        TXA
        LDX #2
        nameOf();
        LDA new
        LDX #0
        nameOf();
        LDY #0
        loop
        {
            LDA [other], Y
            CMP [ptr], Y
            if (NZ) { return; }
            INY
            CMP #0
            if (Z) { CLC return; }
        }
    }

    // Into the folder chosen, or up when it is .., where the folder left is then the one chosen.
    enter()
    {
        LDX chosen
        LDA order, X
        TAX
        LDY kinds, X
        STY kind
        TXA
        LDX #0
        nameOf();
        LDA kind
        if (Z)                          // left = the path's last part
        {
            LDY #0
            LDX #0
            loop
            {
                LDA here, Y
                if (Z) { break; }
                INY
                CMP #'/'
                if (Z) { TYA  TAX }
            }
            LDY #0
            loop
            {
                LDA here, X
                STA left, Y
                if (Z) { break; }
                INX
                INY
                CPY #15
                if (Z) { break; }
            }
        }
        LDA kind
        PHA
        LDA ptr
        LDX ptr+1
        go();
        PLA
        STA kind
        if (NC) { STZ ZP.LastError return; }
        LDA kind
        if (Z) { DEC depth } else { INC depth }
        PHA
        scan();
        chooseFirst();
        PLA
        if (NZ) { return; }
        LDX entries
        loop
        {
            DEX
            if (MI) { return; }
            STX place
            LDA order, X
            LDX #0
            nameOf();
            LDY #0
            loop
            {
                LDA [ptr], Y
                CMP left, Y
                if (NZ) { break; }
                INY
                CMP #0
                if (Z) { LDA place  STA chosen return; }
            }
            LDX place
        }
    }

    // ---- the list ----

    // The list until Escape in the folder jukebox began in, or Control-C. After a tune that played to its end the next entry is
    // chosen.
    list()
    {
        loop
        {
            drawList();
            STZ picked
            STZ quitting
            loop
            {
                input();
                LDA picked
                ORA quitting
                if (NZ) { break; }
            }
            LDA quitting
            if (NZ) { return; }
            LDX chosen
            LDA order, X
            TAX
            LDA kinds, X
            CMP # Kind.Tune
            if (NZ) { enter(); continue; }
            TXA
            LDX #0
            nameOf();
            LDY #15
            loop
            {
                LDA [ptr], Y
                STA Tune.Name, Y
                DEY
                if (MI) { break; }
            }
            LDA # Show.Help
            STA Cells.Row
            LDA #3
            STA Cells.Column
            LDA #(reading % 256)
            LDY #(reading / 256)
            LDX # Cells.Dim
            Cells.Text();
            LDA #(Tune.Name % 256)
            LDY #(Tune.Name / 256)
            LDX # Cells.Dim
            Cells.Text();
            LDY #48
            Cells.Spaces();
            Tune.Load();
            if (NC) { STZ ZP.LastError continue; }
            play();
            LDA leaving
            if (NZ) { return; }
            LDA quitting
            if (NZ) { continue; }
            LDA chosen
            INC A
            CMP entries
            if (NC) { STA chosen }
        }
    }

    drawList()
    {
        LDA chosen
        CMP first
        if (NC) { STA first }
        SEC
        SBC #(listRows - 1)
        if (C)
        {
            CMP first
            if (C) { STA first }
        }
        Cells.Clear();
        below();
        Show.Header();
        LDA #2
        STA Cells.Row
        LDA #1
        STA Cells.Column
        LDX # Cells.Gold
        Cells.Ink();
        LDA # Glyphs.Note
        Cells.Put();
        INC Cells.Column
        LDA #64
        STA Cells.Edge
        LDA #(here % 256)
        LDY #(here / 256)
        LDX # Cells.Plain
        Cells.Text();
        LDA #80
        STA Cells.Edge
        LDA #66
        STA Cells.Column
        LDA tunes
        STA ZP.NEXT0
        STZ ZP.NEXT1
        STZ ZP.NEXT2
        Show.Decimal();
        LDX # Cells.Label
        LDY #3
        Show.From();
        LDX # Cells.Label
        LDA tunes
        CMP #1
        if (Z)
        {
            LDA #(oneTune % 256)
            LDY #(oneTune / 256)
        }
        else
        {
            LDA #(someTunes % 256)
            LDY #(someTunes / 256)
        }
        Cells.Text();
        LDA #(listTop - 1)
        LDX #(listTop + listRows)
        Show.Frame();
        LDA first
        STA place
        loop
        {
            LDA place
            CMP entries
            if (C) { break; }
            SEC
            SBC first
            CMP # listRows
            if (C) { break; }
            listRow();
            INC place
        }
        LDA # Show.Help
        STA Cells.Row
        LDA #3
        STA Cells.Column
        below();
        if (NZ)
        {
            LDA #(listBack % 256)
            LDY #(listBack / 256)
        }
        else
        {
            LDA #(listQuit % 256)
            LDY #(listQuit / 256)
        }
        LDX # Cells.Dim
        Cells.Text();
        JMP pointer
    }

    // Out: A not 0 (and NZ) in a folder below the one jukebox began in.
    below()
    {
        LDA depth
        if (MI) { LDA #0 }
    }

    // The entry listed at place, lit if it is the one chosen.
    listRow()
    {
        LDA place
        SEC
        SBC first
        CLC
        ADC # listTop
        STA Cells.Row
        STZ lit
        LDX # Cells.Plain
        LDA place
        CMP chosen
        if (Z)
        {
            INC lit
            LDX # Cells.Chosen
        }
        Cells.Ink();
        LDA #2
        STA Cells.Column
        LDY #76
        Cells.Spaces();
        LDA lit
        if (NZ)
        {
            LDA #3
            STA Cells.Column
            LDX # Cells.ChosenN
            Cells.Ink();
            LDA # Glyphs.Play
            Cells.Put();
        }
        LDX place
        LDA order, X
        TAX
        LDY kinds, X
        STY kind
        PHA
        LDX #0
        nameOf();
        LDA #5
        STA Cells.Column
        LDX # Cells.ChosenN
        LDA lit
        if (Z)
        {
            LDX # Cells.Gold
            LDA kind
            CMP # Kind.Tune
            if (NZ) { LDX #(Cells.VoiceA + 1) }
        }
        LDA ptr
        LDY ptr+1
        Cells.Text();
        LDA kind
        CMP # Kind.Tune
        if (Z)
        {
            LDA #22
            STA Cells.Column
            PLA
            titleOf();
            LDX # Cells.Plain
            LDA lit
            if (NZ) { LDX # Cells.Chosen }
            LDA ptr
            LDY ptr+1
            JMP Cells.Text
        }
        PLA
        LDA #'/'
        Cells.Put();
        LDA #22
        STA Cells.Column
        LDX # Cells.Label
        LDA lit
        if (NZ) { LDX # Cells.Chosen }
        LDA kind
        if (Z)
        {
            LDA #(upText % 256)
            LDY #(upText / 256)
        }
        else
        {
            LDA #(folderText % 256)
            LDY #(folderText / 256)
        }
        JMP Cells.Text
    }

    // The entry listed at A chosen, if there is one.
    choose()
    {
        CMP entries
        if (C) { return; }
        CMP chosen
        if (Z) { return; }
        LDX chosen
        STX place
        STA chosen
        CMP first
        if (NC) { JMP drawList }
        SBC first                       // C is set
        CMP # listRows
        if (C) { JMP drawList }
        listRow();
        LDA chosen
        STA place
        JMP listRow
    }

    // ---- a tune ----

    // The tune loaded, with its screen, until it ends or a key stops it (quitting).
    play()
    {
        STZ quitting
        STZ ending
        STZ dragging
        Tune.Hush();
        Tune.Measure();
        LDA listing
        Show.Start();
        INC playing
        pointer();
        Tune.Empty();
        LDX #2
        loop
        {
            LDA Tune.Now, X
            STA next, X
            DEX
            if (MI) { break; }
        }
        loop
        {
            Tune.Pump();
            Tune.Tick();
            Tune.Clock();
            LDA ending
            if (Z)
            {
                LDA Tune.Ended
                if (NZ)
                {
                    INC ending
                    Tune.Hush();
                    STZ Tune.Regs+8
                    STZ Tune.Regs+9
                    STZ Tune.Regs+10
                    CLC                 // a second for the screen to fall still
                    LDA Tune.Now
                    ADC #(1000 % 256)
                    STA endAt
                    LDA Tune.Now+1
                    ADC #(1000 / 256)
                    STA endAt+1
                    LDA Tune.Now+2
                    ADC #0
                    STA endAt+2
                }
            }
            else
            {
                LDX #(endAt - next)
                passed();
                if (PL) { break; }
            }
            LDX #0
            passed();
            if (PL)
            {
                CLC                     // 25 times a second
                LDA next
                ADC #40
                STA next
                if (C)
                {
                    INC next+1
                    if (Z) { INC next+2 }
                }
                passed();
                if (PL)                 // late: from now
                {
                    LDX #2
                    loop
                    {
                        LDA Tune.Now, X
                        STA next, X
                        DEX
                        if (MI) { break; }
                    }
                }
                LDA Tune.Paused
                if (Z) { Show.Update(); }
                Show.Progress();
            }
            input();
            LDA quitting
            if (NZ) { break; }
        }
        STZ playing
        LDA #1
        STA Tune.Ended
        STZ Tune.Paused
        JMP Tune.Hush
    }

    // PL once Tune.Now has come to next, or with X = endAt - next to that. Preserves X.
    passed()
    {
        LDA Tune.Now
        CMP next, X
        LDA Tune.Now+1
        SBC next+1, X
        LDA Tune.Now+2
        SBC next+2, X
    }

    // The tune to the mark under column x, whatever the row.
    drag()
    {
        LDA x
        SEC
        SBC # Show.Line
        if (NC) { LDA #0 }
        CMP # Tune.Marks
        if (C) { LDA #(Tune.Marks - 1) }
        CMP sought
        if (Z) { return; }
        STA sought
        TAX
        Tune.Seek();
        STZ ending
        JMP Show.Stale
    }

    // ---- keys and the mouse ----

    input()
    {
        LDA mouse
        if (NZ)
        {
            loop
            {
                Mouse.Next();
                if (NC) { break; }
                report();
                LDA picked
                ORA quitting
                if (NZ) { return; }
            }
        }
        Serial.IsBreak();
        if (C) { JMP leave }
        Serial.IsAvailable();
        if (NC) { return; }
        Serial.WaitForChar();
        CMP #0x1B
        if (Z) { arrow(); }
        LDX playing
        if (Z) { JMP listKey }
        switch (A)
        {
            case 0x03: { JMP leave }
            case 0x1B: { INC quitting }
            case ' ':
            case 'p':
            case 'P': { JMP Tune.Pause }
        }
    }

    leave()
    {
        INC quitting
        INC leaving
    }

    // After an Escape: A = that, when nothing follows it, or what an arrow's sequence stands for, or 0.
    arrow()
    {
        soon();
        if (NC) { LDA #0x1B return; }
        CMP #'['
        if (NZ) { CMP #'O' }
        if (NZ) { LDA #0x1B return; }
        loop
        {
            soon();
            if (NC) { LDA #0 return; }
            CMP #'@'
            if (C) { break; }           // else a number
        }
        switch (A)
        {
            case 'A': { LDA # KeyUp }
            case 'B': { LDA # KeyDown }
            case 'D': { LDA # KeyLeft }
            default:  { LDA #0 }
        }
    }

    // C set and A = the next byte if it comes within 10 ms.
    soon()
    {
        LDA ZP.TICK0
        STA since
        loop
        {
            Tune.Pump();
            Serial.IsAvailable();
            if (C) { Serial.WaitForChar();  SEC return; }
            LDA ZP.TICK0
            SEC
            SBC since
            CMP #11
            if (C) { CLC return; }
        }
    }

    listKey()
    {
        switch (A)
        {
            case 0x03: { JMP leave }
            case 0x1B: { JMP escape }
            case 0x0D:
            case 0x0A: { LDA entries  if (NZ) { INC picked } }
            case KeyUp:   { LDA chosen  DEC A  JMP choose }
            case KeyDown: { LDA chosen  INC A  JMP choose }
            case KeyLeft:
            case 0x08:
            case 0x7F: { isUp();  if (Z) { JMP upward } }
        }
    }

    upward()
    {
        STZ chosen
        INC picked
    }

    // Up a folder while below the one jukebox began in, else out.
    escape()
    {
        below();
        if (NZ)
        {
            isUp();
            if (Z) { JMP upward }
        }
        INC quitting
    }

    // The mouse's pointer, once it has moved.
    pointer()
    {
        LDA seen
        if (Z) { return; }
        LDA Mouse.Column
        STA x
        TAX
        LDA Mouse.Row
        LSR
        STA y
        TAY
        JMP Cells.Point
    }

    // One of the mouse's reports.
    report()
    {
        LDA #1
        STA seen
        pointer();
        LDA held
        EOR #0xFF
        AND Mouse.Buttons
        AND #1
        LDX Mouse.Buttons
        STX held
        LDX playing
        if (NZ) { JMP playMouse }
        CMP #0
        if (NZ) { JMP listPress }
        LDA Mouse.Wheel
        if (Z) { return; }
        if (MI) { LDA chosen  INC A } else { LDA chosen  DEC A }
        JMP choose
    }

    // A not 0: the left button went down.
    playMouse()
    {
        CMP #0
        if (Z)
        {
            LDA dragging
            if (Z) { return; }
            drag();
            LDA held
            AND #1
            if (Z) { STZ dragging }
            return;
        }
        LDA x
        LDX y
        CPX # Show.Time
        if (Z)
        {
            CMP # Show.Line
            if (NC)                     // the play button
            {
                CMP #1
                if (NC) { return; }
                CMP #4
                if (C) { return; }
                JMP Tune.Pause
            }
            CMP #(Show.Line + Tune.Marks)
            if (C) { return; }
            INC dragging
            LDA #0xFF
            STA sought
            JMP drag
        }
        CPX # Show.Help
        if (Z)
        {
            CMP #3
            if (NC) { return; }
            CMP #19
            if (NC) { JMP Tune.Pause }
            CMP #22
            if (NC) { return; }
            CMP #30
            if (NC) { INC quitting }
            return;
        }
        onBack();
        if (NC) { INC quitting }
    }

    // C clear on the back button.
    onBack()
    {
        LDX y
        CPX #1
        if (C) { return; }
        LDA x
        CMP #8
    }

    listPress()
    {
        LDA y
        SEC
        SBC # listTop
        if (C)
        {
            CMP # listRows
            if (NC)
            {
                ADC first               // C is clear
                CMP entries
                if (C) { return; }
                CMP chosen
                if (NZ) { JMP choose }
                INC picked
                return;
            }
        }
        LDA y
        CMP # Show.Help
        if (Z)
        {
            LDA x
            CMP #51
            if (NC) { return; }
            CMP #59
            if (NC) { JMP escape }
            return;
        }
        onBack();
        if (NC) { JMP escape }
    }
}

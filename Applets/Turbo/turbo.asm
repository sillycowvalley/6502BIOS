program Turbo
{
    // turbo [file]: a programming environment in the shape of Turbo Pascal 3's, after Ken's
    // turbo (Docs/Man/man1/turbo.1). A menu from which single keys edit the program (edit), compile it
    // (cc for a .c, which chains cc2 and asm; pas for a .pas, which chains asm; hc for a .hs, which
    // chains hc2, hc3 and hasm) and run it (a Hopper program through hvm). A .hs opens in he.
    //
    // The BIOS runs one program at a time, so turbo cannot call edit or a compiler and wait. It queues
    // two quiet lines ('@': no prompt, no echo) with Chain instead, the tool and then
    // "!turbo -r <phase>" ('!': quiet too, and a break keeps it, so Ctrl-C in the tool or the
    // program comes back to turbo), and keeps what it knows in /.turbo while it is away:
    //   turbo -r e   back from edit
    //   turbo -r c   back from a compile (C)
    //   turbo -r x   back from a compile that R asked for: runs the program if it built
    //   turbo -r r   back from running the program: "-- press a key --"
    // A compile succeeded when the last line's exit status (Address.ExitStatus) is 0. Before a
    // compile turbo makes /.turbo.err, empty; cc, cc2 and asm then write their error line there
    // (Applets/System/ErrorFile.asm), and turbo opens edit on the line it names.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../Editor/Keyboard"

    // ---- zero page ----
    const byte tSlots = 0x59;
    const byte pL     = tSlots+0;           // a pointer
    const byte pH     = tSlots+1;
    const uint p      = tSlots+0;
    const byte qL     = tSlots+2;           // another
    const byte qH     = tSlots+3;
    const uint q      = tSlots+2;
    const byte phase  = tSlots+4;           // 0, or the letter after -r
    const byte key    = tSlots+5;
    const byte count  = tSlots+6;
    const byte line   = 0xD7;               // 0xD7-0xD8: the line of a compile error
    const byte lineH  = 0xD8;
    const byte runAfter = 0xD9;             // 1: R's compile, which runs the program next
    const byte lang     = 0xDA;             // the source's language: 0 C (cc), 1 Pascal (pas), 2 Hopper (hc)
    const byte extLen   = 0xDB;             // splitName: the extension's length
    const byte extAt    = 0xDC;             // and where it would start
    const byte exitStatus = 0xDD;             // afterCompile: the compile's exit status

    // ---- the state, kept in /.turbo between the phases ----
    const byte oWork  = 0;                  // the work file (63 characters and a 0)
    const byte oMain  = 64;                 // the main file
    const byte oFlags = 128;                // bit 0: built (R need not compile first)
    const byte oMsg   = 129;                // the diagnostic shown under the menu (79 and a 0)
    const byte stateSize = 210;
    const byte[] state = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    const byte[] lineBuf = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0 };       // a prompt's answer, a chained line
    const byte[] dirBuf  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0 };       // the active directory
    const byte[] nameBuf = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0 };       // the program's name
    const byte[] errBuf  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };       // the compiler's error line

    const string statePath = "/.turbo";
    const string errPath   = "/.turbo.err";

    // ---- the screen ----
    const string escEos    = "\x1B[J";
    const string escEol    = "\x1B[K";
    const string escHi     = "\x1B[1;33m";  // the hot keys and the values: bold yellow
    const string escBody   = "\x1B[0m";
    const string escBold   = "\x1B[1m";
    const string escRed    = "\x1B[31m";

    const string sLanguage = "Hopper 6502 C";
    const string sPascal   = "Hopper 6502 Pascal";
    const string sHopper   = "Hopper 6502 Hopper";
    const string sVersion  = "Version 1.0";
    const string sBoard    = "Hopper 6502 SBC";
    const string sLicence  = "MIT licence";
    const string sAfter    = "after Turbo Pascal 3.01";
    const string sConsole  = "Console 80x30";

    const string sActive   = "Active directory: ";
    const string sWork     = "Work file: ";
    const string sMain     = "Main file: ";
    const string sEdit     = "Edit";
    const string sCompile  = "Compile";
    const string sRun      = "Run";
    const string sDir      = "Dir";
    const string sQuit     = "Quit";
    const string sText     = "Text: ";
    const string sFree     = "Free: ";
    const string sBytes    = " bytes";
    const string sPrompt   = ">";

    const string sCompiling = "Compiling --> ";
    const string sCode     = "Code:  ";
    const string sCodeFrom = " (0B00-";
    const string sDirOf    = "Directory of ";
    const string sPressKey = "-- press a key --";
    const string sPressEsc = " Press <ESC>";

    const string sNoWork   = "No work file.";
    const string sNotC     = "Not a .c, .pas or .hs file.";
    const string sNotCmd   = "Not a command.";
    const string sNoDir    = "No such directory.";
    const string sFailed   = "Compilation failed.";
    const string sStatus   = " Exit status 0x";
    const string hexDigits = "0123456789ABCDEF";
    const string sTooLong  = "Name too long.";

    const string cEdit     = "@edit ";      // '@': quiet lines (Docs/Shell.md)
    const string cHe       = "@he ";        // the editor for a .asm or .hs file (in colour)
    const string extAsm    = ".asm";
    const string cCc       = "@cc ";          // the compilers, by lang
    const string cPas      = "@pas ";
    const string cHc       = "@hc ";
    const string cHvm      = "@hvm ";       // a Hopper program runs through hvm
    const string extC      = ".c";
    const string extPas    = ".pas";
    const string extHs     = ".hs";
    const string cResume   = "!turbo -r ";   // '!': quiet, and kept by a break (Ctrl-C comes back to turbo)
    const string cQuiet    = "@";
    const string sLine     = "line ";         // cc's "Line N:", pas's "line N:"

    Hopper()
    {
        Keyboard.Initialize();
        STZ phase
        STZ runAfter
        loadState();

        LDA #1
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'r'
                if (Z)
                {
                    LDA #2
                    Args.GetArg();
                    if (C)
                    {
                        LDA [ZP.STR]
                        STA phase
                    }
                }
            }
            else
            {
                // turbo file: the work file and the main file
                LDA #(state % 256)
                STA qL
                LDA #(state / 256)
                STA qH
                copyFromSTR();
                LDA #((state + oMain) % 256)
                STA qL
                LDA #((state + oMain) / 256)
                STA qH
                copyFromSTR();
                STZ state + oFlags
                STZ state + oMsg
            }
        }

        LDA phase
        switch (A)
        {
            case 'e':
            {
                LDA state + oFlags      // edited: compile again
                AND #0xFE
                STA state + oFlags
                drawMenu();
            }
            case 'c':
            {
                afterCompile();
            }
            case 'x':
            {
                INC runAfter
                afterCompile();
            }
            case 'r':
            {
                Print.NewLine();
                LDA #(sPressKey % 256)
                LDY #(sPressKey / 256)
                printAY();
                Keyboard.GetKey();
                drawMenu();
            }
            default:
            {
                signOn();
                Keyboard.GetKey();
                drawMenu();
            }
        }
        LDA phase
        CMP #'-'                        // afterCompile left: nothing more
        if (NZ)
        {
            menuLoop();
        }
        saveState();
    }

    // ---- the state ----

    loadState()
    {
        LDA #(statePath % 256)
        STA ZP.STRL
        LDA #(statePath / 256)
        STA ZP.STRH
        LDA #(state % 256)
        STA ZP.IDXL
        LDA #(state / 256)
        STA ZP.IDXH
        LDA # stateSize
        STA ZP.ACCL
        STZ ZP.ACCH
        LDA # FileType.Any
        File.Load();                    // none (or not ours): all zero
        STZ ZP.LastError
        STZ state + oMain - 1           // whatever was read, every string ends
        STZ state + oFlags - 1
        STZ state + stateSize - 1
    }

    saveState()
    {
        LDA #(statePath % 256)
        STA ZP.STRL
        LDA #(statePath / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { return; }
        LDA #(state % 256)
        STA File.SectorSourceL
        LDA #(state / 256)
        STA File.SectorSourceH
        LDA # stateSize
        STA File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        LDA # Flags.Data
        File.EndSave();
        STZ ZP.LastError
    }

    // ---- the screen ----

    // A, Y = a string (low, high): prints it.
    printAY()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    hi()
    {
        LDA #(escHi % 256)
        LDY #(escHi / 256)
        printAY();
    }

    body()
    {
        LDA #(escBody % 256)
        LDY #(escBody / 256)
        printAY();
    }

    // A = a row, Y = a column (both from 0): the cursor there.
    at()
    {
        PHY
        PHA
        LDA #0x1B
        Print.Char();
        LDA #'['
        Print.Char();
        PLA
        INC A
        printSmall();
        LDA #';'
        Print.Char();
        PLA
        INC A
        printSmall();
        LDA #'H'
        Print.Char();
    }

    // A = 0-99: in decimal.
    printSmall()
    {
        LDX #0
        loop
        {
            CMP #10
            if (NC) { break; }
            SBC #10
            INX
        }
        PHA
        CPX #0
        if (NZ)
        {
            TXA
            ORA #'0'
            Print.Char();
        }
        PLA
        ORA #'0'
        Print.Char();
    }

    // A = a row: it and every row below it cleared, the cursor at its start.
    clearFrom()
    {
        LDY #0
        at();
        LDA #(escEos % 256)
        LDY #(escEos / 256)
        printAY();
    }

    // A, Y = a message: in red on row 14 (the rows below cleared).
    say()
    {
        PHY
        PHA
        LDA #14
        clearFrom();
        LDA #(escRed % 256)
        LDY #(escRed / 256)
        printAY();
        PLA
        PLY
        printAY();
        body();
    }

    // A, Y = a string whose first letter is the hot key: that letter highlighted.
    item()
    {
        STA pL
        STY pH
        hi();
        LDA [p]
        Print.Char();
        body();
        INC pL
        if (Z) { INC pH }
        LDA pL
        LDY pH
        printAY();
    }

    // A, Y = a label: printed with its first letter (the command: A, W, M) highlighted, then
    // the string at q highlighted.
    status()
    {
        item();
        hi();
        LDA qL
        LDY qH
        printAY();
        body();
    }

    // ZP.TOP: highlighted, then " bytes".
    figure()
    {
        hi();
        Long.Print();
        body();
        LDA #(sBytes % 256)
        LDY #(sBytes / 256)
        printAY();
    }

    rule()
    {
        LDY #40
        loop
        {
            LDA #'-'
            Print.Char();
            DEY
            if (Z) { break; }
        }
    }

    signOn()
    {
        LDA #0
        clearFrom();
        LDA #(escBold % 256)
        LDY #(escBold / 256)
        printAY();
        rule();
        LDA #1
        LDY #(40 - 11)
        at();
        LDA #(sVersion % 256)
        LDY #(sVersion / 256)
        printAY();
        LDA #2
        LDY #(40 - 15)
        at();
        LDA #(sBoard % 256)
        LDY #(sBoard / 256)
        printAY();
        LDA #4
        LDY #0
        at();
        LDA #(sLicence % 256)
        LDY #(sLicence / 256)
        printAY();
        LDA #4
        LDY #(40 - 23)
        at();
        LDA #(sAfter % 256)
        LDY #(sAfter / 256)
        printAY();
        LDA #5
        LDY #0
        at();
        rule();
        LDA #1
        LDY #0
        at();
        hi();
        LDA #(state % 256)              // the work file's language: Pascal for a .pas
        STA pL
        LDA #(state / 256)
        STA pH
        splitName();
        LDA #(sLanguage % 256)
        LDY #(sLanguage / 256)
        if (C)
        {
            LDX lang
            CPX #1
            if (Z)
            {
                LDA #(sPascal % 256)
                LDY #(sPascal / 256)
            }
            CPX #2
            if (Z)
            {
                LDA #(sHopper % 256)
                LDY #(sHopper / 256)
            }
        }
        printAY();
        body();
        LDA #7
        LDY #0
        at();
        LDA #(sConsole % 256)
        LDY #(sConsole / 256)
        printAY();
        LDA #8
        LDY #0
        at();
    }

    drawMenu()
    {
        LDA #0
        clearFrom();

        activeName();
        LDA #(dirBuf % 256)
        STA qL
        LDA #(dirBuf / 256)
        STA qH
        LDA #(sActive % 256)
        LDY #(sActive / 256)
        status();

        LDA #2
        LDY #0
        at();
        LDA #(state % 256)
        STA qL
        LDA #(state / 256)
        STA qH
        LDA #(sWork % 256)
        LDY #(sWork / 256)
        status();

        LDA #3
        LDY #0
        at();
        LDA #((state + oMain) % 256)
        STA qL
        LDA #((state + oMain) / 256)
        STA qH
        LDA #(sMain % 256)
        LDY #(sMain / 256)
        status();

        LDA #5
        LDY #0
        at();
        LDA #(sEdit % 256)
        LDY #(sEdit / 256)
        item();
        LDA #5
        LDY #10
        at();
        LDA #(sCompile % 256)
        LDY #(sCompile / 256)
        item();
        LDA #5
        LDY #20
        at();
        LDA #(sRun % 256)
        LDY #(sRun / 256)
        item();
        LDA #7
        LDY #0
        at();
        LDA #(sDir % 256)
        LDY #(sDir / 256)
        item();
        LDA #7
        LDY #10
        at();
        LDA #(sQuit % 256)
        LDY #(sQuit / 256)
        item();

        LDA #9
        LDY #0
        at();
        LDA #(sText % 256)
        LDY #(sText / 256)
        printAY();
        textSize();
        figure();

        LDA #10
        LDY #0
        at();
        LDA #(sFree % 256)
        LDY #(sFree / 256)
        printAY();
        Memory.Available();
        LDA ZP.ACCL
        STA ZP.TOP0
        LDA ZP.ACCH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        figure();

        LDA #12
        LDY #0
        at();
        hi();
        LDA #(sPrompt % 256)
        LDY #(sPrompt / 256)
        printAY();
        body();

        LDA state + oMsg                // a diagnostic stands under the menu
        if (NZ)
        {
            LDA #((state + oMsg) % 256)
            LDY #((state + oMsg) / 256)
            say();
        }
    }

    // ZP.TOP = the work file's length (0 if there is none).
    textSize()
    {
        STZ ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        LDA state + oWork
        if (Z) { return; }
        LDA #(state % 256)
        STA ZP.STRL
        LDA #(state / 256)
        STA ZP.STRH
        LDA # FileType.Any
        File.Size();
        if (NC)
        {
            STZ ZP.TOP0
            STZ ZP.TOP1
            STZ ZP.TOP2
            STZ ZP.TOP3
        }
        STZ ZP.LastError
    }

    // dirBuf = the active directory.
    activeName()
    {
        LDA #(dirBuf % 256)
        STA ZP.IDXL
        LDA #(dirBuf / 256)
        STA ZP.IDXH
        LDA #64
        File.DirName();
        STZ ZP.LastError
    }

    // The cursor after "> ".
    park()
    {
        LDA #12
        LDY #2
        at();
    }

    // ---- the menu ----

    menuLoop()
    {
        loop
        {
            park();
            Keyboard.GetKey();
            CMP #'a'
            if (C)
            {
                CMP #('z' + 1)
                if (NC) { AND #0xDF }   // either case
            }
            CMP #' '
            if (NC) { continue; }       // control keys and function keys: ignored
            CMP #0x7F
            if (C) { continue; }
            STA key
            Print.Char();               // the command, after "> "
            LDA #(escEol % 256)
            LDY #(escEol / 256)
            printAY();
            STZ state + oMsg            // the command paints over a diagnostic

            LDA key
            switch (A)
            {
                case 'A': { activeCommand(); }
                case 'W':
                {
                    LDA #(sWork % 256)
                    LDY #(sWork / 256)
                    LDX # oWork
                    nameCommand();
                }
                case 'M':
                {
                    LDA #(sMain % 256)
                    LDY #(sMain / 256)
                    LDX # oMain
                    nameCommand();
                }
                case 'E':
                {
                    editCommand();
                    if (C) { break; }
                }
                case 'C':
                {
                    compileCommand();
                    if (C) { break; }
                }
                case 'R':
                {
                    runCommand();
                    if (C) { break; }
                }
                case 'D': { dirCommand(); }
                case 'Q':
                {
                    LDA #13
                    clearFrom();
                    break;
                }
                default:
                {
                    LDA #(sNotCmd % 256)
                    LDY #(sNotCmd / 256)
                    say();
                }
            }
        }
    }

    // A, Y = the prompt: reads an answer into lineBuf on row 13. C set: an answer (count =
    // its length), C clear: Escape.
    ask()
    {
        PHY
        PHA
        LDA #13
        clearFrom();
        PLA
        PLY
        printAY();
        STZ count
        loop
        {
            Keyboard.GetKey();
            CMP # Key.Enter
            if (Z)
            {
                LDX count
                STZ lineBuf, X
                SEC
                return;
            }
            CMP # Key.Escape
            if (Z)
            {
                CLC
                return;
            }
            CMP # Key.Backspace
            if (NZ)
            {
                CMP # Key.Delete
            }
            if (NZ)
            {
                CMP #0x7F
            }
            if (Z)
            {
                LDX count
                if (NZ)
                {
                    DEC count
                    LDA #0x08
                    Print.Char();
                    LDA #' '
                    Print.Char();
                    LDA #0x08
                    Print.Char();
                }
                continue;
            }
            CMP #' '
            if (NC) { continue; }
            CMP #0x7F
            if (C) { continue; }
            LDX count
            CPX #63
            if (C) { continue; }
            STA lineBuf, X
            INC count
            Print.Char();
        }
    }

    // W and M: A, Y = the prompt, X = where the name goes in the state.
    nameCommand()
    {
        PHX
        ask();
        PLX
        if (C)
        {
            TXA
            CLC
            ADC #(state % 256)
            STA qL
            LDA #(state / 256)
            ADC #0
            STA qH
            LDA #(lineBuf % 256)
            STA ZP.STRL
            LDA #(lineBuf / 256)
            STA ZP.STRH
            copyFromSTR();
            notBuilt();
        }
        drawMenu();
    }

    activeCommand()
    {
        LDA #(sActive % 256)
        LDY #(sActive / 256)
        ask();
        if (NC) { drawMenu(); return; }
        LDA count
        if (Z) { drawMenu(); return; }
        LDA #(lineBuf % 256)
        STA ZP.STRL
        LDA #(lineBuf / 256)
        STA ZP.STRH
        File.DirChange();
        if (NC)
        {
            STZ ZP.LastError
            drawMenu();
            LDA #(sNoDir % 256)
            LDY #(sNoDir / 256)
            say();
            return;
        }
        notBuilt();
        drawMenu();
    }

    notBuilt()
    {
        LDA state + oFlags
        AND #0xFE
        STA state + oFlags
    }

    // E: C set when turbo is to return (edit is chained).
    editCommand()
    {
        editTarget();
        LDA [p]
        if (Z)
        {
            LDA #(sNoWork % 256)
            LDY #(sNoWork / 256)
            say();
            CLC
            return;
        }
        notBuilt();
        LDA #0
        STA line
        STA lineH
        LDA #'e'
        chainEdit();
    }

    // p = the file edit opens: the work file, or the main file when no work file is set (the
    // work file setting stays as it is).
    editTarget()
    {
        LDA #(state % 256)
        STA pL
        LDA #(state / 256)
        STA pH
        LDA state + oWork
        if (Z)
        {
            LDA #((state + oMain) % 256)
            STA pL
            LDA #((state + oMain) / 256)
            STA pH
        }
    }

    // p = the file, line = its line (0: none), A = the phase to come back to: chains
    // "edit file [line]" ("he" for a .asm or .hs) and "turbo -r <phase>". C set when they are queued.
    chainEdit()
    {
        PHA
        isAsm();
        if (NC) { isHs(); }
        LDA #(cEdit % 256)
        LDY #(cEdit / 256)
        if (C)
        {
            LDA #(cHe % 256)
            LDY #(cHe / 256)
        }
        startLine();
        appendP();
        LDA line
        ORA lineH
        if (NZ)
        {
            LDA #' '
            appendChar();
            LDA line
            STA ZP.TOP0
            LDA lineH
            STA ZP.TOP1
            appendNumber();
        }
        PLA
        chainWithResume();
    }

    // C set when p names a .asm file (either case)
    isAsm()
    {
        LDY #0
        loop
        {
            LDA [p], Y
            if (Z) { break; }
            INY
        }
        CPY #4
        if (NC) { return; }
        LDX #3
        loop
        {
            DEY
            LDA [p], Y
            ORA #0x20
            CMP extAsm, X
            if (NZ) { CLC return; }
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // C set when p names a .hs file
    isHs()
    {
        LDY #0
        loop
        {
            LDA [p], Y
            if (Z) { break; }
            INY
        }
        CPY #4
        if (NC) { return; }
        LDX #2
        loop
        {
            DEY
            LDA [p], Y
            CMP extHs, X
            if (NZ) { CLC return; }
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // The line in lineBuf, then "turbo -r " and A. C set when both are queued.
    chainWithResume()
    {
        PHA
        LDA count
        CMP #64
        if (C)
        {
            PLA
            tooLong();
            return;
        }
        LDX count
        STZ lineBuf, X
        LDA #(lineBuf % 256)
        STA ZP.STRL
        LDA #(lineBuf / 256)
        STA ZP.STRH
        Args.Chain();
        if (NC)
        {
            PLA
            STZ ZP.LastError
            tooLong();
            return;
        }
        LDA #(cResume % 256)
        LDY #(cResume / 256)
        startLine();
        PLA
        appendChar();
        LDX count
        STZ lineBuf, X
        LDA #(lineBuf % 256)
        STA ZP.STRL
        LDA #(lineBuf / 256)
        STA ZP.STRH
        Args.Chain();
        SEC
    }

    tooLong()
    {
        LDA #(sTooLong % 256)
        LDY #(sTooLong / 256)
        say();
        CLC
    }

    // lineBuf = the string at A, Y (count its length).
    startLine()
    {
        LDX pL                          // p is kept
        PHX
        LDX pH
        PHX
        STA pL
        STY pH
        STZ count
        appendP();
        PLA
        STA pH
        PLA
        STA pL
    }

    // The string at p added to lineBuf (as far as 64 characters).
    appendP()
    {
        LDY #0
        loop
        {
            LDA [p], Y
            if (Z) { break; }
            appendChar();
            INY
        }
    }

    // A added to lineBuf (count goes on counting past the end, so a line too long is seen).
    appendChar()
    {
        LDX count
        CPX #64
        if (NC)
        {
            STA lineBuf, X
        }
        INC count
    }

    // ZP.TOP (16 bits) added to lineBuf in decimal.
    appendNumber()
    {
        LDA #0                          // the digits, pushed lowest first
        PHA
        loop
        {
            LDX #16                     // TOP /= 10, A = the remainder
            LDA #0
            loop
            {
                ASL ZP.TOP0
                ROL ZP.TOP1
                ROL A
                CMP #10
                if (C)
                {
                    SBC #10
                    INC ZP.TOP0
                }
                DEX
                if (Z) { break; }
            }
            ORA #'0'
            PHA
            LDA ZP.TOP0
            ORA ZP.TOP1
            if (Z) { break; }
        }
        loop
        {
            PLA
            if (Z) { break; }
            appendChar();
        }
    }

    // p = the source (the main file, else the work file), nameBuf = the program's name (the
    // source without ".c", ".pas" or ".hs") and lang its language. C clear (said why) when there is
    // none or it is neither.
    source()
    {
        LDA #((state + oMain) % 256)
        STA pL
        LDA #((state + oMain) / 256)
        STA pH
        LDA state + oMain
        if (Z)
        {
            LDA #(state % 256)
            STA pL
            LDA #(state / 256)
            STA pH
            LDA state + oWork
            if (Z)
            {
                LDA #(sNoWork % 256)
                LDY #(sNoWork / 256)
                say();
                CLC
                return;
            }
        }
        splitName();
        if (C) { return; }
        LDA #(sNotC % 256)
        LDY #(sNotC / 256)
        say();
        CLC
    }

    // p = a file name: nameBuf = it without its extension and lang = its language, C set; C
    // clear when it is not a .c, .pas or .hs file.
    splitName()
    {
        LDY #0
        loop
        {
            LDA [p], Y
            STA nameBuf, Y
            if (Z) { break; }
            INY
        }
        STY count                       // the name's length
        LDA #(extC % 256)
        LDY #(extC / 256)
        LDX #0
        hasExt();
        if (C) { return; }
        LDA #(extPas % 256)
        LDY #(extPas / 256)
        LDX #1
        hasExt();
        if (C) { return; }
        LDA #(extHs % 256)
        LDY #(extHs / 256)
        LDX #2
        hasExt();
    }

    // A, Y = an extension (".c"), X = its language: if nameBuf (count long) ends with it and
    // has a name before it, the extension is cut off, lang = X and C is set.
    hasExt()
    {
        STA qL
        STY qH
        STX lang
        LDY #0
        loop
        {
            LDA [q], Y
            if (Z) { break; }
            INY
        }
        STY extLen
        CPY count
        if (C) { CLC return; }          // no name before it
        SEC
        LDA count
        SBC extLen
        STA extAt
        TAX
        LDY #0
        loop
        {
            LDA [q], Y
            if (Z)
            {
                LDX extAt
                STZ nameBuf, X
                SEC
                return;
            }
            CMP nameBuf, X
            if (NZ) { CLC return; }
            INX
            INY
        }
    }

    // C: compiles. C set when turbo is to return (the compile is chained).
    compileCommand()
    {
        source();
        if (NC) { return; }
        LDA #'c'
        LDX runAfter
        if (NZ) { LDA #'x' }
        STZ runAfter
        PHA
        LDA #(cCc % 256)
        LDY #(cCc / 256)
        LDX lang
        CPX #1
        if (Z)
        {
            LDA #(cPas % 256)
            LDY #(cPas / 256)
        }
        CPX #2
        if (Z)
        {
            LDA #(cHc % 256)
            LDY #(cHc / 256)
        }
        startLine();
        appendP();
        LDA count
        CMP #64
        if (C)
        {
            PLA
            tooLong();
            return;
        }
        LDA #(nameBuf % 256)            // the old program goes: there is one only if this builds
        STA ZP.STRL
        LDA #(nameBuf / 256)
        STA ZP.STRH
        File.Delete();
        LDA #(errPath % 256)            // and the compilers write their error here
        STA ZP.STRL
        LDA #(errPath / 256)
        STA ZP.STRH
        File.StartSave();
        LDA # Flags.Data
        File.EndSave();
        STZ ZP.LastError

        LDA #14
        clearFrom();
        LDA #(sCompiling % 256)
        LDY #(sCompiling / 256)
        printAY();
        hi();
        LDA #(nameBuf % 256)
        LDY #(nameBuf / 256)
        printAY();
        body();
        LDA #16                         // the compilers' lines go below
        LDY #0
        at();
        PLA
        chainWithResume();
    }

    // R: runs the program, compiling it first when it may have changed. C set when turbo is
    // to return.
    runCommand()
    {
        source();
        if (NC) { return; }
        LDA state + oFlags
        AND #1
        if (NZ)
        {
            LDA #(nameBuf % 256)
            STA ZP.STRL
            LDA #(nameBuf / 256)
            STA ZP.STRH
            LDA # FileType.Any
            File.Exists();
            STZ ZP.LastError
            if (C)
            {
                runProgram();
                return;
            }
        }
        INC runAfter
        compileCommand();
    }

    // Chains the program (nameBuf) and "turbo -r r", on a clear screen. C set.
    runProgram()
    {
        LDA #(cQuiet % 256)
        LDY #(cQuiet / 256)
        LDX lang
        CPX #2
        if (Z)
        {
            LDA #(cHvm % 256)
            LDY #(cHvm / 256)
        }
        startLine();
        LDA pL
        PHA
        LDA pH
        PHA
        LDA #(nameBuf % 256)
        STA pL
        LDA #(nameBuf / 256)
        STA pH
        appendP();
        PLA
        STA pH
        PLA
        STA pL
        LDA #'r'
        chainWithResume();
        if (NC) { return; }
        LDA #0
        clearFrom();
        SEC
    }

    // D: the active directory under the menu, five names a row, as far as the screen goes.
    dirCommand()
    {
        LDA #14
        clearFrom();
        LDA #(sDirOf % 256)
        LDY #(sDirOf / 256)
        printAY();
        activeName();
        hi();
        LDA #(dirBuf % 256)
        LDY #(dirBuf / 256)
        printAY();
        body();
        LDA #15
        STA line                        // the row
        STZ lineH                       // the column
        STZ ZP.ACCL
        STZ ZP.ACCH
        loop
        {
            LDA #(lineBuf % 256)        // "": the current folder
            STA ZP.STRL
            LDA #(lineBuf / 256)
            STA ZP.STRH
            STZ lineBuf
            File.Entry();
            if (NC) { break; }
            LDA [ZP.STR]
            CMP #'.'                    // .turbo and .turbo.err: not shown
            if (Z)
            {
                INC ZP.ACCL
                if (Z) { INC ZP.ACCH }
                continue;
            }
            LDA ZP.ACCL
            PHA
            LDA ZP.ACCH
            PHA
            LDA ZP.STRL
            PHA
            LDA ZP.STRH
            PHA
            LDA line
            LDY lineH
            at();
            PLY
            PLA
            printAY();
            PLA
            STA ZP.ACCH
            PLA
            STA ZP.ACCL
            INC ZP.ACCL
            if (Z) { INC ZP.ACCH }
            CLC
            LDA lineH
            ADC #16
            STA lineH
            CMP #80
            if (Z)
            {
                STZ lineH
                INC line
                LDA line
                CMP #Limits.ScreenRows
                if (Z) { break; }
            }
        }
        STZ ZP.LastError
    }

    // ---- back from a compile ----

    // Reads and removes the error file. If the compile's exit status is 0 the program was built:
    // the report (or, for R, runs it). If not: the error under the menu, and edit on its line when it names one.
    afterCompile()
    {
        LDA Address.ExitStatus          // the compile's last line (cc, cc2, pas or asm)
        STA exitStatus
        source();
        if (NC) { drawMenu(); return; }

        STZ errBuf
        LDA #(errPath % 256)
        STA ZP.STRL
        LDA #(errPath / 256)
        STA ZP.STRH
        LDA #(errBuf % 256)
        STA ZP.IDXL
        LDA #(errBuf / 256)
        STA ZP.IDXH
        LDA #79
        STA ZP.ACCL
        STZ ZP.ACCH
        LDA # FileType.Any
        File.Load();
        if (C)
        {
            LDX ZP.ACCL
            STZ errBuf, X
        }
        LDA #(errPath % 256)
        STA ZP.STRL
        LDA #(errPath / 256)
        STA ZP.STRH
        File.Delete();
        STZ ZP.LastError

        // Built: no error line and the program is there (turbo deleted it before the compile,
        // and asm saves it only when it assembles). The exit status is not needed for that,
        // so a status a step left behind cannot hide a good build; a failure without an error
        // line shows it.
        LDA errBuf
        if (Z)
        {
            LDA #(nameBuf % 256)
            STA ZP.STRL
            LDA #(nameBuf / 256)
            STA ZP.STRH
            LDA # FileType.Any
            File.Size();
            STZ ZP.LastError
            if (C)
            {
                built();
                return;
            }
        }
        notBuilt();
        LDA errBuf
        if (Z)
        {
            LDA #(sFailed % 256)        // "Compilation failed." and the status if there is one
            LDY #(sFailed / 256)
            startLine();
            LDA exitStatus
            if (NZ)
            {
                LDY #0
                loop
                {
                    LDA sStatus, Y
                    if (Z) { break; }
                    PHY
                    appendChar();
                    PLY
                    INY
                }
                LDA exitStatus
                LSR LSR LSR LSR
                TAY
                LDA hexDigits, Y
                appendChar();
                LDA exitStatus
                AND #0x0F
                TAY
                LDA hexDigits, Y
                appendChar();
            }
            LDX count
            STZ lineBuf, X
            LDA #(lineBuf % 256)
            STA ZP.STRL
            LDA #(lineBuf / 256)
            STA ZP.STRH
            setMessage();
            drawMenu();
            return;
        }
        compileError();
    }

    // The program built (ZP.TOP = its length): for R, runs it; else the report.
    built()
    {
        LDA state + oFlags
        ORA #1
        STA state + oFlags
        LDA runAfter
        if (NZ)
        {
            runProgram();
            LDA #'-'                    // nothing more: turbo returns
            STA phase
            return;
        }
        LDA ZP.TOP0                     // the last address, 0x0B00 + length - 1
        PHA
        LDA ZP.TOP1
        PHA
        drawMenu();
        park();                         // the command stands after "> "
        LDA #'C'
        Print.Char();
        LDA #14
        clearFrom();
        LDA #(sCompiling % 256)
        LDY #(sCompiling / 256)
        printAY();
        hi();
        LDA #(nameBuf % 256)
        LDY #(nameBuf / 256)
        printAY();
        body();
        LDA #17
        LDY #0
        at();
        LDA #(sCode % 256)
        LDY #(sCode / 256)
        printAY();
        PLA
        STA ZP.TOP1
        PLA
        STA ZP.TOP0
        STZ ZP.TOP2
        STZ ZP.TOP3
        PHA
        LDA ZP.TOP1
        PHA
        figure();
        LDA lang
        CMP #2
        if (Z)                          // a Hopper program is hvm's data: no address range
        {
            PLA
            PLA
            return;
        }
        LDA #(sCodeFrom % 256)
        LDY #(sCodeFrom / 256)
        printAY();
        PLA
        TAY
        PLA
        SEC
        SBC #1
        PHA
        TYA
        SBC #0
        CLC
        ADC #0x0B
        Print.Hex();
        PLA
        Print.Hex();
        LDA #')'
        Print.Char();
    }

    // errBuf = the compiler's line. "line N: message" (cc, cc2, pas; either case) becomes "file(N): message" and
    // edit opens the file on line N; any other line (asm's) stands under the menu as it is.
    compileError()
    {
        STZ line
        STZ lineH
        LDA lang
        CMP #2
        if (Z) { hopperError(); return; }
        LDX #0                          // "line " (either case)?
        loop
        {
            LDA sLine, X
            if (Z) { break; }
            LDA errBuf, X
            ORA #0x20
            CMP sLine, X
            if (NZ) { break; }
            INX
        }
        LDA sLine, X
        if (NZ)
        {
            LDA #(errBuf % 256)         // not a compiler's "line N": as it is
            STA ZP.STRL
            LDA #(errBuf / 256)
            STA ZP.STRH
            setMessage();
            drawMenu();
            return;
        }
        loop                            // the number
        {
            LDA errBuf, X
            SEC
            SBC #'0'
            CMP #10
            if (C) { break; }
            PHA
            LDA line                    // line = line * 10 + digit
            STA ZP.TOP0
            LDA lineH
            STA ZP.TOP1
            ASL line
            ROL lineH
            ASL line
            ROL lineH
            CLC
            LDA line
            ADC ZP.TOP0
            STA line
            LDA lineH
            ADC ZP.TOP1
            STA lineH
            ASL line
            ROL lineH
            PLA
            CLC
            ADC line
            STA line
            if (C) { INC lineH }
            INX
        }
        PHX                             // errBuf + X = ": message"
        STZ count                       // the message: "file(N): message"
        appendP();
        LDA #'('
        appendChar();
        LDA line
        STA ZP.TOP0
        LDA lineH
        STA ZP.TOP1
        appendNumber();
        LDA #')'
        appendChar();
        PLX
        loop
        {
            LDA errBuf, X
            if (Z) { break; }
            PHX
            appendChar();
            PLX
            INX
        }
        LDX count                       // (cut to 63 characters)
        CPX #63
        if (C) { LDX #63 }
        STZ lineBuf, X
        LDA #(lineBuf % 256)
        STA ZP.STRL
        LDA #(lineBuf / 256)
        STA ZP.STRH
        setMessage();

        // the error's file becomes the work file (when a work file is set: without one, E edits
        // the main file anyway)
        LDA pL
        CMP #(state % 256)
        if (NZ)
        {
            LDA state + oWork           // the source was the main file: it is the work file now
            if (NZ)
            {
                LDA #((state + oMain) % 256)
                STA ZP.STRL
                LDA #((state + oMain) / 256)
                STA ZP.STRH
                LDA #(state % 256)
                STA qL
                LDA #(state / 256)
                STA qH
                copyFromSTR();
            }
        }

        drawMenu();
        LDA #(sPressEsc % 256)
        LDY #(sPressEsc / 256)
        printAY();
        loop
        {
            Keyboard.GetKey();
            CMP # Key.Escape
            if (Z) { break; }
        }
        editTarget();
        LDA #'e'
        chainEdit();
        if (C)
        {
            LDA #'-'                    // turbo returns
            STA phase
        }
    }

    // errBuf = hc's line, "path(N): message" (the path may be a unit the program uses): it stands
    // under the menu as it is, and he opens that file on line N (the work and main files stay)
    hopperError()
    {
        LDA #(errBuf % 256)
        STA ZP.STRL
        LDA #(errBuf / 256)
        STA ZP.STRH
        setMessage();
        LDX #0                          // its '(', within the first 63 characters
        loop
        {
            LDA errBuf, X
            if (Z) { drawMenu(); return; }
            CMP #'('
            if (Z) { break; }
            STA nameBuf, X
            INX
            CPX #63
            if (Z) { drawMenu(); return; }
        }
        STZ nameBuf, X
        INX
        loop                            // the number
        {
            LDA errBuf, X
            SEC
            SBC #'0'
            CMP #10
            if (C) { break; }
            PHA
            LDA line                    // line = line * 10 + digit
            STA ZP.TOP0
            LDA lineH
            STA ZP.TOP1
            ASL line
            ROL lineH
            ASL line
            ROL lineH
            CLC
            LDA line
            ADC ZP.TOP0
            STA line
            LDA lineH
            ADC ZP.TOP1
            STA lineH
            ASL line
            ROL lineH
            PLA
            CLC
            ADC line
            STA line
            if (C) { INC lineH }
            INX
        }
        LDA errBuf, X
        CMP #')'
        if (NZ) { drawMenu(); return; }
        drawMenu();
        LDA #(sPressEsc % 256)
        LDY #(sPressEsc / 256)
        printAY();
        loop
        {
            Keyboard.GetKey();
            CMP # Key.Escape
            if (Z) { break; }
        }
        LDA #(nameBuf % 256)
        STA pL
        LDA #(nameBuf / 256)
        STA pH
        LDA #'e'
        chainEdit();
        if (C)
        {
            LDA #'-'                    // turbo returns
            STA phase
        }
    }

    // The string at STR becomes the diagnostic under the menu (cut to 79 characters).
    setMessage()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA state + oMsg, Y
            if (Z) { break; }
            INY
            CPY #79
            if (Z)
            {
                LDA #0
                STA state + oMsg, Y
                break;
            }
        }
    }

    // The string at STR copied to q (cut to 63 characters).
    copyFromSTR()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA [q], Y
            if (Z) { break; }
            INY
            CPY #63
            if (Z)
            {
                LDA #0
                STA [q], Y
                break;
            }
        }
    }
}

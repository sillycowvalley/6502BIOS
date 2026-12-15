// hc name: the first pass of the board's Hopper compiler (Docs/Hopper.md section 4). Reads
// name.hs and every unit its uses name, depth first as the IDE's compiler does, scans each into
// tokens (Lexer) and writes them, with the names they use, as name.hsy; then chains "@hc2 name"
// (hc2, hc3 and hasm follow, so one command makes the program).
//
// A uses path that starts with '/' is under the board's Hopper root, /usr/include/hopper, in
// lower case (Install /usr puts the library there so; the BIOS's names are case-sensitive); any other is looked for beside the file that uses it,
// then beside the program. A file is read once however many files use it.
//
// Then it reads each file's top level (Decls): its unit's name and its declarations.
//
// name.hsy: "HSY" and a version byte (1); the names (2 bytes: how many; each its length and
// letters); the files (1 byte: how many; each its path, as a length and its characters, then its
// token stream's length in 2 bytes and the stream, Tokens.asm); for each file, its unit (its name,
// 1 if a program, how many declarations in 2 bytes, their tables' length in 2 bytes and the
// tables, Decls.asm); then the files' numbers in the order the IDE declares them (each after the
// files it uses).
program HC
{
    #define CPU_65C02S

    uses "../../System/Definitions"
    uses "../../System/Args"
    uses "../../System/Print"
    uses "../../System/Long"
    uses "../../System/File"
    uses "../../System/Memory"
    uses "../../System/ErrorFile"

    uses "Tokens"
    uses "Names"
    uses "FloatLiteral"
    uses "Lexer"
    uses "Decls"


    // zero page: hc 0x59-0x5F and 0x88-0x96, Lexer 0x60-0x6F and 0x80-0x87, Names 0x70-0x7F,
    // FloatLiteral 0x97-0x9F
    const byte savedSP    = 0x59;            // the stack as Hopper() found it: an error goes back to it
    const byte blockL     = 0x5A;            // the memory hc works in
    const byte blockH     = 0x5B;
    const byte blockEndL  = 0x5C;
    const byte blockEndH  = 0x5D;
    const byte fileCount  = 0x5E;
    const byte current    = 0x5F;            // the file being read (its number)
    const uint tokens     = 0x88;            // where the next file's tokens go
    const byte tokensL    = 0x88;
    const byte tokensH    = 0x89;
    const uint pool       = 0x8A;            // where the next path goes
    const byte poolL      = 0x8A;
    const byte poolH      = 0x8B;
    const uint scan       = 0x8C;            // a file's tokens, looked through for uses
    const byte scanL      = 0x8C;
    const byte scanH      = 0x8D;
    const uint src        = 0x8E;            // a file's text
    const byte srcL      = 0x8E;
    const byte srcH      = 0x8F;
    const byte sizeL      = 0x90;
    const byte sizeH      = 0x91;
    const byte i          = 0x92;
    const byte j          = 0x93;
    const uint ptr        = 0x94;
    const byte ptrL       = 0x94;
    const byte ptrH       = 0x95;
    const byte partLength = 0x96;

    const uint namesSize  = 7168;            // the names: 4 KB of letters, 5 bytes more each
    const uint poolSize   = 2048;            // the files' paths
    const byte maxFiles   = 32;
    const byte maxPath    = 63;

    // each file: its path (in the pool) and its tokens
    const byte[] filePathL  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] filePathH  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileTokL   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileTokH   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileEndL   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] fileEndH   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    // each file's unit: its name, program or not, its declarations and their tables
    const byte[] unitNameL  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] unitNameH  = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] unitKind   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declCountL = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declCountH = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declL      = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declH      = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declEndL   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declEndH   = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    // the files in the order the IDE declares them: each after the files it uses
    const byte[] declareOrder = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] declaredCount = { 0 };

    // paths: being made, and the program's folder
    const byte[] path = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] normal = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] programDir = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] hsyName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    const byte[] header = { 'H', 'S', 'Y', 1, 0, 0 };

    const string root        = "/usr/include/hopper";
    const string extHs       = ".hs";
    const string extHsy      = ".hsy";
    const string msgUsage    = "usage: hc [-r] [-g] name\n";
    const string msgNotFound = "cannot read ";
    const string msgNoSuch   = "no such file: ";
    const string msgMemory   = "out of memory\n";
    const string msgFiles    = "more than 32 files\n";
    const string msgPath     = "a path longer than 63 characters\n";
    const string msgNoWrite  = "cannot write ";

    Hopper()
    {
        TSX
        STX savedSP
        compile();
        if (NC)
        {
            LDA ZP.LastError
            if (Z)
            {
                LDA # BIOSInterface.Failed
                STA ZP.LastError
            }
        }
    }

    // An error has been printed: back to Hopper() with C clear
    stop()
    {
        LDA # BIOSInterface.Failed      // (hc has said why: the shell says nothing more)
        STA ZP.LastError
        LDX savedSP
        TXS
        CLC
    }

    // Prints the string at A (low), Y (high)
    text()
    {
        STA ZP.STRL
        STY ZP.STRH
        Print.String();
    }

    // An error that names nothing: the message at A, Y
    failWith()
    {
        ErrorFile.Start();
        text();
        stop();
    }

    compile()
    {
        arguments();
        allocate();
        Lexer.Init();
        // the program: the current folder and its name, made whole
        LDA #(normal % 256)
        STA ZP.IDXL
        LDA #(normal / 256)
        STA ZP.IDXH
        LDA #64
        File.DirName();
        if (NC) { pathTooLong(); }
        // path = folder + "/" + name, unless the name starts with '/'
        STZ path
        LDA srcName
        CMP #'/'
        if (NZ)
        {
            LDA #(normal % 256)
            LDY #(normal / 256)
            appendPath();
            LDA #(slash % 256)
            LDY #(slash / 256)
            appendPath();
        }
        LDA #(srcName % 256)
        LDY #(srcName / 256)
        appendPath();
        normalise();
        // its folder: the path to its last '/'
        LDY #0
        LDX #0
        loop
        {
            LDA normal, Y
            STA programDir, Y
            if (Z) { break; }
            CMP #'/'
            if (Z) { TYA TAX }
            INY
        }
        STZ programDir, X
        TXA
        if (Z) { LDA #'/' STA programDir STZ programDir+1 }   // the root
        // read it, and the units it uses; then each one's top level
        readFile();
        declarations();
        write();
        chain();
        SEC
    }

    const string chainHc2 = "@hc2 ";       // '@': a quiet line (Docs/Shell.md)

    // "@hc2 name": the name hsyName without its ".hsy" (srcName's buffer holds the line)
    chain()
    {
        LDX #0
        loop
        {
            LDA chainHc2, X
            if (Z) { break; }
            STA srcName, X
            INX
        }
        LDA runIt
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA optRun, Y
                if (Z) { break; }
                STA srcName, X
                INX
                INY
            }
        }
        LDA debugIt
        if (NZ)
        {
            LDY #0
            loop
            {
                LDA optDebug, Y
                if (Z) { break; }
                STA srcName, X
                INX
                INY
            }
        }
        LDY #0
        loop
        {
            LDA hsyName, Y
            STA srcName, X
            if (Z) { break; }
            INX
            INY
        }
        // without ".hsy"
        DEX
        DEX
        DEX
        DEX
        STZ srcName, X
        LDA #(srcName % 256)
        STA ZP.STRL
        LDA #(srcName / 256)
        STA ZP.STRH
        Args.Chain();
    }

    usage()
    {
        LDA #(msgUsage % 256)
        LDY #(msgUsage / 256)
        failWith();
    }

    const string slash = "/";

    const byte[] srcName = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // srcName: the argument, ".hs" added when its last part has no '.'; hsyName: it with ".hsy"
    // in place of its extension
    const byte[] runIt   = { 0 };           // 1: -r given (chained on)
    const byte[] debugIt = { 0 };           // 1: -g given (chained on)
    const string optRun   = "-r ";
    const string optDebug = "-g ";

    // A = the number of the name's argument after the options "-r" and "-g" (else the usage)
    arguments()
    {
        Args.Count();
        STA i
        LDX #1
        loop
        {
            TXA
            INC A
            CMP i
            if (C) { break; }       // X is the last: the name
            PHX
            TXA
            Args.GetArg();
            LDY #0
            LDA [ZP.STR], Y
            CMP #'-'
            if (NZ) { usage(); }
            LDY #2
            LDA [ZP.STR], Y
            if (NZ) { usage(); }
            DEY
            LDA [ZP.STR], Y
            CMP #'r'
            if (Z) { STA runIt }
            else
            {
                CMP #'g'
                if (NZ) { usage(); }
                STA debugIt
            }
            PLX
            INX
        }
        TXA
        CMP i
        if (C) { usage(); }         // no name
        Args.GetArg();
        LDX #0xFF                   // the last part's '.'
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA srcName, Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { TYA TAX }
            CMP #'/'
            if (Z) { LDX #0xFF }
            INY
            CPY #56
            if (Z) { pathTooLong(); }
        }
        CPX #0xFF
        if (Z)
        {
            STY i                   // the base ends here: ".hs" after it
            LDX #0
            loop
            {
                LDA extHs, X
                STA srcName, Y
                if (Z) { break; }
                INX
                INY
            }
            LDX i
        }
        // hsyName = srcName to X, then ".hsy"
        STX i
        LDY #0
        loop
        {
            CPY i
            if (Z) { break; }
            LDA srcName, Y
            STA hsyName, Y
            INY
        }
        LDX #0
        loop
        {
            LDA extHsy, X
            STA hsyName, Y
            if (Z) { break; }
            INX
            INY
        }
    }

    pathTooLong()
    {
        LDA #(msgPath % 256)
        LDY #(msgPath / 256)
        failWith();
    }

    outOfMemory()
    {
        LDA #(msgMemory % 256)
        LDY #(msgMemory / 256)
        failWith();
    }

    // the block hc works in: all the heap but 512 bytes; the names, the paths, then the tokens
    allocate()
    {
        Memory.Maximum();
        SEC
        LDA ZP.ACCL
        SBC #0
        STA ZP.ACCL
        LDA ZP.ACCH
        SBC #2
        STA ZP.ACCH
        if (NC) { outOfMemory(); }
        // at least the names, the paths and 4 KB
        CMP #((namesSize + poolSize + 4096) / 256)
        if (NC) { outOfMemory(); }
        LDA ZP.ACCL
        PHA
        LDA ZP.ACCH
        PHA
        Memory.AllocateRaw();
        PLA
        STA ZP.ACCH
        PLA
        STA ZP.ACCL
        if (NC) { outOfMemory(); }
        LDA ZP.IDXL
        STA blockL
        LDA ZP.IDXH
        STA blockH
        CLC
        LDA ZP.IDXL
        ADC ZP.ACCL
        STA blockEndL
        LDA ZP.IDXH
        ADC ZP.ACCH
        STA blockEndH
        LDA #(namesSize % 256)
        STA ZP.ACCL
        LDA #(namesSize / 256)
        STA ZP.ACCH
        Names.Init();
        CLC
        LDA blockL
        ADC #(namesSize % 256)
        STA poolL
        LDA blockH
        ADC #(namesSize / 256)
        STA poolH
        CLC
        LDA poolL
        ADC #(poolSize % 256)
        STA tokensL
        LDA poolH
        ADC #(poolSize / 256)
        STA tokensH
        STZ fileCount
    }

    // path += the string at A, Y (C clear if it would pass 127 characters)
    appendPath()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #0
        loop
        {
            LDA path, X
            if (Z) { break; }
            INX
        }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA path, X
            if (Z) { break; }
            INX
            INY
            CPX #127
            if (Z) { pathTooLong(); }
        }
    }

    // normal = path made whole: "." and empty parts gone, ".." taking the part before away
    normalise()
    {
        LDA #'/'
        STA normal
        LDX #1                      // where the next part goes in normal
        LDY #0                      // in path
        loop
        {
            // skip '/'s
            loop
            {
                LDA path, Y
                CMP #'/'
                if (NZ) { break; }
                INY
            }
            LDA path, Y
            if (Z) { break; }
            // the part: from Y to the next '/' or the end
            STY i
            loop
            {
                LDA path, Y
                if (Z) { break; }
                CMP #'/'
                if (Z) { break; }
                INY
            }
            STY j                   // its end
            // "."?
            SEC
            LDA j
            SBC i
            STA partLength
            CMP #1
            if (Z)
            {
                LDY i
                LDA path, Y
                CMP #'.'
                if (Z) { LDY j continue; }
            }
            LDA partLength
            CMP #2
            if (Z)
            {
                LDY i
                LDA path, Y
                CMP #'.'
                if (Z)
                {
                    INY
                    LDA path, Y
                    CMP #'.'
                    if (Z)
                    {
                        // "..": back to the '/' before the last part
                        loop
                        {
                            CPX #1
                            if (Z) { break; }
                            DEX
                            LDA normal-1, X
                            CMP #'/'
                            if (Z) { break; }
                        }
                        LDY j
                        continue;
                    }
                }
            }
            // copy the part and a '/'
            LDY i
            loop
            {
                CPY j
                if (Z) { break; }
                CPX #maxPath
                if (C) { pathTooLong(); }
                LDA path, Y
                STA normal, X
                INX
                INY
            }
            CPX #maxPath
            if (C) { pathTooLong(); }
            LDA #'/'
            STA normal, X
            INX
        }
        // no '/' at the end (but for the root)
        CPX #1
        if (NZ) { DEX }
        STZ normal, X
    }

    // ---- reading ----

    // The file in normal, unless it has been read: into the files, its tokens made, then each file
    // it uses read the same way.
    readFile()
    {
        // read already?
        LDX #0
        loop
        {
            CPX fileCount
            if (Z) { break; }
            LDA filePathL, X
            STA ZP.STRL
            LDA filePathH, X
            STA ZP.STRH
            sameAsNormal();
            if (C) { return; }
            INX
        }
        LDA fileCount
        CMP #maxFiles
        if (C)
        {
            LDA #(msgFiles % 256)
            LDY #(msgFiles / 256)
            failWith();
        }
        // its path into the pool
        LDX fileCount
        LDA poolL
        STA filePathL, X
        LDA poolH
        STA filePathH, X
        LDY #0
        loop
        {
            LDA normal, Y
            STA [pool], Y
            if (Z) { break; }
            INY
        }
        INY
        TYA
        CLC
        ADC poolL
        STA poolL
        if (C) { INC poolH }
        // (the pool has room: 32 paths of 64)
        LDA tokensL
        STA fileTokL, X
        LDA tokensH
        STA fileTokH, X
        STX current
        INC fileCount
        load();
        LDX current
        LDA tokensL
        STA Lexer.outL
        LDA tokensH
        STA Lexer.outH
        LDA srcL
        STA Lexer.posL
        STA Lexer.limitL
        LDA srcH
        STA Lexer.posH
        STA Lexer.limitH
        Lexer.Lex();
        if (NC) { lexError(); }
        LDX current
        LDA Lexer.outL
        STA tokensL
        STA fileEndL, X
        LDA Lexer.outH
        STA tokensH
        STA fileEndH, X
        // its uses, in order
        LDA fileTokL, X
        STA scanL
        LDA fileTokH, X
        STA scanH
        loop
        {
            nextUses();
            if (NC) { break; }
            // keep where this file's scan is, and which file it is
            LDA scanL
            PHA
            LDA scanH
            PHA
            LDA current
            PHA
            resolve();
            readFile();
            PLA
            STA current
            PLA
            STA scanH
            PLA
            STA scanL
        }
        // declared after the files it uses
        LDX declaredCount
        LDA current
        STA declareOrder, X
        INC declaredCount
    }

    // C set if the path at STR is normal's, letter case aside
    sameAsNormal()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            upper();
            STA i
            LDA normal, Y
            upper();
            CMP i
            if (NZ) { CLC return; }
            LDA normal, Y
            if (Z) { SEC return; }
            INY
        }
    }

    // A in upper case
    upper()
    {
        CMP #'a'
        if (C)
        {
            CMP #('z' + 1)
            if (NC) { AND #0xDF }
        }
    }

    // normal's text into the top of the block, a 0 after it: text
    load()
    {
        LDA #(normal % 256)
        STA ZP.STRL
        LDA #(normal / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Size();
        if (NC) { cannotRead(); }
        LDA ZP.TOP2
        ORA ZP.TOP3
        if (NZ) { outOfMemory(); }
        LDA ZP.TOP0
        STA sizeL
        LDA ZP.TOP1
        STA sizeH
        // text = blockEnd - size - 1, above the tokens by 512 at least
        SEC
        LDA blockEndL
        SBC sizeL
        STA srcL
        LDA blockEndH
        SBC sizeH
        STA srcH
        LDA srcL
        if (Z) { DEC srcH }
        DEC srcL
        SEC
        LDA srcL
        SBC tokensL
        LDA srcH
        SBC tokensH
        if (NC) { outOfMemory(); }
        CMP #2
        if (NC) { outOfMemory(); }
        LDA srcL
        STA ZP.IDXL
        LDA srcH
        STA ZP.IDXH
        LDA sizeL
        STA ZP.ACCL
        LDA sizeH
        STA ZP.ACCH
        LDA #(normal % 256)
        STA ZP.STRL
        LDA #(normal / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Load();
        if (NC) { cannotRead(); }
        // the 0 after it
        CLC
        LDA srcL
        ADC sizeL
        STA ptrL
        LDA srcH
        ADC sizeH
        STA ptrH
        LDA #0
        STA [ptr]
    }

    cannotRead()
    {
        ErrorFile.Start();
        LDA #(msgNotFound % 256)
        LDY #(msgNotFound / 256)
        text();
        LDA #(normal % 256)
        LDY #(normal / 256)
        text();
        Print.NewLine();
        stop();
    }

    // "path(line): message" for the lexer's error, then stop
    lexError()
    {
        ErrorFile.Start();
        LDA #(normal % 256)
        LDY #(normal / 256)
        text();
        LDA #'('
        Print.Char();
        LDA Lexer.LineL
        STA ZP.TOP0
        LDA Lexer.LineH
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Long.Print();
        LDA #')'
        Print.Char();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        LDA Lexer.ErrorL
        LDY Lexer.ErrorH
        text();
        Print.NewLine();
        stop();
    }

    // the next token at scan, past line marks: A, Y = scan before it
    tokenAt()
    {
        loop
        {
            LDA [scan]
            CMP #Tokens.TLine
            if (NZ) { return; }
            CLC
            LDA scanL
            ADC #2
            STA scanL
            if (C) { INC scanH }
        }
    }

    // scan on past the token there
    skipToken()
    {
        LDA [scan]
        LDX #1
        CMP #Tokens.TName
        if (Z) { LDX #3 }
        CMP #Tokens.TInteger
        if (Z) { LDX #5 }
        CMP #Tokens.TFloat
        if (Z) { LDX #5 }
        CMP #Tokens.TChar
        if (Z) { LDX #2 }
        CMP #Tokens.TString
        if (Z)
        {
            LDY #1
            LDA [scan], Y
            CLC
            ADC #2
            TAX
            if (C)
            {
                INC scanH
            }
        }
        TXA
        CLC
        ADC scanL
        STA scanL
        if (C) { INC scanH }
    }

    // scan on to the next "uses" and its string: C set with scan at the string token (and then
    // past it); C clear at the end of the file
    nextUses()
    {
        loop
        {
            tokenAt();
            LDA [scan]
            if (Z) { CLC return; }
            CMP #(Tokens.TKeyword + Tokens.KUses)
            if (Z)
            {
                skipToken();
                tokenAt();
                LDA [scan]
                CMP #Tokens.TString
                if (Z)
                {
                    // the string to path, scan past it
                    LDY #1
                    LDA [scan], Y
                    STA i                   // its length
                    LDX #0
                    loop
                    {
                        CPX i
                        if (Z) { break; }
                        INY
                        LDA [scan], Y
                        STA path, X
                        INX
                        CPX #maxPath
                        if (C) { pathTooLong(); }
                    }
                    STZ path, X
                    skipToken();
                    SEC
                    return;
                }
                continue;
            }
            skipToken();
        }
    }

    // path (a uses string) to the file it names, in normal: under the root when it starts with
    // '/', else beside the file using it, then beside the program; ".hs" added when its last
    // part has no '.'
    resolve()
    {
        // an extension?
        LDX #0
        LDY #0                      // not 0 when the last part has a '.' not at its end
        loop
        {
            LDA path, X
            if (Z) { break; }
            CMP #'/'
            if (Z) { LDY #0 }
            CMP #'.'
            if (Z)
            {
                LDA path+1, X
                if (NZ) { LDY #1 }
            }
            INX
        }
        CPY #0
        if (Z)
        {
            LDY #0
            loop
            {
                LDA extHs, Y
                STA path, X
                if (Z) { break; }
                INX
                INY
                CPX #maxPath
                if (C) { pathTooLong(); }
            }
        }
        // keep the use in the end of the scratch buffer (path is made from it again)
        LDX #0
        loop
        {
            LDA path, X
            STA use, X
            if (Z) { break; }
            INX
        }
        LDA use
        CMP #'/'
        if (Z)
        {
            // under the root, in lower case as Install /usr writes the library (the BIOS's names
            // are case-sensitive)
            LDX #0
            loop
            {
                LDA use, X
                if (Z) { break; }
                CMP #'A'
                if (C)
                {
                    CMP #('Z' + 1)
                    if (NC) { ORA #0x20 STA use, X }
                }
                INX
            }
            STZ path
            LDA #(root % 256)
            LDY #(root / 256)
            appendPath();
            LDA #(use % 256)
            LDY #(use / 256)
            appendPath();
            normalise();
            exists();
            if (C) { return; }
            noSuchFile();
        }
        // beside the file using it
        STZ path
        LDX current
        LDA filePathL, X
        LDY filePathH, X
        appendPath();
        // its folder: cut at the last '/'
        LDX #0
        LDY #0
        loop
        {
            LDA path, X
            if (Z) { break; }
            CMP #'/'
            if (Z) { TXA TAY }
            INX
        }
        LDA #0
        STA path+1, Y
        LDA #(use % 256)
        LDY #(use / 256)
        appendPath();
        normalise();
        exists();
        if (C) { return; }
        // beside the program
        STZ path
        LDA #(programDir % 256)
        LDY #(programDir / 256)
        appendPath();
        LDA #(slash % 256)
        LDY #(slash / 256)
        appendPath();
        LDA #(use % 256)
        LDY #(use / 256)
        appendPath();
        normalise();
        exists();
        if (C) { return; }
        noSuchFile();
    }

    const byte[] use = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                         0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };

    // C set if the file in normal exists
    exists()
    {
        LDA #(normal % 256)
        STA ZP.STRL
        LDA #(normal / 256)
        STA ZP.STRH
        LDA # File.FileType.Any
        File.Exists();
    }

    noSuchFile()
    {
        ErrorFile.Start();
        LDX current
        LDA filePathL, X
        LDY filePathH, X
        text();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        LDA #(msgNoSuch % 256)
        LDY #(msgNoSuch / 256)
        text();
        LDA #(use % 256)
        LDY #(use / 256)
        text();
        Print.NewLine();
        stop();
    }

    // ---- the declarations ----

    // each file's top level into its unit's tables, after the tokens
    declarations()
    {
        LDA tokensL
        STA Decls.outL
        LDA tokensH
        STA Decls.outH
        LDA blockEndL
        STA Decls.limitL
        LDA blockEndH
        STA Decls.limitH
        STZ i
        loop
        {
            LDX i
            CPX fileCount
            if (Z) { break; }
            STX current
            LDA Decls.outL
            STA declL, X
            LDA Decls.outH
            STA declH, X
            LDA fileTokL, X
            LDY fileTokH, X
            Decls.Read();
            if (NC) { declError(); }
            LDX i
            LDA Decls.UnitNameL
            STA unitNameL, X
            LDA Decls.UnitNameH
            STA unitNameH, X
            LDA Decls.isProgram
            STA unitKind, X
            LDA Decls.DeclsL
            STA declCountL, X
            LDA Decls.DeclsH
            STA declCountH, X
            LDA Decls.outL
            STA declEndL, X
            LDA Decls.outH
            STA declEndH, X
            INC i
        }
    }

    // "path(line): message" for Decls' error, then stop
    declError()
    {
        ErrorFile.Start();
        LDX current
        LDA filePathL, X
        LDY filePathH, X
        text();
        LDA #'('
        Print.Char();
        Decls.Line();
        Long.Print();
        LDA #')'
        Print.Char();
        LDA #':'
        Print.Char();
        LDA #' '
        Print.Char();
        LDA Decls.ErrorL
        LDY Decls.ErrorH
        text();
        Print.NewLine();
        stop();
    }

    // ---- writing name.hsy ----

    write()
    {
        LDA #(hsyName % 256)
        STA ZP.STRL
        LDA #(hsyName / 256)
        STA ZP.STRH
        File.StartSave();
        if (NC) { cannotWrite(); }
        LDA #(header % 256)
        LDY #(header / 256)
        LDX #4
        append();
        // the names: how many, then each
        LDA Names.CountL
        STA header
        LDA Names.CountH
        STA header+1
        LDA #(header % 256)
        LDY #(header / 256)
        LDX #2
        append();
        Names.First();
        LDA ZP.IDXL
        STA scanL
        LDA ZP.IDXH
        STA scanH
        LDA Names.CountL
        STA sizeL
        LDA Names.CountH
        STA sizeH
        loop
        {
            LDA sizeL
            ORA sizeH
            if (Z) { break; }
            // its length and letters, from the name + 2
            CLC
            LDA scanL
            ADC #2
            STA ptrL
            LDA scanH
            ADC #0
            STA ptrH
            LDA [ptr]
            TAX
            INX
            LDA ptrL
            LDY ptrH
            append();
            LDA scanL
            STA ZP.IDXL
            LDA scanH
            STA ZP.IDXH
            Names.Next();
            LDA ZP.IDXL
            STA scanL
            LDA ZP.IDXH
            STA scanH
            LDA sizeL
            if (Z) { DEC sizeH }
            DEC sizeL
        }
        // the files
        LDA fileCount
        STA header
        LDA #(header % 256)
        LDY #(header / 256)
        LDX #1
        append();
        STZ i
        loop
        {
            LDA i
            CMP fileCount
            if (Z) { break; }
            TAX
            // the path: its length, then it
            LDA filePathL, X
            STA ptrL
            LDA filePathH, X
            STA ptrH
            LDY #0
            loop
            {
                LDA [ptr], Y
                if (Z) { break; }
                INY
            }
            STY header
            LDA #(header % 256)
            LDY #(header / 256)
            LDX #1
            append();
            LDA header
            TAX
            LDA ptrL
            LDY ptrH
            append();
            // the tokens: their length, then them
            LDX i
            SEC
            LDA fileEndL, X
            SBC fileTokL, X
            STA header
            STA File.TransferLengthL
            LDA fileEndH, X
            SBC fileTokH, X
            STA header+1
            STA File.TransferLengthH
            PHA
            LDA header
            PHA
            LDA #(header % 256)
            LDY #(header / 256)
            LDX #2
            append();
            PLA
            STA File.TransferLengthL
            PLA
            STA File.TransferLengthH
            LDX i
            LDA fileTokL, X
            STA File.SectorSourceL
            LDA fileTokH, X
            STA File.SectorSourceH
            File.AppendStream();
            if (NC) { cannotWrite(); }
            INC i
        }
        // the units
        STZ i
        loop
        {
            LDX i
            CPX fileCount
            if (Z) { break; }
            LDA unitNameL, X
            STA header
            LDA unitNameH, X
            STA header+1
            LDA unitKind, X
            STA header+2
            LDA declCountL, X
            STA header+3
            LDA declCountH, X
            STA header+4
            LDA #(header % 256)
            LDY #(header / 256)
            LDX #5
            append();
            LDX i
            SEC
            LDA declEndL, X
            SBC declL, X
            STA header
            LDA declEndH, X
            SBC declH, X
            STA header+1
            LDA #(header % 256)
            LDY #(header / 256)
            LDX #2
            append();
            LDX i
            LDA header
            STA File.TransferLengthL
            LDA header+1
            STA File.TransferLengthH
            LDA declL, X
            STA File.SectorSourceL
            LDA declH, X
            STA File.SectorSourceH
            LDA File.TransferLengthL
            ORA File.TransferLengthH
            if (NZ)
            {
                File.AppendStream();
                if (NC) { cannotWrite(); }
            }
            INC i
        }
        // the order the units are declared in
        LDA #(declareOrder % 256)
        LDY #(declareOrder / 256)
        LDX fileCount
        append();
        LDA # File.Flags.Data
        File.EndSave();
        if (NC) { cannotWrite(); }
    }

    // X bytes (1-255) at A, Y onto the file being saved
    append()
    {
        STA File.SectorSourceL
        STY File.SectorSourceH
        STX File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        if (NC) { cannotWrite(); }
    }

    cannotWrite()
    {
        ErrorFile.Start();
        LDA #(msgNoWrite % 256)
        LDY #(msgNoWrite / 256)
        text();
        LDA #(hsyName % 256)
        LDY #(hsyName / 256)
        text();
        Print.NewLine();
        stop();
    }
}

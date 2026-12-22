unit Source
{
    friend Asm, Mku, Driver, Writer, AZ, Names, Store, OpTable, Source, Decls, Expr, Gen, Opt;

    // Reads the program and every unit it uses into the token store, a line at a time, doing
    // conditional assembly (#define, #undef, #ifdef, #ifndef, #if, #else, #endif, #error) as
    // the IDE's Preprocessor does. A unit is read at its 'uses' line (one file can be open at a
    // time: the including file is closed, the unit read, then the file opened again and read
    // up to where it was), so a #define before the 'uses' is seen inside the unit.

    const string msgNotFound = "file not found: ";
    const string msgOr       = " or ";
    const string msgTooMany  = "too many files\n";
    const string msgEndif    = "#endif expected\n";
    const string msgBadIf    = "bad #if\n";
    const string asmExt      = ".asm";

#ifndef MKU
    overlay 1;
#endif
    // Reads the program: AZ.argPath = its path (relative to the current folder or from /).
    // Out: C set when every file is in the token store.
    ReadProgram()
    {
        STZ AZ.fDepth
        STZ AZ.fBody
        STZ AZ.fDrop
        STZ AZ.fParen
        STZ AZ.nFiles
        STZ AZ.inComment
        STZ AZ.condSP
        LDA #1
        STA AZ.active
        // pathBuf = the full path: the current folder, '/', the argument (unless it starts with '/')
        STZ AZ.t0                            // length so far
        LDA [AZ.argPath]
        CMP #'/'
        if (NZ)
        {
            LDA #(AZ.pathBuf % 256)
            STA ZP.IDXL
            LDA #(AZ.pathBuf / 256)
            STA ZP.IDXH
            LDA #120
            File.DirName();
            pathLen();
            LDA #'/'
            STA AZ.pathBuf, X
            INX
            STX AZ.t0
        }
        LDA AZ.argPathL
        STA AZ.pL
        LDA AZ.argPathH
        STA AZ.pH
        LDX AZ.t0
        AppendPath();
        addExtension();
        normalise();
        processFile();
        LDA # Store.Tk.Eof
        Store.Put();
        SEC
    }

    // pathBuf ends in ".asm" (any case), or gets it.
    addExtension()
    {
        endsAsm();
        if (C) { return; }
        LDY #0
        loop
        {
            LDA asmExt, Y
            STA AZ.pathBuf, X
            if (Z) { break; }
            INX
            INY
        }
    }

#ifndef MKU
    overlay 0;
#endif
    // Out: X = the length of the path in pathBuf.
    pathLen()
    {
        LDX #0
        loop
        {
            LDA AZ.pathBuf, X
            if (Z) { break; }
            INX
        }
    }

    // Out: C set if pathBuf ends in ".asm" (any case); X = its length.
    endsAsm()
    {
        pathLen();
        STX AZ.t3
        CPX #4
        if (NC) { return; }
        LDY #3
        loop
        {
            DEX
            LDA AZ.pathBuf, X
            ORA #0x20
            CMP asmExt, Y
            if (NZ) { CLC break; }
            DEY
            if (MI) { SEC break; }
        }
        LDX AZ.t3
    }

    // AZ.p = a path: appends it to pathBuf from X (to 126 characters at most).
    AppendPath()
    {
        LDY #0
        loop
        {
            LDA [AZ.p], Y
            STA AZ.pathBuf, X
            if (Z) { return; }
            INX
            INY
            CPX #126
            if (Z) { STZ AZ.pathBuf, X return; }
        }
    }

    // pathBuf is copied to pathBuf2.
    CopyPath()
    {
        LDX #0
        loop
        {
            LDA AZ.pathBuf, X
            STA AZ.pathBuf2, X
            if (Z) { break; }
            INX
        }
    }

    // pathBuf without ".asm" if it ends in it.
    DropExtension()
    {
        endsAsm();
        if (C) { stripExtension(); }
    }

#ifndef MKU
    overlay 1;
#endif
    // A = a character: Out: A, a capital letter in lower case.
    lower()
    {
        CMP #'A'
        if (C)
        {
            CMP #('Z' + 1)
            if (NC) { ORA #0x20 }
        }
    }

    // pathBuf (from '/') without "." and ".." parts or doubled '/'.
    normalise()
    {
        LDX #0                               // read
        LDY #0                               // write
        loop
        {
            LDA AZ.pathBuf, X
            if (Z) { break; }
            CMP #'/'
            if (NZ)
            {
                STA AZ.pathBuf, Y
                INX
                INY
                continue;
            }
            // a '/': look at the part after it
            LDA AZ.pathBuf+1, X
            CMP #'/'
            if (Z) { INX continue; }          // "//"
            CMP #'.'
            if (Z)
            {
                LDA AZ.pathBuf+2, X
                if (Z) { INX INX continue; }  // "/." at the end
                CMP #'/'
                if (Z) { INX INX continue; }  // "/./"
                CMP #'.'
                if (Z)
                {
                    LDA AZ.pathBuf+3, X
                    if (Z) { up(); INX INX INX continue; }
                    CMP #'/'
                    if (Z) { up(); INX INX INX continue; }
                }
            }
            LDA #'/'
            STA AZ.pathBuf, Y
            INX
            INY
        }
        CPY #0
        if (Z) { LDA #'/' STA AZ.pathBuf INY }
        LDA #0
        STA AZ.pathBuf, Y
    }

    // ".." while normalising: Y back to the '/' before the last part written
    up()
    {
        loop
        {
            CPY #0
            if (Z) { return; }
            DEY
            LDA AZ.pathBuf, Y
            CMP #'/'
            if (Z) { return; }
        }
    }

    // Reads the file whose full path is in pathBuf (once: a file read before is skipped),
    // with every unit it uses, into the token store as File i ... Eof. A unit that is not where
    // its path leads is looked for in /usr/include by the path's last two parts, in lower case
    // (uses "../Applets/System/Print" finds /usr/include/system/print.asm).
    processFile()
    {
        CopyPath();
        openAny();
        if (NC)
        {
            includePath();
            openAny();
            if (NC)
            {
                // "file not found: <path> or <the /usr/include path>"
                ErrorFile.Start();
                LDA #(msgNotFound % 256)
                LDY #(msgNotFound / 256)
                Driver.PrintAY();
                LDA #(AZ.pathBuf2 % 256)
                LDY #(AZ.pathBuf2 / 256)
                Driver.PrintAY();
                LDA #(msgOr % 256)
                LDY #(msgOr / 256)
                Driver.PrintAY();
                includePath();
                LDA #(AZ.pathBuf % 256)
                LDY #(AZ.pathBuf / 256)
                Driver.PrintAY();
                Print.NewLine();
                STZ ZP.LastError              // said already: not again by the shell
                Driver.Stop();
            }
        }
        STZ ZP.LastError                     // a name tried before the one found sets it
        pathName();                          // its name entry: the path that opened
#ifdef MKU
        Writer.Opened();                     // who uses it, and is it the unit mku builds?
#endif
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #0x02
        if (NZ) { return; }                  // read already
        LDA [AZ.name], Y
        ORA #0x02
        STA [AZ.name], Y
        LDX AZ.nFiles
        CPX #32
        if (Z)
        {
            LDA #(msgTooMany % 256)
            LDY #(msgTooMany / 256)
            Driver.FailAY();
        }
        LDA AZ.nameL
        STA AZ.fileLo, X
        LDA AZ.nameH
        STA AZ.fileHi, X
        INC AZ.nFiles
        STX AZ.file
#ifdef MKU
        LDA Writer.targetFile                // the unit mku builds is read from its source
        CMP AZ.file
        if (NZ)
        {
            image();
            if (C) { return; }
        }
#else
        image();                             // its image instead?
        if (C) { return; }
#endif
        STZ AZ.lineH
        LDA #1
        STA AZ.lineL
        STZ AZ.pendNL
        LDA # Store.Tk.File
        Store.Put();
        LDA AZ.file
        Store.Put();
        LDA AZ.condSP
        PHA                                  // its #if levels must all be closed at its end
        loop
        {
            LDA AZ.fMode
            CMP #3
            if (Z) { lineStart(); }           // big: where each line starts, for a body's
            readLine();
            if (NC) { break; }
            processLine();
            // the end of the line
            INC AZ.pendNL
            INC AZ.lineL
            if (Z) { INC AZ.lineH }
        }
        PLA
        CMP AZ.condSP
        if (NZ)
        {
            LDA #(msgEndif % 256)
            LDY #(msgEndif / 256)
            Driver.FailAY();
        }
        LDA # Store.Tk.Eof
        Store.Put();
    }

    // Out: AZ.name = the name entry of the path in pathBuf (made if new).
    pathName()
    {
        LDX #0
        loop
        {
            LDA AZ.pathBuf, X
            if (Z) { break; }
            INX
        }
        STX AZ.len
        LDA #(AZ.pathBuf % 256)
        STA AZ.qL
        LDA #(AZ.pathBuf / 256)
        STA AZ.qH
        Names.Intern();
    }

    // pathBuf's last part in lower case
    lowerLast()
    {
        pathLen();
        loop
        {
            DEX
            if (MI) { return; }
            LDA AZ.pathBuf, X
            CMP #'/'
            if (Z) { return; }
            lower();
            STA AZ.pathBuf, X
        }
    }

    const string includeRoot = "/usr/include/";

    // pathBuf = /usr/include/ and the last two parts of pathBuf2, in lower case
    includePath()
    {
        // X = the start of the second-last part
        LDX #0
        loop
        {
            LDA AZ.pathBuf2, X
            if (Z) { break; }
            INX
        }
        LDY #2                               // two '/' back
        loop
        {
            DEX
            if (MI) { LDX #0 break; }
            LDA AZ.pathBuf2, X
            CMP #'/'
            if (Z)
            {
                DEY
                if (Z) { INX break; }
            }
        }
        STX AZ.t0
        LDY #0
        loop
        {
            LDA includeRoot, Y
            if (Z) { break; }
            STA AZ.pathBuf, Y
            INY
        }
        LDX AZ.t0
        loop
        {
            LDA AZ.pathBuf2, X
            lower();
            STA AZ.pathBuf, Y
            CMP #0
            if (Z) { break; }
            INX
            INY
        }
    }

    // Opens the file named in pathBuf, which ends in ".asm": as it is, then without ".asm" (a
    // card name has at most 15 characters: "BIOSInterface" for BIOSInterface.asm), then with
    // its last part in lower case (sources write "Buffer" for buffer.asm), then both.
    // Out: C set if one is there.
    openAny()
    {
        open();
        if (C) { return; }
        stripExtension();
        open();
        if (C) { return; }
        addExtension();
        lowerLast();
        open();
        if (C) { return; }
        stripExtension();
        open();
    }

#ifndef MKU
    overlay 0;
#endif
    // pathBuf without its last 4 characters (".asm")
    stripExtension()
    {
        pathLen();
        CPX #5
        if (NC) { return; }
        STZ AZ.pathBuf-4, X
    }

#ifndef MKU
    overlay 1;
#endif
    // Opens pathBuf for reading. Out: C set if it is there.
    open()
    {
        LDA #(AZ.pathBuf % 256)
        LDY #(AZ.pathBuf / 256)
        openAY();
    }

    // A, Y = a path: opens it for reading. Out: C set if it is there.
    openAY()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDA # File.FileType.Any
        File.StartLoad();
        LDA #1
        STA AZ.rdEmpty
        STZ AZ.rdChunksL
        STZ AZ.rdChunksH
        STZ bgSeek                           // (read in order)
    }

#ifndef MKU
    overlay 0;
#endif
    // Reads the file's next chunk into FileDataBuffer. Out: C clear at the end of the file.
    nextChunk()
    {
        LDA bgSeek
        if (NZ) { filePath(); LDA #1 }       // (a unit's path may be in pathBuf)
        ORA bgReading
        if (NZ)
        {
            readBack();
            if (NC) { return; }
        }
        else
        {
            File.NextStream();
            if (NC) { return; }
        }
        LDA File.TransferLengthL
        ORA File.TransferLengthH
        if (Z) { CLC return; }
        LDA File.TransferLengthL
        STA AZ.rdEnd                         // 0 for 256
        STZ AZ.rdPos
        STZ AZ.rdEmpty
        INC AZ.rdChunksL
        if (Z) { INC AZ.rdChunksH }
        SEC
    }

    // Big: chunk rdChunks of pathBuf's file into FileDataBuffer, from readBuf, which is filled
    // 1.5 KB at a time by FileReadAt (each one walks the file's chain from its start: fewer, larger
    // reads). Out: C clear at its end; TransferLength = the bytes, as NextStream leaves it.
    readBack()
    {
        // in readBuf? chunk - rbFirst below its chunks
        SEC
        LDA AZ.rdChunksL
        SBC rbFirst
        TAX
        LDA AZ.rdChunksH
        SBC rbFirst+1
        if (NZ) { LDX # rbChunks }                   // (far: not in it)
        if (NC) { LDX # rbChunks }                   // (before it)
        CPX # rbChunks
        if (C) { LDX # rbChunks }
        TXA
        CMP rbBytes+1                        // whole chunks held (rbChunks at most), and a part
        if (NC) { fromBuffer(); return; }
        if (Z)
        {
            LDA rbBytes
            if (NZ) { fromBuffer(); return; }
        }
        LDA #(AZ.pathBuf % 256)
        STA ZP.STRL
        LDA #(AZ.pathBuf / 256)
        STA ZP.STRH
        STZ ZP.TOP0
        LDA AZ.rdChunksL
        STA ZP.TOP1
        STA rbFirst
        LDA AZ.rdChunksH
        STA ZP.TOP2
        STA rbFirst+1
        LDA #(readBuf % 256)
        STA ZP.IDXL
        LDA #(readBuf / 256)
        STA ZP.IDXH
        STZ ZP.ACCL
        LDA # rbChunks
        STA ZP.ACCH
        LDA # File.FileType.Any
        File.ReadAt();
        if (NC) { return; }
        LDA ZP.ACCL
        STA rbBytes
        LDA ZP.ACCH
        STA rbBytes+1
        ORA rbBytes
        if (Z) { CLC return; }               // past the end
        LDX #0
        fromBuffer();
    }

    // X = the chunk's place in readBuf: it into FileDataBuffer, TransferLength = its bytes
    fromBuffer()
    {
        TXA
        CLC
        ADC #(readBuf / 256)
        STA AZ.pH
        STZ AZ.pL
        LDY #0
        loop
        {
            LDA [AZ.p], Y
            STA File.FileDataBuffer, Y
            INY
            if (Z) { break; }
        }
        STZ File.TransferLengthH
        CPX rbBytes+1
        if (NC)
        {
            STZ File.TransferLengthL         // a whole chunk: 256
            INC File.TransferLengthH
            SEC
            return;
        }
        LDA rbBytes                          // the last, a part (0: none, the end)
        STA File.TransferLengthL
        CMP #1
    }

    // Reads a line into lineBuf (no CR or LF). Out: C clear at the end of the file.
    // What tokenising would only skip is not kept: the spaces and tabs the line starts with, and
    // a line that is a // comment (outside /* */), which reads as empty. Each has its own tight
    // loop; the characters that are kept are copied with one test for CR, LF and the length.
    readLine()
    {
        STZ AZ.lineLen
        STZ AZ.rdSkip
refill:
        LDA AZ.rdEmpty
        if (NZ)
        {
            nextChunk();
            if (NC)
            {
                LDA AZ.lineLen
                if (NZ) { SEC }
                return;
            }
        }
        LDY AZ.rdPos
        LDX AZ.lineLen
        LDA AZ.rdSkip
        BNE skipRest
        CPX #0
        BNE chars
lead:                                        // the spaces and tabs the line starts with
        LDA File.FileDataBuffer, Y
        CMP #' '
        BEQ leadNext
        CMP #0x09
        BNE leadEnd
leadNext:
        INY
        CPY AZ.rdEnd
        BNE lead
        BRA chunkDone
leadEnd:
        CMP #'/'
        BNE chars
        TYA                                  // "//" (both in this chunk) outside /* */
        INC A
        CMP AZ.rdEnd
        BEQ chars
        LDA File.FileDataBuffer+1, Y
        CMP #'/'
        BNE chars
        LDA AZ.inComment
        BNE chars
        INC AZ.rdSkip
skipRest:                                    // a // line: up to its LF (X = 0)
        LDA File.FileDataBuffer, Y
        INY
        CMP #0x0A
        BEQ lineEnd
        CPY AZ.rdEnd
        BNE skipRest
        BRA chunkDone
chars:
        LDA File.FileDataBuffer, Y
        INY
        CMP #0x0E
        BCC control
store:
        STA AZ.lineBuf, X
        INX
        BEQ tooLong
charNext:
        CPY AZ.rdEnd
        BNE chars
chunkDone:
        STX AZ.lineLen
        LDA #1
        STA AZ.rdEmpty
        JMP refill
tooLong:                                     // 255 kept: the rest goes over the last one
        LDX #255
        BRA charNext
control:
        CMP #0x0A
        BEQ lineEnd
        CMP #0x0D
        BNE store
        BRA charNext
lineEnd:
        STX AZ.lineLen
        STY AZ.rdPos
        CPY AZ.rdEnd
        if (Z) { LDA #1 STA AZ.rdEmpty }
        SEC
    }

    // ---- one line ----

    processLine()
    {
        LDX AZ.lineLen
        LDA #0
        STA AZ.lineBuf, X                    // a 0 after the line ends every scan
        LDA AZ.inComment
        if (Z)
        {
            STZ AZ.linePos
            skipSpaces();
            CMP #'#'
            if (Z)
            {
                directive();
                if (C)
                {
                    commentScan();
                    return;
                }
                STZ AZ.linePos               // not one: the line from its start
            }
        }
        LDA AZ.active
        if (Z)
        {
            commentScan();
            return;
        }
        LDA AZ.inComment
        if (Z)
        {
            // past the spaces at its start (skipped above) unless that was a directive's line
            LDA AZ.linePos
            PHA
#ifdef MKU
            usesLine();
#else
            LDA bgReading
            CMP #1                           // (a body read back: no uses line, and overlay 1 is gone)
            if (NC) { usesLine(); } else { CLC }
#endif
            PLA
            if (C) { return; }
            STA AZ.linePos
            tokeniseLine();
            return;
        }
        STZ AZ.linePos
        tokeniseLine();
    }

    // Out: X = linePos, past the spaces; A = the character there.
    skipSpaces()
    {
        LDX AZ.linePos
        loop
        {
            LDA AZ.lineBuf, X
            if (Z) { break; }
            CMP #0x21
            if (C) { break; }
            INX
        }
        STX AZ.linePos
    }

    // AZ.inComment after the line, for a line that is not tokenised
    commentScan()
    {
        LDX #0
        STZ AZ.t1                            // in a string
        loop
        {
            LDA AZ.lineBuf, X
            if (Z) { return; }
            LDY AZ.inComment
            if (NZ)
            {
                CMP #'*'
                if (Z)
                {
                    LDA AZ.lineBuf+1, X
                    CMP #'/'
                    if (Z) { STZ AZ.inComment INX }
                }
                INX
                continue;
            }
            CMP #'"'
            if (Z)
            {
                LDA AZ.t1
                EOR #1
                STA AZ.t1
                INX
                continue;
            }
            LDY AZ.t1
            if (Z)
            {
                CMP #'/'
                if (Z)
                {
                    LDA AZ.lineBuf+1, X
                    CMP #'/'
                    if (Z) { return; }
                    CMP #'*'
                    if (Z) { LDA #1 STA AZ.inComment INX }
                }
            }
            INX
        }
    }

    // Reads a word (letters, digits, '_') at linePos into a name entry. Out: C set and
    // AZ.name, or C clear if there is no word there.
    word()
    {
        skipSpaces();
        STX AZ.t0
        loop
        {
            // a letter, digit or '_'
            LDA AZ.lineBuf, X
            CMP #'a'
            if (C)
            {
                CMP #('z' + 1)
                if (C) { break; }
            }
            else
            {
                CMP #'A'
                if (C)
                {
                    CMP #('Z' + 1)
                    if (C)
                    {
                        CMP #'_'
                        if (NZ) { break; }
                    }
                }
                else
                {
                    CMP #'0'
                    if (NC) { break; }
                    CMP #('9' + 1)
                    if (C) { break; }
                }
            }
            INX
        }
        STX AZ.linePos
        TXA
        SEC
        SBC AZ.t0
        if (Z) { CLC return; }
        STA AZ.len
        CLC
        LDA AZ.t0
        ADC #(AZ.lineBuf % 256)
        STA AZ.qL
        LDA #(AZ.lineBuf / 256)
        ADC #0
        STA AZ.qH
        Names.Intern();
        SEC
    }

    // A = a character. Out: C set for a letter, digit or '_'.
    isWordChar()
    {
        CMP #'_'
        if (Z) { SEC return; }
        isLetter();
        if (C) { return; }
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (C) { CLC return; }
        SEC
    }

    // A = a character. Out: C set for a letter.
    isLetter()
    {
        CMP #'A'
        if (NC) { return; }
        CMP #('Z' + 1)
        if (NC) { SEC return; }
        CMP #'a'
        if (NC) { return; }
        CMP #('z' + 1)
        if (NC) { SEC return; }
        CLC
    }

    // A directive at linePos ('#'). Out: C set if the line was one (nothing more to do with it).
    directive()
    {
        INC AZ.linePos
        word();
        if (NC) { CLC return; }
        LDA # Names.Kw.Define
        Names.Is();
        if (Z) { LDA #1 setDefined(); return; }
        LDA # Names.Kw.Undef
        Names.Is();
        if (Z) { LDA #0 setDefined(); return; }
        LDA # Names.Kw.Ifdef
        Names.Is();
        if (Z)
        {
            defined();
            pushIf();
            return;
        }
        LDA # Names.Kw.Ifndef
        Names.Is();
        if (Z)
        {
            defined();
            EOR #1
            pushIf();
            return;
        }
        LDA # Names.Kw.If
        Names.Is();
        if (Z)
        {
            orExpr();
            pushIf();
            return;
        }
        // (from here, inside each 'if (Z)', C is still set by Names.Is's equal compare: the
        // instructions there do not change it)
        LDA # Names.Kw.Else
        Names.Is();
        if (Z)
        {
            LDX AZ.condSP
            if (Z) { return; }
            LDA AZ.condStack-1, X
            // active = parent && !taken; taken = true
            STA AZ.t0
            LDA #0
            STA AZ.active
            LDA AZ.t0
            AND #0x04
            if (NZ)
            {
                LDA AZ.t0
                AND #0x02
                if (Z) { LDA #1 STA AZ.active }
            }
            LDA AZ.t0
            AND #0x04
            ORA #0x02
            ORA AZ.active
            STA AZ.condStack-1, X
            return;
        }
        LDA # Names.Kw.Endif
        Names.Is();
        if (Z)
        {
            LDX AZ.condSP
            if (Z) { return; }
            DEC AZ.condSP
            LDA AZ.condStack-1, X
            AND #0x04
            if (NZ) { LDA #1 }
            STA AZ.active
            return;
        }
        LDA # Names.Kw.Error
        Names.Is();
        if (Z)
        {
            LDA AZ.active
            if (NZ)
            {
                // the message, without its quotes
                skipSpaces();
                CMP #'"'
                if (Z) { INX }
                loop
                {
                    LDA AZ.lineBuf, X
                    if (Z) { break; }
                    CMP #'"'
                    if (Z) { break; }
                    PHX
                    Print.Char();
                    PLX
                    INX
                }
                Print.NewLine();
                Driver.Stop();
            }
            return;
        }
        SEC                                  // another directive: the line is dropped
    }

    // A = 1 (#define) or 0 (#undef): the next word's #define'd flag, when the #if branch is on.
    // Out: C set.
    setDefined()
    {
        STA AZ.t1
        LDA AZ.active
        if (NZ)
        {
            word();
            if (C)
            {
                LDY # Names.oFlags
                LDA [AZ.name], Y
                AND #0xFE
                ORA AZ.t1
                STA [AZ.name], Y
#ifdef MKU
                Writer.Defined();
#endif
            }
        }
        SEC
    }

    // A = the condition (0 or 1): opens an #if level. Out: C set.
    pushIf()
    {
        STA AZ.t0                            // taken = the condition
        AND AZ.active                        // active = parent && condition
        STA AZ.t1
        LDA AZ.active
        if (NZ) { LDA #0x04 }
        ORA AZ.t1
        LDX AZ.t0
        if (NZ) { ORA #0x02 }
        LDX AZ.condSP
        STA AZ.condStack, X
        INC AZ.condSP
        LDA AZ.t1
        STA AZ.active
        SEC                                  // (for directive)
    }

    // The word at linePos: Out: A = 1 if it is #define'd, else 0.
    defined()
    {
        word();
        if (NC) { LDA #0 return; }
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
#ifdef MKU
        Writer.Tested();                     // A kept
#endif
    }

    // ---- #if expressions: Out: A = 0 or 1 ----

    orExpr()
    {
        andExpr();
        loop
        {
            PHA
            skipSpaces();
            CMP #'|'
            if (NZ) { PLA return; }
            LDA AZ.lineBuf+1, X
            CMP #'|'
            if (NZ) { PLA return; }
            INC AZ.linePos
            INC AZ.linePos
            andExpr();
            STA AZ.t2
            PLA
            ORA AZ.t2
        }
    }

    andExpr()
    {
        unaryExpr();
        loop
        {
            PHA
            skipSpaces();
            CMP #'&'
            if (NZ) { PLA return; }
            LDA AZ.lineBuf+1, X
            CMP #'&'
            if (NZ) { PLA return; }
            INC AZ.linePos
            INC AZ.linePos
            unaryExpr();
            STA AZ.t2
            PLA
            AND AZ.t2
        }
    }

    unaryExpr()
    {
        skipSpaces();
        CMP #'!'
        if (Z)
        {
            INC AZ.linePos
            unaryExpr();
            EOR #1
            return;
        }
        CMP #'('
        if (Z)
        {
            INC AZ.linePos
            orExpr();
            closeIf();
            return;
        }
        word();
        if (NC) { badIf(); }
        LDA # Names.Kw.Defined
        Names.Is();
        if (Z)
        {
            skipSpaces();
            CMP #'('
            if (NZ) { badIf(); }
            INC AZ.linePos
            defined();
            closeIf();
            return;
        }
        LDA # Names.Kw.True
        Names.Is();
        if (Z) { LDA #1 return; }
        LDA # Names.Kw.False
        Names.Is();
        if (Z) { LDA #0 return; }
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND #1
#ifdef MKU
        Writer.Tested();                     // A kept
#endif
    }

    // A = a value: a ')' must follow (else bad #if); A is kept.
    closeIf()
    {
        PHA
        skipSpaces();
        CMP #')'
        if (NZ) { badIf(); }
        INC AZ.linePos
        PLA
    }

    badIf()
    {
        LDA #(msgBadIf % 256)
        LDY #(msgBadIf / 256)
        Driver.FailAY();
    }

#ifndef MKU
    overlay 1;
#endif
    // 'uses "path"' at the start of the line: reads that unit now. Out: C set if it was one.
    usesLine()
    {
        // only a line that starts with 'u' is looked at further
        skipSpaces();
        CMP #'u'
        if (NZ) { CLC return; }
        word();
        if (NC) { CLC return; }
        LDA # Names.Kw.Uses
        Names.Is();
        if (NZ) { CLC return; }
        skipSpaces();
        CMP #'"'
        if (NZ) { CLC return; }
        INX
        TXA
        TAY
#ifdef MKU
        Writer.UsesLine();                   // the unit mku builds: its uses, in order (Y kept)
#endif
        unitPath();
        // this file's state, kept while the unit is read: AZ.line to AZ.inComment (file, rdEnd,
        // rdEmpty, rdPos, rdChunks; the others between are as they were), and fDepth
        LDX #0
        loop
        {
            LDA AZ.line, X
            PHA
            INX
            CPX #(AZ.inComment - AZ.line + 1)
            if (Z) { break; }
        }
        STZ AZ.inComment
        LDA AZ.fDepth
        PHA
        STZ AZ.fDepth
        processFile();
        PLA
        STA AZ.fDepth
        STZ AZ.fParen
        LDX #(AZ.inComment - AZ.line)
        loop
        {
            PLA
            STA AZ.line, X
            DEX
            if (MI) { break; }
        }
        LDA AZ.rdChunksL                     // where it was
        STA AZ.t0
        LDA AZ.rdChunksH
        STA AZ.t1
        LDA AZ.rdPos
        PHA
        LDA AZ.rdEmpty
        PHA
        // back in this file: Resume file line
        STZ AZ.pendNL
        LDA # Store.Tk.Resume
        Store.Put();
        LDA AZ.file
        Store.Put();
        LDA AZ.lineL
        Store.Put();
        LDA AZ.lineH
        Store.Put();
        filePath();
        LDA AZ.fMode
        CMP #3
        if (Z)
        {
            // big: the rest of it with FileReadAt (readBack), from the chunk it was in
            LDX AZ.file
            rbFileX();
            LDA #1
            STA bgSeek
            LDA AZ.rdChunksL                 // (at least 1: this line was read)
            if (Z) { DEC AZ.rdChunksH }
            DEC AZ.rdChunksL
        }
        else
        {
            openAny();                       // again, and read up to it
            STZ ZP.LastError
        }
        // its chunks up to the one it was in
        loop
        {
            LDA AZ.rdChunksL
            CMP AZ.t0
            if (Z)
            {
                LDA AZ.rdChunksH
                CMP AZ.t1
                if (Z) { break; }
            }
            nextChunk();
            if (NC) { break; }
        }
        // then the position in that one
        PLA
        STA AZ.rdEmpty
        PLA
        STA AZ.rdPos
        SEC
    }

#ifndef MKU
    overlay 0;
#endif
    // pathBuf = the path of file AZ.file. Out: X = its length.
    filePath()
    {
        LDX AZ.file
        LDA AZ.fileLo, X
        STA AZ.pL
        LDA AZ.fileHi, X
        STA AZ.pH
        LDY # Names.oLen
        LDA [AZ.p], Y
        CLC
        ADC # Names.oChars
        STA AZ.len                           // Y at its end
        LDX #0
        LDY # Names.oChars
        loop
        {
            CPY AZ.len
            if (Z) { break; }
            LDA [AZ.p], Y
            STA AZ.pathBuf, X
            INX
            INY
        }
        STZ AZ.pathBuf, X
    }

    // ---- keeping only what is reached (Docs/Asm.md, "Memory") ----
    //
    // Pass 1 (AZ.fMode 1) keeps a method body's braces and the names in it that may refer to
    // something (not mnemonics, not statement keywords); Decls.Reach then marks the names
    // reached from Hopper(). Pass 2 (fMode 2) keeps the bodies of methods whose name is reached,
    // and only the braces of the others. A body is a '{' in a unit after a method's ')' (and
    // 'inline' or 'noopt'). Lines inside a body that is cut are counted on (flushLines).

    // Tokenises lineBuf from linePos, then keeps what the read keeps.
    tokeniseLine()
    {
        LDA AZ.fMode
        if (Z) { tokenise(); return; }        // one pass: all of it
        LDA bgReading
        if (NZ) { tokenise(); return; }       // big: a body read back, all of it
        LDA AZ.tokWL
        STA AZ.tokL
        LDA AZ.tokWH
        STA AZ.tokH
        bigMark();
        tokenise();
        LDA AZ.tokL                          // AZ.q writes what is kept
        STA AZ.qL
        LDA AZ.tokH
        STA AZ.qH
        loop
        {
            LDA AZ.tokL
            CMP AZ.tokWL
            LDA AZ.tokH
            SBC AZ.tokWH
            if (C) { break; }                // all looked at
            Store.Size();
            STA AZ.t3
            keep();
            if (C)
            {
                LDY #0                       // down to AZ.q (it may be where it is)
                loop
                {
                    LDA [AZ.tok], Y
                    STA [AZ.q], Y
                    INY
                    CPY AZ.t3
                    if (Z) { break; }
                }
                CLC
                LDA AZ.qL
                ADC AZ.t3
                STA AZ.qL
                if (C) { INC AZ.qH }
            }
            LDA AZ.t3
            Store.addTok();
            LDA bgInject
            if (NZ) { inject(); }
        }
        LDA AZ.qL
        STA AZ.tokWL
        LDA AZ.qH
        STA AZ.tokWH
        bigRelease();
    }

    // ---- big (AZ.fMode 3; Docs/Asm.md, "Memory") ----
    //
    // No method's body (but an inline method's) is kept: after its '{' a Body token says where
    // the line with the '{' starts in its file (Tk.Body: its place, chunk and inComment).
    // When Gen compiles the method, BodyBack reads those lines back with FileReadAt (no file is
    // being written then: Driver keeps the program in temporary files, Big), tokenises them after
    // the token store, and Gen reads the body there.

    const uint bgLine     = 0xDFC0;          // the line being read starts here in its file (3)
    const uint bgInject   = 0xDFC3;          // not 0: a Body token follows the '{' just kept
    const uint bgInline   = 0xDFC4;          // not 0: the method being declared is inline
    const uint bgStoreEnd = 0xDFC5;          // the token store's end (2)
    const uint bgMethod   = 0xDFC7;          // the method whose body was read back last (2)
    const uint bgStart    = 0xDFC9;          // its '{' (2)
    const uint bgReading  = 0xDFCB;          // not 0: nextChunk reads with FileReadAt
    const uint bgDepth    = 0xDFCC;          // braces open in the body read back
    const uint bgFound    = 0xDFCD;          // its '{' is found
    const uint bgScan     = 0xDFCE;          // the next token to look at (2)
    const uint rbFirst    = 0xDFD4;          // readBuf holds chunks rbFirst ... (2)
    const uint rbBytes    = 0xDFD6;          // its bytes (2; 0: none)
    const uint rbFile     = 0xDFD8;          // of this file
    const uint readBuf    = 0xC700;          // what was read back (1.5 KB: 6 chunks at a time)
    const byte rbChunks   = 6;
    const uint dataLo     = 0xCD00;          // big: the used data's list (Gen.DataUsed), apart
    const uint dataHi     = 0xCE00;          // from the methods' (AZ.usedMLo, AZ.usedMHi)
    const uint bigBelow   = 0xB700;          // symStart less the piece buffer and readBuf
    const uint bgMark     = 0xDFDC;          // AZ.symTop before the line, or the method (Opt.Start) (2)
    const uint bgKeep     = 0xDFDE;          // 0: the names the line makes are given back (bigRelease)
    const uint bgSeek     = 0xDFDF;          // not 0: the file being read is read with readBack (back after a uses)
    const uint bgStr      = 0xDFE0;          // not 0: in a const string's value that is not kept
    const uint bgAfterEq  = 0xDFE1;          // not 0: the last token at depth 1 was '='
    const uint bgWhat     = 0xDFE2;          // BodyBack's read: 0 a body, 1 a const string (StrBack)

    // Before a line is tokenised: bgKeep = 0 if it starts inside a body that is cut (big: read
    // back later, so every token in it but line marks goes), and bgMark = AZ.symTop.
    bigMark()
    {
        LDA #1
        STA bgKeep
        LDA AZ.fBody
        if (Z) { return; }
        LDA AZ.fDrop
        CMP #2
        if (NZ) { return; }
        STZ bgKeep
        LDA AZ.symTopL
        STA bgMark
        LDA AZ.symTopH
        STA bgMark+1
    }

    // After the line: the name entries it made are given back (a label's, say: pas writes
    // hundreds), unless the body ended on it or it made a mnemonic's (Names.Intern: made once,
    // not on every line that uses it).
    bigRelease()
    {
        LDA bgKeep
        if (NZ) { return; }
        LDA AZ.symTopL
        CMP bgMark
        if (Z) { return; }                   // none (or 256: kept)
        BigPop();
        LDA bgMark
        STA AZ.symTopL
        LDA bgMark+1
        STA AZ.symTopH
    }

    // The name entries made below bgMark leave their buckets (new entries are at the heads).
    // Opt.Done also gives back the names a body read back made. Munts: A, X, Y, AZ.p
    BigPop()
    {
        LDX #0
        loop
        {
            loop
            {
                LDA AZ.bucketHi, X
                if (Z) { break; }
                STA AZ.pH
                LDA AZ.bucketLo, X
                STA AZ.pL
                CMP bgMark                   // the entry below bgMark: made since
                LDA AZ.pH
                SBC bgMark+1
                if (C) { break; }
                LDY # Names.oNext
                LDA [AZ.p], Y
                STA AZ.bucketLo, X
                INY
                LDA [AZ.p], Y
                STA AZ.bucketHi, X
            }
            INX
            if (Z) { break; }
        }
    }

#ifndef MKU
    overlay 1;
#endif
    // Driver.Build in big mode: the names and declarations start below the two buffers
    BigBegin()
    {
        LDA #(bigBelow / 256)
        STA AZ.symTopH
        STZ bgInline                         // (bgReading and bgInject: Driver.Build)
        STZ bgStr
        STZ bgAfterEq
        STZ bgMethod+1
        STZ Driver.bgOut                     // no pieces yet (Driver.Stop deletes them)
        STZ rbBytes
        STZ rbBytes+1
    }

    // bgLine = where the next line starts: the chunk being read (rdChunks less one) and rdPos,
    // or the next chunk if this one is used up
    lineStart()
    {
        LDA AZ.rdEmpty
        if (NZ)
        {
            STZ bgLine
            LDA AZ.rdChunksL
            STA bgLine+1
            LDA AZ.rdChunksH
            STA bgLine+2
            return;
        }
        LDA AZ.rdPos
        STA bgLine
        SEC
        LDA AZ.rdChunksL
        SBC #1
        STA bgLine+1
        LDA AZ.rdChunksH
        SBC #0
        STA bgLine+2
    }

#ifndef MKU
    overlay 0;
#endif
    // The '{' that starts a body was kept (AZ.q past it): the Body token after it (bgInject 1);
    // or a const string's value is not kept (bgInject 2): the StrBack token for it (bigStr). The
    // rest of the line's tokens (AZ.tok to tokW) move up if they are closer than 4 bytes.
    inject()
    {
        LDA bgInject
        PHA
        STZ bgInject
        SEC
        LDA AZ.tokL
        SBC AZ.qL
        STA AZ.t0
        LDA AZ.tokH
        SBC AZ.qH
        if (Z)
        {
            LDA AZ.t0
            CMP #4
            if (NC)
            {
                // move [tok, tokW) up by 4 - gap, from its end
                SEC
                LDA #4
                SBC AZ.t0
                STA AZ.t0                    // d
                SEC
                LDA AZ.tokWL
                SBC AZ.tokL
                TAY                          // its bytes (one line's: under 256)
                loop
                {
                    CPY #0
                    if (Z) { break; }
                    DEY
                    LDA [AZ.tok], Y
                    PHY
                    PHA
                    TYA
                    CLC
                    ADC AZ.t0
                    TAY
                    PLA
                    STA [AZ.tok], Y
                    PLY
                }
                CLC
                LDA AZ.tokL
                ADC AZ.t0
                STA AZ.tokL
                if (C) { INC AZ.tokH }
                CLC
                LDA AZ.tokWL
                ADC AZ.t0
                STA AZ.tokWL
                if (C) { INC AZ.tokWH }
                Store.checkRoom();
            }
        }
        PLA
        LDY # Store.Tk.Body
        LSR A
        if (NC) { LDY # Store.Tk.StrBack }   // (2)
        TYA
        LDY #0
        STA [AZ.q], Y
        INY
        LDA bgLine
        STA [AZ.q], Y
        INY
        LDA bgLine+1
        STA [AZ.q], Y
        INY
        LDA bgLine+2
        LDX AZ.inComment
        if (NZ) { ORA #0x80 }
        STA [AZ.q], Y
        CLC
        LDA AZ.qL
        ADC #4
        STA AZ.qL
        if (C) { INC AZ.qH }
    }

    // readBuf for file X: forgotten if it holds another's
    rbFileX()
    {
        CPX rbFile
        if (NZ)
        {
            STX rbFile
            STZ rbBytes
            STZ rbBytes+1
        }
    }

    // pathBuf = the path of file X (as it was opened)
    FilePath()
    {
        LDA AZ.fileLo, X
        STA AZ.nameL
        LDA AZ.fileHi, X
        STA AZ.nameH
        LDY # Names.oLen
        LDA [AZ.name], Y
        TAX
        LDY # Names.oChars
        loop
        {
            LDA [AZ.name], Y
            PHX
            PHA
            TYA
            SEC
            SBC # Names.oChars
            TAX
            PLA
            STA AZ.pathBuf, X
            INX
            STZ AZ.pathBuf, X
            PLX
            INY
            DEX
            if (Z) { break; }
        }
    }

    // what starts and ends a read back: a body's braces; a const string's first string, ';'
    const byte[] startKind = { Store.Tk.LBrace, Store.Tk.Str };
    const byte[] endKind   = { Store.Tk.RBrace, Store.Tk.Semi };

    // Gen, at AZ.method's body (AZ.tok at its '{'): if it was not kept (big), it is read back
    // after the token store and AZ.tok goes to its '{' there.
    BodyBack()
    {
        LDA AZ.fMode
        CMP #3
        if (NZ) { return; }
        LDY #1
        LDA [AZ.tok], Y
        CMP # Store.Tk.Body
        if (NZ) { return; }
        LDA AZ.methodL
        CMP bgMethod
        if (Z)
        {
            LDA AZ.methodH
            CMP bgMethod+1
            if (Z)
            {
                LDA bgStart                  // read back already
                STA AZ.tokL
                LDA bgStart+1
                STA AZ.tokH
                return;
            }
        }
        LDA AZ.methodL
        STA bgMethod
        LDA AZ.methodH
        STA bgMethod+1
        STZ bgWhat
        INC AZ.tokL                          // the Body token after the '{'
        if (Z) { INC AZ.tokH }
        readFrom();
    }

    // Decls and Gen, at a const string's value (AZ.tok): if it was not kept (big: a StrBack
    // token), it is read back after the token store, AZ.tok goes to its first string there and
    // C is set.
    StrBack()
    {
        LDA [AZ.tok]
        CMP # Store.Tk.StrBack
        if (NZ) { CLC return; }
        STZ bgMethod+1                       // (no body is there any more)
        LDA #1
        STA bgWhat
        readFrom();
        SEC
    }

    // AZ.tok at a Body or StrBack token: the lines from where it says are read back after the
    // token store up to the body's end (its braces), or the value's ';'; bgStart = its '{' or
    // its first string, and AZ.tok goes there.
    readFrom()
    {
        // where: the file's path (pathBuf; the declaration's file), the chunk, the line
        LDY #1
        LDA [AZ.tok], Y
        PHA                                  // the line's place in its chunk
        INY
        LDA [AZ.tok], Y
        STA AZ.rdChunksL
        INY
        LDA [AZ.tok], Y
        AND #0x80
        STA AZ.inComment
        EOR [AZ.tok], Y
        STA AZ.rdChunksH
        LDY # Names.dFile
        LDA [AZ.decl], Y
        TAX
        rbFileX();
        FilePath();
        // read it: from the chunk, the line's place in it
        LDA bgStoreEnd
        STA AZ.tokWL
        STA bgScan
        LDA bgStoreEnd+1
        STA AZ.tokWH
        STA bgScan+1
        STZ bgFound
        STZ bgDepth
        STZ bgSeek                           // (pathBuf is the token's file, not AZ.file's)
        STZ AZ.pendNL
        STZ AZ.condSP
        LDA #1
        STA AZ.active
        STA bgReading                        // (tokeniseLine keeps every token)
        STA AZ.rdEmpty
        nextChunk();
        PLA
        STA AZ.rdPos
        if (NC) { Driver.Syntax(); }
        loop
        {
            readLine();
            if (NC) { Driver.Syntax(); }
            processLine();
            INC AZ.pendNL
            // the braces in its new tokens
            LDA bgScan
            STA AZ.tokL
            LDA bgScan+1
            STA AZ.tokH
            loop
            {
                LDA AZ.tokL
                CMP AZ.tokWL
                LDA AZ.tokH
                SBC AZ.tokWH
                if (C) { break; }
                LDX bgWhat                   // a string's value: its first string, then ';'
                LDA [AZ.tok]
                CMP startKind, X
                if (Z)
                {
                    LDA bgFound
                    if (Z)
                    {
                        INC bgFound
                        LDA AZ.tokL
                        STA bgStart
                        LDA AZ.tokH
                        STA bgStart+1
                        INC bgDepth
                    }
                    else
                    {
                        TXA
                        if (Z) { INC bgDepth }
                    }
                }
                else
                {
                    CMP endKind, X
                    if (Z)
                    {
                        LDA bgFound
                        if (NZ)
                        {
                            DEC bgDepth
                            if (Z) { break; }
                        }
                    }
                }
                Store.Size();
                Store.addTok();
            }
            LDA bgFound
            if (NZ)
            {
                LDA bgDepth
                if (Z) { break; }            // the body's end
            }
            LDA AZ.tokL
            STA bgScan
            LDA AZ.tokH
            STA bgScan+1
        }
        LDA # Store.Tk.Eof                   // (a stop after the body)
        Store.Put();
        STZ bgReading
        LDA AZ.symTopL                       // the names it made stay above Opt's list
        STA Opt.base
        LDA AZ.symTopH
        STA Opt.base+1
        LDA bgStart
        STA AZ.tokL
        LDA bgStart+1
        STA AZ.tokH
    }

    // The token at AZ.tok. Out: C set to keep it.
    keep()
    {
        LDA [AZ.tok]
        CMP # Store.Tk.LBrace
        if (Z)
        {
            LDX AZ.fDepth
            INC AZ.fDepth
            LDA AZ.fBody
            if (NZ) { keepBrace(); return; }
            CPX #1
            if (NZ) { SEC return; }
            LDX AZ.fParen
            if (Z) { SEC return; }           // an enum's or an array's
            STZ AZ.fParen
            STA AZ.fBody                     // A = 0: a method's body starts
            LDA #1
            LDX AZ.fMode
            CPX #2
            if (Z)
            {
                LDY # Names.oFlags
                LDA [AZ.owner], Y
                AND # Names.Reached
                if (NZ) { LDA #0 } else { LDA #2 }
            }
            CPX #3
            if (Z)
            {
                // big: an inline method's body is kept, any other read back (BodyBack)
                LDA bgInline
                if (Z)
                {
                    INC bgInject             // (tokeniseLine, after this '{')
                    LDA #2
                }
                else
                {
                    LDA #0
                }
            }
            STA AZ.fDrop
            INC AZ.fBody
            SEC
            return;
        }
        CMP # Store.Tk.RBrace
        if (Z)
        {
            DEC AZ.fDepth
            LDA AZ.fBody
            if (Z) { SEC return; }
            LDX AZ.fDepth
            CPX #1
            if (NZ) { keepBrace(); return; }
            STZ AZ.fBody                     // the body's end
            STZ AZ.fDrop
            STA bgKeep                       // (A = 1) the line's names are kept (bigRelease)
            SEC
            return;
        }
        LDX AZ.fBody
        if (NZ)
        {
            // in a method's body
            LDX AZ.fDrop
            if (Z) { SEC return; }
            CMP #(Store.Tk.NLs + 1)          // line marks (a long body's) are kept
            if (NC) { SEC return; }
            CPX #2
            if (Z) { CLC return; }
            CMP # Store.Tk.Id                // pass 1: names that may refer to something
            if (NC) { return; }
            Store.IdFirst();
            CMP #1
            if (NZ) { SEC return; }
            LDY # Names.oFlags
            LDA [AZ.name], Y
            AND #(Names.IsMnemonic | Names.Statement)
            if (Z) { SEC return; }
            CLC
            return;
        }
        LDX AZ.fDepth
        CPX #1
        if (NZ) { SEC return; }
        LDX AZ.fMode
        CPX #3
        if (Z)
        {
            bigStr();                        // (a const string's value: not kept)
            CPX #0xFF
            if (Z) { CLC return; }
        }
        CMP # Store.Tk.LBrace                // line marks (and values) change nothing
        if (NC) { SEC return; }
        CMP # Store.Tk.RParen
        if (Z)
        {
            STA AZ.fParen
            SEC
            return;
        }
        CMP # Store.Tk.Id
        if (C)
        {
            LDX AZ.fParen
            if (NZ)
            {
                // after a method's ')': 'inline' or 'noopt'
                Store.IdFirst();
                LDA # Names.Kw.Inline
                Names.Is();
                if (Z) { INC bgInline }
                SEC
                return;
            }
            Store.IdFirst();
            LDA AZ.nameL
            STA AZ.ownerL
            LDA AZ.nameH
            STA AZ.ownerH
            STZ bgInline
        }
        STZ AZ.fParen
        SEC
    }

    // Big, at depth 1, the token A (kept): a const string's value is not kept. Its first string
    // after the '=' becomes a StrBack token (inject: where its line starts), and the rest of the
    // value ('+', strings) goes, up to its ';'. Out: X = 0xFF if the token goes. Preserves: A
    bigStr()
    {
        LDX bgStr
        if (NZ)
        {
            CMP # Store.Tk.Semi
            if (Z) { STZ bgStr return; }
            CMP # Store.Tk.Plus
            if (Z) { BRA strGoes }
            CMP # Store.Tk.Str
            if (Z) { BRA strGoes }
            return;                          // line marks
        }
        CMP # Store.Tk.Str
        if (Z)
        {
            LDX bgAfterEq
            if (Z) { return; }
            INC bgStr                        // a const string's value
            STZ bgAfterEq
            LDX #2
            STX bgInject                     // a StrBack token (inject)
            BRA strGoes
        }
        CMP #(Store.Tk.Resume + 1)
        if (NC) { return; }                  // line marks change nothing
        LDX #0
        CMP # Store.Tk.Assign
        if (Z) { INX }
        STX bgAfterEq
        return;
strGoes:
        LDX #0xFF
    }

    // A brace inside a body: Out: C set unless the body is cut.
    keepBrace()
    {
        LDA #1
        CMP AZ.fDrop
    }

#ifndef MKU
    overlay 1;
#endif
    // Y = where a unit's path (as written, up to a '"' or 0) starts in lineBuf: pathBuf = the
    // current file's folder and that path (or the path, from '/'), ".asm" added, normalised.
    unitPath()
    {
        STY AZ.t3
        filePath();
        // back to the last '/'
        loop
        {
            DEX
            LDA AZ.pathBuf, X
            CMP #'/'
            if (Z) { break; }
        }
        INX
        LDY AZ.t3
        LDA AZ.lineBuf, Y
        CMP #'/'
        if (Z) { LDX #0 }                    // an absolute path
        loop
        {
            LDA AZ.lineBuf, Y
            if (Z) { break; }
            CMP #'"'
            if (Z) { break; }
            CMP #'\\'
            if (Z) { LDA #'/' }
            STA AZ.pathBuf, X
            INX
            INY
            CPX #124
            if (Z) { break; }
        }
        LDA #0
        STA AZ.pathBuf, X
        addExtension();
        normalise();
    }

    // ---- pre-built units (Docs/AsmUnits.md) ----
    //
    // A unit's image (made by the IDE's Install /usr or by mku) is in /usr/lib, where its path
    // in /usr/include leads: /usr/include/system/float.asm has /usr/lib/system/float.u. It is
    // used instead of the source when its header matches: the source's size and checksum, and
    // the #defines its conditions looked at. Its block (declarations, events, bodies) goes into
    // the token store as an Image token; its names are interned and its events (#define,
    // #undef, uses) are done in order. Decls.parseImage makes its declarations; Gen places,
    // patches and writes its bodies.

    const string usrLib = "/usr/lib";

    // pathBuf = a source that is found and not read yet (open). Out: C set if its image is in
    // the token store instead (else the source is open again).
    image()
    {
        // lineBuf = the path in lower case: /usr/lib/images lists it if it has an image
        pathLen();                           // X = the length
        STX AZ.len
        loop
        {
            LDA AZ.pathBuf, X
            lower();
            STA AZ.lineBuf, X
            DEX
            if (MI) { break; }
        }
        LDA #(AZ.lineBuf % 256)
        STA AZ.qL
        LDA #(AZ.lineBuf / 256)
        STA AZ.qH
        Names.Intern();
        LDY # Names.oFlags
        LDA [AZ.name], Y
        AND # Names.HasImage
        if (Z) { CLC return; }
        // lineBuf+4 = the image's path: "/usr/include/x.asm" becomes "/usr/lib/x.u"
        LDX #7
        loop
        {
            LDA usrLib, X
            STA AZ.lineBuf+4, X
            DEX
            if (MI) { break; }
        }
        pathLen();
        LDA #'u'
        STA AZ.lineBuf-3, X
        STZ AZ.lineBuf-2, X
        sums();                              // the source (open): its size and checksum
        header();
        if (C)
        {
            LDA #((AZ.userId + 3) % 256)     // as the image recorded them?
            STA AZ.sL
            LDA #((AZ.userId + 3) / 256)
            STA AZ.sH
            same();
            if (Z)
            {
                LDA AZ.tokWL                 // where it goes, if a unit it depends on changed
                PHA
                LDA AZ.tokWH
                PHA
                load();
                // each unit it depends on: its size and checksum (AZ.depTab)
                LDA #(AZ.depTab % 256)
                STA AZ.sL
                LDA #(AZ.depTab / 256)
                STA AZ.sH
                loop
                {
                    LDA [AZ.s]
                    if (Z)                   // all as they were
                    {
                        PLA
                        PLA
                        events();
                        SEC
                        return;
                    }
                    LDA AZ.sL
                    LDY AZ.sH
                    openAY();
                    if (NC) { break; }
                    loop                     // AZ.s past its path
                    {
                        LDA [AZ.s]
                        PHA
                        LDA #1
                        addS();
                        PLA
                        if (Z) { break; }
                    }
                    sums();
                    same();
                    if (NZ) { break; }       // not as it was: forgotten
                    LDA #6
                    addS();
                }
                PLA
                STA AZ.tokWH
                PLA
                STA AZ.tokWL
            }
        }
        open();                              // its source after all
        STZ ZP.LastError                     // (an image not there sets it)
        CLC
    }

    // Out: Z set if the 6 bytes at AZ.s are AZ.w8's (a source's size, A and B).
    same()
    {
        LDY #5
        loop
        {
            LDA [AZ.s], Y
            CMP AZ.w8, Y
            if (NZ) { return; }
            DEY
            if (MI) { break; }
        }
        LDA #0
    }

    // The open file: AZ.w8 = its size and checksum A, AZ.w8+4 its B (Docs/AsmUnits.md).
    sums()
    {
        LDX #3                               // A and B (AZ.w12 = AZ.w8 + 4)
        loop
        {
            STZ AZ.w8+2, X
            DEX
            if (MI) { break; }
        }
        loop
        {
            nextChunk();                     // a chunk at a time
            if (NC) { break; }
            LDY #0
            LDA AZ.w8+2                      // A's low byte stays in A
sumNext:
            CLC
            ADC File.FileDataBuffer, Y       // A += the byte
            BCC sumB
            INC AZ.w8+3
            CLC
sumB:
            TAX                              // B += A
            ADC AZ.w12
            STA AZ.w12
            LDA AZ.w8+3
            ADC AZ.w12+1
            STA AZ.w12+1
            TXA
            INY
            CPY AZ.rdEnd
            BNE sumNext
            STA AZ.w8+2
        }
        // the size: 256 a chunk, the last one rdEnd bytes (0: 256)
        LDA AZ.rdEnd
        STA AZ.w8
        LDA #0
        CMP AZ.rdEnd                         // C clear unless the last was 256
        LDA AZ.rdChunksL
        SBC #0
        STA AZ.w8+1
    }

    // AZ.s += A
    addS()
    {
        CLC
        ADC AZ.sL
        STA AZ.sL
        if (C) { INC AZ.sH }
    }

    const string imagesIndex = "/usr/lib/images";

    // Reads /usr/lib/images (the list Install /usr and mku keep of the units with images: how
    // many, then each unit's path in lower case, its length then its characters): each is HasImage.
    ImageIndex()
    {
        LDA #(imagesIndex % 256)
        LDY #(imagesIndex / 256)
        openAY();
        if (C)
        {
            ReadByte();
            STA AZ.w8
            STZ AZ.w8+1
            loop
            {
                down();
                if (Z) { break; }
                readName();
                LDY # Names.oFlags
                LDA [AZ.name], Y
                ORA # Names.HasImage
                STA [AZ.name], Y
            }
        }
        STZ ZP.LastError                     // (none: no images)
    }

    // Opens the image (its path at lineBuf+4) and reads its header up to its names.
    // Out: C set if it is one whose #defines match; AZ.userId+3: the source's size, A and B (2 each).
    header()
    {
        LDA #((AZ.lineBuf + 4) % 256)
        LDY #((AZ.lineBuf + 4) / 256)
        openAY();
        if (NC) { return; }
        LDX #0                               // "HU", the version, the source's size, A and B
        loop
        {
            PHX
            ReadByte();
            PLX
            STA AZ.userId, X                 // (a method's labels: free while files are read)
            INX
            CPX #9
            if (Z) { break; }
        }
        LDA AZ.userId+2
        CMP #3                               // UnitImage.Version (an older image is left alone)
        if (NZ) { CLC return; }
        ReadByte();                          // the symbols looked at: their state then
        STA AZ.w12+2                         // (Intern uses the t bytes)
        loop
        {
            LDA AZ.w12+2
            if (Z) { break; }
            DEC AZ.w12+2
            ReadByte();
            STA AZ.w12+3                     // 0 or 1
            readName();
            LDY # Names.oFlags
            LDA [AZ.name], Y
            AND #1
            CMP AZ.w12+3
            if (NZ) { CLC return; }
        }
        // the units it depends on: each one's path, 0, its size, A and B into AZ.depTab
        LDA #(AZ.depTab % 256)
        STA AZ.sL
        LDA #(AZ.depTab / 256)
        STA AZ.sH
        ReadByte();
        STA AZ.w12+2
        loop
        {
            LDA AZ.w12+2
            if (Z) { break; }
            DEC AZ.w12+2
            ReadByte();                      // its path
            STA AZ.w12+3
            loop
            {
                LDA AZ.w12+3
                if (Z) { break; }
                DEC AZ.w12+3
                ReadByte();
                putS();
            }
            LDA #0
            putS();
            LDA #6
            STA AZ.w12+3
            loop
            {
                ReadByte();
                putS();
                DEC AZ.w12+3
                if (Z) { break; }
            }
            LDA AZ.sH
            CMP #((AZ.depTab + 0x0180) / 256)
            if (C) { CLC return; }            // too many to keep
        }
        LDA #0
        STA [AZ.s]
        SEC
    }

    // A goes at AZ.s, and AZ.s past it
    putS()
    {
        STA [AZ.s]
        LDA #1
        addS();
    }

    // Reads a name (its length and characters) into lineBuf+128 and interns it: AZ.name.
    readName()
    {
        ReadByte();
        STA AZ.len
        LDX #0
        loop
        {
            CPX AZ.len
            if (Z) { break; }
            PHX
            ReadByte();
            PLX
            STA AZ.lineBuf+128, X
            INX
        }
        LDA #((AZ.lineBuf + 128) % 256)
        STA AZ.qL
        LDA #((AZ.lineBuf + 128) / 256)
        STA AZ.qH
        Names.Intern();
    }

    // The image, open at its names: its names, then its block into the token store (an Image
    // token), then its fixes. Out: AZ.w4 = where the token's end goes, AZ.w4+2 its data.
    load()
    {
        ReadByte();
        STA AZ.w8                            // how many
        ReadByte();
        STA AZ.w8+1
        LDA #(AZ.names % 256)                // AZ.s: where the next name's entry goes
        STA AZ.sL
        LDA #(AZ.names / 256)
        STA AZ.sH
        loop
        {
            down();
            if (Z) { break; }
            readName();
            LDA AZ.nameL
            STA [AZ.s]
            LDY #1
            LDA AZ.nameH
            STA [AZ.s], Y
            INC AZ.sL
            INC AZ.sL
            if (Z) { INC AZ.sH }
        }
        // the block: Image file end, then its bytes
        LDA # Store.Tk.Image
        Store.Put();
        LDA AZ.file
        Store.Put();
        LDA AZ.tokWL
        STA AZ.w4                            // where its end goes
        LDA AZ.tokWH
        STA AZ.w4+1
        ReadByte();
        STA AZ.w8
        Store.Put();
        ReadByte();
        STA AZ.w8+1
        Store.Put();
        LDA AZ.tokWL
        STA AZ.w4+2                          // its data
        LDA AZ.tokWH
        STA AZ.w4+3
        loop
        {
            down();
            if (Z) { break; }
            ReadByte();
            Store.Put();
        }
        // its fixes: a name's number (0x8000 + where) becomes the name's entry, any other word
        // (where) an address in the token store
        ReadByte();
        STA AZ.w8
        ReadByte();
        STA AZ.w8+1
        loop
        {
            down();
            if (Z) { break; }
            ReadByte();
            STA AZ.pL
            ReadByte();
            TAX
            AND #0x7F
            STA AZ.pH
            CLC
            LDA AZ.pL
            ADC AZ.w4+2
            STA AZ.pL
            LDA AZ.pH
            ADC AZ.w4+3
            STA AZ.pH
            LDY #1
            TXA
            if (MI)
            {
                LDA [AZ.p]                    // the name's number: 2 x it in the table
                ASL A
                STA AZ.rL
                LDA [AZ.p], Y
                ROL A
                ADC #(AZ.names / 256)         // C clear: a number below 512
                STA AZ.rH
                LDA [AZ.r]
                STA [AZ.p]
                LDA [AZ.r], Y
                STA [AZ.p], Y
            }
            else
            {
                CLC
                LDA [AZ.p]
                ADC AZ.w4+2
                STA [AZ.p]
                LDA [AZ.p], Y
                ADC AZ.w4+3
                STA [AZ.p], Y
            }
        }
    }

    // AZ.w4 = where the Image token's end goes, AZ.w4+2 its data: its events, in order.
    events()
    {
        LDA AZ.w4+2
        STA AZ.pL
        LDA AZ.w4+3
        STA AZ.pH
        LDA AZ.w4
        PHA
        LDA AZ.w4+1
        PHA
        loop
        {
            LDA [AZ.p]
            CMP #0xF1                         // uses
            if (Z) { usesEvent(); continue; }
            CMP #0xF4                         // the end
            if (Z) { break; }
            LDA #13                           // a declaration
            addP();
        }
        // where it ends, after what its units added
        PLA
        STA AZ.w4+1
        PLA
        STA AZ.w4
        LDA AZ.tokWL
        STA [AZ.w4]
        LDY #1
        LDA AZ.tokWH
        STA [AZ.w4], Y
    }

    // AZ.p at a uses event in an image: reads that unit (its tokens' address goes in the event).
    usesEvent()
    {
        // lineBuf+128 = the path as written, then '"'
        LDY #1
        LDA [AZ.p], Y
        TAX                                  // its length
        INY
        STX AZ.t0
        LDX #0
        loop
        {
            CPX AZ.t0
            if (Z) { break; }
            LDA [AZ.p], Y
            STA AZ.lineBuf+128, X
            INX
            INY
        }
        LDA #'"'
        STA AZ.lineBuf+128, X
        TYA
        addP();                              // AZ.p at the slot: where its tokens start
        LDA AZ.tokWL
        STA [AZ.p]
        LDY #1
        LDA AZ.tokWH
        STA [AZ.p], Y
        LDA AZ.pL
        PHA
        LDA AZ.pH
        PHA
        LDA AZ.file
        PHA
        LDA AZ.fDepth
        PHA
        LDA AZ.nFiles
        PHA
        LDY #128
        unitPath();
        STZ AZ.fDepth
        processFile();
        PLA
        STA AZ.t0
        PLA
        STA AZ.fDepth
        STZ AZ.fParen
        PLA
        STA AZ.file
        PLA
        STA AZ.pH
        PLA
        STA AZ.pL
        LDA AZ.t0
        CMP AZ.nFiles
        if (Z)                               // read already: no tokens, 0
        {
            LDA #0
            STA [AZ.p]
            LDY #1
            STA [AZ.p], Y
        }
        LDA #2
        addP();
    }

    // AZ.w8 counts down: Out: Z set if it was 0, else it is one less.
    down()
    {
        LDA AZ.w8
        ORA AZ.w8+1
        if (Z) { return; }
        LDA AZ.w8
        if (Z) { DEC AZ.w8+1 }
        DEC AZ.w8
        LDA #1
    }

    // AZ.p += A
    addP()
    {
        CLC
        ADC AZ.pL
        STA AZ.pL
        if (C) { INC AZ.pH }
    }

    // Out: A = the file's next byte, C clear at its end.
    ReadByte()
    {
        LDA AZ.rdEmpty
        if (NZ)
        {
            nextChunk();
            if (NC) { return; }
        }
        LDY AZ.rdPos
        LDA File.FileDataBuffer, Y
        INY
        STY AZ.rdPos
        CPY AZ.rdEnd
        if (Z) { LDX #1 STX AZ.rdEmpty }
        SEC
    }

    // ---- tokens ----

#ifndef MKU
    overlay 0;
#endif
    // Writes the lines counted since the last token.
    flushLines()
    {
        LDA AZ.pendNL
        if (Z) { return; }
        LDX AZ.fDrop                         // not in a body being cut (up to 250 lines)
        if (NZ)
        {
            CMP #250
            if (NC) { return; }
        }
        CMP #1
        if (Z)
        {
            LDA # Store.Tk.NL
            Store.Put();
            STZ AZ.pendNL
            return;
        }
        LDA # Store.Tk.NLs
        Store.Put();
        LDA AZ.pendNL
        Store.Put();
        STZ AZ.pendNL
    }

    // Tokenises lineBuf from linePos.
    tokenise()
    {
        loop
        {
            LDX AZ.linePos
            LDA AZ.lineBuf, X
            if (Z) { return; }
            LDY AZ.inComment
            if (NZ)
            {
                CMP #'*'
                if (Z)
                {
                    LDA AZ.lineBuf+1, X
                    CMP #'/'
                    if (Z) { STZ AZ.inComment INC AZ.linePos }
                }
                INC AZ.linePos
                continue;
            }
            CMP #0x21
            if (NC) { skipSpaces(); continue; }
            CMP #'/'
            if (Z)
            {
                LDA AZ.lineBuf+1, X
                CMP #'/'
                if (Z) { return; }
                CMP #'*'
                if (Z)
                {
                    LDA #1
                    STA AZ.inComment
                    INC AZ.linePos
                    INC AZ.linePos
                    continue;
                }
                LDA #'/'
            }
            PHA
            flushLines();
            PLA
            CMP #'_'
            if (Z) { identifier(); continue; }
            isLetter();
            if (C) { identifier(); continue; }
            CMP #'0'
            if (C)
            {
                CMP #('9' + 1)
                if (NC) { number(); continue; }
            }
            CMP #0x27                         // '
            if (Z) { character(); continue; }
            CMP #'"'
            if (Z) { stringToken(); continue; }
            symbol();
        }
    }

    // A dotted name: each part its name entry, high byte first (Store.Tk)
    identifier()
    {
        loop
        {
            word();                          // one part
            LDA AZ.nameH
            Store.Put();
            // another part follows: '.' then a letter or '_'
            LDX AZ.linePos
            LDA AZ.lineBuf, X
            CMP #'.'
            CLC
            if (Z)
            {
                LDA AZ.lineBuf+1, X
                CMP #'_'                     // C set for '_'
                if (NZ) { isLetter(); }
            }
            LDA AZ.nameL
            if (C) { ORA #1 INC AZ.linePos }  // past the '.'
            STA AZ.t2
            Store.Put();
            LDA AZ.t2
            LSR A
            if (NC) { return; }
        }
    }

    // A number: decimal, 0x hex or 0b binary, '_' allowed.
    number()
    {
        LDA #0
        Expr.setBool();                      // AZ.val = 0
        LDA #10
        STA AZ.t1                            // base
        LDX AZ.linePos
        LDA AZ.lineBuf, X
        CMP #'0'
        if (Z)
        {
            LDA AZ.lineBuf+1, X
            ORA #0x20
            CMP #'x'
            if (Z) { LDA #16 STA AZ.t1 INX INX }
            else
            {
                CMP #'b'
                if (Z) { LDA #2 STA AZ.t1 INX INX }
            }
        }
        loop
        {
            LDA AZ.lineBuf, X
            CMP #'_'
            if (Z) { INX continue; }
            digitValue();                    // A = 0-35, C clear if not a digit or letter
            if (NC) { break; }
            CMP AZ.t1
            if (C) { break; }                // not a digit of this base
            PHX
            PHA
            timesBase();
            PLA
            CLC
            ADC AZ.val0
            STA AZ.val0
            if (C)
            {
                INC AZ.val1
                if (Z)
                {
                    INC AZ.val2
                    if (Z) { INC AZ.val3 }
                }
            }
            PLX
            INX
        }
        // anything else that would continue the word is skipped
        loop
        {
            LDA AZ.lineBuf, X
            isWordChar();
            if (NC) { break; }
            INX
        }
        STX AZ.linePos
        putValue();
    }

    // Writes AZ.val as Byte or Num.
    putValue()
    {
        LDA AZ.val1
        ORA AZ.val2
        ORA AZ.val3
        if (Z)
        {
            LDA AZ.val0
            putByte();
            return;
        }
        LDA # Store.Tk.Num
        Store.Put();
        LDX #0
        loop
        {
            LDA AZ.val0, X
            Store.Put();                     // (X is kept)
            INX
            CPX #4
            if (Z) { break; }
        }
    }

    // A = a number 0-255: Byte A
    putByte()
    {
        PHA
        LDA # Store.Tk.Byte
        Store.Put();
        PLA
        Store.Put();
    }

    // A = a character. Out: C set and A = its value as a digit (0-9, a-z/A-Z = 10-35).
    digitValue()
    {
        CMP #'0'
        if (NC) { return; }
        CMP #('9' + 1)
        if (NC) { SEC SBC #'0' SEC return; }
        ORA #0x20
        CMP #'a'
        if (NC) { CLC return; }
        CMP #('z' + 1)
        if (C) { CLC return; }
        SEC
        SBC #('a' - 10)
        SEC
    }

    // AZ.val *= AZ.t1 (2, 10 or 16)
    timesBase()
    {
        LDA AZ.t1
        CMP #2
        if (Z) { shiftVal(); return; }
        CMP #16
        if (Z) { shiftVal(); shiftVal(); shiftVal(); shiftVal(); return; }
        // x10 = x8 + x2
        shiftVal();
        LDA AZ.val0
        PHA
        LDA AZ.val1
        PHA
        LDA AZ.val2
        PHA
        LDA AZ.val3
        PHA
        shiftVal();
        shiftVal();
        PLA
        STA AZ.t3
        PLA
        STA AZ.t2
        PLA
        TAY
        PLA
        CLC
        ADC AZ.val0
        STA AZ.val0
        TYA
        ADC AZ.val1
        STA AZ.val1
        LDA AZ.t2
        ADC AZ.val2
        STA AZ.val2
        LDA AZ.t3
        ADC AZ.val3
        STA AZ.val3
    }

    shiftVal()
    {
        ASL AZ.val0
        ROL AZ.val1
        ROL AZ.val2
        ROL AZ.val3
    }

    // 'c' or '\n' ...
    character()
    {
        INC AZ.linePos
        LDX AZ.linePos
        LDA AZ.lineBuf, X
        CMP #'\\'
        if (Z) { escape(); }
        else { INC AZ.linePos }
        STA AZ.val0
        LDX AZ.linePos
        LDA AZ.lineBuf, X
        CMP #0x27
        if (Z) { INC AZ.linePos }
        LDA AZ.val0
        putByte();
    }

    // At a backslash in lineBuf (linePos): Out: A = the character it stands for, linePos after it.
    escape()
    {
        LDX AZ.linePos
        LDA AZ.lineBuf+1, X
        INX
        INX
        STX AZ.linePos
        LDY #4
        loop
        {
            CMP escapes, Y
            if (Z) { LDA escaped, Y return; }
            DEY
            if (MI) { break; }
        }
        CMP #'x'
        if (NZ) { return; }
        // \x: one or two hex digits
        LDA AZ.lineBuf, X
        hexDigit();
        if (NC) { LDA #'x' return; }
        STA AZ.t2
        INC AZ.linePos
        LDX AZ.linePos
        LDA AZ.lineBuf, X
        hexDigit();
        if (NC) { LDA AZ.t2 return; }
        INC AZ.linePos
        STA AZ.t3
        LDA AZ.t2
        ASL A
        ASL A
        ASL A
        ASL A
        ORA AZ.t3
    }

    const byte[] escapes = { 'n', 'r', 't', '0', 'e' };
    const byte[] escaped = { 0x0A, 0x0D, 0x09, 0x00, 0x1B };

    // A = a character. Out: C set and A = 0-15 if it is a hex digit.
    hexDigit()
    {
        digitValue();
        if (NC) { return; }
        CMP #16
        if (C) { CLC return; }
        SEC
    }

    // "...": Str n characters
    stringToken()
    {
        LDA # Store.Tk.Str
        Store.Put();
        LDA AZ.tokWL
        STA AZ.sL
        LDA AZ.tokWH
        STA AZ.sH
        LDA #0
        Store.Put();
        INC AZ.linePos
        loop
        {
            LDX AZ.linePos
            LDA AZ.lineBuf, X
            if (Z) { break; }
            CMP #'"'
            if (Z) { INC AZ.linePos break; }
            CMP #'\\'
            if (Z) { escape(); }
            else { INC AZ.linePos }
            Store.Put();
            LDA [AZ.s]
            INC A
            STA [AZ.s]
        }
    }

    // The symbols: two-character ones first
    const byte[] twoChars = {
        '<', '<', Store.Tk.Shl, '>', '>', Store.Tk.Shr, '=', '=', Store.Tk.Eq, '!', '=', Store.Tk.Ne,
        '<', '=', Store.Tk.Le, '>', '=', Store.Tk.Ge, '&', '&', Store.Tk.AndAnd, '|', '|', Store.Tk.OrOr,
        0
    };
    const byte[] oneChar = {
        '{', Store.Tk.LBrace, '}', Store.Tk.RBrace, '(', Store.Tk.LParen, ')', Store.Tk.RParen,
        '[', Store.Tk.LBracket, ']', Store.Tk.RBracket, ';', Store.Tk.Semi, ',', Store.Tk.Comma,
        ':', Store.Tk.Colon, '#', Store.Tk.Hash, '=', Store.Tk.Assign, '.', Store.Tk.Dot,
        '|', Store.Tk.Or, '^', Store.Tk.Xor, '&', Store.Tk.And, '<', Store.Tk.Lt, '>', Store.Tk.Gt,
        '+', Store.Tk.Plus, '-', Store.Tk.Minus, '*', Store.Tk.Star, '/', Store.Tk.Slash,
        '%', Store.Tk.Percent, '~', Store.Tk.Tilde, '!', Store.Tk.Bang,
        0
    };

    symbol()
    {
        LDX AZ.linePos
        LDA AZ.lineBuf, X
        STA AZ.t0
        LDA AZ.lineBuf+1, X
        STA AZ.t1
        LDY #0
        loop
        {
            LDA twoChars, Y
            if (Z) { break; }
            CMP AZ.t0
            if (Z)
            {
                LDA twoChars+1, Y
                CMP AZ.t1
                if (Z)
                {
                    LDA twoChars+2, Y
                    Store.Put();
                    INC AZ.linePos
                    INC AZ.linePos
                    return;
                }
            }
            INY
            INY
            INY
        }
        INC AZ.linePos
        LDY #0
        loop
        {
            LDA oneChar, Y
            if (Z) { break; }
            CMP AZ.t0
            if (Z)
            {
                LDA oneChar+1, Y
                Store.Put();
                return;
            }
            INY
            INY
        }
        LDA # Store.Tk.Other
        Store.Put();
    }
}

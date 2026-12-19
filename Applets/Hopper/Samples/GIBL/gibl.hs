program GIBL
{
    //********************************************************************************
    //* This file is part of gibl:
    //*	Gordons Interactive Basic Language
    //********************************************************************************
    //*    A Tiny Basic for the 6502 inspired by the NIBL Tiny Basic interpreter;
    //*    "National Industrial Basic Language" originally for the INS8060 SC/MP
    //*    system.
    //*
    //*    gibl is distributed under a "Source Available" license.
    //*	It is NOT Open source and must not be treated as such.
    //*
    //*    See the file LICENSE (Applets/GIBL/LICENSE) for details.
    //*
    //*    gibl is Copyright (c) 2023 by Gordon Henderson
    //********************************************************************************
    //
    // GIBL release 4 in Hopper, run by the Hopper VM (hvm gibl). It follows the board's native
    // port of his 6502 source (Applets/GIBL/gibl.asm), routine for routine, and behaves as it
    // does: his IL (intermediate language) program, here built into a word array as the program
    // starts, run by the same IL interpreter (an IL word calls a routine, tests a string, jumps
    // or calls); the program text in a byte array in his format (each line its number, high
    // byte first, a length byte, the text and a CR; $FF after the last); his value, IL, GOSUB,
    // DO and FOR stacks; his arithmetic, compares, printing, listing, editor and errors.
    //
    // What differs from the native port (Applets/Hopper/Samples/GIBL/README.md):
    //   - memory: ?, !, $ and TOP reach MemorySize bytes (the program from PAGE, 0x0200, the
    //     input line below it), not the board's RAM; outside it a peek gives 0 and a poke is lost;
    //     the variables are not in that memory;
    //   - CALL does nothing (there is no machine code to call);
    //   - Ctrl+C: the VM's break handler is disarmed, so that GIBL sees the break as his does;
    //   - a routine is a Hopper method, called through a table of delegates.

    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Time"
    uses "/Source/System/File"
    uses "/Source/System/FileText"
    uses "/Source/System/Directory"
    uses "/Source/System/Diagnostics"
    uses "/Source/System/Memory"

    //********************************************************************************
    //* Memory: the input line, then the program text from PAGE to the end
    //********************************************************************************

    const uint MemorySize = 10240;
    const uint lineInput  = 0x0100;         // the input line (maxLen)
    const uint osPage     = 0x0200;         // PAGE: the program text starts here
    const uint maxLen     = 120;            // maximum size of an input line
    const uint timerWord  = 160;            // !160: the centisecond timer
    const uint breakVectorHigh = 0x0644;    // Address.BreakVector's high byte (Docs/API.md, Break handler)

    const uint pcStackSize  = 14;           // IL calls
    const uint sbrStackSize = 8;            // GOSUBs
    const uint doStackSize  = 8;            // DOs
    const uint forStackSize = 8;            // FORs

    // the IL word's bits
    const uint testBit = 0x2000;            // string test
    const uint jmpBit  = 0x4000;            // IL jump
    const uint callBit = 0x8000;            // IL call
    const uint codeMask = 0x1FFF;

    const byte CR = 13;
    const byte LF = 10;

    // error codes
    const byte eSTMT = 0;
    const byte eCHAR = 1;
    const byte eSNTX = 2;
    const byte eVALU = 3;
    const byte eEND  = 4;
    const byte eNOGO = 5;
    const byte eRTRN = 6;
    const byte eNEST = 7;
    const byte eNEXT = 8;
    const byte eFOR  = 9;
    const byte eDIV0 = 10;
    const byte eBRK  = 11;
    const byte eUNTL = 12;
    const byte eBAD  = 13;
    const byte eFILE = 14;                  // port: a file could not be loaded or saved

    const string errorNames = "STMTCHARSNTXVALUEND NOGORTRNNESTNEXTFOR DIV0BRK UNTLBAD FILE";

    const byte nameMax = 64;

    delegate Routine();

    //********************************************************************************
    //* His data
    //********************************************************************************

    byte[MemorySize] mem;
    uint cursor;                            // the text pointer (into mem)
    uint svCursor;
    uint top;                               // the program's end: its $FF
    uint regA;                              // popAE's value
    byte hiLine;                            // the line running
    byte loLine;
    byte runMod;                            // 1: running
    byte findlFlag;                         // findLine: 0x80 if the line is not there
    byte rndX;
    byte rndY;

    uint[27] variables;                     // @ and A to Z

    uint[64] arith;                         // the arithmetic stack (a word an entry; a variable's index is one)
    uint arithPtr;

    uint pc;                                // the IL program counter
    uint[pcStackSize] pcStack;
    uint pcPtr;

    uint[sbrStackSize] sbrStack;            // GOSUB: the cursor, 0xFFFF... see saveSub
    bool[sbrStackSize] sbrImmediate;
    uint sbrPtr;
    uint[doStackSize] doStack;
    uint doPtr;
    byte[forStackSize] forVariable;
    uint[forStackSize] forLimit;
    uint[forStackSize] forStep;
    uint[forStackSize] forCursor;
    uint forPtr;

    uint timerBase;                         // !160 = 0 was this many centiseconds

    bool quit;                              // back to the shell

    // files (port)
    string nameBuf;
    bool feeding;                           // a file's lines are typed in
    string feedText;
    uint feedPos;
    bool feedRun;                           // RUN after the file (CH, "gibl NAME")
    byte feedExit;                          // "gibl NAME": 1, then 2 once RUN is typed in
    bool saving;                            // SV is writing: putChar goes to the file
    file saveFile;

    //********************************************************************************
    //* The IL: a word array built as the program starts (Build)
    //********************************************************************************

    uint[512] il;
    uint ilCount;
    Routine[260] routines;
    uint routineCount;

    //********************************************************************************
    //* Characters out and in
    //********************************************************************************

    putChar(byte c)
    {
        if (saving)
        {
            saveFile.Append(c);
            return;
        }
        IO.Write(char(c));
    }

    newLine()
    {
        putChar(LF);
    }

    putStr(string s)
    {
        foreach (var c in s) { putChar(byte(c)); }
    }

    byte getChar()
    {
        return byte(IO.Read());
    }

    //********************************************************************************
    //* checkInt: a Ctrl-C stops the program (true: stopped)
    //********************************************************************************

    bool checkInt()
    {
        if (IO.IsBreak())
        {
            progErr(eBRK);
            return true;
        }
        return false;
    }

    // port: after ESC, the rest of an escape sequence: ESC [ ... final or ESC O final (the
    // final character 0x40 or above), as int leaves it out
    skipEscape()
    {
        byte c = getChar();
        if ((c != byte('[')) && (c != byte('O'))) { return; }
        loop
        {
            c = getChar();
            if (c >= 0x40) { break; }
        }
    }

    // port: the line at lineInput in upper case, as int takes it, but for text in quotes and
    // the file name after LD, SV or CH (names keep their case). mode: 0 folding, 1 in quotes,
    // 2 in a file name (to a colon)
    foldLine()
    {
        byte mode = 0;
        uint y = lineInput;
        loop
        {
            byte c = mem[y];
            if (c == CR) { break; }
            if (mode == 1)
            {
                if (c == byte('"')) { mode = 0; }
            }
            else if (mode == 2)
            {
                if (c == byte(':')) { mode = 0; }
            }
            else if (c == byte('"'))
            {
                mode = 1;
            }
            else if ((c >= byte('a')) && (c <= byte('z')))
            {
                mem[y] = byte(c - 32);
            }
            else if ((c == 32) && (y >= lineInput + 2))
            {
                byte before = (y == lineInput + 2) ? 0 : mem[y - 3];
                if ((before < byte('A')) || (before > byte('Z')))
                {
                    uint w = (uint(mem[y - 2]) << 8) | mem[y - 1];
                    if ((w == 0x4C44) || (w == 0x5356) || (w == 0x4348)) { mode = 2; }
                }
            }
            y++;
        }
    }

    //********************************************************************************
    //* getLine: a line into lineInput, CR terminated, after the prompt; simple editing
    //********************************************************************************

    getLine(byte prompt)
    {
        if (feeding)
        {
            if (feedLine()) { return; }
        }
        else if ((feedExit == 2) && (runMod == 0))
        {
            quit = true;                    // "gibl NAME": its program has run
            mem[lineInput] = CR;
            return;
        }
        uint iLen;
        loop
        {
            putChar(prompt);
            iLen = 0;
            loop
            {
                byte c = getChar();
                if (c == 3)                 // Ctrl-C: abandon the line
                {
                    putStr("\\\n");
                    break;
                }
                if (c == 4)                 // port: Ctrl-D on an empty line leaves
                {
                    if (iLen != 0) { continue; }
                    quit = true;
                    mem[lineInput] = CR;
                    return;
                }
                if (c == 27)                // port: an escape sequence (an arrow key, Delete) is left out
                {
                    skipEscape();
                    continue;
                }
                if ((c == 8) || (c == 127)) // backspace or DEL
                {
                    if (iLen != 0)
                    {
                        putStr("\b \b");
                        iLen--;
                    }
                    continue;
                }
                if (c > 127) { continue; }
                if ((c == CR) || (c == LF))
                {
                    mem[lineInput + iLen] = CR;
                    newLine();
                    return;
                }
                if (c < 32) { continue; }
                if (iLen == maxLen - 1) { continue; }
                mem[lineInput + iLen] = c;
                putChar(c);
                iLen++;
            }
        }
    }

    //********************************************************************************
    //* Files (port): text, a line to a line; LD and CH type a file in
    //********************************************************************************

    bool loadText()
    {
        if (!File.Exists(nameBuf)) { return false; }
        long size = File.GetSize(nameBuf);
        if ((size > 0xFFFF) || (long(MemorySize) - size < long(top))) { return false; }   // no room
        feedText = FileText.ReadAllText(nameBuf);
        feedPos = 0;
        feeding = true;
        return true;
    }

    // the next line of the file, as if typed: false at its end (after RUN, for CH and "gibl NAME")
    bool feedLine()
    {
        uint iLen = 0;
        uint n = feedText.Length;
        loop
        {
            if (feedPos >= n)
            {
                if (iLen != 0) { break; }       // a last line with no line end
                feeding = false;
                if (!feedRun) { return false; }
                feedRun = false;
                if (feedExit != 0) { feedExit = 2; }
                mem[lineInput] = byte('R');
                mem[lineInput + 1] = byte('U');
                mem[lineInput + 2] = byte('N');
                mem[lineInput + 3] = CR;
                return true;
            }
            byte c = byte(feedText[feedPos]);
            feedPos++;
            if (c == LF) { break; }
            if (c == CR)
            {
                if ((feedPos < n) && (byte(feedText[feedPos]) == LF)) { feedPos++; }
                break;
            }
            if ((c < 32) || (c >= 127)) { continue; }
            if (iLen == maxLen - 1) { continue; }
            mem[lineInput + iLen] = c;
            iLen++;
        }
        mem[lineInput + iLen] = CR;
        return true;
    }

    // ".bas" added to a name with no dot; false if that would not fit
    bool addBas()
    {
        foreach (var c in nameBuf)
        {
            if (c == '.') { return true; }
        }
        if (nameBuf.Length >= nameMax - 4) { return false; }
        nameBuf = nameBuf + ".bas";
        return true;
    }

    getName()
    {
        skipSpaces();
        nameBuf = "";
        loop
        {
            byte c = mem[cursor];
            if ((c == 32) || (c == byte(':')) || (c == CR)) { break; }
            if (nameBuf.Length == nameMax - 1) { syntaxErr(); return; }
            nameBuf = nameBuf + char(c);
            cursor++;
        }
        if ((nameBuf.Length == 0) || !addBas()) { syntaxErr(); }
    }

    doLd()
    {
        if (!loadText()) { progErr(eFILE); }
    }

    doCh()
    {
        if (!loadText()) { progErr(eFILE); return; }
        feedRun = true;
    }

    doSv()
    {
        saveFile = File.Create(nameBuf);
        if (!saveFile.IsValid()) { progErr(eFILE); return; }
        uint savedCursor = cursor;
        uint width = variables[0];
        variables[0] = 0;
        saving = true;
        resetCursor();
        loop
        {
            byte h = mem[cursor];
            if ((h & 0x80) != 0) { break; }
            regA = (uint(h) << 8) | mem[cursor + 1];
            pDec();
            uint y = 3;
            loop
            {
                byte c = mem[cursor + y];
                if (c == CR) { break; }
                putChar(c);
                y++;
            }
            newLine();
            cursor = cursor + y + 1;
        }
        saving = false;
        variables[0] = width;
        cursor = savedCursor;
        saveFile.Flush();
    }

    string lastPart(string path)
    {
        uint n = path.Length;
        if ((n > 1) && (path[n - 1] == '/')) { n--; }
        uint start = n;
        while ((start > 0) && (path[start - 1] != '/')) { start--; }
        return path.Substring(start, n - start);
    }

    doDir()
    {
        directory d = Directory.Open(System.CurrentDirectory);
        uint count = d.GetDirectoryCount();
        for (uint i = 0; i < count; i++)
        {
            putStr(lastPart(d.GetDirectory(i)) + "/");
            newLine();
        }
        count = d.GetFileCount();
        for (uint i = 0; i < count; i++)
        {
            putStr(lastPart(d.GetFile(i)));
            newLine();
        }
    }

    //********************************************************************************
    //* The timer (port): !160 is the BIOS's clock in centiseconds since it was set
    //********************************************************************************

    uint centiSeconds()
    {
        return uint((Time.Millis / 10) & 0xFFFF);
    }

    //********************************************************************************
    //* ilExec: the IL interpreter
    //********************************************************************************

    ilExec()
    {
        loop
        {
            uint w = il[pc];
            pc++;
            if (w < testBit)
            {
                // a routine
                routines[w]();
                if (quit) { break; }
                continue;
            }
            uint target = w & codeMask;
            if ((w & testBit) != 0)
            {
                // a string test: the string follows, its last character's top bit set; a test that
                // fails to another test goes straight on to it (the spaces are skipped already)
                while (mem[cursor] == 32) { cursor++; }
                uint p = pc;
                uint m = cursor;
                loop
                {
                    uint c = il[p];
                    if ((c & 0x7F) != mem[m])
                    {
                        p = target;         // failed
                        w = il[p];
                        if ((w < testBit) || (w >= jmpBit)) { pc = p; break; }
                        p++;
                        target = w & codeMask;
                        m = cursor;
                        continue;
                    }
                    p++;
                    m++;
                    if ((c & 0x80) != 0)
                    {
                        cursor = m;
                        pc = p;
                        break;
                    }
                }
                continue;
            }
            if ((w & callBit) != 0)
            {
                if (pcPtr == pcStackSize)
                {
                    progErr(eNEST);         // as his: this error leaves GIBL
                    break;
                }
                pcStack[pcPtr] = pc;
                pcPtr++;
            }
            pc = target;
        }
    }

    ilReturn()
    {
        pcPtr--;
        pc = pcStack[pcPtr];
    }

    // the fail word after testVar's and testNum's
    testFail()
    {
        pc = il[pc];
    }

    skipSpaces()
    {
        while (mem[cursor] == 32) { cursor++; }
    }

    //********************************************************************************
    //* testVar: a variable @ to Z: its index pushed, else the fail address
    //********************************************************************************

    testVar()
    {
        while (mem[cursor] == 32) { cursor++; }
        byte c = mem[cursor];
        if ((c < byte('@')) || (c > byte('Z'))) { testFail(); return; }
        byte next = mem[cursor + 1];
        if ((next >= byte('@')) && (next < byte('Z'))) { testFail(); return; }   // a keyword
        cursor++;
        arith[arithPtr] = c & 0x1F;
        arithPtr++;
        pc++;
    }

    //********************************************************************************
    //* testNum: a number pushed, else the fail address
    //********************************************************************************

    testNum()
    {
        while (mem[cursor] == 32) { cursor++; }
        byte c = mem[cursor];
        if ((c < byte('0')) || (c > byte('9'))) { testFail(); return; }
        uint value = 0;
        loop
        {
            if (value > 3276) { progErr(eVALU); return; }
            value = value * 10 + (c & 0x0F);
            if (value > 32767) { progErr(eVALU); return; }
            cursor++;
            c = mem[cursor];
            if ((c < byte('0')) || (c > byte('9'))) { break; }
        }
        arith[arithPtr] = value;
        arithPtr++;
        pc++;
    }

    //********************************************************************************
    //* ilUtils
    //********************************************************************************

    clear()
    {
        for (uint i = 0; i < 27; i++) { variables[i] = 0; }
        arithPtr = 0;
        doPtr = 0;
        sbrPtr = 0;
        forPtr = 0;
        runMod = 0;
        pcPtr = 0;
    }

    storeV()
    {
        arithPtr = arithPtr - 2;
        variables[arith[arithPtr]] = arith[arithPtr + 1];
    }

    loadV()
    {
        arith[arithPtr - 1] = variables[arith[arithPtr - 1]];
    }

    resetCursor()
    {
        cursor = osPage;
    }

    saveCursor()
    {
        svCursor = cursor;
    }

    restoreCursor()
    {
        cursor = svCursor;
    }

    popAE()
    {
        arithPtr--;
        regA = arith[arithPtr];
    }

    push(uint value)
    {
        arith[arithPtr] = value;
        arithPtr++;
    }

    push1()
    {
        push(1);
    }

    newProg()
    {
        resetCursor();
        mem[cursor] = 0xFF;
        top = cursor;
    }

    oldProg()
    {
        resetCursor();
        uint len = mem[cursor + 2];
        if (mem[cursor + ((len - 1) & 0xFF)] != CR)
        {
            progErr(eBAD);
            return;
        }
        mem[cursor] = 0;
        regA = 0xFFFF;
        findLine();
        top = cursor;
    }

    byte peekMem(uint address)
    {
        return (address < MemorySize) ? mem[address] : 0;
    }

    pokeMem(uint address, uint value)
    {
        if (address < MemorySize) { mem[address] = byte(value & 0xFF); }
    }

    pokeByte()
    {
        arithPtr = arithPtr - 2;
        pokeMem(arith[arithPtr], arith[arithPtr + 1]);
    }

    pokeWord()
    {
        arithPtr = arithPtr - 2;
        uint address = arith[arithPtr];
        uint value = arith[arithPtr + 1];
        pokeMem(address, value);
        pokeMem(wAdd(address, 1), value >> 8);
        if (address == timerWord)
        {
            timerBase = wSub(centiSeconds(), value);     // !160 = n starts the timer at n
        }
    }

    peekByte()
    {
        arith[arithPtr - 1] = peekMem(arith[arithPtr - 1]);
    }

    peekWord()
    {
        uint address = arith[arithPtr - 1];
        if (address == timerWord)
        {
            arith[arithPtr - 1] = wSub(centiSeconds(), timerBase);
            return;
        }
        arith[arithPtr - 1] = uint(peekMem(address)) | (uint(peekMem(wAdd(address, 1))) << 8);
    }

    comment()
    {
        while (mem[cursor] != CR) { cursor++; }
    }

    getTop()
    {
        push(top + 1);
    }

    getPage()
    {
        push(osPage);
    }

    getHex()
    {
        uint value = 0;
        uint digits = 0;
        loop
        {
            byte c = mem[cursor];
            uint d;
            if ((c >= byte('A')) && (c <= byte('F'))) { d = c - 55; }
            else if ((c >= byte('0')) && (c <= byte('9'))) { d = c & 0x0F; }
            else { break; }
            value = (value << 4) | d;
            digits++;
            cursor++;
        }
        if (digits == 0)
        {
            progErr(eSNTX);
            return;
        }
        push(value);
    }

    runMode()
    {
        if (runMod == 0) { progErr(eSTMT); }
    }

    callML()
    {
        // port: no machine code to call
    }

    //********************************************************************************
    //* flow
    //********************************************************************************

    stmtDone()
    {
        skipSpaces();
        byte c = mem[cursor];
        if (c == CR) { return; }
        if (c == byte(':'))
        {
            cursor++;
            return;
        }
        progErr(eCHAR);
    }

    stmtNext()
    {
        if (runMod == 0)
        {
            progFin();
            return;
        }
        if (mem[cursor] == CR)
        {
            byte h = mem[cursor + 1];
            if ((h & 0x80) != 0)
            {
                progFin();
                return;
            }
            hiLine = h;
            loLine = mem[cursor + 2];
            cursor = cursor + 4;
        }
        pc = ilStatement;
    }

    progFin()
    {
        runMod = 0;
        pc = ilStart;
    }

    progStart()
    {
        resetCursor();
        byte h = mem[cursor];
        if ((h & 0x80) != 0)
        {
            progFin();
            return;
        }
        hiLine = h;
        loLine = mem[cursor + 1];
        cursor = cursor + 3;
        runMod = 1;
    }

    //********************************************************************************
    //* GOTO, GOSUB, DO...UNTIL, FOR...NEXT, IF
    //********************************************************************************

    doGoto()
    {
        if (checkInt()) { return; }
        if ((findlFlag & 0x80) != 0)
        {
            progErr(eNOGO);
            return;
        }
        hiLine = mem[cursor];
        runMod = 1;
        loLine = mem[cursor + 1];
        cursor = cursor + 3;
        pc = ilStatement;
    }

    saveDo()
    {
        if (doPtr == doStackSize)
        {
            progErr(eNEST);
            return;
        }
        doStack[doPtr] = cursor;
        doPtr++;
    }

    until()
    {
        if (checkInt()) { return; }
        if (doPtr == 0)
        {
            progErr(eUNTL);
            return;
        }
        if (regA == 0)
        {
            cursor = doStack[doPtr - 1];        // false: do the loop again
            return;
        }
        doPtr--;
    }

    saveSub()
    {
        if (sbrPtr == sbrStackSize)
        {
            progErr(eNEST);
            return;
        }
        sbrStack[sbrPtr] = cursor;
        sbrImmediate[sbrPtr] = (runMod == 0);
        sbrPtr++;
    }

    returnSub()
    {
        if (sbrPtr == 0)
        {
            progErr(eRTRN);
            return;
        }
        sbrPtr--;
        cursor = sbrStack[sbrPtr];
        if (sbrImmediate[sbrPtr])
        {
            runMod = 0;                         // the GOSUB was typed at the prompt
        }
    }

    saveFor()
    {
        if (forPtr == forStackSize)
        {
            progErr(eNEST);
            return;
        }
        // the variable's index, its value, the limit, the step
        forVariable[forPtr] = byte(arith[arithPtr - 4]);
        forLimit[forPtr] = arith[arithPtr - 2];
        forStep[forPtr] = arith[arithPtr - 1];
        forCursor[forPtr] = cursor;
        forPtr++;
        arithPtr = arithPtr - 2;                // the index and the value stay, for storeV
    }

    nextV()
    {
        if (forPtr == 0)
        {
            progErr(eNEXT);
            return;
        }
        uint f = forPtr - 1;
        uint index = arith[arithPtr - 1];
        if (index != forVariable[f])
        {
            progErr(eFOR);
            return;
        }
        arithPtr--;
        uint step = forStep[f];
        uint value = wAdd(variables[index], step);
        variables[index] = value;
        uint limit = forLimit[f];
        if ((step & 0x8000) != 0)
        {
            // a negative step: the two inverted, so that the greater-than test works
            value = value ^ 0xFFFF;
            limit = limit ^ 0xFFFF;
        }
        arith[arithPtr] = value;
        arith[arithPtr + 1] = limit;
        arithPtr = arithPtr + 2;
    }

    nextV1()
    {
        if (checkInt()) { return; }
        if ((regA & 0xFF) == 0)
        {
            cursor = forCursor[forPtr - 1];     // not past the limit: again
            return;
        }
        forPtr--;
    }

    doIF()
    {
        if (regA != 0) { return; }
        // false: to the end of the line, then the next statement
        while (mem[cursor] != CR) { cursor++; }
        stmtNext();
    }

    //********************************************************************************
    //* findLine: the line numbered regA, or the one after where it would be
    //********************************************************************************

    findLine()
    {
        resetCursor();
        byte aH = byte(regA >> 8);
        byte aL = byte(regA & 0xFF);
        loop
        {
            byte h = mem[cursor];
            if ((h & 0x80) != 0) { break; }
            byte l = mem[cursor + 1];
            if ((h == aH) && (l == aL))
            {
                findlFlag = 0;
                return;
            }
            if (aH < h) { break; }
            if ((aH == h) && (aL < l)) { break; }
            cursor = cursor + mem[cursor + 2];
        }
        findlFlag = 0x80;
    }

    //********************************************************************************
    //* errors
    //********************************************************************************

    syntaxErr()
    {
        progErr(eSNTX);
    }

    progErr(byte code)
    {
        newLine();
        uint at = code * 4;
        for (uint i = 0; i < 4; i++)
        {
            char c = errorNames[at + i];
            if (c != ' ') { putChar(byte(c)); }
        }
        if (code != eBRK) { putStr(" ERROR"); }
        if (runMod != 0)
        {
            putStr(" AT ");
            regA = (uint(hiLine) << 8) | loLine;
            pDec();
        }
        progFin();
    }

    //********************************************************************************
    //* arithmetic
    //********************************************************************************

    ADD()
    {
        uint b = arith[arithPtr - 1];
        uint a = arith[arithPtr - 2];
        uint r = wAdd(a, b);
        if ((((a ^ b) & 0x8000) == 0) && (((a ^ r) & 0x8000) != 0))
        {
            progErr(eVALU);
            return;
        }
        arithPtr--;
        arith[arithPtr - 1] = r;
    }

    SUB()
    {
        uint b = arith[arithPtr - 1];
        uint a = arith[arithPtr - 2];
        uint r = wSub(a, b);
        if ((((a ^ b) & 0x8000) != 0) && (((a ^ r) & 0x8000) != 0))
        {
            progErr(eVALU);
            return;
        }
        arithPtr--;
        arith[arithPtr - 1] = r;
    }

    // 16-bit arithmetic that wraps, as his: the rest is checked, for the VM's fused forms
    uint wAdd(uint a, uint b)
    {
        if (a > 0xFFFF - b) { return a - (0xFFFF - b) - 1; }
        return a + b;
    }

    uint wSub(uint a, uint b)
    {
        if (a >= b) { return a - b; }
        return (0xFFFF - b) + a + 1;
    }

    uint wNeg(uint a)
    {
        if (a == 0) { return 0; }
        return (0xFFFF - a) + 1;
    }

    // the top two made positive; the count of negatives
    byte fixSigns()
    {
        byte negatives = 0;
        uint b = arith[arithPtr - 1];
        if ((b & 0x8000) != 0)
        {
            arith[arithPtr - 1] = wNeg(b);
            negatives++;
        }
        uint a = arith[arithPtr - 2];
        if ((a & 0x8000) != 0)
        {
            arith[arithPtr - 2] = wNeg(a);
            negatives++;
        }
        return negatives;
    }

    MUL()
    {
        byte negatives = fixSigns();
        uint b = arith[arithPtr - 2];           // regB
        uint c = arith[arithPtr - 1];           // regC
        uint product = 0;
        loop
        {
            if (c == 0) { break; }
            bool bit = (c & 1) != 0;
            c = c >> 1;
            if (bit)
            {
                if (b > 0xFFFF - product)       // a carry out of 16 bits
                {
                    progErr(eVALU);
                    return;
                }
                product = product + b;
            }
            b = (b << 1) & 0xFFFF;
            if (b == 0) { break; }
        }
        if ((negatives & 1) != 0) { product = wNeg(product); }
        arithPtr--;
        arith[arithPtr - 1] = product;
    }

    NEG()
    {
        arith[arithPtr - 1] = wNeg(arith[arithPtr - 1]);
    }

    DIV()
    {
        byte negatives = fixSigns();
        uint b = arith[arithPtr - 1];
        if (b == 0)
        {
            progErr(eDIV0);
            return;
        }
        uint q = arith[arithPtr - 2] / b;
        if ((negatives & 1) != 0) { q = wNeg(q); }
        arithPtr--;
        arith[arithPtr - 1] = q;
    }

    MOD()
    {
        byte negatives = fixSigns();
        uint b = arith[arithPtr - 1];
        if (b == 0)
        {
            progErr(eDIV0);
            return;
        }
        uint r = arith[arithPtr - 2] % b;
        if ((negatives & 1) != 0) { r = wNeg(r); }
        arithPtr--;
        arith[arithPtr - 1] = r;
    }

    // his 8-bit steps: CLC, LDA #17, ADC rndX, STA rndX, ADC rndY, STA rndY, ASL A, ADC rndX,
    // TAY, EOR rndX; the low byte A, the high byte Y & 0x7F
    getRnd()
    {
        uint x = uint(rndX) + 17;
        rndX = byte(x & 0xFF);
        uint y = uint(rndY) + rndX + (x >> 8);
        rndY = byte(y & 0xFF);
        uint carry = (uint(rndY) >> 7) & 1;
        uint t = (((uint(rndY) << 1) & 0xFF) + rndX + carry) & 0xFF;
        push((t ^ rndX) | ((t & 0x7F) << 8));
    }

    seedRnd()
    {
        rndX = byte(regA & 0xFF);
        rndY = byte(regA >> 8);
    }

    //********************************************************************************
    //* relationals: each pushes 0 or 1 in place of the two and returns from the IL call
    //********************************************************************************

    pushResult(bool result)
    {
        arithPtr--;
        arith[arithPtr - 1] = result ? 1 : 0;
        ilReturn();
    }

    bool testEq()
    {
        return arith[arithPtr - 2] == arith[arithPtr - 1];
    }

    // fEQ 1, fLT 2: from s[1] - s[0], its sign the less-than
    byte multiCmp()
    {
        uint r = wSub(arith[arithPtr - 2], arith[arithPtr - 1]);
        byte cmp = 0;
        if (r == 0) { cmp = 1; }
        if ((r & 0x8000) != 0) { cmp = cmp | 2; }
        return cmp;
    }

    NEQ() { pushResult(!testEq()); }
    EQ()  { pushResult(testEq()); }
    LSS() { pushResult((multiCmp() & 3) == 2); }
    LEQ() { pushResult((multiCmp() & 3) != 0); }
    GTR() { pushResult((multiCmp() & 3) == 0); }
    GEQ() { pushResult((multiCmp() & 2) == 0); }

    //********************************************************************************
    //* logic: AND, OR and EOR keep the left side's high byte (his code); NOT is logical
    //********************************************************************************

    andOP()
    {
        uint b = arith[arithPtr - 1];
        uint a = arith[arithPtr - 2];
        arithPtr--;
        arith[arithPtr - 1] = (a & 0xFF00) | ((a & b) & 0xFF);
    }

    orOP()
    {
        uint b = arith[arithPtr - 1];
        uint a = arith[arithPtr - 2];
        arithPtr--;
        arith[arithPtr - 1] = (a & 0xFF00) | ((a | b) & 0xFF);
    }

    eorOP()
    {
        uint b = arith[arithPtr - 1];
        uint a = arith[arithPtr - 2];
        arithPtr--;
        arith[arithPtr - 1] = (a & 0xFF00) | ((a ^ b) & 0xFF);
    }

    notOP()
    {
        arith[arithPtr - 1] = (arith[arithPtr - 1] == 0) ? 1 : 0;
    }

    //********************************************************************************
    //* strings
    //********************************************************************************

    putString()
    {
        uint to = regA;
        loop
        {
            byte c = mem[cursor];
            cursor++;
            if (c == byte('"')) { break; }
            if (c == CR)
            {
                progErr(eEND);
                return;
            }
            pokeMem(to, c);
            to = wAdd(to, 1);
        }
        pokeMem(to, CR);
    }

    moveString()
    {
        uint to = arith[arithPtr - 2];
        uint from = arith[arithPtr - 1];
        arithPtr = arithPtr - 2;
        for (uint y = 0; y < 256; y++)
        {
            byte c = peekMem(wAdd(from, y));
            pokeMem(wAdd(to, y), c);
            if (c == CR) { break; }
        }
    }

    iString()
    {
        uint y = 0;
        loop
        {
            byte c = mem[cursor + y];
            pokeMem(wAdd(regA, y), c);
            if (c == CR) { break; }
            y++;
        }
    }

    //********************************************************************************
    //* input
    //********************************************************************************

    doGetChar()
    {
        uint c = getChar();
        push(c | (c << 8));
    }

    doGetLine()
    {
        getLine((runMod != 0) ? byte('?') : byte('>'));
        if (runMod == 0) { foldLine(); }
        cursor = lineInput;
    }

    //********************************************************************************
    //* print
    //********************************************************************************

    // regA as a signed decimal, in @ + 1 columns (at least)
    pDec()
    {
        uint v = regA;
        if ((v & 0x8000) != 0)
        {
            v = wNeg(v);
            putChar(byte('-'));
        }
        int num = int(variables[0] & 0x7F);
        byte[6] digits;
        uint count = 0;
        loop
        {
            digits[count] = byte(48 + v % 10);
            count++;
            num--;
            v = v / 10;
            if (v == 0) { break; }
        }
        while (num >= 0)
        {
            putChar(32);
            num--;
        }
        while (count > 0)
        {
            count--;
            putChar(digits[count]);
        }
    }

    pDecTop()
    {
        pDec();
    }

    putHex(uint nibble)
    {
        nibble = nibble & 0x0F;
        putChar((nibble < 10) ? byte(48 + nibble) : byte(55 + nibble));
    }

    pHex()
    {
        putHex(regA >> 12);
        putHex(regA >> 8);
        putHex(regA >> 4);
        putHex(regA);
    }

    pStringV()
    {
        for (uint y = 0; y < 256; y++)
        {
            byte c = peekMem(wAdd(regA, y));
            if ((c == 0) || (c == CR)) { break; }
            putChar(c);
        }
    }

    pStringP()
    {
        loop
        {
            byte c = mem[cursor];
            if (c == byte('"'))
            {
                cursor++;
                return;
            }
            if (c == CR)
            {
                progErr(eEND);
                return;
            }
            putChar(c);
            cursor++;
        }
    }

    vdu()
    {
        putChar(byte(regA & 0xFF));
    }

    //********************************************************************************
    //* listProg: the whole program
    //********************************************************************************

    listProg()
    {
        resetCursor();
        variables[0] = (variables[0] & 0xFF00) | 4;     // the print width: five columns
        loop
        {
            byte h = mem[cursor];
            if ((h & 0x80) != 0) { return; }
            regA = (uint(h) << 8) | mem[cursor + 1];
            pDec();
            putChar(32);
            uint y = 3;
            loop
            {
                byte c = mem[cursor + y];
                if (c == CR) { break; }
                putChar(c);
                y++;
            }
            newLine();
            cursor = cursor + y + 1;
        }
    }

    //********************************************************************************
    //* editor: insert, replace or delete the line regA; svCursor is the typed text,
    //*	cursor the insertion point (findLine)
    //********************************************************************************

    editor()
    {
        loLine = byte(regA & 0xFF);
        hiLine = byte(regA >> 8);
        uint length = 4;
        uint y = 0;
        while (mem[svCursor + y] != CR)
        {
            length++;
            y++;
        }
        length = length & 0xFF;
        if (length == 4)
        {
            if ((findlFlag & 0x80) != 0) { return; }    // deleting a line that is not there
            deleteLine();
            return;
        }
        if ((findlFlag & 0x80) == 0) { deleteLine(); }
        insertNew(length);
    }

    insertNew(uint length)
    {
        uint from = top;
        uint to = top + length;
        top = to;
        loop
        {
            pokeMem(to, peekMem(from));
            if (from == cursor) { break; }
            from--;
            to--;
        }
        mem[cursor] = hiLine;
        mem[cursor + 1] = loLine;
        mem[cursor + 2] = byte(length);
        uint at = cursor + 3;
        uint n = length - 4;
        for (uint i = 0; i <= n; i++)
        {
            pokeMem(at + i, mem[svCursor + i]);
        }
        cursor = at;
    }

    deleteLine()
    {
        uint from = cursor + mem[cursor + 2];
        uint to = cursor;
        loop
        {
            byte c = peekMem(from);
            pokeMem(to, c);
            if (c == 0xFF) { break; }
            from++;
            to++;
        }
        top = to;
    }

    //********************************************************************************
    //* The IL program, built as GIBL starts (port: his IL table, written with macros, as
    //*	calls: Do a routine, TStr a string test with its fail label, Jump, Call, TVar,
    //*	TNum and Here for a label). Each line is his, in his order.
    //********************************************************************************

    enum L
    {
        ilBegin, ilStart, prompt, prmpt1, tryList, tryClear, tryNew, tryOld, tryDir, tryLoad, trySave,
        tryRun, ilStatement, tryLet, tryPokeByte, tryPokeWord, tryIF, tryIf1, tryUntil, tryDo,
        tryGoto, tryGosub, gosCmn, tryReturn, tryNext, tryFor, forStep1, tryFor2, trySetRnd,
        tryDollar, tryDollar1, tryDollar2, tryPrint, tryPrint1, tryPrint2, tryPrint3, tryPrint3a,
        tryPrint4, prComma, tryPrint5, tryPrint6, printDone, tryVDU, tryVDU1, vduComma, vduDone,
        tryInput, tryInput0, tryInput1, tryInput2, tryEnd, tryCall, tryRem, tryChain, ilDoRun,
        synErr, relExp, rel1, rel2, rel3, rel4, rel5, gtrOP, expr, EX1, EX2, EX3, EX4, tryOR,
        tryEOR, retExp, term, t1, tryDiv, tryMod, tryAND, factor, tryNum, tryHexNum, tryBraCet,
        tryPeekB, tryPeekW, tryNot, tryGetChar, tryGetTop, tryGetPage, tryGetRnd, noFactor,
        Count,
    }

    uint[90] labelAt;
    bool[90] labelSet;
    uint[200] fixAt;
    byte[200] fixLabel;
    uint fixCount;

    uint ilStart;                           // the labels the routines go to
    uint ilStatement;

    emit(uint word)
    {
        il[ilCount] = word;
        ilCount++;
    }

    uint labelRef(L label)
    {
        uint n = uint(label);
        if (labelSet[n]) { return labelAt[n]; }
        fixAt[fixCount] = ilCount;
        fixLabel[fixCount] = byte(n);
        fixCount++;
        return 0;
    }

    Here(L label)
    {
        labelAt[uint(label)] = ilCount;
        labelSet[uint(label)] = true;
    }

    Do(Routine r)
    {
        routines[routineCount] = r;
        emit(routineCount);
        routineCount++;
    }

    TStr(L fail, string s)
    {
        emit(testBit | labelRef(fail));
        uint n = s.Length;
        for (uint i = 0; i < n; i++)
        {
            uint c = byte(s[i]);
            if (i == n - 1) { c = c | 0x80; }
            emit(c);
        }
    }

    Jump(L label) { emit(jmpBit | labelRef(label)); }
    Call(L label) { emit(callBit | labelRef(label)); }
    TVar(L fail) { Do(testVar); emit(labelRef(fail)); }
    TNum(L fail) { Do(testNum); emit(labelRef(fail)); }

    Build()
    {
        Here(L.ilBegin);    Do(clear); Do(newProg);                         // ilBegin: do clear,newProg ; And fall into ...
        Here(L.ilStart);    Do(newLine);                                    // ilStart: do newLine
        Here(L.prompt);     Do(doGetLine);                                  // prompt: do doGetLine
                            TStr(L.prmpt1, "\r");                           // testCR prmpt1 ; Empty line?
                            Jump(L.prompt);                                 // jump prompt ; ... loop back if-so.
        Here(L.prmpt1);     TNum(L.tryList);                                // prmpt1: tNum tryList ; Start with a number?
                            Do(saveCursor); Do(popAE); Do(findLine); Do(editor);   // do saveCursor,popAE,findLine,editor
                            Jump(L.prompt);                                 // jump prompt
        Here(L.tryList);    TStr(L.tryRun, "LIST");                         // tryList: tStr tryRun, "LIST"
                            Do(resetCursor);                                // do resetCursor
                            Do(listProg);                                   // do listProg
                            Jump(L.ilStart);                                // jump ilStart
        Here(L.tryClear);   TStr(L.tryNew, "CLEAR");                        // tryClear: tStr tryNew, "CLEAR"
                            Do(stmtDone); Do(clear); Do(stmtNext);          // do stmtDone,clear,stmtNext
        Here(L.tryNew);     TStr(L.tryOld, "NEW");                          // tryNew: tStr tryOld, "NEW"
                            Do(newProg); Do(stmtNext);                      // do newProg,stmtNext
        Here(L.tryOld);     TStr(L.tryDir, "OLD");                          // tryOld: tStr tryDir, "OLD"
                            Do(oldProg); Do(stmtNext);                      // do oldProg,stmtNext
        Here(L.tryDir);     TStr(L.tryLoad, "DIR");                         // tryDir: tStr tryLoad, "DIR"
                            Do(doDir); Do(stmtNext);                        // do doDir,stmtNext
        Here(L.tryLoad);    TStr(L.trySave, "LD");                          // tryLoad: tStr trySave, "LD"
                            Do(getName);                                    // port: a file name (his: tNum synErr)
                            Do(doLd); Do(stmtDone); Do(stmtNext);           // do doLd,stmtDone,(port: no oldProg)stmtNext
        Here(L.trySave);    TStr(L.ilStatement, "SV");                      // trySave: tStr ilStatement, "SV"
                            Do(getName);                                    // port: a file name
                            Do(doSv); Do(stmtDone); Do(stmtNext);           // do doSv,stmtDone,stmtNext
        Here(L.tryRun);     TStr(L.tryClear, "RUN");                        // tryRun: tStr tryClear, "RUN"
                            Do(clear); Do(progStart);                       // do clear,progStart ; fall into ...

        Here(L.ilStatement); TStr(L.tryLet, "LET");                         // ilStatement: tStr tryLet, "LET"
        Here(L.tryLet);     TVar(L.tryPokeByte);                            // tryLet: tVar tryPokeByte
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            Call(L.relExp);                                 // call relExp
                            Do(storeV); Do(stmtDone); Do(stmtNext);         // do storeV,stmtDone,stmtNext
        Here(L.tryPokeByte); TStr(L.tryPokeWord, "?");                      // tryPokeByte: tStr tryPokeWord, "?"
                            Call(L.factor);                                 // call factor
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            Call(L.relExp);                                 // call relExp
                            Do(pokeByte); Do(stmtDone); Do(stmtNext);       // do pokeByte,stmtDone,stmtNext
        Here(L.tryPokeWord); TStr(L.tryIF, "!");                            // tryPokeWord: tStr tryIF, "!"
                            Call(L.factor);                                 // call factor
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            Call(L.relExp);                                 // call relExp
                            Do(pokeWord); Do(stmtDone); Do(stmtNext);       // do pokeWord,stmtDone,stmtNext
        Here(L.tryIF);      TStr(L.tryUntil, "IF");                         // tryIF: tStr tryUntil, "IF"
                            Call(L.relExp);                                 // call relExp
                            TStr(L.tryIf1, "THEN");                         // tStr tryIf1, "THEN" ; Optional THEN
        Here(L.tryIf1);     Do(popAE); Do(doIF);                            // tryIf1: do popAE,doIF
                            Jump(L.ilStatement);                            // jump ilStatement
        Here(L.tryUntil);   TStr(L.tryDo, "UNTIL");                         // tryUntil: tStr tryDo, "UNTIL"
                            Do(runMode);                                    // do runMode ; Run-time only
                            Call(L.relExp);                                 // call relExp
                            Do(stmtDone); Do(popAE); Do(until); Do(stmtNext);   // do stmtDone,popAE,until,stmtNext
        Here(L.tryDo);      TStr(L.tryGoto, "DO");                          // tryDo: tStr tryGoto, "DO"
                            Do(runMode); Do(stmtDone); Do(saveDo); Do(stmtNext);    // do runMode,stmtDone,saveDo,stmtNext
        Here(L.tryGoto);    TStr(L.tryReturn, "GO");                        // tryGoto: tStr tryReturn, "GO"
                            TStr(L.tryGosub, "TO");                         // tStr tryGosub, "TO"
                            Call(L.relExp);                                 // call relExp
                            Do(stmtDone);                                   // do stmtDone
                            Jump(L.gosCmn);                                 // jump gosCmn
        Here(L.tryGosub);   TStr(L.synErr, "SUB");                          // tryGosub: tStr synErr, "SUB"
                            Call(L.relExp);                                 // call relExp
                            Do(stmtDone); Do(saveSub);                      // do stmtDone,saveSub
        Here(L.gosCmn);     Do(popAE); Do(findLine); Do(doGoto); Do(stmtNext);  // gosCmn: do popAE,findLine,doGoto,stmtNext
        Here(L.tryReturn);  TStr(L.tryNext, "RETURN");                      // tryReturn: tStr tryNext, "RETURN"
                            Do(stmtDone); Do(returnSub); Do(stmtNext);      // do stmtDone,returnSub,stmtNext
        Here(L.tryNext);    TStr(L.tryFor, "NEXT");                         // tryNext: tStr tryFor, "NEXT"
                            Do(runMode);                                    // do runMode
                            TVar(L.synErr);                                 // tVar synErr
                            Do(stmtDone); Do(nextV);                        // do stmtDone,nextV
                            Call(L.gtrOP);                                  // call gtrOP
                            Do(popAE); Do(nextV1); Do(stmtNext);            // do popAE, nextV1,stmtNext
        Here(L.tryFor);     TStr(L.trySetRnd, "FOR");                       // tryFor: tStr trySetRnd, "FOR"
                            Do(runMode);                                    // do runMode
                            TVar(L.synErr);                                 // tVar synErr
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            Call(L.relExp);                                 // call relExp ; Value
                            TStr(L.synErr, "TO");                           // tStr synErr, "TO"
                            Call(L.relExp);                                 // call relExp ; Limit
                            TStr(L.forStep1, "STEP");                       // tStr forStep1, "STEP"
                            Call(L.relExp);                                 // call relExp
                            Jump(L.tryFor2);                                // jump tryFor2
        Here(L.forStep1);   Do(push1);                                      // forStep1: do push1
        Here(L.tryFor2);    Do(stmtDone); Do(saveFor); Do(storeV); Do(stmtNext);    // tryFor2: do stmtDone,saveFor,storeV,stmtNext
        Here(L.trySetRnd);  TStr(L.tryDollar, "RND");                       // trySetRnd: tStr tryDollar, "RND"
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            Call(L.relExp);                                 // call relExp
                            Do(stmtDone); Do(popAE); Do(seedRnd); Do(stmtNext);     // do stmtDone,popAE,seedRnd,stmtNext
        Here(L.tryDollar);  TStr(L.tryPrint, "$");                          // tryDollar: tStr tryPrint, "$"
                            Call(L.factor);                                 // call factor
                            TStr(L.synErr, "=");                            // tStr synErr, "="
                            TStr(L.tryDollar1, "\"");                       // tStr tryDollar1, "\""
                            Do(popAE); Do(putString);                       // do popAE,putString
                            Jump(L.tryDollar2);                             // jump tryDollar2
        Here(L.tryDollar1); TStr(L.synErr, "$");                            // tryDollar1: tStr synErr, "$"
                            Call(L.factor);                                 // call factor
                            Do(moveString);                                 // do moveString
        Here(L.tryDollar2); Do(stmtDone); Do(stmtNext);                     // tryDollar2: do stmtDone,stmtNext

        Here(L.tryPrint);   TStr(L.tryVDU, "PR");                           // tryPrint: tStr tryVDU, "PR"
                            TStr(L.tryPrint1, "INT");                       // tStr tryPrint1, "INT"
        Here(L.tryPrint1);  TStr(L.tryPrint2, "\"");                        // tryPrint1: tStr tryPrint2, "\""
                            Do(pStringP);                                   // do pStringP
                            Jump(L.prComma);                                // jump prComma
        Here(L.tryPrint2);  TStr(L.tryPrint3, "$");                         // tryPrint2: tStr tryPrint3, "$"
                            Call(L.factor);                                 // call factor
                            Do(popAE); Do(pStringV);                        // do popAE,pStringV
                            Jump(L.prComma);                                // jump prComma
        Here(L.tryPrint3);  TStr(L.tryPrint3a, "~");                        // tryPrint3: tStr tryPrint3a, "~"
                            Call(L.relExp);                                 // call relExp
                            Do(popAE); Do(pHex);                            // do popAE,pHex
                            Jump(L.prComma);                                // jump prComma
        Here(L.tryPrint3a);                                                 // tryPrint3a:
        Here(L.tryPrint4);  Call(L.relExp);                                 // tryPrint4: call relExp
                            Do(popAE); Do(pDecTop);                         // do popAE,pDec
        Here(L.prComma);    TStr(L.tryPrint5, ",");                         // prComma: tStr tryPrint5, ","
                            Jump(L.tryPrint1);                              // jump tryPrint1
        Here(L.tryPrint5);  TStr(L.tryPrint6, ";");                         // tryPrint5: tStr tryPrint6, ";"
                            Jump(L.printDone);                              // jump printDone
        Here(L.tryPrint6);  Do(newLine);                                    // tryPrint6: do newLine
        Here(L.printDone);  Do(stmtDone); Do(stmtNext);                     // printDone: do stmtDone,stmtNext

        Here(L.tryVDU);     TStr(L.tryInput, "VDU");                        // tryVDU: tStr tryInput, "VDU"
        Here(L.tryVDU1);    Call(L.relExp);                                 // tryVDU1: call relExp
                            Do(popAE); Do(vdu);                             // do popAE,vdu
        Here(L.vduComma);   TStr(L.vduDone, ",");                           // vduComma: tStr vduDone, ","
                            Jump(L.tryVDU1);                                // jump tryVDU1
        Here(L.vduDone);    Do(stmtDone); Do(stmtNext);                     // vduDone: do stmtDone,stmtNext

        Here(L.tryInput);   TStr(L.tryEnd, "INPUT");                        // tryInput: tStr tryEnd, "INPUT"
                            Do(runMode);                                    // do runMode
                            TVar(L.tryInput2);                              // tVar tryInput2
                            Do(saveCursor);                                 // do saveCursor
        Here(L.tryInput0);  Do(doGetLine);                                  // tryInput0: do doGetLine
                            TStr(L.tryInput1, "\r");                        // testCR tryInput1
                            Jump(L.tryInput0);                              // jump tryInput0
        Here(L.tryInput1);  Call(L.relExp);                                 // tryInput1: call relExp
                            Do(storeV); Do(restoreCursor); Do(stmtDone); Do(stmtNext);  // do storeV,restoreCursor,stmtDone,stmtNext
        Here(L.tryInput2);  TStr(L.synErr, "$");                            // tryInput2: tStr synErr, "$"
                            Call(L.factor);                                 // call factor
                            Do(saveCursor); Do(doGetLine); Do(popAE); Do(iString); Do(restoreCursor); Do(stmtDone); Do(stmtNext);
        Here(L.tryEnd);     TStr(L.tryCall, "END");                         // tryEnd: tStr tryCall, "END"
                            Do(stmtDone); Do(progFin);                      // do stmtDone,progFin
        Here(L.tryCall);    TStr(L.tryRem, "CALL");                         // tryCall: tStr tryRem, "CALL"
                            Call(L.factor);                                 // call factor
                            Do(popAE); Do(callML); Do(stmtDone); Do(stmtNext);  // do popAE,callML,stmtDone,stmtNext
        Here(L.tryRem);     TStr(L.tryChain, "REM");                        // tryRem: tStr :+, "REM"
                            Do(comment); Do(stmtNext);                      // do comment,stmtNext
        Here(L.tryChain);   TStr(L.synErr, "CH");                           // tryChain: tStr :+, "CH"
                            Do(getName);                                    // port: a file name
                            Do(doCh); Do(stmtDone); Do(stmtNext);           // port: doCh types the file in, then RUN
        Here(L.ilDoRun);    Do(oldProg);                                    // ilDoRun: do oldProg ; Auto-Run entry
                            Do(progStart);                                  // do progStart
                            Jump(L.ilStatement);                            // jump ilStatement
        Here(L.synErr);     Do(syntaxErr);                                  // synErr: do syntaxErr

        Here(L.relExp);     Call(L.expr);                                   // relExp: call expr
                            TStr(L.rel1, "=");                              // tStr rel1, "="
                            Call(L.expr);                                   // call expr
                            Do(EQ);                                         // do EQ ; ... with auto-return
        Here(L.rel1);       TStr(L.rel4, "<");                              // rel1: tStr rel4, "<"
                            TStr(L.rel2, "=");                              // tStr rel2, "="
                            Call(L.expr);                                   // call expr
                            Do(LEQ);                                        // do LEQ
        Here(L.rel2);       TStr(L.rel3, ">");                              // rel2: tStr rel3, ">"
                            Call(L.expr);                                   // call expr
                            Do(NEQ);                                        // do NEQ
        Here(L.rel3);       Call(L.expr);                                   // rel3: call expr
                            Do(LSS);                                        // do LSS
        Here(L.rel4);       TStr(L.retExp, ">");                            // rel4: tStr retExp, ">"
                            TStr(L.rel5, "=");                              // tStr rel5, "="
                            Call(L.expr);                                   // call expr
                            Do(GEQ);                                        // do GEQ
        Here(L.rel5);       Call(L.expr);                                   // rel5: call expr
        Here(L.gtrOP);      Do(GTR);                                        // gtrOP: do GTR

        Here(L.expr);       TStr(L.EX1, "-");                               // expr: tStr EX1, "-"
                            Call(L.term);                                   // call term
                            Do(NEG);                                        // do NEG
                            Jump(L.EX3);                                    // jump EX3
        Here(L.EX1);        TStr(L.EX2, "+");                               // EX1: tStr EX2, "+"
        Here(L.EX2);        Call(L.term);                                   // EX2: call term
        Here(L.EX3);        TStr(L.EX4, "+");                               // EX3: tStr EX4, "+"
                            Call(L.term);                                   // call term
                            Do(ADD);                                        // do ADD
                            Jump(L.EX3);                                    // jump EX3
        Here(L.EX4);        TStr(L.tryOR, "-");                             // EX4: tStr tryOR, "-"
                            Call(L.term);                                   // call term
                            Do(SUB);                                        // do SUB
                            Jump(L.EX3);                                    // jump EX3
        Here(L.tryOR);      TStr(L.tryEOR, "OR");                           // tryOR: tStr tryEOR, "OR"
                            Call(L.term);                                   // call term
                            Do(orOP);                                       // do orOP
                            Jump(L.EX3);                                    // jump EX3
        Here(L.tryEOR);     TStr(L.retExp, "EOR");                          // tryEOR: tStr retExp, "EOR"
                            Call(L.term);                                   // call term
                            Do(eorOP);                                      // do eorOP
                            Jump(L.EX3);                                    // jump EX3
        Here(L.retExp);     Do(ilReturn);                                   // retExp: do ilReturn

        Here(L.term);       Call(L.factor);                                 // term: call factor
        Here(L.t1);         TStr(L.tryDiv, "*");                            // t1: tStr tryDiv, "*"
                            Call(L.factor);                                 // call factor
                            Do(MUL);                                        // do MUL
                            Jump(L.t1);                                     // jump t1
        Here(L.tryDiv);     TStr(L.tryMod, "/");                            // tryDiv: tStr tryMod, "/"
                            Call(L.factor);                                 // call factor
                            Do(DIV);                                        // do DIV
                            Jump(L.t1);                                     // jump t1
        Here(L.tryMod);     TStr(L.tryAND, "%");                            // tryMod: tStr tryAND, "%"
                            Call(L.factor);                                 // call factor
                            Do(MOD);                                        // do MOD
                            Jump(L.t1);                                     // jump t1
        Here(L.tryAND);     TStr(L.retExp, "AND");                          // tryAND: tStr retExp, "AND"
                            Call(L.factor);                                 // call factor
                            Do(andOP);                                      // do andOP
                            Jump(L.t1);                                     // jump t1

        Here(L.factor);     TVar(L.tryNum);                                 // factor: tVar tryNum
                            Do(loadV); Do(ilReturn);                        // do loadV,ilReturn
        Here(L.tryNum);     TNum(L.tryHexNum);                              // tryNum: tNum tryHexNum
                            Do(ilReturn);                                   // do ilReturn
        Here(L.tryHexNum);  TStr(L.tryBraCet, "&");                         // tryHexNum: tStr tryBraCet, "&"
                            Do(getHex); Do(ilReturn);                       // do getHex,ilReturn
        Here(L.tryBraCet);  TStr(L.tryPeekB, "(");                          // tryBraCet: tStr tryPeekB, "("
                            Call(L.relExp);                                 // call relExp
                            TStr(L.synErr, ")");                            // tStr synErr, ")"
                            Do(ilReturn);                                   // do ilReturn
        Here(L.tryPeekB);   TStr(L.tryPeekW, "?");                          // tryPeekB: tStr tryPeekW, "?"
                            Call(L.factor);                                 // call factor
                            Do(peekByte); Do(ilReturn);                     // do peekByte,ilReturn
        Here(L.tryPeekW);   TStr(L.tryNot, "!");                            // tryPeekW: tStr tryNot, "!"
                            Call(L.factor);                                 // call factor
                            Do(peekWord); Do(ilReturn);                     // do peekWord,ilReturn
        Here(L.tryNot);     TStr(L.tryGetChar, "NOT");                      // tryNot: tStr tryGetChar, "NOT"
                            Call(L.factor);                                 // call factor
                            Do(notOP); Do(ilReturn);                        // do notOP,ilReturn
        Here(L.tryGetChar); TStr(L.tryGetTop, "GET");                       // tryGetChar: tStr tryGetTop, "GET"
                            Do(doGetChar); Do(ilReturn);                    // do doGetChar,ilReturn
        Here(L.tryGetTop);  TStr(L.tryGetPage, "TOP");                      // tryGetTop: tStr tryGetPage, "TOP"
                            Do(getTop); Do(ilReturn);                       // do getTop,ilReturn
        Here(L.tryGetPage); TStr(L.tryGetRnd, "PAGE");                      // tryGetPage: tStr tryGetRnd, "PAGE"
                            Do(getPage); Do(ilReturn);                      // do getPage,ilReturn
        Here(L.tryGetRnd);  TStr(L.noFactor, "RND");                        // tryGetRnd: tStr :+, "RND"
                            Do(getRnd); Do(ilReturn);                       // do getRnd,ilReturn
        Here(L.noFactor);   Jump(L.synErr);                                 // jump synErr

        // the forward references
        for (uint i = 0; i < fixCount; i++)
        {
            il[fixAt[i]] = il[fixAt[i]] | labelAt[fixLabel[i]];
        }
        ilStart = labelAt[uint(L.ilStart)];
        ilStatement = labelAt[uint(L.ilStatement)];
    }

    //********************************************************************************
    //* Start here: "gibl" starts at the > prompt; "gibl NAME" types the text file NAME in,
    //*	then RUN, and returns to the shell when the program ends.
    //********************************************************************************

    Hopper()
    {
        // Ctrl+C: his checkInt polls for it (BRK AT a line) and getLine reads it (a line
        // abandoned), so the VM's break handler, which stops the program, is disarmed
        Memory.WriteByte(breakVectorHigh, 0);
        Build();
        top = osPage;
        <string> arguments = System.Arguments;
        if (arguments.Count > 0)
        {
            nameBuf = arguments[0];
            if ((nameBuf.Length >= nameMax) || !addBas() || !loadText())
            {
                putStr("FILE ERROR\n");
                Diagnostics.SetError(2);        // said why: the shell says nothing more
                return;
            }
            feedRun = true;
            feedExit = 1;
        }
        if (!feeding) { putStr("GIBL: [v04]\n"); }
        pc = labelAt[uint(L.ilBegin)];
        ilExec();
    }
}

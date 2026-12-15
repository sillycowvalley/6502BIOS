unit Shell
{
    friend Hex;

    // The command shell (Docs/Shell.md): line editor, built-in commands, HEX upload
    // and program launching. State: S0..S7 (ZP 0x08, 0x09, 0x0E, 0x0F, 0x2C-0x2F).

    const string commands  = "hex\0mem\0format\0clear\0exit\0cd\0";
    const string binPrefix = "/bin/";
    const string vmName    = "vm";
    const string rootPath  = "/";

    const byte maxLine     = 63;

    Run()
    {
        LDA #(Messages.ClearScreen % 256)
        LDY #(Messages.ClearScreen / 256)
        Print.AY();
        LDA #(Messages.SystemReady % 256)
        LDY #(Messages.SystemReady / 256)
        Print.AY();
        showMemory();
        loop
        {
            // a break drops the queued lines up to one that starts with '!', which a break
            // keeps; a line that starts with '@' or '!' is quiet: no prompt and no echo
            // (readLine drops the '@' or '!', which are not name characters)
            if (BBS0, ZP.FLAGS) { Args.Break(); }  // Flag.Break
            LDA Buffers.ChainEnd
            if (NZ)
            {
                LDA Buffers.ChainBuffer     // ChainAt is 0 between lines
                CMP #'@'
                if (Z) { SMB4 ZP.FLAGS }    // Flag.Quiet
                CMP #'!'
                if (Z) { SMB4 ZP.FLAGS }
            }
            if (BBR4, ZP.FLAGS) { prompt(); }
            readLine();
            RMB4 ZP.FLAGS
            LDA Slots.ArgLength
            if (Z) { continue; }
            command();
            // whatever ran (or failed half way through loading), the heap and files start afresh
            LDA #(Address.UserMemory / 256)
            STA ZP.HEAPSTART
            Heap.Initialize();
            CFile.Initialize();
            LDA ZP.LastError                // the exit status: the error the line left, 0 for none
            STA Address.ExitStatus
            if (NZ)
            {
                CMP # ErrorID.Failed        // the program said why itself
                if (NZ) { Messages.ShowError(); }
                STZ ZP.LastError
            }
            if (BBS7, ZP.FLAGS) { break; }     // Flag.Exiting
        }
    }

    // The current folder's path, then " $ " (Ken's prompt: "/bin $ "; "? $ " when the path is too long).
    prompt()
    {
        LDA #(Address.GeneralBuffer % 256)
        STA ZP.IDXL
        LDA #(Address.GeneralBuffer / 256)
        STA ZP.IDXH
        STZ Address.GeneralBuffer       // no path if DirName fails (no card, not formatted)
        LDA #32
        File.DirName();
        STZ ZP.LastError
        LDA #(Address.GeneralBuffer % 256)
        LDY #(Address.GeneralBuffer / 256)
        Print.AY();
        LDA #(Messages.Prompt % 256)
        LDY #(Messages.Prompt / 256)
        Print.AY();
    }

    // Out: A = the next character typed, or of the chained line (Args.Chain) while one is
    // pending: its characters, then Enter.
    nextChar()
    {
        LDA Buffers.ChainEnd
        if (NZ)
        {
            LDY Slots.ChainAt
            INC Slots.ChainAt
            LDA Buffers.ChainBuffer, Y
            if (NZ) { return; }
            PHX
            Args.Drop();                // the first line is read: the next program queues ahead of the rest
            PLX
            LDA #0x0D
            return;
        }
        Serial.WaitForChar();
    }

    // Reads a command line into LineBuffer (words separated by one null), from the console or
    // the chained line, echoing it (not a quiet line).
    readLine()
    {
        LDX #0
        loop
        {
            nextChar();
            switch (A)
            {
                case 0x0D:
                case 0x0A:
                {
                    break;
                }
                case 0x03:
                {
                    LDX #0                  // Ctrl-C: abandon the line
                    break;
                }
                case 0x08:
                case 0x7F:
                {
                    CPX #0
                    if (NZ)
                    {
                        DEX
                        STZ Address.LineBuffer, X
                        LDA #0x08
                        Serial.WriteChar();
                        Print.Space();
                        LDA #0x08
                        Serial.WriteChar();
                    }
                }
                case 0x1B:
                {
                    // escape sequence (arrow keys ...): ESC [ ... final, or ESC O final
                    nextChar();
                    CMP #'['
                    if (Z)
                    {
                        skipToFinal();
                    }
                    else
                    {
                        CMP #'O'
                        if (Z) { skipToFinal(); }
                    }
                }
                default:
                {
                    CMP #' '
                    if (Z)
                    {
                        CPX #0
                        if (Z) { continue; }    // leading space
                        LDA Address.LineBuffer - 1, X
                        if (Z) { continue; }    // one separator is enough
                        LDA #0
                    }
                    else
                    {
                        CMP #'/'
                        if (NZ)
                        {
                            File.IsNameChar();
                            if (NC) { continue; }
                        }
                    }
                    CPX # maxLine
                    if (C) { continue; }        // line full
                    STA Address.LineBuffer, X
                    INX
                    CMP #0
                    if (Z) { LDA #' ' }
                    if (BBR4, ZP.FLAGS) { Serial.WriteChar(); }   // not Flag.Quiet
                }
            }
        }
        CPX #0
        if (NZ)
        {
            LDA Address.LineBuffer - 1, X
            if (Z) { DEX }              // no trailing separator
        }
        STZ Address.LineBuffer, X
        STX Slots.ArgLength
        if (BBS4, ZP.FLAGS) { return; }     // Flag.Quiet
        Print.NewLine();
    }

    skipToFinal()
    {
        loop
        {
            nextChar();
            CMP #0x40
            if (C) { break; }
        }
    }

    // Out: A = index of the command in 'commands', or 0xFF
    findCommand()
    {
        STZ Slots.S0
        LDY #0
        loop
        {
            LDA commands, Y
            if (Z)
            {
                LDA #0xFF
                return;
            }
            LDX #0
            loop
            {
                LDA commands, Y
                CMP Address.LineBuffer, X
                if (NZ) { break; }
                CMP #0
                if (Z)
                {
                    LDA Slots.S0
                    return;
                }
                INX
                INY
            }
            loop
            {
                LDA commands, Y
                INY
                CMP #0
                if (Z) { break; }
            }
            INC Slots.S0
        }
    }

    command()
    {
        findCommand();
        switch (A)
        {
            case 0:
            {
                Hex.Command();
            }
            case 1:
            {
                showMemory();
            }
            case 2:
            {
                LDA #(Messages.FormatDisk % 256)
                LDY #(Messages.FormatDisk / 256)
                confirm();
                if (C) { File.Format(); }
            }
            case 3:
            {
                LDA #(Messages.ClearScreen % 256)
                LDY #(Messages.ClearScreen / 256)
                Print.AY();
            }
            case 4:
            {
                SMB7 ZP.FLAGS           // Flag.Exiting
            }
            case 5:
            {
                LDA #1                  // cd folder; cd alone: the root
                Args.Get();
                if (NC)
                {
                    LDA #(rootPath % 256)
                    STA ZP.STRL
                    LDA #(rootPath / 256)
                    STA ZP.STRH
                }
                File.DirChange();
            }
            default:
            {
                runProgram();
            }
        }
    }

    // Out: STR = argument 1, C set; C clear (FilenameExpected) if there is none.
    nameArgument()
    {
        LDA #1
        Args.Get();
        if (C) { return; }
        LDA # ErrorID.FilenameExpected
        SysCalls.Error();
    }

    // A/Y = question. Prints it, reads a key and echoes it as typed. Out: C set for y or Y.
    confirm()
    {
        Print.AY();
        Serial.WaitForChar();
        Serial.WriteChar();
        File.ToUpper();
        PHA
        Print.NewLine();
        PLA
        CMP #'Y'
        CLC
        if (Z) { SEC }
    }

    showMemory()
    {
        LDA #(Messages.Memory % 256)
        LDY #(Messages.Memory / 256)
        Print.AY();
        Heap.Available();
        Print.Word();
        LDA #(Messages.BytesFree % 256)
        LDY #(Messages.BytesFree / 256)
        Print.AY();
        LDA #(Messages.Disk % 256)
        LDY #(Messages.Disk / 256)
        Print.AY();
        if (BBR1, ZP.FLAGS)             // no Flag.Disk
        {
            LDA #(Messages.NotFound % 256)
            LDY #(Messages.NotFound / 256)
            Print.AY();
            return;
        }
        File.FreeSpace();
        if (NC)
        {
            STZ ZP.LastError
            LDA #(Messages.NotFormatted % 256)
            LDY #(Messages.NotFormatted / 256)
            Print.AY();
            return;
        }
        Long.Print();
        LDA #(Messages.BytesFree % 256)
        LDY #(Messages.BytesFree / 256)
        Print.AY();
    }

    // STR = a path, S2 = 0, or not 0 to put "/bin/" in front. Copies it into GeneralBuffer.
    // Out: C set, STR = GeneralBuffer, S3 not 0 if the path has a '/'; C clear with
    // FilenameTooLong if it does not fit.
    BuildName()
    {
        LDX #0
        STX Slots.S3
        LDA Slots.S2
        if (NZ)
        {
            loop
            {
                LDA binPrefix, X
                if (Z) { break; }
                STA Address.GeneralBuffer, X
                INX
            }
        }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA Address.GeneralBuffer, X
            if (Z) { break; }
            CMP #'/'
            if (Z) { STA Slots.S3 }
            INX
            INY
            CPX #32
            if (Z)
            {
                LDA # ErrorID.FilenameTooLong
                SysCalls.Error();
                return;
            }
        }
        LDA #(Address.GeneralBuffer % 256)
        STA ZP.STRL
        LDA #(Address.GeneralBuffer / 256)
        STA ZP.STRH
        SEC
    }

    // Runs argument 0 as a program: a program (the executable flag) is loaded and called; a VM
    // program (the VM flag) runs as "vm path ...". A name without a '/' is looked for in the
    // current folder, then in /bin.
    runProgram()
    {
        STZ Slots.S4                    // not 0 once the line is "vm path ..."
        loop
        {
            STZ Slots.S2                // as typed, then in /bin
            loop
            {
                LDA #0
                Args.Get();
                BuildName();
                if (NC) { return; }
                loadAndRun();           // one lookup: Load finds the program or says it is not there
                if (C) { return; }
                LDA ZP.LastError
                CMP # ErrorID.FileNotFound
                if (NZ) { return; }     // a bad name, too big, a disk error
                STZ ZP.LastError
                LDA Slots.S4
                if (Z)
                {
                    LDA # File.DirWalkAction.FindVM
                    File.Exists();
                    if (C) { break; }   // a VM program: through vm
                    LDA ZP.LastError
                    if (NZ) { return; }
                }
                LDA Slots.S2
                ORA Slots.S3
                if (NZ)                 // looked in /bin, or a path: not searched for
                {
                    LDA # ErrorID.FileNotFound
                    SysCalls.Error();
                    return;
                }
                INC Slots.S2
            }
            vmLine();
            if (NC) { return; }
            INC Slots.S4
        }
    }

    // GeneralBuffer = the VM program's path: the command line becomes "vm path ...".
    // Out: C clear with FilenameTooLong if it does not fit.
    vmLine()
    {
        // HexBuffer = "vm", path, then the arguments after argument 0
        LDX #0
        loop
        {
            LDA vmName, X
            STA Address.HexBuffer, X
            INX
            CMP #0
            if (Z) { break; }
        }
        LDY #0
        loop
        {
            LDA Address.GeneralBuffer, Y
            STA Address.HexBuffer, X
            INX
            INY
            CMP #0
            if (Z) { break; }
        }
        LDY #0
        loop                            // past argument 0 in the line
        {
            LDA Address.LineBuffer, Y
            INY
            CMP #0
            if (Z) { break; }
        }
        loop
        {
            CPY Slots.ArgLength
            if (C)
            {
                CPY Slots.ArgLength
                if (NZ) { break; }      // past the end (no arguments)
            }
            CPX # maxLine
            if (C)
            {
                LDA # ErrorID.FilenameTooLong
                SysCalls.Error();
                return;
            }
            LDA Address.LineBuffer, Y
            STA Address.HexBuffer, X
            INX
            INY
        }
        DEX                             // the last terminator is not counted
        STX Slots.ArgLength
        loop
        {
            LDA Address.HexBuffer, X
            STA Address.LineBuffer, X
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // STR = executable name: loads it at UserMemory (v2: with FileLoad), starts the heap
    // after it and calls it. Out: C clear if it was not loaded (LastError says why).
    loadAndRun()
    {
        LDA #(Address.UserMemory % 256)
        STA ZP.IDXL
        LDA #(Address.UserMemory / 256)
        STA ZP.IDXH
        STZ ZP.ACCL                     // room: from UserMemory to the top of RAM
        SEC
        LDA Slots.RamTop
        SBC #(Address.UserMemory / 256)
        STA ZP.ACCH
        LDA # File.DirWalkAction.FindExecutable
        File.Load();
        if (NC) { return; }
        LDA ZP.ACCL
        ORA ZP.ACCH
        if (Z) { SEC return; }          // an empty file: nothing to run
        LDA ZP.ACCL
        CMP #1                          // C set if the last page is partly used
        LDA ZP.ACCH
        ADC #(Address.UserMemory / 256)
        STA ZP.HEAPSTART
        Heap.Initialize();
        RMB0 ZP.FLAGS                   // Flag.Break
        STZ Buffers.BreakPending
        callProgram();
        STZ Address.BreakVector+1       // its break handler goes with it
        CLD
        CLI
        SEC
    }

    callProgram()
    {
        JMP Address.UserMemory
    }
}

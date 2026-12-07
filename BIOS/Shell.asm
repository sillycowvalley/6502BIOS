unit Shell
{
    friend Hex;

    // The command shell (Docs/Shell.md): line editor, built-in commands, HEX upload
    // and program launching. State: S0..S7 (ZP 0x08, 0x09, 0x0E, 0x0F, 0x2C-0x2F).

#ifdef HOPPER_V3
    const string commands  = "DIR\0DEL\0HEX\0MEM\0FORMAT\0CLS\0EXIT\0FLASH\0RX\0TX\0";
#else
    const string commands  = "DIR\0DEL\0HEX\0MEM\0FORMAT\0CLS\0EXIT\0";
#endif
    const string vmCom     = "VM.COM";
    const string comSuffix = ".COM";
    const string binSuffix = ".BIN";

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
            LDA #(Messages.Prompt % 256)
            LDY #(Messages.Prompt / 256)
            Print.AY();
            readLine();
            LDA Slots.ArgLength
            if (Z) { continue; }
            command();
            // whatever ran (or failed half way through loading), the heap and files start afresh
            LDA #(Address.UserMemory / 256)
            STA ZP.HEAPSTART
            Heap.Initialize();
            CFile.Initialize();
            LDA ZP.LastError
            if (NZ)
            {
                Messages.ShowError();
                STZ ZP.LastError
            }
            if (BBS7, ZP.FLAGS) { break; }     // Flag.Exiting
        }
    }

    // Reads a command line into LineBuffer (upper case, words separated by one null).
    readLine()
    {
        LDX #0
        loop
        {
            Serial.WaitForChar();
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
                    Serial.WaitForChar();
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
                    File.ToUpper();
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
                        File.IsNameChar();
                        if (NC) { continue; }
                    }
                    CPX # maxLine
                    if (C) { continue; }        // line full
                    STA Address.LineBuffer, X
                    INX
                    CMP #0
                    if (Z) { LDA #' ' }
                    Serial.WriteChar();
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
        Print.NewLine();
    }

    skipToFinal()
    {
        loop
        {
            Serial.WaitForChar();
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
                File.Dir();
            }
            case 1:
            {
                nameArgument();
                if (C) { File.Delete(); }
            }
            case 2:
            {
                Hex.Command();
            }
            case 3:
            {
                showMemory();
            }
            case 4:
            {
                LDA #(Messages.FormatEEPROM % 256)
                LDY #(Messages.FormatEEPROM / 256)
                confirm();
                if (C) { File.Format(); }
            }
            case 5:
            {
                LDA #(Messages.ClearScreen % 256)
                LDY #(Messages.ClearScreen / 256)
                Print.AY();
            }
            case 6:
            {
                SMB7 ZP.FLAGS           // Flag.Exiting
            }
#ifdef HOPPER_V3
            case 7:
            {
                Flash.Command();
            }
            case 8:
            {
                nameArgument();
                if (C) { File.Receive(); }
            }
            case 9:
            {
                nameArgument();
                if (C) { File.Send(); }
            }
#endif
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

    // A/Y = question. Prints it, reads a key. Out: C set for Y.
    confirm()
    {
        Print.AY();
        Serial.WaitForChar();
        File.ToUpper();
        PHA
        Serial.WriteChar();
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
        LDA #(Messages.EEPROM % 256)
        LDY #(Messages.EEPROM / 256)
        Print.AY();
        if (BBR1, ZP.FLAGS)             // no Flag.EEPROM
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
#ifdef CFDISK
        Long.Print();
#else
        Print.Word();
#endif
        LDA #(Messages.BytesFree % 256)
        LDY #(Messages.BytesFree / 256)
        Print.AY();
    }

    // STR = a name, IDY = a 4-character extension. Copies the name into GeneralBuffer and
    // adds the extension when the name has no '.'. Out: STR = GeneralBuffer, X = length
    // of the name as typed, S1 = 0 if the extension was added.
    BuildName()
    {
        LDY #0
        STY Slots.S1
        loop
        {
            LDA [ZP.STR], Y
            STA Address.GeneralBuffer, Y
            if (Z) { break; }
            CMP #'.'
            if (Z) { STA Slots.S1 }
            INY
            CPY #16
            if (Z) { break; }           // longer than any filename: checkName says so
        }
        TYA
        TAX
        LDA Slots.S1
        if (Z)
        {
            appendExtension();
        }
        LDA #(Address.GeneralBuffer % 256)
        STA ZP.STRL
        LDA #(Address.GeneralBuffer / 256)
        STA ZP.STRH
    }

    // X = position in GeneralBuffer: writes the extension at IDY and a null there
    appendExtension()
    {
        PHX
        LDY #0
        loop
        {
            LDA [ZP.IDY], Y
            STA Address.GeneralBuffer, X
            INX
            INY
            CPY #4
            if (Z) { break; }
        }
        STZ Address.GeneralBuffer, X
        PLX
    }

    setIDY()                            // A/Y = address
    {
        STA ZP.IDYL
        STY ZP.IDYH
    }

    // Runs argument 0 as a program: NAME.COM, or NAME.BIN through VM.COM.
    runProgram()
    {
        LDA #0
        Args.Get();
        LDA #(comSuffix % 256)
        LDY #(comSuffix / 256)
        setIDY();
        BuildName();
        STX Slots.S0                       // length as typed
        LDA # File.DirWalkAction.FindExecutable
        File.Exists();
        if (C)
        {
            // VASM marks NAME.BIN executable too, but it is VM code, not 6502 code
            LDA #(binSuffix % 256)
            LDY #(binSuffix / 256)
            File.EndsWith();
            if (NC)
            {
                loadAndRun();
                return;
            }
        }
        LDA ZP.LastError
        if (NZ) { return; }             // a bad name
        // NAME.BIN through the VM
        LDA Slots.S1
        if (Z)
        {
            LDA #(binSuffix % 256)
            LDY #(binSuffix / 256)
            setIDY();
            LDX Slots.S0
            appendExtension();
        }
        LDA # File.DirWalkAction.FindFile
        File.Exists();
        if (C)
        {
            LDA #(binSuffix % 256)
            LDY #(binSuffix / 256)
            File.EndsWith();
        }
        if (NC)
        {
            LDA # ErrorID.FileNotFound
            SysCalls.Error();
            return;
        }
        // the command line becomes "VM NAME ..."
        LDA Slots.ArgLength
        CMP #(maxLine - 3)
        if (C)
        {
            LDA # ErrorID.FilenameTooLong
            SysCalls.Error();
            return;
        }
        LDX Slots.ArgLength
        loop
        {
            LDA Address.LineBuffer, X
            STA Address.LineBuffer + 3, X
            DEX
            if (MI) { break; }
        }
        LDA #'V'
        STA Address.LineBuffer
        LDA #'M'
        STA Address.LineBuffer + 1
        STZ Address.LineBuffer + 2
        CLC
        LDA Slots.ArgLength
        ADC #3
        STA Slots.ArgLength
        LDA #(vmCom % 256)
        STA ZP.STRL
        LDA #(vmCom / 256)
        STA ZP.STRH
        loadAndRun();
    }

    // STR = executable name: loads it at UserMemory (v2: with FileLoad), starts the heap
    // after it and calls it.
    loadAndRun()
    {
#ifdef CFDISK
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
        if (Z) { return; }              // an empty file: nothing to run
        LDA ZP.ACCL
        CMP #1                          // C set if the last page is partly used
        LDA ZP.ACCH
        ADC #(Address.UserMemory / 256)
#else
        LDA # File.DirWalkAction.FindExecutable
        File.StartLoad();
        if (NC) { return; }
        LDA #(Address.UserMemory % 256)
        STA Slots.S4
        LDA #(Address.UserMemory / 256)
        STA Slots.S5
        loop
        {
            File.NextStream();
            if (NC) { break; }
            // S6/S7 = end of this piece, which must not pass the top of RAM
            CLC
            LDA Slots.S4
            ADC File.TransferLengthL
            STA Slots.S6
            LDA Slots.S5
            ADC File.TransferLengthH
            STA Slots.S7
            CMP Slots.RamTop
            if (Z)
            {
                LDA Slots.S6
            }
            else
            {
                LDA #0
                if (C) { INC A }        // past the top
            }
            if (NZ)
            {
                File.Close();
                LDA # ErrorID.OutOfMemory
                SysCalls.Error();
                return;
            }
            LDY #0
            loop
            {
                LDA Buffers.FileDataBuffer, Y
                STA [Slots.S4], Y
                INY
                CPY File.TransferLengthL
                if (Z) { break; }
            }
            LDA Slots.S6
            STA Slots.S4
            LDA Slots.S7
            STA Slots.S5
        }
        LDA ZP.LastError
        if (NZ) { return; }             // the load failed
        LDA Slots.S5
        CMP #(Address.UserMemory / 256)
        if (Z)
        {
            LDA Slots.S4
            if (Z) { return; }          // an empty file: nothing to run
        }
        LDA Slots.S4
        CMP #1                          // C set if the last page is partly used
        LDA Slots.S5
        ADC #0
#endif
        STA ZP.HEAPSTART
        Heap.Initialize();
        RMB0 ZP.FLAGS                   // Flag.Break
        callProgram();
        CLD
        CLI
    }

    callProgram()
    {
        JMP Address.UserMemory
    }
}

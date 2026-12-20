program Int
{
    // int: Integer BASIC, after Steve Wozniak's for the Apple II, with the rules of Ken's
    // /usr/bin/int (TTLSim). Written fresh from Apple's manual and Ken's notes: no part of the
    // Apple ROM is copied. Applets/Int/Docs/Int.md says what is in it.
    //
    //   int          the > prompt
    //   int NAME     loads NAME (NAME.INT if it has no '.'), runs it and leaves

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/GPIO"
    uses "../System/Time"

    uses "Basic"
    uses "Console"
    uses "Tokens"
    uses "Store"
    uses "Vars"
    uses "Eval"
    uses "Strings"
    uses "Interp"
    uses "Flow"
    uses "Board"
    uses "Disk"

    const byte loaded = 0x99;       // the command line's file was loaded

    Hopper()
    {
        LDX #0x59                           // an applet's zero page (0x59-0xDE) cleared: the last
        loop                                // program's bytes stay there (RND's state among them);
        {                                   // 0xDF, the v3 bank register, is left alone
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        setUp();
        if (NC)
        {
            LDA #(Basic.msgNoRoom % 256)
            LDY #(Basic.msgNoRoom / 256)
            Console.String();
            return;
        }

        Args.Count();
        CMP #2
        if (C)                              // int NAME: load it, run it, leave
        {
            LDA #1
            Args.GetArg();
            Disk.StartName();
            LDY #0
            loop
            {
                LDA [ZP.STR], Y
                if (Z) { break; }
                PHY
                Disk.NameChar();
                PLY
                INY
            }
            Disk.EndName();
            STZ loaded
            LDA #(loadArgument % 256)
            STA Basic.vectorL
            LDA #(loadArgument / 256)
            STA Basic.vectorH
            Console.Protect();
            LDA loaded
            if (NZ)
            {
                LDA #(Interp.Run % 256)
                STA Basic.vectorL
                LDA #(Interp.Run / 256)
                STA Basic.vectorH
                Console.Protect();
            }
        }
        else
        {
            loop
            {
                LDA #(promptLine % 256)
                STA Basic.vectorL
                LDA #(promptLine / 256)
                STA Basic.vectorH
                Console.Protect();
                LDA Basic.flags
                AND # Basic.Flags.Exit
                if (NZ) { break; }
            }
        }
        STZ ZP.LastError
    }

    // The two heap blocks: the buffers, then all the rest as the workspace.
    // Output: C set on success
    setUp()
    {
        LDA #(Basic.buffersSize % 256)
        STA ZP.ACCL
        LDA #(Basic.buffersSize / 256)
        STA ZP.ACCH
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA Basic.inBufL
        LDA ZP.IDXH
        STA Basic.inBufH
        CLC
        LDA ZP.IDXL
        ADC #128
        STA Basic.tokBufL
        LDA ZP.IDXH
        ADC #0
        STA Basic.tokBufH
        CLC
        LDA ZP.IDXL
        ADC #(384 % 256)
        STA Basic.outBufL
        LDA ZP.IDXH
        ADC #(384 / 256)
        STA Basic.outBufH
        CLC
        LDA ZP.IDXL
        ADC #(640 % 256)
        STA Basic.nameBufL
        LDA ZP.IDXH
        ADC #(640 / 256)
        STA Basic.nameBufH
        CLC
        LDA ZP.IDXL
        ADC #(704 % 256)
        STA Basic.forBaseL
        LDA ZP.IDXH
        ADC #(704 / 256)
        STA Basic.forBaseH
        CLC
        LDA ZP.IDXL
        ADC #(864 % 256)
        STA Basic.gosubBaseL
        LDA ZP.IDXH
        ADC #(864 / 256)
        STA Basic.gosubBaseH
        CLC
        LDA ZP.IDXL
        ADC #(928 % 256)
        STA Basic.contBufL
        LDA ZP.IDXH
        ADC #(928 / 256)
        STA Basic.contBufH

        Memory.Maximum();
        LDA ZP.ACCH
        if (Z) { CLC return; }              // under 256 bytes: not worth it
        Memory.AllocateRaw();
        if (NC) { return; }
        LDA ZP.IDXL
        STA Basic.lomemL
        STA Basic.Claim
        CLC
        ADC ZP.ACCL
        STA Basic.himemL
        STA Basic.Claim + 2
        LDA ZP.IDXH
        STA Basic.lomemH
        STA Basic.Claim + 1
        ADC ZP.ACCH
        STA Basic.himemH
        STA Basic.Claim + 3
        Store.New();
        SEC
    }

    // The > prompt: reads a line, then enters it (numbered) or runs it. Under AUTO the prompt
    // is the next line's number, and the line typed is that line.
    promptLine()
    {
        LDA Basic.autoOn
        if (NZ)
        {
            Board.AutoLine();
            return;
        }
        LDA #'>'
        Console.Char();
        Console.ReadLine();
        LDA Basic.flags
        AND # Basic.Flags.Exit
        if (NZ) { return; }
        LDA Basic.inLen
        if (Z) { return; }
        Tokens.Tokenize();
        LDA Basic.flags
        AND # Basic.Flags.Numbered
        if (NZ)
        {
            Store.Enter();
            return;
        }
        Interp.Immediate();
    }

    // The command line's file.
    loadArgument()
    {
        Disk.LoadNamed();
        LDA #1
        STA loaded
    }
}

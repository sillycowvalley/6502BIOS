unit Args
{
    // The command line sits in LineBuffer as words separated by single nulls;
    // Slots.ArgLength is the number of bytes in use. Argument 0 is the command.

    // Out: A = number of arguments, C set
    Count()
    {
        LDY #0
        LDA Slots.ArgLength
        if (NZ)
        {
            INY
            LDX #0
            loop
            {
                CPX Slots.ArgLength
                if (Z) { break; }
                LDA Address.LineBuffer, X
                if (Z) { INY }
                INX
            }
        }
        TYA
        SEC
    }

    // A = index. Out: STR = the argument, C set; C clear if there is no such argument.
    Get()
    {
        TAY
        LDX #0
        loop
        {
            CPX Slots.ArgLength
            if (C) { CLC return; }      // past the end of the line
            CPY #0
            if (Z) { break; }
            loop
            {
                LDA Address.LineBuffer, X
                INX
                CMP #0
                if (Z) { break; }
            }
            DEY
        }
        STX ZP.STRL
        LDA #(Address.LineBuffer / 256)
        STA ZP.STRH
        SEC
    }

    // Chain: STR = a command line for the shell to run when the program returns (Docs/Shell.md).
    // The lines a program queues run in the order it queued them, ahead of the lines that were
    // waiting when it started (so a parent can queue "child args" then "parent -resume state").
    // An empty line cancels the lines this program queued. Out: C set; C clear with
    // FilenameTooLong (and this program's lines cancelled) if it is longer than 63 characters
    // or the queue is full.
    Chain()
    {
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            if (Z) { break; }
            INY
            CPY # Limits.LineBufferSize
            if (Z) { break; }
        }
        TYA
        if (Z) { cancel(); SEC return; }
        INY                             // Y = bytes the line takes (with its null)
        STY ZP.TEMP
        TYA
        CLC
        ADC Buffers.ChainEnd
        CMP # (Buffers.ChainSize + 1)
        if (NC)
        {
            CPY # (Limits.LineBufferSize + 1)
        }
        if (C)                          // no room, or longer than 63
        {
            cancel();
            LDA # ErrorID.FilenameTooLong
            SysCalls.Error();
            return;
        }
        // open a gap of TEMP bytes at ChainIns: move ChainIns..ChainEnd-1 up, last byte first
        LDX Buffers.ChainEnd
        loop
        {
            CPX Buffers.ChainIns
            if (Z) { break; }
            DEX
            TXA
            CLC
            ADC ZP.TEMP
            TAY
            LDA Buffers.ChainBuffer, X
            STA Buffers.ChainBuffer, Y
        }
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA Buffers.ChainBuffer, X
            INX
            INY
            CPY ZP.TEMP
            if (Z) { break; }
        }
        STX Buffers.ChainIns
        CLC
        LDA Buffers.ChainEnd
        ADC ZP.TEMP
        STA Buffers.ChainEnd
        SEC
    }

    // A break (Ctrl-C, the NMI button): sets the break flag and marks the break for the program's
    // handler (Buffers.BreakPending: the IRQ, the NMI and SysCalls deliver it), then drops the
    // waiting lines before the first that starts with '!' (a program's way back after a break,
    // turbo's; Docs/Shell.md), or all of them. Keeps Y; the serial ISR and the NMI call it with A
    // and X saved.
    Break()
    {
        SMB0 ZP.FLAGS                   // Flag.Break
        LDA #0x80
        STA Buffers.BreakPending
        PHY
        LDX #0
        loop
        {
            CPX Buffers.ChainEnd
            if (C) { break; }           // no '!' line: every line goes
            LDA Buffers.ChainBuffer, X
            CMP #'!'
            if (Z) { break; }
            loop                        // past this line's null
            {
                LDA Buffers.ChainBuffer, X
                INX
                CMP #0
                if (Z) { break; }
            }
        }
        STX Slots.ChainAt
        Drop();
        PLY
    }

    // Drops the lines this program queued: ChainBuffer from ChainIns on moves down to 0.
    cancel()
    {
        LDA Buffers.ChainIns
        STA Slots.ChainAt
        Drop();
    }

    // Drops ChainBuffer below ChainAt (the line the shell has read, or a program's own lines).
    Drop()
    {
        LDX #0
        LDY Slots.ChainAt
        loop
        {
            CPY Buffers.ChainEnd
            if (C) { break; }
            LDA Buffers.ChainBuffer, Y
            STA Buffers.ChainBuffer, X
            INX
            INY
        }
        STX Buffers.ChainEnd
        STZ Slots.ChainAt
        STZ Buffers.ChainIns
    }
}

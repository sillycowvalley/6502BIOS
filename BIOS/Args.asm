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
    // Out: C set, the line copied to ChainBuffer and pending (none if it is empty); C clear with
    // FilenameTooLong, and none pending, if it is longer than 63 characters.
    Chain()
    {
        STZ Slots.ChainAt
        LDY #0
        loop
        {
            LDA [ZP.STR], Y
            STA Buffers.ChainBuffer, Y
            if (Z) { break; }
            INY
            CPY # Limits.LineBufferSize
            if (Z)
            {
                LDA # ErrorID.FilenameTooLong
                SysCalls.Error();
                return;
            }
        }
        TYA
        if (NZ) { INC Slots.ChainAt }  // 1: the shell reads from the line's first character
        SEC
    }
}

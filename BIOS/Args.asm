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
}

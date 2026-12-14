program Echo
{
    // echo [-n] [word...]: prints the words, one space between them, then a line end, as Ken's
    // echo. -n: no line end.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"

    const byte index  = 0x60;
    const byte noEnd  = 0x61;
    const byte first  = 0x62;

    Hopper()
    {
        STZ noEnd
        LDA #1
        STA index
        STA first
        Args.GetArg();
        if (C)
        {
            LDA [ZP.STR]
            CMP #'-'
            if (Z)
            {
                LDY #1
                LDA [ZP.STR], Y
                CMP #'n'
                if (Z)
                {
                    INY
                    LDA [ZP.STR], Y
                    if (Z) { INC noEnd INC index }      // just "-n"
                }
            }
        }
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA first
            if (Z) { Print.Space(); }
            STZ first
            Print.String();
            INC index
        }
        LDA noEnd
        if (Z) { Print.NewLine(); }
    }
}

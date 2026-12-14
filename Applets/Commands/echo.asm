program Echo
{
    // echo [word...]: prints the words, one space between them, then a line end, as Ken's echo
    // (no options, no escapes).

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"

    const byte index = 0x60;

    Hopper()
    {
        LDA #1
        STA index
        loop
        {
            LDA index
            Args.GetArg();
            if (NC) { break; }
            LDA index
            CMP #1
            if (NZ) { Print.Space(); }
            Print.String();
            INC index
        }
        Print.NewLine();
    }
}

// Prints a greeting and its first argument, then returns to the BIOS prompt.
// Used by the integration tests: assembled, loaded with HEX, then run by name.
program Hello
{
    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"

    const string msgHello = "Hello, world!";
    const string msgArg = "Argument: ";

    Hopper()
    {
        LDA #(msgHello % 256) STA ZP.STRL LDA #(msgHello / 256) STA ZP.STRH
        Print.String();
        Print.NewLine();

        Args.HasFilename();
        if (C)
        {
            LDA #(msgArg % 256) STA ZP.STRL LDA #(msgArg / 256) STA ZP.STRH
            Print.String();
            LDA #1
            Args.GetArg();
            Print.String();
            Print.NewLine();
        }
    }
}

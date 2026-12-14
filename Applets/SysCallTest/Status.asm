program Status
{
    // status [-f]: a test of the exit status (tests/Hopper6502.Bios.Tests/ChainTests.cs).
    // Prints "status XX", the exit status of the line before it (Address.ExitStatus, in hex).
    // With -f it then fails: LastError = BIOSInterface.Failed, which the shell does not print.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Print"

    const string label = "status ";

    Hopper()
    {
        LDA #(label % 256)
        STA ZP.STRL
        LDA #(label / 256)
        STA ZP.STRH
        Print.String();
        LDA Address.ExitStatus
        Print.Hex();
        Print.NewLine();
        Args.Count();
        CMP #2
        if (C)
        {
            LDA # BIOSInterface.Failed
            STA ZP.LastError
        }
    }
}

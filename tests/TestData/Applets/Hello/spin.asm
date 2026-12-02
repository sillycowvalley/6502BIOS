// Loops until <Ctrl><C> or the NMI button breaks it, then returns to the BIOS prompt.
// Used by the integration tests.
program Spin
{
    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Print"
    uses "../System/Serial"

    const string msgSpinning = "Spinning";
    const string msgBreak = "Break";

    Hopper()
    {
        LDA #(msgSpinning % 256) STA ZP.STRL LDA #(msgSpinning / 256) STA ZP.STRH
        Print.String();
        Print.NewLine();
        loop
        {
            Serial.IsBreak();
            if (C) { break; }
        }
        LDA #(msgBreak % 256) STA ZP.STRL LDA #(msgBreak / 256) STA ZP.STRH
        Print.String();
        Print.NewLine();
    }
}

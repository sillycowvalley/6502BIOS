program Chase
{
    // chase: one lamp runs from line 0 to line 15 of the GPIO card and back, 30 ms a lamp, as
    // Reggie-16's chase (TTLSim). Any key stops it.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/Time"
    uses "../System/Pins"

    const string title = "chase: a key stops it\n";

    const byte lamp = 0x60;             // 2 bytes: the lamp's bit
    const byte down = 0x62;             // not 0: on the way back to line 0

    Hopper()
    {
        LDA #(title % 256)
        STA ZP.STRL
        LDA #(title / 256)
        STA ZP.STRH
        Print.String();
        LDA #1
        STA lamp
        STZ lamp+1
        STZ down
        LDX #0
        Pins.Write();                   // the first lamp before any line is driven
        LDA #0xFF
        TAX
        Pins.Mode();
        LDA #30
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        loop
        {
            LDA lamp
            LDX lamp+1
            Pins.Write();
            Time.Delay();               // keeps ZP.TOP
            Serial.IsAvailable();
            if (C) { break; }
            LDA down
            if (Z)
            {
                ASL lamp
                ROL lamp+1
                if (MI) { INC down }    // line 15
            }
            else
            {
                LSR lamp+1
                ROR lamp
                LDA lamp
                LSR
                if (C) { STZ down }     // line 0
            }
        }
        Serial.WaitForChar();           // take the key
        LDA #0
        TAX
        Pins.Write();
        Pins.Mode();
    }
}

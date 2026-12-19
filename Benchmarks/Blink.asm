program Blink
{
    // Blink the LED on pin 0 (PA0): one second on, one second off, as
    // Applets/C/Samples/blink.c and VM/Samples/Blink.vma do. Not a benchmark:
    // the native version to set beside them.
    //
    //     pinMode(0, OUTPUT);
    //     while (kbhit() == 0) {
    //         digitalWrite(0, 1);
    //         delay(1000);
    //         digitalWrite(0, 0);
    //         delay(1000);
    //     }
    //     getch();
    //     printf("Stopped\n");
    //
    // Any key, Ctrl+C or the NMI button stops it (IsAvailable is true for a
    // break too).

    #define CPU_65C02S

    uses "../Applets/System/Definitions"
    uses "../Applets/System/Print"
    uses "../Applets/System/Time"
    uses "../Applets/System/GPIO"
    uses "../Applets/System/Serial"

    const string stoppedText = "Stopped\n";

    // A = 0 or 1: the LED off or on, then a second
    led()
    {
        TAY
        LDA #0
        GPIO.PinWrite();
        LDA #(1000 % 256)
        STA ZP.TOP0
        LDA #(1000 / 256)
        STA ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        Time.Delay();
    }

    Hopper()
    {
        LDA #0
        LDY # GPIO.PINMODE.OUTPUT
        GPIO.PinMode();
        loop
        {
            Serial.IsAvailable();
            if (C) { break; }
            LDA #1
            led();
            LDA #0
            led();
        }
        Serial.WaitForChar();           // take the key
        LDA #(stoppedText % 256)
        STA ZP.STRL
        LDA #(stoppedText / 256)
        STA ZP.STRH
        Print.String();
    }
}

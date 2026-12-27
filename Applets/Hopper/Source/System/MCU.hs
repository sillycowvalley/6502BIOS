unit MCU
{
    // The board's pins (0 to 15 the VIA's ports, 16 to 31 the v3 board's GPIO card), through the VM's services.

    PinMode(byte pin, byte mode) system;
    bool DigitalRead(byte pin) system;
    DigitalWrite(byte pin, bool value) system;
}

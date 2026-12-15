unit MCU
{
    // The board's pins (the VIA's port), through the VM's services.

    PinMode(byte pin, byte mode) system;
    bool DigitalRead(byte pin) system;
    DigitalWrite(byte pin, bool value) system;
}

unit Time
{
    // The board's clock, through the VM's services.

    long Millis { get system; }
    long Seconds { get system; }
    Delay(uint ms) system;
}

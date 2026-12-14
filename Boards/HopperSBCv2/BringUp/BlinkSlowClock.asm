// Blink for a slow clock, for watching the Hopper SBC v2 run in TTLSim with X1 at 10 Hz: the user
// LED (D2, PA0) flips as fast as the CPU can flip it, one INC on port A after another. That is 29
// cycles a flip with J1 fitted (the ROM and VIA wait states included): 2.9 s at 10 Hz, so D2 is on
// about 3 seconds and off about 3 seconds, and every bus cycle can be watched.
// Like Blink, it needs no RAM: no zero-page variables, no stack, no subroutines.
// BlinkSlowClock.hex beside it is this file built, all 8K, addressed from 0, which TTLSim's 28C64
// (Import HEX) needs; BringUpRomTests checks they match.
// Tested by tests/Hopper6502.Integration.Tests/BringUpRomTests.cs.
program BlinkSlowClock
{
    #define CPU_65C02
    #define ROM_8K

    const byte viaPortA = 0xF1;
    const byte viaDdrA  = 0xF3;

    Hopper()
    {
        LDA #0x01
        STA viaDdrA                 // PA0 an output
        loop
        {
            INC viaPortA            // flips PA0: the LED on, then off
        }
    }
}

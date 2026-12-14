// Blink at 10 Hz for the Hopper SBC v2, for a demo in TTLSim: the user LED (D2, PA0) flips every
// 50 ms, so it flashes 10 times a second (50 ms on, 50 ms off). Timed for the capture's board:
// X1 at 14 MHz with J1 (FAST) fitted. At 8 MHz it is 14/8 as slow.
// Like Blink, it needs no RAM: no zero-page variables, no stack, no subroutines.
// Blink10Hz.hex beside it is this file built, all 8K, addressed from 0 (the ROM's own addresses),
// which is how TTLSim's 28C64 (Import HEX) and Xgpro both read it; BringUpRomTests checks they match.
// Tested by tests/Hopper6502.Integration.Tests/BringUpRomTests.cs.
program Blink10Hz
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
            LDX #136                // 136 x 256 inner loops: 50 ms at 14 MHz, J1 fitted
            loop
            {
                LDY #0
                loop
                {
                    DEY
                    if (Z) { break; }
                }
                DEX
                if (Z) { break; }
            }
        }
    }
}

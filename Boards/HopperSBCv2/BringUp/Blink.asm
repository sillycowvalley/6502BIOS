// Bring-up stage 1 for the Hopper SBC v2: blinks the user LED (D2, PA0) with nothing on the board
// but the can, the CPU, both GALs, the ROM and the VIA. It needs no RAM: no zero-page variables, no
// stack, no subroutines. The delay counts in A, X and Y; INC on port A flips PA0.
// Holding the user button (SW3, PA1) blinks it four times as fast: the VIA's inputs work too.
// Never press NMI (SW2) on this stage: with no RAM there is no stack to return with.
// Blink.hex beside it is this file built, all 8K, for Xgpro; BringUpRomTests checks they match.
// Tested by tests/Hopper6502.Integration.Tests/BringUpRomTests.cs.
program Blink
{
    #define CPU_65C02
    #define ROM_8K

    const byte viaPortA = 0xF1;
    const byte viaDdrA  = 0xF3;

    Hopper()
    {
        LDA #0x01
        STA viaDdrA                 // PA0 an output; PA1 and port B (PB7 too: ROM on) stay inputs
        loop
        {
            INC viaPortA            // flips PA0: the LED on, then off
            LDA viaPortA
            AND #0x02               // the user button: low while it is held
            if (Z) { LDA #1 } else { LDA #4 }
            loop
            {
                LDX #0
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
                DEC A
                if (Z) { break; }
            }
        }
    }
}

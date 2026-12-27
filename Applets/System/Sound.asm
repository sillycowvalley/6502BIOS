unit Sound
{
    // The Reggie-16 sound card in a slot of the v3 board: a YM2149F at 2 MHz,
    // its registers written through a number and a value (TTLSim's
    // Reggie16_Sound_Card.md). The card cannot be read, so nothing can tell
    // whether it is there. It wants 1.25 us between stores, which wait() keeps.
    //
    // Registers: 0-5 the tones' periods (A, B, C, low byte then high nibble;
    // period = 125000 / Hz), 6 the noise's period, 7 the mixer (0 = on: bits
    // 0-2 the tones, 3-5 the noise; bits 6 and 7 stay 1), 8-10 the levels
    // (0-15, 16 = the envelope), 11-12 the envelope's period, 13 its shape.
    // A plays left, B right, C both.

    const uint number = 0xE00E;
    const uint value  = 0xE00F;

    // More than the 19 cycles that 1.25 us is at 14.7456 MHz. Preserves all.
    wait()
    {
        PHA
        LDA #3
        loop
        {
            DEC A
            if (Z) { break; }
        }
        PLA
    }

    // Input: X = the register, A = its value. Preserves A, X and Y.
    Write()
    {
        STX number
        wait();
        STA value
        wait();
    }

    // Every level 0, every tone and noise off. Preserves Y.
    Silence()
    {
        LDX #8
        LDA #0
        loop
        {
            Write();
            INX
            CPX #11
            if (Z) { break; }
        }
        LDX #7
        LDA #0xFF
        Write();
    }
}

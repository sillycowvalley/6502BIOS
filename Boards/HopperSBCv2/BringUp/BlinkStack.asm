// Bring-up stage 2 for the Hopper SBC v2: the RAMs (U2, U3) added to stage 1's chips.
//   1. Four slow blinks of the user LED (D2, PA0) from the ROM, counted in zero page and timed by a
//      subroutine: zero page and the stack (U2) work.
//   2. LED off while it writes and reads back 0x0200-0xDFFF twice (U2 and U3).
//   3. Copies the ROM (0xE000-0xFFFF) into the RAM under it, switches the ROM off with VIA PB7, and
//      checks the RAM copy is write-protected (GAL 1's /MWR).
//   4. Blinks fast for ever, running from the RAM copy: no ROM wait states.
// A fault in steps 2 or 3 leaves the LED on for good.
// BlinkStack.hex beside it is this file built, all 8K, for Xgpro; BringUpRomTests checks they match.
// Tested by tests/Hopper6502.Integration.Tests/BringUpRomTests.cs.
program BlinkStack
{
    #define CPU_65C02
    #define ROM_8K

    const byte viaPortB = 0xF0;
    const byte viaPortA = 0xF1;
    const byte viaDdrB  = 0xF2;
    const byte viaDdrA  = 0xF3;

    // zero page
    const byte count    = 0x10;
    const byte mask     = 0x11;
    const uint pointer  = 0x12;
    const byte pointerL = 0x12;
    const byte pointerH = 0x13;

    Hopper()
    {
        LDA #0x01
        STA viaDdrA                 // PA0 an output
        STZ viaPortA                // LED off

        LDA #8                      // four blinks: eight flips
        STA count
        loop
        {
            INC viaPortA
            delay();
            DEC count
            if (Z) { break; }
        }

        ramTest();
        if (NC) { fail(); }

        copyRomToRam();
        LDA 0xFFFF                  // the RAM copy must be write-protected now
        EOR #0xFF
        STA 0xFFFF
        CMP 0xFFFF
        if (Z) { fail(); }

        loop
        {
            INC viaPortA
            delay();
        }
    }

    // A x 256 x 256 turns of the inner loop: about a third of a second from the ROM at 8 MHz.
    delay()
    {
        LDA #4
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

    // Writes 0x0200-0xDFFF with (low byte xor high byte), checks it, then the same inverted.
    // C set when every byte read back as written.
    ramTest()
    {
        STZ mask
        loop
        {
            STZ pointerL
            LDA #0x02
            STA pointerH
            loop
            {
                LDY #0
                loop
                {
                    TYA
                    EOR pointerH
                    EOR mask
                    STA [pointer], Y
                    INY
                    if (Z) { break; }
                }
                INC pointerH
                LDA pointerH
                CMP #0xE0
                if (Z) { break; }
            }

            LDA #0x02
            STA pointerH
            loop
            {
                LDY #0
                loop
                {
                    TYA
                    EOR pointerH
                    EOR mask
                    CMP [pointer], Y
                    if (NZ) { CLC return; }
                    INY
                    if (Z) { break; }
                }
                INC pointerH
                LDA pointerH
                CMP #0xE0
                if (Z) { break; }
            }

            LDA mask
            EOR #0xFF
            STA mask
            if (Z) { break; }       // both passes done
        }
        SEC
    }

    // Copies 0xE000-0xFFFF onto itself (reads come from the ROM, writes go to the RAM under it),
    // then drives PB7 high: the ROM goes off and the identical RAM copy carries on.
    copyRomToRam()
    {
        STZ pointerL
        LDA #0xE0
        STA pointerH
        LDY #0
        loop
        {
            LDA [pointer], Y
            STA [pointer], Y
            INY
            if (Z)
            {
                INC pointerH
                if (Z) { break; }
            }
        }
        LDA #0x80
        STA viaPortB                // PB7 output latch high first
        STA viaDdrB                 // then PB7 an output: ROM off
    }

    // The LED on for good.
    fail()
    {
        LDA #0x01
        STA viaPortA
        loop { }
    }
}

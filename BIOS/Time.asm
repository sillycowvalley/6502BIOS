unit Time
{
    // VIA timer 1 interrupts once a millisecond and IRQ() counts ZP.TICK0-3.

    // (the assembler has no #elif, so the choices nest)
#if defined(CPU_1MHZ)
    const uint period = 1000 - 2;       // timer 1 free-run period is latch + 2 cycles
#else
  #if defined(CPU_2MHZ)
    const uint period = 2000 - 2;
  #else
    #if defined(CPU_4MHZ)
    const uint period = 4000 - 2;
    #else
      #if defined(CPU_14MHZ)
    const uint period = 14746 - 2;      // the v2 board's 14.7456 MHz can: 14745.6 cycles a ms, 27 ppm fast
      #else
        #if defined(CPU_6MHZ)
    const uint period = 6000 - 2;       // the v3 board at 6 MHz
        #else
          #if defined(CPU_10MHZ)
    const uint period = 10000 - 2;      // v2 with slower GALs or SRAMs (HopperSBCv2.md)
          #else
    const uint period = 8000 - 2;       // CPU_8MHZ (v2 at bring-up)
          #endif
        #endif
      #endif
    #endif
  #endif
#endif

    // Interrupts must be disabled.
    Initialize()
    {
        STZ ZP.TICK0
        STZ ZP.TICK1
        STZ ZP.TICK2
        STZ ZP.TICK3
        LDA #0x7F
        STA ZP.IER                      // all VIA interrupts off
        LDA #0x40
        STA ZP.ACR                      // timer 1 free run, no PB7 output
        LDA #(period % 256)
        STA ZP.T1CL
        LDA #(period / 256)
        STA ZP.T1CH                     // loads the counter and starts it
        LDA #0xC0
        STA ZP.IER                      // timer 1 interrupt on
    }

    // Out: TOP = milliseconds since reset. The four bytes are copied with interrupts
    // disabled, so the value is never torn by a carry between bytes.
    Millis()
    {
        PHP
        SEI
        LDA ZP.TICK0
        STA ZP.TOP0
        LDA ZP.TICK1
        STA ZP.TOP1
        LDA ZP.TICK2
        STA ZP.TOP2
        LDA ZP.TICK3
        STA ZP.TOP3
        PLP
        SEC
    }

    // TOP = milliseconds to wait (unsigned 32-bit). TOP is preserved.
    // Waits until (now - start) >= TOP, which stays correct when the counter wraps.
    Delay()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M4, X                // M4..M7 = delay
            DEX
            if (MI) { break; }
        }
        Millis();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M0, X                // M0..M3 = start
            DEX
            if (MI) { break; }
        }
        loop
        {
            Millis();
            SEC
            LDA ZP.TOP0
            SBC ZP.M0
            STA ZP.TOP0
            LDA ZP.TOP1
            SBC ZP.M1
            STA ZP.TOP1
            LDA ZP.TOP2
            SBC ZP.M2
            STA ZP.TOP2
            LDA ZP.TOP3
            SBC ZP.M3
            STA ZP.TOP3                 // TOP = elapsed
            LDA ZP.TOP0
            CMP ZP.M4
            LDA ZP.TOP1
            SBC ZP.M5
            LDA ZP.TOP2
            SBC ZP.M6
            LDA ZP.TOP3
            SBC ZP.M7
            if (C) { break; }           // elapsed >= delay
        }
        LDX #3
        loop
        {
            LDA ZP.M4, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        SEC
    }

    // Out: TOP = seconds since reset (Millis / 1000, as Millis / 8 / 125).
    Seconds()
    {
        Millis();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.M0, X
            DEX
            if (MI) { break; }
        }
        LDX #3
        loop
        {
            LSR ZP.M3
            ROR ZP.M2
            ROR ZP.M1
            ROR ZP.M0
            DEX
            if (Z) { break; }
        }
        LDA #125
        STA ZP.M4
        Long.DivideByByte();
        LDX #3
        loop
        {
            LDA ZP.M0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
        SEC
    }
}

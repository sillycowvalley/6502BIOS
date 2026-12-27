unit Serial
{
    // Console: interrupt driven receive into a 256-byte ring buffer, polled transmit.
    // v2: TL16C550C (UART_16C550) with automatic RTS/CTS: when the ring buffer is nearly full
    // the ISR leaves bytes in the UART's FIFO, so the UART lowers RTS and the sender waits.

    const byte ctrlC     = 0x03;
    const byte highWater = 240;     // pause receiving when this many bytes are waiting
    const byte lowWater  = 64;      // resume when fewer than this are waiting

    // UART line status bits, tested with BBR / BBS: bit 0 = data ready, bit 5 = transmit
    // holding register empty.

    // Interrupts must be disabled. 115200 baud (divisor 1 from 1.8432 MHz), 8-N-1, FIFOs on,
    // automatic RTS/CTS, receive interrupt on.
    Initialize()
    {
        STZ ZP.SerialInWritePointer
        STZ ZP.SerialInReadPointer
        LDA #0x80
        STA ZP.UARTLCR              // divisor latch
        LDA #1
        STA ZP.UARTDATA
        STZ ZP.UARTIER
        LDA #0x03
        STA ZP.UARTLCR              // 8-N-1
        LDA #0x07
        STA ZP.UARTFCR              // FIFOs on and cleared
        STZ Slots.TxRoom            // the first character waits for an empty FIFO
        LDA #0x23
        STA ZP.UARTMCR              // DTR, RTS, automatic flow control
        LDA #0x01
        STA ZP.UARTIER              // receive interrupt
    }

    // Receive interrupt service: called by IRQ() with A and X saved. Takes every byte the
    // FIFO holds, unless receiving is paused (Flag.XOff).
    ISR()
    {
        loop
        {
            if (BBS2, ZP.FLAGS) { return; }    // Flag.XOff: paused, the bytes wait in the FIFO
            if (BBR0, ZP.UARTLSR) { return; }  // data ready: nothing received
            LDA ZP.UARTDATA
            received();
        }
    }

    // The keyboard's bytes (Flag.Input), in every interrupt: as if they came from the serial port. While
    // receiving is paused they wait in the keyboard's card.
    Keys()
    {
        loop
        {
            if (BBS2, ZP.FLAGS) { return; }    // Flag.XOff
            input();
            if (NC) { return; }
            received();
        }
    }

    input()
    {
        JMP [Address.InputVector]       // C set: A = a byte; C clear: no more
    }

    // A = a byte received, into the ring buffer; Ctrl-C sets the break flag instead.
    received()
    {
        CMP # ctrlC
        if (Z)
        {
            Args.Break();               // the break flag; the queued lines dropped (up to a '!' line)
            return;
        }
        LDX ZP.SerialInWritePointer
        STA Address.SerialInBuffer, X
        INX
        STX ZP.SerialInWritePointer
        TXA
        SEC
        SBC ZP.SerialInReadPointer      // bytes waiting
        CMP # highWater
        if (C)
        {
            STZ ZP.UARTIER              // pause: no receive interrupt until WaitForChar resumes
            SMB2 ZP.FLAGS               // Flag.XOff
        }
    }

    // A = character. Preserves A, X and Y. The 16550's transmit FIFO holds 16 characters:
    // once it is empty (THRE) 16 can be written without waiting, so the work between
    // characters overlaps the line. Slots.TxRoom counts the room left, less one.
    // With a screen (Address.ScreenVector) the driver draws the character first.
    WriteChar()
    {
        if (BBS5, ZP.FLAGS) { screen(); }      // Flag.Screen
        DEC Slots.TxRoom
        if (MI)
        {
            loop
            {
                if (BBS5, ZP.UARTLSR) { break; }   // transmit FIFO empty
            }
            PHA
            LDA #15
            STA Slots.TxRoom
            PLA
        }
        STA ZP.UARTDATA
    }

    screen()
    {
        JMP [Address.ScreenVector]      // it preserves A, X and Y
    }

    // Out: A = next character (blocks). Returns Ctrl-C (0x03) when a break is pending,
    // and clears the break: the program has taken it, so its break handler does not get it.
    // Preserves X and Y.
    WaitForChar()
    {
        PHX
        loop
        {
            if (BBS0, ZP.FLAGS)     // Flag.Break (an ISR setting it again before the RMB is harmless)
            {
                RMB0 ZP.FLAGS
                STZ Buffers.BreakPending
                PLX
                LDA # ctrlC
                SEC
                return;
            }
            LDX ZP.SerialInReadPointer
            CPX ZP.SerialInWritePointer
            if (NZ) { break; }
        }
        LDA Address.SerialInBuffer, X
        INX
        STX ZP.SerialInReadPointer
        PHA
        if (BBS2, ZP.FLAGS)         // Flag.XOff
        {
            // Receiving is paused: resume once the buffer has drained. Interrupts stay off
            // from the test until then, so the ISR cannot pause in between.
            PHP
            SEI
            LDA ZP.SerialInWritePointer
            SEC
            SBC ZP.SerialInReadPointer
            CMP # lowWater
            if (NC)
            {
                RMB2 ZP.FLAGS       // Flag.XOff
                LDA #0x01
                STA ZP.UARTIER          // resume: the ISR empties the FIFO, the UART raises RTS
            }
            PLP
        }
        PLA
        PLX
        SEC
    }

    // Out: C set if a character or a break is waiting.
    IsAvailable()
    {
        if (BBS0, ZP.FLAGS)         // Flag.Break
        {
            SEC
            return;
        }
        LDA ZP.SerialInReadPointer
        EOR ZP.SerialInWritePointer
        CMP #1                      // C set if they differ
    }

    // Out: C set if Ctrl-C or NMI was seen since the last test. Clears the break (the program's
    // break handler does not get it).
    IsBreak()
    {
        CLC
        if (BBS0, ZP.FLAGS)         // Flag.Break
        {
            RMB0 ZP.FLAGS
            STZ Buffers.BreakPending
            SEC
        }
    }
}

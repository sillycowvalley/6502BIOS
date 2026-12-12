unit Serial
{
    // Console: interrupt driven receive into a 256-byte ring buffer, polled transmit.
    // v1: 6850 ACIA with XON/XOFF flow control.
    // v2: TL16C550C (UART_16C550) with automatic RTS/CTS: when the ring buffer is nearly full
    // the ISR leaves bytes in the UART's FIFO, so the UART lowers RTS and the sender waits.
    // v3: FT245R USB FIFO (USB_FT245), the same way: bytes wait in the chip, USB holds the PC.

    const byte xon       = 0x11;
    const byte xoff      = 0x13;
    const byte ctrlC     = 0x03;
    const byte highWater = 240;     // send XOFF when this many bytes are waiting
    const byte lowWater  = 64;      // send XON when fewer than this are waiting

#ifdef USB_FT245
    // v3: the FT245R USB FIFO. FIFOSTATUS bit 7 = a byte is waiting, bit 6 = room to send,
    // bit 0 = the receive interrupt enable. When the ring buffer is nearly full the ISR turns
    // the interrupt off: bytes wait in the chip, and when its 128 are full USB holds the PC off.

    // Interrupts must be disabled.
    Initialize()
    {
        STZ ZP.SerialInWritePointer
        STZ ZP.SerialInReadPointer
        LDA #0x01
        STA ZP.FIFOSTATUS           // receive interrupt
    }

    // Receive interrupt service: called by IRQ() with A and X saved. Takes every byte the
    // chip holds, unless receiving is paused (Flag.XOff).
    ISR()
    {
        loop
        {
            if (BBS2, ZP.FLAGS) { return; }    // Flag.XOff: paused, the bytes wait in the chip
            if (BBR7, ZP.FIFOSTATUS) { return; }   // nothing received
            LDA ZP.FIFODATA
            CMP # ctrlC
            if (Z)
            {
                if (BBR5, ZP.FLAGS)     // Flag.Raw (XMODEM): Ctrl-C is data
                {
                    SMB0 ZP.FLAGS       // Flag.Break
                    continue;
                }
            }
            LDX ZP.SerialInWritePointer
            STA Address.SerialInBuffer, X
            INX
            STX ZP.SerialInWritePointer
            TXA
            SEC
            SBC ZP.SerialInReadPointer  // bytes waiting
            CMP # highWater
            if (C)
            {
                STZ ZP.FIFOSTATUS       // pause: no receive interrupt until WaitForChar resumes
                SMB2 ZP.FLAGS           // Flag.XOff
            }
        }
    }

    // A = character. Preserves A, X and Y.
    WriteChar()
    {
        loop
        {
            if (BBS6, ZP.FIFOSTATUS) { break; }    // room to send
        }
        STA ZP.FIFODATA
    }
#else
#ifdef UART_16C550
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
            CMP # ctrlC
            if (Z)
            {
                SMB0 ZP.FLAGS           // Flag.Break
                continue;
            }
            LDX ZP.SerialInWritePointer
            STA Address.SerialInBuffer, X
            INX
            STX ZP.SerialInWritePointer
            TXA
            SEC
            SBC ZP.SerialInReadPointer  // bytes waiting
            CMP # highWater
            if (C)
            {
                STZ ZP.UARTIER          // pause: no receive interrupt until WaitForChar resumes
                SMB2 ZP.FLAGS           // Flag.XOff
            }
        }
    }

    // A = character. Preserves A, X and Y.
    WriteChar()
    {
        loop
        {
            if (BBS5, ZP.UARTLSR) { break; }   // transmit holding register empty
        }
        STA ZP.UARTDATA
    }
#else
    // ACIA status bits, tested with BBR / BBS: bit 0 = rdrf (receive data register full),
    // bit 1 = tdre (transmit data register empty).

    // Interrupts must be disabled.
    Initialize()
    {
        STZ ZP.SerialInWritePointer
        STZ ZP.SerialInReadPointer
        LDA #0x03
        STA ZP.ACIACONTROL          // master reset
        LDA #0x96
        STA ZP.ACIACONTROL          // receive interrupt, 8-N-1, clock / 64
    }

    // Receive interrupt service: called by IRQ() with A and X saved.
    ISR()
    {
        if (BBR0, ZP.ACIASTATUS) { return; }   // rdrf: nothing received
        LDA ZP.ACIADATA
        CMP # ctrlC
        if (Z)
        {
            SMB0 ZP.FLAGS           // Flag.Break
            return;
        }
        LDX ZP.SerialInWritePointer
        STA Address.SerialInBuffer, X
        INX
        CPX ZP.SerialInReadPointer
        if (Z) { return; }          // full: the byte is dropped (XOFF went out at highWater)
        STX ZP.SerialInWritePointer
        TXA
        SEC
        SBC ZP.SerialInReadPointer  // bytes waiting
        CMP # highWater
        if (C)
        {
            if (BBR2, ZP.FLAGS)     // Flag.XOff: not sent yet
            {
                SMB2 ZP.FLAGS
                LDA # xoff
                transmit();
            }
        }
    }

    // Sends A, waiting for the transmitter. Only for code that runs with interrupts
    // disabled (the ISR, or inside SEI / PLP).
    transmit()
    {
        loop
        {
            if (BBS1, ZP.ACIASTATUS) { break; }    // tdre
        }
        STA ZP.ACIADATA
    }

    // A = character. Preserves A, X and Y.
    // The status test and the write happen with interrupts disabled, so the ISR's XOFF
    // can never land between them.
    WriteChar()
    {
        loop
        {
            PHP
            SEI
            if (BBS1, ZP.ACIASTATUS) { break; }    // tdre
            PLP
        }
        STA ZP.ACIADATA
        PLP
    }
#endif
#endif

    // Out: A = next character (blocks). Returns Ctrl-C (0x03) when a break is pending,
    // and clears the break. Preserves X and Y.
    WaitForChar()
    {
        PHX
        loop
        {
            if (BBS0, ZP.FLAGS)     // Flag.Break (an ISR setting it again before the RMB is harmless)
            {
                RMB0 ZP.FLAGS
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
            // XOFF is out (v2: receiving is paused): send XON (v2: resume) once the buffer has
            // drained. Interrupts stay off from the test until then, so the ISR cannot pause
            // in between.
            PHP
            SEI
            LDA ZP.SerialInWritePointer
            SEC
            SBC ZP.SerialInReadPointer
            CMP # lowWater
            if (NC)
            {
                RMB2 ZP.FLAGS       // Flag.XOff
#ifdef USB_FT245
                LDA #0x01
                STA ZP.FIFOSTATUS       // resume: the ISR empties the chip
#else
#ifdef UART_16C550
                LDA #0x01
                STA ZP.UARTIER          // resume: the ISR empties the FIFO, the UART raises RTS
#else
                LDA # xon
                transmit();
#endif
#endif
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
        CMP ZP.SerialInWritePointer
        CLC
        if (NZ) { SEC }
    }

    // Out: C set if Ctrl-C or NMI was seen since the last test. Clears the break.
    IsBreak()
    {
        CLC
        if (BBS0, ZP.FLAGS)         // Flag.Break
        {
            RMB0 ZP.FLAGS
            SEC
        }
    }
}

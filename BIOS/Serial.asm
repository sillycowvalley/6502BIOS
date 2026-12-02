unit Serial
{
    // 6850 ACIA console: interrupt driven receive into a 256-byte ring buffer with
    // XON/XOFF flow control, polled transmit.

    const byte xon       = 0x11;
    const byte xoff      = 0x13;
    const byte ctrlC     = 0x03;
    const byte highWater = 240;     // send XOFF when this many bytes are waiting
    const byte lowWater  = 64;      // send XON when fewer than this are waiting

    const byte rdrf      = 0x01;    // status: receive data register full
    const byte tdre      = 0x02;    // status: transmit data register empty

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
        LDA ZP.ACIASTATUS
        AND # rdrf
        if (Z) { return; }
        LDA ZP.ACIADATA
        CMP # ctrlC
        if (Z)
        {
            LDA # Flag.Break
            TSB ZP.FLAGS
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
            LDA # Flag.XOff
            TSB ZP.FLAGS
            if (Z)                  // not sent yet
            {
                LDA # xoff
                transmit();
            }
        }
    }

    // Sends A, waiting for the transmitter. Only for code that runs with interrupts
    // disabled (the ISR, or inside SEI / PLP).
    transmit()
    {
        PHA
        loop
        {
            LDA ZP.ACIASTATUS
            AND # tdre
            if (NZ) { break; }
        }
        PLA
        STA ZP.ACIADATA
    }

    // A = character. Preserves A, X and Y.
    // The status test and the write happen with interrupts disabled, so the ISR's XOFF
    // can never land between them.
    WriteChar()
    {
        PHX
        TAX
        loop
        {
            PHP
            SEI
            LDA ZP.ACIASTATUS
            AND # tdre
            if (NZ) { break; }
            PLP
        }
        STX ZP.ACIADATA
        PLP
        TXA
        PLX
    }

    // Out: A = next character (blocks). Returns Ctrl-C (0x03) when a break is pending,
    // and clears the break. Preserves X and Y.
    WaitForChar()
    {
        PHX
        loop
        {
            LDA # Flag.Break
            TRB ZP.FLAGS
            if (NZ)
            {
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
        LDA # Flag.XOff
        BIT ZP.FLAGS
        if (NZ)
        {
            // XOFF is out: send XON once the buffer has drained. Interrupts stay off from
            // the test until XON is sent, so the ISR cannot send XOFF in between.
            PHP
            SEI
            LDA ZP.SerialInWritePointer
            SEC
            SBC ZP.SerialInReadPointer
            CMP # lowWater
            if (NC)
            {
                LDA # Flag.XOff
                TRB ZP.FLAGS
                LDA # xon
                transmit();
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
        LDA # Flag.Break
        BIT ZP.FLAGS
        if (NZ)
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
        LDA # Flag.Break
        TRB ZP.FLAGS
        CLC
        if (NZ) { SEC }
    }
}

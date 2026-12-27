unit Clock
{
    // The Reggie-16 real-time clock card in a slot of the v3 board: a DS12885, its 128 registers
    // reached through an index and a data word (Boards/HopperSBCv3/HopperSBCv3.md; TTLSim's RTC_Card.md).
    // Storing a register's number reads that register into the card's latch. The card wants 2.5 us from
    // each store to its next access, which Wait() keeps. The window is addressed absolutely only.

    const uint HighByte = 0xE008;       // the window's high byte: 0 after a read of the clock
    const uint Index    = 0xE00A;
    const uint Data     = 0xE00B;

    const byte RegA = 10;               // bit 7 an update is due, bits 6-4 010: the oscillator runs
    const byte RegB = 11;               // bit 7 SET, bit 2 binary, bit 1 24 hours
    const byte RegC = 12;
    const byte RegD = 13;               // 0x80: the cell is good

    // The time, in the order Set writes it: no step on the way names a date that is not one.
    const byte Time   = 0x60;
    const byte Year   = Time+0;         // 0-99: 2000-2099
    const byte Month  = Time+1;         // 1-12
    const byte Day    = Time+2;         // 1-31
    const byte Week   = Time+3;         // 1-7, Sunday is 1
    const byte Hour   = Time+4;         // 0-23
    const byte Minute = Time+5;
    const byte Second = Time+6;
    const byte tries  = Time+7;         // 2 bytes

    const byte[] Registers = { 9, 8, 7, 6, 4, 2, 0 };

    // 41 cycles and more: 2.5 us is 37 at 14.7456 MHz. Preserves A, X and Y.
    Wait()
    {
        PHA
        LDA #8
        loop
        {
            DEC A
            if (Z) { break; }
        }
        PLA
    }

    // Input: X = the register. Output: A = its value. Preserves X and Y.
    Read()
    {
        STX Index
        Wait();
        LDA Data
    }

    // Input: X = the register, A = the value. Preserves A, X and Y.
    Write()
    {
        STX Index
        Wait();
        STA Data
        Wait();
    }

    // Output: C set if a clock card with a good cell answers. Register C never reads 0x80, so a
    // byte that happens to hold 0x80 (the v2 board has RAM here) is not taken for the card.
    IsPresent()
    {
        LDX # RegD
        Read();
        CMP #0x80
        if (Z)
        {
            LDX # RegC
            Read();
            CMP #0x80
            if (NZ)
            {
                SEC
                return;
            }
        }
        CLC
    }

    // Output: C set if the chip is running with a time set as Set sets it.
    IsSet()
    {
        LDX # RegB
        Read();
        AND #0x86
        CMP #0x06
        if (Z)
        {
            LDX # RegA
            Read();
            AND #0x70
            CMP #0x20
            if (Z) { return; }          // C set by the compare
        }
        CLC
    }

    // Reads the time into the fields, clear of the chip's update. C clear: the update never ended.
    Get()
    {
        STZ tries
        STZ tries+1
        LDX # RegA
        loop
        {
            Read();
            if (PL) { break; }          // 244 us or more until the next update
            INC tries
            if (Z)
            {
                INC tries+1
                if (Z) { CLC return; }
            }
        }
        LDY #6
        loop
        {
            LDX Registers, Y
            Read();
            STA Time, Y
            DEY
            if (MI) { break; }
        }
        SEC
    }

    // Sets the chip to the time in the fields, binary and 24 hours, and starts it.
    Set()
    {
        LDX # RegB
        LDA #0x86                       // SET: the chip does not count what is being written
        Write();
        LDX # RegA
        LDA #0x20                       // the oscillator on
        Write();
        LDX #7
        LDA #1                          // day 1 first: every month has one
        Write();
        LDY #0
        loop
        {
            LDX Registers, Y
            LDA Time, Y
            Write();
            INY
            CPY #7
            if (Z) { break; }
        }
        LDX # RegB
        LDA #0x06
        Write();
    }
}

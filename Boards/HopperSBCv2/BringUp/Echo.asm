// Bring-up stage 3 for the Hopper SBC v2: the UART (U8) added to stage 2's chips.
// Sets up the TL16C550C (115200 baud from the 1.8432 MHz crystal, 8N1, FIFOs, automatic RTS/CTS),
// prints a banner, then sends back every key it receives (Enter as a new line) and flips the user
// LED (D2, PA0) on each one.
// Echo.hex beside it is this file built, all 8K, for Xgpro; BringUpRomTests checks they match.
// Tested by tests/Hopper6502.Integration.Tests/BringUpRomTests.cs.
program Echo
{
    #define CPU_65C02
    #define ROM_8K

    // TL16C550C
    const byte uartData = 0xE8;     // RBR / THR; DLL with DLAB
    const byte uartIer  = 0xE9;     // DLM with DLAB
    const byte uartFcr  = 0xEA;
    const byte uartLcr  = 0xEB;
    const byte uartMcr  = 0xEC;
    const byte uartLsr  = 0xED;

    // W65C22S
    const byte viaPortA = 0xF1;
    const byte viaDdrA  = 0xF3;

    // zero page
    const uint text     = 0x12;
    const byte textL    = 0x12;
    const byte textH    = 0x13;

    const string banner = "Hopper 6502 SBC v2: ECHO\r\n";

    Hopper()
    {
        LDA #0x01
        STA viaDdrA                 // PA0 an output
        STZ viaPortA                // LED off
        initUart();

        LDA #(banner % 256) STA textL LDA #(banner / 256) STA textH
        printString();

        loop
        {
            loop
            {
                LDA uartLsr
                AND #0x01           // DR: a byte has arrived
                if (NZ) { break; }
            }
            LDA uartData
            printChar();
            CMP #0x0D
            if (Z)
            {
                LDA #0x0A
                printChar();
            }
            INC viaPortA
        }
    }

    // 115200 baud, 8 data bits, no parity, 1 stop bit, FIFOs on (trigger 14), automatic RTS/CTS.
    initUart()
    {
        LDA #0x80
        STA uartLcr                 // DLAB: the divisor latch
        LDA #1
        STA uartData                // DLL
        STZ uartIer                 // DLM
        LDA #0x03
        STA uartLcr                 // 8N1, DLAB off
        LDA #0xC7
        STA uartFcr                 // FIFOs on and cleared, receive trigger 14
        LDA #0x22
        STA uartMcr                 // RTS on, automatic flow control
    }

    // Sends A when the transmit holding register is empty. A is kept.
    printChar()
    {
        PHA
        loop
        {
            LDA uartLsr
            AND #0x20               // THRE
            if (NZ) { break; }
        }
        PLA
        STA uartData
    }

    // Prints the zero-terminated string at [text].
    printString()
    {
        LDY #0
        loop
        {
            LDA [text], Y
            if (Z) { break; }
            printChar();
            INY
        }
    }
}

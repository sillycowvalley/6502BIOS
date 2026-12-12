unit CPrint
{
    // The C runtime's printing (Applets/C/Docs/CC.md): putchar and printf's text and conversions.
    uses "CZP"

    const byte sysPrintString = 0x22;
    const byte sysPrintChar   = 0x24;
    const byte sysPrintHex    = 0x26;
    const byte sysLongPrint   = 0x3E;

    const byte crtTemp = 0x5E;

    // printf's %d: prints the int in TOP0-1
    PrintInt()
    {
        LDA ZP.TOP1
        ASL A
        LDA #0
        if (C) { LDA #0xFF }
        STA ZP.TOP2
        STA ZP.TOP3
        LDX #sysLongPrint bios();
    }

    // printf's %ld: prints the long in TOP0-3
    PrintLong()
    {
        LDX #sysLongPrint bios();
    }

    // Prints the string at A (low), Y (high)
    Text()
    {
        STA ZP.STRL
        STY ZP.STRH
        LDX #sysPrintString bios();
    }

    // printf's %u: prints TOP0-3 (the caller cleared the bytes above its value)
    PrintUnsigned()
    {
        // Long.Print takes it as signed: a 16-bit value is never negative here
        LDX #sysLongPrint bios();
    }

    // printf's %x: prints TOP0-3 in hexadecimal, at least A digits (leading zero bytes left out)
    PrintHex()
    {
        STA crtTemp
        LDX #3
        loop
        {
            // byte X is printed if it is not 0, if one above it was, or if the width needs it
            CPX #0
            if (Z) { break; }
            LDA ZP.TOP0, X
            if (NZ) { break; }
            TXA
            ASL A               // the width needs byte X if it is over 2X digits
            CMP crtTemp
            if (C) { DEX continue; }
            break;
        }
        loop
        {
            LDA ZP.TOP0, X
            PHX
            LDX #sysPrintHex bios();
            PLX
            DEX
            if (MI) { break; }
        }
    }

    // printf's %s: prints the string at TOP0-1
    PrintString()
    {
        LDA ZP.TOP0
        STA ZP.STRL
        LDA ZP.TOP1
        STA ZP.STRH
        LDX #sysPrintString bios();
    }

    // putchar and printf's text: prints A
    Char()
    {
        LDX #sysPrintChar
        JMP [ZP.BIOSDISPATCH]
    }

    // the BIOS call X
    bios()
    {
        JMP [ZP.BIOSDISPATCH]
    }
}

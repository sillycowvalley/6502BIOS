program Receive
{
    // receive path: saves what arrives on the serial port as the data file NAME on the disk.
    // The bytes come as pairs of hex digits (upper case); spaces and line ends between them are
    // ignored, and a '.' ends the file. <Ctrl><C> ends it too. Prints "ready" when it is waiting
    // for data and "saved 0xNNNN bytes" when the file is written; if a write fails part way, it
    // reads the rest of the file to its '.' and then prints "save failed".
    //
    // The IDE's Tools -> Copy File to Board uploads this applet and drives it. Hex keeps the
    // data clear of XON, XOFF and <Ctrl><C>; the BIOS's XON/XOFF paces the sender while a page
    // is written to the disk.

    #define CPU_65C02

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Char"
    uses "../System/File"
    uses "../System/Print"
    uses "../System/Serial"

    const byte fill     = 0x60;   // bytes waiting in the buffer
    const byte high     = 0x61;   // the first digit of a pair
    const byte haveHigh = 0x62;   // bit 7 set while 'high' holds a digit
    const byte totalL   = 0x63;   // bytes received
    const byte totalH   = 0x64;
    const byte digit    = 0x65;   // the second digit of a pair

    const byte pageSize = 128;    // Address.HexBuffer holds 128 bytes (HEX is not running)

    const string usage     = "usage: receive path\n";
    const string ready     = "ready\n";
    const string savedText = "saved 0x";
    const string bytesText = " bytes\n";
    const string failed    = "save failed\n";

    Hopper()
    {
        Args.Count();
        CMP #2
        if (NC)
        {
            LDA #(usage % 256) STA ZP.STRL
            LDA #(usage / 256) STA ZP.STRH
            Print.String();
            return;
        }
        LDA #1
        Args.GetArg();              // ZP.STR = the name
        File.StartSave();
        if (NC) { fail(); return; }

        STZ fill
        STZ haveHigh
        STZ totalL
        STZ totalH
        LDA #(ready % 256) STA ZP.STRL
        LDA #(ready / 256) STA ZP.STRH
        Print.String();

        loop
        {
            Serial.WaitForChar();
            CMP #'.'
            if (Z) { break; }
            CMP # Char.CtrlC
            if (Z) { break; }
            hexValue();
            if (NC) { continue; }   // a space or a line end
            BIT haveHigh
            if (PL)
            {
                STA high
                LDA #0x80
                STA haveHigh
                continue;
            }
            STA digit
            STZ haveHigh
            LDA high
            ASL A ASL A ASL A ASL A
            ORA digit
            LDX fill
            STA Address.HexBuffer, X
            INC fill
            INC totalL
            if (Z) { INC totalH }
            LDA fill
            CMP # pageSize
            if (Z)
            {
                flush();
                if (NC) { drain(); fail(); return; }
            }
        }
        LDA fill
        if (NZ)
        {
            flush();
            if (NC) { fail(); return; }
        }
        LDA #0x00                   // a data file, not an executable
        File.EndSave();
        if (NC) { fail(); return; }

        LDA #(savedText % 256) STA ZP.STRL
        LDA #(savedText / 256) STA ZP.STRH
        Print.String();
        LDA totalH Print.Hex();
        LDA totalL Print.Hex();
        LDA #(bytesText % 256) STA ZP.STRL
        LDA #(bytesText / 256) STA ZP.STRH
        Print.String();
    }

    // Writes the buffer to the file. Output: C set on success.
    flush()
    {
        LDA #(Address.HexBuffer % 256) STA File.SectorSourceL
        LDA #(Address.HexBuffer / 256) STA File.SectorSourceH
        LDA fill STA File.TransferLengthL
        STZ File.TransferLengthH
        File.AppendStream();
        STZ fill                    // STZ leaves C alone
    }

    // A write failed part way: reads the rest of the file (to its '.', or <Ctrl><C>) and drops
    // it, so the sender's remaining lines do not reach the shell as commands.
    drain()
    {
        loop
        {
            Serial.WaitForChar();
            CMP #'.'
            if (Z) { break; }
            CMP # Char.CtrlC
            if (Z) { break; }
        }
    }

    fail()
    {
        LDA #(failed % 256) STA ZP.STRL
        LDA #(failed / 256) STA ZP.STRH
        Print.String();
    }

    // A hex digit's value. Input: A = a character. Output: C set and A = 0-15 for '0'-'9' and
    // 'A'-'F'; C clear for anything else.
    hexValue()
    {
        CMP #'0'
        if (NC) { CLC return; }
        CMP #0x3A                   // past '9'
        if (NC)
        {
            SEC
            SBC #'0'
            SEC
            return;
        }
        CMP #'A'
        if (NC) { CLC return; }
        CMP #0x47                   // past 'F'
        if (NC)
        {
            SEC
            SBC #0x37               // 'A' - 10
            SEC
            return;
        }
        CLC
    }
}

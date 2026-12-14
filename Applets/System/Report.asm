unit Report
{
    // For the /bin commands that go on after one path fails (rm, mkdir, rmdir, mv, cp, cat):
    // prints "path: message" for the error, as the shell would print the message alone, and
    // clears LastError so the shell prints nothing more.

    // The messages for 0x10-0x20 (Docs/Errors.md), then Report's own (never left in LastError):
    // 0x1C "not a directory", 0x1D "cannot remove" and 0x1E "not a number". An empty one is printed "error xx".
    const string messages = "file not found|filename expected|filename too long|illegal filename|directory full|disk full|disk error|||directory not empty|is a directory|file exists|not a directory|cannot remove|not a number||out of memory";

    const string errorWord = "error ";

    const byte NotADirectory = 0x1C;
    const byte CannotRemove  = 0x1D;
    const byte NotANumber    = 0x1E;

    // In: STR = the path, A = the error (LastError, NotADirectory or CannotRemove).
    Error()
    {
        PHA
        Print.String();
        LDA #':'
        Print.Char();
        Print.Space();
        STZ ZP.LastError
        PLA
        PHA
        SEC
        SBC #0x10
        CMP #(0x20 - 0x10 + 1)
        if (NC)                         // one of the table's
        {
            TAX                         // X = how many to skip
            LDY #0
            loop
            {
                CPX #0
                if (Z) { break; }
                LDA messages, Y
                INY
                CMP #'|'
                if (Z) { DEX }
            }
            LDA messages, Y
            if (NZ)
            {
                CMP #'|'
                if (NZ)
                {
                    PLA
                    loop
                    {
                        LDA messages, Y
                        if (Z) { break; }
                        CMP #'|'
                        if (Z) { break; }
                        PHY
                        Print.Char();
                        PLY
                        INY
                    }
                    Print.NewLine();
                    return;
                }
            }
        }
        LDA #(errorWord % 256)          // "error xx"
        STA ZP.STRL
        LDA #(errorWord / 256)
        STA ZP.STRH
        Print.String();
        PLA
        Print.Hex();
        Print.NewLine();
    }
}

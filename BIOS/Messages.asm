unit Messages
{
    const string ClearScreen  = "\e[2J\e[H";
    // The BIOS version (major.minor), shown at boot. Bumped by hand when a BIOS change lands on main.
    const string SystemReady  = "system ready 1.11\n";
    const string Memory       = "memory ";
    const string BytesFree    = " bytes free\n";
    const string Disk         = "disk ";
    const string NotFound     = "not found\n";
    const string NotFormatted = "not formatted\n";
    const string Prompt       = " $ ";
    const string Overwrite    = "overwrite (y/n)? ";
    const string FormatDisk   = "format disk (y/n)? ";
    const string BadHex       = "bad hex\n";
    const string SendHex      = "send hex:\n";
    const string Error        = "error ";

    const string invalidSystemCall = "invalid system call";
    const string fileNotFound      = "file not found";
    const string filenameExpected  = "filename expected";
    const string filenameTooLong   = "filename too long";
    const string illegalFilename   = "illegal filename";
    const string directoryFull     = "directory full";
    const string diskFull          = "disk full";
    const string diskError         = "disk error";
    const string outOfMemory       = "out of memory";
    const string heapCorrupt       = "heap corrupt";
    const string divisionByZero    = "division by zero";
    const string numericOverflow   = "numeric overflow";
    const string directoryNotEmpty = "directory not empty";
    const string isADirectory      = "is a directory";
    const string fileExists        = "file exists";
    const byte errorCount          = 15;

    const byte[] errorCodes = {
        ErrorID.InvalidSystemCall, ErrorID.FileNotFound, ErrorID.FilenameExpected,
        ErrorID.FilenameTooLong, ErrorID.IllegalFilename, ErrorID.DirectoryFull,
        ErrorID.EEPROMFull, ErrorID.EEPROMError, ErrorID.OutOfMemory,
        ErrorID.HeapCorrupt, ErrorID.DivisionByZero, ErrorID.NumericOverflow,
        ErrorID.DirectoryNotEmpty, ErrorID.IsADirectory, ErrorID.FileExists
    };
    const uint[] errorTexts = {
        invalidSystemCall, fileNotFound, filenameExpected,
        filenameTooLong, illegalFilename, directoryFull,
        diskFull, diskError, outOfMemory,
        heapCorrupt, divisionByZero, numericOverflow,
        directoryNotEmpty, isADirectory, fileExists
    };

    // A = message address low, Y = high
    Show()
    {
        Print.AY();
    }

    // Prints the message for the error code in A (or "error xx"), then a new line.
    ShowError()
    {
        LDX #0
        loop
        {
            CMP errorCodes, X
            if (Z)
            {
                TXA
                ASL A
                TAX
                LDA errorTexts, X
                LDY errorTexts + 1, X
                Print.AY();
                break;
            }
            INX
            CPX # errorCount
            if (Z)
            {
                PHA
                LDA #(Error % 256)
                LDY #(Error / 256)
                Print.AY();
                PLA
                Print.Hex();
                break;
            }
        }
        Print.NewLine();
    }
}

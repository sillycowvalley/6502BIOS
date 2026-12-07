unit Messages
{
    const string ClearScreen  = "\e[2J\e[H";
    const string SystemReady  = "SYSTEM READY\n";
    const string Memory       = "MEMORY ";
    const string BytesFree    = " BYTES FREE\n";
#ifdef CFDISK
    const string EEPROM       = "DISK ";
#else
    const string EEPROM       = "EEPROM ";
#endif
    const string NotFound     = "NOT FOUND\n";
    const string NotFormatted = "NOT FORMATTED\n";
    const string Prompt       = "> ";
    const string Overwrite    = "OVERWRITE (Y/N)? ";
#ifdef CFDISK
    const string FormatEEPROM = "FORMAT DISK (Y/N)? ";
#else
    const string FormatEEPROM = "FORMAT EEPROM (Y/N)? ";
#endif
    const string BadHex       = "BAD HEX\n";
#ifdef HOPPER_V3
    const string Flashed      = "FLASHED: PRESS RESET\n";
#endif
    const string SendHex      = "SEND HEX:\n";
    const string Error        = "ERROR ";

    const string invalidSystemCall = "INVALID SYSTEM CALL";
    const string fileNotFound      = "FILE NOT FOUND";
    const string filenameExpected  = "FILENAME EXPECTED";
    const string filenameTooLong   = "FILENAME TOO LONG";
    const string illegalFilename   = "ILLEGAL FILENAME";
    const string directoryFull     = "DIRECTORY FULL";
#ifdef CFDISK
    const string eepromFull        = "DISK FULL";
    const string eepromError       = "DISK ERROR";
#else
    const string eepromFull        = "EEPROM FULL";
    const string eepromError       = "EEPROM ERROR";
#endif
    const string outOfMemory       = "OUT OF MEMORY";
    const string heapCorrupt       = "HEAP CORRUPT";
    const string divisionByZero    = "DIVISION BY ZERO";
    const string numericOverflow   = "NUMERIC OVERFLOW";
#ifdef HOPPER_V3
    const string flashError        = "FLASH ERROR";
    const string transferFailed    = "TRANSFER FAILED";
    const byte errorCount          = 14;
#else
    const byte errorCount          = 12;
#endif

    const byte[] errorCodes = {
        ErrorID.InvalidSystemCall, ErrorID.FileNotFound, ErrorID.FilenameExpected,
        ErrorID.FilenameTooLong, ErrorID.IllegalFilename, ErrorID.DirectoryFull,
        ErrorID.EEPROMFull, ErrorID.EEPROMError, ErrorID.OutOfMemory,
        ErrorID.HeapCorrupt, ErrorID.DivisionByZero, ErrorID.NumericOverflow
#ifdef HOPPER_V3
        , ErrorID.FlashError, ErrorID.TransferFailed
#endif
    };
    const uint[] errorTexts = {
        invalidSystemCall, fileNotFound, filenameExpected,
        filenameTooLong, illegalFilename, directoryFull,
        eepromFull, eepromError, outOfMemory,
        heapCorrupt, divisionByZero, numericOverflow
#ifdef HOPPER_V3
        , flashError, transferFailed
#endif
    };

    // A = message address low, Y = high
    Show()
    {
        Print.AY();
    }

    // Prints the message for the error code in A (or "ERROR xx"), then a new line.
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

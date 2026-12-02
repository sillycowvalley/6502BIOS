# Error Codes

A failing call clears C and stores one of these codes in `ZP.LastError` (`0x01`).
The shell prints the message and clears `LastError` after each command.

| Code | Name | Message |
|------|------|---------|
| `0x00` | - | No error |
| `0x01` | `InvalidSystemCall` | INVALID SYSTEM CALL |
| `0x10` | `FileNotFound` | FILE NOT FOUND |
| `0x11` | `FilenameExpected` | FILENAME EXPECTED |
| `0x12` | `FilenameTooLong` | FILENAME TOO LONG |
| `0x13` | `IllegalFilename` | ILLEGAL FILENAME |
| `0x14` | `DirectoryFull` | DIRECTORY FULL |
| `0x15` | `EEPROMFull` | EEPROM FULL |
| `0x16` | `EEPROMError` | EEPROM ERROR |
| `0x20` | `OutOfMemory` | OUT OF MEMORY |
| `0x21` | `HeapCorrupt` | HEAP CORRUPT |
| `0x30` | `DivisionByZero` | DIVISION BY ZERO |
| `0x31` | `NumericOverflow` | NUMERIC OVERFLOW |

Where they come from:

| Code | Raised by |
|------|-----------|
| `InvalidSystemCall` | An ID above `0x37` |
| `FileNotFound` | FileStartLoad, FileDelete, FOpen `"r"`, the shell for an unknown command |
| `FilenameExpected`, `FilenameTooLong`, `IllegalFilename` | Any file call given a bad name; the shell (`DEL`, `HEX` without a name) |
| `DirectoryFull` | FileStartSave of a new file when all 32 entries are used |
| `EEPROMFull` | FileAppendStream / FPutC / FWrite with no free sector, or past 32767 bytes |
| `EEPROMError` | No EEPROM, no file system on it, or the chip stops answering |
| `OutOfMemory` | MemAllocate; the shell when a program does not fit in RAM |
| `HeapCorrupt` | MemFree of something that is not an allocated block |
| `DivisionByZero` | LongDiv, LongMod |
| `NumericOverflow` | PinMode / PinRead / PinWrite with a pin above 15; PinMode output on pin 8 or 9; FloatToLong out of range |

The shell prints other codes as `ERROR xx`.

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

IDs `0x32`-`0x3E` are message strings used by the shell, not errors.

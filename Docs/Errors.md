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
| `0x15` | `EEPROMFull` | EEPROM FULL (v2, v3: DISK FULL) |
| `0x16` | `EEPROMError` | EEPROM ERROR (v2, v3: DISK ERROR) |
| `0x17` | `FlashError` | FLASH ERROR (v3 only) |
| `0x18` | `TransferFailed` | TRANSFER FAILED (v3 only) |
| `0x20` | `OutOfMemory` | OUT OF MEMORY |
| `0x21` | `HeapCorrupt` | HEAP CORRUPT |
| `0x30` | `DivisionByZero` | DIVISION BY ZERO |
| `0x31` | `NumericOverflow` | NUMERIC OVERFLOW |

Where they come from:

| Code | Raised by |
|------|-----------|
| `InvalidSystemCall` | An ID above `0x37` (v1), `0x39` (v2) or `0x3B` (v3) |
| `FlashError` | FlashErase, FlashWrite, a save, `FLASH` (v3): a flash byte or sector did not read back as written or erased |
| `TransferFailed` | `RX` / `TX` (v3): the other end cancelled, or 10 tries failed |
| `FileNotFound` | FileStartLoad, FileLoad, FileSize, FileDelete, FOpen `"r"`, the shell for an unknown command |
| `FilenameExpected`, `FilenameTooLong`, `IllegalFilename` | Any file call given a bad name; the shell (`DEL`, `HEX` without a name) |
| `DirectoryFull` | FileStartSave of a new file when all 32 entries (v2: 256, v3: 64) are used |
| `EEPROMFull` | FileAppendStream / FPutC / FWrite with no free sector (v3: cluster), or past 32767 bytes (v2: 16 MB - 1) |
| `EEPROMError` | No EEPROM or card, no file system on it, or the chip or card stops answering (v3: a file's chain is broken) |
| `OutOfMemory` | MemAllocate; FileLoad when the file is longer than `ACC`; the shell when a program does not fit in RAM |
| `HeapCorrupt` | MemFree of something that is not an allocated block |
| `DivisionByZero` | LongDiv, LongMod |
| `NumericOverflow` | PinMode / PinRead / PinWrite with a pin above 15; PinMode output on pin 8 or 9; on v2 PinMode on pin 14 or 15 and PinWrite on pin 15; FloatToLong out of range |

The shell prints other codes as `ERROR xx`.

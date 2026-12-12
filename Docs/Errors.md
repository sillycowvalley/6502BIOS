# Error Codes

A failing call clears C and stores one of these codes in `ZP.LastError` (`0x01`).
The shell prints the message and clears `LastError` after each command. `EEPROMFull` and
`EEPROMError` are the disk errors (the names are kept so applets stay binary compatible).

| Code | Name | Message |
|------|------|---------|
| `0x00` | - | No error |
| `0x01` | `InvalidSystemCall` | INVALID SYSTEM CALL |
| `0x10` | `FileNotFound` | FILE NOT FOUND |
| `0x11` | `FilenameExpected` | FILENAME EXPECTED |
| `0x12` | `FilenameTooLong` | FILENAME TOO LONG |
| `0x13` | `IllegalFilename` | ILLEGAL FILENAME |
| `0x14` | `DirectoryFull` | DIRECTORY FULL |
| `0x15` | `EEPROMFull` | DISK FULL |
| `0x16` | `EEPROMError` | DISK ERROR |
| `0x17` | `FlashError` | FLASH ERROR (v3 only) |
| `0x18` | `TransferFailed` | TRANSFER FAILED (v3 only) |
| `0x19` | `DirectoryNotEmpty` | DIRECTORY NOT EMPTY |
| `0x1A` | `IsADirectory` | IS A DIRECTORY |
| `0x1B` | `FileExists` | FILE EXISTS |
| `0x20` | `OutOfMemory` | OUT OF MEMORY |
| `0x21` | `HeapCorrupt` | HEAP CORRUPT |
| `0x30` | `DivisionByZero` | DIVISION BY ZERO |
| `0x31` | `NumericOverflow` | NUMERIC OVERFLOW |

Where they come from:

| Code | Raised by |
|------|-----------|
| `InvalidSystemCall` | An ID above `0x3F` (v3: `0x3B`); in the v2 BIOS also the float IDs `0x29`-`0x2F` and `0x3A`-`0x3B` |
| `FlashError` | FlashErase, FlashWrite, a save, `FLASH` (v3): a flash byte or sector did not read back as written or erased |
| `TransferFailed` | `RX` / `TX` (v3): the other end cancelled, or 10 tries failed |
| `FileNotFound` | FileStartLoad, FileLoad, FileSize, FileDelete, FileRename, FOpen `"r"`, the shell for an unknown command; any path call when a folder on the way is missing; DirChange (`CD`) to a folder that is not there |
| `FilenameExpected`, `FilenameTooLong`, `IllegalFilename` | Any file call given a bad name; the shell (`DEL`, `HEX` without a name) |
| `DirectoryFull` | FileStartSave of a new file (or folder) when all 1024 entries (v3: 64) are used |
| `DirectoryNotEmpty` | FileDelete (`DEL`) of a folder that holds files or folders, or is the current folder |
| `IsADirectory` | FileStartSave over a folder's name; FileRename of a folder |
| `FileExists` | FileRename to a path that is taken |
| `EEPROMFull` | FileAppendStream / FPutC / FWrite with no free sector (v3: cluster), or past 16 MB - 1 |
| `EEPROMError` | No card, no file system on it, or the card stops answering (v3: a file's chain is broken) |
| `OutOfMemory` | MemAllocate; FileLoad when the file is longer than `ACC`; the shell when a program does not fit in RAM |
| `HeapCorrupt` | MemFree of something that is not an allocated block |
| `DivisionByZero` | LongDiv, LongMod |
| `NumericOverflow` | PinMode / PinRead / PinWrite with a pin above 15; PinMode output on pin 8 or 9; on v2 PinMode on pin 14 or 15 and PinWrite on pin 15; FloatToLong out of range |

The shell prints other codes as `ERROR xx`.

# Error Codes

A failing call clears C and stores one of these codes in `ZP.LastError` (`0x01`).
The shell prints the message and clears `LastError` after each command. `EEPROMFull` and
`EEPROMError` are the disk errors (the names are kept so applets stay binary compatible). The v2
BIOS prints the messages in lower case, as below; the v3 BIOS in upper case.

| Code | Name | Message |
|------|------|---------|
| `0x00` | - | No error |
| `0x01` | `InvalidSystemCall` | invalid system call |
| `0x02` | `Failed` | (none: the program printed why) |
| `0x10` | `FileNotFound` | file not found |
| `0x11` | `FilenameExpected` | filename expected |
| `0x12` | `FilenameTooLong` | filename too long |
| `0x13` | `IllegalFilename` | illegal filename |
| `0x14` | `DirectoryFull` | directory full |
| `0x15` | `EEPROMFull` | disk full |
| `0x16` | `EEPROMError` | disk error |
| `0x17` | `FlashError` | FLASH ERROR (v3 only) |
| `0x18` | `TransferFailed` | TRANSFER FAILED (v3 only) |
| `0x19` | `DirectoryNotEmpty` | directory not empty |
| `0x1A` | `IsADirectory` | is a directory |
| `0x1B` | `FileExists` | file exists |
| `0x20` | `OutOfMemory` | out of memory |
| `0x21` | `HeapCorrupt` | heap corrupt |
| `0x30` | `DivisionByZero` | division by zero |
| `0x31` | `NumericOverflow` | numeric overflow |

Where they come from:

| Code | Raised by |
|------|-----------|
| `Failed` | A program that failed and said why itself (`cc`, `cc2`, `asm`, `time` after a failed command); it becomes the exit status ([Shell.md](Shell.md#exit-status)) |
| `InvalidSystemCall` | An ID above `0x84`; the IDs in brackets in [API.md](API.md): FileDir (`0x0C`), the Long maths IDs `0x34`-`0x4A` but LongPrint, the float IDs `0x52`-`0x5E` (v3: an ID its BIOS does not have) |
| `FlashError` | FlashErase, FlashWrite, a save, `FLASH` (v3): a flash byte or sector did not read back as written or erased |
| `TransferFailed` | `RX` / `TX` (v3): the other end cancelled, or 10 tries failed |
| `FileNotFound` | FileStartLoad, FileLoad, FileSize, FileDelete, FileRename, FOpen `"r"`, the shell for an unknown command; any path call when a folder on the way is missing; DirChange (`cd`) to a folder that is not there |
| `FilenameExpected`, `FilenameTooLong`, `IllegalFilename` | Any file call given a bad name; the shell (`hex` without a name) |
| `DirectoryFull` | FileStartSave of a new file (or folder) when all 1024 entries (v3: 64) are used |
| `DirectoryNotEmpty` | FileDelete (`rm`, `rmdir`) of a folder that holds files or folders, or is the current folder |
| `IsADirectory` | FileStartSave over a folder's name; FileRename of a folder |
| `FileExists` | FileRename to a path that is taken (`mv`); `mkdir` of a name that is taken |
| `EEPROMFull` | FileAppendStream / FPutC / FWrite with no free sector (v3: cluster), or past 16 MB - 1 |
| `EEPROMError` | No card, no file system on it, the card stays busy or reports an error, or a file's chain is broken (v2: `diskerr` says which) |
| `OutOfMemory` | MemAllocate; FileLoad when the file is longer than `ACC`; the shell when a program does not fit in RAM |
| `HeapCorrupt` | MemFree of something that is not an allocated block |
| `DivisionByZero` | `Long.Div`, `Long.Mod` (`Applets/System/Long.asm`), the C runtime's long `/` and `%` |
| `NumericOverflow` | PinMode / PinRead / PinWrite with a pin above 15; PinMode output on pin 8 or 9; on v2 PinMode on pin 14 or 15 and PinWrite on pin 15; FloatToLong out of range |

The shell prints other codes as `error xx`.

## Disk errors (v2)

The v2 BIOS records why the last `disk error` happened in RAM at `Address.DiskError`
(`0x063C`, Interface/MemoryMap.asm), and `/bin/diskerr` prints it:

```
/ $ diskerr
card error, cmd 30, sector 0142, status 51, error 40
```

| First word | Means | Then |
|---|---|---|
| `busy` | The card stayed busy for about 2 s after a command (or a sector's data) | the command, sector, status, error |
| `card error` | The card set its error bit | as above; the error register says which (below) |
| `no data request` | A read or write the card did not ask the data for within about 2 s | as above |
| `no file system` | No card, or no HF4 file system on it (`format` makes one) | |
| `bad chain` | A file's chain leads to a sector that is not data | the sector |
| `card too small` | `format` on a card too small for a file system | |

The commands are `20` read sector, `30` write sector, `EC` identify, `EF` set features. The sector
is the LBA (hex). The status register: `80` busy, `40` ready, `10` seek done, `08` data request,
`01` error. The error register: `04` aborted (a command the card refused), `10` sector not found,
`40` uncorrectable data, `80` bad block. `no disk error since reset` means none since the board
started.

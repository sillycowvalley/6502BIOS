# BIOS System Call API

All system calls go through one vector in zero page, `ZP.BIOSDISPATCH` (`0x22`-`0x23`).
The loader sets this vector before your program starts; never overwrite it.

## Calling convention

Load the call ID into **X**, set up the inputs, then jump through the vector from inside
a subroutine of your own. The BIOS returns directly to whoever called that subroutine.

```hopper
unit Serial
{
    WriteChar()                      // A = character
    {
        LDX # SysCall.SerialWriteChar
        JMP [ZP.BIOSDISPATCH]        // BIOS RTS returns to WriteChar's caller
    }
}
```

The 65C02 has no indirect `JSR`, so always use this wrapper pattern
(`JSR wrapper` -> `JMP [ZP.BIOSDISPATCH]`).

| Register / flag | Rule |
|-----------------|------|
| **X** | Holds the call ID on entry. **Destroyed** by every call. |
| **A** | Never preserved (except where noted). Used for 8-bit inputs and results. |
| **Y** | **Preserved by every call**, including those that take an input in Y. |
| **N, Z** | Reflect A on return. |
| **C** | Set = success / true, clear = failure / false (unless noted). |
| **ZP.LastError** (`0x01`) | Set to an [error code](Errors.md) on failure; left alone on success. |

Parameter registers are zero page locations defined in `ZeroPage.asm`:

| Name | Address | Size |
|------|---------|------|
| `ACC` (`ACCL`,`ACCH`) | `0x10` | 16-bit |
| `TOP` (`TOP0`..`TOP3`) | `0x12` | 32-bit, LSB first |
| `NEXT` (`NEXT0`..`NEXT3`) | `0x16` | 32-bit, LSB first |
| `IDX` (`IDXL`,`IDXH`) | `0x1A` | pointer |
| `IDY` (`IDYL`,`IDYH`) | `0x1C` | pointer |
| `STR` (`STRL`,`STRH`) | `0x1E` | pointer to null-terminated string |

Assume `ACC`, `TOP`, `NEXT`, `IDX`, `IDY` and `M0`-`M17` (`0x30`-`0x41`) may be changed
by any call that is not documented as preserving them. Each section below says what its
calls keep.

## Call summary

| ID | Name | ID | Name | ID | Name |
|----|------|----|------|----|------|
| `0x00` | MemAllocate | `0x13` | PrintHex | `0x26` | PinMode |
| `0x01` | MemFree | `0x14` | PrintNewLine | `0x27` | PinRead |
| `0x02` | MemAvailable | `0x15` | PrintSpace | `0x28` | PinWrite |
| `0x03` | MemMaximum | `0x16` | PrintSpaces | `0x29` | FloatAdd |
| `0x04` | FileExists | `0x17` | TimeDelay | `0x2A` | FloatSub |
| `0x05` | FileDelete | `0x18` | TimeMillis | `0x2B` | FloatMul |
| `0x06` | FileDir | `0x19` | TimeSeconds | `0x2C` | FloatDiv |
| `0x07` | FileStartSave | `0x1A` | LongAdd | `0x2D` | FloatToLong |
| `0x08` | FileAppendStream | `0x1B` | LongSub | `0x2E` | FloatLT |
| `0x09` | FileEndSave | `0x1C` | LongMul | `0x2F` | FloatEQ |
| `0x0A` | FileStartLoad | `0x1D` | LongDiv | `0x30` | FOpen |
| `0x0B` | FileNextStream | `0x1E` | LongMod | `0x31` | FClose |
| `0x0C` | FileFormat | `0x1F` | LongPrint | `0x32` | FGetC |
| `0x0D` | SerialWriteChar | `0x20` | LongLT | `0x33` | FRead |
| `0x0E` | SerialWaitForChar | `0x21` | LongGT | `0x34` | FPutC |
| `0x0F` | SerialIsAvailable | `0x22` | LongEQ | `0x35` | FWrite |
| `0x10` | IsBreak | `0x23` | LongNE | `0x36` | ArgCount |
| `0x11` | PrintString | `0x24` | LongLE | `0x37` | ArgGet |
| `0x12` | PrintChar | `0x25` | LongGE | `0x38` | FileLoad (v2) |
| | | | | `0x39` | FileSize (v2) |
| | | | | `0x3A` | FlashErase (v3) |
| | | | | `0x3B` | FlashWrite (v3) |

Any other ID returns C clear with `ErrorID.InvalidSystemCall`. FileLoad and FileSize exist only
on the v2 board; the v1 BIOS answers them with `InvalidSystemCall`, so a program that wants them
on both boards falls back to FileStartLoad / FileNextStream when they fail with that error.
Every other ID is the same on both boards.

---

## Memory management

The heap starts on the page after the loaded program and runs to the top of RAM.
Each block carries a 2-byte size header; header plus request is rounded up to a
multiple of 8 bytes.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x00` | **MemAllocate** | `ACC` = size in bytes | `IDX` = pointer (`0x0000` on failure), C = success |
| `0x01` | **MemFree** | `IDX` = pointer returned by MemAllocate | C set |
| `0x02` | **MemAvailable** | - | `ACC` = total free bytes |
| `0x03` | **MemMaximum** | - | `ACC` = largest single free block |

**Behaviour**
- When a request cannot be met MemAllocate returns C clear, `IDX = 0` and `OutOfMemory`.
  Requests above `0xFFF6` (size plus header past 16 bits) fail the same way.
- Allocated memory is cleared to zero.
- First fit, cut from the start of the lowest free block that is big enough. A request of
  `n * 256 - 2` bytes from an empty heap returns `IDX` with low byte `2` (the block header
  on a page boundary).
- `MemFree` with `IDX = 0` does nothing and returns C set. A pointer that is not an
  allocated block of the heap (or is already free) returns C clear and `HeapCorrupt`.
  Freed blocks are merged with free neighbours.
- MemAllocate preserves `ACC` and `IDY`. MemFree preserves `IDX` and `IDY`.
  MemAvailable and MemMaximum change only `ACC`.
- MemAvailable is the sum over free blocks of their usable size; MemMaximum is the largest
  request that can succeed.
- The shell re-creates the heap after every command, including when a program returns.

---

## File system

Files live in chains of sectors with an allocation table and a directory
([FileSystem.md](FileSystem.md)): on the v1 board on its 64K I2C EEPROM (256-byte sectors), on
the v2 board on a CompactFlash card (512-byte sectors, a 32 MB volume). The calls are the same
on both; data always moves in pieces of up to 256 bytes through `FileDataBuffer`. Filenames are 1-13 characters, `A`-`Z`, `0`-`9` and `.`;
lower case is accepted and converted, so names are case-insensitive. One file can be open
for saving or loading at a time.

| Name | Value | Used by |
|------|-------|---------|
| `DirWalkAction.FindFile` | `2` | FileExists / FileStartLoad / FileLoad / FileSize: any file |
| `DirWalkAction.FindExecutable` | `3` | The same calls: executable files only |

Stream buffers (from `File.asm`):

| Name | Location | Use |
|------|----------|-----|
| `SectorSource` | ZP `0x42`-`0x43` (`FS0`,`FS1`) | Source pointer for FileAppendStream |
| `TransferLength` | ZP `0x44`-`0x45` (`FS2`,`FS3`) | Byte count in/out |
| `FileDataBuffer` | `0x0A00`-`0x0AFF` | Data returned by FileNextStream |

| ID | Call | In | Out |
|----|------|----|-----|
| `0x04` | **FileExists** | `STR` = filename, A = DirWalkAction | C = found |
| `0x05` | **FileDelete** | `STR` = filename | C = success |
| `0x06` | **FileDir** | - | Prints the directory and the free space to serial; C = success |
| `0x07` | **FileStartSave** | `STR` = filename | C = success. Replaces an existing file of the same name. |
| `0x08` | **FileAppendStream** | `SectorSource` = data, `TransferLength` = bytes | C = success, clear when the disk is full |
| `0x09` | **FileEndSave** | A = `0x80` executable, `0x00` data | C = success |
| `0x0A` | **FileStartLoad** | `STR` = filename, A = DirWalkAction | C = success |
| `0x0B` | **FileNextStream** | - | C = data available; up to 256 bytes in `FileDataBuffer`, count in `TransferLength` |
| `0x0C` | **FileFormat** | - | Erases every file. C = success |
| `0x38` | **FileLoad** (v2) | `STR` = filename, `IDX` = where to load, `ACC` = the most bytes that may be loaded, A = DirWalkAction | C = success, `ACC` = bytes loaded |
| `0x39` | **FileSize** (v2) | `STR` = filename, A = DirWalkAction | C = success, `TOP` = length (32-bit) |
| `0x3A` | **FlashErase** (v3) | `TOP` = a flash address (19 bits, `0x00000`-`0x7FFFF`) in the 4K sector | C = success (the sector reads `0xFF`) |
| `0x3B` | **FlashWrite** (v3) | `TOP` = flash address, `IDX` = source (anywhere: read through the caller's window), `ACC` = bytes | C = success (every byte read back), `TOP` past the last byte |

### Flash (v3)

The v3 board's 512K flash (SST39VF040) holds the BIOS at `0x0C000`-`0x0FFFF` and the file system
everywhere else ([FileSystem.md](FileSystem.md#v3-flash)): a program that erases or writes those
sectors destroys files or the BIOS. Use the flash calls for your own data only after deleting
nothing you need, or keep to the file calls.
FlashErase empties a 4K sector (every byte `0xFF`, about 25 ms); FlashWrite programs bytes into
erased flash (it can only turn 1s into 0s, about 20 us a byte) and checks each one. Both reach the
flash through the banking window ([MemoryMap.md](MemoryMap.md#banking-v3)), use `IDY`, and put the
bank register back as they found it. A byte that does not read back gives `FlashError`. v1 and v2
answer both with `InvalidSystemCall`.

### Saving a file
1. `FileStartSave`
2. `FileAppendStream` as many times as needed
3. `FileEndSave` with the file type in A

### Loading a file
1. `FileStartLoad`
2. Call `FileNextStream` until C is clear, consuming all of `FileDataBuffer` each time.

On the v2 board `FileLoad` loads a whole file in one call, straight from the card to `IDX`
(about 20 cycles a byte at 14 MHz, against about 55 through FileNextStream and a copy). A file longer
than `ACC` gives `OutOfMemory` before anything is loaded. FileLoad closes a load or save in
progress and does not touch `FileDataBuffer`. FileSize keeps a load or save in progress.

**Behaviour**
- A file holds at most 32767 bytes on v1 (bit 15 of the stored length is the executable flag)
  and 16 MB - 1 on v2 (24-bit length). FileAppendStream fails with `EEPROMFull` (`DISK FULL`
  on v2) when a byte would pass that, or when no sector is free. After any failure the save
  is abandoned: FileEndSave returns C clear and the files are as they were before
  FileStartSave (on v2 the sectors the save took are freed by the next file call).
- 0-byte files are fine (FileStartSave then FileEndSave).
- The directory holds 32 files on v1, 256 on v2 (`DirectoryFull`). Replacing a file needs room for the old
  and the new copy until FileEndSave.
- FileAppendStream leaves `SectorSource` and `TransferLength` unchanged.
- FileNextStream at the end of the file returns C clear and leaves `TransferLength` as it
  was, so a reader comparing its position with `TransferLength` keeps getting C clear.
- FileExists returns C clear for a missing file without setting `LastError`; a bad name or
  a disk problem sets `LastError`.
- FileDir changes `STR`.
- FileExists and FileDir may be called during a save; FileStartLoad,
  FileStartSave, FileDelete and FileFormat abandon it.
- An EEPROM or card that is missing, unformatted or stops answering gives `EEPROMError`
  (`DISK ERROR` on v2).

---

## C-style file I/O

There is a single `FILE*` with value `1`; only one file may be open.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x30` | **FOpen** | `STR` = filename, `NEXT` = pointer to `"r"` or `"w"` | `TOP` = `1` (FILE*) or `0` (NULL) |
| `0x31` | **FClose** | `NEXT` = FILE* | `TOP` = `0` or `-1` |
| `0x32` | **FGetC** | `NEXT` = FILE* | `TOP` = byte `0`-`255`, or `-1` at EOF / error |
| `0x33` | **FRead** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** read, or `-1` |
| `0x34` | **FPutC** | `ACC` = byte, `NEXT` = FILE* | `TOP` = byte written, or `-1` |
| `0x35` | **FWrite** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** written, or `-1` |

A filename ending in `.COM` is opened as an executable file.

**Behaviour**
- Names are case-insensitive. The mode string may be `"r"`/`"R"` or `"w"`/`"W"`.
- FOpen while a file is open returns `TOP = 0`. FClose without an open file returns `-1`.
- FRead and FWrite change `NEXT` and advance `IDX` past the bytes transferred.
- FGetC keeps returning `-1` once the end of the file is reached.

---

## Serial console

| ID | Call | In | Out |
|----|------|----|-----|
| `0x0D` | **SerialWriteChar** | A = character | - |
| `0x0E` | **SerialWaitForChar** | - | A = character (blocks). Returns `0x03` if a break is pending. |
| `0x0F` | **SerialIsAvailable** | - | C = a character (or break) is waiting |
| `0x10` | **IsBreak** | - | C = Ctrl-C or NMI break detected. Clears the break flag. |

Input is interrupt driven into a 256-byte ring buffer with automatic flow control. On v1
(6850 ACIA, 57600 baud) XOFF is sent when 240 bytes are waiting and XON when fewer than 64
are. On v2 (TL16C550C, 115200 baud, RTS/CTS) the BIOS stops taking bytes from the UART's FIFO
when 240 are waiting, so the UART lowers RTS and the terminal waits; it carries on when fewer
than 64 are. Ctrl-C (`0x03`) and
the NMI button do not enter the buffer; they set the break flag. SerialWaitForChar returns
`0x03` for a pending break and clears it (so a program reading keys sees one Ctrl-C per
break). Received XON and XOFF characters are passed on like any other key.
SerialWriteChar preserves A.

---

## Console output

| ID | Call | In | Out / preserves |
|----|------|----|-----------------|
| `0x11` | **PrintString** | `STR` = null-terminated string (max 255 chars) | - |
| `0x12` | **PrintChar** | A = character | Preserves A |
| `0x13` | **PrintHex** | A = byte | Prints 2 hex digits. Preserves A |
| `0x14` | **PrintNewLine** | - | - |
| `0x15` | **PrintSpace** | - | - |
| `0x16` | **PrintSpaces** | Y = count | - |

---

## Time

A 32-bit millisecond counter (`ZP.TICK0`-`TICK3`, `0x24`-`0x27`) is driven by a timer interrupt.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x17` | **TimeDelay** | `TOP` = milliseconds (32-bit) | Returns after the delay |
| `0x18` | **TimeMillis** | - | `TOP` = ms since reset |
| `0x19` | **TimeSeconds** | - | `TOP` = seconds since reset |

**Behaviour**
- The counter is read with interrupts disabled, so a reading is never torn by a carry.
- TimeDelay is correct across the counter's wrap (after 49.7 days) and preserves `TOP`.
- TimeSeconds preserves `NEXT`.

---

## GPIO

Pins `0`-`7` are VIA port A, pins `8`-`15` are VIA port B. Pins 8 and 9 are the I2C bus
(see [Hardware.md](Hardware.md#gpio-and-i2c)).

| ID | Call | In | Out |
|----|------|----|-----|
| `0x26` | **PinMode** | A = pin, Y = `0` input / `1` output | - |
| `0x27` | **PinRead** | A = pin | A = `0` or `1`; Z set when low |
| `0x28` | **PinWrite** | A = pin, Y = `0` low / `1` high | - |

Pin numbers above 15 return C clear with `NumericOverflow` and change nothing.
Pins 8 and 9 stay the I2C bus's: PinMode refuses to make either an output (C clear,
`NumericOverflow`; making them inputs is allowed), and PinWrite never sets their output bits.
On v2, pin 15 (PB7) keeps the ROM switched off: PinMode and PinWrite refuse it (`NumericOverflow`).
Pin 14 (PB6) is free (the board has no card detect).
PinMode and PinWrite return C set on success.

---

## 32-bit integer maths

Values are signed 32-bit, LSB first. Results go to `NEXT`; comparisons return C.

| ID | Call | Result |
|----|------|--------|
| `0x1A` | **LongAdd** | `NEXT = NEXT + TOP` |
| `0x1B` | **LongSub** | `NEXT = NEXT - TOP` |
| `0x1C` | **LongMul** | `NEXT = NEXT * TOP` |
| `0x1D` | **LongDiv** | `NEXT = NEXT / TOP` (C clear and `DivisionByZero` if `TOP = 0`) |
| `0x1E` | **LongMod** | `NEXT = NEXT % TOP` |
| `0x1F` | **LongPrint** | Prints `TOP` in decimal |
| `0x20` | **LongLT** | C = `NEXT < TOP` |
| `0x21` | **LongGT** | C = `NEXT > TOP` |
| `0x22` | **LongEQ** | C = `NEXT == TOP` |
| `0x23` | **LongNE** | C = `NEXT != TOP` |
| `0x24` | **LongLE** | C = `NEXT <= TOP` |
| `0x25` | **LongGE** | C = `NEXT >= TOP` |

**Behaviour**
- No call changes `TOP`; comparisons change neither `NEXT` nor `TOP`.
- LongAdd, LongSub and LongMul return C set (results wrap modulo 2^32).
- LongDiv truncates toward zero; LongMod has the sign of `NEXT`. `-2147483648 / -1` gives
  `-2147483648`.
- Signed comparisons are correct for all operands, including those more than 2^31 apart.

---

## Floating point

IEEE 754 single precision in `NEXT` and `TOP`.

| ID | Call | Result |
|----|------|--------|
| `0x29` | **FloatAdd** | `NEXT = NEXT + TOP` |
| `0x2A` | **FloatSub** | `NEXT = NEXT - TOP` |
| `0x2B` | **FloatMul** | `NEXT = NEXT * TOP` |
| `0x2C` | **FloatDiv** | `NEXT = NEXT / TOP` (`x / 0` is infinity, `0 / 0` is NaN; no error) |
| `0x2D` | **FloatToLong** | `NEXT = (long)NEXT` |
| `0x2E` | **FloatLT** | C = `NEXT < TOP` |
| `0x2F` | **FloatEQ** | C = `NEXT == TOP` |

**Behaviour**
- Round to nearest, ties to even; NaN and infinities as IEEE 754 (comparisons with NaN
  are false; `+0 == -0`).
- Denormal inputs count as zero, and results too small for a normal number become zero.
- FloatToLong truncates toward zero; NaN, infinities and values outside
  -2147483648 .. 2147483647 return C clear with `NumericOverflow`.
- `TOP` is not changed.

---

## Command-line arguments

The shell splits the command line on spaces into `LineBuffer` (`0x0700`, 64 bytes),
replacing each space with a null. Argument 0 is the command name. When a `.BIN` program
runs through the VM the line reads `VM NAME ...`.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x36` | **ArgCount** | - | A = number of arguments including the command. C set |
| `0x37` | **ArgGet** | A = index (`0` = command) | `STR` = pointer to the argument; C clear if out of range |

Arguments are upper case, alphanumeric and `.` only (the shell drops other characters).

---

## Examples

### Print a string
```hopper
LDA # (message % 256)
STA ZP.STRL
LDA # (message / 256)
STA ZP.STRH
Print.String();            // wrapper: LDX # SysCall.PrintString, JMP [ZP.BIOSDISPATCH]
```

### Allocate 256 bytes
```hopper
STZ ZP.ACCL
LDA # 1
STA ZP.ACCH
Memory.Allocate();         // wrapper for SysCall.MemAllocate
if (NC) { return; }        // allocation failed
// ZP.IDX -> 256 bytes
```

### Wait half a second
```hopper
LDA # (500 % 256)
STA ZP.TOP0
LDA # (500 / 256)
STA ZP.TOP1
STZ ZP.TOP2
STZ ZP.TOP3
Time.Delay();              // wrapper for SysCall.TimeDelay
```

### Read the first argument as a filename
```hopper
Args.Count();
CMP # 2
if (C)                     // at least one argument
{
    LDA # 1
    Args.GetArg();         // ZP.STR -> "FILENAME.TXT"
}
```

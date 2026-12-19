# BIOS System Call API

All system calls go through one vector in zero page, `ZP.BIOSDISPATCH` (`0x22`-`0x23`).
The loader sets this vector before your program starts; never overwrite it.

## Calling convention

Load the call ID into **X**, set up the inputs, then jump through the vector from inside
a subroutine of your own. The BIOS returns directly to whoever called that subroutine.
Call IDs are even: twice the call's number, so the BIOS indexes its handler table with X
directly. Use the names in `Interface/BIOSInterface.asm` (`SysCall.X`); an odd ID is not a call.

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
| `0x00` | MemAllocate | `0x26` | PrintHex | `0x4C` | PinMode |
| `0x02` | MemFree | `0x28` | PrintNewLine | `0x4E` | PinRead |
| `0x04` | MemAvailable | `0x2A` | PrintSpace | `0x50` | PinWrite |
| `0x06` | MemMaximum | `0x2C` | PrintSpaces | `0x52` | (FloatAdd) |
| `0x08` | FileExists | `0x2E` | TimeDelay | `0x54` | (FloatSub) |
| `0x0A` | FileDelete | `0x30` | TimeMillis | `0x56` | (FloatMul) |
| `0x0C` | (FileDir) | `0x32` | TimeSeconds | `0x58` | (FloatDiv) |
| `0x0E` | FileStartSave | `0x34` | (LongAdd) | `0x5A` | (FloatToLong) |
| `0x10` | FileAppendStream | `0x36` | (LongSub) | `0x5C` | (FloatLT) |
| `0x12` | FileEndSave | `0x38` | (LongMul) | `0x5E` | (FloatEQ) |
| `0x14` | FileStartLoad | `0x3A` | (LongDiv) | `0x60` | FOpen |
| `0x16` | FileNextStream | `0x3C` | (LongMod) | `0x62` | FClose |
| `0x18` | FileFormat | `0x3E` | LongPrint | `0x64` | FGetC |
| `0x1A` | SerialWriteChar | `0x40` | (LongLT) | `0x66` | FRead |
| `0x1C` | SerialWaitForChar | `0x42` | (LongGT) | `0x68` | FPutC |
| `0x1E` | SerialIsAvailable | `0x44` | (LongEQ) | `0x6A` | FWrite |
| `0x20` | IsBreak | `0x46` | (LongNE) | `0x6C` | ArgCount |
| `0x22` | PrintString | `0x48` | (LongLE) | `0x6E` | ArgGet |
| `0x24` | PrintChar | `0x4A` | (LongGE) | `0x70` | FileLoad |
| | | | | `0x72` | FileSize |
| | | | | `0x74` | (FlashErase, v3) |
| | | | | `0x76` | (FlashWrite, v3) |
| | | | | `0x78` | DirChange |
| | | | | `0x7A` | DirName |
| | | | | `0x7C` | FileRename |
| | | | | `0x7E` | FileEntry |
| | | | | `0x80` | DiskFree |
| | | | | `0x82` | MemAllocateRaw |
| | | | | `0x84` | Chain |
| | | | | `0x86` | FileReadAt |

Any other ID returns C clear with `ErrorID.InvalidSystemCall`, and so do the IDs in brackets:

- The Long maths IDs `0x34`-`0x4A` (all but LongPrint, `0x3E`) are kept free: the code is in
  `Applets/System/Long.asm`, which an applet carries only the methods it calls of. See
  [32-bit integer maths](#32-bit-integer-maths).
- The float IDs `0x52`-`0x5E` are kept free: the code is in `Applets/System/Float.asm` (and its
  faster `FloatAdd.asm` and `FloatMul.asm`), which an applet that wants floats uses (it carries the
  code it calls). See [Floating point](#floating-point).
- FileDir (`0x0C`) is gone: `ls` (in `/bin`) lists a folder with FileEntry.
- FlashErase and FlashWrite exist only in the v3 board's BIOS (`BIOS/V3/`).
- The v3 BIOS has no folder calls (`0x78`-`0x80`) or MemAllocateRaw, and still has FileDir and the float calls.

---

## Memory management

The heap starts on the page after the loaded program and runs to the top of RAM.
Each block carries a 2-byte size header; header plus request is rounded up to a
multiple of 8 bytes.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x00` | **MemAllocate** | `ACC` = size in bytes | `IDX` = pointer (`0x0000` on failure), C = success |
| `0x02` | **MemFree** | `IDX` = pointer returned by MemAllocate | C set |
| `0x04` | **MemAvailable** | - | `ACC` = total free bytes |
| `0x06` | **MemMaximum** | - | `ACC` = largest single free block |
| `0x82` | **MemAllocateRaw** | `ACC` = size in bytes | As MemAllocate, but the memory is **not** cleared: for buffers written before they are read |

**Behaviour**
- When a request cannot be met MemAllocate returns C clear, `IDX = 0` and `OutOfMemory`.
  Requests above `0xFFF6` (size plus header past 16 bits) fail the same way.
- Allocated memory is cleared to zero (not by MemAllocateRaw).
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
([FileSystem.md](FileSystem.md)) on the v2 board's CompactFlash card (512-byte sectors, a
32 MB volume); data always moves in pieces of up to 256 bytes through `FileDataBuffer`. One file
can be open for saving or loading at a time.

**Paths.** Every call that takes a name (`STR`) takes a path:

- `/` separates folders. A path that starts with `/` starts at the root; any other starts at the
  current folder (the root after reset; `DirChange` changes it).
- `.` is a folder itself and `..` its parent (the root's parent is the root).
- Each part is 1-15 characters: `a`-`z`, `A`-`Z`, `0`-`9`, `.` and `-`. Names are
  case-sensitive (`Notes` and `notes` are two files), as on Unix.
- A folder is a directory entry with the folder flag and no data. Make one with FileStartSave
  then FileEndSave with A = `0x40`. `format` makes `/bin`.
- A part that is too long gives `FilenameTooLong`, a bad character `IllegalFilename`, an empty last
  part (`"DOCS/"`) `FilenameExpected`, and a folder on the way that is missing (or is a file)
  `FileNotFound`.

| Name | Value | Used by |
|------|-------|---------|
| `DirWalkAction.FindFile` | `2` | FileExists / FileStartLoad / FileLoad / FileSize: any file |
| `DirWalkAction.FindExecutable` | `3` | The same calls: executable files only |
| `DirWalkAction.FindVM` | `4` | The same calls: VM programs only |
| `DirWalkAction.FindFolder` | `5` | The same calls: folders only |

Stream buffers (from `File.asm`):

| Name | Location | Use |
|------|----------|-----|
| `SectorSource` | ZP `0x42`-`0x43` (`FS0`,`FS1`) | Source pointer for FileAppendStream |
| `TransferLength` | ZP `0x44`-`0x45` (`FS2`,`FS3`) | Byte count in/out |
| `FileDataBuffer` | `0x0A00`-`0x0AFF` | Data returned by FileNextStream |

| ID | Call | In | Out |
|----|------|----|-----|
| `0x08` | **FileExists** | `STR` = path, A = DirWalkAction | C = found (`FindFile` finds folders too) |
| `0x0A` | **FileDelete** | `STR` = path | C = success. A folder must be empty and not the current folder (`DirectoryNotEmpty`) |
| `0x0E` | **FileStartSave** | `STR` = path | C = success. Replaces an existing file of the same name; a folder of that name gives `IsADirectory` |
| `0x10` | **FileAppendStream** | `SectorSource` = data, `TransferLength` = bytes | C = success, clear when the disk is full |
| `0x12` | **FileEndSave** | A = flags: `0x80` executable, `0x20` VM program, `0x40` a folder (save no data), `0x00` data | C = success |
| `0x14` | **FileStartLoad** | `STR` = path, A = DirWalkAction | C = success |
| `0x16` | **FileNextStream** | - | C = data available; up to 256 bytes in `FileDataBuffer`, count in `TransferLength` |
| `0x18` | **FileFormat** | - | Erases every file, makes `/bin`, the root becomes the current folder. C = success. `STR` changed |
| `0x70` | **FileLoad** | `STR` = path, `IDX` = where to load, `ACC` = the most bytes that may be loaded, A = DirWalkAction | C = success, `ACC` = bytes loaded |
| `0x72` | **FileSize** | `STR` = path, A = DirWalkAction | C = success, `TOP` = length (32-bit) |
| `0x86` | **FileReadAt** | `STR` = path, A = DirWalkAction, `TOP` = where in the file (24-bit), `IDX` = where to put the bytes, `ACC` = the most bytes | C = success, `ACC` = bytes read: fewer at the end of the file, 0 past it. C clear with `FileNotFound` or a disk error. `TOP` is changed; a load in progress is closed. The last file it found is kept: the same path again (and the same DirWalkAction) is not looked up, until a call walks a path (any save, delete, rename, folder change or format does) |
| `0x78` | **DirChange** | `STR` = path of a folder | C = success: it is the current folder |
| `0x7A` | **DirName** | `IDX` = buffer, A = its size (at least 2) | C = success: the current folder's path (`/` for the root, else `/bin/sub`), null-terminated. If it does not fit: C clear, `FilenameTooLong`, the buffer holds `?`. Uses `HexBuffer` |
| `0x7C` | **FileRename** | `STR` = path of a file, `IDX` = its new path | C = success: renamed, or moved to another folder. The new path taken: `FileExists`; a folder: `IsADirectory` (folders are not renamed or moved, as in Ken's `mv`). `STR` changed |
| `0x7E` | **FileEntry** | `STR` = path of a folder (`""` = the current one), `ACC` = entry number to start at | C = found: `ACC` = its entry number (pass `ACC + 1` for the next), `STR` = its name, `TOP` = its length, A = its flags. C clear when there are no more (`LastError` not set) or on an error |
| `0x80` | **DiskFree** | - | C = success, `TOP` = free bytes on the disk (32-bit) |
| `0x74` | **FlashErase** (v3) | `TOP` = a flash address (19 bits, `0x00000`-`0x7FFFF`) in the 4K sector | C = success (the sector reads `0xFF`) |
| `0x76` | **FlashWrite** (v3) | `TOP` = flash address, `IDX` = source (anywhere: read through the caller's window), `ACC` = bytes | C = success (every byte read back), `TOP` past the last byte |

### Flash (v3)

The v3 board's 512K flash (SST39VF040) holds the BIOS at `0x0C000`-`0x0FFFF` and the file system
everywhere else ([FileSystem.md](FileSystem.md#v3-flash)): a program that erases or writes those
sectors destroys files or the BIOS. Use the flash calls for your own data only after deleting
nothing you need, or keep to the file calls.
FlashErase empties a 4K sector (every byte `0xFF`, about 25 ms); FlashWrite programs bytes into
erased flash (it can only turn 1s into 0s, about 20 us a byte) and checks each one. Both reach the
flash through the banking window ([MemoryMap.md](MemoryMap.md#banking-v3)), use `IDY`, and put the
bank register back as they found it. A byte that does not read back gives `FlashError`. The v2 BIOS
answer both with `InvalidSystemCall`.

### Saving a file
1. `FileStartSave`
2. `FileAppendStream` as many times as needed
3. `FileEndSave` with the file type in A

### Loading a file
1. `FileStartLoad`
2. Call `FileNextStream` until C is clear, consuming all of `FileDataBuffer` each time.

`FileLoad` loads a whole file in one call, straight from the card to `IDX`
(about 17 cycles a byte on the v2 board, against about 50 through FileNextStream and a copy). A file longer
than `ACC` gives `OutOfMemory` before anything is loaded. FileLoad closes a load in
progress but keeps a save in progress (an overlay or a table can be loaded while a file is
written); with no save open it may change `FileDataBuffer` (it reads the file's chain through it).
FileSize keeps a load or save in progress.

**Behaviour**
- A file holds at most 16 MB - 1 (24-bit length). FileAppendStream fails with `EEPROMFull`
  (`disk full`) when a byte would pass that, or when no sector is free. After any failure the save
  is abandoned: FileEndSave returns C clear and the files are as they were before
  FileStartSave (the sectors the save took are freed by the next file call).
- 0-byte files are fine (FileStartSave then FileEndSave).
- The directory holds 1024 entries on the whole card, files and folders in all folders together
  (`DirectoryFull`). Replacing a file needs room for the old and the new copy until FileEndSave.
- FileAppendStream leaves `SectorSource` and `TransferLength` unchanged.
- FileNextStream at the end of the file returns C clear and leaves `TransferLength` as it
  was, so a reader comparing its position with `TransferLength` keeps getting C clear.
- FileExists returns C clear for a missing file without setting `LastError`; a bad name or
  a disk problem sets `LastError`.
- FileExists, FileEntry, DirName, DiskFree, FileSize and FileLoad may be called during a save; FileStartLoad,
  FileStartSave, FileDelete, FileRename and FileFormat abandon it.
- An applet runs in the folder it was started in, and the folder it changes to stays current
  when it returns.
- A card that is missing, unformatted or stops answering gives `EEPROMError` (`disk error`).

---

## C-style file I/O

There is a single `FILE*` with value `1`; only one file may be open.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x60` | **FOpen** | `STR` = filename, `NEXT` = pointer to `"r"` or `"w"` | `TOP` = `1` (FILE*) or `0` (NULL) |
| `0x62` | **FClose** | `NEXT` = FILE* | `TOP` = `0` or `-1` |
| `0x64` | **FGetC** | `NEXT` = FILE* | `TOP` = byte `0`-`255`, or `-1` at EOF / error |
| `0x66` | **FRead** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** read, or `-1` |
| `0x68` | **FPutC** | `ACC` = byte, `NEXT` = FILE* | `TOP` = byte written, or `-1` |
| `0x6A` | **FWrite** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** written, or `-1` |

The mode `"wx"` writes an executable file (a program), as CC does.

**Behaviour**
- Names are case-sensitive. The mode string may be `"r"`/`"R"`, `"w"`/`"W"` or `"wx"`.
- FOpen while a file is open returns `TOP = 0`. FClose without an open file returns `-1`.
- FRead and FWrite change `NEXT` and advance `IDX` past the bytes transferred.
- FGetC keeps returning `-1` once the end of the file is reached.

---

## Serial console

| ID | Call | In | Out |
|----|------|----|-----|
| `0x1A` | **SerialWriteChar** | A = character | - |
| `0x1C` | **SerialWaitForChar** | - | A = character (blocks). Returns `0x03` if a break is pending. |
| `0x1E` | **SerialIsAvailable** | - | C = a character (or break) is waiting |
| `0x20` | **IsBreak** | - | C = Ctrl-C or NMI break detected. Clears the break flag (and the break for the program's handler). |

Input is interrupt driven into a 256-byte ring buffer with automatic flow control. On v2
(TL16C550C, 115200 baud, RTS/CTS) the BIOS stops taking bytes from the UART's FIFO
when 240 are waiting, so the UART lowers RTS and the terminal waits; it carries on when fewer
than 64 are. Ctrl-C (`0x03`) and
the NMI button do not enter the buffer; they set the break flag. SerialWaitForChar returns
`0x03` for a pending break and clears it (so a program reading keys sees one Ctrl-C per
break). Received XON and XOFF characters are passed on like any other key.
SerialWriteChar preserves A.

### Break handler

v2, BIOS 1.5. A program that wants to stop on a break wherever it is, without polling, sets a
break handler: its address in `Address.BreakVector` (`0x0643`, low byte then high byte; a high
byte of 0 is none). Write the low byte first: the high byte arms it. The BIOS clears it before
each program starts.

```
TSX
STX keep                    // the stack the handler will put back
LDA #(onBreak % 256)
STA Address.BreakVector
LDA #(onBreak / 256)
STA Address.BreakVector+1
```

On Ctrl-C or the NMI button the BIOS sets the break flag as always and sends the program to the
handler:

- if the program's own code was running (`0x0B00`-`0xDFFF`), at once: the interrupt returns to
  the handler instead;
- if a BIOS call was running, when the call has finished (a file write is never cut half way):
  the call returns to the handler instead. The same if the break came while the BIOS was
  servicing an interrupt: the next interrupt from the program's code delivers it (within a
  millisecond, the timer's tick).

The handler starts with interrupts on and in binary mode (`P` = 0); A, X and Y are not the
program's, and the stack is wherever it was: the handler puts back the stack it kept and leaves (cc's `cbreak` returns from
`cmain`, pas's `PRuntime.Break` from `Hopper`). It is called once: the BIOS clears the vector as
it does. The break flag stays set, so the shell drops the chained lines up to a `!` line as after
any break. A break the program takes itself is not sent: SerialWaitForChar returning `0x03`, or
IsBreak, clears it. A break before the program sets its handler goes to it once set.

A program that sets no handler sees only the break flag, as before (it polls IsBreak).

---

## Console output

| ID | Call | In | Out / preserves |
|----|------|----|-----------------|
| `0x22` | **PrintString** | `STR` = null-terminated string (max 255 chars) | - |
| `0x24` | **PrintChar** | A = character | Preserves A |
| `0x26` | **PrintHex** | A = byte | Prints 2 hex digits. Preserves A |
| `0x28` | **PrintNewLine** | - | - |
| `0x2A` | **PrintSpace** | - | - |
| `0x2C` | **PrintSpaces** | Y = count | - |

---

## Time

A 32-bit millisecond counter (`ZP.TICK0`-`TICK3`, `0x24`-`0x27`) is driven by a timer interrupt.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x2E` | **TimeDelay** | `TOP` = milliseconds (32-bit) | Returns after the delay |
| `0x30` | **TimeMillis** | - | `TOP` = ms since reset |
| `0x32` | **TimeSeconds** | - | `TOP` = seconds since reset |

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
| `0x4C` | **PinMode** | A = pin, Y = `0` input / `1` output | - |
| `0x4E` | **PinRead** | A = pin | A = `0` or `1`; Z set when low |
| `0x50` | **PinWrite** | A = pin, Y = `0` low / `1` high | - |

Pin numbers above 15 return C clear with `NumericOverflow` and change nothing.
Pins 8 and 9 stay the I2C bus's: PinMode refuses to make either an output (C clear,
`NumericOverflow`; making them inputs is allowed), and PinWrite never sets their output bits.
On v2, pin 15 (PB7) keeps the ROM switched off: PinMode and PinWrite refuse it (`NumericOverflow`).
Pin 14 (PB6) is free (the board has no card detect).
PinMode and PinWrite return C set on success.

---

## 32-bit integer maths

Values are signed 32-bit, LSB first. The BIOS has one call, LongPrint; the rest is native code in
`Applets/System/Long.asm`, the methods of its unit `Long`. An applet carries only the methods it
calls (Long.Mul alone does not bring Div), and a call is a `JSR`, not a trip through the BIOS.

| ID or method | Name | Result |
|----|------|--------|
| `0x3E` | **LongPrint** (`Long.Print`) | Prints `TOP` in decimal (`-` if negative). The BIOS call |
| `Long.Add` | (`0x34`) | `NEXT = NEXT + TOP` |
| `Long.Sub` | (`0x36`) | `NEXT = NEXT - TOP` |
| `Long.Mul` | (`0x38`) | `NEXT = NEXT * TOP` |
| `Long.Div` | (`0x3A`) | `NEXT = NEXT / TOP` (C clear and `DivisionByZero` if `TOP = 0`) |
| `Long.Mod` | (`0x3C`) | `NEXT = NEXT % TOP` (C clear and `DivisionByZero` if `TOP = 0`) |
| `Long.LT` | (`0x40`) | C = `NEXT < TOP` |
| `Long.GT` | (`0x42`) | C = `NEXT > TOP` |
| `Long.EQ` | (`0x44`) | C = `NEXT == TOP` |
| `Long.NE` | (`0x46`) | C = `NEXT != TOP` |
| `Long.LE` | (`0x48`) | C = `NEXT <= TOP` |
| `Long.GE` | (`0x4A`) | C = `NEXT >= TOP` |

**Behaviour**
- No method changes `TOP`; comparisons change neither `NEXT` nor `TOP`. Y is kept, X is not.
  Scratch: `M0`-`M15`.
- Add, Sub and Mul return C set (results wrap modulo 2^32).
- Div truncates toward zero; Mod has the sign of `NEXT`. `-2147483648 / -1` gives
  `-2147483648`. On division by zero `NEXT` is unchanged.
- Signed comparisons are correct for all operands, including those more than 2^31 apart.
- Small values are quick: Mul multiplies 8 x 16 or 16 x 16 bits when both magnitudes are below
  65536, else shifts and adds a byte of the narrower magnitude at a time and stops when its bits
  run out; Div and Mod by a divisor below 256 divide a byte at a time, and wider divisions skip
  the dividend's leading zero bytes and as many bytes as the divisor has. The source is kept
  short (about 410 lines of code), because `asm` on the board reads all of it for any program
  that uses the unit.
- The IDs in brackets answer `InvalidSystemCall` (the v3 BIOS still has them). In a VM program,
  `SYSCALL` with any of them runs this code inside `vm`
  ([VMOverview.md](../Applets/VM/Docs/VMOverview.md)). A Hopper program does its `long` arithmetic
  with `hvm`'s instructions (`ADDL`, `MULL` ...), which run this code inside `hvm`
  ([HVM.md](../Applets/Hopper/VM/Docs/HVM.md)).

---

## Floating point

IEEE 754 single precision in `NEXT` and `TOP`. The v2 BIOS has no float calls (to make room for
folders in the 8K ROM): `Applets/System/Float.asm` is the code, and an applet that uses it carries
what it calls (fmandel's floats are about 2.7K, with FloatAdd and FloatMul). The calls are methods of its unit `Float`; they use `M0`-`M17` as scratch and do
not keep Y. IDs `0x52`-`0x5E` answer `InvalidSystemCall` (the v3 BIOS still has them).

| Method | Result |
|--------|--------|
| `Float.Add` | `NEXT = NEXT + TOP` |
| `Float.Sub` | `NEXT = NEXT - TOP` |
| `Float.Mul` | `NEXT = NEXT * TOP` |
| `Float.Div` | `NEXT = NEXT / TOP` (`x / 0` is infinity, `0 / 0` is NaN; no error) |
| `Float.ToLong` | `NEXT = (long)NEXT` |
| `Float.FromLong` | `NEXT = (float)NEXT`: the long in `NEXT`, rounded to nearest (ties to even) |
| `Float.Print` | Prints the float in `TOP` in decimal; A = the number of fraction digits (0-9) |
| `Float.AddTo`, `Float.SubTo`, `Float.MulTo` | As Add, Sub and Mul, into `NEXT` with X = 0 or into `TOP` with X = `Float.ToTop` |
| `FloatAdd.AddTo`, `FloatAdd.SubTo`, `FloatMul.Mul`, `FloatMul.MulTo` | The same results, faster: `Applets/System/FloatAdd.asm` and `FloatMul.asm` (C's and Pascal's `CFloat` use them) |
| `Float.LT`, `Float.EQ`, `Float.NE`, `Float.GE`, `Float.LE`, `Float.GT` | C = the comparison |

**Behaviour**
- Round to nearest, ties to even; NaN and infinities as IEEE 754 (comparisons with NaN
  are false; `+0 == -0`).
- Denormal inputs count as zero, and results too small for a normal number become zero.
- `Float.ToLong` truncates toward zero; NaN, infinities and values outside
  -2147483648 .. 2147483647 return C clear with `NumericOverflow` in `LastError`.
- `Float.Print` prints `-` if the sign is set (so `-0.0` prints `-0.000000` with A = 6), the
  integer part, then with A from 1 to 9 a `.` and A digits (A = 0: no point; more than 9 counts as
  9). The digits are those of the exact value rounded at the last one printed, halves away from
  zero (`2.5` with A = 0 prints `3`; `float.MaxValue` prints all 39 digits). NaN prints `nan`,
  the infinities `inf` and `-inf`. It keeps `NEXT` and uses up to 50 bytes of the stack.
- `TOP` is not changed, but by the `To` calls with X = `Float.ToTop`.
- Speed: Float's own Mul is small: a multiplier byte at a time, eight shift-and-add steps in a
  loop, skipping the multiplier's zero bytes, and no multiplying by a power of two. FloatMul's
  multiplies by quarter squares (a x b = (a+b)^2/4 - (a-b)^2/4, from 2K of tables it builds in
  the heap on its first call: then `IDX`, `ACC` and X are kept, and with no room it leaves the
  product to Float's Mul): nine 8 x 8 products, six for a square (the same mantissa on both
  sides), none for a power of two (the exponents are added). FloatAdd lines up the operand with
  the smaller exponent a byte at a time, then a bit, and answers x + 0 and 0 + y without adding.
  Operands that are both ordinary numbers skip the checks for zero, infinity and NaN, and the
  comparisons work on the bit patterns without unpacking. The Mandelbrot samples (`fmandel.c`,
  `mandoled.asm`, both with FloatMul and FloatAdd) draw the whole set in 23.9 s and 24.1 s at
  14.7456 MHz.

`Long.asm` uses no other unit, `Float.asm` only `FloatPrint.asm` beside it (Print's digits, a
separate file to keep each under the 32K a BIOS file holds), and `FloatMul.asm` (with
`FloatSq.asm`) and `FloatAdd.asm` only Float. Each of the last three is under 10,000 bytes, so
asm reads it as source (no pre-built image: mku, which reads every unit from source, could not
build one with Float's source beside it). Outside themselves they name only `ZP`'s `TOP`,
`NEXT`, `M0`-`M17`, `LastError`, `ACC`, `IDX` and `BIOSDISPATCH`, and make their BIOS calls
(LongPrint, PrintChar, MemAllocate) by number. An applet gets those names from
`Interface/ZeroPage.asm`, a C program from `Applets/C/Runtime/CZP.asm`.

---

## Command-line arguments

The shell splits the command line on spaces into `LineBuffer` (`0x0700`, 64 bytes),
replacing each space with a null. Argument 0 is the command name. When a VM program
runs through `vm` the line reads `vm path ...`.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x6C` | **ArgCount** | - | A = number of arguments including the command. C set |
| `0x6E` | **ArgGet** | A = index (`0` = command) | `STR` = pointer to the argument; C clear if out of range |
| `0x84` | **Chain** | `STR` = a command line, at most 63 characters (for example `asm sieve`) | C set: the shell runs it when the program returns, after the program's earlier lines. C clear with `FilenameTooLong` if it is longer or the queue is full: the program's lines are cancelled |

Arguments are as typed: letters (either case), digits, `.`, `-` and `/` (the shell drops other characters).

**Chain** ([Shell.md](Shell.md#chained-commands)). The BIOS copies the line, so it may be anywhere,
also in the heap. When the program returns, the shell prints its prompt and the line (not for a
quiet line, one that starts with `@`: `@asm -rd sieve.asm`), then runs it exactly as if it had been typed (built-in commands, the current folder then `/bin`, arguments
as usual). Lines wait in a queue of 120 bytes: a program's lines run in the order it chained
them, ahead of the lines that were waiting when it started, so a program can chain `child args`
and then a line that runs itself again to finish. An empty line cancels the program's own lines.
A line that is too long or does not fit is refused, and cancels the program's own lines too. A
break (Ctrl-C or NMI) while a program runs drops the waiting lines up to the first that starts
with `!` (also quiet), which is kept: a program's way back after a break (`!turbo -r r`); with
none, every line goes. Chained programs may chain again.
The wrapper is `Args.Chain()` in `Applets/System/Args.asm`.

**Exit status** ([Shell.md](Shell.md#exit-status)). After each command line the shell copies
`LastError` to `Address.ExitStatus` (`0x0642`, v2) and then clears it: 0 for success, else the
error. A program reads there the status of the line before it, and fails by returning with
`LastError` not 0. `BIOSInterface.Failed` (`0x02`) is the code for a program that has printed
why itself: the shell prints no message for it.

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

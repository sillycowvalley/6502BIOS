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
| **X** | Holds the call ID on entry. Treat X as **destroyed** after any call. |
| **A** | Never preserved. Used for 8-bit inputs and results. |
| **Y** | Preserved unless the call uses it as an input or the call is listed under *Caveats*. |
| **C** | Set = success / true, clear = failure / false (unless noted). |
| **ZP.LastError** (`0x01`) | Set to an [error code](Errors.md) on failure. |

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
by any call that is not documented as preserving them.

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
| `0x12` | PrintChar | `0x25` | LongGE | | |

Any other ID returns C clear with `ErrorID.InvalidSystemCall`.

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

MemAllocate preserves `ACC`.

**Caveats (current release)**
- Never pass `IDX = 0` to MemFree: the null check exists only in `DEBUG` builds.
- Out of memory currently halts inside the BIOS instead of returning C clear.
- Sizes above `0xFFF6` wrap; do not request them.
- MemAvailable and MemMaximum change Y, `IDX` and `IDY`.

---

## File system (EEPROM)

Requires `HASEEPROM`. Files live on a 64K I2C EEPROM as a chain of 256-byte sectors.
Filenames are 1-13 characters, `A`-`Z`, `0`-`9` and `.`, and **must be upper case**
when passed to these calls. One file can be open for saving or loading at a time.

| Name | Value | Used by |
|------|-------|---------|
| `DirWalkAction.FindFile` | `2` | FileExists / FileStartLoad: data files |
| `DirWalkAction.FindExecutable` | `3` | FileExists / FileStartLoad: executable files |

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
| `0x06` | **FileDir** | - | Prints the directory to serial; C = success |
| `0x07` | **FileStartSave** | `STR` = filename | C = success. Replaces an existing file of the same name. |
| `0x08` | **FileAppendStream** | `SectorSource` = data, `TransferLength` = bytes | C = success, clear when the EEPROM is full |
| `0x09` | **FileEndSave** | A = `0x80` executable, `0x00` data | C = success |
| `0x0A` | **FileStartLoad** | `STR` = filename, A = DirWalkAction | C = success |
| `0x0B` | **FileNextStream** | - | C = data available; up to 256 bytes in `FileDataBuffer`, count in `TransferLength` |
| `0x0C` | **FileFormat** | - | Erases every file. C = success |

### Saving a file
1. `FileStartSave`
2. `FileAppendStream` as many times as needed
3. `FileEndSave` with the file type in A

### Loading a file
1. `FileStartLoad`
2. Call `FileNextStream` until C is clear, consuming all of `FileDataBuffer` each time.

**Caveats (current release)**
- Maximum file size is 32767 bytes (bit 15 of the stored length is the executable flag).
- A 0-byte data file is not recorded correctly; write at least one byte.
- After FileAppendStream fails, call FileEndSave and stop writing.

---

## C-style file I/O

Requires `CFILES`. There is a single `FILE*` with value `1`; only one file may be open.

| ID | Call | In | Out |
|----|------|----|-----|
| `0x30` | **FOpen** | `STR` = filename, `NEXT` = pointer to `"r"` or `"w"` | `TOP` = `1` (FILE*) or `0` (NULL) |
| `0x31` | **FClose** | `NEXT` = FILE* | `TOP` = `0` or `-1` |
| `0x32` | **FGetC** | `NEXT` = FILE* | `TOP` = byte `0`-`255`, or `-1` at EOF / error |
| `0x33` | **FRead** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** read, or `-1` |
| `0x34` | **FPutC** | `ACC` = byte, `NEXT` = FILE* | `TOP` = byte written, or `-1` |
| `0x35` | **FWrite** | `IDX` = buffer, `IDY` = element size, `ACC` = element count, `NEXT` = FILE* | `TOP` = **bytes** written, or `-1` |

A filename ending in `.COM` is opened as an executable file.

**Caveats (current release)**
- Pass filenames in upper case. Files are stored in upper case but looked up exactly as given.

---

## Serial console

| ID | Call | In | Out |
|----|------|----|-----|
| `0x0D` | **SerialWriteChar** | A = character | - |
| `0x0E` | **SerialWaitForChar** | - | A = character (blocks). Returns `0x03` if a break is pending. |
| `0x0F` | **SerialIsAvailable** | - | C = a character (or break) is waiting |
| `0x10` | **IsBreak** | - | C = Ctrl-C or NMI break detected. Clears the break flag. |

Input is interrupt driven into a 256-byte ring buffer with automatic XON/XOFF flow control.
Ctrl-C (`0x03`) and the NMI button do not enter the buffer; they set the break flag.

---

## Console output

| ID | Call | In | Out / preserves |
|----|------|----|-----------------|
| `0x11` | **PrintString** | `STR` = null-terminated string (max 255 chars) | - |
| `0x12` | **PrintChar** | A = character | Preserves A, X, Y |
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

**Caveats (current release)**
- TimeSeconds also changes X and `NEXT`.
- On real hardware the counter is read without disabling interrupts, so a reading can
  very occasionally be wrong by 256 ms or more.

---

## GPIO

Pins `0`-`7` are VIA port A, pins `8`-`15` are VIA port B. Pins 8 and 9 are the I2C bus
(see [Hardware.md](Hardware.md#gpio-and-i2c)).

| ID | Call | In | Out |
|----|------|----|-----|
| `0x26` | **PinMode** | A = pin, Y = `0` input / `1` output | - |
| `0x27` | **PinRead** | A = pin | A = `0` or `1`; Z set when low |
| `0x28` | **PinWrite** | A = pin, Y = `0` low / `1` high | - |

**Caveat:** pin numbers above 15 are not rejected and will change the wrong port bits.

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

**Caveats (current release)**
- Do not rely on C after LongAdd, LongSub or LongMul.
- LongGT and LongGE leave `NEXT` and `TOP` swapped.
- LongPrint may overwrite `TOP`.
- Signed comparisons are wrong when `NEXT - TOP` overflows (operands more than 2^31 apart).
- Most of these calls change Y as well as X; save Y if you need it.

---

## Floating point

Requires `HASFLOAT`. IEEE 754 single precision in `NEXT` and `TOP`.

| ID | Call | Result |
|----|------|--------|
| `0x29` | **FloatAdd** | `NEXT = NEXT + TOP` |
| `0x2A` | **FloatSub** | `NEXT = NEXT - TOP` |
| `0x2B` | **FloatMul** | `NEXT = NEXT * TOP` |
| `0x2C` | **FloatDiv** | `NEXT = NEXT / TOP` (no divide-by-zero error) |
| `0x2D` | **FloatToLong** | `NEXT = (long)NEXT` |
| `0x2E` | **FloatLT** | C = `NEXT < TOP` |
| `0x2F` | **FloatEQ** | C = `NEXT == TOP` |

---

## Command-line arguments

The shell splits the command line on spaces into `LineBuffer` (`0x0700`, 64 bytes),
replacing each space with a null. Argument 0 is the command name.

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

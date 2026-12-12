# Shell

After reset the BIOS clears the screen, prints `SYSTEM READY` and the free memory
and disk space, then shows a `> ` prompt. On the v1 board the disk is the EEPROM:

```
SYSTEM READY
MEMORY 54526 BYTES FREE
EEPROM 64768 BYTES FREE
> 
```

On the v2 board it is the CompactFlash card (a 32 MB card):

```
SYSTEM READY
MEMORY 54526 BYTES FREE
DISK 33414144 BYTES FREE
> 
```

Without an EEPROM (card) the last line reads `EEPROM NOT FOUND` (`DISK NOT FOUND`); with an
unformatted one, `EEPROM NOT FORMATTED` (`DISK NOT FORMATTED`): use `FORMAT`. On v2 every
message that says EEPROM on v1 says DISK (`DISK FULL`, `DISK ERROR`, `FORMAT DISK (Y/N)?`).

## Line editing

- Input is converted to upper case. Only letters, digits, `.` and space are accepted.
- Leading spaces are ignored; spaces separate arguments.
- Backspace (or Delete) removes the last character. Escape sequences (arrow keys etc.) are ignored.
- Ctrl-C abandons the line.
- A line can be up to 63 characters.

After a command the shell prints the message for any error left in `LastError` (for
example `FILE NOT FOUND`) and clears it.

## Built-in commands

| Command | Action |
|---------|--------|
| `DIR` | List files on the disk (name, size, `*` for executables) and the free space |
| `DEL name` | Delete a file |
| `HEX name` | Receive an Intel HEX file over serial and save it as executable `name.COM`. Asks before overwriting. |
| `MEM` | Show free heap and disk space |
| `FORMAT` | Erase the file system (asks Y/N). On v2 it writes a new file system over the card (under a second) |
| `CLS` | Clear the screen (VT100) |
| `EXIT` | Leave the shell: the BIOS disables interrupts and stops the CPU (`STP`) |
| `FLASH` | v3 only: receive a new BIOS as Intel HEX and write it to the flash; it runs from the next reset ([below](#flash-v3)). On v1 and v2 `FLASH` is not a command (`FILE NOT FOUND`) |
| `RX name` | v3 only: receive a file by XMODEM and save it as `name` (`.COM` names are saved as executable) ([below](#rx-and-tx-v3)) |
| `TX name` | v3 only: send the file `name` by XMODEM |

## Running programs

Any other first word is treated as a program name:

1. `NAME` becomes `NAME.COM` (a name that already contains `.` is used as given).
2. If an executable of that name exists, and its name does not end in `.BIN`, it is loaded
   at `0x0B00` and called (on v2 with one FileLoad, straight from the card). A program too big
   for the RAM gives `OUT OF MEMORY` and nothing runs.
3. Otherwise, if `NAME.BIN` exists (or the name typed is a `.BIN` file), the BIOS runs
   `VM.COM` with the command line `VM NAME ...`, so Hopper VM programs run by name.
4. Otherwise `FILE NOT FOUND` is printed.

When the program returns the shell re-creates the heap and closes any open file.

The program reads its arguments with the `ArgCount` / `ArgGet` system calls.
Ctrl-C or the NMI button sets the break flag, which programs poll with `IsBreak`.

## FLASH (v3)

`FLASH` replaces the BIOS in the v3 board's flash, over the serial line:

1. Type `FLASH`. The shell prints `SEND HEX:`.
2. Paste the BIOS's Intel HEX (the IDE and the assembler write it: records for the banked part
   from `0xC000`, for the fixed part from `0xE000`, then the vectors at `0xFFFA`). Records may be
   anywhere in `0xC000`-`0xFFFF` and in any order; bytes no record gives are written as `0xFF`. A `.`
   is printed per record.
3. After the end record the shell erases the flash's `0x0C000`-`0x0FFFF` (four 4K sectors) and
   writes the 16K image there, reading every byte back. It prints `FLASHED: PRESS RESET`. The files
   are not touched.
4. Press reset: the new BIOS boots. The BIOS running until then is the RAM copy, so it is not
   disturbed while the flash is written.

A record outside `0xC000`-`0xFFFF`, a bad checksum or a bad digit gives `BAD HEX` before anything is
erased. Ctrl-C abandons the upload, also before anything is erased. A byte that does not read back
gives `FLASH ERROR`; the flash then holds a broken BIOS, so program it again with `FLASH` before
pressing reset, or in a TL866 (the flash is in a PLCC-32 socket). The image is staged in RAM at
`0x2000`-`0x5FFF`, which is free while the shell runs.

## RX and TX (v3)

Files go to and from the v3 board by **XMODEM-CRC**, in 128-byte (SOH) and 1K (STX) blocks. Tera
Term does it (File → Transfer → XMODEM → Send or Receive, with CRC and 1K), and so does the IDE's
Tools → Real Board Console (Send File to SBC, Receive File from SBC).

- `RX name` prints `RECEIVING: SEND THE FILE BY XMODEM`, then asks for blocks with `C` every 3
  seconds for a minute. Start the send. Each good block is answered with ACK; a bad one (CRC,
  block number) with NAK, and the sender sends it again. The last block's trailing `0x1A` padding
  is removed, so the file is exactly as sent unless it ended in `0x1A` bytes itself. A name
  ending in `.COM` is saved as executable. The file replaces one of that name only when the
  transfer completes.
- `TX name` prints `SENDING: RECEIVE THE FILE BY XMODEM`, then waits up to a minute for the
  receiver's `C`. It sends 1K blocks, and a last block of at most 128 bytes as a 128-byte block,
  padded with `0x1A`.
- During a transfer Ctrl-C is data, not a break. Cancel from the other end (CAN). A cancelled or
  failed transfer prints `TRANSFER FAILED` and saves nothing.
- Blocks pass through user memory (`0x0B00`-`0x12FF`), which is free while the shell runs.

## HEX upload notes

- When it is ready the shell prints `SEND HEX:`; then paste the file.
- Data records (type `00`) are saved; the end record (type `01`) finishes the file;
  other record types are ignored.
- Data records must be contiguous and start at `0x0B00` (as the assembler writes them).
- Records can hold up to 128 data bytes (16 or 32 is normal). Upper or lower case hex.
- Every record's checksum is checked. A bad record (wrong checksum, bad digit, too
  long, or not where the previous one ended) abandons the upload: nothing is saved,
  `BAD HEX` is printed and the rest of the upload is discarded.
- Ctrl-C abandons the upload.
- A `.` is printed as each data record arrives. Pasting at full speed is fine: XON/XOFF
  (v1) or RTS/CTS (v2) holds the terminal when the BIOS falls behind.

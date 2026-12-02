# Shell

After reset the BIOS clears the screen, prints `SYSTEM READY` and the free memory
and EEPROM space, then shows a `> ` prompt.

## Line editing

- Input is converted to upper case. Only letters, digits, `.` and space are accepted.
- Leading spaces are ignored; spaces separate arguments.
- Backspace deletes the last character. Escape sequences (arrow keys etc.) are ignored.
- A line can be up to 63 characters.

## Built-in commands

| Command | Action |
|---------|--------|
| `DIR` | List files on the EEPROM |
| `DEL name` | Delete a file |
| `HEX name` | Receive an Intel HEX file over serial and save it as executable `name.COM`. Asks before overwriting. |
| `MEM` | Show free heap and EEPROM space |
| `FORMAT` | Erase the EEPROM file system (asks Y/N) |
| `CLS` | Clear the screen (VT100) |
| `EXIT` | Leave the shell |

## Running programs

Any other first word is treated as a program name:

1. `NAME` becomes `NAME.COM` (a name that already contains `.` is used as given).
2. If an executable `NAME.COM` exists it is loaded at `0x0B00` and called.
3. Otherwise, if `NAME.BIN` exists, the BIOS runs `VM.COM` with the command line
   `VM NAME ...`, so Hopper VM programs run by name.
4. Otherwise `FILE NOT FOUND` is printed.

The program reads its arguments with the `ArgCount` / `ArgGet` system calls.
Ctrl-C or the NMI button sets the break flag, which programs poll with `IsBreak`.

## HEX upload notes

- Only data records (type `00`) and the end record (type `01`) are used.
- Record addresses are ignored: records are stored in the order received, so the
  HEX file must be contiguous starting at `0x0B00`.
- Keep records to 128 data bytes or fewer (16 or 32 is normal).
- A `.` is printed as records arrive.

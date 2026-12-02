# Shell

After reset the BIOS clears the screen, prints `SYSTEM READY` and the free memory
and EEPROM space, then shows a `> ` prompt:

```
SYSTEM READY
MEMORY 54526 BYTES FREE
EEPROM 64768 BYTES FREE
> 
```

Without an EEPROM the last line reads `EEPROM NOT FOUND`; with an unformatted one,
`EEPROM NOT FORMATTED` (use `FORMAT`).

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
| `DIR` | List files on the EEPROM (name, size, `*` for executables) and the free space |
| `DEL name` | Delete a file |
| `HEX name` | Receive an Intel HEX file over serial and save it as executable `name.COM`. Asks before overwriting. |
| `MEM` | Show free heap and EEPROM space |
| `FORMAT` | Erase the EEPROM file system (asks Y/N) |
| `CLS` | Clear the screen (VT100) |
| `EXIT` | Leave the shell: the BIOS disables interrupts and stops the CPU (`STP`) |

## Running programs

Any other first word is treated as a program name:

1. `NAME` becomes `NAME.COM` (a name that already contains `.` is used as given).
2. If an executable of that name exists, and its name does not end in `.BIN`, it is loaded
   at `0x0B00` and called. A program too big for the RAM gives `OUT OF MEMORY`.
3. Otherwise, if `NAME.BIN` exists (or the name typed is a `.BIN` file), the BIOS runs
   `VM.COM` with the command line `VM NAME ...`, so Hopper VM programs run by name.
4. Otherwise `FILE NOT FOUND` is printed.

When the program returns the shell re-creates the heap and closes any open file.

The program reads its arguments with the `ArgCount` / `ArgGet` system calls.
Ctrl-C or the NMI button sets the break flag, which programs poll with `IsBreak`.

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
  holds the terminal while the EEPROM is written.

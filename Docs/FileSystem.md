# EEPROM File System

The BIOS keeps files on the board's 24AA512 serial EEPROM (64 KB, I2C address `0x50`,
128-byte write pages). This page describes the on-chip format; the calls that use it are in
[API.md](API.md#file-system-eeprom).

## Layout

The chip is treated as 256 **sectors** of 256 bytes. Sector *s* is EEPROM bytes
`s * 256` to `s * 256 + 255` and is written as two 128-byte page writes.

| Sector | Use |
|--------|-----|
| 0 | Allocation table (FAT) |
| 1-2 | Directory (32 entries) |
| 3-255 | File data (253 sectors = 64768 bytes) |

### Allocation table (sector 0)

One byte per sector:

| Value | Meaning |
|-------|---------|
| `0` | Free |
| `1` | Last sector of its file |
| `3`-`255` | The next sector of the file |

Bytes 0-2 (the entries for the FAT and directory sectors, which are never free) hold the
signature `'H' 'F' '1'` (`0x48 0x46 0x31`). A chip without it is reported as
`EEPROM NOT FORMATTED` at boot, and file calls fail with `EEPROM ERROR` until `FORMAT`.

### Directory (sectors 1 and 2)

Each sector holds 16 entries of 16 bytes:

| Offset | Size | Field |
|--------|------|-------|
| 0 | 13 | Name, upper case, padded with zeros (no terminator when 13 characters long) |
| 13 | 1 | First sector (`0` for an empty file) |
| 14 | 2 | Length in bytes, LSB first. Bit 15 set = executable |

An entry whose first name byte is `0` is unused. Names are 1-13 characters from
`A`-`Z`, `0`-`9` and `.`; the BIOS converts names to upper case before storing or looking
them up, so `hello.txt` and `HELLO.TXT` are the same file.

## Limits

| Limit | Value |
|-------|-------|
| Files | 32 |
| File size | 32767 bytes (bit 15 of the length is the executable flag) |
| Free space when empty | 64768 bytes |
| Open files | One, for loading or saving |

## How the BIOS writes

A save keeps its data in `FileDataBuffer` and writes a sector each time 256 bytes have
collected, always into a sector that is free in the FAT. Nothing else on the chip changes
until `FileEndSave`, which then writes, in this order:

1. the FAT, with the new file's chain allocated (a file being replaced keeps its chain);
2. the directory sector holding the entry;
3. the FAT again, with the replaced file's chain freed (only when a file was replaced).

So a save that fails part way (EEPROM full, the 32767-byte limit, an EEPROM error) or is
abandoned leaves the file system exactly as it was: the sectors it wrote were free and
stay free. A power cut between steps can at worst leave sectors allocated to no file;
`FORMAT` recovers them. Replacing a file needs room for the old and the new copy at once.

`FileDelete` clears the directory entry first and then frees the chain in the FAT.

During a save, FileExists, FileDir and the free-space count may be called: the save's
directory entry and allocation table are kept apart from what those calls use.
FileStartLoad, FileStartSave, FileDelete and FileFormat abandon a save in progress.

Every transfer starts by polling the chip until it acknowledges its address (up to 256
attempts, about 14 ms at 8 MHz), which waits out the previous 5 ms write cycle. A chip that
never answers, or that does not acknowledge a byte, gives `EEPROM ERROR`.

## RAM used

| Address | Use |
|---------|-----|
| `0x0800`-`0x08FF` | FAT copy (re-read from the chip at the start of each load, save and delete) |
| `0x0900`-`0x09FF` | One directory sector |
| `0x0A00`-`0x0AFF` | `FileDataBuffer`: the data sector being loaded or saved |
| `0x0600`-`0x0612` | The save in progress: its name, directory entry and the first sector of the file it replaces |
| `0x07E0`-`0x07EF` | The current filename in upper case |

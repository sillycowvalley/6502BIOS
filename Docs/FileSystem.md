# File System

The BIOS keeps files in chains of sectors with an allocation table and a directory. The calls
are in [API.md](API.md#file-system). The BIOS (`BIOS/`) uses the v2 board's CompactFlash card.

| | |
|---|---|
| Sector | 512 bytes (the card's own) |
| Volume | up to 65535 sectors (32 MB); the rest of a larger card is unused |
| Sector numbers | 16-bit |
| Allocation table | 128 KB on the card, read a sector at a time |
| Directory entry | 32 bytes |
| Entries | 1024, files and folders |
| Names | Paths of 1-15 character parts |
| File size | 16 MB - 1 (24-bit length) |
| Free space when empty | 33,389,568 bytes (32 MB card) |
| Signature | `HF4` |

# CompactFlash

A CompactFlash card in 8-bit True IDE mode (ZP `0xE0`-`0xE7`), sectors of 512 bytes
addressed by 16-bit LBA. `format` reads the card's size (IDENTIFY DEVICE), uses at most
65535 sectors, writes an empty file system and makes the folder `/bin`.

## Layout

| Sector | Use |
|--------|-----|
| 0 | Header |
| 1-256 | Allocation table: 2 bytes per sector, 256 entries per table sector |
| 257-320 | Directory: 16 entries of 32 bytes per sector, 1024 entries |
| 321-volume end | File data |

### Header (sector 0)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 3 | Signature `'H' 'F' '4'` |
| 3 | 2 | Sectors in the volume (at most 65535) |
| 5 | 2 | Free sectors (not counting a save in progress) |
| 7 | 2 | Where to start looking for a free sector |
| 9 | 2 | First sector of the save in progress (`0`: none) |
| 11 | 2 | The directory's end: one past the highest entry ever used (it never goes down until `format`) |
| 13-511 | | Zero |

Numbers are LSB first. A card without the signature is reported as `disk not formatted`.

### Allocation table (sectors 1-256)

The entry of sector *s* is bytes `2s` and `2s + 1` of the table (sector `1 + s / 256`):

| Value | Meaning |
|-------|---------|
| `0x0000` | Free |
| `0xFFFF` | Last sector of its file; also every sector that is not a data sector (0-320 and past the volume) |
| other | The next sector of the file |

### Directory (sectors 257-320)

One directory for the whole card. Each entry names the folder it is in.

| Offset | Size | Field |
|--------|------|-------|
| 0 | 16 | Name, zero padded (1-15 characters: `a`-`z`, `A`-`Z`, `0`-`9`, `.` and `-`; case-sensitive, so `notes` and `Notes` are two files) |
| 16 | 1 | Flags: bit 7 executable, bit 6 folder, bit 5 VM program |
| 17 | 2 | Its folder: that folder's entry number + 1; `0` = the root |
| 19 | 2 | First sector (`0` for an empty file or a folder) |
| 21 | 3 | Length in bytes (`0` for a folder) |
| 24 | 8 | Zero (spare) |

An entry whose first name byte is `0` is unused. The root has no entry. `.` and `..` are not
stored: a path walk does them. A file's path is found by following the folder numbers to the root.

Lookups read the directory only up to its end (header offset 11), so a card with few files is
quick to search. A new file takes the first free entry below the end, else the end itself.

### Directory filter

A lookup that fails would read every directory sector up to the end (about 17 sectors with
`/bin` and `/usr` installed, about 270 entries). The BIOS keeps a filter in RAM (a Bloom filter,
2048 bits at `0x0200`-`0x02FF`) so that most failed lookups read nothing:

- Each entry sets two bits, chosen by a hash of its name (up to its first zero) and its folder
  number (low byte, then high). The hash keeps three bytes a, b, c, all zero at first; for each
  byte x: a = a + x, b = (b xor a) rotated left one bit, c = c + b, a = a xor c. The first bit is
  bit (c and 7) of byte a, the second bit ((c >> 4) and 7) of byte b.
- A name whose two bits are not both set is not in that folder: the lookup (every file call's
  path, each folder on the way, FileRename's new name) answers "not found" without reading the
  card. When both are set the directory is read as before.
- The filter is built from the directory at reset (on a disk error it is filled with ones, so
  every lookup reads the card), emptied by `format`, and every entry FileEndSave (files and
  folders) or FileRename writes sets its bits before it goes to the card. A delete leaves its
  bits: a later lookup of that name only reads the card, as it would without the filter. A reset
  rebuilds it.
- On the card that Install /bin and Install /usr make (154 entries) 282 bits are set and 2.3%
  of the names it is likely to be asked for and does not hold (each name in every other folder,
  each with `.u` added) still read the card. A failed FileExists of `/usr/src/c/nosuch.c`
  takes 103,349 cycles instead of 195,378 (the three folders on the way are still found by
  reading), a command that is not there 41,783 instead of 441,269, and `pwd` typed in
  `/usr/src/c` (looked for there first) 77,132 instead of 307,275 (`DirFilterTests`, which also times
  `ls -l /bin` on this card: 1,520,572).
- Programs must leave `0x0200`-`0x03FF` alone (the filter, then StreamBuffer): a filter changed
  behind the BIOS's back could hide a file until the next reset.


## Folders and paths

- `/` separates the parts of a path; a path that starts with `/` starts at the root, any other at
  the current folder (BIOS RAM, `0x0629`; the root after reset).
- A folder is an entry with the folder flag and no data (FileStartSave, then FileEndSave with
  `0x40`). It is deleted only when no entry names it and it is not the current folder.
- FileRename changes an entry's name and folder in place: no data moves. Folders are not renamed
  or moved, so no folder can end up inside itself.
- Programs are looked for in the current folder, then in `/bin` ([Shell.md](Shell.md#running-programs)).

## How the BIOS writes

The allocation table does not fit in RAM, so a save links its chain into the table as it
goes: in SectorBuffer, which reaches the card when the buffer is needed for another sector, and
at the latest before the directory entry (step 2). On its first sector it writes the header with that sector as "save in progress" (and the
directory's end, if the new entry moves it). `FileEndSave` then writes, in this order:

1. for a save with no data (an empty file or a folder), the header with the directory's end;
2. the directory entry;
3. the header, with the new free count and no save in progress;
4. the replaced file's chain freed in the table, then the header again (only when a file was replaced).

A save that fails (disk full, the 16 MB limit, a card error), is abandoned (another
FileStartLoad, FileStartSave, FileDelete, Close) or is cut off by a power failure
leaves its chain recorded in the header; the next file call (at boot, the `MEM` line) frees
the sectors whose links reached the card (the others are still free there) and clears the
record. If the power went between steps 2 and 3, the directory entry has that chain: the file is
whole, so the next file call keeps it, takes its sectors off the free count and clears the
record (it looks through the directory for the entry, only when a save is recorded). So a power
cut at any write leaves the old file or the new one, never half of each.
A power cut after step 2 of a save that replaces a file can leave sectors allocated to no file; `format` recovers
them. Replacing a file needs room for the old and the new copy at once.

`FileDelete` clears the directory entry, frees the chain, then writes the header.

Every command waits for the card; a card still busy after about 2 s (at 14.7456 MHz), or one that
reports an error, gives `DISK ERROR`. The board has no card detect: at boot a status of `0xFF`
(nothing drives the bus), a card that stays busy, or a device register that does not keep what is
written to it means no card, and the BIOS reports `DISK NOT FOUND`.

## RAM used

| Address | Use |
|---------|-----|
| `0x0800`-`0x09FF` | `SectorBuffer`: one table or directory sector (a write-back cache of one sector) |
| `0x0200`-`0x02FF` | The directory filter ([above](#directory-filter)) |
| `0x0300`-`0x03FF` | `StreamBuffer`: the other half of the data sector being loaded or saved |
| `0x0A00`-`0x0AFF` | `FileDataBuffer`: 256 bytes of data being loaded or saved (half a sector); during FileLoad, half a table sector (not while a save is open) |
| `0x0600`-`0x063B` | The save in progress (name, entry, its folder, first sector, replaced file), the buffer's state, a copy of the header, the live free count, the current folder, FileLoad's table half |
| `0x063C`-`0x0641` | The last disk error: why, the command, the sector, the card's status and error registers (`Address.DiskError`; `diskerr` prints it, [Errors.md](Errors.md#disk-errors-v2)) |
| `0x06C0`-`0x06F1` | FileLoad's read loop, copied from the ROM at reset and patched per page |
| `0x07E0`-`0x07EF` | The current name (the last part of a path) |
| Zero page `M5`-`M7`, `M10`-`M14`, `M17` | Working values during a file call (a path walk's folder and position, a chain being allocated or freed, the filter's hash in `M10`, `M11`, `M14`) |

Every card transfer ends within the system call that starts it (a real card took the first
byte of a write's second half twice when the write was held open between calls), and every data
sector goes to or from the card once. FileNextStream reads the whole sector when it wants its
first half: that half into FileDataBuffer, the second into StreamBuffer, from where the next
FileNextStream copies it. A save's first 256 bytes of a sector are copied into StreamBuffer and
go to the card with the second 256. Only one load or save is open at a time, so they share
StreamBuffer, and no other call uses it. The table sector a save is linking stays in SectorBuffer
between sectors. The header (sector 0) is written straight from its RAM copy. FileLoad reads
each sector once, straight into place. A FileLoad leaves a save open: it keeps the save's place
and length (`sectorL` ... `length2`) on the stack, does not touch FileDataBuffer or StreamBuffer,
and reads its chain's table through SectorBuffer (which writes back the save's table sector first).
So a program can load a file (an overlay, a tree) while it writes another (`FileSystemTests.LoadWhileSaving`).

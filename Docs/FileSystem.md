# File System

The BIOS keeps files in chains of sectors with an allocation table and a directory. The calls
are in [API.md](API.md#file-system). The BIOS (`BIOS/`) uses the v2 board's CompactFlash card;
the v3 board's own BIOS (`BIOS/V3/`) uses its flash.

| | v2 board: CompactFlash | v3 board: flash |
|---|---|---|
| Sector | 512 bytes (the card's own) | 4K clusters (the flash's erase sectors) |
| Volume | up to 65535 sectors (32 MB); the rest of a larger card is unused | 120 clusters (480K) |
| Sector numbers | 16-bit | 8-bit (1-120) |
| Allocation table | 128 KB on the card, read a sector at a time | 128 bytes, in RAM |
| Directory entry | 32 bytes | 32 bytes |
| Entries | 1024, files and folders | 64 files, no folders |
| Names | Paths of 1-15 character parts | 1-13 characters |
| File size | 16 MB - 1 (24-bit length) | 480K (24-bit length) |
| Free space when empty | 33,389,568 bytes (32 MB card) | 491,520 bytes |
| Signature | `HF4` | `HF3` |

# v2: CompactFlash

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
  reading), a command that is not there 42,527 instead of 441,269, and `pwd` typed in
  `/usr/src/c` (looked for there first) 77,132 instead of 307,275 (`DirFilterTests`, which also times
  `ls -l /bin` on this card: 1,231,491).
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
record. The directory never points to a half-saved file.
A power cut between steps 3 and 4 can leave sectors allocated to no file; `format` recovers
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

# v3: flash

The v3 board's SST39VF040 (512K) holds the BIOS and the files. Its code is in the BIOS's bank
(`BIOS/Disk.asm`); the file calls are the same as on v2.

## Layout

| Flash | Use |
|-------|-----|
| `0x00000`-`0x07FFF` | Clusters 1-8 |
| `0x08000`-`0x0BFFF` | Four metadata slots, one 4K sector each |
| `0x0C000`-`0x0FFFF` | The BIOS: its bank (`0x0C000`) and its fixed 8K (`0x0E000`) |
| `0x10000`-`0x7FFFF` | Clusters 9-120 |

Cluster *c* is at sector *c* - 1, plus 8 for *c* of 9 or more.

### Metadata (`0x890` bytes, in a slot)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 3 | Signature `'H' 'F' '3'` |
| 3 | 4 | Sequence number, LSB first |
| 7 | 7 | Zero |
| 14 | 2 | Checksum: the 16-bit sum of all `0x890` bytes, these two counted as zero |
| 16 | 128 | Cluster table: one byte per cluster. `0` free, `0xFF` last of its file, else the next cluster. Entries 0 and 121-127 hold `0xFF` |
| 144 | 2048 | Directory: 64 entries of 32 bytes |

| Directory entry offset | Size | Field |
|--------|------|-------|
| 0 | 16 | Name, upper case, zero padded (1-13 characters: `A`-`Z`, `0`-`9` and `.`) |
| 16 | 1 | Flags: bit 7 executable |
| 17 | 1 | First cluster (`0` for an empty file) |
| 18 | 3 | Length in bytes |
| 21 | 11 | Zero (spare) |

An entry whose first name byte is `0` is unused.

## How the BIOS writes

The metadata lives in RAM (the BIOS's bank, RAM page 9) while the BIOS runs. At boot the BIOS reads
the slot with a good signature and checksum and the highest sequence number; with none, the flash
is `NOT FORMATTED`.

A save takes clusters as it fills them, round robin from the last one taken, and erases each when
it takes it. Its chain is linked in RAM only. `FileEndSave` writes the last bytes, the directory
entry, frees the replaced file's clusters (in RAM), then **commits**: the sequence number goes up
by one and the whole metadata goes to slot (sequence AND 3), in this order:

1. erase the slot;
2. write bytes 16 to the end (table and directory);
3. write bytes 0-15 (signature, sequence number, checksum).

A power cut before step 3 ends leaves that slot without a good checksum, and the next boot takes
the slot before it: the file system as it was before the save. A save that fails (disk full, a
flash error), is abandoned or is cut off never reaches the flash's metadata; its clusters are
freed in RAM at the next file call. Replacing a file needs room for the old and the new copy at
once. `FileDelete` and `format` commit too.

Endurance: the SST39VF040 takes 100,000 erases per sector. The four slots share the commits and
the clusters are taken in turn.

A flash byte or sector that does not read back as written gives `FLASH ERROR`.

## RAM used

| Address | Use |
|---------|-----|
| RAM page 9, `0xD6F0`-`0xDF8F` in the window | A slot's header while choosing one, then the metadata |
| `0x0A00`-`0x0AFF` | `FileDataBuffer`: 256 bytes of data being loaded or saved |
| `0x0600`-`0x063F` | The save in progress (name, entry, replaced file, first cluster), the free count, the bank switch, the flash transfers and XMODEM |
| `0x07E0`-`0x07EF` | The current filename in upper case |

`FileLoad` reads a cluster at a time straight into place, through the caller's window, so a
program may load into `0xC000`-`0xDFFF`.


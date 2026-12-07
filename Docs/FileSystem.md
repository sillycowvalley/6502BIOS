# File System

The BIOS keeps files in chains of sectors with an allocation table and a directory. The calls
are in [API.md](API.md#file-system) and are the same on both boards.

| | v1 board: 24AA512 EEPROM | v2 board: CompactFlash | v3 board: flash |
|---|---|---|---|
| Sector | 256 bytes | 512 bytes (the card's own) | 4K clusters (the flash's erase sectors) |
| Volume | 64 KB (256 sectors) | up to 65535 sectors (32 MB); the rest of a larger card is unused | 120 clusters (480K) |
| Sector numbers | 8-bit | 16-bit | 8-bit (1-120) |
| Allocation table | 256 bytes, read into RAM | 128 KB on the card, read a sector at a time | 128 bytes, in RAM |
| Directory entry | 16 bytes | 32 bytes | 32 bytes |
| Files | 32 | 256 | 64 |
| File size | 32767 bytes | 16 MB - 1 (24-bit length) | 480K (24-bit length) |
| Free space when empty | 64768 bytes | 33,414,144 bytes (32 MB card) | 491,520 bytes |
| Signature | `HF1` | `HF2` | `HF3` |

# v1: EEPROM

The 24AA512 serial EEPROM: 64 KB, I2C address `0x50`, 128-byte write pages.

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

# v2: CompactFlash

A CompactFlash card in 8-bit True IDE mode (ZP `0xE0`-`0xE7`), sectors of 512 bytes
addressed by 16-bit LBA. `FORMAT` reads the card's size (IDENTIFY DEVICE) and uses at most
65535 sectors.

## Layout

| Sector | Use |
|--------|-----|
| 0 | Header |
| 1-256 | Allocation table: 2 bytes per sector, 256 entries per table sector |
| 257-272 | Directory: 16 entries of 32 bytes per sector, 256 entries |
| 273-volume end | File data |

### Header (sector 0)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 3 | Signature `'H' 'F' '2'` |
| 3 | 2 | Sectors in the volume (at most 65535) |
| 5 | 2 | Free sectors (not counting a save in progress) |
| 7 | 2 | Where to start looking for a free sector |
| 9 | 2 | First sector of the save in progress (`0`: none) |
| 11-511 | | Zero |

Numbers are LSB first. A card without the signature is reported as `DISK NOT FORMATTED`.

### Allocation table (sectors 1-256)

The entry of sector *s* is bytes `2s` and `2s + 1` of the table (sector `1 + s / 256`):

| Value | Meaning |
|-------|---------|
| `0x0000` | Free |
| `0xFFFF` | Last sector of its file; also every sector that is not a data sector (0-272 and past the volume) |
| other | The next sector of the file |

### Directory (sectors 257-272)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 16 | Name, upper case, zero padded (1-13 characters, as on v1) |
| 16 | 1 | Flags: bit 7 executable |
| 17 | 2 | First sector (`0` for an empty file) |
| 19 | 3 | Length in bytes |
| 22 | 10 | Zero (spare) |

An entry whose first name byte is `0` is unused.

## How the BIOS writes

The allocation table no longer fits in RAM, so a save links its chain into the table as it
goes. On its first sector it writes the header with that sector as "save in progress".
`FileEndSave` then writes, in this order:

1. the directory entry;
2. the header, with the new free count and no save in progress;
3. the replaced file's chain freed in the table, then the header again (only when a file was replaced).

A save that fails (disk full, the 16 MB limit, a card error), is abandoned (another
FileStartLoad, FileStartSave, FileLoad, FileDelete, Close) or is cut off by a power failure
leaves its sectors allocated and recorded in the header; the next file call (at boot, the
`MEM` line) frees them and clears the record. The directory never points to a half-saved file.
A power cut between steps 2 and 3 can leave sectors allocated to no file; `FORMAT` recovers
them. Replacing a file needs room for the old and the new copy at once.

`FileDelete` clears the directory entry, frees the chain, then writes the header.

Every command waits for the card; a card still busy after about 2 s (at 14 MHz), or one that
reports an error, gives `DISK ERROR`. The board has no card detect: at boot a status of `0xFF`
(nothing drives the bus), a card that stays busy, or a device register that does not keep what is
written to it means no card, and the BIOS reports `DISK NOT FOUND`.

## RAM used

| Address | Use |
|---------|-----|
| `0x0800`-`0x09FF` | `SectorBuffer`: one table, directory or header sector (a write-back cache of one sector); during a save also the first half of the sector being filled |
| `0x0A00`-`0x0AFF` | `FileDataBuffer`: 256 bytes of data being loaded or saved (half a sector) |
| `0x0600`-`0x0625` | The save in progress (name, directory entry, replaced file, first sector), the buffer's state, a copy of the header and the live free count |
| `0x07E0`-`0x07EF` | The current filename in upper case |

FileNextStream reads the whole sector each time and keeps the half it needs, so streaming
reads each sector twice; FileLoad reads each sector once, straight into place.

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
| 0 | 16 | Name, upper case, zero padded (1-13 characters, as on v1) |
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
once. `FileDelete` and `FORMAT` commit too.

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


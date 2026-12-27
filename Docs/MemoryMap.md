# Memory Map

## RAM

| Address | Size | Use |
|---------|------|-----|
| `0x0000`-`0x00FF` | 256 | Zero page (see below) |
| `0x0100`-`0x01FF` | 256 | 6502 hardware stack |
| `0x0200`-`0x03FF` | 512 | v2: the BIOS's directory filter (`0x0200`-`0x02FF`, [FileSystem.md](FileSystem.md#directory-filter)) and `StreamBuffer` (`0x0300`-`0x03FF`, the other half of a streamed sector, [FileSystem.md](FileSystem.md#ram-used)); programs leave it alone |
| `0x0400`-`0x04FF` | 256 | v2: Folio's globals page (`Address.FolioGlobals`): `vm -k` starts a program's globals from it and copies them back when it ends, so they are kept from one statement at `folio`'s prompt to the next. `folio` sets it to 0 when it starts afresh (not when it comes back after a statement, `run` or `edit`), on `load`, for a new `var`'s bytes and before `run`. GIBL also uses the page, for its stacks |
| `0x0500`-`0x05FF` | 256 | Serial input ring buffer |
| `0x0600`-`0x06FF` | 256 | Reserved; `0x0600`-`0x063B` holds the file system's state (the save in progress, the current folder); `0x0637`-`0x0638` (v2) the chain queue's length and insert point; `0x063C`-`0x0641` (v2) the last disk error (`Address.DiskError`); `0x0642` (v2) the last command line's exit status (`Address.ExitStatus`, [Shell.md](Shell.md#exit-status)); `0x0643`-`0x0644` (v2) the running program's break handler (`Address.BreakVector`, [API.md](API.md#break-handler)) and `0x0645` a break it has not had yet; `0x0646`-`0x0647` the screen's driver (`Address.ScreenVector`, [BIOS.md](BIOS.md#the-screen-and-its-keyboard)); `0x0648`-`0x06BF` (v2) the chained command lines (`ChainBuffer`, [Shell.md](Shell.md#chained-commands)); `0x06C0`-`0x06F1` (v2) FileLoad's read loop; `0x06F2`-`0x06F7` (v2) FileReadAt's last file (its DirWalkAction, first sector and length); `0x06F8`-`0x06F9` the screen's driver's keyboard (`Address.InputVector`); `0x06FA`-`0x06FD` the GPIO card's two words (`Address.CardPins`, [API.md](API.md#gpio)) |
| `0x0700`-`0x07FF` | 256 | Workspace (below) |
| `0x0800`-`0x0AFF` | 768 | File system buffers (always reserved, even without a disk) |
| `0x0B00`-top of RAM | | User program, then heap |

Programs are always loaded at **`0x0B00`** and entered there with `JMP`. When the program
returns (`RTS`) the BIOS re-initialises the heap and closes any open C file.
The heap starts on the first page after the last page loaded.

### Workspace `0x0700`-`0x07FF`

| Address | Size | Name | Use |
|---------|------|------|-----|
| `0x0700`-`0x073F` | 64 | `LineBuffer` | Command line; arguments separated by nulls |
| `0x0740`-`0x07BF` | 128 | `HexBuffer` | Intel HEX record data during `HEX`; the folders on the way up during `DirName`; a compiler's error line for turbo (`Applets/System/ErrorFile.asm`) |
| `0x07C0`-`0x07DF` | 32 | `GeneralBuffer` | Program names built by the shell |
| `0x07E0`-`0x07EF` | 16 | `NameBuffer` | The current filename, zero padded |
| `0x07F0`-`0x07FF` | 16 | | v2: FileReadAt's last path (up to 15 characters and its 0; a longer one is not kept) |

### File system buffers `0x0800`-`0x0AFF`

| Address | Size | Use |
|---------|------|-----|
| `0x0800`-`0x09FF` | 512 | `SectorBuffer`: one 512-byte table, directory or header sector |
| `0x0A00`-`0x0AFF` | 256 | `FileDataBuffer`: half a data sector being loaded or saved |

### ROM

The BIOS is an 8K ROM (`ROM_8K`) from `0xE000` to `0xFFFF`.

- **v2:** 64K of RAM. At reset the ROM (a 28C64) is read at `0xE000`-`0xFFFF`; the BIOS's
  first instructions copy it into the RAM underneath and drive VIA PB7 high, which switches the
  ROM off and makes the RAM copy read-only. Programs get `0x0B00`-`0xDFFF`.
  A program that keeps something at a fixed address (asm, mku, Hopper's VM, int, and the programs pas
  makes) keeps it below `0xDA00`: the last 1.5 KB before the BIOS is for the driver of the v3 board's
  screen and keyboard. The heap ends where `RamTop` says, so the other programs still use that
  memory while no driver is there.
- **v3:** the same, with the expansion cards at `0xE000`-`0xE01F`
  ([HopperSBCv3.md](../Boards/HopperSBCv3/HopperSBCv3.md#the-cards-addresses)). The BIOS leaves those bytes
  empty. On v2 they are RAM the BIOS never fills, read-only once it runs.

## Zero page

| Address | Name | Use | Applets |
|---------|------|-----|---------|
| `0x00` | `FLAGS` | bit 7 exiting, bit 6 its keyboard too, bit 5 the screen's driver is in, bit 3 file system formatted, bit 2 receiving paused, bit 1 card present, bit 0 break | read only |
| `0x01` | `LastError` | Last [error code](Errors.md) | read / clear |
| `0x02`-`0x03` | `FREELIST` | Heap free list | do not touch |
| `0x04` | `HEAPSTART` | Heap start page | do not touch |
| `0x05` | `HEAPSIZE` | Heap size in pages | do not touch |
| `0x06`-`0x07` | Serial buffer write / read index | | do not touch |
| `0x08`-`0x09` | `S0`, `S1` | Shell scratch | do not touch |
| `0x0A`-`0x0C` | `OutB`, `InB`, `LastAck` | File system state | do not touch |
| `0x0D` | `TEMP` | Very short-lived scratch | scratch |
| `0x0E`-`0x0F` | `S2`, `S3` | Shell scratch | do not touch |
| `0x10`-`0x11` | `ACC` | 16-bit parameter | parameter |
| `0x12`-`0x15` | `TOP` | 32-bit parameter / result | parameter |
| `0x16`-`0x19` | `NEXT` | 32-bit parameter / result | parameter |
| `0x1A`-`0x1B` | `IDX` | Pointer | parameter |
| `0x1C`-`0x1D` | `IDY` | Pointer | parameter |
| `0x1E`-`0x1F` | `STR` | String pointer | parameter |
| `0x20`-`0x21` | `JumpTable` | Hopper assembler `switch` jump tables | toolchain |
| `0x22`-`0x23` | `BIOSDISPATCH` | System call vector | read only |
| `0x24`-`0x27` | `TICK0`-`TICK3` | Millisecond counter | read only |
| `0x28`-`0x29` | | 0x28: the BIOS's count of room in the UART's transmit FIFO; 0x29: `ChainAt`, where the shell reads the first chained line | do not touch |
| `0x2A` | `ArgLength` | Bytes of `LineBuffer` holding the command line | do not touch |
| `0x2B` | `RamTop` | First page above the programs' memory (`0xE0`) | read only |
| `0x2C`-`0x2F` | `S4`-`S7` | Shell scratch | do not touch |
| `0x30`-`0x41` | `M0`-`M17` | Shared scratch (the BIOS's heap, time and file calls; `System/Long`, `System/Float`) | changed by calls |
| `0x42`-`0x45` | `FS0`-`FS3` | `SectorSource`, `TransferLength` (file call parameters) | parameter |
| `0x46`-`0x52` | `FS4`-`FS16` | File system and CompactFlash state | do not touch |
| `0x53`-`0x58` | | C file state, directory scan, file type | do not touch |
| `0x59`-`0xDE` | | **Free for applets**: they hold what the last program left there (or power-on noise), so an applet sets what it reads, or clears the range first | yours |
| `0xDF` | | Free. asm and mku use it (`AZ.ownerH`, `Applets/Asm/AZ.asm`) | yours |
| `0xE0`-`0xEB` | | CompactFlash and UART | hardware |
| `0xEC`-`0xFF` | | UART and VIA | hardware |

### Hardware registers

| Address | Register |
|---------|----------|
| `0xE0` | CompactFlash data |
| `0xE1` | CF error / feature |
| `0xE2` | CF sector count |
| `0xE3`-`0xE5` | CF LBA bits 0-23 |
| `0xE6` | CF device (bit 6 LBA) |
| `0xE7` | CF status / command |
| `0xE8` | UART receive / transmit (divisor low with LCR bit 7) |
| `0xE9` | UART interrupt enable (divisor high) |
| `0xEA` | UART interrupt identification / FIFO control |
| `0xEB` | UART line control |
| `0xEC` | UART modem control |
| `0xED` | UART line status |
| `0xEE`-`0xEF` | UART modem status, scratch |
| `0xF0` / `0xF1` | VIA port B / port A (PB7: ROM off) |
| `0xF2` / `0xF3` | VIA DDRB / DDRA |
| `0xF4`-`0xF7` | VIA timer 1 counter and latch |
| `0xF8`-`0xF9` | VIA timer 2 |
| `0xFA` | VIA shift register |
| `0xFB` / `0xFC` | VIA ACR / PCR |
| `0xFD` / `0xFE` | VIA IFR / IER |
| `0xFF` | VIA port A (no handshake) |

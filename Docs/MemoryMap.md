# Memory Map

## RAM

| Address | Size | Use |
|---------|------|-----|
| `0x0000`-`0x00FF` | 256 | Zero page (see below) |
| `0x0100`-`0x01FF` | 256 | 6502 hardware stack |
| `0x0200`-`0x04FF` | 768 | Reserved (extended stack pages 1-3) |
| `0x0500`-`0x05FF` | 256 | Serial input ring buffer |
| `0x0600`-`0x06FF` | 256 | Reserved; `0x0600`-`0x0612` holds the state of the save in progress |
| `0x0700`-`0x07FF` | 256 | Workspace (below) |
| `0x0800`-`0x0AFF` | 768 | File system buffers (always reserved, even without EEPROM) |
| `0x0B00`-top of RAM | | User program, then heap |

Programs are always loaded at **`0x0B00`** and entered there with `JMP`. When the program
returns (`RTS`) the BIOS re-initialises the heap and closes any open C file.
The heap starts on the first page after the last page loaded.

### Workspace `0x0700`-`0x07FF`

| Address | Size | Name | Use |
|---------|------|------|-----|
| `0x0700`-`0x073F` | 64 | `LineBuffer` | Command line; arguments separated by nulls |
| `0x0740`-`0x07BF` | 128 | `HexBuffer` | Intel HEX record data during `HEX` |
| `0x07C0`-`0x07DF` | 32 | `GeneralBuffer` | Program names built by the shell |
| `0x07E0`-`0x07EF` | 16 | `NameBuffer` | The current filename, upper case, zero padded |
| `0x07F0`-`0x07FF` | 16 | | Unused |

### File system buffers `0x0800`-`0x0AFF`

| Address | Size | Use |
|---------|------|-----|
| `0x0800`-`0x08FF` | 256 | Copy of the allocation table (EEPROM sector 0) |
| `0x0900`-`0x09FF` | 256 | One directory sector |
| `0x0A00`-`0x0AFF` | 256 | `FileDataBuffer` - data sector for load / save |

### ROM

The BIOS is an 8K ROM (`ROM_8K`) from `0xE000` to `0xFFFF`; RAM ends at `0x7FFF`, `0xBFFF`
or `0xDFFF` depending on the CPLD image (the BIOS probes it at reset).

## Zero page

| Address | Name | Use | Applets |
|---------|------|-----|---------|
| `0x00` | `FLAGS` | bit 7 exiting, bit 3 file system formatted, bit 2 XOFF sent, bit 1 EEPROM present, bit 0 break | read only |
| `0x01` | `LastError` | Last [error code](Errors.md) | read / clear |
| `0x02`-`0x03` | `FREELIST` | Heap free list | do not touch |
| `0x04` | `HEAPSTART` | Heap start page | do not touch |
| `0x05` | `HEAPSIZE` | Heap size in pages | do not touch |
| `0x06`-`0x07` | Serial buffer write / read index | | do not touch |
| `0x08`-`0x09` | `S0`, `S1` | Shell scratch | do not touch |
| `0x0A`-`0x0C` | `OutB`, `InB`, `LastAck` | I2C bit-bang state (`LastAck` counts ACK polls) | do not touch |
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
| `0x28`-`0x29` | `EmulatorPCL/H` | Emulator PC capture | do not touch |
| `0x2A` | `ArgLength` | Bytes of `LineBuffer` holding the command line | do not touch |
| `0x2B` | `RamTop` | First page above RAM (`0x80`, `0xC0` or `0xE0`) | read only |
| `0x2C`-`0x2F` | `S4`-`S7` | Shell scratch | do not touch |
| `0x30`-`0x41` | `M0`-`M17` | Shared BIOS scratch (heap, time, Long, Float, file calls) | changed by calls |
| `0x42`-`0x45` | `FS0`-`FS3` | `SectorSource`, `TransferLength` (file call parameters) | parameter |
| `0x46`-`0x52` | `FS4`-`FS16` | File system and EEPROM state | do not touch |
| `0x53`-`0x58` | | C file state, directory scan, file type | do not touch |
| `0x59`-`0xEB` | | **Free for applets** | yours |
| `0xEC`-`0xFF` | | ACIA / VIA registers | hardware |

### Hardware registers

| Address | Register |
|---------|----------|
| `0xEC` | 6850 ACIA control / status |
| `0xED` | 6850 ACIA data |
| `0xEE`-`0xEF` | Reserved |
| `0xF0` / `0xF1` | VIA port B / port A |
| `0xF2` / `0xF3` | VIA DDRB / DDRA |
| `0xF4`-`0xF7` | VIA timer 1 counter and latch |
| `0xF8`-`0xF9` | VIA timer 2 |
| `0xFA` | VIA shift register |
| `0xFB` / `0xFC` | VIA ACR / PCR |
| `0xFD` / `0xFE` | VIA IFR / IER |
| `0xFF` | VIA port A (no handshake) |

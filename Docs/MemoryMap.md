# Memory Map

## RAM

| Address | Size | Use |
|---------|------|-----|
| `0x0000`-`0x00FF` | 256 | Zero page (see below) |
| `0x0100`-`0x01FF` | 256 | 6502 hardware stack |
| `0x0200`-`0x04FF` | 768 | Reserved (extended stack pages 1-3) |
| `0x0500`-`0x05FF` | 256 | Serial input ring buffer |
| `0x0600`-`0x06FF` | 256 | I2C input buffer (`I2C.RequestFrom`) |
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
| `0x07C0`-`0x07FF` | 64 | `GeneralBuffer` | Temporary (executable name building, etc.) |

### File system buffers `0x0800`-`0x0AFF`

| Address | Size | Use |
|---------|------|-----|
| `0x0800`-`0x08FF` | 256 | FAT cache |
| `0x0900`-`0x09FF` | 256 | Current directory sector |
| `0x0A00`-`0x0AFF` | 256 | `FileDataBuffer` - data sector for load / save |

### ROM

| Build | ROM start |
|-------|-----------|
| `ROM_8K` | `0xE000` |
| `ROM_16K` (UNIVERSAL, MECB6502) | `0xC000` |
| `ROM_32K` (DEBUG) | `0x8000` |

## Zero page

| Address | Name | Use | Applets |
|---------|------|-----|---------|
| `0x00` | `FLAGS` | bit 7 exiting, bit 2 XOFF sent, bit 1 EEPROM present, bit 0 break | read only |
| `0x01` | `LastError` | Last [error code](Errors.md) | read / clear |
| `0x02`-`0x03` | `FREELIST` | Heap free list | do not touch |
| `0x04` | `HEAPSTART` | Heap start page | do not touch |
| `0x05` | `HEAPSIZE` | Heap size in pages | do not touch |
| `0x06`-`0x07` | Serial buffer write / read index | | do not touch |
| `0x08`-`0x09` | I2C buffer write / read index | | do not touch |
| `0x0A`-`0x0C` | `OutB`, `InB`, `LastAck` | I2C bit-bang state | do not touch |
| `0x0D` | `TEMP` | Very short-lived scratch | scratch |
| `0x0E`-`0x0F` | `STR2` | DEBUG builds only | - |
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
| `0x2A`-`0x2F` | | Unused | |
| `0x30`-`0x41` | `M0`-`M17` | Shared BIOS scratch (heap, time, Long, Float, debug) | changed by calls |
| `0x42`-`0x52` | `FS0`-`FS16` | File system state | do not touch |
| `0x53`-`0x58` | `FSOURCEADDRESS`, `FDESTINATIONADDRESS`, `FLENGTH` | File system parameters | do not touch |
| `0x59`-`0xEB` | | **Free for applets** | yours |
| `0xEC`-`0xFF` | | ACIA / VIA registers (`ZEROPAGE_IO` builds only; otherwise free) | hardware |

### Hardware registers (`ZEROPAGE_IO`)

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

`MECB6502_IO` builds place the hardware at `0xF000`-`0xF0FF` instead:
6840 PTM `0xF000`, 6850 ACIA `0xF008`, 6821 PIA `0xF010`.

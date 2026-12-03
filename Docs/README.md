# Hopper 6502 BIOS Documentation

The Hopper 6502 BIOS is a small ROM operating system for the [Hopper 6502 SBC](Hardware.md).
It provides a command shell, a heap, an EEPROM file system, serial console I/O,
a millisecond timer, GPIO, 32-bit integer maths and IEEE 754 floats.
User programs ("applets") are loaded into RAM at `0x0B00` and call back into the
BIOS through a single system-call vector.

| Document | Contents |
|----------|----------|
| [Hardware.md](Hardware.md) | The Hopper 6502 SBC: chips, clocks, address map, serial settings, GPIO |
| [API.md](API.md) | Calling convention and every system call, with inputs, outputs and behaviour |
| [MemoryMap.md](MemoryMap.md) | RAM layout, buffers and the zero page allocation |
| [Errors.md](Errors.md) | Error codes left in `ZP.LastError` |
| [Assembler.md](Assembler.md) | Hopper 6502 Assembly language and toolchain |
| [Shell.md](Shell.md) | Built-in shell commands and how programs are launched |
| [BIOS.md](BIOS.md) | How the BIOS is built: structure, interrupts, heap, serial, tests |
| [FileSystem.md](FileSystem.md) | The EEPROM file system format |
| [IDE.md](IDE.md) | The Hopper 6502 IDE: editing, building, running on the emulated board, debugging |
| [Emulator.md](Emulator.md) | The IDE's emulator of the board: fidelity and the `HopperSbc` API |
| [Infographics/](Infographics/README.md) | One-page quick-reference sheets: the IDE, the applets, the board, the BIOS, Hopper Assembly, memory, the 65C02 |

## Building

The source is in `BIOS/` (program `BIOS/BIOS.asm`). It assembles with this repository's
assembler into an 8K ROM image for `0xE000` that runs on any 65C02 and includes every
system call. The symbols it sets:

| Symbol | Meaning |
|--------|---------|
| `CPU_65C02` | Plain 65C02 instruction set (no Rockwell `RMB`/`SMB`/`BBR`/`BBS`) |
| `ROM_8K` | ROM from `0xE000` |
| `HOPPER_BIOS` | The reset code seeds the system call vector |
| `HASEEPROM` | I2C serial EEPROM file system (24AA512) |
| `CFILES` | C-style `fopen`/`fgetc`/... system calls |
| `HASFLOAT` | IEEE 754 single precision system calls (about 1100 bytes) |

The assembler predefines the board's symbols: `CPU_8MHZ`, `W65C22_VIA` and `ACIA_6850` for the
Hopper 6502 SBC v1; `CPU_14MHZ` (`CPU_8MHZ` at the bring-up clock), `W65C22_VIA` and `UART_16C550`
for v2. I/O is in zero page on every board, so there is no symbol for it. System call IDs are fixed regardless of build: a call that is not compiled in
returns `ErrorID.InvalidSystemCall`.

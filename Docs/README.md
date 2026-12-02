# Hopper 6502 BIOS Documentation

The Hopper 6502 BIOS is a small ROM operating system for the [Hopper 6502 SBC](Hardware.md).
It provides a command shell, a heap, an EEPROM file system, serial console I/O,
a millisecond timer, GPIO, 32-bit integer maths and (optionally) IEEE 754 floats.
User programs ("applets") are loaded into RAM at `0x0B00` and call back into the
BIOS through a single system-call vector.

| Document | Contents |
|----------|----------|
| [Hardware.md](Hardware.md) | The Hopper 6502 SBC: chips, clocks, address map, serial settings, GPIO |
| [API.md](API.md) | Calling convention and every system call, with inputs, outputs and caveats |
| [MemoryMap.md](MemoryMap.md) | RAM layout, buffers and the zero page allocation |
| [Errors.md](Errors.md) | Error codes left in `ZP.LastError` |
| [Assembler.md](Assembler.md) | Hopper 6502 Assembly language and toolchain |
| [Shell.md](Shell.md) | Built-in shell commands and how programs are launched |
| [IDE.md](IDE.md) | The Hopper 6502 IDE: editing, building, running on the emulated board, debugging |
| [Emulator.md](Emulator.md) | The IDE's emulator of the board: fidelity and the `HopperSbc` API |

## Build variants

| Symbol | Meaning |
|--------|---------|
| `UNIVERSAL` | Runs on any 65C02 (no Rockwell `RMB`/`SMB`/`BBR`/`BBS`). 16K ROM. |
| `CPU_65C02S` | WDC 65C02S build; uses the Rockwell bit instructions. 8K ROM. |
| `ZEROPAGE_IO` | ACIA and VIA mapped into zero page (`0xEC`-`0xFF`) - Hopper 6502 SBC. |
| `HASEEPROM` | I2C serial EEPROM file system (24AA512). |
| `CFILES` | C-style `fopen`/`fgetc`/... system calls. |
| `HASFLOAT` | IEEE 754 single precision system calls (about 1250 bytes). |
| `DEBUG` | Debug helpers; forces a 32K ROM. |

System call IDs are fixed regardless of build: a call that is not compiled in
returns `ErrorID.InvalidSystemCall`.

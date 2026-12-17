# Hopper 6502 BIOS Documentation

The Hopper 6502 BIOS is a small ROM operating system for the [Hopper 6502 SBC](Hardware.md).
It provides a command shell, a heap, a CompactFlash file system, serial console I/O,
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
| [FileSystem.md](FileSystem.md) | The file system format |
| [IDE.md](IDE.md) | The Hopper 6502 IDE: editing, building, running on the emulated board, debugging |
| [BoardPage.md](BoardPage.md) | The board page: the emulated board in the browser, beside the infosheets |
| [Hopper.md](Hopper.md) | Hopper on the board (specified, not built): the language subset, the VM, the compilers, the stages |
| [HopperSpeedReview.md](HopperSpeedReview.md) | A review of Hopper code-generation and VM execution speed, with ranked optimisation opportunities |
| [Emulator.md](Emulator.md) | The IDE's emulator of the board: fidelity and the `HopperSbcV2` / `HopperSbcV3` API |
| [Infographics/](Infographics/README.md) | One-page quick-reference sheets: the IDE, the applets, the board, the BIOS, Hopper Assembly, memory, the 65C02 |

## Building

The source is in `BIOS/` (program `BIOS/BIOS.asm`). It assembles with this repository's
assembler into an 8K ROM image for `0xE000` that runs on a 65C02S (WDC W65C02S or Rockwell R65C02) and includes every
system call. The symbols it sets:

| Symbol | Meaning |
|--------|---------|
| `CPU_65C02S` | 65C02 with the bit instructions `RMB`/`SMB`/`BBR`/`BBS` (never `WAI`/`STP`, which Rockwell parts lack) |
| `ROM_8K` | ROM from `0xE000` |
| `HOPPER_BIOS` | The reset code seeds the system call vector |

The BIOS is built for the Hopper 6502 SBC v2: the assembler predefines its symbols, `CPU_14MHZ`
(`CPU_8MHZ` at the bring-up clock), `W65C22_VIA` and `UART_16C550`. (The v3 board has its own copy in
`BIOS/V3/`, built with `CPU_6MHZ`, `W65C22_VIA`, `USB_FT245` and `HOPPER_V3`.) I/O is in zero page on every board, so
there is no symbol for it. Every feature is always built in: the file system, the C-style file calls and floats. An ID past the last call
returns `ErrorID.InvalidSystemCall`.

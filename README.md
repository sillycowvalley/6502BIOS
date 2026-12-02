# Hopper 6502 BIOS and IDE

The BIOS for the [Hopper 6502 SBC](Docs/Hardware.md) (a 65C02 board with a 6850 serial port, a
65C22 VIA and a 24AA512 EEPROM), its documentation, and a Windows IDE for writing, building and
debugging Hopper Assembly for it.

![The Hopper 6502 IDE debugging an applet](Docs/Images/ide-debugging.png)

## The IDE

- An editor for Hopper Assembly with colouring, tabs, Find and Replace, Go To Definition (F12)
  and breakpoints.
- The assembler built in: F7 builds, errors go to Messages, `.hex` and `.bin` are written beside
  the program.
- An emulator of the whole board running at its real 8 MHz (or flat out), with an 80 x 25 VT100
  console on its serial port. A BIOS applet is uploaded to the emulated BIOS with `HEX` and run by
  name; a ROM program (such as the BIOS) is put in ROM and reset.
- A debugger with Visual Studio's keys: F5, F9, F10, F11, Shift+F11, Ctrl+F10, registers, call
  stack, memory and zero page.

How to use it: [Docs/IDE.md](Docs/IDE.md). One-page quick-reference sheets: [Docs/Infographics](Docs/Infographics/README.md).

## Download

Windows builds are on the repository's **Releases** page: a zip to extract and run, with nothing
to install. A release is made when its notes, `Docs/ReleaseNotes/<version>.md` (such as
`v0.1.0-alpha.1.md`), reach main: `.github/workflows/release.yml` runs the tests, publishes the IDE
self-contained for 64-bit Windows, checks it starts, and creates the release and its tag with the
zip. A version with a suffix makes a pre-release. `.github/workflows/ci.yml` runs all the tests on
every push and pull request.

## Building and running

1. Open `Hopper6502.sln` in Visual Studio 2022 (with the .NET 8 SDK).
2. In Solution Explorer, right-click **Hopper6502** (under `src`) and choose **Set as Startup Project**.
3. Press F5.

The tests run headless in Test Explorer (**Test → Run All Tests**).

## What is here

| Folder | Contents |
|--------|----------|
| `src/Hopper6502` | The IDE (Avalonia, Windows 7 look) |
| `src/Hopper6502.Asm` | The Hopper Assembly assembler |
| `src/Hopper6502.Emu` | The emulator: 65C02, 6850 ACIA, 65C22 VIA, I2C EEPROM, the board |
| `tests/` | xUnit tests for each project; `tests/TestData` holds the BIOS and applet sources |
| `Docs/` | The [BIOS](Docs/README.md): API, memory map, shell, hardware, and the [assembler language](Docs/Assembler.md) |
| `art/` | The icon, as hand-written SVG: `hopper-icon.svg` (large sizes), `hopper-small.svg` (24-48 px), `hopper-16.svg` (hand-placed 16 x 16); the app's `hopper.ico` and `hopper.png` are in `src/Hopper6502/Assets` |

## Licence

MIT. See [LICENSE](LICENSE). Some files are others' work under their own terms:

- `tests/TestData/` holds frozen copies of the original Hopper BIOS and applets from
  [sillycowvalley/Hopper](https://github.com/sillycowvalley/Hopper), for testing only.
  Its `Kernel/Devices/I2C.asm` is based on work by Anders Nielsen, licensed
  [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/legalcode). The new BIOS in
  `BIOS/` does not use it.

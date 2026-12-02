# Hopper 6502 IDE: working rules

A C# / .NET 8 development environment for the Hopper 6502 SBC (65C02, see `Docs/Hardware.md`):
an editor for Hopper Assembly, an assembler, and a built-in emulator of the board with a
serial console. It follows the design of the maintainer's Wren IDE (github.com/sillycowvalley/wren).

## Working with the maintainer
- Everything that lands in the repository is C# (plus Hopper Assembly `.asm`). No Python,
  no JavaScript, no leading underscore in any name.
- The maintainer works on Windows: Visual Studio, Test Explorer, GitHub Desktop. Steps written
  for him are GUI steps, never command lines.
- He reviews and merges into main. Work on a branch; never push to main.
- Decisions of substance are his: ask with AskUserQuestion, recommendation first.
- Documents state current truth and open issues, never a change log.
- Keep answers simple and direct.

## Layout
- `src/Hopper6502.Asm`: the Hopper Assembly assembler (UI-free). Entry point `Assembler.Assemble(path, options)`
  returns an `AssemblyResult` (memory image, messages, line map, methods, symbols, Intel HEX).
- `src/Hopper6502.Emu`: the emulator (UI-free): `Cpu65C02`, `Acia6850`, `Via65C22`, `I2cBus`,
  `Eeprom24AA512`, and `HopperSbc` (the whole board).
- `src/Hopper6502`: the Avalonia app. UI-free parts in `Core/` (settings, highlighting classifier,
  terminal model, build service, Go To Definition, applet upload, debug map and stepping, and
  `EmulatorSession`, the only class that touches `HopperSbc`); the window is `MainWindow` (split
  into `.Files.cs` and `.Debug.cs`). Usage is in `Docs/IDE.md`.
- `tests/Hopper6502.*.Tests`: one xUnit project per library, all headless. `Hopper6502.App.Tests`
  uses Avalonia.Headless with Skia, so its window tests also save screenshots (to
  `bin/.../screenshots`, or the folder in `HOPPER6502_SCREENSHOTS`).
- `tests/TestData`: the existing BIOS (`Kernel/`) and applet (`Applets/`) sources from the Hopper
  repository, for testing only. They stay under `tests/`.
- `Docs/`: the BIOS API, memory map, hardware, shell and assembler language (`Docs/Assembler.md`).

## Code rules
- Avalonia UI for the app, in Wren's Windows 7 look (Simple theme + a Win7 style sheet, Segoe UI 9 pt).
  Commands live in a standard menu bar with Visual Studio's keys (F7 build, F5 debug, Ctrl+F5 run,
  Shift+F5 stop, F9 breakpoint, F10/F11/Shift+F11 step), not toolbars.
- Each library is UI-free and has its own test project, so everything but the window can be tested headless.
- The assembler predefines the Hopper SBC board symbols (`AssemblerOptions.HopperSbcDefines`:
  CPU_8MHZ, ZEROPAGE_IO, W65C22_VIA, ACIA_6850), as the Hopper toolchain's Configuration.options does.

## Building in a cloud session
- `apt-get install -y dotnet-sdk-8.0` gives the .NET 8 SDK; Avalonia builds with it.
- `dotnet test` runs everything. Klaus Dormann's 6502/65C02 functional tests can be cloned
  (public GitHub) to /tmp for local checks, never committed; set `KLAUS_TESTS_DIR` to run them.

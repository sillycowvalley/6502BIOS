# Hopper 6502 IDE: working rules

A C# / .NET 8 development environment for the Hopper 6502 SBC (65C02, see `Docs/Hardware.md`):
an editor for Hopper Assembly, an assembler, and a built-in emulator of the board with a
serial console. It follows the design of the maintainer's Wren IDE (github.com/sillycowvalley/wren).

## Goal
Every applet in `Applets/` (EDIT, CC, VM, VASM, dot, and new ones) and every benchmark in
`Benchmarks/` builds in this IDE and
runs on its emulated Hopper 6502 SBC under the new BIOS. Applets may be modified where needed
(they are maintained here now); record why in the commit.

Once that works: optimise for size and speed. The new BIOS should fit an 8K ROM (0xE000-0xFFFF),
and applets should run faster. Speed is measured, not guessed: benchmarks in the integration tests
count emulated CPU cycles for real work (CC compiling a sample, VASM assembling, VM running, EDIT
loading and saving a file, DIR, HEX upload), and optimisations must show a cycle reduction there.

## Working with the maintainer
- Everything that lands in the repository is C# (plus Hopper Assembly `.asm`). No Python,
  no JavaScript, no leading underscore in any name.
- The maintainer works on Windows: Visual Studio, Test Explorer, GitHub Desktop. Steps written
  for him are GUI steps, never command lines.
- Work on a branch and open a pull request; never push to main directly. Merge the pull request
  as soon as Windows CI (`.github/workflows/ci.yml`) passes on it (the maintainer's standing
  instruction); if CI fails, fix the branch first.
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
- `BIOS/`: the new BIOS (Hopper Assembly, `BIOS/BIOS.asm`), for the v2 board only, described in
  `Docs/BIOS.md`. `BIOS/V3/` is the v3 board's copy (with its own `Interface/`), kept as it is
  until the v3 work starts. The v1 board runs the original BIOS (tests/TestData/Kernel).
- `tests/Hopper6502.*.Tests`: one xUnit project per library, all headless, plus
  `Hopper6502.Bios.Tests` (the new BIOS on the emulated v2 board, driven through its console;
  `V3/` runs `BIOS/V3` on the emulated v3 board) and
  `Hopper6502.Integration.Tests` (the original BIOS, built by our assembler, on the emulated v1 board).
  `Hopper6502.App.Tests` uses Avalonia.Headless with Skia, so its window tests also save
  screenshots (to `bin/.../screenshots`, or the folder in `HOPPER6502_SCREENSHOTS`).
- `Applets/`: the BIOS applets (EDIT, CC, VM, VASM, ...) and their `System/` wrapper units: the
  living copies, maintained here from now on. They build against `Interface/`.
- `Benchmarks/`: Michael's regular benchmarks (Sieve, Fibo, Mandelbrot, NRL, InterfaceAge) as BIOS
  applets, one file each, named so versions in other languages can sit beside them. Results and
  definitions in `Benchmarks/README.md`; tests in `tests/Hopper6502.Bios.Tests/V2/RegularBenchmarkTestsV2.cs`.
- `Interface/`: the binary contract between the BIOS and applets (system call IDs, zero page,
  memory map, limits). Both the BIOS and the applets use these files; change them only with care.
- `tests/TestData`: frozen copies of the original Hopper BIOS (`Kernel/`) and applets, for testing
  only. They stay under `tests/` and are not edited (the integration tests' own applets are in
  `tests/TestData/Applets/Hello`).
- `Docs/`: the BIOS API, memory map, hardware, shell, assembler language (`Docs/Assembler.md`) and
  emulator API (`Docs/Emulator.md`).

## Code rules
- Avalonia UI for the app, in Wren's Windows 7 look (Simple theme + a Win7 style sheet, Segoe UI 9 pt).
  Commands live in a standard menu bar with Visual Studio's keys (F7 build, F5 debug, Ctrl+F5 run,
  Shift+F5 stop, F9 breakpoint, F10/F11/Shift+F11 step), not toolbars.
- Each library is UI-free and has its own test project, so everything but the window can be tested headless.
- The assembler predefines the board's symbols (`AssemblerOptions.HopperSbcDefinesFor`): v2
  CPU_14MHZ (CPU_8MHZ at 8 MHz), W65C22_VIA, UART_16C550 (the BIOS's board); v1 CPU_8MHZ,
  W65C22_VIA, ACIA_6850 (the original BIOS); v3 CPU_6MHZ, W65C22_VIA, USB_FT245, HOPPER_V3.
  I/O is always in zero page (no ZEROPAGE_IO); only the frozen copies in tests/TestData still test
  ZEROPAGE_IO, and the assembler predefines it for files there.

## Building in a cloud session
- `apt-get install -y dotnet-sdk-8.0` gives the .NET 8 SDK; Avalonia builds with it.
- `dotnet test` runs everything. Klaus Dormann's 6502/65C02 functional tests can be cloned
  (public GitHub) to /tmp for local checks, never committed; set `KLAUS_TESTS_DIR` to run them.

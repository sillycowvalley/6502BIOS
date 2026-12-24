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
and applets should run faster. Speed is measured, not guessed: benchmarks in the BIOS tests
count emulated CPU cycles for real work (CC compiling a sample, VASM assembling, VM running, EDIT
loading and saving a file, ls, hex upload), and optimisations must show a cycle reduction there.

## Working with the maintainer
- Everything that lands in the repository is C# (plus Hopper Assembly `.asm`). No Python,
  no JavaScript, no leading underscore in any name.
- The maintainer works on Windows: Visual Studio, Test Explorer, GitHub Desktop. Steps written
  for him are GUI steps, never command lines.
- Work on a branch and open a pull request; never push to main directly. Merge the pull request
  as soon as CI (`.github/workflows/ci.yml`, Linux) passes on it (the maintainer's standing
  instruction); if CI fails, fix the branch first.
- Decisions of substance are his: ask with AskUserQuestion, recommendation first.
- Documents state current truth and open issues, never a change log.
- Keep answers simple and direct.

## Layout
- `src/Hopper6502.Asm`: the Hopper Assembly assembler (UI-free). Entry point `Assembler.Assemble(path, options)`
  returns an `AssemblyResult` (memory image, messages, line map, methods, symbols, Intel HEX).
- `src/Hopper6502.Emu`: the emulator (UI-free): `Cpu65C02`, `Via65C22`, `I2cBus`, `Uart16C550`,
  `CompactFlash`, `Sst39Flash`, `Ft245Fifo`, and the whole boards `HopperSbcV2` and `HopperSbcV3`.
- `src/Hopper6502.Ui`: the IDE's screens (Avalonia) and `Core/`, its UI-free parts (settings,
  highlighting classifier, terminal model, build service, Go To Definition, applet upload, debug
  map and stepping, and `EmulatorSession`, the only class that touches the board). The main
  screen is `MainView` (split into `.Files.cs` and `.Debug.cs`); the other windows and the
  dialogs are `HostedView`s. Everything that differs between Windows and the browser (files,
  settings, file dialogs, windows, the COM port, Exit) goes through `IHopperPlatform`
  (`Platform.cs`); files through `HostFiles.Current` (`IFileStore`), never System.IO directly.
  `EmulatorSession` runs on its own thread (Windows) or from the view's timer (`Advance`).
- `src/Hopper6502`: the Windows app: `MainWindow` hosting `MainView`, `DesktopPlatform`
  (the disk, Windows' dialogs, real windows, `ComPortLink`). Usage is in `Docs/IDE.md`.
- `src/Hopper6502.Browser`: the IDE in the browser (net10.0-browser, Avalonia.Browser; its own
  solution `Hopper6502.Browser.sln`), published to GitHub Pages by `.github/workflows/web.yml`:
  `BrowserPlatform`, `BrowserFileStore` (BIOS/, Interface/, Applets/, Benchmarks/, Docs/ embedded
  read only; the user's files in local storage; /.hopper, the card and flash images, in IndexedDB
  through `ImageStore`, packed by `ImagePacking`), overlay windows and file dialogs. The only
  JavaScript: `wwwroot/main.js` (starts .NET), `wwwroot/cardstore.js` (IndexedDB),
  `wwwroot/serial.js` (Web Serial, behind `WebSerialLink`, the browser's `ISerialLink`) and
  `wwwroot/page.js` (leaves the browser its own keys, decided by `BrowserKeys`; keeps the
  `RecorderConsole` marker over the console, `ConsoleMarker`).
  Published at the site's `ide/`, and again at `Hopper/`, where it starts in Hopper mode
  (`IHopperPlatform.StartsInHopperMode`; View → Hopper Mode, `MainView.ApplyMode`).
- `src/Hopper6502.Board.Browser`: the board page (`Docs/BoardPage.md`), at the site's root: the
  emulated v2 board booted with `/bin` and `/usr` filled, beside the infosheets; Refresh and Pave
  over. Its card is `BoardRelease` (Core), written at build time by `src/Hopper6502.BoardImage`.
- `BIOS/`: the BIOS (Hopper Assembly, `BIOS/BIOS.asm`), for the v2 board (the default), described
  in `Docs/BIOS.md`. `BIOS/V3/` is the archived 3.3 V board's copy (with its own
  `Interface/`), kept as it is.
- `Boards/`: the boards: v2 (built) and v3 (a plan: v2 with five Reggie-16 card slots). `Archive/`: retired work, not
  to be designed from; the 3.3 V board never built (`Archive/HopperSBC_3V3`), which the code still calls v3.
- `tests/Hopper6502.*.Tests`: one xUnit project per library, all headless, plus
  `Hopper6502.Bios.Tests` (the BIOS on the emulated board, driven through its console: the top
  level runs `BIOS/` on the v2 board, `V3/` runs `BIOS/V3` on the v3 board) and
  `Hopper6502.Integration.Tests` (the v2 bring-up ROMs in `Boards/HopperSBCv2/BringUp` and the
  CompactFlash test ROM on the v2 board).
  `Hopper6502.App.Tests` uses Avalonia.Headless with Skia, so its window tests also save
  screenshots (to `bin/.../screenshots`, or the folder in `HOPPER6502_SCREENSHOTS`).
- `Applets/`: the BIOS applets (EDIT, CC, VM, VASM, pas the Pascal compiler, ...) and their `System/` wrapper units: the
  living copies, maintained here from now on. They build against `Interface/`. `Applets/Hopper` is the Hopper root:
  the library in `Source/System/*.hs`, compiled by `src/Hopper6502.Hopper`'s `HopperCompiler` (`Docs/Hopper.md`);
  Hopper's own VM in `VM/` (`hvm` and `hvmf`, and `hvmd`, hvmf with the debugger's stub `Stub.asm`, which the IDE's `HopperRemote` drives; `.hsa` bytecode source is assembled by the IDE's `Hasm.cs`). Hopper
  is built and debugged in the IDE only: the board has no Hopper compiler or debugger. The VM sits beside the
  board's other VM in `Applets/VM` (`vm`, `vasm`, `.vma`), which stays as it is.
- `Benchmarks/`: the maintainer's regular benchmarks (Sieve, Fibo, Mandelbrot, NRL, Crunch for Interface Age) as BIOS
  applets, one file each, named so versions in other languages can sit beside them. Results and
  definitions in `Benchmarks/README.md`; tests in `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs`.
- `Interface/`: the binary contract between the BIOS and applets (system call IDs, zero page,
  memory map, limits). Both the BIOS and the applets use these files; change them only with care.
- `tests/TestData`: test inputs only: `Applets/Hello` (a small test applet), `BoardV2` (the v2
  CompactFlash test ROM, `CfTest.asm`) and `CMath` (the C runtime's divide as it was, the reference
  `CMathDivideTests` compares CMath with).
- `Docs/`: the BIOS API, memory map, hardware, shell, assembler language (`Docs/Assembler.md`) and
  emulator API (`Docs/Emulator.md`).
- `Docs/Man/man1/`: the manual's pages, one per program in `/bin` and `sh.1` for the shell's own
  commands, in the `-man` macros `man` formats (`Applets/Commands/man.asm`). Install /usr puts them
  in `/usr/man/man1`.

## Code rules
- A man page is part of its program: a change to what a command takes, prints or refuses changes
  its page (`Docs/Man/man1/name.1`) in the same branch, and a new program in `/bin` gets a page.
  `ManualPagesTests` checks that every program has one and that each SYNOPSIS reads as the
  program's `usage:` message.
- Avalonia UI for the app, in Wren's Windows 7 look (Simple theme + a Win7 style sheet, Segoe UI 9 pt).
  Commands live in a standard menu bar with Visual Studio's keys (F7 build, F5 debug, Ctrl+F5 run,
  Shift+F5 stop, F9 breakpoint, F10/F11/Shift+F11 step), not toolbars.
- Each library is UI-free and has its own test project, so everything but the window can be tested headless.
- The assembler predefines the board's symbols (`AssemblerOptions.HopperSbcDefinesFor`): v2
  CPU_14MHZ (the 14.7456 MHz can; CPU_10MHZ at 10 MHz, CPU_8MHZ at 8 MHz), W65C22_VIA, UART_16C550 (the default); v3 CPU_6MHZ, W65C22_VIA,
  USB_FT245, HOPPER_V3. I/O is always in zero page.

## Building in a cloud session
- `apt-get install -y dotnet-sdk-8.0` gives the .NET 8 SDK; Avalonia builds with it.
- `apt-get install -y dotnet-sdk-10.0`, then `dotnet workload install wasm-tools` (in a folder
  whose global.json names SDK 10.0.x), builds `Hopper6502.Browser.sln`; Playwright's Chromium
  can load the published `wwwroot` from any static web server. Never commit a global.json: CI
  builds with .NET 8 only.
- `dotnet test` runs everything. Klaus Dormann's 6502/65C02 functional tests can be cloned
  (public GitHub) to /tmp for local checks, never committed; set `KLAUS_TESTS_DIR` to run them.

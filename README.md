# Hopper 6502 BIOS and IDE

The BIOS for the [Hopper 6502 SBC](Docs/Hardware.md) (a 65C02 board with a 16550 serial port, a
65C22 VIA and a CompactFlash card), its documentation, and an IDE for writing, building and
debugging Hopper Assembly for it, on Windows or in the browser at
**https://sillycowvalley.github.io/6502BIOS/ide/** (see [Hopper 6502 on the web](#hopper-6502-on-the-web)).
The board alone, booted with `/bin` and `/usr` filled, beside the infosheets:
**https://sillycowvalley.github.io/6502BIOS/** ([Docs/BoardPage.md](Docs/BoardPage.md)).

![The Hopper 6502 IDE debugging an applet](Docs/Images/ide-debugging.png)

## The IDE

- An editor for Hopper Assembly with colouring, tabs, Find and Replace, Go To Definition (F12)
  and breakpoints.
- The assembler built in: F7 builds, errors go to Messages, `.hex` and `.bin` are written beside
  the program.
- An emulator of the whole board running at its real 14.7456 MHz (or flat out), with an 80 x 25 VT100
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
zip. A version with a suffix makes a pre-release. `.github/workflows/ci.yml` runs all the tests on Linux
for pull requests to main and pushes to main.

## Hopper 6502 on the web

The same IDE, menus and dialogs as on Windows, in the browser (Avalonia drawn by WebAssembly),
at https://sillycowvalley.github.io/6502BIOS/ide/. Nothing to install, no account. (The site's
root, https://sillycowvalley.github.io/6502BIOS/, is the board page: [Docs/BoardPage.md](Docs/BoardPage.md).)

- `BIOS/`, `Interface/`, `Applets/`, `Benchmarks/` and `Docs/` are built in, read only: open
  them with File → Open, build and run them. Your own files go in `/Projects` (or folders you
  make) and are kept in this browser; save a built-in file under another name to change it.
  Building a built-in program writes its `.hex` (and `.bin`, `.lst` if ticked) in `/Projects`.
- **File → Open from This Computer…** takes `.asm` files, or a zip of them; **Download This
  File…** and **Download All My Files (zip)…** save to the computer. Clearing the browser's site
  data clears your files, so download a zip to keep them.
- The emulated CompactFlash card (and the v3 flash) is kept in the browser's IndexedDB between
  visits, packed to the sectors in use: a new card gets `/bin` filled when an applet runs, as on
  Windows, and what you put on it is there next time. It is kept when the board stops and every
  few seconds while it runs. Tools → Erase CompactFlash Card starts it again.
- **Tools → Real Board Console** reaches the real board over its USB serial port through Web
  Serial, in Chrome or Edge (Firefox and Safari have none, so the menu item is not there):
  Connect, and the browser asks which port. Close the Windows app first if it has the port.
  The same buttons as on Windows: send and receive files, send programs, Install /bin, flash the
  BIOS. No Exit (the browser closes the tab).
- The other windows (Board Files, Profile, Quick Reference, the dialogs) are panels over the
  page. Help's documents open on GitHub in a new tab.
- Text is in Selawik and code in Cascadia Mono, Microsoft's open fonts made to match Segoe UI
  and Consolas, which a browser cannot carry (`src/Hopper6502.Browser/Assets/Fonts`, with their
  licences).
- The emulator runs from the page's timer (a browser has one thread): about 12 MHz flat out in
  headless Chromium on a 4-core cloud machine, a little under the board's 14.7456 MHz; a PC with a
  graphics card draws the page faster and leaves the emulator more time.
- JavaScript: `src/Hopper6502.Browser/wwwroot/main.js` starts .NET and asks before a tab with
  unsaved edits closes, `cardstore.js` reads and writes IndexedDB for the card, and `serial.js`
  passes the real board's bytes through Web Serial, as only JavaScript can. Everything else is C#.

`.github/workflows/web.yml` runs the tests and publishes it to GitHub Pages whenever main
changes what it is built from. It is a separate solution, `Hopper6502.Browser.sln`, as it needs
the .NET 10 SDK.

**Once only, on github.com**: the repository's **Settings → Pages → Build and deployment →
Source: GitHub Actions**.

**To run it in Visual Studio**: open `Hopper6502.Browser.sln` in Visual Studio 2026 (with the
.NET 10 SDK and, from the Visual Studio Installer's **Individual components**, ".NET WebAssembly
build tools"). **Hopper6502.Browser** is the startup project; press F5 and Visual Studio opens
it in the browser.

## Building and running

1. Open `Hopper6502.sln` in Visual Studio 2022 (with the .NET 8 SDK).
2. In Solution Explorer, right-click **Hopper6502** (under `src`) and choose **Set as Startup Project**.
3. Press F5.

The tests run headless in Test Explorer (**Test → Run All Tests**).

## What is here

| Folder | Contents |
|--------|----------|
| `src/Hopper6502` | The IDE on Windows: its window, Windows' file dialogs, the COM port |
| `src/Hopper6502.Browser` | The IDE in the browser (WebAssembly; its own solution, `Hopper6502.Browser.sln`) |
| `src/Hopper6502.Ui` | The IDE's screens (Avalonia, Windows 7 look) and their UI-free core; what differs by platform is behind `IHopperPlatform` |
| `src/Hopper6502.Asm` | The Hopper Assembly assembler |
| `src/Hopper6502.Emu` | The emulator: 65C02, 65C22 VIA, 16550 UART, CompactFlash, the v2 and v3 boards |
| `tests/` | xUnit tests for each project; `tests/TestData` holds a test applet and the v2 CompactFlash test ROM |
| `BIOS/`, `Applets/`, `Interface/` | The BIOS, the applets, and the contract between them |
| `Docs/` | The [BIOS](Docs/README.md): API, memory map, shell, hardware, and the [assembler language](Docs/Assembler.md) |
| `art/` | The icon, as hand-written SVG: `hopper-icon.svg` (large sizes), `hopper-small.svg` (24-48 px), `hopper-16.svg` (hand-placed 16 x 16); the app's `hopper.ico` and `hopper.png` are in `src/Hopper6502.Ui/Assets` |

## Licence

MIT. See [LICENSE](LICENSE), with these exceptions, which keep their authors' licences:

| Files | Author | Licence |
|---|---|---|
| `Applets/GIBL/` (every build: `gibl.asm`, `giblc.c`, `giblp*`, `giblv.vma`, its samples, examples and manual) and `Applets/Hopper/Samples/GIBL/` (`gibl.hs`) | Gordon Henderson | GIBL's "Source Available" licence, [Applets/GIBL/LICENSE](Applets/GIBL/LICENSE): use, copy and modify for your own use; do not sell systems that contain it without a resell licence from him. It is not open source, and not MIT. Gordon has said he is happy for GIBL to be used in this project |
| `Applets/Pascal/P4/` | Pascal-P4's authors | Public domain, [Applets/Pascal/P4/LICENSE](Applets/Pascal/P4/LICENSE) |
| The fonts in `src/Hopper6502.Browser/Assets/Fonts/` and `src/Hopper6502.Ui/Fonts/` | Their authors | SIL Open Font License 1.1, beside each font |

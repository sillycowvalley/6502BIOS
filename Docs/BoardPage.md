# The board page

**https://sillycowvalley.github.io/6502BIOS/** is the Hopper 6502 SBC v2 in the browser: the
board alone, no editor. The IDE in the browser is at **https://sillycowvalley.github.io/6502BIOS/ide/**.

![The board page](Images/board-page.png)

Three columns, as the Reggie-16 page:

| Part | What it is |
|------|------------|
| Left | The contents: the infosheets (`Docs/Infographics`) in groups (Hopper 6502 SBC, Build your own board, BIOS, Programming, Benchmarks, Documentation), and under Hopper 6502 SBC a tile with a photo of the board (from the first video's thumbnail) that opens the Hopper 6502 playlist on YouTube. The last group, Documentation, opens documents as pages of their own, each in a new tab (↗; below): cc, the C language, asm, the BIOS system calls and the shell. Everything else the page offers is served from the page's own site: the repository is private. |
| Middle | The chosen sheet, fitted to the pane's width. The wheel or a pinch zooms about the pointer, a drag moves it, a double-click or **Fit** fits it again. The icon at the top right opens the sheet full size in a tab of its own. |
| Right | The machine: **Pause** / **Reset**, **16 MHz** / **Flat out**, the drive's **Refresh** and **Pave over**, the console (80 × 30), and the monitor: the speed against a 16 MHz board, the share of the time the emulator runs, clocks, machine time, card writes, free drive space, and the CPU's registers and flags. |
| Boot | The board boots the BIOS (`BIOS/BIOS.asm`) to the `/ $` prompt as the page loads, at 16 MHz with the 16 MHz BIOS (`BoardRelease.ClockHz`): the web emulator's speed of record. That is past the W65C02S's 14 MHz rating; the board is built with a 14.7456 MHz can. |
| Recorder | An empty, see-through element with the id `RecorderConsole` (role img, labelled `RecorderConsole` too) sits over the console and moves with it (`ConsoleMarker`, `wwwroot/page.js`): TTLSim's video Recorder zooms to it, as to the Windows IDE's console. It takes no clicks or keys. |
| Keys | As the IDE's console: Ctrl+C breaks, arrows, Home/End, PgUp/PgDn, Ins/Del, Esc, Tab, F1-F3, Ctrl+letters; Ctrl+Shift+C copies, Ctrl+Shift+V pastes. The browser keeps its own keys: F4-F12 (F5 reloads, F11 full screen, F12 the developer tools), Ctrl+Shift+R, Ctrl+T, Ctrl+W, Ctrl+N, Ctrl+Tab, Ctrl+Shift+I/J, Ctrl with plus, minus or 0, Alt+Left/Right; while the console does not have the focus, every key is the browser's. Ctrl+R and Ctrl+L go to the board while the console has the focus (EDIT's page up and find again), to the browser while it has not. EDIT's Ctrl+T, Ctrl+W and Ctrl+N do not reach the board here (Chrome never gives a page those). `BrowserKeys` (Core) decides, `wwwroot/page.js` (shared with the IDE in the browser) keeps those keys from Avalonia, which would otherwise keep every key. |
| Mouse | A right-click anywhere on the page copies the selection in the console that shows (the emulated board's, or yours while it shows) and clears it, or pastes into that console when nothing is selected, and gives that console the keys. Over the console, Shift+right-click opens its menu (Copy, Paste, Clear); a program that has the mouse gets the click. Reading the clipboard is the browser's to allow: when it refuses, the status line under the console says to allow Clipboard in the site's settings (the icon left of the address). `BoardConsoles` and `ConsolePaste` (Core); tests in `ConsolePasteTests`. |

## Build your own board

Everything needed to make a v2 board and bring it up, served with the page (`files/`), so the
BIOS and the card always match the ones the page runs.

The section is a tree: its root, **Kitchen sink**, downloads everything in one zip (with a
README); the branches under it, indented, are what it holds, one at a time; the arrow folds them.
A download saves the file (a link with the download attribute, `wwwroot/download.js`); it never
opens a tab.

| Entry | What it is | From |
|-------|------------|------|
| Kitchen sink (zip) | All of the below in one zip, with a README | built |
| Bring-up guide | The bring-up infosheet, shown in the middle | `Boards/HopperSBCv2/Infographics` |
| Parts list (PDF) | The bill of materials on one A4 page: every part, with quantities, sockets, headers and what goes off the board | `Boards/HopperSBCv2/HopperSBCv2_BOM.pdf`, printed from its HTML beside it |
| Schematic (PDF) | The schematic | `Boards/HopperSBCv2/HopperSBCv2.pdf` |
| Gerbers (zip) | The board's Gerber and drill files, to order the PCB | `Boards/HopperSBCv2/HopperSBCv2.zip` |
| Decoder GAL, Wait state GAL | An infosheet for each GAL, shown in the middle: its schematic, how it works, what is neat about it | `Boards/HopperSBCv2/Infographics` |
| GAL files (zip) | Both GALs' `.jed` files (and their `.PLD` sources), for bring-up stage 3 | `Boards/HopperSBCv2/GAL` |
| Bring-up ROMs (zip) | Blink, BlinkStack, Echo and the rest, for stages 4-6 | `Boards/HopperSBCv2/BringUp` |
| BIOS, 14.7456 MHz / 16 MHz / 10 MHz / 8 MHz (.bin) | The BIOS ROM, 8K for 0xE000, for the 14.7456 MHz can, a 16 MHz can (past the CPU's 14 MHz rating), a 10 MHz can (slower parts) and the 8 MHz bring-up can | built from `BIOS/BIOS.asm` |
| EasyEDA source | `HopperSBCv2.epro2`, to change the board | `Boards/HopperSBCv2` |

## Your own board

**Connect**, at the top right, reaches a real v2 board over its USB serial port, in Chrome or
Edge (Web Serial; other browsers show "Connect a board: Chrome or Edge" there instead). The
browser asks which port; the console becomes your board's (its text, your keys), with a fresh
prompt. Everything round the console follows the machine it shows:

| | Emulated board | Your board |
|---|---|---|
| Console's frame | blue | pale orange |
| Top row | Pause, Reset, 16 MHz, Flat out | (hidden) |
| Row above the console | Drive: Refresh, Pave over (and the newer-release notice) | Your board's card: **Install /bin**, **Install /usr** |
| Under the console | the drive's status line, then the monitor | the transfer panel: what is installing, then the outcome |

Both views are the same size (each row keeps its place, shown or not), so the console stays put
when you switch. While connected, **Emulated board | Your board** beside **Disconnect** (top right) switches
between the two; the emulated board keeps running behind. **Disconnect** (or the port failing)
brings the emulated board back. While an install types for your board, your keys are held.

Install /bin, then Install /usr, fill the card from this release: the same transfer as the IDE's
Real Board Console (`ReceiveInstall`: `receive` first as Intel HEX, then every file packed
through it, one at a time, each after the board says `saved`; RTS/CTS), from the release card the
page carries (`ReleaseInstall`, no assembler needed). The board at its prompt, the card formatted
(bring-up stage 8; the bring-up guide's Fill the card is this). Files already on the card stay.
`ReleaseInstallTests` runs both installs against the emulated
board over its serial line and checks every file and flag against the release.

![Your own board, connected: the orange frame, the switch and Disconnect at the top, the Install row and the transfer panel](Images/board-page-real-board.png)

## The drive

| | |
|---|---|
| First visit | A fresh drive: `/bin` (every program in `Applets/Commands`, cc, cc2, asm, edit, int, vm, vasm, hvm, man, receive) and `/usr` (sources, unit images, man pages, benchmarks): the same files as the IDE's Install /bin and Install /usr. |
| Kept | In this browser (IndexedDB, database `hopper6502-board`), saved about a second after the board writes. Clearing the browser's site data clears it. A private window may keep nothing: files last until the page closes. |
| **Refresh** | Puts this release's `/bin` and `/usr` on the drive and restarts the board. Your own files stay. A release file you changed or deleted comes back as the release has it. |
| Newer release | Each release has a stamp: a short hash of its BIOS ROM and its card, so it changes only when what Refresh puts on a drive changes. The drive keeps the stamp of the release that last filled its `/bin` and `/usr` (first boot, Refresh, Pave over; IndexedDB, beside the card). When the page's stamp differs (the page is always the newest release), or the drive has none (kept before stamps), a line above the console says a newer release is out, with a **Refresh** button; Refresh or Pave over hides it. `ReleaseStamp` (Core); tests in `BoardReleaseTests`. |
| **Pave over** | After a confirm: wipes the drive back to a fresh one. Your own files are lost. |

## How it is built

| Piece | Where |
|-------|-------|
| The page | `src/Hopper6502.Board.Browser` (Avalonia.Browser, as the IDE in the browser), solution `Hopper6502.Browser.sln`. The console is the IDE's (`TerminalView`, `TerminalModel`); the sheet viewer is `SheetView`; the board is `EmulatorSession` on `HopperSbcV2`. |
| The release | `BoardRelease` (`src/Hopper6502.Ui/Core`): the BIOS ROM and the card, written straight into the image with `CardWriter`. `src/Hopper6502.BoardImage` writes them to `obj/release` when the page is built, with the files `Build your own board` offers; the page carries them inside it (the card packed, about 1.0 MB). |
| The card in the browser | `ImageStore` and `wwwroot/cardstore.js`, shared with the IDE in the browser. |
| The real board | `WebSerialLink` and `wwwroot/serial.js`, shared with the IDE in the browser. |
| Publishing | `.github/workflows/web.yml`: the board page at the site's root, the IDE in `ide/`. |
| Documents | `DocPage` (`src/Hopper6502.BoardImage`) turns a document's Markdown into a page of its own (plain HTML and CSS, light or dark as the reader's system, readable on a phone) in `docs/`, each time the page is built, so the page follows the document: `Applets/C/Docs/CC.md` is `docs/cc.html` (**https://sillycowvalley.github.io/6502BIOS/docs/cc.html**), `Applets/C/Docs/CProject.md` `docs/c.html`, `Docs/Asm.md` `docs/asm.html`, `Docs/API.md` `docs/api.html`, `Docs/Shell.md` `docs/shell.html`. A link to another of these goes to its page; any other link into the private repository becomes its text; links within the page and to other sites stay; raw HTML shows as text; the Open issues section is left out. `DocPageTests` (`tests/Hopper6502.App.Tests`) checks every heading, table and code block is there, every link works on the site, and the page is served and listed. To publish another document, add it to `DocPage.Pages`, to the page's `.csproj` and to `BoardView.Groups`. |
| Tests | `BoardReleaseTests` (`tests/Hopper6502.App.Tests`): the release card boots with `/bin` and `/usr`; Refresh keeps a visitor's file and puts the release back; Pave over leaves none of the visitor's files. |

To run it on a PC: in Visual Studio, open `Hopper6502.Browser.sln`, right-click
**Hopper6502.Board.Browser**, choose **Set as Startup Project** and press F5.

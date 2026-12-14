# The board page

**https://sillycowvalley.github.io/6502BIOS/** is the Hopper 6502 SBC v2 in the browser: the
board alone, no editor. The IDE in the browser is at **https://sillycowvalley.github.io/6502BIOS/ide/**.

![The board page](Images/board-page.png)

| Part | What it is |
|------|------------|
| Left | The infosheets (`Docs/Infographics`): pick one from the list. **Fit**, **−**, **+** or Ctrl+wheel zoom; **Open in a new tab** shows the sheet full size. |
| Right | The board's console, 80 × 25. The board boots the BIOS (`BIOS/BIOS.asm`) to the `/ $` prompt as the page loads. |
| Speed | 14 MHz, the real board's clock (shown bottom right), not flat out. |
| Keys | As the IDE's console: Ctrl+C breaks, arrows, Home/End, F1–F12, Ctrl+Shift+C copies, Ctrl+Shift+V pastes. |

## The drive

| | |
|---|---|
| First visit | A fresh drive: `/bin` (every program in `Applets/Commands`, cc, cc2, asm, edit, int, vm, vasm, man, receive) and `/usr` (sources, unit images, man pages, benchmarks): the same files as the IDE's Install /bin and Install /usr. |
| Kept | In this browser (IndexedDB, database `hopper6502-board`), saved about a second after the board writes. Clearing the browser's site data clears it. A private window may keep nothing: files last until the page closes. |
| **Refresh** | Puts this release's `/bin` and `/usr` on the drive and restarts the board. Your own files stay. A release file you changed or deleted comes back as the release has it. |
| **Pave over** | After a confirm: wipes the drive back to a fresh one. Your own files are lost. |

## How it is built

| Piece | Where |
|-------|-------|
| The page | `src/Hopper6502.Board.Browser` (Avalonia.Browser, as the IDE in the browser), solution `Hopper6502.Browser.sln`. The console is the IDE's (`TerminalView`, `TerminalModel`); the board is `EmulatorSession` on `HopperSbcV2`. |
| The release | `BoardRelease` (`src/Hopper6502.Ui/Core`): the BIOS ROM and the card, written straight into the image with `CardWriter`. `src/Hopper6502.BoardImage` writes them to `obj/release` when the page is built; the page carries them inside it (the card packed, about 480 KB). |
| The card in the browser | `ImageStore` and `wwwroot/cardstore.js`, shared with the IDE in the browser. |
| Publishing | `.github/workflows/web.yml`: the board page at the site's root, the IDE in `ide/`. |
| Tests | `BoardReleaseTests` (`tests/Hopper6502.App.Tests`): the release card boots with `/bin` and `/usr`; Refresh keeps a visitor's file and puts the release back; Pave over leaves none of the visitor's files. |

To run it on a PC: in Visual Studio, open `Hopper6502.Browser.sln`, right-click
**Hopper6502.Board.Browser**, choose **Set as Startup Project** and press F5.

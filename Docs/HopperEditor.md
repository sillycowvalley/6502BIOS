# he: the Hopper editor

`he` is the board's editor for Hopper source (`.hs`) and Hopper Assembly (`.asm`): `edit` with
the text in colour and the mouse. It is in `/bin` (Install /bin puts it there); its manual page
is `man he` ([he.1](Man/man1/he.1)). `edit` stays the plain editor for any text.

```
he [file [line]]
```

`turbo`'s E opens a `.asm` work file in `he` (any other in `edit`).

## Keys

The keys are `edit`'s (F1 shows them): the arrows, Home, End, PgUp and PgDn move; Ctrl+K B and
Ctrl+K K mark a block, Ctrl+C, Ctrl+X and Ctrl+V copy, cut and paste it; Ctrl+S saves, Ctrl+K D
saves and leaves, Ctrl+K Q leaves without saving; Ctrl+Q F finds and Ctrl+L finds again;
Ctrl+Z undoes.

## Colours

The language comes from the file's name: Hopper Assembly for a name ending `.asm`, Hopper for any
other (`.hs`, and a new text with no name yet). The pieces are those the compiler's lexer reads
(`src/Hopper6502.Hopper/Compiler/Lexer.cs`) and those the IDE's colouring of Hopper Assembly reads
(`src/Hopper6502.Ui/Core/AsmClassifier.cs`), in the eight colours a VT100 terminal has, as near to
the IDE's as they come:

| Piece | Colour |
|---|---|
| Keywords (Hopper: `if`, `while`, `program`, `uses`, `true`, ...; `.asm`: `unit`, `const`, `if`, `loop`, `switch`, ...) | bold blue |
| Types (Hopper: `byte`, `uint`, `string`, `bool`, `list`, `delegate`, `var`, ...; `.asm`: `byte`, `char`, `uint`, `int`, `word`, `string`, `bool`, `long`, `float`) | cyan |
| Strings and characters (`"..."`, `'x'`) | red |
| Numbers (`42`, `0x2A`, `0b101010`, `1.5`) | magenta |
| Comments (`// ...`, `/* ... */`, also over several lines) | green |
| Directives (`#define`, `#ifdef`, `#if`, `#else`, `#endif`, `#error`, `defined`) | grey (bold black) |
| `.asm`: the 65C02's mnemonics (upper case: `LDA`, `BBR3`, `STZ`, ...) | bold white |
| `.asm`: the flags an `if` tests (`Z`, `NZ`, `C`, `NC`, `MI`, `PL`, `V`, `NV`) | bold magenta |
| `.asm`: the registers (`A`, `X`, `Y`) | yellow (brown) |
| Everything else; in `.asm` a dotted name (`ZP.TOP0`, `Screen.Clear`) | white |

Each time the screen is drawn the lines above it are read again to know whether the top line
starts inside a `/* */` comment, so a long file costs a little more to draw near its end. A
nested `/* /* */ */` ends at its first `*/`.

## The mouse

- A click puts the cursor on the character under the mouse, or at the end of the line when the
  line is shorter; below the last line, on the last line.
- A drag from there marks the block (shown inverse); Ctrl+C, Ctrl+X and the Ctrl+K block keys
  work on it, and typing replaces it.
- The wheel scrolls three lines; the cursor stays on its line while that line is on screen.

`he` asks the terminal for the mouse as it starts (`ESC[?1002h`, clicks, the wheel and drags;
`ESC[?1006h`, the SGR encoding) and gives it back as it leaves (`ESC[?1002l ESC[?1006l`). It reads
the reports `ESC[<b;col;rowM` and `ESC[<b;col;rowm` as keys.

Terminals:

| Terminal | Mouse |
|---|---|
| The IDE's Console (emulator and Real Board Console, also in the browser) | yes (tested); Shift keeps the Console's own selection ([IDE.md](IDE.md#the-console)) |
| PuTTY, Tera Term | they report the mouse in the SGR encoding; not yet tried on a real board |
| Windows Terminal | it has no serial port of its own; not tried |
| A terminal with no SGR mouse | `he` works with the keys alone |

## How it is built

`he.asm` is a few lines: it defines `HOPPER_EDIT` and uses `edit`'s units (`Editor.asm`, which holds
`edit`'s methods, `view.asm`, `Keyboard.asm`, ...) and `Highlight.asm` (Hopper's words, the colours,
the mouse on and off). What only `he` has is under `#ifdef HOPPER_EDIT`: the line drawn in colour
and the wheel and click in `view.asm`, the mouse report in `Keyboard.asm`, the drag in `Editor.asm`.
`edit` is built without it and does what it did.

Sizes: `edit` 10,674 bytes, `he` 12,494 bytes (the word lists are 800 bytes of it), so the text
`he` can hold is about 1.8 KB less than `edit`'s. Its zero page: `0x59`-`0x5E` and `0xD8`-`0xDD`
(free in `edit`'s units).

Tests: `tests/Hopper6502.Bios.Tests/HopperEditorTests.cs` (the colours of Hopper and of Hopper
Assembly on the screen the console draws, a click, a drag and Ctrl+X, the wheel, and `edit` not asking for the mouse).

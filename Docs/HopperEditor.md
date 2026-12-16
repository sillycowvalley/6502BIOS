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
(`src/Hopper6502.Ui/Core/AsmClassifier.cs`), on a plain terminal in the eight colours a VT100 has, as
near to the IDE's as they come (the Reggie terminal shows the IDE's own: [The terminal](#the-terminal)):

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

## The terminal

As it starts, `he` asks the terminal what it is (DA, `ESC[c`) and waits up to 100 ms for the
answer.

- **The Reggie terminal** (the answer has 82: the IDE's consoles, TTLSim's Reggie Terminal;
  [IDE.md](IDE.md#the-reggie-terminal)): `he` turns its extensions on (`ESC[?82h`) and the
  pointer's moves (`ESC[?85h`, for drags). Keys come as `ESC[=n k` (Hopper's key values with
  Shift, Control and Alt), the mouse as `ESC[=n;x;y;u;d;s p`; the colours are the IDE's own
  (`0xRGB`), set once as 32 colour pairs (`ESC[=f;b;n m`, the block's on the IDE's selection
  colour `0x247`) and chosen with the byte `0x80 + n`.

  | Piece | Colour |
  |---|---|
  | Keywords, `.asm` keywords | `0x59D` |
  | Types | `0x4CB` |
  | Strings and characters | `0xC97` |
  | Numbers | `0xBCA` |
  | Comments | `0x695` |
  | Directives | `0x999` |
  | `.asm` mnemonics (and the status line) | `0x9DF` |
  | `.asm` flags | `0xC8C` |
  | `.asm` registers | `0xDB7` |
  | Everything else | `0xDDD` |

- **Any other terminal**: xterm's mouse reporting, `ESC[?1002h` (clicks, the wheel and drags)
  and `ESC[?1006h` (the SGR encoding, `ESC[<b;col;rowM` and `...m`), with the 8 ANSI colours of
  [Colours](#colours). PuTTY and Tera Term report the mouse this way (not yet tried on a real
  board); a terminal with neither works with the keys alone.

`he` turns all of it off as it leaves (`ESC[?85l ESC[?82l`, or `ESC[?1002l ESC[?1006l`).

## How it is built

`he.asm` is a few lines: it defines `HOPPER_EDIT` and uses `edit`'s units (`Editor.asm`, which holds
`edit`'s methods, `view.asm`, `Keyboard.asm`, ...) and `Highlight.asm` (Hopper's words, the colours,
the mouse on and off). What only `he` has is under `#ifdef HOPPER_EDIT`: the line drawn in colour
and the wheel and click in `view.asm`, the mouse report in `Keyboard.asm`, the drag in `Editor.asm`.
`edit` is built without it and does what it did.

Sizes: `edit` 10,674 bytes, `he` 13,220 bytes (the word lists are 800 bytes of it, the Reggie
terminal 700), so the text `he` can hold is about 2.5 KB less than `edit`'s. Its zero page:
`0x59`-`0x5F`, `0xCD`-`0xCF` and `0xD8`-`0xDD` (free in `edit`'s units). With `HOPPER_EDIT`,
`System/screen.asm` sends a colour pair in place of SGR while the Reggie terminal's extensions are on.

Tests: `tests/Hopper6502.Bios.Tests/HopperEditorTests.cs` (the colours of Hopper and of Hopper
Assembly on the screen the console draws, a click, a drag and Ctrl+X, the wheel, on a plain
terminal and on the Reggie terminal, and `edit` not asking for the mouse).

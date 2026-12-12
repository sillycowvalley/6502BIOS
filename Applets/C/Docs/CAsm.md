# cca: C to Hopper Assembly

`cca` (in `/bin`, source `Applets/C/CCA.asm`) compiles a C program in cc's language
([CProject.md](CProject.md)) to Hopper Assembly, and `asm` ([Asm.md](../../../Docs/Asm.md)) makes
the program:

```
/usr/src/c $ cca sieve
Compiling sieve.c
Wrote sieve.asm
/usr/src/c $ asm sieve.asm
/usr/src/c/sieve: 598 bytes
/usr/src/c $ sieve
```

When it has written the `.asm`, cca asks the BIOS to run `asm` on it next (the `Chain` system
call, [API.md](../../../Docs/API.md)): the shell shows the line as if typed and runs it, so one
command makes the program. It needs a BIOS that has `Chain` (burn the current `BIOS.bin`). If the line would be
over 63 characters (a long path), the shell says `filename too long` and you type the `asm` line
yourself.

It shares cc's front end (`Lexer`, `Parser`, `AST`); its code generator is `AsmGen.asm`, which
writes the text through `AsmOut.asm`. The `.asm` it writes can be read and changed. It needs the
C runtime in `/usr/include/c` (`cruntime.asm` and `czp.asm`): Install /usr puts it there
([IDE.md](../../../Docs/IDE.md#usr)). cca is 14 KB (cc is 18 KB).

It will replace cc's code generator once it does everything cc does (see open issues).

## Speed

| Benchmark | cc | cca | Assembly |
|---|---:|---:|---:|
| `sieve.c` | 10.81 s, 2,051 bytes | 1.50 s, 598 bytes | 0.76 s, 387 bytes |
| `mandel.c` | 16.52 s | 4.82 s | 4.16 s |

Figures and tests: [Benchmarks/README.md](../../../Benchmarks/README.md).

## What it writes

- A `program` that `uses "/usr/include/c/cruntime"`. Each C function `f` is a method `cf()`;
  `Hopper()` starts the runtime and calls `cmain()`. Its strings follow it as `const string sNNNN`.
- Types keep their width: `char` 8 bits (unsigned), `int` 16 bits (signed), `char*` 16 bits
  (unsigned), `long` 32 bits (signed). An operation works in the wider type of its operands
  (`char` with `char` gives `int`, except in comparisons).
- A value is worked on in `ZP.TOP`. A binary operation or comparison on two simple operands
  (variables and constants, not two frame variables) works on them where they are; one whose right
  side is simple uses it directly; otherwise the left value waits on the 6502 stack and comes back
  in `ZP.NEXT`. `variable = simple operand` copies it straight across, and `variable = a + b`
  (`- & |`, a zero page variable) puts the result straight into the variable when `b` is simple:
  `k += prime` is `LDA k, ADC prime, STA k`.
- `x = x + 1`, `x += 1` and `x++` are `INC` (`- 1`: `DEC`) on a zero page variable.
- A multiply by a constant power of 2 is shifts (`2 * e`: `ASL`, `ROL`).
- `p[i]` with `p` a zero page pointer and `i` a `char` variable or a constant 0..255 is
  `LDY i`, `LDA [p], Y` (and `STA [p], Y`); other indexes add into `ZP.TOP`.
- Constant expressions (`+ - * & |`, and `/ %` on 0..32767) are worked out when compiling:
  `malloc(size + 1)` loads 8191.
- Conditions become flags and `if` / `loop` blocks: `while` is `loop` with `if (not) { break; }`;
  `continue` in a `for` runs the `for`'s next expression first.
  Signed comparisons use `SBC` and the overflow flag.
- **Variables in zero page.** cca finds which functions call which. A function that is not
  recursive (cannot call itself, directly or through others) keeps its locals and parameters at
  fixed zero page addresses after the globals. Functions that can be active at the same time get
  addresses that do not overlap; others share. A caller stores the arguments there and calls.
- **Frames for the rest.** A recursive function (and a `main` with parameters, or one that would
  not fit below `0xE0`) keeps them in a frame: `[CRuntime.FP], Y`, locals first, then the
  arguments. It moves `FP` down by its locals' size (`CRuntime.Enter`) and back by its frame's
  size when it returns (`CRuntime.Leave`); a call puts its arguments below the caller's frame.
  Frames are in a 1 KB block of the heap, so recursion is not limited by the 6502 stack.
- Globals are in zero page from `0x70` (as wide as their type), then the functions' variables, up to
  `0xDF`.
- `const` numbers are written where they are used; a `const char*` is a `const string cname`.
- `printf` is taken apart when compiling: its text in strings, each conversion a runtime call.

## The runtime

`Applets/C/Runtime/CRuntime.asm` (`/usr/include/c/cruntime.asm` on the board): the frames,
loads and stores, 16-bit multiply (on the sizes; 8 x 8 bits when both are under 256, else the
smaller as the multiplier), divide and remainder (a one-byte remainder in A when the divisor is
under 256; 8 steps for a dividend under 256), 32-bit ones (by the BIOS), printf's conversions
(`%d %ld %u %x %X %s %c %%`, a width for `%x`), `putchar`, `getch`, `kbhit`, `millis`,
`seconds`, `delay`, `pinMode`, `digitalWrite`, `malloc`, `free`, the file functions (`fopen`,
`fclose`, `fgetc`, `fputc`, `fread`, `fwrite`: the BIOS's one `FILE*`, [API.md](../../../Docs/API.md#c-style-file-io))
and `main`'s arguments. Zero page: `0x5A-0x61`.

It uses no System or Interface unit: it makes the BIOS calls by their numbers, and its only other
unit is `CZP.asm` (`unit ZP`, the zero page names it and the programs use). Every name and token
costs asm's memory on the board: an empty program takes about 12 KB of its 39 KB, where the
System and Interface units took 26 KB.

## COled

`Applets/C/Runtime/COled.asm` (`/usr/include/c/coled.asm` on the board): the 128 x 64 SSD1306
OLED at I2C address 0x3C, the same driver as cc's `Oled.asm`, as a unit asm builds into the
program; like the runtime it uses only `CZP` and `CRuntime`, no System units. The picture is drawn in a 1 KB frame buffer from the heap; `Show` sends it.

| Call | Inputs | Does |
|---|---|---|
| `COled.Begin()` | | Allocates the frame buffer (`CRuntime.Allocate`), sets the OLED up. `TOP0` (and A) = 1 if it answered, else 0; `TOP1` = 0 |
| `COled.Clear()` | | Clears the frame buffer |
| `COled.Show()` | | Sends the frame buffer to the OLED |
| `COled.Pixel()` | x, y, on | Sets (on not 0) or clears the pixel; nothing off the screen |
| `COled.Rect()` | x, y, w, h, on | Fills w x h (1 to 255 each) from its top left at x, y |
| `COled.Char()` | x, y, A | Draws the character's lit pixels (5 x 7, a to z as A to Z), then x += 6; sets on = 1 |
| `COled.Text()` | x, y, `ZP.STR` | Draws the text, as `Char` |

x = `M0-M1`, y = `M2-M3` (signed), w = `M4-M5`, h = `M6-M7`, on = `M8`. It works in `M9-M16`
and keeps the frame buffer and I2C state in zero page `0x68-0x6F`.
Tests: `tests/Hopper6502.Bios.Tests/OledUnitTests.cs`.

## Open issues

- Not yet: the OLED functions (cca says `Error: 0x0C` and writes nothing).
- `*`, `/` and `%` load their left side into `ZP.TOP` and then move it to `ZP.NEXT`.
- `p[i]` with an `int` index adds `p + i` into `ZP.TOP` each time.
- A value that goes to a frame variable (a recursive function's) always passes through `ZP.TOP`.
- Programs with more than 64 functions are not taken.
- `&&` and `||` always give 0 or 1 before they are tested.
- `%x` prints whole bytes in upper case (`%lx` of 100000 is `0186A0`).
- A large program's `.asm` may not fit in asm's memory ([Asm.md](../../../Docs/Asm.md#open-issues)).

Tests: `tests/Hopper6502.Bios.Tests/CcaTests.cs` (the samples, the tools Type, HexDump, ZP and
Capture, `tests/TestData/C/features.c`, blink, main's arguments, what it cannot do yet) and the
benchmarks.

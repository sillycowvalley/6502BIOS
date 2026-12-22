# gibl: Gordon's Interactive Basic Language

`gibl` is Gordon Henderson's GIBL, release 4 (November 2023): a Tiny BASIC for the 6502 after
NIBL, written as an IL (intermediate language) interpreter. This is his ca65 source ported to
Hopper Assembly, kept as close to his code as the BIOS allows. His manual is
[MANUAL.TXT](../MANUAL.TXT); his licence is [LICENSE](../LICENSE) (Source Available: use, copy
and modify for your own use; do not sell it).

| File | What it is |
|---|---|
| `gibl.asm` | The port: his files as sections, in his Makefile's order, with his comments |
| `giblv.vma` | GIBL in VM assembly: his IL and routines for `vm` ([below](#giblv-gibl-in-vm-assembly)) |
| `giblc.c` | GIBL in C: his IL and routines for `cc` ([below](#giblc-gibl-in-c)) |
| `giblp.pas`, `giblp1.inc` ... `giblp8.inc` | GIBL in Pascal: his IL and routines for `pas` ([below](#giblp-gibl-in-pascal)): Install /usr puts them in `/usr/src/gibl` |
| `MANUAL.TXT`, `LICENSE` | His, unchanged: Install /usr puts them in `/usr/src/gibl` too (`manual.txt`, `license`), beside his code |
| `examples/*.tb` | His examples, unchanged |
| `Samples/*.bas` | The benchmark programs (from the Hopper repository): Install /usr puts them in `/usr/src/gibl` |

## Using it

| Typed at `/ $ ` | What happens |
|---|---|
| `gibl` | The banner `GIBL: [v04]` and the `>` prompt |
| `gibl name` | Types the text file `name` in, as his terminal file-send would (no echo), then `RUN`; back to the shell when the program ends |

At the `>` prompt:

| Key or command | Does |
|---|---|
| A line starting with a number | Stores it; the number alone deletes that line |
| Backspace or Delete | Takes back a character |
| Arrow keys, the Delete key | Ignored: their escape sequences are left out |
| Ctrl+C | Abandons the line (prints `\`); stops a running program (`BRK AT line`) |
| Ctrl+D on an empty line | Back to the shell |
| `SV name` | Saves the program as text: each line its number, then the line as stored |
| `LD name` | Types the file in, as `gibl name` does: its numbered lines are stored, any other line runs (his files start with `NEW`) |
| `CH name` | `LD name`, then `RUN` |
| `DIR` | Lists the current folder, one name a line (folders end in `/`) |

The language is his manual's. A line typed at the prompt, or typed in by `LD`, is taken in
upper case (`ld mandelbrot`, `print a`), but for text in quotes and the file name after `LD`,
`SV` or `CH`, which keep their case: `SV Squares` writes `Squares.bas`. INPUT's reply is kept
as typed. A file name runs to a space, a colon or
the end of the line; `.bas` is added to a name with no dot, here and in `gibl name`. A path may
be given (`gibl /usr/src/gibl/mandelbrot`).

## What the port changed

Everything else is his code, instruction for instruction.

| His | Here | Why |
|---|---|---|
| `system-ruby.s` (Ruby OS) | `system-hopper`: the BIOS's console, break flag, heap and files | The BIOS |
| Zero page `$00`-`$8F`, data at `$0400` | Zero page `0x59`-`0xDE`, the stacks and the input line at `0x0400` | The applets' zero page; his SXB ports split it the same way |
| `LD n`, `SV n`, `CH n` (a number) | `LD name`, `SV name`, `CH name` | The BIOS has names |
| `DIR`, `LD`, `SV` printed `Unimp`; his IL loads a memory image, then OLD's check | Files are text: SV writes the lines, LD and CH type them in (as his PORTING.TXT suggests), so no OLD after LD | Text files that `cat`, `edit` and `gibl name` read |
| `!160`: Ruby OS's centisecond counter | Writing `!160` starts a count; reading it gives the BIOS's milliseconds / 10 since then, in 16 bits: it wraps at 655.36 s, so a longer run reads its time modulo 655.36 s | The BIOS keeps milliseconds in `TICK` |
| Error 14 | `FILE ERROR`: LD, SV or CH could not | New |
| Ctrl+D | Leaves on an empty line | There is a shell to go back to |
| Keywords and variables in upper case only | A line at the prompt in upper case, but for quotes and file names; escape sequences left out | As `int`; lower-case names on the card |
| Macros (`incCursor`, `skipSpaces`, ...) | Inline methods | Hopper Assembly has no macros |
| The IL table, built with macros | One byte array with labels: each IL word as two bytes, his line above it | Hopper Assembly has no macros |
| A `.proc` that falls into the next | A jump, or a copy of the few instructions | Methods do not fall through |
| `jsr putStr` with the string after it | The string's address in A and Y | Code holds no data |
| `.byte $CD` (skips an `LDA`) in `pDec` | `BRA` over the `LDA` | No data in code |
| `_oHex8`, `_oHex4`; labels `loop`, `continue`, `true`, `false` | `oHex8`, `oHex4`; other label names | No leading underscores; keywords |

His IL words hold a 13-bit address. The applet loads at `0x0B00` and ends below `0x2000`, so the
address is the address itself (`addrBits` is 0), as his PORTING.TXT allows.

## Memory

| Where | What |
|---|---|
| `0x0B00`-`0x1D3F` | The interpreter (4.7K) |
| The largest block of the heap | The program from PAGE; TOP is its end; strings and arrays live above TOP |
| `0x0400`-`0x04EB` | The IL, GOSUB, DO and FOR stacks and the input line |
| The heap, before the program | SV's 256-byte buffer and the file name (64 bytes) |
| A file being typed in | Loaded at the top of the program's block, read from there |
| `0x59`-`0xDC` | His zero page data (variables, arithmetic stack, pointers) and the port's; `0xA0`-`0xA1` is `!160` |

As in his code there is no check that the program or what it stores above TOP runs past the end
of RAM.

## His behaviour, kept

These are his, and every GIBL here (C, Pascal) gives the same.

| What | Example |
|---|---|
| LIST shows the line as typed after the number | `10 PRINT` lists as `   10  PRINT` |
| A blank line before each `>` after a command | His `ilStart` begins with a new line |
| At the prompt a colon ends the line | `PRINT 7:PRINT 8` prints 7 only; in a program both run |
| `FOR`, `NEXT`, `DO`, `UNTIL`, `INPUT` only in a program | `STMT ERROR` at the prompt |
| `AND` keeps the left side's high byte | `256 AND 0` is 256 |
| OLD sets the first line's high byte to 0 (NEW set it to 0xFF) | Line 300 comes back as 44 |
| LIST sets `@`, the print width, to 4 | Numbers then print in five columns |
| Numbers are 16 bits; `+`, `-`, `*` and number entry check overflow (`VALU`) | `32767+1` is `VALU ERROR` |

## giblv: GIBL in VM assembly

`giblv.vma` is the same GIBL for the board's VM: his IL table as it is, run by an IL interpreter
in VM assembly, and each of his machine code routines as a VM function. It prints what `gibl`
prints, errors included, and the tests run the same sessions on both.

| Typed at `/ $ ` | What happens |
|---|---|
| `vasm giblv` (with `giblv.vma` in the folder) | Builds `giblv`, a VM program |
| `giblv`, `giblv name` | As `gibl`, `gibl name`; `vm` runs it |

| Differs from `gibl` | Why |
|---|---|
| `CALL` is `STMT ERROR` | The VM cannot run 6502 code |
| `?` and `!` read and write memory, as in `gibl`, but the program sits in the heap above `0x8000` | vm's own pages come first |
| An IL word's machine code call holds the function's ID, not an address | The VM calls functions by ID |

Install /usr leaves `giblv.vma` out: at 62K it is over the 32K a file sent there may be.

It is 125 functions, each at most a page: the helpers first, then `Dispatch`, then the
handlers, whose IDs the IL holds. A handler is reached by writing its ID into the
operand of a `CALL` in `ilExec`; a string test that fails goes straight on to the next test, as
his do. It takes 13.5 times the cycles of `gibl`.

## giblc: GIBL in C

`giblc.c` is the same GIBL in C for the board's `cc`: his IL table as it is, run by an IL
interpreter in C, and each of his machine code routines as a C function; an IL word names a
handler by its number, and `handlers` holds their addresses (called through a function
pointer). It prints what `gibl` prints, errors included, and the tests run the same sessions on
both.

| Typed at `/ $ ` | What happens |
|---|---|
| `cc giblc` (with `giblc.c` in the folder) | Builds `giblc` (cc, cc2, then asm: about 28 seconds) |
| `giblc`, `giblc name` | As `gibl`, `gibl name` |

| Differs from `gibl` | Why |
|---|---|
| `?` and `!` reach memory as in `gibl`, but the program is in the heap, and `!160` (the timer) writes no memory | Bytes 160-161 of zero page are C's own |

Install /usr leaves `giblc.c` out: at 48K it is over the 32K a file sent there may be. The board
builds it in batches (cc and cc2) and asm's big mode.

## giblp: GIBL in Pascal

`giblp.pas` is the same GIBL in Pascal for the board's `pas`: his IL table (typed constants), run
by an IL interpreter in Pascal, and each of his machine code routines as a procedure; an IL word
names a handler by its number. GIBL's memory is one 16K array, `ram`: an address is an index in
it. The IL is in `giblp1.inc` and the routines in `giblp2.inc` to `giblp8.inc` (`{$I name}`), each under 6K, since pas holds
the file it reads whole. It prints what `gibl` prints, errors included, and the tests run the same
sessions on both.

| Typed at `/ $ ` | What happens |
|---|---|
| `pas giblp` (with its nine files in the folder) | Builds `giblp` (pas, then asm's big mode: about 65 seconds on a card from Install /usr) |
| `giblp`, `giblp name` | As `gibl`, `gibl name` |

| Differs from `gibl` | Why |
|---|---|
| `CALL` is `STMT ERROR` | pas cannot call machine code |
| `?` and `!` reach giblp's own 16K array (the address taken modulo its size), not the board's memory | pas cannot take an array's address; `TOP` and `PAGE` are indices in the array |

The routines that run seldom are Turbo Pascal 3 overlays
([Pas.md](../../Pascal/Docs/Pas.md#overlays)) and small code (`{$S+}`): errors, `LD`, `SV`, `DIR`,
`LIST`, `OLD`, the start of `RUN` and the line editor. They are ten files beside the program,
`giblp.001` to `giblp.010`, which take turns in one area of memory; nothing is loaded while a
program runs, but for an error or a statement that needs one.

| | Bytes |
|---|---:|
| `giblp` | 28,576 |
| The ten overlays | 4,129 |
| In memory: `giblp` and the largest overlay (the line editor, 937) | 29,513 |

No method may be over about
600 lines of pas's output, which asm's big mode reads back whole (`ml`, the dispatch, is in four).
Install /usr puts the nine files (43,339 bytes, 45,056 of the card) in `/usr/src/gibl`, beside
the samples, his `license` and his `manual.txt`. Nothing here is sold, so his licence's terms
(use, copy and modify for your own use; no reselling) are kept. From a card filled by Install /bin and Install /usr:

```
cd /usr/src/gibl
pas giblp
giblp sieve
```

`pas giblp` writes `giblp.asm` and chains to asm, which says `giblp: 28576 bytes`; `giblp` is
then in `/usr/src/gibl` (run it from there, or copy it to `/bin` with its ten overlays). `giblp sieve` runs `sieve.bas`
(about 76 s); `giblp` alone gives the `>` prompt, and Ctrl+D goes back to the shell. asm first
tries with the pre-built units in `/usr/lib`, runs out of memory (an image is loaded whole), and
starts again in big mode from their sources: about 12 of the 65 seconds.

## Benchmarks

The programs in `Samples/` run unchanged, but `byte.bas`: the Hopper repository's copy uses
Tigger BASIC's `@(F,I)` arrays, which GIBL release 4 does not have, so here it reads `?(F+I)`
(the same bytes). `Mandelbrot.bas` and `nrl.bas` print `!160 / 10` as seconds, as written for
Tigger BASIC's clock; on this one the figure is ten times the seconds. The cycles are in
[Benchmarks/README.md](../../../Benchmarks/README.md#gibl). The tests are
`tests/Hopper6502.Bios.Tests/GiblTests.cs`: `GiblTests` for `gibl`, `GiblVasmTests` for `giblv`
(built by `vasm` on the board), `GiblCTests` for `giblc` (built by `cc` on the board) and
`GiblPascalTests` for `giblp` (built by `pas` on the board). `Mandelbrot.bas` on `giblv`, `giblc`
and `giblp` is opt-in (`HOPPER6502_GIBL_LONG`).

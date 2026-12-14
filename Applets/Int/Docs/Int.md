# int: Integer BASIC

`int` is Integer BASIC for the Hopper 6502 SBC v2, after Steve Wozniak's for the Apple II, with
the rules of Ken's `/usr/bin/int` in TTLSim (`Ida/Documentation/Ken_Int_Project.md`). It is
written fresh in Hopper Assembly from Apple's manual and Ken's notes: nothing of the Apple ROM
or its disassembly is copied.

It is built in stages. **Stage 1 is done**: the prompt, lines, the program store, LIST, RUN,
NEW, SAVE, LOAD and SYSTEM. Expressions, variables and the other statements come next
([Plan](#plan)).

## Using it

| Typed at `/ $ ` | What happens |
|---|---|
| `int` | The `>` prompt |
| `int NAME` | Loads `NAME` (`NAME.INT` if it has no `.`), runs it, and returns to the shell |

At the `>` prompt:

- A line that starts with a number is stored as a program line; the number alone deletes that
  line. Other lines run at once.
- Lines are checked when they are typed, as on the Apple II: a wrong line is
  `*** SYNTAX ERR` and is not stored.
- Keywords may be typed in either case; everything is shown and listed in upper case, as the
  Apple II showed it. File names keep their case (names on the disk are case-sensitive).
- Backspace or Delete takes back a character; Ctrl+C abandons the line; Ctrl+D on an empty
  line leaves. A line holds up to 127 characters.
- Ctrl+C stops a running program: `STOPPED AT <line>`.

## Statements so far

| Statement | Action |
|---|---|
| `REM text` | A remark: the rest of the line, colons too |
| `END` | Ends the program |
| `LIST` | Lists the program: line numbers right-aligned in five columns |
| `RUN` | Runs the program from its first line |
| `NEW` | Empties the program |
| `SAVE name` | Writes the program to a text file, as LIST shows it |
| `LOAD name` | Replaces the program with the file's lines |
| `SYSTEM` | Back to the shell (Ken's addition) |

Statements may be joined with `:`. `REM` and `END` are matched as prefixes (`REMARK` is
`REM ARK`); the others must be whole words.

## Errors

`*** <message> ERR`, a new line and a bell, then the prompt. The message names no line.

| Message | When |
|---|---|
| `SYNTAX` | A line that is not BASIC |
| `>32767` | A line number above 32767 |
| `NO END` | The program ran off its last line: Integer BASIC wants an `END` |
| `MEM FULL` | A line that does not fit |
| `TOO LONG` | A line of more than 255 bytes once tokenized; a path too long |
| `NO FILE` | LOAD of a file that is not there (Ken's message) |
| `DISK` | SAVE could not write the file (ours) |

## How it is built

| Part | File | What it does |
|---|---|---|
| Program | `int.asm` | Start, the command line, the prompt loop |
| State | `Basic.asm` | Zero page `0x60`-`0x99`, the tokens, the keyword table, the messages |
| Console | `Console.asm` | The line reader, output, numbers, errors and the unwinding |
| Tokenizer | `Tokens.asm` | Typed line to line record, checking the syntax |
| Store | `Store.asm` | Finding, inserting and deleting lines; LIST |
| Run loop | `Interp.asm` | RUN and the statements |
| Files | `Disk.asm` | SAVE and LOAD |

**Memory.** Two heap blocks: 704 bytes of buffers (the typed line, the tokenized line, SAVE's
output, a path), then all the rest as the workspace. As on the Apple II, variables grow up from
LOMEM and the program grows down from HIMEM, its lines in order with no links: entering a line
is a memory move.

**A line record** is `[length][line low][line high][tokens][EOL]`. A byte below `0x80` is a
token (a keyword, `:`, the end); a byte with bit 7 set is a character (a remark's text, a file
name). The typed line is tokenized into the same form, with line number `0xFFFF`.

**Errors unwind.** The prompt runs each line through `Console.Protect`, which keeps the stack
pointer; an error or a stop resets it and returns there, as Integer BASIC did.

**Files.** A saved program is text: SAVE is LIST sent to the file, and LOAD enters the file's
lines as if they were typed (a line without a number is `*** SYNTAX ERR`).

## Differences from the Apple II

| Apple II | Here | Why |
|---|---|---|
| SAVE and LOAD to cassette, no name | A text file with a name | The board has a disk (Ken's rule) |
| No way out (it was the machine's system) | `SYSTEM` and Ctrl+D | The shell is there (Ken's rule) |
| LIST wraps at 32 columns | No wrap | That was the Apple's screen (Ken's rule) |
| A keyword's blanks set per keyword | A blank before a keyword that starts with a letter, after one that ends with one | Ken's rule |
| The syntax checked by a table-driven parser | Checked by a hand-written one | Written fresh: the table is Apple's |

## Benchmarks

The five regular benchmarks ([Benchmarks/README.md](../../../Benchmarks/README.md)) in Integer
BASIC are in `Applets/Int/Samples`; Install /usr puts them in `/usr/src/int`
(`int /usr/src/int/sieve.int`). They are Ken's listings from TTLSim (`/usr/src/int` there),
except the sieve, which does this repository's 10 iterations (Ken's does one). They need the
whole language, so they run from stage 5 on.

| File | Benchmark |
|---|---|
| `sieve.int` | BYTE sieve: 8191 flags, 10 iterations, `1899 PRIMES` |
| `fibo.int` | Fibonacci by recursion (GOSUB, with its own stack): `FIBO (16) = 987` |
| `mandelbrot.int` | The integer Mandelbrot, 79 x 25 |
| `nrl.int` | Noel's Retro Lab's loop test: ten dots and `500500` |
| `crunch.int` | Interface Age's prime number cruncher |

## Tests

`tests/Hopper6502.Bios.Tests/IntTests.cs` drives `int` on the emulated board through its
console. Its sessions follow Ken's `int_` sessions (TTLSim, `Ida/Samples`): stage 1 has
`int_i0a` and `int_i0b`, plus the syntax check, Ctrl+C, file names and the size (at most 8K).

## Plan

| Stage | Adds | Ken's sessions |
|---|---|---|
| 1 (done) | The prompt, the store, LIST, RUN, NEW, SAVE, LOAD, SYSTEM | `int_i0a`, `int_i0b` |
| 2 | Expressions: 16-bit integers, -32767 to 32767, `PRINT`, `LET`, variables | `int_i1` |
| 3 | `GOTO`, `IF`, `FOR`/`NEXT`, `GOSUB`/`RETURN`/`POP`, `CON` | `int_i2` to `int_i4` |
| 4 | Strings, arrays, `INPUT`, `PEEK`/`POKE`/`CALL`, `PINS`/`PINMODE` | `int_i5`, `int_i6`, `int_input`, `int_pins` |
| 5 | The BYTE sieve as a benchmark | `int_i7` |
| 6 | Ken's caches for variables and branch targets, kept only if they save cycles | |

`PEEK`, `POKE` and `CALL` are real on this board (a 65C02): `POKE 241,1` writes the VIA's port A.
Graphics (`GR`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `SCRN`) and `PDL` are left out: there is no screen.

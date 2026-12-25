# int: Integer BASIC

`int` is Integer BASIC for the Hopper 6502 SBC v2, after Steve Wozniak's for the Apple II, with
the rules of Ken's `/usr/bin/int` in TTLSim (`Ida/Documentation/Ken_Int_Project.md`). It is
written fresh in Hopper Assembly from Apple's manual and Ken's notes: nothing of the Apple ROM
or its disassembly is copied.

The whole language is here but the Apple's graphics (`GR`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `SCRN`) and
`PDL`: there is no screen. It is 5,114 bytes, 43 fewer than the original, and runs the
benchmarks 4.6 to 8 times faster ([Beside the original](#beside-the-original)).

## Using it

| Typed at `/ $ ` | What happens |
|---|---|
| `int` | The `>` prompt |
| `int name` | Loads `name` (`name.int` if it has no `.`), runs it, and returns to the shell. The name is used as typed (the shell's names are case-sensitive) |

At the `>` prompt:

- A line that starts with a number is stored as a program line; the number alone deletes that
  line. Other lines run at once.
- Lines are checked when they are typed, as on the Apple II: a wrong line is
  `*** SYNTAX ERR` and is not stored.
- Keywords may be typed in either case; everything is shown and listed in upper case, as the
  Apple II showed it. So a file name typed in BASIC is kept in lower case, the board's names:
  `LOAD SIEVE` reads `sieve.int` (`.int` is added to a name with no `.`). A name may be in
  quotes: `LOAD "SIEVE"`.
- Backspace or Delete takes back a character; Ctrl+C abandons the line; Ctrl+D on an empty
  line leaves. A line holds up to 127 characters.
- Ctrl+C stops a running program: `STOPPED AT <line>` (`STOPPED` in a line typed at the
  prompt); `CON` carries on from there.
- Every statement may be typed at the prompt: `FOR I = 1 TO 3: PRINT I;: NEXT I` runs there. A
  loop or GOSUB a typed line opened is forgotten when the next line is typed.

## Statements

| Statement | Action |
|---|---|
| `REM text` | A remark: the rest of the line, colons too |
| `[LET] name = expr` | Assignment; `LET` may be left out |
| `PRINT items` | Numbers and `"strings"`; `;` joins, `,` tabs to the next column of 8; a `;` or `,` at the end keeps the line going |
| `GOTO expr` | Goes to that line (from the prompt: runs from there, keeping the variables) |
| `GOSUB expr` | Goes to that line until a `RETURN` (16 deep) |
| `RETURN` | Back to after the last `GOSUB` |
| `POP` | Forgets the last `GOSUB` |
| `IF expr THEN line` | Goes to the line if `expr` is not 0 |
| `IF expr THEN statement` | Runs the statement if `expr` is not 0; a `:` after it ends the IF, so what follows runs either way |
| `FOR v = a TO b [STEP s]` | A loop (16 deep); the body runs at least once |
| `NEXT v` | Adds the step; goes round while `v` has not passed `b`. Loops opened inside v's are forgotten |
| `END` | Ends the program |
| `CON` | Carries on after Ctrl+C |
| `TRACE`, `NOTRACE` | Shows `#line ` wherever the run comes to a line |
| `DIM A(n)`, `DIM A$(n)` | An array of `n` numbers (1 to `n`), or room for a string of `n` characters (1 to 255); several may be separated by `,` |
| `INPUT ["prompt",] v [, ["prompt",] v]...` | Reads numbers (after `?`, or the prompt) and strings (a line each, no `?`); several numbers may be replied on one line, separated by commas. A reply that is not a number: `RETYPE LINE` |
| `TAB n` | Blanks up to column `n` (1 to 255) |
| `DSP v`, `NODSP v` | Reports `#line V=value` whenever a running program changes `v`, for as many variables as you like; not what `NEXT` adds (Ken's rule) |
| `POKE a, v` | Writes `v` (0 to 255) to address `a` |
| `CALL a` | Runs the machine code at `a`, which returns with `RTS` |
| `PINS mask, bits` | Each GPIO pin (0 to 15) in `mask` is written its bit of `bits` (Ken's addition) |
| `PINMODE mask, outputs` | Each pin in `mask` is made an output (its bit set) or an input (Ken's addition) |
| `SLEEP n` | Waits `n` hundredths of a second (Ken's addition) |
| `AUTO n [, step]` | Numbers the lines typed: the prompt is the next line's number (10 apart without a step). `MAN` or Ctrl+C ends it |
| `DEL n [, m]` | Deletes line `n`, or lines `n` to `m` |
| `HIMEM: a` | Moves the program's end to `a`: the program is emptied |
| `LOMEM: a` | Moves the variables' start to `a`: the variables are forgotten |
| `LIST [n[,m]]` | Lists the program, line `n`, or lines `n` to `m`: numbers right-aligned in five columns |
| `RUN [line]` | Forgets the variables and runs the program from its first line (or that line) |
| `CLR` | Forgets the variables |
| `NEW` | Empties the program |
| `SAVE name` | Writes the program to a text file, as LIST shows it |
| `LOAD name` | Replaces the program with the file's lines; a line it cannot take is shown, in upper case, above the error |
| `SYSTEM` | Back to the shell (Ken's addition) |

Functions too: `PEEK(a)` (the byte at `a`) and `PINS(n)` (pin `n`, 1 or 0).

**Addresses.** An address above 32767 is written as a negative number, as on the Apple II:
`-1` is 0xFFFF and `-8192` is 0xE000. `PEEK`, `POKE` and `CALL` reach the whole 64K (the VIA is
at zero page `0xF0`-`0xFF`; `POKE 241,1` writes port A). `HIMEM:` and `LOMEM:` must stay inside
the workspace ([Memory](#how-it-is-built)), and the program and the variables may not cross
(`*** MEM FULL ERR`). Variables start at an even address: an odd `LOMEM:` is the one below.

Statements may be joined with `:`. `REM`, `END` and `LET` are matched as prefixes (`REMARK` is
`REM ARK`, `LETB=4` is `LET B=4`); the others must be whole words (`PRINTX=3` sets `PRINTX`).
LIST puts no blank after a `:`.

## Numbers and expressions

Numbers are whole, -32767 to 32767; anything outside is `*** >32767 ERR`.

| Priority | Operators |
|---|---|
| highest | `ABS(` `SGN(` `RND(`, then `(` |
| | unary `-`, `+`, `NOT` |
| | `^` |
| | `*` `/` `MOD` |
| | `+` `-` |
| | `=` `#` `<>` `<` `>` `<=` `>=` |
| | `AND` |
| lowest | `OR` |

The priorities are Integer BASIC's, so some answers differ from Microsoft BASIC's: `2^3^2` is
64 (`^` works left to right), `-2^2` is 4 and `NOT 1=2` is `(NOT 1)=2`, 0.

- `*`, `/` and `MOD` work on the magnitudes, then take the sign: `-7/2` is -3, and `MOD` has
  the product's sign (`7 MOD -2` is -1). Dividing by 0 is `*** >32767 ERR`.
- `x^n` is 0 for `n` below 0.
- A comparison, `NOT`, `AND` and `OR` give 1 or 0.
- `ABS(n)`, `SGN(n)` (-1, 0, 1) and `RND(n)`: 0 to n-1 for `n` above 0, `n`+1 to 0 below 0, and
  `*** >32767 ERR` for 0. RND's numbers start again at `RUN` and `CLR`, so a program prints the
  same numbers every run (Ken's xorshift).

**Variables.** A name is a letter, then letters and digits, as many as fit on the line, all of them counted.
`AND`, `MOD`, `OR`, `STEP` and `THEN` may not appear in a name, and a name may not start with
`END`, `LET` or `REM`. A variable is made on its first mention, worth 0. There is room for 127 names, of 767
characters together (`A`, `A(` and `A$` are three); a line that has one more is `*** MEM FULL ERR`. A name keeps its
place until `NEW`, so `SAVE`, `NEW` and `LOAD` get back those no longer used.

## Arrays and strings

An array is one-dimensional: `DIM A(10)` gives `A(1)` to `A(10)`, all 0; `A` and `A(` are two
variables. An array must be DIMmed before it is used. DIM of a name made already is
`*** DIM ERR`, except the last array or string made, which DIM makes larger or smaller where it is.

A string has the room DIM gave it and a current length. `A$(i)` is the string from character
`i`, `A$(i,j)` characters `i` to `j`. `A$ = "HELLO"` sets it; `A$(i) = ...` puts the copy from
character `i` and ends the string there (`A$(1) = "J"` leaves `J`). Strings are compared with
`=`, `#` and `<>` (1 or 0), and measured with `LEN(A$)` and `ASC(A$)`; they are never part of
arithmetic. A string used before its DIM has no room: assigning to it is `*** STR OVFL ERR`.

## Errors

`*** <message> ERR`, a new line and a bell, then the prompt. The message names no line, and
it follows whatever is on the line already (`#210 *** >32767 ERR` under TRACE).

| Message | When |
|---|---|
| `SYNTAX` | A line that is not BASIC |
| `>32767` | A number outside -32767 to 32767, a division by 0, a line number above 32767 |
| `NO END` | The program ran off its last line: Integer BASIC wants an `END` |
| `BAD BRANCH` | GOTO, GOSUB, THEN or RUN to a line that is not there |
| `BAD RETURN` | RETURN or POP with no GOSUB |
| `BAD NEXT` | NEXT with no FOR for its variable |
| `16 GOSUBS`, `16 FORS` | One too many |
| `RANGE` | An index outside an array, an array not DIMmed, `TAB 0`, `PINS(n)` past 15, `SLEEP` below 0 |
| `DIM` | DIM of an array or a string made already (not the last) |
| `STRING` | A string index of 0, or outside the string; `DIM A$(0)` |
| `STR OVFL` | A string longer than its room |
| `>255` | A string index or `DIM A$(n)` above 255; `TAB` or a `POKE` value above 255 |
| `RETYPE LINE` | (printed bare) an INPUT reply that is not a number |
| `MEM FULL` | An array, a string or a line that does not fit (entering a line takes 256 free bytes), or too many names |
| `TOO LONG` | A line of more than 255 bytes once tokenized; parentheses too deep: 20 of `(((1)))`, 7 of `1+2*(1+2*(1))`, fewer with more operators waiting at each |
| `NO FILE` | LOAD of a file that is not there (Ken's message) |
| `DISK` | SAVE could not write the file, all of it (ours) |

Of two errors in one expression, the first one met is reported.

## How it is built

| Part | File | What it does |
|---|---|---|
| Program | `int.asm` | Start, the command line |
| State | `Basic.asm` | Zero page `0x59`-`0xA8`, the tables at the top of memory, the tokens, the table of words, the priorities |
| Console | `Console.asm` | The line reader, output, numbers, errors |
| Tokenizer | `Tokens.asm` | Typed line to line record, checking the syntax |
| Store | `Store.asm` | Finding, inserting and deleting lines; LIST |
| Variables | `Vars.asm` | CLR, DIM |
| Evaluator | `Eval.asm` | Expressions and the arithmetic |
| Run loop | `Interp.asm` | The prompt, the run loop, the statements that are short |
| Flow | `Flow.asm` | GOTO, GOSUB, IF, FOR, NEXT, RUN, CON, INPUT: places in the program |
| Strings | `Strings.asm` | String operands, assignment, comparison, LEN, ASC |
| Board | `Board.asm` | POKE, CALL, PINS, PINMODE, SLEEP, AUTO, DEL, HIMEM:, LOMEM: |
| Files | `Disk.asm` | SAVE and LOAD |

**Memory.**

| Address | What |
|---|---|
| `0x0B00` | `int` |
| The page after it to `0xD2FF` | The workspace, 46,080 bytes: arrays and strings up from LOMEM, the program down from HIMEM |
| `0xD300`-`0xDFFF` | Tables: names, variables, places, the line cache, the typed line |

The tables have fixed addresses, so each is reached with one indexed instruction and no pointer. As on the Apple II the
program's lines lie in order with no links: entering a line is a memory move.

**A line record** is `[length][line low][line high][tokens][EOL]`, the line number's high byte with bit 7 set. After
the last line is one more record, of length 0, with the number `0xFFFF` and the token `NoEnd`: a search always stops
there, and a run that gets there reports `NO END`, with no test for either in the loops. The typed line is a record of
length 0 too.

**Tokens.** A byte below `0x80` is a word's place in one table, `Words`. A byte with bit 7 set is a variable's number,
from `0x80`, or a character of a text. A number is stored in binary: the token `Num` and two bytes.

**One table for all the words.** `Words` holds each word's letters, the last with bit 7 set, and after them the codes of
what may follow it: `FOR` is a number variable, `=`, an expression, `TO`, an expression, a STEP. The tokenizer, LIST and
the syntax check all read it; the error messages are at its end. The words from `(` to `SLEEP` all begin with an
expression, which is not written in the table: the run loop works it out before it goes to the word's code.

**A variable is a number.** The tokenizer gives each name the next number, and the token is that number, so a
variable's value is `LDA ValuesL,X`: nothing is looked for when the program runs. An array's or a string's value is
where DIM put it. The names are kept once, in the order of their numbers, for LIST and DSP.

**Expressions** are evaluated by precedence climbing on the processor's own stack: an operator that binds tighter than
the one before it keeps that one and its value on the stack while its right side is worked out. When the right side is
a variable or a number and nothing after it binds tighter, as nearly always, the stack is not used at all.

**Places.** Where a loop, a GOSUB or CON goes back to is a record and a token in it, in one table: 1 to 16 are the
FORs', 17 to 32 the GOSUBs', 33 is CON's.

**The line cache** remembers where the line each GOTO, GOSUB and THEN went to is, by the low byte of its number (256
entries), and is emptied when the program changes. The idea is Ken's (`Ken_Int_Project.md` A21).

**Errors** set the stack pointer back to where it was when `int` started and go to the prompt, from anywhere.

**Files.** A saved program is text: SAVE is LIST sent to the file, and LOAD enters the file's
lines as if they were typed (a line without a number is `*** SYNTAX ERR`).

**Small code.** `int.asm` defines `SMALLCODE`: the IDE's assembler packs the whole program as one piece
([Assembler.md](../../../Docs/Assembler.md#small-code)), which saves 421 bytes and costs no speed.

## Differences from the Apple II

| Apple II | Here | Why |
|---|---|---|
| SAVE and LOAD to cassette, no name | A text file with a name, in lower case | The board has a disk (Ken's rule); its names are lower case (Ken keeps the case typed) |
| No way out (it was the machine's system) | `SYSTEM` and Ctrl+D | The shell is there (Ken's rule) |
| LIST wraps at 32 columns | No wrap | That was the Apple's screen (Ken's rule) |
| A keyword's blanks set per keyword | A blank before a keyword that starts with a letter, after one that ends with one | Ken's rule |
| The syntax checked by a table-driven parser | Checked by a hand-written one | Written fresh: the table is Apple's |
| `A(0)` reads the word below the array | `*** RANGE ERR`: both ends are checked | Ken's rule: a missing check is a bug |

## Benchmarks

The five regular benchmarks ([Benchmarks/README.md](../../../Benchmarks/README.md)) in Integer
BASIC are in `Applets/Int/Samples`; Install /usr puts them in `/usr/src/int`
(`int /usr/src/int/sieve.int`). They are Ken's listings from TTLSim (`/usr/src/int` there),
except the sieve, which does this repository's 10 iterations (Ken's does one). All five run;
their times are in [Benchmarks/README.md](../../../Benchmarks/README.md).

| File | Benchmark |
|---|---|
| `sieve.int` | BYTE sieve: 8191 flags, 10 iterations, `1899 PRIMES` |
| `fibo.int` | Fibonacci by recursion (GOSUB, with its own stack): `FIBO (16) = 987` |
| `mandelbrot.int` | The integer Mandelbrot, 79 x 25 |
| `nrl.int` | Noel's Retro Lab's loop test: ten dots and `500500` |
| `crunch.int` | Interface Age's prime number cruncher |

### Beside the original

The Apple II's own Integer BASIC (Steve Wozniak, 1977) and `int` on the same emulated 65C02, running the same five
listings with the same output. The cycles are those spent in the two interpreters, without the console's and the
BIOS's:

| Listing | Apple II | `int` | |
|---|---:|---:|---:|
| `sieve.int` | 2,634,771,990 | 327,614,385 | 8.0 x faster |
| `fibo.int` | 39,709,693 | 6,949,481 | 5.7 x |
| `mandelbrot.int` | 709,307,603 | 124,075,228 | 5.7 x |
| `nrl.int` | 73,218,270 | 12,465,351 | 5.9 x |
| `crunch.int` | 642,293,048 | 138,569,309 | 4.6 x |
| **Size** | 5,157 bytes | 5,114 bytes | 43 bytes smaller |

- **What is counted.** The original's 5,157 bytes are `0xE000`-`0xF424` of its ROMs: the BASIC alone, without the
  floating point, mini-assembler and Sweet 16 after it. Its graphics, paddle and cassette statements are in them; the
  Monitor's code that does their work is not, as the BIOS's is not in `int`'s. `int` has not those statements, and has
  files, `PINS`, `PINMODE`, `SLEEP`, `SYSTEM` and Ctrl+D.
- **Not the same machine.** `int` uses the 65C02's instructions, which came after 1977, and 3.25K of RAM for its tables;
  the original ran in an Apple II with as little as 4K for everything.
- **Size against speed.** Without the two short ways through an expression `int` is some 90 bytes smaller and 7% to 15%
  slower.

## Tests

`tests/Hopper6502.Bios.Tests/IntTests.cs` drives `int` on the emulated board through its
console. Its sessions follow Ken's `int_` sessions (TTLSim, `Ida/Samples`), written as Ken
writes them: the console as it should read, every line after a `>` being typed, and an INPUT reply after a `«`
(`?«42`: the `?`, then 42 typed). Left out are `int_o25`'s `PRINT 4: SAVE X` and `int_imm`'s `NEXT I: LIST`, which Ken
refuses after a `:` and `int` runs. The size may not pass the original's 5,157 bytes, and the five benchmarks, run from
the shell, have a 10% cycle guard.

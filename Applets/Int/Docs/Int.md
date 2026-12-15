# int: Integer BASIC

`int` is Integer BASIC for the Hopper 6502 SBC v2, after Steve Wozniak's for the Apple II, with
the rules of Ken's `/usr/bin/int` in TTLSim (`Ida/Documentation/Ken_Int_Project.md`). It is
written fresh in Hopper Assembly from Apple's manual and Ken's notes: nothing of the Apple ROM
or its disassembly is copied.

It is built in stages, and **all six are done**: the whole language, then Ken's two caches for
speed ([Plan](#plan)).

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

## Statements so far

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
| `INPUT ["prompt",] v [, v]...` | Reads numbers (after `?`, or the prompt for the first) and strings (a line each, no `?`); several numbers may be replied on one line, separated by commas. A reply that is not a number: `RETYPE LINE` |
| `TAB n` | Blanks up to column `n` (1 to 255) |
| `DSP v`, `NODSP v` | Reports `#line V=value` whenever a running program changes `v` (4 at a time) |
| `POKE a, v` | Writes `v` (0 to 255) to address `a` |
| `CALL a` | Runs the machine code at `a`, which returns with `RTS` |
| `PINS mask, bits` | Each GPIO pin (0 to 15) in `mask` is written its bit of `bits` (Ken's addition) |
| `PINMODE mask, outputs` | Each pin in `mask` is made an output (its bit set) or an input (Ken's addition) |
| `SLEEP n` | Waits `n` hundredths of a second (Ken's addition) |
| `AUTO n [, step]` | Numbers the lines typed: the prompt is the next line's number (10 apart without a step). `MAN` or Ctrl+C ends it |
| `DEL n [, m]` | Deletes line `n`, or lines `n` to `m` |
| `HIMEM: a` | Moves the program's end to `a`: the program is emptied |
| `LOMEM: a` | Moves the variables' start to `a`: the variables are forgotten |

Functions too: `PEEK(a)` (the byte at `a`) and `PINS(n)` (pin `n`, 1 or 0).

**Addresses.** An address above 32767 is written as a negative number, as on the Apple II:
`-1` is 0xFFFF and `-8192` is 0xE000. `PEEK`, `POKE` and `CALL` reach the whole 64K (the VIA is
at zero page `0xF0`-`0xFF`; `POKE 241,1` writes port A). `HIMEM:` and `LOMEM:` must stay inside
the workspace `int` claimed, and the program and the variables may not cross
(`*** MEM FULL ERR`).
| `LIST [n[,m]]` | Lists the program, line `n`, or lines `n` to `m`: numbers right-aligned in five columns |
| `RUN [line]` | Forgets the variables and runs the program from its first line (or that line) |
| `CLR` | Forgets the variables |
| `NEW` | Empties the program |
| `SAVE name` | Writes the program to a text file, as LIST shows it |
| `LOAD name` | Replaces the program with the file's lines; a line it cannot take is shown above the error |
| `SYSTEM` | Back to the shell (Ken's addition) |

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

**Variables.** A name is a letter, then letters and digits, up to 100, all of them counted.
`AND`, `MOD`, `OR`, `STEP` and `THEN` may not appear in a name, and a name may not start with
`END`, `LET` or `REM`. A variable is made on its first mention, worth 0.

## Arrays and strings

An array is one-dimensional: `DIM A(10)` gives `A(1)` to `A(10)`, all 0; `A` and `A(` are two
variables. An array must be DIMmed before it is used. DIM of a name made already is
`*** DIM ERR`, except the last variable made, which DIM makes larger or smaller where it is.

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
| `DIM` | DIM of a name made already (not the last) |
| `STRING` | A string index of 0, or outside the string; `DIM A$(0)` |
| `STR OVFL` | A string longer than its room |
| `>255` | A string index or `DIM A$(n)` above 255; `TAB` or a `POKE` value above 255 |
| `RETYPE LINE` | (printed bare) an INPUT reply that is not a number |
| `MEM FULL` | A line that does not fit |
| `TOO LONG` | A line of more than 255 bytes once tokenized; more than 12 parentheses; a name over 100 characters; a path too long |
| `NO FILE` | LOAD of a file that is not there (Ken's message) |
| `DISK` | SAVE could not write the file (ours) |

## How it is built

| Part | File | What it does |
|---|---|---|
| Program | `int.asm` | Start, the command line, the prompt loop |
| State | `Basic.asm` | Zero page `0x59`-`0xDE`, the tokens, the keyword table, the priorities, the evaluator's stacks, the caches, the messages |
| Console | `Console.asm` | The line reader, output, numbers, errors and the unwinding |
| Tokenizer | `Tokens.asm` | Typed line to line record, checking the syntax |
| Store | `Store.asm` | Finding, inserting and deleting lines; LIST |
| Variables | `Vars.asm` | Finding and making variables |
| Evaluator | `Eval.asm` | Expressions and the arithmetic |
| Run loop | `Interp.asm` | RUN and the statements |
| Flow | `Flow.asm` | GOTO, GOSUB, IF, FOR, NEXT, CON: places in the program and their stacks |
| Strings | `Strings.asm` | String operands, assignment, comparison, LEN, ASC, PRINT and INPUT of strings |
| Board | `Board.asm` | POKE, CALL, PINS, PINMODE, SLEEP, AUTO, MAN, DEL, HIMEM:, LOMEM: |
| Files | `Disk.asm` | SAVE and LOAD |

**Memory.** Two heap blocks: 1,184 bytes of buffers (the typed line, the tokenized line, SAVE's
output, a path, the FOR and GOSUB frames, and a copy of a typed line Ctrl+C stopped, for CON),
then all the rest as the workspace. As on the Apple II, variables grow up from
LOMEM and the program grows down from HIMEM, its lines in order with no links: entering a line
is a memory move.

**A line record** is `[length][line low][line high][tokens][EOL]`. A byte below `0x80` is a
token (a keyword, an operator, `:`, the end); a byte with bit 7 set is a character (of a name,
a string, a remark, a file name). A number is stored once, in binary, when the line is typed:
the token `Num` and two bytes. The typed line is tokenized into the same form, with line number
`0xFFFF`.

**Variables** are records from LOMEM up: `[name length][name][link][data]`, the link being the
next record's address, as Woz's records had one. They are found by walking the links, as on the
Apple II; a record's size is its link less its data's address.

**Expressions** are evaluated as Integer BASIC evaluated them: in one pass, with a stack of
values and a stack of operators, an arriving operator reducing what is stacked at or above its
priority. A `(` and the functions are markers that `)` reduces back to. Each stack holds 32.

**Variables of three kinds** share one record shape, told apart by the name's last character:
`A` (2 bytes), `A(` (an array: 2 bytes an element) and `A$` (a length byte, then the room). In a
line record the `(` of an array and the `$` of a string are part of the name.

**Subscripts** are expressions inside expressions: the evaluator's stacks grow from where the
outer expression left them, so `A(B(I)+1)` and `A$(LEN(B$))` work.

**Places.** A FOR frame is the variable's address, the limit, the step and the place after the
FOR; a GOSUB frame the place after the GOSUB. A place is a record, a token in it and whether it
is the program or the typed line, so RETURN and NEXT come back after a `:` too.

**The caches** are Ken's (`Ken_Int_Project.md` A78, A21 and A89), and are what Integer BASIC
did not have:

| Cache | Key | Holds | Emptied when |
|---|---|---|---|
| Variables (64 entries) | Where a name is in a program line (the low 6 bits pick the entry) | The variable's data, size, kind and the name's length | The program changes (a line typed or deleted, NEW, LOAD, DEL, HIMEM:) or the variables do (RUN, CLR, LOMEM:, DIM) |
| Branches (16 entries) | A line number (its low 4 bits) | Its line's record | The program changes |

A name in a line typed at the prompt is never cached (that line is replaced by the next). A miss
walks the variables or the lines, as Integer BASIC did, and fills the entry. They took the BYTE
sieve from 2.07 to 1.14 billion cycles (140 s to 77 s at 14.7456 MHz).

**Errors unwind.** The prompt runs each line through `Console.Protect`, which keeps the stack
pointer; an error or a stop resets it and returns there, as Integer BASIC did.

**Files.** A saved program is text: SAVE is LIST sent to the file, and LOAD enters the file's
lines as if they were typed (a line without a number is `*** SYNTAX ERR`).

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

## Tests

`tests/Hopper6502.Bios.Tests/IntTests.cs` drives `int` on the emulated board through its
console. Its sessions follow Ken's `int_` sessions (TTLSim, `Ida/Samples`), written as Ken
writes them: the console as it should read, every line after a `>` being typed. Stage 1 has
`int_i0a` and `int_i0b`, plus the syntax check, Ctrl+C, file names and the size (at most 12K;
9,243 bytes now).
Stage 2 has `int_i1`, `int_i1err` (its first board without the `FOR`), `int_i2b`, and the parts
of `int_fn` and `int_i6c` that need nothing later, plus PRINT and LIST ranges. Stage 3 has
`int_i2b2`, `int_i2b3`, `int_i2c`, `int_i3a`, `int_i3b`, `int_tok`, `int_o25`, `int_goto_err`,
`int_imm_break`, `int_i6c`, and `int_imm` without its DSP legs. Ken's that are left out:
`int_o25`'s `PRINT 4: SAVE X` and `int_imm`'s `NEXT I: LIST` (Ken refuses SAVE and LIST after a
`:`; here they run). Stage 4a has `int_i4`, `int_i5a`, `int_i5aerr`, `int_i5b`, `int_i5bt`,
`int_input`, `int_o22`, `int_o24`, `int_o36` and `int_fn` in full. An INPUT reply is written
after a `«` (`?«42`: the `?`, then 42 typed). The five benchmarks run from the shell, with a 10%
cycle guard. Stage 4b has `int_i6a`, `int_i6b` and `int_o23` (with this board's addresses),
`int_pins` and `int_sleep` in part (this board's pins), and PEEK, POKE and CALL with a few
bytes of machine code.

## Plan

| Stage | Adds | Ken's sessions |
|---|---|---|
| 1 (done) | The prompt, the store, LIST, RUN, NEW, SAVE, LOAD, SYSTEM | `int_i0a`, `int_i0b` |
| 2 (done) | Expressions, `PRINT`, `LET`, variables, `CLR`, `ABS`, `SGN`, `RND` | `int_i1`, `int_i1err`, `int_i2b` |
| 3 (done) | `GOTO`, `IF`, `FOR`/`NEXT`, `GOSUB`/`RETURN`/`POP`, `CON`, `TRACE`, `RUN n` | `int_i2b2` to `int_i3b`, `int_tok`, `int_o25`, `int_goto_err` |
| 4a (done) | Arrays, strings, `DIM`, `INPUT`, `TAB`, `DSP`, `LEN`, `ASC` | `int_i4`, `int_i5a`, `int_i5aerr`, `int_i5b`, `int_i5bt`, `int_input`, `int_o22`, `int_o24`, `int_o36`, `int_fn` |
| 4b (done) | `PEEK`/`POKE`/`CALL`, `PINS`/`PINMODE`, `SLEEP`, `AUTO`/`MAN`/`DEL`, `HIMEM:`/`LOMEM:` | `int_pins`, `int_i6a`, `int_i6b`, `int_o23`, `int_sleep` |
| 5 (done) | The five benchmarks, with a 10% cycle guard | `int_i7` |
| 6 (done) | Ken's caches for variables and branch targets: the sieve 44% faster | The five benchmarks; a test that the caches forget what changes |

Graphics (`GR`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `SCRN`) and `PDL` are left out: there is no screen.

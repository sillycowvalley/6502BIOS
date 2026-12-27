# int: Integer BASIC

`int` is Integer BASIC for the Hopper 6502 SBC v2, after Steve Wozniak's for the Apple II, with
the rules of Ken's `/usr/bin/int` in TTLSim (`Ida/Documentation/Ken_Int_Project.md`). It is
written fresh in Hopper Assembly from Apple's manual and Ken's notes: nothing of the Apple ROM
or its disassembly is copied.

One source, two builds:

| Program | Processor | Size | Working memory | Speed beside the original |
|---|---|---:|---:|---:|
| Apple II, 1977 | 6502 | 5,157 bytes | 480 bytes | 1 |
| `int6502.asm`, the fair fight | 6502 | 5,147 bytes | 512 bytes | 5.5 x |
| `int.asm`, today's processor: this is `int` in `/bin` | 65C02 | 5,011 bytes | 512 bytes | 5.8 x |

Programs written for the Apple II run unchanged, but for those that draw: `GR`, `COLOR=`, `PLOT`, `HLIN`,
`VLIN`, `SCRN(`, `PDL(`, `PR#` and `IN#` are not here, as there is no screen but the terminal and no paddles.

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
  line leaves. A line holds up to 178 characters.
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
| `INPUT ["prompt",] v [, ["prompt",] v]...` | Reads numbers (after `?`, or the prompt) and strings (a line each, no `?`); several numbers may be replied on one line, separated by commas. After a reply that is not a number, `*** SYNTAX ERR` and `RETYPE LINE`, that line is asked for again |
| `TAB n` | Moves to column `n` (1 to 255) of the line, forward or back, over what is there |
| `VTAB n` | Moves to line `n` (1 to 24) of the screen, in the same column |
| `TEXT` | Does nothing: the terminal shows only text |
| `DSP v`, `NODSP v` | Reports `#line V=value` whenever a running program sets `v`, for as many variables as you like; not what `NEXT` adds (Ken's rule) |
| `POKE a, v` | Writes `v` (0 to 255) to address `a` |
| `CALL a` | Runs the machine code at `a`, which returns with `RTS` |
| `PINS mask, bits` | Each GPIO pin (0 to 15) in `mask` is written its bit of `bits` (Ken's addition) |
| `PINMODE mask, outputs` | Each pin in `mask` is made an output (its bit set) or an input (Ken's addition) |
| `SLEEP n` | Waits `n` hundredths of a second (Ken's addition) |
| `AUTO n [, step]` | Numbers the lines typed: the prompt is the next line's number (10 apart without a step). `MAN` or Ctrl+C ends it |
| `DEL n [, m]` | Deletes line `n`, or lines `n` to `m` |
| `HIMEM: a` | Moves the program's end to `a`, before a program is there (`NEW` first) |
| `LOMEM: a` | Moves the variables' start to `a`: the variables are forgotten |
| `LIST [n[,m]]` | Lists the program, line `n`, or lines `n` to `m`: numbers right-aligned in five columns |
| `RUN [line]` | Forgets the variables and runs the program from its first line (or that line) |
| `CLR` | Forgets the variables |
| `NEW` | Empties the program |
| `SAVE name` | Writes the program to a text file, as LIST shows it |
| `LOAD name` | Replaces the program with the file's lines. At a line it cannot take it stops: the error, and `STOPPED AT` the last line number it read. The lines before it are kept |
| `SYSTEM` | Back to the shell (Ken's addition) |

Functions too: `PEEK(a)` (the byte at `a`) and `PINS(n)` (pin `n`, 1 or 0).

**Addresses.** An address above 32767 is written as a negative number, as on the Apple II:
`-1` is 0xFFFF and `-8192` is 0xE000. `PEEK` reads the whole 64K. Programs written for an Apple also `POKE` and `CALL`
what is not there:

| Statement | What happens |
|---|---|
| `POKE` below `0xF0` in zero page | Nothing: it is the BIOS's and `int`'s. The VIA is at `0xF0`-`0xFF`: `POKE 241,1` writes port A |
| `CALL` of zero page, or from `0xE000` (`CALL -8192` and up) | Nothing: the Apple's Monitor was where the BIOS is |
| `PEEK(-16384)`, `POKE -16368,0` | The Apple's keyboard: the last key typed, with bit 7 set, until the `POKE` (`int` only, not `int6502`) |
| `CALL -936` | Clears the screen (`int` only) |

`POKE` into the rest of the memory below `int` (`0x0100`-`0x0AFF`) does write there. It is the BIOS's, so a program that
pokes characters into the Apple's screen memory (1024 to 2047) can stop the board.

`HIMEM:` and `LOMEM:` are the start of a 256-byte page (the start of the one the address is in), stay inside
the workspace ([Memory](#how-it-is-built)), and may not cross the program (`*** MEM FULL ERR`).

**Words and names.** Statements may be joined with `:`. Most words may run on into what follows, as on the Apple II:
`FORI=1TON`, `IFA=BTHENC=0`, `REMARK` (`REM ARK`), `LETB=4`. `NOT` and the words from `TAB` to `NODSP` in the table of
words (`PRINT`, `GOTO`, `DIM`, `POKE` ...) must end where their letters do: `PRINTX=3` sets `PRINTX`, and `DELAY`, `NOTE` and `TABLE`
are names. A word may be a name where an assignment says so: `DEL=1`. LIST puts no blank after a `:`. Blanks in a
number do not count: `10 000` is 10000.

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
- A sum may come to -32768, as on the Apple II, but that can only be added to, compared and stored: printing it is
  `*** >32767 ERR`.
- `ABS(n)`, `SGN(n)` (-1, 0, 1) and `RND(n)`: 0 to n-1 for `n` above 0, `n`+1 to 0 below 0, and
  `*** >32767 ERR` for 0. The numbers are Ken's xorshift, started from the clock at `RUN` and `CLR`: each run gets
  others.

**Variables.** A name is a letter, then letters and digits, as many as fit on the line, all of them counted.
`AND`, `MOD`, `OR`, `STEP` and `THEN` may not appear in a name, and a name may not start with one of the words that may
run on (`FOR`, `IF`, `END`, `LET`, `REM`, `NEXT`, `INPUT`, `DSP`, `TRACE`, `TEXT`). A variable is made on its first mention,
worth 0. There is room for 127 names (`A`, `A(` and `A$` are three); a line that has one more is `*** MEM FULL ERR`. A
name keeps its place until `NEW`, so `SAVE`, `NEW` and `LOAD` get back those no longer used.

## Arrays and strings

An array is one-dimensional: `DIM A(10)` gives `A(0)` to `A(10)`, all 0; `A` and `A(` are two
variables. An array must be DIMmed before it is used. DIM of a name made already is
`*** DIM ERR`, except the last array or string made, which DIM makes again, empty, where it is.

A string has the room DIM gave it (1 to 255) and a current length. `A$(i)` is the string from character
`i`, `A$(i,j)` characters `i` to `j`. `A$ = "HELLO"` sets it; `A$(i) = ...` puts the copy from
character `i` and ends the string there (`A$(1) = "J"` leaves `J`). Strings are compared with
`=`, `#` and `<>` (1 or 0), and measured with `LEN(A$)` and `ASC(A$)`; they are never part of
arithmetic. A character's code has bit 7 set, as on the Apple II: `ASC("A")` is 193. A string used without a DIM has room
for one character.

## Errors

`*** <message> ERR`, a new line and a bell, then `STOPPED AT <line>` if a program was running, then the prompt. The
message follows whatever is on the line already (`#210 *** >32767 ERR` under TRACE).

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
| `RETYPE LINE` | (printed bare, after the error) an INPUT reply that is not a number |
| `MEM FULL` | An array, a string or a line that does not fit, too many names, or `HIMEM:` and `LOMEM:` where they cannot be |
| `TOO LONG` | A line of more than 178 characters, or more than 255 bytes once tokenized; parentheses too deep ([Limits](#limits)) |
| `NO FILE` | LOAD of a file that is not there (Ken's message) |
| `DISK` | SAVE could not write all of the file, or LOAD could not read it (ours) |

Of two errors in one expression, the first one met is reported.

## Limits

| | Apple II | `int` (both builds) |
|---|---:|---:|
| FOR loops open at once | 16 | 16 |
| GOSUBs open at once | 16 | 16 |
| Parentheses in parentheses: `(((1)))` | 12 | 17 |
| The same with work waiting at each: `1+2*(1+2*(1))` | 8 | 14 |
| `A(A(A(1)))` | 8 | 19 |
| `IF 1 THEN IF 1 THEN ...` | 12 | 15 |
| `-` after `-`, `NOT` after `NOT` | 26, 24 | 22, 22 |
| Characters in a string or a REM of a program line | 129 | 178 |
| Statements `A=1` on a line | 24 | 42 |
| Statements typed without a line number | 1 | 25 |
| Characters in an INPUT reply | 250 | 178 |
| Characters in a string: DIM takes, and it really holds | 255, 250 | 255, 255 |
| Characters in a name | 123 | 172 |
| Variables | as memory allows | 127 |
| Line numbers | 0 to 32767 | 0 to 32767 |

One past a limit is an error in `int`, always, with the program and the variables as they were (but a line that no longer
fits is gone, as on the Apple II). The original's limits are mostly errors too. A few are not caught: on the emulated 6502 it stops
answering after 25 `NOT`s or 13 of `1+(`, and crashes when a string passes 250 characters.

## How it is built

| Part | File | What it does |
|---|---|---|
| Program | `int.asm`, `int6502.asm` | The two builds: the defines, and `Interp.Start` |
| State | `Basic.asm` | Zero page, the tables at the top of memory, the tokens, the table of words, the priorities |
| Console | `Console.asm` | The line reader, output, numbers, errors |
| Tokenizer | `Tokens.asm` | Typed line to line record, checking the syntax |
| Store | `Store.asm` | Finding, inserting and deleting lines; LIST, DEL, HIMEM:, LOMEM: |
| Variables | `Vars.asm` | Their places, CLR, DIM |
| Evaluator | `Eval.asm` | Expressions and the arithmetic |
| Run loop | `Interp.asm` | The prompt, the run loop, the statements that are short |
| Flow | `Flow.asm` | GOTO, GOSUB, IF, FOR, NEXT, RUN, CON, INPUT: places in the program |
| Strings | `Strings.asm` | String operands, assignment, comparison, LEN, ASC |
| Board | `Board.asm` | POKE, CALL, PINS, PINMODE, SLEEP, AUTO |
| Files | `Disk.asm` | SAVE and LOAD |

**Memory.**

| Address | What |
|---|---|
| `0x1B`-`0x1F`, `0x59`-`0xB3` | Zero page |
| `0x0B00` | `int` |
| The page after it to `0xD7FF` | The workspace, 47,360 bytes (`int6502`: 47,104): arrays and strings up from LOMEM; the program, the names and the values down from HIMEM |
| `0xD800`-`0xD9FF` | The 512 bytes of working memory: the typed line and its tokens (333), and the open FORs, GOSUBs and CON (179) |

As on the Apple II the program's lines lie in order with no links: entering a line is a memory move.

**A line record** is `[length][line low][line high][tokens][EOL]`, the line number's high byte with bit 7 set. After
the last line is one more record, of length 0, with the number `0xFFFF` and the token `NoEnd`: a search always stops
there, and a run that gets there reports `NO END`, with no test for either in the loops. The typed line is a record of
length 0 too. Its tokens are written over the characters they are made from, so it needs one buffer, not two.

**Tokens.** A byte below `0x80` is a word's place in one table, `Words`. A byte with bit 7 set is a [variable's number](#a-variable-is-a-number),
or a character of a text. A number is stored in binary: the token `Num` and two bytes.

**One table for all the words.** `Words` holds each word's letters, the last with bit 7 set, and after them the codes of
what may follow it: `FOR` is a number variable, `=`, an expression, `TO`, an expression, a STEP. The tokenizer, LIST and
the syntax check all read it; the error messages are at its end. The words from `(` to `SLEEP` all begin with an
expression, which is not written in the table: the run loop works it out before it goes to the word's code.

**Expressions** are evaluated by precedence climbing on the processor's own stack: an operator that binds tighter than
the one before it keeps that one and its value on the stack while its right side is worked out. When the right side is
a variable or a number and nothing after it binds tighter, as nearly always, the stack is not used at all.

**Places.** Where a loop, a GOSUB or CON goes back to is a record and a token in it, in one table: 1 to 16 are the
FORs', 17 to 32 the GOSUBs', 33 is CON's.

**Errors** set the stack pointer back to where it was when `int` started and go to the prompt, from anywhere.

**Files.** A saved program is text: SAVE is LIST sent to the file, and LOAD enters the file's
lines as if they were typed (a line without a number is `*** SYNTAX ERR`).

**Small code.** Both builds define `SMALLCODE`: the IDE's assembler packs the whole program as one piece
([Assembler.md](../../../Docs/Assembler.md#small-code)). It takes `int.asm` from 5,564 bytes to 5,011, 10% less, at no cost in speed.
`int6502.asm` adds `CPU_6502`, which has the assembler write the 65C02's instructions as the 6502's: 136 bytes more, counting the
Apple's keyboard and `CALL -936`, which it leaves out (49 bytes).

### A variable is a number

The tokenizer gives each name the next number, `0xFE` and down, the first time it meets it in a line typed. The line holds that
number in place of the name. The value is at twice the number in the page below HIMEM, so nothing is looked for when the
program runs. An array's or a string's value is where DIM put it. The names are kept once, in the order of their numbers, for
the tokenizer, LIST and DSP. Only the names a program has take memory: 2 bytes for the value, 1 and the letters for the name.

**Changing a line leaves nothing dangling.** Lines may be typed in any order, and changed at any time. The number belongs to the
name, not to the line that sets it, so `A` is the same number in every line, whichever was typed first. It stays `A`'s until `NEW`,
even when no line uses `A` any more. Here line 10 is typed again, with another variable:

```
>10 LET A=2
>20 PRINT A
>30 END
>10 LET B=3
>LIST
   10 LET B=3
   20 PRINT A
   30 END
>RUN
0
```

`B` gets a number of its own, and line 20 still means `A`. Nothing sets `A` now, so it is 0, as is every variable at `RUN` until it
is set.

### A GOTO finds its line once

The first time it runs, the line's address takes the place of the number in the GOTO, GOSUB or THEN itself, and from then
on the jump is direct. Line numbers end at 32767, so bit 15 is free to say which of the two is there: set, it is an address
([how 15 bits are enough](#how-15-bits-reach-64k-of-memory)).

**The addresses are there only while the program runs.** Before the `>` prompt comes back, and before LIST, SAVE or DEL, a
routine goes through every line and puts the numbers back (`Unlink`, in `Store.asm`). So a line is always typed,
changed or deleted in a program that holds only line numbers, and the next `RUN` finds the lines again, where they are then.

| What you do | What the GOTO does |
|---|---|
| Change the line it goes to | Goes to the new line of that number |
| Add or delete other lines | Finds its line where it is now |
| Delete the line it goes to | `*** BAD BRANCH ERR`, and `STOPPED AT` the line the GOTO is in |
| Give the line another number | The same error: a GOTO is not renumbered, on the Apple II either |
| `GOTO 100+10*X`, `GOTO X`: a computed GOTO | Works the number out and looks for the line every time. No address is kept, as the next may be another line |

### How 15 bits reach 64K of memory

The top bit of the two bytes is taken, which leaves 15 for an address, and 15 bits count to 32K, not 64K. They only have
to reach 32K: the 32K that end at HIMEM, `0x5800`-`0xD7FF`, as the
program is always at the top of the workspace. Before it is stored, an address is moved up by a fixed number of pages (`shift`,
`0x28` of them), which takes those 32K to `0x8000`-`0xFFFF`, where the top bit is always set; a jump takes the pages off again. Only a
program longer than 32K has lines below that. A jump to one of those keeps its number, and looks for the line every time: slower,
but right. With HIMEM: lower, the 32K and `shift` move with it.

This is the sieve while it runs. Its `18 GOTO 15` holds `0F 00`, line 15, until it has run once, and then `72 FF`: `0xFF72`, less
`0x2800`, is `0xD772`, where line 15 is.

![The memory map while sieve.int runs, and the two bytes of its GOTO 15 before and after](../../../Docs/Infographics/Int_Memory_Map.png)

### Whose ideas

Michael, whose board this is, asked the questions that shaped it:

| Michael's idea | What came of it |
|---|---|
| "Why the hell are our tables so enormous!?" | 3,328 bytes of tables became 512, and Woz's 480 became the mark to aim at |
| Remember only the lines that are jumped to, not all of them | The 768-byte table of line addresses went. Of two ways to do it Michael picked the address in the GOTO itself. It costs 136 bytes of code, and the sieve takes 40% fewer cycles than with no memory of lines at all |
| Line numbers end at 32767, "so the top bit is free" | A GOTO holds a number or an address in the same two bytes: a program is no longer for it ([how 15 bits are enough](#how-15-bits-reach-64k-of-memory)) |
| Keep lines at even addresses, and store half the address | Not used. It would let the bit work for any address, but every other line would be a byte longer, and moving the address by whole pages does the same in about 10 bytes of code |
| Two builds of one source: the fair fight, and the reasonable today version | `int6502.asm` and `int.asm`, and `CPU_6502` in the assembler |
| Woz ended one routine in the middle of another: have the assembler do it | The packer's shared endings, single calls and shared data: 10% off `int`, and there for every other program |

## Differences from the Apple II

| Apple II | Here | Why |
|---|---|---|
| Graphics, `SCRN(`, `PDL(`, `PR#`, `IN#` | `*** SYNTAX ERR` | There is no screen but the terminal, and no paddles or slots |
| SAVE and LOAD to cassette, no name | A text file with a name, in lower case | The board has a disk (Ken's rule); its names are lower case (Ken keeps the case typed) |
| No way out (it was the machine's system) | `SYSTEM` and Ctrl+D | The shell is there (Ken's rule) |
| `FOR`, `INPUT`, a second statement and others are refused at the prompt | Every statement may be typed there | Nothing is in the way of it |
| LIST wraps at 32 columns, and `PRINT ,` starts a new line after 5 columns | No wrap | That was the Apple's 40-column screen (Ken's rule) |
| A keyword's blanks set per keyword | A blank before a keyword that starts with a letter, after one that ends with one | Ken's rule |
| `PRINTA`, `GOTOA`, `GO TO`, `P R I N T` are the words | The first two are names, the others `*** SYNTAX ERR` | So names like `PRINTER` may be used |
| A name may not have `TO` in it | It may | |
| `A` and `A(0)` are one variable | They are two, and an array is DIMmed first | |
| `HIMEM:` with a program in memory | `*** MEM FULL ERR`: `NEW` first | The program is at the top |
| Comparing numbers more than 32767 apart is `*** >32767 ERR` | The right answer | |
| A program can read BASIC's own pointers (`PEEK(76)`) | They are not there | Zero page is this machine's |
| Delay loops | Some 80 times shorter: a clock 14.4 times faster, and 5.8 times fewer cycles. `SLEEP` waits a time | |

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

The Apple II's own Integer BASIC (Steve Wozniak, 1977) and `int` on the same emulated processor, running the same five
listings with the same output. The cycles are those spent in the interpreters, without the console's and the
BIOS's:

| Listing | Apple II | 6502 build | | 65C02 build | |
|---|---:|---:|---:|---:|---:|
| `sieve.int` | 2,634,771,990 | 352,799,083 | 7.5 x faster | 333,811,142 | 7.9 x faster |
| `fibo.int` | 39,709,693 | 7,655,163 | 5.2 x | 7,275,590 | 5.5 x |
| `mandelbrot.int` | 709,307,603 | 127,543,411 | 5.6 x | 122,374,388 | 5.8 x |
| `nrl.int` | 73,218,270 | 13,541,899 | 5.4 x | 12,935,155 | 5.7 x |
| `crunch.int` | 642,293,048 | 144,327,412 | 4.5 x | 137,567,114 | 4.7 x |
| Middle (geometric mean) | | | 5.5 x | | 5.8 x |
| **Size** | 5,157 bytes | 5,147 bytes | even | 5,011 bytes | 146 smaller |
| **Working memory** | 480 bytes | 512 bytes | 32 more | 512 bytes | 32 more |

- **What is counted.** The BASIC, not the system under it, on both sides. The original's 5,157 bytes are `0xE000`-`0xF424` of
  its ROMs, without the floating point, mini-assembler and Sweet 16 after it. The Monitor's code that prints,
  reads keys and draws for it is not counted, as the BIOS's is not in `int`'s.
- **They are not the same list of statements.** The original has the graphics, paddle and cassette ones; `int` has files, `PINS`,
  `PINMODE`, `SLEEP`, `SYSTEM`, lower case typed, and more at the prompt. That is why the sizes are called even, and no more is made of them.
- **Working memory** is the fixed memory each needs besides zero page and the stack: the original's input line, and its tables of
  FORs and GOSUBs; `int`'s two pages. Zero page is 161 bytes there and about 70 here.
- **The stack.** `int` works out expressions on the processor's stack, down to about 210 bytes at its deepest; the original keeps
  them in zero page, and its stack goes 27 deep.
- **Where the lead is smallest** is printing: numbers 1.7 x, `TAB` 1.5 x, `PRINT` with commas 1.2 x. FOR, GOSUB and strings are 3.5 to 6 x.
- **Who did the packing.** Woz did it by hand, with a pencil. Here an assembler tries many thousands of orders of the code and keeps
  the smallest; without that `int.asm` is 5,564 bytes.

## Tests

`tests/Hopper6502.Bios.Tests/IntTests.cs` drives `int` on the emulated board through its
console. Its sessions follow Ken's `int_` sessions (TTLSim, `Ida/Samples`), written as Ken
writes them: the console as it should read, every line after a `>` being typed, and an INPUT reply after a `«`
(`?«42`: the `?`, then 42 typed). Left out are `int_o25`'s `PRINT 4: SAVE X` and `int_imm`'s `NEXT I: LIST`, which Ken
refuses after a `:` and `int` runs. What this `int` and Ken's both do is in the sessions the two repositories
share, `tests/TestData/int_shared` (its README has the format), played by `IntSharedTests.cs`. Both builds run every session. Neither may be as large as the original's 5,157 bytes, and the
five benchmarks, run from the shell, have a 10% cycle guard.

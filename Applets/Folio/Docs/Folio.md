# folio: the Folio language

Folio is a small language for the board, typed a function at a time at its own prompt. Each
function is compiled at once into one page of VM code, and the program is saved at once. The
program is one file, the *image*: a VM program that `vm` runs, with the source, the names and the
globals after its code. The design is in
[VMLanguage.md, section 7](../../../Docs/Research/VMLanguage.md#7-the-chosen-design-a-live-page-image-with-tasks).

The compiler runs on the board only. It is `folio` in `/bin` (12,495 bytes).

| File | What it is |
|---|---|
| `folio.asm` | The program: the prompt, its commands, the console, the error messages |
| `Lexer.asm` | The tokens and the keywords |
| `Names.asm` | The globals, the functions, a function's arguments and locals |
| `Compile.asm` | One function: its frame, its statements, its strings |
| `Expr.asm` | Expressions: values held until they are used, then pushed |
| `Flow.asm` | Conditions, branches, `if`, the loops, `break` |
| `Tasks.asm` | `start`, `wait`, `yield`, `pin` |
| `Files.asm` | `load`, `edit`: text files in and out of the image |
| `Image.asm` | The image file: saved, loaded |
| `Samples/*.fol` | The benchmarks in Folio, as typed at the prompt |

## A session

```
/ $ folio demo
folio: demo, 0 functions
> var total : word
> def square(n : word) : word
.   return n * n
. end
square: 9 bytes
> def main
.   var i : word
.   i := 7
.   total := square(i) + 1
.   total += 1
.   print "square ", i, " = ", square(i), "\n"
.   print "total ", total, char 33, "\n"
. end
main: 97 bytes
> run
square 7 = 49
total 51!
folio: demo, 2 functions
> quit
/ $ demo
square 7 = 49
total 51!
```

## At the prompt

| Typed at `> ` | Does |
|---|---|
| `var a, b : type` | Globals, in the globals page (256 bytes). The image is saved |
| `def name(a : type, ...) : type` | A function. Its lines follow at the `. ` prompt, up to its `end`. The arguments and the type are optional. It is compiled and the image saved: `name: N bytes` |
| `task name` | A task: its lines follow as for a `def`, up to its `end` |
| `declare name(a : type, ...) : type` | A function that is not written yet, so others can call it before its `def` (two functions that call each other): `name: declared`. Its `def` must then have the same arguments and type. `run` waits until every declared function has its `def`; the image run by its name stops at a call to one |
| `def` or `task` with a name already there | Replaces only that function or task (a def stays a def, a task a task). If the new one does not compile, the old one stays. Its arguments (their number or sizes) or its type may change only while no other function or task calls it: else `f: arguments changed; called by g, h`, and the old one stays |
| `forget name` | Takes away a global, a function or a task that no other function's source uses: `name: forgotten`, and the image is saved. A function leaves its place (its ID) empty, and the next new `def` or `task` takes it; a global's bytes, or a task's, come back when they are the last in use. Also in a `load` file |
| `list name` | The function's source, as typed |
| `list` | Every global, and the first line of every function |
| `load file` | Compiles every `var`, `def` and `task` in a text file, as if typed, and says each: `name: N bytes` for a `def` or `task`, `name: var` for each global, or the error (a `var` line's names its first variable and line 1; an error does not stop the rest). The file is read to its first 0 byte, so the image itself (`load demo` for `load demo.fol`) gives an error, not a hang. The image is saved once, at the end |
| `edit name` | The function's source in EDIT (a new name starts as `def name` and `end`); when EDIT ends, `folio` comes back and takes it in |
| `run` | Saves, sets the globals to 0, then the shell runs `vm name -k` (the globals kept), then `folio name -k` again (also after Ctrl+C) |
| `quit` | Back to the shell |
| Any other line: a statement | Runs at once: `print square(7)`, `hello`, `[p] := 0`. A block (`if`, `for`, `while`, `repeat`, `forever`) reads its lines at `. ` to its `end`. The image is saved, then the shell runs `vm name -f N -k` and `folio name -k` again, as for `run`; the globals are kept from one statement to the next. An error says so (a block's with its line) and nothing runs |
| Backspace or Delete | Takes back a character |
| Ctrl+C | Abandons the line, or the function being typed |

`run` starts `main`; with no `main`, the first function defined (still there). The image has the VM flag, so
the shell also runs it by its name.

A statement at the prompt is compiled as the body of a hidden function: no name, no arguments, no
type, its locals its own (`var` inside a block). It is saved in the image after the functions, as
one more (ID: the number of functions), and `vm name -f N` runs it alone. It is never listed or
counted, `forget` and the checks for callers never see it, and `folio` leaves it out when it reads
the image, so the next new `def` takes its ID. `var` typed at the prompt is still a global. From
the Enter to the output of `print square(7)` is 301,055 cycles, and back to the prompt 755,385
(`FolioTests.AStatementAtThePromptRunsAtOnce`).

The globals are kept from one statement to the next: `total := 5`, then `print total`, prints 5.
They live in Folio's globals page, RAM `0x0400`-`0x04FF` (`Address.FolioGlobals`): statements and
`run` run with `vm name -k`, which starts the program's globals as that page holds them and copies
them back when it ends. Folio sets the page to 0 when it starts afresh (`folio name`, not when it
comes back after a statement, `run` or `edit`: it is then `folio name -k`), on `load`, for a new
`var`'s bytes, and before `run`, so `run` starts from 0 and what it leaves is kept. Another program
may use the page in between (GIBL keeps its stacks there): start `folio` afresh then.

## Files: load and edit

The samples are in `/usr/src/folio` once Install /usr has run (`Samples/*.fol`): `cd /usr/src/folio`,
`folio sieve`, `load sieve.fol`, `run`. A file for `load` is what would be typed at the prompt:
`var`, `def` and `task`, each `def` and `task` up to its `end`; `;` lines are comments.

`edit name` writes the source to `folio.tmp` in the current folder, then the shell runs
`edit folio.tmp` and `folio image -e name`. With `-e`, `folio` reads `folio.tmp` back and deletes it at
once, so no file is left behind. If the text is as it was: `name: no change`. Otherwise it is
compiled as a `load` of that file: `name: N bytes` (`name: var` for a global), or its error (the old version then stays).

| A new name on the first line | What happens |
|---|---|
| Not in use, and no other function calls or starts the old name | A rename: the function keeps its place (its ID) with the new name and the edited text; the old name is gone |
| Taken (a function or a global) | `name taken: new`; nothing changes |
| The old name is still called or started by another function | `still called: old`; nothing changes |
| The text does not compile | Its error; the old function stays as it was |

Only the words of the code count as a call: a name in a string, a character or a comment does not.

## The language

| Part | How it is written |
|---|---|
| Types | `byte` (0-255), `char` (-128-127), `word` (0-65535), `int` (-32768-32767), `ptr` (an address, 0-65535) |
| Globals | `var count : word` at the prompt |
| Locals | `var p, k : ptr` anywhere in a function; they last to its end |
| Assignment | `x := e`, `x += e`, `x -= e` |
| Memory | `[p]` is the byte at `p`; `[p] := e` writes it. `word [p]` is the word at `p`, the low byte first, `word [p] := e` writes it; `int [p]` the same, signed. `p + 2` is two bytes on, not two words. `alloc n` is a new block of n bytes (0 if there is no room); `free p` gives it back |
| Choices | `if c then` ... `else if c then` ... `else` ... `end` (`then`, `else if` and `else` may be left out; one `end` for the whole chain) |
| Loops | `while c` ... `end`; `repeat n` ... `end`; `forever` ... `end`; `for v in a .. b` ... `end` (a to b inclusive, none when a > b), `for v in a .. b by s`; `break` leaves the loop it is in |
| Conditions | `= <> < <= > >=`, `and`, `or`, `not`, brackets: `not (a < b or c = 0)`; an expression alone is true when it is not 0. `x := a < b` gives 0 or 1 |
| Output | `print "text", n, char c`: strings, numbers in decimal (signed for `int` and `char`), characters |
| Calls | `f(a, b)` as a statement, or in an expression when `f` has a type; `f` alone with no arguments |
| Tasks | `start name` starts a task; in a task, `wait 500 ms`, `wait key`, `wait pin 3 = 1` and `yield` let the others run |
| Keys and pins | `key` is the next character typed (it waits for one); `pin 0 out`, `pin 0 in` set a pin's direction, `pin 0 := 1` sets it; `pin 3` in an expression is its level, 0 or 1 (`pin (i + 1)` for a pin worked out) |
| Return | `return e` (a function with a type), `return` (one without) |
| Expressions | `+ - * / %` with the usual precedence, `-e`, brackets; a string is its address (a `ptr`) |
| Numbers | `42`, `0x2A`, `'A'`, `'\n'` (also `\t`, `\0`) |
| Comments | `;` to the end of the line |
| Names | Up to 15 letters, digits and `_`, a letter first. Case matters |
| Blocks | Each ends with `end`, alone on its line. A statement is one line |

| Rule | Why |
|---|---|
| `/`, `%`, `<` and the others are signed when either side is `int` or `char`, else unsigned | `int` and `char` are the signed types |
| `and` binds before `or`; `not` takes the comparison or the bracket after it (`not i >= 0`, `not (a or b)`). A bracket that holds a comparison, `and`, `or` or `not` is a condition; any other starts an expression: `(a + b) * 2 > c` | |
| A byte is read as a word from 0 to 255, a `char` from -128 to 127 (`CHARW`); into a byte goes the low byte | |
| A sum or difference going into a byte is a byte sum (`ADDB`) | The low byte is the same |
| `for` counts up: its step is positive. A loop that steps past 255 (a byte) or 65535 never ends | The test is `v <= b` after the step |

## Tasks

A task is written as a `def` with `task` in its place: no arguments and no type. `start name` adds
it to the tasks vm runs (`START`); each runs until it waits, then the next one runs, in turn. Its
body ends with `STOP`, and so does a `return` in it. When the program has tasks, `main`'s start ends
with `STOP` too, so the tasks run on after `main` ends; the program ends when the last task does, or
on Ctrl+C. A program with no tasks ends with `main`, as before.

| Rule | How folio keeps it |
|---|---|
| `wait` and `yield` only in a task's own body | Anywhere else: `only in a task`. A task has no frame, and each statement leaves nothing on the stack, so it may wait between any two |
| A task keeps nothing on the stack | Its `var`s are in its own bytes of the globals page (two tasks may each have a `c`), and so are the hidden counters and bounds of its `for` and `repeat` loops. Redefined, it keeps its bytes while its variables fit them (or grows in place when its bytes are the last in use), else it moves above the others; bytes at the end that no one uses any more are given back. `repeat` in a task is a `for` on its own hidden counter |
| A task is started, not called | `t()` or `t` in an expression: `a task, not a function: t`; `start f` for a def: `not a task: f` |
| At most 7 tasks | With `main`, the 8 vm runs at once. An 8th: `too many tasks` |
| Functions a task calls | Run to their end without waiting, as any function |

`wait N ms` takes N up to 32767. `wait pin P = L` takes numbers: the pin (0-31; 16-31: the v3 board's GPIO card) and the level (0
or 1).

A sample of each: `Samples/Tasks.fol` (three tasks at once), and `Sieve.fol`, `Fibo.fol`, `Mandel.fol` and
`Crunch.fol`, the benchmarks of
[Benchmarks/README.md](../../../Benchmarks/README.md#the-same-work-in-several-languages).

## The code it makes

The instructions are the ones a hand writer would pick ([VMOverview.md](../../VM/Docs/VMOverview.md)).
A constant, a local or a global is not pushed until it is known how it is used.

| Folio | VM code |
|---|---|
| `t := b` (word locals) | `PUSHLW 6`, `POPLW 0` |
| `l := n / k`, then `if l = 0` (`l` read at once) | `PUSH2LW n k`, `DIVW`, `STLW l` (stored and kept), `ORB`, `BNZF` |
| `t += 1`, `k += 1` (locals) | `INCLW 0`, `INCLB -2` |
| `k += prime`, `t += e` (word locals) | `ADDLL k prime`; e, `ADDLW 0` |
| `g := a * 3`, `x * 2` | `PUSHLB 7`, `PUSHB0`, `MULIB 3`, `POPGW 0`; `DUPW`, `ADDW` |
| `a * a` (a local word) | `PUSHLW a`, `SQRW` |
| `n / 2` (`n` an `int`) | `PUSHGW 0`, `DIVIB 2` |
| `2 + 3`, `10 - 2 - 3` | Worked out by folio: `PUSHW 5` |
| `fibo(n - 1)` (`n` a byte argument) | `PUSHLB 5`, `PUSHB1`, `SUBB`, `CALL fibo`, `DROPB` |
| `[p] := 1`, `[p]` (`p` a local) | `WRITEBL p 1`; `READBL p` |
| `word [p + 2] := e`, `word [p]` | p + 2, e, `WRITEW`; p, `READW` |
| `if n <= 1 then` (`n` a byte) | `PUSHLB 5`, `PUSHB1`, `LEB`, `BZF` (past the body) |
| `if [p] then`, `if l = 0 then` | `READBL p`, `BZF`; `PUSHLW l`, `ORB`, `BNZF` |
| `if l <> 1 then`, `if l * k = n then` (words) | `PUSHLW l`, `PUSHW1`, `BEQWF` (past the body); `PUSHLW l`, `PUSHLW k`, `MULW`, `PUSHLW n`, `BNEWF` |
| `for k in a .. last` (local words) ... `end` | k := a, `BGTLF k last` (none), the body, `NEXTLW k last` (k += 1, back while k <= last) |
| `for k in a .. last by s` (local words) | The same with `STEPLL k s last` (k += s, back while k <= last) |
| `for k in 2 .. 500` (a local word) | 500 into a hidden local first, so the step and test is `NEXTLW` too |
| `for y in -12 .. 12` (an `int`) | `INCLW y`, `PUSHLW y`, `PUSHW 12`, `LEI`, `BNZR` |
| `while n < 16` ... `end` | `BRAF` to the test, the body, then the test: `PUSHLB n`, `PUSHB 16`, `LTB`, `BNZR` |
| `repeat 10` ... `end` | A hidden byte from 1: the body, `INCLB c`, `PUSHLB c`, `PUSHB 10`, `LEB`, `BNZR` |
| `print "text"` | `PUSHF offset` (the text is after the function's code), `POPZW STR`, `SYSCALL PrintString` |
| `x := pin 3` | `PUSHB 3`, `POPA`, `SYSCALL PinRead`, `PUSHA`, the store |
| `print " "`, `print "\n"` | `PUSHB ' '`, `POPA`, `SYSCALL PrintChar`; `SYSCALL PrintNewLine` |
| `print n` | n, `PUSHW0` (or the sign for an `int`), `POPZQ TOP`, `SYSCALL LongPrint` |
| `f(a, b)` | `PUSHW0` (its value, if it has a type), a, b, `CALL f`, the arguments dropped |
| `return e` | e, `POPLW` (the word above the arguments), `BRAF` to the end: locals dropped, `LEAVE`, `RET`. With no locals, `LEAVE`, `RET` in place |

A function's frame: `ENTER` its locals' bytes; the locals from `BP+0` down (with the hidden ones
`for` and `repeat` use); the arguments from `BP+5` up, the last one nearest; above them, for a
function with a type, the word its value goes in. A function's code and strings fit one page: at
most 255 bytes, so every branch reaches.

## Speed

The benchmarks in Folio (`FolioTests`: typed in and run on the emulated board at 14.7456 MHz,
cycles from the Enter to the next prompt), beside the same programs written in VM assembly by
hand (`Applets/VM/Samples`), built with `vasm` and run on the same card:

| | Folio | By hand (`.vma`) | Folio against it | Against assembly | Its code |
|---|---:|---:|---:|---:|---:|
| Sieve | 71,267,666 | 71,267,697 | 1.00 x | 6.7 x | 157 bytes |
| Fibo | 1,828,237 | 1,819,535 | 1.00 x | 9.5 x | 35 + 40 bytes |
| Mandelbrot | 68,110,976 | 67,053,381 | 1.02 x | 1.6 x | 208 bytes |
| Crunch | 62,629,681 | 61,193,597 | 1.02 x | 2.1 x | 124 bytes |

Sieve and Fibo compile to what the hand versions have. Crunch is 2% slower: the hand version
keeps `l` on the stack for its three tests (`DUPW`); Folio keeps it for the first (`STLW`) and
reads it back for the other two. Mandelbrot is a little slower:
`Mandel.vma` keeps its variables in zero page (`PUSHZW`), Folio in the frame (`PUSHLW`), and its
`>= 5` is a signed `LTI` where the hand version knew the sum was never negative. The figures in
[Benchmarks/README.md](../../../Benchmarks/README.md#the-same-work-in-several-languages) are a
little higher for every program: that card holds all of `/usr`, and finding a program there takes
longer.

### Compile speed

`load` of each sample (`FolioTests.LoadIsQuick`: from the Enter to the next prompt, the image
saved once at the end):

| Sample | Cycles | At 14.7456 MHz |
|---|---:|---:|
| `sieve.fol` | 384,051 | 26 ms |
| `fibo.fol` | 232,207 | 16 ms |
| `mandel.fol` | 510,115 | 35 ms |
| `crunch.fol` | 341,706 | 23 ms |
| `tasks.fol` | 412,303 | 28 ms |

A name is looked up quickly: a keyword only among those with its first letter (lists made
once, when `folio` starts), a variable or function by comparing from its first character. A
file's line is copied to the source in one pass, counted in a register.

Every change is saved as it is made, so `run` saves only when one is not in the file yet (a save
that failed): from `run` to a program's first output is 163,950 cycles
(`FolioTests.RunSavesOnlyWhatIsNotSaved`). Saving the image is the BIOS's work (writing sectors
and the file's header): about 75,000 cycles for a small program.

## The image

The image is an ordinary VM program (as `vasm` writes it), then Folio's part. `vm` stops reading
at the end of the code.

| Part | Bytes |
|---|---|
| `VMB`, the functions + 1, the data size (0) | 6 |
| Each function's size | 2 each |
| Function 0, the start: `ENTER n`, `CALL main`, `HALT` (`n`: main's value and arguments, as zeros); with tasks, the zeros dropped, `LEAVE` and `STOP` in place of `HALT`; `HALT` alone with no def | 5 or more |
| Each function's code, in order | |
| `FOL`, 1 (the version), the globals, the bytes of the globals page in use, the functions | 7 |
| Each global's record | 32 each |
| Each function's record | 32 each |
| Each function's source | its length is in its record |

Folio's function n (from 0) is the program's function n + 1: its ID is 2n + 4.

An image too big for memory still runs: `vm` hands it to `vmd`, which reads each function from the
image when it is called ([VMOverview.md](../../VM/Docs/VMOverview.md#programs-too-big-for-memory-vmd)).

A record (`Names.asm`):

| Bytes | A global | A function |
|---|---|---|
| 0-15 | Its name, zero padded | Its name |
| 16 | Its type (1 `byte`, 2 `char`, 3 `word`, 4 `int`, 5 `ptr`) | Its type (0: none) |
| 17 | Its byte in the globals page | |
| 18-19 | | Its arguments; bit n set: argument n is a byte |
| 20-24 | | Where its code and source are while `folio` runs (no meaning in the file), its code's size |
| 25-26 | | Its source's length |
| 27 | | Its arguments' bytes on the stack |
| 28 | | 1: a task |
| 29-30 | | A task's first byte in the globals page, and how many it has |

## Limits

| What | Limit |
|---|---|
| Functions | 100 |
| Globals | 64, in 255 bytes |
| A function's arguments | 8 |
| A function's arguments and locals | 32 names, in 120 bytes (with the hidden ones) |
| A function's code and strings | 255 bytes |
| A function's strings, returns, breaks | 32 each |
| Loops inside each other | 8 |
| Tasks | 7, and `main` |
| A function's source | about 1,800 characters |
| A line | 127 characters |

## Errors

While a function is compiled, a message starts with its name and the line (its `def` is line 1):
`square, line 2: no such name: y`. At the prompt it has no line. Each names the thing it is about.

| Message | Means |
|---|---|
| `did not expect x` | `x` (a word, a sign, or `the end of the line`) cannot come there; also `break` outside a loop, an `else` too many |
| `no such name: x` | Not a local, an argument, a global or a function |
| `f: arguments differ from its declare` | A `def` or `declare` of `f` with other arguments or type than its `declare`; the declare stays |
| `f: already defined` | `declare` for a function that has its `def` |
| `x: still used by g, h` | `forget x` while those functions' sources use it |
| `not defined: f, g` | `run` while `f` and `g` are only declared |
| `name taken: x` | A name used twice; a def and a task cannot replace each other |
| `wrong number of arguments for f` | A call with more or fewer than `f` takes |
| `gives no value: f` | A function without a type, used in an expression |
| `only in a task` | `wait` or `yield` outside a task |
| `a task, not a function: t` | A task called |
| `not a task: f` | `start` for a def |
| `a task takes no arguments and has no type` | `task t(a : byte)` or `task t : word` |
| `too many tasks` | An 8th task |
| `too many names` | Over a limit above |
| `name too long: x` | Over 15 characters (the first 15 shown) |
| `name: N bytes, too big for a page` | The function is over 255 bytes. Split it into two |
| `function too long` | Its source is over the limit |
| `missing end` | `load`: the file ended inside a `def` or `task` |
| `no such file: f` | `load` |
| `not a Folio image: name` | The file is there but is not an image |
| `cannot save name` | The disk refused it |

A function that does not compile is not kept.

## Open issues

| Issue | Now |
|---|---|
| A redefined task that needs more bytes while other bytes of the globals page follow its own | It moves above them; its old bytes are not used again |

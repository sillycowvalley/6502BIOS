# folio: the Folio language

Folio is a small language for the board, typed a function at a time at its own prompt. Each
function is compiled at once into one page of VM code, and the program is saved at once. The
program is one file, the *image*: a VM program that `vm` runs, with the source, the names and the
globals after its code. The design is in
[VMLanguage.md, section 7](../../../Docs/Research/VMLanguage.md#7-the-chosen-design-a-live-page-image-with-tasks).

The compiler runs on the board only. It is `folio` in `/bin` (5,741 bytes).

| File | What it is |
|---|---|
| `folio.asm` | The program: the prompt, its commands, the console, the error messages |
| `Lexer.asm` | The tokens and the keywords |
| `Names.asm` | The globals, the functions, a function's arguments and locals |
| `Compile.asm` | One function: its statements and expressions into VM code |
| `Image.asm` | The image file: saved, loaded |

## A session

```
/ $ folio demo
folio: demo, 0 functions
> var total : word
> def square(n : word) : word
.   return n * n
. end
square: 11 bytes
> def main
.   var i : word
.   i := 7
.   total := square(i) + 1
.   total += 1
.   print "square ", i, " = ", square(i), "\n"
.   print "total ", total, char 33, "\n"
. end
main: 109 bytes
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
| `def` with a name already there | Replaces only that function. If the new one does not compile, the old one stays |
| `list name` | The function's source, as typed |
| `list` | Every global, and the first line of every function |
| `run` | Saves, then the shell runs `vm name`, then `folio name` again (also after Ctrl+C) |
| `quit` | Back to the shell |
| Backspace or Delete | Takes back a character |
| Ctrl+C | Abandons the line, or the function being typed |

`run` starts `main`; with no `main`, the first function defined. The image has the VM flag, so
the shell also runs it by its name.

## The language so far

| Part | How it is written |
|---|---|
| Types | `byte`, `char` (8 bits, 0-255), `word`, `ptr` (16 bits, 0-65535), `int` (16 bits, signed) |
| Globals | `var count : word` at the prompt |
| Locals | `var p, k : word` anywhere in a function; they last to its end |
| Assignment | `x := e`, `x += e`, `x -= e` |
| Output | `print "text", n, char c`: strings, numbers in decimal (signed for `int`), characters |
| Calls | `f(a, b)` as a statement, or in an expression when `f` has a type; `f` alone with no arguments |
| Return | `return e` (a function with a type), `return` (one without) |
| Expressions | `+ - * / %` with the usual precedence, `-e`, brackets |
| Numbers | `42`, `0x2A`, `'A'`, `'\n'` (also `\t`, `\0`) |
| Comments | `;` to the end of the line |
| Names | Up to 15 letters, digits and `_`, a letter first. Case matters |

A value is a word. A `byte` or `char` is read as a word from 0 to 255, and stored as its low byte.
`/` and `%` are signed when either side is an `int`, else unsigned. Every function ends with
`end`, typed alone on its line.

## The code it makes

The instructions are the ones a hand writer would pick ([VMOverview.md](../../VM/Docs/VMOverview.md)).
A constant is held back until it is known how it is used.

| Folio | VM code |
|---|---|
| `t := b` (word locals) | `PUSHLW 6`, `POPLW 0` |
| `t += 1`, `k += 1` (locals) | `INCLW 0`, `INCLB -2` |
| `t += e` (a word local) | e, `ADDLW 0` |
| `g := a * 3` | `PUSHLB 7`, `PUSHB0`, `MULIB 3`, `POPGW 0` |
| `n / 2` (`n` an `int`) | `PUSHGW 0`, `DIVIB 2` |
| `2 + 3`, `10 - 2 - 3` | Worked out by folio: `PUSHW 5` |
| `print "text"` | `PUSHZW 0x68` (vm's `codePage`), `PUSHB offset`, `PUSHB0`, `ADDW`, `POPZW STR`, `SYSCALL PrintString`; the text is after the function's code |
| `print " "`, `print "\n"` | `PUSHB ' '`, `POPA`, `SYSCALL PrintChar`; `SYSCALL PrintNewLine` |
| `print n` | n, `PUSHW0` (or the sign for an `int`), `POPZQ TOP`, `SYSCALL LongPrint` |
| `f(a, b)` | `PUSHW0` (its value, if it has a type), a, b, `CALL f`, the arguments dropped |
| `return e` | e, `POPLW` (the word above the arguments), then to the end: locals dropped, `LEAVE`, `RET` |

A function's frame: `ENTER` its locals' bytes; the locals from `BP+0` down; the arguments from
`BP+5` up, the last one nearest; above them, for a function with a type, the word its value goes
in. A function's code and strings fit one page: at most 255 bytes.

## The image

The image is an ordinary VM program (as `vasm` writes it), then Folio's part. `vm` stops reading
at the end of the code.

| Part | Bytes |
|---|---|
| `VMB`, the functions + 1, the data size (0) | 6 |
| Each function's size | 2 each |
| Function 0, the start: `ENTER n`, `CALL main`, `HALT` (`n`: main's value and arguments, as zeros); `HALT` alone with no functions | 5 |
| Each function's code, in order | |
| `FOL`, 1 (the version), the globals, the bytes of the globals page in use, the functions | 7 |
| Each global's record | 32 each |
| Each function's record | 32 each |
| Each function's source | its length is in its record |

Folio's function n (from 0) is the program's function n + 1: its ID is 2n + 4.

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

## Limits

| What | Limit |
|---|---|
| Functions | 100 |
| Globals | 64, in 255 bytes |
| A function's arguments | 8 |
| A function's arguments and locals | 32, in 120 bytes |
| A function's code and strings | 255 bytes |
| A function's source | about 1,800 characters |
| A line | 127 characters |

## Errors

| Message | Means |
|---|---|
| `line N: syntax error` | Line N of the function (its `def` is line 1). At the prompt, no line |
| `unknown name x` | Not a local, an argument, a global or a function |
| `already defined: x` | A name used twice |
| `wrong number of arguments` | A call with more or fewer than the function takes |
| `no value: f` | A function without a type, used in an expression |
| `too many names` | Over a limit above |
| `name too long` | Over 15 characters |
| `name: N bytes, too big for a page` | The function is over 255 bytes. Split it into two |
| `function too long` | Its source is over the limit |
| `not a Folio image: name` | The file is there but is not an image |
| `cannot save name` | The disk refused it |

A function that does not compile is not kept.

## Open issues

| Issue | Now |
|---|---|
| Loops, `if`, comparisons, pointers, `alloc` | Not yet (step 4) |
| Tasks: `task`, `start`, `wait`, `yield` | Not yet (step 5) |
| `edit name` in EDIT | Not yet (step 6) |
| A function is called only once it is defined | It may call itself; two functions cannot call each other |
| Changing a function's arguments or type | Its callers are not compiled again: redefine them too |
| `char` | Read as 0-255, not signed |
| Removing a global or a function | Not possible yet |

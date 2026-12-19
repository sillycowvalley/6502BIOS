# asm: Hopper Assembly on the board

`asm` (in `/bin`, source `Applets/Asm/`) assembles a Hopper Assembly BIOS applet on the v2 board,
from source files on the card:

```
/ $ asm /h/Benchmarks/Sieve.asm
/h/Benchmarks/Sieve: 290 bytes
/ $ /h/Benchmarks/Sieve
10 iterations
...
```

| Command | Does |
|---|---|
| `asm source` | Assembles `source` (`.asm` may be left off) and writes the program beside it, named without `.asm` |
| `asm source program` | Writes the program as `program` |
| `asm -d source [program]` | Then deletes `source`, once the program is saved (cc2 and pas chain asm so: a build leaves no `.asm`, unless their `-k`). After an error the source stays |
| `asm -r source [program]` | Then runs the program, if it assembled: asm chains its name as a quiet line, `@name` ([Shell.md](Shell.md#chained-commands)). After an error nothing runs, and the exit status says it failed ([Shell.md](Shell.md#exit-status)) |

The program is exactly what the IDE's assembler makes with **the optimisations asm makes**
(`AssemblerOptions.AsTheBoard`, [Assembler.md](Assembler.md#optimiser)), byte for byte: every
method that is used, in the order it is first used from `Hopper()`, each optimised on its own
([Optimiser](#optimiser)), then the strings and arrays. The IDE's own build also copies methods
into their callers, so it is a little smaller, and faster where that saves a call in a loop
(Sieve: 290 bytes against 285).

## The language it takes

The language of [Assembler.md](Assembler.md), as a BIOS applet (`HOPPER_BIOS_APPLET`, which
`System/Definitions` defines), for the 65C02S:

- `program`, `unit`, `uses "path"` (relative to the file, `.asm` added), `friend`;
- `const` of every type, `string` (with `+`), arrays (`byte[]`, `uint[]` ...; strings inside give
  their characters), `enum` and `flags`;
- methods, calls, `inline` methods, `noopt` methods (left as written);
- `if` / `else if` / `else` on a flag or `BBSn`/`BBRn, zp`; `loop`, `break`, `continue`, `return`;
  `switch` on A, X or Y (compares and branches); labels, `Bxx label`, `BRA label`, `JMP label`;
- every 65C02S instruction and addressing mode, `Bxx +n`/`-n`;
- constant expressions: `+ - * / % << >> & | ^ && || == != < > <= >=`, unary `- ~ ! +`, parentheses;
- `#define`, `#undef`, `#ifdef`, `#ifndef`, `#if` (`defined()`, `!`, `&&`, `||`), `#else`,
  `#endif`, `#error`. The board's symbols are defined as the IDE defines them for v2 at 14.7456 MHz
  (`CPU_14MHZ`, `W65C22_VIA`, `UART_16C550`); `RELEASE` drops `BIT ZP.EmulatorPCL`.

## Files on the card

The IDE's **Install /usr** ([IDE.md](IDE.md#usr)) puts the units programs use on the card:
`Applets/System` in `/usr/include/system` and `Interface` in `/usr/include/interface`, and the
benchmarks and the samples (`Applets/Asm/Samples`) in `/usr/src/asm`, all in lower case:

```
/ $ cd /usr/src/asm
/usr/src/asm $ asm sieve.asm
sieve: 290 bytes
/usr/src/asm $ sieve
```

`mandoled.asm` draws the Mandelbrot set in floating point on a 128 x 64 OLED on the I2C header
(Float.asm's IEEE arithmetic and the C runtime's `/usr/include/c/coled`); any key stops it.

A unit that is not where its `uses` path leads is looked for in `/usr/include` by the path's last
two parts, in lower case: `uses "../Applets/System/Print"` finds `/usr/include/system/print.asm`,
and `System/Definitions`' `uses "../../Interface/BIOSInterface"` finds
`/usr/include/interface/biosinterface`. The IDE's assembler does not look there.

For each large unit Install /usr puts its pre-built image in `/usr/lib`, in the folder that mirrors
the unit's (`/usr/include/system/float.asm` gets `/usr/lib/system/float.u`), and lists the unit
in `/usr/lib/images`. asm loads the image in place of the source while the source and the
symbols its conditions look at are unchanged, and the program is the same
([AsmUnits.md](AsmUnits.md)). `mku` makes the same images on the board: `mku unit.asm` for one, `mku` alone
for every missing or stale one ([AsmUnits.md](AsmUnits.md#made-on-the-board-mku)).

A card name has at most 15 characters. For `uses "../../Interface/BIOSInterface"` asm tries, in
turn, `BIOSInterface.asm`, `BIOSInterface`, then both with the last part in lower case
(`uses "Buffer"` finds `buffer.asm`). Paths may hold `.` and `..`.

## Optimiser

asm optimises each method as the IDE's optimiser does (Hopper's 65opt rules), and the result is
the IDE's, byte for byte (`AssemblerOptions.AsTheBoard`):

| Rule | Written | Becomes |
|---|---|---|
| Branch over jump | `if (Z) { break; }`: `BNE +2`, `BRA out` | `BEQ out` |
| Jump to a jump | `BRA end` ... `end: BRA top` | `BRA top` |
| Jump to the next line | `BRA next` `next:` | nothing |
| Jump to `RTS` | `BRA end` ... `end: RTS` | `RTS` |
| Tail call | `JSR f` `RTS` | `JMP f` |
| Code that can never run | a branch, jump, call or `RTS` after a jump or `RTS` | nothing |

Branches and jumps start short and grow only where their label is out of reach. A loop that ends
`if (Z) { break; }` ends with one branch back to its top.

How: a method's first pass records a list of its labels, branches, jumps, calls and returns, with
"other code" between them (one item for a run of instructions, with its size), 3 bytes an item,
in the arena's free middle (given back once the method is written). The rules run on the list
until nothing changes, as the IDE's do. The list then lays the method out, and the pass that
writes the method makes what each item says, so asm passes over a method's body as often as it
did without the optimiser. A `noopt` method,
or one with a raw branch offset (`BNE +3`), is left as written; one that copies in an `inline`
method with labels is sized by more passes over its body.

Each benchmark built by asm, before (no optimiser) and now, beside the IDE's build (cycles at
14.7456 MHz from the Enter to the prompt, and bytes):

| Benchmark | Cycles before | Cycles now | IDE's cycles | Bytes before | Bytes now | IDE's bytes |
|---|---:|---:|---:|---:|---:|---:|
| Sieve | 11,352,867 | 10,587,323 | 10,587,057 | 316 | 290 | 285 |
| Fibo | 120,556 | 120,520 | 120,520 | 96 | 92 | 92 |
| Mandelbrot | 62,153,183 | 58,295,655 | 58,277,715 | 703 | 685 | 683 |
| NRL | 2,071,882 | 1,948,791 | 1,436,130 | 253 | 237 | 214 |
| Interface Age | 59,967,560 | 56,767,177 | 55,449,882 | 307 | 290 | 284 |

Fibo is the IDE's build byte for byte; Sieve and Mandelbrot run within 0.03% of it.

What each rule gives on these benchmarks, in cycles (taken in turn, in the order of the table:
each figure is on top of the ones above it):

| Rule | Sieve | Mandelbrot | NRL | Interface Age |
|---|---:|---:|---:|---:|
| Branch over jump | 520 K | 3.85 M | 10 K | 3.07 M |
| Jump to a jump | 246 K | 6 K | 22 K | 181 K |
| Jump to `RTS` | 0 | 0 | 0 | 0 |
| Tail call | 21 | 0 | 90 K | 9 |
| Code that can never run, jump to the next line | 36 | 18 | 36 | -53 K |

The last row saves bytes everywhere; in Interface Age the code it removes moves a loop's branch
across a page, which costs a cycle each time it is taken.

They share one list, so each rule costs asm 30 to 130 bytes; the list and the layout cost the rest
(asm grew by 1,431 bytes in all).

What the IDE does that asm does not, and what it would give:

- Copying a method into its callers: one of at most 4 bytes, or one with only one call
  (`ProgramOptimiser`). This is most of what is left: NRL's loop calls `Long.Add` (0.51 M cycles,
  26%), Interface Age 1.3 M (2%). asm compiles each method once, in order, and writes it before
  it compiles the next, so a copy would need the caller compiled again.
- A branch out of reach that goes to a jump in reach with the same target, and exits shared
  between branches: a few bytes (Sieve's 5).
- Instructions after a jump or `RTS` other than branches, jumps, calls and returns, and an
  `inline` method's code, are kept as written (it may come from a pre-built image).

## Overlays

asm builds a program with overlays ([Assembler.md](Assembler.md#overlays-exports-and-at)) in steps:
the program first (`program Demo exports`), which also writes `demo.sym`; then each overlay,
named as its file (`asm ov1.asm demo.001`), which `uses "demo.sym"` and is assembled `at
DemoSym.Overlays`. An overlay is written as data, and its size is printed from its start. Each
step has asm's whole arena, so a program and its overlays together may be much bigger than one
program; any step may be in big mode (the `.sym` is written straight to its file, not in pieces). The bytes and the symbols are the IDE's, in one pass and in big mode (`OverlayTests`). asm exports at most 127 of the
program's own methods (`too many methods to export`); the IDE has no limit.
An overlay calls a unit the program has by its own names: asm finds each of the program's methods
and data in the `.sym` (`Unit_Name`) and uses its address there instead of assembling it again.

## Memory

asm's code is 17,380 bytes, from 0x0B00 to 0x4EE4 (28 bytes short of the next page). Its arena (the source's tokens, names and
declarations) starts at the page after the code and runs to 0xCFFF, about 36K: every page the
code grows past a page boundary costs every program 256 bytes, and every page it shrinks below
one gives them 256 more. Tokens grow up from the start, names and declarations down from the end:

- a token is a byte (a symbol, a line mark), a number (2 or 5 bytes), a string (2 + its
  characters) or a name: 2 bytes a part (`LDA` 2, `ZP.ACCL` 4), the address of its name entry;
- a name entry is 6 bytes and its characters (2 more for a mnemonic), at an even address;
- a declaration is 13 bytes (an enum member 17): the next declaration of its name, its kind,
  file and line, where its tokens start, its value (a method's or data's address and size) and
  its state or flags; a member also has its enum's name and the member before it. Its unit is
  its file's, from a table of the 32 files (`Names.asm` has the layout).

asm reads the program and its units once. If the arena runs out, it starts again with two
passes, which keep only the methods `Hopper()` reaches:

1. Pass 1 reads every file. Inside method bodies it keeps only the braces and the names
   (not mnemonics or statement keywords). From `Hopper()` it then marks every name reached
   through the bodies, constants and arrays of names already marked (`Decls.Reach`). The marks
   are by name: every method with a reached name is kept, in whatever unit.
2. Pass 2 forgets pass 1's tokens and declarations (the names stay) and reads everything again.
   It keeps the bodies of reached methods, and only the braces of the others.

This adds pass 1's reading (about 65% more time), and only when one pass would not fit. The
program is the same either way (`AsmTests.KeepsOnlyWhatIsReached`): the IDE's build also
emits only the methods used, and every one of them is among those reached.

If the two passes do not fit either, asm starts a third time ("big", `AZ.fMode` 3) and keeps
no method's body (but an inline method's). It does not try what cannot work: when one pass ran
out and the program file (as it was opened, with or without the `.asm` its name was given) is
over 64 KB or twice the arena, it goes from one pass straight to big (`Driver.bigBySize`); after pass 1, if what pass 1 kept and 4 bytes for each line of the
reached methods' bodies would not fit, it skips pass 2 (`Driver.passTwoFits`). A pre-built unit
is loaded whole, even in big mode, so if big mode with pre-built units runs out too, asm starts
once more, big, reading every unit's source (`Driver.BigNoImages`): on a card from Install /usr,
pas's giblp (32 KB) and P4's prun build so. Big mode:

1. It reads every file once; after each body's `{` a `Body` token (4 bytes) says where the line
   with the `{` starts in the method's file (`Source.inject`). A `const string`'s value is not
   kept either: its first string becomes a `StrBack` token that says where its line starts, and
   the rest of the value (`+` and strings) goes up to its `;` (`Source.bigStr`); Decls reads it
   back to work out its size, and Gen again to place it (`Source.StrBack`). Declarations,
   constants and arrays (with any strings in them) are kept as in one pass. The names and declarations start below two buffers
   (0xB700-0xCEFF). A line inside a body makes name entries for nothing that is kept, so they
   are given back after it (`Source.bigRelease`: they are the newest, at the heads of their hash
   buckets): a program's labels take no room (pas writes hundreds). A line that makes a
   mnemonic's entry keeps its names, so that each mnemonic is made once. After a unit (a `uses`
   line), the file it was in goes on from the chunk it was in with `FileReadAt` (`readBack`, as
   in 2), not by opening it again and reading up to there: after a 339 KB file that took about
   8 M cycles a `uses` line. (In one pass and two, it is opened again and read up to there.)
2. As Gen sizes a method, and again as it writes it, `Source.BodyBack` reads its lines back
   with `FileReadAt` (1.5 KB at a time, into `readBuf`: each read walks the file's chain from its
   start, so fewer and larger reads are faster) and tokenises them after the token store; Gen
   reads the body there. The names the body makes (its labels) go above the optimiser's list and
   are given back with it when the method is written (`Opt.Done`). The method's room is taken
   back by the next.
3. The program cannot be written while files are read (one file open at a time), so it goes
   into 4 KB pieces, each written whole as a temporary file (`/.asma`, `/.asmb` ...; at most 26); at the end
   asm opens the program and copies each piece in with `FileLoad` (which BIOS 1.10 allows while a
   file is being written), then deletes the pieces.

The program is the IDE's, byte for byte (`AsmTests.ReadsBodiesBack`; every C sample and test
assembles to the same program with asm started in big mode). Each body is read back from the
card twice (or more while a method's branches are being sized: the body stays after the store
until another is read), so it is slower: about twice the one pass for the C samples. GIBL in C
(`giblc.c`, 2,169 lines; a 171.9 KB `.asm` of 9,287 lines) builds on the board in 417.1 M cycles
(28.3 s): `cc` and `cc2` 148.8 M (10 batches of its tree), asm 268.3 M, of which the one pass that
runs out first is 17 M; the program is 17,899 bytes, the IDE's byte for byte.

A method's body read back must fit, with the optimiser's list, between the token store and the
names: about 6.6 bytes of tokens a line of asm. GIBL in Pascal (`giblp`, pas's 308 KB `.asm`,
about 16,000 lines and 550 labels) leaves about 4.5 KB, so its methods must stay under about 600
lines; a longer body is "out of memory" at its first line (`AsmTests.ABodyTooBigToReadBack`).

`AsmTests.ArenaLeft` builds C samples with `cc` (which chains to asm) and reports what asm leaves
free in one pass, with and without pre-built units ([AsmUnits.md](AsmUnits.md)); it fails if a
figure shrinks by more than 10%. "Two passes" is what is left in the fuller of the two passes when
they are used. A pre-built unit is loaded whole in either pass:

| Program (with the C runtime and System units) | One pass | Two passes | Pre-built units, one pass | Two passes |
|---|---:|---:|---:|---:|
| `hello.c` | 29,550 | 31,910 | 29,310 | 31,702 |
| `sieve.c` | 27,033 | 29,387 | 26,793 | 29,179 |
| `snake.c` (and the OLED unit) | 6,496 | 10,706 | 9,791 | 13,001 |
| `fmandel.c` (and Float, FloatMul, FloatSq, FloatAdd and the OLED unit) | 648 | not measured | 5,177 | not measured |

The two-pass figures are from before `CMath`'s unrolled routines and its split into `CMath` and
`CMath32`, from an older asm and from 17-byte declarations (19 for a member); they have not
been measured again.

A method has at most 64 labels of its own (`too many labels in a method`), 256 labels in all;
a program at most 256 methods and data together (`more than 256 methods and data`), or in big
mode 255 methods and 255 strings and arrays besides: there the data used are listed apart, in two
pages taken from `readBuf` (`Gen.DataUsed`, `Source.dataLo`); an expression at most 32 values
waiting. A program must end below 0xE000 (`the program is too big`): it may be larger than 32 KB,
since the shell loads a program of any size that fits below the top of RAM
(`AsmTests.ProgramsPast32K`).

## Open issues

- Not taken: switches the IDE would make a jump table (more than 8 cases on X or Y that each
  call a method, a default that does, nothing after; asm says so), label tables (an enum-typed
  array without `= { }`), `bank` units, `reserve` (read and ignored), ROM programs (only applets),
  `IRQ()`/`NMI()`.
- Not checked: private names used from another unit, names that mean different things in
  different units (the current unit's, else the first declared, is taken), instructions the CPU
  define does not have, immediate values over a byte.
- Memory: CC and EDIT do not fit in the arena ([Memory](#memory)). While a method is compiled, the
  optimiser's list takes 3 bytes of the arena an item.
- Optimiser: what the IDE does and asm does not ([Optimiser](#optimiser)): copying methods into
  their callers (NRL is 36% slower than the IDE's build), stepping-stone jumps and shared exits.
- An error found once a statement's last token is read (`break;` outside a loop, a mode the
  instruction lacks) is reported with the line after it.
- At most 32 files, 255 labels (64 of its own) and 255 branches in a method, 256 methods,
  strings and arrays together (big mode: 255 methods and 255 strings and arrays).
- Big mode: a body is read back with the `#define`s as they are at the end of the program, not
  where the body is (a `#define` or `#undef` after a method that tests it inside its body would
  change it; no unit does). A line holds at most 255 bytes of tokens after a body's `{`. Its code
  (1.4 KB: reading bodies back, the pieces, giving names back) costs every program's arena five
  pages. A method's body must fit on its own (about 600 lines of asm for a program of giblp's
  size): a longer one has to be split by hand.
- `uses` paths are relative to the file, or start at `/`. A unit found in neither place is
  reported with both paths: `file not found: /usr/Interface/ZeroPage.asm or
  /usr/include/interface/zeropage.asm`.

`tests/Hopper6502.Bios.Tests/AsmTests.cs` runs asm on the emulated board for small programs (every
statement, data, inline methods, long branches, switches, labels), the five benchmarks and the
`/bin` commands (each with and without pre-built units), and compares each program with the IDE's
build as asm makes it (`AsTheBoard`). `AsmImageTests.cs` does the same for the C samples and
MandOled, and checks that an image is used only while its source and symbols match;
`PasTests.cs` for the Pascal benchmarks that `pas` hands to asm.

## Speed

`BenchmarkTests.Asm` times `asm` on the `.asm` that `cc` writes for two C samples (with the C
runtime units it reads), from the Enter to the prompt, at 14.7456 MHz. It fails if a figure grows by
more than 10%.

| Source | Cycles | Time | With pre-built units | Time |
|---|---:|---:|---:|---:|
| `sieve.asm` (5.2 KB, from `sieve.c`) | 5,188,206 | 0.35 s | 5,308,847 | 0.36 s |
| `snake.asm` (31.5 KB, from `snake.c`) | 30,388,960 | 2.06 s | 23,206,677 | 1.57 s |
| `fmandel.asm` (12.3 KB, from `fmandel.c`) | 37,859,266 | 2.57 s | 28,686,638 | 1.95 s |

The optimiser is about 13% to 18% of these: recording the list, the rules and the layout.

Without pre-built units, asm still looks once for `/usr/lib/images` at the start of a build
([AsmUnits.md](AsmUnits.md#figures)).

`Benchmarks/Sieve.asm` (with the System units it uses) takes 0.78 s with its units beside it, and
0.76 s with them only in `/usr/include` (with Long's image).

Where the time goes, for `snake.asm` with pre-built units (23.3 M cycles, measured by
`CompileProfileTests`, [CC.md](../Applets/C/Docs/CC.md#compile-time)): the BIOS 4.9 M (reading
88.6 KB, 2.7 M; 42 file lookups, 1.6 M, for a `uses` path each name it tries and the file it
returns to after a unit; writing the program, 0.4 M), and asm's own code 18.4 M, of which reading and tokenising lines and checking the images' sources (`Source`) is 5.5 M,
walking the token store (`Store`) 4.4 M, sizing and writing the methods (`Gen`) 2.6 M and names
1.5 M. No method is over 3.5%. Checking an image reads its unit's source and each unit it depends
on for their checksums (about 36 cycles a byte; `fmandel.asm` checks 67 KB). A name that is not a
mnemonic is known at the first mnemonic past it (the table is in order). asm reads each chunk straight into its line buffer, leaving out the spaces and tabs a
line starts with and the lines that are `//` comments (each skipped by a loop of its own), looks
keywords up by a flag on their name entries, parses expressions by precedence climbing, and stops
scanning an instruction's modes at the first one past the one it wants (the table keeps them in
order). Its `*`, `/` and `%` are shift-and-add and shift-and-subtract loops (small rather than
quick: constant expressions seldom use them).

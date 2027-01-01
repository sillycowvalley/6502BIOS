# cc: C on the board

`cc` (in `/bin`, source `Applets/C/CC.asm`) compiles a C program ([CProject.md](CProject.md) is
the language) to Hopper Assembly, and `asm` ([Asm.md](../../../Docs/Asm.md)) makes the program:

```
/usr/src/c $ cc sieve
Compiling sieve.c
Wrote sieve.asm
sieve: 512 bytes
/usr/src/c $ sieve
```

cc is two programs ([below](#two-programs)): `cc` reads the source and saves its tree, then asks
the BIOS to run `cc2` (the `Chain` system call, [API.md](../../../Docs/API.md)), which writes the
`.asm` and asks for `asm` the same way. The lines are quiet (`@cc2 sieve.c`, `@asm -d sieve.asm`,
[Shell.md](../../../Docs/Shell.md#chained-commands)): the shell runs them without showing them, so
one command makes the program; an error stops the chain where it happens. asm's `-d` deletes
`sieve.asm` once `sieve` is saved, so a build leaves only the source and the program; after an
assembly error the `.asm` stays, so the line asm names can be read. `cc -k sieve` keeps it (cc
chains `@cc2 -k sieve.c`, which chains `@asm sieve.asm`). If a line would be over
63 characters (a long path), the shell says `filename too long`; type the rest yourself.

`cc -r sieve` compiles, assembles and runs: cc chains `cc2 -r sieve.c`, which chains
`asm -rd sieve.asm`, and asm chains `sieve`
only if it assembled. A compile or assembly error stops there, so an old `sieve` never runs.
A failing `cc`, `cc2` or `asm` leaves a failed exit status ([Shell.md](../../../Docs/Shell.md#exit-status))
for the line after it.

An error names the line its token starts on (`Line 3: Error: 0x09`). While `/.turbo.err` is
there (turbo makes it before a compile), cc, cc2 and asm also write their error line to it
(`Applets/System/ErrorFile.asm`), and turbo opens `edit` on that line (`man turbo`).

| Needs | Where it comes from |
|---|---|
| `cc`, `cc2` and `asm` in `/bin` | Install /bin ([IDE.md](../../../Docs/IDE.md#bin)) |
| The C runtime in `/usr/include/c` (below) | Install /usr ([IDE.md](../../../Docs/IDE.md#usr)) |
| A BIOS with `Chain` | The current `BIOS.bin` |

The `Lexer`, `Parser` and `AST` units build the tree (in `cc`); `AsmGen.asm` writes the program
through `AsmOut.asm`, which tidies it as it goes ([below](#the-peephole-window)) (in `cc2`). The
`.asm` it writes (kept with `cc -k`) can be read and changed. `cc` is 11.0 KB (11,232 bytes, packed: `SMALLCODE`,
[Assembler.md](../../../Docs/Assembler.md#small-code)), `cc2` 21.5 KB (21,967).

## Two programs

Each program loads at 0x0B00 and has the RAM its code does not use, so the tree and the generator's
tables get the room the other half's code would take. They meet at `Tree.treePage`
(`Applets/C/Tree.asm`), 0x6100: `cc2`, the larger, ends at 0x5FBD, so it has 323 bytes to grow.

**The tree's memory.** `cc` takes one block from `treePage * 256` to the top of RAM (0xE000), and
gives the pages below `treePage` back to the heap for the lexer's and the parser's buffers. In
the block `Tree.Alloc` hands out memory and nothing is freed: a node is 14 bytes (no heap header),
a literal's value 4, a name its letters and 3. Each name is kept once, in the name table
(`Tree.names`): 32 lists, chosen by the sum of the name's letters, of entries holding the next
entry's address and the letters. `Parser.internName` gives an identifier the entry the program
already has for its name, or adds one, and every Identifier node points to its entry's letters.
So a name costs its entry once, not at each use, and two names are the same if their addresses
are: cc2's lookups (`AST.FindVariable`, `FindConstant`, `FindFunction`) compare two bytes, not the
letters. The block starts with the root block: the root, the end of what was used, the name
table and the batches (below).

As each function's body is parsed, `cc` marks the `*`, `/` and `%` in it that can be unsigned
([below](#unsigned-arithmetic)), and makes each `f++` or `f--` on a `float` whose value is not
used (a statement, a `for`'s next) the tree `f += 1.0` makes, `f = f + 1.0` (`- 1.0`), so cc2
writes it as any float add; one whose value is used (`y = f++`) stays, and cc2 refuses it
(error 0x0C). It also gives each `switch`'s temporary the type of the value switched on, and
marks a `>>` on a `char*` (as an unsigned `*` is marked), so cc2 shifts it in logically
([switch](#switch)).

**Passes.** cc keeps room for cc2's heap above the tree (`Tree.reserve`: 1 KB and 20 bytes a
function: its output buffer and window, its strings' list, its plan of the functions).

1. **Keep**: the whole tree, from `treePage * 256` up. If it fits (every program in the repository
   does), `cc` saves that memory as `NAME.ast` beside the source and chains to `cc2 NAME.c`, which
   loads it back to the same address with one `FileLoad`, so every pointer holds, and gives the
   rest of RAM to its heap.
2. **Measure**: if it does not fit, cc starts again. What every function needs (globals,
   constants, the functions' nodes and parameters, names: the persistent part) grows up from
   `treePage * 256`; each function's body grows down from the top, each starting at the top again,
   and cc notes each body's size. If the persistent part, cc2's room and the largest body do not
   fit together, it is out of memory (error 0x03).
3. **Batch**: then once more. Bodies go down from the top one after another; before a body that
   would not fit, the ones above it are written as a batch, `NAME.ba` (then `NAME.bb`, up to 26),
   the memory from the lowest of them to the top, and the body starts at the top again. As only one
   file may be open, cc then opens the source again and reads it up to where the lexer was
   (`Lexer.refills`). The last batch is written too, and `NAME.ast` is the persistent part.

cc2 loads `NAME.ast`, keeps its heap off it and off the batches' memory (from the lowest batch to
the top), and loads a batch (`Tree.Body`, a `FileLoad` while `NAME.asm` is being written) when it
plans or writes a function in it: it plans every function first (each one's calls, its variables,
its pointer loops), so each batch is read twice. It deletes `NAME.ast` and the batches when it is
done, whether it wrote the `.asm` or not.

GIBL in C (`giblc.c`, 109 functions, 2,400 lines) is 10 batches: about 9 KB of persistent part and
bodies of up to 5 KB.

`CcTests.TreePage` checks that both programs end below `treePage` and that it is at most a page
higher than it needs to be. `CcTests.Batches` makes cc's room for cc2 21,000 bytes (in cc's image), so that
samples take the Measure and Batch passes, and checks that the `.asm` and the program are byte for
byte those of the Keep pass. The largest program is limited by cc2's 126 functions
(`AsmGen.maxFunctions`) and by asm (`CcTests.ALargeProgramFits`: `fmandel.c` with 120 more functions
of 8 lines each; at 125 asm runs out of memory). Before the tree was its own, 56 fitted.

## Speed

The old cc compiled to a 32-bit stack machine; this one writes 8, 16 and 32-bit code.


| Benchmark | The old cc (a stack machine) | cc | Assembly |
|---|---:|---:|---:|
| `sieve.c` | 9.46 s, 2,051 bytes | 0.61 s, 512 bytes | 0.66 s, 285 bytes |
| `mandel.c` | 14.45 s | 2.26 s, 1,195 bytes | 2.70 s, 792 bytes |
| `crunch.c` | | 1.61 s, 648 bytes | 1.75 s, 388 bytes |

Seconds are at 16 MHz, the web emulator's speed. Figures and tests: [Benchmarks/README.md](../../../Benchmarks/README.md).

### Compile time

`cc NAME`, from the Enter to the prompt after asm, on a card as Install /bin and Install /usr leave
it (with the pre-built units), the times at 16 MHz (`BenchmarkTests.Cc`; it fails if a figure grows by
more than 10%). The shares are from `CompileProfileTests`, which steps the board and counts each
instruction's cycles against the program in memory and its method (or the BIOS routine it is
in); it runs when `HOPPER6502_PROFILE` names a folder for its reports.

| Sample | Cycles | Time | cc | cc2 | asm | Loading the three | Of it, the BIOS |
|---|---:|---:|---:|---:|---:|---:|---:|
| `hello.c` | 3,043,567 | 0.19 s | 7% | 11% | 58% | 24% | 65% |
| `sieve.c` | 8,294,430 | 0.52 s | 10% | 20% | 61% | 9% | 33% |
| `mandel.c` | 12,077,183 | 0.75 s | 9% | 22% | 63% | 6% | 29% |
| `fmandel.c` | 32,266,799 | 2.02 s | 3% | 8% | 86% | 2% | 25% |
| `snake.c` | 37,133,811 | 2.32 s | 10% | 27% | 61% | 2% | 21% |

Of each, deleting `NAME.asm` once the program is made (asm's `-d`) is about 0.11 M cycles
(7 ms); `cc -k` leaves it, and takes that much less.

Where it goes, for `snake.c`:

- Loading `cc`, `cc2` and `asm` (47 KB) is 0.97 M cycles for any program: the BIOS reads the
  card at about 17 cycles a byte (wait states on its data port).
- cc (4.0 M): parsing is 2.4 M, spread over the lexer, parser and tree (no method over 0.5 M);
  the BIOS 1.7 M, of which saving `snake.ast` is 0.8 M and the tree's nodes from the heap 0.6 M.
  The lexer looks a name up only among the keywords of its length (`Tokens.keywordAt`), and
  `Signs`' walks keep IDX on the stack themselves (12 cycles a node, not `AST.PushIdx`'s 59).
- cc2 (10.5 M): AsmOut, the peephole window and the output, 3.8 M; looking names up in the
  tree (`AST.FindVariable`, `FindFunction`, `FindConstant`: lists walked from the start) 1.6 M;
  the BIOS 2.2 M, of which writing `snake.asm` (31.5 KB) is 1.7 M. AsmOut keeps the place of a
  line's next character in the window and stores the line's length once, when it ends, and
  writes a line's indent and text straight into its 256-byte buffer.
- asm (22.9 M): [Asm.md](../../../Docs/Asm.md#speed); deleting `snake.asm` is 0.11 M of it.

The BIOS saves a 512-byte sector of a file in about 25,000 cycles (copying the bytes in, then
writing the sector once; the allocation table's sector stays in RAM between sectors) and reads a
sector once, keeping its second half for the next 256 bytes: about 6,600 cycles a 256 bytes.

**Tail calls.** A call that is a function's last action (`return f(...)`, a call a `return;`
follows, or the function's last statement) in a function that keeps a frame (not `main`), or in a
recursive function in zero page, is a tail call. Its arguments are worked out as for any call, all
but the last on the 6502 stack, so none is stored before every one is worked out (from the
caller's parameters and locals: `gcd(b, a % b)` swaps safely).

- **To itself**: they are stored into the function's own parameters and a `JMP` goes back to a
  label after the move of `FP` for its locals (after the stack check at the start, for a
  recursive function in zero page; such a call saves nothing). No frame is made or dropped.
  `Fibo.c`'s `fibo(n - 2)` is one: 1596 calls instead of 3193.
- **To another function**: the caller's frame goes first. `FP` moves once by the frame's bytes
  less the callee's parameters' (inline, by the difference; nothing when they are equal; all of the
  frame for a callee in zero page), then the arguments are stored as for a
  call and the call is followed by its `return` with no move of `FP`: asm makes that `JSR`, `RTS` one
  `JMP`, and the callee returns to the caller's caller.

Either way neither the 6502 stack nor the frames block grows, so a chain of tail calls can go any
depth (`isEven` and `isOdd` calling each other 1000 deep). Another function in zero page needs none
of this: asm already makes its last `JSR`, `RTS` a `JMP`. cc has no `&` (a function pointer holds a
function's address, never a variable's), so no callee can hold a pointer into the frame that goes. Tests: `CcTests.TailCalls`
(`tests/TestData/C/tail.c`) and `CcTests.GeneralTailCalls` (`tail2.c`).

## Calls

How a function gets its arguments depends on where its variables are (planFrames decides):

| The function | Its variables | A call |
|---|---|---|
| Not recursive | Fixed zero page after the globals, apart from those of every function that can be active with it | Works out the arguments (all but the last on the 6502 stack, the last in `ZP.TOP`), stores them into its parameters, `JSR` |
| Recursive, at most 8 bytes of variables (`AsmGen.saveMax`), not `main` | Fixed zero page too, like the first | The same; the caller first saves what the call would destroy (below) |
| Recursive with more, or `main` with parameters | A frame: `[CRuntime.FP], Y` | Arguments stored below the caller's frame, `CRuntime.Enter`, `JSR`; `CRuntime.Leave` on return |

**Through a pointer.** `f()` with `f` a variable loads its value into `ZP.TOP` and calls
`CRuntime.CallTop`, which is `JMP [ZP.TOP]`: the function returns to the caller. It passes no
arguments. A function's name as a value is its method's label (`LDA #(cname % 256)` ...), which
asm keeps as any method whose address is used. planFrames adds every function whose name is used
as a value (in a body, or in a `const char*` byte array) to what each function that calls through
a pointer can reach, so zero page and the saves around calls hold as for direct calls.

**Saving around a call.** A recursive function in zero page uses the same bytes at every depth. So
a call to a function in its cycle (itself, or one that can call it back) pushes, before the
arguments, the bytes of the caller's variables that it still reads after the call, and pulls them
back after the `JSR` (`callSave`, `callRestore`): `LDA v`, `PHA` ... `PLA`, `STA v`. A variable
counts if it is read in the call's statement outside the call, or anywhere after the statement;
inside a loop, every byte counts. A tail call saves nothing. `fibo` pushes n around
its first call only; the second is a jump:

```
    TSX             // room for another level? (below)
    CPX #0x30
    if (NC) { CRuntime.StackFull(); }
    L00:
    ...
    L02:
    LDA 0x72        // n, read by fibo(n - 2) after this call
    PHA
    LDA 0x73
    PHA
    LDA 0x72        // n - 1, into n itself
    if (Z) { DEC 0x73 }
    DEC 0x72
    cfibo();
    PLA
    STA 0x73
    PLA
    STA 0x72
    SEC             // n - 2, into n
    LDA 0x72
    SBC #0x02
    STA 0x72
    if (NC) { DEC 0x73 }
    JMP L00         // the tail call
```

**One parameter, worked out in place.** A function in zero page with one parameter that calls
itself works the argument out straight into the parameter, as an assignment does (`copySimple`,
`assignOp`): `fibo(n - 1)` is a `DEC` of n. With more parameters the arguments go through `ZP.TOP` and the 6502
stack, so a call among them cannot change one already stored.

**The 6502 stack.** A program starts with about 250 bytes of it (`cmain()` starts at `0xFD`). A
level of recursion takes 2 bytes (its return address), plus what its call saves, plus any value
waiting on the stack for the call's result: `fibo` takes 4 a level (n saved), `return n + sum(n -
1)` 6 (n saved, and n waiting as the left side of the `+`). A recursive function in zero page
starts with a check (`TSX`, `CPX #0x30`: 7 cycles): with 0x30 bytes or fewer left for its level,
the calls it makes and the BIOS, it calls `CRuntime.StackFull`, which prints `stack full` and
returns from `cmain()` with the stack it started with (as a break does), leaving `LastError`
`Failed` (2), the exit status. So `fibo` can go about 50 levels deep and `sum` about 34; a tail
call adds no level. A recursive function in a frame uses the heap's 1 KB block instead.

In the other-compilers measure `fibo` takes 272,205 cycles (about 143,700 more with a frame a call;
llvm-mos 294,435) and the program is 222 bytes (332). Tests: `CcTests.Recursion`
(`tests/TestData/C/recursion.c`: one, two and three parameters of each type, each other's, in a
loop, both sides of a `+`, arguments that are calls, a frame), `CcTests.FiboKeepsItsParameterInZeroPage`,
`CcTests.DeepRecursionStopsWithStackFull` (`sum(200)` prints `stack full`, the board carries on).

## What it writes

- A `program` that `uses "/usr/include/c/cruntime"`. Each C function `f` is a method `cf()`;
  `Hopper()` starts the runtime and calls `cmain()`. Its strings follow it as `const string sNNNN`.
- Types keep their width: `char` 8 bits (unsigned), `int` 16 bits (signed), `char*` 16 bits
  (unsigned), `long` 32 bits (signed). An operation works in the wider type of its operands
  (`char` with `char` gives `int`, except in comparisons).
- A value is worked on in `ZP.TOP`. A binary operation or comparison on two simple operands
  (variables and constants, not two frame variables) works on them where they are; one whose right
  side is simple uses it directly; otherwise the left value waits on the 6502 stack. `+ - & |`
  take it back a byte at a time (`fibo(n-1) + fibo(n-2)` is `CLC`, `PLA`, `ADC ZP.TOP0`,
  `STA ZP.TOP0`, `PLA`, `ADC ZP.TOP1`, `STA ZP.TOP1`); the others pull it into `ZP.NEXT` first. `variable = simple operand` copies it straight across, and `variable = a + b`
  (`- & |`, a zero page variable) puts the result straight into the variable when `b` is simple:
  `k += prime` is `LDA k, ADC prime, STA k`.
- `x * x` (`/`, `%`), the same zero page variable on both sides, loads it once into both
  `ZP.TOP` and `ZP.NEXT`: `LDA x`, `STA ZP.TOP0`, `STA ZP.NEXT0`, then the same for each byte.
- A signed `int` `/` or `%` whose left side is worked out (not a variable or constant) and whose right
  side is a constant or a zero page variable leaves the dividend in `ZP.TOP` and passes the divisor
  in A (low byte) and Y (high): `(a*a - b*b) / 50` is `LDA #0x32`, `LDY #0x00`, `CMath.Div16T()`
  (`Mod16T`), not a copy of `ZP.TOP` to `ZP.NEXT` and the divisor loaded into `ZP.TOP`. An
  [unsigned](#unsigned-arithmetic) one still makes the copy.
- `^` is `EOR`, worked out as `&` and `|` are: on two simple operands where they are (`a ^ b` is
  `LDA a`, `EOR b`, `STA ZP.TOP0` for each byte), and `x = x ^ y` straight into a zero page `x`.
  `~x` is `x ^ -1` (cc makes it so): `EOR #0xFF` on each byte; `~` of a constant is worked out
  when compiling, as `^` of two is.
- `<<` and `>>` by a constant are inline, a bit at a time, with the top byte in A: an `int`'s
  `x << 2` is `LDA x+1` ... `ASL ZP.TOP0`, `ROL A`, `ASL ZP.TOP0`, `ROL A`, `STA ZP.TOP1` (7
  cycles a bit); `x >> 1` is `CMP #0x80`, `ROR A`, `ROR ZP.TOP0` (9 cycles a bit: the sign comes
  in, as C's `>>` on a signed type; `LSR A` for a `char*`); a `long`'s rolls `ZP.TOP0-2` too. By
  a variable they call the runtime (`CShift`, [below](#the-runtime)) with the value in `ZP.NEXT`
  and the count in `ZP.TOP0`, which moves whole bytes first, then bits. The result has the left
  side's type (a `char`'s is an `int`). `1 << 4` and other `<<` of constants are worked out when
  compiling.
- `p = "text"` (a zero page `char*`, as a statement, or an argument) stores the string's address
  straight in `p`, without `ZP.TOP`.
- `x = x + 1`, `x += 1` and `x++` are `INC` (`- 1`: `DEC`) on a zero page variable. When `x = x + c`
  or `x += c` (`-`) is a statement and `c`'s last byte is 0 (`n = n + 7` for an `int`), that
  byte's `LDA`, `ADC #0x00`, `STA` is `if (C) { INC }` (`if (NC) { DEC }`): A and the flags are
  not needed after a statement.
- A multiply by a constant is shifts, adds and subtracts when the constant is at most three
  signed powers of 2 (its non-adjacent form), the highest 2^7 for an `int` (2^4 for a `long`):
  `x * 10` is `x`, shifted twice, plus `x`, shifted once (10 = 8 + 2); `x * 7` is 8x - x; `x * 100`
  is 128x - 32x + 4x. From the highest digit down, `r = x`, then for each place `r = 2r` and
  `+ x` or `- x` as its digit says, with `x` kept in `ZP.NEXT` (a power of 2 is shifts only:
  `2 * e` is `ASL`, `ROL`). `int`s wrap as C's do. Other constants (more digits, higher, 0,
  negative) call `CMath.Mul16` or `Mul32` (`Mul16U` when both sides are known not negative,
  [below](#unsigned-arithmetic)); a program whose every `*` is made inline does not use `CMath`
  (unless it has `/` or `%`).
- `p[i]` with `p` a zero page pointer and `i` a `char` variable or a constant 0..255 is
  `LDY i`, `LDA [p], Y` (and `STA [p], Y`); in a pointer loop (below) `a[v]` is `[p]`; other
  indexes add into `ZP.TOP`.
- Constant expressions (`+ - * & |`, and `/ %` on 0..32767) are worked out when compiling:
  `malloc(size + 1)` loads 8191.
- Conditions are branches. A comparison sets the flags and one branch goes on them (signed
  comparisons use `SBC` and the overflow flag). `&&`, `||` and `!` make no 0 or 1 when they
  are tested: each side branches on its own, left to right, and the right side runs only if
  the left did not decide (`a && b`: `a` false goes to the false place; `a || b`: `a` true goes
  to the true place); `!` turns the sense. `if` branches to `Lnn` (the else, or the end) when its
  condition does not hold; `while` and `for` are `loop` with that test at the top, branching
  to `Lnn` after the loop. `continue` in a `for` runs the `for`'s next expression first.
  As a value (`x = a && b;`, `!x`, `a < b`) a condition is 1 or 0: the branch, `LDA #1`,
  `BRA`, `LDA #0`.
- **Variables in zero page.** cc finds which functions call which. A function that is not
  recursive (cannot call itself, directly or through others), or is recursive with at most 8
  bytes of variables, keeps its locals and parameters at fixed zero page addresses after the
  globals. Functions that can be active at the same time get addresses that do not overlap
  (functions in one cycle may share: their calls save what they need); others share. A caller
  stores the arguments there and calls ([Calls](#calls)).
- **Frames for the rest.** A recursive function with more variables (and a `main` with
  parameters, or one that would not fit below `0xE0`) keeps them in a frame: `[CRuntime.FP], Y`,
  locals first, then the arguments. It moves `FP` down by its locals' size when it starts and
  back by its frame's size when it returns; a call moves `FP` down by its arguments' size and
  stores them there, below the caller's frame ([below](#function-calls)). Frames are in a 1 KB
  block of the heap, so a frame's variables take none of the 6502 stack.
- Globals are in zero page from `0x70` (as wide as their type), then the functions' variables, up to
  `0xDF`.
- `const` numbers are written where they are used; a `const char*` is a `const string cname`, or
  from bytes (`{ 1, 0, 2 }`) a `const byte[] cname`, every byte as written, 0s too, 16 to a line.
- A program that calls nothing in the runtime uses `czp` (the zero page names and
  `HOPPER_BIOS_APPLET`) alone.
- A `float` (or `double`, the same type) is 4 bytes, like a `long`, and moves the same way; its operations are calls
  (`CFloat.Mul` ...) with the left side in `ZP.NEXT` and the right in `ZP.TOP`. A float literal
  becomes its IEEE bytes when cc compiles (an integer where a float is wanted too), and `-x`
  flips the sign bit.
- `printf` is taken apart when compiling: its text in strings, each conversion a runtime call.

## Unsigned arithmetic

An `int` `*`, `/` or `%` whose two sides cc knows are not negative calls `CMath.Mul16U`,
`Div16U` or `Mod16U`, which handle no signs; the signed `Mul16`, `Div16` and `Mod16` make the
sizes positive around them and set the result's sign after. `cc` works this out after the parser
(`Applets/C/Signs.asm`; cc2 has no room for it) and marks the operation's node (`iUnsigned`,
which `AST.CreateNode` leaves 0); cc2 writes the `U` routine for a marked one.

Known not negative:

- a literal 0..32767, and a `char` local;
- a `/` or `%` of two of these;
- an `int` local of the function (not a parameter or a global) whose every store is one of
  these, or its `v++` as the next of a `for` whose condition is `v <` an `int` literal or an
  `int` or `char` local, or `v <=` a literal under 32512, when that `for`'s condition and body
  do not store `v` (so `v++` cannot pass 32767).

For each function every `int` local starts as a candidate, and walks of the body drop each one a
store does not keep, until a walk drops none. In the cruncher `n` and `k` (for counters from 1
and 2) and `l = n / k` are not negative: `n / k` is `Div16U` and `l * k` is `Mul16U`. A variable
is one or the other for the whole function: a second `for` that stores its counter in its body
makes the counter signed everywhere. Anything unsure stays signed, which is always right
(`tests/TestData/C/signs.c`). The look costs `cc` 0.85 KB.

## switch

cc2 has no `switch`: cc makes each one an `if` chain in a loop that runs once (`for (;;)`,
`Parser.parseSwitch`), so `break` leaves it as it leaves a loop:

```c
switch (c) {                        {   f = 0;
    case 'a':                           for (;;) {
        r = r + 1;                          if (c == 'a') { f = 1; r = r + 1; }
    default:                                if (f || !(c == 'b' || c == 'c')) { f = 1; r = r + 10; }
        r = r + 10;                         if (f || c == 'b') { r = r + 100; break; }
    case 'b':                               if (c == 'c') { r = 5; }
        r = r + 100;                        break;
        break;                          }
    case 'c':                       }
        r = 5;
}
```

- A segment is a run of labels and the statements after them. Its test is its cases' values,
  `||`ed (`t == 1 || t == 2`), in order: no jump table, so a switch with n cases tests up to n
  values; a segment that ends with `break` (or `return`) leaves the loop when it ran, so the tests
  after it do not run. A `default` last needs no test (it is reached only when nothing matched); a
  `default` before other cases is `!(t == each case after it)`.
- Fall-through: a segment that may run on into the next (it does not end with `break` or
  `return`) sets a flag `f` first, and the next is tested as `f || ...`. Only a switch with such a
  segment, or a `continue`, has `f` (a `char`).
- `continue` (not in a loop in the switch) is `{ f = 2; break; }`, and the loop is followed by
  `if (f == 2) continue;`, which goes to the loop around the switch (or does the same again for a
  switch around this one).
- The value is worked out once: a variable (or a constant) is tested where it is; anything else
  goes into a temporary `t` first, of the value's type (`char`, `int`, or `long`, which `cc`'s
  `Signs` works out after the parser). `t` and `f` are locals of the function, named `1t` and `1f`
  and the switch's number in two letters (no C name starts with a digit), put first in its body:
  in zero page with its other variables, or in its frame. In the example `c` is a parameter: no `t`.

`kind()` in `tests/TestData/C/switch.c` (the example) has, for its default's test:

```
    LDA 0x8F        // f
    BNE L10
    LDA 0x92        // c
    CMP #0x62
    BEQ L0E
    LDA 0x92
    CMP #0x63
    BEQ L0E
    L10:
    LDA #0x01       // f = 1
    STA 0x8F
```

It costs `cc` 2.0 KB (the parser's `switch`, 1.6 KB, and its temporaries' types in `Signs`) and
`cc2` nothing. Tests: `CcTests.Switch` (`tests/TestData/C/switch.c`: cases, a `default` last,
first and in the middle, fall-through, `break` in an `if` in a case, `return`, on a `char`, an
`int`, a `long`, an expression and a call, in a `for`, a `while` and a switch, a loop in a
switch, a switch in a loop cc keeps a pointer for).

## Function calls

A call to a function whose variables are in zero page stores the arguments there and is a
`JSR` ([Calls](#calls)). A call to one with a frame (a recursive function with more than 8 bytes
of variables) is, for `f(n - 1)` with `n` an `int` parameter of the caller's frame:

```
    SEC                 // the argument, n - 1, in ZP.TOP
    LDY #0
    LDA [CRuntime.FP], Y
    SBC #0x01
    STA ZP.TOP0
    INY
    LDA [CRuntime.FP], Y
    SBC #0x00
    STA ZP.TOP1
    CLC                 // FP down 2 bytes for the argument
    LDA 0x5A
    ADC #254
    STA 0x5A
    if (NC) { DEC 0x5B }
    LDY #0
    CRuntime.Store16();
    cf();
```

and a return from it is `CLC`, `LDA 0x5A`, `ADC` its frame's size, `STA 0x5A`,
`if (C) { INC 0x5B }` and `return;`. `0x5A`-`0x5B` is `CRuntime.FP`. Each move of `FP` is
written where it is needed: 13 cycles (17 when it crosses a page) and 11 bytes. A call to a
runtime routine for it would take 25 to 31 cycles and 5 bytes; only `main`'s arguments use one
(`CRuntime.Enter`). A function with locals moves `FP` once more when it starts. A call's other
arguments wait on the 6502 stack while the last is worked out and are stored from there.

## The peephole window

AsmOut keeps the last plain instructions it was given (up to 9 lines, each up to 19 characters) in
a window before it writes them, and rewrites them there. Any other line (`{`, `}`, `if`, `loop`, a
label, a call, a branch, a long line) writes the window out first, so a rule never looks past one,
and the line after a branch over it is never changed (`BVC +2` skips it).

The window's 240 bytes and the 256-byte output buffer are one heap block. When there is room (cc2
always: 752 bytes) each starts a page, so no `[ptr], Y` on them crosses one; otherwise (pas, whose
symbol table leaves 576 bytes) the window follows the buffer wherever the block is.

| Lines | Become | When |
|---|---|---|
| `STA x`, `LDA x` | `STA x` | A set the flags before the `STA` (`LDA`, `ADC`, `PLA` ...); not through a pointer |
| `STZ x`, `LDA x` | `STZ x`, `LDA #0x00` | |
| `LDA v`, `STA a`, `LDA v` | `LDA v`, `STA a` | `a` not through a pointer |
| `LDA ZP.TOPk` | `LDA` of the constant, variable (`0xNN`) or register last stored there | Nothing between changed it (no store through a pointer for a variable) |
| `STA ZP.TOPk` ... `STA ZP.TOPk` | the second store only | Nothing between reads `ZP.TOPk` (`[ZP.TOP]` reads it); the same for `ZP.NEXTk` |
| `LDA a`, `LDA b` | `LDA b` | `a` not through a pointer |

Together they move values without the round trip through `ZP.TOP`: pushing `x` was
`LDA x`, `STA ZP.TOP0`, `LDA x+1`, `STA ZP.TOP1`, `LDA ZP.TOP1`, `PHA`, `LDA ZP.TOP0`, `PHA`
and is now `LDA x+1`, `PHA`, `LDA x`, `PHA` when the next value overwrites `ZP.TOP`. Programs are
up to 9% smaller (`features.c` 3%, `snake.c` 7%: 5,456 to 5,073 bytes, `mandel.c` 9%: 1,199 to
1,089; `sieve.c` and `hello.c` do not change) and `mandel.c` is 3% faster. Tests: `CcTests.PeepholeRules` runs AsmOut alone on each rule and on the cases it
must leave (`tests/TestData/C/PeepTest.asm`).

## Pointer loops

A `for` or `while` loop keeps a pointer instead of an index when all of these hold (in a
function whose variables are in zero page):

- Its condition is `v < b`, `v <= b`, `v > b`, `v >= b` or `v != b`: `v` an `int` variable, `b` a
  constant 0..32767 or an `int` or `char` variable.
- The loop changes `v` only by steps at its top (its `for`'s next, or statements of its body,
  not inside an `if` or another loop): `v++`, `v--`, `v += s`, `v -= s`, `s` a constant or a
  variable.
- It indexes a `char*` `a` with `v` (`a[v]`), and changes neither `a`, `b` nor `s`.
- If it calls one of the program's functions, none of those four variables is a global.

Then `p = a + v` and the end (`a + b`) are worked out before the loop, `a[v]` is `[p]` (other
uses of `v` see `v = p - a`, worked out before the statement that reads it), a step moves `p`,
and the loop is tested at its bottom, jumping back to its top (`Lnn:`; `break` goes to `Lnn+1:`):

| The loop | Its test | Before the loop |
|---|---|---|
| One step, of 1 or -1 | `p != end` (the end one past the bound for `<=` and `>=`) | The condition, unless the `for` starts `v` at a constant that meets it |
| Steps up (`<`, `<=`) | `p < end`, `p <= end`, in order; a step that carries ends the loop; an end past 0xFFFF is 0xFFFF | The condition |
| Steps down to a constant (`>`, `>=`) | `p > end`, `p >= end`, in order; a step that borrows ends the loop | The condition |

A loop tested in order must index `a[v]` in its first statement, so that `p` stays in memory
while the loop runs. Its test looks at the high bytes first and at the low bytes only when they
are the same, and a step written last (nothing after it, as in `k += prime` closing a `while`)
leaves `p`'s high byte in A, so the test does not load it again. `sieve.c`'s inner loop is

```
    CLC
    L0A:
    LDA #0x00
    STA [0x80]      // flags[k] = 0
    LDA 0x80        // k += prime (C is clear here)
    ADC 0x7A
    STA 0x80
    LDA 0x81
    ADC 0x7B
    STA 0x81
    BCS L0B         // past 0xFFFF
    CMP 0x83        // the end's high byte
    BCC L0A
    BNE L0B
    LDA 0x80
    CMP 0x82
    BCC L0A
    BNE L0B
    CLC
    BCC L0A
L0B:
```

33 cycles a store while `p`'s page is below the end's (`Benchmarks/Sieve.asm`'s strike takes 44).
Up: `BCC Lnn`, `BNE Lnn+1`, then the low bytes, `BCC Lnn` (and for `<=` `BNE Lnn+1`, `CLC`,
`BCC Lnn`); down: `BCC Lnn+1`, `BNE Lnn`, the low bytes, (`BEQ Lnn+1` for `>`) `BCS Lnn`. Every way
back to the top leaves C as a step's `CLC` (up) or `SEC` (down) would, and the loop sets it so
before its top, so a step needs neither when nothing that may change C comes before it in the
body (every line but `LDA`, `STA`, `STZ`, `PHA`, `PLA`, `TXA` and `TYA` sets AsmOut's `Touched`,
so a label, a branch or a call does too).

A loop stepping up by 1 and tested with `!=` is a **Y loop** when nothing in it uses `Y` (no
calls, `*`, `/`, `%`, floats, or other `p[i]` with a `char` or constant `i`) and it is in no other
Y loop. Before it, the base moves so that its page ends at the end: `p`'s low byte becomes the
end's, and `p`'s high byte and `Y` hold the rest (`[p], Y` is still `a[v]`). The loop then goes on
while `Y` does not wrap to 0, and only then looks at the page: 5 cycles a step, not 11. A `for`'s
`v++` writes only `INY`, and its test finishes the step; a step elsewhere is written in full and
the test starts with `TYA`. The end's low byte then holds `q`, the end's low byte less `a`'s, and
one more zero page byte of the function `-(a's high byte + q's borrow)`, so `v = Y + q` costs what
`v = p - a` did (`CLC`, `TYA`, `ADC q`, `STA`, `LDA p+1`, `ADC`, `STA`).

`v` is worked out after the loop only if code after it may read it (a later `for` that sets `v`
first does not). planFrames counts the pointer loops nested in each function and gives the
function 4 zero page bytes after its variables for each level (at most 4 levels), and one more
for a Y loop. In `sieve.c` all three loops are pointer loops, and the fill and the scan are Y
loops; the fill loop is

```
    SEC             // Y and p: flags - the end's low byte; p's low byte the end's
    LDA 0x70
    SBC 0x7E
    TAY
    LDA 0x71
    SBC #0x00
    STA 0x7D
    LDA 0x7E
    STA 0x7C
    SEC             // q and -(a's high byte + borrow), for v
    SBC 0x70
    STA 0x7E
    LDA #0x00
    SBC 0x71
    STA 0x84
    {
        L04:
        LDA #0x01
        STA [0x7C], Y
        INY
        BNE L04
        INC 0x7D
        LDA 0x7D
        CMP 0x7F    // the end's page: flags + 8191
        BNE L04
    }
    L05:
```

## Ctrl+C

A program stops on Ctrl+C or the NMI button as if `main` had returned: `CRuntime.Stop()` runs,
nothing is printed, the exit status is 0. It stops wherever it is (an endless loop, a pointer
loop stepping by 0, a deep recursion), and its loops carry no check: the BIOS sends it to its
break handler ([API.md](../../../Docs/API.md#break-handler), BIOS 1.5). `cmain()` starts by keeping
the stack in 0x66 and making `cbreak()` the handler:

```
TSX
STX 0x66
LDA #(cbreak % 256)
STA 0x0643
LDA #(cbreak / 256)
STA 0x0644
```

`cbreak()`, after the functions, puts that stack back and returns from `cmain()` to `Hopper()`,
which stops the runtime:

```
cbreak()
{
    LDX 0x66
    TXS
}
```

A break that comes during a BIOS call (a `printf`, an `fputc` writing a sector) waits for the call
to finish, so a file is never left half written. The BIOS's break flag is left set, so the shell
drops the chained lines up to the first `!` line, which runs (turbo's `!turbo` line brings turbo
back). A program waiting in `getch()` gets Ctrl+C as the key 3 instead (`Tools/Capture.c` aborts
that way). Pascal programs do the same ([Pas.md](../../Pascal/Docs/Pas.md)).

It costs a program 17 bytes (the six instructions and `cbreak()`) and no cycles while it runs. Tests: `CcTests.ABreakStopsTheProgram`
(an endless loop, a pointer loop stepping by 0 and a recursion, by Ctrl+C and by NMI),
`BreakHandlerTests` (a break during a file write, `getch()`),
`TurboTests.CtrlCStopsAnEndlessProgramAndComesBackToTurbo`.

## The runtime

`Applets/C/Runtime` (`/usr/include/c` on the board). A program `uses` only the units it calls: cc
works them out from the tree before it writes any code (the built-ins called, any `*`, `/` or `%`,
whether a function keeps a frame) and writes the `uses` lines at the top, so asm reads only those.

| Unit | Has | A program uses it if |
|---|---|---|
| `CZP` | The zero page names (`unit ZP`) | Always (the others use it) |
| `CRuntime` | The frames (`FP`, the frames' block, loads and stores), `main`'s arguments, `Allocate` | A function keeps a frame, or `main` has parameters |
| `CMath` | `int` `*`, `/`, `%`, native, on the sizes: unsigned (`Mul16U`, `Div16U`, `Mod16U`), the signed ones making the sizes positive around them; `Div16T` and `Mod16T` take the dividend in `ZP.TOP` and the divisor in A and Y (`Div16T` goes straight to `Div16U` when both are not negative); a multiply with the smaller as the multiplier (8 x 8 bits unrolled when both are under 256); a divide that takes only the passes a quotient bit can need (a divisor under 256 a byte at a time with the remainder in A, a first byte under the divisor taken as the remainder and, for a divisor under 128, the last byte's 8 passes unrolled; a divisor of 256 or more 8 passes, those a remainder under 128 cannot reach only shifts, none for a dividend under 256) | It has an `int` `/`, `%`, or a `*` not made inline |
| `CMath32` | `long` `*` (the smaller as the multiplier), `/` and `%` (a divisor under 256 a byte at a time; leading zero bytes of the dividend skipped), as `CMath32.Mul`, `Div`, `Mod` | It has a `long` `/`, `%`, or a `*` not made inline |
| `CShift` | `<<` and `>>` by a variable: `Shl16`, `Shr16` (arithmetic), `Shr16U` (logical, for a `char*`), `Shl` and `Shr` (`long`); whole bytes, then bits | It has a `<<` or `>>` not made inline |
| `CPrint` | `putchar` and printf's text and conversions (`%d %ld %u %x %X %s %c %%`, a width for `%x`) | It calls `printf` or `putchar` |
| `CIo` | `getch`, `kbhit`, `millis`, `seconds`, `delay`, `pinMode`, `digitalWrite`, `malloc`, `free` | It calls one of them |
| `CFile` | `fopen`, `fclose`, `fgetc`, `fputc`, `fread`, `fwrite` (the BIOS's one `FILE*`, [API.md](../../../Docs/API.md#c-style-file-io)), `dirEntry` (a folder's entries, through FileEntry) | It calls one of them |
| `CFloat` | `float`: `+ - * /` (NEXT op TOP into TOP), conversions to and from `long`, printf's `%f`; it uses `System/Float.asm` (on the board `/usr/include/system/float.asm`, with the `floatprint.asm` it uses) and its faster `FloatAdd.asm` and `FloatMul.asm` (with `FloatSq.asm`; the first multiply takes 2K of the heap for FloatMul's tables), and the program calls Float's compares (`Float.LT` ...) directly | It has a `float` (a variable, a literal, a function's type, a `%f`) |
| `COled` | The OLED (below) | It calls an `oled` function |

Zero page: `0x5A-0x66` (`CRuntime` 0x5A-0x5E, `CMath` 0x5F-0x60, `CMath32` 0x61-0x65, `CPrint` 0x5E; 0x66 the stack
`cmain()` started with, for `cbreak()`).

None uses a System or Interface unit: the BIOS calls are made by their numbers. Every name and
token costs asm's time and memory on the board: `hello` needs only `CZP` and `CPrint`, and cc and
asm make it in 0.19 s.

## COled

`Applets/C/Runtime/COled.asm` (`/usr/include/c/coled.asm` on the board): the 128 x 64 SSD1306
OLED at I2C address 0x3C, as a unit asm builds into the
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

- A `long` `*`, `/`, `%`, or a float's `+ - * /` or compare, on two simple operands loads the
  left one into `ZP.TOP` before `ZP.NEXT`, and the four `LDA x`, `STA ZP.TOPk` stay: they are out
  of the peephole window when `ZP.TOP` is stored again (an `int`'s two are inside it and go). Each
  costs 16 bytes and 24 cycles, of about 780 for a float multiply and 390 for an add: in the
  samples' output 5 in `fmandel.c` (all in its inner loop: about 3% of its time, 80 bytes), 2 each
  in `snake.c` and `pong.c` (their `random()`: 32 bytes), none in `sieve.c`, `mandel.c`, `crunch.c`
  or `Fibo.c`. Loading the left side straight into `ZP.NEXT` takes about 40 bytes of `cc2` (it has
  323 to spare below `Tree.treePage`).
- `p[i]` with an `int` index outside a pointer loop adds `p + i` into `ZP.TOP` each time (13 bytes,
  20 cycles, then `LDA [ZP.TOP]`; with the high byte added and `Y` = the low byte it is no
  shorter). The samples, tools and tests have 16: `snake.c` 9, `HexDump.c` 4, `recursion.c` 2 and
  `mandel.c`'s `glyphs[n]`, once a character (1,975 times); none in a benchmark's loop.
- A pointer loop keeps one array: `b[v]` beside `a[v]` uses `v = p - a`. No sample has such a loop
  that runs more than a few steps (`snake.c` sets up `sx` and `sy` in one, 3 steps a game); a
  second pointer would need its own planning in `cc2` (pointer loops took 3.8 KB). Loops over
  `int` pointers or `char` variables, and loops whose bound changes, keep their index.
- Small functions are not inlined. The samples' smallest are 18 instructions called from 2
  places (`pong.c`'s `newGame`, `snake.c`'s `abs`), where a copy at each call would be larger; 7
  functions in `snake.c` and `pong.c` are called once (a `JSR` and `RTS` each: 4 bytes and 12
  cycles a call, none in a loop that matters); the benchmarks are one `main` (`sieve.c`, `mandel.c`,
  `crunch.c`) or recursive (`Fibo.c`). Inlining needs each argument mapped to the callee's
  parameters in `cc2`, which has 168 bytes to spare below `Tree.treePage`.
- The peephole window sees only straight runs of plain instructions: nothing across a block,
  label or call. In the samples' output almost nothing would gain: a call takes A or may change
  what was stored, a label is always reached by a branch, and a block's end joins two ways in.
- As one program cc was 20.1 KB before pointer loops (3.8 KB) and the peephole window (1.5 KB);
  sharing code (`AST.PushIdx` / `PopIdx` / `PeekIdx` for the 140 places that kept IDX on the
  stack, and small writing helpers) won back 0.7 KB.
- A pointer loop's set-up (the end and `p`) is a little larger
  than the index code it replaces.
- A Y loop that only stores a constant (`sieve.c`'s fill) loads the constant again for each byte
  (`LDA #0x01`, `STA [p], Y`: 13 cycles a byte, the assembly's 11). Keeping it in A (and testing
  the page with X) would take 1.4% off the sieve, but its code (about 200 bytes) does not fit
  below `Tree.treePage` (`cc2` has 168 bytes to spare).
- The inner loop's end (`a + the bound`) is worked out each time the loop starts, though neither
  changes in the loop around it.
- A value that goes to a frame variable (a large recursive function's) always passes through `ZP.TOP`.
- A call to a function with a frame still costs it: two moves of `FP` and its arguments' stores
  ([above](#function-calls)).
- Recursion in zero page is limited by the 6502 stack (about 50 levels for `fibo`, fewer with
  more to save; [The 6502 stack](#calls)); a recursive function in a frame is not, but is slower.
- The save around a call is per byte and conservative: a variable read anywhere in the call's
  statement or after it is saved, even where it is read before the call (`n + f(n - 1)`) or a
  path writes it first. Only a one-parameter function's calls to itself work their argument out
  in place.
- Saving around calls, working one argument out in place and the stack check take about 750 bytes
  of cc2, which sets `treePage` (0x61).
- A call's name is still compared letter by letter with the built-in functions' names (`printf`
  ..., a list of lengths and letters, so a name that differs is passed in one step), and `main`
  by its letters: they are not in the name table.
- The batches (Tree's passes and cc2's loading) made `cc` 0.9 KB and `cc2` 0.6 KB larger, which
  every compile loads: `cc hello` takes 28,700 cycles (0.9%) more for it, while the larger samples
  compile faster with the tree's own memory (`snake.c` 1.1%). A size pass could win it back.
- Programs with more than 126 functions are not taken (error 0x0C; `AsmGen.maxFunctions`). cc2's
  table of them takes 19 bytes a function: which each can reach (16), its node (2), its place (1),
  and two more rows of 16 (the functions whose names are used as values, and those that call
  through a pointer).
- Labels (`Lnn`, for conditions and loops) are numbered across the program in one byte, so a
  function with more than about 128 conditions and loops would use a number twice.
- A `switch` is a chain of tests in order (no jump table): its last case is tested after all the
  others, and a `default` before other cases tests them again. Duplicate case values are not
  refused (the first wins). Each switch whose value is not a variable has a temporary, and one
  that falls through or has a `continue` a flag: a byte or more of the function's variables each,
  which can tip a recursive function past 8 bytes into a frame.
- A shift by a constant is a bit at a time: an `int`'s `x >> 8` is 8 steps (78 cycles) where
  moving a byte would be about 12; byte moves would take about 60 bytes of `cc2` (it has 168 to
  spare). By a variable, `CShift` moves whole bytes first.
- Only `+=`, `-=`, `<<=` and `>>=`: no `^=`, `&=`, `|=`, `*=` ... (cc makes `x op= e` into
  `x = x op e`, so each would cost `cc` a token and a case, `cc2` nothing).
- `%x` prints whole bytes in upper case (`%lx` of 100000 is `0186A0`).
- A large program's `.asm` may not fit in asm's memory ([Asm.md](../../../Docs/Asm.md#open-issues)).

- Compiling: asm is more than half of it (snake.c: cc 0.30 s, cc2 0.73 s, asm 1.46 s;
  [Compile time](#compile-time)); a name in cc2 is found by walking the tree's lists.
- A variable is known not negative only from its stores in its own function: a parameter, a
  global, a `while` loop's counter and `v += 1` stay signed.
- `CMath`'s unrolled passes make it 0.2 KB larger in a program (`mandel.c` 1,195 bytes, of which
  `cmain` is 635). asm reads all of `CMath`'s source, so `Div16T` and `Mod16T` take about 200
  bytes of asm's arena even from a program that does not call them (`fmandel.c`: 2,227 bytes left,
  [Asm.md](../../../Docs/Asm.md#memory)). The `long` routines are a unit of their own (`CMath32`), so a program without
  a `long` `*`, `/` or `%` does not have asm read them, and Install /usr gives both units pre-built
  images ([AsmUnits.md](../../../Docs/AsmUnits.md)).

Tests: `tests/Hopper6502.Bios.Tests/CcTests.cs` (the samples, the tools Type, HexDump, ZP and
Capture, `tests/TestData/C/features.c`, `loops.c` (pointer loops and the loops beside them), `ordered.c` (pointer loops tested in order, crossing pages and ending on every byte of one),
`conds.c` (`&&`, `||` and `!` as branches and as values),
`bits.c` (`^ ~ << >>` on `char`, `int` and `long`, by constants and variables, `<<=` and `>>=`),
`switch.c` ([switch](#switch)),
`mul.c` and `mulcall.c` (multiplies by constants, inline and through `CMath`), `carry.c` (adds
and subtracts that carry into a high byte), `signs.c` (the unsigned routines only where both
sides are known not negative), `fsteps.c` (`++` and `--` on floats, `double`),
signed ints, blink, main's arguments, the two programs: `TreePage`, `ALargeProgramFits`, an error in
either half stopping the chain), `OledTests.cs`, and the benchmarks.

## Appendix: sieve.c, compiled

`sieve.c` (`Applets/C/Samples/sieve.c`, the Speed table's sieve), and the whole program cc and asm
make from it now: 512 bytes at 0x0B00-0x0CFF, every routine (`cmain`, cc's own
`cbreak` and `Hopper`, and those of the runtime it uses) and its strings. Each row is an address,
its bytes and the instruction there, disassembled; after the `;`, the line of cc's output (`sieve.asm`)
or of the runtime's source it came from, where that line is not the instruction as it is. cc writes
no C line numbers into its output, so the code follows the C in order but is not marked by line.
`CcAppendixTests` makes this appendix: it fails, and rewrites it, when cc writes something else.

### The C source

```c
// The BYTE sieve: Jim Gilbreath, BYTE, September 1981. 8191 flags, 10
// iterations. The same work as Benchmarks/Sieve.asm and VM/Samples/Sieve.vma:
// prints "1899 primes". Time it with `time sieve`.
const int size = 8190;

void main() {
    char* flags;
    int iter;
    int count;
    int i;
    int k;
    int prime;

    flags = malloc(size + 1);
    if (flags == 0) {
        printf("Not enough memory\n");
        return;
    }
    printf("10 iterations\n");
    for (iter = 1; iter <= 10; iter++) {
        count = 0;
        for (i = 0; i <= size; i++) {
            flags[i] = 1;
        }
        for (i = 0; i <= size; i++) {
            if (flags[i]) {
                prime = i + i + 3;
                k = i + prime;
                while (k <= size) {
                    flags[k] = 0;
                    k += prime;
                }
                count++;
            }
        }
    }
    printf("\n%d primes\n", count);
    free(flags);
}
```

### The program

```
; CProgram.Hopper()   sieve.asm   3 bytes
0B00  4C 03 0B  JMP 0x0B03          ; cmain();

; CProgram.cmain()   sieve.asm   384 bytes
0B03  BA        TSX
0B04  86 66     STX 0x66
0B06  A9 83     LDA #0x83           ; LDA #(cbreak % 256)
0B08  8D 43 06  STA 0x0643
0B0B  A9 0C     LDA #0x0C           ; LDA #(cbreak / 256)
0B0D  8D 44 06  STA 0x0644
0B10  A9 FF     LDA #0xFF
0B12  85 12     STA 0x12            ; STA ZP.TOP0
0B14  A9 1F     LDA #0x1F
0B16  85 13     STA 0x13            ; STA ZP.TOP1
0B18  20 87 0C  JSR 0x0C87          ; CIo.Malloc();
0B1B  A5 12     LDA 0x12            ; LDA ZP.TOP0
0B1D  85 70     STA 0x70
0B1F  A5 13     LDA 0x13            ; LDA ZP.TOP1
0B21  85 71     STA 0x71
0B23  A5 70     LDA 0x70
0B25  05 71     ORA 0x71
0B27  D0 08     BNE 0x0B31          ; BNE L00
0B29  A9 D5     LDA #0xD5           ; LDA #(s0000 % 256)
0B2B  A0 0C     LDY #0x0C           ; LDY #(s0000 / 256)
0B2D  20 9D 0C  JSR 0x0C9D          ; CPrint.Text();
0B30  60        RTS                 ; return;
0B31  A9 E8     LDA #0xE8           ; LDA #(s0001 % 256)
0B33  A0 0C     LDY #0x0C           ; LDY #(s0001 / 256)
0B35  20 9D 0C  JSR 0x0C9D          ; CPrint.Text();
0B38  A9 01     LDA #0x01
0B3A  85 72     STA 0x72
0B3C  64 73     STZ 0x73
0B3E  A9 0A     LDA #0x0A
0B40  C5 72     CMP 0x72
0B42  A9 00     LDA #0x00
0B44  E5 73     SBC 0x73
0B46  50 02     BVC 0x0B4A          ; BVC +2
0B48  49 80     EOR #0x80
0B4A  10 03     BPL 0x0B4F          ; BMI L02
0B4C  4C 60 0C  JMP 0x0C60
0B4F  64 74     STZ 0x74
0B51  64 75     STZ 0x75
0B53  18        CLC
0B54  A5 70     LDA 0x70
0B56  69 FF     ADC #0xFF
0B58  85 7E     STA 0x7E
0B5A  A5 71     LDA 0x71
0B5C  69 1F     ADC #0x1F
0B5E  85 7F     STA 0x7F
0B60  38        SEC
0B61  A5 70     LDA 0x70
0B63  E5 7E     SBC 0x7E
0B65  A8        TAY
0B66  A5 71     LDA 0x71
0B68  E9 00     SBC #0x00
0B6A  85 7D     STA 0x7D
0B6C  A5 7E     LDA 0x7E
0B6E  85 7C     STA 0x7C
0B70  38        SEC
0B71  E5 70     SBC 0x70
0B73  85 7E     STA 0x7E
0B75  A9 00     LDA #0x00
0B77  E5 71     SBC 0x71
0B79  85 84     STA 0x84
0B7B  A9 01     LDA #0x01
0B7D  91 7C     STA [0x7C], Y
0B7F  C8        INY
0B80  D0 F9     BNE 0x0B7B          ; BNE L04
0B82  E6 7D     INC 0x7D
0B84  A5 7D     LDA 0x7D
0B86  C5 7F     CMP 0x7F
0B88  D0 F1     BNE 0x0B7B          ; BNE L04
0B8A  18        CLC
0B8B  A5 70     LDA 0x70
0B8D  69 FF     ADC #0xFF
0B8F  85 7E     STA 0x7E
0B91  A5 71     LDA 0x71
0B93  69 1F     ADC #0x1F
0B95  85 7F     STA 0x7F
0B97  38        SEC
0B98  A5 70     LDA 0x70
0B9A  E5 7E     SBC 0x7E
0B9C  A8        TAY
0B9D  A5 71     LDA 0x71
0B9F  E9 00     SBC #0x00
0BA1  85 7D     STA 0x7D
0BA3  A5 7E     LDA 0x7E
0BA5  85 7C     STA 0x7C
0BA7  38        SEC
0BA8  E5 70     SBC 0x70
0BAA  85 7E     STA 0x7E
0BAC  A9 00     LDA #0x00
0BAE  E5 71     SBC 0x71
0BB0  85 84     STA 0x84
0BB2  B1 7C     LDA [0x7C], Y
0BB4  D0 03     BNE 0x0BB9          ; BEQ L08
0BB6  4C 46 0C  JMP 0x0C46
0BB9  18        CLC
0BBA  98        TYA
0BBB  65 7E     ADC 0x7E
0BBD  85 76     STA 0x76
0BBF  A5 7D     LDA 0x7D
0BC1  65 84     ADC 0x84
0BC3  85 77     STA 0x77
0BC5  18        CLC
0BC6  A5 76     LDA 0x76
0BC8  65 76     ADC 0x76
0BCA  85 12     STA 0x12            ; STA ZP.TOP0
0BCC  A5 77     LDA 0x77
0BCE  65 77     ADC 0x77
0BD0  85 13     STA 0x13            ; STA ZP.TOP1
0BD2  18        CLC
0BD3  A5 12     LDA 0x12            ; LDA ZP.TOP0
0BD5  69 03     ADC #0x03
0BD7  85 7A     STA 0x7A
0BD9  A5 13     LDA 0x13            ; LDA ZP.TOP1
0BDB  69 00     ADC #0x00
0BDD  85 7B     STA 0x7B
0BDF  18        CLC
0BE0  A5 76     LDA 0x76
0BE2  65 7A     ADC 0x7A
0BE4  85 78     STA 0x78
0BE6  A5 77     LDA 0x77
0BE8  65 7B     ADC 0x7B
0BEA  85 79     STA 0x79
0BEC  A9 FE     LDA #0xFE
0BEE  C5 78     CMP 0x78
0BF0  A9 1F     LDA #0x1F
0BF2  E5 79     SBC 0x79
0BF4  50 02     BVC 0x0BF8          ; BVC +2
0BF6  49 80     EOR #0x80
0BF8  30 46     BMI 0x0C40          ; if (PL)
0BFA  18        CLC
0BFB  A5 70     LDA 0x70
0BFD  69 FE     ADC #0xFE
0BFF  85 82     STA 0x82
0C01  A5 71     LDA 0x71
0C03  69 1F     ADC #0x1F
0C05  85 83     STA 0x83
0C07  90 06     BCC 0x0C0F          ; if (C)
0C09  A9 FF     LDA #0xFF
0C0B  85 82     STA 0x82
0C0D  85 83     STA 0x83
0C0F  18        CLC
0C10  A5 70     LDA 0x70
0C12  65 78     ADC 0x78
0C14  85 80     STA 0x80
0C16  A5 71     LDA 0x71
0C18  65 79     ADC 0x79
0C1A  85 81     STA 0x81
0C1C  18        CLC
0C1D  A9 00     LDA #0x00
0C1F  92 80     STA [0x80]
0C21  A5 80     LDA 0x80
0C23  65 7A     ADC 0x7A
0C25  85 80     STA 0x80
0C27  A5 81     LDA 0x81
0C29  65 7B     ADC 0x7B
0C2B  85 81     STA 0x81
0C2D  B0 11     BCS 0x0C40          ; BCS L0B
0C2F  C5 83     CMP 0x83
0C31  90 EA     BCC 0x0C1D          ; BCC L0A
0C33  D0 0B     BNE 0x0C40          ; BNE L0B
0C35  A5 80     LDA 0x80
0C37  C5 82     CMP 0x82
0C39  90 E2     BCC 0x0C1D          ; BCC L0A
0C3B  D0 03     BNE 0x0C40          ; BNE L0B
0C3D  18        CLC
0C3E  90 DD     BCC 0x0C1D          ; BCC L0A
0C40  E6 74     INC 0x74
0C42  D0 02     BNE 0x0C46          ; if (Z)
0C44  E6 75     INC 0x75
0C46  C8        INY
0C47  F0 03     BEQ 0x0C4C          ; BNE L06
0C49  4C B2 0B  JMP 0x0BB2
0C4C  E6 7D     INC 0x7D
0C4E  A5 7D     LDA 0x7D
0C50  C5 7F     CMP 0x7F
0C52  F0 03     BEQ 0x0C57          ; BNE L06
0C54  4C B2 0B  JMP 0x0BB2
0C57  E6 72     INC 0x72
0C59  D0 02     BNE 0x0C5D          ; if (Z)
0C5B  E6 73     INC 0x73
0C5D  4C 3E 0B  JMP 0x0B3E          ; }
0C60  A9 0A     LDA #0x0A
0C62  20 A6 0C  JSR 0x0CA6          ; CPrint.Char();
0C65  A5 74     LDA 0x74
0C67  85 12     STA 0x12            ; STA ZP.TOP0
0C69  A5 75     LDA 0x75
0C6B  85 13     STA 0x13            ; STA ZP.TOP1
0C6D  20 AB 0C  JSR 0x0CAB          ; CPrint.PrintInt();
0C70  A9 F7     LDA #0xF7           ; LDA #(s0002 % 256)
0C72  A0 0C     LDY #0x0C           ; LDY #(s0002 / 256)
0C74  20 9D 0C  JSR 0x0C9D          ; CPrint.Text();
0C77  A5 70     LDA 0x70
0C79  85 12     STA 0x12            ; STA ZP.TOP0
0C7B  A5 71     LDA 0x71
0C7D  85 13     STA 0x13            ; STA ZP.TOP1
0C7F  20 BD 0C  JSR 0x0CBD          ; CIo.Free();
0C82  60        RTS                 ; }

; CProgram.cbreak()   sieve.asm   4 bytes
0C83  A6 66     LDX 0x66
0C85  9A        TXS
0C86  60        RTS                 ; }

; CIo.Malloc()   cio.asm   22 bytes
0C87  A5 12     LDA 0x12            ; LDA ZP.TOP0
0C89  85 10     STA 0x10            ; STA ZP.ACCL
0C8B  A5 13     LDA 0x13            ; LDA ZP.TOP1
0C8D  85 11     STA 0x11            ; STA ZP.ACCH
0C8F  A2 00     LDX #0x00           ; LDX #sysMemAllocate bios();
0C91  20 CF 0C  JSR 0x0CCF
0C94  A5 1A     LDA 0x1A            ; LDA ZP.IDXL
0C96  85 12     STA 0x12            ; STA ZP.TOP0
0C98  A5 1B     LDA 0x1B            ; LDA ZP.IDXH
0C9A  85 13     STA 0x13            ; STA ZP.TOP1
0C9C  60        RTS                 ; }

; CPrint.Text()   cprint.asm   9 bytes
0C9D  85 1E     STA 0x1E            ; STA ZP.STRL
0C9F  84 1F     STY 0x1F            ; STY ZP.STRH
0CA1  A2 22     LDX #0x22           ; LDX #sysPrintString bios();
0CA3  4C D2 0C  JMP 0x0CD2

; CPrint.Char()   cprint.asm   5 bytes
0CA6  A2 24     LDX #0x24           ; LDX #sysPrintChar
0CA8  6C 22 00  JMP [0x0022]        ; JMP [ZP.BIOSDISPATCH]

; CPrint.PrintInt()   cprint.asm   18 bytes
0CAB  A5 13     LDA 0x13            ; LDA ZP.TOP1
0CAD  0A        ASL A
0CAE  A9 00     LDA #0x00           ; LDA #0
0CB0  90 02     BCC 0x0CB4          ; if (C) { LDA #0xFF }
0CB2  A9 FF     LDA #0xFF
0CB4  85 14     STA 0x14            ; STA ZP.TOP2
0CB6  85 15     STA 0x15            ; STA ZP.TOP3
0CB8  A2 3E     LDX #0x3E           ; LDX #sysLongPrint bios();
0CBA  4C D2 0C  JMP 0x0CD2

; CIo.Free()   cio.asm   18 bytes
0CBD  A5 12     LDA 0x12            ; LDA ZP.TOP0
0CBF  85 1A     STA 0x1A            ; STA ZP.IDXL
0CC1  05 13     ORA 0x13            ; ORA ZP.TOP1
0CC3  D0 01     BNE 0x0CC6          ; if (Z) { return; }
0CC5  60        RTS
0CC6  A5 13     LDA 0x13            ; LDA ZP.TOP1
0CC8  85 1B     STA 0x1B            ; STA ZP.IDXH
0CCA  A2 02     LDX #0x02           ; LDX #sysMemFree bios();
0CCC  4C CF 0C  JMP 0x0CCF

; CIo.bios()   cio.asm   3 bytes
0CCF  6C 22 00  JMP [0x0022]        ; JMP [ZP.BIOSDISPATCH]

; CPrint.bios()   cprint.asm   3 bytes
0CD2  6C 22 00  JMP [0x0022]        ; JMP [ZP.BIOSDISPATCH]

; CProgram.s0000   19 bytes
0CD5  4E 6F 74 20 65 6E 6F 75  Not enou
0CDD  67 68 20 6D 65 6D 6F 72  gh memor
0CE5  79 0A 00                 y..

; CProgram.s0001   15 bytes
0CE8  31 30 20 69 74 65 72 61  10 itera
0CF0  74 69 6F 6E 73 0A 00     tions..

; CProgram.s0002   9 bytes
0CF7  20 70 72 69 6D 65 73 0A   primes.
0CFF  00                       .
```

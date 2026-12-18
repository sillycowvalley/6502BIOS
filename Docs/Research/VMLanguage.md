# A high-level language for the VM

Research. **Decided: design A**, the VM improved, bytecode only, no native code; the language is a live page image with tasks ([section 7](#7-the-chosen-design-a-live-page-image-with-tasks)). Option E was built,
measured and taken out again; no compiler yet. The VM is `Applets/VM` (`vm`, `vasm`,
[VMOverview.md](../../Applets/VM/Docs/VMOverview.md)); today only hand-written VM assembly (`.vma`) targets it.
The goal: close to native speed, with 16-bit work as easy as in a high-level language.

## The answer in one table

| Rank | Design | Sieve | Fibo | Mandelbrot | Crunch | Reaches the goal? |
|---:|---|---:|---:|---:|---:|---|
| 1 | **D: Hybrid** (A, with chosen functions compiled to native code, each a page that starts with E's `NATIVE`) | ~1 x | ~1.3 x | ~0.9 x | ~0.9 x | **Yes**, for the functions made native; the rest stays small |
| 2 | **E: Inline 6502** in `.vma` (`NATIVE` ... `RESUME`; measured, then taken out) | **1.3 x** (measured) | not possible | needs helpers | needs helpers | **Yes**, where a whole loop nest is inline |
| 3 | **C: Native** (the language compiled to 6502 code with 16-bit helpers) | ~1 x | ~1.3 x | ~0.9 x | ~0.9 x | **Yes**; code 2.5-5 x bigger than bytecode; no VM |
| 4 | **A: Stack** (today's VM, faster MUL/DIV, a few new instructions) | 7.7 x | 10.8 x | **1.63 x** (measured) | **2.4 x** (measured) | Only where multiply and divide dominate |
| 5 | **B: Register** (a new VM with locals in zero page) | ~5.4 x | ~6 x | ~1.2 x | ~1.8 x | No; a new VM for a 1.4 x gain |

The ranking is by speed. **The maintainer chose A**: bytecode only, so C, D and E are not built.

Figures are against the Hopper Assembly benchmarks (`Benchmarks/`); `~` marks an estimate, the rest is
measured. Our C (`cc`) is 0.84-1.56 x.

**Whatever is chosen:** give the VM cc's multiply and divide. That alone takes Mandelbrot from 2.0 x
to about 1.4 x and Crunch from 3.2 x to about 2.1 x, with no language at all.

## 0. Where the VM's time goes (measured)

Each sample built by `vasm` and run by `vm` on the emulated v2 board, every instruction stepped and
its cycles counted against the VM instruction being run (a scratch profiler over `BiosMachine`, not
committed). Dispatch is the 15 cycles of `LDA [codePage],Y`, `INY`, `TAX`, `JMP [opCodeJumps,X]`.

| Sample | VM instructions | Cycles each | Dispatch | Where the rest goes |
|---|---:|---:|---:|---|
| `Sieve.vma` (81.5 M) | 1,289,543 | 63 | 24% | `BLELR` 34%, `ADDLL` 17%, `WRITEBL` 16% |
| `Fibo.vma` (1.8 M) | 46,316 | 36 | 39% | `CALL`+`ENTER`+`RET`+`LEAVE` 29%, `PUSHLB` 16% |
| `Mandel.vma` (84.5 M) | 901,181 | 94 | 16% | `DIVI` 38% (437 cycles each), `MULI` 27% (214 each) |
| `Crunch.vma` (93.3 M) | 1,165,838 | 80 | 19% | `DIVW` 44% (661 cycles each), `MULW` 11% (235 each) |

What this says:

| Cause | Evidence | Fix |
|---|---|---|
| **Slow multiply and divide** | Mandelbrot's `MULI`/`DIVI` alone take 51.9 M cycles: more than cc's whole program (36.2 M), which makes the same products and quotients. Crunch's `MULW`/`DIVW` take 49.4 M; cc's whole program is 25.7 M | cc's `CMath` in the VM: a byte divisor a byte at a time, unrolled; an 8-bit multiply that stops early |
| **A fixed cost per instruction** | 15 cycles of dispatch, about 9 per operand byte (`LDA [codePage],Y`, `INY`, `TAX`), 5 more for a local (`BP` + offset) | Only fewer, bigger instructions, or native code |
| **Small work per instruction** | A native 16-bit add is about 20 cycles; the VM's `ADDLL` is 92 with dispatch | As above |
| **Calls** | About 520 cycles a Fibo call against tens in `Fibo.asm`: 15 instructions, 4 of them frame work | Fewer instructions a call; native code |

The sieve's strike loop (`flags[k] = 0; k += prime; while k <= last`) is three fused
instructions, 237 cycles a flag (`WRITEBL` 57, `ADDLL` 92, `BLELR` 88), against about 40 in
`Sieve.asm`. The hand-written `.vma` is already the best today's VM can do.

**The floor for any bytecode on the 6502:** 15 (dispatch) + 9 an operand is about 24-33 cycles a
step, against 14-20 for a 16-bit native step. A perfect instruction set is still about 2 x native on
simple 16-bit work; only work that is heavy per instruction (multiply, divide, BIOS calls) gets near
1 x. So the VM can reach the goal for Mandelbrot-like programs, never for Sieve- or Fibo-like ones.

## 1. What the VM makes natural or awkward

| Natural | Awkward |
|---|---|
| Small functions: one function, one page, no 16-bit PC | A function over 256 bytes: must be split; branches reach 255 bytes |
| Typed byte and word instructions: a typed language maps one to one | No signed compares (`LTW`, `LEW` are unsigned); no sign-extend of a `char` |
| Pushes and pops are `PHA`/`PLA`: expressions are cheap to evaluate | One 256-byte stack for returns, frames and temporaries: about 40 calls deep |
| A 256-byte globals page; zero page for hot variables (`Mandel.vma`) | Frames of at most about 120 bytes (signed offsets from `BP`) |
| BIOS calls by number, arguments in zero page | Only `CALL id`: no function pointers |
| Immutable strings and constant arrays in the data section | Word arrays only in the data section (`PUSHDAX2`); no local arrays |
| Up to about 96 functions (IDs 2-254) | Slow `MUL`/`DIV`; 32-bit only through zero page and `Long` calls |

## 2. Languages for similar machines

| Language | Machine | Borrow | Cost here |
|---|---|---|---|
| Forth | Many | Small words, a stack machine: exactly this VM | Postfix syntax; no faster than `.vma` |
| Action! | Atari 8-bit | Static locals, compiled to native: fast | Static locals give nothing in the VM; big win native |
| PL/M | 8080 | `byte`/`address` types; `BASED` (pointer) variables | None: matches `byte`/`word` |
| Sweet16 | Apple II | 16 registers in zero page, interpreted | That is design B; usually quoted at about 10 x slower than native |
| BCPL | Many | One word type; a tiny compiler | Loses the cheap byte instructions |
| Oberon-0 | Teaching | A clean language and a one-pass compiler small enough for the board | None |
| PLASMA | Apple II | Bytecode and native functions mixed in one program | That is design D |
| Millfork | 6502 | Zero-page variables, inclusive `for` ranges, `.lo`/`.hi` | None |
| Cowgol | 8-bit | Locals placed statically by the call graph (no stack frame) | Native only; recursion needs care |

## 3. The language and its designs

One language, called *Page* here, written C#-shaped only to compare the targets A-E: the designs
differ in what it compiles to. The maintainer wants neither a C#, a Pascal nor a Forth shape; the
shapes that fit this machine are in [section 6](#6-shapes-only-this-vm-does-well).

| Feature | Page |
|---|---|
| Types | `byte`, `char`, `word`, `int`, `bool`; `byte*`, `word*`; `const byte[]` and strings in the data section |
| Arithmetic | Wraps at 16 bits; `int` is signed (`/` truncates, as `DIVI`), `word` unsigned; `byte op byte` stays a byte unless assigned to a word; mixing `int` and `word` needs a cast |
| Storage | Locals in the frame; `zero` puts a global in zero page (`0x80`-`0xDF`); other globals in the globals page (at most 256 bytes) |
| Loops | `for (word i = a .. b)` and `for (byte* p = a .. b step s)`: inclusive, tested at the bottom, so they map to `BLELR`/`BGTLF` |
| Memory | `new byte[n]` and `free(p)` (`MemAllocate`, `MemFree`); `*p`, `p[i]` |
| Output | `print("text", word, ...)` and `printChar(c)`: BIOS calls |
| Functions | Each is a page; the compiler reports each function's bytes and splits one that does not fit (below). `native` before a function compiles it to 6502 code (design D) |

### Sieve and Mandelbrot in Page

```csharp
const word Size = 8190;

void main()
{
    byte* flags = new byte[Size + 1];
    byte* last = flags + Size;
    word count;
    print("10 iterations\n");
    for (byte iter = 1 .. 10)
    {
        count = 0;
        for (byte* p = flags .. last) { *p = 1; }
        for (byte* p = flags .. last)
        {
            if (*p != 0)
            {
                word prime = (p - flags) * 2 + 3;
                for (byte* k = p + prime .. last step prime) { *k = 0; }
                count++;
            }
        }
    }
    print("\n", count, " primes\n");
    free(flags);
}
```

```csharp
const byte[] Glyphs = ".,'~=+:;*%&$OXB#";
zero int a, b, c, d, p, q, s, t;

void main()
{
    for (int y = -12 .. 12)
    {
        for (int x = -49 .. 29)
        {
            c = x * 229 / 100;  d = y * 416 / 100;
            a = c;  b = d;
            byte n = 0;
            while (n < 16)
            {
                q = b / 50;  s = b - q * 50;
                t = (a * a - b * b) / 50 + c;
                b = 2 * (a * q + a * s / 50) + d;
                a = t;
                p = a / 50;  q = b / 50;
                if (p * p + q * q >= 5) { break; }
                n++;
            }
            printChar(n < 16 ? Glyphs[n] : ' ');
        }
        printLine();
    }
}
```

### Functions and pages

| Item | How |
|---|---|
| A function | One page; ID by order, `main` is 2 |
| Too big | The compiler cuts it at a statement between loops and moves the rest to a continuation page, entered with a new `GOTO id` (a jump to another page that keeps the frame). A loop must fit one page; if it does not, its body becomes a function of its own |
| Calls | Arguments pushed, `CALL id`, the caller drops them (as today: arguments at `BP+5`) |
| Locals | `ENTER n`, at `BP-0` down; at most about 120 bytes |
| Globals | Globals page; `zero` ones in zero page (`PUSHZW`/`POPZW`, as `Mandel.vma`) |

### A: Stack (today's VM)

The compiler evaluates expressions on the stack and fuses as Hopper's compiler does. Its sieve is
`Sieve.vma` (the strike loop: `WRITEBL -6 0`, `ADDLL -6 -8`, `BLELR -6 -11 strikeLoop`); its
Mandelbrot is `Mandel.vma` (`q = b / 50` is `PUSHZW VB`, `PUSHW 50`, `DIVI`, `POPZW VQ`). So it runs
as fast as the hand-written samples, and as small: 201 and 225 bytes.

### B: Register (a new VM)

Locals live in a zero-page register file (saved by the callee), and instructions name registers:
`STB [k], 0`; `ADD k, prime`; `BLE k, last, back`. The strike loop is about 170 cycles a flag
(fused add-and-branch: about 130), against 237. One less `BP` add and fewer pushes a step; dispatch
and operand fetch stay. About 1.4 x faster than A on the sieve, 10-20% bigger code, and a whole new VM.

### C: Native

The same compiler, a 6502 back end in the manner of `cc`: words in zero page, inline 16-bit adds,
compares and pointer steps, `CMath` for multiply and divide. The strike loop is `Sieve.asm`'s:

```
loop
{
    LDA endL  CMP kpL  LDA endH  SBC kpH   // k <= last
    if (NC) { break; }
    LDA #0  STA [kp]                       // *k = 0
    CLC  LDA kpL  ADC primeL  STA kpL      // k += prime
    LDA kpH  ADC primeH  STA kpH
}
```

About 40 cycles a flag. cc shows what this reaches: sieve 0.93 x, Mandelbrot 0.84 x, Crunch 0.88 x
(Fibo 1.56 x; Cowgol-style static locals for functions that do not recurse, and zero-page
recursion as cc does, bring that to about 1.3 x). Code is cc's size: sieve 512 bytes, Mandelbrot
1,195 (with the runtime), against 201 and 225 as bytecode.

### D: Hybrid (A and C in one program)

Every function is bytecode unless marked `native` (or, later, chosen by the compiler: a function with
a loop). A native function sits in its own pages; `CALL` sees a flag in the function table and
`JSR`s to it; it ends with `RTS` back into the VM. Mark the benchmarks' working function `native` and
they run at C's speed; everything else (menus, file handling, printing) stays bytecode, 2.5-5 x
smaller.

### E: Inline 6502 code in VM assembly (measured, not kept)

`NATIVE` (0xD6) runs the 6502 code that follows it in the function; vasm's `BYTES` writes that code
as bytes, and `RESUME` ends it (`LDY #next`, `RTS`). The code must not depend on where its page is
loaded: relative branches, zero page, locals through `LDX BP`, `JSR` to the BIOS; no absolute
`JMP`, `JSR` or data in its own function . Built on a branch
and measured on the emulated v2 board, then taken out (the maintainer chose A; its samples
`SieveNat.vma` and `SievePass.vma` were not kept):

| Sieve | What is 6502 code | Bytes | Cycles | x asm | x C |
|---|---|---:|---:|---:|---:|
| `Sieve.vma` | Nothing | 201 | 81.8 M | 7.7 x | 8.3 x |
| `SieveNat.vma` | The strike loop (14 bytes of VM code become 64) | 252 | 53.4 M | 5.0 x | 5.4 x |
| `SievePass.vma` | Each pass: fill, scan, strike (a function of 173 bytes: `NATIVE`, 168 bytes, `RESUME`, `RET`) | 312 | 13.8 M | **1.3 x** | 1.4 x |

| Cost | Cycles |
|---|---:|
| `NATIVE` in: dispatch 15, codePage + Y into `operand` 18, `JSR` 6, `JMP [operand]` 6 | 45 |
| `RESUME` out: `LDY #` 2, `RTS` 6 (then the next instruction's own dispatch) | 8 |
| Extra against one VM instruction | about 38 |
| Bringing a local word into zero page and back (`LDA 0x0100+n,X`, `STA zp`, twice) | 14 |

What it shows:

| Finding | Detail |
|---|---|
| Entering is cheap | About 38 cycles more than an instruction, and a few locals copied in |
| Only a whole loop nest pays | The strike loop alone: 7.7 x to 5.0 x, because the fill and scan loops stay in the VM (about 32 M of the 53 M, from the profile above). The whole pass: 1.3 x |
| The rest of 1.3 x | Loading `vm` (about 0.14 M), and loops written for clarity: the fill a flag at a time with a 16-bit pointer step, where `Sieve.asm` steps `Y` (`STA [ptr],Y`) |
| Fibo cannot be inline | A recursive call is a `JSR` to its own page: absolute. It could call back through the VM (`CALL`), at the VM's cost |
| Mandelbrot and Crunch need helpers | Their loops multiply and divide; inline code cannot name the VM's routines. A table of the VM's helpers at a fixed address (or in zero page) would let it `JSR` them |
| By hand it is hard | Bytes and branch offsets counted by hand. vasm with 6502 mnemonics (a small 6502 assembler in it, about 2-3 KB) or a compiler (D) would write them |

**E against D.** E is D's mechanism: a function that is `NATIVE` ... `RESUME`, `RET` is a native
function called with the VM's own `CALL`. D is E written by a compiler. Neither is kept: the
maintainer chose A.

### Estimates against the hand-written VM, assembly and C

| Benchmark | Assembly | C | `.vma` today | A | B | C / D |
|---|---:|---:|---:|---:|---:|---:|
| Sieve: cycles | 10.66 M | 9.88 M | 81.8 M | ~81 M | ~57 M | ~10 M |
| Fibo | 0.19 M | 0.30 M | 2.08 M | ~1.9 M | ~1.2 M | ~0.25 M |
| Mandelbrot | 43.2 M | 36.2 M | 84.6 M | ~60 M | ~52 M | ~37 M |
| Crunch | 29.3 M | 25.7 M | 93.8 M | ~63 M | ~52 M | ~26 M |
| Sieve: bytes | 285 | 512 | 201 | ~201 | ~230 | ~500 (D: native function only) |

A and B include the faster multiply and divide. How A's Mandelbrot and Crunch were estimated: the
VM's time outside `MUL`/`DIV` (32.6 M and 43.9 M, measured) plus cc's time for the same products and
quotients (at most its whole program).

## 4. Where the compiler runs

| Where | Size | For it | Against it |
|---|---|---|---|
| **The IDE, in C#** (as Hopper) | About 4-6 K lines; it reuses the IDE's assembler, debug map and stepping | Quick to build and test headless; source-level debugging comes with it | Programs are built off the board |
| On the board (as cc and pas) | About 15-25 KB of 6502 code (cc is 9.4 + 20.2 KB, pas 25.6 KB); output `.vma` for `vasm`, or `.asm` for `asm` | Builds on the board | Months more; two compilers to keep alike |

Recommendation: the IDE first. If the compiler writes `.vma` and Hopper Assembly text, the board's
own `vasm` and `asm` can build its output, so a board compiler can follow later.
Shape 1 ([section 6](#6-shapes-only-this-vm-does-well)) wants that board compiler: it only compiles one
function into one page at a time, which keeps it small.

## 5. VM changes each design wants

| Change | A | B | C | D | E |
|---|:-:|:-:|:-:|:-:|:-:|
| cc's multiply and divide in `MULW`/`DIVW`/`MULI`/`DIVI`/`MODW`/`MODI` | yes | yes | | yes | |
| `GOTO id`: to another page, frame kept (splitting, tail calls) | yes | yes | | yes | |
| Signed compares (`LTI`, `LEI`) and sign-extend (`CHARW`) | yes | yes | | yes | |
| Compare a local with a constant and branch (Fibo's `n <= 1`) | yes | | | yes | |
| `CALLS`: call the ID on the stack (function pointers) | later | later | | later | |
| `NATIVE` ... `RESUME` (measured, taken out) | | | | yes | yes |
| A table of the VM's helpers (multiply, divide) native code can `JSR` | | | | yes | yes |
| Native functions over several pages, their absolute addresses fixed by the loader | | | | yes | |
| 6502 mnemonics in `vasm` (today `BYTES`) | | | | | yes |
| A new VM: zero-page registers, register instructions | | yes | | | |
| None: no VM | | | yes | | |

## 6. Shapes only this VM does well

Not C#, Pascal or Forth (a Forth is better served by an ordinary 6502 Forth). What this VM has that
native 6502 code has not:

| Property | Why native code cannot match it |
|---|---|
| A function is a page, and its code never names an absolute address (`Y` is the PC, branches are relative, calls go by ID) | Any page can be loaded anywhere, swapped out, or replaced while the program runs, with no relocation and no relinking. Native 6502 code is full of absolute `JMP`, `JSR` and data addresses |
| A place in the program is 2 bytes: the function's ID and `Y` | Saving and resuming a point of execution is two byte moves. Native code needs a 16-bit PC and, for a chain of calls, a stack of its own |
| One stack, the 6502's | Nothing to manage; but it is shared, so anything that pauses must leave nothing on it |

Three shapes built on those, all bytecode only (design A). In each, the sieve's strike loop compiles
to the VM's `WRITEBL`, `ADDLL`, `BLELR`, as `Sieve.vma` (7.7 x assembly); speed comes from A's VM
changes, not from the shape.

### Shape 1: the live page image

The program is an image of page-sized functions on the card, not a source file compiled whole. At
the board's prompt you define or redefine one function; it is compiled at once into its page and the
image is saved. Calls go by name to ID, so redefining one function touches nothing else. A `CALL` to
a function not in memory loads its page from the image: programs larger than RAM.

```
def sieve                              ; one page: the compiler says if it is too big
  var flags last p k : ptr
  var prime count : word
  flags := alloc 8191   last := flags + 8190
  repeat 10
    count := 0
    for p in flags .. last : [p] := 1
    for p in flags .. last : if [p]
      prime := (p - flags) * 2 + 3
      for k in p + prime .. last by prime : [k] := 0
      count += 1
  print count " primes"
```

The strike loop compiles to `WRITEBL k 0`, `ADDLL k prime`, `BLELR k last strike`.

| For it | Against it |
|---|---|
| Only the VM can do it: every page is relocatable | The image format and a page cache in `vm` are new |
| The board's compiler only ever compiles one function into one page: small (an estimated 6-10 KB) | A big function must be split by hand (a function is a page) |
| Edit and run in seconds on the board, as in BASIC, but compiled and structured | No whole-program optimisation (functions are separate) |

VM changes: a function-table entry that is "not loaded" (the `CALL` loads its page from the image);
a page cache (least recently used out); the image file (names, IDs, pages).

### Shape 2: tasks that pause

A program is a set of tasks, each one page. `yield`, `wait ms`, `wait pin` or `wait key` pause a
task, and the VM runs the next. A paused task is its page and `Y`, so a switch is about 160 cycles
(measured).
Because the stack is shared, a task keeps its variables in its own record (in the globals page) and
pauses only between statements, with nothing on the stack: the compiler enforces it.

```
task sieve
  var flags last p k : ptr
  var prime count : word
  flags := alloc 8191   last := flags + 8190
  repeat 10
    ... as in shape 1 ...
    yield                              ; once a pass: the other tasks run
  print count " primes"

task blink
  forever : pin 0 := 1   wait 1000 ms   pin 0 := 0   wait 1000 ms
```

The strike loop is the same code as in shape 1; `yield` is one instruction (`YIELD`: `Y` into the
task's slot, the next task's ID and `Y` out). A generator is a task that yields a value:
`for prime in primes(flags last)`.

| For it | Against it |
|---|---|
| The board is for pins, serial and the OLED: several things at once, with no interrupts and no stack per task | A task's own variables cannot be on the stack, so a task body cannot recurse (the functions it calls can) |
| A native runtime needs a stack per task; here a task is 2 bytes and its record | A new idea to learn |

VM changes: `YIELD`, `WAIT` (ms, pin, key) and a task table (ID, `Y`, record) run round robin;
`PUSHT`/`POPT` for a task's record (as `PUSHGW`, from the record's base).

### Shape 3: machines

A function is a state machine: its states are places in its page, the state is `Y` itself, and
`goto` is a branch. `on x goto a b c` is one instruction: `Y` from a table of offsets in the same page.

```
machine sieve
  fill:   [p] := 1   p += 1   if p <= last goto fill   p := flags   goto scan
  scan:   if [p] = 0 goto next
          prime := (p - flags) * 2 + 3   k := p + prime
  strike: if k > last goto struck   [k] := 0   k += prime   goto strike
  struck: count += 1
  next:   p += 1   if p <= last goto scan
```

`strike` compiles as before. Good for lexers, protocols, menus and
games; for the sieve, no better than shape 1. VM change: `ONGOTO` (`Y` = page[`Y` + x]).

### Ranked

| Rank | Shape | Why |
|---:|---|---|
| 1 | **The live page image** | The VM's one big advantage over native code: relocatable pages, so loading on demand, redefining while running, and a compiler small enough for the board |
| 2 | **Tasks** | Cheap pausing is the VM's second advantage, and the board's I/O wants it. Adds to shape 1 later (a task is a page in the image) |
| 3 | **Machines** | Natural for `Y`, but narrow: `on goto` can be one instruction in either other shape |

Recommendation: shape 1, with tasks added once it works.

## 7. The chosen design: a live page image with tasks

The maintainer chose shapes 1 and 2 together, on design A (bytecode only). This section describes
that language. It is called *Folio*: a folio is a page of a book, and the program is a book of pages.

### The idea in plain words

| Today, with `vasm` | With Folio |
|---|---|
| You write a whole `.vma` file, assemble all of it, then run it | You type or edit one function at the board's prompt; only that function is compiled, into its own page, and the program is saved at once |
| The program is a source file plus a program file | The program is one file on the card, the *image*: every function's source and its compiled page, the global variables and the names |
| One thing happens at a time | A program can have several *tasks*: one blinks a pin, one echoes the serial port, one counts. Each runs until it waits, then the next one runs |
| Stack-machine instructions by hand | Expressions, loops and variables; the compiler writes the VM's instructions |

Why the VM suits it: a compiled function is one page that refers to nothing by absolute address
(`Y` is the PC, branches are relative, calls go by function number). So redefining one function
means replacing one page, and nothing else is touched or relinked. A task that waits is remembered
as 2 bytes: its function number and its `Y`.

### A session at the board

```
$ folio sieve                 starts Folio on the image "sieve" (made if it is new)
folio: sieve, 0 functions
> var count : word            a global variable
> def sieve                   a function: typed here, or "edit sieve" to use EDIT
. ...                         (the body, below)
. end
sieve: 142 bytes              compiled into its page and saved
> run                         runs it (through vm)
10 iterations
1899 primes
> list sieve                  shows its source
> quit
$ sieve                       the image is also a program: the shell runs it through vm
```

### The language

| Part | How it is written | What it compiles to |
|---|---|---|
| Types | `byte`, `char` (8 bits), `word`, `int` (16 bits, `int` signed), `ptr` (an address) | The VM's byte and word instructions |
| Globals | `var count : word` at the prompt | A slot in the globals page (`PUSHGW`, `POPGW`); 256 bytes in all |
| Locals | `var p, k : ptr` inside a function | The function's frame (`ENTER`, `PUSHLW`, `POPLW`) |
| Assignment | `count := 0`, `count += 1` | `PUSHW0`, `POPGW`; `INCLW` where it fits |
| Memory | `[p] := 1` (the byte at `p`), `[p]` to read it; `alloc n`, `free p` | `WRITEBL`, `READBL`, `READB`; `MemAllocate`, `MemFree` |
| Loops | `for p in a .. b` (inclusive), `by step`; `repeat n`; `while c`; `forever` | The test at the bottom: `BLELR`, `ADDLL`, `BLEWR` |
| Choices | `if c then ... else ... end` | `BZF`, `BRAF` |
| Functions | `def name(a : byte, b : word) : word ... end`, `return x` | One page each; `CALL`, `RET`; arguments at `BP+5` |
| Output | `print "text", n, char c`, `pin 0 := 1` | BIOS calls: `PrintString`, `LongPrint`, `PrintChar`, `PinWrite` |
| Tasks | `task name ... end`, `start name`, `wait 500 ms`, `wait key`, `wait pin 3 = 1`, `yield` | The new task instructions (below) |

Every block ends with `end`. A function must fit its page (about 245 bytes of code); the compiler
says so when one does not, and the remedy is to split it into two functions.

### Sieve in Folio

```
var count : word

def sieve
  var flags, last, p, k : ptr
  var prime : word
  flags := alloc 8191
  last := flags + 8190
  print "10 iterations\n"
  repeat 10
    count := 0
    for p in flags .. last
      [p] := 1
    end
    for p in flags .. last
      if [p] then
        prime := (p - flags) * 2 + 3
        for k in p + prime .. last by prime
          [k] := 0
        end
        count += 1
      end
    end
  end
  print "\n", count, " primes\n"
  free flags
end
```

The inner loop, `for k in p + prime .. last by prime : [k] := 0`, compiles to what `Sieve.vma` has by
hand: `BGTLF k last done` (skip it if it is empty), then `WRITEBL k 0`, `ADDLL k prime`,
`BLELR k last loop`. So a Folio program runs as fast as the hand-written VM (measured,
[Folio.md](../../Applets/Folio/Docs/Folio.md#speed)): Sieve 7.6 x assembly, Mandelbrot 1.7 x, Crunch
2.4 x, Fibo 9.5 x; within 0.5% of the `.vma` versions, Mandelbrot 4% slower.

### Three tasks at once

```
var presses : word

task blink                      ; the LED on pin 0: half a second on, half off
  pin 0 out
  forever
    pin 0 := 1
    wait 500 ms
    pin 0 := 0
    wait 500 ms
  end
end

task echo                       ; every key typed is printed back
  var c : char
  forever
    wait key
    c := key
    print char c
    presses += 1
  end
end

task counter                    ; every 5 seconds: how many keys so far
  forever
    wait 5000 ms
    print "\n", presses, " keys\n"
  end
end

def main
  start blink
  start echo
  start counter
end
```

`main` starts the three and ends; the program runs until every task has ended or Ctrl+C is pressed.

The rules that make this cheap, and how the compiler enforces them:

| Rule | Why |
|---|---|
| `wait` and `yield` only in a task's own body, between statements | The 6502 stack is shared: a task may pause only when it has nothing on the stack |
| A task's `var`s are kept in the globals page, not on the stack | They must survive while other tasks run |
| Functions a task calls run to the end without pausing (they may recurse) | Their frames are on the stack |
| At most 8 tasks | The task table is small and the switch quick |

### VM changes

| Change | What it does | About |
|---|---|---|
| `START id` | Adds a task at the function's start | 40 bytes |
| `YIELD` | Saves this task's `Y`, runs the next ready task (round robin) | a switch is about 160 cycles (measured) |
| `WAITMS`, `WAITKEY`, `WAITPIN` | Pauses until the time (the BIOS's millisecond counter `TICK0`-`TICK3`, in zero page), a key, or a pin level | 120 bytes |
| `STOP` | Ends the task; when none are left, `vm` exits (the compiler puts it at the end of every task and of `main`) | 30 bytes |
| Task table | 8 tasks x 8 bytes (state, `Y`, page, wake time or pin): 64 bytes | |
| Signed compares `LTI`, `LEI`, and `CHARW` (sign-extend a `char`) | For `int` and `char` | 65 bytes (measured) |
| `PUSHF offset` | Pushes the running function's address plus an offset: Folio's strings sit in the function's own page | 21 bytes (measured) |
| Loading the image | `vm` reads Folio's image as it reads a `.vm` program today (the image starts with an ordinary program header; the source and names follow, and `vm` skips them) | 30 bytes |
| Pages loaded on demand | A program too big for memory goes from `vm` to `vmd`. In `vmd`, a function not in memory has a 0 in the function table; `CALL` reads its page from the image with the BIOS's `FileReadAt` (0x86), into a page cache; `PUSHF` copies a string out of the page the first time, so its address stays good | vm +0 bytes; vmd is 6,551 bytes (measured) |

`vm` grows by about 800 bytes in all (measured so far: tasks 4,997 to 5,469, signed compares to 5,534), and keeps running every `.vma`
program as before.

### The board compiler

One applet, `folio` (with a man page, `Docs/Man/man1/folio.1`): the prompt, the image file, and a
compiler that only ever compiles one function into one page. Written in Hopper Assembly, built with
`asm` like `cc` and `pas`.

| Part | About |
|---|---|
| The prompt and its commands (`def`, `task`, `var`, `edit`, `list`, `run`, `save`, `quit`) | 1.5 KB |
| The image file (read, write, replace one function) | 1.5 KB |
| Lexer and names (globals, functions, a function's locals) | 2 KB |
| Statements and expressions to VM instructions, one page at a time, with the fused forms (`WRITEBL`, `ADDLL`, `BLELR`, `INCLW`) | 5-6 KB |
| `edit`: writes the function's source to a file and opens EDIT; the next `folio` recompiles any function whose file changed | 0.5 KB |
| **In all** | **10-12 KB** (vasm is 5.4 KB, cc 9.4 + 20.2 KB, pas 25.6 KB) |

### The plan, one PR each

| PR | What | Size | Shows that it works |
|---:|---|---|---|
| 0 | BIOS: `FileReadAt` (0x86), reading from the middle of a file; BIOS 1.9 | BIOS +177 bytes (42 left in the 8K ROM) | `SysCallTests`: offsets across a half and a sector, at and past the end, a missing file |
| 1 | `vm`: tasks (`START`, `YIELD`, `WAITMS`, `WAITKEY`, `WAITPIN`, `STOP`) and `vasm`'s names for them | vm +472 bytes (measured), vasm +72 | The 3-task demo written in `.vma`: the pin's timing, the echo, the counts |
| 2 | `vm`: `LTI`, `LEI`, `CHARW` | vm +65 bytes (measured), vasm +20 | `AppletTests` cases |
| 3 | `folio`: the image file, the prompt, `var`, `def` for straight-line code and calls ([Folio.md](../../Applets/Folio/Docs/Folio.md)) | 5,741 bytes (measured) | Programs typed at the prompt on the emulated board, run, saved, reloaded |
| 4 | `folio`: loops, `if`, pointers, the fused forms; `vm`: `PUSHF` | folio 8,494 bytes (+2,753, measured), vm +21, vasm +8 | Sieve, Fibo, Mandelbrot and Crunch in Folio: their output, and cycles within 10% of the `.vma` versions |
| 5 | `folio`: tasks ([Folio.md](../../Applets/Folio/Docs/Folio.md#tasks)) | folio 9,325 bytes (+831, measured) | The 3-task demo in Folio (`Samples/Tasks.fol`): the pin's timing, the echo, the counts |
| 6 | `folio`: `edit` through EDIT, `load`, `list`, error messages; man page, Install /usr ([Folio.md](../../Applets/Folio/Docs/Folio.md#files-load-and-edit)) | folio 10,582 bytes (+1,257, measured) | `ManualPagesTests`, a session in the tests |
| 7 | `vmd`: pages loaded on demand (`FileReadAt`), a page cache of up to 64 pages; `vm` hands it a program too big for memory | vm 5,566 bytes (unchanged, measured), vmd 6,282 | `AProgramLargerThanMemoryReadsItsPagesWhenCalled`: a Folio program run in memory (1,106,850 cycles) and with less RAM, on demand (3,186,050 cycles); the VM and Folio benchmarks no slower |

### Choices

| Choice | Decided |
|---|---|
| The name | **Folio** |
| Blocks | Closed by `end` |
| Editing a function | Both: typed at the prompt, and in EDIT (`edit sieve`) |
| Where the compiler is built | On the board only (no C# copy in the IDE) |
| Pages loaded on demand | `FileReadAt` (PR 0), then `vmd`, a separate program so `vm` stays as small and fast (PR 7) |
| Tasks at once | 8 |

## Decisions and open questions

| Question | Answer |
|---|---|
| Which design? | **A** (the maintainer): the VM improved, bytecode only; C, D and E not built |
| A, done so far | cc's multiply and divide in the VM, then `MULIB` and `DIVIB` (by a byte constant): Mandelbrot 2.0 x to 1.63 x assembly, Crunch 3.2 x to 2.4 x (less than the 1.4 x and 2.1 x estimated: about 100 cycles of each multiply or divide is the VM's own work around it). `GOTO id` was not added: no benchmark needs it |
| Where does the compiler run? | On the board only |
| The shape? | **Shapes 1 and 2 together** (the maintainer): a live page image with tasks, [section 7](#7-the-chosen-design-a-live-page-image-with-tasks) |
| The name? | **Folio** |

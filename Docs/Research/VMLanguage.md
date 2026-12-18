# A high-level language for the VM

Research only: nothing here is built. The VM is `Applets/VM` (`vm`, `vasm`,
[VMOverview.md](../../Applets/VM/Docs/VMOverview.md)); today only hand-written VM assembly (`.vma`) targets it.
The goal: close to native speed, with 16-bit work as easy as in a high-level language.

## The answer in one table

| Rank | Design | Sieve | Fibo | Mandelbrot | Crunch | Reaches the goal? |
|---:|---|---:|---:|---:|---:|---|
| 1 | **D: Hybrid** (A, with chosen functions compiled to native code) | ~1 x | ~1.3 x | ~0.9 x | ~0.9 x | **Yes**, for the functions made native; the rest stays small |
| 2 | **C: Native** (the language compiled to 6502 code with 16-bit helpers) | ~1 x | ~1.3 x | ~0.9 x | ~0.9 x | **Yes**; code 2.5-5 x bigger than bytecode; no VM |
| 3 | **A: Stack** (today's VM, faster MUL/DIV, a few new instructions) | 7.7 x | ~10 x | ~1.4 x | ~2.1 x | Only where multiply and divide dominate |
| 4 | **B: Register** (a new VM with locals in zero page) | ~5.4 x | ~6 x | ~1.2 x | ~1.8 x | No; a new VM for a 1.4 x gain |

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

One language, called *Page* here (the name is the maintainer's to choose), C#-shaped, with the VM's
four types and pointers. The designs differ in what it compiles to.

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

## 5. VM changes each design wants

| Change | A | B | C | D |
|---|:-:|:-:|:-:|:-:|
| cc's multiply and divide in `MULW`/`DIVW`/`MULI`/`DIVI`/`MODW`/`MODI` | yes | yes | | yes |
| `GOTO id`: to another page, frame kept (splitting, tail calls) | yes | yes | | yes |
| Signed compares (`LTI`, `LEI`) and sign-extend (`CHARW`) | yes | yes | | yes |
| Compare a local with a constant and branch (Fibo's `n <= 1`) | yes | | | yes |
| `CALLS`: call the ID on the stack (function pointers) | later | later | | later |
| A native flag in the function table; `CALL` to `JSR`; native functions over several pages | | | | yes |
| `vasm` (or the IDE) placing native code in a program | | | | yes |
| A new VM: zero-page registers, register instructions | | yes | | |
| None: no VM | | | yes | |

## Open questions for the maintainer

| Question | Recommendation |
|---|---|
| Which design? | **D**, built as A first (the bytecode back end and the VM changes), then the native back end |
| Faster `MUL`/`DIV` in the VM now? | Yes: about a third off Mandelbrot and Crunch, no language needed |
| Where does the compiler run? | The IDE, in C#, writing `.vma` and `.asm` text |
| The syntax? | C#-shaped as above, or Pascal-shaped (closer to Oberon-0 and PL/M) |
| The name? | The maintainer's |

# Hopper speed review

A review of Hopper performance from two angles:

- **code generation by the toolchain** — what the C# compiler and `Hasm` emit, and where the bytecode leaves easy performance on the table;
- **execution by the VM** — what `hvm`, `hvmf` and `hvmd` do with that bytecode.

This is analysis only; no implementation changes are included. The measured figures are the existing ones in [Hopper.md](Hopper.md), [HVM.md](../Applets/Hopper/VM/Docs/HVM.md) and [Benchmarks/README.md](../Benchmarks/README.md).

## Changes since the first draft

Three fused forms, loop rotation for `while` loops, and a small post-pass have landed:

- **`ASETGLI`** (`0xFC`) — a byte constant stored into a global array's element at a local index (`PUSHI0`/`PUSHI1`/`PUSHIB` + `ASETGL`). This is the sieve's `flag[k] = false` and the last free primary opcode slot.
- **`ADDLW`** (extended) — a `long` local += an `int` local (`PUSHLL` + `PUSHL` + `WIDEN` + `ADDL` + `STLL`).
- **`ADDLLJLELI`** (extended) — a `while` loop's `ADDLL` step and `JLELI` test in one instruction; loop rotation now applies to `while` loops as well as `for` loops.
- **`Emitter.Optimise`** — after a method is emitted, code no path reaches is removed and a jump to an unconditional jump is threaded to its target.
- A general optimising pass is still absent: there is no intermediate representation, no range or alias analysis, and no inlining or tail-call work.

Measured effect of that batch (`Benchmarks/README.md`):

| Benchmark | Before | Now | Change |
|---|---:|---:|---:|
| BYTE sieve | 136.2 M cycles | **130.2 M** | −4.4% (`ASETGLI`) |
| NRL | 5.77 M | **3.13 M** | −46% (`ADDLW`) |
| Fibo(16) | 1.91 M | **1.93 M** | flat |
| Mandelbrot | 85.5 M | **85.5 M** | flat |
| Interface Age | 72.0 M | **72.0 M** | flat |

## Baseline

| Benchmark | Compiled Hopper | Assembler reference | Ratio |
|---|---:|---:|---:|
| BYTE sieve | 109,766,946 | 10,591,381 | 10.4× |
| Fibo(16) | 1,984,179 | 121,801 | ≈16× |
| Mandelbrot | 83,195,751 | 43,159,278 | 1.9× |
| Interface Age / Crunch | 72,107,942 | 27,974,689 | 2.6× |
| NRL | 2,779,741 | 1,438,197 | 1.9× |

(Ratios computed from the cycles in `Benchmarks/README.md`; `Hopper.md`'s table rounds Fibo to 10× against a 0.19 M reference.)

Three constants frame the work:

- **VM dispatch is about 22 cycles per instruction** (`HVM.md`; `Hopper.md`'s cost table now attributes 21 cycles to the fetch and dispatch). An `EXT` instruction costs **22 cycles more**.
- **The primary opcode table is full.** `ASETGLI` took `0xFC`, the last unused even slot. Every new fused form from here is either `EXT` (and pays the second dispatch) or displaces an existing primary opcode to `EXT`.
- **`hvm` startup is about 310,000 cycles**, mostly loading the 14,724-byte binary (`hvmf` 18,737 B, `hvmd` 19,530 B).

## 1. Code generation by the toolchain

The compiler already does worthwhile work: constant folding, cheap constant pushes, `PUSHL2`, `ADDLL`, `ADDLLJLELI`, `INCJLELI`, `MULLL`/`DIVLL`, `DIVIB`, local-vs-constant jumps, local `±` byte, local-index array forms, `ASETGLI`, `ADDLW`, loop rotation for `for` and `while` loops, and the unreachable-code/jump-threading cleanup.

But the backend is still **single-pass emission with adjacency peepholes**, plus that one small cleanup pass. There is no intermediate representation, no range or ownership analysis, and no inlining or tail-call optimisation.

### 1.1 Finish the immediate array-store family

`ASETGLI` paid off on the sieve immediately, but it covers only a byte constant into a **global** array at a **local** index. Still unfused:

- **Local arrays**: `PUSHI0`/`PUSHI1`/`PUSHIB` + `ASETLL` has no fused form. `flag[k] = false` on a local array still costs the push handler and a dispatch.
- **Word (`int`) arrays**: the fused immediate is a byte (0–255), so `a[i] = 1000` still pushes a word and calls `ASETGL`/`ASETLL`.
- **Constant indices**: stores into `a[3]` have a different opcode shape and no immediate form.
- **Other element writes**: `ASETGL`/`ASETLL` still pop the value from the value stack; immediate forms avoid the push handler but not the array handler itself.

This is the cheapest way to extend the approach that just worked. The sieve's remaining store loop (`flag[k] = true` init) is `ASETGLI` + `INCJLELI`; other programs with local or word arrays gain the same instruction drop.

### 1.2 Local copies and in-place arithmetic

- **`MOVL`** (done): `PUSHL x; STL y` is one instruction (`0x7A`). Mandelbrot runs it 17,346 times (`a = c`, `b = d`, `a = t`): 85,288,885 → 84,486,648 cycles (−0.9%).

Still open:

- **In-place local-to-local arithmetic**: `ADDLL` and `ADDULL` exist (first local += second), but not subtraction, multiply or divide in place, and not with a constant wider than a byte. `x = x + 1000` still emits `PUSHL x; PUSHI 1000; ADD; STL x`.
- **Unsigned fusion gaps**: `Emitter.Op` fuses `MUL`/`DIV` only, not `MULU`/`DIVU`; `DIVIB` is signed only.
- **Destination forms**: `MULLL`/`DIVLL` push their results, so `t = a * b` still needs `STL`; a fused `MULLL`-with-store or `PUSHL x; STL y`-style result store removes a dispatch from three-address code.
- **Long arithmetic beyond the one pattern now fused**: `ADDLW` covers `long += (long)int`. `long += long`, `long -= int`, long comparisons against zero or a constant still expand to several `EXT` instructions and stack traffic.

### 1.3 The new loop bodies and array load-and-branch

The sieve's inner loop is two instructions (`ASETGLIB 0 Sieve.flag 2; ADDLLJLELI 2 1 8190 L14`). Done beside it:

- **Array load + branch**: the sieve's outer scan, `AGETGLB Sieve.flag 0; JZB L13`, is `AGETGLBJZB` (`0x7C`): the element tested and jumped on, never pushed. The sieve went from 118,341,767 to 114,715,145 cycles (−3.1%). `AGETLL`, `AGETG` and `AGETL` with a branch, and the `JNZB` form, wait for a benchmark that runs them.
- **`ADDLW` + `INCJLELI`**: NRL's inner loop is `ADDLWINCJLELI` (`0x7E`), one instruction a pass: 2,959,764 → 2,770,018 cycles (−6.4%).

### 1.4 Fused jumps out of reach keep their fusion

`Emitter.Relax` keeps a compare-local or fused jump whose target is beyond ±127 bytes fused, with a branch island:

- `JGTLI`/`JLELI` (and the other compare-local forms) → the inverse compare-local jumping over a `JMP` (two instructions, one when the jump is not taken);
- `INCJLELI` and `ADDLLJLELI` → the fused form jumping to a `JMP` beside it, a `JMPB` round that `JMP` when the loop ends (two instructions a pass).

Each used to expand to four or five instructions (`PUSHL; PUSHI; compare; JNZ`, after `INCL` or `ADDLL`). Mandelbrot, whose test at the top jumps over a large body, went from 85,499,213 to 85,199,088 cycles (−0.35%) and 4 bytes smaller; FMandelbrot by 6,803 cycles; the others have no far fused jump.

### 1.5 Range analysis for array operations

Done for a for loop's index (the maintainer's choice of the narrow rule): `for (i = lo; i <= hi; i++)` (or `<`) with constant bounds, lo ≥ 0, `i` never assigned, stepped or passed by `ref` in the body; the array a global byte `T[N]` with N past hi, never assigned whole or passed by `ref` anywhere in the program, and declared without an initialiser. There the store and the test of an element (`ASETGLIB`, `AGETGLBJZB`) run as `ASETGLIBU` and `AGETGLBJZBU`, without the bounds test; copy-on-write is untouched (the holders are still tested). `RET2`, which the trace never ran, went behind `EXT` for the second slot. The sieve went from 114,715,145 to 110,884,330 cycles (−3.3%); its while loop (`flag[k] = false`, k stepped by `prime`) keeps its test, since proving k in range needs analysis across statements.

### 1.6 Calls and Fibo

Fibo is unchanged at 1.93 M cycles and makes 3,193 calls. Its code is:

```text
PSUBUI 0 1
CALL Fibonacci.Fibo
PSUBUI 0 2
CALL Fibonacci.Fibo
ADDU
RET1 1
```

- The recursion is not tail-recursive (`fibo(n-1) + fibo(n-2)`), so tail-call optimisation does not help Fibo directly — but it is broadly valuable and cheap for genuine tail calls.
- Inline small/leaf methods and property-like getters/setters.
- `CALL` runs `ENTER 0` itself (the headroom check and `BP`, no jump into `ENTER`), and a local returned is one instruction, `RETL` (`PUSHL x; RET1 n`; `COM` moved behind `EXT` for its slot): Fibo 1,984,179 → 1,842,090 cycles. The rest of the frame protocol (the three call-stack saves and the return's move and restores) is what each call still costs.
- Compiler-side constant propagation for small recursive calls is not possible, but a specialised `call-with-argument` pair (e.g. `PSUBUI` + `CALL`) would collapse two of the six instructions in the hot recursive block.

### 1.7 Lower-priority compiler work

Strength reduction of constant multiply/divide (powers of two and simple constants), copy propagation, dead-store elimination, loop-invariant hoisting. Useful, but likely smaller than the fusion and array work; exact `int` truncation semantics constrain the division cases.

## 2. Execution by the VM

### Where the time goes now

- **Dispatch**: ~22 cycles per instruction (21 in `Hopper.md`'s accounting). The alternative 18-cycle `JMP (table,X)` design was measured 1.7% slower on the sieve because every stack access would need a zero-page pointer load; do not prioritise replacing dispatch itself. **Reduce instruction count instead.**
- **Arrays**: `ASETGLIB` is measured at **183 cycles**, and the sieve inner loop is 183 (**array store**) + 145 (`ADDLLJLELI`) = **328 cycles a flag**. It is typed (no element-size test) and keeps its constant off the value stack, but still does the operand fetches, the array pointer, the copy-on-write holders, the bounds check, the address, the store and the dispatch.
- **`EXT`**: every long, record, list, dictionary, variant and BIOS instruction pays the 22-cycle `EXT` dispatch; `ADDLLJLELI` (145 cycles) and `ADDLW` are primary since the trace audit (§2.2).
- **Calls**: `CALL`/`ENTER`/`RET`/`RET1` do split-stack saves, headroom checks, frame setup, zeroing, return-value moves and restores.

### 2.1 Typed array opcodes and tighter array handlers

Done for byte arrays (`bool`, `byte`, `char`), the sieve's:

- **`ASETGLI` on its own path**: the constant held on the 6502 stack rather than pushed and popped (229 → 214 cycles).
- **Typed forms** in freed primary slots: `AGETGLB` `ASETGLB` `ASETGLIB` `AGETLLB` `ASETLLB` do the generic forms' work without testing the element's size (the compiler knows it). `ASETGLIB` runs at 183 cycles, `AGETGLB` at 158.

The sieve went from 123,692,277 to 118,341,767 cycles (−4.3%) with the typed forms. hvm grew 615 bytes (each handler inlines its bounds and ownership tests), about 20,000 cycles more to load: Fibo +0.6%, NRL +0.4%, Crunch +0.2%, which use no arrays. Word arrays keep the generic forms; typed word forms wait for a benchmark that needs them.

### 2.2 Primary-opcode space, after the trace audit

The audit is `OpcodeAuditTests` (in `tests/Hopper6502.Bios.Tests`). It is skipped unless HOPPER6502_OPCODE_AUDIT names the Markdown report to write. The report gives each opcode's static and dynamic counts, what each fused or specialised opcode saves on each benchmark (measured by running the benchmark with it put back as the instructions it stands for), the pairs and triples not fused yet, and the coldest primaries.

A trace of every instruction the six benchmarks and the four samples run (4,185,443 of them) found 15
primary opcodes none of them ran: the ten compares that give a `bool` (`EQ` ... `GEU`; a compare-and-jump
is the common form, and one out of reach is now its inverse over a `JMP`), `SWAP` (never emitted),
`DUP`, `DROP2`, `PUSHIM1` (the compiler pushes -1 with `PUSHI`) and `ANEW`. They are behind `EXT` now,
22 cycles more each where a program does run one. Six hot `EXT` forms took their slots, each 22 cycles
less a run:

| Promoted | Runs in the trace | Where |
|---|---:|---|
| `FMULL`, `FADDL`, `FSUBL`, `FGT` | 298,568, 220,755, 71,471, 77,813 | FMandelbrot |
| `ADDLLJLELI` | 149,990 | the sieve's inner loop: 167 → 145 cycles |
| `ADDLW` | 10,000 | NRL's inner loop |

Measured (each against the same programs just before): the sieve 127,007,717 → 123,692,277 cycles
(−2.6%), NRL 3,162,188 → 2,948,743 (−6.8%), FMandelbrot 505,478,897 → 490,738,218 (−2.9%); Fibo,
Crunch and Mandelbrot run none of the moved or promoted forms and move by +0.4%, +0.02% and +0.1%,
code layout (the handlers after the longer `EXT` table shifted, a few branches now crossing a page).
The typed byte-array forms (§2.1) took five, and `MOVL`, `AGETGLBJZB`, `ADDLWINCJLELI` (§1.2, §1.3)
and the unchecked array forms (§1.5) others.

A second audit, over the benchmarks and 19 ordinary programs (the samples, eleven ports from the
Hopper repository, BASIC running two programs, Tetris playing itself: 8.9 M instructions), moved 13 more
behind `EXT`: `AGETGLBJZB` (the unproved scan, which nothing runs), `AGETLL` `AGETLLB` `ASETLLB`
(never run), `XOR`, `NEG`, `DIV`, `ADDULL`, `MOD`, `JGTU`, `JNZ`, `DROP` and `PSUBI` (1 to 69 runs
each). The benchmarks moved by +676 cycles (hvm's 26 bytes more to load), FMandelbrot by +0.08%
(code after the longer `EXT` table shifted); BASIC and Tetris by under 0.01%. `ENTER` stays primary:
`CALL` looks for it at every method's first byte, and behind `EXT` that test would cost every call.
Five of the freed slots went to the pairs that audit found most common in ordinary code (static
and dynamic), not to single-benchmark sequences: `ADDSTL` (`ADD STL`), `STLPUSHL2` (`STL PUSHL2`),
`STLJMPB` (`STL` and an unconditional jump: the end of a then-branch, a `break` after a store),
`PUSHLCALL` (`PUSHL CALL`, a call with one local argument) and `RET0` (`PUSHI0 RET1`, `return false`).
The compiler makes them last, from instructions next to each other. Measured against the same
programs just before: the sieve 110,866,925 → 109,766,946 (−1.0%), Mandelbrot 84,497,363 →
83,195,751 (−1.5%), FMandelbrot 491,031,752 → 490,596,329 (−0.09%); BASIC running `sieve.bas`
71,191,619 → 70,381,134 (−1.1%) and Gordon's `nrl.bas` 2,349,881,918 → 2,320,242,538 (−1.3%); Tetris
playing itself for 3000 frames 925,301,740 → 923,392,326 (−0.2%). Fibo, NRL and Crunch run none of
them in their loops and move by +0.05%, +0.03% and +0.01% (hvm's 198 bytes more to load, code layout).
8 primary slots are free; `EXT` has room for 19 more.

### 2.3 Long arithmetic after `ADDLW`

NRL dropped from 5.77 M to 3.13 M cycles with `ADDLW` alone; its inner loop is now two instructions, one of them extended. Remaining work:

- Promote `ADDLW` (and `ADDLLJLELI`, above) to primary opcodes if slots are freed.
- Add fused variants for `long += long`, `long -= int`, long comparison against a constant (the second most common long patterns after accumulation).
- Avoid the `LongMath` 8-byte load/store round trip in long multiply/divide handlers where the operands are already in locals.

### 2.4 Call/return fast paths

For Fibo and call-heavy programs:

- A fast path for `ENTER 0` (the zeroing loop is already skipped; the fetch and checks remain).
- Simplification of `CALL` + `ENTER` and `RET`/`RET1` restoration.
- Support for tail calls.
- Fuse common return patterns once the compiler emits them.

The call/return share of Fibo needs a dynamic profile before deeper work; `hvmd`'s line-polling overhead is a separate, already-identified debugger cost.

### 2.5 Integer multiply/divide

Crunch and Mandelbrot are already closer to assembly (2.6× and 2.0×) and `MUL`/`DIV` have byte fast paths and unrolled byte-divisor division. Remaining opportunities are specialised constant divisors/multipliers, unrolling the `divisor >= 256` divide loop, and unsigned fused forms. Overflow checks are part of the language semantics, so remove them only where the compiler proves safety.

### 2.6 Startup and debug execution

- Loading `hvm` dominates small programs. A tiny launcher that inspects the program header and loads only the needed core would avoid the float path where `hvm` runs, sees the flag and chains to `hvmf`, loading both binaries.
- `hvmd` asks the BIOS whether the debugger has sent anything every 32nd `LINE`, not at every one (breakpoints and steps are still tested at every line): the sieve's debug run went from 2.48 to 1.90 times its plain run (306.6 M → 235.4 M cycles), Fibo's from 1.65 to 1.40 times. What is left is the `LINE` instruction itself (behind `EXT`), and the fusions a `LINE` between two instructions prevents in a debug build.

## Recommended priority

1. **Typed array opcodes + tightened array handlers** — done for byte arrays (§2.1): `ASETGLIB` is 183 of the sieve's 328 cycles per flag.
2. **Continue the measured superinstruction batch** — `MOVL`, array load + branch and `ADDLW` + `INCJLELI` done (§1.2, §1.3); still open: immediate stores to local/word arrays, in-place/constant and unsigned arithmetic gaps. Keep each form only where a benchmark measures a saving. No primary slot is free.
3. **Free primary opcode slots** — done (§2.2): 15 cold primaries behind `EXT`, 6 hot `EXT` forms promoted, nine primary slots free.
4. **Range analysis for unchecked array variants** — done for a for loop's index (§1.5); a while loop's index and no-copy-on-write variants are not.
5. **Long arithmetic beyond `ADDLW`** — `long += long`, long compare-and-branch, handler-level `LongMath` improvements.
6. **Call/return fast paths, tail calls, small-method inlining** — Fibo is flat since the first review.
7. **Startup launcher split and `hvmd` line-polling optimisation** — fixed overhead and debugger usability.

The last hour's results validate the approach: two trace-driven fused forms and one loop-fusion extension cut the sieve by 4.4% and NRL by 46% without touching semantics. The lowest-risk gains left are typed array handlers and the remaining peephole family; the largest single remaining lever is compiler-proven unchecked/no-copy-on-write array access.

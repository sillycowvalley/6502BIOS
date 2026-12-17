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
| BYTE sieve | 123,692,277 | 10,591,381 | 11.7× |
| Fibo(16) | 1,964,823 | 121,801 | ≈16× |
| Mandelbrot | 85,288,523 | 43,159,278 | 2.0× |
| Interface Age / Crunch | 72,048,877 | 27,974,689 | 2.6× |
| NRL | 2,948,743 | 1,438,197 | 2.1× |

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

Still open, low risk, broad reach:

- **`MOVL`**: `PUSHL x; STL y` → one instruction. Mandelbrot emits this pattern repeatedly (`a = c` is `PUSHL 5; STL 3`, `b = d` is `PUSHL 6; STL 4`, `a = t` is `PUSHL 11; STL 3`). It appears in almost every program.
- **In-place local-to-local arithmetic**: `ADDLL` and `ADDULL` exist (first local += second), but not subtraction, multiply or divide in place, and not with a constant wider than a byte. `x = x + 1000` still emits `PUSHL x; PUSHI 1000; ADD; STL x`.
- **Unsigned fusion gaps**: `Emitter.Op` fuses `MUL`/`DIV` only, not `MULU`/`DIVU`; `DIVIB` is signed only.
- **Destination forms**: `MULLL`/`DIVLL` push their results, so `t = a * b` still needs `STL`; a fused `MULLL`-with-store or `PUSHL x; STL y`-style result store removes a dispatch from three-address code.
- **Long arithmetic beyond the one pattern now fused**: `ADDLW` covers `long += (long)int`. `long += long`, `long -= int`, long comparisons against zero or a constant still expand to several `EXT` instructions and stack traffic.

### 1.3 The new loop bodies and array load-and-branch

Now that the sieve's inner loop fuses to two instructions, its remaining sequence is:

```text
ASETGLI 0 Sieve.flag 2
ADDLLJLELI 2 1 8190 L14
```

Two more patterns sit right beside it:

- **Array load + branch**: Sieve's outer scan is `AGETGL Sieve.flag 0; JZB L13` — two instructions that push and immediately pop a value. A fused load-and-branch (or load-and-compare-branch) avoids the stack round trip and a dispatch; the same applies to `AGETLL`, `AGETG`, `AGETL`.
- **`ADDLW` + `INCJLELI`**: NRL's inner loop is now exactly `ADDLW 2 1; INCJLELI 1 1000 L5`. NRL just became the clearest superinstruction win in the suite; combining the accumulating add and the loop counter/test into one extended instruction would cut its remaining per-iteration dispatch in half.

### 1.4 Fused jumps out of reach keep their fusion

`Emitter.Relax` keeps a compare-local or fused jump whose target is beyond ±127 bytes fused, with a branch island:

- `JGTLI`/`JLELI` (and the other compare-local forms) → the inverse compare-local jumping over a `JMP` (two instructions, one when the jump is not taken);
- `INCJLELI` and `ADDLLJLELI` → the fused form jumping to a `JMP` beside it, a `JMPB` round that `JMP` when the loop ends (two instructions a pass).

Each used to expand to four or five instructions (`PUSHL; PUSHI; compare; JNZ`, after `INCL` or `ADDLL`). Mandelbrot, whose test at the top jumps over a large body, went from 85,499,213 to 85,199,088 cycles (−0.35%) and 4 bytes smaller; FMandelbrot by 6,803 cycles; the others have no far fused jump.

### 1.5 Range and ownership analysis for array operations

This remains the biggest structural lever for the sieve. The compiler can already see canonical forms such as:

```text
for (i = 0; i <= size; i++)  flag[i] ...
k = 0;
while (k <= size) { flag[k] = false; k = k + prime; }
```

With range analysis it can prove the index in bounds; with a simple ownership/escape check it can prove the array is not aliased in the loop. It could then emit unchecked, no-copy-on-write array variants, or generate a guarded fast loop behind a one-time entry check of length and reference count with a checked fallback. That preserves fault and copy-on-write semantics while removing per-element checks. Effort and soundness risk are the highest of any item here, but it is the only way past the documented floor of about 300–400 cycles per flag.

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
- Fuse simple returns such as `PUSHL x; RET1`.
- Shorten the `CALL`/`ENTER 0`/`RET1` frame protocol, which repeats headroom and frame work on every call.
- Compiler-side constant propagation for small recursive calls is not possible, but a specialised `call-with-argument` pair (e.g. `PSUBUI` + `CALL`) would collapse two of the six instructions in the hot recursive block.

### 1.7 Lower-priority compiler work

Strength reduction of constant multiply/divide (powers of two and simple constants), copy propagation, dead-store elimination, loop-invariant hoisting. Useful, but likely smaller than the fusion and array work; exact `int` truncation semantics constrain the division cases.

## 2. Execution by the VM

### Where the time goes now

- **Dispatch**: ~22 cycles per instruction (21 in `Hopper.md`'s accounting). The alternative 18-cycle `JMP (table,X)` design was measured 1.7% slower on the sieve because every stack access would need a zero-page pointer load; do not prioritise replacing dispatch itself. **Reduce instruction count instead.**
- **Arrays**: `ASETGLI` is measured at **214 cycles**, and the sieve inner loop is 214 (**array store**) + 145 (`ADDLLJLELI`) = **359 cycles a flag**. `ASETGLI` has its own path (the constant held on the 6502 stack, never pushed and popped: 15 cycles off) but still does all of `ASETGL`'s work: operand fetches, the array pointer, copy-on-write holders, bounds check, element-size dispatch, address calculation, store, dispatch.
- **`EXT`**: every long, record, list, dictionary, variant and BIOS instruction pays the 22-cycle `EXT` dispatch; `ADDLLJLELI` (145 cycles) and `ADDLW` are primary since the trace audit (§2.2).
- **Calls**: `CALL`/`ENTER`/`RET`/`RET1` do split-stack saves, headroom checks, frame setup, zeroing, return-value moves and restores.

### 2.1 Typed array opcodes and tighter array handlers

This is now the clear first VM priority. `ASETGLI` removed the push handler from the sieve and the remaining 214 cycles are almost entirely array work. Two changes:

- **Typed array opcodes**: the compiler knows whether an element is a byte or a word, yet the VM branches on the object's element type on every access (`[O0]+3 == 2`) and takes the word-index shift path for byte arrays. Split into byte-array and word-array forms.
- **Streamline the handler**: inline the immediate constant without the value stack; order the common global-array path first; combine the ownership and bounds fast paths.

Even without range analysis, these help every array-heavy program. With the analysis from §1.5, the compiler emits unchecked/no-copy forms and the VM supplies the matching lean handlers.

### 2.2 Primary-opcode space, after the trace audit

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
Nine primary slots are free (`0x70`-`0x7E`, `0xC0`) for typed array forms and the next hot fused
form; `EXT` has room for 34 more.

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

1. **Typed array opcodes + tightened array handlers** — `ASETGLI` is 214 of the sieve's 381 cycles per flag; this helps every array-heavy program and is safe to do VM-side.
2. **Continue the measured superinstruction batch** — extend immediate stores to local/word arrays, add `MOVL`, array load + branch, `ADDLW` + `INCJLELI`, in-place/constant and unsigned arithmetic gaps. Keep each form only where a benchmark measures a saving.
3. **Free primary opcode slots** — done (§2.2): 15 cold primaries behind `EXT`, 6 hot `EXT` forms promoted, nine primary slots free.
4. **Range/ownership analysis for unchecked, no-copy-on-write array variants** — highest ceiling for the sieve; medium/high effort and soundness risk.
5. **Long arithmetic beyond `ADDLW`** — `long += long`, long compare-and-branch, handler-level `LongMath` improvements.
6. **Call/return fast paths, tail calls, small-method inlining** — Fibo is flat since the first review.
7. **Startup launcher split and `hvmd` line-polling optimisation** — fixed overhead and debugger usability.

The last hour's results validate the approach: two trace-driven fused forms and one loop-fusion extension cut the sieve by 4.4% and NRL by 46% without touching semantics. The lowest-risk gains left are typed array handlers and the remaining peephole family; the largest single remaining lever is compiler-proven unchecked/no-copy-on-write array access.

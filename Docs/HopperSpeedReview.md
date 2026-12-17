# Hopper speed review

A review of Hopper performance from two angles:

- **code generation by the toolchain** — what the C# compiler and `Hasm` emit, and where the bytecode leaves easy performance on the table;
- **execution by the VM** — what `hvm`, `hvmf` and `hvmd` do with that bytecode.

This is analysis only; no implementation changes are included. The measured figures are the existing ones in [Hopper.md](Hopper.md), [HVM.md](../Applets/Hopper/VM/Docs/HVM.md) and [Benchmarks/README.md](../Benchmarks/README.md).

## Baseline

| Benchmark | Compiled Hopper | vs assembly |
|---|---:|---:|
| BYTE sieve | 136.2 M cycles | 12.8× |
| Fibo(16) | 1.91 M | 9.9× |
| Mandelbrot | 85.5 M | 2.0× |
| Interface Age / Crunch | 72.0 M | 2.5× |
| NRL | 5.77 M | — |

Two constants frame everything:

- **VM dispatch is 22 cycles per instruction**; an `EXT` instruction costs **22 cycles more** ([HVM.md](../Applets/Hopper/VM/Docs/HVM.md)).
- **`hvm` startup is about 310,000 cycles**, mostly loading the 13–14 KB binary. `hello` is 312,763 cycles total, so small programs are almost entirely startup.

## 1. Code generation by the toolchain

The compiler already does worthwhile work: constant folding, cheap constant pushes, `PUSHL2`, `ADDLL`, `MULLL`/`DIVLL`, `DIVIB`, local-vs-constant jumps, `INCJLELI`, fused local `± byte`, and local-index array forms.

But the backend is essentially **single-pass code emission with a few adjacent-pattern peepholes in `Emitter.Op`**. There is no multi-instruction peephole pass, IR optimizer, range analysis or alias analysis. `Hasm` just assembles what is emitted.

### 1.1 Broaden the compiler superinstruction/peephole set

Low risk and broad impact.

- **Immediate array stores**: fuse `PUSHI0`/`PUSHI1`/`PUSHIB` + `ASET*`.
  - Sieve's inner loop is literally `PUSHI0; ASETGL flag k` for `flag[k] = false`. That removes a 34-cycle push plus a dispatch from every store.
- **In-place local arithmetic**:
  - `local += constant`, `local -= constant`, `local op= local` for `+ - * /`, including unsigned forms.
  - `long` is especially under-optimized. NRL's inner loop is:
    ```text
    PUSHLL 2; PUSHL 1; WIDEN; ADDL; STLL 2; INCJLELI 1 1000 L5
    ```
    A fused `long += (long)int` would replace most of that and could plausibly cut NRL substantially.
- **Local copy**: fuse `PUSHL x; STL y` into `MOVL`. This appears repeatedly in Mandelbrot (`a = c`, `b = d`, `a = t`) and is generally common.
- **Immediate arithmetic variants**: `MULLI` (local × constant), `local = local / constant`, and direct destination forms (`DIVLL`/`MULLL` result stored immediately).
- **Unsigned fusion gaps**: `Emitter` only fuses `MUL`/`DIV`, not `MULU`/`DIVU`; `DIVIB` is signed only.
- **Array load + branch fusion**: `AGETGL` followed by `JZ`/`JNZ` (for example Sieve's `if (flag[i])`) could avoid pushing/dropping and an extra dispatch.

### 1.2 Fix long-form fused jumps being de-optimized

`Emitter.Relax` correctly expands a fused compare-local/`INCJLELI` jump when the target is beyond ±127 bytes, but the fallback turns:

- `JGTLI`/`JLELI` into `PUSHL; PUSHI; compare; JNZ` (4 instructions);
- `INCJLELI` into `INCL; PUSHL; PUSHI; compare; JNZ` (5 instructions).

This happens in generated Mandelbrot today for its large `for` loops. Adding long-address compare-and-jump forms — or using branch islands — would recover that fusion for large loop bodies generally.

### 1.3 Range analysis and ownership analysis for cheaper array operations

This is the biggest structural lever for Sieve. The array path currently pays:

- bounds check;
- copy-on-write ownership check on every write;
- dynamic element-width dispatch.

For canonical loops such as:

```text
for (i = 0; i <= size; i++)  flag[i] ...
for (k ...; k <= size; k++) flag[k] ...
```

the compiler can prove the index is in range. If it can also prove an array is not aliased or escaped in the loop, it can emit unchecked, no-copy-on-write array instructions — or generate a guarded fast loop after checking length and ownership once at entry, falling back to the checked path otherwise. This preserves fault and copy-on-write semantics while removing per-element checks. Effort and risk are higher, but it is the only way past the documented "about 300 cycles per flag" floor.

### 1.4 Call-heavy code and Fibo

Fibo makes 3,193 calls in 1.91 M cycles. Useful work:

- **Tail-call optimization** for real tail calls (this does not directly help Fibonacci's `Fibo(n-1)+Fibo(n-2)`, but is broadly useful).
- **Inline small/leaf methods and property getters/setters**.
- Fuse simple returns such as `PUSHL x; RET1` and reduce `ENTER 0`/call sequence overhead.
- Consider a cheaper compiler calling convention or method metadata so `CALL` does not redo work that `ENTER` immediately repeats.

### 1.5 Lower-priority compiler work

Strength-reduce constant multiplies/divides (powers of two and simple constants), copy propagation, dead-store elimination, loop-invariant hoisting. Useful, but likely smaller than the fusion and array work.

## 2. Execution by the VM

### Where the time goes

- **Dispatch**: 22 cycles per instruction is close to optimal for the split-stack design. The alternative 18-cycle `JMP (table,X)` plan was already measured 1.7% slower on Sieve because every stack access would need a zero-page pointer load. Do not prioritize replacing dispatch itself; **reduce instruction count** instead.
- **Arrays**: `ASETGL` is measured at **189 cycles**, and array reads are similarly heavy. It fetches operands, reloads the array pointer, performs copy-on-write checks, bounds checks, a runtime element-type branch (`[O0]+3 == 2`), address calculation, store, and dispatch.
- **Long operations**: all long opcodes live behind `EXT`, paying an extra 22-cycle dispatch, plus `PUSHLL`/`STLL` move four bytes and `LongMath` loads/stores eight bytes for multiply/divide.
- **Calls**: `CALL`/`ENTER`/`RET`/`RET1` do split-stack saves, headroom checks, frame setup, zeroing, return-value moves and restores.

### 2.1 More trace-driven superinstructions

This is the highest-ROI VM direction and aligns with Stage 4 in [Hopper.md](Hopper.md). The previous round of fused forms already moved:

- Sieve 218.4 M → 136.2 M;
- Mandelbrot 107.5 M → 85.5 M;
- Crunch 115.1 M → 72.0 M.

Continue, but put the hottest new instructions in the **primary opcode table** where possible — behind `EXT` they lose 22 cycles. There is one free primary opcode; additional primary slots could be freed by moving cold one-byte opcodes to `EXT` (or redesigning the prefix scheme). Best fusion targets are the ones above: immediate array store, local copy, in-place/constant arithmetic, long accumulate, array read-and-branch.

### 2.2 Typed array opcodes and a faster array path

The compiler knows whether an array element is a byte or a word, yet the VM checks the element type in the object header on every access. Splitting into typed byte/word array instructions removes that branch and the word-index shift/multiply path for byte arrays.

Further safe wins in the array handlers:

- specialize the common global-array path;
- streamline ownership and bounds fast paths;
- combine with compiler-proven unchecked/no-copy-on-write forms (the large lever).

Even without eliminating checks, removing per-access type dispatch and tightening `ASETGL`/`AGETGL` helps every array-heavy program.

### 2.3 Long arithmetic and NRL

- Promote the hottest `EXT` long operations (`ADDL`, `SUBL`, comparisons, `WIDEN`) to primary opcodes if slots can be freed.
- Add a fused long-accumulate instruction, as above.
- Avoid unnecessary `LongMath` load/store round-trips where a handler can work directly on locals.

NRL is a small benchmark, but its inner loop is overwhelmingly long-local stack traffic, so a fused instruction there should produce a large relative reduction.

### 2.4 Faster call/return paths

For call-heavy code like Fibo:

- add a fast path for `ENTER 0` (the zeroing loop is already skipped, but fetch and checks remain);
- simplify `CALL` + `ENTER` setup and `RET`/`RET1` restoration;
- support tail calls;
- fuse common return patterns.

Call/return overhead looks like a significant fraction of Fibo; the exact share needs a dynamic profile.

### 2.5 Integer multiply/divide fast paths

Crunch and Mandelbrot are already much closer to assembly, and `MUL`/`DIV` have byte fast paths and unrolled byte-divisor division. Remaining opportunities:

- specialize constant divisors/multipliers (Mandelbrot divides by 50 and 100 constantly);
- strength-reduce power-of-two/simple constant multiplies in the compiler;
- unroll the `divisor >= 256` divide loop;
- add unsigned fused multiply/divide forms.

Overflow checks are part of the language semantics, so do not remove them generally; only elide where the compiler can prove safety.

### 2.6 Startup and debug execution

- Loading `hvm` dominates small programs. A tiny launcher that inspects the program header and loads the appropriate VM core would avoid the current float path where `hvm` runs, sees the float flag, and chains to `hvmf` — loading both the 14 KB and 18 KB binaries.
- On the debugger side, `hvmd` is **2.3× slower on Sieve and 1.7× slower on Fibo** because `Stub.Line` polls the BIOS/serial path at every `LINE`. Throttling or sampling the debugger-input check while "going" (while keeping breakpoint checks exact) could remove most of that overhead.

## Recommended priority

1. **Expand compiler peepholes/superinstructions** — immediate array stores, `MOVL`, in-place/constant local ops, long accumulate, unsigned variants. Low risk, incremental, directly measurable; start from trace counts of the benchmarks.
2. **Typed array opcodes + optimized array handlers** — safe VM-only improvement across all array code.
3. **Range/ownership analysis + unchecked/no-copy-on-write array variants** — highest ceiling for Sieve, medium/high effort and soundness risk.
4. **Long-op promotion + fused long accumulate** — strong NRL win and general long-heavy code.
5. **Call/return fast paths, tail calls and small-method inlining** — Fibo and general call-heavy programs.
6. **Startup launcher split and `hvmd` polling optimization** — fixed overhead and debugger usability.

The biggest immediate wins look like a **batch of compiler/VM superinstructions plus typed array access**; the biggest long-term win for Sieve specifically is **sound range/ownership analysis enabling unchecked, no-copy array operations**.

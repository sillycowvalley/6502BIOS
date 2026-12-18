# GIBL in Hopper

Gordon Henderson's GIBL (release 4, a Tiny BASIC for the 6502) in Hopper: `gibl.hs`, built in
the IDE and run by the Hopper VM as `hvm gibl` (or `hvm gibl NAME`). It follows the board's
native port of his 6502 source, [Applets/GIBL](../../../GIBL/Docs/GIBL.md), routine for routine,
and the native port is its reference. His licence is [Applets/GIBL/LICENSE](../../../GIBL/LICENSE)
(Source Available: use, copy and modify for your own use; do not sell it); his manual is
[MANUAL.TXT](../../../GIBL/MANUAL.TXT).

## Using it

As the native port: [GIBL.md](../../../GIBL/Docs/GIBL.md#using-it), with `hvm gibl` for `gibl`.
`hvm gibl sieve` types `sieve.bas` in, runs it and comes back to the shell; at the `>` prompt
there are numbered lines, `RUN`, `LIST`, `NEW`, `OLD`, `CLEAR`, `LD name`, `SV name`,
`CH name`, `DIR`, and Ctrl+D on an empty line to leave.

## How it is built

| His | Here |
|---|---|
| The IL program, a table written with macros | The same lines, in his order, as calls (`Do`, `TStr`, `Jump`, `Call`, `TVar`, `TNum`, `Here`) that build a word array as GIBL starts |
| The IL interpreter, `ilExec` | `ilExec`: a word calls a routine (through a table of delegates), tests a string, jumps or calls |
| Each routine (`testNum`, `storeV`, `ADD`, `pDec`, `editor`, ...) | A method of the same name doing the same steps, its 8-bit arithmetic written out where it shows (`getRnd`, `AND`'s high byte, `MUL`'s carry) |
| The program text in RAM from PAGE | `mem`, a byte array: each line its number (high byte first), a length byte, the text and a CR; `$FF` after the last |
| His stacks in zero page and at `$0400` | Arrays: the arithmetic stack a word an entry, the IL, GOSUB, DO and FOR stacks |

The same sessions run on both: `tests/Hopper6502.Bios.Tests/HopperGiblTests.cs` repeats the
native port's `GiblTests`, and `TheSameAsTheNativePort` types the same lines into both and
compares what they print.

## What differs from the native port

| Native | Here | Why |
|---|---|---|
| `?`, `!` and `$` reach the board's RAM; PAGE is where the BIOS's heap block starts (8010) | They reach `mem`, 10,240 bytes: the input line at 256, PAGE at 512, the program and what is stored above TOP after it; a peek outside gives 0, a poke outside is lost | A Hopper program has no addresses of its own; byte.bas's 8,191 flags above TOP fit |
| The variables live in zero page (`?162` reads `@`) | They are not in `mem` | Kept apart for speed |
| `CALL` runs machine code | `CALL` does nothing | There is none to run |
| Ctrl+C is the BIOS's break flag | The same: GIBL disarms the VM's break handler, which would stop the program, so that `BRK AT line` and a line abandoned work as his | `Docs/API.md`, Break handler |
| No room for a file: `FILE ERROR` | The same test against `mem` | |

## Speed

The Hopper VM runs his IL interpreter: Gordon's programs take about 20 times the native port's
cycles (`sieve.bas` 2.8 G against 149 M, `nrl.bas` 1.3 G against 66 M, `prime.bas` 276 M
against 13 M). `Mandelbrot.bas` is in [Benchmarks/README.md](../../../../Benchmarks/README.md#gibl)
beside the native row; it and `byte.bas` are opt-in tests (`HOPPER6502_GIBL_LONG`), too long
for every build.
`!160` is his 16-bit centisecond counter, as in the native port: it wraps at 655.36 s, so
`Mandelbrot.bas`, about 1,562 s here, prints its time modulo 655.36 s (and, written for a decisecond
clock, ten times the seconds, as on the native port).

The program is checked Hopper: it wraps only where his 16-bit arithmetic wraps (`wAdd`, `wSub`,
`wNeg`), so the VM's fused forms for locals apply (`#define UNCHECKED` would compile every `+` to
`ADDW`, which none of them take). The IL string test walks two locals, and a test that fails to
another test goes straight on to it, as the statement and operator tables are chains of tests.
Its pair census gave the VM `INCGU` and `DECGU` (`pc++`, `cursor++`), `AGETGG` (`il[pc]`, `mem[cursor]`)
and `PANDI` (`c & 0x7F`), which the compiler makes wherever they fit.

# cca: C to Hopper Assembly

`cca` (in `/bin`, source `Applets/C/CCA.asm`) compiles a C program in cc's language
([CProject.md](CProject.md)) to Hopper Assembly. `asm` ([Asm.md](../../../Docs/Asm.md)) then makes
the program:

```
/usr/src/c $ cca sieve
Compiling sieve.c
Wrote sieve.asm
/usr/src/c $ asm sieve
/usr/src/c/sieve: 921 bytes
/usr/src/c $ sieve
```

It shares cc's front end (`Lexer`, `Parser`, `AST`); its code generator is `AsmGen.asm`, which
writes the text through `AsmOut.asm`. The `.asm` it writes can be read and changed. It needs the
C runtime in `/usr/include/c` and the System and Interface units in `/usr/include`: Install /usr
puts them there ([IDE.md](../../../Docs/IDE.md#usr)). cca is 14 KB (cc is 18 KB).

It will replace cc's code generator once it does everything cc does (see open issues).

## Speed

| Benchmark | cc | cca | Assembly |
|---|---:|---:|---:|
| `sieve.c` | 10.81 s | 3.44 s | 0.76 s |
| `mandel.c` | 16.52 s | 8.25 s | 4.16 s |

Figures and tests: [Benchmarks/README.md](../../../Benchmarks/README.md).

## What it writes

- A `program` that `uses "/usr/include/c/cruntime"`. Each C function `f` is a method `cf()`;
  `Hopper()` starts the runtime and calls `cmain()`. Its strings follow it as `const string sNNNN`.
- Types keep their width: `char` 8 bits (unsigned), `int` 16 bits (signed), `char*` 16 bits
  (unsigned), `long` 32 bits (signed). An operation works in the wider type of its operands
  (`char` with `char` gives `int`, except in comparisons).
- A value is worked on in `ZP.TOP`. A binary operation whose right side is a literal or a variable
  uses it directly; otherwise the left value waits on the 6502 stack and comes back in `ZP.NEXT`.
- Conditions become flags and `if` / `loop` blocks: `while` is `loop` with `if (not) { break; }`.
  Signed comparisons use `SBC` and the overflow flag.
- Locals and arguments are in a frame: `[CRuntime.FP], Y`, locals first, then the arguments. A
  function moves `FP` down by its locals' size (`CRuntime.Enter`) and back by its frame's size
  when it returns (`CRuntime.Leave`). A call puts its arguments below the caller's frame. Frames are
  in a 1 KB block of the heap, so recursion is not limited by the 6502 stack.
- Globals are in zero page from `0x70` (as wide as their type), up to `0xDF`.
- `const` numbers are written where they are used; a `const char*` is a `const string cname`.
- `printf` is taken apart when compiling: its text in strings, each conversion a runtime call.

## The runtime

`Applets/C/Runtime/CRuntime.asm` (`/usr/include/c/cruntime.asm` on the board): the frames,
loads and stores, 16-bit multiply, divide and remainder, 32-bit ones (by the BIOS's `Long`),
printf's conversions (`%d %ld %u %x %X %s %c %%`, a width for `%x`), `malloc`, `free`,
`kbhit`, `main`'s arguments. Zero page: `0x5A-0x61`.

## Open issues

- Not yet: the file functions (`fopen` ...) and the OLED ones (cca says `Error: 0x0C` and
  writes nothing); `continue` in a `for` loop (as cc).
- Every local is reached through `FP` (`LDY #n`, `LDA [CRuntime.FP], Y`): locals of functions
  that are not recursive could be in zero page.
- No constant folding (`size + 1` is worked out at run time) and no use of `INC`/`DEC` for `+ 1`.
- `&&` and `||` always give 0 or 1 before they are tested.
- `%x` prints whole bytes in upper case (`%lx` of 100000 is `0186A0`).
- A large program's `.asm` may not fit in asm's memory ([Asm.md](../../../Docs/Asm.md#open-issues)).

Tests: `tests/Hopper6502.Bios.Tests/CcaTests.cs` (the samples, `tests/TestData/C/features.c`,
blink, main's arguments, what it cannot do yet) and the benchmarks.

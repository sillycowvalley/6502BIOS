# Benchmarks

The five regular benchmarks the maintainer runs on every machine, here as BIOS applets in
Hopper Assembly. Each file is one benchmark. The C versions of four of them
are samples for the board's own C compiler: `Applets/C/Samples/sieve.c`, `mandel.c`, `crunch.c`
and `Fibo.c`. The same four
are in VM assembly (`Applets/VM/Samples/Sieve.vma`, `Fibo.vma`, `Mandel.vma`, `Crunch.vma`), in Folio
(`Applets/Folio/Samples/*.fol`, [below](#the-same-work-in-several-languages)), and in Hopper's bytecode:
`Applets/Hopper/VM/Samples/Sieve.hsa`, `Fibo.hsa`, `Mandel.hsa` and `Crunch.hsa`.

Each one does exactly the work of the listing that defines it (the definitions are in the TTLSim
repository, `Ida/Documentation`) and prints its result so it can be checked. None prints a time
of its own: time one with the shell's `time` ([Shell.md](../Docs/Shell.md)), which prints the
real time in seconds when it ends:

```
/usr/src/asm $ time sieve
10 iterations
1899 primes
real 0.66
```

## Results

The Hopper SBC v2, emulated, under the new BIOS. Seconds are at 16 MHz, the web emulator's speed
of record: cycles / 16,000,000. That is past the W65C02S's 14 MHz rating; the board's own can is
14.7456 MHz, where the same work takes 8.5% longer (`int sieve` 22.9 s, not 21.1). The tests count
the cycles at 14.7456 MHz; at 16 MHz they are within 0.05%, and within 2% for a run as short as
Fibo's, where waiting for the serial port counts. Cycles run from the Enter after the
name to the next prompt, so loading the program, its output and its exit are included.

| Benchmark | File | What it does and prints | Cycles | Seconds at 16 MHz |
|---|---|---|---:|---:|
| BYTE sieve | `Sieve.asm` | Gilbreath's sieve (BYTE, September 1981): 8191 flags, 10 iterations. Prints `1899 primes` | 10,591,381 | 0.66 |
| Fibo | `Fibo.asm` | Fibonacci by recursion, `Fibo(16)`: 3193 calls. Prints `Fibo (16) = 987` | 121,801 | 0.01 |
| Mandelbrot | `Mandelbrot.asm` | The integer Mandelbrot of Gordon's TinyBasic: 79 x 25 characters, 13,396 steps, every multiply and divide made. Prints the picture | 43,159,278 | 2.70 |
| NRL | `NRL.asm` | Noel's Retro Lab's loop test: 10 passes, each summing 1 to 1000 (32-bit sum through `Long.Add`, native code from `Applets/System/Long.asm`). Prints ten dots and `500500` | 1,438,197 | 0.09 |
| Interface Age | `Crunch.asm` | The Prime Number Cruncher (Interface Age, June 1980): N to 1000, K to 500, 60,195 trials. Prints `Starting:`, 1 and the 168 primes to 997, `Finished.` | 27,974,689 | 1.75 |

### C beside assembly

The same work in C, same output, measured the same way: compiled by cc on the board (`cc sieve`,
which writes `sieve.asm` and chains to `asm`: [CC.md](../Applets/C/Docs/CC.md)).
The card holds the sample in `/c`, with cc, asm and `/usr/include` beside it, and it runs as `/c/sieve` (`RegularBenchmarkTests`).

| Benchmark | Assembly | C | C cycles | Against assembly |
|---|---:|---:|---:|---:|
| BYTE sieve | 0.66 s | 0.61 s (`sieve.c`) | 9,836,276 | 0.93 x |
| Fibo | 0.01 s | 0.02 s (`Fibo.c`) | 272,205 | 2.2 x |
| Mandelbrot | 2.70 s | 2.26 s (`mandel.c`) | 36,156,299 | 0.84 x |
| Interface Age | 1.75 s | 1.61 s (`crunch.c`) | 25,710,308 | 0.92 x |

`Mandelbrot.asm` divides by 50 and 100 with the remainder in `A`, in 8 passes when the
dividend's high byte is under the divisor, and multiplies two operands under 256 (nearly every product) in 8 passes
with the product built in `A`; larger ones take a pass for each bit of the smaller. cc's
runtime does the same with those passes unrolled, which is why the C is faster
([CC.md](../Applets/C/Docs/CC.md#the-runtime)); `crunch.c` also divides and multiplies unsigned,
cc having worked out that `n`, `k` and `l` are never negative
([CC.md](../Applets/C/Docs/CC.md#unsigned-arithmetic)). Fibo's calls are slower in C (below).

Each C program stops on Ctrl+C or the NMI button wherever it is, at no cost while it runs: it
sets a break handler, which the BIOS calls ([CC.md](../Applets/C/Docs/CC.md#ctrlc)). The BIOS's
side of that costs every program 7 cycles a millisecond (its timer interrupt looks for a break
to deliver) and 7 a BIOS call: 0.05% of the figures above.

The tests are `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs`. They build and run
each benchmark (the C ones compiled by cc and asm on the emulated board), check what it prints (the Mandelbrot picture and the cruncher's numbers are
worked out in C# from the listings), and fail if a benchmark gets more than 10% slower than the
cycles above. When an optimisation makes one faster, update the figure here and in the test.

## Integer BASIC

All five are also in Integer BASIC, for `int` ([Int.md](../Applets/Int/Docs/Int.md)):
`Applets/Int/Samples/*.int`, which Install /usr puts in `/usr/src/int` (`int /usr/src/int/sieve.int`).
Measured as above, from the Enter after `int file` to the next prompt (so loading the file is
included):

| Benchmark | File | Cycles | Seconds at 16 MHz | Against assembly |
|---|---|---:|---:|---:|
| BYTE sieve | `sieve.int` | 337,724,559 | 21.11 | 32 x |
| Fibo | `fibo.int` | 8,720,619 | 0.55 | 72 x |
| Mandelbrot | `mandelbrot.int` | 125,268,785 | 7.83 | 2.9 x |
| NRL | `nrl.int` | 14,081,120 | 0.88 | 9.8 x |
| Interface Age | `crunch.int` | 139,269,575 | 8.70 | 5.0 x |

The sieve took 1850 s in Integer BASIC on the 1 MHz Apple II (BYTE, September 1981): 88 times longer. Clock for
clock `int` is 4.7 to 7.9 times faster than the original on these five, 146 bytes smaller, and its working memory is 512 bytes
to the original's 480. The same source built for the Apple's own 6502 (`Applets/Int/int6502.asm`) is 4.5 to 7.5 times faster
and the same size ([Int.md](../Applets/Int/Docs/Int.md#beside-the-original)). The tests are in `tests/Hopper6502.Bios.Tests/IntTests.cs`
(10% guard, as for the others).

## Hopper

All five are also Reggie-16's Hopper listings (TTLSim's `usr/src/hopper`), unchanged but for
their comments: `Benchmarks/Sieve.hs`, `Fibo.hs`, `Mandelbrot.hs`, `NRL.hs` and `Crunch.hs`,
compiled by the IDE's Hopper compiler ([Hopper.md](../Docs/Hopper.md)) and run by `hvm` on the
board (`hvm sieve`), measured as above. Each prints Reggie's output: the sieve without the blank line, NRL
without its title.

| Benchmark | File | Cycles | Seconds at 16 MHz | Against assembly |
|---|---|---:|---:|---:|
| BYTE sieve | `Sieve.hs` | 108,576,552 | 6.79 | 10.3 x |
| Fibo | `Fibo.hs` | 1,823,563 | 0.11 | 15 x |
| Mandelbrot | `Mandelbrot.hs` | 82,565,974 | 5.16 | 1.9 x |
| NRL | `NRL.hs` (a long sum) | 2,707,724 | 0.17 | 1.9 x |
| Interface Age | `Crunch.hs` | 70,662,282 | 4.42 | 2.5 x |

"Against assembly" is against the IDE's builds in the first table. Every sum, product, index and
cast is checked, as the language says, and an array is copied before a write if anything else
holds it; where the cycles go is in [Hopper.md](../Docs/Hopper.md#210-size-and-speed). The tests
are in `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs` (10% guard).

`FMandelbrot.hs` is fmandel's arithmetic ([Floats](#floats-fmandel)) in Hopper's `float`, point
for point; with no OLED in Hopper's library it counts the points that never escape (1,850)
instead of drawing them. `hvm` hands it to `hvmf`, the VM with the float part, and the figure
includes both starts.

| Benchmark | File | Cycles | Seconds at 16 MHz | Against cc's fmandel |
|---|---|---:|---:|---:|
| fmandel | `FMandelbrot.hs` | 493,917,137 | 30.87 | 1.5 x (cc's also draws) |

## Pascal

All five are also Ken's Pascal listings (TTLSim's `Ida/Documentation/TurboPascal`, and his
`nrl.pas` with a longint sum), unchanged, for `pas` ([Pas.md](../Applets/Pascal/Docs/Pas.md)):
`Applets/Pascal/Samples/*.PAS`, which Install /usr puts in `/usr/src/pas`. Each is compiled there
by `pas`, which chains to `asm` (`pas sieve` makes `sieve`), and measured as above:

| Benchmark | File | Cycles | Seconds at 16 MHz | Against assembly | Against C |
|---|---|---:|---:|---:|---:|
| BYTE sieve | `sieve.pas` | 11,405,713 | 0.71 | 1.08 x | 1.16 x |
| Fibo | `fibo.pas` | 801,540 | 0.05 | 6.6 x | |
| Mandelbrot | `mandel.pas` | 37,111,439 | 2.32 | 0.86 x | 1.02 x |
| NRL | `nrl.pas` (a longint sum) | 1,267,091 | 0.08 | 0.88 x | |
| Interface Age | `crunch.pas` | 27,329,849 | 1.71 | 0.98 x | 1.06 x |

Two more versions of NRL, as Turbo Pascal 3 (which has no longint) would have it: `nrlw.pas`,
the sum in two integers, 615,773 cycles (0.04 s), and `nrlr.pas`, the sum a real,
10,868,793 cycles (0.68 s). "Against C" compares with `sieve.c`, `mandel.c` and `crunch.c` above
and [below](#the-same-work-in-several-languages). The assembly is the IDE's optimised build; `pas`'s programs are
built by the board's `asm`, which optimises each method on its own and copies none into another
([Asm.md](../Docs/Asm.md#optimiser)).
Each program stops on Ctrl+C or the NMI button wherever it is, with no check in its loops: it
sets a break handler, which the BIOS calls ([Pas.md](../Applets/Pascal/Docs/Pas.md)). The tests are
`tests/Hopper6502.Bios.Tests/PasTests.cs` (10% guard).

## GIBL

Gordon Henderson's GIBL (a Tiny BASIC for the 6502, release 4), ported to the BIOS as `gibl`
([GIBL.md](../Applets/GIBL/Docs/GIBL.md)), runs his programs unchanged: `Applets/GIBL/Samples/*.bas`,
which Install /usr puts in `/usr/src/gibl` (`gibl /usr/src/gibl/mandelbrot.bas`). Measured as
above, from the Enter after `gibl file` to the next prompt (typing the file in is included).
Gordon's `Mandelbrot.bas` on his own interpreter is the reference row for the other GIBLs.

| Program | What it does | Cycles | Seconds at 16 MHz | Against assembly |
|---|---|---:|---:|---:|
| `Mandelbrot.bas` | The integer Mandelbrot, the same picture as `Mandelbrot.asm` | 1,275,753,636 | 79.73 | 30 x |
| `byte.bas` | The BYTE sieve: 8191 flags, 10 iterations, `1899 Primes` | 6,105,484,347 | 381.59 | 576 x |
| `sieve.bas` | Gordon's screen sieve: the primes to 2261 as dots and stars | 148,835,429 | 9.30 | |
| `nrl.bas` | Ten passes of 1000 additions, prints 10000 | 65,608,052 | 4.10 | |
| `prime.bas` | The primes to 100 (typed at its INPUT), five columns each | 13,341,430 | 0.83 | |

`byte.bas` here reads `?(F+I)` where the Hopper repository's copy has Tigger BASIC's `@(F,I)`,
which GIBL does not have. GIBL is the slowest BASIC here: it reads the program text as it runs,
through the IL, and finds each GOTO and GOSUB line by walking the lines from the first. The tests are
`tests/Hopper6502.Bios.Tests/GiblTests.cs` (10% guard on Mandelbrot).

Gordon's `Mandelbrot.bas` on each GIBL, the native port the reference:

| GIBL | Cycles | Seconds at 16 MHz | Against the native port |
|---|---:|---:|---:|
| Native (`gibl`, his 6502 code) | 1,275,753,636 | 79.73 | 1 x |
| GIBL in C (`giblc`) | 6,685,589,354 | 417.85 | 5.2 x |
| GIBL in Pascal (`giblp`) | 9,886,978,722 | 617.94 | 7.8 x |
| GIBL in VM assembly (`giblv`) | 17,253,039,958 | 1,078.31 | 13.5 x |
| GIBL in Hopper (hvm) | 23,027,985,849 | 1,439.25 | 18.1 x |

GIBL in Hopper ([its README](../Applets/Hopper/Samples/GIBL/README.md)) is his IL interpreter and
routines in Hopper, run by `hvm gibl`; the other programs take it 2,809,182,145 (`sieve.bas`),
1,279,841,619 (`nrl.bas`) and 276,978,900 cycles (`prime.bas`), 19 to 21 times the native port.
Its tests are `tests/Hopper6502.Bios.Tests/HopperGiblTests.cs`; `Mandelbrot.bas` and `byte.bas` are
opt-in there (`HOPPER6502_GIBL_LONG`), an hour of emulation.

GIBL in VM assembly (`Applets/GIBL/giblv.vma`, [GIBL.md](../Applets/GIBL/Docs/GIBL.md#giblv-gibl-in-vm-assembly))
is his IL table run by an IL interpreter in VM assembly, his routines as VM functions, run by `vm`;
the other programs take it 2,060,357,315 (`sieve.bas`), 927,137,731 (`nrl.bas`) and 181,268,793
cycles (`prime.bas`), 14 times the native port. Its tests are `GiblVasmTests` in `GiblTests.cs`;
`Mandelbrot.bas` is opt-in (`HOPPER6502_GIBL_LONG`), seven minutes of emulation. Its run overruns
the program's 16-bit timer, so the time it prints is wrong.

GIBL in C (`Applets/GIBL/giblc.c`, [GIBL.md](../Applets/GIBL/Docs/GIBL.md#giblc-gibl-in-c)) is his
IL table run by an IL interpreter in C, his routines as C functions, built on the board by `cc`;
the other programs take it 788,645,134 (`sieve.bas`), 355,538,786 (`nrl.bas`) and 65,422,085
cycles (`prime.bas`), about 5 times the native port. Its tests are `GiblCTests` in `GiblTests.cs`;
`Mandelbrot.bas` is opt-in (`HOPPER6502_GIBL_LONG`), three minutes of emulation; its run overruns
the program's 16-bit timer too.

GIBL in Pascal (`Applets/GIBL/giblp.pas` and its include files, [GIBL.md](../Applets/GIBL/Docs/GIBL.md#giblp-gibl-in-pascal))
is his IL table run by an IL interpreter in Pascal, his routines as procedures, built on the
board by `pas`; the other programs take it 1,120,726,974 (`sieve.bas`), 520,172,828 (`nrl.bas`)
and 96,780,064 cycles (`prime.bas`), 7 to 8 times the native port. Its tests are
`GiblPascalTests` in `GiblTests.cs`; `Mandelbrot.bas` is opt-in (`HOPPER6502_GIBL_LONG`), five
minutes of emulation; its run overruns the program's 16-bit timer too.

## The same work in several languages

Blink, the sieve, Fibo, Mandelbrot and Interface Age are written in Hopper Assembly (`Blink.asm`,
`Sieve.asm`, `Fibo.asm`, `Mandelbrot.asm`, `Crunch.asm` here), in C (`Applets/C/Samples/blink.c`,
`sieve.c`, `mandel.c`, `crunch.c`, `Fibo.c`) and in VM assembly
(`Applets/VM/Samples/Blink.vma`, `Sieve.vma`, `Fibo.vma`, `Mandel.vma`, `Crunch.vma`), each doing
the same work. Install /usr puts them on the board in
`/usr/src/asm`, `/usr/src/c` and `/usr/src/vasm` (names in lower case), and each builds there:

| Language | Build in its folder | Then type |
|---|---|---|
| Hopper Assembly | `asm sieve.asm sieve` | `sieve` |
| C | `cc sieve` | `sieve` |
| VM assembly | `vasm sieve` | `sieve` (runs through `vm`) |
| Hopper | Built in the IDE (F7) from `Benchmarks/Sieve.hs`, or from `Applets/Hopper/VM/Samples/Sieve.hsa` (Hopper bytecode); Hopper is not built on the board | `hvm sieve` |

The Folio column is the same programs in Folio (`Applets/Folio/Samples/*.fol`), typed into
`folio` on the board and run by `vm` ([Folio.md](../Applets/Folio/Docs/Folio.md#speed)); `FolioTests` types
them in and measures them the same way, on a card with only `folio` and `vm` in `/bin`. Starting a
program there takes about 0.26 M cycles less than on the full card the other columns use; on the
same card the hand-written VM versions take within 0.5% of Folio's for Sieve and Fibo, 2.3% less for Crunch, and
Mandelbrot's is 1.6% faster.

The Hopper column is Reggie-16's listings (`Benchmarks/*.hs`), compiled by the IDE's compiler and
run by `hvm` on the board ([above](#hopper)). The Hopper-bytecode versions (`.hsa`) build and run,
and their output is checked; their figures are in
[HVM.md](../Applets/Hopper/VM/Docs/HVM.md#figures).

**Sieve**: 8191 flags, 10 iterations, the flags from the heap. Each prints `10 iterations`, a
blank line and `1899 primes`. Built on the board and run there (cycles from the Enter to
the prompt). These tables but the Hopper column are `SameWorkTests`: a card filled as Install /usr
fills it, each built and run in its `/usr/src` folder, so a C figure here is a little more than the
one above:

| | Assembly | C | VM | Folio | Hopper |
|---|---:|---:|---:|---:|---:|
| Seconds at 16 MHz | 0.67 | 0.62 | 4.47 | 4.45 | 6.79 |
| Cycles | 10,658,700 | 9,875,041 | 71,531,185 | 71,267,666 | 108,576,552 |
| Against assembly | 1 x | 0.93 x | 6.7 x | 6.7 x | 10.2 x |

The assembly figure is the board's own `asm` build; the IDE's runs 0.66 s, 5 bytes smaller
([Asm.md](../Docs/Asm.md#optimiser)).
All three run Gilbreath's algorithm. The C is his listing, with indexes; cc turns its three loops
into pointer loops ([CC.md](../Applets/C/Docs/CC.md#pointer-loops)). The assembly and the VM
keep addresses (`&flags[i]`, `&flags[k]`) and test each loop at its bottom; the VM version works
on its locals directly: `READBL` and `WRITEBL` (through a local pointer), `BGTLF` (skip a loop that
would not run), and each loop's step and test in one instruction: `NEXTLW` (`p += 1` while `p <= last`)
and `STEPLL` (`k += prime` while `k <= last`). Folio's compiler makes the same instructions from
`for k in p + prime .. last by prime`, `[k] := 0`. Hopper's is Reggie's listing: the flags are an
array of bytes, each element read and written through checked instructions (the index, and the
array's holders before a write); see [Hopper.md](../Docs/Hopper.md#210-size-and-speed).

**Blink**: the LED on pin 0 (PA0), one second on and one off, until a key, Ctrl+C or the NMI
button (the BIOS's `SerialIsAvailable` is true for a break too); then it takes the key and prints
`Stopped`.

**Fibo**: `Fibo(16) = 987` by its recursion, 3193 calls, each a real call and return in assembly
(`JSR`/`RTS`) and the VM (`CALL`/`RET`). In C the last call, `fibo(n - 2)`, is a tail call, a jump
back to `fibo`'s start ([CC.md](../Applets/C/Docs/CC.md#speed)): 1596 calls. Each leaf adds its n
to one sum. Prints `Fibo (16) = 987`.

| | Assembly | C | VM | Folio | Hopper |
|---|---:|---:|---:|---:|---:|
| Seconds at 16 MHz | 0.01 | 0.02 | 0.13 | 0.11 | 0.12 |
| Cycles | 192,541 | 300,526 | 2,076,257 | 1,828,237 | 1,913,219 |
| Against assembly | 1 x | 1.56 x | 10.8 x | 9.5 x | 9.9 x |

The C keeps `n` in zero page and pushes it around the first call only, after which it still reads
it; `fibo(n - 1)` is a `DEC` of `n` itself, and each call starts with a check that the 6502 stack
has room ([CC.md](../Applets/C/Docs/CC.md#calls)). The assembly keeps `n` in X.

**Mandelbrot**: the picture of the listing above (79 x 25 characters).

| | Assembly | C | VM | Folio | Hopper |
|---|---:|---:|---:|---:|---:|
| Seconds at 16 MHz | 2.70 | 2.26 | 4.21 | 4.26 | 5.34 |
| Cycles | 43,248,398 | 36,187,964 | 67,341,741 | 68,110,976 | 85,504,472 |
| Against assembly | 1 x | 0.84 x | 1.6 x | 1.6 x | 2.0 x |

`Mandel.vma` keeps its variables as signed words in zero page and makes every multiplication
and division with the VM's signed `MULI` and `DIVI` (truncated toward zero), or `MULIB` and `DIVIB` where
the listing multiplies or divides by a constant under 256 (229, 50, 100), and `SQRW` for a square
(`a * a`: one sign taken off, none put back); Hopper's with its
checked `MUL` and `DIV` (`MULLL` and `DIVLL` on two locals, `DIVIB` by a byte). These are quick for
small numbers: the smaller operand multiplies, stopping when its bits run out, and a divisor
below 256 (50 and 100 here) divides a byte at a time. The VM's are cc's `CMath` routines
([CC.md](../Applets/C/Docs/CC.md#the-runtime)): two bytes multiply 8 x 8 unrolled, and a divisor
under 128 takes 8 unrolled passes when the dividend's high byte is under it.

**Interface Age** (`crunch`): the Prime Number Cruncher, N to 1000, K to 500, 60,195 trials, in
whole numbers ([Choices](#choices)). Prints `Starting:`, 1 and the 168 primes to 997, then
`Finished.`

| | Assembly | C | VM | Folio | Hopper |
|---|---:|---:|---:|---:|---:|
| Seconds at 16 MHz | 1.83 | 1.61 | 3.84 | 3.91 | 4.50 |
| Cycles | 29,339,959 | 25,690,080 | 61,434,981 | 62,629,681 | 71,951,928 |
| Against assembly | 1 x | 0.88 x | 2.1 x | 2.2 x | 2.5 x |

All three make every division and multiplication: the assembly with its own `udivide` and
`umultiply`, the C through cc's runtime, the VM with its unsigned `DIVW` and `MULW` (and its tests with
`BEQWF`, compare and branch in one), Hopper with
its checked `DIVU` and `MULU`. The
assembly's `udivide` shifts and subtracts only for the quotient's bits that can be set: a divisor
under 256 with the dividend's high byte under it (every trial here but K of 2 from N
of 512 and K of 3 from N of 768), or a divisor of 256 or more, takes 8 passes, with the remainder in `A` for a small divisor;
cc's runtime (`CMath`, which pas's programs call too) divides the same way, a byte at a time for a
divisor under 256, with the passes for a divisor under 128 unrolled and, for a divisor of 256 or
more, the passes a remainder under 128 cannot reach only shifts
([CC.md](../Applets/C/Docs/CC.md#the-runtime)). cc knows `n`, `k` and `l` are never negative and
calls the unsigned divide and multiply ([CC.md](../Applets/C/Docs/CC.md#unsigned-arithmetic)).
The IDE's build of `Crunch.asm` is 27,974,689 cycles (1.75 s).

The tests are in `tests/Hopper6502.Bios.Tests/SameWorkTests.cs`: they fill the card as Install
/usr does, build each program on the board, check its output (the Mandelbrot picture and the
cruncher's numbers are worked out in C#) and its cycles (10% guard), and the blink's pin and timing.

How the sieve compares with the machines BYTE measured in 1981 and 1983, by wall clock and scaled
to 1 MHz: [Sieve_History](../Docs/Infographics/Sieve_History.png). The same for the cruncher and
the machines Interface Age measured in 1980: [InterfaceAge_History](../Docs/Infographics/InterfaceAge_History.png).

**Tigger C**, the maintainer's earlier C compiler (hopper repository,
`Source/Languages/TiggerC/Samples`), on the Hopper 6502 SBC v1 at 8 MHz. Its `sieve.tc` and
`mandelbrot.tc` do the same work as `sieve.c` and `mandel.c`: 8191 flags, 10 iterations, 1899
primes; TinyBasic's integer Mandelbrot, 79 x 25 characters. Its times are the programs' own
(from the start of the work to its end, so without loading); cycles are those times x 8 MHz.

| Benchmark | Tigger C, v1, 8 MHz | Cycles (about) | cc's cycles | Against cc |
|---|---:|---:|---:|---:|
| BYTE sieve | 4.56 s | 36.4 M | 9,836,276 | 3.7 x |
| Mandelbrot | 8.83 s | 70.6 M | 36,156,299 | 2.0 x |

## Other C compilers

The same C sources compiled by three modern 6502 C compilers, run on the same emulated v2
board and timed the same way (from the Enter to the next prompt). The sources are
`Applets/C/Samples/sieve.c`, `mandel.c`, `crunch.c` and `Fibo.c` (Fibo(16), the same work as
`Fibo.asm`), and on its own, because not every compiler has `float`, `fmandel.c`
([Floats](#floats-fmandel)). Every build prints exactly what cc's build prints. The other three
were measured on main at `a5ab53e`; cc's Mandelbrot is with its tail calls and its frame moves written inline
([CC.md](../Applets/C/Docs/CC.md#function-calls)), its Fibo with its recursion in zero page
([CC.md](../Applets/C/Docs/CC.md#calls)), its sieve with its in-order loop tests, its
Mandelbrot and Interface Age with its unsigned arithmetic and faster `CMath`
([CC.md](../Applets/C/Docs/CC.md#unsigned-arithmetic)).

All three are cross-compilers: they run on a PC and only produce 6502 code. cc is the only one of
the four that compiles on the board itself.
On one page: [C_Compilers_Shootout](../Docs/Infographics/C_Compilers_Shootout.png).

| Benchmark | Compiler | Cycles | Seconds at 16 MHz | Bytes | Against cc |
|---|---|---:|---:|---:|---:|
| BYTE sieve | **cc (ours)** | 9,836,276 | 0.61 | 512 | 1 x |
| | Oscar64 | 15,866,668 | 0.99 | 1,210 | 1.61 x |
| | llvm-mos | 21,118,919 | 1.32 | 4,557 | 2.15 x |
| | cc65 | 62,639,963 | 3.91 | 2,026 | 6.37 x |
| Mandelbrot | **cc (ours)** | 36,156,299 | 2.26 | 1,195 | 1 x |
| | Oscar64 | 52,008,797 | 3.25 | 780 | 1.44 x |
| | llvm-mos | 63,868,932 | 3.99 | 1,167 | 1.77 x |
| | cc65 | 94,335,922 | 5.90 | 2,366 | 2.61 x |
| Interface Age | **cc (ours)** | 25,710,308 | 1.61 | 648 | 1 x |
| | llvm-mos | 36,897,020 | 2.31 | 2,720 | 1.44 x |
| | Oscar64 | 51,193,419 | 3.20 | 1,175 | 1.99 x |
| | cc65 | 59,903,981 | 3.74 | 1,989 | 2.33 x |
| Fibo | **cc (ours)** | 272,205 | 0.02 | 222 | 1 x |
| | llvm-mos | 294,435 | 0.02 | 2,315 | 1.08 x |
| | cc65 | 525,554 | 0.03 | 1,683 | 1.93 x |
| | Oscar64 | 561,911 | 0.04 | 1,111 | 2.06 x |

`Fibo.c` adds each leaf's n to one sum, as `Fibo.asm` and `Fibo.vma` do. Written as
`return fibo(n - 1) + fibo(n - 2)`, Oscar64 works out `fibo(16)` while compiling and only prints
987. With the sum, all four make the calls. NRL is left out: llvm-mos and Oscar64 turn its sum
loop into the constant 500500.

Where each runs: cc's programs run as `/c/name` on the card `RegularBenchmarkTests` uses, which
holds cc, asm and `/usr/include` ahead of `/c`, as a real board's card does after Install /usr.
Finding a program walks the directory entries ahead of it, about 3,300 cycles each, so cc's figures
include that walk: about 10,000 cycles more since `FloatMul`, `FloatSq` and `FloatAdd` joined
`/usr/include` (Fibo takes 262,274 cycles on the same card without them). The other three run as
`/PROG`, at the root of a card with only their program (fmandel's with `/usr/include` too).

Bytes are the whole file loaded at `0x0B00`: code, constants and runtime. The other three also
carry the same small platform layer, compiled by each: `putchar`, `malloc` and `free` through
the BIOS (`PrintChar`, `MemAllocate`, `MemFree`) and a `printf` for `%d %u %ld %c %s`; for
fmandel also the OLED built-ins in plain C (a copy of `COled.asm`'s driver) and `kbhit` and
`getch` through the BIOS. Its
`printf` links a 32-bit divide for `%ld` even where nothing prints a `long`, so 0.6K to 1.3K of
each of their figures is that layer. The benchmark's own code (its `main` and `fibo`) is smaller:
the sieve's is 276 bytes for Oscar64, 369 for cc65 and 2,362 for llvm-mos at `-O3`, which
unrolls it.

How each was built. All three target a 65C02 where they can, load and start at `0x0B00`, keep
their zero page in the applet's `0x59`-`0xDF`, and return to the shell with `RTS`. Each is at
its fastest options here:

| Compiler | Version | Options | Notes |
|---|---|---|---|
| llvm-mos | SDK v23.4.0 (clang 24.0.0git `a40207a`) | `-O3 -mcpu=mosw65c02`, LTO, `-mlto-zp=103` | `-Os` is within 4% and smaller (sieve: 2,385 bytes against 4,557); `-O2` is no faster |
| Oscar64 | git `4a19987` (14 Dec 2026) | `-O2 -n` | `-O3` is larger and no faster but on Fibo (1%); Oscar64 has no 65C02 option: plain 6502 code |
| cc65 | V2.19, git `0264732` | `-Oirs -Cl --cpu 65c02`, runtime library built for the 65C02 | `-Cl` (static locals) is up to 18% faster than without (the sieve). The 65C02 runtime is within 2% of the 6502 one. The compiler takes only `6502` or `65c02`: no `RMB`, `SMB`, `BBR` or `BBS` |

- **llvm-mos**: its own link script (registers `__rc0`-`__rc31` at `0x59`, the soft stack
  from `0xE000` down) and its stock start-up pieces (`init-stack`, `copy-zp-data`, `zero-bss`,
  `exit-return`).
- **Oscar64**: built from source with three addresses changed in its Atari layout (registers
  `0x80`-`0xDF`, zero-page variables `0x59`-`0x80`, its 55-byte start-up at `0x0B00` and the
  code right after it, raw binary). Oscar64
  has no option to place them, and its default layout uses `0x02`-`0x63`, the BIOS's. Code
  generation is unchanged. Its start-up is its own `crt.c` returning with `RTS`. Oscar64 makes a
  string literal `const`, so `mandel.c`'s `glyphs` became `const char*` for it; nothing else
  changed.
- **cc65**: its `none` target's start-up and library (rebuilt with `--cpu 65c02`), with a
  linker config for our map.

None of this is in the repository (no third-party code or binaries); it was built in a scratch
folder for this measurement.

### Floats: fmandel

`Applets/C/Samples/fmandel.c` draws the Mandelbrot set in `float`s on the OLED: 128 x 64 pixels,
up to 24 iterations each, with an emulated SSD1306 on the I2C header. The picture is the same from
every build that runs it. cc is measured on current main, the others on main at `230ca00` with #235; every card
here had `/usr/include` on it.

| Compiler | `float` | Cycles | Seconds at 16 MHz | Bytes | Against cc | The OLED calls |
|---|---|---:|---:|---:|---:|---|
| **cc (ours)** | yes | 333,347,564 | 20.83 | 4,311 | 1 x | its built-ins (`oledBegin` ...), from the C runtime's `COled` unit |
| Oscar64 `-O2` | yes | 358,162,065 | 22.39 | 2,484 | 1.07 x | `COled`'s driver in plain C in the platform layer; `kbhit`, `getch` through the BIOS |
| Oscar64 `-Os` | yes | 371,295,383 | 23.21 | 2,410 | 1.11 x | the same |
| llvm-mos `-O3`, `f` on each literal | yes | 584,766,902 | 36.55 | 7,478 | 1.75 x | the same |
| llvm-mos `-O3`, as written | in `double` | 3,446,872,890 | 215.43 | 21,102 | 10.34 x | the same |
| cc65 | no | | | | | cannot compile it: no `float` type ("Integer expression expected", then an internal check failure) |

- **llvm-mos follows C**: `0.0390625` and `2.0` are `double` literals, so `(py - 32) * 0.0390625`
  and `2.0 * zx * zy` are done in `double` and converted back. With an `f` on each literal (a
  changed source) it is all `float`. `-fsingle-precision-constant` changed nothing, and its `-Os`
  and `-Oz` builds of fmandel reset the board within 2M cycles (cause not found); its other four
  run at `-Os` and `-Oz`.
- cc and Oscar64 treat the literals as `float` (cc has no `double`).
- **cc's floats**: it multiplies by quarter squares, with 2K of tables it builds in the heap on
  the first multiply (`Applets/System/FloatMul.asm`), squares `x * x` with three products instead
  of nine, multiplies by a power of two (`2.0 * zx`) or by zero without multiplying, and adds (0 + 0 too) with
  `FloatAdd.asm`; all of it rounds exactly as IEEE single precision does (to nearest, ties to even).

### Size settings

Each compiler's build for size beside its build for speed (cycles / bytes), measured on main at
`230ca00` with #235. cc has no size switch (the maintainer's decision); its files are already the
smallest but the Mandelbrot's.

| | llvm-mos `-O3` | llvm-mos `-Os` | llvm-mos `-Oz` | Oscar64 `-O2` | Oscar64 `-Os` | cc65 `-Oirs -Cl` | cc65 `-O` | cc65 `-O -Cl` |
|---|---|---|---|---|---|---|---|---|
| Sieve | 21,086,193 / 4,571 | 21,869,178 / 2,399 | 22,200,852 / 2,174 | 15,866,668 / 1,210 | 15,925,342 / 1,255 | 62,624,508 / 2,045 | 88,263,696 / 2,012 | 63,025,678 / 2,021 |
| Mandelbrot | 63,852,467 / 1,181 | 63,786,103 / 1,152 | 64,348,509 / 1,195 | 52,008,797 / 780 | 52,031,532 / 786 | 94,382,644 / 2,385 | 100,487,437 / 2,311 | 94,499,653 / 2,364 |
| Cruncher | 36,921,893 / 2,734 | 36,908,518 / 2,448 | 38,034,594 / 2,361 | 51,193,419 / 1,175 | 51,196,519 / 1,163 | 59,511,106 / 2,008 | 67,397,663 / 2,001 | 60,430,214 / 1,982 |
| Fibo | 295,775 / 2,329 | 297,310 / 2,068 | 287,453 / 1,962 | 561,911 / 1,111 | 563,026 / 1,104 | 526,793 / 1,702 | 677,220 / 1,693 | 677,320 / 1,661 |
| fmandel | 584,766,902 / 7,478 (`f` literals) | resets the board | resets the board | 358,162,065 / 2,484 | 371,295,383 / 2,410 | no `float` | no `float` | no `float` |

### What they do that cc does not

- **Arguments in registers.** llvm-mos and cc both turn `fibo`'s last call into a jump back to
  its start (a tail call: 1596 `JSR`s instead of 3193). llvm-mos passes n in A and X and its
  callee saves the zero-page registers it uses (`PHX`/`PHY`). cc keeps n in zero page and the
  caller pushes it around the one call after which it still reads it; `n - 1` is a `DEC` of n
  itself ([CC.md](../Applets/C/Docs/CC.md#calls)). cc65 and Oscar64 make all 3193 calls.
- **Unsigned arithmetic where values are never negative.** llvm-mos proves `n` and `k` positive
  in the cruncher and calls an unsigned divide (`__udivhi3`) with no sign handling around it. cc
  now does the same for an `int` `*`, `/` or `%` whose sides it knows are not negative (a simpler
  rule: literals, `char`s, and locals whose every store keeps them so,
  [CC.md](../Applets/C/Docs/CC.md#unsigned-arithmetic)), with faster unsigned routines: llvm-mos
  takes 1.44 times cc's cycles on the cruncher.
- **Locals in zero page, a static stack.** cc, llvm-mos and Oscar64 keep a function's locals out
  of a stack frame when it is not recursive: llvm-mos in zero-page registers, Oscar64 in
  zero-page temporaries and a static stack, cc in zero page. cc65 keeps them on a software stack
  through `(sp),y`: 1.6 to 6.4 times slower than cc on the sieve, the Mandelbrot and the cruncher.
- **Where cc wins.** cc's pointer loops make the sieve the fastest of the four. llvm-mos
  adds `flags` to the index on every pass. cc's divide by a small constant, a byte at a time with
  the passes unrolled, and its unrolled 8 x 8 multiply make the Mandelbrot the fastest too, and
  with the unsigned routines the cruncher. Its quarter-square float multiply makes the float
  Mandelbrot the fastest of the three that compile it (Oscar64 takes 1.07 times its cycles). cc's files are the
  smallest but for the two Mandelbrots: the integer one is 1,195 bytes (Oscar64's 780 and
  llvm-mos's 1,167 are smaller; cc's `main` is 635 bytes and its unrolled runtime about 530), the
  float one 4,311 (Oscar64's 2,484: cc's carries the table multiply and a second, faster add).
  Otherwise a program carries only the runtime units it calls.

## Choices

- **Mandelbrot** is integer by its definition (numbers in fiftieths), so no floating point is
  needed. Quotients are truncated toward zero, as TinyBasic's `/` is.
- **Interface Age** uses whole numbers, which the magazine allowed ("integer variables"):
  `L = N / K`, and "M > L" becomes "L times K is short of N". This is the form every compiled
  language uses in the definition. The listing as printed uses floating point.
- **Fibo** keeps every call in assembly: each of the 3193 is a `JSR` and returns with `RTS`
  (cc's C makes the last a jump). The leaves add their value to one sum, so a call keeps nothing
  on the stack but its return address.

## Running one in the IDE

1. File → Open, and pick a file in this folder (for example `Sieve.asm`).
2. Choose **Debug → Clock → 16 MHz** and
   **Debug → Run Mode → BIOS applet**.
3. Press **Ctrl+F5**. The IDE boots the BIOS, uploads the benchmark and runs it; the result shows
   in the Console. To time it, build it on the board and type `time sieve` (above).

On the board the names are `SIEVE`, `FIBO`, `MANDELBRO`, `NRLBENCHM`, `CRUNCH` and `BLINK` (at most
9 letters).

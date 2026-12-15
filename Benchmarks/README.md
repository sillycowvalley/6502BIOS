# Benchmarks

The five regular benchmarks the maintainer runs on every machine, here as BIOS applets in
Hopper Assembly. Each file is one benchmark. The C versions of two of them
are samples for the board's own C compiler: `Applets/C/Samples/sieve.c` and `mandel.c`. Three
are also in VM assembly: `Applets/VM/Samples/Sieve.vma`, `Fibo.vma` and `Mandel.vma`
([below](#the-same-work-in-three-languages)).

Each one does exactly the work of the listing that defines it (the definitions are in the TTLSim
repository, `Ida/Documentation`) and prints its result so it can be checked. None prints a time
of its own: time one with the shell's `time` ([Shell.md](../Docs/Shell.md)), which prints the
real time in seconds when it ends:

```
/usr/src/asm $ time sieve
10 iterations

1899 primes
real 0.75
```

## Results

The Hopper SBC v2 at 14 MHz, emulated, under the new BIOS. Cycles run from the Enter after the
name to the next prompt, so loading the program, its output and its exit are included.

| Benchmark | File | What it does and prints | Cycles | Seconds at 14 MHz |
|---|---|---|---:|---:|
| BYTE sieve | `Sieve.asm` | Gilbreath's sieve (BYTE, September 1981): 8191 flags, 10 iterations. Prints `1899 primes` | 10,587,072 | 0.76 |
| Fibo | `Fibo.asm` | Fibonacci by recursion, `Fibo(16)`: 3193 calls. Prints `Fibo (16) = 987` | 120,531 | 0.01 |
| Mandelbrot | `Mandelbrot.asm` | The integer Mandelbrot of Gordon's TinyBasic: 79 x 25 characters, 13,396 steps, every multiply and divide made. Prints the picture | 58,277,732 | 4.16 |
| NRL | `NRL.asm` | Noel's Retro Lab's loop test: 10 passes, each summing 1 to 1000 (32-bit sum through `Long.Add`, native code from `Applets/System/Long.asm`). Prints ten dots and `500500` | 1,436,148 | 0.10 |
| Interface Age | `Crunch.asm` | The Prime Number Cruncher (Interface Age, June 1980): N to 1000, K to 500, 60,195 trials. Prints `Starting:`, 1 and the 168 primes to 997, `Finished.` | 27,963,682 | 2.00 |

### C beside assembly

The same work in C, same output, measured the same way: compiled by cc on the board (`cc sieve`,
which writes `sieve.asm` and chains to `asm`: [CC.md](../Applets/C/Docs/CC.md)).

| Benchmark | Assembly | C | C cycles | C is slower by |
|---|---:|---:|---:|---:|
| BYTE sieve | 0.76 s | 0.95 s (`sieve.c`) | 13,312,279 | 1.26 x |
| Mandelbrot | 4.16 s | 4.26 s (`mandel.c`) | 59,652,211 | 1.02 x |

Each C program stops on Ctrl+C: a 5-cycle check at the top of each loop that might not end and
at each recursive function's start ([CC.md](../Applets/C/Docs/CC.md#ctrlc)). It costs `sieve.c`
6% (its inner loop steps by a variable, `prime`) and `mandel.c` and `crunch.c` under 0.1%.

The tests are `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs`. They build and run
each benchmark (the C ones compiled by cc and asm on the emulated board), check what it prints (the Mandelbrot picture and the cruncher's numbers are
worked out in C# from the listings), and fail if a benchmark gets more than 10% slower than the
cycles above. When an optimisation makes one faster, update the figure here and in the test.

## Integer BASIC

All five are also in Integer BASIC, for `int` ([Int.md](../Applets/Int/Docs/Int.md)):
`Applets/Int/Samples/*.int`, which Install /usr puts in `/usr/src/int` (`int /usr/src/int/sieve.int`).
Measured as above, from the Enter after `int file` to the next prompt (so loading the file is
included):

| Benchmark | File | Cycles | Seconds at 14 MHz | Against assembly |
|---|---|---:|---:|---:|
| BYTE sieve | `sieve.int` | 1,141,762,597 | 81.55 | 108 x |
| Fibo | `fibo.int` | 28,302,078 | 2.02 | 235 x |
| Mandelbrot | `mandelbrot.int` | 494,756,611 | 35.34 | 8.5 x |
| NRL | `nrl.int` | 45,943,380 | 3.28 | 32 x |
| Interface Age | `crunch.int` | 449,472,629 | 32.11 | 16 x |

The sieve took 1850 s in Integer BASIC on the 1 MHz Apple II (BYTE, September 1981): 23 times
longer. `int` has Ken's two caches, which Integer BASIC did not: where each variable and each
line is ([Int.md](../Applets/Int/Docs/Int.md#how-it-is-built)). The tests are in `tests/Hopper6502.Bios.Tests/IntTests.cs` (10% guard, as for the others).

## Pascal

All five are also Ken's Pascal listings (TTLSim's `Ida/Documentation/TurboPascal`, and his
`nrl.pas` with a longint sum), unchanged, for `pas` ([Pas.md](../Applets/Pascal/Docs/Pas.md)):
`Applets/Pascal/Samples/*.PAS`, which Install /usr puts in `/usr/src/pas`. Each is compiled there
by `pas`, which chains to `asm` (`pas sieve` makes `sieve`), and measured as above:

| Benchmark | File | Cycles | Seconds at 14 MHz | Against assembly | Against C |
|---|---|---:|---:|---:|---:|
| BYTE sieve | `sieve.pas` | 15,274,167 | 1.09 | 1.44 x | 1.14 x |
| Fibo | `fibo.pas` | 819,390 | 0.06 | 6.8 x | |
| Mandelbrot | `mandel.pas` | 60,906,104 | 4.35 | 1.05 x | 1.02 x |
| NRL | `nrl.pas` (a longint sum) | 1,265,994 | 0.09 | 0.88 x | |
| Interface Age | `crunch.pas` | 52,897,533 | 3.78 | 1.89 x | 0.99 x |

Two more versions of NRL, as Turbo Pascal 3 (which has no longint) would have it: `nrlw.pas`,
the sum in two integers, 614,696 cycles (0.04 s), and `nrlr.pas`, the sum a real,
11,433,891 cycles (0.82 s). "Against C" compares with `sieve.c`, `mandel.c` and `crunch.c` above
and [below](#the-same-work-in-three-languages). The assembly is the IDE's optimised build; `pas`'s programs are
built by the board's `asm`, which optimises each method on its own and copies none into another
([Asm.md](../Docs/Asm.md#optimiser)).
Each program stops on Ctrl+C: a 5-cycle check in each `while` and `repeat` pass and at each
routine's start, and on every 256th step of an integer `for` ([Pas.md](../Applets/Pascal/Docs/Pas.md));
of Interface Age's 3.78 s, 0.02 s is its check. The tests are
`tests/Hopper6502.Bios.Tests/PasTests.cs` (10% guard).

## The same work in three languages

Blink, the sieve, Fibo, Mandelbrot and Interface Age are written in Hopper Assembly (`Blink.asm`,
`Sieve.asm`, `Fibo.asm`, `Mandelbrot.asm`, `Crunch.asm` here), in C (`Applets/C/Samples/blink.c`,
`sieve.c`, `mandel.c`, `crunch.c`; Fibo has no C version yet) and in VM assembly
(`Applets/VM/Samples/Blink.vma`, `Sieve.vma`, `Fibo.vma`, `Mandel.vma`, `Crunch.vma`), each doing
the same work. Install /usr puts them on the board in
`/usr/src/asm`, `/usr/src/c` and `/usr/src/vasm` (names in lower case), and each builds there:

| Language | Build in its folder | Then type |
|---|---|---|
| Hopper Assembly | `asm sieve.asm sieve` | `sieve` |
| C | `cc sieve` | `sieve` |
| VM assembly | `vasm sieve` | `sieve` (runs through `vm`) |

**Sieve**: 8191 flags, 10 iterations, the flags from the heap. Each prints `10 iterations`, a
blank line and `1899 primes`. Built on the board and run there (14 MHz, cycles from the Enter to
the prompt):

| | Assembly | C | VM |
|---|---:|---:|---:|
| Seconds at 14 MHz | 0.76 | 0.95 | 5.84 |
| Cycles | 10,653,979 | 13,360,147 | 81,725,429 |
| Slower than assembly by | 1 x | 1.25 x | 7.7 x |

The assembly figure is the board's own `asm` build; the IDE's runs 0.76 s too, 5 bytes smaller
([Asm.md](../Docs/Asm.md#optimiser)).
All three run Gilbreath's algorithm. The C is his listing, with indexes; cc turns its three loops
into pointer loops ([CC.md](../Applets/C/Docs/CC.md#pointer-loops)). The assembly and the VM
keep addresses (`&flags[i]`, `&flags[k]`) and test each loop at its bottom; the VM version works
on its locals directly: `READBL` and `WRITEBL` (through a local pointer), `ADDLL` (`k += prime`)
and the compare-and-branch `BLELR` and `BGTLF`.

**Blink**: the LED on pin 0 (PA0), one second on and one off, until a key, Ctrl+C or the NMI
button (the BIOS's `SerialIsAvailable` is true for a break too); then it takes the key and prints
`Stopped`.

**Fibo**: `Fibo(16) = 987` by its recursion, 3193 calls, each a real call and return (`JSR`/`RTS`
in assembly, `CALL`/`RET` in the VM). Prints `Fibo (16) = 987`.

| | Assembly | C | VM |
|---|---:|---:|---:|
| Seconds at 14 MHz | 0.01 | none yet | 0.15 |
| Cycles | 190,704 | | 2,034,707 |
| Slower than assembly by | 1 x | | 11 x |

**Mandelbrot**: the picture of the listing above (79 x 25 characters).

| | Assembly | C | VM |
|---|---:|---:|---:|
| Seconds at 14 MHz | 4.17 | 4.26 | 6.04 |
| Cycles | 58,366,050 | 59,683,652 | 84,495,342 |
| Slower than assembly by | 1 x | 1.02 x | 1.4 x |

`Mandel.vma` keeps its variables as signed words in zero page and makes every multiplication
and division with the VM's signed `MULI` and `DIVI` (truncated toward zero). These are quick for
small numbers: the smaller operand multiplies, stopping when its bits run out, and a divisor
below 256 (50 and 100 here) divides a byte at a time.

**Interface Age** (`crunch`): the Prime Number Cruncher, N to 1000, K to 500, 60,195 trials, in
whole numbers ([Choices](#choices)). Prints `Starting:`, 1 and the 168 primes to 997, then
`Finished.`

| | Assembly | C | VM |
|---|---:|---:|---:|
| Seconds at 14 MHz | 2.09 | 3.81 | 6.70 |
| Cycles | 29,323,188 | 53,273,277 | 93,778,409 |
| Slower than assembly by | 1 x | 1.8 x | 3.2 x |

All three make every division and multiplication: the assembly with its own `udivide` and
`umultiply`, the C through cc's runtime, the VM with its unsigned `DIVW` and `MULW`. The
assembly's `udivide` shifts and subtracts only for the quotient's bits that can be set: a divisor
under 256 with the dividend's high byte under it (every trial here but K of 2 from N
of 512 and K of 3 from N of 768), or a divisor of 256 or more, takes 8 passes, with the remainder in `A` for a small divisor;
cc's runtime takes 16 for any dividend over 255. The IDE's build is 27,963,682 cycles (2.00 s).

The tests are in `tests/Hopper6502.Bios.Tests/SameWorkTests.cs`: they fill the card as Install
/usr does, build each program on the board, check its output (the Mandelbrot picture and the
cruncher's numbers are worked out in C#) and its cycles (10% guard), and the blink's pin and timing.

How the sieve compares with the machines BYTE measured in 1981 and 1983, by wall clock and scaled
to 1 MHz: [Sieve_History](../Docs/Infographics/Sieve_History.png). The same for the cruncher and
the machines Interface Age measured in 1980: [InterfaceAge_History](../Docs/Infographics/InterfaceAge_History.png).

## Choices

- **Mandelbrot** is integer by its definition (numbers in fiftieths), so no floating point is
  needed. Quotients are truncated toward zero, as TinyBasic's `/` is.
- **Interface Age** uses whole numbers, which the magazine allowed ("integer variables"):
  `L = N / K`, and "M > L" becomes "L times K is short of N". This is the form every compiled
  language uses in the definition. The listing as printed uses floating point.
- **Fibo** keeps every call: each of the 3193 is a `JSR` and returns with `RTS`. The leaves add
  their value to one sum, so a call keeps nothing on the stack but its return address.

## Running one in the IDE

1. File → Open, and pick a file in this folder (for example `Sieve.asm`).
2. Choose **Debug → Board → Hopper 6502 SBC v2**, **Debug → Clock (v2) → 14 MHz** and
   **Debug → Run Mode → BIOS applet**.
3. Press **Ctrl+F5**. The IDE boots the BIOS, uploads the benchmark and runs it; the result shows
   in the Console. To time it, build it on the board and type `time sieve` (above).

On the board the names are `SIEVE`, `FIBO`, `MANDELBRO`, `NRLBENCHM`, `CRUNCH` and `BLINK` (at most
9 letters).

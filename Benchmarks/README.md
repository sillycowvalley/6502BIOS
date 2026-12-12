# Benchmarks

Michael's regular benchmarks: the five he runs on all his machines, here as BIOS applets in
Hopper Assembly. Each file is one benchmark. The C versions of two of them
are samples for the board's own C compiler: `Applets/C/Samples/sieve.c` and `mandel.c`.

Each one does exactly the work of the listing that defines it (the definitions are in the TTLSim
repository, `Ida/Documentation`), prints its result so it can be checked, then prints its time
in milliseconds from the BIOS clock (`TimeMillis`). `Stopwatch.asm` is the timing they share.

## Results

The Hopper SBC v2 at 14 MHz, emulated, under the new BIOS. Cycles run from the Enter after the
name to the next prompt, so loading the program, its output and its exit are included.

| Benchmark | File | What it does and prints | Cycles | Seconds at 14 MHz |
|---|---|---|---:|---:|
| BYTE sieve | `Sieve.asm` | Gilbreath's sieve (BYTE, September 1981): 8191 flags, 10 iterations. Prints `1899 primes` | 10,592,259 | 0.76 |
| Fibo | `Fibo.asm` | Fibonacci by recursion, `Fibo(16)`: 3193 calls. Prints `Fibo (16) = 987` | 137,159 | 0.01 |
| Mandelbrot | `Mandelbrot.asm` | The integer Mandelbrot of Gordon's TinyBasic: 79 x 25 characters, 13,396 steps, every multiply and divide made. Prints the picture | 58,297,634 | 4.16 |
| NRL | `NRL.asm` | Noel's Retro Lab's loop test: 10 passes, each summing 1 to 1000 (32-bit sum through the BIOS `LongAdd`). Prints ten dots and `500500` | 1,996,208 | 0.14 |
| Interface Age | `InterfaceAge.asm` | The Prime Number Cruncher (Interface Age, June 1980): N to 1000, K to 500, 60,195 trials. Prints `Starting:`, 1 and the 168 primes to 997, `Finished.` | 55,528,883 | 3.97 |

### C beside assembly

The same work in C, same output, measured the same way: compiled by CC on the board (`cc sieve`,
`cc mandel`), and by cca and asm on the board (`cca sieve`, then `asm sieve`:
[CAsm.md](../Applets/C/Docs/CAsm.md)).

| Benchmark | Assembly | C by CC | CC cycles | C by cca | cca cycles |
|---|---:|---:|---:|---:|---:|
| BYTE sieve | 0.76 s | 10.81 s (`sieve.c`) | 151,265,409 | 3.44 s | 48,125,289 |
| Mandelbrot | 4.16 s | 16.52 s (`mandel.c`) | 231,294,144 | 8.25 s | 115,494,519 |

The tests are `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs`. They build and run
each benchmark (the C ones compiled by CC, and by cca and asm, on the emulated board), check what it prints (the Mandelbrot picture and the cruncher's numbers are
worked out in C# from the listings), and fail if a benchmark gets more than 10% slower than the
cycles above. When an optimisation makes one faster, update the figure here and in the test.

## Blink

`Blink.asm` is not a benchmark: it is the native blink, beside `Applets/C/Samples/blink.c` and
`Applets/VM/Samples/Blink.vma`. It blinks the LED on pin 0 (PA0), one second on and one off,
until a key, Ctrl+C or the NMI button. The test is in `tests/Hopper6502.Bios.Tests/AppletTests.cs`.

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
3. Press **Ctrl+F5**. The IDE boots the BIOS, uploads the benchmark and runs it; the result and
   the time show in the Console.

On the board the names are `SIEVE`, `FIBO`, `MANDELBRO`, `NRLBENCHM`, `INTERFACE` and `BLINK` (at most
9 letters).

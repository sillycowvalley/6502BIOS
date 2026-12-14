# asm: Hopper Assembly on the board

`asm` (in `/bin`, source `Applets/Asm/`) assembles a Hopper Assembly BIOS applet on the v2 board,
from source files on the card:

```
/ $ asm /h/Benchmarks/Sieve.asm
/h/Benchmarks/Sieve: 457 bytes
/ $ /h/Benchmarks/Sieve
10 iterations
...
```

| Command | Does |
|---|---|
| `asm source` | Assembles `source` (`.asm` may be left off) and writes the program beside it, named without `.asm` |
| `asm source program` | Writes the program as `program` |

The program is exactly what the IDE's assembler makes **without its optimiser**
(`AssemblerOptions.Optimise = false`, [Assembler.md](Assembler.md#optimiser)), byte for byte:
every method that is used, in the order it is first used from `Hopper()`, each with its own `RTS`,
then the strings and arrays. It is a little larger and slower than the IDE's optimised build
(Sieve: 457 bytes against 405).

## The language it takes

The language of [Assembler.md](Assembler.md), as a BIOS applet (`HOPPER_BIOS_APPLET`, which
`System/Definitions` defines), for the 65C02S:

- `program`, `unit`, `uses "path"` (relative to the file, `.asm` added), `friend`;
- `const` of every type, `string` (with `+`), arrays (`byte[]`, `uint[]` ...; strings inside give
  their characters), `enum` and `flags`;
- methods, calls, `inline` methods (`noopt` is accepted; there is no optimiser);
- `if` / `else if` / `else` on a flag or `BBSn`/`BBRn, zp`; `loop`, `break`, `continue`, `return`;
  `switch` on A, X or Y (compares and branches); labels, `Bxx label`, `BRA label`, `JMP label`;
- every 65C02S instruction and addressing mode, `Bxx +n`/`-n`;
- constant expressions: `+ - * / % << >> & | ^ && || == != < > <= >=`, unary `- ~ ! +`, parentheses;
- `#define`, `#undef`, `#ifdef`, `#ifndef`, `#if` (`defined()`, `!`, `&&`, `||`), `#else`,
  `#endif`, `#error`. The board's symbols are defined as the IDE defines them for v2 at 14 MHz
  (`CPU_14MHZ`, `W65C22_VIA`, `UART_16C550`); `RELEASE` drops `BIT ZP.EmulatorPCL`.

## Files on the card

The IDE's **Install /usr** ([IDE.md](IDE.md#usr)) puts the units programs use on the card:
`Applets/System` in `/usr/include/system` and `Interface` in `/usr/include/interface`, and the
benchmarks and the samples (`Applets/Asm/Samples`) in `/usr/src/asm`, all in lower case:

```
/ $ cd /usr/src/asm
/usr/src/asm $ asm sieve.asm
/usr/src/asm/sieve: 457 bytes
/usr/src/asm $ sieve
```

`mandoled.asm` draws the Mandelbrot set in floating point on a 128 x 64 OLED on the I2C header
(Float.asm's IEEE arithmetic and the C runtime's `/usr/include/c/coled`); any key stops it.

A unit that is not where its `uses` path leads is looked for in `/usr/include` by the path's last
two parts, in lower case: `uses "../Applets/System/Print"` finds `/usr/include/system/print.asm`,
and `System/Definitions`' `uses "../../Interface/BIOSInterface"` finds
`/usr/include/interface/biosinterface`. The IDE's assembler does not look there.

A card name has at most 15 characters. For `uses "../../Interface/BIOSInterface"` asm tries, in
turn, `BIOSInterface.asm`, `BIOSInterface`, then both with the last part in lower case
(`uses "Buffer"` finds `buffer.asm`). Paths may hold `.` and `..`.

## Open issues

- Not taken: switches the IDE would make a jump table (more than 8 cases on X or Y that each
  call a method, a default that does, nothing after; asm says so), label tables (an enum-typed
  array without `= { }`), `bank` units, `reserve` (read and ignored), ROM programs (only applets),
  `IRQ()`/`NMI()`.
- Not checked: private names used from another unit, names that mean different things in
  different units (the current unit's, else the first declared, is taken), instructions the CPU
  define does not have, immediate values over a byte.
- Memory: the source's tokens, names and declarations share about 40K. A program the size of the
  benchmarks with the System units it uses (12 files) needs about 17K, `snake.asm` from `cc` with the
  C runtime and its OLED unit about 36K; CC or EDIT do not fit. The arena starts at the page
  after asm's code, which ends at 0x3AF7: code that grows past 0x3AFF costs every program 256 bytes.
- At most 32 files, 255 labels and 255 branches in a method, 128 methods and 128 strings or arrays.
- `uses` paths are relative to the file, or start at `/`. A unit found in neither place is
  reported with both paths: `file not found: /usr/Interface/ZeroPage.asm or
  /usr/include/interface/zeropage.asm`.

`tests/Hopper6502.Bios.Tests/AsmTests.cs` runs asm on the emulated board for small programs (every
statement, data, inline methods, long branches, switches, labels), the five benchmarks and the
`/bin` commands, and compares each program with the IDE's build without the optimiser.

## Speed

`BenchmarkTests.Asm` times `asm` on the `.asm` that `cc` writes for two C samples (with the C
runtime units it reads), from the Enter to the prompt, at 14 MHz. It fails if a figure grows by
more than 10%.

| Source | Cycles | Time |
|---|---:|---:|
| `sieve.asm` (5.0 KB, from `sieve.c`) | 4,616,929 | 0.33 s |
| `snake.asm` (38.3 KB, from `snake.c`) | 27,696,068 | 1.98 s |

`Benchmarks/Sieve.asm` (with the System units it uses) takes 0.85 s.

Where the time goes, for `snake.asm`: reading the files (the BIOS's `FileNextStream`, 256 bytes
a call) is about 12%, turning lines into tokens about 25%, and sizing and writing the methods
about 40%. asm reads each chunk straight into its line buffer, leaving out the spaces and tabs a
line starts with and the lines that are `//` comments (each skipped by a loop of its own), looks keywords up by a flag on
their name entries, parses expressions by precedence climbing, and stops scanning an
instruction's modes at the first one past the one it wants (the table keeps them in order).

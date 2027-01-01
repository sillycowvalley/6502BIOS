---
name: c-compiler-shootout
description: Re-run the "Other C compilers" comparison - cc against llvm-mos, Oscar64 and cc65 on sieve.c, mandel.c, crunch.c, Fibo.c and fmandel.c, on the emulated v2 board - and update Benchmarks/README.md and the C_Compilers_Shootout infosheet. Use when the maintainer asks to re-measure or extend the shootout, add a compiler, or refresh the figures after cc changes.
---

# C compiler shootout

Compare cc (ours, it compiles on the board) with the modern 6502 cross-compilers llvm-mos, Oscar64
and cc65. All four compile the same C sources, run as BIOS applets on the emulated Hopper SBC v2
(seconds given at 16 MHz), and are timed from the Enter after the program's name to the next prompt.

The results live in the "Other C compilers" section of `Benchmarks/README.md` and in
`Docs/Infographics/C_Compilers_Shootout.html` and its `.png`. Keep both current: any cc change that
moves a figure updates both in the same PR (the maintainer's rule).

## Ground rules

- **Nothing third-party is committed.** The compilers, their builds, the platform layer below and
  every binary stay in a scratch folder outside the clone (the session's scratchpad or `/tmp`).
  Only C# and Hopper Assembly land in the repository; this skill keeps the rest as text.
- **Permission.** The maintainer approved downloading the three compilers from their official
  GitHub repositories and releases and running them on scratch files. Auto mode's classifier may
  still refuse the first download or the first run of a downloaded binary. If it does, stop, show
  the exact command and ask: "approve running the compilers installed in <scratch>/tc on files in
  <scratch>/bench" covers every later step.
- **Scratch does not survive a restart.** A worker restart or new container loses the scratch
  folder. Commit nothing from it; just rebuild with the steps below.
- **No `rm` on a shell variable** (`rm $X/*` is refused). Use literal paths, or `"${X:?}"/*`.

## 1. Get the compilers

Plain HTTPS to github.com works through the proxy. `gh api` on these repositories does not, since
they are not attached. Put everything in `<scratch>/tc`.

| Compiler | Get it | Build | Last used |
|---|---|---|---|
| llvm-mos | `curl -sSL -o llvm-mos-linux.tar.xz https://github.com/llvm-mos/llvm-mos-sdk/releases/latest/download/llvm-mos-linux.tar.xz`, then `tar -xJf` into `tc/llvm` | none (binary release) | SDK v23.4.0, clang 24.0.0git `a40207a` |
| Oscar64 | `git clone --depth 1 https://github.com/drmortalwombat/oscar64` | patch (below), then `cd make && make -j4 compiler` | git `4a19987` |
| cc65 | `git clone --depth 1 https://github.com/cc65/cc65` | `make -j4 bin`, then the 65C02 library (below) | V2.19, git `0264732` |

Find the latest llvm-mos tag with `git ls-remote --tags https://github.com/llvm-mos/llvm-mos-sdk`.

**cc65's runtime for the 65C02.** `none.lib` is built for a plain 6502 by default. Rebuild it:

```
make -j4 lib TARGETS=none CA65FLAGS="-g --cpu 65c02" CC65FLAGS="-g -Or -W error --cpu 65c02"
```

The cc65 compiler takes only `--cpu 6502` or `65c02`. `w65c02` (`RMB`, `SMB`, `BBR`, `BBS`) is ca65's
alone, so cc65 cannot use those instructions.

**Oscar64's patch.** Oscar64 fixes its zero-page registers per machine. Its default (C64) layout
uses `0x02`-`0x63`, which is the BIOS's zero page, and no option moves it. Its Atari layout keeps
the registers at `0x80`-`0xDF`, inside the applet's `0x59`-`0xDF`. So build with `-tm=atari` after
changing four lines of `oscar64/Compiler.cpp` (addresses only; code generation is unchanged):

| Find | Change to |
|---|---|
| `AddRegion(identZeroPage, 0x00e0, 0x00ff)` (Atari zero-page variables) | `0x0059, 0x0080` |
| `AddRegion(identStartup, 0x2000, 0x2080)` (Atari, native) | `0x0b00, 0x0b37` |
| `AddRegion(identMain, 0x2080, 0xbc00)` (Atari, native) | `0x0b37, 0xd800` |
| `mLinker->WriteXexFile(prgPath);` | `mLinker->WriteBinFile(prgPath);` |

The output then is a raw image from `0x0B00`, written as `name.xex`. The start-up (`crt.c`) is 55
bytes, ending at `0x0B37`, so the code follows it with no padding (with `0x0b80` the files carried 73
bytes of zeros). If the start-up ever grows, the link fails: then raise both `0x0b37`s to its end. Oscar64 has no 65C02 option at
all.

## 2. The sources

Copy the five samples, unchanged, into `<scratch>/bench/src/`: `Applets/C/Samples/sieve.c`,
`mandel.c`, `crunch.c`, `Fibo.c` and `fmandel.c` (the float Mandelbrot on the OLED; it needs the
OLED and keyboard built-ins below).
- **llvm-mos follows C on `fmandel.c`**: its literals (`0.0390625`, `2.0`, `4.0`) are `double`, so
  it does that maths in `double` (3.4G cycles, 21K). For its `float` row, compile a copy with an
  `f` on each literal (`srcf/fmandel.c`); `-fsingle-precision-constant` changes nothing. Its `-Os`
  and `-Oz` builds of fmandel reset the board within 2M cycles (cause not found). cc and Oscar64
  take the literals as `float`.
- **cc65 cannot compile `fmandel.c`**: it has no `float` ("Integer expression expected", then an
  internal check failure). Its row says so. cc65 refuses an absolute `#include` path, so compile from copies.

- `Fibo.c` is Fibo(16) with each leaf adding its n to one sum, the same work as `Fibo.asm` and
  `Fibo.vma`. Do not "simplify" it to `return fibo(n-1) + fibo(n-2)`: Oscar64 then works out 987 at
  compile time and makes no calls.
- **NRL (`Noel.c`) is left out.** llvm-mos and Oscar64 both fold its sum loop to the constant 500500.
- **Oscar64 only:** a string literal is `const char[]` there, so `mandel.c`'s `char* glyphs` must be
  `const char* glyphs`. Change it in a copy for Oscar64 (e.g. `srco/mandel.c`); it is the only change.

Each compiler compiles a wrapper per benchmark, `<scratch>/bench/w_<name>.c`:

```c
#include "shim.h"
#include "src/<name>.c"
```

## 3. The platform layer (scratch only)

The samples use cc's built-ins (`printf`, `putchar`, `malloc`, `free`) with no headers. One shared
layer gives all three compilers the same ones, through the BIOS. The names are changed by macro so
they don't clash with each libc's.

`<scratch>/bench/shim.h`:

```c
#define printf hop_printf
#define putchar hop_putchar
#define malloc hop_malloc
#define free hop_free
int hop_printf(const char *fmt, ...);
int hop_putchar(int c);
void *hop_malloc(unsigned int n);
void hop_free(void *p);
```

`<scratch>/bench/shim.c`:

```c
#include "shim.h"
#include <stdarg.h>
extern void bios_char(char c);            /* SysCall PrintChar 0x24 */
extern void *bios_alloc(unsigned int n);  /* SysCall MemAllocate 0x00 */
extern void bios_free(void *p);           /* SysCall MemFree 0x02 */

int putchar(int c) { bios_char((char)c); return c; }
void *malloc(unsigned int n) { return bios_alloc(n); }
void free(void *p) { bios_free(p); }

static void putu(unsigned long v)
{
    char buf[11]; char i = 0;
    do { buf[i++] = (char)('0' + (char)(v % 10)); v /= 10; } while (v);
    while (i) bios_char(buf[--i]);
}

static void putw(unsigned int v)
{
    char buf[6]; char i = 0;
    do { buf[i++] = (char)('0' + (char)(v % 10)); v /= 10; } while (v);
    while (i) bios_char(buf[--i]);
}

int printf(const char *fmt, ...)
{
    va_list ap; char c;
    va_start(ap, fmt);
    while ((c = *fmt++) != 0) {
        if (c != '%') { bios_char(c); continue; }
        c = *fmt++;
        if (c == 'l') {
            long v = va_arg(ap, long);
            c = *fmt++;
            if (v < 0) { bios_char('-'); v = -v; }
            putu((unsigned long)v);
        } else if (c == 'd') {
            int v = va_arg(ap, int);
            if (v < 0) { bios_char('-'); putw((unsigned int)(-v)); }
            else putw((unsigned int)v);
        } else if (c == 'u') {
            putw(va_arg(ap, unsigned int));
        } else if (c == 'c') {
            bios_char((char)va_arg(ap, int));
        } else if (c == 's') {
            const char *s = va_arg(ap, const char *);
            while (*s) bios_char(*s++);
        } else {
            bios_char(c);
        }
    }
    va_end(ap);
    return 0;
}
```

Every build must:
- load and start at `0x0B00` (`Interface/MemoryMap.asm`);
- keep its zero page in `0x59`-`0xDF` (`Interface/ZeroPage.asm`);
- call the BIOS as `LDX #id` then `JMP (0x22)` from a subroutine;
- return to the shell with `RTS`;
- keep BSS inside the file, because the BIOS heap starts on the page after the loaded file, and
  `malloc` (the sieve's flags) would otherwise land on the program's variables.

### llvm-mos (`<scratch>/bench/llvm`)

`link.ld`:

```
__rc0 = 0x59;
INCLUDE imag-regs.ld
MEMORY {
  zp : ORIGIN = __rc31 + 1, LENGTH = 0xE0 - (__rc31 + 1)
  ram : ORIGIN = 0x0B00, LENGTH = 0xE000 - 0x0B00
}
REGION_ALIAS("c_readonly", ram)
REGION_ALIAS("c_writeable", ram)
SECTIONS { INCLUDE c.ld }
__stack = 0xE000;
__prog_end = ADDR(.noinit) + SIZEOF(.noinit);
OUTPUT_FORMAT { FULL(ram, 0, __prog_end - 0x0B00) }
```

`bios.s` (arguments: a char in A; an int in A/X; a pointer in, and a pointer returned in, `__rc2`/`__rc3`):

```
.text
.global bios_char
bios_char:
  ldx #0x24
  jmp (0x22)
.global bios_alloc
bios_alloc:
  sta 0x10
  stx 0x11
  ldx #0x00
  jsr dispatch
  lda 0x1A
  sta __rc2
  lda 0x1B
  sta __rc3
  rts
.global bios_free
bios_free:
  lda __rc2
  sta 0x1A
  lda __rc3
  sta 0x1B
  ldx #0x02
dispatch:
  jmp (0x22)
```

Build (fastest: `-O3`; for the size settings table also `-Os` and `-Oz` in place of `-O3`; `-O2` is
no faster):

```
<tc>/llvm/llvm-mos/bin/clang --config mos-common.cfg -mcpu=mosw65c02 -mlto-zp=103 -O3 \
  -Wno-main-return-type -o NAME.bin -Wl,-Map,NAME.map -L. -T link.ld \
  ../w_NAME.c ../shim.c bios.s -lcrt0 -linit-stack -lcopy-zp-data -lzero-bss -lexit-return
```

Do not add the SDK's `crt0.o` by hand (it duplicates `.call_main`). `-lcopy-zp-data` is needed: LTO
puts constants such as `mandel.c`'s glyph string in zero page, and without the copy they read as 0.
To read the code: `llvm-objdump -d --mcpu=mosw65c02 NAME.bin.elf`.

### Oscar64 (`<scratch>/bench/oscar`)

- `hopper_crt.c`: a copy of `oscar64/include/crt.c` with two changes:
  - `int main(void);` becomes `void main(void);`;
  - at `.spexit`, the line `#if defined(__ATARI__) || defined(OSCAR_TARGET_NES)` and its
    `jmp .spexit` become `#if defined(__ATARI__)`, `rts`, then `#elif defined(OSCAR_TARGET_NES)`,
    `jmp .spexit` (return to the shell).
- `bios.c`:

```c
__asm bios_dispatch
{
    jmp ($0022)
}

void bios_char(char c)
{
    __asm { lda c
            ldx #$24
            jsr bios_dispatch }
}

void * bios_alloc(unsigned int n)
{
    return (void *)__asm { lda n
                           sta $10
                           lda n + 1
                           sta $11
                           ldx #$00
                           jsr bios_dispatch
                           lda $1a
                           sta accu
                           lda $1b
                           sta accu + 1 };
}

void bios_free(void * p)
{
    __asm { lda p
            sta $1a
            lda p + 1
            sta $1b
            ldx #$02
            jsr bios_dispatch }
}
```

- `o_NAME.c` (Oscar64 compiles one unit):

```c
#include "../shim.h"
#include "../src/NAME.c"      /* ../srco/mandel.c for the Mandelbrot */
#include "../shim.c"
#include "bios.c"
```

Build (fastest overall: `-O2`, and `-Os` for the size settings table; `-O3` is larger and no faster,
except Fibo by 1%):

```
<tc>/oscar64/bin/oscar64 -tm=atari -n -O2 -rt=hopper_crt.c -i=<tc>/oscar64/include -o=NAME.bin o_NAME.c
```

The image is `NAME.xex`; copy it to `NAME.bin`. `NAME.asm` beside it is the listing: check that the
calls are there (`grep -c 'JSR.*fibo' Fibo.asm` is not 0).

### cc65 (`<scratch>/bench/cc65`)

`hopper.cfg`:

```
SYMBOLS {
    __STACKSIZE__:  type = weak, value = $0800;
    __STACKSTART__: type = weak, value = $E000;
}
MEMORY {
    ZP:   file = "", define = yes, start = $0059, size = $0087;
    MAIN: file = %O, start = $0B00, size = __STACKSTART__ - __STACKSIZE__ - $0B00, fill = no;
}
SEGMENTS {
    ZEROPAGE: load = ZP,   type = zp;
    STARTUP:  load = MAIN, type = ro;
    LOWCODE:  load = MAIN, type = ro,  optional = yes;
    ONCE:     load = MAIN, type = ro,  optional = yes;
    CODE:     load = MAIN, type = ro;
    RODATA:   load = MAIN, type = ro;
    DATA:     load = MAIN, type = rw;
    BSS:      load = MAIN, type = rw, define = yes;
}
FEATURES {
    CONDES: type = constructor, label = __CONSTRUCTOR_TABLE__, count = __CONSTRUCTOR_COUNT__, segment = ONCE;
    CONDES: type = destructor,  label = __DESTRUCTOR_TABLE__,  count = __DESTRUCTOR_COUNT__,  segment = RODATA;
}
```

`bios.s` (fastcall: the last argument and the result in A/X):

```
        .export _bios_char, _bios_alloc, _bios_free
        .code
_bios_char:
        ldx #$24
        jmp ($0022)
_bios_alloc:
        sta $10
        stx $11
        ldx #$00
        jsr dispatch
        lda $1A
        ldx $1B
        rts
_bios_free:
        sta $1A
        stx $1B
        ldx #$02
dispatch:
        jmp ($0022)
```

Build (fastest: `-Oirs -Cl`; `-Cl` static locals is up to 18% faster; for the size settings table
also `-O` and `-O -Cl` in place of `-Oirs -Cl`), with `CC65_HOME=<tc>/cc65`:

```
<tc>/cc65/bin/cl65 -t none --cpu 65c02 -Oirs -Cl -I .. -C hopper.cfg -m NAME.map -o NAME.bin \
  ../w_NAME.c ../shim.c bios.s <tc>/cc65/lib/none.lib
```

### fmandel: the OLED and keyboard built-ins (all three)

`fmandel.c` (the float Mandelbrot on the OLED) also calls cc's built-ins `oledBegin`, `oledClear`,
`oledShow`, `oledPixel`, `kbhit` and `getch`. Give the other compilers plain C versions in the
platform layer, renamed by macro as for `printf`. Add to `shim.h`:

```c
#define oledBegin hop_oledBegin
#define oledClear hop_oledClear
#define oledShow hop_oledShow
#define oledPixel hop_oledPixel
#define kbhit hop_kbhit
#define getch hop_getch
int hop_oledBegin(void);
void hop_oledClear(void);
void hop_oledShow(void);
void hop_oledPixel(int x, int y, int on);
int hop_kbhit(void);
int hop_getch(void);
```

`<scratch>/bench/oled.c` (wrap it into each build beside `shim.c`): a copy of
`Applets/C/Runtime/COled.asm`'s driver. The SSD1306 is at I2C address `0x3C` on port B of the VIA:
`PORTB` is `0xF0`, `DDRB` is `0xF2` (zero page). Port B's output bits stay 0: a line is released
(high) by clearing its `DDRB` bit and driven low by setting it; SDA is bit 1, SCL bit 0.

```c
#define PORTB (*(volatile unsigned char *)0xF0)
#define DDRB  (*(volatile unsigned char *)0xF2)
#define SDA 0x02
#define SCL 0x01
static unsigned char *fb;
static unsigned char acked;
static const unsigned char setup[25] = { 0xAE, 0xD5, 0x80, 0xA8, 0x3F, 0xD3, 0x00, 0x40, 0x8D,
    0x14, 0x20, 0x00, 0xA0, 0xC0, 0xDA, 0x12, 0x81, 0xCF, 0xD9, 0xF1, 0xDB, 0x40, 0xA4, 0xA6, 0xAF };
static const unsigned char window[6] = { 0x21, 0, 127, 0x22, 0, 7 };

static void i2cStart(void) { DDRB &= ~SDA; DDRB &= ~SCL; DDRB |= SDA; DDRB |= SCL; }
static void i2cStop(void)  { DDRB |= SDA; DDRB &= ~SCL; DDRB &= ~SDA; }
static void i2cSend(unsigned char b)
{
    unsigned char i;
    for (i = 0; i < 8; i++) {
        if (b & 0x80) DDRB &= ~SDA; else DDRB |= SDA;
        DDRB &= ~SCL; DDRB |= SCL;
        b <<= 1;
    }
    DDRB &= ~SDA; DDRB &= ~SCL;             /* the ninth clock: the device pulls SDA low */
    acked = PORTB & SDA;                    /* 0 = acknowledged */
    DDRB |= SCL;
}
static void i2cBegin(unsigned char control)
{
    i2cStart(); i2cSend(0x3C * 2);
    if (!acked) i2cSend(control);
}

int oledBegin(void)
{
    unsigned char i;
    fb = (unsigned char *)malloc(1024);     /* the frame buffer, from the BIOS heap */
    if (!fb) return 0;
    oledClear();
    i2cBegin(0x00);
    if (acked) { i2cStop(); return 0; }
    for (i = 0; i < 25; i++) i2cSend(setup[i]);
    i2cStop();
    return 1;
}
void oledClear(void) { unsigned int i; for (i = 0; i < 1024; i++) fb[i] = 0; }
void oledShow(void)
{
    unsigned int i; unsigned char j;
    i2cBegin(0x00); for (j = 0; j < 6; j++) i2cSend(window[j]); i2cStop();
    i2cBegin(0x40); for (i = 0; i < 1024; i++) i2cSend(fb[i]); i2cStop();
}
void oledPixel(int x, int y, int on)
{
    unsigned char *p;
    if (x < 0 || x > 127 || y < 0 || y > 63) return;
    p = fb + (y >> 3) * 128 + x;
    if (on) *p |= 1 << (y & 7); else *p &= ~(1 << (y & 7));
}
```

`kbhit` and `getch` are BIOS calls, beside `bios_char` in each compiler's `bios.s` / `bios.c`:
`kbhit` is SysCall `0x1E` (SerialIsAvailable: C set if a key is waiting, so return 1 for C, else 0)
and `getch` is `0x1C` (SerialWaitForChar: the key in A). Write them as `bios_kbhit` and
`bios_getch` in the same style as `bios_char` (`LDX #id`, `JSR` to the `JMP (0x22)`, then the
result from C or A in each compiler's return register), and in `oled.c`:
`int kbhit(void) { return bios_kbhit(); }`, `int getch(void) { return bios_getch(); }`.

The I2C timing need not match COled's: the emulated SSD1306 (`tests/Hopper6502.Bios.Tests/Ssd1306.cs`)
follows the lines, not the clock rate. The OLED work is about 1% of the run.

## 4. Run and time them

cc's own figures come from `tests/Hopper6502.Bios.Tests/RegularBenchmarkTests.cs`. It compiles each
C sample with cc on the board (`RunC`), runs it as `/c/name`, checks the output and logs
`bytes, cycles`. Run it with `--logger "console;verbosity=detailed"` to see the figures.

For the others, add this test **temporarily** as `tests/Hopper6502.Bios.Tests/ZzOtherCompilers.cs`
(never commit it). It writes each binary to the card as `PROG`, boots, types `PROG`, and times it
exactly like `RegularBenchmarkTests.Time`:

```csharp
namespace Hopper6502.Bios.Tests;

public class ZzOtherCompilers
{
    [Fact]
    public void External()
    {
        string dir = Environment.GetEnvironmentVariable("ZZBIN")!;
        string output = Environment.GetEnvironmentVariable("ZZOUT")!;
        foreach (string file in Directory.GetFiles(dir, "*.bin"))
        {
            byte[] image = File.ReadAllBytes(file);
            var m = new BiosMachine(boot: false);
            m.Disk.Write("PROG", image, true);
            m.Boot();
            m.Mark();
            m.Type("PROG\r");
            m.WaitFor("\n", 50_000_000);
            long start = m.LastMatchCycle;
            string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
            long cycles = m.LastMatchCycle - start;
            string tag = Path.GetFileNameWithoutExtension(file);
            File.WriteAllText(Path.Combine(output, tag + ".txt"), text);
            File.AppendAllText(Path.Combine(output, "results.tsv"), $"{tag}\t{image.Length}\t{cycles}\n");
        }
    }
}
```

**fmandel** needs the OLED attached and the program on the card *before* boot (written after
boot, the shell says "file not found"). Time it in its own temporary test:
`var oled = new Ssd1306(); var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/fmandel.c"), oled, d => d.Write("PROG", image, true));`
then `m.Type("/PROG\r")` and time from the first `\n` to the next `$ ` as above. It prints
nothing; check `oled.Picture(0, 128, 8)` equals cc's (cc's own run is
`RegularBenchmarkTests.FloatMandelbrotC`, which checks every pixel against .NET's floats).

Name the binaries `<compiler>-<benchmark>-<options>.bin` in one folder, then:

```
ZZBIN=<scratch>/bin ZZOUT=<scratch>/out dotnet test tests/Hopper6502.Bios.Tests --filter "FullyQualifiedName~ZzOtherCompilers"
```

**Check correctness:** every `<tag>.txt` must equal what cc's build prints. These are the strings
`RegularBenchmarkTests` asserts: `"10 iterations\n\n1899 primes\n"`, `MandelbrotPicture()`,
`"Starting:\n" + CruncherNumbers() + "\x07\nFinished.\n"` and `"Fibo (16) = 987\n"`. A wrong
answer means the platform layer is wrong (the zero-page copy, BSS, a BIOS stub), not the compiler.

**Check no work was removed:** if a figure looks too good, read the code. Oscar64's listing
(`NAME.asm`) and `llvm-objdump` show whether the calls and loops are still there.

Bytes are the whole loaded file. The other three each carry 0.6K to 1.3K of the platform layer:
its `printf` links a 32-bit divide for `%ld` even where nothing prints a `long`.

## 5. Update the results

1. **`Benchmarks/README.md`, "Other C compilers":** the table (cycles, seconds at 16 MHz =
   cycles / 16,000,000, bytes, "Against cc" = their cycles / cc's cycles), the main commit
   measured, the versions and options table, the per-compiler notes and "What they do that cc does
   not". State current truth; no history.
2. **`Docs/Infographics/C_Compilers_Shootout.html`:**
   - each panel's rows, fastest first;
   - each bar: `width = cycles / the slowest's cycles × 560 px`, within its benchmark;
   - "Against cc": green where cc is faster, red where it is slower;
   - the header chips ("cc fastest in N of 5", "smallest in N of 5");
   - "The score", "Why the winners win" and the contestants table.

   Then render the PNG. In a container, use Playwright's Chromium (pre-installed): viewport
   1920 × 1358, `deviceScaleFactor` 2, a screenshot of the `file://` page saved over
   `C_Compilers_Shootout.png` (3840 × 2716). On Windows, follow the steps in the HTML's opening
   comment. Look at the PNG before committing.
3. **The board page** already lists the sheet ("C compilers" under Benchmarks,
   `src/Hopper6502.Board.Browser/BoardView.cs`); a new sheet needs a line there and in
   `Docs/Infographics/README.md`.
4. **Tell the video sessions.** The sheet is used in the CC showcase video (Video 3). Tell the
   coordinating (steward) session when the figures change, so the video can refresh.

## Pitfalls already hit

- **Optimisers remove work.** llvm-mos turns NRL's loop into 500500 and moves side-effect-free calls
  out of loops (the old Fibo(10) five times ran once). Oscar64 evaluates pure recursion at compile
  time. Use the same-work sources above and check the code.
- **llvm-mos's tail calls.** It turns `fibo`'s last call into a loop: 1596 `JSR`s, not 3193. That's
  legitimate code generation (cc does it too now), not removed work.
- **llvm-mos zero page.** Without `-lcopy-zp-data`, the Mandelbrot prints spaces.
- **`malloc`/`free` clash** with llvm-mos's libc: hence the `hop_` macros.
- **The BIOS heap starts after the file:** BSS in the file (llvm-mos `FULL`, cc65 `BSS` as `rw`), or
  the sieve's flags overwrite variables.
- **Oscar64's `main`** must be declared `void main(void)` in the runtime copy to match the samples.
- **The clock**: the tests count cycles at 14.7456 MHz (`HopperSbcV2.FastClockHz`); they are the same at 16 MHz
  within 0.05%. Seconds are cycles at 16 MHz, the web emulator's speed of record (`BoardRelease.ClockHz`).
- **One change at a time:** several cc PRs at once fight over cc2's room below `Tree.treePage`. The
  steward session coordinates cc work; ask it before starting cc sessions.

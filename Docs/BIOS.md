# BIOS Design

The BIOS in `BIOS/` is written in Hopper Assembly for the 65C02S instruction set
(`CPU_65C02S`: the 65C02 plus the bit instructions `RMB`/`SMB`/`BBR`/`BBS`, but not the
WDC-only `WAI`/`STP`), so it needs a WDC W65C02S or a Rockwell R65C02.
It assembles with this repository's assembler (`Assembler.Assemble("BIOS/BIOS.asm")`)
into an **8K ROM at `0xE000`** (`ROM_8K`): about 6750 bytes of code and data, about 1440 bytes
free below the vectors (a test fails if it stops fitting). It works with all three CPLD images (32K, 48K and 56K of RAM);
56K gives the most room.

It provides everything in [API.md](API.md) (every call, including the C-style file calls
and IEEE floats), the shell in [Shell.md](Shell.md) and the file system in
[FileSystem.md](FileSystem.md).

## Source

| File | Unit | Contents |
|------|------|----------|
| `BIOS.asm` | program `BIOS` | Reset (`Hopper()`), `IRQ()`, `NMI()`, RAM probe |
| `../Interface/*.asm` | `ZP`, `Address`, `Limits`, `BIOSInterface` | The binary contract shared with applets |
| `ZeroPage.asm` | `Slots` | The BIOS's own zero page slots, `Flag` bits, `ErrorID` |
| `MemoryMap.asm` | `Buffers` | File system buffers and the filename buffer |
| `SysCalls.asm` | `SysCalls` | Call table and `SystemCallDispatcher` |
| `Serial.asm` | `Serial` | ACIA, receive ISR, XON/XOFF |
| `Print.asm` | `Print` | Console output |
| `Time.asm` | `Time` | VIA timer 1, millisecond counter, delay |
| `Long.asm` | `Long` | 32-bit integer maths |
| `Float.asm` | `Float` | IEEE 754 single precision |
| `GPIO.asm` | `GPIO` | Pin calls |
| `Heap.asm` | `Heap` | Memory allocator |
| `EEPROM.asm` | `EEPROM` | I2C bit-banging and the 24AA512 |
| `File.asm` | `File` | File system |
| `CFile.asm` | `CFile` | `fopen` and friends |
| `Args.asm` | `Args` | Command-line arguments |
| `Shell.asm`, `Hex.asm`, `Messages.asm` | `Shell`, `Hex`, `Messages` | The shell, HEX upload, texts |

Build symbols set in `BIOS.asm`: `CPU_65C02S`, `ROM_8K`, `HOPPER_BIOS` (the reset code seeds
the dispatch vector), `HASEEPROM`, `CFILES`, `HASFLOAT`. Removing `HASFLOAT` saves about
1100 bytes; the float IDs then return `InvalidSystemCall`. The assembler's board symbols
`CPU_8MHZ` (or `CPU_1MHZ`/`CPU_2MHZ`/`CPU_4MHZ`) set the timer period.

## Start-up

The reset code runs `CLD`, sets the stack and points `ZP.BIOSDISPATCH` at the dispatcher.
`Hopper()` then, with interrupts still disabled:

1. clears `FLAGS`, `LastError` and the command line, releases the I2C lines;
2. resets the ACIA (57600 baud, 8-N-1, receive interrupt) and the receive buffer;
3. starts VIA timer 1 in free-run mode (8000 cycles = 1 ms at 8 MHz) and clears the ticks;
4. probes RAM (`0xC000`, then `0x8000`) to find the top: `0xE000`, `0xC000` or `0x8000`;
5. makes the heap (`0x0B00` to the top of RAM);
6. looks for the EEPROM and reads its FAT;

and only then enables interrupts (`CLI`) and starts the shell. `EXIT` returns from the
shell; the BIOS then disables interrupts and stops (`STP`).

## System calls

`SystemCallDispatcher` checks the ID (`0x00`-`0x37`; anything else returns C clear and
`InvalidSystemCall`), saves Y, doubles the ID and calls the handler through a table of
addresses (`JMP [handlers, X]`). Afterwards it restores Y and does `TAX`, so for every call:

- **Y** is preserved;
- **X** is destroyed;
- **N and Z** reflect A (this is how `PinRead` returns Z set for a low pin);
- **C** is the handler's result.

## Interrupts

`IRQ()` saves A and X. If VIA timer 1 has fired it clears the flag (reading `T1CL`) and
increments the 32-bit `TICK0`-`TICK3`. Then it services the ACIA. `NMI()` sets the break
flag. Both handlers change `FLAGS` only with `TSB`, and the main line changes the shared
bits only with `TSB`/`TRB`; these read-modify-write instructions cannot be interrupted
half way, so no flag update is ever lost.

## Serial console

Received bytes go into a 256-byte ring buffer at `0x0500`. The ISR writes (index `0x06`)
and the main line reads (index `0x07`); each index has one writer. A full buffer (255
bytes) drops the new byte. Ctrl-C does not enter the buffer: it sets the break flag.

Flow control: when 240 bytes are waiting the ISR sends XOFF (once; `Flag.XOff` records
it). `SerialWaitForChar` sends XON when fewer than 64 are waiting. It tests the flag, the
count, clears the flag and sends XON with interrupts disabled, so an XOFF from the ISR can
never be overtaken by a stale XON. Received XON/XOFF characters are passed to programs
as ordinary keys (the editor uses Ctrl-Q and Ctrl-S).

Transmit polls the ACIA. The main line tests "transmitter empty" and writes the byte
with interrupts disabled (for a few cycles), and the ISR waits for "transmitter empty"
before sending XOFF, so the two never write over each other.

## Time

`TimeMillis` copies the four tick bytes with interrupts disabled, so a carry between
bytes can never give a torn value. `TimeDelay` waits until `now - start >= delay` in
unsigned 32-bit arithmetic, which stays correct when the counter wraps after 49.7 days.
`TimeSeconds` divides by 1000.

## Heap

First-fit allocator over `HEAPSTART` (a page boundary) to the top of RAM. Each block starts
with a 2-byte size (header included, a multiple of 8). Free blocks also hold a pointer
to the next free block; the free list is kept in address order. An allocation is cut
from the **start** of the first block that is big enough, and the memory is cleared to
zero. Freeing merges a block with free neighbours on both sides.

Failures return instead of hanging: a request that cannot be met (or whose size with
the header passes 16 bits) gives C clear, `IDX = 0` and `OutOfMemory`. `MemFree` checks
that the pointer is a block of this heap that is not already free (alignment, range,
size, and overlap with the free list) and otherwise returns `HeapCorrupt`;
`MemFree(0)` does nothing.

Because allocations come from the start of free space, a request of `n * 256 - 2` bytes
from an empty heap returns a pointer whose header sits on a page boundary (`IDX` low byte
= 2). The VM applet relies on this.

The shell re-creates the heap (and closes any open file) after every command, so nothing
a program leaves behind, or a load that fails part way, survives into the next command.

## EEPROM

`EEPROM.asm` bit-bangs I2C on VIA port B (PB0 = SCL, PB1 = SDA): a line is driven low by
making its pin an output (the output bit stays 0) and released by making it an input, so
the pull-up resistors do the high level. Every transfer polls the chip for an ACK first,
which waits out a write cycle; transfers check the ACK of every byte written. Port B's
output bits 0 and 1 stay 0: `PinWrite` on pins 8-15 never sets them. See
[FileSystem.md](FileSystem.md) for the format and the write order.

## Shell

The line editor stores the command line in `LineBuffer` already split into words: a
space is stored as a single null, leading and repeated spaces are dropped, and
`ZP.ArgLength` records how many bytes are in use. Backspace clears the byte it removes.
`ArgCount` and `ArgGet` never look past `ArgLength`, so text from an earlier, longer line
cannot appear as an argument.

`NAME` runs `NAME.COM` if it is an executable that does not end in `.BIN`; otherwise if
`NAME.BIN` exists (or `NAME` is a `.BIN` file) the shell inserts `VM` in front of the
command line and runs `VM.COM`. Programs are loaded at `0x0B00` only if they fit below the
top of RAM; the heap then starts on the next page.

`HEX` checks every record: hex digits, record length (at most 128 bytes, the size of
`HexBuffer`), checksum, and that data records continue exactly where the previous one ended,
starting at `0x0B00`. A bad record abandons the file, prints `BAD HEX` and discards the
rest of the upload (until the line is quiet for 250 ms). The data goes straight to the
file system through `FileAppendStream`, so the 255-byte receive buffer and XON/XOFF
carry the upload through EEPROM write cycles at full line speed.

## Floats

IEEE 754 single precision with round to nearest, ties to even, NaN and infinities.
Denormal inputs count as zero and results below the smallest normal number become zero
(flush to zero). `FloatToLong` truncates toward zero and fails with `NumericOverflow` for
NaN, infinities and values outside -2147483648 to 2147483647.

## Zero page

The BIOS owns `0x00`-`0x58`; applets use `0x59`-`0xEB`. The layout applets compile against
is unchanged; see [MemoryMap.md](MemoryMap.md#zero-page) for the BIOS's own slots.

## Compared with the previous BIOS

This BIOS is a clean-room rewrite from the documentation. Binary interface (call IDs,
registers, zero page, buffers, load address, error codes, shell commands) is the same.
It differs in these ways:

| Area | This BIOS |
|------|-----------|
| CPU / ROM | One image for the W65C02S or R65C02, 8K at `0xE000`, with EEPROM, C files and floats |
| Registers | Every call preserves Y; `MemAllocate`/`MemFree` preserve `IDY` (CC needs this), `MemFree` preserves `IDX`; Long calls never change `TOP` |
| Interrupts | Shared `FLAGS` bits changed only with `TSB`/`TRB`; interrupts enabled only after start-up |
| Serial | Full ring buffer checked; XON/XOFF cannot be lost; transmit cannot collide with the ISR's XOFF |
| Time | Ticks read atomically; `TimeDelay` correct across the counter wrap |
| GPIO | Pins above 15 are refused with `NumericOverflow` |
| Heap | Fails with `OutOfMemory` instead of hanging; size overflow detected; `MemFree(0)` safe; bad and double frees detected; memory cleared |
| Files | FAT format ([FileSystem.md](FileSystem.md)); case-insensitive names; 0-byte files; 32767-byte limit enforced; disk full and failed saves leave the EEPROM unchanged; ACK polling and NACK checks |
| `NextStream` | At the end of a file leaves `TransferLength` unchanged (readers compare their position with it) |
| Long | Signed comparisons correct for all operands; `LongGT`/`LongGE` no longer swap operands; C set on return |
| Shell | Backspace clears the line buffer; HEX records checked (length, checksum, digits, contiguous addresses) |

## Tests

`tests/Hopper6502.Bios.Tests` assembles the BIOS, boots it in the emulator (`HopperSbc`,
56K RAM, the EEPROM's 5 ms write cycle emulated) and drives the serial console. It covers
every shell command, HEX uploads (including bad records, Ctrl-C and flow control at ten
times the line speed), every applet in `Applets/` run end to end (EDIT edits and saves,
VASM assembles the VM samples and the VM runs them by name, CC compiles `Tools/Type.c` and
samples from `C/Samples` and the results run, dot and NRL run), the file system's limits and failures, and every system call through the test
applet `Applets/SysCallTest/SysTest.asm` (Long maths edge cases, heap
stress, timer accuracy in emulated cycles, floats against .NET, Ctrl-C and NMI).
`BiosDisk` in the tests reads and writes the file system format directly.

## Speed

`BenchmarkTests` measures emulated CPU cycles (8 MHz, exact and repeatable) from a
command's Enter to the next prompt, and fails if a figure grows by more than 10%.
"Before" is the first working BIOS; "after" is this one, with: the EEPROM bit loops unrolled
and driving SCL with `DEC`/`STX` on DDRB instead of `LDA #`/`TRB`/`TSB` (SCL still high for
at least 875 ns and low for at least 1.5 us at 8 MHz, checked by `I2cTimingTests`), the byte read inlined into the sector loop; allocated memory cleared a page at a time;
a fast path in the 32-bit division for divisors below 256 (decimal printing, most C
divisions); LongAdd / LongSub unrolled (the VM adds in its inner loops); and the 65C02S bit
instructions for the flag bits, the ACIA status tests and the I2C lines (see
[Research/65C02S.md](Research/65C02S.md)). The current assembler's optimiser also contributes.

| Work | Before | After | Change |
|------|-------:|------:|-------:|
| `DIR` (9 files) | 411,565 | 242,596 | -41% |
| Load `CC.COM` (24.9 KB) | 10,003,972 | 6,191,035 | -38% |
| Save 32 sectors (`SYSTEST FILL`) | 8,317,059 | 6,480,539 | -22% |
| `CC HELLO` (compile `hello.c`) | 11,640,865 | 7,291,180 | -37% |
| Run the compiled `HELLO` | 383,710 | 252,731 | -34% |
| `VASM HELLO` | 4,481,866 | 2,864,933 | -36% |
| `HELLO.BIN` through `VM.COM` | 2,113,994 | 1,386,275 | -34% |
| `SYSTEST MATH` (Long maths) | 2,244,161 | 1,547,896 | -31% |
| `SYSTEST HEAP` (heap stress) | 122,249,725 | 96,045,513 | -21% |
| `EDIT`: open a 1.6 KB file | 8,108,061 | 5,962,309 | -26% |
| `EDIT`: `^K D` save and exit | 2,896,530 | 2,924,160 | +1% |
| `HEX` upload of SYSTEST | 18,104,946 | 16,337,786 | -10% |

`tests/Hopper6502.Integration.Tests` `BenchmarkTests` runs the same session on the original
BIOS (`tests/TestData/Kernel/BIOS.asm`) and this one (cycles from typing the command to the
next prompt; HEX and RECEIVE are mostly paced by the 57600-baud line):

| Step | Original BIOS | This BIOS |
|------|--------------:|----------:|
| Boot to prompt | 269,132 | 71,699 |
| `FORMAT` | 430,456 | 388,329 |
| `DIR` | 487,136 | 211,019 |
| `MEM` | 266,184 | 85,292 |
| `HEX VASM` (5290 B) | 21,982,696 | 21,616,346 |
| `HEX CC` (23106 B) | 91,599,608 | 91,240,376 |
| `RECEIVE NOEL.VMA` | 9,719,379 | 8,810,042 |
| `VASM NOEL` | 7,516,388 | 4,115,305 |
| `VM NOEL` | 7,830,703 | 6,192,339 |
| `CC HELLO` | 13,658,532 | 7,245,949 |
| `HELLO` | 805,602 | 259,040 |

Where applets spend their cycles (a per-method count over a whole run): `VASM NOEL` spends
84% and `CC FIBO` 95% inside the BIOS, nearly all of it reading the program itself from the
EEPROM, so faster sector reads are what speed them up. `VM NOEL` spends 60% in the VM's
interpreter (`Runtime.Execute`), whose threaded opcode handlers are already close to
minimal; the largest applet-side candidates (VASM's `OpCodes.FindOpCode`, 5% of a run; the
VM's comparison and system-call handlers, 1-2% each) would each save under 3%, so the
applets are unchanged.

Most work is dominated by loading programs and files: an EEPROM sector read now costs
about 62,000 cycles (7.8 ms). Saving is bound by the chip's 5 ms write cycle per 128-byte
page, and a HEX upload by the line speed (the characters alone take 15.3 million cycles at
57600 baud).

## Open issues

- Not yet run on real hardware: I2C timing, the RAM probe and ACIA transmit pacing have only
  been exercised in the emulator (where the ACIA transmits instantly).

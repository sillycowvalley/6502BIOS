# BIOS Design

The BIOS in `BIOS/` is written in Hopper Assembly for the 65C02S instruction set
(`CPU_65C02S`: the 65C02 plus the bit instructions `RMB`/`SMB`/`BBR`/`BBS`, but not the
WDC-only `WAI`/`STP`), so it needs a WDC W65C02S or a Rockwell R65C02.
It assembles with this repository's assembler (`Assembler.Assemble("BIOS/BIOS.asm")`)
into an **8K ROM at `0xE000`** (`ROM_8K`) for either board; a test fails if it stops fitting.

| Board | Symbols | Disk | Console | Image | Free below the vectors |
|-------|---------|------|---------|------:|------:|
| **v1** (today's board) | `CPU_8MHZ`, `W65C22_VIA`, `ACIA_6850` | 24AA512 EEPROM (I2C) | 6850 ACIA, 57600 baud, XON/XOFF | 6,744 bytes | 1,442 bytes |
| **v2** ([NextBoard.md](Research/NextBoard.md)) | `CPU_14MHZ` (or `CPU_8MHZ` at bring-up), `W65C22_VIA`, `UART_16C550` | CompactFlash | TL16C550C, 115200 baud, RTS/CTS | 7,568 bytes | 618 bytes |
| **v3** ([Board3V3.md](Research/Board3V3.md)) | `CPU_6MHZ`, `W65C22_VIA`, `USB_FT245`, `HOPPER_V3` | The flash (HF3) | FT245R USB FIFO | 16K: fixed 6,203 bytes + bank 2,605 | 1,983 bytes |

`AssemblerOptions.HopperSbcDefinesFor(board, clock)` gives each board's symbols. One source
tree serves both: `UART_16C550` makes `BIOS.asm` define `CFDISK` and pick the v2 units; the
shared code is the same for both, and every system call ID is the same, so applets run unchanged
on both boards. The v1 image is byte for byte the image of the BIOS before v2 existed.
On v1 the BIOS works with all three CPLD images (32K, 48K and 56K of RAM); 56K gives the most room.

It provides everything in [API.md](API.md) (every call, including the C-style file calls
and IEEE floats), the shell in [Shell.md](Shell.md) and the file system in
[FileSystem.md](FileSystem.md).

## Source

| File | Unit | Contents |
|------|------|----------|
| `BIOS.asm` | program `BIOS` | Reset (`Hopper()`), `IRQ()`, `NMI()`, RAM probe; v2: the ROM copy |
| `../Interface/*.asm` | `ZP`, `Address`, `Limits`, `BIOSInterface` | The binary contract shared with applets |
| `ZeroPage.asm` | `Slots` | The BIOS's own zero page slots, `Flag` bits, `ErrorID` |
| `MemoryMap.asm` | `Buffers` | File system buffers and the filename buffer |
| `SysCalls.asm` | `SysCalls` | Call table and `SystemCallDispatcher` |
| `Serial.asm` | `Serial` | Receive ISR and ring buffer; v1: ACIA and XON/XOFF; v2: 16550 and RTS/CTS |
| `Print.asm` | `Print` | Console output |
| `Time.asm` | `Time` | VIA timer 1, millisecond counter, delay |
| `Long.asm` | `Long` | 32-bit integer maths |
| `Float.asm` | `Float` | IEEE 754 single precision |
| `GPIO.asm` | `GPIO` | Pin calls |
| `Heap.asm` | `Heap` | Memory allocator |
| `EEPROM.asm` | `EEPROM` | v1: I2C bit-banging and the 24AA512 |
| `CompactFlash.asm` | `CompactFlash` | v2: the CF card in 8-bit True IDE mode |
| `Flash.asm` | `Flash` | v3: the SST39VF040 (erase, write, read through the window), `FLASH` |
| `File.asm` | `File` | File system: shared name handling, then the v3 doors into the bank, the v2 (`CFDISK`) half and the v1 (EEPROM) half |
| `Disk.asm` | `Disk` (banked) | v3: the HF3 file system |
| `Xmodem.asm` | `Xmodem` (banked) | v3: `RX` and `TX` |
| `CFile.asm` | `CFile` | `fopen` and friends |
| `Args.asm` | `Args` | Command-line arguments |
| `Shell.asm`, `Hex.asm`, `Messages.asm` | `Shell`, `Hex`, `Messages` | The shell, HEX upload, texts |

Build symbols set in `BIOS.asm`: `CPU_65C02S`, `ROM_8K`, `HOPPER_BIOS` (the reset code seeds
the dispatch vector), and `CFDISK` on v2 and v3 (v3 has no card: there `CFDISK` means the
v2-style board, and `HOPPER_V3` picks the flash file system). Every feature is always built in: there are no optional
parts to switch off. The assembler's board symbols `CPU_14MHZ` or `CPU_8MHZ` (or
`CPU_1MHZ`/`CPU_2MHZ`/`CPU_4MHZ`) set the timer period. The assembler has no `#elif`, so such
choices are written as nested `#if` / `#else`.

## Start-up

The reset code runs `CLD`, sets the stack and points `ZP.BIOSDISPATCH` at the dispatcher.
`Hopper()` then, with interrupts still disabled:

0. v2 only: copies the ROM (`0xE000`-`0xFFFF`) onto the RAM underneath (reads come from the ROM,
   writes go to the RAM) and drives VIA PB7 high: the ROM is switched off, the identical RAM copy
   carries on and the board makes it read-only (about 19 ms at 14 MHz, 25 ms at 8 MHz);
1. clears `FLAGS`, `LastError` and the command line, releases the I2C lines (v2: PB7 stays high);
2. resets the serial port and the receive buffer: v1 the ACIA (57600 baud, 8-N-1, receive
   interrupt); v2 the 16550 (divisor 1 = 115200 baud, 8-N-1, FIFOs, automatic RTS/CTS,
   receive interrupt); v3 the FT245R's receive interrupt;
3. starts VIA timer 1 in free-run mode (1 ms: 8000 cycles at 8 MHz, 14000 at 14 MHz, 6000 at 6 MHz on v3) and clears the ticks;
4. probes RAM (`0xC000`, then `0x8000`) to find the top: `0xE000`, `0xC000` or `0x8000` (always `0xE000` on v2);
5. makes the heap (`0x0B00` to the top of RAM);
6. v1: looks for the EEPROM and reads its FAT; v2: looks for the card (the board has no card
   detect: with no card the status reads `0xFF`, or the device register does not keep `0xE0`),
   sets it to 8-bit transfers (SET FEATURES `0x01`) and reads the header; v3: copies its bank
   (flash `0x0C000`-`0x0DFFF`) into RAM page 9 and reads the newest metadata slot;

and only then enables interrupts (`CLI`) and starts the shell. `EXIT` returns from the
shell; the BIOS then disables interrupts and stops (`STP`).

## System calls

`SystemCallDispatcher` checks the ID (`0x00`-`0x37` on v1, `0x00`-`0x39` on v2; anything else
returns C clear and `InvalidSystemCall`), saves Y, doubles the ID and calls the handler through a table of
addresses (`JMP [handlers, X]`). Afterwards it restores Y and does `TAX`, so for every call:

- **Y** is preserved;
- **X** is destroyed;
- **N and Z** reflect A (this is how `PinRead` returns Z set for a low pin);
- **C** is the handler's result.

## Interrupts

`IRQ()` saves A and X. If VIA timer 1 has fired it clears the flag (reading `T1CL`) and
increments the 32-bit `TICK0`-`TICK3`. Then it services the serial port (ACIA or 16550). On v2
the board ORs the VIA's and the UART's interrupts onto IRQ. `NMI()` sets the break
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

**v2 (16550, RTS/CTS).** The ISR takes every byte the UART's 16-byte FIFO holds. At 240
waiting bytes it pauses instead of sending XOFF: it turns the receive interrupt off and sets
`Flag.XOff`, and while that flag is set it leaves bytes in the FIFO, so the FIFO fills and the
UART's automatic flow control lowers RTS; the terminal stops sending and nothing is lost.
`SerialWaitForChar` turns the receive interrupt back on when fewer than 64 bytes are waiting
(with interrupts disabled, as on v1); the ISR then empties the FIFO and the UART raises RTS.
No XON/XOFF characters are sent. Transmit polls "transmit holding register empty"; with
automatic CTS the UART waits for the terminal by itself.

**v3 (FT245R USB FIFO).** The same, with the FIFO in place of the UART: the ISR takes every
byte while status bit 7 says one is waiting; at 240 waiting bytes it turns the receive interrupt
off (`FIFOSTATUS` bit 0) and bytes wait in the chip, whose full buffer makes USB hold the PC off.
`SerialWaitForChar` turns it on again. Transmit polls status bit 6 (room to send). While XMODEM
runs (`Flag.Raw`) the ISR keeps Ctrl-C as data.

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

## EEPROM (v1)

`EEPROM.asm` bit-bangs I2C on VIA port B (PB0 = SCL, PB1 = SDA): a line is driven low by
making its pin an output (the output bit stays 0) and released by making it an input, so
the pull-up resistors do the high level. Every transfer polls the chip for an ACK first,
which waits out a write cycle; transfers check the ACK of every byte written. Port B's
output bits 0 and 1 stay 0: `PinWrite` on pins 8-15 never sets them. See
[FileSystem.md](FileSystem.md) for the format and the write order.

## CompactFlash (v2)

`CompactFlash.asm` drives the card in 8-bit True IDE mode on ZP `0xE0`-`0xE7` (`/CS0` only),
one sector per command, 16-bit LBA (`LBA2` = 0, device `0xE0`). Every command waits for BSY to
clear (a poll count of about 2 s at 14 MHz, as interrupts may be off at boot) and checks ERR and
DRQ; a failure is `EEPROMError` (`DISK ERROR`). Reading a sector costs about 21 cycles a byte at
14 MHz with the board's 7 wait states per CF access. The file system above it keeps one
512-byte `SectorBuffer` (`0x0800`) as a write-back cache for table, directory and header sectors
and moves data through `FileDataBuffer` 256 bytes at a time ([FileSystem.md](FileSystem.md)).

## The bank (v3)

The v3 BIOS is 16K in the flash. Its fixed 8K (`0xE000`, copied to RAM page 7 at reset) holds
everything but the file system and XMODEM; those are banked units (`unit Disk bank`,
`unit Xmodem bank`, [Assembler.md](Assembler.md#banked-units)), assembled for `0xC000` and copied
at reset from flash `0x0C000` into RAM page 9.

- A file call reaches the bank through a door in `File.asm`: the door reads what must be read
  with the caller's window (the name at `STR`, AppendStream's bytes), then `bank()` saves
  `ZP.BANK`, sets it to 9, jumps through `Disk.Entries`, and puts the caller's bank back with A
  and the flags as the bank returned them.
- Banked code calls the fixed BIOS freely (printing, the serial port, the flash). The flash
  routines switch the window to a flash page for each byte and back, reading their source or
  writing their destination through a window they are given (`fromBank`, `toBank`), so FileLoad
  can load into `0xC000`-`0xDFFF`.
- The metadata of the file system sits in RAM page 9 above the bank's code (`0xD6F0`-`0xDF8F`).
  The bank's code must end below it; the assembler's `reserve` makes a larger bank an error.
  Today the bank is about 2.6K, the fixed part about 6.2K.

## Shell

The line editor stores the command line in `LineBuffer` already split into words: a
space is stored as a single null, leading and repeated spaces are dropped, and
`ZP.ArgLength` records how many bytes are in use. Backspace clears the byte it removes.
`ArgCount` and `ArgGet` never look past `ArgLength`, so text from an earlier, longer line
cannot appear as an argument.

`NAME` runs `NAME.COM` if it is an executable that does not end in `.BIN`; otherwise if
`NAME.BIN` exists (or `NAME` is a `.BIN` file) the shell inserts `VM` in front of the
command line and runs `VM.COM`. Programs are loaded at `0x0B00` only if they fit below the
top of RAM; the heap then starts on the next page. On v2 the shell loads a program with one
`FileLoad` (straight from the card, the size checked before anything is loaded).

`HEX` checks every record: hex digits, record length (at most 128 bytes, the size of
`HexBuffer`), checksum, and that data records continue exactly where the previous one ended,
starting at `0x0B00`. A bad record abandons the file, prints `BAD HEX` and discards the
rest of the upload (until the line is quiet for 250 ms). The data goes straight to the
file system through `FileAppendStream`, so the 255-byte receive buffer and XON/XOFF (v2:
RTS/CTS) carry the upload through EEPROM (card) writes at full line speed.

## Floats

IEEE 754 single precision with round to nearest, ties to even, NaN and infinities.
Denormal inputs count as zero and results below the smallest normal number become zero
(flush to zero). `FloatToLong` truncates toward zero and fails with `NumericOverflow` for
NaN, infinities and values outside -2147483648 to 2147483647.

## Zero page

The BIOS owns `0x00`-`0x58`; applets use `0x59`-`0xDF` (on v1 also `0xE0`-`0xEB`, which is the
CompactFlash and the UART on v2). The layout applets compile against is the same on both boards; see [MemoryMap.md](MemoryMap.md#zero-page) for the BIOS's own slots.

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

`tests/Hopper6502.Bios.Tests/V2` runs the BIOS built for v2 on the emulated v2 board
(`HopperSbcV2`, 14 MHz with its wait states, a 32 MB card): boot (also at 8 MHz, without a card,
unformatted), the RAM copy's write protection, every shell command, FORMAT, HEX uploads
(including CC, larger than 32 KB, and the RTS/CTS pause with nothing lost), the file system's
limits and failures (disk full, 256 files, half-sector saves, a save cut off by a power failure
and an abandoned upload freed at the next call, a card that stays busy), every applet as on v1,
`SYSTEST` with exact output compared with v1 (Long maths, floats, arguments), FileLoad and
FileSize, and the timer (1 s = 14,000,000 cycles). `CfDisk` reads and writes the CompactFlash
format directly; `BoardConsole` drives either board's console.

`tests/Hopper6502.Bios.Tests/V3` runs the BIOS built for v3 (`HOPPER_V3`) on `HopperSbcV3`: its
fixed part fits 8K and its bank fits below the file system's metadata; it boots with the bank
register at 6 and the FIFO's interrupt on, runs the shell and SYSTEST, and FlashErase and FlashWrite
erase, program, cross a flash page and report `FlashError`; `FLASH` writes HEX records to the
flash, fills gaps with `0xFF`, refuses records outside `0xC000`-`0xFFFF` and puts in a BIOS that
boots after reset. The HF3 file system is tested through the shell (limits, a full disk, a
broken newest slot, a save cut off by reset, wear spread) and `RX` / `TX` with the IDE's XMODEM
sender and receiver. Other tests check that the v2 build keeps divisor 1, has no flash code and
has no `FLASH` command.

The v3 build differs from v2 under `HOPPER_V3` and `USB_FT245`: the FIFO's serial driver, the bank
register set to 6 at reset, `Flash.asm` (system calls `0x3A`, `0x3B`), the HF3 file system and
XMODEM in the bank ([The bank](#the-bank-v3)), and the shell's `FLASH`, `RX` and `TX`
([Shell.md](Shell.md#flash-v3)).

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
| `HEX` upload of SYSTEST (4014 bytes) | 18,104,946 | 16,337,786 | -10% |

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

### v2 board

`V2/BenchmarkTestsV2` runs the same work on the v2 board at 14 MHz (cycles include the board's
wait states, per bus cycle as GAL 2 counts them: CF 7, UART 3, VIA 2). Time is what matters across boards: v1 at 8 MHz against v2 at
14 MHz.

| Work | v1 cycles | v1 time | v2 cycles | v2 time | Faster |
|------|----------:|--------:|----------:|--------:|-------:|
| `DIR` (9 files) | 242,596 | 30.3 ms | 457,498 | 32.7 ms | 0.9x |
| Load `CC.COM` (24.9 KB) | 6,191,035 | 773.9 ms | 580,854 | 41.5 ms | 18.7x |
| Save 32 x 256 bytes (`SYSTEST FILL`) | 6,610,366 | 826.3 ms | 1,754,225 | 125.3 ms | 6.6x |
| `CC HELLO` (compile `hello.c`) | 7,291,180 | 911.4 ms | 1,313,006 | 93.8 ms | 9.7x |
| Run the compiled `HELLO` | 252,731 | 31.6 ms | 46,819 | 3.3 ms | 9.4x |
| `VASM HELLO` | 2,864,933 | 358.1 ms | 1,031,504 | 73.7 ms | 4.9x |
| `HELLO.BIN` through `VM.COM` | 1,386,275 | 173.3 ms | 185,005 | 13.2 ms | 13.1x |
| `SYSTEST MATH` (Long maths) | 1,677,008 | 209.6 ms | 1,414,561 | 101.0 ms | 2.1x |
| `SYSTEST HEAP` (heap stress) | 96,045,513 | 12,006 ms | 94,798,802 | 6,771 ms | 1.8x |
| `EDIT`: open a 1.6 KB file | 5,962,309 | 745.3 ms | 9,202,284 | 657.3 ms | 1.1x |
| `EDIT`: `^K D` save and exit | 2,924,160 | 365.5 ms | 5,199,864 | 371.4 ms | 1.0x |
| `HEX` upload of SYSTEST | 17,881,781 | 2,235 ms | 15,998,540 | 1,143 ms | 2.0x |

The v1 figures are today's, with today's 4407-byte SYSTEST (the table above measured the
4014-byte one, which is why `SYSTEST MATH`, `FILL` and `HEX` differ).

Loading programs is now about 20 cycles a byte (FileLoad straight from the card). What is left
is the serial line: the v2 emulator's UART paces output at 115200 baud (1,215 cycles a character
at 14 MHz) where the v1 emulator's ACIA sends instantly, so `DIR` and EDIT's screen drawing are
bound by the line on v2 and their v1 figures are flattering. Pure computing (`SYSTEST MATH`,
`HEAP`) gains the clock ratio, 1.75x, a little more where the VIA's timer interrupt costs less.

## Open issues

- Not yet run on real hardware: I2C timing, the RAM probe and ACIA transmit pacing have only
  been exercised in the emulator (where the ACIA transmits instantly).
- v2: run only on the emulated v2 board. Real CF cards (busy times, SET FEATURES 0x01 support),
  the 16550's automatic RTS/CTS with a real FTDI cable and the ROM copy at power-up need a
  breadboard test.
- v2: FileNextStream reads each 512-byte sector twice (once per 256-byte half); streaming
  readers (CC and VASM reading source, EDIT opening a file) could gain from keeping the second
  half, if a second 256-byte buffer can be found.
- v2: a save writes the allocation table sector once per data sector (the first half of the
  sector being filled needs `SectorBuffer`); `SYSTEST FILL` is 6.9x faster than v1, not 20x.
- v2: the BIOS keeps the free count in RAM: a card changed behind its back (another computer)
  needs a reset before the next save.

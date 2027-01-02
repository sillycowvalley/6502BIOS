# BIOS Design

The BIOS in `BIOS/` is written in Hopper Assembly for the 65C02S instruction set
(`CPU_65C02S`: the 65C02 plus the bit instructions `RMB`/`SMB`/`BBR`/`BBS`, but not the
WDC-only `WAI`/`STP`), so it needs a WDC W65C02S or a Rockwell R65C02.
It is built for the **Hopper 6502 SBC v2** ([Hardware.md](Hardware.md#hopper-6502-sbc-v2)) with this
repository's assembler (`Assembler.Assemble("BIOS/BIOS.asm")` with
`AssemblerOptions.HopperSbcV2Defines`) into an **8K ROM at `0xE000`** (`ROM_8K`); a test fails
if it stops fitting. Its first 32 bytes, `0xE000`-`0xE01F`, are empty: on the v3 board they are the
cards' window ([HopperSBCv3.md](../Boards/HopperSBCv3/HopperSBCv3.md)), so one BIOS serves both boards.

It is packed (`SMALLCODE`, [Assembler.md](Assembler.md#small-code)): 482 bytes smaller than as written, and as fast.

| Board | Symbols | Disk | Console | Image | Free below the vectors |
|-------|---------|------|---------|------:|------:|
| **v2** | `CPU_14MHZ` (or `CPU_16MHZ` for a 16 MHz can, `CPU_10MHZ` for slower parts, `CPU_8MHZ` at bring-up), `W65C22_VIA`, `UART_16C550` | CompactFlash, with folders | TL16C550C, 115200 baud, RTS/CTS | 8,001 bytes | 185 bytes |

**Version.** The v2 BIOS is version **1.17**, shown at boot as `system ready 1.17`. The version is
in one place, the `SystemReady` string in `BIOS/Messages.asm`, and is bumped by hand (the minor
number, or the major one for a change that breaks applets) when a BIOS change lands on main.
There is no call for it: the `ver` program (`/bin/ver`) finds the banner text in the BIOS
(0xE020-0xFFFF) and prints what follows it (`BIOS 1.17`). The IDE's Real Board Console shows the
version the repository would build (`Repository BIOS 1.17`), and before Install /bin or Install
/usr it runs `ver` on the board and stops if the board's BIOS is older.

It provides everything in [API.md](API.md) (every call, including the C-style file calls and the
folder calls), the shell in [Shell.md](Shell.md) and the file system with folders in
[FileSystem.md](FileSystem.md). Integer maths (but LongPrint) and IEEE floats are not in the ROM:
`Applets/System/Long.asm` and `Applets/System/Float.asm` are native code that an applet carries
only if it uses them ([API.md](API.md#32-bit-integer-maths)).

What the ROM holds, in bytes of code and data, by the source file in `BIOS/` they were written in
(the assembler moves a method used once into its caller, and code found in several places into one
of them: each is counted in its own file):

| Source | Bytes |
|------|------:|
| `File` (the file system, folders, paths, the directory filter and FileReadAt's last file) | 3,430 |
| `Shell` | 767 |
| `Heap` | 682 |
| `CompactFlash` (with its read loop, copied to RAM) | 468 |
| `Messages` | 467 |
| `CFile` | 414 |
| `Hex` | 330 |
| `BIOS` (reset, IRQ, NMI, break delivery) | 235 |
| `GPIO` | 233 |
| `Args` (with the chain queue) | 212 |
| `SysCalls` (with a break's delivery at a call's return) | 192 |
| `Serial` | 180 |
| `Long` (LongPrint, its divide by a byte, CFile's 16 x 16 multiply) | 153 |
| `Time` | 127 |
| `Print` | 79 |
| The card window, empty | 32 |
| **Total** | **8,001** (185 bytes left below the vectors) |

## Source

| File | Unit | Contents |
|------|------|----------|
| `BIOS.asm` | program `BIOS` | Reset (`Hopper()`), `IRQ()`, `NMI()`, the ROM copy |
| `../Interface/*.asm` | `ZP`, `Address`, `Limits`, `BIOSInterface` | The binary contract shared with applets |
| `ZeroPage.asm` | `Slots` | The BIOS's own zero page slots, `Flag` bits, `ErrorID` |
| `MemoryMap.asm` | `Buffers` | File system buffers and the filename buffer |
| `SysCalls.asm` | `SysCalls` | Call table and `SystemCallDispatcher` |
| `Serial.asm` | `Serial` | The 16550, receive ISR, ring buffer and RTS/CTS |
| `Print.asm` | `Print` | Console output |
| `Time.asm` | `Time` | VIA timer 1, millisecond counter, delay |
| `Long.asm` | `Long` | LongPrint and what the BIOS needs of 32-bit maths |
| `GPIO.asm` | `GPIO` | Pin calls, the GPIO card's lines too |
| `Heap.asm` | `Heap` | Memory allocator |
| `CompactFlash.asm` | `CompactFlash` | The CF card in 8-bit True IDE mode |
| `File.asm` | `File` | The file system: paths, folders, the current folder |
| `CFile.asm` | `CFile` | `fopen` and friends, `dirEntry` |
| `Args.asm` | `Args` | Command-line arguments, `Chain` |
| `Shell.asm`, `Hex.asm`, `Messages.asm` | `Shell`, `Hex`, `Messages` | The shell, HEX upload, texts |

Build symbols set in `BIOS.asm`: `CPU_65C02S`, `ROM_8K`, `SMALLCODE` and `HOPPER_BIOS` (the reset code seeds
the dispatch vector). Every feature is always built in: there are no optional parts to switch off.
The assembler's board symbols `CPU_16MHZ`, `CPU_14MHZ`, `CPU_10MHZ` or `CPU_8MHZ` (or `CPU_1MHZ`/`CPU_2MHZ`/`CPU_4MHZ`) set
the timer period; `CPU_16MHZ` and `CPU_10MHZ` also set the CF time-out's poll count. The board page offers the
16, 14, 10 and 8 MHz builds; which one a board takes is in
[HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md#slower-parts-and-other-clocks). The assembler has no `#elif`, so such choices are written as nested `#if` / `#else`.

## Start-up

The reset code runs `CLD`, sets the stack and points `ZP.BIOSDISPATCH` at the dispatcher.
`Hopper()` then, with interrupts still disabled:

1. copies the ROM (`0xE020`-`0xFFFF`) onto the RAM underneath (reads come from the ROM, writes go
   to the RAM) and drives VIA PB7 high: the ROM is switched off, the identical RAM copy carries on
   and the board makes it read-only (about 33 ms at 14.7456 MHz, 36 ms at 8 MHz);
2. clears `FLAGS`, `LastError` and the command line;
3. resets the 16550 (divisor 1 = 115200 baud, 8-N-1, FIFOs, automatic RTS/CTS, receive
   interrupt) and the receive buffer;
4. starts VIA timer 1 in free-run mode (1 ms: 16000 cycles at 16 MHz, 14746 at 14.7456 MHz, 10000 at 10 MHz, 8000 at 8 MHz) and clears the ticks;
5. sets the top of RAM to `0xE000` (the BIOS's copy is above it) and makes the heap (`0x0B00` to the top of RAM);
6. looks for the card (the board has no card detect: with no card the status reads `0xFF`, or the
   device register does not keep `0xE0`), sets it to 8-bit transfers (SET FEATURES `0x01`) and
   reads the header; the root is the current folder;

then enables interrupts (`CLI`), looks for the video card ([below](#the-screen-and-its-keyboard)) and starts the shell. `exit` returns from the
shell; the BIOS then disables interrupts and stops (`STP`).

## System calls

`SystemCallDispatcher` checks the ID (`0x00`-`0x3F`; anything else returns C clear and
`InvalidSystemCall`; so do the float IDs `0x29`-`0x2F`, whose table entries
point at the same handler), saves Y, doubles the ID and calls the handler through a table of
addresses (`JMP [handlers, X]`). Afterwards it restores Y and does `TAX`, so for every call:

- **Y** is preserved;
- **X** is destroyed;
- **N and Z** reflect A (this is how `PinRead` returns Z set for a low pin);
- **C** is the handler's result.

## Interrupts

`IRQ()` saves A and X. If VIA timer 1 has fired it clears the flag (reading `T1CL`) and
increments the 32-bit `TICK0`-`TICK3`. Then it services the UART. The board ORs the VIA's and the
UART's interrupts onto IRQ. `NMI()` saves A and X and sets the break flag.

**Breaks.** Ctrl-C (in the UART's service) and the NMI call `Args.Break`: it sets the break flag,
marks the break for the program's handler (`BreakPending`, `0x0645`, bit 7) and drops the chained
lines up to a `!` line. If the program has a break handler (`Address.BreakVector`,
[API.md](API.md#break-handler)), the break is delivered by whichever comes first:

- `deliver()`, at the end of `NMI()` and of `IRQ()` (when `BreakPending` is set: 7 cycles a tick
  otherwise): if the interrupted PC is the program's (`0x0B00` to the top of RAM; not the BIOS or the
  screen's driver above it, nor FileLoad's loop in page 6), it rewrites the stacked return address to the
  handler and the stacked `P` to 0, so `RTI` lands there with interrupts on and binary mode;
- `SystemCallDispatcher`, after the handler has returned (7 cycles a call otherwise): it
  returns to the handler instead, through `toHandler`, which pushes the same frame and does
  `RTI`.

Either clears the vector and `BreakPending`, so the handler runs once. An NMI inside `IRQ()` sees
the BIOS's PC and leaves the break to `IRQ()`'s own end. The shell clears `BreakPending` before it
calls a program and the vector when the program returns (and at reset); SerialWaitForChar and
IsBreak clear `BreakPending` when they hand the break to the program. Both handlers change `FLAGS` only with
`TSB`, and the main line changes the shared bits only with `TSB`/`TRB`; these read-modify-write
instructions cannot be interrupted half way, so no flag update is ever lost.

## Serial console

Received bytes go into a 256-byte ring buffer at `0x0500`. The ISR writes (index `0x06`)
and the main line reads (index `0x07`); each index has one writer. A full buffer (255
bytes) drops the new byte. Ctrl-C does not enter the buffer: it sets the break flag.

The ISR takes every byte the UART's 16-byte FIFO holds. At 240 waiting bytes it pauses: it turns
the receive interrupt off and sets `Flag.XOff`, and while that flag is set it leaves bytes in the
FIFO, so the FIFO fills and the UART's automatic flow control lowers RTS; the terminal stops
sending and nothing is lost. `SerialWaitForChar` turns the receive interrupt back on when fewer
than 64 bytes are waiting (with interrupts disabled); the ISR then empties the FIFO and the UART
raises RTS. No XON/XOFF characters are sent; received XON/XOFF characters are passed to programs
as ordinary keys (the editor uses Ctrl-Q and Ctrl-S). Transmit polls "transmit holding register
empty"; with automatic CTS the UART waits for the terminal by itself.

## The screen and its keyboard

On the v3 board with the video card in a slot, everything printed goes to the card's screen as well as
the serial port, from reset on:

1. `findScreen()` writes a word to the last cell of the card's page 1, which no screen shows, and
   reads it back. If it is there, the shell's first line is `screen`, not shown (`@screen`).
2. `/bin/screen` (`Applets/Screen`) loads the card's font, copies the driver to the top 1.5 KB of
   memory (`0xDA00`-`0xDFFF`), makes `RamTop` `0xDA`, so programs keep below it, puts the driver's
   address in `Address.ScreenVector` (`0x0646`) and sets `Flag.Screen` (bit 5 of `FLAGS`).
3. While that flag is set, `Serial.WriteChar` calls the driver with each character before it sends it.

The driver is in RAM because the ROM has no room for it. It keeps every register, uses no zero page
and leaves the accesses the 0.84 us the card needs. With no card, or no `/bin/screen` on the disk, the
console is the serial port alone. The driver never delays a break: one that comes while it runs waits
for the program, as in a BIOS call.

**The keyboard.** With the keyboard and mouse card in a slot too, `screen` sets it up, puts the driver's
second entry in `Address.InputVector` (`0x06F8`) and sets `Flag.Input` (bit 6 of `FLAGS`). Every interrupt
then asks the driver for bytes (`Serial.Keys`) until it answers C clear, and each goes where one from the
serial port goes: into the ring buffer, or for Ctrl-C to the break. Both keyboards type at once.

- The driver makes the bytes a terminal sends for each key: `ESC [ A` for up, `ESC [ 11 ~` for F1.
- A key held repeats after 500 ms, then every 30 ms, timed on `TICK0`.
- Caps Lock and Num Lock are the driver's: the card cannot light the keyboard's lamps. Num Lock starts off.
- While the ring buffer is nearly full (`Flag.XOff`) the card is not read, and keys typed then may be lost.
- The mouse's reports are left where a program can take them. `Applets/Screen/Mouse.asm` does: it puts a routine of its own in
  `Address.InputVector`, which calls the driver and queues each report, up to 64, and gives the program the
  pointer's place, the buttons and the wheel. `paint` and `jukebox` use it.
- In the interrupt the driver only reads the cards, so a program's write in two halves is never spoiled. A
  program that reads a card's word in two halves turns interrupts off around it.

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

## CompactFlash

`CompactFlash.asm` drives the card in 8-bit True IDE mode on ZP `0xE0`-`0xE7` (`/CS0` only),
one sector per command, 16-bit LBA (`LBA2` = 0, device `0xE0`). Every command waits for BSY to
clear (a poll count of about 2 s at 16, 14.7456 and 10 MHz, as interrupts may be off at boot) and checks ERR and
DRQ; a failure is `EEPROMError` (`disk error`). Reading a sector costs about 21 cycles a byte at
14.7456 MHz with the board's 7 wait states per CF access. The file system above it keeps one
512-byte `SectorBuffer` (`0x0800`) as a write-back cache for table, directory and header sectors
and moves data through `FileDataBuffer` 256 bytes at a time ([FileSystem.md](FileSystem.md)).

## Shell

The line editor stores the command line in `LineBuffer` already split into words: a
space is stored as a single null, leading and repeated spaces are dropped, and
`ZP.ArgLength` records how many bytes are in use. Backspace clears the byte it removes.
`ArgCount` and `ArgGet` never look past `ArgLength`, so text from an earlier, longer line
cannot appear as an argument.

`Chain` puts the program's line into the queue `ChainBuffer` (`0x0648`-`0x06BF`, 120 bytes, in
the reserved page `0x0600`): lines end in a null, `ChainEnd` (`0x0637`) counts the bytes in use
and `ChainIns` (`0x0638`) is where the running program's next line goes (it starts at 0, so its
lines go ahead of the ones that were waiting). While `ChainEnd` is not 0 the line editor takes
its characters from the first line (zero page `0x29`, `Slots.ChainAt`, is where it reads), then
an Enter, so a chained line goes through the same editing, echo and lookup as a typed one. A
line that starts with `@` or `!` is quiet: before the prompt the shell sees it and sets
`Flag.Quiet` (bit 4 of `ZP.FLAGS`), which skips the prompt, the echo and the line's new line;
the editor drops the `@` or `!` like any character that is not a name character. At the line's
end the editor removes it from the queue and sets `ChainIns` to 0 for the next program. On a
break the serial ISR and the NMI call `Args.Break`, and so does the shell before each line when
it finds the break flag set: it drops the lines before the first that starts with `!` (all of
them if none does), so a Ctrl-C at any moment drops every line but a program's way back
(`!turbo -r ...`).

After each line the shell copies `LastError` to `Address.ExitStatus` (`0x0642`, 0 at reset), the
exit status the next program reads, then prints the error's message (none for `Failed`, `0x02`)
and clears `LastError`.

A program name runs the file of that name if it has the executable flag; if it has the VM flag
the shell rebuilds the command line as `vm path ...` (in `HexBuffer`) and runs `vm`. A name
without a `/` is looked for in the current folder, then in `/bin` (`GeneralBuffer` holds `/bin/`
and the name). `cd` changes the current folder. Programs are loaded at `0x0B00` with one `FileLoad` (straight
from the card, the size checked before anything is loaded) only if they fit below the top of
RAM; the heap then starts on the next page.

`hex` checks every record: hex digits, record length (at most 128 bytes, the size of
`HexBuffer`), checksum, and that data records continue exactly where the previous one ended,
starting at `0x0B00`. A bad record abandons the file, prints `bad hex` and discards the
rest of the upload (until the line is quiet for 250 ms). The data goes straight to the
file system through `FileAppendStream`, so the 255-byte receive buffer and RTS/CTS carry the
upload through card writes at full line speed.

## Integer maths and floats

Not in the ROM, but LongPrint. `Applets/System/Long.asm` is signed 32-bit add, subtract,
multiply, divide, remainder and the comparisons, as native code; asm, cc, the VM (for SYSCALL
with the Long IDs) and the benchmarks carry what they call of it, and calling
it directly is quicker than through the BIOS. Taking it out freed 446 bytes of ROM. The BIOS keeps
only LongPrint, the divide by a byte behind it and TimeSeconds (Millis / 8 / 125), and CFile's
16 x 16 multiply.

`Applets/System/Float.asm` is IEEE 754 single precision with round to nearest,
ties to even, NaN and infinities; denormal inputs count as zero and results below the smallest
normal number become zero (flush to zero), with FromLong and Print. No applet but the test applet
SYSTEST uses it, so taking it out of the ROM (1,145 bytes) made room for folders.

## Zero page

The BIOS owns `0x00`-`0x58`; applets use `0x59`-`0xDF`. `0xE0`-`0xFF` is the board's I/O
(CompactFlash, UART, VIA). See [MemoryMap.md](MemoryMap.md#zero-page) for the BIOS's own slots.

## Compared with the previous BIOS

This BIOS is a clean-room rewrite from the documentation. Binary interface (call IDs,
registers, zero page, buffers, load address, error codes, shell commands) is the same.
It differs in these ways:

| Area | This BIOS |
|------|-----------|
| CPU / ROM | One image for the W65C02S or R65C02, 8K at `0xE000`, with the file system and C files |
| Registers | Every call preserves Y; `MemAllocate`/`MemFree` preserve `IDY` (CC needs this), `MemFree` preserves `IDX` |
| Interrupts | Shared `FLAGS` bits changed only with `TSB`/`TRB`; interrupts enabled only after start-up |
| Serial | Full ring buffer checked; RTS/CTS flow control that cannot lose a byte |
| Time | Ticks read atomically; `TimeDelay` correct across the counter wrap |
| GPIO | Pins 16-31 are the v3 board's GPIO card's lines; pins above 31 are refused with `NumericOverflow`; PB7 (the ROM switch) is left alone |
| Heap | Fails with `OutOfMemory` instead of hanging; size overflow detected; `MemFree(0)` safe; bad and double frees detected; memory cleared |
| Files | The CompactFlash file system with folders and paths ([FileSystem.md](FileSystem.md)); 1024 entries; case-sensitive names; 0-byte files; files up to 16 MB; disk full and failed saves leave the card's files unchanged; `FileLoad` (also while a save is open), `FileSize` and the folder calls |
| Maths | Integer maths (but LongPrint) in `Applets/System/Long.asm` and floats in `Applets/System/Float.asm`, not in the ROM |
| `NextStream` | At the end of a file leaves `TransferLength` unchanged (readers compare their position with it) |
| Shell | Backspace clears the line buffer; HEX records checked (length, checksum, digits, contiguous addresses) |

## Tests

`tests/Hopper6502.Bios.Tests` assembles the BIOS for v2, boots it on the emulated v2 board
(`HopperSbcV2`, 14.7456 MHz with its wait states, a 32 MB card) and drives the serial console
(`BoardConsole`, `BiosMachine`). `CfDisk` reads and writes the CompactFlash format directly.

- `SysCallTests` and `FloatTests` run every system call through the test applet
  `Applets/SysCallTest/SysTest.asm` and check the results against .NET: `Applets/System/Long.asm`
  (edge cases and random pairs of every size), LongPrint, heap stress, the timer, GPIO, C files,
  Ctrl-C and NMI, invalid IDs (the removed Long IDs too), Y preserved, and the floats of
  `Applets/System/Float.asm` (FromLong, and Print against exact decimal values).
- `FolderTests` covers folders: `/bin` from `format`, programs found in `/bin` from any folder
  and the current folder first, paths with `.` and `..` in every file call, `cd` and DirName
  (also a buffer too small), FileEntry, deleting folders (not empty, the current one), a folder
  not overwritten, FileRename (files moved and renamed, folders refused), `hex` into a folder, and
  the directory's end.
- `ChainTests` runs the test applet `Applets/SysCallTest/Chain.asm` to check `Chain`: the line
  runs after the program as if typed, a chained program chains again, an empty line cancels the
  program's lines, Ctrl-C drops them, and a line that is too long is refused.
- `ChildProgramTests` runs a program inside another through the queue: `time` around `pwd`, around
  `cc` (which chains asm ahead of time's own line) and around `cc -r`; `time` when the command
  fails and after Ctrl-C; `cc -r` and `asm -r`, which runs nothing when the program does not
  assemble. It prints the cycles `time` adds.
- `SoakTests` runs `soak` on a good board at 14.7456, 16 and 8 MHz, and with a fault put in each part it tests.
- `CommandTests` runs the programs of `Applets/Commands` (`ls`, `pwd`, `mkdir`, `rmdir`, `rm`,
  `mv`, `cp`, `cat`, `df`, `time`) from `/bin`.
- `BootTests`, `ShellTests`, `HexTests`, `FileSystemTests`, `AppletTests` and `BenchmarkTests` cover boot (also at 16, 10 and 8 MHz, with the 1 ms tick at each; without a card, unformatted), the RAM copy's write protection,
  every shell command, `format`, `hex` uploads (including CC, larger than 32 KB, and the RTS/CTS pause
  with nothing lost), the file system's limits and failures (disk full, 1024 entries, half-sector
  saves, the power cut after every sector a save writes, an abandoned upload freed at the next call, a card
  that stays busy), every applet in `Applets/` end to end (EDIT edits and saves, VASM assembles the
  VM samples and the VM runs them by name, CC compiles `Tools/Type.c` and samples from `C/Samples`
  and the results run, dot and NRL run), FileLoad and FileSize, and the timer
  (1 s = 14,000,000 cycles).
- `DirFilterTests` fills a card as Install /bin and Install /usr do and times failed lookups
  on it, measures the directory filter's false positives, and checks that the filter never hides
  an entry: every entry's bits are set and FileExists finds it after boot, after saves, renames
  in and across folders, new folders and deletes, after a reset and after `format`.
- `FastForwardTests` checks that the emulator's idle fast-forward changes nothing but speed.

## Speed

`BenchmarkTests` measures emulated CPU cycles (14.7456 MHz, wait states included, exact and
repeatable) from a command's Enter to the next prompt, and fails if a figure grows by more than 10%.

| Work | Cycles | Time |
|------|-------:|-----:|
| `ls -l /bin` (6 files) | 236,570 | 16.0 ms |
| `ls` of a folder of 20 entries (sorted, in columns) | 464,510 | 31.5 ms |
| `ls` of a folder of 100 entries | 2,169,367 | 147.1 ms |
| `ls -l` of a folder of 100 entries | 3,111,092 | 211.0 ms |
| Load `/bin/cc` (11.0 KB) | 217,736 | 14.8 ms |
| Save 32 x 256 bytes (`systest FILL`) | 632,386 | 42.9 ms |
| `cc hello` (`cc` parses `hello.c`, `cc2` writes `hello.asm`, then `asm`, which deletes it) | 2,899,714 | 196.6 ms |
| `cc hello`, with pre-built units ([AsmUnits.md](AsmUnits.md)) | 3,043,567 | 206.4 ms |
| Run the compiled `hello` | 66,715 | 4.5 ms |
| `vasm vhello` | 257,447 | 17.5 ms |
| `vasm vsieve` (Sieve.vma, 144 lines) | 629,957 | 42.7 ms |
| `vhello` (a VM program) through `vm` (loading vm, with all of `System/Long`, is most of it) | 180,255 | 12.2 ms |
| `hvm hhello` (a Hopper program; loading hvm, 17 KB, is most of it) | 380,107 | 25.8 ms |
| `systest MATH` (Long maths) | 1,495,642 | 101.4 ms |
| `systest HEAP` (heap stress) | 42,386,101 | 2,874 ms |
| `systest CFILE` (fputc, fwrite, fgetc, fread) | 486,353 | 33.0 ms |
| `edit`: open a 1.6 KB file | 1,349,486 | 91.5 ms |
| `edit`: `^K D` save and exit (255 ms of it is EDIT's pause showing the key) | 4,387,053 | 297.5 ms |
| `hex` upload of SYSTEST (18,910 characters) | 25,136,670 | 1,705 ms |

Lookups read the directory only up to its end (the highest entry ever used), not all 64 sectors,
so a card with few files is quick to search. A filter in RAM (2048 bits at `0x0200`) answers most
lookups of a name that is not there without reading the card at all
([FileSystem.md](FileSystem.md#directory-filter)): on a card with `/bin` and `/usr` installed, a
command that is not there takes 42,257 cycles instead of 441,269 and a program typed in another
folder than `/bin` (looked for there first) is found about 200,000 cycles sooner. Programs typed without a `/` are looked for in the
current folder first, then in `/bin`; the shell looks a program up once, with FileLoad itself.
Where the time goes, and what keeps it down:

- **The card.** Before a command the BIOS waits until the card is ready (not busy), and after it
  until the card asks for the data (a card may be late to show it is busy). Every access to its
  data register has 7 wait states. Reads go through a loop in RAM whose eight stores are patched
  for the page (not again when the page is the one before, as FileNextStream's always is; its
  second half goes to StreamBuffer through a fixed loop in the ROM): about 16 cycles a byte.
  Writes move four bytes a loop. Every transfer ends within the system call that starts it (the
  real card corrupts a write held open between calls: it took the first byte of the second half
  twice), and each data sector goes to or from the card once: FileNextStream's second half and a
  save's first half wait in StreamBuffer, and the table sector a save links stays cached in
  SectorBuffer between its sectors. The header is written straight from RAM,
  and FileLoad reads the chain through
  FileDataBuffer so the directory sector stays cached for the program's own lookups.
- **System calls.** IDs are even, so the dispatcher indexes its table with X directly.
- **Maths.** LongPrint divides by 10 a byte at a time and skips leading zero bytes. The
  integer maths applets call is their own native code ([API.md](API.md#32-bit-integer-maths)).
- **The serial line.** The UART paces output at 115200 baud (1,280 cycles a character at
  14.7456 MHz). WriteChar fills the 16550's 16-byte FIFO, so work overlaps the line, but `ls`, MATH and
  EDIT's screen drawing stay bound by it. `hex` sends 128-byte records (the characters alone take
  20.6 million of its cycles) and ends at the last line's LF.

## Open issues

- One real board and card run the shell, Install /bin, edit, cc and the benchmarks. The
  emulated card accepts a transfer held open between system calls; the real one does not, so
  the BIOS never leaves one open. The 14.7456 MHz build and other CF cards (busy times, SET
  FEATURES 0x01 support) still need testing: the bench script is
  [HopperSBCv2_Board_Proof.md](../Boards/HopperSBCv2/HopperSBCv2_Board_Proof.md).
- A program built before the system call IDs were doubled is not refused: its old IDs reach
  other calls (old TimeMillis 0x18 is now FileFormat). Rebuild every program for this BIOS.
- The BIOS keeps the free count in RAM: a card changed behind its back (another computer) needs a
  reset before the next save.

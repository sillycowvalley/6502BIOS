# Hopper 6502 IDE

A Windows program for writing, building and debugging Hopper Assembly for the
[Hopper 6502 SBC](Hardware.md): an editor, the assembler, and an emulator of the board with
its serial console. It emulates the **Hopper 6502 SBC v2** (CompactFlash, 16550 UART, 14.7456 MHz) and v3, the same with card slots. Its menus and keys follow Visual Studio.

![The IDE stopped at a breakpoint in an applet](Images/ide-debugging.png)

## Getting it

**A build to run**: on the repository's GitHub page, click **Releases** (on the right), open the
newest release and download `Hopper6502-<version>-win-x64.zip` under **Assets**. Right-click the
zip, choose **Extract All…**, and run `Hopper6502.exe` in the extracted folder. Nothing needs
installing. The first time, Windows may say it protected your PC (the program is not signed):
click **More info**, then **Run anyway**.

**Making a release**: add the release notes as `Docs/ReleaseNotes/<version>.md` (for example
`v0.1.0-alpha.2.md`) and merge them into main with GitHub Desktop. GitHub then runs the tests,
builds the zip, checks the IDE starts, and publishes the release with that version as its tag;
a version with a suffix (`-alpha.2`, `-beta.1`) is marked as a pre-release. The **Actions** tab
on GitHub shows it running (the **Release** workflow). Every push and pull request also runs all
the tests there (the **CI** workflow).

**From the source**: open `Hopper6502.sln` in Visual Studio, right-click **Hopper6502** in
Solution Explorer, choose **Set as Startup Project** and press F5.

**In the browser**: https://sillycowvalley.github.io/6502BIOS/ide/ runs the same IDE with nothing
to install. The repository's BIOS, Interface, Applets, Benchmarks and Docs folders are built in
(read only); your files go in `/Projects` and stay in the browser. File → Open from This
Computer and Download All My Files move files in and out. The emulated card is kept in the
browser between visits. Tools → Real Board Console works in Chrome and Edge (Web Serial: the
browser asks which port when you Connect). The browser keeps its own keys the IDE does not use (Ctrl+T, Ctrl+W, F4, F8, zoom, the developer tools, Alt+Left/Right); the IDE's own (F5, F7, F9-F12, Ctrl+R, Ctrl+N, ...) stay the IDE's. More in the README's
[Hopper 6502 on the web](../README.md#hopper-6502-on-the-web).

**Hopper mode**: https://sillycowvalley.github.io/6502BIOS/Hopper/ is the same build, opened in
Hopper mode ([below](#hopper-mode)).

The IDE reopens the files that were open when it last closed.

## Hopper mode

**View → Hopper Mode** turns the IDE into one for [Hopper](Hopper.md) programs (`.hs`); opened at
the site's `Hopper/`, it starts that way. Build (F7), Run (Ctrl+F5) and Debug (F5) work as below
for a Hopper program, on the emulated v2 board. Its menus are its own: File → New Hopper Program…
writes a Hello World in the folder you pick, File → Open shows `.hs` files, and Help → Hopper (F1)
opens [Hopper.md](Hopper.md). What only Hopper Assembly needs (New Applet, Listing, Save .hex, Run
Mode, Applet Arguments, Profile, the BIOS for applets, Install /bin and /usr,
Quick Reference, Help's Hopper Assembly and BIOS API) is hidden. Each mode builds only its own
programs, and keeps its own list of open files; with none open, Hopper mode opens
`Applets/Hopper/Samples/Hello.hs`. The choice is kept.

![Hopper mode in the browser, stopped at a breakpoint in a Hopper method](Images/hopper-debug.png)

![Locals at a breakpoint: the parameters, a local, a string, the globals](Images/hopper-locals.png)

## The window

The Console takes the right of the window, its full height. On the left, Source sits over two tabs:
**Messages**, and **Machine** (Registers, Call Stack and Memory side by side). When the debugger
stops (a breakpoint, a step, Break All) Machine comes forward; a build, or an error or warning,
brings Messages forward. Click either tab at any time.

| Part | What it shows |
|------|---------------|
| **Source** | One tab per open file. Click left of a line number (or press F9) for a breakpoint. |
| **Console** | The board's serial port, 80 x 30, as a VT100 terminal and the Reggie terminal ([the console](#the-console)). Click in it and type. |
| **Messages** (tab) | Build errors and warnings, and what the IDE did. Double-click a message to go to its line. |
| **Registers** (Machine tab) | PC, A, X, Y, SP and the flags (`NV-BDIZC`, set flags in capitals), and the cycle count. |
| **Call Stack** (Machine tab) | The method the program is in and the methods that called it. Double-click a line to go there. |
| **Memory** (Machine tab) | A hex dump of 256 bytes from an address (type `0x0B00`, `$B00` or a name such as `Edit.Hopper` and press Enter; **PC** and **SP** jump to the program counter and the stack). The **Zero Page** tab lists all 256 zero page bytes with the BIOS's names for them (`ZP.ACCL` ...). |

The status bar shows what the board is doing, which board it is and its clock (`Hopper 6502 SBC v2, 14.7456 MHz`; at 10 and 8 MHz also the FAST jumper, `Hopper 6502 SBC v2, 8 MHz, FAST open`),
its RAM and ROM while it runs, its speed and the caret's line and column. The title bar names the
board too (`(SBC v2)`).
Drag the bar between Source and the tabs below it to give either more room.

## Files (File menu)

- **New Applet…** and **New ROM Program…** ask for a folder and a name and write a small program
  that builds and runs as it is (F5), setting Debug → Run Mode to match. The applet prints a
  greeting through the BIOS; the ROM program sets up the serial port itself and needs no BIOS. An
  applet made inside the repository's `Applets` folder uses the System units there; made anywhere
  else, the IDE first copies `Applets\System` and `Interface` into that folder (once) and says so
  in Messages.
- **New**, **Open…**, **Save**, **Save As…**, **Save All**, **Close** (Ctrl+F4, the × on a tab, or
  middle-click a tab).
- **Reload** (Ctrl+R) goes back to the file as saved.
- **Recent Files** lists the last ten files opened.
- A file saved by another editor is reloaded at once. If it also has unsaved edits in the IDE,
  your edits are kept and Messages says so; Reload takes the file's version.

## Editing (Edit menu)

Undo, Redo, Cut, Copy, Paste, Select All, **Find** (Ctrl+F), **Replace** (Ctrl+H) and
**Go To Line** (Ctrl+G).

**Go To Definition** (F12, or Ctrl+click) opens the declaration of the name under the caret:
`Print.String` opens the Print unit at its `String()` method, `ZP.ACCL` the constant,
`ErrorID.OverwriteWarning` the enum member, and a bare name its method, constant or label.
On a `uses "System/Print"` line it opens that unit at its top. A **right-click** does the same
as F12. A keyword, mnemonic, register or type declares nothing: the status bar says
`No definition of LDX found.`

### Moving around (as the TTLSim editor he does)

- Leaving a place by Go To Definition, a `uses` line, Open, New or a Recent File remembers it:
  its file, the first line shown and the caret. The last 16 are kept.
- **Go Back** (Ctrl+Backspace) returns to the last place left, scrolled as it was.
- **Last Place** (Ctrl+Tab) swaps this place with the last one, so pressed twice it comes back.
  Straight after Go Back, it returns to where Go Back left.
- While a unit is shown, the title names the program it belongs to in brackets:
  `Print.asm [IdeHello.asm] - Hopper 6502 IDE`.
- The word under the caret is marked in light blue wherever it shows.

Hopper Assembly is coloured as Visual Studio colours C#: comments green, strings and characters
dark red, numbers green, keywords blue, mnemonics dark blue, `if` conditions (`Z`, `NC` ...)
purple, registers brown, `#define` and the other directives grey, types teal.

## Building (Build menu)

**Build** (F7) assembles the program and lists errors and warnings in Messages; the first error
is opened and its line marked. Unsaved edits are built: there is no need to save first.
F7, F5 and the other command keys act on the active tab wherever the keyboard focus is: in the
main window with nothing focused, and in the IDE's other windows (Board Files, Memory, Quick
Reference, the Real Board's buttons). The Real Board's console keeps every key for the board.

The program built is the file in the active tab if its first word is `program`. When the active
tab is a unit, the IDE builds the program the unit was opened from (through F12 or a message), or
else the program built last.

**Save .hex on Build**, **Save .bin on Build** and **Save .lst on Build** write `Name.hex` (Intel
HEX, what the BIOS `HEX` command takes), `Name.bin` (the bytes of the image) and `Name.lst` (the
listing) beside the program after each good build. Save .hex is on until you untick it; the other
two are off.

A **Hopper program** (a `.hs` file whose first word is `program`, [Hopper.md](Hopper.md)) is
built by the IDE's Hopper compiler instead: F7 compiles it, with the units its `uses` name found
under the Hopper root (the nearest folder above it that holds `Source/System/System.hs`, else the
repository's `Applets/Hopper`), and Messages says how large it is and whether it uses `float`.
Errors are listed and the first opened, as for assembly; nothing is written beside it.

**View → Listing** (Ctrl+L) shows the last build's listing in a read-only tab: each method with
its addresses, bytes and source lines, then the data, the vectors and the symbols. Each build
refreshes it. Double-click a line of code to go to its source line; the × on the tab, Ctrl+F4 or a
middle-click closes it.

## Running (Debug menu)

| Command | Key | Does |
|---------|-----|------|
| Start Debugging / Continue | F5 | Builds, starts the board and stops at breakpoints; when stopped, carries on. |
| Start Without Debugging | Ctrl+F5 | Builds and runs, ignoring breakpoints. |
| Stop Debugging | Shift+F5 | Stops the board. |
| Restart | Ctrl+Shift+F5 | Stops and starts again. |
| Break All | Ctrl+Alt+Break (the menu shows Ctrl+Alt+Pause: the same key) | Stops the running program where it is. |

**Run Mode** says what the program is:

- **ROM program**: the program is a ROM, such as the BIOS itself. Its image is put in ROM, the
  board is reset and it runs from the reset vector.
- **BIOS applet**: the program is an applet (`#define HOPPER_BIOS_APPLET`). The IDE boots the
  BIOS, types `hex name` at its prompt, sends the applet's Intel HEX, then types the name to run
  it, as you would at a real terminal. An unformatted card is
  formatted first. You see it all in the Console. The applet stays on the emulated disk, in the
  current folder, so after it ends you can run it again by name.
  Its name on the board is the program's name in lower case, letters and digits, at most 15 of
  them (`NRLBenchmark` becomes `nrlbenchmark`); Messages says so when a longer name is shortened.

A **Hopper program** runs the same way whatever the Run Mode, on the v2 board: the IDE writes
`hvm` and `hvmf` (built from `Applets/Hopper/VM`) into `/bin` on the emulated card and the program
at its root, boots the BIOS and types `hvm name` (and the program's arguments) at the prompt; a
program that uses `float` goes on to `hvmf` by itself. After it ends it stays on the card, and
typing its name runs it again.

**Applet Arguments…** sets what is typed after the applet's name when the IDE runs it, kept for
each program: `hello` makes the IDE type `vm hello`, `hello.c` makes it type `cc hello.c`.

Applets run on the repository's BIOS (`BIOS/BIOS.asm`, 8K at 0xE000) unless **Tools → BIOS for Applets…** chooses
another: a BIOS `.asm` (assembled by the IDE, so you can debug into the BIOS too) or a `.hex`.
**Use the Repository BIOS** goes back to the repository's own.
Every applet, sample and tool is tested on it.

### The board

The IDE runs the Hopper 6502 SBC v2, or v3 (**Debug → Board**; it takes effect at the next start). v3 is v2
with card slots ([HopperSBCv3.md](../Boards/HopperSBCv3/HopperSBCv3.md)). It has five cards:

- the real-time clock, set to the PC's time at each start: `date` prints it and `rtctest` tests it;
- the sound card, for `play`, `jukebox` and `soundtest`, heard on the PC's speakers (**Debug → Sound**), A on the left, B on the
  right and C on both. It is silent at Full Speed. A browser plays it only after a key or a click on the page;
- the video card: what the board prints is on its screen too. **View → Screen** opens it in a window;
- the keyboard and mouse card: what is typed in the Screen window is typed on its keyboard. It types as a US
  keyboard, by the keys' places, and every key goes to the board, F5 and F7 too. At Full Speed a held key repeats as the PC repeats it. In the browser F4 to F12
  and the browser's other keys do not reach it. The mouse over the picture is
  the card's mouse, its buttons and wheel too: `paint` draws with it, and `jukebox` takes it;
- the GPIO card: **View → Pins** shows its sixteen lines, an output as a round lamp and an input as a square switch to
  click, with the line's number and its pin's under it. `chase` runs a lamp along them and `gpiotest` tests the card.

A card filled before those programs
were there needs Tools → Install /bin on Card. Everything below is the same on both:

| | Hopper 6502 SBC v2 |
|---|---|
| Clock | 14.7456 MHz (the board's can), 16 MHz (past the CPU's 14 MHz rating), 10 MHz for slower GALs or SRAMs, or 8 MHz for bring-up (**Debug → Clock**), with the FAST jumper fitted or open at 8 MHz (**Debug → Clock → FAST Jumper Fitted**; the faster clocks always have it). On Windows it starts at 14.7456 MHz, in the browser at 16 |
| Serial port | TL16C550C UART, 115200 baud, RTS/CTS and XON/XOFF |
| RAM, ROM | 64K RAM; 8K ROM at 0xE000, copied to RAM at reset and switched off by VIA PB7 |
| Disk | CompactFlash card (a 32 MB image file) |
| Wait states | As GAL 2 counts them, per bus cycle: CF 4, UART 3, VIA 2, ROM reads 4 at 14.7456 MHz; one fewer at 8 MHz when the cycle before was not slow; CF 5 and ROM 2 with FAST open. Counted in the cycles |
| Assembler symbols | `CPU_14MHZ` (`CPU_16MHZ` at 16 MHz, `CPU_10MHZ` at 10 MHz, `CPU_8MHZ` at 8 MHz), `W65C22_VIA`, `UART_16C550` |
| Runs | ROM programs and BIOS applets |

Builds use the board's symbols for the chosen clock, and the BIOS for applets is built with them too. ROM programs are built with `#define ROM_8K`, as the ROM is 8K at 0xE000.
`tests/TestData/BoardV2/CfTest.asm` is a v2 ROM program to try: it copies
itself to RAM, switches the ROM off, prints over the UART and writes and reads a card sector.

The board runs at its clock. **Full Speed** runs it as fast as the PC can (uploads always go
at full speed). The status bar shows the board's RAM and ROM while it runs. **Press Reset** and
**Press NMI** are the board's buttons (the BIOS takes NMI as a break, like Ctrl+C); **Power Cycle**
switches it off and on (RAM cleared, ROM and the card kept).

### Profiling

**Debug → Profile** counts the emulated CPU cycles spent in each method while the program runs,
and opens the **Profile** window: a table of each method's calls, cycles and share of the total,
refreshed twice a second. Click a heading to sort by it (cycles, most first, to begin with).
Code the optimiser copied into a caller in place of a call has a row of its own, such as
`Shared.IncIDX (inlined in Edit.Hopper)`. The BIOS's methods are counted too when the BIOS was
built from source (Tools → BIOS for Applets is an `.asm`), with the card's read loop the BIOS
copies into RAM as `CompactFlash.fastLoop (in RAM)`; cycles in code no build knows go to
`(other code)`. **Reset** starts the count again (to measure one command, say), and **Copy** puts
the table on the clipboard, ready to paste into a spreadsheet. Untick Profile to stop counting;
the window keeps the last figures. Profiling slows the emulator a little, not the emulated board:
the cycle counts are exact.

### Files on the board

**Tools → Copy File to Board…** saves a file from the PC on the emulated card, so applets have
input: a C source for CC, a source for VASM, a program for VM. Start the board first and let the
BIOS reach its prompt (`/ $ `); the IDE checks, and while a program is running or a command is
half typed it says so and copies nothing. The IDE then uploads the small `receive` applet
(`Applets/Tools/receive.asm`), types `receive name` and sends the file, all of which you see in the
Console. Both go in the current folder. The name on the board is the file's own: letters, digits,
`.` and `-`, case kept, at most 15 characters (`my_notes.txt` becomes `mynotes.txt`; a longer name
keeps its extension). `ls` at the
prompt lists it.

A program's **`.hex` file** (Intel HEX, as Build writes it) is installed instead: the IDE types
`hex name` and sends it, so the board gets the program `name` (`CC.hex` becomes `cc`). The program is installed, not run.

**Tools → Board Files…** lists the files on the card without typing `ls`: the running board's,
or the image file's when the board is stopped, refreshed every second. **Copy to Board…** does the
same as Copy File to Board; **Save to PC…** saves the selected file on this PC (to look at what
CC, VASM or Capture wrote, say). It reads the BIOS's file system (signature `HF4`), listing files in folders by their
path (`bin/ls`).

### /bin

The v2 shell's commands (`ls`, `pwd`, `mkdir`, `rmdir`, `rm`, `mv`, `cp`, `cat`, `date`, `rtctest`, `soak`, `play`, `soundtest`, `gpiotest`, `chase`, `screen`, `df`, `diskerr`, `xd`, `time`, `man`) and the
tools `cc` (and `cc2`, its second half, which `cc` runs), `vasm`, `vm`, `vmd`, `hvm`, `hvmf`, `edit`, `receive`, `asm`, `mku`, `int`, `pas`, `turbo`, `gibl`, `folio`, `paint` and `jukebox` are programs
in the card's `/bin` ([Shell.md](Shell.md)). The
IDE builds them from `Applets\Commands` and the tools' folders:

- **A blank card gets them by itself.** When a BIOS applet starts on a card with no file system,
  the IDE writes the file system with `/bin` filled straight into the card before the BIOS boots,
  and the C runtime in `/usr/include/c`, so `cc` works at once. Messages lists what went in.
- **Tools → Install /bin** puts them there again on the running v2 board, at the BIOS prompt
  (replacing older copies; a card with no file system is formatted first): use it after changing
  one of them, or after `format`. It installs `receive` with `hex /bin/receive`, then types
  `receive` and sends every other program through it, packed
  ([the transfer format](#the-transfer-format)). You see each `saved /bin/name` in the Console;
  Messages says when all are in. It takes about 11 s of the board's time (hex for each program took 14 s).
- On the real board, **Install /bin** under the Real Board Console does the same over the COM port
  (format a new card first with `format`), once the board's BIOS has passed [the BIOS check](#the-real-board-com-port).

### A music folder

**Tools → Music Folder…** (Windows only) chooses a folder of sound files on the PC, such as Reggie-16's
`Ida\Samples\release_disk\usr\lib\music`. It is chosen once and remembered. Each time the emulated board starts, in either run mode, the
tunes in it and in its folders are on the card in `/usr/lib/music`, a folder for each of its folders:

- at the prompt, `cd /usr/lib/music`, then `jukebox`;
- Messages says at each start how many tunes the card has, and how many were put there. A card with no file system gets them at the start after `format`;
- the folder is only read. A tune is written to the card when it is new or has changed; one taken out of the folder stays on
  the card until `rm`;
- a tune's name on the board is in lower case, without `.r16`. A name the board cannot take is left out, and Messages says so;
- the tunes go on the emulated card only. Install /usr does not send them to a real board.

### /usr

**Tools → Install /usr** (and **Install /usr** under the Real Board Console, v2) puts sources on
the board, to compile, assemble or read there:

| On the board | From |
|---|---|
| `/usr/src/c` | every `.c` file in `Applets\C\Samples` and `Applets\C\Tools` |
| `/usr/src/vasm` | every `.vma` file in `Applets\VM\Samples` and `Applets\VM\Tools` |
| `/usr/src/asm` | the benchmarks (`Benchmarks\*.asm`) and samples (`Applets\Asm\Samples`), for `asm` ([Asm.md](Asm.md)) |
| `/usr/src/int` | the benchmarks in Integer BASIC (`Applets\Int\Samples\*.int`), for `int` ([Int.md](../Applets/Int/Docs/Int.md)) |
| `/usr/src/gibl` | Gordon Henderson's GIBL programs (`Applets\GIBL\Samples\*.bas`), for `gibl`, and GIBL in Pascal (`Applets\GIBL\giblp.pas` and `giblp1.inc` ... `giblp8.inc`), for `pas giblp` ([GIBL.md](../Applets/GIBL/Docs/GIBL.md#giblp-gibl-in-pascal)) |
| `/usr/src/p4` | Pascal-P4: pint, prun and pasm's sources (`Applets\Pascal\P4`), the samples and their P-code (`Applets\Pascal\P4\Samples`), and pcom's code file in the pieces `join` takes (`pcom.j-`, `pcom.j0` ... `pcom.jF`), made from `Applets\Pascal\P4\pcom.p4` as they are sent ([P4.md](../Applets/Pascal/Docs/P4.md#on-the-board-install-usr)) |
| `/usr/src/folio` | The Folio programs (`Applets\Folio\Samples\*.fol`), for `folio`'s `load` ([Folio.md](../Applets/Folio/Docs/Folio.md)) |
| `/usr/src/pas` | the benchmarks in Pascal (`Applets\Pascal\Samples\*.pas`), for `pas` ([Pas.md](../Applets/Pascal/Docs/Pas.md)) |
| `/usr/include/system` | the System units (`Applets\System\*.asm`), which `asm` finds for `uses` |
| `/usr/include/interface` | the Interface files (`Interface\*.asm`) |
| `/usr/include/c` | the C runtime (`Applets\C\Runtime\*.asm`), which every program `cc` makes needs ([CC.md](../Applets/C/Docs/CC.md)) |
| `/usr/include/pas` | the Pascal runtime (`Applets\Pascal\Runtime\*.asm`), which programs `pas` makes use beside the C runtime ([Pas.md](../Applets/Pascal/Docs/Pas.md)) |
| `/usr/lib/system`, `/usr/lib/interface`, `/usr/lib/c`, `/usr/lib/pas` | the pre-built images of the large units in the same folders of `/usr/include`, and `/usr/lib/images`, their list ([AsmUnits.md](AsmUnits.md)) |
| `/usr/lib/music` | the sound files (`Applets\Sound\*.snd`), for `play` and `jukebox` ([a folder of your own](#a-music-folder)) |
| `/usr/lib/pictures` | the pictures (`Applets\Paint\*.pic`), for `paint` |
| `/usr/man/man1` | the manual's pages (`Docs\Man\man1\*.1`), for `man` ([Shell.md](Shell.md#the-manual)) |

Every line of a source in `/usr/src` is at most 79 columns (a tab to the next multiple of 8),
so `cat` and `more` show it on the 80-column console without wrapping (`BinTests`). Left as they
are: Pascal-P4's interpreter pint and the files it includes, the licences, Gordon's manual, and
the string constants pas cannot split, since a string ends at its line's end (giblp's IL in
`giblp1.inc`, pasm's table of mnemonics).

Each large unit in `/usr/include` (at least 10,000 bytes: Float, Long, screen, ZeroPage), and
each C runtime unit of at least 5,000 bytes (CMath, CMath32, COled), gets a pre-built image in the same folder of `/usr/lib` (`/usr/include/system/float.asm`
gets `/usr/lib/system/float.u`), built here with the IDE's assembler: sources in `/usr/include`,
compiled libraries in `/usr/lib`, as on Unix. `/usr/lib/images` lists the units that have images. On the board, `mku` makes the same images
(and `mku` with no unit makes every missing or stale one and the list again), so a unit changed
on the card can have its image back without the IDE. While the source is unchanged, `asm` loads
the image in place of the source, which is faster and leaves more memory
([AsmUnits.md](AsmUnits.md)). Install /usr makes every folder first (`mkdir`, one that is there
already is fine), so the stream never writes into a folder that is not there. `/usr/include` and
then `/usr/lib` go first, so the board finds their files early in the card's directory. The card
the emulator fills for a blank disk gets the C runtime (in `/usr/include/c`), its images (in
`/usr/lib/c`) and their list too.

Line ends go as LF alone (a Windows checkout's CR LF loses its CR). Names are made lower case (`HexDump.VMA` becomes `hexdump.vma`; a `.asm` name too long for the
card loses its `.asm`: `biosinterface`). A file (source or image) over 32767 bytes, the most a BIOS file holds, is left
out, and the IDE says which (a warning in Messages, or on the Real Board Console's status line);
none is now (`screenbuffer.asm`, the largest, is about 31 KB). It types `mkdir` for each folder,
then removes the unit images an older Install /usr left in `/usr/include` (`/usr/include/images`
and every `/usr/include/folder/name.u`, found with `ls` and removed with `rm`; nothing else
there is touched, and a card without them, the usual case, gets no `rm`), then types
`receive`, and sends every file packed ([the transfer format](#the-transfer-format)),
so it needs `/bin` (Install /bin first: an older `receive`, which takes only hex, answers with its
usage, and the IDE says so). Files already there are replaced. A new sample in those folders goes
with the next Install /usr. It takes about 36 s of the board's time for 215 files, 740 KB
(755 KB of the card; `ReceiveTests`); sent as hex, file by file, fewer files took 59 s.

### The transfer format

`receive` with no argument (`Applets/Tools/receive.asm`) takes a stream of files, which Install /bin
and Install /usr send (`PackedTransfer` in `src/Hopper6502.Ui/Core`):

- Each file is its flags (`0x80` a program, `0` a data file), its path and a null, its size and
  its CRC-16 (XMODEM: polynomial `0x1021`, starting at 0; both low byte first), then its bytes
  packed with LZSS: a flag byte before every 8 items (bit 0 first; 1 = a match); a literal is the
  byte itself, a match two bytes: the distance back less one (1-4096), its low 8 bits, then its
  high 4 bits over the length less 3 (3-18). Source text packs to about 40% of its size, programs
  to about 75%.
- On the line, `0x03` (Ctrl+C), `0x04`, `0x10`, `0x11` (XON) and `0x13` (XOFF) never go raw: each
  is sent as `0x10` and the byte XOR `0x20`. A raw `0x04` ends the stream.
- The board puts each file together in RAM and checks its size and CRC before it saves it, and
  prints `saved path`. A file that does not check out (`bad data path`), a stream that ends part
  way (`cut short`) or Ctrl+C (`stopped`) saves nothing of that file (an older copy stays as it
  was); after an error `receive` reads the rest of the stream to its end (a raw `0x04`; a `.` is
  data here) and drops it, so none of it reaches the shell.
- The IDE sends one file at a time: the next only once the board prints `saved path`, then the
  `0x04` after the last. So nothing arrives while the board writes the card, and the transfer works
  even when the USB serial adapter ignores CTS (RTS/CTS is set up on both sides, but not every
  adapter honours it fast enough). After `bad data` or `save failed` the IDE sends only the `0x04`
  and stops. The line is idle while each file is saved, which costs about 8% of the time (on the
  real board add the USB round trip, a few ms, per file).

Where the time goes, in the board's cycles at 14.7456 MHz (the tests' `InstallBinAndUsrPutEveryFileOnTheCard`
prints them): the line at 115200 baud carries about 11,500 bytes a second, and that is most of it
(75% to 80%); the pauses while the board writes each file to the card are 20% to 25%; typing
commands and waiting for prompts is about 1%. Hex doubled every byte, so packing and sending bytes as they are gives 2.4 times
(/bin) and 4.5 times (/usr) the speed.

`receive path` takes one file as hex digit pairs ended by `.`, as a person can type or paste it;
it too holds the file in RAM and saves it only once the `.` arrives. Copy File to Board and Send
File to SBC use it.

Blink, the sieve, Fibo, Mandelbrot and Interface Age (`crunch`) are there in four languages,
doing the same work: `blink.c`, `sieve.c`, `mandel.c` and `crunch.c` in `/usr/src/c` (`cc sieve`),
`blink.asm`, `sieve.asm`, `fibo.asm`, `mandelbrot.asm` and `crunch.asm` in `/usr/src/asm`
(`asm sieve.asm sieve`), `blink.vma`, `sieve.vma`, `fibo.vma`, `mandel.vma` and `crunch.vma` in
`/usr/src/vasm` (`vasm sieve`); then type the name in that folder. Hopper's versions are built in the
IDE (F7) and run on the board by `hvm`. Their times are in `Benchmarks\README.md`.

### Using the applets

With Copy File to Board, the applet toolchains run on the emulated board as on the real one:

| To | Copy to the board | Then type at the prompt |
|----|-------------------|-------------------------|
| Compile and run C | `Applets\C\Samples\hello.c` | `cc hello`, then `hello` |
| Assemble and run a VM program | `Applets\VM\Samples\Hello.vma` (stays `Hello.vma`) | `vasm Hello`, then `vm Hello` (or just `Hello`) |
| Edit a file | any text file | `edit notes.txt` (Ctrl+K D saves and exits) |

`cc`, `vasm` and `vm` are in `/bin` ([above](#bin)). Each sample and tool in
`Applets\C` and `Applets\VM` is checked this way by the tests.

### The CompactFlash card (v2)

The v2 board's card is kept in a file between runs (`%AppData%\Hopper6502\CF.img` unless
**Tools → CompactFlash Card Image File…** chooses another; a new name creates a blank 32 MB card,
an existing file of any size is used as it is). The card is saved when the program stops, if it was
written, so files saved by the BIOS or by applets are there next time. **Erase CompactFlash
Card…** sets every sector to zero; the next BIOS applet gives it a file system with `/bin` again. Board Files and Copy File
to Board work on the card's file system ([FileSystem.md](FileSystem.md)).

### The real board (COM port)

**Tools → Real Board Console** turns the console area over to a real board, through its USB
serial port (115200 baud, RTS/CTS). It is offered while
nothing is emulated. While it is ticked, Registers, Call Stack and Memory are greyed and Debug's
run and step commands are off (Clock and Run Mode stay: they set what F7 builds); untick it
and the port closes and the emulator's console comes back.

1. Plug the board in, pick its **COM port** (Refresh lists them again) and press **Connect**.
   The bar also shows the version the repository's BIOS would build (`Repository BIOS 1.16`):
   compare it with the board's `system ready` line, or what `ver` prints, to see whether its EEPROM is up to date.
2. Type in the console as in Tera Term. Press Enter for the prompt (`/ $ `).
3. With the board at its prompt:
   - **Send File to SBC…** picks a file on this PC and a name for the board. It sends the
     small `receive` applet with `hex`, types `receive name` and sends the file, as Copy File to
     Board does in the emulator. The BIOS cannot send a
     file back; `cat name` shows a text file.
   - **Send Program to SBC…** picks a program's `.hex`, types `hex name` and sends it: the board gets
     the program `name`.
   - **Install /bin** builds the programs for `/bin` and installs them as Tools → Install /bin does:
     `receive` with `hex`, then the rest packed through it ([/bin](#bin)). The status line counts them.
   - **Install /usr** puts the C, VM assembly, asm and Integer BASIC sources in `/usr/src` and the units `asm` uses in `/usr/include` ([/usr](#usr)).
   - **The BIOS check**: before Install /bin and Install /usr start, the console installs
     `/bin/ver` with `hex`, runs it and reads the board's BIOS version. The programs are built for
     the repository's BIOS, and an older one can run them wrongly with no message, so an older
     board stops the install there: the status line says, for example, *The board has BIOS 1.7;
     these programs need 1.16. Burn hopper-bios-14mhz.bin (board page) first.* The emulator's
     installs are not checked (it runs the repository's BIOS).

**A Hopper program on the board** (Hopper mode): with the board at its prompt, F5, Ctrl+F5,
F10, F11 and Ctrl+F10 work as they do in the emulator, on the real board.
- **Sending:** the IDE sends `receive` with `hex`, then through it the VM to `/bin` and the program
  to the card's root (`/name`). The VM is `hvmd` and a debug build for F5; `hvm` (and `hvmf` for a
  float program) and the plain build for Ctrl+F5. It then types `hvmd /name` or `hvm /name`.
- **Debugging:** breakpoints, steps, the current line and Call Stack come from `hvmd` over the port,
  as in the emulator. Registers and Memory stay greyed: they are the emulator's.
- **Ending:** Shift+F5 ends the program, and so does its own end.
- **Keys:** what you type in the console reaches the program.

The status line shows progress and how a transfer ended. Only one program can have a COM port
open: close Tera Term first.

## Debugging

| Command | Key |
|---------|-----|
| Step Into | F11 |
| Step Over | F10 |
| Step Out | Shift+F11 |
| Run To Cursor | Ctrl+F10 |
| Toggle Breakpoint | F9 |
| Delete All Breakpoints | Ctrl+Shift+F9 |
| Go To Definition | F12 or right-click |
| Go Back | Ctrl+Backspace |
| Last Place | Ctrl+Tab |

- Breakpoints are on source lines. One on a blank line or a comment moves to the next line with
  code. They are kept between runs of the IDE, and can be set in any file the build uses,
  including the BIOS's files when an applet runs on a BIOS built from source.
- Steps go by source line. Step Over runs a method call whole; Step Out runs to the return from
  the current method. The BIOS's 1 ms timer interrupt is always stepped over.
- F10 or F11 when nothing is running starts the program and stops at its first line.
- Where the program stopped is shown by a yellow arrow and a yellow line; its file is opened if it
  is not open (a BIOS file, say).

A **Hopper program** is debugged in its own source, with the same keys. F5 builds it for debugging
(a debug build: a `LINE` before each line's code) and runs it on `hvmd`, which the IDE puts in
`/bin` beside `hvm` and `hvmf`.
- **Stops:** it stops at a breakpoint on a `.hs` line (in the program or in a unit it uses). F10,
  F11, Shift+F11 and Ctrl+F10 step and run by Hopper lines; Step Over runs a Hopper method call
  whole, and Step Out stops at the caller's next line. F10 or F11 when nothing is running stops at
  the program's first line. Break All stops it at its next line.
- **Where it is:** the status bar names the line and the method (`Breakpoint: Debug.hs line 15 in
  Hopper.`), and **Call Stack** lists the Hopper methods the program is in, newest first. Click
  a frame to see its variables in Locals.
- **Locals** (the Machine tab):
  - the selected frame's parameters, and its locals live on its line, from a local's declaration's
    line up to its block's closing brace's;
  - then the globals;
  - each with its value as Hopper writes it and its Hopper type, after Reggie-16's debugger.
    A string is in quotes (its first 60 characters), an array `[a, b, ...]` and a list `<a, b, ...>`
    (their first eight), a record `{x = 2, y = -1}`, no object `none`.
- **Watches:** type `NAME` or `NAME[i]` in the Watch box and press Enter. It is shown at each stop:
  a variable (a local first, else a global), or an array's or a list's elements from `i`. Delete
  in the list takes a watch away.
- **Registers:** shows the Hopper VM's: PC (its offset in the program's image), BP, SP, the call
  stack's depth, the image's and the globals' addresses.
- **Memory:** shows the board's memory while the program is stopped, read through `hvmd`, on a
  real board too.
- **Keys:** what you type at the console while the program runs goes to it through the debugger.
- **Without debugging:** Ctrl+F5 runs the plain build on `hvm`, with breakpoints ignored.

The debugger talks to `hvmd` over the board's serial port, as it would to a real board: Reggie-16's
machine-mode lines, the answers in frames the console does not show
([HVM.md](../Applets/Hopper/VM/Docs/HVM.md#hvmd-the-debuggers-vm)). The compiler's `.hsym` turns
what `hvmd` reports into source lines, methods and variables; their values are read from the
board's memory with `hvmd`'s `m`. Under F5 the program runs slower than under
Ctrl+F5: `hvmd` looks at what the debugger sent at every line.

## The console

Click in the Console and type: keys go to the board's serial port (115200 baud on v2;
the Console's heading says which). Enter sends CR,
the arrows, Home, End, Insert, Delete, Page Up, Page Down and F1 to F12 send the VT100 sequences
the EDIT applet reads, and Ctrl+letter sends the control character (Ctrl+C breaks).

What the board sends is drawn as on a VT100: cursor movement (`ESC[H`, `ESC[row;colH`,
`ESC[nA/B/C/D`, `ESC[nG`, `ESC[nd`), erasing (`ESC[J`, `ESC[K`), inserting and deleting lines
(`ESC[nL`, `ESC[nM`; the whole screen scrolls) and characters (`ESC[n@`, `ESC[nP`), colours,
bold, underline and inverse (`ESC[...m`; `38;5;n` and `48;5;n` with n of 0 to 15 set the
foreground and background, other 256-colour and true-colour forms are ignored), save and
restore cursor, show and hide cursor, and the cursor position report (`ESC[6n`). An APC string
(`ESC _` text `ESC \`), which `hvmd` sends the debugger, shows nothing.

While the Console has the keyboard and the board is running, the only keys the IDE keeps are
Shift+F5 (stop), Ctrl+Shift+F5 (restart) and Ctrl+Alt+Break (Break All).

Lines that scroll off the top are kept (the last 1000): turn the mouse wheel, or press
Shift+Page Up and Shift+Page Down, to read them; a note at the top right says how far back you
are, and typing returns to the live screen.

A program on the board can ask for the mouse, as in xterm: `ESC[?1000h` for clicks and the wheel,
`ESC[?1002h` for drags as well (`l` turns either off), and `ESC[?1006h` for the SGR encoding
(`ESC[<b;col;rowM` on a press and a move, ending `m` on a release; b is 0 left, 1 middle,
2 right, 64 wheel up, 65 wheel down, plus 32 for a move with the button held; without 1006
xterm's original `ESC[M` and three bytes). While it has the mouse, clicks, the wheel and drags
in the Console go to the board; hold Shift to select or scroll back as usual. A reset gives the
mouse back to the Console. While the Reggie extensions are on (below) the mouse goes as the Reggie terminal sends it instead.

Drag to select: the selection is copied to the clipboard as the button comes up (as in Tera Term),
and a key or a click clears it. **Ctrl+Shift+C** copies the selection (or the whole screen when
nothing is selected); **Ctrl+Shift+V** pastes. A **right-click** copies the selection and clears
it, or pastes when nothing is selected. Pasted text goes as typed, at
the serial port's pace, waiting while the BIOS holds RTS off; with the Reggie extensions on a line's
end goes as Enter's key and a tab as Tab's. **Shift+right-click** opens the menu: Copy, Paste and
Clear, in the emulator's console and the Real Board Console, and the line's tools, as Reggie Terminal
has them:

- **Send File…** sends a text file as typed, each line ended by CR alone whether the file has CR LF
  or LF, every other byte as it is, at the line's pace (`cat > name`, or the BIOS's hex upload). The
  status line counts what is left; **Stop Sending** drops the rest.
- **Send XMODEM…** and **Receive XMODEM…**: for a program on the board that speaks XMODEM-CRC (the BIOS
  does not): start it first, then choose the file; while it runs the board's bytes are the
  protocol's and keys are not sent; **Cancel XMODEM** ends it with two CANs. A file received ends at
  the first Ctrl+Z of the padding.
- **Log to File…** writes every byte the board sends from then on, escapes and all (offered as
  `hopper-` and the date and time), until **Stop Log** or a disconnect; **Clear Log** empties it so it
  holds only what follows. **Timestamp Log Lines** (remembered) starts each line with the local time
  its first byte arrived, to the millisecond, and two spaces (`10:56:10.974  `).

The console looks like the Reggie video card: 80 x 30 cells of 8 x 16 dots in the card's own font
(`Fonts/VIDFONT_R16.txt`, a modified version of Terminus 8 x 16 by Dimitar Zhekov under the SIL Open
Font License 1.1; its licence, `VIDFONT_R16_OFL.txt`, goes beside every build), each dot 1 to 4 of
the display's pixels square, so every dot is the same size and its edges sharp. Bold widens each
glyph a dot, underline is the cell's bottom row. The cursor is Hopper's: a bar two dots wide at the
cell's left edge, the cell's ground inverted, blinking 538 ms on and 538 ms off and shown at once
after any change. Under the screen a status line says the mode at its right, **VT100** or
**Reggie**, and **, ^C BREAK** after it while Ctrl+C goes as a BREAK. The Real Board Console keeps
its screen and mode across Disconnect and Connect, as a terminal on the desk does across a cable
pulled; the emulator's console is cleared as a run starts. The BIOS's `system ready` banner, printed
only as it starts, and RIS turn the mode off.

In the **View** menu:

- **Clear Console**: the screen blanked and its scrollback forgotten, in
  the terminal only; the board is told nothing.
- **Console Full Client Area**: the window holds the console and the menu bar, and nothing else:
  no sources, panes, notes or status. Choose it again to bring them back. It is remembered. These
  are menu items only: F12 and Shift+F12 stay the IDE's (Go To Definition), unlike Reggie Terminal's.
- **Console Larger Text** and **Console Smaller Text**: a dot of the font 1 to 4 pixels; remembered.
- **Console Phosphor**: the colour of text that names none of its own (SGR 37 and the default),
  **Green** (a P1's `#33FF33`), **Amber** (a P3's `#FFB000`) or **White** (light grey); remembered.
  Text with colours of its own keeps them.
- **Console Reggie Mode**: turns the extensions on or off by hand, as `CSI ? 82 h` and `l` do, for
  a program that turned them on before the console saw it.

### The Reggie terminal

Every console (the emulator's, the Real Board Console, the browser IDE's and the board page's) is
also the Reggie terminal of TTLSim's `Reggie16_Console.md` §4.5, version 7, as TTLSim's Reggie
Terminal is: a VT100 for every program, and more for a program that asks. The model is
`TerminalModel`, the encoders `ReggieKeys` (both in `src/Hopper6502.Ui/Core`, ported from TTLSim's
`Reggie16.Core`), so the programs that speak it see the same bytes here as there.

| The board sends | The terminal |
|---|---|
| `CSI c` (DA) | answers `CSI ? 1 ; 2 ; 82 ; 7 c` |
| `CSI ? 82 h` / `l` | turns the extensions on / off (each forgets the pairs and glyphs and turns releases and moves off) |
| `CSI ? 83 h` / `l` | Ctrl+C goes as a BREAK / as 0x03, in either mode |
| `CSI ? 84 h` / `l` | key releases on / off (only while the extensions are on) |
| `CSI ? 85 h` / `l` | the pointer's moves on / off (only while the extensions are on) |
| `CSI = f ; b m`, `CSI = f m` | Hopper's `0xRGB` foreground and background (decimal, 0 to 4095), or the foreground alone, for the cells written after; `CSI 0 m` the terminal's own back |
| `CSI = f ; b ; n m` | the same, and keeps them as pair `n` (0 to 63) |
| `CSI = n }`, or the byte 0x80 + n | pair `n`'s colours again (0x80 to 0xBF are never characters while the extensions are on) |
| `CSI = c ; r0 ; … ; r15 g` | code `c` drawn with this glyph, 16 rows of 8 dots, bit 7 the leftmost, on the screen already and after |
| `ESC c` (RIS), or the BIOS's banner `system ready` | every mode off |

The `=` sequences do nothing while the extensions are off. A channel `c` of `0xRGB` is shown as
Hopper's runtime shows it: `c << 4` when 7 or less, `(c << 4) | 0x0F` above.

| The terminal sends, with the extensions on | |
|---|---|
| a printable character with no modifier but Shift (or with AltGr) | itself |
| every other key, Enter, Backspace, Tab and Escape among them | `CSI = n k`, `n` Hopper's key value with its modifiers (Shift 0x0400, Control 0x0200, Alt 0x0100): F5 `CSI = 57347 k`, Ctrl+F5 `CSI = 57859 k`, Escape `CSI = 27 k` |
| a key going up, while asked (84) | `CSI = n u`, `n` the key alone (a letter, digit, Space or `/` its character); losing the keyboard releases every key still down |
| a press or release of the left or right button | `CSI = n ; x ; y ; u ; d ; 128 p`: `n` Click 0xE0FF or ClickRight 0xE0FD with the modifiers, the cell from 0, `u` 1 for a release, `d` 1 for the second press at the same cell within half a second |
| the wheel | `CSI = 57598 ; x ; y ; 0 ; 0 ; s p`, `s` the notches plus 128 (129 one away from you) |
| the mouse entering another cell, while asked (85) | `CSI = 57596 ; x ; y ; 0 ; 0 ; 128 p`, at most one each 50 ms, the newest cell when the mouse stops; the arrow is hidden while the console has the keyboard |

With the extensions on the mouse and the wheel are the program's: no selecting, no scrollback on
the wheel, no right-click menu (Ctrl+Shift+C and Ctrl+Shift+V still copy and paste). With them
off the keys are the VT100's above, and Ctrl+Left and Ctrl+Right send `CSI 1;5D` and `CSI 1;5C`,
Ctrl+Backspace DEL. The IDE's own keys (Shift+F5, Ctrl+Shift+F5, Ctrl+Alt+Break) stay the IDE's
in either mode. Ctrl+C as a BREAK (under `CSI ? 83 h`) goes at once, ahead of anything queued and
whatever flow control says: into the emulated 16550 as a 0 byte with LSR bit 4 (BI) set, on the
Real Board Console as the COM port's BREAK held 5 ms (in the browser, Web Serial's break signal).
The BIOS reads Ctrl+C as
0x03 and does not ask for the BREAK.

Both consoles carry the UI Automation id `RecorderConsole`: TTLSim's video Recorder finds the one
on screen by it, to zoom its copy of the IDE's window to the console ([ + ] in its controls).
In the browser (the IDE at `ide/` and the board page) the console is drawn on a canvas, so the
page keeps an empty, see-through element with the HTML id `RecorderConsole` over the emulator's
console (`ConsoleMarker`, `wwwroot/page.js`), labelled `RecorderConsole` too: Chrome and Edge give
Windows' UI Automation an element's id as its AutomationId and its label as its Name, and the
Recorder takes either. The episode names the page as it names a program: "Hopper 6502 SBC" for the board page, the
Windows IDE's "Hopper 6502 IDE (SBC v2)" for the IDE. The Recorder finds a browser window by its
tab's title.

![The EDIT applet in the console](Images/ide-edit-applet.png)

## Quick Reference

**Help → Quick Reference** (F1) shows the Hopper Assembly language (`Docs\Assembler.md`), the
BIOS system calls (`Docs\API.md`) and the console's shell (`Docs\Shell.md`: `cd`, `hex`, `mem`,
`format`, `clear`, `exit`, the programs in `/bin` and running programs) in a window: contents on the left, the
pages on the right, and a Find box. F1 in the editor opens it at the word under the cursor: a
system call (`PrintString`, or the applet's `Print.String`), a keyword (`switch`, `loop`), or a
mnemonic (the Instructions section).

## View and settings

The IDE starts in the dark version of the look. **View → Dark Mode** switches between it and the
light one; the choice is kept. **Ctrl+wheel** over an editor makes the text a point larger or
smaller (8 to 32 points) in every editor; the size is kept too. The console's own items (phosphor,
text size, Full Client Area, Reggie mode) are under [the console](#the-console).

![Dark mode](Images/ide-dark.png)

The window's place and size, the open files, recent files, breakpoints, the BIOS, card and flash
files, the board, the v2 clock and the menu choices are saved in `%AppData%\Hopper6502\Settings.json`
(**Tools → Open Settings Folder**). If the IDE hits an unexpected error it says so in Messages,
carries on, and adds the details to `crash.log` in the same folder.

## Things to check on Windows

The tests run the IDE headless on Linux; these need a person at a Windows PC:

1. **Start-up**: the splash shows, then the window opens where it was last time (move and resize it,
   close, reopen). Maximised stays maximised.
2. **Files**: File → Open, Save As and Recent Files use the Windows dialogs and remember the folder.
   Edit a file in Notepad and save it while it is open in the IDE: the IDE reloads it.
3. **Keys**: F5, Ctrl+F5, Shift+F5, F7, F9, F10, F11, Shift+F11, Ctrl+F10, F12 and Ctrl+Alt+Break
   do what the Debug menu says. Click in the Console while a program runs and press the arrows and
   F1: they go to the board, not the IDE.
4. **Speed**: run the BIOS (Ctrl+F5) and watch the status bar: about 14.00 MHz. Build NRL on the
   board (`cd /usr/src/asm`, `asm nrl.asm nrl`), type `time nrl` and compare its `real` time with
   the real board's. Tick Debug → Full Speed: the MHz figure jumps.
5. **Clipboard**: Ctrl+Shift+C in the Console copies the screen; paste a few lines of text with
   Ctrl+Shift+V at the BIOS prompt and see them arrive at the serial port's pace.
6. **Dark Mode**: a first start is dark. View → Dark Mode switches every pane, the editor and the
   menus to light and back; the choice stays after a restart.
7. **Board Files**: Save to PC writes the file where the dialog says.
8. **A ROM program**: open `tests\TestData\BoardV2\CfTest.asm`,
   choose Run Mode → ROM program and press Ctrl+F5: the Console says `CF sector 1 write and read: OK`,
   the status bar `Hopper 6502 SBC v2, 14.7456 MHz` and about 14.75 MHz. Tools → CompactFlash Card Image
   File… with a new name creates the file.
9. **A release zip**: extract it to a folder without the repository, run Hopper6502.exe, open
   Applets\Editor\edit.asm and press Ctrl+F5: EDIT appears in the Console (the IDE found the BIOS in
   the zip's BIOS folder).

## Open issues

- Breakpoints follow lines added or deleted above them while editing; when a file is reloaded
  (Reload, or a save by another editor) they keep their line numbers.
- In the browser, the emulator runs at about 12 MHz flat out in headless Chromium on a cloud
  machine, under the 16 MHz it aims for there; not yet measured on a PC (Debug → Full Speed, run
  Mandelbrot, read the MHz in the status bar).
- In the browser, at 200% screen scaling the layout came out cramped in headless Chromium
  (125% was right); not yet checked on a real high-resolution screen.
- In the browser, the Real Board Console's Connect, typing and Send File to SBC work on the real
  board; Send Program to SBC and Install /bin are not yet tried on real hardware.
- In the browser, your own files are kept in local storage, about 5 MB in all; File → Download
  All My Files (zip) is the backup.
- The Reggie terminal's BREAK on a real board (the COM port's and Web Serial's) is not yet tried on
  hardware, nor are Send File, XMODEM and logging over the Real Board Console (Send File and logging are in
  the bench script, [HopperSBCv2_Board_Proof.md](../Boards/HopperSBCv2/HopperSBCv2_Board_Proof.md)). The board page has
  the BREAK but not the menu's line tools.

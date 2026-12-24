# Shell

The v2 BIOS's shell is Unix-style, like Ken's (TTLSim's V6-Unix): lower-case commands,
case-sensitive names, programs without an extension, and the current folder in the prompt.
After reset the BIOS clears the screen, prints `system ready` with the BIOS version (`system ready 1.12`; `ver` prints it later) and the free memory
and disk space, then shows the prompt: the current folder, then ` $ `. The disk is the v2 board's CompactFlash card
(here a 32 MB card):

```
system ready 1.12
memory 54526 bytes free
disk 33389568 bytes free
/ $ cd bin
/bin $ 
```

Without a card the last line reads `disk not found`; with an unformatted one, `disk not formatted`
and the prompt is a bare ` $ `: use `format`. A path too long for the prompt shows as `? $ `.

The v3 board's BIOS (`BIOS/V3/`) keeps the earlier shell: upper case, programs as `NAME.COM`, the
prompt `> `, `DIR` and `DEL` built in, plus `FLASH`, `RX` and `TX` ([below](#flash-v3)).

## Line editing

- Letters (either case, kept as typed), digits, `.`, `-`, `/` and space are accepted.
- Leading spaces are ignored; spaces separate arguments.
- Backspace (or Delete) removes the last character. Escape sequences (arrow keys etc.) are ignored.
- Ctrl-C abandons the line.
- A line can be up to 63 characters.

After a command the shell prints the message for any error left in `LastError` (for
example `file not found`) and clears it.

## Names and paths

- A name is 1-15 of `a-z`, `A-Z`, `0-9`, `.` and `-`. `Notes.txt` and `notes.txt` are two files.
- A path is names separated by `/`. It starts at the root when it starts with `/`, else at the
  current folder. `.` is the folder itself and `..` its parent.
- No extensions are added: a program is a file with the executable flag, as on Unix.

## Built-in commands

Only what must be in the ROM is built in; everything else is a program in `/bin`.

| Command | Action |
|---------|--------|
| `cd path` | Change the current folder. `cd` alone: the root |
| `hex path` | Receive a program as Intel HEX over serial and save it as the executable `path` (`hex /bin/ls`). Asks before overwriting |
| `mem` | Show free heap and disk space |
| `format` | Erase the file system (asks y/n): writes a new file system over the card (under a second) with the folder `/bin` |
| `clear` | Clear the screen (VT100) |
| `exit` | Leave the shell: the BIOS disables interrupts and stops the CPU (`STP`) |

## Programs in /bin

The commands Ken's shell has as programs are programs here too, in `Applets/Commands/`. They go in
`/bin`: the IDE's Install /bin puts them all there, on the real board and in the emulator
([IDE.md](IDE.md#bin)); one at a time, `hex /bin/ls`.

| Program | Action |
|---------|--------|
| `ls [-l] [path]` | List a folder, sorted by name byte by byte (capitals before small letters); a folder's name has `/` after it. The names run down columns, as many as fit 79 characters, each as wide as the longest name plus two spaces. `-l`: one a line, with the length, and `x` for a program or `v` for a VM program. No dates (the board has no clock). If the heap cannot hold the folder, one a line, unsorted |
| `pwd` | Print the current folder's path |
| `ver` | Print the BIOS's version (`BIOS 1.12`), found in the banner text in the ROM: /bin's programs are built for one BIOS, so check it on a board that may have an older one |
| `mkdir [-p] path...` | Make each folder (the folder it goes in must exist). `-p`: also the folders on the way, and one that exists is no error |
| `rmdir path...` | Remove each folder: it must be empty and not the current folder |
| `rm [-r] path...` | Remove each file, or empty folder. `-r`: empty a folder first (all in it, folders too), then remove it; the root, the current folder and a folder it is in are refused (`cannot remove`) |
| `mv from to`, `mv from... folder` | Rename a file, or move files into a folder. Folders are not moved. With several files the last must be a folder (`not a directory`) |
| `cp from to`, `cp from... folder` | Copy a file (up to about 50K), or files into a folder. A copy keeps its flags. With several files the last must be a folder |
| `join out in...`, `join out -p prefix` | Save the files one after the other as `out` (a data file; each up to about 50K). `-p prefix`: the current folder's files whose names start with `prefix`, in name order. Every `in` is checked first: a missing one, a folder or `out` itself (`is the output`) stops it before `out` is touched |
| `echo [word...]` | Print the words, one space between them, then a line end |
| `touch path...` | Make each file that is not there, empty. A file that is there is left as it is (there are no times to set); a folder is refused (`is a directory`) |
| `cat path...` | Print each file |
| `more path...` | Print each file a screen at a time: after 28 lines, when there is more, `--More--` on the 29th: Enter for one more line, `q` (or `Q`, Ctrl-C, Ctrl-D) to stop, space or any other key for the next screen. A line wider than 80 characters counts as the lines it takes. Several files: each starts with its name between two lines of colons |
| `head [-n count] path...` | Print the first lines of each file: 10, or `count` (`-5` is `-n 5`) |
| `tail [-n count] path...` | Print the last lines of each file: 10, or `count` (`-5` is `-n 5`). Reads the file twice |
| `wc path...` | Count the lines, words and bytes of each file (`      3       9      45 notes`); with several files a last line of totals (`total`). A word is a run of printing characters ended by a space, tab or line end; other control characters neither start nor end one. Ken's wc has no byte count |
| `grep [-vcnilq] text path...` | Print the lines that hold the text (fixed text; case matters). `-v`: the lines that do not; `-c`: only how many; `-n`: each line's number first; `-i`: case does not matter; `-l`: only the names of the files that have such a line; `-q`: nothing, only the [exit status](#exit-status). With several files each line starts with `path:`. A line is looked at up to its first 255 characters |
| `cmp [-s] [-l] a b` | Compare two files: nothing if they are the same, else `a b differ: char 5, line 2` (counted from 1), or `EOF on a` when `a` ends first. `-l`: every byte that differs, a line each: its number 5 wide, then the two bytes in octal (`   12 141 142`); `-s`: nothing, only the [exit status](#exit-status). `a` is read into RAM: up to about 50K |
| `df` | The free space on the disk, in bytes |
| `du [-s] [-a] [path...]` | The bytes a folder uses on the disk, with all in it: each folder in it, then the folder itself, a line each: the bytes, a tab, the path (`2048`, tab, `docs`). `-s`: only the folder named; `-a`: every file too. A file takes whole 512-byte sectors, as `df` counts them. No path: `.` |
| `diskerr` | Why the last `disk error` happened (see below) |
| `xd path` | Print the file in hex, 16 bytes to a line after the offset (`0180: 4C 23 0B ...`) |
| `time command [args...]` | Run the command, then print the real time it took: `real 1.23` (seconds, to the hundredth). Printed also when the command fails (time then fails too); not after a Ctrl-C. The user LED (GPIO pin 0) is on while the command runs, off when it ends (after a Ctrl-C too). This is how the benchmarks are timed: `time sieve` |
| `man [section] name...` | Show the manual's page for each name (below) |

A program given several paths (`rm`, `rmdir`, `mkdir`, `mv`, `cp`, `touch`, `cat`, `more`, `head`, `tail`, `wc`, `grep`, `du`) reports one that fails
as `path: message` (`notes: file not found`) and goes on with the next. Options come before the
paths. `head` and `tail` start each of several files with `==> path <==`. Ken's messages
name the failure in his own words (`notes: cannot open`); here the message says why, in the
shell's words.

Ken's commands do more than the board allows. Left out here: pipes and standard input
redirection (there are none: every program reads files named on its line and writes to the
console), permissions and owners (a file has only its program and VM flags), and times
and dates (the board has no clock). The shell's line takes only letters, digits, `.`, `-`, `/` and space, so what
needs other characters is left out too: `grep`'s patterns (`^ $ * [ ] \`; the text is matched as
it is) and `tail +n`.

The tools `cc` (C: [CC.md](../Applets/C/Docs/CC.md)), `vasm`, `vm`, `vmd` (`vm` for a program too big for memory: `man vmd`), `hvm` and `hvmf` (Hopper's VM, which runs a program the IDE built: [HVM.md](../Applets/Hopper/VM/Docs/HVM.md)), `edit`, `asm` (Hopper Assembly on the board: [Asm.md](Asm.md)), `mku` (its pre-built units: [AsmUnits.md](AsmUnits.md#made-on-the-board-mku)), `int` (Integer BASIC:
[Int.md](../Applets/Int/Docs/Int.md)), `gibl` (Gordon Henderson's Tiny BASIC: [GIBL.md](../Applets/GIBL/Docs/GIBL.md)), `folio` (Folio, a language typed a function at a time: [Folio.md](../Applets/Folio/Docs/Folio.md)) and `turbo` (a Turbo Pascal 3-style menu that edits,
compiles and runs a C or Pascal program: `man turbo`) are in
`/bin` too, and `receive`: `receive path` saves what arrives on the serial port as hex digit
pairs (ended by `.`) as the file `path`; `receive` alone takes the IDE's packed stream of files
([IDE.md](IDE.md#the-transfer-format)). Either way a file is saved only once all of it has arrived
and checks out; Ctrl+C stops it and saves nothing more. The IDE sends files with it. The IDE's Install /usr puts the C samples in `/usr/src/c`, the VM assembly samples in
`/usr/src/vasm`, the benchmarks in `/usr/src/asm`, the units asm uses in `/usr/include`, their
pre-built images in `/usr/lib` ([AsmUnits.md](AsmUnits.md)) and the manual's pages in `/usr/man/man1` ([IDE.md](IDE.md#usr)).

## The manual

Every program in `/bin` has a page in the manual, and the shell's own commands are in `sh`:
`man ls`, `man sh`, `man man`. The IDE's Install /usr puts the pages in `/usr/man/man1`
(their sources are `Docs/Man/man1/name.1`); `man` finds `/usr/man/manN/name.N`, looking in
each section in turn unless one is given (`man 1 ls`).

`man` formats the page for the 80-column VT100 console: lines filled to 78 columns, literals and
names in bold, arguments underlined, headings in bold. It pages: after 28 lines `--More--` (in
reverse video) waits on the 29th; space shows the next screen, Enter one more line, `q` or Ctrl-C
stops. A name with no page gives `No manual entry for name.`

```
/ $ man pwd
PWD(1)                                                                  PWD(1)

NAME
     pwd - print the current folder

SYNOPSIS
     pwd

DESCRIPTION
     pwd prints the path of the current folder from the root: / at the root,
     /usr/src/c in a folder below it. The shell's prompt shows the same path.

SEE ALSO
     ls(1), sh(1)
/ $
```

A page is source in a subset of the Seventh Edition's `-man` macros, as on Ken (`man man` lists
them), so a page is written and changed with any editor.

## Running programs

Any other first word is a program:

1. A name without a `/` is looked for in the current folder, then in `/bin` (as Ken's shell does).
   A name with a `/` is used as written.
2. A file with the executable flag is loaded at `0x0B00` and called (with one FileLoad, straight
   from the card). A program too big for the RAM gives `out of memory` and nothing runs.
3. A file with the VM flag (written by `vasm`) runs through `vm`: the command line becomes
   `vm path ...`, and `vm` is found the same way (current folder, then `/bin`).
4. Otherwise `file not found` is printed.

When the program returns the shell re-creates the heap and closes any open file.

The program reads its arguments with the `ArgCount` / `ArgGet` system calls.
Ctrl-C or the NMI button sets the break flag, which programs poll with `IsBreak`; a program
that set a break handler (cc's and pas's do) is sent to it ([API.md](API.md#break-handler)).

### Chained commands

A program can leave the shell command lines to run when it returns, with the `Chain` call
([API.md](API.md#command-line-arguments)). A compiler can use it to hand its output to the
assembler, so one command does both:

```
/c $ cc sieve
Compiling sieve.c
Wrote sieve.asm
sieve: 512 bytes
/c $
```

The shell shows a chained line as if typed (its prompt, then the line), unless the line starts
with `@`: a quiet line runs without either, so only the program's own output shows. `cc`, `cc2`,
`asm -r` and `time` chain quiet lines (`cc` chains `@cc2 sieve.c`, which chains `@asm -d sieve.asm`:
asm deletes `sieve.asm` once `sieve` is made, unless `cc -k`).

The lines wait in a queue. A program's own lines run first, in the order it chained them, then
the lines that were waiting when it started. So a program can run another and carry on after it:
it chains `child args`, then a line that runs itself again with what it needs to finish. `time`
works this way, and its command may chain too:

```
/c $ time cc -r hello
Compiling hello.c
Wrote hello.asm
hello: 53 bytes
Hello World!
real 0.21
/c $
```

| What | Behaviour |
|------|-----------|
| Echo | The shell prints its prompt and then the line, exactly as if it had been typed, and nothing else (not for a quiet line) |
| Quiet | A line that starts with `@` (or `!`, below) gets no prompt and no echo. The `@` or `!` is dropped (not a name character, so it cannot be typed) |
| Running | The line is read as if typed: built-in commands, the current folder then `/bin`, arguments as usual |
| Order | A program's lines run in the order it chained them, ahead of the lines waiting when it started |
| Cancel | An empty line cancels the lines the program chained (not the ones it found waiting) |
| Room | 120 bytes: each line takes its length + 1. A line over 63 characters, or one that does not fit, is refused (`filename too long`) and the program's own lines are cancelled |
| Errors | A program that fails does not stop the lines after it. A program that should only run after a success is chained by the step that succeeded (`asm -r`). The next line can see the failure in the exit status (below) |
| Break | Ctrl-C or the NMI button at any time while a program runs drops the waiting lines up to the first that starts with `!`, which is kept and runs (quiet, as `@`): a program's way back after a break. Without a `!` line every waiting line goes and nothing more runs. `turbo` chains its own line back as `!turbo -r ...`; `time` chains `!time -o` last, which turns the user LED off |

### Exit status

After each command line the shell keeps its exit status in RAM at `Address.ExitStatus`
(`0x0642`, Interface/MemoryMap.asm). The next program reads it there: the status of the line
before it.

| Status | Means |
|--------|-------|
| `0x00` | Success: the line left `LastError` at 0 |
| `0x02` | `Failed`: a program failed and printed why itself. The shell prints nothing more |
| any other | The error the line left in `LastError` (a BIOS error, [Errors.md](Errors.md)), which the shell prints as usual: `file not found` for an unknown command, `out of memory`, `disk error` ... |

A program fails by returning with `LastError` not 0: a BIOS error it did not clear, or
`BIOSInterface.Failed` (`0x02`) when it has said why itself.

| Program | Fails when |
|---------|------------|
| `cc`, `cc2`, `pas` | The source is missing or does not compile, the output cannot be written, a chained line is refused |
| `asm`, `mku` | The usage is wrong, the source does not assemble, the program (or image) cannot be written, mku refuses the unit |
| `cmp` | The files differ, or one cannot be read |
| `grep` | No line was selected, or a file cannot be read |
| `time -r` | The line before it failed, so `time command` fails when its command (or the last line it chained) did |
| the shell | An unknown command, a program too big, a built-in command's error |

Other programs report their own BIOS errors as before; the `/bin` commands that print
`path: message` and go on (`rm`, `cp`, ...) leave status 0.

## HEX upload notes

- When it is ready the shell prints `send hex:`; then paste the file.
- Data records (type `00`) are saved; the end record (type `01`) finishes the file;
  other record types are ignored.
- Data records must be contiguous and start at `0x0B00` (as the assembler writes them).
- Records can hold up to 128 data bytes (16 or 32 is normal). Upper or lower case hex.
- Every record's checksum is checked. A bad record (wrong checksum, bad digit, too
  long, or not where the previous one ended) abandons the upload: nothing is saved,
  `bad hex` is printed and the rest of the upload is discarded.
- Ctrl-C abandons the upload.
- A `.` is printed as each data record arrives. Pasting at full speed is fine: RTS/CTS holds the terminal when the BIOS falls behind.

## FLASH (v3)

`FLASH` replaces the BIOS in the v3 board's flash, over the serial line:

1. Type `FLASH`. The shell prints `SEND HEX:`.
2. Paste the BIOS's Intel HEX (the IDE and the assembler write it: records for the banked part
   from `0xC000`, for the fixed part from `0xE000`, then the vectors at `0xFFFA`). Records may be
   anywhere in `0xC000`-`0xFFFF` and in any order; bytes no record gives are written as `0xFF`. A `.`
   is printed per record.
3. After the end record the shell erases the flash's `0x0C000`-`0x0FFFF` (four 4K sectors) and
   writes the 16K image there, reading every byte back. It prints `FLASHED: PRESS RESET`. The files
   are not touched.
4. Press reset: the new BIOS boots. The BIOS running until then is the RAM copy, so it is not
   disturbed while the flash is written.

A record outside `0xC000`-`0xFFFF`, a bad checksum or a bad digit gives `BAD HEX` before anything is
erased. Ctrl-C abandons the upload, also before anything is erased. A byte that does not read back
gives `FLASH ERROR`; the flash then holds a broken BIOS, so program it again with `FLASH` before
pressing reset, or in a TL866 (the flash is in a PLCC-32 socket). The image is staged in RAM at
`0x2000`-`0x5FFF`, which is free while the shell runs.

## RX and TX (v3)

Files go to and from the v3 board by **XMODEM-CRC**, in 128-byte (SOH) and 1K (STX) blocks. Tera
Term does it (File → Transfer → XMODEM → Send or Receive, with CRC and 1K), and so does the IDE's
Tools → Real Board Console (Send File to SBC, Receive File from SBC).

- `RX name` prints `RECEIVING: SEND THE FILE BY XMODEM`, then asks for blocks with `C` every 3
  seconds for a minute. Start the send. Each good block is answered with ACK; a bad one (CRC,
  block number) with NAK, and the sender sends it again. The last block's trailing `0x1A` padding
  is removed, so the file is exactly as sent unless it ended in `0x1A` bytes itself. A name
  ending in `.COM` is saved as executable. The file replaces one of that name only when the
  transfer completes.
- `TX name` prints `SENDING: RECEIVE THE FILE BY XMODEM`, then waits up to a minute for the
  receiver's `C`. It sends 1K blocks, and a last block of at most 128 bytes as a 128-byte block,
  padded with `0x1A`.
- During a transfer Ctrl-C is data, not a break. Cancel from the other end (CAN). A cancelled or
  failed transfer prints `TRANSFER FAILED` and saves nothing.
- Blocks pass through user memory (`0x0B00`-`0x12FF`), which is free while the shell runs.

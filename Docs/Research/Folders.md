# Folders and /BIN

A design for folders in the file system, with some shell commands moved out of the ROM into
applets in `/BIN`. Nothing here is built yet. The decisions are Michael's: they are the options
at the end, recommendation first.

Command names follow Ken, the V6-style Unix in the TTLSim repository
(`Ida/Samples/stage_g_disk/usr/man/man1`). Our shell upper-cases what is typed, so Ken's `ls` is
our `LS`.

## 1. What the ROM holds today

Measured with this repository's assembler (`Assembler.Assemble("BIOS/BIOS.asm")`, each board's
symbols). Bytes per unit, code and data. On v3 the file system and XMODEM are in the bank, outside
the 8K.

| Unit | v1 (EEPROM) | v2 (CF card) | v3 (flash) fixed | v3 bank |
|------|------:|------:|------:|------:|
| `File` (file system) | 1,143 | 2,206 | 401 | |
| `Disk` (HF3 file system) | | | | 1,542 |
| `Xmodem` (`RX`, `TX`) | | | | 1,063 |
| `Float` | 1,145 | 1,145 | 1,145 | |
| `BIOS` (reset, IRQ; the shell is inlined here) | 988 | 1,054 | 996 | |
| `Heap` | 746 | 746 | 746 | |
| `Long` | 494 | 494 | 494 | |
| `CFile` (`fopen` and friends) | 411 | 411 | 411 | |
| `EEPROM` / `CompactFlash` / `Flash` | 380 | 143 | 317 | |
| `Messages` (texts) | 372 | 364 | 420 | |
| `Shell` (its own methods) | 338 | 288 | 302 | |
| `Hex` | 97 | 97 | 347 | |
| `SysCalls` (table, dispatcher) | 140 | 144 | 148 | |
| `Time`, `GPIO`, `Print`, `Serial`, `Args` | 490 | 476 | 476 | |
| **Total** | **6,744** | **7,568** | **6,203** | **2,605** |
| **Free below the vectors** | **1,442** | **618** | **1,983** | **3,267** below the metadata |

`Shell.Run` (767 bytes, with the line editor, the command switch and HEX) is inlined into
`BIOS.Hopper`, so the `BIOS` row holds most of the shell.

v2 is the tight one: 618 bytes free.

## 2. Moving commands to /BIN

Measured: each command's code removed from a copy of the BIOS, then rebuilt. Add 4-7 bytes per
command for its name in the command table.

| Command | v1 saves | v2 saves | v3 saves (fixed) | Notes |
|---------|------:|------:|------:|-------|
| `DIR` (and the `FileDir` call) | 135 | 115 | 10 (+103 in the bank) | Only if the `FileDir` system call goes too. Without that, 15 |
| `DEL` | 14 | 14 | 10 | `FileDelete` stays: applets use it |
| `MEM` | 4 | 4 | 4 | The boot message uses the same code |
| `CLS` | 9 | 9 | 9 | |
| `EXIT` | 4 | 4 | 4 | |
| `HEX` | 423 | 423 | 114 | But HEX is how `/BIN` is filled: it stays |
| `RX`, `TX` (v3) | | | 38 (+1,063 in the bank) | v3's way to fill `/BIN`: they stay |

**The finding:** the built-in commands are thin. They call system calls that applets need anyway.
Moving `DIR`, `DEL`, `MEM` and `CLS` out frees about **150 bytes**, and only if `FileDir` is
replaced by a smaller call (`FileEntry`, below). That is not enough to pay for folders on its own.
v2 still fits, because it has 618 bytes free today.

### What must stay in the ROM

| Stays | Why |
|-------|-----|
| `FORMAT` | A broken or new disk must be made usable. It also makes `/BIN` |
| `HEX` | The way to put the first applets on a fresh disk (v3 also `RX`) |
| `CD` | It changes the shell's own state, as Ken's `chdir` does (a built-in in `sh`) |
| `EXIT` | Ken's `exit` is a built-in too. 4 bytes |
| `MEM` | The boot message needs the code anyway. 4 bytes to move it |
| `CLS` | 9 bytes. Not worth a disk file (option below) |
| Running a program by name or path | To run anything in `/BIN` |

### A fresh card

1. `FORMAT` makes the root and an empty `/BIN`.
2. `HEX /BIN/LS` (and the rest) uploads each applet. In the IDE: one menu command could send the
   whole set.
3. On v3, `RX /BIN/LS.COM` does the same by XMODEM.

With `/BIN` empty or broken, the ROM still has `FORMAT`, `HEX`, `CD`, `MEM`, `CLS`, `EXIT` and
running a program by path. There is no way to list files until `LS` is back (see Option 1b).

## 3. Folders on each medium

### Path syntax

- `/` separates folders. A path that starts with `/` starts at the root.
- `.` is this folder and `..` the parent. They are not stored on the disk.
- Each part is 1-13 characters (`A`-`Z`, `0`-`9`, `.`), as today.
- A whole path is at most 31 characters (`GeneralBuffer` is 32 bytes).
- The line editor accepts `/` (6 bytes).

### The current folder

- One byte in BIOS RAM (`0x06xx`): the directory entry of the current folder, 0 for the root.
- Every call that takes a name (`FileExists`, `FileStartSave`, `FileStartLoad`, `FileDelete`,
  `FileLoad`, `FileSize`, `FOpen`) resolves it from the current folder. The resolving is in one
  place (`lookUp` / `checkName`), so it is paid for once.
- Reset goes back to the root. An applet runs in the folder it was started in.

### On-disk layout (recommended: a parent byte)

Keep the one flat directory table. Each entry gets a **parent** byte: 0 = the root, else the
number of the folder's own entry plus 1. A folder is an entry with a flag bit and no data.

| Medium | Entry | Where the parent byte goes | Folder flag |
|--------|-------|----------------------------|-------------|
| v2 CF (HF2) | 32 bytes | Byte 22 (spare, zero today) | Flags bit 6 |
| v3 flash (HF3) | 32 bytes | Byte 21 (spare, zero today) | Flags bit 6 |
| v1 EEPROM (HF1) | 16 bytes | No spare byte (see Option 3) | |

**Compatibility:** the spare bytes are zero on every disk made so far, so an old v2 or v3 disk
reads as "every file in the root". No reformat. The signatures stay `HF2` and `HF3`.

The table's limits stay: 256 entries on v2, 64 on v3, 32 on v1, shared by files and folders.

### How applets find /BIN

The shell looks for a command:

1. A name with `/` in it: as written.
2. Otherwise in the current folder, then in `/BIN` (Ken: the working directory, `/bin`,
   `/usr/bin`). The root is the current folder at reset, so today's disks keep working.
3. `.COM`, then `.BIN` through `VM.COM`, as today. `VM.COM` is found the same way.

### New and changed system calls

| Call | What it does | Estimated ROM cost (v2) |
|------|--------------|------:|
| (every name call) | Resolve a path from the current folder | 90 |
| `FileEndSave` | `A = 0x40` makes a folder (start a save, end it at once). `MKDIR` uses this | 10 |
| `FileDelete` | Refuses a folder that is not empty | 30 |
| `DirChange` | `STR` = path. Sets the current folder (`CD`) | 30 |
| `DirName` | Writes the current folder's path to a buffer (`PWD`, the prompt) | 50 |
| `FileRename` | `STR` = from, `IDX` = to. Changes name and parent (`MV`) | 60 |
| `FileEntry` | Replaces `FileDir`: `A` = entry number in, name, size and flags out. `LS` prints | 45 |
| Shell: search `/BIN`, `CD`, `/` in names | | 50 |
| **Total** | | **about 365** |

These are estimates (the code is not written). On v3 most of it goes into the bank, which has
3,267 bytes free. On v2: 618 + 150 freed - 365 = about **400 bytes free** after.

**Applets:** old applets work unchanged in the current folder. CC, VASM and EDIT check that a
name is at most 13 characters, so they take a name in the current folder, not a path, until they
are changed. `Applets/System/File.asm`'s `Dir` wrapper moves to `FileEntry`.

**Speed:** running a command from `/BIN` costs one extra directory search when it is not in the
current folder. The benchmarks measure it.

## 4. The command set, compared with Ken

| Ours | Where | Ken | How ours differs |
|------|-------|-----|------------------|
| `LS [name]` | `/BIN` | `ls [-adfilrst] name...` | No options at first. One name a line with size and `*` for executables (as `DIR`), folders end in `/`. No `.` files to hide. |
| `CD dir` | ROM | `chdir dir` (`cd` too), a `sh` built-in | `CD` alone goes to the root (there is no home folder). Ken says `arg count`. |
| `PWD` | `/BIN` | `pwd` | Same. Ken walks `..`; ours asks `DirName`. |
| `MKDIR name...` | `/BIN` | `mkdir [-p] name...` | No `-p`. |
| `RMDIR dir...` | `/BIN` | `rmdir dir...` | Same: empty folders only. |
| `RM name...` | `/BIN` | `rm [-fr] name...` | Removes files and empty folders, as Ken's. No `-f` (no permissions). No `-r` at first. No wildcards (Ken's shell expands them). |
| `MV from to` | `/BIN` | `mv from... to` | One `from`. A folder may be renamed or moved (it is one byte): Ken refuses folders. Moving a folder into itself is refused. |
| `CP src dst` | `/BIN` | `cp src... dst` | One `src`. Keeps the executable flag (Ken keeps the permissions). |
| `CAT file` | `/BIN` | `cat file...` | One file, to the console (no pipes). New: we have no `TYPE` today. |
| `DF` | `/BIN` | `df` | Free disk space, the disk half of `MEM`. |
| `MEM` | ROM | none | Kept: the boot message. |
| `CLS` | ROM | none | Kept: 9 bytes. |
| `EXIT` | ROM | `exit [n]`, a `sh` built-in | No status number. |
| `FORMAT` | ROM | `mkfs` (in `/etc`) | Stays in ROM. Also makes `/BIN`. |
| `HEX name` | ROM | none | Stays: fills `/BIN` on a fresh disk. |
| `RX name` (v3) | ROM | `rx file` | Same idea. Ours is XMODEM-CRC with 1K blocks; Ken's is checksum, 128-byte blocks. |
| `TX name` (v3) | ROM | `sx file` | Ken calls it `sx`. |

### Old names

| Old | New | Proposal |
|-----|-----|----------|
| `DIR` | `LS` | Retired from the ROM. Option: a copy of `LS.COM` as `/BIN/DIR.COM` (disk space only) |
| `DEL` | `RM` | Retired from the ROM. Option: `/BIN/DEL.COM` as above |
| `TX` | `SX` | Your choice: rename to Ken's, or keep |

## 5. Options

### Option 1 (recommended): parent byte on v2 and v3, `/BIN` applets, v1 stays flat

- Folders as in section 3 on v2 and v3. Old disks work unchanged.
- `DIR` and `DEL` go; `LS`, `RM`, `MKDIR`, `RMDIR`, `MV`, `CP`, `PWD`, `CAT`, `DF` are applets
  in `/BIN`.
- `FORMAT`, `HEX`, `CD`, `MEM`, `CLS`, `EXIT` (v3 also `RX`, `TX`) stay in ROM.
- v1 has no folders: a path with `/` in it is `ILLEGAL FILENAME`, and the same applets live in
  the root. 64 KB and 32 files gain little from folders.
- Cost: about 365 bytes; v2 keeps about 400 free.

**1b (a variant):** keep `DIR` in ROM as a plain lister for when `/BIN` is broken, at 15 bytes
(the `FileDir` call stays). v2 then keeps about 300 free.

### Option 2: real subfolders (a folder is a chain of sectors full of entries)

- Like FAT or Ken: no limit on entries per folder; the root stays as today.
- Each lookup reads the folder's own sectors; `MKDIR` allocates a sector; `RMDIR` checks it.
- Estimated 700-1,000 bytes on v2. That does not fit without moving something big out of the
  ROM (`Float` is 1,145 bytes, `CFile` 411).
- Only worth it if 256 entries on a 32 MB card become a real limit.

### Option 3: v1 folders too (parent byte in the 13th name byte)

- v1 names shrink from 13 to 12 characters (8.3 still fits); byte 12 becomes the parent.
- An old v1 disk with a 13-character name would show it in a wrong folder: such a disk needs a
  check or a `FORMAT`.
- Cost on v1 about 300 bytes; v1 has 1,442 free.
- The same applets and commands on every board.

### Not recommended: folders as name prefixes

Store `BIN/LS.COM` as a plain name. Cheapest (about 120 bytes), but a path is limited to the name
field (13 on v1, 26 on v2 and v3 using the spare bytes), and an empty folder cannot exist.

## Decisions for Michael

1. Option 1, 1b, 2 or 3?
2. Retire `DIR` and `DEL`, or keep them as `/BIN` copies?
3. `TX` or Ken's `SX` on v3?
4. Show the current folder in the prompt (`/BIN> `, as Ken's `sh` does)? About 20 bytes more.

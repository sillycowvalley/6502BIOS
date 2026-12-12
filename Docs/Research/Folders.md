# Folders and /bin (v2)

A design for folders on the v2 board's CompactFlash card, with Ken's Unix-style commands as
applets in `/bin`.

**Built:** the disk (HF4), paths, the current folder, the folder system calls, `CD`, `/BIN` from
FORMAT and the shell's search of `/BIN` ([FileSystem.md](../FileSystem.md), [API.md](../API.md)).
Names are still upper case, programs still end in `.COM`, `DIR` and `DEL` are still in the ROM, and
the prompt is still `> `: the rest of this page is not built yet.

Ken is the V6-style Unix in the TTLSim repository. His manual pages are in
`Ida/Samples/stage_g_disk/usr/man/man1`.

## Decided

| Topic | Decision |
|-------|----------|
| Boards | v2 only. v1 is removed from the BIOS. v3 is for later |
| Old disks | Not kept. A new format, `FORMAT` once |
| Layout | One flat directory table with 1024 entries. Each entry names its folder |
| Names | Lower case and case-sensitive, as Ken's: `ls` and `LS` are different files |
| Executables | No `.COM`: the executable flag marks a program, as Ken's `x` bit does |
| Old commands | `DIR` and `DEL` retire. Ken's names, as applets in `/bin` |
| Prompt | The current folder, then `$`, as Ken's: `/ $`, `/bin $` |
| Line editor | Accepts `/` and `-` too |
| Stays in ROM | `format` and `hex` (and the shell's built-ins below) |
| Floats | Out of the ROM, into `Applets/System/Float.asm` (no applet but SYSTEST used them): this made room for folders |

## 1. ROM today (v2)

Measured with this repository's assembler (`Assembler.Assemble("BIOS/BIOS.asm")`, v2 symbols).

| Unit | Bytes |
|------|------:|
| `File` (file system) | 2,206 |
| `Float` | 1,145 |
| `BIOS` (reset, IRQ, and the shell, which is inlined here) | 1,054 |
| `Heap` | 746 |
| `Long` | 494 |
| `CFile` | 411 |
| `Messages` | 364 |
| `Shell` (its own methods and data) | 288 |
| `CompactFlash` | 143 |
| `SysCalls` | 144 |
| `Hex` | 97 |
| `Time`, `GPIO`, `Print`, `Serial`, `Args` | 476 |
| **Total** | **7,568** |
| **Free below the vectors** | **618** |

What leaving the ROM saves (measured by rebuilding without it):

| Leaves the ROM | Saves |
|----------------|------:|
| `DIR` and the `FileDir` call | 115 |
| `DEL` | 14 |
| Their names in the command table | 8 |

## 2. The disk (HF4)

A new signature, `HF4`. `FORMAT` writes it and makes `/bin`.

| Sector | Use |
|--------|-----|
| 0 | Header (as HF2) |
| 1-256 | Allocation table (as HF2) |
| 257-320 | Directory: 64 sectors, 16 entries each, 1024 entries |
| 321-volume end | File data |

### Directory entry (32 bytes)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 16 | Name, zero padded, 1-15 characters |
| 16 | 1 | Flags: bit 7 executable, bit 6 folder, bit 5 VM program |
| 17 | 2 | Parent: the folder's entry number + 1; 0 = the root |
| 19 | 2 | First sector (0 for an empty file or a folder) |
| 21 | 3 | Length in bytes |
| 24 | 8 | Zero (spare) |

- A name is 1-15 characters from `a`-`z`, `A`-`Z`, `0`-`9`, `.` and `-`. Ken's V6 allows 14.
- The root has no entry. `.` and `..` are not stored: the path walk does them.
- 1024 entries are shared by every file and folder on the card.

## 3. Paths

- `/` separates folders. A path starting with `/` starts at the root.
- `.` is this folder, `..` the parent (the root's parent is the root).
- The current folder is two bytes of BIOS RAM (an entry number + 1). Reset sets the root.
- Every call that takes a name resolves it from the current folder: `FileExists`,
  `FileStartSave`, `FileStartLoad`, `FileDelete`, `FileLoad`, `FileSize`, `FOpen`. The walk is in
  one place (`lookUp`), so it is paid for once.
- An applet runs in the folder it was started in.

## 4. The shell

### Finding a program

1. A name with `/` in it: run as written.
2. Otherwise the current folder, then `/bin` (Ken: the working folder, `/bin`, `/usr/bin`).
3. The file must have the executable flag. With the VM flag too, the shell runs `/bin/vm` with
   the command line `vm name ...` (today's `.BIN` rule).

### The prompt

`/bin $ `. A path too long for the prompt shows as `? $ `, as Ken's.

### Built-in commands (ROM)

| Command | Does | Ken |
|---------|------|-----|
| `cd [dir]` | Changes the current folder. Alone: the root | `chdir` / `cd`, a `sh` built-in. Alone it says `arg count` |
| `exit` | Stops the BIOS | `exit [n]`, a `sh` built-in |
| `format` | Erases the card, makes `/bin`. Asks y/n | `mkfs` |
| `hex name` | Receives Intel HEX, saves `name` as executable. How `/bin` is filled | none |
| `mem` | Free memory and disk (also the boot message) | none |
| `clear` | Clears the screen (today's `CLS`) | none |

### Applets in /bin

| Command | Does | How it differs from Ken |
|---------|------|-------------------------|
| `ls [-l] [name]` | Lists a folder. Folders end in `/`. `-l`: size, `x` for executables | Ken has `-adfilrst`, columns, dates. No dates here (no clock) |
| `pwd` | Prints the current folder | Same |
| `mkdir name...` | Makes folders | No `-p` |
| `rmdir dir...` | Removes empty folders | Same |
| `rm name...` | Removes files and empty folders | No `-f` (no permissions), no `-r` at first |
| `mv from to` | Renames a file, or moves it into a folder | One `from`. Folders are not moved or renamed, as in Ken's |
| `cp src dst` | Copies a file, keeping its flags | One `src` |
| `cat name...` | Prints files | No standard input (no pipes) |
| `df` | Free disk space | Same idea |
| `edit`, `cc`, `vasm`, `vm`, ... | Today's applets | |

No wildcards: Ken's shell expands them (`/etc/glob`); ours does not.

## 5. System calls

| Call | Change | Estimated ROM (bytes) |
|------|--------|------:|
| Name calls | Resolve a path from the current folder | 100 |
| `FileEndSave` | `A` = flags: `0x80` executable, `0x20` VM program, `0x40` makes a folder (`mkdir`) | 10 |
| `FileDelete` | Refuses a folder that is not empty | 30 |
| `FileDir` | Replaced by `FileEntry`: `A`/`ACC` = entry number in; name, flags, parent, size out. `ls` does the printing | 45 |
| `DirChange` (new) | `STR` = path: sets the current folder | 30 |
| `DirName` (new) | Writes the current folder's path into a buffer (`pwd`, the prompt) | 50 |
| `FileRename` (new) | `STR` = from, `IDX` = to: new name and parent (`mv`); files only | 60 |
| Shell | `/bin` search, `cd`, prompt, `/` and `-`, case-sensitive names | 70 |
| **Total** | | **about 395** |

Measured: the file system grew from 2,206 to 3,133 bytes, more than these estimates. With the
floats out of the ROM the v2 BIOS is 7,496 bytes, **690 bytes free**, with `DIR` and `DEL` still in.

## 6. Work this needs

| Area | Work |
|------|------|
| BIOS | HF4, paths, the calls above, the shell. Remove the v1 (EEPROM) half and `EEPROM.asm` |
| `Interface/` | The new call IDs, `FileDir` → `FileEntry`, flag bits. v1-only notes go |
| Applets | `cc`, `vasm`, `edit` and `vm` take paths and lower case, and write no `.COM` / `.BIN` (they set the flags). `Applets/System/File.asm` follows the calls. New: `ls`, `pwd`, `mkdir`, `rmdir`, `rm`, `mv`, `cp`, `cat`, `df` |
| Tests | The v1 BIOS tests move to the v2 board. `Integration.Tests` keeps the original BIOS on the emulated v1 board (frozen, unchanged) |
| IDE | Default board v2. A Tools command to send every `/bin` applet by `hex`. The emulator can start with a card that already has `/bin` |
| Docs | `BIOS.md`, `FileSystem.md`, `Shell.md`, `API.md`, `MemoryMap.md` lose v1 and describe HF4 |
| Benchmarks | Measured again on v2: one extra folder search when a program is not in the current folder |

v3 shares `Shell.asm` and `File.asm`. Until v3 work starts it keeps today's shell and HF3 under `HOPPER_V3`, and its tests stay green.

## Setting up a new card

On the board, with the IDE's Tools → Real Board Console:

1. Type `format` and answer `y`. The card gets HF4 and an empty `/bin`.
2. Use the Tools command "Install /bin". It types `hex /bin/ls`, sends `ls`'s Intel HEX, waits for
   the prompt, and does the same for every applet.
3. Each upload goes at the line speed (115200 baud, about 11,500 characters a second). Intel HEX
   is about 2.8 characters per byte, so all the applets take well under a minute.

In the emulator the card can start with `/bin` already filled, so there is nothing to do.

A PC cannot write HF4 to a card in a USB reader: Windows does not know the format, and writing a
raw card needs administrator rights. The console is the way.

## Further decisions

| Topic | Decision |
|-------|----------|
| VM programs | A flag bit in the entry (bit 5), not a magic word in the file |
| Messages | Lower case, as Ken's: `file not found`, `system ready` |
| Clear screen | `clear` (today's `CLS`) |
| Folders for programs | `/bin` only, no `/usr/bin` for now |
| v3 | Keeps today's shell and HF3 under `HOPPER_V3`, tests green, until its work starts |

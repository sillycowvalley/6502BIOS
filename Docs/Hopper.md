# Hopper on the Hopper 6502 SBC

**Status: specified, not built.** This document is the specification for Hopper on the board:
the language it takes, the virtual machine that runs it, the compiler in the IDE and the
compiler on the board. The stages in [§7](#7-stages) build it. Figures marked *estimate* are
taken from measured neighbours (today's `vm`, the original Hopper's 6502 runtime, Reggie-16's
traces) and are replaced by measurements as each stage lands.

| Decision | Choice |
|---|---|
| How Hopper runs | Bytecode on a **new VM**, an applet loaded at `0x0B00` (not native code) |
| Values and the heap | **Copy-on-write over reference counts**, no garbage collector |
| Compilers | A **C# cross-compiler in the IDE first**; the compiler on the board after it, held to the C# one byte for byte |
| The language | Reggie-16 Hopper's (`Hopper_Language.md` in the TTLSim repository, `Ida/Documentation/Hopper`) is the authority for everything kept; [§1](#1-the-language) lists what is kept, delayed and out |
| Compatibility | None: not with today's `vm`/`vasm`, not with the original Hopper's bytecode, not with Reggie-16's |

## 1. The language

The rules are Reggie-16 Hopper's: C#'s precedence, C#'s widening, every type a value, `ref` the
only sharing, checked arithmetic, faults never silent. Where this board differs, the row says so.

### 1.1 Types

| Type | State | On this board |
|---|---|---|
| `bool`, `byte`, `char`, `int`, `uint` | In | One 16-bit slot each. `char` and `byte` hold 0 to 255 |
| enum, flags | In | One slot |
| delegate | In | One slot: the method's address; 0 holds none (fault 0x0F when called) |
| `long` | In | A value in **two slots**, low word on top; never boxed |
| `float` | **Optional** | A value in two slots: IEEE single, the board's format (`Applets/System/Float.asm`), not Reggie's three-word number. A program that uses `float` needs the VM's float part ([§2.8](#28-the-optional-float-part)) |
| `string` | In | A reference: one byte a character (not Reggie's one a word) |
| `T[N]`, `T[]` | In | A reference. A `bool` array holds one byte an element |
| `<T>` lists | In | A reference, its elements in one block |
| record | In | A reference with a fixed, typed layout |
| `file`, `directory` | In | References over the BIOS's file calls; **one file open at a time** ([§1.4](#14-the-library)) |
| `<K,V>` dictionaries, pairs | **Delayed** | Back after stage 6 |
| `variant`, `type`, `typeof`, boxing | **Delayed** | Back after stage 6 |

### 1.2 Statements and declarations

| Feature | State |
|---|---|
| `program`, `unit`, `uses`, `const`, globals, methods, functions, overloads, `ref` parameters | In |
| `if`, `while`, `loop`, `for`, `switch` (on one-word values), `break`, `continue`, `return` | In |
| `foreach` over a string, an array and a list | In; over a dictionary when dictionaries come back |
| Properties (`Unit.P` read, `=` written) | In |
| The preprocessor (`#define`, `#ifdef`, `#ifndef`, `#if`, `#else`, `#endif`, `#error`) | In |
| `system;` bodies (runtime services) | In: the VM provides them ([§2.7](#27-services)) |
| `friend` | In |
| Exceptions | None in Hopper: a fault stops the program |

### 1.3 Faults

A fault stops the program, prints `fault 0xNN` and where (the method and the offset of the
instruction; the source line once a side-car is there, open issue 5) and leaves the exit status
`Failed` ([Shell.md](Shell.md#exit-status)). The codes are Reggie's (`Hopper_Language.md` §10):

| Code | Fault | Code | Fault |
|---|---|---|---|
| 0x01 | list index out of range | 0x0A | a runtime service is not provided |
| 0x02 | array index out of range | 0x0B | internal error in the VM |
| 0x04 | division by zero | 0x0C | out of memory |
| 0x05 | string index out of range | 0x0D | numeric overflow or value out of range |
| 0x06 | call stack overflow | 0x0E | user error (`Diagnostics.SetError`) |
| 0x07 | value stack overflow | 0x0F | calling a delegate that holds none |
| 0x08 | a conversion's value out of range | 0x10 | an assertion failed |
| | | 0x11 | the BIOS refused an operation the language treats as always succeeding |

0x03 (no such key) and 0x09 (variant type) come back with dictionaries and variants.

Ctrl+C or the NMI button stops a program wherever it is: the VM sets a break handler
([API.md](API.md#break-handler)), as `cc`'s and `pas`'s programs do.

### 1.4 The library

Hopper source in `Applets/Hopper/Library` (`/usr/include/hopper` on the board), a subset of
Reggie's `Hopper_Library.md`. A member is a **service** (`system;`, in the VM) only where speed or
the BIOS needs it; every other member is Hopper code compiled into the program that calls it.
The original Hopper's Minimal library worked this way, which is how its 6502 VM fitted 8K.

| Unit | Has | Services |
|---|---|---|
| `System` | Brings the value types' units, `String` and `Diagnostics` (Reggie A41); `Arguments`, `CurrentDirectory` | `ArgCount`, `ArgGet`, `DirName` |
| `IO` | `Write`, `WriteLn`, `Read`, `ReadLn`, `IsAvailable`, `IsBreak` on the serial console | The writes and reads |
| `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long` | Conversions, `ToString`, `TryParse`, `Abs`, `Min`, `Max` | `ToString` of `int`, `uint`, `long` |
| `Float` (optional) | `ToString`, `TryParse`, the functions | The arithmetic is instructions ([§2.8](#28-the-optional-float-part)) |
| `String` | `Length`, indexing, `+`, `Append`, `Substring`, `IndexOf`, `Trim`, `ToUpper` ... | `Length`, append, compare; the rest in Hopper |
| `Array`, `List` | `Count`, `Append`, `Insert`, `Remove`, `Clear`, `Contains` | The list instructions ([§2.4](#24-instructions)) |
| `Diagnostics` | `Die`, `SetError`, `Assert` | `Die` |
| `Time` | `Millis`, `Seconds`, `Delay` | `TimeMillis`, `TimeSeconds`, `TimeDelay` |
| `File`, `Directory`, `Path` | Open, read, write, exists, delete, rename, list | Over `FOpen`/`FGetC`/`FPutC`/`FRead`/`FWrite`/`FClose`, `FileExists`, `FileDelete`, `FileRename`, `FileEntry`, `DirChange`. A second open file faults 0x11 |
| `MCU` | `PinMode`, `DigitalRead`, `DigitalWrite` | `PinMode`, `PinRead`, `PinWrite` |
| `Runtime` | `Chain(line)`: a command line the shell runs after the program | `Chain` |

Out: `Screen`, `Keyboard`, `Serialize`, `Runtime.Execute` (the BIOS runs one program at a time;
`Chain` takes its place), `DateTime`, the mouse.

## 2. The virtual machine

`Applets/Hopper/vm.asm`, Hopper Assembly, in `/bin` as `vm`. It replaces today's `vm`
(`Applets/VM`); `vasm` becomes the bytecode assembler for hand-written tests (open issue 1).

### 2.1 Registers

The 6502's registers are the VM's:

| Register | Holds |
|---|---|
| Y | The low byte of the program counter |
| X | The value stack pointer (an index into the two stack pages) |
| `CODE` (ZP, 2) | The program counter's page: `CODE` + Y is the next byte |
| `BP` (ZP, 1) | The frame's base, an index into the value stack |
| `CSP` (ZP, 1) | The call stack pointer |
| `T0`-`T7` (ZP) | Handlers' scratch |

Dispatch, at the end of every handler (*estimate* 19 cycles, measured in stage 1):

```
LDA [CODE], Y       // the opcode: an even number
INY
if (Z) { INC CODEH } // the page ends (rare)
STA jump+1          // the table is page aligned
JMP [jump]          // jump: the table's address, its low byte the opcode
```

A self-modified `JMP [abs]` leaves X free for the stack pointer, which `JMP [table, X]` would not.
The program counter crosses pages freely: no 256-byte limit on a method (today's `vm` has one).

### 2.2 Stacks

| Stack | Where | Size | Holds |
|---|---|---|---|
| Value stack | Two page-aligned pages in the VM's image, `VSLO` and `VSHI`, indexed by X | 256 slots of 16 bits | Arguments, locals, temporaries. A `long` or `float` takes two slots |
| Call stack | Three pages, `CSLO`, `CSHI`, `CSBP` | 255 calls | The return address and the caller's `BP` |
| 6502 stack | Page 1 | | Handlers and the BIOS only; never the program's values |

Locals and arguments live at `BP + k`. A short form reads one as `LDA VSLO+k, Y` with `BP` in Y
(the program counter's byte kept in a ZP byte meanwhile). The limits meet Reggie's
(`Hopper_Language.md` §11): 256 values live at once, at least 127 nested calls. Overflow faults
0x06 or 0x07.

### 2.3 Values and globals

No type tags: the compiler knows every slot's type and the instructions are typed (Reggie A7).
A value is one slot (`bool`, `byte`, `char`, `int`, `uint`, enums, flags, delegates, references)
or two (`long`, `float`). Globals are an area of the program's own, after its code, reached by
absolute address (more than 256 slots of them can exist).

### 2.4 Instructions

One-byte opcodes, even numbers (128 handlers). Operands follow: a byte, a signed byte (a short
jump) or a word. The families, with the short forms the original Hopper's census asks for
(locals 0 to 7 are 82% of local accesses, constants 0 to 255 are 77% of constants pushed, jumps
within ±127 are 83% of jumps):

| Family | Instructions (provisional) |
|---|---|
| Constants | `PUSHI` word, `PUSHIB` byte, `PUSHI0`, `PUSHI1`, `PUSHIM1`, `PUSHIL` (long), `PUSHC` (a constant object) |
| Locals | `PUSHL` byte, `STL` byte, `PUSHL0`-`PUSHL7`, `STL0`-`STL7`, `INCL`, `DECL`, `PUSHLL`/`STLL` (two slots) |
| Globals | `PUSHG` word, `STG` word, `INCG`, `PUSHGL`/`STGL` |
| References | `PUSHR`/`STR` through a `ref` argument |
| Stack | `DROP`, `DROP2`, `DUP` |
| Integer arithmetic | `ADD`, `SUB`, `MUL`, `DIV`, `MOD`, `NEG` (signed, checked), `ADDU` ... `MODU` (unsigned, checked), `AND`, `OR`, `XOR`, `COM`, `SHL`, `SHR`, `ADDI` byte |
| Long arithmetic | `ADDL`, `SUBL`, `MULL`, `DIVL`, `MODL`, `NEGL`, the comparisons (calls into `System/Long.asm`) |
| Conversions | `WIDEN`, `WIDENU`, `NARROWI`, `NARROWU`, `CHK8` (checked casts) |
| Comparisons | `EQ`, `NE`, `LT`, `LE`, `GT`, `GE` and the unsigned forms, each leaving a `bool` |
| Jumps | `JMP`, `JZ`, `JNZ` (word), `JMPB`, `JZB`, `JNZB` (signed byte), the fused compare-and-jumps `JLT` ... `JNE` |
| Calls | `CALL` word (an absolute address after loading), `CALLD` (a delegate), `ENTER` byte (locals), `RET` byte (slots to drop), `RETV`, `RETL` |
| Strings | `SNEW`, `SLEN`, `SGET`, `SAPP`, `SAPPC`, `SCMP` |
| Arrays and lists | `ANEW`, `AGET`, `ASET`, `ACNT`, `LNEW`, `LGET`, `LSET`, `LAPP`, `LINS`, `LREM`, `LCNT` |
| Records | `RNEW`, `RGET` byte, `RSET` byte |
| Services | `SYS` byte (a service number), `SYSB` byte byte (with a byte argument) |
| Floats (optional part) | `ADDF`, `SUBF`, `MULF`, `DIVF`, `NEGF`, comparisons, `ITOF`, `FTOI`, `LTOF`, `FTOL` |
| Program | `HALT`, `LINE` (debug builds only) |

The fused and specialised forms beyond these are chosen in stage 6 from traces of the
benchmarks, each kept only for a measured gain. If 128 handlers are not enough, one opcode becomes
a prefix for a second table.

### 2.5 Objects, counts and copy-on-write

Every object is one block from the BIOS's heap (`MemAllocate`, `MemFree`; the VM gets an
allocator of its own only if a measurement asks for one, open issue 3):

| Offset | Holds |
|---|---|
| 0-1 | **The count**: how many holders the object has (16 bits: no wrap) |
| 2 | The type |
| 3 | The element type (arrays, lists) |
| 4- | The body |

| Type | Body |
|---|---|
| `string` | Length (2), capacity (2), the characters |
| array | Length (2), the elements at their width |
| list | Count (2), capacity (2), the elements at their width, in one block; grows by doubling |
| record | Its descriptor's address (2), the members at their width |
| `file` | Mode, position; the BIOS holds the open file |
| `directory` | The path |

- **A reference is the block's address.** Pushing, storing, passing and returning a reference
  add a holder; dropping one releases a holder.
- **An object is copied when it is about to be changed and has more than one holder**, and only
  that object: its contents are shared and counted (Reggie A22). No cycle can form, so the counts
  are the whole truth and nothing needs collecting.
- **An object goes when its count reaches 0**, releasing what it holds.
- **Constants are finished objects** in the program's constant area with a count of 1 that
  stands for the program: pushing a string literal allocates nothing, and the count never reaches
  0 (Reggie `Hopper_VM.md` §5.3).

### 2.6 Memory map

Against [MemoryMap.md](MemoryMap.md):

| Address | Contents | Size (*estimate*) |
|---|---|---|
| `0x0B00` | The VM: handlers, services, `System/Long.asm` | 9-12 KB |
| Next pages | `VSLO`, `VSHI`, `CSLO`, `CSHI`, `CSBP` | 1,280 bytes |
| Next | The program: its constants, code and globals, loaded by one `FileLoad` | A median program is about 1.6 KB |
| Then to `0xDFFF` | The heap (the BIOS's) | 37-42 KB |

| Zero page | Use |
|---|---|
| `0x59`-`0x6F` | The VM's registers ([§2.1](#21-registers)) |
| `0x70`-`0x8F` | Services' scratch |
| `ACC`, `TOP`, `NEXT`, `IDX`, `IDY`, `STR`, `M0`-`M17` | The BIOS's and `Long`/`Float`'s parameters, as for any applet |

### 2.7 Services

A `SYS` instruction's number picks a service in the VM's table. Each is a short routine over the
BIOS ([API.md](API.md)) or over the VM's own code. The BIOS calls the VM uses:

| Area | BIOS calls |
|---|---|
| Heap | `MemAllocate`, `MemAllocateRaw`, `MemFree`, `MemAvailable`, `MemMaximum` |
| Loading | `ArgCount`, `ArgGet`, `FileSize`, `FileLoad` |
| Console | `SerialWriteChar`, `SerialWaitForChar`, `SerialIsAvailable`, `IsBreak`, `PrintString`, `PrintChar`, `PrintNewLine`, `LongPrint` |
| Files | `FileExists`, `FileDelete`, `FileRename`, `FileEntry`, `DirChange`, `DirName`, `FOpen`, `FClose`, `FGetC`, `FRead`, `FPutC`, `FWrite` |
| Time, pins | `TimeMillis`, `TimeSeconds`, `TimeDelay`, `PinMode`, `PinRead`, `PinWrite` |
| Programs | `Chain`; the break handler (`Address.BreakVector`); the exit status |

A service the VM does not provide is an error at compile time (Reggie `Hopper_Language.md` §4.9).

### 2.8 The optional float part

The float instructions and `System/Float.asm` (about 4.5 KB) are a part the VM loads only for a
program that uses `float`: the program file's header says so, and the VM loads `/bin/vm.f`
into the heap and fills its handlers' entries in the dispatch table. A program without `float`
pays nothing. A program that needs the part when it is missing stops with fault 0x0A before it
starts.

### 2.9 The program file

A Hopper program is a file with the BIOS's **VM flag** (`FileEndSave` flag `0x20`), so the
shell runs `name` as `vm name` ([Shell.md](Shell.md#running-programs)).

| Part | Holds |
|---|---|
| Header | Magic `HB`, the format's version, flags (bit 0: needs the float part), the sizes of the constants, the code and the globals, the entry's offset, the number of fixups |
| Constants | Finished objects: strings, array literals, record descriptors |
| Code | Every method, one after another |
| Fixups | The offsets of the words that hold an address within the program |

The VM loads the file whole (`FileSize`, then `FileLoad` after its stacks), adds the load
address to each fixup's word, zeroes the globals and calls the entry. A call is then a `CALL` to
an absolute address: no search of a method table (the original Hopper's 6502 VM searched one at
each first call).

### 2.10 Size and speed (*estimates*)

| Part | Bytes |
|---|---:|
| Interpreter core, about 110 handlers | 4,000-5,000 |
| Counts, copy-on-write, release | 1,200-1,800 |
| Strings | 1,000-1,500 |
| Arrays, lists, records | 1,500-2,500 |
| `long` (`System/Long.asm`) | 750 |
| Loader, services, faults | 1,000-1,500 |
| **The VM** | **9,500-13,000** |
| The float part | about 4,500 |

| Benchmark (v2 board) | Assembly | C (`cc`) | Today's `vm` | Hopper VM (*estimate*) |
|---|---:|---:|---:|---:|
| BYTE sieve | 10.66 M cycles | 9.88 M | 81.7 M (7.7 x) | 32-64 M (3-6 x) |
| Fibo(16) | 0.19 M | 0.30 M | 2.04 M (11 x) | 1.2-1.7 M (6-9 x) |
| Mandelbrot | 43.2 M | 36.5 M | 84.5 M (2.0 x) | 65-110 M (1.5-2.5 x) |
| Interface Age | 29.3 M | 25.7 M | 93.8 M (3.2 x) | 75-120 M (2.5-4 x) |

Reggie's Hopper runs the sieve at 3.81 times its assembly and Fibo at 5.9 times
(`Hopper_VM.md` §8.4, §7.2). The figures in [Benchmarks/README.md](../Benchmarks/README.md)
replace these once stage 1 runs the benchmarks.

## 3. The compiler in the IDE

| Item | Where |
|---|---|
| The compiler | `src/Hopper6502.Hopper`: UI-free, C#. Entry point `HopperCompiler.Compile(path, options)` returns a `HopperResult`: the program file's bytes, messages, a line map (code offset to file and line), methods, globals and symbols |
| Its tests | `tests/Hopper6502.Hopper.Tests`: the language's rules, one probe each, compiled and checked headless |
| Running on the board | `tests/Hopper6502.Bios.Tests/HopperTests.cs`: programs compiled, copied to the card, run by the VM on the emulated board; their output and cycles checked |
| In the IDE | A `.hs` file builds with F7 and runs with Ctrl+F5 as an `.asm` file does; F5, F9, F10 and F11 debug it over its Hopper source (stage 3) |
| Library and samples | `Applets/Hopper/Library/*.hs`, `Applets/Hopper/Samples/*.hs`; the benchmarks as `Benchmarks/Sieve.hs`, `Fibo.hs`, `Mandelbrot.hs`, `NRL.hs`, `Crunch.hs` (Reggie's listings in TTLSim's `usr/src/hopper` as the start) |

It compiles in the phases the board's compiler has ([§4](#4-the-compiler-on-the-board)), so
the two can be compared pass by pass: the board's compiler must write the same program file,
byte for byte, for every sample and benchmark.

## 4. The compiler on the board

`hc` and `hc2`, Hopper Assembly, in `/bin`, built after `pas`'s pattern (`Scanner`, `Symbols`,
`Expr`, a buffered writer) and chained as `cc` chains `cc2` ([CC.md](../Applets/C/Docs/CC.md#two-programs)).
Neither is a port: Reggie's compilers are 84-100 KB of bytecode (Hopper) or need a 96 KB process
(C), and the original Hopper's ran only on the desktop.

| Pass | Does | Code (*estimate*) | Its room for tables |
|---|---|---:|---:|
| `hc NAME` | Reads the program and every unit its `uses` name, one file at a time, whole into the heap; collects the declarations (units, constants with their values, enums, records, globals, method signatures and overloads); saves them as `NAME.hsy` at a fixed address (as `cc` saves its tree, `Tree.treePage`); chains `@hc2 NAME.hs` | 12-15 KB | about 38 KB |
| `hc2 NAME.hs` | Loads `NAME.hsy` back to the same address; compiles each unit's methods against it, one method at a time, into bytecode with fixups; writes `NAME` with the VM flag; deletes `NAME.hsy` | 20-25 KB | about 28 KB |

- **No `asm` stage**: the compiler writes bytecode. `asm` takes most of `cc`'s compile time today
  (snake.c: `cc` 0.9 s, `asm` 3.7 s).
- **Two passes**, not `pas`'s one: Hopper names methods, types and constants before their
  declarations.
- `hc -r NAME` chains the program after `hc2`, as `cc -r` does; an error stops the chain, names
  `file(line)` and writes `/.turbo.err` for `turbo`.
- First limits (*estimates*, settled in stage 4): 255 methods, 255 constants, 2 KB of names, a
  unit's text up to 16 KB, a method's code up to 2 KB.

## 5. Editor, environment and debugger

| Part | State |
|---|---|
| `edit` | As it is: it edits any text |
| `turbo` | Takes `.hs` beside `.c` and `.pas`: C runs `hc`; the sign-on names Hopper |
| The IDE's debugger | Over Hopper source: `EmulatorSession` reads `CODE`, Y, X, `BP` and the call stack from the board, the line map gives the source line, a breakpoint is a patched opcode |
| `hd` on the board | A debug build of the VM with a front end (breakpoints at lines, step over and into, the globals, the frame, the call stack), reading a line map `hc2 -g` writes beside the program (`NAME.hsm`), the source shown read-only; Reggie's debugger is its VM the same way (A33) |

## 6. Where the parts come from

| Source | What it gives |
|---|---|
| Today's `vm` (`Applets/VM`) | The loader's shape, the VM flag's path through the shell, the BIOS glue, the dispatch through a page-aligned table |
| The original Hopper's 6502 VM (`sillycowvalley/hopper`, `Source/Runtime/6502`) | Its handlers as a reference (125 opcodes, the short forms, the split stack pages, the reference counts); and the Minimal library's way of keeping the VM small ([§1.4](#14-the-library)) |
| Reggie-16 Hopper (TTLSim `Ida/Documentation/Hopper`) | The language and its rules, the faults, copy-on-write, typed slots, constants as finished objects, the benchmarks' listings and their expected output |
| `pas` and `cc` | The board compiler's structure, the chaining, the tables in the heap, `/.turbo.err` |

## 7. Stages

Each stage lands as its own pull requests with its tests; each figure it gives replaces an
estimate here.

| Stage | Deliverable | Done when |
|---|---|---|
| 1. Values | The C# compiler and the new `vm`: `bool`, `byte`, `char`, `int`, `uint`, `long`, strings, arrays, constants, globals, methods, `ref`, the statements, `IO`, `Time`, `MCU`, faults, Ctrl+C | The five benchmarks build in the IDE and run on the emulated board with their output checked; their cycles are in `Benchmarks/README.md` with a 10% guard |
| 2. References | Lists, records, enums, flags, delegates, `foreach`, `File`, `Directory`, `Path`, `Runtime.Chain`; the float part | Probes for each feature in `Hopper6502.Hopper.Tests` and on the board |
| 3. The IDE | `.hs` build, run and source-level debugging in the IDE (Windows and browser) | `Hopper6502.App.Tests` drive a Hopper program to a breakpoint and step it |
| 4. The board compiler | `hc` and `hc2`; Install /usr puts the library in `/usr/include/hopper` and the samples in `/usr/src/hopper` | Every sample and benchmark compiles on the board to the same bytes as in the IDE |
| 5. The environment | `turbo` with `.hs`; `hd`; man pages `hc.1`, `hc2.1`, `vm.1`, `hd.1` | `TurboTests` compile and run a Hopper program; `hd` steps one |
| 6. Speed | Fused and specialised forms chosen from traces of the benchmarks | Each kept for a measured cycle reduction |
| Later | Dictionaries and pairs; `variant`, `type`, `typeof` | |

## 8. Open issues

1. **Today's `vm` and `vasm`.** The new `vm` takes the name and the VM flag, so the `.vma`
   samples and the VM column of [Benchmarks/README.md](../Benchmarks/README.md#the-same-work-in-three-languages)
   stop running when stage 1 lands. Proposed: `vasm` is rewritten as the assembler for the new
   bytecode (hand-written tests of the VM, as Reggie's `hbc` is), and the VM column becomes the
   Hopper column. Not yet decided.
2. **The float part's loading** ([§2.8](#28-the-optional-float-part)) against one VM that
   always carries `float` (4.5 KB more for every program). Proposed: the part; to be decided in stage 2.
3. **The heap**: the BIOS's `MemAllocate` clears every block and walks a free list; reference
   counts allocate and free often. Stage 1 measures it against a VM allocator of its own.
4. **The register plan** ([§2.1](#21-registers)): the self-modified dispatch (X for the stack)
   against `JMP [table, X]` with the stack pointer in zero page. Stage 1 measures both on the sieve
   and Fibo.
5. **Faults on the board** name the method and offset; naming the source line needs the line
   map beside the program (`NAME.hsm`, stage 5).
6. **Library units compiled every time** by `hc`/`hc2`: if a compile of a program with
   `System` is too slow, units get kept compiled images, as `asm`'s `.u` images are (Reggie A38).
7. **The board compiler's room**: if `hc2` does not fit 25 KB with its tables, a third pass
   (linking) is added, as Reggie's compilers have.

# Hopper on the Hopper 6502 SBC

**Status: stage 1 under way: the VM, vasm and the IDE's compiler are built; the benchmarks' figures are next.** This document is
the specification for Hopper on the board:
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
instruction; the source line once a side-car is there, open issue 3) and leaves the exit status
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

Hopper source in `Applets/Hopper/Source/System`, under the Hopper root `Applets/Hopper`
(`/usr/include/hopper` on the board), so Reggie's `uses "/Source/System/IO"` finds it; a subset of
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
| `Memory` | `Available`, `ReadByte`, `WriteByte`, `ReadWord`, `WriteWord` | `MemAvailable`; the reads and writes are instructions |

Built (stage 1): `System`, `IO` (not `ReadLn`), `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long` (not
`TryParse`), `String` (`Length`, indexing, `+`, `IsEmpty`, `StartsWith`, `Substring`), `Diagnostics`
(`Die`), `Time`, `MCU`, `Memory`. The rest come with stage 2.

Out: `Screen`, `Keyboard`, `Serialize`, `Runtime.Execute` (the BIOS runs one program at a time;
`Chain` takes its place), `DateTime`, the mouse.

## 2. The virtual machine

**Built** (stage 1, its first piece): `Applets/VM/VM.asm` in `/bin` as `vm`, and its assembler
`vasm`, with the IDE's assembler `src/Hopper6502.Hopper/Vasm.cs` held to it byte for byte.
[Applets/VM/Docs/VM.md](../Applets/VM/Docs/VM.md) is the reference: every instruction, the
services, the faults, the program file and vasm's language. This section gives the design and
what is still to come.

| Before | Now |
|---|---|
| `vm` ran the old `.vma` programs | `vm` runs the new bytecode: `vasm`'s programs now, the Hopper compiler's next |
| `vasm` assembled the old `.vma` | `vasm` assembles the new bytecode (the samples, and hand-written tests of the VM) |
| The VM column of [Benchmarks/README.md](../Benchmarks/README.md#the-same-work-in-three-languages) | The new VM's hand-written samples; the benchmarks in Hopper join it when the compiler lands |

### 2.1 Registers and dispatch

| Register | Holds |
|---|---|
| Y | The program counter's low byte |
| `CODEH` (ZP `0x5A`) | Its page (`CODEL`, `0x59`, is always 0): the next byte is `[CODE], Y` |
| X | The value stack's pointer |
| `BP` (ZP `0x5E`) | The frame's base, an index into the value stack |
| `CSP` (ZP `0x5F`) | The call stack's pointer |

Every handler ends with the next instruction's dispatch:

```
LDA [CODE], Y        // the opcode: an even number
INY
if (Z) { INC CODEH } // the page ends: a method may be any length
STA JVL              // the operand of a JMP [jumpTable] at TRAMP (zero page)
JMP TRAMP            // JMP [jumpTable + opcode]: the handler
```

**Measured: 22 cycles** with the 3 of a taken branch. The other plan, `TAX` and
`JMP [jumpTable, X]` (18 cycles) with the stack's pointer in zero page, costs every handler that
touches the stack a load of X (3) and every one that moves it a store (3). Counted over the
sieve's 3,044,229 instructions (2,610,457 move the stack, 100,925 more read it), that plan is
3.8 M cycles (1.7%) slower; the other samples come out the same way.

### 2.2 Stacks

| Stack | Where | Size | Holds |
|---|---|---|---|
| Value stack | `0xDA00` (low bytes) and `0xDB00` (high), indexed by X | 255 values | Arguments, locals, temporaries; a `long` takes two |
| Call stack | `0xDC00`, `0xDD00`, `0xDE00` | 255 calls | The return address and the caller's `BP` |
| 6502 stack | Page 1 | | Handlers and the BIOS only |

The pages sit at the top of RAM, `0xD900`-`0xDFFF`, which `vm` takes from the empty heap before
anything else (a block up to `0xD900`, then one from there to the top, and the first back: the
heap cuts a block from the start of the first that is large enough), so every handler addresses
them as constants. Locals and arguments live at `BP + k`. `ENTER` faults 0x07 unless 32 values
stay free above the frame; a 256th call faults 0x06.

### 2.3 Values and globals

No type tags: the instructions are typed (Reggie A7). A value is one 16-bit slot (`bool`, `byte`,
`char`, `int`, `uint`, enums, flags, delegates, objects) or two (`long`, `float`: the low word on
top). Globals are a block of their own, cleared, reached by absolute address.

### 2.4 Instructions

122 one-byte opcodes, even numbers (VM.md has the table). Built:

| Family | Instructions |
|---|---|
| Constants | `PUSHI` `PUSHIB` `PUSHI0` `PUSHI1` `PUSHIM1`, `PUSHA` (an address), `PUSHC` (a string literal) |
| Locals, globals | `PUSHL` `STL` `PUSHLL` `STLL` `INCL` `INCLU` `DECL` `DECLU`, `PUSHG` `STG` `PUSHGL` `STGL` |
| Objects | `PUSHLR` `STLR` `PUSHGR` `STGR` `DROPR` `RELL` |
| `ref` | `PUSHLA` `PUSHRL` `STRL` |
| Stack | `DROP` `DROP2` `DUP` `SWAP` |
| `int`, `uint` | `ADD` `SUB` `MUL` `DIV` `MOD` `NEG`, `ADDU` `SUBU` `MULU` `DIVU` `MODU`, `ADDI` `ADDUI`, `AND` `OR` `XOR` `COM` `NOT` `SHL` `SHR`, `CHKB` `CHK15` `CNVB`: all checked |
| Comparisons | `EQ` `NE` `LT` `LE` `GT` `GE` `LTU` `LEU` `GTU` `GEU` (a `bool`), and the compare-and-jumps `JEQ` ... `JGEU` (short) |
| Jumps, calls | `JMP` `JZ` `JNZ`, `JMPB` `JZB` `JNZB`, `CALL` `ENTER` `RET` `RET1` `RET2` |
| `long` | `ADDL` `SUBL` `MULL` `DIVL` `MODL` `NEGL`, `EQL` ... `GEL`, `WIDEN` `WIDENU` `NARROWI` `NARROWU` |
| Strings, arrays | `SLEN` `SGET` `SCAT` `SCATC` `SEQ`, `ANEW` `AGETL` `ASETL` `AGETG` `ASETG` `ACNT` |
| Services, the machine | `SYS`, `BIOS`, `PUSHZP` `STZP`, `READB` `WRITEB` `READW` `WRITEW`, `HALT` |

To come: lists, records and delegates (stage 2), the float part's instructions (stage 2), and
the fused and specialised forms chosen from traces (stage 6). The trace shows where: `PUSHL` is a
third of every sample's instructions (1,022,779 of the sieve's 3,044,229). 6 even opcodes are
free; if they are not enough, one becomes a prefix for a second table.

### 2.5 Objects, counts and copy-on-write

Every object is one block from the BIOS's heap (`MemAllocate`, cleared), or a finished object in
the program's image:

| Offset | Holds |
|---|---|
| 0-1 | **The count**: how many holders the object has (16 bits: no wrap) |
| 2 | The type: 1 a string, 2 an array |
| 3 | An array's element type: 1 bytes, 2 words |
| 4-5 | The length |
| 6- | A string: its capacity (2), its characters, a 0. An array: its elements |

- **A reference is the block's address.** Pushing a reference from a variable (`PUSHC`,
  `PUSHLR`, `PUSHGR`) adds a holder; dropping it, overwriting a variable (`STLR`, `STGR`) and
  every instruction or service that consumes an object releases one.
- **An object is copied when it is about to be changed and has more than one holder**
  (`ASETL`, `ASETG`), and the variable takes the copy (Reggie A22). No cycle can form, so the
  counts are the whole truth and nothing needs collecting.
- **An object goes when its count reaches 0.**
- **Constants are finished objects** in the image with a count of 1 that stands for the program:
  pushing a string literal allocates nothing, and it never goes (Reggie `Hopper_VM.md` §5.3).
- To come with stage 2: lists (one block, growing by doubling), records (a descriptor's address,
  then the members), and the release of what an array or list of objects holds.

### 2.6 Memory map

Against [MemoryMap.md](MemoryMap.md):

| Address | Contents | Size |
|---|---|---|
| `0x0B00` | `vm`: handlers, objects, services, `System/Long.asm`, the loader | 8,382 bytes |
| Then | The heap (the BIOS's): the program file as loaded, its globals, its objects | 32 KB and more |
| `0xD900`-`0xDFFF` | The value stack, the call stack, the handlers' page | 1,792 bytes |

| Zero page | Use |
|---|---|
| `0x59`-`0x74` | The VM's registers and handlers' scratch |
| `0x75`-`0x7F` | The services' scratch |
| `0x80`-`0x87` | The loader |
| `ACC`, `TOP`, `NEXT`, `IDX`, `IDY`, `STR`, `M0`-`M15` | The BIOS's and `Long`'s, as for any applet |

### 2.7 Services

`SYS n` runs service *n* (VM.md has the 23): writing characters, strings and numbers, numbers'
texts, reading the console, `IsBreak`, the time and `Delay`, the pins, the arguments, `Die`,
`Chain` and `MemAvailable`. The BIOS calls they use:

| Area | BIOS calls |
|---|---|
| Heap | `MemAllocate`, `MemAllocateRaw`, `MemFree`, `MemAvailable` |
| Loading | `ArgCount`, `ArgGet`, `FileSize`, `FileLoad` |
| Console | `PrintString`, `PrintChar`, `PrintNewLine`, `PrintHex`, `LongPrint`, `SerialWaitForChar`, `SerialIsAvailable`, `IsBreak` |
| Time, pins | `TimeMillis`, `TimeSeconds`, `TimeDelay`, `PinMode`, `PinRead`, `PinWrite` |
| Programs | `Chain`; the break handler (`Address.BreakVector`); the exit status |

To come with stage 2: `File`, `Directory` (`FileExists`, `FileDelete`, `FileRename`,
`FileEntry`, `DirChange`, `DirName`, `FOpen`, `FClose`, `FGetC`, `FRead`, `FPutC`, `FWrite`). A
service the VM does not provide is an error at compile time (Reggie `Hopper_Language.md` §4.9).

### 2.8 The optional float part

The float instructions and `System/Float.asm` (about 4.5 KB) are a part the VM loads only for a
program that uses `float`: the program file's flags say so, and the VM loads `/bin/vm.f` into the
heap and fills its handlers' entries in the dispatch table. A program without `float` pays
nothing. A program that needs the part when it is missing stops with fault 0x0A before it
starts. To come in stage 2.

### 2.9 The program file

A Hopper program is a file with the BIOS's **VM flag** (`FileEndSave` flag `0x20`), so the
shell runs `name` as `vm name` ([Shell.md](Shell.md#running-programs)).

| Offset | Holds |
|---|---|
| 0 | `'H' 'B'`, the version (1), flags (bit 0, to come: needs the float part) |
| 4 | The image's size, the globals' size, the entry (an image offset), the fixups' count: a word each |
| 12 | The image: constants (finished objects, tables) and code, as the source gives them |
| then | The fixups: a word each, the offset of a word in the image that holds an image offset |

`vm` loads the file whole (`FileSize`, `FileLoad`), allocates the globals (cleared), adds the
image's address to each fixup's word (an offset past the image is a global's: the globals'
address less the image's size), sets its break handler and runs from the entry. A call is then
a `CALL` to an absolute address: no search of a method table (the original Hopper's 6502 VM
searched one at each first call).

### 2.10 Size and speed

| Part | Bytes |
|---|---:|
| `vm` now: handlers, objects (strings, arrays), services, `long`, the loader | **8,382** (measured) |
| Stage 2 adds lists, records, delegates, files | 1,500-3,000 (*estimate*) |
| The float part | about 4,500 (*estimate*) |
| `vasm` | 5,459 (measured) |

The samples written by hand in vasm's language, as a compiler writes them (locals in the frame,
arrays as objects, every sum checked), built and run on the board
([Benchmarks/README.md](../Benchmarks/README.md#the-same-work-in-three-languages)):

| Benchmark (v2 board) | Assembly | C (`cc`) | The Hopper VM (measured) |
|---|---:|---:|---:|
| BYTE sieve | 10.66 M cycles | 9.88 M | **222.4 M (20.9 x)** |
| Fibo(16) | 0.19 M | 0.30 M | **2.70 M (14 x)** |
| Mandelbrot | 43.2 M | 36.5 M | **102.9 M (2.4 x)** |
| Interface Age | 29.3 M | 25.7 M | **106.7 M (3.6 x)** |

The same work compiled from Reggie's listings by the IDE's compiler (no fused forms yet):

| Benchmark (v2 board) | Compiled Hopper (measured) | Against assembly | The estimate |
|---|---:|---:|---:|
| BYTE sieve | 218.4 M | 20.5 x | 3-6 x |
| Fibo(16) | 2.34 M | 12 x | 6-9 x |
| Mandelbrot | 107.5 M | 2.5 x | 1.5-2.5 x |
| Interface Age | 115.1 M | 3.9 x | |

**Why the sieve and Fibo missed.** The estimates were taken from Reggie's Hopper (the sieve at
3.81 times its assembly, Fibo at 5.9 times, `Hopper_VM.md` §8.4, §7.2) and the old `vm`, both of
which run fused and specialised forms; this VM has none yet (stage 6), so the estimates describe
the finished VM, not stage 1's. What a plain instruction costs here, measured on the sieve:

| Cost | Cycles | Why |
|---|---:|---|
| Dispatch, every instruction | 22 | `LDA [CODE],Y`, `INY`, the page test, the trampoline's `JMP [abs]` |
| `PUSHL` / `STL` (a local) | 65 | The dispatch, the operand, `BP` added, the program counter (Y) saved and restored around the slot's index, two split-stack bytes |
| `PUSHI0`, `PUSHI` | 34, 54 | |
| `ADD` (checked) | 55 | The overflow test is 4 of them |
| A compare-and-jump (`JLE`) | 86 | Signed: the `V` fix-up |
| `ASETG` (an element stored) | 178 | The array's holders (copy-on-write), the bounds, the element's size, the address |

The sieve's inner loop, `flag[k] = false; k = k + prime;` and its test `k <= size`, is ten
instructions: `PUSHL PUSHI0 ASETG PUSHL PUSHL ADD STL PUSHL PUSHI JLE`, **732 cycles** a flag
against about 40 in assembly. Dispatch alone is 220 of them, a third; `PUSHL` a third of all the
sieve's instructions. Fibo's call is ten instructions, 730 cycles (`CALL` 95, `ENTER` 59, `RET1`
113, the test `PUSHL PUSHI1 JGTU` 167). The checks themselves (overflow, bounds, holders) are a
small part; the count of instructions is the large one. Mandelbrot's cost is `MUL` (298) and
`DIV` (465), which have no small-operand paths yet.

**The plan** (stage 6, brought forward; each form kept only for a measured cut, figures from the
v2 board):

| Step | Forms | Sieve | Fibo | Mandelbrot |
|---|---|---:|---:|---:|
| Now | | 218.4 M | 2.34 M | 107.5 M |
| 1. Room | The rare instructions (`long`'s, the machine's, `BIOS`) behind one prefix opcode, freeing about 30 one-byte opcodes for the forms below | 218 M | 2.34 M | 107.5 M |
| 2. Locals with locals and constants | `ADDLL a b` (`a = a + b`, checked), `SUBUI`/`SUBI`, compare a local with a constant and jump (`JLELI` and its family) | about 130 M | about 1.9 M | about 100 M |
| 3. Arrays | An element by a local index with the element's size known (`AGETGL`, `ASETGL`, byte and word forms), a constant stored without a push | about 80 M | | |
| 4. Calls | `ENTER` folded into `CALL` for a method of no locals; a cheaper `RET1` | | about 1.6 M | |
| 5. Multiply and divide | Small-operand paths in `MUL` and `DIV` (one operand under 256, as `Mandelbrot.asm` has) | | | about 85 M |
| **Target** | | **≤ 64 M (6 x)** | **≤ 1.7 M (9 x)** | **≤ 108 M (2.5 x), aiming at 86 M (2 x)** |

If step 3 leaves the sieve above 64 M, the next measured candidates are a two-byte opcode
dispatch kept in Y without the page test, and frames addressed without `BP` for methods with no
calls.

## 3. The compiler in the IDE

| Item | Where |
|---|---|
| The compiler | `src/Hopper6502.Hopper`: UI-free, C#. The VM's tables (`OpCode.cs`, `ProgramFile.cs`, `HeapObject.cs`), `Vasm`, and the compiler in `Compiler/`: `Lexer` (with the preprocessor), `Parser` (the syntax tree, `Syntax.cs`), `HopperCompiler` (declarations, types, code), `Emitter` (a method's code, each jump short or long as its reach needs) and `Library` (the `system;` members and their VM code). `HopperCompiler.Compile(path, options)` returns a `HopperResult`: the program file, messages, the vasm source it assembled, a line map (image offset to file and line) and the methods' offsets |
| How it compiles | Reads the program and its `uses` depth first; declares every unit; compiles the entry, then each method a call reaches (only those), into vasm source, which `Vasm` assembles |
| Its tests | `tests/Hopper6502.Hopper.Tests`: the tables against the VM's, `Vasm`, and `HopperCompilerTests`: the language's rules and refusals, one probe each, compiled headless |
| Running on the board | `tests/Hopper6502.Bios.Tests/HopperTests.cs`: programs compiled, copied to the card, run by the VM on the emulated board; their output checked, the faults, and every object back on the heap after a method's work |
| Not yet (stage 1's compiler) | Ordering strings (`<` on strings), `&` `\|` `^` `~` and shifts on `long`, property setters, indexing anything but an array variable, `ref` of a `long` or an object; each is refused with an error that says so |
| In the IDE | A `.hs` file builds with F7 and runs with Ctrl+F5 as an `.asm` file does; F5, F9, F10 and F11 debug it over its Hopper source (stage 3) |
| Library and samples | `Applets/Hopper/Source/System/*.hs`, `Applets/Hopper/Samples/*.hs`; the benchmarks as `Benchmarks/Sieve.hs`, `Fibo.hs`, `Mandelbrot.hs`, `NRL.hs`, `Crunch.hs` (Reggie's listings in TTLSim's `usr/src/hopper` as the start) |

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
| 1. Values (under way: `vm`, `vasm`, the IDE's `Vasm` and its compiler built) | The C# compiler and the new `vm`: `bool`, `byte`, `char`, `int`, `uint`, `long`, strings, arrays, constants, globals, methods, `ref`, the statements, `IO`, `Time`, `MCU`, faults, Ctrl+C | The five benchmarks build in the IDE and run on the emulated board with their output checked; their cycles are in `Benchmarks/README.md` with a 10% guard |
| 2. References | Lists, records, enums, flags, delegates, `foreach`, `File`, `Directory`, `Path`, `Runtime.Chain`; the float part | Probes for each feature in `Hopper6502.Hopper.Tests` and on the board |
| 3. The IDE | `.hs` build, run and source-level debugging in the IDE (Windows and browser) | `Hopper6502.App.Tests` drive a Hopper program to a breakpoint and step it |
| 4. The board compiler | `hc` and `hc2`; Install /usr puts the library in `/usr/include/hopper` and the samples in `/usr/src/hopper` | Every sample and benchmark compiles on the board to the same bytes as in the IDE |
| 5. The environment | `turbo` with `.hs`; `hd`; man pages `hc.1`, `hc2.1`, `vm.1`, `hd.1` | `TurboTests` compile and run a Hopper program; `hd` steps one |
| 6. Speed | Fused and specialised forms chosen from traces of the benchmarks | Each kept for a measured cycle reduction |
| Later | Dictionaries and pairs; `variant`, `type`, `typeof` | |

## 8. Open issues

1. **The heap**: the BIOS's `MemAllocate` clears every block and walks a free list; reference
   counts allocate and free often. The samples hardly allocate; stage 1 measures it on the
   compiled benchmarks (`ToString`, `+` on strings) against a VM allocator of its own.
2. **Speed** ([§2.10](#210-size-and-speed)): the compiled sieve runs at 20.5 times assembly and
   Fibo at 12, against estimates of 3-6 and 6-9; the cost is the count of instructions (a flag is
   ten of them, 732 cycles). §2.10's plan brings the fused forms forward, with measured targets
   (sieve ≤ 64 M cycles, Fibo ≤ 1.7 M, Mandelbrot ≤ 108 M).
3. **Faults on the board** name the method and offset; naming the source line needs the line
   map beside the program (`NAME.hsm`, stage 5).
4. **Library units compiled every time** by `hc`/`hc2`: if a compile of a program with
   `System` is too slow, units get kept compiled images, as `asm`'s `.u` images are (Reggie A38).
5. **The board compiler's room**: if `hc2` does not fit 25 KB with its tables, a third pass
   (linking) is added, as Reggie's compilers have.
6. **`long` arithmetic**: `MULL` keeps the low 32 bits unchecked and `DIVL` of -2147483648 by -1
   is not caught.

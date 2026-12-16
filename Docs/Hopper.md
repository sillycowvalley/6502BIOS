# Hopper on the Hopper 6502 SBC

**Status: stage 1 is built (Hopper's VM `hvm`, its assembler `hasm`, the IDE's compiler, the five benchmarks compiled and measured); stage 2 is under way: enums, flags, records, lists, delegates, `foreach`, files, folders, `Path`, `Runtime.Chain` and the float part (`hvmf`) are built.** This document is
the specification for Hopper on the board:
the language it takes, the virtual machine that runs it, the compiler in the IDE and the
compiler on the board. The stages in [§7](#7-stages) build it. Figures marked *estimate* are
taken from measured neighbours (the board's other VM, `vm`, the original Hopper's 6502 runtime, Reggie-16's
traces) and are replaced by measurements as each stage lands.

| Decision | Choice |
|---|---|
| How Hopper runs | Bytecode on **its own VM, `hvm`**, an applet loaded at `0x0B00` (not native code), beside the board's other VM (`vm`, `vasm` and `.vma`, which stay as they are) |
| Values and the heap | **Copy-on-write over reference counts**, no garbage collector |
| Compilers | A **C# cross-compiler in the IDE first**; the compiler on the board after it, held to the C# one byte for byte |
| The language | Reggie-16 Hopper's (`Hopper_Language.md` in the TTLSim repository, `Ida/Documentation/Hopper`) is the authority for everything kept; [§1](#1-the-language) lists what is kept, delayed and out |
| Compatibility | None: not with `vm`/`vasm`'s bytecode, not with the original Hopper's, not with Reggie-16's |

## 1. The language

The rules are Reggie-16 Hopper's: C#'s precedence, C#'s widening, every type a value, `ref` the
only sharing, checked arithmetic, faults never silent. Where this board differs, the row says so.

### 1.1 Types

| Type | State | On this board |
|---|---|---|
| `bool`, `byte`, `char`, `int`, `uint` | In | One 16-bit slot each. `char` and `byte` hold 0 to 255 |
| enum, flags | In (built) | One slot, a `uint`: compile-time types only; an array of them is an array of words |
| delegate | In (built) | One slot: the method's address (`PUSHA`); 0 holds none; called by `CALLI` (fault 0x0F on none); `==` and `!=` |
| `long` | In | A value in **two slots**, low word on top; never boxed |
| `float` | In (built) | A value in two slots: IEEE single, the board's format (`Applets/System/Float.asm`), not Reggie's three-word number. Literals (`1.5`, `2e-3`), `+ - * /`, the comparisons, `int`/`uint`/`byte`/`long` widen to it, a cast back goes toward zero; arrays of floats are refused (lists of them work). A program that uses `float` runs in `hvmf` ([§2.8](#28-the-optional-float-part)) |
| `string` | In | A reference: one byte a character (not Reggie's one a word) |
| `T[N]`, `T[]` | In | A reference. A `bool` array holds one byte an element |
| `<T>` lists | In (built) | A reference, its elements in one block that doubles when full; `Append`, `Insert`, `Remove`, `Clear`, `Count`, `l[i]` |
| record | In (built) | A reference with a fixed, typed layout: a slot a member, two for a `long`, at most 255 bytes |
| `file`, `directory` | In (built) | A `file` is one slot: 1 while it is the open file for reading, 2 for writing, anything else invalid; **one file open at a time** ([§1.4](#14-the-library)). A `directory` is its folder's absolute path, a string |
| `<K,V>` dictionaries, pairs | **Delayed** | Back after stage 6 |
| `variant`, `type`, `typeof`, boxing | **Delayed** | Back after stage 6 |

### 1.2 Statements and declarations

| Feature | State |
|---|---|
| `program`, `unit`, `uses`, `const`, globals, methods, functions, overloads, `ref` parameters | In |
| `if`, `while`, `loop`, `for`, `switch` (on one-word values), `break`, `continue`, `return` | In |
| `foreach` over a string, an array and a list | In (built): the collection as the loop starts, held while it runs; over a dictionary when dictionaries come back |
| Properties (`Unit.P` read, `=` written) | In: `T P { get { ... } set { ... } }`, the `set` optional and after the `get`, a method of its own taking `value`; `=`, `op=` and `++` on a property call its `set` (`op=` its `get` first). A value type's property (`s.Length`) has no `set` |
| The preprocessor (`#define`, `#ifdef`, `#ifndef`, `#if`, `#else`, `#endif`, `#error`) | In |
| `system;` bodies (runtime services) | In: the VM provides them ([§2.7](#27-services)) |
| `friend` | In |
| Exceptions | None in Hopper: a fault stops the program |

### 1.3 Faults

A fault stops the program, prints `fault 0xNN` and where (the method and the offset of the
instruction; the source line once a side-car is there, open issue 2) and leaves the exit status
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
| `System` | Brings the value types' units, `String` and `Diagnostics` (Reggie A41); `Arguments`, `CurrentDirectory` (read only) | `ArgCount`, `ArgGet`, `CurrentDirectory` |
| `IO` | `Write`, `WriteLn`, `Read`, `IsAvailable`, `IsBreak` on the serial console | The writes and reads |
| `Input` (named by the program) | `ReadLn` (a line, echoed; Backspace takes a character back), `TryParseInt`, `TryParseUInt`, `TryParseByte`, `TryParseLong` (decimal; false, and the `ref` as it was, for anything else or out of range) | None: Hopper code over `IO.Read` |
| `FloatInput` (named by the program) | `TryParseFloat` (an optional sign, digits with a point, an optional exponent `e` or `E` of up to two digits; the first nine significant digits, to within a few units in the last place; false, and the `ref` as it was, for anything else or past a float) | None: Hopper code on the float instructions |
| `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long` | Conversions, `ToString`, `Abs`, `Min`, `Max` (`TryParse` is `Input`'s; a float's `FloatInput`'s) | `ToString` of `int`, `uint`, `long` |
| `Float` | `ToString` (6 digits, the final zeros dropped; or with the digits given), `Pi`, `Abs`, `Min`, `Max`, `Sqrt`, `Radians`, `Degrees` | `FloatToString`; the arithmetic is instructions ([§2.8](#28-the-optional-float-part)) |
| `String` | `Length`, indexing, `+`, `IsEmpty`, `StartsWith` (a `char`), `Substring` | `Length`, append, compare; the rest in Hopper |
| `Text` (named by the program) | String's further members, called with the unit's name: `StartsWith` (a string), `EndsWith`, `IndexOf` (a char from a place, a char, a string: `bool` and a `ref uint`), `Contains`, `Trim`, `TrimLeft`, `TrimRight`, `ToUpper`, `ToLower`, `Replace` (chars or strings), `Compare` (ordinal) | None: Hopper code, 14 to 126 bytes each |
| `Array`, `List` | `Count`, `Append`, `Insert`, `Remove`, `Clear`, `Contains` | The list instructions ([§2.4](#24-instructions)) |
| `Diagnostics` | `Die`, `SetError`, `Assert` | `Die` |
| `Time` | `Millis`, `Seconds`, `Delay` | `TimeMillis`, `TimeSeconds`, `TimeDelay` |
| `File`, `Directory`, `Path` | `File`: `Exists`, `Delete`, `GetSize`, `Rename`, `Open`, `Create`, `IsValid`, `Read`, `ReadLine`, `Append`, `Flush`. `Directory`: `Exists`, `Create`, `Delete`, `Open`, `IsValid`, `GetFileCount`, `GetDirectoryCount`, `GetFile`, `GetDirectory`. `Path`: `GetFileName`, `GetDirectoryName`, `Combine`, `GetExtension` (all Hopper code) | 17 services over `FOpen`/`FGetC`/`FPutC`/`FWrite`/`FClose`, `FileExists`, `FileDelete`, `FileSize`, `FileRename`, `FileStartSave`/`FileEndSave`, `FileEntry`, `DirName`. A second open file faults 0x11 |
| `FileText` (named by the program) | `ReadAllText`, `ReadAllLines` (a list; "" and none for a missing file), `WriteAllText`, `WriteAllLines` (false if the file could not be made): Reggie's `TryReadAllText` and kin, which take a `ref string` (not supported yet) | None: Hopper code over `File` |
| `Trig` (named by the program) | `Sin`, `Cos` (radians), `ATan2(y, x)` (-pi to pi): Reggie's `Float.Sin`, `Cos`, `ATan2`, within 2e-6 of .NET's single, about 3 ms a call | None: Hopper code on the float instructions |
| `MCU` | `PinMode`, `DigitalRead`, `DigitalWrite` | `PinMode`, `PinRead`, `PinWrite` |
| `Runtime` | `Chain(line)`: a command line the shell runs after the program | `Chain` |
| `Memory` | `Available`, `ReadByte`, `WriteByte`, `ReadWord`, `WriteWord` | `MemAvailable`; the reads and writes are instructions |

Built (stage 1): `System`, `IO`, `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long`, `String` (`Length`, indexing, `+`, `IsEmpty`, `StartsWith`, `Substring`), `Diagnostics`
(`Die`), `Time`, `MCU`, `Memory`. Built (stage 2): `File`, `Directory`, `Path`, `Runtime` (`Chain`),
`System.Arguments` and `System.CurrentDirectory`.

**Opt-in units.** The board's compiler reads every unit a program uses on every compile, and
`System` brings the value types and `String`, so a member added there costs every program's
compile, used or not. Members beyond the first set therefore go in units a program names itself,
called with the unit's name: `Input` has Reggie's `IO.ReadLn` and the value types' `TryParse`
(as `Input.ReadLn()`, `Input.TryParseInt(text, ref n)`: overloads that differ only in a `ref`'s
type would be ambiguous), `FloatInput` the float's (`FloatInput.TryParseFloat(text, ref f)`), and
`Text` has the rest of Reggie's `String` (as `Text.Trim(s)`: a dot call on a string looks in
`String` only), `FileText` the whole-file members and `Trig` the float's `Sin`, `Cos` and `ATan2`.
A program that does not name them compiles as before. Naming `Input` costs a small program's
compile about 0.5 M cycles (4%), `FloatInput` about 1.7 M more.

Where the files differ from Reggie's (`Hopper_Library.md` §3.19-3.20): the BIOS has one `FILE*`,
so **one file is open at a time** and a second `Open` or `Create` faults 0x11. A reader closes at
its end; `Flush` closes a writer (the handle is invalid after it); a file left open is closed when
the program ends, however it ends. The members take the handle as a value, not `ref` (a program
written `f.Read()` reads the same). `Directory.Create` makes one folder (its parent must exist), a
listing is in the order the card holds its entries, and `GetFile` or `GetDirectory` past the last
answer `""` (Hopper's answer). `CurrentDirectory` cannot be set (the VM has no service for it).
`File.Read(f, position)`, `Read(f, ref data, size)` and Reggie's `stat` members are not provided;
the whole-file members are `FileText`'s.

Out: `Screen`, `Keyboard`, `Serialize`, `Runtime.Execute` (the BIOS runs one program at a time;
`Chain` takes its place), `DateTime`, the mouse.

## 2. The virtual machine

**Built** (stage 1): `Applets/Hopper/VM/hvm.asm` in `/bin` as `hvm`, and its assembler `hasm`
(`hasm.asm`, which reads Hopper bytecode source, `.hsa`), with the IDE's assembler
`src/Hopper6502.Hopper/Hasm.cs` held to it byte for byte.
[Applets/Hopper/VM/Docs/HVM.md](../Applets/Hopper/VM/Docs/HVM.md) is the reference: every
instruction, the services, the faults, the program file and hasm's language. This section gives
the design and what is still to come.

The board's first VM stays beside it, unchanged: `vm` runs `vasm`'s programs, assembled from
`.vma` ([VMOverview.md](../Applets/VM/Docs/VMOverview.md)). The two share nothing but the BIOS:
each is its own applet with its own bytecode, and a program built for one does not run on the
other.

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

The pages sit at the top of RAM, `0xD900`-`0xDFFF`, which `hvm` takes from the empty heap before
anything else (a block up to `0xD900`, then one from there to the top, and the first back: the
heap cuts a block from the start of the first that is large enough), so every handler addresses
them as constants. Locals and arguments live at `BP + k`. `ENTER` faults 0x07 unless 32 values
stay free above the frame; a 256th call faults 0x06.

### 2.3 Values and globals

No type tags: the instructions are typed (Reggie A7). A value is one 16-bit slot (`bool`, `byte`,
`char`, `int`, `uint`, enums, flags, delegates, objects) or two (`long`, `float`: the low word on
top). Globals are a block of their own, cleared, reached by absolute address.

### 2.4 Instructions

123 one-byte opcodes, even numbers, and 44 more behind the prefix `EXT` (the `long` instructions,
`BIOS`, the machine's, the records', the lists', `CALLI`, `SCMP` and the two-slot `ref`'s, which programs use less); HVM.md has the tables. Built:

| Family | Instructions |
|---|---|
| Constants | `PUSHI` `PUSHIB` `PUSHI0` `PUSHI1` `PUSHIM1`, `PUSHA` (an address), `PUSHC` (a string literal) |
| Locals, globals | `PUSHL` `STL` `PUSHLL` `STLL` `INCL` `INCLU` `DECL` `DECLU`, `PUSHG` `STG` `PUSHGL` `STGL` |
| Objects | `PUSHLR` `STLR` `PUSHGR` `STGR` `DROPR` `RELL` |
| `ref` | `PUSHLA` `PUSHRL` `STRL`; `PUSHRLL` `STRLL` (a `long` or `float`, behind `EXT`) |
| Stack | `DROP` `DROP2` `DUP` `SWAP` |
| `int`, `uint` | `ADD` `SUB` `MUL` `DIV` `MOD` `NEG`, `ADDU` `SUBU` `MULU` `DIVU` `MODU`, `ADDI` `ADDUI`, `AND` `OR` `XOR` `COM` `NOT` `SHL` `SHR`, `CHKB` `CHK15` `CNVB`: all checked |
| Comparisons | `EQ` `NE` `LT` `LE` `GT` `GE` `LTU` `LEU` `GTU` `GEU` (a `bool`), and the compare-and-jumps `JEQ` ... `JGEU` (short) |
| Fused forms | A local against a constant, compared and jumped on (`JEQLI` ... `JGEULI`); `ADDLL` `ADDULL` (a local += a local); `PUSHL2`; `MULLL` `DIVLL` (two locals multiplied, divided); `DIVIB` (divided by a byte); `INCJLELI` (a for loop's `i++` and `i <= n` together, the test turned to the top); `SUBI` `SUBUI`; `PADDI` `PADDUI` `PSUBI` `PSUBUI` (a local ± a byte, pushed); an element by a local index (`AGETGL` `ASETGL` `AGETLL` `ASETLL`) |
| Jumps, calls | `JMP` `JZ` `JNZ`, `JMPB` `JZB` `JNZB`, `CALL` `ENTER` `RET` `RET1` `RET2`; `CALLI` (a delegate, behind `EXT`) |
| `long` (behind `EXT`) | `ADDL` `SUBL` `MULL` `DIVL` `MODL` `NEGL`, `EQL` ... `GEL`, `WIDEN` `WIDENU` `NARROWI` `NARROWU`, `ANDL` `ORL` `XORL` `COML` `SHLL` `SHRL` |
| Strings, arrays | `SLEN` `SGET` `SCAT` `SCATC` `SEQ`, `SCMP` (ordering, behind `EXT`), `ANEW` `AGETL` `ASETL` `AGETG` `ASETG` `ACNT` |
| Records (behind `EXT`) | `RNEW` `RGET` `RSETL` `RSETG` |
| Lists (behind `EXT`) | `LNEW` `LGET` `LSET` `LAPP` `LINS` `LREM` `LCLR` (and `ACNT` for `Count`) |
| Services, the machine | `SYS`, `HALT`; behind `EXT`: `BIOS`, `PUSHZP` `STZP`, `READB` `WRITEB` `READW` `WRITEW` |

| Floats (behind `EXT`, `hvmf` only) | `FADD` `FSUB` `FMUL` `FDIV` `FNEG`, `FEQ` `FNE` `FLT` `FLE` `FGT` `FGE`, `FFROML` `FTOL`; `FADDL` `FSUBL` `FMULL` (the top and a `float` local: `PUSHLL` and the operation in one) |

`EXT` has room for 67 more; one one-byte opcode is free.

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
- The heap is the BIOS's (`MemAllocate`, which clears each block and walks a free list): measured
  on the compiled benchmarks, every instruction that allocates (`+` on strings, `ToString`) costs
  Interface Age 1.2 M of its 72.0 M cycles (1.7%), the allocation included, and the sieve, Fibo and
  Mandelbrot allocate a handful of times, so the VM has no allocator of its own.
- A record is an object of type 3: its descriptor's address (a table in the image: the slots,
  then each slot's kind, a word, a `long`'s half or an object), then its members, 2 bytes a slot.
  The compiler makes a record type's default with `RNEW`, or with a constructor it writes when a
  member is an object (each such member at its own default). `RGET`, `RSETL` and `RSETG` read and
  write a member; a write to a record something else holds copies it first, its object members
  gaining a holder, and a record that goes lets go of them. A write that reaches through a member
  (`r.a.b = e`, `r.cells[i] = e`) goes through a hidden local: the member copied out, changed, and
  stored back.
- A list is an object of type 4: its elements' kind (1 words, 2 longs, 3 objects), its length and
  its capacity, then its elements (2 bytes each, 4 for a long). It starts with room for 4 and moves
  to a block twice as large when full. The changes (`Append`, `Insert`, `Remove`, `Clear`, `l[i] = e`)
  reach it through a reference to its variable, since a change can move it; a change to a list
  something else holds copies it first, its object elements gaining a holder; a list that goes
  lets go of them. `l[i]` reads an element, `Count` the length; an index outside faults 0x01.

### 2.6 Memory map

Against [MemoryMap.md](MemoryMap.md):

| Address | Contents | Size |
|---|---|---|
| `0x0B00` | `hvm`: handlers, objects, services, `System/Long.asm`, the loader (`hvmf`: and `System/Float.asm`) | 14,688 bytes (`hvmf` 18,701) |
| Then | The heap (the BIOS's): the program file as loaded, its globals, its objects | 32 KB and more |
| `0xD900`-`0xDFFF` | `EXT`'s handlers (after the block's header), the value stack, the call stack, the handlers' page | 1,792 bytes |

| Zero page | Use |
|---|---|
| `0x59`-`0x74` | The VM's registers and handlers' scratch |
| `0x75`-`0x7F` | The services' scratch |
| `0x80`-`0x87` | The loader; then `0x85`-`0x87` `EXT`'s trampoline |
| `ACC`, `TOP`, `NEXT`, `IDX`, `IDY`, `STR`, `M0`-`M15` | The BIOS's and `Long`'s, as for any applet |

### 2.7 Services

`SYS n` runs service *n* (HVM.md has the 40): writing characters, strings and numbers, numbers'
texts, reading the console, `IsBreak`, the time and `Delay`, the pins, the arguments, `Die`,
`Chain` and `MemAvailable`. The BIOS calls they use:

| Area | BIOS calls |
|---|---|
| Heap | `MemAllocate`, `MemAllocateRaw`, `MemFree`, `MemAvailable` |
| Loading | `ArgCount`, `ArgGet`, `FileSize`, `FileLoad` |
| Console | `PrintString`, `PrintChar`, `PrintNewLine`, `PrintHex`, `LongPrint`, `SerialWaitForChar`, `SerialIsAvailable`, `IsBreak` |
| Time, pins | `TimeMillis`, `TimeSeconds`, `TimeDelay`, `PinMode`, `PinRead`, `PinWrite` |
| Programs | `Chain`; the break handler (`Address.BreakVector`); the exit status |

Files and folders (stage 2): `FOpen`, `FClose`, `FGetC`, `FPutC`, `FWrite`, `FileExists`,
`FileDelete`, `FileSize`, `FileRename`, `FileStartSave`, `FileEndSave`, `FileEntry`, `DirName`. A
service the VM does not provide is an error at compile time (Reggie `Hopper_Language.md` §4.9).

### 2.8 The optional float part

The float instructions, the `FloatToString` service and `System/Float.asm` (with its faster
`FloatAdd` and `FloatMul`, as `cc` links them, unchanged) are built into a second VM, **`hvmf`**
(`Applets/Hopper/VM/hvmf.asm`: the same `Loader.asm` with `FLOAT` defined), 3.8 KB larger than `hvm`. A
program that uses a float instruction or service has bit 0 of its flags set (`hasm` and the
IDE's compiler set it); `hvm` hands it to `hvmf` by chaining `@hvmf` and the same arguments, so it
runs by its name alone, at the cost of a second VM start. A program without `float` pays nothing
(`hvm` grows by 114 bytes: the float instructions' empty entries and the hand-off). The name is
`hvmf`, not `hvm.f`: a program in `/bin` is named with letters and digits.

Where it differs from Reggie's `Float` (`Hopper_Library.md` §3.8): the number is IEEE single
(about 7 digits, infinity and NaN, no fault on overflow or on a division by zero); `ToString`
writes fixed point with up to 6 digits (never an exponent), and `ToString(digits)` exactly that
many. `TryParse` is `FloatInput.TryParseFloat`; `Sin`, `Cos` and `ATan2` are `Trig`'s.

### 2.9 The program file

A Hopper program is a file with the BIOS's **VM flag** (`FileEndSave` flag `0x20`), as `vm`'s
programs are, so the shell runs `name` as `vm name` ([Shell.md](Shell.md#running-programs)); `vm`
sees the header's `'H' 'B'` and hands it to `hvm` by chaining `@hvm name` and its arguments, which
the shell runs, unseen, once `vm` returns. `hvm name` runs it directly.

| Offset | Holds |
|---|---|
| 0 | `'H' 'B'`, the version (1), flags (bit 0: uses the float part, `hvmf`) |
| 4 | The image's size, the globals' size, the entry (an image offset), the fixups' count: a word each |
| 12 | The image: constants (finished objects, tables) and code, as the source gives them |
| then | The fixups: a word each, the offset of a word in the image that holds an image offset |

`hvm` loads the file whole (`FileSize`, `FileLoad`), allocates the globals (cleared), adds the
image's address to each fixup's word (an offset past the image is a global's: the globals'
address less the image's size), sets its break handler and runs from the entry. A call is then
a `CALL` to an absolute address: no search of a method table (the original Hopper's 6502 VM
searched one at each first call).

### 2.10 Size and speed

| Part | Bytes |
|---|---:|
| `hvm` now: handlers (with the fused forms), objects (strings, arrays, records, lists), services (files and folders among them), `long`, the loader | **14,688** (measured) |
| `hvmf`: `hvm` and the float part | **18,701** (measured) |
| `hasm` | 5,917 (measured) |

The samples written by hand in hasm's language (`Applets/Hopper/VM/Samples/*.hsa`), as a compiler writes them (locals in the frame,
arrays as objects, every sum checked), built and run on the board
([Benchmarks/README.md](../Benchmarks/README.md#the-same-work-in-three-languages)):

| Benchmark (v2 board) | Assembly | C (`cc`) | The Hopper VM (measured) |
|---|---:|---:|---:|
| BYTE sieve | 10.66 M cycles | 9.88 M | **217.9 M (20.4 x)** |
| Fibo(16) | 0.19 M | 0.30 M | **2.72 M (14 x)** |
| Mandelbrot | 43.2 M | 36.5 M | **98.0 M (2.3 x)** |
| Interface Age | 29.3 M | 25.7 M | **90.2 M (3.1 x)** |

The same work compiled from Reggie's listings by the IDE's compiler, which uses the fused forms
([§2.4](#24-instructions)); `MUL` takes an 8-bit path that stops when the multiplier runs out, and
`DIV` 8 passes when the dividend's high byte is under the divisor or the divisor is 256 or more
(a divisor under 256 in 8 unrolled steps a byte, the quotient's bits rotated in as the dividend's leave):

| Benchmark (v2 board) | Compiled Hopper (measured) | Against assembly |
|---|---:|---:|
| BYTE sieve | 136.2 M | 12.8 x |
| Fibo(16) | 1.91 M | 9.9 x |
| Mandelbrot | 85.5 M | 2.0 x |
| Interface Age | 72.0 M | 2.5 x |
| NRL | 5.77 M | |

Without the fused forms and the faster `MUL` and `DIV` they were 218.4 M, 2.34 M, 107.5 M,
115.1 M and 6.84 M.

**Why the sieve is at 13 times assembly.** Reggie's Hopper runs it at 3.81 times its assembly
(`Hopper_VM.md` §8.4) on its own machine, and `vm` runs `Sieve.vma` through unchecked pointer
forms. Here the sieve's inner loop,
`flag[k] = false; k = k + prime;` and its test `k <= size`, is four instructions, about 430
cycles a flag against about 40 in assembly:

| Instruction | Cycles | Where they go |
|---|---:|---|
| `PUSHI0` | 34 | The dispatch (21 of every instruction: `LDA [CODE],Y`, `INY`, the page test, the trampoline's `JMP [abs]`) and a push to the split 16-bit stack |
| `ASETGL flag k` | 189 | Three operand bytes (about 9 cycles each), the array's holders (copy-on-write), the bounds (fault 0x02), the element's size, its address, the store |
| `ADDLL k prime` | 103 | Two operands, both slots from `BP`, the add, the overflow test |
| `JLELI k 8190 L` | 106 | Four operand bytes, the signed compare, the jump |

With dispatch and operand fetches as they are, split stacks and every element checked, a flag
cannot cost much under 300 cycles: about 10 times assembly. Faster would need unchecked pointer
forms for arrays (no fault 0x02, no copy-on-write) or native code for loops; arrays stay checked
and copied on write, and 10-13 times assembly is the sieve's figure.

## 3. The compiler in the IDE

| Item | Where |
|---|---|
| The compiler | `src/Hopper6502.Hopper`: UI-free, C#. The VM's tables (`OpCode.cs`, `ProgramFile.cs`, `HeapObject.cs`), `Hasm`, and the compiler in `Compiler/`: `Lexer` (with the preprocessor), `Parser` (the syntax tree, `Syntax.cs`), `HopperCompiler` (declarations, types, code), `Emitter` (a method's code, each jump short or long as its reach needs) and `Library` (the `system;` members and their VM code). `HopperCompiler.Compile(path, options)` returns a `HopperResult`: the program file, messages, the hasm source it assembled, a line map (image offset to file and line) and the methods' offsets |
| How it compiles | Reads the program and its `uses` depth first; declares every unit; compiles the entry, then each method a call reaches (only those), into hasm source, which `Hasm` assembles |
| Its tests | `tests/Hopper6502.Hopper.Tests`: the tables against hvm's, `Hasm`, and `HopperCompilerTests`: the language's rules and refusals, one probe each, compiled headless |
| Running on the board | `tests/Hopper6502.Bios.Tests/HopperTests.cs`: programs compiled, copied to the card, run by the VM on the emulated board; their output checked, the faults, and every object back on the heap after a method's work |
| Not yet (stage 1's compiler) | Indexing anything but an array variable, `ref` of an object; each is refused with an error that says so |
| In the IDE | A `.hs` file builds with F7 and runs with Ctrl+F5 as an `.asm` file does; F5, F9, F10 and F11 debug it over its Hopper source (stage 3) |
| Library and samples | `Applets/Hopper/Source/System/*.hs`, `Applets/Hopper/Samples/*.hs` (`Hello`, `Records` with lists, `Delegates` with `foreach`, `Files`; `HopperSampleTests` runs each on the board); the benchmarks as `Benchmarks/Sieve.hs`, `Fibo.hs`, `Mandelbrot.hs`, `NRL.hs`, `Crunch.hs` (Reggie's listings in TTLSim's `usr/src/hopper` as the start) |

It compiles in the phases the board's compiler has ([§4](#4-the-compiler-on-the-board)), so
the two can be compared pass by pass: the board's compiler must write the same program file,
byte for byte, for every sample and benchmark.

## 4. The compiler on the board

`hc`, `hc2` and `hc3`, Hopper Assembly, in `/bin`, chained as `cc` chains `cc2` and `asm`
([CC.md](../Applets/C/Docs/CC.md#two-programs)): `hc` → `hc2` → `hc3` → `hasm`. None is a port:
Reggie's compilers are 84-100 KB of bytecode (Hopper) or need a 96 KB process (C), and the
original Hopper's ran only on the desktop. The IDE's compiler (`src/Hopper6502.Hopper/Compiler`) is
the specification: each pass follows its functions one for one.

| Pass | Does | Code |
|---|---|---:|
| `hc NAME` | Reads the program and every unit its `uses` name, one file at a time; scans each into tokens; reads each unit's declarations (their kinds and names, and where their types, values and bodies are in the tokens); saves them as `NAME.hsy`; chains `@hc2 NAME` | 10.5 KB |
| `hc2 NAME` | Loads `NAME.hsy`; for the entry, then each method a call reaches, reads its body into trees, resolves its names and calls, infers its types and folds its constants; writes each method's typed tree to `NAME.hst`; chains `@hc3 NAME` | 26.3 KB |
| `hc3 NAME` | Turns each typed tree into the IDE's instructions, chooses each jump short or long, and writes `NAME.hsa` (its strings first, then the code); chains `@hasm NAME` | 14.4 KB |
| `hasm NAME` | The board's Hopper assembler ([HVM.md](../Applets/Hopper/VM/Docs/HVM.md)), as it is: writes the program `NAME` | 5.9 KB |

- **Why three passes before `hasm`.** Hopper names methods, types and constants before their
  declarations (so `hc` reads the declarations first), and one program that both works out a body's
  meaning and makes its code would be about 43 KB: measured as `hc2` reached Hello, its statement
  and expression code took about 17 bytes of 6502 for each line of the IDE's compiler it follows.
  With the program's tokens and tables beside it, that does not fit an applet's 54.5 KB. Split as
  the IDE's compiler splits its own work (`Infer`, then `Emit`), each pass has room to spare;
  `NAME.hst` carries every decision the code depends on (each node's type where it is used), so
  `hc3` never works a type out again.
- **The same bytes as the IDE.** The IDE's compiler also writes hasm source and assembles it
  (`HopperResult.Hasm`). `hasm` on the board writes the IDE's program file byte for byte from that text
  for each benchmark (`HasmTests` hold it to `Hasm.cs`), so `hc3` only has to write the same
  instructions, in the same order: the entry, then the methods in the order the IDE reaches them.
- **The cost of the `hasm` step**, measured on the IDE's text for the benchmarks: 0.49 to 0.90 M
  cycles (0.03 to 0.06 s at 14.7456 MHz) for programs of 79 to 243 bytes.
- **The library every time.** A program with `System` reads 11 units: about 9 KB of text, about
  1,100 tokens, about 0.2 M cycles to read from the card (loading `cc`'s 9 KB takes 217,587). Only
  the methods a call reaches are compiled: the sieve compiles one, `IO.WriteLn`.
- **The board's Hopper root** is `/usr/include/hopper`: `uses "/Source/System/IO"` names
  `/usr/include/hopper/source/system/io.hs`, where Install /usr puts the library; a `uses` without
  the leading `/` is looked for beside the file, then beside the program, as in the IDE. Install /usr
  puts the samples and benchmarks in `/usr/src/hopper`.
- `hc NAME` is one command: each pass chains the next as a quiet line, and `hasm` prints
  `NAME Created`. An error stops the chain, names `file(line)` and also writes `/.turbo.err`
  while it is there, for `turbo`. `hc -r NAME` then runs the program. `hc -g NAME` also
  writes the line map `NAME.hsm`: each pass hands `-g` on, `hc2` adds each method's and global's
  file and line to `NAME.hst` and each method's variables' names after its trees, `hc3` writes
  them as comments in `NAME.hsa` (`;@f path`, `;@F L`; `;@g K name` for each global, `;@v S K name`
  for each named parameter and local), and `hasm -g` makes the map with the exact offsets
  ([HVM.md](../Applets/Hopper/VM/Docs/HVM.md)). The program is the same; `Hc2Tests` holds every
  line, global and variable the map gives to the IDE's (`HopperResult.Lines`, `Globals`, `Variables`).
- **Built so far**: `hc` (`Applets/Hopper/Compiler`: `hc.asm`, `Lexer`, `FloatLiteral`, `Names`,
  `Tokens`, `Decls`), 10,457 bytes. `HcTests` hold it to the IDE: for each sample and benchmark the
  files read, in the IDE's order, their tokens byte for byte as the IDE's `Lexer` makes them (float
  literals too: the nearest single, from up to 19 significant digits, as `float.Parse` gives it),
  and the declarations as the IDE's `Parser` finds them. A program that uses `System` takes about
  5.5 M cycles (0.37 s); `Files` (15 files) 8.5 M (0.58 s). A method's body is stepped over by its
  braces, so a mistake inside a body is found when it is compiled (the IDE reports it for every body).
- **Built**: `hc2` (`Ast`, `Parse`, `Types`, `Decls2`, `Expr`, `Spell`, `Bind`, `HstOut`) and
  `hc3` (`Ast`, `Types`, `HstIn`, `Gen`, `Stmt`, `Emit`, `Output`), with what both use in
  `Pass`. Every sample (Hello, Records, Delegates, Files) and every benchmark (Fibo, Sieve, NRL,
  Crunch, Mandelbrot, FMandelbrot) compiles on the board to the IDE's bytes: `hc`, `hc2`, `hc3`
  and `hasm` make each program byte for byte as the IDE does (`Hc2Tests`). A whole compile, the
  four passes with their loading, takes 7.2 M cycles (Hello) to 13.6 M (Files, which reads 15
  units): 0.49 to 0.92 s at 14.7456 MHz (`Hc2Tests.CompileCycles` holds the figures). About half
  is the card: loading the passes (64 KB) and reading and writing the files; `hc`'s lexer finds a
  keyword through an index by first letter, and `hc3` works out each instruction's size once. `hc -r name` then runs the program: each pass hands `-r` on, and `hasm -r` chains
  `hvm name` (which hands a float program to `hvmf`).
  `hc2` walks each body as the IDE's `Emit` does and writes on each expression the type it has
  there (a binary's operand and work types too, an assignment's work type); it folds constants,
  types every global in the IDE's declare order and binds their starting values in the entry,
  and works out records' members. What the IDE emits through hidden locals (a store through a
  record or list that is not a variable, a list change on one, `foreach`) `hc2` writes out as
  plain statements on hidden locals (`SSeq`, `SRelease`, `XCount`), so `hc3` compiles only plain
  statements. `NAME.hst` holds each method's trees as hc2 left them (at a fixed address,
  `Ast.Area`, so hc3 puts them back there and their links still hold), the types hc2 made, each
  declaration hc3 needs (its kind, type, label, parameters and, for a system method, its VM code),
  the globals with their starting values, and the records used. `hc3` keeps all but the trees in
  memory: it reads the file through once at its start, noting where each method's trees are, and
  reads a method's trees back into `Ast.Area` as it compiles that method (on from where it is
  when they are further on, as they are when it asks in hc2's order; from the file's start when
  not), so a program's size is limited by its declarations, not by all its methods' trees; each
  string literal's text is copied to a 2 KB pool when first used. The board's compiler takes what
  the IDE's takes: `Hc2Tests` compares its program, byte for byte, with the IDE's for every sample
  and benchmark and for a probe of each feature. The three are in `/bin`, with their
  pages (`man hc`, `hc2`, `hc3`).
- First limits (*estimates*, settled as the passes are built): 255 methods, 255 constants,
  4 KB of names (the library's qualified names take 1,358 bytes), a unit's text up to 16 KB, a
  method's code up to 2 KB.

## 5. Editor, environment and debugger

| Part | State |
|---|---|
| `edit` | As it is: it edits any text |
| `he` | The Hopper editor: `edit` with Hopper and Hopper Assembly in colour and the mouse ([HopperEditor.md](HopperEditor.md)) |
| `turbo` | Built: takes `.hs` beside `.c` and `.pas`. C runs `hc`, R runs the program through `hvm`, E opens `he`, and a compile error opens `he` on its file (which may be a unit the program uses) and line; the sign-on names Hopper |
| The IDE's debugger | Over Hopper source: `EmulatorSession` reads `CODE`, Y, X, `BP` and the call stack from the board, the line map gives the source line, a breakpoint is a patched opcode |
| `hd` on the board | Built: `hd name` is `hvmf` with a front end (`Applets/Hopper/VM/Debugger.asm`): every dispatch goes through its hook, which stops at a line's start (a bitmap from the line map `NAME.hsm`, `hc -g`) for a breakpoint or a step (into, over, out). At `hd>` it shows the line, the source around it, where it is (the callers' lines), the globals and the method's parameters and locals by name, each value as its type has it; `hd -l name offset` prints an instruction's line, which `hvm` chains after a fault |

## 6. Where the parts come from

| Source | What it gives |
|---|---|
| The board's `vm` (`Applets/VM`) | The loader's shape, the BIOS glue, the dispatch through a page-aligned table |
| The original Hopper's 6502 VM (`sillycowvalley/hopper`, `Source/Runtime/6502`) | Its handlers as a reference (125 opcodes, the short forms, the split stack pages, the reference counts); and the Minimal library's way of keeping the VM small ([§1.4](#14-the-library)) |
| Reggie-16 Hopper (TTLSim `Ida/Documentation/Hopper`) | The language and its rules, the faults, copy-on-write, typed slots, constants as finished objects, the benchmarks' listings and their expected output |
| `pas` and `cc` | The board compiler's structure, the chaining, the tables in the heap, `/.turbo.err` |

## 7. Stages

Each stage lands as its own pull requests with its tests; each figure it gives replaces an
estimate here.

| Stage | Deliverable | Done when |
|---|---|---|
| 1. Values (built) | The C# compiler and `hvm`: `bool`, `byte`, `char`, `int`, `uint`, `long`, strings, arrays, constants, globals, methods, `ref`, the statements, `IO`, `Time`, `MCU`, faults, Ctrl+C | The five benchmarks build in the IDE and run on the emulated board with their output checked; their cycles are in `Benchmarks/README.md` with a 10% guard |
| 2. References (built) | Lists, records, enums, flags, delegates, `foreach`, `File`, `Directory`, `Path`, `Runtime.Chain`; the float part | Probes for each feature in `Hopper6502.Hopper.Tests` and on the board |
| 3. The IDE | `.hs` build, run and source-level debugging in the IDE (Windows and browser) | `Hopper6502.App.Tests` drive a Hopper program to a breakpoint and step it |
| 4. The board compiler | `hc`, `hc2` and `hc3`, chained to `hasm`; Install /usr puts the library in `/usr/include/hopper` and the samples in `/usr/src/hopper` | Every sample and benchmark compiles on the board to the same bytes as in the IDE |
| 5. The environment (built) | `turbo` with `.hs`; `hd`; man page `hd.1` | `TurboTests` compile and run a Hopper program; `hd` steps one |
| 6. Speed | Fused and specialised forms chosen from traces of the benchmarks | Each kept for a measured cycle reduction |
| Later | Dictionaries and pairs; `variant`, `type`, `typeof` | |

## 8. Open issues

1. **Speed** ([§2.10](#210-size-and-speed)): Fibo runs at 9.9 times assembly and the sieve at 12.8
   (every element checked); stage 6's fused forms, chosen from traces, continue.
2. **Faults on the board** name the method and offset; naming the source line needs the line
   map beside the program (`NAME.hsm`, stage 5).
3. **Library units compiled every time** by the board's compiler: reading them costs about 0.2 M cycles
   ([§4](#4-the-compiler-on-the-board)), so no kept images for now; measured again once `hc` runs.
4. **The board compiler's room**: `hc3` writes hasm source rather than bytes, so the layout,
   fixups and constant objects stay in `hasm`; the body compiler is split in two (`hc2` and `hc3`,
   [§4](#4-the-compiler-on-the-board)) because one program would not fit beside the program's tokens.
5. **`long` arithmetic**: `MULL` keeps the low 32 bits unchecked and `DIVL` of -2147483648 by -1
   is not caught.
6. **`?:` on the board**: `hc2` reads the conditional operator but refuses it ("not supported yet
   on the board's compiler"); the IDE's compiler takes it.

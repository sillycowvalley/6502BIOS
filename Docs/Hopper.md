# Hopper on the Hopper 6502 SBC

**Status: Hopper is built, run and debugged in the IDE; the board runs its programs with `hvm`
and `hvmf`, and `hvmd` runs them under the IDE's debugger. The board has no Hopper compiler,
assembler or debugger of its own.** This document is
the specification for Hopper on the board:
the language it takes, the virtual machine that runs it and the compiler in the IDE. The stages
in [§7](#7-stages) build it. Figures marked *estimate* are
taken from measured neighbours (the board's other VM, `vm`, the original Hopper's 6502 runtime, Reggie-16's
traces) and are replaced by measurements as each stage lands.

| Decision | Choice |
|---|---|
| How Hopper runs | Bytecode on **its own VM, `hvm`**, an applet loaded at `0x0B00` (not native code), beside the board's other VM (`vm`, `vasm` and `.vma`, which stay as they are) |
| Values and the heap | **Copy-on-write over reference counts**, no garbage collector |
| Compilers | A **C# cross-compiler in the IDE**, the only one: programs are built, run and debugged in the IDE, and copied to the board to run |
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
| `<K,V>` dictionaries, pairs | In | A reference: keys `string`, `bool`, `byte`, `char`, `uint`, `int`, an enum, flags or a delegate; values any type but an array. Insertion order (a replaced value keeps its key's place, a removed key added again goes at the end); a key is found by going along the keys. `d[k]`, `d[k] = v`, `Set`, `Get`, `Contains`, `Remove`, `Clear`, `Count`; a missing key faults 0x03. A pair is `foreach`'s variable over a dictionary, read only as `p.key` and `p.value` |
| `variant`, `type`, `typeof`, boxing | In | A variant is a reference to a box holding a value with its static type (§5.4): a value type boxed, a reference held; unboxed by a cast `T(v)` or where a T is wanted, and only into exactly the type it holds (another faults 0x09; an enum, record, array, list or dictionary type checked as exactly as `int`). A local variant needs a value; a global's or a member's default is the boxed `byte` 0. `typeof(e)` gives e's declared type, a variant's the type it holds. A `type` is one word: `typeof`'s, or a type keyword as a value (`int`, `list`, `record`, ...); `==`, `!=`, `switch`, `byte(t)`, `uint(t)`, `type(b)` from a byte |

### 1.2 Statements and declarations

| Feature | State |
|---|---|
| `program`, `unit`, `uses`, `const`, globals, methods, functions, overloads, `ref` parameters | In, of every type: a `ref` of an object reads the caller's variable (the stack one more holder) and stores into it (the old object let go); a list's or dictionary's changes go through the reference in place; a record member or an array element stored through a `ref` goes by way of a hidden local, copied out, changed and stored back |
| Constant arrays and strings of bytes | In: `const byte[] X = { 1, 0x02, 'c' };` (or `char[]`) is a byte array the entry fills before `Hopper()` runs, from a string of its bytes: read by index, counted, passed as a `byte[]`, named from other units as `Unit.X`; no statement may change it. `const string S = { 0x41, 0x42 };` is a string written as its bytes. Each value is a constant byte (0 to 255) |
| `if`, `while`, `loop`, `for`, `switch` (on one-word values), `break`, `continue`, `return` | In |
| `foreach` over a string, an array, a list and a dictionary | In (built): the collection as the loop starts, held while it runs; over a dictionary, a pair at a time in its keys' order |
| Properties (`Unit.P` read, `=` written) | In: `T P { get { ... } set { ... } }`, the `set` optional and after the `get`, a method of its own taking `value`; `=`, `op=` and `++` on a property call its `set` (`op=` its `get` first). A value type's property (`s.Length`) has no `set` |
| The preprocessor (`#define`, `#ifdef`, `#ifndef`, `#if`, `#else`, `#endif`, `#error`) | In |
| `#define UNCHECKED` | In: `+`, `-`, `*`, `++`, `--`, their `op=` forms and unary minus wrap instead of faulting 0x0D (`int`, `uint`, `long`; a `byte` keeps its low 8 bits), in the program's own units only: the library stays checked. Division and conversions stay checked |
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
| 0x03 | no such key in a dictionary | | |
| 0x02 | array index out of range | 0x0B | internal error in the VM |
| 0x04 | division by zero | 0x0C | out of memory |
| 0x05 | string index out of range | 0x0D | numeric overflow or value out of range |
| 0x06 | call stack overflow | 0x0E | user error (`Diagnostics.SetError`) |
| 0x07 | value stack overflow | 0x0F | calling a delegate that holds none |
| 0x08 | a conversion's value out of range | 0x10 | an assertion failed |
| 0x09 | a variant holds another type than the one wanted | | |
| | | 0x11 | the BIOS refused an operation the language treats as always succeeding |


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
| `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long` | Conversions, `ToString`, `Abs`, `Min`, `Max` (`TryParse` is `Input`'s; a float's `FloatInput`'s); `UInt.Random` and `UInt.Seed`, Reggie's 16-bit xorshift (7, 9, 8) from 1 | `ToString` of `int`, `uint`, `long` |
| `Float` | `ToString` (6 digits, the final zeros dropped; or with the digits given), `Pi`, `Abs`, `Min`, `Max`, `Sqrt`, `Radians`, `Degrees` | `FloatToString`; the arithmetic is instructions ([§2.8](#28-the-optional-float-part)) |
| `String` | `Length`, indexing, `+`, `IsEmpty`, `StartsWith` (a `char`), `Substring` | `Length`, append, compare; the rest in Hopper |
| `Text` (named by the program) | String's further members, called with the unit's name: `StartsWith` (a string), `EndsWith`, `IndexOf` (a char from a place, a char, a string: `bool` and a `ref uint`), `Contains`, `Trim`, `TrimLeft`, `TrimRight`, `ToUpper`, `ToLower`, `Replace` (chars or strings), `Compare` (ordinal) | None: Hopper code, 14 to 126 bytes each |
| `Array`, `List` | `Count`, `Append`, `Insert`, `Remove`, `Clear`, `Contains` | The list instructions ([§2.4](#24-instructions)) |
| `Type`, `Variant` | `Type.ToString` (the type's name); `Variant.ToString` (a value type's text but a float's, a string itself; for anything else `Variant.ToString(..) not implemented for` and its type), `ToLong` | None: Hopper code |
| `Dictionary`, `Pair` | `Count`, `Set`, `Get`, `Contains`, `Remove`, `Clear`; a pair's `key` and `value` | The dictionary instructions ([§2.4](#24-instructions)) |
| `Diagnostics` | `Die`; `SetError` (the program's exit status, the BIOS's `LastError`, without stopping it) | `Die` |
| `Time` | `Millis`, `Seconds`, `Delay` | `TimeMillis`, `TimeSeconds`, `TimeDelay` |
| `File`, `Directory`, `Path` | `File`: `Exists`, `Delete`, `GetSize`, `Rename`, `Open`, `Create`, `IsValid`, `Read`, `ReadLine`, `Append`, `Flush`. `Directory`: `Exists`, `Create`, `Delete`, `Open`, `IsValid`, `GetFileCount`, `GetDirectoryCount`, `GetFile`, `GetDirectory`. `Path`: `GetFileName`, `GetDirectoryName`, `Combine`, `GetExtension` (all Hopper code) | 17 services over `FOpen`/`FGetC`/`FPutC`/`FWrite`/`FClose`, `FileExists`, `FileDelete`, `FileSize`, `FileRename`, `FileStartSave`/`FileEndSave`, `FileEntry`, `DirName`. A second open file faults 0x11 |
| `FileText` (named by the program) | `ReadAllText`, `ReadAllLines` (a list; "" and none for a missing file), `WriteAllText`, `WriteAllLines` (false if the file could not be made), and Reggie's `TryReadAllText` and `TryReadAllLines` (false, and the `ref` as it was, for no such file) | None: Hopper code over `File` |
| `Trig` (named by the program) | `Sin`, `Cos` (radians), `ATan2(y, x)` (-pi to pi): Reggie's `Float.Sin`, `Cos`, `ATan2`, within 2e-6 of .NET's single, about 3 ms a call | None: Hopper code on the float instructions |
| `MCU` | `PinMode`, `DigitalRead`, `DigitalWrite` | `PinMode`, `PinRead`, `PinWrite` |
| `Runtime` | `Chain(line)`: a command line the shell runs after the program | `Chain` |
| `Memory` | `Available`, `ReadByte`, `WriteByte`, `ReadWord`, `WriteWord` | `MemAvailable`; the reads and writes are instructions |
| `Screen` (named by the program) | Reggie's terminal on the serial console in VT100 sequences, 80 by 24: `Clear`, `SetCursor`, `DrawChar` (Print's place kept; the terminal's cursor moved only when the next character does not go where it is), the `Print` and `PrintLn` forms (a char, a string, part of a string, a right-aligned `uint`; with or without colours), `DeleteRows`, `InsertRows`, `CursorX`, `CursorY`, `Columns`, `Rows`, `ForeColour`, `BackColour`, `ShowCursor`. A colour shows as the nearest of the eight ANSI colours (bright past half), sent only when it changes. `Glyphs` answers false (no character shapes on a serial terminal); `Suspend`, `Resume`, `Attributes`, `Card` and `ShowPointer` do nothing | None: Hopper code over `IO` |
| `Keyboard` (named by the program) | Reggie's `Key` flags; `IsAvailable` (never waits), `ReadKey` (waits): a byte its key, VT100 sequences (the arrows, Home, End, Insert, Delete, PageUp, PageDown, F1 to F12) theirs. `Releases`: a serial terminal sends none, so each key then comes again with `Release`. No pointer (`ClickX` ... `ScrollDelta` 0) | None: Hopper code over `IO` and `Time` |
| `Colour` (named by the program) | Reggie's colours, `0xRGB` constants | None |
| `Sound` (named by the program) | Reggie's API, silent: the board has no sound (`IsAvailable` false, `Busy` 0) | None |

Built (stage 1): `System`, `IO`, `Char`, `Bool`, `Byte`, `Int`, `UInt`, `Long`, `String` (`Length`, indexing, `+`, `IsEmpty`, `StartsWith`, `Substring`), `Diagnostics`
(`Die`), `Time`, `MCU`, `Memory`. Built (stage 2): `File`, `Directory`, `Path`, `Runtime` (`Chain`),
`System.Arguments` and `System.CurrentDirectory`.

**Opt-in units.** `System` brings the value types and `String`, so a member added there is read
by every program's compile, used or not. Members beyond the first set therefore go in units a
program names itself,
called with the unit's name: `Input` has Reggie's `IO.ReadLn` and the value types' `TryParse`
(as `Input.ReadLn()`, `Input.TryParseInt(text, ref n)`: overloads that differ only in a `ref`'s
type would be ambiguous), `FloatInput` the float's (`FloatInput.TryParseFloat(text, ref f)`), and
`Text` has the rest of Reggie's `String` (as `Text.Trim(s)`: a dot call on a string looks in
`String` only), `FileText` the whole-file members and `Trig` the float's `Sin`, `Cos` and `ATan2`.
A program that does not name them compiles as before.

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

**Built** (stage 1): `Applets/Hopper/VM/hvm.asm` in `/bin` as `hvm`; the IDE's assembler
`src/Hopper6502.Hopper/Hasm.cs` makes a program from Hopper bytecode source (`.hsa`), which the
compiler writes.
[Applets/Hopper/VM/Docs/HVM.md](../Applets/Hopper/VM/Docs/HVM.md) is the reference: every
instruction, the services, the faults, the program file and the `.hsa` language. This section gives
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
| Value stack | `0xD400` (low bytes) and `0xD500` (high), indexed by X | 255 values | Arguments, locals, temporaries; a `long` takes two |
| Call stack | `0xD600`, `0xD700`, `0xD800` | 255 calls | The return address and the caller's `BP` |
| 6502 stack | Page 1 | | Handlers and the BIOS only |

The pages sit below the 1.5 KB kept for the screen's driver, at `0xD300`-`0xD9FF`, which `hvm` takes from the empty heap before
anything else (a block up to `0xD300`, then one from there to the top, and the first back: the
heap cuts a block from the start of the first that is large enough), so every handler addresses
them as constants. Locals and arguments live at `BP + k`. `ENTER` faults 0x07 unless 32 values
stay free above the frame; a 256th call faults 0x06.

### 2.3 Values and globals

No type tags: the instructions are typed (Reggie A7). A value is one 16-bit slot (`bool`, `byte`,
`char`, `int`, `uint`, enums, flags, delegates, objects) or two (`long`, `float`: the low word on
top). Globals are a block of their own, cleared, reached by absolute address.

### 2.4 Instructions

118 one-byte opcodes, even numbers, and 87 more behind the prefix `EXT` (22 cycles more each: the `long`
instructions, `BIOS`, the machine's, the records', the lists', the dictionaries', the variants', `CALLI`,
`SCMP`, the two-slot `ref`'s, and the cold ones a trace of the benchmarks and samples never ran: the
compares that give a `bool`, the stack's shuffles, -1 and `ANEW`); HVM.md has the tables. Built:

| Family | Instructions |
|---|---|
| Constants | `PUSHI` `PUSHIB` `PUSHI0` `PUSHI1`, `PUSHIM1` (behind `EXT`), `PUSHA` (an address), `PUSHC` (a string literal) |
| Locals, globals | `PUSHL` `STL` `PUSHLL` `STLL` `INCL` `INCLU` `DECL` `DECLU`, `PUSHG` `STG` `PUSHGL` `STGL` |
| Objects | `PUSHLR` `STLR` `PUSHGR` `STGR` `DROPR` `RELL` |
| `ref` | `PUSHLA` `PUSHRL` `STRL`; `PUSHRLL` `STRLL` (a `long` or `float`, behind `EXT`) |
| Stack | `DROP` `DROP2` `DUP` `SWAP` (behind `EXT`) |
| `int`, `uint` | `ADD` `SUB` `MUL` `DIV` `MOD` `NEG`, `ADDU` `SUBU` `MULU` `DIVU` `MODU`, `ADDI` `ADDUI`, `AND` `OR` `XOR` `NOT` `SHL` `SHR` (`COM`, `XOR`, `NEG`, `DIV`, `MOD` behind `EXT`), `CHKB` `CHK15` `CNVB`: all checked; `ADDW` `SUBW` `MULW` `NEGW` and `WADDL` `WSUBL` `WNEGL` (behind `EXT`) wrap, for `UNCHECKED` |
| Comparisons | The compare-and-jumps `JEQ` ... `JGEU` (short; out of reach, the inverse over a `JMP`; `JGTU` behind `EXT`); `EQ` `NE` `LT` `LE` `GT` `GE` `LTU` `LEU` `GTU` `GEU` (a `bool`, behind `EXT`) |
| Fused forms | A local against a constant, compared and jumped on (`JEQLI` ... `JGEULI`); `ADDLL` `ADDULL` (a local += a local); `PUSHL2`; `MULLL` `DIVLL` (two locals multiplied, divided); `DIVIB` (divided by a byte); `INCJLELI` (a for loop's `i++` and `i <= n` together, the test turned to the top); `ADDLLJLELI` (a while loop's `k += p` and `k <= n` together, the same way); `ADDLW` (a `long` local += an `int` local); `ASETGLI` (a byte constant into a global array's element); `SUBI` `SUBUI`; `PADDI` `PADDUI` `PSUBI` `PSUBUI` (a local ± a byte, pushed; `PSUBI` behind `EXT`); an element by a local index (`AGETGL` `ASETGL` `AGETLL` `ASETLL`, and for a byte array, `bool`, `byte` or `char`, the typed `AGETGLB` `ASETGLB` `ASETGLIB` `AGETLLB` `ASETLLB`, which do not test the element's size); `MOVL` (a local copied into a local); `AGETGLBJZB` (a byte array's element tested and jumped on); `ADDULL`, `AGETLL`, `AGETLLB`, `ASETLLB` and `AGETGLBJZB` are behind `EXT` (cold in the opcode audit); `ADDLWINCJLELI` (a long sum's for loop); `ASETGLIBU` `AGETGLBJZBU`, the same without the bounds test where the compiler proves the index in range ([§3](#3-the-compiler-in-the-ide)); and, common in ordinary programs, `ADDSTL` (a sum stored), `STLPUSHL2` (a store, then two locals pushed), `STLJMPB` (a store and an unconditional jump), `PUSHLCALL` (a call with one local argument), `RET0` (0 or `false` returned), `INCG` `INCGU` `DECG` `DECGU` (a global `int` or `uint` `++` and `--`), `AGETGG` (a global array's element at a global index), `PANDI` (a local and a constant, pushed), `DIVLLSTL` `DIVIBSTL` (a quotient stored into a local) |
| Jumps, calls | `JMP` `JZ` `JNZ` (`JNZ` behind `EXT`), `JMPB` `JZB` `JNZB`, `CALL` `ENTER` `RET` `RET1` `RETL` (a local returned: `PUSHL` and `RET1` in one), `RET0` (`PUSHI0` and `RET1`), `PUSHLCALL` (`PUSHL` and `CALL`); behind `EXT`, `RET2` and `CALLI` (a delegate) |
| `long` (behind `EXT`) | `ADDL` `SUBL` `MULL` `DIVL` `MODL` `NEGL`, `EQL` ... `GEL`, `WIDEN` `WIDENU` `NARROWI` `NARROWU`, `ANDL` `ORL` `XORL` `COML` `SHLL` `SHRL` |
| Strings, arrays | `SLEN` `SGET` `SCAT` `SCATC` `SEQ`, `SCMP` (ordering, behind `EXT`), `ANEW` (behind `EXT`) `AGETL` `ASETL` `AGETG` `ASETG` `ACNT` |
| Records (behind `EXT`) | `RNEW` `RGET` `RSETL` `RSETG` |
| Lists (behind `EXT`) | `LNEW` `LGET` `LSET` `LAPP` `LINS` `LREM` `LCLR` (and `ACNT` for `Count`) |
| Variants (behind `EXT`) | `BOX` `UNBOX` `TYPEV` |
| Dictionaries (behind `EXT`) | `DNEW` `DGET` `DSET` `DHAS` `DREM` (and `RGET` 0 and `ACNT` for `Count`) |
| Services, the machine | `SYS`, `HALT`; behind `EXT`: `BIOS`, `PUSHZP` `STZP`, `READB` `WRITEB` `READW` `WRITEW` |

| Floats (`hvmf` only) | Behind `EXT`: `FADD` `FSUB` `FMUL` `FDIV` `FNEG`, `FEQ` `FNE` `FLT` `FLE` `FGE`, `FFROML` `FTOL`; one byte: `FGT`, and `FADDL` `FSUBL` `FMULL` (the top and a `float` local: `PUSHLL` and the operation in one) |

`EXT` has room for 32 more; every one-byte opcode is taken.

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
- A dictionary is a record of two members, its keys' list and its values' list, an entry at the
  same index in each; a new key goes at the end of both, and a key is found by going along the keys
  (a string key by its characters). `DNEW` makes one; `DGET`, `DHAS`, `DSET` and `DREM` read, test,
  set and take out a key, the changes through a reference to its variable as a list's are: the
  record copied first if something else holds it, each list then copied as a list is. `Count` is
  its keys' list's; `Clear` puts a new empty dictionary in the variable. `foreach` reads each pair
  from the dictionary it holds, by index, as `p.key` and `p.value`.
- A variant is a box, an object of type 6: the type number of what it holds, the id of its exact
  type (a value type's is its number; an enum, flags, delegate, record, array, list or dictionary
  type gets one of its own as the program is compiled), then the value (4 bytes for a `long` or a
  float; an object's reference, which the box holds). `BOX` makes one, `UNBOX` checks the id and
  gives the value, `TYPEV` the type number.

### 2.6 Memory map

Against [MemoryMap.md](MemoryMap.md):

| Address | Contents | Size |
|---|---|---|
| `0x0B00` | `hvm`: handlers, objects, services, `System/Long.asm`, the loader (`hvmf`: and `System/Float.asm`) | 18,253 bytes (`hvmf`, packed, 20,741) |
| Then | The heap (the BIOS's): the program file as loaded, its globals, its objects | 32 KB and more |
| `0xD300`-`0xD9FF` | `EXT`'s handlers (after the block's header), the value stack, the call stack, the handlers' page | 1,792 bytes |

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
program that uses a float instruction or service has bit 0 of its flags set (the IDE's `Hasm`
sets it); `hvm` hands it to `hvmf` by chaining `@hvmf` and the same arguments, so it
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
| `hvm` now: handlers (with the fused forms), objects (strings, arrays, records, lists), services (files and folders among them), `long`, the loader | **17,836** (measured) |
| `hvmf`: `hvm` and the float part | **21,849** (measured) |
| `hvmd`: `hvmf` and the debugger's stub | **22,658** (measured) |

The samples written by hand in the `.hsa` language (`Applets/Hopper/VM/Samples/*.hsa`), as a compiler writes them (locals in the frame,
arrays as objects, every sum checked), built and run on the board
([Benchmarks/README.md](../Benchmarks/README.md#the-same-work-in-several-languages)):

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
| BYTE sieve | 130.2 M | 12.3 x |
| Fibo(16) | 1.93 M | 10 x |
| Mandelbrot | 85.5 M | 2.0 x |
| Interface Age | 72.0 M | 2.5 x |
| NRL | 3.13 M | |

Without the fused forms and the faster `MUL` and `DIV` they were 218.4 M, 2.34 M, 107.5 M,
115.1 M and 6.84 M.

**Why the sieve is at 12 times assembly.** Reggie's Hopper runs it at 3.81 times its assembly
(`Hopper_VM.md` §8.4) on its own machine, and `vm` runs `Sieve.vma` through unchecked pointer
forms. Here the sieve's inner loop,
`flag[k] = false; k = k + prime;` and its test `k <= size`, is two fused instructions (loop
rotation puts the step and the test together), about 400 cycles a flag against about 40 in
assembly:

| Instruction | Cycles | Where they go |
|---|---:|---|
| `ASETGLIB 0 flag k` | 183 | The constant held on the 6502 stack (not pushed and popped), then `ASETGL`'s work for a byte array: three operand bytes (about 9 cycles each), the array's holders (copy-on-write), the bounds (fault 0x02), its address, the store (the typed form: no test of the element's size). A dispatch is 21 cycles of every instruction: `LDA [CODE],Y`, `INY`, the page test, the trampoline's `JMP [abs]` |
| `ADDLLJLELI k prime 8190 L` | 145 | Two slots from `BP`, the add, the overflow test, the signed compare with the constant, the jump |

With dispatch and operand fetches as they are, split stacks and every element checked, a flag
cannot cost much under 300 cycles: about 10 times assembly. Faster would need unchecked pointer
forms for arrays (no fault 0x02, no copy-on-write) or native code for loops; arrays stay checked
and copied on write, and 10-13 times assembly is the sieve's figure.

## 3. The compiler in the IDE

| Item | Where |
|---|---|
| The compiler | `src/Hopper6502.Hopper`: UI-free, C#. The VM's tables (`OpCode.cs`, `ProgramFile.cs`, `HeapObject.cs`), `Hasm`, and the compiler in `Compiler/`: `Lexer` (with the preprocessor), `Parser` (the syntax tree, `Syntax.cs`), `HopperCompiler` (declarations, types, code), `Emitter` (a method's code, each jump short or long as its reach needs) and `Library` (the `system;` members and their VM code). `HopperCompiler.Compile(path, options)` returns a `HopperResult`: the program file, messages, the `.hsa` source it assembled, a line map (image offset to file and line) and the methods' offsets |
| How it compiles | Reads the program and its `uses` depth first; declares every unit; compiles the entry, then each method a call reaches (only those), into `.hsa` source, which `Hasm` assembles |
| Its optimiser (after Reggie-16's `h2`) | As it emits: constants folded; the fused forms ([§2.4](#24-instructions)) made from instructions next to each other, which no jump lands between; a for loop's and a while loop's test turned to the top (loop rotation) so the step and test at the bottom fuse. A fused jump whose target is out of reach keeps its fused form, with a `JMP` beside it (a branch island). A byte array's element at a for loop's index needs no bounds test when the compiler proves it in range: the loop `for (i = lo; i <= hi; i++)` (or `<`) with constant bounds, lo ≥ 0, and a body that never assigns, steps or passes `i` by `ref`; the array a global `T[N]` with N past hi, without an initialiser, and never assigned whole or passed by `ref` anywhere in the program (names matched in every unit). Then `ASETGLIB` and `AGETGLBJZB` become `ASETGLIBU` and `AGETGLBJZBU`; the array's holders (copy-on-write) are still tested. Once a method is done: code no path reaches goes, and a jump to an unconditional jump goes to its target. A library unit's word or long global that no compiled code names, and no initialiser sets, takes no room (`UInt.Random`'s state, in every program's `UInt`). Each fused form is in because a benchmark measured the cycles it saves (`Benchmarks/README.md`) |
| Its tests | `tests/Hopper6502.Hopper.Tests`: the tables against hvm's, `Hasm`, and `HopperCompilerTests`: the language's rules and refusals, one probe each, compiled headless |
| Running on the board | `tests/Hopper6502.Bios.Tests/HopperTests.cs`: programs compiled, copied to the card, run by the VM on the emulated board; their output checked, the faults, and every object back on the heap after a method's work |
| In the IDE | A `.hs` file builds with F7 and runs with Ctrl+F5 as an `.asm` file does; F5, F9, F10 and F11 debug it over its Hopper source (stage 3) |
| Library and samples | `Applets/Hopper/Source/System/*.hs`, `Applets/Hopper/Samples/*.hs` (`Hello`, `Records` with lists, `Delegates` with `foreach`, `Files`; and `Tetris/tetris.hs`, TTLSim's game on the serial console through `Screen` and `Keyboard`, built in the IDE and run as `hvm tetris` with arrows, Space or Up to turn, Down and Enter to drop, p to pause, q to quit (`-l level`, `-s seed`, `-d` the computer playing); and `GIBL/gibl.hs`, Gordon Henderson's GIBL following the board's native port of it routine for routine (his IL program and interpreter, his routines, the program text in his format), run as `hvm gibl` or `hvm gibl name.bas` ([its README](../Applets/Hopper/Samples/GIBL/README.md)); `HopperSampleTests` runs each on the board, Tetris for 300 frames of scripted keys, and `HopperGiblTests` GIBL's sessions and Gordon's programs as the native port's tests do); the benchmarks as `Benchmarks/Sieve.hs`, `Fibo.hs`, `Mandelbrot.hs`, `NRL.hs`, `Crunch.hs` (Reggie's listings in TTLSim's `usr/src/hopper` as the start) |


## 4. Building and running

Hopper is built in the IDE only, best in its Hopper mode (View → Hopper Mode, or the browser IDE
at the site's `Hopper/`: [IDE.md](IDE.md#hopper-mode)). F7 builds a `.hs` file, Ctrl+F5 runs it on the emulated board,
and F5, F9, F10 and F11 debug it over its Hopper source ([§3](#3-the-compiler-in-the-ide)). The
program is a file like any other: Copy File to Board puts it on the board's card, and the board
runs it there through `hvm` (or `hvmf`), by its name alone ([§2.9](#29-the-program-file)). With a
real board under Tools → Real Board Console (Web Serial in the browser), F5 and Ctrl+F5 send the
program and its VM there and run or debug it on the board ([IDE.md](IDE.md#the-real-board-com-port)).

## 5. Editor, environment and debugger

| Part | State |
|---|---|
| `edit` | As it is: it edits any text |
| The IDE's debugger | Over Hopper source, after Reggie-16's: F5 runs a debug build (a `LINE` before each line's code) on `hvmd`, which stops at breakpoints and steps and answers the IDE over the serial line in Reggie-16's machine-mode lines; the `.hsym` gives the source lines, methods, variables (with their types and block scope), globals and record members, and Locals shows them as Reggie-16's debugger writes them ([HVM.md](../Applets/Hopper/VM/Docs/HVM.md#hvmd-the-debuggers-vm)). The same for the emulated board and a real one |

## 6. Where the parts come from

| Source | What it gives |
|---|---|
| The board's `vm` (`Applets/VM`) | The loader's shape, the BIOS glue, the dispatch through a page-aligned table |
| The original Hopper's 6502 VM (`sillycowvalley/hopper`, `Source/Runtime/6502`) | Its handlers as a reference (125 opcodes, the short forms, the split stack pages, the reference counts); and the Minimal library's way of keeping the VM small ([§1.4](#14-the-library)) |
| Reggie-16 Hopper (TTLSim `Ida/Documentation/Hopper`) | The language and its rules, the faults, copy-on-write, typed slots, constants as finished objects, the benchmarks' listings and their expected output |

## 7. Stages

Each stage lands as its own pull requests with its tests; each figure it gives replaces an
estimate here.

| Stage | Deliverable | Done when |
|---|---|---|
| 1. Values (built) | The C# compiler and `hvm`: `bool`, `byte`, `char`, `int`, `uint`, `long`, strings, arrays, constants, globals, methods, `ref`, the statements, `IO`, `Time`, `MCU`, faults, Ctrl+C | The five benchmarks build in the IDE and run on the emulated board with their output checked; their cycles are in `Benchmarks/README.md` with a 10% guard |
| 2. References (built) | Lists, records, enums, flags, delegates, `foreach`, `File`, `Directory`, `Path`, `Runtime.Chain`; the float part | Probes for each feature in `Hopper6502.Hopper.Tests` and on the board |
| 3. The IDE | `.hs` build, run and source-level debugging in the IDE (Windows and browser) | `Hopper6502.App.Tests` drive a Hopper program to a breakpoint and step it |
| 4. Speed | Fused and specialised forms chosen from traces of the benchmarks | Each kept for a measured cycle reduction |

## 8. Open issues

1. **Speed** ([§2.10](#210-size-and-speed)): Fibo runs at 16 times assembly and the sieve at 10.5
   (every element checked); stage 4's fused forms, chosen from traces, continue.
2. **Faults on the board** name the offset; the source line is the IDE's line map's to give.
3. **`long` arithmetic**: `MULL` keeps the low 32 bits unchecked and `DIVL` of -2147483648 by -1
   is not caught.
4. **`UNCHECKED` division**: `int` division of -32768 by -1 still faults 0x0D (there is no wrapping
   `DIV`).
5. **`type(b)`** from a byte is not checked against 0x19 as it runs (a constant is, as it compiles).
6. **`ToString`** of a list, a dictionary or a float held in a variant is not in the library yet.

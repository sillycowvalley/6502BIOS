# Hopper's VM, hvm (and hvmf, hvmd)

`hvm` (in `/bin`, `Applets/Hopper/VM/hvm.asm`) runs Hopper programs: the bytecode the IDE's Hopper
compiler writes ([Docs/Hopper.md](../../../../Docs/Hopper.md)). The compiler writes its code as `.hsa`
(Hopper bytecode source), and the IDE's assembler, `src/Hopper6502.Hopper/Hasm.cs`, makes the
program from it; a `.hsa` file is built the same way. Hopper is built in the IDE only: the board
has `hvm` and `hvmf`, no compiler or assembler; the IDE puts `hvmd` there when it debugs a program. The board's other VM, `vm` with `vasm` and `.vma` ([VMOverview.md](../../../VM/Docs/VMOverview.md)),
is a separate applet with its own bytecode.

```
$ hvm sieve
10 iterations

1899 primes
```

A program has the BIOS's VM flag, as `vm`'s do, so the shell runs `sieve` through `vm`, which sees
Hopper's header (`'H' 'B'`) and hands it to `hvm` with the same arguments (a quiet chained line:
`@hvm sieve`). `hvm sieve` runs it directly, without `vm`'s start.

`hvmf` (in `/bin`, `Applets/Hopper/VM/hvmf.asm`) is `hvm` with the **float part**: the float
instructions and service below, over `Applets/System/Float.asm` (IEEE single, the library `cc`
uses, as it is). Both are built from `Loader.asm`, `hvmf` with `FLOAT` defined. A program that uses
a float instruction or service has bit 0 of its flags set (the IDE's `Hasm` sets it); `hvm`
hands such a program to `hvmf` by chaining `@hvmf` and the same arguments (quietly, as if typed),
so it runs by its name alone.

`hvmd` ([below](#hvmd-the-debuggers-vm)) is `hvmf` with the debugger's stub, `Stub.asm`, built
with `DEBUGGER` defined as well. It runs a debug build, and nothing in `hvm` or `hvmf` changes for it.

| Part | Bytes |
|---|---:|
| `hvm` | 17,836 |
| `hvmf` | 21,849 |
| `hvmd` | 22,658 (`hvmf` and 809) |

## The machine

| Register | Holds |
|---|---|
| Y | The program counter's low byte |
| `CODEH` (ZP `0x5A`) | The program counter's page (`CODEL`, `0x59`, is always 0): the next byte is `[CODE], Y` |
| X | The value stack's pointer: the top value is `VSLO, X` / `VSHI, X`; the stack grows down from `0xFF` |
| `BP` (ZP `0x5E`) | The frame's base: a local at offset *k* is the value at `BP + k` |
| `CSP` (ZP `0x5F`) | The call stack's pointer (0: the entry is running) |

Each instruction's handler ends by dispatching the next: the opcode (an even number) becomes the
low byte of the operand of a `JMP [jumpTable]` kept in zero page (`TRAMP`, `0x5B`), so the jump
goes through the opcode's entry in the page of handler addresses. Fetching a byte and dispatching
takes 22 cycles; a page boundary costs nothing more, so a method may be any length.

`EXT` (`0xFE`) is followed by a second byte, an instruction of its own table: the `long`
instructions, `BIOS` and the memory ones, `SCMP`, which programs use less. Their handlers' addresses are
in the page under the value stack (`0xD900`, after the heap block's header), reached through a
second trampoline in the loader's zero page (`0x85`-`0x87`, free once the program is loaded); an
`EXT` costs 22 cycles more.

| Pages (fixed, taken from the heap at start-up) | Holds |
|---|---|
| `0xDA00` / `0xDB00` | The value stack: 255 values, low bytes / high bytes |
| `0xDC00` / `0xDD00` / `0xDE00` | The call stack: the return address's low byte, its page, the caller's `BP`; 255 calls (`hvmd` 224: its stub's buffers are above them) |
| `0xDF00` | The handlers, at each opcode's offset |

`hvm` takes these pages before anything else: a block from the heap's start up to `0xD900`, then one
from there to the top (the heap cuts a block from the start of the first that is large enough),
and the first back. The program, its globals and its objects share the rest of the heap.

| Zero page | Use |
|---|---|
| `0x59`-`0x74` | The VM's registers and handlers' scratch |
| `0x75`-`0x7F` | The services' scratch; `0x7B` the open file |
| `0x80`-`0x87` | The loader; then `0x85`-`0x87` the `EXT` trampoline |

### Values

A value is one 16-bit slot: `bool` (0 or 1), `byte`, `char`, `int`, `uint`, an address or an
object. A `long` is two: its low word on top, its high word under it. Instructions are typed; the
value carries no type.

### Frames

A call pushes its arguments (the first deepest), then `CALL` saves the return address and `BP` on
the call stack. The method's first instruction is `ENTER n`: *n* locals, zeroed, below the
arguments, and `BP` = X. So local *i* is at `BP + i` and, with *n* locals, argument *j* of *a* is at
`BP + n + (a - 1 - j)`. `RET k` drops *k* values (the locals and the arguments) and returns;
`RET1 k` and `RET2 k` keep a result of one value or two; `RETL x k` returns local *x*. The entry's return ends the program.
`ENTER` faults 0x07 unless 32 values stay free above the frame. Every method starts with `ENTER`
(Hasm refuses a `.FUNC` that does not), so `CALL` and `CALLI` take its operand without testing for
it: `ENTER 0` (no locals) they run themselves, the headroom check and `BP` = X; `ENTER n` they
jump into without a dispatch. 19 bytes of `NOP`s, after `CALL` and after `CALLI`, hold the
handlers after them where they were: moved, their branches cross pages differently (IntMath's
divide, whose unrolled loop straddles a page, decides Mandelbrot's figure). They are free to
reclaim when a later change moves the layout anyway.

### Objects

Strings, arrays, records, lists, dictionaries and variants' boxes are blocks from the BIOS's heap (`MemAllocate`, cleared), or finished
objects in the program's image (string literals):

| Offset | Holds |
|---|---|
| 0 | The count (2 bytes): how many holders the object has |
| 2 | The type: 1 a string, 2 an array, 3 a record, 4 a list, 6 a box (a variant) |
| 3 | An array's element type: 1 bytes, 2 words; a list's elements' kind: 1 words, 2 longs, 3 objects; 0 for a record |
| 4 | A string's, an array's or a list's length (2 bytes): characters or elements; a record's descriptor's address |
| 6 | A string's capacity (2 bytes), then (8) its characters and a 0; an array's elements; a record's members, 2 bytes a slot; a list's capacity (2 bytes), then (8) its elements, 2 bytes each (4 for a long) |

A record's descriptor is data in the image: its slots (at most 127), then a byte for each slot,
its kind: 0 a word, 1 and 2 a `long`'s low and high words, 3 an object. A record that goes lets
go of its object members; a record copied (before a change, as an array is) gives each of them
one more holder.

A list changes through the variable that holds it: `LSET`, `LAPP`, `LINS`, `LREM` and `LCLR` take a
reference to it (`PUSHLA`'s slot or `PUSHA`'s global), since a change can move it. A full list moves
to a block twice as large (4 elements at first); one that something else holds is copied first,
its object elements gaining a holder; one that goes lets go of them. An index outside the list
faults 0x01 (`LINS` takes the length too: it appends).

A dictionary is a record (type 3) whose descriptor is the VM's own (two members, both objects): its
keys' list at 6 and its values' list at 8, an entry at the same index in each. A new key goes at the
end of both, so it keeps its keys' order; a key is found by going along the keys, a string key by
its characters. `DSET` and `DREM` take a reference to its variable: the record is copied first if
something else holds it, then each list changes through its member as a list changes through a
variable. A missing key faults 0x03 (`DGET`, `DREM`).

A variant is a box (type 6, 10 bytes): at 3 the type number of what it holds (Hopper_Language.md
§3.9), at 4 the id of its exact type (2 bytes: a value type's number, or one the compiler gives an
enum, flags, delegate, record, array, list or dictionary type), at 6 the value (2 bytes, 4 for a
`long` or a float; an object's reference, which the box holds and lets go of when it goes).

A value on the stack, a local or a global that holds an object is one of its holders. `PUSHC`,
`PUSHLR` and `PUSHGR` add one; `DROPR`, `RELL`, `STLR` and `STGR` (for the object they replace),
and every instruction or service that takes an object, let one go. An object goes back to the heap
when its count reaches 0. An array or a record about to change (`ASETL`, `ASETG`, `RSETL`, `RSETG`)
while something else holds it is copied first, and the variable takes the copy. A literal's count starts at 1 for the program,
so it never goes.

## The program file

| Offset | Holds |
|---|---|
| 0 | `'H' 'B'` |
| 2 | The version: 1 |
| 3 | Flags: bit 0, the program uses the float part (`hvm` hands it to `hvmf`); bit 1, a debug build (it needs `hvmd`) |
| 4 | The image's size |
| 6 | The globals' size |
| 8 | The entry: an offset in the image |
| 10 | The fixups' count |
| 12 | The image: constants and code, as the source gives them |
| 12 + image | The fixups: a word each, the image offset of a word holding an image offset |

`hvm name` loads the file (`FileSize`, `FileLoad`), allocates the globals (cleared), adds the
image's address to each fixup's word (or, for an offset past the image, the globals' address
less the image's size), sets the break handler ([API.md](../../../../Docs/API.md#break-handler)) and
runs from the entry. A file that is not one prints `Bad Binary`.

## Instructions

Operands: **b** a byte (0-255, or -128..-1), **r** a signed byte (a jump from the byte after it),
**w** a word, **a** an address in the program (relocated as it loads), **l** a local's offset (a
byte). An instruction behind `EXT` is written by its name; `Hasm` writes `EXT` and its number. In the stack effects the top
is on the right; *s* is the second value, *t* the top. "Checked": a result out of range faults
0x0D.

| Opcode | Name | Operand | Does |
|---|---|---|---|
| `0x00` | `HALT` | | Ends the program |
| `0x02` | `PUSHI` | w | Pushes the word |
| `0x04` | `PUSHIB` | b | Pushes the byte (0-255) |
| `0x06` | `PUSHI0` | | Pushes 0 |
| `0x08` | `PUSHI1` | | Pushes 1 |
| `0x0A` | `ADDLLJLELI` | a b w r | `ADDLL` *a b*, then `JLELI` *a w r*: a while loop's step and test (the compiler turns its test to the top) |
| `0x0C` | `PUSHA` | a | Pushes an address in the program (data, a global, a method) |
| `0xDC` | `PUSHC` | a | Pushes a constant object (a string literal): a holder |
| `0x0E` | `PUSHL` | b | Pushes local *b* |
| `0x10` | `STL` | b | Pops into local *b* |
| `0x12` | `PUSHLL` | b | Pushes the long in locals *b* (low) and *b*+1 (high) |
| `0x14` | `STLL` | b | Pops a long into locals *b*, *b*+1 |
| `0x16` | `INCL` | b | Local *b* + 1, checked `int` |
| `0x18` | `INCLU` | b | Local *b* + 1, checked `uint` |
| `0x1A` | `DECL` | b | Local *b* - 1, checked `int` |
| `0x1C` | `DECLU` | b | Local *b* - 1, checked `uint` |
| `0x1E` | `PUSHG` | a | Pushes the global |
| `0x20` | `STG` | a | Pops into the global |
| `0x22` | `PUSHGL` | a | Pushes the long global |
| `0x24` | `STGL` | a | Pops a long into the global |
| `0x26` | `PUSHLR` | b | Pushes the object in local *b*: a holder |
| `0x28` | `STLR` | b | Pops an object into local *b*, letting go of the one it held |
| `0x2A` | `PUSHGR` | a | Pushes the object in the global: a holder |
| `0x2C` | `STGR` | a | Pops an object into the global, letting go of the one it held |
| `0x2E` | `DROPR` | | Drops an object (lets it go) |
| `0x30` | `RELL` | b | Lets go of the object in local *b* and zeroes it |
| `0x32` | `PUSHLA` | b | Pushes a reference to local *b* (its slot) |
| `0x34` | `PUSHRL` | b | Pushes the value that the reference in local *b* names (a slot or a global) |
| `0x36` | `STRL` | b | Pops into what the reference in local *b* names |
| `0x38` | `STLJMPB` | l r | Fused: `STL` *l*, then `JMPB` *r* (a branch's or a loop's last store and its jump) |
| `0x3A` | `ADDLW` | a b | The `long` local *a* += the `int` local *b* (`PUSHLL` *a*, `PUSHL` *b*, `WIDEN`, `ADDL`, `STLL` *a*), checked |
| `0x3C` | `FMULL` | l | `hvmf`: *t* * the float local *l* (`PUSHLL` *l* and `FMUL`) |
| `0x3E` | `FADDL` | l | `hvmf`: *t* + the float local *l* (`PUSHLL` *l* and `FADD`) |
| `0x40` | `ADD` | | *s* + *t*, checked `int` |
| `0x42` | `SUB` | | *s* - *t*, checked `int` |
| `0x44` | `MUL` | | *s* × *t*, checked `int` |
| `0x46` | `PUSHLCALL` | l a | Fused: `PUSHL` *l*, then `CALL` *a* (a call with one local argument) |
| `0x48` | `RET0` | b | Fused: `PUSHI0` and `RET1` *b* (0 or `false` returned) |
| `0x4A` | `ADDSTL` | l | Fused: `ADD`, then `STL` *l*: *s* + *t*, checked `int`, into local *l* |
| `0x4C` | `ADDU` | | *s* + *t*, checked `uint` |
| `0x4E` | `SUBU` | | *s* - *t*, checked `uint` |
| `0x50` | `MULU` | | *s* × *t*, checked `uint` |
| `0x52` | `DIVU` | | *s* / *t*, `uint`; by 0 faults 0x04 |
| `0x54` | `MODU` | | *s* % *t*, `uint`; by 0 faults 0x04 |
| `0x56` | `AND` | | *s* & *t* |
| `0x58` | `OR` | | *s* \| *t* |
| `0x5A` | `STLPUSHL2` | l a b | Fused: `STL` *l*, then `PUSHL2` *a b* |
| `0x5C` | `RETL` | b b | Fused: `PUSHL` *b1* and `RET1` *b2*, a local returned |
| `0x5E` | `NOT` | | !*t* (a `bool`) |
| `0x60` | `SHL` | | *s* << *t*; *t* 0-15, else 0x0D |
| `0x62` | `SHR` | | *s* >> *t*, zeros in; *t* 0-15, else 0x0D |
| `0x64` | `ADDI` | b | *t* + *b*, checked `int` |
| `0x66` | `ADDUI` | b | *t* + *b*, checked `uint` |
| `0x68` | `CHKB` | | *t* must be 0-255 |
| `0x6A` | `CHK15` | | *t* must be 0-32767 (the casts between `int` and `uint`), else 0x08 |
| `0x6C` | `FSUBL` | l | `hvmf`: *t* - the float local *l* (`PUSHLL` *l* and `FSUB`) |
| `0x6E` | `FGT` | | `hvmf`: *s* > *t*, floats |
| `0x70` | `AGETGLB` | g l | `AGETGL` *g l* for a byte array (`bool`, `byte`, `char`): no test of the element's size |
| `0x72` | `ASETGLB` | g l | `ASETGL` *g l* for a byte array |
| `0x74` | `ASETGLIB` | b g l | `ASETGLI` *b g l* for a byte array (the sieve's `flag[k] = false`) |
| `0x76` | `INCG` | g | The `int` global at *g* plus 1 (`g++`); fault 0x0D past 32,767 |
| `0x78` | `INCGU` | g | The `uint` global at *g* plus 1; fault 0x0D past 65,535 |
| `0x7A` | `MOVL` | a b | The local *a* copied into the local *b* (`PUSHL` *a*, `STL` *b*) |
| `0x7C` | `DECG` | g | The `int` global at *g* less 1 (`g--`); fault 0x0D past -32,768 |
| `0x7E` | `ADDLWINCJLELI` | a b i w r | `ADDLW` *a b*, then `INCJLELI` *i w r*: a long sum's for loop (NRL's) |
| `0x80` | `JMP` | a | Jumps |
| `0x82` | `JZ` | a | Pops; jumps if 0 |
| `0x84` | `DECGU` | g | The `uint` global at *g* less 1; fault 0x0D past 0 |
| `0x86` | `JMPB` | r | Jumps |
| `0x88` | `JZB` | r | Pops; jumps if 0 |
| `0x8A` | `JNZB` | r | Pops; jumps if not 0 |
| `0xDE`-`0xF0` (not `0xEE`) | `JEQ` `JNE` `JLT` `JLE` `JGT` `JGE` `JLTU` `JLEU` `JGEU` | r | Pops *s* and *t*; jumps if *s* op *t* |
| `0xEE` | `DIVIBSTL` | b x | `DIVIB` *b*, then `STL` *x*: the top over a byte, into the local *x* |
| `0xF2` | `CNVB` | | *t* must be 0-255 (the casts to `byte` and `char`), else 0x08 |
| `0x8C` | `CALL` | a | Calls the method (fault 0x06 past 255 calls, `hvmd`'s 224) |
| `0x8E` | `ENTER` | b | A method's first instruction: *b* locals |
| `0x90` | `RET` | b | Drops *b* values and returns |
| `0x92` | `RET1` | b | Returns the top value, *b* values dropped under it |
| `0x94` | `ASETGLIBU` | b g l | `ASETGLIB` without the bounds test: the compiler proved the index in range (a for loop's index, Hopper.md §3) |
| `0x96`-`0xA0` | `JEQLI` `JNELI` `JLTLI` `JLELI` `JGTLI` `JGELI` | l w r | Jumps if local *l* op *w* (signed) |
| `0xA2`-`0xA8` | `JLTULI` `JLEULI` `JGTULI` `JGEULI` | l w r | Jumps if local *l* op *w* (unsigned) |
| `0xAA` | `ADDLL` | l l | The first local += the second, checked `int` |
| `0xAC` | `AGETGG` | a g | Pushes the element of the array in the global *a* at the index in the global *g* (`PUSHG` *g*, `AGETG` *a*; faults 0x02) |
| `0xAE` | `AGETGL` | a l | Pushes the element of the array in the global at the index in local *l* (faults 0x02) |
| `0xB0` | `ASETGL` | a l | Pops into that element (the array copied first if anything else holds it) |
| `0xB2` | `PANDI` | l w | Pushes the local *l* and the constant *w* (`PUSHL` *l*, `PUSHI` *w*, `AND`) |
| `0xB4` | `ASETLL` | l l | Pops into that element (copied first, as `ASETGL`) |
| `0xB6` | `SLEN` | | A string's length (the string let go) |
| `0xB8` | `SGET` | | *s*[*t*]: a character; out of range faults 0x05 |
| `0xBA` | `SCAT` | | *s* + *t*: a new string (both let go) |
| `0xBC` | `SCATC` | | String *s* + character *t*: a new string |
| `0xBE` | `SEQ` | | *s* == *t* (strings), a `bool` |
| `0xC0` | `AGETGLBJZBU` | g l r | `AGETGLBJZB` without the bounds test, the same way |
| `0xC2` | `AGETL` | b | Element *t* of the array in local *b*; out of range faults 0x02 |
| `0xC4` | `ASETL` | b | Element *s* of the array in local *b* = *t* |
| `0xC6` | `AGETG` | a | Element *t* of the array in the global |
| `0xC8` | `ASETG` | a | Element *s* of the array in the global = *t* |
| `0xCA` | `ACNT` | | An array's length (the array let go) |
| `0xCC` | `SYS` | b | Service *b* (below) |
| `0xCE` | `PUSHL2` | l l | Pushes the first local, then the second |
| `0xD0` | `SUBI` | b | *t* - *b*, checked `int` |
| `0xD2` | `SUBUI` | b | *t* - *b*, checked `uint` |
| `0xD4` | `PADDI` | l b | Pushes local *l* + *b*, checked `int` |
| `0xD6` | `PADDUI` | l b | The same, checked `uint` |
| `0xD8` | `DIVLLSTL` | a b x | `DIVLL` *a b*, then `STL` *x*: the quotient into the local *x* (Crunch's `l = n / k`) |
| `0xDA` | `PSUBUI` | l b | The same, checked `uint` |
| `0xF4` | `MULLL` | l l | The first local times the second, pushed (`PUSHL2` and `MUL`) |
| `0xF6` | `DIVLL` | l l | The first local over the second, pushed (`PUSHL2` and `DIV`) |
| `0xF8` | `DIVIB` | b | *t* / *b* (`PUSHIB` and `DIV`) |
| `0xFA` | `INCJLELI` | l w r | `INCL` *l*, then `JLELI` *l w r*: a for loop's step and test (its entry tests first, `JGTLI` to the loop's end) |
| `0xFC` | `ASETGLI` | b g l | `ASETGL` *g l* of the constant *b* (its own path: *b* is never on the value stack): a byte constant into a global array's element at a local index (the sieve's `flag[k] = false`) |
| `0xFE` | `EXT` | n | The instruction *n* of the second table, below |

Behind `EXT`:

| `EXT` *n* | Name | Operand | Does |
|---|---|---|---|
| `0x02` | `ADDL` | | *s* + *t*, checked `long` |
| `0x04` | `SUBL` | | *s* - *t*, checked `long` |
| `0x06` | `MULL` | | *s* × *t*, `long` (the low 32 bits) |
| `0x08` | `DIVL` | | *s* / *t*, `long`; by 0 faults 0x04 |
| `0x0A` | `MODL` | | *s* % *t*, `long`; by 0 faults 0x04 |
| `0x0C` | `NEGL` | | -*t*, checked `long` |
| `0x0E`-`0x18` | `EQL` `NEL` `LTL` `LEL` `GTL` `GEL` | | *s* against *t*, `long`s, a `bool` |
| `0x1A` | `WIDEN` | | `int` to `long` |
| `0x1C` | `WIDENU` | | `uint` to `long` |
| `0x1E` | `NARROWI` | | `long` to `int`, checked |
| `0x20` | `NARROWU` | | `long` to `uint`, checked |
| `0x22` | `BIOS` | b | BIOS call *b*: A from *t*; then A and C (a `bool`) pushed |
| `0x24` | `PUSHZP` | b | Pushes the word at zero page *b* |
| `0x26` | `STZP` | b | Pops into zero page *b* |
| `0x28` | `READB` | | The byte at address *t* |
| `0x2A` | `WRITEB` | | The byte *t* to address *s* |
| `0x2C` | `READW` | | The word at address *t* |
| `0x2E` | `WRITEW` | | The word *t* to address *s* |
| `0x30` | `RNEW` | a | Pushes a new record, every member 0, whose descriptor is at *a* |
| `0x32` | `RGET` | b | The member at slot *b* of the record *t*, in its place (an object member gains a holder; a `long` is two values); the record let go |
| `0x34` | `RSETL` | l b | The record in local *l*: its member at slot *b* = *t* (two values for a `long`); an object member lets the old one go |
| `0x36` | `RSETG` | a b | The same for the record in the global *a* |
| `0x38` | `LNEW` | k | Pushes a new empty list of kind *k* (1 words, 2 longs, 3 objects) |
| `0x3A` | `LGET` | k | *s*[*t*]: the element of list *s* (an object gains a holder; a `long` is two values); the list let go |
| `0x3C` | `LSET` | k | Reference, index, value: the element = the value (an object lets the old one go) |
| `0x3E` | `LAPP` | k | Reference, value: the value added at the end |
| `0x40` | `LINS` | k | Reference, index, value: the value put in at the index |
| `0x42` | `LREM` | k | Reference, index: the element taken out |
| `0x44` | `LCLR` | k | Reference: the list emptied |
| `0x46` | `CALLI` | | Calls the method whose address is *t* (a delegate), popped; 0 faults 0x0F |
| `0x68` | `ANDL` | | *s* & *t*, `long` |
| `0x6A` | `ORL` | | *s* \| *t*, `long` |
| `0x6C` | `XORL` | | *s* ^ *t*, `long` |
| `0x6E` | `COML` | | ~*t*, `long` |
| `0x70` | `SHLL` | | The `long` *s* shifted left by *t* (0 to 31; more faults 0x0D) |
| `0x72` | `SHRL` | | The `long` *s* shifted right by *t*, zeros in from the top (0 to 31; more faults 0x0D) |
| `0x74` | `SCMP` | | The strings *s* and *t* compared by their bytes (a shorter first): -1, 0 or 1, an `int`; both let go |
| `0x76` | `PUSHRLL` | b | Pushes the `long` or float that the reference in local *b* names (its two slots, or a global's four bytes) |
| `0x78` | `STRLL` | b | Pops a `long` or float into what the reference in local *b* names |
| `0x80` | `ADDW` | | *s* + *t*, wrapping (`int` or `uint`): `UNCHECKED` |
| `0x82` | `SUBW` | | *s* - *t*, wrapping |
| `0x84` | `MULW` | | *s* × *t*, the low 16 bits |
| `0x86` | `NEGW` | | -*t*, wrapping |
| `0x88` | `WADDL` | | *s* + *t*, `long`, wrapping |
| `0x8A` | `WSUBL` | | *s* - *t*, `long`, wrapping |
| `0x8C` | `WNEGL` | | -*t*, `long`, wrapping |
| `0x8E` | `DNEW` | k | A new empty dictionary; *k*: the values' kind (1 words, 2 longs, 3 objects) in the low four bits, the keys' (1 words, 3 strings) in the high four |
| `0x90` | `DGET` | k | The dictionary *s*, the key *t*: the key's value in their place (a long: two); no key faults 0x03 |
| `0x92` | `DSET` | k | A reference to a dictionary variable, a key, the value on top: the key's value replaced, or the key and the value added at the end |
| `0x94` | `DHAS` | k | The dictionary *s*, the key *t*: a `bool`, whether the key is there |
| `0x96` | `DREM` | k | A reference to a dictionary variable, the key on top: the key and its value taken out; no key faults 0x03 |
| `0x98` | `BOX` | b w | The value on top (a `long` or float: two) boxed into a variant: *b* its type number, *w* its exact type's id |
| `0x9A` | `UNBOX` | w | The variant on top: its value in its place (two for a `long` or float; an object gains a holder); a box of another id than *w* faults 0x09 |
| `0x9C` | `TYPEV` | | The variant on top: the type number of what it holds |
| `0x9E`-`0xB0` | `EQ` `NE` `LT` `LE` `GT` `GE` `LTU` `LEU` `GTU` `GEU` | | *s* against *t*, a `bool`; `LT`-`GE` signed, the `U` forms unsigned (behind `EXT` since the trace audit found them cold: a compare-and-jump is the common form) |
| `0xB2` | `SWAP` | | Swaps the top two |
| `0xB4` | `DUP` | | Pushes the top again |
| `0xB6` | `DROP2` | | Drops two values |
| `0xB8` | `PUSHIM1` | | Pushes -1 (the compiler pushes it with `PUSHI`) |
| `0xBA` | `ANEW` | b | A new array of *t* elements of type *b* (1 bytes, 2 words), zeroed |
| `0xBC` | `RET2` | b | Returns the top two values (a `long` or float) |
| `0xBE` | `COM` | | ~*t* |
| `0xC0` | `AGETGLBJZB` | g l r | `AGETGLB` *g l*, then `JZB` *r*: a byte array's element tested and jumped on, never pushed. `0xC0`-`0xD8` are behind `EXT` because the opcode audit (benchmarks and ordinary programs) found them cold: the unproved scan is never run, then forms run a handful of times |
| `0xC2` | `AGETLL` | l l | Pushes the element of the array in the first local at the index in the second |
| `0xC4` | `AGETLLB` | a l | `AGETLL` *a l* for a byte array |
| `0xC6` | `ASETLLB` | a l | `ASETLL` *a l* for a byte array |
| `0xC8` | `XOR` | | *s* ^ *t* |
| `0xCA` | `NEG` | | -*t*, checked `int` |
| `0xCC` | `DIV` | | *s* / *t*, `int`, truncated toward zero; by 0 faults 0x04; -32768 / -1 faults 0x0D |
| `0xCE` | `ADDULL` | l l | The first local += the second, checked `uint` |
| `0xD0` | `MOD` | | *s* % *t*, `int`, with *s*'s sign; by 0 faults 0x04 |
| `0xD2` | `JGTU` | r | Pops *s* and *t*; jumps if *s* > *t*, unsigned |
| `0xD4` | `JNZ` | a | Pops; jumps if not 0 |
| `0xD6` | `DROP` | | Drops the top |
| `0xD8` | `PSUBI` | l b | Pushes local *l* - *b*, checked `int` |

The float part's, in `hvmf` only. A float is two values like a `long` (the low word on top): IEEE
single, rounded to nearest; `x / 0` is infinity and `0 / 0` NaN, with no fault.

| Opcode | Name | Operand | Does |
|---|---|---|---|
| `0x48` | `FADD` | | *s* + *t* |
| `0x4A` | `FSUB` | | *s* - *t* |
| `0x4C` | `FMUL` | | *s* * *t* (its first use keeps 2K of tables in the heap) |
| `0x4E` | `FDIV` | | *s* / *t* |
| `0x50` | `FNEG` | | -*t* |
| `0x52` | `FEQ` | | *s* == *t*: a bool (NaN equals nothing) |
| `0x54` | `FNE` | | *s* != *t* |
| `0x56` | `FLT` | | *s* < *t* |
| `0x58` | `FLE` | | *s* <= *t* |
| `0x5A` | | | (`FGT`: a primary instruction) |
| `0x5C` | `FGE` | | *s* >= *t* |
| `0x5E` | `FFROML` | | The `long` *t* as a float |
| `0x60` | `FTOL` | | The float *t* as a `long`, toward zero; past a `long` faults 0x08 |
| `0x62`-`0x66` | | | (`FADDL`, `FSUBL`, `FMULL`: primary instructions) |

## Services

| `SYS` | Service | Takes | Leaves |
|---:|---|---|---|
| 0 | `WriteChar` | a character | |
| 1 | `WriteString` | a string | |
| 2 | `WriteLn` | | |
| 3 | `WriteInt` | an `int` | |
| 4 | `WriteUInt` | a `uint` | |
| 5 | `WriteLong` | a `long` | |
| 6 | `IntToString` | an `int` | its text, a string |
| 7 | `UIntToString` | a `uint` | its text |
| 8 | `LongToString` | a `long` | its text |
| 9 | `ReadChar` | | a character (waits) |
| 10 | `IsAvailable` | | a `bool`: a character (or a break) waits |
| 11 | `IsBreak` | | a `bool`: Ctrl+C or the NMI button (cleared) |
| 12 | `Millis` | | a `long`: milliseconds since reset |
| 13 | `Seconds` | | a `long`: seconds since reset |
| 14 | `Delay` | a `uint`: milliseconds | |
| 15 | `PinMode` | pin, mode (0 in, 1 out) | |
| 16 | `PinRead` | pin | a `bool` |
| 17 | `PinWrite` | pin, value | |
| 18 | `ArgCount` | | the arguments, the program's name first |
| 19 | `ArgGet` | an index | the argument, a string (`""` past the last) |
| 20 | `Die` | a code | (faults with the code) |
| 21 | `Chain` | a string | the shell runs it after the program; refused, faults 0x11 |
| 22 | `MemAvailable` | | a `uint`: free heap bytes |
| 23 | `FileExists` | a path | a `bool`: a file or a folder of that name |
| 24 | `FileDelete` | a path | (the file, or an empty folder, deleted) |
| 25 | `FileSize` | a path | a `long`: its length (0 if none) |
| 26 | `FileRename` | a path, its new path | a `bool`: renamed or moved |
| 27 | `FileOpen` | a path | a file: 1 (reading), or 0 (none) |
| 28 | `FileCreate` | a path | a file: 2 (writing, the file made empty), or 0 |
| 29 | `FileRead` | a file | a byte: the next (0 at the end, which closes the file) |
| 30 | `FileReadLine` | a file | a string: up to the next 10 (dropped), every 13 dropped; `""` at the end, which closes the file |
| 31 | `FileAppendByte` | a file, a byte | |
| 32 | `FileAppendString` | a file, a string | |
| 33 | `FileFlush` | a file | (the file closed: what was appended is on the card) |
| 34 | `FileIsValid` | a file | a `bool`: it is the open file |
| 35 | `DirExists` | a path | a `bool`: a folder of that name |
| 36 | `DirCreate` | a path | (the folder made; its parent must exist) |
| 37 | `DirCount` | a path, a `bool` (folders) | a `uint`: its folders, or its files |
| 38 | `DirName` | a path, a `bool` (folders), an index | a string: that folder's or file's name (`""` past the last) |
| 39 | `CurrentDirectory` | | a string: the current folder's path (`/`, or `/bin/sub`) |
| 40 | `FloatToString` | a float, the digits after the point (at most 9) | a string: its text, rounded half away from zero (`hvmf` only) |

**Files.** One file is open at a time (the BIOS's single `FILE*`); the services keep which, and
how (1 reading, 2 writing), at `0x7B`. A file's value is 1 or 2 while it is that open file, and
any other is invalid: a file used for the other kind of operation is closed, a reader closes at
its end, a writer at `FileFlush`, and whatever file is open is closed when the program ends,
however it ends, so nothing appended is lost. Opening or creating a file while one is open faults
0x11. A refusal (a missing file, a folder that cannot be made) is the service's answer, and does
not become the program's exit status.

## Faults

A fault prints `fault 0xNN at 0xOOOO` (the offset in the image just past the instruction's opcode
or operand) and ends the program with the exit status `Failed`; the IDE's line map turns the
offset into the source line. Ctrl+C or the NMI button ends it wherever it is.

| Code | Fault |
|---|---|
| 0x01 | List index out of range |
| 0x03 | No such key in a dictionary (`DGET`, `DREM`) |
| 0x02 | Array index out of range |
| 0x04 | Division by zero |
| 0x05 | String index out of range |
| 0x06 | More than 255 calls deep (`hvmd`: 224) |
| 0x07 | The value stack: fewer than 32 values free above a frame |
| 0x08 | A cast out of range (`CHK15`, `CNVB`, `FTOL`) |
| 0x09 | A variant unboxed into another type than the one it holds (`UNBOX`) |
| 0x0A | No such service |
| 0x0B | The VM's pages could not be taken |
| 0x0C | Out of memory |
| 0x0D | Overflow, or a value out of range |
| 0x0F | A call through a delegate that holds none (`CALLI` of 0) |
| 0x11 | The BIOS refused (`Chain`); a second file opened while one is open |
| other | `Die`'s code |

## The `.hsa` language (the IDE's `Hasm`)

```
; a comment
.CONST
    SEVEN       7               ; a constant: a number, a character ('x') or a constant
.DATA
    HELLO       "Hello\n"       ; a string literal (\n, \r, \t; \ before any other character keeps it)
    byte TABLE  1, 2, SEVEN     ; bytes
    word WORDS  0x1234, -2      ; words
.GLOBALS
    word COUNT                  ; a global of one value
    long TOTAL                  ; or of two
.FUNC Add                       ; a method
    ENTER 0
    PUSHL 1
    PUSHL 0
    ADD
    RET1 2
.MAIN                           ; the entry
    ENTER 0
loop:                           ; a label, this method's own
    PUSHIB 2
    PUSHIB 3
    CALL Add
    SYS 3
    RET 0
```

- The sections may come in any order and more than once; the image holds data and code in the
  order the source gives them.
- An operand is a number (decimal, `0x` hex, `'c'`, with `-`), a constant, or a name: a label of the
  same method, a method, data or a global. A name may be used before it is defined; a constant may
  not.
- An error is a message and its line (`Undefined symbol on line 12`).

## Figures

The samples (`Applets/Hopper/VM/Samples`, built by the IDE), from the Enter to the prompt
(loading `hvm` and the program included), at 14.7456 MHz:

| Program | Cycles | Seconds |
|---|---:|---:|
| `hello` | 389,582 | 0.026 |
| `fibo` (Fibo(16), 3193 calls) | 2,591,883 | 0.18 |
| `sieve` (10 iterations) | 217,878,697 | 14.78 |
| `mandel` | 98,029,351 | 6.65 |
| `crunch` | 90,226,102 | 6.12 |

The samples use only the plain instructions; the compiler's code uses the fused ones, and runs
Reggie's listings faster ([Docs/Hopper.md](../../../../Docs/Hopper.md#210-size-and-speed)).

[Benchmarks/README.md](../../../../Benchmarks/README.md#the-same-work-in-several-languages) sets them
beside assembly and C. Tests: `tests/Hopper6502.Bios.Tests/HvmTests.cs` (every instruction and
service, the faults, Ctrl+C), `tests/Hopper6502.Hopper.Tests` (the tables, the IDE's Hasm).

## hvmd, the debugger's VM

The IDE's debugger works the same way with the emulated board and a real one (under the Real Board
Console it sends `hvmd` and the debug build to the board through `receive`, then types `hvmd /name`): it talks to `hvmd` over
the serial line, with Reggie-16's machine-mode lines (`Hopper_Debugger.md` §4). Nothing in the IDE
reads the board's memory behind the program's back.

**A debug build** (`HopperOptions.Debug`, which the IDE uses for F5) has a `LINE` before the first
instruction of each source line's code: `EXT 0x7A`, then a word, the file's number times 2048 plus
the line. A method's `ENTER` and the globals' initialisers have none, so a program stops first in
`Hopper()` and a step into a method stops at its first statement. A debug build also sets bit 1 of
its flags, and it comes with a `.hsym` (`src/Hopper6502.Hopper/Compiler/HopperSymbols.cs`).
The `.hsym` holds the files, the methods' offsets, the globals, the parameters and locals, and each
`LINE`'s offset; the debugger reads it and `hvmd` never does. `LINE` is the only instruction a debug
build adds: without the `LINE`s its code is the plain build's.

**At each `LINE`**, `hvmd` does each line the debugger has sent. It then stops if:
- a breakpoint is on that line;
- a step says so: into, at a new line or another call depth; over, at a new line at the same depth
  or shallower; out, once the depth is less;
- `!` asked it to stop.

To stop, it sends `stop W` and does what the debugger sends until it is told to go on. It stops at
the program's first line before anything else. A step out stops at the caller's next line, since the
rest of the calling line has no `LINE` of its own.

| The debugger sends | `hvmd` |
|---|---|
| `c` | Goes on (to a breakpoint) |
| `s`, `n`, `o` | Steps into, over, out |
| `!` | Stops at the next line |
| `b W`, `d W` | Sets, clears a breakpoint on `LINE W` (16 at most); answers `ok` |
| `D` | Clears every breakpoint; answers `ok` |
| `r` | Answers `r P B C S F G`: the program counter's offset in the image, the image's address, the call stack's depth (`CSP`), the value stack's pointer (X), the frame's base (`BP`), the globals' address |
| `m A N` | Answers `m A HH..`: N bytes (64 at most) from address A |
| `k HH..` | Keys for the program: its `IO.Read` and `IO.IsAvailable` take them from a 16-key ring |
| `q` | Ends the program |

Numbers are hex, and each line ends with CR or LF.
- **Answers:** `hvmd` sends each answer, `stop W`, `?` (a line it does not know) and `end` (the
  program has ended, a fault's message before it) in an APC frame: `ESC _` text `ESC \`. A terminal
  shows nothing for a frame, so the frames and the program's own output share the line. The IDE
  (`src/Hopper6502.Ui/Core/HopperRemote.cs`) takes the frames out before the console sees the rest.
- **Silent commands:** `c`, `s`, `n`, `o`, `!` and `k` have no answer.
- **Keys:** the program's keys come only through `k`. The IDE sends what is typed at the console that
  way, 12 keys a line. Ctrl+C still goes as it is: the BIOS breaks the program.
- **Memory:** `hvmd` keeps its state in zero page 0x88-0x9A, and its breakpoints (0xDCE0), keys
  (0xDDE0) and the line it reads (0xDEE0, 31 characters) above the call stack's 224 entries: its
  calls stop there (fault 0x06), so the `EXT` handlers have page 0xD9 to themselves.
- **Call stack:** the debugger reads it with `m` from `CSLO` (0xDC00) and `CSHI` (0xDD00), the
  return addresses, and `CSBP` (0xDE00), each caller's `BP`, `CSP` deep.
- **Variables:** a frame's locals and parameters are its slots in the value stack (`VSLO` 0xDA00 and
  `VSHI` 0xDB00 from its `BP`), and the globals are at `r`'s G. Objects are read from the heap the
  same way, all with `m`, in 64-byte blocks the IDE keeps until the program goes on.

What debugging costs: `hvm` and `hvmf` nothing (the stub is only in `hvmd`). A debug build is
bigger by 4 bytes a line, and it runs slower on `hvmd`: each line is a `LINE` instruction that tests
the breakpoints and the step (exactly, at every line), and every 32nd line also asks the BIOS whether
the debugger has sent anything (a pause, a breakpoint set while the program runs, keys), so those take
effect within 32 lines; and a `LINE` between two instructions keeps the optimiser from fusing them.
Measured with the debugger going on from the first stop:

| Benchmark | Plain build on `hvmf` | Debug build on `hvmd` |
|---|---:|---:|
| Sieve (193 bytes; debug 284) | 118,388,312 cycles | 230,876,115 cycles (1.95 times) |
| Fibo (125 bytes; debug 157) | 2,080,174 cycles | 2,900,252 cycles (1.39 times) |

Tests: `tests/Hopper6502.Bios.Tests/HvmdTests.cs` (the protocol on the emulated board), and
`DebugBuildTests` and `HopperRemoteTests` (the build and the IDE's side).

## Open issues

- Speed: the compiled sieve is 14 times assembly ([Docs/Hopper.md](../../../../Docs/Hopper.md#210-size-and-speed)
  has where its cycles go).
- `MULL` gives the low 32 bits unchecked; `DIVL` of -2147483648 by -1 is not caught.
- An `hvm` start takes about 310,000 cycles: loading `hvm` (13 KB) is most of it. A float
  program run by its name pays that, then `hvmf`'s start (17 KB) as well.

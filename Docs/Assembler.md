# Hopper 6502 Assembler

The BIOS and its applets are written in **Hopper Assembly**: ordinary 65C02 instructions
inside a C#-style structure of units and methods, with structured `if`, `loop` and `switch`
statements instead of hand-written branch labels.

This page describes the language as the toolchain in the Hopper repository implements it
(`Source/Compiler/65asm.hs`, `PreProcess.hs`, `CodeGen/Asm6502.hs`, `65opt.hs`, `65gen.hs`)
and as the BIOS and applet sources use it.

---

## Toolchain

Four steps turn a `.asm` file into an Intel HEX image. They run inside the Hopper environment:

| Step | Command | Does |
|------|---------|------|
| 1 | `preprocess MyProg.asm -a` | Parses units, constants, enums, methods and `#define`s; writes the symbol file |
| 2 | `65asm MyProg` | Assembles each method that is actually called into machine code |
| 3 | `65opt MyProg` | Optimises across methods (see [Optimiser](#optimiser)) |
| 4 | `65gen MyProg` | Places methods, resolves addresses, writes `MyProg.hex` (`-b` writes `.bin`) |
| - | `65dasm MyProg` | Optional listing / disassembly |

Only methods reachable from `Hopper()`, `IRQ()` or `NMI()` are emitted: unused code costs
nothing.

The IDE's assembler (`src/Hopper6502.Asm`) does all four steps in one call,
`Assembler.Assemble(path, options)`. Its `AssemblyResult` holds the memory image, the
messages, the line map, methods, data, symbols, Intel HEX (`ToIntelHex()`) and a listing
(`ToListing()`: each method with a header, then address, bytes and source line, the data,
the vectors and the symbol table).

---

## Program structure

### Programs and units

A source file holds one `program` or one `unit`. A program pulls in units with `uses`:

```hopper
program Blink
{
    #define CPU_65C02S                 // choose the instruction set first
    #define HOPPER_BIOS_APPLET         // build as a BIOS applet (loads at 0x0B00)

    uses "System/Definitions"          // path relative to this file, no extension
    uses "System/Print"

    Hopper()                           // entry point
    {
        // ...
    }
}
```

```hopper
unit Print
{
    friend Shell;                      // Shell may use this unit's private members

    Char()  { /* ... */ }              // public method
    hexDigit() { /* ... */ }           // private method
}
```

- **`Hopper()`** is required in the program and must have no overloads.
- **`IRQ()`** and **`NMI()`** are optional interrupt handlers. They are placed in the
  vectors automatically and end with `RTI`.
- Names are referenced as `Unit.Name`; the prefix may be left off when nothing else
  has that name.

### Visibility

The case of the first letter decides who can see a name:

| First letter | Visibility |
|--------------|------------|
| Upper case (`Initialize`, `CursorCol`) | Public: any unit |
| Lower case (`calcOffset`, `sbWidth`) | Private: this unit and its `friend` units |

Using another unit's private constant or method is an error (`'Print.hexDigit' is private`).
As in Hopper, an unqualified lower-case name is looked up only in the current unit, so a
friend writes the unit name (`Print.hexDigit()`, not `hexDigit()`). Enum and flags members
are not checked. Only methods that are used are assembled, so only they are checked.

### Comments

`// to end of line` and `/* block */`.

---

## Declarations

Only constant declarations are allowed. There are no variables, no initialised globals,
no `record`s, `delegate`s, properties, method arguments or return types. RAM is used by
naming addresses with constants.

### Constants

```hopper
const byte  CursorRow   = 0x58;                   // a zero page location
const uint  LineBuffer  = 0x0700;                 // a 16-bit address
const uint  HexBuffer   = LineBuffer + 64;        // constant expression
const byte  Mask        = 0b00100000;
const char  Prompt      = '>';
const string Greeting   = "HELLO\n";              // null-terminated bytes in ROM
const byte[] BitMasks   = { 0b00000001, 0b00000010, 0b00000100, 0b00001000,
                            0b00010000, 0b00100000, 0b01000000, 0b10000000 };
```

- The types are `byte`, `char`, `bool`, `uint`, `int`, `word`, `long` and `string`, plus enum
  names; `[]` after a type makes an array (`uint`, `int` and `word` arrays have 2-byte elements).
- `byte` constants that are below `0x100` are assembled with zero page addressing.
- A `string` or array constant's name is the address of its data:
  `LDA Greeting, X` or `LDA #(BitMasks % 256)`.
- A label inside an array's braces names the address of the element after it, as a `uint`
  constant of the unit: `const byte[] il = { 1, 2, again: 3, again % 256, again / 256 };`.
  The array may hold its own labels' addresses. GIBL's IL table (`Applets/GIBL`) is written
  this way.
- Literals: decimal `42`, hex `0x2A`, binary `0b00101010`, character `'A'`,
  and escapes such as `'\n'` in strings.

Convention for a block of zero page: one base constant plus offsets, with `L`/`H`
names for each byte of 16-bit values.

```hopper
const byte mySlots  = 0x58;
const uint Pointer  = mySlots+0;     // used with [Pointer], Y
const byte PointerL = mySlots+0;
const byte PointerH = mySlots+1;
```

### Enums and flags

```hopper
enum DirWalkAction
{
    Count = 0,
    Print = 1,
    FindFile = 2,
}

flags MessageExtras
{
    None        = 0x00,
    PrefixSpace = 0x01,
    SuffixColon = 0x02,
}
```

Use members as `LDA #DirWalkAction.FindFile` or `CMP #MessageExtras.PrefixSpace`, and
`MessageExtras.PrefixSpace | MessageExtras.SuffixColon` in constant expressions.

### Constant expressions

Operands, constants and `case` labels accept compile-time expressions with
`+ - * / % << >> & |` and parentheses. Common idioms:

```hopper
LDA #(Greeting % 256)      // low byte of an address   (also: & 0xFF)
LDA #(Greeting / 256)      // high byte                (also: >> 8)
LDA #(MessageExtras.SuffixSpace | MessageExtras.SuffixColon)
```

A bare parenthesised operand is rejected (`simple (nn) considered dangerous, did you mean [..]?`)
because it looks like indirect addressing; use `[..]` for indirection.

### `reserve`

```hopper
reserve 0xF000, 256        // keep 256 bytes at 0xF000 free (memory-mapped I/O)
```

### `embed`

```hopper
const byte[] oledDriver = embed "Oled" at 0x0B06;
```

Assembles another program (the file named, relative to this one; `.asm` added if it has no
extension) to run at the address after `at`, and keeps its image as this byte array: its length
in two bytes (low first), then the bytes. The embedded program must be an applet
(`#define HOPPER_BIOS_APPLET`); it gets the same predefined symbols. Start the embedded
program with a jump table in `Hopper() noopt` so its entries sit at known addresses. An error in
the embedded program is reported at the `embed`.

### Overlays: `overlay N;`

```hopper
overlay 1, 1;                         // demo.001, the first of a group
    greet() { ... }
overlay 0;                            // the program again
    Greet() noopt { JSR POvl.Call  JMP greet  BIT 0x0101 }
```

A program for the BIOS too big for memory keeps some of its methods in files beside it
(`demo.001`, `demo.002` ...), loaded when they are called:

- `overlay N;` (N a number, 1-63) among a unit's declarations: the methods and `string` constants after
  it are in overlay N, until `overlay 0;` (the program again) or another. Arrays (`const byte[]`)
  stay in the program, so what they hold is kept when an overlay goes.
- `overlay N, 1;` starts a group. The overlays of a group take turns in one area, as big as the
  largest of them. The first group's area is the heap's first block (its data, on the page after the
  program), the next group's is after it.
- One assembly makes the program and its overlays: the board's asm writes the files; the IDE has them
  in `AssemblyResult.Overlays`, and Install /bin and Run put them on the card. An overlay that nothing calls has
  no file. The IDE copies an overlay's method only into the same overlay.
- A call to a method in an overlay needs the overlay in memory: call its stub, as `Greet` above,
  which `Applets/Pascal/Runtime/POvl.asm` reads (`BIT 0xGGNN`: group GG, 1-15, overlay NN). `POvl.Start`
  first takes the areas from the heap, given their end: the address of a string in one more
  overlay that starts a group (`tests/TestData/Overlays/demo.asm`).

pas writes all this for Turbo Pascal's `overlay procedure`
([Pas.md](../Applets/Pascal/Docs/Pas.md#overlays)).

### Overlays built on their own: `exports` and `at` (IDE only)

```hopper
program Demo exports                  // also makes demo.sym: the unit DemoSym
program Ov1 at DemoSym.Overlays       // assembled to run there (uses "demo.sym")
```

Each overlay is a program of its own, with its own uses of the program's units, loaded on demand
into one area by `Applets/System/Overlay.asm`. pas is built so. The board's asm does not take these:

- `program Name exports`: all the program's own methods are assembled (not only those
  `Hopper()` reaches), and its symbols are written as a unit of constants, `NameSym`
  (`AssemblyResult.SymbolUnit`):
  `Overlays`, where overlays run (the heap's first block's data, on the page after the program),
  and each method, string and array placed, as `Unit_Name` (`DemoSym.Demo_Shared`).
- `program Name at address`: the program is assembled to run at that address (a constant, worked
  out once the units are read) and written as data, not a program to run (`AssemblyResult.IsAt`).
  An overlay is such a program: it `uses "demo.sym"` (a `uses` path with an extension other than
  `.asm` is taken as it is when `name.asm` is not there), calls the program's own code by its
  constants (`JSR DemoSym.Demo_Shared`), and starts with its entries' jump table:
  `Hopper() noopt { JMP first  JMP second ... }`, so entry KK is at the area + 3 KK. A unit the
  program has is called by its own names (`Print.Char();`): a method, string or array with a
  constant `Unit_Name` in the unit that has `Overlays` is not assembled again, its address is
  the constant's. The overlay may `uses` the unit for its constants and the rest of its methods
  (assembled into the overlay).
- The program calls an overlay's entry through a stub that `Overlay.Call` reads:
  `Greet() noopt { JSR Overlay.Call  BIT 0x8001 }` (`BIT 0x8000 + KK * 256 + NN`: overlay NN, entry
  KK). Its `Hopper()` first calls `Overlay.Start` with the number of overlays, which takes the area
  from the heap, as big as the largest overlay. `Overlay.Call` loads the overlay when another is
  there and loads the caller's back when it returns, so any call works, recursion too; A, X, Y
  and the flags pass both ways, and IDX, IDY, ACC and STR are kept across a load.
- The IDE builds a program's overlays with it: `name.001.asm`, `name.002.asm` ... beside
  `name.asm`, as many as there are, each with the program's symbols as `name.sym`
  (`AssemblyResult.Overlays`; their errors are the program's). Install /bin and Run put them on
  the card as data files `name.001` ... beside the program. An exporting program's own methods are
  entries for the optimiser, so none is dropped or copied into another.

---

## Instructions

Mnemonics are upper case, one per line (several may share a line), with **no semicolon**.
The instruction set depends on the CPU define:

| Define | Instructions available |
|--------|------------------------|
| *(none)* | NMOS 6502 |
| `CPU_65C02` | + `BRA`, `STZ`, `TSB`, `TRB`, `PHX`, `PLX`, `PHY`, `PLY`, `WAI`, `STP`, `INC A`, `DEC A`, `BIT #`, `BIT zp,X`/`abs,X`, `JMP [abs,X]`, `[zp]` addressing |
| `CPU_65C02S` | + `RMB0`-`7`, `SMB0`-`7`, `BBR0`-`7`, `BBS0`-`7` |
| `CPU_6502` | All of them in the source; the program is written with the NMOS 6502's ([Small code](#small-code)) |

Using an instruction or addressing mode the selected CPU lacks is an assembly error. If both
defines are present, `CPU_65C02` wins (as in Hopper's 65asm). The encodings are checked
against an independent assembler (`tests/Hopper6502.Asm.Tests/Data/Encodings.txt`).

### Addressing modes

Indirection uses **square brackets**, not parentheses.

| Mode | Syntax | Example |
|------|--------|---------|
| Implied | `OP` | `INX` |
| Accumulator | `OP A` or `OP` | `ASL A` |
| Immediate | `OP #value` | `LDA #0x20`, `LDA # Char.Escape` |
| Zero page / absolute | `OP address` | `STA ZP.TOP0`, `STA 0x0700` |
| Indexed | `OP address, X` / `, Y` | `LDA LineBuffer, X` |
| Zero page indirect (65C02) | `OP [zp]` | `LDA [ZP.IDX]` |
| Indirect indexed | `OP [zp], Y` | `STA [ZP.STR], Y` |
| Indexed indirect | `OP [zp, X]` | `LDA [ZP.IDX, X]` |
| Absolute indirect | `JMP [address]` | `JMP [ZP.BIOSDISPATCH]` |
| Absolute indexed indirect | `JMP [address, X]` | `JMP [opCodeJumps, X]` |
| Relative | `Bxx +n` / `Bxx -n` / `Bxx label` | `BNE -5` |
| Zero page relative (65C02S) | `BBSn zp, +n` | `BBS7 ZP.FLAGS, +3` |

### Method calls

Calling a method is written like a C# call with empty parentheses, ending in `;`:

```hopper
Serial.WriteChar();        // JSR Serial.WriteChar
Print.NewLine();
```

Methods take no arguments and return nothing: pass values in registers, flags or
zero page (by convention C set = success).

---

## Structured statements

Statements such as `if`, `loop`, `switch` and calls are C# style; keywords `break;`,
`continue;` and `return;` end with a semicolon. Every body is a `{ }` block.

### `if`

The condition is a **processor flag**, tested as it stands after the previous instruction:

| Condition | True when | Branch |
|-----------|-----------|--------|
| `Z` / `NZ` | zero flag set / clear | `BEQ` / `BNE` |
| `C` / `NC` | carry set / clear | `BCS` / `BCC` |
| `MI` / `PL` | negative set / clear | `BMI` / `BPL` |
| `V` / `NV` | overflow set / clear | `BVS` / `BVC` |

```hopper
CMP #'Y'
if (Z)
{
    SEC
    return;
}
else if (C)
{
    // A > 'Y'
}
else
{
    // A < 'Y'
}
```

On the 65C02S the condition can also be a bit test on a zero page byte:

```hopper
if (BBS7, ZP.FLAGS) { break; }     // bit 7 set
if (BBR0, ZP.FLAGS) { /* ... */ }  // bit 0 clear
```

Code inside a branch that changes the flags does not affect the `else` arms: the test
happens once, at the `if`.

### `loop`, `break`, `continue`

`loop` is the only loop: an endless loop left with `break;`. `continue;` jumps back to the top.

```hopper
LDY #0
loop
{
    LDA [ZP.STR], Y
    if (Z) { break; }      // end of string
    Print.Char();
    INY
}
```

Counted loops are written with ordinary instructions:

```hopper
LDX #8
loop
{
    // ...
    DEX
    if (Z) { break; }
}
```

### `switch`

`switch` compares **A, X or Y** with constant byte `case` labels:

```hopper
switch (A)
{
    case Char.EOL:
    case 0x0D:                    // several labels share one block
    {
        break;                    // leaves the ENCLOSING loop
    }
    case Char.Backspace:
    {
        // ...
    }
    default:                      // optional, must be last
    {
        // ...
    }
}
```

- Cases **never fall through**; each block ends the `switch`.
- `switch` is not a loop: `break;` and `continue;` inside a case act on the enclosing `loop`.
- Each `case` costs a compare and branch. When switching on X or Y where every case is a
  single method call, there are more than 8 cases plus a `default` that is also a single
  call, and nothing follows the `switch` (it ends the method, or `return;` comes next), the
  assembler builds a jump table instead (not with `SMALLCODE`, not in `IRQ()`/`NMI()`).
  `SysCalls.SystemCallDispatcher` in the BIOS is one:

  ```hopper
  CPX #(highest case + 1)    // values above the table go to the default
  BCC +3
  JMP default
  PHA                        // A is preserved
  LDA lowBytes, X
  STA 0x20                   // zero page 0x20-0x21: the switch jump slot
  LDA highBytes, X
  STA 0x21
  PLA
  JMP [0x0020]               // the called method returns to this method's caller
  // low bytes, then high bytes, of the method for each value 0 .. highest case
  ```

### `return`

`return;` emits `RTS` (or `RTI` in `IRQ()`/`NMI()`). Falling off the end of a method returns too.
`Hopper()` in a ROM program ends with `STP`; in an applet it ends with `RTS` back to the BIOS.

### Nested blocks

A bare `{ ... }` block may be used to group statements.

### Labels

For the rare case that structured statements do not fit, a method can contain labels:

```hopper
countEntry:
    // ...
    BRA countEntry
```

- Labels are local to their method and cannot be used in `inline` methods.
- `JMP label` and `Bxx label` are accepted; a conditional branch to a label that is out of
  range is assembled as an inverted short branch over a `JMP`, so it reaches any distance.
- **Label jump tables:** an array constant of an enum type with no initialiser, such as
  `const OpCode[] opCodeJumps;`, is filled in by `65gen` with the address of each label whose
  name matches an enum member. The 2-byte entry is stored at byte offset *member value*, so
  members must have even values, and `JMP [opCodeJumps, X]` with X = member value reaches the
  label. The VM applet's `Runtime.Execute()` uses this for its opcode dispatch.

---

## Method modifiers

```hopper
DirectoryFull() inline          // body copied in place of every call (no JSR/RTS)
{
    LDA #ErrorID.DirectoryFull
    commonError();
}

Execute() noopt                 // the optimiser leaves this method alone
{
    // ...
}

Run() fast                      // packed for speed, in a program that is packed (SMALLCODE)
{
    // ...
}
```

`inline` methods may not contain `return` or labels.

---

## Conditional assembly

| Directive | Meaning |
|-----------|---------|
| `#define NAME` | Define a symbol (at program level, before the code that tests it) |
| `#undef NAME` | Forget a symbol |
| `#ifdef NAME` / `#ifndef NAME` | Test one symbol |
| `#if defined(A) && !defined(B) \|\| defined(C)` | Test an expression |
| `#else`, `#endif` | |
| `#error "text"` | Stop the build with a message (string constant) |

Directives may appear at unit level and **inside methods**. Every `#if` must be closed
before the end of the method it opened in.

### Symbols the toolchain understands

| Symbol | Effect |
|--------|--------|
| `CPU_65C02`, `CPU_65C02S`, `CPU_6502` | Instruction set (default NMOS 6502): [Instructions](#instructions) |
| `ROM_1K`, `ROM_4K`, `ROM_8K`, `ROM_16K`, `ROM_48K` | Origin `0xFC00`, `0xF000`, `0xE000`, `0xC000`, `0x4000` (default `0x8000`, 32K) |
| `HOPPER_BIOS_APPLET` | Origin `0x0B00`, no reset code; `Hopper()` returns with `RTS` |
| `HOPPER_BIOS` | Reset code also seeds the BIOS dispatch vector at `0x22` |
| `RELEASE` | Every `BIT ZP.EmulatorPCL` (emulator trace hook) is dropped |
| `SMALLCODE` | Prefer size: the program's code is packed as one piece ([Small code](#small-code)), and no `switch` jump tables |
| `FAST_Name` | With `SMALLCODE`: every method of the unit `Name` is packed as a `fast` one ([Small code](#small-code)) |

Other symbols are the programs' own. The assembler predefines the board's symbols
(`AssemblerOptions.HopperSbcV2DefinesFor`): `CPU_14MHZ` (`CPU_16MHZ` at 16 MHz, `CPU_10MHZ` at 10 MHz, `CPU_8MHZ` at 8 MHz),
`W65C22_VIA` and `UART_16C550`.

### Reset code

For a ROM program the entry code before `Hopper()` is:

```hopper
CLD
LDX #0xFF
TXS
// HOPPER_BIOS only: the dispatch vector at ZP 0x22-0x23 is initialised
```

`IRQ()` and `NMI()` do **not** save registers for you: push and pull what you change.

---

## Optimiser

`65opt` works on the assembled methods, and the IDE's assembler does the same:

- removes methods that are never called, and code that can never run;
- shortens `JMP` to `BRA` where in range (65C02), and turns `BEQ` over `JMP` into `BNE`;
- collapses jumps to jumps, jumps to the next instruction, and jumps to `RTS`;
- turns a final `JSR x` + `RTS` into `JMP x` (tail call);
- copies very small methods in place of their calls: up to 4 bytes including the `RTS`,
  straight-line code without stack instructions (`PHA`, `PLA`, `TSX` ...); a method that
  is only an `RTS` disappears with its calls;
- copies a method that has only one call into its caller (no `JSR`/`RTS`: smaller, and 12
  cycles faster), unless it looks at the stack (`TSX`, more pulls than pushes), has labels
  written in the source, or its address is used;
- sends calls to a method that is only a `JMP` (a tail call) straight to its target;
- lets a branch that is out of range go to a jump in reach that leads to the same place
  (or an `RTS`, or the same tail call) instead of growing into an inverted branch over a `JMP`.

A method whose address is used (in data or an operand) is always kept. `noopt` methods are
left exactly as written, and are never copied into their callers. 65opt's rewrites of the
programmer's own instructions (`LDA #0` + `STA` into `STZ`, `LDA`/`ORA`/`STA` into `SMB`,
dropping a `CMP #0`) are not done: they depend on which registers and flags are used later.
Even so, the IDE's images are a little smaller than Hopper's: the original Hopper BIOS is 7,951
bytes against the Hopper toolchain's 8,111.

`AssemblerOptions.Optimise = false` assembles without any of this: every used method is placed as
written, in the order it is first used (from `Hopper()`), each ending with its own `RTS`, then the
data in the order it is first used; only branches and jumps that are out of reach grow, and
`inline` methods are still copied in.

`AssemblerOptions.AsTheBoard` keeps only what the board's own assembler (`Applets/Asm`,
[Asm.md](Asm.md#optimiser)) does, and it makes that program byte for byte: inside each method,
code that can never run, branch over jump, jumps to jumps, jumps to the next instruction, jumps to
`RTS` and tail calls, on the method's labels, branches, jumps, calls and returns
(`BoardOptimiser`); code copied from an `inline` method, and other instructions after a jump,
are kept as they are. Nothing is copied between methods, and a branch out of reach grows into an
inverted branch over a `JMP`.

Timing-critical code that counts cycles (bit-banged I/O, delay loops) should be `noopt`:
the optimiser makes code faster, and where it lands decides whether a branch crosses a
256-byte page (one cycle more each time it is taken).

### Small code

A program that defines `SMALLCODE` is packed as one piece after all that. The code is cut wherever execution
cannot go on, after each jump and `RTS`, and the pieces are laid out again. What each trick does:

| Trick | What happens |
|---|---|
| Order | A method that ends by calling another, or a piece that jumps to another, is put just before it, and needs no jump. Of the many orders the pieces may be in, a search takes the one with the smallest program |
| Shared endings | Code that ends the same way in several places is kept once, and the others jump into it. Where two endings have the same instructions in another order, and the order does not matter, they are made the same first |
| Shared middles | Instructions that are the same in the middle of several places become a method, and the places call it. They may have branches of their own, and one load that differs is made before the call. It costs 12 cycles each time, so it is not done in a short loop, where that would be more than 3% |
| Single calls | A method called from one place goes there, and all calls of the BIOS go by one `JMP [ZP.BIOSDISPATCH]` |
| Shared data | A string that is another one, or part of it, is not placed again. The strings and tables go before the code if that is smaller: two in the same page then share the `LDY #high` before a call |
| Short forms | `LDA zp`, `AND #0x80`, `BEQ` is `BBR7`; `LDA zp`, `ORA #bit`, `STA zp` is `SMBn`; `CMP #1` is `DEC A`; `TXA`, `STA m` is `STX m`; adding a carry to a byte is a branch and an `INC`. Only where what they leave otherwise in a register or flag is not used, and none is slower |
| Any `RTS` | A branch to an `RTS` takes any `RTS` in reach, in whichever method, so `if (Z) { return; }` is two bytes |
| Skipped loads | `LDX #1` and `LDX #2`, each followed by a jump to the same place, share the jump: the byte `0x2C` between them makes the second load the operand of a `BIT`, which does nothing but set flags. It is done for any two-byte instruction (`0x24` for a one-byte one), only where the code jumped to sets the flags before it looks at them |
| Spare code | A load of what the register holds already, a `CLC` with the carry clear, a `CMP #0` of a value just tested, a branch that is never taken, a value nobody uses: they go. A load becomes `INX` or `TXA` where that gives the same |
| Borrowed jumps | A branch that does not reach goes by way of another jump to the same place |

It follows the whole program to know what each register and flag holds, and who looks at it, so a method may count on what the one
before it left. It is the same search each time, so a program always builds to the same bytes. It takes some 3 seconds for 5K of
code, and 10 for 20K. The IDE keeps the programs it builds for `/bin`, Hopper's VMs and the BIOS, until a file they are made from changes (`BuiltPrograms`), and the
IDE in the browser carries them built.

The packed BIOS and the board's packed programs, in bytes:

| Program | As written | Packed | Smaller by |
|---|---:|---:|---:|
| `pas` (without its overlays, which are not packed) | 24,754 | 22,431 | 9% |
| `mku` | 21,022 | 19,703 | 6% |
| `hvmf` | 22,266 | 20,741 | 7% |
| `folio` | 13,569 | 12,495 | 8% |
| `cc` (its first half; `cc2` is not packed) | 12,654 | 11,232 | 11% |
| `edit` | 10,719 | 9,072 | 15% |
| `vasm` | 5,836 | 4,949 | 15% |
| `int` | 5,564 | 5,011 | 10% |
| the BIOS (without the 32 bytes it reserves) | 8,144 | 7,684 | 6% |
| `turbo` | 4,069 | 3,449 | 15% |
| `man` | 1,716 | 1,555 | 9% |

They run as fast, or up to 4% slower (`edit` typing, `mku`): a shared middle costs its call.

**`fast` methods.** `Run() fast { ... }` keeps shared middles out of a method: it calls nothing its source does not. The search also lays out its
pieces so that the way through it that comes first in the source has the fewest jumps, where that costs no bytes.
`#define FAST_FloatMul` in the program does it for every method of the unit `FloatMul`: a unit that several programs share is `fast` only in those that need
it, and the source needs no word that the board's own assembler does not know. `hvmf` has it for its floats and its integer maths: without, its
`FMandelbrot` takes 15% longer; with it, 0.6%, for 320 bytes.

**`CPU_6502`.** The source is written with the 65C02's instructions, and the program is made of the 6502's alone: one source, two builds.
It needs `SMALLCODE`, because it is the packer that knows which register is free, or 0 already:

| 65C02 | Written as |
|---|---|
| `STZ a` | a store of a register that holds 0, or one that is free and is given 0 |
| `PHX`, `PLY` ... | `TXA PHA`, `PLA TAY` |
| `LDA [zp]` | `LDA [zp], Y` with Y at 0, or `LDA [zp, X]` with X at 0 |
| `INC A`, `DEC A` | `ADC #1`, `SBC #1` with the carry known, or by way of X or Y |
| `BBR7 zp`, `SMB7 zp` ... | `BIT zp` and a branch; a store of a value with that bit |
| `BRA` | a branch on a flag whose value is known there, or `JMP` |
| `JMP [table, X]` | the address pushed, and `RTS`: the table then holds each address less one |

Where no register is free it is an error at that line, which says where the value is used: save it in the source, or load it later.

What `SMALLCODE` asks:

- **a 65C02, or `CPU_6502`**, and no overlays; a `reserve`d area only where the program starts, as the BIOS has: other programs are built as if it were not defined;
- a method that must stay in one piece, because it counts cycles or changes itself, is `noopt`. So is one with labels
  written in the source or a jump table, and one the program writes to, without being told;
- the way the BIOS is called: `X` = the call's number, then `JMP [ZP.BIOSDISPATCH]`. What a call takes in `A` and `Y`, and what it gives back in the
  carry, is as `Interface/BIOSInterface.asm` says; every call keeps `Y` and changes `X`. `PackedProgramTests` holds the packer's tables to that file;
- an applet hands nothing back to the shell in registers;
- a `const string` is never written to, as it may be part of another. A table (`const byte[]`) may be;
- the stack is used as a stack: what a method pushes it pulls, or it leaves by `TXS`. A method may drop its own return address
  (`PLA PLA`) and return to its caller's caller. A loop that pushes is followed by one that pulls as much.

In the debugger, code shared by several methods shows the source of the one it was kept from, and the
profiler counts it as that method's.

Because of the tail-call rule, a call whose return matters (for example a call into
loaded code that must come back) needs another instruction after it before the method ends.

---

## Coding conventions

The BIOS sources follow these rules (from `HopperAssemblyCodingConventions.md`):

1. **No silent failures**: report errors (set `ZP.LastError`) before failing.
2. **Name every zero page location** with a constant; document the allocation.
3. **Carry for success**: `SEC` = success, `CLC` = failure, tested with `if (C)` / `if (NC)`.
4. **Register preservation**: A is never preserved. Public methods preserve X and Y
   if they change them; private methods need not.
5. **camelCase** names; upper-case first letter only for public members.
6. Write enum members as `EnumName.Member`, also inside the declaring unit.
7. Each method has a short header: inputs, outputs, `Preserves:` and `Munts:` (registers
   and zero page it changes).

---

## Complete example

```hopper
program Hello
{
    #define CPU_65C02S
    #define HOPPER_BIOS_APPLET

    uses "System/Definitions"
    uses "System/Print"
    uses "System/Serial"

    const string greeting = "Hello from the Hopper 6502 SBC!\n";

    Hopper()
    {
        LDA #(greeting % 256)
        STA ZP.STRL
        LDA #(greeting / 256)
        STA ZP.STRH
        Print.String();

        loop
        {
            Serial.IsBreak();
            if (C) { break; }      // Ctrl-C or NMI
        }
    }
}
```

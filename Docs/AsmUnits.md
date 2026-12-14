# Pre-built units for asm

A pre-built unit is a unit file that the IDE has already assembled for the board's `asm`
([Asm.md](Asm.md)). asm can load it in place of reading the unit's source. It sits beside the
source, named after it without `.asm` and with `.u` added: `print.asm` gives `print.u`, and
`biosinterface` gives `biosinterface.u`. Both names fit the card's 15 characters.

The IDE's **Install /usr** ([IDE.md](IDE.md#usr)) builds one for each unit in `/usr/include`
that can have one, and sends it with the sources. The card the emulator fills for a blank disk
gets the C runtime's images as well. `UnitImage.Build` (`src/Hopper6502.Asm/UnitImage.cs`)
builds them with the IDE's assembler. It builds the unit as the plain build does
(`Optimise = false`), alongside the units it is read with: the System units with Definitions,
or the C runtime with CZP.

## When asm uses one

When asm reaches a unit it has not read yet, it first looks for the image beside it. It uses the
image only if all of these still hold:

- the version byte is 1;
- the source beside it has the size and checksum the image recorded (asm reads the source once to
  work these out);
- every symbol the unit's `#ifdef`, `#ifndef` and `#if` looked at is defined, or not, as it was
  when the image was built.

If any of these fails, asm reads the source as before. If a name in an image cannot be found
later (a unit renamed, say), asm starts again without images. In every case the program is the
same, byte for byte (`AsmImageTests`, `AsmTests`).

A unit gets no image if it:

- changes a symbol that its own conditions, or those of a unit it uses, look at;
- uses a name from another unit without that unit's name;
- has a constant whose value depends on an address;
- makes a switch jump table, has a label table, is a `bank` unit or uses `EmulatorPCL`;
- has more than 512 names or 254 methods and data that its bodies refer to.

`Shared.asm` and `screenbuffer.asm` get no image. Every other unit in System, Interface and the C
runtime gets one, at about 15% of its source's size.

## The format

All numbers are little-endian.

| Part | Bytes |
|---|---|
| Header | `H` `U` 1, the source's size (2), its checksum A (2) and B (2) |
| Symbols looked at | how many (1), then each: 1 if it was defined (else 0), its length (1), its characters |
| Names | how many (2), then each: its length (1), its characters |
| Block | its length (2), then the block |
| Fixes | how many (2), then each: a place in the block (2) |

The checksum is two 16-bit sums over the source's bytes: A is the sum of the bytes, and B is the
sum of each A along the way.

asm interns the names and keeps their entries in a table at 0xD400. The block goes into the token
store as an Image token. Then each fix is applied. A place of 0x8000 or more holds a name's number,
which becomes that name's entry. Any other place holds an offset in the block, which becomes its
address. Then the block's events run in order.

### Events

| Event | Bytes |
|---|---|
| A declaration | 0xF0, its kind, its name (2), then 9 bytes asm copies into the declaration as they are: dTok (2), dValue (4), dState (1), dName (2) |
| `uses` | 0xF1, the path's length (1), the path as written, a slot (2) where asm puts the unit's tokens (0 if it was read already) |
| `#define` | 0xF2, the name (2) |
| `#undef` | 0xF3, the name (2) |
| The end | 0xF4 |

The declarations come in the order asm would make them from the source, with the events between
them. The values depend on the kind:

- a unit: its own name in dName;
- a constant: its value in dValue, and Known;
- an enum member: its value, Known, and its enum's name in dName;
- a method, string or array: its body in dTok, its size in the high two bytes of dValue, and its
  flags (Inline, NoOpt, Words) with Prebuilt (0x10).

### The target table and bodies

After the events come the target table and then the bodies. Each entry in the target table is a
unit's name and a name in that unit (2 + 2) for a method or data that the bodies use. Once asm
has found it, the entry holds 0, 0 and then its declaration.

A body has its size (2), its instruction count (1, for `switch`), and the addresses of the target
table, its relocations and its uses (2 each), followed by its bytes. The bytes are laid out as
the plain build lays them out. Long branches and jumps are relaxed already.

- Relocations: how many there are (1), then each one: the bytes before it (2, counted from the end
  of the last), its form (1: 0 both bytes, 1 the low byte, 2 the high byte), an addend (2) and its
  target (1: a number in the target table, or 0xFF for the body itself). After the last one come
  the bytes left (2). asm writes the target's address plus the addend in place of those bytes.
- Uses: how many there are (1), then each target. This is the order in which a build first uses
  them, which is the order asm assembles methods and places data.

## Figures

At 14 MHz on the v2 board, from `BenchmarkTests` and `AsmTests.ArenaLeft`:

| | Without | With pre-built units |
|---|---:|---:|
| `cc hello` (cc, cc2, then asm) | 2,836,571 cycles | 3,033,312 cycles |
| asm `sieve.asm` | 4,932,076 (0.35 s) | 4,867,381 (0.35 s) |
| asm `snake.asm` | 26,118,702 (1.87 s) | 21,152,054 (1.51 s) |
| asm `fmandel.asm` | 24,436,822 (1.75 s) | 17,153,929 (1.23 s) |
| Free after `sieve.asm` | 30,842 bytes | 30,822 |
| Free after `snake.asm` | 11,464 | 14,481 |
| Free after `fmandel.asm` | 9,856 | 15,380 |

Loading an image takes three things: a lookup of the `.u`, a lookup of the source, and a read of
the whole source for its checksum. The tokenising and declarations it saves pay for that on a large
unit (Float, the OLED unit), but not on the C runtime's small ones. The BIOS reads the card's
directory on every lookup, and a lookup that fails reads all of it. This is why, even without
images, every unit costs asm a little more than it did before, and why a card full of images
makes every lookup somewhat slower. A large program gains (`fmandel`, 28% faster and 5.5 KB more
free), while `cc hello` loses (10%: cc and cc2 look files up too, on a card with more files).

## Open issues

- The source is read in full for its checksum whenever its image is used.
- An image is loaded whole, even when only part of the unit is used, so two passes gain nothing
  over one for a pre-built unit.


`mku` with no unit takes 65,286,100 cycles (4.66 s) on a card with no images (all six made),
and 9,701,120 (0.69 s) when every image is up to date (it reads each source once for its
checksum).
# Pre-built units for asm

A pre-built unit is a unit file that the IDE has already assembled for the board's `asm`
([Asm.md](Asm.md)). asm can load it in place of reading the unit's source. It sits beside the
source, named after it without `.asm` and with `.u` added: `print.asm` gives `print.u`, and
`biosinterface` gives `biosinterface.u`. Both names fit the card's 15 characters.

The IDE's **Install /usr** ([IDE.md](IDE.md#usr)) builds images for the units in `/usr/include`
whose source is at least 10,000 bytes (`UnitImage.MinSource`). For a smaller unit, asm reads the
source faster than it can look up, read and check an image, and every extra file on the card
slows every lookup. Install /usr sends each image next to its unit, and first sends
`/usr/include/images`, the list of the images it made. The card that the emulator fills for a
blank disk gets the C runtime's images and their list as well.

`UnitImage.Build` (`src/Hopper6502.Asm/UnitImage.cs`) builds an image with the IDE's assembler,
assembling the unit as the plain build does (`Optimise = false`) after one unit it counts on
without a `uses`: Definitions, or CZP for the C runtime. Anything else a unit needs, it `uses`
(`screen.asm` uses Serial). The bytes a relocation fills in are 0 in an image, so it does not
depend on where the IDE put anything.

## Made on the board: mku

`mku` (`Applets/Asm/mku.asm`, in `/bin`) makes the same image on the board, byte for byte, and
lists it in `/usr/include/images`:

```
/ $ mku /usr/include/system/float.asm
/usr/include/system/float.u: 4456 bytes
/usr/include/images: 29 bytes
```

`mku` with no unit does what Install /usr does for images: every unit of at least 10,000 bytes in
`/usr/include/system`, `/usr/include/interface` and `/usr/include/c` whose image is missing or no
longer matches its source (its size and checksum) gets a new one; an old image that a unit can no
longer have is removed; then the list is written again with the images there are. An image that
matches is left alone (`/usr/include/system/long.u: up to date`). Run it after changing a unit on
the card. (`screenbuffer` has lost its `.asm` on the card, so it is not looked at.)

mku is asm built with `MKU` defined: asm's own units, whose `#ifdef MKU` parts call `Writer.asm`
(asm itself is the same program without them, `MkuTests.AsmIsTheSameWithoutMkusParts`). It reads
Definitions (`/usr/include/system/definitions.asm`), or `czp.asm` beside a unit in a folder named
`c`, then the unit, from source; the units they use may be pre-built. While it reads, it notes the
symbols the unit's conditions look at, its `uses` lines, each `#define` and which file uses which.
Then it works out the unit's constants and members, and compiles every method, string and array
with asm's own code generator at address 0 into its token store, noting each place that takes an
address and what each body uses. An operand that takes an address is evaluated again with its
target at other addresses, as `UnitImage` does, to find whether it is the address plus a constant
or its low or high byte. Last it numbers the targets and names and writes the image beside the
unit, in lower case, and adds it to the list if it is not there.

A unit that cannot have an image (the list above, or a unit that is a program) gets none, and mku
says why: `/t/u.asm: no image: a name of another unit without its unit`. The file is written only
once the image is whole: if the card fills up, the BIOS abandons the save and an old image stays
as it was (and its checksum still decides whether asm trusts it). mku keeps every body in one
pass, so a unit that does not fit in its memory gets no image (`out of memory`).

`MkuTests` checks that mku's image of each unit Install /usr gives one (Float, Long, screen,
ZeroPage, CMath, COled) and of a unit with every kind of declaration and relocation is the IDE's
byte for byte, that both refuse the same units, and that asm builds the C samples the same with
mku's images. At 14 MHz:

| Unit | Source | Image | mku |
|---|---:|---:|---:|
| `float.asm` | 25,313 | 4,456 | 17,101,525 cycles (1.22 s) |
| `long.asm` | 13,316 | 2,254 | 10,581,017 (0.76 s) |
| `screen.asm` | 16,301 | 5,183 | 15,261,387 (1.09 s) |
| `zeropage.asm` | 12,303 | 3,753 | 9,400,910 (0.67 s) |
| `cmath.asm` | 10,995 | 1,653 | 5,660,591 (0.40 s) |
| `coled.asm` | 13,417 | 2,570 | 8,120,819 (0.58 s) |

mku's code is 17,826 bytes; its names and declarations grow down from 0xC000, and the writer keeps
its lists in 0xC000-0xCFFF.

## When asm uses one

At the start of a build, asm reads `/usr/include/images`. When it reaches a unit it has not read
yet, it looks for an image only if that list names the unit's image (Install /usr lists those
in `/usr/include`; mku lists any it makes). A unit that is not listed is read from source and
costs no lookup. It
uses an image only if all of these still hold:

- the version byte is 1;
- every symbol the unit's `#ifdef`, `#ifndef` and `#if` looked at is defined, or not, as it was
  when the image was built;
- the source beside it has the size and checksum the image recorded (asm reads the source once to
  work these out, after it has loaded the image; if they differ, it forgets the image).

If any of these fails, asm reads the source as before. If a name in an image cannot be found
later (a unit renamed, say), asm starts again without images. In every case the program is the
same, byte for byte (`AsmImageTests`, `AsmTests`).

A unit gets no image if it:

- is smaller than 10,000 bytes;
- `#define`s or `#undef`s a symbol, or a unit it uses changes a symbol that its conditions look at;
- uses a name from another unit without that unit's name;
- has a constant whose value depends on an address;
- makes a switch jump table, has a label table, is a `bank` unit or uses `EmulatorPCL`;
- has an inline method with a long branch;
- has more than 512 names or 255 methods and data that its bodies refer to.

Float, Long, screen, ZeroPage, CMath and COled get images, at about 15% of their source's size.
`screenbuffer.asm` gets none.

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

`/usr/include/images` lists the images: how many (1), then each image's path in lower case (its
length, its characters).

asm interns the names and keeps their entries in a table at 0xD400. The block goes into the token
store as an Image token, which holds where it ends: after the block and the tokens of the units its
`uses` read. Then each fix is applied. A place of 0x8000 or more holds a name's number,
which becomes that name's entry. Any other place holds an offset in the block, which becomes its
address. Then the block's events run in order.

### Events

| Event | Bytes |
|---|---|
| A declaration | 0xF0, its kind, its name (2), then 9 bytes asm copies into the declaration as they are: dTok (2), dValue (4), dState (1), dName (2) |
| `uses` | 0xF1, the path's length (1), the path as written, a slot (2) where asm puts the unit's tokens (0 if it was read already) |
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
  target (1: a number in the target table; a long branch or jump in a method has the method itself). After the last one come
  the bytes left (2). asm writes the target's address plus the addend in place of those bytes.
- Uses: how many there are (1), then each target. This is the order in which a build first uses
  them, which is the order asm assembles methods and places data.

## Figures

These figures are at 14 MHz on the v2 board, from `BenchmarkTests` and `AsmTests.ArenaLeft`.
The last column is asm before pre-built units, with today's cc.

| | Without | With pre-built units | Before |
|---|---:|---:|---:|
| `cc hello` (cc, cc2, then asm) | 2,703,140 cycles | 2,798,202 | |
| asm `hello.asm` | 1,678,667 | 1,741,045 | 1,667,524 |
| asm `sieve.asm` | 4,752,187 (0.34 s) | 4,827,162 (0.34 s) | 4,740,515 |
| asm `snake.asm` | 25,831,634 (1.85 s) | 21,142,915 (1.51 s) | 25,830,926 |
| asm `fmandel.asm` | 24,034,578 (1.72 s) | 17,405,875 (1.24 s) | 24,029,663 |
| Free after `hello.asm` | 33,718 bytes | 33,522 | 35,070 |
| Free after `sieve.asm` | 31,000 | 30,804 | 32,378 |
| Free after `snake.asm` | 11,534 | 14,167 | 13,000 |
| Free after `fmandel.asm` | 9,822 | 14,312 | 11,392 |

asm's code is 13,051 bytes and ends at 0x3DFA, so its arena starts at 0x3E00 (0x3800 before).

Without images, the only cost is one lookup, for `/usr/include/images`, and the BIOS's directory
filter ([BIOS.md](BIOS.md)) answers it without reading the card. With images, asm reads the list,
looks up each image and its source, and reads the source once for its checksum. Every lookup reads
the card's directory up to the file, so the six image files and the list also make lookups a little
slower, cc's and cc2's included. A large unit repays that cost many times over: `fmandel` builds 28%
faster than before and has 2.9 KB more free. A small program pays the cost without gain: `hello`
builds 4% slower than before.

## Open issues

- The source is read in full for its checksum whenever its image is used.
- An image is loaded whole, even when only part of the unit is used, so two passes keep all of a
  pre-built unit.

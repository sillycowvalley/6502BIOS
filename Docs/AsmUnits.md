# Pre-built units for asm

A pre-built unit is a unit file that the IDE has already assembled for the board's `asm`
([Asm.md](Asm.md)). asm can load it in place of reading the unit's source. As on Unix, sources
are in `/usr/include` and compiled libraries in `/usr/lib`: a unit's image is in the folder of
`/usr/lib` that mirrors its own, named after it without `.asm` and with `.u` added.
`/usr/include/system/float.asm` gives `/usr/lib/system/float.u`, and
`/usr/include/c/coled.asm` gives `/usr/lib/c/coled.u` (`UnitImage.ImagePath`). Only a `.asm` file
in `/usr/include` can have one (a unit whose name lost its `.asm` to the card's 15 characters,
`biosinterface`, cannot).

The IDE's **Install /usr** ([IDE.md](IDE.md#usr)) builds images for the units in `/usr/include`
whose source is at least 10,000 bytes (`UnitImage.MinSource`), and for the C runtime's units in
`/usr/include/c` of at least 5,000 bytes (`MinCSource`: CMath, CMath32, COled;
`UnitImage.WantsImage`). For a smaller unit, asm reads the source
faster than it can look up, read and check an image, and every extra file on the card slows every
lookup; but a C program reads the runtime's math units together, and their images take less of asm's
room than their sources (`fmandel.asm` and `snake.asm`, [Figures](#figures)). Install /usr makes `/usr/lib` and its folders (`system`, `interface`, `c`,
`pas`), sends `/usr/lib/images`, the list of the units it made images of, and sends each image
after its unit. The card that the emulator fills for a blank disk gets the C runtime's images
(in `/usr/lib/c`) and their list as well.

A card filled before images were kept in `/usr/lib` can still hold them beside their sources
(`/usr/include/system/float.u`) and their list as `/usr/include/images`. asm does not look at
those, so Install /usr removes them: after making the folders it lists `/usr/include` and each
folder in it with `ls`, and removes `/usr/include/images` and every `/usr/include/folder/name.u`
it finds with `rm`, nothing else. On a card without them (the usual case) it types no `rm`.

`UnitImage.Build` (`src/Hopper6502.Asm/UnitImage.cs`) builds an image with the IDE's assembler,
assembling the unit as asm does (`AsTheBoard`: each method optimised on its own, an `inline`
method's body as written) after one unit it counts on
without a `uses`: Definitions, or CZP for the C runtime. Anything else a unit needs, it `uses`
(`screen.asm` uses Serial). The bytes a relocation fills in are 0 in an image, so it does not
depend on where the IDE put anything.

## Made on the board: mku

`mku` (`Applets/Asm/mku.asm`, in `/bin`) makes the same image on the board, byte for byte, in
`/usr/lib` (making `/usr/lib` and the folder in it if they are not there), and lists its unit in
`/usr/lib/images`:

```
/ $ mku /usr/include/system/float.asm
/usr/lib/system/float.u: 4528 bytes
/usr/lib/images: 31 bytes
```

`mku` with no unit does what Install /usr does for images: every unit of at least 10,000 bytes in
`/usr/include/system` and `/usr/include/interface`, and every unit of at least 5,000 bytes in `/usr/include/c`, whose image in `/usr/lib` is missing, of an older format, or no
longer matches its source or a unit it depends on (their sizes and checksums) gets a new one; an old image that a unit can no
longer have is removed; then the list is written again with the images there are. An image that
matches is left alone (`/usr/lib/system/long.u: up to date`). Run it after changing a unit on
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
or its low or high byte. Last it numbers the targets and names, writes the image in `/usr/lib`,
in lower case, and adds the unit to the list if it is not there.

A unit that cannot have an image (the list above, a unit that is a program, or a unit that is not
a `.asm` file in `/usr/include`) gets none, and mku says why:
`/usr/include/t/u.asm: no image: a name of another unit without its unit`, or
`/t/u.asm: no image: not a unit in /usr/include`. The file is written only
once the image is whole: if the card fills up, the BIOS abandons the save and an old image stays
as it was (and its checksum still decides whether asm trusts it). mku keeps every body in one
pass, so a unit that does not fit in its memory gets no image (`out of memory`).

`MkuTests` checks that mku's image of each unit Install /usr gives one (Float, Long, screen,
ZeroPage, CMath, COled) and of a unit with every kind of declaration and relocation is the IDE's
byte for byte, that both refuse the same units, that asm builds the C samples the same with
mku's images, and that an image of format 1, or one whose `zeropage.asm` or `czp.asm` changed on the
card, is not trusted and is made again. At 14.7456 MHz:

| Unit | Source | Image | mku |
|---|---:|---:|---:|
| `float.asm` | 26,325 | 4,519 | 19,441,618 cycles (1.32 s) |
| `long.asm` | 13,316 | 2,266 | 12,161,164 (0.82 s) |
| `screen.asm` | 16,323 | 5,146 | 15,521,440 (1.05 s) |
| `zeropage.asm` | 12,303 | 3,754 | 9,500,891 (0.64 s) |
| `cmath.asm` | 10,439 | 1,449 | 6,140,608 (0.42 s) |
| `cmath32.asm` | 7,234 | 1,047 | 5,040,467 (0.34 s) |
| `coled.asm` | 13,417 | 2,554 | 9,080,853 (0.62 s) |

These include making `/usr/lib` and its folder (the card has none yet) and adding the unit to the list. Float and Long depend on `zeropage.asm`, CMath, CMath32 and COled
on `czp.asm`, screen and ZeroPage on no other unit.

`mku` with no unit takes 73,606,406 cycles (4.99 s) on a card with no images (all seven made),
and 13,261,378 (0.90 s) when every image is up to date (it reads each source, and each unit an
image depends on, once for its checksum).

mku's code is 20,104 bytes; its names and declarations grow down from 0xBE00, and the writer keeps
its lists in 0xBE00-0xCFFF. It reads every unit from its source (as the IDE does), so that it sees
what each depends on.

## When asm uses one

At the start of a build, asm reads `/usr/lib/images`. When it reaches a unit it has not read
yet, it looks for an image only if that list names the unit (its path in lower case). Only then
does it work out the image's path, by putting `/usr/lib` in place of `/usr/include` and `.u` in
place of `.asm`. A unit that is not listed is read from source and costs no lookup. It
uses an image only if all of these still hold:

- the version byte is 3 (an image of an older format is left alone);
- every symbol that the `#ifdef`, `#ifndef` and `#if` of the unit, and of the units it depends on,
  looked at is defined, or not, as it was when the image was built;
- the unit's source, and the source of each unit it depends on, has the size and checksum the
  image recorded (asm reads each once to work these out: the unit's own, which is open already,
  before it opens the image; the others after it has loaded the image; if one differs, it
  forgets the image).

If any of these fails, asm reads the source as before. If a name in an image cannot be found
later (a unit renamed, say), asm starts again without images. In every case the program is the
same, byte for byte (`AsmImageTests`, `AsmTests`).

A unit gets no image if it:

- is smaller than 10,000 bytes (5,000 in `/usr/include/c`);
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
| Header | `H` `U` 2, the source's size (2), its checksum A (2) and B (2) |
| Symbols looked at | how many (1), then each: 1 if it was defined (else 0), its length (1), its characters: the unit's first, then those of the units it depends on (each name once) |
| Units it depends on | how many (1, at most 8), then each: its path on the board (its length (1), its characters), its source's size (2), A (2) and B (2) |
| Names | how many (2), then each: its length (1), its characters |
| Block | its length (2), then the block |
| Fixes | how many (2), then each: a place in the block (2) |

The checksum is two 16-bit sums over the source's bytes: A is the sum of the bytes, and B is the
sum of each A along the way.

An image depends on the units whose values or code it took: each constant and enum member its
constants, members, operands and data used, the constants and members those used in turn, and each
inline method it copied in (but not its own unit). Methods and data it only calls or points at are
not among them: they are found by name when it is loaded. A unit it depends on that changes (an
address in `zeropage.asm`, say) makes the image stale, as its own source does; mku with no unit
then makes it again.
`/usr/lib/images` lists the units that have images: how many (1), then each unit's path in lower
case (its length, its characters), such as `/usr/include/system/float.asm`. The list names the
units rather than their images because asm already has a unit's path when it asks whether it has
an image.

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
asm lays them out: optimised method by method, an `inline` method's body as written. Long
branches and jumps are relaxed already.

- Relocations: how many there are (1), then each one: the bytes before it (2, counted from the end
  of the last), its form (1: 0 both bytes, 1 the low byte, 2 the high byte), an addend (2) and its
  target (1: a number in the target table; a long branch or jump in a method has the method itself). After the last one come
  the bytes left (2). asm writes the target's address plus the addend in place of those bytes.
- Uses: how many there are (1), then each target. This is the order in which a build first uses
  them, which is the order asm assembles methods and places data.

## Figures

These figures are at 14.7456 MHz on the v2 board, from `BenchmarkTests` and `AsmTests.ArenaLeft`.

| | Without | With pre-built units |
|---|---:|---:|
| `cc hello` (cc, cc2, then asm) | 3,018,012 cycles | 3,120,589 |
| asm `sieve.asm` | 5,100,012 (0.35 s) | 5,211,399 (0.35 s) |
| asm `snake.asm` | 30,203,501 (2.05 s) | 23,027,498 (1.56 s) |
| asm `fmandel.asm` | 37,593,754 (2.55 s) | 28,479,350 (1.93 s) |
| Free after `hello.asm` | 31,086 bytes | 30,846 |
| Free after `sieve.asm` | 28,569 | 28,329 |
| Free after `snake.asm` | 8,075 | 11,370 |
| Free after `fmandel.asm` | 2,227 | 6,756 |

asm's code is 15,785 bytes and ends at 0x48A8, so its arena starts at 0x4900.

Without images, the only cost is one lookup, for `/usr/lib/images`, and the BIOS's directory
filter ([BIOS.md](BIOS.md)) answers it without reading the card. With images, asm reads the list,
reads each listed unit's source (open already) once for its checksum, looks up its image, and
reads each unit the image depends on once for its checksum (`zeropage.asm`, 12 KB, for Float or
Long; `czp.asm`, 1.7 KB, for CMath or COled). Every lookup reads the card's directory up to the
file, so the image files, the list and the folders of `/usr/lib` also make lookups a little
slower, cc's and cc2's included. A large unit repays that cost many times over: `fmandel` builds 24%
faster with them than without and has 4,529 bytes more free. The checks are still a good part of
a build: for `fmandel.c`, asm sums 67 KB of sources (2.5 M cycles of its own code, and the
reading).

## Open issues

- The source, and each unit the image depends on, is read in full for its checksum whenever the
  image is used (a unit two images depend on is read for each).
- An image is loaded whole, even when only part of the unit is used, so two passes keep all of a
  pre-built unit, and so does big mode: a program that big mode cannot fit with images (pas's
  giblp, P4's prun) is assembled again from the units' sources (`Driver.BigNoImages`), which
  costs the try (about 12 s for giblp).

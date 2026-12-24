# Hopper SBC v3

The [v2 board](../HopperSBCv2/HopperSBCv2.md) with five card slots on it, so that it takes the
Reggie-16's expansion cards (video, GPIO, real-time clock, sound, keyboard and mouse) unchanged.
It is a 5 V DIP board, as v2 is.

It is not the 3.3 V SMD board that once had this name: that one was never built and is in
[Archive/HopperSBC_3V3](../../Archive/HopperSBC_3V3/HopperSBCv3.md). The code still calls the 3.3 V board v3
(`BIOS/V3`, `HOPPER_V3`, `HopperSbcV3`, Debug → Board).

**Status:** a plan. Nothing is captured, simulated or laid out. Next step: the capture in TTLSim.

![Floor plan](Infographics/HopperSBCv3_Floor_Plan.png)

## At a glance

| | |
|---|---|
| **Kept from v2** | W65C02S, AT28C64B-15, W65C22S, TL16C550CN, DS1813, the 14.7456 MHz can, both GALs, the 74AHCT14, CompactFlash, the bus monitor (H8) |
| **Changed** | One 64K RAM for the two 32K ones; U5 and U6 reburned |
| **New** | Five slots, seven chips to drive them, 47 ohm series resistors, a 5 V terminal |
| **Gone** | The USB-B socket and the power jumper J2 |
| **Chips** | 17: v2's 11, less one RAM, plus seven |
| **Board** | About 295 x 135 mm, four layers (v2: 160 x 155 mm, two layers) |
| **BIOS** | v2's, moved to start at `0xE020`: one BIOS for both boards |

## Decisions

| Item | Choice | Standing |
|------|--------|----------|
| Slots on the SBC, no separate adapter board | yes | decided |
| Shape | wide, not tall | decided |
| North edge | the bus connectors | decided |
| East edge | the cards' own sockets, with FTDI at the bottom | decided |
| South edge | the I/O headers | decided |
| West edge | the 5 V terminal to the north, CompactFlash to the south | decided |
| Slots | north-east corner, running west to east, the cards lying over the board | decided |
| Slot spacing | 17.78 mm, as on Altoid-86 | proposed |
| Layers | four, with GND and VCC inside | proposed |
| RAM | one W24512-15 | proposed |
| Cards' addresses | 32 bytes, `0xE000`-`0xE01F` | proposed |
| Series resistors | 47 ohm on the card bus, as on Altoid-86 | proposed |
| FTDI | signals only, its 5 V pin open: the terminal is the one supply | proposed |

## Block diagram

```mermaid
flowchart LR
    CPU["U1 W65C02S"] --- BUS(("A, D, R/W"))
    BUS --- RAM["W24512-15<br/>64K"]
    BUS --- ROM["AT28C64B<br/>ROM"]
    BUS --- IO["VIA, UART,<br/>CompactFlash"]
    BUS --- H8["H8<br/>bus monitor"]
    BUS --> U5["U5 GAL<br/>decode"]
    U5 --> U6["U6 GAL<br/>v2's waits, /IRQ"]
    BUS --> CG["two card GALs<br/>window, waits, strobes"]
    CG -- "RDY" --> CPU
    BUS --> A["'541<br/>address"] --> RA["47R"] --> SLOTS["five slots<br/>2 x 40"]
    CG --> S["'541<br/>strobes, RST"] --> RS["47R"] --> SLOTS
    BUS <--> L["'245<br/>low byte"] <--> RL["47R"] <--> SLOTS
    L <--> H["2 x '574<br/>high byte"] <--> RH["47R"] <--> SLOTS
    SLOTS -- "/IRQ" --> U6
```

## The cards' addresses

The card bus is TTLSim's `Reggie16_Proposed_v2.md` §7: 16 address lines, 16 data lines, `/MEMRD`,
`/MEMWR`, RST, `/IRQ`, `/WAIT` and 5 V on 2 x 40 pins. A card answers at 16-bit words from
`0x3FC0` to `0x3FFF`. The CPU sees one byte address for each word it needs:

| CPU | Card words | Card |
|-----|-----------|------|
| `0xE000`-`0xE007` | `0x3FE8`-`0x3FEF` | Keyboard and mouse |
| `0xE008` | none | The high byte, shared by every card |
| `0xE009`, `0xE00D` | `0x3FC9`, `0x3FCD` | GPIO: direction, data |
| `0xE00A`, `0xE00B` | `0x3FCA`, `0x3FCB` | Real-time clock: index, data |
| `0xE00C` | `0x3FCC` | Unused |
| `0xE00E`, `0xE00F` | `0x3FCE`, `0x3FCF` | Sound |
| `0xE010`-`0xE017` | `0x3FE0`-`0x3FE7` | Video |
| `0xE018`-`0xE01F` | `0x3FD8`-`0x3FDF` | Free |

- **To write a word:** store the high byte at `0xE008`, then the low byte at the word's address. The
  low byte starts the access.
- **To read a word:** load the low byte from the word's address, then the high byte from `0xE008`.
- **Low-byte cards** (clock, sound, keyboard and mouse) take one access.
- **Card address lines:** A0-A2 are the CPU's. Card A5 = not A3, A4 = A3 and A4, A3 = not (A4 and not
  A3), where the right-hand sides are the CPU's lines. A6-A13 are tied high, A14 and A15 low.

**Why here.** The window is in the BIOS's 8K, which no program uses. `0xDF80` clashes with
asm, mku, the Hopper VM and the Pascal runtime. Zero page `0xC0`-`0xDF` would save a clock an
access, but the applets use it.

## Hardware

**RAM.** One W24512-15 (64K x 8, 15 ns, DIP-32, 0.3") for v2's two CY7C199-15. Its access time is the
same, and the RAM is not what limits v2's clock. It must be the -15 grade. The part is old and sold only by
brokers and surplus sellers; the maintainer has stock.

**U5 (decode).** One RAM select in place of two: low except for the I/O block, a ROM read and the
cards' window. The W24512's CS2 is tied high. One output pin comes free. The window must not
assert `/SLOW`: U6 has no count for it and would hold RDY low for ever.

**Card GALs.** They decode the window, hold RDY low for 3 or 4 clocks, and make the cards' strobes.
RDY is three-state, driven high before it is let go, as U6 drives it. The cards need strobes of
their own: the CompactFlash answers any `/IORD` or `/IOWR` with A3 low.

**Interrupt.** The cards' open-drain `/IRQ`, with a pull-up, goes to U6 pin 11 or 13 (spare, tied to
GND on v2), and U6 adds it to the CPU's `/IRQ`. Only the keyboard and mouse card interrupts.

**Series resistors.** An 8-way 47 ohm network each on card A0-A5, D0-D7 and D8-D15, and single
47 ohm resistors on `/MEMRD`, `/MEMWR` and RST, all beside their drivers. The networks stand 25.4 mm
apart: Altoid-86's, at 20.32 mm, cannot all be seated. There are none on the CPU's own bus, which
has no time to spare. PHI2 gets a footprint for 33 ohm, its value chosen on the scope.

**Power.** 5 V in on the 3-way 5.08 mm terminal Reggie-16 and Altoid-86 use (GND, VCC, GND), with
the 1N5822 across it and 100 uF. The cards draw about 0.65 A together (an estimate).

## Floor plan

The plan above is to scale from the cards' documented sizes. The small parts (the DS1813, the capacitors,
the single resistors) are not drawn. The board's size is an estimate until the layout.

| Card | Length | Past its slot, over the board | Held by |
|------|-------:|------------------------------:|---------|
| GPIO | 175.3 mm | 64 mm | Its slot |
| Video v2 | 167 mm | 56 mm | Its slot, and a bracket at its west end |
| Real-time clock, sound, keyboard and mouse | 111 mm | none | Their slots |

- The cards' east edges line up with the board's.
- The long cards clear the board by about 18.5 mm, so only low chips go under them. The ROM's
  ZIF socket and the headers with cables stay clear.
- At 17.78 mm the video card's VGA connector clears the next card by about 3.5 mm. At Reggie-16's
  15.24 mm it is about 1 mm, and that card needs insulating tape.
- The first video card (293 mm long) would lie over almost the whole width.

## BIOS

What has to change, none of it done yet:

- **Origin.** The BIOS starts at `0xE020`; the assembler's `reserve 0xE000, 32` keeps the window clear.
- **`copyRom`** starts at offset `0x20`. From 0 it would write the ROM's first 32 bytes to the cards.
- **`ver`** looks for its text from `0xE020`.
- **Size.** BIOS 1.12 leaves 42 bytes free, 10 after the window. A trial build passes the boot,
  file, folder and shell tests; `TheRamCopyIsWriteProtected` reads `0xE000`, which is the window, and
  needs another address.
- **Emulator.** It needs the window, the cards and a v3 board to choose.
- **Card drivers** wait between accesses: video 0.84 us, sound 1.25 us, the clock 2.5 us.

## Open issues

1. **The proposed choices** under [Decisions](#decisions). Closes when the maintainer has
   settled each.
2. **Timing at 14.7456 MHz.** v2 runs there with margins of -2.2 ns by the datasheets, and the
   card '541, '245 and GALs load the CPU's bus further. Closes when the capture runs in TTLSim, with
   the 10 MHz can as the fallback.
3. **The cards' own timing.** The strobes' widths are designed on paper from the cards' documents.
   Closes when each card's circuit runs against the board's capture in TTLSim.
4. **The video card's top speed.** It fails on Reggie-16 at 5 MHz, cause unknown. Closes when the
   cause is known, or the card runs from this board's strobes.
5. **The GPIO card is not built**, and no bracket hole is known on it. Closes when the card's board is final.
6. **The supply.** The 0.65 A for the cards is an estimate. Closes when each card's current is measured.

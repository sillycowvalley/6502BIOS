# Hopper SBC v3

The [v2 board](../HopperSBCv2/HopperSBCv2.md) with five card slots on it, so that it takes the
Reggie-16's expansion cards (video, GPIO, real-time clock, sound, keyboard and mouse) unchanged.
It is a 5 V DIP board, as v2 is.

It is not the 3.3 V SMD board that once had this name: that one was never built and is in
[Archive/HopperSBC_3V3](../../Archive/HopperSBC_3V3/HopperSBCv3.md).

**Status:** captured (`HopperSBCv3.ttlproj`) and simulated with all five cards in its slots
([Simulation](#simulation)). Laid out and routed ([Layout](#layout)). Its Gerbers are
checked and ready to order.

![Floor plan](Infographics/HopperSBCv3_Floor_Plan.png)

## At a glance

| | |
|---|---|
| **Kept from v2** | W65C02S, AT28C64B-15, W65C22S, TL16C550CN, DS1813, the 14.7456 MHz can, both GALs, the 74AHCT14, CompactFlash, the bus monitor (H8) |
| **Changed** | One 64K RAM for the two 32K ones; U5 and U6 reburned |
| **New** | Five slots, six chips to drive them, 47 ohm series resistors, a 5 V terminal |
| **Gone** | The USB-B socket and the power jumper J2 |
| **Chips** | 16: v2's 11, less one RAM, plus six |
| **Board** | 295 x 140 mm, four layers (v2: 160 x 155 mm, two layers) |
| **BIOS** | v2's: one BIOS for both boards |

## Decisions

| Item | Choice |
|------|--------|
| Slots on the SBC, no separate adapter board | yes |
| Shape | wide, not tall |
| North edge | the bus connectors |
| East edge | the cards' own sockets, with FTDI at the bottom |
| South edge | the I/O headers |
| West edge | the 5 V terminal to the north, CompactFlash to the south |
| Slots | north-east corner, running west to east, the cards lying over the board |
| Slot spacing | 17.78 mm, as on Altoid-86 |
| Layers | four, with GND and VCC inside |
| RAM | one W24512-15 |
| Cards' addresses | 32 bytes, `0xE000`-`0xE01F` |
| Series resistors | 47 ohm on the card bus, as on Altoid-86 |
| FTDI | signals only, its 5 V pin open: the terminal is the one supply |

## Block diagram

```mermaid
flowchart LR
    CPU["U1 W65C02S"] --- BUS(("A, D, R/W"))
    BUS --- RAM["U2 W24512-15<br/>64K"]
    BUS --- ROM["U4 AT28C64B<br/>ROM"]
    BUS --- IO["VIA, UART,<br/>CompactFlash"]
    BUS --- H8["H8<br/>bus monitor"]
    BUS --> U5["U5 GAL<br/>decode"]
    U5 --> U6["U6 GAL<br/>v2's waits, /IRQ"]
    U5 -- "/WIN" --> U11["U11 GAL<br/>card waits, strobes"]
    U5 -- "/WIN" --> U12["U12 GAL<br/>card address, RST"]
    U11 -- "RDY" --> CPU
    U11 -- "strobes" --> U13["U13 '541"]
    U12 -- "A3-A5" --> U13
    BUS -- "A0-A2" --> U13
    U13 --> RN1["RN1 47R"] --> SLOTS["H13-H17<br/>five slots<br/>2 x 40"]
    U12 -- "RST" --> R15["R15 47R"] --> SLOTS
    BUS <--> U14["U14 '245<br/>low byte"] <--> RN2["RN2 47R"] <--> SLOTS
    BUS --> U15["U15 '574<br/>high byte out"] --> RN3["RN3 47R"] --> SLOTS
    SLOTS --> U16["U16 '574<br/>high byte in"] --> BUS
    SLOTS --- RN45["RN4, RN5 10k<br/>data pull-downs"]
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

- **Address the window absolutely**, never indexed or through a pointer: those make dummy reads, and
  a dummy read is an access to a card. The same goes for `INC`, `ASL` and the like.

**Why here.** The window is in the BIOS's 8K, which no program uses. `0xDF80` clashes with
asm, mku, the Hopper VM and the Pascal runtime. Zero page `0xC0`-`0xDF` would save a clock an
access, but the applets use it.

## Hardware

The capture is v2's with these changes. Every other part keeps v2's designator.

| Part | What | Job |
|------|------|-----|
| U2 | W24512-15 (v2's U3 is gone) | 64K RAM |
| U5 | GAL22V10D-7LP `HSBC3_DEC` | v2's decode, one RAM select, and `/WIN`, the cards' window |
| U6 | GAL22V10D-7LP `HSBC3_STB_CF4` (or `HSBC3_STB_CF7`) | v2's waits and strobes, and the cards' `/IRQ` on pin 11 |
| U11 | GAL22V10D-7LP `HSBC3_CARD` | The cards' waits, RDY, strobes and buffer enables |
| U12 | GAL22V10D-7LP `HSBC3_CADR` | The cards' A3-A5, the high byte's address, RST |
| U13 | 74AHCT541 | Drives A0-A5, `/MEMRD` and `/MEMWR` to the slots |
| U14 | 74AHCT245 | The low byte, both ways |
| U15 | 74AHCT574 | The high byte the CPU wrote, to the slots |
| U16 | 74AHCT574 | The high byte the card gave, held for the CPU |
| RN1-RN3 | 8 x 47 ohm, DIP-16 | In series with U13, U14 and U15 |
| RN4, RN5 | 8 x 10k bussed, SIP-9 | Pull the slots' D0-D7 and D8-D15 down |
| R15 | 47 ohm | In series with the slots' RST |
| R16 | 1k | Pull-up on the slots' `/IRQ` |
| R17 | 33 ohm, chosen on the scope | In series with PHI2 |
| H13-H17 | 2 x 40 female | The slots |
| H7, D4 | 3-way 5.08 mm terminal, 1N5822 | 5 V in |
| C16-C21 | 100 nF | U11-U16's decouplers |

**RAM.** One W24512-15 (64K x 8, 15 ns, DIP-32, 0.3") for v2's two CY7C199-15. Its access time is the
same, and the RAM is not what limits v2's clock. It must be the -15 grade in the 0.3" DIP (`W24512AK-15`). The
part is old and sold only by brokers and surplus sellers; the maintainer has stock. Its sheet guarantees a
high of only 2.4 V, as the CY7C199's does, where the W65C02S's asks for 3.5 V: v2 runs so.

**U5 (decode).** One RAM select in place of two: low except for the I/O block, a ROM read and the
cards' window. The W24512's CS2 is tied high. The output pin that frees is `/WIN`. The window must not
assert `/SLOW`: U6 has no count for it and would hold RDY low for ever.

**Card GALs.** U11 is U6's wait counter over again, for the window alone. It cannot be shared: the
CompactFlash answers any `/IORD` or `/IOWR` with A3 low. RDY is three-state, driven high before it
is let go, as U6 drives it.

| Access | Waits at 14.7456 MHz | At 10 and 8 MHz |
|--------|------:|------:|
| A card (`0xE000`-`0xE01F` but `0xE008`) | 4 | 3 |
| The high byte, `0xE008` | 2 | 1 |

**Data.** `/MEMRD`'s rise clocks the card's high byte into U16, so the CPU can fetch it afterwards. U16
listens on the slots' side of RN3. U14 is on only inside an access, and is off before R/W can turn
it round.

**Pull-downs.** Between accesses nothing drives the slots' data lines. RN4 and RN5 hold them low, so the
CMOS inputs on them, U14's, U16's and the cards', do not float. An empty slot reads as 0.

**Interrupt.** The cards' open-drain `/IRQ` goes to U6 pin 11 (spare on v2), and U6 adds it to the
CPU's `/IRQ`. Only the keyboard and mouse card interrupts.

**Slots.** A6-A13 are tied to VCC, A14 and A15 to GND. `/WAIT` and the spare pins are open: no card
drives `/WAIT`.

**Series resistors.** The networks stand 25.4 mm apart: Altoid-86's, at 20.32 mm, cannot all be
seated. There are none on the CPU's own bus, which has no time to spare.

**GALs.** GalForge compiles the `.PLD` files in `GAL/` to the `.jed` files beside them, and the capture
carries the same ones.

**Power.** 5 V in on the 3-way 5.08 mm terminal Reggie-16 and Altoid-86 use (GND, VCC, GND), with
the 1N5822 across it and 100 uF. **Use a supply of 3 A or more.** The estimate, from the data sheets'
typical figures (a GAL22V10-7 draws 90 mA, 140 at most):

| | GALs | Total |
|---|---:|---:|
| The board, with a CompactFlash card | 4 | 0.6 A |
| Video v2 | 5 | 0.7 A |
| GPIO, with its displays | 1 | 0.15 A |
| Real-time clock | 2 | 0.2 A |
| Sound | 1 | 0.15 A |
| Keyboard and mouse | 1 | 0.15 A |
| **All of it** | **14** | **about 2 A** |

## Layout

`HopperSBCv3.epro2` is the board, placed by TTLSim's `reggie16-layout pass` from its description,
`HopperSBCv3.board.json`, to TTLSim's `PCB_LAYOUT_GUIDELINES.md`. It is routed on Freerouting. The plan at the top is
drawn from the same places.

| | |
|---|---|
| **Size** | 295 x 140 mm, M3 holes 4.5 mm in from each corner and two inside |
| **Layers** | four: signals on Top and Bottom, GND on Inner1, VCC on Inner2 |
| **Slots** | H13-H17, pin 1 to the east, the first 13.5 mm from the north edge; a card's east edge is the board's |
| **Series networks** | RN3, RN2, RN1 from the west, under the slot pins they feed, 25.4 mm apart |
| **Pull-downs** | RN4 between H16 and H17, RN5 between H15 and H16, each pin in line with the slots' pin it holds; about 5 mm high, under the cards' 8.5 mm |
| **ICs** | every one at rotation 0, notch west, each with its decoupler at its supply pin |
| **Spare hole** | one M3 hole near slot 1's west end, 102.8 mm west of the slots' middle and 3.5 mm south of it; nothing uses it |
| **Crystal** | Y1 centred on U8's pins 16 and 17, C12 and C13 in line with it |
| **Routing load** | 4.6 m/dm2, signals only (spanning trees 19.05 m) |
| **Route** | Freerouting, from `HopperSBCv3.dsn`, its session `HopperSBCv3.ses` written into the board: 144 signal nets on Top and Bottom at 0.254 mm (three short segments necked to 0.15-0.19 mm); GND and VCC on the planes; 2,395 segments, 17.9 m of track, 102 vias; the crystal's two tracks 11.6 mm each, no via |
| **Routed checks** | all 144 signal nets joined; nothing under 0.152 mm; each plane one piece with every pin on it (GND 286, VCC 121); copper 4.4 mm or more from every M3 hole's centre; the pads' nets the capture's on all 1,067. EasyEDA's DRC lists only its own renumbered Channel IDs and two net classes |
| **Gerbers checked** | the netlist rebuilt from the four copper layers and the drill files is the board's, no open and no short; 1,171 plated holes (1,069 pads, 102 vias) and 7 unplated; both planes filled; least gap 0.154 mm; least ring 0.10 mm (U9's oval pads, as on v2), 0.15 mm on the vias; every pad open in both masks, every via covered; copper 1.0 mm or more from the edge |
| **ROM's ZIF socket** | its body clears C4 by 1.9 mm and the RAM by 8.8 mm; the lever lies west along pin 1's row, clear of every part |
| **Checks** | layout check clean; the nets of the schematic inside the board file are the capture's, on all 1,067 pins |

| Card | Length | Past its slot, over the board | Held by |
|------|-------:|------------------------------:|---------|
| GPIO | 175.3 mm | 64 mm | Its slot |
| Video v2 | 167 mm | 56 mm | Its slot, as in both existing CPU boards |
| Real-time clock, sound, keyboard and mouse | 111 mm | none | Their slots |

- The cards' east edges line up with the board's.
- The long cards clear the board by about 18.5 mm, so only low chips go under them. The ROM's
  ZIF socket and the headers with cables stay clear.
- At 17.78 mm the video card's VGA connector clears the next card by about 3.5 mm. At Reggie-16's
  15.24 mm it is about 1 mm, and that card needs insulating tape.
- The first video card (293 mm long) would lie over almost the whole width.

## BIOS

One BIOS serves v2 and v3 ([BIOS.md](../../Docs/BIOS.md)): it leaves `0xE000`-`0xE01F` empty, copies the ROM
to RAM from `0xE020`, and touches the window on its own only to look for the video card at reset. What it has to spare is in BIOS.md.

The emulator has the window and its waits (`CardSlots`), the real-time clock card (`RtcCard`), the
sound card (`SoundCard`), the video card (`VideoCard`), the keyboard and mouse card (`InputCard`) and the GPIO card (`GpioCard`) ([Emulator.md](../../Docs/Emulator.md)).

A program drives the cards itself, and waits between accesses: video 0.84 us, sound 1.25 us, the
clock 2.5 us. Programs in `/bin` for the cards ([Shell.md](../../Docs/Shell.md#programs-in-bin)):

| Card | Program | What it does |
|------|---------|--------------|
| Real-time clock | `rtctest` | Tests the card, `ok` or `FAIL` a line |
| Real-time clock | `date` | Prints the time, or sets it |
| Sound | `soundtest` | Tests the card by ear, a key a sound |
| Sound | `play` | Plays a sound file |
| Video | `screen` | Shows the console on the card; the BIOS runs it at reset ([BIOS.md](../../Docs/BIOS.md#the-screen-and-its-keyboard)) |
| Keyboard and mouse | `screen` | Its keys type at the console |
| Video, keyboard and mouse | `paint` | Draws pictures with the mouse |
| Sound and video, and the mouse | `jukebox` | Plays the tunes in a folder and shows what the sound chip is doing |
| GPIO | `gpiotest` | Tests the card, `ok` or `FAIL` a line; `-i` shows its lines as inputs |
| GPIO | `chase` | Runs a lamp along its lines |

`Applets/System/Clock.asm` is the clock's driver, `Sound.asm` the sound card's and `Applets/Screen/Mouse.asm` the mouse's, for any program.
`Pins.asm` is the GPIO card's, all sixteen lines at once. One line at a time is the BIOS's: its pins 16-31 are
the card's lines 0-15 ([API.md](../../Docs/API.md#gpio)), so every language that has pins has the card's.

## Simulation

The capture runs in TTLSim with `CardTest.hex` in U4 (the capture carries it). That program:

1. copies `0xE020`-`0xFFFF` onto itself and turns the ROM off;
2. checks the write protection, the UART's scratch register and the VIA;
3. writes and reads each card in the window, waiting between accesses as the drivers must;
4. stops (STP).

The cards were TTLSim's own captures, wired into the five slots. The runs shorten the DS1813's 150 ms
reset to 5 us, and set the video card's registers to 0 at power-up (the simulator leaves them unknown).

| Clock | J1 (FAST) | Cards | Electrical faults | The board's own checks |
|-------|-----------|-------|------:|---|
| 16 MHz | fitted | none | 0 | pass; copy and test 30.8 ms |
| 14.7456 MHz | fitted | none, and all five in three slot orders | 0 | pass; 33.4 ms |
| 10 MHz | fitted | none, and all five | 0 | pass; 46.9 ms |
| 8 MHz | open | none, and all five | 0 | pass; 36.0 ms |

The runs with cards at 10 and 8 MHz, and one of the slot orders at 14.7456 MHz, copy two pages in place
of the whole ROM. The runs with cards had U6 counting 3 rises for a ROM read, not its present 4; the cards'
waits are U11's, and without cards they are the same with either count.

`HSBC3_STB_CF7` in U6 ran at 16, 14.7456 and 8 MHz, without cards: the same results. Neither
version's CompactFlash timing is exercised.

**What each card did:**

| Card | Result |
|------|--------|
| GPIO | Reads back `0xA55A` and `0x5AA5`, and its direction word |
| Keyboard and mouse | Its UART's scratch register reads back; its interrupt reaches the CPU |
| Video v2 | Two words written to the text memory read back |
| Real-time clock, sound | Strobes only: TTLSim has no model of the DS12885 or the YM2149F |

**The slots' strobes**, measured at slot 1:

| | 14.7456 MHz | 10 MHz | 8 MHz |
|---|------:|------:|------:|
| `/MEMRD` low | 172 ns | 253 ns | 315 ns |
| `/MEMWR` low | 136 ns | 200 ns | 250 ns |
| Address before either strobe | 144 ns | 124 ns | 162 ns |
| Data before `/MEMWR` rises | 197 ns | 287 ns | 362 ns |
| Address after `/MEMWR` rises | 52 ns | 68 ns | 80 ns |
| Data after `/MEMWR` rises | 36 ns | 52 ns | 65 ns |

**The board's margins are v2's**, to the tenth of a nanosecond. The cards' circuit costs the CPU
nothing:

| Check at 14.7456 MHz | Spare |
|-------|------:|
| CPU cycle (tCYC) | **-2.2 ns** |
| PHI2 high and low (tPWH, tPWL) | **-1.1 ns** |
| CPU read set-up (tDSR), opcode fetch | **-2.2 ns** |
| U6's set-up of A3, A4 at PHI2's rise | **-0.6 ns** |
| UART address hold after a read (th7), at every clock | **-5.0 ns** |
| CPU RDY set-up (tPCS) | 11.9 ns |

At 10 and 8 MHz only th7 is negative.
[v2's timing section](../HopperSBCv2/HopperSBCv2.md#timing-at-147456-mhz) explains each one. TTLSim does not
slow a chip for the load on its pins, so the four or five more inputs on the CPU's bus are not in these
figures.

**The clock and sound cards only latch from the bus.** Each times its chip from its own 4 MHz can, so the
strobes above need only suit their 74HC574s and GALs, which run on Reggie-16 from a 62.5 ns `/MEMWR`. The
waits between accesses (BIOS, above) give the chips their time.

The video card's arbiter (its U2) warns of A0 changing at its clock's edge. It reads A0 only while a
strobe is low, when A0 has been steady for over 100 ns.

## Open issues

1. **The load on the CPU's bus.** The card circuit adds inputs to a bus that runs at 14.7456 MHz with
   negative margins, and TTLSim does not model load. D0-D7 are the ones that grow: ten pins and
   376 to 454 mm of track each, against v2's eight and 245 to 325 mm. A5-A14 shrink,
   from 210-244 mm to 133-173. An estimate for the
   data lines is 2 ns later than v2's, so the opcode fetch's -2.2 ns (above) is nearer -4 ns with every part at
   its slowest. Moving U15's inputs and U16's outputs behind U14 would take two pins and 30 mm off each
   line, about 1 ns, for a change to U11's equations. Closes when the board runs at 14.7456 MHz, with the 10 MHz can as
   the fallback.

<!-- 2 retired -->

3. **The video card's top speed.** It fails on Reggie-16 at 5 MHz, cause unknown. Closes when the
   cause is known, or the card runs from this board's strobes.

<!-- 4 retired -->

5. **The supply.** The 2 A is an estimate. Closes when the current is measured with every card in.

<!-- 6 retired -->

<!-- 7 retired -->

## Files

| File | What |
|------|------|
| `HopperSBCv3.ttlproj` | The capture (U4 carries `CardTest.hex`; J1 fitted; X1 at 14.7456 MHz) |
| `HopperSBCv3.epro2` | The board, laid out and routed, for EasyEDA Pro |
| `HopperSBCv3.dsn` | The board for Freerouting, written from the placed board by `reggie16-layout dsn` |
| `HopperSBCv3.zip` | The Gerbers, from the board as DRC passed it: four layers, Inner1 GND and Inner2 VCC |
| `HopperSBCv3.ses`, `.rules` | Freerouting's route, and the rules it saved with it |
| `HopperSBCv3.board.json` | Every part's place and the silk's marks, for `reggie16-layout pass` |
| `CardTest.hex` | The test ROM of [Simulation](#simulation) |
| `GAL/HSBC3_*.PLD`, `.jed` | The GALs' sources and fuse maps: U5 `DEC`, U6 `STB_CF4` or `STB_CF7`, U11 `CARD`, U12 `CADR` |
| `Infographics/` | The floor plan and its source |

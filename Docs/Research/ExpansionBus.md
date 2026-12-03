# Expansion bus for the Hopper SBC v2

Research only: nothing here is captured. Should v2 adopt an existing 6502 expansion bus, or have
its own header? Three options and a recommendation, for Michael to choose.

## The answer in one table

| Option | Connector | Cards Michael can use | Test points on it | Board cost |
|--------|-----------|-----------------------|-------------------|------------|
| **A. MECB edge** | DIN 41612, 64 pins | MECB cards he has, card by card (many are 1-2 MHz parts) | PHI2, /RES, /IRQ, GND. **No RDY, no SYNC** | Big connector, GAL changes |
| **B. RC6502 header** | 1 x 39, 0.1" | Apple-1-replica cards, 1-2 MHz | All six | Small; cards must not decode over RAM |
| **C. Own 2 x 20 header (recommended)** | 2 x 20 box header | His own cards; an MECB bridge card later | All six | **No extra chip**: GAL changes and wiring |

**Recommendation: C**, with its strobes shaped like MECB's (`/IORQ`, `/RD`, `/WR`), so an MECB
bridge card is plain wiring if he wants his MECB cards later.

## What v2 can give a card today

These limits hold for any option.

| Limit | Fact |
|-------|------|
| Zero page | Full. `0x00E0`-`0x00FF` is CF, UART, VIA; `0x0059`-`0x00DF` is the applets' (`Interface/ZeroPage.asm`), C's slots among them |
| Expansion window | **`0x06E0`-`0x06FF`**: the reserved, unused end of page 6 (the file system's state is `0x0600`-`0x0625`). Programs lose nothing |
| Expansion select | GAL 1 pin 16, its one spare output: `/EXP`, decoded from A15-A5 (32-byte steps are the finest GAL 1 can do) |
| Wait states | GAL 2 has two spare inputs (pins 11 and 13, tied to GND now). `/EXP` into pin 11 gives the card the CF's 14 MHz count (7 rises) at both clocks |
| Strobes | GAL 2 has no spare output, so `/IORD` and `/IOWR` serve the card too |
| Card interrupt | GAL 2 pin 13 takes a card's `/XIRQ` into `/IRQ` |
| RDY | GAL 2 drives RDY high at the end of a count, so a card cannot pull it low. Cards get waits from GAL 2's count instead. RDY on a header is for watching |
| Load | The W65C02S is rated for 35 pF. One short card unbuffered is fine; a ribbon or backplane needs buffers |

### Why not elsewhere

| Window | Cost |
|--------|------|
| `0x00C0`-`0x00DF` | Taken: applets and C use it |
| `0xDFE0`-`0xDFFF` | `RamTop` counts in pages, so programs and the heap lose the whole `0xDF00` page (256 bytes), and the BIOS's RAM top changes |
| **`0x06E0`-`0x06FF`** | **None**: 32 reserved bytes no code uses |

### No extra gate

The CF's `/CS0` is A3, so the CF answers any `/IORD` or `/IOWR` with A3 low. GAL 2 knows A3, so
it strobes the card **only when A3 is high**. The CF ignores those, and the UART is off (its
`/CS2` is `/IOBLK`).

- The card's registers: **`0x06E8`-`0x06EF` and `0x06F8`-`0x06FF`** (16 bytes; A4 and A0-A2
  pick one).
- A card cycle with A3 low still waits, but strobes nothing.
- All 32 bytes would need one OR gate (CF `/CS0` = A3 OR `/IOBLK`, a 74AHCT32). Not needed for
  16 registers.

### Changes this needs (all options)

| Part | Change |
|------|--------|
| GAL 1 | pin 16 = `/EXP` (`0x06E0`-`0x06FF`); `/RAMLO` off for it; `/SLOW` on for it |
| GAL 2 | pin 11 = `/EXP`: load the CF's 14 MHz count; `/IORD` and `/IOWR` for it when A3 is high |
| GAL 2 | pin 13 = `/XIRQ` into `/IRQ` (10k pull-up) |
| GAL 2 pins | `/IORD` grows from 11 to 15 terms: it moves to pin 18 (16 terms), and `/IRQ` (2 terms) to pin 21. `/IOWR` 5 to 7 of 16; Q0 6 to 7 of 8 |
| Board | wiring only: GAL 1 pin 16 to GAL 2 pin 11; the `/IORD` and `/IRQ` nets swap GAL 2 pins |
| Checks | both GALs swept in TTLSim; the boot test run again at 8 and 14 MHz |

## Option A: MECB

Greg's Minimalist Europe Card Bus (Digicool Things), from his GitHub repository
(`DigicoolThings/MECB`, pinout v1.1, the 6502 CPU card's schematic and PLD).

- **Connector:** DIN 41612 type C, 64 pins (rows a and c), right angle on cards. Cards about
  100 mm square.
- **Signals:** Z80/ECB style. `/RD`, `/WR`, `/MREQ`, `/IORQ` are made on the CPU card, each
  qualified by clock high. CLK (c29) carries PHI2. `/INT`, `/NMI`, `/RESET`, A0-A15 (A16-A19
  optional), D0-D7, +5 V, GND.
- **I/O:** one 256-byte page, set by DIP switches on the CPU card (`/IORQ`). Cards decode A0-A7.
- **Missing for us:** no RDY (row a pin 10 is ECB's `/WAIT`, "reserved" in MECB) and no SYNC. The
  6502 card leaves both on the CPU.
- **Speed:** not rated. Cans of 1-8 MHz. The Motorola I/O card's 6850, 6821 and 6840 are
  E-clock parts and will not run from 14 MHz strobes. Other cards must be checked one by one.
- **Cards:** Motorola I/O (6850, 6840, 6821, SN76489), TMS9918 and V9958 video, PICO9918, OLED,
  CompactFlash, 1 MB ROM, banked memory, prototyping, backplane.

**v2 as an MECB host:**

| MECB | From v2 |
|------|---------|
| `/IORQ` | `/EXP` (a 32-byte window, 16 registers strobed, not 256) |
| `/RD`, `/WR` | `/IORD`, `/IOWR` (already stretched by GAL 2) |
| CLK | PHI2 |
| `/INT` | `/XIRQ` |
| `/MREQ`, A16-A19 | held inactive |

**Against A:** the 64-pin DIN connector is as big as a quarter of the board, and the cards
Michael would most want (the Motorola I/O card) are the ones that cannot keep up.

## Option B: RC6502

tebl's Apple-1 replica bus (`tebl/RC6502-Apple-1-Replica`, `Bus.md`).

- **Connector:** 1 x 39, 0.1", right angle on cards. Fits RC2014 backplanes (which are 40-pin;
  take care not to fit a card one pin off).
- **Signals:** A15-A0 (pins 1-16), GND 17, +5 V 18, PHI2 out 19, `/RESET` 20, PHI0 in 21,
  `/IRQ` 22, R/W 24, **RDY 25, SYNC 26**, D0-D7 27-34, TX/RX 35-36, `/NMI` 37, spares 38-39.
- **I/O:** no select: every card decodes the address itself.
- **Speed:** 1 MHz (Apple-1), 2 MHz with a 6502A.

**Against B:** its cards decode their own addresses, so on v2 (RAM everywhere) they would fight
the RAM. They are built for 1-2 MHz. It carries every test point, but only that.

## Option C: own 2 x 20 header (recommended)

Michael's own cards, with signals shaped like MECB's, and every bring-up test point.

| Pin | Signal | Pin | Signal |
|----:|--------|----:|--------|
| 1 | GND | 2 | +5V |
| 3-18 | A0-A15 | | |
| 19-26 | D0-D7 | | |
| 27 | RWB | 28 | PHI2 |
| 29 | `/EXP` (`0x06E0`-`0x06FF`) | 30 | `/IORD` |
| 31 | `/IOWR` | 32 | RDY (watch only) |
| 33 | SYNC | 34 | `/RES` |
| 35 | `/IRQ` (the CPU's, watch only) | 36 | `/XIRQ` (card's request, open drain, 10k pull-up) |
| 37 | `/NMI` | 38 | spare |
| 39 | GND | 40 | +5V |

- **Test points:** PHI2, SYNC, RDY, `/RES`, `/IRQ` and GND are all on it. A bring-up probe card
  is just a header with loops.
- **Unbuffered**, for one card on a short header. Buffers (2 x 74AHCT541, 74AHCT245) only if a
  backplane ever follows.
- **MECB later:** a bridge card from this header to a DIN 41612 socket is wiring only (the table
  in option A), for MECB cards that can take a stretched strobe.

## Not chosen, for the record

| Bus | Why not |
|-----|---------|
| KIM-1 "E" connector | 44-pin edge at 0.156", 1 MHz; carries SYNC, RDY, `/RST`, `/IRQ`, PHI2, GND |
| Daryl Rictor's SBC-2 (2 x 25, J12) | Pin table not found; carries the bus and decoded `$7Fxx` selects |
| RC2014 6502 cards | 40-pin Z80 pins; no RDY or SYNC; current card not for WDC 65C02s |
| Commander X16 slot | 60-pin edge; has everything and 8 MHz selects, but X16 cards expect its memory map |
| Apple II slot, C64 port | 1 MHz, their own maps |

## Open issues

1. **MECB card timing** at 14 MHz with a stretched strobe: check each card Michael would use
   (TMS9918, CF) against its sheet before a bridge card.
2. **KIM-1 and SBC-2 pinouts** above are from secondary sources; check against the KIM-1 User
   Manual and Daryl's schematic if either is reconsidered.
3. **GAL 2 fit:** the term counts above fit on paper; prove it by building the JEDEC and sweeping it in TTLSim.
4. **Page 6's reserved bytes:** `0x06E0`-`0x06FF` must stay out of the BIOS's plans.

## Sources

- MECB: github.com/DigicoolThings/MECB (`MECB_Bus_Pinout.png` v1.1, `MECB_6502_CPU`)
- RC6502: github.com/tebl/RC6502-Apple-1-Replica (`Bus.md`)
- RC2014 6502: github.com/ancientcomputing/rc2014
- KIM-1: bitsavers.org, `6500-15B_KIM-1_Users_Manual_197608.pdf`
- SBC-2: sbc.rictor.org/sbc25/const.html; forum.6502.org topic 1180
- Commander X16: github.com/X16Community/x16-docs (Hardware chapter)
- W65C02S RDY is bidirectional (WAI pulls it low): WDC W65C02S data sheet

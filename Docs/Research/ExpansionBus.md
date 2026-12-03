# Existing 6502 expansion buses

Research only. A survey of the common 6502 expansion buses, for reference while v2's bus
expansion (the CPU bus brought out to a header) is designed. Nothing here is captured, and v2
adopts none of them.

## At a glance

| Bus | Connector | SYNC | RDY | `/RES` | `/IRQ` | PHI2 | Select on the bus | Speed |
|-----|-----------|------|-----|--------|--------|------|-------------------|-------|
| MECB | DIN 41612, 64 pins | no | no (a10 reserved) | c31 | c21 (`/INT`) | c29 (CLK) | 256-byte I/O page (`/IORQ`), set on the CPU card | not rated (1-8 MHz cans) |
| RC6502 | 1 x 39, 0.1" | 26 | 25 | 20 | 22 | 19 | none: cards decode | 1-2 MHz |
| RC2014 6502 cards | 1 x 40, 0.1" | no | no | 20 | 22 | 21 (CLK) | I/O page via `/IORQ` | about 1-2 MHz |
| KIM-1 "E" | 44-pin edge, 0.156" | E-1 | E-2 | E-7 | E-4 | E-U | K-selects on the "A" connector | 1 MHz |
| Commander X16 slot | 60-pin edge, 0.1" | 29 | 21 | 19 | 23 | 24 | IO3-IO7, 32 bytes each | 8 MHz (IO3, IO4) |
| Apple II slot | 50-pin edge, 0.1" | not reliable | 21 | 31 | 30 | via 38/40 | per slot | 1 MHz |

## MECB

Greg's Minimalist Europe Card Bus (Digicool Things), from his GitHub repository
(`DigicoolThings/MECB`, pinout v1.1, the 6502 CPU card's schematic and PLD).

- **Connector:** DIN 41612 type C, 64 pins (rows a and c), right angle on cards. Cards about
  100 mm square.
- **Signals:** Z80/ECB style. `/RD`, `/WR`, `/MREQ`, `/IORQ` are made on the CPU card, each
  qualified by clock high. CLK (c29) carries PHI2. `/INT`, `/NMI`, `/RESET`, A0-A15 (A16-A19
  optional), D0-D7, +5 V, GND.
- **I/O:** one 256-byte page, set by DIP switches on the CPU card (`/IORQ`). Cards decode A0-A7.
- **Not on the bus:** RDY (row a pin 10 is ECB's `/WAIT`, "reserved" in MECB) and SYNC. The
  6502 card leaves both on the CPU.
- **Speed:** not rated. Cans of 1-8 MHz. The Motorola I/O card's 6850, 6821 and 6840 are
  E-clock parts.
- **Cards:** Motorola I/O (6850, 6840, 6821, SN76489), TMS9918 and V9958 video, PICO9918, OLED,
  CompactFlash, 1 MB ROM, banked memory, prototyping, backplane.

## RC6502

tebl's Apple-1 replica bus (`tebl/RC6502-Apple-1-Replica`, `Bus.md`).

- **Connector:** 1 x 39, 0.1", right angle on cards. Fits RC2014 backplanes (which are 40-pin;
  take care not to fit a card one pin off).
- **Signals:** A15-A0 (pins 1-16), GND 17, +5 V 18, PHI2 out 19, `/RESET` 20, PHI0 in 21,
  `/IRQ` 22, R/W 24, **RDY 25, SYNC 26**, D0-D7 27-34, TX/RX 35-36, `/NMI` 37, spares 38-39.
- **I/O:** no select: every card decodes the address itself.
- **Speed:** 1 MHz (Apple-1), 2 MHz with a 6502A.

## Others

| Bus | Notes |
|-----|-------|
| KIM-1 "E" connector | 44-pin edge at 0.156", 1 MHz; carries SYNC, RDY, `/RST`, `/IRQ`, PHI2, GND |
| Daryl Rictor's SBC-2 (2 x 25, J12) | Pin table not found; carries the bus and decoded `$7Fxx` selects |
| RC2014 6502 cards | 40-pin Z80 pins; no RDY or SYNC; current card not for WDC 65C02s |
| Commander X16 slot | 60-pin edge; carries everything, with 8 MHz selects; cards expect the X16's memory map |
| Apple II slot, C64 port | 1 MHz, their own memory maps |

## Open issues

1. **KIM-1 and SBC-2 pinouts** above are from secondary sources; check against the KIM-1 User
   Manual and Daryl's schematic if either is needed.

## Sources

- MECB: github.com/DigicoolThings/MECB (`MECB_Bus_Pinout.png` v1.1, `MECB_6502_CPU`)
- RC6502: github.com/tebl/RC6502-Apple-1-Replica (`Bus.md`)
- RC2014 6502: github.com/ancientcomputing/rc2014
- KIM-1: bitsavers.org, `6500-15B_KIM-1_Users_Manual_197608.pdf`
- SBC-2: sbc.rictor.org/sbc25/const.html; forum.6502.org topic 1180
- Commander X16: github.com/X16Community/x16-docs (Hardware chapter)
- W65C02S RDY is bidirectional (WAI pulls it low): WDC W65C02S data sheet

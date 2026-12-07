# Hopper SBC v2 assembled by JLCPCB

Research for a v2 board that JLCPCB assembles completely: every chip SMD where a stocked part
exists, through-hole parts (headers, sockets, USB-B) soldered by JLC too. The board as captured
today is [HopperSBCv2.md](../../Boards/HopperSBCv2/HopperSBCv2.md).

**Decided (Michael):** Option A, with the 7.3728 MHz UART crystal; then **superseded** by the 3.3 V
board ([Board3V3.md](Board3V3.md)). The 7.3728 MHz crystal and the PLCC-44 CPU, VIA and UART carry over.

**Stock and prices** are snapshots from search results (late 2026 or earlier). LCSC refuses
automated reads and JLC's pages hide stock, so none were read live. Check each in JLC's
**BOM Tool** before ordering.

## Answer first

| | |
|---|---|
| **Can JLC build all of it?** | Yes, but two chips are not in JLC's library: the **W65C02S** and **W65C22S** (PLCC-44). JLC buys them from Mouser through **Global Sourcing** (9-15 days, $20 per part type). |
| **Hard parts** | The programmable chips (GALs, ROM): JLC cannot program a chip before it is soldered. |
| **No 5 V 14.000 MHz SMD can** | at LCSC. The nearest is 14.31818 MHz, which breaks the CPU's 35 ns PHI2-high minimum by 0.1 ns. |
| **1.8432 MHz SMD crystal** | not found. 7.3728 MHz (divisor 4 for 115200) is stocked. |
| **Recommendation** | Option A: one ATF1502AS CPLD for both GALs (programmed on the board through JTAG), one 128K SMD SRAM, ROM and clock can stay socketed. **8 chips**. |

## Parts today and their SMD equivalents

| Ref | Today (DIP / TH) | SMD part | LCSC | Package | Stock / price (snapshot) | JLC | Speed OK at 14 MHz? |
|-----|------------------|----------|------|---------|--------------------------|-----|---------------------|
| U1 | W65C02S6TPG-14 | W65C02S6TPLG-14 | none | PLCC-44 | Mouser 733-807, $15.90 | Global Sourcing | yes (same die) |
| U7 | W65C22S6TPG-14 | W65C22S6TPLG-14 | none | PLCC-44 | WDC catalog part; stock not found | Global Sourcing | yes |
| U2, U3 | 2 x CY7C199-15 | 2 x IS61C256AL-12JLI | C1349797 | SOJ-28 | 55, $1.78; **discontinued** | Extended | yes, 12 ns |
| U2+U3 | (one chip) | AS7C1024B-12JCN (128K x 8, 5 V) | C5948581 | SOJ-32 | $6.93 (1 off) | Extended | yes, 12 ns: 11.9 ns spare |
| U2+U3 | (one chip) | IS61C1024AL-12JLI (128K x 8, 5 V) | C412832 | SOJ-32 | **obsolete** | Extended | yes |
| U4 | AT28C64B-15 (ZIF) | AT28C64B-15SU | C609715 | SOIC-28 | not found | Extended | yes, 150 ns, 2 waits |
| U4 | | AT28C64B-15JU | C2061094 (-T) | PLCC-32 | not found | Extended | yes |
| U5, U6 | 2 x GAL22V10D-7LP | ATF22V10C-7JU | C613942 | PLCC-28 | $3.94; stock not shown | Extended | yes, 7.5 ns; **no ISP** |
| U5+U6 | (one chip) | ATF1502AS-7JX44 | C614057 | PLCC-44 | not shown | Extended | yes, 7.5 ns, JTAG ISP |
| U5+U6 | (one chip) | ATF1504AS-7JX44 | C1521259 | PLCC-44 | 10, $8.01 | Extended | yes, 7.5 ns, JTAG ISP |
| U8 | TL16C550CN | TL16C550CFNR | C2653186 | PLCC-44 | 19, $5.08 | Extended | yes |
| U8 | | TL16C550DPFBR | C2653243 | TQFP-48 | 10, $5.43 | Extended | yes |
| U8 | | ST16C550CJ44TR-F | C2653205 | PLCC-44 | 143-257 (reel) | Extended | yes, but **no automatic RTS/CTS** (to check) |
| U9 | DS1813-15 (TO-92) | DS1813R-15+T&R | C2067282 | SOT-23 | not found | Extended | same chip, 4.13 V trip |
| U10 | 74AHCT14 | 74AHCT14D,118 | C93928 | SOIC-14 | not found | Extended | same |
| X1 | 14 MHz can (socket) | 6N14318AG50YC, 14.31818 MHz, 5 V | C557231 | 7050 | 175, $0.39 | Extended | **no**: PHI2 high 34.9 ns, needs 35 |
| Y1 | 1.8432 MHz crystal | XJHCELNANF-7.3728MHZ, 20 pF | C295094 | HC-49S-SMD | not shown | Extended | divisor 4 = 115200 |
| R, C | TH | 0805 | many | 0805 | | **Basic** | |
| C11 | 100 uF electrolytic | SMD electrolytic, or 2 x 22 uF 1206 ceramic | | | | Extended / Basic | |
| D1-D3 | LEDs | 0805 LEDs | many | 0805 | | **Basic** | |
| SW1-SW3 | buttons | SMD tact switch | many | | | Basic / Extended | |
| H1-H8, H12, J1-J3, H7 | headers, jumpers, USB-B | unchanged (through-hole) | | | | JLC hand-solders | |

## The programmable chips

JLC programs a chip only **after** it is soldered, through a header on the board. So:

| Chip | Can it be soldered? | How Michael programs it |
|------|---------------------|-------------------------|
| ATF1502AS / ATF1504AS (CPLD) | **Yes**: JTAG in-system programming | A 10-pin JTAG header; Microchip's ATMISP (Windows GUI) and an ATDH1150USB cable. Equations in WinCUPL; the Atmel fitter makes the `.jed` |
| ATF22V10C (GAL, PLCC-28) | No: no in-system programming | Must sit in a PLCC-28 socket and be programmed in the TL866 (PLCC adapter). No gain over the DIP GALs |
| AT28C64B ROM | Only if the board can write it | Today `/WE` is tied high. Soldered, it needs `/WE` from the logic and a BIOS "update ROM" command over serial; a bad update leaves no way back without a programmer clip |

So the ROM should stay in its ZIF-28 socket (JLC solders the socket). The GALs either stay
DIP in sockets (Option B) or become one CPLD (Option A).

## The clock

| Choice | Effect |
|--------|--------|
| **Keep the DIP-14/8 socket** (JLC solders it) | Michael plugs in his 14 MHz or 8 MHz can, as today. No change. |
| 14.31818 MHz 5 V SMD can | 2.3 % over the CPU's rating; PHI2 high 34.9 ns against 35 ns; RAM spare drops 1.6 ns. Not recommended |
| 12 MHz SMD can | Safe; 14 % slower than the design target |

Recommendation: keep the socket.

## The UART crystal

1.8432 MHz was not found in SMD. **7.3728 MHz** is stocked (HC-49S-SMD): divisor 4 gives
115200, and divisors 2 and 1 give 230400 and 460800. The TL16C550C takes up to 16 MHz on XIN at
5 V. It changes the BIOS's divisor (1 to 4), the emulator's UART clock, and their tests. The load
caps go from 15 pF to about 27-33 pF (C0G, Basic).

## Options

### A. One CPLD, one RAM (recommended)

| | |
|---|---|
| **Chips** | **8**: W65C02S, AS7C1024B-12 (SOJ-32), ATF1502AS-7 (PLCC-44), W65C22S, TL16C550CFNR, DS1813R-15, ROM (socketed DIP), clock can (socketed DIP); 74AHCT14 SOIC-14 for the external clock |
| **Timing** | CPLD 7.5 ns = GAL 7.5 ns, so the 14 MHz checks hold. RAM 12 ns: read through the select 30 + 7.5 + 12 + 10 = 59.5 ns of 71.4 (11.9 ns spare, was 8.9) |
| **Wait states** | Unchanged: W - 1 or W. The CPLD's setup from a pin through the array to a register is 6 ns (tSU, -7), so the counter needs PHI2's rise at 36 ns or later; it comes at 35.7 ns. The first-rise race stays |
| **New** | CPLD equations (GAL 1 + GAL 2 merged; `/RAMLO` and `/RAMHI` become one select); a JTAG header |
| **BIOS** | Unchanged, except the UART divisor if the crystal changes |
| **Emulator, tests** | Wait counts unchanged; the UART crystal changes the divisor only (done) |
| **TTLSim needs** | **PLCC-44** package (CPU, VIA, UART, CPLD), **SOJ-32** (RAM), and an **ATF1502AS model** (fitter-level, or the same equations as two GAL blocks) |
| **Tools** | WinCUPL + Atmel fitter (free, Windows); ATDH1150USB cable (Microchip, about $90) |

### B. Same logic, SMD where it is easy

| | |
|---|---|
| **Chips** | **10**, as today: CPU, VIA, UART in PLCC-44; 2 x IS61C256AL-12 (SOJ-28, CY7C199 pinout); DS1813R; GALs and ROM in DIP sockets; clock can socketed |
| **Timing** | Unchanged (12 ns RAM is faster than 15 ns) |
| **New** | Package and pinout changes only. Long-term GAL supply: ATF22V10C-7PX (DIP, LCSC C1519034) |
| **BIOS, emulator, tests** | Unchanged (crystal aside) |
| **TTLSim needs** | **PLCC-44**. SOJ-28 is there |
| **Risk** | IS61C256AL is discontinued: 55 at LCSC in one snapshot, about enough for 5 boards once |

### C. Fallback: all through-hole sockets

JLC solders every DIP socket; Michael plugs in the chips he has. Cheapest and no capture change,
but no SMD chips at all.

## Cost of 5 assembled boards (estimate)

JLC's published fees (help pages, 2024-2026): Standard PCBA set-up $25.56; stencil about $8;
$3 per Extended part type; hand-soldered joints $0.0164 each plus $3.58 per order; Global Sourcing
$20 per part type plus at most $0.17 per chip. The board is 160 x 155 mm, two layers.

| | A | B | C |
|---|---:|---:|---:|
| PCB (5) | $25 | $25 | $25 |
| Set-up, stencil | $34 | $34 | $34 |
| Extended part fees | ~$27 (9 types) | ~$24 (8 types) | ~$6 |
| Global Sourcing (CPU, VIA) | $42 | $42 | none |
| Chips (5 boards) | ~$270 | ~$230 + GALs Michael has | Michael's own |
| Through-hole joints (~180 / ~240 / ~420 a board) | ~$18 | ~$23 | ~$38 |
| Passives, connectors, shipping | ~$50 | ~$50 | ~$45 |
| **Total for 5** | **~$470** | **~$430** | **~$150 + chips** |
| **Per board** | **~$94** | **~$86** | **~$30 + chips** |

Chip prices: CPU $15.90 (Mouser), VIA about $12 (estimate: not found), CPLD about $8, RAM
$6.93 (A) or 2 x $1.78 (B), UART $5.08, DS1813R about $2.

## The CPLD (U5)

`Boards/HopperSBCv2/CPLD/HSBC2_CPLD.PLD`: GAL 1 and GAL 2's equations in one ATF1502AS-7, with
`/RAMLO` and `/RAMHI` made one `/RAMCE`. Pins (44-lead PLCC, from Microchip's ATF1502AS(L) sheet):

| Pins | Use |
|------|-----|
| 43 (GCLK1) | PHI2 |
| 1, 2, 44 (dedicated inputs) | `/FAST` (J1), UART `INTRPT`, VIA `IRQB` |
| 4-21 (A side) | RWB, A15-A3 |
| 24 | ROMOFF (PB7) |
| 25-40 (B side) | `/SLOW`, `/IOBLK`, `/ROMCE`, `/RAMCE`, `/MWR`, `/MRD`, RDY, `/IORD`, `/IOWR`, `/ROMOE`, `/VIACS`, `/IRQ` |
| 7, 13, 32, 38 | JTAG TDI, TMS, TCK, TDO, to a 2 x 5 header (Atmel layout) |
| 3, 15, 23, 35 / 10, 22, 30, 42 | VCC / GND |
| 41 | spare |

-7 timing (sheet): tPD1 7.5 ns (as the GALs), tSU 6 ns, tCOP 4.5 ns, tH 0.

**To program it (Windows, GUI):** WinCUPL compiles the `.PLD` with the Atmel fitter (fit1502)
into a `.jed`; Microchip's ATMISP turns it into a JTAG chain file and programs the board through
an ATDH1150USB cable on the JTAG header, with the board powered.

## Open issues

1. **Live stock.** Every figure above is a snapshot. Closes when the BOM is loaded into JLC's
   BOM Tool and every line shows enough stock for 5 boards.
2. **W65C22S6TPLG-14 stock** at Mouser or DigiKey was not found. Closes when a Global Sourcing
   quote lists it.
3. **ST16C550 flow control.** It is thought to lack the TL16C550C's automatic RTS/CTS. Closes
   when its datasheet is read; until then only the TL16C550 parts are recommended.
4. **TTLSim parts.** PLCC-44, SOJ-32, an ATF1502AS model and an AS7C1024B model are missing
   (TTLSim has SOIC-14/16/20, SOJ-28, 0805). Asked for; the capture waits on them.
5. **Fitter nodes.** The Atmel fitter must keep PHI2D and Q0-Q2 as nodes (PHI2D = PHI2 must not
   collapse to PHI2). Closes when the fitter report shows them.

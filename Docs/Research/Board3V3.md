# Hopper SBC v3 (3.3 V)

The **Hopper 6502 SBC v3**: a 3.3 V board, all SMD, assembled by JLCPCB. It is a new board beside
v2 (the 5 V DIP board, ordered, [HopperSBCv2.md](../../Boards/HopperSBCv2/HopperSBCv2.md)), which
stays as it is. Its glue is in `Boards/HopperSBCv3`. Set against the 5 V SMD idea
([SmdBoard.md](SmdBoard.md), Option A, superseded by this).

**Decided (Michael):** the 3.3 V board, 6 MHz (under the 8 MHz rating, for margin). Banking with an 8K window over the 512K RAM, the
flash banked too. **Two designs captured:** one with an ATF1504ASV-15 CPLD (TQFP-100), one with
discrete 74LVC chips. The bus monitor stays, as a 2 x 20 male pin header. Teensy parts dropped. USB through an
**FT245RL FIFO** (Q6, FT240XS the alternate) for power and serial: no UART. **No CompactFlash:** the files live in the flash (HF3), and `0xE0`-`0xE7`
becomes an expansion select on a 2 x 8 header. Files move by XMODEM (RX / TX).

Stock and prices are search snapshots: check them in JLC's BOM Tool before ordering. CPU, VIA and
FIFO timing are read from WDC's and FTDI's datasheets.

## Answer first

| | |
|---|---|
| **Speed** | **6 MHz**, not 14. WDC rates the W65C02S at 8 MHz at 3.3 V (VIA: 10 MHz); 6 MHz leaves margin everywhere. |
| **What it buys** | Current, cheap, well-stocked parts; no ZIF and no oscillator socket; a soldered flash that holds the BIOS and 480K of files; one USB cable for power and serial. |
| **Glue** | Possible without a CPLD: **28 small 74LVC chips** (as captured). Or **one ATF1504ASV-15** (`HSBC3_CPLD.PLD`): 15 ns is ample at 6 MHz. |
| **Teensy** | Can go: the external-clock parts (H12, J3, U10, R14, C15) leave the board. |
| **Files** | In the flash: **HF3**, 120 clusters of 4K (480K), 64 files. No CF socket. |
| **Expansion** | `/EXP` (`0xE0`-`0xE7`) on a 2 x 8 header with D0-D7, A0-A2, `/IORD`, `/IOWR`. |
| **Cost** | About the same as Option A: **~$90 a board** for 5. |

## The timing at 3.3 V (datasheets)

| | 5 V (Option A) | 3.3 V | Source |
|---|---:|---:|---|
| W65C02S rated clock | 14 MHz | **8 MHz** | WDC W65C02S, Table 6-3 |
| Cycle / PHI2 high | 70 / 35 ns | 167 / 83 ns at 6 MHz (125 / 62 at 8) | same |
| Address valid after PHI2 falls (tADS) | 30 ns | 40 ns | same |
| Read data set-up (tDSR) | 10 ns | 15 ns | same |
| Write data delay (tMDS) | 25 ns | 40 ns | same |
| W65C22S rated clock | 14 MHz | 10 MHz | WDC W65C22, Table 4-3b |
| VIA select set-up to PHI2 rise (tACR) | 10 ns | 10 ns | same |
| FT245R RD# width (T1); RD# to data (T3) | | 50 min; 20-50 ns | FTDI FT_000052 |
| FT245R WR width (T7); data set-up to WR fall (T9); hold (T10) | | 50 min; 20 min; 0 ns | same |

At 6 MHz a RAM read has 167 - 40 - 15 = **112 ns** for decode and the RAM. With a 10 ns RAM that
leaves 102 ns for the decode: anything works. The others:

| Device | Budget at 6 MHz | Waits |
|--------|-----------------|------:|
| RAM, 10 ns | 102 ns of decode | 0 |
| VIA | select by 73 ns (PHI2 rise 83 - 10): decode under 33 ns after the address | 1 (0 would fit; kept at 1 so the select is clean) |
| FIFO (FT245R) | data 50 ns after RD#; WR 50 ns wide | 1 |
| Expansion (as CF PIO 0 was) | 290 ns strobe, 70 ns address set-up | 4 |
| Flash ROM, 70 ns | 40 + 15 + 70 + 15 = 140, under 167 | 1 (0 would fit; only the boot copy and window reads) |

## The parts

| Job | 5 V board (Option A) | 3.3 V board | LCSC | Package | Stock / price (snapshot) |
|-----|----------------------|-------------|------|---------|--------------------------|
| CPU | W65C02S6TPLG-14 | same chip at 3.3 V | none (Global Sourcing) | PLCC-44 | Mouser, $15.90 |
| VIA | W65C22S6TPLG-14 | same chip at 3.3 V | none (Global Sourcing) | PLCC-44 | |
| RAM | AS7C1024B-12 (5 V, 128K) | **IS61WV5128EDBLL-10TLI** (512K, 10 ns) | C1349067 | TSOP-II-44 | 44, $3.41 |
| ROM | AT28C64B in a ZIF-28 | **SST39VF040-70** flash (512K), written by the BIOS | C633806 (TSOP-32), C632853 (PLCC-32) | TSOP-32 / PLCC-32 | 22, $3.02 |
| Glue | ATF1502AS-7 | **ATF1504ASV-15** (TQFP-100, banking), or ~14 x 74LVC | C1521110 | TQFP-100 | **0 at LCSC**; DigiKey 281 (Global Sourcing) |
| UART | TL16C550CFNR | **gone**: the FIFO is the serial port | | | |
| USB serial | FTDI cable on a header | **FT245RL** parallel FIFO on the USB socket (FT240XS the alternate) | C12633 (FT240XS: C2651872) | SSOP-28 (SSOP-24) | ~1,200-1,500, $3.4-5.9 |
| Power | 5 V from FTDI or USB-B | USB-C 5 V to an **AMS1117-3.3** | C6186 (**Basic**) | SOT-223 | plenty |
| Reset | DS1813R-15 | **DS1818R-10** (3.3 V, push button, 150 ms) | C143297 | SOT-23 | ~1,200, $1.20 |
| Clock | DIP socket, 14 MHz can | **YXC OT32256MJBA4SL**: 6 MHz, 1.8-3.3 V, CMOS out, ±20 ppm, soldered | C2831399 (Extended: no 6 MHz 3225 is Basic or Preferred) | SMD3225-4P | 3,053, $0.52 |
| UART crystal | 7.3728 MHz | **gone** | | | |
| CF | IDE-44 header + adapter | **gone**: files in the flash; a 2 x 8 expansion header instead | | 2.54 mm | Basic |
| External clock | H12, J3, 74AHCT14 | **gone** (Teensy dropped) | | | |
| Passives, LEDs | 0805 | 0805 | Basic | | |

**The clock** drives the W65C02S's PHI0 directly. Its CMOS output swings rail to rail, so it meets
the CPU's input high of 0.7 VDD. At 6 MHz even a 45 / 55 duty gives each phase 75 ns, over
tPWH 62 and tPWL 63, and ±20 ppm does not matter to timing. Pin 1 (enable) is tied high, as in the
captures. Other in-stock fits at JLCPCB, also Extended: SCTF SX3M6.000B10F20TNN (C7431330, 1,594,
$0.34) and YXC OT2EL89CJI-111YLC-6M (C7434923, 1,470, $0.46).

### Why the FT245RL (USB FIFO)

Decided (Michael, Q6): the FT245RL, with the FT240XS as the alternate (same timing, 512-byte
buffers, runs from 3.3 V alone).

- **No UART, no crystal, no baud rate.** The CPU reads and writes bytes; USB sets the pace (far
  faster than 115200 baud). The PC still sees a COM port (FTDI's driver), so Tera Term works.
- **Flow control for free:** a byte waits in the chip until the CPU reads it; when its 128-byte
  receive buffer is full, USB holds the PC off. Nothing is lost.
- **Power:** the FT245R needs VCC 4.0 V or more with its internal clock: VCC from USB 5 V,
  **VCCIO 3.3 V** (the board rail), so its pins are 3.3 V. (The FT240X runs from 3.3 V alone.)
- **Pins (FT245RL, SSOP-28):** D0 1, D4 2, D2 3, D1 5, D7 6, D5 9, D6 10, D3 11, RD# 13, WR 14,
  TXE# 22, RXF# 23.
- **The registers** (the glue makes them): `0xE8` data (a read pulses RD#, a write pulses WR);
  `0xE9` status / control: read D7 = RXF# low (a byte waiting), D6 = TXE# low (room to send),
  D0 = the receive interrupt enable; write D0 sets the enable. `/IRQ` = VIA, or RXF# low with the
  enable set. A0 is the only address bit decoded, so `0xE8`-`0xEF` mirror the two. One wait.
- **Buffers:** FT245R receive 128, transmit 256 (FT240X 512 and 512).
- One USB cable gives power and serial, through a **USB-C socket** (TYPE-C-31-M-12, SMD). CC1 and
  CC2 each have their own 5.1k to GND (R9, R10 on the 74LVC board; R12, R13 on the CPLD board), so
  a C-to-C cable turns VBUS on.

### The flash: BIOS and files, updated by the BIOS

- The glue drives the flash's `/WE`: a write into the banking window with a flash page selected
  ([Banking](#banking-both-designs)).
- `FLASH` writes a new BIOS (16K: the banked part and the fixed 8K) into the flash from RAM
  (SST's command sequence, 4K sector erase). The files are not touched.
- The rest of the flash is the file system (below).
- **The first program:** a blank flash cannot boot, and nothing on the board can write it before
  the BIOS runs. **So keep one PLCC-32 socket** (JLC solders it) for a PLCC-32 SST39VF040
  programmed in a TL866II: its VCC goes down to 1.8 V, so a 3.3 V part is in range (SST39VF040
  support still to confirm in XGPro's list). The socket is for the first program and for
  recovery; updates after that go over USB.

### No CF: the flash is the disk

- **HF3** ([FileSystem.md](../FileSystem.md#v3-flash)): 120 clusters of 4K at flash
  `0x00000`-`0x07FFF` and `0x10000`-`0x7FFFF` (480K), 64 files. Four 4K metadata slots at
  `0x08000`-`0x0BFFF` take turns; a save commits once, header last, so a power cut leaves the
  file system as it was before the save.
- Endurance: 100,000 erases per sector. Clusters are taken round robin and the metadata rotates
  over four slots: years of daily use.
- Files move with **XMODEM**: `RX name` and `TX name` at the prompt, with Tera Term or the IDE's
  Real Board Console. `HEX` and `FLASH` stay.

### The expansion header (2 x 8)

| Pin | Signal | Pin | Signal |
|----:|--------|----:|--------|
| 1 | GND | 2 | D0 |
| 3 | D1 | 4 | D2 |
| 5 | D3 | 6 | D4 |
| 7 | D5 | 8 | D6 |
| 9 | D7 | 10 | A0 |
| 11 | A1 | 12 | A2 |
| 13 | `/EXP` | 14 | `/IORD` |
| 15 | `/IOWR` | 16 | 3.3 V |

GND is pin 1 and 3.3 V the highest pin, as on every header of the family. In the captures the
header is two 1 x 8 strips side by side: H3 the odd pins (1, 3, ... 15), H4 the even (2, 4, ... 16).

- `/EXP` is low for any access to `0xE0`-`0xE7`. `/IORD` and `/IOWR` are the strobes the CF had
  (the CF's v2 timing): a device answers `/EXP` with them, 8080 style, and latches written data
  on `/IOWR`'s rising edge. The access waits 4 cycles (as the CF did).
- 3.3 V only. With nothing on the header a read gives whatever the bus floats to (the emulator
  gives `0xFF`).

### Glue without a CPLD

Yes: Design 2 below, 28 small 74LVC chips as captured; Design 1 is one CPLD. Michael asked for both.

## Banking (both designs)

Decided (Michael): the window at `0xC000`-`0xDFFF`, the register in zero page.

| CPU address | What it reaches |
|-------------|-----------------|
| `0x0000`-`0xBFFF` | RAM pages 0-5, as today (I/O at `0x00E0`-`0x00FF`) |
| `0xC000`-`0xDFFF` | **The window**: the page the bank register names |
| `0xE000`-`0xFFFF` | Flash at reset (reads, ROMOFF low); the BIOS's RAM copy (page 7) after |

**Bank register:** 7 bits, at zero-page **`0x00DF`**, read and written like RAM (bit 7 reads 0). Bit 6 = 0: RAM page 0-63 (512K). Bit 6 = 1: flash page
0-63 (512K). Value 6 is "normal": the window shows the RAM that is there today, so a program that
never banks sees the same 64K as now.

- **Address:** `0x00DF`, taken from the applets' zero page (they now have `0x59`-`0xDE`; none
  used `0xDF`). The I/O block `0xE0`-`0xFF` is full (expansion 8, FIFO 8, VIA 16). The RAM byte
  under it is never selected.
- **Readable:** the CPLD drives D0-D7 when `0x00DF` is read; the discrete design does it with a
  74LVC244. So a program can read which bank is in.
- **Reset** clears it to 0; the BIOS writes 6 before anything uses the window.
- **The physical address** is 19 bits, PA0-PA18: PA0-PA12 = A0-A12; PA13-PA18 = the bank register
  inside the window, else A13-A15 with PA16-PA18 low. The RAM and the flash share it.
- **Boot:** with ROMOFF low, reads of `0xE000`-`0xFFFF` come from the flash at its `0x0E000`
  (PA = `0x0E000`-`0x0FFFF`): the BIOS's fixed 8K sits there. It copies itself to RAM page 7, and
  its banked part (flash `0x0C000`-`0x0DFFF`) to RAM page 9. The rest is the file system.
- **Flash writes:** a write into the window with bit 6 set pulses the flash's `/WE`. The BIOS
  sends SST's command sequence (`0x5555`, `0x2AAA` = pages 2 and 1 of the flash) from RAM.

**Wait states at 6 MHz** (both designs aim at the same, so one emulator fits both):

| Device | Waits |
|--------|------:|
| RAM, any page | 0 |
| VIA | 1 |
| FIFO (FT245R) | 1 |
| Flash (boot copy, window reads) | 1 |
| Expansion (`/EXP`) | 4 |

With the CPLD the counter always sees the first PHI2 rise (address at 40 ns + tSU 11 ns = 51 ns,
before the rise at 83 ns), so there is no race: these are fixed figures. No `FAST` jumper.

## Design 1: ATF1504ASV-15 (TQFP-100)

One chip, `Boards/HopperSBCv3/CPLD/HSBC3_CPLD.PLD`: the v2 GALs' logic plus the bank register, the physical address PA13-PA18, the
flash's `/CE` and `/WE`. 64 I/O; the design uses about 44.

| Signals | Count |
|---------|------:|
| In: PHI2 (GCLK1, pin 87), `/RES` (GCLR, pin 89: clears the bank register), VIA IRQB (OE1, 88), FIFO RXF# (OE2/GCLK2, 90) | 4 |
| In: FIFO TXE# (16) | 1 |
| In: RWB, A15-A0, ROMOFF; D0-D7 both ways (the register) | 26 |
| Out: `/SLOW`, `/IOBLK`, `/RAMCE`, `/FLCE`, `/FLOE`, `/MWR`, `/FLWE`, `/MRD`, RDY, `/IORD`, `/IOWR`, `/VIACS`, `/EXP`, FIFO RD# (17) and WR (19), `/IRQ`, PA13-PA18 | 22 |

-15 timing (Atmel 1409J ATF1504ASV sheet): tPD1 15 ns, tPD2 12, tSU 11, tH 0, tCOP 9, tIN 2,
tLAD 6, tOD1 3, tZX1 7, tXZ 6.

**Stock:** ATF1504ASV-15AU100 (LCSC C1521110) is **out of stock at LCSC**. DigiKey had 281:
JLC's Global Sourcing buys it there ($20 for the part type).

## Design 2: discrete 74LVC

The same behaviour as Design 1 (so one emulator and one BIOS fit both), in 28 small chips (the TTLSim capture).
The gate-by-gate wiring is made in the TTLSim capture; this is what each part does.

**Decode**

| Chip | Inputs | Gives |
|------|--------|-------|
| 74LVC138 #1 | C B A = A13 A12 A11; `/G2A` = A15, `/G2B` = A14, G1 high | `/Y0` = page 0 (`0x0000`-`0x07FF`) |
| 74LVC1G332 | A10, A9, A8 | high if any is high |
| 74LVC138 #2 | C B A = A7 A6 A5; `/G2A` = #1's `/Y0`, `/G2B` = the OR, G1 high | `/Y7` = `/IOBLK` (`0x00E0`-`0x00FF`); `/Y6` = `0x00C0`-`0x00DF` |
| 74LVC1G32 | `/IOBLK`, A4 or A3 (a 74LVC1G27 NOR of A4, A3 first) | `/EXP` (`0x00E0`-`0x00E7`) |
| 74LVC21 (two 4-input ANDs) | A4-A1; then that, A0 and `0x00C0`-`0x00DF` | `BK`: the bank register (`0x00DF`) |
| 74LVC138 #3 | C B A = A15 A14 A13, enables on | `/Y6` = the window (`0xC000`), `/Y7` = the top 8K (`0xE000`) |

**Bank register and physical address**

| Chip | Does |
|------|------|
| 74AHC273 | D0-D6 in, D7 tied low; clocked by `NAND(PHI2, BK, write)`, which rises at the end of a write to `0xDF`; `/MR` = `/RES`. Outputs BANK0-BANK6 |
| 74LVC244 | BANK0-BANK6 and a low onto D0-D7 while `BK` and RWB are high (a read of `0xDF`) |
| 74LVC74 | Half: the FIFO's interrupt enable (D = D0, clocked at the end of a write to `0xE9`, cleared by `/RES`). Half: `/VIACS` (D = not (VIA and Q0) from a 74LVC10 gate, clocked at PHI2's fall, cleared by `/RES`; `/Q` through one spare 74LVC00 gate for the VIA's 10 ns hold) |
| 74LVC244 #2 | RXF# and TXE# (inverted by a 74LVC04), the enable and lows onto D7, D6, D0 and D1-D5 for a read of `0xE9` |
| 74LVC157 x 2 | Select = window. Not in the window: A13, A14, A15, low, low, low. In it: BANK0-BANK5. Out: PA13-PA18 |

**Selects** (the equations of `HSBC3_CPLD.PLD`; NAND, AND, OR and inverter gates from 74LVC00,
74LVC08, 74LVC32, 74LVC04, 74LVC10):

| Signal | Low when |
|--------|----------|
| `/FLCE` | (window and BANK6) or (top 8K and read and ROMOFF low) |
| `/RAMCE` | not the I/O block, not `BK`, not the flash |
| `/MWR` (RAM `/WE`) | PHI2, write, and not (top 8K and ROMOFF high) |
| `/FLWE` | PHI2, write, window and BANK6 |
| `/MRD` (RAM `/OE`) | read |
| `/SLOW` | the I/O block, or a flash read |
| `/IRQ` | VIA IRQB low, or FIFO RXF# low with the enable set |

**Wait counter and strobes**

A 74LVC161 counts PHI2 rises (Q = the rises counted so far). It is cleared while `/SLOW` is high
**and PHI2 is high**: its `/CLR` is a 74LVC00 NAND of `/IOBLK` and `/FRDP`, where `/FRDP` is
`/FRDA` AND PHI2 (the 74LV21's second gate, its other two inputs tied high). It loads 0 at the
rise where DONE is true. So the clear never acts while PHI2 is low, when the next cycle's address
and decode are settling. A slow cycle right after another always finds DONE at its first rise and
loads 0: one more wait, as in Design 1. Without the PHI2 gate, a decode glitch or the next
cycle's late `/SLOW` could clear the counter just before that rise, and `/LD` then changed inside
its set-up time, so the wait came out 1 or 2 depending on the race.

| Signal | Equation |
|--------|----------|
| DONE | expansion: Q = 5 (Q2 and Q0); VIA, FIFO, flash: Q = 2 (Q1) |
| RDY | low while `/SLOW` is low and not DONE: a 74LVC1G07 (open drain, the 3k3 pull-up keeps WAI working) |
| `/IORD` | expansion, read, Q of 2 or more (Q1 or Q2), and not (DONE and PHI2 low) |
| `/IOWR` | expansion, write, Q of 2 or more, and not DONE |
| FIFO RD# | `0xE8`, read, (Q0 or PHI2 high), and not (DONE and PHI2 low). PHI2 covers the first rise and the count's 1-to-2 step; Q0 the PHI2 low between. (Q0 or Q1 blipped at that step, where Q0 falls as Q1 rises.) |
| FIFO WR | `0xE8`, write, Q = 1 and PHI2 low (falls at the next PHI2 rise) |
| `/VIACS` | The 74LVC74 above: on from the stalled cycle's PHI2 fall to the completing fall, never changing while PHI2 is high |
| `/FLOE` | flash read, and not (DONE and PHI2 low) |

That gives the same waits as Design 1: expansion 4, FIFO 1, VIA 1, flash reads 1, and one more for a slow cycle right after another (both boards, as captured: isolated 1, back-to-back 2 for FIFO, VIA and flash).

## TTLSim captures

Both designs are captured in TTLSim at Supply 3.3 V, 6 MHz, with the v3 BIOS in the flash
(`Boards/HopperSBCv3/HopperSBCv3_CPLD.ttlproj`, `HopperSBCv3_74LVC.ttlproj`). TTLSim takes every
delay at its maximum. Run headless: reset, the banner, then `MEM` typed at the prompt. The
layout is Michael's; design changes go into it in place (labels and parts), not by redrawing.

**Packages (what JLC places).** Every SMD part in both captures has its package set and exports
with its LCSC number:

| Part | Package | LCSC |
|---|---|---|
| 74LVC glue (138, 04, 32, 00, 08, 10, 74, 157), 74LV21, CD74AC161 | SOIC-14 / SOIC-16 | each chip's own |
| 74LVC244 x 2 | SOIC-20 wide | C507250 |
| 74AHC273 | **TSSOP-20** (TTLSim has no LCSC number for a SOIC-20 one) | C554347 |
| 74LVC1G332 | SOT-23-6 (its only package in TTLSim) | C51939612 |
| 74LVC1G07 | **SOT-353** (SC-70-5; TTLSim offers no SOT-23-5 for it) | C19829628 |
| IS61WV5128 RAM | TSOP-II-44 (its only package) | C1349067 |
| SST39VF040 flash | the PLCC-32 socket JLC solders (the default); the flash is pushed in by hand | C72280 |
| FT245RL | SSOP-28 (its only package) | C12633 |
| AMS1117-3.3 | SOT-223 (its only package) | C6186 |
| ATF1504ASV (CPLD board) | TQFP-100 | C1521110 |
| USB-C socket (H1), TYPE-C-31-M-12 | SMD | C165948 |
| CC pull-downs, 5.1k | 0805 | C27834 |
| Decouplers, 100 nF X7R | 0805 | C49678 |
| Regulator output (C8), 10 uF | 0805 | C15850 |
| Bus header (H2), 2 x 20 straight male, 2.54 mm | through-hole | C19190512 |

**Order the board with JLCPCB's edge rails** (Add Edge Rails: yes): the USB-C socket's face sits at the board's edge, closer than the 2.5 mm JLCPCB needs without rails.

The CPU and VIA (PLCC-44) come by Global Sourcing and have no LCSC number. The other headers are
through-hole, fitted by hand. TTLSim's EasyEDA export checks every part's
package and LCSC number first, and that check passes on both captures. The rest of the export
(the `.epro2` itself) runs only on Windows, because TTLSim measures label text with GDI+.

**Power and decoupling (both captures).**
- USB VBUS (5 V) feeds the AMS1117's VIN and the FT245's VCC; the AMS1117's VOUT is the 3.3 V
  rail (`VCC`) every other part runs from.
- C2, 10 uF on VBUS, is the one input bulk. C8, 10 uF, is on the AMS1117's output.
- One 100 nF beside every supply pin: each chip `Un` has its cap `Cn` (U1 and U2 have C11 and C12,
  since C1 and C2 were taken). The FT245 has two: C6 on VCCIO and C16 on VCC (VBUS). On the CPLD
  board the ATF1504AS has one on each of its eight VCC pins: C5, C51-C57. The oscillator's is C9.
- C1, 100 nF, is the FT245's 3V3OUT capacitor.

| | CPLD (rev E) | 74LVC |
|---|---|---|
| Build | 0 errors | 0 errors |
| Banner and `MEM` | full | full |
| PHI2 cycles, reset to the prompt | 744,546 | 744,546 |
| The emulator, same flash | 744,533 | 744,533 |
| SIM001 / SIM002 / SIM003 | 0 / 0 / 0 | 0 / 0 / 0 |

**The read cycle** (6 MHz: 167 ns a cycle, PHI2 high 83 ns; from the PHI2 fall that starts the
cycle; the CPU samples at the fall that ends it and needs tDSR 15 ns before it):

| Device | Path | Hand | Capture |
|---|---|---:|---:|
| RAM, CPLD board | tADS 40 + CPLD tPD 15 + RAM tAA/tACE 10 = 65; needed by 152 | +87 | above +76.7 (the row below is the least) |
| RAM, CPLD board, the read after ROMOFF switches (once, at boot) | VIA PB7 50 after the fall (TTLSim's figure) + CPLD 15 + RAM 10 = 75 | +77 | +76.7 |
| RAM, 74LVC board | tADS 40 + 1G332 6 + '138 5.8 + '04 4.5 + LV21 12 + '04 4.5 + '10 5 + RAM 10 = 88 | +64 | +64.8 |
| Bank register (`0xDF`), CPLD | driven from PHI2's rise (rev D): 83 + CPLD tPD 15 = 98 | +54 | +50.8 |
| Bank register, 74LVC | tADS 40 + 1G332 6 + '138 5.8 + '04 4.5 + LV21 12 + '00 4.3 + '244 enable 7.6 = 80 | +72 | +70.6 |
| Flash, 1 wait | tADS 40 + decode 15 + tACC 70 = 125; needed by 318 | +193 | +193.3 (CPLD), +189.6 (74LVC) |
| VIA, 1 wait | data tCDR 25 after the stalled cycle's last PHI2 rise; 83 - 25 - 15 | +43 | +43.3 |
| FIFO data, 1 wait | RD# at the first counted rise (83 + 15) + T3 50 = 148; needed by 318 | +170 | +164 (CPLD), +172.8 (74LVC) |

The 74LVC board's RAM margin is smaller than the CPLD's because its chip select goes through six
gates and the 74LV21 (12 ns; no 74LVC21 is stocked), against one CPLD array pass.

The tightest read on both boards is the VIA (+43.3 ns, set by its own data delay).

**Other margins**

| Check | CPLD | 74LVC |
|---|---:|---:|
| RAM write: data set-up / hold / `/WE` width | +50.7 / +45 / +75.3 | +41.6 / +5.7 / +75.3 |
| RDY set-up (tPCS) | +47.3 | +22.6 |
| Wait counter `/LD` set-up | (in the CPLD) | +14.1 |
| Bank register hold at PHI2's fall | +46 (CPLD latch) | +0.9 ('273) |
| FT245 WR width T7 / data set-up T9 / hold T10 | +33.3 / +121.7 / +78.3 | +33.3 / +123.2 / +76.8 |
| FT245 RD# width T1 | +206 | +205 |
| VIA select set-up tACS / hold tCAH | +52.3 / +11 | +60.2 / +3.1 |
| PHI2 high / low (tPWH / tPWL) | +21.3 / +20.3 | +21.3 / +20.3 |

**What the captures changed.**
- RD# ends at the completing PHI2 fall. Before, it stayed low until the address moved, and a status poll passing a decode of `0xE8` popped a received byte.
- WR is high for the stalled cycle's PHI2 low, so it can't re-arm at the next rise.
- The read-back drivers run only while PHI2 is high.
- `/VIACS` is a register clocked on PHI2's fall, then one gate more for the VIA's 10 ns hold. Before, it came up while PHI2 was high on the first stalled cycle.
- On the 74LVC board, PHI2 also holds RD# low through the counter's step from 1 to 2. There Q0 falls as Q1 rises, and the OR of the two blipped RD# high, so the FT245 gave up a second byte.

## Cost of 5 assembled boards (estimate)

| | 5 V Option A | 3.3 V, CPLD | 3.3 V, discrete |
|---|---:|---:|---:|
| PCB (smaller: no ZIF, no IDE-44, no CF) | $25 | $19 | $21 |
| Set-up, stencil | $34 | $34 | $34 |
| Extended part fees | ~$27 | ~$36 | ~$45 |
| Global Sourcing (CPU, VIA) | $42 | $42 | $42 |
| Chips (5 boards) | ~$270 | ~$280 | ~$275 |
| Through-hole joints | ~$18 | ~$12 | ~$12 |
| Passives, connectors, shipping | ~$50 | ~$45 | ~$50 |
| **Total for 5** | **~$470** | **~$470** | **~$480** |
| **Per board** | **~$94** | **~$94** | **~$96** |

## In the repository

v3 is its own board everywhere; v1 and v2 are unchanged.

| Part | v3 |
|------|----|
| Assembler | `HopperSbcDefinesFor(3)`: `CPU_8MHZ`, `W65C22_VIA`, `USB_FT245`, `HOPPER_V3` |
| BIOS | 16K in the flash: the fixed 8K (`0xE000`, copied to RAM page 7) and a bank (`0xC000`, copied to RAM page 9) holding the HF3 file system and XMODEM (`unit Disk bank`, `unit Xmodem bank`). The FT245R's serial driver (`USB_FT245`); bank register 6; FlashErase (`0x3A`), FlashWrite (`0x3B`); errors `FlashError` (`0x17`), `TransferFailed` (`0x18`) |
| Assembler | `unit Name bank`: a unit placed at `0xC000`-`0xDFFF`; fixed code may not call it directly ([Assembler.md](../Assembler.md#banked-units)) |
| Interface | `ZP.BANK` = `0xDF` (v3 only); applets leave `0xDF` alone on every board; the two flash call IDs |
| Emulator | `HopperSbcV3` (`BoardModel.V3`): 6 MHz, 512K RAM, `Sst39Flash` (512K, saved as an image), the window at `0xC000`, the register at `0xDF` (readable), boot from flash `0x0E000`, the expansion select (`IExpansionDevice`), the FT245R (`Ft245Fifo`), waits expansion 4, FIFO 1, VIA 1, flash reads 1. `Hf3Volume` reads and writes HF3 images; `XmodemSender` / `XmodemReceiver` |
| IDE | Debug → Board → Hopper 6502 SBC v3 (3.3 V); the flash kept in `Flash.bin`; Board Files reads HF3; Tools → Real Board Console (COM port: Send File, Receive File, Send Program, Flash BIOS) |
| Tests | `HopperSbcV3Tests`, `Sst39FlashTests`, `Bios.Tests/V3` (boot, flash calls, FLASH, HF3 file system, XMODEM), `V3FlashTests` in the IDE's tests |
| Shell | `FLASH` (16K, [Shell.md](../Shell.md#flash-v3)); `RX name`, `TX name` ([Shell.md](../Shell.md#rx-and-tx-v3)) |
| Captures | `Boards/HopperSBCv3/HopperSBCv3_CPLD.ttlproj`, `HopperSBCv3_74LVC.ttlproj` (TTLSim, 3.3 V); results in [TTLSim captures](#ttlsim-captures) |

## Open issues

1. **Speed.** 6 MHz (Michael's choice), under WDC's 8 MHz rating at 3.3 V.
2. **ATF1502ASV stock** is 0 at LCSC; the ATF1504ASV-15 has the same pins and runs the same file.
3. **TL866II and the SST39VF040** in PLCC-32: not confirmed in XGPro's device list.
4. **Live stock** for every line.
5. **The 74LVC board's counter.** No 74LVC161 is stocked; the CD74AC161 is 21 ns at 3.3 V. At
   6 MHz that still leaves RDY 22.6 ns of set-up and flash reads keep their 1 wait.
6. **Faster waits.** At 6 MHz the VIA and flash reads would fit in 0 waits. They stay at 1 (one
   emulator, clean selects); dropping them is a later speed choice.

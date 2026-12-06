# Hopper SBC at 3.3 V

Research for a 3.3 V version of the v2 board, all SMD, assembled by JLCPCB, set against the 5 V
SMD board Michael chose ([SmdBoard.md](SmdBoard.md), Option A). Nothing here is decided.

Stock and prices are search snapshots: check them in JLC's BOM Tool before ordering. CPU, VIA and
UART timing are read from WDC's and TI's datasheets.

## Answer first

| | |
|---|---|
| **Speed** | **8 MHz**, not 14. WDC rates the W65C02S at 8 MHz at 3.3 V (VIA: 10 MHz). |
| **What it buys** | Current, cheap, well-stocked parts; no ZIF and no oscillator socket; a soldered flash ROM the BIOS can update; one USB cable for power and serial; a CF socket on the board. |
| **Glue** | Possible without a CPLD: about **9 small 74LVC chips**. Or **one ATF1502ASV-15** (the 3.3 V version), running today's `HSBC2_CPLD.PLD` unchanged: 15 ns is ample at 8 MHz. |
| **Teensy** | Can go: the external-clock parts (H12, J3, U10, R14, C15) leave the board. |
| **CF** | Yes: a 50-pin SMD CF socket on the board, no adapter, no IDE-44 header. Card detect comes free. |
| **Cost** | About the same as Option A: **~$90 a board** for 5. |

## The timing at 3.3 V (datasheets)

| | 5 V (Option A) | 3.3 V | Source |
|---|---:|---:|---|
| W65C02S rated clock | 14 MHz | **8 MHz** | WDC W65C02S, Table 6-3 |
| Cycle / PHI2 high | 70 / 35 ns | 125 / 62 ns | same |
| Address valid after PHI2 falls (tADS) | 30 ns | 40 ns | same |
| Read data set-up (tDSR) | 10 ns | 15 ns | same |
| Write data delay (tMDS) | 25 ns | 40 ns | same |
| W65C22S rated clock | 14 MHz | 10 MHz | WDC W65C22, Table 4-3b |
| VIA select set-up to PHI2 rise (tACR) | 10 ns | 10 ns | same |
| TL16C550C RD / WR width; RD to data | 40; 45 ns | same table | TI SLLS177I, 5.7 |
| TL16C550C XIN | 16 MHz | 14.9 MHz | TI, 5.2 |

At 8 MHz a RAM read has 125 - 40 - 15 = **70 ns** for decode and the RAM. With a 10 ns RAM that
leaves 60 ns for the decode: anything works. The tight ones:

| Device | Budget at 8 MHz | Waits |
|--------|-----------------|------:|
| RAM, 10 ns | 60 ns of decode | 0 |
| VIA | select by 52.5 ns (PHI2 rise 62.5 - 10): decode must take under 12.5 ns after the address | 0 with a CPLD or 74LVC (tight), else 1 |
| UART | data 45 ns after RD; RD from PHI2's rise leaves 47.5 ns: 2.5 ns short | 1 |
| CF (PIO mode 0) | 290 ns strobe, 70 ns address set-up | 3 |
| Flash ROM, 70 ns | 40 + decode + 70 + 15 > 125 | 1 (only the boot copy) |

## The parts

| Job | 5 V board (Option A) | 3.3 V board | LCSC | Package | Stock / price (snapshot) |
|-----|----------------------|-------------|------|---------|--------------------------|
| CPU | W65C02S6TPLG-14 | same chip at 3.3 V | none (Global Sourcing) | PLCC-44 | Mouser, $15.90 |
| VIA | W65C22S6TPLG-14 | same chip at 3.3 V | none (Global Sourcing) | PLCC-44 | |
| RAM | AS7C1024B-12 (5 V, 128K) | **IS61WV5128EDBLL-10TLI** (512K, 10 ns) | C1349067 | TSOP-II-44 | 44, $3.41 |
| ROM | AT28C64B in a ZIF-28 | **SST39VF040-70** flash (512K), written by the BIOS | C633806 (TSOP-32), C632853 (PLCC-32) | TSOP-32 / PLCC-32 | 22, $3.02 |
| Glue | ATF1502AS-7 | **ATF1502ASV-15**, or ~9 x 74LVC | C219971 (TQFP-44) | TQFP-44 | **0 at LCSC** (PLCC at other distributors) |
| UART | TL16C550CFNR | same chip (runs at 3.3 V) | C2653186 | PLCC-44 | 19, $5.08 |
| USB serial | FTDI cable on a header | **FT230XS** on the USB socket | C69082 | SSOP-16 | 3,166+, $2.95 |
| Power | 5 V from FTDI or USB-B | USB 5 V to an **AMS1117-3.3** | C6186 (**Basic**) | SOT-223 | plenty |
| Reset | DS1813R-15 | **DS1818R-10** (3.3 V, push button, 150 ms) | C143297 | SOT-23 | ~1,200, $1.20 |
| Clock | DIP socket, 14 MHz can | **8 MHz 3.3 V SMD oscillator**, soldered | C1669936 (Diodes FK0800003) | 3225 | |
| UART crystal | 7.3728 MHz | same | C295094 | HC-49S-SMD | |
| CF | IDE-44 header + adapter | **SMD CF socket** | C17619779 (3M N7E50-7516PK-20), C444350 (UMAX) | SMD | not shown |
| External clock | H12, J3, 74AHCT14 | **gone** (Teensy dropped) | | | |
| Passives, LEDs | 0805 | 0805 | Basic | | |

### Why FT230XS for USB

- **Automatic RTS/CTS** in the chip, so the board's flow control keeps working. The CH340C's
  RTS/CTS are software-driven (Linux kernel discussions, 2024), so it is not a safe choice; the
  CH343P has automatic flow control but is a QFN.
- Windows has FTDI's driver built in. The PC sees a COM port, as with the FTDI cable today.
- The UART side is unchanged: the BIOS does not change.
- One USB cable gives power and serial. The USB-B socket stays (USB-C is an option: two 5.1k
  resistors on CC).

### The ROM: flash, soldered, updated by the BIOS

- The glue drives the flash's `/WE` (writes to `0xE000`-`0xFFFF` while ROMOFF is low go to the
  flash; today they go to the RAM underneath, so this changes).
- A BIOS command writes a new BIOS image into the flash from RAM (SST's command sequence, 4K
  sector erase).
- **The first program:** a blank flash cannot boot, and nothing on the board can write it before
  the BIOS runs. **So keep one PLCC-32 socket** (JLC solders it) for a PLCC-32 SST39VF040
  programmed in a TL866II: its VCC goes down to 1.8 V, so a 3.3 V part is in range (SST39VF040
  support still to confirm in XGPro's list). The socket is for the first program and for
  recovery; updates after that go over USB.

### The CF socket

- A 50-pin SMD CompactFlash socket (Type I), card sticking out of the board edge.
- True IDE mode: card pin 9 (`/OE`, ATA SEL) to GND, `/REG` (44) and `/WE` (36) to 3.3 V, CSEL
  (39) to GND. D0-D7, A0-A2, `/CS0`, `/IORD`, `/IOWR`, RESET, `/DASP` as today.
- CF cards run at 3.3 V (the CF spec allows 3.3 V and 5 V).
- **Card detect:** CD1 and CD2 (pins 26, 25) to a spare VIA pin: the BIOS can see a card.
- No IDE-44 header, no adapter, no 2 mm cable.

### Glue without a CPLD

At 8 MHz, discrete logic works. A sketch (74LVC: 3.3 V, 2.7 ns typical per 74LVC138):

| Chip | Does |
|------|------|
| 74LVC138 #1 | A15-A11 all low (page `0x00`-`0x07`) |
| 74LVC1G332 | A10 or A9 or A8 |
| 74LVC138 #2 | with #1 and the OR: A7-A5 high = `/IOBLK` (`0x00E0`-`0x00FF`) |
| 74LVC138 #3 | A15-A13 high = `0xE000`-`0xFFFF` |
| 74LVC139 | `/IOBLK` with A4: the UART's and CF's half; the VIA decodes A4 itself (CS1) |
| 74LVC00, 74LVC08 | `/ROMCE`, `/RAMCE`, `/MWR` (write protect), the flash's `/WE`, `/IRQ` |
| 74LVC175 + 2 gate chips | the wait counter and strobes (GAL 2's job: 3 flip-flops, a fresh count for back-to-back ROM reads) |

About **9 chips**, all SOIC/TSSOP, all stocked. The decode to `/IOBLK` is 3 gate delays
(about 15 ns worst case): the VIA's 12.5 ns budget is not met, so the VIA gets 1 wait too.

| | One ATF1502ASV-15 | ~9 x 74LVC |
|---|---|---|
| Chips | 1 | ~9 |
| Logic | `HSBC2_CPLD.PLD` as written | new, wired |
| Programming | JTAG cable and ATMISP | none |
| TTLSim | the CPLD model being built now (15 ns timing) | TTLSim's own 74-series models |
| Stock | ATF1502ASV: 0 at LCSC (the ATF1504ASV-15, C614063, in stock at $7.91, same pins) | plenty |
| Wait counts | as today at 8 MHz | fixed by the wiring |

## Cost of 5 assembled boards (estimate)

| | 5 V Option A | 3.3 V, CPLD | 3.3 V, discrete |
|---|---:|---:|---:|
| PCB (smaller: no ZIF, no IDE-44) | $25 | $20 | $22 |
| Set-up, stencil | $34 | $34 | $34 |
| Extended part fees | ~$27 | ~$36 | ~$45 |
| Global Sourcing (CPU, VIA) | $42 | $42 | $42 |
| Chips (5 boards) | ~$270 | ~$280 | ~$275 |
| Through-hole joints | ~$18 | ~$12 | ~$12 |
| Passives, connectors, shipping | ~$50 | ~$45 | ~$50 |
| **Total for 5** | **~$470** | **~$470** | **~$480** |
| **Per board** | **~$94** | **~$94** | **~$96** |

## What changes in the repository

| Part | Change |
|------|--------|
| BIOS | Built with `CPU_8MHZ` (exists). A "write BIOS to flash" command (new). Card detect (optional). |
| Emulator | `HopperSbcV2` at 8 MHz (exists); the flash with its command sequence (new); wait counts if the glue changes. |
| Tests | Benchmarks scale with the clock (about 0.57 of the 14 MHz figures); flash write tests (new). |
| Applets | No change; about 43 % slower than at 14 MHz. |
| TTLSim | TSOP-II-44 (RAM), TSOP-32 or PLCC-32 (flash; PLCC-32 is being added), SSOP-16 (FT230XS), SOT-223 (regulator), 3225 oscillator, a CF socket part, an SST39VF040 model; the CPLD model at 15 ns, or 74LVC timing for the discrete glue. |
| Board | Re-captured from scratch: the 5 V capture work (being done now) only partly carries over. |

## Open issues

1. **Speed.** 8 MHz is WDC's rating at 3.3 V. Running beyond it is not planned.
2. **ATF1502ASV stock** is 0 at LCSC; the ATF1504ASV-15 has the same pins and runs the same file.
3. **TL866II and the SST39VF040** in PLCC-32: not confirmed in XGPro's device list.
4. **CF socket pin count** for the UMAX part (C444350) is not stated; the 3M N7E50-7516PK-20 is a
   50-pin Type I socket.
5. **Live stock** for every line.

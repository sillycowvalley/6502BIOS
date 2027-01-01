# Hopper SBC v2

The next Hopper 6502 single-board computer, captured in TTLSim (`HopperSBCv2.ttlproj`) to
TTLSim's schematic guidelines. The design and its reasons are in
[NextBoard.md](../../Docs/Research/NextBoard.md); this document is the board as captured.

**Status:** captured and simulated; booted in TTLSim at 14, 14.7456 and 8 MHz; laid out and routed
([Layout](#layout)); the PCBs are made, and the author's board runs at 14.7456 MHz. Next step: the bench bring-up,
[HopperSBCv2_Bring_Up.md](HopperSBCv2_Bring_Up.md) (one page:
`Infographics/HopperSBCv2_Bring_Up_Cheat_Sheet.png`).

## At a glance

| | |
|---|---|
| **Chips** | **10**: W65C02S, 2 x CY7C199-15, AT28C64B-15, 2 x GAL22V10D-7LP, W65C22S, TL16C550CN, DS1813, oscillator can; **11** with the optional 74AHCT14 for an external clock |
| **Clock** | 14.7456 MHz can (8 MHz can for bring-up), same socket; or an external clock from the Teensy adapter (J3) |
| **Monitor** | The whole CPU bus and the wait-state strobes on one 1 x 40 header (H8) |
| **RAM** | No wait states at 14.7456 MHz |
| **Boot copy** | ROM to RAM in **33.4 ms** at 14.7456 MHz (35.9 ms at 8 MHz) |
| **Disk** | CompactFlash, 8-bit True IDE, through a CF-to-IDE-44 adapter on H6 |
| **Serial** | FTDI header, 115200 baud, RTS/CTS by the UART itself |
| **Power** | 5 V from the FTDI cable (as today's board) or a USB-B socket, chosen by J2 |

**Wait states**, measured in TTLSim:

| Device | 14.7456 MHz (FAST fitted) | 8 MHz (FAST open) |
|--------|---------------------:|------------------:|
| RAM | 0 | 0 |
| ROM (boot copy only) | 3 or 4 | 1 or 2 |
| VIA | 1 or 2 | 1 or 2 |
| UART | 2 or 3 | 2 or 3 |
| CompactFlash | 3 or 4 (CF7: 6 or 7) | 4 or 5 |

"2 or 3": at 14.7456 MHz the address decode reaches GAL 2 about when PHI2 first rises, so a fast GAL
counts that rise and a slow one does not ([Wait states](#wait-states-gal-2)). At 8 MHz the rise
is always counted. A slow cycle right after another (back to back) always gets the higher figure.
Every count is safe either way. The simulation runs every part at its slowest, so at 14.7456 MHz it
shows the higher figure.

## Block diagram

The capture is drawn to be read: ten titled frames, left to right in signal order (Clock, Reset
and NMI, CPU, Address decode, RAM, ROM, VIA, UART, Power, Headers). Inside a frame the parts are
wired; a net label marks where a signal leaves its frame. The system bus (A0-A15, D0-D7, RWB, PHI2,
`/MRD`, `/MWR`) is labelled at every pin, and so is every connector pin in Headers. Each chip power
pin has its own VCC or GND symbol beside it, so no power wire crosses a signal; the headers keep
one ground chain each (a rail symbol is 4 cells tall, the header pitch 1). The decoupling caps,
with their own VCC and GND symbols, are on the layer "Decoupling". Hide it to read the sheet, but
show it again before Build or Export: TTLSim leaves a hidden layer out of both, and the export
says nothing.

```mermaid
flowchart LR
    X1["X1 oscillator<br/>14.7456 MHz"] -- PHI2 --> CPU["U1 W65C02S"]
    CPU --- BUS(("A0-A15, D0-D7, RWB"))
    BUS --- RAM["U2 RAMLO, U3 RAMHI<br/>CY7C199-15"]
    BUS --- ROM["U4 AT28C64B<br/>ZIF socket"]
    BUS --- VIA["U7 W65C22S<br/>0xF0-0xFF"]
    BUS --- UART["U8 TL16C550C<br/>0xE8-0xEF"]
    BUS --- CF["H6 IDE-44<br/>CF adapter, 0xE0-0xE7"]
    G1["U5 GAL 1<br/>decode"] -- "/RAMLO /RAMHI /MWR /MRD" --> RAM
    G1 -- "/ROMCE" --> ROM
    G1 -- "/IOBLK /ROMCE /SLOW" --> G2["U6 GAL 2<br/>counter, strobes"]
    G2 -- "/ROMOE" --> ROM
    G2 -- "/VIACS" --> VIA
    G2 -- "/IORD /IOWR" --> UART & CF
    G2 -- "RDY, /IRQ" --> CPU
    VIA -- "PB7 ROMOFF" --> G1
    U9["U9 DS1813"] -- "/RES" --> CPU & VIA & CF
```

## Parts

| Ref | Part | Use |
|-----|------|-----|
| U1 | W65C02S6TPG-14 | CPU |
| U2, U3 | CY7C199-15 (DIP-28, 0.3") | RAM: U2 `0x0000`-`0x7FFF`, U3 `0x8000`-`0xFFFF` |
| U4 | AT28C64B-15, in a ZIF-28 | ROM, copied to RAM at reset; `/WE` tied high; pins 1 and 26 on A14 and A13, so a 28C256 fits ([ROM size](#rom-size)) |
| U5 | GAL22V10D-7LP `HSBC2_DEC` | Address decode |
| U6 | GAL22V10D-7LP `HSBC2_STB_CF4` (or `HSBC2_STB_CF7`) | Wait counter, RDY, strobes, VIA select, `/IRQ` |
| U7 | W65C22S6TPG-14 | VIA: GPIO, I2C, 1 ms timer, ROM switch |
| U8 | TL16C550CN | UART |
| U9 | DS1813-15 (TO-92) | Reset ([DS1813 grade](#ds1813-5-or--15)) |
| X1 | 14.7456 MHz can (DIP-14 or DIP-8 combo footprint, socketed) | The clock: X1 pin 8 to J3 pin 1, then PHI2 through J3 |
| J3 | 3-pin jumper | Clock: shunt on 1-2 = the can, on 2-3 = the external clock |
| H12 | 1 x 2 | External clock in (pin 1 GND, pin 2 `EXTCLK`): a twisted pair from the Teensy adapter |
| R14 | 10k | `EXTCLK` pull-down, so U10's input never floats |
| U10 | 74AHCT14, socketed, **fitted only for an external clock** | Squares `EXTCLK`: two gates in series (U10 pin 4 to J3 pin 3); spare inputs to GND |
| C15 | 100 nF | U10's decoupling |
| Y1 | 1.8432 MHz crystal (Würth 830003033B, as Reggie-16), C12/C13 15 pF C0G | UART clock: divisor 1 = 115200, the fastest it gives. CL is 30 pF, so 15 pF caps run it a few tens of ppm fast, as on Reggie: harmless for serial |
| SW1 | Push button | Reset (on the DS1813's `/RST`) |
| SW2 | Push button, R5 10k, C14 100 nF | NMI |
| SW3 | Push button, R13 10k pull-up | User, on PA1: low while pressed. HopperBASIC skips `AUTOEXEC` when it is held at boot (as v1) |
| J1 | 2-pin jumper (upright, pin 1 GND at the bottom), R6 10k | `FAST`: fitted = the fast wait counts (for 10 MHz and up; also safe at 8 MHz) |
| J2 | 3-pin jumper | Power: shunt on 1-2 = FTDI 5 V, on 2-3 = USB-B |
| R1 | 3k3 | RDY pull-up (WAI) |
| R2 | 10k | ROMOFF (PB7) pull-down: ROM on at reset |
| R3, R4 | 4k7 | I2C pull-ups |
| R7 + D2 | 470R, green LED | User LED on PA0 |
| R8 + D1 | 470R, red LED | Power |
| R9 + D3 | 470R, yellow LED | CF activity (`/DASP`) |
| R10, R11 | 10k | CF `IORDY`, `/PDIAG` pull-ups |
| R12 | 10k | CA1 pull-up |
| C1-C9 | 100 nF | One per IC and the can |
| C11 | 100 uF | Bulk at the FTDI header. The made board also has pads for C10 (10 uF); they stay empty: beside 100 uF it adds nothing |
| H1 | 1 x 6 | FTDI cable |
| H2 | 1 x 4 | I2C: GND, +5V, SCL, SDA |
| H3, H4 | 1 x 10 | Port A, port B |
| H5 | 1 x 6 | CA1, CA2, CB1, CB2 |
| H6 | 2 x 22, 2 mm, right angle | IDE-44 for the CF adapter |
| H7 | XUNPU USB-B10-BRW (LCSC C720549), USB-B, right angle | 5 V power in (A-to-B cable); data pins open |
| H8 | 1 x 40, 2.54 mm | Bus monitor ([pinout](#bus-monitor-h8)) |

## Memory map and decode (GAL 1)

| Address | Device | Select |
|---------|--------|--------|
| `0x0000`-`0x00DF` | RAM U2 | `/RAMLO` |
| `0x00E0`-`0x00E7` | CF task file | `/IOBLK`, A3 low |
| `0x00E8`-`0x00EF` | UART | `/IOBLK`, A3 high |
| `0x00F0`-`0x00FF` | VIA | `/VIACS` (GAL 2) |
| `0x0100`-`0x7FFF` | RAM U2 | `/RAMLO` |
| `0x8000`-`0xDFFF` | RAM U3 | `/RAMHI` |
| `0xE000`-`0xFFFF` | ROM U4 for reads while ROMOFF is low; RAM U3 otherwise | `/ROMCE` or `/RAMHI` |

GAL 1 (`GAL/HSBC2_DEC.PLD`; one page: `Infographics/HopperSBCv2_Decoder_GAL.png`) is combinational. Its equations, with `io` = `0x00E0`-`0x00FF` and
`romrd` = a read of `0xE000`-`0xFFFF` with ROMOFF low:

| Pin | Output | Low when |
|-----|--------|----------|
| 23 | `/IOBLK` | `io` |
| 22 | `/ROMCE` | `romrd` |
| 21 | `/RAMLO` | A15 low and not `io` |
| 20 | `/RAMHI` | A15 high and not `romrd` |
| 19 | `/MWR` | PHI2 high, a write, and not (`0xE000`-`0xFFFF` with ROMOFF high): the BIOS copy is write-protected |
| 18 | `/MRD` | a read: the RAMs' `/OE` |
| 17 | `/SLOW` | `io` or `romrd`: GAL 2 counts wait states |

## Wait states (GAL 2)

GAL 2 (`GAL/HSBC2_STB_CF4.PLD`; one page: `Infographics/HopperSBCv2_Wait_State_GAL.png`) counts PHI2 rises during a slow cycle and holds RDY low until the
count is done. `GAL/HSBC2_STB_CF7.PLD` is the same but for the CF with J1 fitted: 7 rises, PIO
mode 0 timing, for a card that cannot keep up with CF4's 4 ([open issue 13](#open-issues)).

- **The count.** Three registers hold a count L in Gray code (one bit changes per step, so no
  strobe decoded from them can glitch). L is 0 between slow cycles. The first rise counted loads
  a start value; each later rise adds one; 7 is DONE and releases RDY; the next rise clears it.
- **Back to back.** Two slow cycles in a row (ROM fetches during the copy) each count afresh: the
  rise after DONE clears the count even while `/SLOW` stays low, so the second one always waits
  W, whatever the race below.
- **The race.** At 14.7456 MHz the decoded `/SLOW` reaches GAL 2 at 37.5 ns, PHI2 rises at 33.9 ns. A
  fast GAL counts that first rise, a slow one waits for the next. So a device gets W - 1 or W
  wait states, and the start of every strobe is set by the **second** rise counted, which gives
  the CF its 70 ns of `/CS0` set-up even on fast parts.

| Device | Rises counted (W), FAST | W, FAST open | Strobe |
|--------|------------------------:|-------------:|--------|
| CF (A3 low) | 4 (CF7: 7) | 5 | `/IORD` or `/IOWR` from the 2nd rise counted |
| UART (A3 high) | 3 | 3 | `/IORD` or `/IOWR` from the 2nd rise counted |
| VIA | 2 | 2 | `/VIACS` from the 1st rise counted |
| ROM | 4 | 2 | `/ROMOE` through the cycle |

**Strobe windows:**

| Signal | Starts | Ends | Why |
|--------|--------|------|-----|
| `/IORD` | 2nd rise counted | PHI2D's fall in DONE (one GAL delay after PHI2's) | CPU read data hold (10 ns) |
| `/IOWR` | 2nd rise counted | the rise into DONE | half a cycle of data and address hold after it |
| `/ROMOE` | the decode | PHI2's fall in DONE | the EEPROM floats within 50 ns: gone 13.9 ns before the next cycle samples |
| `/VIACS` | 1st rise counted | PHI2D's fall in DONE | the VIA acts on every PHI2 high: its select never lingers into the next cycle |
| RDY | driven only while `/SLOW` is low | | low until DONE; the 3k3 pull-up otherwise, so WAI can pull it low |
| `/IRQ` | | | VIA `IRQB` low or UART `INTRPT` high |

**One strobe pair for CF and UART.** The CF's `/CS0` and the UART's `CS0` are both A3, so A3
decides which one answers `/IORD` and `/IOWR`. The CF only acts on a strobe, so `/CS0` following
A3 everywhere is harmless. This freed the GAL 2 pins for `/ROMOE` and `/VIACS`.

## Connections

**CPU (U1):** A0-A15, D0-D7, RWB, PHI2 from J3, SYNC to H8, RESB = `/RES`, RDY from GAL 2 (R1 3k3 pull-up),
IRQB = `/IRQ` from GAL 2, NMIB = `/NMI` (SW2, R5, C14). BE and SOB tied high. PHI1O, PHI2O,
SYNC, VPB, MLB open.

**VIA (U7):** CS1 = A4, CS2B = `/VIACS`, RS0-RS3 = A0-A3, RESB = `/RES`, IRQB to GAL 2.

| VIA pin | Use |
|---------|-----|
| PA0 | User LED (R7, D2); also H3 |
| PA1 | User button (SW3, R13 pull-up): low while pressed; also H3 |
| PA2-PA7 | H3 |
| PB0, PB1 | I2C SCL, SDA (H2, R3, R4); also H4 |
| PB2-PB6 | H4 |
| PB7 | ROMOFF to GAL 1 (R2 pull-down); also H4 |
| CA1, CA2, CB1, CB2 | H5 (CA1 pulled up by R12) |

**UART (U8):** CS0 = A3, CS1 = +5 V, `/CS2` = `/IOBLK`, A0-A2, `/RD1` = `/IORD`, `/WR1` = `/IOWR`,
RD2, WR2 and `/ADS` to GND, RCLK to `/BAUDOUT`, XIN/XOUT = Y1. MR to GND: the BIOS sets every
register at boot. `/DSR`, `/DCD`, `/RI` held inactive (high).

**FTDI (H1):** 1 GND, 2 CTS# (from the UART's `/RTS`), 3 VCC (the board's 5 V), 4 TXD (to SIN),
5 RXD (from SOUT), 6 RTS# (to the UART's `/CTS`).

**Clock (X1, J3, H12, U10):** PHI2 comes from J3's middle pin.

```mermaid
flowchart LR
    X1["X1 can"] -- "pin 8" --> J1p["J3 pin 1"]
    T["Teensy adapter<br/>(100 R at its pin)"] -- "twisted pair" --> H12["H12 EXTCLK"]
    H12 --> U10["U10 74AHCT14<br/>two gates"]
    U10 -- "pin 4" --> J3p["J3 pin 3"]
    J1p --- P["J3 pin 2<br/>PHI2"]
    J3p --- P
```

| J3 shunt | PHI2 from |
|----------|-----------|
| 1-2 (as captured) | The can, X1. U10 may be left out of its socket |
| 2-3 | The Teensy adapter through H12; fit U10 |

- **Why U10:** the adapter's 100 R and the pair would otherwise drive the whole PHI2 net (about
  50 pF), giving edges of about 11 ns where the W65C02S asks for 5 ns and GAL 2's counter is
  clocked. U10's Schmitt input is the pair's only load, and its output drives PHI2 fast.
- **A slow clock is fine:** the W65C02S is static; GAL 2's counts and the VIA's 1 ms tick scale
  with it; the UART keeps its own crystal.

### Bus monitor (H8)

The whole CPU bus and the wait-state strobes, for a scope, a logic analyser or the Teensy. Ground
every 8 pins, and on both sides of PHI2. Nothing on the board drives through it.

| Pins | Signals |
|-----:|---------|
| 1 | GND |
| 2-9 | A0-A7 |
| 10 | GND |
| 11-18 | A8-A15 |
| 19 | GND |
| 20-27 | D0-D7 |
| 28 | GND |
| 29 | PHI2 |
| 30 | GND |
| 31-35 | RWB, SYNC, RDY, `/RES`, `/IRQ` |
| 36 | GND |
| 37-40 | `/SLOW`, `/IORD`, `/IOWR`, `/ROMOE` |

`/NMI` is not on it: probe it at SW2.

**Power (J2, H7):** one 5 V source at a time, picked by J2's shunt.

```mermaid
flowchart LR
    FTDI["H1 pin 3<br/>FTDI 5 V"] -- 5V_FTDI --> J1p["J2 pin 1"]
    USB["H7 pin 1<br/>USB-B VBUS"] -- 5V_USB --> J3p["J2 pin 3"]
    J1p --- C["J2 pin 2<br/>board +5V"]
    J3p --- C
```

| J2 shunt | Board powered from |
|----------|--------------------|
| 1-2 (as captured) | The FTDI cable |
| 2-3 | The USB-B socket (a USB charger or PC, A-to-B cable) |

H7: 1 VBUS to J2 pin 3; 4 GND and the shell's two lugs (5, 6) to GND; 2 D- and 3 D+ open. No
fuse: the maintainer's decision.

**I2C (H2):** 1 GND, 2 +5V, 3 SCL, 4 SDA: today's board order, so an SSD1306 module plugs straight
in. This departs from TTLSim's house rule (VCC on the highest pin) on the maintainer's decision.

**CompactFlash (H6, IDE-44, standard IDE numbering):**

| IDE pin | Signal | Connected to |
|---------|--------|--------------|
| 1 | RESET- | `/RES` |
| 3, 5, 7, 9, 11, 13, 15, 17 | D7 ... D0 | D7 ... D0 |
| 4-18 (even) | D8-D15 | open: 8-bit mode |
| 23 | DIOW- | `/IOWR` |
| 25 | DIOR- | `/IORD` |
| 27 | IORDY | R10 pull-up |
| 28 | CSEL | GND: master |
| 33, 35, 36 | DA1, DA0, DA2 | A1, A0, A2 |
| 34 | PDIAG- | R11 pull-up |
| 37 | CS0- | A3 |
| 38 | CS1- | +5 V: the control block is not used |
| 39 | DASP- | D3 activity LED |
| 41, 42 | +5 V | VCC |
| 2, 19, 22, 24, 26, 30, 40, 43 | GND | GND |
| 20, 21, 29, 31, 32, 44 | key, DMARQ, DMACK-, INTRQ, IOCS16-, NC | open |

**Is the IDE-44 header right?** Yes. TTLSim's `hdr-2mm-44` is the part the Reggie-16 Peripheral
board's CF module uses with a CF-to-IDE-44 adapter, and its footprint already carries that
adapter's row order. The adapter grounds the card's `/OE` pin, so the card powers up in True IDE
mode. For a 6502: only D0-D7 are wired, the BIOS sends SET FEATURES `0x01` (8-bit transfers)
first, `/CS0` with DA0-DA2 reach the task file at `0x00E0`-`0x00E7`, and with J1 fitted GAL 2 CF4's strobes give
PIO mode 3 and 4 timing (at 14.7456 MHz a read strobe of about 170 ns and a write of about 136 ns,
against 80 and 70 ns), and CF7's PIO mode 0 (about 370 and 340 ns, against 290 ns), for a card too
slow for CF4; with J1 open, at 8 MHz, both give PIO mode 0 (437 and 375 ns). IORDY is only pulled up ([open issue 13](#open-issues)). The IDE-44 has no card-detect line, so
the board has no card detect.

## Timing at 14.7456 MHz

The board's can. It is above the W65C02S's rating (14 MHz: a 70 ns cycle, 35 ns each half), and
the author's board runs at it. By the datasheets, every part at its slowest, these margins go
negative (TTLSim run at 14.7456 MHz; it boots, all eight checks pass, no electrical fault):

| Check | Measured | Needs | Spare |
|-------|---------:|------:|------:|
| CPU cycle (tCYC) | 67.8 ns | 70 | **-2.2 ns** |
| PHI2 high and low (tPWH, tPWL), 50 % can | 33.9 ns | 35 | **-1.1 ns** |
| CPU read set-up (tDSR), opcode fetch after an I/O read | 7.8 ns | 10 | **-2.2 ns** |
| GAL 2 set-up of A3, A4 at PHI2's rise | 3.9 ns | 4.5 | **-0.6 ns** |
| UART address hold after RD (th7) | 15 ns | 20 | **-5 ns** (open issue 3, as at 14 MHz) |
| CPU read set-up (tDSR), RAM after a ROM read | 10.3 ns | 10 | 0.3 ns |
| ROM read, fast GAL (3 waits, computed) | 271 ns | 197.5 | 74 ns |
| CPU RDY set-up (tPCS) | 21.9 ns | 10 | 11.9 ns |

The sheets' figures are the worst case over supply and temperature; typical parts are faster,
which is why it runs. The risk is a hot board, a supply near 4.75 V or a slow batch of CPUs or
GALs: if a board is flaky at 14.7456 MHz, try the 8 MHz can before anything else.

## Timing at 16 MHz

A 16 MHz can is past the W65C02S's 14 MHz rating and past every limit of
[Slower parts](#slower-parts-and-other-clocks). The author's board boots at it and runs `int`,
`cc` and `mku` correctly; how it does over hours is open issue 14. By the datasheets, every
part at its slowest (TTLSim run at 16 MHz; it boots, all eight checks pass, no electrical
fault):

| Check | At 16 MHz | Needs | Spare |
|-------|----------:|------:|------:|
| CPU cycle (tCYC) | 62.5 ns | 70 | **-7.5 ns** |
| PHI2 high and low (tPWH, tPWL), 50 % can | 31.3 ns | 35 | **-3.8 ns** |
| CPU read set-up (tDSR), opcode fetch after an I/O read | 2.5 ns | 10 | **-7.5 ns** |
| CPU read set-up (tDSR), RAM after a ROM read | 5.0 ns | 10 | **-5.0 ns** |
| GAL 2 set-up of A3, A4 at PHI2's rise | 1.2 ns | 4.5 | **-3.3 ns** |
| ROM read, fast GAL (3 waits, computed; the copy at reset) | 250 ns | 197.5 | 52 ns |
| CPU RDY set-up (tPCS) | 17.5 ns | 10 | 7.5 ns |
| CF read and write strobes | about 156 and 125 ns | 80 and 70 | PIO mode 3 and 4 still met |

Nothing here is promised: it runs because typical parts beat their sheets, and heat or a low
supply takes that away. 14.7456 MHz stays the board's clock.

## Timing at 14 MHz

From the TTLSim run at 14 MHz, the W65C02S's rating (every delay at its datasheet maximum;
[Simulation](#simulation)):

| Check | Measured | Needs | Spare |
|-------|---------:|------:|------:|
| CPU read set-up (tDSR), RAM after a ROM read | 13.9 ns | 10 | 3.9 ns |
| CPU read set-up (tDSR), opcode fetch | 11.4 ns | 10 | 1.4 ns |
| PHI2 high and low (tPWH, tPWL), 50 % can | 35.7 ns | 35 | 0.7 ns |
| GAL 2 set-up of A3, A4 at PHI2's rise | 5.7 ns | 4.5 | 1.2 ns |
| CPU RDY set-up (tPCS) | 23.7 ns | 10 | 13.7 ns |
| CPU RDY hold (tPCH) | 45 ns | 10 | 35 ns |
| CPU read data hold (tDHR) | 45 ns | 10 | 35 ns |
| VIA select set-up (tACS) | 59.4 ns | 10 | 49.4 ns |
| VIA select hold (tCAH) | 15 ns | 10 | 5 ns |
| UART RD width (tw7) | 110 ns | 40 | 70 ns |
| UART WR width (tw6) | 71.4 ns | 40 | 31.4 ns |
| UART address hold after RD (th7) | 15 ns | 20 | **-5 ns** (open issue 3) |
| RAM write checks (tPWE, tSD, tHD) | pass | | |

The VIA reports "select during PHI2 high" three times a run: that is GAL 2 asserting `/VIACS`
just after the first rise counted, by design; the access is at the next rise, with 59 ns of
set-up.

## Slower parts and other clocks

For a builder who cannot find the -7 GALs or the -15 SRAMs. Both GALs the same grade; X1 a 50 %
can. U2 and U3 sit in 0.3" sockets: the CY7C199 in its 0.3" DIP (CY7C199-15PC, CY7C199-35PC). A
0.6" part (most 62256s, the AS6C62256 in PDIP) does not fit.

| GALs (U5, U6) | SRAM (U2, U3) | Top clock | Can | Burn |
|---------------|---------------|----------:|----:|------|
| GAL22V10D-7 or ATF22V10C-7 | CY7C199-15 | 14.3 MHz | **14.7456 MHz**: above the W65C02S's 14 MHz (a 67.8 ns cycle against 70); proven on the author's board ([Timing](#timing-at-147456-mhz)) | `hopper-bios-14mhz.bin` |
| GAL22V10D-7 or ATF22V10C-7 | CY7C199-35 | 11.9 MHz | 10 MHz | `hopper-bios-10mhz.bin` |
| GAL22V10D-10 or ATF22V10C-10 | CY7C199-15 | 10.9 MHz | 10 MHz | `hopper-bios-10mhz.bin` |
| GAL22V10D-10 or ATF22V10C-10 | CY7C199-35 | 10.9 MHz | 10 MHz | `hopper-bios-10mhz.bin` |
| GAL22V10D-15 or ATF22V10C-15 | either | none | **never** | |

Any combination above also runs at 8 MHz (the bring-up can) with `hopper-bios-8mhz.bin`. A -15
GAL is never safe, at any clock.

An ATF22V10C-7 (tsu 3.5 ns, not 4.5) also runs the -35s at 12 MHz, with `hopper-bios-14mhz.bin`.

**Never:**

| Part | Why |
|------|-----|
| A -15 GAL | GAL 1 ends `/MWR` up to 15 ns after PHI2 falls; the CPU may move the address and data 10 ns after it (tAH, tDHW), so a write can land in the wrong cell, at any clock |

**What sets each limit** (T is the clock period; every part at its slowest):

| Check | Holds when | -7 | -10 | -15 |
|-------|------------|---:|----:|----:|
| CPU read set-up after an I/O read (the device lets go) | 30 + 2 tpd + 15 + 10 ns <= T | 14.3 MHz | 13.3 MHz | 11.8 MHz |
| CPU read set-up from a CY7C199-35 | 30 + tpd + 35 + 10 ns <= T | 12.1 MHz | 11.8 MHz | 11.1 MHz |
| GAL 2 set-up of A3, A4 | 30 ns + tsu <= T/2 | 14.5 MHz | 13.9 MHz | 12.5 MHz |
| GAL 2 set-up of `/SLOW`, clear of the first rise | 30 ns + tpd + tsu <= T/2 | 11.9 MHz (and 14: there `/SLOW` comes after the rise) | 10.9 MHz | 9.1 MHz |
| Write hold (GAL 1) | tpd <= 10 ns | 2.5 ns spare | 0 spare | **-5 ns** |

GAL figures: Lattice's GAL22V10 sheet (tpd, tco, tsu: -7 7.5, 4.5, 4.5; -10 10, 7, 6; -15 15,
8, 10) and Microchip's ATF22V10C (-7 7.5, 4.5, 3.5; -10 10, 6.5, 4.5; -15 15, 8, 10). The `/SLOW`
row is the race of [Wait states](#wait-states-gal-2): at 12 MHz with -7 GALs `/SLOW` lands inside
GAL 2's set-up window, so 12 MHz is out though 14 is in. The CY7C199-15 is never the limit.

**Simulated:** TTLSim (`main` at d6567dd), this capture with `BootTest.hex` in U4, each run with
the grades set; "boots" is all eight checks of [Simulation](#simulation).

| Clock | GALs | SRAM | Result | Tightest |
|------:|------|-----:|--------|----------|
| 14.7456 MHz | -7 | -15 | boots | read set-up **-2.2 ns**; PHI2 widths **-1.1 ns**; A3, A4 set-up **-0.6 ns** |
| 14 MHz | -7 | -15 | boots | read set-up 1.4 ns |
| 14 MHz | -10 | -15 | boots | read set-up **-3.6 ns**; A3, A4 set-up **-0.3 ns** |
| 12 MHz | -7 | -15, -35 | boots | `/SLOW` set-up **-0.3 ns** (-35: read set-up 0.8 ns) |
| 12 MHz | ATF -7 | -35 | boots | `/SLOW` set-up 0.7 ns; read set-up 0.8 ns |
| 12 MHz | -10 | -15 | boots | `/SLOW` set-up **-4.3 ns** |
| 10 MHz | -7 | -35 | boots | `/SLOW` set-up 8.0 ns |
| 10 MHz | -10 | -15, -35 | boots | `/SLOW` set-up 4.0 ns |
| 10 MHz | -15 | -15 | boots | `/SLOW` set-up **-5.0 ns** |
| 8 MHz | -15 | -15 | boots | `/SLOW` set-up 7.5 ns |

Computed only, not simulated: the write hold (TTLSim's W65C02S keeps the address and data to
their latest, 30 ns, never their earliest, 10 ns: so the -15 GALs boot there and are still
refused) and the CY7C199-35's write figures (no -35 sheet is in hand).

**The clock and the BIOS:**

| Can | Burn | J1 (FAST) | What else changes |
|----:|------|-----------|-------------------|
| 14.7456 MHz | `hopper-bios-14mhz.bin` | fitted | nothing: the board's can |
| 16 MHz | `hopper-bios-16mhz.bin` | fitted | past the CPU's rating: [Timing at 16 MHz](#timing-at-16-mhz). With the 14 MHz build it runs the same, but the 1 ms tick is 0.92 ms: time reads 8.5 % fast |
| 12 MHz | `hopper-bios-14mhz.bin` | fitted | the 1 ms tick is 1.23 ms: time reads 19 % slow |
| 10 MHz | `hopper-bios-10mhz.bin` | fitted | nothing: its own build |
| 8 MHz | `hopper-bios-8mhz.bin` | open (fitted works, slower) | nothing: the bring-up clock |

- **J1 fitted above 8 MHz.** Open, the ROM gets 2 waits: 10 MHz leaves 2.5 ns (-7 GALs) or none
  (-10), and the CF's mode 0 strobe is short above 12 MHz. Fitted is safe at every clock, the CF at
  PIO mode 3 and 4 timing.
- **Only the tick needs the build.** The BIOS knows the clock only for the VIA's 1 ms tick
  (`BIOS/Time.asm`) and the CF time-out (2 s in the 16, 14 and 10 MHz builds; the 8 MHz build's is
  longer). Serial keeps its
  own crystal (115200 at any clock); the wait counts are in cycles, so every strobe only grows.

## Simulation

Run in this session with TTLSim's engine (branch `claude/hopper-sbc-v2` of TTLSim, which adds the
W65C02S, W65C22S and TL16C550C models) on this capture, with the real DS1813 (150 ms reset) and
the boot test ROM `BootTest.hex` in U4. The test ROM:

1. copies `0xE000`-`0xFFFF` onto itself (ROM reads, RAM writes);
2. sets PB7: the ROM goes away, the CPU carries on from the RAM copy;
3. writes `0x55` to `0xE100` (write-protected) and reads it back;
4. writes and reads the UART's scratch register and reads the VIA's DDRB;
5. stops (STP).

| Run | Result | Electrical faults | Timing violations |
|-----|--------|------------------:|------------------:|
| 14.7456 MHz, FAST fitted | all 8 checks pass; copy 33.4 ms | 0 | 0 (warnings: the negative margins of [Timing at 14.7456 MHz](#timing-at-147456-mhz)) |
| 16 MHz, FAST fitted (CF4 and CF7) | all 8 checks pass; copy 30.8 ms | 0 | 0 (warnings: the negative margins of [Timing at 16 MHz](#timing-at-16-mhz)) |
| 8 MHz, FAST open | all 8 checks pass; copy 35.9 ms | 0 | 0 |
| 8 MHz, FAST fitted | all 8 checks pass; copy 58.5 ms | 0 | 0 |

The copy times are from the CPU's bus trace on TTLSim's W65C02S model (dummy
reads as the sheet's Table 7-1, `main` at 8303abc): reset to STP takes 492,430
cycles at 14.7456 and 16 MHz, 467,816 at 8 MHz with FAST fitted and 287,290 with it open, waits included. The
emulator (`HopperSbcV2`) takes exactly these (`HopperSbcV2Tests`).

The checks: STP reached; `0xE100` reads back the ROM's byte (`0x13`) after the `0x55` write;
the UART reads back `0xA5`; the VIA reads back `0x80`; the done marker; the copy wrote all
8192 bytes, each the ROM's; every read at `0xE000`+ after the switch comes from RAM with no
wait and the ROM's byte; no RAM cycle waits. GAL 1 was also swept over all 2^14 inputs through
TTLSim's GAL22V10 model against its equations: 0 mismatches.

## ROM size

U4's pins 1 and 26 carry A14 and A13: on the AT28C64B they are unused (pin 26 not connected,
pin 1 at most an open-drain RDY/BUSY that pulls low only while the chip writes, never with `/WE`
tied high), and on a 28C256 they are its top two address lines. GAL 1 selects U4 only in the ROM
window, so:

| Part | Window (GAL 1's `rom_t`) | The image sits at |
|------|--------------------------|-------------------|
| AT28C64B | `0xE000`-`0xFFFF` (as built) | `0x0000`-`0x1FFF` of the chip |
| 28C256, GALs unchanged | `0xE000`-`0xFFFF` | `0x6000`-`0x7FFF` of the chip (A13, A14 high) |
| 28C256, a 16K window | `0xC000`-`0xFFFF` (`rom_t` on A15 & A14; `MWR`'s A13 term goes) | `0x4000`-`0x7FFF` |

A bigger window takes RAM from under it only while the ROM is on (`RAMHI_N` follows `rom_t`); the
emulator's `HopperSbcV2` and the BIOS's copy loop assume 8K and change with it.

## DS1813: -5 or -15

| Grade | Trips at (typical) | Meant for |
|-------|-------------------:|-----------|
| DS1813-5 | 4.62 V (4.50-4.75) | 5 V +/- 5 % parts |
| DS1813-15 | 4.12 V (4.00-4.24) | 5 V +/- 10 % parts |

The W65C02S at 14 MHz and the GAL22V10D-7LP are rated at 5 V +/- 5 % (4.75 V minimum).

- **-15 (fitted, captured):** the board runs from a USB port or the FTDI cable, and a port under
  load can sit between 4.50 and 4.75 V, where a -5 would hold the board in reset. Between 4.24 V
  and 4.75 V the CPU and GALs run outside their rating without a reset.
- **-5:** holds the board in reset before the supply leaves the parts' rating; for a supply
  known to stay above 4.75 V.

Same footprint and pins: only the value changes. Trip figures are from memory of the Analog
Devices sheet, which could not be fetched here (open issue 1).

## Export to EasyEDA

The capture needs TTLSim with the W65C02S, W65C22S, TL16C550C, the USB-B socket (`usb-b`) and
the 1 x 40 header (`hdr-out-40`), all on TTLSim's `main`. An older TTLSim refuses the file
("Unknown header ..."). **File > Export EasyEDA...** writes `HopperSBCv2.epro2` beside the
capture; a fresh export is laid out again from the description by the pass (below).

## Layout

`HopperSBCv2.epro2` is the board, laid out by TTLSim's `reggie16-layout pass` from its
description, `HopperSBCv2.board.json` (every part's place, the cable headers' edges, the
jumpers' ends), to TTLSim's `PCB_LAYOUT_GUIDELINES.md`.

| | |
|---|---|
| **Size** | 160 x 155 mm, two layers, M3 holes 4.5 mm in from each corner |
| **North** | bus monitor (H8), external clock (H12, J3, U10), beside the CPU row |
| **West** | CF adapter (H6, north), port A (H3), port B (H4), handshake (H5), OLED / I2C (H2, south) |
| **East** | USB-B (H7), FTDI (H1), the power jumper J2 and the bulk caps |
| **South** | the buttons (reset, NMI, user) and the LEDs (power, user, CF) |
| **ICs** | every one at rotation 0, notch west, each decoupler at its VCC pin (the CPU's is pin 8, south row; the VIA's pin 20, south-east corner) |
| **Checks** | layout check clean; two-layer check clean (pours, rules, stitching vias) |
| **Header pins** | every pin of H8 (bus monitor), H1 (FTDI), H2 (I2C) and the ports H3, H4, H5 named on the silk beside it (the description's `pinNames`) |
| **GND pins** | GND is pin 1 on every header and jumper that carries it, at the left or bottom end |
| **CPU escape** | no stitching vias between the CPU and the RAM row, at the CPU's west end, or between the CPU and H8: A0-A11 leave the CPU's south row and run round it to H8 |
| **Crystal** | Y1 centred on U8's XIN and XOUT (pins 16, 17), 6.4 mm south of the pin row; C12 and C13 in line with it, each signal pad beside its crystal pin, GND outward |
| **Routing load** | 4.88 m/dm2 (spanning trees 12.1 m) |
| **Route** | Freerouting, from `HopperSBCv2.dsn`, its session `HopperSBCv2.ses` written into the board: the 82 signal nets at 0.254 mm (one segment necked to 0.19 mm); VCC, GND and the 5 V legs at 1.0 mm on 1.0 mm vias; 2,054 segments, 13.0 m of track, 137 router vias; XIN and XOUT 11.6 mm each, no via; the 203 stitching vias kept, the route clear of them |
| **Routed checks** | every net but GND joined by its own copper (85 of 85, VCC among them); nothing under 0.152 mm; two-layer check clean (199 stitching vias, after four were taken out in EasyEDA); the pads' nets the capture's on all 489; the rebuilt pours leave no GND island; EasyEDA's DRC clean |
| **Schematic in the board file** | the copy EasyEDA keeps inside `HopperSBCv2.epro2` is the export's from before H12 and J1 took GND on pin 1 and U4 took A13 and A14, so its Import Changes from Schematic offers to undo them: never apply it. The capture, `HopperSBCv2.ttlproj`, is the schematic of record |


## Open issues

1. **DS1813 sheet unchecked.** Analog Devices' site refuses automated fetches, so the trip
   points above are the commonly quoted ones. TTLSim's W65C02S, W65C22S and AT28C64B-15 figures
   are checked against WDC's and Microchip's sheets. Closes when the DS1813 sheet's trip points
   and reset time are read and agree.
2. **PHI2 duty.** The W65C02S needs 35 ns high and low at 14 MHz; at 14.7456 MHz a 50 % can gives
   33.9 ns, and one rated 45-55 % can give 30.5 ns. The author's board runs. Closes when the can's
   duty is measured on the scope.
3. **UART address hold after RD:** TI asks 20 ns (th7); `/IORD` ends 15 ns after PHI2 falls and
   the CPU's address moves at 30 ns at the latest, 10 ns at the earliest. Closes when the bench
   reads the UART's registers (LSR, RBR) at 14.7456 MHz with no side effect.
4. **Slowest-corner runts.** With the CPU's tADS at 30 ns and GAL 1 at 7.5 ns, the decode of the
   old address outlasts the next cycle's PHI2 rise by 1.8 ns, so `/IORD`, `/ROMOE` and `/VIACS`
   can show a runt of up to 1.8 ns at the first rise after their cycle. None at faster parts.
   Closes when the scope shows none at 14.7456 MHz.

<!-- 5 retired -->

<!-- 6 retired -->

7. **Breadboard test** of the GAL equations at 8 MHz, then 14.7456 MHz. Closes when the boot test ROM
   runs on the bench.

<!-- 8 retired -->

<!-- 9 retired -->

<!-- 10 retired -->

<!-- 11 retired -->

12. **The first rise's set-up.** GAL 2 samples `/SLOW`, `/IOBLK` and `/ROMCE` at a slow cycle's
    first PHI2 rise. By the sheets they settle 11 to 37.5 ns into the cycle (the CPU's address
    moves between tAH, 10 ns, and tADS, 30; GAL 1 adds 1 to 7.5), and at 14.7456 MHz the rise is at
    33.9 ns, inside that span: a change within GAL 2's 4.5 ns set-up is allowed. The three count
    registers could then start apart, and a start at DONE (`100`) gives a UART, VIA or ROM access
    no wait. The simulation (every part at its slowest) misses it at 14 and 14.7456 MHz and hits it at 12 MHz
    (-0.3 ns, [Slower parts](#slower-parts-and-other-clocks)). Closes when the design keeps the
    decode out of the window at 14.7456 MHz, or the bench runs the CF and UART for hours at 14.7456 MHz
    without a fault (`soak`, [Shell.md](../../Docs/Shell.md)), and boots every time it is reset.

13. **The CF at PIO mode 3 and 4 timing.** With GAL 2 CF4 the card must keep up with a 136 ns
    write strobe, and the board does not use IORDY, which the ATA standard expects a host to use for
    modes 3 and 4. Most CompactFlash cards meet mode 4 without it; an old or slow one may not, and
    then needs CF7 (PIO mode 0). The boot test ROM in [Simulation](#simulation) does not touch the
    CF, so CF4 is checked in the emulator only, not in TTLSim; the capture carries CF4. Either GAL
    runs the same BIOS; the emulator models CF4, so on CF7 the card's commands run a little slower
    than the emulator's times. The author's card runs CF4: `cc sieve` and `cc mandel` each 0.07 s and
    `du /usr` 0.35 s quicker than on CF7, as the emulator predicts, and `mku` and the builds run
    clean. Closes when Part 10 of the board proof passes with CF4 on
    each card to hand.

14. **16 MHz over time.** The author's board boots at 16 MHz and its first programs run correctly,
    past the datasheets' limits ([Timing at 16 MHz](#timing-at-16-mhz)). Closes when `soak` has
    run there for hours, warm, without a fault.

## Files

| File | |
|------|---|
| `HopperSBCv2.ttlproj` | The capture (U4 carries `BootTest.hex`; J1 fitted; J2 on FTDI; J3 on the can; X1 at 14 MHz) |
| `HopperSBCv2.epro2` | The board, laid out and routed; EasyEDA Pro 4.1 opens it |
| `HopperSBCv2.board.json` | The layout's description (the places and the silk's marks) |
| `HopperSBCv2.zip` | The Gerbers, from the board as DRC passed it |
| `HopperSBCv2_BOM.html`, `HopperSBCv2_BOM.pdf` | The bill of materials on one A4 page (Parts above, with the bring-up's sockets and headers); the PDF printed from the HTML, as its opening comment says. `BomTests` checks it names every part above |
| `HopperSBCv2.dsn`, `HopperSBCv2.ses` | The board for Freerouting, and its route: 86 nets, VCC, GND and the 5 V legs at 1.0 mm, the stitching vias kept clear |
| `GAL/HSBC2_DEC.PLD`, `GAL/HSBC2_DEC.jed` | GAL 1: CUPL source and fuse map |
| `GAL/HSBC2_STB_CF4.PLD`, `GAL/HSBC2_STB_CF4.jed` | GAL 2: CUPL source and fuse map, the CF at PIO mode 3 and 4 (the capture's) |
| `GAL/HSBC2_STB_CF7.PLD`, `GAL/HSBC2_STB_CF7.jed` | GAL 2 with the CF at PIO mode 0, for a card too slow for CF4 |
| `BootTest.hex` | The boot test ROM (8K, Intel HEX) |
| `BringUp/Blink`, `BlinkStack`, `Echo` (`.asm`, and `.hex` for Xgpro) | The bring-up's first three ROMs: the LED with no RAM, then with the RAMs, then the UART |
| `BringUp/Blink10Hz` (`.asm`, `.hex` addressed from 0) | Blink at 10 Hz on the capture's 14 MHz, for a demo in TTLSim (bring-up document, Demo in TTLSim) |
| `BringUp/BlinkSlowClock` (`.asm`, `.hex` addressed from 0) | D2 flipped every 29 cycles, 2.9 s with X1 at 10 Hz, for watching the board run in TTLSim (bring-up document) |
| `HopperSBCv2_Bring_Up.md` | The bench bring-up, stage by stage |
| `HopperSBCv2_Board_Proof.md` | The bench script that proves the BIOS, every applet and benchmark, the 14.7456 MHz build and other CompactFlash cards on the board, with the emulator's predicted times |
| `Infographics/HopperSBCv2_Bring_Up_Cheat_Sheet.html`, `.png` | The bring-up on one page |
| `Infographics/HopperSBCv2_Decoder_GAL.html`, `.png` | GAL 1 on one page: its schematic, how it works, what is smart about it |
| `Infographics/HopperSBCv2_Wait_State_GAL.html`, `.png` | GAL 2 (CF4) on one page: its schematic, a CF access cycle by cycle, how it works, what is smart about it |

The fuse maps are GalForge's (github.com/sillycowvalley/GalForge), compiled from the `.PLD`
files. Their 5,828 logic fuses are the ones the capture runs, fuse for fuse; GAL 2's registers
state no `.ar` or `.sp`, so its reset and preset rows stay erased and never fire.

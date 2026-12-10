# Hopper SBC v2 bring-up

The first build of the Hopper SBC v2 ([HopperSBCv2.md](HopperSBCv2.md)), stage by stage. Each
stage says what to fit, what to measure, what it should read, and when to stop. Then: what to do
when a reading is wrong.

The figures here are the ones to compare against. Each stage ends with what to paste back. The
one-page summary is `Infographics/HopperSBCv2_Bring_Up_Cheat_Sheet.png`.

## The plan

| Stage | Fit | Check | Supply limit |
|---|---|---|---|
| 0 | bare board | meter: no short | off |
| 1 | everything but the chips and the can | meter: VCC, GND | off |
| 2 | nothing more | first power: 5-10 mA, VCC at every socket, the buttons; then USB-B and FTDI power | 100 mA |
| 3 | program both GALs and the ROMs | Verify; the checksums | (the T48) |
| 4 | the 8 MHz can | PHI2, `/RES` | 100 mA |
| 5 | the CPU, with the NOP jig on H8 | free-run: SYNC, A0, A15 | 100 mA |
| 6 | both GALs, the jig still on | the decode: A15, `/SLOW`, `/RAMHI`, `/IORD` | 500 mA |
| 7 | the ROM (NOP loop), jig off | A12, RDY; J1 changes the waits | 500 mA |
| 8 | both RAMs, the VIA, the UART; BootTest ROM | reset to STP in 35.91 ms | 750 mA |
| 9 | CfTest ROM, the FTDI cable | the banner over serial | 750 mA |
| 10 | the BIOS (8 MHz build) | `SYSTEM READY`, `MEM` | 750 mA |
| 11 | a CompactFlash card | `FORMAT`, `DIR` | 750 mA |
| 12 | the 14 MHz can, J1 fitted, the BIOS (14 MHz build) | PHI2 widths; the BIOS | 750 mA |
| 13 | the bench supply off | the board on USB-B, then on the FTDI cable | (the port) |

**Every part on the v2 is through-hole.** JLCPCB placed nothing on it: every part is soldered by
hand. There is no BOM file: the [Parts table](HopperSBCv2.md#parts) in `HopperSBCv2.md` is the
BOM, and the silk gives each part's reference.

**U10 (74AHCT14) stays out.** It is only for the Teensy's external clock (J3 on 2-3), which this
schedule does not cover ([Open issues](#open-issues)). J3's shunt stays on **1-2** (`CAN`).

**The can.** X1 has six turned-pin receptacles:

| Can | Goes in |
|---|---|
| Half-size (DIP-8) | the **four receptacles at the pin-1 end** |
| Full-size (DIP-14) | the **four corner receptacles** |

Pin 1 of the can (its dot or sharp corner) at the footprint's pin 1, the **south-west** corner, as
every chip's pin 1 (all notches face **west**). Start with the **8 MHz** can. The 14 MHz can waits
for stage 12. Mark the fitted can's frequency beside X1 with a fine marker.

**The bench supply goes on H2** (the I2C header, west edge, south end): **pin 1 GND, pin 2 +5V**,
as the silk names them. J2's shunt is **off** for every bench stage: the FTDI cable and the USB-B
socket then feed nothing. The bench supply's limit is the fuse.

**The board has no reverse-polarity diode.** A supply on H2 the wrong way round reaches every
chip. Stage 2 checks the leads with the meter before they touch the board.

**Never two supplies.** The bench supply on H2 with J2's shunt fitted puts it against the FTDI
cable or the USB port.

**Power on first, cable last.** The FTDI cable is powered from the PC. Plug its USB end in after
the board is on. Unplug it before the board goes off.

**J1 (FAST) stays open at 8 MHz** (stages 4 to 11), except one step in stage 7. It is fitted for
14 MHz (stage 12).

## The current, part by part

At 5.00 V, the 8 MHz can. The **sheet** column is the data sheet's maximum. **(e)** is an
estimate; **(r)** is a figure recalled, not read from the sheet here ([Open issues](#open-issues)).

| Part | From stage | Likely mA | Sheet mA | From |
|---|---|---|---|---|
| D1, the power LED | 2 | 6.6 | 6.6 | (5.0 V - 1.9 V) / R8 470 R |
| U9 DS1813-15 | 2 | 0 | 0.1 (r) | |
| X1, the 8 MHz can | 4 | 10 (e) | 30 (r) | |
| U1 W65C02S | 5 | 4 (e) | 12 (r) | 1.5 mA/MHz (r) |
| U5, U6 GAL22V10D-7LP | 6 | 90 each (r) | 130 each (r) | the "L" power grade (r) |
| U4 AT28C64B, read on every cycle | 7 | 15 (e) | 40 (r) | 0.1 (r) once the ROM is off |
| U2, U3 CY7C199-15 | 8 | 15 each (e) | 80 each (r) | |
| U7 W65C22S | 8 | 2 (e) | 10 (e) | |
| U8 TL16C550CN | 8 | 10 | 20 (e) | 10 at 5 V (TI's only figure); twice it for a maximum |
| A CompactFlash card and its adapter | 11 | 20-100 (e) | | |
| R6, with J1 fitted | 7, 12 | 0.5 | 0.5 | 5 V / 10k |

| Stage | Likely | Sheet | Stop over |
|---|---|---|---|
| 2 | 7 | 7 | 20 mA |
| 4 | 17 | 37 | 60 mA |
| 5 | 21 | 49 | 80 mA |
| 6 | 200 | 310 | 350 mA |
| 7 | 215 | 350 | 400 mA |
| 8 to 10 | 245 | 500 | 550 mA |
| 11 | 265-345 | 600 | 650 mA |
| 12 (14 MHz) | 260-360 | 620 | 650 mA |

**Read these as a band, not a target.** The two GALs are most of it, and their figure is
recalled. The first reading at stage 6 replaces the guess.

## The scope, every time

- **Probes on 10X, and each channel's menu on 10X.**
  1. Set the switch on each probe to **10X**.
  2. Press **1**. Press **Probe**. Turn the knob to **10X**. Press the knob.
  3. The same for **2**, **3** and **4**.
- **The trigger level is kept per source.** Every step that sets the Source sets the Level
  straight after it.
- **H8 is the probe header.** The whole CPU bus and the strobes, with a GND pin every 8 pins and on
  both sides of PHI2. The silk names every pin. A signal with a GND pin beside it takes the ground
  spring:

  | Signal | Tip | Spring on |
  |---|---|---|
  | PHI2 | H8 pin 29 | H8 pin 28 or 30 (GND) |
  | A0 | H8 pin 2 | H8 pin 1 (GND) |
  | A15 | H8 pin 18 | H8 pin 19 (GND) |
  | D0 | H8 pin 20 | H8 pin 19 (GND) |
  | RWB | H8 pin 31 | H8 pin 30 (GND) |
  | `/SLOW` | H8 pin 37 | H8 pin 36 (GND) |
  | `/IRQ` | H8 pin 35 | H8 pin 36 (GND) |
  | A11 | U1 pin 20 (corner) | U1 pin 21 (corner, GND) |
  | XOUT | C13's pad beside Y1 | C13's other pad (GND) |

- **Levels and slow signals ground on a decoupler.** C1-C9 sit beside the chips, one each; C15 at
  U10. Find a cap's GND lead once with the meter: the lead that beeps to H2 pin 1. Clip the probe's
  ground there, on the cap nearest the probe point.

  | Cap | Chip |
  |---|---|
  | C1 | U1 CPU |
  | C2, C3 | U2, U3 RAM |
  | C4 | U4 ROM |
  | C5, C6 | U5, U6 GALs |
  | C7 | U7 VIA |
  | C8 | U8 UART |
  | C9 | X1 can |

- **Probe posts go on decoupler leads and header pins.** Any other pin of the CPU, the ROM, the
  RAMs or the UART is probed only where nothing else carries the signal.
- **The meter's black lead** goes on **H2 pin 1** (GND).

**Probe points**, the header first:

| Signal | Probe at | Also at |
|---|---|---|
| PHI2 | H8 pin 29 | J3 pin 2, U5 pin 1, U6 pin 1 |
| `/RES` | H8 pin 34 | U1 pin 40 (corner), SW1 |
| RDY | H8 pin 33 | R1 |
| SYNC | H8 pin 32 | |
| RWB | H8 pin 31 | |
| A0-A7, A8-A15 | H8 pins 2-9, 11-18 | |
| D0-D7 | H8 pins 20-27 | |
| `/SLOW`, `/IORD`, `/IOWR`, `/ROMOE` | H8 pins 37, 38, 39, 40 | |
| `/IRQ` | H8 pin 35 | |
| `/RAMLO`, `/RAMHI` | U5 pins 21, 20 | U2 pin 20, U3 pin 20 |
| `/IOBLK`, `/ROMCE` | U5 pins 23, 22 | |
| `/VIACS` | U6 pin 15 | |
| ROMOFF (PB7) | H4 pin 9 | |
| `/FAST` | U6 pin 8 | J1 pin 2 |
| SOUT (to the PC), SIN (from the PC) | H1 pins 5, 4 | |
| XOUT (Y1) | C13's pad beside Y1 | U8 pin 17 |
| VCC, GND | each chip's decoupler, C1-C9 | H2 pins 2, 1 |

## Stage 0: the bare board

**State:** a bare board from JLCPCB. Nothing soldered.

Meter on continuity (beep):

| Step | Meter between | Should |
|---|---|---|
| 1 | H2 pin 2 (VCC) and H2 pin 1 (GND) | **not beep** |
| 2 | H2 pin 1 and H8 pin 1 | beep (both GND) |
| 3 | H2 pin 2 and U1's pin 8 pad (VCC) | beep |
| 4 | H2 pin 1 and U1's pin 21 pad (GND) | beep |
| 5 | H1 pin 3 (5V from the FTDI cable) and H2 pin 2 | **not beep** (J2 is open) |

**Stop** if step 1 beeps: VCC is shorted to GND on the board. Paste back which step.

## Stage 1: everything but the chips

**State:** stage 0 passed.

Solder, in this order (low parts first):

1. The resistors: R1 3k3; R2, R5, R6, R10-R14 10k; R3, R4 4k7; R7, R8, R9 470 R.
2. The 100 nF caps: C1-C9, C14, C15.
3. C12 and C13, the 15 pF caps beside Y1.
4. Y1, the 1.8432 MHz crystal. Either way round.
5. The LEDs, the **long lead (anode) in the square pad**: D1 red (power), D2 green (user),
   D3 yellow (CF).
6. U9, the DS1813-15: its flat face to the silk's flat.
7. The DIP sockets, each notch to the silk's notch (west):

   | Socket | Size | For |
   |---|---|---|
   | U1, U7, U8 | DIP-40, 0.6" | CPU, VIA, UART |
   | U2, U3 | DIP-28, 0.6" | RAM |
   | U5, U6 | DIP-24, **0.3"** | GALs |
   | U10 | DIP-14, 0.3" | 74AHCT14 (stays empty) |

8. The ZIF-28 for U4, its lever as the silk.
9. X1's six turned-pin receptacles. Mark beside X1: `8 MHz`.
10. SW1 (reset), SW2 (NMI), SW3 (user).
11. The headers: H1 (1 x 6), H2 (1 x 4), H3, H4 (1 x 10), H5 (1 x 6), H8 (1 x 40), H12 (1 x 2),
    H6 (2 x 22, 2 mm, right angle).
12. The jumpers: J1 (2 pins), J2 and J3 (3 pins). Shunts: **J3 on 1-2** (`CAN`); **J1 and J2
    off**.
13. H7, the USB-B socket.
14. C10 (10 uF) and C11 (100 uF): + lead to the silk's +.

Meter checks, supply not connected:

| Step | Meter | Between | Should read |
|---|---|---|---|
| 1 | ohms | H2 pin 2 (VCC) and H2 pin 1 (GND) | climbs past 1 k as C10 and C11 charge |
| 2 | continuity | H2 pin 2 and U8's socket pin 40 | beep |
| 3 | continuity | H2 pin 1 and U8's socket pin 20 | beep |
| 4 | continuity | J3 pin 2 and H8 pin 29 (PHI2) | beep |
| 5 | continuity | J3 pin 1 and X1's pin-8 receptacles (OSC) | beep |

**Stop** if step 1 stays under 10 R: a short (a solder bridge at a socket's VCC or GND pin, or a
cap in backwards).

Paste back: the five readings.

## Stage 2: first power

**State:** stage 1 passed. Sockets empty. X1 empty. J2's shunt off. The FTDI cable unplugged.

**2a. The bench supply.**

1. Bench supply off. Set it to **5.00 V**, current limit **100 mA**.
2. Supply on, leads loose. Meter on DC volts: red on the + lead, black on the - lead. **Should:
   +5.00 V.** A minus sign: the leads are swapped.
3. Supply off.
4. Leads to H2: **- to pin 1 (GND)**, **+ to pin 2 (+5V)**.
5. Supply on.
6. Read the supply's ammeter. **Should: 5-10 mA** (D1, the power LED, 6.6 mA).
7. D1 (red) is lit.

**Stop** over 20 mA, or D1 dark (D1 in backwards, or the supply backwards: supply off at once).

**2b. VCC at every socket.** Meter on DC volts, black on H2 pin 1. Red on each socket's VCC and
GND pin:

| Socket | VCC pin: 5.0 V | GND pin: 0 V |
|---|---|---|
| U1 (DIP-40) | 8 | 21 |
| U2, U3 (DIP-28) | 28 | 14 |
| U4 (ZIF-28) | 28 | 14 |
| U5, U6 (DIP-24) | 24 | 12 |
| U7 (DIP-40) | 20 | 1 |
| U8 (DIP-40) | 40 | 20 |
| X1's receptacles | pin 14, the north-west corner | pin 7, the south-east corner |

**2c. The pull-ups and buttons.** Black on H2 pin 1:

| Step | Red on | Should |
|---|---|---|
| 1 | H8 pin 34 (`/RES`) | 5.0 V |
| 2 | H8 pin 34, SW1 held down | 0 V; back to 5.0 V about 150 ms after letting go |
| 3 | H8 pin 33 (RDY) | 5.0 V (R1) |
| 4 | U1's socket pin 6 (`/NMI`) | 5.0 V; SW2 held: 0 V |
| 5 | H4 pin 9 (ROMOFF) | 0 V (R2 pulls it down: the ROM is on at reset) |
| 6 | U6's socket pin 8 (`/FAST`) | 5.0 V (J1 open) |
| 7 | H3 pin 3 (PA1) | 5.0 V; SW3 held: 0 V |

**Stop** if any pin is wrong.

**2d. The two other ways in** (J2). Bench supply off, its leads off H2.

1. J2's shunt on **2-3** (`USB`).
2. A USB-B cable from a USB charger or the PC into H7.
3. Meter, red on H2 pin 2, black on H2 pin 1. **Should: 4.75 to 5.25 V.** D1 lit.
4. Unplug the USB-B cable.
5. J2's shunt on **1-2** (`FTDI`).
6. The FTDI cable on H1: its **black** wire (GND) on **pin 1, at the south end**; the silk names
   each pin. Its USB end into the PC.
7. Meter as step 3. **Should: 4.75 to 5.25 V.** D1 lit.
8. Unplug the FTDI cable's USB end, then the cable from H1.
9. **J2's shunt off.** It stays off until stage 13.

Paste back: the current, the 2d volts, and any pin that was not as the tables say.

## Stage 3: program the GALs and the ROMs

**State:** two GAL22V10D-7LPs, one or more AT28C64Bs, the XGecu T48 on the PC.

**The ROMs this schedule uses:**

| ROM | For stage | From | Checksum | Row 1FF0 |
|---|---|---|---|---|
| NOP loop | 7 | made in Xgpro's buffer (below) | `001D3E6E` | `EA EA EA EA EA EA EA 4C 00 E0 EA EA EA EA EA EA` |
| BootTest | 8 | `Boards\HopperSBCv2\BootTest.hex` | `000FF5AB` | `A3 AA B1 B8 BF C6 CD D4 DB E2 38 E0 00 E0 38 E0` |
| CfTest | 9 | `CfTest.bin`, built in the IDE (below) | `001E8D09` | `FF FF FF FF FF FF FF FF FF FF 00 00 00 E0 00 00` |
| BIOS, 8 MHz | 10, 11 | `BIOS.bin`, built in the IDE (below) | (changes with the BIOS) | bytes 1FFC, 1FFD: `00 E0` |
| BIOS, 14 MHz | 12, 13 | `BIOS.bin`, built in the IDE (below) | (changes with the BIOS) | bytes 1FFC, 1FFD: `00 E0` |

One AT28C64B in the ZIF does for all of them: burn each when its stage comes.

**Get the latest files:**

1. Open GitHub Desktop. Current branch: **main**.
2. Click **Fetch origin**. If the button then says **Pull origin**, click it.

**3a. The GALs.**

1. In Xgpro, **Select IC**. Search `GAL22V10`. Pick the one the chip's marking names (Lattice
   GAL22V10D), DIP-24.
2. **File** -> **Open** -> `Boards\HopperSBCv2\GAL\HSBC2_DEC.jed`.
3. Put a GAL in the T48 as Xgpro's picture shows. Close the lever.
4. Click **Program**. Tick **Verify**. Leave **Encrypt** unticked. Click **Program** in the
   dialog.
5. The log ends with the verify passed, no error.
6. Take the chip out. Label it **U5 DEC**.
7. As steps 2-6 with `Boards\HopperSBCv2\GAL\HSBC2_STB.jed`. Label it **U6 STB**.

**3b. Burning a ROM**, every time:

1. In Xgpro, **Select IC**. Search `AT28C64B`, DIP-28.
2. Load the ROM into the buffer (each ROM below says how).
3. Read the checksum Xgpro shows. It must be the table's. Anything else: **stop**, burn nothing.
4. Scroll the buffer to row **1FF0**. It must read as the table says.
5. The chip in the T48. Close the lever.
6. Click **Program**. Tick **Verify**. Click **Program** in the dialog.
7. The log ends with the verify passed, no error.
8. Take the chip out. Label it with the ROM's name.

**The NOP loop** (no file: it is made in the buffer). Every byte `EA` (NOP), and a jump back to
`E000` just under the vectors, so the CPU loops through the ROM and never leaves it.

1. Fill the buffer from **0000** to **1FFF** with:

   ```
   EA
   ```

   (Xgpro's buffer Fill: right-click in the buffer, or the Edit menu.)
2. Click byte **1FF7** and type three bytes:

   ```
   4C 00 E0
   ```

3. Checksum:

   ```
   001D3E6E
   ```

   Row 1FF0:

   ```
   EA EA EA EA EA EA EA 4C 00 E0 EA EA EA EA EA EA
   ```

**BootTest:** **File** -> **Open** -> `Boards\HopperSBCv2\BootTest.hex`. Accept the Intel HEX
dialog. Checksum:

```
000FF5AB
```

Row 1FF0:

```
A3 AA B1 B8 BF C6 CD D4 DB E2 38 E0 00 E0 38 E0
```

**CfTest**, built in the Hopper 6502 IDE:

1. In the IDE, **Debug** -> **Board** -> **Hopper 6502 SBC v2**.
2. **Build** -> tick **Save .bin on Build**.
3. **File** -> **Open** -> `tests\TestData\BoardV2\CfTest.asm`. Press **F7**.
4. `CfTest.bin` appears beside it (8,192 bytes). GitHub Desktop lists it as a new file: never
   commit it (discard it when done).
5. In Xgpro, **File** -> **Open** -> `CfTest.bin`. Accept the dialog (start address 0).
   Checksum:

   ```
   001E8D09
   ```

   Row 1FF0:

   ```
   FF FF FF FF FF FF FF FF FF FF 00 00 00 E0 00 00
   ```

**The BIOS**, built in the IDE:

1. **Debug** -> **Board** -> **Hopper 6502 SBC v2**.
2. **Debug** -> **Clock (v2)** -> **8 MHz** (stage 12: **14 MHz**).
3. **Build** -> tick **Save .bin on Build**.
4. **File** -> **Open** -> `BIOS\BIOS.asm`. Press **F7**.
5. `BIOS.bin` appears beside it (8,192 bytes). Never commit it.
6. In Xgpro, **File** -> **Open** -> `BIOS.bin`. Accept the dialog (start address 0).
7. The checksum changes whenever the BIOS does: no figure to compare. Bytes **1FFC** and **1FFD**
   read:

   ```
   00 E0
   ```

8. Label it **BIOS 8 MHz** (or **BIOS 14 MHz**).

Paste back: "both GALs verified", or the log's error.

## Stage 4: the clock and reset

**State:** stage 2 passed. Supply off. J3 on 1-2, J1 and J2 off. The 8 MHz can.

Earth yourself (the bench's earth or the strap) before each chip.

1. The 8 MHz can in X1, pin 1 at the south-west corner (half-size: the four receptacles at the
   pin-1 end; full-size: the four corners).
2. Supply limit **100 mA**. Supply on.

**4a. Current.**

| Should | Why |
|---|---|
| 10-40 mA | D1 6.6; the can, 10 (e), 30 max (r) |

**Stop** over 60 mA. Paste back the figure.

**4b. PHI2.**

| Channel | Probe tip | Spring on |
|---|---|---|
| CH1 | H8 pin 29 (PHI2) | H8 pin 28 |

1. Press **Setup** (trigger). Press **Source**. Pick **CH1**.
2. Turn the trigger **Level** knob to **1.50 V**.
3. Press **Slope**. Pick **Rising**.
4. Press **Auto**.
5. Turn the **Horizontal** knob to **50 ns/div**.
6. Press **Measure**. Press **Type**. Turn the knob to **Freq**. Press the knob.
7. The same for **+Width** and **-Width**.
8. Read each twice, a few seconds apart: take the settled reading.

| Read | Pass |
|---|---|
| Freq | 8.000 MHz, +/-0.1 % (7.992 to 8.008) |
| +Width | 62 ns or more (the W65C02S's tPWH at 8 MHz (r)) |
| -Width | 62 ns or more (tPWL (r)) |
| The trace | a clean square wave, 0 to about 5 V |

**4c. `/RES` from power-on: the DS1813's hold.**

| Channel | Probe at | Ground |
|---|---|---|
| CH1 | H8 pin 34 (`/RES`) | clip on C1's GND lead |
| CH2 | C1's VCC lead | clip on C1's GND lead |

1. Supply off.
2. Press **Setup**. Press **Source**. Pick **CH1**.
3. Turn the trigger **Level** knob to **2.50 V**.
4. Press **Slope**. Pick **Rising**.
5. Press **Normal**.
6. Turn the **Horizontal** knob to **50 ms/div**.
7. Turn the **Horizontal Position** knob so the trigger mark sits near the right-hand edge.
8. Supply on. The scope triggers.
9. Read the time from CH2 reaching 4.75 V to CH1 rising (count the divisions, or X cursors).

| Read | Pass |
|---|---|
| VCC at 4.75 V to `/RES` rising | **150 ms or more** (the DS1813's hold (r)) |
| `/RES` while VCC rises | low, then rises once |

**4d. `/RES` from SW1.** CH1 as 4c. Trigger as 4c (CH1, Level 2.50 V, Rising, Normal), 50 ms/div.

1. Hold SW1 down. CH1: `/RES` **low**.
2. Let go. `/RES` rises about 150 ms later, and stays high.

Paste back:

```
4a mA | 4b Freq, +Width, -Width | 4c hold ms | 4d ok?
```

## Stage 5: the CPU, free-running

The CPU runs with no ROM, RAM or GAL: a jig on H8 holds the data bus at `EA` (NOP), so every read
is a NOP and the address bus counts through all 64K. Each NOP is two cycles (the opcode, then a
read of the next address), so with no wait state:

| Signal | Its period | At 8 MHz |
|---|---|---|
| SYNC (high on each opcode fetch) | 2 cycles | 4.000 MHz, 50 % |
| A0 | 4 cycles | 2.000 MHz, 50 % |
| A11 | 8,192 cycles | 976.6 Hz, 50 % |
| A15 | 131,072 cycles | 61.04 Hz, 50 % |

**The NOP jig** (`EA` = D7-D0 `1110 1010`): eight 4k7 resistors on a breadboard, joined to H8 with
female-to-male jumper wires.

| H8 pin | Line | 4k7 to |
|---|---|---|
| 20 | D0 | GND |
| 21 | D1 | VCC |
| 22 | D2 | GND |
| 23 | D3 | VCC |
| 24 | D4 | GND |
| 25 | D5 | VCC |
| 26 | D6 | VCC |
| 27 | D7 | VCC |

The breadboard's rails: **VCC from H3 pin 10**, **GND from H3 pin 1** (one jumper wire each).

**State:** stage 4 passed. Supply off. Only the can fitted.

1. Earth yourself. U1, the W65C02S, pin 1 to the notch (west).
2. The jig on H8 pins 20-27, its rails on H3 pins 10 and 1.
3. Supply limit **100 mA**. Supply on.

**5a. Current.**

| Should | Why |
|---|---|
| 15-50 mA | stage 4, plus the CPU: 4 (e), 12 max (r) |

**Stop** over 80 mA: supply off; the CPU in backwards, or the jig on the wrong pins.

**5b. Levels.** Meter, black on H2 pin 1:

| Red on | Should |
|---|---|
| H8 pin 31 (RWB) | 5.0 V: reads only |
| H8 pin 33 (RDY) | 5.0 V |
| H8 pin 34 (`/RES`) | 5.0 V |

**5c. A15 on the meter.** Meter on frequency, red on H8 pin 18 (A15). Then duty cycle.

| Read | Pass |
|---|---|
| Frequency | 61.04 Hz (60.97 to 61.10) |
| Duty | 50 % |

**5d. The bus on the scope.**

| Channel | Probe at | Spring or ground |
|---|---|---|
| CH1 | H8 pin 29 (PHI2) | spring on H8 pin 28 |
| CH2 | H8 pin 32 (SYNC) | clip on C1's GND lead |
| CH3 | H8 pin 2 (A0) | spring on H8 pin 1 |
| CH4 | U1 pin 20 (A11, corner) | spring on U1 pin 21 (GND) |

1. Press **Setup**. Press **Source**. Pick **CH2**.
2. Turn the trigger **Level** knob to **1.50 V**.
3. Press **Slope**. Pick **Rising**. Press **Auto**.
4. Turn the **Horizontal** knob to **100 ns/div**.
5. Press **Measure**: **Freq** on CH2, **Freq** on CH3.
6. CH4 changes too slowly at 100 ns/div: turn the **Horizontal** knob to **500 us/div** and
   measure **Freq** on CH4.

| Read | Pass |
|---|---|
| CH2 SYNC | 4.000 MHz: high one PHI2 cycle in two |
| CH3 A0 | 2.000 MHz |
| CH4 A11 | 976.6 Hz |

Supply off. Leave the jig on.

Paste back:

```
5a mA | 5b RWB, RDY, /RES | 5c A15 Hz, duty | 5d SYNC, A0, A11
```

## Stage 6: the decode, the GALs

The jig still holds the data bus at `EA`, so the CPU sweeps all 64K, and the GALs now decode each
address and count the wait states: the ROM's 8K and the I/O block (`0x00E0`-`0x00FF`) run slow,
the rest at full speed. With J1 open, at 8 MHz:

| Stretch | Time | What shows |
|---|---|---|
| A15 high (`0x8000`-`0xFFFF`) | 12.29 ms | |
| its first part, `0x8000`-`0xDFFF` | 6.14 ms | `/RAMHI` low |
| its last part, `0xE000`-`0xFFFF` | 6.14 ms | `/SLOW` and `/ROMOE` low, RDY pulsing |
| A15 low (`0x0000`-`0x7FFF`) | 8.22 ms | `/RAMLO` low |
| the I/O block, 55.9 us after A15 falls | 31.9 us | `/SLOW` low; `/IORD` pulses (reads only); `/RAMLO` high |

So A15: **48.77 Hz**, high **59.9 %** of the time. `/IOWR` never moves: a NOP never writes.

**State:** stage 5 passed. Supply off. The jig on. J1 open.

1. Earth yourself. **U5 DEC** in U5, **U6 STB** in U6, pin 1 to the notch.
2. Supply limit **500 mA**. Supply on.

**6a. Current.**

1. Read the ammeter.
2. After 10 seconds, read it again. Touch each chip briefly with a finger.

| Read | Should |
|---|---|
| Current | **120-310 mA**; likely about 200 (the GALs, 90 each (r)) |
| After 10 s | within 10 mA of the first |
| Each chip | warm at most |

**Stop at once** over **350 mA**, a current still climbing, or a chip too hot to keep a finger
on: that GAL is in backwards or in the other's socket.

**6b. A15 on the meter.** Red on H8 pin 18.

| Read | Pass |
|---|---|
| Frequency | 48.77 Hz (48.72 to 48.82) |
| Duty | 59.9 % |

**6c. The decode on the scope.**

| Channel | Probe at | Spring or ground |
|---|---|---|
| CH1 | H8 pin 18 (A15) | spring on H8 pin 19 |
| CH2 | U5 pin 20 (`/RAMHI`) | clip on C5's GND lead |
| CH3 | H8 pin 37 (`/SLOW`) | spring on H8 pin 36 |
| CH4 | H8 pin 40 (`/ROMOE`) | clip on C6's GND lead |

1. Press **Setup**. Press **Source**. Pick **CH1**.
2. Turn the trigger **Level** knob to **1.50 V**.
3. Press **Slope**. Pick **Rising**. Press **Normal**.
4. Turn the **Horizontal** knob to **2 ms/div**. **Horizontal Position**: the trigger mark one
   division in from the left.

| Read | Pass |
|---|---|
| CH1 A15 | high 12.29 ms, low 8.22 ms |
| CH2 `/RAMHI` | low for the first 6.14 ms of A15 high, high everywhere else |
| CH3 `/SLOW` | low for the last 6.14 ms of A15 high; a blip just after A15 falls |
| CH4 `/ROMOE` | pulses low through the same 6.14 ms as CH3, high everywhere else |

**6d. The I/O block.**

| Channel | Probe at | Spring or ground |
|---|---|---|
| CH1 | H8 pin 18 (A15) | spring on H8 pin 19 |
| CH2 | H8 pin 38 (`/IORD`) | clip on C6's GND lead |
| CH3 | H8 pin 37 (`/SLOW`) | spring on H8 pin 36 |
| CH4 | U6 pin 15 (`/VIACS`) | clip on C6's GND lead |

1. Trigger: **Source** **CH1**, **Level** **1.50 V**, **Slope** **Falling**, **Normal**.
2. **Horizontal** **10 us/div**. **Horizontal Position**: the trigger mark one division in from
   the left.

| Read | Pass |
|---|---|
| CH3 `/SLOW` | low from 55.9 us after the trigger, for 31.9 us |
| CH2 `/IORD` | pulses low in the first half of that window (`0x00E0`-`0x00EF`: CF, then UART) |
| CH4 `/VIACS` | pulses low in the last half (`0x00F0`-`0x00FF`) |
| H8 pin 39 (`/IOWR`), on the meter | 5.0 V, steady |

Supply off.

Paste back:

```
6a mA, after 10 s | 6b A15 Hz, duty | 6c ok? (or which channel differs) | 6d ok?
```

## Stage 7: the ROM

**No ROM in the repository runs without RAM**, so this stage uses the NOP loop made in Xgpro
(stage 3): `EA` everywhere, `JMP E000` at `FFF7`. The reset vector is `EAEA`; the CPU runs NOPs to
`FFF6`, jumps to `E000`, and loops through the ROM for ever. Every cycle is a ROM read, so every
cycle waits:

| J1 | Waits a cycle | One loop (16,369 bus cycles) | A12 |
|---|---|---|---|
| open | 2 | 49,107 PHI2 cycles | **162.91 Hz** |
| fitted | 3 | 65,476 PHI2 cycles | **122.18 Hz** |

A proposed `NopLoop` ROM for the repository is in [Open issues](#open-issues).

**State:** stage 6 passed. Supply off. The NOP loop burnt (stage 3).

1. **Take the jig off H8.** The ROM drives the data bus now.
2. Earth yourself. The **NOP LOOP** AT28C64B in the ZIF, notch west. Close the lever.
3. Supply on (500 mA limit).

**7a. Current.**

| Should | Why |
|---|---|
| 130-350 mA | stage 6, plus the ROM read on every cycle: 15 (e), 40 max (r) |

**Stop** over 400 mA.

**7b. Levels.** Meter, black on H2 pin 1:

| Red on | Should |
|---|---|
| H8 pins 16, 17, 18 (A13, A14, A15) | 5.0 V each: the CPU never leaves `0xE000`-`0xFFFF` |
| H8 pin 37 (`/SLOW`) | about 0 V |
| H8 pin 31 (RWB) | 5.0 V |

**7c. A12 on the meter.** Red on H8 pin 15 (A12).

| Read | Pass |
|---|---|
| Frequency | **162.91 Hz** (162.75 to 163.07) |
| Duty | 50 % |

**7d. The waits on the scope.**

| Channel | Probe at | Spring or ground |
|---|---|---|
| CH1 | H8 pin 29 (PHI2) | spring on H8 pin 28 |
| CH2 | H8 pin 33 (RDY) | clip on C6's GND lead |
| CH3 | H8 pin 40 (`/ROMOE`) | clip on C4's GND lead |
| CH4 | H8 pin 32 (SYNC) | clip on C1's GND lead |

1. Trigger: **Source** **CH2**, **Level** **1.50 V**, **Slope** **Rising**, **Auto**.
2. **Horizontal** **100 ns/div**.
3. **Measure**: **Freq** on CH2.

| Read | Pass |
|---|---|
| CH2 RDY | 2.667 MHz: high one PHI2 cycle in three |
| CH4 SYNC | high one bus cycle in two |

**7e. J1 changes the count.**

1. Supply off. Fit J1's shunt. Supply on.
2. The meter on H8 pin 15 (A12): **122.18 Hz** (122.06 to 122.30).
3. The scope as 7d: CH2 RDY **2.000 MHz** (high one PHI2 cycle in four).
4. Supply off. **J1's shunt off.**

Paste back:

```
7a mA | 7b A13-A15, /SLOW, RWB | 7c A12 Hz, duty | 7d RDY MHz | 7e A12 Hz, RDY MHz with J1
```

## Stage 8: the RAM, the VIA and the UART

BootTest is the ROM TTLSim booted the capture with. It copies `0xE000`-`0xFFFF` onto the RAM
under it (ROM reads, RAM writes), sets VIA PB7 to switch the ROM off, carries on from the RAM copy,
checks the copy is write-protected, writes and reads the UART's scratch register and the VIA's
DDRB, and stops (STP). It prints nothing: the bench sees its length.

| J1 | Reset to STP |
|---|---|
| open | **35.91 ms** (287,290 cycles) |
| fitted | 47.19 ms (377,553 cycles) |

**State:** stage 7 passed. Supply off. J1 open. BootTest burnt (stage 3).

1. Earth yourself. Fit, each notch west: U2 and U3 (CY7C199), U7 (W65C22S), U8 (TL16C550CN).
2. The **BOOTTEST** AT28C64B in the ZIF.
3. Supply limit **750 mA**. Supply on.

**8a. Current**, after a few seconds (the CPU has stopped):

| Read | Should |
|---|---|
| Current | **150-500 mA**; likely about 245 |
| Each chip | warm at most |

**Stop** over 550 mA, or a hot chip.

**8b. ROMOFF.** Meter, red on H4 pin 9 (ROMOFF, PB7): **5.0 V**. The program switched the ROM off.
Press SW1: it reads 0 V for the 150 ms of the reset, then 5.0 V again.

**8c. Reset to STP.**

| Channel | Probe at | Spring or ground |
|---|---|---|
| CH1 | H8 pin 34 (`/RES`) | clip on C1's GND lead |
| CH2 | H8 pin 32 (SYNC) | clip on C1's GND lead |
| CH3 | H8 pin 40 (`/ROMOE`) | clip on C4's GND lead |
| CH4 | H4 pin 9 (ROMOFF) | clip on C7's GND lead |

1. Trigger: **Source** **CH1**, **Level** **2.50 V**, **Slope** **Rising**, **Normal**.
2. **Horizontal** **5 ms/div**. **Horizontal Position**: the trigger mark one division in from the
   left.
3. Press **Single**.
4. Press and release SW1. The scope triggers as `/RES` rises, 150 ms after the release.
5. **Cursors**, **Type** **X**: X1 on CH1's rise, X2 on CH2's last edge. Read **dX**.

| Read | Pass |
|---|---|
| dX, `/RES` rising to SYNC's last edge | **35.91 ms**, +/-0.1 % (35.87 to 35.95) |
| CH3 `/ROMOE` | pulses until CH4 rises, then high |
| CH4 ROMOFF | rises at the same time as SYNC stops (within 6 us) |
| CH2 SYNC after it | still |

Supply off.

Paste back:

```
8a mA | 8b ROMOFF V | 8c dX ms, CH3 and CH4 ok? | a screenshot of the scope at step 5
```

## Stage 9: serial, CfTest

CfTest does what the BIOS does first, without the BIOS, and reports each step over the serial
port: it copies the ROM to RAM and switches the ROM off, checks the copy is write-protected, sets
up the UART (115,200 baud, 8N1, automatic RTS/CTS), and looks for a CompactFlash card. With no card
it stops there.

**State:** stage 8 passed. Supply off. CfTest burnt (stage 3). No card on H6. J2 off.

**The Reggie Terminal, set up once:**

1. Plug the FTDI cable's USB end into the PC (its 6-pin end loose).
2. Open the Reggie Terminal. Click **Refresh** in the port bar.
3. Pick the cable's port. Click **Connect**. The line is 115,200 baud, 8N1, RTS/CTS: the
   terminal's own, nothing to set.
4. Unplug the cable's USB end.

**First words:**

1. The **CFTEST** AT28C64B in the ZIF.
2. Supply on (750 mA limit).
3. The FTDI cable on H1, **black at pin 1** (south end).
4. Its USB end into the PC. In the Reggie Terminal, **Connect**.
5. Press SW1. The screen should show:

   ```
   Hopper 6502 SBC v2
   ROM copied to RAM, ROM off
   No card
   ```

6. Press SW1 again: the same three lines.
7. Unplug the cable's USB end. Supply off.

| Line | Means |
|---|---|
| `Hopper 6502 SBC v2` | the UART sends; Y1 runs at 1.8432 MHz |
| `ROM copied to RAM, ROM off` | the copy, PB7, and the write protection |
| `RAM copy NOT write-protected` (in its place) | GAL 1's `/MWR` term: see the table at the end |
| `No card` | right: no card yet |

Paste back: the Reggie Terminal's screen.

## Stage 10: the BIOS at 8 MHz

**State:** stage 9 passed. Supply off. The BIOS (8 MHz build) burnt (stage 3). No card.

1. The **BIOS 8 MHz** AT28C64B in the ZIF.
2. Supply on (750 mA limit).
3. Cable on H1, black at pin 1. USB end in. **Connect**.
4. Press SW1. The screen clears and shows:

   ```
   SYSTEM READY
   MEMORY 54526 BYTES FREE
   DISK NOT FOUND
   >
   ```

5. Type (each key echoes):

   ```
   MEM
   ```

   and Enter. The screen shows:

   ```
   MEMORY 54526 BYTES FREE
   DISK NOT FOUND
   >
   ```

6. Read the ammeter.
7. Unplug the cable's USB end. Supply off.

| Read | Should |
|---|---|
| Current | **150-500 mA**; likely about 245 |

Paste back: the screen from step 4 to step 5, and the current.

## Stage 11: the CompactFlash card

**State:** stage 10 passed. Supply off. A CompactFlash card whose contents can be lost, in its
CF-to-IDE-44 adapter.

1. The adapter on H6, pin 1 to pin 1 (the adapter's pin-1 mark to the silk's).
2. Supply on (750 mA limit). Cable in, **Connect**.
3. Press SW1. The screen shows:

   ```
   SYSTEM READY
   MEMORY 54526 BYTES FREE
   DISK NOT FORMATTED
   >
   ```

   D3 (yellow) flickers while the BIOS reads the card.
4. Type:

   ```
   FORMAT
   ```

   Enter. The screen asks:

   ```
   FORMAT DISK (Y/N)?
   ```

   Type `Y`. Under a second later: `>`.
5. Type:

   ```
   DIR
   ```

   Enter. A card of 32 MB or more shows:

   ```
   33414144 BYTES FREE
   >
   ```

   (A smaller card shows less. The BIOS uses the first 32 MB of a bigger one.)
6. Press SW1. The banner now ends:

   ```
   DISK 33414144 BYTES FREE
   ```

   in place of `DISK NOT FORMATTED`.
7. Read the ammeter.
8. Unplug the cable's USB end. Supply off.

| Read | Should |
|---|---|
| Current | **170-600 mA**; likely about 265-345 |

**Stop** over 650 mA.

Paste back: the screen from step 3 to step 6, and the current.

## Stage 12: 14 MHz

**State:** stage 11 passed. Supply off. The 14 MHz can. The BIOS (14 MHz build) burnt (stage 3).

1. Earth yourself. The 8 MHz can out of X1. The 14 MHz can in. Mark beside X1: `14 MHz`.
2. **Fit J1's shunt** (FAST).
3. The **BIOS 14 MHz** AT28C64B in the ZIF.
4. Supply on (750 mA limit).

**12a. PHI2** at H8 pin 29, spring on H8 pin 28. The trigger as 4b. **Horizontal** **20 ns/div**.

| Read | Pass |
|---|---|
| Freq | 14.000 MHz, +/-0.1 % (13.986 to 14.014) |
| +Width | **35 ns or more** (the W65C02S's tPWH at 14 MHz) |
| -Width | **35 ns or more** (tPWL) |

Under 35 ns: the can's duty is too lopsided for 14 MHz (a 50 % can gives 35.7 ns). Stop, and
paste it.

**12b. The BIOS at 14 MHz.** Cable in, **Connect**, SW1:

```
SYSTEM READY
MEMORY 54526 BYTES FREE
DISK 33414144 BYTES FREE
>
```

Then:

```
DIR
```

```
33414144 BYTES FREE
>
```

Then type `MEM` and Enter: the two lines of the banner again. Every key echoes once.

12c. Read the ammeter.

| Read | Should |
|---|---|
| Current | **170-620 mA**; likely about 260-360 |

Paste back:

```
12a Freq, +Width, -Width | 12b screens ok? | 12c mA
```

## Stage 13: the board on its own power

**State:** stage 12 passed. Supply off. The board as stage 12 left it.

1. Bench supply leads off H2.
2. J2's shunt on **2-3** (`USB`). A USB-B cable from a USB charger or the PC into H7.
3. The FTDI cable on H1, its USB end in, **Connect**. SW1: the banner of 12b.
4. Unplug the USB-B cable. The board goes off.
5. J2's shunt on **1-2** (`FTDI`). Unplug and replug the FTDI cable's USB end, **Connect**. SW1:
   the banner of 12b. The board now runs from the FTDI cable alone, as the v1 board does.

Paste back: "USB-B ok, FTDI ok", or the first screen that differs.

All passing: the v2 is built.

## When a reading is wrong

| Stage | Reading | First suspects |
|---|---|---|
| 0, 1 | VCC to GND beeps or stays under 10 R | a solder bridge at a socket's VCC or GND pin; C10 or C11 in backwards |
| 0 | H1 pin 3 beeps to VCC | J2's shunt fitted, or a bridge at J2 |
| 2 | current over 20 mA, sockets empty | U9 in backwards; a solder bridge |
| 2 | D1 dark | D1 in backwards (long lead to the square pad); the supply's leads swapped |
| 2 | `/RES` not 5 V | U9 in backwards or not soldered; SW1 shorted |
| 2 | ROMOFF not 0 V | R2 not soldered |
| 3 | a checksum differs | GitHub Desktop on another branch, or not pulled; the wrong file opened; the NOP loop's three bytes at the wrong address |
| 3 | verify fails | the chip not seated in the T48; the wrong IC chosen |
| 4 | no PHI2 | the can in the wrong four receptacles, or turned round; J3's shunt not on 1-2 |
| 4 | PHI2 at the wrong frequency | the other can fitted: read its marking |
| 4 | widths short, edges round | the probe on 1X, or its menu on 1X; the long ground lead in place of the spring |
| 4 | the scope never triggers | the Level is another channel's: set it again after the Source |
| 5 | A15 still, SYNC still | `/RES` low (stage 4); RDY low (R1); the jig on the wrong pins: read D0-D7 on the meter, H8 pins 20-27 should be 0, 5, 0, 5, 0, 5, 5, 5 V |
| 5 | SYNC runs, A15 at another frequency | a jig line wrong: the CPU runs another instruction (D0-D7 as above) |
| 6 | A15 at 61.04 Hz, `/SLOW` high | U6 (STB) not fitted, or not programmed |
| 6 | `/RAMHI` or `/SLOW` in the wrong place | U5 and U6 swapped (labels); a GAL not verified |
| 6 | current climbing, a GAL hot | that GAL in backwards |
| 7 | A13-A15 not steady 5 V | the NOP loop not burnt as stage 3 (its checksum); the jig still on H8 |
| 7 | A12 at 162.91 Hz with J1 fitted | J1's shunt not seated; U6 pin 8 should read 0 V with it on |
| 8 | ROMOFF stays 0 V | U7 (VIA) in backwards, or its socket; `/VIACS` (U6 pin 15) |
| 8 | SYNC never stops | U2 (it holds zero page and the stack) or U3 (the copy); `/MWR` at U5 pin 19 |
| 8 | dX off by a few cycles' worth | J1 fitted (47.19 ms); cursors misplaced |
| 9 | nothing on the screen | the cable: black at pin 1? USB in after the board? port connected? the terminal on RTS/CTS (the UART only sends while the cable's RTS# holds its `/CTS` low)? Press SW1 again. Then XOUT at C13: 1.843 MHz |
| 9 | garbled | the terminal not at 115,200; Y1 not 1.8432 MHz |
| 9 | `RAM copy NOT write-protected` | U5 (DEC) not as burnt; ROMOFF at H4 pin 9 |
| 10 | CfTest works, the BIOS shows nothing | the BIOS built for v1 (**Debug** -> **Board** must be v2); the wrong chip in the ZIF |
| 10 | banner, no echo | the cable's TXD (H1 pin 4, SIN); SIN should idle at 5 V |
| 11 | `DISK NOT FOUND` with the card on | the adapter turned round on H6; the card not pushed home |
| 11 | `DISK ERROR` | a card that does not do 8-bit True IDE; try another card |
| 12 | the BIOS fails at 14 MHz only | J1 not fitted; the BIOS built at 8 MHz (its 1 ms tick is wrong, nothing else); PHI2's widths (12a) |
| 13 | the board resets or runs at random on USB | a weak port: read H2 pin 2 (4.75 V or more), use a charger |

## Open issues

1. **The current figures marked (r) are recalled.** The GAL22V10D-7LP's, the CY7C199-15's and the
   W65C02S's supply currents were not read from their sheets here. Closes when stages 6 and 8 are
   measured and the table carries the measured figures.
2. **No test ROM for the ROM stage in the repository.** Stage 7 makes its NOP loop by hand in
   Xgpro, guarded by its checksum. Proposed: `Boards/HopperSBCv2/NopLoop.hex` (the same 8K), and an
   emulator test that pins its loop at 49,107 cycles (J1 open) and 65,476 (J1 fitted). Closes when
   it is in the repository and stage 7 opens it as a file.
3. **The user LED (D2, PA0), the user button (SW3, PA1) and the I2C header (H2) are not tested**:
   no applet in the repository drives PA0 or reads PA1. Proposed: a small applet that lights D2
   while SW3 is held and lists the I2C addresses that answer. Closes when it exists and a stage
   runs it.
4. **The external clock (U10, J3 on 2-3, H12) is not tested**: it needs a Teensy clock sketch on
   the Teensy 5 V adapter. Closes when that bench exists and a stage runs it.
5. **The DS1813's 150 ms hold** (stage 4) is the commonly quoted figure ([HopperSBCv2.md open
   issue 1](HopperSBCv2.md#open-issues)). Closes with that issue.

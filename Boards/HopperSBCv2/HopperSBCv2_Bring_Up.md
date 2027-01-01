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
| 4 | the 8 MHz can, the CPU, both GALs, the VIA; **Blink** ROM; no RAM | D2 blinks; faster with SW3 held | 500 mA |
| 5 | both RAMs; **BlinkStack** ROM | 4 slow blinks, a pause, then fast blinking | 750 mA |
| 6 | the UART, the FTDI cable; **Echo** ROM | the banner, and each key echoed | 750 mA |
| 7 | the BIOS (8 MHz build) | `system ready 1.16`, `mem` | 750 mA |
| 8 | a CompactFlash card | `format`, `mem`; then [fill the card](#fill-the-card) | 750 mA |
| 9 | BENCH on the card | the user LED and button; the I2C header | 750 mA |
| 10 | the 14.7456 MHz can, J1 fitted, the BIOS (14 MHz build) | PHI2 widths; the BIOS | 750 mA |
| 11 | the bench supply off | the board on USB-B, then on the FTDI cable | (the port) |

Stages 4 to 6 each pass on something seen: the LED, then the terminal. No scope until stage 10,
unless a stage fails ([If D2 does not blink](#if-d2-does-not-blink)).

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
every chip's pin 1 (all notches face **west**). Start with the **8 MHz** can. The 14.7456 MHz can waits
for stage 10. Mark the fitted can's frequency beside X1 with a fine marker.

**The bench supply goes on H2** (the I2C header, west edge, south end): **pin 1 GND, pin 2 +5V**,
as the silk names them. J2's shunt is **off** for every bench stage: the FTDI cable and the USB-B
socket then feed nothing. The bench supply's limit is the fuse.

**The board has no reverse-polarity diode.** A supply on H2 the wrong way round reaches every
chip. Stage 2 checks the leads with the meter before they touch the board.

**Never two supplies.** The bench supply on H2 with J2's shunt fitted puts it against the FTDI
cable or the USB port.

**Power on first, cable last.** The FTDI cable is powered from the PC. Plug its USB end in after
the board is on. Unplug it before the board goes off.

**J1 (FAST) stays open at 8 MHz** (stages 4 to 9). It is fitted for 14.7456 MHz (stage 10).

## The current, part by part

At 5.00 V, the 8 MHz can. The **sheet** column is the data sheet's maximum. **(e)** is an
estimate; **(r)** is a figure recalled, not read from the sheet here ([Open issues](#open-issues)).

| Part | From stage | Likely mA | Sheet mA | From |
|---|---|---|---|---|
| D1, the power LED | 2 | 6.6 | 6.6 | (5.0 V - 1.9 V) / R8 470 R |
| U9 DS1813-15 | 2 | 0 | 0.1 (r) | |
| X1, the 8 MHz can | 4 | 10 (e) | 30 (r) | |
| U1 W65C02S | 4 | 4 (e) | 12 (r) | 1.5 mA/MHz (r) |
| U5, U6 GAL22V10D-7LP | 4 | 90 each (r) | 130 each (r) | the "L" power grade (r) |
| U4 AT28C64B, read on every cycle | 4 | 15 (e) | 40 (r) | 0.1 (r) once the ROM is off |
| U2, U3 CY7C199-15 | 5 | 15 each (e) | 80 each (r) | |
| U7 W65C22S | 4 | 2 (e) | 10 (e) | |
| U8 TL16C550CN | 6 | 10 | 20 (e) | 10 at 5 V (TI's only figure); twice it for a maximum |
| A CompactFlash card and its adapter | 8 | 20-100 (e) | | |
| D2, the user LED, lit | 4 | 6.6 | 6.6 | as D1 |
| R6, with J1 fitted | 10 | 0.5 | 0.5 | 5 V / 10k |

| Stage | Likely | Sheet | Stop over |
|---|---|---|---|
| 2 | 7 | 7 | 20 mA |
| 4 | 220 | 360 | 400 mA |
| 5 to 7 | 250-260 | 500 | 550 mA |
| 8, 9 | 270-350 | 600 | 650 mA |
| 10 (14.7456 MHz) | 260-360 | 620 | 650 mA |

**Read these as a band, not a target.** The two GALs are most of it, and their figure is
recalled. The first reading at stage 4 replaces the guess.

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
   | U2, U3 | DIP-28, 0.3" | RAM |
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
14. C11 (100 uF): + lead to the silk's +. C10's pads stay empty.

Meter checks, supply not connected:

| Step | Meter | Between | Should read |
|---|---|---|---|
| 1 | ohms | H2 pin 2 (VCC) and H2 pin 1 (GND) | climbs past 1 k as C11 charges |
| 2 | continuity | H2 pin 2 and U8's socket pin 40 | beep |
| 3 | continuity | H2 pin 1 and U8's socket pin 20 | beep |
| 4 | continuity | J3 pin 2 and H8 pin 29 (PHI2) | beep |
| 5 | continuity | J3 pin 1 and X1's pin-8 receptacles | beep |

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
9. **J2's shunt off.** It stays off until stage 11.

Paste back: the current, the 2d volts, and any pin that was not as the tables say.

## Stage 3: program the GALs and the ROMs

**State:** two GAL22V10D-7LPs, one or more AT28C64Bs, the XGecu T48 on the PC.

**The ROMs this schedule uses:**

| ROM | For stage | File | Checksum |
|---|---|---|---|
| Blink | 4 | `Boards\HopperSBCv2\BringUp\Blink.hex` | `001FCB2E` |
| BlinkStack | 5 | `Boards\HopperSBCv2\BringUp\BlinkStack.hex` | `001F9114` |
| Echo | 6 | `Boards\HopperSBCv2\BringUp\Echo.hex` | `001FA106` |
| BIOS, 8 MHz | 7-9 | `BIOS.bin`, built in the IDE (below) | (changes with the BIOS) |
| BIOS, 14 MHz | 10, 11 | `BIOS.bin`, built in the IDE (below) | (changes with the BIOS) |

The three bring-up ROMs are ready-made Intel HEX files, all 8K: no IDE needed until stage 7.
Each has the reset vector `00 E0` at **1FFC** and **1FFD**. Their row **1FF0** reads:

```
FF FF FF FF FF FF FF FF FF FF 00 00 00 E0 00 00
```

One AT28C64B in the ZIF does for all of them: burn each when its stage comes. Two or three chips
save swapping back and forth.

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
7. As steps 2-6 with `Boards\HopperSBCv2\GAL\HSBC2_STB_CF4.jed`. Label it **U6 STB CF4**.
8. As steps 2-6 with `Boards\HopperSBCv2\GAL\HSBC2_STB_CF7.jed` on a second GAL. Label it
   **U6 STB CF7**: the same but slower on the card, for a card too slow for CF4 (stage 8).
   U6 is CF4 unless a stage says otherwise.

**3b. Burning a ROM**, every time:

1. In Xgpro, **Select IC**. Search `AT28C64B`, DIP-28.
2. Load the ROM into the buffer (each ROM below says how).
3. Read the checksum Xgpro shows. It must be the table's. Anything else: **stop**, burn nothing.
4. Scroll the buffer to row **1FF0**. It must read as above.
5. The chip in the T48. Close the lever.
6. Click **Program**. Tick **Verify**. Click **Program** in the dialog.
7. The log ends with the verify passed, no error.
8. Take the chip out. Label it with the ROM's name.

**The bring-up ROMs:**

1. In Xgpro, **File** -> **Open** -> `Boards\HopperSBCv2\BringUp\Blink.hex`. Accept the Intel
   HEX dialog.
2. Checksum:

   ```
   001FCB2E
   ```

3. The same for `BlinkStack.hex` (checksum `001F9114`) and `Echo.hex` (checksum `001FA106`).

**The BIOS**, built in the IDE:

1. **Debug** -> **Board** -> **Hopper 6502 SBC v2**.
2. **Debug** -> **Clock (v2)** -> **8 MHz** (stage 10: **14.7456 MHz**).
3. **Build** -> tick **Save .bin on Build**.
4. **File** -> **Open** -> `BIOS\BIOS.asm`. Press **F7**.
5. `BIOS.bin` appears beside it (8,192 bytes). Never commit it.
6. In Xgpro, **File** -> **Open** -> `BIOS.bin`. Accept the dialog (start address 0).
7. The checksum changes whenever the BIOS does: no figure to compare. Bytes **1FFC** and **1FFD**
   read:

   ```
   20 E0
   ```

8. Label it **BIOS 8 MHz** (or **BIOS 14 MHz**).

Paste back: "both GALs verified", or the log's error.

## Stage 4: Blink (the CPU, the GALs, the ROM and the VIA)

Blink (`BringUp\Blink.asm`) flips the user LED (D2, PA0) about once a second. It needs no RAM: it
keeps nothing in memory and calls nothing. Holding the user button (SW3, PA1) makes it blink four
times as fast, so the VIA's inputs work too.

| J1 | D2 on (and off) for | SW3 held |
|---|---|---|
| open | **494 ms** (3,950,727 cycles) | 123 ms |
| fitted | 823 ms | 206 ms |

The test `BlinkRunsWithNoRamAndNoUart` runs it on the emulated board with no RAM and no UART.

**State:** stage 2 passed. Supply off. J3 on 1-2; J1 and J2 off. Blink burnt (stage 3).

1. Earth yourself (the bench's earth or the strap) before each chip. Fit, **every notch west**:
   - the **8 MHz** can in X1, pin 1 at the south-west corner (half-size: the four receptacles at
     the pin-1 end; full-size: the four corners);
   - U1, the W65C02S;
   - **U5 DEC** in U5, **U6 STB CF4** in U6 (the labels from stage 3a);
   - U7, the W65C22S.
2. The **BLINK** AT28C64B in the ZIF, notch west. Close the lever.
3. Look along the board: every notch faces west, every chip in its own socket.
4. Supply limit **500 mA**. Supply on.

**4a. Current.**

1. Read the ammeter.
2. After 10 seconds, read it again. Touch each chip briefly with a finger.

| Read | Should |
|---|---|
| Current | **150-350 mA**; likely about 220 (the GALs, 90 each (r)) |
| After 10 s | within 10 mA of the first |
| Each chip | warm at most |

**Stop at once** (supply off) over **400 mA**, a current still climbing, or a chip too hot to
keep a finger on: that chip is in backwards, or the two GALs are swapped.

**4b. The LED.**

1. D2 (green) blinks: on about half a second, off about half a second. Count 10 flashes against a
   watch: **about 10 seconds** (9.9 s).
2. Hold SW3: it blinks four times as fast. Let go: back to the slow rate.
3. **Never press SW2 (NMI)** on this stage or the next: the NMI vector points at RAM.

**Stop** if D2 never lights, or stays on: [If D2 does not blink](#if-d2-does-not-blink).

Supply off.

Paste back:

```
4a mA, after 10 s | 4b 10 flashes in s | SW3 faster? 
```

## Stage 5: BlinkStack (the RAMs)

BlinkStack (`BringUp\BlinkStack.asm`) shows its steps on D2:

| Step | D2 | Proves |
|---|---|---|
| 1 | **4 slow blinks**, counted in zero page, timed by a subroutine | zero page and the stack (U2) |
| 2 | **off about 2 s** while it writes and reads back `0x0200`-`0xDFFF`, twice | U2 and U3, every address line |
| 3 | (still off) it copies the ROM into the RAM under it, switches the ROM off (PB7), checks the copy is write-protected | U3 under the ROM, the ROM switch, GAL 1's `/MWR` |
| 4 | **fast blinking** for ever, from the RAM copy: no ROM wait states | the RAM copy runs |
| fault | **on for good** after step 1 | step 2 or 3 failed |

| J1 | Slow blinks: on (and off) | Off | Fast blinks: on (and off) |
|---|---|---|---|
| open | 494 ms | **1.86 s** | **165 ms** |
| fitted | 823 ms | 3.06 s | 165 ms |

The test `BlinkStackShowsTheStagesAndRunsFastFromTheRamCopy` holds these figures.

**State:** stage 4 passed. Supply off. J1 open. BlinkStack burnt (stage 3).

1. Earth yourself. Fit U2 and U3 (CY7C199), notches west.
2. The **BLINKSTACK** AT28C64B in the ZIF.
3. Supply limit **750 mA**. Supply on.

**5a. Current**, after 10 seconds:

| Read | Should |
|---|---|
| Current | **150-500 mA**; likely about 250 |
| Each chip | warm at most |

**Stop** over 550 mA, or a hot chip.

**5b. The LED.** Watch from power-on:

1. Four slow blinks.
2. Off about 2 seconds.
3. Fast blinking: count 10 flashes, **about 3.3 seconds**.
4. Press SW1 (reset): the same again, from step 1, about 150 ms after letting go.

**5c. ROMOFF.** Meter, black on H2 pin 1, red on H4 pin 9 (PB7): **5.0 V** while it blinks fast
(the ROM is off).

Supply off.

Paste back:

```
5a mA | 5b slow blinks, pause, fast? 10 fast flashes in s | 5c ROMOFF V
```

## Stage 6: Echo (the UART)

Echo (`BringUp\Echo.asm`) sets up the UART (115,200 baud, 8N1, automatic RTS/CTS), prints a
banner, then sends back every key (Enter as a new line) and flips D2 on each one.

**State:** stage 5 passed. Supply off. Echo burnt (stage 3). No card on H6. J2 off.

**The terminal, set up once:** the Hopper 6502 IDE's own, **Tools** -> **Real Board Console**
(115,200 baud, 8N1, RTS/CTS, nothing to set). The BIOS ends a line with LF alone, as the IDE's
console expects; a terminal that wants CR LF (the Reggie Terminal) shows a staircase.

1. Plug the FTDI cable's USB end into the PC (its 6-pin end loose).
2. In the IDE, **Tools** -> **Real Board Console**. Click **Refresh**.
3. Pick the cable's port. Click **Connect**.
4. Unplug the cable's USB end.

**First words:**

1. Earth yourself. Fit U8 (TL16C550CN), notch west.
2. The **ECHO** AT28C64B in the ZIF.
3. Supply on (750 mA limit).
4. The FTDI cable on H1, **black at pin 1** (south end).
5. Its USB end into the PC. In the Real Board Console, **Connect**.
6. Press SW1. The screen shows:

   ```
   Hopper 6502 SBC v2: ECHO
   ```

7. Type `hello` and Enter. Each key appears once, Enter starts a new line, and D2 flips with each
   key.
8. Read the ammeter.
9. Unplug the cable's USB end. Supply off.

| Read | Should |
|---|---|
| The banner | the UART sends; Y1 runs at 1.8432 MHz |
| Each key once | the UART receives |
| Current | **150-500 mA**; likely about 260 |

The test `EchoPrintsItsBannerAndSendsBackEachKey` runs it on the emulated board.

Paste back: the console's screen, and the current.
## Stage 7: the BIOS at 8 MHz

**State:** stage 6 passed. Supply off. The BIOS (8 MHz build) burnt (stage 3). No card.

1. The **BIOS 8 MHz** AT28C64B in the ZIF.
2. Supply on (750 mA limit).
3. Cable on H1, black at pin 1. USB end in. **Connect**.
4. Press SW1. The screen clears and shows:

   ```
   system ready 1.16
   memory 54526 bytes free
   disk not found
    $
   ```

   With no card the prompt is a bare ` $ `: there is no folder to show.
5. Type (each key echoes):

   ```
   mem
   ```

   and Enter. The screen shows:

   ```
   memory 54526 bytes free
   disk not found
    $
   ```

6. Read the ammeter.
7. Unplug the cable's USB end. Supply off.

| Read | Should |
|---|---|
| Current | **150-500 mA**; likely about 245 |

Paste back: the screen from step 4 to step 5, and the current.

## Stage 8: the CompactFlash card

**State:** stage 7 passed. Supply off. A CompactFlash card whose contents can be lost, in its
CF-to-IDE-44 adapter.

1. The adapter on H6, pin 1 to pin 1 (the adapter's pin-1 mark to the silk's).
2. Supply on (750 mA limit). Cable in, **Connect**.
3. Press SW1. The screen shows:

   ```
   system ready 1.16
   memory 54526 bytes free
   disk not formatted
    $
   ```

   D3 (yellow) flickers while the BIOS reads the card.
4. Type:

   ```
   format
   ```

   Enter. The screen asks:

   ```
   format disk (y/n)?
   ```

   Type `y`. Under a second later: `/ $`.
5. Type:

   ```
   mem
   ```

   Enter. A card of 32 MB or more shows:

   ```
   memory 54526 bytes free
   disk 33389568 bytes free
   / $
   ```

   (A smaller card shows less. The BIOS uses the first 32 MB of a bigger one.) `/bin` is empty
   until the card is filled, so `ls` and `df` answer `file not found` for now: they are programs
   in `/bin`, `mem` is the shell's own.
6. Press SW1. The banner now ends:

   ```
   disk 33389568 bytes free
   / $
   ```

   in place of `disk not formatted`.
7. Read the ammeter.
8. Unplug the cable's USB end. Supply off.

| Read | Should |
|---|---|
| Current | **170-600 mA**; likely about 265-345 |

**Stop** over 650 mA.

Paste back: the screen from step 3 to step 6, and the current.

## Fill the card

After stage 8 the card is formatted and empty. Fill it from the board page, over the board's
USB serial port, with `/bin` (the programs) and `/usr` (the sources, the manual pages, the
benchmarks): this release's files, for the BIOS of the same release. It needs Chrome or Edge.

1. The board on, at its prompt. Cable in. Close the IDE's Real Board Console if it is open: one
   program at a time has the port.
2. Open https://sillycowvalley.github.io/6502BIOS/. Under **Your own board**, **Connect**. The
   browser asks which port: pick the board's.
3. **Install /bin**. Wait for `Installed ... programs in /bin.`
4. **Install /usr**. Wait for `Installed ... files in /usr.`
5. Press SW1. Type `ls /bin`: the programs.

## Stage 9: the user LED, the user button and the I2C header

BENCH (`Applets\Tools\bench.asm`) scans the I2C bus for every address from `08` to `77` and prints
those that answer, then lights the user LED (D2, PA0) while the user button (SW3, PA1) is held.
Any key ends it, with the LED off. The test `BenchFindsTheI2cDeviceAndTheButtonLightsTheLed` runs
it on the emulated board.

**State:** stage 8 passed. Supply off. The card formatted. A 128 x 64 SSD1306 OLED module (the
0.96" kind), if you have one (any I2C module will do for the scan).

**Build BENCH**, in the Hopper 6502 IDE:

1. **Debug** -> **Board** -> **Hopper 6502 SBC v2**.
2. **File** -> **Open** -> `Applets\Tools\bench.asm`. Press **F7**.
3. `bench.hex` appears beside it (**Save .hex on Build** is on unless you untick it). Never commit
   it.

**Put it on the card:**

1. The OLED module on H2: its GND to **pin 1**, VCC to pin 2, SCL to pin 3, SDA to pin 4 (the
   silk names them). The bench supply's leads share H2 pins 1 and 2: put the module's leads on
   the same pins, or power the board through H3 pins 1 (GND) and 10 (VCC) instead.
2. Supply on (750 mA limit). Cable in, **Connect**. SW1: the banner.
3. In the Real Board Console, **Send Program to SBC...**. Pick `bench.hex`. It types `hex bench` and
   sends the file.
4. `send hex:`, a row of dots, then `/ $`.

**Run it:**

1. Type:

   ```
   bench
   ```

   Enter. With the OLED on H2 the screen shows:

   ```
   I2C: 3C
   OLED: DONE
   HOLD THE USER BUTTON: THE USER LED LIGHTS. ANY KEY ENDS.
   ```

   With nothing on H2, the first line is `I2C: NONE` and there is no `OLED` line.
2. The OLED shows, with nothing else lit:

   ```
   HOPPER SBC V2

   OLED 128X64

   6502 OK
   ```

3. D2 (green) is dark.
4. Hold SW3: D2 lights. Let go: D2 goes dark.
5. Press any key: `/ $`, and D2 is dark.

| Read | Should |
|---|---|
| The I2C line | the module's address (`3C` for most SSD1306 modules; some are `3D`) |
| The OLED | the three lines above (only at `3C`) |
| SW3 held | D2 lit |
| SW3 released | D2 dark |

6. Unplug the cable's USB end. Supply off.

Paste back: the screen from `bench` to `/ $`, what the OLED shows, and "D2 follows SW3", or what
it did.

## Stage 10: 14.7456 MHz

**State:** stage 9 passed. Supply off. The 14.7456 MHz can. The BIOS (14 MHz build) burnt (stage 3).

1. Earth yourself. The 8 MHz can out of X1. The 14.7456 MHz can in. Mark beside X1: `14.7456`.
2. **Fit J1's shunt** (FAST).
3. The **BIOS 14 MHz** AT28C64B in the ZIF.
4. Supply on (750 mA limit).

**10a. PHI2** at H8 pin 29, spring on H8 pin 28. The trigger and measurements as in [If D2 does not blink](#if-d2-does-not-blink), check 2. **Horizontal** **20 ns/div**.

| Read | Pass |
|---|---|
| Freq | 14.7456 MHz, +/-0.1 % (14.731 to 14.760) |
| +Width | **32 ns or more** (a 50 % can gives 33.9 ns) |
| -Width | **32 ns or more** |

The W65C02S's sheet asks 35 ns each half (it is rated to 14 MHz); 33.9 ns is what the author's
board runs on ([HopperSBCv2.md](HopperSBCv2.md#timing-at-147456-mhz)). Under 32 ns: the can's
duty is too lopsided. Stop, and paste it.

**10b. The BIOS at 14.7456 MHz.** Cable in, **Connect**, SW1:

```
system ready 1.16
memory 54526 bytes free
disk 32385024 bytes free
/ $
```

(The disk figure is the card's free space: 32385024 straight after [Fill the card](#fill-the-card),
a little less with stage 9's `bench` on it.) Then:

```
ls
```

```
bench  bin/   usr/
/ $
```

Then:

```
ver
```

```
BIOS 1.16
/ $
```

Then type `mem` and Enter: the two lines of the banner again. Every key echoes once.

10c. Read the ammeter.

| Read | Should |
|---|---|
| Current | **170-620 mA**; likely about 260-360 |

Paste back:

```
10a Freq, +Width, -Width | 10b screens ok? | 10c mA
```

## Stage 11: the board on its own power

**State:** stage 10 passed. Supply off. The board as stage 10 left it.

1. Bench supply leads off H2.
2. J2's shunt on **2-3** (`USB`). A USB-B cable from a USB charger or the PC into H7.
3. The FTDI cable on H1, its USB end in, **Connect**. SW1: the banner of 10b.
4. Unplug the USB-B cable. The board goes off.
5. J2's shunt on **1-2** (`FTDI`). Unplug and replug the FTDI cable's USB end, **Connect**. SW1:
   the banner of 10b. The board now runs from the FTDI cable alone, as the v1 board does.

Paste back: "USB-B ok, FTDI ok", or the first screen that differs.

All passing: the v2 is built.

## Demo in TTLSim: Blink10Hz

Blink10Hz (`BringUp\Blink10Hz.asm`) is Blink at 10 Hz for showing the board running in TTLSim:
D2 (PA0) flips every **50 ms**, on 50 ms and off 50 ms, so 10 flashes a second. It is timed for
the capture's board: X1 at 14 MHz, J1 fitted (701,979 cycles a flip; at 8 MHz it is 87.7 ms). No
RAM, no button. `Blink10Hz.hex` is all 8K, addressed from 0, which TTLSim's 28C64 needs (Xgpro
reads it too: checksum `001FD430`).

TTLSim, headless on the capture, measures a flip every **50.141 ms**, with no electrical faults;
the test `Blink10HzFlipsEvery50MsAtTheCapturesClock` holds the same figure on the emulator.
The first flip comes at 150 ms, when the DS1813 lets go of reset. TTLSim runs this board about
250 times slower than real time (a cloud machine; a desktop PC may differ), so at full speed D2
changes about every 12 seconds on screen; the toolbar's simulated time shows the 50 ms steps.

The capture keeps `BootTest.hex` in U4 (its results in [HopperSBCv2.md](HopperSBCv2.md)); the demo
puts Blink10Hz in for the run only:

1. In TTLSim, **File** -> **Open** -> `Boards\HopperSBCv2\HopperSBCv2.ttlproj`.
2. Click **U4** (the 28C64 in the ZIF socket).
3. **File** -> **Import HEX into U4...** -> `Boards\HopperSBCv2\BringUp\Blink10Hz.hex`.
4. Press **F5** (Run). Watch **D2**, the green user LED (PA0): it changes at 150 ms of simulated time,
   then flips every 50 ms.
5. Close without saving, so U4 keeps `BootTest.hex`.

## Demo in TTLSim: BlinkSlowClock, X1 at 10 Hz

For watching the board run cycle by cycle, X1 goes down to **10 Hz** and BlinkSlowClock
(`BringUp\BlinkSlowClock.asm`) goes in U4: it does nothing but flip D2 (PA0), one INC on port A
after another. That is 34 cycles a flip with J1 fitted (the ROM and VIA wait states included), so
at 10 Hz D2 is on **3.4 s** and off 3.4 s. `BlinkSlowClock.hex` is all 8K, addressed from 0.

TTLSim, headless on the capture with X1 at 10 Hz, measures a flip every **3.400 s**, with no
electrical faults. D2 first lights at 8.5 s: the DS1813 holds reset for 150 ms, then the CPU's
reset sequence and the start-up code take about 80 cycles. At 10 Hz TTLSim has far less to do
than at 14 MHz: it keeps up with real time easily.

1. In TTLSim, **File** -> **Open** -> `Boards\HopperSBCv2\HopperSBCv2.ttlproj`.
2. Click **U4**. **File** -> **Import HEX into U4...** -> `Boards\HopperSBCv2\BringUp\BlinkSlowClock.hex`.
3. Click **X1** (the can). In the property grid, **Frequency**: type `10` and press Enter.
4. Press **F5** (Run). Watch **D2**: on at about 8.5 s, then flipping every 3.4 s. PHI2, the address
   bus and the data bus change slowly enough to follow.
5. Close without saving, so the capture keeps `BootTest.hex` and 14 MHz.

## If D2 does not blink

Stage 4 dark, or D2 on for good. Supply on, the stage 4 chips fitted, Blink in the ZIF. Work down;
stop at the first check that fails.

**1. Levels.** Meter on DC volts, black on H2 pin 1:

| Red on | Should | If not |
|---|---|---|
| H8 pin 34 (`/RES`) | 5.0 V; SW1 held: 0 V, back to 5.0 V about 150 ms after letting go | U9 in backwards or not soldered; SW1 shorted |
| H8 pin 33 (RDY) | about 1.5 to 2 V (a meter's average: high one cycle in three) | 0 V: no PHI2 (check 2 below), U6 (STB) not programmed, or U5 and U6 swapped; 5.0 V: U5 (DEC) not programmed |
| H8 pins 16, 17, 18 (A13, A14, A15) | 5.0 V each: the CPU never leaves `0xE000`-`0xFFFF` | the ROM turned round, or not Blink (its checksum); U1 in backwards |
| H8 pin 37 (`/SLOW`) | under 1 V: nearly every cycle is a ROM read | 5.0 V: U5 (DEC) not fitted or not programmed |
| H3 pin 2 (PA0) | flips between 0 and 5.0 V with the blink | always 5.0 V: U7 not selected (`/VIACS`, U6 pin 15), or U7 in backwards |

**2. PHI2 on the scope.**

| Channel | Probe tip | Spring on |
|---|---|---|
| CH1 | H8 pin 29 (PHI2) | H8 pin 28 |

1. Press **Setup** (trigger). Press **Source**. Pick **CH1**.
2. Turn the trigger **Level** knob to **1.50 V**.
3. Press **Slope**. Pick **Rising**. Press **Auto**.
4. Turn the **Horizontal** knob to **50 ns/div**.
5. Press **Measure**. Press **Type**. Turn the knob to **Freq**. Press the knob. The same for
   **+Width** and **-Width**.

| Read | Pass |
|---|---|
| Freq | 8.000 MHz, +/-0.1 % (7.992 to 8.008) |
| +Width, -Width | 62 ns or more each |
| The trace | a clean square wave, 0 to about 5 V |

No PHI2: a bent pin on the can (it folds under instead of entering its receptacle); the can in the wrong four receptacles, or turned round; J3's shunt not on 1-2.

**3. The waits on the scope.** CH1 as above. Add:

| Channel | Probe at | Ground |
|---|---|---|
| CH2 | H8 pin 33 (RDY) | clip on C6's GND lead |
| CH3 | H8 pin 32 (SYNC) | clip on C1's GND lead |

Trigger on **CH2**, **Level** **1.50 V**, **Rising**, **Auto**, **100 ns/div**. RDY should be high
one PHI2 cycle in three (J1 open), SYNC high now and then. SYNC still: the CPU is not running
(`/RES`, U1, the ROM).

Paste back: the first check that failed, and its reading.

## When a reading is wrong

| Stage | Reading | First suspects |
|---|---|---|
| 0, 1 | VCC to GND beeps or stays under 10 R | a solder bridge at a socket's VCC or GND pin; C11 in backwards |
| 0 | H1 pin 3 beeps to VCC | J2's shunt fitted, or a bridge at J2 |
| 2 | current over 20 mA, sockets empty | U9 in backwards; a solder bridge |
| 2 | D1 dark | D1 in backwards (long lead to the square pad); the supply's leads swapped |
| 2 | `/RES` not 5 V | U9 in backwards or not soldered; SW1 shorted |
| 2 | ROMOFF not 0 V | R2 not soldered |
| 3 | a checksum differs | GitHub Desktop on another branch, or not pulled; the wrong file opened; the IDE's board not v2 |
| 3 | verify fails | the chip not seated in the T48; the wrong IC chosen |
| 4 | current climbing, a chip hot | that chip in backwards; U5 and U6 swapped (labels) |
| 4 | D2 dark or on for good | [If D2 does not blink](#if-d2-does-not-blink); D2 in backwards (long lead to the square pad); R7 |
| 4 | D2 blinks, SW3 changes nothing | SW3 or R13 not soldered; PA1 at H3 pin 3 should read 5 V up, 0 V held |
| 4 | blinks two thirds slower than the table | J1's shunt fitted (823 ms) |
| 4 | widths short, edges round | the probe on 1X, or its menu on 1X; the long ground lead in place of the spring |
| 4 | the scope never triggers | the Level is another channel's: set it again after the Source |
| 5 | no blinks at all | U2 (it holds zero page and the stack): in backwards, or its socket |
| 5 | four blinks, then on for good | U3 or U2 failed the RAM test, or the copy is not write-protected: `/MWR` at U5 pin 19; ROMOFF at H4 pin 9 |
| 5 | four blinks, then dark for good | the RAM copy does not run: U3; ROMOFF (PB7) |
| 6 | nothing on the screen | the cable: black at pin 1? USB in after the board? port connected? the terminal on RTS/CTS (the UART only sends while the cable's RTS# holds its `/CTS` low)? Press SW1 again. Then XOUT at C13: 1.843 MHz |
| 6 | garbled | the terminal not at 115,200; Y1 not 1.8432 MHz |
| 6 | banner, no echo | the cable's TXD (H1 pin 4, SIN); SIN should idle at 5 V |
| 7 | Echo works, the BIOS shows nothing | the BIOS built for v1 (**Debug** -> **Board** must be v2); the wrong chip in the ZIF |
| 8 | `disk not found` with the card on | the adapter turned round on H6; the card not pushed home |
| 8 | `disk error` | a card that does not do 8-bit True IDE; try another card |
| 8 | `disk error`, a failed build or a garbled file with U6 CF4, gone with U6 CF7 | the card is too slow for CF4: keep CF7 for it ([HopperSBCv2.md](HopperSBCv2.md#open-issues), open issue 13) |
| 9 | `hex bench` ends in `bad hex` | the cable or its RTS/CTS wires; **Send Program to SBC...** again |
| 9 | `I2C: NONE` with the module on | its SDA and SCL swapped; its VCC not on H2 pin 2; R3, R4 not soldered |
| 9 | D2 never lights | D2 in backwards (long lead to the square pad); R7 |
| 9 | D2 lit all the time | SW3 shorted; PA1 at H3 pin 3 should read 5 V with SW3 up |
| 10 | the BIOS fails at 14.7456 MHz only | J1 not fitted; the BIOS built at 8 MHz (its 1 ms tick is wrong, nothing else); PHI2's widths (10a) |
| 11 | the board resets or runs at random on USB | a weak port: read H2 pin 2 (4.75 V or more), use a charger |

## Open issues

1. **The current figures marked (r) are recalled.** The GAL22V10D-7LP's, the CY7C199-15's and the
   W65C02S's supply currents were not read from their sheets here. Closes when stages 4 and 5 are
   measured and the table carries the measured figures.
<!-- 2 retired -->

<!-- 3 retired -->

4. **The external clock (U10, J3 on 2-3, H12) is not tested**: it needs a Teensy clock sketch on
   the Teensy 5 V adapter. Closes when that bench exists and a stage runs it.
5. **The DS1813's 150 ms hold** (stages 2 and 5) is the commonly quoted figure ([HopperSBCv2.md open
   issue 1](HopperSBCv2.md#open-issues)). Closes with that issue.

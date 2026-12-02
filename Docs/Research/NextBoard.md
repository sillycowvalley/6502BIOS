# Next board: CompactFlash instead of the I2C EEPROM

Research for the next Hopper 6502 SBC. Nothing here is built yet, except a CompactFlash
register model in the emulator (`src/Hopper6502.Emu/CompactFlash.cs`, tested in
`tests/Hopper6502.Emu.Tests/CompactFlashTests.cs`).

## Recommendation

| | Recommendation |
|---|---|
| **Disk** | CompactFlash in **8-bit True IDE mode**, at 5 V, registers in **zero page `0xE0`-`0xE7`** |
| **Speed** | Loading `CC.COM`: **803 ms today, about 115 ms on CF** with no API change (7x); about 60 ms with a fast program loader (13x) |
| **Timing** | A small **RDY wait-state generator** (3 waits at 8 MHz) so the card runs within its PIO mode 0 spec |
| **File system** | **Option A**: today's simple file system, moved to 512-byte sectors and 16-bit sector numbers. Fits the 8K ROM with room to spare |
| **API** | Every existing system call stays identical; new calls are added at the end |
| **Clock** | Build at **8 MHz** first. 14 MHz needs faster RAM and ROM wait states (see [Clock](#clock-8-or-14-mhz)) |
| **Keep** | ACIA, VIA, I2C header (for an RTC or OLED). Drop the 24AA512 |
| **Memory** | 56K RAM, 8K ROM, one decoder image |

## Block diagram

```mermaid
flowchart LR
    CPU["W65C02S<br/>8 MHz"] --- BUS(("Address / data bus"))
    BUS --- RAM["SRAM 128K<br/>(56K used)"]
    BUS --- ROM["ROM 8K<br/>0xE000-0xFFFF"]
    BUS --- ACIA["6850 ACIA<br/>0xEC-0xED"]
    BUS --- VIA["65C22 VIA<br/>0xF0-0xFF"]
    BUS --- CF["CompactFlash<br/>0xE0-0xE7<br/>8-bit True IDE"]
    DEC["74HC688 + GAL22V10<br/>decode, /IORD /IOWR,<br/>wait states"] -. chip selects .-> RAM & ROM & ACIA & VIA & CF
    DEC -. RDY .-> CPU
    VIA --- I2C["I2C header<br/>RTC, OLED"]
    VIA --- CD["Card detect"]
    ACIA --- FTDI["FTDI serial<br/>57600 baud"]
```

## Memory map

| Address | Today (rev 12, 56K image) | Next board |
|---------|---------------------------|------------|
| `0x0000`-`0x0058` | BIOS zero page | same |
| `0x0059`-`0x00DF` | Free for applets | same |
| `0x00E0`-`0x00E7` | Free for applets | **CompactFlash registers** |
| `0x00E8`-`0x00EB` | Free for applets | same (RAM) |
| `0x00EC`-`0x00ED` | ACIA | same |
| `0x00EE`-`0x00EF` | Reserved | same |
| `0x00F0`-`0x00FF` | VIA | same |
| `0x0100`-`0xDFFF` | RAM | same |
| `0xE000`-`0xFFFF` | ROM (8K) | same |

Why zero page: the BIOS and applets already expect I/O there, a zero-page `LDA` is one cycle
faster than an absolute one (512 cycles a sector), and the ACIA and VIA do not move, so their
BIOS code is unchanged. The decoder uses the same address lines as today (A15-A2).

**The one cost:** CC uses `0xE0`-`0xE7` for its peephole bytes (`vzESlots` in
`Applets/C/VCode.asm`). CC leaves `0xC5`-`0xCF` free; with `vzESlots = 0xC8` all 78 BIOS tests (CC compiling and
running its samples included) pass. A one-line applet change, not yet made. No other applet uses `0xE0`-`0xEB`.

Alternative: put the CF in an I/O page (for example `0xDF00`-`0xDF07`). No applet changes, but
256 bytes less RAM (or a harder decode) and absolute addressing.

### CF registers (A2-A0, /CS0)

| Address | Read | Write |
|---------|------|-------|
| `0xE0` | Data | Data |
| `0xE1` | Error | Feature |
| `0xE2` | Sector count | Sector count |
| `0xE3` | LBA 0-7 | LBA 0-7 |
| `0xE4` | LBA 8-15 | LBA 8-15 |
| `0xE5` | LBA 16-23 | LBA 16-23 |
| `0xE6` | Device: bit 6 = LBA, bits 0-3 = LBA 24-27 | same |
| `0xE7` | Status (BSY, DRDY, DRQ, ERR) | Command |

At reset the card is in 16-bit mode. The BIOS must first send SET FEATURES with feature
`0x01` (write `0x01` to `0xE1`, then `0xEF` to `0xE7`). The model in the emulator enforces this:
without it an 8-bit host sees only every second byte.

## 1. CF hardware on the 65C02 bus

### Connections

| CF pin | Signal | Connect to |
|--------|--------|------------|
| 9 | /OE (ATA SEL) | **GND**: selects True IDE mode at power-up |
| 7 | /CS0 | Decoder: low for `0x00E0`-`0x00E7` |
| 32 | /CS1 | +5 V (alternate status not used) |
| 20, 19, 18 | A0, A1, A2 | CPU A0, A1, A2 |
| 8, 10-17 | A3-A10 | GND |
| 34 | /IORD | Decoder (read strobe) |
| 35 | /IOWR | Decoder (write strobe) |
| 36 | /WE | +5 V |
| 44 | /REG | +5 V |
| 41 | /RESET | Board /RES (from the DS1813) |
| 39 | CSEL | GND (master) |
| D0-D7 | Data | CPU data bus. D8-D15 not connected |
| 25, 26 | /CD2, /CD1 | 10k pull-up; /CD1 to a VIA pin (card detect) |
| 45 | /DASP | 470 R + LED to +5 V (activity light) |
| 46 | /PDIAG | 10k pull-up |
| 42, 37 | IORDY, INTRQ | Not used (10k pull-up on IORDY) |
| 13, 38 | VCC | +5 V, with 100 nF and 10 uF close to the socket |

### Decoding

The I/O block `0x00E0`-`0x00FF` is "A15-A8 all low, A7-A5 all high". Then:

| A4 | A3 | A2 | Device |
|----|----|----|--------|
| 0 | 0 | x | CF (`0xE0`-`0xE7`) |
| 0 | 1 | 0 | RAM (`0xE8`-`0xEB`) |
| 0 | 1 | 1 | ACIA (`0xEC`-`0xEF`, RS = A0) |
| 1 | x | x | VIA (`0xF0`-`0xFF`) |

A 74HC688 (or 74HC30) turns A15-A8 into one "page 0" signal, so one GAL22V10 (or ATF22V10C,
fast grade) has enough pins for: RAM, ROM, ACIA, VIA and CF selects, /IORD, /IOWR, and RDY.
Note that `Docs/Hardware.md` reports the ATF22V10C unreliable above 4 MHz on rev 12; a
GAL20V8 pair or an ATF1504 CPLD are the alternatives (decision D3).

### Bus timing

| | 8 MHz | 14 MHz | CF PIO mode 0 (8-bit) needs |
|---|---|---|---|
| CPU cycle | 125 ns | 71 ns | Cycle ≥ 600 ns |
| PHI2 high | 62 ns | 36 ns | /IORD, /IOWR low ≥ 290 ns |
| Address valid before PHI2 rises | about 30 ns | about 5 ns | Address setup ≥ 70 ns |

Strobes taken straight from PHI2 are about 5 times too short at 8 MHz. Many cards work anyway
(they are much faster than mode 0), but it is outside the spec. The safe fix:

- **Wait states with RDY.** On a CF access the GAL holds RDY low for 3 cycles at 8 MHz (6 at
  14 MHz). The W65C02S holds the address and data while RDY is low.
- **Strobes from a GAL register, not from PHI2.** Start /IORD or /IOWR one cycle after the address
  is valid (setup) and hold it through the waits (each PHI2 pulse would otherwise advance the
  data register). Release it at the end of the last cycle.
- The 600 ns cycle limit is met by the loop itself: between two data reads there are at least
  10 other cycles.
- Cost: 3 cycles per byte, 1,536 per sector, about 20% on a sector read. The figures below include it.
- Cards that report PIO mode 4 (IDENTIFY word 64) need only 1 wait at 8 MHz. A jumper could choose.

### 3.3 V or 5 V

CompactFlash cards are specified to run at both 3.3 V and 5 V. Run the card at **5 V**: its
signals then match the 65C02 directly, with no level shifters. Use real CF cards (an industrial
1-8 GB card, for example); avoid SD-to-CF adapters, many of which are 3.3 V only or do not
support 8-bit mode.

### Parts (added or changed)

| Part | Qty | Use |
|------|-----|-----|
| CompactFlash socket, 50-pin, Type I/II | 1 | The card (a 40-pin IDE header plus a ready-made CF-to-IDE adapter is an easier-to-solder alternative) |
| 74HC688 | 1 | A15-A8 = 0 ("page 0") |
| GAL22V10 / ATF22V10C-7 (or ATF1504AS) | 1 | Decode, strobes, RDY wait states (replaces today's GAL) |
| 10k resistors | 4 | /CD1, /CD2, /PDIAG, IORDY |
| LED + 470 R | 1 | Card activity |
| 100 nF + 10 uF | 1 each | Socket decoupling |
| Industrial CF card, 1-8 GB | 1 | Disk |
| (removed) 24AA512 | | |

### Reference designs (described, not copied)

- **RC2014 Compact Flash module**: a CF socket on Z80 I/O ports, 8-bit True IDE, decoded with
  plain 74-series logic. The Z80's I/O cycle has a built-in wait state, which is why it meets
  the timing without extra logic. The 65C02 needs the RDY wait states instead.
- **Planck 6502** (planck6502.com, 2023): a 65C02 expansion card with the CF in 8-bit mode on
  4 address lines (16 bytes of I/O), and the SET FEATURES `0x01` sequence at start-up.
- **6502.org forum designs**: several CF and IDE interfaces on 6502 boards; the common pattern is
  8-bit mode, /CS0 only, A0-A2 from the CPU, and slower clocks or wait states.

## 2. Performance

The EEPROM figures are measured on the emulator (BIOS benchmarks, 8 MHz, cycles spent inside
`EEPROM.asm` counted separately). The CF figures use the measured cost of a sector loop on the
emulated 65C02 (`CompactFlashTests.SectorLoopCostsAboutFourteenCyclesPerByte`) plus 3 wait
states a byte. The card's own access time is not included (card-dependent; to measure on hardware).

### One sector

| | EEPROM today | CF |
|---|---:|---:|
| Sector size | 256 bytes | 512 bytes |
| Read a sector | about 62,000 cycles | 7,195 cycles (no waits), 8,731 (3 waits) |
| Cycles per byte read | about 242 | 14 (no waits), 17 (3 waits) |
| Write a sector | bound by the 5 ms write cycle per 128 bytes | 6,683 cycles + card write time |

The loop: `LDA CFDATA` / `STA (ptr),Y` / `INY` / `BNE`, twice per sector.

### Real work at 8 MHz

| Work | Today (EEPROM) | CF, API unchanged | CF, fast loader |
|------|---------------:|------------------:|----------------:|
| Load `CC.COM` (23,106 B) | 6.43 M cycles = **803 ms** | about 0.91 M = **114 ms** | about 0.47 M = **59 ms** |
| Load `EDIT.COM` (10,092 B) | about 2.8 M = **350 ms** | about 0.40 M = **50 ms** | about 0.21 M = **26 ms** |
| `EDIT TEXT.TXT` (open, 1.7 KB file) | 6.20 M = 775 ms | about 3.1 M = 390 ms | about 3.0 M = 375 ms |
| Save 8 KB (`SYSTEST FILL W.DAT 32`) | 6.76 M = 845 ms | about 1.1 M = 140 ms + card | same |
| `DIR` | 0.28 M = 35 ms | about 0.08 M = 10 ms | same |

- **API unchanged**: `FileNextStream` still returns 256-byte pieces in `FileDataBuffer`. The BIOS
  reads them straight from the CF data register (half a sector per call; the card waits in
  between), and the shell copies them to `0x0B00` as today.
- **Fast loader**: the BIOS loads programs straight to `0x0B00` with one multi-sector READ.
- After loading, EDIT's own start-up work (about 2.8 M cycles) is what remains.
- Today 92% of a `CC.COM` load is spent in `EEPROM.asm`.

## 3. File system

| | A: today's file system on CF | B: FAT16 (or FAT32) | C: in between |
|---|---|---|---|
| Idea | Same design (allocation table, flat directory, crash-safe save order) on 512-byte sectors with 16-bit sector numbers | Standard PC format, root directory, 8.3 names | FAT16 the BIOS can read; it writes files only as contiguous runs |
| PC exchange | Through the IDE: open / save a card image file, written to the card with a GUI tool (Win32 Disk Imager) | Windows Explorer, directly | Explorer, directly |
| Capacity | 32 MB (65,536 sectors) | up to 2 GB (FAT16) | up to 2 GB |
| File size | up to the 32 MB card (32-bit length) | 2 GB in theory | 2 GB in theory |
| Files | 256 (16 directory sectors) | 512 in the root | 512 in the root |
| ROM (estimate) | about 1.5 KB (today's EEPROM + File code is 1,599 B) | about 2.6-3.0 KB; FAT32 about 0.4 KB more | about 2.0-2.4 KB |
| RAM buffers | fit in today's `0x0800`-`0x0AFF` | need a 512-byte FAT sector buffer as well | same as B |
| Risk | Low: same code shape, same tests | Tight in 8K; corruption if power fails mid-write (no crash-safe order) | Medium |

**ROM budget.** The BIOS uses 6,848 of 8,192 bytes today. Removing `EEPROM.asm` (434 B) and
`File.asm` (1,165 B) leaves about 2,940 B for a CF driver (about 250 B) and a file system.
A fits easily. B fits only just (FAT32 would not, unless `Float.asm`, 1,153 B, left the ROM or the
ROM grew to 16K). Byte figures for B and C are estimates, not measured.

**Recommendation: A**, with "open / save CF card image" added to the IDE, so Windows remains the
place files come from. Choose B if copying files with Explorer matters more than ROM space.

### System calls

| Call | Change |
|------|--------|
| `FileExists`, `FileDelete`, `FileDir`, `FileStartSave`, `FileAppendStream`, `FileEndSave`, `FileStartLoad`, `FileNextStream`, `FileFormat` | **Identical**: same IDs, same registers, 256-byte pieces in `FileDataBuffer` |
| `FLAGS` bit 1 | "disk present" (was "EEPROM present") |
| New, added after the Float calls so no ID moves | `FileSize` (32-bit length in `TOP`); `FileLoad` (whole file to an address, the fast path); `DiskReadSector` / `DiskWriteSector` (raw 512-byte sector to a buffer, by 32-bit LBA) |
| Later, if wanted | Directories (`CD`, `MKDIR`), seek within a file |

Applets keep working unchanged as long as `FileDataBuffer` stays at `0x0A00`, pieces are at most
256 bytes, and `0x0B00` stays the entry point.

## 4. What else to keep or change

| Item | Recommendation |
|------|----------------|
| ACIA 6850, 57600 baud | Keep, same address |
| VIA 65C22 | Keep, same address. PB0/PB1 no longer carry the file system: all 16 GPIO pins become free (one could be card detect) |
| I2C | Keep the header and pull-ups for an RTC (DS3231 at `0x68`) or an OLED. The BIOS only needs I2C code if it gets clock calls (about 200 B) |
| 24AA512 | Remove |
| ROM | 8K at `0xE000`: enough with option A (about 1.3 KB spare) |
| RAM | 56K (128K SRAM, A16 tied low). One decoder image instead of three |
| Reset | DS1813 also resets the card |

### Clock: 8 or 14 MHz

| | 8 MHz | 14 MHz |
|---|---|---|
| RAM access needed | about 55 ns (today's AS6C1008-55 is fine) | about 25 ns: a fast 5 V SRAM (12-15 ns parts exist) |
| ROM | AT28C256-15 with 1 wait, or today's part as now | No 5 V parallel ROM is fast enough: ROM wait states (same RDY logic), or copy the ROM to RAM at boot |
| CF wait states | 3 | 6 |
| BIOS | as now (`CPU_8MHZ`) | needs a `CPU_14MHZ` build (VIA tick 14,000 cycles) |
| Gain | | up to 1.75x for work in RAM |

## 5. Emulator plan

1. **`CompactFlash`** (done as a prototype): task-file registers, a disk image of 512-byte
   sectors, IDENTIFY, READ / WRITE SECTORS (LBA, multi-sector), SET FEATURES 8-bit, errors
   (abort, sector not found), an optional busy time per sector, image load / save.
2. **`HopperSbc`**: a board option (rev 12 or next board). The next board maps the card at
   `0xE0`-`0xE7`, leaves out the EEPROM, wires card detect to a VIA pin, and offers 8 or 14 MHz.
3. **Wait states**: an extra-cycles count per CF access added in `HopperSbc.Step`, so benchmarks
   show real costs.
4. **IDE**: a "CF card image" file setting beside the EEPROM one; open / save images.
5. **Tests**:

| Test | Proves |
|------|--------|
| `CompactFlashTests` (exist, 10 tests) | Registers, 8-bit mode, multi-sector read / write, errors, busy, image round trip, the sector loop's cycle cost |
| `HopperSbcTests` for the next board | Decoding: CF at `0xE0`-`0xE7`, ACIA and VIA unchanged, `0xE8`-`0xEB` is RAM |
| `Bios.Tests` on the next board | Every file system test and applet test passes unchanged on CF; no-card and card-removed errors |
| `BenchmarkTests` on the next board | The load-time gains above, measured |
| (option B) FAT images | Images made by a C# FAT library read correctly by the BIOS, and the reverse |

## Decisions for the maintainer

| # | Decision | Options | Recommendation |
|---|----------|---------|----------------|
| D1 | Where the CF registers go | Zero page `0xE0`-`0xE7` (move CC's 8 bytes) / an I/O page such as `0xDF00` | **Zero page** |
| D2 | File system | A: today's design on CF / B: FAT16 / C: FAT16 subset | **A**, plus card images in the IDE |
| D3 | Decoder | 74HC688 + GAL22V10 / two GAL20V8 / ATF1504 CPLD | **74HC688 + GAL22V10** (fast grade), tested at 8 MHz first |
| D4 | CF timing | RDY wait states (spec-safe) / no waits (works with most cards) | **Wait states** (3 at 8 MHz) |
| D5 | Clock | 8 MHz / 14 MHz (fast SRAM, ROM waits or ROM copy) | **8 MHz first**, 14 MHz as a later step |
| D6 | Keep I2C | Header for RTC / OLED / remove | **Keep the header** |
| D7 | Fast program loader | Add `FileLoad` / keep the shell's piece-by-piece copy | **Add it** (halves load time again) |

## Open issues

- All CF figures are from the emulator; card access times and the wait-state logic need a
  breadboard test with real cards.
- The FAT16 / FAT32 byte counts are estimates.

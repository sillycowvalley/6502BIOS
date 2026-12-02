# Next board: CompactFlash, 16C550 UART, 14 MHz

Research for the next Hopper 6502 SBC. Nothing here is built yet, except a CompactFlash
register model in the emulator (`src/Hopper6502.Emu/CompactFlash.cs`, tested in
`tests/Hopper6502.Emu.Tests/CompactFlashTests.cs`). Figures marked *datasheet* come from
datasheet excerpts found by search (the datasheet sites could not be opened from here);
check them against the PDFs before the design is frozen.

## Recommendation

| | Recommendation |
|---|---|
| **Board** | **8 chips** (today: 10): W65C02S, fast 128K SRAM, 128K flash ROM, **ATF1504AS CPLD**, W65C22S VIA, **TL16C550C UART**, DS1813 reset, one CPU oscillator |
| **Glue** | All of it in the CPLD: address decode, chip selects, read / write strobes, wait states, IRQ combining |
| **Disk** | **CompactFlash** in 8-bit True IDE mode at 5 V, registers in zero page `0xE0`-`0xE7` (SD card is the close alternative: [section 8](#8-sd-card-instead-of-cf)) |
| **UART** | **TL16C550CN** (on hand): 16-byte FIFOs, automatic RTS/CTS, its own crystal (7.3728 MHz), 115200 baud |
| **Speed** | Loading `CC.COM`: **803 ms today, about 114 ms on CF** at 8 MHz (no API change); about 70 ms at 14 MHz |
| **Clock** | Bring up at **8 MHz**, then **14 MHz** with fast SRAM and 1 wait state on ROM |
| **File system** | **Option A**: today's simple file system on 512-byte sectors. Fits the 8K ROM with room to spare |
| **API** | Every existing system call stays identical; new calls are added at the end |
| **Keep** | VIA, I2C header (RTC, OLED). Drop the 24AA512 and the 6850 |
| **Memory** | 56K RAM, 8K ROM |

## Block diagram

```mermaid
flowchart LR
    OSC["Oscillator<br/>8 / 14 MHz"] --> CPLD
    CPU["W65C02S"] --- BUS(("Address / data bus"))
    BUS --- RAM["SRAM 128K, 15 ns<br/>(56K used)"]
    BUS --- ROM["Flash 128K, 45 ns<br/>8K at 0xE000"]
    BUS --- CF["CompactFlash<br/>0xE0-0xE7"]
    BUS --- UART["TL16C550C<br/>0xE8-0xEF<br/>7.3728 MHz crystal"]
    BUS --- VIA["W65C22S VIA<br/>0xF0-0xFF"]
    CPLD["ATF1504AS CPLD<br/>decode, strobes,<br/>wait states, IRQ"] -. selects, strobes .-> RAM & ROM & CF & UART & VIA
    CPLD -- "PHI2, RDY, /IRQ" --> CPU
    VIA --- I2C["I2C header<br/>RTC, OLED"]
    VIA --- CD["Card detect"]
    UART --- FTDI["FTDI serial<br/>115200, RTS/CTS"]
```

## Memory map

| Address | Today (rev 12, 56K image) | Next board |
|---------|---------------------------|------------|
| `0x0000`-`0x0058` | BIOS zero page | same |
| `0x0059`-`0x00DF` | Free for applets | same |
| `0x00E0`-`0x00E7` | Free for applets | **CompactFlash registers** |
| `0x00E8`-`0x00EB` | Free for applets | **UART registers 0-3** |
| `0x00EC`-`0x00ED` | ACIA | **UART registers 4-5** |
| `0x00EE`-`0x00EF` | Reserved | **UART registers 6-7** |
| `0x00F0`-`0x00FF` | VIA | same |
| `0x0100`-`0xDFFF` | RAM | same |
| `0xE000`-`0xFFFF` | ROM (8K) | same |

The I/O block is `0x00E0`-`0x00FF`: "A15-A8 low, A7-A5 high", then A4-A3 pick the device
(00 CF, 01 UART, 1x VIA). That is simpler than today's decode, which also needs A2.

Why zero page: the BIOS and applets already expect I/O there, a zero-page access is one cycle
faster (512 cycles a sector), and the VIA does not move.

**The one cost:** applets lose `0xE0`-`0xEB`. Only CC uses any of it: its peephole bytes at
`0xE0`-`0xE7` (`vzESlots` in `Applets/C/VCode.asm`). CC leaves `0xC5`-`0xCF` free; with
`vzESlots = 0xC8` all 78 BIOS tests (CC compiling and running its samples included) pass.
A one-line applet change, not yet made.

Alternative: an I/O page outside zero page (for example `0xDF00`). No applet changes, but
256 bytes less RAM and absolute addressing.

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
`0x01` (write `0x01` to `0xE1`, then `0xEF` to `0xE7`). The emulator's model enforces this:
without it an 8-bit host sees only every second byte.

## Chip count

ICs and oscillator cans. Sockets, crystals, resistors and capacitors are not counted.

| Configuration | Chips | List |
|---------------|------:|------|
| Today (rev 12) | **10** | CPU, SRAM, ROM, GAL, VIA, ACIA, 24AA512, DS1813, 2 oscillators |
| **Recommended: CPLD + CF + TL16C550C** | **8** | CPU, SRAM, flash, ATF1504AS, VIA, TL16C550C, DS1813, 1 oscillator |
| CPLD + SD (SPI in the CPLD) + TL16C550C | 10 | as above + 3.3 V regulator + 74LVC125 |
| GALs + CF + TL16C550C | 10 | CPU, SRAM, ROM, 2 x ATF22V10C, 74AC688, VIA, UART, DS1813, oscillator |
| GALs + SD (bit-banged on the VIA) + TL16C550C | 12 | as above + 3.3 V regulator + 74LVC125 |
| CPLD + CF, keep the 6850 | 9 | the 6850 needs its own oscillator can (the 16C550 takes a bare crystal) |

Why the CPLD: one 22V10 has 22 pins, and this decode needs about 15 inputs (A15-A3, PHI2, R/W)
and 9 outputs. A CPLD holds the decode, the wait-state counter, the strobes, the IRQ combining and
optionally an SPI shifter, with spare logic, and is reprogrammed in place over JTAG.

## 1. CF hardware on the 65C02 bus

### Connections

| CF pin | Signal | Connect to |
|--------|--------|------------|
| 9 | /OE (ATA SEL) | **GND**: selects True IDE mode at power-up |
| 7 | /CS0 | CPLD: low for `0x00E0`-`0x00E7` |
| 32 | /CS1 | +5 V (alternate status not used) |
| 20, 19, 18 | A0, A1, A2 | CPU A0, A1, A2 |
| 8, 10-17 | A3-A10 | GND |
| 34, 35 | /IORD, /IOWR | CPLD (strobes from the wait-state logic) |
| 36, 44 | /WE, /REG | +5 V |
| 41 | /RESET | Board /RES (from the DS1813) |
| 39 | CSEL | GND (master) |
| D0-D7 | Data | CPU data bus. D8-D15 not connected |
| 25, 26 | /CD2, /CD1 | 10k pull-up; /CD1 to a VIA pin (card detect) |
| 45 | /DASP | 470 R + LED to +5 V (activity light) |
| 46 | /PDIAG | 10k pull-up |
| 42, 37 | IORDY, INTRQ | Not used (10k pull-up on IORDY) |
| 13, 38 | VCC | +5 V, with 100 nF and 10 uF close to the socket |

### Bus timing

| | 8 MHz | 14 MHz | CF PIO mode 0 (8-bit) needs |
|---|---|---|---|
| CPU cycle | 125 ns | 71 ns | Cycle ≥ 600 ns |
| PHI2 high | 62 ns | 36 ns | /IORD, /IOWR low ≥ 290 ns |
| Address valid before PHI2 rises | about 30 ns | about 5 ns | Address setup ≥ 70 ns |

Strobes taken straight from PHI2 are about 5 times too short at 8 MHz. Many cards work anyway,
but it is outside the spec. The fix, all in the CPLD:

- **Wait states with RDY**: on a CF access hold RDY low for 3 cycles at 8 MHz, 6 at 14 MHz.
- **One strobe per access, from the CPLD's state machine**, not from PHI2. Start /IORD or /IOWR
  one cycle after the address is valid and hold it through the waits. A strobe that followed PHI2
  would pulse once per waited cycle and read the data register several times.
- The 600 ns cycle limit is met by the loop itself (11 cycles between data reads).
- Cost: 3 cycles a byte at 8 MHz, about 20% on a sector read. The figures below include it.
- Cards that report PIO mode 4 (IDENTIFY word 64) need fewer waits; the count could be a jumper.

### 3.3 V or 5 V

CompactFlash cards are specified for both 3.3 V and 5 V. Run the card at **5 V**: no level
shifters. Use real CF cards (industrial 1-8 GB); avoid SD-to-CF adapters.

### Reference designs (described, not copied)

- **RC2014 Compact Flash module**: CF on Z80 I/O ports, 8-bit True IDE, plain 74-series decode.
  The Z80's I/O cycle has a built-in wait state; the 65C02 needs RDY waits instead.
- **Planck 6502** (planck6502.com, 2023): a 65C02 expansion card with the CF in 8-bit mode on
  4 address lines, and the SET FEATURES `0x01` sequence at start-up.
- **6502.org forum designs**: CF and IDE on 6502 boards; 8-bit mode, /CS0 only, A0-A2 from
  the CPU, slower clocks or wait states.

## 2. Performance

The EEPROM figures are measured on the emulator (BIOS benchmarks, 8 MHz, cycles inside
`EEPROM.asm` counted separately). The CF figures use the measured cost of a sector loop on the
emulated 65C02 (`CompactFlashTests.SectorLoopCostsAboutFourteenCyclesPerByte`) plus the wait
states. The card's own access time is not included (card-dependent; to measure on hardware).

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

- **API unchanged**: `FileNextStream` still returns 256-byte pieces in `FileDataBuffer`, read
  straight from the CF data register (half a sector per call), and the shell copies them to `0x0B00`.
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
| Risk | Low: same code shape, same tests | Tight in 8K; corruption if power fails mid-write | Medium |

**ROM budget.** The BIOS uses 6,848 of 8,192 bytes today. Removing `EEPROM.asm` (434 B) and
`File.asm` (1,165 B) leaves about 2,940 B for a disk driver (about 250 B for CF, 500 B for SD)
and a file system. A fits easily. B fits only just with CF, and not with SD or FAT32, unless
`Float.asm` (1,153 B) left the ROM or the ROM grew to 16K. The B and C sizes are estimates.

**Recommendation: A**, with "open / save card image" added to the IDE. Choose B if copying
files with Explorer matters more than ROM space (more likely with SD cards, see section 8).

### System calls

| Call | Change |
|------|--------|
| `FileExists`, `FileDelete`, `FileDir`, `FileStartSave`, `FileAppendStream`, `FileEndSave`, `FileStartLoad`, `FileNextStream`, `FileFormat` | **Identical**: same IDs, same registers, 256-byte pieces in `FileDataBuffer` |
| `FLAGS` bit 1 | "disk present" (was "EEPROM present") |
| New, added after the Float calls so no ID moves | `FileSize` (32-bit length in `TOP`); `FileLoad` (whole file to an address, the fast path); `DiskReadSector` / `DiskWriteSector` (raw 512-byte sector by 32-bit LBA) |
| Later, if wanted | Directories (`CD`, `MKDIR`), seek within a file |

Applets keep working unchanged as long as `FileDataBuffer` stays at `0x0A00`, pieces are at most
256 bytes, and `0x0B00` stays the entry point.

## 4. What else to keep or change

| Item | Recommendation |
|------|----------------|
| UART | **TL16C550C** replaces the 6850 ([section 6](#6-uart-tl16c550c-or-pc16550d)) |
| VIA | Keep, same address; use the **W65C22S** (rated to 14 MHz). All 16 GPIO pins become free once PB0/PB1 no longer carry the file system (one becomes card detect) |
| I2C | Keep the header and pull-ups for an RTC (DS3231 at `0x68`) or an OLED. The BIOS needs I2C code only if it gets clock calls (about 200 B) |
| 24AA512 | Remove |
| ROM | 8K at `0xE000` from a 128K flash: enough with option A (about 1.3 KB spare) |
| RAM | 56K from a 128K SRAM (A16 tied low) |
| Reset | DS1813 also resets the card |

## 5. Emulator plan

1. **`CompactFlash`** (done as a prototype): task-file registers, a disk image of 512-byte
   sectors, IDENTIFY, READ / WRITE SECTORS (LBA, multi-sector), SET FEATURES 8-bit, errors,
   an optional busy time per sector, image load / save.
2. **`Uart16C550`** beside `Acia6850`: the 8 registers with the divisor latch, 16-byte FIFOs and
   trigger levels, the interrupt priorities (line status, data ready, character timeout, transmit
   empty), automatic RTS/CTS (the host side stops sending while RTS is off, as today's XOFF hold
   does), and a byte time from the crystal and divisor.
3. **`HopperSbc`**: a board option (rev 12 or next board). The next board maps CF at `0xE0`, the
   UART at `0xE8`, leaves out the EEPROM and ACIA, wires card detect to a VIA pin, takes 8 or
   14 MHz (`ClockHz` exists already).
4. **Wait states**: `HopperSbc.Read` / `Write` count the extra cycles of each slow access (ROM,
   CF, UART, VIA, per the CPLD's table) and `Step` adds them, so benchmarks show real costs.
5. **IDE**: a "card image" file setting beside the EEPROM one; open / save images.
6. **Tests**:

| Test | Proves |
|------|--------|
| `CompactFlashTests` (exist, 10 tests) | Registers, 8-bit mode, multi-sector read / write, errors, busy, image round trip, the sector loop's cycle cost |
| `Uart16C550Tests` | Divisor latch, FIFOs, overrun, interrupt priorities, character timeout, auto RTS/CTS |
| `HopperSbcTests` for the next board | Decoding: CF, UART and VIA addresses; wait-state cycle counts |
| `Bios.Tests` on the next board | Every file system, shell and applet test passes unchanged on CF and the 16C550, at 8 and 14 MHz |
| `BenchmarkTests` on the next board | The load-time gains above, measured |

## 6. UART: TL16C550C or PC16550D

Both are on hand (40-pin DIP). Both are 16550s: 8 registers on A0-A2, 16-byte transmit and
receive FIFOs, receive interrupt at 1, 4, 8 or 14 bytes, a baud divisor, an on-chip crystal
oscillator, and asynchronous /RD and /WR strobes (no bus clock, unlike the 6850).

| | **TL16C550CN** (TI) | PC16550DN (National) |
|---|---|---|
| Supply | 5 V or 3.3 V | 5 V |
| /RD, /WR strobe (min) | 40 ns *datasheet* | RD 125 ns, WR 100 ns *datasheet* |
| Read / write cycle (min) | 87 ns *datasheet* | longer (address setup 60 ns *datasheet*) |
| Wait states at 8 MHz | 0 to 1 | 2 |
| Wait states at 14 MHz | 1 | 3 to 4 |
| Clock input (max) | 16 MHz at 5 V (1 Mbaud) *datasheet* | to check in the datasheet; 7.3728 MHz is well within it |
| **Auto RTS/CTS** | **Yes**: MCR bit 5 (AFE) with bit 1 *datasheet* | **No** (MCR bit 5 has no function on the original 16550) |
| FIFOs | 16 bytes each way | 16 bytes each way |

**Pick the TL16C550C**: shorter strobes (one wait at 14 MHz instead of three or four), and
automatic RTS/CTS, so the FTDI cable stops sending in hardware the moment the receive FIFO
reaches its trigger level. That makes fast HEX uploads safe without XON/XOFF. Your reading of
the autoflow difference is right.

Why not keep the 6850: its bus interface runs from PHI2 itself (the 68B50 is a 2 MHz part,
already outside its rating at 8 MHz). Wait states do not help, because PHI2 keeps running at full
speed while RDY is low. At 14 MHz it would need its own slow bus clock from the CPLD. The 16550's
strobes come from the CPLD's state machine like the CF's, so one mechanism serves both.

### Crystal and baud rate

| UART crystal | Divisor for 57600 | for 115200 | Fastest |
|--------------|------------------:|-----------:|--------:|
| 1.8432 MHz | 2 | 1 | 115200 |
| **7.3728 MHz** | 8 | 4 | 460800 |
| 14.7456 MHz | 16 | 8 | 921600 |

- **Recommended: a 7.3728 MHz crystal on the UART's XIN/XOUT** (two small capacitors, no
  oscillator can). It gives 115200 now and 230400 or 460800 later, which FTDI cables support.
- **Can one oscillator serve both CPU and UART?** Yes, but it saves no chip: the 16550 takes a
  bare crystal, which the chip count does not include. The shared choices are poor: 14.7456 MHz
  is 5% above the W65C02S's 14 MHz rating, and 7.3728 MHz makes the CPU 8% slower than today.
  Keep them separate.

### Interrupts

The 16550's interrupt output is active high and the W65C22S's IRQ output is push-pull, so
neither can share a wired-OR line. The CPLD combines them into the CPU's /IRQ (no extra chip).

### BIOS changes

| Where | Change |
|-------|--------|
| `AssemblerOptions` | A next-board define set: `UART_16C550` instead of `ACIA_6850`, `CPU_14MHZ` or `CPU_8MHZ` |
| `BIOS/Serial.asm` | New init (divisor, 8N1, FIFOs on with trigger at 8, auto RTS/CTS on, receive interrupt), an ISR that drains the FIFO while LSR says data ready, transmit that waits for LSR "transmitter empty" and can then send up to 16 bytes. About the size of today's 173 B |
| XON/XOFF | Keep as an option for terminals without RTS/CTS |
| HEX upload | At 115200 a character arrives every 694 cycles (8 MHz): enough for the BIOS, and a CF write is far shorter than an EEPROM write cycle |

## 7. Running at 14 MHz

At 14 MHz a cycle is 71 ns, PHI2 is high for about 35 ns, and the W65C02S puts the address out
up to about 30 ns after PHI2 falls (*datasheet*). What is left for each part:

### Memory

| | Budget at 8 MHz | Budget at 14 MHz | Part |
|---|---|---|---|
| SRAM read (cycle − address delay − data setup 10 ns − decode) | about 70 ns | about **20 ns** | 15 ns 128K SRAM (AS7C1024B-15, IS61C1024AL-12; SOJ-32, needs an SMD footprint or an adapter). Today's 55 ns AS6C1008 fails |
| SRAM write (data valid about 25 ns after PHI2 rises) | ample | about 10 ns of data setup | 15 ns SRAM (data setup about 8 ns) |
| ROM, no wait | about 70 ns | about 20 ns | no 5 V flash or EEPROM is that fast |
| ROM, 1 wait | | about **90 ns** | SST39SF010A-45 or -55 (128K flash, DIP-32), 1 wait state |

| ROM approach | Speed | Chips | Notes |
|--------------|-------|------:|-------|
| **1 wait state on ROM** | BIOS code about 30-40% slower than RAM code | 0 extra | Simplest: the same wait-state logic as CF and UART |
| Copy ROM to RAM at boot ("shadow") | BIOS at full speed | 0 extra (in the CPLD) | The CPLD needs a bit that switches the ROM out after the copy; about 30 bytes of boot code. A later step |
| Fast flash, no waits | full speed | 0 | No suitable 5 V part |

### Decode

| Decoder | Delay | Fits at 14 MHz? |
|---------|-------|-----------------|
| ATF1504AS-7 / -10 CPLD | 7.5 / 10 ns | **Yes**, with 15 ns SRAM |
| ATF22V10C-7 + 74AC688 | 7.5 + about 7 ns | Only just (needs 12 ns SRAM); two GALs needed anyway |
| ATF16V8B-15 / 74HC688 | 15 / about 20 ns | No |

### Slow peripherals

| Part | At 14 MHz | Wait states |
|------|-----------|-------------|
| W65C22S VIA | Rated to 14 MHz, but needs its chip select about 10 ns before PHI2 rises, and the address is valid only about 5 ns before it | Plan 1 (set in the CPLD; 0 if the board proves it works) |
| TL16C550C | 40 ns strobe | 1 |
| CompactFlash | PIO mode 0 | 6 |
| ROM (45-55 ns flash) | | 1 |
| SRAM (15 ns) | | 0 |

Ways to slow an access down:

| Method | Chips | Verdict |
|--------|------:|---------|
| **RDY wait states** from a counter in the CPLD, one count per device | 0 extra | **Recommended**. The W65C02S holds the bus while RDY is low |
| Clock stretching (hold PHI2 high longer during a slow access) | 0 (in the CPLD) | Works, but the clock path gets fiddly; harder to get glitch-free |
| A slower derived clock for the peripherals | 0-1 | Only the 6850 needs it; not needed with the 16550 |

### BIOS at 14 MHz

| Item | Change |
|------|--------|
| Timer tick | VIA timer 14,000 cycles = 1 ms: a `CPU_14MHZ` define beside `CPU_8MHZ` |
| I2C | Today's SCL high time is at least 8 cycles (1 us at 8 MHz). At 14 MHz that is 0.57 us, just under the 0.6 us of 400 kHz parts: add a `NOP` under `CPU_14MHZ` |
| One image for both clocks (option) | Measure the clock at boot: send a byte in the 16550's loopback mode and count cycles until it is done (10 bits at a known baud), then set the timer. No define needed |
| UART | The baud rate comes from the UART's own crystal, so it does not change with the CPU clock |

### Clock source

| Option | Chips | Notes |
|--------|------:|-------|
| **14 MHz oscillator into the CPLD; a jumper divides by 2 (7 MHz) for bring-up** | 1 | Read the jumper only at reset (switching a running clock glitches) |
| Socketed oscillator, swap 8 and 14 MHz cans | 1 | Simple; also fine |

### Recommended path

1. **Bring-up at 8 MHz** (or 7 MHz from the jumper): CPLD, 15 ns SRAM, 45 ns flash, W65C22S,
   TL16C550C, CF. All waits enabled (ROM 1, VIA 1, UART 1, CF 3).
2. Run the BIOS tests on the board; then remove waits that prove unnecessary (VIA, UART at 8 MHz).
3. **Switch to 14 MHz** (CF 6 waits), build with `CPU_14MHZ` or the clock measurement.
4. Later: copy ROM to RAM at boot, so the BIOS runs without the ROM wait.

| Risk | Mitigation |
|------|------------|
| 15 ns 5 V SRAM only in SOJ | SMD footprint on the board, or a SOJ-to-DIP adapter |
| W65C22S chip-select setup at 14 MHz | 1 wait state, removable |
| CPLD programming needs a JTAG cable | ATF1504AS has a JTAG header in circuit; Microchip's Windows tools (WinCUPL, ATMISP) |
| Board layout at 14 MHz | Short traces, ground plane, decoupling at every chip |

### Parts for the recommended board

| Part | Qty | Use |
|------|-----|-----|
| W65C02S6TPG-14 | 1 | CPU |
| AS7C1024B-15 (or IS61C1024AL-12), 128K x 8, 5 V | 1 | RAM |
| SST39SF010A-45 (or -55), 128K x 8 flash | 1 | ROM |
| ATF1504AS-7 (or -10), PLCC-44 + socket + JTAG header | 1 | All glue logic |
| W65C22S6TPG-14 | 1 | VIA |
| TL16C550CN + 7.3728 MHz crystal + 2 caps | 1 | UART |
| DS1813-5 | 1 | Reset |
| 14 MHz oscillator (DIP-14 or DIP-8 can) | 1 | Clock |
| CompactFlash socket, 50-pin | 1 | Disk (or a 40-pin IDE header plus a CF-to-IDE adapter) |
| LED + 470 R, 10k x 4, decoupling | | Card activity, pull-ups |

## 8. SD card instead of CF

An SD card in SPI mode needs only 4 signals (CS, SCK, MOSI, MISO), but it is a 3.3 V part and
the 65C02 has no SPI hardware.

### SPI options

Cycles per byte are estimates from the loop shapes; a 512-byte sector adds about 3,000 cycles
of commands and polling.

| SPI option | Extra chips | Cycles / byte | One sector | `CC.COM` load, 8 MHz | at 14 MHz |
|------------|------:|------:|------:|------:|------:|
| Today: I2C EEPROM | | 242 | about 124,000 (2 x 256 B) | 803 ms | |
| Bit-banged on a VIA port (unrolled: write port, read port, rotate) | 0 | about 140 | about 75,000 | about 510 ms | about 290 ms |
| VIA shift register for output + 74HC595 to catch MISO | 1 | about 28 | about 17,000 | about 160 ms | about 90 ms |
| **SPI shifter in the CPLD** (in the style of Daryl Rictor's 65SPI) | 0 | about 20 | about 13,000 | about 140 ms | about 80 ms |
| CompactFlash, for comparison | 0 | 17 (3 waits) | 8,700 | 114 ms | about 70 ms |

- The shift-register trick: the VIA shifts a byte out on CB2 with CB1 as the clock; a 74HC595
  clocked by CB1 shifts MISO in, and the BIOS reads it on port A. The VIA's clock idles high
  (SPI mode 3); SD cards specify mode 0, though most work in mode 3. A risk to test.
- The CPLD shifter: write a byte to an SPI data register; the CPLD clocks 8 bits at PHI2 speed
  and the BIOS reads the result. It needs a slow mode (400 kHz or less) for card start-up.
- Bit-banging runs at about 500 kHz at 8 MHz; port A should carry it, so it never disturbs I2C
  on PB0/PB1.

### 5 V and 3.3 V

| Need | Part | Notes |
|------|------|-------|
| 3.3 V supply | LDO regulator, 200 mA or more (MCP1700 is too small; AP2112K-3.3 or LD1117-3.3) | Cards draw 100 mA or more in bursts |
| 5 V to 3.3 V (CS, SCK, MOSI) | 74LVC125 (5 V-tolerant inputs) | A resistor divider is too slow and fragile at MHz speeds |
| 3.3 V to 5 V (MISO) | Direct into the CPLD or a 74HCT gate (TTL thresholds accept 3.3 V) | Through a buffer enabled by CS, MISO is released when the card is not selected |
| Ready-made 5 V microSD modules | Regulator + 74LVC125 on a small board | Many tie the MISO buffer's enable to ground, so MISO is never released: fine as the only SPI device, but it breaks a shared SPI bus |

### Card start-up and driver size

| Step | |
|------|---|
| 1 | At 400 kHz or less: 74+ clocks with CS high, then CMD0 (go idle) |
| 2 | CMD8 (0x1AA): tells version 2 cards (SDHC/SDXC) from old ones |
| 3 | ACMD41 (CMD55 + CMD41, HCS set), repeated until ready (up to about 1 s) |
| 4 | CMD58: read OCR; the CCS bit says block addressing (SDHC/SDXC) or byte addressing (old SDSC, then CMD16 sets 512) |
| 5 | Full speed. CMD17 / CMD24 read / write one block: wait for the `0xFE` data token, 512 bytes, 2 CRC bytes, then (write) the data response and the busy wait |

| Driver | ROM (estimate) |
|--------|---------------:|
| CF (SET FEATURES, read / write sectors, status checks) | about 250 B |
| SD (SPI byte, start-up, read / write block, tokens, timeouts) | about 450-550 B |

**FAT matters more for SD**: people expect to take a microSD card out and read it on a PC. With
option A the IDE's card-image route still works, but FAT16 (option B) would be the natural
choice with SD, and is tight in 8K.

### CF or SD

| | CompactFlash | SD (SPI in the CPLD) |
|---|---|---|
| Extra chips | **0** | 2 (regulator, 74LVC125) |
| Cards | Getting rarer; industrial cards still sold, pricier | **Everywhere, cheap** |
| PC readers | USB CF readers still sold | Built into many PCs |
| Speed (CC.COM, 8 MHz) | **114 ms** | about 140 ms |
| Voltage | **5 V, direct** | 3.3 V: regulator and level shifting |
| BIOS driver | **about 250 B** | about 450-550 B |
| Decode | 8 bytes of I/O, strobes and waits in the CPLD | 2-4 bytes of I/O, a shifter in the CPLD (about 16 macrocells) |
| VIA / I2C | Card detect on one VIA pin | Card detect on one VIA pin (bit-bang option uses 4 port A pins) |
| Start-up | One SET FEATURES | CMD0 / CMD8 / ACMD41 / CMD58 at 400 kHz, up to 1 s |
| Board space | Large 50-pin socket | Small microSD socket |
| Emulator | `CompactFlash` (exists) | An `SdCardSpi` model: SPI byte exchange, the command state machine, R1 / R3 / R7 responses, data tokens, block or byte addressing |

**Recommendation: CF** for the fewest chips, 5 V, the smallest and simplest driver, and the
fastest loads. **Choose SD** if card availability and cost over the board's life matter more; with
the CPLD it costs 2 small chips and about 300 bytes of ROM, and is nearly as fast.

## Decisions for the maintainer

| # | Decision | Options | Recommendation |
|---|----------|---------|----------------|
| D1 | Disk | CompactFlash / SD card (SPI in the CPLD) / SD (bit-banged on the VIA) | **CF** (SD if availability matters most) |
| D2 | Glue logic | ATF1504AS CPLD / two GALs + 74AC688 | **CPLD** (8 chips instead of 10; fits 14 MHz) |
| D3 | UART | TL16C550C / PC16550D / keep the 6850 | **TL16C550C**, 7.3728 MHz crystal, 115200 with RTS/CTS |
| D4 | Where I/O goes | Zero page `0xE0`-`0xFF` (move CC's 8 bytes) / an I/O page such as `0xDF00` | **Zero page** |
| D5 | File system | A: today's design on the card / B: FAT16 / C: FAT16 subset | **A**, plus card images in the IDE (B if SD) |
| D6 | Clock | 8 MHz / 14 MHz | **8 MHz bring-up, then 14 MHz** |
| D7 | ROM at 14 MHz | 1 wait state / copy to RAM at boot | **Wait state first**, copy later |
| D8 | Clock in the BIOS | `CPU_14MHZ` define / measure at boot | **Define** first; measuring is a nice later step |
| D9 | Keep I2C | Header for RTC / OLED / remove | **Keep the header** |
| D10 | Fast program loader | Add `FileLoad` / keep the piece-by-piece copy | **Add it** |

## Open issues

- All disk figures are from the emulator or estimates; card access times, the wait-state logic
  and the 14 MHz margins need a breadboard test.
- UART and W65C02S timing figures come from datasheet excerpts; check them against the PDFs.
- The FAT, SD driver and SPI cycle figures are estimates.

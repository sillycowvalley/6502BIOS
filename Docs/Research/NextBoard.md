# Next board: CompactFlash, 16C550 UART, faster clock

Research for the next Hopper 6502 SBC (v2). The board itself is not built yet; the emulator
models it (`HopperSbcV2`) and the BIOS runs on it (`BIOS/BIOS.asm` built with `UART_16C550`,
[BIOS.md](../BIOS.md), section "BIOS work list" below). Figures marked *datasheet* come from
datasheet excerpts found by search (the datasheet sites could not be opened from here);
check them against the PDFs before the design is frozen.

**Superseded in part:** the board is now the 3.3 V, 8 MHz, all-SMD design in
[Board3V3.md](Board3V3.md). The table below is current; the sections after it describe the
14 MHz 5 V design (two GALs, CY7C199s, AT28C64B) and keep its reasons (CompactFlash, the 16550,
the BIOS copied to RAM, the file system), which still hold.

## Decided

| Decision | Choice |
|----------|--------|
| Disk | **CompactFlash**, 8-bit True IDE mode, in an SMD socket on the board (3.3 V) |
| UART | **TL16C550CFNR** (PLCC-44), 7.3728 MHz crystal |
| Assembly | **JLCPCB, all SMD, 3.3 V, 8 MHz** ([Board3V3.md](Board3V3.md)); the 14 MHz 5 V design below is superseded |
| ROM part | **SST39VF040** flash, 512K, in a PLCC-32 socket; the BIOS can rewrite it |
| I/O | Stays in **zero page** (`0xE0`-`0xFF`) |
| ROM | **Copied to RAM at boot** |
| I2C | Header kept (RTC, OLED); 24AA512 removed |
| Glue logic | **One ATF1504ASV-15 CPLD** (3.3 V, TQFP-100), or discrete 74LVC ([Board3V3.md](Board3V3.md)) |
| Clock | **8 MHz** (the W65C02S at 3.3 V; [Board3V3.md](Board3V3.md)) |
| RAM | **One IS61WV5128-10** (512K x 8, 3.3 V), banked through an 8K window ([Board3V3.md](Board3V3.md)) |
| Clock in the BIOS | `CPU_8MHZ` (a `CPU_14MHZ` build remains in `Time.asm`) |
| `FileLoad` | Added (section 5) |
| File system | **Linked chain**: today's design extended (section 3) |
| Serial | **115200 baud with RTS/CTS** (TL16C550C automatic flow control) |

## Recommendation

| | Recommendation |
|---|---|
| **Board** | **10 chips** (as today): W65C02S, **2 x CY7C199-15**, **AT28C64B-15** ROM, **2 x GAL22V10D-7LP**, W65C22S VIA, TL16C550CN, DS1813, oscillator |
| **Clock** | **14 MHz**: the 15 ns RAM has about 9 ns to spare. Bring-up with an 8 MHz oscillator in the same socket |
| **ROM** | Copied to RAM at boot, so ROM speed stops mattering; 2 waits on ROM (1 at 8 MHz), only during the copy |
| **Speed** | Loading `CC.COM`: **803 ms today**, **about 39 ms with `FileLoad` at 14 MHz** (59 ms at 8 MHz) |
| **File system** | Today's design extended: 512-byte sectors, 16-bit sector numbers (32 MB), 24-bit lengths, 256 files |
| **API** | Every existing system call stays identical; new calls after `ArgGet` |
| **Memory** | 56K RAM for programs, BIOS in RAM at `0xE000`-`0xFFFF` (write-protected) |

## Block diagram

```mermaid
flowchart LR
    OSC["Oscillator<br/>14 MHz"] --> CPU
    CPU["W65C02S"] --- BUS(("Address / data bus"))
    BUS --- RAM["2 x CY7C199-15<br/>32K + 32K"]
    BUS --- ROM["28C64 ROM 8K<br/>copied at boot"]
    BUS --- CF["CompactFlash<br/>0xE0-0xE7"]
    BUS --- UART["TL16C550C<br/>0xE8-0xEF<br/>1.8432 MHz crystal"]
    BUS --- VIA["W65C22S VIA<br/>0xF0-0xFF"]
    G1["GAL 1: decode<br/>RAM, ROM, I/O selects"] -. selects .-> RAM & ROM & UART & VIA & CF
    G1 --> G2["GAL 2: strobes,<br/>wait states, IRQ"]
    G2 -. "/RD /WR strobes" .-> CF & UART
    G2 -- "RDY, /IRQ" --> CPU
    VIA -- "PB7: ROM off" --> G1
    VIA --- I2C["I2C header"]
    UART --- FTDI["FTDI serial<br/>115200, RTS/CTS"]
```

## Memory map

| Address | Today (rev 12, 56K image) | Next board |
|---------|---------------------------|------------|
| `0x0000`-`0x0058` | BIOS zero page | same |
| `0x0059`-`0x00DF` | Free for applets | same |
| `0x00E0`-`0x00E7` | Free for applets | **CompactFlash** |
| `0x00E8`-`0x00EF` | Free for applets, ACIA at `0xEC` | **UART** (8 registers) |
| `0x00F0`-`0x00FF` | VIA | same |
| `0x0100`-`0x7FFF` | RAM | RAM, **chip 1** (`/RAMLO`) |
| `0x8000`-`0xDFFF` | RAM | RAM, **chip 2** (`/RAMHI`) |
| `0xE000`-`0xFFFF` | ROM (8K) | ROM at reset, then the **BIOS's RAM copy** in chip 2 (write-protected) |

The I/O block is "A15-A8 low, A7-A5 high"; A4 picks VIA (1) or CF / UART (0), A3 picks UART (1)
or CF (0). Applets lose `0xE0`-`0xEB`; only CC uses any of it (`vzESlots` in
`Applets/C/VCode.asm`), now moved to `vzESlots = 0xC8`.

CF registers: `0xE0` data, `0xE1` error / feature, `0xE2` sector count, `0xE3`-`0xE5` LBA 0-23,
`0xE6` device (bit 6 LBA, bits 0-3 LBA 24-27), `0xE7` status / command. The BIOS must first send
SET FEATURES `0x01` (8-bit mode); the emulator's model loses every second byte without it.

## Chip count

ICs and oscillator cans. Sockets, crystals, resistors and capacitors are not counted.

| Configuration | Chips | List |
|---------------|------:|------|
| Today (rev 12) | 10 | CPU, SRAM, ROM, GAL, VIA, ACIA, 24AA512, DS1813, 2 oscillators |
| **Recommended: 14 MHz board** | **10** | CPU, 2 x CY7C199-15, AT28C64B-15, 2 GALs, W65C22S, TL16C550CN, DS1813, oscillator |
| 8 MHz board with one AS6C1008-55 | 9 | one 55 ns 128K SRAM instead of the two CY7C199 |
| Divide-by-2 jumper for bring-up | +1 | Needs a flip-flop (74AC74): neither GAL has a free clock input and pins for it. Swapping the oscillator can for an 8 MHz one costs no chip |
| With a 74AC688 for A15-A8 | +1 | Not needed: GAL 1 takes A15-A4 directly |

## Parts list

| Part | Qty | Use |
|------|----:|-----|
| W65C02S6TPG-14 | 1 | CPU |
| CY7C199-15PC (32K x 8, 15 ns, DIP-28) | 2 | RAM: `0x0000`-`0x7FFF`, `0x8000`-`0xFFFF` |
| AT28C64B-15 (8K x 8 EEPROM, 150 ns, DIP-28) | 1 | ROM, copied to RAM at start-up |
| GAL22V10D-7LP | 2 | Decode; strobes, wait states, IRQ |
| W65C22S6TPG-14 | 1 | VIA |
| TL16C550CN + 1.8432 MHz crystal + 2 x 15 pF | 1 | UART |
| DS1813-5 | 1 | Reset |
| 14 MHz oscillator (DIP-14 can, socketed) + an 8 MHz can for bring-up | 1 | Clock |
| CF-to-IDE-44 adapter on a 2 mm 2 x 22 right-angle header | 1 | Disk |
| Jumper | 1 | `FAST` (GAL 2 wait counts for 14 MHz; safe to leave fitted at 8 MHz) |
| 10k x 6, 3k3 x 1, 470 R + LED | | Pull-ups (CF, PB7 pull-down, RDY), activity light |
| 100 nF per chip, 10 uF bulk | | Decoupling |

## 1. Glue logic with two GAL22V10D-7LP

A 22V10 has 22 signal pins: 12 inputs and 10 pins that are either outputs or inputs. The whole
decode needs about 15 inputs and 13 outputs, so it splits in two: GAL 1 decodes addresses
(combinatorial only), GAL 2 makes the strobes and wait states (registered, clocked by PHI2 on pin 1).

The equations of record, with their fuse maps and the board they run in, are in
[Boards/HopperSBCv2](../../Boards/HopperSBCv2/HopperSBCv2.md) (`GAL/HSBC2_DEC.PLD`,
`GAL/HSBC2_STB.PLD`); this section gives the shape and the reasons.

### GAL 1: decode

| Pins | Signals |
|------|---------|
| Inputs (14) | A15-A5, R/W, PHI2, `ROMOFF` (VIA PB7) |
| Outputs (7) | `/IOBLK`, `/ROMCE`, `/RAMLO`, `/RAMHI`, `/MWR`, `/MRD` (the RAMs' `/OE`), `/SLOW` (wait states wanted) |
| Used | 21 of 22 |

- `/IOBLK` = `0x00E0`-`0x00FF`; `/ROMCE` = a read of `0xE000`-`0xFFFF` while ROMOFF is low;
  `/RAMLO` and `/RAMHI` split the RAM at A15, `/RAMHI` off under ROM reads; `/SLOW` = `/IOBLK` or
  `/ROMCE`.
- **Only `/MWR` is qualified with PHI2** (and blocked at `0xE000`-`0xFFFF` once ROMOFF is high:
  the BIOS copy is write-protected). RAM chip selects and output enables come from the address
  alone; qualifying them with PHI2 would leave the RAM only about 10 ns at 14 MHz.

### GAL 2: wait counter, strobes, IRQ

| Pins | Signals |
|------|---------|
| Inputs (10) | PHI2 (clock pin), R/W, A3, A4, `/IOBLK`, `/ROMCE`, `/SLOW`, `FAST` jumper, VIA IRQ, UART INT |
| Outputs (10) | counter Q0-Q2, `RDY`, `/IORD`, `/IOWR`, `/ROMOE`, `/VIACS`, `/IRQ`, `PHI2D` (PHI2 one GAL delay later) |
| Used | 22 of 22 (two inputs spare, tied low) |

- **The counter** counts PHI2 rises during a slow cycle, in Gray code (one bit changes per step,
  so no strobe decoded from it glitches), loads a per-device start value on the first rise it
  counts, releases RDY at 7, and clears on the next rise, so back-to-back slow cycles (ROM
  fetches during the copy) each wait afresh.
- **The first rise is a race at 14 MHz**: `/SLOW` reaches GAL 2 at 37.5 ns, PHI2 rises at
  35.7 ns. A fast GAL counts that rise, a slow one waits for the next, so each device gets one of
  two wait counts; every strobe starts at the second rise counted, which keeps the CF's 70 ns of
  `/CS0` set-up on any part.
- **One strobe pair for CF and UART**: the CF's `/CS0` and the UART's `CS0` are A3, so A3 picks
  which answers `/IORD` and `/IOWR`. Reads end one GAL delay after PHI2 falls (the CPU's data
  hold); writes end at the rise into DONE, half a cycle before the end (data hold for the CF).
- **The ROM's `/OE` ends at PHI2's fall**: the AT28C64B floats within 50 ns (tDF), so it is off
  the bus before a RAM read in the next cycle is sampled. With `/OE` = not R/W it would still
  drive 16 ns past that sample.
- **The VIA's select comes from GAL 2**, only in the waited phases: decoded from the address it
  would linger 1.8 ns past the next cycle's PHI2 rise, and the VIA, which acts on every PHI2 high,
  would read a register in the next cycle and fight the RAM.
- **RDY** is driven by GAL 2 only during a slow cycle; the 3k3 pull-up holds it otherwise, so
  `WAI` can pull it low. Driven, it rises at once (a pull-up alone takes about 40 ns, too slow at
  14 MHz).

### Timing at each clock

W65C02S figures at 5 V (*datasheet*): address valid 30 ns after PHI2 falls (tADS), read data needed
10 ns before PHI2 falls (tDSR), write data valid 25 ns after PHI2 rises (tMDS). GAL: 7.5 ns.

| | 8 MHz | 10 MHz | 12 MHz | 14 MHz |
|---|---:|---:|---:|---:|
| Cycle / PHI2 high | 125 / 62 ns | 100 / 50 ns | 83 / 42 ns | 71 / 36 ns |
| SRAM read time available (cycle − 30 − 7.5 − 10) | 77 ns | 52 ns | 36 ns | 24 ns |
| 55 ns SRAM | **OK** | no | no | no |
| 25 ns SRAM | OK | OK | OK | no |
| 15-20 ns SRAM | OK | OK | OK | **OK** (4-9 ns margin) |
| VIA chip select before PHI2 rises (needs about 10 ns, *datasheet*) | 25 ns | 12 ns | 4 ns: 1 wait | none: 1 wait |
| SRAM write: data before `/MWR` ends | 45 ns | 32 ns | 24 ns | 18 ns |
| RDY setup | ample | ample | ample | 16 ns |

### 14 MHz with the CY7C199-15

CY7C199-15 figures (*datasheet*, to check): access 15 ns, write pulse (tPWE) 10 ns, data setup
(tSD) 8 ns, data hold (tHD) 0, address setup and hold 0.

| Check at 14 MHz (71.4 ns cycle, PHI2 high 35.7 ns) | Have | Need | Margin |
|---|---:|---:|---:|
| Read through the chip select: 30 + 7.5 + 15 + 10 | 62.5 ns | ≤ 71.4 | **8.9 ns** |
| Read through the address lines: 30 + 15 + 10 | 55 ns | ≤ 71.4 | 16.4 ns |
| Write pulse: `/MWR` = PHI2 and not R/W, about PHI2 high | 35.7 ns | ≥ 10 (tPWE) | 25.7 ns |
| Data setup before `/MWR` ends: 35.7 + 7.5 − 25 | 18.2 ns | ≥ 8 (tSD) | 10.2 ns |
| Data hold after `/MWR` ends: CPU holds 10, `/MWR` ends 7.5 after PHI2 | 2.5 ns | ≥ 0 (tHD) | 2.5 ns |
| Address setup before `/MWR` starts: 35.7 + 7.5 − 30 | 13.2 ns | ≥ 0 | 13.2 ns |
| Address hold after `/MWR` ends | 2.5 ns | ≥ 0 | 2.5 ns |

The holds are thin but positive, and a GAL is usually faster than its 7.5 ns maximum, which only
lengthens them. An oscillator with a poor duty cycle (45%) shortens PHI2 high to 32 ns: still fine.

### Wait states at 14 MHz

Measured on the captured board in TTLSim. Two figures: one fewer when GAL 2 sees the cycle's first
PHI2 rise (always at 8 MHz; at 14 MHz only with fast GALs), the higher one for a slow cycle right
after another (back to back) and at 14 MHz at the slowest corner. Both are safe:

| Device | Waits (`FAST` fitted) | Waits at 8 MHz (`FAST` open) | Why |
|--------|---------------------:|-----------------------------:|-----|
| RAM (CY7C199-15) | 0 | 0 | 3.9 ns to spare in the simulation |
| CompactFlash | 6 or 7 | 4 or 5 | PIO mode 0: strobe ≥ 290 ns (357 ns at 14 MHz) |
| TL16C550C | 2 or 3 | 2 or 3 | strobe ≥ 40 ns, starting at the second rise counted |
| W65C22S | 1 or 2 | 1 or 2 | its select is set up a whole cycle before the PHI2 rise it acts on |
| ROM (only during the copy at start-up) | 2 or 3 | 1 or 2 | AT28C64B-15: 150 ns access |

The 14 MHz counts are also safe at 8 MHz (only slower), so the jumper can simply stay fitted.

## 2. Highest clock with cheap DIP parts

The ROM is copied to RAM at start-up, so **the SRAM alone sets the clock**; the I/O chips get
wait states. The time a part gets with no wait state:
**cycle = 30 (address) + 7.5 (GAL, chip select) + access time + 10 (CPU setup)**.

### SRAM sets the clock

| SRAM (DIP) | Access | Highest clock | With margin | Chips |
|------------|-------:|--------------:|------------:|------:|
| AS6C1008-55 (128K) | 55 ns | 9.7 MHz | 8 MHz | 1 |
| Two AS6C62256-55 (32K) | 55 ns | 9.7 MHz | 8 MHz | 2 (no gain over the 128K part) |
| Two 25 ns 32K (CY7C199-25PC and similar) | 25 ns | 13.8 MHz | **12 MHz** | 2 |
| **Two CY7C199-15** (chosen; IS61C256AH-15N and AS7C256A-15PCN are equivalents) | 15 ns | 14 MHz (CPU limit) | **14 MHz** | 2 |

No 128K DIP SRAM faster than 55 ns is made, so above 8 MHz in DIP means two 32K chips. The
maintainer can source the CY7C199-15, so the board runs at **14 MHz**.

### I/O wait states at each clock

| Clock | CF | UART | VIA |
|------:|---:|-----:|----:|
| 8 MHz | 3 | 1 | 0 |
| 12 MHz | 5 | 1 | 1 |
| 14 MHz | 6 | 1 | 1 |

The VIA needs its wait above about 10.5 MHz (chip-select setup). These are the least each part
needs; GAL 2's counts (Wait states at 14 MHz, above) are what the board has.

### The ROM during the copy

The ROM is a **28C64** (AT28C64B-15): a DIP-28 parallel EEPROM, 8K x 8, 150 ns. It is read only by the
copy at start-up, so it runs with wait states. A ROM read needs
30 (address) + 7.5 (GAL) + 150 (EEPROM) + 10 (CPU setup) = 197.5 ns:

| Clock | Cycle | Waits | Time the EEPROM gets | Margin |
|------:|------:|------:|---------------------:|-------:|
| 8 MHz | 125 ns | **1** | 250 ns | 52.5 ns |
| 14 MHz | 71.4 ns | **2** | 214 ns | 16.7 ns |

GAL 2 counts 2 rises for the ROM, or 3 with the `FAST` jumper: 1 or 2 waits at 8 MHz, 2 or 3 at
14 MHz (the first-rise race, GAL 2 above). Slower grades need more:

| Part | Access | Waits at 8 MHz | Waits at 14 MHz |
|------|-------:|---------------:|----------------:|
| **AT28C64B-15** | 150 ns | **1** | **2** |
| AT28C64B-20 | 200 ns | 2 | 3 |
| AT28C64B-25 | 250 ns | 2 | 4 |

Buy the -15 so GAL 2's counts stay as they are; a slower grade needs GAL 2's ROM start values
changed.

| Wiring | |
|--------|---|
| A0-A12 | CPU A0-A12: the whole chip, no unused address lines. The BIOS image is exactly 8K |
| Pin 1 (RDY/BUSY), pin 26 (NC) | Not connected |
| `/CE` | GAL 1 `/ROMCE` |
| `/OE` | GAL 2 `/ROMOE`: off at the PHI2 fall that ends the read, so the 50 ns float is over before the next cycle samples |
| `/WE` | **Tied to +5 V**: the ROM cannot be written on the board, whatever a runaway program does (it is programmed off the board, in a TL866 or similar) |

The 28C64 is the right size: the BIOS is an 8K image at `0xE000`, so every byte of the chip is
used and no address lines are left over.

**Copy time.** The copy loop itself runs from the ROM, so its instruction fetches and dummy reads
wait too: 11 waited reads per byte copied. Measured on the captured board in TTLSim (`LDA (zp),Y` /
`STA (zp),Y` loop): **28.7 ms** at 14 MHz, **35.9 ms** at 8 MHz with `FAST` open (47.2 ms with it
fitted); the emulator takes the same cycles. Copying a
15-byte loop to zero page first and running it there would halve that; not worth the bytes.

### Copying ROM to RAM at boot

| Step | |
|------|---|
| Reset | The VIA resets its pins to inputs; a 10k pull-down holds PB7 (`ROMOFF`) low: ROM is mapped for reads at `0xE000`-`0xFFFF`, writes there go to the RAM underneath |
| Copy | The BIOS's first instructions copy `0xE000`-`0xFFFF` onto itself (LDA reads ROM, STA writes RAM): 36 ms at 8 MHz, 29 ms at 14 MHz |
| Switch | The BIOS makes PB7 an output and drives it high. The next instruction fetch comes from the identical RAM copy, so execution carries on seamlessly |
| After | GAL 1 blocks writes to `0xE000`-`0xFFFF`, so a stray applet cannot damage the BIOS. The reset button brings the ROM back |
| Cost | About 30 bytes of boot code, one VIA pin (PB7, then reserved like PB0/PB1), no extra chip |

## 3. File system beyond 64K

Today: 256 sectors of 256 bytes, a 1-byte allocation entry per sector (the whole table in RAM),
16-byte directory entries with a 1-byte first sector and a 15-bit length. It extends like this:

| | Today (EEPROM) | Next board (CF) |
|---|---|---|
| Sector | 256 bytes | 512 bytes (the card's own) |
| Sector number | 8-bit | **16-bit**: 65,536 sectors = **32 MB** volume (the rest of a larger card unused) |
| Allocation table | 256 bytes, all in RAM | 128 KB on the card (2 bytes a sector), **read on demand**: a 128-entry cache, refilled when a chain leaves it |
| Directory entry | 16 bytes | **32 bytes**: name 16, flags 1 (executable bit), first sector 2, **length 3 (24-bit, 16 MB)**, spare 10 (date later) |
| Files | 32 | **256** (16 directory sectors) |
| Free space | counted from the table | kept in a header sector (counting 256 table sectors would take 280 ms) |
| RAM buffers | `0x0800`-`0x0AFF` | **the same 768 bytes**: the BIOS keeps only the 256-byte half of a table or directory sector it needs |

### Layout on the card

| Sector | Use |
|--------|-----|
| 0 | Header: signature `HF2`, volume size, free-sector count, next-free hint, "save in progress" first sector |
| 1-256 | Allocation table: 16-bit entries (`0x0000` free, `0xFFFF` last sector, otherwise the next sector) |
| 257-272 | Directory: 256 entries of 32 bytes |
| 273-65535 | Data: 65,263 sectors (31.9 MB) |

### Saving safely

Today a save builds its new chain in RAM and writes the table only at `FileEndSave`, so a failed save
changes nothing. The 128 KB table no longer fits in RAM, so a save writes chain entries as it goes.
To keep a failed save harmless, the header records the chain being written; `FileEndSave` writes the
directory entry and clears that record. If power fails, the next boot frees the recorded chain.

### An even simpler alternative

| | Linked chain (above) | Contiguous files |
|---|---|---|
| Idea | As today: each sector points to the next | Each file is one run of sectors: first sector + length, no allocation table |
| Load | Follows the chain (runs of consecutive sectors read with one command) | **One command for the whole file** |
| Save | Any free sectors | Needs one free run as large as the file (writes into the largest gap) |
| Deleting | Frees the chain | Leaves a gap; a `PACK` command closes gaps |
| ROM (estimate) | about 1.7 KB | about 1.3 KB |

The linked chain behaves like today's file system and never fails on fragmentation: recommended.

### System calls

| Call | Change |
|------|--------|
| `FileExists`, `FileDelete`, `FileStartSave`, `FileAppendStream`, `FileEndSave`, `FileStartLoad`, `FileNextStream`, `FileFormat` | **Identical**: same IDs, registers and results; 256-byte pieces in `FileDataBuffer` at `0x0A00` |
| `FileDir` | Same call; prints larger sizes |
| `FOpen`, `FGetC`, `FRead`, `FPutC`, `FWrite`, `FClose` | Identical (they sit on the same streams) |
| 32767-byte limit | Removed (16 MB) |
| `FLAGS` bit 1 | "disk present" (was "EEPROM present") |
| New, after `ArgGet` | `FileLoad` (below), `FileSize` (24-bit length in `TOP`); later `DiskReadSector` / `DiskWriteSector` |

Applets keep working unchanged: they see the same calls, the same buffer and pieces of at most
256 bytes, and `0x0B00` stays the entry point.

### ROM bytes

| Part | Today | Next board (estimate) |
|------|------:|------:|
| Disk driver | 434 (`EEPROM.asm`, I2C) | about 250 (CF) |
| File system | 1,165 (`File.asm`) | about 1,700 |
| `FileLoad` | | about 150 (the shell's copy loop, about 60, goes) |
| Boot copy of ROM | | about 30 |
| Serial | 173 (6850) | about 180 (16550) |
| **BIOS total** | **6,848** | **about 7,300-7,600 of 8,192** (built: **7,568**, 618 free below the vectors; v1 is now 6,744 on the 65C02S) |

## 4. The BIOS clock symbol

`CPU_8MHZ` is an assembler define, like a `#define` in C, set by `AssemblerOptions.HopperSbcDefines`.
The BIOS uses it in one place: `BIOS/Time.asm` sets the VIA timer to interrupt every
8,000 cycles, which is 1 ms at 8 MHz.

| Depends on the CPU clock | At 14 MHz without a new define | Fix |
|--------------------------|--------------------------------|-----|
| The 1 ms tick (`Time.Delay`, `Millis`, `Seconds`, the 250 ms end of a HEX upload) | Runs 1.75 times too fast | `CPU_14MHZ`: timer period 14,000 cycles |
| Loops that count instructions (I2C bit timing) | SCL high 0.57 us instead of 1 us; 400 kHz parts need 0.6 us | One extra `NOP` under `CPU_14MHZ` |
| Timeouts written as loop counts | Shorter | Use the 1 ms tick for CF timeouts |
| **Not** dependent: baud rate | The UART has its own crystal | none |
| **Not** dependent: CF and UART wait states | Set by the `FAST` jumper on GAL 2 | none |

**Bring-up with the socketed oscillator:** fit the 8 MHz can and build with `CPU_8MHZ` (or use
the boot-time measurement below); once the board works, fit the 14 MHz can and build with
`CPU_14MHZ`. No reason against it: the CPU, VIA, UART and GALs are all happy at 8 MHz, and the
wait counts for 14 MHz are safe at 8 MHz too.

### `CPU_14MHZ` settings

| Setting | Value |
|---------|-------|
| Next-board defines | `CPU_14MHZ`, `W65C22_VIA`, `UART_16C550` (today: `CPU_8MHZ`, `W65C22_VIA`, `ACIA_6850`) |
| VIA timer 1 period (`Time.asm`) | 14,000 − 2 cycles = 1 ms |
| I2C | One extra `NOP` in the SCL high time (0.6 us or more) |
| CF busy timeouts | Counted in 1 ms ticks, so they need no clock setting |
| UART divisor | 4 (115200 from the 7.3728 MHz crystal): not clock-dependent |
| Bring-up at 8 MHz | Build with `CPU_8MHZ` (or let the boot-time measurement set the timer) |

**Alternative: measure the clock at boot.** The 16550 has a loopback mode. The BIOS sends one byte
to itself at a known baud rate (at 115200 one character is 86.8 us) and counts cycles until it
arrives: about 694 at 8 MHz, 1,215 at 14 MHz. It then picks the nearest known clock (8, 10, 12 or
14 MHz) and sets the timer exactly. One BIOS image for every clock, about 40 bytes. Recommended
once the board runs; the define is enough for bring-up.

| Boot-time measurement | |
|-----------------------|---|
| Runtime cost | **None**: it only sets the VIA timer's period, and the timer reloads itself every 1 ms |
| Boot time | Under 1 ms (a character or two at 115200) |
| ROM | About 40 bytes |
| I2C timing | Fixed in the code for the fastest clock (14 MHz), so at 8 MHz I2C runs about 2% slower: irrelevant now the file system is not on I2C |
| Gain | One BIOS image for the 8 MHz and 14 MHz cans; no rebuild when the oscillator is swapped |

## 5. `FileLoad`: load a whole file in one call

| | |
|---|---|
| ID | After `ArgGet` (existing IDs unchanged) |
| In | `STR` = filename, `IDX` = where to load, `ACC` = the most bytes that may be loaded (room to the top of RAM), `A` = `DirWalkAction` (find executable or any file, as `FileStartLoad`) |
| Out | C set on success, `ACC` = bytes loaded. C clear with `LastError`: file not found, out of memory (file larger than `ACC`, checked **before** anything is loaded), disk error |
| Side effects | Closes a load in progress (one open file, as today). Does not touch `FileDataBuffer` |

How it differs from `FileStartLoad` / `FileNextStream`:

| | `FileStartLoad` + `FileNextStream` | `FileLoad` |
|---|---|---|
| Calls | One per 256 bytes | One per file |
| Data path | Card → `FileDataBuffer` → caller copies (about 20 cycles a byte for the copy) | **Card → destination**, straight from the CF data register |
| Commands | One sector at a time | One multi-sector READ per run of consecutive sectors (up to 256 sectors) |
| Last sector | | Reads all 512 bytes, keeps only the file's part |
| Best for | Reading a file a piece at a time (compilers and assemblers reading source) | Loading programs and whole files into memory |

| Who would use it | |
|------------------|---|
| Shell, starting any program (`loadAndRun`) | Every `CC`, `EDIT`, `VASM`, `VM` ... |
| `VM.COM` loading a `.BIN` | Today reads pieces from `FileDataBuffer` |
| `EDIT` opening a file | Could load straight into its text buffer |
| CC, VASM reading source | Keep the stream calls |

| Load at 8 MHz | Today | CF, stream calls | CF, `FileLoad` | `FileLoad` at 14 MHz |
|---------------|------:|-----------------:|---------------:|---------------------:|
| `CC.COM` (23,106 B) | 803 ms | about 114 ms | **about 59 ms** | about 39 ms |
| `EDIT.COM` (10,092 B) | about 350 ms | about 50 ms | **about 26 ms** | about 20 ms |

About 150 bytes of ROM; the shell's own copy loop (about 60 bytes) goes, so the net cost is about
90 bytes.

## 6. CF hardware

### Connections

The card sits in a CF-to-IDE-44 adapter on the board's 2 mm 2 x 22 header (H6). The adapter
grounds the card's `/OE` (ATA SEL), so it powers up in True IDE mode. IDE-44 pin numbers:

| IDE pin | Signal | Connect to |
|---------|--------|------------|
| 37 | /CS0 | A3: the CF answers `/IORD`, `/IOWR` when A3 is low |
| 38 | /CS1 | +5 V |
| 35, 33, 36 | DA0, DA1, DA2 | CPU A0, A1, A2 |
| 25, 23 | /DIOR, /DIOW | GAL 2 `/IORD`, `/IOWR` |
| 1 | /RESET | Board /RES (DS1813) |
| 28 | CSEL | GND: master |
| 17 ... 3 (odd) | D0 ... D7 | CPU data bus; D8-D15 not connected |
| 39 | /DASP | 470 R + LED to +5 V (activity) |
| 34, 27 | /PDIAG, IORDY | 10k pull-ups |
| 41, 42 | +5 V | VCC |

The IDE-44 carries no card-detect line, so the board has no card detect.

### Timing

CF PIO mode 0 (8-bit): strobe ≥ 290 ns, address setup ≥ 70 ns, cycle ≥ 600 ns. GAL 2 starts the
strobe at the second PHI2 rise it counts (70 ns or more after `/CS0`), holds a read until the
cycle ends and ends a write half a cycle early: a write strobe of 357 ns at 14 MHz. The sector
loop itself spaces data reads 11 cycles apart, so the cycle limit is met. Use real CF cards
(industrial 1-8 GB) at 5 V, not SD-to-CF adapters.

### Reference designs (described, not copied)

- **RC2014 Compact Flash module**: CF on Z80 I/O ports in 8-bit mode with 74-series decode; the
  Z80's I/O cycle has a built-in wait state where the 65C02 needs RDY.
- **Planck 6502** (planck6502.com, 2023): a 65C02 card with CF in 8-bit mode on 4 address lines.
- **6502.org forum designs**: 8-bit mode, /CS0 only, A0-A2 from the CPU, slow clocks or waits.

## 7. Performance

EEPROM figures are measured on the emulator (cycles inside `EEPROM.asm` counted separately).
CF figures use the measured sector loop (`CompactFlashTests`) plus the wait states; the card's own
access time is not included.

| One sector | EEPROM today | CF |
|---|---:|---:|
| Size | 256 bytes | 512 bytes |
| Read | about 62,000 cycles | 8,731 cycles (3 waits); 7,195 without |
| Cycles per byte | about 242 | 17 (14 without waits) |
| Write | bound by the 5 ms write cycle per 128 bytes | 6,683 cycles + card write time |

| Work at 8 MHz | Today (EEPROM) | CF, stream calls | CF, `FileLoad` |
|------|---------------:|------------------:|----------------:|
| Load `CC.COM` (23,106 B) | 6.43 M cycles = **803 ms** | about 0.91 M = **114 ms** | about 0.47 M = **59 ms** |
| Load `EDIT.COM` (10,092 B) | about 2.8 M = 350 ms | about 0.40 M = 50 ms | about 0.21 M = 26 ms |
| `EDIT TEXT.TXT` (open a 1.7 KB file) | 6.20 M = 775 ms | about 3.1 M = 390 ms | about 3.0 M = 375 ms |
| Save 8 KB (`SYSTEST FILL W.DAT 32`) | 6.76 M = 845 ms | about 1.1 M = 140 ms + card | same |
| `DIR` | 0.28 M = 35 ms | about 0.08 M = 10 ms | same |

Today 92% of a `CC.COM` load is spent in `EEPROM.asm`. After loading, EDIT's own start-up work
(about 2.8 M cycles) is what remains.

## 8. UART: TL16C550CN

| | **TL16C550CN** (TI) | PC16550DN (National) |
|---|---|---|
| Supply | 5 V or 3.3 V | 5 V |
| /RD, /WR strobe (min) | 40 ns *datasheet* | RD 125 ns, WR 100 ns *datasheet* |
| Wait states at 8 / 14 MHz | 2 or 3 / 3 | 2 / 3-4 |
| Clock input (max) | 16 MHz at 5 V *datasheet* | 7.3728 MHz is well within it |
| Auto RTS/CTS | **Yes** (MCR bit 5) *datasheet* | No |
| FIFOs | 16 bytes each way | 16 bytes each way |

- **Crystal**: 7.3728 MHz on XIN/XOUT (no oscillator can), HC-49S-SMD (TAITIEN XJHCELNANF, LCSC C295094, 20 pF load, about 30 pF caps): 115200 baud with divisor 4. 1.8432 MHz has no stocked SMD crystal ([SmdBoard.md](SmdBoard.md)).
  Sharing one oscillator with the CPU saves no chip and forces a poor CPU clock.
- **Interrupt**: active high; GAL 2 combines it with the VIA's into `/IRQ`.
- **BIOS**: a `UART_16C550` define instead of `ACIA_6850`; new `Serial.asm` init (divisor, 8N1,
  FIFOs, auto RTS/CTS), an ISR that drains the FIFO, transmit on "transmitter empty". XON/XOFF kept
  as an option.
- **Why not the 6850**: its bus runs from PHI2 itself, so wait states cannot slow it down.

## 9. SD card (considered; CF chosen)

| | CompactFlash | SD in SPI mode |
|---|---|---|
| Extra chips | 0 | 2 (3.3 V regulator, 74LVC125) plus SPI logic (a third GAL) or bit-banging on the VIA |
| `CC.COM` load, 8 MHz | 114 ms | about 140 ms (SPI shifter) / about 510 ms (bit-banged) |
| Voltage | 5 V | 3.3 V only |
| Driver | about 250 B | about 450-550 B (CMD0, CMD8, ACMD41, CMD58 start-up at 400 kHz) |
| Cards | Rarer, industrial cards still sold | Everywhere, cheap |

## 10. Emulator plan

| Step | |
|------|---|
| `CompactFlash` | Done (prototype, 10 tests) |
| `Uart16C550` | Beside `Acia6850`: registers with divisor latch, FIFOs, interrupt priorities, auto RTS/CTS |
| `HopperSbc` next-board option | CF at `0xE0`, UART at `0xE8`, ROM copied to RAM via VIA PB7 with write protection, 8-14 MHz (`ClockHz` exists) |
| Wait states | Done: every bus cycle (the CPU's dummy cycles too) is counted as GAL 2 counts it, W or W - 1 rises (FAST jumper, back to back, first rise); `Step` adds them |
| IDE | A "card image" file setting; open / save images |
| Tests | Next-board decode and wait counts; ROM copy and write protection; every BIOS file system, shell and applet test on CF and the 16550 at 8 and 14 MHz; benchmarks |

Every decision is now in the Decided table at the top.

## BIOS work list

| Item | State |
|------|-------|
| One source tree for both boards (`UART_16C550` selects v2; the v1 image is byte for byte main's) | Done |
| ROM copy to RAM, PB7 high (write-protected copy) | Done |
| 16550 driver: 115200, FIFOs, automatic RTS/CTS (the ISR pauses at 240 bytes instead of XOFF) | Done |
| CompactFlash driver: finds the card without card detect (status `0xFF`, busy timeout, device register), SET FEATURES 8-bit, read / write sector, busy timeout | Done |
| File system on CF: header, 16-bit table, 32-byte entries, 256 files, 24-bit lengths, save-in-progress recovery | Done |
| `FileLoad` (0x38), `FileSize` (0x39); the shell loads programs with `FileLoad` | Done |
| `CPU_14MHZ` timer period (14000 cycles = 1 ms) | Done |
| PB7 (ROM off) protected from the pin calls; PB6 free | Done |
| CC's `vzESlots` at `0xC8` | Done |
| Tests and benchmarks on the emulated v2 board (`Hopper6502.Bios.Tests/V2`) | Done |
| Measure the clock at boot (16550 loopback) instead of `CPU_14MHZ` / `CPU_8MHZ` | Open (about 40 bytes; 618 free) |
| `DiskReadSector` / `DiskWriteSector` system calls | Open |
| Keep the second half of a sector in FileNextStream (streaming reads each sector twice now) | Open: needs a second 256-byte buffer |
| I2C system calls on the header pins | Open |
| Real hardware: card timing, auto RTS/CTS with the FTDI cable, ROM copy at power-up | Open |

## Open issues

- All disk figures are from the emulator or estimates; card access times, the GAL equations and
  the 14 MHz margins need a breadboard test.
- UART, W65C02S, W65C22S and SRAM timing figures come from datasheet excerpts; check them
  against the PDFs.
- File system byte counts are estimates.

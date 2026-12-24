# The 3.3 V board's software, archived

What the documents said of the 3.3 V board (called v3 here) while the IDE ran it: its BIOS, file system, shell and
emulation. The sources are beside this file and are in no build: `BIOS/` (with its own `Interface/`), `Emulator/`
(the board, its flash, FIFO and file system, and the IDE's `RX` / `TX` transfers) and `Tests/`. The assembler no
longer has `unit Name bank`, which the BIOS uses. `XmodemSender` and `XmodemReceiver` are still in
`src/Hopper6502.Emu/Xmodem.cs`.

## Hardware

This is the archived 3.3 V board, not the v3 with card slots: **3.3 V, 6 MHz, SMD assembled by JLCPCB (the CPU and VIA in through-hole sockets)**, decided in
[Board3V3.md](Board3V3.md) (the parts, the timing at 3.3 V, the banking and the two glue
designs). It keeps v2's BIOS copy; its serial port is an **FT245RL USB FIFO** (no UART), and it has **no CompactFlash**: the files live in the
flash (HF3), and `0xE0`-`0xE7` is an expansion select on a 2 x 8 header. v2 itself is unchanged.
Captured in TTLSim and laid out, never built; the emulator's `HopperSbcV3` models it, wait states, banking and flash
included, and the BIOS built with `USB_FT245` and `HOPPER_V3` runs on it.

#### Chips

| Part | Function | Notes |
|------|----------|-------|
| W65C02S6TPLG-14 (PLCC-44, in a through-hole socket) | CPU | Run at 6 MHz (WDC rates it 8 MHz at 3.3 V). |
| IS61WV5128EDBLL-10 (512K, 10 ns, TSOP-II-44) | SRAM | 64K at a time; an 8K window at `0xC000` banks the rest. No wait states. |
| SST39VF040-70 (512K flash, PLCC-32 in a socket) | ROM and disk | The BIOS at its `0x0C000`-`0x0FFFF` (the fixed 8K read at `0xE000` at reset and copied to RAM, the bank copied to RAM page 9); the files everywhere else (480K, [FileSystem.md](#file-system-hf3)). The BIOS can rewrite it. The socket is for the first program (a TL866) and for recovery. |
| 28 74LVC chips (SOIC; a 74LV21, a CD74AC161, a 74AHC273) | Glue | Decode, bank register, strobes, wait states (RDY) and the combined IRQ ([Board3V3.md](Board3V3.md#the-glue-74lvc)). |
| W65C22S6TPLG-14 (PLCC-44, in a through-hole socket) | VIA | GPIO, I2C (bit-banged), 1 ms timer, ROM switch. |
| FT245RL (SSOP-28; FT240XS the alternate) | USB serial | A parallel FIFO on the bus: one USB cable for power and serial. VCC from USB 5 V, VCCIO 3.3 V. |
| 2 x 8 header | Expansion | D0-D7, A0-A2, `/EXP`, `/IORD`, `/IOWR`, 3.3 V, GND ([Board3V3.md](Board3V3.md#the-expansion-header-2-x-8)). |
| 2 x 10 header | VIA ports | PA0, PA2-PA7, PB2-PB6, CA2, CB1, CB2, 3.3 V, GND ([Board3V3.md](Board3V3.md#the-via-port-header-2-x-10)). |
| DS1818R-10 (SOT-23) | Reset supervisor | 3.3 V; also resets the bank register. |
| AMS1117-3.3 (SOT-223) | Regulator | 3.3 V from the USB 5 V. |
| YXC OT32256MJBA4SL, 6 MHz 3.3 V oscillator (3225, LCSC C2831399) | Clock | Soldered. |

No card: the file system is in the flash. The I2C header stays (RTC, OLED; both
run at 3.3 V).

#### Address map

| Address | Use |
|---------|-----|
| `0x0000`-`0x00DE` | RAM (BIOS zero page `0x00`-`0x58`, applets above) |
| `0x00DF` | The bank register (read and write) |
| `0x00E0`-`0x00E7` | The expansion select (`/EXP`): 8 registers of a device on the header (with none, reads give what the bus floats to) |
| `0x00E8`, `0x00E9` | The FIFO: data, and status / control (A0 decoded: mirrored to `0xEF`) |
| `0x00F0`-`0x00FF` | VIA |
| `0x0100`-`0xBFFF` | RAM |
| `0xC000`-`0xDFFF` | The window: the RAM or flash page the bank register names (bank 6 = the RAM there) |
| `0xE000`-`0xFFFF` | The flash at reset (writes go to the RAM under it); after the copy, the BIOS's RAM copy, write-protected |

[MemoryMap.md](#banking-v3) has the bank register's bits.

#### BIOS copy

At reset VIA PB7 is an input and a 10k pull-down holds it low: the flash is read at `0xE000`. The
BIOS sets the bank register to 6, copies `0xE000`-`0xFFFF` onto itself (reads come from the
flash, writes go to the RAM underneath), then drives PB7 high: the RAM copy carries on, and the
glue blocks writes to it. It then copies its bank (flash `0x0C000`-`0x0DFFF`) into RAM page 9
([BIOS.md](#bios)). The reset button brings the flash back.

#### Clock and wait states

A 6 MHz oscillator, soldered. A 2 x 20 header carries the whole CPU bus and the wait-state
strobes for monitoring. The glue holds RDY low for slow devices; at 6 MHz its counter always sees a
slow cycle's first PHI2 rise, so the counts are fixed (one more for a slow cycle right after
another):

| Device | Waits |
|--------|------:|
| RAM, the bank register | 0 |
| Expansion (`/EXP`) | 4 |
| FIFO | 1 |
| VIA | 1 |
| Flash (reads) | 1 |

A v3 BIOS is built with `CPU_6MHZ`, `W65C22_VIA`, `USB_FT245` and `HOPPER_V3`.

#### Serial port

The FT245RL is a FIFO between the CPU and USB: the PC sees a COM port (FTDI's driver), and the
baud rate set there does not matter. The glue gives it two registers:

| Address | Read | Write |
|---------|------|-------|
| `0xE8` | The next byte from the PC (RD#) | A byte to send (WR) |
| `0xE9` | Bit 7: a byte is waiting (RXF# low). Bit 6: room to send (TXE# low). Bit 0: the receive interrupt is on | Bit 0: the receive interrupt on (1) or off |

The interrupt (RXF# low with bit 0 set) joins the VIA's on `/IRQ`. Reset turns it off. Flow
control: bytes wait in the chip (128 to the CPU, 256 to the PC); when the chip is full USB holds
the PC, so nothing is lost. The BIOS turns the interrupt off while its own buffer is nearly full.

#### GPIO

| VIA pin | Use on the board |
|---------|------------------|
| PA0 | User LED |
| PA1 | User button (10k pull-up): low while pressed. HopperBASIC skips `AUTOEXEC` when it is held at boot |
| PA2-PA7 | Free |
| PB0, PB1 | I2C SCL, SDA (header) |
| PB2-PB5 | Free |
| PB6 | Free |
| PB7 | ROM off (pulled down): high switches the flash out at `0xE000` |

All pins are 3.3 V: a 5 V device on a port needs a level shifter.

#### Power

5 V from the USB socket (a PC or charger), regulated to 3.3 V. The same cable carries the serial
port. There is no fuse on the socket's input.

#### Open issues

- Not captured yet: the capture (both glue designs) waits on TTLSim's 3.3 V parts.
- Timing figures and the glue logic need a bench test.

## BIOS

The v3 BIOS (`BIOS/` here, built with `HopperSbcDefinesFor(3)`) is today's BIOS for the 3.3 V board,
kept as it is until the v3 work starts. It is 16K in the flash. Its fixed 8K (`0xE000`, copied to
RAM page 7 at reset) holds everything but the file system and XMODEM; those are banked units
(`unit Disk bank`, `unit Xmodem bank`, [Assembler.md](#banked-units)), assembled for
`0xC000` and copied at reset from flash `0x0C000` into RAM page 9. Its console is an FT245R USB
FIFO, its file system the flash's HF3 ([FileSystem.md](#file-system-hf3)), and its shell has
`FLASH`, `RX` and `TX` ([Shell.md](#flash-v3)). Fixed part 6,203 bytes, bank 2,605.

`tests/Hopper6502.Bios.Tests/V3` checks that its fixed part fits 8K and its bank fits below the
file system's metadata; that it boots and runs the shell and SYSTEST; FlashErase and FlashWrite;
`FLASH`; the HF3 file system (limits, a full disk, a broken newest slot, a save cut off by reset,
wear spread); and `RX` / `TX` with the IDE's XMODEM sender and receiver.

## Memory map

- **v3** (here the archived 3.3 V board, with its own BIOS): as v2, but the BIOS is read from a 512K flash (its `0x0E000`-`0x0FFFF`) at reset, and the
  BIOS sets the bank register to 6 before the copy. Its banked part (flash `0x0C000`-`0x0DFFF`:
  the file system and XMODEM) is copied into **RAM page 9**, which the BIOS keeps for itself
  (code, then the file system's metadata at `0xD6F0`-`0xDF8F` in the window). The file buffers
  at `0x0800`-`0x09FF` are unused on v3.

#### Banking (v3)

| CPU address | What it reaches |
|-------------|-----------------|
| `0x0000`-`0xBFFF` | RAM pages 0-5 (8K each) |
| `0xC000`-`0xDFFF` | **The window**: the page the bank register names |
| `0xE000`-`0xFFFF` | RAM page 7: the BIOS's copy (the flash at reset) |

The bank register is zero-page `0xDF` (`ZP.BANK`, defined with `HOPPER_V3`), read and written like
RAM (bit 7 reads 0). Bits 0-5 pick the page; bit 6 clear = a RAM page (0-63 of 512K), set = a flash
page (0-63 of 512K). **6** is the normal value: the window shows the RAM that is there without
banking, so a program that never banks sees 64K as on v2. Reset clears the register and the BIOS
sets it to 6. A program that changes it puts it back to 6 before it exits. Writing the flash goes
through the BIOS (`FlashErase`, `FlashWrite`; [API.md](../../Docs/API.md)). Code and data the program needs
while the window is moved must not be in `0xC000`-`0xDFFF`.

## File system (HF3)

The v3 board's SST39VF040 (512K) holds the BIOS and the files. Its code is in the BIOS's bank
(`BIOS/Disk.asm`); the file calls are the same as on v2.

### Layout

| Flash | Use |
|-------|-----|
| `0x00000`-`0x07FFF` | Clusters 1-8 |
| `0x08000`-`0x0BFFF` | Four metadata slots, one 4K sector each |
| `0x0C000`-`0x0FFFF` | The BIOS: its bank (`0x0C000`) and its fixed 8K (`0x0E000`) |
| `0x10000`-`0x7FFFF` | Clusters 9-120 |

Cluster *c* is at sector *c* - 1, plus 8 for *c* of 9 or more.

#### Metadata (`0x890` bytes, in a slot)

| Offset | Size | Field |
|--------|------|-------|
| 0 | 3 | Signature `'H' 'F' '3'` |
| 3 | 4 | Sequence number, LSB first |
| 7 | 7 | Zero |
| 14 | 2 | Checksum: the 16-bit sum of all `0x890` bytes, these two counted as zero |
| 16 | 128 | Cluster table: one byte per cluster. `0` free, `0xFF` last of its file, else the next cluster. Entries 0 and 121-127 hold `0xFF` |
| 144 | 2048 | Directory: 64 entries of 32 bytes |

| Directory entry offset | Size | Field |
|--------|------|-------|
| 0 | 16 | Name, upper case, zero padded (1-13 characters: `A`-`Z`, `0`-`9` and `.`) |
| 16 | 1 | Flags: bit 7 executable |
| 17 | 1 | First cluster (`0` for an empty file) |
| 18 | 3 | Length in bytes |
| 21 | 11 | Zero (spare) |

An entry whose first name byte is `0` is unused.

### How the BIOS writes

The metadata lives in RAM (the BIOS's bank, RAM page 9) while the BIOS runs. At boot the BIOS reads
the slot with a good signature and checksum and the highest sequence number; with none, the flash
is `NOT FORMATTED`.

A save takes clusters as it fills them, round robin from the last one taken, and erases each when
it takes it. Its chain is linked in RAM only. `FileEndSave` writes the last bytes, the directory
entry, frees the replaced file's clusters (in RAM), then **commits**: the sequence number goes up
by one and the whole metadata goes to slot (sequence AND 3), in this order:

1. erase the slot;
2. write bytes 16 to the end (table and directory);
3. write bytes 0-15 (signature, sequence number, checksum).

A power cut before step 3 ends leaves that slot without a good checksum, and the next boot takes
the slot before it: the file system as it was before the save. A save that fails (disk full, a
flash error), is abandoned or is cut off never reaches the flash's metadata; its clusters are
freed in RAM at the next file call. Replacing a file needs room for the old and the new copy at
once. `FileDelete` and `format` commit too.

Endurance: the SST39VF040 takes 100,000 erases per sector. The four slots share the commits and
the clusters are taken in turn.

A flash byte or sector that does not read back as written gives `FLASH ERROR`.

### RAM used

| Address | Use |
|---------|-----|
| RAM page 9, `0xD6F0`-`0xDF8F` in the window | A slot's header while choosing one, then the metadata |
| `0x0A00`-`0x0AFF` | `FileDataBuffer`: 256 bytes of data being loaded or saved |
| `0x0600`-`0x063F` | The save in progress (name, entry, replaced file, first cluster), the free count, the bank switch, the flash transfers and XMODEM |
| `0x07E0`-`0x07EF` | The current filename in upper case |

`FileLoad` reads a cluster at a time straight into place, through the caller's window, so a
program may load into `0xC000`-`0xDFFF`.

## Shell

Upper case, programs as `NAME.COM`, the prompt `> `, `DIR` and `DEL` built in, and:

### FLASH (v3)

`FLASH` replaces the BIOS in the v3 board's flash, over the serial line:

1. Type `FLASH`. The shell prints `SEND HEX:`.
2. Paste the BIOS's Intel HEX (the IDE and the assembler write it: records for the banked part
   from `0xC000`, for the fixed part from `0xE000`, then the vectors at `0xFFFA`). Records may be
   anywhere in `0xC000`-`0xFFFF` and in any order; bytes no record gives are written as `0xFF`. A `.`
   is printed per record.
3. After the end record the shell erases the flash's `0x0C000`-`0x0FFFF` (four 4K sectors) and
   writes the 16K image there, reading every byte back. It prints `FLASHED: PRESS RESET`. The files
   are not touched.
4. Press reset: the new BIOS boots. The BIOS running until then is the RAM copy, so it is not
   disturbed while the flash is written.

A record outside `0xC000`-`0xFFFF`, a bad checksum or a bad digit gives `BAD HEX` before anything is
erased. Ctrl-C abandons the upload, also before anything is erased. A byte that does not read back
gives `FLASH ERROR`; the flash then holds a broken BIOS, so program it again with `FLASH` before
pressing reset, or in a TL866 (the flash is in a PLCC-32 socket). The image is staged in RAM at
`0x2000`-`0x5FFF`, which is free while the shell runs.

### RX and TX (v3)

Files go to and from the v3 board by **XMODEM-CRC**, in 128-byte (SOH) and 1K (STX) blocks. Tera
Term does it (File → Transfer → XMODEM → Send or Receive, with CRC and 1K), and so does the IDE's
Tools → Real Board Console (Send File to SBC, Receive File from SBC).

- `RX name` prints `RECEIVING: SEND THE FILE BY XMODEM`, then asks for blocks with `C` every 3
  seconds for a minute. Start the send. Each good block is answered with ACK; a bad one (CRC,
  block number) with NAK, and the sender sends it again. The last block's trailing `0x1A` padding
  is removed, so the file is exactly as sent unless it ended in `0x1A` bytes itself. A name
  ending in `.COM` is saved as executable. The file replaces one of that name only when the
  transfer completes.
- `TX name` prints `SENDING: RECEIVE THE FILE BY XMODEM`, then waits up to a minute for the
  receiver's `C`. It sends 1K blocks, and a last block of at most 128 bytes as a 128-byte block,
  padded with `0x1A`.
- During a transfer Ctrl-C is data, not a break. Cancel from the other end (CAN). A cancelled or
  failed transfer prints `TRANSFER FAILED` and saves nothing.
- Blocks pass through user memory (`0x0B00`-`0x12FF`), which is free while the shell runs.

## System calls

| ID | Call | In | Out |
|----|------|----|-----|
| `0x74` | **FlashErase** (v3) | `TOP` = a flash address (19 bits, `0x00000`-`0x7FFFF`) in the 4K sector | C = success (the sector reads `0xFF`) |
| `0x76` | **FlashWrite** (v3) | `TOP` = flash address, `IDX` = source (anywhere: read through the caller's window), `ACC` = bytes | C = success (every byte read back), `TOP` past the last byte |

#### Flash (v3)

The v3 board's 512K flash (SST39VF040) holds the BIOS at `0x0C000`-`0x0FFFF` and the file system
everywhere else ([FileSystem.md](#file-system-hf3)): a program that erases or writes those
sectors destroys files or the BIOS. Use the flash calls for your own data only after deleting
nothing you need, or keep to the file calls.
FlashErase empties a 4K sector (every byte `0xFF`, about 25 ms); FlashWrite programs bytes into
erased flash (it can only turn 1s into 0s, about 20 us a byte) and checks each one. Both reach the
flash through the banking window ([MemoryMap.md](#banking-v3)), use `IDY`, and put the
bank register back as they found it. A byte that does not read back gives `FlashError`. The v2 BIOS
answer both with `InvalidSystemCall`.

## Assembler

### Banked units

```hopper
unit Disk bank             // placed at 0xC000-0xDFFF, the v3 board's banking window
{
    ...
}
```

A unit declared with `bank` after its name has its code and data placed from `0xC000` up, apart
from the rest of the program (from its `ROM_xxK` origin, which must be `0xE000` or above). The v3
BIOS keeps its file system and XMODEM this way: the boot copies them into RAM page 9, and code
outside the bank switches the window to page 9 before it jumps in.

- Code outside the bank may not call a banked method (an error names both): it reaches the bank
  through a jump table (`JMP [Disk.Entries, X]`) after switching the window. Banked code may call
  anything.
- Nothing is copied (inlined) across the boundary.
- The banked units must end before `0xE000` (or before a `reserve` inside the window); a larger
  bank is an error.
- The image (`Image`, Intel HEX) then runs from `0xC000` to `0xFFFF`; the HEX skips the gap
  between the bank's end and the fixed part. `AssemblyResult.FixedOrigin` and `BankEnd` give the
  two parts.

## Emulator

| Board | Class | What it has |
|-------|-------|-------------|
| **Hopper 6502 SBC v3**, the archived 3.3 V board ([Hardware.md](#hardware), [Board3V3.md](Board3V3.md)) | `HopperSbcV3` | 3.3 V: W65C02S at 6 MHz, 512K RAM banked through an 8K window at `0xC000` (bank register at `0xDF`, readable), 512K flash (`Sst39Flash`, SST39VF040: the BIOS at `0x0C000`-`0x0FFFF`, its fixed 8K read at `0xE000` until VIA PB7 switches it off; the HF3 files around it), the expansion select at `0xE0`-`0xE7` (`IExpansionDevice`), FT245R USB FIFO at `0xE8` / `0xE9` (`Ft245Fifo`), VIA at `0xF0`-`0xFF`, wait states expansion 4, FIFO 1, VIA 1, flash reads 1 (one more back to back). No CompactFlash. |

- **v3** (`HopperSbcV3`): the window `0xC000`-`0xDFFF` shows RAM page
  `Bank & 0x3F`, or the flash's page with bit 6 set; reset clears `Bank`. The flash runs SST's
  commands (byte program, sector, block and chip erase, software ID) with its status bits (DQ7, DQ6
  toggle) while busy, for the sheet's maximum times (20 us, 25 ms, 100 ms). At 6 MHz the counter
  always sees a slow cycle's first PHI2 rise, so waits are W - 1 (W back to back) with W =
  expansion 5, FIFO 2, VIA 2, flash reads 2; RAM, flash writes and the bank register have none.
  With nothing on the expansion header its registers read `0xFF`.
- **FIFO** (v3, `Ft245Fifo`): the FT245R's 128-byte receive and 256-byte transmit buffers and the
  glue's status / control register (bit 7 a byte waiting, bit 6 room to send, bit 0 the receive
  interrupt enable). Bytes move between the chip and the PC one every `CyclesPerByte` (10 us:
  about USB full speed), a byte time starting when there is a byte to move; a full receive buffer holds the PC off (nothing is lost). A byte written
  reaches the PC at once but holds its place in the transmit buffer until USB would have taken
  it. No XON / XOFF. The board's reset clears the enable; a power cycle empties the buffers.

### HopperSbcV3 (v3)

| Member | Purpose |
|--------|---------|
| `HopperSbcV3(long clockHz = 6_000_000)` | The board, its flash erased. |
| `Fifo`, `Flash`, `Bank` | The FT245R (`Ft245Fifo`), the SST39VF040 (`Sst39Flash`: `Data`, `Changes`, `Load`, `Save`) and the bank register. |
| `LoadRom(image, origin)` | Programs the BIOS into the flash at its own address: anywhere in `0xC000`-`0xFFFF` (the bank and the fixed 8K). |
| `LoadFlash(string)`, `SaveFlash(string)` | The whole flash (BIOS and files) to and from a 512K image file. |
| `Expansion` | A device on the expansion header (`IExpansionDevice`: `Read`, `Peek`, `Write` of registers 0-7); null = empty. |
| `LoadRam`, `PeekRam`, `PeekPhysical` | RAM loads and reads that bypass I/O and the flash (`PeekPhysical` by 19-bit address). |

Beside the board: `Hf3Volume` reads and writes the HF3 file system in a flash image (`Format`,
`Files`, `Read`, `Write`, `Delete`, `Check`), as the BIOS lays it out; `XmodemSender` and
`XmodemReceiver` run XMODEM-CRC a byte at a time (the IDE uses them with a COM port, the tests
with the emulated board).

## IDE

### The flash (v3)

The v3 board's flash, BIOS and files together, is kept in a file between runs
(`%AppData%\Hopper6502\Flash.bin` unless **Tools → v3 Flash Image File…** chooses another). Each
start programs the BIOS being run over its part (`0xC000`-`0xFFFF`) and leaves the files. The
flash is saved when the program stops, if it was written. **Erase v3 Flash Disk…** removes the file:
the next BIOS applet formats the flash again. Board Files and Copy File to Board work on it as on
the card.

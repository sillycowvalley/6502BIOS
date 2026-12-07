# Hopper 6502 SBC Hardware

Two boards. The BIOS targets the **Hopper 6502 SBC v1** (PCB rev 12, today's board): a
single-board 65C02 computer with its serial port and VIA mapped into zero page (as on every
Hopper 6502 SBC). The **Hopper 6502 SBC v2** is the next board ([below](#hopper-6502-sbc-v2)): designed and
emulated, not yet built; the BIOS builds for it too ([BIOS.md](BIOS.md)). The IDE emulates both
(Debug → Board).

# Hopper 6502 SBC v1

Source material: the board's ReadMe, bill of materials and CPLD equations in the Hopper
repository (`Source/Projects/6502SBC/rev12` and `.../CPLD`).

## Chips

| Part | Function | Notes |
|------|----------|-------|
| WDC 65C02S | CPU | The BIOS uses the 65C02S bit instructions (`RMB`/`SMB`/`BBR`/`BBS`), so it needs a W65C02S or an R65C02; it never uses `WAI`/`STP`. |
| AS6C1008 (128K) or 62256 (32K) | SRAM | 70 ns or faster. Use the 128K part for 48K or 56K of RAM (32-pin socket). |
| AT28C256 | Parallel EEPROM | Holds the BIOS. 150 ns or faster. |
| GAL20V8B-25LP or ATF22V10C | Address decoding | GAL20V8 recommended for 8 MHz (the ATF22V10C has been unreliable above 4 MHz). |
| W65C22 | VIA | 16 GPIO pins, I2C (bit-banged), 1 ms timer interrupt. |
| MC6850 | ACIA | Serial console. |
| 24AA512 | I2C EEPROM (64K) | File system storage, I2C address `0x50`. |
| DS1813-5 | Reset supervisor | 150 ms power-on / reset delay. |

## Clocks

| Oscillator | Fitted | Gives |
|------------|--------|-------|
| X1 (full can, DIP-14) | **8 MHz** | CPU clock. 1, 2 or 4 MHz also work. |
| X2 (half can, DIP-8) | **3.6864 MHz** | ACIA clock. With the 6850 set to divide by 64: **57600 baud**. |

The BIOS is built for an **8 MHz** CPU (`CPU_8MHZ`): the VIA timer interrupt is set
for 8000 cycles = 1 ms. At other clocks `Time.Delay`, `Time.Millis` and `Time.Seconds`
run proportionally slow unless the BIOS is rebuilt with `CPU_1MHZ`, `CPU_2MHZ` or `CPU_4MHZ`.

At 4 MHz or below fit a 1.8432 MHz X2 instead, which gives **28800 baud**.

## Address map

The CPLD decodes the address bus. Three CPLD images are provided; RAM size is probed
by the BIOS at reset, so the same BIOS works with any of them as long as the ROM image
sits at the top of memory.

| Address | `6502SBC.jed` (default) | `6502SBC48K.jed` | `6502SBC56K.jed` |
|---------|-------------------------|------------------|------------------|
| `0x0000`-`0x00EB` | RAM | RAM | RAM |
| `0x00EC`-`0x00EF` | ACIA | ACIA | ACIA |
| `0x00F0`-`0x00FF` | VIA | VIA | VIA |
| `0x0100`-`0x7FFF` | RAM | RAM | RAM |
| `0x8000`-`0xBFFF` | ROM | RAM | RAM |
| `0xC000`-`0xDFFF` | ROM | ROM | RAM |
| `0xE000`-`0xFFFF` | ROM | ROM | ROM |
| **RAM** | 32K | 48K | 56K |
| **ROM window** | 32K | 16K | 8K |

The BIOS (`BIOS/BIOS.asm`) is an 8K image at `0xE000`, so it works with all three images;
56K gives the most heap.

The 48K and 56K images need the 128K SRAM. Free memory at boot (user memory starts at
`0x0B00`): 29950 bytes with 32K, 46334 with 48K, 54526 with 56K.

## Serial port

| Setting | Value |
|---------|-------|
| Speed | **57600** baud (3.6864 MHz X2) |
| Format | 8 data bits, no parity, 1 stop bit |
| Flow control | **XON/XOFF** (required for pasting HEX files and source) |
| Terminal | VT100; enable "implicit CR in every LF"; 80x25 or larger for the editor |
| Connector | FTDI 6-pin header (5 V TTL-232R-5V), plus Velleman and Waveshare FTDI-board headers |

Receive is interrupt driven. The BIOS sends XOFF when 240 of its 256 buffer bytes are full
and XON when fewer than 64 are.
A `TERATERM.INI` with these settings is in `Kernel/Binaries` in the Hopper repository.

## GPIO and I2C

| GPIO pin | VIA pin | Use on the board |
|----------|---------|------------------|
| 0 | PA0 | Built-in user LED |
| 1 | PA1 | User button (pulled up): low while pressed. HopperBASIC skips `AUTOEXEC` when it is held at boot |
| 2-7 | PA2-PA7 | Free |
| 8 | PB0 | **I2C SCL** (4k7 pull-up) |
| 9 | PB1 | **I2C SDA** (4k7 pull-up) |
| 10-15 | PB2-PB7 | Free |

Pins 8 and 9 carry the I2C bus to the file system EEPROM. The BIOS keeps them: `PinMode` will not
make them outputs, and `PinWrite` leaves them alone.

The 4-pin I2C header (GND, +5V, SCL, SDA) accepts an SSD1306 OLED module (address `0x3C`)
directly.

## Buttons and LEDs

| Control | Function |
|---------|----------|
| **Reset** (red) | Resets the CPU through the DS1813 (150 ms). |
| **NMI** (black) | Debounced. The BIOS treats it as Ctrl-C (sets the break flag read by `IsBreak`). |
| **User** (black) | On PA1 (GPIO pin 1), pulled up. The BIOS does not read it; HopperBASIC skips `AUTOEXEC` when it is held at boot. |
| **PWR** LED | Power. |
| **LED** | GPIO pin 0 (PA0). |

## Power

Powered from USB through the FTDI cable, about 600 mA available. The GPIO header has
GND and +5V pins for peripherals; keep the total within the USB limit.

# Hopper 6502 SBC v2

The next board, decided in [NextBoard.md](Research/NextBoard.md) (the design, its timing and the
reasons) and captured in [Boards/HopperSBCv2](../Boards/HopperSBCv2/HopperSBCv2.md) (the schematic,
both GALs' equations and fuse maps, simulated at 14 MHz). Not built yet; the emulator's
`HopperSbcV2` models it, wait states and all, and the BIOS built with `UART_16C550` runs on it.

## Chips

| Part | Function | Notes |
|------|----------|-------|
| W65C02S6TPG-14 | CPU | 14 MHz; 8 MHz with the bring-up oscillator. |
| 2 x CY7C199-15 (32K, 15 ns) | SRAM | `0x0000`-`0x7FFF` and `0x8000`-`0xFFFF`: no wait states at 14 MHz. |
| AT28C64B-15 (8K) | ROM | At `0xE000`, copied to RAM at reset; `/WE` tied high. |
| 2 x GAL22V10D-7LP | Glue | GAL 1 decodes; GAL 2 makes the strobes, wait states (RDY) and the combined IRQ. |
| W65C22S | VIA | GPIO, I2C (bit-banged), 1 ms timer, ROM switch. |
| TL16C550CN | UART | 1.8432 MHz crystal (Reggie-16's): 115200 baud, FIFOs, automatic RTS/CTS. |
| CompactFlash | Disk | 8-bit True IDE mode, 5 V, through a CF-to-IDE-44 adapter on a 2 mm 2 x 22 header. |
| DS1813-15 | Reset supervisor | Also resets the card. |

No 24AA512: the file system moves to the card. The I2C header stays (RTC, OLED).

## Address map

| Address | Use |
|---------|-----|
| `0x0000`-`0x00DF` | RAM (BIOS zero page `0x00`-`0x58`, applets above) |
| `0x00E0`-`0x00E7` | CompactFlash task file: data, error / feature, count, LBA 0-23, device, status / command |
| `0x00E8`-`0x00EF` | TL16C550C registers |
| `0x00F0`-`0x00FF` | VIA |
| `0x0100`-`0xDFFF` | RAM |
| `0xE000`-`0xFFFF` | ROM at reset (writes go to the RAM under it); after the copy, the BIOS's RAM copy, write-protected |

## ROM copy

At reset VIA PB7 is an input and a 10k pull-down holds it low: the ROM is read at `0xE000`. The
BIOS copies `0xE000`-`0xFFFF` onto itself (reads come from the ROM, writes go to the RAM
underneath), then drives PB7 high: the RAM copy carries on, and GAL 1 blocks writes to it. The
reset button brings the ROM back.

## Clock and wait states

A socketed oscillator: 14 MHz for use, 8 MHz for bring-up. A jumper can take the clock from the
Teensy adapter instead (a 2-pin header, squared by a socketed 74AHCT14 fitted only for that), down
to single steps. A 1 x 40 header carries the whole CPU bus and the wait-state strobes for
monitoring ([HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md), Bus monitor). GAL 2 holds RDY low for slow devices
(the `FAST` jumper selects the 14 MHz counts, which are also safe at 8 MHz). At 14 MHz the decode
reaches GAL 2 about when PHI2 first rises, so each device gets one of two counts depending on the
GAL's speed; at 8 MHz the lower one, except for a slow cycle right after another (back to back),
which always gets the higher one. Both are safe ([HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md), Wait states):

| Device | Waits at 14 MHz (`FAST` fitted) | Waits at 8 MHz (`FAST` open) |
|--------|--------------------------------:|-----------------------------:|
| RAM | 0 | 0 |
| CompactFlash | 6 or 7 | 4 or 5 |
| UART | 2 or 3 | 2 or 3 |
| VIA | 1 or 2 | 1 or 2 |
| ROM (reads, during the copy) | 2 or 3 | 1 or 2 |

A v2 BIOS is built with `CPU_14MHZ` (or `CPU_8MHZ` for bring-up), `W65C22_VIA` and
`UART_16C550`; v1 with `CPU_8MHZ`, `W65C22_VIA` and `ACIA_6850`.

## Serial port

115200 baud, 8N1 (divisor 1 from the 1.8432 MHz crystal, so 115200 is the fastest it can go), RTS/CTS flow control by the 16550
itself (MCR bit 5), XON/XOFF kept as an option. Same FTDI header as v1. The UART's interrupt is
active high; GAL 2 combines it with the VIA's into `/IRQ`.

## GPIO

| VIA pin | Use on the board |
|---------|------------------|
| PA0 | User LED |
| PA1 | User button (10k pull-up): low while pressed. HopperBASIC skips `AUTOEXEC` when it is held at boot |
| PA2-PA7 | Free |
| PB0, PB1 | I2C SCL, SDA (header) |
| PB2-PB6 | Free (the IDE-44 adapter carries no card-detect line, so PB6 is free too) |
| PB7 | ROM off (pulled down): high switches the ROM out |

## Power

5 V from the FTDI cable, as v1, or from a USB-B socket (a USB charger or PC, A-to-B cable).
A 3-pin jumper picks one: shunt on 1-2 for the FTDI cable, 2-3 for the socket. The socket's
data pins are not connected. There is no fuse on the socket's input.

## Open issues

- Timing figures and the GAL equations need a breadboard test (see NextBoard.md).

# Hopper 6502 SBC v3

The board after v2: **3.3 V, 6 MHz, SMD assembled by JLCPCB (the CPU and VIA in through-hole sockets)**, decided in
[Board3V3.md](Research/Board3V3.md) (the parts, the timing at 3.3 V, the banking and the two glue
designs). It keeps v2's BIOS copy; its serial port is an **FT245RL USB FIFO** (no UART), and it has **no CompactFlash**: the files live in the
flash (HF3), and `0xE0`-`0xE7` is an expansion select on a 2 x 8 header. v2 itself is unchanged.
Captured in TTLSim and laid out, not yet built; the emulator's `HopperSbcV3` models it, wait states, banking and flash
included, and the BIOS built with `USB_FT245` and `HOPPER_V3` runs on it.

## Chips

| Part | Function | Notes |
|------|----------|-------|
| W65C02S6TPLG-14 (PLCC-44, in a through-hole socket) | CPU | Run at 6 MHz (WDC rates it 8 MHz at 3.3 V). |
| IS61WV5128EDBLL-10 (512K, 10 ns, TSOP-II-44) | SRAM | 64K at a time; an 8K window at `0xC000` banks the rest. No wait states. |
| SST39VF040-70 (512K flash, PLCC-32 in a socket) | ROM and disk | The BIOS at its `0x0C000`-`0x0FFFF` (the fixed 8K read at `0xE000` at reset and copied to RAM, the bank copied to RAM page 9); the files everywhere else (480K, [FileSystem.md](FileSystem.md#v3-flash)). The BIOS can rewrite it. The socket is for the first program (a TL866) and for recovery. |
| 28 74LVC chips (SOIC; a 74LV21, a CD74AC161, a 74AHC273) | Glue | Decode, bank register, strobes, wait states (RDY) and the combined IRQ ([Board3V3.md](Research/Board3V3.md#the-glue-74lvc)). |
| W65C22S6TPLG-14 (PLCC-44, in a through-hole socket) | VIA | GPIO, I2C (bit-banged), 1 ms timer, ROM switch. |
| FT245RL (SSOP-28; FT240XS the alternate) | USB serial | A parallel FIFO on the bus: one USB cable for power and serial. VCC from USB 5 V, VCCIO 3.3 V. |
| 2 x 8 header | Expansion | D0-D7, A0-A2, `/EXP`, `/IORD`, `/IOWR`, 3.3 V, GND ([Board3V3.md](Research/Board3V3.md#the-expansion-header-2-x-8)). |
| 2 x 10 header | VIA ports | PA0, PA2-PA7, PB2-PB6, CA2, CB1, CB2, 3.3 V, GND ([Board3V3.md](Research/Board3V3.md#the-via-port-header-2-x-10)). |
| DS1818R-10 (SOT-23) | Reset supervisor | 3.3 V; also resets the bank register. |
| AMS1117-3.3 (SOT-223) | Regulator | 3.3 V from the USB 5 V. |
| YXC OT32256MJBA4SL, 6 MHz 3.3 V oscillator (3225, LCSC C2831399) | Clock | Soldered. |

No 24AA512 and no card: the file system is in the flash. The I2C header stays (RTC, OLED; both
run at 3.3 V).

## Address map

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

[MemoryMap.md](MemoryMap.md#banking-v3) has the bank register's bits.

## BIOS copy

At reset VIA PB7 is an input and a 10k pull-down holds it low: the flash is read at `0xE000`. The
BIOS sets the bank register to 6, copies `0xE000`-`0xFFFF` onto itself (reads come from the
flash, writes go to the RAM underneath), then drives PB7 high: the RAM copy carries on, and the
glue blocks writes to it. It then copies its bank (flash `0x0C000`-`0x0DFFF`) into RAM page 9
([BIOS.md](BIOS.md#the-bank-v3)). The reset button brings the flash back.

## Clock and wait states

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

## Serial port

The FT245RL is a FIFO between the CPU and USB: the PC sees a COM port (FTDI's driver), and the
baud rate set there does not matter. The glue gives it two registers:

| Address | Read | Write |
|---------|------|-------|
| `0xE8` | The next byte from the PC (RD#) | A byte to send (WR) |
| `0xE9` | Bit 7: a byte is waiting (RXF# low). Bit 6: room to send (TXE# low). Bit 0: the receive interrupt is on | Bit 0: the receive interrupt on (1) or off |

The interrupt (RXF# low with bit 0 set) joins the VIA's on `/IRQ`. Reset turns it off. Flow
control: bytes wait in the chip (128 to the CPU, 256 to the PC); when the chip is full USB holds
the PC, so nothing is lost. The BIOS turns the interrupt off while its own buffer is nearly full.

## GPIO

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

## Power

5 V from the USB socket (a PC or charger), regulated to 3.3 V. The same cable carries the serial
port. There is no fuse on the socket's input.

## Open issues

- Not captured yet: the capture (both glue designs) waits on TTLSim's 3.3 V parts.
- Timing figures and the glue logic need a bench test.

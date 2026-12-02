# Hopper 6502 SBC Hardware

The BIOS targets the **Hopper 6502 SBC** (PCB rev 12): a single-board 65C02 computer
with its serial port and VIA mapped into zero page (the `ZEROPAGE_IO` build).

Source material: the board's ReadMe, bill of materials and CPLD equations in the Hopper
repository (`Source/Projects/6502SBC/rev12` and `.../CPLD`).

## Chips

| Part | Function | Notes |
|------|----------|-------|
| WDC 65C02S | CPU | Use the `65C02S` BIOS. Any other 65C02 (no `RMB`/`SMB`/`BBR`/`BBS`): use the `Universal` BIOS. |
| AS6C1008 (128K) or 62256 (32K) | SRAM | 70 ns or faster. Use the 128K part for 48K or 56K of RAM (32-pin socket). |
| AT28C256 | Parallel EEPROM | Holds the BIOS. 150 ns or faster. |
| GAL20V8B-25LP or ATF22V10C | Address decoding | GAL20V8 recommended for 8 MHz (the ATF22V10C has been unreliable above 4 MHz). |
| W65C22 | VIA | 16 GPIO pins, I2C (bit-banged), 1 ms timer interrupt. |
| MC6850 | ACIA | Serial console. |
| 24AA512 (64K) or 24AA1026 (128K) | I2C EEPROM | File system storage, I2C address `0x50`. |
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

Which BIOS fits which CPLD image:

| BIOS | ROM start | Works with |
|------|-----------|------------|
| `65C02S/Hopper6502SBC/BIOS.hex` (8K) | `0xE000` | all three; 56K gives the most heap |
| `Universal/Hopper6502SBC/BIOS.hex` (16K) | `0xC000` | default or 48K |

The 48K and 56K images need the 128K SRAM. With 48K of RAM the BIOS reports about
46K bytes free at boot (user memory starts at `0x0B00`).

## Serial port

| Setting | Value |
|---------|-------|
| Speed | 57600 baud (3.6864 MHz X2) |
| Format | 8 data bits, no parity, 1 stop bit |
| Flow control | **XON/XOFF** (required for pasting HEX files and source) |
| Terminal | VT100; enable "implicit CR in every LF"; 80x25 or larger for the editor |
| Connector | FTDI 6-pin header (5 V TTL-232R-5V), plus Velleman and Waveshare FTDI-board headers |

Receive is interrupt driven. The BIOS sends XOFF when 240 of its 256 buffer bytes are full.
A `TERATERM.INI` with these settings is in `Kernel/Binaries` in the Hopper repository.

## GPIO and I2C

| GPIO pin | VIA pin | Use on the board |
|----------|---------|------------------|
| 0 | PA0 | Built-in user LED |
| 1-7 | PA1-PA7 | Free |
| 8 | PB0 | **I2C SCL** (4k7 pull-up) |
| 9 | PB1 | **I2C SDA** (4k7 pull-up) |
| 10-15 | PB2-PB7 | Free |

Pins 8 and 9 carry the I2C bus to the file system EEPROM. Do not drive them from a
program while the file system is in use.

The 4-pin I2C header (GND, +5V, SCL, SDA) accepts an SSD1306 OLED module (address `0x3C`)
directly.

## Buttons and LEDs

| Control | Function |
|---------|----------|
| **Reset** (red) | Resets the CPU through the DS1813 (150 ms). |
| **NMI** (black) | Debounced. The BIOS treats it as Ctrl-C (sets the break flag read by `IsBreak`). |
| **User** (black) | Not used by the BIOS. |
| **PWR** LED | Power. |
| **LED** | GPIO pin 0 (PA0). |

## Power

Powered from USB through the FTDI cable, about 600 mA available. The GPIO header has
GND and +5V pins for peripherals; keep the total within the USB limit.

# Hopper 6502 SBC Hardware

The BIOS targets the **Hopper 6502 SBC v2**: a single-board 65C02 computer with its CompactFlash
card, UART and VIA mapped into zero page. The next board, **v3**, is v2 with five
card slots, and is placed but not routed ([HopperSBCv3.md](../Boards/HopperSBCv3/HopperSBCv3.md)). An earlier **3.3 V
board** was designed and never built; its design and its software are archived
([Archive/HopperSBC_3V3](../Archive/HopperSBC_3V3/HopperSBCv3.md)).

# Hopper 6502 SBC v2

Decided in [NextBoard.md](Research/NextBoard.md) (the design, its timing and the reasons) and
captured in [Boards/HopperSBCv2](../Boards/HopperSBCv2/HopperSBCv2.md) (the schematic, both GALs'
equations and fuse maps). Built and running; the bench steps are in
[HopperSBCv2_Bring_Up.md](../Boards/HopperSBCv2/HopperSBCv2_Bring_Up.md). The emulator's
`HopperSbcV2` models it, wait states and all.

## Chips

| Part | Function | Notes |
|------|----------|-------|
| W65C02S6TPG-14 | CPU | 14.7456 MHz (above its 14 MHz rating, proven on the author's board); 8 MHz with the bring-up oscillator. The BIOS uses the 65C02S bit instructions (`RMB`/`SMB`/`BBR`/`BBS`), so it needs a W65C02S or an R65C02; it never uses `WAI`/`STP`. |
| 2 x CY7C199-15 (32K, 15 ns) | SRAM | `0x0000`-`0x7FFF` and `0x8000`-`0xFFFF`: no wait states at 14.7456 MHz. |
| AT28C64B-15 (8K) | ROM | At `0xE000`, copied to RAM at reset; `/WE` tied high. |
| 2 x GAL22V10D-7LP | Glue | GAL 1 decodes; GAL 2 makes the strobes, wait states (RDY) and the combined IRQ. |
| W65C22S | VIA | GPIO, I2C (bit-banged), 1 ms timer, ROM switch. |
| TL16C550CN | UART | 1.8432 MHz crystal (Reggie-16's): 115200 baud, FIFOs, automatic RTS/CTS. |
| CompactFlash | Disk | 8-bit True IDE mode, 5 V, through a CF-to-IDE-44 adapter on a 2 mm 2 x 22 header. |
| DS1813-15 | Reset supervisor | Also resets the card. |

The file system is on the card ([FileSystem.md](FileSystem.md)). The 4-pin I2C header (GND, +5V,
SCL, SDA) takes an SSD1306 OLED module (address `0x3C`) or an RTC directly.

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
BIOS copies `0xE020`-`0xFFFF` onto itself (reads come from the ROM, writes go to the RAM
underneath), then drives PB7 high: the RAM copy carries on, and GAL 1 blocks writes to it. The
reset button brings the ROM back.

## Clock and wait states

A socketed oscillator: 14.7456 MHz for use, 8 MHz for bring-up (10 MHz for slower parts: [HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md#slower-parts-and-other-clocks); 16 MHz, past the W65C02S's 14 MHz rating: [Timing at 16 MHz](../Boards/HopperSBCv2/HopperSBCv2.md#timing-at-16-mhz)). A jumper can take the clock from the
Teensy adapter instead (a 2-pin header, squared by a socketed 74AHCT14 fitted only for that), down
to single steps. A 1 x 40 header carries the whole CPU bus and the wait-state strobes for
monitoring ([HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md), Bus monitor). GAL 2 holds RDY low for slow devices
(the `FAST` jumper selects the fast counts, which are also safe at 8 MHz). At 14.7456 MHz the decode
reaches GAL 2 about when PHI2 first rises, so each device gets one of two counts depending on the
GAL's speed; at 8 MHz the lower one, except for a slow cycle right after another (back to back),
which always gets the higher one. Both are safe ([HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md), Wait states):

| Device | Waits at 14.7456 MHz (`FAST` fitted) | Waits at 8 MHz (`FAST` open) |
|--------|--------------------------------:|-----------------------------:|
| RAM | 0 | 0 |
| CompactFlash | 3 or 4 | 4 or 5 |
| UART | 2 or 3 | 2 or 3 |
| VIA | 1 or 2 | 1 or 2 |
| ROM (reads, during the copy) | 3 or 4 | 1 or 2 |

A v2 BIOS is built with `CPU_14MHZ` (the 14.7456 MHz can; `CPU_16MHZ` for a 16 MHz can, `CPU_10MHZ` for slower parts, `CPU_8MHZ` for bring-up), `W65C22_VIA` and
`UART_16C550`. The VIA timer interrupt is 1 ms: 16000 cycles at 16 MHz, 14746 at 14.7456 MHz, 10000 at 10 MHz, 8000 at 8 MHz.

## Serial port

| Setting | Value |
|---------|-------|
| Speed | **115200** baud (divisor 1 from the 1.8432 MHz crystal, so 115200 is the fastest it can go) |
| Format | 8 data bits, no parity, 1 stop bit |
| Flow control | **RTS/CTS**, done by the 16550 itself (MCR bit 5) |
| Terminal | VT100; enable "implicit CR in every LF"; 80x30 for the full-screen applets (edit, man, more, turbo) |
| Connector | FTDI 6-pin header (5 V TTL-232R-5V) |

Receive is interrupt driven. The UART's interrupt is active high; GAL 2 combines it with the
VIA's into `/IRQ`.

## GPIO

| GPIO pin | VIA pin | Use on the board |
|----------|---------|------------------|
| 0 | PA0 | User LED |
| 1 | PA1 | User button (10k pull-up): low while pressed. HopperBASIC skips `AUTOEXEC` when it is held at boot |
| 2-7 | PA2-PA7 | Free |
| 8 | PB0 | **I2C SCL** (4k7 pull-up, header) |
| 9 | PB1 | **I2C SDA** (4k7 pull-up, header) |
| 10-14 | PB2-PB6 | Free (the IDE-44 adapter carries no card-detect line, so PB6 is free too) |
| 15 | PB7 | ROM off (pulled down): high switches the ROM out |

The BIOS keeps pins 8 and 9 for I2C: `PinMode` will not make them outputs, and `PinWrite` leaves
them alone. It refuses pin 15, which keeps the ROM off.
Pins 16 to 31 are the lines of the v3 board's GPIO card ([API.md](API.md#gpio)).

## Buttons and LEDs

| Control | Function |
|---------|----------|
| **Reset** (SW1) | Resets the CPU and the card through the DS1813. |
| **NMI** (SW2) | The BIOS treats it as Ctrl-C (sets the break flag read by `IsBreak`). |
| **User** (SW3) | On PA1 (GPIO pin 1), pulled up. The BIOS does not read it. |
| **Power** LED (red) | Power. |
| **User** LED (green) | GPIO pin 0 (PA0). |
| **CF** LED (yellow) | Card activity (`/DASP`). |

## Power

5 V from the FTDI cable, or from a USB-B socket (a USB charger or PC, A-to-B cable).
A 3-pin jumper picks one: shunt on 1-2 for the FTDI cable, 2-3 for the socket. The socket's
data pins are not connected. There is no fuse on the socket's input.

## Open issues

- The 14.7456 MHz timing (PHI2 widths, the read set-up, the UART's address hold) needs a scope check on the board
  ([HopperSBCv2.md](../Boards/HopperSBCv2/HopperSBCv2.md), Open issues).

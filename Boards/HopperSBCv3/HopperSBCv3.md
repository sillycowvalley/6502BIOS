# Hopper SBC v3

The 3.3 V board: 8 MHz, all SMD, assembled by JLCPCB, 512K RAM banked through an 8K window at
`0xC000`, a 512K flash holding the BIOS and 480K of files (HF3), an expansion select on a 2 x 8
header, and USB (an FT245RL FIFO, no UART) for power and serial. No CompactFlash: files move by XMODEM (`RX`, `TX`). It is a new board beside v2 (the 5 V DIP board in
[Boards/HopperSBCv2](../HopperSBCv2/HopperSBCv2.md), which is ordered and unchanged).

**Status:** designed and captured in TTLSim at 3.3 V, 6 MHz. Both boards boot, print the banner
and answer `MEM` with no timing violations (the
[TTLSim results](../../Docs/Research/Board3V3.md#ttlsim-captures) and open issues are there).
The emulator (`HopperSbcV3`), the BIOS (`HOPPER_V3`) and the IDE (Debug → Board → Hopper 6502 SBC
v3) already run it.

| Document | What it holds |
|----------|---------------|
| [Board3V3.md](../../Docs/Research/Board3V3.md) | The design: parts, timing at 3.3 V, banking, the two glue designs, costs |
| [SmdBoard.md](../../Docs/Research/SmdBoard.md) | The research that led to it (the 5 V SMD options, superseded) |
| [Hardware.md](../../Docs/Hardware.md#hopper-6502-sbc-v3) | The board as the BIOS and programs see it |

## Files

| File | |
|------|---|
| `CPLD/HSBC3_CPLD.PLD` | Design 1 (rev E): the glue in one ATF1504ASV-15 (TQFP-100), CUPL; `/EXP` on pin 84; the FIFO's RD# (17), WR (19), TXE# (16), RXF# (90) and its status / control register at `0xE9` |
| `HopperSBCv3_CPLD.ttlproj` | Design 1 in TTLSim (Supply 3.3 V): the CPLD running `HSBC3_CPLD.PLD`, the v3 BIOS in the flash |
| `HopperSBCv3_74LVC.ttlproj` | Design 2 in TTLSim (Supply 3.3 V): 28 74LVC chips (a CD74AC161 counter), the same BIOS |
| `HopperSBCv3_74LVC.epro2` | The 74LVC board, laid out (unrouted), EasyEDA Pro 4.1 |
| `HopperSBCv3_74LVC.board.json` | Its description: what TTLSim's `reggie16-layout pass` lays the export out from |

## Layout (74LVC board)

Laid out by TTLSim's `reggie16-layout pass` from `HopperSBCv3_74LVC.board.json`, to TTLSim's
`PCB_LAYOUT_GUIDELINES.md`. Not routed.

| | |
|---|---|
| **Size** | 131.5 x 111 mm, four layers (JLC04161H-7628): GND plane on Inner1, VCC plane on Inner2; M3 holes 4.5 mm in from each corner |
| **Order** | **With JLCPCB's edge rails** (Add Edge Rails: yes): the USB-C socket's face is at the board's edge. The board's Document layer says so too |
| **West** | the bus header H2 (2 x 20, pin 1 south), the expansion header H3 + H4 (one 2 x 8: H3 the odd pins, outboard), I2C H5; every pin named on the silk |
| **East** | USB-C H1 (face flush with the edge), its CC resistors R9, R10, the AMS1117 U8 with C2 (input) and C8 (output), the FT245 U6 |
| **North** | CPU U1 and VIA U4 by the bus header, RAM U2 and flash U3 east of them, the bank register U116, U117, the address muxes U121, U122, the FIFO's U119, U120 |
| **Middle and south** | the glue in three rows of up to seven SOICs; the buttons RESET (SW3), NMI (SW1), USER (SW2) on the south edge, labels below them |
| **ICs** | every one at rotation 0, its decoupler at its supply pin, silk 1.6 mm from the IC's |
| **Checks** | `check` clean (labels, parts, holes, JLCPCB's SMD spacing, 2.5 mm from the edge but H1); the pass's records only (nets untouched, every other document byte for byte) |
| **Routing load** | 8.54 m/dm2, signal only (the planes carry VCC and GND): spanning trees 12.5 m. Two layers would be 12.1 every net, over the guidelines' 6.5, so four layers; expect Freerouting rather than EasyEDA's router |

Open issues:

1. **U1 and U4 on through-hole PLCC-44 sockets.** Michael fits no SMD part by hand, and the CPU and
   VIA have no LCSC number. Each keeps a 26 x 26 mm room for its socket. The capture moves them to
   TTLSim's TH socket package; then a new export and the pass again.
2. **Second supply pads.** The CPU's PLCC-44 footprint has two VDD pads (15.5 mm apart) and the
   RAM's TSOP-II-44 two VCC pads (11 mm apart); each chip's one decoupler is at one of them.


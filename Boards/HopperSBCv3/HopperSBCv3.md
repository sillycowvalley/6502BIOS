# Hopper SBC v3

The 3.3 V board: 6 MHz, SMD assembled by JLCPCB (the CPU and VIA in through-hole PLCC-44 sockets), 512K RAM banked through an 8K window at
`0xC000`, a 512K flash holding the BIOS and 480K of files (HF3), an expansion select on a 2 x 8
header, and USB (an FT245RL FIFO, no UART) for power and serial. No CompactFlash: files move by XMODEM (`RX`, `TX`). It is a new board beside v2 (the 5 V DIP board in
[Boards/HopperSBCv2](../HopperSBCv2/HopperSBCv2.md), which is ordered and unchanged).

**Status:** designed, captured in TTLSim at 3.3 V, 6 MHz, laid out; being routed again from a corrected DSN (the first route crossed the USB-C's shell pad and peg holes, see Layout). It boots, prints the banner
and answers `MEM` with no timing violations (the
[TTLSim results](../../Docs/Research/Board3V3.md#ttlsim-capture) and open issues are there).
The emulator (`HopperSbcV3`), the BIOS (`HOPPER_V3`) and the IDE (Debug → Board → Hopper 6502 SBC
v3) already run it.

| Document | What it holds |
|----------|---------------|
| [Board3V3.md](../../Docs/Research/Board3V3.md) | The design: parts, timing at 3.3 V, banking, the 74LVC glue, costs |
| [SmdBoard.md](../../Docs/Research/SmdBoard.md) | The research that led to it (the 5 V SMD options, superseded) |
| [Hardware.md](../../Docs/Hardware.md#hopper-6502-sbc-v3) | The board as the BIOS and programs see it |

## Files

| File | |
|------|---|
| `HopperSBCv3_74LVC.ttlproj` | The board in TTLSim (Supply 3.3 V): 28 74LVC chips of glue (a CD74AC161 counter), the v3 BIOS in the flash |
| `HopperSBCv3_74LVC.epro2` | The board, laid out, with the first route (withdrawn: see Layout), EasyEDA Pro 4.1 |
| `HopperSBCv3_74LVC.dsn`, `.ses`, `.rules` | Freerouting's input (TTLSim's `reggie16-layout dsn`), its session (the route) and its rules |
| `HopperSBCv3_74LVC.board.json` | Its description: what TTLSim's `reggie16-layout pass` lays the export out from |

## Layout

Laid out by TTLSim's `reggie16-layout pass` from `HopperSBCv3_74LVC.board.json`, to TTLSim's
`PCB_LAYOUT_GUIDELINES.md`; routed on Freerouting 2.5 from `HopperSBCv3_74LVC.dsn`, its session
`HopperSBCv3_74LVC.ses` written into the board by TTLSim's `reggie16-layout session`.

| | |
|---|---|
| **Size** | 128.5 x 142 mm, four layers (JLC04161H-7628): GND plane on Inner1, VCC plane on Inner2; M3 holes 4.5 mm in from each corner |
| **Order** | **With JLCPCB's edge rails** (Add Edge Rails: yes): the USB-C socket's face is at the board's edge. The board's Document layer says so too |
| **West** | the bus header H2 (2 x 20, pin 1 south), the VIA port header H6 + H7 (one 2 x 10, [Board3V3.md](../../Docs/Research/Board3V3.md#the-via-port-header-2-x-10)), the expansion header H3 + H4 (one 2 x 8), I2C H5, north to south; each two-strip header's odd pins outboard, pin 1 south; every pin named on the silk |
| **East** | USB-C H1 (face flush with the edge), its CC resistors R9, R10, the AMS1117 U8 with C2 (input) and C8 (output), the FT245 U6 |
| **North** | CPU U1 and VIA U4 in their through-hole PLCC-44 sockets (23.2 mm) by the bus header, their pull-ups R1, R3, R5, R8 in the band between them and R6, R7 east of the VIA; RAM U2 and flash U3 east of them, the bank register U116, U117, the address muxes U121, U122, the FIFO's U119, U120 |
| **Middle and south** | the glue in three rows of up to seven SOICs, 22 mm apart; the buttons RESET (SW3), NMI (SW1), USER (SW2) on the south edge, labels below them |
| **ICs** | every one at rotation 0, its decoupler at its supply pin, silk 1.6 mm from the IC's; every supply pad within 10 mm of a decoupler but the CPU socket's west VDD pad (below) |
| **Checks** | `check` clean (labels, parts, holes, JLCPCB's SMD spacing, 2.5 mm from the edge but H1); the pass's records only (nets untouched, every other document byte for byte) |
| **Routing load** | 7.96 m/dm2, signal only (the planes carry VCC and GND): spanning trees 14.5 m. Two layers would be 11.0 every net, over the guidelines' 6.5, so four layers; routed on Freerouting |

**Decoupling at the CPU.** The CPU socket carries VDD on two pads, 17.8 mm apart. Both share C11,
at the east one: Michael's choice, routed as it is. The RAM's two VCC pads are served by C12 at the
north one and C3, 4.6 mm from the south one.

**The DSN is corrected by hand for this round.** TTLSim's `reggie16-layout dsn` writes the USB-C
socket H1's four shell pads (pin 7, plated slots) as top-only SMD pads and leaves out the
footprint's two unplated peg holes (Ø0.6 mm), and its `routed` check is blind to both; the first
route ran RDY across a shell pad on Bottom (a short to GND) and GND and VBUS tracks over the peg
holes, which EasyEDA's DRC found. `HopperSBCv3_74LVC.dsn` therefore carries the shell pads as
through-hole on all four layers and a 1.2 mm keep-out on Top and Bottom at each peg hole
(the hole and EasyEDA's 0.3 mm hole clearance), and the route is checked at H1 by hand as well as
by `routed`. The DSN goes back to being `dsn`'s output when TTLSim's fix lands.

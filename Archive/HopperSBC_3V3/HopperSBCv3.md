# The 3.3 V board, archived

**Retired: never ordered or built.** The name v3 now belongs to the 5 V board with card slots,
[Boards/HopperSBCv3](../../Boards/HopperSBCv3/HopperSBCv3.md). The documents and files here still say v3 for this
3.3 V board.

The 3.3 V board: 6 MHz, SMD assembled by JLCPCB (the CPU and VIA in through-hole PLCC-44 sockets), 512K RAM banked through an 8K window at
`0xC000`, a 512K flash holding the BIOS and 480K of files (HF3), an expansion select on a 2 x 8
header, and USB (an FT245RL FIFO, no UART) for power and serial. No CompactFlash: files move by XMODEM (`RX`, `TX`). It is a new board beside v2 (the 5 V DIP board in
[Boards/HopperSBCv2](../../Boards/HopperSBCv2/HopperSBCv2.md), which is ordered and unchanged).

**Status:** designed, captured in TTLSim at 3.3 V, 6 MHz, laid out and routed; DRC clean bar the Channel ID rows of Import Changes (apply them: EasyEDA renumbers ids on open); not ordered (the open items for an order are under [Before an order](#before-an-order)). It boots, prints the banner
and answers `MEM` with no timing violations (the
[TTLSim results](Board3V3.md#ttlsim-capture) and open issues are there).
Its BIOS ran on its emulation (`HopperSbcV3`) in the IDE; both are archived here ([Software.md](Software.md)).

**Wait counter in a fast cycle.** U123's `/CLR` (U112 NAND of `/IOBLK`, `/FRDP`) is released during PHI1 of every cycle, so at each PHI2 rise of a fast cycle the counter can step to 1 for about a gate delay before the clear returns. It is harmless: every use of CNT0-CNT2 is gated by a select (`VIAH`, `EXH` or `FDATH`), and TTLSim reports no violations.

| Document | What it holds |
|----------|---------------|
| [Board3V3.md](Board3V3.md) | The design: parts, timing at 3.3 V, banking, the 74LVC glue |
| [SmdBoard.md](SmdBoard.md) | The research that led to it (the 5 V SMD options, superseded) |
| [Software.md](Software.md) | The board as the BIOS and programs saw it, its BIOS, file system, shell and emulation |
| [HopperSBCv3_Decode.png](Infographics/HopperSBCv3_Decode.png) | The address decode as a block diagram, traced from the capture ([source](Infographics/HopperSBCv3_Decode.html)) |

## Files

| File | |
|------|---|
| `HopperSBCv3_74LVC.ttlproj` | The board in TTLSim (Supply 3.3 V): 28 74LVC chips of glue (a CD74AC161 counter), the v3 BIOS in the flash |
| `HopperSBCv3_74LVC.epro2` | The board, laid out and routed, EasyEDA Pro 4.1 |
| `HopperSBCv3_74LVC.dsn`, `.ses`, `.rules` | Freerouting's input (TTLSim's `reggie16-layout dsn`), its session (the route) and its rules |
| `HopperSBCv3_74LVC.zip`, `_BOM.csv`, `_CPL.csv` | The Gerbers and drill files (EasyEDA), the BOM and the pick-and-place file for JLCPCB; order with Add Edge Rails |
| `HopperSBCv3_74LVC.board.json` | Its description: what TTLSim's `reggie16-layout pass` lays the export out from |

## Layout

Laid out by TTLSim's `reggie16-layout pass` from `HopperSBCv3_74LVC.board.json`, to TTLSim's
`PCB_LAYOUT_GUIDELINES.md`; routed on Freerouting 2.5 from `HopperSBCv3_74LVC.dsn`, its session
`HopperSBCv3_74LVC.ses` written into the board by TTLSim's `reggie16-layout session`.

| | |
|---|---|
| **Size** | 128.5 x 142 mm, four layers (JLC04161H-7628): GND plane on Inner1, VCC plane on Inner2; M3 holes 4.5 mm in from each corner |
| **Order** | **With JLCPCB's edge rails** (Add Edge Rails: yes): the USB-C socket's face is at the board's edge. The board's Document layer says so too |
| **West** | the bus header H2 (2 x 20, pin 1 south), the VIA port header H6 + H7 (one 2 x 10, [Board3V3.md](Board3V3.md#the-via-port-header-2-x-10)), the expansion header H3 + H4 (one 2 x 8), I2C H5, north to south; each two-strip header's odd pins outboard, pin 1 south; every pin named on the silk |
| **East** | USB-C H1 (face flush with the edge), its CC resistors R9, R10, the AMS1117 U8 with C2 (input) and C8 (output), the FT245 U6 |
| **North** | CPU U1 and VIA U4 in their through-hole PLCC-44 sockets (23.2 mm) by the bus header, their pull-ups R1, R3, R5, R8 in the band between them and R6, R7 east of the VIA; RAM U2 and flash U3 east of them, the bank register U116, U117, the address muxes U121, U122, the FIFO's U119, U120 |
| **Middle and south** | the glue in three rows of up to seven SOICs, 22 mm apart; the buttons RESET (SW3), NMI (SW1), USER (SW2) on the south edge, labels below them |
| **ICs** | every one at rotation 0, its decoupler at its supply pin, silk 1.6 mm from the IC's; every supply pad within 10 mm of a decoupler but the CPU socket's west VDD pad (below) |
| **Checks** | `check` clean (labels, parts, holes, JLCPCB's SMD spacing, 2.5 mm from the edge but H1); the pass's records only (nets untouched, every other document byte for byte) |
| **Routing load** | 7.96 m/dm2, signal only (the planes carry VCC and GND): spanning trees 14.5 m. Two layers would be 11.0 every net, over the guidelines' 6.5, so four layers; routed on Freerouting |
| **Route** | 3,922 track segments, 624 vias, 15.0 m of track: signal at 0.254 mm on Top and Bottom; every SMD supply pin through a via, or a through-hole pad, to its plane |
| **Routed checks** | TTLSim's `routed`: clean. Every signal net joined by its own copper (146 of 146); nothing under 0.152 mm; no stacked via; copper 6.00 mm or more from an M3 hole's centre; nothing within 0.3 mm of the USB-C's two peg holes; the GND plane (Inner1) and the VCC plane (Inner2) each one piece, 95 % of the board, every GND pin (128) and VCC pin (99) on its plane |

**Decoupling at the CPU.** The CPU socket carries VDD on two pads, 17.8 mm apart. Both share C11,
at the east one: the maintainer's choice, routed as it is. The RAM's two VCC pads are served by C12 at the
north one and C3, 4.6 mm from the south one.

## Before an order

Checked on JLCPCB on 2026-12-07, for five boards.

- **74LVC10 (U111, U114, U127).** C2878730 (SN74LVC10ADR, 40 in stock) has no JLC assembly data:
  JLC's order page says it "will be completed after the order paid", one more day. EasyEDA's
  library has its footprint and 3D model, so nothing on the board changes. The candidate
  replacement is C2878718 (SN74ALVC10DR, TI, SOIC-14, same pinout, 250 in stock). It is faster, but
  its inputs are not 5 V tolerant. Every input of the three gates is a 3.3 V signal here, and RWB
  and PHI2 also reach H2, so an expansion card must not drive those at 5 V. The swap is the maintainer's
  decision, and it may show the same note: JLC's assembly-data flag cannot be seen before the BOM
  page. Swap it on JLC's BOM page; the footprint is the same, so there is no re-route and the CPL
  stands. The source of C2878730 is TTLSim's `EasyEdaSmdParts.cs`.
- **H6/H7 in the BOM.** Their line carries C32713274, an 8-pin header, which TTLSim uses as a
  placeholder for 1 x 10 headers. Leave H6/H7 out of JLC's assembly, or change the line to a
  1 x 10 such as C57369.
- **Thin stock**: enough for five boards, but check on the day. C7664 74LVC157 (133, need 10),
  C1523332 CD74AC161M (131, need 5), C1349067 IS61WV5128 (85, need 5), C72255 PLCC-44 socket
  (351, need 10), C143297 DS1818R-10 (705, need 5).

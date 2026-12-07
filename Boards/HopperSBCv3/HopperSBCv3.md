# Hopper SBC v3

The 3.3 V board: 8 MHz, all SMD, assembled by JLCPCB, 512K RAM banked through an 8K window at
`0xC000`, a 512K flash holding the BIOS and 480K of files (HF3), an expansion select on a 2 x 8
header, and USB (an FT245RL FIFO, no UART) for power and serial. No CompactFlash: files move by XMODEM (`RX`, `TX`). It is a new board beside v2 (the 5 V DIP board in
[Boards/HopperSBCv2](../HopperSBCv2/HopperSBCv2.md), which is ordered and unchanged).

**Status:** designed and captured in TTLSim at 3.3 V. The CPLD board boots, prints its banner
and answers `MEM` with no timing violations; the 74LVC board boots but loses typed input (see
the [TTLSim results](../../Docs/Research/Board3V3.md#ttlsim-captures) and open issues there).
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
| `CPLD/HSBC3_CPLD.PLD` | Design 1 (rev D): the glue in one ATF1504ASV-15 (TQFP-100), CUPL; `/EXP` on pin 84; the FIFO's RD# (17), WR (19), TXE# (16), RXF# (90) and its status / control register at `0xE9` |
| `HopperSBCv3_CPLD.ttlproj` | Design 1 in TTLSim (Supply 3.3 V): the CPLD running `HSBC3_CPLD.PLD`, the v3 BIOS in the flash |
| `HopperSBCv3_74LVC.ttlproj` | Design 2 in TTLSim (Supply 3.3 V): 30 74LVC chips (a CD74AC161 counter), the same BIOS |

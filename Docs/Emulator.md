# Hopper 6502 SBC Emulator

`src/Hopper6502.Emu` emulates two boards. It has no UI; the IDE drives it through `EmulatorSession`.

| Board | Class | What it has |
|-------|-------|-------------|
| **Hopper 6502 SBC v1** ([Hardware.md](Hardware.md), PCB rev 12) | `HopperSbc` | 65C02 at 8 MHz, RAM from `0x0000` (32K, 48K or 56K), ROM above it, 6850 ACIA at `0xEC`-`0xED`, 65C22 VIA at `0xF0`-`0xFF`, 24AA512 EEPROM on the VIA's bit-banged I2C (port B: SCL = PB0, SDA = PB1). No wait states. |
| **Hopper 6502 SBC v2** ([Hardware.md](Hardware.md#hopper-6502-sbc-v2), [NextBoard.md](Research/NextBoard.md)) | `HopperSbcV2` | W65C02S at 14 MHz (8 MHz for bring-up), 64K RAM, 28C64 8K ROM at `0xE000` (switched off by VIA PB7), CompactFlash at `0xE0`-`0xE7`, TL16C550C UART at `0xE8`-`0xEF`, VIA at `0xF0`-`0xFF`, I2C header (no EEPROM), wait states. |
| **Hopper 6502 SBC v3** ([Hardware.md](Hardware.md#hopper-6502-sbc-v3), [Board3V3.md](Research/Board3V3.md)) | `HopperSbcV3` | 3.3 V: W65C02S at 6 MHz, 512K RAM banked through an 8K window at `0xC000` (bank register at `0xDF`, readable), 512K flash (`Sst39Flash`, SST39VF040: the BIOS at `0x0C000`-`0x0FFFF`, its fixed 8K read at `0xE000` until VIA PB7 switches it off; the HF3 files around it), the expansion select at `0xE0`-`0xE7` (`IExpansionDevice`), FT245R USB FIFO at `0xE8` / `0xE9` (`Ft245Fifo`), VIA at `0xF0`-`0xFF`, wait states expansion 4, FIFO 1, VIA 1, flash reads 1 (one more back to back). No CompactFlash. |

Both derive from `HopperBoard`, which holds the CPU, the VIA, the I2C bus, the serial port
(`ISerialPort`: `Acia6850`, `Uart16C550` or `Ft245Fifo`) and the debugger's run and step controls.

## Fidelity

- **CPU**: WDC 65C02 with the Rockwell bit instructions (`RMB`/`SMB`/`BBR`/`BBS`), `WAI` and `STP`,
  decimal mode with valid N/Z flags, cycle counts including the page-crossing and decimal penalties.
  It passes Klaus Dormann's 6502 functional test and 65C02 extended opcodes test
  (`tests/Hopper6502.Emu.Tests/KlausFunctionalTests.cs`, run when `KLAUS_TESTS_DIR` is set).
- **ACIA** (v1): transmission is immediate (TDRE is always set). Received bytes queue on the host side and
  reach the data register no faster than one per byte time at 57600 baud, and never overrun: the
  next byte waits until the CPU has read the last one. A transmitted XOFF holds input until XON.
- **UART** (v2, `Uart16C550`): all eight registers with the divisor latch (LCR bit 7); 16-byte
  receive and transmit FIFOs with trigger levels 1, 4, 8 and 14; the interrupts in the chip's
  priority order (overrun, received data at the trigger level, character timeout after four
  character times, transmitter empty, modem status). A character takes start + data + parity + stop
  bits times 16 times the divisor at the 1.8432 MHz crystal (1215 CPU cycles at 115200 baud and
  14 MHz), both ways: a byte written appears on the terminal when it has been shifted out, and the
  host sends no faster than the line allows. Automatic flow control (MCR bit 5): auto-CTS holds the
  transmitter while the host's CTS is off; auto-RTS turns RTS off at the trigger level (15 bytes for
  trigger 14) and the host stops sending, so pasting never overruns. A byte that arrives at a full
  FIFO is lost with the overrun bit set. XON/XOFF is honoured as on v1. Loopback (MCR bit 4) is
  modelled. A divisor of 0 stops the line until the firmware sets one. Not modelled: parity,
  framing and break errors.
- **VIA**: ports, both timers and the interrupt flags; enough for the BIOS's 1 ms tick, GPIO and I2C.
- **EEPROM** (v1): 64 KB, 128-byte pages, starts erased (`0xFF`). `Eeprom.WriteCycleCycles` sets the
  write-cycle time (0 = instant, the default); during a write cycle the chip does not acknowledge.
- **CompactFlash** (v2, `CompactFlash`): the eight True IDE task-file registers over a disk image of
  512-byte sectors (32 MB by default); IDENTIFY, READ / WRITE SECTORS (LBA), SET FEATURES 8-bit
  mode. Until SET FEATURES `0x01` the data register moves 16-bit words of which the 8-bit bus sees
  only the low byte, as on the real card. `BusyCyclesPerSector` adds a card access time (0 = instant).
- **v2 ROM**: at reset PB7 is an input and its pull-down keeps the ROM mapped for reads at
  `0xE000`-`0xFFFF`; writes there go to the RAM underneath. When the firmware drives PB7 high the RAM
  copy is read instead and writes to `0xE000`-`0xFFFF` are ignored (write protection). Reset brings
  the ROM back. The board has no card detect (the CF-to-IDE-44 adapter has no such line; PB6 is a
  free pin): with no card in the adapter (`CardInserted` false) the CF registers read `0xFF` and
  writes to them are lost. The reset button resets the CPU, the VIA and the card, not the UART
  (its MR is tied low); a power cycle resets it too.
- **v2 wait states**, as GAL 2 counts them (Boards/HopperSBCv2, `HSBC2_STB.PLD`), on every bus
  cycle including the CPU's dummy cycles: a CF, UART or VIA access or a ROM read is held for W
  PHI2 rises (`Counts`): CF 7, UART 3, VIA 2, ROM 3 with the FAST jumper fitted; CF 5, UART 3,
  VIA 2, ROM 2 with it open. That is W wait cycles when the bus cycle before was also slow (the
  rise that ends one count clears it, so back-to-back slow cycles each wait the full count) or
  when GAL 2 misses the cycle's first PHI2 rise (14 MHz at the slowest corner), else W - 1 (8 MHz,
  `FirstRiseCounted`). They are added to `Cycles` (and counted in `WaitCycles`), and the devices
  see them. The boot test ROM (`Boards/HopperSBCv2/BootTest.hex`) takes the same cycles as in
  TTLSim's simulation of the board at 14 MHz and at 8 MHz with FAST fitted and open.
- **v2 empty sockets**, for the bring-up's stages: `LowRamFitted` (U2), `HighRamFitted` (U3) and
  `UartFitted` (U8), all true by default. A read of an empty socket returns the last byte on the
  data bus, as the bus holds it; a write to one is lost.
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
- **Dummy cycles**: the CPU makes every cycle a bus cycle: its index cycles, the second read of a
  read-modify-write and the other cycles that read nothing useful go to `IBus.Idle` with the
  address the W65C02S puts on the bus (no side effects), in bus order.
- **IRQ**: serial port OR VIA on both boards (v2's GAL 2 combines the UART's active-high interrupt).
- **Idle fast-forward** (`FastForward`, on by default): `RunCycles` follows loops. When a loop
  comes back to where it began with the same registers (and `Waiting`), having done nothing but
  read RAM or ROM with no wait state (no write, no device register, no empty socket, no interrupt
  taken), every pass after it would run the same way until a device's next event (a timer running
  out, a byte to move, a card ready). Those passes are counted instead of run: `Cycles` jumps by
  whole passes and the devices are clocked by the same cycles at once, stopping short of the event
  and of the end of the run. Nothing skips past an interrupt that is due, an NMI, or a breakpoint
  inside the loop. The state afterwards is the same, to the cycle, as running the passes
  (`FastForwardTests` checks every board on and off). The BIOS waiting at its prompt (polling its
  receive buffer in RAM between the 1 ms ticks) and `WAI` are skipped this way: idling runs about
  150 times faster. A delay loop that counts in a register changes it every pass and is run.
  `FastForwardedCycles` counts the cycles skipped. `Step`, the debugger's steps and the profiler
  never skip.
- **Time** is counted in CPU cycles at `ClockHz` (8 MHz on v1; 14 MHz or 8 MHz on v2; 6 MHz on v3). Nothing is
  tied to wall-clock time: the caller decides how fast to run it.

## Threading

Run the board on one thread (the emulation thread). These members may be called from any thread:
`Receive`, `PressNmi`, `RequestPause` and `TakeOutput`. Everything else, including changing
`Breakpoints`, belongs on the emulation thread or between runs. The `Transmitted` event is raised
on the emulation thread; a UI that would rather poll sets `BufferOutput` and calls `TakeOutput`.

## HopperBoard (both boards)

| Member | Purpose |
|--------|---------|
| `Model`, `Name` | `BoardModel.V1` or `V2`; "Hopper 6502 SBC v1" or "Hopper 6502 SBC v2". |
| `LoadRom(byte[] image, ushort origin)` | Puts an image in the ROM, normally `AssemblyResult.Image` at `AssemblyResult.Origin`. On v2 it must lie within `0xE000`-`0xFFFF`. |
| `Reset()` | The reset button: CPU and devices reset; RAM, ROM and the disk kept. |
| `PowerCycle()` | Clears RAM and pending input, then resets. ROM and the disk kept. |
| `PressNmi()` | The NMI button (the BIOS treats it as `<Ctrl><C>`). |
| `RunCycles(long cycles)` | Runs about that many cycles. Returns a `RunResult` (below). |
| `Step()` | Exactly one CPU step (an instruction, or entering an interrupt). Returns cycles used, wait states included. |
| `StepInto(long maxCycles)` | Debugger step: one instruction. An interrupt taken first runs to completion. |
| `StepOver(long maxCycles)` | As `StepInto`, but a `JSR` runs until it returns to the next instruction. |
| `StepOut(long maxCycles)` | Runs until the current subroutine's `RTS` (or `RTI`) returns. |
| `RequestPause()` | Makes a running `RunCycles` or step return `Paused` before its next instruction. |
| `Breakpoints` | `HashSet<ushort>` of addresses. A run stops *before* executing an instruction at one. |
| `Cpu` | Registers `A`, `X`, `Y`, `SP`, `PC`, `P` (and flag constants `FlagN` ... `FlagC`), `Cycles`, `Stopped`, `Waiting`, `LastOpcode`. |
| `FastForward`, `FastForwardedCycles` | Idle fast-forward on (default) or off, and the cycles it skipped (see Fidelity). |
| `Cycles`, `WaitCycles`, `ElapsedTime`, `ClockHz` | Cycles since the board was created (wait states included), the wait cycles alone, the same as emulated time, and the clock. |
| `RomStart` | The lowest address the ROM may start at. |
| `Peek(ushort)`, `PeekMemory(ushort start, int length)` | Memory as the debugger sees it: no side effects on I/O registers. |
| `Poke(ushort, byte)` | Writes what the debugger sees, ROM included, I/O bypassed. |
| `Read`, `Write` | The CPU's view (I/O side effects, ROM writes ignored, v2 wait states). |
| `Receive(byte)`, `Receive(IEnumerable<byte>)`, `Receive(string)` | Text typed or pasted on the terminal. Enter is `"\r"`. |
| `Transmitted` | Event: each byte the firmware sends to the terminal. |
| `BufferOutput`, `TakeOutput()` | Opt-in queue of transmitted bytes, drained by `TakeOutput`. |
| `Serial`, `Via`, `I2c` | The devices (`Serial.PendingCount`, `Serial.InputPaused`, `Via.A.Pins` for the LED on PA0). |

## HopperSbc (v1)

| Member | Purpose |
|--------|---------|
| `HopperSbc(int ramKilobytes = 32, long clockHz = 8_000_000)` | 32, 48 or 56 KB of RAM; ROM is everything above (`RomStart`). A 16K ROM at 0xC000 fits with 32 or 48 (not 56, whose ROM starts at 0xE000), as on the real board (Docs/Hardware.md); the IDE picks 48 for it. |
| `RamSize` | Bytes of RAM. |
| `LoadEeprom(string)`, `SaveEeprom(string)` | EEPROM contents to and from a 64 KB file (keeps files between sessions). |
| `Acia`, `Eeprom` | The ACIA (`PendingCount`, `StoppedByXoff`) and the EEPROM (`Data`). |

## HopperSbcV2 (v2)

| Member | Purpose |
|--------|---------|
| `HopperSbcV2(long clockHz = 14_000_000, int cardSectors = 65536, bool fastJumper = true)` | The board at 14 MHz (or `BringUpClockHz`, 8 MHz) with a blank card (32 MB by default) and the FAST jumper fitted or open. |
| `Uart`, `Card` | The TL16C550C (`Uart16C550`) and the CompactFlash card (`CompactFlash`: `Image`, `Sectors`, `EightBit`). |
| `LoadCard(string)`, `SaveCard(string)` | The card image to and from a file (its length sets the card's size). |
| `Rom`, `RomEnabled`, `LoadRam`, `PeekRam` | The ROM chip's 8K; true while the ROM is mapped (PB7 low); RAM loads and reads that bypass I/O and the ROM. |
| `FastJumper`, `Counts` | The FAST jumper (J1, fitted by default) and the PHI2 rises it makes GAL 2 count (`WaitCounts.FastFitted` or `FastOpen`); may be changed between runs. |
| `FirstRiseCounted` | True when GAL 2 sees a slow cycle's first PHI2 rise, saving it a wait: true at 8 MHz, false at 14 MHz (the slowest corner); may be changed between runs. |
| `CardInserted` | A card in the adapter (default true); without one the CF registers read `0xFF`. |
| `Uart.HostClearToSend`, `Uart.HardwareFlowControl`, `Uart.SoftwareFlowControl` | The terminal's side of the line: its CTS, whether it honours RTS, whether it honours XOFF (all true by default). |

## HopperSbcV3 (v3)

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

`RunResult` says why a run or step returned:

| Value | Meaning |
|-------|---------|
| `Completed` | The cycles ran, or the step got where it was going. |
| `Breakpoint` | The next instruction is at a breakpoint. |
| `Stopped` | The CPU executed `STP`; only `Reset` restarts it. |
| `Paused` | `RequestPause` was called. |
| `TimedOut` | A step used its `maxCycles` without getting there (an endless loop). |

`RunCycles` ignores a breakpoint at the instruction it starts on, so "continue" leaves a
breakpoint; `StepOut` does the same. `StepInto` and `StepOver` stop at breakpoints met on the way,
including inside a stepped-over subroutine or an interrupt handler.

## Typical use

```csharp
AssemblyResult bios = Assembler.Assemble(@"Kernel\BIOS.asm");
var board = new HopperSbc(48);
board.LoadRom(bios.Image, (ushort)bios.Origin);
board.LoadEeprom(eepromPath);               // if one was saved last time
board.Transmitted += b => terminal.Write(b);
board.Reset();

// emulation thread: run in slices, about 10 ms of emulated time each
while (running)
{
    RunResult result = board.RunCycles(80_000);
    if (result != RunResult.Completed) { ShowStopped(result, board.Cpu.PC); break; }
    PaceToWallClock(board.ElapsedTime);
}
board.SaveEeprom(eepromPath);
```

On v2 the ROM is the BIOS built with the v2 symbols (`HopperSbcDefinesFor(2, clockHz)`) and the disk
is the card (`LoadCard`, `SaveCard`); ROM programs can also set up the UART and the card themselves
(`tests/TestData/BoardV2/CfTest.asm` is an example, run by `BoardV2Tests` in the integration tests).

To upload an applet, type `HEX NAME` and then `Receive(applet.ToIntelHex())`. The BIOS reads one
character after the end record, so the rest of its CR/LF arrives at the prompt as an empty line.

## Open issues

- The original BIOS (`tests/TestData/Kernel`) waits `Time.Delay(5)` after each EEPROM page write,
  with no ACK polling: 4-5 ms, as the count starts part-way through a 1 ms tick, while the
  24AA512's write cycle may take up to 5 ms. With `WriteCycleCycles` above about 34000 (4.25 ms at
  8 MHz) its large uploads lose pages, so the integration tests use 32000 (4 ms). The new BIOS
  polls the chip for its ACK and is not affected.
- v2: the CF card answers at once unless `BusyCyclesPerSector` is set; real card access times are
  not known until a card is measured on the breadboard. The v2 wait-state counts come from GAL 2's
  design (NextBoard.md) and are unproven on hardware.

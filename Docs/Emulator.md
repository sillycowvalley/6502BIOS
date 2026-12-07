# Hopper 6502 SBC Emulator

`src/Hopper6502.Emu` emulates two boards. It has no UI; the IDE drives it through `EmulatorSession`.

| Board | Class | What it has |
|-------|-------|-------------|
| **Hopper 6502 SBC v1** ([Hardware.md](Hardware.md), PCB rev 12) | `HopperSbc` | 65C02 at 8 MHz, RAM from `0x0000` (32K, 48K or 56K), ROM above it, 6850 ACIA at `0xEC`-`0xED`, 65C22 VIA at `0xF0`-`0xFF`, 24AA512 EEPROM on the VIA's bit-banged I2C (port B: SCL = PB0, SDA = PB1). No wait states. |
| **Hopper 6502 SBC v2** ([Hardware.md](Hardware.md#hopper-6502-sbc-v2), [Board3V3.md](Research/Board3V3.md)) | `HopperSbcV2` | 3.3 V: W65C02S at 8 MHz, 512K RAM banked through an 8K window at `0xC000` (bank register at `0xDF`), 512K flash (SST39VF040: the BIOS at `0x0E000`, read at `0xE000` until VIA PB7 switches it off), CompactFlash at `0xE0`-`0xE7` (card detect on PB6), TL16C550C UART at `0xE8`-`0xEF`, VIA at `0xF0`-`0xFF`, I2C header (no EEPROM), wait states. |

Both derive from `HopperBoard`, which holds the CPU, the VIA, the I2C bus, the serial port
(`ISerialPort`: `Acia6850` or `Uart16C550`) and the debugger's run and step controls.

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
  bits times 16 times the divisor at the 7.3728 MHz crystal (694 CPU cycles at 115200 baud and
  8 MHz), both ways: a byte written appears on the terminal when it has been shifted out, and the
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
- **v2 flash and banking**: at reset PB7 is an input and its pull-down keeps the flash mapped for
  reads at `0xE000`-`0xFFFF` (its `0x0E000`-`0x0FFFF`); writes there go to the RAM underneath. When
  the firmware drives PB7 high the RAM copy is read instead and writes to `0xE000`-`0xFFFF` are
  ignored (write protection). Reset brings the flash back and clears the bank register (`Bank`,
  zero-page `0xDF`, 7 bits, readable). The window `0xC000`-`0xDFFF` shows RAM page `Bank & 0x3F`,
  or the flash's page with bit 6 set. The flash (`Sst39Flash`) runs SST's commands (byte program,
  sector, block and chip erase, software ID) with its status bits (DQ7, DQ6 toggle) while busy, for
  the sheet's maximum times (20 us, 25 ms, 100 ms). Card detect: PB6 is low while a card is in
  (`CardInserted`); with none the CF registers read `0xFF` and writes to them are lost. The reset
  button resets the CPU, the VIA, the card and the bank register, not the UART (its MR is tied
  low); a power cycle resets it too.
- **v2 wait states**, as the glue's counter counts them (`HSBC2_V33.PLD`), on every bus cycle
  including the CPU's dummy cycles: a CF, UART or VIA access or a flash read is held for W PHI2
  rises (`Counts`): CF 5, UART 3, VIA 2, flash 2. That is W - 1 wait cycles (at 8 MHz the counter
  always sees the cycle's first rise), or W when the bus cycle before was also slow (the rise that
  ends one count clears it). RAM, flash writes and the bank register have none. They are added to
  `Cycles` (and counted in `WaitCycles`), and the devices see them.
- **Dummy cycles**: the CPU makes every cycle a bus cycle: its index cycles, the second read of a
  read-modify-write and the other cycles that read nothing useful go to `IBus.Idle` with the
  address the W65C02S puts on the bus (no side effects), in bus order.
- **IRQ**: serial port OR VIA on both boards (v2's glue combines the UART's active-high interrupt).
- **Time** is counted in CPU cycles at `ClockHz` (8 MHz on both boards). Nothing is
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
| `HopperSbcV2(long clockHz = 8_000_000, int cardSectors = 65536)` | The board (8 MHz; another clock for tests) with a blank card (32 MB by default). |
| `Uart`, `Card` | The TL16C550C (`Uart16C550`) and the CompactFlash card (`CompactFlash`: `Image`, `Sectors`, `EightBit`). |
| `LoadCard(string)`, `SaveCard(string)` | The card image to and from a file (its length sets the card's size). |
| `Flash`, `RomEnabled`, `LoadRom`, `LoadRam`, `PeekRam`, `PeekPhysical` | The flash (`Sst39Flash`: `Data`, `Busy`); true while it is mapped at `0xE000` (PB7 low); `LoadRom` programs a BIOS image into the flash at its own address; RAM loads and reads that bypass I/O and the flash (`PeekPhysical` by 19-bit address). |
| `Bank`, `Counts` | The bank register; the PHI2 rises the counter counts per device (`WaitCounts.Board`). |
| `CardInserted` | A card in the socket (default true; PB6 low); without one the CF registers read `0xFF`. |
| `Uart.HostClearToSend`, `Uart.HardwareFlowControl`, `Uart.SoftwareFlowControl` | The terminal's side of the line: its CTS, whether it honours RTS, whether it honours XOFF (all true by default). |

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
  not known until a card is measured on the breadboard. The v2 wait-state counts come from the
  glue's design (`HSBC2_V33.PLD`) and are unproven on hardware.

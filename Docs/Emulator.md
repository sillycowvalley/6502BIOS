# Hopper 6502 SBC Emulator

`src/Hopper6502.Emu` emulates the [Hopper 6502 SBC](Hardware.md): a 65C02, RAM from `0x0000`,
ROM above it, the 6850 ACIA at `0xEC`-`0xED`, the 65C22 VIA at `0xF0`-`0xFF` and the 24AA512
EEPROM on the VIA's bit-banged I2C (port B: SCL = PB0, SDA = PB1). It has no UI; the IDE drives
it through `HopperSbc`.

## Fidelity

- **CPU**: WDC 65C02 with the Rockwell bit instructions (`RMB`/`SMB`/`BBR`/`BBS`), `WAI` and `STP`,
  decimal mode with valid N/Z flags, cycle counts including the page-crossing and decimal penalties.
  It passes Klaus Dormann's 6502 functional test and 65C02 extended opcodes test
  (`tests/Hopper6502.Emu.Tests/KlausFunctionalTests.cs`, run when `KLAUS_TESTS_DIR` is set).
- **ACIA**: transmission is immediate (TDRE is always set). Received bytes queue on the host side and
  reach the data register no faster than one per byte time at 57600 baud, and never overrun: the
  next byte waits until the CPU has read the last one. A transmitted XOFF holds input until XON.
- **VIA**: ports, both timers and the interrupt flags; enough for the BIOS's 1 ms tick, GPIO and I2C.
- **EEPROM**: 64 KB, 128-byte pages, starts erased (`0xFF`). `Eeprom.WriteCycleCycles` sets the
  write-cycle time (0 = instant, the default); during a write cycle the chip does not acknowledge.
- **CompactFlash** (`CompactFlash`, a prototype for the next board, not wired into `HopperSbc`):
  the eight True IDE task-file registers over a disk image of 512-byte sectors; IDENTIFY,
  READ / WRITE SECTORS (LBA), SET FEATURES 8-bit mode. See [NextBoard.md](Research/NextBoard.md).
- **Time** is counted in CPU cycles at `ClockHz` (8 MHz by default). Nothing is tied to wall-clock
  time: the caller decides how fast to run it.

## Threading

Run the board on one thread (the emulation thread). These members may be called from any thread:
`Receive`, `PressNmi`, `RequestPause` and `TakeOutput`. Everything else, including changing
`Breakpoints`, belongs on the emulation thread or between runs. The `Transmitted` event is raised
on the emulation thread; a UI that would rather poll sets `BufferOutput` and calls `TakeOutput`.

## HopperSbc

| Member | Purpose |
|--------|---------|
| `HopperSbc(int ramKilobytes = 32, long clockHz = 8_000_000)` | 32, 48 or 56 KB of RAM; ROM is everything above (`RomStart`). A 16K ROM at 0xC000 fits with 32 or 48 (not 56, whose ROM starts at 0xE000), as on the real board (Docs/Hardware.md); the IDE picks 48 for it. |
| `LoadRom(byte[] image, ushort origin)` | Copies an image into memory, normally `AssemblyResult.Image` at `AssemblyResult.Origin`. |
| `Reset()` | The reset button: CPU, ACIA and VIA reset; RAM, ROM and EEPROM kept. |
| `PowerCycle()` | Clears RAM and pending input, then resets. ROM and EEPROM kept. |
| `PressNmi()` | The NMI button (the BIOS treats it as `<Ctrl><C>`). |
| `RunCycles(long cycles)` | Runs about that many cycles. Returns a `RunResult` (below). |
| `Step()` | Exactly one CPU step (an instruction, or entering an interrupt). Returns cycles used. |
| `StepInto(long maxCycles)` | Debugger step: one instruction. An interrupt taken first runs to completion. |
| `StepOver(long maxCycles)` | As `StepInto`, but a `JSR` runs until it returns to the next instruction. |
| `StepOut(long maxCycles)` | Runs until the current subroutine's `RTS` (or `RTI`) returns. |
| `RequestPause()` | Makes a running `RunCycles` or step return `Paused` before its next instruction. |
| `Breakpoints` | `HashSet<ushort>` of addresses. A run stops *before* executing an instruction at one. |
| `Cpu` | Registers `A`, `X`, `Y`, `SP`, `PC`, `P` (and flag constants `FlagN` ... `FlagC`), `Cycles`, `Stopped`, `Waiting`, `LastOpcode`. |
| `Cycles`, `ElapsedTime`, `ClockHz` | Cycles since the board was created, the same as emulated time, and the clock. |
| `Peek(ushort)`, `PeekMemory(ushort start, int length)` | Memory as the debugger sees it: no side effects on I/O registers. |
| `Poke(ushort, byte)` | Writes memory directly, ROM included, I/O bypassed. |
| `Read`, `Write` | The CPU's view (I/O side effects; writes to ROM ignored). |
| `Receive(byte)`, `Receive(IEnumerable<byte>)`, `Receive(string)` | Text typed or pasted on the terminal. Enter is `"\r"`. |
| `Transmitted` | Event: each byte the firmware sends to the terminal. |
| `BufferOutput`, `TakeOutput()` | Opt-in queue of transmitted bytes, drained by `TakeOutput`. |
| `LoadEeprom(string)`, `SaveEeprom(string)` | EEPROM contents to and from a 64 KB file (keeps files between sessions). |
| `Acia`, `Via`, `I2c`, `Eeprom` | The devices, for status displays (`Acia.PendingCount`, `Acia.StoppedByXoff`, `Via.A.Pins` for the LED on PA0, `Eeprom.Data`). |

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

To upload an applet, type `HEX NAME` and then `Receive(applet.ToIntelHex())`. The BIOS reads one
character after the end record, so the rest of its CR/LF arrives at the prompt as an empty line.

## Open issues

- The original BIOS (`tests/TestData/Kernel`) waits `Time.Delay(5)` after each EEPROM page write,
  with no ACK polling: 4-5 ms, as the count starts part-way through a 1 ms tick, while the
  24AA512's write cycle may take up to 5 ms. With `WriteCycleCycles` above about 34000 (4.25 ms at
  8 MHz) its large uploads lose pages, so the integration tests use 32000 (4 ms). The new BIOS
  polls the chip for its ACK and is not affected.

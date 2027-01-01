# Hopper 6502 SBC Emulator

`src/Hopper6502.Emu` emulates the board. It has no UI; the IDE drives it through `EmulatorSession`.

| Board | Class | What it has |
|-------|-------|-------------|
| **Hopper 6502 SBC v2** ([Hardware.md](Hardware.md#hopper-6502-sbc-v2), [NextBoard.md](Research/NextBoard.md)) | `HopperSbcV2` | W65C02S at 14.7456 MHz (16 MHz, 10 MHz for slower parts, 8 MHz for bring-up), 64K RAM, 28C64 8K ROM at `0xE000` (switched off by VIA PB7), CompactFlash at `0xE0`-`0xE7`, TL16C550C UART at `0xE8`-`0xEF`, VIA at `0xF0`-`0xFF`, I2C header on the VIA's port B (SCL = PB0, SDA = PB1), wait states. |
| **Hopper SBC v3** ([HopperSBCv3.md](../Boards/HopperSBCv3/HopperSBCv3.md)) | `HopperSbcV2` with a `CardSlots` | The v2 board with card slots at `0xE000`-`0xE01F`. |

It derives from `HopperBoard`, which holds the CPU, the VIA, the I2C bus, the serial port
(`ISerialPort`: `Uart16C550`) and the debugger's run and step controls.

## Fidelity

- **CPU**: WDC 65C02 with the Rockwell bit instructions (`RMB`/`SMB`/`BBR`/`BBS`), `WAI` and `STP`,
  decimal mode with valid N/Z flags, cycle counts including the page-crossing and decimal penalties.
  It passes Klaus Dormann's 6502 functional test and 65C02 extended opcodes test
  (`tests/Hopper6502.Emu.Tests/KlausFunctionalTests.cs`, run when `KLAUS_TESTS_DIR` is set).
- **UART** (v2, `Uart16C550`): all eight registers with the divisor latch (LCR bit 7); 16-byte
  receive and transmit FIFOs with trigger levels 1, 4, 8 and 14; the interrupts in the chip's
  priority order (overrun, received data at the trigger level, character timeout after four
  character times, transmitter empty, modem status). A character takes start + data + parity + stop
  bits times 16 times the divisor at the 1.8432 MHz crystal (1280 CPU cycles at 115200 baud and
  14.7456 MHz), both ways: a byte written appears on the terminal when it has been shifted out, and the
  host sends no faster than the line allows. Automatic flow control (MCR bit 5): auto-CTS holds the
  transmitter while the host's CTS is off; auto-RTS turns RTS off at the trigger level (15 bytes for
  trigger 14) and the host stops sending, so pasting never overruns. A byte that arrives at a full
  FIFO is lost with the overrun bit set. A transmitted XOFF holds the host's input until XON. Loopback (MCR bit 4) is
  modelled. A divisor of 0 stops the line until the firmware sets one. A BREAK from the host (`SendBreak`) arrives as a 0 byte with LSR BI set. Not modelled: parity
  and framing errors.
- **VIA**: ports, both timers and the interrupt flags; enough for the BIOS's 1 ms tick, GPIO and I2C.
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
- **v2 wait states**, as GAL 2 counts them (Boards/HopperSBCv2, `HSBC2_STB_CF4.PLD`), on every bus
  cycle including the CPU's dummy cycles: a CF, UART or VIA access or a ROM read is held for W
  PHI2 rises (`Counts`): CF 4, UART 3, VIA 2, ROM 4 with the FAST jumper fitted; CF 5, UART 3,
  VIA 2, ROM 2 with it open. That is W wait cycles when the bus cycle before was also slow (the
  rise that ends one count clears it, so back-to-back slow cycles each wait the full count) or
  when GAL 2 misses the cycle's first PHI2 rise (14.7456 MHz at the slowest corner), else W - 1 (8 MHz,
  `FirstRiseCounted`). They are added to `Cycles` (and counted in `WaitCycles`), and the devices
  see them. The boot test ROM (`Boards/HopperSBCv2/BootTest.hex`) takes the same cycles as in
  TTLSim's simulation of the board at 14.7456 and 16 MHz, and at 8 MHz with FAST fitted and open.
- **v3 card slots** (`CardSlots`, given to the constructor): the window's 32 bytes, the shared high byte
  at `0xE008`, and U11's waits (a card 4 rises, the high byte 2, counted as GAL 2 counts). They match
  the waits TTLSim measures on the capture. A card is an `ISlotCard` that answers at its word addresses
  (`0x3FC0`-`0x3FFF`). A dummy cycle in the window is a read, as on the board. An empty slot reads
  0, as the board's pull-downs make it. A card can pull the slots' `/IRQ` low.
- **Real-time clock card** (`RtcCard`, added to `CardSlots.Cards`): a DS12885 behind its index and data words, as
  Ida models it (TTLSim's `RTC_Card.md`). It keeps emulated time, set to a time or as a new chip that never was.
  `Crowded` counts accesses inside the card's 2.5 us and `Invalid` writes that name no date; `ChipFitted` and
  `CellGood` make faults for a test program to find. Not modelled: the chip's interrupts, square wave and daylight saving.
- **Sound card** (`SoundCard`): a YM2149F behind its register and value words, write only, as Ida models it (TTLSim's
  `Reggie16_Sound_Card.md`). `Writes` keeps every register write with its cycle, or `Stream` (a `SoundStream`) plays
  them: `Ym2149` makes the chip's sound, and `Render` gives the samples, each write at the sample its cycle falls on. `Crowded` counts writes inside the
  card's 1.25 us and `Strays` values written with no register selected.
- **Video card** (`VideoCard`): the 80 x 30 text display with its text memory and font behind four registers, as
  Ida models it (TTLSim's `Video_Card.md`). `Render` draws the screen as the monitor shows it, the cursor's blink
  included; `Cell` and `RowText` read it. `Crowded` counts accesses inside the card's 0.84 us.
- **Keyboard and mouse card** (`InputCard`): a 16550 that receives the frames of a CH9350 module at 115,200 baud, as
  Ida models it (TTLSim's `Input_Module.md`), 125 reports a second at most, its interrupt on the slots' `/IRQ`. `KeyDown`,
  `KeyUp` and `MouseMove` move the keyboard and mouse, `Type` types text, `Send` sends any bytes.
- **GPIO card** (`GpioCard`): sixteen lines behind a data and a direction word, as Ida models it (TTLSim's
  `GPIO_Module.md`). `Lines` is what they stand at, `Inputs` sets the levels outside, and `Latch` and `Direction` are what was written.
- **v2 empty sockets**, for the bring-up's stages: `LowRamFitted` (U2), `HighRamFitted` (U3) and
  `UartFitted` (U8), all true by default. A read of an empty socket returns the last byte on the
  data bus, as the bus holds it; a write to one is lost.
- **Dummy cycles**: the CPU makes every cycle a bus cycle: its index cycles, the second read of a
  read-modify-write and the other cycles that read nothing useful go to `IBus.Idle` with the
  address the W65C02S puts on the bus (no side effects), in bus order.
- **IRQ**: serial port OR VIA (GAL 2 combines the UART's active-high interrupt).
- **Idle fast-forward** (`FastForward`, on by default): `RunCycles` follows loops. When a loop
  comes back to where it began with the same registers (and `Waiting`), having done nothing but
  read RAM or ROM with no wait state (no write, no device register, no empty socket, no interrupt
  taken), every pass after it would run the same way until a device's next event (a timer running
  out, a byte to move, a card ready). Those passes are counted instead of run: `Cycles` jumps by
  whole passes and the devices are clocked by the same cycles at once, stopping short of the event
  and of the end of the run. Nothing skips past an interrupt that is due, an NMI, or a breakpoint
  inside the loop. The state afterwards is the same, to the cycle, as running the passes
  (`FastForwardTests` checks the board on and off). The BIOS waiting at its prompt (polling its
  receive buffer in RAM between the 1 ms ticks) and `WAI` are skipped this way: idling runs about
  150 times faster. A delay loop that counts in a register changes it every pass and is run.
  `FastForwardedCycles` counts the cycles skipped. `Step`, the debugger's steps and the profiler
  never skip.
- **Time** is counted in CPU cycles at `ClockHz` (16, 14.7456, 10 or 8 MHz). Nothing is
  tied to wall-clock time: the caller decides how fast to run it.

## Threading

Run the board on one thread (the emulation thread). These members may be called from any thread:
`Receive`, `PressNmi`, `RequestPause` and `TakeOutput`. Everything else, including changing
`Breakpoints`, belongs on the emulation thread or between runs. The `Transmitted` event is raised
on the emulation thread; a UI that would rather poll sets `BufferOutput` and calls `TakeOutput`.

## HopperBoard

| Member | Purpose |
|--------|---------|
| `Name` | "Hopper 6502 SBC v2". |
| `LoadRom(byte[] image, ushort origin)` | Puts an image in the ROM, normally `AssemblyResult.Image` at `AssemblyResult.Origin`. It must lie within `0xE000`-`0xFFFF`. |
| `Reset()` | The reset button: CPU and devices reset; RAM, ROM and the disk kept. |
| `PowerCycle()` | Fills RAM as at power-on (`RamSeed`), empties pending input, then resets. ROM and the disk kept. |
| `RamSeed` | What RAM holds at power-on (a new board, `PowerCycle`): pseudo-random bytes from this seed, as real RAM holds noise, so a program that reads memory it never wrote shows it here too. `DefaultRamSeed` (0x6502) at first, the same noise each time, so tests repeat; 0 gives zeroed RAM (for comparisons). Setting it fills RAM again at once. The reset button leaves RAM as it is. The IDE and the board page use a new random seed at each power-on (`EmulatorSession.RandomRam`). |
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

## HopperSbcV2 (v2)

| Member | Purpose |
|--------|---------|
| `HopperSbcV2(long clockHz = 14_745_600, int cardSectors = 65536, bool fastJumper = true)` | The board at 14.7456 MHz (or `OverclockHz`, 16 MHz, `SlowPartsClockHz`, 10 MHz, or `BringUpClockHz`, 8 MHz) with a blank card (32 MB by default) and the FAST jumper fitted or open. |
| `Uart`, `Card` | The TL16C550C (`Uart16C550`) and the CompactFlash card (`CompactFlash`: `Image`, `Sectors`, `EightBit`). |
| `LoadCard(string)`, `SaveCard(string)` | The card image to and from a file (its length sets the card's size). |
| `Rom`, `RomEnabled`, `LoadRam`, `PeekRam` | The ROM chip's 8K; true while the ROM is mapped (PB7 low); RAM loads and reads that bypass I/O and the ROM. |
| `FastJumper`, `Counts` | The FAST jumper (J1, fitted by default) and the PHI2 rises it makes GAL 2 count (`WaitCounts.FastFitted` or `FastOpen`); may be changed between runs. |
| `FirstRiseCounted` | True when GAL 2 sees a slow cycle's first PHI2 rise, saving it a wait: true at 8 MHz, false at 14.7456 MHz (the slowest corner); may be changed between runs. |
| `CardInserted` | A card in the adapter (default true); without one the CF registers read `0xFF`. |
| `Uart.HostClearToSend`, `Uart.HardwareFlowControl`, `Uart.SoftwareFlowControl` | The terminal's side of the line: its CTS, whether it honours RTS, whether it honours XOFF (all true by default). |

`XmodemSender` and `XmodemReceiver` run XMODEM-CRC a byte at a time, for the console's Send and Receive XMODEM.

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
AssemblyResult bios = Assembler.Assemble(@"BIOS\BIOS.asm");   // v2 symbols by default
var board = new HopperSbcV2();
board.LoadRom(bios.Image, (ushort)bios.Origin);
board.LoadCard(cardPath);                   // if one was saved last time
board.Transmitted += b => terminal.Write(b);
board.Reset();

// emulation thread: run in slices, about 10 ms of emulated time each
while (running)
{
    RunResult result = board.RunCycles(140_000);
    if (result != RunResult.Completed) { ShowStopped(result, board.Cpu.PC); break; }
    PaceToWallClock(board.ElapsedTime);
}
board.SaveCard(cardPath);
```

ROM programs can also set up the UART and the card themselves
(`tests/TestData/BoardV2/CfTest.asm` is an example, run by `BoardV2Tests` in the integration tests).

To upload an applet, type `HEX NAME` and then `Receive(applet.ToIntelHex())`. The BIOS reads one
character after the end record, so the rest of its CR/LF arrives at the prompt as an empty line.

## Open issues

- v2: the CF card answers at once unless `BusyCyclesPerSector` is set; real card access times are
  not known until a card is measured on the board. The v2 wait-state counts come from GAL 2's
  design (NextBoard.md) and are not yet measured on the board.

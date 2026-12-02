using System.Collections.Concurrent;

namespace Hopper6502.Emu;

/// <summary>Why <see cref="HopperSbc.RunCycles"/> returned.</summary>
public enum RunResult
{
    /// <summary>The requested cycles have run.</summary>
    Completed,

    /// <summary>The next instruction is at an address in <see cref="HopperSbc.Breakpoints"/>.</summary>
    Breakpoint,

    /// <summary>The CPU executed STP.</summary>
    Stopped,

    /// <summary><see cref="HopperSbc.RequestPause"/> was called (from any thread).</summary>
    Paused,

    /// <summary>A step over or step out used its whole cycle budget without getting there.</summary>
    TimedOut,
}

/// <summary>
/// The Hopper 6502 SBC: a 65C02, RAM from 0x0000 (32K, 48K or 56K) with ROM above it,
/// a 6850 ACIA at 0xEC-0xED, a 65C22 VIA at 0xF0-0xFF, and a 24AA512 EEPROM at I2C address 0x50
/// on VIA port B (SCL = PB0, SDA = PB1, with pull-ups). The IRQ line is ACIA OR VIA.
/// Run it on one thread. <see cref="Receive(byte)"/>, <see cref="Receive(string)"/>, <see cref="PressNmi"/>,
/// <see cref="RequestPause"/> and <see cref="TakeOutput"/> may be called from any thread; everything else
/// (including changing <see cref="Breakpoints"/>) belongs on the emulation thread or between runs.
/// </summary>
public sealed class HopperSbc : IBus
{
    /// <summary>Address of the ACIA control / status register.</summary>
    public const ushort AciaBase = 0x00EC;

    /// <summary>Address of the first VIA register (port B).</summary>
    public const ushort ViaBase = 0x00F0;

    /// <summary>The serial line speed the board's ACIA clock gives.</summary>
    public const int BaudRate = 57600;

    private const byte OpJsr = 0x20, OpRts = 0x60, OpRti = 0x40;

    private readonly byte[] memory = new byte[0x10000];
    private readonly ConcurrentQueue<byte> outputQueue = new();
    private volatile bool pauseRequested;

    /// <summary>Creates a machine with 32, 48 or 56 KB of RAM and a CPU clock in Hz.</summary>
    public HopperSbc(int ramKilobytes = 32, long clockHz = 8_000_000)
    {
        if (ramKilobytes != 32 && ramKilobytes != 48 && ramKilobytes != 56)
        {
            throw new ArgumentOutOfRangeException(nameof(ramKilobytes), "RAM must be 32, 48 or 56 KB.");
        }
        RamSize = ramKilobytes * 1024;
        ClockHz = clockHz;

        Cpu = new Cpu65C02(this);
        Acia = new Acia6850 { CyclesPerByte = (int)(clockHz * 10 / BaudRate) };
        Via = new Via65C22();
        I2c = new I2cBus();
        Eeprom = new Eeprom24AA512();
        I2c.Attach(Eeprom);
        Via.B.Changed += UpdateI2c;
        Acia.Transmitted += value =>
        {
            if (BufferOutput) outputQueue.Enqueue(value);
        };
    }

    /// <summary>The CPU.</summary>
    public Cpu65C02 Cpu { get; }

    /// <summary>The serial port.</summary>
    public Acia6850 Acia { get; }

    /// <summary>The VIA (GPIO, 1 ms timer).</summary>
    public Via65C22 Via { get; }

    /// <summary>The I2C bus on VIA port B.</summary>
    public I2cBus I2c { get; }

    /// <summary>The file system EEPROM.</summary>
    public Eeprom24AA512 Eeprom { get; }

    /// <summary>Bytes of RAM, from address 0. Everything above is ROM.</summary>
    public int RamSize { get; }

    /// <summary>The first ROM address (0x8000, 0xC000 or 0xE000).</summary>
    public ushort RomStart => (ushort)RamSize;

    /// <summary>The CPU clock in Hz.</summary>
    public long ClockHz { get; }

    /// <summary>Addresses to stop at: <see cref="RunCycles"/> returns before executing an instruction at one.</summary>
    public HashSet<ushort> Breakpoints { get; } = new();

    /// <summary>Raised for each byte the firmware sends to the serial port (on the emulation thread).</summary>
    public event Action<byte>? Transmitted
    {
        add => Acia.Transmitted += value;
        remove => Acia.Transmitted -= value;
    }

    /// <summary>Total CPU cycles since the board was created (resets do not clear it).</summary>
    public long Cycles => Cpu.Cycles;

    /// <summary>Emulated time since the board was created: <see cref="Cycles"/> at <see cref="ClockHz"/>.</summary>
    public TimeSpan ElapsedTime => TimeSpan.FromSeconds((double)Cpu.Cycles / ClockHz);

    /// <summary>
    /// When true, every transmitted byte is also queued for <see cref="TakeOutput"/> (for a UI thread
    /// that polls). Off by default so an undrained queue cannot grow.
    /// </summary>
    public bool BufferOutput { get; set; }

    /// <summary>Removes and returns the bytes transmitted since the last call (needs <see cref="BufferOutput"/>). Thread-safe.</summary>
    public byte[] TakeOutput()
    {
        var bytes = new List<byte>();
        while (outputQueue.TryDequeue(out byte value)) bytes.Add(value);
        return bytes.ToArray();
    }

    /// <summary>Copies an image into memory (normally the ROM area) at an origin.</summary>
    public void LoadRom(byte[] image, ushort origin)
    {
        if (origin + image.Length > memory.Length)
        {
            throw new ArgumentException("The image does not fit below 0x10000.", nameof(image));
        }
        image.CopyTo(memory, origin);
    }

    /// <summary>Writes memory directly, including ROM and bypassing I/O (for loaders and debuggers).</summary>
    public void Poke(ushort address, byte value) => memory[address] = value;

    /// <summary>Resets the CPU, ACIA and VIA (as the reset button does). RAM, ROM and the EEPROM are kept.</summary>
    public void Reset()
    {
        Acia.Reset();
        Via.Reset();
        UpdateIrq();
        Cpu.Reset();
    }

    /// <summary>
    /// Power off and on: RAM is cleared to zero, then the board is reset. ROM and the EEPROM are kept,
    /// as is <see cref="Cycles"/>.
    /// </summary>
    public void PowerCycle()
    {
        Array.Clear(memory, 0, RamSize);
        Acia.ClearReceiveQueue();
        Reset();
    }

    /// <summary>Loads the EEPROM's contents from a file (up to 64 KB; the rest reads 0xFF).</summary>
    public void LoadEeprom(string path) => Eeprom.Load(path);

    /// <summary>Saves the EEPROM's 64 KB contents to a file.</summary>
    public void SaveEeprom(string path) => Eeprom.Save(path);

    /// <summary>Copies memory as the debugger sees it, with no side effects on I/O registers.</summary>
    public byte[] PeekMemory(ushort start, int length)
    {
        var bytes = new byte[length];
        for (int i = 0; i < length; i++) bytes[i] = Peek((ushort)(start + i));
        return bytes;
    }

    /// <summary>Asks a running <see cref="RunCycles"/>, step over or step out to return <see cref="RunResult.Paused"/> before its next instruction. Thread-safe.</summary>
    public void RequestPause() => pauseRequested = true;

    /// <summary>Presses the NMI button. Thread-safe.</summary>
    public void PressNmi() => Cpu.TriggerNmi();

    /// <summary>Queues a byte typed or pasted on the host's terminal. Thread-safe.</summary>
    public void Receive(byte value) => Acia.Receive(value);

    /// <summary>Queues bytes typed or pasted on the host's terminal. Thread-safe.</summary>
    public void Receive(IEnumerable<byte> values) => Acia.Receive(values);

    /// <summary>Queues text typed or pasted on the host's terminal (each char as one byte; Enter is "\r"). Thread-safe.</summary>
    public void Receive(string text) => Acia.Receive(text.Select(c => (byte)c).ToArray());

    /// <summary>Executes one instruction (or takes an interrupt) and clocks the peripherals. Returns cycles used.</summary>
    public int Step()
    {
        UpdateIrq();
        int cycles = Cpu.Step();
        Via.Tick(cycles);
        Acia.Tick(cycles);
        Eeprom.Tick(cycles);
        UpdateIrq();
        return cycles;
    }

    /// <summary>
    /// Runs for about a number of cycles. Returns early when the next instruction is at a
    /// breakpoint (not checked for the first instruction, so a run can leave a breakpoint) or
    /// the CPU has stopped.
    /// </summary>
    public RunResult RunCycles(long cycles)
    {
        long end = Cpu.Cycles + cycles;
        bool first = true;
        while (Cpu.Cycles < end)
        {
            if (Cpu.Stopped) return RunResult.Stopped;
            if (pauseRequested)
            {
                pauseRequested = false;
                return RunResult.Paused;
            }
            if (!first && Breakpoints.Count > 0 && Breakpoints.Contains(Cpu.PC)) return RunResult.Breakpoint;
            first = false;
            Step();
        }
        return Cpu.Stopped ? RunResult.Stopped : RunResult.Completed;
    }

    /// <summary>
    /// Debugger "step into": executes one instruction. An interrupt taken first is run to completion
    /// (stopping at a breakpoint inside it), so the step does not land in a handler unasked.
    /// Returns <see cref="RunResult.Completed"/> when the instruction has executed.
    /// </summary>
    public RunResult StepInto(long maxCycles = long.MaxValue)
    {
        long end = SaturatingAdd(Cpu.Cycles, maxCycles);
        while (true)
        {
            if (Cpu.Stopped) return RunResult.Stopped;
            ushort pc = Cpu.PC;
            byte sp = Cpu.SP;
            Step();
            if (!Cpu.LastStepWasInterrupt) return Cpu.Stopped ? RunResult.Stopped : RunResult.Completed;
            RunResult result = RunUntil(() => Cpu.PC == pc && Cpu.SP == sp, end);
            if (result != RunResult.Completed) return result;
        }
    }

    /// <summary>
    /// Debugger "step over": like <see cref="StepInto"/>, but a JSR runs until it returns to the next
    /// instruction (recursion-safe: the stack pointer must be back too). Stops early at a breakpoint,
    /// on a pause request, on STP, or when <paramref name="maxCycles"/> run out.
    /// </summary>
    public RunResult StepOver(long maxCycles = long.MaxValue)
    {
        long end = SaturatingAdd(Cpu.Cycles, maxCycles);
        if (Peek(Cpu.PC) != OpJsr) return StepInto(maxCycles);
        ushort next = (ushort)(Cpu.PC + 3);
        byte sp = Cpu.SP;
        RunResult result = StepInto(maxCycles);
        if (result != RunResult.Completed) return result;
        return RunUntil(() => Cpu.PC == next && Cpu.SP == sp, end);
    }

    /// <summary>
    /// Debugger "step out": runs until the current subroutine returns (an RTS or RTI that lifts the
    /// stack above where it was). Stops early at a breakpoint, on a pause request, on STP, or when
    /// <paramref name="maxCycles"/> run out.
    /// </summary>
    public RunResult StepOut(long maxCycles = long.MaxValue)
    {
        long end = SaturatingAdd(Cpu.Cycles, maxCycles);
        byte sp = Cpu.SP;
        return RunUntil(() => !Cpu.LastStepWasInterrupt && (Cpu.LastOpcode == OpRts || Cpu.LastOpcode == OpRti) && Cpu.SP > sp, end, leaveBreakpoint: true);
    }

    /// <summary>
    /// Steps until a condition holds (checked before each step), honouring STP, pause requests, the
    /// cycle budget and breakpoints (except at the first instruction when <paramref name="leaveBreakpoint"/>).
    /// </summary>
    private RunResult RunUntil(Func<bool> done, long end, bool leaveBreakpoint = false)
    {
        while (true)
        {
            if (done()) return RunResult.Completed;
            if (Cpu.Stopped) return RunResult.Stopped;
            if (pauseRequested)
            {
                pauseRequested = false;
                return RunResult.Paused;
            }
            if (Cpu.Cycles >= end) return RunResult.TimedOut;
            if (!leaveBreakpoint && Breakpoints.Count > 0 && Breakpoints.Contains(Cpu.PC)) return RunResult.Breakpoint;
            leaveBreakpoint = false;
            Step();
        }
    }

    private static long SaturatingAdd(long a, long b) => b > long.MaxValue - a ? long.MaxValue : a + b;

    /// <inheritdoc/>
    public byte Read(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Read(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Read(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }

    /// <inheritdoc/>
    public void Write(ushort address, byte value)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) Via.Write(address - ViaBase, value);
            else if (address <= AciaBase + 1) Acia.Write(address - AciaBase, value);
            UpdateIrq();
            return;
        }
        if (address < RamSize) memory[address] = value; // writes to ROM are ignored
    }

    /// <inheritdoc/>
    public byte Peek(ushort address)
    {
        if (address >= AciaBase && address <= 0x00FF)
        {
            if (address >= ViaBase) return Via.Peek(address - ViaBase);
            return address <= AciaBase + 1 ? Acia.Peek(address - AciaBase) : (byte)0xFF;
        }
        return memory[address];
    }

    private void UpdateIrq() => Cpu.IrqLine = Acia.Irq || Via.Irq;

    private void UpdateI2c()
    {
        byte low = Via.B.DrivenLow;
        I2c.SetMaster((low & 0x01) == 0, (low & 0x02) == 0);
        int bus = (I2c.Scl ? 0 : 0x01) | (I2c.Sda ? 0 : 0x02);
        Via.B.ExternalLow = (byte)((Via.B.ExternalLow & ~0x03) | bus);
    }
}

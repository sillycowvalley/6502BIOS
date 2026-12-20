using System.Collections.Concurrent;

namespace Hopper6502.Emu;

/// <summary>Why <see cref="HopperBoard.RunCycles"/> returned.</summary>
public enum RunResult
{
    /// <summary>The requested cycles have run.</summary>
    Completed,

    /// <summary>The next instruction is at an address in <see cref="HopperBoard.Breakpoints"/>.</summary>
    Breakpoint,

    /// <summary>The CPU executed STP.</summary>
    Stopped,

    /// <summary><see cref="HopperBoard.RequestPause"/> was called (from any thread).</summary>
    Paused,

    /// <summary>A step over or step out used its whole cycle budget without getting there.</summary>
    TimedOut,
}

/// <summary>The Hopper 6502 SBC boards the emulator models.</summary>
public enum BoardModel
{
    /// <summary>The 5 V board: 14 MHz (8 for bring-up), TL16C550C UART, CompactFlash (<see cref="HopperSbcV2"/>).</summary>
    V2 = 1,

    /// <summary>The 3.3 V board: 6 MHz, 512K RAM banked, 512K flash, USB FIFO (<see cref="HopperSbcV3"/>).</summary>
    V3,
}

/// <summary>
/// What every Hopper 6502 SBC has: a 65C02, a 65C22 VIA at 0xF0-0xFF with an I2C bus on port B
/// (SCL = PB0, SDA = PB1, with pull-ups), a serial port, a ROM, and the debugger's run and step
/// controls. <see cref="HopperSbcV2"/> is v2, <see cref="HopperSbcV3"/> v3.
/// Run it on one thread. <see cref="Receive(byte)"/>, <see cref="Receive(string)"/>, <see cref="PressNmi"/>,
/// <see cref="RequestPause"/> and <see cref="TakeOutput"/> may be called from any thread; everything else
/// (including changing <see cref="Breakpoints"/>) belongs on the emulation thread or between runs.
/// </summary>
public abstract class HopperBoard : IBus
{
    /// <summary>Address of the first VIA register (port B), on every board.</summary>
    public const ushort ViaBase = 0x00F0;

    private const byte OpJsr = 0x20, OpRts = 0x60, OpRti = 0x40;

    private readonly ConcurrentQueue<byte> outputQueue = new();
    private volatile bool pauseRequested;

    /// <summary>Wait cycles the current instruction's bus accesses asked for (RDY held low).</summary>
    private int pendingWaits;

    // The idle loop being followed (see FastForward): where its pass starts, the registers there,
    // the cycle count there, the lowest and highest instruction addresses in the pass, and whether
    // the pass so far has only read memory.
    private bool passClean;
    private ushort passHead, passLow, passHigh;
    private byte passA, passX, passY, passSp, passP;
    private bool passWaiting;
    private long passStart;
    private bool sideEffect;

    /// <summary>Wires up the CPU, VIA, I2C bus and a serial port.</summary>
    protected HopperBoard(long clockHz, ISerialPort serial)
    {
        if (clockHz <= 0) throw new ArgumentOutOfRangeException(nameof(clockHz));
        ClockHz = clockHz;
        Serial = serial;
        Cpu = new Cpu65C02(this);
        Via = new Via65C22();
        I2c = new I2cBus();
        Via.B.Changed += PortBChanged;
        Serial.Transmitted += value =>
        {
            if (BufferOutput) outputQueue.Enqueue(value);
        };
    }

    /// <summary>Which board this is.</summary>
    public abstract BoardModel Model { get; }

    /// <summary>The board's name: "Hopper 6502 SBC v2" or "Hopper 6502 SBC v3".</summary>
    public string Name => NameOf(Model);

    /// <summary>A board's name.</summary>
    public static string NameOf(BoardModel model) => model switch
    {
        BoardModel.V3 => "Hopper 6502 SBC v3",
        _ => "Hopper 6502 SBC v2",
    };

    /// <summary>The CPU.</summary>
    public Cpu65C02 Cpu { get; }

    /// <summary>The VIA (GPIO, 1 ms timer).</summary>
    public Via65C22 Via { get; }

    /// <summary>The I2C bus on VIA port B.</summary>
    public I2cBus I2c { get; }

    /// <summary>The serial port (the 16550 on v2, the USB FIFO on v3).</summary>
    public ISerialPort Serial { get; }

    /// <summary>The first address of the ROM (the lowest the ROM image may start at).</summary>
    public abstract ushort RomStart { get; }

    /// <summary>The CPU clock in Hz.</summary>
    public long ClockHz { get; }

    /// <summary>
    /// True (the default) to fast-forward idle loops in <see cref="RunCycles"/>: a loop that comes
    /// back to where it began with the same registers, having only read memory (no write, no device
    /// register, no wait state, no interrupt), would go round the same way until a device's next
    /// event. Its passes up to then are counted instead of run, and the devices are clocked by the
    /// same cycles in one go: the state is the same, to the cycle, as running them.
    /// </summary>
    public bool FastForward { get; set; } = true;

    /// <summary>Cycles <see cref="FastForward"/> counted rather than ran, since the board was created.</summary>
    public long FastForwardedCycles { get; private set; }

    /// <summary>Wait cycles added since the board was created. Included in <see cref="Cycles"/>.</summary>
    public long WaitCycles { get; private set; }

    /// <summary>Addresses to stop at: <see cref="RunCycles"/> returns before executing an instruction at one.</summary>
    public HashSet<ushort> Breakpoints { get; } = new();

    /// <summary>Raised for each byte the firmware sends to the serial port (on the emulation thread).</summary>
    public event Action<byte>? Transmitted
    {
        add => Serial.Transmitted += value;
        remove => Serial.Transmitted -= value;
    }

    /// <summary>Total CPU cycles since the board was created, wait states included (resets do not clear it).</summary>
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

    /// <summary>Puts a ROM image into the board at an origin.</summary>
    public abstract void LoadRom(byte[] image, ushort origin);

    /// <summary>Writes memory directly as the debugger sees it, bypassing I/O and write protection (for loaders and debuggers).</summary>
    public abstract void Poke(ushort address, byte value);

    /// <summary>Presses the reset button: the CPU and devices reset; RAM, ROM and the disk are kept.</summary>
    public void Reset()
    {
        ResetDevices();
        UpdateIrq();
        pendingWaits = 0;
        Cpu.Reset();
        TakeWaits();
    }

    /// <summary>The seed <see cref="RamSeed"/> starts at: the same noise every power-on, so tests repeat.</summary>
    public const int DefaultRamSeed = 0x6502;

    private int ramSeed = DefaultRamSeed;

    /// <summary>
    /// What RAM holds at power-on: pseudo-random bytes from this seed, as real RAM holds noise, so a
    /// program that reads memory it never wrote shows it here too. 0: RAM is zero (for comparisons).
    /// Setting it powers the RAM again (fills it from the new seed). The reset button leaves RAM as it is.
    /// </summary>
    public int RamSeed
    {
        get => ramSeed;
        set { ramSeed = value; ClearRam(); }
    }

    /// <summary>Fills a RAM array as at power-on, from <see cref="RamSeed"/>.</summary>
    protected void PowerOnRam(byte[] ram)
    {
        if (ramSeed == 0) Array.Clear(ram);
        else new Random(ramSeed).NextBytes(ram);
    }

    /// <summary>Power off and on: RAM is filled as <see cref="RamSeed"/> says, then the board is reset. ROM and the disk are kept, as is <see cref="Cycles"/>.</summary>
    public void PowerCycle()
    {
        ClearRam();
        Serial.ClearReceiveQueue();
        PowerOnDevices();
        Reset();
    }

    /// <summary>Puts devices the reset button does not reach into their power-on state (none by default).</summary>
    protected virtual void PowerOnDevices() { }

    /// <summary>Resets the board's devices (not the CPU).</summary>
    protected abstract void ResetDevices();

    /// <summary>Puts the RAM in its power-on state (<see cref="PowerOnRam"/>).</summary>
    protected abstract void ClearRam();

    /// <summary>Advances the devices by CPU cycles (wait states included).</summary>
    protected abstract void TickDevices(int cycles);

    /// <summary>True while some device pulls IRQ low.</summary>
    protected virtual bool IrqAsserted => Serial.Irq || Via.Irq;

    /// <summary>
    /// The cycles until some device does more than count (see the devices' CyclesToNextEvent); a
    /// <c>TickDevices</c> of fewer changes nothing but counters. 0 (the default): unknown, no fast-forward.
    /// </summary>
    protected virtual long CyclesToNextEvent() => 0;

    /// <summary>
    /// Called by the bus for anything but a plain memory read: every write, and every read or
    /// dummy read of a device register, of a chip that waits, or of an empty socket. A loop that
    /// does one is not fast-forwarded.
    /// </summary>
    protected void NoteSideEffect() => sideEffect = true;

    /// <summary>Called by <see cref="Read"/> and <see cref="Write"/> for an access a device holds with RDY.</summary>
    protected void Wait(int cycles) => pendingWaits += cycles;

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
    public void Receive(byte value) => Serial.Receive(value);

    /// <summary>Queues bytes typed or pasted on the host's terminal. Thread-safe.</summary>
    public void Receive(IEnumerable<byte> values) => Serial.Receive(values);

    /// <summary>Queues text typed or pasted on the host's terminal (each char as one byte; Enter is "\r"). Thread-safe.</summary>
    public void Receive(string text) => Serial.Receive(text.Select(c => (byte)c).ToArray());

    /// <summary>
    /// Executes one instruction (or takes an interrupt) and clocks the peripherals. Returns cycles used,
    /// including the wait states the instruction's bus accesses were held for.
    /// </summary>
    public int Step()
    {
        UpdateIrq();
        pendingWaits = 0;
        int cycles = Cpu.Step() + TakeWaits();
        TickDevices(cycles);
        UpdateIrq();
        return cycles;
    }

    private int TakeWaits()
    {
        int waits = pendingWaits;
        if (waits == 0) return 0;
        pendingWaits = 0;
        Cpu.AddWaitCycles(waits);
        WaitCycles += waits;
        return waits;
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
            ushort pc = Cpu.PC;
            sideEffect = false;
            Step();
            if (FastForward) FollowLoop(pc, end);
        }
        return Cpu.Stopped ? RunResult.Stopped : RunResult.Completed;
    }

    /// <summary>
    /// After an instruction at <paramref name="pc"/>: keeps track of the pass of a loop, and at a
    /// jump back to the pass's start with the registers as they were, skips the passes that would
    /// run the same way before the next device event or <paramref name="end"/>.
    /// </summary>
    private void FollowLoop(ushort pc, long end)
    {
        if (sideEffect || Cpu.LastStepWasInterrupt || Cpu.Stopped)
        {
            passClean = false;
            return;
        }
        if (pc < passLow) passLow = pc;
        if (pc > passHigh) passHigh = pc;
        if (Cpu.PC > pc) return;                                    // not a jump back (WAI stays put: it counts)
        if (passClean && Cpu.PC == passHead && SameRegistersAsPassStart()) SkipPasses(Cpu.Cycles - passStart, end);
        passClean = true;
        passHead = Cpu.PC;
        passLow = 0xFFFF;
        passHigh = 0;
        passA = Cpu.A;
        passX = Cpu.X;
        passY = Cpu.Y;
        passSp = Cpu.SP;
        passP = Cpu.P;
        passWaiting = Cpu.Waiting;
        passStart = Cpu.Cycles;
    }

    private bool SameRegistersAsPassStart() =>
        Cpu.A == passA && Cpu.X == passX && Cpu.Y == passY && Cpu.SP == passSp && Cpu.P == passP && Cpu.Waiting == passWaiting;

    private void SkipPasses(long passCycles, long end)
    {
        if (passCycles <= 0 || Cpu.NmiPending) return;
        if (Cpu.IrqLine && ((Cpu.P & Cpu65C02.FlagI) == 0 || Cpu.Waiting)) return;   // an interrupt, or WAI's wake, is due now
        if (Breakpoints.Count > 0 && Breakpoints.Any(b => b >= passLow && b <= passHigh)) return;
        long next = CyclesToNextEvent();
        if (next <= 1) return;
        long passes = Math.Min(Math.Min(next - 1, end - Cpu.Cycles), int.MaxValue) / passCycles;   // a pause is still seen
        if (passes <= 0) return;
        int skip = (int)(passes * passCycles);
        Cpu.AddSkippedCycles(skip);
        FastForwardedCycles += skip;
        TickDevices(skip);
        UpdateIrq();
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
    public abstract byte Read(ushort address);

    /// <inheritdoc/>
    public abstract void Write(ushort address, byte value);

    /// <inheritdoc/>
    public abstract byte Peek(ushort address);

    /// <summary>A dummy bus cycle (<see cref="IBus.Idle"/>): nothing by default.</summary>
    public virtual void Idle(ushort address) { }

    /// <summary>Sets the CPU's IRQ input from the devices.</summary>
    protected void UpdateIrq() => Cpu.IrqLine = IrqAsserted;

    private void PortBChanged() => UpdatePortB();

    /// <summary>
    /// Settles VIA port B's pins after the firmware changed them: the I2C bus on PB0 and PB1.
    /// A board with more on port B adds to it.
    /// </summary>
    protected virtual void UpdatePortB()
    {
        byte low = Via.B.DrivenLow;
        I2c.SetMaster((low & 0x01) == 0, (low & 0x02) == 0);
        int bus = (I2c.Scl ? 0 : 0x01) | (I2c.Sda ? 0 : 0x02);
        Via.B.ExternalLow = (byte)((Via.B.ExternalLow & ~0x03) | bus);
    }
}

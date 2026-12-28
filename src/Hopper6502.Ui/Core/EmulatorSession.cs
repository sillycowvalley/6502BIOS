using System.Diagnostics;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>Why the emulated machine stopped running.</summary>
public enum StopReason { None, Breakpoint, Step, BreakAll, RunToCursor, Halted }

/// <summary>The CPU's registers at one moment.</summary>
public readonly record struct CpuSnapshot(byte A, byte X, byte Y, byte SP, ushort PC, byte P, long Cycles, bool Stopped, bool Waiting);

/// <summary>The v3 board's GPIO card at one moment: its sixteen lines, and a 1 for each that is an output.</summary>
public readonly record struct PinsState(ushort Lines, ushort Direction);

/// <summary>
/// The IDE's handle on the emulated Hopper 6502 SBC (v2 or v3): the one place the app touches
/// the board (<see cref="HopperSbcV2"/>), so changes to the emulator's API
/// stay here. Runs the board at its clock (throttled to real time) or at full speed, on its own thread or (in the browser) from the UI's timer through <see cref="Advance"/>; stops at breakpoints and at the end
/// of source-level steps, passes serial bytes both ways, and lets the UI read registers and
/// memory. UI-free: the app polls <see cref="Running"/>, <see cref="StopCount"/> and
/// <see cref="TakeOutput"/> from a timer.
/// </summary>
public sealed class EmulatorSession : IDisposable
{
    private readonly HopperSbcV2 board;
    private readonly VideoCard? video;
    private readonly InputCard? input;
    private readonly GpioCard? gpio;
    private int cardSectorsWrittenAtLoad;
    private readonly object gate = new();
    private int waiting;                    // callers at the gate: the board's thread lets them in between slices
    private readonly Thread? thread;
    private readonly AutoResetEvent wake = new(false);
    private readonly HashSet<ushort> breakpoints = new();
    private readonly Stopwatch clock = new();
    private volatile bool running;
    private volatile bool disposed;
    private volatile bool pauseRequested;
    private StepController? step;
    private Profiler? profiler;
    private ushort? runTo;
    private long baseCycles;
    private double baseSeconds;
    private long rateCycles;
    private double rateSeconds;
    private bool fullSpeed;

    /// <summary>
    /// A new machine, held in reset until loaded and started, at <paramref name="clockHz"/>
    /// (14 MHz when 0) with a blank 32 MB card and the FAST jumper fitted or open.
    /// </summary>
    /// <param name="v3">True: the v3 board, with the real-time clock card, set to the PC's time, the sound card, the video card, the keyboard and mouse card and the GPIO card in its slots.</param>
    /// <param name="ownThread">True: it runs on a thread of its own; false: the caller drives it with <see cref="Advance"/>.</param>
    public EmulatorSession(long clockHz = 0, bool fastJumper = true, bool ownThread = true, bool v3 = false)
    {
        board = new HopperSbcV2(clockHz > 0 ? clockHz : HopperSbcV2.FastClockHz, fastJumper: fastJumper, slots: v3 ? new CardSlots() : null);
        board.Slots?.Cards.Add(new RtcCard(board, DateTime.Now));
        if (v3) board.Slots!.Cards.Add(new SoundCard(board) { Stream = Sound = new SoundStream { Latency = ownThread ? SoundStream.LatencySeconds : 0 } });
        if (v3) board.Slots!.Cards.Add(video = new VideoCard(board));
        if (v3) board.Slots!.Cards.Add(input = new InputCard(board));
        if (v3) board.Slots!.Cards.Add(gpio = new GpioCard());
        board.BufferOutput = true;
        if (ownThread)
        {
            thread = new Thread(Loop) { IsBackground = true, Name = "Hopper 6502 emulator" };
            thread.Start();
        }
        clock.Start();
    }

    /// <summary>The CPU clock the board runs at in real time (14, 10 or 8 MHz).</summary>
    public long ClockHz => board.ClockHz;

    /// <summary>True with the FAST jumper fitted (the 14 MHz wait counts).</summary>
    public bool FastJumper => board.FastJumper;

    /// <summary>True for the v3 board, which has card slots.</summary>
    public bool IsV3 => board.Slots != null;

    /// <summary>The sound card heard: an audio output plays it (<see cref="ISoundOutput"/>); null with no card.</summary>
    public SoundStream? Sound { get; }

    /// <summary>What the video card's picture depends on (<see cref="VideoCard.State"/>), to draw it only when it changes; null with no card.</summary>
    public object? ScreenState
    {
        get
        {
            using (Enter()) return video?.State;
        }
    }

    /// <summary>The video card's picture, 640 x 480 dots of 0xFFRRGGBB (<see cref="VideoCard.Render"/>).</summary>
    public void RenderScreen(int[] dots)
    {
        using (Enter()) video?.Render(dots);
    }

    /// <summary>The keyboard and mouse on the v3 board's card, to press keys on; null with no card.</summary>
    public InputCard? Keyboard => input;

    /// <summary>The GPIO card's lines; null with no card.</summary>
    public PinsState? Pins => gpio == null ? null : new PinsState(gpio.Lines, gpio.Direction);

    /// <summary>Flips the level outside one of the GPIO card's lines (0 to 15), as a switch wired to it would.</summary>
    public void FlipInput(int line)
    {
        if (gpio != null) gpio.Inputs ^= (ushort)(1 << line);
    }

    /// <summary>
    /// The routine the BIOS asks for the keyboard and mouse card's bytes (Address.InputVector): the screen's driver, or
    /// that of the program that has taken the mouse (Applets/Screen/Mouse.asm). It changes when a program takes or leaves it.
    /// Read as the machine runs, without waiting for its slice to end: it is asked for at every move of the PC's mouse.
    /// </summary>
    public int MouseProgram => board.PeekRam(0x06F8) | board.PeekRam(0x06F9) << 8;

    /// <summary>The board's name ("Hopper 6502 SBC v2").</summary>
    public string BoardName => board.Name;

    /// <summary>The serial line speed the board's firmware runs (115200).</summary>
    public int BaudRate => HopperSbcV2.BaudRate;

    /// <summary>Wait cycles the board has added (its slow devices).</summary>
    public long WaitCycles
    {
        get
        {
            using (Enter()) return board.WaitCycles;
        }
    }

    /// <summary>The first ROM address for this RAM size.</summary>
    public int RomStart => board.RomStart;

    /// <summary>True while the machine runs (or a step is under way).</summary>
    public bool Running => running;

    /// <summary>Goes up by one each time the machine stops; <see cref="LastStop"/> says why.</summary>
    public int StopCount { get; private set; }

    /// <summary>Why the machine last stopped.</summary>
    public StopReason LastStop { get; private set; }

    /// <summary>Runs as fast as the host can rather than at the board's clock.</summary>
    public bool FullSpeed
    {
        get => fullSpeed;
        set
        {
            using (Enter())
            {
                fullSpeed = value;
                HearRunning();
                ResetThrottle();
            }
        }
    }

    /// <summary>The emulated clock rate over the last moment, in MHz (about the board's clock at real speed).</summary>
    public double MegaHertz { get; private set; }

    // ---- Loading ----

    /// <summary>Copies a ROM image into memory at its origin.</summary>
    public void LoadRom(byte[] image, int origin)
    {
        using (Enter()) board.LoadRom(image, (ushort)origin);
    }

    private static void MakeFolderFor(string path)
    {
        string? folder = Path.GetDirectoryName(Path.GetFullPath(path));
        if (!string.IsNullOrEmpty(folder)) HostFiles.Current.CreateFolder(folder);
    }

    /// <summary>
    /// True when the board's disk holds no BIOS file system yet, so an upload formats it first:
    /// a card without the 'HF4' signature.
    /// </summary>
    public bool DiskNeedsFormat
    {
        get
        {
            using (Enter())
                return !(board.Card.Image[0] == 'H' && board.Card.Image[1] == 'F' && board.Card.Image[2] == '4');
        }
    }

    /// <summary>A copy of the card's first sectors (all of it by default).</summary>
    public byte[] CardSnapshot(int sectors = int.MaxValue)
    {
        using (Enter())
        {
            int bytes = (int)Math.Min((long)sectors * CompactFlash.SectorSize, board.Card.Image.Length);
            return board.Card.Image.AsSpan(0, bytes).ToArray();
        }
    }

    /// <summary>Loads the CompactFlash card from an image file (a missing file leaves the blank 32 MB card).</summary>
    public void LoadCard(string path)
    {
        using (Enter())
        {
            if (HostFiles.Current.FileExists(path)) board.Card.Load(HostFiles.Current.ReadBytes(path));
            cardSectorsWrittenAtLoad = board.Card.SectorsWritten;
        }
    }

    /// <summary>Puts a card image in the socket: the board page's card, kept in the browser.</summary>
    public void LoadCardImage(byte[] image)
    {
        using (Enter())
        {
            board.Card.Load(image);
            cardSectorsWrittenAtLoad = board.Card.SectorsWritten;
        }
    }

    /// <summary>Sectors the board has written to its card so far: a change means the card needs keeping.</summary>
    public int CardSectorsWritten
    {
        get
        {
            using (Enter()) return board.Card.SectorsWritten;
        }
    }

    /// <summary>
    /// Writes the card to its image file, making its folder if needed, when the card was written
    /// or the file is missing. Returns true when it wrote the file.
    /// </summary>
    public bool SaveCard(string path)
    {
        using (Enter())
        {
            if (board.Card.SectorsWritten == cardSectorsWrittenAtLoad && HostFiles.Current.FileExists(path)) return false;
            MakeFolderFor(path);
            HostFiles.Current.WriteBytes(path, board.Card.Image);
            cardSectorsWrittenAtLoad = board.Card.SectorsWritten;
            return true;
        }
    }

    /// <summary>
    /// Gives the card a new file system with the programs in /bin and the C runtime, if given, in
    /// /usr/include/c (<see cref="BinPrograms.FillCard"/>),
    /// before the board is started; the card is saved when the program stops.
    /// </summary>
    public void FillCard(IEnumerable<BinProgram> programs, IEnumerable<UsrFile>? cRuntime = null)
    {
        using (Enter())
        {
            BinPrograms.FillCard(board.Card.Image, programs, cRuntime);
            cardSectorsWrittenAtLoad = -1;                              // written: save it
        }
    }

    /// <summary>
    /// Writes a file straight into the card's file system, in place of any old one (its folder
    /// must exist), before the board is started; the card is saved when the program stops.
    /// </summary>
    public void WriteCardFile(string path, byte[] contents, byte flags)
    {
        using (Enter())
        {
            new CardWriter(board.Card.Image).Replace(path, contents, flags);
            cardSectorsWrittenAtLoad = -1;
        }
    }

    /// <summary>
    /// Puts tunes on the card (<see cref="MusicFolder.Put"/>), before the board is started; the card is saved
    /// when the program stops. Returns how many were not there already.
    /// </summary>
    public int PutMusic(IEnumerable<UsrFile> tunes)
    {
        using (Enter())
        {
            int written = MusicFolder.Put(board.Card.Image, tunes);
            if (written > 0) cardSectorsWrittenAtLoad = -1;
            return written;
        }
    }

    /// <summary>The card's size in sectors of 512 bytes.</summary>
    public int CardSectors
    {
        get
        {
            using (Enter()) return board.Card.Sectors;
        }
    }

    /// <summary>
    /// The host sends whether or not the board's RTS asks it to wait (a USB serial adapter that
    /// ignores CTS); bytes that reach a full receive FIFO are lost. False (the default): it waits.
    /// </summary>
    public bool HostIgnoresCts
    {
        get { using (Enter()) return !board.Uart.HardwareFlowControl; }
        set { using (Enter()) board.Uart.HardwareFlowControl = !value; }
    }

    /// <summary>A copy of a card sector.</summary>
    public byte[] ReadCardSector(int sector)
    {
        using (Enter())
        {
            return board.Card.Image.AsSpan(sector * CompactFlash.SectorSize, CompactFlash.SectorSize).ToArray();
        }
    }

    /// <summary>Writes a blank card image file (all zero) of a number of sectors (32 MB by default).</summary>
    public static void CreateCardImage(string path, int sectors = 65536)
    {
        MakeFolderFor(path);
        HostFiles.Current.WriteBytes(path, new byte[(long)sectors * CompactFlash.SectorSize]);
    }

    /// <summary>Presses the reset button: CPU, serial port and VIA (and the card) reset; RAM, ROM and the disk are kept.</summary>
    public void Reset()
    {
        using (Enter())
        {
            board.Serial.ClearReceiveQueue();
            board.Reset();
            ResetThrottle();
        }
    }

    private bool randomRam;

    /// <summary>
    /// True: each power-on fills RAM from a new random seed (the IDE and the board page), as real RAM
    /// differs from one power-on to the next. False (the default): the board's fixed seed, so a run
    /// repeats (<see cref="HopperBoard.RamSeed"/>). Setting it true powers the RAM again at once.
    /// </summary>
    public bool RandomRam
    {
        get => randomRam;
        set
        {
            using (Enter())
            {
                randomRam = value;
                if (value) board.RamSeed = Random.Shared.Next(1, int.MaxValue);
            }
        }
    }

    /// <summary>Switches the board off and on: RAM filled as at power-on (<see cref="RandomRam"/>), CPU and devices reset; ROM and the disk kept.</summary>
    public void PowerCycle()
    {
        using (Enter())
        {
            if (randomRam) board.RamSeed = Random.Shared.Next(1, int.MaxValue);
            board.PowerCycle();
            ResetThrottle();
        }
    }

    /// <summary>Presses the NMI button (the BIOS treats it as a break, like Ctrl+C).</summary>
    public void PressNmi() => board.PressNmi();

    // ---- Serial ----

    /// <summary>
    /// Sends bytes to the board's serial port, as typed or pasted: the 16550 takes them at its line rate,
    /// honouring RTS.
    /// </summary>
    public void Send(IEnumerable<byte> bytes) => board.Receive(bytes);

    public void Send(string text) => board.Receive(text);

    /// <summary>Drops what the host has queued for the board and it has not read (Stop Sending).</summary>
    public void ClearInput() => board.Serial.ClearReceiveQueue();

    /// <summary>A BREAK on the board's serial line (the Reggie terminal's Ctrl+C under `CSI ? 83 h`); 0x03 where the port has no line to break.</summary>
    public void SendBreak()
    {
        if (!board.Serial.SendBreak()) Send(new byte[] { 0x03 });
    }

    /// <summary>Bytes the host has sent that the firmware has not read yet.</summary>
    public int PendingInput => board.Serial.PendingCount;

    /// <summary>True while the firmware has asked the host to wait (RTS off).</summary>
    public bool InputPaused => board.Serial.InputPaused;

    /// <summary>Takes the bytes the firmware has sent since the last call.</summary>
    public List<byte> TakeOutput()
    {
        return new List<byte>(board.TakeOutput());
    }

    // ---- Breakpoints ----

    /// <summary>Replaces the breakpoint addresses.</summary>
    public void SetBreakpoints(IEnumerable<ushort> addresses)
    {
        using (Enter())
        {
            breakpoints.Clear();
            foreach (var a in addresses) breakpoints.Add(a);
            SyncBreakpoints();
        }
    }

    private void SyncBreakpoints()
    {
        board.Breakpoints.Clear();
        foreach (var a in breakpoints) board.Breakpoints.Add(a);
        if (runTo is ushort target) board.Breakpoints.Add(target);
    }

    // ---- Profiling ----

    /// <summary>Counts cycles per method while set (Debug → Profile); null to stop. Thread-safe.</summary>
    public Profiler? Profiler
    {
        get { using (Enter()) return profiler; }
        set { using (Enter()) profiler = value; }
    }

    /// <summary>The profile so far, or an empty list when not profiling. Thread-safe.</summary>
    public List<ProfileRow> ProfileRows()
    {
        using (Enter()) return profiler?.Rows() ?? new List<ProfileRow>();
    }

    /// <summary>Starts the profile again from zero. Thread-safe.</summary>
    public void ResetProfile()
    {
        using (Enter()) profiler?.Reset();
    }

    // ---- Running ----

    /// <summary>Runs (or continues) until a breakpoint, Break All or STP.</summary>
    public void Run()
    {
        using (Enter())
        {
            step = null;
            StartRunning();
        }
    }

    /// <summary>Runs until the PC reaches an address (Run To Cursor), stopping earlier at a breakpoint.</summary>
    public void RunTo(ushort address)
    {
        using (Enter())
        {
            step = null;
            runTo = address;
            SyncBreakpoints();
            StartRunning();
        }
    }

    /// <summary>Starts a source-level step; the machine runs until the step's line is reached (or a breakpoint).</summary>
    public void Step(StepKind kind, DebugMap map)
    {
        using (Enter())
        {
            if (running) return;
            step = new StepController(kind, map, board.Cpu.PC, board.Cpu.SP);
            StartRunning();
        }
    }

    /// <summary>Executes exactly one instruction while stopped.</summary>
    public void StepInstruction()
    {
        using (Enter())
        {
            if (running) return;
            board.Step();
            Stopped(StopReason.Step);
        }
    }

    /// <summary>Stops a running machine (Break All). Returns at once; <see cref="StopCount"/> goes up when it has stopped.</summary>
    public void BreakAll()
    {
        if (running) pauseRequested = true;
        wake.Set();
    }

    /// <summary>Stops the machine and waits until it has (up to a second).</summary>
    public void Pause()
    {
        if (!running) return;
        if (thread == null)
        {
            using (Enter())
            {
                pauseRequested = false;
                if (running) Stopped(StopReason.BreakAll);
            }
            return;
        }
        BreakAll();
        var wait = Stopwatch.StartNew();
        while (running && wait.ElapsedMilliseconds < 1000) Thread.Sleep(1);
    }

    private void StartRunning()
    {
        pauseRequested = false;
        ResetThrottle();
        running = true;
        HearRunning();
        wake.Set();
    }

    private void Stopped(StopReason reason)
    {
        running = false;
        HearRunning();
        step = null;
        if (runTo != null)
        {
            runTo = null;
            SyncBreakpoints();
        }
        if (board.Serial is Uart16C550 uart) uart.FinishTransmit();   // the chip keeps sending while the CPU waits
        LastStop = reason;
        StopCount++;
    }

    /// <summary>The sound card is heard while the board runs at its clock.</summary>
    private void HearRunning()
    {
        if (Sound == null) return;
        Sound.ClockHz = fullSpeed ? 0 : board.ClockHz;
        Sound.Audible = running;
        Sound.BoardCycles = board.Cpu.Cycles;
    }

    private void ResetThrottle()
    {
        baseCycles = board.Cpu.Cycles;
        baseSeconds = clock.Elapsed.TotalSeconds;
    }

    /// <summary>Takes the gate for a caller of the session: <c>using (Enter())</c>.</summary>
    private Held Enter()
    {
        Interlocked.Increment(ref waiting);
        Monitor.Enter(gate);
        Interlocked.Decrement(ref waiting);
        return new Held(gate);
    }

    private readonly struct Held : IDisposable
    {
        private readonly object gate;

        public Held(object gate) => this.gate = gate;

        public void Dispose() => Monitor.Exit(gate);
    }

    private void Loop()
    {
        while (!disposed)
        {
            if (!running)
            {
                wake.WaitOne(50);
                continue;
            }
            // at full speed it would take the gate again before a caller it let go to had woken
            var turn = new SpinWait();
            while (Volatile.Read(ref waiting) > 0) turn.SpinOnce();
            if (RunSlice() > 0.002) Thread.Sleep(1);
        }
    }

    /// <summary>
    /// Runs one slice of the machine (a Break All asked for stops it instead). Returns how far
    /// the emulated time is ahead of real time, in seconds (0 at full speed or once it has stopped).
    /// </summary>
    private double RunSlice()
    {
        lock (gate)
        {
            if (!running) return 0;
            if (pauseRequested)
            {
                pauseRequested = false;
                Stopped(StopReason.BreakAll);
                return 0;
            }
            long slice = fullSpeed ? 200_000 : 8_000;
            var reason = step != null ? RunStepping(slice) : profiler != null ? RunProfiling(slice) : RunFree(slice);
            if (reason != StopReason.None)
            {
                Stopped(reason);
                return 0;
            }
            if (Sound != null) Sound.BoardCycles = board.Cpu.Cycles;
            double now = clock.Elapsed.TotalSeconds;
            UpdateRate(now);
            if (fullSpeed) return 0;
            double due = (board.Cpu.Cycles - baseCycles) / (double)board.ClockHz;
            double ahead = due - (now - baseSeconds);
            if (ahead < -0.1) ResetThrottle(); // far behind (a slow host or a debugger): don't race to catch up
            return ahead;
        }
    }

    /// <summary>True when the machine runs on its own thread; false when the UI drives it with <see cref="Advance"/>.</summary>
    public bool OwnThread => thread != null;

    /// <summary>
    /// Runs the machine on the caller's thread for as much emulated time as real time has passed
    /// (at full speed, as much as fits), for at most <paramref name="budget"/> of real time: how the
    /// browser, which has one thread, drives it from the UI's timer. Nothing when it runs on its own thread.
    /// </summary>
    public void Advance(TimeSpan budget)
    {
        if (thread != null || disposed) return;
        var spent = Stopwatch.StartNew();
        while (running && spent.Elapsed < budget)
        {
            if (RunSlice() > 0) break;     // caught up with real time
        }
    }

    private StopReason RunFree(long cycles)
    {
        long end = board.Cpu.Cycles + cycles;
        while (true)
        {
            var result = board.RunCycles(end - board.Cpu.Cycles);
            if (result == RunResult.Stopped) return StopReason.Halted;
            if (result != RunResult.Breakpoint) return StopReason.None;
            return runTo is ushort target && board.Cpu.PC == target && !breakpoints.Contains(target)
                ? StopReason.RunToCursor : StopReason.Breakpoint;
        }
    }

    /// <summary>As <see cref="RunFree"/>, one instruction at a time, counting each one's cycles for the profiler.</summary>
    private StopReason RunProfiling(long cycles)
    {
        var cpu = board.Cpu;
        var counter = profiler!;
        long end = cpu.Cycles + cycles;
        bool first = true;
        while (cpu.Cycles < end)
        {
            if (cpu.Stopped) return StopReason.Halted;
            ushort pc = cpu.PC;
            if (!first && board.Breakpoints.Count > 0 && board.Breakpoints.Contains(pc))
                return runTo is ushort target && pc == target && !breakpoints.Contains(target) ? StopReason.RunToCursor : StopReason.Breakpoint;
            first = false;
            byte opcode = board.Peek(pc);
            counter.Record(pc, board.Step());
            // a JSR or JMP that went where it says (not an interrupt taken instead): perhaps a call
            if (opcode is 0x20 or 0x4C && cpu.PC == (ushort)(board.Peek((ushort)(pc + 1)) | (board.Peek((ushort)(pc + 2)) << 8)))
                counter.RecordJump(cpu.PC);
        }
        return StopReason.None;
    }

    private StopReason RunStepping(long cycles)
    {
        var cpu = board.Cpu;
        long end = cpu.Cycles + cycles;
        while (cpu.Cycles < end)
        {
            if (cpu.Stopped) return StopReason.Halted;
            ushort pcBefore = cpu.PC;
            byte spBefore = cpu.SP;
            byte opcode = board.Peek(pcBefore);
            board.Step();
            if (step!.ShouldStop(pcBefore, spBefore, opcode, cpu.PC, cpu.SP)) return StopReason.Step;
            if (breakpoints.Contains(cpu.PC)) return StopReason.Breakpoint;
        }
        return StopReason.None;
    }

    private void UpdateRate(double now)
    {
        if (now - rateSeconds < 0.5) return;
        if (rateSeconds > 0) MegaHertz = (board.Cpu.Cycles - rateCycles) / (now - rateSeconds) / 1e6;
        rateCycles = board.Cpu.Cycles;
        rateSeconds = now;
    }

    /// <summary>
    /// Runs the machine on the caller's thread for a number of emulated cycles (for tests and for
    /// boot-up before the UI shows). Only while it is not running on its own thread.
    /// </summary>
    public StopReason RunForCycles(long cycles)
    {
        using (Enter())
        {
            if (running) throw new InvalidOperationException("The machine is running.");
            var reason = step != null ? RunStepping(cycles) : profiler != null ? RunProfiling(cycles) : RunFree(cycles);
            if (reason != StopReason.None) Stopped(reason);
            return reason;
        }
    }

    /// <summary>Starts a step and finishes it on the caller's thread (up to a number of cycles), for tests.</summary>
    public StopReason StepNow(StepKind kind, DebugMap map, long maxCycles = 80_000_000)
    {
        using (Enter())
        {
            step = new StepController(kind, map, board.Cpu.PC, board.Cpu.SP);
            var reason = RunStepping(maxCycles);
            if (reason == StopReason.None) step = null;
            else Stopped(reason);
            return reason;
        }
    }

    // ---- Inspection ----

    /// <summary>The registers now.</summary>
    public CpuSnapshot Snapshot()
    {
        using (Enter())
        {
            var c = board.Cpu;
            return new CpuSnapshot(c.A, c.X, c.Y, c.SP, c.PC, c.P, c.Cycles, c.Stopped, c.Waiting);
        }
    }

    /// <summary>Reads memory without side effects (I/O registers are peeked, not read).</summary>
    public byte[] ReadMemory(int start, int count)
    {
        using (Enter()) return board.PeekMemory((ushort)start, count);
    }

    /// <summary>Reads one byte without side effects.</summary>
    public byte Peek(ushort address)
    {
        using (Enter()) return board.Peek(address);
    }

    /// <summary>Writes memory (RAM or ROM) directly, as a debugger does.</summary>
    public void Poke(ushort address, byte value)
    {
        using (Enter()) board.Poke(address, value);
    }

    /// <summary>The call stack now, from the map.</summary>
    public List<StackFrame> CallStack(DebugMap map)
    {
        using (Enter()) return map.CallStack(board.Peek, board.Cpu.PC, board.Cpu.SP);
    }

    public void Dispose()
    {
        disposed = true;
        running = false;
        wake.Set();
        thread?.Join(1000);
        wake.Dispose();
    }
}

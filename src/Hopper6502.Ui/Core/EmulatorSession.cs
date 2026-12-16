using System.Diagnostics;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>Why the emulated machine stopped running.</summary>
public enum StopReason { None, Breakpoint, Step, BreakAll, RunToCursor, Halted }

/// <summary>The CPU's registers at one moment.</summary>
public readonly record struct CpuSnapshot(byte A, byte X, byte Y, byte SP, ushort PC, byte P, long Cycles, bool Stopped, bool Waiting);

/// <summary>
/// The IDE's handle on the emulated Hopper 6502 SBC (v2 or v3): the one place the app touches
/// the board (<see cref="HopperSbcV2"/>, <see cref="HopperSbcV3"/>), so changes to the emulator's API
/// stay here. Runs the board at its clock (throttled to real time) or at full speed, on its own thread or (in the browser) from the UI's timer through <see cref="Advance"/>; stops at breakpoints and at the end
/// of source-level steps, passes serial bytes both ways, and lets the UI read registers and
/// memory. UI-free: the app polls <see cref="Running"/>, <see cref="StopCount"/> and
/// <see cref="TakeOutput"/> from a timer.
/// </summary>
public sealed class EmulatorSession : IDisposable
{
    private readonly HopperBoard board;
    private int cardSectorsWrittenAtLoad;
    private readonly object gate = new();
    private readonly Thread? thread;
    private readonly AutoResetEvent wake = new(false);
    private readonly HashSet<ushort> breakpoints = new();
    private readonly Stopwatch clock = new();
    private volatile bool running;
    private volatile bool disposed;
    private volatile bool pauseRequested;
    private StepController? step;
    private HopperDebugger? hopper;
    private Profiler? profiler;
    private ushort? runTo;
    private long baseCycles;
    private double baseSeconds;
    private long rateCycles;
    private double rateSeconds;
    private bool fullSpeed;

    /// <summary>
    /// A new machine, held in reset until loaded and started: v2 at <paramref name="clockHz"/>
    /// (14 MHz when 0) with a blank 32 MB card and the FAST jumper fitted or open; or v3 (3.3 V,
    /// 6 MHz) with an erased flash.
    /// </summary>
    /// <param name="ownThread">True: it runs on a thread of its own; false: the caller drives it with <see cref="Advance"/>.</param>
    public EmulatorSession(BoardModel model = BoardModel.V2, long clockHz = 0, bool fastJumper = true, bool ownThread = true)
    {
        board = model == BoardModel.V3
            ? new HopperSbcV3(clockHz > 0 ? clockHz : HopperSbcV3.ClockHzRated)
            : new HopperSbcV2(clockHz > 0 ? clockHz : HopperSbcV2.FastClockHz, fastJumper: fastJumper);
        board.BufferOutput = true;
        if (ownThread)
        {
            thread = new Thread(Loop) { IsBackground = true, Name = "Hopper 6502 emulator" };
            thread.Start();
        }
        clock.Start();
    }

    /// <summary>The CPU clock the board runs at in real time (14 or 8 MHz on v2; 6 MHz on v3).</summary>
    public long ClockHz => board.ClockHz;

    /// <summary>Which board this is.</summary>
    public BoardModel Model => board.Model;

    /// <summary>True on v2 with the FAST jumper fitted (the 14 MHz wait counts).</summary>
    public bool FastJumper => board is HopperSbcV2 { FastJumper: true };

    /// <summary>The board's name ("Hopper 6502 SBC v2").</summary>
    public string BoardName => board.Name;

    /// <summary>True on v2: the disk is a CompactFlash card.</summary>
    public bool HasCard => board is HopperSbcV2;

    /// <summary>The serial line speed the board's firmware runs (115200).</summary>
    public int BaudRate => HopperSbcV2.BaudRate;

    /// <summary>Wait cycles the board has added (v2's slow devices).</summary>
    public long WaitCycles
    {
        get
        {
            lock (gate) return board.WaitCycles;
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
            lock (gate)
            {
                fullSpeed = value;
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
        lock (gate) board.LoadRom(image, (ushort)origin);
    }

    private static void MakeFolderFor(string path)
    {
        string? folder = Path.GetDirectoryName(Path.GetFullPath(path));
        if (!string.IsNullOrEmpty(folder)) HostFiles.Current.CreateFolder(folder);
    }

    /// <summary>
    /// True when the board's disk holds no BIOS file system yet, so an upload formats it first: on v2
    /// a card without the 'HF4' signature, on v3 an unformatted flash.
    /// </summary>
    public bool DiskNeedsFormat
    {
        get
        {
            lock (gate)
            {
                if (board is HopperSbcV2 v2) return !(v2.Card.Image[0] == 'H' && v2.Card.Image[1] == 'F' && v2.Card.Image[2] == '4');
                return board is HopperSbcV3 v3 && !new Hf3Volume(v3.Flash.Data).IsFormatted;
            }
        }
    }

    /// <summary>A copy of the card's first sectors (all of it by default); v2 only.</summary>
    public byte[] CardSnapshot(int sectors = int.MaxValue)
    {
        lock (gate)
        {
            var v2 = board as HopperSbcV2 ?? throw new InvalidOperationException("The v3 board has no CompactFlash card.");
            int bytes = (int)Math.Min((long)sectors * CompactFlash.SectorSize, v2.Card.Image.Length);
            return v2.Card.Image.AsSpan(0, bytes).ToArray();
        }
    }

    /// <summary>True for the v3 board: its files are in its flash.</summary>
    public bool HasFlash => board is HopperSbcV3;

    /// <summary>
    /// Loads the v3 flash from an image file (a missing file leaves it erased). Load the BIOS
    /// (<see cref="LoadRom"/>) after it: the BIOS's part of the flash is then the one built. Nothing on v2.
    /// </summary>
    public void LoadFlash(string path)
    {
        lock (gate)
        {
            if (board is not HopperSbcV3 v3) return;
            if (HostFiles.Current.FileExists(path)) v3.Flash.Load(HostFiles.Current.ReadBytes(path));
            flashChangesAtLoad = v3.Flash.Changes;
        }
    }

    /// <summary>
    /// Writes the v3 flash to its image file when it changed since it was loaded or the file is
    /// missing. Nothing on v2. Returns true when it wrote the file.
    /// </summary>
    public bool SaveFlash(string path)
    {
        lock (gate)
        {
            if (board is not HopperSbcV3 v3) return false;
            if (v3.Flash.Changes == flashChangesAtLoad && HostFiles.Current.FileExists(path)) return false;
            MakeFolderFor(path);
            HostFiles.Current.WriteBytes(path, v3.Flash.Data);
            flashChangesAtLoad = v3.Flash.Changes;
            return true;
        }
    }

    /// <summary>A copy of the v3 flash (512K).</summary>
    public byte[] FlashSnapshot()
    {
        lock (gate)
        {
            var v3 = board as HopperSbcV3 ?? throw new InvalidOperationException("Only the v3 board has a flash disk.");
            return (byte[])v3.Flash.Data.Clone();
        }
    }

    private long flashChangesAtLoad;

    /// <summary>Loads the CompactFlash card from an image file (a missing file leaves the blank 32 MB card). Nothing on v3.</summary>
    public void LoadCard(string path)
    {
        lock (gate)
        {
            if (board is not HopperSbcV2 v2) return;
            if (HostFiles.Current.FileExists(path)) v2.Card.Load(HostFiles.Current.ReadBytes(path));
            cardSectorsWrittenAtLoad = v2.Card.SectorsWritten;
        }
    }

    /// <summary>Puts a card image in the socket (v2 only): the board page's card, kept in the browser.</summary>
    public void LoadCardImage(byte[] image)
    {
        lock (gate)
        {
            if (board is not HopperSbcV2 v2) return;
            v2.Card.Load(image);
            cardSectorsWrittenAtLoad = v2.Card.SectorsWritten;
        }
    }

    /// <summary>Sectors the board has written to its card so far (v2; 0 on v3): a change means the card needs keeping.</summary>
    public int CardSectorsWritten
    {
        get
        {
            lock (gate) return board is HopperSbcV2 v2 ? v2.Card.SectorsWritten : 0;
        }
    }

    /// <summary>
    /// Writes the card to its image file, making its folder if needed, when the card was written
    /// or the file is missing. Nothing on v3. Returns true when it wrote the file.
    /// </summary>
    public bool SaveCard(string path)
    {
        lock (gate)
        {
            if (board is not HopperSbcV2 v2) return false;
            if (v2.Card.SectorsWritten == cardSectorsWrittenAtLoad && HostFiles.Current.FileExists(path)) return false;
            MakeFolderFor(path);
            HostFiles.Current.WriteBytes(path, v2.Card.Image);
            cardSectorsWrittenAtLoad = v2.Card.SectorsWritten;
            return true;
        }
    }

    /// <summary>
    /// Gives the v2 card a new file system with the programs in /bin and the C runtime, if given, in
    /// /usr/include/c (<see cref="BinPrograms.FillCard"/>),
    /// before the board is started; the card is saved when the program stops. Nothing on v3.
    /// </summary>
    public void FillCard(IEnumerable<BinProgram> programs, IEnumerable<UsrFile>? cRuntime = null)
    {
        lock (gate)
        {
            if (board is not HopperSbcV2 v2) return;
            BinPrograms.FillCard(v2.Card.Image, programs, cRuntime);
            cardSectorsWrittenAtLoad = -1;                              // written: save it
        }
    }

    /// <summary>
    /// Writes a file straight into the v2 card's file system, in place of any old one (its folder
    /// must exist), before the board is started; the card is saved when the program stops.
    /// </summary>
    public void WriteCardFile(string path, byte[] contents, byte flags)
    {
        lock (gate)
        {
            var v2 = board as HopperSbcV2 ?? throw new InvalidOperationException("The v3 board has no CompactFlash card.");
            new CardWriter(v2.Card.Image).Replace(path, contents, flags);
            cardSectorsWrittenAtLoad = -1;
        }
    }

    /// <summary>The card's size in sectors of 512 bytes (0 on v3).</summary>
    public int CardSectors
    {
        get
        {
            lock (gate) return board is HopperSbcV2 v2 ? v2.Card.Sectors : 0;
        }
    }

    /// <summary>
    /// v2: the host sends whether or not the board's RTS asks it to wait (a USB serial adapter that
    /// ignores CTS); bytes that reach a full receive FIFO are lost. False (the default): it waits.
    /// </summary>
    public bool HostIgnoresCts
    {
        get { lock (gate) return board is HopperSbcV2 v2 && !v2.Uart.HardwareFlowControl; }
        set { lock (gate) if (board is HopperSbcV2 v2) v2.Uart.HardwareFlowControl = !value; }
    }

    /// <summary>A copy of a card sector (v2 only).</summary>
    public byte[] ReadCardSector(int sector)
    {
        lock (gate)
        {
            var v2 = board as HopperSbcV2 ?? throw new InvalidOperationException("The v3 board has no CompactFlash card.");
            return v2.Card.Image.AsSpan(sector * CompactFlash.SectorSize, CompactFlash.SectorSize).ToArray();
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
        lock (gate)
        {
            board.Serial.ClearReceiveQueue();
            board.Reset();
            ResetThrottle();
        }
    }

    /// <summary>Switches the board off and on: RAM cleared, CPU and devices reset; ROM and the disk kept.</summary>
    public void PowerCycle()
    {
        lock (gate)
        {
            board.PowerCycle();
            ResetThrottle();
        }
    }

    /// <summary>Presses the NMI button (the BIOS treats it as a break, like Ctrl+C).</summary>
    public void PressNmi() => board.PressNmi();

    // ---- Serial ----

    /// <summary>
    /// Sends bytes to the board's serial port, as typed or pasted: the 16550 (v2) takes them at its line rate,
    /// honouring RTS; the USB FIFO (v3) as fast as it has room.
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

    /// <summary>True while the firmware has asked the host to wait (RTS off on v2).</summary>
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
        lock (gate)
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
        if (hopper is { Watching: true }) board.Breakpoints.Add(HopperDebugger.DispatchAddress);
    }

    // ---- Hopper ----

    /// <summary>
    /// The Hopper program's debugger (a .hs run on hvm), or null: while it watches, the board stops
    /// at each hvm dispatch and asks it whether to stop there (<see cref="HopperDebugger"/>).
    /// </summary>
    public HopperDebugger? Hopper
    {
        get { lock (gate) return hopper; }
        set
        {
            lock (gate)
            {
                hopper = value;
                SyncBreakpoints();
            }
        }
    }

    /// <summary>Gives the Hopper debugger its breakpoints and whether it tracks the program (call again after changing either).</summary>
    public void SyncHopper(IEnumerable<LineKey> lines, bool tracking)
    {
        lock (gate)
        {
            if (hopper == null) return;
            hopper.SetBreakpoints(lines);
            hopper.Tracking = tracking;
            SyncBreakpoints();
        }
    }

    /// <summary>Runs the Hopper program until it enters a line (Run To Cursor), stopping earlier at a breakpoint.</summary>
    public void RunHopperTo(LineKey line)
    {
        lock (gate)
        {
            if (running || hopper == null) return;
            step = null;
            hopper.RunToLine = line;
            SyncBreakpoints();
            StartRunning();
        }
    }

    /// <summary>Starts a step through the Hopper program's source (F11, F10, Shift+F11), or stops at its first line when it has not started.</summary>
    public void StepHopper(StepKind kind)
    {
        lock (gate)
        {
            if (running || hopper == null) return;
            step = null;
            hopper.BeginStep(kind);
            SyncBreakpoints();
            StartRunning();
        }
    }

    // ---- Profiling ----

    /// <summary>Counts cycles per method while set (Debug → Profile); null to stop. Thread-safe.</summary>
    public Profiler? Profiler
    {
        get { lock (gate) return profiler; }
        set { lock (gate) profiler = value; }
    }

    /// <summary>The profile so far, or an empty list when not profiling. Thread-safe.</summary>
    public List<ProfileRow> ProfileRows()
    {
        lock (gate) return profiler?.Rows() ?? new List<ProfileRow>();
    }

    /// <summary>Starts the profile again from zero. Thread-safe.</summary>
    public void ResetProfile()
    {
        lock (gate) profiler?.Reset();
    }

    // ---- Running ----

    /// <summary>Runs (or continues) until a breakpoint, Break All or STP.</summary>
    public void Run()
    {
        lock (gate)
        {
            step = null;
            StartRunning();
        }
    }

    /// <summary>Runs until the PC reaches an address (Run To Cursor), stopping earlier at a breakpoint.</summary>
    public void RunTo(ushort address)
    {
        lock (gate)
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
        lock (gate)
        {
            if (running) return;
            step = new StepController(kind, map, board.Cpu.PC, board.Cpu.SP);
            StartRunning();
        }
    }

    /// <summary>Executes exactly one instruction while stopped.</summary>
    public void StepInstruction()
    {
        lock (gate)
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
            lock (gate)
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
        wake.Set();
    }

    private void Stopped(StopReason reason)
    {
        running = false;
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

    private void ResetThrottle()
    {
        baseCycles = board.Cpu.Cycles;
        baseSeconds = clock.Elapsed.TotalSeconds;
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
            if (hopper is { Watching: true } && board.Cpu.PC == HopperDebugger.DispatchAddress && !breakpoints.Contains(HopperDebugger.DispatchAddress))
            {
                // an hvm instruction is about to be dispatched: the Hopper debugger decides
                var hit = hopper.OnDispatch(board.Peek, board.Cpu.Y);
                if (hit != HopperHit.None)
                {
                    SyncBreakpoints();
                    return hit switch { HopperHit.Step => StopReason.Step, HopperHit.RunTo => StopReason.RunToCursor, _ => StopReason.Breakpoint };
                }
                if (board.Cpu.Cycles >= end) return StopReason.None;
                continue;                                        // on: the dispatch is not checked again
            }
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
        lock (gate)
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
        lock (gate)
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
        lock (gate)
        {
            var c = board.Cpu;
            return new CpuSnapshot(c.A, c.X, c.Y, c.SP, c.PC, c.P, c.Cycles, c.Stopped, c.Waiting);
        }
    }

    /// <summary>Reads memory without side effects (I/O registers are peeked, not read).</summary>
    public byte[] ReadMemory(int start, int count)
    {
        lock (gate) return board.PeekMemory((ushort)start, count);
    }

    /// <summary>Reads one byte without side effects.</summary>
    public byte Peek(ushort address)
    {
        lock (gate) return board.Peek(address);
    }

    /// <summary>Writes memory (RAM or ROM) directly, as a debugger does.</summary>
    public void Poke(ushort address, byte value)
    {
        lock (gate) board.Poke(address, value);
    }

    /// <summary>The call stack now, from the map.</summary>
    public List<StackFrame> CallStack(DebugMap map)
    {
        lock (gate) return map.CallStack(board.Peek, board.Cpu.PC, board.Cpu.SP);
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

namespace Hopper6502.Emu;

/// <summary>
/// A TL16C550C UART (the v2 board's serial port), seen through its eight registers, with a host
/// terminal on the other end of the line.
/// <list type="bullet">
/// <item>Registers: RBR / THR / DLL (0), IER / DLM (1), IIR / FCR (2), LCR (3), MCR (4), LSR (5),
/// MSR (6), SCR (7); LCR bit 7 (DLAB) selects the divisor latch at 0 and 1.</item>
/// <item>16-byte receive and transmit FIFOs (FCR bit 0), receive trigger levels 1, 4, 8 and 14,
/// and a 1-byte holding register each way with the FIFOs off.</item>
/// <item>Interrupts in the chip's priority order: line status (overrun), received data at the
/// trigger level, character timeout (no character in or out of the receive FIFO for four
/// character times), transmitter holding register empty, modem status. <see cref="Irq"/> is the
/// chip's active-high INTRPT output (not gated by OUT2).</item>
/// <item>Character time from the crystal: start + data + parity + stop bits, times 16 times the
/// divisor, at <see cref="CrystalHz"/>; converted to CPU cycles at the board's clock. A divisor of
/// 0 stops the baud generator: nothing moves until the firmware sets one.</item>
/// <item>Automatic flow control (MCR bit 5): auto-CTS holds the transmitter while the host's CTS
/// is off; auto-RTS (with MCR bit 1) turns RTS off when the receive FIFO reaches the trigger level
/// (15 bytes for trigger 14) and on again when it has emptied (below 15 for trigger 14).</item>
/// <item>The host sends a byte only while RTS is on (when <see cref="HardwareFlowControl"/>) and
/// not stopped by XOFF (when <see cref="SoftwareFlowControl"/>), one character time per byte.
/// A byte that arrives at a full FIFO is lost (with the FIFOs off it overwrites RBR) and sets the overrun bit.</item>
/// <item>Loopback (MCR bit 4): the transmitter feeds the receiver, CTS / DSR / RI / DCD read
/// RTS / DTR / OUT1 / OUT2, and nothing goes to or comes from the host.</item>
/// </list>
/// A BREAK from the host (<see cref="SendBreak"/>) is a 0 byte with LSR BI set. Not modelled: parity and framing errors, the LSR FIFO-error bit, DMA mode signals.
/// </summary>
public sealed class Uart16C550 : ISerialPort
{
    /// <summary>The v2 board's UART crystal: 115200 baud with divisor 1.</summary>
    public const long CrystalHz = 1_843_200;

    /// <summary>Bytes each FIFO holds.</summary>
    public const int FifoDepth = 16;

    /// <summary>Register offsets.</summary>
    public const int RegData = 0, RegIer = 1, RegIir = 2, RegFcr = 2, RegLcr = 3, RegMcr = 4, RegLsr = 5, RegMsr = 6, RegScr = 7;

    /// <summary>Line status register bits.</summary>
    public const byte LsrDataReady = 0x01, LsrOverrun = 0x02, LsrBreak = 0x10, LsrThrEmpty = 0x20, LsrTransmitterEmpty = 0x40;

    /// <summary>Interrupt enable register bits.</summary>
    public const byte IerReceivedData = 0x01, IerThrEmpty = 0x02, IerLineStatus = 0x04, IerModemStatus = 0x08;

    /// <summary>Interrupt identification codes (IIR bits 3-0; bits 7-6 are set while the FIFOs are on).</summary>
    public const byte IirNone = 0x01, IirLineStatus = 0x06, IirReceivedData = 0x04, IirTimeout = 0x0C, IirThrEmpty = 0x02, IirModemStatus = 0x00;

    /// <summary>Modem control register bits.</summary>
    public const byte McrDtr = 0x01, McrRts = 0x02, McrOut1 = 0x04, McrOut2 = 0x08, McrLoop = 0x10, McrAutoFlow = 0x20;

    /// <summary>Modem status register bits.</summary>
    public const byte MsrDeltaCts = 0x01, MsrCts = 0x10, MsrDsr = 0x20, MsrRi = 0x40, MsrDcd = 0x80;

    /// <summary>XON and XOFF.</summary>
    public const byte Xon = 0x11, Xoff = 0x13;

    private readonly object queueLock = new();
    private readonly Queue<byte> hostQueue = new();
    private readonly Queue<byte> receiveFifo = new();
    private readonly Queue<byte> transmitFifo = new();
    private byte ier, lcr, mcr, fcr, scr, dll, dlm;
    private byte lastReceived;
    private bool overrun;
    private volatile bool breakReceived;
    private bool thrInterrupt;
    private byte modemDeltas;
    private bool shifting;
    private byte shiftByte;
    private long shiftLeft;
    private bool arriving;
    private byte arrivingByte;
    private long arriveLeft;
    private long receiveIdle;
    private bool autoRtsOff;
    private bool stoppedByXoff;
    private bool hostClearToSend = true;

    /// <summary>A UART on a board with a CPU clock (for character times in CPU cycles).</summary>
    public Uart16C550(long cpuClockHz = 14_745_600, long crystalHz = CrystalHz)
    {
        if (cpuClockHz <= 0) throw new ArgumentOutOfRangeException(nameof(cpuClockHz));
        if (crystalHz <= 0) throw new ArgumentOutOfRangeException(nameof(crystalHz));
        CpuClockHz = cpuClockHz;
        CrystalFrequency = crystalHz;
        Reset();
    }

    /// <inheritdoc/>
    public event Action<byte>? Transmitted;

    /// <summary>The CPU clock the character times are counted in.</summary>
    public long CpuClockHz { get; }

    /// <summary>The UART's crystal in Hz.</summary>
    public long CrystalFrequency { get; }

    /// <summary>The divisor latch (DLM:DLL).</summary>
    public int Divisor => dll | dlm << 8;

    /// <summary>The baud rate the divisor gives (0 while the divisor is 0).</summary>
    public long BaudRate => Divisor == 0 ? 0 : CrystalFrequency / (16L * Divisor);

    /// <summary>Bits per character from LCR: start, 5-8 data, parity, 1 or 2 stop.</summary>
    public int BitsPerCharacter => 1 + 5 + (lcr & 0x03) + ((lcr & 0x08) != 0 ? 1 : 0) + ((lcr & 0x04) != 0 ? 2 : 1);

    /// <summary>CPU cycles one character takes on the line (0 while the divisor is 0).</summary>
    public long CyclesPerCharacter => Divisor == 0 ? 0
        : (BitsPerCharacter * 16L * Divisor * CpuClockHz + CrystalFrequency / 2) / CrystalFrequency;

    /// <summary>True while the FIFOs are enabled (FCR bit 0).</summary>
    public bool FifosEnabled => (fcr & 0x01) != 0;

    /// <summary>The receive FIFO's trigger level: 1, 4, 8 or 14 (1 with the FIFOs off).</summary>
    public int ReceiveTrigger => !FifosEnabled ? 1 : (fcr >> 6) switch { 0 => 1, 1 => 4, 2 => 8, _ => 14 };

    /// <summary>The line control register.</summary>
    public byte LineControl => lcr;

    /// <summary>The modem control register.</summary>
    public byte ModemControl => mcr;

    /// <summary>The interrupt enable register.</summary>
    public byte InterruptEnable => ier;

    /// <summary>True in loopback mode (MCR bit 4).</summary>
    public bool Loopback => (mcr & McrLoop) != 0;

    /// <summary>True with automatic flow control on (MCR bit 5).</summary>
    public bool AutoFlow => (mcr & McrAutoFlow) != 0;

    /// <summary>The RTS output as the host sees it (off in loopback).</summary>
    public bool Rts => !Loopback && (mcr & McrRts) != 0 && !(AutoFlow && autoRtsOff);

    /// <summary>The host's CTS input (the terminal is ready to take bytes). Default true.</summary>
    public bool HostClearToSend
    {
        get => hostClearToSend;
        set
        {
            if (value == hostClearToSend) return;
            hostClearToSend = value;
            if (!Loopback) modemDeltas |= MsrDeltaCts;
        }
    }

    /// <summary>When true (the default) the host sends only while RTS is on, as the board's RTS/CTS wiring asks.</summary>
    public bool HardwareFlowControl { get; set; } = true;

    /// <summary>When true (the default) a transmitted XOFF pauses the host until XON.</summary>
    public bool SoftwareFlowControl { get; set; } = true;

    /// <summary>True while the firmware has sent XOFF (and not yet XON).</summary>
    public bool StoppedByXoff => stoppedByXoff;

    /// <inheritdoc/>
    public bool InputPaused => stoppedByXoff || (HardwareFlowControl && !Rts);

    /// <summary>Bytes in the receive FIFO.</summary>
    public int ReceiveLevel
    {
        get
        {
            lock (queueLock) return receiveFifo.Count;
        }
    }

    /// <summary>Bytes waiting in the transmit FIFO (not counting the one being shifted out).</summary>
    public int TransmitLevel => transmitFifo.Count;

    /// <inheritdoc/>
    public int PendingCount
    {
        get
        {
            lock (queueLock) return hostQueue.Count + receiveFifo.Count + (arriving ? 1 : 0);
        }
    }

    /// <summary>Bytes lost to overruns since the last reset.</summary>
    public int OverrunCount { get; private set; }

    /// <summary>The interrupt identification register now (bits 7-6 set while the FIFOs are on).</summary>
    public byte InterruptId => (byte)(PendingInterrupt() | (FifosEnabled ? 0xC0 : 0x00));

    /// <inheritdoc/>
    public bool Irq => PendingInterrupt() != IirNone;

    /// <summary>The line status register (without side effects).</summary>
    public byte LineStatus
    {
        get
        {
            int value = 0;
            if (ReceiveLevel > 0) value |= LsrDataReady;
            if (overrun) value |= LsrOverrun;
            if (breakReceived) value |= LsrBreak;
            if (transmitFifo.Count == 0) value |= LsrThrEmpty;
            if (transmitFifo.Count == 0 && !shifting) value |= LsrTransmitterEmpty;
            return (byte)value;
        }
    }

    /// <summary>The modem status register (without side effects).</summary>
    public byte ModemStatus
    {
        get
        {
            int value = modemDeltas;
            if (Loopback)
            {
                if ((mcr & McrRts) != 0) value |= MsrCts;
                if ((mcr & McrDtr) != 0) value |= MsrDsr;
                if ((mcr & McrOut1) != 0) value |= MsrRi;
                if ((mcr & McrOut2) != 0) value |= MsrDcd;
            }
            else
            {
                if (hostClearToSend) value |= MsrCts;
                value |= MsrDsr | MsrDcd;
            }
            return (byte)value;
        }
    }

    /// <inheritdoc/>
    public void Receive(byte value)
    {
        lock (queueLock) hostQueue.Enqueue(value);
    }

    /// <inheritdoc/>
    public void Receive(IEnumerable<byte> values)
    {
        lock (queueLock)
        {
            foreach (byte value in values) hostQueue.Enqueue(value);
        }
    }

    /// <summary>
    /// A BREAK received: a 0 byte goes into the receive FIFO, at once and ahead of the host's queue,
    /// with LSR bit 4 (BI) set until LSR is read, as a 16550 flags a line held at space for longer
    /// than a character.
    /// </summary>
    public bool SendBreak()
    {
        if (Loopback) return true;
        lock (queueLock)
        {
            if (receiveFifo.Count < (FifosEnabled ? FifoDepth : 1)) receiveFifo.Enqueue(0);
            else { overrun = true; OverrunCount++; }
        }
        breakReceived = true;
        return true;
    }

    /// <inheritdoc/>
    public void ClearReceiveQueue()
    {
        lock (queueLock) hostQueue.Clear();
    }

    /// <summary>A hardware reset (MR): registers to their reset values, FIFOs off and empty.</summary>
    public void Reset()
    {
        ier = lcr = mcr = fcr = scr = 0;
        lock (queueLock)
        {
            receiveFifo.Clear();
            if (arriving) hostQueue.Enqueue(arrivingByte);   // a byte half-received goes back to the host's queue
        }
        transmitFifo.Clear();
        overrun = false;
        thrInterrupt = false;
        breakReceived = false;
        modemDeltas = 0;
        shifting = false;
        arriving = false;
        receiveIdle = 0;
        autoRtsOff = false;
        stoppedByXoff = false;
        OverrunCount = 0;
    }

    /// <inheritdoc/>
    public byte Read(int register)
    {
        register &= 7;
        bool dlab = (lcr & 0x80) != 0;
        switch (register)
        {
            case RegData:
                if (dlab) return dll;
                lock (queueLock)
                {
                    if (receiveFifo.Count > 0) lastReceived = receiveFifo.Dequeue();
                }
                receiveIdle = 0;
                UpdateAutoRts();
                return lastReceived;
            case RegIer:
                return dlab ? dlm : ier;
            case RegIir:
                byte id = InterruptId;
                if ((id & 0x0F) == IirThrEmpty) thrInterrupt = false;   // reading IIR clears a THRE interrupt
                return id;
            case RegLsr:
                byte status = LineStatus;
                overrun = false;
                breakReceived = false;
                return status;
            case RegMsr:
                byte modem = ModemStatus;
                modemDeltas = 0;
                return modem;
            default:
                return Peek(register);
        }
    }

    /// <inheritdoc/>
    public byte Peek(int register)
    {
        register &= 7;
        bool dlab = (lcr & 0x80) != 0;
        switch (register)
        {
            case RegData:
                if (dlab) return dll;
                lock (queueLock) return receiveFifo.Count > 0 ? receiveFifo.Peek() : lastReceived;
            case RegIer: return dlab ? dlm : ier;
            case RegIir: return InterruptId;
            case RegLcr: return lcr;
            case RegMcr: return mcr;
            case RegLsr: return LineStatus;
            case RegMsr: return ModemStatus;
            default: return scr;
        }
    }

    /// <inheritdoc/>
    public void Write(int register, byte value)
    {
        register &= 7;
        bool dlab = (lcr & 0x80) != 0;
        switch (register)
        {
            case RegData:
                if (dlab) { dll = value; break; }
                WriteTransmit(value);
                break;
            case RegIer:
                if (dlab) { dlm = value; break; }
                // enabling the THRE interrupt with the holding register empty raises it at once
                if ((value & IerThrEmpty) != 0 && (ier & IerThrEmpty) == 0 && transmitFifo.Count == 0) thrInterrupt = true;
                ier = (byte)(value & 0x0F);
                break;
            case RegFcr:
                WriteFifoControl(value);
                break;
            case RegLcr:
                lcr = value;
                break;
            case RegMcr:
                bool wasLoop = Loopback;
                mcr = (byte)(value & 0x3F);
                if (wasLoop != Loopback) modemDeltas |= MsrDeltaCts;
                UpdateAutoRts();
                break;
            case RegLsr:
            case RegMsr:
                break;                                              // read-only (factory test on a real chip)
            default:
                scr = value;
                break;
        }
    }

    private void WriteTransmit(byte value)
    {
        thrInterrupt = false;
        int depth = FifosEnabled ? FifoDepth : 1;
        if (transmitFifo.Count < depth) transmitFifo.Enqueue(value);
        else if (!FifosEnabled)
        {
            transmitFifo.Clear();                                   // overwrites the holding register
            transmitFifo.Enqueue(value);
        }
    }

    private void WriteFifoControl(byte value)
    {
        bool was = FifosEnabled;
        bool enable = (value & 0x01) != 0;
        if (was != enable)
        {
            lock (queueLock) receiveFifo.Clear();
            transmitFifo.Clear();
        }
        if (!enable)
        {
            fcr = 0;
            UpdateAutoRts();
            return;
        }
        if ((value & 0x02) != 0)
        {
            lock (queueLock) receiveFifo.Clear();
            receiveIdle = 0;
        }
        if ((value & 0x04) != 0) transmitFifo.Clear();
        fcr = (byte)(value & 0xC9);                                 // FIFO enable, DMA mode, trigger level
        UpdateAutoRts();
    }

    /// <summary>The highest-priority enabled interrupt's IIR code, or <see cref="IirNone"/>.</summary>
    private byte PendingInterrupt()
    {
        if ((ier & IerLineStatus) != 0 && (overrun || breakReceived)) return IirLineStatus;
        if ((ier & IerReceivedData) != 0)
        {
            int level = ReceiveLevel;
            if (level >= ReceiveTrigger) return IirReceivedData;
            if (FifosEnabled && level > 0 && TimedOut) return IirTimeout;
        }
        if ((ier & IerThrEmpty) != 0 && thrInterrupt) return IirThrEmpty;
        if ((ier & IerModemStatus) != 0 && (modemDeltas & 0x0F) != 0) return IirModemStatus;
        return IirNone;
    }

    private bool TimedOut
    {
        get
        {
            long character = CyclesPerCharacter;
            return character > 0 && receiveIdle >= 4 * character;
        }
    }

    private bool ClearToSend => Loopback ? (mcr & McrRts) != 0 : hostClearToSend;

    private bool HostMaySend =>
        !Loopback && !(SoftwareFlowControl && stoppedByXoff) && !(HardwareFlowControl && !Rts);

    private void UpdateAutoRts()
    {
        int level = ReceiveLevel;
        int trigger = ReceiveTrigger;
        int off = trigger == 14 ? 15 : trigger;
        if (level >= off) autoRtsOff = true;
        else if (trigger == 14 ? level < 15 : level == 0) autoRtsOff = false;
    }

    /// <inheritdoc/>
    public void Tick(int cycles)
    {
        long character = CyclesPerCharacter;
        if (character == 0) return;
        receiveIdle += cycles;
        TickTransmitter(cycles, character);
        TickReceiver(cycles, character);
    }

    /// <summary>
    /// Cycles until the UART does more than count: a character finishes or starts, or the receive
    /// FIFO's timeout passes. A <see cref="Tick"/> of fewer cycles changes nothing else. A byte the
    /// host queues later starts at the next tick, as it would.
    /// </summary>
    public long CyclesToNextEvent
    {
        get
        {
            long character = CyclesPerCharacter;
            if (character == 0) return long.MaxValue;
            long next = long.MaxValue;
            if (shifting) next = shiftLeft;
            else if (transmitFifo.Count > 0 && (!AutoFlow || ClearToSend)) next = 1;
            if (arriving) next = Math.Min(next, arriveLeft);
            else if (HostMaySend)
            {
                lock (queueLock)
                {
                    if (hostQueue.Count > 0) next = 1;
                }
            }
            long timeout = 4 * character - receiveIdle;
            if (timeout > 0) next = Math.Min(next, timeout);
            return Math.Max(1, next);
        }
    }

    /// <summary>
    /// Sends at once the character being shifted out and those waiting in the transmit FIFO (as
    /// far as CTS allows). A debugger calls it when the CPU stops: the real chip keeps sending
    /// while the CPU is halted, so what the program wrote appears.
    /// </summary>
    public void FinishTransmit()
    {
        if (shifting)
        {
            shifting = false;
            Sent(shiftByte);
        }
        while (transmitFifo.Count > 0 && (!AutoFlow || ClearToSend)) Sent(transmitFifo.Dequeue());
        if (transmitFifo.Count == 0) thrInterrupt = true;
    }

    private void TickTransmitter(int cycles, long character)
    {
        long carry = 0;
        if (shifting)
        {
            shiftLeft -= cycles;
            if (shiftLeft > 0) return;
            carry = shiftLeft;
            shifting = false;
            Sent(shiftByte);
        }
        if (transmitFifo.Count == 0 || (AutoFlow && !ClearToSend)) return;
        shiftByte = transmitFifo.Dequeue();
        shifting = true;
        shiftLeft = character + (carry < 0 ? carry : 0);
        if (transmitFifo.Count == 0) thrInterrupt = true;
    }

    private void Sent(byte value)
    {
        if (Loopback)
        {
            Arrived(value);
            return;
        }
        if (SoftwareFlowControl)
        {
            if (value == Xoff) stoppedByXoff = true;
            else if (value == Xon) stoppedByXoff = false;
        }
        Transmitted?.Invoke(value);
    }

    private void TickReceiver(int cycles, long character)
    {
        long carry = 0;
        if (arriving)
        {
            arriveLeft -= cycles;
            if (arriveLeft > 0) return;
            carry = arriveLeft;
            arriving = false;
            Arrived(arrivingByte);
        }
        if (!HostMaySend) return;
        lock (queueLock)
        {
            if (hostQueue.Count == 0) return;
            arrivingByte = hostQueue.Dequeue();
            arriving = true;
        }
        arriveLeft = character + carry;
    }

    private void Arrived(byte value)
    {
        int depth = FifosEnabled ? FifoDepth : 1;
        lock (queueLock)
        {
            if (receiveFifo.Count >= depth)
            {
                overrun = true;
                OverrunCount++;
                if (!FifosEnabled)
                {
                    receiveFifo.Clear();                            // without FIFOs the new byte overwrites RBR
                    receiveFifo.Enqueue(value);
                }
            }
            else
            {
                receiveFifo.Enqueue(value);
            }
        }
        receiveIdle = 0;
        UpdateAutoRts();
    }
}
